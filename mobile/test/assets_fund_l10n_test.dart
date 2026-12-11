import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('xe, khuyến học, quỹ giữ chữ cũ', () {
    expect(vi.vehicleOdoBelowLog('31.000', '3.100'),
        'Nhật ký đã có lần ghi ở 31.000 km, cao hơn 3.100 km.');
    expect(vi.scholarRoundClosed('2026-2027', '30/11/2026'),
        'Đợt 2026-2027 đã hết hạn nộp (30/11/2026).');
    expect(vi.scholarCeremonyInDays(2), 'Lễ trao khuyến học còn 2 ngày');
    expect(vi.fundRejectTitle('500.000đ'), 'Thủ quỹ chưa nhận được khoản 500.000đ');
    expect(vi.fundDueInDays(3, '20/12/2026'),
        'Còn 3 ngày tới hạn đóng góp (20/12/2026).');
  });

  test('bản tiếng Anh', () {
    expect(en.vehicleBatteryRentDue, 'Battery rent');
    expect(en.fundCarryInName('2025'), 'Balance from 2025');
  });
}
