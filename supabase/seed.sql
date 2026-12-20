-- =====================================================================
-- وصّللي — demo data (fake people, fake stores, fake prices).
-- Safe to load on a local / test project. Do NOT load on production.
-- Demo logins (phone OTP in local Supabase uses the test OTP 123456):
--   admin     +970590000001
--   customer  +970590000002
--   stores    +970590000011 .. 15
--   captains  +970590000021 .. 23
-- =====================================================================

-- Areas (launch: Bartaa East & West)
insert into public.service_areas (id, name, code, center_lat, center_lng, sort_order) values
  ('a0000000-0000-0000-0000-00000000000e', 'برطعة الشرقية', 'BARTA_E', 32.4728, 35.0985, 1),
  ('a0000000-0000-0000-0000-00000000000f', 'برطعة الغربية', 'BARTA_W', 32.4765, 35.0855, 2)
on conflict do nothing;

-- Fees: inside East 10, inside West 15, between them 15 (motorcycle). Cars: inactive until enabled.
insert into public.delivery_fees (from_area_id, to_area_id, vehicle_type, fee, is_active) values
  ('a0000000-0000-0000-0000-00000000000e', 'a0000000-0000-0000-0000-00000000000e', 'motorcycle', 10, true),
  ('a0000000-0000-0000-0000-00000000000f', 'a0000000-0000-0000-0000-00000000000f', 'motorcycle', 15, true),
  ('a0000000-0000-0000-0000-00000000000e', 'a0000000-0000-0000-0000-00000000000f', 'motorcycle', 15, true),
  ('a0000000-0000-0000-0000-00000000000f', 'a0000000-0000-0000-0000-00000000000e', 'motorcycle', 15, true),
  ('a0000000-0000-0000-0000-00000000000e', 'a0000000-0000-0000-0000-00000000000e', 'car', 20, false),
  ('a0000000-0000-0000-0000-00000000000f', 'a0000000-0000-0000-0000-00000000000f', 'car', 25, false),
  ('a0000000-0000-0000-0000-00000000000e', 'a0000000-0000-0000-0000-00000000000f', 'car', 25, false),
  ('a0000000-0000-0000-0000-00000000000f', 'a0000000-0000-0000-0000-00000000000e', 'car', 25, false)
on conflict do nothing;

-- Store categories come from migration 20261219000300_browse_sections.sql

-- Demo users (the trigger creates their profiles)
insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000001', '970590000001', '{"full_name":"مدير وصّللي"}'),
  ('00000000-0000-0000-0000-000000000002', '970590000002', '{"full_name":"أحمد الزبون"}'),
  ('00000000-0000-0000-0000-000000000003', '970590000003', '{"full_name":"سارة الموظفة"}'),
  ('00000000-0000-0000-0000-000000000011', '970590000011', '{"full_name":"صاحب مطعم البركة"}'),
  ('00000000-0000-0000-0000-000000000012', '970590000012', '{"full_name":"صاحب عصائر الفواكه"}'),
  ('00000000-0000-0000-0000-000000000013', '970590000013', '{"full_name":"صاحب سوبر ماركت المدينة"}'),
  ('00000000-0000-0000-0000-000000000014', '970590000014', '{"full_name":"صاحب حلويات السلطان"}'),
  ('00000000-0000-0000-0000-000000000015', '970590000015', '{"full_name":"صاحب شاورما الغربية"}'),
  ('00000000-0000-0000-0000-000000000021', '970590000021', '{"full_name":"محمد الكابتن"}'),
  ('00000000-0000-0000-0000-000000000022', '970590000022', '{"full_name":"خالد الكابتن"}'),
  ('00000000-0000-0000-0000-000000000023', '970590000023', '{"full_name":"سامر الكابتن"}')
on conflict do nothing;

update public.profiles set role = 'admin'       where id = '00000000-0000-0000-0000-000000000001';
-- an employee who handles orders and complaints only
update public.profiles set role = 'staff', permissions = '{orders,complaints}'
 where id = '00000000-0000-0000-0000-000000000003';
update public.profiles set role = 'store_owner' where id in ('00000000-0000-0000-0000-000000000011','00000000-0000-0000-0000-000000000012',
  '00000000-0000-0000-0000-000000000013','00000000-0000-0000-0000-000000000014','00000000-0000-0000-0000-000000000015');
