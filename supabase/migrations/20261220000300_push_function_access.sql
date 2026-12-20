-- The «push» Edge Function reads notifications and phone addresses with the
-- service_role key, and forgets addresses Firebase no longer knows.
grant usage on schema public to service_role;
grant select on public.notifications to service_role;
grant select, delete on public.device_tokens to service_role;
