import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../shell.dart';

/// «كوبونات الخصم» on the offers page: codes customers type at checkout.
class CouponsSection extends StatelessWidget {
  const CouponsSection({super.key});

  @override
  Widget build(BuildContext context) {
    return Live<(List<Coupon>, List<Store>, PlatformSettings)>(
      load: (b) async => (await b.adminCoupons(), await b.adminStores(), await b.settings()),
      builder: (context, d) {
        final (list, stores, settings) = d;
        String storeName(String? id) => stores.where((s) => s.id == id).firstOrNull?.name ?? 'متجر';
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Expanded(child: Text('كوبونات الخصم', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
            FilledButton.icon(
              onPressed: () => editCoupon(context, null, stores),
              icon: const Icon(Icons.add),
              label: const Text('كوبون جديد'),
            ),
          ]),
          const SizedBox(height: 4),
          Text(
            settings.couponsEnabled
                ? 'الزبون بيكتب الكود بصفحة الدفع. كل كوبون بتحدد مين بيدفع خصمه: المنصة أو المتجر.'
                : 'الكوبونات مطفية. الزبائن ما بيشوفوا خانة الكود لحد ما تشغّلها من «إعدادات المنصة» ← «الخدمات».',
            style: TextStyle(color: settings.couponsEnabled ? Brand.grey : Brand.orange, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Card(
            child: list.isEmpty
                ? const Padding(padding: EdgeInsets.all(20), child: Text('ما في كوبونات لسا. اضغط «كوبون جديد».'))
                : Column(children: [
                    for (final c in list)
                      AdaptiveTile(
                        leading: CircleAvatar(
                          backgroundColor: Brand.orangeSoft,
                          child: Icon(c.kind == 'free_delivery' ? Icons.delivery_dining : Icons.confirmation_number_outlined,
                              color: Brand.orange),
                        ),
                        title: Text('${c.code} · ${c.describe}',
                            style: TextStyle(fontWeight: FontWeight.w700, color: c.isActive ? null : Brand.grey)),
                        subtitle: Text([
                          if (c.title?.isNotEmpty == true) c.title!,
                          c.storeId == null ? 'كل المتاجر' : storeName(c.storeId),
                          if (c.minOrder > 0) 'من ${L.money(c.minOrder)}',
                          if (c.newCustomersOnly) 'الطلب الأول بس',
                          'على حساب ${c.fundedBy == 'store' ? 'المتجر' : 'المنصة'}',
                          'استُخدم ${c.used}${c.maxUses != null ? ' من ${c.maxUses}' : ''}',
                          if (c.endsAt != null) 'لغاية ${L.date(c.endsAt!)}',
                        ].join(' · ')),
                        trailing: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, children: [
                          Switch(
                            value: c.isActive,
                            onChanged: (v) => runAction(context, () => context.backend.saveCoupon(c.copyWith(isActive: v))),
                          ),
                          IconButton(
                              tooltip: 'تعديل',
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => editCoupon(context, c, stores)),
                          IconButton(
                            tooltip: 'حذف',
                            icon: const Icon(Icons.delete_outline, color: Brand.danger),
                            onPressed: () async {
                              if (await confirm(context, 'بدك تحذف الكود ${c.code}؟', ok: 'حذف', danger: true) &&
                                  context.mounted) {
                                await runAction(context, () => context.backend.deleteCoupon(c.id));
                              }
                            },
                          ),
                        ]),
                      ),
                  ]),
          ),
        ]);
      },
    );
  }
}

