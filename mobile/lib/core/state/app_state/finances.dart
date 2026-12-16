part of '../app_state.dart';

/// Thu chi: khoản chi, hoá đơn định kỳ, ngân sách theo nhóm, tổng theo tháng.
extension FamilyHubFinances on FamilyHubState {
  List<ExpenseRecord> get expenses => List.unmodifiable(_expenses);
  List<RecurringBill> get recurringBills => List.unmodifiable(_recurringBills);

  List<ExpenseRecord> expensesForSpace([AppSpace? space]) {
    final target = space ?? _activeSpace;
    return _expenses.where((e) => e.spaceOwner == target).toList();
  }

  List<RecurringBill> billsForSpace([AppSpace? space]) {
    final target = space ?? _activeSpace;
    return _recurringBills.where((b) => b.spaceOwner == target).toList();
  }

  int incomeTotalForSpace([AppSpace? space]) => expensesForSpace(space)
      .where((e) => e.isIncome)
      .fold(0, (sum, e) => sum + e.amount);

  int expenseTotalForSpace([AppSpace? space]) => expensesForSpace(space)
      .where((e) => !e.isIncome)
      .fold(0, (sum, e) => sum + e.amount);

  /// Records of [year]/[month] in a space (DEC-011 month view).
  List<ExpenseRecord> expensesInMonth(int year, int month,
      {AppSpace? space, DateTime? now}) {
    return expensesForSpace(space).where((e) {
      final d = FamilyHubState.parseExpenseDate(e.date, now);
      return d.year == year && d.month == month;
    }).toList();
  }

  /// Family book: spent / put in per person this month.
  Map<String, ({int spent, int income})> monthByPerson(int year, int month,
      {AppSpace space = AppSpace.family}) {
    final out = <String, ({int spent, int income})>{};
    for (final e in expensesInMonth(year, month, space: space)) {
      if (e.paidBy.isEmpty) continue;
      final cur = out[e.paidBy] ?? (spent: 0, income: 0);
      out[e.paidBy] = e.isIncome
          ? (spent: cur.spent, income: cur.income + e.amount)
          : (spent: cur.spent + e.amount, income: cur.income);
    }
    return out;
  }

  /// Twelve months of [year]: income and spending per month, spending per
  /// category for the year.
  ({
    List<({int income, int spent})> months,
    Map<String, int> byCategory,
    int income,
    int spent
  }) yearReport(int year, {AppSpace? space}) {
    final months = <({int income, int spent})>[];
    final byCat = <String, int>{};
    var inc = 0, sp = 0;
    for (var m = 1; m <= 12; m++) {
      final sum = monthSummary(year, m, space: space);
      months.add((income: sum.income, spent: sum.spent));
      inc += sum.income;
      sp += sum.spent;
      sum.byCategory.forEach((k, v) => byCat[k] = (byCat[k] ?? 0) + v);
    }
    return (months: months, byCategory: byCat, income: inc, spent: sp);
  }

  /// One year of Thu chi as CSV (Excel opens it; BOM keeps the accents).
  String expensesCsv(int year, {AppSpace? space}) {
    String cell(Object? v) {
      final t = '${v ?? ''}';
      return t.contains(',') || t.contains('"') || t.contains('\n') || t.contains('\r')
          ? '"${t.replaceAll('"', '""')}"'
          : t;
    }

    final t = appL10n;
    final rows = <List<Object?>>[
      [
        t.commonDate,
        t.commonKind,
        t.financeDescription,
        t.financeCategory,
        t.commonAmount,
        t.financeCsvPaidBy,
        t.commonNote,
      ],
    ];
    final list = expensesForSpace(space)
        .where((e) => FamilyHubState.parseExpenseDate(e.date).year == year)
        .toList()
      ..sort((a, b) =>
          FamilyHubState.parseExpenseDate(a.date).compareTo(FamilyHubState.parseExpenseDate(b.date)));
    for (final e in list) {
      final d = FamilyHubState.parseExpenseDate(e.date);
      rows.add([
        FamilyHubState.expenseDateStamp(d),
        e.isIncome ? t.financeCsvIncome : t.financeCsvSpend,
        e.title,
        e.category,
        e.amount,
        e.paidBy,
        e.note,
      ]);
    }
    return '\uFEFF${rows.map((r) => r.map(cell).join(',')).join('\r\n')}\r\n';
  }

