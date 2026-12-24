import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../shell.dart';
import 'coupons_section.dart';

class StoresPage extends StatefulWidget {
  const StoresPage({super.key});
  @override
  State<StoresPage> createState() => _StoresPageState();
}

class _StoresPageState extends State<StoresPage> {
  String _filter = 'all';
  String _q = '';

  @override
  Widget build(BuildContext context) {
    return PageFrame(
      title: 'المتاجر',
      subtitle: 'الإدارة تتحكم بصفحة المتجر والمنتجات والأسعار، وتوافق على أي منتج جديد',
      actions: [
        FilledButton.icon(
          icon: const Icon(Icons.add_business_outlined),
          label: const Text('إضافة متجر'),
          onPressed: () => showStoreEditor(context, null),
        ),
      ],
      child: Live<(List<Store>, List<Product>, List<Area>, List<StoreCategory>)>(
        load: (b) async =>
            (await b.adminStores(), await b.adminProducts(approvalStatus: 'pending'), await b.areas(includeInactive: true), await b.categories()),
        builder: (context, d) {
          final (stores, pending, areas, cats) = d;
          final areaName = {for (final a in areas) a.id: a.name};
          final catName = {for (final c in cats) c.id: c.name};
          final shown = stores.where((s) => switch (_filter) {
                'open' => s.isOpen && s.isApproved && !s.isSuspended,
                'pending' => !s.isApproved,
                'suspended' => s.isSuspended,
                'soon' => s.isComingSoon,
                _ => true,
              }).where((s) => matchesSearch(_q, [
                s.name,
                s.phone,
                s.description,
                areaName[s.areaId],
                for (final c in s.categoryIds) catName[c],
              ])).toList();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (pending.isNotEmpty) ...[
              Card(
                color: Brand.orangeSoft,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('منتجات جديدة بانتظار موافقتك (${pending.length})', style: const TextStyle(fontWeight: FontWeight.w800)),
                    for (final p in pending)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${p.name} — ${L.money(p.price)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text('${stores.where((s) => s.id == p.storeId).firstOrNull?.name ?? ''} · ${p.description ?? ''}',
                              style: const TextStyle(color: Brand.grey)),
                          const SizedBox(height: 6),
                          Wrap(spacing: 6, children: [
                            FilledButton(
                                onPressed: () =>
                                    runAction(context, () => context.backend.reviewProduct(p.id, true), success: 'تم نشر المنتج'),
                                child: const Text('موافقة')),
                            OutlinedButton(
                                onPressed: () async {
                                  final r = await askText(context, title: 'سبب الرفض', required: false, ok: 'رفض');
                                  if (r != null && context.mounted) {
                                    await runAction(context, () => context.backend.reviewProduct(p.id, false, reason: r));
                                  }
                                },
                                child: const Text('رفض')),
                          ]),
                        ]),
                      ),
                  ]),
                ),
              ),
              const SizedBox(height: 16),
            ],
            SearchBox(
              hint: 'ابحث باسم المتجر أو رقمه أو المنطقة',
              padding: const EdgeInsets.only(bottom: 10),
              onChanged: (v) => setState(() => _q = v),
            ),
            Wrap(spacing: 8, children: [
              for (final (k, label) in [('all', 'الكل'), ('open', 'مفتوحة الآن'), ('pending', 'بانتظار الاعتماد'), ('suspended', 'موقوفة'), ('soon', 'قريبًا')])
                ChoiceChip(label: Text(label), selected: _filter == k, onSelected: (_) => setState(() => _filter = k)),
            ]),
            const SizedBox(height: 12),
            if (shown.isEmpty && _q.trim().isNotEmpty) NoSearchResults(_q),
            Wrap(spacing: 14, runSpacing: 14, children: [
              for (final s in shown)
                _StoreCard(
                    store: s,
                    areaName: areas.where((a) => a.id == s.areaId).firstOrNull?.name ?? '',
                    categoryName: cats.where((c) => c.id == s.categoryId).firstOrNull?.name ?? ''),
            ]),
          ]);
        },
      ),
    );
  }
}

class _StoreCard extends StatelessWidget {
  const _StoreCard({required this.store, required this.areaName, required this.categoryName});
  final Store store;
  final String areaName;
  final String categoryName;

