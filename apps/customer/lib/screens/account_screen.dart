import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'address_screens.dart';
import 'home_screen.dart';
import 'menu_drawer.dart';
import 'onboarding.dart';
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
          const GuestPrompt(title: 'أهلًا فيك بـ${Brand.name}', hint: 'سجّل دخولك برقم تلفونك لتطلب وتحفظ عناوينك'),
          MenuTile(icon: Icons.support_agent, label: 'تواصل معنا', onTap: () => _open(context, const SupportScreen())),
          MenuTile(icon: Icons.description_outlined, label: 'المستندات القانونية', onTap: () => _open(context, const LegalScreen())),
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
                backgroundColor: Colors.white,
                foregroundColor: Brand.black,
                elevation: 2,
                shadowColor: Colors.black26,
                shape: const StadiumBorder(),
              ),
              icon: const Icon(Icons.edit_outlined, size: 18, color: Brand.orange),
              label: const Text('تعديل الملف الشخصي', style: TextStyle(fontWeight: FontWeight.w700)),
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

  Future<void> _editProfile(BuildContext context) async {
    final u = context.backend.currentUser;
    final name = TextEditingController(text: u?.name ?? '');
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(ctx).bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('تعديل الملف الشخصي', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
          const SizedBox(height: 16),
          TextField(controller: name, decoration: const InputDecoration(labelText: 'الاسم')),
          const SizedBox(height: 12),
          TextField(
            enabled: false,
            controller: TextEditingController(text: u?.phone ?? ''),
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(labelText: 'رقم الهاتف'),
          ),
          const SizedBox(height: 20),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
        ]),
      ),
    );
    final n = name.text.trim();
    if (saved == true && n.isNotEmpty && n != u?.name && context.mounted) {
      await runAction(context, () => context.backend.updateMyName(n));
    }
  }
}

class AddressesScreen extends StatelessWidget {
  const AddressesScreen({super.key});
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
