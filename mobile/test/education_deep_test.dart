import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';

// Học tập: bấm nhầm "Đã đóng" thì hoàn tác được, không trùng kết quả một
// học kỳ, nhắc ghi điểm sau khi thi, học phí quá hạn lên "Cần làm ngay".
String dmy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

void main() {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);

  test('a mistaken payment is taken back: due date and Thu chi', () {
    final s = FamilyHubState.sample();
    s.saveSchoolFee(SchoolFee(
        id: 'f1', personId: 'fm3', title: 'Học thêm Toán', amount: 800000,
        dueDate: dmy(today), repeat: 'monthly'));
    final n0 = s.expenses.length;
    s.paySchoolFee('f1');
    expect(s.expenses.length, n0 + 1);
    expect(s.schoolFeesFor().firstWhere((f) => f.id == 'f1').dueDate, isNot(dmy(today)));
    expect(s.undoSchoolFee('f1'), isTrue);
    expect(s.expenses.length, n0);
    expect(s.schoolFeesFor().firstWhere((f) => f.id == 'f1').dueDate, dmy(today));
    // A one-time fee paid once cannot be paid twice.
    s.saveSchoolFee(SchoolFee(id: 'f2', personId: 'fm3', title: 'Đồng phục', amount: 300000, dueDate: dmy(today)));
    s.paySchoolFee('f2');
    s.paySchoolFee('f2');
    expect(s.expenses.where((e) => e.title.startsWith('Đồng phục')).length, 1);
  });

  test('one result per term and school year', () {
    final s = FamilyHubState.sample();
    const a = TermResult(id: 'x1', personId: 'fm3', schoolYear: '2026–2027', term: 'Học kỳ I', average: 8);
    expect(s.saveTermResult(a), isTrue);
    expect(s.saveTermResult(const TermResult(id: 'x2', personId: 'fm3', schoolYear: '2026–2027', term: 'Học kỳ I')),
        isFalse);
    // Editing the same one is fine.
    expect(s.saveTermResult(const TermResult(id: 'x1', personId: 'fm3', schoolYear: '2026–2027', term: 'Học kỳ I', average: 9)),
        isTrue);
  });

  test('reminder to write down the mark after an exam', () {
    final s = FamilyHubState.sample();
    s.addExamSchedule(ExamSchedule(
      id: 'ex1',
      studentName: 'An',
      title: 'Thi giữa kỳ',
      examDate: dmy(today.subtract(const Duration(days: 2))),
      spaceOwner: AppSpace.family,
    ));
    expect(s.studyReminders(now).any((r) => r.id == 'exam_result_ex1'), isTrue);
    s.saveExamResult('ex1', '9 điểm');
    expect(s.studyReminders(now).any((r) => r.id == 'exam_result_ex1'), isFalse);
  });

  test('an overdue fee shows in "Cần làm ngay"', () {
    final s = FamilyHubState.sample();
    s.saveSchoolFee(SchoolFee(
        id: 'late', personId: 'fm3', title: 'Quỹ lớp', amount: 200000,
        dueDate: dmy(today.subtract(const Duration(days: 4)))));
    final u = s.urgentNow(now: now).where((x) => x.kind == 'fee' && x.id == 'late');
    expect(u.single.detail, contains('Quá hạn 4 ngày'));
  });
}