  @override
  Widget build(BuildContext context) {
    final s = store;
    return SizedBox(
      width: 320,
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StoreProductsPage(store: s))),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                CircleAvatar(backgroundColor: Brand.orangeSoft, child: Icon(L.categoryIcon(s.categorySlug), color: Brand.orange)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    Text('$categoryName · $areaName', style: const TextStyle(color: Brand.grey, fontSize: 12.5)),
                  ]),
                ),
                IconButton(
                  tooltip: 'مواعيد الدوام',
                  icon: Icon(Icons.schedule, color: s.hoursEnabled ? Brand.orange : null),
                  onPressed: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => StoreHoursScreen(storeId: s.id, hoursEnabled: s.hoursEnabled, storeName: s.name))),
                ),
                IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => showStoreEditor(context, s)),
                PopupMenuButton<String>(
                  tooltip: 'المزيد',
                  onSelected: (v) => _storeMore(context, s, v),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'sales', child: ListTile(leading: Icon(Icons.bar_chart), title: Text('المبيعات'))),
                    PopupMenuItem(value: 'holidays', child: ListTile(leading: Icon(Icons.event_busy), title: Text('أيام العطلة'))),
                    PopupMenuItem(value: 'logo', child: ListTile(leading: Icon(Icons.storefront), title: Text('شعار المتجر'))),
                    PopupMenuItem(value: 'cover', child: ListTile(leading: Icon(Icons.panorama_outlined), title: Text('صورة الغلاف'))),
                    PopupMenuItem(value: 'delivery', child: ListTile(leading: Icon(Icons.delivery_dining), title: Text('عرض التوصيل'))),
                  ],
                ),
              ]),
              const SizedBox(height: 10),
              Wrap(spacing: 6, runSpacing: 6, children: [
                if (!s.isApproved) const Pill('بانتظار الاعتماد', color: Brand.orange),
                if (s.isSuspended) const Pill('موقوف', color: Brand.danger),
                if (s.isApproved && !s.isSuspended)
                  InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => changeStoreStatus(context,
                        storeId: s.id, status: s.status, hoursEnabled: s.hoursEnabled, storeName: s.name),
                    child: Pill('${s.statusLabel} ▾',
                        color: s.isOpen ? Brand.success : (s.isBusy ? Brand.orange : Brand.grey)),
                  ),
                if (s.isFeatured) const Pill('ممول', color: Brand.orange, icon: Icons.campaign_outlined),
                if (s.isComingSoon) const Pill('قريبًا', color: Brand.info, icon: Icons.schedule),
                Pill('⭐ ${s.rating.toStringAsFixed(1)}', color: Brand.black),
                Pill('${s.completedOrders} طلب', color: Brand.info),
                Pill('عمولة ${s.commissionPct == null ? 'افتراضية' : '${s.commissionPct!.toStringAsFixed(0)}%'}', color: Brand.grey),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

Future<void> showStoreEditor(BuildContext context, Store? store) async {
  final b = context.backend;
  final areas = await b.areas(includeInactive: true);
  final cats = await b.categories();
  if (!context.mounted) return;
  if (areas.isEmpty || cats.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(areas.isEmpty ? 'أضف منطقة توصيل أولًا من «إعدادات التوصيل»' : 'أضف تصنيفًا للمتاجر أولًا')));
    return;
  }
  final name = TextEditingController(text: store?.name);
  final desc = TextEditingController(text: store?.description);
  final phone = TextEditingController(text: store?.phone);
  final address = TextEditingController(text: store?.addressText);
  final prep = TextEditingController(text: '${store?.avgPrepMinutes ?? 20}');
  final commission = TextEditingController(text: store?.commissionPct?.toStringAsFixed(0) ?? '');
  final ownerName = TextEditingController();
  final ownerPhone = TextEditingController();
  String groupLabel(StoreCategory c) => c.group == 'food' ? 'مطاعم' : 'متاجر';
  var categoryId = store?.categoryId ?? cats.first.id;
  final extra = {...?store?.extraCategoryIds};
  var soon = store?.isComingSoon ?? false;
  var areaId = store?.areaId ?? areas.first.id;
  var served = {...?store?.servedAreaIds, if (store == null) ...areas.map((a) => a.id)};
  var approved = store?.isApproved ?? true;
  var suspended = store?.isSuspended ?? false;
  var featured = store?.isFeatured ?? false;
  var pickup = store?.pickupEnabled ?? true;
  var scheduled = store?.scheduledOrdersEnabled ?? false;
  var open = store?.isOpen ?? false;

  var deleteAsked = false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(store == null ? 'إضافة متجر' : 'تعديل ${store.name}'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم المتجر')),
              const SizedBox(height: 8),
              TextField(controller: desc, decoration: const InputDecoration(labelText: 'وصف قصير')),
              const SizedBox(height: 8),
              // Stacked on a phone: side by side the two menus were too narrow and their text overlapped.
              LayoutBuilder(builder: (context, c) {
                final catField = DropdownButtonFormField<String>(
                  initialValue: categoryId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'القسم الأساسي'),
                  items: [
                    for (final c in cats)
                      DropdownMenuItem(
                          value: c.id,
                          child: Text('${groupLabel(c)} · ${c.name}${c.isActive ? '' : ' (مخفي)'}',
                              maxLines: 1, overflow: TextOverflow.ellipsis))
                  ],
                  onChanged: (v) => set(() {
                    categoryId = v!;
                    extra.remove(v);
                  }),
                );
                final areaField = DropdownButtonFormField<String>(
                  initialValue: areaId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'منطقة المتجر'),
                  items: [
                    for (final a in areas)
                      DropdownMenuItem(value: a.id, child: Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis))
                  ],
                  onChanged: (v) => set(() => areaId = v!),
                );
                if (c.maxWidth < 440) return Column(children: [catField, const SizedBox(height: 8), areaField]);
                return Row(children: [Expanded(child: catField), const SizedBox(width: 8), Expanded(child: areaField)]);
              }),
              const SizedBox(height: 8),
              const Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text('يظهر كمان بأقسام:', style: TextStyle(fontWeight: FontWeight.w700))),
              const SizedBox(height: 4),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final c in cats.where((c) =>
                    c.id != categoryId && c.group == (cats.where((x) => x.id == categoryId).firstOrNull?.group ?? 'food')))
                  FilterChip(
                    avatar: Icon(L.icon(c.icon), size: 16),
                    label: Text(c.name),
                    selected: extra.contains(c.id),
                    onSelected: (v) => set(() => v ? extra.add(c.id) : extra.remove(c.id)),
                  ),
              ]),
              const SizedBox(height: 8),
              Align(alignment: AlignmentDirectional.centerStart, child: const Text('يوصّل إلى:')),
              Wrap(spacing: 6, children: [
                for (final a in areas)
                  FilterChip(
                    label: Text(a.name),
                    selected: served.contains(a.id) || a.id == areaId,
                    onSelected: (v) => set(() => v ? served.add(a.id) : served.remove(a.id)),
                  ),
              ]),
              const SizedBox(height: 8),
              FieldsRow(children: [
                TextField(controller: phone, decoration: const InputDecoration(labelText: 'هاتف المتجر')),
                TextField(controller: address, decoration: const InputDecoration(labelText: 'العنوان')),
              ]),
              const SizedBox(height: 8),
              FieldsRow(children: [
                TextField(
                        controller: prep,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'متوسط التجهيز (دقيقة)')),
                TextField(
                        controller: commission,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'عمولة خاصة %', helperText: 'اتركها فاضية لتنطبق العمولة العامة للمنصة', helperMaxLines: 2)),
              ]),
              const SizedBox(height: 12),
              const Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text('حساب صاحب المتجر', style: TextStyle(fontWeight: FontWeight.w800))),
              const Text('عند تسجيل الدخول بهذا الرقم في تطبيق المتجر، يرتبط الحساب بالمتجر تلقائيًا.',
                  style: TextStyle(color: Brand.grey, fontSize: 12.5)),
              const SizedBox(height: 6),
              FieldsRow(children: [
                TextField(controller: ownerName, decoration: const InputDecoration(labelText: 'اسم صاحب المتجر')),
                TextField(controller: ownerPhone, decoration: const InputDecoration(labelText: 'رقم هاتفه')),
              ]),
              const SizedBox(height: 8),
              SwitchListTile(title: const Text('معتمد'), value: approved, onChanged: (v) => set(() => approved = v)),
              SwitchListTile(title: const Text('مفتوح الآن'), value: open, onChanged: (v) => set(() => open = v)),
              SwitchListTile(title: const Text('موقوف'), value: suspended, onChanged: (v) => set(() => suspended = v)),
              SwitchListTile(
                  title: const Text('ممول (يظهر بصف «مطاعم مقترحة»)'),
                  subtitle: const Text('للمطاعم المدفوع لها إعلان'),
                  value: featured,
                  onChanged: (v) => set(() => featured = v)),
              SwitchListTile(
                  title: Text('قريبًا في ${Brand.name}'),
                  subtitle: const Text('يظهر للزبائن بصف «قريبًا» وما بيستقبل طلبات'),
                  value: soon,
                  onChanged: (v) => set(() => soon = v)),
              SwitchListTile(title: const Text('يسمح بالاستلام من المتجر'), value: pickup, onChanged: (v) => set(() => pickup = v)),
              SwitchListTile(title: const Text('يقبل الطلبات المجدولة'), value: scheduled, onChanged: (v) => set(() => scheduled = v)),
            ]),
          ),
        ),
        actions: [
          if (store != null)
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: Brand.danger),
              icon: const Icon(Icons.delete_outline),
              label: const Text('حذف المتجر'),
              onPressed: () {
                deleteAsked = true;
                Navigator.pop(ctx, false);
              },
            ),
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
        ],
      ),
    ),
  );
  if (deleteAsked && store != null && context.mounted) {
    final sure = await confirm(context, 'حذف ${store.name}؟',
        body: 'إذا كان للمتجر طلبات سابقة سيتم أرشفته: يختفي من التطبيقات ويبقى سجله المالي. وإلا يُحذف نهائيًا مع منتجاته.',
        ok: 'حذف',
        danger: true);
    if (sure && context.mounted) {
      String? result;
      final done = await runAction(context, () async => result = await b.deleteStore(store.id));
      if (done && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(result == 'archived' ? 'تمت أرشفة المتجر (لديه طلبات سابقة)' : 'تم حذف المتجر نهائيًا')));
      }
    }
    return;
  }
  if (ok != true || !context.mounted) return;
  final s = (store ??
          Store(id: 'new-${DateTime.now().microsecondsSinceEpoch}', name: '', areaId: areaId, createdAt: DateTime.now()))
      .copyWith(
    name: name.text.trim(),
    description: desc.text.trim(),
    categoryId: categoryId,
    areaId: areaId,
    servedAreaIds: {...served, areaId}.toList(),
    phone: phone.text.trim(),
    addressText: address.text.trim(),
    avgPrepMinutes: int.tryParse(prep.text) ?? 20,
    commissionPct: double.tryParse(commission.text),
    clearCommission: commission.text.trim().isEmpty,
    isApproved: approved,
    isSuspended: suspended,
    isFeatured: featured,
    isOpen: open,
    pickupEnabled: pickup,
    scheduledOrdersEnabled: scheduled,
    extraCategoryIds: extra.where((c) => c != categoryId).toList(),
    isComingSoon: soon,
  );
  await runAction(context, () => b.saveStore(s, ownerName: ownerName.text, ownerPhone: ownerPhone.text), success: 'تم الحفظ');
}