  ({int income, int spent, Map<String, int> byCategory}) monthSummary(
      int year, int month,
      {AppSpace? space, DateTime? now}) {
    var income = 0;
    var spent = 0;
    final byCat = <String, int>{};
    for (final e in expensesInMonth(year, month, space: space, now: now)) {
      if (e.isIncome) {
        income += e.amount;
      } else {
        spent += e.amount;
        byCat[e.category] = (byCat[e.category] ?? 0) + e.amount;
      }
    }
    return (income: income, spent: spent, byCategory: byCat);
  }

  Map<String, int> categoryBudgetsFor([AppSpace? space]) => Map.unmodifiable(
      _categoryBudgets[(space ?? _activeSpace).name] ?? const {});

  /// Sets one category's budget; 0 removes it.
  void setCategoryBudget(String category, int amount, {AppSpace? space}) {
    final target = space ?? _activeSpace;
    if (!canEditFinance(target)) return;
    final key = target.name;
    final map = _categoryBudgets.putIfAbsent(key, () => {});
    if (amount <= 0) {
      map.remove(category);
    } else {
      map[category] = amount;
    }
    _commit();
  }

  int balanceForSpace([AppSpace? space]) =>
      incomeTotalForSpace(space) - expenseTotalForSpace(space);

  int get sharedIncomeTotal => _expenses
      .where((e) => e.isShared && e.isIncome)
      .fold(0, (sum, e) => sum + e.amount);

  int get sharedExpenseTotal => _expenses
      .where((e) => e.isShared && !e.isIncome)
      .fold(0, (sum, e) => sum + e.amount);

  int get sharedBalance => sharedIncomeTotal - sharedExpenseTotal;

  Map<String, int> expenseByCategoryForSpace([AppSpace? space]) {
    final map = <String, int>{};
    for (final e in expensesForSpace(space).where((e) => !e.isIncome)) {
      map[e.category] = (map[e.category] ?? 0) + e.amount;
    }
    return map;
  }

  Map<String, int> get expenseByCategory {
    final map = <String, int>{};
    for (final e in _expenses.where((e) => !e.isIncome)) {
      map[e.category] = (map[e.category] ?? 0) + e.amount;
    }
    return map;
  }

  void addExpense(ExpenseRecord record) {
    if (!canEditFinance(record.spaceOwner)) return;
    final r = record.id.isEmpty
        ? ExpenseRecord.fromJson({
            ...record.toJson(),
            'id': _newUniqueId('exp', _expenses.map((e) => e.id)),
          })
        : record;
    _expenses.insert(0, r);
    _commit();
  }

  void updateExpense(ExpenseRecord updated) {
    final idx = _expenses.indexWhere((e) => e.id == updated.id);
    if (idx == -1) return;
    if (!canEditFinance(_expenses[idx].spaceOwner) ||
        !canEditFinance(updated.spaceOwner)) {
      return;
    }
    _expenses[idx] = updated;
    _commit();
  }

  void removeExpense(String id) {
    final idx = _expenses.indexWhere((e) => e.id == id);
    if (idx == -1 || !canEditFinance(_expenses[idx].spaceOwner)) return;
    _expenses.removeAt(idx);
    _commit();
  }

  bool promoteExpenseToFamily(String expenseId,
      {String targetFamilyId = 'fam-100'}) {
    if (!canEditFinance(AppSpace.family)) return false;
    final idx = _expenses.indexWhere((e) => e.id == expenseId);
    if (idx == -1 ||
        _expenses[idx].isShared ||
        _expenses[idx].spaceOwner != AppSpace.personal) {
      return false;
    }
    _expenses[idx] = _expenses[idx].promoteToFamily(targetFamilyId);
    _commit();
    return true;
  }

