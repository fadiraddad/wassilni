-- Push notifications (Firebase Cloud Messaging).
--
-- Every row added to public.notifications is handed to the «push» Edge Function,
-- which sends it to the user's phones. The function's address and shared secret
-- live in wassilni_meta.push_config (not reachable from the apps); the setup
-- script fills it once the Firebase key is in GitHub. Until then nothing is sent,
-- and the in-app inbox keeps working as before.

create schema if not exists wassilni_meta;

create table if not exists wassilni_meta.push_config (
  id      boolean primary key default true check (id),
  url     text not null,
  secret  text not null
);
revoke all on wassilni_meta.push_config from public;

-- pg_net makes the HTTP call after the transaction commits, so a slow or failed
-- push never blocks or breaks an order.
do $$ begin
  create extension if not exists pg_net;
exception when others then
  raise notice 'pg_net not available here; push notifications are off (%).', sqlerrm;
end $$;

create or replace function public.push_notification()
returns trigger language plpgsql security definer set search_path = public as $$
declare cfg record;
begin
  select url, secret into cfg from wassilni_meta.push_config where id;
  if not found then return new; end if;
  if not exists (select 1 from public.device_tokens where user_id = new.user_id) then return new; end if;
  begin
    execute 'select net.http_post(url := $1, body := $2, headers := $3, timeout_milliseconds := 5000)'
      using cfg.url,
            jsonb_build_object('notification_id', new.id),
            jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', cfg.secret);
  exception when others then
    raise warning 'push not sent: %', sqlerrm;
  end;
  return new;
end $$;

drop trigger if exists notifications_push on public.notifications;
create trigger notifications_push after insert on public.notifications
  for each row execute function public.push_notification();

-- The phone tells us its push address after sign-in. A phone belongs to one
-- account at a time: signing in with another number moves it.
create or replace function public.register_device_token(p_token text, p_platform text default 'android')
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then
    raise exception 'سجّل الدخول أولاً' using errcode = '42501';
  end if;
  if coalesce(length(p_token), 0) < 20 then return; end if;
  insert into public.device_tokens(token, user_id, platform, updated_at)
  values (p_token, auth.uid(), p_platform, now())
  on conflict (token) do update
    set user_id = excluded.user_id, platform = excluded.platform, updated_at = now();
end $$;

create or replace function public.unregister_device_token(p_token text)
returns void language sql security definer set search_path = public as $$
  delete from public.device_tokens where token = p_token and user_id = auth.uid();
$$;

revoke all on function public.register_device_token(text, text) from public, anon;
revoke all on function public.unregister_device_token(text) from public, anon;
grant execute on function public.register_device_token(text, text) to authenticated;
grant execute on function public.unregister_device_token(text) to authenticated;
revoke all on function public.push_notification() from public, anon, authenticated;
