/// Browsers can't open a raw connection to a printer.
Future<void> sendToNetworkPrinter(String host, int port, List<int> bytes) async =>
    throw UnsupportedError('الطباعة عبر الواي فاي بتشتغل من تطبيق المتجر على التلفون أو التابلت');
