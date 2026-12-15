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
select pg_temp.check((select count(*) from public_stores) = 5, 'guest can browse 5 approved stores');
select pg_temp.check((select count(*) from products where store_id = :store1) = 7, 'guest sees only approved products');
select pg_temp.check(public.quote_delivery_fee('a0000000-0000-0000-0000-00000000000e','a0000000-0000-0000-0000-00000000000f') = 15, 'East→West fee is 15');
reset role;

-- ---------- customer ----------
select pg_temp.as_user(:customer);
select pg_temp.check((select count(*) from stores) = 0, 'customer cannot read the raw stores table (commission hidden)');
select pg_temp.check((select count(*) from platform_settings) = 0, 'customer cannot read private settings');
select pg_temp.check((select support_whatsapp from public_settings) is not null, 'customer reads public settings');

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
select public.store_accept_order((select id from t where k = 'o1'), 15);
select pg_temp.check((select count(*) from dispatch_offers) = 0, 'no captain yet: ready in 15 min, lead time 10 min');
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
select pg_temp.check((select array_agg(title order by created_at) from notifications where user_id = :customer)
                     = array['الكابتن استلم طلبك','الكابتن اقترب من موقعك'], 'customer got only the 2 agreed notifications');
select pg_temp.check((select sum(amount) from ledger_entries where party_type = 'store') = -4.80, 'store owes 4.80 commission');
select pg_temp.check((select sum(amount) from ledger_entries where party_type = 'courier') = -1.00, 'captain owes platform 10% of 10 = 1.00');
select pg_temp.check((select sum(amount) from ledger_entries where party_type = 'platform') = 5.80, 'platform revenue 5.80');
select pg_temp.check((select courier_earning from orders where id = (select id from t where k = 'o1')) = 9.00, 'captain earns 9.00');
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

\o
\echo ALL TESTS PASSED
