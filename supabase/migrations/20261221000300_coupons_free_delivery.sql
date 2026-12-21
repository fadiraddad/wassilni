-- Coupons and per-store free / cheaper delivery. Built now, switched off until the admin turns them on
-- («إعدادات المنصة» ← «الخدمات»). Whoever funds a discount (platform or store) carries it in the
-- monthly settlement; the store's product value, the commission and the captain's fee are unchanged.

alter table public.platform_settings
  add column if not exists coupons_enabled boolean not null default false,
  add column if not exists free_delivery_enabled boolean not null default false;

create or replace view public.public_settings as
  select platform_name, platform_slogan, logo_url, support_whatsapp, support_message,
         card_payment_enabled, car_delivery_enabled, personal_parcel_enabled, store_courier_request_enabled,
         courier_accept_timeout_seconds, new_store_days,
         working_hours, terms_text,
         saved_cards_enabled,
         coupons_enabled, free_delivery_enabled
  from public.platform_settings where id;

-- ---------- coupons ----------
create table if not exists public.coupons (
  id                 uuid primary key default gen_random_uuid(),
  code               text not null unique check (code = upper(code) and code ~ '^[A-Z0-9_-]{3,20}$'),
  title              text,
  kind               text not null check (kind in ('percent','amount','free_delivery')),
  value              numeric(10,2) not null default 0 check (value >= 0),
  max_discount       numeric(10,2) check (max_discount is null or max_discount > 0),
  min_order          numeric(10,2) not null default 0 check (min_order >= 0),
  store_id           uuid references public.stores(id) on delete cascade,
  new_customers_only boolean not null default false,
  max_uses           int check (max_uses is null or max_uses > 0),
  per_customer_limit int not null default 1 check (per_customer_limit > 0),
  funded_by          text not null default 'platform' check (funded_by in ('platform','store')),
  starts_at          timestamptz,
  ends_at            timestamptz,
  is_active          boolean not null default true,
  created_at         timestamptz not null default now(),
  check (kind = 'free_delivery' or value > 0),
  check (kind <> 'percent' or value <= 100),
  check (funded_by = 'platform' or store_id is not null)
);
alter table public.coupons enable row level security;
drop policy if exists coupons_admin on public.coupons;
create policy coupons_admin on public.coupons for all
  using (public.has_perm('offers')) with check (public.has_perm('offers'));
grant select, insert, update, delete on public.coupons to authenticated;

-- ---------- per-store delivery offers ----------
create table if not exists public.store_delivery_offers (
  store_id   uuid primary key references public.stores(id) on delete cascade,
  kind       text not null check (kind in ('free','half')),
  min_order  numeric(10,2) not null default 0 check (min_order >= 0),
  funded_by  text not null default 'store' check (funded_by in ('platform','store')),
  updated_at timestamptz not null default now()
);
alter table public.store_delivery_offers enable row level security;
drop policy if exists sdo_read on public.store_delivery_offers;
create policy sdo_read on public.store_delivery_offers for select using (
  coalesce((select free_delivery_enabled from public.public_settings), false) or public.is_admin());
drop policy if exists sdo_admin on public.store_delivery_offers;
create policy sdo_admin on public.store_delivery_offers for all
  using (public.has_perm('offers')) with check (public.has_perm('offers'));
grant select on public.store_delivery_offers to anon, authenticated;
grant insert, update, delete on public.store_delivery_offers to authenticated;

-- ---------- orders ----------
alter table public.orders
  add column if not exists coupon_id uuid references public.coupons(id) on delete set null,
  add column if not exists coupon_code text,
  add column if not exists coupon_discount numeric(10,2) not null default 0,
  add column if not exists coupon_funded_by text check (coupon_funded_by in ('platform','store')),
  add column if not exists delivery_discount numeric(10,2) not null default 0,
  add column if not exists delivery_discount_funded_by text check (delivery_discount_funded_by in ('platform','store'));
create index if not exists orders_coupon_idx on public.orders(coupon_id) where coupon_id is not null;

-- Keep the discounts in the total when the order is changed later (delivery fee or items).
create or replace function public.tg_orders_promo_total()
returns trigger language plpgsql as $$
begin
  if coalesce(new.coupon_discount, 0) + coalesce(new.delivery_discount, 0) > 0 then
    new.coupon_discount   := least(new.coupon_discount, greatest(new.subtotal - new.discount_total, 0));
    new.delivery_discount := least(new.delivery_discount, greatest(new.delivery_fee, 0));
    new.total := new.subtotal - new.discount_total - new.coupon_discount + new.delivery_fee - new.delivery_discount;
  end if;
  return new;
