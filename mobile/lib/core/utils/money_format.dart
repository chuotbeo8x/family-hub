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
  // 999.600 làm tròn thành 1.000 nghìn, nên hiện theo triệu ("1.0tr"), không "1000k".
  if (abs >= 1000000 || (abs / 1000).round() >= 1000) {
    return '$sign${t.commonMoneyMillions((abs / 1000000).toStringAsFixed(1))}';
  }
  if (abs >= 1000) return '$sign${t.commonMoneyThousands((abs / 1000).round())}';
  return '$sign$abs$vndSign';
}

/// Ô nhập số tiền, số km…: bỏ mọi ký tự không phải chữ số rồi đọc ra số
/// ("1.500.000 đ" → 1500000). Trống hoặc không có số thì 0.
int parseDigits(String s) =>
    int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

/// Ô nhập số tiền: một cách đọc chung cho mọi ô tiền trong app.
///
/// Hiểu các cách gõ quen thuộc:
/// - "250000", "250.000", "250,000", "250.000 đ" → 250000
/// - "250k", "250 nghìn" → 250000; "1.200k" → 1200000 (dấu chấm ngăn hàng nghìn)
/// - "1,5tr", "1.5tr", "1tr5", "2 triệu" → 1500000 / 1500000 / 1500000 / 2000000
///
/// Trước chữ k/tr, một dấu chấm hoặc phẩy theo sau bởi 1–2 chữ số là phần lẻ
/// ("1,5tr"); theo sau bởi đúng 3 chữ số là dấu ngăn hàng nghìn ("1.200k").
/// Không đọc được thì 0.
int parseMoney(String raw) {
  final t = raw.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '');
  if (t.isEmpty) return 0;
  final m = RegExp(
    r'^(\d+(?:[.,]\d+)*)(k|nghìn|nghin|ngàn|ngan|tr|triệu|trieu|củ|cu)?(\d{1,3})?(đ|d|vnd|vnđ)?$', // l10n-ignore: typed input
  ).firstMatch(t);
  if (m == null) return parseDigits(t);
  final number = m.group(1)!;
  final unit = m.group(2) ?? '';
  final tail = m.group(3);
  final multiplier = switch (unit) {
    '' => 1,
    'tr' || 'triệu' || 'trieu' || 'củ' || 'cu' => 1000000, // l10n-ignore: typed input
    _ => 1000,
  };
  if (multiplier == 1) {
    if (tail != null) return parseDigits(t);
    return int.tryParse(number.replaceAll(RegExp(r'[.,]'), '')) ?? 0;
  }
  var value = _readAmountWithUnit(number);
  if (value == null) return 0;
  // "1tr5" = 1,5 triệu; "2k5" = 2,5 nghìn.
  if (tail != null && !number.contains(RegExp(r'[.,]'))) {
    value += double.parse('0.$tail');
  }
  return (value * multiplier).round();
}

double? _readAmountWithUnit(String number) {
  final parts = number.split(RegExp(r'[.,]'));
  if (parts.length == 1) return double.tryParse(number);
  final groups = parts.skip(1);
  if (groups.every((g) => g.length == 3)) {
    return double.tryParse(parts.join());
  }
  if (parts.length == 2) return double.tryParse('${parts[0]}.${parts[1]}');
  return null;
}
