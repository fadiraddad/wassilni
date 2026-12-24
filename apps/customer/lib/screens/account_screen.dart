import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'address_screens.dart';
import 'home_screen.dart';
import 'menu_drawer.dart';
import 'onboarding.dart';
import 'settings_screen.dart';
import 'support_screen.dart';

/// «صفحتي»: gradient header, edit profile, menu tiles, logout.
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    if (BackendScope.of(context).currentUser == null) {
      return Scaffold(
        body: ListView(padding: EdgeInsets.zero, children: [
          const ProfileHeader(),
          const SizedBox(height: 8),
          GuestPrompt(title: tr('أهلًا فيك بـ{0}', [Brand.name]), hint: tr('سجّل دخولك برقم تلفونك لتطلب وتحفظ عناوينك')),
          MenuTile(icon: Icons.support_agent, label: tr('تواصل معنا'), onTap: () => _open(context, const SupportScreen())),
          MenuTile(icon: Icons.description_outlined, label: tr('المستندات القانونية'), onTap: () => _open(context, const LegalScreen())),
          const VersionLine(),
        ]),
      );
    }
    return Scaffold(
      body: ListView(padding: EdgeInsets.zero, children: [
        const ProfileHeader(),
        Transform.translate(
          offset: const Offset(0, -18),
          child: Center(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: context.card,
                foregroundColor: context.ink,
                elevation: 2,
                shadowColor: Colors.black26,
                shape: const StadiumBorder(),
              ),
              icon: const Icon(Icons.edit_outlined, size: 18, color: Brand.orange),
              label: Text(tr('تعديل الملف الشخصي'), style: TextStyle(fontWeight: FontWeight.w700)),
              onPressed: () => _editProfile(context),
            ),
          ),
        ),
        ...customerMenu(context),
        const SizedBox(height: 8),
        const LogoutTile(),
        const VersionLine(),
      ]),
    );
  }

  void _open(BuildContext context, Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  Future<void> _editProfile(BuildContext context) => editNameAndEmail(context);

}

class AddressesScreen extends StatelessWidget {
  const AddressesScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('عناويني'))),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Brand.orange,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: Text(tr('عنوان جديد')),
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
                      if (await confirm(context, tr('حذف العنوان؟'), ok: tr('حذف'), danger: true) && context.mounted) {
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
