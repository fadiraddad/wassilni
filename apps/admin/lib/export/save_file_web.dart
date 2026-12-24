import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Browser download. The link is freed a minute later: freeing it right away
/// can make the browser lose the file name or the file.
Future<void> saveBytes(String name, Uint8List bytes, String mime) async {
  final url = web.URL.createObjectURL(web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime)));
  final a = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..download = name
    ..style.display = 'none';
  web.document.body!.append(a);
  a.click();
  a.remove();
  Future.delayed(const Duration(minutes: 1), () => web.URL.revokeObjectURL(url));
}
