import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('nhật ký Két và tin SOS giữ chữ cũ', () {
    expect(vi.vaultAuditBreakGlassOn('Mai', 24),
        'Bật uỷ quyền khẩn cấp cho Mai (24h)');
    expect(vi.sosSmsHeader('BÀ HOA', '08:05'), 'BÀ HOA CẦN GIÚP NGAY (08:05).');
    expect(vi.sosSmsAccuracy(18), '(sai số ~18m)');
    expect(vi.sosPhoneTooShort('0988 22'), 'Số "0988 22" chưa đủ số, kiểm tra lại.');
  });

  test('bản tiếng Anh', () {
    expect(en.sosSmsHeader('GRANDMA', '08:05'), 'GRANDMA NEEDS HELP NOW (08:05).');
    expect(en.vaultAuditOpen('Passport'), 'Opened Passport');
  });
}
