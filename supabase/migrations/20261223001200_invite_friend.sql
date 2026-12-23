-- «ادعُ صاحبك» (invite a friend), item 8.
--  * Every customer has a personal invite code (made on first use).
--  * A new customer types a friend's code once, before their first order, and
--    gets the friend reward as a personal coupon.
--  * When that new customer's first order is delivered, the inviter gets the
--    inviter reward as a personal coupon and a notification.
--  * The admin sets both rewards freely: fixed amount, percent (with a cap) or
--    free delivery, minimum order and how many days the gift lasts. Paid by the
--    platform, like platform coupons.
--  * Personal coupons are ordinary coupons with owner_id: only that customer can
--    use them, they don't need the global coupons switch, and the admin coupon
--    list leaves them out.

-- ---------- program settings (one row) ----------
create table if not exists public.referral_program (
  id                 boolean primary key default true check (id),
  enabled            boolean not null default false,
  friend_kind        text not null default 'amount' check (friend_kind in ('percent','amount','free_delivery')),
  friend_value       numeric(10,2) not null default 10 check (friend_value >= 0),
  friend_max         numeric(10,2) check (friend_max is null or friend_max > 0),
  friend_min_order   numeric(10,2) not null default 0 check (friend_min_order >= 0),
  inviter_kind       text not null default 'amount' check (inviter_kind in ('percent','amount','free_delivery')),
  inviter_value      numeric(10,2) not null default 10 check (inviter_value >= 0),
  inviter_max        numeric(10,2) check (inviter_max is null or inviter_max > 0),
  inviter_min_order  numeric(10,2) not null default 0 check (inviter_min_order >= 0),
  valid_days         int not null default 30 check (valid_days between 1 and 365),
  check (friend_kind = 'free_delivery' or friend_value > 0),
  check (inviter_kind = 'free_delivery' or inviter_value > 0),
  check (friend_kind <> 'percent' or friend_value <= 100),
  check (inviter_kind <> 'percent' or inviter_value <= 100)
);
insert into public.referral_program(id) values (true) on conflict do nothing;
alter table public.referral_program enable row level security;
drop policy if exists referral_program_read on public.referral_program;
create policy referral_program_read on public.referral_program for select using (true);
drop policy if exists referral_program_admin on public.referral_program;
create policy referral_program_admin on public.referral_program for update
  using (public.has_perm('offers')) with check (public.has_perm('offers'));
grant select on public.referral_program to anon, authenticated;
grant update on public.referral_program to authenticated;

-- ---------- personal coupons ----------
alter table public.coupons add column if not exists owner_id uuid references public.profiles(id) on delete cascade;
create index if not exists coupons_owner on public.coupons(owner_id) where owner_id is not null;
drop policy if exists coupons_owner_read on public.coupons;
create policy coupons_owner_read on public.coupons for select using (owner_id = auth.uid());

-- ---------- codes and who invited whom ----------
alter table public.profiles add column if not exists referral_code text unique
  check (referral_code is null or referral_code ~ '^[A-Z0-9]{6}$');

create table if not exists public.referrals (
  invitee_id         uuid primary key references public.profiles(id) on delete cascade,
  inviter_id         uuid not null references public.profiles(id) on delete cascade,
  invitee_coupon_id  uuid references public.coupons(id) on delete set null,
  inviter_coupon_id  uuid references public.coupons(id) on delete set null,
  created_at         timestamptz not null default now(),
  rewarded_at        timestamptz,
  check (invitee_id <> inviter_id)
);
create index if not exists referrals_inviter on public.referrals(inviter_id);
alter table public.referrals enable row level security;
drop policy if exists referrals_read on public.referrals;
create policy referrals_read on public.referrals for select
  using (inviter_id = auth.uid() or invitee_id = auth.uid() or public.has_perm('offers'));
grant select on public.referrals to authenticated;

