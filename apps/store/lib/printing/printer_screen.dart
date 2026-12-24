import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'battery.dart';
import 'printer.dart';
import 'receipt_image.dart';

/// «طابعة الفواتير»: choose how this device prints, paper width, auto print, test.
class PrinterScreen extends StatefulWidget {
  const PrinterScreen({super.key});
  @override
  State<PrinterScreen> createState() => _PrinterScreenState();
}

class _PrinterScreenState extends State<PrinterScreen> {
  PrinterSettings? _s;
  List<({String name, String address})>? _paired;
  bool _busy = false;
  final _host = TextEditingController();

  @override
  void initState() {
    super.initState();
    PrinterSettings.load().then((s) {
      if (!mounted) return;
      _host.text = s.host ?? '';
      setState(() => _s = s);
      if (s.type == 'bluetooth') _loadPaired();
    });
  }

  Future<void> _set(PrinterSettings s) async {
    setState(() => _s = s);
    await s.save();
  }

  Future<void> _loadPaired() async {
    try {
      final list = await pairedPrinters();
      if (mounted) setState(() => _paired = list);
    } catch (e) {
      if (mounted) {
        setState(() => _paired = const []);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e is AppException ? e.message : '$e')));
      }
    }
  }

  Future<void> _test() async {
    final s = _s!;
    setState(() => _busy = true);
    try {
      await printReceipt(_sample(), s);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('انبعتت فاتورة تجربة للطابعة')));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e is AppException ? e.message : 'ما زبطت الطباعة: $e')));
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  static Order _sample() => Order.fromJson({
        'id': 'test',
        'order_number': 1234,
        'kind': 'store_order',
        'status': 'preparing',
        'fulfillment': 'delivery',
        'stores': {'name': 'فاتورة تجربة'},
        'customer_name': 'أحمد',
        'subtotal': 46,
        'discount_total': 4,
        'delivery_fee': 10,
        'total': 52,
        'payment_method': 'cash',
        'prep_minutes': 15,
        'notes': 'بدون بصل لو سمحت',
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'order_items': [
          {'product_name': 'فخفخينا', 'unit_price': 20, 'quantity': 2, 'line_total': 40, 'size_code': 'كبير',
           'addons': [{'name': 'قشطة', 'price': 3}]},
          {'product_name': 'بطاطا مقلية', 'unit_price': 6, 'quantity': 1, 'line_total': 6},
        ],
      });

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return Scaffold(
      appBar: AppBar(title: const Text('طابعة الفواتير')),
      body: s == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              const Text('لما تقبل طلب، بتطلع فاتورة صغيرة فيها رقم الطلب والأصناف والإضافات والمجموع.',
                  style: TextStyle(color: Brand.grey)),
              const SizedBox(height: 16),
              const Text('نوع الطابعة', style: TextStyle(fontWeight: FontWeight.w800)),
              RadioGroup<String>(
                groupValue: s.type,
                onChanged: (v) {
                  _set(s.copyWith(type: v));
                  if (v == 'bluetooth') _loadPaired();
                },
                child: Column(children: [
                  const RadioListTile(value: 'none', title: Text('بدون طابعة')),
                  RadioListTile(
                    value: 'bluetooth',
                    enabled: bluetoothPossible,
                    title: const Text('بلوتوث'),
                    subtitle: const Text('طابعة فواتير بلوتوث، أو الطابعة اللي جوّا جهاز الكاشير (بتطلع باسم InnerPrinter)'),
                  ),
                  RadioListTile(
                    value: 'network',
                    enabled: networkPossible,
                    title: const Text('واي فاي / شبكة'),
                    subtitle: const Text('طابعة موصولة على راوتر المحل'),
                  ),
                  const RadioListTile(
                    value: 'system',
                    title: Text('طباعة التلفون'),
                    subtitle: Text('لأي طابعة ثانية مضافة بإعدادات الطباعة بالتلفون أو الجهاز'),
                  ),
                ]),
              ),
              if (s.type == 'bluetooth') ...[
                const Divider(),
                Row(children: [
                  const Expanded(child: Text('الطابعة', style: TextStyle(fontWeight: FontWeight.w800))),
                  TextButton.icon(onPressed: _loadPaired, icon: const Icon(Icons.refresh), label: const Text('تحديث')),
                ]),
                if (_paired == null)
                  const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()))
                else if (_paired!.isEmpty)
                  const Text('ما لقينا طابعات. أول إشي اعمل «اقتران» (Pair) للطابعة من إعدادات البلوتوث بالتلفون، وبعدين ارجع هون واضغط تحديث.',
                      style: TextStyle(color: Brand.grey))
                else
                  RadioGroup<String>(
                    groupValue: s.btAddress,
                    onChanged: (v) => _set(s.copyWith(btAddress: v, btName: _paired!.firstWhere((d) => d.address == v).name)),
                    child: Column(children: [
                      for (final d in _paired!)
                        RadioListTile(
                          value: d.address,
                          title: Text(d.name.isEmpty ? 'طابعة' : d.name),
                          subtitle: Text(d.address, textDirection: TextDirection.ltr, textAlign: TextAlign.start),
                        ),
                    ]),
                  ),
              ],
              if (s.type == 'network') ...[
                const Divider(),
                TextField(
                  controller: _host,
                  keyboardType: TextInputType.url,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(
                      labelText: 'عنوان الطابعة (IP)', hintText: '192.168.1.100', helperText: 'بتلاقيه على ورقة بتطبعها الطابعة لما تضغط زرها مطوّل'),
                  onChanged: (v) => _set(s.copyWith(host: v.trim())),
                ),
              ],
              if (s.type != 'none') ...[
                const Divider(height: 32),
                const Text('عرض الورق', style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: const [ButtonSegment(value: 58, label: Text('58 ملم')), ButtonSegment(value: 80, label: Text('80 ملم'))],
                  selected: {s.paperMm},
                  onSelectionChanged: (v) => _set(s.copyWith(paperMm: v.first)),
                ),
                const SizedBox(height: 8),
                const SizedBox(height: 12),
                const Text('إيمتى تطبع لحالها؟', style: TextStyle(fontWeight: FontWeight.w800)),
                RadioGroup<String>(
                  groupValue: s.printWhen,
                  onChanged: (v) => _set(s.copyWith(printWhen: v)),
                  child: const Column(children: [
                    RadioListTile(
                      value: 'arrive',
                      title: Text('أول ما يوصل الطلب'),
                      subtitle: Text('بتطلع الفاتورة لحالها مع صوت الطلب الجديد، حتى والتطبيق مسكّر (أندرويد).'),
                    ),
                    RadioListTile(value: 'accept', title: Text('لما أقبل الطلب'), subtitle: Text('وبتطلع عليها مدة التجهيز')),
                    RadioListTile(value: 'manual', title: Text('بس لما أضغط «طباعة»')),
                  ]),
                ),
                const Text('وبتقدر تطبع أي طلب بأي وقت من زر «طباعة».', style: TextStyle(color: Brand.grey, fontSize: 12)),
                if (s.printWhen == 'arrive') _ClosedAppCard(settings: s),
                const SizedBox(height: 8),
                Row(children: [
                  const Expanded(child: Text('عدد النسخ', style: TextStyle(fontWeight: FontWeight.w700))),
                  IconButton(
                      onPressed: s.copies > 1 ? () => _set(s.copyWith(copies: s.copies - 1)) : null,
                      icon: const Icon(Icons.remove_circle_outline)),
                  Text('${s.copies}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  IconButton(
                      onPressed: s.copies < 3 ? () => _set(s.copyWith(copies: s.copies + 1)) : null,
                      icon: const Icon(Icons.add_circle_outline)),
                ]),
                const SizedBox(height: 12),
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  icon: _busy
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.print),
                  label: const Text('اطبع فاتورة تجربة'),
                  onPressed: _busy || !s.ready ? null : _test,
                ),
                const SizedBox(height: 16),
                const Text('شكل الفاتورة', style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Center(
                  child: FutureBuilder<ReceiptImage>(
                    key: ValueKey(s.paperMm),
                    future: drawReceipt(_sample(), paperMm: s.paperMm),
                    builder: (_, snap) => snap.hasData
                        ? Container(
                            decoration: BoxDecoration(border: Border.all(color: Brand.surface), boxShadow: const [
                              BoxShadow(blurRadius: 8, color: Colors.black12),
                            ]),
                            child: Image.memory(snap.data!.png, width: snap.data!.width / 1.6),
                          )
                        : const SizedBox(height: 120),
                  ),
                ),
              ],
            ]),
    );
  }
}

