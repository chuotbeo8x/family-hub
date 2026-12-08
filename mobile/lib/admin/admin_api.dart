/// Gọi hàm máy chủ `systemAdmin` cho trang quản trị hệ thống.
library;

import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';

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
      throw AdminFailure(switch (e.code) {
        'permission-denied' =>
          usable ? msg : 'Tài khoản này không phải quản trị hệ thống.',
        'unauthenticated' => 'Phiên đăng nhập đã hết. Đăng nhập lại.',
        'not-found' when !usable =>
          'Máy chủ chưa có hàm quản trị. Deploy functions rồi thử lại.',
        _ => usable ? msg : 'Máy chủ báo lỗi. Thử lại sau.',
      });
    } on TimeoutException {
      throw const AdminFailure('Máy chủ phản hồi chậm. Thử lại.');
    } catch (e) {
      if (e is AdminFailure) rethrow;
      throw const AdminFailure('Chưa kết nối được máy chủ. Kiểm tra mạng.');
    }
  }
}
