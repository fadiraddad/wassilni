-- Phone numbers: Bartaa has Palestinian (059x Jawwal, 056x Ooredoo → +970) and
-- Israeli (050/052/053/054/055/058 → +972) mobile lines. Earlier every local
-- 05… number was treated as +970, so an Israeli line invited by the admin would
-- never match the account made when that person signs in.

create or replace function public.normalize_phone(p text)
returns text language plpgsql immutable as $$
declare v text := regexp_replace(coalesce(p, ''), '[^0-9+]', '', 'g');
begin
  if v = '' then return ''; end if;
  if left(v, 2) = '00' then v := '+' || substr(v, 3); end if;
  if left(v, 1) = '+' then return v; end if;
  if left(v, 3) in ('970', '972') then return '+' || v; end if;
  if left(v, 1) = '0' then v := substr(v, 2); end if;
  if left(v, 2) in ('59', '56') then return '+970' || v; end if;
  if left(v, 1) = '5' then return '+972' || v; end if;
  return '+' || v;
end $$;

-- Fix invites saved with the old rule (+9705x that is really an Israeli line).
update public.staff_invites i set phone = '+972' || substr(i.phone, 5)
 where i.used_by is null and i.phone ~ '^\+9705[0-58]'
   and not exists (select 1 from public.staff_invites j where j.phone = '+972' || substr(i.phone, 5));

create or replace function public.admin_set_staff(p_phone text, p_full_name text, p_permissions text[])
returns text language plpgsql security definer set search_path = public as $$
declare
  v_phone text := public.normalize_phone(p_phone);
  v_perms text[] := coalesce(p_permissions, '{}');
  v_prof  public.profiles;
begin
  if not public.is_manager() then
    raise exception 'إدارة الموظفين من صلاحية المدير فقط' using errcode = '42501';
  end if;
  if exists (select 1 from unnest(v_perms) p
             where p not in ('orders','stores','couriers','offers','complaints','finance','settings')) then
    raise exception 'صلاحية غير معروفة';
  end if;
  if v_phone = '' then raise exception 'رقم الهاتف مطلوب'; end if;
  select * into v_prof from public.profiles where phone = v_phone;
  if v_prof.id is not null then
    if v_prof.role in ('store_owner','courier','admin') then
      raise exception 'هذا الرقم مسجل بدور آخر';
    end if;
    update public.profiles set role = 'staff', permissions = v_perms,
           full_name = coalesce(nullif(trim(p_full_name), ''), full_name)
     where id = v_prof.id;
    perform public.audit('set_staff', 'profile', v_prof.id, jsonb_build_object('permissions', v_perms));
    return 'updated';
  end if;
  insert into public.staff_invites(phone, role, full_name, permissions, created_by)
  values (v_phone, 'staff', coalesce(trim(p_full_name), ''), v_perms, auth.uid())
  on conflict (phone) do update set role = 'staff', full_name = excluded.full_name,
                                    permissions = excluded.permissions, used_by = null, used_at = null;
  perform public.audit('invite_staff', 'staff_invite', null, jsonb_build_object('phone', v_phone, 'permissions', v_perms));
  return 'invited';
end $$;

