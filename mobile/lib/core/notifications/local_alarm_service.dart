import 'dart:async';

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
  Future<void> scheduleMedicineReminder({
    required int id,
    required String title,
    required String body,
    required DateTime time,
  });

  Future<void> cancelReminder(int id);
  Future<List<ScheduledAlarm>> getActiveAlarms();
}

/// In-memory & OS Notification bridge implementation
class MockLocalAlarmService implements LocalAlarmService {
  final Map<int, ScheduledAlarm> _alarms = {};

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