update public.profiles set role = 'courier'     where id in ('00000000-0000-0000-0000-000000000021',
  '00000000-0000-0000-0000-000000000022','00000000-0000-0000-0000-000000000023');

insert into public.addresses (id, customer_id, area_id, label, details, latitude, longitude, is_default) values
  ('ad000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002', 'a0000000-0000-0000-0000-00000000000e',
   'البيت', 'قرب المسجد الكبير، الطابق الثاني', 32.4741, 35.0999, true),
  ('ad000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000002', 'a0000000-0000-0000-0000-00000000000f',
   'بيت أهلي', 'الحارة الشمالية، بجانب الدكان', 32.4779, 35.0841, false)
on conflict do nothing;

-- Stores
insert into public.stores (id, owner_id, category_id, area_id, name, description, phone, address_text,
                           latitude, longitude, is_approved, is_open, is_featured, avg_prep_minutes,
                           scheduled_orders_enabled, rating_avg, rating_count, completed_orders, created_at) values
  ('50000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000011', (select id from public.store_categories where slug = 'restaurants'),
   'a0000000-0000-0000-0000-00000000000e', 'مطعم البركة', 'مشاوي وبرغر ووجبات عائلية', '+970590000011',
   'الشارع الرئيسي', 32.4722, 35.0975, true, true, true, 25, true, 4.8, 120, 340, now() - interval '200 days'),
  ('50000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000012', (select id from public.store_categories where slug = 'drinks_sweets'),
   'a0000000-0000-0000-0000-00000000000e', 'عصائر الفواكه', 'عصائر طازجة وكوكتيلات', '+970590000012',
   'دوار البلد', 32.4735, 35.0990, true, true, false, 10, false, 4.7, 85, 210, now() - interval '120 days'),
  ('50000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000013', (select id from public.store_categories where slug = 'grocery'),
   'a0000000-0000-0000-0000-00000000000e', 'سوبر ماركت المدينة', 'كل احتياجات البيت', '+970590000013',
   'شارع المدارس', 32.4715, 35.1002, true, true, false, 15, true, 4.9, 60, 150, now() - interval '90 days'),
  ('50000000-0000-0000-0000-000000000004', '00000000-0000-0000-0000-000000000014', (select id from public.store_categories where slug = 'arabic_sweets'),
   'a0000000-0000-0000-0000-00000000000e', 'حلويات السلطان', 'كنافة وحلويات عربية', '+970590000014',
   'السوق القديم', 32.4731, 35.0968, true, false, false, 15, false, 4.6, 40, 95, now() - interval '5 days'),
  ('50000000-0000-0000-0000-000000000005', '00000000-0000-0000-0000-000000000015', (select id from public.store_categories where slug = 'shawarma'),
   'a0000000-0000-0000-0000-00000000000f', 'شاورما الغربية', 'شاورما وفلافل', '+970590000015',
   'مدخل البلد', 32.4770, 35.0850, true, true, false, 20, false, 4.5, 30, 70, now() - interval '3 days')
on conflict do nothing;

-- Extra categories, and one «قريبًا» store
insert into public.store_category_links (store_id, category_id)
select '50000000-0000-0000-0000-000000000001'::uuid, id from public.store_categories where slug in ('grills', 'burgers')
union all
select '50000000-0000-0000-0000-000000000005'::uuid, id from public.store_categories where slug = 'hummus_falafel'
on conflict do nothing;
insert into public.stores (id, category_id, area_id, name, description, is_coming_soon, created_at) values
  ('50000000-0000-0000-0000-000000000006', (select id from public.store_categories where slug = 'pizza'),
   'a0000000-0000-0000-0000-00000000000f', 'بيتزا روما', 'بيتزا على الحطب', true, now())
on conflict do nothing;

-- East stores also deliver to West, and vice versa
insert into public.store_service_areas (store_id, area_id)
select s.id, a.id from public.stores s cross join public.service_areas a
on conflict do nothing;

