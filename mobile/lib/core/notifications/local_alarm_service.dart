import 'dart:async';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Model representing a scheduled medicine or anniversary alarm
class ScheduledAlarm {
  final int id;
  final String title;
  final String body;
  final DateTime scheduledTime;
  final bool isRepeating;

  const ScheduledAlarm({
    required this.id,
    required this.title,
    required this.body,
    required this.scheduledTime,
    this.isRepeating = false,
  });
}

/// Abstract contract for offline-first local device notifications & alarms
abstract class LocalAlarmService {
  Future<void> initialize() async {}

  Future<void> scheduleMedicineReminder({
    required int id,
    required String title,
    required String body,
    required DateTime time,
  });

  Future<void> cancelReminder(int id);
  Future<List<ScheduledAlarm>> getActiveAlarms();
}

/// In-memory & test-safe implementation
class MockLocalAlarmService implements LocalAlarmService {
  final Map<int, ScheduledAlarm> _alarms = {};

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
    );
  }

  @override
  Future<void> cancelReminder(int id) async {
    _alarms.remove(id);
  }

  @override
  Future<List<ScheduledAlarm>> getActiveAlarms() async {
    return _alarms.values.toList();
  }
}

/// Real Android/iOS Local Notification & Alarm scheduler using flutter_local_notifications.
class NativeLocalAlarmService implements LocalAlarmService {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final Map<int, ScheduledAlarm> _tracked = {};
  bool _initialized = false;

  static const AndroidNotificationDetails _androidDetails =
      AndroidNotificationDetails(
    'family_hub_medicine_channel',
    'Nhắc Uống Thuốc & Lịch Gia Đình',
    channelDescription: 'Chuông báo nhắc uống thuốc hàng ngày và lịch giỗ chạp',
    importance: Importance.max,
    priority: Priority.high,
    playSound: true,
    enableVibration: true,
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
        notificationDetails: const NotificationDetails(android: _androidDetails),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (_) {
      // Keep in-memory record even if OS permission is denied
    }
  }

  @override
  Future<void> cancelReminder(int id) async {
    _tracked.remove(id);
    try {
      await _plugin.cancel(id: id);
    } catch (_) {}
  }

  @override
  Future<List<ScheduledAlarm>> getActiveAlarms() async {
    return _tracked.values.toList();
  }
}
