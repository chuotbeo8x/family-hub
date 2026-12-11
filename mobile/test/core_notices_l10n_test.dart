import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/platform/platform_capabilities.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('câu báo theo máy giữ nghĩa cũ', () {
    expect(PlatformCapabilities.vaultWebOnlyMessage,
        'Két giấy tờ chỉ mở trên điện thoại để bảo vệ an toàn');
    expect(PlatformCapabilities.sosWebCallPrompt,
        'Gọi 115 hoặc số người thân trực tiếp bằng điện thoại.');
    expect(PlatformCapabilities.directCallPhoneNotice('', '0901'),
        'Số điện thoại: 0901. Gọi trực tiếp bằng điện thoại.');
    expect(PlatformCapabilities.directCallPhoneNotice('Bà', '0901'),
        'Số điện thoại Bà: 0901. Gọi trực tiếp bằng điện thoại.');
  });

  test('chữ thời tiết, kênh thông báo và chia sẻ giữ nghĩa cũ', () {
    expect(vi.weatherSevereCold(8), 'rét đậm 8°C');
    expect(vi.notifChannelReminders, 'Nhắc thuốc, giỗ, hoá đơn');
    expect(vi.shareGenealogyBookSubject('Nguyễn', '2026'),
        'Sách Gia Phả Nguyễn (2026)');
    expect(vi.shareAnniversarySubject('Nguyễn', '2026'),
        'Lịch Giỗ Chạp Nguyễn năm 2026');
    expect(en.weatherStorm, 'thunderstorms');
  });
}
