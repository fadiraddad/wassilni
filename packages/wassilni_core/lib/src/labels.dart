import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'theme.dart';

/// Arabic labels and colours for database values.
class L {
  static String money(num v) {
    final a = v.abs();
    final s = a == a.roundToDouble() ? a.toStringAsFixed(0) : a.toStringAsFixed(2);
    // \u200E keeps the minus sign on the left inside Arabic text
    return v < 0 ? '\u200E-$s ₪' : '$s ₪';
  }

  // Western digits (as used in Palestine), Arabic AM/PM.
  static String time(DateTime d) => '${DateFormat('h:mm', 'en').format(d)} ${d.hour < 12 ? 'ص' : 'م'}';
  static String date(DateTime d) => DateFormat('d/M/yyyy', 'en').format(d);
  static String dateTime(DateTime d) => '${DateFormat('d/M', 'en').format(d)}  ${time(d)}';
  static String ago(DateTime d) {
    final m = DateTime.now().difference(d).inMinutes;
    if (m < 1) return 'الآن';
    if (m < 60) return 'قبل $m دقيقة';
    final h = m ~/ 60;
    if (h < 24) return 'قبل $h ساعة';
    return date(d);
  }

  static String orderStatus(String s, {String kind = 'store_order', String fulfillment = 'delivery'}) => switch (s) {
        'pending_review' => 'بانتظار مراجعة الإدارة',
        'pending_store' => 'بانتظار قبول المتجر',
        'preparing' => 'قيد التجهيز',
        'ready' => fulfillment == 'pickup' ? 'جاهز للاستلام من المتجر' : 'جاهز للاستلام',
        'awaiting_courier' => 'بانتظار الكابتن',
        'courier_assigned' => 'تم تعيين الكابتن',
        'picked_up' => 'في الطريق',
        'delivered' => fulfillment == 'pickup' ? 'تم الاستلام' : 'تم التسليم',
        'cancelled' => 'ملغي',
        'rejected' => 'مرفوض من المتجر',
        'on_hold' => 'معلّق بانتظار الزبون',
        'handed_over' => fulfillment == 'pickup' ? 'تم الاستلام' : 'تم التسليم للكابتن',
        _ => s,
      };

  static Color statusColor(String s) => switch (s) {
        'pending_store' || 'pending_review' => Brand.orange,
        'preparing' || 'ready' || 'on_hold' => const Color(0xFFB26A00),
        'awaiting_courier' || 'picked_up' || 'courier_assigned' => Brand.info,
        'delivered' || 'handed_over' => Brand.success,
        'cancelled' || 'rejected' => Brand.danger,
        _ => Brand.grey,
      };

  static String kind(String k) => switch (k) {
        'store_order' => 'طلب متجر',
        'store_courier_request' => 'اطلب كابتن (متجر)',
        'personal_parcel' => 'طرد',
        _ => k,
      };

  static String cycle(String c) => c == 'weekly' ? 'أسبوعية' : 'شهرية';
  static String period(DateTime a, DateTime b) => '${date(a)} - ${date(b)}';

  static String payment(String p) => p == 'card' ? 'بطاقة عند الاستلام' : 'نقدًا عند الاستلام';
  static String fulfillment(String f) => f == 'pickup' ? 'استلام من المتجر' : 'توصيل';
  static String vehicle(String v) => v == 'car' ? 'سيارة' : 'ماتور';
  static String vehicleOwner(String v) => v == 'company' ? 'مركبة الإدارة' : 'مركبته الخاصة';
  static String parcelSize(String? s) => switch (s) {
        'small' => 'صغير (ظرف أو كيس)',
        'medium' => 'متوسط (صندوق صغير)',
        'large' => 'كبير (يحمله الماتور)',
        'oversized' => 'كبير جدًا (يحتاج سيارة)',
        _ => '-',
      };
  static String feePayer(String p) => switch (p) {
        'store' => 'المتجر',
        'recipient' => 'المستلم',
        _ => 'الزبون',
      };

  static String alertType(String t) => switch (t) {
        'store_no_response' => 'المتجر لم يستجب',
        'store_rejected' => 'رفض المتجر الطلب',
        'no_courier' => 'لا يوجد كابتن',
        'store_delay' => 'تأخر المتجر',
        'oversized_parcel' => 'طرد كبير',
        'courier_issue' => 'بلاغ من كابتن',
        'customer_cancelled' => 'إلغاء من الزبون',
        'complaint' => 'شكوى',
        'license_expired' => 'رخصة منتهية',
        'change_request_expired' => 'لم يرد الزبون على التعديل',
        'new_product' => 'منتج جديد للمراجعة',
        'new_offer' => 'عرض جديد للمراجعة',
        'store_no_owner' => 'متجر بدون صاحب',
        _ => t,
      };

  static IconData alertIcon(String t) => switch (t) {
        'store_no_response' => Icons.notifications_off_outlined,
        'store_rejected' => Icons.block,
        'no_courier' => Icons.two_wheeler,
        'store_delay' => Icons.timer_outlined,
        'oversized_parcel' => Icons.inventory_2_outlined,
        'courier_issue' => Icons.report_outlined,
        'complaint' => Icons.support_agent,
        'license_expired' => Icons.badge_outlined,
        'new_product' || 'new_offer' => Icons.fact_check_outlined,
        'store_no_owner' => Icons.person_off_outlined,
        _ => Icons.warning_amber_rounded,
      };

