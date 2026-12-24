-- Captains can be settled daily, next to weekly and monthly (platform settings).
-- Stores stay weekly or monthly.

alter table public.platform_settings drop constraint if exists platform_settings_courier_settlement_cycle_check;
alter table public.platform_settings add constraint platform_settings_courier_settlement_cycle_check
  check (courier_settlement_cycle in ('daily','weekly','monthly'));

-- Settlement period that contains a day. Weeks run Saturday → Friday.
create or replace function public.settlement_period(p_cycle text, p_day date default null)
returns table(period_start date, period_end date) language sql stable as $$
  with d as (select coalesce(p_day, (now() at time zone 'Asia/Hebron')::date) as day)
  select case p_cycle when 'daily' then d.day
                      when 'weekly' then d.day - ((extract(dow from d.day)::int + 1) % 7)
                      else date_trunc('month', d.day)::date end,
         case p_cycle when 'daily' then d.day
                      when 'weekly' then d.day - ((extract(dow from d.day)::int + 1) % 7) + 6
                      else (date_trunc('month', d.day) + interval '1 month - 1 day')::date end
  from d
$$;

-- Same report as before, but days are local calendar days instead of UTC days:
-- otherwise orders delivered just after midnight count on the previous day.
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
        and public.local_day(created_at) between p_from and p_to),
    'stores', coalesce((select jsonb_agg(x order by x->>'name') from (
        select jsonb_build_object('id', st.id, 'name', st.name,
          'orders', (select count(*) from public.orders o where o.store_id = st.id and o.status = 'delivered'
                       and o.kind = 'store_order' and public.local_day(o.delivered_at) between p_from and p_to),
          'sales', (select coalesce(sum(o.subtotal - o.discount_total), 0) from public.orders o where o.store_id = st.id
                       and o.status = 'delivered' and o.kind = 'store_order' and public.local_day(o.delivered_at) between p_from and p_to),
          'balance', coalesce(sum(l.amount), 0)) as x
        from public.stores st
        left join public.ledger_entries l on l.party_type = 'store' and l.party_id = st.id
          and public.local_day(l.created_at) between p_from and p_to
        group by st.id) t), '[]'),
    'couriers', coalesce((select jsonb_agg(x order by x->>'name') from (
        select jsonb_build_object('id', p.id, 'name', p.full_name,
          'deliveries', (select count(*) from public.orders o where o.courier_id = p.id and o.status = 'delivered'
                           and public.local_day(o.delivered_at) between p_from and p_to),
          'earnings', (select coalesce(sum(o.courier_earning), 0) from public.orders o where o.courier_id = p.id
                           and o.status = 'delivered' and public.local_day(o.delivered_at) between p_from and p_to),
          'balance', coalesce(sum(l.amount), 0)) as x
        from public.profiles p
        left join public.ledger_entries l on l.party_type = 'courier' and l.party_id = p.id
          and public.local_day(l.created_at) between p_from and p_to
        where p.role = 'courier'
        group by p.id) t), '[]')
  );
end $$;
