-- «إضافة خالصة»: besides whole items, the store can mark single add-ons of an item as missing
-- (e.g. the cashew on a large cocktail). The customer gets one request with the new total and
-- approves the order without them, or it is cancelled, exactly like missing items.
-- Add-ons are named by order item and add-on name: [{"item_id": "...", "name": "كاشو"}].

alter table public.order_change_requests
  add column if not exists removed_addons jsonb not null default '[]';

-- Price of the add-ons that leave one order item (per unit).
create or replace function public.removed_addons_price(p_item public.order_items, p_removed jsonb)
returns numeric language sql immutable set search_path = public as $$
  select coalesce(sum((a->>'price')::numeric), 0)
  from jsonb_array_elements(coalesce(p_item.addons, '[]')) a
  where exists (select 1 from jsonb_array_elements(coalesce(p_removed, '[]')) r
                where (r->>'item_id')::uuid = p_item.id and r->>'name' = a->>'name')
$$;

-- What the order costs without some items and some add-ons.
create or replace function public.order_totals_after(p_order_id uuid, p_removed uuid[], p_addons jsonb)
returns table(subtotal numeric, discount_total numeric, total numeric)
language sql stable security definer set search_path = public as $$
  with i as (
    select coalesce(sum((it.unit_price - public.removed_addons_price(it, p_addons)) * it.quantity), 0) as sub,
           coalesce(sum(it.unit_price * it.quantity - it.line_total), 0) as disc
    from public.order_items it where it.order_id = p_order_id and not (it.id = any(coalesce(p_removed, '{}')))
  )
  select i.sub, i.disc,
         i.sub - i.disc - least(o.coupon_discount, greatest(i.sub - i.disc, 0))
           + o.delivery_fee - least(o.delivery_discount, greatest(o.delivery_fee, 0))
  from i, public.orders o where o.id = p_order_id
$$;
revoke all on function public.order_totals_after(uuid, uuid[], jsonb) from public;
revoke all on function public.order_totals_after(uuid, uuid[], jsonb) from authenticated;

create or replace function public.store_mark_unavailable(p_order_id uuid, p_item_ids uuid[], p_addons jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v public.orders; s public.platform_settings := public.settings();
  v_id uuid; v_found int; v_left int; v_desc text; v_adesc text; v_bad int; t record;
  v_items uuid[] := coalesce(p_item_ids, '{}');
  v_adds jsonb := coalesce(p_addons, '[]');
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
  if jsonb_typeof(v_adds) <> 'array' then raise exception 'اختار الأصناف الناقصة'; end if;
  if cardinality(v_items) = 0 and jsonb_array_length(v_adds) = 0 then raise exception 'اختار الأصناف الناقصة'; end if;

  select count(*) filter (where id = any(v_items)), count(*) filter (where not (id = any(v_items)))
    into v_found, v_left
  from public.order_items where order_id = v.id;
  if v_found <> cardinality(v_items) then raise exception 'اختار الأصناف الناقصة'; end if;
  if v_left = 0 then raise exception 'كل الأصناف ناقصة؟ ارفض الطلب بدل هيك'; end if;

  -- each add-on must be on a kept item of this order
  select count(*) into v_bad from jsonb_array_elements(v_adds) r
   where not exists (select 1 from public.order_items it, jsonb_array_elements(coalesce(it.addons, '[]')) a
                      where it.order_id = v.id and it.id = (r->>'item_id')::uuid
                        and not (it.id = any(v_items)) and a->>'name' = r->>'name');
  if v_bad > 0 then raise exception 'إضافة غير موجودة بالطلب'; end if;

  select string_agg(quantity || '× ' || product_name, '، ' order by product_name) into v_desc
  from public.order_items where order_id = v.id and id = any(v_items);
  select string_agg(r->>'name' || ' (' || it.product_name || ')', '، ' order by it.product_name) into v_adesc
  from jsonb_array_elements(v_adds) r join public.order_items it on it.id = (r->>'item_id')::uuid;
  v_desc := 'غير متوفر عند المتجر: ' || concat_ws('، ', v_desc, v_adesc);
  select * into t from public.order_totals_after(v.id, v_items, v_adds);

  insert into public.order_change_requests(order_id, proposed_by, description, new_total, expires_at, source,
                                           removed_item_ids, removed_addons)
  values (v.id, auth.uid(), v_desc, t.total, now() + make_interval(mins => s.modified_order_timeout_minutes), 'store',
          v_items, v_adds)
  returning id into v_id;
  perform public.set_status_note('بانتظار موافقة الزبون: ' || v_desc);
  update public.orders set status_before_hold = status, status = 'on_hold' where id = v.id;
  perform public.set_status_note(null);
  perform public.notify_user(v.customer_id, 'تعديل مقترح على طلبك',
    v_desc || ' — الإجمالي الجديد ' || t.total || ' ₪',
    jsonb_build_object('type','change_request','order_id', v.id, 'request_id', v_id));
  perform public.audit('store_mark_unavailable', 'orders', v.id,
                       jsonb_build_object('items', v_items, 'addons', v_adds, 'new_total', t.total));
  return v_id;
end $$;
revoke execute on function public.store_mark_unavailable(uuid, uuid[], jsonb) from public, anon;
grant execute on function public.store_mark_unavailable(uuid, uuid[], jsonb) to authenticated;

-- the old two-argument form keeps working
create or replace function public.store_mark_unavailable(p_order_id uuid, p_item_ids uuid[])
returns uuid language sql security definer set search_path = public as $$
  select public.store_mark_unavailable(p_order_id, p_item_ids, '[]'::jsonb)
$$;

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
    select * into t from public.order_totals_after(v.id, r.removed_item_ids, r.removed_addons);
    delete from public.order_items where order_id = v.id and id = any(coalesce(r.removed_item_ids, '{}'));
    -- take the missing add-ons off their items
    update public.order_items it
       set unit_price = it.unit_price - public.removed_addons_price(it, r.removed_addons),
           line_total = it.line_total - public.removed_addons_price(it, r.removed_addons) * it.quantity,
           addons = coalesce((select jsonb_agg(a) from jsonb_array_elements(it.addons) a
                               where not exists (select 1 from jsonb_array_elements(r.removed_addons) x
                                                  where (x->>'item_id')::uuid = it.id and x->>'name' = a->>'name')),
                             '[]')
     where it.order_id = v.id
       and exists (select 1 from jsonb_array_elements(coalesce(r.removed_addons, '[]')) x where (x->>'item_id')::uuid = it.id);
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