  static String complaintStatus(String s) => switch (s) {
        'new' => 'جديدة',
        'in_review' => 'قيد المراجعة',
        'awaiting_reply' => 'بانتظار الرد',
        'resolved' => 'تمت المعالجة',
        'closed' => 'مغلقة',
        _ => s,
      };

  static String complaintCategory(String c) => switch (c) {
        'late_order' => 'تأخر الطلب',
        'missing_items' => 'نقص في المنتجات',
        'bad_behavior' => 'سوء تعامل',
        'wrong_address' => 'عنوان خاطئ',
        'courier_late' => 'تأخر الكابتن',
        'order_problem' => 'مشكلة في الطلب',
        'payment' => 'الدفع',
        'app_problem' => 'مشكلة في التطبيق',
        _ => 'أخرى',
      };

  static String role(String r) => switch (r) {
        'customer' => 'زبون',
        'store_owner' => 'متجر',
        'courier' => 'كابتن',
        'admin' => 'إدارة',
        _ => r,
      };

  static const sizeNames = {'S': 'صغير', 'M': 'وسط', 'L': 'كبير', 'XL': 'كبير جدًا', 'XXL': 'دبل'};

  /// A size as shown to people: old S/M/L/XL/XXL codes read "كبير L", store size names as they are.
  static String sizeLabel(String code) => sizeNames.containsKey(code) ? '${sizeNames[code]} $code' : code;

  /// Ready size lists the admin can start a store from, then edit.
  static const sizeTemplates = <String, List<String>>{
    'عصائر وكوكتيلات': ['صغير', 'وسط', 'كبير', 'كبير جدًا', 'دبل'],
    'مطاعم وبرغر': ['ساندويش', 'وجبة', 'وجبة عائلية'],
    'شاورما': ['عادي', 'دبل', 'صحن'],
    'بيتزا': ['صغيرة', 'وسط', 'كبيرة', 'عائلية'],
    'حلويات': ['ربع كيلو', 'نص كيلو', 'كيلو'],
    'قهوة ومشروبات': ['صغير', 'وسط', 'كبير'],
  };

  /// Icons the admin can pick for a browse section (name → icon).
  static const icons = <String, IconData>{
    'restaurant': Icons.restaurant,
    'lunch_dining': Icons.lunch_dining,
    'kebab_dining': Icons.kebab_dining,
    'local_pizza': Icons.local_pizza,
    'fastfood': Icons.fastfood,
    'set_meal': Icons.set_meal,
    'outdoor_grill': Icons.outdoor_grill,
    'ramen_dining': Icons.ramen_dining,
    'soup_kitchen': Icons.soup_kitchen,
    'egg_alt': Icons.egg_alt,
    'bakery_dining': Icons.bakery_dining,
    'whatshot': Icons.whatshot,
    'cookie': Icons.cookie,
    'cake': Icons.cake,
    'local_cafe': Icons.local_cafe,
    'icecream': Icons.icecream,
    'phishing': Icons.phishing,
    'eco': Icons.eco,
    'menu_book': Icons.menu_book,
    'sports_soccer': Icons.sports_soccer,
    'checkroom': Icons.checkroom,
    'devices': Icons.devices,
    'card_giftcard': Icons.card_giftcard,
    'pets': Icons.pets,
    'spa': Icons.spa,
    'construction': Icons.construction,
    'grain': Icons.grain,
    'nutrition': Icons.local_florist,
    'local_grocery_store': Icons.local_grocery_store,
    'local_pharmacy': Icons.local_pharmacy,
    'breakfast_dining': Icons.breakfast_dining,
    'kitchen': Icons.kitchen,
    'storefront': Icons.storefront_outlined,
    'shopping_basket': Icons.shopping_basket_outlined,
  };

  static IconData icon(String? name) => icons[name] ?? Icons.storefront_outlined;

  // default icon for each built-in section slug (stores carry only the slug)
  static const _slugIcons = {
    'restaurants': 'restaurant', 'burgers': 'lunch_dining', 'shawarma': 'kebab_dining', 'pizza': 'local_pizza',
    'meals': 'fastfood', 'broasted': 'set_meal', 'grills': 'outdoor_grill', 'asian': 'ramen_dining',
    'home_food': 'soup_kitchen', 'hummus_falafel': 'egg_alt', 'pastries': 'bakery_dining', 'smoked_meat': 'whatshot',
    'arabic_sweets': 'cookie', 'cakes': 'cake', 'drinks_sweets': 'local_cafe', 'ice_cream': 'icecream',
    'seafood': 'phishing', 'healthy': 'eco', 'books': 'menu_book', 'sport': 'sports_soccer', 'fashion': 'checkroom',
    'electronics': 'devices', 'gifts': 'card_giftcard', 'pets': 'pets', 'beauty': 'spa', 'work_tools': 'construction',
    'roastery': 'grain', 'vegetables': 'nutrition', 'butcher': 'set_meal', 'grocery': 'local_grocery_store',
    'pharmacy': 'local_pharmacy', 'bakery': 'breakfast_dining', 'home_kitchen': 'kitchen',
  };

  static IconData categoryIcon(String? slug) =>
      slug == 'parcels' ? Icons.inventory_2_outlined : icon(_slugIcons[slug]);


  static const rejectReasons = ['المنتج غير متوفر', 'المتجر مغلق', 'ضغط الطلبات', 'تعذر تجهيز الطلب'];
}
