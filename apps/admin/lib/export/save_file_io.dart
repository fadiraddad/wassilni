import 'dart:typed_data';

import 'package:file_saver/file_saver.dart';

/// Phones and desktop: the system's save / downloads.
Future<void> saveBytes(String name, Uint8List bytes, String mime) async {
  final dot = name.lastIndexOf('.');
  await FileSaver.instance.saveFile(
    name: name.substring(0, dot),
    bytes: bytes,
    fileExtension: name.substring(dot + 1),
    mimeType: MimeType.custom,
    customMimeType: mime,
  );
}
