-- =====================================================================
-- وصّللي — business logic.
-- Every action that changes an order goes through one of these functions,
-- so prices, fees, commissions and permissions are always decided on the
-- server, never by the app.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------
create or replace function public.my_role()
returns text language sql stable security definer set search_path = public as $$
  select role from public.profiles where id = auth.uid() and is_active
$$;

-- "Admin team" = the manager (admin) and employees (staff).
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(public.my_role() in ('admin','staff'), false)
$$;

-- The manager only (full control: staff, closing complaints, ...).
create or replace function public.is_manager()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(public.my_role() = 'admin', false)
$$;

-- Section permission: manager always; employee only if granted.
create or replace function public.has_perm(p_perm text)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select role = 'admin' or (role = 'staff' and p_perm = any(permissions))
                   from public.profiles where id = auth.uid() and is_active), false)
$$;

create or replace function public.require_perm(p_perm text)
returns void language plpgsql stable security definer set search_path = public as $$
begin
  if not public.has_perm(p_perm) then
    raise exception 'ليس لديك صلاحية لهذا القسم' using errcode = '42501';
  end if;
end $$;

create or replace function public.owns_store(p_store_id uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.stores s
                 join public.profiles p on p.id = s.owner_id and p.is_active
                 where s.id = p_store_id and s.owner_id = auth.uid())
$$;

create or replace function public.settings()
returns public.platform_settings language sql stable security definer set search_path = public as $$
  select * from public.platform_settings where id
$$;

create or replace function public.distance_m(lat1 double precision, lng1 double precision,
                                             lat2 double precision, lng2 double precision)
returns double precision language sql immutable as $$
  select case when lat1 is null or lat2 is null or lng1 is null or lng2 is null then null else
    2 * 6371000 * asin(sqrt(
      power(sin(radians(lat2 - lat1) / 2), 2) +
      cos(radians(lat1)) * cos(radians(lat2)) * power(sin(radians(lng2 - lng1) / 2), 2)))
  end
$$;

create or replace function public.require_role(p_roles text[])
returns void language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null then
    raise exception 'يجب تسجيل الدخول أولاً' using errcode = '28000';
  end if;
  if public.my_role() is null or not (public.my_role() = any(p_roles)
       or (public.my_role() = 'staff' and 'admin' = any(p_roles))) then
    raise exception 'ليس لديك صلاحية لهذا الإجراء' using errcode = '42501';
  end if;
end $$;

create or replace function public.notify_user(p_user uuid, p_title text, p_body text, p_data jsonb default '{}')
returns void language sql security definer set search_path = public as $$
  insert into public.notifications(user_id, title, body, data)
  select p_user, p_title, p_body, coalesce(p_data, '{}') where p_user is not null
$$;

