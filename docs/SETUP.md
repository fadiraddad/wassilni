# Setup guide (for the developer who deploys)

## 1. Supabase

1. Create a project at supabase.com (region close to Palestine, e.g. Frankfurt).
2. SQL editor → run, in order:
   - `supabase/migrations/20261216000100_schema.sql`
   - `supabase/migrations/20261216000200_functions.sql`
   - `supabase/migrations/20261216000300_security.sql`
   - optional, test projects only: `supabase/seed.sql` (fake stores and users)
   With the Supabase CLI instead: `supabase link` then `supabase db push`.
3. Database → Extensions: make sure `pg_cron` is enabled. The security migration
   schedules `run_dispatch()` every 5 seconds (captain offers, 20-second timeout,
   admin alerts). If it was enabled after running the migration, run:
   `select cron.schedule('wassilni-dispatch', '5 seconds', 'select public.run_dispatch()');`
4. Authentication → Providers → Phone: enable, choose an SMS provider (Twilio,
   MessageBird, Vonage…). For testing add test numbers with a fixed OTP.
5. Make the first admin: sign in once with the admin phone in the admin app, then
   in the SQL editor: `update profiles set role = 'admin' where phone = '+9705XXXXXXXX';`
6. Project settings → API: copy the project URL and the anon/publishable key.

## 2. Build the apps with the real backend

```bash
cd apps/admin
flutter build web --release \
  --dart-define=SUPABASE_URL=https://YOUR.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_KEY
# upload build/web to any static host (Netlify, Vercel, Firebase Hosting, Cloudflare Pages)

cd ../customer
flutter build appbundle --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...   # Google Play
flutter build ipa       --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...   # App Store (on a Mac)
# same two commands in apps/store and apps/courier
```

The first manager is made by hand once: after signing in to the dashboard with
your phone, run in the Supabase SQL editor
`update profiles set role = 'admin' where phone = '+9705XXXXXXXX';`
Then add employees from «الموظفون والصلاحيات»; stores and captains are added
from their pages and link automatically when they sign in with that phone.

Without the two `--dart-define` values the apps start in **demo mode**.

## 3. Adding stores and captains

- Admin → المتاجر → إضافة متجر: fill the store and the owner's phone. When the
  owner signs in to the store app with that phone, the account is linked.
- Admin → الكباتن → إضافة كابتن: same idea; then approve the captain after
  checking the licence.

## 4. Tests

`supabase/tests/run_local.sh` creates a throw-away PostgreSQL database with a
tiny stand-in for Supabase's `auth` schema, applies the migrations and the demo
data, and runs `supabase/tests/flow_test.sql` (39 checks: fees, discounts,
commission, privacy between store/customer/captain, 20-second dispatch timeout,
alerts, cancellation rules, parcels, modified orders, licence expiry).

## 5. Still to do before launch

- Store and captain app screens (phase 2).
- Push notifications: an Edge Function that sends FCM messages for new rows in
  `notifications` (tokens are stored in `device_tokens`).
- Google Maps key for live tracking and the map pin.
- Store listings. (App icons are drawn from `tool/app_icons/*.svg`; after a change run `node tool/app_icons/generate.js`.)
