import 'package:flutter/material.dart';

import 'backend.dart';
import 'labels.dart';
import 'models.dart';
import 'theme.dart';

/// Gives every screen access to the backend.
class BackendScope extends InheritedNotifier<Backend> {
  const BackendScope({super.key, required Backend backend, required super.child}) : super(notifier: backend);
  static Backend of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<BackendScope>()!.notifier!;
  static Backend read(BuildContext context) =>
      (context.getElementForInheritedWidgetOfExactType<BackendScope>()!.widget as BackendScope).notifier!;
}

extension BackendX on BuildContext {
  Backend get backend => BackendScope.read(this);
}

/// Loads data and reloads it whenever the backend reports a change.
class Live<T> extends StatefulWidget {
  const Live({super.key, required this.load, required this.builder, this.empty});
  final Future<T> Function(Backend b) load;
  final Widget Function(BuildContext context, T data) builder;
  final Widget? empty;
  @override
  State<Live<T>> createState() => _LiveState<T>();
}

class _LiveState<T> extends State<Live<T>> {
  T? _data;
  Object? _error;
  Backend? _b;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final b = BackendScope.read(context);
    if (b != _b) {
      _b?.removeListener(_reload);
      _b = b..addListener(_reload);
      _reload();
    }
  }

  @override
  void didUpdateWidget(covariant Live<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    _reload();
  }

  Future<void> _reload() async {
    try {
      final d = await widget.load(_b!);
      if (mounted) {
        setState(() {
          _data = d;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  void dispose() {
    _b?.removeListener(_reload);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null && _data == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.wifi_off, size: 40, color: Brand.grey),
            const SizedBox(height: 8),
            Text('$_error', textAlign: TextAlign.center),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _reload, child: const Text('إعادة المحاولة')),
          ]),
        ),
      );
    }
    if (_data == null) return const Center(child: CircularProgressIndicator());
    return widget.builder(context, _data as T);
  }
}

/// Runs an action, shows a spinner-free snackbar with the Arabic error if it fails.
Future<bool> runAction(BuildContext context, Future<void> Function() action, {String? success}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    if (success != null) messenger.showSnackBar(SnackBar(content: Text(success)));
    return true;
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e is AppException ? e.message : '$e'), backgroundColor: Brand.danger));
    return false;
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key, this.kind = 'store_order', this.fulfillment = 'delivery'});
  final String status;
  final String kind;
  final String fulfillment;
  @override
  Widget build(BuildContext context) {
    final c = L.statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: c.withValues(alpha: .1), borderRadius: BorderRadius.circular(20)),
      child: Text(L.orderStatus(status, kind: kind, fulfillment: fulfillment),
          style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 12)),
    );
  }
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.color = Brand.grey, this.icon});
  final String text;
  final Color color;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 13, color: color), const SizedBox(width: 3)],
          Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
        ]),
      );
}

/// The وصّللي wordmark.
class Logo extends StatelessWidget {
  const Logo({super.key, this.size = 28, this.light = false});
  final double size;
  final bool light;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: size * 1.25,
          height: size * 1.25,
          decoration: BoxDecoration(color: Brand.orange, borderRadius: BorderRadius.circular(size * .35)),
          child: Icon(Icons.delivery_dining, color: Colors.white, size: size * .85),
        ),
        SizedBox(width: size * .35),
        Text(Brand.name,
            style: TextStyle(
                fontFamily: Brand.font,
                fontSize: size,
                fontWeight: FontWeight.w800,
                color: light ? Colors.white : Brand.black,
                height: 1.1)),
      ]);
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.subtitle, this.trailing});
  final String title;
  final String? subtitle;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              if (subtitle != null) Text(subtitle!, style: const TextStyle(color: Brand.grey, fontSize: 12.5)),
            ]),
          ),
          if (trailing != null) trailing!,
        ]),
      );
}

class KeyValue extends StatelessWidget {
  const KeyValue(this.k, this.v, {super.key, this.bold = false, this.color});
  final String k;
  final String v;
  final bool bold;
  final Color? color;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(k, style: const TextStyle(color: Brand.grey))),
          const SizedBox(width: 12),
          Flexible(
            child: Text(v,
                textAlign: TextAlign.end,
                textDirection: RegExp(r'^[+\d\s-]+$').hasMatch(v) ? TextDirection.ltr : null,
                style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600, color: color, fontSize: bold ? 16 : null)),
          ),
        ]),
      );
}

