-- =====================================================================
-- وصّللي (Wassilni) — Database schema
-- Supabase / PostgreSQL 15+
-- All money values are in ILS (شيكل). All times are timestamptz (UTC).
-- =====================================================================

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------
-- Platform settings (single row). Everything the admin can tune lives here,
-- so changing a price / percentage / timeout never needs an app update.
-- ---------------------------------------------------------------------
create table public.platform_settings (
  id                              boolean primary key default true check (id),
  platform_name                   text    not null default 'وصّللي',
  platform_slogan                 text    not null default 'اطلبها... وبتوصلك لعندك!',
  logo_url                        text,
  support_whatsapp                text    not null default '+970590000000',
  support_message                 text    not null default 'فريق وصّللي جاهز لمساعدتك',
  -- money
  store_commission_pct            numeric(5,2) not null default 10 check (store_commission_pct between 0 and 100),
  -- captain on his own vehicle keeps the fee and owes the platform this share
  courier_platform_pct_own        numeric(5,2) not null default 12 check (courier_platform_pct_own between 0 and 100),
  -- captain on a company vehicle: either a share of each fee, or a fixed daily wage (not decided yet → both supported)
  company_courier_pay_mode        text not null default 'percent' check (company_courier_pay_mode in ('percent','daily_wage')),
  courier_platform_pct_company    numeric(5,2) not null default 50 check (courier_platform_pct_company between 0 and 100),
  company_courier_daily_wage      numeric(10,2) not null default 100 check (company_courier_daily_wage >= 0),
  -- settlement cycles
  store_settlement_cycle          text not null default 'monthly' check (store_settlement_cycle in ('weekly','monthly')),
  courier_settlement_cycle        text not null default 'monthly' check (courier_settlement_cycle in ('weekly','monthly')),
  -- services
  card_payment_enabled            boolean not null default false,  -- Visa/POS on delivery (later)
  car_delivery_enabled            boolean not null default false,  -- cars activated later by admin
  personal_parcel_enabled         boolean not null default true,   -- «اطلب كابتن» for customers
  store_courier_request_enabled   boolean not null default true,   -- «اطلب كابتن» for stores
  -- timings
  store_response_alert_seconds    int not null default 20,  -- alert admin if store doesn't react
  courier_accept_timeout_seconds  int not null default 20,  -- captain must accept within 20s
  dispatch_lead_minutes           int not null default 10,  -- send captain this many minutes before ready
  store_delay_alert_minutes       int not null default 10,  -- alert admin when ready is this late
  courier_near_meters             int not null default 500, -- "captain is near you" notification
  -- modified orders when the customer can't be reached (default, editable)
  modified_order_timeout_minutes  int not null default 30,
  modified_order_timeout_action   text not null default 'cancel'
                                  check (modified_order_timeout_action in ('cancel','keep_original')),
  -- offers
  free_offers_per_30_days         int not null default 1,
  updated_at                      timestamptz not null default now(),
  updated_by                      uuid
);
insert into public.platform_settings default values;

-- ---------------------------------------------------------------------
-- Users
-- ---------------------------------------------------------------------
create table public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  full_name   text not null default '',
  phone       text unique,
  role        text not null default 'customer'
              check (role in ('admin','staff','customer','store_owner','courier')),
  -- staff only: which admin sections the employee may use
  -- (orders, stores, couriers, offers, complaints, finance, settings)
  permissions text[] not null default '{}',
  is_active   boolean not null default true,
  avatar_url  text,
  created_at  timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- Areas & delivery fees
-- ---------------------------------------------------------------------
create table public.service_areas (
  id          uuid primary key default gen_random_uuid(),
  name        text not null unique,
  code        text not null unique,
  center_lat  double precision,
  center_lng  double precision,
  is_active   boolean not null default true,
  sort_order  int not null default 0,
  created_at  timestamptz not null default now()
);

-- Fee between two areas (from = pickup area, to = drop-off area), per vehicle.
create table public.delivery_fees (
  id            uuid primary key default gen_random_uuid(),
  from_area_id  uuid not null references public.service_areas(id) on delete cascade,
  to_area_id    uuid not null references public.service_areas(id) on delete cascade,
  vehicle_type  text not null default 'motorcycle' check (vehicle_type in ('motorcycle','car')),
  fee           numeric(10,2) not null check (fee >= 0),
  is_active     boolean not null default true,
  updated_at    timestamptz not null default now(),
  unique (from_area_id, to_area_id, vehicle_type)
);

