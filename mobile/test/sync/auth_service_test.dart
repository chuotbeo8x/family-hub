import 'package:family_hub/core/auth/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> expectFailure(Future<Object?> f, String msg) async {
  try {
    await f;
    fail('expected AuthFailure');
  } on AuthFailure catch (e) {
    expect(e.messageVi, msg);
  }
}

void main() {
  test('register then linkGoogle gives both providers', () async {
    final s = FakeAuthService();
    final u = await s.registerWithEmail('a@b.com', 'secret1', displayName: 'A');
    expect(u.providers, ['password']);
    final l = await s.linkGoogle();
    expect(l.providers, containsAll(['password', 'google.com']));
    expect(s.currentUser!.providers.length, 2);
  });

  test('wrong password', () async {
    final s = FakeAuthService();
    await s.registerWithEmail('a@b.com', 'secret1', displayName: 'A');
    await s.signOut();
    await expectFailure(
        s.signInWithEmail('a@b.com', 'nope123'), 'Mật khẩu chưa đúng.');
    expect((await s.signInWithEmail('a@b.com', 'secret1')).uid, isNotEmpty);
  });

  test('signOut clears user and emits null', () async {
    final s = FakeAuthService();
    final events = <AuthUser?>[];
    s.userChanges.listen(events.add);
    await s.registerWithEmail('a@b.com', 'secret1', displayName: 'A');
    await s.signOut();
    await Future<void>.delayed(Duration.zero);
    expect(s.currentUser, isNull);
    expect(events.length, 2);
    expect(events.last, isNull);
  });

  test('validation, duplicates, offline, cancel', () async {
    final s = FakeAuthService();
    await expectFailure(s.registerWithEmail('bad', 'secret1', displayName: 'A'),
        'Email chưa đúng.');
    await expectFailure(s.registerWithEmail('a@b.com', '123', displayName: 'A'),
        'Mật khẩu cần ít nhất 6 ký tự.');
    await s.registerWithEmail('a@b.com', 'secret1', displayName: 'A');
    await expectFailure(
        s.registerWithEmail('A@b.com', 'secret1', displayName: 'A'),
        'Email này đã có tài khoản. Hãy đăng nhập.');
    s.offline = true;
    await expectFailure(s.signInWithEmail('a@b.com', 'secret1'),
        'Chưa có mạng. Kết nối rồi thử lại.');
    s.offline = false;
    s.cancelNextGoogle = true;
    await expectLater(s.signInWithGoogle(), throwsA(isA<AuthCancelled>()));
    expect((await s.signInWithGoogle()).providers, ['google.com']);
  });

  test('linkGoogle when Google belongs to another account', () async {
    final s = FakeAuthService(fakeGoogleEmail: 'g@x.com');
    await s.signInWithGoogle();
    await s.signOut();
    await s.registerWithEmail('a@b.com', 'secret1', displayName: 'A');
    await expectFailure(
        s.linkGoogle(), 'Tài khoản Google này đã dùng cho người khác.');
  });

  test('mapFirebaseAuthCode', () {
    expect(mapFirebaseAuthCode('wrong-password'), 'Mật khẩu chưa đúng.');
    expect(mapFirebaseAuthCode('invalid-credential'), 'Mật khẩu chưa đúng.');
    expect(mapFirebaseAuthCode('email-already-in-use'),
        'Email này đã có tài khoản. Hãy đăng nhập.');
    expect(
        mapFirebaseAuthCode('weak-password'), 'Mật khẩu cần ít nhất 6 ký tự.');
    expect(mapFirebaseAuthCode('network-request-failed'),
        'Chưa có mạng. Kết nối rồi thử lại.');
    expect(mapFirebaseAuthCode('credential-already-in-use'),
        'Tài khoản Google này đã dùng cho người khác.');
    expect(mapFirebaseAuthCode('user-not-found'),
        'Chưa có tài khoản với email này.');
    expect(mapFirebaseAuthCode('xyz'), 'Có lỗi khi đăng nhập. Thử lại sau.');
  });

  test('verifySession checks currentUser, offline, and sessionExpired',
      () async {
    final s = FakeAuthService();
    final events = <AuthUser?>[];
    final sub = s.userChanges.listen(events.add);

    expect(await s.verifySession(), isFalse);

    await s.signInWithGoogle();
    expect(await s.verifySession(), isTrue);

    s.offline = true;
    s.sessionExpired = true;
    expect(await s.verifySession(), isTrue);
    expect(s.currentUser, isNotNull);

    s.offline = false;
    expect(await s.verifySession(), isFalse);
    await Future<void>.delayed(Duration.zero);
    expect(s.currentUser, isNull);
    expect(events.last, isNull);

    await s.signInWithGoogle();
    expect(await s.verifySession(), isTrue);
    await sub.cancel();
  });
}
