# القرارات والإعدادات الافتراضية — وصّللي

هذا الملف يجمع ما تم اعتماده من ملف المواصفات، وما وضعناه كحلول افتراضية للنقاط التي لم تُحسم بعد. كل الحلول الافتراضية قابلة للتعديل من لوحة الإدارة بدون تحديث التطبيق.

## قرارات محسومة (من ملف المواصفات)

| الموضوع | القرار |
|---|---|
| الاسم | **وصّللي** مؤقتًا — صاحب المشروع سيغيّره لاحقًا. الاسم موجود بمكان واحد: `Brand.name` في `packages/wassilni_core/lib/src/theme.dart` + «اسم المنصة» في إعدادات لوحة الإدارة |
| الألوان | برتقالي `#FF7900`، أسود `#171717`، أبيض |
| المناطق | برطعة الشرقية وبرطعة الغربية (تُضاف مناطق جديدة من لوحة الإدارة) |
| رسوم التوصيل | داخل الشرقية 10 ₪، داخل الغربية 15 ₪، بين المنطقتين 15 ₪ بالاتجاهين |
| حفظ الأسعار | كل طلب يحتفظ بالرسوم والعمولة والنسب وقت إنشائه، ولا يتأثر بأي تعديل لاحق |
| مهلة قبول الكابتن | **20 ثانية** (حسمها صاحب المشروع)، ثم تنتقل المهمة للكابتن الأقرب التالي |
| توزيع الكباتن | تلقائي لأقرب كابتن متاح وغير مشغول، ولا يستلم الكابتن مهمتين بنفس الوقت |
| تنبيه المتجر | صوت «هناك طلبية من وصّللي» يتكرر كل 7 ثوانٍ حتى يقبل المتجر الطلب أو يرفضه، أو يضغط «إيقاف الصوت». الهاتف يحتاج لمسة واحدة لتفعيل الصوت عند فتح التطبيق |
| تنبيه الإدارة | إذا لم يستجب المتجر خلال 20 ثانية، أو رفض الطلب، أو لا يوجد كابتن |
| عمولة المتاجر | 10% على قيمة المنتجات بعد الخصم، لا تشمل التوصيل، قابلة للتعديل (ولكل متجر نسبة خاصة) |
| حصة المنصة من التوصيل | **12%** للكابتن بمركبته الخاصة (حسمها صاحب المشروع)، يحتفظ بالأجرة ويدفع للمنصة 12% منها |
| كابتن على مركبة الإدارة | لم يُحسم بعد، لذلك النظام يدعم الطريقتين ويُختار من «إعدادات المنصة»: **نسبة** (افتراضيًا المنصة 50% والكابتن 50%) أو **أجرة يومية** (افتراضيًا 100 ₪ عن كل يوم وصّل فيه طلبًا واحدًا على الأقل، وتبقى أجرة التوصيل كاملة للمنصة). يمكن تحديد نسبة أو أجرة خاصة لكل كابتن |
| دورة التسوية | **شهرية للكباتن والمتاجر** (حسمها صاحب المشروع)، ويمكن تغييرها لأسبوعية من الإعدادات، وللكباتن أيضًا **يومية** (طلبها صاحب المشروع 2026-12-24). الأسبوع من السبت للجمعة |
| الدفع | نقدًا عند الاستلام؛ البطاقة عبر POS تُفعّل لاحقًا من الإعدادات |
| السلة | سلة مستقلة لكل متجر، محفوظة على الهاتف، ويمكن تجهيزها والمتجر مغلق مع تذكير عند فتحه |
| إلغاء الزبون | فقط قبل قبول المتجر |
| خصوصية الزبون | المتجر يرى اسم الزبون فقط؛ الهاتف والموقع للإدارة والكابتن المعيّن فقط |
| خصوصية المتجر | لا يرى رقم الزبون ولا أجرة التوصيل ولا العمولة ولا حالة التوصيل بعد خروج الطلب من عنده. يرى اسم الكابتن ورقمه بعد قبوله وحتى يستلم الطلب. سجل الطلبات القديمة يخفي اسم الزبون والكابتن ووقت القبول ومدة التحضير. حساب المتجر يعرض فاتورة المنتجات والتسويات فقط |
| خصوصية الكابتن | لا يرى نوع المركبة المسجلة له ولا نسبته. المحفظة تعرض الرصيد ومجموع كل يوم وعدد التوصيلات والتسويات، بدون أرقام الطلبات أو تفاصيلها |
| منتجات المتجر | الإدارة تبني صفحة المتجر ومنتجاته وصوره وأسعاره. المتجر يفتح ويغلق (بدون سبب) ويحدد المنتجات غير المتوفرة فقط |
| حذف متجر | إذا ما عنده طلبات يُحذف نهائيًا؛ إذا عنده طلبات سابقة يُؤرشف (يختفي من كل مكان ويبقى سجله المالي) |
| الموظفون والصلاحيات | المدير ينشئ حسابات موظفين برقم الهاتف ويختار أقسامهم: الطلبات، المتاجر، الكباتن، العروض، الشكاوى، الميزانيات، الإعدادات. الموظف يرد على الشكاوى ويغيّر حالتها ويحوّلها، لكن **الإغلاق النهائي للمدير فقط**. إدارة الموظفين للمدير فقط |
| إشعارات الزبون | «المتجر قبل طلبك»، «الكابتن استلم طلبك»، «الكابتن اقترب»، «وصل طلبك» (وللاستلام من المتجر: «طلبك جاهز للاستلام»)، وللطرد إشعار عند التسليم. عُدّل 2026-12-23 |
| تسجيل المتاجر والكباتن | الإدارة تفتح الحساب؛ عند دخولهم بنفس رقم الهاتف يرتبط الحساب تلقائيًا |
| رخصة الكابتن | إيقاف تلقائي عند انتهائها حتى تجديدها واعتمادها |
| العروض | عرض مجاني لكل متجر كل 30 يوم، والإضافي مدفوع، وكلها تحتاج موافقة الإدارة |
| الدعم | رسائل داخل التطبيق + واتساب فقط، بدون اتصال هاتفي؛ رقم الواتساب من الإعدادات |

