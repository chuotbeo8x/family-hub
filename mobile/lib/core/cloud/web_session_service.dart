/// Máy đăng nhập web (DEC-039, docs/features/may-dang-nhap-web.md).
///
/// Mỗi lần bản web đăng nhập, máy chủ ghi một dòng trong
/// `users/{uid}/webSessions`. Điện thoại (và cả bản web) xem danh sách,
/// đăng xuất từng máy bằng cách xoá dòng, hoặc đăng xuất tất cả qua máy chủ.
///
/// Bản web gắn vào dòng của mình ([WebSessionService.attach]): thấy dòng bị
/// xoá thì tự thoát; bỏ không quá 30 ngày cũng tự thoát; còn dùng thì cập
/// nhật lần dùng gần nhất tối đa mỗi giờ một lần.
library;

import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

import '../auth/auth_service.dart';
import '../l10n/app_locale.dart';
import '../storage/local_database.dart';
import '../sync/remote_store.dart';
import 'invite_redeem_client.dart' show CallableInvoker;

enum WebSessionMethod { qr, google, email }

WebSessionMethod _methodOf(Object? raw) => switch (raw) {
      'google' => WebSessionMethod.google,
      'email' => WebSessionMethod.email,
      _ => WebSessionMethod.qr,
    };

/// Vì sao máy web này bị đẩy ra.
enum WebSessionKick {
  /// Dòng của máy bị xoá (đăng xuất từ điện thoại hoặc đăng xuất tất cả).
  remote,

  /// Bỏ không quá lâu.
  idle,
}

DateTime? _timeOf(Object? raw) {
  if (raw is DateTime) return raw;
  if (raw is String && raw.isNotEmpty) return DateTime.tryParse(raw);
  return null;
}

class WebSession {
  const WebSession({
    required this.id,
    required this.browser,
    required this.os,
    required this.method,
    this.createdAt,
    this.lastSeen,
  });

  factory WebSession.fromMap(String id, Map<String, dynamic> data) {
    final createdAt = _timeOf(data['createdAt']);
    return WebSession(
      id: id,
      browser: (data['browser'] as String?) ?? '',
      os: (data['os'] as String?) ?? '',
      method: _methodOf(data['method']),
      createdAt: createdAt,
      lastSeen: _timeOf(data['_at']) ?? createdAt,
    );
  }

  final String id;

  /// Ví dụ "Chrome". Rỗng khi không rõ.
  final String browser;

  /// Ví dụ "Windows". Rỗng khi không rõ.
  final String os;
  final WebSessionMethod method;
  final DateTime? createdAt;

  /// Lần dùng gần nhất (cập nhật tối đa mỗi giờ một lần).
  final DateTime? lastSeen;

  bool isIdle(DateTime now) {
    final seen = lastSeen;
    return seen != null && now.difference(seen) > WebSessionService.idleLimit;
  }
}

class WebSessionFailure implements Exception {
  const WebSessionFailure(this.message);
  final String message;
  @override
  String toString() => 'WebSessionFailure($message)'; // l10n-ignore: developer message
}

/// Hai việc chỉ máy chủ làm được: ghi dòng mới và đăng xuất tất cả.
abstract class WebSessionApi {
  /// Ghi dòng cho máy web vừa đăng nhập; trả mã dòng.
  Future<String> register(WebSessionMethod method);

  /// Xoá mọi dòng, đẩy mọi máy ra; trả vé để máy đang dùng đăng nhập lại.
  Future<String> signOutAll();
}

class CloudFunctionsWebSessionApi implements WebSessionApi {
  CloudFunctionsWebSessionApi({
    FirebaseFunctions? functions,
    @visibleForTesting CallableInvoker? caller,
    this.timeout = const Duration(seconds: 15),
  })  : _functions = functions,
        _caller = caller;

  final FirebaseFunctions? _functions;
  final CallableInvoker? _caller;
  final Duration timeout;

  Future<Map<String, dynamic>> _call(
    String name,
    Map<String, dynamic> payload,
  ) async {
    try {
      if (_caller != null) return await _caller(name, payload).timeout(timeout);
      final fn = _functions ??
          FirebaseFunctions.instanceFor(region: 'asia-southeast1');
      final result = await fn
          .httpsCallable(name, options: HttpsCallableOptions(timeout: timeout))
          .call<dynamic>(payload)
          .timeout(timeout);
      final data = result.data;
      if (data is Map) {
        return {for (final e in data.entries) e.key.toString(): e.value};
      }
      return const {};
    } on FirebaseFunctionsException catch (e) {
      throw WebSessionFailure(switch (e.code) {
        'unauthenticated' => appL10n.webLoginSignInAgain,
        _ => appL10n.cloudErrNotConnected,
      });
    } on TimeoutException {
      throw WebSessionFailure(appL10n.cloudErrNotConnected);
    } on WebSessionFailure {
      rethrow;
    } catch (_) {
      throw WebSessionFailure(appL10n.cloudErrNoNetwork);
    }
  }

