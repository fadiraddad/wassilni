-- Captains send photos of their driving licence (front and back) and ID card from the app.
-- The admin team sees them in «الكباتن», approves (licence number/expiry/ID number are copied
-- to the captain's profile) or rejects with a reason. The captain is notified either way.
-- Files: courier-docs/<captain id>/<time>-<kind>.jpg in a PRIVATE bucket (signed links only).

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('courier-docs', 'courier-docs', false, 8388608, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = false,
  file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "courier docs own or team read" on storage.objects;
create policy "courier docs own or team read" on storage.objects for select to authenticated
  using (bucket_id = 'courier-docs'
         and ((storage.foldername(name))[1] = auth.uid()::text or public.has_perm('couriers')));

drop policy if exists "courier docs own insert" on storage.objects;
create policy "courier docs own insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'courier-docs' and (storage.foldername(name))[1] = auth.uid()::text
              and exists (select 1 from public.courier_profiles c where c.user_id = auth.uid()));

-- One row per sending. The newest row is the captain's current state.
create table if not exists public.courier_documents (
  id              uuid primary key default gen_random_uuid(),
  courier_id      uuid not null references public.courier_profiles(user_id) on delete cascade,
  license_front   text not null,
  license_back    text,
  id_card         text not null,
  license_number  text,
  license_expiry  date not null,
  national_id     text,
  status          text not null default 'pending' check (status in ('pending','approved','rejected')),
  reject_reason   text,
  reviewed_by     uuid references public.profiles(id),
  reviewed_at     timestamptz,
  created_at      timestamptz not null default now()
);
create index if not exists courier_documents_courier on public.courier_documents(courier_id, created_at desc);
create index if not exists courier_documents_pending on public.courier_documents(created_at) where status = 'pending';

alter table public.courier_documents enable row level security;
drop policy if exists courier_documents_own on public.courier_documents;
create policy courier_documents_own on public.courier_documents for select using (courier_id = auth.uid());
drop policy if exists courier_documents_team on public.courier_documents;
create policy courier_documents_team on public.courier_documents for select using (public.has_perm('couriers'));
grant select on public.courier_documents to authenticated;

alter table public.admin_alerts drop constraint if exists admin_alerts_type_check;
alter table public.admin_alerts add constraint admin_alerts_type_check check (type in (
  'store_no_response','store_rejected','no_courier','store_delay',
  'oversized_parcel','courier_issue','customer_cancelled','complaint',
  'license_expired','change_request_expired','new_product','new_offer',
  'store_no_owner','courier_documents'));

-- Captain: send the photos (paths inside his own folder) and the licence details.
create or replace function public.courier_submit_documents(
  p_license_front text, p_license_back text, p_id_card text,
  p_license_number text, p_license_expiry date, p_national_id text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid; v_name text; v_prefix text := auth.uid()::text || '/';
begin
  if not exists (select 1 from public.courier_profiles where user_id = auth.uid()) then
    raise exception 'هذا الحساب ليس حساب كابتن';
  end if;
  if coalesce(p_license_front, '') = '' or coalesce(p_id_card, '') = '' then
    raise exception 'صوّر الرخصة والهوية';
  end if;
  if left(p_license_front, length(v_prefix)) <> v_prefix or left(p_id_card, length(v_prefix)) <> v_prefix
     or (coalesce(p_license_back, '') <> '' and left(p_license_back, length(v_prefix)) <> v_prefix) then
    raise exception 'صور غير صالحة';
  end if;
  if p_license_expiry is null or p_license_expiry <= current_date then
    raise exception 'تاريخ انتهاء الرخصة لازم يكون بالمستقبل';
  end if;
  -- an older request still waiting is replaced by this one
  update public.courier_documents set status = 'rejected', reject_reason = 'أرسل صورًا أحدث',
         reviewed_at = now()
   where courier_id = auth.uid() and status = 'pending';
  insert into public.courier_documents(courier_id, license_front, license_back, id_card,
                                       license_number, license_expiry, national_id)
  values (auth.uid(), p_license_front, nullif(p_license_back, ''), p_id_card,
          nullif(trim(coalesce(p_license_number, '')), ''), p_license_expiry,
          nullif(trim(coalesce(p_national_id, '')), ''))
  returning id into v_id;
  update public.courier_profiles set documents_status = 'pending' where user_id = auth.uid();
  select full_name into v_name from public.profiles where id = auth.uid();
  perform public.raise_alert('courier_documents',
    'الكابتن ' || coalesce(v_name, '') || ' أرسل صور الرخصة والهوية للمراجعة', null, null, auth.uid());
  return v_id;
end $$;

-- Admin team: approve or reject. Approving copies the details to the captain's profile, and
-- lifts a suspension that was only for an expired licence.
create or replace function public.admin_review_courier_documents(p_id uuid, p_approve boolean, p_reason text default null)
returns void language plpgsql security definer set search_path = public as $$
declare d public.courier_documents;
begin
  if not public.has_perm('couriers') then raise exception 'غير مصرح'; end if;
  select * into d from public.courier_documents where id = p_id for update;
  if d.id is null then raise exception 'الطلب غير موجود'; end if;
  if d.status <> 'pending' then raise exception 'تمت مراجعة هذا الطلب سابقًا'; end if;
  if not p_approve and coalesce(trim(p_reason), '') = '' then raise exception 'اكتب سبب الرفض للكابتن'; end if;

  update public.courier_documents
     set status = case when p_approve then 'approved' else 'rejected' end,
         reject_reason = case when p_approve then null else trim(p_reason) end,
         reviewed_by = auth.uid(), reviewed_at = now()
   where id = p_id;

  if p_approve then
    update public.courier_profiles
       set documents_status = 'approved',
           license_expiry = d.license_expiry,
           license_number = coalesce(d.license_number, license_number),
           national_id = coalesce(d.national_id, national_id),
           is_suspended = case when is_suspended and suspension_reason = 'انتهت رخصة القيادة' then false else is_suspended end,
           suspension_reason = case when is_suspended and suspension_reason = 'انتهت رخصة القيادة' then null else suspension_reason end
     where user_id = d.courier_id;
    perform public.notify_user(d.courier_id, 'تم اعتماد أوراقك',
      'راجعت الإدارة الرخصة والهوية واعتمدتها', '{"type":"documents"}');
  else
    update public.courier_profiles set documents_status = 'rejected' where user_id = d.courier_id;
    perform public.notify_user(d.courier_id, 'أوراقك بحاجة لتعديل',
      'السبب: ' || trim(p_reason) || '. صوّرها من جديد من «حسابي».', '{"type":"documents"}');
  end if;
  update public.admin_alerts set status = 'resolved', resolved_by = auth.uid(), resolved_at = now(),
         resolution_note = case when p_approve then 'اعتُمدت' else 'رُفضت' end
   where type = 'courier_documents' and courier_id = d.courier_id and status = 'open';
  perform public.audit(case when p_approve then 'approve_documents' else 'reject_documents' end,
                       'courier', d.courier_id, jsonb_build_object('documents_id', p_id));
end $$;

revoke execute on function public.courier_submit_documents(text, text, text, text, date, text) from public, anon;
grant execute on function public.courier_submit_documents(text, text, text, text, date, text) to authenticated;
revoke execute on function public.admin_review_courier_documents(uuid, boolean, text) from public, anon;
grant execute on function public.admin_review_courier_documents(uuid, boolean, text) to authenticated;

-- Hebrew/English versions of the captain's notifications, for an account saved in another language.
insert into public.notification_texts(pattern, he, en) values
  ('تم اعتماد أوراقك', 'המסמכים שלך אושרו', 'Your documents were approved'),
  ('راجعت الإدارة الرخصة والهوية واعتمدتها', 'הצוות בדק ואישר את הרישיון ותעודת הזהות', 'The team checked and approved your licence and ID'),
  ('أوراقك بحاجة لتعديل', 'המסמכים שלך דורשים תיקון', 'Your documents need fixing'),
  ('السبب: {0}. صوّرها من جديد من «حسابي».', 'הסיבה: {0}. צלם אותם שוב מ«החשבון שלי».', 'Reason: {0}. Take the photos again from «My account».')
on conflict (pattern) do nothing;