## حلول افتراضية للنقاط غير المحسومة

### 1. الشكاوى والنزاعات
- يقدّم الشكوى الزبون أو المتجر أو الكابتن، مع ربطها بالطلب إن وجد.
- كل شكوى لها رقم خاص، وتظهر فورًا كتنبيه في لوحة الإدارة.
- الحالات: جديدة ← قيد المراجعة ← بانتظار الرد ← تمت المعالجة ← مغلقة.
- الإدارة ترد على صاحب الشكوى، أو تكتب ملاحظة داخلية لا يراها.
- أي تعويض مالي يُسجّل يدويًا كـ«تسوية» في قسم الميزانيات (لا يوجد تعويض تلقائي).

### 2. الطلب المعدّل عندما لا نستطيع الوصول للزبون
- الإدارة تقترح التعديل (منتج بديل، متجر بديل، أو إجمالي جديد). **لا يتغير شيء قبل موافقة الزبون.**
- يصل الزبون إشعار ويوافق أو يرفض من التطبيق، أو تسجّل الإدارة رده الهاتفي.
- خلال الانتظار يكون الطلب «معلّقًا».
- إذا لم يرد خلال **30 دقيقة** (قابلة للتعديل): **يُلغى الطلب تلقائيًا** مع تسجيل السبب. يمكن تغيير الإجراء من «إعدادات المنصة» إلى «إكمال الطلب كما كان».

### 3. تفعيل السيارات
- الماتور هو وسيلة التوصيل الأساسية. السيارات **متوقفة** افتراضيًا.
- جدول أسعار السيارات جاهز (20 ₪ داخل الشرقية، 25 ₪ للباقي) لكنه غير مفعّل.
- عند التفعيل من «إعدادات التوصيل» يمكن تعديل الأسعار.
- الطرود الكبيرة جدًا: تصل الإدارة كتنبيه، تتفق مع الزبون هاتفيًا على السعر والمركبة، ويُسجَّل السعر وسبب التعديل واسم الموظف ووقته، ثم يؤكد الزبون السعر من التطبيق.

### 4. أخرى
- **إرسال الكابتن مبكرًا:** يُرسل الطلب للكابتن قبل جاهزيته بـ10 دقائق ليصل وقت التجهيز تقريبًا (قابل للتعديل).
- **تنبيه تأخر المتجر:** بعد 10 دقائق من موعد الجاهزية المتوقع.
- **«الكابتن اقترب»:** عندما يصبح على بعد 500 متر.
- **التسوية المالية:** الرصيد السالب = مبلغ مستحق للمنصة. الإدارة تسجل التسوية (نقدًا أو تحويل) فيرجع الرصيد للصفر.
- **الطلبات المجدولة:** بعد نصف ساعة على الأقل وحتى أسبوع، فقط للمتاجر التي فعّلت الخاصية.
- **تطبيق الكابتن (بعد مقارنته بتطبيق منافس):**
  - بطاقة «اليوم» بالرئيسية: أرباح اليوم (مجموع فقط، مع زر لإخفاء الرقم)، التوصيلات المكتملة، الطلبات اللي فاتته (رفض أو انتهت المهلة)، ونسبة القبول آخر 30 يوم.
  - «رحلاتي»: السابقة مع فلتر يوم، وكل رحلة تعرض المبلغ اللي حصّله من الزبون (بدون ربحه من الطلب)، وزر «طلب مراجعة».
  - «طلبات المراجعة» تستخدم نظام الشكاوى نفسه (مربوطة بالطلب)، والإدارة ترد من صفحة الشكاوى.
  - زر كتم صوت عروض الطلبات (يبقى الاهتزاز)، محفوظ على الجهاز.
