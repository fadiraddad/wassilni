import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'documents_screen.dart';

class AccountTab extends StatelessWidget {
  const AccountTab({super.key, required this.me});
  final CourierMe me;

  @override
  Widget build(BuildContext context) {
    final soon = me.licenseExpiry != null && me.licenseExpiry!.difference(DateTime.now()).inDays <= 30;
    return ListView(padding: const EdgeInsets.all(14), children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            PhotoCircle(context.backend.currentUser?.avatarUrl,
                radius: 30,
                onTap: () => changePhoto(context,
                    current: context.backend.currentUser?.avatarUrl, save: context.backend.setMyAvatar)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(me.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                Text(me.phone, textDirection: TextDirection.ltr, style: const TextStyle(color: Brand.grey)),
                Row(children: [
                  const Icon(Icons.star, color: Brand.orange, size: 18),
                  Text(' ${me.rating.toStringAsFixed(1)} (${me.ratingCount} تقييم)'),
                ]),
              ]),
            ),
          ]),
        ),
      ),
      Card(
        color: soon ? context.tint(const Color(0xFFFFF3E0)) : null,
        child: ListTile(
          leading: Icon(Icons.badge_outlined, color: soon ? Brand.orange : Brand.grey),
          title: const Text('الرخصة والهوية'),
          subtitle: Text(me.licenseExpiry == null
              ? 'صوّرهم وابعتهم للإدارة'
              : soon
                  ? 'الرخصة تنتهي ${L.date(me.licenseExpiry!)}. جدّدها وابعت صورها قبل ما يتوقف حسابك'
                  : 'الرخصة تنتهي ${L.date(me.licenseExpiry!)}'),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DocumentsScreen())),
        ),
      ),
      const SizedBox(height: 4),
      const Card(child: ThemeModeTile()),
      const SizedBox(height: 4),
      const SupportCard(),
      const SizedBox(height: 4),
      Card(
        child: ListTile(
          leading: const Icon(Icons.logout, color: Brand.danger),
          title: const Text('تسجيل الخروج'),
          onTap: () => confirmSignOut(context),
        ),
      ),
      const SizedBox(height: 12),
      const AppVersionLine(),
    ]);
  }
}
