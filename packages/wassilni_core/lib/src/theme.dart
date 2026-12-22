import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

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

/// Arabic, right-to-left, everywhere.
const wassilniLocale = Locale('ar');
const wassilniLocalizations = [
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
];
