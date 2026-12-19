-- Product sizes and paid add-ons (requested by the owner for juice and
-- cocktail stores).
--  * A product can have sizes S / M / L / XL / XXL (صغير، وسط، كبير، كبير جدًا، دبل),
--    each with its own price. When a product has sizes the customer must pick one.
--  * Add-ons (قشطة، كاشو، عسل…) belong to the store with an extra price, and the
--    admin chooses which products offer which add-ons.
--  * Sizes and add-ons can be marked unavailable (admin or the store itself).
--  * Order items keep the size and the add-ons with their prices at order time.
--  * Offers discount the product/size price, not the add-ons.

create table public.product_sizes (
  id           uuid primary key default gen_random_uuid(),
  product_id   uuid not null references public.products(id) on delete cascade,
  size_code    text not null check (size_code in ('S','M','L','XL','XXL')),
  price        numeric(10,2) not null check (price >= 0),
  is_available boolean not null default true,
  unique (product_id, size_code)
);

create table public.store_addons (
  id           uuid primary key default gen_random_uuid(),
  store_id     uuid not null references public.stores(id) on delete cascade,
  name         text not null,
  price        numeric(10,2) not null default 0 check (price >= 0),
  is_available boolean not null default true,
  sort_order   int not null default 0,
  created_at   timestamptz not null default now()
);
create index store_addons_store_idx on public.store_addons(store_id);

create table public.product_addons (
  product_id uuid not null references public.products(id) on delete cascade,
  addon_id   uuid not null references public.store_addons(id) on delete cascade,
  primary key (product_id, addon_id)
);

alter table public.order_items
  add column if not exists size_code text,
  add column if not exists addons jsonb not null default '[]';

alter table public.product_sizes  enable row level security;
alter table public.store_addons   enable row level security;
alter table public.product_addons enable row level security;
-- menus are public like products; only the admin team edits them
create policy product_sizes_read  on public.product_sizes  for select using (true);
create policy store_addons_read   on public.store_addons   for select using (true);
create policy product_addons_read on public.product_addons for select using (true);
create policy product_sizes_admin  on public.product_sizes  for all using (public.has_perm('stores')) with check (public.has_perm('stores'));
create policy store_addons_admin   on public.store_addons   for all using (public.has_perm('stores')) with check (public.has_perm('stores'));
create policy product_addons_admin on public.product_addons for all using (public.has_perm('stores')) with check (public.has_perm('stores'));
grant select on public.product_sizes, public.store_addons, public.product_addons to anon;
grant select, insert, update, delete on public.product_sizes, public.store_addons, public.product_addons to authenticated;

-- Admin: save a product's sizes and add-ons in one call.
-- p_sizes: [{"code": "S", "price": 8, "available": true}, ...]  (empty = no sizes)
create or replace function public.admin_save_product_options(p_product_id uuid, p_sizes jsonb, p_addon_ids uuid[])
returns void language plpgsql security definer set search_path = public as $$
declare v_store uuid; s jsonb;
begin
  perform public.require_perm('stores');
  select store_id into v_store from public.products where id = p_product_id;
  if v_store is null then raise exception 'المنتج غير موجود'; end if;
  delete from public.product_sizes where product_id = p_product_id;
  for s in select * from jsonb_array_elements(coalesce(p_sizes, '[]')) loop
    if (s->>'price') is null or (s->>'price')::numeric < 0 then raise exception 'اكتب سعر الحجم %', s->>'code'; end if;
    insert into public.product_sizes(product_id, size_code, price, is_available)
    values (p_product_id, s->>'code', (s->>'price')::numeric, coalesce((s->>'available')::boolean, true));
  end loop;
  -- the menu shows "from" the smallest size price
  update public.products set price = (select min(price) from public.product_sizes where product_id = p_product_id)
   where id = p_product_id and exists (select 1 from public.product_sizes where product_id = p_product_id);
  if exists (select 1 from unnest(coalesce(p_addon_ids, '{}')) x
              where not exists (select 1 from public.store_addons a where a.id = x and a.store_id = v_store)) then
    raise exception 'إضافة من متجر ثاني';
  end if;
  delete from public.product_addons where product_id = p_product_id;
  insert into public.product_addons(product_id, addon_id)
  select p_product_id, x from unnest(coalesce(p_addon_ids, '{}')) x on conflict do nothing;
end $$;

-- Store owner (or admin): mark a size or an add-on available / unavailable.
create or replace function public.store_set_size_available(p_size_id uuid, p_available boolean)
returns void language plpgsql security definer set search_path = public as $$
declare v_store uuid;
begin
  select p.store_id into v_store from public.product_sizes z join public.products p on p.id = z.product_id where z.id = p_size_id;
  if v_store is null or not (public.owns_store(v_store) or public.is_admin()) then
    raise exception 'ليس لديك صلاحية لهذا الإجراء' using errcode = '42501';
  end if;
  update public.product_sizes set is_available = p_available where id = p_size_id;
