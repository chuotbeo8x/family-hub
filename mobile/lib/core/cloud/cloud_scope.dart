/// Dịch vụ máy chủ (đăng nhập, nhà trên server, đồng bộ) cho giao diện.
///
/// Không có máy chủ (chưa cấu hình Firebase, hoặc chưa có kho dữ liệu từ xa)
/// thì [CloudScope.maybeOf] trả null và app chạy như trước: không có màn
/// đăng nhập, không có mục "Tài khoản & đồng bộ".
library;

import 'dart:math';

import 'package:flutter/widgets.dart';

import '../auth/auth_service.dart';
import '../storage/local_database.dart';
import '../sync/sync_engine.dart';
import 'cloud_family_service.dart';

class CloudServices {
  const CloudServices({
    required this.auth,
    required this.family,
    required this.sync,
  });

  final AuthService auth;
  final CloudFamilyService family;
  final SyncEngine sync;
}

class CloudScope extends InheritedWidget {
  const CloudScope({super.key, required this.services, required super.child});

  final CloudServices? services;

  /// Dịch vụ máy chủ, hoặc null khi app chạy không có máy chủ.
  static CloudServices? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CloudScope>()?.services;

  @override
  bool updateShouldNotify(CloudScope oldWidget) =>
      services != oldWidget.services;
}

const _deviceIdKey = 'sync_device_id';

/// Mã riêng của máy này khi ghi lên server. Tạo một lần rồi lưu lại.
Future<String> loadOrCreateDeviceId(LocalKeyValueStore store,
    {Random? random}) async {
  final saved = await store.readJson(_deviceIdKey);
  final id = saved?['id'];
  if (id is String && id.isNotEmpty) return id;
  final r = random ?? Random.secure();
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final created = 'd_${String.fromCharCodes([
        for (var i = 0; i < 16; i++) chars.codeUnitAt(r.nextInt(chars.length)),
      ])}';
  await store.writeJson(_deviceIdKey, {'id': created});
  return created;
}