/// After «قبول»: prints when this device prints on accept. Errors show as a message.
Future<void> autoPrintReceipt(BuildContext context, Order o) async {
  final s = await PrinterSettings.load();
  if (!s.ready || s.printWhen != 'accept') return;
  if (!await PrintedOrders.claim('${o.id}:accept') || !context.mounted) return;
  await printNow(context, o, settings: s);
}

final _arrivalBusy = <String>{}; // printing now in this run, checked before any wait

/// A new order reached the store: prints it once (per device, also counting
/// prints made while the app was closed) when this device prints on arrival.
Future<void> printOnArrival(BuildContext context, Order o) async {
  if (!_arrivalBusy.add(o.id)) return;
  try {
    final s = await PrinterSettings.load(fresh: true);
    if (!s.ready || s.printWhen != 'arrive') return;
    if (!await PrintedOrders.claim(o.id) || !context.mounted) return;
    await printNow(context, o, settings: s);
  } finally {
    _arrivalBusy.remove(o.id);
  }
}

/// The «طباعة» button.
Future<void> printNow(BuildContext context, Order o, {PrinterSettings? settings}) async {
  final messenger = ScaffoldMessenger.of(context);
  // the app's main navigator: still there after the order sheet that called us has closed
  final nav = Navigator.of(context, rootNavigator: true);
  final s = settings ?? await PrinterSettings.load();
  if (!s.ready) {
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 4),
      persist: false, // a message with a button would otherwise stay until tapped
      content: const Text('ما في طابعة مضبوطة على هالجهاز'),
      action: SnackBarAction(
          label: 'اضبطها', onPressed: () => nav.push(MaterialPageRoute(builder: (_) => const PrinterScreen()))),
    ));
    return;
  }
  try {
    await printReceipt(o, s);
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e is AppException ? e.message : 'ما زبطت الطباعة: $e')));
  }
}