end $$;

create or replace function public.store_set_addon_available(p_addon_id uuid, p_available boolean)
returns void language plpgsql security definer set search_path = public as $$
declare v_store uuid;
begin
  select store_id into v_store from public.store_addons where id = p_addon_id;
  if v_store is null or not (public.owns_store(v_store) or public.is_admin()) then
    raise exception 'ليس لديك صلاحية لهذا الإجراء' using errcode = '42501';
  end if;
  update public.store_addons set is_available = p_available where id = p_addon_id;
end $$;

-- ---------------------------------------------------------------------
-- Customer: place an order from one store (one cart = one store)
-- p_items: [{"product_id": "...", "quantity": 2, "notes": "بدون بصل", "size": "L", "addon_ids": ["..."]}]
-- ---------------------------------------------------------------------
create or replace function public.place_order(
  p_store_id        uuid,
  p_items           jsonb,
  p_fulfillment     text,
  p_address_id      uuid,
  p_customer_name   text,
  p_customer_phone  text,
  p_payment_method  text default 'cash',
  p_notes           text default null,
  p_scheduled_for   timestamptz default null
) returns public.orders
language plpgsql security definer set search_path = public as $$
declare
  s        public.platform_settings := public.settings();
  v_store  public.stores;
  v_addr   public.addresses;
  v_order  public.orders;
  v_item   jsonb;
  v_prod   public.products;
  v_qty    int;
  v_disc   numeric;
  v_sub    numeric := 0;
  v_dtot   numeric := 0;
  v_fee    numeric := 0;
  v_pct    numeric;
  v_lines  jsonb := '[]';
  v_size   public.product_sizes;
  v_base   numeric;
  v_add    numeric;
  v_adds   jsonb;
  v_aid    uuid;
  v_addon  public.store_addons;
