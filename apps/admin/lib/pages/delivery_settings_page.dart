import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../shell.dart';

class DeliverySettingsPage extends StatelessWidget {
  const DeliverySettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return PageFrame(
      title: 'إعدادات التوصيل',
      subtitle: 'المناطق والأسعار ووسائل النقل. أي تغيير يطبّق على الطلبات الجديدة فقط.',
      actions: [
        FilledButton.icon(
          icon: const Icon(Icons.add_location_alt_outlined),
          label: const Text('إضافة منطقة'),
          onPressed: () => _editArea(context, null),
        ),
      ],
      child: Live<(List<Area>, List<DeliveryFee>, PlatformSettings)>(
        load: (b) async => (await b.areas(includeInactive: true), await b.deliveryFees(), await b.settings()),
        builder: (context, d) {
          final (areas, fees, s) = d;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('مناطق التوصيل', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 8),
            Card(
              child: Column(children: [
                for (final a in areas)
                  AdaptiveTile(
                    leading: Icon(Icons.location_on, color: a.isActive ? Brand.orange : Brand.grey),
                    title: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(a.code),
                    trailing: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                      Text(a.isActive ? 'مفعّلة' : 'متوقفة'),
                      Switch(value: a.isActive, onChanged: (v) => runAction(context, () => context.backend.saveArea(a.copyWith(isActive: v)))),
                      IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => _editArea(context, a)),
                    ]),
                  ),
              ]),
            ),
            const SizedBox(height: 20),
            _FeeMatrix(title: 'أسعار التوصيل بالماتور', vehicle: 'motorcycle', areas: areas, fees: fees),
            const SizedBox(height: 16),
            Card(
              child: SwitchListTile(
                title: const Text('تفعيل التوصيل بالسيارة', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: const Text('السيارات متاحة للتفعيل لاحقًا بقرار الإدارة. الطرود الكبيرة تُسعّر يدويًا بالاتفاق مع الزبون.'),
                value: s.carDeliveryEnabled,
                onChanged: (v) => runAction(context, () => context.backend.saveSettings(s..carDeliveryEnabled = v)),
              ),
            ),
            if (s.carDeliveryEnabled) ...[
              const SizedBox(height: 16),
              _FeeMatrix(title: 'أسعار التوصيل بالسيارة', vehicle: 'car', areas: areas, fees: fees),
            ],
            const SizedBox(height: 20),
            const Text('أوقات نظام التوزيع', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 8),
            Card(
              child: Column(children: [
                _NumberSetting('مهلة قبول الكابتن للمهمة', 'ثانية', s.courierAcceptTimeoutSeconds,
                    (v) => s.courierAcceptTimeoutSeconds = v, s),
                _NumberSetting('تنبيه الإدارة إذا لم يستجب المتجر خلال', 'ثانية', s.storeResponseAlertSeconds,
                    (v) => s.storeResponseAlertSeconds = v, s),
                _NumberSetting('إرسال الكابتن قبل جاهزية الطلب بـ', 'دقيقة', s.dispatchLeadMinutes, (v) => s.dispatchLeadMinutes = v, s),
                _NumberSetting('تنبيه تأخر المتجر بعد موعد الجاهزية بـ', 'دقيقة', s.storeDelayAlertMinutes,
                    (v) => s.storeDelayAlertMinutes = v, s),
                _NumberSetting('إشعار «الكابتن اقترب» على بعد', 'متر', s.courierNearMeters, (v) => s.courierNearMeters = v, s),
              ]),
            ),
          ]);
        },
      ),
    );
  }

  Future<void> _editArea(BuildContext context, Area? a) async {
    final name = TextEditingController(text: a?.name);
    final code = TextEditingController(text: a?.code);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(a == null ? 'منطقة جديدة' : 'تعديل المنطقة'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم المنطقة')),
          const SizedBox(height: 8),
          TextField(controller: code, decoration: const InputDecoration(labelText: 'رمز قصير (إنجليزي)', hintText: 'ARRABA')),
          if (a == null)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('بعد الإضافة حدّد أسعار التوصيل لها في الجدول ثم فعّلها.', style: TextStyle(color: Brand.grey)),
            ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
        ],
      ),
    );
    if (ok != true || name.text.trim().isEmpty || !context.mounted) return;
    final area = a?.copyWith(name: name.text.trim(), code: code.text.trim()) ??
        Area(id: 'new-${DateTime.now().microsecondsSinceEpoch}', name: name.text.trim(), code: code.text.trim().toUpperCase(), isActive: false, sortOrder: 99);
    await runAction(context, () => context.backend.saveArea(area), success: 'تم الحفظ');
  }
}

class _FeeMatrix extends StatelessWidget {
  const _FeeMatrix({required this.title, required this.vehicle, required this.areas, required this.fees});
  final String title;
  final String vehicle;
  final List<Area> areas;
  final List<DeliveryFee> fees;

  @override
  Widget build(BuildContext context) {
    final rows = <DeliveryFee>[
      for (final from in areas)
        for (final to in areas)
          ...fees.where((f) => f.fromAreaId == from.id && f.toAreaId == to.id && f.vehicleType == vehicle),
    ];
    String n(String id) => areas.where((a) => a.id == id).firstOrNull?.name ?? '';
    return Card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 4), child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
        for (final f in rows)
          AdaptiveTile(
            title: Text(f.fromAreaId == f.toAreaId ? 'داخل ${n(f.fromAreaId)}' : '${n(f.fromAreaId)} ← ${n(f.toAreaId)}'),
            subtitle: const Text('من منطقة المتجر/الاستلام إلى منطقة التسليم', style: TextStyle(fontSize: 12)),
            trailing: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
              ActionChip(
                label: Text(L.money(f.fee), style: const TextStyle(fontWeight: FontWeight.w800)),
                avatar: const Icon(Icons.edit, size: 16),
                onPressed: () async {
                  final v = await askText(context, title: 'السعر الجديد (₪)', initial: f.fee.toStringAsFixed(0));
                  final d = double.tryParse(v ?? '');
                  if (d != null && context.mounted) {
                    await runAction(context, () => context.backend.saveFee(f.copyWith(fee: d)), success: 'تم تحديث السعر للطلبات الجديدة');
                  }
                },
              ),
              Switch(value: f.isActive, onChanged: (v) => runAction(context, () => context.backend.saveFee(f.copyWith(isActive: v)))),
            ]),
          ),
      ]),
    );
  }
}

class _NumberSetting extends StatelessWidget {
  const _NumberSetting(this.label, this.unit, this.value, this.apply, this.settings);
  final String label;
  final String unit;
  final int value;
  final void Function(int) apply;
  final PlatformSettings settings;
  @override
  Widget build(BuildContext context) => ListTile(
        title: Text(label),
        trailing: ActionChip(
          label: Text('$value $unit', style: const TextStyle(fontWeight: FontWeight.w800)),
          avatar: const Icon(Icons.edit, size: 16),
          onPressed: () async {
            final v = int.tryParse(await askText(context, title: label, initial: '$value') ?? '');
            if (v != null && v > 0 && context.mounted) {
              apply(v);
              await runAction(context, () => context.backend.saveSettings(settings), success: 'تم الحفظ');
            }
          },
        ),
      );
}
