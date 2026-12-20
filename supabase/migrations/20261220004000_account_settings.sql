-- Customer «الإعدادات»: change phone number, name and email, offers notifications, delete account.

alter table public.profiles
  add column if not exists email        text check (email is null or email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  add column if not exists notify_offers boolean not null default true,
  add column if not exists deleted_at   timestamptz;

-- Same guard as before, but our own account functions below may change the phone and is_active.
create or replace function public.tg_guard_profile()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_manager()
     and coalesce(current_setting('wassilni.self_service', true), '') <> 'on' then
    if new.role is distinct from old.role or new.is_active is distinct from old.is_active
       or new.phone is distinct from old.phone or new.permissions is distinct from old.permissions
       or new.deleted_at is distinct from old.deleted_at then
      raise exception 'لا يمكنك تعديل هذا الحقل' using errcode = '42501';
    end if;
  end if;
  return new;
end $$;

-- After the app confirms a new number with an SMS code (Supabase Auth phone change),
-- copy it to the profile.
create or replace function public.sync_my_phone()
returns text language plpgsql security definer set search_path = public as $$
declare v_phone text;
begin
  if auth.uid() is null then raise exception 'يجب تسجيل الدخول أولاً' using errcode = '42501'; end if;
  select phone into v_phone from auth.users where id = auth.uid();
  if v_phone is null or v_phone = '' then raise exception 'ما في رقم مؤكد'; end if;
  if left(v_phone, 1) <> '+' then v_phone := '+' || v_phone; end if;
  if exists (select 1 from public.profiles where phone = v_phone and id <> auth.uid()) then
    raise exception 'هذا الرقم مستعمل بحساب ثاني';
  end if;
  perform set_config('wassilni.self_service', 'on', true);
  update public.profiles set phone = v_phone where id = auth.uid();
  return v_phone;
end $$;

-- Customer deletes their account: personal details are removed and the number is freed.
-- Past orders stay (anonymous) for the stores' and the platform's accounts.
create or replace function public.delete_my_account()
returns void language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'يجب تسجيل الدخول أولاً' using errcode = '42501'; end if;
  if (select role from public.profiles where id = v_uid) <> 'customer' then
    raise exception 'حذف الحساب من التطبيق للزبائن بس. تواصل مع الإدارة.';
  end if;
  if exists (select 1 from public.orders where customer_id = v_uid and status not in ('delivered','cancelled','rejected')) then
    raise exception 'عندك طلب لسا ما خلص. احذف الحساب بعد ما يوصل.';
  end if;
  delete from public.addresses where customer_id = v_uid;
  delete from public.device_tokens where user_id = v_uid;
  perform set_config('wassilni.self_service', 'on', true);
  update public.profiles
     set full_name = 'حساب محذوف', phone = null, email = null, avatar_url = null,
         notify_offers = false, is_active = false, deleted_at = now()
   where id = v_uid;
  -- free the number so it can sign up again as a new account
  begin
    update auth.users set phone = null, email = null, raw_user_meta_data = '{}' where id = v_uid;
  exception when insufficient_privilege then
    raise warning 'auth user % kept (no privilege)', v_uid;
  end;
end $$;

revoke execute on function public.sync_my_phone(), public.delete_my_account() from public, anon;
grant execute on function public.sync_my_phone(), public.delete_my_account() to authenticated;