-- random letters and digits without look-alikes (0/O, 1/I)
create or replace function public.random_code(p_len int)
returns text language sql volatile as $$
  select string_agg(substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789', 1 + floor(random() * 32)::int, 1), '')
    from generate_series(1, p_len);
$$;

-- A personal gift coupon for one customer.
create or replace function public.issue_personal_coupon(
  p_owner uuid, p_title text, p_kind text, p_value numeric, p_max numeric, p_min numeric, p_days int, p_first_order boolean)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid; v_code text;
begin
  loop
    v_code := 'GIFT-' || public.random_code(6);
    exit when not exists (select 1 from public.coupons where code = v_code);
  end loop;
  insert into public.coupons(code, title, kind, value, max_discount, min_order, new_customers_only,
                             max_uses, per_customer_limit, funded_by, ends_at, owner_id)
  values (v_code, p_title, p_kind, case when p_kind = 'free_delivery' then 0 else p_value end,
          case when p_kind = 'percent' then p_max end, p_min, p_first_order, 1, 1, 'platform',
          now() + make_interval(days => p_days), p_owner)
  returning id into v_id;
  return v_id;
end $$;

-- The caller's code (made the first time), stats and gift coupons.
create or replace function public.my_referral()
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_code text; v_me uuid := auth.uid();
begin
  perform public.require_role(array['customer']);
  select referral_code into v_code from public.profiles where id = v_me;
  while v_code is null loop
    begin
      update public.profiles set referral_code = public.random_code(6) where id = v_me returning referral_code into v_code;
    exception when unique_violation then v_code := null;
    end;
  end loop;
  return jsonb_build_object(
    'code', v_code,
    'invited', (select count(*) from public.referrals where inviter_id = v_me),
    'rewarded', (select count(*) from public.referrals where inviter_id = v_me and rewarded_at is not null),
    'invited_by_someone', exists (select 1 from public.referrals where invitee_id = v_me),
    'can_redeem', not exists (select 1 from public.referrals where invitee_id = v_me)
                  and not exists (select 1 from public.orders where customer_id = v_me and kind = 'store_order'
                                    and status not in ('cancelled','rejected')),
    'coupons', coalesce((select jsonb_agg(jsonb_build_object(
        'code', c.code, 'title', c.title, 'kind', c.kind, 'value', c.value, 'max_discount', c.max_discount,
        'min_order', c.min_order, 'ends_at', c.ends_at,
        'used', exists (select 1 from public.orders o where o.coupon_id = c.id and o.status not in ('cancelled','rejected')))
        order by c.created_at desc)
      from public.coupons c where c.owner_id = v_me), '[]'::jsonb));
end $$;

-- A new customer enters a friend's code.
create or replace function public.redeem_referral(p_code text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  p public.referral_program;
  v_me uuid := auth.uid();
  v_inviter uuid;
  v_coupon uuid;
begin
  perform public.require_role(array['customer']);
  select * into p from public.referral_program where id;
  if not p.enabled then raise exception 'دعوة الأصحاب غير متاحة حاليًا'; end if;
  select id into v_inviter from public.profiles where referral_code = upper(trim(p_code));
  if v_inviter is null then raise exception 'الكود غير صحيح'; end if;
  if v_inviter = v_me then raise exception 'ما بتقدر تستعمل كودك'; end if;
  if exists (select 1 from public.referrals where invitee_id = v_me) then
    raise exception 'استعملت كود صاحب من قبل';
  end if;
  if exists (select 1 from public.orders where customer_id = v_me and kind = 'store_order'
               and status not in ('cancelled','rejected')) then
    raise exception 'كود الصاحب للزبائن الجدد قبل أول طلب';
  end if;
  v_coupon := public.issue_personal_coupon(v_me, 'هدية من صاحبك', p.friend_kind, p.friend_value, p.friend_max,
                                           p.friend_min_order, p.valid_days, true);
  insert into public.referrals(invitee_id, inviter_id, invitee_coupon_id) values (v_me, v_inviter, v_coupon);
  return (select jsonb_build_object('code', code) from public.coupons where id = v_coupon);
end $$;

-- The inviter's reward when the friend's first order is delivered.
create or replace function public.tg_orders_referral_reward()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  r public.referrals;
  p public.referral_program;
  v_coupon uuid;
  v_code text;
begin
  if new.status <> 'delivered' or old.status = 'delivered' or new.kind <> 'store_order' or new.customer_id is null then
    return new;
  end if;
  select * into r from public.referrals where invitee_id = new.customer_id and rewarded_at is null for update;
  if r.invitee_id is null then return new; end if;
  select * into p from public.referral_program where id;
  if not p.enabled then return new; end if;
  v_coupon := public.issue_personal_coupon(r.inviter_id, 'هدية دعوة صاحبك', p.inviter_kind, p.inviter_value,
                                           p.inviter_max, p.inviter_min_order, p.valid_days, false);
  update public.referrals set rewarded_at = now(), inviter_coupon_id = v_coupon where invitee_id = r.invitee_id;
  select code into v_code from public.coupons where id = v_coupon;
  perform public.notify_user(r.inviter_id, 'صاحبك عمل أول طلب، وإلك هدية!',
    'استعمل الكود ' || v_code || ' على طلبك الجاي',
    jsonb_build_object('type', 'referral_reward', 'code', v_code));
  return new;
end $$;
drop trigger if exists orders_referral_reward on public.orders;
create trigger orders_referral_reward after update of status on public.orders
  for each row execute function public.tg_orders_referral_reward();

insert into public.notification_texts(pattern, he, en) values
  ('صاحبك عمل أول طلب، وإلك هدية!', 'החבר שלך ביצע הזמנה ראשונה, ומחכה לך מתנה!', 'Your friend placed their first order, and you get a gift!'),
  ('استعمل الكود {0} على طلبك الجاي', 'השתמש בקוד {0} בהזמנה הבאה שלך', 'Use the code {0} on your next order')
on conflict (pattern) do update set he = excluded.he, en = excluded.en;

-- ---------- coupon check: personal coupons ----------
create or replace function public.coupon_quote(
  p_code text, p_store_id uuid, p_products numeric, p_fee numeric, p_customer uuid default auth.uid())
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  c      public.coupons;
  v_used int;
  v_disc numeric;
begin
  select * into c from public.coupons where code = upper(trim(p_code));
  if c.id is null or not c.is_active or (c.owner_id is not null and c.owner_id is distinct from p_customer) then
    return jsonb_build_object('ok', false, 'message', 'الكود غير صحيح');
  end if;
  -- personal gifts work even when the admin turns general coupons off
  if c.owner_id is null and not (select coupons_enabled from public.platform_settings where id) then
    return jsonb_build_object('ok', false, 'message', 'الكوبونات غير متاحة حاليًا');
  end if;
  if (c.starts_at is not null and c.starts_at > now()) or (c.ends_at is not null and c.ends_at < now()) then
    return jsonb_build_object('ok', false, 'message', 'الكود منتهي أو لم يبدأ بعد');
  end if;
  if c.store_id is not null and c.store_id <> p_store_id then
    return jsonb_build_object('ok', false, 'message', 'الكود خاص بمتجر آخر');
  end if;
  if p_products < c.min_order then
    return jsonb_build_object('ok', false, 'message', 'الكود لطلبات من ' || c.min_order || ' ₪ وأكثر');
  end if;
  if c.max_uses is not null and (select count(*) from public.orders
       where coupon_id = c.id and status not in ('cancelled','rejected')) >= c.max_uses then
    return jsonb_build_object('ok', false, 'message', 'انتهت الكمية المتاحة لهذا الكود');
  end if;
  if p_customer is not null then
    select count(*) into v_used from public.orders
     where coupon_id = c.id and customer_id = p_customer and status not in ('cancelled','rejected');
    if v_used >= c.per_customer_limit then
      return jsonb_build_object('ok', false, 'message', 'استخدمت هذا الكود من قبل');
    end if;
    if c.new_customers_only and exists (select 1 from public.orders
         where customer_id = p_customer and kind = 'store_order' and status not in ('cancelled','rejected')) then
      return jsonb_build_object('ok', false, 'message', 'الكود للطلب الأول فقط');
    end if;
  end if;
  v_disc := case c.kind
    when 'percent' then round(p_products * c.value / 100, 2)
    when 'amount' then least(c.value, p_products)
    else greatest(p_fee, 0) end;
  if c.max_discount is not null and c.kind <> 'free_delivery' then v_disc := least(v_disc, c.max_discount); end if;
  if v_disc <= 0 then
    return jsonb_build_object('ok', false, 'message',
      case when c.kind = 'free_delivery' then 'التوصيل مجاني أصلًا لهذا الطلب' else 'الكود لا يعطي خصمًا على هذا الطلب' end);
  end if;
  return jsonb_build_object('ok', true, 'coupon_id', c.id, 'code', c.code, 'kind', c.kind, 'discount', v_disc,
                            'funded_by', c.funded_by, 'title', c.title);
end $$;

revoke execute on function public.coupon_quote(text, uuid, numeric, numeric, uuid) from public, anon, authenticated;
revoke execute on function public.random_code(int) from public, anon, authenticated;
revoke execute on function public.issue_personal_coupon(uuid, text, text, numeric, numeric, numeric, int, boolean) from public, anon, authenticated;
revoke execute on function public.tg_orders_referral_reward() from public, anon, authenticated;
revoke execute on function public.my_referral() from public, anon;
grant execute on function public.my_referral() to authenticated;
revoke execute on function public.redeem_referral(text) from public, anon;
grant execute on function public.redeem_referral(text) to authenticated;
