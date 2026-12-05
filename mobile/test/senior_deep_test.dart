import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/utils/lunar_calendar.dart';

// Người cao tuổi: việc hôm nay của ông bà, người hay gọi lên đầu.
void main() {
  test('today for grandma: her event, follow-up visit, task given to her', () {
    final s = FamilyHubState.sample();
    s.setActingMember('fm5');
    final me = s.actingDisplayName;
    final now = DateTime.now();
    final today = SolarDate.fromDateTime(now);
    s.addCustomEvent(CustomCalendarEvent(
        id: 'e1', title: 'Đi chùa', solarDate: today, lunarLabel: '', startTime: '07:30', attendeeNames: [me]));
    s.addCustomEvent(CustomCalendarEvent(
        id: 'e2', title: 'Việc của người khác', solarDate: today, lunarLabel: '', attendeeNames: const ['Ai đó']));
    s.saveMedicalVisit(MedicalVisit(
        id: 'v1', personName: me, date: '01/11/2026', nextVisit: FamilyHubState.formatDdMmYyyy(now), place: 'BV Bạch Mai'));
    final agenda = s.seniorAgendaToday(now);
    final titles = agenda.map((a) => a.title).toList();
    expect(titles, contains('Đi chùa'));
    expect(titles, contains('Đi tái khám'));
    expect(titles, isNot(contains('Việc của người khác')));
    expect(agenda.first.time, '07:30');
  });

  test('most called contact comes first', () {
    final s = FamilyHubState.sample();
    final last = s.seniorContacts.last;
    s.noteSeniorCall(last.id);
    expect(s.seniorContacts.first.id, last.id);
  });
}
