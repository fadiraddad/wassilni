-- Store opening hours, «مشغول» (busy) for a while, and «مغلق» until the next opening.
-- The store owner sets daily hours; a minute-by-minute job opens and closes the store on time.
-- Times are Palestine local time (Asia/Jerusalem). Overnight hours (18:00–02:00) are allowed;
-- the same opening and closing time means open all day.

alter table public.stores
  add column if not exists hours_enabled   boolean not null default false,
  add column if not exists busy_until      timestamptz,
  add column if not exists closed_until    timestamptz,
  add column if not exists hours_last_open boolean;

create or replace function public.store_within_hours(p_store uuid, p_at timestamptz default now())
returns boolean language sql stable security definer set search_path = public as $$
  with t as (select (p_at at time zone 'Asia/Jerusalem') as lt)
  select exists (
    select 1 from public.store_hours h, t
     where h.store_id = p_store and (
       -- today's hours
       (h.weekday = extract(dow from t.lt)::int and (
          h.opens_at = h.closes_at
          or (h.opens_at < h.closes_at and t.lt::time >= h.opens_at and t.lt::time < h.closes_at)
          or (h.opens_at > h.closes_at and t.lt::time >= h.opens_at)))
       -- yesterday's hours running past midnight
       or (h.weekday = extract(dow from t.lt - interval '1 day')::int
           and h.opens_at > h.closes_at and t.lt::time < h.closes_at)))
$$;

create or replace function public.store_next_opening(p_store uuid, p_at timestamptz default now())
returns timestamptz language plpgsql stable security definer set search_path = public as $$
declare v_local timestamp := p_at at time zone 'Asia/Jerusalem'; d int; h record; v timestamptz;
begin
  for d in 0..7 loop
    select * into h from public.store_hours
     where store_id = p_store and weekday = extract(dow from v_local::date + d)::int;
    if found then
      v := ((v_local::date + d) + h.opens_at) at time zone 'Asia/Jerusalem';
      if v > p_at then return v; end if;
    end if;
  end loop;
  return null;
end $$;

-- Runs every minute: busy time over → open; closed until the next opening → open; hours → open/close.
create or replace function public.store_hours_tick()
returns void language plpgsql security definer set search_path = public as $$
begin
  update public.stores s set busy_until = null,
         is_open = case when s.hours_enabled then public.store_within_hours(s.id) else true end,
         hours_last_open = case when s.hours_enabled then public.store_within_hours(s.id) end
   where s.busy_until is not null and s.busy_until <= now() and not s.is_archived and not s.is_coming_soon;

  update public.stores s set closed_until = null, is_open = true, hours_last_open = true
   where s.closed_until is not null and s.closed_until <= now() and not s.is_archived and not s.is_coming_soon;

  -- follow the hours only when they change, so the owner can still open late or close early by hand
  update public.stores s set is_open = x.w, hours_last_open = x.w
    from (select id, public.store_within_hours(id) as w from public.stores
           where hours_enabled and busy_until is null and closed_until is null
             and not is_archived and not is_coming_soon) x
   where s.id = x.id and s.hours_last_open is distinct from x.w;
end $$;

