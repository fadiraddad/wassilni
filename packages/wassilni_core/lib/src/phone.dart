/// Turns what people type into an international number (E.164) for sign-in.
///
/// Bartaa has both Palestinian and Israeli mobile lines, and both start with 05
/// when dialled locally:
///   * 059x (Jawwal) and 056x (Ooredoo)          → +970
///   * 050, 052, 053, 054, 055, 058 (Israeli lines) → +972
/// Numbers typed with a country code (+970…, 00972…, 972…) are kept as they are.
String normalizePhone(String input) {
  var p = input.trim().replaceAll(RegExp(r'[^\d+]'), '');
  if (p.startsWith('00')) p = '+${p.substring(2)}';
  if (p.startsWith('+')) return p;
  if (p.startsWith('970') || p.startsWith('972')) return '+$p';
  if (p.startsWith('0')) p = p.substring(1);
  if (p.startsWith('59') || p.startsWith('56')) return '+970$p';
  if (p.startsWith('5')) return '+972$p';
  return '+$p';
}

/// True when [input] looks like a mobile number we can send a code to.
bool isValidMobile(String input) => RegExp(r'^\+97[02]5\d{8}$').hasMatch(normalizePhone(input));
