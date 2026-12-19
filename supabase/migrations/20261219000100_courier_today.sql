-- Captain app: "today" card (deliveries, missed offers, acceptance rate, earnings).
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

grant execute on function public.courier_today() to authenticated;
