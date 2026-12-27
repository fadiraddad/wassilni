-- End-to-end test of the order flow and the permissions, on demo data.
-- Each "as_*" call switches to that user like the app would.
\set ON_ERROR_STOP 1
\pset pager off
\pset tuples_only on
\o /dev/null

create or replace function pg_temp.as_user(p uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(p::text, ''), false);
  if p is null then execute 'set role anon'; else execute 'set role authenticated'; end if;
end $$;
create or replace function pg_temp.check(ok boolean, what text) returns void language plpgsql as $$
begin
  if not coalesce(ok, false) then raise exception 'FAILED: %', what; end if;
  raise notice 'ok  %', what;
end $$;

\set admin    '''00000000-0000-0000-0000-000000000001'''
\set customer '''00000000-0000-0000-0000-000000000002'''
\set owner1   '''00000000-0000-0000-0000-000000000011'''
\set owner2   '''00000000-0000-0000-0000-000000000012'''
\set cap1     '''00000000-0000-0000-0000-000000000021'''
\set cap2     '''00000000-0000-0000-0000-000000000022'''
\set store1   '''50000000-0000-0000-0000-000000000001'''
\set store2   '''50000000-0000-0000-0000-000000000002'''
\set store4   '''50000000-0000-0000-0000-000000000004'''
\set home     '''ad000000-0000-0000-0000-000000000001'''
\set west     '''ad000000-0000-0000-0000-000000000002'''

-- ---------- anonymous browsing ----------
select pg_temp.as_user(null);
select pg_temp.check((select count(*) from public_stores where not is_coming_soon) = 5, 'guest can browse 5 approved stores');
select pg_temp.check((select count(*) from public_stores where is_coming_soon and not is_open) = 1, 'coming-soon store listed, closed');
select pg_temp.check((select cardinality(category_ids) = 3 from public_stores where id = :store1), 'store listed in its main + extra categories');
select pg_temp.check((select count(*) from store_categories where group_key = 'food') = 18
                     and (select count(*) from store_categories where group_key = 'shops') = 15, 'restaurants and stores sections seeded');
select pg_temp.check((select new_store_days from public_settings) = 30, '"new" means the last 30 days');
select pg_temp.check((select count(*) from products where store_id = :store1) = 7, 'guest sees only approved products');
select pg_temp.check(public.quote_delivery_fee('a0000000-0000-0000-0000-00000000000e','a0000000-0000-0000-0000-00000000000f') = 15, 'East→West fee is 15');
reset role;

-- ---------- customer ----------
select pg_temp.as_user(:customer);
select pg_temp.check((select count(*) from stores) = 0, 'customer cannot read the raw stores table (commission hidden)');
select pg_temp.check((select count(*) from platform_settings) = 0, 'customer cannot read private settings');
select pg_temp.check((select support_whatsapp from public_settings) is not null, 'customer reads public settings');
select pg_temp.check((select saved_cards_enabled from public_settings) = false, '«بطاقاتي» is off until the admin turns it on');

create temp table t(k text primary key, id uuid);
grant all on t to public;

insert into t select 'o1', (public.place_order(:store1,
  (select jsonb_agg(x) from (
     select jsonb_build_object('product_id', id, 'quantity', case when name = 'وجبة برغر لحم' then 2 else 1 end) x
     from products where store_id = :store1 and name in ('وجبة برغر لحم','بطاطا مقلية')) q),
  'delivery', :home, 'أحمد', '+970590000002', 'cash', 'بدون بصل')).id;
select pg_temp.check((select subtotal = 48 and delivery_fee = 10 and total = 58 and store_commission_amount = 4.80
                      and status = 'pending_store' from orders where id = (select id from t where k = 'o1')),
                     'order: 2×20 + 8 = 48, fee 10 → 58, commission 10% = 4.80');
select pg_temp.check((public.get_order_tracking((select id from t where k = 'o1'))->>'status') = 'pending_store'
                     and (public.get_order_tracking((select id from t where k = 'o1'))->'courier') = 'null'::jsonb,
                     'tracking works before a captain is assigned');

insert into t select 'o2', (public.place_order(:store2,
  (select jsonb_agg(jsonb_build_object('product_id', id, 'quantity', 1)) from products where name = 'عصير مانجا'),
  'delivery', :west, 'أحمد', '+970590000002')).id;
select pg_temp.check((select subtotal = 10 and discount_total = 2 and delivery_fee = 15 and total = 23
                      and store_commission_amount = 0.80 from orders where id = (select id from t where k = 'o2')),
                     '20% offer applied, East store → West address fee 15, commission on discounted price');

do $$ begin
  perform public.place_order('50000000-0000-0000-0000-000000000004',
    (select jsonb_agg(jsonb_build_object('product_id', id, 'quantity', 1)) from products where name = 'كنافة نابلسية'),
    'delivery', 'ad000000-0000-0000-0000-000000000001', 'أحمد', '+970590000002');
  raise exception 'FAILED: closed store accepted an order';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  closed store refuses orders (%)', sqlerrm;
end $$;

do $$ begin
  perform public.place_order('50000000-0000-0000-0000-000000000001',
    (select jsonb_agg(jsonb_build_object('product_id', id, 'quantity', 1)) from products where name = 'عصير مانجا'),
    'delivery', 'ad000000-0000-0000-0000-000000000001', 'أحمد', '+970590000002');
  raise exception 'FAILED: product from another store accepted';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  one cart = one store (%)', sqlerrm;
end $$;

update orders set total = 1 where id = (select id from t where k = 'o1');
select pg_temp.check((select total from orders where id = (select id from t where k = 'o1')) = 58,
                     'customer cannot change an order directly');
do $$ begin perform public.notify_user(auth.uid(), 'x', 'y');
  raise exception 'FAILED: internal function callable';
exception when insufficient_privilege then raise notice 'ok  internal functions are not callable';
end $$;
reset role;

-- ---------- store privacy ----------
select pg_temp.as_user(:owner2);
select pg_temp.check((select count(*) from store_orders where id = (select id from t where k = 'o1')) = 0,
                     'another store cannot see the order');
reset role;
select pg_temp.as_user(:owner1);
select pg_temp.check((select count(*) from orders) = 0, 'store cannot read the raw orders table (phone/location hidden)');
select pg_temp.check((select customer_name = 'أحمد' and products_total = 48 from store_orders
                      where id = (select id from t where k = 'o1')), 'store sees customer name and products total only');
select pg_temp.check((select count(*) from order_items where order_id = (select id from t where k = 'o1')) > 0,
                     'store sees the items of a new order');
select public.store_accept_order((select id from t where k = 'o1'), 15);
select pg_temp.check((select count(*) from order_items where order_id = (select id from t where k = 'o1')) > 0,
                     'store still sees the items after accepting');
reset role;
select pg_temp.as_user(:owner2);
select pg_temp.check((select count(*) from order_items where order_id = (select id from t where k = 'o1')) = 0,
                     'another store cannot see the items');
reset role;
select pg_temp.check((select courier_id = :cap1 from dispatch_offers where status = 'offered'),
                     'captain called as soon as the store accepts (15 min preparation)');
select pg_temp.as_user(:owner1);
select public.store_mark_ready((select id from t where k = 'o1'));
reset role;
select pg_temp.check((select courier_id = :cap1 from dispatch_offers where status = 'offered'),
                     'order ready → offered to the nearest free captain');

-- ---------- captains ----------
select pg_temp.as_user(:cap2);
select pg_temp.check((select count(*) from courier_tasks) = 0, 'other captains do not see the offer');
reset role;
select pg_temp.as_user(:cap1);
select pg_temp.check((select dropoff_phone is null and pay_store_amount = 48 from courier_tasks),
                     'captain preview hides customer phone before accepting');
select public.courier_accept_offer((select offer_id from courier_tasks));
select pg_temp.check((select dropoff_phone = '+970590000002' from courier_tasks), 'after accepting the captain sees the phone');
reset role;
select pg_temp.as_user(:owner1);
select pg_temp.check((select courier_name = 'محمد الكابتن' and courier_phone is not null from store_orders
                      where id = (select id from t where k = 'o1')), 'store sees captain name and phone');
reset role;
select pg_temp.as_user(:cap1);
select public.courier_confirm_pickup((select id from t where k = 'o1'));
select public.courier_update_location(32.4740, 35.0997);
select public.courier_confirm_delivery((select id from t where k = 'o1'));
reset role;
select pg_temp.check((select array_agg(title order by title) from notifications where user_id = :customer)
                     = (select array_agg(x order by x) from unnest(array['المتجر قبل طلبك','الكابتن استلم طلبك',
                                                                         'الكابتن اقترب من موقعك','وصل طلبك']) x),
                     'customer got the 4 agreed notifications');
select pg_temp.check((select body from notifications where user_id = :customer and data->>'type' = 'delivered')
                     like 'تم تسليم طلبك رقم %، بالهنا والعافية', 'delivered notification has the order number');
select pg_temp.check((select sum(amount) from ledger_entries where party_type = 'store') = -4.80, 'store owes 4.80 commission');
select pg_temp.check((select sum(amount) from ledger_entries where party_type = 'courier') = -1.20, 'captain owes platform 12% of 10 = 1.20');
select pg_temp.check((select sum(amount) from ledger_entries where party_type = 'platform') = 6.00, 'platform revenue 4.80 + 1.20 = 6.00');
select pg_temp.check((select courier_earning from orders where id = (select id from t where k = 'o1')) = 8.80, 'captain earns 8.80');
select pg_temp.check((select count(*) from order_status_history where order_id = (select id from t where k = 'o1')) >= 6, 'status history recorded');

-- ---------- 20-second timeout → next captain ----------
select pg_temp.as_user(:owner2);
select public.store_accept_order((select id from t where k = 'o2'), 5);
reset role;
select pg_temp.check((select count(*) from dispatch_offers where status = 'offered'
                      and order_id = (select id from t where k = 'o2')) = 1, 'offer sent (within lead time)');
select pg_temp.check((select extract(epoch from expires_at - offered_at) from dispatch_offers where status = 'offered') = 20,
                     'captain has exactly 20 seconds');
