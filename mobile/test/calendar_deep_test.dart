import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/utils/lunar_calendar.dart';

// Lịch: giờ, địa điểm, nhiều ngày, lặp hằng năm theo dương lịch, nhắc trước.
void main() {
  SolarDate sd(int y, int m, int d) => SolarDate(day: d, month: m, year: y);

  test('a multi-day event shows on every day in between', () {
    final ev = CustomCalendarEvent(
        id: 'trip', title: 'Đi chơi', solarDate: sd(2026, 12, 20), lunarLabel: '', endDate: sd(2026, 12, 22));
    expect(ev.occursOn(sd(2026, 12, 19)), isFalse);
    expect(ev.occursOn(sd(2026, 12, 21)), isTrue);
    expect(ev.occursOn(sd(2026, 12, 22)), isTrue);
    expect(ev.occursOn(sd(2026, 12, 23)), isFalse);
  });

  test('yearly solar: birthdays come back, 29/02 on 28/02', () {
    final b = CustomCalendarEvent(
        id: 'b', title: 'Sinh nhật', solarDate: sd(2016, 5, 3), lunarLabel: '', repeatYearlySolar: true);
    expect(b.occursOn(sd(2027, 5, 3)), isTrue);
    expect(b.occursOn(sd(2015, 5, 3)), isFalse);
    final leap = CustomCalendarEvent(
        id: 'l', title: 'Sinh nhật', solarDate: sd(2024, 2, 29), lunarLabel: '', repeatYearlySolar: true);
    expect(leap.occursOn(sd(2027, 2, 28)), isTrue);
    expect(leap.occursOn(sd(2028, 2, 29)), isTrue);
  });

  test('reminder one day before the start time; shown in Hộp thư', () async {
    final alarms = MockLocalAlarmService();
    final s = FamilyHubState(alarmService: alarms);
    final now = DateTime.now();
    final d = DateTime(now.year, now.month, now.day).add(const Duration(days: 3));
    final ev = CustomCalendarEvent(
      id: 'ex', title: 'Khám mắt', solarDate: SolarDate.fromDateTime(d), lunarLabel: '',
      startTime: '09:00', endTime: '10:00', place: 'BV Mắt', remindBefore: 1440,
    );
    s.addCustomEvent(ev);
    final at = s.eventReminderTime(ev)!;
    expect(at, DateTime(d.year, d.month, d.day, 9).subtract(const Duration(days: 1)));
    await Future<void>.delayed(Duration.zero);
    expect((await alarms.getActiveAlarms()).any((a) => a.scheduledTime == at), isTrue);
    final dayBefore = DateTime(d.year, d.month, d.day - 1, 10);
    expect(s.eventsToRemind(dayBefore).map((r) => r.event.id), contains('ex'));
    expect(s.eventsToRemind(DateTime(d.year, d.month, d.day - 2)).map((r) => r.event.id), isNot(contains('ex')));
    final item = s.unifiedEventsForDate(d).firstWhere((i) => i.id == 'u_ev_ex');
    expect(item.title, startsWith('09:00'));
    expect(item.subtitle, contains('BV Mắt'));
  });

  test('new fields saved and read back', () {
    final ev = CustomCalendarEvent(
      id: 'r', title: 'X', solarDate: sd(2026, 12, 5), lunarLabel: '',
      startTime: '08:00', endTime: '09:00', place: 'Nhà', endDate: sd(2026, 12, 6),
      remindBefore: 60, attendeeIds: const ['fm1'], attendeeNames: const ['Hùng'], repeatYearlySolar: false,
    );
    final back = CustomCalendarEvent.fromJson(ev.toJson());
    expect(back.timeLabel, '08:00–09:00');
    expect(back.place, 'Nhà');
    expect(back.endDate, sd(2026, 12, 6));
    expect(back.remindBefore, 60);
    expect(back.attendeeNames, ['Hùng']);
  });
}
