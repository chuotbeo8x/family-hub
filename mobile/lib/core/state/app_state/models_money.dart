part of '../app_state.dart';

class ShoppingItem {
  final String id;
  final String name;
  final String? boughtBy;
  final bool bought;
  final AppSpace spaceOwner;

  /// "1 kg", "2 bó" (free text).
  final String quantity;

  /// Group on the list, see [shoppingCategories].
  final String category;
  final String addedBy;
  final String note;

  /// Price paid, 0 when not recorded.
  final int price;

  const ShoppingItem({
    required this.id,
    required this.name,
    this.boughtBy,
    this.bought = false,
    this.spaceOwner = AppSpace.family,
    this.quantity = '',
    this.category = '',
    this.addedBy = '',
    this.note = '',
    this.price = 0,
  });

  ShoppingItem copyWith({
    String? name,
    bool? bought,
    String? boughtBy,
    bool clearBoughtBy = false,
    AppSpace? spaceOwner,
    String? quantity,
    String? category,
    String? note,
    int? price,
  }) =>
      ShoppingItem(
        id: id,
        name: name ?? this.name,
        boughtBy: clearBoughtBy ? null : (boughtBy ?? this.boughtBy),
        bought: bought ?? this.bought,
        spaceOwner: spaceOwner ?? this.spaceOwner,
        quantity: quantity ?? this.quantity,
        category: category ?? this.category,
        addedBy: addedBy,
        note: note ?? this.note,
        price: price ?? this.price,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'boughtBy': boughtBy,
        'bought': bought,
        'spaceOwner': spaceOwner.name,
        'quantity': quantity,
        'category': category,
        'addedBy': addedBy,
        'note': note,
        'price': price,
      };

  factory ShoppingItem.fromJson(Map<String, dynamic> j) => ShoppingItem(
        id: j['id'] as String,
        name: j['name'] as String,
        boughtBy: j['boughtBy'] as String?,
        bought: j['bought'] as bool? ?? false,
        spaceOwner: parseAppSpace(j['spaceOwner'], AppSpace.family),
        quantity: j['quantity'] as String? ?? '',
        category: j['category'] as String? ?? '',
        addedBy: j['addedBy'] as String? ?? '',
        note: j['note'] as String? ?? '',
        price: (j['price'] as num?)?.toInt() ?? 0,
      );
}

class ExpenseRecord {
  final String id;
  final String title;
  final int amount;
  final String category;
  final bool isShared;
  final bool isIncome;
  final String date;
  final String note;
  final String? familyId;
  final AppSpace spaceOwner;

  /// Family book: who paid (or put money in), '' = not noted.
  final String paidBy;

  const ExpenseRecord({
    required this.id,
    required this.title,
    required this.amount,
    required this.category,
    required this.isShared,
    this.isIncome = false,
    required this.date,
    this.note = '',
    this.familyId,
    this.paidBy = '',
    AppSpace? spaceOwner,
  }) : spaceOwner =
            spaceOwner ?? (isShared ? AppSpace.family : AppSpace.personal);

  ExpenseRecord copyWith({
    String? title,
    int? amount,
    String? category,
    bool? isShared,
    bool? isIncome,
    String? date,
    String? note,
    String? familyId,
    AppSpace? spaceOwner,
    String? paidBy,
  }) {
    final nextSpace = spaceOwner ??
        (isShared != null && this.spaceOwner != AppSpace.clan
            ? (isShared ? AppSpace.family : AppSpace.personal)
            : this.spaceOwner);
    final nextShared =
        nextSpace == AppSpace.clan ? false : (isShared ?? this.isShared);
    return ExpenseRecord(
      id: id,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      category: category ?? this.category,
      isShared: nextShared,
      isIncome: isIncome ?? this.isIncome,
      date: date ?? this.date,
      note: note ?? this.note,
      familyId: nextSpace == AppSpace.family
          ? (familyId ?? this.familyId ?? 'fam-100')
          : null,
      spaceOwner: nextSpace,
      paidBy: paidBy ?? this.paidBy,
    );
  }

  ExpenseRecord promoteToFamily(String targetFamilyId) => ExpenseRecord(
        id: id,
        title: title,
        amount: amount,
        category: category,
        isShared: true,
        isIncome: isIncome,
        date: date,
        note: note,
        familyId: targetFamilyId,
        spaceOwner: AppSpace.family,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'amount': amount,
        'category': category,
        'isShared': isShared,
        'isIncome': isIncome,
        'date': date,
        'note': note,
        'familyId': familyId,
        'spaceOwner': spaceOwner.name,
        if (paidBy.isNotEmpty) 'paidBy': paidBy,
      };