/// Products of one store, grouped by section. Admin edits prices, names,
/// availability, and approves products the store proposed.
class StoreProductsPage extends StatefulWidget {
  const StoreProductsPage({super.key, required this.store});
  final Store store;
  @override
  State<StoreProductsPage> createState() => _StoreProductsPageState();
}

class _StoreProductsPageState extends State<StoreProductsPage> {
  String _q = '';
  Store get store => widget.store;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('منتجات ${store.name}'), actions: [
        TextButton.icon(
          icon: const Icon(Icons.straighten),
          label: const Text('الأحجام'),
          onPressed: () => showDialog<void>(context: context, builder: (_) => _SizesDialog(store: store)),
        ),
        TextButton.icon(
          icon: const Icon(Icons.add_circle_outline),
          label: const Text('الإضافات'),
          onPressed: () => showDialog<void>(context: context, builder: (_) => _AddonsDialog(store: store)),
        ),
        TextButton.icon(
          icon: const Icon(Icons.create_new_folder_outlined),
          label: const Text('قسم جديد'),
          onPressed: () async {
            final n = await askText(context, title: 'اسم القسم', hint: 'مثال: وجبات عائلية');
            if (n != null && context.mounted) await runAction(context, () => context.backend.addSection(store.id, n));
          },
        ),
        const SizedBox(width: 8),
      ]),
      body: Live<(List<ProductSection>, List<Product>, List<StoreAddon>, List<StoreSize>)>(
        load: (b) async => (
          await b.sections(store.id),
          await b.adminProducts(storeId: store.id),
          await b.storeAddons(store.id),
          await b.storeSizes(store.id)
        ),
        builder: (context, d) {
          final (sections, allProducts, addons, storeSizes) = d;
          final searching = _q.trim().isNotEmpty;
          final products = allProducts.where((p) => matchesSearch(_q, [p.name, p.description])).toList();
          return ListView(padding: const EdgeInsets.all(20), children: [
            SearchBox(
              hint: 'ابحث عن منتج',
              padding: const EdgeInsets.only(bottom: 12),
              onChanged: (v) => setState(() => _q = v),
            ),
            if (searching && products.isEmpty) NoSearchResults(_q),
            for (final sec in sections)
              if (!searching || products.any((p) => p.sectionId == sec.id)) ...[
              Row(children: [
                Text(sec.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                PopupMenuButton<String>(
                  tooltip: 'خيارات القسم',
                  icon: const Icon(Icons.more_vert, size: 20),
                  onSelected: (v) async {
                    final b = context.backend;
                    if (v == 'rename') {
                      final n = await askText(context, title: 'اسم القسم', initial: sec.name, ok: 'حفظ');
                      if (n != null && n.trim().isNotEmpty && n.trim() != sec.name && context.mounted) {
                        await runAction(context, () => b.renameSection(sec.id, n), success: 'تم تغيير اسم القسم');
                      }
                    } else {
                      if (allProducts.any((p) => p.sectionId == sec.id)) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                            content: Text('القسم فيه منتجات. انقلها لقسم تاني من «تعديل المنتج» أو احذفها أول')));
                        return;
                      }
                      if (await confirm(context, 'حذف قسم «${sec.name}»؟', ok: 'حذف', danger: true) && context.mounted) {
                        await runAction(context, () => b.deleteSection(sec.id), success: 'تم حذف القسم');
                      }
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'rename', child: ListTile(leading: Icon(Icons.edit_outlined), title: Text('تغيير الاسم'))),
                    PopupMenuItem(
                        value: 'delete',
                        child: ListTile(leading: Icon(Icons.delete_outline, color: Brand.danger), title: Text('حذف القسم'))),
                  ],
                ),
                const Spacer(),
                TextButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('منتج'),
                  onPressed: () => _editProduct(context, null, sec, sections, addons, storeSizes),
                ),
              ]),
              Card(
                child: Column(children: [
                  for (final p in products.where((p) => p.sectionId == sec.id))
                    AdaptiveTile(
                      title: Text(p.name, style: TextStyle(color: p.isAvailable ? null : Brand.grey)),
                      subtitle: Text([
                        p.hasSizes ? 'من ${L.money(p.price)}' : L.money(p.price),
                        if ((p.description ?? '').isNotEmpty) p.description!,
                        if (p.hasSizes) 'الأحجام: ${p.sizes.map((z) => '${L.sizeLabel(z.code)} ${L.money(z.price)}').join('، ')}',
                        if (p.addonIds.isNotEmpty)
                          'الإضافات: ${addons.where((a) => p.addonIds.contains(a.id)).map((a) => a.name).join('، ')}',
                      ].join('\n')),
                      leading: ProductThumb(p.imageUrl, size: 52),
                      // price under the name, the photo takes the leading spot
                      isThreeLine: true,
                      trailing: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
                        if (p.approvalStatus == 'pending') const Pill('بانتظار الموافقة', color: Brand.orange),
                        if (p.approvalStatus == 'rejected') const Pill('مرفوض', color: Brand.danger),
                        Tooltip(
                          message: p.isAvailable ? 'متوفر' : 'غير متوفر مؤقتًا',
                          child: Switch(
                            value: p.isAvailable,
                            onChanged: (v) => runAction(context, () => context.backend.saveProduct(p.copyWith(isAvailable: v))),
                          ),
                        ),
                        IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => _editProduct(context, p, sec, sections, addons, storeSizes)),
                      ]),
                    ),
                ]),
              ),
              const SizedBox(height: 16),
            ],
          ]);
        },
      ),
    );
  }

  Future<void> _editProduct(
      BuildContext context, Product? p, ProductSection sec, List<ProductSection> sections, List<StoreAddon> addons,
      List<StoreSize> storeSizes) async {
    // the store's own sizes, plus any old size this product still has
    final codes = [
      ...storeSizes.map((z) => z.name),
      ...?p?.sizes.map((z) => z.code).where((c) => !storeSizes.any((z) => z.name == c)),
    ];
    final name = TextEditingController(text: p?.name);
    final desc = TextEditingController(text: p?.description);
    final price = TextEditingController(text: p?.price.toStringAsFixed(p.price % 1 == 0 ? 0 : 2));
    var sectionId = p?.sectionId ?? sec.id;
    // sizes: code → (on, price field, available)
    String fmt(double v) => v.toStringAsFixed(v % 1 == 0 ? 0 : 2);
    final sizeOn = {for (final c in codes) c: p?.sizes.any((z) => z.code == c) ?? false};
    final sizePrice = {
      for (final c in codes)
        c: TextEditingController(text: p?.sizes.where((z) => z.code == c).map((z) => fmt(z.price)).firstOrNull ?? '')
    };
    final sizeAvail = {for (final c in codes) c: p?.sizes.where((z) => z.code == c).firstOrNull?.isAvailable ?? true};
    final picked = {...?p?.addonIds};
    var imageUrl = p?.imageUrl;
    var uploading = false;
    var deleteAsked = false;
    final b0 = context.backend;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final anySize = sizeOn.values.any((v) => v);
          return AlertDialog(
            title: Text(p == null ? 'منتج جديد' : 'تعديل المنتج'),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  // Product photo: pick from the phone/computer, resized before upload.
                  Row(children: [
                    uploading
                        ? const SizedBox(width: 84, height: 84, child: Center(child: CircularProgressIndicator()))
                        : ProductThumb(imageUrl, size: 84, radius: 14),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Wrap(spacing: 6, runSpacing: 6, children: [
                        OutlinedButton.icon(
                          icon: const Icon(Icons.photo_camera_outlined),
                          label: Text(imageUrl == null ? 'إضافة صورة' : 'تغيير الصورة'),
                          onPressed: uploading
                              ? null
                              : () async {
                                  final x = await ImagePicker()
                                      .pickImage(source: ImageSource.gallery, maxWidth: 900, maxHeight: 900, imageQuality: 80);
                                  if (x == null) return;
                                  set(() => uploading = true);
                                  try {
                                    final bytes = await x.readAsBytes();
                                    final type = switch (x.mimeType) {
                                      'image/png' => 'image/png',
                                      'image/webp' => 'image/webp',
                                      _ => 'image/jpeg',
                                    };
                                    final url = await b0.uploadProductImage(store.id, bytes, contentType: type);
                                    set(() => imageUrl = url);
                                  } catch (e) {
                                    if (ctx.mounted) {
                                      ScaffoldMessenger.of(ctx)
                                          .showSnackBar(SnackBar(content: Text('ما زبط رفع الصورة: ${e is AppException ? e.message : e}')));
                                    }
                                  } finally {
                                    set(() => uploading = false);
                                  }
                                },
                        ),
                        if (imageUrl != null && !uploading)
                          TextButton(onPressed: () => set(() => imageUrl = null), child: const Text('إزالة')),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  TextField(controller: name, decoration: const InputDecoration(labelText: 'الاسم')),
                  const SizedBox(height: 8),
                  TextField(controller: desc, decoration: const InputDecoration(labelText: 'الوصف')),
                  const SizedBox(height: 8),
                  if (!anySize) ...[
                    TextField(
                        controller: price,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'السعر (₪)')),
                    const SizedBox(height: 8),
                  ],
                  DropdownButtonFormField<String>(
                    initialValue: sectionId,
                    decoration: const InputDecoration(labelText: 'القسم'),
                    items: [for (final s in sections) DropdownMenuItem(value: s.id, child: Text(s.name))],
                    onChanged: (v) => set(() => sectionId = v!),
                  ),
                  const SizedBox(height: 14),
                  const Text('الأحجام', style: TextStyle(fontWeight: FontWeight.w800)),
                  Text(
                      codes.isEmpty
                          ? 'ما في أحجام لهالمتجر بعد. عرّفها من زر «الأحجام» فوق (فيه قوالب جاهزة).'
                          : 'فعّل الأحجام اللي بيبيعها هالمنتج واكتب سعر كل حجم. إذا ما فعّلت ولا حجم، المنتج إله سعر واحد.',
                      style: const TextStyle(color: Brand.grey, fontSize: 12.5)),
                  for (final c in codes)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        Checkbox(value: sizeOn[c], onChanged: (v) => set(() => sizeOn[c] = v ?? false)),
                        Expanded(child: Text(L.sizeLabel(c), style: const TextStyle(fontWeight: FontWeight.w700))),
                        SizedBox(
                          width: 90,
                          child: TextField(
                            controller: sizePrice[c],
                            enabled: sizeOn[c],
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            decoration: const InputDecoration(hintText: 'السعر', suffixText: '₪', isDense: true),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Tooltip(
                          message: 'متوفر',
                          child: Switch(
                              value: sizeAvail[c]!,
                              onChanged: sizeOn[c]! ? (v) => set(() => sizeAvail[c] = v) : null),
                        ),
                      ]),
                    ),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                      child: Text(
                          addons.isEmpty
                              ? 'الإضافات'
                              : 'الإضافات (${addons.where((a) => picked.contains(a.id)).length} من ${addons.length} مختارة)',
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                    if (addons.isNotEmpty)
                      TextButton(
                        onPressed: () => set(() {
                          final all = addons.every((a) => picked.contains(a.id));
                          for (final a in addons) {
                            all ? picked.remove(a.id) : picked.add(a.id);
                          }
                        }),
                        child: Text(addons.every((a) => picked.contains(a.id)) ? 'إلغاء الكل' : 'اختيار الكل'),
                      ),
                  ]),
                  if (addons.isEmpty)
                    const Text('ما في إضافات لهالمتجر بعد. ضيفها من زر «الإضافات» فوق.',
                        style: TextStyle(color: Brand.grey, fontSize: 12.5))
                  else ...[
                    const Text('علّم ✓ على الإضافات اللي بدك ياها تظهر للزبون مع هالمنتج.',
                        style: TextStyle(color: Brand.grey, fontSize: 12.5)),
                    for (final a in addons)
                      InkWell(
                        onTap: () => set(() => picked.contains(a.id) ? picked.remove(a.id) : picked.add(a.id)),
                        child: Row(children: [
                          Checkbox(
                              value: picked.contains(a.id),
                              onChanged: (v) => set(() => v == true ? picked.add(a.id) : picked.remove(a.id))),
                          Expanded(child: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w700))),
                          Text('+${L.money(a.price)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                          const SizedBox(width: 8),
                        ]),
                      ),
                  ],
                ]),
              ),
            ),
            actions: [
              if (p != null)
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Brand.danger),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('حذف المنتج'),
                  onPressed: () {
                    deleteAsked = true;
                    Navigator.pop(ctx, false);
                  },
                ),
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ ونشر')),
            ],
          );
        },
      ),
    );
    if (deleteAsked && p != null && context.mounted) {
      final sure = await confirm(context, 'حذف «${p.name}»؟',
          body: 'بيختفي من التطبيق نهائيًا. الطلبات القديمة بتضل محفوظة باسمه وسعره.', ok: 'حذف', danger: true);
      if (sure && context.mounted) {
        await runAction(context, () => context.backend.deleteProduct(p.id), success: 'تم حذف المنتج');
      }
      return;
    }
    if (ok != true || !context.mounted) return;
    final sizes = <ProductSize>[];
    for (final c in codes) {
      if (!sizeOn[c]!) continue;
      final v = double.tryParse(sizePrice[c]!.text.trim());
      if (v == null || v < 0) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('اكتب سعر حجم ${L.sizeLabel(c)}')));
        return;
      }
      sizes.add(ProductSize(code: c, price: v, isAvailable: sizeAvail[c]!));
    }
    final v = sizes.isNotEmpty ? sizes.map((z) => z.price).reduce((a, b) => a < b ? a : b) : double.tryParse(price.text);
    if (v == null || name.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اكتب اسم المنتج وسعره')));
      return;
    }
    final np = (p ?? Product(id: 'new-${DateTime.now().microsecondsSinceEpoch}', storeId: store.id, name: '', price: 0))
        .copyWith(
            name: name.text.trim(),
            description: desc.text.trim(),
            price: v,
            sectionId: sectionId,
            approvalStatus: 'approved',
            imageUrl: imageUrl,
            clearImage: imageUrl == null);
    final b = context.backend;
    await runAction(context, () async {
      final saved = await b.saveProduct(np);
      await b.saveProductOptions(saved.id, sizes, picked.where((id) => addons.any((a) => a.id == id)).toList());
    }, success: 'تم الحفظ');
  }
}

