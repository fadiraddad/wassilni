-- Admin team can wipe a captain's licence and ID photos (for a captain who stopped working and
-- asked for his details to be removed). Only for a captain who is suspended or not approved, so an
-- active captain is never left without a checked licence.
-- The app removes the files themselves through Storage (folder courier-docs/<captain id>/),
-- then this function removes the rows and the licence/ID details on the profile.

drop policy if exists "courier docs team delete" on storage.objects;
create policy "courier docs team delete" on storage.objects for delete to authenticated
  using (bucket_id = 'courier-docs' and public.has_perm('couriers'));

create or replace function public.admin_delete_courier_documents(p_courier uuid)
returns integer language plpgsql security definer set search_path = public as $$
declare c public.courier_profiles; v_count integer;
begin
  if not public.has_perm('couriers') then raise exception 'غير مصرح'; end if;
  select * into c from public.courier_profiles where user_id = p_courier for update;
  if c.user_id is null then raise exception 'الكابتن غير موجود'; end if;
  if c.is_approved and not c.is_suspended then
    raise exception 'وقّف الكابتن أول، وبعدين احذف صوره';
  end if;
  delete from public.courier_documents where courier_id = p_courier;
  get diagnostics v_count = row_count;
  update public.courier_profiles
     set license_number = null, national_id = null, documents_status = 'pending'
   where user_id = p_courier;
  update public.admin_alerts set status = 'resolved', resolved_by = auth.uid(), resolved_at = now(),
         resolution_note = 'انحذفت الصور'
   where type = 'courier_documents' and courier_id = p_courier and status = 'open';
  perform public.audit('delete_documents', 'courier', p_courier, jsonb_build_object('sendings', v_count));
  return v_count;
end $$;

revoke execute on function public.admin_delete_courier_documents(uuid) from public, anon;
grant execute on function public.admin_delete_courier_documents(uuid) to authenticated;
