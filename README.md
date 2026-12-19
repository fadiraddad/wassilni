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
| `apps/store/` | تطبيق المتجر — Flutter (Android, iOS, Web) | ✅ Phase 2 |
| `apps/courier/` | تطبيق الكابتن — Flutter (Android, iOS, Web) | ✅ Phase 2 |
| `docs/` | Decisions, defaults and setup guide | |

Phase 2 added the store app (new-order alert, accept with prep time / reject
with reason, ready, history without customer/captain details, mark items
unavailable, open/close, «اطلب كابتن», account), the captain app (online
switch, 20-second offers, pickup → delivery steps, call/WhatsApp, wallet with
daily totals only), and admin staff accounts with per-section permissions.

## Try it without any account (demo mode)

All four apps run with fake data when no Supabase keys are given.

```bash
# admin dashboard in the browser
cd apps/admin && flutter run -d chrome
# customer app in the browser (or on a phone: flutter run)
cd apps/customer && flutter run -d chrome
cd apps/store    && flutter run -d chrome   # store owner of «مطعم البركة»
cd apps/courier  && flutter run -d chrome   # captain محمد
```

Add `?auto=1` to the web address to skip the login screen, and `?staff=1` on
the admin dashboard to try it as an employee with limited permissions.

Demo login: any phone number, code **123456**. In the customer demo the store
and captain react by themselves, so you can watch an order move from
"sent" to "delivered" in about a minute.

## Connect the real backend

**No-code path (recommended):** follow [docs/GO-LIVE.md](docs/GO-LIVE.md) (Arabic). Add the
`SUPABASE_ACCESS_TOKEN` secret and `SUPABASE_PROJECT` variable in GitHub, then run the
**Connect real backend** workflow: it applies the migrations, schedules the dispatch engine,
makes the manager, switches on phone sign-in (Twilio, or fixed test codes before SMS is set up)
and publishes Android APKs and web builds as a GitHub release.

> **Database changes:** the workflow records each migration file by name and applies it once.
> Once the real project is connected, never edit an existing file in `supabase/migrations/`;
> add a new dated file instead (e.g. `20261220000100_what_changed.sql`).

Manual path: see [docs/SETUP.md](docs/SETUP.md). Short version:

1. Create a Supabase project, run the files in `supabase/migrations/` in order.
2. Enable phone sign-in (SMS provider) in Supabase Auth.
3. Build the apps with the keys:
   `flutter build web --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`

## Tests

```bash
supabase/tests/run_local.sh   # needs a local PostgreSQL; runs the checks on prices, permissions, phone numbers and the order flow
supabase/tests/setup_script_test.sh   # the go-live script against a stand-in for the Supabase API
```

## Tech

Flutter 3.50 (Dart 3.14) · Supabase (PostgreSQL 15, Auth, Realtime, pg_cron) · Firebase Cloud Messaging and Google Maps planned for phase 2.
