-- More customer notifications for store orders (Obada, 2026-12-23):
--  * «المتجر قبل طلبك»   when the store accepts (pending_store → preparing).
--  * «طلبك جاهز للاستلام» when a pickup order is ready.
--  * «وصل طلبك»          when a delivery order is delivered.
-- One trigger on orders, so every path (store app, admin, auto) sends them.
-- Texts are Arabic patterns; notification_texts turns them into he/en.

create or replace function public.tg_orders_customer_notify()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.kind <> 'store_order' or new.customer_id is null or new.status = old.status then
    return new;
  end if;
  if old.status = 'pending_store' and new.status = 'preparing' then
    perform public.notify_user(new.customer_id, 'المتجر قبل طلبك',
      case when new.scheduled_for is null
        then 'طلبك رقم ' || new.order_number || ' قيد التجهيز'
        else 'تم تأكيد طلبك المجدول رقم ' || new.order_number end,
      jsonb_build_object('type', 'store_accepted', 'order_id', new.id));
  elsif new.status = 'ready' and new.fulfillment = 'pickup' then
    perform public.notify_user(new.customer_id, 'طلبك جاهز للاستلام',
      'طلبك رقم ' || new.order_number || ' جاهز، تفضّل استلمه من المتجر',
      jsonb_build_object('type', 'ready_for_pickup', 'order_id', new.id));
  elsif new.status = 'delivered' and new.fulfillment = 'delivery' then
    perform public.notify_user(new.customer_id, 'وصل طلبك',
      'تم تسليم طلبك رقم ' || new.order_number || '، بالهنا والعافية',
      jsonb_build_object('type', 'delivered', 'order_id', new.id));
  end if;
  return new;
end $$;
revoke execute on function public.tg_orders_customer_notify() from public, anon, authenticated;

drop trigger if exists orders_customer_notify on public.orders;
create trigger orders_customer_notify after update of status on public.orders
  for each row execute function public.tg_orders_customer_notify();

insert into public.notification_texts(pattern, he, en) values
  ('المتجر قبل طلبك', 'החנות אישרה את ההזמנה שלך', 'The store accepted your order'),
  ('طلبك جاهز للاستلام', 'ההזמנה שלך מוכנה לאיסוף', 'Your order is ready for pickup'),
  ('وصل طلبك', 'ההזמנה שלך הגיעה', 'Your order has arrived'),
  ('طلبك رقم {0} قيد التجهيز', 'ההזמנה שלך מס׳ {0} בהכנה', 'Your order #{0} is being prepared'),
  ('تم تأكيد طلبك المجدول رقم {0}', 'ההזמנה המתוזמנת שלך מס׳ {0} אושרה', 'Your scheduled order #{0} is confirmed'),
  ('طلبك رقم {0} جاهز، تفضّل استلمه من المتجر', 'ההזמנה שלך מס׳ {0} מוכנה, אפשר לאסוף אותה מהחנות',
   'Your order #{0} is ready, you can pick it up at the store'),
  ('تم تسليم طلبك رقم {0}، بالهنا والعافية', 'ההזמנה שלך מס׳ {0} נמסרה, בתיאבון!', 'Your order #{0} was delivered, enjoy!')
on conflict (pattern) do update set he = excluded.he, en = excluded.en;
