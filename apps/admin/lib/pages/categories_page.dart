import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../shell.dart';

/// «أقسام التصفح»: the sections customers browse, in two groups
/// (مطاعم / متاجر). Order, names, icons and visibility are editable here.
/// The special rows (ممول، جديد، قريب منك، قريبًا) fill themselves.
class CategoriesPage extends StatefulWidget {
  const CategoriesPage({super.key});
  @override
  State<CategoriesPage> createState() => _CategoriesPageState();
}

class _CategoriesPageState extends State<CategoriesPage> {
  String _group = 'food';

  @override
  Widget build(BuildContext context) {
    return PageFrame(
      title: 'أقسام التصفح',
      subtitle: 'الأقسام اللي بيشوفها الزبون بتطبيقه. اسحب لترتيبها، والصفوف الخاصة (ممول، جديد، قريب منك، قريبًا) بتتعبى لحالها',
      actions: [
        FilledButton.icon(
          icon: const Icon(Icons.add),
          label: const Text('إضافة قسم'),
          onPressed: () => _edit(context, null),
        ),
      ],
      child: Live<(List<StoreCategory>, List<Store>)>(
        load: (b) async => (await b.categories(), await b.adminStores()),
        builder: (context, d) {
          final (all, stores) = d;
          final list = all.where((c) => c.group == _group).toList()..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
          int count(StoreCategory c) => stores.where((s) => s.inCategory(c.id)).length;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 'food', label: Text('مطاعم'), icon: Icon(Icons.restaurant)),
                ButtonSegment(value: 'shops', label: Text('متاجر'), icon: Icon(Icons.storefront)),
              ],
              selected: {_group},
              onSelectionChanged: (v) => setState(() => _group = v.first),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  _group == 'food'
                      ? 'ترتيب صفحة المطاعم عند الزبون: البانرات ← مربعات الأقسام بصورها ← مقترحة (ممول) ← بانر ← جديد ← قريب منك ← الأقسام بالترتيب تحت ← قريبًا'
                      : 'ترتيب صفحة المتاجر عند الزبون: البانرات ← مربعات الأقسام بصورها ← مقترحة (ممول) ← بانر ← جديد ← قريب منك ← الأقسام بالترتيب تحت ← قريبًا',
                  style: const TextStyle(color: Brand.grey),
                ),
              ),
            ),
            const SizedBox(height: 8),
            ReorderableListView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              onReorder: (from, to) {
                final ids = list.map((c) => c.id).toList();
                if (to > from) to--;
                ids.insert(to, ids.removeAt(from));
                runAction(context, () => context.backend.reorderCategories(ids));
              },
              children: [
                for (final (i, c) in list.indexed)
                  Card(
                    key: ValueKey(c.id),
                    child: AdaptiveTile(
                      leading: ReorderableDragStartListener(
                        index: i,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.drag_indicator, color: Brand.grey),
                          const SizedBox(width: 8),
                          c.imageUrl != null
                              ? ProductThumb(c.imageUrl, size: 40, radius: 20)
                              : CircleAvatar(
                                  backgroundColor: c.isActive ? Brand.orangeSoft : Brand.surface,
                                  child: Icon(L.icon(c.icon), color: c.isActive ? Brand.orange : Brand.grey),
                                ),
                        ]),
                      ),
                      title: Text(c.name,
                          style: TextStyle(fontWeight: FontWeight.w700, color: c.isActive ? null : Brand.grey)),
                      subtitle: Text(count(c) == 0 ? 'ما في متاجر بعد' : '${count(c)} متجر'),
                      trailing: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, children: [
                        Tooltip(
                          message: c.isActive ? 'ظاهر للزبائن' : 'مخفي',
                          child: Switch(
                            value: c.isActive,
                            onChanged: (v) =>
                                runAction(context, () => context.backend.saveCategory(c.copyWith(isActive: v))),
                          ),
                        ),
                        IconButton(tooltip: 'تعديل', icon: const Icon(Icons.edit_outlined), onPressed: () => _edit(context, c)),
                        IconButton(
                          tooltip: 'حذف',
                          icon: const Icon(Icons.delete_outline, color: Brand.danger),
                          onPressed: () async {
                            final sure = await confirm(context, 'حذف قسم «${c.name}»؟',
                                body: 'المتاجر اللي ظاهرة فيه كقسم إضافي بتنشال منه. إذا في متاجر قسمها الأساسي هذا، لازم تنقلها أول.',
                                ok: 'حذف',
                                danger: true);
                            if (sure && context.mounted) {
                              await runAction(context, () => context.backend.deleteCategory(c.id), success: 'انحذف القسم');
                            }
                          },
                        ),
                      ]),
                    ),
                  ),
              ],
            ),
          ]);
        },
      ),
    );
  }

  Future<void> _edit(BuildContext context, StoreCategory? c) async {
    final name = TextEditingController(text: c?.name);
    final nameHe = TextEditingController(text: c?.nameHe);
    final nameEn = TextEditingController(text: c?.nameEn);
    var icon = c?.icon ?? 'storefront';
    var group = c?.group ?? _group;
    String? image = c?.imageUrl;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(c == null ? 'قسم جديد' : 'تعديل «${c.name}»'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم القسم')),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: TextField(
                        controller: nameHe,
                        textDirection: TextDirection.rtl,
                        decoration: const InputDecoration(labelText: 'الاسم بالعبري (اختياري)')),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                        controller: nameEn,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(labelText: 'الاسم بالإنجليزي (اختياري)')),
                  ),
                ]),
                const SizedBox(height: 4),
                const Text('إذا تركتهم فاضيين، الزبون بيشوف الاسم العربي.', style: TextStyle(color: Brand.grey, fontSize: 12)),
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: 'food', label: Text('مطاعم')),
                    ButtonSegment(value: 'shops', label: Text('متاجر')),
                  ],
                  selected: {group},
                  onSelectionChanged: (v) => set(() => group = v.first),
                ),
                const SizedBox(height: 12),
                const Text('صورة القسم', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Row(children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () async {
                      final b = ctx.backend;
                      final url = await pickAndUpload(ctx,
                          maxWidth: 500, upload: (bytes, type) => b.uploadHomeImage('sections', bytes, contentType: type));
                      if (url != null) set(() => image = url);
                    },
                    child: image != null
                        ? ProductThumb(image, size: 72, radius: 12)
                        : Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(color: Brand.surface, borderRadius: BorderRadius.circular(12)),
                            child: const Icon(Icons.add_photo_alternate_outlined, color: Brand.orange),
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(image == null ? 'اضغط لإضافة صورة. بدون صورة بتطلع الأيقونة.' : 'اضغط على الصورة لتغييرها',
                        style: const TextStyle(color: Brand.grey)),
                  ),
                  if (image != null)
                    TextButton(onPressed: () => set(() => image = null), child: const Text('إزالة')),
                ]),
                const SizedBox(height: 12),
                const Text('الأيقونة', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final e in L.icons.entries)
                    InkWell(
                      onTap: () => set(() => icon = e.key),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: icon == e.key ? Brand.orange : Brand.surface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(e.value, color: icon == e.key ? Colors.white : Brand.black),
                      ),
                    ),
                ]),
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
    final saved = c == null
        ? StoreCategory(
            id: '',
            slug: 'cat_${DateTime.now().millisecondsSinceEpoch}',
            name: name.text,
            nameHe: nameHe.text,
            nameEn: nameEn.text,
            icon: icon,
            group: group,
            imageUrl: image,
            sortOrder: 9000, // new sections go to the end
          )
        : c.copyWith(name: name.text, nameHe: nameHe.text, nameEn: nameEn.text, icon: icon, group: group, imageUrl: image, clearImage: image == null);
    await runAction(context, () => context.backend.saveCategory(saved), success: 'تم الحفظ');
  }
}