create temp table first_cap as select courier_id from dispatch_offers where status = 'offered';
update dispatch_offers set expires_at = now() - interval '1 second' where status = 'offered';
select public.run_dispatch();
select pg_temp.check((select courier_id <> (select courier_id from first_cap) from dispatch_offers where status = 'offered'),
                     'after timeout the order moves to the next captain');
update dispatch_offers set expires_at = now() - interval '1 second' where status = 'offered';
select public.run_dispatch();
select pg_temp.check((select count(*) from admin_alerts where type = 'no_courier' and status = 'open') = 1,
                     'nobody left → admin alerted');

-- ---------- store does not answer ----------
select pg_temp.as_user(:customer);
insert into t select 'o3', (public.place_order(:store1,
  (select jsonb_agg(jsonb_build_object('product_id', id, 'quantity', 1)) from products where name = 'حمص'),
  'pickup', null, 'أحمد', '+970590000002')).id;
reset role;
update orders set created_at = now() - interval '25 seconds' where id = (select id from t where k = 'o3');
select public.run_dispatch();
select pg_temp.check((select count(*) from admin_alerts where type = 'store_no_response') = 1, 'store silent 20s → admin alerted');

-- ---------- customer cancel rules ----------
select pg_temp.as_user(:customer);
select public.customer_cancel_order((select id from t where k = 'o3'), 'غيرت رأيي');
do $$ begin
  perform public.customer_cancel_order((select id from t where k = 'o2'));
  raise exception 'FAILED: cancel after acceptance allowed';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  customer cannot cancel after the store accepted';
end $$;

-- ---------- parcels ----------
insert into t select 'p1', (public.create_parcel_order(
  '{"area_id":"a0000000-0000-0000-0000-00000000000e","text":"البيت"}',
  '{"area_id":"a0000000-0000-0000-0000-00000000000f","text":"بيت خالتي"}',
  'سارة', '+970590000099', 'خزانة صغيرة', 'oversized', true, 'أحمد', '+970590000002')).id;
reset role;
select pg_temp.check((select status from orders where id = (select id from t where k = 'p1')) = 'pending_review',
                     'oversized parcel waits for admin review');
select pg_temp.as_user(:admin);
select public.admin_set_parcel_price((select id from t where k = 'p1'), 40, 'car', 'اتفاق هاتفي مع الزبون');
select pg_temp.check((select (public.admin_dashboard_stats()->>'open_alerts')::int) >= 3, 'admin dashboard stats');
reset role;
select pg_temp.as_user(:customer);
select public.customer_confirm_parcel_price((select id from t where k = 'p1'));
select pg_temp.check((select status = 'awaiting_courier' and delivery_fee = 40 from orders
                      where id = (select id from t where k = 'p1')), 'customer confirmed the new price');
do $$ begin perform public.admin_dashboard_stats();
  raise exception 'FAILED: customer read admin stats';
exception when insufficient_privilege then raise notice 'ok  customer cannot read admin stats';
end $$;
reset role;

-- ---------- modified order, customer unreachable (default: cancel after 30 min) ----------
select pg_temp.as_user(:admin);
select public.admin_propose_change((select id from t where k = 'o2'), 'استبدال عصير المانجا بعصير برتقال', 24);
reset role;
select pg_temp.check((select status from orders where id = (select id from t where k = 'o2')) = 'on_hold', 'order on hold while waiting for the customer');
update order_change_requests set expires_at = now() - interval '1 second';
select public.run_dispatch();
select pg_temp.check((select status from orders where id = (select id from t where k = 'o2')) = 'cancelled',
                     'no answer → cancelled (default, editable in settings)');

-- ---------- licence expiry ----------
update courier_profiles set license_expiry = current_date - 1 where user_id = :cap2;
select public.run_dispatch();
select pg_temp.check((select is_suspended from courier_profiles where user_id = :cap2), 'expired licence → captain suspended');

-- =====================================================================
-- Phase 2: privacy of stores and captains, staff permissions, pay modes
-- =====================================================================
\set staff '''00000000-0000-0000-0000-000000000003'''
\set cap3  '''00000000-0000-0000-0000-000000000023'''

-- ---------- store privacy ----------
select pg_temp.as_user(:owner1);
select pg_temp.check((select status = 'handed_over' and customer_name is null and courier_name is null
                             and courier_phone is null and prep_minutes is null and accepted_at is null
                      from store_orders where id = (select id from t where k = 'o1')),
                     'store history: no delivery status, customer, captain or prep time');
select pg_temp.check((select count(*) from ledger_entries) = 0, 'store cannot read commission lines');
select pg_temp.check((select (a->>'products_total')::numeric = 48 and not (a ? 'commission')
                      from (select public.store_account(:store1) a) x), 'store account: invoice totals, no commission');
select pg_temp.check((select count(*) from my_stores) = 1, 'store owner reads own store via my_stores');
do $$ begin
  insert into products(store_id, name, price) values ('50000000-0000-0000-0000-000000000001', 'منتج من المتجر', 5);
  raise exception 'FAILED: store added a product';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  products are managed by the admin team only';
end $$;
select public.store_set_product_available((select id from products where store_id = :store1 and name = 'حمص'), false);
select pg_temp.check(not (select is_available from products where store_id = :store1 and name = 'حمص'),
                     'store marks a product unavailable');
reset role;

-- ---------- captain privacy + wallet ----------
select pg_temp.as_user(:cap1);
select pg_temp.check((select count(*) from courier_profiles) = 0 and (select count(*) from ledger_entries) = 0,
                     'captain cannot read vehicle/percentage or ledger lines');
select pg_temp.check((select count(*) from my_courier) = 1, 'captain reads own profile via my_courier');
select pg_temp.check((select (w->>'balance')::numeric = -1.20 and jsonb_array_length(w->'days') = 1
                             and (w->'days'->0->>'deliveries')::int = 1
                      from (select public.courier_wallet() w) x), 'wallet: balance and daily totals only');
select pg_temp.check((select (t->>'delivered')::int = 1 and (t->>'earned')::numeric = 8.80
                             and (t->>'acceptance_pct') is not null
                      from (select public.courier_today() t) x), 'captain today card: deliveries, earnings, acceptance');
select pg_temp.check((select public.submit_complaint('مراجعة مبلغ', 'المبلغ غلط', 'payment', id) is not null
                      from orders where courier_id = :cap1 and status = 'delivered' limit 1), 'captain asks to review a past order');
select pg_temp.check((select count(*) from complaints where submitted_by = :cap1 and order_id is not null) = 1,
                     'captain sees own review request');
reset role;

-- ---------- staff permissions ----------
select pg_temp.as_user(:staff);
select pg_temp.check((select count(*) from orders) > 0, 'employee reads orders');
select pg_temp.check((select (public.admin_dashboard_stats()->>'open_alerts') is not null), 'employee sees the dashboard');
do $$ begin perform public.admin_finance_report(current_date - 30, current_date);
  raise exception 'FAILED: employee without finance permission read the finance report';
exception when insufficient_privilege then raise notice 'ok  employee without finance permission is refused';
end $$;
with u as (update platform_settings set store_commission_pct = 50 returning 1)
select pg_temp.check((select count(*) from u) = 0, 'employee without settings permission cannot change settings');
do $$ begin perform public.admin_set_staff('0590000077', 'موظف جديد', '{orders}');
  raise exception 'FAILED: employee managed staff';
exception when insufficient_privilege then raise notice 'ok  only the manager manages staff';
end $$;
reset role;

select pg_temp.as_user(:customer);
insert into t select 'c1', public.submit_complaint('تأخير', 'الطلب تأخر كثيرًا', 'late_order');
reset role;
select pg_temp.as_user(:staff);
update complaints set status = 'resolved' where id = (select id from t where k = 'c1');
select pg_temp.check((select status from complaints where id = (select id from t where k = 'c1')) = 'resolved',
                     'employee handles a complaint');
do $$ begin
  update complaints set status = 'closed' where id = (select id from t where k = 'c1');
  raise exception 'FAILED: employee closed a complaint';
exception when insufficient_privilege then raise notice 'ok  employee cannot close a complaint for good';
end $$;
reset role;
select pg_temp.as_user(:admin);
update complaints set status = 'closed' where id = (select id from t where k = 'c1');
select pg_temp.check((select status from complaints where id = (select id from t where k = 'c1')) = 'closed',
                     'manager closes the complaint');
select pg_temp.check(public.admin_set_staff('0590000077', 'موظف مالية', '{finance}') = 'invited', 'manager invites an employee');
reset role;
insert into auth.users(id, phone) values ('00000000-0000-0000-0000-000000000077', '970590000077');
select pg_temp.check((select role = 'staff' and permissions = '{finance}' from profiles
                      where id = '00000000-0000-0000-0000-000000000077'), 'invited employee gets role and permissions on first login');

-- ---------- company vehicle: daily wage mode ----------
update platform_settings set company_courier_pay_mode = 'daily_wage', company_courier_daily_wage = 100;
update courier_profiles set vehicle_owner = 'company' where user_id = :cap1;
select pg_temp.check(public.credit_daily_wages((now() at time zone 'Asia/Hebron')::date) = 1, 'daily wage credited once');
select pg_temp.check(public.credit_daily_wages((now() at time zone 'Asia/Hebron')::date) = 0, 'daily wage never credited twice');
select pg_temp.check((select sum(amount) from ledger_entries where party_type = 'courier' and party_id = :cap1
                      and entry_type = 'daily_wage') = 100, 'captain wallet +100 for the day');
update platform_settings set company_courier_pay_mode = 'percent';
update courier_profiles set vehicle_owner = 'own' where user_id = :cap1;

-- ---------- settlement periods ----------
select pg_temp.check((select period_start = '2026-12-19' and period_end = '2026-12-25'
                      from public.settlement_period('weekly', '2026-12-21')), 'weekly cycle runs Saturday → Friday');
select pg_temp.check((select period_start = '2026-12-01' and period_end = '2026-12-31'
                      from public.settlement_period('monthly', '2026-12-19')), 'monthly cycle');
select pg_temp.check((select period_start = '2026-12-19' and period_end = '2026-12-19'
                      from public.settlement_period('daily', '2026-12-19')), 'daily cycle is one day');
