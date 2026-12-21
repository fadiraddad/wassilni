# تشغيل النظام الحقيقي — خطوة بخطوة

هذا الدليل لصاحب المشروع. كل الخطوات تنعمل من الموبايل أو الكمبيوتر، بدون برمجة.

**قاعدة الأمان:** أي مفتاح سري ينحط فقط بخزنة GitHub المشفّرة (الخطوة 3). لا تبعثه بالمحادثة ولا بالواتساب.

---

## 1. حساب Supabase (قاعدة البيانات) — مجاني

1. ادخل [supabase.com/dashboard](https://supabase.com/dashboard) ← **Continue with GitHub**.
2. **New project**:
   - Name: `wassilni`
   - Database Password: **Generate** واحفظها عندك.
   - Region: **Central EU (Frankfurt)**.
3. انتظر حتى يجهز المشروع. رابط الصفحة شكله:
   `https://supabase.com/dashboard/project/abcdefghijklmnopqrst`
   الحروف العشرين بالآخر هي **رقم المشروع** (Project ref). هذا مش سرّي.

> الخطة المجانية تتوقف إذا ما في استخدام أسبوع. عند الإطلاق الفعلي ننقل لخطة Pro (25$ بالشهر) عشان النسخ الاحتياطي اليومي وما يتوقف النظام.

## 2. مفتاح الوصول (Access token)

1. افتح [supabase.com/dashboard/account/tokens](https://supabase.com/dashboard/account/tokens).
2. **Generate new token** ← الاسم `github` ← انسخ المفتاح (يبدأ بـ `sbp_`). يظهر مرة وحدة بس.

## 3. حط المفاتيح بخزنة GitHub

افتح [إعدادات الأسرار للمستودع](https://github.com/fadiraddad/wassilni/settings/secrets/actions). على الموبايل إذا ما ظهرت الصفحة كاملة، اختار «عرض سطح المكتب» من قائمة المتصفح.

**أ. السر (Secrets) ← New repository secret**

| Name | Secret |
|---|---|
| `SUPABASE_ACCESS_TOKEN` | المفتاح اللي نسخته بالخطوة 2 |

**ب. المتغير (تبويب Variables ← New repository variable)**

| Name | Value |
|---|---|
| `SUPABASE_PROJECT` | رقم المشروع (الحروف العشرين) أو رابط المشروع كامل |

## 4. شغّل الربط

1. افتح [Actions ← Connect real backend](https://github.com/fadiraddad/wassilni/actions/workflows/connect-backend.yml).
2. **Run workflow** وعبّي:
   - **رقم هاتف المدير**: رقمك، مثل `0541234567`. هذا الرقم بيصير المدير تلقائيًا أول ما تدخل فيه.
   - **أرقام تجربة بدون SMS** (قبل ما يكون عندنا حساب رسائل): صارت سر اسمه `TEST_LOGINS` بإعدادات الأسرار (مش هون، لأن سجلات التشغيل عامة)، مثل `0541234567=246810`. يعني هذا الرقم يدخل بالرمز 246810 بدون رسالة. اختار رمز مش سهل، وافصل بين الأرقام بفاصلة.
   - اترك «بناء التطبيقات» مفعّل.
3. **Run workflow**. بعد حوالي 15 دقيقة بيطلع بصفحة [Releases](https://github.com/fadiraddad/wassilni/releases) ملفات:
   - `wassilni-customer.apk`، `wassilni-store.apk`، `wassilni-courier.apk`: نزّلها على الموبايل وافتحها (اسمح بالتثبيت من مصادر غير معروفة).
   - ملفات الويب (`-web.zip`) للوحة الإدارة.

كل ما ينضاف تعديل على قاعدة البيانات بالكود، الربط بيطبّقه لحاله.

## 4.1 مفتاح توقيع تطبيقات الأندرويد (مرة وحدة)

بدونه كل نسخة جديدة من التطبيق ما بتنركّب فوق القديمة.
أضف سر جديد بنفس صفحة الخطوة 3:

| Name | Secret |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | النص اللي بالملف اللي بيعطيك ياه المطوّر |

**لا تغيّر هالمفتاح أبدًا** بعد ما المتاجر والكباتن ينزّلوا التطبيقات، وإلا بيضطروا يحذفوها وينزّلوها من جديد.

## 5. رسائل SMS الحقيقية (Twilio)

1. سجّل في [twilio.com/try-twilio](https://www.twilio.com/try-twilio).
2. **Upgrade** الحساب وأضف رصيد (20$ بتكفي البداية). الحساب التجريبي ما ببعت إلا لأرقام موثّقة.
3. **Messaging ← Services ← Create Messaging Service**:
   - الاسم `wassilni`.
   - **Add Senders ← Alpha Sender**: `Wassilni` (أحرف إنجليزية، 11 حرف كحد أقصى). مقبول لفلسطين وإسرائيل بدون تسجيل مسبق.
   - انسخ **Messaging Service SID** (يبدأ بـ `MG`).
4. من الصفحة الرئيسية بـ Twilio انسخ **Account SID** (يبدأ بـ `AC`) و **Auth Token**.
5. أضفهم كأسرار بنفس صفحة الخطوة 3:

| Name | Secret |
|---|---|
| `TWILIO_ACCOUNT_SID` | `AC...` |
| `TWILIO_AUTH_TOKEN` | الـ Auth Token |
| `TWILIO_MESSAGE_SERVICE_SID` | `MG...` |

6. شغّل **Connect real backend** مرة ثانية (بدون بناء التطبيقات إذا بدك). هيك الرسائل صارت حقيقية.

**التكلفة التقريبية** (حسب أسعار Twilio، ديسمبر 2026): حوالي 0.26$ للرسالة لرقم إسرائيلي و 0.41$ لرقم فلسطيني. الزبون بيستلم رسالة بس لما يسجّل دخول، مش مع كل طلب، لأن التطبيق بيضل فاتح الحساب.

## 5.1 الإشعارات على الموبايل (Firebase)

هيك صوت «هناك طلب من وصّللي قيد الانتظار» بيرنّ عند المتجر حتى لو التطبيق مسكّر.

1. ادخل [console.firebase.google.com](https://console.firebase.google.com) واعمل مشروع اسمه `wassilni` (بدون Google Analytics).
2. أضف 3 تطبيقات أندرويد بهالأسماء: `ps.wassilni.wassilni_store` و `ps.wassilni.wassilni_courier` و `ps.wassilni.wassilni_customer`.
3. ابعت آخر ملف `google-services.json` للمطوّر. هاد مش سرّي، وبيتحوّل لملف `config/firebase.json` بالكود.
4. المفتاح السرّي: من ⚙️ **Project settings ← Service accounts ← Generate new private key**. بينزل ملف JSON. افتحه وانسخ كل النص اللي فيه، وحطه سرّ بنفس صفحة الخطوة 3:

| Name | Secret |
|---|---|
| `FIREBASE_SERVICE_ACCOUNT` | كل نص ملف الـ JSON |

5. شغّل **Connect real backend** مع بناء التطبيقات، ونزّل التطبيقات الجديدة. أول ما تفتح التطبيق بيسألك إذا بتسمح بالإشعارات: اختار «سماح».

## 6. بعد الربط

- ادخل لوحة الإدارة برقم المدير، وأضف المتاجر والكباتن والمنتجات الحقيقية.
- كل متجر أو كابتن بيدخل بنفس الرقم اللي سجلته له الإدارة، والحساب بيرتبط لحاله.
- الأرقام: `059`/`056` تُعامل كأرقام فلسطينية (+970)، وباقي أرقام `05` كأرقام إسرائيلية (+972). اللي رقمه غير هيك يكتبه مع المفتاح الدولي.

## الخطوات الجاية

- الخرائط وتتبع الكابتن المباشر على الخريطة.
- إشعارات الآيفون (بدها حساب Apple Developer).
- أيقونات التطبيقات، والنشر على Google Play و App Store.
