import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../shell.dart';

/// Manager only: employee accounts and which sections each one may use.
class StaffPage extends StatelessWidget {
  const StaffPage({super.key});

  @override
  Widget build(BuildContext context) {
    return PageFrame(
      title: 'الموظفون والصلاحيات',
      subtitle: 'أضف موظفًا برقم هاتفه واختر الأقسام التي يعمل عليها. يدخل الموظف لوحة الإدارة بنفس الرقم.',
      actions: [
        FilledButton.icon(
            icon: const Icon(Icons.person_add_alt), label: const Text('إضافة موظف'), onPressed: () => _edit(context, null)),
      ],
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Card(
          color: Brand.orangeSoft,
          child: Padding(
            padding: EdgeInsets.all(14),
            child: Text(
                'قواعد ثابتة: الموظف يرد على الشكاوى ويغيّر حالتها ويحوّلها، لكن الإغلاق النهائي للمدير فقط. '
                'إدارة الموظفين للمدير فقط. كل تعديل يقوم به الموظف يُسجّل باسمه.'),
          ),
        ),
        const SizedBox(height: 12),
        Live<List<StaffMember>>(
          load: (b) => b.staff(),
          builder: (context, list) => list.isEmpty
              ? const Card(child: Padding(padding: EdgeInsets.all(40), child: Text('لا يوجد موظفون بعد', textAlign: TextAlign.center)))
              : Card(
                  child: Column(children: [
                    for (final m in list)
                      AdaptiveTile(
                        leading: CircleAvatar(
                            backgroundColor: m.isInvite ? Brand.surface : Brand.orangeSoft,
                            child: Icon(m.isInvite ? Icons.hourglass_top : Icons.badge_outlined, color: Brand.orange)),
                        title: Text(m.name.isEmpty ? m.phone : m.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${m.phone}${m.isInvite ? ' · بانتظار أول تسجيل دخول' : ''}', textDirection: TextDirection.ltr),
                          const SizedBox(height: 4),
                          Wrap(spacing: 4, runSpacing: 4, children: [
                            if (m.permissions.isEmpty) const Pill('بدون صلاحيات', color: Brand.grey),
                            for (final p in m.permissions) Pill(staffPermissions[p] ?? p, color: Brand.orange),
                          ]),
                        ]),
                        isThreeLine: true,
                        trailing: Wrap(children: [
                          IconButton(tooltip: 'تعديل الصلاحيات', icon: const Icon(Icons.edit_outlined), onPressed: () => _edit(context, m)),
                          IconButton(
                            tooltip: 'إزالة',
                            icon: const Icon(Icons.person_remove_outlined, color: Brand.danger),
                            onPressed: () async {
                              final ok = await confirm(context, 'إزالة ${m.name}؟',
                                  body: 'لن يتمكن من دخول لوحة الإدارة بعد الآن.', ok: 'إزالة', danger: true);
                              if (ok && context.mounted) {
                                await runAction(context, () => context.backend.removeStaff(m.isInvite ? m.phone : m.id),
                                    success: 'تمت الإزالة');
                              }
                            },
                          ),
                        ]),
                      ),
                  ]),
                ),
        ),
      ]),
    );
  }

  Future<void> _edit(BuildContext context, StaffMember? m) async {
    final name = TextEditingController(text: m?.name);
    final phone = TextEditingController(text: m?.phone);
    final perms = {...?m?.permissions};
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(m == null ? 'إضافة موظف' : 'صلاحيات ${m.name}'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم الموظف')),
                const SizedBox(height: 8),
                TextField(
                    controller: phone,
                    enabled: m == null,
                    keyboardType: TextInputType.phone,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(labelText: 'رقم الهاتف', hintText: '059xxxxxxx')),
                const SizedBox(height: 12),
                const Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text('الأقسام المسموحة', style: TextStyle(fontWeight: FontWeight.w800))),
                for (final e in staffPermissions.entries)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: perms.contains(e.key),
                    title: Text(e.value),
                    onChanged: (v) => set(() => v! ? perms.add(e.key) : perms.remove(e.key)),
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
        () => context.backend.setStaff(
            phone: phone.text.trim(),
            name: name.text.trim(),
            permissions: [for (final k in staffPermissions.keys) if (perms.contains(k)) k]),
        success: m == null ? 'تمت إضافة الموظف. يدخل لوحة الإدارة برقم هاتفه.' : 'تم حفظ الصلاحيات');
  }
}
