import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'pages/alerts_page.dart';
import 'pages/categories_page.dart';
import 'pages/complaints_page.dart';
import 'pages/couriers_page.dart';
import 'pages/delivery_settings_page.dart';
import 'pages/finance_page.dart';
import 'pages/home_page.dart';
import 'pages/offers_page.dart';
import 'pages/orders_page.dart';
import 'pages/platform_settings_page.dart';
import 'pages/staff_page.dart';
import 'pages/stores_page.dart';

enum Section {
  home('الرئيسية', Icons.dashboard_outlined),
  orders('الطلبات', Icons.receipt_long_outlined, perm: 'orders'),
  alerts('التنبيهات', Icons.notifications_active_outlined, sub: true, perm: 'orders'),
  complaints('الشكاوى والدعم', Icons.support_agent, sub: true, perm: 'complaints'),
  stores('المتاجر', Icons.storefront_outlined, perm: 'stores'),
  categories('أقسام التصفح', Icons.category_outlined, sub: true, perm: 'stores'),
  couriers('الكباتن', Icons.two_wheeler, perm: 'couriers'),
  offers('العروض والإعلانات', Icons.local_offer_outlined, perm: 'offers'),
  finance('الميزانيات والتسويات', Icons.account_balance_wallet_outlined, perm: 'finance'),
  delivery('إعدادات التوصيل', Icons.map_outlined, perm: 'settings'),
  platform('إعدادات المنصة', Icons.settings_outlined, perm: 'settings'),
  staff('الموظفون والصلاحيات', Icons.badge_outlined, perm: 'manager');

  const Section(this.label, this.icon, {this.sub = false, this.perm});
  final String label;
  final IconData icon;
  final bool sub;
  final String? perm; // null = everyone in the admin team; 'manager' = manager only

  bool allowedFor(AppUser? u) =>
      u != null && (perm == null || (perm == 'manager' ? u.isManager : u.can(perm!)));
}

/// Lets any page jump to another section (e.g. from an alert to its order).
class Nav extends InheritedWidget {
  const Nav({super.key, required this.go, required super.child});
  final void Function(Section s) go;
  static Nav of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<Nav>()!;
  @override
  bool updateShouldNotify(Nav oldWidget) => false;
}

class AdminShell extends StatefulWidget {
  const AdminShell({super.key});
  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  Section _section = Section.home;
  int _openAlerts = 0;
  Backend? _b;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final b = BackendScope.read(context);
    if (b != _b) {
      _b?.removeListener(_watchAlerts);
      _b = b..addListener(_watchAlerts);
      _watchAlerts();
    }
  }

  @override
  void dispose() {
    _b?.removeListener(_watchAlerts);
    super.dispose();
  }

  // New problem → sound + message. Alerts stay until someone records an action.
  Future<void> _watchAlerts() async {
    try {
      final list = await _b!.alerts();
      if (!mounted) return;
      if (_seen && list.length > _openAlerts) {
        SystemSound.play(SystemSoundType.alert);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: Brand.black,
          content: Text('تنبيه جديد: ${list.first.message}'),
          action: SnackBarAction(label: 'عرض', textColor: Brand.orange, onPressed: () => _go(Section.alerts)),
        ));
      }
      _seen = true;
      setState(() => _openAlerts = list.length);
    } catch (_) {}
  }

  bool _seen = false;

  void _go(Section s) {
    if (!s.allowedFor(_b?.currentUser)) return;
    setState(() => _section = s);
  }

  Widget _page() => switch (_section) {
        Section.home => const HomePage(),
        Section.orders => const OrdersPage(),
        Section.alerts => const AlertsPage(),
        Section.complaints => const ComplaintsPage(),
        Section.stores => const StoresPage(),
        Section.categories => const CategoriesPage(),
        Section.couriers => const CouriersPage(),
        Section.offers => const OffersPage(),
        Section.finance => const FinancePage(),
        Section.delivery => const DeliverySettingsPage(),
        Section.platform => const PlatformSettingsPage(),
        Section.staff => const StaffPage(),
      };

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final sidebar = _Sidebar(current: _section, openAlerts: _openAlerts, onTap: (s) {
      _go(s);
      if (!wide) Navigator.of(context).maybePop();
    });
    return Nav(
      go: _go,
      child: Scaffold(
        appBar: wide
            ? null
            : AppBar(
                title: Text(_section.label,
                    style: Theme.of(context).appBarTheme.titleTextStyle?.copyWith(color: Colors.white)),
                backgroundColor: Brand.black,
                foregroundColor: Colors.white),
        drawer: wide ? null : Drawer(backgroundColor: Brand.black, child: sidebar),
        body: Row(children: [
          if (wide) SizedBox(width: 250, child: sidebar),
          Expanded(child: KeyedSubtree(key: ValueKey(_section), child: _page())),
        ]),
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.current, required this.openAlerts, required this.onTap});
  final Section current;
  final int openAlerts;
  final void Function(Section) onTap;

  @override
  Widget build(BuildContext context) {
    final user = BackendScope.of(context).currentUser;
    return Container(
      color: Brand.black,
      child: SafeArea(
        child: Column(children: [
          const Padding(padding: EdgeInsets.fromLTRB(20, 24, 20, 4), child: Align(alignment: AlignmentDirectional.centerStart, child: Image(image: AssetImage('assets/logo.png'), width: 150, color: Colors.white, semanticLabel: Brand.name))),
          const Padding(
            padding: EdgeInsetsDirectional.only(start: 20, bottom: 16),
            child: Align(alignment: AlignmentDirectional.centerStart, child: Text('الإدارة', style: TextStyle(color: Colors.white54))),
          ),
          Expanded(
            child: ListView(children: [
              for (final s in Section.values.where((s) => s.allowedFor(user)))
                Padding(
                  padding: EdgeInsetsDirectional.only(start: s.sub ? 22 : 10, end: 10, bottom: 2),
                  child: Material(
                    color: s == current ? Brand.orange : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    child: ListTile(
                      dense: true,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      leading: Icon(s.icon, color: Colors.white, size: s.sub ? 19 : 22),
                      title: Text(s.label,
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: s.sub ? 13.5 : 14.5)),
                      trailing: s == Section.alerts && openAlerts > 0
                          ? CircleAvatar(
                              radius: 11,
                              backgroundColor: s == current ? Colors.white : Brand.orange,
                              child: Text('$openAlerts',
                                  style: TextStyle(
                                      fontSize: 11, color: s == current ? Brand.orange : Colors.white, fontWeight: FontWeight.w800)),
                            )
                          : null,
                      onTap: () => onTap(s),
                    ),
                  ),
                ),
            ]),
          ),
          const Divider(color: Colors.white12),
          ListTile(
            leading: const CircleAvatar(backgroundColor: Brand.orange, child: Icon(Icons.person, color: Colors.white)),
            title: Text(user?.name ?? '', style: const TextStyle(color: Colors.white)),
            subtitle: Text('${user?.isManager ?? false ? 'المدير' : 'موظف'} · تسجيل الخروج',
                style: const TextStyle(color: Colors.white54, fontSize: 12)),
            onTap: () => context.backend.signOut(),
          ),
        ]),
      ),
    );
  }
}

