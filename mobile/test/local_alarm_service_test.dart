import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';

void main() {
  group('Local Alarm Service Tests', () {
    test('schedules and retrieves medicine reminder alarm accurately', () async {
      final service = MockLocalAlarmService();
      final scheduledTime = DateTime(2026, 11, 27, 8, 0);

      await service.scheduleMedicineReminder(
        id: 101,
        title: 'Uống thuốc huyết áp',
        body: '1 viên Amlodipine 5mg sau ăn sáng',
        time: scheduledTime,
      );

      final alarms = await service.getActiveAlarms();
      expect(alarms.length, 1);
      expect(alarms.first.id, 101);
      expect(alarms.first.title, 'Uống thuốc huyết áp');
      expect(alarms.first.scheduledTime, scheduledTime);
    });

    test('cancels medicine reminder alarm correctly', () async {
      final service = MockLocalAlarmService();
      await service.scheduleMedicineReminder(
        id: 102,
        title: 'Uống canxi',
        body: '1 viên sau trưa',
        time: DateTime.now(),
      );

      expect((await service.getActiveAlarms()).length, 1);

      await service.cancelReminder(102);
      expect((await service.getActiveAlarms()).length, 0);
    });
  });
}
