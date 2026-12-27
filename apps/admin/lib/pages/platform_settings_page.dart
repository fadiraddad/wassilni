import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../shell.dart';

class PlatformSettingsPage extends StatelessWidget {
  const PlatformSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Live<PlatformSettings>(
      load: (b) => b.settings(),
      builder: (context, s) => _Form(initial: s),
    );
  }
}

class _Form extends StatefulWidget {
  const _Form({required this.initial});
  final PlatformSettings initial;
  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  late PlatformSettings s = widget.initial.copy();
  late final _name = TextEditingController(text: s.platformName);
  late final _slogan = TextEditingController(text: s.slogan);
  late final _whatsapp = TextEditingController(text: s.supportWhatsapp);
  late final _support = TextEditingController(text: s.supportMessage);
  late final _commission = TextEditingController(text: _n(s.storeCommissionPct));
  late final _own = TextEditingController(text: _n(s.courierPlatformPctOwn));
  late final _company = TextEditingController(text: _n(s.courierPlatformPctCompany));
  late final _wage = TextEditingController(text: _n(s.companyCourierDailyWage));
  late final _holdMin = TextEditingController(text: '${s.modifiedOrderTimeoutMinutes}');
  late final _freeOffers = TextEditingController(text: '${s.freeOffersPer30Days}');
  late final _newDays = TextEditingController(text: '${s.newStoreDays}');
  late final _hours = TextEditingController(text: s.workingHours);
  late final _terms = TextEditingController(text: s.termsText);

  late final _minAndroid = TextEditingController(text: _build(s.customerMinBuildAndroid));
  late final _minIos = TextEditingController(text: _build(s.customerMinBuildIos));
  late final _urlAndroid = TextEditingController(text: s.customerUpdateUrlAndroid);
  late final _urlIos = TextEditingController(text: s.customerUpdateUrlIos);

  late final _minStore = TextEditingController(text: _build(s.storeMinBuildAndroid));
  late final _urlStore = TextEditingController(text: s.storeUpdateUrlAndroid);
  late final _minCourier = TextEditingController(text: _build(s.courierMinBuildAndroid));
  late final _urlCourier = TextEditingController(text: s.courierUpdateUrlAndroid);

  static String _build(int v) => v == 0 ? '' : '$v';
  static String _n(double v) => v % 1 == 0 ? v.toStringAsFixed(0) : '$v';

