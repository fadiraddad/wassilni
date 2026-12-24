import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Brand identity of وصّللي: orange #FF7900, black #171717, white.
class Brand {
  static const orange = Color(0xFFFF7900);
  static const orangeSoft = Color(0xFFFFF1E5);
  static const black = Color(0xFF171717);
  static const white = Colors.white;
  static const grey = Color(0xFF8A8A8A);
  static const surface = Color(0xFFF7F7F7);
  static const success = Color(0xFF1E9E5A);
  static const danger = Color(0xFFD93025);
  static const info = Color(0xFF1A73E8);
  static const font = 'packages/wassilni_core/Cairo';
  static const fontFallback = ['packages/wassilni_core/NotoSansHebrew'];
  /// The app name lives HERE only (plus platform_name in the admin settings).
  /// Change it in one place when the final name is chosen.
  static const name = 'وصّللي';
  static const slogan = 'اطلبها... وبتوصلك لعندك!';
}

ThemeData wassilniTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: Brand.orange,
    primary: Brand.orange,
    onPrimary: Colors.white,
    secondary: Brand.black,
    onSecondary: Colors.white,
    surface: Colors.white,
    error: Brand.danger,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: Brand.font, fontFamilyFallback: Brand.fontFallback);
  return base.copyWith(
    scaffoldBackgroundColor: Brand.surface,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: Brand.black,
      elevation: 0,
      scrolledUnderElevation: 1,
      centerTitle: false,
      titleTextStyle: TextStyle(fontFamily: Brand.font, fontFamilyFallback: Brand.fontFallback, fontSize: 18, fontWeight: FontWeight.w700, color: Brand.black),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFEDEDED))),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Brand.orange,
        foregroundColor: Colors.white,
        minimumSize: const Size(48, 48),
        textStyle: const TextStyle(fontFamily: Brand.font, fontFamilyFallback: Brand.fontFallback, fontWeight: FontWeight.w700, fontSize: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Brand.black,
        minimumSize: const Size(48, 44),
        side: const BorderSide(color: Color(0xFFDDDDDD)),
        textStyle: const TextStyle(fontFamily: Brand.font, fontFamilyFallback: Brand.fontFallback, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFDDDDDD))),
      enabledBorder:
          OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFDDDDDD))),
      focusedBorder:
          OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Brand.orange, width: 1.6)),
    ),
    chipTheme: base.chipTheme.copyWith(
      // the colour must be set: a style without one made chip labels invisible on Android
      labelStyle: const TextStyle(fontFamily: Brand.font, fontFamilyFallback: Brand.fontFallback, color: Brand.black, fontWeight: FontWeight.w600),
      backgroundColor: Colors.white,
      side: const BorderSide(color: Color(0xFFE5E5E5)),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    dividerTheme: const DividerThemeData(color: Color(0xFFEDEDED), space: 1),
  );
}

/// Night colours: the same orange on near-black surfaces.
class BrandDark {
  static const page = Color(0xFF121212);
  static const card = Color(0xFF1E1E1E);
  static const line = Color(0xFF2E2E2E);
  static const ink = Color(0xFFEDEDED);
  static const soft = Color(0xFF3A2614); // orange tint on dark
}

ThemeData wassilniDarkTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: Brand.orange,
    brightness: Brightness.dark,
    primary: Brand.orange,
    onPrimary: Colors.white,
    secondary: Brand.orange,
    onSecondary: Colors.white,
    surface: BrandDark.card,
    onSurface: BrandDark.ink,
    error: const Color(0xFFFF6B5E),
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: Brand.font, fontFamilyFallback: Brand.fontFallback);
  return base.copyWith(
    scaffoldBackgroundColor: BrandDark.page,
    appBarTheme: const AppBarTheme(
      backgroundColor: BrandDark.card,
      foregroundColor: BrandDark.ink,
      elevation: 0,
      scrolledUnderElevation: 1,
      centerTitle: false,
      titleTextStyle: TextStyle(fontFamily: Brand.font, fontFamilyFallback: Brand.fontFallback, fontSize: 18, fontWeight: FontWeight.w700, color: BrandDark.ink),
    ),
    cardTheme: CardThemeData(
      color: BrandDark.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: BrandDark.line)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Brand.orange,
        foregroundColor: Colors.white,
        minimumSize: const Size(48, 48),
        textStyle: const TextStyle(fontFamily: Brand.font, fontFamilyFallback: Brand.fontFallback, fontWeight: FontWeight.w700, fontSize: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: BrandDark.ink,
        minimumSize: const Size(48, 44),
        side: const BorderSide(color: Color(0xFF444444)),
        textStyle: const TextStyle(fontFamily: Brand.font, fontFamilyFallback: Brand.fontFallback, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: BrandDark.card,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF444444))),
      enabledBorder:
          OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF444444))),
      focusedBorder:
          OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Brand.orange, width: 1.6)),
    ),
    chipTheme: base.chipTheme.copyWith(
      labelStyle: const TextStyle(fontFamily: Brand.font, fontFamilyFallback: Brand.fontFallback, color: BrandDark.ink, fontWeight: FontWeight.w600),
      backgroundColor: BrandDark.card,
      side: const BorderSide(color: Color(0xFF3A3A3A)),
    ),
    navigationBarTheme: const NavigationBarThemeData(backgroundColor: BrandDark.card, indicatorColor: BrandDark.soft),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    dividerTheme: const DividerThemeData(color: BrandDark.line, space: 1),
  );
}

/// The app's look: follows the phone, or always light, or always dark («المظهر»).
class AppTheme {
  static final mode = ValueNotifier<ThemeMode>(ThemeMode.system);
  static const _key = 'theme_mode';

  static Future<void> load() async {
    try {
      // a web link can pick it too: …/?theme=dark
      final v = Uri.base.queryParameters['theme'] ?? (await SharedPreferences.getInstance()).getString(_key);
      mode.value = ThemeMode.values.firstWhere((m) => m.name == v, orElse: () => ThemeMode.system);
    } catch (_) {}
  }

  static Future<void> set(ThemeMode m) async {
    mode.value = m;
    try {
      await (await SharedPreferences.getInstance()).setString(_key, m.name);
    } catch (_) {}
  }
}

/// Colours that change at night. Use these instead of white / black / light tints
/// for backgrounds and text.
extension BrandColors on BuildContext {
  bool get isDark => Theme.of(this).brightness == Brightness.dark;

  /// Main text colour (black by day).
  Color get ink => isDark ? BrandDark.ink : Brand.black;

  /// Cards, sheets, inputs (white by day).
  Color get card => isDark ? BrandDark.card : Colors.white;

  /// Page background (light grey by day).
  Color get page => isDark ? BrandDark.page : Brand.surface;

  /// Soft orange highlight (light orange by day).
  Color get soft => isDark ? BrandDark.soft : Brand.orangeSoft;

  /// Thin borders and lines.
  Color get line => isDark ? BrandDark.line : const Color(0xFFEDEDED);

  /// A light tinted background (pale green, pale red…) or its night version with the same hue.
  Color tint(Color light) {
    if (!isDark) return light;
    final h = HSLColor.fromColor(light);
    return h.withSaturation((h.saturation * .45).clamp(0, 1)).withLightness(.17).toColor();
  }
}

/// Arabic, right-to-left, everywhere.
const wassilniLocale = Locale('ar');
const wassilniLocalizations = [
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
];