create table public.addresses (
  id           uuid primary key default gen_random_uuid(),
  customer_id  uuid not null references public.profiles(id) on delete cascade,
  area_id      uuid not null references public.service_areas(id),
  label        text not null default 'البيت',
  details      text not null default '',        -- building, floor, landmark
  latitude     double precision,
  longitude    double precision,
  is_default   boolean not null default false,
  created_at   timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- Stores & products
-- ---------------------------------------------------------------------
create table public.store_categories (
  id          uuid primary key default gen_random_uuid(),
  slug        text not null unique,             -- restaurants | drinks_sweets | grocery
  name        text not null,
  icon        text,
  sort_order  int not null default 0,
  is_active   boolean not null default true
);

create table public.stores (
  id                        uuid primary key default gen_random_uuid(),
  owner_id                  uuid references public.profiles(id),
  category_id               uuid references public.store_categories(id),
  area_id                   uuid not null references public.service_areas(id),
  name                      text not null,
  description               text,
  logo_url                  text,
  cover_url                 text,
  phone                     text,
  address_text              text,
  latitude                  double precision,
  longitude                 double precision,
  is_approved               boolean not null default false,
  is_open                   boolean not null default false,   -- store toggles open/closed
  is_suspended              boolean not null default false,   -- admin can suspend
  is_featured               boolean not null default false,   -- paid / admin featured
  pickup_enabled            boolean not null default true,    -- customer can pick up
  scheduled_orders_enabled  boolean not null default false,
  avg_prep_minutes          int not null default 20,
  commission_pct            numeric(5,2) check (commission_pct between 0 and 100), -- null = platform default
  rating_avg                numeric(3,2) not null default 0,
  rating_count              int not null default 0,
  completed_orders          int not null default 0,
  is_archived               boolean not null default false,   -- "deleted" store that still has order history
  created_at                timestamptz not null default now()
);

create table public.store_service_areas (
  store_id  uuid references public.stores(id) on delete cascade,
  area_id   uuid references public.service_areas(id) on delete cascade,
  primary key (store_id, area_id)
);

create table public.store_hours (
  store_id  uuid references public.stores(id) on delete cascade,
  weekday   int not null check (weekday between 0 and 6),  -- 0 = Sunday
  opens_at  time not null,
  closes_at time not null,
  primary key (store_id, weekday)
);

create table public.product_categories (
  id          uuid primary key default gen_random_uuid(),
  store_id    uuid not null references public.stores(id) on delete cascade,
  name        text not null,
  sort_order  int not null default 0
);

create table public.products (
  id                uuid primary key default gen_random_uuid(),
  store_id          uuid not null references public.stores(id) on delete cascade,
  category_id       uuid references public.product_categories(id) on delete set null,
  name              text not null,
  description       text,
  price             numeric(10,2) not null check (price >= 0),
  image_url         text,
  is_available      boolean not null default true,     -- store can pause temporarily
  approval_status   text not null default 'pending'
                    check (approval_status in ('pending','approved','rejected')),
  rejection_reason  text,
  sort_order        int not null default 0,
  created_by        uuid references public.profiles(id),
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now()
);

-- Offers / discounts (one free per 30 days, extra are paid; all need admin approval)
create table public.offers (
  id              uuid primary key default gen_random_uuid(),
  store_id        uuid not null references public.stores(id) on delete cascade,
  product_id      uuid references public.products(id) on delete cascade, -- null = whole store
  title           text not null,
  description     text,
  image_url       text,
  discount_pct    numeric(5,2) not null check (discount_pct > 0 and discount_pct < 100),
  starts_at       timestamptz not null default now(),
  ends_at         timestamptz not null,
  placement       text not null default 'home' check (placement in ('home','category','store')),
  is_paid         boolean not null default false,
  price           numeric(10,2) not null default 0,
  status          text not null default 'pending'
                  check (status in ('pending','approved','rejected','cancelled')),
  reviewed_by     uuid references public.profiles(id),
  reviewed_at     timestamptz,
  created_at      timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- Captains (couriers)
-- ---------------------------------------------------------------------
create table public.courier_profiles (
  user_id            uuid primary key references public.profiles(id) on delete cascade,
  vehicle_type       text not null default 'motorcycle' check (vehicle_type in ('motorcycle','car')),
  vehicle_owner      text not null default 'own' check (vehicle_owner in ('own','company')),
  vehicle_plate      text,
  platform_pct       numeric(5,2) check (platform_pct between 0 and 100), -- null = platform default
  daily_wage         numeric(10,2) check (daily_wage >= 0),               -- null = platform default (company vehicle)
  national_id        text,
  license_number     text,
  license_expiry     date,
  documents_status   text not null default 'pending'
                     check (documents_status in ('pending','approved','rejected')),
  is_approved        boolean not null default false,
  is_suspended       boolean not null default false,
  suspension_reason  text,
  is_online          boolean not null default false,
  current_lat        double precision,
  current_lng        double precision,
  last_location_at   timestamptz,
  rating_avg         numeric(3,2) not null default 0,
  rating_count       int not null default 0,
  created_at         timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- Orders. One table, three kinds:
--   store_order            customer buys from a store in the app
--   store_courier_request  store asks for a captain for an outside order
--   personal_parcel        customer sends a parcel («اطلب كابتن»)
--
-- Status flow
--   store_order:   pending_store → preparing → ready → picked_up → delivered
--   others:        (pending_review →) awaiting_courier → picked_up → delivered
--   any:           → cancelled | rejected ; on_hold while a change waits for the customer
-- ---------------------------------------------------------------------
create sequence public.order_number_seq start 1001;

create table public.orders (
  id                      uuid primary key default gen_random_uuid(),
  order_number            bigint not null unique default nextval('public.order_number_seq'),
  kind                    text not null default 'store_order'
                          check (kind in ('store_order','store_courier_request','personal_parcel')),
  status                  text not null default 'pending_store'
                          check (status in ('pending_review','pending_store','preparing','ready',
                                            'awaiting_courier','picked_up','delivered',
                                            'cancelled','rejected','on_hold')),
  fulfillment             text not null default 'delivery' check (fulfillment in ('delivery','pickup')),
  customer_id             uuid references public.profiles(id),
  store_id                uuid references public.stores(id),
  courier_id              uuid references public.profiles(id),
  vehicle_type            text not null default 'motorcycle' check (vehicle_type in ('motorcycle','car')),

  -- people (snapshot at order time)
  customer_name           text,
  customer_phone          text,
  recipient_name          text,
  recipient_phone         text,

  -- pickup
  pickup_area_id          uuid references public.service_areas(id),
  pickup_text             text,
  pickup_lat              double precision,
  pickup_lng              double precision,
  -- drop-off
  dropoff_area_id         uuid references public.service_areas(id),
  dropoff_text            text,
  dropoff_lat             double precision,
  dropoff_lng             double precision,

  -- parcel
  parcel_description      text,
  parcel_size             text check (parcel_size in ('small','medium','large','oversized')),
  parcel_fragile          boolean,

  -- money (all frozen at creation; never recomputed when settings change)
  subtotal                numeric(10,2) not null default 0,   -- products before discount
  discount_total          numeric(10,2) not null default 0,
  delivery_fee            numeric(10,2) not null default 0,
  total                   numeric(10,2) not null default 0,   -- what the customer pays
  fee_payer               text not null default 'customer'
                          check (fee_payer in ('customer','store','recipient')),
  fee_override_reason     text,
  fee_override_by         uuid references public.profiles(id),
  fee_override_at         timestamptz,
  payment_method          text not null default 'cash' check (payment_method in ('cash','card')),
  payment_status          text not null default 'pending' check (payment_status in ('pending','collected','refunded')),
  store_commission_pct    numeric(5,2) not null default 0,
  store_commission_amount numeric(10,2) not null default 0,
  courier_platform_pct    numeric(5,2),
  courier_earning         numeric(10,2),
  platform_delivery_share numeric(10,2),

  -- timing
  customer_notes          text,
  scheduled_for           timestamptz,
  prep_minutes            int,
  accepted_at             timestamptz,
  expected_ready_at       timestamptz,
  ready_at                timestamptz,
  courier_assigned_at     timestamptz,
  picked_up_at            timestamptz,
  courier_near_notified   boolean not null default false,
  delivered_at            timestamptz,
  cancelled_at            timestamptz,
  cancel_reason           text,
  cancelled_by            uuid references public.profiles(id),
  cancelled_by_role       text,
  reject_reason           text,
  status_before_hold      text,
  store_alerted           boolean not null default false,
  delay_alerted           boolean not null default false,
  created_at              timestamptz not null default now(),
  updated_at              timestamptz not null default now(),

  check (kind <> 'store_order' or store_id is not null),
  check (kind <> 'store_courier_request' or store_id is not null),
  check (kind <> 'personal_parcel' or customer_id is not null)
);
create index orders_status_idx   on public.orders(status);
create index orders_store_idx    on public.orders(store_id, created_at desc);
create index orders_customer_idx on public.orders(customer_id, created_at desc);
create index orders_courier_idx  on public.orders(courier_id, created_at desc);

create table public.order_items (
  id            uuid primary key default gen_random_uuid(),
  order_id      uuid not null references public.orders(id) on delete cascade,
  product_id    uuid references public.products(id) on delete set null,
  product_name  text not null,
  unit_price    numeric(10,2) not null,          -- price before discount
  discount_pct  numeric(5,2) not null default 0,
  quantity      int not null check (quantity > 0),
  line_total    numeric(10,2) not null,          -- after discount
  notes         text
);
create index order_items_order_idx on public.order_items(order_id);

create table public.order_status_history (
  id          uuid primary key default gen_random_uuid(),
  order_id    uuid not null references public.orders(id) on delete cascade,
  status      text not null,
  changed_by  uuid references public.profiles(id),
  notes       text,
  created_at  timestamptz not null default now()
);
create index order_status_history_order_idx on public.order_status_history(order_id, created_at);

-- Offers sent to captains (auto-dispatch). One row per attempt.
create table public.dispatch_offers (
  id           uuid primary key default gen_random_uuid(),
  order_id     uuid not null references public.orders(id) on delete cascade,
  courier_id   uuid not null references public.profiles(id) on delete cascade,
  distance_m   int,
  status       text not null default 'offered'
               check (status in ('offered','accepted','declined','expired','withdrawn')),
  offered_at   timestamptz not null default now(),
  expires_at   timestamptz not null,
  responded_at timestamptz
);
create index dispatch_offers_order_idx   on public.dispatch_offers(order_id);
create index dispatch_offers_courier_idx on public.dispatch_offers(courier_id, status);
create unique index dispatch_one_open_offer_per_order
  on public.dispatch_offers(order_id) where status = 'offered';

-- Admin proposes a change (different store / items / quantities); customer must approve.
create table public.order_change_requests (
  id               uuid primary key default gen_random_uuid(),
  order_id         uuid not null references public.orders(id) on delete cascade,
  proposed_by      uuid references public.profiles(id),
  description      text not null,                 -- what changes, in words
  new_items        jsonb,                         -- [{product_id, quantity}] optional
  new_total        numeric(10,2),
  status           text not null default 'pending'
                   check (status in ('pending','approved','rejected','expired')),
  expires_at       timestamptz not null,
  responded_at     timestamptz,
  response_channel text,                          -- app | phone (admin records phone approval)
  created_at       timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- Admin alerts (stay open until someone records an action)
-- ---------------------------------------------------------------------
create table public.admin_alerts (
  id               uuid primary key default gen_random_uuid(),
  type             text not null check (type in (
                     'store_no_response','store_rejected','no_courier','store_delay',
                     'oversized_parcel','courier_issue','customer_cancelled','complaint',
                     'license_expired','change_request_expired','new_product','new_offer')),
  order_id         uuid references public.orders(id) on delete cascade,
  store_id         uuid references public.stores(id) on delete set null,
  courier_id       uuid references public.profiles(id) on delete set null,
  message          text not null,
  status           text not null default 'open' check (status in ('open','resolved')),
  resolution_note  text,
  resolved_by      uuid references public.profiles(id),
  resolved_at      timestamptz,
  created_at       timestamptz not null default now()
);
create index admin_alerts_open_idx on public.admin_alerts(status, created_at desc);

-- ---------------------------------------------------------------------
-- Complaints & support (default flow, editable later)
-- ---------------------------------------------------------------------
create sequence public.complaint_number_seq start 501;
create table public.complaints (
  id               uuid primary key default gen_random_uuid(),
  complaint_number bigint not null unique default nextval('public.complaint_number_seq'),
  submitted_by     uuid not null references public.profiles(id),
  submitter_role   text not null,
  order_id         uuid references public.orders(id) on delete set null,
  category         text not null default 'other' check (category in (
                     'late_order','missing_items','bad_behavior','wrong_address',
                     'courier_late','order_problem','payment','app_problem','other')),
  subject          text not null,
  status           text not null default 'new'
                   check (status in ('new','in_review','awaiting_reply','resolved','closed')),
  assigned_to      uuid references public.profiles(id),
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);
create table public.complaint_messages (
  id            uuid primary key default gen_random_uuid(),
  complaint_id  uuid not null references public.complaints(id) on delete cascade,
  author_id     uuid references public.profiles(id),
  body          text not null,
  is_internal   boolean not null default false,  -- admin-only note
  created_at    timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- Ratings (optional, after delivery)
-- ---------------------------------------------------------------------
create table public.ratings (
  id            uuid primary key default gen_random_uuid(),
  order_id      uuid not null unique references public.orders(id) on delete cascade,
  customer_id   uuid not null references public.profiles(id),
  courier_id    uuid references public.profiles(id),
  store_id      uuid references public.stores(id),
  courier_stars int check (courier_stars between 1 and 5),
  store_stars   int check (store_stars between 1 and 5),
  comment       text,
  created_at    timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- Money: every movement is one ledger row. Platform, stores and captains
-- are separate parties so their budgets never mix.
-- ---------------------------------------------------------------------
create table public.ledger_entries (
  id           uuid primary key default gen_random_uuid(),
  party_type   text not null check (party_type in ('platform','store','courier')),
  party_id     uuid,                 -- store id or courier user id; null for platform
  order_id     uuid references public.orders(id) on delete set null,
  entry_type   text not null check (entry_type in (
                 'store_sale','store_commission','delivery_fee_courier','delivery_fee_platform',
                 'cash_collected','ad_revenue','settlement_paid','settlement_received','adjustment',
                 'daily_wage')),
  amount       numeric(10,2) not null,  -- positive = owed TO the party, negative = owed BY the party
  description  text,
  wage_day     date,                    -- daily_wage entries only
  created_by   uuid references public.profiles(id),
  created_at   timestamptz not null default now()
);
create index ledger_party_idx on public.ledger_entries(party_type, party_id, created_at);
create unique index ledger_daily_wage_once on public.ledger_entries(party_type, party_id, wage_day)
  where entry_type = 'daily_wage';

create table public.settlements (
  id           uuid primary key default gen_random_uuid(),
  party_type   text not null check (party_type in ('store','courier')),
  party_id     uuid not null,
  period_start date not null,
  period_end   date not null,
  amount       numeric(10,2) not null,       -- positive = we paid them, negative = they paid us
  method       text not null default 'cash' check (method in ('cash','transfer')),
  notes        text,
  created_by   uuid references public.profiles(id),
  created_at   timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- Notifications (the inbox; push via FCM is sent by an Edge Function)
-- ---------------------------------------------------------------------
create table public.notifications (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles(id) on delete cascade,
  title       text not null,
  body        text not null,
  data        jsonb not null default '{}',
  read_at     timestamptz,
  created_at  timestamptz not null default now()
);
create index notifications_user_idx on public.notifications(user_id, created_at desc);

create table public.device_tokens (
  token       text primary key,
  user_id     uuid not null references public.profiles(id) on delete cascade,
  platform    text,
  updated_at  timestamptz not null default now()
);

-- Customer has items in a cart of a closed store → notify when it opens
create table public.cart_reminders (
  customer_id uuid references public.profiles(id) on delete cascade,
  store_id    uuid references public.stores(id) on delete cascade,
  created_at  timestamptz not null default now(),
  primary key (customer_id, store_id)
);

-- ---------------------------------------------------------------------
-- Audit log of admin actions
-- ---------------------------------------------------------------------
create table public.audit_log (
  id          uuid primary key default gen_random_uuid(),
  actor_id    uuid references public.profiles(id),
  action      text not null,
  entity      text not null,
  entity_id   uuid,
  details     jsonb not null default '{}',
  created_at  timestamptz not null default now()
);
