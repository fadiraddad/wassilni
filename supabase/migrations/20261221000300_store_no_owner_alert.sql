-- An order to a store with no owner account can't alert anyone at the store,
-- so it would wait forever. Tell the admin team instead («متجر بدون صاحب»).
alter table public.admin_alerts drop constraint if exists admin_alerts_type_check;
alter table public.admin_alerts add constraint admin_alerts_type_check check (type in (
  'store_no_response','store_rejected','no_courier','store_delay',
  'oversized_parcel','courier_issue','customer_cancelled','complaint',
  'license_expired','change_request_expired','new_product','new_offer',
  'store_no_owner'));

create or replace function public.alert_store_without_owner()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_store public.stores;
begin
  if new.store_id is null then return new; end if;
  select * into v_store from public.stores where id = new.store_id;
  if v_store.id is not null and v_store.owner_id is null then
    perform public.raise_alert('store_no_owner',
      'طلب رقم ' || new.order_number || ' لمتجر «' || v_store.name ||
      '» ما إله حساب صاحب متجر، فما وصله إشعار. اربط رقم صاحب المتجر من «المتاجر» أو تابع الطلب يدويًا',
      new.id, v_store.id);
  end if;
  return new;
end $$;

drop trigger if exists orders_store_without_owner on public.orders;
create trigger orders_store_without_owner after insert on public.orders
  for each row execute function public.alert_store_without_owner();

-- Orders already waiting on such a store.
insert into public.admin_alerts(type, message, order_id, store_id)
select 'store_no_owner',
       'طلب رقم ' || o.order_number || ' لمتجر «' || s.name ||
       '» ما إله حساب صاحب متجر، فما وصله إشعار. اربط رقم صاحب المتجر من «المتاجر» أو تابع الطلب يدويًا',
       o.id, s.id
from public.orders o join public.stores s on s.id = o.store_id
where s.owner_id is null and o.status = 'pending_store'
  and not exists (select 1 from public.admin_alerts a where a.order_id = o.id and a.type = 'store_no_owner');
