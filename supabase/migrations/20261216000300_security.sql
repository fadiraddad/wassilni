-- =====================================================================
-- وصّللي — Row Level Security
-- Rule: protection lives in the database, not in hidden buttons.
--   customer → own orders, addresses, complaints
--   store    → own store, products, orders (WITHOUT customer phone/location)
--   captain  → own tasks and offers
--   admin    → everything
-- Order changes happen only through the functions in the previous file.
-- =====================================================================

-- Enable RLS on every table
do $$ declare t text; begin
  for t in select tablename from pg_tables where schemaname = 'public' loop
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;

-- ---- settings: admin only (apps read the public_settings view) -------
create policy settings_read on public.platform_settings for select using (public.is_admin());
create policy settings_admin on public.platform_settings for update
  using (public.has_perm('settings')) with check (public.has_perm('settings'));

-- ---- profiles ---------------------------------------------------------
create policy profiles_self_read on public.profiles for select using (id = auth.uid() or public.is_admin());
create policy profiles_self_update on public.profiles for update using (id = auth.uid() or public.is_admin())
  with check (id = auth.uid() or public.is_admin());
create policy profiles_admin_insert on public.profiles for insert with check (public.is_admin());

-- ---- areas / fees / categories: everyone reads, admin writes -----------
create policy areas_read on public.service_areas for select using (is_active or public.is_admin());
create policy areas_admin on public.service_areas for all using (public.has_perm('settings')) with check (public.has_perm('settings'));
create policy fees_read on public.delivery_fees for select using (is_active or public.is_admin());
create policy fees_admin on public.delivery_fees for all using (public.has_perm('settings')) with check (public.has_perm('settings'));
create policy store_categories_read on public.store_categories for select using (is_active or public.is_admin());
create policy store_categories_admin on public.store_categories for all using (public.has_perm('stores')) with check (public.has_perm('stores'));

-- ---- addresses: own -----------------------------------------------------
create policy addresses_own on public.addresses for all
  using (customer_id = auth.uid() or public.is_admin())
  with check (customer_id = auth.uid() or public.is_admin());

-- ---- stores ---------------------------------------------------------------
-- Customers read public_stores, owners read my_stores (no commission). The table: admin team.
create policy stores_team_read on public.stores for select using (public.is_admin());
create policy stores_admin on public.stores for all using (public.has_perm('stores')) with check (public.has_perm('stores'));

create policy store_areas_read on public.store_service_areas for select using (true);
create policy store_areas_admin on public.store_service_areas for all using (public.has_perm('stores')) with check (public.has_perm('stores'));
create policy store_hours_read on public.store_hours for select using (true);
create policy store_hours_admin on public.store_hours for all using (public.has_perm('stores')) with check (public.has_perm('stores'));
create policy product_categories_read on public.product_categories for select using (true);
create policy product_categories_admin on public.product_categories for all using (public.has_perm('stores')) with check (public.has_perm('stores'));

-- ---- products ---------------------------------------------------------------
create or replace function public.store_is_visible(p_store_id uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.stores s where s.id = p_store_id and s.is_approved and not s.is_suspended)
$$;
create policy products_public_read on public.products for select using (
  (approval_status = 'approved' and public.store_is_visible(store_id))
  or public.owns_store(store_id) or public.is_admin());
-- The admin team builds each store's menu (products, photos, prices).
-- The store itself only marks items unavailable (store_set_product_available).
create policy products_admin on public.products for all using (public.has_perm('stores')) with check (public.has_perm('stores'));

-- ---- offers -------------------------------------------------------------------
create policy offers_public_read on public.offers for select using (
  (status = 'approved' and now() between starts_at and ends_at) or public.owns_store(store_id) or public.is_admin());
create policy offers_store_insert on public.offers for insert with check (public.owns_store(store_id) or public.is_admin());
create policy offers_admin on public.offers for all using (public.has_perm('offers')) with check (public.has_perm('offers'));