Future<void> editCoupon(BuildContext context, Coupon? c, List<Store> stores) async {
  final code = TextEditingController(text: c?.code);
  final title = TextEditingController(text: c?.title);
  String fmt(double? v) => v == null || v == 0 ? '' : (v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v');
  final value = TextEditingController(text: fmt(c?.value));
  final maxDisc = TextEditingController(text: fmt(c?.maxDiscount));
  final minOrder = TextEditingController(text: fmt(c?.minOrder));
  final maxUses = TextEditingController(text: c?.maxUses?.toString() ?? '');
  final perCustomer = TextEditingController(text: '${c?.perCustomerLimit ?? 1}');
  var kind = c?.kind ?? 'amount';
  String? storeId = c?.storeId;
  var fundedBy = c?.fundedBy ?? 'platform';
  var newOnly = c?.newCustomersOnly ?? false;
  DateTime? endsAt = c?.endsAt;
  final active = [for (final s in stores) if (s.isApproved) s];

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(c == null ? 'كوبون جديد' : 'تعديل الكوبون'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(
                controller: code,
                textCapitalization: TextCapitalization.characters,
                textDirection: TextDirection.ltr,
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9_-]')), LengthLimitingTextInputFormatter(20)],
                decoration: const InputDecoration(labelText: 'الكود (إنجليزي وأرقام)', hintText: 'WELCOME10'),
              ),
              const SizedBox(height: 10),
              TextField(controller: title, decoration: const InputDecoration(labelText: 'اسم العرض (اختياري)')),
              const SizedBox(height: 14),
              const Text('نوع الخصم', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'amount', label: Text('مبلغ ₪')),
                  ButtonSegment(value: 'percent', label: Text('نسبة %')),
                  ButtonSegment(value: 'free_delivery', label: Text('توصيل مجاني')),
                ],
                selected: {kind},
                onSelectionChanged: (v) => set(() => kind = v.first),
              ),
              if (kind != 'free_delivery') ...[
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: value,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: kind == 'percent' ? 'النسبة %' : 'المبلغ ₪'),
                    ),
                  ),
                  if (kind == 'percent') ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: maxDisc,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'أعلى خصم ₪ (اختياري)'),
                      ),
                    ),
                  ],
                ]),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: minOrder,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'أقل قيمة للطلب ₪ (اختياري)'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String?>(
                initialValue: storeId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'لأي متجر؟'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('كل المتاجر')),
                  for (final s in active) DropdownMenuItem(value: s.id, child: Text(s.name)),
                ],
                onChanged: (v) => set(() {
                  storeId = v;
                  if (v == null) fundedBy = 'platform';
                }),
              ),
              const SizedBox(height: 14),
              const Text('مين بيدفع الخصم؟', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: [
                  const ButtonSegment(value: 'platform', label: Text('المنصة')),
                  ButtonSegment(value: 'store', label: const Text('المتجر'), enabled: storeId != null),
                ],
                selected: {fundedBy},
                onSelectionChanged: (v) => set(() => fundedBy = v.first),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('المتجر والكابتن بياخدوا حقهم كامل، والخصم بينحسب على اللي اخترته بالتسوية.',
                    style: TextStyle(color: Brand.grey, fontSize: 12.5)),
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: maxUses,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'عدد المرات الكلي (اختياري)'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: perCustomer,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'لكل زبون كم مرة'),
                  ),
                ),
              ]),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: newOnly,
                onChanged: (v) => set(() => newOnly = v),
                title: const Text('للزبائن الجداد بس (أول طلب)'),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_outlined),
                title: Text(endsAt == null ? 'بدون تاريخ انتهاء' : 'بينتهي ${L.date(endsAt!)}'),
                trailing:
                    endsAt == null ? null : IconButton(icon: const Icon(Icons.close), onPressed: () => set(() => endsAt = null)),
                onTap: () async {
                  final d = await showDatePicker(
                    context: ctx,
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 365)),
                    initialDate: endsAt ?? DateTime.now().add(const Duration(days: 30)),
                  );
                  if (d != null) set(() => endsAt = DateTime(d.year, d.month, d.day, 23, 59));
                },
              ),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  double? num(TextEditingController t) => double.tryParse(t.text.trim());
  final saved = Coupon(
    id: c?.id ?? '',
    code: code.text.trim().toUpperCase(),
    title: title.text.trim().isEmpty ? null : title.text.trim(),
    kind: kind,
    value: kind == 'free_delivery' ? 0 : (num(value) ?? 0),
    maxDiscount: kind == 'percent' ? num(maxDisc) : null,
    minOrder: num(minOrder) ?? 0,
    storeId: storeId,
    newCustomersOnly: newOnly,
    maxUses: int.tryParse(maxUses.text.trim()),
    perCustomerLimit: (int.tryParse(perCustomer.text.trim()) ?? 1).clamp(1, 1000),
    fundedBy: storeId == null ? 'platform' : fundedBy,
    endsAt: endsAt,
    isActive: c?.isActive ?? true,
  );
  if (saved.code.length < 3) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('الكود لازم يكون 3 أحرف أو أكثر')));
    return;
  }
  await runAction(context, () => context.backend.saveCoupon(saved), success: 'تم حفظ الكوبون');
}

/// Store card «المزيد» ← «عرض التوصيل»: free or half-price delivery for this store.
Future<void> editDeliveryOffer(BuildContext context, Store s) async {
  final b = context.backend;
  final current = (await b.deliveryOffers()).where((o) => o.storeId == s.id).firstOrNull;
  final settings = await b.settings();
  if (!context.mounted) return;
  var kind = current?.kind ?? 'none';
  var fundedBy = current?.fundedBy ?? 'store';
  final min = TextEditingController(
      text: current == null || current.minOrder == 0 ? '' : current.minOrder.toStringAsFixed(0));
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text('عرض التوصيل · ${s.name}'),
        content: SizedBox(
          width: 440,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (!settings.freeDeliveryEnabled)
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Text('الخدمة مطفية: الزبائن ما بيشوفوا العرض لحد ما تشغّل «التوصيل المجاني للمتاجر» من إعدادات المنصة.',
                    style: TextStyle(color: Brand.orange, fontWeight: FontWeight.w600)),
              ),
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 'none', label: Text('بدون')),
                ButtonSegment(value: 'free', label: Text('توصيل مجاني')),
                ButtonSegment(value: 'half', label: Text('نص السعر')),
              ],
              selected: {kind},
              onSelectionChanged: (v) => set(() => kind = v.first),
            ),
            if (kind != 'none') ...[
              const SizedBox(height: 12),
              TextField(
                controller: min,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'للطلبات فوق ₪ (اتركها فاضية = كل الطلبات)'),
              ),
              const SizedBox(height: 12),
              const Text('مين بيدفع أجرة التوصيل؟', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'store', label: Text('المتجر')),
                  ButtonSegment(value: 'platform', label: Text('المنصة')),
                ],
                selected: {fundedBy},
                onSelectionChanged: (v) => set(() => fundedBy = v.first),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('الكابتن بياخد أجرته كاملة دايمًا.', style: TextStyle(color: Brand.grey, fontSize: 12.5)),
              ),
            ],
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  await runAction(
    context,
    () => b.saveDeliveryOffer(
        s.id,
        kind == 'none'
            ? null
            : StoreDeliveryOffer(
                storeId: s.id, kind: kind, minOrder: double.tryParse(min.text.trim()) ?? 0, fundedBy: fundedBy)),
    success: 'تم الحفظ',
  );
}
