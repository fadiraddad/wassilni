-- Customer home in the new layout: sliding ad banners, a photo per section tile,
-- and «مفتوح حتى 22:00» on store cards.

-- A photo for each section tile in «شو جاي عبالك اليوم؟» (icon is the fallback).
alter table public.store_categories add column if not exists image_url text;

-- Ad banners at the top of the home screen (and between sections).
create table if not exists public.home_banners (
  id          uuid primary key default gen_random_uuid(),
  image_url   text not null check (image_url ~ '^https?://'),
  title       text,                                         -- for the admin list and screen readers
  store_id    uuid references public.stores(id) on delete set null, -- tapping opens this store
  group_key   text not null default 'food' check (group_key in ('food', 'shops', 'all')),
  sort_order  int not null default 0,
  is_active   boolean not null default true,
  starts_at   timestamptz,
  ends_at     timestamptz,
  created_at  timestamptz not null default now()
);
alter table public.home_banners enable row level security;
drop policy if exists home_banners_read on public.home_banners;
create policy home_banners_read on public.home_banners for select using (
  (is_active and (starts_at is null or starts_at <= now()) and (ends_at is null or ends_at > now()))
  or public.is_admin());
drop policy if exists home_banners_admin on public.home_banners;
create policy home_banners_admin on public.home_banners for all
  using (public.has_perm('offers')) with check (public.has_perm('offers'));
grant select on public.home_banners to anon;
grant select, insert, update, delete on public.home_banners to authenticated;

-- Banner and section photos: home-images/<banners|sections>/<random>.jpg
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('home-images', 'home-images', true, 3145728, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = true,
  file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "home images readable" on storage.objects;
create policy "home images readable" on storage.objects
  for select using (bucket_id = 'home-images');
drop policy if exists "home images staff insert" on storage.objects;
create policy "home images staff insert" on storage.objects
  for insert to authenticated with check (bucket_id = 'home-images' and (public.has_perm('offers') or public.has_perm('stores')));
drop policy if exists "home images staff update" on storage.objects;
create policy "home images staff update" on storage.objects
  for update to authenticated using (bucket_id = 'home-images' and (public.has_perm('offers') or public.has_perm('stores')))
  with check (bucket_id = 'home-images' and (public.has_perm('offers') or public.has_perm('stores')));
drop policy if exists "home images staff delete" on storage.objects;
create policy "home images staff delete" on storage.objects
  for delete to authenticated using (bucket_id = 'home-images' and (public.has_perm('offers') or public.has_perm('stores')));

-- When the store's current opening window ends (Palestine time). Null when it is not
-- inside its hours, or open all day (same opening and closing time).
create or replace function public.store_closes_at(p_store uuid, p_at timestamptz default now())
returns timestamptz language plpgsql stable security definer set search_path = public as $$
declare v_local timestamp := p_at at time zone 'Asia/Jerusalem'; h record;
begin
  -- yesterday's hours running past midnight
  select * into h from public.store_hours
   where store_id = p_store and weekday = extract(dow from v_local - interval '1 day')::int
     and opens_at > closes_at and v_local::time < closes_at;
  if found then return (v_local::date + h.closes_at) at time zone 'Asia/Jerusalem'; end if;
  -- today's hours
  select * into h from public.store_hours
   where store_id = p_store and weekday = extract(dow from v_local)::int;
  if not found or h.opens_at = h.closes_at then return null; end if;
  if h.opens_at < h.closes_at and v_local::time >= h.opens_at and v_local::time < h.closes_at then
    return (v_local::date + h.closes_at) at time zone 'Asia/Jerusalem';
  end if;
  if h.opens_at > h.closes_at and v_local::time >= h.opens_at then
    return (v_local::date + 1 + h.closes_at) at time zone 'Asia/Jerusalem';
  end if;
  return null;
end $$;

-- Same view as before plus closes_at at the end.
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
              then coalesce(s.closed_until, public.store_next_opening(s.id)) end as opens_at,
         case when s.is_open and s.hours_enabled and s.busy_until is null
              then public.store_closes_at(s.id) end as closes_at
  from public.stores s left join public.store_categories c on c.id = s.category_id
  where (s.is_approved or s.is_coming_soon) and not s.is_suspended and not s.is_archived;

-- Side menu: the platform's delivery hours («ساعات العمل») and the terms customers accept.
alter table public.platform_settings
  add column if not exists working_hours text not null default '08:00 - 02:00',
  add column if not exists terms_text    text not null default '';

create or replace view public.public_settings as
  select platform_name, platform_slogan, logo_url, support_whatsapp, support_message,
         card_payment_enabled, car_delivery_enabled, personal_parcel_enabled, store_courier_request_enabled,
         courier_accept_timeout_seconds, new_store_days,
         working_hours, terms_text
  from public.platform_settings where id;
