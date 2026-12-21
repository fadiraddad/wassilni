-- The captain is called as soon as the store accepts an order, whatever
-- preparation time the store picked, so he hears the alert right away.
-- Orders scheduled for later still wait until «إرسال الكابتن قبل جاهزية الطلب بـ»
-- minutes before their time. (Only the condition in step 2 changed.)
create or replace function public.run_dispatch()
returns void language plpgsql security definer set search_path = public as $$
declare
  s        public.platform_settings := public.settings();
  v        record;
  c        record;
  r        public.order_change_requests;
  v_prev   text;
begin
  -- serialize concurrent runs
  if not pg_try_advisory_xact_lock(778899) then return; end if;

  -- 1. expire unanswered offers
  update public.dispatch_offers set status = 'expired', responded_at = now()
   where status = 'offered' and expires_at < now();

  -- 2. offer waiting orders to the nearest free captain
  for v in
    select o.*, coalesce(o.pickup_lat, st.latitude) as plat, coalesce(o.pickup_lng, st.longitude) as plng
    from public.orders o left join public.stores st on st.id = o.store_id
    where o.courier_id is null and o.fulfillment = 'delivery'
      and not exists (select 1 from public.dispatch_offers d where d.order_id = o.id and d.status = 'offered')
      and ((o.kind = 'store_order' and (o.status = 'ready' or (o.status = 'preparing'
              and (o.scheduled_for is null or o.scheduled_for <= o.accepted_at
                   or o.expected_ready_at - make_interval(mins => s.dispatch_lead_minutes) <= now()))))
           or (o.kind <> 'store_order' and o.status = 'awaiting_courier'))
    order by o.created_at
  loop
    select cp.user_id, public.distance_m(cp.current_lat, cp.current_lng, v.plat, v.plng) as dist
      into c
    from public.courier_profiles cp
    join public.profiles p on p.id = cp.user_id and p.is_active
    where cp.is_online and cp.is_approved and not cp.is_suspended
      and cp.vehicle_type = v.vehicle_type
      and not public.courier_is_busy(cp.user_id)
      and not exists (select 1 from public.dispatch_offers d
                      where d.courier_id = cp.user_id and d.status = 'offered')
      and not exists (select 1 from public.dispatch_offers d
                      where d.order_id = v.id and d.courier_id = cp.user_id
                        and d.offered_at >= v.dispatch_round_at)
    order by dist nulls last, cp.last_location_at desc nulls last
    limit 1;

    if c.user_id is not null then
      insert into public.dispatch_offers(order_id, courier_id, distance_m, expires_at)
      values (v.id, c.user_id, c.dist::int, now() + make_interval(secs => s.courier_accept_timeout_seconds));
      perform public.notify_user(c.user_id, 'مهمة توصيل جديدة',
        'لديك ' || s.courier_accept_timeout_seconds || ' ثانية لقبول المهمة',
        jsonb_build_object('type','dispatch_offer','order_id', v.id, 'sound','dispatch'));
    else
      if not exists (select 1 from public.admin_alerts a where a.order_id = v.id
                     and a.type = 'no_courier' and a.status = 'open') then
        perform public.raise_alert('no_courier', 'لا يوجد كابتن متاح للطلب رقم ' || v.order_number, v.id, v.store_id);
      end if;
      -- everyone was tried: start a new round after a minute
      if v.dispatch_round_at < now() - interval '60 seconds' then
        update public.orders set dispatch_round_at = now() where id = v.id;
      end if;
    end if;
  end loop;

  -- 3. store didn't react to a new order within N seconds
  for v in select o.*, st.name as store_name from public.orders o join public.stores st on st.id = o.store_id
           where o.status = 'pending_store' and not o.store_alerted
             and o.created_at < now() - make_interval(secs => s.store_response_alert_seconds) loop
    update public.orders set store_alerted = true where id = v.id;
    perform public.raise_alert('store_no_response',
      v.store_name || ' لم يستجب للطلب رقم ' || v.order_number || ' — اتصل بالمتجر لإبلاغه', v.id, v.store_id);
  end loop;

  -- 4. order is late at the store
  for v in select o.*, st.name as store_name from public.orders o join public.stores st on st.id = o.store_id
           where o.status = 'preparing' and not o.delay_alerted
             and o.expected_ready_at + make_interval(mins => s.store_delay_alert_minutes) < now() loop
    update public.orders set delay_alerted = true where id = v.id;
    perform public.raise_alert('store_delay',
      'تأخر تجهيز الطلب رقم ' || v.order_number || ' في ' || v.store_name, v.id, v.store_id);
  end loop;

  -- 5. change requests the customer never answered (default: cancel, editable in settings)
  for r in select * from public.order_change_requests where status = 'pending' and expires_at < now() loop
    update public.order_change_requests set status = 'expired', responded_at = now() where id = r.id;
    select status_before_hold into v_prev from public.orders where id = r.order_id;
    if s.modified_order_timeout_action = 'cancel' then
      perform public.set_status_note('تعذر التواصل مع الزبون — أُلغي تلقائيًا');
      update public.orders set status = 'cancelled', cancelled_at = now(), cancelled_by_role = 'system',
             cancel_reason = 'تعذر التواصل مع الزبون لتأكيد التعديل'
       where id = r.order_id and status = 'on_hold';
    else
      perform public.set_status_note('تعذر التواصل مع الزبون — بقي الطلب كما هو');
      update public.orders set status = coalesce(v_prev, 'preparing')
       where id = r.order_id and status = 'on_hold';
    end if;
    perform public.set_status_note(null);
    perform public.raise_alert('change_request_expired',
      'انتهت مهلة رد الزبون على تعديل الطلب', r.order_id);
  end loop;

  -- 6. captain licence expired → suspend until renewed and re-approved
  for c in select cp.user_id, p.full_name from public.courier_profiles cp join public.profiles p on p.id = cp.user_id
           where cp.is_approved and not cp.is_suspended and cp.license_expiry < current_date loop
    update public.courier_profiles set is_suspended = true, is_online = false,
           suspension_reason = 'انتهت رخصة القيادة' where user_id = c.user_id;
    perform public.raise_alert('license_expired', 'تم إيقاف الكابتن ' || c.full_name || ' لانتهاء رخصته',
                               null, null, c.user_id);
  end loop;
end $$;
