import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/foundation.dart'
    show debugPrint, kIsWeb, visibleForTesting;
import 'package:flutter/services.dart' show PlatformException;
import 'package:google_sign_in/google_sign_in.dart';

import '../cloud/firebase_bootstrap.dart';
import '../platform/platform_capabilities.dart';
import 'auth_service.dart';

/// Web OAuth client id of the Firebase project (client_type 3 in
/// google-services.json). google_sign_in needs it to return an idToken.
const String kGoogleServerClientId =
    '1008634321046-oercg75tlj7cb3sn6fjdfspdbtmk6dd8.apps.googleusercontent.com';

typedef GoogleSignOutRunner = Future<void> Function();

/// Real [AuthService]. Touches Firebase only when called and only if
/// [FirebaseBootstrap.isReady].
class FirebaseAuthService implements AuthService {
  FirebaseAuthService({
    GoogleSignOutRunner? signOutGoogle,
    Future<void> Function()? signOutFirebase,
    @visibleForTesting fb.FirebaseAuth? firebaseAuth,
    @visibleForTesting bool? isWebOverride,
  })  : _signOutGoogle = signOutGoogle,
        _signOutFirebase = signOutFirebase,
        _firebaseAuthOverride = firebaseAuth,
        _isWebOverride = isWebOverride;

  final GoogleSignOutRunner? _signOutGoogle;
  final Future<void> Function()? _signOutFirebase;
  final fb.FirebaseAuth? _firebaseAuthOverride;
  final bool? _isWebOverride;
  bool _googleInitialized = false;
  Future<void>? _googleInitFuture;

  bool get _isWeb => _isWebOverride ?? (kIsWeb || PlatformCapabilities.isWeb);

  bool get _isAuthReady =>
      _firebaseAuthOverride != null || FirebaseBootstrap.isReady;

  fb.FirebaseAuth get _auth {
    if (_firebaseAuthOverride != null) return _firebaseAuthOverride;
    if (!FirebaseBootstrap.isReady) {
      throw AuthFailure(authNotReadyMessage);
    }
    return fb.FirebaseAuth.instance;
  }

  static AuthUser? _map(fb.User? u) {
    if (u == null) return null;
    return AuthUser(
      uid: u.uid,
      email: u.email,
      displayName: u.displayName,
      providers: u.providerData.map((p) => p.providerId).toList(),
      emailVerified: u.emailVerified,
      photoUrl: u.photoURL ??
          u.providerData
              .where((p) => p.providerId == 'google.com')
              .map((p) => p.photoURL)
              .whereType<String>()
              .firstOrNull,
    );
  }

  @override
  Stream<AuthUser?> get userChanges {
    if (!_isAuthReady) return const Stream<AuthUser?>.empty();
    return _auth.userChanges().map(_map);
  }

