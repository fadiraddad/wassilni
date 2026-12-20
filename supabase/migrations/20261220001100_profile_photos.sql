-- Profile photos: customers, captains and store owners set and change their own photo;
-- a store owner also sets the store's logo. Files: avatars/<user id>/<time>.jpg (public bucket).
-- profiles.avatar_url already exists and its owner may update it (the guard only blocks role/phone/…).

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', true, 2097152, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = true,
  file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "avatars readable" on storage.objects;
create policy "avatars readable" on storage.objects for select using (bucket_id = 'avatars');

drop policy if exists "avatars own insert" on storage.objects;
create policy "avatars own insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "avatars own update" on storage.objects;
create policy "avatars own update" on storage.objects for update to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "avatars own delete" on storage.objects;
create policy "avatars own delete" on storage.objects for delete to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);

-- Store owner (or admin): the store's logo shown to customers. Null removes it.
create or replace function public.store_set_logo(p_store_id uuid, p_url text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not (public.owns_store(p_store_id) or public.has_perm('stores')) then
    raise exception 'ليس لديك صلاحية لهذا الإجراء' using errcode = '42501';
  end if;
  if p_url is not null and p_url !~ '^https?://' then raise exception 'رابط الصورة غير صحيح'; end if;
  update public.stores set logo_url = p_url where id = p_store_id;
end $$;
revoke execute on function public.store_set_logo(uuid, text) from public, anon;
grant execute on function public.store_set_logo(uuid, text) to authenticated;