-- Product sections and products (all approved)
with cats(store_id, name, sort_order) as (values
  ('50000000-0000-0000-0000-000000000001'::uuid, 'برغر', 1), ('50000000-0000-0000-0000-000000000001'::uuid, 'مشاوي', 2),
  ('50000000-0000-0000-0000-000000000001'::uuid, 'مقبلات', 3),
  ('50000000-0000-0000-0000-000000000002'::uuid, 'عصائر', 1), ('50000000-0000-0000-0000-000000000002'::uuid, 'كوكتيلات', 2),
  ('50000000-0000-0000-0000-000000000003'::uuid, 'ألبان وأجبان', 1), ('50000000-0000-0000-0000-000000000003'::uuid, 'خبز ومعجنات', 2),
  ('50000000-0000-0000-0000-000000000003'::uuid, 'مشروبات', 3),
  ('50000000-0000-0000-0000-000000000004'::uuid, 'كنافة', 1), ('50000000-0000-0000-0000-000000000004'::uuid, 'حلويات شرقية', 2),
  ('50000000-0000-0000-0000-000000000005'::uuid, 'شاورما', 1), ('50000000-0000-0000-0000-000000000005'::uuid, 'فلافل', 2))
insert into public.product_categories (store_id, name, sort_order) select * from cats;

with items(store_id, cat, name, description, price) as (values
  ('50000000-0000-0000-0000-000000000001'::uuid, 'برغر', 'وجبة برغر لحم', 'برغر لحم مع بطاطا ومشروب', 20.0),
  ('50000000-0000-0000-0000-000000000001'::uuid, 'برغر', 'برغر دجاج كرسبي', 'صدر دجاج مقرمش مع صوص خاص', 18.0),
  ('50000000-0000-0000-0000-000000000001'::uuid, 'برغر', 'دبل برغر', 'قطعتين لحم مع جبنة شيدر', 28.0),
  ('50000000-0000-0000-0000-000000000001'::uuid, 'مشاوي', 'نص كيلو مشاوي مشكل', 'كباب وشيش طاووق مع خبز وسلطات', 55.0),
  ('50000000-0000-0000-0000-000000000001'::uuid, 'مشاوي', 'سيخ شيش طاووق', 'سيخ واحد مع خبز', 12.0),
  ('50000000-0000-0000-0000-000000000001'::uuid, 'مقبلات', 'بطاطا مقلية', 'صحن وسط', 8.0),
  ('50000000-0000-0000-0000-000000000001'::uuid, 'مقبلات', 'حمص', 'صحن حمص بالطحينة', 10.0),
  ('50000000-0000-0000-0000-000000000002'::uuid, 'عصائر', 'عصير مانجا', 'طازج 500 مل', 10.0),
  ('50000000-0000-0000-0000-000000000002'::uuid, 'عصائر', 'عصير برتقال', 'طازج 500 مل', 9.0),
  ('50000000-0000-0000-0000-000000000002'::uuid, 'عصائر', 'ليمون ونعنع', 'بارد 500 مل', 8.0),
  ('50000000-0000-0000-0000-000000000002'::uuid, 'كوكتيلات', 'كوكتيل فواكه', 'فواكه موسمية مع قشطة', 15.0),
  ('50000000-0000-0000-0000-000000000002'::uuid, 'كوكتيلات', 'فخفخينا', 'فواكه مشكلة مع قشطة وعسل', 10.0),
  ('50000000-0000-0000-0000-000000000002'::uuid, 'كوكتيلات', 'أفوكادو بالعسل', 'مع مكسرات', 18.0),
  ('50000000-0000-0000-0000-000000000003'::uuid, 'ألبان وأجبان', 'حليب طازج 1 لتر', null, 7.0),
  ('50000000-0000-0000-0000-000000000003'::uuid, 'ألبان وأجبان', 'لبنة 500 غرام', null, 12.0),
  ('50000000-0000-0000-0000-000000000003'::uuid, 'ألبان وأجبان', 'جبنة بيضاء', 'نص كيلو', 20.0),
  ('50000000-0000-0000-0000-000000000003'::uuid, 'خبز ومعجنات', 'ربطة خبز', null, 5.0),
  ('50000000-0000-0000-0000-000000000003'::uuid, 'مشروبات', 'مياه معدنية 6 قناني', null, 10.0),
  ('50000000-0000-0000-0000-000000000003'::uuid, 'مشروبات', 'كولا 1.5 لتر', null, 7.0),
  ('50000000-0000-0000-0000-000000000004'::uuid, 'كنافة', 'كنافة نابلسية', 'ربع كيلو', 15.0),
  ('50000000-0000-0000-0000-000000000004'::uuid, 'حلويات شرقية', 'بقلاوة مشكلة', 'ربع كيلو', 20.0),
  ('50000000-0000-0000-0000-000000000005'::uuid, 'شاورما', 'ساندويش شاورما دجاج', null, 12.0),
  ('50000000-0000-0000-0000-000000000005'::uuid, 'شاورما', 'وجبة شاورما عربي', 'مع بطاطا وثومية', 25.0),
  ('50000000-0000-0000-0000-000000000005'::uuid, 'فلافل', 'ساندويش فلافل', null, 6.0))
