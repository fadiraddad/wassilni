-- Captain cash float («عهدة») and the daily cash sheet.
--  * In the morning the admin gives a captain a float, so he can pay stores
--    for cash orders before he has collected anything.
--  * During the day: cash collected from customers (cash orders delivered that
--    day) and cash paid to stores (cash store orders picked up that day).
--  * In hand = float + collected - paid. He keeps his share of the delivery
--    fees of that day's cash orders and hands over the rest.
--  * When the admin records what he received, anything above the float goes to
--    the captain's balance as a settlement (it pays the platform's share), and a
--    shortfall below the float becomes a debt on his balance.
-- Days are Jerusalem calendar days.

create table if not exists public.courier_floats (
  id               uuid primary key default gen_random_uuid(),
  courier_id       uuid not null references public.profiles(id) on delete cascade,
  day              date not null,
  amount           numeric(10,2) not null check (amount >= 0),
  notes            text,
  given_by         uuid references public.profiles(id),
  given_at         timestamptz not null default now(),
  received_amount  numeric(10,2) check (received_amount >= 0),
  received_at      timestamptz,
  received_by      uuid references public.profiles(id),
  unique (courier_id, day)
);
alter table public.courier_floats enable row level security;   -- read and written only through the functions below

create or replace function public.local_day(p_at timestamptz default now())
returns date language sql stable as $$ select (p_at at time zone 'Asia/Jerusalem')::date $$;

-- One row per captain who had a float or cash activity on that day.
create or replace function public.courier_cash_rows(p_day date, p_courier uuid default null)
returns table (courier_id uuid, courier_name text, phone text, float_amount numeric, collected numeric,
               paid_to_stores numeric, in_hand numeric, courier_share numeric, to_hand_over numeric,
               deliveries int, open_orders int, received_amount numeric, received_at timestamptz)
language sql stable security definer set search_path = public as $$
  with o as (
    select * from public.orders
    where courier_id is not null and (p_courier is null or courier_id = p_courier)
      and (public.local_day(delivered_at) = p_day or public.local_day(picked_up_at) = p_day)
  ), a as (
    select o.courier_id,
           sum(case when o.payment_method = 'cash' and o.status = 'delivered' and public.local_day(o.delivered_at) = p_day
                    then o.total else 0 end) as collected,
           sum(case when o.payment_method = 'cash' and o.kind = 'store_order' and public.local_day(o.picked_up_at) = p_day
                    then o.subtotal - o.discount_total else 0 end) as paid,
           sum(case when o.payment_method = 'cash' and o.status = 'delivered' and public.local_day(o.delivered_at) = p_day
                    then coalesce(o.courier_earning, 0) else 0 end) as share,
           count(*) filter (where o.status = 'delivered' and public.local_day(o.delivered_at) = p_day)::int as deliveries,
           count(*) filter (where o.status = 'picked_up')::int as open_orders
    from o group by o.courier_id
  ), ids as (
    select a.courier_id from a
    union select f.courier_id from public.courier_floats f
          where f.day = p_day and (p_courier is null or f.courier_id = p_courier)
  )
  select ids.courier_id, p.full_name, p.phone,
         coalesce(f.amount, 0), coalesce(a.collected, 0), coalesce(a.paid, 0),
         coalesce(f.amount, 0) + coalesce(a.collected, 0) - coalesce(a.paid, 0),
         coalesce(a.share, 0),
         coalesce(f.amount, 0) + coalesce(a.collected, 0) - coalesce(a.paid, 0) - coalesce(a.share, 0),
         coalesce(a.deliveries, 0), coalesce(a.open_orders, 0), f.received_amount, f.received_at
  from ids join public.profiles p on p.id = ids.courier_id
  left join a on a.courier_id = ids.courier_id
  left join public.courier_floats f on f.courier_id = ids.courier_id and f.day = p_day
  order by p.full_name
$$;
revoke execute on function public.courier_cash_rows(date, uuid) from public, anon, authenticated;

create or replace function public.admin_courier_cash(p_day date default null)
returns setof jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['admin']);
  perform public.require_perm('finance');
  return query select to_jsonb(r) from public.courier_cash_rows(coalesce(p_day, public.local_day())) r;
end $$;

