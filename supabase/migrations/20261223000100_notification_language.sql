-- Customer notifications in the customer's language (ar / he / en).
--  * profiles.language: set by the customer app (set_my_language) when the
--    customer picks a language. Everyone else stays 'ar'.
--  * notification_texts: Arabic patterns with {0}, {1}… and their Hebrew and
--    English text. Only customer notifications are listed, so store, captain
--    and admin notifications never change.
--  * A trigger translates title and body as the row is saved; the type, the
--    sound and the order id in data are untouched, so push and the apps work
--    exactly as before. No match → the Arabic text is kept.
--  * Which notifications the customer gets does not change (see DECISIONS:
--    «الكابتن استلم طلبك», «الكابتن اقترب», parcel delivered, plus cancel /
--    price / change / store opened).

alter table public.profiles add column if not exists language text not null default 'ar'
  check (language in ('ar','he','en'));

create or replace function public.set_my_language(p_lang text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'يجب تسجيل الدخول أولاً'; end if;
  if p_lang not in ('ar','he','en') then raise exception 'لغة غير معروفة'; end if;
  update public.profiles set language = p_lang where id = auth.uid();
end $$;
revoke execute on function public.set_my_language(text) from public, anon;
grant execute on function public.set_my_language(text) to authenticated;

create table if not exists public.notification_texts (
  pattern text primary key,
  he      text not null,
  en      text not null
);
alter table public.notification_texts enable row level security;
drop policy if exists notification_texts_admin on public.notification_texts;
create policy notification_texts_admin on public.notification_texts for all
  using (public.has_perm('settings')) with check (public.has_perm('settings'));

insert into public.notification_texts(pattern, he, en) values
  -- titles
  ('الكابتن اقترب من موقعك', 'השליח קרוב אליך', 'The captain is close to you'),
  ('الكابتن استلم طلبك', 'השליח אסף את ההזמנה שלך', 'The captain picked up your order'),
  ('تم تسليم الطرد', 'החבילה נמסרה', 'Parcel delivered'),
  ('تم إلغاء طلبك', 'ההזמנה שלך בוטלה', 'Your order was cancelled'),
  ('تم تحديد سعر التوصيل', 'מחיר המשלוח נקבע', 'Delivery price set'),
  ('تعديل مقترح على طلبك', 'הצעת שינוי בהזמנה שלך', 'A suggested change to your order'),
  ('المتجر الذي اخترته أصبح مفتوحًا!', 'החנות שבחרת נפתחה!', 'The store you picked is open now!'),
  -- bodies
  ('جهّز حالك، طلبك رقم {0} صار قريب', 'תתכונן, ההזמנה שלך מס׳ {0} כבר קרובה', 'Get ready, your order #{0} is close'),
  ('طلبك رقم {0} في الطريق إليك', 'ההזמנה שלך מס׳ {0} בדרך אליך', 'Your order #{0} is on its way'),
  ('تم تسليم طردك رقم {0} بنجاح', 'החבילה שלך מס׳ {0} נמסרה בהצלחה', 'Your parcel #{0} was delivered'),
  ('تم إلغاء الطلب رقم {0}: {1}', 'ההזמנה מס׳ {0} בוטלה: {1}', 'Order #{0} was cancelled: {1}'),
  ('سعر توصيل طردك رقم {0} هو {1} ₪. افتح التطبيق لتأكيد الطلب.',
   'מחיר המשלוח של החבילה שלך מס׳ {0} הוא {1} ₪. פתח את האפליקציה כדי לאשר.',
   'The delivery price for your parcel #{0} is {1} ₪. Open the app to confirm.'),
  ('{0} — الإجمالي الجديد {1} ₪', '{0} — סכום חדש {1} ₪', '{0} — new total {1} ₪'),
  ('أضفت منتجات من {0} إلى سلتك، يمكنك الآن إكمال طلبك.',
   'הוספת מוצרים מ־{0} לסל, עכשיו אפשר להשלים את ההזמנה.', 'You added items from {0} to your cart; you can finish your order now.')
on conflict (pattern) do update set he = excluded.he, en = excluded.en;

-- Arabic text → he/en, using the first (longest) pattern that matches the whole text.
create or replace function public.translate_text(p_text text, p_lang text)
returns text language plpgsql stable security definer set search_path = public as $$
declare
  r record;
  rx text;
  m text[];
  out text;
  i int;
begin
  if p_text is null or p_lang not in ('he','en') then return p_text; end if;
  for r in select * from public.notification_texts order by length(pattern) desc loop
    -- escape regex characters, then {n} → (.*?)
    rx := regexp_replace(r.pattern, '([.^$|()\[\]*+?\\])', '\\\1', 'g');
    rx := '^' || regexp_replace(rx, '\{\d+\}', '(.*?)', 'g') || '$';
    m := regexp_match(p_text, rx);
    if m is not null then
      out := case p_lang when 'he' then r.he else r.en end;
      if m is not null and array_length(m, 1) is not null then
        for i in 1..array_length(m, 1) loop
          out := replace(out, '{' || (i - 1) || '}', coalesce(m[i], ''));
        end loop;
      end if;
      return out;
    end if;
  end loop;
  return p_text;
end $$;
revoke execute on function public.translate_text(text, text) from public, anon, authenticated;

create or replace function public.tg_notifications_language()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_lang text;
begin
  select language into v_lang from public.profiles where id = new.user_id;
  if v_lang in ('he','en') then
    new.title := public.translate_text(new.title, v_lang);
    new.body := public.translate_text(new.body, v_lang);
  end if;
  return new;
end $$;

drop trigger if exists notifications_language on public.notifications;
create trigger notifications_language before insert on public.notifications
  for each row execute function public.tg_notifications_language();
