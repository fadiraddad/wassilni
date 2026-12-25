import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wassilni_core/wassilni_core.dart';
import 'package:wassilni_customer/main.dart' as app;

/// Walks through the customer app in demo mode, from the first launch to a signed-in
/// checkout, and takes pictures. Run on a phone or simulator:
///   flutter drive --driver test_driver/integration_test.dart --target integration_test/app_test.dart
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final iPhone = defaultTargetPlatform == TargetPlatform.iOS;

  testWidgets('first launch to checkout', (tester) async {
    // Animations and demo timers never settle, so wait for the thing we need instead.
    Future<void> waitFor(Finder f) async {
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        if (f.evaluate().isNotEmpty) return;
      }
      fail('did not appear: $f');
    }

    Future<void> pause([int ms = 1500]) async {
      for (var i = 0; i < ms ~/ 100; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> shot(String name) async {
      await pause();
      await binding.takeScreenshot(name);
    }

    // like a fresh install on an Arabic phone
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setString('app_lang', 'ar');
    await app.main();
    await pause(3500); // opening animation

    // the location page: the system's question must follow it on an iPhone, so no «مش هلأ»
    await waitFor(find.text('خلّينا نعرف وين أنت'));
    expect(find.text('مش هلأ'), iPhone ? findsNothing : findsOneWidget);
    await shot('01-location');
    await tester.tap(find.text(iPhone ? 'متابعة' : 'اسمح بالوصول للموقع'));

    if (!iPhone) {
      await waitFor(find.text('فعّل الإشعارات'));
      await tester.tap(find.text('فعّل الإشعارات'));
    }

    await waitFor(find.text('لنبدأ'));
    await pause(500);
    await tester.tap(find.byType(Checkbox).last);
    await shot('02-terms');
    await tester.tap(find.text('لنبدأ'));

    await waitFor(find.text('شو رقم تلفونك؟'));
    await shot('03-phone');
    await tester.tap(find.text('أكمل لاحقًا'));

    await waitFor(find.byType(NavigationBar));
    await shot('04-home');

    await waitFor(find.text('مطعم البركة'));
    await tester.ensureVisible(find.text('مطعم البركة').first);
    await pause(500);
    await tester.tap(find.text('مطعم البركة').first);
    await waitFor(find.byIcon(Icons.add));
    await shot('05-store');
    await tester.tap(find.byIcon(Icons.add).first);
    await pause(1000);
    if (find.textContaining('أضف للسلة').evaluate().isNotEmpty) {
      await shot('06-sizes');
      await tester.tap(find.textContaining('أضف للسلة'));
    }

    // asking for the cart asks a guest to sign in
    await waitFor(find.text('عرض السلة'));
    await pause(1000);
    await tester.tap(find.text('عرض السلة'));
    await waitFor(find.text('شو رقم تلفونك؟'));
    await tester.enterText(find.byType(TextField).first, '0590000002');
    await pause(500);
    await tester.tap(find.text('أرسل الرمز'));
    await waitFor(find.text('اكتب رمز التحقق'));
    await shot('07-code');
    await tester.enterText(find.byType(TextField).first, DemoBackend.demoOtp);
    await waitFor(find.text('سلة مشترياتك'));
    await shot('08-checkout');
  });
}
