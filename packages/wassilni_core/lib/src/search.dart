import 'package:flutter/material.dart';

import 'models.dart';
import 'theme.dart';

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
            fillColor: context.card,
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
