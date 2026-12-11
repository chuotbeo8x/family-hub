import '../l10n/app_locale.dart';

// DEC-008: clan fund by campaign with a ledger that is never wiped.
// A wrong entry is cancelled by a void entry that stays in the history.

/// How a campaign is shared out. Keys are saved; labels follow the app
/// language.
Map<String, String> get fundModeLabels => {
      'household': appL10n.clanFundModeHousehold,
      'dinh': appL10n.clanFundModeDinh,
      'free': appL10n.clanFundModeFree,
    };

class FundCampaign {
  final String id;
  final String title;

  /// Target in đồng; 0 = no target.
  final int goal;

  /// dd/mm/yyyy or ''.
  final String deadline;

  /// 'household' | 'dinh' | 'free'.
  final String mode;

  /// Amount per hộ / per đinh (0 for tuỳ tâm).
  final int perUnit;

  /// Outsiders see only "Tên – Đã đóng".
  final bool hideAmounts;
  final bool closed;
  final String createdAt;

  const FundCampaign({
    required this.id,
    required this.title,
    this.goal = 0,
    this.deadline = '',
    this.mode = 'free',
    this.perUnit = 0,
    this.hideAmounts = true,
    this.closed = false,
    this.createdAt = '',
  });

  String get modeLabel => fundModeLabels[mode] ?? appL10n.clanFundModeFree;

  FundCampaign copyWith({
    String? title,
    int? goal,
    String? deadline,
    String? mode,
    int? perUnit,
    bool? hideAmounts,
    bool? closed,
  }) =>
      FundCampaign(
        id: id,
        title: title ?? this.title,
        goal: goal ?? this.goal,
        deadline: deadline ?? this.deadline,
        mode: mode ?? this.mode,
        perUnit: perUnit ?? this.perUnit,
        hideAmounts: hideAmounts ?? this.hideAmounts,
        closed: closed ?? this.closed,
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'goal': goal,
        'deadline': deadline,
        'mode': mode,
        'perUnit': perUnit,
        'hideAmounts': hideAmounts,
        'closed': closed,
        'createdAt': createdAt,
      };

  factory FundCampaign.fromJson(Map<String, dynamic> j) => FundCampaign(
        id: j['id'] as String,
        title: j['title'] as String? ?? '',
        goal: (j['goal'] as num?)?.toInt() ?? 0,
        deadline: j['deadline'] as String? ?? '',
        mode: j['mode'] as String? ?? 'free',
        perUnit: (j['perUnit'] as num?)?.toInt() ?? 0,
        hideAmounts: j['hideAmounts'] as bool? ?? true,
        closed: j['closed'] as bool? ?? false,
        createdAt: j['createdAt'] as String? ?? '',
      );
}

/// One line of a campaign's ledger.
class FundEntry {
  final String id;
  final String campaignId;

  /// 'in' (đóng góp) | 'out' (chi) | 'void' (huỷ một bút toán).
  final String kind;
  final String personName;
  final String? personId;
  final int amount;

  /// Số hộ / số đinh this contribution covers.
  final int units;
  final String note;
  final String atIso;

  /// Contributions sent by transfer wait for the treasurer.
  final bool confirmed;
  final String confirmedBy;

  /// For 'void': the entry it cancels.
  final String? voidOf;

  /// Receipt photo for an expense.
  final String? receiptPath;
  final String recordedBy;

  const FundEntry({
    required this.id,
    required this.campaignId,
    required this.kind,
    required this.personName,
    this.personId,
    required this.amount,
    this.units = 0,
    this.note = '',
    required this.atIso,
    this.confirmed = true,
    this.confirmedBy = '',
    this.voidOf,
    this.receiptPath,
    this.recordedBy = '',
  });

  bool get isIn => kind == 'in';
  bool get isOut => kind == 'out';
  bool get isVoid => kind == 'void';

  DateTime get at => DateTime.tryParse(atIso) ?? DateTime(2000);

  FundEntry confirm(String by) => FundEntry(
        id: id,
        campaignId: campaignId,
        kind: kind,
        personName: personName,
        personId: personId,
        amount: amount,
        units: units,
        note: note,
        atIso: atIso,
        confirmed: true,
        confirmedBy: by,
        voidOf: voidOf,
        receiptPath: receiptPath,
        recordedBy: recordedBy,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'campaignId': campaignId,
        'kind': kind,
        'personName': personName,
        'personId': personId,
        'amount': amount,
        'units': units,
        'note': note,
        'atIso': atIso,
        'confirmed': confirmed,
        'confirmedBy': confirmedBy,
        'voidOf': voidOf,
        'receiptPath': receiptPath,
        'recordedBy': recordedBy,
      };

  factory FundEntry.fromJson(Map<String, dynamic> j) => FundEntry(
        id: j['id'] as String,
        campaignId: j['campaignId'] as String,
        kind: j['kind'] as String? ?? 'in',
        personName: j['personName'] as String? ?? '',
        personId: j['personId'] as String?,
        amount: (j['amount'] as num?)?.toInt() ?? 0,
        units: (j['units'] as num?)?.toInt() ?? 0,
        note: j['note'] as String? ?? '',
        atIso: j['atIso'] as String? ?? '',
        confirmed: j['confirmed'] as bool? ?? true,
        confirmedBy: j['confirmedBy'] as String? ?? '',
        voidOf: j['voidOf'] as String?,
        receiptPath: j['receiptPath'] as String?,
        recordedBy: j['recordedBy'] as String? ?? '',
      );
}

/// The treasurer's account for VietQR.
class FundAccount {
  final String bankBin;
  final String accountNo;
  final String accountName;

  const FundAccount({
    this.bankBin = '',
    this.accountNo = '',
    this.accountName = '',
  });

  bool get isSet => bankBin.isNotEmpty && accountNo.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {
        'bankBin': bankBin,
        'accountNo': accountNo,
        'accountName': accountName,
      };

  factory FundAccount.fromJson(Map<String, dynamic> j) => FundAccount(
        bankBin: j['bankBin'] as String? ?? '',
        accountNo: j['accountNo'] as String? ?? '',
        accountName: j['accountName'] as String? ?? '',
      );
}

/// Totals of one campaign, voids taken out.
class FundTotals {
  final int collected;
  final int spent;
  final int pending;
  final int contributors;

  const FundTotals({
    required this.collected,
    required this.spent,
    required this.pending,
    required this.contributors,
  });

  int get balance => collected - spent;
}
