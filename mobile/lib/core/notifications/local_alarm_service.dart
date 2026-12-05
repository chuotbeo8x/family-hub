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

  const ScheduledAlarm({
    required this.id,
    required this.title,
    required this.body,
    required this.scheduledTime,
    this.isRepeating = false,
    this.channelId = 'family_hub_reminders',
  });
}

/// Abstract contract for offline-first local device notifications & alarms.
abstract class LocalAlarmService {
  Future<void> initialize() async {}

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
  }) async {}

  Future<void> showInstantNotification({
    required int id,
    required String title,
    required String body,
    bool isEmergency = false,
    bool isMessage = false,
  }) async {}

  Future<void> cancelReminder(int id);
  Future<void> cancelAll();
  Future<List<ScheduledAlarm>> getActiveAlarms();
}

/// In-memory & test-safe implementation.
class MockLocalAlarmService implements LocalAlarmService {
  final Map<int, ScheduledAlarm> _alarms = {};
  final List<ScheduledAlarm> instantDispatches = [];
  int cancelAllCalls = 0;

  @override
  Future<void> initialize() async {}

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
  }) async {
    _alarms[id] = ScheduledAlarm(
      id: id,
      title: title,
      body: body,
      scheduledTime: time,
      isRepeating: false,
      channelId: isEmergency ? 'family_hub_emergency' : 'family_hub_reminders',
    );
  }

  @override
  Future<void> showInstantNotification({
    required int id,
    required String title,
    required String body,
    bool isEmergency = false,
    bool isMessage = false,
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
/// with 3 dedicated channels: Emergency (MAX), Reminders (HIGH), Messages (DEFAULT).
class NativeLocalAlarmService implements LocalAlarmService {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final Map<int, ScheduledAlarm> _tracked = {};
  bool _initialized = false;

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
    importance: Importance.defaultImportance,
    priority: Priority.defaultPriority,
    playSound: true,
  );

  @override
  Future<void> initialize() async {
    if (_initialized) return;
    try {
      tz_data.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('Asia/Ho_Chi_Minh'));
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const initSettings = InitializationSettings(android: androidInit);
      await _plugin.initialize(settings: initSettings);
      await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      _initialized = true;
    } catch (_) {
      // Gracefully fall back to tracked map in headless environments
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
  }) async {
    _tracked[id] = ScheduledAlarm(
      id: id,
      title: title,
      body: body,
      scheduledTime: time,
      isRepeating: false,
      channelId: isEmergency ? 'family_hub_emergency' : 'family_hub_reminders',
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
}
