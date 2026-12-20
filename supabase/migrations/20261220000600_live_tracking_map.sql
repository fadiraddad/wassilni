-- Live map on the customer's «تتبع الطلب»: where the captain is (from the
-- moment he takes the task until delivery), where the order is picked up and
-- where it goes. The captain's position is shown only while it is fresh.
create or replace function public.get_order_tracking(p_order_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v public.orders; has_c boolean := false; p_lat double precision; p_lng double precision;
  c_name text; c_vehicle text; c_lat double precision; c_lng double precision; c_rating numeric; c_at timestamptz;
begin
  select * into v from public.orders where id = p_order_id
    and (customer_id = auth.uid() or public.is_admin());
  if v.id is null then raise exception 'الطلب غير موجود'; end if;
  if v.courier_id is not null and v.status not in ('delivered','cancelled','rejected') then
    select p.full_name, cp.vehicle_type, cp.current_lat, cp.current_lng, cp.rating_avg, cp.last_location_at
      into c_name, c_vehicle, c_lat, c_lng, c_rating, c_at
      from public.profiles p join public.courier_profiles cp on cp.user_id = p.id
     where p.id = v.courier_id;
    has_c := found;
  end if;
  select coalesce(v.pickup_lat, s.latitude), coalesce(v.pickup_lng, s.longitude) into p_lat, p_lng
    from (select 1) x left join public.stores s on s.id = v.store_id;
  if c_at is null or c_at < now() - interval '3 minutes' then
    c_lat := null; c_lng := null;
  end if;
  return jsonb_build_object(
    'order_id', v.id, 'status', v.status, 'expected_ready_at', v.expected_ready_at,
    'pickup', case when p_lat is not null then jsonb_build_object('lat', p_lat, 'lng', p_lng) end,
    'dropoff', case when v.dropoff_lat is not null then jsonb_build_object('lat', v.dropoff_lat, 'lng', v.dropoff_lng) end,
    'courier', case when has_c then jsonb_build_object(
       'name', c_name, 'vehicle_type', c_vehicle, 'rating', c_rating,
       'lat', c_lat, 'lng', c_lng, 'located_at', c_at) end,
    'pending_change', (select jsonb_build_object('id', r.id, 'description', r.description,
                         'new_total', r.new_total, 'expires_at', r.expires_at)
                       from public.order_change_requests r
                       where r.order_id = v.id and r.status = 'pending' limit 1));
end $$;
