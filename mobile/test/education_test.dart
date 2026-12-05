import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/utils/lunar_calendar.dart';

// Học tập (Gia đình): children, exams with reminders and results, fees
// into Thu chi, term results, school events, pick-up reminders.
void main() {
  test('children: family members who are children, plus anyone with records', () {
    final s = FamilyHubState.sample();
    final ids = s.studentMembers.map((m) => m.id).toList();
    expect(ids, containsAll(['fm3', 'fm4'])); // An, Bé Bắp
    expect(ids, isNot(contains('fm1')));
    expect(s.studentProfileFor('fm3')!.className, '7A3');
  });

  test('exam reminded 3 days ahead, then a result can be saved', () {
    final s = FamilyHubState.sample();
    // Seed exam on 18/12/2026.
    final r = s.studyReminders(DateTime(2026, 12, 16));
    expect(r.any((x) => x.id == 'exam_ex_1' && x.title.startsWith('Còn 2 ngày')), isTrue);
    expect(s.studyReminders(DateTime(2026, 12, 10)).any((x) => x.id == 'exam_ex_1'), isFalse);
    s.saveExamResult('ex_1', 'Toán 9, Anh 8,5');
    expect(s.examSchedules.firstWhere((e) => e.id == 'ex_1').result, 'Toán 9, Anh 8,5');
    expect(s.studyReminders(DateTime(2026, 12, 16)).any((x) => x.id == 'exam_ex_1'), isFalse);
  });

  test('monthly fee: paid into Thu chi, due date moves on a month', () {
    final s = FamilyHubState.sample();
    final before = s.expenses.length;
    s.paySchoolFee('sf_1');
    expect(s.expenses.length, before + 1);
    expect(s.expenses.first.category, 'Học tập');
    expect(s.expenses.first.amount, 2400000);
    final f = s.schoolFeesFor('fm3').firstWhere((x) => x.id == 'sf_1');
    expect(f.dueDate, '05/01/2027');
    expect(f.paid, isFalse);
  });

  test('one-time fee closes; late fee is reminded', () {
    final s = FamilyHubState.sample();
    s.saveSchoolFee(const SchoolFee(
        id: 'sf_x', personId: 'fm3', title: 'Quỹ lớp', amount: 300000, dueDate: '01/12/2026'));
    expect(s.studyReminders(DateTime(2026, 12, 3)).any((x) => x.id == 'fee_sf_x' && x.title.startsWith('Quá hạn')),
        isTrue);
    s.paySchoolFee('sf_x', toFinance: false);
    expect(s.schoolFeesFor('fm3').firstWhere((x) => x.id == 'sf_x').paid, isTrue);
  });

  test('term results sorted oldest first; school events listed and reminded', () {
    final s = FamilyHubState.sample();
    s.saveTermResult(const TermResult(
        id: 'tr_x', personId: 'fm3', schoolYear: '2024–2025', term: 'Cả năm', average: 8.1, rating: 'Tốt'));
    final list = s.termResultsFor('fm3');
    expect(list.first.id, 'tr_x');
    expect(list.last.term, 'Cả năm');
    s.addCustomEvent(const CustomCalendarEvent(
      id: 'ev_school',
      title: 'Họp phụ huynh',
      solarDate: SolarDate(day: 12, month: 12, year: 2026),
      lunarLabel: '',
      branch: schoolEventBranch,
      spaceOwner: AppSpace.family,
    ));
    expect(s.upcomingSchoolEvents(DateTime(2026, 12, 1)).map((e) => e.id), contains('ev_school'));
    expect(s.studyReminders(DateTime(2026, 12, 11)).any((x) => x.id == 'school_ev_school'), isTrue);
  });

  test('saved and read back', () {
    final s = FamilyHubState.sample();
    s.saveClassSchedule(const ClassSchedule(
        id: 'cls_x', personId: 'fm3', personName: 'Nguyễn Minh An', subject: 'Cờ vua',
        weekdays: [3], driverId: 'fm1', driver: 'Nguyễn Hùng', monthlyFee: 500000));
    final back = FamilyHubState()..importBackupJson(s.exportBackupJson());
    final c = back.classSchedules.firstWhere((x) => x.id == 'cls_x');
    expect(c.driverId, 'fm1');
    expect(c.monthlyFee, 500000);
    expect(back.studentProfileFor('fm3')!.teacherName, 'Cô Phạm Thu Hà');
    expect(back.termResultsFor('fm3').length, 2);
    expect(back.schoolFeesFor().length, 1);
  });
}
