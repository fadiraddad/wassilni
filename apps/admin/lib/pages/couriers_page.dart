import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../shell.dart';
import 'courier_documents_section.dart';

class CouriersPage extends StatefulWidget {
  const CouriersPage({super.key});
  @override
  State<CouriersPage> createState() => _CouriersPageState();
}

class _CouriersPageState extends State<CouriersPage> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    return PageFrame(
      title: 'الكباتن',
      subtitle: 'الإدارة تعتمد الكابتن بعد التحقق من الرخصة والوثائق. الرخصة المنتهية توقف الكابتن تلقائيًا.',
      actions: [
        FilledButton.icon(icon: const Icon(Icons.person_add_alt), label: const Text('إضافة كابتن'), onPressed: () => _invite(context)),
      ],
      child: Live<(List<Courier>, PlatformSettings)>(
        load: (b) async => (await b.couriers(), await b.settings()),
        builder: (context, d) {
          final (all, settings) = d;
          final list = all.where((c) => matchesSearch(_q, [c.name, c.phone, c.vehiclePlate])).toList();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SearchBox(
              hint: 'ابحث باسم الكابتن أو رقمه أو لوحة المركبة',
              padding: const EdgeInsets.only(bottom: 12),
              onChanged: (v) => setState(() => _q = v),
            ),
            const CourierDocumentsSection(),
            if (list.isEmpty && _q.trim().isNotEmpty) NoSearchResults(_q),
            Wrap(spacing: 14, runSpacing: 14, children: [
              for (final c in list) _CourierCard(courier: c, settings: settings),
            ]),
          ]);
        },
      ),
    );
  }

  Future<void> _invite(BuildContext context) async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final plate = TextEditingController();
    final license = TextEditingController();
    DateTime? expiry;
    var vehicle = 'motorcycle';
    var owner = 'own';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('إضافة كابتن'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('بعد الحفظ أرسل له رابط تطبيق الكابتن. عند دخوله بنفس الرقم يرتبط حسابه تلقائيًا، ثم تعتمده من هنا.',
                    style: TextStyle(color: Brand.grey, fontSize: 13)),
                const SizedBox(height: 12),
                TextField(controller: name, decoration: const InputDecoration(labelText: 'الاسم الكامل')),
                const SizedBox(height: 8),
                TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'رقم الهاتف')),
                const SizedBox(height: 8),
                FieldsRow(children: [
                  DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: vehicle,
                      decoration: const InputDecoration(labelText: 'المركبة'),
                      items: const [
                        DropdownMenuItem(value: 'motorcycle', child: Text('ماتور')),
                        DropdownMenuItem(value: 'car', child: Text('سيارة')),
                      ],
                      onChanged: (v) => set(() => vehicle = v!),
                    ),
                  DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: owner,
                      decoration: const InputDecoration(labelText: 'ملكية المركبة'),
                      items: const [
                        DropdownMenuItem(value: 'own', child: Text('مركبته الخاصة')),
                        DropdownMenuItem(value: 'company', child: Text('مركبة الإدارة')),
                      ],
                      onChanged: (v) => set(() => owner = v!),
                    ),
                ]),
                const SizedBox(height: 8),
                TextField(controller: plate, decoration: const InputDecoration(labelText: 'رقم المركبة')),
                const SizedBox(height: 8),
                TextField(controller: license, decoration: const InputDecoration(labelText: 'رقم رخصة القيادة')),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(expiry == null ? 'تاريخ انتهاء الرخصة' : 'تنتهي الرخصة: ${L.date(expiry!)}'),
                  trailing: const Icon(Icons.calendar_month),
                  onTap: () async {
                    final d = await showDatePicker(
                        context: ctx,
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 3650)),
                        initialDate: DateTime.now().add(const Duration(days: 365)));
                    if (d != null) set(() => expiry = d);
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
    await runAction(
      context,
      () => context.backend.inviteCourier(
          name: name.text,
          phone: phone.text,
          vehicleType: vehicle,
          vehicleOwner: owner,
          plate: plate.text,
          licenseNumber: license.text,
          licenseExpiry: expiry),
      success: 'تمت إضافة الكابتن',
    );
  }
}

class _CourierCard extends StatelessWidget {
  const _CourierCard({required this.courier, required this.settings});
  final Courier courier;
  final PlatformSettings settings;

