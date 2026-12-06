import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../state/settings_models.dart';
import '../sync/remote_store.dart';

String currentPushPlatform() {
  if (kIsWeb) return 'web';
  switch (defaultTargetPlatform) {
    case TargetPlatform.iOS:
      return 'ios';
    default:
      return 'android';
  }
}

/// Tuỳ chọn thông báo đẩy đồng bộ lên `users/{uid}/devices/{deviceId}`.
@immutable
class DeviceNotificationPrefs {
  const DeviceNotificationPrefs({
    required this.notifyMessages,
    required this.notifyTasks,
    required this.notifyInvitations,
    required this.notifyMemberJoined,
    required this.notifyAnniversary,
    required this.notifyBillsAndVehicles,
    required this.showDmPreviewOnLockScreen,
    required this.quietHoursEnabled,
    required this.quietStart,
    required this.quietEnd,
    required this.timezoneOffsetMinutes,
  });

  final bool notifyMessages;
  final bool notifyTasks;
  final bool notifyInvitations;
  final bool notifyMemberJoined;
  final bool notifyAnniversary;
  final bool notifyBillsAndVehicles;
  final bool showDmPreviewOnLockScreen;
  final bool quietHoursEnabled;
  final String quietStart;
  final String quietEnd;
  final int timezoneOffsetMinutes;

  factory DeviceNotificationPrefs.fromAppSettings(
    AppSettings s, {
    int? timezoneOffsetMinutes,
  }) =>
      DeviceNotificationPrefs(
        notifyMessages: s.notifyMessages,
        notifyTasks: s.notifyTasks,
        notifyInvitations: s.notifyInvitations,
        notifyMemberJoined: s.notifyMemberJoined,
        notifyAnniversary: s.notifyAnniversary,
        notifyBillsAndVehicles: s.notifyBillsAndVehicles,
        showDmPreviewOnLockScreen: s.showDmPreviewOnLockScreen,
        quietHoursEnabled: s.quietHoursEnabled,
        quietStart: s.quietStart,
        quietEnd: s.quietEnd,
        timezoneOffsetMinutes:
            timezoneOffsetMinutes ?? DateTime.now().timeZoneOffset.inMinutes,
      );

  Map<String, dynamic> toMap() => {
        'notifyMessages': notifyMessages,
        'notifyTasks': notifyTasks,
        'notifyInvitations': notifyInvitations,
        'notifyMemberJoined': notifyMemberJoined,
        'notifyAnniversary': notifyAnniversary,
        'notifyBillsAndVehicles': notifyBillsAndVehicles,
        'showDmPreviewOnLockScreen': showDmPreviewOnLockScreen,
        'quietHoursEnabled': quietHoursEnabled,
        'quietStart': quietStart,
        'quietEnd': quietEnd,
        'timezoneOffsetMinutes': timezoneOffsetMinutes,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DeviceNotificationPrefs &&
          notifyMessages == other.notifyMessages &&
          notifyTasks == other.notifyTasks &&
          notifyInvitations == other.notifyInvitations &&
          notifyMemberJoined == other.notifyMemberJoined &&
          notifyAnniversary == other.notifyAnniversary &&
          notifyBillsAndVehicles == other.notifyBillsAndVehicles &&
          showDmPreviewOnLockScreen == other.showDmPreviewOnLockScreen &&
          quietHoursEnabled == other.quietHoursEnabled &&
          quietStart == other.quietStart &&
          quietEnd == other.quietEnd &&
          timezoneOffsetMinutes == other.timezoneOffsetMinutes;

  @override
  int get hashCode => Object.hash(
        notifyMessages,
        notifyTasks,
        notifyInvitations,
        notifyMemberJoined,
        notifyAnniversary,
        notifyBillsAndVehicles,
        showDmPreviewOnLockScreen,
        quietHoursEnabled,
        quietStart,
        quietEnd,
        timezoneOffsetMinutes,
      );
}

/// Giao diện trừu tượng cho FCM để tách biệt Firebase khỏi test.
abstract class PushMessagingAdapter {
  Future<String?> getToken();
  Future<bool> requestPermission();
  Future<bool> hasPermission();
  Stream<String> get onTokenRefresh;
  Stream<Map<String, dynamic>> get onForegroundMessage;
  Stream<Map<String, dynamic>> get onMessageOpenedApp;
  Future<Map<String, dynamic>?> getInitialMessage();
}

/// Cài đặt thật dùng `FirebaseMessaging.instance`.
class FirebasePushMessagingAdapter implements PushMessagingAdapter {
  FirebasePushMessagingAdapter({FirebaseMessaging? messaging})
      : _override = messaging;

  final FirebaseMessaging? _override;
  FirebaseMessaging get _messaging => _override ?? FirebaseMessaging.instance;

  static bool _isGranted(AuthorizationStatus status) =>
      status == AuthorizationStatus.authorized ||
      status == AuthorizationStatus.provisional;

