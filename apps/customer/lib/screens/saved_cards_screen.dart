import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wassilni_core/wassilni_core.dart';

/// «بطاقاتي» shows only when the admin switches it on (platform settings,
/// off by default; on in the demo). Real online card payment still needs a
/// payment gateway: store its card token, never the card number.
class SavedCardsGate extends StatefulWidget {
  const SavedCardsGate({super.key, required this.child});
  final Widget child;

  @override
  State<SavedCardsGate> createState() => _SavedCardsGateState();
}

class _SavedCardsGateState extends State<SavedCardsGate> {
  late final Future<PlatformSettings> _settings = context.backend.settings();

  @override
  Widget build(BuildContext context) => FutureBuilder<PlatformSettings>(
        future: _settings,
        builder: (context, s) => s.data?.savedCardsEnabled == true ? widget.child : const SizedBox.shrink(),
      );
}

/// What we would keep for a card: the gateway's token plus display details.
/// The card number and CVV never reach our servers.
class SavedCard {
  SavedCard({required this.id, required this.brand, required this.last4, required this.expiry, required this.holder});
  final String id;
  final String brand; // visa | mastercard
  final String last4;
  final String expiry; // MM/YY
  final String holder;
}

/// Demo-only list, kept in memory.
final savedCards = ValueNotifier<List<SavedCard>>([
  SavedCard(id: 'c1', brand: 'visa', last4: '4242', expiry: '08/28', holder: 'AHMAD'),
]);
final defaultCardId = ValueNotifier<String?>('c1');

class SavedCardsScreen extends StatelessWidget {
  const SavedCardsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(backgroundColor: Colors.white, title: Text(tr('بطاقاتي'))),
      body: ListenableBuilder(
        listenable: Listenable.merge([savedCards, defaultCardId]),
        builder: (context, _) {
          final cards = savedCards.value;
          return ListView(padding: const EdgeInsets.all(20), children: [
            const _ComingSoonNote(),
            const SizedBox(height: 16),
            if (cards.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Column(children: [
                  Icon(Icons.credit_card_off_outlined, size: 56, color: Brand.grey),
                  SizedBox(height: 8),
                  Text(tr('ما عندك بطاقات محفوظة'), style: TextStyle(color: Brand.grey)),
                ]),
              ),
            for (final c in cards) ...[
              CardFace(card: c, isDefault: defaultCardId.value == c.id),
              Row(children: [
                if (defaultCardId.value != c.id)
                  TextButton.icon(
                    onPressed: () => defaultCardId.value = c.id,
                    icon: const Icon(Icons.check_circle_outline),
                    label: Text(tr('اجعلها الأساسية')),
                  ),
                const Spacer(),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Brand.danger),
                  onPressed: () async {
                    if (await confirm(context, tr('بدك تحذف البطاقة المنتهية بـ {0}؟', [c.last4]), ok: tr('حذف'), danger: true)) {
                      savedCards.value = [for (final x in savedCards.value) if (x.id != c.id) x];
                      if (defaultCardId.value == c.id) {
                        defaultCardId.value = savedCards.value.isEmpty ? null : savedCards.value.first.id;
                      }
                    }
                  },
                  icon: const Icon(Icons.delete_outline),
                  label: Text(tr('حذف')),
                ),
              ]),
              const SizedBox(height: 12),
            ],
            const SizedBox(height: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
                foregroundColor: Brand.orange,
                side: const BorderSide(color: Brand.orange, width: 1.5),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AddCardScreen())),
              icon: const Icon(Icons.add_card),
              label: Text(tr('إضافة بطاقة'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ),
          ]);
        },
      ),
    );
  }
}

class _ComingSoonNote extends StatelessWidget {
  const _ComingSoonNote();
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Brand.orangeSoft, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          Icon(Icons.lock_outline, color: Brand.orange),
          SizedBox(width: 10),
          Expanded(
              child: Text(tr('بياناتك محمية: رقم البطاقة بنحفظه عند شركة الدفع المرخّصة، مش عنا.'),
                  style: TextStyle(fontSize: 13, height: 1.5))),
        ]),
      );
}

/// The card drawn in وصّللي colours.
class CardFace extends StatelessWidget {
  const CardFace({super.key, required this.card, this.isDefault = false});
  final SavedCard card;
  final bool isDefault;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1.6,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            begin: AlignmentDirectional.topStart,
            end: AlignmentDirectional.bottomEnd,
            colors: [Brand.black, Color(0xFF3A3A3A)],
          ),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 16, offset: Offset(0, 6))],
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Logo(size: 18, light: true),
              const Spacer(),
              if (isDefault)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(color: Brand.orange, borderRadius: BorderRadius.circular(20)),
                  child: Text(tr('الأساسية'),
                      style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                ),
            ]),
            const Spacer(),
            Text('••••  ••••  ••••  ${card.last4}',
                style: const TextStyle(color: Colors.white, fontSize: 22, letterSpacing: 2, fontWeight: FontWeight.w700)),
            const SizedBox(height: 14),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(card.holder.isEmpty ? ' ' : card.holder.toUpperCase(),
                      style: const TextStyle(color: Colors.white70, fontSize: 13)),
                  Text(card.expiry, style: const TextStyle(color: Colors.white70, fontSize: 13)),
                ]),
              ),
              _BrandMark(brand: card.brand),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// A plain text mark for the network (no third-party logos).
class _BrandMark extends StatelessWidget {
  const _BrandMark({required this.brand});
  final String brand;
  @override
  Widget build(BuildContext context) => Text(
        switch (brand) { 'visa' => 'VISA', 'mastercard' => 'MASTERCARD', _ => 'CARD' },
        style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic),
      );
}