  @override
  Future<String> register(WebSessionMethod method) async {
    final r = await _call('registerWebSession', {'method': method.name});
    final id = r['sessionId'];
    if (id is! String || id.isEmpty) {
      throw WebSessionFailure(appL10n.cloudErrNotConnected);
    }
    return id;
  }

  @override
  Future<String> signOutAll() async {
    final r = await _call('signOutAllWebSessions', const {});
    final token = r['token'];
    if (token is! String || token.isEmpty) {
      throw WebSessionFailure(appL10n.cloudErrNotConnected);
    }
    return token;
  }
}

/// Máy chủ giả cho test và chạy không Firebase: ghi thẳng vào [remote].
class MemoryWebSessionApi implements WebSessionApi {
  MemoryWebSessionApi({
    required this.remote,
    required this.uid,
    this.browser = 'Chrome',
    this.os = 'Windows',
  });

  final RemoteStore remote;
  final String? Function() uid;
  final String browser;
  final String os;
  int _seq = 0;

  String _uid() {
    final u = uid();
    if (u == null || u.isEmpty) {
      throw WebSessionFailure(appL10n.webLoginSignInAgain);
    }
    return u;
  }

  @override
  Future<String> register(WebSessionMethod method) async {
    final u = _uid();
    final id = 'ws_${++_seq}_${DateTime.now().microsecondsSinceEpoch}';
    await remote.apply([
      UpsertOp(WebSessionService.pathFor(u), id, {
        'browser': browser,
        'os': os,
        'method': method.name,
        'createdAt': DateTime.now().toUtc().toIso8601String(),
      }),
    ], deviceId: 'server');
    return id;
  }

  @override
  Future<String> signOutAll() async {
    final u = _uid();
    final path = WebSessionService.pathFor(u);
    final all = await remote.fetchAll(path, serverOnly: true);
    if (all.isNotEmpty) {
      await remote.apply(
        [for (final id in all.keys) DeleteOp(path, id)],
        deviceId: 'server',
      );
    }
    return 'mem_senior_token_$u';
  }
}

const _storeKey = 'web_session';

class WebSessionService {
  WebSessionService({
    required this.remote,
    required this.store,
    required this.deviceId,
    required this.api,
    bool? isWeb,
    DateTime Function()? clock,
    this.touchEvery = const Duration(hours: 1),
  })  : _isWeb = isWeb ?? kIsWeb,
        _clock = clock ?? DateTime.now;

  /// Bỏ không quá lâu thì máy web tự thoát.
  static const idleLimit = Duration(days: 30);

  static String pathFor(String uid) => 'users/$uid/webSessions';

  final RemoteStore remote;
  final LocalKeyValueStore store;
  final String deviceId;
  final WebSessionApi api;
  final Duration touchEvery;
  final bool _isWeb;
  final DateTime Function() _clock;

  WebSessionMethod? _nextMethod;
  String? _uid;
  String? _currentId;
  DateTime? _lastTouch;
  StreamSubscription<List<RemoteChange>>? _watch;
  Timer? _touchTimer;
  bool _kicked = false;
  Future<void>? _attaching;
  int _attachEpoch = 0;
  String? _attachingUid;
  bool _signingOutAll = false;
  void Function(WebSessionKick)? _onKicked;

  /// Mã dòng của chính máy web này (null trên điện thoại hoặc chưa gắn).
  String? get currentSessionId => _currentId;

  /// Gọi ngay trước khi đăng nhập trên web, để dòng mới ghi đúng cách đăng
  /// nhập và không dùng lại dòng của lần đăng nhập trước.
  void markNextSignInMethod(WebSessionMethod method) {
    if (_isWeb) _nextMethod = method;
  }

  // ------------------------------------------------------------ danh sách

