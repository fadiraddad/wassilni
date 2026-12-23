-- «صنف مش متوفر»: the store marks the items it doesn't have; the customer
-- approves the order without them (new total worked out here) or rejects it.
--  * Nothing changes before the customer answers; the order is on hold.
--  * Approve → those items leave the order, totals and commission recalculated,
--    and the order goes back to where it was.
--  * Reject, or no answer in time → the order is cancelled (it can't be made
--    as it was, so «complete as it was» does not apply here).
-- The admin «propose a change» flow is unchanged.

alter table public.order_change_requests
  add column if not exists source text not null default 'admin' check (source in ('admin','store')),
  add column if not exists removed_item_ids uuid[];

-- What the order costs without some of its items.
create or replace function public.order_totals_without(p_order_id uuid, p_removed uuid[])
returns table(subtotal numeric, discount_total numeric, total numeric)
language sql stable security definer set search_path = public as $$
  with i as (
    select coalesce(sum(unit_price * quantity), 0) as sub,
           coalesce(sum(unit_price * quantity - line_total), 0) as disc
    from public.order_items where order_id = p_order_id and not (id = any(coalesce(p_removed, '{}')))
  )
  select i.sub, i.disc,
         i.sub - i.disc - least(o.coupon_discount, greatest(i.sub - i.disc, 0))
           + o.delivery_fee - least(o.delivery_discount, greatest(o.delivery_fee, 0))
  from i, public.orders o where o.id = p_order_id
$$;
revoke all on function public.order_totals_without(uuid, uuid[]) from public;
revoke all on function public.order_totals_without(uuid, uuid[]) from authenticated;

create or replace function public.store_mark_unavailable(p_order_id uuid, p_item_ids uuid[])
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v public.orders; s public.platform_settings := public.settings();
  v_id uuid; v_found int; v_left int; v_desc text; t record;
begin
  select * into v from public.orders where id = p_order_id for update;
  if v.id is null or v.kind <> 'store_order' or not public.owns_store(v.store_id) then
    raise exception 'الطلب غير موجود';
  end if;
  if v.status not in ('pending_store','preparing') then
    raise exception 'لا يمكن تعديل الطلب في هذه المرحلة';
  end if;
  if exists (select 1 from public.order_change_requests where order_id = v.id and status = 'pending') then
    raise exception 'يوجد تعديل بانتظار رد الزبون';
  end if;
  select count(*) filter (where id = any(coalesce(p_item_ids, '{}'))),
         count(*) filter (where not (id = any(coalesce(p_item_ids, '{}'))))
    into v_found, v_left
  from public.order_items where order_id = v.id;
  if v_found = 0 or v_found <> cardinality(p_item_ids) then raise exception 'اختار الأصناف الناقصة'; end if;
  if v_left = 0 then raise exception 'كل الأصناف ناقصة؟ ارفض الطلب بدل هيك'; end if;

  select string_agg(quantity || '× ' || product_name, '، ' order by product_name) into v_desc
  from public.order_items where order_id = v.id and id = any(p_item_ids);
  v_desc := 'غير متوفر عند المتجر: ' || v_desc;
  select * into t from public.order_totals_without(v.id, p_item_ids);

  insert into public.order_change_requests(order_id, proposed_by, description, new_total, expires_at, source, removed_item_ids)
  values (v.id, auth.uid(), v_desc, t.total, now() + make_interval(mins => s.modified_order_timeout_minutes), 'store', p_item_ids)
  returning id into v_id;
  perform public.set_status_note('بانتظار موافقة الزبون: ' || v_desc);
  update public.orders set status_before_hold = status, status = 'on_hold' where id = v.id;
  perform public.set_status_note(null);
  perform public.notify_user(v.customer_id, 'تعديل مقترح على طلبك',
    v_desc || ' — الإجمالي الجديد ' || t.total || ' ₪',
    jsonb_build_object('type','change_request','order_id', v.id, 'request_id', v_id));
  perform public.audit('store_mark_unavailable', 'orders', v.id, jsonb_build_object('items', p_item_ids, 'new_total', t.total));
  return v_id;
end $$;
grant execute on function public.store_mark_unavailable(uuid, uuid[]) to authenticated;