- **أقسام التصفح بتطبيق الزبون (حسب طلب صاحب المشروع):**
  - مجموعتين بأعلى الصفحة: «مطاعم» و«متاجر»، وزر «طرد» جنبهم.
  - المطاعم بالترتيب: شو جاي عبالك اليوم؟ (أيقونات الأقسام) ← مطاعم مقترحة (ممول) ← عروض ← جديد في وصّللي ← قريب منك ← صف لكل قسم ← قريبًا في وصّللي.
  - المتاجر بالترتيب: شو بدك تشتري اليوم؟ (أيقونات الأقسام) ← عروض ← جديد ← قريب منك ← صف لكل قسم ← قريبًا. (ما في صف ممول للمتاجر لأنه مش بالقائمة.)
  - «ممول» = المتجر المعلّم «ممول» من الإدارة. «جديد» = انضاف آخر 30 يوم (قابل للتعديل من إعدادات المنصة). «قريب منك» = الأقرب لعنوان الزبون بالـGPS، أو نفس المنطقة إذا ما في إحداثيات. «قريبًا» = متجر معلّم «قريبًا»: بيظهر للزبائن بس ما بيستقبل طلبات ولا بيقدر يفتح.
  - صف القسم ما بيظهر إذا فاضي، بس أيقونة القسم بتضل وبتفتح صفحة «قريبًا».
  - المتجر إله قسم أساسي واحد وممكن يظهر بأقسام إضافية من نفس المجموعة.
  - الإدارة بتضيف وبتعدّل وبتخفي وبتحذف وبترتّب الأقسام من «أقسام التصفح». الحذف بس للقسم اللي ما في متجر قسمه الأساسي هو.
- **أحجام المنتجات والإضافات (حسب طلب صاحب المشروع، لمتاجر العصائر والكوكتيل):**
  - المنتج ممكن يكون إله أحجام S صغير، M وسط، L كبير، XL كبير جدًا، XXL دبل، ولكل حجم سعره. إذا إله أحجام، الزبون لازم يختار حجم، والقائمة بتعرض «من» أرخص حجم.
  - الإضافات (قشطة، كاشو، عسل…) بتنضاف مرة وحدة للمتجر مع سعرها الإضافي، والإدارة بتختار أي إضافات بتظهر مع كل منتج.
  - الإدارة أو المتجر بيقدروا يطفوا حجم أو إضافة. الإضافة المطفية بتختفي عند الزبون، والحجم المطفي بيبيّن «غير متوفر».
  - الطلب بيحفظ الحجم والإضافات وأسعارها وقت الطلب، فتغيير السعر بعدين ما بيأثر على الطلبات القديمة.
  - خصم العروض بينطبق على سعر المنتج أو الحجم، مش على الإضافات.

## مؤجل للمرحلة القادمة
- الإشعارات الفورية عبر Firebase (الإشعارات محفوظة حاليًا داخل التطبيق).
- خرائط Google للتتبع المباشر وتحديد الموقع بالدبوس (حاليًا GPS + اختيار المنطقة ووصف المكان).
- تصدير التقارير PDF/Excel (حاليًا نسخ الجدول ولصقه في Excel).
- تسجيل صوتي بشري لعبارة التنبيه (حاليًا: صوت الهاتف العربي في المتصفح، أو ملف صوتي مولّد في `packages/wassilni_core/assets/sounds/new_order.mp3` — يُستبدل بأي تسجيل بنفس الاسم، ويُعاد توليده عند تغيير اسم التطبيق).
- خريطة بالرئيسية للكابتن (موقعه والمتاجر) وصفحة إشعارات للكابتن، والوضع الليلي.
- رفع صور الرخصة والهوية للكابتن من التطبيق (حاليًا تدخلها الإدارة).

## Product photos (2026-12-20)
- The admin adds or changes a product's photo from the product window («إضافة صورة»). The picker shrinks it to at most 900px (JPEG quality 80) before upload.
- Photos go to a public Supabase Storage bucket `product-images` (max 3 MB, JPEG/PNG/WebP) at `<store id>/<time>.jpg`. Only staff with the stores permission can upload or delete. `products.image_url` holds the public address.
- The customer app shows the photo on each product (tap to enlarge) and at the top of the sizes/add-ons sheet. The store app shows a small photo in its menu. Products without a photo keep the plain icon.

