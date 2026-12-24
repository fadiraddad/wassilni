import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

/// Saves the pictures taken during the test in build/screenshots.
Future<void> main() => integrationDriver(
      onScreenshot: (name, bytes, [args]) async {
        final f = File('build/screenshots/$name.png')..createSync(recursive: true);
        f.writeAsBytesSync(bytes);
        return true;
      },
    );
