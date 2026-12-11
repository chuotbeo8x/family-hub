/// Đăng nhập bản web bằng QR quét từ app.
///
/// Web: [WebLoginClient.start] lấy phiên, in số hiệu phiên vào QR, rồi hỏi
/// [WebLoginClient.claim] vài giây một lần. App: quét QR, [peek] để biết máy
/// nào xin vào, người dùng đồng ý thì [approve].
library;

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

import 'invite_redeem_client.dart' show CallableInvoker;

import '../l10n/app_locale.dart';

enum WebLoginStatus { pending, approved, expired, notFound }

WebLoginStatus _status(Object? raw) => switch (raw) {
      'pending' => WebLoginStatus.pending,
      'approved' => WebLoginStatus.approved,
      'expired' => WebLoginStatus.expired,
      _ => WebLoginStatus.notFound,
    };

class WebLoginSession {
  const WebLoginSession({
    required this.id,
    required this.secret,
    required this.expiresAt,
  });
  final String id;
  final String secret;
  final DateTime expiresAt;
}

class WebLoginPeek {
  const WebLoginPeek(this.status, {this.device = ''});
  final WebLoginStatus status;

  /// Ví dụ "Chrome trên Windows".
  final String device;
}

class WebLoginClaim {
  const WebLoginClaim(this.status, {this.token});
  final WebLoginStatus status;
  final String? token;
}

class WebLoginFailure implements Exception {
  const WebLoginFailure(this.messageVi);
  final String messageVi;
  @override
  String toString() => 'WebLoginFailure($messageVi)';
}

/// Nội dung QR trên web. Có tiền tố riêng để app biết đây là QR đăng nhập.
const String webLoginQrPrefix = 'giaky://web-login?id=';

String webLoginQrPayload(String id) => '$webLoginQrPrefix$id';

/// Lấy số hiệu phiên từ QR quét được. Null khi không phải QR đăng nhập web.
String? webLoginIdFromQr(String raw) {
  final t = raw.trim();
  if (!t.startsWith(webLoginQrPrefix)) return null;
  final id = t.substring(webLoginQrPrefix.length);
  return RegExp(r'^[A-Za-z0-9_-]{16,64}$').hasMatch(id) ? id : null;
}

abstract class WebLoginClient {
  /// Công tắc `appConfig/web.qrLoginOnly` (sửa trong Firebase Console).
  /// Bật: bản web chỉ đăng nhập bằng QR. Chưa có cấu hình hoặc không đọc
  /// được thì coi như bật.
  Future<bool> qrLoginOnly();
  Future<WebLoginSession> start();
  Future<WebLoginClaim> claim(WebLoginSession session);
  Future<WebLoginPeek> peek(String id);
  Future<WebLoginStatus> approve(String id);
}

class CloudFunctionsWebLoginClient implements WebLoginClient {
  CloudFunctionsWebLoginClient({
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
      throw WebLoginFailure(switch (e.code) {
        'unauthenticated' => appL10n.webLoginSignInAgain,
        'resource-exhausted' => appL10n.webLoginTooMany,
        'not-found' ||
        'unimplemented' =>
          appL10n.webLoginNotReady,
        _ => appL10n.cloudErrNotConnected,
      });
    } on TimeoutException {
      throw WebLoginFailure(appL10n.webLoginSlow);
    } on WebLoginFailure {
      rethrow;
    } catch (_) {
      throw WebLoginFailure(appL10n.cloudErrNoNetwork);
    }
  }

  @override
  Future<bool> qrLoginOnly() async {
    try {
      final snap = await FirebaseFirestore.instance
          .doc('appConfig/web')
          .get()
          .timeout(const Duration(seconds: 8));
      return snap.data()?['qrLoginOnly'] != false;
    } catch (_) {
      return true;
    }
  }

  @override
  Future<WebLoginSession> start() async {
    final r = await _call('startWebLogin', const {});
    final id = r['id'];
    final secret = r['secret'];
    final exp = r['expiresAtMs'];
    if (id is! String || secret is! String || exp is! num) {
      throw WebLoginFailure(appL10n.cloudErrTryLater);
    }
    return WebLoginSession(
      id: id,
      secret: secret,
      expiresAt: DateTime.fromMillisecondsSinceEpoch(exp.toInt()),
    );
  }

  @override
  Future<WebLoginClaim> claim(WebLoginSession session) async {
    final r = await _call('claimWebLogin', {
      'id': session.id,
      'secret': session.secret,
    });
    final token = r['token'];
    return WebLoginClaim(
      _status(r['status']),
      token: token is String && token.isNotEmpty ? token : null,
    );
  }

  @override
  Future<WebLoginPeek> peek(String id) async {
    final r = await _call('peekWebLogin', {'id': id});
    final device = r['device'];
    return WebLoginPeek(
      _status(r['status']),
      device: device is String ? device : '',
    );
  }

  @override
  Future<WebLoginStatus> approve(String id) async {
    final r = await _call('approveWebLogin', {'id': id});
    return _status(r['status']);
  }
}

/// Bản giả trong bộ nhớ cho test: không cần máy chủ.
class MemoryWebLoginClient implements WebLoginClient {
  MemoryWebLoginClient({this.qrOnly = true});

  bool qrOnly;

  /// Phiên nào đã được app đồng ý, cho tài khoản nào.
  final Map<String, String> approvedUid = {};
  final Set<String> _pending = {};
  int _next = 0;
  int startCount = 0;

  /// Trả vé đăng nhập cho uid (test dùng FakeAuthService nhận vé này).
  String Function(String uid) tokenFor = (uid) => 'mem_senior_token_$uid';

  @override
  Future<bool> qrLoginOnly() async => qrOnly;

  @override
  Future<WebLoginSession> start() async {
    startCount++;
    final id = 'memorywebloginid${_next++}';
    _pending.add(id);
    return WebLoginSession(
      id: id,
      secret: 'secret-$id',
      expiresAt: DateTime.now().add(const Duration(minutes: 2)),
    );
  }

  @override
  Future<WebLoginClaim> claim(WebLoginSession session) async {
    final uid = approvedUid.remove(session.id);
    if (uid != null) {
      return WebLoginClaim(WebLoginStatus.approved, token: tokenFor(uid));
    }
    return WebLoginClaim(_pending.contains(session.id)
        ? WebLoginStatus.pending
        : WebLoginStatus.notFound);
  }

  @override
  Future<WebLoginPeek> peek(String id) async => _pending.contains(id)
      ? const WebLoginPeek(WebLoginStatus.pending,
          device: 'Chrome trên Windows') // l10n-ignore: sample device name in test fake
      : const WebLoginPeek(WebLoginStatus.notFound);

  /// uid đồng ý khi gọi [approve] (app đang đăng nhập).
  String approvingUid = 'u1';

  @override
  Future<WebLoginStatus> approve(String id) async {
    if (!_pending.remove(id)) return WebLoginStatus.notFound;
    approvedUid[id] = approvingUid;
    return WebLoginStatus.approved;
  }
}
