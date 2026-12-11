import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/utils/date_format.dart';

// Khuyến học: hết hạn thì không nộp, không nộp trùng, rút hồ sơ, quỹ đã
// đóng sổ thì không trao qua quỹ, xoá suất đã trao trả lại tiền quỹ,
// nhắc lễ trao thưởng.
void main() {
  test('no submission after the deadline; no duplicate in the round', () {
    final s = FamilyHubState.sample();
    final r = s.openScholarshipRound!;
    final due = parseDdMmYyyy(r.deadline)!;
    expect(
        s.scholarshipBlockReason(studentName: 'An', personId: 'm8', category: 'hsg_tinh',
            now: due.add(const Duration(days: 1))),
        contains('hết hạn'));
    expect(s.submitScholarship(studentName: 'An', personId: 'm8', achievement: '', category: 'hsg_tinh'), isNotNull);
    expect(s.submitScholarship(studentName: 'An', personId: 'm8', achievement: '', category: 'hsg_tinh'), isNull);
    // Another achievement of the same child is fine.
    expect(s.submitScholarship(studentName: 'An', personId: 'm8', achievement: '', category: 'dai_hoc'), isNotNull);
  });

  test('the sender can take back a submission not yet reviewed', () {
    final s = FamilyHubState.sample();
    final sub = s.submitScholarship(studentName: 'Bắp', personId: 'p_x', achievement: '', category: 'hsg_truong')!;
    expect(s.withdrawScholarship(sub.id), isTrue);
    expect(s.scholarshipSubmissions.any((x) => x.id == sub.id), isFalse);
    // And can send it again.
    expect(s.submitScholarship(studentName: 'Bắp', personId: 'p_x', achievement: '', category: 'hsg_truong'), isNotNull);
  });

  test('closed fund: not handed over; removing a paid award returns the money', () {
    final s = FamilyHubState.sample();
    final r = s.openScholarshipRound!;
    final sub = s.submitScholarship(studentName: 'An', personId: 'm8', achievement: '', category: 'dai_hoc')!;
    s.reviewScholarship(sub.id, approve: true, reward: 1000000);
    final id = 'aw_${sub.id}';
    final fund = s.fundCampaignById(r.fundCampaignId)!;
    s.updateFundCampaign(fund.copyWith(closed: true));
    final a = s.scholarshipAwards.firstWhere((x) => x.id == id);
    expect(s.awardBlockReason(a), isNotNull);
    expect(s.markScholarshipAwarded(id), isFalse);
    s.updateFundCampaign(fund.copyWith(closed: false));
    final spent0 = s.fundTotals(fund.id).spent;
    expect(s.markScholarshipAwarded(id), isTrue);
    expect(s.fundTotals(fund.id).spent, spent0 + 1000000);
    expect(s.removeScholarshipAward(id), isTrue);
    expect(s.fundTotals(fund.id).spent, spent0);
  });

  test('award day reminder for the family of a student still to be awarded', () {
    final s = FamilyHubState.sample();
    final r = s.openScholarshipRound!;
    final sub = s.submitScholarship(
        studentName: 'Con tôi', personId: s.currentActorPersonId, achievement: '', category: 'hsg_truong')!;
    s.reviewScholarship(sub.id, approve: true, reward: 200000);
    final day = parseDdMmYyyy(r.awardDate)!;
    final notes = s.scholarshipCeremonyNotes(day.subtract(const Duration(days: 2)));
    expect(notes.single.body, contains('Con tôi'));
    expect(s.scholarshipCeremonyNotes(day.subtract(const Duration(days: 10))), isEmpty);
  });

  test('chưa mở đợt hoặc đợt đã đóng thì không nhận hồ sơ', () {
    final s = FamilyHubState.sample();
    final r = s.openScholarshipRound!;
    expect(s.scholarshipSubmitClosedReason(), isNull);
    expect(s.saveScholarshipRound(r.copyWith(closed: true)), isTrue);
    expect(s.openScholarshipRound, isNull);
    expect(s.scholarshipSubmitClosedReason(), contains('chưa mở đợt'));
    expect(
        s.submitScholarship(studentName: 'An', personId: 'm8', achievement: '', category: 'hsg_tinh'),
        isNull);
  });

  test('hết hạn nộp: lý do ghi rõ ngày', () {
    final s = FamilyHubState.sample();
    final r = s.openScholarshipRound!;
    final due = parseDdMmYyyy(r.deadline)!;
    expect(s.scholarshipSubmitClosedReason(now: due), isNull);
    expect(s.scholarshipSubmitClosedReason(now: due.add(const Duration(days: 1))),
        contains(r.deadline));
  });

  test('mở đợt mới thì hồ sơ cũ chưa gắn đợt, cùng năm học, được gắn vào', () {
    final s = FamilyHubState.sample();
    final old = s.openScholarshipRound!;
    s.saveScholarshipRound(old.copyWith(closed: true));
    s.addScholarshipSubmissionForTest(const ScholarshipSubmission(
      id: 'ss_old',
      studentName: 'Bé Cũ',
      achievement: 'HSG',
      schoolYear: '2030-2031',
      submittedBy: 'X',
      submittedAtIso: '2030-09-01T00:00:00.000',
    ));
    s.addScholarshipSubmissionForTest(const ScholarshipSubmission(
      id: 'ss_other_year',
      studentName: 'Bé Khác',
      achievement: 'HSG',
      schoolYear: '2029-2030',
      submittedBy: 'X',
      submittedAtIso: '2029-09-01T00:00:00.000',
    ));
    expect(s.saveScholarshipRound(const ScholarshipRound(id: '', schoolYear: '2030-2031')), isTrue);
    final round = s.openScholarshipRound!;
    final subs = {for (final x in s.scholarshipSubmissions) x.id: x};
    expect(subs['ss_old']!.roundId, round.id);
    expect(subs['ss_other_year']!.roundId, isEmpty);
  });
}
