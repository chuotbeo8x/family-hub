/// Gọi hàm máy chủ `systemAdmin` cho trang quản trị hệ thống.
library;

import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';

import '../core/l10n/app_locale.dart';

class AdminFailure implements Exception {
  const AdminFailure(this.messageVi);
  final String messageVi;
  @override
  String toString() => 'AdminFailure($messageVi)';
}

abstract class AdminApi {
  /// Chạy một lệnh quản trị. Lỗi thì ném [AdminFailure] kèm câu dễ hiểu.
  Future<Map<String, dynamic>> run(String action,
      [Map<String, dynamic> args = const {}]);
}

Map<String, dynamic> asMap(Object? raw) => raw is Map
    ? {for (final e in raw.entries) e.key.toString(): e.value}
    : <String, dynamic>{};

List<Map<String, dynamic>> asMapList(Object? raw) =>
    raw is List ? raw.map(asMap).toList() : const [];

class CloudFunctionsAdminApi implements AdminApi {
  CloudFunctionsAdminApi({FirebaseFunctions? functions})
      : _functions = functions;
  final FirebaseFunctions? _functions;

  @override
  Future<Map<String, dynamic>> run(String action,
      [Map<String, dynamic> args = const {}]) async {
    try {
      final fn = _functions ??
          FirebaseFunctions.instanceFor(region: 'asia-southeast1');
      final r = await fn
          .httpsCallable('systemAdmin',
              options:
                  HttpsCallableOptions(timeout: const Duration(seconds: 90)))
          .call<dynamic>({'action': action, ...args});
      return asMap(r.data);
    } on FirebaseFunctionsException catch (e) {
      final msg = e.message?.trim() ?? '';
      // Máy chủ trả câu tiếng Việt có dấu cách: dùng luôn.
      final usable = msg.contains(' ') && !msg.startsWith('[');
      final t = appL10n;
      throw AdminFailure(switch (e.code) {
        'permission-denied' => usable ? msg : t.adminErrorNotAdmin,
        'unauthenticated' => t.adminErrorSessionExpired,
        'not-found' when !usable => t.adminErrorNoFunction,
        _ => usable ? msg : t.adminErrorServer,
      });
    } on TimeoutException {
      throw AdminFailure(appL10n.adminErrorSlow);
    } catch (e) {
      if (e is AdminFailure) rethrow;
      throw AdminFailure(appL10n.adminErrorOffline);
    }
  }
}
