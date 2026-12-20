-- Each store has its own list of sizes (a juice bar: صغير/وسط/كبير…, a restaurant:
-- ساندويش/وجبة/عائلي, sweets: ربع كيلو/نص كيلو/كيلو). A product picks from its store's list,
-- with its own price per size. product_sizes.size_code now holds the size's name.

create table if not exists public.store_sizes (
  id         uuid primary key default gen_random_uuid(),
  store_id   uuid not null references public.stores(id) on delete cascade,
  name       text not null check (length(btrim(name)) between 1 and 30),
  sort_order int not null default 0,
  created_at timestamptz not null default now(),
  unique (store_id, name)
);
create index if not exists store_sizes_store_idx on public.store_sizes(store_id, sort_order);

alter table public.store_sizes enable row level security;
drop policy if exists "store sizes readable" on public.store_sizes;
create policy "store sizes readable" on public.store_sizes for select using (true);
drop policy if exists "store sizes staff write" on public.store_sizes;
create policy "store sizes staff write" on public.store_sizes for all to authenticated
  using (public.has_perm('stores')) with check (public.has_perm('stores'));
grant select on public.store_sizes to anon, authenticated;
grant insert, update, delete on public.store_sizes to authenticated;

-- Sizes are no longer limited to S/M/L/XL/XXL.
alter table public.product_sizes drop constraint if exists product_sizes_size_code_check;
alter table public.product_sizes add constraint product_sizes_size_code_check
  check (length(btrim(size_code)) between 1 and 30);
alter table public.product_sizes add column if not exists sort_order int not null default 0;

-- Existing S/M/L/XL/XXL sizes become the juice-bar names, and each store that used them gets the list.
update public.product_sizes set
  sort_order = case size_code when 'S' then 1 when 'M' then 2 when 'L' then 3 when 'XL' then 4 when 'XXL' then 5 else sort_order end,
  size_code  = case size_code when 'S' then 'صغير' when 'M' then 'وسط' when 'L' then 'كبير'
                              when 'XL' then 'كبير جدًا' when 'XXL' then 'دبل' else size_code end;
insert into public.store_sizes (store_id, name, sort_order)
select distinct p.store_id, z.size_code, z.sort_order
from public.product_sizes z join public.products p on p.id = z.product_id
on conflict (store_id, name) do nothing;

-- Renaming, reordering or deleting a store size follows through to its products.
create or replace function public.store_sizes_follow()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    delete from public.product_sizes z using public.products p
     where p.id = z.product_id and p.store_id = old.store_id and z.size_code = old.name;
    return old;
  end if;
  if new.name is distinct from old.name or new.sort_order is distinct from old.sort_order then
    update public.product_sizes z set size_code = new.name, sort_order = new.sort_order
      from public.products p
     where p.id = z.product_id and p.store_id = new.store_id and z.size_code = old.name;
  end if;
  return new;
end $$;
drop trigger if exists store_sizes_follow on public.store_sizes;
create trigger store_sizes_follow after update or delete on public.store_sizes
  for each row execute function public.store_sizes_follow();

-- Saving a product's sizes: each must be one of its store's sizes; order follows the store list.
create or replace function public.admin_save_product_options(p_product_id uuid, p_sizes jsonb, p_addon_ids uuid[])
returns void language plpgsql security definer set search_path = public as $$
declare v_store uuid; s jsonb; v_sort int;
begin
  perform public.require_perm('stores');
  select store_id into v_store from public.products where id = p_product_id;
  if v_store is null then raise exception 'المنتج غير موجود'; end if;
  delete from public.product_sizes where product_id = p_product_id;
  for s in select * from jsonb_array_elements(coalesce(p_sizes, '[]')) loop
    if (s->>'price') is null or (s->>'price')::numeric < 0 then raise exception 'اكتب سعر الحجم %', s->>'code'; end if;
    select sort_order into v_sort from public.store_sizes where store_id = v_store and name = s->>'code';
    if not found then raise exception 'الحجم «%» مش من أحجام هالمتجر', s->>'code'; end if;
    insert into public.product_sizes(product_id, size_code, price, is_available, sort_order)
    values (p_product_id, s->>'code', (s->>'price')::numeric, coalesce((s->>'available')::boolean, true), v_sort);
  end loop;
  -- the menu shows "from" the smallest size price
  update public.products set price = (select min(price) from public.product_sizes where product_id = p_product_id)
   where id = p_product_id and exists (select 1 from public.product_sizes where product_id = p_product_id);
  if exists (select 1 from unnest(coalesce(p_addon_ids, '{}')) x
              where not exists (select 1 from public.store_addons a where a.id = x and a.store_id = v_store)) then
    raise exception 'إضافة من متجر ثاني';
  end if;
  delete from public.product_addons where product_id = p_product_id;
  insert into public.product_addons(product_id, addon_id)
  select p_product_id, x from unnest(coalesce(p_addon_ids, '{}')) x on conflict do nothing;
end $$;
revoke execute on function public.admin_save_product_options(uuid, jsonb, uuid[]) from public, anon;
grant execute on function public.admin_save_product_options(uuid, jsonb, uuid[]) to authenticated;
