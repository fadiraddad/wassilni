-- Store app upgrade: days off (holidays), cover photo, sales report, and «مفتوح حتى» for the owner.

-- ───────────── days off ─────────────
-- A day off closes the store all day (with «مواعيد الدوام» on). Palestine local dates.
create table if not exists public.store_holidays (
  store_id uuid not null references public.stores(id) on delete cascade,
  day      date not null,
  primary key (store_id, day)
);
alter table public.store_holidays enable row level security;
drop policy if exists store_holidays_read on public.store_holidays;
create policy store_holidays_read on public.store_holidays for select
  using (public.owns_store(store_id) or public.has_perm('stores'));
grant select on public.store_holidays to authenticated;

create or replace function public.store_is_holiday(p_store uuid, p_at timestamptz default now())
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.store_holidays
                  where store_id = p_store and day = (p_at at time zone 'Asia/Jerusalem')::date)
$$;

-- Same as before, but never open on a day off.
create or replace function public.store_within_hours(p_store uuid, p_at timestamptz default now())
returns boolean language sql stable security definer set search_path = public as $$
  with t as (select (p_at at time zone 'Asia/Jerusalem') as lt)
  select not public.store_is_holiday(p_store, p_at) and exists (
    select 1 from public.store_hours h, t
     where h.store_id = p_store and (
       (h.weekday = extract(dow from t.lt)::int and (
          h.opens_at = h.closes_at
          or (h.opens_at < h.closes_at and t.lt::time >= h.opens_at and t.lt::time < h.closes_at)
          or (h.opens_at > h.closes_at and t.lt::time >= h.opens_at)))
       or (h.weekday = extract(dow from t.lt - interval '1 day')::int
           and h.opens_at > h.closes_at and t.lt::time < h.closes_at)))
$$;

-- Same as before, skipping days off (looks up to 60 days ahead).
create or replace function public.store_next_opening(p_store uuid, p_at timestamptz default now())
returns timestamptz language plpgsql stable security definer set search_path = public as $$
declare v_local timestamp := p_at at time zone 'Asia/Jerusalem'; d int; h record; v timestamptz;
begin
  for d in 0..60 loop
    continue when exists (select 1 from public.store_holidays where store_id = p_store and day = v_local::date + d);
    select * into h from public.store_hours
     where store_id = p_store and weekday = extract(dow from v_local::date + d)::int;
    if found then
      v := ((v_local::date + d) + h.opens_at) at time zone 'Asia/Jerusalem';
      if v > p_at then return v; end if;
    end if;
  end loop;
  return null;
end $$;

-- Owner (or admin): replace the list of upcoming days off.
create or replace function public.store_save_holidays(p_store_id uuid, p_days date[])
returns void language plpgsql security definer set search_path = public as $$
begin
  if not (public.owns_store(p_store_id) or public.has_perm('stores')) then
    raise exception 'ليس لديك صلاحية لهذا الإجراء' using errcode = '42501';
  end if;
  if coalesce(array_length(p_days, 1), 0) > 60 then raise exception 'الحد الأقصى 60 يوم عطلة'; end if;
  delete from public.store_holidays where store_id = p_store_id;
  insert into public.store_holidays(store_id, day)
    select distinct p_store_id, d from unnest(coalesce(p_days, '{}')) d
     where d >= (now() at time zone 'Asia/Jerusalem')::date;
  -- the next tick applies today's state right away
  update public.stores set hours_last_open = null where id = p_store_id;
end $$;
revoke execute on function public.store_save_holidays(uuid, date[]) from public, anon;
grant execute on function public.store_save_holidays(uuid, date[]) to authenticated;
revoke execute on function public.store_is_holiday(uuid, timestamptz) from public, anon;
grant execute on function public.store_is_holiday(uuid, timestamptz) to authenticated;

-- ───────────── cover photo ─────────────
-- Store owner (or admin): the wide photo at the top of the store page. Null removes it.
create or replace function public.store_set_cover(p_store_id uuid, p_url text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not (public.owns_store(p_store_id) or public.has_perm('stores')) then
    raise exception 'ليس لديك صلاحية لهذا الإجراء' using errcode = '42501';
  end if;
  if p_url is not null and p_url !~ '^https?://' then raise exception 'رابط الصورة غير صحيح'; end if;
  update public.stores set cover_url = p_url where id = p_store_id;
end $$;
revoke execute on function public.store_set_cover(uuid, text) from public, anon;
grant execute on function public.store_set_cover(uuid, text) to authenticated;

-- ───────────── sales report ─────────────
-- Delivered store orders between two local dates: count, products total (after discounts),
-- cash / card split, rejected count, and one bucket per hour (one day), day (up to 62 days) or month.
create or replace function public.store_sales_report(p_store_id uuid, p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_unit text; v jsonb;
begin
  if not (public.owns_store(p_store_id) or public.has_perm('finance') or public.has_perm('stores')) then
    raise exception 'ليس لديك صلاحية لهذا الإجراء' using errcode = '42501';
  end if;
  if p_to < p_from or p_to - p_from > 366 then raise exception 'فترة غير صحيحة'; end if;
  v_unit := case when p_from = p_to then 'hour' when p_to - p_from <= 62 then 'day' else 'month' end;
  with o as (
    select (delivered_at at time zone 'Asia/Jerusalem') as lt, (subtotal - discount_total) as amount, payment_method
      from public.orders
     where store_id = p_store_id and kind = 'store_order' and status = 'delivered'
       and (delivered_at at time zone 'Asia/Jerusalem')::date between p_from and p_to
  ), b as (
    select case v_unit when 'hour' then to_char(lt, 'HH24')
                       when 'day' then to_char(lt, 'YYYY-MM-DD')
                       else to_char(lt, 'YYYY-MM') end as k,
           count(*) as n, sum(amount) as total
      from o group by 1 order by 1
  )
  select jsonb_build_object(
    'unit', v_unit,
    'orders', (select count(*) from o),
    'total', coalesce((select sum(amount) from o), 0),
    'cash', coalesce((select sum(amount) from o where payment_method = 'cash'), 0),
    'card', coalesce((select sum(amount) from o where payment_method = 'card'), 0),
    'rejected', (select count(*) from public.orders
                  where store_id = p_store_id and kind = 'store_order' and status = 'rejected'
                    and (created_at at time zone 'Asia/Jerusalem')::date between p_from and p_to),
    'buckets', coalesce((select jsonb_agg(jsonb_build_object('k', k, 'orders', n, 'total', total)) from b), '[]'))
  into v;
  return v;
end $$;
revoke execute on function public.store_sales_report(uuid, date, date) from public, anon;
grant execute on function public.store_sales_report(uuid, date, date) to authenticated;

-- ───────────── «مفتوح حتى» for the owner ─────────────
-- Same view as before plus closes_at at the end.
create or replace view public.my_stores as
  select s.id, s.name, s.description, s.logo_url, s.cover_url, s.phone, s.address_text,
         s.area_id, a.name as area_name, s.is_open, s.is_approved, s.is_suspended,
         s.avg_prep_minutes, s.rating_avg, s.rating_count, s.completed_orders,
         s.hours_enabled, s.busy_until, s.closed_until,
         case when s.is_open and s.hours_enabled and s.busy_until is null then public.store_closes_at(s.id) end as closes_at
  from public.stores s left join public.service_areas a on a.id = s.area_id
  where s.owner_id = auth.uid() and not s.is_archived;
