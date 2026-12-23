import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../shell.dart';
import 'banners_section.dart';
import 'coupons_section.dart';
import 'referral_section.dart';

class OffersPage extends StatelessWidget {
  const OffersPage({super.key});

  @override
  Widget build(BuildContext context) {
    return PageFrame(
      title: 'العروض والإعلانات',
      subtitle: 'لكل متجر عرض مجاني كل 30 يومًا، والعروض الإضافية مدفوعة. لا يُنشر أي عرض قبل موافقة الإدارة.',
      child: Live<List<Offer>>(
        load: (b) => b.adminOffers(),
        builder: (context, offers) {
          final pending = offers.where((o) => o.status == 'pending').toList();
          final others = offers.where((o) => o.status != 'pending').toList();
          Widget tile(Offer o) => AdaptiveTile(
                leading: CircleAvatar(
                    backgroundColor: Brand.orangeSoft,
                    child: Text('${o.discountPct.toStringAsFixed(0)}%',
                        style: const TextStyle(color: Brand.orange, fontWeight: FontWeight.w800, fontSize: 12))),
                title: Text(o.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(
                    '${o.storeName ?? ''} · من ${L.date(o.startsAt)} إلى ${L.date(o.endsAt)}${o.isPaid ? ' · مدفوع ${L.money(o.price)}' : ' · مجاني'}'),
                trailing: o.status == 'pending'
                    ? Wrap(spacing: 6, children: [
                        FilledButton(
                            onPressed: () => runAction(context, () => context.backend.reviewOffer(o.id, true), success: 'تم نشر العرض'),
                            child: const Text('موافقة')),
                        OutlinedButton(
                            onPressed: () => runAction(context, () => context.backend.reviewOffer(o.id, false)),
                            child: const Text('رفض')),
                      ])
                    : Pill(
                        switch (o.status) {
                          'approved' => o.isActive ? 'منشور' : 'مجدول/منتهي',
                          'rejected' => 'مرفوض',
                          _ => o.status,
                        },
                        color: o.status == 'approved' ? Brand.success : Brand.danger),
              );
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const BannersSection(),
            const SizedBox(height: 20),
            const CouponsSection(),
            const SizedBox(height: 20),
            const ReferralSection(),
            const SizedBox(height: 20),
            Text('بانتظار الموافقة (${pending.length})', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 8),
            Card(
                child: pending.isEmpty
                    ? const Padding(padding: EdgeInsets.all(20), child: Text('لا يوجد عروض بانتظار الموافقة'))
                    : Column(children: [for (final o in pending) tile(o)])),
            const SizedBox(height: 20),
            const Text('كل العروض', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 8),
            Card(child: Column(children: [for (final o in others) tile(o)])),
          ]);
        },
      ),
    );
  }
}