String cardBrandOf(String digits) {
  if (digits.startsWith('4')) return 'visa';
  if (RegExp(r'^(5[1-5]|2[2-7])').hasMatch(digits)) return 'mastercard';
  return 'card';
}

bool luhnOk(String digits) {
  if (digits.length < 13 || digits.length > 19) return false;
  var sum = 0;
  for (var i = 0; i < digits.length; i++) {
    var d = int.parse(digits[digits.length - 1 - i]);
    if (i.isOdd) {
      d *= 2;
      if (d > 9) d -= 9;
    }
    sum += d;
  }
  return sum % 10 == 0;
}

class AddCardScreen extends StatefulWidget {
  const AddCardScreen({super.key});
  @override
  State<AddCardScreen> createState() => _AddCardScreenState();
}

class _AddCardScreenState extends State<AddCardScreen> {
  final _number = TextEditingController();
  final _expiry = TextEditingController();
  final _cvv = TextEditingController();
  final _holder = TextEditingController();
  bool _makeDefault = true;
  String? _error;

  String get _digits => _number.text.replaceAll(RegExp(r'\D'), '');

  @override
  void dispose() {
    for (final c in [_number, _expiry, _cvv, _holder]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _validate() {
    if (!luhnOk(_digits)) return tr('رقم البطاقة مش صحيح');
    final m = RegExp(r'^(\d\d)/(\d\d)$').firstMatch(_expiry.text);
    if (m == null) return tr('اكتب تاريخ الانتهاء هيك: 08/28');
    final month = int.parse(m[1]!), year = 2000 + int.parse(m[2]!);
    final now = DateTime.now();
    if (month < 1 || month > 12 || DateTime(year, month + 1).isBefore(DateTime(now.year, now.month, 1))) {
      return tr('البطاقة منتهية أو التاريخ غلط');
    }
    if (!RegExp(r'^\d{3,4}$').hasMatch(_cvv.text)) return tr('رمز CVV لازم يكون 3 أو 4 أرقام');
    return null;
  }

  void _save() {
    final err = _validate();
    setState(() => _error = err);
    if (err != null) return;
    // Demo only: keep display details. The real version sends the number to
    // the gateway's SDK and keeps only the token it returns.
    final card = SavedCard(
      id: 'c${DateTime.now().microsecondsSinceEpoch}',
      brand: cardBrandOf(_digits),
      last4: _digits.substring(_digits.length - 4),
      expiry: _expiry.text,
      holder: _holder.text.trim(),
    );
    savedCards.value = [...savedCards.value, card];
    if (_makeDefault || defaultCardId.value == null) defaultCardId.value = card.id;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(SnackBar(content: Text(tr('انضافت البطاقة'))));
  }

  @override
  Widget build(BuildContext context) {
    final preview = SavedCard(
      id: '',
      brand: cardBrandOf(_digits),
      last4: _digits.length >= 4 ? _digits.substring(_digits.length - 4) : '••••',
      expiry: _expiry.text.isEmpty ? 'MM/YY' : _expiry.text,
      holder: _holder.text.isEmpty ? tr('الاسم على البطاقة') : _holder.text,
    );
    InputDecoration deco(String label, {String? hint, IconData? icon}) => InputDecoration(
          labelText: label,
          hintText: hint,
          prefixIcon: icon == null ? null : Icon(icon),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        );
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(backgroundColor: Colors.white, title: Text(tr('إضافة بطاقة'))),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        CardFace(card: preview),
        const SizedBox(height: 24),
        TextField(
          controller: _number,
          keyboardType: TextInputType.number,
          textDirection: TextDirection.ltr,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(19), _GroupDigits()],
          decoration: deco(tr('رقم البطاقة'), hint: '0000 0000 0000 0000', icon: Icons.credit_card),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _expiry,
              keyboardType: TextInputType.number,
              textDirection: TextDirection.ltr,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4), _ExpiryFormat()],
              decoration: deco(tr('تاريخ الانتهاء'), hint: 'MM/YY'),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _cvv,
              keyboardType: TextInputType.number,
              textDirection: TextDirection.ltr,
              obscureText: true,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
              decoration: deco('CVV', hint: '123'),
            ),
          ),
        ]),
        const SizedBox(height: 14),
        TextField(
          controller: _holder,
          textCapitalization: TextCapitalization.characters,
          decoration: deco(tr('الاسم على البطاقة'), icon: Icons.person_outline),
          onChanged: (_) => setState(() {}),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _makeDefault,
          onChanged: (v) => setState(() => _makeDefault = v),
          title: Text(tr('اجعلها البطاقة الأساسية')),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(_error!, style: const TextStyle(color: Brand.danger, fontWeight: FontWeight.w700)),
          ),
        const SizedBox(height: 8),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(54),
            backgroundColor: Brand.orange,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onPressed: _save,
          child: Text(tr('حفظ البطاقة'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        ),
        const SizedBox(height: 12),
        const _ComingSoonNote(),
      ]),
    );
  }
}

class _GroupDigits extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final d = newValue.text.replaceAll(' ', '');
    final b = StringBuffer();
    for (var i = 0; i < d.length; i++) {
      if (i > 0 && i % 4 == 0) b.write(' ');
      b.write(d[i]);
    }
    final t = b.toString();
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}

class _ExpiryFormat extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final d = newValue.text.replaceAll('/', '');
    final t = d.length > 2 ? '${d.substring(0, 2)}/${d.substring(2)}' : d;
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}
