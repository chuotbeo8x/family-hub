part of '../app_state.dart';

/// Vay nợ: khoản vay, cho vay, kỳ trả, nhắc hạn.
extension FamilyHubLoans on FamilyHubState {
  List<LoanRecord> get loans => List.unmodifiable(_loans);
  List<LoanRecord> loansForSpace([AppSpace? space]) {
    final target = space ?? _activeSpace;
    return _loans.where((l) => l.spaceOwner == target).toList();
  }

  void addLoan(LoanRecord loan) {
    if (loan.spaceOwner == AppSpace.clan || !canEditFinance(loan.spaceOwner)) {
      return;
    }
    final next = loan.id.isEmpty
        ? LoanRecord.fromJson({
            ...loan.toJson(),
            'id': _newUniqueId('loan', _loans.map((l) => l.id)),
          })
        : loan;
    _loans.insert(0, next);
    _commit();
  }

  void updateLoan(LoanRecord updated) {
    if (updated.spaceOwner == AppSpace.clan) return;
    final idx = _loans.indexWhere((l) => l.id == updated.id);
    if (idx == -1) return;
    if (!canEditFinance(_loans[idx].spaceOwner) ||
        !canEditFinance(updated.spaceOwner)) {
      return;
    }
    _loans[idx] = updated;
    _commit();
  }

  void removeLoan(String id) {
    final idx = _loans.indexWhere((l) => l.id == id);
    if (idx == -1 || !canEditFinance(_loans[idx].spaceOwner)) return;
    _loans.removeAt(idx);
    _commit();
  }

  int effectiveLoanDueDay(LoanRecord l) =>
      l.dueDay > 0 ? l.dueDay : (parseDdMmYyyy(l.dueDate)?.day ?? 0);

  bool isLoanPaidOnDate(
    LoanRecord loan,
    DateTime onDate, {
    DateTime? now,
  }) {
    if (loan.paidIn(onDate)) return true;
    if (loan.dueDay > 0) return false;
    final t = now ?? hubNow();
    return RecurringBill.monthKey(onDate)
                .compareTo(RecurringBill.monthKey(t)) <=
            0 &&
        loan.paidIn(t);
  }

  bool isLoanLockedForDate(
    LoanRecord loan, {
    DateTime? now,
    DateTime? onDate,
  }) {
    if (onDate == null) return false;
    final targetKey = RecurringBill.monthKey(onDate);
    final nowKey = RecurringBill.monthKey(now ?? hubNow());
    final cmp = targetKey.compareTo(nowKey);
    if (cmp > 0) return true;
    if (cmp < 0) return loan.dueDay > 0;
    return false;
  }

  bool canToggleLoan(
    LoanRecord loan, {
    DateTime? now,
    DateTime? onDate,
  }) {
    if (loan.spaceOwner == AppSpace.clan || !canEditFinance(loan.spaceOwner)) {
      return false;
    }
    final t = now ?? hubNow();
    if (isLoanLockedForDate(loan, now: t, onDate: onDate)) return false;
    if (loan.paidIn(t)) return true;
    return !loan.isSettled && loan.monthlyPayment > 0;
  }

  /// "Đóng kỳ tháng này" (DEC-011): one installment off the balance and one
  /// expense in Thu chi. Tapping again undoes both.
  void toggleLoanPaid(String id,
      {DateTime? now, int? amount, DateTime? onDate}) {
    final idx = _loans.indexWhere((l) => l.id == id);
    if (idx == -1) return;
    final current = _loans[idx];
    if (current.spaceOwner == AppSpace.clan ||
        !canEditFinance(current.spaceOwner)) {
      return;
    }
    final at = now ?? hubNow();
    if (onDate != null && isLoanLockedForDate(current, now: at, onDate: onDate)) {
      return;
    }
    final key = RecurringBill.monthKey(at);
    final expenseId =
        'loan_exp_${current.id}_${at.year}${at.month.toString().padLeft(2, '0')}';
    if (!current.paidIn(at)) {
      if (current.isSettled) return;
      final want = amount ?? current.monthlyPayment;
      if (want <= 0) return;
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
          category: current.isLend ? 'Thu khác' : 'Trả nợ', // l10n-ignore: saved value
          isShared: current.spaceOwner == AppSpace.family,
          isIncome: current.isLend,
          date: FamilyHubState.expenseDateStamp(at),
          note: current.isLend
              ? appL10n.loanCollectNote(current.lender, at.month, at.year)
              : appL10n.loanPayNote(at.month, at.year, current.lender),
          familyId: current.spaceOwner == AppSpace.family ? 'fam-100' : null,
          spaceOwner: current.spaceOwner,
        ),
      );
    } else {
      final logged = _expenses.where((e) => e.id == expenseId).toList();
      final back = current.paidPrincipal > 0 || current.interestRate > 0
          ? current.paidPrincipal
          : (logged.isEmpty ? current.monthlyPayment : logged.first.amount);
      final nextRem = current.remainingAmount + back;
      final clampedRem =
          current.originalAmount > 0 && nextRem > current.originalAmount
              ? current.originalAmount
              : nextRem;
      _loans[idx] = current.copyWith(
        paidMonth: '',
        remainingAmount: clampedRem,
        paidPrincipal: 0,
      );
      _expenses.removeWhere((e) => e.id == expenseId);
    }
    _commit();
  }

  /// Installments not done this month with a due day within [days] or past.
  List<({LoanRecord loan, int daysLeft})> loansDue(
      {DateTime? now, int days = 3, AppSpace? space}) {
    final t = now ?? hubNow();
    final today = dateOnly(t);
    final out = <({LoanRecord loan, int daysLeft})>[];
    for (final l in _loans) {
      if (space != null && l.spaceOwner != space) continue;
      final dueDay = effectiveLoanDueDay(l);
      if (l.isSettled || l.paidIn(t) || dueDay <= 0) continue;
      final due = clampedMonthDay(t.year, t.month, dueDay);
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