-- A store request that ends without approval cancels the order.
create or replace function public.cancel_for_missing_items(p_order_id uuid, p_by text, p_reason text)
returns void language plpgsql security definer set search_path = public as $$
declare v public.orders; v_owner uuid;
begin
  select * into v from public.orders where id = p_order_id for update;
  if v.status <> 'on_hold' then return; end if;
  perform public.set_status_note(p_reason);
  update public.orders set status = 'cancelled', cancelled_at = now(), cancelled_by_role = p_by, cancel_reason = p_reason
   where id = v.id;
  perform public.set_status_note(null);
  select owner_id into v_owner from public.stores where id = v.store_id;
  if v_owner is not null then
    perform public.notify_user(v_owner, 'انلغى الطلب رقم ' || v.order_number, p_reason,
      jsonb_build_object('type','order_cancelled','order_id', v.id));
  end if;
  if v.courier_id is not null then
    perform public.notify_user(v.courier_id, 'تم سحب المهمة', 'انلغى الطلب رقم ' || v.order_number, '{}');
  end if;
  update public.dispatch_offers set status = 'withdrawn', responded_at = now()
   where order_id = v.id and status = 'offered';
end $$;
revoke all on function public.cancel_for_missing_items(uuid, text, text) from public;
revoke all on function public.cancel_for_missing_items(uuid, text, text) from authenticated;

create or replace function public.tg_change_request_expired()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.source = 'store' and new.status = 'expired' and old.status = 'pending' then
    perform public.cancel_for_missing_items(new.order_id, 'system', 'الزبون ما رد على الأصناف الناقصة');
  end if;
  return new;
end $$;
drop trigger if exists change_request_expired on public.order_change_requests;
create trigger change_request_expired after update of status on public.order_change_requests
  for each row execute function public.tg_change_request_expired();

-- Customer answers in the app (or admin records a phone answer).
create or replace function public.respond_change_request(p_request_id uuid, p_approve boolean)
returns void language plpgsql security definer set search_path = public as $$
declare r public.order_change_requests; v public.orders; v_new_sub numeric; t record; v_owner uuid;
begin
  select * into r from public.order_change_requests where id = p_request_id for update;
  select * into v from public.orders where id = r.order_id for update;
  if r.id is null or not (v.customer_id = auth.uid() or public.is_admin()) then
    raise exception 'الطلب غير موجود';
  end if;
  if r.status <> 'pending' then raise exception 'انتهت صلاحية هذا التعديل'; end if;
  update public.order_change_requests set status = case when p_approve then 'approved' else 'rejected' end,
         responded_at = now(), response_channel = case when public.is_admin() then 'phone' else 'app' end
   where id = r.id;
  perform public.audit('respond_change', 'order_change_requests', r.id, jsonb_build_object('approve', p_approve));

  if r.source = 'store' then
    if not p_approve then
      perform public.cancel_for_missing_items(v.id, 'customer', 'الزبون ما بدّه الطلب بدون الأصناف الناقصة');
      return;
    end if;
    select * into t from public.order_totals_without(v.id, r.removed_item_ids);
    delete from public.order_items where order_id = v.id and id = any(r.removed_item_ids);
    perform public.set_status_note('وافق الزبون على الطلب بدون: ' || substr(r.description, length('غير متوفر عند المتجر: ') + 1));
    update public.orders set subtotal = t.subtotal, discount_total = t.discount_total, total = t.total,
           store_commission_amount = round((t.subtotal - t.discount_total) * store_commission_pct / 100, 2),
           status = coalesce(status_before_hold, 'preparing')
     where id = v.id;
    perform public.set_status_note(null);
    select owner_id into v_owner from public.stores where id = v.store_id;
    if v_owner is not null then
      perform public.notify_user(v_owner, 'الزبون وافق على التعديل',
        'الطلب رقم ' || v.order_number || ' بدون الأصناف الناقصة، الإجمالي الجديد ' || t.total || ' ₪',
        jsonb_build_object('type','change_approved','order_id', v.id));
    end if;
    return;
  end if;

  if p_approve then
    perform public.set_status_note('وافق الزبون على التعديل: ' || r.description);
    if r.new_total is not null then
      v_new_sub := greatest(r.new_total - v.delivery_fee, 0);
      update public.orders set subtotal = v_new_sub, discount_total = 0, total = r.new_total,
             store_commission_amount = round(v_new_sub * store_commission_pct / 100, 2)
       where id = v.id;
    end if;
  else
    perform public.set_status_note('رفض الزبون التعديل — بقي الطلب كما هو');
  end if;
  update public.orders set status = case when coalesce(status_before_hold, 'preparing') = 'rejected'
                                         then 'pending_store' else coalesce(status_before_hold, 'preparing') end,
                           store_alerted = false
   where id = v.id;
end $$;

-- The customer's notification in their language.
insert into public.notification_texts(pattern, he, en) values
  ('غير متوفر عند المتجر: {0} — الإجمالي الجديد {1} ₪', 'לא זמין בחנות: {0} — סכום חדש {1} ₪', 'Not available at the store: {0} — new total {1} ₪')
on conflict (pattern) do nothing;
