-- «في نسخة جديدة، حدّث التطبيق» in the customer app, controlled from «إعدادات المنصة».
-- A phone whose build number is lower than customer_min_build_* sees the message with a button
-- to the platform's link. 0 = off. Android and iPhone are separate: the stores release at different times.
alter table public.platform_settings
  add column if not exists customer_min_build_android int not null default 0 check (customer_min_build_android >= 0),
  add column if not exists customer_min_build_ios     int not null default 0 check (customer_min_build_ios >= 0),
  add column if not exists customer_update_url_android text not null default '',
  add column if not exists customer_update_url_ios     text not null default '',
  add column if not exists customer_update_required    boolean not null default false;  -- true: no «لاحقًا»

-- never ask for an update without a place to get it
alter table public.platform_settings
  add constraint customer_update_android_link
    check (customer_min_build_android = 0 or customer_update_url_android ~ '^https://[^[:space:]/]+'),
  add constraint customer_update_ios_link
    check (customer_min_build_ios = 0 or customer_update_url_ios ~ '^https://[^[:space:]/]+');

create or replace view public.public_settings as
  select platform_name, platform_slogan, logo_url, support_whatsapp, support_message,
         card_payment_enabled, car_delivery_enabled, personal_parcel_enabled, store_courier_request_enabled,
         courier_accept_timeout_seconds, new_store_days,
         working_hours, terms_text,
         saved_cards_enabled,
         coupons_enabled, free_delivery_enabled,
         customer_min_build_android, customer_min_build_ios,
         customer_update_url_android, customer_update_url_ios, customer_update_required
  from public.platform_settings where id;
