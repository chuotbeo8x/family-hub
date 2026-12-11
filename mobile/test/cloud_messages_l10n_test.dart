import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/usage_limits.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  test('câu lỗi đăng nhập giữ nghĩa cũ', () {
    expect(mapFirebaseAuthCode('wrong-password'), 'Mật khẩu chưa đúng.');
    expect(mapFirebaseAuthCode('network-request-failed'),
        'Chưa có mạng. Kết nối rồi thử lại.');
    expect(mapFirebaseAuthCode('weak-password'), 'Mật khẩu cần ít nhất 6 ký tự.');
    expect(mapFirebaseAuthCode('khac'), 'Có lỗi khi đăng nhập. Thử lại sau.');
    expect(authNetworkMessage, 'Chưa có mạng. Kết nối rồi thử lại.');
    expect(setPasswordAlreadyMessage, 'Tài khoản đã có mật khẩu rồi.');
  });

  test('câu giới hạn giữ nghĩa cũ và có bản tiếng Anh', () {
    expect(limitContactHint, 'Liên hệ người quản lý app để mở thêm.');
    expect(en.limitFamilyMembersTitle(10), 'The home has reached 10 people');
    expect(en.cloudErrTryLater,
        'Something went wrong. Please try again in a few minutes.');
  });
}
