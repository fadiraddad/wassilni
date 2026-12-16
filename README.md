# وصّللي — Wassilni

> اطلبها... وبتوصلك لعندك!

منصة توصيل طلبات لبرطعة الشرقية والغربية: تطبيق للزبائن، تطبيق للمتاجر، تطبيق للكباتن، ولوحة تحكم للإدارة.

A delivery platform for Bartaa East & West: customer app, store app, captain app and a web admin dashboard. Arabic, right-to-left, brand orange `#FF7900` / black `#171717`.

## What is in this repository

| Folder | What it is | Status |
|---|---|---|
| `supabase/` | Database: tables, business rules (SQL functions), permissions (RLS), demo data, tests | ✅ Phase 1 |
| `packages/wassilni_core/` | Code shared by all apps: brand theme, data models, data layer (demo + Supabase) | ✅ Phase 1 |
| `apps/admin/` | لوحة الإدارة — Flutter Web | ✅ Phase 1 |
| `apps/customer/` | تطبيق الزبون — Flutter (Android, iOS, Web) | ✅ Phase 1 |
| `apps/store/` | تطبيق المتجر | ⏳ Phase 2 |
| `apps/captain/` | تطبيق الكابتن | ⏳ Phase 2 |
| `docs/` | Decisions, defaults and setup guide | |

The database already contains everything the store and captain apps need
(accept/reject orders, preparation time, «اطلب كابتن», auto-dispatch to the
nearest captain with a 20-second window, pickup/delivery confirmation,
earnings). Phase 2 only adds their screens.

## Try it without any account (demo mode)

Both apps run with fake data when no Supabase keys are given.

```bash
# admin dashboard in the browser
cd apps/admin && flutter run -d chrome
# customer app in the browser (or on a phone: flutter run)
cd apps/customer && flutter run -d chrome
```

Demo login: any phone number, code **123456**. In the customer demo the store
and captain react by themselves, so you can watch an order move from
"sent" to "delivered" in about a minute.

## Connect the real backend

See [docs/SETUP.md](docs/SETUP.md). Short version:

1. Create a Supabase project, run the files in `supabase/migrations/` in order.
2. Enable phone sign-in (SMS provider) in Supabase Auth.
3. Build the apps with the keys:
   `flutter build web --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`

## Tests

```bash
supabase/tests/run_local.sh   # needs a local PostgreSQL; runs 39 checks on prices, permissions and the order flow
```

## Tech

Flutter 3.50 (Dart 3.14) · Supabase (PostgreSQL 15, Auth, Realtime, pg_cron) · Firebase Cloud Messaging and Google Maps planned for phase 2.
