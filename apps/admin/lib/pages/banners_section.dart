import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../shell.dart';

/// «بانرات الصفحة الرئيسية»: the sliding pictures at the top of the customer home.
class BannersSection extends StatelessWidget {
  const BannersSection({super.key});

  static const _groups = {'food': 'المطاعم', 'shops': 'المتاجر', 'all': 'الاثنين'};
  static const _places = {'top': 'فوق (أول الصفحة)', 'bottom': 'تحت (بعد المقترحة)'};

  @override
  Widget build(BuildContext context) {
    return Live<(List<HomeBanner>, List<Store>)>(
      load: (b) async => (await b.homeBanners(), await b.adminStores()),
      builder: (context, d) {
        final (banners, stores) = d;
        final list = [...banners]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
        String storeName(String? id) => stores.where((s) => s.id == id).firstOrNull?.name ?? '';
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Expanded(
              child: Text('بانرات الصفحة الرئيسية', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ),
            FilledButton.icon(
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: const Text('بانر جديد'),
              onPressed: () => _edit(context, null, stores, list.length),
            ),
          ]),
          const Padding(
            padding: EdgeInsets.only(top: 4, bottom: 8),
            child: Text('صور بتتقلب لحالها بصفحة الزبون: كل بانر لفّة بصورته ومتجره. اختار لكل واحد «فوق» (أول الصفحة) أو «تحت» (بعد المقترحة). المقاس الأفضل 1000×800. لحد ما تضيف بانرات، الزبون بيشوف صورنا البرتقالية الجاهزة.',
                style: TextStyle(color: Brand.grey)),
          ),
          Card(
            child: list.isEmpty
                ? const Padding(padding: EdgeInsets.all(20), child: Text('ما في بانرات لسا. اضغط «بانر جديد» وارفع أول صورة.'))
                : Column(children: [
                    for (final bn in list)
                      AdaptiveTile(
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: SizedBox(
                            width: 96,
                            height: 48,
                            child: bn.imageUrl.startsWith('http') || bn.imageUrl.startsWith('data:')
                                ? FittedBox(
                                    fit: BoxFit.cover,
                                    clipBehavior: Clip.hardEdge,
                                    child: ProductThumb(bn.imageUrl, size: 96, radius: 0, icon: Icons.campaign_outlined))
                                : Container(color: Brand.orange, child: const Icon(Icons.campaign_outlined, color: Colors.white)),
                          ),
                        ),
                        title: Text(bn.title?.isNotEmpty == true ? bn.title! : 'بدون عنوان',
                            style: TextStyle(fontWeight: FontWeight.w700, color: bn.isActive ? null : Brand.grey)),
                        subtitle: Text([
                          'بصفحة ${_groups[bn.group]}',
                          bn.placement == 'bottom' ? 'تحت' : 'فوق',
                          if (bn.storeId != null) 'بيفتح ${storeName(bn.storeId)}',
                          if (bn.endsAt != null) 'لغاية ${L.date(bn.endsAt!)}',
                        ].join(' · ')),
                        trailing: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, children: [
                          Switch(
                            value: bn.isActive,
                            onChanged: (v) => runAction(context, () => context.backend.saveBanner(bn.copyWith(isActive: v))),
                          ),
                          IconButton(
                              tooltip: 'تعديل',
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => _edit(context, bn, stores, list.length)),
                          IconButton(
                            tooltip: 'حذف',
                            icon: const Icon(Icons.delete_outline, color: Brand.danger),
                            onPressed: () async {
                              if (await confirm(context, 'حذف البانر؟', ok: 'حذف', danger: true) && context.mounted) {
                                await runAction(context, () => context.backend.deleteBanner(bn.id), success: 'انحذف البانر');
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

  Future<void> _edit(BuildContext context, HomeBanner? bn, List<Store> stores, int count) async {
    final title = TextEditingController(text: bn?.title);
    final titleHe = TextEditingController(text: bn?.titleHe);
    final titleEn = TextEditingController(text: bn?.titleEn);
    var imageHe = bn?.imageUrlHe;
    var imageEn = bn?.imageUrlEn;
    final order = TextEditingController(text: '${bn?.sortOrder ?? count + 1}');
    var image = bn?.imageUrl ?? '';
    var group = bn?.group ?? 'all';
    var placement = bn?.placement ?? 'top';
    String? storeId = bn?.storeId;
    DateTime? endsAt = bn?.endsAt;
    final active = stores;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(bn == null ? 'بانر جديد' : 'تعديل البانر'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () async {
                    final b = ctx.backend;
                    final url = await pickAndUpload(ctx,
                        upload: (bytes, type) => b.uploadHomeImage('banners', bytes, contentType: type));
                    if (url != null) set(() => image = url);
                  },
                  child: AspectRatio(
                    aspectRatio: 5 / 4, // same shape the customer app shows
                    child: Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(color: Brand.surface, borderRadius: BorderRadius.circular(12)),
                      child: image.startsWith('http') || image.startsWith('data:')
                          ? LayoutBuilder(
                              builder: (_, c) => FittedBox(
                                  fit: BoxFit.cover,
                                  clipBehavior: Clip.hardEdge,
                                  child: ProductThumb(image, size: c.maxWidth, radius: 0)))
                          : const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              Icon(Icons.add_photo_alternate_outlined, size: 40, color: Brand.orange),
                              Text('اضغط لاختيار صورة'),
                              Text('أفضل مقاس 1000×800', style: TextStyle(color: Brand.grey, fontSize: 12)),
                            ]),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(controller: title, decoration: const InputDecoration(labelText: 'عنوان (اختياري، للإدارة)')),
                const SizedBox(height: 4),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  initiallyExpanded: imageHe != null || imageEn != null,
                  title: const Text('نسخة بالعبري والإنجليزي (اختياري)', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: const Text('إذا البانر فيه كتابة، ارفع نفس الإعلان مكتوب بالعبري أو الإنجليزي. '
                      'الزبون اللي لغته عبري أو إنجليزي بيشوفه، وإذا ما في بيشوف العربي.',
                      style: TextStyle(color: Brand.grey, fontSize: 12)),
                  children: [
                    for (final (lang, label) in const [('he', 'صورة بالعبري'), ('en', 'صورة بالإنجليزي')])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () async {
                              final b = ctx.backend;
                              final url = await pickAndUpload(ctx,
                                  upload: (bytes, type) => b.uploadHomeImage('banners', bytes, contentType: type));
                              if (url != null) set(() => lang == 'he' ? imageHe = url : imageEn = url);
                            },
                            child: (lang == 'he' ? imageHe : imageEn) != null
                                ? ProductThumb(lang == 'he' ? imageHe : imageEn, size: 64, radius: 10)
                                : Container(
                                    width: 64,
                                    height: 64,
                                    decoration: BoxDecoration(color: Brand.surface, borderRadius: BorderRadius.circular(10)),
                                    child: const Icon(Icons.add_photo_alternate_outlined, color: Brand.orange),
                                  ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: lang == 'he' ? titleHe : titleEn,
                              decoration: InputDecoration(labelText: '$label · عنوان (اختياري)'),
                            ),
                          ),
                          if ((lang == 'he' ? imageHe : imageEn) != null)
                            IconButton(
                              tooltip: 'إزالة الصورة',
                              icon: const Icon(Icons.close),
                              onPressed: () => set(() => lang == 'he' ? imageHe = null : imageEn = null),
                            ),
                        ]),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String?>(
                  initialValue: storeId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'لما الزبون يضغط عليه بيفتح'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('ولا متجر')),
                    for (final s in active) DropdownMenuItem(value: s.id, child: Text(s.name)),
                  ],
                  onChanged: (v) => set(() => storeId = v),
                ),
                const SizedBox(height: 12),
                const Text('بيطلع بصفحة', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [for (final e in _groups.entries) ButtonSegment(value: e.key, label: Text(e.value))],
                  selected: {group},
                  onSelectionChanged: (v) => set(() => group = v.first),
                ),
                const SizedBox(height: 12),
                const Text('مكانه بالصفحة', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [for (final e in _places.entries) ButtonSegment(value: e.key, label: Text(e.value))],
                  selected: {placement},
                  onSelectionChanged: (v) => set(() => placement = v.first),
                ),
                const SizedBox(height: 12),
                TextField(
                    controller: order,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'الترتيب (الأصغر أول)')),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event_outlined),
                  title: Text(endsAt == null ? 'بدون تاريخ انتهاء' : 'بينتهي ${L.date(endsAt!)}'),
                  trailing: endsAt == null
                      ? null
                      : IconButton(icon: const Icon(Icons.close), onPressed: () => set(() => endsAt = null)),
                  onTap: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                      initialDate: endsAt ?? DateTime.now().add(const Duration(days: 7)),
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
    if (image.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('لازم تختار صورة للبانر')));
      return;
    }
    final saved = HomeBanner(
      id: bn?.id ?? '',
      imageUrl: image,
      imageUrlHe: imageHe,
      imageUrlEn: imageEn,
      title: title.text.trim().isEmpty ? null : title.text.trim(),
      titleHe: titleHe.text.trim().isEmpty ? null : titleHe.text.trim(),
      titleEn: titleEn.text.trim().isEmpty ? null : titleEn.text.trim(),
      storeId: storeId,
      group: group,
      placement: placement,
      sortOrder: int.tryParse(order.text) ?? 0,
      isActive: bn?.isActive ?? true,
      startsAt: bn?.startsAt,
      endsAt: endsAt,
    );
    await runAction(context, () => context.backend.saveBanner(saved), success: 'تم الحفظ');
  }
}
