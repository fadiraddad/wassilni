-- Browse sections in the customer app (requested by the owner):
-- two groups, «مطاعم» (food) and «متاجر» (shops), each with an ordered list
-- of categories the admin manages. A store has one main category and can be
-- listed in extra ones. Special rows: sponsored (is_featured), new
-- (created in the last new_store_days days), near you, and coming soon.

alter table public.store_categories
  add column if not exists group_key text not null default 'food' check (group_key in ('food', 'shops'));

-- extra categories a store also shows up in (besides stores.category_id)
create table if not exists public.store_category_links (
  store_id    uuid not null references public.stores(id) on delete cascade,
  category_id uuid not null references public.store_categories(id) on delete cascade,
  primary key (store_id, category_id)
);
alter table public.store_category_links enable row level security;
create policy store_category_links_read on public.store_category_links for select using (true);
create policy store_category_links_admin on public.store_category_links for all
  using (public.has_perm('stores')) with check (public.has_perm('stores'));
grant select on public.store_category_links to anon;
grant select, insert, update, delete on public.store_category_links to authenticated;

-- «قريبًا في وصّللي»: shown to customers, cannot take orders yet
alter table public.stores add column if not exists is_coming_soon boolean not null default false;

create or replace function public.tg_coming_soon_closed()
returns trigger language plpgsql as $$
begin
  if new.is_coming_soon then
    new.is_open := false;
    new.scheduled_orders_enabled := false;
  end if;
  return new;
end $$;
drop trigger if exists stores_coming_soon_closed on public.stores;
create trigger stores_coming_soon_closed before insert or update on public.stores
  for each row execute function public.tg_coming_soon_closed();
revoke execute on function public.tg_coming_soon_closed() from authenticated;

alter table public.platform_settings
  add column if not exists new_store_days int not null default 30 check (new_store_days between 1 and 365);

-- The owner's list, in his order. Existing slugs keep their id and stores.
insert into public.store_categories (slug, name, icon, group_key, sort_order) values
  ('burgers',        'برجر وساندويشات',        'lunch_dining',    'food', 10),
  ('shawarma',       'شاورما',                  'kebab_dining',    'food', 20),
  ('pizza',          'بيتزا وأكل إيطالي',       'local_pizza',     'food', 30),
  ('meals',          'وجبات وساندويشات',        'fastfood',        'food', 40),
  ('broasted',       'بروستيد',                 'set_meal',        'food', 50),
  ('grills',         'مشاوي',                   'outdoor_grill',   'food', 60),
  ('asian',          'أكل باكستاني / آسيوي',    'ramen_dining',    'food', 70),
  ('home_food',      'أكل بيتي',                'soup_kitchen',    'food', 80),
  ('hummus_falafel', 'حمص فلافل',               'egg_alt',         'food', 90),
  ('pastries',       'معجنات',                  'bakery_dining',   'food', 100),
  ('restaurants',    'مطاعم',                   'restaurant',      'food', 110),
  ('smoked_meat',    'لحوم مدخنة',              'whatshot',        'food', 120),
  ('arabic_sweets',  'حلويات شرقية',            'cookie',          'food', 130),
  ('cakes',          'كيك ومخبوزات',            'cake',            'food', 140),
  ('drinks_sweets',  'حلويات / مشروبات',        'local_cafe',      'food', 150),
  ('ice_cream',      'بوظة',                    'icecream',        'food', 160),
  ('seafood',        'أكل بحري',                'phishing',        'food', 170),
  ('healthy',        'أكل صحي',                 'eco',             'food', 180),
  ('books',          'كتب وقرطاسيات',           'menu_book',       'shops', 210),
  ('sport',          'سبورت',                   'sports_soccer',   'shops', 220),
  ('fashion',        'أزياء وموضة',             'checkroom',       'shops', 230),
  ('electronics',    'إلكترونيات',              'devices',         'shops', 240),
  ('gifts',          'هدايا وشوكولاتة',         'card_giftcard',   'shops', 250),
  ('pets',           'مستلزمات للحيوانات',      'pets',            'shops', 260),
  ('beauty',         'عناية شخصية وتجميل',      'spa',             'shops', 270),
  ('work_tools',     'معدات عمل',               'construction',    'shops', 280),
  ('roastery',       'محامص ومكسرات',           'grain',           'shops', 290),
  ('vegetables',     'خضروات وفواكه',           'nutrition',       'shops', 300),
  ('butcher',        'أسماك ولحوم',             'set_meal',        'shops', 310),
  ('grocery',        'ماركت',                   'local_grocery_store', 'shops', 320),
  ('pharmacy',       'صيدليات',                 'local_pharmacy',  'shops', 330),
  ('bakery',         'مخابز',                   'breakfast_dining','shops', 340),
  ('home_kitchen',   'المنزل والمطبخ',          'kitchen',         'shops', 350)
on conflict (slug) do update
  set name = excluded.name, icon = excluded.icon, group_key = excluded.group_key, sort_order = excluded.sort_order;

-- Customers see the store's categories, coming-soon stores (not yet
-- approved, never orderable), and nothing private. New columns go last.
create or replace view public.public_stores as
  select s.id, s.category_id, c.slug as category_slug, c.name as category_name, s.area_id,
         s.name, s.description, s.logo_url, s.cover_url, s.address_text, s.latitude, s.longitude,
         s.is_open, s.is_featured, s.pickup_enabled, s.scheduled_orders_enabled, s.avg_prep_minutes,
         s.rating_avg, s.rating_count, s.completed_orders, s.created_at,
         array(select area_id from public.store_service_areas a where a.store_id = s.id) as served_area_ids,
         array(select x from (select s.category_id as x union
                              select l.category_id from public.store_category_links l where l.store_id = s.id) y
               where x is not null) as category_ids,
         s.is_coming_soon
  from public.stores s left join public.store_categories c on c.id = s.category_id
  where (s.is_approved or s.is_coming_soon) and not s.is_suspended and not s.is_archived;

create or replace view public.public_settings as
  select platform_name, platform_slogan, logo_url, support_whatsapp, support_message,
         card_payment_enabled, car_delivery_enabled, personal_parcel_enabled, store_courier_request_enabled,
         courier_accept_timeout_seconds, new_store_days
  from public.platform_settings where id;

-- Admin: set a store's extra categories in one call.
create or replace function public.admin_set_store_categories(p_store_id uuid, p_category_ids uuid[])
returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.require_perm('stores');
  delete from public.store_category_links where store_id = p_store_id;
  insert into public.store_category_links(store_id, category_id)
  select p_store_id, x from unnest(coalesce(p_category_ids, '{}')) x
   where x is distinct from (select category_id from public.stores where id = p_store_id)
  on conflict do nothing;
end $$;

-- Admin: delete a category only when no store uses it (otherwise hide it).
create or replace function public.admin_delete_category(p_category_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.require_perm('stores');
  if exists (select 1 from public.stores where category_id = p_category_id and not is_archived) then
    raise exception 'في متاجر قسمها الأساسي هذا القسم. انقلها لقسم ثاني أو أخفِ القسم بدل حذفه';
  end if;
  delete from public.store_categories where id = p_category_id;
end $$;

revoke execute on function public.admin_set_store_categories(uuid, uuid[]), public.admin_delete_category(uuid) from public, anon;
grant execute on function public.admin_set_store_categories(uuid, uuid[]), public.admin_delete_category(uuid) to authenticated;