-- Owner (or admin): open / busy for N minutes / closed (until the next opening when hours are set).
create or replace function public.store_set_status(p_store_id uuid, p_status text, p_minutes int default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_until timestamptz;
begin
  if not (public.owns_store(p_store_id) or public.has_perm('stores')) then
    raise exception 'ليس لديك صلاحية لهذا الإجراء' using errcode = '42501';
  end if;
  if p_status = 'open' then
    update public.stores set is_open = true, busy_until = null, closed_until = null where id = p_store_id;
  elsif p_status = 'busy' then
    if p_minutes is null or p_minutes < 10 or p_minutes > 600 then raise exception 'اختار مدة بين 10 دقائق و10 ساعات'; end if;
    v_until := now() + make_interval(mins => p_minutes);
    update public.stores set is_open = false, busy_until = v_until, closed_until = null where id = p_store_id;
  elsif p_status = 'closed' then
    select case when hours_enabled then public.store_next_opening(id) end into v_until from public.stores where id = p_store_id;
    update public.stores set is_open = false, busy_until = null, closed_until = v_until where id = p_store_id;
  else
    raise exception 'حالة غير معروفة';
  end if;
  return jsonb_build_object('status', p_status, 'until', v_until);
end $$;

-- The old open/closed switch keeps working and clears busy / closed-until.
create or replace function public.store_set_open(p_store_id uuid, p_open boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.store_set_status(p_store_id, case when p_open then 'open' else 'closed' end);
end $$;

-- Owner (or admin): save the week's hours. p_hours = [{weekday 0=Sunday, opens "09:00", closes "23:00"}];
-- a day left out is a day off.
create or replace function public.store_save_hours(p_store_id uuid, p_enabled boolean, p_hours jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare h jsonb;
begin
  if not (public.owns_store(p_store_id) or public.has_perm('stores')) then
    raise exception 'ليس لديك صلاحية لهذا الإجراء' using errcode = '42501';
  end if;
  delete from public.store_hours where store_id = p_store_id;
  for h in select * from jsonb_array_elements(coalesce(p_hours, '[]')) loop
    if (h->>'weekday')::int not between 0 and 6 then raise exception 'يوم غير صحيح'; end if;
    insert into public.store_hours(store_id, weekday, opens_at, closes_at)
    values (p_store_id, (h->>'weekday')::int, (h->>'opens')::time, (h->>'closes')::time);
  end loop;
  if p_enabled and not exists (select 1 from public.store_hours where store_id = p_store_id) then
    raise exception 'حدد يوم واحد على الأقل';
  end if;
  -- hours_last_open = null: the next tick applies the hours right away
  update public.stores set hours_enabled = p_enabled, hours_last_open = null where id = p_store_id;
end $$;

revoke execute on function public.store_set_status(uuid, text, int), public.store_save_hours(uuid, boolean, jsonb),
                           public.store_hours_tick() from public, anon;
grant execute on function public.store_set_status(uuid, text, int), public.store_save_hours(uuid, boolean, jsonb)
  to authenticated;
grant execute on function public.store_within_hours(uuid, timestamptz), public.store_next_opening(uuid, timestamptz)
  to anon, authenticated;

-- The owner sees the state; customers see «مشغول حتى…» and «بيفتح الساعة…».
create or replace view public.my_stores as
  select s.id, s.name, s.description, s.logo_url, s.cover_url, s.phone, s.address_text,
         s.area_id, a.name as area_name, s.is_open, s.is_approved, s.is_suspended,
         s.avg_prep_minutes, s.rating_avg, s.rating_count, s.completed_orders,
         s.hours_enabled, s.busy_until, s.closed_until
  from public.stores s left join public.service_areas a on a.id = s.area_id
  where s.owner_id = auth.uid() and not s.is_archived;

create or replace view public.public_stores as
  select s.id, s.category_id, c.slug as category_slug, c.name as category_name, s.area_id,
         s.name, s.description, s.logo_url, s.cover_url, s.address_text, s.latitude, s.longitude,
         s.is_open, s.is_featured, s.pickup_enabled, s.scheduled_orders_enabled, s.avg_prep_minutes,
         s.rating_avg, s.rating_count, s.completed_orders, s.created_at,
         array(select area_id from public.store_service_areas a where a.store_id = s.id) as served_area_ids,
         array(select x from (select s.category_id as x union
                              select l.category_id from public.store_category_links l where l.store_id = s.id) y
               where x is not null) as category_ids,
         s.is_coming_soon,
         s.busy_until,
         case when not s.is_open and s.hours_enabled and s.busy_until is null
              then coalesce(s.closed_until, public.store_next_opening(s.id)) end as opens_at
  from public.stores s left join public.store_categories c on c.id = s.category_id
  where (s.is_approved or s.is_coming_soon) and not s.is_suspended and not s.is_archived;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('wassilni-store-hours', '* * * * *', 'select public.store_hours_tick()');
  end if;
exception when others then
  raise notice 'store hours job not scheduled: %', sqlerrm;
end $$;