insert into public.products (store_id, category_id, name, description, price, approval_status)
select i.store_id, c.id, i.name, i.description, i.price, 'approved'
from items i join public.product_categories c on c.store_id = i.store_id and c.name = i.cat;

-- One product waiting for admin approval (to show the review flow)
insert into public.products (store_id, category_id, name, description, price, approval_status)
select '50000000-0000-0000-0000-000000000001', id, 'برغر بالفطر', 'منتج جديد مقترح من المطعم', 24, 'pending'
from public.product_categories where store_id = '50000000-0000-0000-0000-000000000001' and name = 'برغر';

-- An approved 20% offer on mango juice for 30 days
insert into public.offers (store_id, product_id, title, description, discount_pct, ends_at, status)
select store_id, id, 'خصم 20% على عصير المانجا', 'لفترة محدودة', 20, now() + interval '30 days', 'approved'
from public.products where name = 'عصير مانجا';

-- Captains: approved, online, near the stores
insert into public.courier_profiles (user_id, vehicle_type, vehicle_owner, vehicle_plate, license_number,
                                     license_expiry, documents_status, is_approved, is_online,
                                     current_lat, current_lng, last_location_at, rating_avg, rating_count) values
  ('00000000-0000-0000-0000-000000000021', 'motorcycle', 'own',     '12-345-67', 'L-1001', current_date + 400, 'approved', true, true,  32.4725, 35.0980, now(), 4.9, 50),
  ('00000000-0000-0000-0000-000000000022', 'motorcycle', 'own',     '23-456-78', 'L-1002', current_date + 200, 'approved', true, true,  32.4760, 35.0860, now(), 4.7, 31),
  ('00000000-0000-0000-0000-000000000023', 'motorcycle', 'company', '34-567-89', 'L-1003', current_date + 30,  'approved', true, false, 32.4740, 35.0950, now(), 4.8, 12)
on conflict do nothing;

update public.platform_settings set support_whatsapp = '+970590000000';

-- Sizes and add-ons (juice store): its own size list, فخفخينا in 5 sizes, three add-ons at +2
insert into public.store_sizes (store_id, name, sort_order) values
  ('50000000-0000-0000-0000-000000000002', 'صغير', 1), ('50000000-0000-0000-0000-000000000002', 'وسط', 2),
  ('50000000-0000-0000-0000-000000000002', 'كبير', 3), ('50000000-0000-0000-0000-000000000002', 'كبير جدًا', 4),
  ('50000000-0000-0000-0000-000000000002', 'دبل', 5),
  ('50000000-0000-0000-0000-000000000001', 'ساندويش', 1), ('50000000-0000-0000-0000-000000000001', 'وجبة', 2)
on conflict do nothing;
insert into public.product_sizes (product_id, size_code, price, sort_order)
select p.id, z.code, z.price, z.ord from public.products p
cross join (values ('صغير', 10.0, 1), ('وسط', 13.0, 2), ('كبير', 16.0, 3), ('كبير جدًا', 20.0, 4), ('دبل', 25.0, 5)) z(code, price, ord)
where p.name = 'فخفخينا'
on conflict do nothing;
insert into public.store_addons (id, store_id, name, price, sort_order) values
  ('ad0d0000-0000-0000-0000-000000000001', '50000000-0000-0000-0000-000000000002', 'قشطة', 2, 1),
  ('ad0d0000-0000-0000-0000-000000000002', '50000000-0000-0000-0000-000000000002', 'كاشو', 2, 2),
  ('ad0d0000-0000-0000-0000-000000000003', '50000000-0000-0000-0000-000000000002', 'عسل', 2, 3)
on conflict do nothing;
insert into public.product_addons (product_id, addon_id)
select p.id, a.id from public.products p cross join public.store_addons a
where p.name in ('فخفخينا', 'كوكتيل فواكه') and a.store_id = '50000000-0000-0000-0000-000000000002'
on conflict do nothing;
