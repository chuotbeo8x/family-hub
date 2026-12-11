import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/utils/money_format.dart';
import 'package:family_hub/l10n/app_localizations.dart';

// Một cách đọc tiền chung cho mọi ô nhập tiền.
void main() {
  test('plain numbers and thousand separators', () {
    expect(parseMoney('250000'), 250000);
    expect(parseMoney('250.000'), 250000);
    expect(parseMoney('250,000'), 250000);
    expect(parseMoney('21.030.000 đ'), 21030000);
    expect(parseMoney(''), 0);
    expect(parseMoney('abc'), 0);
  });

  test('k and tr shorthand', () {
    expect(parseMoney('250k'), 250000);
    expect(parseMoney('250 K'), 250000);
    expect(parseMoney('250 nghìn'), 250000);
    expect(parseMoney('1.200k'), 1200000);
    expect(parseMoney('25,5k'), 25500);
    expect(parseMoney('1,5tr'), 1500000);
    expect(parseMoney('1.5tr'), 1500000);
    expect(parseMoney('1tr5'), 1500000);
    expect(parseMoney('2 triệu'), 2000000);
    expect(parseMoney('1,25tr'), 1250000);
  });

  test('short amounts never show 1000k', () {
    final vi = lookupAppLocalizations(const Locale('vi'));
    expect(formatVndShort(999600, vi), '1.0tr');
    expect(formatVndShort(999400, vi), '999k');
  });
}