  static Map<String, dynamic> _remoteMessageToMap(RemoteMessage msg) => {
        if (msg.messageId != null) 'messageId': msg.messageId,
        if (msg.notification?.title != null) 'title': msg.notification!.title,
        if (msg.notification?.body != null) 'body': msg.notification!.body,
        ...msg.data,
        'data': Map<String, dynamic>.from(msg.data),
      };

  @override
  Future<String?> getToken() =>
      // firebase-admin sendEachForMulticast cần FCM token (không phải FID).
      // ignore: deprecated_member_use
      _messaging.getToken();

  @override
  Future<bool> requestPermission() async {
    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    return _isGranted(settings.authorizationStatus);
  }

  @override
  Future<bool> hasPermission() async {
    final settings = await _messaging.getNotificationSettings();
    return _isGranted(settings.authorizationStatus);
  }

  @override
  Stream<String> get onTokenRefresh =>
      // ignore: deprecated_member_use
      _messaging.onTokenRefresh;

  @override
  Stream<Map<String, dynamic>> get onForegroundMessage =>
      FirebaseMessaging.onMessage.map(_remoteMessageToMap);

  @override
  Stream<Map<String, dynamic>> get onMessageOpenedApp =>
      FirebaseMessaging.onMessageOpenedApp.map(_remoteMessageToMap);

  @override
  Future<Map<String, dynamic>?> getInitialMessage() async {
    final msg = await _messaging.getInitialMessage();
    return msg == null ? null : _remoteMessageToMap(msg);
  }
}

/// Bản giả trong bộ nhớ dùng cho unit & widget test.
class MemoryPushMessagingAdapter implements PushMessagingAdapter {
  MemoryPushMessagingAdapter({
    String? initialToken = 'fcm_test_token_1',
    bool initialPermission = false,
    this.grantOnRequest = true,
    this.initialMessage,
  })  : token = initialToken,
        hasPermissionValue = initialPermission;

  String? token;
  bool hasPermissionValue;
  bool grantOnRequest;
  Map<String, dynamic>? initialMessage;

  int getTokenCalls = 0;
  int requestPermissionCalls = 0;
  int hasPermissionCalls = 0;

  final StreamController<String> _tokenRefreshCtrl =
      StreamController<String>.broadcast();
  final StreamController<Map<String, dynamic>> _foregroundCtrl =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _openedAppCtrl =
      StreamController<Map<String, dynamic>>.broadcast();

  void emitTokenRefresh(String newToken) {
    token = newToken;
    if (!_tokenRefreshCtrl.isClosed) {
      _tokenRefreshCtrl.add(newToken);
    }
  }

  void emitForegroundMessage(Map<String, dynamic> message) {
    if (!_foregroundCtrl.isClosed) {
      _foregroundCtrl.add(message);
    }
  }

  void emitMessageOpenedApp(Map<String, dynamic> message) {
    if (!_openedAppCtrl.isClosed) {
      _openedAppCtrl.add(message);
    }
  }

  @override
  Future<String?> getToken() async {
    getTokenCalls++;
    return token;
  }

  @override
  Future<bool> requestPermission() async {
    requestPermissionCalls++;
    if (grantOnRequest) {
      hasPermissionValue = true;
    }
    return hasPermissionValue;
  }

  @override
  Future<bool> hasPermission() async {
    hasPermissionCalls++;
    return hasPermissionValue;
  }

  @override
  Stream<String> get onTokenRefresh => _tokenRefreshCtrl.stream;

  @override
  Stream<Map<String, dynamic>> get onForegroundMessage =>
      _foregroundCtrl.stream;

  @override
  Stream<Map<String, dynamic>> get onMessageOpenedApp => _openedAppCtrl.stream;

  @override
  Future<Map<String, dynamic>?> getInitialMessage() async => initialMessage;

  Future<void> dispose() async {
    await _tokenRefreshCtrl.close();
    await _foregroundCtrl.close();
    await _openedAppCtrl.close();
  }
}

/// Quản lý đăng ký token FCM & tuỳ chọn thông báo của máy hiện tại lên
/// `users/{uid}/devices/{deviceId}`, tự cập nhật khi đổi token và xoá khi
/// đăng xuất.
class PushTokenService {
  PushTokenService({
    required PushMessagingAdapter adapter,
    required RemoteStore remote,
    required this.deviceId,
    String? platform,
    DateTime Function()? now,
    String? Function()? currentUid,
    AppSettings Function()? currentSettings,
    bool Function()? isExploreMode,
  })  : _adapter = adapter,
        _remote = remote,
        platform = platform ?? currentPushPlatform(),
        _now = now ?? DateTime.now,
        _currentUid = currentUid,
        _currentSettings = currentSettings,
        _isExploreMode = isExploreMode {
    _tokenSub = _adapter.onTokenRefresh.listen(
      (token) => unawaited(_handleTokenRefresh(token)),
      onError: (_) {},
    );
  }

  final PushMessagingAdapter _adapter;
  final RemoteStore _remote;
  final String deviceId;
  final String platform;
  final DateTime Function() _now;
  final String? Function()? _currentUid;
  final AppSettings Function()? _currentSettings;
  final bool Function()? _isExploreMode;

