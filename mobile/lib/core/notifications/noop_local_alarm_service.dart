/// Bản cài đặt an toàn không tác vụ cho nền tảng Web / không hỗ trợ chuông cục bộ.
library;

import 'local_alarm_service.dart';

/// Triển khai không phát chuông nội bộ trên trình duyệt Web, cài đủ toàn bộ
/// giao diện [LocalAlarmService] và trả kết quả an toàn không ném lỗi.
class NoopLocalAlarmService implements LocalAlarmService {
  @override
  Future<void> initialize({
    void Function(String? payload)? onNotificationTap,
  }) async {}

  @override
  Future<bool> hasNotificationPermission() async => false;

  @override
  Future<bool> requestNotificationPermission() async => false;

  @override
  Future<void> scheduleMedicineReminder({
    required int id,
    required String title,
    required String body,
    required DateTime time,
    bool weekly = false,
    String? payload,
  }) async {}

  @override
  Future<void> scheduleOneShotReminder({
    required int id,
    required String title,
    required String body,
    required DateTime time,
    bool isEmergency = false,
    String? payload,
  }) async {}

  @override
  Future<void> showInstantNotification({
    required int id,
    required String title,
    required String body,
    bool isEmergency = false,
    bool isMessage = false,
    String? payload,
  }) async {}

  @override
  Future<void> cancelReminder(int id) async {}

  @override
  Future<void> cancelAll() async {}

  @override
  Future<List<ScheduledAlarm>> getActiveAlarms() async => const [];

  @override
  Future<String?> initialNotificationPayload() async => null;

  @override
  Future<String?> refreshTimeZone() async => null;
}