end $$;
drop trigger if exists orders_promo_total on public.orders;
create trigger orders_promo_total before insert or update on public.orders
  for each row execute function public.tg_orders_promo_total();

alter table public.ledger_entries drop constraint if exists ledger_entries_entry_type_check;
alter table public.ledger_entries add constraint ledger_entries_entry_type_check check (entry_type in (
  'store_sale','store_commission','delivery_fee_courier','delivery_fee_platform',
  'cash_collected','ad_revenue','settlement_paid','settlement_received','adjustment',
  'daily_wage','promo_platform','promo_store','promo_courier_credit'));

-- How much of the delivery fee the store's offer takes off (0 when off or below the minimum).
create or replace function public.store_delivery_discount(p_store_id uuid, p_products numeric, p_fee numeric)
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce((
    select case o.kind when 'free' then p_fee else round(p_fee / 2, 2) end
      from public.store_delivery_offers o, public.platform_settings s
     where o.store_id = p_store_id and s.id and s.free_delivery_enabled and p_products >= o.min_order), 0);
$$;

-- Checks a coupon for this customer and cart. Returns {ok, message} or
-- {ok, coupon_id, code, kind, discount, funded_by, title}.
create or replace function public.coupon_quote(
  p_code text, p_store_id uuid, p_products numeric, p_fee numeric, p_customer uuid default auth.uid())
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  c      public.coupons;
  v_used int;
  v_disc numeric;
begin
  if not (select coupons_enabled from public.platform_settings where id) then
    return jsonb_build_object('ok', false, 'message', 'الكوبونات غير متاحة حاليًا');
  end if;
  select * into c from public.coupons where code = upper(trim(p_code));
  if c.id is null or not c.is_active then
    return jsonb_build_object('ok', false, 'message', 'الكود غير صحيح');
  end if;
  if (c.starts_at is not null and c.starts_at > now()) or (c.ends_at is not null and c.ends_at < now()) then
    return jsonb_build_object('ok', false, 'message', 'الكود منتهي أو لم يبدأ بعد');
  end if;
  if c.store_id is not null and c.store_id <> p_store_id then
    return jsonb_build_object('ok', false, 'message', 'الكود خاص بمتجر آخر');
  end if;
  if p_products < c.min_order then
    return jsonb_build_object('ok', false, 'message', 'الكود لطلبات من ' || c.min_order || ' ₪ وأكثر');
  end if;
  if c.max_uses is not null and (select count(*) from public.orders
       where coupon_id = c.id and status not in ('cancelled','rejected')) >= c.max_uses then
    return jsonb_build_object('ok', false, 'message', 'انتهت الكمية المتاحة لهذا الكود');
  end if;
  if p_customer is not null then
    select count(*) into v_used from public.orders
     where coupon_id = c.id and customer_id = p_customer and status not in ('cancelled','rejected');
    if v_used >= c.per_customer_limit then
      return jsonb_build_object('ok', false, 'message', 'استخدمت هذا الكود من قبل');
    end if;
    if c.new_customers_only and exists (select 1 from public.orders
         where customer_id = p_customer and kind = 'store_order' and status not in ('cancelled','rejected')) then
      return jsonb_build_object('ok', false, 'message', 'الكود للطلب الأول فقط');
    end if;
  end if;
  v_disc := case c.kind
    when 'percent' then round(p_products * c.value / 100, 2)
    when 'amount' then least(c.value, p_products)
    else greatest(p_fee, 0) end;
  if c.max_discount is not null and c.kind <> 'free_delivery' then v_disc := least(v_disc, c.max_discount); end if;
  if v_disc <= 0 then
    return jsonb_build_object('ok', false, 'message',
      case when c.kind = 'free_delivery' then 'التوصيل مجاني أصلًا لهذا الطلب' else 'الكود لا يعطي خصمًا على هذا الطلب' end);
  end if;
  return jsonb_build_object('ok', true, 'coupon_id', c.id, 'code', c.code, 'kind', c.kind, 'discount', v_disc,
                            'funded_by', c.funded_by, 'title', c.title);
end $$;

-- For the checkout screen: the coupon's discount on this cart (the customer is the caller).
create or replace function public.check_coupon(p_code text, p_store_id uuid, p_products numeric, p_fee numeric)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['customer','admin']);
  return public.coupon_quote(p_code, p_store_id, p_products, p_fee, auth.uid()) - 'coupon_id' - 'funded_by';
