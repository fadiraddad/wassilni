-- While a new order waits for the store (status pending_store), the store's
-- phones get the new-order alert again every p_every_seconds, for at most
-- p_for_minutes, even when the app is closed. Run by pg_cron every 10 seconds (see
-- scripts/supabase_setup.sh). Reminders go straight to the push function and
-- are not saved in the inbox, so the store's notification list stays clean.

create table if not exists wassilni_meta.order_reminders (
  order_id   uuid primary key references public.orders(id) on delete cascade,
  last_sent  timestamptz not null,
  sent_count int not null default 1
);
revoke all on wassilni_meta.order_reminders from public;

create or replace function public.remind_pending_orders(p_every_seconds int default 30, p_for_minutes int default 10)
returns int language plpgsql security definer set search_path = public as $$
declare
  cfg record;
  o record;
  n int := 0;
begin
  select url, secret into cfg from wassilni_meta.push_config where id;
  if not found then return 0; end if;
  for o in
    select ord.id, ord.order_number, s.owner_id
    from public.orders ord
    join public.stores s on s.id = ord.store_id
    left join wassilni_meta.order_reminders r on r.order_id = ord.id
    where ord.status = 'pending_store'
      and ord.created_at > now() - make_interval(mins => p_for_minutes)
      and ord.created_at < now() - make_interval(secs => p_every_seconds - 5)
      and coalesce(r.last_sent, '-infinity') < now() - make_interval(secs => p_every_seconds - 5)
      and s.owner_id is not null
      and exists (select 1 from public.device_tokens t where t.user_id = s.owner_id)
  loop
    begin
      execute 'select net.http_post(url := $1, body := $2, headers := $3, timeout_milliseconds := 5000)'
        using cfg.url,
              jsonb_build_object('direct', jsonb_build_object(
                'user_id', o.owner_id,
                'title', 'هناك طلبية من وصّللي',
                'body', 'الطلب رقم ' || o.order_number || ' لسا بانتظارك',
                'data', jsonb_build_object('type', 'new_order', 'order_id', o.id, 'sound', 'new_order', 'reminder', 'true'))),
              jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', cfg.secret);
    exception when others then
      raise warning 'reminder not sent: %', sqlerrm;
    end;
    insert into wassilni_meta.order_reminders(order_id, last_sent) values (o.id, now())
      on conflict (order_id) do update set last_sent = now(), sent_count = order_reminders.sent_count + 1;
    n := n + 1;
  end loop;
  return n;
end $$;

revoke all on function public.remind_pending_orders(int, int) from public, anon, authenticated;