begin;
update platform_settings set courier_settlement_cycle = 'daily';
select pg_temp.as_user(:cap1);
select pg_temp.check((public.courier_wallet()->>'period_start')::date = (now() at time zone 'Asia/Hebron')::date
                     and public.courier_wallet()->>'period_end' = public.courier_wallet()->>'period_start',
                     'daily captain settlement: the wallet period is today');
rollback;
begin;
insert into ledger_entries(party_type, party_id, entry_type, amount, description, created_at)
values ('courier', :cap1, 'adjustment', -7, 'after midnight', timestamp '2026-01-11 00:30' at time zone 'Asia/Hebron');
select pg_temp.as_user(:admin);
select pg_temp.check((select (c->>'balance')::numeric = -7 from jsonb_array_elements(
                        public.admin_finance_report('2026-01-11', '2026-01-11')->'couriers') c where c->>'id' = :cap1::text),
                     'daily report counts an entry after midnight on its local day');
rollback;
select pg_temp.check((select courier_settlement_cycle = 'monthly' and store_settlement_cycle = 'monthly'
                      and courier_platform_pct_own = 12 from platform_settings), 'defaults: monthly settlements, captain 12%');

-- ---------- sizes and add-ons ----------
select pg_temp.as_user(null);
select pg_temp.check((select count(*) from product_sizes z join products p on p.id = z.product_id where p.name = 'فخفخينا') = 5
                     and (select count(*) from store_addons where store_id = :store2) = 3, 'guest sees sizes and add-ons');
reset role;
select pg_temp.as_user(:customer);
insert into t select 'o_size', (public.place_order(:store2,
  jsonb_build_array(jsonb_build_object('product_id', (select id from products where name = 'فخفخينا'), 'quantity', 2, 'size', 'كبير',
    'addon_ids', jsonb_build_array('ad0d0000-0000-0000-0000-000000000001', 'ad0d0000-0000-0000-0000-000000000003'))),
  'pickup', null, 'أحمد', '+970590000002')).id;
select pg_temp.check((select unit_price = 20 and quantity = 2 and line_total = 40 and size_code = 'كبير'
                             and jsonb_array_length(addons) = 2 and addons->0->>'name' = 'قشطة'
                      from order_items where order_id = (select id from t where k = 'o_size')),
                     'size L (16) + قشطة + عسل (2+2) = 20 × 2 = 40, kept on the order line');
select pg_temp.check((select subtotal = 40 from orders where id = (select id from t where k = 'o_size')), 'order subtotal includes add-ons');
do $$ begin
  perform public.place_order('50000000-0000-0000-0000-000000000002',
    jsonb_build_array(jsonb_build_object('product_id', (select id from products where name = 'فخفخينا'), 'quantity', 1)),
    'pickup', null, 'أحمد', '+970590000002');
  raise exception 'FAILED: ordered without a size';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  a size must be chosen';
end $$;
reset role;
select pg_temp.as_user(:owner1);
do $$ begin
  perform public.store_set_addon_available('ad0d0000-0000-0000-0000-000000000001', false);
  raise exception 'FAILED: another store hid the add-on';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  only its own store can hide an add-on';
end $$;
reset role;
select pg_temp.as_user(:owner2);
select public.store_set_addon_available('ad0d0000-0000-0000-0000-000000000001', false);
select public.store_set_size_available((select z.id from product_sizes z join products p on p.id = z.product_id
                                         where p.name = 'فخفخينا' and z.size_code = 'دبل'), false);
reset role;
select pg_temp.as_user(:customer);
do $$ begin
  perform public.place_order('50000000-0000-0000-0000-000000000002',
    jsonb_build_array(jsonb_build_object('product_id', (select id from products where name = 'فخفخينا'), 'quantity', 1, 'size', 'وسط',
      'addon_ids', jsonb_build_array('ad0d0000-0000-0000-0000-000000000001'))),
    'pickup', null, 'أحمد', '+970590000002');
  raise exception 'FAILED: ordered an unavailable add-on';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  unavailable add-on cannot be ordered';
end $$;
do $$ begin
  perform public.place_order('50000000-0000-0000-0000-000000000002',
    jsonb_build_array(jsonb_build_object('product_id', (select id from products where name = 'فخفخينا'), 'quantity', 1, 'size', 'دبل')),
    'pickup', null, 'أحمد', '+970590000002');
  raise exception 'FAILED: ordered an unavailable size';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  unavailable size cannot be ordered';
end $$;
reset role;
select pg_temp.as_user(:admin);
select public.admin_save_product_options((select id from products where name = 'عصير مانجا'),
  '[{"code": "كبير", "price": 15}, {"code": "وسط", "price": 12}]', array['ad0d0000-0000-0000-0000-000000000002'::uuid]);
select pg_temp.check((select price = 12 from products where name = 'عصير مانجا')
                     and (select count(*) from product_addons pa join products p on p.id = pa.product_id where p.name = 'عصير مانجا') = 1,
                     'admin sets sizes and add-ons; menu price = smallest size');
reset role;

-- ---------- store sizes ----------
select pg_temp.check((select string_agg(name, '،' order by sort_order) from store_sizes where store_id = :store1) = 'ساندويش،وجبة',
                     'each store has its own size list');
select pg_temp.as_user(:admin);
do $$ begin
  perform public.admin_save_product_options((select id from products where name = 'عصير مانجا'), '[{"code": "وجبة", "price": 9}]', '{}');
  raise exception 'FAILED: used another store''s size';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  a product can only use its store''s sizes';
end $$;
select pg_temp.check((select string_agg(z.size_code, '،' order by z.sort_order) from product_sizes z join products p on p.id = z.product_id
                      where p.name = 'عصير مانجا') = 'وسط،كبير', 'product sizes follow the store order');
update store_sizes set name = 'وسط 500 مل' where store_id = :store2 and name = 'وسط';
select pg_temp.check((select count(*) from product_sizes where size_code = 'وسط 500 مل') = 2, 'renaming a store size renames it on its products');
delete from store_sizes where store_id = :store2 and name = 'دبل';
select pg_temp.check(not exists (select 1 from product_sizes where size_code = 'دبل'), 'deleting a store size removes it from products');
insert into store_sizes (store_id, name, sort_order) values (:store1, 'وجبة عائلية', 3);
reset role;
select pg_temp.as_user(:customer);
do $$ begin
  insert into store_sizes (store_id, name) values ('50000000-0000-0000-0000-000000000001', 'x');
  raise exception 'FAILED: customer added a store size';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  customer cannot edit store sizes';
end $$;
reset role;

-- ---------- store hours, busy, closed until tomorrow ----------
select pg_temp.as_user(:owner1);
-- every day 09:00–23:00 except Friday; Thursday runs late (18:00–02:00)
select public.store_save_hours(:store1, true,
  '[{"weekday":0,"opens":"09:00","closes":"23:00"},{"weekday":1,"opens":"09:00","closes":"23:00"},
    {"weekday":2,"opens":"09:00","closes":"23:00"},{"weekday":3,"opens":"09:00","closes":"23:00"},
    {"weekday":4,"opens":"18:00","closes":"02:00"},{"weekday":6,"opens":"09:00","closes":"23:00"}]');
reset role;
-- 2026-12-20 is a Sunday. Times are Palestine local (UTC+2 in winter).
select pg_temp.check(public.store_within_hours(:store1, '2026-12-20 10:00+02'), 'open inside the day''s hours');
select pg_temp.check(not public.store_within_hours(:store1, '2026-12-20 23:30+02'), 'closed after closing time');
select pg_temp.check(public.store_within_hours(:store1, '2026-12-25 01:00+02'), 'Thursday''s late hours run past midnight');
select pg_temp.check(not public.store_within_hours(:store1, '2026-12-25 10:00+02'), 'Friday is a day off');
select pg_temp.check(public.store_next_opening(:store1, '2026-12-20 23:30+02') = '2026-12-21 09:00+02', 'next opening is tomorrow 09:00');
select pg_temp.check(public.store_next_opening(:store1, '2026-12-25 03:00+02') = '2026-12-26 09:00+02', 'next opening skips the day off');

select pg_temp.as_user(:owner1);
select public.store_set_status(:store1, 'busy', 60);
reset role;
select pg_temp.check((select not is_open and busy_until between now() + interval '59 minutes' and now() + interval '61 minutes'
                      from stores where id = :store1), 'busy for an hour: closed to orders until then');
select pg_temp.check((select busy_until is not null from public_stores where id = :store1), 'customers see the store is busy');
update stores set busy_until = now() - interval '1 second' where id = :store1;
-- make "now" inside the hours whatever the clock says
select pg_temp.as_user(:owner1);
select public.store_save_hours(:store1, true, (select jsonb_agg(jsonb_build_object('weekday', d, 'opens', '00:00', 'closes', '00:00'))
                                               from generate_series(0, 6) d));
reset role;
update stores set busy_until = now() - interval '1 second' where id = :store1;
select public.store_hours_tick();
select pg_temp.check((select is_open and busy_until is null from stores where id = :store1), 'busy time over: opens by itself');

select pg_temp.as_user(:owner1);
select public.store_set_status(:store1, 'closed');
reset role;
select pg_temp.check((select not is_open and closed_until is not null from stores where id = :store1), 'closed until the next opening');
update stores set closed_until = now() - interval '1 second' where id = :store1;
select public.store_hours_tick();
select pg_temp.check((select is_open and closed_until is null from stores where id = :store1), 'reopens by itself at opening time');

-- hours that exclude "now": the job closes the store, then the owner can still open late by hand
select pg_temp.as_user(:owner1);
select public.store_save_hours(:store1, true, (select jsonb_agg(jsonb_build_object('weekday', d,
         'opens', to_char((now() at time zone 'Asia/Jerusalem')::time + interval '2 hours', 'HH24:MI'),
         'closes', to_char((now() at time zone 'Asia/Jerusalem')::time + interval '3 hours', 'HH24:MI'))) from generate_series(0, 6) d));
