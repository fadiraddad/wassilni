import 'dart:typed_data';

import 'package:excel/excel.dart' as xl;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// One table of a report: a sheet in Excel, a section in the PDF.
class ReportSheet {
  const ReportSheet(
      {required this.name, required this.headers, required this.rows, this.summary = const [], this.counts = const {}});
  final String name;
  final List<String> headers;

  /// Cells are String or num (numbers stay numbers in Excel).
  final List<List<Object?>> rows;

  /// Label/value lines shown above the table (totals, period…).
  final List<(String, String)> summary;

  /// Columns holding whole numbers (counts, order numbers): shown without decimals.
  /// Needed because on the web 1 and 1.0 are the same number.
  final Set<int> counts;
}

class ReportDoc {
  const ReportDoc({required this.title, required this.fileName, this.subtitle, required this.sheets});
  final String title;
  final String? subtitle;

  /// Without extension. Arabic is fine.
  final String fileName;
  final List<ReportSheet> sheets;
}

String _cell(Object? v, bool count) => switch (v) {
      null => '',
      num n when count => n.round().toString(),
      num n => n.toStringAsFixed(2),
      _ => '$v',
    };

List<String> _texts(ReportSheet s, List<Object?> r) => [for (var i = 0; i < r.length; i++) _cell(r[i], s.counts.contains(i))];

/// Tab-separated text, for pasting into Excel.
String reportTsv(ReportSheet s) => [
      s.headers.join('\t'),
      for (final r in s.rows) _texts(s, r).join('\t'),
    ].join('\n');

/// An .xlsx file: one right-to-left sheet per table.
Uint8List reportExcel(ReportDoc doc) {
  final book = xl.Excel.createExcel();
  final first = book.getDefaultSheet();
  final bold = xl.CellStyle(bold: true, backgroundColorHex: xl.ExcelColor.fromHexString('#FFE8D6'));
  final used = <String>{};
  for (final s in doc.sheets) {
    // Excel: at most 31 characters, unique, no []:*?/\
    var name = s.name.replaceAll(RegExp(r'[\[\]:*?/\\]'), ' ');
    if (name.length > 31) name = name.substring(0, 31);
    while (!used.add(name)) {
      name = '${name.length > 28 ? name.substring(0, 28) : name} ${used.length}';
    }
    final sh = book[name];
    sh.appendRow([xl.TextCellValue(doc.title)]);
    sh.cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0)).cellStyle = xl.CellStyle(bold: true, fontSize: 14);
    if (doc.subtitle != null) sh.appendRow([xl.TextCellValue(doc.subtitle!)]);
    for (final (k, v) in s.summary) {
      sh.appendRow([xl.TextCellValue(k), xl.TextCellValue(v)]);
    }
    sh.appendRow(const []);
    final headerRow = sh.maxRows;
    sh.appendRow([for (final h in s.headers) xl.TextCellValue(h)]);
    for (var c = 0; c < s.headers.length; c++) {
      sh.cell(xl.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: headerRow)).cellStyle = bold;
      sh.setColumnWidth(c, c == 0 ? 26 : 16);
    }
    for (final r in s.rows) {
      sh.appendRow([
        for (var i = 0; i < r.length; i++)
          switch (r[i]) {
            null => null,
            num n when s.counts.contains(i) => xl.IntCellValue(n.round()),
            num n => xl.DoubleCellValue(double.parse(n.toStringAsFixed(2))),
            final v => xl.TextCellValue('$v'),
          }
      ]);
    }
  }
  if (first != null && doc.sheets.isNotEmpty && !used.contains(first)) book.delete(first);
  // right to left only sticks on sheets that were saved once: save, reopen, flip, save
  final again = xl.Excel.decodeBytes(book.encode()!);
  for (final sh in again.tables.values) {
    sh.isRTL = true;
  }
  return Uint8List.fromList(again.encode()!);
}

/// A printable A4 PDF, right to left. [font] must have Arabic letters (Cairo); [fallback] adds Hebrew.
Future<Uint8List> reportPdf(ReportDoc doc, {required ByteData font, ByteData? fallback, DateTime? now}) async {
  final base = pw.Font.ttf(font);
  final theme = pw.ThemeData.withFont(base: base, bold: base, fontFallback: [if (fallback != null) pw.Font.ttf(fallback)]);
  const orange = PdfColor.fromInt(0xFFF26B1D);
  final at = now ?? DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  final stamp = '${two(at.day)}/${two(at.month)}/${at.year} ${two(at.hour)}:${two(at.minute)}';
  final pdf = pw.Document(title: doc.title, creator: 'وصّللي');
  final wide = doc.sheets.any((s) => s.headers.length > 6);
  pdf.addPage(pw.MultiPage(
    theme: theme,
    textDirection: pw.TextDirection.rtl,
    pageFormat: wide ? PdfPageFormat.a4.landscape : PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(28),
    header: (ctx) => pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 6),
      margin: const pw.EdgeInsets.only(bottom: 10),
      decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: orange, width: 2))),
      child: pw.Row(children: [
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(doc.title, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
            if (doc.subtitle != null) pw.Text(doc.subtitle!, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
          ]),
        ),
        pw.Text('وصّللي', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: orange)),
      ]),
    ),
    footer: (ctx) => pw.Row(children: [
      pw.Text('${ctx.pageNumber} / ${ctx.pagesCount}', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
      pw.Spacer(),
      pw.Text(stamp, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
    ]),
    build: (ctx) => [
      for (final s in doc.sheets) ...[
        if (doc.sheets.length > 1)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 8, bottom: 4),
            child: pw.Text(s.name, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
          ),
        for (final (k, v) in s.summary)
          pw.Row(children: [
            pw.SizedBox(width: 170, child: pw.Text(k, style: const pw.TextStyle(fontSize: 10.5))),
            pw.Text(v, style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold)),
          ]),
        if (s.summary.isNotEmpty) pw.SizedBox(height: 6),
        if (s.headers.isNotEmpty)
          s.rows.isEmpty
              ? pw.Text('لا يوجد بيانات', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600))
              // the table widget lays columns left to right: reverse them so the first is on the right
              : pw.TableHelper.fromTextArray(
                  headers: s.headers.reversed.toList(),
                  data: [for (final r in s.rows) _texts(s, r).reversed.toList()],
                  headerStyle: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                  headerDecoration: const pw.BoxDecoration(color: orange),
                  cellStyle: const pw.TextStyle(fontSize: 9),
                  cellAlignment: pw.Alignment.centerRight,
                  headerAlignment: pw.Alignment.centerRight,
                  oddRowDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFFAF5F0)),
                  border: const pw.TableBorder(
                      horizontalInside: pw.BorderSide(color: PdfColors.grey300, width: .5),
                      bottom: pw.BorderSide(color: PdfColors.grey400, width: .5)),
                  cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                ),
        pw.SizedBox(height: 12),
      ],
    ],
  ));
  return pdf.save();
}