/// The store's own size list (صغير/وسط/كبير… or ساندويش/وجبة…), started from a ready template.
class _SizesDialog extends StatefulWidget {
  const _SizesDialog({required this.store});
  final Store store;
  @override
  State<_SizesDialog> createState() => _SizesDialogState();
}

class _SizesDialogState extends State<_SizesDialog> {
  List<({String id, TextEditingController name})>? _rows;

  @override
  void initState() {
    super.initState();
    context.backend.storeSizes(widget.store.id).then((list) {
      if (mounted) setState(() => _rows = [for (final z in list) (id: z.id, name: TextEditingController(text: z.name))]);
    });
  }

  void _addNames(List<String> names) => setState(() {
        final have = _rows!.map((r) => r.name.text.trim()).toSet();
        for (final n in names) {
          if (!have.contains(n)) _rows!.add((id: '', name: TextEditingController(text: n)));
        }
      });

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return AlertDialog(
      title: const Text('أحجام المتجر'),
      content: SizedBox(
        width: 460,
        child: rows == null
            ? const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()))
            : SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const Text('هاي الأحجام بتطلع بنافذة كل منتج، وبتحط لكل منتج سعر لكل حجم. تغيير الاسم بيتغيّر على كل المنتجات.',
                      style: TextStyle(color: Brand.grey, fontSize: 12.5)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final e in L.sizeTemplates.entries)
                      ActionChip(
                        avatar: const Icon(Icons.auto_awesome, size: 16),
                        label: Text(e.key),
                        tooltip: e.value.join('، '),
                        onPressed: () => _addNames(e.value),
                      ),
                  ]),
                  const SizedBox(height: 10),
                  if (rows.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text('اختار قالب من فوق أو ضيف حجم.', textAlign: TextAlign.center),
                    ),
                  for (var i = 0; i < rows.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        Expanded(
                          child: TextField(
                            controller: rows[i].name,
                            decoration: InputDecoration(isDense: true, hintText: 'اسم الحجم', prefixText: '${i + 1}. '),
                          ),
                        ),
                        IconButton(
                          tooltip: 'لفوق',
                          icon: const Icon(Icons.arrow_upward, size: 20),
                          onPressed: i == 0 ? null : () => setState(() => rows.insert(i - 1, rows.removeAt(i))),
                        ),
                        IconButton(
                          tooltip: 'حذف',
                          icon: const Icon(Icons.delete_outline, color: Brand.danger, size: 20),
                          onPressed: () => setState(() => rows.removeAt(i)),
                        ),
                      ]),
                    ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      icon: const Icon(Icons.add),
                      label: const Text('إضافة حجم'),
                      onPressed: () => setState(() => rows.add((id: '', name: TextEditingController()))),
                    ),
                  ),
                ]),
              ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(
          onPressed: rows == null
              ? null
              : () async {
                  final b = context.backend;
                  final ok = await runAction(
                      context,
                      () => b.saveStoreSizes(widget.store.id, [
                            for (final r in rows) StoreSize(id: r.id, storeId: widget.store.id, name: r.name.text.trim())
                          ]),
                      success: 'تم حفظ الأحجام');
                  if (ok && context.mounted) Navigator.pop(context);
                },
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}

