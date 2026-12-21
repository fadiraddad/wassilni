#!/usr/bin/env bash
# Daily backup of the real database: every table's rows (public schema plus the
# sign-in accounts) as JSON, packed and encrypted with BACKUP_PASSWORD.
# The table structure itself is in supabase/migrations. Restore: scripts/db_restore.sh.
set -euo pipefail
: "${SUPABASE_ACCESS_TOKEN:?}" "${SUPABASE_PROJECT:?}" "${BACKUP_PASSWORD:?Add the BACKUP_PASSWORD secret (see docs/BACKUPS.md)}"
OUT="${1:?usage: db_backup.sh <output file>}"
REF=$(printf '%s' "$SUPABASE_PROJECT" | sed -E 's#^https?://##; s#^supabase\.com/dashboard/project/##; s#\.supabase\.co.*$##; s#[/?].*$##')
API="${SUPABASE_API_BASE:-https://api.supabase.com}/v1/projects/$REF"
sql() {
  local r
  r=$(curl -sS --fail-with-body -X POST "$API/database/query" -H "Authorization: Bearer $SUPABASE_ACCESS_TOKEN" \
    -H 'Content-Type: application/json' --data-binary "$(jq -n --arg q "$1" '{query: $q}')") || { echo "::error::$r" >&2; return 1; }
  printf '%s' "$r" | jq -c '.[0].data'
}
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/backup"
tables=$(sql "select coalesce(jsonb_agg(table_schema || '.' || table_name order by table_schema, table_name), '[]') as data
              from information_schema.tables
              where table_type = 'BASE TABLE'
                and (table_schema = 'public' or (table_schema = 'auth' and table_name in ('users', 'identities')))")
total=0
for t in $(printf '%s' "$tables" | jq -r '.[]'); do
  sql "select coalesce(jsonb_agg(to_jsonb(x)), '[]') as data from $t x" > "$WORK/backup/$t.json"
  n=$(jq length "$WORK/backup/$t.json"); total=$((total + n))
  printf '%-45s %s rows\n' "$t" "$n"
done
jq -n --arg at "$(date -u +%FT%TZ)" --arg project "$REF" --argjson tables "$tables" \
  '{made_at: $at, project: $project, tables: $tables}' > "$WORK/backup/_about.json"
tar -C "$WORK" -czf "$WORK/backup.tgz" backup
openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -salt -pass env:BACKUP_PASSWORD -in "$WORK/backup.tgz" -out "$OUT"
echo "Backup: $(printf '%s' "$tables" | jq length) tables, $total rows, $(du -h "$OUT" | cut -f1) encrypted → $OUT"