  /// Danh sách máy web của [uid], mới dùng trước. Bỏ dòng đã quá 30 ngày.
  Stream<List<WebSession>> watchSessions(String uid) {
    final path = pathFor(uid);
    final docs = <String, Map<String, dynamic>>{};
    final deletedIds = <String>{};
    var cancelled = false;
    StreamSubscription<List<RemoteChange>>? sub;
    late final StreamController<List<WebSession>> out;

    void emit() {
      if (cancelled || out.isClosed) return;
      final now = _clock();
      final list = [
        for (final e in docs.entries) WebSession.fromMap(e.key, e.value),
      ]..removeWhere((s) => s.isIdle(now));
      list.sort((a, b) {
        if (a.id == _currentId) return -1;
        if (b.id == _currentId) return 1;
        final at = a.lastSeen ?? DateTime(0);
        final bt = b.lastSeen ?? DateTime(0);
        return bt.compareTo(at);
      });
      out.add(list);
    }

    out = StreamController<List<WebSession>>(
      onListen: () {
        sub = remote.watch(path).listen(
          (changes) {
            if (cancelled || out.isClosed) return;
            for (final c in changes) {
              final data = c.data;
              if (data == null) {
                docs.remove(c.id);
                deletedIds.add(c.id);
              } else {
                deletedIds.remove(c.id);
                docs[c.id] = data;
              }
            }
            emit();
          },
          onError: (Object e) {
            if (!cancelled && !out.isClosed) out.addError(e);
          },
        );
        unawaited(() async {
          try {
            final all = await remote.fetchAll(path);
            if (cancelled || out.isClosed) return;
            for (final e in all.entries) {
              if (!deletedIds.contains(e.key)) {
                docs.putIfAbsent(e.key, () => e.value);
              }
            }
            emit();
          } catch (e) {
            if (!cancelled && !out.isClosed) out.addError(e);
          }
        }());
      },
      onCancel: () async {
        cancelled = true;
        await sub?.cancel();
      },
    );
    return out.stream;
  }

  /// Đăng xuất một máy web: xoá dòng của nó. Mất mạng thì ném
  /// [RemoteOfflineException].
  Future<void> signOutSession(String uid, String id) async {
    await remote.apply([DeleteOp(pathFor(uid), id)], deviceId: deviceId);
  }

  /// Đăng xuất tất cả máy web; trả vé để máy đang dùng đăng nhập lại.
  Future<String> signOutAll() async {
    _signingOutAll = true;
    try {
      final token = await api.signOutAll();
      _attachEpoch++;
      await _stopWatching();
      _currentId = null;
      _uid = null;
      _onKicked = null;
      // Dòng của máy này (nếu là web) cũng bị xoá: không coi là bị đẩy ra.
      await store.deleteKey(_storeKey);
      return token;
    } finally {
      _signingOutAll = false;
    }
  }

  // ----------------------------------------------------- bản web tự gắn

  /// Bản web gắn vào dòng của mình sau khi đăng nhập. Điện thoại: không làm
  /// gì. [onKicked] chạy một lần khi máy này bị đẩy ra.
  Future<void> attach(
    AuthUser user, {
    required void Function(WebSessionKick reason) onKicked,
  }) {
    if (!_isWeb) return Future<void>.value();
    final running = _attaching;
    if (running != null && _attachingUid == user.uid) return running;
    final epoch = ++_attachEpoch;
    _attachingUid = user.uid;
    late final Future<void> f;
    f = _attach(user, onKicked, epoch).whenComplete(() {
      if (identical(_attaching, f)) {
        _attaching = null;
        _attachingUid = null;
      }
    });
    _attaching = f;
    return f;
  }

