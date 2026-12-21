import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'i18n_strings.dart';

/// The app's language: ar (default), he or en.
///
/// Texts are written in Arabic in the code and wrapped in [tr]; the Arabic
/// text itself is the key into [translations]. Apps that never call
/// [AppLang.set] stay Arabic, so the shared widgets need no other change.
class AppLang {
  static const supported = ['ar', 'he', 'en'];
  static const names = {'ar': 'العربية', 'he': 'עברית', 'en': 'English'};
  static final current = ValueNotifier<String>('ar');
  static const _key = 'app_lang';

  /// Saved choice, else the phone's language when it is Hebrew or English.
  static Future<void> load() async {
    String? saved;
    try {
      saved = (await SharedPreferences.getInstance()).getString(_key);
    } catch (_) {}
    final phone = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
    // a web link can pick the language: …/customer/?lang=he
    final fromLink = Uri.base.queryParameters['lang'];
    final code = fromLink ?? saved ?? (phone == 'iw' ? 'he' : phone);
    current.value = supported.contains(code) ? code : 'ar';
  }

  static Future<void> set(String code) async {
    if (!supported.contains(code)) return;
    current.value = code;
    try {
      await (await SharedPreferences.getInstance()).setString(_key, code);
    } catch (_) {}
  }

  static bool get isArabic => current.value == 'ar';
  static Locale get locale => Locale(current.value);
}

/// Translate an Arabic text. `{0}`, `{1}`… in the text are filled from [args].
String tr(String ar, [List<Object?> args = const []]) {
  final lang = AppLang.current.value;
  var s = ar;
  if (lang != 'ar') {
    final t = translations[ar];
    if (t != null) s = lang == 'he' ? t.$1 : t.$2;
  }
  for (var i = 0; i < args.length; i++) {
    s = s.replaceAll('{$i}', '${args[i]}');
  }
  return s;
}