create or replace function public.admin_give_float(p_courier uuid, p_amount numeric, p_notes text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_day date := public.local_day(); v public.courier_floats;
begin
  perform public.require_role(array['admin']);
  perform public.require_perm('finance');
  if not exists (select 1 from public.courier_profiles where user_id = p_courier) then
    raise exception 'الكابتن غير موجود';
  end if;
  if p_amount is null or p_amount < 0 or p_amount > 100000 then raise exception 'المبلغ غير صحيح'; end if;
  select * into v from public.courier_floats where courier_id = p_courier and day = v_day;
  if v.received_at is not null then raise exception 'تم استلام عهدة اليوم من الكابتن، ما بتقدر تعدّلها'; end if;
  insert into public.courier_floats(courier_id, day, amount, notes, given_by)
  values (p_courier, v_day, round(p_amount, 2), nullif(trim(p_notes), ''), auth.uid())
  on conflict (courier_id, day) do update
    set amount = excluded.amount, notes = coalesce(excluded.notes, courier_floats.notes),
        given_by = excluded.given_by, given_at = now();
  perform public.audit('courier_float', 'courier', p_courier, jsonb_build_object('day', v_day, 'amount', p_amount));
  perform public.notify_user(p_courier, 'عهدة اليوم',
    'سجّلت الإدارة عهدة بقيمة ' || round(p_amount, 2) || ' ₪ معك اليوم',
    jsonb_build_object('type', 'courier_float'));
end $$;

create or replace function public.admin_receive_courier_cash(p_courier uuid, p_day date, p_amount numeric,
                                                             p_method text default 'cash', p_notes text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v public.courier_floats; v_extra numeric;
begin
  perform public.require_role(array['admin']);
  perform public.require_perm('finance');
  if p_amount is null or p_amount < 0 or p_amount > 1000000 then raise exception 'المبلغ غير صحيح'; end if;
  if p_method not in ('cash', 'transfer') then raise exception 'طريقة الدفع غير صحيحة'; end if;
  if not exists (select 1 from public.courier_profiles where user_id = p_courier) then
    raise exception 'الكابتن غير موجود';
  end if;
  insert into public.courier_floats(courier_id, day, amount, given_by)
  values (p_courier, p_day, 0, auth.uid()) on conflict (courier_id, day) do nothing;
  select * into v from public.courier_floats where courier_id = p_courier and day = p_day for update;
  if v.received_at is not null then raise exception 'تم تسجيل الاستلام لهاليوم من قبل'; end if;
  update public.courier_floats set received_amount = round(p_amount, 2), received_at = now(), received_by = auth.uid()
   where id = v.id;
  -- the float itself just comes back; the rest pays (or adds to) what he owes the platform
  v_extra := round(p_amount, 2) - v.amount;
  if v_extra <> 0 then
    insert into public.settlements(party_type, party_id, period_start, period_end, amount, method, notes, created_by)
    values ('courier', p_courier, p_day, p_day, -v_extra, p_method,
            coalesce(nullif(trim(p_notes), ''), case when v_extra > 0 then 'تسليم كاش يوم ' else 'نقص في العهدة يوم ' end || p_day),
            auth.uid());
    insert into public.ledger_entries(party_type, party_id, entry_type, amount, description, created_by)
    values ('courier', p_courier, case when v_extra > 0 then 'settlement_received' else 'settlement_paid' end, v_extra,
            case when v_extra > 0 then 'تسليم كاش يوم ' || p_day else 'نقص في العهدة يوم ' || p_day end, auth.uid());
  end if;
  perform public.audit('courier_cash_received', 'courier', p_courier,
                       jsonb_build_object('day', p_day, 'amount', p_amount, 'float', v.amount));
end $$;

-- The captain's own sheet for today.
create or replace function public.courier_my_cash()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare r record;
begin
  perform public.require_role(array['courier']);
  select * into r from public.courier_cash_rows(public.local_day(), auth.uid());
  if r.courier_id is null then
    return jsonb_build_object('float_amount', 0, 'collected', 0, 'paid_to_stores', 0, 'in_hand', 0,
                              'courier_share', 0, 'to_hand_over', 0, 'deliveries', 0, 'open_orders', 0);
  end if;
  return to_jsonb(r) - 'courier_id' - 'courier_name' - 'phone';
end $$;

grant execute on function public.admin_courier_cash(date), public.admin_give_float(uuid, numeric, text),
  public.admin_receive_courier_cash(uuid, date, numeric, text, text), public.courier_my_cash() to authenticated;
