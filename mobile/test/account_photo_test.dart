// L-003: lần đầu đăng nhập Google mà chưa có ảnh thì lấy ảnh Google về, một
// lần; không bao giờ ghi đè ảnh người dùng tự đặt.
import 'dart:async';
import 'dart:typed_data';

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/media/remote_image_fetcher.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

Uint8List _png() =>
    Uint8List.fromList(img.encodePng(img.Image(width: 40, height: 40)));

const _google = AuthUser(
  uid: 'u1',
  email: 'a@example.com',
  displayName: 'Người Dùng',
  providers: ['google.com'],
  photoUrl: 'https://lh3.googleusercontent.com/a/abc=s96-c',
);

FamilyHubState _newState() {
  final s = FamilyHubState(
      storage: MemoryKeyValueStore(), alarmService: MockLocalAlarmService());
  s.completeOnboardingCreateNew(
      fullName: 'Người Dùng', familyName: 'Nhà Riêng');
  return s;
}

void main() {
  var fetches = 0;
  setUp(() {
    fetches = 0;
    RemoteImageFetcher.testOverride = (url) async {
      fetches++;
      return _png();
    };
  });
  tearDown(() => RemoteImageFetcher.testOverride = null);

  test('xin ảnh Google bản 512px', () {
    expect(RemoteImageFetcher.largerGooglePhoto(_google.photoUrl!),
        'https://lh3.googleusercontent.com/a/abc=s512-c');
  });

  test('chưa có ảnh: lấy ảnh Google một lần', () async {
    final s = _newState();
    s.syncFromFirebaseUser(_google);
    await s.waitAccountPhotoImport();
    expect(s.userProfile.avatarPath, isNotNull);
    expect(s.authAccount.googlePhotoImported, isTrue);
    expect(fetches, 1);

    // Xoá ảnh rồi đăng nhập lại: không tự lấy lại nữa.
    s.clearMyAvatar();
    s.syncFromFirebaseUser(_google);
    await s.waitAccountPhotoImport();
    expect(s.userProfile.avatarPath, isNull);
    expect(fetches, 1);
    s.dispose();
  });

  test('đã có ảnh tự đặt: không ghi đè', () async {
    final s = _newState();
    s.updateUserProfile(s.userProfile.copyWith(avatarPath: 'local://mine'));
    s.syncFromFirebaseUser(_google);
    await s.waitAccountPhotoImport();
    expect(s.userProfile.avatarPath, 'local://mine');
    expect(fetches, 0);
    s.dispose();
  });

  test('đăng nhập email: không có ảnh Google để dùng', () async {
    final s = _newState();
    s.syncFromFirebaseUser(const AuthUser(
        uid: 'u2', email: 'b@example.com', providers: ['password']));
    await s.waitAccountPhotoImport();
    expect(s.canUseAccountPhoto, isFalse);
    expect(s.userProfile.avatarPath, isNull);
    s.dispose();
  });

  test('mạng lỗi: không đặt gì, lần sau thử lại', () async {
    RemoteImageFetcher.testOverride = (_) async => null;
    final s = _newState();
    s.syncFromFirebaseUser(_google);
    await s.waitAccountPhotoImport();
    expect(s.userProfile.avatarPath, isNull);
    expect(s.authAccount.googlePhotoImported, isFalse);
    s.dispose();
  });
  test('đăng xuất lúc ảnh đang tải: tài khoản sau không nhận ảnh cũ',
      () async {
    final gate = Completer<Uint8List?>();
    RemoteImageFetcher.testOverride = (_) => gate.future;
    final s = _newState();
    s.syncFromFirebaseUser(_google);
    await s.clearAllAccountData();
    gate.complete(_png());
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(s.userProfile.avatarPath, isNull);
    expect(s.authAccount.googlePhotoImported, isFalse);
    s.dispose();
  });

  test('người dùng tự chọn ảnh lúc ảnh Google đang tải: giữ ảnh tự chọn',
      () async {
    final gate = Completer<Uint8List?>();
    RemoteImageFetcher.testOverride = (_) => gate.future;
    final s = _newState();
    s.syncFromFirebaseUser(_google);
    s.updateUserProfile(s.userProfile.copyWith(avatarPath: 'local://mine'));
    gate.complete(_png());
    await s.waitAccountPhotoImport();
    expect(s.userProfile.avatarPath, 'local://mine');
    s.dispose();
  });

  test('có ảnh tự đặt rồi xoá: mở lại app không tự lấy ảnh Google', () async {
    final s = _newState();
    s.updateUserProfile(s.userProfile.copyWith(avatarPath: 'local://mine'));
    s.syncFromFirebaseUser(_google);
    await s.waitAccountPhotoImport();
    s.clearMyAvatar();
    s.syncFromFirebaseUser(_google); // lần mở app sau
    await s.waitAccountPhotoImport();
    expect(s.userProfile.avatarPath, isNull);
    expect(fetches, 0);
    s.dispose();
  });
}