begin
  perform public.require_role(array['customer','admin']);

  if coalesce(trim(p_customer_name), '') = '' or coalesce(trim(p_customer_phone), '') = '' then
    raise exception 'الاسم ورقم الهاتف مطلوبان';
  end if;
  if p_fulfillment not in ('delivery','pickup') then raise exception 'طريقة استلام غير صحيحة'; end if;
  if p_payment_method not in ('cash','card') then raise exception 'طريقة دفع غير صحيحة'; end if;
  if p_payment_method = 'card' and not s.card_payment_enabled then
    raise exception 'الدفع بالبطاقة غير متاح حاليًا';
  end if;

  select * into v_store from public.stores where id = p_store_id;
  if v_store.id is null or not v_store.is_approved or v_store.is_suspended then
    raise exception 'المتجر غير متاح';
  end if;

  if p_scheduled_for is not null then
    if not v_store.scheduled_orders_enabled then raise exception 'هذا المتجر لا يقبل الطلبات المجدولة'; end if;
    if p_scheduled_for < now() + interval '30 minutes' then
      raise exception 'الطلب المجدول يجب أن يكون بعد نصف ساعة على الأقل';
    end if;
    if p_scheduled_for > now() + interval '7 days' then raise exception 'لا يمكن الجدولة لأكثر من أسبوع'; end if;
  elsif not v_store.is_open then
    raise exception 'المتجر مغلق حاليًا، يمكنك إكمال الطلب عند فتحه';
  end if;

  if p_fulfillment = 'pickup' and not v_store.pickup_enabled then
    raise exception 'الاستلام من المتجر غير متاح لهذا المتجر';
  end if;

  if p_fulfillment = 'delivery' then
    select * into v_addr from public.addresses where id = p_address_id and customer_id = auth.uid();
    if v_addr.id is null then raise exception 'اختر عنوان التوصيل'; end if;
    if not exists (select 1 from public.service_areas where id = v_addr.area_id and is_active) then
      raise exception 'التوصيل غير متاح لهذه المنطقة حاليًا';
    end if;
    if v_addr.area_id <> v_store.area_id and not exists (
         select 1 from public.store_service_areas where store_id = v_store.id and area_id = v_addr.area_id) then
      raise exception 'هذا المتجر لا يوصّل إلى منطقتك';
    end if;
    v_fee := public.quote_delivery_fee(v_store.area_id, v_addr.area_id, 'motorcycle');
    if v_fee is null then raise exception 'لا توجد تسعيرة توصيل لهذه المنطقة'; end if;
  end if;

  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'السلة فارغة';
  end if;

  for v_item in select * from jsonb_array_elements(p_items) loop
    v_qty := coalesce((v_item->>'quantity')::int, 0);
    if v_qty < 1 or v_qty > 50 then raise exception 'كمية غير صحيحة'; end if;
    select * into v_prod from public.products where id = (v_item->>'product_id')::uuid;
    if v_prod.id is null or v_prod.store_id <> v_store.id or v_prod.approval_status <> 'approved' then
      raise exception 'منتج غير موجود في هذا المتجر';
    end if;
    if not v_prod.is_available then
      raise exception 'المنتج «%» غير متوفر حاليًا', v_prod.name;
    end if;
    -- size: required when the product has sizes; its price replaces the base price
    v_base := v_prod.price;
    v_size := null;
    if exists (select 1 from public.product_sizes where product_id = v_prod.id) then
      select * into v_size from public.product_sizes
       where product_id = v_prod.id and size_code = v_item->>'size';
      if v_size.id is null then raise exception 'اختر حجم «%»', v_prod.name; end if;
      if not v_size.is_available then
        raise exception 'حجم % من «%» غير متوفر حاليًا', v_size.size_code, v_prod.name;
      end if;
      v_base := v_size.price;
    end if;
    -- add-ons: must be offered for this product and available; priced as they are now
    v_add := 0;
    v_adds := '[]';
    for v_aid in select (x #>> '{}')::uuid from jsonb_array_elements(coalesce(v_item->'addon_ids', '[]')) x loop
      continue when v_adds @> jsonb_build_array(jsonb_build_object('id', v_aid)); -- same add-on twice
      select a.* into v_addon from public.store_addons a
        join public.product_addons pa on pa.addon_id = a.id and pa.product_id = v_prod.id
       where a.id = v_aid;
      if v_addon.id is null then raise exception 'إضافة غير موجودة لهذا المنتج'; end if;
      if not v_addon.is_available then raise exception 'الإضافة «%» غير متوفرة حاليًا', v_addon.name; end if;
      v_add := v_add + v_addon.price;
      v_adds := v_adds || jsonb_build_object('id', v_addon.id, 'name', v_addon.name, 'price', v_addon.price);
    end loop;
    -- offers discount the product (size) price, not the add-ons
    v_disc := public.product_discount_pct(v_prod.id);
    v_sub  := v_sub + (v_base + v_add) * v_qty;
    v_dtot := v_dtot + round(v_base * v_qty * v_disc / 100, 2);
    v_lines := v_lines || jsonb_build_object(
      'product_id', v_prod.id, 'name', v_prod.name, 'price', v_base + v_add, 'disc', v_disc,
      'qty', v_qty, 'line', round(v_base * v_qty * (1 - v_disc / 100), 2) + v_add * v_qty,
      'notes', v_item->>'notes', 'size', v_size.size_code, 'addons', v_adds);
  end loop;

  v_pct := coalesce(v_store.commission_pct, s.store_commission_pct);

  insert into public.orders(
    kind, status, fulfillment, customer_id, store_id, customer_name, customer_phone,
    pickup_area_id, pickup_text, pickup_lat, pickup_lng,
    dropoff_area_id, dropoff_text, dropoff_lat, dropoff_lng,
    subtotal, discount_total, delivery_fee, total, payment_method,
    store_commission_pct, store_commission_amount, customer_notes, scheduled_for)
  values (
    'store_order', 'pending_store', p_fulfillment, auth.uid(), v_store.id,
    trim(p_customer_name), trim(p_customer_phone),
    v_store.area_id, v_store.name, v_store.latitude, v_store.longitude,
    v_addr.area_id, case when v_addr.id is not null then v_addr.label || ' - ' || v_addr.details end,
    v_addr.latitude, v_addr.longitude,
    v_sub, v_dtot, v_fee, v_sub - v_dtot + v_fee, p_payment_method,
    v_pct, round((v_sub - v_dtot) * v_pct / 100, 2), nullif(trim(p_notes), ''), p_scheduled_for)
  returning * into v_order;

  insert into public.order_items(order_id, product_id, product_name, unit_price, discount_pct, quantity, line_total, notes,
                                 size_code, addons)
  select v_order.id, (l->>'product_id')::uuid, l->>'name', (l->>'price')::numeric, (l->>'disc')::numeric,
         (l->>'qty')::int, (l->>'line')::numeric, nullif(l->>'notes', ''), l->>'size', coalesce(l->'addons', '[]')
  from jsonb_array_elements(v_lines) l;

  delete from public.cart_reminders where customer_id = auth.uid() and store_id = v_store.id;

  if v_store.owner_id is not null then
    perform public.notify_user(v_store.owner_id, 'هناك طلبية من وصّللي',
      'طلب جديد رقم ' || v_order.order_number,
      jsonb_build_object('type','new_order','order_id', v_order.id, 'sound','new_order'));
  end if;
  return v_order;
end $$;

revoke execute on function public.admin_save_product_options(uuid, jsonb, uuid[]),
                           public.store_set_size_available(uuid, boolean),
                           public.store_set_addon_available(uuid, boolean) from public, anon;
grant execute on function public.admin_save_product_options(uuid, jsonb, uuid[]),
                          public.store_set_size_available(uuid, boolean),
                          public.store_set_addon_available(uuid, boolean) to authenticated;