  factory ExpenseRecord.fromJson(Map<String, dynamic> j) {
    final shared = j['isShared'] as bool? ?? false;
    return ExpenseRecord(
      id: j['id'] as String,
      title: j['title'] as String,
      amount: (j['amount'] as num).toInt(),
      category: j['category'] as String,
      isShared: shared,
      isIncome: j['isIncome'] as bool? ?? false,
      date: j['date'] as String,
      note: j['note'] as String? ?? '',
      familyId: j['familyId'] as String?,
      paidBy: j['paidBy'] as String? ?? '',
      spaceOwner: parseAppSpace(
        j['spaceOwner'],
        shared ? AppSpace.family : AppSpace.personal,
      ),
    );
  }
}

class RecurringBill {
  final String id;
  final String title;
  final int estimatedAmount;
  final int dueDayOfMonth;
  final AppSpace spaceOwner;

  /// Seed data only: paid in the month the app starts.
  final bool _seedPaid;

  /// Month (yyyy-mm) last paid: "paid" holds only in that month, so
  /// every month starts unpaid again.
  final String paidMonth;

  /// What was really paid last time (bills vary month to month).
  final int lastPaidAmount;

  const RecurringBill({
    required this.id,
    required this.title,
    required this.estimatedAmount,
    required this.dueDayOfMonth,
    bool paidThisMonth = false,
    this.paidMonth = '',
    this.lastPaidAmount = 0,
    this.spaceOwner = AppSpace.family,
  }) : _seedPaid = paidThisMonth;

  static String monthKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}';

  bool paidIn(DateTime d) => paidMonth.isNotEmpty
      ? paidMonth == monthKey(d)
      : (_seedPaid && monthKey(d) == monthKey(hubNow()));
  bool get paidThisMonth => paidIn(hubNow());
  String get _storedPaidMonth =>
      paidMonth.isNotEmpty ? paidMonth : (_seedPaid ? monthKey(hubNow()) : '');

  RecurringBill copyWith({
    String? title,
    int? estimatedAmount,
    int? dueDayOfMonth,
    String? paidMonth,
    int? lastPaidAmount,
    AppSpace? spaceOwner,
  }) =>
      RecurringBill(
        id: id,
        title: title ?? this.title,
        estimatedAmount: estimatedAmount ?? this.estimatedAmount,
        dueDayOfMonth: dueDayOfMonth ?? this.dueDayOfMonth,
        paidMonth: paidMonth ?? _storedPaidMonth,
        lastPaidAmount: lastPaidAmount ?? this.lastPaidAmount,
        spaceOwner: spaceOwner ?? this.spaceOwner,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'estimatedAmount': estimatedAmount,
        'dueDayOfMonth': dueDayOfMonth,
        'paidMonth': _storedPaidMonth,
        if (lastPaidAmount > 0) 'lastPaidAmount': lastPaidAmount,
        'spaceOwner': spaceOwner.name,
      };

  // Older saves had a bare "paidThisMonth" that never reset: ignored.
  factory RecurringBill.fromJson(Map<String, dynamic> j) => RecurringBill(
        id: j['id'] as String,
        title: j['title'] as String,
        estimatedAmount: (j['estimatedAmount'] as num).toInt(),
        dueDayOfMonth: (j['dueDayOfMonth'] as num).toInt(),
        paidMonth: j['paidMonth'] as String? ?? '',
        lastPaidAmount: (j['lastPaidAmount'] as num?)?.toInt() ?? 0,
        spaceOwner: parseAppSpace(j['spaceOwner'], AppSpace.family),
      );
}

class ParsedQuickExpense {
  final int amount;
  final String description;
  final bool isFamily;
  final int daysAgo;

  const ParsedQuickExpense({
    required this.amount,
    required this.description,
    required this.isFamily,
    this.daysAgo = 0,
  });
}

class LoanRecord {
  final String id;
  final String title;
  final String lender;
  final int originalAmount;
  final int remainingAmount;
  final int monthlyPayment;
  final String dueDate;
  final String note;
  final AppSpace spaceOwner;

  /// Seed data only: installment paid in the month the app starts.
  final bool _seedPaid;

  /// Month (yyyy-mm) of the last installment: resets every month.
  final String paidMonth;

  /// 'borrow' (đi vay, trả góp) | 'lend' (cho vay, cho mượn).
  final String direction;

  /// Interest per year in %, 0 = none (vay người thân).
  final double interestRate;

  /// Day of the month the installment is due, 0 = not set.
  final int dueDay;