  void addRecurringBill(RecurringBill bill) {
    if (bill.spaceOwner == AppSpace.clan || !canEditFinance(bill.spaceOwner)) {
      return;
    }
    final next = bill.id.trim().isEmpty
        ? RecurringBill.fromJson({
            ...bill.toJson(),
            'id': _newUniqueId('bill', _recurringBills.map((b) => b.id)),
          })
        : bill;
    _recurringBills.add(next);
    _commit();
  }

  bool isBillLockedForDate(
    RecurringBill bill,
    DateTime onDate, {
    DateTime? now,
  }) =>
      RecurringBill.monthKey(onDate) !=
      RecurringBill.monthKey(now ?? hubNow());

  bool canToggleBillOnDate(
    RecurringBill bill,
    DateTime onDate, {
    DateTime? now,
  }) =>
      bill.spaceOwner != AppSpace.clan &&
      canEditFinance(bill.spaceOwner) &&
      !isBillLockedForDate(bill, onDate, now: now);

  /// Pays this month's bill with the real [amount] (default: the estimate,
  /// or last month's) into Thu chi; tapping again takes it back.
  void toggleRecurringBillPaid(String id,
      {int? amount, DateTime? now, DateTime? onDate}) {
    final idx = _recurringBills.indexWhere((b) => b.id == id);
    if (idx == -1) return;
    final bill = _recurringBills[idx];
    if (bill.spaceOwner == AppSpace.clan || !canEditFinance(bill.spaceOwner)) {
      return;
    }
    final at = now ?? hubNow();
    if (onDate != null && isBillLockedForDate(bill, onDate, now: at)) return;
    final key = RecurringBill.monthKey(at);
    final expenseId = 'bill_exp_${bill.id}_$key';
    if (bill.paidIn(at)) {
      _recurringBills[idx] = bill.copyWith(paidMonth: '');
      _expenses.removeWhere((e) => e.id == expenseId);
    } else {
      final pay = amount ??
          (bill.lastPaidAmount > 0
              ? bill.lastPaidAmount
              : bill.estimatedAmount);
      _recurringBills[idx] = bill.copyWith(paidMonth: key, lastPaidAmount: pay);
      _expenses.removeWhere((e) => e.id == expenseId);
      _expenses.insert(
        0,
        ExpenseRecord(
          id: expenseId,
          title: bill.title,
          amount: pay,
          category: 'Hóa đơn', // l10n-ignore: saved value
          isShared: bill.spaceOwner == AppSpace.family,
          date: FamilyHubState.expenseDateStamp(at),
          note: appL10n.financeBillMonthNote(at.month, at.year),
          familyId: bill.spaceOwner == AppSpace.family ? 'fam-100' : null,
          spaceOwner: bill.spaceOwner,
        ),
      );
    }
    _commit();
  }

  /// Bills not paid this month whose due day is within [days] or passed.
  List<({RecurringBill bill, int daysLeft})> billsDue(
      {DateTime? now, int days = 3, AppSpace? space}) {
    final t = now ?? hubNow();
    final today = dateOnly(t);
    final out = <({RecurringBill bill, int daysLeft})>[];
    for (final b in _recurringBills) {
      if (space != null && b.spaceOwner != space) continue;
      if (b.paidIn(t)) continue;
      final due = clampedMonthDay(t.year, t.month, b.dueDayOfMonth);
      final left = daysBetween(today, due);
      if (left <= days) out.add((bill: b, daysLeft: left));
    }
    out.sort((a, b) => a.daysLeft.compareTo(b.daysLeft));
    return out;
  }

  void updateRecurringBill(RecurringBill b) {
    if (b.spaceOwner == AppSpace.clan) return;
    final i = _recurringBills.indexWhere((x) => x.id == b.id);
    if (i == -1) return;
    if (!canEditFinance(_recurringBills[i].spaceOwner) ||
        !canEditFinance(b.spaceOwner)) {
      return;
    }
    _recurringBills[i] = b;
    _commit();
  }

  void removeRecurringBill(String id) {
    final i = _recurringBills.indexWhere((b) => b.id == id);
    if (i == -1 || !canEditFinance(_recurringBills[i].spaceOwner)) return;
    _recurringBills.removeAt(i);
    _commit();
  }
}
