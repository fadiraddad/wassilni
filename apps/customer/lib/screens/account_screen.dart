import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'address_screens.dart';
import 'home_screen.dart';
import 'notifications_screen.dart';
import 'parcel_screen.dart';
import 'support_screen.dart';

class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final b = BackendScope.of(context);
    final u = b.currentUser;
    return Scaffold(
      appBar: AppBar(title: const Text('حسابي')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          child: ListTile(
            leading: PhotoCircle(u?.avatarUrl,
                radius: 26,
                onTap: () => changePhoto(context, current: u?.avatarUrl, save: context.backend.setMyAvatar)),
            title: Text(u?.name ?? '', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
            subtitle: Text(u?.phone ?? '', textDirection: TextDirection.ltr, textAlign: TextAlign.end),
            trailing: IconButton(
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async {
                final n = await askText(context, title: 'الاسم', initial: u?.name);
                if (n != null && context.mounted) await runAction(context, () => context.backend.updateMyName(n));
              },
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.location_on_outlined),
              title: const Text('عناويني'),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const _AddressesScreen())),
            ),
            ListTile(
              leading: const Icon(Icons.inventory_2_outlined),
              title: const Text('إرسال طرد'),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ParcelScreen())),
            ),
            ListTile(
              leading: const Icon(Icons.notifications_none),
              title: const Text('الإشعارات'),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen())),
            ),
            ListTile(
              leading: const Icon(Icons.support_agent),
              title: const Text('المساعدة والدعم'),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SupportScreen())),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: const Icon(Icons.logout, color: Brand.danger),
            title: const Text('تسجيل الخروج', style: TextStyle(color: Brand.danger)),
            onTap: () {
              selectedAddress.value = null;
              context.backend.signOut();
            },
          ),
        ),
        const SizedBox(height: 24),
        const Center(child: Logo(size: 18)),
        const Center(child: Text(Brand.slogan, style: TextStyle(color: Brand.grey))),
      ]),
    );
  }
}

class _AddressesScreen extends StatelessWidget {
  const _AddressesScreen();
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('عناويني')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Brand.orange,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('عنوان جديد'),
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AddAddressScreen())),
      ),
      body: Live<(List<Address>, List<Area>)>(
        load: (b) async => (await b.myAddresses(), await b.areas()),
        builder: (context, d) {
          final (list, areas) = d;
          return ListView(padding: const EdgeInsets.all(16), children: [
            for (final a in list)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.location_on, color: Brand.orange),
                  title: Text(a.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${areas.where((x) => x.id == a.areaId).firstOrNull?.name ?? ''} · ${a.details}'),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      if (await confirm(context, 'حذف العنوان؟', ok: 'حذف', danger: true) && context.mounted) {
                        if (selectedAddress.value?.id == a.id) selectedAddress.value = null;
                        await runAction(context, () => context.backend.deleteAddress(a.id));
                      }
                    },
                  ),
                ),
              ),
          ]);
        },
      ),
    );
  }
}
