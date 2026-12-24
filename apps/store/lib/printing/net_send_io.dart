import 'dart:io';

/// Sends raw bytes to a Wi-Fi / network receipt printer (port 9100).
Future<void> sendToNetworkPrinter(String host, int port, List<int> bytes) async {
  final s = await Socket.connect(host, port, timeout: const Duration(seconds: 5));
  try {
    s.add(bytes);
    await s.flush();
  } finally {
    await s.close();
  }
}