  StreamSubscription<String>? _tokenSub;
  String? _lastUid;
  AppSettings? _lastSettings;
  int _epoch = 0;
  bool _disposed = false;

  static String _devicesCollection(String uid) => 'users/$uid/devices';

  PushMessagingAdapter get adapter => _adapter;

  /// Xin quyền thông báo của máy và nếu được cấp thì ghi ngay token + tuỳ chọn
  /// lên `users/{uid}/devices/{deviceId}`. Không ghi khi đang ở bản Dùng thử.
  Future<bool> requestPermissionAndRegister({
    required String uid,
    required AppSettings settings,
  }) async {
    if (_disposed || uid.isEmpty || _isExploreMode?.call() == true) {
      return false;
    }
    final opEpoch = _epoch;
    final bool granted;
    try {
      granted = await _adapter.requestPermission();
    } catch (_) {
      return false;
    }
    if (_disposed ||
        opEpoch != _epoch ||
        !granted ||
        _isExploreMode?.call() == true) {
      return false;
    }
    _lastUid = uid;
    _lastSettings = settings;
    await _writeDeviceDoc(
      uid: uid,
      settings: settings,
      expectedEpoch: opEpoch,
    );
    return !_disposed && opEpoch == _epoch;
  }

  /// Đồng bộ lại token & tuỳ chọn lên server chỉ khi máy ĐÃ có quyền từ trước.
  /// Tuyệt đối không hỏi xin quyền và không ghi ở bản Dùng thử.
  Future<void> syncIfPermitted({
    required String? uid,
    required AppSettings settings,
  }) async {
    if (_disposed ||
        uid == null ||
        uid.isEmpty ||
        _isExploreMode?.call() == true) {
      return;
    }
    final opEpoch = _epoch;
    final bool permitted;
    try {
      permitted = await _adapter.hasPermission();
    } catch (_) {
      return;
    }
    if (_disposed ||
        opEpoch != _epoch ||
        !permitted ||
        _isExploreMode?.call() == true) {
      return;
    }
    _lastUid = uid;
    _lastSettings = settings;
    await _writeDeviceDoc(
      uid: uid,
      settings: settings,
      expectedEpoch: opEpoch,
    );
  }

  /// Xoá bản ghi máy hiện tại trên `users/{uid}/devices/{deviceId}` khi đăng
  /// xuất. Nếu chưa từng lưu hoặc mất mạng vẫn an toàn, không chặn đăng xuất.
  Future<void> unregisterCurrentDevice(String? uid) async {
    _epoch++;
    _lastUid = null;
    _lastSettings = null;
    if (uid == null || uid.isEmpty) return;
    try {
      await _remote.apply(
        [DeleteOp(_devicesCollection(uid), deviceId)],
        deviceId: deviceId,
      );
    } catch (_) {
      // Không chặn luồng đăng xuất khi mất mạng hoặc tài liệu chưa tồn tại.
    }
  }

  Future<void> _handleTokenRefresh(String newToken) async {
    if (_disposed || newToken.isEmpty || _isExploreMode?.call() == true) {
      return;
    }
    final opEpoch = _epoch;
    final uid = _lastUid ?? _currentUid?.call();
    if (uid == null || uid.isEmpty) return;
    final settings = _lastSettings ?? _currentSettings?.call();
    if (settings == null) return;
    if (_lastUid == null) {
      try {
        if (!(await _adapter.hasPermission())) return;
      } catch (_) {
        return;
      }
      if (_disposed ||
          opEpoch != _epoch ||
          _isExploreMode?.call() == true) {
        return;
      }
      _lastUid = uid;
      _lastSettings = settings;
    }
    await _writeDeviceDoc(
      uid: uid,
      settings: settings,
      tokenOverride: newToken,
      expectedEpoch: opEpoch,
    );
  }

  Future<void> _writeDeviceDoc({
    required String uid,
    required AppSettings settings,
    String? tokenOverride,
    int? expectedEpoch,
  }) async {
    final opEpoch = expectedEpoch ?? _epoch;
    if (_disposed ||
        opEpoch != _epoch ||
        uid.isEmpty ||
        _isExploreMode?.call() == true) {
      return;
    }
    try {
      final token = tokenOverride ?? await _adapter.getToken();
      if (_disposed ||
          opEpoch != _epoch ||
          _isExploreMode?.call() == true) {
        return;
      }
      if (token == null || token.isEmpty) return;
      final prefs = DeviceNotificationPrefs.fromAppSettings(settings);
      final data = <String, dynamic>{
        'fcmToken': token,
        'platform': platform,
        ...prefs.toMap(),
        'updatedAtIso': _now().toUtc().toIso8601String(),
      };
      if (_disposed || opEpoch != _epoch) return;
      await _remote.apply(
        [UpsertOp(_devicesCollection(uid), deviceId, data)],
        deviceId: deviceId,
      );
    } catch (_) {
      // Bỏ qua lỗi mạng/token tạm thời để không làm gián đoạn trải nghiệm.
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    _epoch++;
    _lastUid = null;
    _lastSettings = null;
    await _tokenSub?.cancel();
    _tokenSub = null;
  }
}