reset role;
select public.store_hours_tick();
select pg_temp.check((select not is_open from stores where id = :store1), 'outside the hours the job closes the store');
select pg_temp.as_user(:owner1);
select public.store_set_status(:store1, 'open');
reset role;
select public.store_hours_tick();
select pg_temp.check((select is_open from stores where id = :store1), 'owner can open late by hand');
select pg_temp.check((select opens_at is null from public_stores where id = :store1), 'open store shows no opening time');
select pg_temp.as_user(:owner2);
do $$ begin
  perform public.store_set_status('50000000-0000-0000-0000-000000000001', 'closed');
  raise exception 'FAILED: owner2 closed store1';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  another owner cannot change the store''s status';
end $$;
reset role;
select pg_temp.as_user(:admin);
select public.store_set_status(:store1, 'busy', 30);
reset role;
select pg_temp.check((select busy_until is not null from stores where id = :store1), 'admin can set a store busy');
-- back to normal for the rest of the tests
select pg_temp.as_user(:owner1);
select public.store_save_hours(:store1, false, '[]');
select public.store_set_status(:store1, 'open');
reset role;

-- ---------- product photos ----------
select pg_temp.check((select public from storage.buckets where id = 'product-images'), 'product photo bucket is public');
select pg_temp.as_user(:admin);
insert into storage.objects (bucket_id, name) values ('product-images', '50000000-0000-0000-0000-000000000002/a.jpg');
update products set image_url = 'https://x.supabase.co/storage/v1/object/public/product-images/a.jpg' where name = 'فخفخينا';
reset role;
select pg_temp.as_user(null);
select pg_temp.check((select count(*) from storage.objects where bucket_id = 'product-images') = 1, 'guest can see product photos');
select pg_temp.check((select image_url like '%/a.jpg' from products where name = 'فخفخينا'), 'product keeps its photo address');
reset role;
select pg_temp.as_user(:customer);
do $$ begin
  insert into storage.objects (bucket_id, name) values ('product-images', 'x/b.jpg');
  raise exception 'FAILED: customer uploaded a product photo';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  customer cannot upload product photos';
end $$;
reset role;

-- ---------- profile photos ----------
select pg_temp.as_user(:customer);
insert into storage.objects (bucket_id, name) values ('avatars', '00000000-0000-0000-0000-000000000002/me.jpg');
update profiles set avatar_url = 'https://x.supabase.co/storage/v1/object/public/avatars/00000000-0000-0000-0000-000000000002/me.jpg'
 where id = auth.uid();
select pg_temp.check((select avatar_url like '%/me.jpg' from profiles where id = auth.uid()), 'customer sets their own photo');
do $$ begin
  insert into storage.objects (bucket_id, name) values ('avatars', '00000000-0000-0000-0000-000000000021/x.jpg');
  raise exception 'FAILED: uploaded into someone else''s folder';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  nobody can upload into another person''s photo folder';
end $$;
reset role;
select pg_temp.as_user(:owner1);
select public.store_set_logo(:store1, 'https://x.supabase.co/storage/v1/object/public/avatars/00000000-0000-0000-0000-000000000011/logo.jpg');
reset role;
select pg_temp.check((select logo_url like '%/logo.jpg' from public_stores where id = :store1), 'store owner sets the store logo, customers see it');
select pg_temp.as_user(:owner2);
do $$ begin
  perform public.store_set_logo('50000000-0000-0000-0000-000000000001', null);
  raise exception 'FAILED: owner2 changed store1''s logo';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  another owner cannot change the logo';
end $$;
reset role;

-- ---------- home layout: banners, section photos, open until ----------
select pg_temp.as_user(:owner1);
select public.store_save_hours(:store1, true,
  '[{"weekday":0,"opens":"09:00","closes":"23:00"},{"weekday":4,"opens":"18:00","closes":"02:00"},
    {"weekday":6,"opens":"00:00","closes":"00:00"}]');
reset role;
select pg_temp.check(public.store_closes_at(:store1, '2026-12-20 10:00+02') = '2026-12-20 23:00+02', 'open until 23:00 today');
select pg_temp.check(public.store_closes_at(:store1, '2026-12-24 20:00+02') = '2026-12-25 02:00+02', 'late hours close after midnight');
select pg_temp.check(public.store_closes_at(:store1, '2026-12-25 01:00+02') = '2026-12-25 02:00+02', 'still in last night''s hours');
select pg_temp.check(public.store_closes_at(:store1, '2026-12-20 23:30+02') is null, 'no closing time outside the hours');
select pg_temp.check(public.store_closes_at(:store1, '2026-12-26 12:00+02') is null, 'open all day has no closing time');
select pg_temp.as_user(:owner1);
select public.store_save_hours(:store1, false, '[]');
reset role;
select pg_temp.as_user(:admin);
update store_categories set image_url = 'https://x.supabase.co/storage/v1/object/public/home-images/sections/a.jpg'
  where slug = 'restaurants';
insert into home_banners(image_url, title, store_id, sort_order) values
  ('https://x.supabase.co/storage/v1/object/public/home-images/banners/a.jpg', 'عرض', :store1, 1);
insert into home_banners(image_url, title, is_active) values
  ('https://x.supabase.co/storage/v1/object/public/home-images/banners/b.jpg', 'مخفي', false);
insert into home_banners(image_url, title, placement) values
  ('https://x.supabase.co/storage/v1/object/public/home-images/banners/c.jpg', 'تحت', 'bottom');
do $$ begin
  insert into home_banners(image_url, placement) values ('https://x.supabase.co/x.jpg', 'middle');
  raise exception 'FAILED: a banner got an unknown place';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  banners go only top or bottom';
end $$;
reset role;
select pg_temp.as_user(:customer);
select pg_temp.check((select count(*) from home_banners) = 2, 'customers see only active banners');
select pg_temp.check((select placement from home_banners where title = 'عرض') = 'top', 'banners default to the top slider');
select pg_temp.check((select placement from home_banners where title = 'تحت') = 'bottom', 'a banner can go in the bottom slider');
select pg_temp.check((select image_url is not null from store_categories where slug = 'restaurants'), 'customers see the section photo');
do $$ begin
  insert into home_banners(image_url) values ('https://evil.example/x.jpg');
  raise exception 'FAILED: a customer added a banner';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  customers cannot add banners';
end $$;
reset role;

-- ---------- store app: days off, cover, sales report ----------
select pg_temp.as_user(:owner1);
select public.store_save_hours(:store1, true, '[{"weekday":0,"opens":"09:00","closes":"23:00"}]');
select public.store_save_holidays(:store1, array['2027-01-03'::date, '2020-01-01'::date]);
select pg_temp.check((select count(*) from store_holidays where store_id = :store1) = 1, 'days off saved (past days dropped)');
select public.store_set_cover(:store1, 'https://x.supabase.co/storage/v1/object/public/avatars/a/cover.jpg');
select pg_temp.check((public.store_sales_report(:store1, current_date - 30, current_date)->>'orders')::int >= 0, 'owner reads the sales report');
reset role;
select pg_temp.check(not public.store_within_hours(:store1, '2027-01-03 10:00+02'), 'closed on a day off');
select pg_temp.check(public.store_within_hours(:store1, '2027-01-10 10:00+02'), 'open on a normal Sunday');
select pg_temp.check(public.store_next_opening(:store1, '2027-01-02 23:30+02') = '2027-01-10 09:00+02', 'next opening skips the day off');
select pg_temp.check((select cover_url is not null from stores where id = :store1), 'cover photo saved');
select pg_temp.as_user(:owner2);
do $$ begin
  perform public.store_sales_report('50000000-0000-0000-0000-000000000001', current_date - 7, current_date);
  raise exception 'FAILED: another store read the sales report';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  other stores cannot read the sales report';
end $$;
select pg_temp.check((select count(*) from store_holidays where store_id = '50000000-0000-0000-0000-000000000001') = 0, 'other stores cannot see days off');
reset role;
select pg_temp.as_user(:owner1);
select public.store_save_holidays(:store1, '{}');
select public.store_save_hours(:store1, false, '[]');
reset role;

-- ---------- account settings ----------
select pg_temp.as_user(:customer);
update profiles set email = 'me@example.com', notify_offers = false where id = auth.uid();
select pg_temp.check((select email = 'me@example.com' and not notify_offers from profiles where id = auth.uid()), 'customer saves email and offers choice');
do $$ begin
  update profiles set phone = '+970599999999' where id = auth.uid();
  raise exception 'FAILED: customer changed the phone directly';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  phone changes only through a confirmed code';
end $$;
reset role;
insert into auth.users(id, phone) values ('00000000-0000-0000-0000-000000000088', '970590000088');
select pg_temp.as_user('00000000-0000-0000-0000-000000000088');
select pg_temp.check((select phone from profiles where id = auth.uid()) = '+970590000088', 'new account has its phone');
reset role;
update auth.users set phone = '972501234588' where id = '00000000-0000-0000-0000-000000000088';
select pg_temp.as_user('00000000-0000-0000-0000-000000000088');
select public.sync_my_phone();
select pg_temp.check((select phone from profiles where id = auth.uid()) = '+972501234588', 'confirmed new number copied to the profile');
insert into addresses(customer_id, area_id, label, details) values (auth.uid(), (select id from service_areas limit 1), 'البيت', 'x');
select public.delete_my_account();
reset role;
select pg_temp.check((select phone is null and not is_active and deleted_at is not null and full_name = 'حساب محذوف'
                        from profiles where id = '00000000-0000-0000-0000-000000000088'), 'deleted account is anonymous');
select pg_temp.check((select count(*) from addresses where customer_id = '00000000-0000-0000-0000-000000000088') = 0, 'deleted account addresses removed');
select pg_temp.check((select phone is null from auth.users where id = '00000000-0000-0000-0000-000000000088'), 'number freed for a new sign-up');

-- ---------- coupons and free delivery (off until the admin turns them on) ----------
update stores set is_open = true, is_suspended = false where id = :store1;
select pg_temp.as_user(:admin);
insert into coupons(code, title, kind, value, min_order, max_uses) values ('WELCOME10', 'أهلين', 'amount', 10, 20, 50);
insert into store_delivery_offers(store_id, kind, min_order, funded_by) values (:store1, 'free', 30, 'store');
do $$ begin
  insert into coupons(code, kind, value, funded_by) values ('NOSTORE', 'amount', 5, 'store');
  raise exception 'FAILED: a store-funded coupon without a store';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  a store-funded coupon needs its store';