-- ---- captains -----------------------------------------------------------------
-- Captains read my_courier (no vehicle type / percentage). The table: admin team.
create policy couriers_team_read on public.courier_profiles for select using (public.is_admin());
create policy couriers_admin on public.courier_profiles for all using (public.has_perm('couriers')) with check (public.has_perm('couriers'));

-- ---- orders ---------------------------------------------------------------------
-- No insert/update policy for non-admins: everything goes through functions.
create policy orders_customer_read on public.orders for select using (customer_id = auth.uid());
create policy orders_courier_read on public.orders for select using (courier_id = auth.uid());
create policy orders_team_read on public.orders for select using (public.is_admin());
create policy orders_admin on public.orders for update using (public.has_perm('orders')) with check (public.has_perm('orders'));

create policy order_items_read on public.order_items for select using (
  exists (select 1 from public.orders o where o.id = order_id
          and (o.customer_id = auth.uid() or o.courier_id = auth.uid() or public.owns_store(o.store_id)))
  or public.is_admin());
create policy order_items_admin on public.order_items for all using (public.is_admin()) with check (public.is_admin());

create policy order_history_read on public.order_status_history for select using (
  exists (select 1 from public.orders o where o.id = order_id
          and (o.customer_id = auth.uid() or o.courier_id = auth.uid()))
  or public.is_admin());

create policy offers_courier_read on public.dispatch_offers for select using (courier_id = auth.uid() or public.is_admin());

create policy change_requests_read on public.order_change_requests for select using (
  exists (select 1 from public.orders o where o.id = order_id and o.customer_id = auth.uid()) or public.is_admin());

-- ---- admin-only tables ----------------------------------------------------------
create policy alerts_admin on public.admin_alerts for all using (public.is_admin()) with check (public.is_admin());
create policy audit_admin on public.audit_log for select using (public.is_admin());
create policy invites_read on public.staff_invites for select using (public.is_admin());
create policy invites_admin on public.staff_invites for all using (
  public.is_manager() or (role = 'store_owner' and public.has_perm('stores')) or (role = 'courier' and public.has_perm('couriers')))
  with check (
  public.is_manager() or (role = 'store_owner' and public.has_perm('stores')) or (role = 'courier' and public.has_perm('couriers')));

-- ---- complaints -----------------------------------------------------------------
create policy complaints_own_read on public.complaints for select using (submitted_by = auth.uid() or public.has_perm('complaints'));
create policy complaints_admin on public.complaints for update using (public.has_perm('complaints')) with check (public.has_perm('complaints'));
create policy complaint_messages_read on public.complaint_messages for select using (
  public.has_perm('complaints') or (not is_internal and exists (select 1 from public.complaints c
                                                   where c.id = complaint_id and c.submitted_by = auth.uid())));
create policy complaint_messages_reply on public.complaint_messages for insert with check (
  public.has_perm('complaints') or (not is_internal and author_id = auth.uid() and exists (
    select 1 from public.complaints c where c.id = complaint_id and c.submitted_by = auth.uid()
      and c.status not in ('closed'))));

-- ---- ratings / money / notifications ------------------------------------------------
create policy ratings_read on public.ratings for select using (
  customer_id = auth.uid() or courier_id = auth.uid() or public.is_admin());
-- Ledger: finance only. Captains use courier_wallet(), stores use store_account():
-- neither sees commissions, percentages or per-order money lines.
create policy ledger_read on public.ledger_entries for select using (public.has_perm('finance'));
create policy settlements_read on public.settlements for select using (
  public.has_perm('finance')
  or (party_type = 'courier' and party_id = auth.uid())
  or (party_type = 'store' and public.owns_store(party_id)));
create policy settlements_admin on public.settlements for all using (public.has_perm('finance')) with check (public.has_perm('finance'));

create policy notifications_own on public.notifications for select using (user_id = auth.uid());
create policy notifications_mark_read on public.notifications for update
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy device_tokens_own on public.device_tokens for all
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy cart_reminders_own on public.cart_reminders for all
  using (customer_id = auth.uid()) with check (customer_id = auth.uid());

