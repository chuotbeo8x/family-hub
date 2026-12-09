import 'dart:async';

/// Signed-in user as the app sees it (independent of Firebase types).
class AuthUser {
  const AuthUser({
    required this.uid,
    this.email,
    this.displayName,
    this.providers = const [],
    this.emailVerified = false,
    this.photoUrl,
  });

  final String uid;
  final String? email;
  final String? displayName;

  /// Ảnh của tài khoản Google (nếu có).
  final String? photoUrl;

  /// Firebase provider ids: 'password', 'google.com'.
  final List<String> providers;
  final bool emailVerified;
}

/// A failure with a message ready to show to the user.
class AuthFailure implements Exception {
  const AuthFailure(this.messageVi);
  final String messageVi;

  @override
  String toString() => 'AuthFailure($messageVi)';
}

/// The user backed out of a sign-in dialog; show nothing.
class AuthCancelled implements Exception {
  const AuthCancelled();
}

abstract class AuthService {
  Stream<AuthUser?> get userChanges;
  AuthUser? get currentUser;
  Future<AuthUser> signInWithGoogle();
  Future<AuthUser> signInWithEmail(String email, String password);
  Future<AuthUser> registerWithEmail(String email, String password,
      {required String displayName});
  Future<void> sendPasswordReset(String email);

  /// Adds Google as another way into an existing (email) account.
  Future<AuthUser> linkGoogle();

  /// Thêm mật khẩu cho tài khoản đang đăng nhập (vd. tài khoản Google), dùng
  /// chính email của tài khoản. Sau đó vào bằng Google hay email + mật khẩu
  /// đều ra cùng một tài khoản.
  Future<AuthUser> setPassword(String password);
  Future<AuthUser> signInWithCustomToken(String token);
  Future<bool> verifySession();
  Future<void> signOut();
}

const String authNetworkMessage = 'Chưa có mạng. Kết nối rồi thử lại.';
const String setPasswordNoEmailMessage =
    'Tài khoản này không có email nên không đặt mật khẩu được.';
const String setPasswordAlreadyMessage = 'Tài khoản đã có mật khẩu rồi.';
const String authNotReadyMessage = 'Chưa kết nối được. Kiểm tra mạng rồi thử lại.';

/// Maps a Firebase Auth error code to a plain Vietnamese message.
String mapFirebaseAuthCode(String code) {
  switch (code) {
    case 'wrong-password':
    case 'invalid-credential':
      return 'Mật khẩu chưa đúng.';
    case 'email-already-in-use':
      return 'Email này đã có tài khoản. Hãy đăng nhập.';
    case 'weak-password':
      return 'Mật khẩu cần ít nhất 6 ký tự.';
    case 'network-request-failed':
      return authNetworkMessage;
    case 'credential-already-in-use':
      return 'Tài khoản Google này đã dùng cho người khác.';
    case 'user-not-found':
      return 'Chưa có tài khoản với email này.';
    case 'invalid-email':
      return 'Email chưa đúng.';
    case 'too-many-requests':
      return 'Thử sai nhiều lần. Đợi một lúc rồi thử lại.';
    case 'provider-already-linked':
      return 'Tài khoản đã liên kết Google rồi.';
    case 'invalid-custom-token':
    case 'custom-token-mismatch':
      return 'Mã ghép máy không hợp lệ hoặc đã hết hạn.';
    case 'popup-blocked':
      return 'Trình duyệt đang chặn cửa sổ đăng nhập. Hãy cho phép bật cửa sổ rồi thử lại.';
    case 'unauthorized-domain':
      return 'Tên miền trang web chưa được cấp phép đăng nhập.';
    case 'operation-not-supported-in-this-environment':
      return 'Trình duyệt này chưa hỗ trợ đăng nhập theo cách này.';
    default:
      return 'Có lỗi khi đăng nhập. Thử lại sau.';
  }
}

class _FakeAccount {
  _FakeAccount(this.uid, this.email, this.password, this.displayName,
      Set<String> providers)
      : providers = {...providers};
  final String uid;
  final String? email;
  String? password;
  String? displayName;
  final Set<String> providers;

  AuthUser toUser() => AuthUser(
        uid: uid,
        email: email,
        displayName: displayName,
        providers: providers.toList(),
      );
}

/// In-memory [AuthService] for tests.
class FakeAuthService implements AuthService {
  FakeAuthService({
    this.fakeGoogleEmail = 'google@example.com',
    this.fakeGoogleName = 'Google User',
  });

  final String fakeGoogleEmail;
  final String fakeGoogleName;

  /// Next Google call throws [AuthCancelled], then resets.
  bool cancelNextGoogle = false;

  /// While true every call fails with the network message.
  bool offline = false;

  /// When true, the next [verifySession] call drops the cached user and returns false.
  bool sessionExpired = false;

  final Map<String, _FakeAccount> _accounts = {};
  _FakeAccount? _current;
  int _nextUid = 1;
  final StreamController<AuthUser?> _controller =
      StreamController<AuthUser?>.broadcast();

  @override
  Stream<AuthUser?> get userChanges => _controller.stream;

  @override
  AuthUser? get currentUser => _current?.toUser();

  static final RegExp _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  String _key(String email) => email.trim().toLowerCase();

