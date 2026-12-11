import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('chữ khung app giữ nghĩa cũ', () {
    expect(vi.spaceSwitchTitle, 'Chuyển không gian');
    expect(vi.spacePersonalBookNamed('Lan'), 'Sổ Cá Nhân (Lan)');
    expect(vi.spaceSwitchedTo('Nhà Lan'), 'Đã chuyển sang "Nhà Lan".');
    expect(vi.spaceSwitchFailed('Kiểm tra mạng.'),
        'Chưa chuyển nhà được lúc này. Kiểm tra mạng.');
    expect(vi.spaceSettingsFor('Gia đình'), 'Cài đặt Gia đình');
    expect(vi.actingAs('Bà Nội'), 'Đang xem như Bà Nội');
    expect(vi.notifDefaultBody, 'Mở ứng dụng để xem chi tiết.');
    expect(vi.navCalendar, 'Lịch');
    expect(vi.navNotebook, 'Sổ tay');
  });

  test('chữ khung app có bản tiếng Anh', () {
    expect(en.spaceSettingsFor('Family'), 'Family settings');
    expect(en.actingAs('Grandma'), 'Viewing as Grandma');
    expect(en.sosHoldToCall, 'Hold to call SOS');
  });
}