-- =====================================================================
-- Views that hide private columns. Views run with the owner's rights,
-- so each one filters rows itself.
-- =====================================================================

-- What customers see about stores (no commission, no owner, no private phone)
create or replace view public.public_stores as
  select s.id, s.category_id, c.slug as category_slug, c.name as category_name, s.area_id,
         s.name, s.description, s.logo_url, s.cover_url, s.address_text, s.latitude, s.longitude,
         s.is_open, s.is_featured, s.pickup_enabled, s.scheduled_orders_enabled, s.avg_prep_minutes,
         s.rating_avg, s.rating_count, s.completed_orders, s.created_at,
         array(select area_id from public.store_service_areas a where a.store_id = s.id) as served_area_ids
  from public.stores s left join public.store_categories c on c.id = s.category_id
  where s.is_approved and not s.is_suspended and not s.is_archived;

-- What a store sees about its orders: customer NAME only — no phone, no
-- address, no location, no delivery fee, no commission.
create or replace view public.store_orders as
  select o.id, o.order_number, o.kind,
         -- once the captain leaves the store, the store only knows it was handed over
         case when o.status in ('picked_up','delivered') then 'handed_over' else o.status end as status,
         o.fulfillment, o.store_id,
         case when o.kind = 'store_order' and o.active then o.customer_name end as customer_name,
         o.subtotal, o.discount_total, (o.subtotal - o.discount_total) as products_total,
         o.payment_method, o.customer_notes, o.scheduled_for,
         case when o.active then o.prep_minutes end      as prep_minutes,
         case when o.active then o.accepted_at end       as accepted_at,
         case when o.active then o.expected_ready_at end as expected_ready_at,
         o.ready_at, o.picked_up_at as handed_over_at,
         o.reject_reason, o.created_at,
         -- «اطلب كابتن» requests: the store entered these itself
         case when o.kind = 'store_courier_request' then o.recipient_name end  as recipient_name,
         case when o.kind = 'store_courier_request' then o.recipient_phone end as recipient_phone,
         case when o.kind = 'store_courier_request' then o.dropoff_text end    as dropoff_text,
         case when o.kind = 'store_courier_request' then o.delivery_fee end    as delivery_fee,
         case when o.kind = 'store_courier_request' then o.fee_payer end       as fee_payer,
         -- captain name + phone only while the order is still at the store (not in history)
         case when o.active then cp.full_name end as courier_name,
         case when o.active then cp.phone end     as courier_phone
  from (select o.*, o.status in ('pending_store','preparing','ready','awaiting_courier','on_hold') as active
        from public.orders o) o
  join public.stores s on s.id = o.store_id
  left join public.profiles cp on cp.id = o.courier_id
  where s.owner_id = auth.uid() or public.is_admin();

