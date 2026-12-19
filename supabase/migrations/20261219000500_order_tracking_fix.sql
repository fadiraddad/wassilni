-- Fix: «تتبع الطلب» failed with 'record "c" is not assigned yet' while no captain
-- had accepted the order (a record variable was read before anything was stored in it).
create or replace function public.get_order_tracking(p_order_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v public.orders; has_c boolean := false;
  c_name text; c_vehicle text; c_lat double precision; c_lng double precision; c_rating numeric;
begin
  select * into v from public.orders where id = p_order_id
    and (customer_id = auth.uid() or public.is_admin());
  if v.id is null then raise exception 'الطلب غير موجود'; end if;
  if v.courier_id is not null and v.status not in ('delivered','cancelled','rejected') then
    select p.full_name, cp.vehicle_type, cp.current_lat, cp.current_lng, cp.rating_avg
      into c_name, c_vehicle, c_lat, c_lng, c_rating from public.profiles p join public.courier_profiles cp on cp.user_id = p.id
     where p.id = v.courier_id;
    has_c := found;
  end if;
  return jsonb_build_object(
    'order_id', v.id, 'status', v.status, 'expected_ready_at', v.expected_ready_at,
    'courier', case when has_c then jsonb_build_object(
       'name', c_name, 'vehicle_type', c_vehicle, 'rating', c_rating,
       'lat', case when v.status = 'picked_up' then c_lat end,
       'lng', case when v.status = 'picked_up' then c_lng end) end,
    'pending_change', (select jsonb_build_object('id', r.id, 'description', r.description,
                         'new_total', r.new_total, 'expires_at', r.expires_at)
                       from public.order_change_requests r
                       where r.order_id = v.id and r.status = 'pending' limit 1));
end $$;

