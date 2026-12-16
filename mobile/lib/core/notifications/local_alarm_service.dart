import 'dart:async';

/// Deterministic 32-bit FNV-1a hash (non-negative) for stable alarm IDs across runs/builds.
int stableAlarmHash(String input) {
  var hash = 0x811c9dc5;
  for (var i = 0; i < input.length; i++) {
    hash ^= input.codeUnitAt(i);
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash & 0x7FFFFFFF;
}

/// Model representing a scheduled medicine, anniversary, or instant notification.
class ScheduledAlarm {
  final int id;
  final String title;
  final String body;
  final DateTime scheduledTime;
  final bool isRepeating;
  final String channelId;
  final String? payload;

  const ScheduledAlarm({
    required this.id,
    required this.title,
    required this.body,
    required this.scheduledTime,
    this.isRepeating = false,
    this.channelId = 'family_hub_reminders',
    this.payload,
  });
}

/// Abstract contract for offline-first local device notifications & alarms.
abstract class LocalAlarmService {
  Future<void> initialize({
    void Function(String? payload)? onNotificationTap,
  }) async {}

  Future<bool> hasNotificationPermission() async => true;

  Future<bool> requestNotificationPermission() async => true;

  /// Nhắc lặp lại: kêu lần đầu ở [time] (đã qua thì lần kế tiếp cùng giờ),
  /// rồi mỗi ngày, hoặc mỗi tuần vào thứ của [time] khi [weekly].
  Future<void> scheduleMedicineReminder({
    required int id,
    required String title,
    required String body,
    required DateTime time,
    bool weekly = false,
    String? payload,
  });

  Future<void> scheduleOneShotReminder({
    required int id,
    required String title,
    required String body,
    required DateTime time,
    bool isEmergency = false,
    String? payload,
  }) async {}

  Future<void> showInstantNotification({
    required int id,
    required String title,
    required String body,
    bool isEmergency = false,
    bool isMessage = false,
    String? payload,
  }) async {}

  Future<void> cancelReminder(int id);
  Future<void> cancelAll();
  Future<List<ScheduledAlarm>> getActiveAlarms();
  Future<String?> initialNotificationPayload() async => null;

  /// Đặt lại múi giờ dùng cho nhắc theo giờ máy đang ở và trả tên múi giờ.
  /// Máy không có báo thức thật (web, test): `null`.
  Future<String?> refreshTimeZone() async => null;
}

/// In-memory & test-safe implementation.
class MockLocalAlarmService implements LocalAlarmService {
  final Map<int, ScheduledAlarm> _alarms = {};
  final List<ScheduledAlarm> instantDispatches = [];
  int cancelAllCalls = 0;
  bool _hasPermission = false;
  bool grantOnPermissionRequest = true;
  String? pendingLaunchPayload;
  void Function(String? payload)? _onNotificationTap;

  /// Múi giờ giả cho test; `null` như máy không có báo thức thật.
  String? timeZoneName;

  MockLocalAlarmService({this.pendingLaunchPayload});

  void simulateNotificationTap(String? payload) {
    _onNotificationTap?.call(payload);
  }

  @override
  Future<String?> initialNotificationPayload() async => pendingLaunchPayload;

  @override
  Future<void> initialize({
    void Function(String? payload)? onNotificationTap,
  }) async {
    if (onNotificationTap != null) {
      _onNotificationTap = onNotificationTap;
    }
  }

  @override
  Future<bool> hasNotificationPermission() async => _hasPermission;

  @override
  Future<bool> requestNotificationPermission() async {
    if (grantOnPermissionRequest) {
      _hasPermission = true;
    }
    return _hasPermission;
  }

  @override
  Future<void> scheduleMedicineReminder({
    required int id,
    required String title,
    required String body,
    required DateTime time,
    bool weekly = false,
    String? payload,
  }) async {
    _alarms[id] = ScheduledAlarm(
      id: id,
      title: title,
      body: body,
      scheduledTime: time,
      isRepeating: true,
      channelId: 'family_hub_reminders',
      payload: payload,
    );
  }

  @override
  Future<void> scheduleOneShotReminder({
    required int id,
    required String title,
    required String body,
    required DateTime time,
    bool isEmergency = false,
    String? payload,
  }) async {
    _alarms[id] = ScheduledAlarm(
      id: id,
      title: title,
      body: body,
      scheduledTime: time,
      isRepeating: false,
      channelId: isEmergency ? 'family_hub_emergency' : 'family_hub_reminders',
      payload: payload,
    );
  }

  @override
  Future<void> showInstantNotification({
    required int id,
    required String title,
    required String body,
    bool isEmergency = false,
    bool isMessage = false,
    String? payload,
  }) async {
    instantDispatches.add(ScheduledAlarm(
      id: id,
      title: title,
      body: body,
      scheduledTime: DateTime.now(),
      isRepeating: false,
      channelId: isEmergency
          ? 'family_hub_emergency'
          : (isMessage ? 'family_hub_messages' : 'family_hub_reminders'),
      payload: payload,
    ));
  }

  @override
  Future<void> cancelReminder(int id) async {
    _alarms.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    cancelAllCalls++;
    _alarms.clear();
  }

  @override
  Future<List<ScheduledAlarm>> getActiveAlarms() async {
    return _alarms.values.toList();
  }

  @override
  Future<String?> refreshTimeZone() async => timeZoneName;
}