-- What a store owner sees about their own store (no commission, no flags they can't change).
create or replace view public.my_stores as
  select s.id, s.name, s.description, s.logo_url, s.cover_url, s.phone, s.address_text,
         s.area_id, a.name as area_name, s.is_open, s.is_approved, s.is_suspended,
         s.avg_prep_minutes, s.rating_avg, s.rating_count, s.completed_orders
  from public.stores s left join public.service_areas a on a.id = s.area_id
  where s.owner_id = auth.uid() and not s.is_archived;

-- What a captain sees about himself (no vehicle type, no percentage, no wage).
create or replace view public.my_courier as
  select c.user_id, p.full_name, p.phone, c.is_approved, c.is_suspended, c.suspension_reason,
         c.documents_status, c.license_expiry, c.is_online, c.rating_avg, c.rating_count
  from public.courier_profiles c join public.profiles p on p.id = c.user_id
  where c.user_id = auth.uid();

-- What a captain sees: offers (limited preview) and assigned tasks (full details).
create or replace view public.courier_tasks as
  select o.id, o.order_number, o.kind, o.status, o.payment_method, o.fee_payer,
         o.delivery_fee, o.total,
         case when o.kind = 'store_order' and o.payment_method = 'cash'
              then o.subtotal - o.discount_total end as pay_store_amount,
         o.parcel_description, o.parcel_size, o.parcel_fragile, o.customer_notes,
         o.expected_ready_at, o.ready_at, o.picked_up_at, o.delivered_at, o.created_at,
         s.name as store_name, case when assigned then s.phone end as store_phone,
         o.pickup_text, coalesce(o.pickup_lat, s.latitude) as pickup_lat, coalesce(o.pickup_lng, s.longitude) as pickup_lng,
         pa.name as pickup_area, da.name as dropoff_area,
         case when assigned then coalesce(o.recipient_name, o.customer_name) end as dropoff_name,
         case when assigned then coalesce(o.recipient_phone, o.customer_phone) end as dropoff_phone,
         case when assigned then o.dropoff_text end as dropoff_text,
         o.dropoff_lat, o.dropoff_lng,
         d.id as offer_id, d.expires_at as offer_expires_at, d.distance_m as offer_distance_m,
         assigned
  from (select o.*, (o.courier_id = auth.uid()) as assigned from public.orders o) o
  left join public.stores s on s.id = o.store_id
  left join public.service_areas pa on pa.id = o.pickup_area_id
  left join public.service_areas da on da.id = o.dropoff_area_id
  left join public.dispatch_offers d on d.order_id = o.id and d.courier_id = auth.uid() and d.status = 'offered'
  where o.courier_id = auth.uid() or d.id is not null;

-- =====================================================================
-- Grants (Supabase roles)
-- =====================================================================
grant usage on schema public to anon, authenticated;
grant select on public.public_settings, public.public_stores to anon, authenticated;
grant select on public.store_orders, public.courier_tasks, public.my_stores, public.my_courier to authenticated;
grant select on public.service_areas, public.delivery_fees, public.store_categories,
                public.store_service_areas, public.store_hours, public.product_categories,
                public.products, public.offers to anon;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant usage, select on all sequences in schema public to authenticated;
revoke execute on all functions in schema public from public, anon;
grant execute on all functions in schema public to authenticated;
-- anon may quote a fee (browse before login)
grant execute on function public.quote_delivery_fee(uuid, uuid, text) to anon;
grant execute on function public.product_discount_pct(uuid) to anon;
-- internal helpers are not callable from the apps
revoke execute on function public.notify_user(uuid, text, text, jsonb) from authenticated;
revoke execute on function public.raise_alert(text, text, uuid, uuid, uuid) from authenticated;
revoke execute on function public.audit(text, text, uuid, jsonb) from authenticated;
revoke execute on function public.record_order_finance(uuid) from authenticated;
revoke execute on function public.store_order_for_update(uuid) from authenticated;
revoke execute on function public.tg_guard_complaint_close() from authenticated;

-- Realtime: apps listen to these tables for live updates
do $$ begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.orders, public.dispatch_offers,
      public.admin_alerts, public.notifications, public.order_status_history;
  end if;
end $$;

-- Dispatch engine every 5 seconds (pg_cron is available on Supabase)
do $$ begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron;
    perform cron.schedule('wassilni-dispatch', '5 seconds', 'select public.run_dispatch()');
    -- daily wages for company-vehicle captains (00:15 Palestine ≈ 22:15 UTC)
    perform cron.schedule('wassilni-daily-wages', '15 22 * * *', 'select public.credit_daily_wages()');
  end if;
exception when others then
  raise notice 'pg_cron not scheduled: %', sqlerrm;
end $$;

-- RLS policies call these helpers, so every role (anon included) must be able to run them
grant execute on function public.is_admin(), public.is_manager(), public.has_perm(text), public.my_role(),
                          public.owns_store(uuid), public.store_is_visible(uuid) to anon, authenticated;