end $$;
reset role;
select pg_temp.as_user(:customer);
select pg_temp.check((select coupons_enabled = false and free_delivery_enabled = false from public_settings),
                     'coupons and free delivery start switched off');
select pg_temp.check((select count(*) from store_delivery_offers) = 0, 'customers do not see delivery offers while off');
select pg_temp.check((public.check_coupon('welcome10', :store1, 48, 10)->>'ok')::boolean = false, 'coupon refused while off');
reset role;
update platform_settings set coupons_enabled = true, free_delivery_enabled = true where id;
select pg_temp.as_user(:customer);
select pg_temp.check((select count(*) from store_delivery_offers) = 1, 'customers see the store''s free delivery when on');
select pg_temp.check((public.check_coupon('welcome10', :store1, 48, 0)->>'discount')::numeric = 10, 'coupon gives 10 ₪');
select pg_temp.check((public.check_coupon('welcome10', :store1, 15, 0)->>'ok')::boolean = false, 'coupon needs 20 ₪ of products');
select pg_temp.check((public.check_coupon('NOPE', :store1, 48, 0)->>'ok')::boolean = false, 'unknown code refused');
insert into t select 'o_promo', (public.place_order(:store1,
  (select jsonb_agg(x) from (
     select jsonb_build_object('product_id', id, 'quantity', case when name = 'وجبة برغر لحم' then 2 else 1 end) x
     from products where store_id = :store1 and name in ('وجبة برغر لحم','بطاطا مقلية')) q),
  'delivery', :home, 'أحمد', '+970590000002', 'cash', null, null, 'welcome10')).id;
select pg_temp.check((select subtotal = 48 and delivery_fee = 10 and delivery_discount = 10 and coupon_discount = 10
                      and total = 38 and store_commission_amount = 4.80 and coupon_code = 'WELCOME10'
                      from orders where id = (select id from t where k = 'o_promo')),
                     'free delivery (store) + 10 ₪ coupon: 48 - 10 + 10 - 10 = 38, commission unchanged');
do $$ begin
  perform public.place_order('50000000-0000-0000-0000-000000000001',
    (select jsonb_agg(jsonb_build_object('product_id', id, 'quantity', 2)) from products
      where store_id = '50000000-0000-0000-0000-000000000001' and name = 'وجبة برغر لحم'),
    'delivery', 'ad000000-0000-0000-0000-000000000001', 'أحمد', '+970590000002', 'cash', null, null, 'WELCOME10');
  raise exception 'FAILED: coupon used twice';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  one use per customer (%)', sqlerrm;
end $$;
reset role;
update orders set courier_id = :cap1, status = 'delivered' where id = (select id from t where k = 'o_promo');
select public.record_order_finance((select id from t where k = 'o_promo'));
select pg_temp.check((select sum(amount) from ledger_entries
                       where order_id = (select id from t where k = 'o_promo') and entry_type = 'promo_courier_credit') = 20,
                     'cash order: platform owes the captain the 20 ₪ he did not collect');
select pg_temp.check((select sum(amount) from ledger_entries
                       where order_id = (select id from t where k = 'o_promo') and entry_type = 'promo_store') = -10,
                     'the store pays for its free delivery');
select pg_temp.check((select sum(amount) from ledger_entries
                       where order_id = (select id from t where k = 'o_promo') and entry_type = 'promo_platform') = -10,
                     'the platform pays for its coupon');
update orders set delivery_fee = 12 where id = (select id from t where k = 'o_promo');
select pg_temp.check((select total = 40 and delivery_discount = 10 from orders where id = (select id from t where k = 'o_promo')),
                     'changing the fee later keeps the discounts in the total');
update platform_settings set coupons_enabled = false, free_delivery_enabled = false where id;

-- ---------- scheduled orders ----------
update stores set is_open = true, is_suspended = false, scheduled_orders_enabled = true, hours_enabled = false where id = :store1;
delete from store_hours where store_id = :store1;
select pg_temp.as_user(:customer);
select pg_temp.check((select count(*) from public.scheduled_slots(:store1)) > 0, 'scheduled slots are offered');
select pg_temp.check((select bool_and(((public.scheduled_ready_at('delivery', t) at time zone 'Asia/Jerusalem')::time
                                       between time '08:00' and time '23:00')
                             and t >= now() + interval '30 minutes' and t <= now() + interval '7 days')
                      from public.scheduled_slots(:store1) t),
                     'without hours: slots only between 08:00 and 23:00, 30 minutes to 7 days ahead');
select pg_temp.check((select count(*) from public.scheduled_slots(:store2)) = 0
                      or (select scheduled_orders_enabled from stores where id = :store2),
                     'no slots for a store without scheduled orders');
do $$ begin
  perform public.place_order('50000000-0000-0000-0000-000000000001',
    (select jsonb_agg(jsonb_build_object('product_id', id, 'quantity', 1)) from products
      where store_id = '50000000-0000-0000-0000-000000000001' and name = 'بطاطا مقلية'),
    'delivery', 'ad000000-0000-0000-0000-000000000001', 'أحمد', '+970590000002', 'cash', null,
    ((current_date + 1) + time '03:00') at time zone 'Asia/Jerusalem');
  raise exception 'FAILED: order at 3 am accepted';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  3 am refused (%)', sqlerrm;
end $$;
insert into t select 'o_sched', (public.place_order(:store1,
  (select jsonb_agg(jsonb_build_object('product_id', id, 'quantity', 1)) from products
    where store_id = :store1 and name = 'بطاطا مقلية'),
  'delivery', :home, 'أحمد', '+970590000002', 'cash', null,
  (select max(s) from public.scheduled_slots(:store1) s))).id;
select pg_temp.check((select scheduled_for is not null and status = 'pending_store' from orders
                      where id = (select id from t where k = 'o_sched')), 'scheduled order placed');
reset role;
select pg_temp.as_user(:owner1);
select public.store_accept_order((select id from t where k = 'o_sched'), 20);
reset role;
select pg_temp.check((select expected_ready_at = scheduled_for - interval '15 minutes' and status = 'preparing'
                      from orders where id = (select id from t where k = 'o_sched')),
                     'accepted early: ready 15 minutes before the delivery time');
select pg_temp.check((select count(*) from dispatch_offers where order_id = (select id from t where k = 'o_sched')) = 0,
                     'no captain is called days ahead');
select pg_temp.check(public.remind_scheduled_prep() = 0, 'no prep reminder before its time');
update orders set expected_ready_at = now() + interval '10 minutes' where id = (select id from t where k = 'o_sched');
select pg_temp.check(public.remind_scheduled_prep() = 1, 'prep reminder when it is time to start');
select pg_temp.check((select count(*) from notifications where user_id = :owner1 and data->>'type' = 'scheduled_prep') = 1,
                     'the store owner gets the reminder');
select pg_temp.check(public.remind_scheduled_prep() = 0, 'the reminder is sent once');
-- with working hours: only times the store works (ready time inside the hours)
update stores set hours_enabled = true where id = :store1;
insert into store_hours(store_id, weekday, opens_at, closes_at)
  select :store1, d, '12:00', '20:00' from generate_series(0, 6) d;
select pg_temp.check((select count(*) > 0 and bool_and(public.store_within_hours(:store1, public.scheduled_ready_at('delivery', t)))
                      from public.scheduled_slots(:store1) t), 'with hours: every slot is inside the working hours');
select pg_temp.check((select bool_and(public.store_within_hours(:store1, t)) from public.scheduled_slots(:store1, 'pickup') t),
                     'pickup slots are inside the working hours');
update orders set status = 'cancelled' where id = (select id from t where k = 'o_sched');
delete from store_hours where store_id = :store1;
update stores set hours_enabled = false, scheduled_orders_enabled = false where id = :store1;

-- ---------- store: «صنف مش متوفر» ----------
create or replace function pg_temp.place_burger_fries() returns uuid language sql as $f$
  select (public.place_order('50000000-0000-0000-0000-000000000001'::uuid,
    (select jsonb_agg(x) from (
       select jsonb_build_object('product_id', id, 'quantity', case when name = 'وجبة برغر لحم' then 2 else 1 end) x
       from products where store_id = '50000000-0000-0000-0000-000000000001'::uuid and name in ('وجبة برغر لحم','بطاطا مقلية')) q),
    'delivery', (select id from addresses where customer_id = auth.uid() order by created_at limit 1), 'أحمد', '+970590000002', 'cash')).id
$f$;
select pg_temp.as_user(:customer);
insert into t select 'o_miss', pg_temp.place_burger_fries();
insert into t select 'o_miss2', pg_temp.place_burger_fries();
insert into t select 'o_miss3', pg_temp.place_burger_fries();
reset role;
insert into t select 'fries', id from order_items where order_id = (select id from t where k = 'o_miss') and product_name = 'بطاطا مقلية';
select pg_temp.as_user(:owner2);
do $$ begin
  perform public.store_mark_unavailable((select id from t where k = 'o_miss'), array[(select id from t where k = 'fries')]);
  raise exception 'FAILED: another store marked items';
exception when others then if sqlerrm like 'FAILED%' then raise; end if; raise notice 'ok  another store cannot mark items';
end $$;
reset role;
select pg_temp.as_user(:owner1);
do $$ begin
  perform public.store_mark_unavailable((select id from t where k = 'o_miss'),
    (select array_agg(id) from order_items where order_id = (select id from t where k = 'o_miss')));
  raise exception 'FAILED: all items marked';
exception when others then if sqlerrm like 'FAILED%' then raise; end if; raise notice 'ok  all items missing → refused (reject instead)';
end $$;
select public.store_mark_unavailable((select id from t where k = 'o_miss'), array[(select id from t where k = 'fries')]);
reset role;
select pg_temp.check((select status = 'on_hold' and total = 58 from orders where id = (select id from t where k = 'o_miss')),
                     'missing item: order on hold, nothing changed yet');