end $$;

drop function if exists public.place_order(uuid, jsonb, text, uuid, text, text, text, text, timestamptz);

create or replace function public.place_order(
  p_store_id        uuid,
  p_items           jsonb,
  p_fulfillment     text,
  p_address_id      uuid,
  p_customer_name   text,
  p_customer_phone  text,
  p_payment_method  text default 'cash',
  p_notes           text default null,
  p_scheduled_for   timestamptz default null,
  p_coupon_code     text default null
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
  v_promo  jsonb;
  v_cdisc  numeric := 0;
  v_ddisc  numeric := 0;
  v_cfund  text;
  v_dfund  text;
  v_coupon uuid;
  v_code   text;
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

  -- free / cheaper delivery offered by the store (when the admin has switched the service on)
  if p_fulfillment = 'delivery' and v_fee > 0 then
    v_ddisc := public.store_delivery_discount(v_store.id, v_sub - v_dtot, v_fee);
    if v_ddisc > 0 then
      select funded_by into v_dfund from public.store_delivery_offers where store_id = v_store.id;
    end if;
  end if;

  -- coupon code
  if nullif(trim(p_coupon_code), '') is not null then
    v_promo := public.coupon_quote(p_coupon_code, v_store.id, v_sub - v_dtot, v_fee - v_ddisc, auth.uid());
    if not (v_promo->>'ok')::boolean then raise exception '%', v_promo->>'message'; end if;
    v_coupon := (v_promo->>'coupon_id')::uuid;
    v_code   := v_promo->>'code';
    v_cfund  := v_promo->>'funded_by';
    if v_promo->>'kind' = 'free_delivery' then
      -- the coupon pays the rest of the delivery fee
      v_ddisc := v_ddisc + (v_promo->>'discount')::numeric;
      v_dfund := coalesce(v_dfund, v_cfund);
    else
      v_cdisc := (v_promo->>'discount')::numeric;
    end if;
  end if;

  insert into public.orders(
    kind, status, fulfillment, customer_id, store_id, customer_name, customer_phone,
    pickup_area_id, pickup_text, pickup_lat, pickup_lng,
    dropoff_area_id, dropoff_text, dropoff_lat, dropoff_lng,
    subtotal, discount_total, delivery_fee, total, payment_method,
    store_commission_pct, store_commission_amount, customer_notes, scheduled_for,
    coupon_id, coupon_code, coupon_discount, coupon_funded_by, delivery_discount, delivery_discount_funded_by)
  values (
    'store_order', 'pending_store', p_fulfillment, auth.uid(), v_store.id,
    trim(p_customer_name), trim(p_customer_phone),
    v_store.area_id, v_store.name, v_store.latitude, v_store.longitude,
    v_addr.area_id, case when v_addr.id is not null then v_addr.label || ' - ' || v_addr.details end,
    v_addr.latitude, v_addr.longitude,
    v_sub, v_dtot, v_fee, v_sub - v_dtot - v_cdisc + v_fee - v_ddisc, p_payment_method,
    v_pct, round((v_sub - v_dtot) * v_pct / 100, 2), nullif(trim(p_notes), ''), p_scheduled_for,
    v_coupon, v_code, v_cdisc, case when v_cdisc > 0 then v_cfund end, v_ddisc, case when v_ddisc > 0 then v_dfund end)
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

create or replace function public.record_order_finance(p_order_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare
  s     public.platform_settings := public.settings();
  v     public.orders;
  c     public.courier_profiles;
  v_pct numeric; v_share numeric; v_earn numeric; v_net numeric;
begin
  select * into v from public.orders where id = p_order_id;
  if exists (select 1 from public.ledger_entries where order_id = v.id) then return; end if;

  if v.kind = 'store_order' then
    v_net := v.subtotal - v.discount_total;
    if v.payment_method = 'card' then
      -- money reached the company: we owe the store its products value
      insert into public.ledger_entries(party_type, party_id, order_id, entry_type, amount, description)
      values ('store', v.store_id, v.id, 'store_sale', v_net, 'قيمة منتجات طلب ' || v.order_number || ' (بطاقة)');
    end if;
    if v.store_commission_amount > 0 then
      insert into public.ledger_entries(party_type, party_id, order_id, entry_type, amount, description) values
        ('store', v.store_id, v.id, 'store_commission', -v.store_commission_amount, 'عمولة طلب ' || v.order_number),
        ('platform', null, v.id, 'store_commission', v.store_commission_amount, 'عمولة طلب ' || v.order_number);
    end if;
    update public.stores set completed_orders = completed_orders + 1 where id = v.store_id;
  end if;

  -- coupons and delivery offers: the store and the captain still get their full share;
  -- whoever funds the discount carries it. On cash orders the captain collected less,
  -- so the platform owes the captain the difference.
  if coalesce(v.coupon_discount, 0) + coalesce(v.delivery_discount, 0) > 0 then
    if v.payment_method = 'cash' and v.courier_id is not null then
      insert into public.ledger_entries(party_type, party_id, order_id, entry_type, amount, description)
      values ('courier', v.courier_id, v.id, 'promo_courier_credit', v.coupon_discount + v.delivery_discount,
              'خصم استلمه الزبون في طلب ' || v.order_number);
    end if;
    if v.coupon_discount > 0 then
      insert into public.ledger_entries(party_type, party_id, order_id, entry_type, amount, description)
      values (case when v.coupon_funded_by = 'store' then 'store' else 'platform' end,
              case when v.coupon_funded_by = 'store' then v.store_id end, v.id,
              case when v.coupon_funded_by = 'store' then 'promo_store' else 'promo_platform' end,
              -v.coupon_discount, 'كوبون ' || coalesce(v.coupon_code, '') || ' في طلب ' || v.order_number);
    end if;
    if v.delivery_discount > 0 then
      insert into public.ledger_entries(party_type, party_id, order_id, entry_type, amount, description)
      values (case when v.delivery_discount_funded_by = 'store' then 'store' else 'platform' end,
              case when v.delivery_discount_funded_by = 'store' then v.store_id end, v.id,
              case when v.delivery_discount_funded_by = 'store' then 'promo_store' else 'promo_platform' end,
              -v.delivery_discount, 'خصم توصيل في طلب ' || v.order_number);
    end if;
  end if;

  if v.courier_id is not null and v.delivery_fee > 0 then
    select * into c from public.courier_profiles where user_id = v.courier_id;
    if c.vehicle_owner = 'company' and s.company_courier_pay_mode = 'daily_wage' then
      v_pct := 100;   -- paid by daily wage instead: the whole fee belongs to the platform
    else
      v_pct := coalesce(c.platform_pct, case when c.vehicle_owner = 'company'
                                             then s.courier_platform_pct_company else s.courier_platform_pct_own end);
    end if;
    v_share := round(v.delivery_fee * v_pct / 100, 2);
    v_earn  := v.delivery_fee - v_share;
    update public.orders set courier_platform_pct = v_pct, courier_earning = v_earn,
                             platform_delivery_share = v_share where id = v.id;
    if v.payment_method = 'card' and v.kind = 'store_order' then
      insert into public.ledger_entries(party_type, party_id, order_id, entry_type, amount, description)
      values ('courier', v.courier_id, v.id, 'delivery_fee_courier', v_earn, 'أجرة توصيل طلب ' || v.order_number);
    else
      -- cash: the captain holds the whole fee and owes the platform its share
      insert into public.ledger_entries(party_type, party_id, order_id, entry_type, amount, description)
      values ('courier', v.courier_id, v.id, 'delivery_fee_platform', -v_share, 'حصة المنصة من توصيل ' || v.order_number);
    end if;
    insert into public.ledger_entries(party_type, party_id, order_id, entry_type, amount, description)
    values ('platform', null, v.id, 'delivery_fee_platform', v_share, 'حصة المنصة من توصيل ' || v.order_number);
  end if;
end $$;

revoke execute on function public.coupon_quote(text, uuid, numeric, numeric, uuid) from public, anon, authenticated;
revoke execute on function public.store_delivery_discount(uuid, numeric, numeric) from public;
grant execute on function public.store_delivery_discount(uuid, numeric, numeric) to anon, authenticated;
revoke execute on function public.check_coupon(text, uuid, numeric, numeric) from public, anon;
grant execute on function public.check_coupon(text, uuid, numeric, numeric) to authenticated;
revoke execute on function public.place_order(uuid, jsonb, text, uuid, text, text, text, text, timestamptz, text) from public, anon;
grant execute on function public.place_order(uuid, jsonb, text, uuid, text, text, text, text, timestamptz, text) to authenticated;
revoke execute on function public.record_order_finance(uuid) from public, anon, authenticated;
revoke execute on function public.tg_orders_promo_total() from public, anon, authenticated;
