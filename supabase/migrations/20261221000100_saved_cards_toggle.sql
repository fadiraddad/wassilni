-- «بطاقاتي» in the customer app: the admin turns it on or off.
-- Off by default until a card payment gateway is connected.
alter table public.platform_settings
  add column if not exists saved_cards_enabled boolean not null default false;

create or replace view public.public_settings as
  select platform_name, platform_slogan, logo_url, support_whatsapp, support_message,
         card_payment_enabled, car_delivery_enabled, personal_parcel_enabled, store_courier_request_enabled,
         courier_accept_timeout_seconds, new_store_days,
         working_hours, terms_text,
         saved_cards_enabled
  from public.platform_settings where id;