select pg_temp.check((select new_total = 50 and source = 'store' and description = 'غير متوفر عند المتجر: 1× بطاطا مقلية'
                      from order_change_requests where order_id = (select id from t where k = 'o_miss')),
                     'missing item: new total worked out (2×20 + fee 10 = 50)');
select pg_temp.check((select body = 'غير متوفر عند المتجر: 1× بطاطا مقلية — الإجمالي الجديد 50.00 ₪' from notifications
                      where user_id = :customer and data->>'type' = 'change_request' order by created_at desc limit 1),
                     'customer told what is missing and the new total');
select pg_temp.check(public.translate_text('غير متوفر عند المتجر: 1× بطاطا مقلية — الإجمالي الجديد 50.00 ₪', 'en')
                     = 'Not available at the store: 1× بطاطا مقلية — new total 50.00 ₪', 'missing-item notification translates');
select pg_temp.as_user(:customer);
select public.respond_change_request((select id from order_change_requests where order_id = (select id from t where k = 'o_miss')), true);
reset role;
select pg_temp.check((select status = 'pending_store' and subtotal = 40 and discount_total = 0 and total = 50
                             and store_commission_amount = 4.00 from orders where id = (select id from t where k = 'o_miss')),
                     'approved: item removed, totals and commission recalculated, back to the store');
select pg_temp.check((select count(*) = 1 from order_items where order_id = (select id from t where k = 'o_miss')),
                     'approved: the missing item left the order');
select pg_temp.check((select count(*) = 1 from notifications where user_id = :owner1 and data->>'type' = 'change_approved'),
                     'store told the customer approved');
-- rejected after the store accepted → cancelled
select pg_temp.as_user(:owner1);
select public.store_accept_order((select id from t where k = 'o_miss2'), 10);
select public.store_mark_unavailable((select id from t where k = 'o_miss2'),
  array[(select id from order_items where order_id = (select id from t where k = 'o_miss2') and product_name = 'بطاطا مقلية')]);
reset role;
select pg_temp.as_user(:customer);
select public.respond_change_request((select id from order_change_requests where order_id = (select id from t where k = 'o_miss2')), false);
reset role;
select pg_temp.check((select status = 'cancelled' and cancelled_by_role = 'customer' and total = 58
                      from orders where id = (select id from t where k = 'o_miss2')), 'rejected: order cancelled, totals untouched');
select pg_temp.check((select count(*) = 2 from order_items where order_id = (select id from t where k = 'o_miss2')),
                     'rejected: items untouched');
-- no answer in time → cancelled, even if the platform keeps admin changes as they were
update platform_settings set modified_order_timeout_action = 'keep_original' where id;
select pg_temp.as_user(:owner1);
select public.store_mark_unavailable((select id from t where k = 'o_miss3'),
  array[(select id from order_items where order_id = (select id from t where k = 'o_miss3') and product_name = 'بطاطا مقلية')]);
reset role;
update order_change_requests set expires_at = now() - interval '1 second' where order_id = (select id from t where k = 'o_miss3');
select public.run_dispatch();
select pg_temp.check((select status = 'cancelled' and cancelled_by_role = 'system' from orders where id = (select id from t where k = 'o_miss3')),
                     'no answer: order cancelled');
update platform_settings set modified_order_timeout_action = 'cancel' where id;
update orders set status = 'cancelled' where id = (select id from t where k = 'o_miss');
update dispatch_offers set status = 'withdrawn' where status = 'offered'
   and order_id in (select id from t where k like 'o_miss%');
-- ---------- store: a missing add-on ----------
select pg_temp.as_user(:customer);
insert into t select 'o_addon', (public.place_order(:store2,
  jsonb_build_array(jsonb_build_object('product_id', (select id from products where name = 'فخفخينا'), 'quantity', 2, 'size', 'كبير',
    'addon_ids', jsonb_build_array('ad0d0000-0000-0000-0000-000000000002', 'ad0d0000-0000-0000-0000-000000000003'))),
  'pickup', null, 'أحمد', '+970590000002')).id;
reset role;
insert into t select 'cup', id from order_items where order_id = (select id from t where k = 'o_addon');
select pg_temp.as_user(:owner2);
do $$ begin
  perform public.store_mark_unavailable((select id from t where k = 'o_addon'), '{}'::uuid[],
    jsonb_build_array(jsonb_build_object('item_id', (select id from t where k = 'cup'), 'name', 'قشطة')));
  raise exception 'FAILED: an add-on that is not on the order was marked';
exception when others then if sqlerrm like 'FAILED%' then raise; end if; raise notice 'ok  only add-ons on the order can be marked';
end $$;
select public.store_mark_unavailable((select id from t where k = 'o_addon'), '{}'::uuid[],
  jsonb_build_array(jsonb_build_object('item_id', (select id from t where k = 'cup'), 'name', 'عسل')));
reset role;
select pg_temp.check((select new_total = 36 and description like 'غير متوفر عند المتجر: عسل (فخفخينا)'
                      from order_change_requests where order_id = (select id from t where k = 'o_addon')),
                     'missing add-on: new total without it (2 × 18 = 36)');
select pg_temp.as_user(:customer);
select public.respond_change_request((select id from order_change_requests where order_id = (select id from t where k = 'o_addon')), true);
reset role;
select pg_temp.check((select unit_price = 18 and line_total = 36 and jsonb_array_length(addons) = 1 and addons->0->>'name' = 'كاشو'
                      from order_items where id = (select id from t where k = 'cup')),
                     'approved: the add-on left the cup, the cup stays');
select pg_temp.check((select subtotal = 36 and total = 36 and status = 'pending_store' from orders where id = (select id from t where k = 'o_addon')),
                     'approved: order totals without the add-on');
update orders set status = 'cancelled' where id = (select id from t where k = 'o_addon');
-- ---------- admin deletes a product ----------
select pg_temp.as_user(:admin);
delete from products where store_id = :store1 and name = 'بطاطا مقلية';
reset role;
select pg_temp.check(not exists (select 1 from products where store_id = :store1 and name = 'بطاطا مقلية'), 'admin deletes a product');
select pg_temp.check((select count(*) > 0 from order_items where product_name = 'بطاطا مقلية' and product_id is null),
                     'past orders keep the deleted product''s name and price');
select pg_temp.as_user(:owner1);
delete from products where store_id = :store1;
reset role;
select pg_temp.check((select count(*) > 0 from products where store_id = :store1), 'a store cannot delete products');

-- ---------- customer notifications in the customer's language ----------
select pg_temp.as_user(:customer);
select public.set_my_language('he');
reset role;
select public.notify_user(:customer, 'الكابتن استلم طلبك', 'طلبك رقم 1042 في الطريق إليك', '{"type":"picked_up","sound":""}');
select pg_temp.check((select title = 'השליח אסף את ההזמנה שלך' and body = 'ההזמנה שלך מס׳ 1042 בדרך אליך'
                             and data->>'type' = 'picked_up'
                      from notifications where user_id = :customer order by created_at desc, id limit 1),
                     'Hebrew customer: notification in Hebrew, type kept');
update profiles set language = 'en' where id = :customer;
select public.notify_user(:customer, 'تم إلغاء طلبك', 'تم إلغاء الطلب رقم 1043: المتجر مسكّر', '{"type":"order_cancelled"}');
select pg_temp.check((select title = 'Your order was cancelled' and body = 'Order #1043 was cancelled: المتجر مسكّر'
                      from notifications where user_id = :customer order by created_at desc, id limit 1),
                     'English customer: two-part pattern keeps the reason');
select public.notify_user(:owner1, 'هناك طلبية من وصّللي', 'طلب جديد رقم 1044', '{"type":"new_order"}');
select pg_temp.check((select title = 'هناك طلبية من وصّللي' from notifications where user_id = :owner1
                      order by created_at desc, id limit 1), 'store notifications stay Arabic');
select pg_temp.check(public.translate_text('نص ما إله ترجمة', 'en') = 'نص ما إله ترجمة', 'no match: Arabic kept');
select pg_temp.check(public.translate_text('{x} — الإجمالي الجديد 55 ₪', 'en') is not null, 'regex characters in text are safe');
update profiles set language = 'ar' where id = :customer;
select public.notify_user(:customer, 'الكابتن اقترب من موقعك', 'جهّز حالك، طلبك رقم 1 صار قريب', '{}');
select pg_temp.check((select title = 'الكابتن اقترب من موقعك' from notifications where user_id = :customer
                      order by created_at desc, id limit 1), 'Arabic customer unchanged');
do $$ begin
  perform public.set_my_language('fr');
  raise exception 'FAILED: unknown language accepted';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  unknown language refused';
end $$;
delete from notifications where (user_id in (:customer, :owner1) and body like '%104_%') or body like 'جهّز حالك، طلبك رقم 1 صار قريب';

-- ---------- names in Hebrew and English ----------
select pg_temp.check((select name_he = 'שווארמה' and name_en = 'Shawarma' from store_categories where slug = 'shawarma'),
                     'built-in sections come with Hebrew and English names');
select pg_temp.as_user(:customer);
select pg_temp.check((select count(*) from home_banners where title_en is null) >= 0, 'customers can read banner translations');
reset role;
select pg_temp.as_user(:admin);
update store_categories set name_en = 'Shawarma & wraps' where slug = 'shawarma';
select pg_temp.check((select name_en = 'Shawarma & wraps' from store_categories where slug = 'shawarma'), 'admin edits a section''s English name');
do $$ begin
  insert into home_banners(image_url, image_url_he) values ('https://x/a.jpg', 'not a link');
  raise exception 'FAILED: bad Hebrew banner link accepted';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  Hebrew banner picture must be a link';
end $$;
reset role;
select pg_temp.check(public.translate_text('تم تسليم طلبك رقم 77، بالهنا والعافية', 'he') = 'ההזמנה שלך מס׳ 77 נמסרה, בתיאבון!',
                     'delivered notification translates to Hebrew');

-- ---------- pickup order: accepted and ready notifications ----------
select pg_temp.as_user(:customer);
insert into t select 'pk', (public.place_order(:store2,
  jsonb_build_array(jsonb_build_object('product_id', (select id from products where name = 'فخفخينا'), 'quantity', 1, 'size', 'كبير')),
  'pickup', null, 'أحمد', '+970590000002')).id;