  /// Part of the installment paid in [paidMonth] that went to the principal
  /// (the rest was interest). Used to undo the installment exactly.
  final int paidPrincipal;

  const LoanRecord({
    required this.id,
    required this.title,
    required this.lender,
    this.originalAmount = 0,
    required this.remainingAmount,
    required this.monthlyPayment,
    required this.dueDate,
    this.note = '',
    bool paidThisMonth = false,
    this.paidMonth = '',
    this.direction = 'borrow',
    this.interestRate = 0,
    this.dueDay = 0,
    this.paidPrincipal = 0,
    this.spaceOwner = AppSpace.family,
  }) : _seedPaid = paidThisMonth;

  bool get isLend => direction == 'lend';
  bool get isSettled => remainingAmount <= 0;
  bool paidIn(DateTime d) => paidMonth.isNotEmpty
      ? paidMonth == RecurringBill.monthKey(d)
      : (_seedPaid &&
          RecurringBill.monthKey(d) == RecurringBill.monthKey(hubNow()));
  bool get paidThisMonth => paidIn(hubNow());
  String get _storedPaidMonth => paidMonth.isNotEmpty
      ? paidMonth
      : (_seedPaid ? RecurringBill.monthKey(hubNow()) : '');

  /// Installments left at the monthly amount.
  int get monthsLeft =>
      monthlyPayment <= 0 ? 0 : (remainingAmount / monthlyPayment).ceil();

  /// Interest of one month on what is left.
  int get monthInterest => (remainingAmount * interestRate / 100 / 12).round();

  /// How one installment of [payment] splits: interest first (on what is
  /// left), the rest off the principal, never more than what is left.
  ({int interest, int principal}) splitPayment(int payment) {
    final interest = monthInterest;
    if (payment <= interest) return (interest: payment, principal: 0);
    final principal = payment - interest;
    return (
      interest: interest,
      principal: principal < remainingAmount ? principal : remainingAmount,
    );
  }

  LoanRecord copyWith({
    String? title,
    String? lender,
    int? originalAmount,
    int? remainingAmount,
    int? monthlyPayment,
    String? dueDate,
    String? note,
    String? paidMonth,
    String? direction,
    double? interestRate,
    int? dueDay,
    int? paidPrincipal,
    AppSpace? spaceOwner,
  }) =>
      LoanRecord(
        id: id,
        title: title ?? this.title,
        lender: lender ?? this.lender,
        originalAmount: originalAmount ?? this.originalAmount,
        remainingAmount: remainingAmount ?? this.remainingAmount,
        monthlyPayment: monthlyPayment ?? this.monthlyPayment,
        dueDate: dueDate ?? this.dueDate,
        note: note ?? this.note,
        paidMonth: paidMonth ?? _storedPaidMonth,
        direction: direction ?? this.direction,
        interestRate: interestRate ?? this.interestRate,
        dueDay: dueDay ?? this.dueDay,
        paidPrincipal: paidPrincipal ?? this.paidPrincipal,
        spaceOwner: spaceOwner ?? this.spaceOwner,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'lender': lender,
        'originalAmount': originalAmount,
        'remainingAmount': remainingAmount,
        'monthlyPayment': monthlyPayment,
        'dueDate': dueDate,
        'note': note,
        'paidMonth': _storedPaidMonth,
        if (direction != 'borrow') 'direction': direction,
        if (interestRate > 0) 'interestRate': interestRate,
        if (dueDay > 0) 'dueDay': dueDay,
        if (paidPrincipal > 0) 'paidPrincipal': paidPrincipal,
        'spaceOwner': spaceOwner.name,
      };

  factory LoanRecord.fromJson(Map<String, dynamic> j) => LoanRecord(
        id: j['id'] as String,
        title: j['title'] as String,
        lender: j['lender'] as String,
        originalAmount: (j['originalAmount'] as num?)?.toInt() ?? 0,
        remainingAmount: (j['remainingAmount'] as num).toInt(),
        monthlyPayment: (j['monthlyPayment'] as num).toInt(),
        dueDate: j['dueDate'] as String,
        note: j['note'] as String? ?? '',
        paidMonth: j['paidMonth'] as String? ?? '',
        direction: j['direction'] as String? ?? 'borrow',
        interestRate: (j['interestRate'] as num?)?.toDouble() ?? 0,
        dueDay: (j['dueDay'] as num?)?.toInt() ?? 0,
        paidPrincipal: (j['paidPrincipal'] as num?)?.toInt() ?? 0,
        spaceOwner: parseAppSpace(j['spaceOwner'], AppSpace.family),
      );
}