/// A small banner shown on every screen in demo mode.
class DemoBanner extends StatelessWidget {
  const DemoBanner({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (!BackendScope.of(context).isDemo) return child;
    return Banner(
      message: 'تجريبي',
      location: BannerLocation.topStart,
      color: Brand.black,
      textStyle: const TextStyle(fontFamily: Brand.font, fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white),
      child: child,
    );
  }
}

Future<String?> askText(BuildContext context,
    {required String title, String? hint, String? initial, String ok = 'حفظ', bool required = true, int lines = 1}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
          controller: c, autofocus: true, maxLines: lines, decoration: InputDecoration(hintText: hint)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () {
            if (required && c.text.trim().isEmpty) return;
            Navigator.pop(ctx, c.text.trim());
          },
          child: Text(ok),
        ),
      ],
    ),
  );
}

Future<bool> confirm(BuildContext context, String title, {String? body, String ok = 'تأكيد', bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: body == null ? null : Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
        FilledButton(
            style: danger ? FilledButton.styleFrom(backgroundColor: Brand.danger) : null,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ok)),
      ],
    ),
  );
  return r ?? false;
}

/// A product's photo, rounded, with a plain placeholder when it has none.
/// Handles both web addresses and the demo's in-memory `data:` addresses.
class ProductThumb extends StatelessWidget {
  const ProductThumb(this.url, {super.key, this.size = 56, this.radius = 12});
  final String? url;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final u = url;
    Widget placeholder() => Container(
          color: Brand.orangeSoft,
          alignment: Alignment.center,
          child: Icon(Icons.fastfood_outlined, color: Brand.orange, size: size * .45),
        );
    Widget img;
    if (u == null || u.isEmpty) {
      img = placeholder();
    } else if (u.startsWith('data:')) {
      img = Image.memory(UriData.parse(u).contentAsBytes(),
          fit: BoxFit.cover, gaplessPlayback: true, errorBuilder: (_, __, ___) => placeholder());
    } else {
      img = Image.network(u, fit: BoxFit.cover, errorBuilder: (_, __, ___) => placeholder());
    }
    return ClipRRect(borderRadius: BorderRadius.circular(radius), child: SizedBox(width: size, height: size, child: img));
  }
}

/// Lower-cased, without diacritics, with أ/إ/آ→ا, ة→ه and ى→ي, so
/// «الأمير» matches «الامير».
String normalizeArabic(String s) => s
    .trim()
    .toLowerCase()
    .replaceAll(RegExp('[\u064B-\u0652\u0640]'), '')
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ة', 'ه')
    .replaceAll('ى', 'ي');

/// True when [query] is empty or any of [fields] contains it (see
/// [normalizeArabic]). Digits match too, so «1042» finds order #1042.
bool matchesSearch(String query, Iterable<String?> fields) {
  final q = normalizeArabic(query);
  if (q.isEmpty) return true;
  return fields.any((f) => f != null && normalizeArabic(f).contains(q));
}

/// A rounded search field with a clear button. Calls [onChanged] on every key.
class SearchBox extends StatefulWidget {
  const SearchBox({super.key, required this.hint, required this.onChanged, this.padding = EdgeInsets.zero});
  final String hint;
  final ValueChanged<String> onChanged;
  final EdgeInsetsGeometry padding;
  @override
  State<SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<SearchBox> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: widget.padding,
        child: TextField(
          controller: _c,
          textInputAction: TextInputAction.search,
          onChanged: (v) {
            setState(() {});
            widget.onChanged(v);
          },
          decoration: InputDecoration(
            hintText: widget.hint,
            prefixIcon: const Icon(Icons.search),
            isDense: true,
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: Colors.black.withValues(alpha: 0.08))),
            enabledBorder:
                OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: Colors.black.withValues(alpha: 0.08))),
            suffixIcon: _c.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'مسح',
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      _c.clear();
                      setState(() {});
                      widget.onChanged('');
                    },
                  ),
          ),
        ),
      );
}

/// Shown in place of a list when a search finds nothing.
class NoSearchResults extends StatelessWidget {
  const NoSearchResults(this.query, {super.key});
  final String query;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.search_off, size: 44, color: Brand.grey),
          const SizedBox(height: 8),
          Text('ما في نتائج لـ «${query.trim()}»', textAlign: TextAlign.center, style: const TextStyle(color: Brand.grey)),
        ]),
      );
}

/// What an order search looks in: number, names, phones, places, items.
List<String?> orderSearchFields(Order o) => [
      '${o.number}',
      '#${o.number}',
      o.storeName,
      o.courierName,
      o.courierPhone,
      o.customerName,
      o.customerPhone,
      o.recipientName,
      o.recipientPhone,
      o.pickupText,
      o.dropoffText,
      o.parcelDescription,
      for (final i in o.items) i.name,
    ];
