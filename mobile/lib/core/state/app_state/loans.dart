part of '../app_state.dart';

/// Vay nợ: khoản vay, cho vay, kỳ trả, nhắc hạn.
extension FamilyHubLoans on FamilyHubState {
  List<LoanRecord> get loans => List.unmodifiable(_loans);
  List<LoanRecord> loansForSpace([AppSpace? space]) {
    final target = space ?? _activeSpace;
    return _loans.where((l) => l.spaceOwner == target).toList();
  }

  void addLoan(LoanRecord loan) {
    _loans.insert(0, loan);
    _commit();
  }

  void updateLoan(LoanRecord updated) {
    final idx = _loans.indexWhere((l) => l.id == updated.id);
    if (idx != -1) {
      _loans[idx] = updated;
      _commit();
    }
  }

  void removeLoan(String id) {
    _loans.removeWhere((l) => l.id == id);
    _commit();
  }

  /// "Đóng kỳ tháng này" (DEC-011): one installment off the balance and one
  /// expense in Thu chi. Tapping again undoes both.
  void toggleLoanPaid(String id, {DateTime? now, int? amount}) {
    final idx = _loans.indexWhere((l) => l.id == id);
    if (idx == -1) return;
    final current = _loans[idx];
    if (!canEditFinance(current.spaceOwner)) return;
    final at = now ?? hubNow();
    final key = RecurringBill.monthKey(at);
    final expenseId =
        'loan_exp_${current.id}_${at.year}${at.month.toString().padLeft(2, '0')}';
    if (!current.paidIn(at)) {
      final want = amount ?? current.monthlyPayment;
      // Only the part above the month's interest lowers the balance.
      final split = current.splitPayment(want);
      final pay = split.interest + split.principal;
      _loans[idx] = current.copyWith(
        paidMonth: key,
        remainingAmount: current.remainingAmount - split.principal,
        paidPrincipal: split.principal,
      );
      _expenses.removeWhere((e) => e.id == expenseId);
      // Lent money coming back is income; a borrowed installment is spending.
      _expenses.insert(
        0,
        ExpenseRecord(
          id: expenseId,
          title: current.isLend
              ? appL10n.loanCollectTitle(current.title)
              : appL10n.loanPayTitle(current.title),
          amount: pay,
          category: current.isLend ? 'Thu khác' : 'Trả nợ',
          isShared: current.spaceOwner == AppSpace.family,
          isIncome: current.isLend,
          date: FamilyHubState.expenseDateStamp(at),
          note: current.isLend
              ? appL10n.loanCollectNote(current.lender, at.month, at.year)
              : appL10n.loanPayNote(at.month, at.year, current.lender),
          spaceOwner: current.spaceOwner,
        ),
      );
    } else {
      final logged = _expenses.where((e) => e.id == expenseId).toList();
      final back = current.paidPrincipal > 0 || current.interestRate > 0
          ? current.paidPrincipal
          : (logged.isEmpty ? current.monthlyPayment : logged.first.amount);
      _loans[idx] = current.copyWith(
        paidMonth: '',
        remainingAmount: current.remainingAmount + back,
        paidPrincipal: 0,
      );
      _expenses.removeWhere((e) => e.id == expenseId);
    }
    _commit();
  }

  /// Installments not done this month with a due day within [days] or past.
  List<({LoanRecord loan, int daysLeft})> loansDue(
      {DateTime? now, int days = 3}) {
    final t = now ?? hubNow();
    final today = dateOnly(t);
    final out = <({LoanRecord loan, int daysLeft})>[];
    for (final l in _loans) {
      if (l.isSettled || l.paidIn(t) || l.dueDay <= 0) continue;
      final due = clampedMonthDay(t.year, t.month, l.dueDay);
      final left = daysBetween(today, due);
      if (left <= days) out.add((loan: l, daysLeft: left));
    }
    return out;
  }

  /// Money still owed: what we owe others, what others owe us.
  ({int owe, int owed}) loanTotals({AppSpace? space}) {
    var owe = 0, owed = 0;
    for (final l in _loans) {
      if (space != null && l.spaceOwner != space) continue;
      if (l.isLend) {
        owed += l.remainingAmount;
      } else {
        owe += l.remainingAmount;
      }
    }
    return (owe: owe, owed: owed);
  }
}
