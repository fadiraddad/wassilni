import 'dart:typed_data';

import 'receipt_image.dart';

/// ESC/POS bytes for a receipt picture: the language almost every receipt
/// printer speaks (Bluetooth, Wi-Fi and the ones built into POS machines).
Uint8List escPosForImage(ReceiptImage img, {int copies = 1, bool cut = true}) {
  final out = BytesBuilder();
  final bytesPerRow = (img.width + 7) ~/ 8;
  for (var copy = 0; copy < copies; copy++) {
    out.add(const [0x1B, 0x40]); // ESC @ reset
    // send the picture in bands so small printers don't run out of memory
    const band = 128;
    for (var top = 0; top < img.height; top += band) {
      final rows = (img.height - top) < band ? img.height - top : band;
      // GS v 0: raster bit image
      out.add([0x1D, 0x76, 0x30, 0x00, bytesPerRow & 0xFF, bytesPerRow >> 8, rows & 0xFF, rows >> 8]);
      final data = Uint8List(bytesPerRow * rows);
      for (var y = 0; y < rows; y++) {
        for (var x = 0; x < img.width; x++) {
          final i = ((top + y) * img.width + x) * 4;
          final lum = (img.rgba[i] * 299 + img.rgba[i + 1] * 587 + img.rgba[i + 2] * 114) ~/ 1000;
          if (lum < 150) data[y * bytesPerRow + (x >> 3)] |= 0x80 >> (x & 7);
        }
      }
      out.add(data);
    }
    out.add(const [0x1B, 0x64, 0x04]); // feed 4 lines
    if (cut) out.add(const [0x1D, 0x56, 0x42, 0x00]); // partial cut (ignored by printers without a cutter)
  }
  return out.toBytes();
}