  void _checkOnline() {
    if (offline) throw const AuthFailure(authNetworkMessage);
  }

  void _checkGoogle() {
    _checkOnline();
    if (cancelNextGoogle) {
      cancelNextGoogle = false;
      throw const AuthCancelled();
    }
  }

  AuthUser _setCurrent(_FakeAccount? a) {
    _current = a;
    final u = a?.toUser();
    _controller.add(u);
    return u ?? const AuthUser(uid: '');
  }

  _FakeAccount _newAccount(
      String email, String? password, String? name, String provider) {
    final a = _FakeAccount(
        'fake-uid-${_nextUid++}', email.trim(), password, name, {provider});
    _accounts[_key(email)] = a;
    return a;
  }

  _FakeAccount? _googleOwner() {
    final k = _key(fakeGoogleEmail);
    final byEmail = _accounts[k];
    if (byEmail != null && byEmail.providers.contains('google.com')) {
      return byEmail;
    }
    return null;
  }

  @override
  Future<AuthUser> signInWithGoogle() async {
    _checkGoogle();
    var a = _googleOwner();
    if (a == null) {
      final existing = _accounts[_key(fakeGoogleEmail)];
      if (existing != null) {
        // Same email already registered with a password: Firebase links it.
        existing.providers.add('google.com');
        a = existing;
      } else {
        a = _newAccount(fakeGoogleEmail, null, fakeGoogleName, 'google.com');
      }
    }
    return _setCurrent(a);
  }

  @override
  Future<AuthUser> signInWithEmail(String email, String password) async {
    _checkOnline();
    if (!_emailRe.hasMatch(email.trim())) {
      throw AuthFailure(mapFirebaseAuthCode('invalid-email'));
    }
    final a = _accounts[_key(email)];
    if (a == null) throw AuthFailure(mapFirebaseAuthCode('user-not-found'));
    if (a.password == null || a.password != password) {
      throw AuthFailure(mapFirebaseAuthCode('wrong-password'));
    }
    return _setCurrent(a);
  }

  @override
  Future<AuthUser> registerWithEmail(String email, String password,
      {required String displayName}) async {
    _checkOnline();
    if (!_emailRe.hasMatch(email.trim())) {
      throw AuthFailure(mapFirebaseAuthCode('invalid-email'));
    }
    if (password.length < 6) {
      throw AuthFailure(mapFirebaseAuthCode('weak-password'));
    }
    if (_accounts.containsKey(_key(email))) {
      throw AuthFailure(mapFirebaseAuthCode('email-already-in-use'));
    }
    return _setCurrent(_newAccount(email, password, displayName, 'password'));
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    _checkOnline();
    if (!_emailRe.hasMatch(email.trim())) {
      throw AuthFailure(mapFirebaseAuthCode('invalid-email'));
    }
    if (!_accounts.containsKey(_key(email))) {
      throw AuthFailure(mapFirebaseAuthCode('user-not-found'));
    }
  }

  @override
  Future<AuthUser> linkGoogle() async {
    _checkGoogle();
    final cur = _current;
    if (cur == null) throw AuthFailure(mapFirebaseAuthCode('unknown'));
    if (cur.providers.contains('google.com')) {
      throw AuthFailure(mapFirebaseAuthCode('provider-already-linked'));
    }
    final owner = _accounts[_key(fakeGoogleEmail)];
    if (owner != null && owner.uid != cur.uid) {
      throw AuthFailure(mapFirebaseAuthCode('credential-already-in-use'));
    }
    cur.providers.add('google.com');
    return _setCurrent(cur);
  }

  @override
  Future<AuthUser> setPassword(String password) async {
    _checkOnline();
    final cur = _current;
    if (cur == null) throw AuthFailure(mapFirebaseAuthCode('unknown'));
    if ((cur.email ?? '').isEmpty) {
      throw const AuthFailure(setPasswordNoEmailMessage);
    }
    if (cur.providers.contains('password')) {
      throw const AuthFailure(setPasswordAlreadyMessage);
    }
    if (password.length < 6) {
      throw AuthFailure(mapFirebaseAuthCode('weak-password'));
    }
    cur.password = password;
    cur.providers.add('password');
    return _setCurrent(cur);
  }

  @override
  Future<AuthUser> signInWithCustomToken(String token) async {
    _checkOnline();
    final t = token.trim();
    if (t.isEmpty) {
      throw AuthFailure(mapFirebaseAuthCode('invalid-custom-token'));
    }
    const prefix = 'mem_senior_token_';
    final uid = t.startsWith(prefix) && t.length > prefix.length
        ? t.substring(prefix.length)
        : 'custom_${t.hashCode.toUnsigned(32)}';
    final existing = _accounts.values.where((a) => a.uid == uid).firstOrNull;
    if (existing != null) {
      return _setCurrent(existing);
    }
    final account = _FakeAccount(uid, null, null, null, const {});
    _accounts['__uid__$uid'] = account;
    return _setCurrent(account);
  }

  @override
  Future<bool> verifySession() async {
    if (_current == null) return false;
    if (offline) return true;
    if (sessionExpired) {
      sessionExpired = false;
      _setCurrent(null);
      return false;
    }
    return true;
  }

  @override
  Future<void> signOut() async {
    _setCurrent(null);
  }
}
