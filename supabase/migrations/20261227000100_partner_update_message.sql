-- «في نسخة جديدة، حدّث التطبيق» in the store and captain apps, like the customer app's
-- (20261225000100). Android only: these two apps are not on the App Store.
alter table public.platform_settings
  add column if not exists store_min_build_android     int not null default 0 check (store_min_build_android >= 0),
  add column if not exists store_update_url_android    text not null default '',
  add column if not exists store_update_required       boolean not null default false,
  add column if not exists courier_min_build_android   int not null default 0 check (courier_min_build_android >= 0),
  add column if not exists courier_update_url_android  text not null default '',
  add column if not exists courier_update_required     boolean not null default false;

-- never ask for an update without a place to get it
alter table public.platform_settings
  add constraint store_update_android_link
    check (store_min_build_android = 0 or store_update_url_android ~ '^https://[^[:space:]/]+'),
  add constraint courier_update_android_link
    check (courier_min_build_android = 0 or courier_update_url_android ~ '^https://[^[:space:]/]+');

create or replace view public.public_settings as
  select platform_name, platform_slogan, logo_url, support_whatsapp, support_message,
         card_payment_enabled, car_delivery_enabled, personal_parcel_enabled, store_courier_request_enabled,
         courier_accept_timeout_seconds, new_store_days,
         working_hours, terms_text,
         saved_cards_enabled,
         coupons_enabled, free_delivery_enabled,
         customer_min_build_android, customer_min_build_ios,
         customer_update_url_android, customer_update_url_ios, customer_update_required,
         store_min_build_android, store_update_url_android, store_update_required,
         courier_min_build_android, courier_update_url_android, courier_update_required
  from public.platform_settings where id;