reset role;
select pg_temp.as_user(:owner2);
select public.store_accept_order((select id from t where k = 'pk'), 10);
select public.store_mark_ready((select id from t where k = 'pk'));
reset role;
select pg_temp.check((select array_agg(data->>'type' order by data->>'type') from notifications
                      where user_id = :customer and data->>'order_id' = (select id from t where k = 'pk')::text)
                     = array['ready_for_pickup','store_accepted'], 'pickup: customer told it was accepted and is ready');
select pg_temp.as_user(:owner2);
select public.store_mark_collected((select id from t where k = 'pk'));
reset role;
select pg_temp.check((select count(*) from notifications where user_id = :customer and data->>'type' = 'delivered'
                      and data->>'order_id' = (select id from t where k = 'pk')::text) = 0,
                     'pickup collected: no «وصل طلبك»');

-- ---------- browse sections (admin) ----------
select pg_temp.as_user(:admin);
select public.admin_set_store_categories(:store2, array[(select id from store_categories where slug = 'ice_cream'),
                                                        (select id from store_categories where slug = 'drinks_sweets')]);
select pg_temp.check((select count(*) from store_category_links where store_id = :store2) = 1, 'extra categories saved (main one skipped)');
do $$ begin
  perform public.admin_delete_category((select id from store_categories where slug = 'grocery'));
  raise exception 'FAILED: category in use was deleted';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  category in use cannot be deleted';
end $$;
select public.admin_delete_category((select id from store_categories where slug = 'work_tools'));
select pg_temp.check((select count(*) from store_categories where slug = 'work_tools') = 0, 'unused category deleted');
update stores set is_open = true where id = '50000000-0000-0000-0000-000000000006';
select pg_temp.check((select not is_open from stores where id = '50000000-0000-0000-0000-000000000006'), 'coming-soon store cannot open');
reset role;
select pg_temp.as_user(:customer);
do $$ begin
  perform public.place_order('50000000-0000-0000-0000-000000000006', '[]'::jsonb, 'pickup', null, 'أحمد', '+970590000002');
  raise exception 'FAILED: ordered from a coming-soon store';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  no orders from a coming-soon store';
end $$;
reset role;

-- ---------- delete a store ----------
select pg_temp.as_user(:admin);
select pg_temp.check(public.admin_delete_store(:store1) = 'archived', 'store with orders is archived, history kept');
insert into stores(id, area_id, name) values ('50000000-0000-0000-0000-000000000099', 'a0000000-0000-0000-0000-00000000000e', 'متجر للحذف');
select pg_temp.check(public.admin_delete_store('50000000-0000-0000-0000-000000000099') = 'deleted', 'empty store is deleted');
reset role;
select pg_temp.as_user(null);
select pg_temp.check((select count(*) from public_stores where id = :store1) = 0, 'archived store hidden from customers');
reset role;

-- ---------- phone numbers (Palestinian and Israeli lines) ----------
select pg_temp.check(public.normalize_phone('0599 123 456') = '+970599123456', 'Jawwal 059 → +970');
select pg_temp.check(public.normalize_phone('0569123456') = '+970569123456', 'Ooredoo 056 → +970');
select pg_temp.check(public.normalize_phone('052-123-4567') = '+972521234567', 'Israeli 052 → +972');
select pg_temp.check(public.normalize_phone('00972541234567') = '+972541234567', '00972 kept as +972');
select pg_temp.check(public.normalize_phone('+970599123456') = '+970599123456', '+970 kept');

-- ---------- push notifications ----------
select pg_temp.as_user(:owner1);
select public.register_device_token('test-token-aaaaaaaaaaaaaaaaaaaaaaaaaaaa', 'android');
reset role;
select pg_temp.check((select user_id from device_tokens where token = 'test-token-aaaaaaaaaaaaaaaaaaaaaaaaaaaa') = :owner1::uuid,
                     'phone push address saved for the store owner');
select pg_temp.as_user(:cap1);
select public.register_device_token('test-token-aaaaaaaaaaaaaaaaaaaaaaaaaaaa', 'android');
reset role;
select pg_temp.check((select user_id from device_tokens where token = 'test-token-aaaaaaaaaaaaaaaaaaaaaaaaaaaa') = :cap1::uuid,
                     'signing in with another number moves the phone');
insert into wassilni_meta.push_config(url, secret) values ('http://127.0.0.1:9/push', 'x')
  on conflict (id) do update set url = excluded.url;
select public.notify_user(:cap1::uuid, 'تجربة', 'تجربة إشعار', '{}');
select pg_temp.check((select count(*) from notifications where user_id = :cap1::uuid and title = 'تجربة') = 1,
                     'a notification is saved even when the push cannot be sent');
-- a new order still waiting for the store rings again (not saved in the inbox)
select pg_temp.as_user(:owner1);
select public.register_device_token('test-token-bbbbbbbbbbbbbbbbbbbbbbbbbbbb', 'android');
reset role;
update orders set status = 'pending_store', created_at = now() - interval '1 minute'
  where id = (select id from orders where store_id = :store1 order by created_at limit 1);
select pg_temp.check(public.remind_pending_orders(20, 10) >= 1, 'waiting order: store reminded again');
select pg_temp.check(public.remind_pending_orders(20, 10) = 0, 'no second reminder before the interval');
delete from wassilni_meta.push_config;

-- an order to a store with no owner account alerts the admin team
update stores set owner_id = null where id = :store2;
select pg_temp.as_user(:customer);
insert into t select 'o_no_owner', (public.place_order(:store2,
  jsonb_build_array(jsonb_build_object('product_id', (select id from products where name = 'فخفخينا'), 'quantity', 1, 'size', 'كبير')),
  'pickup', null, 'أحمد', '+970590000002')).id;
reset role;
select pg_temp.check((select count(*) from admin_alerts where type = 'store_no_owner'
                      and order_id = (select id from t where k = 'o_no_owner')) = 1,
                     'order to a store without an owner: admin alerted');
update stores set owner_id = :owner2 where id = :store2;

-- ---------- captain cash float («عهدة») and the daily cash sheet ----------
create temp table cash_before as
  select coalesce(sum(amount), 0) as bal from ledger_entries where party_type = 'courier' and party_id = :cap1;
select pg_temp.as_user(:admin);
select public.admin_give_float(:cap1, 100, 'عهدة الصبح');
create temp table cash_row as
  select r from public.admin_courier_cash() r where r->>'courier_id' = :cap1;
reset role;
select pg_temp.check((select (r->>'float_amount')::numeric = 100 from cash_row), 'float recorded for today');
select pg_temp.check((select (r->>'in_hand')::numeric = 100 + (r->>'collected')::numeric - (r->>'paid_to_stores')::numeric
                             and (r->>'to_hand_over')::numeric = (r->>'in_hand')::numeric - (r->>'courier_share')::numeric
                      from cash_row), 'in hand = float + collected - paid; hands over all but his share');
select pg_temp.check((select (r->>'collected')::numeric > 0 and (r->>'paid_to_stores')::numeric > 0 from cash_row),
                     'today''s cash orders counted (collected and paid to stores)');
select pg_temp.check((select data->>'type' = 'courier_float' from notifications where user_id = :cap1
                      order by created_at desc limit 1), 'captain notified about the float');
select pg_temp.as_user(:cap1);
select pg_temp.check((select (public.courier_my_cash()->>'float_amount')::numeric = 100
                             and public.courier_my_cash() ? 'to_hand_over' and not public.courier_my_cash() ? 'phone'),
                     'captain sees his own cash sheet');
do $$ begin
  perform public.admin_give_float('00000000-0000-0000-0000-000000000021', 1000);
  raise exception 'FAILED: captain gave himself a float';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  only the admin team records a float (%)', sqlerrm;
end $$;
reset role;
select pg_temp.as_user(:admin);
select public.admin_receive_courier_cash(:cap1, public.local_day(), (select (r->>'to_hand_over')::numeric from cash_row), 'cash');
reset role;
select pg_temp.check((select coalesce(sum(amount), 0) from ledger_entries where party_type = 'courier' and party_id = :cap1)
                     = (select bal from cash_before) + (select (r->>'to_hand_over')::numeric - 100 from cash_row),
                     'cash above the float is settled against his balance');
select pg_temp.check((select received_at is not null from courier_floats where courier_id = :cap1 and day = public.local_day()),
                     'float closed for the day');
select pg_temp.as_user(:admin);
do $$ begin
  perform public.admin_receive_courier_cash('00000000-0000-0000-0000-000000000021', public.local_day(), 5);
  raise exception 'FAILED: received twice';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  cash is received once per day (%)', sqlerrm;
end $$;
-- a shortfall below the float becomes a debt on the captain's balance
select public.admin_give_float(:cap2, 50);
create temp table cap2_before as
  select coalesce(sum(amount), 0) as bal from ledger_entries where party_type = 'courier' and party_id = :cap2;
create temp table cap2_row as select r from public.admin_courier_cash() r where r->>'courier_id' = :cap2;
select public.admin_receive_courier_cash(:cap2, public.local_day(), 30);
reset role;
select pg_temp.check((select coalesce(sum(amount), 0) from ledger_entries where party_type = 'courier' and party_id = :cap2)
                     = (select bal from cap2_before) - 20, 'returned 30 of a 50 float: he owes 20 more');
-- ---------- invite a friend ----------
select pg_temp.as_user(:admin);
update referral_program set enabled = true, friend_kind = 'percent', friend_value = 20, friend_max = 15,
                            inviter_kind = 'amount', inviter_value = 10, valid_days = 30;