  @override
  AuthUser? get currentUser => _isAuthReady ? _map(_auth.currentUser) : null;

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on AuthFailure {
      rethrow;
    } on AuthCancelled {
      rethrow;
    } on fb.FirebaseAuthException catch (e) {
      if (e.code == 'popup-closed-by-user' ||
          e.code == 'cancelled-popup-request' ||
          e.code == 'web-context-canceled') {
        throw const AuthCancelled();
      }
      debugPrint('Đăng nhập lỗi (Firebase): ${e.code} ${e.message}'); // l10n-ignore: developer message
      throw AuthFailure(mapFirebaseAuthCode(e.code));
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        throw const AuthCancelled();
      }
      debugPrint('Đăng nhập Google lỗi: ${e.code.name} ${e.description}'); // l10n-ignore: developer message
      throw AuthFailure(mapFirebaseAuthCode('unknown'));
    } on PlatformException catch (e) {
      debugPrint('Đăng nhập lỗi nền tảng: ${e.code} ${e.message}'); // l10n-ignore: developer message
      throw AuthFailure(mapFirebaseAuthCode('unknown'));
    }
  }

  Future<GoogleSignIn> _ensureGoogleInitialized() async {
    final gsi = GoogleSignIn.instance;
    if (!_googleInitialized) {
      final pending = _googleInitFuture;
      if (pending != null) {
        await pending;
      } else {
        final f = gsi
            .initialize(serverClientId: kGoogleServerClientId)
            .then((_) {
          _googleInitialized = true;
        }).catchError((Object e) {
          _googleInitFuture = null;
          throw e;
        });
        _googleInitFuture = f;
        await f;
      }
    }
    return gsi;
  }

  Future<fb.AuthCredential> _googleCredential() async {
    final gsi = await _ensureGoogleInitialized();
    final account = await gsi.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) throw AuthFailure(mapFirebaseAuthCode('unknown'));
    return fb.GoogleAuthProvider.credential(idToken: idToken);
  }

  AuthUser _required(fb.User? u) {
    final m = _map(u);
    if (m == null) throw AuthFailure(mapFirebaseAuthCode('unknown'));
    return m;
  }

  @override
  Future<AuthUser> signInWithGoogle() => _guard(() async {
        final auth = _auth;
        if (_isWeb) {
          final r = await auth.signInWithPopup(fb.GoogleAuthProvider());
          return _required(r.user);
        }
        final cred = await _googleCredential();
        final r = await auth.signInWithCredential(cred);
        return _required(r.user);
      });

  @override
  Future<AuthUser> signInWithEmail(String email, String password) =>
      _guard(() async {
        final r = await _auth.signInWithEmailAndPassword(
            email: email.trim(), password: password);
        return _required(r.user);
      });

  @override
  Future<AuthUser> registerWithEmail(String email, String password,
          {required String displayName}) =>
      _guard(() async {
        final r = await _auth.createUserWithEmailAndPassword(
            email: email.trim(), password: password);
        final user = r.user;
        if (user != null && displayName.trim().isNotEmpty) {
          await user.updateDisplayName(displayName.trim());
          await user.reload();
        }
        return _required(_auth.currentUser ?? user);
      });

  @override
  Future<void> sendPasswordReset(String email) =>
      _guard(() => _auth.sendPasswordResetEmail(email: email.trim()));

  @override
  Future<AuthUser> linkGoogle() => _guard(() async {
        final user = _auth.currentUser;
        if (user == null) throw AuthFailure(mapFirebaseAuthCode('unknown'));
        if (_isWeb) {
          final r = await user.linkWithPopup(fb.GoogleAuthProvider());
          return _required(r.user);
        }
        final cred = await _googleCredential();
        final r = await user.linkWithCredential(cred);
        return _required(r.user);
      });

  @override
  Future<AuthUser> setPassword(String password) => _guard(() async {
        final user = _auth.currentUser;
        if (user == null) throw AuthFailure(mapFirebaseAuthCode('unknown'));
        final email = user.email ?? '';
        if (email.isEmpty) throw AuthFailure(setPasswordNoEmailMessage);
        if (user.providerData.any((p) => p.providerId == 'password')) {
          throw AuthFailure(setPasswordAlreadyMessage);
        }
        final cred =
            fb.EmailAuthProvider.credential(email: email, password: password);
        try {
          await user.linkWithCredential(cred);
        } on fb.FirebaseAuthException catch (e) {
          if (e.code != 'requires-recent-login') rethrow;
          // Đăng nhập đã lâu: Firebase bắt xác nhận lại bằng Google trước.
          if (_isWeb) {
            await user.reauthenticateWithPopup(fb.GoogleAuthProvider());
          } else {
            await user.reauthenticateWithCredential(await _googleCredential());
          }
          await (_auth.currentUser ?? user).linkWithCredential(cred);
        }
        await _auth.currentUser?.reload();
        return _required(_auth.currentUser);
      });

  @override
  Future<AuthUser> signInWithCustomToken(String token) => _guard(() async {
        final cleanToken = token.trim();
        if (cleanToken.isEmpty) {
          throw AuthFailure(mapFirebaseAuthCode('invalid-custom-token'));
        }
        final r = await _auth.signInWithCustomToken(cleanToken);
        return _required(r.user);
      });

  @override
  Future<bool> verifySession() async {
    if (!_isAuthReady) return true;
    final user = _auth.currentUser;
    if (user == null) return false;
    try {
      await user.reload();
      return _auth.currentUser != null;
    } on fb.FirebaseAuthException catch (e) {
      if (e.code == 'network-request-failed') return true;
      if (e.code == 'user-token-expired' ||
          e.code == 'user-disabled' ||
          e.code == 'user-not-found' ||
          e.code == 'invalid-user-token') {
        try {
          await _auth.signOut();
        } catch (_) {}
        return false;
      }
      return true;
    } catch (_) {
      return true;
    }
  }

  @override
  Future<void> signOut() => _guard(() async {
        final auth = _signOutFirebase == null ? _auth : null;
        if (!_isWeb) {
          try {
            // Đăng xuất Google có máy bị treo: không để nó chặn Firebase.
            Future<void> google() async {
              if (_signOutGoogle != null) {
                await _signOutGoogle();
              } else {
                final gsi = await _ensureGoogleInitialized();
                await gsi.signOut();
              }
            }

            await google().timeout(const Duration(seconds: 5));
          } catch (_) {}
        }
        if (_signOutFirebase != null) {
          await _signOutFirebase();
        } else {
          await auth!.signOut();
        }
      });
}