/// Standard page layout: title + optional actions + content.
class PageFrame extends StatelessWidget {
  const PageFrame({super.key, required this.title, this.subtitle, this.actions = const [], required this.child, this.scroll = true});
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget child;
  final bool scroll;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final header = Padding(
      padding: EdgeInsets.fromLTRB(24, wide ? 24 : 12, 24, 12),
      child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, runSpacing: 8, spacing: 8, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          if (wide) Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          if (subtitle != null) Text(subtitle!, style: const TextStyle(color: Brand.grey)),
        ]),
        Wrap(spacing: 8, runSpacing: 8, children: actions),
      ]),
    );
    if (!scroll) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [header, Expanded(child: child)]);
    return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
      header,
      Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: child),
    ]);
  }
}

/// A ListTile that moves its trailing buttons under the text on a phone, so the
/// title and subtitle keep the full width instead of breaking one word per line.
class AdaptiveTile extends StatelessWidget {
  const AdaptiveTile({
    super.key,
    this.leading,
    this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.isThreeLine = false,
    this.dense,
    this.contentPadding,
  });
  final Widget? leading;
  final Widget? title;
  final Widget? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool isThreeLine;
  final bool? dense;
  final EdgeInsetsGeometry? contentPadding;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth >= 560 || trailing == null) {
        return ListTile(
            leading: leading,
            title: title,
            subtitle: subtitle,
            trailing: trailing,
            onTap: onTap,
            isThreeLine: isThreeLine,
            dense: dense,
            contentPadding: contentPadding);
      }
      return InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.only(bottom: 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ListTile(leading: leading, title: title, subtitle: subtitle, dense: dense, contentPadding: contentPadding),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Align(alignment: AlignmentDirectional.centerEnd, child: trailing),
            ),
          ]),
        ),
      );
    });
  }
}

/// Form fields side by side on a wide screen, one under the other on a phone,
/// so labels like «متوسط التجهيز (دقيقة)» are never cut.
class FieldsRow extends StatelessWidget {
  const FieldsRow({super.key, required this.children, this.gap = 8});
  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < 460) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < children.length; i++) ...[if (i > 0) SizedBox(height: gap), children[i]],
        ]);
      }
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var i = 0; i < children.length; i++) ...[if (i > 0) SizedBox(width: gap), Expanded(child: children[i])],
      ]);
    });
  }
}
