-- Rating: whoever placed the order can rate it. It was limited to the «customer»
-- role, so the manager testing the customer app got «ليس لديك صلاحية لهذا الإجراء».
create or replace function public.rate_order(p_order_id uuid, p_courier_stars int, p_store_stars int default null,
                                             p_comment text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v public.orders;
begin
  select * into v from public.orders where id = p_order_id and customer_id = auth.uid();
  if v.id is null or v.status <> 'delivered' then raise exception 'يمكن التقييم بعد التسليم فقط'; end if;
  insert into public.ratings(order_id, customer_id, courier_id, store_id, courier_stars, store_stars, comment)
  values (v.id, auth.uid(), v.courier_id, v.store_id, p_courier_stars, p_store_stars, nullif(trim(p_comment), ''));
  if p_courier_stars is not null and v.courier_id is not null then
    update public.courier_profiles c set
      rating_avg = round((c.rating_avg * c.rating_count + p_courier_stars) / (c.rating_count + 1), 2),
      rating_count = c.rating_count + 1
    where c.user_id = v.courier_id;
  end if;
  if p_store_stars is not null and v.store_id is not null then
    update public.stores st set
      rating_avg = round((st.rating_avg * st.rating_count + p_store_stars) / (st.rating_count + 1), 2),
      rating_count = st.rating_count + 1
    where st.id = v.store_id;
  end if;
end $$;
