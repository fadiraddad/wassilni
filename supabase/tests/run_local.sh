#!/usr/bin/env bash
# Rebuild a throw-away local database and run the SQL tests.
# Usage: supabase/tests/run_local.sh   (needs a local PostgreSQL)
set -euo pipefail
cd "$(dirname "$0")/../.."
DB=${DB:-wassilni_test}
PSQL="sudo -u postgres psql -v ON_ERROR_STOP=1 -q"
sudo -u postgres dropdb --if-exists "$DB"
sudo -u postgres createdb "$DB"
$PSQL -d "$DB" -f supabase/tests/local_auth_shim.sql
for f in supabase/migrations/*.sql; do $PSQL -d "$DB" -f "$f"; done
$PSQL -d "$DB" -f supabase/seed.sql
$PSQL -d "$DB" -f supabase/tests/flow_test.sql
