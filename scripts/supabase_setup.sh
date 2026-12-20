#!/usr/bin/env bash
# Sets up (or updates) the real Supabase project through the Supabase Management
# API, so nobody has to paste SQL or keys by hand. Run by the GitHub workflow
# «Connect real backend»; can also run on a computer with the same variables.
#
# Needs:
#   SUPABASE_ACCESS_TOKEN  personal access token (supabase.com/dashboard/account/tokens)
#   SUPABASE_PROJECT       project ref, or the project's dashboard / API address
# Optional:
#   ADMIN_PHONE            this phone becomes the manager (now, or when it first signs in)
#   TEST_LOGINS            fixed codes for testing without SMS, e.g. "0541234567=246810,0599123456=135790"
#   TWILIO_ACCOUNT_SID, TWILIO_AUTH_TOKEN, TWILIO_MESSAGE_SERVICE_SID   real SMS
#   SMS_TEMPLATE           text of the SMS; {{ .Code }} is replaced with the code
#   FIREBASE_SERVICE_ACCOUNT  Firebase service-account JSON: turns on push notifications
#                          (deploy the «push» Edge Function first, see the workflow)
# Writes SUPABASE_URL and SUPABASE_KEY to $GITHUB_ENV when it is set.
# KEYS_ONLY=1 skips the setup and only reads the address and public key.
set -euo pipefail
cd "$(dirname "$0")/.."

: "${SUPABASE_ACCESS_TOKEN:?Add the SUPABASE_ACCESS_TOKEN secret}"
: "${SUPABASE_PROJECT:?Add the SUPABASE_PROJECT variable}"
REF=$(printf '%s' "$SUPABASE_PROJECT" | sed -E 's#^https?://##; s#^supabase\.com/dashboard/project/##; s#\.supabase\.co.*$##; s#[/?].*$##')
[[ "$REF" =~ ^[a-z0-9]{20}$ ]] || { echo "::error::SUPABASE_PROJECT does not look like a project ref or address"; exit 1; }
API="${SUPABASE_API_BASE:-https://api.supabase.com}/v1/projects/$REF"

api() { # method path [json-body]
  local out code
  out=$(mktemp)
  code=$(curl -sS -o "$out" -w '%{http_code}' -X "$1" "$API$2" \
    -H "Authorization: Bearer $SUPABASE_ACCESS_TOKEN" -H 'Content-Type: application/json' \
    ${3:+--data-binary "$3"})
  if [[ "$code" -ge 300 ]]; then
    echo "::error::Supabase API $1 $2 failed ($code): $(head -c 2000 "$out")" >&2
    rm -f "$out"; return 1
  fi
  cat "$out"; rm -f "$out"
}
sql() { api POST /database/query "$(jq -n --arg q "$1" '{query: $q}')"; }
sql_lit() { printf "'%s'" "${1//\'/\'\'}"; }

echo "== Project $REF"
api GET "" | jq -r '"   name: \(.name)  region: \(.region)  status: \(.status)"'

if [[ -z "${KEYS_ONLY:-}" ]]; then
echo "== Database migrations"
sql "create schema if not exists wassilni_meta;
     create table if not exists wassilni_meta.migrations(name text primary key, applied_at timestamptz not null default now());
     revoke all on schema wassilni_meta from public, anon, authenticated;" >/dev/null