  @override
  Widget build(BuildContext context) {
    final c = courier;
    final b = context.backend;
    final pct = c.platformPct ?? (c.vehicleOwner == 'company' ? settings.courierPlatformPctCompany : settings.courierPlatformPctOwn);
    final wageMode = c.vehicleOwner == 'company' && settings.companyCourierPayMode == 'daily_wage';
    final expiring = c.licenseExpiry != null && c.licenseExpiry!.difference(DateTime.now()).inDays < 30;
    final (stateText, stateColor) = c.isInvite
        ? ('بانتظار تسجيل الدخول', Brand.grey)
        : !c.isApproved
            ? ('بانتظار الاعتماد', Brand.orange)
            : c.isSuspended
                ? ('موقوف', Brand.danger)
                : c.isBusy
                    ? ('في مهمة', Brand.info)
                    : c.isOnline
                        ? ('متاح', Brand.success)
                        : ('غير متصل', Brand.grey);
    return SizedBox(
      width: 330,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              CircleAvatar(
                  backgroundColor: Brand.orangeSoft,
                  child: Icon(c.vehicleType == 'car' ? Icons.directions_car : Icons.two_wheeler, color: Brand.orange)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(c.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  Text(c.phone, textDirection: TextDirection.ltr, style: const TextStyle(color: Brand.grey, fontSize: 12.5)),
                ]),
              ),
              Pill(stateText, color: stateColor),
            ]),
            const SizedBox(height: 10),
            KeyValue('المركبة', '${L.vehicle(c.vehicleType)} · ${L.vehicleOwner(c.vehicleOwner)}'),
            if (c.vehiclePlate != null) KeyValue('رقم المركبة', c.vehiclePlate!),
            wageMode
                ? KeyValue('طريقة الحساب',
                    'أجرة يومية ${L.money(c.dailyWage ?? settings.companyCourierDailyWage)}${c.dailyWage == null ? ' (افتراضية)' : ''}')
                : KeyValue('حصة المنصة من التوصيل', '${pct.toStringAsFixed(0)}%${c.platformPct == null ? ' (افتراضية)' : ''}'),
            KeyValue('الرخصة', c.licenseExpiry == null ? '-' : 'تنتهي ${L.date(c.licenseExpiry!)}',
                color: expiring ? Brand.danger : null),
            if (!c.isInvite) KeyValue('التقييم', '⭐ ${c.rating.toStringAsFixed(1)} (${c.ratingCount})'),
            if (c.suspensionReason != null && c.isSuspended) KeyValue('سبب الإيقاف', c.suspensionReason!, color: Brand.danger),
            if (!c.isInvite) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                if (!c.isApproved)
                  FilledButton(
                    onPressed: () => runAction(context, () => b.updateCourier(c.copyWith(isApproved: true, documentsStatus: 'approved')),
                        success: 'تم اعتماد الكابتن'),
                    child: const Text('اعتماد'),
                  ),
                if (c.isApproved && !c.isSuspended)
                  OutlinedButton(
                    onPressed: () async {
                      final r = await askText(context, title: 'سبب الإيقاف', ok: 'إيقاف');
                      if (r != null && context.mounted) {
                        await runAction(context, () => b.updateCourier(c.copyWith(isSuspended: true, suspensionReason: r, isOnline: false)));
                      }
                    },
                    child: const Text('إيقاف'),
                  ),
                if (c.isSuspended)
                  FilledButton.tonal(
                    onPressed: () => runAction(context, () => b.updateCourier(c.copyWith(isSuspended: false))),
                    child: const Text('إعادة تفعيل'),
                  ),
                OutlinedButton(onPressed: () => _edit(context), child: const Text('تعديل')),
                if (c.isSuspended || !c.isApproved)
                  TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: Brand.danger),
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('حذف صور الرخصة والهوية'),
                    onPressed: () => _deleteDocuments(context),
                  ),
              ]),
            ],
          ]),
        ),
      ),
    );
  }

  Future<void> _deleteDocuments(BuildContext context) async {
    final c = courier;
    final ok = await confirm(context, 'حذف صور ${c.name}؟',
        body: 'رح تنمسح صور الرخصة والهوية اللي بعتها، ورقم الرخصة ورقم الهوية. ما في رجعة. '
            'إذا رجع يشتغل، بيبعت صور جديدة من التطبيق.',
        ok: 'حذف',
        danger: true);
    if (!ok || !context.mounted) return;
    final b = context.backend;
    var n = 0;
    final done = await runAction(context, () async => n = await b.deleteCourierDocuments(c.id));
    if (done && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(n == 0 ? 'ما كان في صور محفوظة. انمسحت أرقام الرخصة والهوية.' : 'انمسحت صور ${c.name}')));
    }
  }

  Future<void> _edit(BuildContext context) async {
    final c = courier;
    final pct = TextEditingController(text: c.platformPct?.toStringAsFixed(0) ?? '');
    final wage = TextEditingController(text: c.dailyWage?.toStringAsFixed(0) ?? '');
    var owner = c.vehicleOwner;
    DateTime? expiry = c.licenseExpiry;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text('تعديل ${c.name}'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: owner,
              decoration: const InputDecoration(labelText: 'ملكية المركبة'),
              items: const [
                DropdownMenuItem(value: 'own', child: Text('مركبته الخاصة')),
                DropdownMenuItem(value: 'company', child: Text('مركبة الإدارة')),
              ],
              onChanged: (v) => set(() => owner = v!),
            ),
            const SizedBox(height: 8),
            TextField(
                controller: pct,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'نسبة خاصة للمنصة %', helperText: 'فارغ = النسبة العامة')),
            if (owner == 'company')
              TextField(
                  controller: wage,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'أجرة يومية خاصة (₪)', helperText: 'تُستخدم عند اختيار «أجرة يومية» في الإعدادات. فارغ = العامة')),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(expiry == null ? 'تاريخ انتهاء الرخصة' : 'تنتهي الرخصة: ${L.date(expiry!)}'),
              subtitle: const Text('عند تجديد الرخصة حدّث التاريخ ثم أعد التفعيل'),
              trailing: const Icon(Icons.calendar_month),
              onTap: () async {
                final d = await showDatePicker(
                    context: ctx,
                    firstDate: DateTime.now().subtract(const Duration(days: 365)),
                    lastDate: DateTime.now().add(const Duration(days: 3650)),
                    initialDate: expiry ?? DateTime.now());
                if (d != null) set(() => expiry = d);
              },
            ),
          ]),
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
        () => context.backend.updateCourier(c.copyWith(
            vehicleOwner: owner,
            platformPct: double.tryParse(pct.text),
            clearPct: pct.text.trim().isEmpty,
            dailyWage: double.tryParse(wage.text),
            clearWage: wage.text.trim().isEmpty,
            licenseExpiry: expiry)),
        success: 'تم الحفظ');
  }
}
