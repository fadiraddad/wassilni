import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../printing/printer.dart';
import '../printing/printer_screen.dart';

/// «صفحة المتجر»: cover and logo, rating and hours, sales, the period's account and settings.
class AccountTab extends StatelessWidget {
  const AccountTab({super.key, required this.store});
  final MyStore store;

  Future<void> _changeCover(BuildContext context) async {
    final b = context.backend;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('اختيار صورة غلاف'),
            onTap: () => Navigator.pop(ctx, 'pick'),
          ),
          if (store.coverUrl != null)
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Brand.danger),
              title: const Text('إزالة الغلاف', style: TextStyle(color: Brand.danger)),
              onTap: () => Navigator.pop(ctx, 'remove'),
            ),
        ]),
      ),
    );
    if (choice == null || !context.mounted) return;
    if (choice == 'remove') {
      await runAction(context, () => b.storeSetCover(store.id, null), success: 'انشال الغلاف');
      return;
    }
    final url = await pickAndUpload(context, upload: (bytes, type) => b.uploadMyPhoto(bytes, contentType: type));
    if (url != null && context.mounted) {
      await runAction(context, () => b.storeSetCover(store.id, url), success: 'الزبائن بيشوفوا الغلاف بصفحة المتجر');
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.backend.currentUser;
    void push(Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    return ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 90), children: [
      // cover + logo
      Stack(clipBehavior: Clip.none, children: [
        GestureDetector(
          onTap: () => _changeCover(context),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(
              aspectRatio: 2.2,
              child: store.coverUrl == null
                  ? Container(
                      decoration: const BoxDecoration(
                          gradient: LinearGradient(colors: [Color(0xFFFFB347), Brand.orange])),
                      child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(Icons.add_photo_alternate_outlined, color: Colors.white, size: 36),
                        Text('ضيف صورة غلاف لمتجرك', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                      ]),
                    )
                  : LayoutBuilder(
                      builder: (_, c) => FittedBox(
                          fit: BoxFit.cover,
                          clipBehavior: Clip.hardEdge,
                          child: ProductThumb(store.coverUrl, size: c.maxWidth, radius: 0))),
            ),
          ),
        ),
        PositionedDirectional(
          top: 8,
          end: 8,
          child: IconButton.filledTonal(
            tooltip: 'تغيير الغلاف',
            style: IconButton.styleFrom(backgroundColor: Colors.white70),
            icon: const Icon(Icons.photo_camera_outlined, size: 20),
            onPressed: () => _changeCover(context),
          ),
        ),
        PositionedDirectional(
          bottom: -30,
          start: 16,
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(color: context.card, shape: BoxShape.circle),
            child: PhotoCircle(store.logoUrl,
                radius: 32,
                icon: Icons.storefront,
                onTap: () => changePhoto(context,
                    current: store.logoUrl, save: (url) => context.backend.storeSetLogo(store.id, url))),
          ),
        ),
      ]),
      const SizedBox(height: 36),
      Text(store.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
      Text([store.areaName, store.addressText].whereType<String>().join(' · '), style: const TextStyle(color: Brand.grey)),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
          child: _InfoBox(
            color: const Color(0xFFFFF4CC),
            icon: const Icon(Icons.star, color: Color(0xFFF5B400)),
            value: store.rating.toStringAsFixed(1),
            label: store.ratingCount > 0 ? '${store.ratingCount} تقييم' : 'تقييمات',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Live<List<StoreHours>>(
            load: (b) => b.storeHours(store.id),
            builder: (context, hours) {
              final today = hours.where((h) => h.weekday == DateTime.now().weekday % 7).firstOrNull;
              return _InfoBox(
                color: const Color(0xFFFFE3EA),
                icon: const Icon(Icons.schedule, color: Brand.danger),
                value: !store.hoursEnabled
                    ? 'مش محددة'
                    : today == null
                        ? 'عطلة اليوم'
                        : today.opens == today.closes
                            ? '24 ساعة'
                            : '${today.opens}-${today.closes}',
                label: 'ساعات العمل',
                onTap: () => push(StoreHoursScreen(storeId: store.id, hoursEnabled: store.hoursEnabled)),
              );
            },
          ),
        ),
      ]),
      const SizedBox(height: 12),
      Card(
        child: Column(children: [
          ListTile(
            leading: const CircleAvatar(backgroundColor: Brand.orangeSoft, child: Icon(Icons.bar_chart, color: Brand.orange)),
            title: const Text('المبيعات', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: const Text('يومي، شهري وسنوي · كاش وبطاقة'),
            trailing: const Icon(Icons.chevron_left),
            onTap: () => push(SalesReportScreen(storeId: store.id)),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const CircleAvatar(backgroundColor: Brand.orangeSoft, child: Icon(Icons.schedule, color: Brand.orange)),
            title: const Text('مواعيد الدوام', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text(store.hoursEnabled ? 'بيفتح ويسكّر لحاله حسب المواعيد' : 'مش مفعّلة'),
            trailing: const Icon(Icons.chevron_left),
            onTap: () => push(StoreHoursScreen(storeId: store.id, hoursEnabled: store.hoursEnabled)),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const CircleAvatar(backgroundColor: Brand.orangeSoft, child: Icon(Icons.event_busy, color: Brand.orange)),
            title: const Text('أيام العطلة', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: const Text('أيام بيضل فيها المتجر مسكّر'),
            trailing: const Icon(Icons.chevron_left),
            onTap: () => push(HolidaysScreen(storeId: store.id, hoursEnabled: store.hoursEnabled)),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const CircleAvatar(backgroundColor: Brand.orangeSoft, child: Icon(Icons.print_outlined, color: Brand.orange)),
            title: const Text('طابعة الفواتير', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: FutureBuilder<PrinterSettings>(
              future: PrinterSettings.load(),
              builder: (_, s) => Text(s.data?.summary ?? ''),
            ),
            trailing: const Icon(Icons.chevron_left),
            onTap: () => push(const PrinterScreen()),
          ),
        ]),
      ),
      const SizedBox(height: 8),
      Live<StoreAccount>(
        load: (b) => b.storeAccount(store.id),
        builder: (context, a) => Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('حساب الفترة الحالية (تسوية ${L.cycle(a.cycle)})', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              Text(L.period(a.periodStart, a.periodEnd), style: const TextStyle(color: Brand.grey)),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: _Stat('طلبات مكتملة', '${a.orders}')),
                const SizedBox(width: 10),
                Expanded(child: _Stat('مجموع فواتير المنتجات', L.money(a.productsTotal))),
              ]),
              const SizedBox(height: 10),
              const Text('التسوية مع الإدارة تتم في نهاية كل فترة.', style: TextStyle(color: Brand.grey, fontSize: 12.5)),
              if (a.settlements.isNotEmpty) ...[
                const Divider(height: 24),
                const Text('التسويات السابقة', style: TextStyle(fontWeight: FontWeight.w700)),
                for (final s in a.settlements)
                  KeyValue('${L.date(s.at)} · ${s.method == 'cash' ? 'نقدًا' : 'تحويل'}',
                      s.amount >= 0 ? 'استلمت ${L.money(s.amount)}' : 'دفعت ${L.money(-s.amount)}'),
              ],
            ]),
          ),
        ),
      ),
      const SizedBox(height: 8),
      const _AlarmVolumeCard(),
      const SizedBox(height: 8),
      Card(
        child: Column(children: [
          ListTile(
            leading: PhotoCircle(user?.avatarUrl, radius: 18),
            title: const Text('صورتي الشخصية'),
            subtitle: Text(user?.name ?? ''),
            trailing: const Icon(Icons.photo_camera_outlined),
            onTap: () => changePhoto(context, current: user?.avatarUrl, save: context.backend.setMyAvatar),
          ),
          const Divider(height: 1),
          const ThemeModeTile(),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.logout, color: Brand.danger),
            title: const Text('تسجيل الخروج', style: TextStyle(color: Brand.danger)),
            subtitle: Text(user?.phone ?? '', textDirection: TextDirection.ltr, textAlign: TextAlign.start),
            onTap: () => confirmSignOut(context),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      const AppVersionLine(),
    ]);
  }
}

