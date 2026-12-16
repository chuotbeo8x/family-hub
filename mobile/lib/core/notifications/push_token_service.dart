import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../l10n/app_locale.dart';
import '../platform/platform_capabilities.dart';
import '../state/settings_models.dart';
import '../sync/remote_store.dart';

String currentPushPlatform() {
  if (kIsWeb || PlatformCapabilities.isWeb) return 'web';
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
    required this.language,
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

  /// Ngôn ngữ app đang dùng trên máy (`vi` hoặc `en`, theo lựa chọn trong
  /// Cài đặt), để máy chủ gửi thông báo đúng ngôn ngữ.
  final String language;

  factory DeviceNotificationPrefs.fromAppSettings(
    AppSettings s, {
    int? timezoneOffsetMinutes,
    String? language,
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
        language: language ?? currentAppLocale().languageCode,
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
        'language': language,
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
          timezoneOffsetMinutes == other.timezoneOffsetMinutes &&
          language == other.language;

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
        language,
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

/// Khoá công khai Web Push (VAPID) của dự án `gia-ky` (Firebase Console →
/// Cloud Messaging → Web Push certificates). Công khai, không phải bí mật;
/// vẫn đổi được bằng `--dart-define=FIREBASE_WEB_VAPID_KEY=...`.
const String kGiaKyWebVapidKey =
    'BEWUH4-cTF2AcUwxfodQV-vKYcd8kBMPPlZ96Cy_xvMrtD06HG0iejJjQzch8JYW5xnhvGgNO_M-bYTuD-iNHOA';

/// Cài đặt thật dùng `FirebaseMessaging.instance`.
///
/// Trên Web, bọc toàn bộ kiểm tra `isSupported()`, `Notification` API, Service
/// Worker và `vapidKey` (`--dart-define=FIREBASE_WEB_VAPID_KEY=...`) để không bao
/// giờ làm sập ứng dụng khi trình duyệt không hỗ trợ hoặc chưa cấu hình Web Push.
class FirebasePushMessagingAdapter implements PushMessagingAdapter {
  FirebasePushMessagingAdapter({
    FirebaseMessaging? messaging,
    String? vapidKey,
    @visibleForTesting bool? isWebOverride,
    @visibleForTesting Future<bool> Function()? isSupportedOverride,
  })  : _override = messaging,
        _vapidKey = (vapidKey ??
                const String.fromEnvironment(
                  'FIREBASE_WEB_VAPID_KEY',
                  defaultValue: kGiaKyWebVapidKey,
                ))
            .trim(),
        _isWebOverride = isWebOverride,
        _isSupportedOverride = isSupportedOverride;

  final FirebaseMessaging? _override;
  final String _vapidKey;
  final bool? _isWebOverride;
  final Future<bool> Function()? _isSupportedOverride;

  bool get _isWeb => _isWebOverride ?? (kIsWeb || PlatformCapabilities.isWeb);

  FirebaseMessaging get _messaging => _override ?? FirebaseMessaging.instance;

  Future<bool> _isSupportedSafe() async {
    if (!_isWeb) return true;
    try {
      if (_isSupportedOverride != null) {
        return await _isSupportedOverride();
      }
      return await _messaging.isSupported();
    } catch (_) {
      return false;
    }
  }

  static Stream<T> _safeStream<T>(Stream<T> Function() create) {
    try {
      return create();
    } catch (_) {
      return Stream<T>.empty();
    }
  }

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
  Future<String?> getToken() async {
    try {
      if (_isWeb) {
        if (_vapidKey.isEmpty) return null;
        if (!await _isSupportedSafe()) return null;
        // firebase-admin sendEachForMulticast cần FCM token (không phải FID).
        final Future<String?> tokenFuture =
            // ignore: deprecated_member_use
            _messaging.getToken(vapidKey: _vapidKey);
        return await tokenFuture.timeout(const Duration(seconds: 4));
      }
      // firebase-admin sendEachForMulticast cần FCM token (không phải FID).
      // ignore: deprecated_member_use
      return await _messaging.getToken();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> requestPermission() async {
    try {
      if (_isWeb && !await _isSupportedSafe()) {
        return false;
      }
      final settings = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      return _isGranted(settings.authorizationStatus);
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> hasPermission() async {
    try {
      if (_isWeb && !await _isSupportedSafe()) {
        return false;
      }
      final settings = await _messaging.getNotificationSettings();
      return _isGranted(settings.authorizationStatus);
    } catch (_) {
      return false;
    }
  }

  @override
  Stream<String> get onTokenRefresh {
    if (_isWeb && _vapidKey.isEmpty) {
      return const Stream<String>.empty();
    }
    return _safeStream(
      // ignore: deprecated_member_use
      () => _messaging.onTokenRefresh,
    );
  }

  @override
  Stream<Map<String, dynamic>> get onForegroundMessage => _safeStream(
        () => FirebaseMessaging.onMessage.map(_remoteMessageToMap),
      );

  @override
  Stream<Map<String, dynamic>> get onMessageOpenedApp => _safeStream(
        () => FirebaseMessaging.onMessageOpenedApp.map(_remoteMessageToMap),
      );

  @override
  Future<Map<String, dynamic>?> getInitialMessage() async {
    try {
      if (_isWeb && !await _isSupportedSafe()) {
        return null;
      }
      final msg = await _messaging.getInitialMessage();
      return msg == null ? null : _remoteMessageToMap(msg);
    } catch (_) {
      return null;
    }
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
    try {
      _tokenSub = _adapter.onTokenRefresh.listen(
        (token) => unawaited(_handleTokenRefresh(token)),
        onError: (_) {},
      );
    } catch (_) {
      _tokenSub = null;
    }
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
  Future<bool> syncIfPermitted({
    required String? uid,
    required AppSettings settings,
  }) async {
    if (_disposed ||
        uid == null ||
        uid.isEmpty ||
        _isExploreMode?.call() == true) {
      return false;
    }
    final opEpoch = _epoch;
    final bool permitted;
    try {
      permitted = await _adapter.hasPermission();
    } catch (_) {
      return false;
    }
    if (_disposed ||
        opEpoch != _epoch ||
        !permitted ||
        _isExploreMode?.call() == true) {
      return false;
    }
    _lastUid = uid;
    _lastSettings = settings;
    return _writeDeviceDoc(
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
    final String? uid;
    if (_currentUid != null) {
      final live = _currentUid();
      if (live == null || live.isEmpty) return;
      uid = live;
    } else {
      uid = _lastUid;
    }
    if (uid == null || uid.isEmpty) return;
    final settings = _currentSettings?.call() ?? _lastSettings;
    if (settings == null) return;
    if (_lastUid != uid) {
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
      if (_currentUid != null && _currentUid() != uid) return;
      _lastUid = uid;
    }
    _lastSettings = settings;
    await _writeDeviceDoc(
      uid: uid,
      settings: settings,
      tokenOverride: newToken,
      expectedEpoch: opEpoch,
    );
  }

  Future<bool> _writeDeviceDoc({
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
      return false;
    }
    try {
      final token = tokenOverride ?? await _adapter.getToken();
      if (_disposed ||
          opEpoch != _epoch ||
          _isExploreMode?.call() == true) {
        return false;
      }
      if (token == null || token.isEmpty) return false;
      final prefs = DeviceNotificationPrefs.fromAppSettings(settings);
      final data = <String, dynamic>{
        'fcmToken': token,
        'platform': platform,
        ...prefs.toMap(),
        'updatedAtIso': _now().toUtc().toIso8601String(),
      };
      if (_disposed || opEpoch != _epoch) return false;
      await _remote.apply(
        [UpsertOp(_devicesCollection(uid), deviceId, data)],
        deviceId: deviceId,
      );
      return true;
    } catch (_) {
      // Bỏ qua lỗi mạng/token tạm thời để không làm gián đoạn trải nghiệm.
      return false;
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