/// The store's add-ons (قشطة، كاشو، عسل…): name, extra price, available.
class _AddonsDialog extends StatelessWidget {
  const _AddonsDialog({required this.store});
  final Store store;

  Future<void> _edit(BuildContext context, StoreAddon? a) async {
    final name = TextEditingController(text: a?.name);
    final price = TextEditingController(text: a == null ? '' : a.price.toStringAsFixed(a.price % 1 == 0 ? 0 : 2));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(a == null ? 'إضافة جديدة' : 'تعديل «${a.name}»'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'الاسم', hintText: 'مثال: قشطة')),
          const SizedBox(height: 8),
          TextField(
              controller: price,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'السعر الإضافي (₪)', hintText: '2')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final v = double.tryParse(price.text.trim()) ?? 0;
    final next = (a ?? StoreAddon(id: '', storeId: store.id, name: '', price: 0)).copyWith(name: name.text, price: v);
    await runAction(context, () => context.backend.saveAddon(next), success: 'تم الحفظ');
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true, // long add-on lists scroll on phones
      title: Text('إضافات ${store.name}'),
      content: SizedBox(
        width: 460,
        child: Live<List<StoreAddon>>(
          load: (b) => b.storeAddons(store.id),
          builder: (context, list) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('بعد ما تضيفها هون، اختار من تعديل كل منتج شو الإضافات اللي بتظهر معه. الإضافة المطفية بتختفي عند الزبون.',
                style: TextStyle(color: Brand.grey, fontSize: 12.5)),
            const SizedBox(height: 8),
            if (list.isEmpty)
              const Padding(padding: EdgeInsets.all(16), child: Text('ما في إضافات بعد', textAlign: TextAlign.center)),
            for (final a in list)
              AdaptiveTile(
                contentPadding: EdgeInsets.zero,
                title: Text(a.name, style: TextStyle(fontWeight: FontWeight.w700, color: a.isAvailable ? null : Brand.grey)),
                subtitle: Text('+ ${L.money(a.price)}${a.isAvailable ? '' : ' · غير متوفرة'}'),
                trailing: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Switch(
                      value: a.isAvailable,
                      onChanged: (v) => runAction(context, () => context.backend.saveAddon(a.copyWith(isAvailable: v)))),
                  IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => _edit(context, a)),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Brand.danger),
                    onPressed: () async {
                      final sure = await confirm(context, 'حذف «${a.name}»؟',
                          body: 'بتنشال من كل المنتجات. الطلبات القديمة بتضل محفوظة فيها.', ok: 'حذف', danger: true);
                      if (sure && context.mounted) await runAction(context, () => context.backend.deleteAddon(a.id));
                    },
                  ),
                ]),
              ),
          ]),
        ),
      ),
      actions: [
        TextButton.icon(icon: const Icon(Icons.add), label: const Text('إضافة جديدة'), onPressed: () => _edit(context, null)),
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('تم')),
      ],
    );
  }
}