class _InfoBox extends StatelessWidget {
  const _InfoBox({required this.color, required this.icon, required this.value, required this.label, this.onTap});
  final Color color;
  final Widget icon;
  final String value, label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: context.tint(color),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              icon,
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(value, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  Text(label, style: const TextStyle(color: Brand.grey, fontSize: 12.5)),
                ]),
              ),
            ]),
          ),
        ),
      );
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: context.page, borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: Brand.grey, fontSize: 12.5)),
          Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        ]),
      );
}

/// «مستوى صوت الطلبات الجديدة» + test button.
class _AlarmVolumeCard extends StatefulWidget {
  const _AlarmVolumeCard();
  @override
  State<_AlarmVolumeCard> createState() => _AlarmVolumeCardState();
}

class _AlarmVolumeCardState extends State<_AlarmVolumeCard> {
  final _alarm = OrderAlarm.instance;

  @override
  Widget build(BuildContext context) {
    final pct = (_alarm.volume * 100).round();
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('مستوى صوت الطلبات الجديدة', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          Text('«${OrderAlarm.phrase}»', style: const TextStyle(color: Brand.grey)),
          const SizedBox(height: 6),
          Center(child: Text('$pct%', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Brand.orange))),
          Slider(
            value: _alarm.volume,
            divisions: 10,
            onChanged: (v) => setState(() => _alarm.volume = v),
            onChangeEnd: (v) => _alarm.setVolume(v),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.volume_up),
            label: const Text('تجربة الصوت'),
            onPressed: () async {
              await _alarm.unlock();
              await _alarm.playOnce();
            },
          ),
          const SizedBox(height: 4),
          const Text('ارفع صوت الجهاز كمان، وخلّي التطبيق مفتوح لتسمع الطلبات.',
              style: TextStyle(color: Brand.grey, fontSize: 12)),
        ]),
      ),
    );
  }
}
