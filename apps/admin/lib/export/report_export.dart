import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'report_files.dart';
import 'save_file_io.dart' if (dart.library.js_interop) 'save_file_web.dart';

export 'report_files.dart';

/// «تصدير» menu: Excel file, PDF file, or copy for pasting.
/// [report] runs when picked, so it uses the numbers on screen at that moment.
class ExportMenu extends StatelessWidget {
  const ExportMenu({super.key, required this.report, this.label = 'تصدير'});
  final ReportDoc Function() report;
  final String label;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'تصدير التقرير',
      onSelected: (v) => exportReport(context, report(), v),
      itemBuilder: (_) => const [
        PopupMenuItem(value: 'xlsx', child: ListTile(leading: Icon(Icons.table_view_outlined), title: Text('ملف Excel'))),
        PopupMenuItem(value: 'pdf', child: ListTile(leading: Icon(Icons.picture_as_pdf_outlined), title: Text('ملف PDF للطباعة'))),
        PopupMenuItem(value: 'copy', child: ListTile(leading: Icon(Icons.copy_all_outlined), title: Text('نسخ للصق في Excel'))),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.download_outlined, color: Brand.orange, size: 20),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(color: Brand.orange, fontWeight: FontWeight.w700)),
        ]),
      ),
    );
  }
}

ByteData? _font, _hebrew;

Future<void> exportReport(BuildContext context, ReportDoc doc, String kind) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String t) => messenger.showSnackBar(SnackBar(content: Text(t)));
  try {
    if (kind == 'copy') {
      await Clipboard.setData(ClipboardData(text: doc.sheets.where((s) => s.headers.isNotEmpty).map(reportTsv).join('\n\n')));
      say('تم النسخ، الصقه في Excel');
      return;
    }
    final safe = doc.fileName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-');
    if (kind == 'xlsx') {
      await saveBytes('$safe.xlsx', reportExcel(doc), 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
    } else {
      _font ??= await rootBundle.load('packages/wassilni_core/assets/fonts/Cairo.ttf');
      _hebrew ??= await rootBundle.load('packages/wassilni_core/assets/fonts/NotoSansHebrew.ttf');
      final bytes = await reportPdf(doc, font: _font!, fallback: _hebrew);
      await saveBytes('$safe.pdf', bytes, 'application/pdf');
    }
    say('تم تنزيل الملف');
  } catch (e) {
    say('ما زبط التصدير: $e');
  }
}

/// «01-12-2026» for file names.
String fileDate(DateTime d) => '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';