## Store sizes (2026-12-20)
- Each store has its own size list (`store_sizes`), edited from «الأحجام» on the store's products page. Ready templates: juices (صغير…دبل), restaurants (ساندويش/وجبة/وجبة عائلية), shawarma, pizza, sweets (ربع/نص/كيلو), coffee. Names are free text, up to 30 characters.
- A product picks sizes from its store's list, with a price each. `product_sizes.size_code` now holds the size name and `sort_order` follows the store list. Renaming or reordering a store size updates its products; deleting it removes it from them.
- Existing S/M/L/XL/XXL data was converted to the Arabic juice names. Old order lines keep what they had.

## Store hours, busy and closed (2026-12-20)
- The store owner (or the admin, from the clock button on each store card in the dashboard) sets weekly hours in «مواعيد الدوام»: days off are allowed, closing before opening means the day runs past midnight, and the same time means open all day. With «افتح وسكّر لحاله» on, a job runs every minute (`store_hours_tick`, pg_cron `wassilni-store-hours`). It opens and closes the store when the hours change, so the owner can still open late or close early by hand.
- The status chip (store app header, or the status pill on the admin store card) has three states. مفتوح. مشغول for 30 minutes, 1, 2 or 3 hours: no new orders, then it reopens by itself. مغلق: with hours set, it reopens by itself at the next opening (e.g. tomorrow 9:00); without hours it stays closed until opened.
- Customers see «مشغول» (orange) or «مغلق», and the store page says when it takes orders again. Times are Palestine local time.

## Profile photos (2026-12-20)
- Customers, captains and store owners set or change their own photo from their account, from the gallery or the camera (resized to ≤600px). The store owner also sets the store logo, which customers see on store cards and the store page.
- Files go to a public bucket `avatars/<user id>/…`. Each person can only write their own folder. The logo is set through `store_set_logo` (owner or admin).

## Customer app layout (2026-12-20)
- Obada asked to follow the section order and shapes of a ready delivery app's customer screens. We copy layout and features only, never another brand's name, logo or artwork: the app keeps وصّللي colours and logo.
- Bottom bar: مطاعم · متاجر · سلتي · طلباتي · صفحتي. Header: ☰ side menu, the delivery address in the middle, 🔍 search.
- Home order: sliding banners → section tiles (with photos, plus «عروض وخصومات» and «توصيل طرد») → مقترحة (مموّل) → a second banner → جديد → قريب منك → each section (two-column grid with «عرض الكل» and «اعرض المزيد») → قريبًا. Floating support and back-to-top buttons.
- Store card: round logo, name, address, ⭐ rating with count or «جديد! ✨» / «لا يوجد تقييم», discount badge, and «مفتوح حتى 22:00» / «يغلق قريبًا» (within 60 minutes) / «مغلق». `public_stores.closes_at` comes from the weekly hours (Palestine time).
- Banners (`home_banners`) and section photos (`store_categories.image_url`) are managed from the admin («العروض والإعلانات» and «أقسام التصفح»), stored in the public bucket `home-images`. Each banner can open a store, show on the food page, shops page or both, and end on a date.
- Side menu and «صفحتي»: gradient header with photo, name and phone; «ساعات العمل» (admin setting `working_hours`), عناويني, المحلات المفضلة, إرسال طرد, الإشعارات, تواصل معنا, المستندات القانونية (admin setting `terms_text`), version. Favourite stores are kept on the phone (❤️ on the store page).
- Empty cart and empty orders show an illustration with a button back to browsing. طلباتي has two tabs: الحالية and سجل الطلبات.
- Deferred, to discuss later: language choice, per-store delivery discounts, saved cards, coupons, invite a friend (listed in TODO.md with suggestions). The first-launch flow (permissions, terms consent, phone with «أكمل لاحقًا», OTP timer) is the next step.

## First launch and sign-in (2026-12-20)
- First launch: location explainer (asks the phone's permission), notifications explainer (the phone asks once you sign in), then «لنبدأ» with an optional «العروض والخصومات» checkbox and a required terms checkbox (opens the admin's terms text). Saved on the phone, shown once.
- Phone screen: country code picks itself from the number (059/056 → +970, other 05 → +972) and can be changed by hand. «أكمل لاحقًا» lets people browse as guests.
- Code screen: six boxes, SMS autofill, «تغيير» for the number, and resend after a 60-second timer.
- Guests can browse, search, fill carts and save favourites. Checkout, parcels, addresses, notifications, طلباتي and صفحتي ask for the phone and code first, then carry on.
- After the first sign-in, if the profile has no name, a sheet asks «شو اسمك؟» once.
- The marketing choice and terms acceptance are kept on the phone for now; they move to the profile when marketing messages are built.

