import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/l10n/app_locale.dart';
import 'package:family_hub/core/state/app_state.dart';

// Quỹ họ: chặn số sai và đợt đã đóng sổ, thủ quỹ báo chưa nhận được tiền,
// người đóng được báo lại, nhắc hạn, chuyển số dư, dự kiến theo đinh.
void main() {
  test('no zero amounts, nothing new on a closed campaign', () {
    final s = FamilyHubState.sample();
    final c = s.createFundCampaign(title: 'Giỗ Tổ 2027')!;
    expect(s.recordFundContribution(campaignId: c.id, personName: 'An', amount: 0), isNull);
    expect(s.recordFundContribution(campaignId: c.id, personName: ' ', amount: 1000), isNull);
    expect(s.recordFundContribution(campaignId: c.id, personName: 'An', amount: 1000), isNotNull);
    s.updateFundCampaign(s.fundCampaignById(c.id)!.copyWith(closed: true));
    expect(s.recordFundContribution(campaignId: c.id, personName: 'Bình', amount: 1000), isNull);
    expect(s.recordFundExpense(campaignId: c.id, title: 'Hương', amount: 500), isNull);
  });

  test('a transfer the treasurer never saw is sent back to the sender', () {
    final s = FamilyHubState.sample();
    final c = s.createFundCampaign(title: 'Tu sửa từ đường')!;
    final e = s.recordFundContribution(
        campaignId: c.id,
        personName: s.actingDisplayName,
        personId: s.currentActorPersonId,
        amount: 300000,
        byTransfer: true)!;
    expect(s.pendingFundEntries.any((x) => x.id == e.id), isTrue);
    expect(s.rejectFundEntry(e.id, reason: 'Chưa thấy tiền về'), isTrue);
    expect(s.pendingFundEntries.any((x) => x.id == e.id), isFalse);
    expect(s.fundTotals(c.id).pending, 0);
    final notes = s.fundNotifications(DateTime.now());
    expect(notes.any((n) => n.id == 'live_fund_reject_${e.id}'), isTrue);
  });

  test('deadline reminder only for those who have not given', () {
    final s = FamilyHubState.sample();
    final now = DateTime.now();
    final d = now.add(const Duration(days: 3));
    final dl = '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    final c = s.createFundCampaign(title: 'Tảo mộ', deadline: dl)!;
    expect(s.fundNotifications(now).any((n) => n.id == 'live_fund_due_${c.id}'), isTrue);
    s.recordFundContribution(
        campaignId: c.id, personName: s.actingDisplayName, personId: s.currentActorPersonId, amount: 200000);
    expect(s.fundNotifications(now).any((n) => n.id == 'live_fund_due_${c.id}'), isFalse);
  });

  test('a reported transfer keeps the reminder until the treasurer confirms it',
      () {
    final s = FamilyHubState.sample();
    final now = DateTime.now();
    final d = now.add(const Duration(days: 3));
    final dl = '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    final c = s.createFundCampaign(title: 'Tảo mộ', deadline: dl)!;
    final e = s.recordFundContribution(
        campaignId: c.id,
        personName: s.actingDisplayName,
        personId: s.currentActorPersonId,
        amount: 200000,
        byTransfer: true)!;
    expect(e.confirmed, isFalse);
    expect(s.hasGivenToFund(c.id, s.currentActorPersonId), isFalse);
    final due = s
        .fundNotifications(now)
        .where((n) => n.id == 'live_fund_due_${c.id}')
        .toList();
    expect(due, hasLength(1));
    expect(due.single.body, appL10n.fundDuePendingBody(dl));

    expect(s.confirmFundEntry(e.id), isTrue);
    expect(s.hasGivenToFund(c.id, s.currentActorPersonId), isTrue);
    expect(s.fundNotifications(now).any((n) => n.id == 'live_fund_due_${c.id}'), isFalse);
  });

  test('carry what is left into the next campaign', () {
    final s = FamilyHubState.sample();
    final a = s.createFundCampaign(title: 'Giỗ Tổ 2026')!;
    final b = s.createFundCampaign(title: 'Giỗ Tổ 2027')!;
    s.recordFundContribution(campaignId: a.id, personName: 'An', amount: 1000000);
    s.recordFundExpense(campaignId: a.id, title: 'Cỗ', amount: 700000);
    expect(s.carryFundBalance(a.id, b.id), isTrue);
    expect(s.fundTotals(a.id).balance, 0);
    expect(s.fundTotals(b.id).collected, 300000);
    expect(s.fundTotals(b.id).contributors, 0); // not a person
    expect(s.carryFundBalance(a.id, b.id), isFalse); // nothing left
  });

  test('per đinh: expected from the tree, đinh paid counted', () {
    final s = FamilyHubState.sample();
    final c = s.createFundCampaign(title: 'Đóng đinh', mode: 'dinh', perUnit: 100000)!;
    expect(s.fundExpected(c), 100000 * s.genealogy.dinhCount());
    s.recordFundContribution(campaignId: c.id, personName: 'An', amount: 300000, units: 3);
    expect(s.fundUnitsPaid(c.id), 3);
    expect(s.fundExpected(s.createFundCampaign(title: 'Tuỳ tâm')!), isNull);
  });

  test('cash written down by name counts for that person', () {
    final s = FamilyHubState.sample();
    final now = DateTime.now();
    final d = now.add(const Duration(days: 3));
    final dl = '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    final c = s.createFundCampaign(title: 'Tảo mộ', deadline: dl)!;
    // Thủ quỹ ghi tiền mặt chỉ có tên, không gắn người.
    s.recordFundContribution(
        campaignId: c.id, personName: s.actingDisplayName.toUpperCase(), amount: 200000);
    expect(s.hasGivenToFund(c.id, s.currentActorPersonId), isFalse);
    expect(s.hasGivenToFund(c.id, s.currentActorPersonId, name: s.actingDisplayName), isTrue);
    expect(s.fundNotifications(now).any((n) => n.id == 'live_fund_due_${c.id}'), isFalse);
  });

  test('voiding one side of a carried balance voids the other', () {
    final s = FamilyHubState.sample();
    final a = s.createFundCampaign(title: 'Giỗ Tổ 2026')!;
    final b = s.createFundCampaign(title: 'Giỗ Tổ 2027')!;
    s.recordFundContribution(campaignId: a.id, personName: 'An', amount: 1000000);
    expect(s.carryFundBalance(a.id, b.id), isTrue);
    expect(s.fundTotals(a.id).balance, 0);
    expect(s.fundTotals(b.id).collected, 1000000);
    final carryIn = s.fundEntriesFor(b.id).firstWhere((e) => e.isIn);
    expect(s.voidFundEntry(carryIn.id, reason: 'Chuyển nhầm'), isNotNull);
    expect(s.fundTotals(b.id).collected, 0);
    expect(s.fundTotals(a.id).balance, 1000000);
  });
}
