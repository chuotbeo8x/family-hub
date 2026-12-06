import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/auth/firebase_auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

class _FakeGoogleSignInPlatform extends GoogleSignInPlatform {
  final List<InitParameters> initCalls = [];
  int signOutCalls = 0;
  bool throwOnSignOut = false;

  @override
  Future<void> init(InitParameters params) async {
    initCalls.add(params);
  }

  @override
  Future<void> signOut(SignOutParams params) async {
    signOutCalls++;
    if (throwOnSignOut) {
      throw const GoogleSignInException(
        code: GoogleSignInExceptionCode.unknownError,
        description: 'test sign out error',
      );
    }
  }

  @override
  Future<AuthenticationResults?> attemptLightweightAuthentication(
    AttemptLightweightAuthenticationParameters params,
  ) =>
      throw UnimplementedError();

  @override
  bool supportsAuthenticate() => false;

  @override
  Future<AuthenticationResults> authenticate(AuthenticateParameters params) =>
      throw UnimplementedError();

  @override
  bool authorizationRequiresUserInteraction() => false;

  @override
  Future<ClientAuthorizationTokenData?> clientAuthorizationTokensForScopes(
    ClientAuthorizationTokensForScopesParameters params,
  ) =>
      throw UnimplementedError();

  @override
  Future<ServerAuthorizationTokenData?> serverAuthorizationTokensForScopes(
    ServerAuthorizationTokensForScopesParameters params,
  ) =>
      throw UnimplementedError();

  @override
  Future<void> disconnect(DisconnectParams params) => throw UnimplementedError();
}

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
    expect(mapFirebaseAuthCode('invalid-custom-token'),
        'Mã ghép máy không hợp lệ hoặc đã hết hạn.');
    expect(mapFirebaseAuthCode('custom-token-mismatch'),
        'Mã ghép máy không hợp lệ hoặc đã hết hạn.');
    expect(mapFirebaseAuthCode('xyz'), 'Có lỗi khi đăng nhập. Thử lại sau.');
  });

  test('signInWithCustomToken signs in passwordless senior user and rejects empty or offline',
      () async {
    final s = FakeAuthService();
    await expectFailure(
      s.signInWithCustomToken('   '),
      'Mã ghép máy không hợp lệ hoặc đã hết hạn.',
    );

    s.offline = true;
    await expectFailure(
      s.signInWithCustomToken('mem_senior_token_senior_F1_p_ong'),
      'Chưa có mạng. Kết nối rồi thử lại.',
    );
    s.offline = false;

    final u1 = await s.signInWithCustomToken('mem_senior_token_senior_F1_p_ong');
    expect(u1.uid, 'senior_F1_p_ong');
    expect(u1.email, isNull);
    expect(u1.providers, isEmpty);
    expect(s.currentUser?.uid, 'senior_F1_p_ong');
    expect(await s.verifySession(), isTrue);

    await s.signOut();
    expect(s.currentUser, isNull);

    final u2 = await s.signInWithCustomToken('mem_senior_token_senior_F1_p_ong');
    expect(u2.uid, 'senior_F1_p_ong');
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

  group('FirebaseAuthService.signOut luôn thoát Google', () {
    test(
        'mô phỏng cold restart (chưa signInWithGoogle trong phiên): luôn khởi tạo GoogleSignIn và gọi signOut trước khi thoát Firebase',
        () async {
      final prevPlatform = GoogleSignInPlatform.instance;
      final fakeGoogle = _FakeGoogleSignInPlatform();
      GoogleSignInPlatform.instance = fakeGoogle;
      addTearDown(() => GoogleSignInPlatform.instance = prevPlatform);

      var firebaseSignOutCalls = 0;
      final service = FirebaseAuthService(
        signOutFirebase: () async {
          firebaseSignOutCalls++;
        },
      );

      await service.signOut();

      expect(fakeGoogle.initCalls.length, 1);
      expect(fakeGoogle.initCalls.single.serverClientId, kGoogleServerClientId);
      expect(fakeGoogle.signOutCalls, 1);
      expect(firebaseSignOutCalls, 1);

      // Lần 2 không gọi initialize lại, nhưng vẫn gọi Google signOut.
      await service.signOut();
      expect(fakeGoogle.initCalls.length, 1);
      expect(fakeGoogle.signOutCalls, 2);
      expect(firebaseSignOutCalls, 2);
    });

    test(
        'GoogleSignIn.signOut lỗi vẫn nuốt lỗi và tiếp tục đăng xuất Firebase',
        () async {
      final prevPlatform = GoogleSignInPlatform.instance;
      final fakeGoogle = _FakeGoogleSignInPlatform()..throwOnSignOut = true;
      GoogleSignInPlatform.instance = fakeGoogle;
      addTearDown(() => GoogleSignInPlatform.instance = prevPlatform);

      var firebaseSignOutCalls = 0;
      final service = FirebaseAuthService(
        signOutFirebase: () async {
          firebaseSignOutCalls++;
        },
      );

      await service.signOut();

      expect(fakeGoogle.initCalls.length, 1);
      expect(fakeGoogle.signOutCalls, 1);
      expect(firebaseSignOutCalls, 1);
    });

    test(
        'constructor signOutGoogle tuỳ chọn luôn được gọi kể cả khi chưa signInWithGoogle và lỗi vẫn thoát Firebase',
        () async {
      var googleSignOutCalls = 0;
      var firebaseSignOutCalls = 0;
      final service = FirebaseAuthService(
        signOutGoogle: () async {
          googleSignOutCalls++;
          throw StateError('google fail');
        },
        signOutFirebase: () async {
          firebaseSignOutCalls++;
        },
      );

      await service.signOut();

      expect(googleSignOutCalls, 1);
      expect(firebaseSignOutCalls, 1);
    });
  });
}
