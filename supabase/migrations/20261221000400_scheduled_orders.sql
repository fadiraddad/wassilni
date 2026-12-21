-- Scheduled orders, finished:
--  * scheduled_for is the time the customer wants the order AT THE DOOR (or at
--    the counter for pickup). For delivery the store should have it ready
--    15 minutes earlier.
--  * the time must fall in the store's working hours (when it runs on hours),
--    never on a day off, and between 08:00 and 23:00 for stores without hours.
--  * scheduled_slots() gives the customer app the times it may offer.
--  * the store confirms the order straight away, and gets a reminder when it is
--    time to start preparing it.

alter table public.orders add column if not exists prep_reminded boolean not null default false;

-- When the store should have the order ready.
create or replace function public.scheduled_ready_at(p_fulfillment text, p_at timestamptz)
returns timestamptz language sql immutable as $$
  select p_at - case when p_fulfillment = 'delivery' then interval '15 minutes' else interval '0' end
$$;

create or replace function public.scheduled_time_ok(p_store uuid, p_fulfillment text, p_at timestamptz)
returns boolean language plpgsql stable security definer set search_path = public as $$
declare
  v_hours boolean;
  v_ready timestamptz := public.scheduled_ready_at(p_fulfillment, p_at);
  v_local time := (v_ready at time zone 'Asia/Jerusalem')::time;
begin
  select hours_enabled into v_hours from public.stores where id = p_store;
  if not found then return false; end if;
  if p_at < now() + interval '30 minutes' or p_at > now() + interval '7 days' then return false; end if;
  if public.store_is_holiday(p_store, v_ready) then return false; end if;
  if v_hours and exists (select 1 from public.store_hours where store_id = p_store) then
    return public.store_within_hours(p_store, v_ready);
  end if;
  return v_local >= time '08:00' and v_local <= time '23:00';
end $$;

-- Every half hour the customer may pick, for the next 7 days.
create or replace function public.scheduled_slots(p_store uuid, p_fulfillment text default 'delivery')
returns setof timestamptz language sql stable security definer set search_path = public as $$
  select t from generate_series(
           to_timestamp(ceil(extract(epoch from now() + interval '30 minutes') / 1800) * 1800),
           now() + interval '7 days', interval '30 minutes') t
  where exists (select 1 from public.stores s where s.id = p_store and s.scheduled_orders_enabled)
    and public.scheduled_time_ok(p_store, p_fulfillment, t)
  order by t
$$;

revoke execute on function public.scheduled_time_ok(uuid, text, timestamptz) from public, anon;
grant execute on function public.scheduled_slots(uuid, text) to anon, authenticated;
grant execute on function public.scheduled_ready_at(text, timestamptz) to anon, authenticated;

-- place_order already checks 30 minutes … 7 days; this adds the working hours.
create or replace function public.tg_orders_scheduled_check()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.kind = 'store_order' and new.scheduled_for is not null
     and not public.scheduled_time_ok(new.store_id, new.fulfillment, new.scheduled_for) then
    raise exception 'المتجر ما بيشتغل بهاد الوقت، اختار وقت ثاني';
  end if;
  return new;
end $$;

drop trigger if exists orders_scheduled_check on public.orders;
create trigger orders_scheduled_check before insert on public.orders
  for each row execute function public.tg_orders_scheduled_check();

-- Accepting a scheduled order: ready at the scheduled time (15 minutes before
-- for delivery), never earlier than the preparation time allows.
create or replace function public.store_accept_order(p_order_id uuid, p_prep_minutes int)
returns void language plpgsql security definer set search_path = public as $$
declare v public.orders;
begin
  v := public.store_order_for_update(p_order_id);
  if v.status <> 'pending_store' then raise exception 'تم التعامل مع هذا الطلب مسبقًا'; end if;
  if p_prep_minutes is null or p_prep_minutes < 1 or p_prep_minutes > 240 then
    raise exception 'مدة التجهيز غير صحيحة';
  end if;
  perform public.set_status_note(case when v.scheduled_for is null
    then 'مدة التجهيز ' || p_prep_minutes || ' دقيقة'
    else 'تم تأكيد الطلب المجدول، مدة التجهيز ' || p_prep_minutes || ' دقيقة' end);
  update public.orders set status = 'preparing', accepted_at = now(), prep_minutes = p_prep_minutes,
    expected_ready_at = greatest(now() + make_interval(mins => p_prep_minutes),
                                 coalesce(public.scheduled_ready_at(fulfillment, scheduled_for), now()))
  where id = v.id;
  perform public.set_status_note(null);
  perform public.run_dispatch();
end $$;

-- Every minute: tell the store when a scheduled order should go on the fire.
create or replace function public.remind_scheduled_prep()
returns int language plpgsql security definer set search_path = public as $$
declare o record; n int := 0;
begin
  for o in
    select ord.id, ord.order_number, ord.expected_ready_at, s.owner_id
    from public.orders ord join public.stores s on s.id = ord.store_id
    where ord.status = 'preparing' and ord.scheduled_for is not null and not ord.prep_reminded
      and ord.expected_ready_at - make_interval(mins => coalesce(ord.prep_minutes, 0)) <= now()
  loop
    update public.orders set prep_reminded = true where id = o.id;
    if o.owner_id is not null then
      perform public.notify_user(o.owner_id, 'وقت تجهيز طلب مجدول',
        'ابدأ بتجهيز الطلب رقم ' || o.order_number || '، لازم يكون جاهز الساعة '
          || to_char(o.expected_ready_at at time zone 'Asia/Jerusalem', 'HH24:MI'),
        jsonb_build_object('type', 'scheduled_prep', 'order_id', o.id, 'sound', 'new_order'));
    end if;
    n := n + 1;
  end loop;
  return n;
end $$;

revoke execute on function public.remind_scheduled_prep() from public, anon, authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('wassilni-scheduled-prep', '* * * * *', 'select public.remind_scheduled_prep()');
  end if;
exception when others then
  raise notice 'scheduled prep job not scheduled: %', sqlerrm;
end $$;