  /// The «حدّث التطبيق» fields; false (with a message) when they can't work as written.
  Future<bool> _readUpdateFields() async {
    String? problem;
    int build(TextEditingController c, String phone) {
      final text = c.text.trim();
      final v = text.isEmpty ? 0 : int.tryParse(text);
      if (v == null || v < 0 || v > 2000000000) problem ??= 'رقم نسخة $phone لازم يكون رقم صحيح، مثل 57';
      return v ?? 0;
    }

    void link(int build, TextEditingController c, String phone) {
      final u = Uri.tryParse(c.text.trim());
      if (build > 0 && (u == null || !u.isScheme('https') || u.host.isEmpty)) {
        problem ??= 'حط رابط التحديث لـ$phone (بيبدأ بـ https://)';
      }
    }

    final android = build(_minAndroid, 'الأندرويد');
    final ios = build(_minIos, 'الآيفون');
    link(android, _urlAndroid, 'لأندرويد');
    link(ios, _urlIos, 'لآيفون');
    final store = build(_minStore, 'تطبيق المتجر');
    final courier = build(_minCourier, 'تطبيق الكابتن');
    link(store, _urlStore, 'تطبيق المتجر');
    link(courier, _urlCourier, 'تطبيق الكابتن');
    if (problem != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(problem!)));
      return false;
    }
    final before = widget.initial;
    // only what this save starts blocking
    bool blocks(bool required, int build, bool wasRequired, int oldBuild) =>
        required && build > 0 && (!wasRequired || build != oldBuild);
    final blockAndroid =
        blocks(s.customerUpdateRequired, android, before.customerUpdateRequired, before.customerMinBuildAndroid);
    final blockIos = blocks(s.customerUpdateRequired, ios, before.customerUpdateRequired, before.customerMinBuildIos);
    final blockStore = blocks(s.storeUpdateRequired, store, before.storeUpdateRequired, before.storeMinBuildAndroid);
    final blockCourier =
        blocks(s.courierUpdateRequired, courier, before.courierUpdateRequired, before.courierMinBuildAndroid);
    if (blockAndroid || blockIos || blockStore || blockCourier) {
      final sure = await confirm(context, 'توقيف النسخ القديمة؟',
          body: [
            if (blockAndroid) 'الزبون (أندرويد): كل نسخة أقل من $android بتوقف.',
            if (blockIos) 'الزبون (آيفون): كل نسخة أقل من $ios بتوقف.',
            if (blockAndroid || blockIos) 'الزبون ما بيقدر يطلب أو يتابع طلبه لحد ما يحدّث.',
            if (blockStore) 'المتجر: كل نسخة أقل من $store بتوقف، بعد ما يخلّص طلباته الحالية.',
            if (blockCourier) 'الكابتن: كل نسخة أقل من $courier بتوقف، بعد ما يخلّص توصيلته.',
            'تأكد إنه النسخة الجديدة نازلة وبتتحمّل من الرابط.',
          ].join('\n'),
          ok: 'وقّفها',
          danger: true);
      if (!sure) return false;
    }
    s
      ..customerMinBuildAndroid = android
      ..customerMinBuildIos = ios
      ..customerUpdateUrlAndroid = _urlAndroid.text.trim()
      ..customerUpdateUrlIos = _urlIos.text.trim()
      ..storeMinBuildAndroid = store
      ..storeUpdateUrlAndroid = _urlStore.text.trim()
      ..courierMinBuildAndroid = courier
      ..courierUpdateUrlAndroid = _urlCourier.text.trim();
    return true;
  }

  Future<void> _save() async {
    if (!await _readUpdateFields() || !mounted) return;
    s
      ..platformName = _name.text.trim()
      ..slogan = _slogan.text.trim()
      ..supportWhatsapp = _whatsapp.text.trim()
      ..supportMessage = _support.text.trim()
      ..workingHours = _hours.text.trim()
      ..termsText = _terms.text.trim()
      ..storeCommissionPct = double.tryParse(_commission.text) ?? s.storeCommissionPct
      ..courierPlatformPctOwn = double.tryParse(_own.text) ?? s.courierPlatformPctOwn
      ..courierPlatformPctCompany = double.tryParse(_company.text) ?? s.courierPlatformPctCompany
      ..companyCourierDailyWage = double.tryParse(_wage.text) ?? s.companyCourierDailyWage
      ..modifiedOrderTimeoutMinutes = int.tryParse(_holdMin.text) ?? s.modifiedOrderTimeoutMinutes
      ..freeOffersPer30Days = int.tryParse(_freeOffers.text) ?? s.freeOffersPer30Days
      ..newStoreDays = (int.tryParse(_newDays.text) ?? s.newStoreDays).clamp(1, 365);
    await runAction(context, () => context.backend.saveSettings(s), success: 'تم حفظ الإعدادات');
  }

  Widget _group(String title, List<Widget> children) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Brand.orange)),
              const SizedBox(height: 10),
              ...children,
            ]),
          ),
        ),
      );

  Widget _field(TextEditingController c, String label, {String? helper, bool number = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c,
          keyboardType: number ? TextInputType.number : null,
          decoration: InputDecoration(labelText: label, helperText: helper),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return PageFrame(
      title: 'إعدادات المنصة',
      subtitle: 'كل تغيير هنا يُحفظ في سجل التعديلات. النسب الجديدة تطبّق على الطلبات الجديدة فقط.',
      actions: [FilledButton.icon(icon: const Icon(Icons.save_outlined), label: const Text('حفظ'), onPressed: _save)],
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _group('الهوية والتواصل', [
            _field(_name, 'اسم المنصة'),
            _field(_slogan, 'الشعار'),
            _field(_whatsapp, 'رقم واتساب الإدارة', helper: 'يظهر للزبائن في «المساعدة والدعم»، ويتغير بدون تحديث التطبيق'),
            _field(_support, 'رسالة الدعم'),
            _field(_hours, 'ساعات عمل التوصيل',
                helper: 'بتطلع للزبون بالقائمة الجانبية، مثال: 08:00 - 02:00. اتركها فاضية لإخفائها'),
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TextField(
                controller: _terms,
                minLines: 4,
                maxLines: 12,
                decoration: const InputDecoration(
                    labelText: 'الشروط والأحكام وسياسة الخصوصية',
                    helperText: 'بتطلع للزبون بـ«المستندات القانونية»',
                    alignLabelWithHint: true),
              ),
            ),
          ]),
          _group('العمولات والنسب', [
            _field(_commission, 'عمولة المتاجر الافتراضية %', number: true, helper: 'تُحسب على قيمة المنتجات بعد الخصم، ولا تُحسب على التوصيل'),
            _field(_own, 'حصة المنصة من أجرة الكابتن بمركبته الخاصة %', number: true,
                helper: 'الكابتن يحتفظ بأجرة التوصيل ويدفع للمنصة هذه النسبة منها'),
          ]),
          _group('الكابتن على مركبة الإدارة', [
            const Text('اختر طريقة حساب الكابتن الذي يعمل على مركبة الإدارة. يمكن تحديد قيمة خاصة لكل كابتن من صفحة الكباتن.',
                style: TextStyle(color: Brand.grey)),
            RadioGroup<String>(
              groupValue: s.companyCourierPayMode,
              onChanged: (v) => setState(() => s.companyCourierPayMode = v!),
              child: const Column(children: [
                RadioListTile(value: 'percent', title: Text('نسبة من أجرة كل توصيلة')),
                RadioListTile(
                    value: 'daily_wage',
                    title: Text('أجرة يومية ثابتة'),
                    subtitle: Text('عن كل يوم وصّل فيه طلبًا واحدًا على الأقل، وتبقى أجرة التوصيل كاملة للمنصة')),
              ]),
            ),
            if (s.companyCourierPayMode == 'percent')
              _field(_company, 'حصة المنصة من أجرة التوصيل %', number: true, helper: 'مثال: 50 = نصف الأجرة للمنصة ونصفها للكابتن')
            else
              _field(_wage, 'الأجرة اليومية (₪)', number: true),
          ]),
          _group('التسويات المالية', [
            FieldsRow(children: [
              DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: s.storeSettlementCycle,
                  decoration: const InputDecoration(labelText: 'تسوية المتاجر'),
                  items: const [
                    DropdownMenuItem(value: 'monthly', child: Text('شهرية')),
                    DropdownMenuItem(value: 'weekly', child: Text('أسبوعية')),
                  ],
                  onChanged: (v) => setState(() => s.storeSettlementCycle = v!),
                ),
              DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: s.courierSettlementCycle,
                  decoration: const InputDecoration(labelText: 'تسوية الكباتن'),
                  items: const [
                    DropdownMenuItem(value: 'monthly', child: Text('شهرية')),
                    DropdownMenuItem(value: 'weekly', child: Text('أسبوعية')),
                    DropdownMenuItem(value: 'daily', child: Text('يومية')),
                  ],
                  onChanged: (v) => setState(() => s.courierSettlementCycle = v!),
                ),
            ]),
            const SizedBox(height: 6),
            Text(
                s.courierSettlementCycle == 'daily'
                    ? 'الأسبوع من السبت إلى الجمعة. اليومية: الكابتن بيتحاسب آخر كل يوم من «عهدة الكباتن وكاش اليوم» في الميزانيات.'
                    : 'الأسبوع من السبت إلى الجمعة.',
                style: const TextStyle(color: Brand.grey, fontSize: 12.5)),
          ]),
          _group('الخدمات', [
            SwitchListTile(
              title: const Text('الدفع بالبطاقة عند الاستلام (POS)'),
              subtitle: const Text('فعّلها عندما تتوفر أجهزة الدفع مع الكباتن'),
              value: s.cardPaymentEnabled,
              onChanged: (v) => setState(() => s.cardPaymentEnabled = v),
            ),
            SwitchListTile(
              title: const Text('«بطاقاتي» في تطبيق الزبون'),
              subtitle: const Text('يظهر قسم حفظ البطاقات في قائمة الزبون'),
              value: s.savedCardsEnabled,
              onChanged: (v) => setState(() => s.savedCardsEnabled = v),
            ),
            SwitchListTile(
              title: const Text('كوبونات الخصم'),
              subtitle: const Text('خانة «كود الخصم» بصفحة الدفع. الكوبونات نفسها من «العروض والإعلانات»'),
              value: s.couponsEnabled,
              onChanged: (v) => setState(() => s.couponsEnabled = v),
            ),
            SwitchListTile(
              title: const Text('التوصيل المجاني للمتاجر'),
              subtitle: const Text('عروض «توصيل مجاني / نص السعر». بتحددها لكل متجر من «المزيد» ← «عرض التوصيل»'),
              value: s.freeDeliveryEnabled,
              onChanged: (v) => setState(() => s.freeDeliveryEnabled = v),
            ),
            SwitchListTile(
              title: const Text('خدمة إرسال الطرود للزبائن'),
              value: s.personalParcelEnabled,
              onChanged: (v) => setState(() => s.personalParcelEnabled = v),
            ),
            SwitchListTile(
              title: const Text('خدمة «اطلب كابتن» للمتاجر'),
              value: s.storeCourierRequestEnabled,
              onChanged: (v) => setState(() => s.storeCourierRequestEnabled = v),
            ),
            _field(_freeOffers, 'عدد العروض المجانية لكل متجر كل 30 يوم', number: true),
            _field(_newDays, 'المتجر بيضل بصف «جديد في ${Brand.name}» لمدة (يوم)', number: true),
          ]),
          _group('تحديث التطبيقات', [
            const Text(
                'بتطلع رسالة «في نسخة جديدة من التطبيق» لكل واحد نسخته أقدم من الرقم اللي بتحطه. '
                'رقم النسخة مكتوب بين قوسين: عند الزبون آخر «الإعدادات»، وعند المتجر والكابتن آخر صفحة الحساب. '
                'اترك الرقم فاضي لإيقاف الرسالة. المتجر والكابتن ما بتطلعلهم وقت ما يكون معهم طلب شغّال.',
                style: TextStyle(color: Brand.grey)),
            const SizedBox(height: 16),
            const Text('تطبيق الزبون', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            FieldsRow(children: [
              _field(_minAndroid, 'أندرويد: أقل نسخة مقبولة', number: true),
              _field(_urlAndroid, 'رابط التحديث للأندرويد', helper: 'رابط Google Play'),
            ]),
            FieldsRow(children: [
              _field(_minIos, 'آيفون: أقل نسخة مقبولة', number: true),
              _field(_urlIos, 'رابط التحديث للآيفون', helper: 'رابط App Store'),
            ]),
            SwitchListTile(
              title: const Text('تحديث إجباري'),
              subtitle: const Text('مطفي: بيقدر يختار «لاحقًا» وبنذكّره بعد 3 أيام. شغّال: ما بيقدر يستخدم التطبيق قبل ما يحدّث'),
              value: s.customerUpdateRequired,
              onChanged: (v) => setState(() => s.customerUpdateRequired = v),
            ),
            const Divider(height: 28),
            const Text('تطبيق المتجر', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            FieldsRow(children: [
              _field(_minStore, 'أندرويد: أقل نسخة مقبولة', number: true),
              _field(_urlStore, 'رابط التحديث للأندرويد', helper: 'رابط تنزيل ملف APK أو Google Play'),
            ]),
            SwitchListTile(
              title: const Text('تحديث إجباري'),
              value: s.storeUpdateRequired,
              onChanged: (v) => setState(() => s.storeUpdateRequired = v),
            ),
            const Divider(height: 28),
            const Text('تطبيق الكابتن', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            FieldsRow(children: [
              _field(_minCourier, 'أندرويد: أقل نسخة مقبولة', number: true),
              _field(_urlCourier, 'رابط التحديث للأندرويد', helper: 'رابط تنزيل ملف APK أو Google Play'),
            ]),
            SwitchListTile(
              title: const Text('تحديث إجباري'),
              value: s.courierUpdateRequired,
              onChanged: (v) => setState(() => s.courierUpdateRequired = v),
            ),
          ]),
          _group('الطلب المعدّل عند تعذر التواصل مع الزبون', [
            const Text(
                'عندما تقترح الإدارة تعديلًا على طلب (منتج بديل أو متجر آخر)، يبقى الطلب معلّقًا حتى يوافق الزبون. إذا لم يرد خلال المدة:',
                style: TextStyle(color: Brand.grey)),
            const SizedBox(height: 8),
            _field(_holdMin, 'مدة الانتظار (دقيقة)', number: true),
            RadioGroup<String>(
              groupValue: s.modifiedOrderTimeoutAction,
              onChanged: (v) => setState(() => s.modifiedOrderTimeoutAction = v!),
              child: const Column(children: [
                RadioListTile(value: 'cancel', title: Text('إلغاء الطلب تلقائيًا (الافتراضي)')),
                RadioListTile(value: 'keep_original', title: Text('إكمال الطلب كما كان بدون تعديل')),
              ]),
            ),
          ]),
        ]),
      ),
    );
  }
}
