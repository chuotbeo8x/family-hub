import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('câu thông báo giữ chữ cũ', () {
    expect(vi.notifMedMissed('Bà', 'Huyết áp', '08:00'),
        'Bà chưa uống Huyết áp (08:00)');
    expect(vi.notifAnnivInDays(3, 'Ông nội', 'Nguyễn Văn A'),
        'Còn 3 ngày tới giỗ Ông nội (Nguyễn Văn A)');
    expect(vi.notifBillBody('120.000 đ', 5),
        'Khoảng 120.000 đ · ngày 5 hằng tháng');
    expect(vi.notifOverdueItem('10/12/2026', 'Đóng học'),
        'Quá hạn 10/12/2026: Đóng học');
    expect(vi.notifTestBody('07:30', vi.notifDigestOff),
        'Kênh thông báo đang hoạt động tốt lúc 07:30! Bản tin sáng: Đang tắt.');
    expect(vi.notifMuteAnniversary, 'Tắt nhắc ngày giỗ');
  });

  test('câu thông báo có bản tiếng Anh', () {
    expect(en.notifOverdueDays(2), '2 days overdue');
    expect(en.notifDocExpiresIn('Passport', 30), 'Passport expires in 30 days');
    expect(en.notifUpcoming('Wedding'), 'Coming up: Wedding');
  });
}
