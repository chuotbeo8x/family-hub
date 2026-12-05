import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';

// Thu chi & Vay: hoá đơn và kỳ vay tự mở lại mỗi tháng, đóng theo số
// thật, bỏ đóng xoá khoản chi, cho vay ghi khoản thu, nhắc hạn, người chi,
// báo cáo năm, xuất Excel, ghi nhanh "hôm qua".
void main() {
  test('a bill paid this month is unpaid again next month', () {
    final s = FamilyHubState.sample();
    final now = DateTime(2026, 11, 20);
    s.toggleRecurringBillPaid('bill_2', amount: 270000, now: now);
    final b = s.recurringBills.firstWhere((x) => x.id == 'bill_2');
    expect(b.paidIn(now), isTrue);
    expect(b.paidIn(DateTime(2026, 12, 2)), isFalse);
    expect(b.lastPaidAmount, 270000);
    final e = s.expenses.firstWhere((x) => x.id == 'bill_exp_bill_2_2026-11');
    expect(e.amount, 270000);
    // Taking the payment back removes the spending too.
    s.toggleRecurringBillPaid('bill_2', now: now);
    expect(s.expenses.any((x) => x.id == 'bill_exp_bill_2_2026-11'), isFalse);
  });

  test('old saves: a bare "paidThisMonth" no longer sticks', () {
    final b = RecurringBill.fromJson({
      'id': 'x', 'title': 'Điện', 'estimatedAmount': 1, 'dueDayOfMonth': 5, 'paidThisMonth': true,
    });
    expect(b.paidThisMonth, isFalse);
  });

  test('bills are reminded 3 days ahead and when late', () {
    final s = FamilyHubState.sample();
    s.addRecurringBill(const RecurringBill(id: 'bx', title: 'Nước', estimatedAmount: 200000, dueDayOfMonth: 12));
    expect(s.billsDue(now: DateTime(2026, 12, 8)).any((d) => d.bill.id == 'bx'), isFalse);
    expect(s.billsDue(now: DateTime(2026, 12, 10)).any((d) => d.bill.id == 'bx'), isTrue);
    final late = s.billsDue(now: DateTime(2026, 12, 15)).firstWhere((d) => d.bill.id == 'bx');
    expect(late.daysLeft, -3);
  });

  test('loan installment resets monthly; lending back is income', () {
    final s = FamilyHubState.sample();
    s.addLoan(const LoanRecord(
        id: 'lend', title: 'Cho em mượn', lender: 'Lan', originalAmount: 10000000,
        remainingAmount: 10000000, monthlyPayment: 2000000, dueDate: '', direction: 'lend', dueDay: 10));
    final nov = DateTime(2026, 11, 10);
    s.toggleLoanPaid('lend', now: nov);
    var l = s.loans.firstWhere((x) => x.id == 'lend');
    expect(l.remainingAmount, 8000000);
    expect(l.paidIn(nov), isTrue);
    expect(l.paidIn(DateTime(2026, 12, 1)), isFalse);
    final e = s.expenses.firstWhere((x) => x.id == 'loan_exp_lend_202611');
    expect(e.isIncome, isTrue);
    expect(s.loanTotals().owed, greaterThanOrEqualTo(8000000));
    expect(s.loansDue(now: DateTime(2026, 12, 8)).any((d) => d.loan.id == 'lend'), isTrue);
    s.toggleLoanPaid('lend', now: nov);
    l = s.loans.firstWhere((x) => x.id == 'lend');
    expect(l.remainingAmount, 10000000);
  });

  test('loan interest and months left', () {
    const l = LoanRecord(
        id: 'h', title: 'Nhà', lender: 'NH', remainingAmount: 120000000, monthlyPayment: 10000000,
        dueDate: '', interestRate: 12);
    expect(l.monthsLeft, 12);
    expect(l.monthInterest, 1200000);
    final back = LoanRecord.fromJson(l.toJson());
    expect(back.interestRate, 12);
  });

  test('family: who paid, per person; year report and CSV', () {
    final s = FamilyHubState.sample();
    final now = DateTime.now();
    s.addExpense(ExpenseRecord(
      id: 'p1', title: 'Chợ', amount: 300000, category: 'Sinh hoạt', isShared: true,
      date: FamilyHubState.expenseDateStamp(now), paidBy: 'Trần Thị Mai'));
    s.addExpense(ExpenseRecord(
      id: 'p2', title: 'Góp quỹ', amount: 5000000, category: 'Quỹ chung', isShared: true, isIncome: true,
      date: FamilyHubState.expenseDateStamp(now), paidBy: 'Nguyễn Hùng'));
    final by = s.monthByPerson(now.year, now.month);
    expect(by['Trần Thị Mai']!.spent, greaterThanOrEqualTo(300000));
    expect(by['Nguyễn Hùng']!.income, greaterThanOrEqualTo(5000000));
    final r = s.yearReport(now.year, space: AppSpace.family);
    expect(r.months[now.month - 1].spent, greaterThanOrEqualTo(300000));
    final csv = s.expensesCsv(now.year, space: AppSpace.family);
    expect(csv.startsWith('﻿'), isTrue);
    expect(csv, contains('Trần Thị Mai'));
    final back = ExpenseRecord.fromJson(s.expenses.firstWhere((e) => e.id == 'p1').toJson());
    expect(back.paidBy, 'Trần Thị Mai');
  });

  test('quick log understands "hôm qua"', () {
    final p = FamilyHubState.parseQuickExpense('cà phê hôm qua 35k')!;
    expect(p.amount, 35000);
    expect(p.daysAgo, 1);
    expect(p.description, 'cà phê');
  });
}