applied=$(sql "select coalesce(json_agg(name), '[]'::json) as names from wassilni_meta.migrations" | jq -r '.[0].names[]?')
for f in supabase/migrations/*.sql; do
  name=$(basename "$f")
  if grep -qxF "$name" <<<"$applied"; then echo "   ✓ $name (already applied)"; continue; fi
  echo "   → applying $name"
  sql "$(cat "$f")
insert into wassilni_meta.migrations(name) values ($(sql_lit "$name"));" >/dev/null
done
# The dispatch engine (captain offers, 20-second timeout, admin alerts) runs on pg_cron.
if ! sql "select count(*) as n from cron.job where jobname = 'wassilni-dispatch'" 2>/dev/null | jq -e '.[0].n > 0' >/dev/null; then
  echo "   → scheduling the dispatch engine (pg_cron)"
  sql "create extension if not exists pg_cron;
       select cron.schedule('wassilni-dispatch', '5 seconds', 'select public.run_dispatch()');
       select cron.schedule('wassilni-daily-wages', '15 22 * * *', 'select public.credit_daily_wages()');" >/dev/null \
    || echo "::warning::Could not schedule pg_cron. Enable it in Database → Extensions, then run this again."
fi
# new orders waiting for the store: ring the store's phones again every 10 seconds
# (10 minutes at most). cron.schedule with the same name updates the job.
sql "select cron.schedule('wassilni-order-reminders', '10 seconds', 'select public.remind_pending_orders(10, 10)');" >/dev/null \
  || echo "::warning::Could not schedule the new-order reminders (pg_cron)."
# store opening hours, busy and closed-until: every minute
sql "select cron.schedule('wassilni-store-hours', '* * * * *', 'select public.store_hours_tick()');" >/dev/null \
  || echo "::warning::Could not schedule the store hours job (pg_cron)."
sql "select jobname, schedule from cron.job order by 1" 2>/dev/null | jq -r '.[] | "   cron: \(.jobname) \(.schedule)"' || true

if [[ -n "${ADMIN_PHONE:-}" ]]; then
  echo "== Manager phone"
  p=$(sql_lit "$ADMIN_PHONE")
  sql "insert into public.staff_invites(phone, role, full_name)
         select public.normalize_phone($p), 'admin', 'المدير'
         where not exists (select 1 from public.profiles where phone = public.normalize_phone($p))
       on conflict (phone) do update set role = 'admin', used_by = null, used_at = null;
       update public.profiles set role = 'admin', permissions = '{}' where phone = public.normalize_phone($p);" >/dev/null
  sql "select public.normalize_phone($p) as phone" | jq -r '"   manager: \(.[0].phone)"'
fi

echo "== Phone sign-in (SMS)"
test_otp=""
if [[ -n "${TEST_LOGINS:-}" ]]; then
  IFS=',' read -ra pairs <<<"$TEST_LOGINS"
  for pair in "${pairs[@]}"; do
    num=${pair%%=*}; code=${pair#*=}
    [[ "$code" =~ ^[0-9]{6}$ ]] || { echo "::error::Each test login needs a 6-digit code: number=code"; exit 1; }
    e164=$(sql "select public.normalize_phone($(sql_lit "$num")) as p" | jq -r '.[0].p')
    test_otp+="${test_otp:+,}${e164#+}=$code"
    echo "   test login: $e164"
  done
fi
if [[ -n "${TWILIO_ACCOUNT_SID:-}" && -n "${TWILIO_AUTH_TOKEN:-}" && -n "${TWILIO_MESSAGE_SERVICE_SID:-}" ]]; then
  sid=$TWILIO_ACCOUNT_SID; tok=$TWILIO_AUTH_TOKEN; msid=$TWILIO_MESSAGE_SERVICE_SID
  echo "   provider: Twilio (real SMS)"
else
  # Supabase needs a provider before phone sign-in can be switched on. With
  # placeholder values only the test logins above work, which is enough to try
  # the real system before an SMS account exists.
  sid="ACplaceholder"; tok="placeholder"; msid="MGplaceholder"
  echo "::warning::No Twilio secrets yet: only the test logins can sign in."
fi
template=${SMS_TEMPLATE:-'رمز الدخول إلى وصّللي: {{ .Code }}'}
until=$(date -u -d '+90 days' +%Y-%m-%dT%H:%M:%SZ)
body=$(jq -n --arg sid "$sid" --arg tok "$tok" --arg msid "$msid" --arg tpl "$template" \
  --arg otp "$test_otp" --arg until "$until" '{
    external_phone_enabled: true, sms_provider: "twilio",
    sms_twilio_account_sid: $sid, sms_twilio_auth_token: $tok, sms_twilio_message_service_sid: $msid,
    sms_template: $tpl, sms_otp_length: 6
  } + (if $otp == "" then {} else {sms_test_otp: $otp, sms_test_otp_valid_until: $until} end)')
api PATCH /config/auth "$body" >/dev/null
echo "   phone sign-in is on"

echo "== Push notifications (Firebase)"
if [[ -n "${FIREBASE_SERVICE_ACCOUNT:-}" ]]; then
  jq -e '.project_id and .client_email and .private_key' <<<"$FIREBASE_SERVICE_ACCOUNT" >/dev/null \
    || { echo "::error::FIREBASE_SERVICE_ACCOUNT is not a Firebase service-account key (JSON file)"; exit 1; }
  # one shared secret between the database and the function; kept across runs
  secret=$(sql "select secret as p from wassilni_meta.push_config" | jq -r '.[0].p // empty')
  [[ -n "$secret" ]] || secret=$(openssl rand -hex 24)
  [[ -n "${GITHUB_ACTIONS:-}" ]] && echo "::add-mask::$secret"
  api POST /secrets "$(jq -n --arg sa "$FIREBASE_SERVICE_ACCOUNT" --arg s "$secret" \
    '[{name: "FIREBASE_SERVICE_ACCOUNT", value: $sa}, {name: "PUSH_SECRET", value: $s}]')" >/dev/null
  sql "insert into wassilni_meta.push_config(url, secret)
       values ($(sql_lit "https://$REF.supabase.co/functions/v1/push"), $(sql_lit "$secret"))
       on conflict (id) do update set url = excluded.url, secret = excluded.secret;" >/dev/null
  echo "   push is on (Firebase project $(jq -r .project_id <<<"$FIREBASE_SERVICE_ACCOUNT"))"
else
  echo "   off: add the FIREBASE_SERVICE_ACCOUNT secret to turn it on"
fi

fi # KEYS_ONLY

echo "== App keys"
keys=$(api GET "/api-keys?reveal=false")
key=$(jq -r '([.[] | select(.name == "anon" and .api_key != null)] + [.[] | select(.type == "publishable")])[0].api_key // empty' <<<"$keys")
[[ -n "$key" ]] || { echo "::error::Could not read the project's public (anon / publishable) key"; exit 1; }
url="https://$REF.supabase.co"
echo "   url: $url"
if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  echo "supabase_url=$url" >>"$GITHUB_OUTPUT"
fi
# GitHub drops job outputs that look like secrets, so the build job reads the
# public key itself (KEYS_ONLY=1) into its environment instead.
if [[ -n "${GITHUB_ENV:-}" ]]; then
  { echo "SUPABASE_URL=$url"; echo "SUPABASE_KEY=$key"; } >>"$GITHUB_ENV"
fi
echo "Done."
