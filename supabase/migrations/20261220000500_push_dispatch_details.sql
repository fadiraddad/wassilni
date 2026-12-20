-- The push function adds the store's name and area to a captain's new-task
-- alert, so it reads the order's store (service_role, server side only).
grant select on public.orders, public.stores, public.service_areas to service_role;
