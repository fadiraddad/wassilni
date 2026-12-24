import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:printing/printing.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'escpos.dart';
import 'net_send_stub.dart' if (dart.library.io) 'net_send_io.dart';
import 'receipt_image.dart';

/// How this phone / tablet / POS machine prints. Kept on the device, because
/// each device has its own printer.
class PrinterSettings {
  const PrinterSettings({
    this.type = 'none',
    this.btName,
    this.btAddress,
    this.host,
    this.port = 9100,
    this.paperMm = 58,
    this.printWhen = 'arrive',
    this.copies = 1,
  });

  /// none | bluetooth (also the printer inside Sunmi-type POS machines) | network | system
  final String type;
  final String? btName;
  final String? btAddress;
  final String? host;
  final int port;
  final int paperMm; // 58 | 80
  /// arrive: as soon as a new order reaches the store · accept: after «قبول» · manual: only the «طباعة» button
  final String printWhen;
  final int copies;

  /// Bluetooth and Wi-Fi can print while the app is closed (Android); the phone's print dialog can't.
  bool get printsInBackground => ready && printWhen == 'arrive' && (type == 'bluetooth' || type == 'network');

  bool get ready => switch (type) {
        'bluetooth' => btAddress != null,
        'network' => (host ?? '').isNotEmpty,
        'system' => true,
        _ => false,
      };

  String get summary => switch (type) {
        'bluetooth' => 'بلوتوث · ${btName ?? 'اختار الطابعة'} · $paperMm ملم',
        'network' => 'واي فاي · ${host ?? ''} · $paperMm ملم',
        'system' => 'طباعة التلفون · $paperMm ملم',
        _ => 'مش مفعّلة',
      };

  PrinterSettings copyWith(
          {String? type,
          String? btName,
          String? btAddress,
          String? host,
          int? port,
          int? paperMm,
          String? printWhen,
          int? copies}) =>
      PrinterSettings(
        type: type ?? this.type,
        btName: btName ?? this.btName,
        btAddress: btAddress ?? this.btAddress,
        host: host ?? this.host,
        port: port ?? this.port,
        paperMm: paperMm ?? this.paperMm,
        printWhen: printWhen ?? this.printWhen,
        copies: copies ?? this.copies,
      );

  Map<String, dynamic> toJson() => {
        'type': type,
        'btName': btName,
        'btAddress': btAddress,
        'host': host,
        'port': port,
        'paperMm': paperMm,
        'printWhen': printWhen,
        'copies': copies,
      };

  factory PrinterSettings.fromJson(Map<String, dynamic> j) => PrinterSettings(
        type: j['type'] ?? 'none',
        btName: j['btName'],
        btAddress: j['btAddress'],
        host: j['host'],
        port: j['port'] ?? 9100,
        paperMm: j['paperMm'] ?? 58,
        // older saves had autoPrint (print on accept)
        printWhen: j['printWhen'] ?? (j['autoPrint'] == false ? 'manual' : j['autoPrint'] == true ? 'accept' : 'arrive'),
        copies: j['copies'] ?? 1,
      );

  static const _key = 'receipt_printer';

  static Future<PrinterSettings> load({bool fresh = false}) async {
    final saved = await DeviceLists.get(_key, fresh: fresh);
    if (saved.isEmpty) return const PrinterSettings();
    try {
      return PrinterSettings.fromJson(jsonDecode(saved.first) as Map<String, dynamic>);
    } catch (_) {
      return const PrinterSettings();
    }
  }

  Future<void> save() => DeviceLists.set(_key, [jsonEncode(toJson())]);
}

/// Orders already printed automatically on this device, so each prints once.
class PrintedOrders {
  static const _key = 'receipt_printed_orders';

  /// true the first time for [orderId] (and remembers it), false after that.
  /// Reads fresh, because a background print may have claimed it meanwhile.
  static Future<bool> claim(String orderId) async {
    final list = await DeviceLists.get(_key, fresh: true);
    if (list.contains(orderId)) return false;
    final next = [...list, orderId];
    await DeviceLists.set(_key, next.length > 300 ? next.sublist(next.length - 300) : next);
    return true;
  }

  /// A print that failed: let the next try (app opened) print it.
  static Future<void> release(String orderId) async {
    final list = await DeviceLists.get(_key, fresh: true);
    if (list.contains(orderId)) await DeviceLists.set(_key, [...list]..remove(orderId));
  }
}

/// Bluetooth is only on the phone / tablet apps (not the web demo).
bool get bluetoothPossible => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);
bool get networkPossible => !kIsWeb;

/// Paired Bluetooth printers (pair the printer in the phone's Bluetooth settings first).
Future<List<({String name, String address})>> pairedPrinters() async {
  if (!bluetoothPossible) return const [];
  if (!await PrintBluetoothThermal.isPermissionBluetoothGranted) {
    throw AppException('اسمح للتطبيق باستخدام البلوتوث من إعدادات التلفون');
  }
  if (!await PrintBluetoothThermal.bluetoothEnabled) throw AppException('شغّل البلوتوث بالتلفون');
  final list = await PrintBluetoothThermal.pairedBluetooths;
  return [for (final d in list) (name: d.name, address: d.macAdress)];
}

/// Prints [o] with the device's printer. Throws [AppException] with a clear message.
Future<void> printReceipt(Order o, PrinterSettings s) async {
  if (!s.ready) throw AppException('ما في طابعة مضبوطة. افتح «طابعة الفواتير» من حسابي.');
  final img = await drawReceipt(o, paperMm: s.paperMm);
  switch (s.type) {
    case 'bluetooth':
      if (!bluetoothPossible) throw AppException('البلوتوث بيشتغل من تطبيق المتجر على التلفون أو التابلت');
      if (!await PrintBluetoothThermal.connectionStatus) {
        final ok = await PrintBluetoothThermal.connect(macPrinterAddress: s.btAddress!);
        if (!ok) throw AppException('ما قدرنا نتصل بالطابعة «${s.btName ?? ''}». تأكد إنها شغّالة وقريبة.');
      }
      final ok = await PrintBluetoothThermal.writeBytes(escPosForImage(img, copies: s.copies));
      if (!ok) throw AppException('انقطع الاتصال بالطابعة، جرّب مرة ثانية');
    case 'network':
      try {
        await sendToNetworkPrinter(s.host!, s.port, escPosForImage(img, copies: s.copies));
      } on UnsupportedError catch (e) {
        throw AppException('${e.message}');
      } catch (_) {
        throw AppException('ما قدرنا نوصل للطابعة على ${s.host}. تأكد إنها والتلفون على نفس شبكة الواي فاي.');
      }
    case 'system':
      final mm = s.paperMm >= 80 ? 80.0 : 58.0;
      final format = PdfPageFormat(mm * PdfPageFormat.mm, img.height * mm / img.width * PdfPageFormat.mm, marginAll: 0);
      await Printing.layoutPdf(
        name: 'طلب ${o.number}',
        format: format,
        onLayout: (_) async {
          final doc = pw.Document();
          for (var i = 0; i < s.copies; i++) {
            doc.addPage(pw.Page(pageFormat: format, build: (_) => pw.Image(pw.MemoryImage(img.png), fit: pw.BoxFit.fill)));
          }
          return doc.save();
        },
      );
  }
}