/// Printing while the app is closed: what works, and the battery saver switch.
class _ClosedAppCard extends StatefulWidget {
  const _ClosedAppCard({required this.settings});
  final PrinterSettings settings;
  @override
  State<_ClosedAppCard> createState() => _ClosedAppCardState();
}

class _ClosedAppCardState extends State<_ClosedAppCard> with WidgetsBindingObserver {
  bool? _free;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // back from the phone's settings
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final v = await BatterySaver.unrestricted();
    if (mounted) setState(() => _free = v);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final String text;
    Widget? action;
    var good = false;
    if (!BatterySaver.applies) {
      text = 'على الآيفون لازم يضل التطبيق مفتوح لتطلع الفاتورة. الإشعار بصوته بيوصل دايمًا.';
    } else if (s.type == 'system') {
      text = '«طباعة التلفون» بتشتغل بس والتطبيق مفتوح. للطباعة والتطبيق مسكّر اختار بلوتوث أو واي فاي.';
    } else if (_free == false) {
      text = 'عشان تنطبع الطلبات والتطبيق مسكّر، اسمح للتطبيق يشتغل بالخلفية: '
          'افتح الإعدادات، دوّر على «Wassilli Partner» واختار «بدون قيود» أو «عدم التحسين».\n'
          'على شاومي كمان: الإعدادات ← التطبيقات ← Wassilli Partner ← شغّل «التشغيل التلقائي».';
      action = OutlinedButton.icon(
        icon: const Icon(Icons.battery_saver_outlined),
        label: const Text('افتح إعدادات البطارية'),
        onPressed: BatterySaver.openSettings,
      );
    } else {
      good = true;
      text = 'جاهز ✓ الطلبات بتنطبع حتى لو التطبيق مسكّر. خلّي البلوتوث والطابعة شغّالين.';
    }
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: good ? context.tint(const Color(0xFFE8F5E9)) : context.soft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('والتطبيق مسكّر', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(text),
        if (action != null) ...[const SizedBox(height: 8), action],
      ]),
    );
  }
}
