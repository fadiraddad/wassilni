-- Launch areas and delivery fees (owner's decisions, see docs/DECISIONS.md).
-- They were only in seed.sql, so the real database had no areas and the admin
-- «إضافة متجر» form could not open. Same ids as the seed, so both can run.

-- Areas (launch: Bartaa East & West)
insert into public.service_areas (id, name, code, center_lat, center_lng, sort_order) values
  ('a0000000-0000-0000-0000-00000000000e', 'برطعة الشرقية', 'BARTA_E', 32.4728, 35.0985, 1),
  ('a0000000-0000-0000-0000-00000000000f', 'برطعة الغربية', 'BARTA_W', 32.4765, 35.0855, 2)
on conflict do nothing;

-- Fees: inside East 10, inside West 15, between them 15 (motorcycle). Cars: inactive until enabled.
-- Looked up by area code, in case the admin already created the areas by hand.
insert into public.delivery_fees (from_area_id, to_area_id, vehicle_type, fee, is_active)
select f.id, t.id, v.vehicle, v.fee, v.active
  from (values ('BARTA_E','BARTA_E','motorcycle',10,true), ('BARTA_W','BARTA_W','motorcycle',15,true),
               ('BARTA_E','BARTA_W','motorcycle',15,true), ('BARTA_W','BARTA_E','motorcycle',15,true),
               ('BARTA_E','BARTA_E','car',20,false),       ('BARTA_W','BARTA_W','car',25,false),
               ('BARTA_E','BARTA_W','car',25,false),       ('BARTA_W','BARTA_E','car',25,false))
       as v(from_code, to_code, vehicle, fee, active)
  join public.service_areas f on f.code = v.from_code
  join public.service_areas t on t.code = v.to_code
on conflict do nothing;
