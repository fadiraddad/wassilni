import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

/// The receipt drawn as a black-and-white picture, so Arabic prints right on
/// any thermal printer (their built-in fonts have no Arabic).
class ReceiptImage {
  const ReceiptImage(this.width, this.height, this.rgba, this.png);
  final int width;
  final int height;
  final Uint8List rgba; // 4 bytes a pixel
  final Uint8List png;
}

/// Printable dots across the paper: 58 mm → 384, 80 mm → 576.
int paperDots(int paperMm) => paperMm >= 80 ? 576 : 384;

/// One line of the receipt.
sealed class _Line {
  const _Line();
}

class _Text extends _Line {
  const _Text(this.text, {this.size = 22, this.bold = false, this.center = false});
  final String text;
  final double size;
  final bool bold;
  final bool center;
}

/// Right side: [start] (the name), left side: [end] (the price).
class _Row extends _Line {
  const _Row(this.start, this.end, {this.size = 22, this.bold = false});
  final String start;
  final String end;
  final double size;
  final bool bold;
}

class _Rule extends _Line {
  const _Rule({this.thick = false});
  final bool thick;
}

class _Gap extends _Line {
  const _Gap(this.h);
  final double h;
}

List<_Line> _lines(Order o) {
  final products = o.subtotal - o.discountTotal;
  return [
    _Text(Brand.name, size: 30, bold: true, center: true),
    if (o.storeName != null) _Text(o.storeName!, size: 24, bold: true, center: true),
    const _Gap(6),
    const _Rule(thick: true),
    _Text('طلب #${o.number}', size: 40, bold: true, center: true),
    _Text(L.fulfillment(o.fulfillment), size: 26, bold: true, center: true),
    if (o.scheduledFor != null) _Text('مجدول لـ ${L.dateTime(o.scheduledFor!)}', size: 24, bold: true, center: true),
    _Text(L.dateTime(o.createdAt), size: 20, center: true),
    const _Rule(thick: true),
    if (o.customerName != null) _Row('الزبون', o.customerName!),
    if (o.prepMinutes != null) _Row('مدة التجهيز', '${o.prepMinutes} دقيقة'),
    if (o.expectedReadyAt != null) _Row('جاهز الساعة', L.time(o.expectedReadyAt!)),
    if (o.customerName != null || o.prepMinutes != null) const _Rule(),
    for (final i in o.items) ...[
      _Row('${i.quantity}× ${i.title}', L.money(i.lineTotal), bold: true, size: 24),
      if (i.addonsText != null) _Text('   ${i.addonsText}', size: 21),
      if (i.notes != null && i.notes!.trim().isNotEmpty) _Text('   ملاحظة: ${i.notes}', size: 21),
      const _Gap(4),
    ],
    const _Rule(),
    if (o.discountTotal > 0) ...[
      _Row('مجموع المنتجات', L.money(o.subtotal)),
      _Row('الخصم', L.money(-o.discountTotal)),
    ],
    _Row('المجموع', L.money(products), bold: true, size: 28),
    _Row('الدفع', L.payment(o.paymentMethod)),
    if (o.notes != null && o.notes!.trim().isNotEmpty) ...[
      const _Rule(),
      _Text('ملاحظات الزبون:', bold: true),
      _Text(o.notes!),
    ],
    const _Rule(thick: true),
    const _Text('شكرًا لكم', size: 22, center: true),
  ];
}

TextPainter _paint(String s, double size, bool bold, double maxWidth, TextAlign align) => TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontFamily: Brand.font,
          fontFamilyFallback: Brand.fontFallback,
          fontSize: size,
          height: 1.25,
          fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
          color: Colors.black,
        ),
      ),
      textDirection: TextDirection.rtl,
      textAlign: align,
    )..layout(minWidth: maxWidth, maxWidth: maxWidth);

/// Draws the receipt for [o] on paper [paperMm] wide.
Future<ReceiptImage> drawReceipt(Order o, {int paperMm = 58}) async {
  final w = paperDots(paperMm).toDouble();
  final big = paperMm >= 80 ? 1.25 : 1.0; // wider paper → bigger letters
  const pad = 8.0;
  final inner = w - pad * 2;

  // lay out first to know the height
  final ops = <void Function(Canvas, double)>[];
  final heights = <double>[];
  for (final l in _lines(o)) {
    switch (l) {
      case _Text():
        final tp = _paint(l.text, l.size * big, l.bold, inner, l.center ? TextAlign.center : TextAlign.right);
        heights.add(tp.height);
        ops.add((c, y) => tp.paint(c, Offset(pad, y)));
      case _Row():
        final price = _paint(l.end, l.size * big, l.bold, inner * .45, TextAlign.left);
        final priceW = price.computeLineMetrics().fold<double>(0, (m, e) => e.width > m ? e.width : m);
        final name = _paint(l.start, l.size * big, l.bold, inner - priceW - 12, TextAlign.right);
        heights.add(name.height > price.height ? name.height : price.height);
        ops.add((c, y) {
          name.paint(c, Offset(w - pad - name.width, y));
          price.paint(c, Offset(pad, y)); // left-aligned inside its box
        });
      case _Rule():
        heights.add(l.thick ? 14 : 12);
        ops.add((c, y) => c.drawLine(
            Offset(pad, y + 6),
            Offset(w - pad, y + 6),
            Paint()
              ..color = Colors.black
              ..strokeWidth = l.thick ? 3 : 1.5));
      case _Gap():
        heights.add(l.h);
        ops.add((c, y) {});
    }
  }
  final h = (heights.fold<double>(0, (a, b) => a + b) + pad * 2).ceil();

  final rec = ui.PictureRecorder();
  final c = Canvas(rec, Rect.fromLTWH(0, 0, w, h.toDouble()));
  c.drawRect(Rect.fromLTWH(0, 0, w, h.toDouble()), Paint()..color = Colors.white);
  var y = pad;
  for (var i = 0; i < ops.length; i++) {
    ops[i](c, y);
    y += heights[i];
  }
  final img = await rec.endRecording().toImage(w.toInt(), h);
  final rgba = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
  final png = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  img.dispose();
  return ReceiptImage(w.toInt(), h, rgba, png);
}
