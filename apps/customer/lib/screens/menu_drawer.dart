import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../main.dart';
import 'account_screen.dart';
import 'home_screen.dart';
import 'invite_screen.dart';
import 'notifications_screen.dart';
import 'onboarding.dart';
import 'parcel_screen.dart';
import 'saved_cards_screen.dart';
import 'settings_screen.dart';
import 'store_list_screen.dart';
import 'support_screen.dart';

const appVersion = '0.1.0';

/// Orange gradient header with the customer's photo, name and phone.
class ProfileHeader extends StatelessWidget {
  const ProfileHeader({super.key, this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final u = BackendScope.of(context).currentUser;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + (compact ? 16 : 24), 20, 22),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFFFF9A3C), Brand.orange],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
      child: Column(children: [
        Stack(clipBehavior: Clip.none, children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
            child: PhotoCircle(u?.avatarUrl,
                radius: compact ? 34 : 44,
                onTap: u == null ? null : () => changePhoto(context, current: u.avatarUrl, save: context.backend.setMyAvatar)),
          ),
          if (u != null) Positioned(
            bottom: 0,
            left: 0,
            child: GestureDetector(
              onTap: () => changePhoto(context, current: u.avatarUrl, save: context.backend.setMyAvatar),
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                    color: Brand.black, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                child: const Icon(Icons.photo_camera, size: 15, color: Colors.white),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        Text(u == null ? tr('أهلًا فيك 👋') : u.name,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18)),
        if (u == null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Brand.orange, shape: const StadiumBorder()),
              onPressed: () => requireLogin(context),
              child: Text(tr('سجّل دخول'), style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ),
        if ((u?.phone ?? '').isNotEmpty)
          Text(u!.phone, textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white70)),
      ]),
    );
  }
}

/// Rounded menu tile with an icon box and a chevron.
class MenuTile extends StatelessWidget {
  const MenuTile({super.key, required this.icon, required this.label, required this.onTap, this.color});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Brand.black;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                    color: color == null ? Brand.orangeSoft : c.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(10)),
                child: Icon(icon, color: color ?? Brand.orange, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: c))),
              Icon(Icons.chevron_left, color: c == Brand.black ? Brand.grey : c),
            ]),
          ),
        ),
      ),
    );
  }
}

void _push(BuildContext context, Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));

/// The menu items shared by the side drawer and «صفحتي».
List<Widget> customerMenu(BuildContext context, {bool inDrawer = false}) {
  void go(Widget page, {bool login = false}) {
    if (inDrawer) Navigator.pop(context);
    login ? pushSignedIn(context, page) : _push(context, page);
  }

  return [
    MenuTile(icon: Icons.location_on_outlined, label: tr('عناويني'), onTap: () => go(const AddressesScreen(), login: true)),
    SavedCardsGate(
        child: MenuTile(icon: Icons.credit_card, label: tr('بطاقاتي'), onTap: () => go(const SavedCardsScreen(), login: true))),
    MenuTile(icon: Icons.favorite_border, label: tr('المحلات المفضلة'), onTap: () => go(const FavoritesScreen())),
    InviteGate(
        child: MenuTile(icon: Icons.card_giftcard, label: tr('ادعُ صاحبك'), onTap: () => go(const InviteScreen(), login: true))),
    MenuTile(icon: Icons.inventory_2_outlined, label: tr('إرسال طرد'), onTap: () => go(const ParcelScreen(), login: true)),
    MenuTile(icon: Icons.notifications_none, label: tr('الإشعارات'), onTap: () => go(const NotificationsScreen(), login: true)),
    MenuTile(icon: Icons.support_agent, label: tr('تواصل معنا'), onTap: () => go(const SupportScreen())),
    MenuTile(icon: Icons.description_outlined, label: tr('المستندات القانونية'), onTap: () => go(const LegalScreen())),
    MenuTile(icon: Icons.settings_outlined, label: tr('الإعدادات'), onTap: () => go(const SettingsScreen(), login: true)),
  ];
}

class LogoutTile extends StatelessWidget {
  const LogoutTile({super.key});
  @override
  Widget build(BuildContext context) => MenuTile(
        icon: Icons.logout,
        label: tr('تسجيل الخروج'),
        color: Brand.danger,
        onTap: () async {
          if (await confirm(context, tr('بدك تطلع من حسابك؟'), ok: tr('خروج'), danger: true) && context.mounted) {
            Navigator.of(context).popUntil((r) => r.isFirst);
            selectedAddress.value = null;
            context.backend.signOut();
          }
        },
      );
}

class VersionLine extends StatelessWidget {
  const VersionLine({super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Column(children: [
          Logo(size: 16),
          SizedBox(height: 2),
          Text(tr('الإصدار {0}', [appVersion]), style: TextStyle(color: Brand.grey, fontSize: 12)),
        ]),
      );
}

/// Side menu opened by ☰ on the home screen.
class MenuDrawer extends StatelessWidget {
  const MenuDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: Brand.surface,
      child: ListView(padding: EdgeInsets.zero, children: [
        const ProfileHeader(compact: true),
        const SizedBox(height: 12),
        Live<PlatformSettings>(
          load: (b) => b.settings(),
          builder: (context, s) => s.workingHours.trim().isEmpty
              ? const SizedBox.shrink()
              : Container(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: const Color(0xFFFFD54F), borderRadius: BorderRadius.circular(14)),
                  child: Row(children: [
                    const Icon(Icons.access_time_filled, color: Brand.black),
                    const SizedBox(width: 10),
                    Expanded(
                        child: Text(tr('ساعات العمل'), style: TextStyle(fontWeight: FontWeight.w800, color: Brand.black))),
                    Text(s.workingHours,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(fontWeight: FontWeight.w800, color: Brand.black)),
                  ]),
                ),
        ),
        ...customerMenu(context, inDrawer: true),
        const VersionLine(),
      ]),
    );
  }
}

/// Favourite stores (❤️ on the store page).
class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: favorites,
      builder: (context, _) => Live<(List<Store>, List<Offer>)>(
        load: (b) async => (await b.stores(), await b.activeOffers()),
        builder: (context, d) {
          final (stores, offers) = d;
          final best = <String, double>{};
          for (final o in offers) {
            if (o.discountPct > (best[o.storeId] ?? 0)) best[o.storeId] = o.discountPct;
          }
          return StoreListScreen(
            title: tr('المحلات المفضلة'),
            stores: [for (final s in stores) if (favorites.has(s.id)) s],
            offers: best,
            empty: tr('لسا ما ضفت محلات للمفضلة. اضغط ❤️ بصفحة أي متجر.'),
          );
        },
      ),
    );
  }
}

/// Terms and privacy, written by the admin in the settings.
class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('المستندات القانونية'))),
      body: Live<PlatformSettings>(
        load: (b) => b.settings(),
        builder: (context, s) => ListView(padding: const EdgeInsets.all(20), children: [
          Text(tr('الشروط والأحكام وسياسة الخصوصية'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          const SizedBox(height: 12),
          Text(s.termsText.trim().isEmpty ? tr('رح تنضاف الشروط قريبًا.') : s.termsText,
              style: const TextStyle(height: 1.7)),
        ]),
      ),
    );
  }
}