## Store app upgrade (2026-12-20)
- Ideas taken from another store app's layout (our colours and logo). Obada approved items 1–7; printing, scheduled orders, language and compensations are for later.
- Current orders: three counters on top (جديد، قيد التحضير، جاهز) that filter the list. Previous orders: a summary (prepared / rejected or cancelled), search, and clearer cards with the number, date and amount.
- Status chip shows «مفتوح حتى 22:00» (`my_stores.closes_at`). The status sheet has three cards (مفتوح، مشغول with durations، مغلق) plus «مواعيد الدوام» and «أيام العطلة».
- Days off (`store_holidays`): with weekly hours on, the store stays closed all day and the next opening skips them. Set by the owner, or by the admin from the store card menu.
- «المبيعات» (`store_sales_report`): delivered orders by day, month or year, products total after discounts, split cash / card, with a per-hour/day/month breakdown. Owner and admin (store card → المبيعات).
- Products: photo squares with a quick «متوفر / غير متوفر» button, sizes switched off from a sheet, add-ons in their own tab. Prices, photos, sizes and add-ons are still set from the admin.
- «صفحة المتجر»: cover photo (`stores.cover_url`, via `store_set_cover`; customers see it at the top of the store page), logo, rating and today's hours, sales, hours, days off, the period's account, alarm volume, photo, logout.
- A small support button on every tab: WhatsApp the admin or send a note (arrives in «الشكاوى والدعم»).
- Customer app opening animation: logo on white, a light-orange wave, then brand orange with the slogan, sliding away into the app (tap to skip).

## Customer settings (2026-12-20)
- «الإعدادات» (from the side menu and «صفحتي»): تغيير رقم الهاتف (SMS code to the new number, then `sync_my_phone`), تغيير الاسم / البريد الإلكتروني (`profiles.email`, optional), لغة التطبيق (Arabic now; Hebrew and English marked «قريبًا»), الإشعارات (order updates always on; offers switch `profiles.notify_offers`), حذف الحساب.
- Deleting an account (`delete_my_account`, customers only, no open orders): name, phone, email, photo, addresses and device tokens are removed, the profile is marked deleted and the number is freed so it can sign up again. Past orders stay without the name for the stores' and platform accounts.
- Saving payment cards waits for Obada to choose a payment gateway (Lahza, PayPlus/Tranzila or Bank of Palestine). Card numbers are never stored by us; the gateway keeps them.
- Saved cards («بطاقاتي»): designed and switched off. The screen (card list, default card, delete, add card with Luhn and expiry checks), the settings and menu entries and a «قريبًا» line at checkout show only in the demo (`savedCardsEnabled` in `saved_cards_screen.dart`). The real app keeps card payment on delivery (POS). To switch on: open a payment gateway account, send the card number to the gateway's SDK and keep only its token, last 4 digits and expiry; we never store card numbers or CVV.

## Home banners: top and bottom (2026-12-21)
- Each banner has a place (`home_banners.placement`: `top` or `bottom`), chosen in the admin dashboard («مكانه بالصفحة»). The top slider shows only top banners, the slider under the suggested stores shows only bottom banners, so the two never repeat each other.
- A slider with no live banners of its own shows our built-in pictures, which differ between top and bottom.
- Best picture size 1000×800 (shown 5:4).

## Coupons and free delivery (2026-12-21), built and switched off
- Two switches in «إعدادات المنصة» ← «الخدمات»: «كوبونات الخصم» and «التوصيل المجاني للمتاجر». Both start off; while off, customers see nothing and the server refuses codes.
- Coupons («العروض والإعلانات» ← «كوبونات الخصم»): a code (WELCOME10), an amount, a percentage (with an optional cap) or free delivery; minimum order, one store or all, first order only, total uses, uses per customer, end date. Each coupon says who pays: the platform, or the store (only for a one-store coupon).
- Store delivery offer (store card «المزيد» ← «عرض التوصيل»): free or half-price delivery, optionally above a minimum, paid by the store or the platform. Customers see «توصيل مجاني» on the store card and page, and a hint at checkout («ضيف 12 ₪ كمان…»).
- Money: the store still gets its full products value and pays the same commission; the captain still gets his full fee. The funder carries the discount in the monthly settlement (`promo_platform` / `promo_store`); on cash orders the platform owes the captain what he did not collect (`promo_courier_credit`). The server checks every code again when the order is placed.

## Scheduled orders (2026-12-21)
- The customer picks «بأسرع وقت» or «حدّد وقت»: day chips (today … 7 days) and half-hour times. The list comes from the server (`scheduled_slots`), so it only offers times the store works.
- The chosen time is when the order should reach the customer (or be collected for pickup). For delivery the store should have it ready 15 minutes earlier.
- Allowed: 30 minutes to 7 days ahead; inside the store's hours when it runs on hours; never on a day off; 08:00–23:00 for stores without hours. A trigger on orders refuses anything else.
- A closed store can still take scheduled orders; the checkout tells the customer to pick a time.
- The store confirms the scheduled order straight away (same new-order alarm). It then sits under «مجدولة» with «ابدأ التجهيز الساعة …», and the store gets a push when it is time to start (`remind_scheduled_prep`, every minute). No captain is called until the normal lead time before the ready time.
- Whether a store accepts scheduled orders stays an admin switch per store («يقبل الطلبات المجدولة»).