/// Store card «المزيد»: sales, days off, logo and cover photo.
Future<void> _storeMore(BuildContext context, Store s, String action) async {
  final b = context.backend;
  void push(Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  switch (action) {
    case 'sales':
      push(SalesReportScreen(storeId: s.id, storeName: s.name));
    case 'holidays':
      push(HolidaysScreen(storeId: s.id, hoursEnabled: s.hoursEnabled, storeName: s.name));
    case 'delivery':
      await editDeliveryOffer(context, s);
    case 'logo':
    case 'cover':
      final logo = action == 'logo';
      final current = logo ? s.logoUrl : s.coverUrl;
      final choice = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (current != null)
              Padding(
                padding: const EdgeInsets.all(12),
                child: ProductThumb(current, size: logo ? 96 : 220, radius: 12),
              ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(logo ? 'اختيار شعار' : 'اختيار صورة غلاف (عريضة)'),
              onTap: () => Navigator.pop(ctx, 'pick'),
            ),
            if (current != null)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Brand.danger),
                title: const Text('إزالة الصورة', style: TextStyle(color: Brand.danger)),
                onTap: () => Navigator.pop(ctx, 'remove'),
              ),
          ]),
        ),
      );
      if (choice == null || !context.mounted) return;
      Future<void> save(String? url) => logo ? b.storeSetLogo(s.id, url) : b.storeSetCover(s.id, url);
      if (choice == 'remove') {
        await runAction(context, () => save(null), success: 'انشالت الصورة');
        return;
      }
      final url = await pickAndUpload(context,
          maxWidth: logo ? 600 : 1400, upload: (bytes, type) => b.uploadHomeImage('stores', bytes, contentType: type));
      if (url != null && context.mounted) await runAction(context, () => save(url), success: 'تم حفظ الصورة');
  }
}
