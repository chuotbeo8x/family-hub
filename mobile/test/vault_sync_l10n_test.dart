import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/security/vault_crypto_v2.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('câu về mật khẩu Két ở cả hai ngôn ngữ', () {
    expect(vi.vaultSyncPassTooShort(8), 'Mật khẩu Két cần tối thiểu 8 ký tự.');
    expect(en.vaultSyncNewPassTooShort(8),
        'The new safe password needs at least 8 characters.');
    expect(vi.vaultSyncUpdatedAt('08:05'),
        'Đã cập nhật lúc 08:05 · Chỉ tài khoản của bạn đọc được.');
    expect(vi.vaultErrDocDecrypt('v_1'),
        'Không thể giải mã thông tin giấy tờ "v_1".');
    expect(en.vaultErrInvalidData('tagBase64'),
        'The encrypted data is invalid (tagBase64).');
  });

  test('lỗi mã hoá vẫn báo bằng chữ trong tệp ngôn ngữ', () {
    expect(
      () => VaultEncryptedBytes.fromWireBytes(Uint8List(3)),
      throwsA(isA<VaultCryptoException>().having(
        (e) => e.message,
        'message',
        vi.vaultErrFileTooShort,
      )),
    );
  });
}
