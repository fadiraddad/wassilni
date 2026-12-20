-- Product photos: a public Storage bucket the admin uploads into.
-- Files live at product-images/<store id>/<random>.jpg and products.image_url holds the public address.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('product-images', 'product-images', true, 3145728, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = true,
  file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "product images readable" on storage.objects;
create policy "product images readable" on storage.objects
  for select using (bucket_id = 'product-images');

drop policy if exists "product images staff insert" on storage.objects;
create policy "product images staff insert" on storage.objects
  for insert to authenticated with check (bucket_id = 'product-images' and public.has_perm('stores'));

drop policy if exists "product images staff update" on storage.objects;
create policy "product images staff update" on storage.objects
  for update to authenticated using (bucket_id = 'product-images' and public.has_perm('stores'))
  with check (bucket_id = 'product-images' and public.has_perm('stores'));

drop policy if exists "product images staff delete" on storage.objects;
create policy "product images staff delete" on storage.objects
  for delete to authenticated using (bucket_id = 'product-images' and public.has_perm('stores'));
