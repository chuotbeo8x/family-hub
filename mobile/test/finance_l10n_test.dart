import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/utils/money_format.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  test('chữ Thu chi đếm số đúng ở cả hai ngôn ngữ', () {
    final vi = lookupAppLocalizations(const Locale('vi'));
    final en = lookupAppLocalizations(const Locale('en'));

    expect(vi.financeWaitingConfirm(2), '2 khoản chờ xác nhận');
    expect(en.financeWaitingConfirm(1), '1 entry waiting for confirmation');
    expect(en.financeWaitingConfirm(3), '3 entries waiting for confirmation');

    expect(
      vi.financeBillOverdueLine(4, 10, formatVnd(350000)),
      'Quá hạn 4 ngày (ngày 10) · khoảng 350.000 đ',
    );
    expect(
      en.financeBillOverdueLine(1, 10, formatVnd(350000)),
      '1 day overdue (day 10) · about 350.000 đ',
    );
  });

  test('số tiền luôn viết một kiểu, có dấu đ ở cuối', () {
    expect(formatVnd(21030000), '21.030.000 $vndSign');
    expect(formatVnd(-500), '-500 đ');
  });
}
