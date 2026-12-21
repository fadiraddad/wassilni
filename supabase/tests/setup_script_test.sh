#!/usr/bin/env bash
# Runs scripts/supabase_setup.sh twice against a stand-in for the Supabase API
# backed by a local PostgreSQL, and checks migrations, manager invite and SMS settings.
set -euo pipefail
cd "$(dirname "$0")/../.."
DB=wassilni_setup_test; WORK=$(mktemp -d); chmod 755 "$WORK"; PORT=8787
sudo -u postgres dropdb --if-exists "$DB"; sudo -u postgres createdb "$DB"
sudo -u postgres psql -qd "$DB" -f supabase/tests/local_auth_shim.sql
python3 supabase/tests/mock_supabase_api.py "$DB" "$WORK" "$PORT" & MOCK=$!
trap 'kill $MOCK' EXIT
sleep 1
export SUPABASE_API_BASE=http://127.0.0.1:$PORT SUPABASE_ACCESS_TOKEN=test \
       SUPABASE_PROJECT=https://supabase.com/dashboard/project/abcdefghijklmnopqrst \
       ADMIN_PHONE=0541234567 TEST_LOGINS="0541234567=246810,0599123456=135790" GITHUB_OUTPUT=$WORK/out GITHUB_ENV=$WORK/env
scripts/supabase_setup.sh
scripts/supabase_setup.sh | tee "$WORK/second"
fail() { echo "FAIL: $1"; exit 1; }
q() { sudo -u postgres psql -qAt -d "$DB" -c "$1"; }
[ "$(q 'select count(*) from wassilni_meta.migrations')" = "$(ls supabase/migrations/*.sql | wc -l)" ] || fail "all migrations recorded"
grep -q "already applied" "$WORK/second" || fail "second run skips applied migrations"
[ "$(q "select role from staff_invites where phone = '+972541234567'")" = admin ] || fail "manager invite for Israeli number"
jq -e '.sms_test_otp == "972541234567=246810,970599123456=135790" and .external_phone_enabled' "$WORK/auth.json" >/dev/null || fail "test logins"
grep -q '^supabase_url=https://abcdefghijklmnopqrst.supabase.co$' "$WORK/out" || fail "url output"
grep -q '^SUPABASE_KEY=eyJanon$' "$WORK/env" || fail "public key in env"
: >"$WORK/env"; KEYS_ONLY=1 scripts/supabase_setup.sh | grep -q "Database migrations" && fail "KEYS_ONLY skips setup"
grep -q '^SUPABASE_KEY=eyJanon$' "$WORK/env" || fail "KEYS_ONLY reads key"
# push notifications: secrets stored, config kept stable across runs
export FIREBASE_SERVICE_ACCOUNT='{"project_id":"wassilni-x","client_email":"a@b.iam.gserviceaccount.com","private_key":"k"}'
scripts/supabase_setup.sh >/dev/null
s1=$(q 'select secret from wassilni_meta.push_config')
scripts/supabase_setup.sh >/dev/null
[ -n "$s1" ] && [ "$(q 'select secret from wassilni_meta.push_config')" = "$s1" ] || fail "push secret kept"
[ "$(q 'select url from wassilni_meta.push_config')" = https://abcdefghijklmnopqrst.supabase.co/functions/v1/push ] || fail "push url"
jq -e --arg s "$s1" 'map({(.name): .value}) | add | .PUSH_SECRET == $s and (.FIREBASE_SERVICE_ACCOUNT | fromjson | .project_id == "wassilni-x")' \
  "$WORK/secrets.json" >/dev/null || fail "function secrets"
# backup and restore: encrypted round trip, lost rows come back, counters continue
export BACKUP_PASSWORD=test-pass
q "insert into platform_settings default values on conflict do nothing" >/dev/null 2>&1 || true
before=$(q "select (select count(*) from staff_invites) || ',' || (select count(*) from auth.users) || ',' || (select count(*) from wassilni_meta.migrations)")
scripts/db_backup.sh "$WORK/b.enc" | tee "$WORK/backup.log"
grep -q "^Backup: " "$WORK/backup.log" || fail "backup summary"
! tar -tzf "$WORK/b.enc" >/dev/null 2>&1 || fail "backup is encrypted"
BACKUP_PASSWORD=wrong scripts/db_restore.sh "$WORK/b.enc" >/dev/null 2>&1 && fail "wrong password refused"
q "delete from staff_invites" >/dev/null
scripts/db_restore.sh "$WORK/b.enc" | tee "$WORK/restore.log"
grep -q "Restore finished" "$WORK/restore.log" || fail "restore finished"
[ "$(q "select role from staff_invites where phone = '+972541234567'")" = admin ] || fail "restored invite"
scripts/db_restore.sh "$WORK/b.enc" public.staff_invites >/dev/null || fail "restore twice is harmless"
[ "$(q "select (select count(*) from staff_invites) || ',' || (select count(*) from auth.users) || ',' || (select count(*) from wassilni_meta.migrations)")" = "$before" ] || fail "same rows after restore"
# health check against the stand-in
scripts/health_check.sh | tee "$WORK/health.log" || fail "health check passes"
grep -q "قاعدة البيانات بتردّ" "$WORK/health.log" || fail "health db line"
SUPABASE_API_BASE=http://127.0.0.1:1 scripts/health_check.sh >/dev/null 2>&1 && fail "health check fails when server is down"
echo "SETUP SCRIPT TESTS PASSED"
