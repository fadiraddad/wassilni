#!/usr/bin/env bash
# Puts rows from an encrypted backup (scripts/db_backup.sh) back into the database.
# Rows that still exist are left as they are (nothing is overwritten or deleted),
# so it brings back what was lost. Run the migrations first on a new project.
#   BACKUP_PASSWORD=... SUPABASE_ACCESS_TOKEN=... SUPABASE_PROJECT=... scripts/db_restore.sh backup.enc [table ...]
set -euo pipefail
: "${SUPABASE_ACCESS_TOKEN:?}" "${SUPABASE_PROJECT:?}" "${BACKUP_PASSWORD:?}"
IN="${1:?usage: db_restore.sh <backup file> [schema.table ...]}"; shift
REF=$(printf '%s' "$SUPABASE_PROJECT" | sed -E 's#^https?://##; s#^supabase\.com/dashboard/project/##; s#\.supabase\.co.*$##; s#[/?].*$##')
API="${SUPABASE_API_BASE:-https://api.supabase.com}/v1/projects/$REF"
sql() {
  local r
  r=$(curl -sS --fail-with-body -X POST "$API/database/query" -H "Authorization: Bearer $SUPABASE_ACCESS_TOKEN" \
    -H 'Content-Type: application/json' --data-binary @"$1") || { echo "::error::$r" >&2; return 1; }
}
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT
openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -pass env:BACKUP_PASSWORD -in "$IN" -out "$WORK/b.tgz"
tar -C "$WORK" -xzf "$WORK/b.tgz"
jq -r '"Backup made at \(.made_at)"' "$WORK/backup/_about.json"
want=("$@"); [ ${#want[@]} -gt 0 ] || mapfile -t want < <(jq -r '.tables[]' "$WORK/backup/_about.json")
for t in "${want[@]}"; do
  f="$WORK/backup/$t.json"; [ -f "$f" ] || { echo "no $t in this backup"; continue; }
  tag="j$(openssl rand -hex 6)"
  # Columns that can be written (not generated); triggers and foreign-key checks are
  # off during the load (session_replication_role), so table order doesn't matter.
  { printf 'set session_replication_role = replica;\n'
    printf 'do $do$ declare c text; j json := $%s$' "$tag"
    cat "$f"
    printf "\$%s\$; begin
  select string_agg(quote_ident(attname), ', ' order by attnum) into c from pg_attribute
   where attrelid = '%s'::regclass and attnum > 0 and not attisdropped and attgenerated = '';
  execute format('insert into %s (%%1\$s) overriding system value select %%1\$s from json_populate_recordset(null::%s, \$1) on conflict do nothing', c) using j;
end \$do\$;\n" "$tag" "$t" "$t" "$t"
    printf 'set session_replication_role = origin;\n'
  } > "$WORK/q.sql"
  jq -n --rawfile q "$WORK/q.sql" '{query: $q}' > "$WORK/q.json"
  sql "$WORK/q.json"
  echo "restored $t ($(jq length "$f") rows in backup)"
done
# Counters (like order numbers) continue after the highest restored value.
cat > "$WORK/seq.sql" <<'SQL'
do $$ declare r record; m bigint; begin
  for r in select s.oid::regclass as seq, t.oid::regclass as tbl, a.attname as col
           from pg_class s join pg_depend d on d.objid = s.oid and d.deptype in ('a','i')
           join pg_class t on t.oid = d.refobjid join pg_attribute a on a.attrelid = t.oid and a.attnum = d.refobjsubid
           join pg_namespace n on n.oid = t.relnamespace
           where s.relkind = 'S' and n.nspname = 'public' loop
    execute format('select max(%I) from %s', r.col, r.tbl) into m;
    if m is not null then perform setval(r.seq, greatest(m, (select last_value from pg_sequences where format('%I.%I', schemaname, sequencename)::regclass = r.seq))); end if;
  end loop;
end $$;
SQL
jq -n --rawfile q "$WORK/seq.sql" '{query: $q}' > "$WORK/q.json"; sql "$WORK/q.json"
echo "Restore finished."