create or replace function public.raise_alert(p_type text, p_message text, p_order uuid default null,
                                              p_store uuid default null, p_courier uuid default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid;
begin
  insert into public.admin_alerts(type, message, order_id, store_id, courier_id)
  values (p_type, p_message, p_order, p_store, p_courier) returning id into v_id;
  return v_id;
end $$;

create or replace function public.audit(p_action text, p_entity text, p_entity_id uuid, p_details jsonb default '{}')
returns void language sql security definer set search_path = public as $$
  insert into public.audit_log(actor_id, action, entity, entity_id, details)
  values (auth.uid(), p_action, p_entity, p_entity_id, coalesce(p_details, '{}'))
$$;

-- Set a note that the status trigger stores in the order history.
create or replace function public.set_status_note(p_note text)
returns void language sql as $$ select set_config('wassilni.status_note', coalesce(p_note, ''), true) $$;

-- ---------------------------------------------------------------------
-- Triggers
-- ---------------------------------------------------------------------
create or replace function public.tg_touch_updated_at()
returns trigger language plpgsql as $$
begin new.updated_at := now(); return new; end $$;

create trigger orders_touch     before update on public.orders     for each row execute function public.tg_touch_updated_at();
create trigger products_touch   before update on public.products   for each row execute function public.tg_touch_updated_at();
create trigger complaints_touch before update on public.complaints for each row execute function public.tg_touch_updated_at();
create trigger settings_touch   before update on public.platform_settings for each row execute function public.tg_touch_updated_at();

-- Every status change is written to order_status_history automatically.
create or replace function public.tg_order_status_history()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' or new.status is distinct from old.status then
    insert into public.order_status_history(order_id, status, changed_by, notes)
    values (new.id, new.status, auth.uid(), nullif(current_setting('wassilni.status_note', true), ''));
  end if;
  return new;
end $$;
create trigger orders_status_history after insert or update of status on public.orders
  for each row execute function public.tg_order_status_history();

-- New sign-up → profile. If the admin invited this phone as a store owner or
-- captain, the account is linked automatically.
create table public.staff_invites (
  phone           text primary key,
  role            text not null check (role in ('store_owner','courier','admin','staff')),
  permissions     text[] not null default '{}',
  full_name       text not null,
  store_id        uuid references public.stores(id) on delete cascade,
  vehicle_type    text default 'motorcycle' check (vehicle_type in ('motorcycle','car')),
  vehicle_owner   text default 'own' check (vehicle_owner in ('own','company')),
  vehicle_plate   text,
  national_id     text,
  license_number  text,
  license_expiry  date,
  used_by         uuid,
  used_at         timestamptz,
  created_by      uuid,
  created_at      timestamptz not null default now()
);

create or replace function public.tg_handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_phone text := coalesce(new.phone, new.raw_user_meta_data->>'phone');
  v_name  text := coalesce(new.raw_user_meta_data->>'full_name', '');
  v_inv   public.staff_invites;
begin
  if v_phone is not null and v_phone <> '' and left(v_phone, 1) <> '+' then
    v_phone := '+' || v_phone;
  end if;
  select * into v_inv from public.staff_invites where phone = v_phone and used_by is null;

  insert into public.profiles(id, full_name, phone, role, permissions)
  values (new.id, coalesce(nullif(v_inv.full_name, ''), v_name), nullif(v_phone, ''),
          coalesce(v_inv.role, 'customer'), coalesce(v_inv.permissions, '{}'))
  on conflict (id) do nothing;

  if v_inv.phone is not null then
    if v_inv.role = 'store_owner' and v_inv.store_id is not null then
      update public.stores set owner_id = new.id where id = v_inv.store_id;
    elsif v_inv.role = 'courier' then
      insert into public.courier_profiles(user_id, vehicle_type, vehicle_owner, vehicle_plate,
                                          national_id, license_number, license_expiry)
      values (new.id, v_inv.vehicle_type, v_inv.vehicle_owner, v_inv.vehicle_plate,
              v_inv.national_id, v_inv.license_number, v_inv.license_expiry)
      on conflict (user_id) do nothing;
    end if;
    update public.staff_invites set used_by = new.id, used_at = now() where phone = v_inv.phone;
  end if;
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.tg_handle_new_user();

-- Only the manager changes roles, permissions, phone numbers or blocks accounts.
-- (Employees and everyone else can edit their own name / photo only.)
create or replace function public.tg_guard_profile()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_manager() then
    if new.role is distinct from old.role or new.is_active is distinct from old.is_active
       or new.phone is distinct from old.phone or new.permissions is distinct from old.permissions then
      raise exception 'لا يمكنك تعديل هذا الحقل' using errcode = '42501';
    end if;
  end if;
  return new;
end $$;
create trigger profiles_guard before update on public.profiles
  for each row execute function public.tg_guard_profile();

-- Products / offers submitted by a store always start as "pending" review.
create or replace function public.tg_store_submission_pending()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    if tg_table_name = 'products' then
      new.approval_status := 'pending';
      new.created_by := auth.uid();
      perform public.raise_alert('new_product', 'منتج جديد بانتظار الموافقة: ' || new.name, null, new.store_id);
    else
      new.status := 'pending';
      perform public.raise_alert('new_offer', 'عرض جديد بانتظار الموافقة: ' || new.title, null, new.store_id);
    end if;
  end if;
  return new;
end $$;
create trigger products_pending before insert on public.products
  for each row execute function public.tg_store_submission_pending();
create trigger offers_pending before insert on public.offers
  for each row execute function public.tg_store_submission_pending();

-- Store opens → remind customers who left items in that store's cart.
create or replace function public.tg_store_opened()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.is_open and not old.is_open then
    insert into public.notifications(user_id, title, body, data)
    select r.customer_id, 'المتجر الذي اخترته أصبح مفتوحًا!',
           'أضفت منتجات من ' || new.name || ' إلى سلتك، يمكنك الآن إكمال طلبك.',
           jsonb_build_object('type','store_opened','store_id', new.id)
    from public.cart_reminders r where r.store_id = new.id;
    delete from public.cart_reminders where store_id = new.id;
  end if;
  return new;
end $$;
create trigger stores_opened after update of is_open on public.stores
  for each row execute function public.tg_store_opened();

-- Audit admin changes to sensitive tables.
create or replace function public.tg_audit_admin_change()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_id uuid;
begin
  if auth.uid() is not null and public.is_admin() then
    v_id := case when tg_op = 'DELETE' then (to_jsonb(old)->>'id')::uuid
                 else nullif(to_jsonb(new)->>'id', '')::uuid end;
    perform public.audit(lower(tg_op), tg_table_name, v_id,
      jsonb_build_object('old', case when tg_op <> 'INSERT' then to_jsonb(old) end,
                         'new', case when tg_op <> 'DELETE' then to_jsonb(new) end));
  end if;
  return coalesce(new, old);
end $$;
create trigger audit_delivery_fees after insert or update or delete on public.delivery_fees
  for each row execute function public.tg_audit_admin_change();
create trigger audit_service_areas after insert or update or delete on public.service_areas
  for each row execute function public.tg_audit_admin_change();
create trigger audit_stores after insert or update or delete on public.stores
  for each row execute function public.tg_audit_admin_change();
create trigger audit_products after update or delete on public.products
  for each row execute function public.tg_audit_admin_change();
create trigger audit_couriers after update on public.courier_profiles
  for each row execute function public.tg_audit_admin_change();

create or replace function public.tg_audit_settings()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null then
    new.updated_by := auth.uid();
    perform public.audit('update', 'platform_settings', null,
      jsonb_build_object('old', to_jsonb(old), 'new', to_jsonb(new)));
  end if;
  return new;
end $$;
create trigger audit_settings before update on public.platform_settings
  for each row execute function public.tg_audit_settings();

-- ---------------------------------------------------------------------
-- Pricing
-- ---------------------------------------------------------------------
create or replace function public.quote_delivery_fee(p_from uuid, p_to uuid, p_vehicle text default 'motorcycle')
returns numeric language sql stable security definer set search_path = public as $$
  select f.fee from public.delivery_fees f
  join public.service_areas a on a.id = f.from_area_id and a.is_active
  join public.service_areas b on b.id = f.to_area_id and b.is_active
  where f.from_area_id = p_from and f.to_area_id = p_to
    and f.vehicle_type = coalesce(p_vehicle, 'motorcycle') and f.is_active
$$;

-- Best active approved discount for a product (product offer or whole-store offer).
create or replace function public.product_discount_pct(p_product uuid)
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce(max(o.discount_pct), 0)
  from public.products p
  join public.offers o on o.store_id = p.store_id
   and (o.product_id is null or o.product_id = p.id)
   and o.status = 'approved' and now() between o.starts_at and o.ends_at
  where p.id = p_product
$$;

-- ---------------------------------------------------------------------
-- Customer: place an order from one store (one cart = one store)
-- p_items: [{"product_id": "...", "quantity": 2, "notes": "بدون بصل"}]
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
    v_disc := public.product_discount_pct(v_prod.id);
    v_sub  := v_sub + v_prod.price * v_qty;
    v_dtot := v_dtot + round(v_prod.price * v_qty * v_disc / 100, 2);
    v_lines := v_lines || jsonb_build_object(
      'product_id', v_prod.id, 'name', v_prod.name, 'price', v_prod.price, 'disc', v_disc,
      'qty', v_qty, 'line', round(v_prod.price * v_qty * (1 - v_disc / 100), 2),
      'notes', v_item->>'notes');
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

  insert into public.order_items(order_id, product_id, product_name, unit_price, discount_pct, quantity, line_total, notes)
  select v_order.id, (l->>'product_id')::uuid, l->>'name', (l->>'price')::numeric, (l->>'disc')::numeric,
         (l->>'qty')::int, (l->>'line')::numeric, nullif(l->>'notes', '')
  from jsonb_array_elements(v_lines) l;

  delete from public.cart_reminders where customer_id = auth.uid() and store_id = v_store.id;

  if v_store.owner_id is not null then
    perform public.notify_user(v_store.owner_id, 'هناك طلبية من وصّللي',
      'طلب جديد رقم ' || v_order.order_number,
      jsonb_build_object('type','new_order','order_id', v_order.id, 'sound','new_order'));
  end if;
  return v_order;
end $$;

-- Customer can cancel only BEFORE the store accepts (parcels: before pickup).
create or replace function public.customer_cancel_order(p_order_id uuid, p_reason text default null)
returns public.orders language plpgsql security definer set search_path = public as $$
declare v public.orders;
begin
  perform public.require_role(array['customer','admin']);
  select * into v from public.orders where id = p_order_id and customer_id = auth.uid() for update;
  if v.id is null then raise exception 'الطلب غير موجود'; end if;
  if not (
       (v.kind = 'store_order' and v.status = 'pending_store') or
       (v.kind = 'personal_parcel' and v.status in ('pending_review','awaiting_courier'))) then
    raise exception 'لا يمكن إلغاء الطلب بعد قبول المتجر، تواصل مع الدعم';
  end if;
  perform public.set_status_note(coalesce(nullif(trim(p_reason), ''), 'ألغاه الزبون'));
  update public.orders set status = 'cancelled', cancelled_at = now(), cancelled_by = auth.uid(),
         cancelled_by_role = 'customer', cancel_reason = coalesce(nullif(trim(p_reason), ''), 'ألغاه الزبون')
  where id = v.id returning * into v;
  update public.dispatch_offers set status = 'withdrawn', responded_at = now()
   where order_id = v.id and status = 'offered';
  if v.courier_id is not null then
    perform public.notify_user(v.courier_id, 'تم إلغاء المهمة', 'ألغى الزبون الطلب رقم ' || v.order_number,
      jsonb_build_object('type','order_cancelled','order_id', v.id));
  end if;
  if v.kind = 'personal_parcel' then
    perform public.raise_alert('customer_cancelled', 'ألغى الزبون طلب الطرد رقم ' || v.order_number, v.id);
  end if;
  return v;
end $$;

-- Customer: send a personal parcel («اطلب كابتن»)
-- p_pickup / p_dropoff: {"area_id": "...", "text": "...", "lat": 32.4, "lng": 35.0}
create or replace function public.create_parcel_order(
  p_pickup          jsonb,
  p_dropoff         jsonb,
  p_recipient_name  text,
  p_recipient_phone text,
  p_description     text,
  p_size            text,
  p_fragile         boolean,
  p_customer_name   text,
  p_customer_phone  text,
  p_fee_payer       text default 'customer',
  p_payment_method  text default 'cash',
  p_notes           text default null
) returns public.orders language plpgsql security definer set search_path = public as $$
declare
  s       public.platform_settings := public.settings();
  v_from  uuid := (p_pickup->>'area_id')::uuid;
  v_to    uuid := (p_dropoff->>'area_id')::uuid;
  v_fee   numeric;
  v_order public.orders;
begin
  perform public.require_role(array['customer','admin']);
  if not s.personal_parcel_enabled then raise exception 'خدمة إرسال الطرود متوقفة حاليًا'; end if;
  if coalesce(trim(p_description), '') = '' then raise exception 'وصف محتويات الطرد مطلوب'; end if;
  if coalesce(trim(p_recipient_name), '') = '' or coalesce(trim(p_recipient_phone), '') = '' then
    raise exception 'اسم المستلم ورقم هاتفه مطلوبان';
  end if;
  if p_size not in ('small','medium','large','oversized') then raise exception 'حجم الطرد غير صحيح'; end if;
  if p_fee_payer not in ('customer','recipient') then raise exception 'اختر من يدفع رسوم التوصيل'; end if;
  if p_payment_method = 'card' and not s.card_payment_enabled then raise exception 'الدفع بالبطاقة غير متاح حاليًا'; end if;

  if p_size <> 'oversized' then
    v_fee := public.quote_delivery_fee(v_from, v_to, 'motorcycle');
    if v_fee is null then raise exception 'التوصيل غير متاح بين هاتين المنطقتين'; end if;
  elsif not exists (select 1 from public.service_areas where id in (v_from, v_to) and is_active
                    having count(distinct id) = case when v_from = v_to then 1 else 2 end) then
    raise exception 'التوصيل غير متاح بين هاتين المنطقتين';
  end if;

  insert into public.orders(
    kind, status, customer_id, customer_name, customer_phone, recipient_name, recipient_phone,
    pickup_area_id, pickup_text, pickup_lat, pickup_lng,
    dropoff_area_id, dropoff_text, dropoff_lat, dropoff_lng,
    parcel_description, parcel_size, parcel_fragile,
    delivery_fee, total, fee_payer, payment_method, customer_notes)
  values (
    'personal_parcel', case when p_size = 'oversized' then 'pending_review' else 'awaiting_courier' end,
    auth.uid(), trim(p_customer_name), trim(p_customer_phone), trim(p_recipient_name), trim(p_recipient_phone),
    v_from, p_pickup->>'text', (p_pickup->>'lat')::float8, (p_pickup->>'lng')::float8,
    v_to, p_dropoff->>'text', (p_dropoff->>'lat')::float8, (p_dropoff->>'lng')::float8,
    trim(p_description), p_size, coalesce(p_fragile, false),
    coalesce(v_fee, 0), coalesce(v_fee, 0), p_fee_payer, p_payment_method, nullif(trim(p_notes), ''))
  returning * into v_order;

  if p_size = 'oversized' then
    perform public.raise_alert('oversized_parcel',
      'طرد كبير رقم ' || v_order.order_number || ' يحتاج مراجعة وتوفير سيارة. تواصل مع الزبون لتحديد السعر.',
      v_order.id);
  end if;
  return v_order;
end $$;

-- Customer confirms the price the admin set for an oversized parcel.
create or replace function public.customer_confirm_parcel_price(p_order_id uuid)
returns public.orders language plpgsql security definer set search_path = public as $$
declare v public.orders;
begin
  perform public.require_role(array['customer','admin']);
  select * into v from public.orders where id = p_order_id and customer_id = auth.uid() for update;
  if v.id is null or v.status <> 'pending_review' or v.fee_override_at is null then
    raise exception 'لا يوجد سعر بانتظار التأكيد';
  end if;
  perform public.set_status_note('وافق الزبون على السعر ' || v.delivery_fee || ' ₪');
  update public.orders set status = 'awaiting_courier' where id = v.id returning * into v;
  perform public.run_dispatch();
  return v;
end $$;

-- Optional rating after delivery.
create or replace function public.rate_order(p_order_id uuid, p_courier_stars int, p_store_stars int default null,
                                             p_comment text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v public.orders;
begin
  perform public.require_role(array['customer']);
  select * into v from public.orders where id = p_order_id and customer_id = auth.uid();
  if v.id is null or v.status <> 'delivered' then raise exception 'يمكن التقييم بعد التسليم فقط'; end if;
  insert into public.ratings(order_id, customer_id, courier_id, store_id, courier_stars, store_stars, comment)
  values (v.id, auth.uid(), v.courier_id, v.store_id, p_courier_stars, p_store_stars, nullif(trim(p_comment), ''));
  if p_courier_stars is not null and v.courier_id is not null then
    update public.courier_profiles c set
      rating_avg = round((c.rating_avg * c.rating_count + p_courier_stars) / (c.rating_count + 1), 2),
      rating_count = c.rating_count + 1
    where c.user_id = v.courier_id;
  end if;
  if p_store_stars is not null and v.store_id is not null then
    update public.stores st set
      rating_avg = round((st.rating_avg * st.rating_count + p_store_stars) / (st.rating_count + 1), 2),
      rating_count = st.rating_count + 1
    where st.id = v.store_id;
  end if;
end $$;

-- Tracking info for the customer (captain shown only after accepting, hidden after delivery).
create or replace function public.get_order_tracking(p_order_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v public.orders; c record;
begin
  select * into v from public.orders where id = p_order_id
    and (customer_id = auth.uid() or public.is_admin());
  if v.id is null then raise exception 'الطلب غير موجود'; end if;
  if v.courier_id is not null and v.status not in ('delivered','cancelled','rejected') then
    select p.full_name, cp.vehicle_type, cp.current_lat, cp.current_lng, cp.rating_avg
      into c from public.profiles p join public.courier_profiles cp on cp.user_id = p.id
     where p.id = v.courier_id;
  end if;
  return jsonb_build_object(
    'order_id', v.id, 'status', v.status, 'expected_ready_at', v.expected_ready_at,
    'courier', case when c.full_name is not null then jsonb_build_object(
       'name', c.full_name, 'vehicle_type', c.vehicle_type, 'rating', c.rating_avg,
       'lat', case when v.status = 'picked_up' then c.current_lat end,
       'lng', case when v.status = 'picked_up' then c.current_lng end) end,
    'pending_change', (select jsonb_build_object('id', r.id, 'description', r.description,
                         'new_total', r.new_total, 'expires_at', r.expires_at)
                       from public.order_change_requests r
                       where r.order_id = v.id and r.status = 'pending' limit 1));
end $$;

-- ---------------------------------------------------------------------
-- Store actions
-- ---------------------------------------------------------------------
create or replace function public.store_order_for_update(p_order_id uuid)
returns public.orders language plpgsql security definer set search_path = public as $$
declare v public.orders;
begin
  perform public.require_role(array['store_owner','admin']);
  select * into v from public.orders where id = p_order_id for update;
  if v.id is null or not (public.owns_store(v.store_id) or public.is_admin()) then
    raise exception 'الطلب غير موجود';
  end if;
  return v;
end $$;

create or replace function public.store_accept_order(p_order_id uuid, p_prep_minutes int)
returns void language plpgsql security definer set search_path = public as $$
declare v public.orders;
begin
  v := public.store_order_for_update(p_order_id);
  if v.status <> 'pending_store' then raise exception 'تم التعامل مع هذا الطلب مسبقًا'; end if;
  if p_prep_minutes is null or p_prep_minutes < 1 or p_prep_minutes > 240 then
    raise exception 'مدة التجهيز غير صحيحة';
  end if;
  perform public.set_status_note('مدة التجهيز ' || p_prep_minutes || ' دقيقة');
  update public.orders set status = 'preparing', accepted_at = now(), prep_minutes = p_prep_minutes,
    expected_ready_at = greatest(now() + make_interval(mins => p_prep_minutes), coalesce(scheduled_for, now()))
  where id = v.id;
  perform public.run_dispatch();
end $$;

create or replace function public.store_reject_order(p_order_id uuid, p_reason text)
returns void language plpgsql security definer set search_path = public as $$
declare v public.orders; v_store text;
begin
  v := public.store_order_for_update(p_order_id);
  if v.status <> 'pending_store' then raise exception 'تم التعامل مع هذا الطلب مسبقًا'; end if;
  if coalesce(trim(p_reason), '') = '' then raise exception 'يجب اختيار سبب الرفض'; end if;
  perform public.set_status_note('سبب الرفض: ' || p_reason);
  update public.orders set status = 'rejected', reject_reason = trim(p_reason) where id = v.id;
  select name into v_store from public.stores where id = v.store_id;
  perform public.raise_alert('store_rejected',
    'رفض ' || v_store || ' الطلب رقم ' || v.order_number || ' — السبب: ' || p_reason ||
    '. تواصل مع الزبون لتوضيح الأمر أو اقتراح متجر بديل.', v.id, v.store_id);
end $$;

create or replace function public.store_update_prep_time(p_order_id uuid, p_minutes_from_now int)
returns void language plpgsql security definer set search_path = public as $$
declare v public.orders;
begin
  v := public.store_order_for_update(p_order_id);
  if v.status <> 'preparing' then raise exception 'الطلب ليس قيد التجهيز'; end if;
  if p_minutes_from_now < 1 or p_minutes_from_now > 240 then raise exception 'مدة غير صحيحة'; end if;
  update public.orders set expected_ready_at = now() + make_interval(mins => p_minutes_from_now),
                           delay_alerted = false
  where id = v.id;
  perform public.raise_alert('store_delay', 'المتجر حدّث وقت تجهيز الطلب رقم ' || v.order_number ||
    ' إلى ' || p_minutes_from_now || ' دقيقة إضافية', v.id, v.store_id);
end $$;

create or replace function public.store_mark_ready(p_order_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v public.orders;
begin
  v := public.store_order_for_update(p_order_id);
  if v.status <> 'preparing' then raise exception 'الطلب ليس قيد التجهيز'; end if;
  update public.orders set status = 'ready', ready_at = now() where id = v.id;
  perform public.run_dispatch();
end $$;

-- Pickup orders: customer collected it from the store.
create or replace function public.store_mark_collected(p_order_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v public.orders;
begin
  v := public.store_order_for_update(p_order_id);
  if v.fulfillment <> 'pickup' or v.status not in ('ready','preparing') then
    raise exception 'هذا الإجراء لطلبات الاستلام من المتجر فقط';
  end if;
  perform public.set_status_note('استلمه الزبون من المتجر');
  update public.orders set status = 'delivered', delivered_at = now(), payment_status = 'collected',
    ready_at = coalesce(ready_at, now())
  where id = v.id;
  perform public.record_order_finance(v.id);
end $$;

create or replace function public.store_set_open(p_store_id uuid, p_open boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not (public.owns_store(p_store_id) or public.is_admin()) then
    raise exception 'ليس لديك صلاحية لهذا الإجراء' using errcode = '42501';
  end if;
  update public.stores set is_open = p_open where id = p_store_id;
end $$;

create or replace function public.store_set_product_available(p_product_id uuid, p_available boolean)
returns void language plpgsql security definer set search_path = public as $$
declare v_store uuid;
begin
  select store_id into v_store from public.products where id = p_product_id;
  if v_store is null or not (public.owns_store(v_store) or public.is_admin()) then
    raise exception 'ليس لديك صلاحية لهذا الإجراء' using errcode = '42501';
  end if;
  update public.products set is_available = p_available where id = p_product_id;
end $$;

-- Store: «اطلب كابتن» for an order that came from outside the app.
create or replace function public.create_store_courier_request(
  p_store_id        uuid,
  p_dropoff         jsonb,
  p_recipient_name  text,
  p_recipient_phone text,
  p_description     text,
  p_fee_payer       text,
  p_notes           text default null
) returns public.orders language plpgsql security definer set search_path = public as $$
declare
  s       public.platform_settings := public.settings();
  v_store public.stores;
  v_to    uuid := (p_dropoff->>'area_id')::uuid;
  v_fee   numeric;
  v_order public.orders;
begin
  if not (public.owns_store(p_store_id) or public.is_admin()) then
    raise exception 'ليس لديك صلاحية لهذا الإجراء' using errcode = '42501';
  end if;
  if not s.store_courier_request_enabled then raise exception 'الخدمة متوقفة حاليًا'; end if;
  if p_fee_payer not in ('store','recipient') then raise exception 'اختر من يدفع رسوم التوصيل'; end if;
  if coalesce(trim(p_recipient_name), '') = '' or coalesce(trim(p_recipient_phone), '') = '' then
    raise exception 'اسم المستلم ورقم هاتفه مطلوبان';
  end if;
  select * into v_store from public.stores where id = p_store_id;
  v_fee := public.quote_delivery_fee(v_store.area_id, v_to, 'motorcycle');
  if v_fee is null then raise exception 'التوصيل غير متاح لهذه المنطقة'; end if;

  insert into public.orders(
    kind, status, store_id, recipient_name, recipient_phone,
    pickup_area_id, pickup_text, pickup_lat, pickup_lng,
    dropoff_area_id, dropoff_text, dropoff_lat, dropoff_lng,
    parcel_description, delivery_fee, total, fee_payer, customer_notes)
  values (
    'store_courier_request', 'awaiting_courier', v_store.id, trim(p_recipient_name), trim(p_recipient_phone),
    v_store.area_id, v_store.name, v_store.latitude, v_store.longitude,
    v_to, p_dropoff->>'text', (p_dropoff->>'lat')::float8, (p_dropoff->>'lng')::float8,
    nullif(trim(p_description), ''), v_fee, v_fee, p_fee_payer, nullif(trim(p_notes), ''))
  returning * into v_order;
  perform public.run_dispatch();
  return v_order;
end $$;

-- ---------------------------------------------------------------------
-- Captain actions
-- ---------------------------------------------------------------------
create or replace function public.courier_is_busy(p_courier uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.orders
                 where courier_id = p_courier
                   and status in ('preparing','ready','awaiting_courier','picked_up','on_hold'))
$$;

create or replace function public.courier_set_online(p_online boolean)
returns void language plpgsql security definer set search_path = public as $$
declare c public.courier_profiles;
begin
  perform public.require_role(array['courier']);
  select * into c from public.courier_profiles where user_id = auth.uid();
  if c.user_id is null then raise exception 'حساب الكابتن غير مكتمل'; end if;
  if p_online and (not c.is_approved or c.is_suspended) then
    raise exception 'حسابك غير مفعّل حاليًا، تواصل مع الإدارة';
  end if;
  update public.courier_profiles set is_online = p_online where user_id = auth.uid();
  if not p_online then
    update public.dispatch_offers set status = 'declined', responded_at = now()
     where courier_id = auth.uid() and status = 'offered';
  end if;
  perform public.run_dispatch();
end $$;

create or replace function public.courier_update_location(p_lat double precision, p_lng double precision)
returns void language plpgsql security definer set search_path = public as $$
declare v public.orders; s public.platform_settings := public.settings();
begin
  perform public.require_role(array['courier']);
  update public.courier_profiles set current_lat = p_lat, current_lng = p_lng, last_location_at = now()
   where user_id = auth.uid();
  -- "captain is near you" (once per order)
  for v in select * from public.orders where courier_id = auth.uid() and status = 'picked_up'
             and not courier_near_notified and dropoff_lat is not null loop
    if public.distance_m(p_lat, p_lng, v.dropoff_lat, v.dropoff_lng) <= s.courier_near_meters then
      update public.orders set courier_near_notified = true where id = v.id;
      perform public.notify_user(v.customer_id, 'الكابتن اقترب من موقعك',
        'جهّز حالك، طلبك رقم ' || v.order_number || ' صار قريب', jsonb_build_object('type','courier_near','order_id', v.id));
    end if;
  end loop;
end $$;

create or replace function public.courier_accept_offer(p_offer_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare o public.dispatch_offers; v public.orders; v_store public.stores;
begin
  perform public.require_role(array['courier']);
  select * into o from public.dispatch_offers where id = p_offer_id and courier_id = auth.uid() for update;
  if o.id is null then raise exception 'العرض غير موجود'; end if;
  if o.status <> 'offered' or o.expires_at < now() then
    raise exception 'انتهت مهلة قبول هذه المهمة';
  end if;
  if public.courier_is_busy(auth.uid()) then raise exception 'لديك مهمة أخرى قيد التنفيذ'; end if;
  select * into v from public.orders where id = o.order_id for update;
  if v.courier_id is not null or v.status in ('delivered','cancelled','rejected') then
    update public.dispatch_offers set status = 'withdrawn', responded_at = now() where id = o.id;
    raise exception 'المهمة لم تعد متاحة';
  end if;
  update public.dispatch_offers set status = 'accepted', responded_at = now() where id = o.id;
  perform public.set_status_note('تم تعيين الكابتن');
  update public.orders set courier_id = auth.uid(), courier_assigned_at = now() where id = v.id;
  insert into public.order_status_history(order_id, status, changed_by, notes)
  values (v.id, 'courier_assigned', auth.uid(), 'قبل الكابتن المهمة');
  update public.admin_alerts set status = 'resolved', resolved_at = now(),
         resolution_note = 'تم تعيين كابتن تلقائيًا'
   where order_id = v.id and type = 'no_courier' and status = 'open';
  if v.store_id is not null then
    select * into v_store from public.stores where id = v.store_id;
    perform public.notify_user(v_store.owner_id, 'تم قبول مهمة التوصيل',
      'كابتن في الطريق لاستلام الطلب رقم ' || v.order_number, jsonb_build_object('type','courier_assigned','order_id', v.id));
  end if;
end $$;

create or replace function public.courier_decline_offer(p_offer_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.require_role(array['courier']);
  update public.dispatch_offers set status = 'declined', responded_at = now()
   where id = p_offer_id and courier_id = auth.uid() and status = 'offered';
  perform public.run_dispatch();
end $$;

create or replace function public.courier_confirm_pickup(p_order_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v public.orders;
begin
  perform public.require_role(array['courier']);
  select * into v from public.orders where id = p_order_id and courier_id = auth.uid() for update;
  if v.id is null then raise exception 'المهمة غير موجودة'; end if;
  if not ((v.kind = 'store_order' and v.status in ('preparing','ready')) or
          (v.kind <> 'store_order' and v.status = 'awaiting_courier')) then
    raise exception 'لا يمكن تأكيد الاستلام في هذه المرحلة';
  end if;
  update public.orders set status = 'picked_up', picked_up_at = now(), ready_at = coalesce(ready_at, now())
   where id = v.id;
  if v.customer_id is not null then
    perform public.notify_user(v.customer_id, 'الكابتن استلم طلبك',
      'طلبك رقم ' || v.order_number || ' في الطريق إليك', jsonb_build_object('type','picked_up','order_id', v.id));
  end if;
end $$;

-- Money split when an order is completed. Ledger amounts are relative to the
-- platform: positive = the platform owes the party, negative = the party owes the platform.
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

create or replace function public.courier_confirm_delivery(p_order_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v public.orders;
begin
  perform public.require_role(array['courier']);
  select * into v from public.orders where id = p_order_id and courier_id = auth.uid() for update;
  if v.id is null then raise exception 'المهمة غير موجودة'; end if;
  if v.status <> 'picked_up' then raise exception 'يجب تأكيد الاستلام أولاً'; end if;
  update public.orders set status = 'delivered', delivered_at = now(), payment_status = 'collected'
   where id = v.id;
  perform public.record_order_finance(v.id);
  if v.kind = 'personal_parcel' then
    perform public.notify_user(v.customer_id, 'تم تسليم الطرد',
      'تم تسليم طردك رقم ' || v.order_number || ' بنجاح', jsonb_build_object('type','delivered','order_id', v.id));
  end if;
  perform public.run_dispatch();
end $$;

create or replace function public.courier_report_issue(p_order_id uuid, p_message text)
returns void language plpgsql security definer set search_path = public as $$
declare v public.orders;
begin
  perform public.require_role(array['courier']);
  select * into v from public.orders where id = p_order_id and courier_id = auth.uid();
  if v.id is null then raise exception 'المهمة غير موجودة'; end if;
  perform public.raise_alert('courier_issue', 'بلاغ من الكابتن عن الطلب رقم ' || v.order_number || ': ' || p_message,
                             v.id, v.store_id, auth.uid());
end $$;

-- ---------------------------------------------------------------------
-- Auto-dispatch engine. Runs every few seconds (pg_cron) and after every
-- order action. Sends each order to the nearest free captain; 20 seconds to
-- accept; then the next nearest; admin alerted when nobody is available.
-- ---------------------------------------------------------------------
alter table public.orders add column dispatch_round_at timestamptz not null default now();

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
              and o.expected_ready_at - make_interval(mins => s.dispatch_lead_minutes) <= now())))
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

-- ---------------------------------------------------------------------
-- Admin actions
-- ---------------------------------------------------------------------
create or replace function public.admin_cancel_order(p_order_id uuid, p_reason text)
returns void language plpgsql security definer set search_path = public as $$
declare v public.orders;
begin
  perform public.require_role(array['admin']);
  perform public.require_perm('orders');
  if coalesce(trim(p_reason), '') = '' then raise exception 'سبب الإلغاء مطلوب'; end if;
  select * into v from public.orders where id = p_order_id for update;
  if v.status in ('delivered','cancelled','rejected') then raise exception 'الطلب منتهي'; end if;
  perform public.set_status_note('ألغته الإدارة: ' || p_reason);
  update public.orders set status = 'cancelled', cancelled_at = now(), cancelled_by = auth.uid(),
         cancelled_by_role = 'admin', cancel_reason = trim(p_reason) where id = v.id;
  update public.dispatch_offers set status = 'withdrawn', responded_at = now()
   where order_id = v.id and status = 'offered';
  update public.order_change_requests set status = 'expired', responded_at = now()
   where order_id = v.id and status = 'pending';
  perform public.notify_user(v.customer_id, 'تم إلغاء طلبك', 'تم إلغاء الطلب رقم ' || v.order_number || ': ' || p_reason,
                             jsonb_build_object('type','order_cancelled','order_id', v.id));
  perform public.notify_user(v.courier_id, 'تم إلغاء المهمة', 'ألغت الإدارة الطلب رقم ' || v.order_number,
                             jsonb_build_object('type','order_cancelled','order_id', v.id));
  perform public.audit('cancel_order', 'orders', v.id, jsonb_build_object('reason', p_reason));
end $$;

create or replace function public.admin_resolve_alert(p_alert_id uuid, p_note text)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.require_role(array['admin']);
  perform public.require_perm('orders');
  if coalesce(trim(p_note), '') = '' then raise exception 'سجّل الإجراء الذي اتخذته'; end if;
  update public.admin_alerts set status = 'resolved', resolution_note = trim(p_note),
         resolved_by = auth.uid(), resolved_at = now()
   where id = p_alert_id and status = 'open';
end $$;

-- Oversized parcel: admin agrees price with the customer by phone, then the customer confirms in the app.
create or replace function public.admin_set_parcel_price(p_order_id uuid, p_fee numeric, p_vehicle text, p_reason text)
returns void language plpgsql security definer set search_path = public as $$
declare v public.orders;
begin
  perform public.require_role(array['admin']);
  perform public.require_perm('orders');
  if p_fee is null or p_fee < 0 then raise exception 'سعر غير صحيح'; end if;
  if coalesce(trim(p_reason), '') = '' then raise exception 'سبب تعديل السعر مطلوب'; end if;
  select * into v from public.orders where id = p_order_id for update;
  if v.id is null or v.status not in ('pending_review','awaiting_courier') or v.courier_id is not null then
    raise exception 'لا يمكن تعديل سعر هذا الطلب الآن';
  end if;
  update public.orders set delivery_fee = p_fee, total = subtotal - discount_total + p_fee,
         vehicle_type = coalesce(p_vehicle, vehicle_type), fee_override_reason = trim(p_reason),
         fee_override_by = auth.uid(), fee_override_at = now(),
         status = case when status = 'awaiting_courier' then 'pending_review' else status end
   where id = v.id;
  perform public.notify_user(v.customer_id, 'تم تحديد سعر التوصيل',
    'سعر توصيل طردك رقم ' || v.order_number || ' هو ' || p_fee || ' ₪. افتح التطبيق لتأكيد الطلب.',
    jsonb_build_object('type','price_set','order_id', v.id));
  perform public.audit('set_parcel_price', 'orders', v.id,
    jsonb_build_object('old_fee', v.delivery_fee, 'new_fee', p_fee, 'reason', p_reason, 'vehicle', p_vehicle));
end $$;

-- Admin proposes a change; nothing changes until the customer approves.
create or replace function public.admin_propose_change(p_order_id uuid, p_description text, p_new_total numeric)
returns uuid language plpgsql security definer set search_path = public as $$
declare v public.orders; s public.platform_settings := public.settings(); v_id uuid;
begin
  perform public.require_role(array['admin']);
  perform public.require_perm('orders');
  select * into v from public.orders where id = p_order_id for update;
  if v.status not in ('pending_store','preparing','ready','awaiting_courier','rejected') then
    raise exception 'لا يمكن تعديل الطلب في هذه المرحلة';
  end if;
  if exists (select 1 from public.order_change_requests where order_id = v.id and status = 'pending') then
    raise exception 'يوجد تعديل بانتظار رد الزبون';
  end if;
  insert into public.order_change_requests(order_id, proposed_by, description, new_total, expires_at)
  values (v.id, auth.uid(), trim(p_description), p_new_total,
          now() + make_interval(mins => s.modified_order_timeout_minutes))
  returning id into v_id;
  perform public.set_status_note('بانتظار موافقة الزبون على تعديل: ' || p_description);
  update public.orders set status_before_hold = status, status = 'on_hold' where id = v.id;
  perform public.notify_user(v.customer_id, 'تعديل مقترح على طلبك',
    p_description || coalesce(' — الإجمالي الجديد ' || p_new_total || ' ₪', ''),
    jsonb_build_object('type','change_request','order_id', v.id, 'request_id', v_id));
  perform public.audit('propose_change', 'orders', v.id, jsonb_build_object('description', p_description, 'new_total', p_new_total));
  return v_id;
end $$;

-- Customer answers in the app (or admin records a phone answer).
create or replace function public.respond_change_request(p_request_id uuid, p_approve boolean)
returns void language plpgsql security definer set search_path = public as $$
declare r public.order_change_requests; v public.orders; v_new_sub numeric;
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
  perform public.audit('respond_change', 'order_change_requests', r.id, jsonb_build_object('approve', p_approve));
end $$;

create or replace function public.admin_redispatch(p_order_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v public.orders;
begin
  perform public.require_role(array['admin']);
  perform public.require_perm('orders');
  select * into v from public.orders where id = p_order_id for update;
  if v.status in ('picked_up','delivered','cancelled','rejected') then
    raise exception 'لا يمكن إعادة توزيع هذا الطلب';
  end if;
  update public.dispatch_offers set status = 'withdrawn', responded_at = now()
   where order_id = v.id and status = 'offered';
  if v.courier_id is not null then
    perform public.notify_user(v.courier_id, 'تم سحب المهمة', 'أعادت الإدارة توزيع الطلب رقم ' || v.order_number, '{}');
  end if;
  update public.orders set courier_id = null, courier_assigned_at = null, dispatch_round_at = now() where id = v.id;
  perform public.audit('redispatch', 'orders', v.id, jsonb_build_object('previous_courier', v.courier_id));
  perform public.run_dispatch();
end $$;

create or replace function public.admin_assign_courier(p_order_id uuid, p_courier_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v public.orders;
begin
  perform public.require_role(array['admin']);
  perform public.require_perm('orders');
  select * into v from public.orders where id = p_order_id for update;
  if v.status in ('picked_up','delivered','cancelled','rejected') then raise exception 'لا يمكن تعيين كابتن لهذا الطلب'; end if;
  if public.courier_is_busy(p_courier_id) then raise exception 'الكابتن لديه مهمة أخرى'; end if;
  update public.dispatch_offers set status = 'withdrawn', responded_at = now()
   where order_id = v.id and status = 'offered';
  update public.orders set courier_id = p_courier_id, courier_assigned_at = now() where id = v.id;
  insert into public.order_status_history(order_id, status, changed_by, notes)
  values (v.id, 'courier_assigned', auth.uid(), 'تعيين يدوي من الإدارة');
  perform public.notify_user(p_courier_id, 'مهمة جديدة من الإدارة', 'تم تعيينك للطلب رقم ' || v.order_number,
                             jsonb_build_object('type','assigned','order_id', v.id));
  perform public.audit('assign_courier', 'orders', v.id, jsonb_build_object('courier', p_courier_id));
end $$;

create or replace function public.admin_review_product(p_product_id uuid, p_approve boolean, p_reason text default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.require_role(array['admin']);
  perform public.require_perm('stores');
  update public.products set approval_status = case when p_approve then 'approved' else 'rejected' end,
         rejection_reason = case when p_approve then null else p_reason end
   where id = p_product_id;
end $$;

create or replace function public.admin_review_offer(p_offer_id uuid, p_approve boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.require_role(array['admin']);
  perform public.require_perm('offers');
  update public.offers set status = case when p_approve then 'approved' else 'rejected' end,
         reviewed_by = auth.uid(), reviewed_at = now()
   where id = p_offer_id;
  perform public.audit('review_offer', 'offers', p_offer_id, jsonb_build_object('approve', p_approve));
end $$;

-- Home screen numbers for the admin dashboard.
create or replace function public.admin_dashboard_stats()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_today timestamptz := date_trunc('day', now() at time zone 'Asia/Hebron') at time zone 'Asia/Hebron';
begin
  perform public.require_role(array['admin']);
  return jsonb_build_object(
    'new_orders',        (select count(*) from public.orders where status in ('pending_store','pending_review')),
    'active_orders',     (select count(*) from public.orders where status in ('preparing','ready','awaiting_courier','picked_up','on_hold')),
    'open_stores',       (select count(*) from public.stores where is_open and is_approved and not is_suspended),
    'online_couriers',   (select count(*) from public.courier_profiles where is_online and not is_suspended),
    'free_couriers',     (select count(*) from public.courier_profiles cp where is_online and not is_suspended
                            and not public.courier_is_busy(cp.user_id)),
    'open_alerts',       (select count(*) from public.admin_alerts where status = 'open'),
    'today_orders',      (select count(*) from public.orders where created_at >= v_today),
    'today_delivered',   (select count(*) from public.orders where status = 'delivered' and delivered_at >= v_today),
    'today_sales',       (select coalesce(sum(total), 0) from public.orders where status = 'delivered' and delivered_at >= v_today),
    'today_platform_revenue', (select coalesce(sum(amount), 0) from public.ledger_entries
                               where party_type = 'platform' and created_at >= v_today),
    'pending_products',  (select count(*) from public.products where approval_status = 'pending'),
    'pending_offers',    (select count(*) from public.offers where status = 'pending'),
    'open_complaints',   (select count(*) from public.complaints where status in ('new','in_review','awaiting_reply'))
  );
end $$;

-- Balances per party between two dates (monthly statements).
create or replace function public.admin_finance_report(p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['admin']);
  perform public.require_perm('finance');
  return jsonb_build_object(
    'platform', (select jsonb_build_object(
        'commissions', coalesce(sum(amount) filter (where entry_type = 'store_commission'), 0),
        'delivery_share', coalesce(sum(amount) filter (where entry_type = 'delivery_fee_platform'), 0),
        'ads', coalesce(sum(amount) filter (where entry_type = 'ad_revenue'), 0),
        'total', coalesce(sum(amount), 0))
      from public.ledger_entries where party_type = 'platform'
        and created_at::date between p_from and p_to),
    'stores', coalesce((select jsonb_agg(x order by x->>'name') from (
        select jsonb_build_object('id', st.id, 'name', st.name,
          'orders', (select count(*) from public.orders o where o.store_id = st.id and o.status = 'delivered'
                       and o.kind = 'store_order' and o.delivered_at::date between p_from and p_to),
          'sales', (select coalesce(sum(o.subtotal - o.discount_total), 0) from public.orders o where o.store_id = st.id
                       and o.status = 'delivered' and o.kind = 'store_order' and o.delivered_at::date between p_from and p_to),
          'balance', coalesce(sum(l.amount), 0)) as x
        from public.stores st
        left join public.ledger_entries l on l.party_type = 'store' and l.party_id = st.id
          and l.created_at::date between p_from and p_to
        group by st.id) t), '[]'),
    'couriers', coalesce((select jsonb_agg(x order by x->>'name') from (
        select jsonb_build_object('id', p.id, 'name', p.full_name,
          'deliveries', (select count(*) from public.orders o where o.courier_id = p.id and o.status = 'delivered'
                           and o.delivered_at::date between p_from and p_to),
          'earnings', (select coalesce(sum(o.courier_earning), 0) from public.orders o where o.courier_id = p.id
                           and o.status = 'delivered' and o.delivered_at::date between p_from and p_to),
          'balance', coalesce(sum(l.amount), 0)) as x
        from public.profiles p
        left join public.ledger_entries l on l.party_type = 'courier' and l.party_id = p.id
          and l.created_at::date between p_from and p_to
        where p.role = 'courier'
        group by p.id) t), '[]')
  );
end $$;

create or replace function public.admin_record_settlement(p_party_type text, p_party_id uuid, p_from date, p_to date,
                                                          p_amount numeric, p_method text, p_notes text default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.require_role(array['admin']);
  perform public.require_perm('finance');
  insert into public.settlements(party_type, party_id, period_start, period_end, amount, method, notes, created_by)
  values (p_party_type, p_party_id, p_from, p_to, p_amount, p_method, p_notes, auth.uid());
  -- settling moves the party balance back toward zero
  insert into public.ledger_entries(party_type, party_id, entry_type, amount, description, created_by)
  values (p_party_type, p_party_id,
          case when p_amount >= 0 then 'settlement_paid' else 'settlement_received' end,
          -p_amount, 'تسوية ' || p_from || ' إلى ' || p_to, auth.uid());
  perform public.audit('settlement', p_party_type, p_party_id, jsonb_build_object('amount', p_amount, 'method', p_method));
end $$;

-- Customer / store / captain opens a complaint
create or replace function public.submit_complaint(p_subject text, p_body text, p_category text default 'other',
                                                   p_order_id uuid default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid; v_no bigint;
begin
  perform public.require_role(array['customer','store_owner','courier']);
  if coalesce(trim(p_body), '') = '' then raise exception 'اكتب تفاصيل الشكوى'; end if;
  if p_order_id is not null and not exists (
       select 1 from public.orders o where o.id = p_order_id
         and (o.customer_id = auth.uid() or o.courier_id = auth.uid() or public.owns_store(o.store_id))) then
    raise exception 'الطلب غير موجود';
  end if;
  insert into public.complaints(submitted_by, submitter_role, order_id, category, subject)
  values (auth.uid(), public.my_role(), p_order_id, p_category, coalesce(nullif(trim(p_subject), ''), 'شكوى'))
  returning id, complaint_number into v_id, v_no;
  insert into public.complaint_messages(complaint_id, author_id, body) values (v_id, auth.uid(), trim(p_body));
  perform public.raise_alert('complaint', 'شكوى جديدة رقم ' || v_no || ': ' || coalesce(p_subject, ''), p_order_id);
  return v_id;
end $$;

-- Public, safe-to-read settings for the apps
create or replace view public.public_settings as
  select platform_name, platform_slogan, logo_url, support_whatsapp, support_message,
         card_payment_enabled, car_delivery_enabled, personal_parcel_enabled, store_courier_request_enabled,
         courier_accept_timeout_seconds
  from public.platform_settings where id;

-- =====================================================================
-- Phase 2: staff & permissions, store deletion, captain pay modes,
-- settlement cycles, captain wallet and store account.
-- =====================================================================

-- Only the manager closes a complaint for good (employees reply / follow up / forward).
create or replace function public.tg_guard_complaint_close()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'closed' and old.status is distinct from 'closed'
     and auth.uid() is not null and not public.is_manager() then
    raise exception 'إغلاق الشكوى نهائيًا من صلاحية المدير فقط' using errcode = '42501';
  end if;
  return new;
end $$;
create trigger complaints_close_guard before update on public.complaints
  for each row execute function public.tg_guard_complaint_close();

-- Settlement period that contains a day. Weeks run Saturday → Friday.
create or replace function public.settlement_period(p_cycle text, p_day date default null)
returns table(period_start date, period_end date) language sql stable as $$
  with d as (select coalesce(p_day, (now() at time zone 'Asia/Hebron')::date) as day)
  select case when p_cycle = 'weekly' then d.day - ((extract(dow from d.day)::int + 1) % 7)
              else date_trunc('month', d.day)::date end,
         case when p_cycle = 'weekly' then d.day - ((extract(dow from d.day)::int + 1) % 7) + 6
              else (date_trunc('month', d.day) + interval '1 month - 1 day')::date end
  from d
$$;

-- Company-vehicle captains in "daily wage" mode: credit the wage once for
-- every day they delivered at least one order. Runs nightly; admin can re-run.
create or replace function public.credit_daily_wages(p_day date default null)
returns int language plpgsql security definer set search_path = public as $$
declare
  s     public.platform_settings := public.settings();
  v_day date := coalesce(p_day, (now() at time zone 'Asia/Hebron')::date - 1);
  r     record;
  v_n   int := 0; v_rows int;
begin
  if auth.uid() is not null then perform public.require_perm('finance'); end if;
  if s.company_courier_pay_mode <> 'daily_wage' then return 0; end if;
  for r in
    select c.user_id, coalesce(c.daily_wage, s.company_courier_daily_wage) as wage
    from public.courier_profiles c
    where c.vehicle_owner = 'company'
      and exists (select 1 from public.orders o where o.courier_id = c.user_id and o.status = 'delivered'
                  and (o.delivered_at at time zone 'Asia/Hebron')::date = v_day)
  loop
    continue when r.wage <= 0;
    insert into public.ledger_entries(party_type, party_id, entry_type, amount, description, wage_day)
    values ('courier', r.user_id, 'daily_wage', r.wage, 'أجرة يومية ' || v_day, v_day)
    on conflict (party_type, party_id, wage_day) where entry_type = 'daily_wage' do nothing;
    get diagnostics v_rows = row_count;
    if v_rows > 0 then
      insert into public.ledger_entries(party_type, party_id, entry_type, amount, description, wage_day)
      values ('platform', null, 'daily_wage', -r.wage, 'أجرة يومية لكابتن ' || v_day, v_day);
      v_n := v_n + 1;
    end if;
  end loop;
  return v_n;
end $$;

-- Statement for one store or captain over a period (admin, finance permission).
create or replace function public.admin_party_statement(p_party_type text, p_party_id uuid, p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_open numeric; v_moves numeric;
begin
  perform public.require_perm('finance');
  select coalesce(sum(amount), 0) into v_open from public.ledger_entries
   where party_type = p_party_type and party_id = p_party_id
     and (created_at at time zone 'Asia/Hebron')::date < p_from;
  select coalesce(sum(amount), 0) into v_moves from public.ledger_entries
   where party_type = p_party_type and party_id = p_party_id
     and (created_at at time zone 'Asia/Hebron')::date between p_from and p_to;
  return jsonb_build_object(
    'opening', v_open, 'movements', v_moves, 'closing', v_open + v_moves,
    'by_type', coalesce((select jsonb_object_agg(entry_type, total) from (
        select entry_type, sum(amount) as total from public.ledger_entries
         where party_type = p_party_type and party_id = p_party_id
           and (created_at at time zone 'Asia/Hebron')::date between p_from and p_to
         group by entry_type) t), '{}'),
    'settlements', coalesce((select jsonb_agg(jsonb_build_object('date', created_at, 'amount', amount,
                              'method', method, 'notes', notes) order by created_at)
        from public.settlements where party_type = p_party_type and party_id = p_party_id
          and period_end >= p_from and period_start <= p_to), '[]'));
end $$;

-- ---- Staff (manager only) ---------------------------------------------------
create or replace function public.admin_set_staff(p_phone text, p_full_name text, p_permissions text[])
returns text language plpgsql security definer set search_path = public as $$
declare
  v_phone text := regexp_replace(coalesce(p_phone, ''), '[^0-9+]', '', 'g');
  v_perms text[] := coalesce(p_permissions, '{}');
  v_prof  public.profiles;
begin
  if not public.is_manager() then
    raise exception 'إدارة الموظفين من صلاحية المدير فقط' using errcode = '42501';
  end if;
  if exists (select 1 from unnest(v_perms) p
             where p not in ('orders','stores','couriers','offers','complaints','finance','settings')) then
    raise exception 'صلاحية غير معروفة';
  end if;
  if v_phone = '' then raise exception 'رقم الهاتف مطلوب'; end if;
  if left(v_phone, 1) <> '+' then
    v_phone := case when left(v_phone, 1) = '0' then '+970' || substr(v_phone, 2) else '+' || v_phone end;
  end if;
  select * into v_prof from public.profiles where phone = v_phone;
  if v_prof.id is not null then
    if v_prof.role in ('store_owner','courier','admin') then
      raise exception 'هذا الرقم مسجل بدور آخر';
    end if;
    update public.profiles set role = 'staff', permissions = v_perms,
           full_name = coalesce(nullif(trim(p_full_name), ''), full_name)
     where id = v_prof.id;
    perform public.audit('set_staff', 'profile', v_prof.id, jsonb_build_object('permissions', v_perms));
    return 'updated';
  end if;
  insert into public.staff_invites(phone, role, full_name, permissions, created_by)
  values (v_phone, 'staff', coalesce(trim(p_full_name), ''), v_perms, auth.uid())
  on conflict (phone) do update set role = 'staff', full_name = excluded.full_name,
                                    permissions = excluded.permissions, used_by = null, used_at = null;
  perform public.audit('invite_staff', 'staff_invite', null, jsonb_build_object('phone', v_phone, 'permissions', v_perms));
  return 'invited';
end $$;

create or replace function public.admin_remove_staff(p_user_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_manager() then
    raise exception 'إدارة الموظفين من صلاحية المدير فقط' using errcode = '42501';
  end if;
  update public.profiles set role = 'customer', permissions = '{}' where id = p_user_id and role = 'staff';
  perform public.audit('remove_staff', 'profile', p_user_id, '{}');
end $$;

-- ---- Delete a store. With order history it is archived (hidden everywhere) ---
create or replace function public.admin_delete_store(p_store_id uuid)
returns text language plpgsql security definer set search_path = public as $$
begin
  perform public.require_role(array['admin']);
  perform public.require_perm('stores');
  if exists (select 1 from public.orders where store_id = p_store_id) then
    update public.stores set is_archived = true, is_suspended = true, is_open = false, is_featured = false
     where id = p_store_id;
    perform public.audit('archive_store', 'store', p_store_id, '{}');
    return 'archived';
  end if;
  delete from public.stores where id = p_store_id;
  perform public.audit('delete_store', 'store', p_store_id, '{}');
  return 'deleted';
end $$;

-- ---- Captain wallet: balance + daily totals, no order numbers or details ------
create or replace function public.courier_wallet()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare s public.platform_settings := public.settings(); p record;
begin
  perform public.require_role(array['courier']);
  select * into p from public.settlement_period(s.courier_settlement_cycle);
  return jsonb_build_object(
    'balance', (select coalesce(sum(amount), 0) from public.ledger_entries
                 where party_type = 'courier' and party_id = auth.uid()),
    'period_start', p.period_start, 'period_end', p.period_end,
    'period_deliveries', (select count(*) from public.orders where courier_id = auth.uid() and status = 'delivered'
                            and (delivered_at at time zone 'Asia/Hebron')::date between p.period_start and p.period_end),
    'days', coalesce((select jsonb_agg(d order by d->>'day' desc) from (
        select jsonb_build_object('day', day, 'deliveries', deliveries, 'amount', amount) as d from (
          select (l.created_at at time zone 'Asia/Hebron')::date as day,
                 count(distinct l.order_id) as deliveries, sum(l.amount) as amount
          from public.ledger_entries l
          where l.party_type = 'courier' and l.party_id = auth.uid()
            and l.entry_type not in ('settlement_paid','settlement_received')
          group by 1 order by 1 desc limit 60) x) y), '[]'),
    'settlements', coalesce((select jsonb_agg(jsonb_build_object('date', created_at, 'amount', amount, 'method', method)
                               order by created_at desc)
        from public.settlements where party_type = 'courier' and party_id = auth.uid()), '[]'));
end $$;

-- ---- Store account: invoice totals per period + settlements (no commission) ---
create or replace function public.store_account(p_store_id uuid, p_from date default null, p_to date default null)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare s public.platform_settings := public.settings(); v_from date; v_to date;
begin
  if not (public.owns_store(p_store_id) or public.is_admin()) then
    raise exception 'ليس لديك صلاحية لهذا الإجراء' using errcode = '42501';
  end if;
  select coalesce(p_from, period_start), coalesce(p_to, period_end) into v_from, v_to
    from public.settlement_period(s.store_settlement_cycle);
  return jsonb_build_object(
    'period_start', v_from, 'period_end', v_to, 'cycle', s.store_settlement_cycle,
    'orders', (select count(*) from public.orders where store_id = p_store_id and kind = 'store_order'
                and status = 'delivered' and (delivered_at at time zone 'Asia/Hebron')::date between v_from and v_to),
    'products_total', (select coalesce(sum(subtotal - discount_total), 0) from public.orders
                where store_id = p_store_id and kind = 'store_order' and status = 'delivered'
                  and (delivered_at at time zone 'Asia/Hebron')::date between v_from and v_to),
    'settlements', coalesce((select jsonb_agg(jsonb_build_object('date', created_at, 'amount', amount,
                              'method', method, 'period_start', period_start, 'period_end', period_end)
                              order by created_at desc)
        from public.settlements where party_type = 'store' and party_id = p_store_id), '[]'));
end $$;

-- ---- Captain "today" card: deliveries, missed offers, acceptance rate, today's earnings ----
-- Totals only (no per-order earnings). Acceptance rate is over the last 30 days.
create or replace function public.courier_today()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_today date := (now() at time zone 'Asia/Hebron')::date; acc int; tot int;
begin
  perform public.require_role(array['courier']);
  select count(*) filter (where status = 'accepted'),
         count(*) filter (where status in ('accepted','declined','expired'))
    into acc, tot
    from public.dispatch_offers
   where courier_id = auth.uid() and offered_at > now() - interval '30 days';
  return jsonb_build_object(
    'delivered', (select count(*) from public.orders where courier_id = auth.uid() and status = 'delivered'
                    and (delivered_at at time zone 'Asia/Hebron')::date = v_today),
    'missed', (select count(*) from public.dispatch_offers where courier_id = auth.uid()
                 and status in ('declined','expired') and (offered_at at time zone 'Asia/Hebron')::date = v_today),
    'acceptance_pct', case when tot = 0 then null else round(100.0 * acc / tot) end,
    'earned', (select coalesce(sum(courier_earning), 0) from public.orders where courier_id = auth.uid()
                 and status = 'delivered' and (delivered_at at time zone 'Asia/Hebron')::date = v_today)
              + (select coalesce(sum(amount), 0) from public.ledger_entries where party_type = 'courier'
                   and party_id = auth.uid() and entry_type = 'daily_wage' and wage_day = v_today));
end $$;