## Customer app in Hebrew and English (2026-12-22)
- Obada chose option A: the customer app's interface is translated (buttons, lists, statuses, messages, errors); store names, product names and categories stay as the stores wrote them.
- Languages: العربية (default), עברית, English. First launch follows the phone language; the customer changes it in «الإعدادات» ← «تغيير لغة التطبيق». A web link can force it with `?lang=he` / `?lang=en`.
- How it works: texts stay written in Arabic in the code, wrapped in `tr('…')`; the Arabic text is the key into `packages/wassilni_core/lib/src/i18n_strings.dart`. That file is generated from `docs/translations.csv` with `python3 tool/gen_translations.py`, so a reviewer edits the spreadsheet only. A text with no translation shows in Arabic.
- Server error messages are translated on the phone by the same table (fixed messages only; messages with a product name stay Arabic).
- Times: Arabic ص/م, Hebrew 24-hour, English AM/PM. Hebrew letters come from Noto Sans Hebrew (OFL), as a fallback to Cairo.
- Store, captain and admin apps stay Arabic. Push notification texts are still Arabic (next step: the push function picks the customer's language).

## Customer notifications in the customer's language (2026-12-23)
- The customer app saves the chosen language on the account (`profiles.language`, `set_my_language`) when the customer signs in or changes it.
- `notification_texts` holds the customer notifications as Arabic patterns with `{0}`… and their Hebrew and English; a trigger on `notifications` translates title and body when the row is saved. Type, sound and order id are untouched, so push and the apps behave the same. No match, or an Arabic customer: the text stays Arabic.
- Only customer notifications are in the table, so store, captain and admin notifications stay Arabic. Which notifications a customer gets is unchanged.
- To change a wording, edit the row in `notification_texts` (admins with the settings permission).

## «صنف مش متوفر» من المتجر (2026-12-23)
- المتجر بيعلّم على الأصناف الناقصة بطلب جديد أو قيد التجهيز (لازم يضل صنف واحد على الأقل، وإلا بيرفض الطلب).
- السيرفر بيحسب الإجمالي الجديد (مع الخصومات والكوبون والتوصيل)، والطلب بيصير «معلّق» وبيوصل الزبون إشعار بلغته.
- الزبون بيوافق ← الأصناف بتنشال، والإجمالي والعمولة بينحسبوا من جديد، والطلب بيرجع للمتجر وبيوصله إشعار.
- الزبون بيرفض أو ما بيرد خلال مهلة «الطلب المعدّل» ← الطلب بينلغى (ما بينفع «يكمل زي ما هو» لأنه في صنف ناقص)، والمتجر والكابتن بيوصلهم إشعار.
- «اقتراح التعديل» من الإدارة ضل زي ما هو.

## Invite a friend «ادعُ صاحبك» (2026-12-23)

- Every customer has a 6-letter invite code (made the first time they open «ادعُ صاحبك»), with a WhatsApp share button.
- A new customer (no orders yet) types a friend's code once and gets the friend gift straight away. When their first order is delivered (or collected), the inviter gets the inviter gift and a notification.
- The admin sets both gifts in «العروض» ← «ادعُ صاحبك»: fixed amount, percent with an optional cap, or free delivery, plus a minimum order and how many days a gift lasts (default 30). The program starts switched off on the live system.
- Gifts are personal coupons (`coupons.owner_id`): one use, only for that customer, paid by the platform like platform coupons, and they work even when general coupons are switched off. The admin coupon list leaves them out. The checkout shows the code box when the customer has a usable gift.
- One friend code per new customer; your own code is refused.
## Receipt printing in the store app (2026-12-23)

- «طابعة الفواتير» in صفحة المتجر, saved on the device (each phone / tablet / POS machine has its own printer):
  - Bluetooth: any paired ESC/POS receipt printer. The printer inside Sunmi-type POS machines shows up as the paired device «InnerPrinter», so it is the same path.
  - Wi-Fi / network: printer IP, port 9100.
  - طباعة التلفون: the phone's own print dialog, for any printer added there (also the web).
  - Paper 58 or 80 mm, number of copies, and when it prints by itself: «أول ما يوصل الطلب» (default, Obada 2026-12-23), «لما أقبل الطلب» (with the prep time) or only from the «طباعة» button. Each order prints by itself once per device.
- The receipt is drawn as a picture (receipt printers have no Arabic letters) and sent as an ESC/POS raster image, so Arabic always prints right.
- Prints by itself as chosen above (new orders are caught by the same watcher as the new-order sound, so the app must be open), and from a «طباعة» button on the order card and the order sheet.
- Receipt: store name, order number, delivery / pickup, scheduled time, customer name, prep time and ready time, items with size, add-ons and notes, products total, discount, payment method, customer notes. No phone numbers or address.
## Map pin for the customer's address (2026-12-23)

- «عنوان جديد» opens with a map and a pin fixed in the middle. The customer moves the map until the pin is on their door, or taps the my-location button (GPS) to jump there and fine-tune.
- The pin's point is saved as the address latitude/longitude, which already goes on the order as the drop-off point for the captain's navigation and the «الكابتن اقترب» notification.
- The delivery area is picked from the closest area centre while the customer moves the pin, unless they tapped an area themselves.
- Map tiles are the free OpenStreetMap ones, same as the tracking map.
## Section and banner names in Hebrew and English (2026-12-23)

- Browse sections have optional `name_he` / `name_en`, typed in «الأقسام» in the admin. The customer sees the name in their app language; empty means Arabic. The built-in sections came with a starting translation.
- Banners carry the ad text inside the picture, so each banner can have an optional Hebrew and English picture (and title). No picture for the language → the Arabic one.
- Customer search matches a section in any of its three names.
- Store names, product names and store menu sections stay as the store wrote them.
## More customer notifications (2026-12-23)

- Obada asked for two more: «المتجر قبل طلبك» when the store accepts, and «وصل طلبك» when a delivery order is delivered. Pickup orders also get «طلبك جاهز للاستلام» when the store marks them ready (and no «وصل طلبك» when collected).
- One trigger on `orders` (`orders_customer_notify`) sends them, so it works the same from the store app, the admin and automatic steps. Store orders only; parcels keep their own delivered notification.
- Hebrew and English texts are in `notification_texts`.

## Printing new orders while the store app is closed (2026-12-24)

- Obada asked for receipts to print even when the app is closed. On Android, the new-order push now wakes the app in the background (`FirebaseMessaging.onBackgroundMessage`): it reads the order with the saved sign-in, and prints it on the Bluetooth or Wi-Fi printer when this device prints «أول ما يوصل الطلب».
- Each order still prints by itself once per device: the background print and the open app share the printed list (read fresh each time). A background print that fails is released, so the app prints it when it opens. While the app is in front it prints as before.
- Some phones stop apps in the background to save battery. «طابعة الفواتير» shows whether the app is allowed and opens the battery settings, with a note for Xiaomi's auto-start.
- «طباعة التلفون» needs the app open (it shows a dialog). iPhone: the app must stay open (Apple doesn't allow this); the push with its sound still arrives.

## Night mode (2026-12-24)

- The customer, store and captain apps have «المظهر»: «حسب التلفون» (default), «فاتح» or «ليلي (غامق)». Customer: الإعدادات. Store and captain: حسابي. Saved on the phone. A web link can force it with `?theme=dark`.
- Night colours: near-black pages and cards, light text, the same orange. Pale coloured boxes (green, red, yellow…) keep their hue in a dark shade. The orange splash and onboarding, the black headers and the maps stay as they are.
- In code: use `context.ink / card / page / soft / line` and `context.tint(paleColour)` instead of `Brand.black`, white, `Brand.surface`, `Brand.orangeSoft` or a pale colour for text and backgrounds (`theme.dart`).
- The admin panel stays light (office screens).
## Captain licence and ID photos (2026-12-24)

- In the captain app, «حسابي» → «الرخصة والهوية»: he photographs the licence (front, and the back if wanted) and his ID card with the camera or from his photos, picks the licence expiry date, and can add the licence and ID numbers. He sees whether it is waiting, approved, or needs fixing (with the reason).
- The photos go to a private storage bucket (`courier-docs/<captain id>/…`): only the captain and the admin team with the «الكباتن» permission can open them, through links that last an hour.
- The admin team gets an alert «أوراق كابتن للمراجعة», and the request shows at the top of «الكباتن» with the photos. «اعتماد» saves the new expiry date and numbers on the captain and lifts a suspension that was only for an expired licence. «رفض مع السبب» sends the reason to the captain. The captain gets a notification either way.
- A new sending replaces one that is still waiting. Approving the captain's account itself stays a separate button.
## Captain home: map and notifications (2026-12-24)

- While the captain waits for an order, the home screen shows a map: where he is (the phone's GPS, a button to re-centre) and the stores around him, orange when open and grey when closed. Tap a store to see its name. Free OpenStreetMap tiles, like the other maps.
- A bell in the header with the number of unread notifications opens «الإشعارات»: everything sent to the captain (new task from the admin, cancelled or withdrawn task, the day's float), newest first. Opening it marks them read.
## Exporting reports from the admin panel (2026-12-24)

- «تصدير» on the finance report (summary, stores, captains), each store/captain table, a store's or captain's statement («تنزيل الكشف», to send them), the captains' daily cash, and the orders list. Each one offers an Excel file, a printable PDF, or copy for pasting.
- Excel: right-to-left sheets, numbers stay numbers. PDF: A4 (landscape for wide tables), Cairo font, the وصّللي header, page numbers and the time it was made.
- The files are built in the browser from the numbers on screen; nothing new on the server.
## App icons and names on the phone (2026-12-24)

- Obada chose a logo from their own concepts: the name «Wassilli» in English, with the W sweeping up in an arc to a location pin. Customer: white on orange. Store: white on black with PARTNER. Captain: orange on white with CAPTAIN. Lettering is outlined from M PLUS Rounded 1c Black (SIL OFL).
- The name under the icon follows it: Wassilli, Wassilli Partner, Wassilli Captain. Inside the apps the name stays «وصّللي».
- Masters are in `tool/app_icons`; `generate.js` writes every Android, iPhone and web size. Android notifications show the white W with its arc and pin.
- The customer app's opening animation keeps its motion (logo, light-orange wave, orange, slogan) with this logo in place of the scooter and the Arabic name.
- The admin panel shows the same logo in the side menu and at sign-in. Its browser tab shows the W alone; added to a phone's home screen it is «Wassilli Admin», orange on light orange with ADMIN.

## Deleting a captain's licence and ID photos (2026-12-24)
- In «الكباتن», a captain who is suspended or not approved has «حذف صور الرخصة والهوية». It removes every photo he sent (the files in Storage and the rows) and clears the licence and ID numbers on his profile. The audit log records it.
- An active captain can't have his photos deleted: suspend him first, so nobody keeps driving without a checked licence.
- The licence expiry date stays on the profile (the expired-licence suspension still reads it). If he comes back, he sends new photos from the app.

## Customer app on the App Store and Google Play (2026-12-24)
- Obada wants the customer app on both stores from the start. The store and captain apps are not part of this.
- iPhone only (no iPad layout or iPad screenshots), portrait only. Built in GitHub with Xcode 26, which Apple requires; `.github/workflows/ios.yml` checks the build and walks through the app on a simulator. No signing yet: that needs the Apple Developer account.
- Apple rules handled in the app: a reason text for location, camera and photos; the page before the location question has one button, «متابعة», and can't be skipped (Android keeps «مش هلأ»); the notifications page is hidden on the iPhone while push is off there (`Push.supported`). Build with `BYPASS_PERMISSION_LOCATION_ALWAYS=1`, so the app never asks for location «always».
- Google Play takes an app bundle: each real build now also makes `wassilni-customer.aab`, signed with the same key as the APK.
- Still open: the final name and app id (`ps.wassilni…`). They can't change after the first upload, and Firebase is tied to them. iPhone push needs the Apple key (APNs) and an iPhone app in Firebase.

## A missing add-on (2026-12-24)
- In «صنف مش متوفر», under each item the store can tick a single add-on («ما في كاشو، الصنف موجود») instead of the whole item. Items and add-ons go to the customer in one request with the new total; approve keeps the item without the add-on (price and add-on list updated), reject cancels the order, the same as missing items.
- Add-ons are named by order item and add-on name (`removed_addons` on the change request). Offer discounts never applied to add-ons, so taking one off lowers the line by its price × quantity.
- Demo orders for the store now carry the add-ons their products offer, so the store can try it.

## «حدّث التطبيق» in the customer app (2026-12-25)
- In «إعدادات المنصة» ← «تحديث تطبيق الزبون» the admin writes the lowest accepted build number and the store link, separately for Android and iPhone (the stores release at different times). Empty number = off, which is the default. The server refuses a number without an https link.
- Phones with a lower number see «في نسخة جديدة من التطبيق». By default the customer can pick «لاحقًا» and is reminded after 3 days; «تحديث إجباري» blocks the app until it is updated, for changes that break old versions. Saving a mandatory update asks the admin to confirm.
- The number is the build number (the GitHub run number of «Connect real backend»), shown in the customer's «الإعدادات» in brackets. Every store build must pass `--build-number`.
- If the check fails (no internet), the app opens as usual. The web app never asks. In the demo, `?update=1` and `?update=required` show the message.
- Only versions that contain this code can show it, so it has to be in the first version on the stores. The store and captain apps got it on 2026-12-27, below.

## «حدّث التطبيق» in the store and captain apps (2026-12-27)
- Same message and settings («إعدادات المنصة» ← «تحديث التطبيقات»), each app with its own build number, link and «تحديث إجباري». Android only, and the link can be the APK's download address.
- It never interrupts work, even when mandatory: it waits while the store has an order to handle (a scheduled order whose time hasn't come doesn't count) or the captain has an offer or a delivery, and steps aside if one arrives while it is showing.
- These apps stay open all day, so they also check every hour while open. The build number is at the bottom of the account page.
