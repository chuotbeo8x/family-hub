import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/utils/money_format.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('dòng vay nợ giữ nguyên câu tiếng Việt', () {
    expect(vi.notebookLoanRemaining(formatVnd(1500000)), 'còn ${formatVnd(1500000)}');
    expect(vi.notebookLoanRepaidPct(40), 'trả được 40%');
    expect(vi.notebookLoanCollectedPct(40), 'thu được 40%');
    expect(vi.notebookLoanOwesMe('Lan'), 'Lan nợ mình');
    expect(vi.notebookLoanIOweName('Ngân hàng A'), 'Mình nợ Ngân hàng A');
    expect(vi.notebookLoanTrackingCount(3, 1), '3 khoản, đã xong 1');
    expect(vi.notebookLoanMonthlyLeft('2.000.000 đ', 12), '2.000.000 đ · còn khoảng 12 kỳ');
    expect(vi.notebookLoanInterestLine('8.5', '50.000 đ'),
        '8.5%/năm · tháng này khoảng 50.000 đ tiền lãi');
    expect(vi.financeBillDueDay(5), 'Ngày 5 hằng tháng');
  });

  test('dòng vay nợ có bản tiếng Anh, đúng số ít số nhiều', () {
    expect(en.notebookLoanMonthlyLeft('X', 1), 'X · about 1 payment left');
    expect(en.notebookLoanMonthlyLeft('X', 4), 'X · about 4 payments left');
    expect(en.notebookLoanOwesMe('Lan'), 'Lan owes me');
    expect(en.notebookLoanLend, 'Lent');
  });

  test('ghi chú Wi-Fi', () {
    expect(vi.notebookWifiShareText('Nha', '12345678'), 'Wi-Fi: Nha\nMật khẩu: 12345678');
    expect(vi.notebookWifiOpenNetwork('Nha'), 'Mạng Nha · không mật khẩu');
    expect(en.notebookWifiNetworkPassword('Home', 'abc'), 'Network Home · password abc');
  });

  test('lỗi mật khẩu Wi-Fi hiện theo ngôn ngữ', () {
    expect(wifiPasswordProblem('', 'nopass', en), isNull);
    expect(wifiPasswordProblem('', 'WPA', vi), 'Nhập mật khẩu Wi-Fi, hoặc chọn "Không mật khẩu".');
    expect(wifiPasswordProblem('abcdef', 'WEP', vi), 'Mật khẩu WEP có 5 hoặc 13 ký tự.');
    expect(wifiPasswordProblem('1234567', 'WPA', en), 'A WPA Wi-Fi password has 8 to 63 characters.');
    expect(wifiPasswordProblem('12345678', 'WPA', en), isNull);
  });
}
