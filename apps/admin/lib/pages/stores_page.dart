import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../shell.dart';

class StoresPage extends StatefulWidget {
  const StoresPage({super.key});
  @override
  State<StoresPage> createState() => _StoresPageState();
}

class _StoresPageState extends State<StoresPage> {
  String _filter = 'all';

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
          final shown = stores.where((s) => switch (_filter) {
                'open' => s.isOpen && s.isApproved && !s.isSuspended,
                'pending' => !s.isApproved,
                'suspended' => s.isSuspended,
                'soon' => s.isComingSoon,
                _ => true,
              });
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (pending.isNotEmpty) ...[
              Card(
                color: Brand.orangeSoft,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('منتجات جديدة بانتظار موافقتك (${pending.length})', style: const TextStyle(fontWeight: FontWeight.w800)),
                    for (final p in pending)
                      ListTile(
                        title: Text('${p.name} — ${L.money(p.price)}'),
                        subtitle: Text('${stores.where((s) => s.id == p.storeId).firstOrNull?.name ?? ''} · ${p.description ?? ''}'),
                        trailing: Wrap(spacing: 6, children: [
                          FilledButton(
                              onPressed: () => runAction(context, () => context.backend.reviewProduct(p.id, true), success: 'تم نشر المنتج'),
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
                      ),
                  ]),
                ),
              ),
              const SizedBox(height: 16),
            ],
            Wrap(spacing: 8, children: [
              for (final (k, label) in [('all', 'الكل'), ('open', 'مفتوحة الآن'), ('pending', 'بانتظار الاعتماد'), ('suspended', 'موقوفة'), ('soon', 'قريبًا')])
                ChoiceChip(label: Text(label), selected: _filter == k, onSelected: (_) => setState(() => _filter = k)),
            ]),
            const SizedBox(height: 12),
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
                IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => showStoreEditor(context, s)),
              ]),
              const SizedBox(height: 10),
              Wrap(spacing: 6, runSpacing: 6, children: [
                if (!s.isApproved) const Pill('بانتظار الاعتماد', color: Brand.orange),
                if (s.isSuspended) const Pill('موقوف', color: Brand.danger),
                if (s.isApproved && !s.isSuspended)
                  Pill(s.isOpen ? 'مفتوح' : 'مغلق', color: s.isOpen ? Brand.success : Brand.grey),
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
              Row(children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: categoryId,
                    decoration: const InputDecoration(labelText: 'القسم الأساسي'),
                    items: [
                      for (final c in cats)
                        DropdownMenuItem(value: c.id, child: Text('${groupLabel(c)} · ${c.name}${c.isActive ? '' : ' (مخفي)'}'))
                    ],
                    onChanged: (v) => set(() {
                      categoryId = v!;
                      extra.remove(v);
                    }),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: areaId,
                    decoration: const InputDecoration(labelText: 'منطقة المتجر'),
                    items: [for (final a in areas) DropdownMenuItem(value: a.id, child: Text(a.name))],
                    onChanged: (v) => set(() => areaId = v!),
                  ),
                ),
              ]),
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
              Row(children: [
                Expanded(child: TextField(controller: phone, decoration: const InputDecoration(labelText: 'هاتف المتجر'))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: address, decoration: const InputDecoration(labelText: 'العنوان'))),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                    child: TextField(
                        controller: prep,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'متوسط التجهيز (دقيقة)'))),
                const SizedBox(width: 8),
                Expanded(
                    child: TextField(
                        controller: commission,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'عمولة خاصة %', helperText: 'فارغ = النسبة العامة'))),
              ]),
              const SizedBox(height: 12),
              const Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text('حساب صاحب المتجر', style: TextStyle(fontWeight: FontWeight.w800))),
              const Text('عند تسجيل الدخول بهذا الرقم في تطبيق المتجر، يرتبط الحساب بالمتجر تلقائيًا.',
                  style: TextStyle(color: Brand.grey, fontSize: 12.5)),
              const SizedBox(height: 6),
              Row(children: [
                Expanded(child: TextField(controller: ownerName, decoration: const InputDecoration(labelText: 'اسم صاحب المتجر'))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: ownerPhone, decoration: const InputDecoration(labelText: 'رقم هاتفه'))),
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
class StoreProductsPage extends StatelessWidget {
  const StoreProductsPage({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('منتجات ${store.name}'), actions: [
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
      body: Live<(List<ProductSection>, List<Product>)>(
        load: (b) async => (await b.sections(store.id), await b.adminProducts(storeId: store.id)),
        builder: (context, d) {
          final (sections, products) = d;
          return ListView(padding: const EdgeInsets.all(20), children: [
            for (final sec in sections) ...[
              Row(children: [
                Text(sec.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                const Spacer(),
                TextButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('منتج'),
                  onPressed: () => _editProduct(context, null, sec, sections),
                ),
              ]),
              Card(
                child: Column(children: [
                  for (final p in products.where((p) => p.sectionId == sec.id))
                    ListTile(
                      title: Text(p.name, style: TextStyle(color: p.isAvailable ? null : Brand.grey)),
                      subtitle: Text(p.description ?? ''),
                      leading: Text(L.money(p.price), style: const TextStyle(fontWeight: FontWeight.w800)),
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
                        IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => _editProduct(context, p, sec, sections)),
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

  Future<void> _editProduct(BuildContext context, Product? p, ProductSection sec, List<ProductSection> sections) async {
    final name = TextEditingController(text: p?.name);
    final desc = TextEditingController(text: p?.description);
    final price = TextEditingController(text: p?.price.toStringAsFixed(p.price % 1 == 0 ? 0 : 2));
    var sectionId = p?.sectionId ?? sec.id;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(p == null ? 'منتج جديد' : 'تعديل المنتج'),
          content: SizedBox(
            width: 420,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'الاسم')),
              const SizedBox(height: 8),
              TextField(controller: desc, decoration: const InputDecoration(labelText: 'الوصف')),
              const SizedBox(height: 8),
              TextField(controller: price, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'السعر (₪)')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: sectionId,
                decoration: const InputDecoration(labelText: 'القسم'),
                items: [for (final s in sections) DropdownMenuItem(value: s.id, child: Text(s.name))],
                onChanged: (v) => set(() => sectionId = v!),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ ونشر')),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    final v = double.tryParse(price.text);
    if (v == null || name.text.trim().isEmpty) return;
    final np = (p ?? Product(id: 'new-${DateTime.now().microsecondsSinceEpoch}', storeId: store.id, name: '', price: 0))
        .copyWith(name: name.text.trim(), description: desc.text.trim(), price: v, sectionId: sectionId, approvalStatus: 'approved');
    await runAction(context, () => context.backend.saveProduct(np), success: 'تم الحفظ');
  }
}
