import 'dart:async';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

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

  Future<void> scheduleMedicineReminder({
    required int id,
    required String title,
    required String body,
    required DateTime time,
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
  }) async {
    _alarms[id] = ScheduledAlarm(
      id: id,
      title: title,
      body: body,
      scheduledTime: time,
      isRepeating: true,
      channelId: 'family_hub_reminders',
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
}

/// Real Android/iOS Local Notification & Alarm scheduler using flutter_local_notifications
/// with 3 dedicated channels: Emergency (MAX), Reminders (HIGH), Messages (HIGH).
class NativeLocalAlarmService implements LocalAlarmService {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final Map<int, ScheduledAlarm> _tracked = {};
  bool _initialized = false;
  void Function(String? payload)? _onNotificationTap;

  static const AndroidNotificationChannel _emergencyChannel =
      AndroidNotificationChannel(
    'family_hub_emergency',
    'Khẩn cấp & an toàn gia đình',
    description: 'Báo SOS và mở Két khẩn cấp',
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
  );

  static const AndroidNotificationChannel _reminderChannel =
      AndroidNotificationChannel(
    'family_hub_reminders',
    'Nhắc thuốc, giỗ, hoá đơn',
    description: 'Nhắc uống thuốc, ngày giỗ, hoá đơn',
    importance: Importance.high,
    playSound: true,
    enableVibration: true,
  );

  static const AndroidNotificationChannel _messageChannel =
      AndroidNotificationChannel(
    'family_hub_messages',
    'Hộp thư & tin nhắn gia đình',
    description: 'Lời chúc, tin dòng họ, xác nhận đi dự',
    importance: Importance.high,
    playSound: true,
  );

  static const AndroidNotificationDetails _emergencyDetails =
      AndroidNotificationDetails(
    'family_hub_emergency',
    'Khẩn cấp & an toàn gia đình',
    channelDescription: 'Báo SOS và mở Két khẩn cấp',
    importance: Importance.max,
    priority: Priority.max,
    playSound: true,
    enableVibration: true,
    fullScreenIntent: true,
  );

  static const AndroidNotificationDetails _reminderDetails =
      AndroidNotificationDetails(
    'family_hub_reminders',
    'Nhắc thuốc, giỗ, hoá đơn',
    channelDescription: 'Nhắc uống thuốc, ngày giỗ, hoá đơn',
    importance: Importance.high,
    priority: Priority.high,
    playSound: true,
    enableVibration: true,
  );

  static const AndroidNotificationDetails _messageDetails =
      AndroidNotificationDetails(
    'family_hub_messages',
    'Hộp thư & tin nhắn gia đình',
    channelDescription: 'Lời chúc, tin dòng họ, xác nhận đi dự',
    importance: Importance.high,
    priority: Priority.high,
    playSound: true,
  );

  @override
  Future<void> initialize({
    void Function(String? payload)? onNotificationTap,
  }) async {
    if (onNotificationTap != null) {
      _onNotificationTap = onNotificationTap;
    }
    if (_initialized) return;
    try {
      tz_data.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('Asia/Ho_Chi_Minh'));
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const iosInit = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      const initSettings = InitializationSettings(
        android: androidInit,
        iOS: iosInit,
      );
      await _plugin.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: (response) {
          _onNotificationTap?.call(response.payload);
        },
      );
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        await android.createNotificationChannel(_emergencyChannel);
        await android.createNotificationChannel(_reminderChannel);
        await android.createNotificationChannel(_messageChannel);
      }
      _initialized = true;
    } catch (_) {
      // Gracefully fall back to tracked map in headless environments
    }
  }

  @override
  Future<bool> hasNotificationPermission() async {
    try {
      await initialize();
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        return await android.areNotificationsEnabled() ?? false;
      }
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) {
        final perms = await ios.checkPermissions();
        return perms?.isEnabled ?? false;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> requestNotificationPermission() async {
    try {
      await initialize();
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        return await android.requestNotificationsPermission() ?? false;
      }
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) {
        return await ios.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            ) ??
            false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> scheduleMedicineReminder({
    required int id,
    required String title,
    required String body,
    required DateTime time,
  }) async {
    _tracked[id] = ScheduledAlarm(
      id: id,
      title: title,
      body: body,
      scheduledTime: time,
      isRepeating: true,
      channelId: 'family_hub_reminders',
    );

    try {
      await initialize();
      final now = tz.TZDateTime.now(tz.local);
      var target = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day,
        time.hour,
        time.minute,
      );
      if (target.isBefore(now)) {
        target = target.add(const Duration(days: 1));
      }
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: target,
        notificationDetails:
            const NotificationDetails(android: _reminderDetails),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (_) {
      // Keep in-memory record even if OS permission is denied
    }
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
    _tracked[id] = ScheduledAlarm(
      id: id,
      title: title,
      body: body,
      scheduledTime: time,
      isRepeating: false,
      channelId: isEmergency ? 'family_hub_emergency' : 'family_hub_reminders',
      payload: payload,
    );
    try {
      await initialize();
      final target = tz.TZDateTime.from(time, tz.local);
      if (target.isBefore(tz.TZDateTime.now(tz.local))) return;
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: target,
        notificationDetails: NotificationDetails(
          android: isEmergency ? _emergencyDetails : _reminderDetails,
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: payload,
      );
    } catch (_) {}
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
    try {
      await initialize();
      final details = isEmergency
          ? _emergencyDetails
          : (isMessage ? _messageDetails : _reminderDetails);
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(android: details),
        payload: payload,
      );
    } catch (_) {}
  }

  @override
  Future<void> cancelReminder(int id) async {
    _tracked.remove(id);
    try {
      await _plugin.cancel(id: id);
    } catch (_) {}
  }

  @override
  Future<void> cancelAll() async {
    _tracked.clear();
    try {
      await initialize();
      await _plugin.cancelAll();
    } catch (_) {}
  }

  @override
  Future<List<ScheduledAlarm>> getActiveAlarms() async {
    return _tracked.values.toList();
  }

  @override
  Future<String?> initialNotificationPayload() async {
    try {
      await initialize();
      final details = await _plugin.getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp == true) {
        return details?.notificationResponse?.payload;
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}