reset role;
select pg_temp.as_user(:customer);
select public.my_referral()->>'code' as ref_code \gset
select pg_temp.check(:'ref_code' ~ '^[A-Z0-9]{6}$', 'customer gets a 6-letter invite code');
select pg_temp.check(public.my_referral()->>'code' = :'ref_code', 'the code stays the same');
select pg_temp.check(not (public.my_referral()->>'can_redeem')::boolean, 'a customer with orders cannot use a friend code');
reset role;
insert into auth.users(id, phone) values ('00000000-0000-0000-0000-000000000099', '970590000099');
select pg_temp.as_user('00000000-0000-0000-0000-000000000099');
select pg_temp.check((public.my_referral()->>'can_redeem')::boolean, 'new customer can use a friend code');
select public.redeem_referral(lower(:'ref_code'))->>'code' as gift_code \gset
select pg_temp.check(:'gift_code' like 'GIFT-%', 'friend code accepted, gift coupon made');
do $$ begin
  perform public.redeem_referral((select referral_code from profiles where id = '00000000-0000-0000-0000-000000000002'));
  raise exception 'FAILED: friend code used twice';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  a friend code works once';
end $$;
-- general coupons are switched off here; the personal gift still works
select pg_temp.check((public.check_coupon(:'gift_code', :store2, 100, 10)->>'discount')::numeric = 15,
                     'gift: 20% of 100 capped at 15 ₪, even with general coupons off');
select pg_temp.check(jsonb_array_length(public.my_referral()->'coupons') = 1, 'the new customer sees the gift');
reset role;
select pg_temp.as_user(:customer);
select pg_temp.check((public.check_coupon(:'gift_code', :store2, 100, 10)->>'ok')::boolean = false,
                     'someone else cannot use a personal gift');
select pg_temp.check((select count(*) from coupons where code = :'gift_code') = 0, 'and cannot see it');
do $$ begin
  perform public.redeem_referral('ZZZZZZ');
  raise exception 'FAILED: wrong code accepted';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  unknown friend code refused';
end $$;
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-000000000099');
insert into t select 'ref1', (public.place_order(:store2,
  jsonb_build_array(jsonb_build_object('product_id', (select id from products where name = 'فخفخينا'), 'quantity', 4, 'size', 'كبير')),
  'pickup', null, 'سامي', '+970590000099', 'cash', null, null, :'gift_code')).id;
select pg_temp.check((select coupon_discount > 0 from orders where id = (select id from t where k = 'ref1')), 'gift used on the first order');
reset role;
select pg_temp.check((select count(*) from coupons where owner_id = :customer) = 0, 'no inviter gift before delivery');
select pg_temp.as_user(:owner2);
select public.store_accept_order((select id from t where k = 'ref1'), 10);
select public.store_mark_collected((select id from t where k = 'ref1'));
reset role;
select pg_temp.check((select count(*) from coupons where owner_id = :customer and kind = 'amount' and value = 10) = 1,
                     'first order done: the inviter gets 10 ₪');
select pg_temp.check((select count(*) from notifications where user_id = :customer and data->>'type' = 'referral_reward') = 1,
                     'the inviter is told');
select pg_temp.as_user(:customer);
select pg_temp.check((select (r->>'invited')::int = 1 and (r->>'rewarded')::int = 1 from public.my_referral() r),
                     'inviter sees 1 invited, 1 rewarded');
reset role;
update orders set status = 'delivered' where id = (select id from t where k = 'ref1');
select pg_temp.check((select count(*) from coupons where owner_id = :customer) = 1, 'the inviter is rewarded once');
select pg_temp.as_user(:customer);
do $$ begin
  update referral_program set enabled = false;
  if (select enabled from referral_program) = false then raise exception 'FAILED: customer changed the program'; end if;
  raise notice 'ok  customers cannot change the program';
end $$;
reset role;

-- ---------- captain sends licence and ID photos ----------
update courier_profiles set is_suspended = true, is_online = false, suspension_reason = 'انتهت رخصة القيادة',
       license_expiry = current_date - 1 where user_id = :cap2;
select pg_temp.as_user(:cap2);
do $$ begin
  perform public.courier_submit_documents('00000000-0000-0000-0000-000000000021/a.jpg', null,
    '00000000-0000-0000-0000-000000000022/id.jpg', 'L-9', current_date + 400, '123');
  raise exception 'FAILED: captain sent photos from another captain''s folder';
exception when raise_exception then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  only photos from the captain''s own folder';
end $$;
do $$ begin
  perform public.courier_submit_documents('00000000-0000-0000-0000-000000000022/l.jpg', null,
    '00000000-0000-0000-0000-000000000022/id.jpg', 'L-9', current_date - 3, '123');
  raise exception 'FAILED: expired licence accepted';
exception when raise_exception then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  licence expiry must be in the future';
end $$;
select public.courier_submit_documents('00000000-0000-0000-0000-000000000022/l.jpg', '00000000-0000-0000-0000-000000000022/lb.jpg',
  '00000000-0000-0000-0000-000000000022/id.jpg', 'L-9', current_date + 400, '123') \gset doc1_
select pg_temp.check((select count(*) from courier_documents where courier_id = :cap2 and status = 'pending') = 1,
                     'captain sees his request waiting');
do $$ begin
  perform public.admin_review_courier_documents((select id from courier_documents limit 1), true);
  raise exception 'FAILED: captain approved his own documents';
exception when raise_exception then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  captain cannot approve documents';
end $$;
reset role;
select pg_temp.check((select documents_status = 'pending' from courier_profiles where user_id = :cap2), 'profile shows documents pending');
select pg_temp.check((select count(*) from admin_alerts where type = 'courier_documents' and courier_id = :cap2 and status = 'open') = 1,
                     'admin team alerted about the new documents');
select pg_temp.as_user(:cap1);
select pg_temp.check((select count(*) from courier_documents where courier_id = :cap2) = 0, 'another captain cannot see them');
select pg_temp.as_user(:customer);
select pg_temp.check((select count(*) from courier_documents) = 0, 'customer cannot see captain documents');
select pg_temp.as_user(:admin);
select pg_temp.check((select count(*) from courier_documents where courier_id = :cap2) = 1, 'admin sees the documents');
do $$ begin
  perform public.admin_review_courier_documents((select id from courier_documents where status = 'pending' limit 1), false, ' ');
  raise exception 'FAILED: rejected without a reason';
exception when raise_exception then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  a rejection needs a reason';
end $$;
select public.admin_review_courier_documents(:'doc1_courier_submit_documents', false, 'صورة الهوية مش واضحة');
reset role;
select pg_temp.check((select documents_status = 'rejected' from courier_profiles where user_id = :cap2), 'rejected');
select pg_temp.check((select count(*) from notifications where user_id = :cap2 and title = 'أوراقك بحاجة لتعديل'
                      and body like '%صورة الهوية مش واضحة%') = 1, 'captain told why');
select pg_temp.as_user(:cap2);
select public.courier_submit_documents('00000000-0000-0000-0000-000000000022/l2.jpg', null,
  '00000000-0000-0000-0000-000000000022/id2.jpg', 'L-10', current_date + 700, null) \gset doc2_
select pg_temp.as_user(:admin);
select public.admin_review_courier_documents(:'doc2_courier_submit_documents', true);
reset role;
select pg_temp.check((select documents_status = 'approved' and license_expiry = current_date + 700 and license_number = 'L-10'
                      and national_id is not distinct from national_id and not is_suspended and suspension_reason is null
                      from courier_profiles where user_id = :cap2), 'approved: new licence saved, licence suspension lifted');
select pg_temp.check((select count(*) from notifications where user_id = :cap2 and title = 'تم اعتماد أوراقك') = 1, 'captain told it is approved');
select pg_temp.check((select count(*) from admin_alerts where type = 'courier_documents' and courier_id = :cap2 and status = 'open') = 0,
                     'documents alerts closed');
select pg_temp.as_user(:admin);
do $$ begin
  perform public.admin_review_courier_documents((select id from courier_documents where license_number = 'L-10'), false, 'x');
  raise exception 'FAILED: reviewed twice';
exception when raise_exception then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  a request is reviewed once';
end $$;
reset role;

-- deleting a captain's photos
select pg_temp.as_user(:cap2);
do $$ begin
  perform public.admin_delete_courier_documents('00000000-0000-0000-0000-000000000022');
  raise exception 'FAILED: captain deleted documents through the admin function';
exception when raise_exception then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  only the admin team deletes documents';
end $$;
select pg_temp.as_user(:admin);
do $$ begin
  perform public.admin_delete_courier_documents('00000000-0000-0000-0000-000000000022');
  raise exception 'FAILED: deleted the photos of an active captain';
exception when raise_exception then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok  an active captain must be suspended first';
end $$;
reset role;
update courier_profiles set is_suspended = true, suspension_reason = 'ترك العمل' where user_id = :cap2;
select pg_temp.as_user(:admin);
select pg_temp.check(public.admin_delete_courier_documents(:cap2) = 2, 'both sendings deleted');
reset role;
select pg_temp.check((select count(*) from courier_documents where courier_id = :cap2) = 0, 'no documents left');
select pg_temp.check((select license_number is null and national_id is null and documents_status = 'pending'
                      from courier_profiles where user_id = :cap2), 'licence and ID numbers cleared');
select pg_temp.check((select count(*) from audit_log where action = 'delete_documents') = 1, 'deletion written to the audit log');
update courier_profiles set is_suspended = false, suspension_reason = null where user_id = :cap2;

-- «حدّث التطبيق» in the customer app
select pg_temp.as_user(:admin);
do $$ begin
  update public.platform_settings set customer_min_build_android = 60 where id;
  raise exception 'FAILED: update asked for without a link';
exception when check_violation then
  raise notice 'ok  asking for an update needs a link';
end $$;
update public.platform_settings set customer_min_build_android = 60, customer_update_required = true,
  customer_update_url_android = 'https://play.google.com/store/apps/details?id=x' where id;
reset role;
set role anon;
select pg_temp.check((select customer_min_build_android = 60 and customer_min_build_ios = 0 and customer_update_required
                      from public_settings), 'a guest''s app reads which version is needed');
select pg_temp.check((select store_min_build_android = 0 and courier_min_build_android = 0 from public_settings),
                     'the customer''s update does not touch the store and captain apps');
reset role;
select pg_temp.as_user(:admin);
do $$ begin
  update public.platform_settings set courier_min_build_android = 60 where id;
  raise exception 'FAILED: captain update asked for without a link';
exception when check_violation then
  raise notice 'ok  a captain update needs a link too';
end $$;
reset role;

\o
\echo ALL TESTS PASSED
