/// Dịch vụ máy chủ (đăng nhập, nhà trên server, đồng bộ) cho giao diện.
///
/// Không có máy chủ (chưa cấu hình Firebase, hoặc chưa có kho dữ liệu từ xa)
/// thì [CloudScope.maybeOf] trả null và app chạy như trước: không có màn
/// đăng nhập, không có mục "Tài khoản & đồng bộ".
library;

import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';

import '../auth/auth_service.dart';
import '../media/cloud_media_service.dart';
import '../notifications/push_token_service.dart';
import '../storage/local_database.dart';
import '../sync/sync_engine.dart';
import 'cloud_clan_service.dart';
import 'cloud_family_service.dart';
import 'cloud_vault_sync_service.dart';
import 'invite_redeem_client.dart';
import 'sos_alert_service.dart';
import 'space_membership_client.dart';
import 'usage_limits.dart';
import 'web_login_client.dart';
import 'web_session_service.dart';

class CloudServices {
  const CloudServices({
    required this.auth,
    required this.family,
    required this.sync,
    this.clan,
    this.clanSync,
    this.personalSync,
    this.inviteClient,
    this.membershipClient,
    this.push,
    this.sosAlerts,
    this.media,
    this.vaultSync,
    this.webLogin,
    this.webSessions,
    this.usageLimits,
  });

  final AuthService auth;
  final CloudFamilyService family;
  final SyncEngine sync;
  final CloudClanService? clan;
  final SyncEngine? clanSync;
  final SyncEngine? personalSync;
  final InviteRedeemClient? inviteClient;
  final SpaceMembershipClient? membershipClient;
  final PushTokenService? push;
  final SosAlertService? sosAlerts;
  final CloudMediaService? media;
  final CloudVaultSyncService? vaultSync;

  /// Đăng nhập bản web bằng QR quét từ app.
  final WebLoginClient? webLogin;

  /// Máy đăng nhập web của tài khoản (DEC-039).
  final WebSessionService? webSessions;

  /// Đọc giới hạn miễn phí để báo trước khi chạm (DEC-034).
  final UsageLimitsService? usageLimits;

  /// Dọn máy khi đăng xuất. Các bước cần mạng (xoá phiên web, gỡ máy nhận
  /// thông báo, đẩy nốt thay đổi) chỉ chờ trong giới hạn thời gian; các bước
  /// dọn cục bộ (Két, dừng đồng bộ, quên shadow, ảnh) luôn chạy đủ.
  Future<void> signOutAndClear() async {
    final uid = family.currentUidOrNull ?? auth.currentUser?.uid;
    // Bản web: xoá dòng "máy đăng nhập web" của máy này trước khi mất quyền.
    await _bestEffort(webSessions?.endCurrent());
    await _bestEffort(push?.unregisterCurrentDevice(uid));
    try {
      await vaultSync?.clearLocalOnSignOut();
    } catch (_) {}
    try {
      await _stopPersonalOnSignOut();
    } catch (_) {}
    try {
      await clan?.signOutAndClearClan();
    } catch (_) {}
    await family.signOutAndClear();
    try {
      await media?.clearAll();
    } catch (_) {}
  }

  Future<void> _stopPersonalOnSignOut() async {
    final ps = personalSync;
    if (ps == null) return;
    final sid = ps.spaceId;
    try {
      await ps.flush().timeout(const Duration(seconds: 3), onTimeout: () {});
    } catch (_) {}
    await ps.stop(maxInFlightWait: const Duration(seconds: 1));
    if (sid != null && sid.isNotEmpty) {
      await ps.forgetShadow(sid);
    }
  }

  static Future<void> _bestEffort(Future<void>? step) async {
    if (step == null) return;
    try {
      await step.timeout(cloudSignOutStepLimit);
    } catch (_) {}
  }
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

/// Chuyển mã máy và các bản shadow (theo [shadowIds], [cloudFamilyId] và
/// [cloudClanId]) từ kho chung [from] sang kho đồng bộ riêng [to] (không sao
/// lưu trên Android). Kho mới đã có khoá nào thì giữ nguyên; bản ở kho cũ được
/// xoá sau khi chép.
Future<void> migrateSyncKeys(
  LocalKeyValueStore from,
  LocalKeyValueStore to, {
  Iterable<String> shadowIds = const [],
  String? cloudFamilyId,
  String? cloudClanId,
}) async {
  if (identical(from, to)) return;
  final keys = <String>{
    _deviceIdKey,
    for (final id in [
      ...shadowIds,
      if (cloudFamilyId != null) cloudFamilyId,
      if (cloudClanId != null) cloudClanId,
    ])
      if (id.isNotEmpty) ...[
        'sync_shadow_$id',
        'sync_member_name_$id',
      ],
  };
  for (final key in keys) {
    final old = await from.readJson(key);
    if (old == null) continue;
    final already = await to.readJson(key);
    if (already == null) {
      await to.writeJson(key, old);
    }
    await from.deleteKey(key);
  }
}
