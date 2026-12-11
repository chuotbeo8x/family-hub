/// One money format for the whole app: dots between thousands, as written in
/// Vietnamese ("21.030.000 đ"). Use these instead of per-screen helpers.
library;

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
