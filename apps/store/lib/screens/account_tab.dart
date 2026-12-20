import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

/// The store's account: this period's invoices total and settlements (no commission shown).
class AccountTab extends StatelessWidget {
  const AccountTab({super.key, required this.store});
  final MyStore store;

  @override
  Widget build(BuildContext context) {
    final user = context.backend.currentUser;
    return ListView(padding: const EdgeInsets.all(14), children: [
      Card(
        child: ListTile(
          leading: PhotoCircle(store.logoUrl,
              radius: 24,
              icon: Icons.storefront,
              onTap: () => changePhoto(context,
                  current: store.logoUrl, save: (url) => context.backend.storeSetLogo(store.id, url))),
          title: Text(store.name, style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text([store.areaName, store.addressText].whereType<String>().join(' · ')),
          trailing: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.star, color: Brand.orange, size: 18),
            Text(store.rating.toStringAsFixed(1)),
          ]),
        ),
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
            leading: const Icon(Icons.schedule),
            title: const Text('مواعيد الدوام'),
            subtitle: Text(store.hoursEnabled ? 'بيفتح ويسكّر لحاله حسب المواعيد' : 'مش مفعّلة'),
            trailing: const Icon(Icons.chevron_left),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StoreHoursScreen(storeId: store.id, hoursEnabled: store.hoursEnabled))),
          ),
          ListTile(
            leading: PhotoCircle(user?.avatarUrl, radius: 18),
            title: const Text('صورتي الشخصية'),
            subtitle: Text(user?.name ?? ''),
            trailing: const Icon(Icons.photo_camera_outlined),
            onTap: () => changePhoto(context, current: user?.avatarUrl, save: context.backend.setMyAvatar),
          ),
        ]),
      ),
      const SizedBox(height: 8),
      const SupportCard(),
      const SizedBox(height: 8),
      Card(
        child: ListTile(
          leading: const Icon(Icons.logout, color: Brand.danger),
          title: const Text('تسجيل الخروج'),
          subtitle: Text(user?.phone ?? '', textDirection: TextDirection.ltr, textAlign: TextAlign.start),
          onTap: () => confirmSignOut(context),
        ),
      ),
    ]);
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Brand.surface, borderRadius: BorderRadius.circular(12)),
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
