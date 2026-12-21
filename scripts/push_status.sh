#!/usr/bin/env bash
# Prints the state of push notifications on the real project (no secrets):
# registered phones per account type, the latest notifications and what the
# push function answered. Run by the «Connect real backend» workflow.
set -euo pipefail
: "${SUPABASE_ACCESS_TOKEN:?}" "${SUPABASE_PROJECT:?}"
REF=$(printf '%s' "$SUPABASE_PROJECT" | sed -E 's#^https?://##; s#^supabase\.com/dashboard/project/##; s#\.supabase\.co.*$##; s#[/?].*$##')
API="${SUPABASE_API_BASE:-https://api.supabase.com}/v1/projects/$REF"
sql() { curl -sS -X POST "$API/database/query" -H "Authorization: Bearer $SUPABASE_ACCESS_TOKEN" \
  -H 'Content-Type: application/json' --data-binary "$(jq -n --arg q "$1" '{query: $q}')"; }
echo "== latest orders"
sql "select o.order_number, o.status, o.created_at, o.courier_id is not null as has_captain, s.name as store,
            s.owner_id is not null as store_has_owner,
            exists(select 1 from device_tokens t where t.user_id = s.owner_id) as owner_phone
     from orders o left join stores s on s.id = o.store_id order by o.created_at desc limit 5" | jq -c '.[]' || true
echo "== push config"
sql "select (select count(*) from wassilni_meta.push_config) as configured,
            (select count(*) from pg_extension where extname = 'pg_net') as pg_net" | jq -c .
echo "== registered phones"
sql "select p.role, count(*) as phones, max(t.updated_at) as last_seen
     from device_tokens t join profiles p on p.id = t.user_id group by 1" | jq -c '.[]'
echo "== latest notifications"
sql "select n.created_at, p.role, n.title, n.data->>'type' as type,
            exists(select 1 from device_tokens t where t.user_id = n.user_id) as has_phone
     from notifications n join profiles p on p.id = n.user_id order by n.created_at desc limit 8" | jq -c '.[]'
if [[ -n "${PUSH_TEST:-}" ]]; then
  echo "== test: a new-order alert to every store owner with a registered phone"
  sql "select count(*) as sent_to from (
         select public.notify_user(p.id, 'هناك طلبية من وصّللي', 'تجربة إشعار من وصّللي',
                jsonb_build_object('type', 'new_order', 'sound', 'new_order'))
         from profiles p where p.role = 'store_owner'
           and exists (select 1 from device_tokens t where t.user_id = p.id)) x" | jq -c .
  sleep 10
fi
echo "== customer trip alerts (latest orders)"
sql "select o.order_number, o.status, o.picked_up_at is not null as picked_up, o.courier_near_notified as near_sent,
            o.dropoff_lat is not null as has_dropoff,
            (select count(*) from notifications n where n.user_id = o.customer_id and n.data->>'order_id' = o.id::text
               and n.data->>'type' = 'picked_up') as on_way_alerts,
            (select count(*) from notifications n where n.user_id = o.customer_id and n.data->>'order_id' = o.id::text
               and n.data->>'type' = 'courier_near') as near_alerts,
            exists(select 1 from device_tokens t where t.user_id = o.customer_id) as customer_phone,
            (select max(cp.last_location_at) from courier_profiles cp where cp.user_id = o.courier_id) as captain_last_location,
            (select round(public.distance_m(cp.current_lat, cp.current_lng, o.dropoff_lat, o.dropoff_lng)) from courier_profiles cp
               where cp.user_id = o.courier_id) as captain_to_customer_m
     from orders o order by o.created_at desc limit 5" | jq -c '.[]' || true
echo "== captain offers (latest orders)"
sql "select o.order_number, o.kind, o.status, o.fulfillment, o.vehicle_type, o.courier_id is not null as has_captain,
            o.expected_ready_at, o.dispatch_round_at,
            (select coalesce(jsonb_agg(jsonb_build_object('status', d.status, 'at', d.offered_at, 'm', d.distance_m) order by d.offered_at), '[]')
               from dispatch_offers d where d.order_id = o.id) as offers
     from orders o order by o.created_at desc limit 3" | jq -c '.[]' || true
echo "== captains"
sql "select cp.vehicle_type, cp.is_online, cp.is_approved, cp.is_suspended, p.is_active,
            public.courier_is_busy(cp.user_id) as busy, cp.last_location_at, cp.current_lat is not null as has_location,
            exists(select 1 from device_tokens t where t.user_id = cp.user_id) as has_phone,
            (select max(t.updated_at) from device_tokens t where t.user_id = cp.user_id) as phone_seen
     from courier_profiles cp join profiles p on p.id = cp.user_id" | jq -c '.[]' || true
echo "== open admin alerts (latest)"
sql "select type, message, created_at from admin_alerts where status = 'open' order by created_at desc limit 5" | jq -c '.[]' || true
echo "== dispatch job"
sql "select status, start_time, left(return_message, 200) as msg from cron.job_run_details
     where command ilike '%run_dispatch%' order by start_time desc limit 3" | jq -c '.[]' || true
echo "== scheduled jobs"
sql "select j.jobname, j.schedule, j.active,
            (select r.status from cron.job_run_details r where r.jobid = j.jobid order by r.start_time desc limit 1) as last_status,
            (select max(r.start_time) from cron.job_run_details r where r.jobid = j.jobid) as last_run
     from cron.job j order by 1" | jq -c '.[]' || true
echo "== push function answers (latest)"
sql "select created, status_code, left(coalesce(content::text, error_msg), 300) as answer
     from net._http_response order by created desc limit 8" | jq -c '.[]' || true