  Future<void> _attach(
    AuthUser user,
    void Function(WebSessionKick reason) onKicked,
    int epoch,
  ) async {
    if (epoch != _attachEpoch) return;
    if (_uid == user.uid && _currentId != null && !_kicked) {
      _onKicked = onKicked;
      return;
    }
    await _stopWatching();
    if (epoch != _attachEpoch) return;
    _kicked = false;
    final fresh = _nextMethod;
    _nextMethod = null;

    String? id;
    DateTime? lastSeen;
    final saved = await store.readJson(_storeKey);
    if (epoch != _attachEpoch) return;
    final Object? savedId =
        (saved != null && saved['uid'] == user.uid) ? saved['id'] : null;
    if (fresh == null && savedId is String && savedId.isNotEmpty) {
      id = savedId;
      Map<String, dynamic>? doc;
      var reached = false;
      try {
        final r = remote;
        doc = r is ServerReadableRemoteStore
            ? await (r as ServerReadableRemoteStore)
                .getDocServerOnly(pathFor(user.uid), id)
            : await r.getDoc(pathFor(user.uid), id);
        reached = true;
      } catch (_) {
        // Mất mạng: tạm tin dòng còn đó; lúc có mạng sẽ thấy nếu bị xoá.
      }
      if (epoch != _attachEpoch) return;
      if (reached) {
        if (doc == null) {
          await _forget();
          _kick(onKicked, WebSessionKick.remote);
          return;
        }
        final s = WebSession.fromMap(id, doc);
        if (s.isIdle(_clock())) {
          try {
            await signOutSession(user.uid, id);
          } catch (_) {}
          if (epoch != _attachEpoch) return;
          await _forget();
          _kick(onKicked, WebSessionKick.idle);
          return;
        }
        lastSeen = s.lastSeen;
      }
    } else {
      final method = fresh ?? _guessMethod(user);
      try {
        id = await api.register(method);
      } catch (_) {
        // Chưa ghi được: lần mở sau thử lại. Máy vẫn dùng bình thường.
        return;
      }
      if (epoch != _attachEpoch) {
        try {
          await signOutSession(user.uid, id);
        } catch (_) {}
        return;
      }
      lastSeen = _clock();
      await store.writeJson(_storeKey, {'uid': user.uid, 'id': id});
      if (epoch != _attachEpoch) {
        await store.deleteKey(_storeKey);
        try {
          await signOutSession(user.uid, id);
        } catch (_) {}
        return;
      }
    }

    _uid = user.uid;
    _currentId = id;
    _lastTouch = lastSeen;
    _onKicked = onKicked;
    final myId = id;
    _watch = remote.watch(pathFor(user.uid)).listen(
      (changes) {
        if (_signingOutAll || epoch != _attachEpoch) return;
        for (final c in changes) {
          if (c.id == myId && c.data == null && _currentId == myId) {
            unawaited(_forget().then((_) {
              if (!_signingOutAll && epoch + 1 >= _attachEpoch) {
                _kick(onKicked, WebSessionKick.remote);
              }
            }));
            return;
          }
        }
      },
      onError: (Object _) {},
    );
    await _touchIfDue();
    if (epoch != _attachEpoch || _kicked) return;
    _touchTimer = Timer.periodic(touchEvery, (_) => unawaited(_touchIfDue()));
  }

  WebSessionMethod _guessMethod(AuthUser user) =>
      user.providers.contains('google.com')
          ? WebSessionMethod.google
          : WebSessionMethod.email;

  void _kick(void Function(WebSessionKick) onKicked, WebSessionKick reason) {
    if (_kicked) return;
    _kicked = true;
    onKicked(reason);
  }

  Future<void> _touchIfDue() async {
    final uid = _uid;
    final id = _currentId;
    if (uid == null || id == null || _kicked) return;
    final now = _clock();
    final last = _lastTouch;
    if (last != null && now.difference(last) > idleLimit) {
      final epoch = _attachEpoch;
      final onKicked = _onKicked;
      await _forget();
      if (_attachEpoch != epoch + 1) return;
      try {
        await signOutSession(uid, id);
      } catch (_) {}
      if (_attachEpoch != epoch + 1) return;
      if (onKicked != null) {
        _kick(onKicked, WebSessionKick.idle);
      }
      return;
    }
    if (last != null && now.difference(last) < touchEvery) return;
    try {
      await remote.apply(
        [UpsertOp(pathFor(uid), id, const {}, merge: true)],
        deviceId: deviceId,
      );
      _lastTouch = now;
    } catch (_) {}
  }

  /// Ngừng theo dõi (ví dụ tài khoản hết phiên). Giữ mã dòng trên máy để
  /// lần mở sau kiểm lại.
  Future<void> detach() async {
    _attachEpoch++;
    _onKicked = null;
    await _stopWatching();
    _uid = null;
    _currentId = null;
  }

  /// Đăng xuất thường trên web: xoá dòng của máy này. Làm hết sức, lỗi
  /// không chặn việc đăng xuất.
  Future<void> endCurrent() async {
    _attachEpoch++;
    final uid = _uid;
    final id = _currentId;
    final kicked = _kicked;
    _onKicked = null;
    await _stopWatching();
    _uid = null;
    _currentId = null;
    if (uid != null && id != null && !kicked) {
      try {
        await signOutSession(uid, id);
      } catch (_) {}
    }
    await store.deleteKey(_storeKey);
  }

  Future<void> _forget() async {
    _attachEpoch++;
    _onKicked = null;
    await _stopWatching();
    _uid = null;
    _currentId = null;
    await store.deleteKey(_storeKey);
  }

  Future<void> _stopWatching() async {
    _touchTimer?.cancel();
    _touchTimer = null;
    final w = _watch;
    _watch = null;
    await w?.cancel();
  }
}
