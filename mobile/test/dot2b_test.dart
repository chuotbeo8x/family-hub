import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/utils/vietqr.dart';
import 'package:family_hub/features/finances/presentation/finances_screen.dart';

void main() {
  group('DEC-011 month view', () {
    test('loose dates are read', () {
      final now = DateTime(2026, 11, 28);
      expect(FamilyHubState.parseExpenseDate('Hôm nay', now), DateTime(2026, 11, 28));
      expect(FamilyHubState.parseExpenseDate('Hôm qua', now), DateTime(2026, 11, 27));
      expect(FamilyHubState.parseExpenseDate('05/11', now), DateTime(2026, 11, 5));
      expect(FamilyHubState.parseExpenseDate('30/12', now), DateTime(2025, 12, 30));
      expect(FamilyHubState.parseExpenseDate('03/01/2027', now), DateTime(2027, 1, 3));
      expect(FamilyHubState.expenseDateStamp(DateTime(2026, 3, 4)), '04/03/2026');
    });

    test('months are split and compared', () {
      final s = FamilyHubState.sample();
      final now = DateTime(2026, 11, 28);
      final nov = s.monthSummary(2026, 11, space: AppSpace.family, now: now);
      final oct = s.monthSummary(2026, 10, space: AppSpace.family, now: now);
      expect(oct.spent, 6400000 + 3100000);
      expect(oct.income, 24000000);
      expect(nov.spent, greaterThan(0));
      expect(s.expensesInMonth(2026, 10, space: AppSpace.family, now: now).length, 3);
    });

    test('budget colours: green, amber from 80%, red over', () {
      expect(budgetLevel(700, 1000), BudgetLevel.ok);
      expect(budgetLevel(800, 1000), BudgetLevel.near);
      expect(budgetLevel(1000, 1000), BudgetLevel.near);
      expect(budgetLevel(1001, 1000), BudgetLevel.over);
    });

    test('category budgets are saved, 0 removes', () {
      final s = FamilyHubState.sample();
      s.setCategoryBudget('Y tế', 2000000, space: AppSpace.family);
      expect(s.categoryBudgetsFor(AppSpace.family)['Y tế'], 2000000);
      final back = FamilyHubState()..importBackupJson(s.exportBackupJson());
      expect(back.categoryBudgetsFor(AppSpace.family)['Y tế'], 2000000);
      s.setCategoryBudget('Y tế', 0, space: AppSpace.family);
      expect(s.categoryBudgetsFor(AppSpace.family).containsKey('Y tế'), isFalse);
    });
  });

  group('DEC-011 loan installment', () {
    test('Đóng kỳ takes one payment off and logs an expense, again undoes', () {
      final s = FamilyHubState.sample();
      final now = DateTime(2026, 11, 28);
      final loan = s.loans.firstWhere((l) => !l.paidIn(now) && l.remainingAmount > 0);
      final before = s.expenses.length;
      s.toggleLoanPaid(loan.id, now: now);
      final after = s.loans.firstWhere((l) => l.id == loan.id);
      expect(after.paidIn(now), isTrue);
      expect(after.remainingAmount,
          loan.remainingAmount - (loan.monthlyPayment < loan.remainingAmount ? loan.monthlyPayment : loan.remainingAmount));
      expect(s.expenses.length, before + 1);
      expect(s.expenses.first.category, 'Trả nợ');
      expect(s.expenses.first.spaceOwner, loan.spaceOwner);
      s.toggleLoanPaid(loan.id, now: now);
      expect(s.loans.firstWhere((l) => l.id == loan.id).remainingAmount, loan.remainingAmount);
      expect(s.expenses.length, before);
    });
  });

  group('DEC-008 VietQR', () {
    test('CRC-16/CCITT-FALSE', () {
      expect(emvCrc16('123456789'), '29B1');
    });

    test('payload carries bank, account, amount, message and a valid CRC', () {
      final qr = buildVietQr(
          bin: '970436', accountNo: '0011004567890', amount: 500000, message: 'Nguyễn Hùng Giỗ Tổ 2027');
      expect(qr, startsWith('000201010212'));
      expect(qr, contains('0010A000000727'));
      expect(qr, contains('0006970436'));
      expect(qr, contains('01130011004567890'));
      expect(qr, contains('0208QRIBFTTA'));
      expect(qr, contains('5303704'));
      expect(qr, contains('5406500000'));
      expect(qr, contains('5802VN'));
      expect(qr, contains('NGUYEN HUNG GIO TO 2027'));
      final body = qr.substring(0, qr.length - 4);
      expect(body, endsWith('6304'));
      expect(qr.substring(qr.length - 4), emvCrc16(body));
    });

    test('no amount makes a static code', () {
      expect(buildVietQr(bin: '970422', accountNo: '123'), startsWith('000201010211'));
    });
  });

  group('DEC-008 clan fund ledger', () {
    test('transfer waits for the treasurer, then counts', () {
      final s = FamilyHubState.sample();
      final t0 = s.fundTotals('fund_gioto');
      final e = s.recordFundContribution(
          campaignId: 'fund_gioto', personName: 'Hùng', amount: 500000, units: 1, byTransfer: true);
      expect(e!.confirmed, isFalse);
      expect(s.fundTotals('fund_gioto').collected, t0.collected);
      expect(s.fundTotals('fund_gioto').pending, t0.pending + 500000);
      expect(s.confirmFundEntry(e.id), isTrue);
      expect(s.fundTotals('fund_gioto').collected, t0.collected + 500000);
    });

    test('a void entry cancels without deleting', () {
      final s = FamilyHubState.sample();
      final count = s.fundEntriesFor('fund_gioto').length;
      final t0 = s.fundTotals('fund_gioto');
      final v = s.voidFundEntry('fe_1', reason: 'Ghi trùng')!;
      expect(v.voidOf, 'fe_1');
      expect(s.fundEntryById('fe_1'), isNotNull);
      expect(s.isFundEntryVoided('fe_1'), isTrue);
      expect(s.fundEntriesFor('fund_gioto').length, count + 1);
      expect(s.fundTotals('fund_gioto').collected, t0.collected - 1000000);
      // Cannot void twice, nor void a void.
      expect(s.voidFundEntry('fe_1', reason: 'x'), isNull);
      expect(s.voidFundEntry(v.id, reason: 'x'), isNull);
    });

    test('campaign and ledger survive save and load', () {
      final s = FamilyHubState.sample();
      final c = s.createFundCampaign(
          title: 'Tu sửa từ đường', goal: 50000000, mode: 'dinh', perUnit: 200000);
      s.recordFundExpense(campaignId: c.id, title: 'Mua ngói', amount: 3000000);
      final back = FamilyHubState()..importBackupJson(s.exportBackupJson());
      expect(back.fundCampaignById(c.id)!.modeLabel, 'Theo đinh');
      expect(back.fundTotals(c.id).spent, 3000000);
      expect(back.fundAccount.isSet, isTrue);
    });

    test('hidden amounts for people who are not on the board', () {
      final s = FamilyHubState.sample();
      final c = s.fundCampaignById('fund_gioto')!;
      expect(c.hideAmounts, isTrue);
      expect(s.canSeeFundAmount(c), s.canManageFund);
      expect(s.canSeeFundAmount(c.copyWith(hideAmounts: false)), isTrue);
    });
  });
}
