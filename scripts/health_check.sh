#!/usr/bin/env bash
# Hourly check that the real server is working. Prints one line per check and
# exits with an error when something is wrong, so the workflow can raise an alert.
#   SUPABASE_ACCESS_TOKEN=... SUPABASE_PROJECT=... scripts/health_check.sh
set -uo pipefail
: "${SUPABASE_ACCESS_TOKEN:?}" "${SUPABASE_PROJECT:?}"
REF=$(printf '%s' "$SUPABASE_PROJECT" | sed -E 's#^https?://##; s#^supabase\.com/dashboard/project/##; s#\.supabase\.co.*$##; s#[/?].*$##')
API="${SUPABASE_API_BASE:-https://api.supabase.com}/v1/projects/$REF"
AUTH=(-H "Authorization: Bearer $SUPABASE_ACCESS_TOKEN")
problems=()
bad() { problems+=("$1"); echo "✗ $1"; }
ok() { echo "✓ $1"; }

# 1. The project is running (not paused or restarting).
status=$(curl -sS --max-time 30 "${AUTH[@]}" "$API" | jq -r '.status // "unknown"' 2>/dev/null || echo unreachable)
[ "$status" = ACTIVE_HEALTHY ] && ok "السيرفر شغال ($status)" || bad "حالة السيرفر: $status"

# 2. The database answers, and recent background work didn't fail.
q=$(cat <<'SQL'
select jsonb_build_object(
  'db', 1,
  'cron_failed', case when to_regclass('cron.job_run_details') is null then 0 else
     (xpath('/row/c/text()', query_to_xml('select count(*) as c from cron.job_run_details where status = ''failed'' and start_time > now() - interval ''1 hour''', false, true, '')))[1]::text::int end,
  'push_failed', case when to_regclass('net._http_response') is null then 0 else
     (xpath('/row/c/text()', query_to_xml('select count(*) as c from net._http_response where created > now() - interval ''1 hour''
        and (status_code is null or status_code >= 400 or error_msg is not null)', false, true, '')))[1]::text::int end,
  'push_total', case when to_regclass('net._http_response') is null then 0 else
     (xpath('/row/c/text()', query_to_xml('select count(*) as c from net._http_response where created > now() - interval ''1 hour''', false, true, '')))[1]::text::int end,
  'stuck_orders', case when to_regclass('public.orders') is null then 0 else
     (xpath('/row/c/text()', query_to_xml('select count(*) as c from public.orders where status in (''pending_store'', ''ready'')
        and created_at < now() - interval ''45 minutes'' and created_at > now() - interval ''1 day''', false, true, '')))[1]::text::int end
) as data
SQL
)
r=$(curl -sS --max-time 60 -X POST "$API/database/query" "${AUTH[@]}" -H 'Content-Type: application/json' \
      --data-binary "$(jq -n --arg q "$q" '{query: $q}')" 2>&1)
d=$(printf '%s' "$r" | jq -ce '.[0].data | select(.db == 1)' 2>/dev/null)
if [ -z "$d" ]; then
  bad "قاعدة البيانات ما ردّت: $(printf '%s' "$r" | head -c 300)"
else
  ok "قاعدة البيانات بتردّ"
  n=$(jq -r .cron_failed <<<"$d"); [ "$n" -le "${MAX_CRON_FAILED:-5}" ] && ok "المهام التلقائية: $n فشل بآخر ساعة" || bad "المهام التلقائية (توزيع الطلبات والتذكير) فشلت $n مرة بآخر ساعة"
  n=$(jq -r .push_failed <<<"$d"); t=$(jq -r .push_total <<<"$d")
  [ "$n" -le "${MAX_PUSH_FAILED:-5}" ] && ok "الإشعارات: $n فشل من $t بآخر ساعة" || bad "الإشعارات فشلت $n مرة من $t بآخر ساعة"
  n=$(jq -r .stuck_orders <<<"$d"); [ "$n" -eq 0 ] && ok "ما في طلبات عالقة" || echo "! $n طلب عالق أكثر من 45 دقيقة (شوف لوحة الإدارة)"
fi

if [ ${#problems[@]} -gt 0 ]; then
  { echo "## في مشكلة بالسيرفر"; printf -- '- %s\n' "${problems[@]}"; } > "${HEALTH_REPORT:-/dev/null}"
  exit 1
fi
echo "كل شي تمام."
