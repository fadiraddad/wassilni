-- Customer-facing names in Hebrew and English (item 5).
--  * Browse sections: name_he / name_en, typed by the admin. Empty → Arabic.
--    The built-in sections get a starting translation (only where empty).
--  * Banners: an optional picture per language (the ad text is drawn in the
--    picture) and an optional title per language. Empty → the Arabic one.
-- Store and product names stay as the store wrote them.

alter table public.store_categories add column if not exists name_he text;
alter table public.store_categories add column if not exists name_en text;

alter table public.home_banners add column if not exists title_he text;
alter table public.home_banners add column if not exists title_en text;
alter table public.home_banners add column if not exists image_url_he text
  check (image_url_he is null or image_url_he ~ '^https?://');
alter table public.home_banners add column if not exists image_url_en text
  check (image_url_en is null or image_url_en ~ '^https?://');

update public.store_categories c
   set name_he = coalesce(c.name_he, v.he), name_en = coalesce(c.name_en, v.en)
  from (values
  ('burgers', 'המבורגרים וכריכים', 'Burgers & sandwiches'),
  ('shawarma', 'שווארמה', 'Shawarma'),
  ('pizza', 'פיצה ואוכל איטלקי', 'Pizza & Italian'),
  ('meals', 'ארוחות וכריכים', 'Meals & sandwiches'),
  ('broasted', 'עוף מטוגן', 'Fried chicken'),
  ('grills', 'גריל', 'Grills'),
  ('asian', 'אוכל פקיסטני / אסייתי', 'Pakistani / Asian'),
  ('home_food', 'אוכל ביתי', 'Home cooking'),
  ('hummus_falafel', 'חומוס פלאפל', 'Hummus & falafel'),
  ('pastries', 'מאפים', 'Pastries'),
  ('restaurants', 'מסעדות', 'Restaurants'),
  ('smoked_meat', 'בשרים מעושנים', 'Smoked meat'),
  ('arabic_sweets', 'מתוקים מזרחיים', 'Arabic sweets'),
  ('cakes', 'עוגות ומאפים', 'Cakes & bakes'),
  ('drinks_sweets', 'קינוחים / משקאות', 'Sweets & drinks'),
  ('ice_cream', 'גלידה', 'Ice cream'),
  ('seafood', 'פירות ים', 'Seafood'),
  ('healthy', 'אוכל בריא', 'Healthy food'),
  ('books', 'ספרים וציוד משרדי', 'Books & stationery'),
  ('sport', 'ספורט', 'Sport'),
  ('fashion', 'אופנה', 'Fashion'),
  ('electronics', 'אלקטרוניקה', 'Electronics'),
  ('gifts', 'מתנות ושוקולד', 'Gifts & chocolate'),
  ('pets', 'מוצרים לחיות מחמד', 'Pet supplies'),
  ('beauty', 'טיפוח ויופי', 'Beauty & personal care'),
  ('work_tools', 'כלי עבודה', 'Work tools'),
  ('roastery', 'קלייה ואגוזים', 'Roastery & nuts'),
  ('vegetables', 'ירקות ופירות', 'Fruit & vegetables'),
  ('butcher', 'דגים ובשר', 'Fish & meat'),
  ('grocery', 'מרקט', 'Market'),
  ('pharmacy', 'בתי מרקחת', 'Pharmacies'),
  ('bakery', 'מאפיות', 'Bakeries'),
  ('home_kitchen', 'בית ומטבח', 'Home & kitchen')
  ) as v(slug, he, en)
 where c.slug = v.slug;
