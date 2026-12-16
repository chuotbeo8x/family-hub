import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';

// Khuyến học: rounds, rates, submit / return / resubmit / approve, hand
// over (clan fund expense) and undo, permissions, older saves.
void main() {
  test('submit goes into the open round; approve uses its rate', () {
    final s = FamilyHubState.sample();
    final round = s.openScholarshipRound!;
    expect(round.schoolYear, '2025–2026');
    final sub = s.submitScholarship(
        studentName: 'Nguyễn Minh An', personId: 'm8', achievement: 'môn Văn', category: 'hsg_tinh')!;
    expect(sub.roundId, round.id);
    expect(sub.schoolYear, round.schoolYear);
    expect(sub.title, 'Học sinh giỏi cấp tỉnh · môn Văn');
    expect(round.rateFor('hsg_tinh'), 500000);
    expect(s.reviewScholarship(sub.id, approve: true, reward: round.rateFor(sub.category)), isTrue);
    final award = s.awardsInRound(round.id).firstWhere((a) => a.id == 'aw_${sub.id}');
    expect(award.rewardAmount, 500000);
    expect(award.claimed, isFalse);
    expect(s.scholarshipTotals(round.id).waiting, greaterThanOrEqualTo(500000));
  });

  test('returned with a reason, fixed and resent, sender is told', () {
    final s = FamilyHubState.sample();
    final sub = s.submitScholarship(studentName: 'Bé Bắp', personId: 'p_bap', achievement: '', category: 'khac')!;
    s.reviewScholarship(sub.id, approve: false, note: 'Thiếu ảnh giấy khen');
    expect(s.computeInboxNotifications().any((n) => n.title.contains('được trả lại')), isTrue);
    final mine = s.myScholarshipSubmissions.firstWhere((x) => x.id == sub.id);
    expect(mine.status, 'rejected');
    expect(s.resubmitScholarship(sub.id, achievement: 'Bé ngoan', category: 'khac', photoPath: '/tmp/a.jpg'), isTrue);
    final again = s.scholarshipSubmissions.firstWhere((x) => x.id == sub.id);
    expect(again.status, 'pending');
    expect(again.reviewNote, '');
    expect(again.photoPath, '/tmp/a.jpg');
  });

  test('handing over writes a clan fund expense; undo voids it', () {
    final s = FamilyHubState.sample();
    final round = s.openScholarshipRound!;
    final before = s.fundTotals(round.fundCampaignId).spent;
    final sub = s.submitScholarship(studentName: 'Nguyễn Minh An', personId: 'm8', achievement: '', category: 'dai_hoc')!;
    s.reviewScholarship(sub.id, approve: true, reward: 1000000);
    final id = 'aw_${sub.id}';
    expect(s.markScholarshipAwarded(id), isTrue);
    expect(s.fundTotals(round.fundCampaignId).spent, before + 1000000);
    final a = s.scholarshipAwards.firstWhere((x) => x.id == id);
    expect(a.claimed, isTrue);
    expect(a.fundEntryId, isNotEmpty);
    expect(s.undoScholarshipAwarded(id), isTrue);
    expect(s.fundTotals(round.fundCampaignId).spent, before);
    expect(s.isFundEntryVoided(a.fundEntryId), isTrue);
  });

  test('only the board reviews, writes, edits and hands over; viewer cannot submit', () {
    final s = FamilyHubState.sample();
    s.setActingMember('fm5'); // grandma (viewer): cannot submit or review
    expect(s.canSubmitScholarship, isFalse);
    expect(
        s.submitScholarship(
            studentName: 'Nguyễn Minh An',
            personId: 'm8',
            achievement: '',
            category: 'hsg_truong'),
        isNull);

    s.setActingMember('fm3'); // member: not on the clan board
    expect(s.canSubmitScholarship, isTrue);
    expect(s.canReviewScholarship, isFalse);
    final sub = s.submitScholarship(studentName: 'Nguyễn Minh An', personId: 'm8', achievement: '', category: 'hsg_truong')!;
    expect(s.reviewScholarship(sub.id, approve: true), isFalse);
    expect(
        s.addScholarshipAward(const ScholarshipAward(
            id: 'x', studentName: 'A', achievement: '', schoolYear: '2025–2026', rewardAmount: 0)),
        isFalse);
    expect(s.markScholarshipAwarded('sch_1'), isFalse);
    expect(s.removeScholarshipAward('sch_1'), isFalse);
  });

  test('older saves: school year normalised, claimed means handed over', () {
    final a = ScholarshipAward.fromJson({
      'id': 'old',
      'studentName': 'Nguyễn Khắc Bảo',
      'achievement': 'Đỗ Đại học Bách khoa',
      'schoolYear': '2024 - 2025',
      'rewardAmount': 2000000,
      'claimed': true,
    });
    expect(a.schoolYear, '2024–2025');
    expect(a.claimed, isTrue);
    final s = FamilyHubState.sample();
    s.importBackupJson(s.exportBackupJson());
    expect(s.roundOfAward(a)?.id, 'sr_2024');
    expect(s.scholarshipRounds.length, 2);
  });
}
