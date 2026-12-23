-- Fix: the store app showed orders without their products.
-- order_items_read checked the order through public.orders, but a store owner
-- may not read public.orders (only the store_orders view), so the check was
-- always false for stores. The check now runs in a security-definer helper.

create or replace function public.can_read_order(p_order_id uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.orders o
                 where o.id = p_order_id
                   and (o.customer_id = auth.uid() or o.courier_id = auth.uid() or public.owns_store(o.store_id)))
$$;
revoke all on function public.can_read_order(uuid) from public;
grant execute on function public.can_read_order(uuid) to authenticated;

drop policy if exists order_items_read on public.order_items;
create policy order_items_read on public.order_items for select using (
  public.can_read_order(order_id) or public.is_admin());
