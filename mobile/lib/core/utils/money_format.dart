/// One money format for the whole app: dots between thousands, as written in
/// Vietnamese ("21.030.000 đ"). Use these instead of per-screen helpers.
library;

import '../l10n/app_locale.dart';

/// Digits only with dot separators: 21030000 → "21.030.000", -500 → "-500".
/// Decimals are rounded to the nearest đồng.
String formatVndDigits(num amount) {
  final rounded = amount.round();
  final digits = rounded.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    final remaining = digits.length - i;
    if (i > 0 && remaining % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  return rounded < 0 ? '-$buffer' : buffer.toString();
}

/// The đồng sign, for input suffixes and anything else that shows it alone.
/// It is a currency sign, not a word, so it stays the same in every language.
const vndSign = 'đ'; // l10n-ignore

/// Full amount with the currency sign: 21030000 → "21.030.000 đ".
String formatVnd(num amount) => '${formatVndDigits(amount)} $vndSign';

/// Short amount for tight spots such as cards: 1500000 becomes 1.5tr,
/// 25000 becomes 25k, 500 becomes 500đ. The units come from the language file.
String formatVndShort(num amount, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  final rounded = amount.round();
  final abs = rounded.abs();
  final sign = rounded < 0 ? '-' : '';
  if (abs >= 1000000) {
    return '$sign${t.commonMoneyMillions((abs / 1000000).toStringAsFixed(1))}';
  }
  if (abs >= 1000) return '$sign${t.commonMoneyThousands((abs / 1000).round())}';
  return '$sign$abs$vndSign';
}

/// Ô nhập số tiền, số km…: bỏ mọi ký tự không phải chữ số rồi đọc ra số
/// ("1.500.000 đ" → 1500000). Trống hoặc không có số thì 0.
int parseDigits(String s) =>
    int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
