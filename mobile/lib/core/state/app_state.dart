import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../auth/auth_service.dart' show AuthUser;
import '../media/cloud_media_service.dart';
import '../media/remote_image_fetcher.dart';
import '../media/media_compress_service.dart';
import '../media/media_local_cache.dart';
import '../media/media_refs.dart';
import '../media/media_upload_queue.dart';
import '../media/memory_storage_backend.dart';
import '../notifications/local_alarm_service.dart';
import '../platform/platform_capabilities.dart';
import '../security/pin_guard.dart';
import '../security/vault_crypto_service.dart';
import '../security/vault_key_storage.dart';
import '../services/location_weather_service.dart';
import '../storage/local_database.dart';
import '../l10n/app_locale.dart';
import '../sync/clan_permissions.dart';
import '../sync/cloud_member_info.dart';
import '../sync/genealogy_projection.dart';
import '../sync/sync_diff.dart' show mergeUndo;
import '../sync/sync_routes.dart';
import '../theme/seasonal_theme.dart';
import '../utils/hub_clock.dart';
import '../utils/kinship_resolver.dart';
import '../utils/lunar_calendar.dart';
import '../utils/money_format.dart';
import '../utils/vietnamese_utils.dart';
import '../../features/genealogy/data/branch_merge.dart';
import 'plan_templates.dart';
import '../../features/genealogy/data/genealogy_state.dart';
import 'care_models.dart';
import 'clan_fund_models.dart';
import 'extra_module_models.dart';
import 'identity_models.dart';
import 'kitchen_models.dart';
import 'tools_models.dart';
import 'inbox_models.dart';
import 'settings_models.dart';

export 'care_models.dart';
export 'clan_fund_models.dart';
export 'extra_module_models.dart';
export 'identity_models.dart';
export 'kitchen_models.dart';
export 'tools_models.dart';
export 'inbox_models.dart';
export 'plan_templates.dart';
export 'settings_models.dart';
export '../services/location_weather_service.dart';
export '../theme/seasonal_theme.dart';
export '../utils/kinship_resolver.dart';
export '../utils/vietnamese_utils.dart';

part 'demo_extras.dart';

AppSpace _parseSpace(dynamic raw, AppSpace fallback) {
  if (raw is String) {
    final lower = raw.toLowerCase();
    for (final s in AppSpace.values) {
      if (s.name == lower) return s;
    }
  }
  return fallback;
}

String spaceToOwnerCode(AppSpace space) {
  switch (space) {
    case AppSpace.personal:
      return 'PERSONAL';
    case AppSpace.family:
      return 'FAMILY';
    case AppSpace.clan:
      return 'CLAN';
  }
}

AppSpace ownerCodeToSpace(String code) {
  switch (code.toUpperCase()) {
    case 'PERSONAL':
      return AppSpace.personal;
    case 'CLAN':
      return AppSpace.clan;
    default:
      return AppSpace.family;
  }
}

/// One SOS press, kept on the senior's phone so family can review what
/// happened (DEC-029).
class SosLogEntry {
  final String atIso;
  final String summary;
  final bool isTest;
  const SosLogEntry({
    required this.atIso,
    required this.summary,
    this.isTest = false,
  });

  Map<String, dynamic> toJson() =>
      {'atIso': atIso, 'summary': summary, 'isTest': isTest};
  factory SosLogEntry.fromJson(Map<String, dynamic> j) => SosLogEntry(
        atIso: j['atIso'] as String? ?? hubNow().toIso8601String(),
        summary: j['summary'] as String? ?? '',
        isTest: j['isTest'] as bool? ?? false,
      );
}

class LoveMessage {
  final String id;
  final String sender;
  final String recipient;
  final String message;
  final String timestampLabel;

  const LoveMessage({
    required this.id,
    required this.sender,
    required this.recipient,
    required this.message,
    required this.timestampLabel,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'sender': sender,
        'recipient': recipient,
        'message': message,
        'timestampLabel': timestampLabel,
      };

  factory LoveMessage.fromJson(Map<String, dynamic> j) => LoveMessage(
        id: j['id'] as String,
        sender: j['sender'] as String,
        recipient: j['recipient'] as String,
        message: j['message'] as String,
        timestampLabel: j['timestampLabel'] as String,
      );
}

/// Words to show for a saved care tag. The tag itself stays Vietnamese
/// because it is saved and picks the tag colour.
String careTagLabel(String tag, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (tag) {
    'Hỏi thăm' => t.careTagCheckIn, // l10n-ignore: saved tag
    'Thời tiết' => t.careTagWeather, // l10n-ignore: saved tag
    'Sinh nhật' => t.careTagBirthday, // l10n-ignore: saved tag
    'Giỗ chạp' => t.careTagAnniversary, // l10n-ignore: saved tag
    'Ngày lễ' => t.careTagHoliday, // l10n-ignore: saved tag
    'Học tập' => t.careTagStudy, // l10n-ignore: saved tag
    'Sức khoẻ' => t.careTagHealth, // l10n-ignore: saved tag
    'Ở xa' => t.careTagFar, // l10n-ignore: saved tag
    'Gần quê' => t.careTagNearHome, // l10n-ignore: saved tag
    'Đã hỏi thăm' => t.careTagContacted, // l10n-ignore: saved tag
    _ => tag,
  };
}

class CareSuggestion {
  final String id;
  final String personId;
  final String personName;
  final String relation;
  final String phone;
  final String province;
  final String reason;
  final String suggestedMessage;
  final String contextTag;
  final int priorityScore;
  final double? distanceKm;
  final bool contacted;
  final String? lastContactedAt;
  final AppSpace spaceOwner;

  const CareSuggestion({
    required this.id,
    this.personId = '',
    required this.personName,
    this.relation = '',
    required this.phone,
    this.province = '',
    required this.reason,
    required this.suggestedMessage,
    this.contextTag = 'Hỏi thăm',
    this.priorityScore = 50,
    this.distanceKm,
    this.contacted = false,
    this.lastContactedAt,
    this.spaceOwner = AppSpace.family,
  });

  CareSuggestion copyWith({
    String? personId,
    String? personName,
    String? relation,
    String? phone,
    String? province,
    String? reason,
    String? suggestedMessage,
    String? contextTag,
    int? priorityScore,
    double? distanceKm,
    bool? contacted,
    String? lastContactedAt,
    AppSpace? spaceOwner,
  }) =>
      CareSuggestion(
        id: id,
        personId: personId ?? this.personId,
        personName: personName ?? this.personName,
        relation: relation ?? this.relation,
        phone: phone ?? this.phone,
        province: province ?? this.province,
        reason: reason ?? this.reason,
        suggestedMessage: suggestedMessage ?? this.suggestedMessage,
        contextTag: contextTag ?? this.contextTag,
        priorityScore: priorityScore ?? this.priorityScore,
        distanceKm: distanceKm ?? this.distanceKm,
        contacted: contacted ?? this.contacted,
        lastContactedAt: lastContactedAt ?? this.lastContactedAt,
        spaceOwner: spaceOwner ?? this.spaceOwner,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'personId': personId,
        'personName': personName,
        'relation': relation,
        'phone': phone,
        'province': province,
        'reason': reason,
        'suggestedMessage': suggestedMessage,
        'contextTag': contextTag,
        'priorityScore': priorityScore,
        'distanceKm': distanceKm,
        'contacted': contacted,
        'lastContactedAt': lastContactedAt,
        'spaceOwner': spaceOwner.name,
      };

  factory CareSuggestion.fromJson(Map<String, dynamic> j) => CareSuggestion(
        id: j['id'] as String,
        personId: j['personId'] as String? ?? '',
        personName: j['personName'] as String,
        relation: j['relation'] as String? ?? '',
        phone: j['phone'] as String? ?? '',
        province: j['province'] as String? ?? '',
        reason: j['reason'] as String,
        suggestedMessage: j['suggestedMessage'] as String,
        contextTag: j['contextTag'] as String? ?? 'Hỏi thăm',
        priorityScore: (j['priorityScore'] as num?)?.toInt() ?? 50,
        distanceKm: (j['distanceKm'] as num?)?.toDouble(),
        contacted: j['contacted'] as bool? ?? false,
        lastContactedAt: j['lastContactedAt'] as String?,
        spaceOwner: _parseSpace(j['spaceOwner'], AppSpace.family),
      );
}

class CalendarNavIntent {
  final DateTime? focusDate;
  final bool scrollToWeekSummary;
  final AppSpace? spaceFilter;
  final int nonce;

  const CalendarNavIntent({
    this.focusDate,
    this.scrollToWeekSummary = false,
    this.spaceFilter,
    required this.nonce,
  });
}

class MedicineDose {
  final int alarmId;
  final String title;
  final String timeLabel;
  final String dosage;
  final String memberName;

  /// Who this is for, as member ids from the picker (names are a fallback
  /// for items saved before ids were kept).
  final List<String> memberIds;

  /// Seed data only: taken today when the app starts.
  final bool _seedTaken;

  /// Day (yyyy-mm-dd) the dose was last taken: "taken" holds only for
  /// that day, so every morning it starts again.
  final String takenOn;
  final String? takenAtLabel;
  final String takenBy;
  final AppSpace spaceOwner;
  final bool alarmEnabled;
  final String mealTiming; // 'Trước ăn' | 'Sau ăn' | 'Trước khi ngủ' | 'Bất kỳ'
  final List<int> repeatDays; // 1=T2..7=CN, empty = Hằng ngày

  /// Doses of one medicine at several times share a group.
  final String groupId;

  /// dd/mm/yyyy, '' = no limit (a 7-day course ends by itself).
  final String startDate;
  final String endDate;

  /// Pills each time, taken off the count when ticked.
  final double pillsPerDose;

  const MedicineDose({
    required this.alarmId,
    required this.title,
    required this.timeLabel,
    required this.dosage,
    required this.memberName,
    bool taken = false,
    this.takenOn = '',
    this.takenAtLabel,
    this.takenBy = '',
    this.spaceOwner = AppSpace.family,
    this.alarmEnabled = true,
    this.mealTiming = 'Sau ăn',
    this.repeatDays = const [],
    this.memberIds = const [],
    this.groupId = '',
    this.startDate = '',
    this.endDate = '',
    this.pillsPerDose = 1,
  }) : _seedTaken = taken;

  static String dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Taken today (or on [on]).
  bool takenOnDay(DateTime on) =>
      takenOn.isNotEmpty ? takenOn == dayKey(on) : _seedTaken;

  bool get taken => takenOnDay(hubNow());

  String get groupKey => groupId.isEmpty ? 'a$alarmId' : groupId;

  /// Due on [day]: inside its course and on one of its weekdays.
  bool activeOn(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    DateTime? p(String s) {
      final parts = s.split('/');
      if (parts.length != 3) return null;
      final dd = int.tryParse(parts[0]),
          mm = int.tryParse(parts[1]),
          yy = int.tryParse(parts[2]);
      return dd == null || mm == null || yy == null
          ? null
          : DateTime(yy, mm, dd);
    }

    final st = p(startDate), en = p(endDate);
    if (st != null && d.isBefore(st)) return false;
    if (en != null && d.isAfter(en)) return false;
    return repeatDays.isEmpty || repeatDays.contains(d.weekday);
  }

  /// Minutes after midnight of [timeLabel].
  int get minuteOfDay {
    final parts = timeLabel.split(':');
    final h = int.tryParse(parts.first) ?? 8;
    final m = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    return h * 60 + m;
  }

  /// Sáng / Trưa / Chiều / Tối from the time.
  String get partOfDay {
    final m = minuteOfDay;
    if (m < 11 * 60) return 'Sáng';
    if (m < 14 * 60) return 'Trưa';
    if (m < 18 * 60) return 'Chiều';
    return 'Tối';
  }

  String get repeatLabel {
    if (repeatDays.isEmpty || repeatDays.length == 7) return 'Hằng ngày';
    const names = {
      1: 'T2',
      2: 'T3',
      3: 'T4',
      4: 'T5',
      5: 'T6',
      6: 'T7',
      7: 'CN'
    };
    final sorted = List<int>.from(repeatDays)..sort();
    return sorted.map((d) => names[d] ?? 'T$d').join(', ');
  }

  String get scheduleSummary => '$timeLabel • $repeatLabel • $mealTiming';

  /// The day it was taken, seed flag turned into today's date.
  String get _storedTakenOn =>
      takenOn.isNotEmpty ? takenOn : (_seedTaken ? dayKey(hubNow()) : '');

  MedicineDose copyWith({
    String? title,
    String? timeLabel,
    String? dosage,
    String? memberName,
    bool? taken,
    String? takenAtLabel,
    bool clearTakenAt = false,
    String? takenOn,
    String? takenBy,
    AppSpace? spaceOwner,
    bool? alarmEnabled,
    String? mealTiming,
    List<int>? repeatDays,
    List<String>? memberIds,
    String? groupId,
    String? startDate,
    String? endDate,
    double? pillsPerDose,
  }) =>
      MedicineDose(
        memberIds: memberIds ?? this.memberIds,
        groupId: groupId ?? this.groupId,
        startDate: startDate ?? this.startDate,
        endDate: endDate ?? this.endDate,
        pillsPerDose: pillsPerDose ?? this.pillsPerDose,
        takenOn: takenOn ??
            (taken == null ? _storedTakenOn : (taken ? dayKey(hubNow()) : '')),
        takenBy: takenBy ?? this.takenBy,
        alarmId: alarmId,
        title: title ?? this.title,
        timeLabel: timeLabel ?? this.timeLabel,
        dosage: dosage ?? this.dosage,
        memberName: memberName ?? this.memberName,
        takenAtLabel: clearTakenAt ? null : (takenAtLabel ?? this.takenAtLabel),
        spaceOwner: spaceOwner ?? this.spaceOwner,
        alarmEnabled: alarmEnabled ?? this.alarmEnabled,
        mealTiming: mealTiming ?? this.mealTiming,
        repeatDays: repeatDays ?? this.repeatDays,
      );

  Map<String, dynamic> toJson() => {
        'memberIds': memberIds,
        'alarmId': alarmId,
        'title': title,
        'timeLabel': timeLabel,
        'dosage': dosage,
        'memberName': memberName,
        'takenOn': _storedTakenOn,
        'takenAtLabel': takenAtLabel,
        if (takenBy.isNotEmpty) 'takenBy': takenBy,
        if (groupId.isNotEmpty) 'groupId': groupId,
        if (startDate.isNotEmpty) 'startDate': startDate,
        if (endDate.isNotEmpty) 'endDate': endDate,
        if (pillsPerDose != 1) 'pillsPerDose': pillsPerDose,
        'spaceOwner': spaceOwner.name,
        'alarmEnabled': alarmEnabled,
        'mealTiming': mealTiming,
        'repeatDays': repeatDays,
      };

  factory MedicineDose.fromJson(Map<String, dynamic> j) => MedicineDose(
        memberIds: (j['memberIds'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        alarmId: (j['alarmId'] as num).toInt(),
        title: j['title'] as String,
        timeLabel: j['timeLabel'] as String,
        dosage: j['dosage'] as String,
        memberName: j['memberName'] as String,
        // Older saves kept a bare "taken" flag that never reset: ignored.
        takenOn: j['takenOn'] as String? ?? '',
        takenAtLabel: j['takenAtLabel'] as String?,
        takenBy: j['takenBy'] as String? ?? '',
        groupId: j['groupId'] as String? ?? '',
        startDate: j['startDate'] as String? ?? '',
        endDate: j['endDate'] as String? ?? '',
        pillsPerDose: (j['pillsPerDose'] as num?)?.toDouble() ?? 1,
        spaceOwner: _parseSpace(j['spaceOwner'], AppSpace.family),
        alarmEnabled: j['alarmEnabled'] as bool? ?? true,
        mealTiming: j['mealTiming'] as String? ?? 'Sau ăn',
        repeatDays: (j['repeatDays'] as List<dynamic>?)
                ?.map((e) => (e as num).toInt())
                .toList() ??
            const [],
      );
}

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
        spaceOwner: _parseSpace(j['spaceOwner'], AppSpace.family),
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
    final nextShared = isShared ?? this.isShared;
    final nextSpace = spaceOwner ??
        (isShared != null
            ? (nextShared ? AppSpace.family : AppSpace.personal)
            : this.spaceOwner);
    return ExpenseRecord(
      id: id,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      category: category ?? this.category,
      isShared: nextShared,
      isIncome: isIncome ?? this.isIncome,
      date: date ?? this.date,
      note: note ?? this.note,
      familyId: familyId ?? this.familyId,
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
      spaceOwner: _parseSpace(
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

  bool paidIn(DateTime d) =>
      paidMonth.isNotEmpty ? paidMonth == monthKey(d) : _seedPaid;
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
        spaceOwner: _parseSpace(j['spaceOwner'], AppSpace.family),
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
  bool paidIn(DateTime d) =>
      paidMonth.isNotEmpty ? paidMonth == RecurringBill.monthKey(d) : _seedPaid;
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
        spaceOwner: _parseSpace(j['spaceOwner'], AppSpace.family),
      );
}

class VaultDocument {
  final String id;
  final String title;
  final String type;
  final String encryptedSize;
  final String updatedAt;
  final String spaceOwner; // 'FAMILY' | 'PERSONAL'
  final String note;
  final String? encryptedFilePath;
  final String? ivBase64;

  /// dd/mm/yyyy when the paper expires (DEC-014), '' when it does not.
  final String expiryDate;

  /// Whose paper it is ("Giấy tờ của bà").
  final String ownerName;

  /// Number of the paper (CCCD, sổ BHYT…), shown hidden, copied on tap.
  final String docNumber;

  /// More pages after the first photo (back side, other pages), each
  /// encrypted with its own IV.
  final List<String> pagePaths;
  final List<String> pageIvs;
  final String updatedAtIso;

  const VaultDocument({
    required this.id,
    required this.title,
    required this.type,
    required this.encryptedSize,
    required this.updatedAt,
    this.spaceOwner = 'FAMILY',
    this.note = '',
    this.encryptedFilePath,
    this.ivBase64,
    this.expiryDate = '',
    this.ownerName = '',
    this.docNumber = '',
    this.pagePaths = const [],
    this.pageIvs = const [],
    this.updatedAtIso = '',
  });

  int get pageCount => (hasEncryptedAttachment ? 1 : 0) + pagePaths.length;

  /// "0012••••3456": the number with the middle hidden.
  String get maskedNumber {
    final n = docNumber.replaceAll(' ', '');
    if (n.length <= 6) return '••••';
    return '${n.substring(0, 4)}${'•' * (n.length - 8).clamp(2, 8)}${n.substring(n.length - 4)}';
  }

  bool get hasEncryptedAttachment =>
      encryptedFilePath != null &&
      encryptedFilePath!.isNotEmpty &&
      ivBase64 != null &&
      ivBase64!.isNotEmpty;

  VaultDocument copyWith({
    String? title,
    String? type,
    String? encryptedSize,
    String? updatedAt,
    String? spaceOwner,
    String? note,
    String? encryptedFilePath,
    String? ivBase64,
    String? expiryDate,
    String? ownerName,
    String? docNumber,
    List<String>? pagePaths,
    List<String>? pageIvs,
    String? updatedAtIso,
    bool clearPhotos = false,
  }) =>
      VaultDocument(
        ownerName: ownerName ?? this.ownerName,
        docNumber: docNumber ?? this.docNumber,
        pagePaths: clearPhotos ? const [] : (pagePaths ?? this.pagePaths),
        pageIvs: clearPhotos ? const [] : (pageIvs ?? this.pageIvs),
        id: id,
        title: title ?? this.title,
        type: type ?? this.type,
        encryptedSize: encryptedSize ?? this.encryptedSize,
        updatedAt: updatedAt ?? this.updatedAt,
        spaceOwner: spaceOwner ?? this.spaceOwner,
        note: note ?? this.note,
        encryptedFilePath:
            clearPhotos ? null : (encryptedFilePath ?? this.encryptedFilePath),
        ivBase64: clearPhotos ? null : (ivBase64 ?? this.ivBase64),
        expiryDate: expiryDate ?? this.expiryDate,
        updatedAtIso: updatedAtIso ?? this.updatedAtIso,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'type': type,
        'expiryDate': expiryDate,
        'encryptedSize': encryptedSize,
        'updatedAt': updatedAt,
        'spaceOwner': spaceOwner,
        'note': note,
        'encryptedFilePath': encryptedFilePath,
        'ivBase64': ivBase64,
        if (ownerName.isNotEmpty) 'ownerName': ownerName,
        if (docNumber.isNotEmpty) 'docNumber': docNumber,
        if (pagePaths.isNotEmpty) 'pagePaths': pagePaths,
        if (pageIvs.isNotEmpty) 'pageIvs': pageIvs,
        if (updatedAtIso.isNotEmpty) 'updatedAtIso': updatedAtIso,
      };

  factory VaultDocument.fromJson(Map<String, dynamic> j) => VaultDocument(
        id: j['id'] as String,
        title: j['title'] as String,
        type: j['type'] as String,
        encryptedSize: j['encryptedSize'] as String,
        updatedAt: j['updatedAt'] as String,
        spaceOwner: j['spaceOwner'] as String? ?? 'FAMILY',
        note: j['note'] as String? ?? '',
        encryptedFilePath: j['encryptedFilePath'] as String?,
        ivBase64: j['ivBase64'] as String?,
        expiryDate: j['expiryDate'] as String? ?? '',
        ownerName: j['ownerName'] as String? ?? '',
        docNumber: j['docNumber'] as String? ?? '',
        pagePaths: (j['pagePaths'] as List<dynamic>? ?? const [])
            .map((e) => '$e')
            .toList(),
        pageIvs: (j['pageIvs'] as List<dynamic>? ?? const [])
            .map((e) => '$e')
            .toList(),
        updatedAtIso: j['updatedAtIso'] as String? ?? '',
      );
}

class VaultAuditEntry {
  final String timestamp;
  final String action;

  const VaultAuditEntry({required this.timestamp, required this.action});

  Map<String, dynamic> toJson() => {'timestamp': timestamp, 'action': action};

  factory VaultAuditEntry.fromJson(Map<String, dynamic> j) => VaultAuditEntry(
        timestamp: j['timestamp'] as String,
        action: j['action'] as String,
      );
}

class EmergencyBreakGlassGrant {
  final String grantedToName;
  final String grantedToRelation;
  final bool active;
  final DateTime expiresAt;

  const EmergencyBreakGlassGrant({
    required this.grantedToName,
    required this.grantedToRelation,
    required this.active,
    required this.expiresAt,
  });

  bool isValidAt(DateTime now) => active && expiresAt.isAfter(now);

  Map<String, dynamic> toJson() => {
        'grantedToName': grantedToName,
        'grantedToRelation': grantedToRelation,
        'active': active,
        'expiresAt': expiresAt.toIso8601String(),
      };

  factory EmergencyBreakGlassGrant.fromJson(Map<String, dynamic> j) =>
      EmergencyBreakGlassGrant(
        grantedToName: j['grantedToName'] as String,
        grantedToRelation: j['grantedToRelation'] as String,
        active: j['active'] as bool? ?? false,
        expiresAt:
            DateTime.tryParse(j['expiresAt'] as String? ?? '') ?? hubNow(),
      );
}

class VehicleRecord {
  final String id;
  final String name;
  final String plate;
  final String driver;
  final int odometerKm;

  /// dd/mm/yyyy or '' (motorbikes and e-bikes need none).
  final String inspectionDue;
  final String insuranceDue;
  final String maintenanceNote;
  final bool inspectionBooked;
  final AppSpace spaceOwner;

  /// See [vehicleKinds]: car, ecar, moto, emoto, ebike.
  final String kind;
  final String? driverId;

  /// Car road-maintenance fee (phí đường bộ), dd/mm/yyyy or ''.
  final String roadFeeDue;

  /// Monthly battery rent in đ; 0 = the battery is owned.
  final int batteryRent;

  /// Day of the month the rent is due (1-28).
  final int batteryRentDay;

  /// 'yyyy-mm' of the last month paid.
  final String batteryRentPaidMonth;

  /// Owned battery warranty: until a date and/or a km reading.
  final String batteryWarrantyUntil;
  final int batteryWarrantyKm;

  /// Battery health in % (0 = not recorded) and when it was read.
  final int batteryHealth;
  final String batteryCheckedDate;

  const VehicleRecord({
    required this.id,
    required this.name,
    required this.plate,
    required this.driver,
    required this.odometerKm,
    required this.inspectionDue,
    required this.insuranceDue,
    this.maintenanceNote = '',
    this.inspectionBooked = false,
    this.spaceOwner = AppSpace.family,
    this.kind = 'car',
    this.driverId,
    this.roadFeeDue = '',
    this.batteryRent = 0,
    this.batteryRentDay = 1,
    this.batteryRentPaidMonth = '',
    this.batteryWarrantyUntil = '',
    this.batteryWarrantyKm = 0,
    this.batteryHealth = 0,
    this.batteryCheckedDate = '',
  });

  VehicleKind get kindInfo => vehicleKindOf(kind);
  bool get isElectric => kindInfo.electric;
  bool get rentsBattery => isElectric && batteryRent > 0;

  VehicleRecord copyWith({
    String? name,
    String? plate,
    String? driver,
    int? odometerKm,
    String? inspectionDue,
    String? insuranceDue,
    String? maintenanceNote,
    bool? inspectionBooked,
    AppSpace? spaceOwner,
    String? kind,
    String? driverId,
    String? roadFeeDue,
    int? batteryRent,
    int? batteryRentDay,
    String? batteryRentPaidMonth,
    String? batteryWarrantyUntil,
    int? batteryWarrantyKm,
    int? batteryHealth,
    String? batteryCheckedDate,
  }) =>
      VehicleRecord(
        id: id,
        name: name ?? this.name,
        plate: plate ?? this.plate,
        driver: driver ?? this.driver,
        odometerKm: odometerKm ?? this.odometerKm,
        inspectionDue: inspectionDue ?? this.inspectionDue,
        insuranceDue: insuranceDue ?? this.insuranceDue,
        maintenanceNote: maintenanceNote ?? this.maintenanceNote,
        inspectionBooked: inspectionBooked ?? this.inspectionBooked,
        spaceOwner: spaceOwner ?? this.spaceOwner,
        kind: kind ?? this.kind,
        driverId: driverId ?? this.driverId,
        roadFeeDue: roadFeeDue ?? this.roadFeeDue,
        batteryRent: batteryRent ?? this.batteryRent,
        batteryRentDay: batteryRentDay ?? this.batteryRentDay,
        batteryRentPaidMonth: batteryRentPaidMonth ?? this.batteryRentPaidMonth,
        batteryWarrantyUntil: batteryWarrantyUntil ?? this.batteryWarrantyUntil,
        batteryWarrantyKm: batteryWarrantyKm ?? this.batteryWarrantyKm,
        batteryHealth: batteryHealth ?? this.batteryHealth,
        batteryCheckedDate: batteryCheckedDate ?? this.batteryCheckedDate,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'plate': plate,
        'driver': driver,
        'odometerKm': odometerKm,
        'inspectionDue': inspectionDue,
        'insuranceDue': insuranceDue,
        'maintenanceNote': maintenanceNote,
        'inspectionBooked': inspectionBooked,
        'spaceOwner': spaceOwner.name,
        'kind': kind,
        'driverId': driverId,
        'roadFeeDue': roadFeeDue,
        'batteryRent': batteryRent,
        'batteryRentDay': batteryRentDay,
        'batteryRentPaidMonth': batteryRentPaidMonth,
        'batteryWarrantyUntil': batteryWarrantyUntil,
        'batteryWarrantyKm': batteryWarrantyKm,
        'batteryHealth': batteryHealth,
        'batteryCheckedDate': batteryCheckedDate,
      };

  factory VehicleRecord.fromJson(Map<String, dynamic> j) {
    final insp = j['inspectionDue'] as String? ?? '';
    return VehicleRecord(
      id: j['id'] as String,
      name: j['name'] as String? ?? '',
      plate: j['plate'] as String? ?? '',
      driver: j['driver'] as String? ?? '',
      odometerKm: (j['odometerKm'] as num?)?.toInt() ?? 0,
      // Older saves wrote "Không bắt buộc" for motorbikes.
      inspectionDue: insp.contains('Không') ? '' : insp,
      insuranceDue: j['insuranceDue'] as String? ?? '',
      maintenanceNote: j['maintenanceNote'] as String? ?? '',
      inspectionBooked: j['inspectionBooked'] as bool? ?? false,
      spaceOwner: _parseSpace(j['spaceOwner'], AppSpace.family),
      kind: j['kind'] as String? ?? (insp.contains('Không') ? 'moto' : 'car'),
      driverId: j['driverId'] as String?,
      roadFeeDue: j['roadFeeDue'] as String? ?? '',
      batteryRent: (j['batteryRent'] as num?)?.toInt() ?? 0,
      batteryRentDay: (j['batteryRentDay'] as num?)?.toInt() ?? 1,
      batteryRentPaidMonth: j['batteryRentPaidMonth'] as String? ?? '',
      batteryWarrantyUntil: j['batteryWarrantyUntil'] as String? ?? '',
      batteryWarrantyKm: (j['batteryWarrantyKm'] as num?)?.toInt() ?? 0,
      batteryHealth: (j['batteryHealth'] as num?)?.toInt() ?? 0,
      batteryCheckedDate: j['batteryCheckedDate'] as String? ?? '',
    );
  }
}

class VaccineShot {
  final String id;
  final String memberName;

  /// Who this is for, as member ids from the picker (names are a fallback
  /// for items saved before ids were kept).
  final List<String> memberIds;
  final String name;
  final String scheduledDate;
  final String clinicNote;
  final bool completed;
  final AppSpace spaceOwner;

  const VaccineShot({
    required this.id,
    this.memberName = 'Bé Bắp (18T)',
    required this.name,
    required this.scheduledDate,
    this.clinicNote = '',
    this.completed = false,
    this.spaceOwner = AppSpace.family,
    this.memberIds = const [],
  });

  VaccineShot copyWith({
    String? memberName,
    String? name,
    String? scheduledDate,
    String? clinicNote,
    bool? completed,
    AppSpace? spaceOwner,
    List<String>? memberIds,
  }) =>
      VaccineShot(
        memberIds: memberIds ?? this.memberIds,
        id: id,
        memberName: memberName ?? this.memberName,
        name: name ?? this.name,
        scheduledDate: scheduledDate ?? this.scheduledDate,
        clinicNote: clinicNote ?? this.clinicNote,
        completed: completed ?? this.completed,
        spaceOwner: spaceOwner ?? this.spaceOwner,
      );

  Map<String, dynamic> toJson() => {
        'memberIds': memberIds,
        'id': id,
        'memberName': memberName,
        'name': name,
        'scheduledDate': scheduledDate,
        'clinicNote': clinicNote,
        'completed': completed,
        'spaceOwner': spaceOwner.name,
      };

  factory VaccineShot.fromJson(Map<String, dynamic> j) => VaccineShot(
        memberIds: (j['memberIds'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        id: j['id'] as String,
        memberName: j['memberName'] as String? ?? 'Bé Bắp (18T)',
        name: j['name'] as String,
        scheduledDate: j['scheduledDate'] as String,
        clinicNote: j['clinicNote'] as String? ?? '',
        completed: j['completed'] as bool? ?? false,
        spaceOwner: _parseSpace(j['spaceOwner'], AppSpace.family),
      );
}

class ExamSchedule {
  final String id;
  final String studentName;

  /// Who this is for, as member ids from the picker (names are a fallback
  /// for items saved before ids were kept).
  final List<String> memberIds;
  final String title;
  final String examDate;
  final String notes;
  final AppSpace spaceOwner;

  /// "07:30" or ''.
  final String time;
  final String subject;

  /// Score or comment once the exam is over ('' = not entered).
  final String result;

  const ExamSchedule({
    required this.id,
    required this.studentName,
    required this.title,
    required this.examDate,
    this.notes = '',
    this.spaceOwner = AppSpace.family,
    this.memberIds = const [],
    this.time = '',
    this.subject = '',
    this.result = '',
  });

  ExamSchedule copyWith({
    String? studentName,
    String? title,
    String? examDate,
    String? notes,
    AppSpace? spaceOwner,
    List<String>? memberIds,
    String? time,
    String? subject,
    String? result,
  }) =>
      ExamSchedule(
        memberIds: memberIds ?? this.memberIds,
        id: id,
        studentName: studentName ?? this.studentName,
        title: title ?? this.title,
        examDate: examDate ?? this.examDate,
        notes: notes ?? this.notes,
        spaceOwner: spaceOwner ?? this.spaceOwner,
        time: time ?? this.time,
        subject: subject ?? this.subject,
        result: result ?? this.result,
      );

  Map<String, dynamic> toJson() => {
        'memberIds': memberIds,
        'id': id,
        'studentName': studentName,
        'title': title,
        'examDate': examDate,
        'notes': notes,
        'spaceOwner': spaceOwner.name,
        'time': time,
        'subject': subject,
        'result': result,
      };

  factory ExamSchedule.fromJson(Map<String, dynamic> j) => ExamSchedule(
        memberIds: (j['memberIds'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        id: j['id'] as String,
        studentName: j['studentName'] as String? ?? '',
        title: j['title'] as String? ?? '',
        examDate: j['examDate'] as String? ?? '',
        notes: j['notes'] as String? ?? '',
        spaceOwner: _parseSpace(j['spaceOwner'], AppSpace.family),
        time: j['time'] as String? ?? '',
        subject: j['subject'] as String? ?? '',
        result: j['result'] as String? ?? '',
      );
}

/// QR text a phone camera reads to join a Wi-Fi network.
String wifiQrPayload(String ssid, String password, {String security = 'WPA'}) {
  String esc(String v) =>
      v.replaceAllMapped(RegExp(r'([\\;,:"])'), (m) => '\\${m[1]}');
  final t = security == 'nopass' ? 'nopass' : security;
  return 'WIFI:T:$t;S:${esc(ssid)};${t == 'nopass' ? '' : 'P:${esc(password)};'};';
}

class SharedNote {
  final String id;
  final String title;
  final String content;
  final String updatedBy;
  final String spaceOwner; // 'FAMILY' | 'PERSONAL' | 'CLAN'
  final bool pinned;
  final bool isSensitive;

  /// A Wi-Fi network: name, password and 'WPA' | 'WEP' | 'nopass'.
  final String wifiSsid;
  final String wifiPassword;
  final String wifiSecurity;

  bool get isWifi => wifiSsid.trim().isNotEmpty;

  /// When it was last saved (ISO), '' for old notes.
  final String updatedAtIso;

  const SharedNote({
    required this.id,
    required this.title,
    required this.content,
    required this.updatedBy,
    this.spaceOwner = 'FAMILY',
    this.pinned = false,
    this.isSensitive = false,
    this.wifiSsid = '',
    this.wifiPassword = '',
    this.wifiSecurity = 'WPA',
    this.updatedAtIso = '',
  });

  SharedNote copyWith({
    String? title,
    String? content,
    String? updatedBy,
    String? spaceOwner,
    bool? pinned,
    bool? isSensitive,
    String? wifiSsid,
    String? wifiPassword,
    String? wifiSecurity,
    String? updatedAtIso,
  }) =>
      SharedNote(
        id: id,
        title: title ?? this.title,
        content: content ?? this.content,
        updatedBy: updatedBy ?? this.updatedBy,
        spaceOwner: spaceOwner ?? this.spaceOwner,
        pinned: pinned ?? this.pinned,
        isSensitive: isSensitive ?? this.isSensitive,
        wifiSsid: wifiSsid ?? this.wifiSsid,
        wifiPassword: wifiPassword ?? this.wifiPassword,
        wifiSecurity: wifiSecurity ?? this.wifiSecurity,
        updatedAtIso: updatedAtIso ?? this.updatedAtIso,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'content': content,
        'updatedBy': updatedBy,
        'updatedAtIso': updatedAtIso,
        'spaceOwner': spaceOwner,
        'pinned': pinned,
        'isSensitive': isSensitive,
        'wifiSsid': wifiSsid,
        'wifiPassword': wifiPassword,
        'wifiSecurity': wifiSecurity,
      };

  factory SharedNote.fromJson(Map<String, dynamic> j) => SharedNote(
        id: j['id'] as String,
        title: j['title'] as String,
        content: j['content'] as String,
        updatedBy: j['updatedBy'] as String,
        spaceOwner: j['spaceOwner'] as String? ?? 'FAMILY',
        pinned: j['pinned'] as bool? ?? false,
        isSensitive: j['isSensitive'] as bool? ?? false,
        wifiSsid: j['wifiSsid'] as String? ?? '',
        wifiPassword: j['wifiPassword'] as String? ?? '',
        wifiSecurity: j['wifiSecurity'] as String? ?? 'WPA',
        updatedAtIso: j['updatedAtIso'] as String? ?? '',
      );
}

/// Why a Wi-Fi password would not work, or null: WPA needs 8 to 63
/// characters, WEP 5 or 13 (or 10/26 hex digits).
String? wifiPasswordProblem(String password, String security, [AppLocalizations? l10n]) {
  if (security == 'nopass') return null;
  final t = l10n ?? appL10n;
  final n = password.length;
  if (n == 0) return t.notebookWifiPasswordEmpty;
  if (security == 'WEP') {
    return const {5, 10, 13, 26}.contains(n) ? null : t.notebookWifiWepLength;
  }
  if (n < 8 || n > 63) return t.notebookWifiWpaLength;
  return null;
}

class CustomCalendarEvent {
  final String id;
  final String title;
  final SolarDate solarDate;
  final String lunarLabel;
  final bool isClanAnniversary;
  final String branch;
  final String note;
  final bool isEditable;
  final AppSpace spaceOwner;

  /// Picked on the lunar calendar (day/month kept as chosen).
  final int? lunarDay;
  final int? lunarMonth;
  final bool lunarLeap;

  /// Comes back every year on the same lunar day (giỗ, mừng thọ…).
  final bool repeatYearlyLunar;

  /// Comes back every year on the same solar day (sinh nhật, ngày cưới).
  final bool repeatYearlySolar;

  /// 'HH:mm' or '' (all day).
  final String startTime;
  final String endTime;
  final String place;

  /// Last day of a multi-day event (null: one day).
  final SolarDate? endDate;

  /// Minutes before the start to remind (null: no reminder). All-day
  /// events count from 08:00.
  final int? remindBefore;

  /// Who takes part (member ids and names).
  final List<String> attendeeIds;
  final List<String> attendeeNames;

  const CustomCalendarEvent({
    required this.id,
    required this.title,
    required this.solarDate,
    required this.lunarLabel,
    this.isClanAnniversary = false,
    this.branch = 'Gia Đình',
    this.note = '',
    this.isEditable = true,
    AppSpace? spaceOwner,
    this.lunarDay,
    this.lunarMonth,
    this.lunarLeap = false,
    this.repeatYearlyLunar = false,
    this.repeatYearlySolar = false,
    this.startTime = '',
    this.endTime = '',
    this.place = '',
    this.endDate,
    this.remindBefore,
    this.attendeeIds = const [],
    this.attendeeNames = const [],
  }) : spaceOwner =
            spaceOwner ?? (isClanAnniversary ? AppSpace.clan : AppSpace.family);

  bool get isLunarYearly =>
      repeatYearlyLunar && lunarDay != null && lunarMonth != null;

  /// "08:00–10:30", "08:00" or '' (cả ngày).
  String get timeLabel => startTime.isEmpty
      ? ''
      : (endTime.isEmpty ? startTime : '$startTime–$endTime');

  /// Whether the event falls on [date] (yearly lunar events every year
  /// from their first year on).
  bool occursOn(SolarDate date) {
    final d = date.toDateTime();
    final start = solarDate.toDateTime();
    if (repeatYearlySolar && !isLunarYearly) {
      if (d.isBefore(start)) return false;
      // 29/02 falls on 28/02 in other years.
      final day = solarDate.month == 2 &&
              solarDate.day == 29 &&
              DateTime(d.year, 3, 0).day == 28
          ? 28
          : solarDate.day;
      return d.month == solarDate.month && d.day == day;
    }
    if (!isLunarYearly) {
      if (endDate != null) {
        final end = endDate!.toDateTime();
        return !d.isBefore(start) && !d.isAfter(end);
      }
      return solarDate == date;
    }
    if (date.toDateTime().isBefore(solarDate.toDateTime())) return false;
    final lunarYear = VietnameseLunarCalendar.solarToLunar(date).year;
    final s = lunarToSolarSafe(LunarDate(
      day: lunarDay!,
      month: lunarMonth!,
      year: lunarYear,
      leap: lunarLeap && lunarYearHasLeapMonth(lunarYear, lunarMonth!),
    ));
    return s == date;
  }

  /// Label for one occurrence: "10/10 âm lịch" for yearly lunar events.
  String lunarLabelOn(SolarDate date) => isLunarYearly
      ? '$lunarDay/$lunarMonth${lunarLeap ? ' nhuận' : ''} âm lịch'
      : lunarLabel;

  CustomCalendarEvent copyWith({
    String? title,
    SolarDate? solarDate,
    String? lunarLabel,
    bool? isClanAnniversary,
    String? branch,
    String? note,
    AppSpace? spaceOwner,
    int? lunarDay,
    int? lunarMonth,
    bool? lunarLeap,
    bool? repeatYearlyLunar,
    bool clearLunar = false,
    bool? repeatYearlySolar,
    String? startTime,
    String? endTime,
    String? place,
    SolarDate? endDate,
    bool clearEndDate = false,
    int? remindBefore,
    bool clearRemind = false,
    List<String>? attendeeIds,
    List<String>? attendeeNames,
  }) =>
      CustomCalendarEvent(
        repeatYearlySolar: repeatYearlySolar ?? this.repeatYearlySolar,
        startTime: startTime ?? this.startTime,
        endTime: endTime ?? this.endTime,
        place: place ?? this.place,
        endDate: clearEndDate ? null : (endDate ?? this.endDate),
        remindBefore: clearRemind ? null : (remindBefore ?? this.remindBefore),
        attendeeIds: attendeeIds ?? this.attendeeIds,
        attendeeNames: attendeeNames ?? this.attendeeNames,
        id: id,
        title: title ?? this.title,
        solarDate: solarDate ?? this.solarDate,
        lunarLabel: lunarLabel ?? this.lunarLabel,
        isClanAnniversary: isClanAnniversary ?? this.isClanAnniversary,
        branch: branch ?? this.branch,
        note: note ?? this.note,
        isEditable: isEditable,
        spaceOwner: spaceOwner ?? this.spaceOwner,
        lunarDay: clearLunar ? null : (lunarDay ?? this.lunarDay),
        lunarMonth: clearLunar ? null : (lunarMonth ?? this.lunarMonth),
        lunarLeap: clearLunar ? false : (lunarLeap ?? this.lunarLeap),
        repeatYearlyLunar: repeatYearlyLunar ?? this.repeatYearlyLunar,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'day': solarDate.day,
        'month': solarDate.month,
        'year': solarDate.year,
        'lunarLabel': lunarLabel,
        'isClanAnniversary': isClanAnniversary,
        'branch': branch,
        'note': note,
        'spaceOwner': spaceOwner.name,
        if (lunarDay != null) 'lunarDay': lunarDay,
        if (lunarMonth != null) 'lunarMonth': lunarMonth,
        if (lunarLeap) 'lunarLeap': true,
        if (repeatYearlyLunar) 'repeatYearlyLunar': true,
        if (repeatYearlySolar) 'repeatYearlySolar': true,
        if (startTime.isNotEmpty) 'startTime': startTime,
        if (endTime.isNotEmpty) 'endTime': endTime,
        if (place.isNotEmpty) 'place': place,
        if (endDate != null)
          'endDate': '${endDate!.day}/${endDate!.month}/${endDate!.year}',
        if (remindBefore != null) 'remindBefore': remindBefore,
        if (attendeeIds.isNotEmpty) 'attendeeIds': attendeeIds,
        if (attendeeNames.isNotEmpty) 'attendeeNames': attendeeNames,
      };

  factory CustomCalendarEvent.fromJson(Map<String, dynamic> j) {
    final isClan = j['isClanAnniversary'] as bool? ?? false;
    return CustomCalendarEvent(
      id: j['id'] as String,
      title: j['title'] as String,
      solarDate: SolarDate(
        day: (j['day'] as num).toInt(),
        month: (j['month'] as num).toInt(),
        year: (j['year'] as num).toInt(),
      ),
      lunarLabel: j['lunarLabel'] as String,
      isClanAnniversary: isClan,
      branch: j['branch'] as String? ?? 'Gia Đình',
      note: j['note'] as String? ?? '',
      spaceOwner: _parseSpace(
        j['spaceOwner'],
        isClan ? AppSpace.clan : AppSpace.family,
      ),
      lunarDay: (j['lunarDay'] as num?)?.toInt(),
      lunarMonth: (j['lunarMonth'] as num?)?.toInt(),
      lunarLeap: j['lunarLeap'] as bool? ?? false,
      repeatYearlyLunar: j['repeatYearlyLunar'] as bool? ?? false,
      repeatYearlySolar: j['repeatYearlySolar'] as bool? ?? false,
      startTime: j['startTime'] as String? ?? '',
      endTime: j['endTime'] as String? ?? '',
      place: j['place'] as String? ?? '',
      endDate: () {
        final parts = (j['endDate'] as String? ?? '').split('/');
        if (parts.length != 3) return null;
        return SolarDate(
            day: int.parse(parts[0]),
            month: int.parse(parts[1]),
            year: int.parse(parts[2]));
      }(),
      remindBefore: (j['remindBefore'] as num?)?.toInt(),
      attendeeIds: (j['attendeeIds'] as List<dynamic>? ?? const [])
          .map((e) => '$e')
          .toList(),
      attendeeNames: (j['attendeeNames'] as List<dynamic>? ?? const [])
          .map((e) => '$e')
          .toList(),
    );
  }
}

class ScholarshipAward {
  final String id;
  final String studentName;

  /// Who this is for, as member ids from the picker (names are a fallback
  /// for items saved before ids were kept).
  final List<String> memberIds;

  /// Details (subject, school…); the kind is in [category].
  final String achievement;
  final String schoolYear;
  final int rewardAmount;

  /// The reward has been handed over.
  final bool claimed;
  final AppSpace spaceOwner;
  final String roundId;
  final String category;
  final String? photoPath;

  /// The clan fund expense written when it was handed over.
  final String fundEntryId;

  const ScholarshipAward({
    required this.id,
    required this.studentName,
    required this.achievement,
    required this.schoolYear,
    required this.rewardAmount,
    this.claimed = true,
    this.spaceOwner = AppSpace.clan,
    this.memberIds = const [],
    this.roundId = '',
    this.category = '',
    this.photoPath,
    this.fundEntryId = '',
  });

  String get title => titleIn();

  String titleIn([AppLocalizations? l10n]) {
    final c = scholarshipCategoryLabel(category, l10n);
    if (c.isEmpty || category == 'khac') return achievement;
    return achievement.isEmpty ? c : '$c · $achievement';
  }

  ScholarshipAward copyWith({
    String? studentName,
    List<String>? memberIds,
    String? achievement,
    int? rewardAmount,
    bool? claimed,
    String? roundId,
    String? schoolYear,
    String? category,
    String? photoPath,
    bool clearPhoto = false,
    String? fundEntryId,
  }) =>
      ScholarshipAward(
        id: id,
        studentName: studentName ?? this.studentName,
        memberIds: memberIds ?? this.memberIds,
        achievement: achievement ?? this.achievement,
        schoolYear: schoolYear ?? this.schoolYear,
        rewardAmount: rewardAmount ?? this.rewardAmount,
        claimed: claimed ?? this.claimed,
        spaceOwner: spaceOwner,
        roundId: roundId ?? this.roundId,
        category: category ?? this.category,
        photoPath: clearPhoto ? null : (photoPath ?? this.photoPath),
        fundEntryId: fundEntryId ?? this.fundEntryId,
      );

  Map<String, dynamic> toJson() => {
        'memberIds': memberIds,
        'id': id,
        'studentName': studentName,
        'achievement': achievement,
        'schoolYear': schoolYear,
        'rewardAmount': rewardAmount,
        'claimed': claimed,
        'spaceOwner': spaceOwner.name,
        'roundId': roundId,
        'category': category,
        'photoPath': photoPath,
        'fundEntryId': fundEntryId,
      };

  factory ScholarshipAward.fromJson(Map<String, dynamic> j) => ScholarshipAward(
        memberIds: (j['memberIds'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        id: j['id'] as String,
        studentName: j['studentName'] as String? ?? '',
        achievement: j['achievement'] as String? ?? '',
        schoolYear: normalizeSchoolYear(j['schoolYear'] as String? ?? ''),
        rewardAmount: (j['rewardAmount'] as num?)?.toInt() ?? 0,
        claimed: j['claimed'] as bool? ?? true,
        spaceOwner: _parseSpace(j['spaceOwner'], AppSpace.clan),
        roundId: j['roundId'] as String? ?? '',
        category: j['category'] as String? ?? '',
        photoPath: j['photoPath'] as String?,
        fundEntryId: j['fundEntryId'] as String? ?? '',
      );
}

class SeniorContact {
  final String id;
  final String name;
  final String relation;
  final String phone;

  /// Times called from the senior screen (most called first).
  final int callCount;

  const SeniorContact({
    required this.id,
    required this.name,
    required this.relation,
    required this.phone,
    this.callCount = 0,
  });

  SeniorContact copyWith(
          {String? name, String? relation, String? phone, int? callCount}) =>
      SeniorContact(
        id: id,
        name: name ?? this.name,
        relation: relation ?? this.relation,
        phone: phone ?? this.phone,
        callCount: callCount ?? this.callCount,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'relation': relation,
        'phone': phone,
        if (callCount > 0) 'callCount': callCount,
      };

  factory SeniorContact.fromJson(Map<String, dynamic> j) => SeniorContact(
        id: j['id'] as String,
        name: j['name'] as String,
        relation: j['relation'] as String,
        phone: j['phone'] as String,
        callCount: (j['callCount'] as num?)?.toInt() ?? 0,
      );
}

/// Central SQLite-persisted application state for Family Hub & Clan OS (Phase 1).
class FamilyHubState extends ChangeNotifier {
  static const String storageKey = 'family_hub_state_v1';
  static const String demoStorageKey = 'family_hub_demo';

  /// Cài đặt riêng của máy (giao diện, cỡ chữ, mùa lễ, quyền vị trí): giữ lại
  /// khi đăng xuất để máy không hỏi lại những gì đã chọn (L-002).
  static const String devicePrefsKey = 'family_hub_device_prefs_v1';
  static const String migrationCleanSampleV1Key =
      'family_hub_migration_clean_sample_v1';
  static const String migrationProvinces34V1Key =
      'family_hub_migration_provinces34_v1';

  String get _activeStorageKey => isExploreMode ? demoStorageKey : storageKey;

  final LocalAlarmService alarmService;
  final LocalKeyValueStore storage;
  final VaultCryptoService cryptoService;
  final GenealogyState genealogy;

  bool _hydrated = false;
  bool get isHydrated => _hydrated;

  bool _notificationPermissionRequested = false;
  void Function()? onNotificationPermissionGranted;
  VoidCallback? onAppSettingsChanged;
  CloudMediaService? mediaService;
  CloudMediaService? _fallbackMediaService;
  void Function(String spaceScope, String spaceId)? onClearSpaceMediaCache;
  Future<void> Function()? onClearAllMediaCache;
  Future<void> Function(VaultDocument doc)? onVaultDocumentUpserted;
  Future<void> Function(String docId)? onVaultDocumentDeleted;

  CloudMediaService get activeMediaService =>
      mediaService ?? ensureMediaService();

  CloudMediaService ensureMediaService() {
    final existing = mediaService;
    if (existing != null) return existing;
    return _fallbackMediaService ??= CloudMediaService(
      storage: MemoryStorageBackend()..offline = true,
      cache: storage is MemoryKeyValueStore
          ? MemoryMediaLocalCache()
          : createPlatformMediaLocalCache(),
      queue: MediaUploadQueue(store: MemoryKeyValueStore()),
    );
  }

  bool get isSeniorAccount => _authAccount.cloudLevel == 'senior';

  bool get canEditMyAvatar {
    if (isSeniorAccount) return false;
    if (!isCloudBound &&
        isClanCloudBound &&
        currentAccessLevel(AppSpace.clan) == SpaceAccessLevel.viewer) {
      return false;
    }
    return true;
  }

  int _stateRevision = 0;
  int get stateRevision => _stateRevision;

  // Revision-keyed memoization caches for hot calendar & CareEngine queries
  int _careCacheRevision = -1;
  String? _careCacheDayKey;
  List<CareSuggestion>? _careCache;

  int _calendarCacheRevision = -1;
  final Map<String, List<UnifiedCalendarItem>> _calendarCache = {};

  void _invalidateComputedCaches() {
    _stateRevision++;
    _careCache = null;
    _careCacheRevision = -1;
    _calendarCache.clear();
    _calendarCacheRevision = -1;
  }

  FamilyHubState({
    LocalAlarmService? alarmService,
    LocalKeyValueStore? storage,
    VaultCryptoService? cryptoService,
    GenealogyState? genealogy,
    this.mediaService,
  })  : alarmService = alarmService ?? MockLocalAlarmService(),
        storage = storage ?? MemoryKeyValueStore(),
        cryptoService = cryptoService ??
            VaultCryptoService(
              keyStorage: (storage == null || storage is MemoryKeyValueStore)
                  ? MemoryVaultKeyStorage()
                  : null,
            ),
        genealogy = genealogy ?? GenealogyState() {
    this.genealogy.addListener(_onGenealogyChanged);
    this.genealogy.actorName = () => actingDisplayName;
    _initDefaultSpaceInstances();
    _rebuildPersonRegistry();
  }

  /// Creates a workspace pre-populated with Vietnamese sample data for tests
  /// and "Dùng thử" explore mode.
  factory FamilyHubState.sample({
    LocalAlarmService? alarmService,
    LocalKeyValueStore? storage,
    VaultCryptoService? cryptoService,
    GenealogyState? genealogy,
    bool? withDemoExtras,
    bool isExploreMode = false,
  }) {
    final state = FamilyHubState(
      alarmService: alarmService,
      storage: storage,
      cryptoService: cryptoService,
      genealogy: genealogy ?? GenealogyState.sample(),
    );
    state._loadSampleSeed(
      withDemoExtras: withDemoExtras,
      isExploreMode: isExploreMode,
    );
    return state;
  }

  void _loadSampleSeed({
    bool? withDemoExtras,
    bool isExploreMode = false,
  }) {
    _authAccount = AuthAccount.sample(isExploreMode: isExploreMode);
    _appSettings = const AppSettings.sample();
    _userProfile = const UserProfileSettings.sample();
    _spaceSettings
      ..clear()
      ..addAll(SpaceSettings.createSampleDefaults());
    _clanEnabled = true;
    _spaceInstances.clear();
    _activeSpaceInstanceIds
      ..[AppSpace.personal] = 'personal_default'
      ..[AppSpace.family] = 'family_default'
      ..[AppSpace.clan] = 'clan_default';
    _persons.clear();

    _tasks
      ..clear()
      ..addAll([
        HouseholdTask(
          id: 'task_1',
          title: 'Thay lõi lọc nước RO số 1, 2, 3 ở bếp',
          assignee: 'Nguyễn Hùng',
          assigneeIds: const ['fm1'],
          dueDate: _todayDdMmYyyy(),
          recurrence: 'Hằng tháng',
          category: 'Việc nhà',
          note:
              'Mua bộ lõi Karofi chính hãng, nhớ xả nước 15 phút sau khi thay.',
          spaceOwner: AppSpace.family,
        ),
        HouseholdTask(
          id: 'task_2',
          title: 'Tổng vệ sinh phòng khách & giặt rèm cửa cuối tuần',
          assignee: 'Nguyễn Hùng, Trần Thị Mai',
          assigneeIds: const ['fm1', 'fm2'],
          dueDate: _todayDdMmYyyy(),
          recurrence: 'Hằng tuần',
          category: 'Việc nhà',
          note: 'Chia nhau lau quạt trần và hút bụi ghế sofa.',
          spaceOwner: AppSpace.family,
        ),
        HouseholdTask(
          id: 'task_5',
          title: 'Chuẩn bị thực đơn ăn dặm & mua trái cây cho Bé Bắp',
          assignee: 'Trần Thị Mai',
          assigneeIds: const ['fm2'],
          dueDate: _todayDdMmYyyy(),
          recurrence: 'Hằng ngày',
          category: 'Việc nhà',
          note: 'Ưu tiên bơ sáp, chuối chín và sữa chua không đường.',
          spaceOwner: AppSpace.family,
        ),
        HouseholdTask(
          id: 'task_3',
          title: 'Đọc 20 trang sách & đi bộ 30 phút buổi tối',
          assignee: 'Nguyễn Hùng',
          assigneeIds: const ['self'],
          dueDate: _todayDdMmYyyy(),
          recurrence: 'Hằng ngày',
          category: 'Cá nhân',
          note: 'Duy trì thói quen sức khoẻ cá nhân.',
          spaceOwner: AppSpace.personal,
        ),
        const HouseholdTask(
          id: 'task_4',
          title: 'Kiểm tra & dọn dẹp bàn thờ tổ trước ngày giỗ Chi 2',
          assignee: 'Nguyễn Khắc Cường, Nguyễn Hùng',
          assigneeIds: ['cm1', 'cm3'],
          dueDate: '02/12/2026',
          recurrence: 'Một lần',
          category: 'Việc họ',
          note: 'Chuẩn bị hương, hoa cúc vàng, chè khô và trầu cau mới.',
          spaceOwner: AppSpace.clan,
        ),
      ]);

    _plans
      ..clear()
      ..addAll(const [
        FamilyPlan(
          id: 'plan_1',
          title: 'Kế hoạch du lịch Đà Nẵng – Hội An dịp hè cho cả nhà',
          startDate: '12/06/2027',
          endDate: '16/06/2027',
          leader: 'Trần Thị Mai',
          leaderId: 'fm2',
          budgetVnd: 22000000,
          spentVnd: 6500000,
          note:
              'Ưu tiên khách sạn gần biển Mỹ Khê có hồ bơi cho Bé Bắp và ông bà nghỉ thoải mái.',
          spaceOwner: AppSpace.family,
          steps: [
            PlanStep(
                id: 'ps_1',
                title: 'Đặt vé máy bay khứ hồi cho cả gia đình',
                assignee: 'Nguyễn Hùng',
                assigneeId: 'fm1',
                done: true),
            PlanStep(
                id: 'ps_2',
                title: 'Chốt phòng khách sạn 4 đêm gần biển Mỹ Khê',
                assignee: 'Trần Thị Mai',
                assigneeId: 'fm2',
                done: false),
            PlanStep(
                id: 'ps_3',
                title: 'Chuẩn bị thuốc men, kem chống nắng & đồ bơi cho bé',
                assignee: 'Trần Thị Mai',
                assigneeId: 'fm2',
                done: false),
          ],
        ),
        FamilyPlan(
          id: 'plan_2',
          title: 'Lo Lễ Giỗ Tổ Đại Tộc & họp họ 2026',
          startDate: '05/11/2026',
          endDate: '03/12/2026',
          leader: 'Nguyễn Khắc Cường',
          leaderId: 'cm1',
          budgetVnd: 18000000,
          spentVnd: 5000000,
          note:
              'Dự kiến 12 mâm cỗ tại Nhà thờ Tổ Đông Sơn, mời đủ 3 chi về họp mặt và trao Quỹ Khuyến học.',
          spaceOwner: AppSpace.clan,
          steps: [
            PlanStep(
                id: 'ps_c1',
                title: 'Gửi giấy mời & xác nhận số lượng các chi tham dự',
                assignee: 'Nguyễn Hùng',
                assigneeId: 'cm3',
                done: true),
            PlanStep(
                id: 'ps_c2',
                title: 'Đặt thực phẩm & phân công bếp nấu 12 mâm cỗ',
                assignee: 'Nguyễn Minh Tuấn',
                assigneeId: 'cm2',
                done: false),
            PlanStep(
                id: 'ps_c3',
                title:
                    'In danh sách Sổ Vàng & chuẩn bị phong bì Quỹ Khuyến học',
                assignee: 'Nguyễn Minh Tuấn',
                assigneeId: 'cm2',
                done: false),
          ],
        ),
        FamilyPlan(
          id: 'plan_clan_2',
          title: 'Tu sửa mái và sân Nhà thờ Tổ',
          startDate: '15/01/2027',
          endDate: '15/03/2027',
          leader: 'Nguyễn Khắc Cường',
          leaderId: 'cm1',
          budgetVnd: 120000000,
          spentVnd: 0,
          note:
              'Mái ngói dột hai gian bên, sân lát gạch bị lún. Làm xong trước Thanh minh.',
          spaceOwner: AppSpace.clan,
          steps: [
            PlanStep(
                id: 'ps_t1',
                title: 'Khảo sát hiện trạng, chụp ảnh',
                assignee: 'Nguyễn Minh Tuấn',
                assigneeId: 'cm2',
                done: true),
            PlanStep(
                id: 'ps_t2',
                title: 'Xin báo giá ít nhất 2 nơi',
                assignee: 'Nguyễn Minh Tuấn',
                assigneeId: 'cm2',
                done: false),
            PlanStep(
                id: 'ps_t3',
                title: 'Họp họ thống nhất hạng mục và mở đợt quỹ',
                assignee: 'Nguyễn Khắc Cường',
                assigneeId: 'cm1',
                done: false),
            PlanStep(
                id: 'ps_t4',
                title: 'Xem ngày khởi công, làm lễ xin phép tổ tiên',
                assignee: 'Nguyễn Khắc Cường',
                assigneeId: 'cm1',
                done: false),
            PlanStep(
                id: 'ps_t5',
                title: 'Nghiệm thu, báo cáo chi phí',
                assignee: 'Nguyễn Hùng',
                assigneeId: 'cm3',
                done: false),
          ],
        ),
        FamilyPlan(
          id: 'plan_3',
          title: 'Kế hoạch hoàn thành chứng chỉ chuyên môn & quỹ dự phòng',
          startDate: '01/12/2026',
          endDate: '30/03/2027',
          leader: 'Nguyễn Hùng',
          leaderId: 'self',
          budgetVnd: 6000000,
          spentVnd: 2000000,
          note:
              'Mỗi tuần dành 4 buổi tối ôn tập, trích 2 triệu/tháng vào quỹ học tập.',
          spaceOwner: AppSpace.personal,
          steps: [
            PlanStep(
                id: 'ps_p1',
                title: 'Đăng ký khoá học & tải giáo trình ôn luyện',
                assignee: 'Nguyễn Hùng',
                assigneeId: 'self',
                done: true),
            PlanStep(
                id: 'ps_p2',
                title: 'Hoàn thành 3 đề thi thử đạt trên 85%',
                assignee: 'Nguyễn Hùng',
                assigneeId: 'self',
                done: false),
          ],
        ),
      ]);

    _heritageArticles
      ..clear()
      ..addAll(const [
        HeritageArticle(
          id: 'her_1',
          title: 'Văn khấn Ngày Giỗ Gia Tiên (Bản chuẩn Đại Tộc Nguyễn Văn)',
          category: 'Văn cúng',
          author: 'Bác Cả Nguyễn Khắc Cường biên soạn',
          summary:
              'Bài văn khấn trang trọng dùng trong các ngày giỗ cụ tổ, ông bà tại nhà thờ họ và tại gia.',
          updatedAt: '20/11/2026',
          pinned: true,
          spaceOwner: AppSpace.clan,
          occasions: ['Giỗ'],
          content: '''Nam mô A Di Đà Phật! (3 lần)

Con lạy chín phương Trời, mười phương Chư Phật, Chư Phật mười phương.
Con kính lạy Đức Hoàng Thiên Hậu Thổ chư vị Tôn thần.
Con kính lạy ngài Đông Trù Tư mệnh Táo phủ Thần quân.
Con kính lạy các ngài Thần linh, Thổ địa cai quản trong xứ này.
Con kính lạy Tổ tiên nội ngoại họ Nguyễn Văn chư vị chân linh.

Hôm nay là {Ngày Âm lịch hôm nay}, năm {Năm Can Chi}, nhằm ngày Chính kỵ của ... (húy danh cụ/ông/bà).
Tín chủ (chúng) con là: {Họ tên gia chủ} cùng toàn thể con cháu trong gia tộc, cư ngụ tại: {Địa chỉ nhà}.

Nhân ngày húy nhật, nhớ ơn sâu nghĩa nặng công đức sinh thành dưỡng dục, chúng con thành tâm sắm sửa lễ vật, hương hoa trà quả, thắp nén tâm hương dâng lên trước án.

Cúi xin chân linh các cụ Tổ tiên, ông bà thương xót con cháu, giáng lâm trước án, chứng giám lòng thành, thụ hưởng lễ vật. Phù hộ độ trì cho toàn thể con cháu trong họ mạnh khỏe bình an, gia đạo hưng thịnh, con cháu hiếu thảo học hành tấn tới, mọi sự hanh thông.

Chúng con lễ bạc tâm thành, cúi xin chứng giám!
Nam mô A Di Đà Phật! (3 lần)''',
        ),
        HeritageArticle(
          id: 'her_2',
          title: 'Quy ước xưng hô, lễ nghi & nếp tổ chức Giỗ Họ hàng năm',
          category: 'Gia phong',
          author: 'Hội đồng Gia tộc Chi 1 & Chi 2',
          summary:
              'Những điều con cháu cần nhớ về thứ bậc vai vế theo đời, cách thưa gửi và tinh thần đoàn kết khi họp họ.',
          updatedAt: '15/11/2026',
          pinned: true,
          spaceOwner: AppSpace.clan,
          content: '''1. Về thứ bậc xưng hô trong họ:
- Trong họ luôn giữ nếp gọi theo vai vế đời (không phân biệt tuổi tác chênh lệch), kính trên nhường dưới để giữ tôn ti trật tự.
- Con cháu đi xa về quê dịp lễ Tết, Giỗ Tổ cần vào Nhà thờ Tổ thắp hương trình báo trước rồi mới sang thăm hỏi các bác, các chú.

2. Về lễ vật & tổ chức cỗ giỗ:
- Tổ chức gọn gàng, ấm cúng, tránh phô trương lãng phí; đề cao sự sum vầy để các thế hệ trẻ biết mặt, nhớ tên nhau.
- Các cháu đạt thành tích học tập xuất sắc trong năm nộp giấy khen trước ngày Giỗ Tổ 10 ngày để Ban Khuyến học ghi tên vào Sổ Vàng.

3. Lời dặn của các cụ:
"Anh em hòa thuận là phúc lớn nhất của dòng họ. Dù đi đâu làm gì cũng nhớ ngày giỗ Tổ và giữ chữ tín, chữ hiếu."''',
        ),
        HeritageArticle(
          id: 'her_3',
          title: 'Ký ức Nhà thờ Tổ Đông Sơn & hành trình lập nghiệp của Chi 2',
          category: 'Ký ức',
          author: 'Ông Nguyễn Minh Tuấn ghi chép',
          summary:
              'Ghi lại dấu mốc dựng lại mái ngói Nhà thờ Tổ năm 1998 và những câu chuyện xưa của Cụ Tổ Đời 1.',
          updatedAt: '10/11/2026',
          pinned: false,
          spaceOwner: AppSpace.clan,
          content:
              '''Ngôi Nhà thờ Tổ tại xã Đông Sơn được các cụ xây dựng từ những năm đầu thế kỷ XX với ba gian gỗ xoan ngâm bùn bền chắc qua nhiều mùa bão lũ.

Năm 1998, con cháu cả hai chi cùng nhau góp công, góp của lợp lại toàn bộ mái ngói mũi hài và lát sân gạch Bát Tràng đỏ như ngày nay. Bức hoành phi "Đức Lưu Quang" treo chính giữa gian thờ được Cụ Khởi Tổ thỉnh về với mong ước con cháu đời sau luôn sống ngay thẳng, đức độ.

Mỗi dịp Thanh minh và Giỗ Tổ tháng Chạp, sân gạch trước nhà thờ lại rộn rã tiếng cười của ba, bốn thế hệ quây quần bên nồi bánh chưng và mâm cơm họ.''',
        ),
        HeritageArticle(
          id: 'her_4',
          title: 'Văn khấn Rằm & Mùng 1 hằng tháng tại gia',
          category: 'Văn cúng',
          author: 'Trần Thị Mai sưu tầm',
          summary:
              'Bài khấn ngắn gọn, dễ đọc cho các ngày Sóc (Mùng 1) và Vọng (Ngày Rằm) tại bàn thờ gia đình.',
          updatedAt: '18/11/2026',
          pinned: true,
          spaceOwner: AppSpace.family,
          occasions: ['Rằm'],
          content: '''Nam mô A Di Đà Phật! (3 lần)

Con kính lạy chín phương Trời, mười phương Chư Phật, Chư Phật mười phương.
Con kính lạy ngài Bản cảnh Thành hoàng, ngài Bản xứ Thổ địa, ngài Bản gia Táo quân cùng chư vị Tôn thần.
Con kính lạy Tổ tiên, Ông Bà nội ngoại hai bên gia tộc.

Hôm nay là {Ngày Âm lịch hôm nay}, năm {Năm Can Chi}.
Tín chủ con là: {Họ tên gia chủ} cùng gia đình, ngụ tại: {Địa chỉ nhà}.

Thành tâm sửa biện hương hoa, lễ vật, trà quả, đốt nén hương thơm dâng lên trước án. Cúi xin chư vị Tôn thần và Gia tiên chứng giám lòng thành, thụ hưởng lễ vật, phù hộ độ trì cho toàn gia chúng con luôn mạnh khỏe, bình an, công việc thuận lợi, con cái chăm ngoan học giỏi, gia đình hòa thuận ấm êm.

Nam mô A Di Đà Phật! (3 lần)''',
        ),
        HeritageArticle(
          id: 'her_5',
          title: 'Kinh nghiệm chuẩn bị 5 mâm cỗ giỗ tại nhà gọn nhẹ & đủ vị',
          category: 'Kinh nghiệm',
          author: 'Trần Thị Mai chia sẻ',
          summary:
              'Định lượng thực phẩm thực tế, thứ tự sơ chế từ tối hôm trước để sáng hôm sau làm cỗ không bị cập rập.',
          updatedAt: '08/11/2026',
          pinned: false,
          spaceOwner: AppSpace.family,
          content:
              '''Thực đơn chuẩn 5 mâm (mỗi mâm 6 người) dễ làm, ai cũng thích:
1. Gà ta luộc lá chanh: 3 con (~2kg/con), chia đĩa đều 5 mâm + 1 đĩa cúng riêng.
2. Nem rán truyền thống: 70–75 chiếc (cuốn sẵn từ tối hôm trước, chiên sơ 1 lần, gần ăn chiên giòn lại).
3. Bò sốt vang hoặc thịt đông/giò lụa: 1,5 kg bắp bò hầm sẵn từ tối hôm trước càng mềm thơm.
4. Canh bóng thập cẩm hoặc canh măng móng giò: ninh nước dùng xương từ sáng sớm.
5. Nộm su hào cà rốt tai heo + rau xào thập cẩm cho đỡ ngán.
6. Xôi gấc / xôi đỗ xanh: 1,5 kg gạo nếp cái hoa vàng (ngâm từ tối hôm trước).

Mẹo nhỏ: Chuẩn bị sẵn đĩa, bát, đũa và gia vị chấm ra bàn phụ từ tối hôm trước giúp sáng hôm sau tiết kiệm hơn 1 tiếng đồng hồ.''',
        ),
      ]);

    _careLastContactedIso
      ..clear()
      ..addAll({
        'fm5': hubNow().subtract(const Duration(days: 6)).toIso8601String(),
        'cm1': hubNow().subtract(const Duration(days: 15)).toIso8601String(),
        'cm2': hubNow().subtract(const Duration(days: 7)).toIso8601String(),
      });

    _loveMessages
      ..clear()
      ..add(
        const LoveMessage(
          id: 'lm_1',
          sender: 'Con Trai (Hùng)',
          recipient: 'Bà Nguyễn Thị Hoa',
          message:
              'Mẹ ơi mẹ nhớ giữ ấm và ăn cơm đúng giờ nhé ạ. Tối con xong việc con gọi mẹ nha!',
          timestampLabel: 'Hôm nay, 08:30',
        ),
      );

    _savedNotifications
      ..clear()
      ..addAll(const [
        HubNotification(
          id: 'notif_seed_clan_1',
          space: AppSpace.clan,
          priority: NotificationPriority.p2Reminder,
          category: NotificationCategory.anniversary,
          title: 'Trưởng họ thông báo họp trù bị Giỗ Tổ Đại Tộc',
          body:
              'Bác Cả Nguyễn Khắc Cường đã ghim lịch họp & mở đăng ký số lượng mâm cỗ.',
          createdAtIso: '2026-11-26T08:00:00.000',
          timeLabel: 'Hôm nay, 08:00',
          actionType: NotificationActionType.openRsvp,
          actionTargetId: 'inv_1',
          actionLabel: 'Trả lời lời mời',
        ),
        HubNotification(
          id: 'notif_seed_fam_1',
          space: AppSpace.family,
          priority: NotificationPriority.p3Social,
          category: NotificationCategory.message,
          title: 'Trần Thị Mai vừa nhắn trong Góc Gia Đình',
          body: 'Anh ơi chiều nay nhớ mua sữa cho Bắp 420k quỹ gia đình nhé!',
          createdAtIso: '2026-11-26T09:15:00.000',
          timeLabel: 'Hôm nay, 09:15',
          actionType: NotificationActionType.openMessages,
          actionTargetId: 'familyChat',
          actionLabel: 'Xem tin nhắn',
        ),
      ]);

    _familyMessages
      ..clear()
      ..addAll(const [
        FamilyMessage(
          id: 'fmsg_1',
          channel: MessageChannelType.familyChat,
          senderPersonId: 'm6',
          senderName: 'Trần Thị Mai',
          recipientName: 'Cả nhà',
          content:
              'Anh ơi chiều nay tan làm nhớ mua sữa cho Bắp 420k quỹ gia đình nhé!',
          createdAtIso: '2026-11-26T09:15:00.000',
          timeLabel: 'Hôm nay, 09:15',
          isPinned: true,
          readByPersonIds: ['m6'],
          reactions: {
            '❤️': ['m5'],
          },
          detectedExpenseAmount: 420000,
          detectedExpenseTitle: 'Mua sữa cho Bắp',
        ),
        FamilyMessage(
          id: 'fmsg_2',
          channel: MessageChannelType.familyChat,
          senderPersonId: 'm5',
          senderName: 'Nguyễn Hùng',
          recipientName: 'Cả nhà',
          content:
              'Cuối tuần này mình mời Ông Bà sang ăn lẩu gà lá é lúc 11h30 nhé cả nhà.',
          createdAtIso: '2026-11-26T07:40:00.000',
          timeLabel: 'Hôm nay, 07:40',
          readByPersonIds: ['m5', 'm6'],
          reactions: {
            '👍': ['m6', 'm8'],
          },
          linkedEventId: 'inv_2',
        ),
        FamilyMessage(
          id: 'cmsg_1',
          channel: MessageChannelType.clanBroadcast,
          senderPersonId: 'm4',
          senderName: 'Bác Cả Nguyễn Khắc Cường',
          recipientName: 'Toàn thể Đại Tộc',
          content:
              'Kính báo bà con các Chi: Lễ Giỗ Tổ Đại Tộc tổ chức tập trung tại Nhà thờ Tổ Đông Sơn. Đề nghị các hộ xác nhận số người tham dự trước ngày 02/12 để Ban Trị sự đặt đủ mâm cỗ chu đáo.',
          createdAtIso: '2026-11-26T08:00:00.000',
          timeLabel: 'Hôm nay, 08:00',
          isPinned: true,
          readByPersonIds: ['m4', 'p_tuan'],
          reactions: {
            '🙏': ['m5', 'p_tuan'],
          },
          linkedEventId: 'inv_1',
        ),
        FamilyMessage(
          id: 'smsg_1',
          channel: MessageChannelType.seniorMailbox,
          senderPersonId: 'm5',
          senderName: 'Nguyễn Hùng',
          recipientName: 'Ông Bà Nội',
          content:
              'Bố mẹ nhớ uống thuốc huyết áp sau bữa sáng nhé, cuối tuần con đưa Bé Bắp sang chơi ạ!',
          createdAtIso: '2026-11-26T07:15:00.000',
          timeLabel: 'Hôm nay, 07:15',
          readByPersonIds: ['m5'],
          reactions: {
            '❤️': ['p_hoa'],
          },
        ),
        FamilyMessage(
          id: 'smsg_1_r1',
          channel: MessageChannelType.seniorMailbox,
          senderPersonId: 'p_hoa',
          senderName: 'Bà Nguyễn Thị Hoa',
          recipientName: 'Nguyễn Hùng',
          content: 'Mẹ uống rồi con ạ. Cuối tuần nhớ đưa cháu sang nhé.',
          createdAtIso: '2026-11-26T07:45:00.000',
          timeLabel: 'Hôm nay, 07:45',
          readByPersonIds: ['p_hoa'],
          threadRootId: 'smsg_1',
        ),
        FamilyMessage(
          id: 'fmsg_2_r1',
          channel: MessageChannelType.familyChat,
          senderPersonId: 'm6',
          senderName: 'Trần Thị Mai',
          recipientName: 'Nguyễn Hùng',
          content: 'Dạ được anh, để em đặt gà ở chợ.',
          createdAtIso: '2026-11-26T08:05:00.000',
          timeLabel: 'Hôm nay, 08:05',
          readByPersonIds: ['m6', 'm5'],
          threadRootId: 'fmsg_2',
        ),
        FamilyMessage(
          id: 'fmsg_2_r2',
          channel: MessageChannelType.familyChat,
          senderPersonId: 'm8',
          senderName: 'Nguyễn Minh An',
          recipientName: 'Nguyễn Hùng',
          content: 'Con về kịp ạ, con mua thêm rau.',
          createdAtIso: '2026-11-26T08:30:00.000',
          timeLabel: 'Hôm nay, 08:30',
          readByPersonIds: ['m8'],
          threadRootId: 'fmsg_2',
        ),
        FamilyMessage(
          id: 'dmsg_1',
          channel: MessageChannelType.direct,
          senderPersonId: 'm6',
          senderName: 'Trần Thị Mai',
          recipientName: 'Nguyễn Hùng',
          content: 'Anh nhớ mang giấy tờ xe khi đi đăng kiểm nhé.',
          createdAtIso: '2026-11-26T10:05:00.000',
          timeLabel: 'Hôm nay, 10:05',
          readByPersonIds: ['m6'],
          participantIds: ['m5', 'm6'],
        ),
      ]);

    _invitations
      ..clear()
      ..addAll(const [
        EventInvitation(
          id: 'inv_1',
          eventKey: 'ev_4@2026',
          title: 'Lễ Giỗ Tổ Đại Tộc',
          eventDateIso: '2026-12-03T10:00:00.000',
          dateLabel: 'Thứ Năm 03/12/2026 · 25/10 âm',
          space: AppSpace.clan,
          hostPersonId: 'm4',
          hostName: 'Nguyễn Khắc Cường',
          inviteeIds: ['p_tuan', 'm5'],
          deadlineIso: '2026-12-02T00:00:00.000',
          seatsPerTable: 6,
          note: 'Tập trung tại Nhà thờ Tổ Đông Sơn lúc 10:00.',
          messageId: 'cmsg_1',
          createdAtIso: '2026-11-26T08:00:00.000',
        ),
        EventInvitation(
          id: 'inv_2',
          eventKey: 'ev_2',
          title: 'Bữa cơm cuối tuần mời Ông Bà sang chơi',
          eventDateIso: '2026-11-29T11:30:00.000',
          dateLabel: 'Chủ Nhật 29/11/2026 · 21/10 âm',
          space: AppSpace.family,
          hostPersonId: 'm5',
          hostName: 'Nguyễn Hùng',
          inviteeIds: ['m6', 'm8', 'p_hoa'],
          deadlineIso: '2026-11-28T00:00:00.000',
          seatsPerTable: 6,
          note: 'Lẩu gà lá é, đón Ông Bà lúc 10:00.',
          messageId: 'fmsg_2',
          createdAtIso: '2026-11-26T07:40:00.000',
        ),
      ]);

    _eventRsvps
      ..clear()
      ..addAll(const [
        EventRsvp(
          id: 'rsvp_1',
          eventId: 'inv_1',
          eventTitle: 'Lễ Giỗ Tổ Đại Tộc',
          space: AppSpace.clan,
          personId: 'm4',
          personName: 'Bác Cả Nguyễn Khắc Cường',
          status: RsvpStatus.going,
          adultsCount: 4,
          childrenCount: 1,
          note: 'Chi 1 có mặt từ 07:30 chuẩn bị lễ vật',
          updatedAtIso: '2026-11-26T08:10:00.000',
        ),
        EventRsvp(
          id: 'rsvp_2',
          eventId: 'inv_1',
          eventTitle: 'Lễ Giỗ Tổ Đại Tộc',
          space: AppSpace.clan,
          personId: 'p_tuan',
          personName: 'Nguyễn Minh Tuấn',
          status: RsvpStatus.going,
          adultsCount: 2,
          childrenCount: 2,
          note: 'Phụ trách mang Sổ Vàng Khuyến Học',
          updatedAtIso: '2026-11-26T08:30:00.000',
        ),
        EventRsvp(
          id: 'rsvp_3',
          eventId: 'inv_2',
          eventTitle: 'Bữa cơm cuối tuần mời Ông Bà sang chơi',
          space: AppSpace.family,
          personId: 'm6',
          personName: 'Trần Thị Mai',
          status: RsvpStatus.going,
          adultsCount: 2,
          childrenCount: 2,
          note: 'Đặt sẵn gà ta và lá é tươi',
          updatedAtIso: '2026-11-26T08:45:00.000',
        ),
      ]);

    _medicineDoses
      ..clear()
      ..addAll(const [
        MedicineDose(
          alarmId: 101,
          title: 'Thuốc Uống Sáng',
          timeLabel: '08:00',
          dosage: '1 viên Amlodipine 5mg (Huyết áp) - Sau ăn sáng',
          memberName: 'Bố Dũng / Ông Nội',
          spaceOwner: AppSpace.family,
        ),
        MedicineDose(
          alarmId: 102,
          title: 'Thuốc Uống Tối',
          timeLabel: '20:00',
          dosage: '1 viên Canxi & Vitamin D3 - Sau ăn tối',
          memberName: 'Mẹ Hoa / Bà Nội',
          memberIds: ['fm5'],
          spaceOwner: AppSpace.family,
        ),
        MedicineDose(
          alarmId: 103,
          title: 'Vitamin Tổng Hợp & Omega 3',
          timeLabel: '07:30',
          dosage: '1 viên sau bữa sáng',
          memberName: 'Nguyễn Hùng',
          memberIds: ['fm1'],
          spaceOwner: AppSpace.personal,
        ),
      ]);

    _dishes
      ..clear()
      ..addAll(const [
        KitchenDish(
            id: 'd_cakho',
            name: 'Cá kho tộ',
            ingredients: ['Cá basa', 'Nước màu', 'Hành khô', 'Ớt']),
        KitchenDish(
            id: 'd_raumuong',
            name: 'Rau muống luộc',
            ingredients: ['Rau muống', 'Chanh']),
        KitchenDish(
            id: 'd_canhchua',
            name: 'Canh chua',
            ingredients: ['Cá', 'Cà chua', 'Dứa', 'Dọc mùng', 'Me']),
        KitchenDish(
            id: 'd_garang',
            name: 'Gà rang gừng',
            ingredients: ['Thịt gà', 'Gừng', 'Hành khô']),
        KitchenDish(
            id: 'd_dauphu',
            name: 'Đậu phụ sốt cà chua',
            ingredients: ['Đậu phụ', 'Cà chua', 'Hành lá']),
        KitchenDish(
            id: 'd_suon',
            name: 'Sườn xào chua ngọt',
            ingredients: ['Sườn non', 'Cà chua', 'Dứa']),
        KitchenDish(
            id: 'd_canhbi',
            name: 'Canh bí xanh tôm',
            ingredients: ['Bí xanh', 'Tôm']),
        KitchenDish(
            id: 'd_bo',
            name: 'Thịt bò xào ớt chuông',
            ingredients: ['Thịt bò', 'Ớt chuông', 'Tỏi']),
        KitchenDish(
            id: 'd_canhcua',
            name: 'Canh cua mồng tơi',
            ingredients: ['Cua đồng xay', 'Rau mồng tơi']),
        KitchenDish(
            id: 'd_tomrim',
            name: 'Tôm rim thịt',
            ingredients: ['Tôm', 'Thịt ba chỉ']),
        KitchenDish(
            id: 'd_caichip',
            name: 'Cải chíp xào nấm',
            ingredients: ['Cải chíp', 'Nấm hương']),
        KitchenDish(
            id: 'd_lauga',
            name: 'Lẩu gà lá é',
            ingredients: ['Gà ta', 'Lá é', 'Bún', 'Nấm']),
      ]);

    final monday = weekStartOf(hubNow());
    const week = [
      ['Cá kho tộ', 'Rau muống luộc', 'Canh chua'],
      ['Gà rang gừng', 'Đậu phụ sốt cà chua'],
      ['Sườn xào chua ngọt', 'Canh bí xanh tôm'],
      ['Thịt bò xào ớt chuông', 'Canh cua mồng tơi'],
      ['Tôm rim thịt', 'Cải chíp xào nấm'],
      ['Lẩu gà lá é'],
      <String>[],
    ];
    _menu
      ..clear()
      ..addAll({
        for (var i = 0; i < 7; i++)
          if (week[i].isNotEmpty)
            menuDayKey(monday.add(Duration(days: i))): {
              'toi': [...week[i]]
            },
      });
    _mealSlots
      ..clear()
      ..add('toi');

    _shoppingList
      ..clear()
      ..addAll(const [
        ShoppingItem(
          id: 'sh_1',
          name: 'Trứng gà ta',
          quantity: '1 vỉ',
          category: 'Thịt cá trứng',
          boughtBy: 'Bố Hùng',
          bought: true,
          addedBy: 'Trần Thị Mai',
        ),
        ShoppingItem(
          id: 'sh_2',
          name: 'Cua đồng xay',
          quantity: '500g',
          category: 'Thịt cá trứng',
          addedBy: 'Trần Thị Mai',
        ),
        ShoppingItem(
          id: 'sh_3',
          name: 'Thịt bò thăn',
          quantity: '300g',
          category: 'Thịt cá trứng',
          addedBy: 'Trần Thị Mai',
        ),
        ShoppingItem(
          id: 'sh_4',
          name: 'Rau mồng tơi',
          quantity: '2 bó',
          category: 'Rau củ quả',
          addedBy: 'Nguyễn Hùng',
        ),
      ]);

    _expenses
      ..clear()
      ..addAll(const [
        ExpenseRecord(
          id: 'inc_1',
          title: 'Đóng góp Quỹ sinh hoạt tháng 11 (Hùng & Mai)',
          amount: 24000000,
          category: 'Ngân sách',
          isShared: true,
          isIncome: true,
          date: '01/11',
          note: 'Quỹ cố định đầu tháng của 2 vợ chồng',
          familyId: 'fam-100',
          spaceOwner: AppSpace.family,
        ),
        ExpenseRecord(
          id: 'exp_1',
          title: 'Đi chợ & Bỉm sữa Bé Bắp',
          amount: 520000,
          category: 'Sinh hoạt',
          isShared: true,
          date: 'Hôm nay',
          note: 'Siêu thị WinMart gần nhà',
          familyId: 'fam-100',
          spaceOwner: AppSpace.family,
        ),
        ExpenseRecord(
          id: 'exp_2',
          title: 'Tiền điện & Nước tháng 11',
          amount: 1450000,
          category: 'Hóa đơn',
          isShared: true,
          date: 'Hôm qua',
          note: 'Thanh toán qua App ngân hàng',
          familyId: 'fam-100',
          spaceOwner: AppSpace.family,
        ),
        ExpenseRecord(
          id: 'exp_3',
          title: 'Cafe sáng gặp bạn bè',
          amount: 45000,
          category: 'Cá nhân',
          isShared: false,
          date: '24/11',
          note: 'Chi tiêu cá nhân riêng tư',
          spaceOwner: AppSpace.personal,
        ),
        ExpenseRecord(
          id: 'exp_4',
          title: 'Đóng Quỹ Khuyến Học Đại Tộc',
          amount: 1000000,
          category: 'Dòng họ',
          isShared: true,
          date: '20/11',
          note: 'Chuyển khoản Bác Cả Trưởng Họ',
          familyId: 'fam-100',
          spaceOwner: AppSpace.family,
        ),
        ExpenseRecord(
          id: 'clan_inc_1',
          title: 'Thu đóng góp Quỹ Họ & Khuyến Học năm 2026',
          amount: 32000000,
          category: 'Đóng góp theo đinh/hộ',
          isShared: false,
          isIncome: true,
          date: '10/11',
          note: 'Tổng hợp đóng góp của 16 hộ gia đình Chi 1 & Chi 2',
          spaceOwner: AppSpace.clan,
        ),
        ExpenseRecord(
          id: 'clan_exp_1',
          title: 'Sắm lễ & tu sửa đèn điện nhà thờ họ',
          amount: 3500000,
          category: 'Tu sửa từ đường',
          isShared: false,
          date: '18/11',
          note: 'Bác Cả và chú Tuấn nghiệm thu',
          spaceOwner: AppSpace.clan,
        ),
        ExpenseRecord(
          id: 'exp_oct_1',
          title: 'Đi chợ cả tháng 10',
          amount: 6400000,
          category: 'Sinh hoạt',
          isShared: true,
          date: '20/10',
          familyId: 'fam-100',
          spaceOwner: AppSpace.family,
        ),
        ExpenseRecord(
          id: 'exp_oct_2',
          title: 'Điện, nước, internet tháng 10',
          amount: 3100000,
          category: 'Hóa đơn',
          isShared: true,
          date: '15/10',
          familyId: 'fam-100',
          spaceOwner: AppSpace.family,
        ),
        ExpenseRecord(
          id: 'inc_oct_1',
          title: 'Đóng góp Quỹ sinh hoạt tháng 10',
          amount: 24000000,
          category: 'Ngân sách',
          isShared: true,
          isIncome: true,
          date: '01/10',
          familyId: 'fam-100',
          spaceOwner: AppSpace.family,
        ),
      ]);

    _recurringBills
      ..clear()
      ..addAll(const [
        RecurringBill(
          id: 'bill_1',
          title: 'Tiền Điện EVN Hộ Gia Đình',
          estimatedAmount: 1200000,
          dueDayOfMonth: 15,
          paidThisMonth: true,
          spaceOwner: AppSpace.family,
        ),
        RecurringBill(
          id: 'bill_2',
          title: 'Internet Cáp Quang & Truyền Hình',
          estimatedAmount: 265000,
          dueDayOfMonth: 28,
          paidThisMonth: false,
          spaceOwner: AppSpace.family,
        ),
        RecurringBill(
          id: 'bill_3',
          title: 'Phí Quản Lý & Gửi Xe Chung Cư',
          estimatedAmount: 1650000,
          dueDayOfMonth: 5,
          paidThisMonth: false,
          spaceOwner: AppSpace.family,
        ),
        RecurringBill(
          id: 'bill_4',
          title: 'Gói cước Di động & Lưu trữ cá nhân',
          estimatedAmount: 199000,
          dueDayOfMonth: 26,
          paidThisMonth: false,
          spaceOwner: AppSpace.personal,
        ),
      ]);

    _categoryBudgets
      ..clear()
      ..addAll({
        AppSpace.family.name: {'Sinh hoạt': 8000000, 'Hóa đơn': 3500000},
      });

    _loans
      ..clear()
      ..addAll(const [
        LoanRecord(
          id: 'loan_1',
          title: 'Khoản vay mua Căn hộ A12',
          lender: 'Vietcombank',
          originalAmount: 900000000,
          remainingAmount: 640000000,
          monthlyPayment: 8500000,
          dueDate: '05/12/2026',
          note:
              'Lãi suất ưu đãi 7.8%/năm, tự động trích nợ ngày 05 hàng tháng.',
          spaceOwner: AppSpace.family,
        ),
        LoanRecord(
          id: 'loan_2',
          title: 'Trả góp Laptop học tập Cháu Minh',
          lender: '0% Thẻ tín dụng',
          originalAmount: 19200000,
          remainingAmount: 9600000,
          monthlyPayment: 1600000,
          dueDate: '15/12/2026',
          note: 'Kỳ hạn 12 tháng, còn 6 kỳ cuối.',
          spaceOwner: AppSpace.family,
        ),
        LoanRecord(
          id: 'loan_3',
          title: 'Trả góp Đồng hồ thể thao cá nhân',
          lender: 'Thẻ tín dụng cá nhân',
          originalAmount: 9000000,
          remainingAmount: 3000000,
          monthlyPayment: 1500000,
          dueDate: '27/11/2026',
          note: 'Còn 2 kỳ thanh toán nữa là tất toán.',
          spaceOwner: AppSpace.personal,
        ),
      ]);

    _medicalVisits
      ..clear()
      ..add(
        const MedicalVisit(
          id: 'mv_1',
          personId: 'fm5',
          personName: 'Bà Nguyễn Thị Hoa',
          date: '12/11/2026',
          place: 'BV Bạch Mai, khoa Tim mạch',
          diagnosis: 'Tăng huyết áp độ 1, ổn định',
          note: 'Uống thuốc đều, ăn nhạt, tái khám sau 1 tháng',
          nextVisit: '12/12/2026',
        ),
      );

    _medicineStocks
      ..clear()
      ..addAll([
        MedicineStock(
          alarmId: 101,
          pillsLeft: 30,
          perDay: 1,
          countedAtIso: DateTime(2026, 11, 1).toIso8601String(),
        ),
        MedicineStock(
          alarmId: 102,
          pillsLeft: 60,
          perDay: 1,
          countedAtIso: DateTime(2026, 11, 20).toIso8601String(),
        ),
      ]);

    _vitals
      ..clear()
      ..addAll(const [
        VitalReading(
            id: 'vt_1',
            personId: 'fm5',
            personName: 'Bà Nguyễn Thị Hoa',
            kind: 'bp',
            value: 132,
            value2: 84,
            atIso: '2026-11-22T07:00:00.000'),
        VitalReading(
            id: 'vt_2',
            personId: 'fm5',
            personName: 'Bà Nguyễn Thị Hoa',
            kind: 'bp',
            value: 128,
            value2: 80,
            atIso: '2026-11-25T07:00:00.000'),
        VitalReading(
            id: 'vt_3',
            personId: 'fm5',
            personName: 'Bà Nguyễn Thị Hoa',
            kind: 'bp',
            value: 146,
            value2: 92,
            atIso: '2026-11-28T07:00:00.000'),
        VitalReading(
            id: 'vt_4',
            personId: 'fm5',
            personName: 'Bà Nguyễn Thị Hoa',
            kind: 'sugar',
            value: 6.1,
            atIso: '2026-11-27T06:30:00.000'),
        VitalReading(
            id: 'vt_5',
            personId: 'fm5',
            personName: 'Bà Nguyễn Thị Hoa',
            kind: 'weight',
            value: 52,
            atIso: '2026-11-20T06:30:00.000'),
      ]);

    _dietTags
      ..clear()
      ..addAll({
        'fm5': ['Ăn nhạt', 'Kiêng mỡ'],
        'fm4': ['Dị ứng tôm'],
      });

    _classSchedules
      ..clear()
      ..addAll(const [
        ClassSchedule(
          id: 'cls_1',
          personId: 'fm3',
          personName: 'Nguyễn Minh An',
          subject: 'Tiếng Anh',
          weekdays: [2, 4],
          time: '17:30',
          place: 'Trung tâm Apollo Cầu Giấy',
          driver: 'Trần Thị Mai',
          driverId: 'fm2',
          monthlyFee: 2400000,
        ),
        ClassSchedule(
          id: 'cls_2',
          personId: 'fm3',
          personName: 'Nguyễn Minh An',
          subject: 'Bơi',
          weekdays: [7],
          time: '08:00',
          place: 'Bể bơi Thủ Lệ',
          driver: 'Nguyễn Hùng',
          driverId: 'fm1',
        ),
      ]);

    _maintenanceLogs
      ..clear()
      ..addAll(const [
        MaintenanceLog(
            id: 'mt_1',
            vehicleId: 'veh_1',
            kind: 'Thay dầu',
            km: 31500,
            nextKm: 34500,
            date: '20/08/2026',
            cost: 1200000,
            note: 'Mazda Giải Phóng'),
        MaintenanceLog(
            id: 'mt_2',
            vehicleId: 'veh_2',
            kind: 'Thay dầu',
            km: 18500,
            nextKm: 21500,
            date: '02/11/2026',
            cost: 150000),
      ]);

    _appliances
      ..clear()
      ..addAll(const [
        HomeAppliance(
          id: 'ap_1',
          name: 'Điều hoà phòng khách',
          brand: 'Daikin 12000BTU',
          boughtDate: '10/05/2025',
          warrantyUntil: '10/05/2027',
          repairerName: 'Anh Tuấn điện lạnh',
          repairerPhone: '0912345678',
        ),
        HomeAppliance(
          id: 'ap_2',
          name: 'Máy giặt',
          brand: 'LG 9kg',
          boughtDate: '01/03/2023',
          warrantyUntil: '01/03/2025',
          repairerName: 'Chú Bình sửa máy giặt',
          repairerPhone: '0987654321',
        ),
      ]);

    _scholarshipSubmissions
      ..clear()
      ..add(
        const ScholarshipSubmission(
          id: 'ss_1',
          studentName: 'Nguyễn Minh An',
          personId: 'm8',
          category: 'hsg_huyen',
          achievement: 'môn Toán',
          schoolYear: '2025–2026',
          roundId: 'sr_2025',
          submittedBy: 'Trần Thị Mai',
          submittedById: 'm6',
          submittedAtIso: '2026-11-24T20:00:00.000',
        ),
      );

    _studentProfiles
      ..clear()
      ..add(
        const StudentProfile(
          personId: 'fm3',
          school: 'THCS Nghĩa Tân',
          className: '7A3',
          teacherName: 'Cô Phạm Thu Hà',
          teacherPhone: '0983111222',
        ),
      );

    _termResults
      ..clear()
      ..addAll(const [
        TermResult(
          id: 'tr_1',
          personId: 'fm3',
          schoolYear: '2025–2026',
          term: 'Học kỳ I',
          average: 8.4,
          rating: 'Tốt',
          note: 'Toán 9,0; Văn 7,8; Anh 8,6',
        ),
        TermResult(
          id: 'tr_2',
          personId: 'fm3',
          schoolYear: '2025–2026',
          term: 'Cả năm',
          average: 8.7,
          rating: 'Tốt',
          note: 'Học sinh giỏi cấp phường môn Toán',
        ),
      ]);

    _schoolFees
      ..clear()
      ..add(
        const SchoolFee(
          id: 'sf_1',
          personId: 'fm3',
          title: 'Học phí tiếng Anh Apollo',
          amount: 2400000,
          dueDate: '05/12/2026',
          repeat: 'monthly',
        ),
      );

    _scholarshipRounds
      ..clear()
      ..addAll(const [
        ScholarshipRound(
          id: 'sr_2024',
          schoolYear: '2024–2025',
          deadline: '01/03/2026',
          awardDate: '10/03/2026',
          closed: true,
        ),
        ScholarshipRound(
          id: 'sr_2025',
          schoolYear: '2025–2026',
          deadline: '28/02/2027',
          awardDate: '10/03/2027',
          fundCampaignId: 'fund_khuyenhoc',
        ),
      ]);

    _fundCampaigns
      ..clear()
      ..addAll(const [
        FundCampaign(
          id: 'fund_gioto',
          title: 'Giỗ Tổ 2027',
          goal: 20000000,
          deadline: '10/03/2027',
          mode: 'household',
          perUnit: 500000,
          createdAt: '2026-11-01T08:00:00.000',
        ),
        FundCampaign(
          id: 'fund_khuyenhoc',
          title: 'Khuyến học 2026',
          goal: 10000000,
          deadline: '31/12/2026',
          mode: 'free',
          createdAt: '2026-10-15T08:00:00.000',
        ),
      ]);

    _fundEntries
      ..clear()
      ..addAll(const [
        FundEntry(
          id: 'fe_1',
          campaignId: 'fund_gioto',
          kind: 'in',
          personName: 'Bác Cả Nguyễn Khắc Cường',
          amount: 1000000,
          units: 2,
          atIso: '2026-11-05T09:00:00.000',
          confirmedBy: 'Thủ quỹ',
        ),
        FundEntry(
          id: 'fe_2',
          campaignId: 'fund_gioto',
          kind: 'in',
          personName: 'Chú Tuấn',
          amount: 500000,
          units: 1,
          atIso: '2026-11-12T19:30:00.000',
          confirmedBy: 'Thủ quỹ',
        ),
        FundEntry(
          id: 'fe_3',
          campaignId: 'fund_gioto',
          kind: 'in',
          personName: 'Cô Lan',
          amount: 500000,
          units: 1,
          atIso: '2026-11-26T21:10:00.000',
          confirmed: false,
          note: 'Chuyển khoản qua mã QR',
        ),
        FundEntry(
          id: 'fe_4',
          campaignId: 'fund_gioto',
          kind: 'out',
          personName: 'Thủ quỹ',
          amount: 300000,
          note: 'Đặt cọc mâm lễ',
          atIso: '2026-11-20T10:00:00.000',
        ),
        FundEntry(
          id: 'fe_5',
          campaignId: 'fund_khuyenhoc',
          kind: 'in',
          personName: 'Anh Nguyễn Văn Nam',
          amount: 2000000,
          atIso: '2026-10-20T08:00:00.000',
          confirmedBy: 'Thủ quỹ',
        ),
      ]);

    _fundAccount = const FundAccount(
      bankBin: '970436',
      accountNo: '0011004567890',
      accountName: 'NGUYEN KHAC CUONG',
    );

    _vaultDocs
      ..clear()
      ..addAll(const [
        VaultDocument(
          id: 'v1',
          title: 'Căn Cước Công Dân (Nguyễn Hùng)',
          type: 'CCCD',
          encryptedSize: '1.2 MB · đã khoá',
          updatedAt: '12/10/2026',
          spaceOwner: 'PERSONAL',
          note: 'Số CCCD: 03008800**** • Cấp tại Cục CSQLHC về TTXH',
          expiryDate: '15/01/2027',
        ),
        VaultDocument(
          id: 'v6',
          title: 'Hộ chiếu Trần Thị Mai',
          type: 'Hộ chiếu',
          encryptedSize: '900 KB · đã khoá',
          updatedAt: '02/02/2020',
          spaceOwner: 'FAMILY',
          note: 'Cần làm lại trước chuyến đi Tết',
          expiryDate: '20/12/2026',
        ),
        VaultDocument(
          id: 'v2',
          title: 'Căn Cước Công Dân (Trần Thị Mai)',
          type: 'CCCD',
          encryptedSize: '1.1 MB · đã khoá',
          updatedAt: '12/10/2026',
          spaceOwner: 'FAMILY',
          note: 'Lưu bản chụp 2 mặt trong Két giấy tờ gia đình',
        ),
        VaultDocument(
          id: 'v3',
          title: 'Sổ Đỏ Nhà Đất Thổ Cư Căn hộ A12',
          type: 'Sổ Đỏ',
          encryptedSize: '4.8 MB · đã khoá',
          updatedAt: '05/08/2026',
          spaceOwner: 'FAMILY',
          note: 'Bản gốc cất trong két sắt tại phòng ngủ chính',
        ),
        VaultDocument(
          id: 'v4',
          title: 'Thẻ BHYT & Sổ Bệnh Án Ông Nội',
          type: 'BHYT',
          encryptedSize: '850 KB · đã khoá',
          updatedAt: '19/11/2026',
          spaceOwner: 'FAMILY',
          note:
              'Hồ sơ khám tim mạch BV Bạch Mai • Có uỷ quyền khẩn cấp cho người thân',
        ),
        VaultDocument(
          id: 'v5',
          title: 'Giấy tờ đất & Bản sao Sắc phong nhà thờ họ',
          type: 'Sắc phong',
          encryptedSize: '3.4 MB · đã khoá',
          updatedAt: '01/11/2026',
          spaceOwner: 'CLAN',
          note: 'Bản lưu trữ điện tử do Ban quản trị dòng họ bảo quản',
        ),
      ]);

    _vaultAuditLogs
      ..clear()
      ..add(
        const VaultAuditEntry(
          timestamp: 'Hôm nay 08:00',
          action: 'Tạo Két giấy tờ bảo mật trên thiết bị',
        ),
      );

    _emergencyGrant = EmergencyBreakGlassGrant(
      grantedToName: 'Trần Thị Mai',
      grantedToRelation: 'Vợ (Quản trị Quỹ)',
      active: false,
      expiresAt: hubNow().add(const Duration(hours: 24)),
    );

    _vaccines
      ..clear()
      ..addAll(const [
        VaccineShot(
          id: 'vac_1',
          memberName: 'Bé Bắp (18 tháng)',
          memberIds: ['fm4'],
          name: '6 trong 1 (Mũi nhắc lại 18 tháng)',
          scheduledDate: '12/09/2026',
          clinicNote: 'VNVC Trường Chinh • Không sốt sau tiêm',
          completed: true,
          spaceOwner: AppSpace.family,
        ),
        VaccineShot(
          id: 'vac_2',
          memberName: 'Bé Bắp (18 tháng)',
          memberIds: ['fm4'],
          name: 'Viêm não Nhật Bản (Mũi 2)',
          scheduledDate: '20/10/2026',
          clinicNote: 'VNVC Trường Chinh',
          completed: true,
          spaceOwner: AppSpace.family,
        ),
        VaccineShot(
          id: 'vac_3',
          memberName: 'Bé Bắp (18 tháng)',
          memberIds: ['fm4'],
          name: 'Sởi - Quai bị - Rubella (MMR II)',
          scheduledDate: '10/12/2026',
          clinicNote: 'Dự kiến đặt lịch sáng Thứ 5',
          completed: false,
          spaceOwner: AppSpace.family,
        ),
        VaccineShot(
          id: 'vac_4',
          memberName: 'Nguyễn Hùng',
          name: 'Tiêm phòng Cúm mùa hàng năm',
          scheduledDate: '28/11/2026',
          clinicNote: 'Phòng tiêm chủng gần cơ quan',
          completed: false,
          spaceOwner: AppSpace.personal,
        ),
      ]);

    _vehicles
      ..clear()
      ..addAll(const [
        VehicleRecord(
          id: 'veh_1',
          name: 'Mazda 3 Luxury',
          plate: '30G-882.91',
          driver: 'Bố Hùng',
          driverId: 'fm1',
          odometerKm: 34200,
          inspectionDue: '16/12/2026',
          insuranceDue: '01/03/2027',
          maintenanceNote:
              'Thay dầu định kỳ mốc 35,000 km tại Mazda Giải Phóng.',
          spaceOwner: AppSpace.family,
        ),
        VehicleRecord(
          id: 'veh_2',
          name: 'Honda Lead 125',
          plate: '29D2-514.20',
          driver: 'Mẹ Mai',
          driverId: 'fm2',
          kind: 'moto',
          odometerKm: 18900,
          inspectionDue: '',
          insuranceDue: '15/05/2027',
          maintenanceNote: 'Vừa thay dầu máy & dầu láp ở mốc 18,500 km.',
          spaceOwner: AppSpace.family,
        ),
        VehicleRecord(
          id: 'veh_3',
          name: 'Honda SH 150i (Đi làm)',
          plate: '29E1-776.12',
          driver: 'Nguyễn Hùng',
          driverId: 'fm1',
          kind: 'moto',
          odometerKm: 14500,
          inspectionDue: '',
          insuranceDue: '30/11/2026',
          maintenanceNote: 'Bảo dưỡng định kỳ 15,000 km.',
          spaceOwner: AppSpace.personal,
        ),
      ]);

    _sharedNotes
      ..clear()
      ..addAll(const [
        SharedNote(
          id: 'note_1',
          title: 'Mật Khẩu Wifi & Khoá Cửa Thông Minh',
          content:
              '• Wifi phòng khách: ToAmHungMai_5G / Pass: HungMai2026@\n• Mã cửa từ (Khách khẩn cấp): *#889922#',
          updatedBy: 'Nguyễn Hùng',
          spaceOwner: 'FAMILY',
          pinned: true,
          isSensitive: true,
        ),
        SharedNote(
          id: 'note_2',
          title: 'Số điện thoại Thợ Sửa Điện Nước & Bác Sĩ Nhi',
          content:
              '• Anh Toàn (Điện nước chung cư): 0988.112.334\n• BS. Minh (Phòng khám Nhi gần nhà): 0912.667.889',
          updatedBy: 'Trần Thị Mai',
          spaceOwner: 'FAMILY',
        ),
        SharedNote(
          id: 'note_3',
          title: 'Ghi chú cá nhân công việc',
          content: 'Chuẩn bị tài liệu kiểm tra sức khoẻ định kỳ tháng 12.',
          updatedBy: 'Nguyễn Hùng',
          spaceOwner: 'PERSONAL',
          pinned: true,
        ),
        SharedNote(
          id: 'note_4',
          title: 'Quy ước cúng giỗ & họp mặt cuối năm Đại Tộc',
          content:
              '• Giỗ tổ hàng năm tổ chức tập trung tại nhà thờ họ.\n• Mức đóng góp Quỹ Khuyến Học tuỳ tâm từ 500k/hộ.',
          updatedBy: 'Bác Cả Nguyễn Khắc Cường',
          spaceOwner: 'CLAN',
          pinned: true,
        ),
      ]);

    _examSchedules
      ..clear()
      ..add(
        const ExamSchedule(
          id: 'ex_1',
          studentName: 'Nguyễn Minh An',
          memberIds: ['fm3'],
          title: 'Thi học kỳ I',
          subject: 'Toán, Tiếng Anh',
          time: '07:30',
          examDate: '18/12/2026',
          notes: 'Ôn tập chương Hình học tam giác & Unit 4-6',
          spaceOwner: AppSpace.family,
        ),
      );

    _scholarshipAwards
      ..clear()
      ..addAll(const [
        ScholarshipAward(
          id: 'sch_1',
          studentName: 'Nguyễn Minh An',
          memberIds: ['m8'],
          category: 'hsg_huyen',
          achievement: 'môn Toán',
          schoolYear: '2024–2025',
          rewardAmount: 300000,
          claimed: true,
          spaceOwner: AppSpace.clan,
          roundId: 'sr_2024',
        ),
        ScholarshipAward(
          id: 'sch_2',
          studentName: 'Nguyễn Khắc Bảo',
          category: 'dai_hoc',
          achievement: 'Đại học Bách khoa Hà Nội',
          schoolYear: '2024–2025',
          rewardAmount: 1000000,
          claimed: true,
          spaceOwner: AppSpace.clan,
          roundId: 'sr_2024',
        ),
      ]);

    _seniorContacts
      ..clear()
      ..addAll(const [
        SeniorContact(
          id: 'sc_1',
          name: 'Nguyễn Hùng',
          relation: 'Con Trai',
          phone: '0987654321',
        ),
        SeniorContact(
          id: 'sc_2',
          name: 'Trần Thị Mai',
          relation: 'Con Dâu',
          phone: '0909112233',
        ),
      ]);

    _customEvents
      ..clear()
      ..addAll(const [
        CustomCalendarEvent(
          id: 'ev_4',
          title: 'Lễ Giỗ Tổ Đại Tộc',
          solarDate: SolarDate(day: 3, month: 12, year: 2026),
          lunarLabel: '25/10',
          isClanAnniversary: true,
          branch: 'Dòng họ',
          note: 'Nhà thờ Tổ Đông Sơn, 10:00',
          spaceOwner: AppSpace.clan,
          lunarDay: 25,
          lunarMonth: 10,
          repeatYearlyLunar: true,
        ),
        CustomCalendarEvent(
          id: 'ev_1',
          title: 'Họp trù bị Ban Trị Sự Dòng Họ',
          solarDate: SolarDate(day: 26, month: 11, year: 2026),
          lunarLabel: '17/10 Âm lịch • 19:30',
          isClanAnniversary: false,
          branch: 'Đại Tôn',
          note: 'Thống nhất lịch tu bổ nhà thờ họ & Quỹ Khuyến Học 2027',
          spaceOwner: AppSpace.clan,
        ),
        CustomCalendarEvent(
          id: 'ev_2',
          title: 'Bữa cơm cuối tuần mời Ông Bà sang chơi',
          solarDate: SolarDate(day: 29, month: 11, year: 2026),
          lunarLabel: '20/10 Âm lịch • 11:30',
          isClanAnniversary: false,
          branch: 'Gia Đình',
          note: 'Chuẩn bị lẩu gà lá é và đón Ông Bà lúc 10h sáng',
          spaceOwner: AppSpace.family,
        ),
        CustomCalendarEvent(
          id: 'ev_3',
          title: 'Khám sức khoẻ tổng quát định kỳ',
          solarDate: SolarDate(day: 27, month: 11, year: 2026),
          lunarLabel: '18/10 Âm lịch • 08:00',
          isClanAnniversary: false,
          branch: 'Cá Nhân',
          note: 'Nhịn ăn sáng trước khi xét nghiệm máu',
          spaceOwner: AppSpace.personal,
        ),
      ]);

    _initDefaultSpaceInstances();
    if (withDemoExtras ?? FamilyHubState.withDemoExtras) {
      _suppressGenealogyListener = true;
      _addDemoExtras();
      _suppressGenealogyListener = false;
    }
    _rebuildPersonRegistry();
    if (!isExploreMode) _scheduleInitialAlarms();
  }

  /// Add the large extra sample (demo_extras.dart) to a fresh state. The
  /// unit tests turn it off (test/flutter_test_config.dart) so they keep
  /// checking the small hand-written sample.
  static bool withDemoExtras = true;

  bool _suppressGenealogyListener = false;

  void _onGenealogyChanged() {
    if (_suppressGenealogyListener) return;
    _rebuildPersonRegistry();
    _invalidateComputedCaches();
    _persist();
    notifyListeners();
    if (!isExploreMode && !_localChanges.isClosed) _localChanges.add(null);
  }

  Timer? _persistDebounceTimer;

  @override
  void dispose() {
    _persistDebounceTimer?.cancel();
    genealogy.removeListener(_onGenealogyChanged);
    _localChanges.close();
    super.dispose();
  }

  /// Hydrates all state from local storage on app startup.
  /// When [enableFirstRunOnboarding] is true and no saved DB exists yet,
  /// enters the Onboarding Wizard so real users can create their own family or redeem an invite.
  Future<void> loadFromStorage({
    bool enableFirstRunOnboarding = false,
    String? signedInEmail,
  }) async {
    var migrationDone = true;
    var provincesMigrationDone = true;
    try {
      await alarmService.initialize();
      migrationDone =
          (await storage.readJson(migrationCleanSampleV1Key))?['done'] == true;
      provincesMigrationDone =
          (await storage.readJson(migrationProvinces34V1Key))?['done'] == true;
      var saved = await storage.readJson(storageKey);

      if (!migrationDone) {
        await alarmService.cancelAll().catchError((Object _) {});
        if (saved != null) {
          final rawAuth =
              saved['authAccount'] is Map ? saved['authAccount'] as Map : null;
          final hasCloudLink = (rawAuth?['cloudUid'] is String &&
                  (rawAuth!['cloudUid'] as String).isNotEmpty) ||
              (rawAuth?['cloudFamilyId'] is String &&
                  (rawAuth!['cloudFamilyId'] as String).isNotEmpty) ||
              (rawAuth?['cloudClanId'] is String &&
                  (rawAuth!['cloudClanId'] as String).isNotEmpty) ||
              (rawAuth?['familyId'] is String &&
                  (rawAuth!['familyId'] as String).isNotEmpty);
          final wasExplore = rawAuth?['isExploreMode'] == true;
          final wasNotOnboarded = rawAuth?['onboardingCompleted'] == false;
          if (!hasCloudLink && (wasExplore || wasNotOnboarded)) {
            await storage.deleteKey(storageKey);
            saved = null;
          }
        }
      }

      final demoSaved = await storage.readJson(demoStorageKey);
      if (demoSaved != null) {
        if ((!migrationDone || !provincesMigrationDone) && saved != null) {
          _applyJson(saved);
          if (_authAccount.isExploreMode) {
            _authAccount = _authAccount.copyWith(isExploreMode: false);
          }
          var changedRealSaved = false;
          if (!migrationDone) {
            _cleanLegacySampleOnUpgrade(signedInEmail: signedInEmail);
            changedRealSaved = true;
          }
          if (!provincesMigrationDone) {
            _rebuildPersonRegistry(preserveExisting: true);
            if (migrateLegacyProvinces(notify: false)) {
              changedRealSaved = true;
            }
          }
          if (changedRealSaved) {
            await storage.writeJson(storageKey, toJson());
          }
          _clearToEmptyState();
        }
        _applyJson(demoSaved);
        _authAccount = _authAccount.copyWith(
          isExploreMode: true,
          onboardingCompleted: true,
        );
      } else if (saved != null) {
        _applyJson(saved);
        if (_authAccount.isExploreMode) {
          _authAccount = _authAccount.copyWith(isExploreMode: false);
        }
        var changedRealSaved = false;
        if (!migrationDone) {
          _cleanLegacySampleOnUpgrade(signedInEmail: signedInEmail);
          changedRealSaved = true;
        }
        if (!provincesMigrationDone) {
          _rebuildPersonRegistry(preserveExisting: true);
          if (migrateLegacyProvinces(notify: false)) {
            changedRealSaved = true;
          }
        }
        if (changedRealSaved) {
          await storage.writeJson(storageKey, toJson());
        }
      } else if (enableFirstRunOnboarding) {
        _authAccount = _authAccount.copyWith(
          onboardingCompleted: false,
          isExploreMode: false,
        );
      }
      if (saved == null) {
        final devicePrefs = await storage.readJson(devicePrefsKey);
        if (devicePrefs != null) applyDevicePrefsJson(devicePrefs);
      }

      if (!migrationDone) {
        await storage.writeJson(migrationCleanSampleV1Key, {'done': true});
      }
      if (!provincesMigrationDone) {
        await storage.writeJson(migrationProvinces34V1Key, {'done': true});
      }

      if (_appSettings.launchInSeniorMode) {
        _isSeniorMode = true;
      }
      if (_appSettings.defaultStartupSpace != null) {
        _activeSpace = _appSettings.defaultStartupSpace!;
      }
      final egoTarget = myPersonId;
      if (egoTarget.isNotEmpty &&
          genealogy.members.any((m) => m.id == egoTarget)) {
        _suppressGenealogyListener = true;
        genealogy.setEgoMember(egoTarget);
        _suppressGenealogyListener = false;
      }
      _rebuildPersonRegistry(preserveExisting: true);
    } catch (_) {
      // Keep default empty state if storage is unavailable
    } finally {
      _hydrated = true;
      if (!isExploreMode) {
        if (!migrationDone) {
          await _rescheduleAllRealAlarms();
        } else {
          await _scheduleInitialAlarms();
        }
      }
      _invalidateComputedCaches();
      notifyListeners();
    }
  }

  void _cleanLegacySampleOnUpgrade({String? signedInEmail}) {
    const sampleEmail = 'hung.nguyen@familyhub.vn';
    const sampleHometowns = {
      'Xã Đông Sơn, Huyện Chương Mỹ, Hà Nội',
      'Xã Đông Sơn, Hà Nội',
    };
    const sampleHeadName = 'Bác Cả Nguyễn Khắc Cường';
    const sampleBranch = 'Chi 2';
    const samplePreface =
        'Cây có cội, nước có nguồn. Cuốn gia phả ghi lại công đức tổ tiên để con cháu đời sau biết cội rễ và gắn kết yêu thương.';

    final replacementEmail = signedInEmail?.trim() ?? '';
    if (_authAccount.email == sampleEmail) {
      _authAccount = _authAccount.copyWith(email: replacementEmail);
    }
    if (_userProfile.email == sampleEmail) {
      _userProfile = _userProfile.copyWith(email: replacementEmail);
    }
    if (_emergencyGrant.grantedToName == 'Trần Thị Mai' ||
        _emergencyGrant.grantedToName == 'Trần Thị Mai (Vợ)') {
      _emergencyGrant = EmergencyBreakGlassGrant(
        grantedToName: '',
        grantedToRelation: '',
        active: false,
        expiresAt: DateTime.fromMillisecondsSinceEpoch(0),
      );
    }
    SpaceSettings cleanSpace(SpaceSettings s) => s.copyWith(
          clanHometown: sampleHometowns.contains(s.clanHometown) ? '' : null,
          clanHeadName: s.clanHeadName == sampleHeadName ? '' : null,
          clanBranch: s.clanBranch == sampleBranch ? '' : null,
          genealogyBookPreface:
              s.genealogyBookPreface == samplePreface ? '' : null,
        );
    for (final sp in AppSpace.values) {
      final cur = _spaceSettings[sp];
      if (cur != null) _spaceSettings[sp] = cleanSpace(cur);
    }
    for (var i = 0; i < _spaceInstances.length; i++) {
      final inst = _spaceInstances[i];
      _spaceInstances[i] = inst.copyWith(settings: cleanSpace(inst.settings));
    }
    _suppressGenealogyListener = true;
    genealogy.clearHistory();
    _suppressGenealogyListener = false;
  }

  Future<void> _rescheduleAllRealAlarms() async {
    if (isExploreMode) return;
    await _scheduleInitialAlarms();
    for (final t in List<HouseholdTask>.from(_tasks)) {
      await _scheduleTaskReminder(t);
    }
    for (final ev in List<CustomCalendarEvent>.from(_customEvents)) {
      await _scheduleEventReminder(ev);
    }
    for (final doc in List<VaultDocument>.from(_vaultDocs)) {
      await _scheduleVaultDocReminders(doc);
    }
  }

  /// Xin quyền thông báo đúng lúc khi người dùng đặt nhắc thuốc/nhắc giờ hoặc
  /// bật công tắc thông báo; tuyệt đối không gọi trong [loadFromStorage],
  /// [applyRemoteJson], hoặc ở bản Dùng thử ([isExploreMode]).
  Future<bool> requestNotificationPermissionIfNeeded({
    bool force = false,
  }) async {
    if (isExploreMode) return false;
    try {
      if (await alarmService.hasNotificationPermission()) {
        _notificationPermissionRequested = true;
        return true;
      }
      if (!force && _notificationPermissionRequested) return false;
      _notificationPermissionRequested = true;
      final granted = await alarmService.requestNotificationPermission();
      if (granted) {
        onNotificationPermissionGranted?.call();
      }
      return granted;
    } catch (_) {
      return false;
    }
  }

  void _clearToEmptyState() {
    _careCache = null;
    _careCacheRevision = -1;
    _careCacheDayKey = null;
    _calendarCache.clear();
    _calendarCacheRevision = -1;
    _directLineCache = null;
    _directLineRev = -1;
    _inboxCacheRevision = -1;
    _inboxCacheTimeKey = null;
    _cachedInboxNotifications = null;

    _activeSpace = AppSpace.family;
    _isSeniorMode = false;
    _currentTabIndex = 0;
    _backendUrl = 'http://10.0.2.2:3000';
    _actingMemberId = null;
    _notificationPermissionRequested = false;
    _securityUnlockedUntil = null;
    _pendingCalendarIntent = null;
    _pendingNotebookModule = null;
    _hereWeather = null;
    _hereProvince = null;
    _lastLocationRefresh = null;
    _lastUserLat = null;
    _lastUserLng = null;
    _provinceWeather.clear();

    _authAccount = const AuthAccount();
    _accountPhotoUrl = null;
    _accountEpoch++;
    _accountPhotoImport = null;
    _cloudSessionExpired = false;
    _appSettings = const AppSettings();
    _userProfile = const UserProfileSettings();
    _clanEnabled = false;
    _spaceSettings
      ..clear()
      ..addAll(SpaceSettings.createDefaults());
    _spaceInstances.clear();
    _activeSpaceInstanceIds
      ..clear()
      ..[AppSpace.personal] = 'personal_default'
      ..[AppSpace.family] = 'family_default'
      ..[AppSpace.clan] = 'clan_default';
    _initDefaultSpaceInstances();
    _persons.clear();
    _spaceInvites.clear();
    _claimRequests.clear();

    _suppressGenealogyListener = true;
    genealogy.loadFromJson({
      'egoMemberId': '',
      'members': const <Map<String, dynamic>>[],
      'edges': const <Map<String, dynamic>>[],
      'history': const <Map<String, dynamic>>[],
    });
    _suppressGenealogyListener = false;

    _mergeSnapshots.clear();
    _treeChanges.clear();
    _tasks.clear();
    _plans.clear();
    _heritageArticles.clear();
    _careLastContactedIso.clear();
    _careSnoozedUntilIso.clear();
    _careMutedPersonIds.clear();
    _loveMessages.clear();
    _savedNotifications.clear();
    _readNotificationIds.clear();
    _archivedNotificationIds.clear();
    _snoozedNotificationUntilIso.clear();
    _familyMessages.clear();
    _invitations.clear();
    _eventRsvps.clear();
    _medicineDoses.clear();
    _medTakes.clear();
    _dishes.clear();
    _menu.clear();
    _mealSlots
      ..clear()
      ..add('toi');
    _shoppingList.clear();
    _expenses.clear();
    _recurringBills.clear();
    _categoryBudgets.clear();
    _loans.clear();
    _medicalVisits.clear();
    _medicineStocks.clear();
    _vitals.clear();
    _dietTags.clear();
    _classSchedules.clear();
    _maintenanceLogs.clear();
    _appliances.clear();
    _scholarshipSubmissions.clear();
    _studentProfiles.clear();
    _termResults.clear();
    _schoolFees.clear();
    _applianceRepairs.clear();
    _scholarshipRounds.clear();
    _splits.clear();
    _wheelOptions.clear();
    _fundCampaigns.clear();
    _fundEntries.clear();
    _fundAccount = const FundAccount();
    _vaultDocs.clear();
    _vaultAuditLogs.clear();
    _emergencyGrant = EmergencyBreakGlassGrant(
      grantedToName: '',
      grantedToRelation: '',
      active: false,
      expiresAt: DateTime.fromMillisecondsSinceEpoch(0),
    );
    _vaccines.clear();
    _vehicles.clear();
    _sharedNotes.clear();
    _examSchedules.clear();
    _scholarshipAwards.clear();
    _seniorContacts.clear();
    _sosLog.clear();
    _customEvents.clear();
  }

  Future<void> _persist() async {
    try {
      await storage.writeJson(_activeStorageKey, toJson());
    } catch (_) {}
  }

  /// Coalesces rapid consecutive mutations (300ms window) on SQLite to keep UI 60fps.
  void _schedulePersist() {
    if (storage is MemoryKeyValueStore) {
      unawaited(_persist());
      return;
    }
    _persistDebounceTimer?.cancel();
    _persistDebounceTimer = Timer(
      const Duration(milliseconds: 300),
      () => unawaited(_persist()),
    );
  }

  Future<void> flushPersistence() async {
    _persistDebounceTimer?.cancel();
    _persistDebounceTimer = null;
    await _persist();
  }

  void _commit() {
    _syncActiveSpaceInstance();
    _invalidateComputedCaches();
    _schedulePersist();
    notifyListeners();
    if (!isExploreMode && !_localChanges.isClosed) _localChanges.add(null);
  }

  // ==================== ĐỒNG BỘ ====================
  final StreamController<void> _localChanges =
      StreamController<void>.broadcast();

  /// Phát sau mỗi lần dữ liệu đổi trên máy này (mỗi `_commit`).
  /// Bộ đồng bộ nghe để gửi lên server.
  Stream<void> get localChanges => _localChanges.stream;

  /// Ghi dữ liệu nhận từ máy khác. [partial] chỉ chứa các khoá cần thay;
  /// khoá khác giữ nguyên. Có lưu xuống máy nhưng không phát
  /// [localChanges], nên không sinh thao tác gửi ngược.
  ///
  /// Dữ liệu hỏng (đọc lỗi) thì trả lại như cũ rồi ném lỗi tiếp cho bên gọi.
  void applyRemoteJson(
    Map<String, dynamic> partial, {
    SyncScope? scope,
    bool preserveLocalSelfAvatar = false,
  }) {
    final now = toJson();
    final hasVirtualGenealogy = partial.keys.any(clanVirtualRoutes.containsKey);
    final hasRealKeys =
        partial.keys.any((k) => !clanVirtualRoutes.containsKey(k));
    final hasMessageChange = partial.containsKey('familyMessages') ||
        partial.containsKey('directMessages');
    final familyMessagesBefore =
        hasMessageChange ? List<FamilyMessage>.from(_familyMessages) : null;
    final backup = jsonDecode(jsonEncode({
      for (final k in partial.keys)
        if (now.containsKey(k)) k: now[k],
      // Khoá ảo clanPersons/clanEdges/treeEdits không nằm trong toJson();
      // lưu kèm genealogy để hoàn tác trọn vẹn nếu lô dữ liệu lỗi giữa chừng.
      if (hasVirtualGenealogy && now.containsKey('genealogy'))
        'genealogy': now['genealogy'],
    })) as Map<String, dynamic>;
    final genealogyBefore =
        (hasVirtualGenealogy || partial.containsKey('genealogy'))
            ? genealogy.takeSnapshot()
            : null;
    final alarmsBefore = _alarmSnapshot(partial.keys);
    final hasPersons = partial.containsKey('persons');
    final personsBefore = hasPersons
        ? Map<String, PersonRecord>.from(_persons)
        : const <String, PersonRecord>{};
    final selfIdBefore = myPersonId;
    final selfBefore =
        (hasPersons && selfIdBefore.isNotEmpty) ? _persons[selfIdBefore] : null;
    try {
      if (hasRealKeys) {
        _applyJson(
          partial,
          partial: true,
          protectFundEntries: true,
          remoteScope: scope,
        );
      }
      if (hasVirtualGenealogy) {
        _applyRemoteVirtualGenealogy(partial);
      }
    } catch (_) {
      try {
        if (genealogyBefore != null) {
          _suppressGenealogyListener = true;
          try {
            genealogy.restoreSnapshot(genealogyBefore);
          } finally {
            _suppressGenealogyListener = false;
          }
        }
        final rollback = Map<String, dynamic>.from(backup);
        if (genealogyBefore != null) rollback.remove('genealogy');
        if (hasMessageChange) rollback.remove('familyMessages');
        if (rollback.isNotEmpty) {
          _applyJson(rollback, partial: true, rebuildPersons: hasRealKeys);
        }
        if (familyMessagesBefore != null) {
          _familyMessages
            ..clear()
            ..addAll(familyMessagesBefore);
        }
      } catch (_) {}
      _invalidateComputedCaches();
      rethrow;
    }
    if (hasPersons) {
      _syncProfileAndMembersFromRemotePersons(
        personsBefore: personsBefore,
        selfBefore: selfBefore,
        preserveLocalSelfAvatar: preserveLocalSelfAvatar,
      );
    }
    _reconcileAlarms(alarmsBefore, partial.keys);
    // Giữ bản sao cài đặt trong SpaceInstance khớp, kẻo mở lại app thì
    // bản cũ ghi đè lên cài đặt vừa nhận.
    _syncActiveSpaceInstance();
    _invalidateComputedCaches();
    _schedulePersist();
    notifyListeners();
  }

  static bool _touchesNonClanMember(
    RelationEdge edge,
    Map<String, ClanMember> byId,
    String clanSide,
  ) {
    final fromMember = byId[edge.from];
    if (fromMember != null && !isClanSide(fromMember.side, clanSide)) {
      return true;
    }
    final toMember = byId[edge.to];
    if (toMember != null && !isClanSide(toMember.side, clanSide)) {
      return true;
    }
    return false;
  }

  void _applyRemoteVirtualGenealogy(Map<String, dynamic> partial) {
    List<Map<String, dynamic>>? parseList(String key) {
      if (!partial.containsKey(key) || partial[key] == null) return null;
      final raw = partial[key];
      if (raw is! List) {
        throw FormatException('Expected List for $key');
      }
      return [
        for (final item in raw)
          item is Map
              ? Map<String, dynamic>.from(item)
              : throw FormatException('Expected Map item in $key'),
      ];
    }

    final persons = parseList('clanPersons');
    final edges = parseList('clanEdges');
    final edits = parseList('treeEdits');
    final clanSide = spaceSettings(AppSpace.clan).clanSide;

    final Set<String> removedPersons;
    if (persons != null) {
      final incomingIds = <String>{
        for (final p in persons)
          if (p['id'] is String && (p['id'] as String).isNotEmpty)
            p['id'] as String,
      };
      removedPersons = {
        for (final m in genealogy.members)
          if (isClanSide(m.side, clanSide) && !incomingIds.contains(m.id)) m.id,
      };
    } else {
      removedPersons = const {};
    }

    final Set<String> removedEdges;
    if (edges != null) {
      final byId = {for (final m in genealogy.members) m.id: m};
      final incomingEdgeIds = <String>{
        for (final e in edges) edgeDocId(e),
      };
      removedEdges = {
        for (final e in genealogy.edges)
          if (!_touchesNonClanMember(e, byId, clanSide) &&
              !incomingEdgeIds.contains(edgeDocId(e.toJson())))
            edgeDocId(e.toJson()),
      };
    } else {
      removedEdges = const {};
    }

    _suppressGenealogyListener = true;
    try {
      genealogy.mergeRemote(
        persons: persons,
        edges: edges,
        edits: edits,
        removedPersons: removedPersons,
        removedEdges: removedEdges,
        clanSide: clanSide,
      );
      final clanPid = myClanPersonId;
      if (isClanCloudBound &&
          genealogy.egoMemberId.isEmpty &&
          clanPid.isNotEmpty &&
          genealogy.findMember(clanPid) != null) {
        genealogy.setEgoMember(clanPid);
      }
    } finally {
      _suppressGenealogyListener = false;
    }
  }

  static bool _personProfileFieldsChanged(PersonRecord a, PersonRecord b) =>
      a.fullName != b.fullName ||
      a.nickname != b.nickname ||
      a.gender != b.gender ||
      a.birthDate != b.birthDate ||
      a.phone != b.phone ||
      a.province != b.province;

  static bool _shouldPreserveGenealogyProvince({
    required String gmProvince,
    required String? prevProvince,
    required String nextProvince,
  }) {
    final trimmedGm = gmProvince.trim();
    if (trimmedGm.isEmpty) return false;
    final resolvedGm =
        VietnamLocationCatalog.resolveCurrentProvinceName(trimmedGm);
    // Giữ nguyên nếu gia phả đang lưu chữ tự nhập (resolvedGm == null)
    // hoặc tên tỉnh lịch sử trước 7/2025 / khác chuẩn (trimmedGm != resolvedGm).
    if (resolvedGm == null || trimmedGm != resolvedGm) {
      return true;
    }
    if (prevProvince == null ||
        prevProvince.trim() == nextProvince.trim() ||
        resolvedGm == nextProvince.trim()) {
      return true;
    }
    final resolvedPrev =
        VietnamLocationCatalog.resolveCurrentProvinceName(prevProvince);
    if (resolvedPrev != resolvedGm) {
      return true;
    }
    return false;
  }

  void _syncProfileAndMembersFromRemotePersons({
    required Map<String, PersonRecord> personsBefore,
    required PersonRecord? selfBefore,
    bool preserveLocalSelfAvatar = false,
  }) {
    final pid = myPersonId;
    if (pid.isNotEmpty) {
      final selfAfter = _persons[pid];
      if (selfAfter != null) {
        final profileFieldsChanged = selfBefore == null ||
            _personProfileFieldsChanged(selfBefore, selfAfter);
        final avatarChanged = !preserveLocalSelfAvatar &&
            !_isClanStorageRef(selfAfter.avatarPath) &&
            ((selfBefore != null &&
                    selfBefore.avatarPath != selfAfter.avatarPath) ||
                (selfAfter.avatarPath != null &&
                    _userProfile.avatarPath != selfAfter.avatarPath) ||
                (selfAfter.avatarPath == null &&
                    _isFamilyStorageRef(_userProfile.avatarPath)));
        if (profileFieldsChanged || avatarChanged) {
          _userProfile = _userProfile.copyWith(
            fullName: profileFieldsChanged && selfAfter.fullName.isNotEmpty
                ? selfAfter.fullName
                : null,
            nickname: profileFieldsChanged ? selfAfter.nickname : null,
            gender: profileFieldsChanged
                ? (selfAfter.gender == PersonGender.other
                    ? null
                    : selfAfter.gender)
                : null,
            clearGender:
                profileFieldsChanged && selfAfter.gender == PersonGender.other,
            birthDate:
                profileFieldsChanged ? (selfAfter.birthDate ?? '') : null,
            phone: profileFieldsChanged ? selfAfter.phone : null,
            province: profileFieldsChanged ? selfAfter.province : null,
            avatarPath: avatarChanged ? selfAfter.avatarPath : null,
            clearAvatar: avatarChanged && selfAfter.avatarPath == null,
          );
          if (profileFieldsChanged && selfAfter.fullName.isNotEmpty) {
            _authAccount =
                _authAccount.copyWith(displayName: selfAfter.fullName);
          }
        }
      }
    }

    final changedIds = <String>{
      for (final p in _persons.values)
        if (personsBefore[p.id] == null ||
            personsBefore[p.id]!.fullName != p.fullName ||
            personsBefore[p.id]!.phone != p.phone ||
            personsBefore[p.id]!.province != p.province ||
            personsBefore[p.id]!.birthDate != p.birthDate ||
            personsBefore[p.id]!.avatarPath != p.avatarPath)
          p.id,
    };
    if (changedIds.isEmpty) return;

    final fam = _spaceSettings[AppSpace.family];
    if (fam != null) {
      var listChanged = false;
      final updatedMembers = fam.members.map((m) {
        final targetPid = m.effectivePersonId;
        if (!changedIds.contains(targetPid)) return m;
        final p = _persons[targetPid];
        if (p == null) return m;
        final nextName = p.fullName.isNotEmpty ? p.fullName : m.name;
        final nextPhone = p.phone;
        final nextProvince = p.province;
        final nextBirthDate = p.birthDate;
        final allowAvatar = !(preserveLocalSelfAvatar && targetPid == pid) &&
            !_isClanStorageRef(p.avatarPath) &&
            (p.avatarPath != null ||
                personsBefore[targetPid]?.avatarPath != null ||
                _isFamilyStorageRef(m.avatarPath));
        final nextAvatar = allowAvatar ? p.avatarPath : m.avatarPath;
        if (m.name == nextName &&
            m.phone == nextPhone &&
            m.province == nextProvince &&
            m.birthDate == nextBirthDate &&
            m.avatarPath == nextAvatar) {
          return m;
        }
        listChanged = true;
        return m.copyWith(
          name: nextName,
          phone: nextPhone,
          province: nextProvince,
          birthDate: nextBirthDate,
          clearBirthDate: nextBirthDate == null,
          avatarPath: nextAvatar,
          clearAvatar: nextAvatar == null,
        );
      }).toList();
      if (listChanged) {
        _spaceSettings[AppSpace.family] = fam.copyWith(members: updatedMembers);
      }
    }

    for (final id in changedIds) {
      final p = _persons[id];
      final gm = p == null ? null : genealogy.findMember(id);
      if (p != null && gm != null) {
        final allowPhone = id != pid || _userProfile.sharePhoneWithClan;
        final nextGender = p.gender == PersonGender.male
            ? 'male'
            : (p.gender == PersonGender.female ? 'female' : gm.gender);
        final nextName = p.fullName.isNotEmpty ? p.fullName : gm.name;
        final nextPhone = allowPhone ? p.phone : gm.phone;
        final keepExistingGmProvince = _shouldPreserveGenealogyProvince(
          gmProvince: gm.province,
          prevProvince: personsBefore[id]?.province,
          nextProvince: p.province,
        );
        final nextProvince = keepExistingGmProvince ? gm.province : p.province;
        if (gm.name != nextName ||
            gm.gender != nextGender ||
            gm.phone != nextPhone ||
            gm.province != nextProvince ||
            gm.birthDate != p.birthDate ||
            gm.birthYear != p.birthYear) {
          _suppressGenealogyListener = true;
          genealogy.updateMember(gm.copyWith(
            name: nextName,
            gender: nextGender,
            phone: nextPhone,
            province: nextProvince,
            birthDate: p.birthDate,
            clearBirthDate: p.birthDate == null,
            birthYear: p.birthYear,
            clearBirthYear: p.birthDate == null && p.birthYear == null,
          ));
          _suppressGenealogyListener = false;
        }
      }
    }
  }

  /// Chuỗi JSON của từng liều/việc/sự kiện/giấy tờ Két, chỉ cho các khoá có
  /// trong [keys]. Khoá: 'd:<alarmId>', 't:<id>', 'e:<id>', 'v:<id>'.
  Map<String, String> _alarmSnapshot(Iterable<String> keys) {
    final k = keys.toSet();
    return {
      if (k.contains('medicineDoses'))
        for (final d in _medicineDoses)
          'd:${d.alarmId}': jsonEncode(d.toJson()),
      if (k.contains('tasks'))
        for (final t in _tasks) 't:${t.id}': jsonEncode(t.toJson()),
      if (k.contains('customEvents'))
        for (final e in _customEvents) 'e:${e.id}': jsonEncode(e.toJson()),
      if (k.contains('vaultDocs'))
        for (final v in _vaultDocs) 'v:${v.id}': jsonEncode(v.toJson()),
    };
  }

  /// So với [before]: mục mất thì huỷ nhắc; mục mới hoặc đổi thì đặt lại.
  /// Lỗi của bộ nhắc bị bỏ qua.
  void _reconcileAlarms(Map<String, String> before, Iterable<String> keys) {
    if (isExploreMode) return;
    final after = _alarmSnapshot(keys);
    void swallow(Future<void> f) => unawaited(f.catchError((Object _) {}));
    for (final key in before.keys) {
      if (after.containsKey(key)) continue;
      final id = key.substring(2);
      if (key[0] == 'v') {
        swallow(_cancelVaultDocReminders(id));
        continue;
      }
      final alarmId = switch (key[0]) {
        'd' => int.tryParse(id),
        't' => _taskAlarmId(id),
        _ => _eventAlarmId(id),
      };
      if (alarmId != null) swallow(alarmService.cancelReminder(alarmId));
    }
    for (final entry in after.entries) {
      if (before[entry.key] == entry.value) continue;
      final id = entry.key.substring(2);
      try {
        switch (entry.key[0]) {
          case 'd':
            for (final d in _medicineDoses.reversed) {
              if ('${d.alarmId}' == id) {
                swallow(_rescheduleDose(d));
                break;
              }
            }
          case 't':
            for (final t in _tasks.reversed) {
              if (t.id == id) {
                unawaited(_scheduleTaskReminder(t));
                break;
              }
            }
          case 'v':
            for (final v in _vaultDocs.reversed) {
              if (v.id == id) {
                unawaited(_scheduleVaultDocReminders(v));
                break;
              }
            }
          default:
            for (final e in _customEvents.reversed) {
              if (e.id == id) {
                unawaited(_scheduleEventReminder(e));
                break;
              }
            }
        }
      } catch (_) {}
    }
  }

  // ==================== NHÀ & HỌ TRÊN SERVER ====================

  /// Đã vào một nhà trên server (CloudFamilyService).
  bool get isCloudBound => _authAccount.cloudFamilyId != null;
  String? get cloudFamilyId => _authAccount.cloudFamilyId;

  /// Đã vào một họ trên server (CloudClanService).
  bool get isClanCloudBound =>
      _authAccount.cloudClanId != null && _authAccount.cloudClanId!.isNotEmpty;
  String? get cloudClanId => _authAccount.cloudClanId;

  /// Đã gắn với ít nhất một không gian trên server (nhà hoặc họ).
  bool get isAnyCloudBound => isCloudBound || isClanCloudBound;

  /// Nguồn chuẩn duy nhất cho mã người của chủ tài khoản trên máy.
  String get myPersonId {
    final cloud = _authAccount.cloudPersonId;
    if (cloud != null && cloud.isNotEmpty) return cloud;
    final claimed = _authAccount.claimedPersonId;
    if (claimed != null && claimed.isNotEmpty) return claimed;
    if (_userProfile.linkedGenealogyMemberId.isNotEmpty) {
      return _userProfile.linkedGenealogyMemberId;
    }
    final fmSelfPid = _spaceSettings[AppSpace.family]
        ?.members
        .where((m) => m.id == 'fm_self')
        .firstOrNull
        ?.personId;
    if (fmSelfPid != null && fmSelfPid.isNotEmpty) return fmSelfPid;
    if (!isCloudBound &&
        isClanCloudBound &&
        (_authAccount.cloudClanPersonId?.isNotEmpty ?? false)) {
      return _authAccount.cloudClanPersonId!;
    }
    return '';
  }

  /// Mã người của chủ tài khoản trong Dòng họ.
  String get myClanPersonId {
    if (isClanCloudBound &&
        (_authAccount.cloudClanPersonId?.isNotEmpty ?? false)) {
      return _authAccount.cloudClanPersonId!;
    }
    if (_userProfile.linkedGenealogyMemberId.isNotEmpty) {
      return _userProfile.linkedGenealogyMemberId;
    }
    return myPersonId;
  }

  /// Gắn máy với tài khoản trên server: từ giờ người dùng máy là [personId]
  /// và không đổi "Ai đang dùng máy" được nữa. Chỉ lưu trên máy.
  void bindCloudIdentity({
    required String uid,
    required String personId,
    required SpaceAccessLevel level,
    required String familyId,
    String? cloudLevel,
    String? memberName,
  }) {
    _authAccount = _authAccount.copyWith(
      cloudUid: uid,
      cloudPersonId: personId,
      cloudFamilyId: familyId,
      cloudLevel: cloudLevel ?? cloudLevelOf(level),
      claimedPersonId: personId,
    );
    final trimmedMemberName = memberName?.trim() ?? '';
    final nextProfileName =
        _userProfile.fullName.trim().isEmpty && trimmedMemberName.isNotEmpty
            ? trimmedMemberName
            : null;
    _userProfile = _userProfile.copyWith(
      linkedGenealogyMemberId: personId,
      fullName: nextProfileName,
    );
    final fam = _spaceSettings[AppSpace.family];
    if (fam != null &&
        fam.members.any((m) => m.id == 'fm_self' && m.personId != personId)) {
      _spaceSettings[AppSpace.family] = fam.copyWith(
        members: [
          for (final m in fam.members)
            m.id == 'fm_self' ? m.copyWith(personId: personId) : m,
        ],
      );
    }
    for (var i = 0; i < _spaceInstances.length; i++) {
      final inst = _spaceInstances[i];
      if (inst.type == AppSpace.family &&
          inst.settings.members
              .any((m) => m.id == 'fm_self' && m.personId != personId)) {
        _spaceInstances[i] = inst.copyWith(
          settings: inst.settings.copyWith(
            members: [
              for (final m in inst.settings.members)
                m.id == 'fm_self' ? m.copyWith(personId: personId) : m,
            ],
          ),
        );
      }
    }
    if (genealogy.findMember(personId) != null) {
      _suppressGenealogyListener = true;
      genealogy.setEgoMember(personId);
      _suppressGenealogyListener = false;
    }
    final seedName = _userProfile.fullName.trim().isNotEmpty
        ? _userProfile.fullName.trim()
        : trimmedMemberName;
    if (personId.isNotEmpty &&
        !_persons.containsKey(personId) &&
        seedName.isNotEmpty) {
      _persons[personId] = PersonRecord(
        id: personId,
        fullName: seedName,
        nickname: _userProfile.nickname,
        gender: _userProfile.gender ?? PersonGender.other,
        birthDate:
            _userProfile.birthDate.isEmpty ? null : _userProfile.birthDate,
        birthYear: int.tryParse(_userProfile.birthDate.split('/').last),
        phone: _userProfile.phone,
        province: _userProfile.province,
        bloodType: _userProfile.bloodType,
        isAlive: true,
        lifecycleStatus: PersonLifecycleStatus.claimed,
        claimedByAccountId: _authAccount.id,
      );
    }
    _actingMemberId = null;
    _changedWithoutSync();
  }

  /// Gắn máy với tài khoản cấp `senior` từ mã mời trên server: đặt đúng
  /// `cloudLevel = 'senior'`, bật Chế độ Người cao tuổi và hoàn tất màn chào
  /// không tạo sổ mẫu/ngầm. Không phát [localChanges].
  void enterSeniorFromCloudInvite({
    required String uid,
    required String personId,
    required String familyId,
    String? memberName,
  }) {
    bindCloudIdentity(
      uid: uid,
      personId: personId,
      level: accessLevelOfCloud('senior'),
      familyId: familyId,
      cloudLevel: 'senior',
      memberName: memberName,
    );
    _authAccount = _authAccount.copyWith(
      provider: AuthProviderType.seniorQr,
      isVerified: true,
      onboardingCompleted: true,
      isExploreMode: false,
      lastLoginAtIso: hubNow().toIso8601String(),
    );
    _isSeniorMode = true;
    _appSettings = _appSettings.copyWith(launchInSeniorMode: true);
    unawaited(storage.deleteKey(demoStorageKey).catchError((Object _) {}));
    _changedWithoutSync();
  }

  /// Gắn máy với Dòng họ trên server (cô lập hoàn toàn với thông tin nhà).
  void bindCloudClan({
    required String uid,
    required String clanId,
    String? personId,
    required SpaceAccessLevel level,
    List<String> duties = const [],
    String branchKey = '',
    String? memberName,
  }) {
    final trimmedPid =
        (personId != null && personId.isNotEmpty) ? personId : null;
    final trimmedMemberName = memberName?.trim() ?? '';
    final nextAuthDisplay =
        _authAccount.displayName.trim().isEmpty && trimmedMemberName.isNotEmpty
            ? trimmedMemberName
            : null;
    _authAccount = _authAccount.copyWith(
      cloudUid: uid,
      cloudClanId: clanId,
      cloudClanPersonId: trimmedPid,
      cloudClanLevel: cloudClanLevelOf(level),
      cloudClanDuties: List<String>.unmodifiable(duties),
      cloudClanBranchKey: branchKey,
      displayName: nextAuthDisplay,
    );
    final nextProfileName =
        _userProfile.fullName.trim().isEmpty && trimmedMemberName.isNotEmpty
            ? trimmedMemberName
            : null;
    final nextLinkedId =
        _userProfile.linkedGenealogyMemberId.isEmpty && trimmedPid != null
            ? trimmedPid
            : null;
    if (nextProfileName != null || nextLinkedId != null) {
      _userProfile = _userProfile.copyWith(
        fullName: nextProfileName,
        linkedGenealogyMemberId: nextLinkedId,
      );
    }
    _clanEnabled = true;
    if (spacesOfType(AppSpace.clan).isEmpty) {
      final clanInstanceId =
          _activeSpaceInstanceIds[AppSpace.clan] ?? 'clan_default';
      _activeSpaceInstanceIds[AppSpace.clan] = clanInstanceId;
      _spaceInstances.add(SpaceInstance(
        id: clanInstanceId,
        type: AppSpace.clan,
        settings: _spaceSettings[AppSpace.clan]!,
      ));
    }
    final clanPid = myClanPersonId;
    if (clanPid.isNotEmpty &&
        genealogy.egoMemberId.isEmpty &&
        genealogy.findMember(clanPid) != null) {
      _suppressGenealogyListener = true;
      try {
        genealogy.setEgoMember(clanPid);
      } finally {
        _suppressGenealogyListener = false;
      }
    }
    final seedName = _userProfile.fullName.trim().isNotEmpty
        ? _userProfile.fullName.trim()
        : trimmedMemberName;
    if (clanPid.isNotEmpty &&
        !_persons.containsKey(clanPid) &&
        seedName.isNotEmpty) {
      _persons[clanPid] = PersonRecord(
        id: clanPid,
        fullName: seedName,
        nickname: _userProfile.nickname,
        gender: _userProfile.gender ?? PersonGender.other,
        birthDate:
            _userProfile.birthDate.isEmpty ? null : _userProfile.birthDate,
        birthYear: int.tryParse(_userProfile.birthDate.split('/').last),
        phone: _userProfile.phone,
        province: _userProfile.province,
        bloodType: _userProfile.bloodType,
        isAlive: true,
        lifecycleStatus: PersonLifecycleStatus.claimed,
        claimedByAccountId: _authAccount.id,
      );
    }
    _actingMemberId = null;
    _changedWithoutSync();
  }

  /// Đặt "Tôi trên cây gia phả" sang [myClanPersonId] khi cây họ vừa tải mà
  /// chưa có egoMemberId, không phát [localChanges].
  void ensureClanEgoIfEmpty() {
    final clanPid = myClanPersonId;
    if (!isClanCloudBound ||
        genealogy.egoMemberId.isNotEmpty ||
        clanPid.isEmpty ||
        genealogy.findMember(clanPid) == null) {
      return;
    }
    _suppressGenealogyListener = true;
    try {
      genealogy.setEgoMember(clanPid);
    } finally {
      _suppressGenealogyListener = false;
    }
    _changedWithoutSync();
  }

  /// Gỡ nút đại diện rỗng do máy tự tạo lúc lập sổ khi vừa ghép vào đúng
  /// người có sẵn trên cây gia phả của họ trên server. Không phát [localChanges].
  void removeLocalSoloGenealogyMember(String personId) {
    final m = genealogy.findMember(personId);
    if (m == null) return;
    if (m.parentId != null ||
        m.motherId != null ||
        m.spouseId != null ||
        m.childrenIds.isNotEmpty) {
      return;
    }
    if (genealogy.edges.any((e) => e.from == personId || e.to == personId)) {
      return;
    }
    if (genealogy.members.any((o) =>
        o.id != personId &&
        (o.parentId == personId ||
            o.motherId == personId ||
            o.spouseId == personId ||
            o.childrenIds.contains(personId)))) {
      return;
    }
    final gJson = genealogy.toJson();
    final members = (gJson['members'] as List<dynamic>?)
            ?.where((x) => x is Map && x['id']?.toString() != personId)
            .toList() ??
        const [];
    final history = (gJson['history'] as List<dynamic>?)
            ?.where((h) => h is Map && h['personId']?.toString() != personId)
            .toList() ??
        const [];
    _suppressGenealogyListener = true;
    try {
      genealogy.loadFromJson({
        ...gJson,
        'egoMemberId':
            genealogy.egoMemberId == personId ? '' : genealogy.egoMemberId,
        'members': members,
        'history': history,
      });
    } finally {
      _suppressGenealogyListener = false;
    }
    _changedWithoutSync();
  }

  /// Gửi yêu cầu nhận hồ sơ trên cây gia phả của họ để quản trị duyệt.
  ProfileClaimRequest submitClanClaimRequest({
    required String targetPersonId,
    required String targetPersonName,
    required String requesterAccountId,
    required String requesterName,
    String requesterPhone = '',
    String matchReason = '',
  }) {
    final existing = _claimRequests.where((c) =>
        c.spaceType == AppSpace.clan &&
        c.status == ClaimRequestStatus.pending &&
        c.targetPersonId == targetPersonId &&
        c.requesterAccountId == requesterAccountId);
    if (existing.isNotEmpty) return existing.first;
    final req = ProfileClaimRequest(
      id: _newUniqueId('claim', _claimRequests.map((c) => c.id)),
      spaceInstanceId: activeSpaceInstanceId(AppSpace.clan),
      spaceType: AppSpace.clan,
      targetPersonId: targetPersonId,
      targetPersonName: targetPersonName,
      requesterName: requesterName.trim(),
      requesterPhone: requesterPhone.trim(),
      requesterAccountId: requesterAccountId,
      matchReason: matchReason.isNotEmpty
          ? matchReason
          : appL10n.claimMatchInTree(targetPersonName),
      status: ClaimRequestStatus.pending,
      createdAtIso: hubNow().toIso8601String(),
    );
    _claimRequests.insert(0, req);
    _commit();
    return req;
  }

  bool _cloudSessionExpired = false;
  bool get cloudSessionExpired => _cloudSessionExpired;

  void setCloudSessionExpired(bool value) {
    if (_cloudSessionExpired == value) return;
    _cloudSessionExpired = value;
    notifyListeners();
  }

  String? _accountPhotoUrl;

  /// Ảnh của tài khoản Google đang đăng nhập (không lưu xuống máy).
  String? get accountPhotoUrl => _accountPhotoUrl;
  bool get canUseAccountPhoto =>
      canEditMyAvatar && (_accountPhotoUrl?.isNotEmpty ?? false);
  Future<void>? _accountPhotoImport;

  /// Tăng mỗi khi dọn sạch tài khoản trên máy (đăng xuất); việc tải ảnh
  /// đang dở của tài khoản trước sẽ bị bỏ.
  int _accountEpoch = 0;

  /// Tải ảnh tài khoản Google về làm ảnh đại diện (nén, lưu như ảnh tự chọn).
  /// [onlyIfEmpty]: chỉ đặt khi người dùng chưa có ảnh, để không bao giờ ghi
  /// đè ảnh người dùng tự đặt.
  Future<String?> importAccountPhoto({
    bool onlyIfEmpty = false,
    CloudMediaService? media,
  }) async {
    final url = _accountPhotoUrl;
    if (url == null || url.isEmpty || !canEditMyAvatar) return null;
    final epoch = _accountEpoch;
    bool hasOwnPhoto() => _userProfile.avatarPath?.isNotEmpty ?? false;
    bool stillValid() =>
        epoch == _accountEpoch &&
        _accountPhotoUrl == url &&
        (!onlyIfEmpty || (!hasOwnPhoto() && !isAnyCloudBound));
    if (!stillValid()) return null;
    final bytes = await RemoteImageFetcher.fetch(url);
    if (bytes == null || bytes.isEmpty || !stillValid()) return null;
    return updateMyAvatarFromBytes(bytes,
        media: media, shouldCommit: stillValid);
  }

  /// Lần đầu đăng nhập Google mà chưa có ảnh: lấy ảnh Google về, một lần.
  /// Chỉ chạy khi máy chưa gắn nhà/họ trên máy chủ: khi đã gắn, ảnh trên
  /// máy chủ (có thể người dùng tự đặt ở máy khác) là ảnh thật, không đè.
  void _maybeImportAccountPhotoOnce() {
    if (_accountPhotoImport != null ||
        isExploreMode ||
        isAnyCloudBound ||
        _authAccount.googlePhotoImported ||
        _authAccount.provider != AuthProviderType.google ||
        !canUseAccountPhoto) {
      return;
    }
    if (_userProfile.avatarPath?.isNotEmpty ?? false) {
      // Đã có ảnh tự đặt: coi như đã quyết, không bao giờ tự lấy nữa.
      _markAccountPhotoDecided();
      return;
    }
    final epoch = _accountEpoch;
    _accountPhotoImport = () async {
      try {
        final ref = await importAccountPhoto(onlyIfEmpty: true);
        if (ref != null && epoch == _accountEpoch) {
          _markAccountPhotoDecided();
        }
      } catch (_) {
      } finally {
        _accountPhotoImport = null;
      }
    }();
  }

  void _markAccountPhotoDecided() {
    if (_authAccount.googlePhotoImported) return;
    _authAccount = _authAccount.copyWith(googlePhotoImported: true);
    _changedWithoutSync();
  }

  /// Chờ lần tự lấy ảnh Google đang chạy (dùng trong test).
  @visibleForTesting
  Future<void> waitAccountPhotoImport() async => _accountPhotoImport;

  void syncFromFirebaseUser(AuthUser? user) {
    if (user == null) return;
    if (isAnyCloudBound &&
        _authAccount.cloudUid != null &&
        _authAccount.cloudUid!.isNotEmpty &&
        _authAccount.cloudUid != user.uid) {
      return;
    }
    _accountPhotoUrl = user.photoUrl;
    final provider = user.providers.contains('google.com')
        ? AuthProviderType.google
        : ((_authAccount.cloudLevel == 'senior' ||
                _authAccount.provider == AuthProviderType.seniorQr)
            ? AuthProviderType.seniorQr
            : AuthProviderType.email);
    final email = user.email?.trim() ?? '';
    final fbName = user.displayName?.trim() ?? '';
    final profileName = _userProfile.fullName.trim();
    final nextDisplayName = profileName.isNotEmpty ? profileName : fbName;
    final verified = user.emailVerified ||
        provider == AuthProviderType.google ||
        provider == AuthProviderType.seniorQr;

    final authChanged = _authAccount.id != user.uid ||
        _authAccount.cloudUid != user.uid ||
        _authAccount.provider != provider ||
        _authAccount.email != email ||
        _authAccount.displayName != nextDisplayName ||
        _authAccount.isVerified != verified;
    final profileChanged = _userProfile.email != email;

    if (!authChanged && !profileChanged) {
      _maybeImportAccountPhotoOnce();
      return;
    }

    if (authChanged) {
      _authAccount = _authAccount.copyWith(
        id: user.uid,
        cloudUid: user.uid,
        provider: provider,
        email: email,
        displayName: nextDisplayName,
        isVerified: verified,
        lastLoginAtIso: hubNow().toIso8601String(),
      );
    }
    if (profileChanged) {
      _userProfile = _userProfile.copyWith(email: email);
    }
    if (!_authAccount.onboardingCompleted && !isAnyCloudBound) {
      _syncActiveSpaceInstance();
      _invalidateComputedCaches();
      notifyListeners();
    } else {
      _changedWithoutSync();
    }
    _maybeImportAccountPhotoOnce();
  }

  void unbindCloudIdentity() {
    _authAccount = _authAccount.copyWith(clearFamilyCloud: true);
    if (!isAnyCloudBound) _cloudSessionExpired = false;
    _changedWithoutSync();
  }

  void unbindCloudClanIdentity() {
    _authAccount = _authAccount.copyWith(clearClanCloud: true);
    if (!isAnyCloudBound) _cloudSessionExpired = false;
    _changedWithoutSync();
  }

  /// Quyền trong app đổi sang quyền lưu trên server.
  static String cloudLevelOf(SpaceAccessLevel level) =>
      level == SpaceAccessLevel.admin ? 'admin' : 'member';

  /// Quyền lưu trên server đổi sang quyền trong app. App chưa có mức riêng
  /// cho 'senior' nên coi như thành viên.
  static SpaceAccessLevel accessLevelOfCloud(String? level) =>
      level == 'admin' ? SpaceAccessLevel.admin : SpaceAccessLevel.member;

  /// Quyền của Dòng họ đổi sang chuỗi lưu trên server.
  static String cloudClanLevelOf(SpaceAccessLevel level) => switch (level) {
        SpaceAccessLevel.admin => 'admin',
        SpaceAccessLevel.manager => 'manager',
        SpaceAccessLevel.viewer => 'viewer',
        SpaceAccessLevel.member => 'member',
      };

  /// Quyền Dòng họ trên server đổi sang quyền trong app.
  static SpaceAccessLevel clanAccessLevelOfCloud(String? level) =>
      switch (level) {
        'admin' => SpaceAccessLevel.admin,
        'manager' => SpaceAccessLevel.manager,
        'viewer' => SpaceAccessLevel.viewer,
        _ => SpaceAccessLevel.member,
      };

  /// Quyền trong Gia đình khi đã gắn tài khoản trên server.
  SpaceAccessLevel get cloudAccessLevel =>
      accessLevelOfCloud(_authAccount.cloudLevel);

  /// Vai trò dòng họ hiện tại (đọc từ tài khoản server khi đã gắn họ).
  ClanRole get clanRole {
    if (isClanCloudBound) {
      return ClanRole(
        uid: _authAccount.cloudUid ?? '',
        level: cloudClanLevelOf(
          clanAccessLevelOfCloud(_authAccount.cloudClanLevel),
        ),
        duties: _authAccount.cloudClanDuties.toSet(),
        branchKey: _authAccount.cloudClanBranchKey,
        personId: myClanPersonId,
      );
    }
    return ClanRole(
      uid: _authAccount.cloudUid ?? '',
      level: currentAccessLevel(AppSpace.clan).name,
      duties: {
        for (final d in ClanDuty.values)
          if (hasClanDuty(d)) d.name,
      },
      branchKey: branchKeyOf(myClanBranch),
      personId: myClanPersonId,
    );
  }

  /// Mức hiển thị trong danh sách thành viên của một mức trên server.
  /// 'senior' (người cần chăm sóc) hiện như "Chỉ xem".
  static SpaceAccessLevel displayLevelOfCloud(String level) => switch (level) {
        'admin' => SpaceAccessLevel.admin,
        'senior' => SpaceAccessLevel.viewer,
        _ => SpaceAccessLevel.member,
      };

  /// Cập nhật tên của chính chủ tài khoản từ `members/{uid}.name` trên
  /// server (hoặc tên đã sửa trên máy không ghi trực tiếp được lúc mất mạng)
  /// vào hồ sơ, tài khoản, PersonRecord, danh sách thành viên và cây gia phả
  /// mà không phát [localChanges].
  void applyRemoteMemberSelfName(
    String name, {
    AppSpace space = AppSpace.family,
  }) {
    final n = name.trim();
    if (n.isEmpty) return;
    final famPid = myPersonId;
    final clanPid = myClanPersonId;
    final pids = <String>{
      if (famPid.isNotEmpty) famPid,
      if (space == AppSpace.clan && clanPid.isNotEmpty) clanPid,
      if (space == AppSpace.family && isClanCloudBound && clanPid.isNotEmpty)
        clanPid,
    };
    var hasMismatch = _userProfile.fullName.trim() != n ||
        _authAccount.displayName.trim() != n;
    if (!hasMismatch) {
      for (final pid in pids) {
        final personBefore = _persons[pid];
        if (personBefore == null || personBefore.fullName.trim() != n) {
          hasMismatch = true;
          break;
        }
        final hasSpaceMismatch = _spaceInstances.any((inst) =>
                inst.settings.members.any(
                    (m) => m.effectivePersonId == pid && m.name.trim() != n)) ||
            _spaceSettings.values.any((s) => s.members
                .any((m) => m.effectivePersonId == pid && m.name.trim() != n));
        if (hasSpaceMismatch) {
          hasMismatch = true;
          break;
        }
        final treeMember = genealogy.findMember(pid);
        if (treeMember != null && treeMember.name.trim() != n) {
          hasMismatch = true;
          break;
        }
      }
    }
    if (!hasMismatch) return;
    if (_userProfile.fullName.trim() != n) {
      _userProfile = _userProfile.copyWith(fullName: n);
    }
    if (_authAccount.displayName.trim() != n) {
      _authAccount = _authAccount.copyWith(displayName: n);
    }
    for (final pid in pids) {
      syncPersonFields(personId: pid, fullName: n);
    }
    _changedWithoutSync();
  }

  static bool _isFamilyStorageRef(String? ref) =>
      isStorageRef(ref) && extractStoragePath(ref!).startsWith('families/');

  static bool _isClanStorageRef(String? ref) =>
      isStorageRef(ref) && extractStoragePath(ref!).startsWith('clans/');

  /// Cập nhật `avatarPath` cho chính chủ tài khoản từ `members/{uid}.avatarPath`
  /// trên server mà không phát [localChanges].
  void applyRemoteMemberSelfAvatar(
    String? avatarPath, {
    AppSpace space = AppSpace.family,
  }) {
    final normalized = avatarPath != null && avatarPath.trim().isNotEmpty
        ? avatarPath.trim()
        : null;
    if (space == AppSpace.family) {
      if (_isClanStorageRef(normalized)) return;
      final famPid = myPersonId;
      var changed = _userProfile.avatarPath != normalized;
      if (changed) {
        _userProfile = _userProfile.copyWith(
          avatarPath: normalized,
          clearAvatar: normalized == null,
        );
      }
      if (famPid.isNotEmpty) {
        final curPerson = _persons[famPid];
        final curFamMember = spaceSettings(AppSpace.family)
            .members
            .where((m) => m.effectivePersonId == famPid)
            .firstOrNull;
        if (curPerson?.avatarPath != normalized ||
            (curFamMember != null && curFamMember.avatarPath != normalized)) {
          syncPersonFields(
            personId: famPid,
            avatarPath: normalized,
            clearAvatar: normalized == null,
            syncGenealogy: !isClanCloudBound,
          );
          changed = true;
        }
      }
      if (changed) _changedWithoutSync();
      return;
    }

    // AppSpace.clan
    if (_isFamilyStorageRef(normalized)) return;
    final clanPid = myClanPersonId;
    var changed = false;
    if (!isCloudBound && _userProfile.avatarPath != normalized) {
      _userProfile = _userProfile.copyWith(
        avatarPath: normalized,
        clearAvatar: normalized == null,
      );
      changed = true;
    }
    if (clanPid.isNotEmpty) {
      if (_setClanAvatarLocal(clanPid, normalized,
          updatePersonIfNoFamily: !isCloudBound)) {
        changed = true;
      }
    }
    if (changed) _changedWithoutSync();
  }

  bool _setClanAvatarLocal(
    String clanPersonId,
    String? clanAvatarRef, {
    bool updatePersonIfNoFamily = false,
  }) {
    if (_isFamilyStorageRef(clanAvatarRef)) return false;
    var changed = false;
    if (updatePersonIfNoFamily) {
      final p = _persons[clanPersonId];
      if (p != null && p.avatarPath != clanAvatarRef) {
        _persons[clanPersonId] = p.copyWith(
          avatarPath: clanAvatarRef,
          clearAvatar: clanAvatarRef == null,
        );
        changed = true;
      }
    }
    for (var i = 0; i < _spaceInstances.length; i++) {
      final inst = _spaceInstances[i];
      if (inst.type != AppSpace.clan) continue;
      var instChanged = false;
      final updatedMembers = inst.settings.members.map((m) {
        if (m.effectivePersonId != clanPersonId ||
            m.avatarPath == clanAvatarRef) {
          return m;
        }
        instChanged = true;
        return m.copyWith(
          avatarPath: clanAvatarRef,
          clearAvatar: clanAvatarRef == null,
        );
      }).toList();
      if (instChanged) {
        final nextSettings = inst.settings.copyWith(members: updatedMembers);
        _spaceInstances[i] = inst.copyWith(settings: nextSettings);
        if (_activeSpaceInstanceIds[AppSpace.clan] == inst.id) {
          _spaceSettings[AppSpace.clan] = nextSettings;
        }
        changed = true;
      }
    }
    final clanCfg = _spaceSettings[AppSpace.clan];
    if (clanCfg != null) {
      var cfgChanged = false;
      final updatedMembers = clanCfg.members.map((m) {
        if (m.effectivePersonId != clanPersonId ||
            m.avatarPath == clanAvatarRef) {
          return m;
        }
        cfgChanged = true;
        return m.copyWith(
          avatarPath: clanAvatarRef,
          clearAvatar: clanAvatarRef == null,
        );
      }).toList();
      if (cfgChanged) {
        _spaceSettings[AppSpace.clan] =
            clanCfg.copyWith(members: updatedMembers);
        changed = true;
      }
    }
    final gm = genealogy.findMember(clanPersonId);
    if (gm != null && gm.portraitPath != clanAvatarRef) {
      _suppressGenealogyListener = true;
      try {
        genealogy.updateMember(gm.copyWith(
          portraitPath: clanAvatarRef,
          clearPortrait: clanAvatarRef == null,
        ));
      } finally {
        _suppressGenealogyListener = false;
      }
      changed = true;
    }
    return changed;
  }

  /// Đưa người trong nhà trên server (`families/{fid}/members`) vào danh
  /// sách thành viên Gia đình. Người chưa có (so theo người) được thêm với
  /// mã `cm_<uid>`; mức của phần tử `cm_*` theo server; phần tử `cm_*` không
  /// còn trên server bị bỏ. Thành viên người dùng tự thêm giữ nguyên.
  ///
  /// Máy quản trị lưu và gửi lên; máy khác chỉ hiện trên máy.
  void applyCloudMembers(List<CloudMemberInfo> members) {
    final current = spaceSettings(AppSpace.family);
    final onServer = {for (final m in members) 'cm_${m.uid}'};
    var changed = false;
    final next = <SpaceMember>[];
    for (final m in current.members) {
      if (m.id.startsWith('cm_') && !onServer.contains(m.id)) {
        changed = true;
        continue;
      }
      next.add(m);
    }
    final seniorPersonRenames = <({String personId, String name})>[];
    final avatarUpdates = <({String personId, String? avatarPath})>[];
    for (final cm in members) {
      if (cm.personId.isEmpty) continue;
      final level = displayLevelOfCloud(cm.level);
      final role = level.shortLabelFor(AppSpace.family);
      final safeAvatar =
          _isClanStorageRef(cm.avatarPath) ? null : cm.avatarPath;
      final i = next.indexWhere((m) => m.effectivePersonId == cm.personId);
      if (i == -1) {
        next.add(SpaceMember(
          id: 'cm_${cm.uid}',
          personId: cm.personId,
          name: cm.name,
          relation: '',
          role: role,
          accessLevel: level,
          avatarPath: cm.hasAvatarPath ? safeAvatar : null,
        ));
        changed = true;
      } else {
        var m = next[i];
        var itemChanged = false;
        if (m.id.startsWith('cm_') && m.accessLevel != level) {
          m = m.copyWith(accessLevel: level, role: role);
          itemChanged = true;
        }
        if (cm.name.isNotEmpty && m.name != cm.name) {
          m = m.copyWith(name: cm.name);
          itemChanged = true;
        }
        if (cm.hasAvatarPath && m.avatarPath != safeAvatar) {
          m = m.copyWith(
              avatarPath: safeAvatar, clearAvatar: safeAvatar == null);
          itemChanged = true;
        }
        if (itemChanged) {
          next[i] = m;
          changed = true;
        }
      }
      if (_authAccount.cloudLevel == 'admin' &&
          cm.level == 'senior' &&
          cm.name.isNotEmpty &&
          _persons[cm.personId]?.fullName != cm.name) {
        seniorPersonRenames.add((personId: cm.personId, name: cm.name));
      }
      if (cm.hasAvatarPath &&
          !_isClanStorageRef(cm.avatarPath) &&
          _persons[cm.personId]?.avatarPath != safeAvatar) {
        avatarUpdates.add((personId: cm.personId, avatarPath: safeAvatar));
      }
    }
    if (!changed && seniorPersonRenames.isEmpty && avatarUpdates.isEmpty)
      return;
    if (changed) {
      _spaceSettings[AppSpace.family] = current.copyWith(members: next);
    }
    for (final r in seniorPersonRenames) {
      syncPersonFields(personId: r.personId, fullName: r.name);
    }
    for (final a in avatarUpdates) {
      syncPersonFields(
        personId: a.personId,
        avatarPath: a.avatarPath,
        clearAvatar: a.avatarPath == null,
        syncGenealogy: false,
      );
    }
    if (_authAccount.cloudLevel == 'admin') {
      _commit();
    } else {
      _changedWithoutSync();
    }
  }

  static bool _sameStringList(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _canCloudMemberDirectWriteTreeName(
    CloudMemberInfo cm,
    String personBranchKey,
  ) {
    if (cm.level == 'admin') return true;
    if (cm.level == 'viewer' || cm.level == 'senior') return false;
    if (cm.duties.contains(ClanDuty.secretary.name)) return true;
    if (cm.level == 'manager') {
      final memberBranch = branchKeyOf(cm.branchKey);
      return memberBranch.isNotEmpty &&
          personBranchKey.isNotEmpty &&
          memberBranch == personBranchKey;
    }
    return false;
  }

  /// Đưa người trong họ trên server (`clans/{cid}/members`) vào danh sách
  /// thành viên Dòng họ (`cm_<uid>`), đồng bộ cấp, nhiệm vụ, chi, mã người
  /// (`personId`) và tên thành viên không tự sửa trực tiếp lên cây được.
  void applyCloudClanMembers(List<CloudMemberInfo> members) {
    if (!isClanCloudBound && members.isEmpty) return;

    var authChanged = false;
    String? oldClanPid;
    String? newClanPid;
    final myUid = _authAccount.cloudUid;
    if (isClanCloudBound && myUid != null && myUid.isNotEmpty) {
      final selfCm = members.where((m) => m.uid == myUid).firstOrNull;
      if (selfCm != null) {
        final nextLevel =
            cloudClanLevelOf(clanAccessLevelOfCloud(selfCm.level));
        final nextDuties = List<String>.unmodifiable(selfCm.duties);
        final nextBranchKey = branchKeyOf(selfCm.branchKey);
        final nextPid = selfCm.personId.isNotEmpty ? selfCm.personId : null;
        final pidChanged = nextPid != null &&
            nextPid != (_authAccount.cloudClanPersonId ?? '');
        if (_authAccount.cloudClanLevel != nextLevel ||
            !_sameStringList(_authAccount.cloudClanDuties, nextDuties) ||
            _authAccount.cloudClanBranchKey != nextBranchKey ||
            pidChanged) {
          oldClanPid = _authAccount.cloudClanPersonId;
          newClanPid = nextPid;
          _authAccount = _authAccount.copyWith(
            cloudClanLevel: nextLevel,
            cloudClanDuties: nextDuties,
            cloudClanBranchKey: nextBranchKey,
            cloudClanPersonId: nextPid,
          );
          authChanged = true;
        }
      }
    }
    if (newClanPid != null &&
        newClanPid.isNotEmpty &&
        genealogy.findMember(newClanPid) != null &&
        (genealogy.egoMemberId.isEmpty ||
            genealogy.egoMemberId == oldClanPid)) {
      _suppressGenealogyListener = true;
      try {
        genealogy.setEgoMember(newClanPid);
      } finally {
        _suppressGenealogyListener = false;
      }
      if (_userProfile.linkedGenealogyMemberId.isEmpty ||
          _userProfile.linkedGenealogyMemberId == oldClanPid) {
        _userProfile =
            _userProfile.copyWith(linkedGenealogyMemberId: newClanPid);
      }
      // Quản trị gắn mình sang người thật trên cây: hồ sơ tự tạo lúc vào họ
      // (đứng lẻ) không còn dùng, bỏ khỏi cây trên máy.
      if (oldClanPid != null &&
          oldClanPid.isNotEmpty &&
          oldClanPid != newClanPid) {
        removeLocalSoloGenealogyMember(oldClanPid);
      }
    }

    final current = spaceSettings(AppSpace.clan);
    final onServer = {for (final m in members) 'cm_${m.uid}'};
    var changed = false;
    final next = <SpaceMember>[];
    for (final m in current.members) {
      if (m.id.startsWith('cm_') && !onServer.contains(m.id)) {
        changed = true;
        continue;
      }
      next.add(m);
    }

    final treeRenames = <({String personId, String name})>[];
    for (final cm in members) {
      if (cm.personId.isEmpty) continue;
      final level = clanAccessLevelOfCloud(cm.level);
      final role = level.labelFor(AppSpace.clan);
      final duties = List<String>.unmodifiable(cm.duties);
      final cmId = 'cm_${cm.uid}';
      var idx = next.indexWhere((m) => m.id == cmId);
      if (idx == -1) {
        idx = next.indexWhere(
          (m) => !m.id.startsWith('cm_') && m.effectivePersonId == cm.personId,
        );
      }
      final safeAvatar =
          _isFamilyStorageRef(cm.avatarPath) ? null : cm.avatarPath;
      if (idx == -1) {
        next.add(SpaceMember(
          id: cmId,
          personId: cm.personId,
          name: cm.name,
          relation: '',
          role: role,
          accessLevel: level,
          duties: duties,
          branchKey: cm.branchKey,
          avatarPath: cm.hasAvatarPath ? safeAvatar : null,
        ));
        changed = true;
      } else {
        var m = next[idx];
        var itemChanged = false;
        if (m.id.startsWith('cm_')) {
          if (m.personId != cm.personId) {
            m = m.copyWith(personId: cm.personId);
            itemChanged = true;
          }
          if (m.accessLevel != level || m.role != role) {
            m = m.copyWith(accessLevel: level, role: role);
            itemChanged = true;
          }
          if (!_sameStringList(m.duties, duties)) {
            m = m.copyWith(duties: duties);
            itemChanged = true;
          }
          if (m.branchKey != cm.branchKey) {
            m = m.copyWith(branchKey: cm.branchKey);
            itemChanged = true;
          }
        }
        if (cm.name.isNotEmpty && m.name != cm.name) {
          m = m.copyWith(name: cm.name);
          itemChanged = true;
        }
        if (cm.hasAvatarPath && m.avatarPath != safeAvatar) {
          m = m.copyWith(
              avatarPath: safeAvatar, clearAvatar: safeAvatar == null);
          itemChanged = true;
        }
        if (itemChanged) {
          next[idx] = m;
          changed = true;
        }
      }

      if (isClanCloudBound &&
          cm.name.isNotEmpty &&
          canEditTreePerson(cm.personId)) {
        final personBranch = branchKeyOf(clanBranchOf(cm.personId));
        if (!_canCloudMemberDirectWriteTreeName(cm, personBranch)) {
          final gm = genealogy.findMember(cm.personId);
          final curPersonName = _persons[cm.personId]?.fullName;
          if (curPersonName != cm.name || (gm != null && gm.name != cm.name)) {
            treeRenames.add((personId: cm.personId, name: cm.name));
          }
        }
      }
      if (isClanCloudBound && cm.hasAvatarPath && cm.level != 'viewer') {
        final gm = genealogy.findMember(cm.personId);
        if (gm != null && gm.portraitPath != safeAvatar) {
          _setClanAvatarLocal(
            cm.personId,
            safeAvatar,
            updatePersonIfNoFamily: !isCloudBound,
          );
          changed = true;
        }
      }
    }

    if (!authChanged && !changed && treeRenames.isEmpty) return;
    if (changed) {
      _spaceSettings[AppSpace.clan] = current.copyWith(members: next);
    }
    for (final r in treeRenames) {
      syncPersonFields(personId: r.personId, fullName: r.name);
    }
    if (isClanCloudBound && (_isClanAdmin || treeRenames.isNotEmpty)) {
      _commit();
    } else {
      _changedWithoutSync();
    }
  }

  /// Máy có ít nhất một bản ghi thuộc Gia đình (danh sách hoặc bảng theo
  /// mã), tức là có thứ sẽ mất khi [clearFamilyData]. Cài đặt Gia đình và
  /// bữa ăn (luôn có) không tính; ngân sách theo mục của Gia đình có
  /// thì tính. Hồ sơ người (`persons`) là sổ
  /// người chung của mọi không gian, không tính và không bị xoá.
  bool get hasFamilyRecords {
    final json = toJson();
    for (final r in syncRoutes.values) {
      if (r.defaultScope != SyncScope.family) continue;
      if (r.jsonKey == 'persons') continue;
      final v = json[r.jsonKey];
      if (r.spaceSubKey && r.jsonKey == 'categoryBudgets') {
        // Ngân sách theo mục của Gia đình cũng mất khi dọn.
        final fam = v is Map ? v[AppSpace.family.name] : null;
        if (fam is Map && fam.isNotEmpty) return true;
        continue;
      }
      final Iterable<Object?> items = switch (r.shape) {
        RouteShape.list => v is List ? v : const [],
        RouteShape.mapOfDocs => v is Map ? v.values : const [],
        RouteShape.singleDoc => const [],
      };
      for (final item in items) {
        if (item is! Map) {
          if (r.shape == RouteShape.mapOfDocs) return true;
          continue;
        }
        if (scopeOfItem(r, Map<String, dynamic>.from(item)) ==
            SyncScope.family) {
          return true;
        }
      }
    }
    return false;
  }

  /// Xoá mọi bản ghi thuộc Gia đình trên máy (Cá nhân, Dòng họ, Két và dữ
  /// liệu chỉ ở máy giữ nguyên). Cài đặt Gia đình về mặc định của một nhà
  /// trống. Không phát [localChanges], nên bộ đồng bộ không gửi lệnh xoá.
  void clearFamilyData({bool clearMediaCache = true}) {
    final prevFamilyId = _authAccount.cloudFamilyId;
    final json = toJson();
    final partial = <String, dynamic>{};
    for (final r in syncRoutes.values) {
      if (r.defaultScope != SyncScope.family) continue;
      if (r.jsonKey == 'persons') continue; // sổ người chung, giữ nguyên
      final v = json[r.jsonKey];
      switch (r.shape) {
        case RouteShape.list:
          if (v is! List) continue;
          partial[r.jsonKey] = [
            for (final item in v)
              if (item is Map &&
                  scopeOfItem(r, Map<String, dynamic>.from(item)) !=
                      SyncScope.family)
                item,
          ];
        case RouteShape.mapOfDocs:
          if (v is! Map) continue;
          partial[r.jsonKey] = <String, dynamic>{
            for (final e in v.entries)
              if (e.value is Map &&
                  scopeOfItem(r, Map<String, dynamic>.from(e.value as Map)) !=
                      SyncScope.family)
                e.key.toString(): e.value,
          };
        case RouteShape.singleDoc:
          break; // làm riêng bên dưới
      }
    }
    // Giá trị của một nhà mới trống (như completeOnboardingCreateNew).
    partial['mealSlots'] = ['toi'];
    final me = myPersonId;
    final family = SpaceSettings.createDefaults()[AppSpace.family]!.copyWith(
      name: appL10n.commonFamily,
      members: [
        for (final m in spaceSettings(AppSpace.family).members)
          if (m.effectivePersonId == me)
            (_isFamilyStorageRef(m.avatarPath)
                ? m.copyWith(clearAvatar: true)
                : m),
      ],
    );
    partial['spaceSettings'] = {
      ...json['spaceSettings'] as Map<String, dynamic>,
      AppSpace.family.name: family.toJson(),
    };
    // Ngân sách theo mục của Gia đình về trống; của Cá nhân giữ nguyên.
    partial['categoryBudgets'] = {
      for (final e in (json['categoryBudgets'] as Map).entries)
        if (e.key != AppSpace.family.name) e.key: e.value,
    };
    partial['directMessages'] = const <dynamic>[];
    final dosesBefore = [for (final d in _medicineDoses) d.alarmId];
    final tasksBefore = [for (final t in _tasks) t.id];
    final eventsBefore = [for (final e in _customEvents) e.id];
    _applyJson(partial, partial: true);
    if (_isFamilyStorageRef(_userProfile.avatarPath)) {
      _userProfile = _userProfile.copyWith(clearAvatar: true);
    }
    for (final entry in _persons.entries.toList()) {
      if (_isFamilyStorageRef(entry.value.avatarPath)) {
        _persons[entry.key] = entry.value.copyWith(clearAvatar: true);
      }
    }
    // Tắt nhắc giờ của các bản ghi vừa xoá.
    final dosesLeft = {for (final d in _medicineDoses) d.alarmId};
    final tasksLeft = {for (final t in _tasks) t.id};
    final eventsLeft = {for (final e in _customEvents) e.id};
    final alarms = [
      for (final id in dosesBefore)
        if (!dosesLeft.contains(id)) id,
      for (final id in tasksBefore)
        if (!tasksLeft.contains(id)) _taskAlarmId(id),
      for (final id in eventsBefore)
        if (!eventsLeft.contains(id)) _eventAlarmId(id),
    ];
    for (final id in alarms) {
      unawaited(alarmService.cancelReminder(id).catchError((Object _) {}));
    }
    if (clearMediaCache && prevFamilyId != null && prevFamilyId.isNotEmpty) {
      final clearCb = onClearSpaceMediaCache;
      if (clearCb != null) {
        clearCb('family', prevFamilyId);
      } else {
        final m = mediaService;
        if (m != null) {
          unawaited(m.clearLocalCacheForSpace('family', prevFamilyId));
        }
      }
    }
    _changedWithoutSync();
  }

  /// Xoá mọi bản ghi thuộc Dòng họ trên máy (Gia đình, Cá nhân, Két và dữ
  /// liệu không thuộc phía họ giữ nguyên). Đặt lại Dòng họ về trạng thái chưa
  /// bật (`hasClan == false`). Không phát [localChanges].
  void clearClanData({bool clearMediaCache = true}) {
    final prevClanId = _authAccount.cloudClanId;
    final json = toJson();
    final clanSide = spaceSettings(AppSpace.clan).clanSide;
    final partial = <String, dynamic>{};
    for (final r in SyncRoutes.forScope(SyncScope.clan)) {
      if (r.spaceSubKey) continue;
      final v = json[r.jsonKey];
      switch (r.shape) {
        case RouteShape.list:
          if (v is! List) continue;
          if (r.defaultScope == SyncScope.clan) {
            partial[r.jsonKey] = const <dynamic>[];
          } else {
            partial[r.jsonKey] = [
              for (final item in v)
                if (item is Map &&
                    scopeOfItem(r, Map<String, dynamic>.from(item)) !=
                        SyncScope.clan)
                  item,
            ];
          }
        case RouteShape.mapOfDocs:
          if (v is! Map) continue;
          partial[r.jsonKey] = <String, dynamic>{
            for (final e in v.entries)
              if (e.value is Map &&
                  scopeOfItem(r, Map<String, dynamic>.from(e.value as Map)) !=
                      SyncScope.clan)
                e.key.toString(): e.value,
          };
        case RouteShape.singleDoc:
          if (r.jsonKey == 'fundAccount') {
            partial['fundAccount'] = const FundAccount().toJson();
          }
      }
    }
    final clanDefaults =
        SpaceSettings.createDefaults()[AppSpace.clan]!.copyWith(
      name: '',
      clanHeadName: '',
      clanBranch: '',
      members: const [],
    );
    partial['spaceSettings'] = {
      ...json['spaceSettings'] as Map<String, dynamic>,
      AppSpace.clan.name: clanDefaults.toJson(),
    };
    partial['categoryBudgets'] = {
      for (final e in (json['categoryBudgets'] as Map).entries)
        if (e.key != AppSpace.clan.name) e.key: e.value,
    };

    final familyKeepIds = <String>{
      if (myPersonId.isNotEmpty) myPersonId,
      for (final m in spaceSettings(AppSpace.family).members)
        m.effectivePersonId,
      for (final inst in _spaceInstances)
        if (inst.type == AppSpace.family)
          for (final m in inst.settings.members) m.effectivePersonId,
    };
    final toRemoveFromTree = <String>{
      for (final m in genealogy.members)
        if (isClanSide(m.side, clanSide) && !familyKeepIds.contains(m.id)) m.id,
    };

    final tasksBefore = [for (final t in _tasks) t.id];
    final eventsBefore = [for (final e in _customEvents) e.id];
    _applyJson(partial, partial: true);

    if (toRemoveFromTree.isNotEmpty) {
      _suppressGenealogyListener = true;
      try {
        genealogy.mergeRemote(
          removedPersons: toRemoveFromTree,
          clanSide: clanSide,
        );
        final curEgo = genealogy.egoMemberId;
        final fallbackEgo =
            (myPersonId.isNotEmpty && genealogy.findMember(myPersonId) != null)
                ? myPersonId
                : '';
        if (curEgo.isNotEmpty && genealogy.findMember(curEgo) == null) {
          final gJson = genealogy.toJson();
          final history = (gJson['history'] as List<dynamic>?)
                  ?.where((h) =>
                      h is Map &&
                      !toRemoveFromTree.contains(h['personId']?.toString()))
                  .toList() ??
              const [];
          genealogy.loadFromJson({
            ...gJson,
            'egoMemberId': fallbackEgo,
            'history': history,
          });
        } else {
          final gJson = genealogy.toJson();
          final rawHistory = gJson['history'] as List<dynamic>?;
          if (rawHistory != null &&
              rawHistory.any((h) =>
                  h is Map &&
                  toRemoveFromTree.contains(h['personId']?.toString()))) {
            genealogy.loadFromJson({
              ...gJson,
              'history': rawHistory
                  .where((h) =>
                      h is Map &&
                      !toRemoveFromTree.contains(h['personId']?.toString()))
                  .toList(),
            });
          }
        }
        if (_userProfile.linkedGenealogyMemberId.isNotEmpty &&
            toRemoveFromTree.contains(_userProfile.linkedGenealogyMemberId)) {
          _userProfile = _userProfile.copyWith(
            linkedGenealogyMemberId: fallbackEgo,
          );
        }
      } finally {
        _suppressGenealogyListener = false;
      }
    }

    _spaceInstances.removeWhere((s) => s.type == AppSpace.clan);
    _activeSpaceInstanceIds[AppSpace.clan] = 'clan_default';
    _spaceSettings[AppSpace.clan] = clanDefaults;
    _clanEnabled = false;
    if (_activeSpace == AppSpace.clan) {
      _activeSpace = AppSpace.family;
    }

    final tasksLeft = {for (final t in _tasks) t.id};
    final eventsLeft = {for (final e in _customEvents) e.id};
    final alarms = [
      for (final id in tasksBefore)
        if (!tasksLeft.contains(id)) _taskAlarmId(id),
      for (final id in eventsBefore)
        if (!eventsLeft.contains(id)) _eventAlarmId(id),
    ];
    for (final id in alarms) {
      unawaited(alarmService.cancelReminder(id).catchError((Object _) {}));
    }
    if (_isClanStorageRef(_userProfile.avatarPath)) {
      _userProfile = _userProfile.copyWith(clearAvatar: true);
    }
    for (final entry in _persons.entries.toList()) {
      if (_isClanStorageRef(entry.value.avatarPath)) {
        _persons[entry.key] = entry.value.copyWith(clearAvatar: true);
      }
    }
    final remainingClanRefs = genealogy.members
        .where((m) =>
            _isClanStorageRef(m.portraitPath) ||
            _isClanStorageRef(m.burialPhotoPath))
        .toList();
    if (remainingClanRefs.isNotEmpty) {
      _suppressGenealogyListener = true;
      try {
        for (final m in remainingClanRefs) {
          genealogy.updateMember(m.copyWith(
            clearPortrait: _isClanStorageRef(m.portraitPath),
            clearBurialPhoto: _isClanStorageRef(m.burialPhotoPath),
          ));
        }
      } finally {
        _suppressGenealogyListener = false;
      }
    }
    if (clearMediaCache && prevClanId != null && prevClanId.isNotEmpty) {
      final clearCb = onClearSpaceMediaCache;
      if (clearCb != null) {
        clearCb('clan', prevClanId);
      } else {
        final m = mediaService;
        if (m != null) {
          unawaited(m.clearLocalCacheForSpace('clan', prevClanId));
        }
      }
    }
    _changedWithoutSync();
  }

  /// Như [_commit] nhưng không phát [localChanges].
  void _changedWithoutSync() {
    _syncActiveSpaceInstance();
    _invalidateComputedCaches();
    _schedulePersist();
    notifyListeners();
  }

  /// Thông báo cập nhật giao diện & lưu máy sau khi di trú âm thầm (không phát [localChanges]).
  void notifyAfterSilentMigration() => _changedWithoutSync();

  /// Chuyển đổi tên tỉnh/thành cũ (trước 7/2025) sang danh mục 34 tỉnh mới
  /// cho dữ liệu cá nhân, thành viên không gian và cache thời tiết;
  /// tuyệt đối không đụng vào gia phả (`genealogy.members`) hay `clanHometown`.
  bool migrateLegacyProvinces({bool notify = false}) {
    var changed = false;

    if (_userProfile.province.isNotEmpty) {
      final next = VietnamLocationCatalog.migrateProvinceName(
        _userProfile.province,
      );
      if (next != _userProfile.province) {
        _userProfile = _userProfile.copyWith(province: next);
        changed = true;
      }
    }

    for (final id in _persons.keys.toList()) {
      final p = _persons[id]!;
      if (p.province.isEmpty) continue;
      final next = VietnamLocationCatalog.migrateProvinceName(p.province);
      if (next != p.province) {
        _persons[id] = p.copyWith(province: next);
        changed = true;
      }
    }

    var spaceChanged = false;
    for (final sp in AppSpace.values) {
      final cur = _spaceSettings[sp];
      if (cur == null) continue;
      var membersChanged = false;
      final nextMembers = cur.members.map((m) {
        if (m.province.isEmpty) return m;
        final next = VietnamLocationCatalog.migrateProvinceName(m.province);
        if (next != m.province) {
          membersChanged = true;
          return m.copyWith(province: next);
        }
        return m;
      }).toList();
      if (membersChanged) {
        _spaceSettings[sp] = cur.copyWith(members: nextMembers);
        spaceChanged = true;
        changed = true;
      }
    }

    for (var i = 0; i < _spaceInstances.length; i++) {
      final inst = _spaceInstances[i];
      var membersChanged = false;
      final nextMembers = inst.settings.members.map((m) {
        if (m.province.isEmpty) return m;
        final next = VietnamLocationCatalog.migrateProvinceName(m.province);
        if (next != m.province) {
          membersChanged = true;
          return m.copyWith(province: next);
        }
        return m;
      }).toList();
      if (membersChanged) {
        _spaceInstances[i] = inst.copyWith(
          settings: inst.settings.copyWith(members: nextMembers),
        );
        spaceChanged = true;
        changed = true;
      }
    }
    if (spaceChanged) {
      _syncActiveSpaceInstance();
    }

    if (_hereProvince != null && _hereProvince!.isNotEmpty) {
      final nextHere =
          VietnamLocationCatalog.migrateProvinceName(_hereProvince!);
      if (nextHere != _hereProvince) {
        _hereProvince = nextHere;
        changed = true;
      }
    }

    if (_provinceWeather.isNotEmpty) {
      for (final entry in _provinceWeather.entries.toList()) {
        final nextKey = VietnamLocationCatalog.migrateProvinceName(entry.key);
        if (nextKey != entry.key) {
          _provinceWeather.remove(entry.key);
          if (nextKey.isNotEmpty && !_provinceWeather.containsKey(nextKey)) {
            _provinceWeather[nextKey] = entry.value;
          }
          changed = true;
        }
      }
    }

    if (notify && changed) {
      _commit();
    }
    return changed;
  }

  // ==================== CROSS-TAB DEEP-LINK INTENTS ====================
  CalendarNavIntent? _pendingCalendarIntent;
  int _navIntentNonce = 0;

  CalendarNavIntent? get pendingCalendarIntent => _pendingCalendarIntent;

  void openCalendarWithIntent({
    DateTime? focusDate,
    bool scrollToWeekSummary = false,
    AppSpace? spaceFilter,
  }) {
    _pendingCalendarIntent = CalendarNavIntent(
      focusDate: focusDate,
      scrollToWeekSummary: scrollToWeekSummary,
      spaceFilter: spaceFilter,
      nonce: ++_navIntentNonce,
    );
    _currentTabIndex = 1;
    notifyListeners();
  }

  CalendarNavIntent? consumeCalendarNavIntent() {
    final intent = _pendingCalendarIntent;
    _pendingCalendarIntent = null;
    return intent;
  }

  String? _pendingNotebookModule;

  /// Module id ('health', 'finance', 'tasks'…) the Sổ tay tab should open.
  String? get pendingNotebookModule => _pendingNotebookModule;

  /// Switches to the Sổ tay tab and asks it to open [moduleId] (e.g. from a
  /// notification). [space] switches the active space first so the module
  /// shows the item the notification is about.
  void openNotebookModule(String moduleId, {AppSpace? space}) {
    if (space != null && space != _activeSpace) setSpace(space);
    _pendingNotebookModule = moduleId;
    _currentTabIndex = 2;
    notifyListeners();
  }

  String? consumeNotebookModule() {
    final id = _pendingNotebookModule;
    _pendingNotebookModule = null;
    return id;
  }

  // ==================== UNIFIED IDENTITY, PERSON REGISTRY & MULTI-SPACE (1-N) ====================
  AuthAccount _authAccount = const AuthAccount();
  final Map<String, PersonRecord> _persons = {};
  final List<SpaceInstance> _spaceInstances = [];
  final Map<AppSpace, String> _activeSpaceInstanceIds = {
    AppSpace.personal: 'personal_default',
    AppSpace.family: 'family_default',
    AppSpace.clan: 'clan_default',
  };
  final List<SpaceInvite> _spaceInvites = [];
  final List<ProfileClaimRequest> _claimRequests = [];

  AuthAccount get authAccount => _authAccount;
  bool get needsOnboarding => !_authAccount.onboardingCompleted;
  bool get isExploreMode => _authAccount.isExploreMode;
  List<PersonRecord> get allPersons => List.unmodifiable(_persons.values);
  List<SpaceInvite> get spaceInvites => List.unmodifiable(_spaceInvites);
  List<ProfileClaimRequest> get claimRequests =>
      List.unmodifiable(_claimRequests);
  List<ProfileClaimRequest> get pendingClaimRequests => _claimRequests
      .where((c) => c.status == ClaimRequestStatus.pending)
      .toList();

  PersonRecord? personForId(String? id) =>
      (id == null || id.isEmpty) ? null : _persons[id];

  void _initDefaultSpaceInstances() {
    if (_spaceInstances.isNotEmpty) return;
    _spaceInstances.addAll([
      SpaceInstance(
        id: 'personal_default',
        type: AppSpace.personal,
        settings: _spaceSettings[AppSpace.personal]!,
      ),
      SpaceInstance(
        id: 'family_default',
        type: AppSpace.family,
        settings: _spaceSettings[AppSpace.family]!,
      ),
      // A clan is opt-in (DEC-001): only when the user joined or made one.
      if (_clanEnabled)
        SpaceInstance(
          id: 'clan_default',
          type: AppSpace.clan,
          settings: _spaceSettings[AppSpace.clan]!,
        ),
    ]);
  }

  /// Traditional clan title of a person ('Trưởng họ'…) or '' (DEC-002).
  String traditionalTitleOf(String personId) =>
      genealogy.findMember(personId)?.traditionalTitle ?? '';

  void setTraditionalTitle(String personId, String title) {
    if (!canAssignRoles(AppSpace.clan)) return;
    final m = genealogy.findMember(personId);
    if (m == null) return;
    // Only one Trưởng họ at a time.
    if (title == 'Trưởng họ') {
      for (final other in genealogy.members) {
        if (other.id != personId && other.traditionalTitle == 'Trưởng họ') {
          genealogy.updateMember(other.copyWith(traditionalTitle: ''));
        }
      }
    }
    genealogy.updateMember(m.copyWith(traditionalTitle: title));
  }

  /// The clan head by title; falls back to the name typed in clan settings.
  String get clanHeadDisplayName {
    for (final m in genealogy.members) {
      if (m.traditionalTitle == 'Trưởng họ') return m.name;
    }
    return spaceSettings(AppSpace.clan).clanHeadName;
  }

  /// False until the user joins or starts a clan (true in `.sample()`).
  bool _clanEnabled = false;

  /// Whether the user belongs to at least one clan (DEC-001).
  bool get hasClan => spacesOfType(AppSpace.clan).isNotEmpty;

  /// Starts a new clan; the creator is its digital admin, never
  /// automatically "Trưởng họ" (DEC-002).
  SpaceInstance createClan({
    required String name,
    String templePlace = '',
    String side = '',
  }) {
    _clanEnabled = true;
    final inst = createAdditionalSpace(
      type: AppSpace.clan,
      name: name,
      subtitle: templePlace,
    );
    if (side.isNotEmpty) {
      updateSpaceSettings(
          spaceSettings(AppSpace.clan).copyWith(clanSide: side));
    }
    return inst;
  }

  void _syncActiveSpaceInstance() {
    _initDefaultSpaceInstances();
    for (final sp in AppSpace.values) {
      final activeId = _activeSpaceInstanceIds[sp];
      final idx = _spaceInstances.indexWhere((s) => s.id == activeId);
      if (idx != -1) {
        _spaceInstances[idx] =
            _spaceInstances[idx].copyWith(settings: _spaceSettings[sp]!);
      }
    }
  }

  List<SpaceInstance> spacesOfType(AppSpace type) {
    _initDefaultSpaceInstances();
    return _spaceInstances.where((s) => s.type == type).toList();
  }

  String activeSpaceInstanceId([AppSpace? space]) =>
      _activeSpaceInstanceIds[space ?? _activeSpace] ??
      '${(space ?? _activeSpace).name}_default';

  SpaceInstance createAdditionalSpace({
    required AppSpace type,
    required String name,
    String subtitle = '',
    int? accentColorValue,
    String clanBranch = '',
  }) {
    _initDefaultSpaceInstances();
    if (type == AppSpace.clan) _clanEnabled = true;
    final defaults = SpaceSettings.createDefaults()[type]!;
    final selfPersonId = myPersonId;
    final selfMember = SpaceMember(
      id: _newUniqueId('mem_self', defaults.members.map((m) => m.id)),
      personId: selfPersonId,
      name: _userProfile.fullName,
      relation: 'Bản thân',
      note: type == AppSpace.clan ? clanBranch : 'Quản trị',
      role: type == AppSpace.clan ? 'Người khởi tạo' : 'Quản trị',
      accessLevel: SpaceAccessLevel.admin,
      phone: _userProfile.phone,
      birthDate: _userProfile.birthDate,
    );
    final newSettings = defaults.copyWith(
      name: name.trim(),
      subtitle:
          subtitle.trim().isNotEmpty ? subtitle.trim() : defaults.subtitle,
      accentColorValue: accentColorValue ?? type.defaultColor.toARGB32(),
      clanBranch: clanBranch.trim(),
      // The clan head is a traditional title, set later by the clan.
      clanHeadName: type == AppSpace.clan ? '' : defaults.clanHeadName,
      members: type == AppSpace.personal ? const [] : [selfMember],
    );
    final instance = SpaceInstance(
      id: '${type.name}_${hubNow().millisecondsSinceEpoch}',
      type: type,
      settings: newSettings,
    );
    _spaceInstances.add(instance);
    _activeSpaceInstanceIds[type] = instance.id;
    _spaceSettings[type] = instance.settings;
    _activeSpace = type;
    _rebuildPersonRegistry(preserveExisting: true);
    _commit();
    return instance;
  }

  void selectSpaceInstance(String instanceId) {
    _initDefaultSpaceInstances();
    final found = _spaceInstances.where((s) => s.id == instanceId).toList();
    if (found.isEmpty) return;
    final target = found.first;
    _syncActiveSpaceInstance();
    _activeSpaceInstanceIds[target.type] = target.id;
    _spaceSettings[target.type] = target.settings;
    _activeSpace = target.type;
    _commit();
  }

  /// Đồng bộ danh sách các nhà trên máy chủ (`familyIds`) vào bộ chọn Không gian.
  void syncCloudFamilyInstances(
    List<({String familyId, String familyName})> families, {
    required String activeFamilyId,
  }) {
    _initDefaultSpaceInstances();
    if (families.isEmpty) return;
    final activeSettings = _spaceSettings[AppSpace.family] ??
        SpaceSettings.createDefaults()[AppSpace.family]!;
    final defaults = SpaceSettings.createDefaults()[AppSpace.family]!;
    _spaceInstances.removeWhere((s) => s.type == AppSpace.family);
    for (final f in families) {
      final isActive = f.familyId == activeFamilyId;
      final settings = isActive
          ? (activeSettings.name.trim().isEmpty
              ? activeSettings.copyWith(name: f.familyName)
              : activeSettings)
          : defaults.copyWith(
              name: f.familyName.trim().isNotEmpty
                  ? f.familyName.trim()
                  : appL10n.commonFamily,
              members: const [],
            );
      _spaceInstances.add(SpaceInstance(
        id: f.familyId,
        type: AppSpace.family,
        settings: settings,
      ));
    }
    _activeSpaceInstanceIds[AppSpace.family] = activeFamilyId;
    _commit();
  }

  /// Khởi tạo cài đặt sạch cho một nhà mới tạo trên máy chủ (sau `clearFamilyData`).
  void prepareFreshFamilySpace({
    required String name,
    String subtitle = '',
    int? accentColorValue,
  }) {
    _initDefaultSpaceInstances();
    final defaults = SpaceSettings.createDefaults()[AppSpace.family]!;
    final selfMember = SpaceMember(
      id: _newUniqueId('mem_self', defaults.members.map((m) => m.id)),
      personId: myPersonId,
      name: _userProfile.fullName,
      relation: 'Bản thân',
      note: 'Quản trị',
      role: 'Quản trị',
      accessLevel: SpaceAccessLevel.admin,
      phone: _userProfile.phone,
      birthDate: _userProfile.birthDate,
    );
    _spaceSettings[AppSpace.family] = defaults.copyWith(
      name: name.trim(),
      subtitle:
          subtitle.trim().isNotEmpty ? subtitle.trim() : defaults.subtitle,
      accentColorValue:
          accentColorValue ?? AppSpace.family.defaultColor.toARGB32(),
      members: [selfMember],
    );
    _activeSpace = AppSpace.family;
    _rebuildPersonRegistry(preserveExisting: true);
    _commit();
  }

  PersonGender _inferGender(String name, String relation) {
    final text = '$name $relation'.toLowerCase();
    if (text.contains('thị ') ||
        text.contains('bà ') ||
        text.contains('vợ') ||
        text.contains('mẹ') ||
        text.contains('con gái') ||
        text.contains('chị') ||
        text.contains('cô ') ||
        text.contains('dì')) {
      return PersonGender.female;
    }
    if (text.contains('ông ') ||
        text.contains('chồng') ||
        text.contains('bố') ||
        text.contains('con trai') ||
        text.contains('chủ hộ') ||
        text.contains('trưởng họ') ||
        text.contains('bác cả') ||
        text.contains('chú') ||
        text.contains('văn ') ||
        text.contains('khắc ') ||
        text.contains('bá ') ||
        text.contains('hùng') ||
        text.contains('tuấn') ||
        text.contains('cường') ||
        text.contains('tùng')) {
      return PersonGender.male;
    }
    return PersonGender.other;
  }

  void _rebuildPersonRegistry({bool preserveExisting = false}) {
    final selfId = myPersonId;

    // 1. Seed from Genealogy members
    for (final gm in genealogy.members) {
      final existing = _persons[gm.id];
      if (preserveExisting && existing != null) continue;
      final isSelf = selfId.isNotEmpty && gm.id == selfId;
      final status = !gm.isAlive
          ? PersonLifecycleStatus.deceased
          : (isSelf
              ? PersonLifecycleStatus.claimed
              : (existing?.lifecycleStatus ?? PersonLifecycleStatus.managed));
      _persons[gm.id] = PersonRecord(
        id: gm.id,
        fullName: gm.name,
        nickname: existing != null
            ? existing.nickname
            : (isSelf ? _userProfile.nickname : ''),
        gender: gm.gender == 'male'
            ? PersonGender.male
            : (gm.gender == 'female'
                ? PersonGender.female
                : (existing?.gender ?? _inferGender(gm.name, gm.relation))),
        birthDate: gm.birthDate ?? existing?.birthDate,
        birthYear: gm.birthYear ?? existing?.birthYear,
        phone: gm.phone.isNotEmpty ? gm.phone : (existing?.phone ?? ''),
        province: (existing != null && existing.province.isNotEmpty)
            ? existing.province
            : (VietnamLocationCatalog.resolveCurrentProvinceName(gm.province) ??
                ''),
        bloodType: existing != null
            ? existing.bloodType
            : (isSelf ? _userProfile.bloodType : ''),
        isAlive: gm.isAlive,
        lifecycleStatus: status,
        claimedByAccountId: isSelf
            ? _authAccount.id
            : (gm.isAlive ? existing?.claimedByAccountId : null),
      );
    }

    // 2. Seed / merge from all SpaceInstance members
    _initDefaultSpaceInstances();
    for (final inst in _spaceInstances) {
      for (final m in inst.settings.members) {
        final pid = m.effectivePersonId;
        final existing = _persons[pid];
        if (preserveExisting && existing != null) continue;
        final isSelf = selfId.isNotEmpty && pid == selfId;
        _persons[pid] = PersonRecord(
          id: pid,
          fullName: existing?.fullName.isNotEmpty == true
              ? existing!.fullName
              : m.name,
          nickname: existing != null
              ? existing.nickname
              : (isSelf ? _userProfile.nickname : ''),
          gender: existing?.gender ?? _inferGender(m.name, m.relation),
          birthDate: existing?.birthDate ?? m.birthDate,
          birthYear: existing?.birthYear,
          phone: existing?.phone.isNotEmpty == true ? existing!.phone : m.phone,
          province: existing?.province.isNotEmpty == true
              ? existing!.province
              : m.province,
          bloodType: existing != null
              ? existing.bloodType
              : (isSelf ? _userProfile.bloodType : ''),
          isAlive: existing?.isAlive ?? true,
          lifecycleStatus: isSelf
              ? PersonLifecycleStatus.claimed
              : (existing?.lifecycleStatus ?? PersonLifecycleStatus.managed),
          claimedByAccountId:
              isSelf ? _authAccount.id : existing?.claimedByAccountId,
        );
      }
    }

    // 3. Seed self profile only if missing and name is filled (never overwrite existing)
    if (selfId.isNotEmpty &&
        !_persons.containsKey(selfId) &&
        _userProfile.fullName.trim().isNotEmpty) {
      _persons[selfId] = PersonRecord(
        id: selfId,
        fullName: _userProfile.fullName.trim(),
        nickname: _userProfile.nickname,
        gender: _userProfile.gender ?? PersonGender.other,
        birthDate:
            _userProfile.birthDate.isEmpty ? null : _userProfile.birthDate,
        birthYear: int.tryParse(_userProfile.birthDate.split('/').last),
        phone: _userProfile.phone,
        province: _userProfile.province,
        bloodType: _userProfile.bloodType,
        isAlive: true,
        lifecycleStatus: PersonLifecycleStatus.claimed,
        claimedByAccountId: _authAccount.id,
      );
    }
  }

  /// Synchronizes core identity fields of a Person across ALL spaces and Genealogy.
  void syncPersonFields({
    required String personId,
    String? fullName,
    String? nickname,
    String? phone,
    String? province,
    String? birthDate,
    bool clearBirthDate = false,
    bool allowEmptyProvince = false,
    PersonGender? gender,
    PersonLifecycleStatus? lifecycleStatus,
    String? claimedByAccountId,
    bool clearClaimedAccount = false,
    String? avatarPath,
    bool clearAvatar = false,
    bool syncGenealogy = true,
  }) {
    _syncActiveSpaceInstance();
    final prev = _persons[personId];
    int? parsedBirthYear;
    if (!clearBirthDate && birthDate != null && birthDate.trim().isNotEmpty) {
      final lastPart = birthDate.trim().split('/').last.trim();
      if (RegExp(r'^\d{4}$').hasMatch(lastPart)) {
        parsedBirthYear = int.tryParse(lastPart);
      }
    }
    final next =
        (prev ?? PersonRecord(id: personId, fullName: fullName ?? '')).copyWith(
      fullName: fullName,
      nickname: nickname,
      phone: phone,
      province: province,
      birthDate: birthDate,
      clearBirthDate: clearBirthDate,
      birthYear: parsedBirthYear,
      clearBirthYear: clearBirthDate,
      gender: gender,
      lifecycleStatus: lifecycleStatus,
      claimedByAccountId: claimedByAccountId,
      clearClaimedAccount: clearClaimedAccount,
      avatarPath: avatarPath,
      clearAvatar: clearAvatar,
    );
    _persons[personId] = next;

    // Reflect across all SpaceInstances
    for (var i = 0; i < _spaceInstances.length; i++) {
      final inst = _spaceInstances[i];
      var changed = false;
      final updatedMembers = inst.settings.members.map((m) {
        if (m.effectivePersonId != personId) return m;
        changed = true;
        final allowPhone = inst.type != AppSpace.clan ||
            personId != myPersonId ||
            _userProfile.sharePhoneWithClan;
        final bool allowAvatarInSpace;
        if (clearAvatar) {
          if (inst.type == AppSpace.clan) {
            allowAvatarInSpace =
                syncGenealogy && !_isClanStorageRef(m.avatarPath);
          } else {
            allowAvatarInSpace = true;
          }
        } else {
          allowAvatarInSpace = avatarPath != null &&
              (inst.type == AppSpace.family
                  ? (!_isClanStorageRef(avatarPath) || !isCloudBound)
                  : (syncGenealogy &&
                      (!_isFamilyStorageRef(avatarPath) || !isClanCloudBound)));
        }
        return m.copyWith(
          personId: personId,
          name: next.fullName,
          phone: allowPhone ? next.phone : m.phone,
          province: allowEmptyProvince
              ? next.province
              : (next.province.isNotEmpty ? next.province : m.province),
          birthDate: clearBirthDate ? null : (next.birthDate ?? m.birthDate),
          clearBirthDate: clearBirthDate,
          avatarPath: allowAvatarInSpace ? avatarPath : null,
          clearAvatar: allowAvatarInSpace && clearAvatar,
        );
      }).toList();
      if (changed) {
        final nextSettings = inst.settings.copyWith(members: updatedMembers);
        _spaceInstances[i] = inst.copyWith(settings: nextSettings);
        if (_activeSpaceInstanceIds[inst.type] == inst.id) {
          _spaceSettings[inst.type] = nextSettings;
        }
      }
    }

    // Reflect into Genealogy node if present
    final gm = genealogy.findMember(personId);
    if (gm != null) {
      final allowPhone =
          personId != myPersonId || _userProfile.sharePhoneWithClan;
      final nextGender = next.gender == PersonGender.male
          ? 'male'
          : (next.gender == PersonGender.female ? 'female' : gm.gender);
      final allowPortrait = syncGenealogy &&
          (clearAvatar ||
              (avatarPath != null &&
                  (!_isFamilyStorageRef(avatarPath) || !isClanCloudBound)));
      final keepExistingGmProvince = _shouldPreserveGenealogyProvince(
        gmProvince: gm.province,
        prevProvince: prev?.province,
        nextProvince: next.province,
      );
      final nextGmProvince = keepExistingGmProvince
          ? gm.province
          : (allowEmptyProvince
              ? next.province
              : (next.province.isNotEmpty ? next.province : gm.province));
      _suppressGenealogyListener = true;
      genealogy.updateMember(gm.copyWith(
        name: next.fullName,
        gender: nextGender,
        phone: allowPhone ? next.phone : gm.phone,
        province: nextGmProvince,
        birthDate: clearBirthDate ? null : (next.birthDate ?? gm.birthDate),
        clearBirthDate: clearBirthDate,
        birthYear: clearBirthDate
            ? null
            : (parsedBirthYear ?? next.birthYear ?? gm.birthYear),
        clearBirthYear: clearBirthDate,
        portraitPath: allowPortrait ? avatarPath : null,
        clearPortrait: allowPortrait && clearAvatar,
      ));
      _suppressGenealogyListener = false;
    }
  }

  /// Finds potential duplicate PersonRecords by normalized phone OR accent-insensitive name + birthYear.
  List<PersonRecord> findPotentialDuplicatePersons({
    required String name,
    String phone = '',
    int? birthYear,
    String? excludePersonId,
  }) {
    final normPhone = normalizePhoneNumber(phone);
    final normName = normalizeVietnamese(name);
    if (normPhone.isEmpty && normName.isEmpty) return const [];
    return _persons.values.where((p) {
      if (excludePersonId != null && p.id == excludePersonId) return false;
      if (normPhone.isNotEmpty &&
          p.normalizedPhone.isNotEmpty &&
          normPhone == p.normalizedPhone) {
        return true;
      }
      if (normName.isEmpty) return false;
      final sameName = normalizeVietnamese(p.fullName) == normName;
      if (!sameName) return false;
      return birthYear == null ||
          p.birthYear == null ||
          p.birthYear == birthYear;
    }).toList();
  }

  /// Computes relative Vietnamese kinship from current user/acting member to [targetPersonId].
  String relativeRelationFor(
    String? targetPersonId, {
    String fallback = 'Thành viên',
  }) {
    final actingMem = actingMemberForSpace();
    final egoId = actingMem?.effectivePersonId ?? myPersonId;
    return RelativeKinshipResolver.resolve(
      egoId: egoId,
      targetId: targetPersonId,
      members: genealogy.members,
      edges: genealogy.edges,
      persons: _persons,
      fallbackRelation: fallback,
    );
  }

  // ==================== ONBOARDING & PROGRESSIVE AUTH ====================
  /// Xoá sạch toàn bộ dữ liệu tài khoản trên máy (nhà, hồ sơ, cây gia phả,
  /// Cá nhân, Dòng họ, Két kèm tệp mã hoá, PIN két, nhắc giờ và hai khoá lưu trữ)
  /// để đưa về màn chào trống hoàn toàn. Không ghi lại [storageKey] và không
  /// phát [localChanges].
  Future<void> clearAllAccountData() async {
    _persistDebounceTimer?.cancel();
    _persistDebounceTimer = null;
    for (final d in List<VaultDocument>.from(_vaultDocs)) {
      await _cancelVaultDocReminders(d.id);
      try {
        await cryptoService.deleteStoredFile(d.encryptedFilePath);
      } catch (_) {}
      for (final pth in d.pagePaths) {
        try {
          await cryptoService.deleteStoredFile(pth);
        } catch (_) {}
      }
    }
    try {
      await cryptoService.clearAllVaultKeyAndFiles();
    } catch (_) {}
    _securityUnlockedUntil = null;
    await alarmService.cancelAll().catchError((Object _) {});
    final clearAllCb = onClearAllMediaCache;
    if (clearAllCb != null) {
      await clearAllCb().catchError((Object _) {});
    } else {
      final m = mediaService;
      if (m != null) {
        await m.clearAll().catchError((Object _) {});
      }
    }
    final fb = _fallbackMediaService;
    if (fb != null && !identical(fb, mediaService)) {
      await fb.clearAll().catchError((Object _) {});
    }
    final devicePrefs = devicePrefsJson();
    _clearToEmptyState();
    applyDevicePrefsJson(devicePrefs);
    await storage.deleteKey(storageKey).catchError((Object _) {});
    await storage.deleteKey(demoStorageKey).catchError((Object _) {});
    await storage
        .writeJson(devicePrefsKey, devicePrefs)
        .catchError((Object _) {});
    _invalidateComputedCaches();
    notifyListeners();
  }

  /// Phần cài đặt thuộc về máy chứ không thuộc tài khoản.
  Map<String, dynamic> devicePrefsJson() => {
        'themePreference': _appSettings.themePreference.name,
        'textScale': _appSettings.textScale,
        'autoSeasonalTheme': _appSettings.autoSeasonalTheme,
        'seasonalThemeOverride': _appSettings.seasonalThemeOverride,
        'locationConsent': _appSettings.locationConsent,
        'permissionPrimerSeen': _appSettings.permissionPrimerSeen,
      };

  void applyDevicePrefsJson(Map<String, dynamic> json) {
    final theme = AppThemePreference.values
        .where((e) => e.name == json['themePreference'])
        .firstOrNull;
    final consent = json['locationConsent'];
    _appSettings = _appSettings.copyWith(
      themePreference: theme ?? _appSettings.themePreference,
      textScale:
          (json['textScale'] as num?)?.toDouble() ?? _appSettings.textScale,
      autoSeasonalTheme:
          json['autoSeasonalTheme'] as bool? ?? _appSettings.autoSeasonalTheme,
      seasonalThemeOverride: json['seasonalThemeOverride'] as String? ??
          _appSettings.seasonalThemeOverride,
      locationConsent:
          consent is String && const {'ask', 'on', 'off'}.contains(consent)
              ? consent
              : _appSettings.locationConsent,
      permissionPrimerSeen: json['permissionPrimerSeen'] == true ||
          _appSettings.permissionPrimerSeen,
    );
  }

  /// Xong màn chào nhờ vào (lại) một nhà trên server: dữ liệu Gia đình đã
  /// nhận từ server, chỉ cần đóng màn chào.
  void completeOnboardingCloud() {
    _authAccount = _authAccount.copyWith(
      onboardingCompleted: true,
      isExploreMode: false,
    );
    unawaited(storage.deleteKey(demoStorageKey).catchError((Object _) {}));
    _changedWithoutSync();
  }

  /// Vào chế độ "Dùng thử" tách riêng trong [demoStorageKey], không chạm
  /// [storageKey], không đặt nhắc giờ và không phát [localChanges].
  Future<void> enterExploreMode({bool? withDemoExtras}) async {
    if (isAnyCloudBound) {
      throw StateError(appL10n.settingsSignOutBeforeSample);
    }
    _persistDebounceTimer?.cancel();
    _persistDebounceTimer = null;
    if (!isExploreMode && _authAccount.onboardingCompleted) {
      await storage.writeJson(storageKey, toJson());
    }
    final sample = FamilyHubState.sample(
      storage: MemoryKeyValueStore(),
      alarmService: MockLocalAlarmService(),
      withDemoExtras: withDemoExtras,
      isExploreMode: true,
    );
    final sampleJson = sample.toJson();
    sample.dispose();
    _clearToEmptyState();
    _applyJson(sampleJson);
    _authAccount = _authAccount.copyWith(
      isExploreMode: true,
      onboardingCompleted: true,
    );
    await storage.writeJson(demoStorageKey, toJson());
    _invalidateComputedCaches();
    notifyListeners();
  }

  /// Thoát chế độ "Dùng thử": xoá [demoStorageKey], nạp lại sổ thật từ
  /// [storageKey] nếu có (kèm đặt lại nhắc thật), hoặc về trạng thái trống.
  Future<void> exitExploreMode() async {
    _persistDebounceTimer?.cancel();
    _persistDebounceTimer = null;
    await storage.deleteKey(demoStorageKey);
    final realSaved = await storage.readJson(storageKey);
    _clearToEmptyState();
    if (realSaved != null) {
      _applyJson(realSaved);
      _authAccount = _authAccount.copyWith(isExploreMode: false);
      _rebuildPersonRegistry(preserveExisting: true);
      if (_authAccount.onboardingCompleted) {
        await _rescheduleAllRealAlarms();
      }
    } else {
      _authAccount = const AuthAccount(
        onboardingCompleted: false,
        isExploreMode: false,
      );
    }
    _invalidateComputedCaches();
    notifyListeners();
  }

  /// Creates a clean, real-user Family Hub workspace with zero sample data.
  void completeOnboardingCreateNew({
    required String fullName,
    String nickname = '',
    PersonGender? gender,
    String birthDate = '',
    String phone = '',
    String province = '',
    required String familyName,
    String clanName = '',
    List<({String name, String relation, PersonGender gender, String phone})>
        quickRelatives = const [],
    bool finishOnboarding = true,
  }) {
    final cleanName = fullName.trim();
    final cleanNick = nickname.trim().isNotEmpty
        ? nickname.trim()
        : cleanName.split(' ').last;
    final cleanFam = familyName.trim().isNotEmpty
        ? familyName.trim()
        : appL10n.spaceDefaultFamilyName(cleanNick);
    final selfPersonId = _newUniqueId('p_self', _persons.keys);
    final parsedBirthYear = int.tryParse(birthDate.split('/').last);

    if (_medicineDoses.isNotEmpty ||
        _tasks.isNotEmpty ||
        _customEvents.isNotEmpty ||
        _vaultDocs.isNotEmpty) {
      unawaited(alarmService.cancelAll().catchError((Object _) {}));
    }

    // Clear all sample domain records so real user starts clean
    _careLastContactedIso.clear();
    _careSnoozedUntilIso.clear();
    _careMutedPersonIds.clear();
    _loveMessages.clear();
    _medicineDoses.clear();
    _shoppingList.clear();
    _expenses.clear();
    _recurringBills.clear();
    _loans.clear();
    _vaultDocs.clear();
    _vaultAuditLogs
      ..clear()
      ..add(VaultAuditEntry(
        timestamp: appL10n.sosIncomingJustNow,
        action: appL10n.auditFamilyCreated,
      ));
    _emergencyGrant = EmergencyBreakGlassGrant(
      grantedToName: '',
      grantedToRelation: '',
      active: false,
      expiresAt: DateTime.fromMillisecondsSinceEpoch(0),
    );
    _vaccines.clear();
    _vehicles.clear();
    _sharedNotes.clear();
    _examSchedules.clear();
    _scholarshipAwards.clear();
    _seniorContacts.clear();
    _sosLog.clear();
    _customEvents.clear();
    _tasks.clear();
    _plans.clear();
    _spaceInvites.clear();
    _claimRequests.clear();
    _savedNotifications.clear();
    _readNotificationIds.clear();
    _archivedNotificationIds.clear();
    _snoozedNotificationUntilIso.clear();
    _familyMessages.clear();
    _eventRsvps.clear();
    _invitations.clear();
    _actingMemberId = null;
    _isSeniorMode = false;
    _menu.clear();
    // Everything added after the first release starts empty too.
    _dishes.clear();
    _mealSlots
      ..clear()
      ..add('toi');
    _heritageArticles.clear();
    _medicalVisits.clear();
    _medicineStocks.clear();
    _medTakes.clear();
    _vitals.clear();
    _dietTags.clear();
    _classSchedules.clear();
    _studentProfiles.clear();
    _termResults.clear();
    _schoolFees.clear();
    _maintenanceLogs.clear();
    _appliances.clear();
    _applianceRepairs.clear();
    _scholarshipSubmissions.clear();
    _scholarshipRounds.clear();
    _fundCampaigns.clear();
    _fundEntries.clear();
    _fundAccount = const FundAccount();
    _categoryBudgets.clear();
    _mergeSnapshots.clear();
    _treeChanges.clear();
    _loveMessages.clear();
    _splits.clear();
    _wheelOptions.clear();

    // Create fresh Person + Genealogy + SpaceMembers
    _persons.clear();
    final familyMembers = <SpaceMember>[
      SpaceMember(
        id: 'fm_self',
        personId: selfPersonId,
        name: cleanName,
        relation: 'Bản thân',
        note: 'Chủ hộ',
        role: 'Quản trị',
        accessLevel: SpaceAccessLevel.admin,
        phone: phone.trim(),
        province: province.trim(),
        birthDate: birthDate.trim().isEmpty ? null : birthDate.trim(),
      ),
    ];
    final genMembers = <ClanMember>[
      ClanMember(
        id: selfPersonId,
        name: cleanName,
        relation: 'Tôi (Chủ hộ)',
        branch: 'Chi chính',
        generation: 2,
        birthYear: parsedBirthYear,
        birthDate: birthDate.trim().isEmpty ? null : birthDate.trim(),
        isAlive: true,
        phone: phone.trim(),
        province: province.trim(),
        side: 'SELF',
        gender: gender == PersonGender.male
            ? 'male'
            : (gender == PersonGender.female ? 'female' : ''),
      ),
    ];
    final genEdges = <RelationEdge>[];
    final selfChildren = <String>[];
    String? selfSpouseId;
    String? selfParentId;

    var seq = 1;
    for (final rel in quickRelatives) {
      if (rel.name.trim().isEmpty) continue;
      final pid = _newUniqueId('p_rel', _persons.keys);
      seq++;
      final relLower = rel.relation.toLowerCase();
      final isSpouse = relLower.contains('vợ') || relLower.contains('chồng');
      final isParent = relLower == 'bố' || relLower == 'mẹ';
      final isChild = relLower.contains('con');

      familyMembers.add(SpaceMember(
        id: 'fm_$seq',
        personId: pid,
        name: rel.name.trim(),
        relation: rel.relation,
        role:
            isSpouse ? 'Quản trị' : (isParent ? 'Cần chăm sóc' : 'Thành viên'),
        accessLevel: isSpouse
            ? SpaceAccessLevel.admin
            : (isParent ? SpaceAccessLevel.viewer : SpaceAccessLevel.member),
        phone: rel.phone.trim(),
        province: province.trim(),
      ));

      if (isSpouse) {
        selfSpouseId = pid;
        genEdges.add(RelationEdge(from: selfPersonId, to: pid, type: 'SPOUSE'));
      } else if (isParent) {
        selfParentId ??= pid;
        genEdges.add(
            RelationEdge(from: pid, to: selfPersonId, type: 'PARENT_CHILD'));
      } else if (isChild) {
        selfChildren.add(pid);
        genEdges.add(
            RelationEdge(from: selfPersonId, to: pid, type: 'PARENT_CHILD'));
      }

      genMembers.add(ClanMember(
        id: pid,
        name: rel.name.trim(),
        relation: rel.relation,
        branch: isSpouse ? 'Bên Ngoại' : 'Chi chính',
        generation: isParent ? 1 : (isChild ? 3 : 2),
        isAlive: true,
        phone: rel.phone.trim(),
        province: province.trim(),
        parentId: isChild ? selfPersonId : null,
        spouseId: isSpouse ? selfPersonId : null,
        side: isSpouse ? 'SPOUSE' : 'PATERNAL',
        childrenIds: isParent ? [selfPersonId] : const [],
      ));

      _persons[pid] = PersonRecord(
        id: pid,
        fullName: rel.name.trim(),
        gender: rel.gender,
        phone: rel.phone.trim(),
        province: province.trim(),
        isAlive: true,
        lifecycleStatus: PersonLifecycleStatus.managed,
      );
    }

    genMembers[0] = genMembers[0].copyWith(
      parentId: selfParentId,
      spouseId: selfSpouseId,
      childrenIds: selfChildren,
    );

    _suppressGenealogyListener = true;
    genealogy.loadFromJson({
      'egoMemberId': selfPersonId,
      'members': genMembers.map((e) => e.toJson()).toList(),
      'edges': genEdges.map((e) => e.toJson()).toList(),
      'history': const [],
    });
    _suppressGenealogyListener = false;

    _userProfile = blankProfile.copyWith(
      fullName: cleanName,
      nickname: cleanNick,
      gender: gender,
      clearGender: gender == null,
      phone: phone.trim(),
      birthDate: birthDate.trim(),
      province: province.trim(),
      linkedGenealogyMemberId: selfPersonId,
      emergencyContactName: quickRelatives.isNotEmpty
          ? '${quickRelatives.first.name} (${quickRelatives.first.relation})'
          : '',
      emergencyContactPhone:
          quickRelatives.isNotEmpty ? quickRelatives.first.phone : '',
    );

    _authAccount = _authAccount.copyWith(
      displayName: cleanName,
      phone: phone.trim(),
      email: _authAccount.email == 'hung.nguyen@familyhub.vn'
          ? ''
          : _authAccount.email,
      claimedPersonId: selfPersonId,
      // Luồng bắt đầu mới còn bước Mời và xin quyền sau khi tạo sổ (L-006):
      // khi đó màn chào tự đóng bằng [completeOnboardingCloud].
      onboardingCompleted: finishOnboarding || _authAccount.onboardingCompleted,
      isExploreMode: false,
      lastLoginAtIso: hubNow().toIso8601String(),
    );

    if (_appSettings.vaultPin == '1234') {
      _appSettings = _appSettings.copyWith(
        vaultPin: '',
        vaultPinInitialized: false,
      );
    }

    final defaults = SpaceSettings.createDefaults();
    final personalSettings = defaults[AppSpace.personal]!;
    final familySettings = defaults[AppSpace.family]!.copyWith(
      name: cleanFam,
      members: familyMembers,
    );
    // No clan at onboarding (DEC-001); joining or starting one is opt-in.
    final clanSettings = defaults[AppSpace.clan]!.copyWith(
      name: '',
      clanHeadName: '',
      clanBranch: '',
      members: const [],
    );
    _clanEnabled = false;

    _spaceSettings[AppSpace.personal] = personalSettings;
    _spaceSettings[AppSpace.family] = familySettings;
    _spaceSettings[AppSpace.clan] = clanSettings;
    _spaceInstances
      ..clear()
      ..addAll([
        SpaceInstance(
            id: 'personal_default',
            type: AppSpace.personal,
            settings: personalSettings),
        SpaceInstance(
            id: 'family_default',
            type: AppSpace.family,
            settings: familySettings),
      ]);
    _activeSpaceInstanceIds[AppSpace.personal] = 'personal_default';
    _activeSpaceInstanceIds[AppSpace.family] = 'family_default';
    _activeSpaceInstanceIds[AppSpace.clan] = 'clan_default';
    _activeSpace = AppSpace.family;

    _persons[selfPersonId] = PersonRecord(
      id: selfPersonId,
      fullName: cleanName,
      nickname: cleanNick,
      gender: gender ?? PersonGender.other,
      birthDate: birthDate.trim().isEmpty ? null : birthDate.trim(),
      birthYear: parsedBirthYear,
      phone: phone.trim(),
      province: province.trim(),
      isAlive: true,
      lifecycleStatus: PersonLifecycleStatus.claimed,
      claimedByAccountId: _authAccount.id,
    );

    _rebuildPersonRegistry(preserveExisting: true);
    unawaited(storage.deleteKey(demoStorageKey).catchError((Object _) {}));
    _commit();
  }

  // ==================== INVITES, SENIOR QR PAIRING, CLAIM & MERGE ====================
  String _generateInviteCode(String prefix) {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final used = {for (final i in _spaceInvites) i.code};
    while (true) {
      final buf = StringBuffer('$prefix-');
      for (var i = 0; i < 4; i++) {
        buf.write(chars[_fundIdRandom.nextInt(chars.length)]);
      }
      final code = buf.toString();
      if (!used.contains(code)) return code;
    }
  }

  SpaceInvite createSpaceInvite({
    required AppSpace space,
    String? targetPersonId,
    String? targetPersonName,
    SpaceAccessLevel presetAccessLevel = SpaceAccessLevel.member,
    bool isSeniorPairing = false,
    int validDays = 7,
    int? maxUses,
  }) {
    final now = hubNow();
    final prefix =
        isSeniorPairing ? 'SR' : (space == AppSpace.clan ? 'CL' : 'FH');
    final code = _generateInviteCode(prefix);
    final invite = SpaceInvite(
      id: _newUniqueId('inv', _spaceInvites.map((i) => i.id)),
      spaceInstanceId: activeSpaceInstanceId(space),
      spaceType: space,
      spaceName: spaceTitleFor(space),
      code: code,
      targetPersonId: targetPersonId,
      targetPersonName: targetPersonName,
      presetAccessLevel:
          isSeniorPairing ? SpaceAccessLevel.viewer : presetAccessLevel,
      isSeniorPairing: isSeniorPairing,
      createdByName: actingDisplayName,
      createdAtIso: now.toIso8601String(),
      expiresAtIso: (isSeniorPairing
              ? now.add(const Duration(minutes: 30))
              : now.add(Duration(days: validDays)))
          .toIso8601String(),
      maxUses: maxUses ?? (targetPersonId != null || isSeniorPairing ? 1 : 25),
    );
    _spaceInvites.insert(0, invite);

    if (targetPersonId != null && targetPersonId.isNotEmpty) {
      final p = _persons[targetPersonId];
      if (p != null && p.lifecycleStatus == PersonLifecycleStatus.managed) {
        _persons[targetPersonId] =
            p.copyWith(lifecycleStatus: PersonLifecycleStatus.invited);
      }
    }
    _commit();
    return invite;
  }

  void revokeSpaceInvite(String inviteId) {
    final idx = _spaceInvites.indexWhere((i) => i.id == inviteId);
    if (idx == -1) return;
    _spaceInvites[idx] = _spaceInvites[idx].copyWith(revoked: true);
    _commit();
  }

  SpaceInvite? findInviteByCode(String rawCode) {
    final normalized = rawCode.trim().toUpperCase().replaceAll(' ', '');
    if (normalized.isEmpty) return null;
    for (final inv in _spaceInvites) {
      if (inv.code.toUpperCase() == normalized) return inv;
    }
    return null;
  }

  /// Someone who has not set up the app yet (first run or "xem thử").
  bool get isNewUser =>
      !_authAccount.onboardingCompleted || _authAccount.isExploreMode;

  /// A profile with nothing filled in: a new user must not inherit the
  /// sample person's email, blood type, contacts or address.
  static const UserProfileSettings blankProfile = UserProfileSettings(
    fullName: '',
    nickname: '',
    phone: '',
    email: '',
    birthDate: '',
    bloodType: '',
    medicalNotes: '',
    linkedGenealogyMemberId: '',
    emergencyContactName: '',
    emergencyContactPhone: '',
    breakGlassDelegateName: '',
  );

  InviteRedemptionResult redeemInviteCode({
    required String code,
    required String requesterName,
    String requesterPhone = '',
    bool requesterPhoneVerified = false,
    String? selectedTargetPersonId,
  }) {
    final newUser = isNewUser;
    final baseProfile = newUser ? blankProfile : _userProfile;
    final invite = findInviteByCode(code);
    if (invite == null) {
      return InviteRedemptionResult(
        success: false,
        message: appL10n.inviteRedeemNotFound,
      );
    }
    if (!invite.isValidAt(hubNow())) {
      return InviteRedemptionResult(
        success: false,
        message: appL10n.inviteRedeemExpired,
      );
    }

    final idx = _spaceInvites.indexWhere((i) => i.id == invite.id);
    void consumeInvite() {
      // Joining a clan by code is how a clan becomes visible (DEC-001/003).
      if (invite.spaceType == AppSpace.clan) _clanEnabled = true;
      if (idx != -1) {
        _spaceInvites[idx] =
            _spaceInvites[idx].copyWith(usedCount: invite.usedCount + 1);
      }
    }

    // 1. Senior Companion QR Pairing (passwordless elderly setup!)
    if (invite.isSeniorPairing) {
      final pid = invite.targetPersonId;
      if (pid == null || !_persons.containsKey(pid)) {
        return InviteRedemptionResult(
          success: false,
          message: appL10n.inviteRedeemSeniorNoProfile,
        );
      }
      final target = _persons[pid]!;
      consumeInvite();
      _authAccount = AuthAccount(
        id: 'acc_senior_$pid',
        provider: AuthProviderType.seniorQr,
        phone: target.phone,
        displayName: target.fullName,
        isVerified: true,
        claimedPersonId: pid,
        onboardingCompleted: true,
        isExploreMode: false,
        lastLoginAtIso: hubNow().toIso8601String(),
      );
      _userProfile = baseProfile.copyWith(
        fullName: target.fullName,
        nickname:
            target.nickname.isNotEmpty ? target.nickname : target.fullName,
        phone: target.phone,
        linkedGenealogyMemberId: pid,
      );
      syncPersonFields(
        personId: pid,
        lifecycleStatus: PersonLifecycleStatus.claimed,
        claimedByAccountId: _authAccount.id,
      );
      _isSeniorMode = true;
      _appSettings = _appSettings.copyWith(launchInSeniorMode: true);
      unawaited(storage.deleteKey(demoStorageKey).catchError((Object _) {}));
      _commit();
      return InviteRedemptionResult(
        success: true,
        enteredSeniorMode: true,
        linkedPersonId: pid,
        message:
            appL10n.inviteRedeemSeniorPaired(target.fullName),
      );
    }

    // 2. Direct 1-1 Invite bound to a specific PersonRecord
    if (invite.isDirectInvite) {
      final pid = invite.targetPersonId!;
      final target = _persons[pid];
      if (target == null || !target.isAlive) {
        return InviteRedemptionResult(
          success: false,
          message: appL10n.inviteRedeemTargetMissing,
        );
      }
      consumeInvite();
      _authAccount = _authAccount.copyWith(
        displayName: target.fullName,
        phone: requesterPhone.trim().isNotEmpty
            ? requesterPhone.trim()
            : target.phone,
        claimedPersonId: pid,
        onboardingCompleted: true,
        isExploreMode: false,
        lastLoginAtIso: hubNow().toIso8601String(),
      );
      _userProfile = baseProfile.copyWith(
        fullName: target.fullName,
        phone: requesterPhone.trim().isNotEmpty
            ? requesterPhone.trim()
            : target.phone,
        linkedGenealogyMemberId: pid,
      );
      if (genealogy.findMember(pid) != null) {
        _suppressGenealogyListener = true;
        genealogy.setEgoMember(pid);
        _suppressGenealogyListener = false;
      }
      syncPersonFields(
        personId: pid,
        phone: requesterPhone.trim().isNotEmpty ? requesterPhone.trim() : null,
        lifecycleStatus: PersonLifecycleStatus.claimed,
        claimedByAccountId: _authAccount.id,
      );
      unawaited(storage.deleteKey(demoStorageKey).catchError((Object _) {}));
      selectSpaceInstance(invite.spaceInstanceId);
      return InviteRedemptionResult(
        success: true,
        linkedPersonId: pid,
        message:
            appL10n.inviteRedeemLinked(target.fullName, invite.spaceName),
      );
    }

    // 3. Group Invite: auto-match by verified phone first
    final normPhone = normalizePhoneNumber(requesterPhone);
    if (requesterPhoneVerified && normPhone.isNotEmpty) {
      final phoneMatch = _persons.values.where((p) =>
          p.isAlive &&
          p.lifecycleStatus != PersonLifecycleStatus.claimed &&
          p.normalizedPhone == normPhone);
      if (phoneMatch.isNotEmpty) {
        final target = phoneMatch.first;
        consumeInvite();
        _authAccount = _authAccount.copyWith(
          displayName: target.fullName,
          phone: requesterPhone.trim(),
          isVerified: true,
          claimedPersonId: target.id,
          onboardingCompleted: true,
          isExploreMode: false,
        );
        _userProfile = baseProfile.copyWith(
          fullName: target.fullName,
          phone: requesterPhone.trim(),
          linkedGenealogyMemberId: target.id,
        );
        syncPersonFields(
          personId: target.id,
          lifecycleStatus: PersonLifecycleStatus.claimed,
          claimedByAccountId: _authAccount.id,
        );
        unawaited(storage.deleteKey(demoStorageKey).catchError((Object _) {}));
        selectSpaceInstance(invite.spaceInstanceId);
        return InviteRedemptionResult(
          success: true,
          linkedPersonId: target.id,
          message:
              appL10n.inviteRedeemPhoneMatched(target.fullName),
        );
      }
    }

    // 4. Group Invite: name/selected shadow profile -> requires Admin / Clan Head approval
    PersonRecord? shadowCandidate;
    if (selectedTargetPersonId != null && selectedTargetPersonId.isNotEmpty) {
      final picked = _persons[selectedTargetPersonId];
      if (picked != null &&
          picked.isAlive &&
          picked.lifecycleStatus != PersonLifecycleStatus.claimed) {
        shadowCandidate = picked;
      }
    } else {
      final dups = findPotentialDuplicatePersons(
        name: requesterName,
        phone: requesterPhone,
      ).where((p) =>
          p.isAlive && p.lifecycleStatus != PersonLifecycleStatus.claimed);
      if (dups.isNotEmpty) shadowCandidate = dups.first;
    }

    if (shadowCandidate != null) {
      consumeInvite();
      final req = ProfileClaimRequest(
        id: _newUniqueId('claim', _claimRequests.map((c) => c.id)),
        spaceInstanceId: invite.spaceInstanceId,
        spaceType: invite.spaceType,
        targetPersonId: shadowCandidate.id,
        targetPersonName: shadowCandidate.fullName,
        requesterName: requesterName.trim(),
        requesterPhone: requesterPhone.trim(),
        requesterAccountId: _authAccount.id,
        matchReason:
            appL10n.claimMatchInSpace(
                shadowCandidate.fullName, invite.spaceName),
        status: ClaimRequestStatus.pending,
        createdAtIso: hubNow().toIso8601String(),
      );
      _claimRequests.insert(0, req);
      _authAccount = _authAccount.copyWith(
        onboardingCompleted: true,
        isExploreMode: false,
      );
      unawaited(storage.deleteKey(demoStorageKey).catchError((Object _) {}));
      _commit();
      return InviteRedemptionResult(
        success: true,
        pendingApproval: true,
        linkedPersonId: shadowCandidate.id,
        claimRequestId: req.id,
        message:
            appL10n.inviteRedeemClaimSent(shadowCandidate.fullName),
      );
    }

    // 5. No shadow match. If I already have my own profile (my own family),
    // keep it and link that same person into the new space (DEC-003).
    consumeInvite();
    final mine = myPersonId;
    if (mine.isNotEmpty && _persons.containsKey(mine)) {
      _authAccount = _authAccount.copyWith(
        onboardingCompleted: true,
        isExploreMode: false,
      );
      final me = _persons[mine]!;
      final already = spaceSettings(invite.spaceType)
          .members
          .any((m) => m.effectivePersonId == mine);
      if (!already) {
        addSpaceMember(
          invite.spaceType,
          SpaceMember(
            id: _newUniqueId(
              'mem_join',
              spaceSettings(invite.spaceType).members.map((m) => m.id),
            ),
            personId: mine,
            name: me.fullName,
            relation: 'Thành viên',
            role: invite.presetAccessLevel.shortLabelFor(invite.spaceType),
            accessLevel: invite.presetAccessLevel,
            phone: me.phone,
          ),
        );
      }
      unawaited(storage.deleteKey(demoStorageKey).catchError((Object _) {}));
      selectSpaceInstance(invite.spaceInstanceId);
      return InviteRedemptionResult(
        success: true,
        linkedPersonId: mine,
        message: appL10n.inviteRedeemJoinedOwn(invite.spaceName),
      );
    }
    final newPid = _newUniqueId('p_join', _persons.keys);
    final cleanName = requesterName.trim().isNotEmpty
        ? requesterName.trim()
        : _userProfile.fullName;
    _persons[newPid] = PersonRecord(
      id: newPid,
      fullName: cleanName,
      phone: requesterPhone.trim(),
      isAlive: true,
      lifecycleStatus: PersonLifecycleStatus.claimed,
      claimedByAccountId: _authAccount.id,
    );
    addSpaceMember(
      invite.spaceType,
      SpaceMember(
        id: _newUniqueId(
          'mem_join',
          spaceSettings(invite.spaceType).members.map((m) => m.id),
        ),
        personId: newPid,
        name: cleanName,
        relation: 'Thành viên',
        role: invite.presetAccessLevel.shortLabelFor(invite.spaceType),
        accessLevel: invite.presetAccessLevel,
        phone: requesterPhone.trim(),
      ),
    );
    _authAccount = _authAccount.copyWith(
      displayName: cleanName,
      phone: requesterPhone.trim(),
      claimedPersonId: newPid,
      onboardingCompleted: true,
      isExploreMode: false,
    );
    unawaited(storage.deleteKey(demoStorageKey).catchError((Object _) {}));
    _commit();
    return InviteRedemptionResult(
      success: true,
      linkedPersonId: newPid,
      message: appL10n.inviteRedeemJoinedNew(invite.spaceName, cleanName),
    );
  }

  void approveClaimRequest(String requestId) {
    final idx = _claimRequests.indexWhere((c) => c.id == requestId);
    if (idx == -1) return;
    final req = _claimRequests[idx];
    if (!canReviewClaim(req)) return;
    _claimRequests[idx] = req.copyWith(status: ClaimRequestStatus.approved);
    syncPersonFields(
      personId: req.targetPersonId,
      phone: req.requesterPhone.isNotEmpty ? req.requesterPhone : null,
      lifecycleStatus: PersonLifecycleStatus.claimed,
      claimedByAccountId: req.requesterAccountId,
    );
    logVaultAudit(
      appL10n.auditClaimApproved(req.targetPersonName, req.requesterName),
    );
    _commit();
  }

  void rejectClaimRequest(String requestId) {
    final idx = _claimRequests.indexWhere((c) => c.id == requestId);
    if (idx == -1) return;
    if (!canReviewClaim(_claimRequests[idx])) return;
    _claimRequests[idx] =
        _claimRequests[idx].copyWith(status: ClaimRequestStatus.rejected);
    _commit();
  }

  /// Merges [duplicatePersonId] into [primaryPersonId], preserving graph edges,
  /// richer contact/biographical info, and task/member references with zero data loss.
  bool mergeDuplicatePersons({
    required String primaryPersonId,
    required String duplicatePersonId,
  }) {
    if (primaryPersonId == duplicatePersonId) return false;
    final primary = _persons[primaryPersonId];
    final dup = _persons[duplicatePersonId];
    if (primary == null || dup == null) return false;

    final merged = primary.copyWith(
      phone: primary.phone.isNotEmpty ? primary.phone : dup.phone,
      province: primary.province.isNotEmpty ? primary.province : dup.province,
      birthDate: primary.birthDate ?? dup.birthDate,
      birthYear: primary.birthYear ?? dup.birthYear,
      gender:
          primary.gender != PersonGender.other ? primary.gender : dup.gender,
      lifecycleStatus:
          primary.lifecycleStatus == PersonLifecycleStatus.claimed ||
                  dup.lifecycleStatus == PersonLifecycleStatus.claimed
              ? PersonLifecycleStatus.claimed
              : primary.lifecycleStatus,
      claimedByAccountId: primary.claimedByAccountId ?? dup.claimedByAccountId,
    );
    _persons[primaryPersonId] = merged;
    _persons.remove(duplicatePersonId);

    // 1. Rewrite SpaceMember personIds & deduplicate within each SpaceInstance
    for (var i = 0; i < _spaceInstances.length; i++) {
      final inst = _spaceInstances[i];
      final seenPids = <String>{};
      final nextMembers = <SpaceMember>[];
      for (final m in inst.settings.members) {
        final mappedPid = m.effectivePersonId == duplicatePersonId
            ? primaryPersonId
            : m.effectivePersonId;
        if (!seenPids.add(mappedPid)) continue;
        nextMembers.add(mappedPid == primaryPersonId
            ? m.copyWith(
                personId: primaryPersonId,
                name: merged.fullName,
                phone: merged.phone,
                province: merged.province,
              )
            : m);
      }
      final nextSettings = inst.settings.copyWith(members: nextMembers);
      _spaceInstances[i] = inst.copyWith(settings: nextSettings);
      if (_activeSpaceInstanceIds[inst.type] == inst.id) {
        _spaceSettings[inst.type] = nextSettings;
      }
    }

    // 2. Rewrite Genealogy nodes & edges cleanly without self-loops
    final gmPrimary = genealogy.findMember(primaryPersonId);
    final gmDup = genealogy.findMember(duplicatePersonId);
    if (gmPrimary != null && gmDup != null) {
      final combinedChildren = <String>{
        ...gmPrimary.childrenIds,
        ...gmDup.childrenIds,
      }
        ..remove(primaryPersonId)
        ..remove(duplicatePersonId);
      final rewrittenMembers =
          genealogy.members.where((m) => m.id != duplicatePersonId).map((m) {
        if (m.id == primaryPersonId) {
          return m.copyWith(
            phone: m.phone.isNotEmpty ? m.phone : gmDup.phone,
            province: m.province.isNotEmpty ? m.province : gmDup.province,
            biography: m.biography.isNotEmpty ? m.biography : gmDup.biography,
            burialPlace:
                m.burialPlace.isNotEmpty ? m.burialPlace : gmDup.burialPlace,
            parentId: m.parentId ??
                (gmDup.parentId == primaryPersonId ? null : gmDup.parentId),
            spouseId: m.spouseId ??
                (gmDup.spouseId == primaryPersonId ? null : gmDup.spouseId),
            childrenIds: combinedChildren.toList(),
          );
        }
        return m.copyWith(
          parentId:
              m.parentId == duplicatePersonId ? primaryPersonId : m.parentId,
          spouseId:
              m.spouseId == duplicatePersonId ? primaryPersonId : m.spouseId,
          childrenIds: m.childrenIds
              .map((c) => c == duplicatePersonId ? primaryPersonId : c)
              .toSet()
              .toList(),
        );
      }).toList();

      final seenEdgeKeys = <String>{};
      final rewrittenEdges = <RelationEdge>[];
      for (final e in genealogy.edges) {
        final from = e.from == duplicatePersonId ? primaryPersonId : e.from;
        final to = e.to == duplicatePersonId ? primaryPersonId : e.to;
        if (from == to) continue;
        final key = '$from|$to|${e.type}';
        if (seenEdgeKeys.add(key)) {
          rewrittenEdges.add(RelationEdge(from: from, to: to, type: e.type));
        }
      }
      _suppressGenealogyListener = true;
      genealogy.loadFromJson({
        'egoMemberId': genealogy.egoMemberId == duplicatePersonId
            ? primaryPersonId
            : genealogy.egoMemberId,
        'members': rewrittenMembers.map((e) => e.toJson()).toList(),
        'edges': rewrittenEdges.map((e) => e.toJson()).toList(),
      });
      _suppressGenealogyListener = false;
    }

    if (_userProfile.linkedGenealogyMemberId == duplicatePersonId) {
      _userProfile =
          _userProfile.copyWith(linkedGenealogyMemberId: primaryPersonId);
    }
    if (_authAccount.claimedPersonId == duplicatePersonId) {
      _authAccount = _authAccount.copyWith(claimedPersonId: primaryPersonId);
    }

    logVaultAudit(
      appL10n.auditProfilesMerged(
          dup.fullName, duplicatePersonId, merged.fullName, primaryPersonId),
    );
    _commit();
    return true;
  }

  /// Safe 2-step Admin / Clan Head transfer guaranteeing at least 1 admin remains.
  bool transferSpaceAdmin({
    required AppSpace space,
    required String fromMemberId,
    required String toMemberId,
  }) {
    if (fromMemberId == toMemberId) return false;
    final current = spaceSettings(space);
    final hasTo = current.members.any((m) => m.id == toMemberId);
    final hasFrom = current.members.any((m) => m.id == fromMemberId);
    if (!hasTo || !hasFrom) return false;

    String? newHeadName;
    final nextMembers = current.members.map((m) {
      if (m.id == toMemberId) {
        newHeadName = m.name;
        return m.copyWith(
          accessLevel: SpaceAccessLevel.admin,
          role: space == AppSpace.clan ? 'Quản trị' : 'Quản trị',
        );
      }
      if (m.id == fromMemberId) {
        return m.copyWith(
          accessLevel: space == AppSpace.clan
              ? SpaceAccessLevel.manager
              : SpaceAccessLevel.member,
          role: space == AppSpace.clan ? 'Ban quản trị' : 'Thành viên',
        );
      }
      return m;
    }).toList();

    _spaceSettings[space] = current.copyWith(
      members: nextMembers,
      clanHeadName: space == AppSpace.clan && newHeadName != null
          ? newHeadName
          : current.clanHeadName,
    );
    _syncActiveSpaceInstance();
    logVaultAudit(
      appL10n.auditAdminTransferred(newHeadName ?? toMemberId),
    );
    _commit();
    return true;
  }

  // ==================== 3-TIER SETTINGS ====================
  AppSettings _appSettings = const AppSettings();
  UserProfileSettings _userProfile = const UserProfileSettings();
  final Map<AppSpace, SpaceSettings> _spaceSettings =
      SpaceSettings.createDefaults();

  AppSettings get appSettings => _appSettings;
  UserProfileSettings get userProfile => _userProfile;

  /// Active subtle seasonal theme resolved offline via Lunar/Solar calendar
  /// (or manual preview override from App Settings).
  HubSeasonalTheme get activeSeasonalTheme => SeasonalThemeResolver.resolve(
        date: hubNow(),
        userBirthDate: _userProfile.birthDate,
        autoEnabled: _appSettings.autoSeasonalTheme,
        overrideKey: _appSettings.seasonalThemeOverride,
      );

  SpaceSettings spaceSettings([AppSpace? space]) =>
      _spaceSettings[space ?? _activeSpace]!;

  void updateAppSettings(AppSettings updated) {
    final prevBillsAndVehicles = _appSettings.notifyBillsAndVehicles;
    _appSettings = updated;
    if (updated.launchInSeniorMode && !_isSeniorMode) {
      _isSeniorMode = true;
    }
    if (!isExploreMode &&
        prevBillsAndVehicles != updated.notifyBillsAndVehicles) {
      for (final doc in List<VaultDocument>.from(_vaultDocs)) {
        if (updated.notifyBillsAndVehicles) {
          unawaited(_scheduleVaultDocReminders(doc));
        } else {
          unawaited(_cancelVaultDocReminders(doc.id));
        }
      }
    }
    _commit();
    onAppSettingsChanged?.call();
  }

  void updateUserProfile(UserProfileSettings updated) {
    final pid = myPersonId;
    final prevAvatar = _userProfile.avatarPath;
    final prevProfileProvince = _userProfile.province;
    final effectiveUpdated = !canEditMyAvatar
        ? updated.copyWith(
            avatarPath: prevAvatar,
            clearAvatar: prevAvatar == null,
          )
        : updated;
    final nextAvatar = effectiveUpdated.avatarPath;
    final avatarChanged = nextAvatar != prevAvatar;
    _userProfile = effectiveUpdated;
    if (avatarChanged && !_authAccount.googlePhotoImported) {
      // Người dùng đã tự chọn hoặc xoá ảnh: không tự lấy ảnh Google nữa.
      _authAccount = _authAccount.copyWith(googlePhotoImported: true);
    }
    if (effectiveUpdated.linkedGenealogyMemberId.isNotEmpty &&
        genealogy.members
            .any((m) => m.id == effectiveUpdated.linkedGenealogyMemberId)) {
      _suppressGenealogyListener = true;
      genealogy.setEgoMember(effectiveUpdated.linkedGenealogyMemberId);
      _suppressGenealogyListener = false;
    }
    _authAccount = _authAccount.copyWith(
      displayName: effectiveUpdated.fullName,
      phone: effectiveUpdated.phone,
      email: effectiveUpdated.email,
    );
    if (pid.isNotEmpty) {
      syncPersonFields(
        personId: pid,
        fullName: effectiveUpdated.fullName,
        nickname: effectiveUpdated.nickname,
        gender: effectiveUpdated.gender ??
            _persons[pid]?.gender ??
            PersonGender.other,
        phone: effectiveUpdated.phone,
        province: effectiveUpdated.province,
        birthDate: effectiveUpdated.birthDate.isEmpty
            ? null
            : effectiveUpdated.birthDate,
        clearBirthDate: effectiveUpdated.birthDate.isEmpty,
        allowEmptyProvince: true,
        lifecycleStatus: PersonLifecycleStatus.claimed,
        claimedByAccountId: _authAccount.id,
        avatarPath: avatarChanged ? nextAvatar : null,
        clearAvatar: avatarChanged && nextAvatar == null,
        syncGenealogy: !isClanCloudBound,
      );
    }
    final clanPid = myClanPersonId;
    if (isClanCloudBound &&
        clanPid.isNotEmpty &&
        clanPid != pid &&
        clanPid != effectiveUpdated.linkedGenealogyMemberId) {
      syncPersonFields(personId: clanPid, fullName: effectiveUpdated.fullName);
    }
    if (effectiveUpdated.linkedGenealogyMemberId.isNotEmpty &&
        effectiveUpdated.linkedGenealogyMemberId != pid) {
      final linkedGm =
          genealogy.findMember(effectiveUpdated.linkedGenealogyMemberId);
      if (linkedGm != null) {
        final clearBday = effectiveUpdated.birthDate.isEmpty;
        int? parsedYear;
        if (!clearBday) {
          final lastPart =
              effectiveUpdated.birthDate.trim().split('/').last.trim();
          if (RegExp(r'^\d{4}$').hasMatch(lastPart)) {
            parsedYear = int.tryParse(lastPart);
          }
        }
        final nextGender = effectiveUpdated.gender == PersonGender.male
            ? 'male'
            : (effectiveUpdated.gender == PersonGender.female
                ? 'female'
                : linkedGm.gender);
        final allowLocalPortrait = avatarChanged &&
            !isClanCloudBound &&
            (nextAvatar == null || !_isFamilyStorageRef(nextAvatar));
        final keepExistingLinkedProvince = isClanCloudBound ||
            _shouldPreserveGenealogyProvince(
              gmProvince: linkedGm.province,
              prevProvince: prevProfileProvince,
              nextProvince: effectiveUpdated.province,
            );
        final nextLinkedProvince = keepExistingLinkedProvince
            ? linkedGm.province
            : effectiveUpdated.province;
        _suppressGenealogyListener = true;
        genealogy.updateMember(linkedGm.copyWith(
          name: effectiveUpdated.fullName,
          gender: nextGender,
          phone: effectiveUpdated.sharePhoneWithClan
              ? effectiveUpdated.phone
              : linkedGm.phone,
          province: nextLinkedProvince,
          birthDate: clearBday ? null : effectiveUpdated.birthDate,
          clearBirthDate: clearBday,
          birthYear: clearBday ? null : (parsedYear ?? linkedGm.birthYear),
          clearBirthYear: clearBday,
          portraitPath: allowLocalPortrait ? nextAvatar : null,
          clearPortrait: allowLocalPortrait && nextAvatar == null,
        ));
        _suppressGenealogyListener = false;
      }
    }
    // Lựa chọn A: Khi đổi ảnh đại diện lúc đang gắn Dòng họ, đồng bộ bản
    // riêng sang clans/{cid}/media/genealogy/{myClanPersonId}/... để người họ
    // khác nhà vẫn đọc được portraitPath.
    if (avatarChanged &&
        isClanCloudBound &&
        clanPid.isNotEmpty &&
        !clanRole.isViewer) {
      if (nextAvatar == null) {
        _setClanAvatarLocal(clanPid, null,
            updatePersonIfNoFamily: !isCloudBound);
      } else if (_isClanStorageRef(nextAvatar)) {
        _setClanAvatarLocal(
          clanPid,
          nextAvatar,
          updatePersonIfNoFamily: !isCloudBound,
        );
      } else {
        final cid = cloudClanId;
        final media = mediaService;
        if (cid != null && cid.isNotEmpty && media != null) {
          unawaited(_copyProfileAvatarToClan(
            sourceRef: nextAvatar,
            clanId: cid,
            clanPersonId: clanPid,
            media: media,
          ));
        }
      }
    }
    _commit();
  }

  Future<void> _copyProfileAvatarToClan({
    required String sourceRef,
    required String clanId,
    required String clanPersonId,
    required CloudMediaService media,
  }) async {
    try {
      final clanRef = await media.copyOrReuploadRef(
        sourceRef,
        targetSpaceScope: 'clan',
        targetSpaceId: clanId,
        targetCategory: 'genealogy',
        targetRecordId: clanPersonId,
        fieldName: 'portraitPath',
        isExploreMode: isExploreMode,
      );
      if (!isClanCloudBound ||
          cloudClanId != clanId ||
          myClanPersonId != clanPersonId ||
          _userProfile.avatarPath != sourceRef) {
        return;
      }
      if (_isFamilyStorageRef(clanRef)) return;
      if (_setClanAvatarLocal(
        clanPersonId,
        clanRef,
        updatePersonIfNoFamily: !isCloudBound,
      )) {
        _commit();
      }
    } catch (_) {}
  }

  Future<String?> updateMyAvatarFromBytes(
    List<int> rawBytes, {
    CloudMediaService? media,
    bool Function()? shouldCommit,
  }) async {
    if (!canEditMyAvatar) return null;
    final bytes =
        rawBytes is Uint8List ? rawBytes : Uint8List.fromList(rawBytes);
    if (bytes.isEmpty) return null;
    final resolved = media ?? ensureMediaService();
    mediaService ??= resolved;
    final String ref;
    if (isCloudBound && cloudFamilyId != null && cloudFamilyId!.isNotEmpty) {
      ref = await resolved.stageImage(
        rawBytes: bytes,
        spaceScope: 'family',
        spaceId: cloudFamilyId,
        category: 'avatars',
        recordId: myPersonId.isNotEmpty ? myPersonId : 'self',
        fieldName: 'avatarPath',
        maxLongEdge: MediaCompressService.avatarMaxLongEdge,
        isExploreMode: isExploreMode,
      );
    } else if (isClanCloudBound &&
        cloudClanId != null &&
        cloudClanId!.isNotEmpty &&
        myClanPersonId.isNotEmpty) {
      ref = await resolved.stageImage(
        rawBytes: bytes,
        spaceScope: 'clan',
        spaceId: cloudClanId,
        category: 'genealogy',
        recordId: myClanPersonId,
        fieldName: 'portraitPath',
        maxLongEdge: MediaCompressService.avatarMaxLongEdge,
        isExploreMode: isExploreMode,
      );
    } else {
      ref = await resolved.stageImage(
        rawBytes: bytes,
        spaceScope: 'family',
        spaceId: null,
        category: 'avatars',
        recordId: myPersonId.isNotEmpty ? myPersonId : 'self',
        fieldName: 'avatarPath',
        maxLongEdge: MediaCompressService.avatarMaxLongEdge,
        isExploreMode: isExploreMode,
      );
    }
    if (shouldCommit != null && !shouldCommit()) return null;
    updateUserProfile(_userProfile.copyWith(avatarPath: ref));
    return ref;
  }

  void clearMyAvatar() {
    if (!canEditMyAvatar) return;
    updateUserProfile(_userProfile.copyWith(clearAvatar: true));
  }

  /// Chỉ nối tài khoản với một thành viên trên cây gia phả (không chép tên,
  /// SĐT, ngày sinh hay tỉnh của hồ sơ sang người đó).
  void linkMyGenealogyMember(String targetMemberId) {
    if (targetMemberId.isEmpty ||
        genealogy.findMember(targetMemberId) == null) {
      return;
    }
    final oldIds = <String>{
      _userProfile.linkedGenealogyMemberId,
      if (!isAnyCloudBound && _authAccount.claimedPersonId != null)
        _authAccount.claimedPersonId!,
    };
    final primaryCloudId = myPersonId;
    for (final oldId in oldIds) {
      if (oldId.isEmpty || oldId == targetMemberId) continue;
      if (isAnyCloudBound && oldId == primaryCloudId) continue;
      final prev = _persons[oldId];
      if (prev != null &&
          prev.lifecycleStatus == PersonLifecycleStatus.claimed) {
        _persons[oldId] = prev.copyWith(
          lifecycleStatus: prev.isAlive
              ? PersonLifecycleStatus.managed
              : PersonLifecycleStatus.deceased,
          clearClaimedAccount: true,
        );
      }
    }
    _userProfile =
        _userProfile.copyWith(linkedGenealogyMemberId: targetMemberId);
    if (!isAnyCloudBound) {
      _authAccount = _authAccount.copyWith(claimedPersonId: targetMemberId);
    }
    _suppressGenealogyListener = true;
    genealogy.setEgoMember(targetMemberId);
    _suppressGenealogyListener = false;
    final target = _persons[targetMemberId];
    if (target != null) {
      _persons[targetMemberId] = target.copyWith(
        lifecycleStatus: PersonLifecycleStatus.claimed,
        claimedByAccountId: _authAccount.id,
      );
    }
    _commit();
  }

  void updateSpaceSettings(SpaceSettings updated) {
    _spaceSettings[updated.space] = updated;
    _syncActiveSpaceInstance();
    _commit();
  }

  void addSpaceMember(AppSpace space, SpaceMember member) {
    final pid = member.effectivePersonId;
    final linkedMember =
        member.personId == null ? member.copyWith(personId: pid) : member;
    final current = spaceSettings(space);
    final next = List<SpaceMember>.from(current.members)..add(linkedMember);
    _spaceSettings[space] = current.copyWith(members: next);
    _syncActiveSpaceInstance();
    if (!_persons.containsKey(pid)) {
      _persons[pid] = PersonRecord(
        id: pid,
        fullName: linkedMember.name,
        gender: _inferGender(linkedMember.name, linkedMember.relation),
        birthDate: linkedMember.birthDate,
        phone: linkedMember.phone,
        province: linkedMember.province,
        avatarPath: linkedMember.avatarPath,
        isAlive: true,
        lifecycleStatus: PersonLifecycleStatus.managed,
      );
    }
    _commit();
  }

  bool _hasAnotherAdmin(AppSpace space, String memberId) {
    final members = spaceSettings(space).members;
    final target = members.where((m) => m.id == memberId).toList();
    if (target.isEmpty) return true;
    if (target.first.accessLevel != SpaceAccessLevel.admin) return true;
    final adminCount =
        members.where((m) => m.accessLevel == SpaceAccessLevel.admin).length;
    return adminCount > 1;
  }

  /// Ensures at least 1 admin always remains in Family / Clan space, and
  /// hides manual deletion for cloud-synced members (`cm_*`).
  bool canRemoveSpaceMember(AppSpace space, String memberId) {
    if (memberId.startsWith('cm_')) return false;
    return _hasAnotherAdmin(space, memberId);
  }

  bool canChangeMemberAccessLevel(
    AppSpace space,
    String memberId,
    SpaceAccessLevel nextLevel,
  ) {
    if (nextLevel == SpaceAccessLevel.admin) return true;
    return _hasAnotherAdmin(space, memberId);
  }

  bool updateSpaceMember(AppSpace space, SpaceMember updated) {
    if (!canChangeMemberAccessLevel(space, updated.id, updated.accessLevel)) {
      return false;
    }
    final before = spaceSettings(space)
        .members
        .where((m) => m.id == updated.id)
        .firstOrNull;
    final rolesChanged = before != null &&
        (before.accessLevel != updated.accessLevel ||
            before.duties
                .toSet()
                .difference(updated.duties.toSet())
                .isNotEmpty ||
            updated.duties
                .toSet()
                .difference(before.duties.toSet())
                .isNotEmpty);
    if (rolesChanged && !canAssignRoles(space)) return false;
    if (space == AppSpace.clan &&
        isClanCloudBound &&
        updated.id.startsWith('cm_') &&
        (rolesChanged ||
            (before != null && before.personId != updated.personId))) {
      return false;
    }
    final avatarChanged =
        before != null && before.avatarPath != updated.avatarPath;
    if (avatarChanged &&
        isSeniorAccount &&
        updated.effectivePersonId == myPersonId) {
      return false;
    }
    final current = spaceSettings(space);
    final next =
        current.members.map((m) => m.id == updated.id ? updated : m).toList();
    _spaceSettings[space] = current.copyWith(members: next);
    if (space == AppSpace.clan) {
      syncPersonFields(
        personId: updated.effectivePersonId,
        fullName: updated.name,
        phone: updated.phone,
        province: updated.province,
        birthDate: updated.birthDate,
        clearBirthDate: updated.birthDate == null,
        allowEmptyProvince: true,
        syncGenealogy: false,
      );
      if (avatarChanged) {
        _setClanAvatarLocal(
          updated.effectivePersonId,
          updated.avatarPath,
          updatePersonIfNoFamily: !isCloudBound,
        );
      }
    } else {
      syncPersonFields(
        personId: updated.effectivePersonId,
        fullName: updated.name,
        phone: updated.phone,
        province: updated.province,
        birthDate: updated.birthDate,
        clearBirthDate: updated.birthDate == null,
        allowEmptyProvince: true,
        avatarPath: avatarChanged ? updated.avatarPath : null,
        clearAvatar: avatarChanged && updated.avatarPath == null,
        syncGenealogy: !isClanCloudBound,
      );
    }
    final targetPid = updated.effectivePersonId;
    if (targetPid == myPersonId ||
        (isClanCloudBound && targetPid == myClanPersonId)) {
      final updateProfileAvatar =
          avatarChanged && (space == AppSpace.family || !isCloudBound);
      _userProfile = _userProfile.copyWith(
        fullName: updated.name,
        phone: updated.phone,
        province: updated.province,
        birthDate: updated.birthDate ?? '',
        avatarPath: updateProfileAvatar ? updated.avatarPath : null,
        clearAvatar: updateProfileAvatar && updated.avatarPath == null,
      );
      _authAccount = _authAccount.copyWith(
        displayName: updated.name,
        phone: updated.phone,
      );
      if (targetPid == myClanPersonId &&
          myPersonId.isNotEmpty &&
          myPersonId != targetPid) {
        syncPersonFields(personId: myPersonId, fullName: updated.name);
      }
      if (updateProfileAvatar &&
          isClanCloudBound &&
          myClanPersonId.isNotEmpty &&
          !clanRole.isViewer) {
        if (updated.avatarPath == null) {
          _setClanAvatarLocal(
            myClanPersonId,
            null,
            updatePersonIfNoFamily: !isCloudBound,
          );
        } else if (!_isClanStorageRef(updated.avatarPath)) {
          final cid = cloudClanId;
          final media = mediaService;
          if (cid != null && cid.isNotEmpty && media != null) {
            unawaited(_copyProfileAvatarToClan(
              sourceRef: updated.avatarPath!,
              clanId: cid,
              clanPersonId: myClanPersonId,
              media: media,
            ));
          }
        }
      }
    }
    _commit();
    return true;
  }

  bool removeSpaceMember(AppSpace space, String memberId) {
    if (!canRemoveSpaceMember(space, memberId)) return false;
    final current = spaceSettings(space);
    final next = current.members.where((m) => m.id != memberId).toList();
    _spaceSettings[space] = current.copyWith(members: next);
    _syncActiveSpaceInstance();
    if (_actingMemberId == memberId) _actingMemberId = null;
    _commit();
    return true;
  }

  // ==================== GOVERNANCE, ROLES & MEMBER RESOLUTION ====================
  String? _actingMemberId; // null = chính chủ tài khoản (mặc định Quản trị)

  String? get actingMemberId => _actingMemberId;

  void setActingMember(String? memberId) {
    // Đã gắn tài khoản trên server: người dùng máy là chủ tài khoản.
    if (isAnyCloudBound) return;
    _actingMemberId = memberId;
    _commit();
  }

  SpaceMember? _findSpaceMemberById(String id) {
    for (final space in AppSpace.values) {
      for (final m in spaceSettings(space).members) {
        if (m.id == id) return m;
      }
    }
    return null;
  }

  SpaceMember? actingMemberForSpace([AppSpace? space]) {
    final target = space ?? _activeSpace;
    if (target == AppSpace.personal) return null;
    final members = spaceSettings(target).members;
    if (target == AppSpace.family && isCloudBound) {
      // Gắn tài khoản trên server: chính là người của tài khoản đó.
      final me = myPersonId;
      for (final m in members) {
        if (m.effectivePersonId == me) return m;
      }
      return null;
    }
    if (target == AppSpace.clan && isClanCloudBound) {
      final uid = _authAccount.cloudUid;
      final cmId = (uid != null && uid.isNotEmpty) ? 'cm_$uid' : null;
      final me = myClanPersonId;
      for (final m in members) {
        if (cmId != null && m.id == cmId) return m;
      }
      for (final m in members) {
        if (me.isNotEmpty && m.effectivePersonId == me) return m;
      }
      return null;
    }
    if (_actingMemberId != null) {
      for (final m in members) {
        if (m.id == _actingMemberId) return m;
      }
      final other = _findSpaceMemberById(_actingMemberId!);
      if (other != null) {
        for (final m in members) {
          if (m.name.toLowerCase() == other.name.toLowerCase()) return m;
        }
        return SpaceMember(
          id: other.id,
          name: other.name,
          relation: other.relation,
          role: other.role,
          accessLevel: other.accessLevel,
          phone: other.phone,
        );
      }
    }
    for (final m in members) {
      if (m.name.toLowerCase() == _userProfile.fullName.toLowerCase()) {
        return m;
      }
    }
    if (_actingMemberId == null) {
      for (final m in members) {
        if (m.accessLevel == SpaceAccessLevel.admin) return m;
      }
    }
    return null;
  }

  /// Name for the greeting: whoever is using the phone now ("Ai đang
  /// dùng máy"), as they are called at home ("Bà Hoa", "Hùng").
  String get greetingName {
    if (_actingMemberId == null) return _userProfile.nickname;
    final parts = actingDisplayName.trim().split(RegExp(r'\s+'));
    if (parts.length <= 1) return actingDisplayName;
    const titles = {
      'ông',
      'bà',
      'bố',
      'mẹ',
      'bé',
      'cô',
      'chú',
      'bác',
      'anh',
      'chị',
      'em',
      'cụ',
      'dì',
      'cậu',
      'thím',
      'mợ'
    };
    return titles.contains(parts.first.toLowerCase())
        ? '${parts.first} ${parts.last}'
        : parts.last;
  }

  String get actingDisplayName {
    if (_actingMemberId == null) return _userProfile.fullName;
    final found = _findSpaceMemberById(_actingMemberId!);
    return found?.name ?? _userProfile.fullName;
  }

  bool get isPreviewingOtherMember => _actingMemberId != null;

  SpaceAccessLevel currentAccessLevel([AppSpace? space]) {
    final target = space ?? _activeSpace;
    if (target == AppSpace.personal) return SpaceAccessLevel.admin;
    if (target == AppSpace.family && isCloudBound) return cloudAccessLevel;
    if (target == AppSpace.clan && isClanCloudBound) {
      return clanAccessLevelOfCloud(_authAccount.cloudClanLevel);
    }
    final member = actingMemberForSpace(target);
    if (member != null) return member.accessLevel;
    return _actingMemberId == null
        ? SpaceAccessLevel.admin
        : SpaceAccessLevel.viewer;
  }

  bool canManageSpace([AppSpace? space]) =>
      currentAccessLevel(space) == SpaceAccessLevel.admin;

  /// Only admins change access levels and hand out duties.
  bool canAssignRoles([AppSpace? space]) =>
      currentAccessLevel(space) == SpaceAccessLevel.admin;

  bool get _isClanAdmin =>
      currentAccessLevel(AppSpace.clan) == SpaceAccessLevel.admin;

  /// The clan duty is the acting person's (admins hold every duty).
  bool hasClanDuty(ClanDuty d) {
    if (_isClanAdmin) return true;
    if (isClanCloudBound) {
      if (currentAccessLevel(AppSpace.clan) == SpaceAccessLevel.viewer) {
        return false;
      }
      return _authAccount.cloudClanDuties.contains(d.name);
    }
    return actingMemberForSpace(AppSpace.clan)?.hasDuty(d) ?? false;
  }

  /// Clan members holding a duty (admins excluded: they hold all anyway).
  List<SpaceMember> clanDutyHolders(ClanDuty d) =>
      spaceSettings(AppSpace.clan).members.where((m) => m.hasDuty(d)).toList();

  /// Give or take a clan duty (admins only).
  bool setClanDuty(String memberId, ClanDuty d, bool on) {
    if (!canAssignRoles(AppSpace.clan)) return false;
    final m = spaceSettings(AppSpace.clan)
        .members
        .where((x) => x.id == memberId)
        .firstOrNull;
    if (m == null || m.hasDuty(d) == on) return false;
    final next = [...m.duties.where((x) => x != d.name), if (on) d.name];
    return updateSpaceMember(AppSpace.clan, m.copyWith(duties: next));
  }

  /// Branch of a person: from the family tree, else the member note
  /// ("Chi 2").
  String clanBranchOf(String personId) {
    final b = genealogy.findMember(personId)?.branch.trim() ?? '';
    if (b.isNotEmpty) return b;
    for (final m in spaceSettings(AppSpace.clan).members) {
      if (m.effectivePersonId == personId || m.id == personId) {
        final n = RegExp(r'Chi\s*\d+', caseSensitive: false).firstMatch(m.note);
        if (n != null) return n.group(0)!;
      }
    }
    return '';
  }

  /// Branch the acting person edits as a branch editor.
  String get myClanBranch {
    if (isClanCloudBound) return _authAccount.cloudClanBranchKey;
    final m = actingMemberForSpace(AppSpace.clan);
    if (m == null) return '';
    return clanBranchOf(m.effectivePersonId);
  }

  /// "Chi 2 (Thứ)" and "Chi 2" are the same branch.
  static String _normBranch(String b) => branchKeyOf(b);

  /// Admins and the genealogy secretary edit anyone; a branch editor only
  /// people of their own branch.
  bool canEditTreePerson(String personId) {
    if (hasClanDuty(ClanDuty.secretary)) return true;
    if (currentAccessLevel(AppSpace.clan) != SpaceAccessLevel.manager)
      return false;
    final mine = myClanBranch;
    final theirs = clanBranchOf(personId);
    return mine.isNotEmpty &&
        theirs.isNotEmpty &&
        _normBranch(mine) == _normBranch(theirs);
  }

  bool canReviewTreeChange(TreeChangeRequest r) =>
      canEditTreePerson(r.personId);

  /// Claims of a family profile go to the family admins; clan ones to
  /// whoever edits that person's branch.
  bool canReviewClaim(ProfileClaimRequest r) => r.spaceType == AppSpace.clan
      ? canEditTreePerson(r.targetPersonId)
      : canManageMembers(r.spaceType);

  bool canManageMembers([AppSpace? space]) {
    final lvl = currentAccessLevel(space);
    return lvl == SpaceAccessLevel.admin || lvl == SpaceAccessLevel.manager;
  }

  bool canEditFinance([AppSpace? space]) {
    if ((space ?? _activeSpace) == AppSpace.clan)
      return hasClanDuty(ClanDuty.treasurer);
    final lvl = currentAccessLevel(space);
    return lvl == SpaceAccessLevel.admin || lvl == SpaceAccessLevel.manager;
  }

  bool canManageVaultBreakGlass([AppSpace? space]) {
    final target = space ?? _activeSpace;
    if (target != AppSpace.family) return false;
    if (isPreviewingOtherMember) return false;
    final lvl = currentAccessLevel(AppSpace.family);
    return lvl == SpaceAccessLevel.admin || lvl == SpaceAccessLevel.manager;
  }

  static String _normalizeDelegateName(String raw) {
    final stripped = raw.replaceAll(RegExp(r'\s*\([^)]*\)'), '');
    return stripped.trim().toLowerCase();
  }

  bool _isValidEmergencyGrantForActor([DateTime? now]) {
    final at = now ?? hubNow();
    if (!_emergencyGrant.isValidAt(at)) return false;
    final granted = _normalizeDelegateName(_emergencyGrant.grantedToName);
    if (granted.isEmpty) return false;
    final actor = _normalizeDelegateName(actingDisplayName);
    return actor.isNotEmpty && actor == granted;
  }

  bool canAccessSharedVault([AppSpace? space]) {
    final target = space ?? _activeSpace;
    if (target == AppSpace.personal) return true;
    final lvl = currentAccessLevel(target);
    if (lvl == SpaceAccessLevel.admin || lvl == SpaceAccessLevel.manager) {
      return true;
    }
    return target == AppSpace.family && _isValidEmergencyGrantForActor();
  }

  /// Shows the tree editing tools at all: admins, the secretary and
  /// branch editors (who are then limited by [canEditTreePerson]).
  bool get canEditGenealogy {
    final lvl = currentAccessLevel(AppSpace.clan);
    return lvl == SpaceAccessLevel.admin ||
        lvl == SpaceAccessLevel.manager ||
        hasClanDuty(ClanDuty.secretary);
  }

  /// Whole-tree tools (merge, print book): admins and the secretary.
  bool get canEditWholeTree => hasClanDuty(ClanDuty.secretary);

  /// A claimed member edits their own photo, phone and story, and those of
  /// their young children, without an admin (DEC-006).
  bool canSelfEditTreePerson(String personId) {
    if (currentAccessLevel(AppSpace.clan) == SpaceAccessLevel.viewer) {
      return false;
    }
    final me = actorPersonIdFor(AppSpace.clan);
    if (me.isEmpty) return false;
    if (personId == me) return true;
    final m = genealogy.findMember(personId);
    if (m == null || m.parentId != me) return false;
    final year = m.birthYear;
    return year == null || hubNow().year - year < 16;
  }

  // ---- Branch merge (DEC-004) ----
  /// Tree snapshots taken before each merge, kept 30 days for "Hoàn tác".
  final List<Map<String, dynamic>> _mergeSnapshots = [];

  List<({String id, DateTime at, String summary})> get recentMerges {
    _pruneMergeSnapshots();
    return [
      for (final m in _mergeSnapshots)
        (
          id: m['id'] as String,
          at: DateTime.parse(m['atIso'] as String),
          summary: m['summary'] as String,
        ),
    ];
  }

  void _pruneMergeSnapshots([DateTime? now]) {
    final cutoff = (now ?? hubNow()).subtract(const Duration(days: 30));
    _mergeSnapshots.removeWhere(
        (m) => DateTime.parse(m['atIso'] as String).isBefore(cutoff));
  }

  /// Grafts the branch; null while a conflict is unanswered. The sender
  /// becomes a branch editor of the clan when they are in the branch.
  String? applyBranchMerge(MergePlan plan, Map<String, bool> sameAsMatch) {
    final before = genealogy.toJson();
    _suppressGenealogyListener = true;
    final mapped = applyMerge(plan, genealogy, sameAsMatch);
    _suppressGenealogyListener = false;
    if (mapped == null) return null;
    final added = mapped.values.where((v) => v.startsWith('mg_')).length;
    final merged = mapped.length - added;
    final summary = appL10n.branchMergeSummary(
        plan.package.clanName.isEmpty
            ? plan.package.senderName
            : plan.package.clanName,
        added,
        merged);
    final now = hubNow();
    _mergeSnapshots.insert(0, {
      'id': 'merge_${now.microsecondsSinceEpoch}',
      'atIso': now.toIso8601String(),
      'summary': summary,
      'tree': before,
    });
    _pruneMergeSnapshots(now);
    final senderMine = mapped[plan.package.senderId];
    if (senderMine != null) {
      final clan = spaceSettings(AppSpace.clan);
      final idx =
          clan.members.indexWhere((m) => m.effectivePersonId == senderMine);
      if (idx == -1) {
        addSpaceMember(
          AppSpace.clan,
          SpaceMember(
            id: _newUniqueId(
              'mem_merge',
              clan.members.map((m) => m.id),
            ),
            personId: senderMine,
            name: genealogy.findMember(senderMine)?.name ??
                plan.package.senderName,
            relation: 'Thành viên',
            role: 'Phụ trách chi',
            accessLevel: SpaceAccessLevel.manager,
          ),
        );
      } else if (clan.members[idx].accessLevel == SpaceAccessLevel.member ||
          clan.members[idx].accessLevel == SpaceAccessLevel.viewer) {
        updateSpaceMember(
          AppSpace.clan,
          clan.members[idx].copyWith(accessLevel: SpaceAccessLevel.manager),
        );
      }
    }
    logVaultAudit(summary);
    _commit();
    return summary;
  }

  /// Puts the tree back as it was before merge [id] (later edits are lost).
  bool undoBranchMerge(String id) {
    final idx = _mergeSnapshots.indexWhere((m) => m['id'] == id);
    if (idx == -1) return false;
    final tree = _mergeSnapshots[idx]['tree'] as Map<String, dynamic>;
    _suppressGenealogyListener = true;
    genealogy.loadFromJson(tree);
    _suppressGenealogyListener = false;
    _mergeSnapshots.removeRange(0, idx + 1);
    _commit();
    return true;
  }

  final List<TreeChangeRequest> _treeChanges = [];

  List<TreeChangeRequest> get pendingTreeChanges =>
      _treeChanges.where((r) => r.status == 'pending').toList();

  /// Pending tree changes the acting person may decide.
  List<TreeChangeRequest> get reviewableTreeChanges =>
      pendingTreeChanges.where(canReviewTreeChange).toList();

  /// Pending profile claims the acting person may decide.
  List<ProfileClaimRequest> get reviewableClaimRequests =>
      pendingClaimRequests.where(canReviewClaim).toList();

  /// Structure changes from non-admins wait for approval (DEC-006).
  TreeChangeRequest requestTreeChange({
    required String personId,
    required String kind,
    String note = '',
  }) {
    final now = hubNow();
    final req = TreeChangeRequest(
      id: _newUniqueId('tcr', _treeChanges.map((r) => r.id)),
      personId: personId,
      personName: genealogy.findMember(personId)?.name ?? '',
      requesterId: actorPersonIdFor(AppSpace.clan),
      requesterName: actingDisplayName,
      kind: kind,
      note: note.trim(),
      createdAtIso: now.toIso8601String(),
    );
    _treeChanges.insert(0, req);
    _commit();
    return req;
  }

  /// Approving a removal removes the person; other kinds are marked done
  /// after the admin has edited the tree.
  void resolveTreeChange(String id, {required bool approve}) {
    final idx = _treeChanges.indexWhere((r) => r.id == id);
    if (idx == -1) return;
    final req = _treeChanges[idx];
    if (!canReviewTreeChange(req)) return;
    if (approve && req.kind == 'remove') {
      genealogy.removeMember(req.personId);
    }
    _treeChanges[idx] = req.copyWith(status: approve ? 'approved' : 'rejected');
    _commit();
  }

  bool canEditHeritage([AppSpace? space]) {
    if ((space ?? _activeSpace) == AppSpace.clan)
      return hasClanDuty(ClanDuty.rites);
    final lvl = currentAccessLevel(space);
    return lvl == SpaceAccessLevel.admin || lvl == SpaceAccessLevel.manager;
  }

  bool canDeleteRecords([AppSpace? space]) {
    final lvl = currentAccessLevel(space);
    return lvl == SpaceAccessLevel.admin || lvl == SpaceAccessLevel.manager;
  }

  /// Returns structured list of selectable people for the given space (no freehand typing!).
  List<MemberCandidate> memberCandidatesForSpace(
    AppSpace space, {
    bool includeClanRelatives = true,
    bool includeDeceased = false,
  }) {
    final list = <MemberCandidate>[];
    final seenNames = <String>{};

    if (space == AppSpace.personal) {
      list.add(MemberCandidate(
        id: 'self',
        name: _userProfile.fullName,
        relation: 'Bản thân',
        phone: _userProfile.phone,
        groupLabel: appL10n.commonPersonal,
        accessLevel: SpaceAccessLevel.admin,
      ));
      seenNames.add(_userProfile.fullName.toLowerCase());
      if (includeClanRelatives) {
        for (final m in spaceSettings(AppSpace.family).members) {
          if (seenNames.add(m.name.toLowerCase())) {
            list.add(MemberCandidate(
              id: m.id,
              name: m.name,
              relation: m.relationSummary,
              phone: m.phone,
              groupLabel: appL10n.commonFamily,
              accessLevel: m.accessLevel,
            ));
          }
        }
      }
      return list;
    }

    // Group 1: Primary space members
    final group1Label = space == AppSpace.family
        ? appL10n.pickerGroupHousehold
        : appL10n.pickerGroupClanMembers;
    for (final m in spaceSettings(space).members) {
      if (seenNames.add(m.name.toLowerCase())) {
        list.add(MemberCandidate(
          id: m.id,
          name: m.name,
          relation: m.relationSummary,
          phone: m.phone,
          groupLabel: group1Label,
          accessLevel: m.accessLevel,
        ));
      }
    }

    // Group 2: Relatives from Genealogy (living, or including ancestors when writing Nếp Nhà)
    if (includeClanRelatives) {
      final group2Label = space == AppSpace.family
          ? appL10n.pickerGroupFamilyTree
          : appL10n.pickerGroupClanTree;
      for (final gm in genealogy.members) {
        if (!includeDeceased && !gm.isAlive) continue;
        if (seenNames.add(gm.name.toLowerCase())) {
          list.add(MemberCandidate(
            id: 'gen_${gm.id}',
            name: gm.name,
            relation: '${gm.relation} • ${gm.branch}',
            phone: gm.phone,
            groupLabel: gm.isAlive ? group2Label : appL10n.pickerGroupAncestors,
            isDeceased: !gm.isAlive,
          ));
        }
      }
    }

    return list;
  }

  /// Resolves the freshest member display name by ID, falling back to stored text.
  String resolveMemberName(String? id, String fallbackName) {
    if (id == null || id.isEmpty) return fallbackName;
    if (id == 'self') return _userProfile.fullName;
    final spaceMem = _findSpaceMemberById(id);
    if (spaceMem != null) return spaceMem.name;
    if (id.startsWith('gen_')) {
      final gm = genealogy.findMember(id.substring(4));
      if (gm != null) return gm.name;
    }
    return fallbackName;
  }

  String resolveMemberNames(List<String> ids, String fallbackText) {
    if (ids.isEmpty) return fallbackText;
    final resolved = <String>[];
    for (final id in ids) {
      final name = resolveMemberName(id, '');
      if (name.isNotEmpty) resolved.add(name);
    }
    return resolved.isEmpty ? fallbackText : resolved.join(', ');
  }

  bool isTaskAssignedToActingMember(HouseholdTask task) {
    final activeName = actingDisplayName.toLowerCase();
    final currentSpaceMember = actingMemberForSpace(task.spaceOwner);
    if (task.assigneeIds.isNotEmpty) {
      if (_actingMemberId == null && task.assigneeIds.contains('self')) {
        return true;
      }
      if (_actingMemberId != null &&
          task.assigneeIds.contains(_actingMemberId)) {
        return true;
      }
      if (currentSpaceMember != null &&
          task.assigneeIds.contains(currentSpaceMember.id)) {
        return true;
      }
      for (final id in task.assigneeIds) {
        if (resolveMemberName(id, '').toLowerCase() == activeName) return true;
      }
      return false;
    }
    return task.assignee.toLowerCase().contains(activeName);
  }

  // ==================== SPACE & NAVIGATION ====================
  AppSpace _activeSpace = AppSpace.family;
  bool _isSeniorMode = false;
  int _currentTabIndex = 0;
  String _backendUrl = 'http://10.0.2.2:3000';

  AppSpace get activeSpace => _activeSpace == AppSpace.clan && !_clanEnabled
      ? AppSpace.family
      : _activeSpace;
  bool get isSeniorMode => _isSeniorMode;
  int get currentTabIndex => _currentTabIndex;
  String get backendUrl => _backendUrl;

  String spaceTitleFor(AppSpace space) {
    final cfg = spaceSettings(space);
    if (space == AppSpace.personal && cfg.name == 'Sổ Cá Nhân') {
      return appL10n.spacePersonalTitleFor(_userProfile.fullName);
    }
    if (space == AppSpace.clan && cfg.clanBranch.isNotEmpty) {
      return '${cfg.name} (${cfg.clanBranch})';
    }
    return cfg.name;
  }

  String get spaceTitle => spaceTitleFor(_activeSpace);

  String get spaceHubNavLabel {
    switch (_activeSpace) {
      case AppSpace.personal:
        return appL10n.commonPersonal;
      case AppSpace.family:
        return appL10n.commonFamily;
      case AppSpace.clan:
        return appL10n.commonClan;
    }
  }

  void setSpace(AppSpace space) {
    _activeSpace = space;
    _commit();
  }

  void setTabIndex(int index) {
    _currentTabIndex = index;
    notifyListeners();
  }

  void toggleSeniorMode([bool? value]) {
    _isSeniorMode = value ?? !_isSeniorMode;
    _commit();
  }

  // ==================== PRIVACY MODE (HIDE MONEY & PHONE) ====================
  bool get isPrivacyMode => _appSettings.privacyModeEnabled;

  void togglePrivacyMode([bool? value]) {
    final next = value ?? !_appSettings.privacyModeEnabled;
    _appSettings = _appSettings.copyWith(privacyModeEnabled: next);
    _commit();
  }

  String maskMoney(String formatted) => maskMoneyText(formatted, isPrivacyMode);

  String maskPhone(String phone) => maskPhoneText(phone, isPrivacyMode);

  // ==================== METHOD A: APP PIN & AUTO-LOCK SESSION ====================
  DateTime? _securityUnlockedUntil;

  bool get isSecuritySessionUnlocked {
    if (_appSettings.autoLockMinutes <= 0) return false;
    final until = _securityUnlockedUntil;
    if (until == null) return false;
    return hubNow().isBefore(until);
  }

  void markSecurityUnlocked() {
    if (_appSettings.autoLockMinutes > 0) {
      _securityUnlockedUntil =
          hubNow().add(Duration(minutes: _appSettings.autoLockMinutes));
    } else {
      _securityUnlockedUntil = null;
    }
    notifyListeners();
  }

  void lockSecurityNow() {
    _securityUnlockedUntil = null;
    notifyListeners();
  }

  bool get needsInitialPinSetup => !_appSettings.vaultPinInitialized;

  /// Thời gian còn phải chờ trước khi được nhập PIN ứng dụng lại.
  Duration get appPinLockRemaining =>
      PinGuard.remaining(_appSettings.pinLockedUntil, hubNow());

  /// Kiểm tra PIN ứng dụng. Khi đang khoá do nhập sai nhiều lần thì luôn trả
  /// `false` và không tính thêm lần sai. Sai thì tăng bộ đếm (lưu trên máy
  /// này, giữ qua lần mở lại app); đúng thì xoá bộ đếm và băm lại PIN kiểu cũ.
  bool verifyAppPin(String input) {
    if (appPinLockRemaining > Duration.zero) return false;
    final stored = _appSettings.vaultPin;
    if (cryptoService.verifyPin(input, stored)) {
      final rehash = cryptoService.pinNeedsRehash(stored);
      if (rehash ||
          _appSettings.pinFailedCount != 0 ||
          _appSettings.pinLockedUntil.isNotEmpty) {
        _appSettings = _appSettings.copyWith(
          vaultPin: rehash ? cryptoService.hashPin(input) : stored,
          pinFailedCount: 0,
          pinLockedUntil: '',
        );
        _commit();
      }
      return true;
    }
    if (input.trim().isEmpty || stored.isEmpty) return false;
    final failed = _appSettings.pinFailedCount + 1;
    _appSettings = _appSettings.copyWith(
      pinFailedCount: failed,
      pinLockedUntil: PinGuard.lockedUntilAfterFailure(failed, hubNow()),
    );
    _commit();
    return false;
  }

  void updateAppPin(String newRawPin) {
    final hashed = cryptoService.hashPin(newRawPin);
    _appSettings = _appSettings.copyWith(
      vaultPin: hashed,
      vaultPinInitialized: true,
      pinFailedCount: 0,
      pinLockedUntil: '',
    );
    _commit();
  }

  void setBackendUrl(String url) {
    _backendUrl = url.trim();
    _commit();
  }

  // ==================== PER-SPACE MODULES (2-TIER GROUPED) ====================
  static List<ModuleMeta> get optionalModulesMeta => [
    ModuleMeta(
      id: OptionalModule.loans,
      title: appL10n.notebookModuleLoans,
      subtitle: appL10n.moduleSubLoans,
      icon: Icons.credit_card_rounded,
      groupTitle: appL10n.notebookGroupFinance,
    ),
    ModuleMeta(
      id: OptionalModule.tasks,
      title: appL10n.moduleTitleTasks,
      subtitle: appL10n.moduleSubTasks,
      icon: Icons.task_alt_rounded,
      groupTitle: appL10n.notebookGroupWork,
    ),
    ModuleMeta(
      id: OptionalModule.plans,
      title: appL10n.moduleTitlePlans,
      subtitle: appL10n.moduleSubPlans,
      icon: Icons.flag_rounded,
      groupTitle: appL10n.notebookGroupWork,
    ),
    ModuleMeta(
      id: OptionalModule.health,
      title: appL10n.moduleTitleHealth,
      subtitle: appL10n.moduleSubHealth,
      icon: Icons.medical_services_rounded,
      groupTitle: appL10n.notebookGroupLife,
    ),
    ModuleMeta(
      id: OptionalModule.mealPlan,
      title: appL10n.kitchenMenu,
      subtitle: appL10n.moduleSubMenu,
      icon: Icons.restaurant_menu_rounded,
      groupTitle: appL10n.notebookGroupLife,
    ),
    ModuleMeta(
      id: OptionalModule.education,
      title: appL10n.moduleTitleStudy,
      subtitle: appL10n.moduleSubStudy,
      icon: Icons.school_rounded,
      groupTitle: appL10n.notebookGroupLife,
    ),
    ModuleMeta(
      id: OptionalModule.shopping,
      title: appL10n.kitchenShopping,
      subtitle: appL10n.moduleSubShopping,
      icon: Icons.shopping_cart_rounded,
      groupTitle: appL10n.notebookGroupLife,
    ),
    ModuleMeta(
      id: OptionalModule.vehicles,
      title: appL10n.moduleTitleVehicles,
      subtitle: appL10n.moduleSubVehicles,
      icon: Icons.directions_car_rounded,
      groupTitle: appL10n.notebookGroupAssetsDocs,
    ),
    ModuleMeta(
      id: OptionalModule.appliances,
      title: appL10n.moduleTitleAppliances,
      subtitle: appL10n.moduleSubAppliances,
      icon: Icons.kitchen_rounded,
      groupTitle: appL10n.notebookGroupAssetsDocs,
    ),
    ModuleMeta(
      id: OptionalModule.heritage,
      title: appL10n.notebookModuleHeritage,
      subtitle: appL10n.moduleSubHeritage,
      icon: Icons.auto_stories_rounded,
      groupTitle: appL10n.notebookGroupKnowledge,
    ),
    ModuleMeta(
      id: OptionalModule.notes,
      title: appL10n.notebookModuleQuickNotes,
      subtitle: appL10n.moduleSubQuickNotes,
      icon: Icons.sticky_note_2_rounded,
      groupTitle: appL10n.notebookGroupKnowledge,
    ),
    ModuleMeta(
      id: OptionalModule.scholarship,
      title: appL10n.moduleTitleScholarship,
      subtitle: appL10n.moduleSubScholarship,
      icon: Icons.emoji_events_rounded,
      groupTitle: appL10n.notebookGroupRoots,
    ),
    ModuleMeta(
      id: OptionalModule.genealogyBook,
      title: appL10n.hubExportPdf,
      subtitle: appL10n.moduleSubPdf,
      icon: Icons.menu_book_rounded,
      groupTitle: appL10n.notebookGroupRoots,
    ),
  ];

  bool isModuleEnabled(OptionalModule module, [AppSpace? space]) {
    final target = space ?? _activeSpace;
    return moduleAvailableIn(module, target) &&
        spaceSettings(target).isModuleEnabled(module);
  }

  /// Title and subtitle of a module as worded for [space].
  static ({String title, String subtitle}) moduleWording(
      ModuleMeta m, AppSpace space) {
    if (m.id == OptionalModule.tasks) {
      return switch (space) {
        AppSpace.personal => (
            title: appL10n.notebookModuleTodo,
            subtitle: appL10n.moduleSubTodoPersonal
          ),
        AppSpace.family => (
            title: appL10n.notebookModuleChores,
            subtitle: appL10n.moduleSubChoresFamily
          ),
        AppSpace.clan => (
            title: appL10n.notebookModuleClanTasks,
            subtitle: appL10n.moduleSubClanTasks
          ),
      };
    }
    return (title: m.title, subtitle: m.subtitle);
  }

  /// Modules that can be switched in [space], in settings order.
  static List<ModuleMeta> modulesFor(AppSpace space) => [
        for (final m in optionalModulesMeta)
          if (moduleAvailableIn(m.id, space)) m,
      ];

  void toggleModule(OptionalModule module, bool enabled, [AppSpace? space]) {
    final target = space ?? _activeSpace;
    final current = spaceSettings(target);
    final nextMap = Map<OptionalModule, bool>.from(current.enabledModules)
      ..[module] = enabled;
    _spaceSettings[target] = current.copyWith(enabledModules: nextMap);
    _commit();
  }

  // ==================== VIỆC NHÀ & VIỆC CẦN LÀM ====================
  static String _todayDdMmYyyy() {
    final n = hubNow();
    return '${n.day.toString().padLeft(2, '0')}/${n.month.toString().padLeft(2, '0')}/${n.year}';
  }

  final List<HouseholdTask> _tasks = [];

  List<HouseholdTask> get tasks => List.unmodifiable(_tasks);

  List<HouseholdTask> tasksForSpace([AppSpace? space]) {
    final target = space ?? _activeSpace;
    return _tasks.where((t) => t.spaceOwner == target).toList();
  }

  /// Today's tasks plus one-time tasks that slipped past their day.
  List<HouseholdTask> todayTasks({AppSpace? spaceFilter, DateTime? now}) {
    final today = now ?? hubNow();
    return _tasks.where((t) {
      if (spaceFilter != null && t.spaceOwner != spaceFilter) return false;
      final due = parseDdMmYyyy(t.dueDate);
      return t.occursOnDate(today, due) || t.isOverdueAt(today, due);
    }).toList();
  }

  /// One-time tasks past their day and not done, oldest first.
  List<HouseholdTask> overdueTasks({AppSpace? spaceFilter, DateTime? now}) {
    final t0 = now ?? hubNow();
    final out = _tasks.where((t) {
      if (spaceFilter != null && t.spaceOwner != spaceFilter) return false;
      return t.isOverdueAt(t0, parseDdMmYyyy(t.dueDate));
    }).toList()
      ..sort((a, b) =>
          parseDdMmYyyy(a.dueDate)!.compareTo(parseDdMmYyyy(b.dueDate)!));
    return out;
  }

  TaskGroup taskGroup(HouseholdTask t, [DateTime? now]) =>
      t.groupAt(now ?? hubNow(), parseDdMmYyyy(t.dueDate));

  /// Tasks split into Quá hạn / Hôm nay / Sắp tới / Không có hạn / Đã xong,
  /// each sorted by its next day and time.
  Map<TaskGroup, List<HouseholdTask>> groupTasks(Iterable<HouseholdTask> list,
      [DateTime? now]) {
    final t0 = now ?? hubNow();
    final out = {for (final g in TaskGroup.values) g: <HouseholdTask>[]};
    for (final t in list) {
      out[taskGroup(t, t0)]!.add(t);
    }
    DateTime key(HouseholdTask t) =>
        t.nextOccurrence(t0, parseDdMmYyyy(t.dueDate)) ?? DateTime(9999);
    int cmp(HouseholdTask a, HouseholdTask b) {
      final c = key(a).compareTo(key(b));
      return c != 0 ? c : (a.dueTime ?? '99').compareTo(b.dueTime ?? '99');
    }

    for (final g in out.values) {
      g.sort(cmp);
    }
    return out;
  }

  /// Family and personal tasks: anyone but a viewer. Clan tasks: admins
  /// and branch editors (DEC-002).
  bool canEditTask(HouseholdTask t) {
    final lvl = currentAccessLevel(t.spaceOwner);
    if (t.spaceOwner == AppSpace.clan) {
      return lvl == SpaceAccessLevel.admin || lvl == SpaceAccessLevel.manager;
    }
    return lvl != SpaceAccessLevel.viewer;
  }

  /// Clan members may tick off tasks given to them.
  bool canCompleteTask(HouseholdTask t) =>
      canEditTask(t) ||
      (currentAccessLevel(t.spaceOwner) != SpaceAccessLevel.viewer &&
          isTaskAssignedToActingMember(t));

  bool canAddTaskIn(AppSpace space) {
    final lvl = currentAccessLevel(space);
    if (space == AppSpace.clan)
      return lvl == SpaceAccessLevel.admin || lvl == SpaceAccessLevel.manager;
    return lvl != SpaceAccessLevel.viewer;
  }

  void addTask(HouseholdTask task) {
    final nextId = task.id.isEmpty
        ? _newUniqueId('task', _tasks.map((x) => x.id))
        : task.id;
    final t = (task.createdById.isNotEmpty && task.id.isNotEmpty)
        ? task
        : HouseholdTask.fromJson({
            ...task.toJson(),
            'id': nextId,
            if (task.createdById.isEmpty) ...{
              'createdById': actorPersonIdFor(task.spaceOwner),
              'createdByName': actingDisplayName,
            },
          });
    _tasks.insert(0, t);
    _notifyAssigned(t, t.assigneeIds);
    if (!isExploreMode && taskReminderTime(t) != null) {
      unawaited(requestNotificationPermissionIfNeeded());
    }
    unawaited(_scheduleTaskReminder(t));
    _commit();
  }

  void updateTask(HouseholdTask updated) {
    final idx = _tasks.indexWhere((t) => t.id == updated.id);
    if (idx != -1) {
      final before = _tasks[idx];
      _tasks[idx] = updated;
      _notifyAssigned(
          updated,
          updated.assigneeIds
              .where((id) => !before.assigneeIds.contains(id))
              .toList());
      if (!isExploreMode && taskReminderTime(updated) != null) {
        unawaited(requestNotificationPermissionIfNeeded());
      }
      unawaited(_scheduleTaskReminder(updated));
      _commit();
    }
  }

  /// "Việc mới giao cho bạn" in Hộp thư for the people given a task
  /// (not for giving it to yourself).
  void _notifyAssigned(HouseholdTask t, List<String> newIds) {
    final me = actorPersonIdFor(t.spaceOwner);
    final ids = newIds
        .where((id) =>
            id != me && id != (actingMemberForSpace(t.spaceOwner)?.id ?? ''))
        .toList();
    if (ids.isEmpty) return;
    final names = resolveMemberNames(ids, '');
    final now = hubNow();
    final due = t.hasDue ? appL10n.notifTaskDue(t.dueDate) : '';
    _savedNotifications.insert(
      0,
      HubNotification(
        id: 'notif_assign_${t.id}_${now.microsecondsSinceEpoch}',
        space: t.spaceOwner,
        priority: NotificationPriority.p2Reminder,
        category: NotificationCategory.task,
        title: appL10n.notifTaskAssigned(actingDisplayName, names),
        body: '${t.title}$due',
        createdAtIso: now.toIso8601String(),
        timeLabel: appL10n.notifTimeToday(
            '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}'),
        actionType: NotificationActionType.completeTask,
        actionTargetId: t.id,
        actionLabel: appL10n.commonCompleted,
      ),
    );
  }

  static int _taskAlarmId(String taskId) =>
      700000000 + (taskId.hashCode & 0x0FFFFFFF);

  /// When the next reminder of [t] fires, or null (no time, no reminder,
  /// done for this round).
  DateTime? taskReminderTime(HouseholdTask t, [DateTime? now]) {
    final t0 = now ?? hubNow();
    if (t.remindBefore == null ||
        t.dueTime == null ||
        t.recurrence == 'Theo giờ') return null;
    final parts = t.dueTime!.split(':');
    final h = int.tryParse(parts.first);
    final m = parts.length > 1 ? int.tryParse(parts[1]) : 0;
    if (h == null || m == null) return null;
    final due = parseDdMmYyyy(t.dueDate);
    var from = t0;
    for (var i = 0; i < 3; i++) {
      final day = t.nextOccurrence(from, due);
      if (day == null) return null;
      final at = DateTime(day.year, day.month, day.day, h, m)
          .subtract(Duration(minutes: t.remindBefore!));
      final doneThisRound = _isSameDay(day, t0) && t.isCompletedAt(t0);
      if (at.isAfter(t0) && !doneThisRound) return at;
      if (t.recurrence == 'Một lần') return null;
      from = DateTime(day.year, day.month, day.day + 1);
    }
    return null;
  }

  Future<void> _scheduleTaskReminder(HouseholdTask t) async {
    if (isExploreMode) return;
    final id = _taskAlarmId(t.id);
    try {
      await alarmService.cancelReminder(id);
    } catch (_) {}
    final at = taskReminderTime(t);
    if (at == null) return;
    try {
      await alarmService.scheduleOneShotReminder(
        id: id,
        title: t.remindBefore == 0
            ? appL10n.taskReminderNow(t.title)
            : appL10n.taskReminderSoon(t.title),
        body: '${t.dueTime} · ${resolveMemberNames(t.assigneeIds, t.assignee)}',
        time: at,
      );
    } catch (_) {}
  }

  void toggleTaskCompleted(String id) {
    final idx = _tasks.indexWhere((t) => t.id == id);
    if (idx != -1) {
      final t = _tasks[idx];
      if (!canCompleteTask(t)) return;
      final nowDone = !t.isCompletedAt();
      final now = hubNow();
      final history = nowDone
          ? [
              TaskDone(
                  byId: actorPersonIdFor(t.spaceOwner),
                  byName: actingDisplayName,
                  atIso: now.toIso8601String()),
              ...t.history,
            ].take(20).toList()
          : (t.history.isNotEmpty ? t.history.sublist(1) : t.history);
      _tasks[idx] = t.copyWith(
        completed: nowDone,
        lastCompletedAt: nowDone ? now.toIso8601String() : null,
        clearLastCompletedAt: !nowDone,
        history: history,
      );
      unawaited(_scheduleTaskReminder(_tasks[idx]));
      _commit();
    }
  }

  void removeTask(String id) {
    _tasks.removeWhere((t) => t.id == id);
    alarmService.cancelReminder(_taskAlarmId(id));
    _commit();
  }

  // ==================== KẾ HOẠCH & DỰ ÁN ====================
  final List<FamilyPlan> _plans = [];

  List<FamilyPlan> get plans => List.unmodifiable(_plans);

  List<FamilyPlan> plansForSpace([AppSpace? space]) {
    final target = space ?? _activeSpace;
    return _plans.where((p) => p.spaceOwner == target).toList();
  }

  void addPlan(FamilyPlan plan) {
    final p = plan.id.isEmpty
        ? FamilyPlan.fromJson({
            ...plan.toJson(),
            'id': _newUniqueId('plan', _plans.map((x) => x.id)),
          })
        : plan;
    _plans.insert(0, p);
    _commit();
  }

  /// Plan from a ready-made checklist (DEC-012). The giỗ checklist ends on
  /// the next giỗ in my scope when there is one.
  /// Due day of step [i]: from the template's "days before" when given,
  /// else spread evenly from start to the day of the event.
  static DateTime _templateStepDue(
      PlanTemplate t, int i, DateTime start, DateTime end) {
    if (t.daysBefore.length == t.steps.length) {
      final d = end.subtract(Duration(days: t.daysBefore[i]));
      return d.isBefore(start) ? start : d;
    }
    final n = t.steps.length;
    if (n <= 1) return end;
    final span = end.difference(start).inDays;
    return start.add(Duration(days: (span * i / (n - 1)).round()));
  }

  FamilyPlan createPlanFromTemplate(PlanTemplate t, {DateTime? from}) {
    final now = from ?? hubNow();
    var start = DateTime(now.year, now.month, now.day);
    var end = start.add(Duration(days: t.days));
    var title = t.title;
    if (t.id == 'gio') {
      final next = getNextAnniversary(now);
      if (next != null) {
        end = next.solarDate.toDateTime();
        final s0 = end.subtract(Duration(days: t.days));
        start = s0.isBefore(start) ? start : s0;
        title = appL10n.planTplGioTitleFor(
            next.member.relation, next.member.name);
      }
    }
    String fmt(DateTime d) =>
        '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    final planId = _newUniqueId('plan_${t.id}', _plans.map((p) => p.id));
    final stepSuffix = planId.substring('plan_${t.id}_'.length);
    final plan = FamilyPlan(
      id: planId,
      title: title,
      startDate: fmt(start),
      endDate: fmt(end),
      leader: '',
      steps: [
        for (var i = 0; i < t.steps.length; i++)
          PlanStep(
            id: 'st_${stepSuffix}_$i',
            title: t.steps[i],
            dueDate: fmt(_templateStepDue(t, i, start, end)),
          ),
      ],
      spaceOwner:
          _activeSpace == AppSpace.personal ? AppSpace.family : _activeSpace,
    );
    addPlan(plan);
    return plan;
  }

  void updatePlan(FamilyPlan updated) {
    final idx = _plans.indexWhere((p) => p.id == updated.id);
    if (idx != -1) {
      _plans[idx] = updated;
      _commit();
    }
  }

  void removePlan(String id) {
    _plans.removeWhere((p) => p.id == id);
    _commit();
  }

  /// Plan steps due today or overdue, not done, of plans still running.
  List<(FamilyPlan, PlanStep)> planStepsDue(
      {AppSpace? spaceFilter, DateTime? now}) {
    final t0 = now ?? hubNow();
    final today = DateTime(t0.year, t0.month, t0.day);
    final out = <(FamilyPlan, PlanStep)>[];
    for (final p in _plans) {
      if (p.closed || (spaceFilter != null && p.spaceOwner != spaceFilter))
        continue;
      for (final st in p.steps) {
        final d = parseDdMmYyyy(st.dueDate);
        if (!st.done && d != null && !d.isAfter(today)) out.add((p, st));
      }
    }
    out.sort((a, b) =>
        parseDdMmYyyy(a.$2.dueDate)!.compareTo(parseDdMmYyyy(b.$2.dueDate)!));
    return out;
  }

  /// Plans still running vs finished (closed by hand, or past their end
  /// with every step done).
  bool isPlanFinished(FamilyPlan p, [DateTime? now]) {
    if (p.closed) return true;
    final t0 = now ?? hubNow();
    final end = parseDdMmYyyy(p.endDate);
    return end != null &&
        end.isBefore(DateTime(t0.year, t0.month, t0.day)) &&
        p.steps.isNotEmpty &&
        p.completedSteps == p.steps.length;
  }

  bool canEditPlan(FamilyPlan p) => canAddTaskIn(p.spaceOwner);

  void setPlanClosed(String planId, bool closed) {
    final idx = _plans.indexWhere((p) => p.id == planId);
    if (idx == -1 || !canEditPlan(_plans[idx])) return;
    _plans[idx] = _plans[idx].copyWith(closed: closed);
    _commit();
  }

  void updatePlanStep(String planId, PlanStep step) {
    final idx = _plans.indexWhere((p) => p.id == planId);
    if (idx == -1) return;
    final plan = _plans[idx];
    _plans[idx] = plan.copyWith(
        steps: [for (final s in plan.steps) s.id == step.id ? step : s]);
    _commit();
  }

  /// Moves a step up (-1) or down (+1).
  void movePlanStep(String planId, String stepId, int delta) {
    final idx = _plans.indexWhere((p) => p.id == planId);
    if (idx == -1) return;
    final steps = [..._plans[idx].steps];
    final i = steps.indexWhere((s) => s.id == stepId);
    final j = i + delta;
    if (i == -1 || j < 0 || j >= steps.length) return;
    final tmp = steps[i];
    steps[i] = steps[j];
    steps[j] = tmp;
    _plans[idx] = _plans[idx].copyWith(steps: steps);
    _commit();
  }

  /// Spends money for a plan: written to Thu chi (family/personal) or to
  /// a Quỹ họ round (clan, treasurer only), and added to "Đã chi".
  bool recordPlanExpense(String planId,
      {required int amount, required String title, String? campaignId}) {
    final idx = _plans.indexWhere((p) => p.id == planId);
    if (idx == -1 || amount <= 0) return false;
    final plan = _plans[idx];
    final label =
        title.trim().isEmpty ? plan.title : '${title.trim()} (${plan.title})';
    if (plan.spaceOwner == AppSpace.clan) {
      if (campaignId == null) return false;
      final e = recordFundExpense(
          campaignId: campaignId, title: label, amount: amount);
      if (e == null) return false;
    } else {
      final now = hubNow();
      addExpense(ExpenseRecord(
        id: _newUniqueId('exp_plan', _expenses.map((e) => e.id)),
        title: label,
        amount: amount,
        category: 'Kế hoạch',
        isShared: plan.spaceOwner == AppSpace.family,
        date:
            '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}',
        spaceOwner: plan.spaceOwner,
      ));
    }
    final i2 = _plans.indexWhere((p) => p.id == planId);
    _plans[i2] = _plans[i2].copyWith(spentVnd: _plans[i2].spentVnd + amount);
    _commit();
    return true;
  }

  void togglePlanStep(String planId, String stepId) {
    final idx = _plans.indexWhere((p) => p.id == planId);
    if (idx == -1) return;
    final plan = _plans[idx];
    final nextSteps = plan.steps
        .map((s) => s.id == stepId ? s.copyWith(done: !s.done) : s)
        .toList();
    _plans[idx] = plan.copyWith(steps: nextSteps);
    _commit();
  }

  void addPlanStep(String planId, PlanStep step) {
    final idx = _plans.indexWhere((p) => p.id == planId);
    if (idx == -1) return;
    final plan = _plans[idx];
    _plans[idx] = plan.copyWith(steps: [...plan.steps, step]);
    _commit();
  }

  void removePlanStep(String planId, String stepId) {
    final idx = _plans.indexWhere((p) => p.id == planId);
    if (idx == -1) return;
    final plan = _plans[idx];
    _plans[idx] = plan.copyWith(
      steps: plan.steps.where((s) => s.id != stepId).toList(),
    );
    _commit();
  }

  // ==================== NẾP NHÀ (BÀI VIẾT VĂN CÚNG, GIA PHONG, KINH NGHIỆM) ====================
  final List<HeritageArticle> _heritageArticles = [];

  List<HeritageArticle> get heritageArticles =>
      List.unmodifiable(_heritageArticles);

  List<HeritageArticle> heritageArticlesForSpace([AppSpace? space]) {
    final target = space ?? _activeSpace;
    final list =
        _heritageArticles.where((a) => a.spaceOwner == target).toList();
    list.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      return b.id.compareTo(a.id);
    });
    return list;
  }

  List<HeritageArticle> allPrayerArticles() {
    final list =
        _heritageArticles.where((a) => a.category == 'Văn cúng').toList();
    list.sort((a, b) => a.pinned == b.pinned ? 0 : (a.pinned ? -1 : 1));
    return list;
  }

  /// The văn khấn assigned to [occasionKey] (a kind like 'Giỗ' or one
  /// event like 'anniv:m2'). Nothing is guessed: unassigned means none.
  HeritageArticle? prayerForOccasion(String occasionKey) {
    for (final a in allPrayerArticles()) {
      if (a.occasions.contains(occasionKey)) return a;
    }
    return null;
  }

  /// The specific occasion key of a calendar item, if it is one event.
  static String? specificOccasionKey(UnifiedCalendarItem item) {
    if (item.id.startsWith('u_anniv_')) return 'anniv:${item.sourceId}';
    if (item.id.startsWith('u_ev_')) return 'event:${item.sourceId}';
    return null;
  }

  /// Whether a văn khấn fits the item: giỗ, the lunar/holiday markers
  /// that carry one, and own events with a rite in their name. A meal or a
  /// trip is not one.
  static bool isRitualCalendarItem(UnifiedCalendarItem item) {
    if (item.sourceType == CalendarSourceType.anniversary) return true;
    if (item.heritageKeyword != null) return true;
    if (item.id.startsWith('u_ev_')) return isRitualTitle(item.title);
    return false;
  }

  /// Prayer for a calendar item: one assigned to this exact event first,
  /// then one assigned to its kind of occasion.
  /// Clan giỗ and rites in the next [days] days, with who looks after
  /// them (Ban lễ nghi) and the văn khấn assigned.
  List<({UnifiedCalendarItem item, String keepers, HeritageArticle? prayer})>
      clanOccasions({int days = 120}) {
    final keepers =
        clanDutyHolders(ClanDuty.rites).map((m) => m.name).join(', ');
    return [
      for (final it
          in upcomingUnifiedItems(days: days, spaceFilter: AppSpace.clan))
        if (it.sourceType == CalendarSourceType.anniversary &&
            it.space == AppSpace.clan)
          (item: it, keepers: keepers, prayer: prayerForCalendarItem(it)),
    ];
  }

  HeritageArticle? prayerForCalendarItem(UnifiedCalendarItem item) {
    final specific = specificOccasionKey(item);
    if (specific != null) {
      final p = prayerForOccasion(specific);
      if (p != null) return p;
    }
    final kind = item.heritageKeyword ??
        (item.sourceType == CalendarSourceType.anniversary ? 'Giỗ' : null);
    return kind == null ? null : prayerForOccasion(kind);
  }

  /// Assigns a prayer to an occasion; one prayer per occasion, so it is
  /// taken off any other prayer first.
  void assignPrayer(String articleId, String occasionKey) {
    for (var i = 0; i < _heritageArticles.length; i++) {
      final a = _heritageArticles[i];
      final has = a.occasions.contains(occasionKey);
      if (a.id == articleId && !has) {
        _heritageArticles[i] =
            a.copyWith(occasions: [...a.occasions, occasionKey]);
      } else if (a.id != articleId && has) {
        _heritageArticles[i] = a.copyWith(
            occasions: a.occasions.where((o) => o != occasionKey).toList());
      }
    }
    _commit();
  }

  void unassignPrayer(String articleId, String occasionKey) {
    final i = _heritageArticles.indexWhere((a) => a.id == articleId);
    if (i == -1) return;
    final a = _heritageArticles[i];
    _heritageArticles[i] = a.copyWith(
        occasions: a.occasions.where((o) => o != occasionKey).toList());
    _commit();
  }

  /// Readable name of an occasion key.
  String occasionLabel(String key) {
    if (key.startsWith('anniv:')) {
      final m = genealogy.findMember(key.substring(6));
      return appL10n.commonAnniversaryShort(
          m == null ? '(${appL10n.occasionDeletedPerson})' : m.name);
    }
    if (key.startsWith('event:')) {
      final id = key.substring(6);
      for (final e in _customEvents) {
        if (e.id == id) return e.title;
      }
      return appL10n.occasionDeletedEvent;
    }
    return prayerOccasionLabels[key] ?? key;
  }

  void addHeritageArticle(HeritageArticle article) {
    final a = article.id.isEmpty
        ? HeritageArticle.fromJson({
            ...article.toJson(),
            'id': _newUniqueId('her', _heritageArticles.map((x) => x.id)),
          })
        : article;
    _heritageArticles.insert(0, a);
    _commit();
  }

  void updateHeritageArticle(HeritageArticle updated) {
    final idx = _heritageArticles.indexWhere((a) => a.id == updated.id);
    if (idx != -1) {
      if (!canEditHeritage(_heritageArticles[idx].spaceOwner)) return;
      _heritageArticles[idx] = updated.copyWith(editedBy: actingDisplayName);
      _commit();
    }
  }

  void togglePinHeritageArticle(String id) {
    final idx = _heritageArticles.indexWhere((a) => a.id == id);
    if (idx != -1) {
      _heritageArticles[idx] = _heritageArticles[idx]
          .copyWith(pinned: !_heritageArticles[idx].pinned);
      _commit();
    }
  }

  void removeHeritageArticle(String id) {
    _heritageArticles.removeWhere((a) => a.id == id);
    _commit();
  }

  // ==================== NHỊP CẦU YÊU THƯƠNG (TỰ ĐỘNG TÍNH TOÁN - CARE ENGINE) ====================
  final Map<String, String> _careLastContactedIso = {};
  final Map<String, String> _careSnoozedUntilIso = {};
  final Set<String> _careMutedPersonIds = {};
  final Map<String, WeatherSnapshot> _provinceWeather = {};
  double? _lastUserLat;
  double? _lastUserLng;

  double? get lastUserLat =>
      _lastUserLat ?? LocationWeatherService.lastKnownMemoryLocation?.lat;
  double? get lastUserLng =>
      _lastUserLng ?? LocationWeatherService.lastKnownMemoryLocation?.lng;

  String get currentUserProvince {
    final selfPerson = personForId(actorPersonIdFor(AppSpace.family));
    if (selfPerson != null && selfPerson.province.trim().isNotEmpty) {
      return selfPerson.province.trim();
    }
    return _userProfile.province.trim();
  }

  // Where the user is right now (GPS, when allowed) — separate from the
  // profile province (home), which the family relies on and is never
  // overwritten by travel.
  WeatherSnapshot? _hereWeather;
  String? _hereProvince;
  DateTime? _lastLocationRefresh;

  /// Place shown next to the weather: the province the phone is in (when
  /// location is on), otherwise the profile province.
  String get currentWeatherPlace => _hereProvince ?? currentUserProvince;

  WeatherSnapshot? get currentUserWeather {
    if (_hereWeather != null) return _hereWeather;
    final prov = VietnamLocationCatalog.findByText(currentUserProvince);
    // Only the user's own province — never another member's by accident.
    return prov == null ? null : _provinceWeather[prov.name];
  }

  WeatherSnapshot? get hereWeather => _hereWeather;
  String? get hereProvince => _hereProvince;
  bool get hasHereWeather =>
      locationEnabled && _hereWeather != null && _hereProvince != null;

  bool get locationEnabled => _appSettings.locationConsent == 'on';
  bool get shouldAskLocation => _appSettings.locationConsent == 'ask';

  /// Đã qua màn xin quyền của luồng bắt đầu (L-006).
  bool get permissionPrimerSeen => _appSettings.permissionPrimerSeen;

  /// Ghi nhận đã qua màn xin quyền: Hôm nay không hỏi vị trí nữa, và đăng
  /// xuất vẫn giữ (cài đặt của máy, L-002).
  Future<void> markPermissionPrimerSeen() async {
    if (_appSettings.permissionPrimerSeen) return;
    _appSettings = _appSettings.copyWith(permissionPrimerSeen: true);
    _commit();
  }

  /// Bật/tắt vị trí theo thao tác chủ động của người dùng (bấm cập nhật thời
  /// tiết ở Hero Hôm nay hoặc công tắc trong Cài đặt). Khi bật sẽ gọi thẳng
  /// hộp xin quyền của hệ điều hành và chỉ giữ trạng thái bật khi được cấp.
  Future<LocationPermissionOutcome> setLocationConsent(bool on) async {
    if (!on) {
      _appSettings = _appSettings.copyWith(locationConsent: 'off');
      _hereWeather = null;
      _hereProvince = null;
      _commit();
      return LocationPermissionOutcome.denied;
    }
    final outcome = await LocationWeatherService.requestLocationPermission();
    if (outcome != LocationPermissionOutcome.granted) {
      _appSettings = _appSettings.copyWith(locationConsent: 'off');
      _hereWeather = null;
      _hereProvince = null;
      _commit();
      return outcome;
    }
    _appSettings = _appSettings.copyWith(locationConsent: 'on');
    _commit();
    await refreshLocationAndWeather(requestPermissionIfNeeded: false);
    return LocationPermissionOutcome.granted;
  }

  /// Called when the app comes back to the foreground: refresh only if the
  /// last update is older than [maxAge] (no background tracking).
  Future<void> refreshLocationIfStale({
    Duration maxAge = const Duration(minutes: 30),
  }) async {
    final last = _lastLocationRefresh;
    if (last != null && hubNow().difference(last) < maxAge) return;
    await refreshLocationAndWeather();
  }

  /// Nearest province centre to a GPS point (for the place name).
  static VietnamProvince nearestProvince(double lat, double lng) {
    VietnamProvince best = VietnamLocationCatalog.provinces.first;
    var bestD = double.infinity;
    for (final p in VietnamLocationCatalog.provinces) {
      final d = (p.lat - lat) * (p.lat - lat) + (p.lng - lng) * (p.lng - lng);
      if (d < bestD) {
        bestD = d;
        best = p;
      }
    }
    return best;
  }

  final List<LoveMessage> _loveMessages = [];

  /// Refreshes device GPS & Open-Meteo real weather for member provinces in the background.
  Future<void> refreshLocationAndWeather({
    bool requestPermissionIfNeeded = false,
  }) async {
    _lastLocationRefresh = hubNow();
    // Location is only read once the user said yes (DEC-028); the OS prompt
    // is shown only from the one-time sheet or the Settings switch.
    final loc = locationEnabled
        ? await LocationWeatherService.getCurrentPositionSafe(
            requestPermissionIfNeeded: requestPermissionIfNeeded,
          )
        : null;
    if (loc != null) {
      _lastUserLat = loc.lat;
      _lastUserLng = loc.lng;
      // Weather for where the phone actually is; follows the user when they
      // travel to another province.
      _hereProvince = nearestProvince(loc.lat, loc.lng).name;
      final here =
          await LocationWeatherService.fetchWeatherForCoords(loc.lat, loc.lng);
      if (here != null) _hereWeather = here;
    }

    final targetProvinces = <String>{};
    for (final sp in [AppSpace.family, AppSpace.clan]) {
      for (final m in spaceSettings(sp).members) {
        if (m.province.trim().isNotEmpty)
          targetProvinces.add(m.province.trim());
      }
    }
    for (final gm in genealogy.members) {
      if (gm.isAlive && gm.province.trim().isNotEmpty) {
        targetProvinces.add(gm.province.trim());
      }
    }

    var changed = loc != null;
    for (final provName in targetProvinces) {
      final prov = VietnamLocationCatalog.findByText(provName);
      if (prov == null) continue;
      final snap = await LocationWeatherService.fetchWeatherForCoords(
          prov.lat, prov.lng);
      if (snap != null) {
        _provinceWeather[prov.name] = snap;
        changed = true;
      }
    }
    if (changed) {
      _invalidateComputedCaches();
      notifyListeners();
    }
  }

  /// Injects a deterministic weather snapshot for a province (used in tests).
  void setProvinceWeatherForTest(String provinceName, WeatherSnapshot snap) {
    final prov = VietnamLocationCatalog.findByText(provinceName);
    _provinceWeather[prov?.name ?? provinceName] = snap;
    _invalidateComputedCaches();
    notifyListeners();
  }

  @visibleForTesting
  void seedWeatherAndHereProvinceForTest({
    Map<String, WeatherSnapshot>? weather,
    String? hereProvince,
  }) {
    if (weather != null) {
      _provinceWeather.addAll(weather);
    }
    if (hereProvince != null) {
      _hereProvince = hereProvince;
    }
  }

  @visibleForTesting
  Map<String, WeatherSnapshot> get provinceWeatherCacheForTest =>
      Map.unmodifiable(_provinceWeather);

  void setUserLocationForTest(double lat, double lng) {
    _lastUserLat = lat;
    _lastUserLng = lng;
    _invalidateComputedCaches();
    notifyListeners();
  }

  /// Từ đầu của quan hệ, viết thường, giữ dấu: "Bà nội" -> "bà",
  /// "Con gái" -> "con". So nguyên từ, không dùng contains (trước đây
  /// "con gái" bị nhận nhầm là "cô", "chồng" thành "ông").
  static String _relHead(String relation) {
    final t = normalizeVietnameseNfc(relation).toLowerCase().trim();
    if (t.isEmpty) return '';
    return t.split(RegExp(r'\s+')).first;
  }

  static const _elderHeads = {
    'bố', 'cha', 'ba', 'mẹ', 'má', 'ông', 'bà', 'bác', 'chú', 'cô', 'dì',
    'cậu', 'mợ', 'thím', 'dượng', 'trưởng',
  };

  static bool _isElderOrExtendedRelation(String relation) =>
      _elderHeads.contains(_relHead(relation));

  static bool _isFemaleRelation(String relation) {
    final head = _relHead(relation);
    if (const {'vợ', 'mẹ', 'má', 'bà', 'chị', 'cô', 'dì', 'mợ', 'thím'}
        .contains(head)) {
      return true;
    }
    final r = normalizeVietnamese(relation);
    return r.contains('con gai') ||
        r.contains('em gai') ||
        r.contains('chau gai') ||
        r.contains('con dau');
  }

  static bool _isChildRelation(String relation) {
    final head = _relHead(relation);
    return head == 'con' || head == 'cháu';
  }

  @visibleForTesting
  static ({String selfPronoun, String targetCall, String you, String a})
      kinshipPronounsForTest(String relation, String name,
              {PersonGender? selfGender}) =>
          _kinshipPronouns(relation, name, selfGender: selfGender);

  @visibleForTesting
  static bool isElderRelationForTest(String relation) =>
      _isElderOrExtendedRelation(relation);

  /// Cách xưng hô khi nhắn cho một người thân.
  /// [targetCall]: lời gọi đầu câu ("Mẹ Lan", "Vy"); [you]: ngôi thứ hai
  /// trong câu ("mẹ", "con"); [a]: " ạ" khi nhắn người lớn hơn mình.
  static ({String selfPronoun, String targetCall, String you, String a})
      _kinshipPronouns(
    String relation,
    String name, {
    PersonGender? selfGender,
  }) {
    final head = _relHead(relation);
    final parts = name.trim().split(RegExp(r'\s+'));
    final shortName = parts.isEmpty ? name : parts.last;
    String cap(String w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1);
    ({String selfPronoun, String targetCall, String you, String a}) elder(
            String self, String kin) =>
        (selfPronoun: self, targetCall: '${cap(kin)} $shortName', you: kin, a: ' ạ');
    switch (head) {
      case 'mẹ':
      case 'má':
      case 'bố':
      case 'cha':
      case 'ba':
        return elder('con', head);
      case 'ông':
      case 'bà':
      case 'bác':
      case 'chú':
      case 'cô':
      case 'dì':
      case 'cậu':
      case 'mợ':
      case 'thím':
      case 'dượng':
        return elder('cháu', head);
      case 'trưởng':
        return elder('cháu', 'bác');
      case 'anh':
      case 'chị':
        return elder('em', head);
      case 'vợ':
        return (selfPronoun: 'anh', targetCall: shortName, you: 'em', a: '');
      case 'chồng':
        return (selfPronoun: 'em', targetCall: shortName, you: 'anh', a: '');
      case 'em':
        return (
          selfPronoun: selfGender == PersonGender.female ? 'chị' : 'anh',
          targetCall: shortName,
          you: 'em',
          a: '',
        );
      case 'con':
        return (
          selfPronoun: switch (selfGender) {
            PersonGender.male => 'bố',
            PersonGender.female => 'mẹ',
            _ => 'bố mẹ',
          },
          targetCall: shortName,
          you: 'con',
          a: '',
        );
      case 'cháu':
        return (selfPronoun: 'mình', targetCall: shortName, you: 'cháu', a: '');
    }
    return (selfPronoun: 'mình', targetCall: name, you: shortName, a: '');
  }

  int? _daysUntilBirthday(String? birthDate, DateTime now) {
    if (birthDate == null || birthDate.trim().isEmpty) return null;
    final parts = birthDate.trim().split('/');
    if (parts.length < 2) return null;
    final d = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (d == null || m == null || d < 1 || d > 31 || m < 1 || m > 12) {
      return null;
    }
    final today = DateTime(now.year, now.month, now.day);
    var next = DateTime(now.year, m, d);
    if (next.isBefore(today)) {
      next = DateTime(now.year + 1, m, d);
    }
    return _calendarDayDiff(today, next);
  }

  /// Automatically computes prioritized Care Suggestions from members, cadence,
  /// GPS distance, Open-Meteo weather, anniversaries, holidays, birthdays, exams & medicines.
  List<CareSuggestion> computeCareSuggestions([DateTime? referenceNow]) {
    final now = referenceNow ?? hubNow();
    final today = DateTime(now.year, now.month, now.day);
    final dayKey = '${today.year}-${today.month}-${today.day}';
    if (referenceNow == null &&
        _careCache != null &&
        _careCacheRevision == _stateRevision &&
        _careCacheDayKey == dayKey) {
      return _careCache!;
    }
    final markersToday = VietnameseLunarCalendar.getCulturalMarkersForDate(now);
    final nextAnniv = getNextAnniversary(now);

    // User reference coordinates (real GPS -> fallback home province Hà Nội)
    final userLat = lastUserLat ?? 21.0285;
    final userLng = lastUserLng ?? 105.8542;

    // Gather deduplicated living people (excluding self & infants).
    // Quan hệ lấy theo thứ tự: tính từ cây gia phả (mình gọi người đó là
    // gì), rồi quan hệ ghi tay. Người có tài khoản đồng bộ về thường không
    // có quan hệ ghi tay, nên trước đây ông bà, bố mẹ có tài khoản không
    // bao giờ được gợi ý hỏi thăm.
    String treeRelation(String? personId) {
      if (personId == null || personId.isEmpty) return '';
      if (genealogy.findMember(personId) == null) return '';
      final r = relativeRelationFor(personId, fallback: '');
      return (r == 'Bản thân' || r == 'Họ hàng') ? '' : r;
    }

    final people = <({
      String id,
      String name,
      String relation,
      String phone,
      String province,
      String? birthDate,
      AppSpace space,
      String note,
    })>[];
    final indexByName = <String, int>{};
    final selfNorm = normalizeVietnamese(_userProfile.fullName);
    final selfIds = <String>{myPersonId, myClanPersonId}..remove('');

    void addPerson({
      required String id,
      required String name,
      required String relation,
      required String phone,
      required String province,
      required String? birthDate,
      required AppSpace space,
      required String note,
    }) {
      final norm = normalizeVietnamese(name);
      if (norm.isEmpty || norm == selfNorm) return;
      final at = indexByName[norm];
      if (at == null) {
        indexByName[norm] = people.length;
        people.add((
          id: id,
          name: name,
          relation: relation,
          phone: phone,
          province: province,
          birthDate: birthDate,
          space: space,
          note: note,
        ));
        return;
      }
      // Cùng một người ở nhiều nơi: bù chỗ còn trống thay vì bỏ qua.
      final cur = people[at];
      people[at] = (
        id: cur.id,
        name: cur.name,
        relation: cur.relation.trim().isNotEmpty ? cur.relation : relation,
        phone: cur.phone.trim().isNotEmpty ? cur.phone : phone,
        province: cur.province.trim().isNotEmpty ? cur.province : province,
        birthDate: (cur.birthDate ?? '').trim().isNotEmpty
            ? cur.birthDate
            : birthDate,
        space: cur.space,
        note: cur.note.trim().isNotEmpty ? cur.note : note,
      );
    }

    for (final sp in [AppSpace.family, AppSpace.clan]) {
      for (final m in spaceSettings(sp).members) {
        if (m.note.toLowerCase().contains('tháng tuổi')) continue;
        final pid = m.effectivePersonId;
        if (selfIds.contains(pid)) continue;
        final fromTree = treeRelation(pid);
        addPerson(
          id: m.id,
          name: m.name,
          relation: fromTree.isNotEmpty ? fromTree : m.relation,
          phone: m.phone,
          province: m.province,
          birthDate: m.birthDate,
          space: sp,
          note: m.note,
        );
      }
    }
    for (final gm in genealogy.members) {
      if (!gm.isAlive || gm.side == 'SELF' || selfIds.contains(gm.id)) {
        continue;
      }
      final fromTree = treeRelation(gm.id);
      addPerson(
        id: 'gen_${gm.id}',
        name: gm.name,
        relation: fromTree.isNotEmpty ? fromTree : gm.relation,
        phone: gm.phone,
        province: gm.province,
        birthDate: gm.birthDate,
        space: AppSpace.clan,
        note: gm.branch,
      );
    }

    final results = <CareSuggestion>[];
    for (final p in people) {
      if (_careMutedPersonIds.contains(p.id)) continue;

      final snoozeIso = _careSnoozedUntilIso[p.id];
      if (snoozeIso != null) {
        final until = DateTime.tryParse(snoozeIso);
        if (until != null && now.isBefore(until)) continue;
      }

      final lastIso = _careLastContactedIso[p.id];
      final lastDt = lastIso != null ? DateTime.tryParse(lastIso) : null;
      final contactedToday = lastDt != null &&
          lastDt.year == today.year &&
          lastDt.month == today.month &&
          lastDt.day == today.day;
      final daysSince = lastDt != null
          ? today
              .difference(DateTime(lastDt.year, lastDt.month, lastDt.day))
              .inDays
          : null;

      // Resolve location & distance
      final provObj = VietnamLocationCatalog.findByText(
        p.province.isNotEmpty
            ? p.province
            : (p.space == AppSpace.clan
                ? spaceSettings(AppSpace.clan).clanHometown
                : ''),
      );
      double? distKm;
      WeatherSnapshot? weather;
      if (provObj != null) {
        distKm = VietnamLocationCatalog.haversineKm(
          userLat,
          userLng,
          provObj.lat,
          provObj.lng,
        );
        weather = _provinceWeather[provObj.name];
      }

      final isElder = _isElderOrExtendedRelation(p.relation);
      final isFar = distKm != null && distKm >= 30.0;
      final isNearRemoteHome =
          distKm != null && distKm < 12.0 && isElder && (daysSince ?? 0) >= 5;

      // General rule: cadence applies to elders/relatives OR anyone > 30km away
      final baseCycle = spaceSettings(p.space).careCycleDays;
      final targetCycle = p.space == AppSpace.clan
          ? baseCycle
          : (isElder ? baseCycle : (baseCycle + 3));

      final reasons = <String>[];
      var score = 0;
      var tag = 'Hỏi thăm'; // l10n-ignore: saved tag, shown through careTagLabel
      // Suggested messages below stay Vietnamese: they are sent to relatives
      // and are built from Vietnamese kinship pronouns.
      final pron = _kinshipPronouns(
        p.relation,
        p.name,
        selfGender: _userProfile.gender,
      );
      String? customMsg;

      // 1. Severe weather at person's province (real Open-Meteo data)
      if (weather != null && weather.isSevere && (isElder || isFar)) {
        score += 48;
        tag = 'Thời tiết'; // l10n-ignore: saved tag, shown through careTagLabel
        final place = provObj?.name ?? p.province;
        if (weather.isExtremeCold) {
          reasons.add(appL10n.careReasonCold(place, weather.tempC.round()));
          customMsg =
              '${pron.targetCall} ơi, ở $place đang rét đậm ${weather.tempC.round()}°C, ${pron.you} nhớ giữ ấm và tắm sớm nhé${pron.a}!';
        } else if (weather.isExtremeHeat) {
          reasons.add(appL10n.careReasonHeat(place, weather.tempC.round()));
          customMsg =
              '${pron.targetCall} ơi, ở $place đang nắng nóng ${weather.tempC.round()}°C, nhớ uống đủ nước và hạn chế ra ngoài trưa nay nhé${pron.a}!';
        } else {
          reasons.add(
              appL10n.careReasonCondition(place, weather.conditionLabel));
          customMsg =
              '${pron.targetCall} ơi, nghe tin ở $place đang ${weather.conditionLabel}, nhà mình có an toàn không${pron.a}?';
        }
      }

      // 2. Birthday within 0-2 days
      final bdayIn = _daysUntilBirthday(p.birthDate, now);
      if (bdayIn != null && bdayIn <= 2) {
        score += 55;
        tag = 'Sinh nhật'; // l10n-ignore: saved tag, shown through careTagLabel
        reasons.add(bdayIn == 0
            ? appL10n.careReasonBirthdayToday(p.name)
            : appL10n.careReasonBirthdayInDays(bdayIn, p.name));
        customMsg ??=
            'Chúc mừng sinh nhật ${pron.targetCall}! Chúc ${pron.you} luôn mạnh khoẻ, bình an và nhiều niềm vui${pron.a}!';
      }

      // 3. Upcoming Clan Anniversary within 0-5 days (for Clan head / elders)
      if (nextAnniv != null &&
          nextAnniv.daysUntil <= 5 &&
          p.space == AppSpace.clan &&
          isElder) {
        score += 42;
        if (tag == 'Hỏi thăm') tag = 'Giỗ chạp'; // l10n-ignore: saved tag, shown through careTagLabel
        reasons.add(nextAnniv.daysUntil == 0
            ? appL10n.careReasonAnnivToday(nextAnniv.member.relation)
            : appL10n.careReasonAnnivInDays(
                nextAnniv.daysUntil, nextAnniv.member.relation));
        customMsg ??=
            '${pron.selfPronoun[0].toUpperCase()}${pron.selfPronoun.substring(1)} chào ${pron.targetCall}${pron.a}, sắp tới lễ Giỗ ${nextAnniv.member.relation} (${nextAnniv.solarDate.formatted}), gia đình cần chuẩn bị gì để ${pron.selfPronoun} phụ giúp${pron.a}!';
      }

      // 4. Vietnamese Cultural Holiday / Solar Term context
      for (final mk in markersToday) {
        final aud = mk.careAudience;
        if (aud == null) continue;
        final matchesAudience = aud == 'all_family' ||
            (aud == 'parents_elders' && isElder) ||
            (aud == 'women' && _isFemaleRelation(p.relation)) ||
            (aud == 'children' && _isChildRelation(p.relation));
        if (matchesAudience) {
          score += 38;
          if (tag == 'Hỏi thăm') tag = 'Ngày lễ'; // l10n-ignore: saved tag, shown through careTagLabel
          reasons.add(appL10n.careReasonHoliday(mk.title));
          customMsg ??=
              'Nhân dịp ${mk.title}, ${pron.selfPronoun} chúc ${pron.you} luôn mạnh khoẻ, vui vẻ và bình an!';
          break;
        }
      }

      // 5. Upcoming Exam (0-3 days) for student member
      for (final ex in _examSchedules) {
        if (matchesVietnameseQuery(ex.studentName, p.name)) {
          final exDt = parseDdMmYyyy(ex.examDate);
          if (exDt != null) {
            final diff = exDt.difference(today).inDays;
            if (diff >= 0 && diff <= 3) {
              score += 36;
              if (tag == 'Hỏi thăm') tag = 'Học tập'; // l10n-ignore: saved tag, shown through careTagLabel
              reasons.add(diff == 0
                  ? appL10n.careReasonExamToday(p.name, ex.title)
                  : appL10n.careReasonExamInDays(diff, ex.title));
              customMsg ??=
                  'Chúc ${pron.you} bình tĩnh, tự tin làm bài thi ${ex.title} thật tốt nhé!';
              break;
            }
          }
        }
      }

      // 6. Pending Medicine Doses for this member
      final pendingMedsForPerson = _medicineDoses
          .where(
              (d) => !d.taken && matchesVietnameseQuery(d.memberName, p.name))
          .toList();
      if (pendingMedsForPerson.isNotEmpty) {
        score += 32;
        if (tag == 'Hỏi thăm') tag = 'Sức khoẻ'; // l10n-ignore: saved tag, shown through careTagLabel
        reasons.add(
            appL10n.careReasonPendingMeds(pendingMedsForPerson.length));
        customMsg ??=
            '${pron.targetCall} ơi, ${pron.you} nhớ uống thuốc đúng giờ nhé${pron.a}. ${_capitalizeFirst(pron.selfPronoun)} mong ${pron.you} luôn khoẻ.';
      }

      // 7. Cadence Overdue + Distance awareness (General Rule!)
      if ((isElder || isFar) &&
          (daysSince == null || daysSince >= targetCycle)) {
        final overdue = (daysSince ?? targetCycle) - targetCycle;
        score += 24 + (overdue.clamp(0, 14) * 2) + (isFar ? 8 : 0);
        if (tag == 'Hỏi thăm' && isFar) tag = 'Ở xa'; // l10n-ignore: saved tag, shown through careTagLabel
        if (daysSince != null) {
          reasons.add(appL10n.careReasonDaysSince(daysSince));
        } else {
          reasons.add(appL10n.careReasonTimeToAsk);
        }
      } else if (isNearRemoteHome) {
        score += 28;
        if (tag == 'Hỏi thăm') tag = 'Gần quê'; // l10n-ignore: saved tag, shown through careTagLabel
        reasons.add(appL10n.careReasonNearHome(p.name));
      }

      if (score == 0 && !contactedToday) continue;
      if (contactedToday) {
        // Still show briefly at the bottom if contacted today so user sees confirmation
        score = 5;
        if (reasons.isEmpty) reasons.add(appL10n.careReasonContactedToday);
      }

      final tsLabel = lastDt != null
          ? '${lastDt.hour.toString().padLeft(2, '0')}:${lastDt.minute.toString().padLeft(2, '0')} • ${lastDt.day}/${lastDt.month}'
          : null;

      results.add(CareSuggestion(
        id: 'care_${p.id}',
        personId: p.id,
        personName: p.name,
        relation: p.relation,
        phone: p.phone,
        province: provObj?.name ?? p.province,
        reason: '${reasons.join(' • ')}.',
        // Lời gửi vào Hộp thư: hỏi thăm ngắn, không hứa gọi điện.
        suggestedMessage: customMsg ??
            '${pron.targetCall} ơi, dạo này ${pron.you} có khoẻ không${pron.a}? ${_capitalizeFirst(pron.selfPronoun)} nhớ ${pron.you} lắm.',
        contextTag: contactedToday ? 'Đã hỏi thăm' : tag, // l10n-ignore: saved tag, shown through careTagLabel
        priorityScore: score,
        distanceKm: distKm,
        contacted: contactedToday,
        lastContactedAt: tsLabel,
        spaceOwner: p.space,
      ));
    }

    results.sort((a, b) {
      if (a.contacted != b.contacted) return a.contacted ? 1 : -1;
      return b.priorityScore.compareTo(a.priorityScore);
    });
    final frozen = List<CareSuggestion>.unmodifiable(results);
    if (referenceNow == null) {
      _careCache = frozen;
      _careCacheRevision = _stateRevision;
      _careCacheDayKey = dayKey;
    }
    return frozen;
  }

  List<CareSuggestion> get careSuggestions => computeCareSuggestions();

  List<CareSuggestion> careForSpace([AppSpace? space]) {
    final target = space ?? _activeSpace;
    return computeCareSuggestions()
        .where((c) => c.spaceOwner == target)
        .toList();
  }

  List<LoveMessage> get loveMessages => List.unmodifiable(_loveMessages);

  String _extractPersonId(String idOrPersonId) =>
      idOrPersonId.startsWith('care_')
          ? idOrPersonId.substring(5)
          : idOrPersonId;

  void markCareContacted(String idOrPersonId) {
    final key = _extractPersonId(idOrPersonId);
    _careLastContactedIso[key] = hubNow().toIso8601String();
    _careSnoozedUntilIso.remove(key);
    _commit();
  }

  void snoozeCarePerson(String idOrPersonId, {int days = 3}) {
    final key = _extractPersonId(idOrPersonId);
    _careSnoozedUntilIso[key] =
        hubNow().add(Duration(days: days)).toIso8601String();
    _commit();
  }

  void unsnoozeCarePerson(String idOrPersonId) {
    final key = _extractPersonId(idOrPersonId);
    if (_careSnoozedUntilIso.remove(key) != null) {
      _commit();
    }
  }

  void muteCarePerson(String idOrPersonId) {
    final key = _extractPersonId(idOrPersonId);
    _careMutedPersonIds.add(key);
    _commit();
  }

  void unmuteCarePerson(String idOrPersonId) {
    final key = _extractPersonId(idOrPersonId);
    if (_careMutedPersonIds.remove(key)) {
      _commit();
    }
  }

  void unmuteAllCarePeople() {
    _careMutedPersonIds.clear();
    _careSnoozedUntilIso.clear();
    _commit();
  }

  void sendLoveMessage({
    required String sender,
    required String recipient,
    required String message,
    String? suggestionId,
  }) {
    final now = hubNow();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final cleanMsg = message.trim();
    final id = _newUniqueId('lm', _loveMessages.map((m) => m.id));
    _loveMessages.insert(
      0,
      LoveMessage(
        id: id,
        sender: sender,
        recipient: recipient,
        message: cleanMsg,
        timestampLabel: appL10n.notifTimeToday('$hh:$mm'),
      ),
    );
    final actorId = actorPersonIdFor(AppSpace.family);
    _familyMessages.insert(
      0,
      FamilyMessage(
        id: 'msg_$id',
        channel: MessageChannelType.seniorMailbox,
        senderPersonId: actorId,
        senderName: sender,
        recipientName: recipient,
        content: cleanMsg,
        createdAtIso: now.toIso8601String(),
        timeLabel: appL10n.notifTimeToday('$hh:$mm'),
        readByPersonIds: [actorId],
      ),
    );
    if (suggestionId != null) {
      markCareContacted(suggestionId);
    } else {
      _commit();
    }
  }

  void deleteLoveMessage(String id) {
    _loveMessages.removeWhere((m) => m.id == id);
    _familyMessages.removeWhere((m) => m.id == 'msg_$id');
    _commit();
  }

  // ==================== v12 NOTIFICATIONS, INBOX, MESSAGING & RSVP ====================
  final List<HubNotification> _savedNotifications = [];
  final Set<String> _readNotificationIds = {};
  final Set<String> _archivedNotificationIds = {};
  final Map<String, String> _snoozedNotificationUntilIso = {};

  final List<FamilyMessage> _familyMessages = [];

  final List<EventInvitation> _invitations = [];

  final List<EventRsvp> _eventRsvps = [];

  int _inboxCacheRevision = -1;
  bool? _inboxCacheCanAccessVault;
  String? _inboxCacheTimeKey;
  List<HubNotification>? _cachedInboxNotifications;

  String get currentActorPersonId {
    if (isAnyCloudBound) {
      return (_activeSpace == AppSpace.clan && isClanCloudBound)
          ? myClanPersonId
          : myPersonId;
    }
    if (_actingMemberId != null) {
      return actingMemberForSpace()?.effectivePersonId ?? myPersonId;
    }
    return myPersonId;
  }

  /// Mã người đại diện cho tài khoản trong từng không gian (`family` / `clan` / `personal`),
  /// độc lập với tab đang mở (`_activeSpace`).
  String actorPersonIdFor(AppSpace space) {
    if (space == AppSpace.clan && isClanCloudBound) return myClanPersonId;
    if (isAnyCloudBound) return myPersonId;
    return currentActorPersonId;
  }

  /// Dynamically aggregates actionable notifications from all modules + saved history.
  List<HubNotification> computeInboxNotifications({
    AppSpace? spaceFilter,
    bool unreadOnly = false,
    bool actionableOnly = false,
    DateTime? referenceTime,
  }) {
    final now = referenceTime ?? hubNow();
    final currentKey =
        '${now.year}-${now.month}-${now.day}-${now.hour}:${now.minute}';
    List<HubNotification> base;

    if (referenceTime == null &&
        _inboxCacheRevision == _stateRevision &&
        _inboxCacheCanAccessVault == PlatformCapabilities.canAccessVault &&
        _inboxCacheTimeKey == currentKey &&
        _cachedInboxNotifications != null) {
      base = _cachedInboxNotifications!;
    } else {
      final list = <HubNotification>[];
      // Late items go first within the same priority.
      final lateIds = <String>{};
      final nowIso = now.toIso8601String();

      bool isSnoozed(String id) {
        final raw = _snoozedNotificationUntilIso[id];
        if (raw == null) return false;
        final until = DateTime.tryParse(raw);
        return until != null && now.isBefore(until);
      }

      void addItem(HubNotification n) {
        if (_archivedNotificationIds.contains(n.id)) return;
        if (isSnoozed(n.id)) return;
        final isRead = n.isRead || _readNotificationIds.contains(n.id);
        list.add(n.copyWith(isRead: isRead));
      }

      // 0. SOS presses on this phone (latest 5): what happened and when.
      for (final e in _sosLog.take(5)) {
        final at = DateTime.tryParse(e.atIso) ?? now;
        final recent = now.difference(at).inHours < 24;
        final hhmm =
            '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
        addItem(HubNotification(
          id: 'sos_${e.atIso}',
          space: AppSpace.family,
          priority: (!e.isTest && recent)
              ? NotificationPriority.p0Emergency
              : NotificationPriority.p2Reminder,
          category: NotificationCategory.security,
          title: e.isTest
              ? appL10n.notifSosTest(hhmm)
              : appL10n.notifSosPressed(hhmm),
          body: e.summary,
          createdAtIso: e.atIso,
          timeLabel: '${at.day}/${at.month} $hhmm',
          isRead: e.isTest,
        ));
      }

      // 1. P0 Emergency: Active Break-Glass 48h Vault Unlock Alert
      if (PlatformCapabilities.canAccessVault &&
          _emergencyGrant.isValidAt(now)) {
        final canManageBreakGlass = canManageVaultBreakGlass(AppSpace.family);
        addItem(HubNotification(
          id: 'live_break_glass',
          space: AppSpace.family,
          priority: NotificationPriority.p0Emergency,
          category: NotificationCategory.security,
          title: appL10n.notifBreakGlassTitle,
          body: appL10n.notifBreakGlassBody(
              _emergencyGrant.grantedToName,
              '${_emergencyGrant.expiresAt.hour}:${_emergencyGrant.expiresAt.minute.toString().padLeft(2, '0')}'),
          createdAtIso: nowIso,
          timeLabel: appL10n.notifActiveNow,
          actionType: canManageBreakGlass
              ? NotificationActionType.cancelBreakGlass
              : NotificationActionType.none,
          actionTargetId: canManageBreakGlass ? 'break_glass' : null,
          actionLabel: canManageBreakGlass ? appL10n.notifRevokeNow : null,
        ));
      }

      // 2. P1 Action: Pending ProfileClaimRequests
      for (final req in pendingClaimRequests) {
        addItem(HubNotification(
          id: 'live_claim_${req.id}',
          space: req.spaceType,
          priority: NotificationPriority.p1Action,
          category: NotificationCategory.approval,
          title: appL10n.notifClaimTitle(req.targetPersonName),
          body: appL10n.notifClaimBody(req.requesterName, req.matchReason),
          createdAtIso: req.createdAtIso,
          timeLabel: appL10n.notifWaitingApproval,
          actionType: NotificationActionType.approveClaim,
          actionTargetId: req.id,
          actionLabel: appL10n.notifApproveNow,
        ));
      }

      // 3. P1/P2 Medicine Reminders (respects AppSettings.notifyMedicine)
      if (_appSettings.notifyMedicine) {
        final missed = missedDoses(now: now).map((d) => d.alarmId).toSet();
        for (final dose in dosesToday(now: now)) {
          if (dose.takenOnDay(now)) continue;
          final late = missed.contains(dose.alarmId);
          if (late) lateIds.add('live_med_${dose.alarmId}');
          addItem(HubNotification(
            id: 'live_med_${dose.alarmId}',
            space: dose.spaceOwner,
            priority: NotificationPriority.p1Action,
            category: NotificationCategory.medicine,
            title: late
                ? appL10n.notifMedMissed(
                    dose.memberName, dose.title, dose.timeLabel)
                : appL10n.notifMedReminder(dose.title, dose.timeLabel),
            body: late
                ? appL10n.notifMedMissedBody
                : '${dose.memberName} • ${dose.dosage}',
            createdAtIso: nowIso,
            timeLabel: appL10n.notifTimeToday(dose.timeLabel),
            actionType: NotificationActionType.markMedicineTaken,
            actionTargetId: dose.alarmId.toString(),
            actionLabel: appL10n.notifMedTakenNow,
          ));
        }
      }

      // 4. P2 Upcoming Clan Death Anniversary (respects AppSettings.notifyAnniversary)
      if (_appSettings.notifyAnniversary) {
        final nextAnniv = getNextAnniversary(now);
        final remindBefore =
            spaceSettings(AppSpace.clan).anniversaryRemindDaysBefore;
        if (nextAnniv != null && nextAnniv.daysUntil <= (remindBefore + 14)) {
          final annivInvite = invitationForEventKey(
              'u_anniv_${VietnameseLunarCalendar.anniversaryOccurrenceKey(nextAnniv.member.id, nextAnniv.solarDate)}');
          final daysText = nextAnniv.daysUntil == 0
              ? appL10n.commonToday
              : appL10n.notifInDays(nextAnniv.daysUntil);
          addItem(HubNotification(
            id: 'live_anniv_${VietnameseLunarCalendar.anniversaryOccurrenceKey(nextAnniv.member.id, nextAnniv.solarDate)}',
            space: AppSpace.clan,
            priority: nextAnniv.daysUntil <= remindBefore
                ? NotificationPriority.p1Action
                : NotificationPriority.p2Reminder,
            category: NotificationCategory.anniversary,
            title: nextAnniv.daysUntil == 0
                ? appL10n.notifAnnivToday(
                    nextAnniv.member.relation, nextAnniv.member.name)
                : appL10n.notifAnnivInDays(nextAnniv.daysUntil,
                    nextAnniv.member.relation, nextAnniv.member.name),
            body: appL10n.notifAnnivBody(nextAnniv.member.deathAnniversaryLunar,
                nextAnniv.solarDate.formatted),
            createdAtIso: nowIso,
            timeLabel: daysText,
            // Points at the invitation for this giỗ when someone sent one.
            actionType: annivInvite == null
                ? NotificationActionType.none
                : NotificationActionType.openRsvp,
            actionTargetId: annivInvite?.id,
            actionLabel: annivInvite == null ? null : appL10n.msgAnswerInvitation,
          ));
        }
      }

      // 5. P2 Unpaid Recurring Bills (respects AppSettings.notifyBillsAndVehicles)
      if (_appSettings.notifyBillsAndVehicles) {
        // Only bills due within 3 days or late, not every unpaid one.
        for (final due in billsDue(now: now)) {
          final bill = due.bill;
          final amt = bill.lastPaidAmount > 0
              ? bill.lastPaidAmount
              : bill.estimatedAmount;
          if (due.daysLeft < 0) lateIds.add('live_bill_${bill.id}');
          addItem(HubNotification(
            id: 'live_bill_${bill.id}',
            space: bill.spaceOwner,
            priority: NotificationPriority.p2Reminder,
            category: NotificationCategory.finance,
            title: appL10n.notifBillTitle(bill.title),
            body: appL10n.notifBillBody(formatVnd(amt), bill.dueDayOfMonth),
            createdAtIso: nowIso,
            timeLabel: due.daysLeft < 0
                ? appL10n.notifOverdueDays(-due.daysLeft)
                : (due.daysLeft == 0
                    ? appL10n.notifDueToday
                    : appL10n.notifDaysLeft(due.daysLeft)),
            actionType: NotificationActionType.markBillPaid,
            actionTargetId: bill.id,
            actionLabel: appL10n.commonPaid,
          ));
        }
        for (final due in loansDue(now: now)) {
          final l = due.loan;
          if (!l.isLend && due.daysLeft < 0) lateIds.add('live_loan_${l.id}');
          addItem(HubNotification(
            id: 'live_loan_${l.id}',
            space: l.spaceOwner,
            priority: NotificationPriority.p2Reminder,
            category: NotificationCategory.finance,
            title: l.isLend
                ? appL10n.notifLoanLendDue(l.lender, l.title)
                : (due.daysLeft < 0
                    ? appL10n.notifLoanOverdue(l.title)
                    : appL10n.notifLoanDaysLeft(due.daysLeft, l.title)),
            body: appL10n.notifLoanBody(formatVnd(l.monthlyPayment), l.dueDay,
                formatVnd(l.remainingAmount)),
            createdAtIso: nowIso,
            timeLabel: appL10n.notifDayOfMonth(l.dueDay),
          ));
        }
      }

      // 6. P2 Today's unfinished Household Tasks
      for (final task in todayTasks(now: now)) {
        if (task.isCompletedAt(now)) continue;
        final late = task.isOverdueAt(now, parseDdMmYyyy(task.dueDate));
        if (late) lateIds.add('live_task_${task.id}');
        addItem(HubNotification(
          id: 'live_task_${task.id}',
          space: task.spaceOwner,
          priority: NotificationPriority.p2Reminder,
          category: NotificationCategory.task,
          title: late
              ? appL10n.notifOverdueItem(task.dueDate, task.title)
              : appL10n.notifTaskTodo(task.title),
          body:
              '${resolveMemberNames(task.assigneeIds, task.assignee)} • ${task.scheduleSummary}',
          createdAtIso: nowIso,
          timeLabel: task.scheduleSummary,
          actionType: NotificationActionType.completeTask,
          actionTargetId: task.id,
          actionLabel: appL10n.commonCompleted,
        ));
      }
      for (final (plan, step) in planStepsDue(now: now)) {
        final late = parseDdMmYyyy(step.dueDate)!
            .isBefore(DateTime(now.year, now.month, now.day));
        if (late) lateIds.add('live_pstep_${step.id}');
        addItem(HubNotification(
          id: 'live_pstep_${step.id}',
          space: plan.spaceOwner,
          priority: NotificationPriority.p2Reminder,
          category: NotificationCategory.task,
          title: late
              ? appL10n.notifOverdueItem(step.dueDate, step.title)
              : appL10n.notifPlanStep(step.title),
          body:
              '${plan.title}${step.assignee.isNotEmpty ? ' · ${resolveMemberName(step.assigneeId, step.assignee)}' : ''}',
          createdAtIso: nowIso,
          timeLabel: step.dueDate,
        ));
      }

      // 5b. Events with a reminder.
      for (final r in eventsToRemind(now)) {
        final ev = r.event;
        final when =
            _isSameDay(r.day, now) ? appL10n.commonToday : '${r.day.day}/${r.day.month}';
        addItem(HubNotification(
          id: 'live_event_${ev.id}',
          space: ev.spaceOwner,
          priority: NotificationPriority.p2Reminder,
          category: NotificationCategory.task,
          title: appL10n.notifUpcoming(ev.title),
          body: [
            when,
            if (ev.timeLabel.isNotEmpty) ev.timeLabel,
            if (ev.place.isNotEmpty) ev.place
          ].join(' · '),
          createdAtIso: nowIso,
          timeLabel: when,
        ));
      }

      // 6a. Vaccines 3 days ahead (and late ones), follow-up visits.
      for (final v in upcomingHealth(now: now)) {
        addItem(HubNotification(
          id: 'live_health_${v.id}',
          space: v.space,
          priority: NotificationPriority.p2Reminder,
          category: NotificationCategory.medicine,
          title: v.title,
          body: v.body,
          createdAtIso: nowIso,
          timeLabel: v.date,
        ));
      }

      // 6b. Care and asset reminders (DEC-013, DEC-014, DEC-016)
      if (_appSettings.notifyMedicine) {
        for (final low in lowMedicines(now)) {
          addItem(HubNotification(
            id: 'live_stock_${low.dose.alarmId}',
            space: low.dose.spaceOwner,
            priority: low.daysLeft <= 2
                ? NotificationPriority.p1Action
                : NotificationPriority.p2Reminder,
            category: NotificationCategory.medicine,
            title: low.daysLeft == 0
                ? appL10n.notifMedOut(low.dose.title)
                : appL10n.notifMedLow(low.dose.title, low.daysLeft),
            body: appL10n.notifMedLowBody(low.dose.memberName),
            createdAtIso: nowIso,
            timeLabel: appL10n.notifDaysLeft(low.daysLeft),
          ));
        }
      }
      for (final a in vitalAlerts(now)) {
        addItem(HubNotification(
          id: 'live_vital_${a.reading.id}',
          space: AppSpace.family,
          priority: NotificationPriority.p1Action,
          category: NotificationCategory.care,
          title: '${a.warning}: ${a.reading.personName}',
          body: appL10n.notifVitalBody(
              vitalKindLabel(a.reading.kind), a.reading.display),
          createdAtIso: a.reading.atIso,
          timeLabel: '${a.reading.at.day}/${a.reading.at.month}',
        ));
      }
      if (_appSettings.notifyBillsAndVehicles) {
        if (PlatformCapabilities.canAccessVault) {
          for (final e in expiringDocs(now)) {
            addItem(HubNotification(
              id: 'live_docexp_${e.doc.id}_${e.daysLeft <= 30 ? 30 : 90}',
              space: ownerCodeToSpace(e.doc.spaceOwner),
              priority: e.daysLeft <= 30
                  ? NotificationPriority.p1Action
                  : NotificationPriority.p2Reminder,
              category: NotificationCategory.security,
              title: e.daysLeft < 0
                  ? appL10n.notifDocExpired(e.doc.title)
                  : appL10n.notifDocExpiresIn(e.doc.type, e.daysLeft),
              body: appL10n.notifDocBody(e.doc.title, e.doc.expiryDate),
              createdAtIso: nowIso,
              timeLabel: appL10n.notifDueDate(e.doc.expiryDate),
            ));
          }
        }
        for (final d in servicesDue) {
          addItem(HubNotification(
            id: 'live_service_${d.log.id}',
            space: d.vehicle.spaceOwner,
            priority: NotificationPriority.p2Reminder,
            category: NotificationCategory.task,
            title: '${d.log.kind}: ${d.vehicle.name}',
            body: serviceDueText(d.log, d.kmLeft, d.daysLeft),
            createdAtIso: nowIso,
            timeLabel: 'ODO ${formatKm(d.vehicle.odometerKm)} km',
          ));
        }
        for (final d in [
          ...vehicleDeadlines(now: now),
          ...applianceDeadlines(now: now),
        ]) {
          addItem(HubNotification(
            id: 'live_asset_${d.assetId}_${d.kind}_${formatDdMmYyyy(d.date)}',
            space: d.space,
            priority: d.daysLeft < 0
                ? NotificationPriority.p1Action
                : NotificationPriority.p2Reminder,
            category: d.isVehicle
                ? NotificationCategory.task
                : NotificationCategory.security,
            title: '${d.what}: ${d.assetName}',
            body: deadlineText(d),
            createdAtIso: nowIso,
            timeLabel: appL10n.notifDueDate(formatDdMmYyyy(d.date)),
          ));
        }
      }
      if (canReviewScholarship) {
        for (final sub in pendingScholarships) {
          addItem(HubNotification(
            id: 'live_scholar_${sub.id}',
            space: AppSpace.clan,
            priority: NotificationPriority.p1Action,
            category: NotificationCategory.approval,
            title: appL10n.notifScholarReview(sub.studentName),
            body: appL10n.notifScholarReviewBody(sub.title, sub.submittedBy),
            createdAtIso: sub.submittedAtIso,
            timeLabel: appL10n.notifWaitingApproval,
          ));
        }
      }
      if (isModuleEnabled(OptionalModule.education, AppSpace.family)) {
        for (final r in studyReminders(now)) {
          if (r.id.startsWith('fee_') &&
              (parseDdMmYyyy(r.when)
                      ?.isBefore(DateTime(now.year, now.month, now.day)) ??
                  false)) {
            lateIds.add('live_study_${r.id}');
          }
          addItem(HubNotification(
            id: 'live_study_${r.id}',
            space: AppSpace.family,
            priority: NotificationPriority.p2Reminder,
            category: NotificationCategory.task,
            title: r.title,
            body: r.body,
            createdAtIso: nowIso,
            timeLabel: r.when,
          ));
        }
      }
      if (hasClan) {
        fundNotifications(now).forEach(addItem);
      }
      if (isModuleEnabled(OptionalModule.scholarship, AppSpace.clan)) {
        scholarshipCeremonyNotes(now).forEach(addItem);
      }
      // Scholarship round closing within a week.
      final round = openScholarshipRound;
      final due = round == null ? null : parseDdMmYyyy(round.deadline);
      if (round != null &&
          due != null &&
          isModuleEnabled(OptionalModule.scholarship, AppSpace.clan)) {
        final left =
            due.difference(DateTime(now.year, now.month, now.day)).inDays;
        if (left >= 0 && left <= 7) {
          addItem(HubNotification(
            id: 'live_scholar_round_${round.id}',
            space: AppSpace.clan,
            priority: NotificationPriority.p2Reminder,
            category: NotificationCategory.task,
            title: appL10n.notifScholarRoundClosing(round.schoolYear),
            body: left == 0
                ? appL10n.notifScholarRoundToday(round.deadline)
                : appL10n.notifScholarRoundDays(left, round.deadline),
            createdAtIso: nowIso,
            timeLabel: appL10n.notifDueDate(round.deadline),
          ));
        }
      }

      // 7. Saved / pushed notification history
      for (final saved in _savedNotifications) {
        addItem(saved);
      }

      // Late things first within the same priority.
      bool late(HubNotification n) => lateIds.contains(n.id);
      list.sort((a, b) {
        final byPrio = a.priority.sortWeight.compareTo(b.priority.sortWeight);
        if (byPrio != 0) return byPrio;
        if (a.isRead != b.isRead) return a.isRead ? 1 : -1;
        final la = late(a), lb = late(b);
        if (la != lb) return la ? -1 : 1;
        return b.createdAtIso.compareTo(a.createdAtIso);
      });

      base = List<HubNotification>.unmodifiable(list);
      if (referenceTime == null) {
        _cachedInboxNotifications = base;
        _inboxCacheRevision = _stateRevision;
        _inboxCacheCanAccessVault = PlatformCapabilities.canAccessVault;
        _inboxCacheTimeKey = currentKey;
      }
    }

    return base.where((n) {
      if (spaceFilter != null && n.space != spaceFilter) return false;
      if (unreadOnly && n.isRead) return false;
      if (actionableOnly &&
          n.priority != NotificationPriority.p0Emergency &&
          n.priority != NotificationPriority.p1Action) {
        return false;
      }
      return true;
    }).toList();
  }

  int get unreadNotificationCount =>
      computeInboxNotifications(unreadOnly: true).length;

  int unreadMessagesCount([MessageChannelType? channel]) {
    return _familyMessages.where((m) {
      if (channel != null && m.channel != channel) return false;
      if (!_visibleToActor(m)) return false;
      return !m.isReadBy(actorPersonIdFor(m.channel.space));
    }).length;
  }

  int get totalUnreadInboxCount =>
      unreadNotificationCount + unreadMessagesCount();

  bool get isCurrentlyInQuietHours =>
      _appSettings.quietHoursEnabled &&
      isWithinQuietHours(
        hubNow(),
        _appSettings.quietStart,
        _appSettings.quietEnd,
      );

  /// Dispatches a local OS notification respecting Quiet Hours (P0 Emergency always bypasses).
  Future<bool> dispatchLocalNotification({
    required HubNotification notification,
    DateTime? nowOverride,
  }) async {
    _savedNotifications.insert(0, notification);
    pruneNotifications(nowOverride: nowOverride, commit: false);
    _commit();

    final now = nowOverride ?? hubNow();
    final isEmergency =
        notification.priority == NotificationPriority.p0Emergency;
    final inQuiet = _appSettings.quietHoursEnabled &&
        isWithinQuietHours(now, _appSettings.quietStart, _appSettings.quietEnd);
    if (inQuiet && !isEmergency) {
      return false; // Deferred for Daily Digest / Quiet Hours end
    }

    await alarmService.showInstantNotification(
      id: notification.id.hashCode & 0x7fffffff,
      title: notification.title,
      body: notification.body,
      isEmergency: isEmergency,
      isMessage: notification.category == NotificationCategory.message,
    );
    return true;
  }

  Future<bool> sendTestNotification() async {
    final now = hubNow();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    return dispatchLocalNotification(
      notification: HubNotification(
        id: 'notif_test_${now.millisecondsSinceEpoch}',
        space: _activeSpace,
        priority: NotificationPriority.p1Action,
        category: NotificationCategory.message,
        title: appL10n.notifTestTitle,
        body: appL10n.notifTestBody(
            '$hh:$mm',
            _appSettings.dailyDigestEnabled
                ? _appSettings.dailyDigestTime
                : appL10n.notifDigestOff),
        createdAtIso: now.toIso8601String(),
        timeLabel: appL10n.notifTimeToday('$hh:$mm'),
      ),
    );
  }

  void markNotificationRead(String id) {
    _readNotificationIds.add(id);
    final idx = _savedNotifications.indexWhere((n) => n.id == id);
    if (idx != -1) {
      _savedNotifications[idx] =
          _savedNotifications[idx].copyWith(isRead: true);
    }
    _commit();
  }

  /// Marks a batch (one group or one section) as read with one save.
  void markNotificationsRead(Iterable<String> ids) {
    final set = ids.toSet();
    if (set.isEmpty) return;
    _readNotificationIds.addAll(set);
    for (var i = 0; i < _savedNotifications.length; i++) {
      if (set.contains(_savedNotifications[i].id)) {
        _savedNotifications[i] = _savedNotifications[i].copyWith(isRead: true);
      }
    }
    _commit();
  }

  /// Undo for [markNotificationsRead].
  void markNotificationsUnread(Iterable<String> ids) {
    final set = ids.toSet();
    if (set.isEmpty) return;
    _readNotificationIds.removeAll(set);
    for (var i = 0; i < _savedNotifications.length; i++) {
      if (set.contains(_savedNotifications[i].id)) {
        _savedNotifications[i] = _savedNotifications[i].copyWith(isRead: false);
      }
    }
    _commit();
  }

  void markAllNotificationsRead() {
    for (final n in computeInboxNotifications()) {
      _readNotificationIds.add(n.id);
    }
    for (var i = 0; i < _savedNotifications.length; i++) {
      _savedNotifications[i] = _savedNotifications[i].copyWith(isRead: true);
    }
    _commit();
  }

  void snoozeNotification(String id, Duration duration) {
    _snoozedNotificationUntilIso[id] = hubNow().add(duration).toIso8601String();
    _commit();
  }

  /// Settings switch that turns a kind of reminder off, or null when that
  /// kind cannot be muted from here.
  String? muteLabelFor(NotificationCategory c) => switch (c) {
        NotificationCategory.medicine => appL10n.notifMuteMedicine,
        NotificationCategory.anniversary => appL10n.notifMuteAnniversary,
        NotificationCategory.finance => appL10n.notifMuteFinance,
        NotificationCategory.care => appL10n.notifMuteCare,
        _ => null,
      };

  void muteNotificationCategory(NotificationCategory c, {bool mute = true}) {
    final s0 = _appSettings;
    final next = switch (c) {
      NotificationCategory.medicine => s0.copyWith(notifyMedicine: !mute),
      NotificationCategory.anniversary => s0.copyWith(notifyAnniversary: !mute),
      NotificationCategory.finance =>
        s0.copyWith(notifyBillsAndVehicles: !mute),
      NotificationCategory.care => s0.copyWith(notifyCareCircle: !mute),
      _ => s0,
    };
    updateAppSettings(next);
  }

  /// Messages of a conversation (threads included) containing [query].
  List<FamilyMessage> searchConversation(String key, String query) {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final roots = {for (final r in threadRoots(key)) r.id};
    final list = _familyMessages
        .where((m) =>
            (m.conversationKey == key ||
                (m.threadRootId != null && roots.contains(m.threadRootId))) &&
            _visibleToActor(m) &&
            matchesVietnameseQuery('${m.content} ${m.senderName}', q))
        .toList()
      ..sort((a, b) => b.createdAtIso.compareTo(a.createdAtIso));
    return list;
  }

  static const Duration notificationRetention = Duration(days: 30);
  static const int maxSavedNotifications = 100;
  static const int maxNotificationStateIds = 300;

  /// Tự động dọn rác thông báo:
  /// - Xoá hẳn thông báo lưu đã quá 30 ngày hoặc đã lưu trữ.
  /// - Giữ tối đa [maxSavedNotifications] thông báo lưu mới nhất.
  /// - Dọn lịch hoãn nhắc đã hết hạn và cắt gọn tập ID đọc/ẩn nếu phình lớn.
  /// Trả về tổng số mục đã dọn.
  int pruneNotifications({DateTime? nowOverride, bool commit = true}) {
    final now = nowOverride ?? hubNow();
    final cutoff = now.subtract(notificationRetention);
    var removed = 0;

    final beforeSaved = _savedNotifications.length;
    _savedNotifications.removeWhere((n) {
      if (_archivedNotificationIds.contains(n.id)) return true;
      final created = DateTime.tryParse(n.createdAtIso);
      return created != null && created.isBefore(cutoff);
    });
    if (_savedNotifications.length > maxSavedNotifications) {
      _savedNotifications.sort(
        (a, b) => b.createdAtIso.compareTo(a.createdAtIso),
      );
      _savedNotifications.removeRange(
        maxSavedNotifications,
        _savedNotifications.length,
      );
    }
    removed += beforeSaved - _savedNotifications.length;

    final expiredSnoozeKeys = <String>[];
    _snoozedNotificationUntilIso.forEach((id, iso) {
      final until = DateTime.tryParse(iso);
      if (until == null || !until.isAfter(now)) {
        expiredSnoozeKeys.add(id);
      }
    });
    for (final k in expiredSnoozeKeys) {
      _snoozedNotificationUntilIso.remove(k);
    }
    removed += expiredSnoozeKeys.length;

    void trimIdSet(Set<String> set) {
      if (set.length <= maxNotificationStateIds) return;
      final keep = set.skip(set.length - maxNotificationStateIds).toList();
      removed += set.length - keep.length;
      set
        ..clear()
        ..addAll(keep);
    }

    trimIdSet(_readNotificationIds);
    trimIdSet(_archivedNotificationIds);

    if (removed > 0 && commit) _commit();
    return removed;
  }

  void archiveNotification(String id) {
    final beforeLen = _savedNotifications.length;
    _savedNotifications.removeWhere((n) => n.id == id);
    final wasSaved = _savedNotifications.length < beforeLen;
    _snoozedNotificationUntilIso.remove(id);
    if (wasSaved) {
      // Thông báo lưu tĩnh: xoá hẳn, không để rác trong _archivedNotificationIds.
      _readNotificationIds.remove(id);
    } else {
      // Thông báo động sinh từ lịch/hóa đơn: ghi nhận ẩn để không hiện lại.
      _archivedNotificationIds.add(id);
    }
    pruneNotifications(commit: false);
    _commit();
  }

  /// Chủ động dọn toàn bộ thông báo đã đọc (xoá hẳn thông báo lưu, ẩn thông báo động).
  int clearReadNotifications() {
    final visible = computeInboxNotifications();
    final readIds = <String>{
      for (final n in visible)
        if (n.isRead) n.id,
      for (final n in _savedNotifications)
        if (n.isRead || _readNotificationIds.contains(n.id)) n.id,
    };
    if (readIds.isEmpty) return 0;

    final savedIds = {for (final n in _savedNotifications) n.id};
    _savedNotifications.removeWhere((n) => readIds.contains(n.id));
    for (final id in readIds) {
      _snoozedNotificationUntilIso.remove(id);
      if (savedIds.contains(id)) {
        _readNotificationIds.remove(id);
      } else {
        _archivedNotificationIds.add(id);
      }
    }
    pruneNotifications(commit: false);
    _commit();
    return readIds.length;
  }

  /// Chủ động dọn sạch toàn bộ thông báo đang hiện trong hộp thư.
  int clearAllNotifications() {
    final visible = computeInboxNotifications();
    final savedIds = {for (final n in _savedNotifications) n.id};
    final count = {
      for (final n in visible) n.id,
      ...savedIds,
    }.length;
    if (count == 0) return 0;

    _savedNotifications.clear();
    _snoozedNotificationUntilIso.clear();
    _readNotificationIds.removeAll(savedIds);
    for (final n in visible) {
      if (!savedIds.contains(n.id)) {
        _archivedNotificationIds.add(n.id);
      }
    }
    pruneNotifications(commit: false);
    _commit();
    return count;
  }

  // ---- Structured 3-Channel Messaging ----
  List<FamilyMessage> messagesForChannel(MessageChannelType channel) {
    final list = _familyMessages.where((m) => m.channel == channel).toList();
    list.sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      return b.createdAtIso.compareTo(a.createdAtIso);
    });
    return list;
  }

  bool canPostToChannel(MessageChannelType channel) {
    if (channel == MessageChannelType.clanBroadcast) {
      return canManageMembers(AppSpace.clan);
    }
    return true;
  }

  // ---- Conversations & threads ----
  // Data stays local for now; every message carries its conversation key,
  // thread root and participants so it can be synced as-is later.

  /// The space member (any space) whose person is [personId].
  SpaceMember? spaceMemberForPerson(String personId) {
    for (final space in [AppSpace.family, AppSpace.clan, AppSpace.personal]) {
      for (final m in spaceSettings(space).members) {
        if (m.effectivePersonId == personId || m.id == personId) return m;
      }
    }
    return null;
  }

  /// Display name of a person from members, profiles or the family tree.
  String personDisplayName(String personId, {String? fallback}) {
    final mem = spaceMemberForPerson(personId);
    if (mem != null) return mem.name;
    final person = personForId(personId);
    if (person != null && person.fullName.isNotEmpty) return person.fullName;
    final gm = genealogy.findMember(personId);
    if (gm != null) return gm.name;
    if (personId == currentActorPersonId ||
        personId == actorPersonIdFor(AppSpace.family) ||
        personId == actorPersonIdFor(AppSpace.clan)) {
      return actingDisplayName;
    }
    return fallback ?? appL10n.roleMember;
  }

  /// Every name a person goes by (member names in each space, profile,
  /// family tree) — items store names, so this links them to the person.
  Set<String> _namesOfPerson(String personId) {
    final names = <String>{};
    for (final space in AppSpace.values) {
      for (final m in spaceSettings(space).members) {
        if (m.effectivePersonId == personId || m.id == personId) {
          names.add(m.name.trim().toLowerCase());
        }
      }
    }
    final person = personForId(personId);
    if (person != null && person.fullName.isNotEmpty) {
      names.add(person.fullName.trim().toLowerCase());
    }
    final gm = genealogy.findMember(personId);
    if (gm != null) names.add(gm.name.trim().toLowerCase());
    names.remove('');
    // Items often say "Mẹ Hoa", "Bố Dũng": relation + given name.
    final relation = relativeRelationFor(
      personId,
      fallback: spaceMemberForPerson(personId)?.relation ?? '',
    ).toLowerCase();
    if (relation.isNotEmpty && relation != 'bản thân') {
      for (final n in names.toList()) {
        final given = n.split(' ').last;
        if (given.length > 1) names.add('$relation $given');
      }
    }
    return names;
  }

  /// Whether a picker id (space member id, 'gen_<id>', 'self', person id)
  /// points at [personId].
  bool _idRefersToPerson(String id, String personId) {
    if (id == personId) return true;
    if (id == 'self') {
      return personId == currentActorPersonId ||
          personId == actorPersonIdFor(AppSpace.family) ||
          personId == actorPersonIdFor(AppSpace.clan);
    }
    if (id.startsWith('gen_')) return id.substring(4) == personId;
    return _findSpaceMemberById(id)?.effectivePersonId == personId;
  }

  /// Ids first; the stored name only when the item has no ids.
  bool _itemIsFor(
      List<String> ids, String name, String personId, Set<String> names) {
    if (ids.isNotEmpty) return ids.any((id) => _idRefersToPerson(id, personId));
    return _storedNameIsPerson(name, names);
  }

  bool _storedNameIsPerson(String stored, Set<String> names) {
    final s = stored.trim().toLowerCase();
    if (s.isEmpty) return false;
    return names.any((n) => s == n || s.contains(n));
  }

  /// Person behind a stored name ("Bé Bắp (18T)" → p_bap), if any.
  String? personIdForName(String name) {
    final s = name.trim().toLowerCase();
    if (s.isEmpty) return null;
    for (final space in [AppSpace.family, AppSpace.clan, AppSpace.personal]) {
      for (final m in spaceSettings(space).members) {
        final n = m.name.trim().toLowerCase();
        if (n.isNotEmpty && (s == n || s.contains(n))) {
          return m.effectivePersonId;
        }
      }
    }
    return null;
  }

  List<MedicineDose> medicinesForPerson(String personId) {
    final names = _namesOfPerson(personId);
    return _medicineDoses
        .where((d) => _itemIsFor(d.memberIds, d.memberName, personId, names))
        .toList();
  }

  List<VaccineShot> vaccinesForPerson(String personId) {
    final names = _namesOfPerson(personId);
    return _vaccines
        .where((v) => _itemIsFor(v.memberIds, v.memberName, personId, names))
        .toList();
  }

  List<ExamSchedule> examsForPerson(String personId) {
    final names = _namesOfPerson(personId);
    return _examSchedules
        .where((e) => _itemIsFor(e.memberIds, e.studentName, personId, names))
        .toList();
  }

  List<ScholarshipAward> scholarshipsForPerson(String personId) {
    final names = _namesOfPerson(personId);
    return _scholarshipAwards
        .where((a) => _itemIsFor(a.memberIds, a.studentName, personId, names))
        .toList();
  }

  /// Open tasks assigned to the person (by member id or stored name).
  List<HouseholdTask> openTasksForPerson(String personId) {
    final names = _namesOfPerson(personId);
    final now = hubNow();
    return _tasks.where((t) {
      if (t.isCompletedAt(now)) return false;
      return _itemIsFor(t.assigneeIds, t.assignee, personId, names);
    }).toList();
  }

  String directKeyWith(String peerPersonId) => directConversationKey(
      actorPersonIdFor(MessageChannelType.direct.space), peerPersonId);

  bool _visibleToActor(FamilyMessage m) =>
      m.channel != MessageChannelType.direct ||
      m.participantIds
          .contains(actorPersonIdFor(MessageChannelType.direct.space));

  FamilyMessage? messageById(String id) {
    for (final m in _familyMessages) {
      if (m.id == id) return m;
    }
    return null;
  }

  /// Channel of a conversation key ('familyChat', 'dm:a|b'…).
  MessageChannelType channelForConversation(String key) => key.startsWith('dm:')
      ? MessageChannelType.direct
      : MessageChannelType.values.firstWhere(
          (c) => c.name == key,
          orElse: () => MessageChannelType.familyChat,
        );

  /// The other person of a direct conversation key, or null.
  String? peerOfConversation(String key) {
    if (!key.startsWith('dm:')) return null;
    final ids = key.substring(3).split('|');
    final me = actorPersonIdFor(MessageChannelType.direct.space);
    return ids.firstWhere((id) => id != me, orElse: () => ids.last);
  }

  String conversationTitle(String key) {
    final peer = peerOfConversation(key);
    if (peer != null) return personDisplayName(peer);
    return switch (channelForConversation(key)) {
      MessageChannelType.familyChat => appL10n.msgConversationFamily,
      MessageChannelType.clanBroadcast => appL10n.msgConversationClanBoard,
      MessageChannelType.seniorMailbox => appL10n.msgConversationSeniorMailbox,
      MessageChannelType.direct => appL10n.msgDirect,
    };
  }

  List<FamilyMessage> _messagesInConversation(String key) => _familyMessages
      .where((m) => m.conversationKey == key && _visibleToActor(m))
      .toList();

  /// Thread starters of a conversation, oldest first (chat order).
  List<FamilyMessage> threadRoots(String key) {
    final list =
        _messagesInConversation(key).where((m) => !m.isThreadReply).toList();
    list.sort((a, b) => a.createdAtIso.compareTo(b.createdAtIso));
    return list;
  }

  /// Replies in the thread started by [rootId], oldest first.
  List<FamilyMessage> threadReplies(String rootId) {
    final list =
        _familyMessages.where((m) => m.threadRootId == rootId).toList();
    list.sort((a, b) => a.createdAtIso.compareTo(b.createdAtIso));
    return list;
  }

  List<FamilyMessage> pinnedMessages(String key) =>
      threadRoots(key).where((m) => m.isPinned).toList().reversed.toList();

  int unreadInConversation(String key) {
    final actor = actorPersonIdFor(channelForConversation(key).space);
    return _messagesInConversation(key).where((m) => !m.isReadBy(actor)).length;
  }

  int unreadInThread(String rootId) {
    final root = messageById(rootId);
    final actor = root != null
        ? actorPersonIdFor(root.channel.space)
        : currentActorPersonId;
    return threadReplies(rootId).where((m) => !m.isReadBy(actor)).length;
  }

  /// Conversation list: the family channels, then direct chats; each
  /// group ordered by latest activity.
  List<MessageConversation> messageConversations() {
    MessageConversation build(String key, MessageChannelType ch) {
      final all = _messagesInConversation(key)
        ..sort((a, b) => b.createdAtIso.compareTo(a.createdAtIso));
      return MessageConversation(
        key: key,
        channel: ch,
        title: conversationTitle(key),
        peerPersonId: peerOfConversation(key),
        lastMessage: all.isEmpty ? null : all.first,
        unreadCount: unreadInConversation(key),
      );
    }

    final channels = [
      for (final ch in [
        MessageChannelType.familyChat,
        MessageChannelType.seniorMailbox,
        if (hasClan) MessageChannelType.clanBroadcast,
      ])
        build(ch.name, ch),
    ];
    final dmKeys = <String>{
      for (final m in _familyMessages)
        if (m.channel == MessageChannelType.direct && _visibleToActor(m))
          m.conversationKey,
    };
    final dms = [
      for (final k in dmKeys) build(k, MessageChannelType.direct),
    ]..sort((a, b) => (b.lastMessage?.createdAtIso ?? '')
        .compareTo(a.lastMessage?.createdAtIso ?? ''));
    return [...channels, ...dms];
  }

  /// People the actor can start a direct conversation with.
  List<SpaceMember> directMessageCandidates() {
    final fmSelfPid = (_actingMemberId == null || isAnyCloudBound)
        ? spaceSettings(AppSpace.family)
            .members
            .where((m) => m.id == 'fm_self')
            .firstOrNull
            ?.effectivePersonId
        : null;
    final selfIds = <String>{
      actorPersonIdFor(AppSpace.family),
      actorPersonIdFor(AppSpace.clan),
      currentActorPersonId,
      if (_actingMemberId == null || isAnyCloudBound) ...[
        if (myPersonId.isNotEmpty) myPersonId,
        if (myClanPersonId.isNotEmpty) myClanPersonId,
        if (fmSelfPid != null && fmSelfPid.isNotEmpty) fmSelfPid,
      ],
    }..remove('');
    final seen = <String>{};
    final out = <SpaceMember>[];
    for (final space in [AppSpace.family, AppSpace.clan]) {
      for (final m in spaceSettings(space).members) {
        final pid = m.effectivePersonId;
        if (selfIds.contains(pid) || !seen.add(pid)) continue;
        out.add(m);
      }
    }
    return out;
  }

  /// Only clan admins start posts on the clan board; anyone may reply.
  bool canStartThreadIn(String key) =>
      canPostToChannel(channelForConversation(key));

  void markConversationRead(String key) {
    final actor = actorPersonIdFor(channelForConversation(key).space);
    var changed = false;
    for (var i = 0; i < _familyMessages.length; i++) {
      final m = _familyMessages[i];
      // Replies are read when their thread is opened.
      if (m.conversationKey == key &&
          !m.isThreadReply &&
          _visibleToActor(m) &&
          !m.isReadBy(actor)) {
        _familyMessages[i] =
            m.copyWith(readByPersonIds: [...m.readByPersonIds, actor]);
        changed = true;
      }
    }
    if (changed) _commit();
  }

  void markThreadRead(String rootId) {
    final root = messageById(rootId);
    final actor = root != null
        ? actorPersonIdFor(root.channel.space)
        : currentActorPersonId;
    var changed = false;
    for (var i = 0; i < _familyMessages.length; i++) {
      final m = _familyMessages[i];
      if ((m.id == rootId || m.threadRootId == rootId) && !m.isReadBy(actor)) {
        _familyMessages[i] =
            m.copyWith(readByPersonIds: [...m.readByPersonIds, actor]);
        changed = true;
      }
    }
    if (changed) _commit();
  }

  /// Sends into a conversation key; [threadRootId] posts a reply in that
  /// thread instead of a new message.
  FamilyMessage? sendToConversation(
    String key, {
    required String content,
    String? threadRootId,
    bool pinImmediately = false,
  }) {
    final peer = peerOfConversation(key);
    return sendFamilyMessage(
      channel: channelForConversation(key),
      content: content,
      directPeerId: peer,
      recipientName: peer == null ? null : personDisplayName(peer),
      threadRootId: threadRootId,
      pinImmediately: pinImmediately,
    );
  }

  FamilyMessage? sendFamilyMessage({
    required MessageChannelType channel,
    required String content,
    String? recipientName,
    String? replyToMessageId,
    String? replyPreviewText,
    String? linkedEventId,
    bool pinImmediately = false,
    String? threadRootId,
    String? directPeerId,
  }) {
    final clean = content.trim();
    if (clean.isEmpty) return null;
    final now = hubNow();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final actorId = actorPersonIdFor(channel.space);
    final actorName = actingDisplayName;

    // Smart Expense Hint detection for Family Chat!
    final parsed = channel == MessageChannelType.familyChat
        ? parseQuickExpense(clean)
        : null;

    // Replies always attach to the thread's first message.
    String? rootId = threadRootId;
    if (rootId == null && replyToMessageId != null) {
      final target = messageById(replyToMessageId);
      rootId = target?.threadRootId ?? target?.id;
    } else if (rootId != null) {
      rootId = messageById(rootId)?.threadRootId ?? rootId;
    }
    final participants =
        channel == MessageChannelType.direct && directPeerId != null
            ? ([actorId, directPeerId]..sort())
            : const <String>[];
    if (channel == MessageChannelType.direct &&
        (participants.isEmpty || directPeerId == actorId)) {
      return null;
    }
    // Only the clan board admins start posts there; anyone may reply.
    if (rootId == null && !canPostToChannel(channel)) return null;

    final msg = FamilyMessage(
      id: _newUniqueId('fmsg', _familyMessages.map((m) => m.id)),
      channel: channel,
      threadRootId: rootId,
      participantIds: participants,
      senderPersonId: actorId,
      senderName: actorName,
      recipientName: recipientName ??
          (channel == MessageChannelType.clanBroadcast
              ? 'Toàn thể Đại Tộc'
              : (channel == MessageChannelType.seniorMailbox
                  ? 'Ông Bà'
                  : 'Cả nhà')),
      content: clean,
      createdAtIso: now.toIso8601String(),
      timeLabel: appL10n.notifTimeToday('$hh:$mm'),
      isPinned: pinImmediately,
      readByPersonIds: [actorId],
      replyToMessageId: replyToMessageId,
      replyPreviewText: replyPreviewText,
      linkedEventId: linkedEventId,
      detectedExpenseAmount: parsed != null ? parsed.amount.toDouble() : null,
      detectedExpenseTitle: parsed?.description,
    );
    _familyMessages.insert(0, msg);

    // Keep Senior Mode LoveMessage synced
    if (channel == MessageChannelType.seniorMailbox && rootId == null) {
      _loveMessages.insert(
        0,
        LoveMessage(
          id: msg.id,
          sender: actorName,
          recipient: msg.recipientName,
          message: clean,
          timestampLabel: msg.timeLabel,
        ),
      );
    }
    _commit();
    return msg;
  }

  /// One-tap reply from Senior Mode without typing on tiny keyboards.
  void sendSeniorQuickReply(String replyText) {
    final now = hubNow();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final actorId = actorPersonIdFor(AppSpace.family);
    final senderName = _userProfile.fullName;
    final msg = FamilyMessage(
      id: _newUniqueId('sreply', _familyMessages.map((m) => m.id)),
      channel: MessageChannelType.seniorMailbox,
      senderPersonId: actorId,
      senderName: senderName,
      recipientName: 'Con cháu',
      content: replyText,
      createdAtIso: now.toIso8601String(),
      timeLabel: appL10n.notifTimeToday('$hh:$mm'),
      readByPersonIds: [actorId],
    );
    _familyMessages.insert(0, msg);
    _loveMessages.insert(
      0,
      LoveMessage(
        id: msg.id,
        sender: senderName,
        recipient: 'Con cháu',
        message: replyText,
        timestampLabel: msg.timeLabel,
      ),
    );
    _savedNotifications.insert(
      0,
      HubNotification(
        id: 'notif_senior_reply_${now.microsecondsSinceEpoch}',
        space: AppSpace.family,
        priority: NotificationPriority.p3Social,
        category: NotificationCategory.message,
        title: appL10n.notifQuickReplyFrom(senderName),
        body: replyText,
        createdAtIso: now.toIso8601String(),
        timeLabel: appL10n.notifTimeToday('$hh:$mm'),
        actionType: NotificationActionType.openMessages,
        actionTargetId: 'seniorMailbox',
        actionLabel: appL10n.notifOpenMailbox,
      ),
    );
    _commit();
  }

  void markChannelMessagesRead(MessageChannelType channel) {
    final actor = actorPersonIdFor(channel.space);
    var changed = false;
    for (var i = 0; i < _familyMessages.length; i++) {
      final m = _familyMessages[i];
      if (m.channel == channel && !m.isReadBy(actor)) {
        _familyMessages[i] =
            m.copyWith(readByPersonIds: [...m.readByPersonIds, actor]);
        changed = true;
      }
    }
    if (changed) _commit();
  }

  void togglePinFamilyMessage(String messageId) {
    final idx = _familyMessages.indexWhere((m) => m.id == messageId);
    if (idx == -1) return;
    _familyMessages[idx] =
        _familyMessages[idx].copyWith(isPinned: !_familyMessages[idx].isPinned);
    _commit();
  }

  void toggleReactionOnMessage(String messageId, String emoji) {
    final idx = _familyMessages.indexWhere((m) => m.id == messageId);
    if (idx == -1) return;
    final msg = _familyMessages[idx];
    final actor = actorPersonIdFor(msg.channel.space);
    final nextMap = <String, List<String>>{
      for (final e in msg.reactions.entries) e.key: List<String>.from(e.value),
    };
    final list = nextMap.putIfAbsent(emoji, () => <String>[]);
    if (list.contains(actor)) {
      list.remove(actor);
      if (list.isEmpty) nextMap.remove(emoji);
    } else {
      list.add(actor);
    }
    _familyMessages[idx] = msg.copyWith(reactions: nextMap);
    _commit();
  }

  /// Your own messages; on the clan board the admins may also remove any.
  bool canDeleteMessage(FamilyMessage m) =>
      m.senderPersonId == actorPersonIdFor(m.channel.space) ||
      (m.channel == MessageChannelType.clanBroadcast &&
          canManageMembers(AppSpace.clan));

  /// "Hôm nay, 09:15", "Hôm qua, 20:30", "03/12, 08:00", "03/12/2025":
  /// worked out from when it was sent, so yesterday's message does not
  /// still say "Hôm nay".
  static String messageTimeLabel(FamilyMessage m, {DateTime? now}) {
    final at = DateTime.tryParse(m.createdAtIso);
    if (at == null) return m.timeLabel;
    final t = now ?? hubNow();
    final days = DateTime(t.year, t.month, t.day)
        .difference(DateTime(at.year, at.month, at.day))
        .inDays;
    String two(int x) => x.toString().padLeft(2, '0');
    final hm = '${two(at.hour)}:${two(at.minute)}';
    if (days == 0) return appL10n.notifTimeToday(hm);
    if (days == 1) return appL10n.notifTimeYesterday(hm);
    if (at.year == t.year) return '${two(at.day)}/${two(at.month)}, $hm';
    return '${two(at.day)}/${two(at.month)}/${at.year}';
  }

  /// Deletes a message (only if [canDeleteMessage]); a thread's first
  /// message takes its replies with it.
  bool deleteFamilyMessage(String messageId) {
    final m = messageById(messageId);
    if (m != null && !canDeleteMessage(m)) return false;
    _familyMessages
        .removeWhere((x) => x.id == messageId || x.threadRootId == messageId);
    _loveMessages.removeWhere((x) => x.id == messageId);
    _commit();
    return true;
  }

  bool convertMessageToExpense(String messageId) {
    final idx = _familyMessages.indexWhere((m) => m.id == messageId);
    if (idx == -1) return false;
    final msg = _familyMessages[idx];
    if (msg.convertedToExpense || msg.detectedExpenseAmount == null) {
      return false;
    }
    addExpense(ExpenseRecord(
      id: _newUniqueId('exp_msg', _expenses.map((e) => e.id)),
      title: msg.detectedExpenseTitle ?? msg.content,
      amount: msg.detectedExpenseAmount!.round(),
      category: 'Mua sắm',
      isShared: true,
      date: expenseDateStamp(),
      note: appL10n.msgExpenseNoteAuto(msg.senderName),
      familyId: 'fam-100',
      spaceOwner: msg.channel.space,
    ));
    _familyMessages[idx] = msg.copyWith(convertedToExpense: true);
    _commit();
    return true;
  }

  bool convertMessageToTask(String messageId) {
    final idx = _familyMessages.indexWhere((m) => m.id == messageId);
    if (idx == -1) return false;
    final msg = _familyMessages[idx];
    if (msg.convertedToTask) return false;
    addTask(HouseholdTask(
      id: _newUniqueId('task_msg', _tasks.map((t) => t.id)),
      title: msg.content.length > 72
          ? '${msg.content.substring(0, 72)}...'
          : msg.content,
      assignee: actingDisplayName,
      assigneeIds: [actingMemberForSpace(msg.channel.space)?.id ?? 'self'],
      dueDate: _todayDdMmYyyy(),
      recurrence: 'Một lần',
      category: msg.channel == MessageChannelType.clanBroadcast
          ? 'Việc họ'
          : 'Việc nhà',
      note: appL10n.msgTaskNoteFrom(msg.senderName),
      spaceOwner: msg.channel.space,
    ));
    _familyMessages[idx] = msg.copyWith(convertedToTask: true);
    _commit();
    return true;
  }

  // ---- Event RSVP & Banquet Table Estimator ----
  List<EventRsvp> get allEventRsvps => List.unmodifiable(_eventRsvps);

  List<EventRsvp> rsvpsForEvent(String eventId) =>
      _eventRsvps.where((r) => r.eventId == eventId).toList();

  RsvpSummary rsvpSummaryForEvent(String eventId, {int? seatsPerTable}) =>
      RsvpSummary.fromResponses(
        eventId,
        _eventRsvps,
        seatsPerTable:
            seatsPerTable ?? invitationById(eventId)?.seatsPerTable ?? 6,
      );

  // ---- Invitations (mời dự / ăn cỗ) ----
  List<EventInvitation> get invitations =>
      _invitations.where((i) => !i.cancelled).toList();

  EventInvitation? invitationById(String? id) {
    if (id == null) return null;
    for (final i in _invitations) {
      if (i.id == id) return i;
    }
    return null;
  }

  EventInvitation? invitationForEventKey(String key) {
    for (final i in _invitations) {
      if (i.eventKey == key && !i.cancelled) return i;
    }
    return null;
  }

  /// Key of one calendar occurrence an invitation can attach to.
  String invitationKeyForItem(UnifiedCalendarItem item) {
    if (item.sourceType == CalendarSourceType.event ||
        (item.sourceType == CalendarSourceType.anniversary &&
            item.id.startsWith('u_ev_'))) {
      for (final ev in _customEvents) {
        if (ev.id == item.sourceId) {
          return ev.isLunarYearly ? '${ev.id}@${item.date.year}' : ev.id;
        }
      }
    }
    return item.id;
  }

  /// Clan invitations come from the clan board admins; anyone may invite
  /// the family.
  bool canInviteIn(AppSpace space) =>
      space == AppSpace.clan ? canManageMembers(AppSpace.clan) : true;

  /// People who can be invited from [space] (everyone but the host).
  List<SpaceMember> inviteCandidates(AppSpace space) {
    final me = actorPersonIdFor(space);
    final seen = <String>{};
    return [
      for (final m in spaceSettings(space).members)
        if (m.effectivePersonId != me && seen.add(m.effectivePersonId)) m,
    ];
  }

  bool isInvitationHost(EventInvitation inv) =>
      inv.hostPersonId == actorPersonIdFor(inv.space);

  bool canAnswerInvitation(EventInvitation inv, [DateTime? now]) =>
      !inv.locked && !inv.cancelled && !inv.isPastDeadline(now ?? hubNow());

  /// Invitations I host or am invited to, soonest first.
  List<EventInvitation> invitationsForMe() {
    final list = invitations.where((i) {
      final me = actorPersonIdFor(i.space);
      return i.hostPersonId == me || i.inviteeIds.contains(me);
    }).toList()
      ..sort((a, b) => a.eventDateIso.compareTo(b.eventDateIso));
    return list;
  }

  /// Invitations waiting for my answer.
  List<EventInvitation> pendingInvitationsForMe([DateTime? now]) {
    return invitationsForMe().where((i) {
      final me = actorPersonIdFor(i.space);
      return i.inviteeIds.contains(me) &&
          i.hostPersonId != me &&
          canAnswerInvitation(i, now) &&
          myRsvpForEvent(i.id, space: i.space) == null;
    }).toList();
  }

  List<String> notAnsweredIds(EventInvitation inv) {
    final answered = rsvpsForEvent(inv.id).map((r) => r.personId).toSet();
    return inv.inviteeIds.where((id) => !answered.contains(id)).toList();
  }

  /// "Thứ Năm 03/12/2026 · 25/10 âm"
  static String invitationDateLabel(DateTime d) {
    final lunar =
        VietnameseLunarCalendar.solarToLunar(SolarDate.fromDateTime(d));
    final dd = d.day.toString().padLeft(2, '0');
    final mm = d.month.toString().padLeft(2, '0');
    return appL10n.invitationDateFull(
        weekdayName(d.weekday), '$dd/$mm/${d.year}', lunar.shortLabel);
  }

  /// Sends the invitation: saves it, posts it in the family chat or clan
  /// board (questions go in that message's thread) and notifies.
  EventInvitation createInvitation({
    required String eventKey,
    required String title,
    required DateTime eventDate,
    required AppSpace space,
    required List<String> inviteeIds,
    DateTime? deadline,
    int seatsPerTable = 6,
    InvitationKind? kind,
    String note = '',
  }) {
    final now = hubNow();
    final id = _newUniqueId('inv', _invitations.map((i) => i.id));
    final dateLabel = invitationDateLabel(eventDate);
    final deadlineIso = deadline == null
        ? null
        : DateTime(deadline.year, deadline.month, deadline.day)
            .toIso8601String();
    var inv = EventInvitation(
      id: id,
      eventKey: eventKey,
      title: title.trim(),
      eventDateIso: eventDate.toIso8601String(),
      dateLabel: dateLabel,
      space: space,
      hostPersonId: actorPersonIdFor(space),
      hostName: actingDisplayName,
      inviteeIds: inviteeIds,
      deadlineIso: deadlineIso,
      seatsPerTable: seatsPerTable,
      kind: kind ?? invitationKindFor(title),
      note: note.trim(),
      createdAtIso: now.toIso8601String(),
    );
    final channel = space == AppSpace.clan
        ? MessageChannelType.clanBroadcast
        : MessageChannelType.familyChat;
    final text = StringBuffer(space == AppSpace.clan
        ? appL10n.invitationPostClan(inv.title, dateLabel)
        : appL10n.invitationPostFamily(inv.title, dateLabel));
    if (inv.note.isNotEmpty) text.write(' ${inv.note}');
    if (inv.deadlineLabel.isNotEmpty) {
      text.write(' ${appL10n.invitationPostDeadline(inv.deadlineLabel)}');
    }
    final msg = sendFamilyMessage(
      channel: channel,
      content: text.toString(),
      linkedEventId: id,
    );
    inv = inv.copyWith(messageId: msg?.id);
    _invitations.insert(0, inv);
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    _savedNotifications.insert(
      0,
      HubNotification(
        id: 'notif_inv_$id',
        space: space,
        priority: NotificationPriority.p1Action,
        category: NotificationCategory.message,
        title: appL10n.notifInvitationTitle(inv.hostName, inv.title),
        body: inv.deadlineLabel.isEmpty
            ? dateLabel
            : appL10n.notifInvitationBody(dateLabel, inv.deadlineLabel),
        createdAtIso: now.toIso8601String(),
        timeLabel: appL10n.notifTimeToday('$hh:$mm'),
        actionType: NotificationActionType.openRsvp,
        actionTargetId: id,
        actionLabel: appL10n.msgReply,
      ),
    );
    _commit();
    return inv;
  }

  void updateInvitation(EventInvitation updated) {
    final idx = _invitations.indexWhere((i) => i.id == updated.id);
    if (idx == -1) return;
    _invitations[idx] = updated;
    _commit();
  }

  void setInvitationLocked(String id, bool locked) {
    final inv = invitationById(id);
    if (inv == null) return;
    updateInvitation(inv.copyWith(locked: locked));
  }

  /// Cancels and tells everyone in the invitation's thread; the "Trả lời"
  /// notification goes away.
  void cancelInvitation(String id, {String reason = ''}) {
    final inv = invitationById(id);
    if (inv == null || inv.cancelled) return;
    _savedNotifications.removeWhere((n) => n.id == 'notif_inv_$id');
    final why = reason.trim().isEmpty ? '' : ' ${reason.trim()}';
    final text = '${appL10n.invitationCancelPost(inv.title, inv.dateLabel)}$why';
    if (inv.messageId != null && messageById(inv.messageId!) != null) {
      sendFamilyMessage(
        channel: inv.space == AppSpace.clan
            ? MessageChannelType.clanBroadcast
            : MessageChannelType.familyChat,
        content: text,
        threadRootId: inv.messageId,
      );
    } else {
      sendFamilyMessage(
        channel: inv.space == AppSpace.clan
            ? MessageChannelType.clanBroadcast
            : MessageChannelType.familyChat,
        content: text,
      );
    }
    updateInvitation(inv.copyWith(cancelled: true));
  }

  /// Changing the date or the deadline posts a note in the invitation's
  /// thread so people who already answered see it.
  void updateInvitationWithNotice(EventInvitation updated) {
    final old = invitationById(updated.id);
    updateInvitation(updated);
    if (old == null ||
        old.messageId == null ||
        messageById(old.messageId!) == null) return;
    final changes = <String>[
      if (old.deadlineLabel != updated.deadlineLabel)
        updated.deadlineLabel.isEmpty
            ? appL10n.invitationChangeNoDeadline
            : appL10n.invitationChangeDeadline(updated.deadlineLabel),
      if (old.note != updated.note && updated.note.isNotEmpty) updated.note,
    ];
    if (changes.isEmpty) return;
    sendFamilyMessage(
      channel: old.space == AppSpace.clan
          ? MessageChannelType.clanBroadcast
          : MessageChannelType.familyChat,
      content: appL10n.invitationUpdatePost(updated.title, changes.join('; ')),
      threadRootId: old.messageId,
    );
  }

  /// Private nudge to someone who has not answered yet.
  FamilyMessage? remindInvitee(EventInvitation inv, String personId) {
    return sendToConversation(
      directKeyWith(personId),
      content: inv.deadlineLabel.isEmpty
          ? appL10n.invitationRemindPost(inv.title, inv.dateLabel)
          : appL10n.invitationRemindPostDeadline(
              inv.title, inv.dateLabel, inv.deadlineLabel),
    );
  }

  /// Plain-text summary to send to the kitchen or restaurant.
  String invitationSummaryText(EventInvitation inv) {
    final sum = rsvpSummaryForEvent(inv.id);
    final b = StringBuffer()
      ..writeln(inv.title)
      ..writeln(inv.dateLabel)
      ..writeln(appL10n.invitationSummaryPeople(sum.totalAdults, sum.totalChildren))
      ..writeln(inv.countsTables
          ? appL10n.invitationSummaryTables(
              sum.totalPeople, sum.estimatedTables, inv.seatsPerTable)
          : appL10n.invitationSummaryTotal(sum.totalPeople));
    if (inv.note.isNotEmpty) b.writeln(inv.note);
    return b.toString().trim();
  }

  EventRsvp? myRsvpForEvent(String eventId, {AppSpace? space}) {
    final targetSpace = space ?? invitationById(eventId)?.space ?? _activeSpace;
    final actor = actorPersonIdFor(targetSpace);
    for (final r in _eventRsvps) {
      if (r.eventId == eventId && r.personId == actor) return r;
    }
    return null;
  }

  void submitEventRsvp({
    required String eventId,
    required String eventTitle,
    required AppSpace space,
    required RsvpStatus status,
    int adultsCount = 1,
    int childrenCount = 0,
    String note = '',
  }) {
    final inv = invitationById(eventId);
    if (inv != null && !canAnswerInvitation(inv)) return;
    final actorId = actorPersonIdFor(space);
    final actorName = actingDisplayName;
    final nowIso = hubNow().toIso8601String();
    final idx = _eventRsvps.indexWhere(
      (r) => r.eventId == eventId && r.personId == actorId,
    );
    final record = EventRsvp(
      id: idx != -1
          ? _eventRsvps[idx].id
          : _newUniqueId('rsvp', _eventRsvps.map((r) => r.id)),
      eventId: eventId,
      eventTitle: eventTitle,
      space: space,
      personId: actorId,
      personName: actorName,
      status: status,
      // "Đi" counts at least the person answering.
      adultsCount: status == RsvpStatus.going
          ? (adultsCount < 0 ? 0 : adultsCount) +
              ((adultsCount <= 0 && childrenCount <= 0) ? 1 : 0)
          : 0,
      childrenCount: status == RsvpStatus.going
          ? (childrenCount < 0 ? 0 : childrenCount)
          : 0,
      note: note.trim(),
      updatedAtIso: nowIso,
    );
    if (idx != -1) {
      _eventRsvps[idx] = record;
    } else {
      _eventRsvps.insert(0, record);
    }
    _commit();
  }

  // ==================== MEDICINE & LOCAL ALARMS ====================
  final List<MedicineDose> _medicineDoses = [];

  List<MedicineDose> get medicineDoses => List.unmodifiable(_medicineDoses);
  List<MedicineDose> medicinesForSpace([AppSpace? space]) {
    final target = space ?? _activeSpace;
    return _medicineDoses.where((d) => d.spaceOwner == target).toList();
  }

  DateTime _timeFromLabel(String label) {
    final now = hubNow();
    final parts = label.split(':');
    final h = int.tryParse(parts[0]) ?? 8;
    final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    return DateTime(
        now.year, now.month, now.day, h.clamp(0, 23), m.clamp(0, 59));
  }

  Future<void> _scheduleInitialAlarms() async {
    if (isExploreMode || !_appSettings.notifyMedicine) return;
    for (final dose in List<MedicineDose>.from(_medicineDoses)) {
      if (dose.alarmEnabled) await _rescheduleDose(dose);
    }
  }

  /// Minutes after the dose time before it counts as forgotten.
  static const medMissedAfterMinutes = 60;

  final List<MedTake> _medTakes = [];
  List<MedTake> get medTakes => List.unmodifiable(_medTakes);

  /// Doses due on [day] (inside their course, on their weekday), by time.
  List<MedicineDose> dosesOn(DateTime day, {AppSpace? space}) => _medicineDoses
      .where((d) => (space == null || d.spaceOwner == space) && d.activeOn(day))
      .toList()
    ..sort((a, b) => a.minuteOfDay.compareTo(b.minuteOfDay));

  List<MedicineDose> dosesToday({AppSpace? space, DateTime? now}) =>
      dosesOn(now ?? hubNow(), space: space);

  /// Due today, an hour past their time and not ticked.
  List<MedicineDose> missedDoses({DateTime? now, AppSpace? space}) {
    final t = now ?? hubNow();
    final minute = t.hour * 60 + t.minute;
    return dosesOn(t, space: space)
        .where((d) =>
            !d.takenOnDay(t) && minute >= d.minuteOfDay + medMissedAfterMinutes)
        .toList();
  }

  /// Ticks of a medicine (all its times) in the last [days] days.
  List<MedTake> medLogFor(String groupKey, {int days = 7, DateTime? now}) {
    final t = now ?? hubNow();
    final from = MedicineDose.dayKey(t.subtract(Duration(days: days - 1)));
    return _medTakes
        .where((m) => m.groupKey == groupKey && m.day.compareTo(from) >= 0)
        .toList()
      ..sort((a, b) => b.atIso.compareTo(a.atIso));
  }

  /// Doses of a medicine due over the last [days] days, and how many were
  /// ticked ("6/7 lần").
  ({int due, int taken}) medAdherence(String groupKey,
      {int days = 7, DateTime? now}) {
    final t = now ?? hubNow();
    final doses = _medicineDoses.where((d) => d.groupKey == groupKey).toList();
    var due = 0, taken = 0;
    for (var i = 0; i < days; i++) {
      final day = DateTime(t.year, t.month, t.day).subtract(Duration(days: i));
      final key = MedicineDose.dayKey(day);
      for (final d in doses) {
        if (!d.activeOn(day)) continue;
        if (i == 0 && t.hour * 60 + t.minute < d.minuteOfDay)
          continue; // not yet
        due++;
        if (_medTakes.any((m) => m.alarmId == d.alarmId && m.day == key))
          taken++;
      }
    }
    return (due: due, taken: taken);
  }

  /// One entry per medicine: its doses (one per time), first dose as the
  /// face of the group.
  List<List<MedicineDose>> medicineGroups([AppSpace? space]) {
    final map = <String, List<MedicineDose>>{};
    for (final d in _medicineDoses) {
      if (space != null && d.spaceOwner != space) continue;
      map.putIfAbsent(d.groupKey, () => []).add(d);
    }
    return [
      for (final g in map.values)
        g..sort((a, b) => a.minuteOfDay.compareTo(b.minuteOfDay)),
    ];
  }

  /// What the person using the phone has today, by time: events (theirs
  /// or the family's), visits, shots, tasks given to them. Medicines are
  /// shown on their own.
  List<({String time, String title, String detail, IconData icon})>
      seniorAgendaToday([DateTime? now]) {
    final t = now ?? hubNow();
    final day = SolarDate.fromDateTime(t);
    final me = actingDisplayName.toLowerCase();
    final out = <({String time, String title, String detail, IconData icon})>[];
    bool mine(List<String> names) =>
        names.isEmpty ||
        names.any((n) => n.toLowerCase() == me || n == 'Cả nhà');
    for (final ev in _customEvents) {
      if (ev.spaceOwner == AppSpace.clan ||
          !ev.occursOn(day) ||
          !mine(ev.attendeeNames)) continue;
      out.add((
        time: ev.startTime,
        title: ev.title,
        detail: [
          if (ev.place.isNotEmpty) ev.place,
          if (ev.note.isNotEmpty) ev.note
        ].join(' · '),
        icon: Icons.event_rounded,
      ));
    }
    final key = formatDdMmYyyy(t);
    for (final v in _medicalVisits) {
      if (v.nextVisit == key && v.personName.toLowerCase() == me) {
        out.add((
          time: '',
          title: appL10n.seniorAgendaRecheck,
          detail: v.place,
          icon: Icons.local_hospital_outlined
        ));
      }
    }
    for (final v in _vaccines) {
      if (!v.completed &&
          v.scheduledDate == key &&
          v.memberName.toLowerCase() == me) {
        out.add((
          time: '',
          title: appL10n.seniorAgendaVaccine(v.name),
          detail: v.clinicNote,
          icon: Icons.vaccines_outlined
        ));
      }
    }
    for (final task in todayTasks(now: t)) {
      if (task.isCompletedAt(t) || !isTaskAssignedToActingMember(task))
        continue;
      out.add((
        time: task.dueTime ?? '',
        title: task.title,
        detail: task.note,
        icon: Icons.task_alt_rounded
      ));
    }
    out.sort((a, b) => (a.time.isEmpty ? '99' : a.time)
        .compareTo(b.time.isEmpty ? '99' : b.time));
    return out;
  }

  /// Senior screen: today's doses of the person using the phone, or all
  /// of today's doses when none are theirs.
  List<MedicineDose> seniorDosesToday() {
    final all = dosesToday();
    final me = actingDisplayName.toLowerCase();
    final mine = all
        .where((d) =>
            d.memberName.toLowerCase() == me ||
            d.memberIds.contains(actorPersonIdFor(d.spaceOwner)))
        .toList();
    return mine.isEmpty ? all : mine;
  }

  /// Health editing: anyone above "Cần chăm sóc".
  bool canEditHealth([AppSpace? space]) =>
      currentAccessLevel(space ?? _activeSpace) != SpaceAccessLevel.viewer;

  /// The person being cared for ticks their own doses; family members tick
  /// anyone's.
  bool canMarkDose(MedicineDose d) {
    if (canEditHealth(d.spaceOwner)) return true;
    final me = actingMemberForSpace(d.spaceOwner);
    if (me == null) return false;
    return d.memberIds.contains(me.id) ||
        d.memberIds.contains(me.effectivePersonId) ||
        d.memberName.toLowerCase() == me.name.toLowerCase();
  }

  bool _courseOver(MedicineDose d, DateTime now) {
    final end = parseDdMmYyyy(d.endDate);
    return end != null && DateTime(now.year, now.month, now.day).isAfter(end);
  }

  /// Daily alarm for a dose, or none when off or the course is over.
  Future<void> _rescheduleDose(MedicineDose d) async {
    await alarmService.cancelReminder(d.alarmId);
    if (isExploreMode ||
        !d.alarmEnabled ||
        !_appSettings.notifyMedicine ||
        _courseOver(d, hubNow())) {
      return;
    }
    await alarmService.scheduleMedicineReminder(
      id: d.alarmId,
      title: '${d.title} (${d.memberName})',
      body: '${d.mealTiming} • ${d.dosage}',
      time: _timeFromLabel(d.timeLabel),
    );
  }

  int _nextAlarmId() {
    // Ngẫu nhiên: hai máy cùng tạo liều thì ít khi trùng mã nhắc. Khoảng
    // này không đụng _taskAlarmId (từ 700000000) và _eventAlarmId (800000000).
    final rnd = math.Random();
    int id;
    do {
      id = 1000 + rnd.nextInt(600000000 - 1000);
    } while (_medicineDoses.any((d) => d.alarmId == id));
    return id;
  }

  Future<void> addMedicineDose({
    required String title,
    required String timeLabel,
    required String dosage,
    required String memberName,
    AppSpace? spaceOwner,
    bool alarmEnabled = true,
    String mealTiming = 'Sau ăn',
    List<int> repeatDays = const [],
    List<String> memberIds = const [],
  }) =>
      saveMedicine(
        title: title,
        times: [timeLabel],
        dosage: dosage,
        memberName: memberName,
        memberIds: memberIds,
        spaceOwner: spaceOwner,
        alarmEnabled: alarmEnabled,
        mealTiming: mealTiming,
        repeatDays: repeatDays,
      );

  /// Adds or edits a medicine taken at one or more [times] a day. The old
  /// doses of [groupKey] are replaced; times kept keep their alarm and
  /// today's tick.
  Future<String> saveMedicine({
    String? groupKey,
    required String title,
    required List<String> times,
    required String dosage,
    required String memberName,
    List<String> memberIds = const [],
    AppSpace? spaceOwner,
    bool alarmEnabled = true,
    String mealTiming = 'Sau ăn',
    List<int> repeatDays = const [],
    String startDate = '',
    String endDate = '',
    double pillsPerDose = 1,
  }) async {
    final old = groupKey == null
        ? <MedicineDose>[]
        : _medicineDoses.where((d) => d.groupKey == groupKey).toList();
    final gid = old.isNotEmpty
        ? (old.first.groupId.isNotEmpty
            ? old.first.groupId
            : 'mg_${old.first.alarmId}')
        : 'mg_${hubNow().microsecondsSinceEpoch}';
    final uniqueTimes = {for (final t in times) t.trim()}
        .where((t) => t.isNotEmpty)
        .toList()
      ..sort();
    final kept = <MedicineDose>[];
    for (final t in uniqueTimes) {
      final prev = old.where((d) => d.timeLabel == t).firstOrNull;
      final base = prev ??
          MedicineDose(
            alarmId: _nextAlarmId(),
            title: title,
            timeLabel: t,
            dosage: dosage,
            memberName: memberName,
          );
      final d = base.copyWith(
        title: title.trim(),
        timeLabel: t,
        dosage: dosage.trim(),
        memberName: memberName.trim(),
        memberIds: memberIds,
        spaceOwner: prev?.spaceOwner ?? spaceOwner ?? _activeSpace,
        alarmEnabled: alarmEnabled,
        mealTiming: mealTiming,
        repeatDays: repeatDays,
        groupId: gid,
        startDate: startDate,
        endDate: endDate,
        pillsPerDose: pillsPerDose,
      );
      kept.add(d);
      // Placeholders above take an id the loop must not hand out twice.
      if (prev == null) _medicineDoses.add(d);
    }
    for (final d in old) {
      if (!kept.any((k) => k.alarmId == d.alarmId)) {
        _medicineDoses.removeWhere((x) => x.alarmId == d.alarmId);
        await alarmService.cancelReminder(d.alarmId);
      }
    }
    if (!isExploreMode &&
        alarmEnabled &&
        _appSettings.notifyMedicine &&
        kept.isNotEmpty) {
      await requestNotificationPermissionIfNeeded();
    }
    for (final d in kept) {
      final i = _medicineDoses.indexWhere((x) => x.alarmId == d.alarmId);
      _medicineDoses[i] = d;
      await _rescheduleDose(d);
    }
    // A count kept on an old dose moves to the group.
    if (old.isNotEmpty && medicineStockForGroup(gid) == null) {
      for (final d in old) {
        final st = medicineStockFor(d.alarmId);
        if (st != null) {
          _medicineStocks.removeWhere((x) => x.alarmId == st.alarmId);
          _medicineStocks.add(MedicineStock(
              alarmId: kept.first.alarmId,
              pillsLeft: st.pillsLeft,
              perDay: st.perDay,
              countedAtIso: st.countedAtIso));
          break;
        }
      }
    }
    _commit();
    return gid;
  }

  Future<void> removeMedicine(String groupKey) async {
    final ids = _medicineDoses
        .where((d) => d.groupKey == groupKey)
        .map((d) => d.alarmId)
        .toSet();
    // Xoá hết trong một lần (đồng bộ) rồi mới huỷ nhắc: hoàn tác chụp ảnh
    // ngay sau lệnh xoá, nên mọi liều phải biến mất trước lần await đầu tiên.
    _medicineDoses.removeWhere((d) => ids.contains(d.alarmId));
    _medicineStocks.removeWhere((x) => ids.contains(x.alarmId));
    _commit();
    for (final id in ids) {
      await alarmService.cancelReminder(id);
    }
  }

  Future<void> updateMedicineDose(MedicineDose updated) async {
    final idx = _medicineDoses.indexWhere((d) => d.alarmId == updated.alarmId);
    if (idx == -1) return;
    _medicineDoses[idx] = updated;
    if (!isExploreMode && updated.alarmEnabled && _appSettings.notifyMedicine) {
      await requestNotificationPermissionIfNeeded();
    }
    await _rescheduleDose(updated);
    _commit();
  }

  Future<void> toggleMedicineAlarmEnabled(int alarmId) async {
    final idx = _medicineDoses.indexWhere((d) => d.alarmId == alarmId);
    if (idx == -1) return;
    final current = _medicineDoses[idx];
    // Muting or unmuting a medicine applies to all its times.
    final next = !current.alarmEnabled;
    if (!isExploreMode && next && _appSettings.notifyMedicine) {
      await requestNotificationPermissionIfNeeded();
    }
    for (var i = 0; i < _medicineDoses.length; i++) {
      if (_medicineDoses[i].groupKey == current.groupKey) {
        _medicineDoses[i] = _medicineDoses[i].copyWith(alarmEnabled: next);
        await _rescheduleDose(_medicineDoses[i]);
      }
    }
    _commit();
  }

  Future<void> removeMedicineDose(int alarmId) async {
    _medicineDoses.removeWhere((d) => d.alarmId == alarmId);
    _medicineStocks.removeWhere((x) => x.alarmId == alarmId);
    await alarmService.cancelReminder(alarmId);
    _commit();
  }

  /// Ticks today's dose (logged with who and when) or takes the tick back.
  /// The daily alarm stays: it is for tomorrow too.
  Future<void> toggleMedicineTaken(int alarmId) async {
    final idx = _medicineDoses.indexWhere((d) => d.alarmId == alarmId);
    if (idx == -1) return;
    final current = _medicineDoses[idx];
    if (!canMarkDose(current)) return;
    final now = hubNow();
    final today = MedicineDose.dayKey(now);
    final nextTaken = !current.taken;
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');

    _medicineDoses[idx] = current.copyWith(
      takenOn: nextTaken ? today : '',
      takenAtLabel: nextTaken ? '$hh:$mm' : null,
      clearTakenAt: !nextTaken,
      takenBy: nextTaken ? actingDisplayName : '',
    );
    if (nextTaken) {
      _medTakes.add(MedTake(
        alarmId: alarmId,
        groupKey: current.groupKey,
        day: today,
        atIso: now.toIso8601String(),
        byName: actingDisplayName,
        pills: current.pillsPerDose,
      ));
      // Keep about two months of log.
      final cutoff =
          MedicineDose.dayKey(now.subtract(const Duration(days: 60)));
      _medTakes.removeWhere((m) => m.day.compareTo(cutoff) < 0);
    } else {
      _medTakes.removeWhere((m) => m.alarmId == alarmId && m.day == today);
    }
    _commit();
  }

  // ==================== BẾP NHÀ: MENU, DISHES, SHOPPING ====================
  /// Dishes the family cooks, each with its ingredients.
  final List<KitchenDish> _dishes = [];

  /// Menu by day ('yyyy-mm-dd') then meal ('sang' | 'trua' | 'toi').
  final Map<String, Map<String, List<String>>> _menu = {};

  /// Meals shown in the menu; dinner by default.
  final List<String> _mealSlots = ['toi'];

  final List<ShoppingItem> _shoppingList = [];

  // --- Món của nhà
  List<KitchenDish> get dishes {
    final list = [..._dishes]..sort((a, b) => a.name.compareTo(b.name));
    return list;
  }

  KitchenDish? dishByName(String name) {
    for (final d in _dishes) {
      if (sameShoppingName(d.name, name)) return d;
    }
    return null;
  }

  /// Another dish already has this name.
  bool dishNameTaken(String name, {String? exceptId}) =>
      _dishes.any((d) => d.id != exceptId && sameShoppingName(d.name, name));

  KitchenDish saveDish(KitchenDish d) {
    final i = _dishes.indexWhere((x) => x.id == d.id);
    if (i == -1) {
      _dishes.add(d);
    } else {
      final old = _dishes[i];
      _dishes[i] = d;
      // Renaming a dish renames it in the menu too.
      if (old.name != d.name) {
        for (final day in _menu.values) {
          for (final slot in day.values) {
            for (var k = 0; k < slot.length; k++) {
              if (sameShoppingName(slot[k], old.name)) slot[k] = d.name;
            }
          }
        }
      }
    }
    _commit();
    return d;
  }

  void removeDish(String id) {
    _dishes.removeWhere((d) => d.id == id);
    _commit();
  }

  // --- Thực đơn theo ngày
  List<String> get mealSlots => [
        for (final k in mealSlotKeys)
          if (_mealSlots.contains(k)) k,
      ];

  void setMealSlots(List<String> slots) {
    if (slots.isEmpty) return;
    _mealSlots
      ..clear()
      ..addAll(slots);
    _commit();
  }

  List<String> dishesFor(DateTime day, String slot) =>
      List.unmodifiable(_menu[menuDayKey(day)]?[slot] ?? const <String>[]);

  /// All dishes of a day, every meal.
  List<String> dishesOfDay(DateTime day) => [
        for (final slot in mealSlotKeys) ...dishesFor(day, slot),
      ];

  void setDishes(DateTime day, String slot, List<String> names) {
    final key = menuDayKey(day);
    final clean = <String>[];
    for (final n in names) {
      final t = n.trim();
      if (t.isNotEmpty && !clean.any((c) => sameShoppingName(c, t)))
        clean.add(t);
    }
    final dayMap = _menu.putIfAbsent(key, () => {});
    if (clean.isEmpty) {
      dayMap.remove(slot);
      if (dayMap.isEmpty) _menu.remove(key);
    } else {
      dayMap[slot] = clean;
    }
    // A new dish joins the family dishes so its ingredients can be added.
    for (final n in clean) {
      if (dishByName(n) == null) {
        _dishes.add(KitchenDish(
            id: 'd_${hubNow().microsecondsSinceEpoch}_${_dishes.length}',
            name: n));
      }
    }
    _commit();
  }

  /// Copies last week's menu into the week starting [monday]; days that
  /// already have a menu are kept. Returns how many days were filled.
  int copyLastWeekMenu(DateTime monday) {
    var filled = 0;
    for (var i = 0; i < 7; i++) {
      final day = monday.add(Duration(days: i));
      final from = _menu[menuDayKey(day.subtract(const Duration(days: 7)))];
      final key = menuDayKey(day);
      if (from == null || (_menu[key]?.isNotEmpty ?? false)) continue;
      _menu[key] = {
        for (final e in from.entries) e.key: [...e.value]
      };
      filled++;
    }
    if (filled > 0) _commit();
    return filled;
  }

  /// Dinner of today, from the menu ('' when not planned).
  String get tonightDinner => dishesFor(hubNow(), 'toi').join(', ');

  // --- Kiêng ăn: warnings from dish names and their ingredients
  /// A tag matches whole words only, so "kiêng cá" does not hit "cà
  /// chua" or "canh". Written without accents ("kieng ca") it is matched
  /// without accents.
  List<String> dietConflictsForDishes(List<String> dishNames) {
    final words = <String>[
      for (final n in dishNames) ...[
        n,
        ...?dishByName(n)?.ingredients,
      ],
    ];
    List<String> tokens(String x) => x
        .toLowerCase()
        .split(RegExp(r'[\s,;|()/.\-]+'))
        .where((t) => t.isNotEmpty)
        .toList();
    final exact = tokens(words.join(' | '));
    final plain = [for (final t in exact) normalizeVietnamese(t)];
    bool has(List<String> hay, List<String> needle) {
      for (var i = 0; i + needle.length <= hay.length; i++) {
        var ok = true;
        for (var j = 0; j < needle.length && ok; j++) {
          ok = hay[i + j] == needle[j];
        }
        if (ok) return true;
      }
      return false;
    }

    final out = <String>[];
    for (final e in _dietTags.entries) {
      for (final tag in e.value) {
        final m = RegExp(r'^(?:dị ứng|di ung|kiêng|kieng)\s+(.+)$',
                caseSensitive: false)
            .firstMatch(tag.trim());
        if (m == null) continue;
        final want = tokens(m.group(1)!);
        if (want.isEmpty) continue;
        final noAccent = want.every((w) => normalizeVietnamese(w) == w);
        if (has(noAccent ? plain : exact, want)) {
          out.add('${spaceMemberNameById(e.key)}: $tag');
        }
      }
    }
    return out;
  }

  // --- Đi chợ
  List<ShoppingItem> get shoppingList => List.unmodifiable(_shoppingList);

  List<ShoppingItem> get pendingShopping =>
      _shoppingList.where((s) => !s.bought).toList();

  /// Not-yet-bought items grouped in shop order.
  List<({String category, List<ShoppingItem> items})> get shoppingByCategory {
    final order = [...shoppingCategories.keys, shoppingOtherCategory];
    final out = <({String category, List<ShoppingItem> items})>[];
    for (final c in order) {
      final items = pendingShopping
          .where((s) =>
              (s.category.isEmpty ? shoppingCategoryFor(s.name) : s.category) ==
              c)
          .toList();
      if (items.isNotEmpty) out.add((category: c, items: items));
    }
    return out;
  }

  void toggleShoppingItem(String id) {
    final idx = _shoppingList.indexWhere((s) => s.id == id);
    if (idx != -1) {
      final item = _shoppingList[idx];
      _shoppingList[idx] = item.copyWith(
        bought: !item.bought,
        // Who bought it, so the family sees it (DEC-012).
        boughtBy: !item.bought ? actingDisplayName : null,
        clearBoughtBy: item.bought,
      );
      _commit();
    }
  }

  /// Adds one item; the same name still to buy is merged (quantities
  /// joined). Returns false when it was merged.
  bool _addShopping(String name, {String quantity = '', String note = ''}) {
    final n = name.trim();
    if (n.isEmpty) return false;
    final i = _shoppingList
        .indexWhere((s) => !s.bought && sameShoppingName(s.name, n));
    if (i != -1) {
      final old = _shoppingList[i];
      final q = quantity.trim();
      if (q.isNotEmpty && q != old.quantity) {
        _shoppingList[i] = old.copyWith(
            quantity: old.quantity.isEmpty ? q : '${old.quantity} + $q');
      }
      return false;
    }
    _shoppingList.add(ShoppingItem(
      id: 'sh_${hubNow().microsecondsSinceEpoch}_${_shoppingList.length}',
      name: n[0].toUpperCase() + n.substring(1),
      quantity: quantity.trim(),
      category: shoppingCategoryFor(n),
      addedBy: actingDisplayName,
      note: note.trim(),
    ));
    return true;
  }

  /// "cà chua 1kg, hành, 10 quả trứng": one or many items. Returns how
  /// many new lines were added (the rest merged into existing ones).
  int addShoppingText(String raw) {
    var added = 0;
    for (final p in parseShoppingInput(raw)) {
      if (_addShopping(p.name, quantity: p.quantity)) added++;
    }
    _commit();
    return added;
  }

  void addShoppingItem(String name) => addShoppingText(name);

  void updateShoppingItem(ShoppingItem item) {
    final i = _shoppingList.indexWhere((s) => s.id == item.id);
    if (i == -1) return;
    _shoppingList[i] = item;
    _commit();
  }

  void removeShoppingItem(String id) {
    _shoppingList.removeWhere((s) => s.id == id);
    _commit();
  }

  /// Drops bought items without logging an expense.
  void clearBoughtShopping() {
    _shoppingList.removeWhere((s) => s.bought);
    _commit();
  }

  /// What the dishes of [days] need: ingredients not already on the list,
  /// and dishes that have no ingredients yet.
  ({List<String> toBuy, List<String> alreadyOnList, List<String> dishesWithout})
      shoppingNeedsFor(List<DateTime> days) {
    final toBuy = <String>[];
    final onList = <String>[];
    final without = <String>[];
    for (final d in days) {
      for (final name in dishesOfDay(d)) {
        final dish = dishByName(name);
        if (dish == null || dish.ingredients.isEmpty) {
          if (!without.any((w) => sameShoppingName(w, name))) without.add(name);
          continue;
        }
        for (final ing in dish.ingredients) {
          if (toBuy.any((x) => sameShoppingName(x, ing)) ||
              onList.any((x) => sameShoppingName(x, ing))) {
            continue;
          }
          // Still to buy, or bought and not yet checked out (in hand).
          final pending =
              _shoppingList.any((s) => sameShoppingName(s.name, ing));
          (pending ? onList : toBuy).add(ing);
        }
      }
    }
    return (toBuy: toBuy, alreadyOnList: onList, dishesWithout: without);
  }

  /// Adds the chosen ingredients; returns how many were new.
  int addShoppingFromMenu(List<String> ingredients) {
    var added = 0;
    for (final i in ingredients) {
      if (_addShopping(i, note: appL10n.kitchenShoppingFromMenu)) added++;
    }
    _commit();
    return added;
  }

  /// Bought items, ready to be checked out.
  List<ShoppingItem> get boughtShoppingItems =>
      _shoppingList.where((s) => s.bought).toList();

  /// "Chốt đơn & ghi vào Thu chi" (DEC-012): one expense for everything
  /// bought, then those items leave the list. Null when nothing is bought
  /// or the total is not positive.
  ExpenseRecord? checkoutShopping({required int total, String? note}) {
    final bought = boughtShoppingItems;
    if (bought.isEmpty || total <= 0) return null;
    final names = bought.map((b) => b.name).toList();
    final title = names.length <= 3
        ? appL10n.kitchenShopExpenseTitle(names.join(', '))
        : appL10n.kitchenShopExpenseTitleMore(
            names.take(3).join(', '), names.length - 3);
    final buyers =
        bought.map((b) => b.boughtBy).whereType<String>().toSet().join(', ');
    final now = hubNow();
    final record = ExpenseRecord(
      id: _newUniqueId('exp_shop', _expenses.map((e) => e.id)),
      title: title,
      amount: total,
      category: 'Sinh hoạt',
      isShared: true,
      date:
          '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}',
      note: [
        names.join(', '),
        if (buyers.isNotEmpty) appL10n.kitchenShopExpenseBuyers(buyers),
        if (note != null && note.trim().isNotEmpty) note.trim(),
      ].join('\n'),
      familyId: 'fam-100',
      spaceOwner: AppSpace.family,
    );
    _shoppingList.removeWhere((s) => s.bought);
    addExpense(record);
    return record;
  }

  // ==================== FINANCES & RECURRING BILLS ====================
  final List<ExpenseRecord> _expenses = [];

  final List<RecurringBill> _recurringBills = [];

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

  /// Date stored on new records: dd/mm/yyyy.
  static String expenseDateStamp([DateTime? at]) {
    final d = at ?? hubNow();
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  /// Reads the loose dates on records: 'Hôm nay', 'Hôm qua', 'dd/mm' or
  /// 'dd/mm/yyyy'. A 'dd/mm' later than next month is taken as last year.
  static DateTime parseExpenseDate(String raw, [DateTime? now]) {
    final today = now ?? hubNow();
    final base = DateTime(today.year, today.month, today.day);
    final t = raw.trim().toLowerCase();
    if (t.isEmpty || t == 'hôm nay') return base;
    if (t == 'hôm qua') return base.subtract(const Duration(days: 1));
    final m = RegExp(r'(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?').firstMatch(t);
    if (m == null) return base;
    final day = int.parse(m.group(1)!);
    final month = int.parse(m.group(2)!);
    if (m.group(3) != null) {
      var y = int.parse(m.group(3)!);
      if (y < 100) y += 2000;
      return DateTime(y, month, day);
    }
    final guess = DateTime(today.year, month, day);
    return guess.isAfter(base.add(const Duration(days: 31)))
        ? DateTime(today.year - 1, month, day)
        : guess;
  }

  /// Records of [year]/[month] in a space (DEC-011 month view).
  List<ExpenseRecord> expensesInMonth(int year, int month,
      {AppSpace? space, DateTime? now}) {
    return expensesForSpace(space).where((e) {
      final d = parseExpenseDate(e.date, now);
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
      return t.contains(',') || t.contains('"')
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
        .where((e) => parseExpenseDate(e.date).year == year)
        .toList()
      ..sort((a, b) =>
          parseExpenseDate(a.date).compareTo(parseExpenseDate(b.date)));
    for (final e in list) {
      final d = parseExpenseDate(e.date);
      rows.add([
        expenseDateStamp(d),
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

  /// Per-category monthly budgets, by space (DEC-011).
  final Map<String, Map<String, int>> _categoryBudgets = {};

  Map<String, int> categoryBudgetsFor([AppSpace? space]) => Map.unmodifiable(
      _categoryBudgets[(space ?? _activeSpace).name] ?? const {});

  /// Sets one category's budget; 0 removes it.
  void setCategoryBudget(String category, int amount, {AppSpace? space}) {
    final key = (space ?? _activeSpace).name;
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
    if (idx != -1) {
      _expenses[idx] = updated;
      _commit();
    }
  }

  void removeExpense(String id) {
    _expenses.removeWhere((e) => e.id == id);
    _commit();
  }

  bool promoteExpenseToFamily(String expenseId,
      {String targetFamilyId = 'fam-100'}) {
    final idx = _expenses.indexWhere((e) => e.id == expenseId);
    if (idx == -1 || _expenses[idx].isShared) return false;
    _expenses[idx] = _expenses[idx].promoteToFamily(targetFamilyId);
    _commit();
    return true;
  }

  void addRecurringBill(RecurringBill bill) {
    _recurringBills.add(bill);
    _commit();
  }

  /// Pays this month's bill with the real [amount] (default: the estimate,
  /// or last month's) into Thu chi; tapping again takes it back.
  void toggleRecurringBillPaid(String id, {int? amount, DateTime? now}) {
    final idx = _recurringBills.indexWhere((b) => b.id == id);
    if (idx == -1) return;
    final bill = _recurringBills[idx];
    final at = now ?? hubNow();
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
          category: 'Hóa đơn',
          isShared: bill.spaceOwner == AppSpace.family,
          date: expenseDateStamp(at),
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
      {DateTime? now, int days = 3}) {
    final t = now ?? hubNow();
    final today = DateTime(t.year, t.month, t.day);
    final out = <({RecurringBill bill, int daysLeft})>[];
    for (final b in _recurringBills) {
      if (b.paidIn(t)) continue;
      final due = clampedMonthDay(t.year, t.month, b.dueDayOfMonth);
      final left = due.difference(today).inDays;
      if (left <= days) out.add((bill: b, daysLeft: left));
    }
    out.sort((a, b) => a.daysLeft.compareTo(b.daysLeft));
    return out;
  }

  void updateRecurringBill(RecurringBill b) {
    final i = _recurringBills.indexWhere((x) => x.id == b.id);
    if (i == -1) return;
    _recurringBills[i] = b;
    _commit();
  }

  void removeRecurringBill(String id) {
    _recurringBills.removeWhere((b) => b.id == id);
    _commit();
  }

  static ParsedQuickExpense? parseQuickExpense(String messageText) {
    final trimmed = messageText.trim();
    if (trimmed.isEmpty) return null;

    final amountRegex = RegExp(
      r'(\d+(?:[.,]\d+)?)\s*(k|nghìn|nghin|tr|triệu|trieu|đ|d|vnd)?\b',
      caseSensitive: false,
    );
    final match = amountRegex.firstMatch(trimmed);
    if (match == null) return null;

    final rawNum = double.tryParse(match.group(1)!.replaceAll(',', '.'));
    if (rawNum == null || rawNum <= 0) return null;

    final unit = (match.group(2) ?? '').toLowerCase();
    int amount;
    if (unit == 'k' || unit == 'nghìn' || unit == 'nghin') {
      amount = (rawNum * 1000).round();
    } else if (unit == 'tr' || unit == 'triệu' || unit == 'trieu') {
      amount = (rawNum * 1000000).round();
    } else {
      amount = rawNum.round();
    }

    final familyRegex = RegExp(
      r'\b(quy chung|quỹ chung|gia dinh|gia đình|chung)\b',
      caseSensitive: false,
    );
    final isFamily = familyRegex.hasMatch(trimmed);
    // "hôm qua" / "hôm kia" date the spending back.
    final low = trimmed.toLowerCase();
    final daysAgo =
        low.contains('hôm kia') ? 2 : (low.contains('hôm qua') ? 1 : 0);

    var description = trimmed
        .replaceFirst(match.group(0)!, '')
        .replaceAll(familyRegex, '')
        .replaceAll(RegExp(r'hôm (qua|kia)', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (description.isEmpty) {
      description = appL10n.financeQuickExpenseDefault;
    }

    return ParsedQuickExpense(
      amount: amount,
      description: description,
      isFamily: isFamily,
      daysAgo: daysAgo,
    );
  }

  // ==================== LOANS ====================
  final List<LoanRecord> _loans = [];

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
          date: expenseDateStamp(at),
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
    final today = DateTime(t.year, t.month, t.day);
    final out = <({LoanRecord loan, int daysLeft})>[];
    for (final l in _loans) {
      if (l.isSettled || l.paidIn(t) || l.dueDay <= 0) continue;
      final due = clampedMonthDay(t.year, t.month, l.dueDay);
      final left = due.difference(today).inDays;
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

  // ==================== CARE, ASSETS, GOLDEN BOARD (Đợt 2 nấc 2c) ====================
  final List<MedicalVisit> _medicalVisits = [];
  final List<MedicineStock> _medicineStocks = [];
  final List<VitalReading> _vitals = [];
  final Map<String, List<String>> _dietTags = {};
  final List<ClassSchedule> _classSchedules = [];
  final List<MaintenanceLog> _maintenanceLogs = [];
  final List<HomeAppliance> _appliances = [];
  final List<ScholarshipSubmission> _scholarshipSubmissions = [];

  // --- Sổ khám bệnh
  /// Vaccines due within 3 days or late (not given), follow-up visits
  /// within 3 days.
  List<({String id, AppSpace space, String title, String body, String date})>
      upcomingHealth({DateTime? now, int days = 3}) {
    final t = now ?? hubNow();
    final today = DateTime(t.year, t.month, t.day);
    final out = <({
      String id,
      AppSpace space,
      String title,
      String body,
      String date
    })>[];
    String when(int left) => left < 0
        ? appL10n.healthDueOverdue(-left)
        : (left == 0
            ? appL10n.healthDueToday
            : appL10n.healthDueInDays(left));
    for (final v in _vaccines) {
      final d = parseDdMmYyyy(v.scheduledDate);
      if (v.completed || d == null) continue;
      final left = d.difference(today).inDays;
      if (left > days || left < -30) continue;
      out.add((
        id: 'vac_${v.id}',
        space: v.spaceOwner,
        title: appL10n.healthVaccineReminder(v.name, v.memberName, when(left)),
        body: [v.scheduledDate, if (v.clinicNote.isNotEmpty) v.clinicNote]
            .join(' · '),
        date: v.scheduledDate,
      ));
    }
    for (final v in _medicalVisits) {
      final d = parseDdMmYyyy(v.nextVisit);
      if (d == null) continue;
      final left = d.difference(today).inDays;
      if (left > days || left < 0) continue;
      out.add((
        id: 'revisit_${v.id}',
        space: AppSpace.family,
        title: appL10n.healthRevisitReminder(v.personName, when(left)),
        body: [
          v.nextVisit,
          if (v.place.isNotEmpty) v.place,
          if (v.diagnosis.isNotEmpty) v.diagnosis
        ].join(' · '),
        date: v.nextVisit,
      ));
    }
    return out;
  }

  List<MedicalVisit> get medicalVisits {
    final list = [..._medicalVisits];
    list.sort((a, b) => (parseDdMmYyyy(b.date) ?? DateTime(2000))
        .compareTo(parseDdMmYyyy(a.date) ?? DateTime(2000)));
    return list;
  }

  List<MedicalVisit> medicalVisitsFor(String personId) =>
      medicalVisits.where((v) => v.personId == personId).toList();

  /// Saves a visit; [toFinance] writes its cost to Thu chi ("Y tế") once.
  void saveMedicalVisit(MedicalVisit v, {bool toFinance = false}) {
    final i = _medicalVisits.indexWhere((x) => x.id == v.id);
    final costAdded =
        v.cost > 0 && (i == -1 || _medicalVisits[i].cost != v.cost);
    if (i == -1) {
      _medicalVisits.add(v);
    } else {
      _medicalVisits[i] = v;
    }
    if (toFinance && costAdded) {
      addExpense(ExpenseRecord(
        id: _newUniqueId('exp_visit_${v.id}', _expenses.map((e) => e.id)),
        title: v.diagnosis.isNotEmpty
            ? appL10n.healthVisitExpenseWith(v.personName, v.diagnosis)
            : appL10n.healthVisitExpense(v.personName),
        amount: v.cost,
        category: 'Y tế',
        isShared: true,
        date: v.date,
        spaceOwner: AppSpace.family,
      ));
    }
    _commit();
  }

  /// "Đưa … đi tái khám" as a task on the follow-up day.
  HouseholdTask? addRevisitTask(MedicalVisit v,
      {List<String> assigneeIds = const [], String assignee = ''}) {
    if (parseDdMmYyyy(v.nextVisit) == null) return null;
    final t = HouseholdTask(
      id: _newUniqueId('task_revisit_${v.id}', _tasks.map((t) => t.id)),
      title: v.place.isNotEmpty
          ? appL10n.healthRevisitTaskAt(v.personName, v.place)
          : appL10n.healthRevisitTask(v.personName),
      assignee: assignee.isEmpty ? 'Chưa giao' : assignee,
      assigneeIds: assigneeIds,
      dueDate: v.nextVisit,
      category: 'Việc nhà',
      note: v.diagnosis.isEmpty
          ? appL10n.healthRevisitTaskNote
          : appL10n.healthRevisitTaskNoteWith(v.diagnosis),
      spaceOwner: AppSpace.family,
    );
    addTask(t);
    return t;
  }

  /// Adds the childhood shots for a child born on [birth]. Shots before
  /// today are marked given when [pastGiven].
  int addVaccineSeries({
    required String memberName,
    List<String> memberIds = const [],
    required DateTime birth,
    bool pastGiven = true,
    DateTime? now,
  }) {
    final t = now ?? hubNow();
    final today = DateTime(t.year, t.month, t.day);
    var n = 0;
    final stamp = hubNow().microsecondsSinceEpoch;
    for (final v in childVaccineSchedule) {
      final d = clampedMonthDay(birth.year + (birth.month - 1 + v.months) ~/ 12,
          (birth.month - 1 + v.months) % 12 + 1, birth.day);
      final exists = _vaccines.any((x) =>
          x.name == v.name &&
          (x.memberIds.any(memberIds.contains) || x.memberName == memberName));
      if (exists) continue;
      _vaccines.add(VaccineShot(
        id: 'vac_${stamp}_$n',
        memberName: memberName,
        memberIds: memberIds,
        name: v.name,
        scheduledDate:
            '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}',
        completed: pastGiven && d.isBefore(today),
        spaceOwner: AppSpace.family,
      ));
      n++;
    }
    _commit();
    return n;
  }

  void removeMedicalVisit(String id) {
    _medicalVisits.removeWhere((v) => v.id == id);
    _commit();
  }

  // --- Tồn thuốc
  /// The count of the medicine [alarmId] belongs to (kept on one of its
  /// doses).
  MedicineStock? medicineStockFor(int alarmId) {
    final dose = _medicineDoses.where((d) => d.alarmId == alarmId).firstOrNull;
    if (dose == null) {
      return _medicineStocks.where((st) => st.alarmId == alarmId).firstOrNull;
    }
    return medicineStockForGroup(dose.groupKey);
  }

  MedicineStock? medicineStockForGroup(String groupKey) {
    final ids = _medicineDoses
        .where((d) => d.groupKey == groupKey)
        .map((d) => d.alarmId)
        .toSet();
    return _medicineStocks.where((st) => ids.contains(st.alarmId)).firstOrNull;
  }

  /// Pills a day by the schedule (all times, weekdays averaged).
  double medPerDay(String groupKey) {
    var sum = 0.0;
    for (final d in _medicineDoses.where((d) => d.groupKey == groupKey)) {
      sum +=
          d.pillsPerDose * (d.repeatDays.isEmpty ? 1 : d.repeatDays.length / 7);
    }
    return sum;
  }

  /// Pills left: ticked doses come off at once; days nobody ticked still
  /// count by the schedule, so the warning is never late.
  int medPillsNow(String groupKey, [DateTime? now]) {
    final st = medicineStockForGroup(groupKey);
    if (st == null) return 0;
    final t = now ?? hubNow();
    final planned = st.pillsLeft - st.pillsNow(t);
    final ticked = _medTakes
        .where((m) =>
            m.groupKey == groupKey && m.atIso.compareTo(st.countedAtIso) >= 0)
        .fold<double>(0, (a, m) => a + m.pills);
    final used = ticked > planned ? ticked.round() : planned;
    final left = st.pillsLeft - used;
    return left < 0 ? 0 : left;
  }

  int medDaysLeft(String groupKey, [DateTime? now]) {
    final st = medicineStockForGroup(groupKey);
    if (st == null) return 999;
    final per = st.perDay > 0 ? st.perDay : medPerDay(groupKey);
    if (per <= 0) return 999;
    return (medPillsNow(groupKey, now) / per).floor();
  }

  /// Counts the pills of the medicine [alarmId] belongs to. [perDay] <= 0
  /// takes it from the schedule.
  void setMedicineStock(int alarmId, int pills, double perDay, {DateTime? at}) {
    final dose = _medicineDoses.where((d) => d.alarmId == alarmId).firstOrNull;
    final group = dose?.groupKey;
    final ids = group == null
        ? {alarmId}
        : _medicineDoses
            .where((d) => d.groupKey == group)
            .map((d) => d.alarmId)
            .toSet();
    _medicineStocks.removeWhere((x) => ids.contains(x.alarmId));
    final per = perDay > 0 ? perDay : (group == null ? 0.0 : medPerDay(group));
    if (pills > 0 && per > 0) {
      _medicineStocks.add(MedicineStock(
        alarmId: alarmId,
        pillsLeft: pills,
        perDay: per,
        countedAtIso: (at ?? hubNow()).toIso8601String(),
      ));
    }
    _commit();
  }

  /// Medicines lasting [medicineLowDays] days or fewer (one per medicine).
  List<({MedicineDose dose, int daysLeft})> lowMedicines([DateTime? now]) {
    final at = now ?? hubNow();
    final out = <({MedicineDose dose, int daysLeft})>[];
    for (final g in medicineGroups()) {
      if (medicineStockForGroup(g.first.groupKey) == null) continue;
      final left = medDaysLeft(g.first.groupKey, at);
      if (left <= medicineLowDays) out.add((dose: g.first, daysLeft: left));
    }
    out.sort((a, b) => a.daysLeft.compareTo(b.daysLeft));
    return out;
  }

  // --- Chỉ số sức khoẻ
  List<VitalReading> vitalsFor(String personId, {String? kind}) {
    final list = _vitals
        .where(
            (v) => v.personId == personId && (kind == null || v.kind == kind))
        .toList()
      ..sort((a, b) => b.atIso.compareTo(a.atIso));
    return list;
  }

  /// People with readings, newest first.
  List<({String personId, String personName})> get vitalPeople {
    final seen = <String>{};
    final out = <({String personId, String personName})>[];
    for (final v in [..._vitals]..sort((a, b) => b.atIso.compareTo(a.atIso))) {
      if (seen.add(v.personId))
        out.add((personId: v.personId, personName: v.personName));
    }
    return out;
  }

  String? warningFor(VitalReading r) {
    final same = vitalsFor(r.personId, kind: r.kind);
    final i = same.indexWhere((x) => x.id == r.id);
    final prev = i >= 0 && i + 1 < same.length ? same[i + 1] : null;
    return vitalWarning(r, previous: prev);
  }

  /// Latest reading of each kind that is out of range, within 3 days.
  List<({VitalReading reading, String warning})> vitalAlerts([DateTime? now]) {
    final at = now ?? hubNow();
    final out = <({VitalReading reading, String warning})>[];
    for (final p in vitalPeople) {
      for (final kind in vitalKinds) {
        final list = vitalsFor(p.personId, kind: kind);
        if (list.isEmpty) continue;
        final r = list.first;
        if (at.difference(r.at).inDays > 3) continue;
        final w = warningFor(r);
        if (w != null) out.add((reading: r, warning: w));
      }
    }
    return out;
  }

  /// Records a reading; an out-of-range one is announced to the family.
  VitalReading addVital({
    required String personId,
    required String personName,
    required String kind,
    required double value,
    double? value2,
    String note = '',
    DateTime? at,
  }) {
    final r = VitalReading(
      id: 'vt_${hubNow().microsecondsSinceEpoch}',
      personId: personId,
      personName: personName,
      kind: kind,
      value: value,
      value2: value2,
      atIso: (at ?? hubNow()).toIso8601String(),
      note: note,
    );
    _vitals.add(r);
    final w = warningFor(r);
    if (w != null) {
      _familyMessages.insert(
        0,
        FamilyMessage(
          id: 'fmsg_vital_${r.id}',
          senderPersonId: actorPersonIdFor(AppSpace.family),
          senderName: actingDisplayName,
          content: appL10n.vitalFamilyAlert(
              w, personName, vitalKindLabel(kind).toLowerCase(), r.display),
          createdAtIso: r.atIso,
          timeLabel: appL10n.sosIncomingJustNow,
          channel: MessageChannelType.familyChat,
        ),
      );
    }
    _commit();
    return r;
  }

  void removeVital(String id) {
    _vitals.removeWhere((v) => v.id == id);
    _commit();
  }

  // --- Kiêng ăn / dị ứng
  Map<String, List<String>> get dietTags => {
        for (final e in _dietTags.entries) e.key: List.unmodifiable(e.value),
      };

  void setDietTags(String personId, List<String> tags) {
    final clean = [
      for (final t in tags)
        if (t.trim().isNotEmpty) t.trim()
    ];
    if (clean.isEmpty) {
      _dietTags.remove(personId);
    } else {
      _dietTags[personId] = clean;
    }
    _commit();
  }

  /// "Còn 300 km" / "Còn 5 ngày" / "Đã quá mốc…", whichever is closer.
  static String serviceDueText(MaintenanceLog log, int kmLeft, int? daysLeft) {
    final byKm = log.nextKm > 0;
    if ((byKm && kmLeft <= 0) || (daysLeft != null && daysLeft < 0)) {
      return byKm && kmLeft <= 0
          ? appL10n.serviceOverKm(formatKm(log.nextKm))
          : appL10n.serviceOverDate(log.nextDate);
    }
    if (byKm && daysLeft != null) {
      return appL10n.serviceDueKmOrDate(formatKm(kmLeft), log.nextDate);
    }
    if (byKm) return appL10n.vehicleKmLeft(formatKm(kmLeft));
    if (daysLeft != null) return appL10n.serviceDueDate(log.nextDate);
    return '';
  }

  static String deadlineText(AssetDeadline d) {
    final date = formatDdMmYyyy(d.date);
    if (d.daysLeft < 0) return appL10n.deadlineOverdue(-d.daysLeft, date);
    if (d.daysLeft == 0) return appL10n.deadlineToday(date);
    return appL10n.deadlineInDays(d.daysLeft, date);
  }

  static String formatKm(int km) {
    final d = km.abs().toString();
    final b = StringBuffer();
    for (var i = 0; i < d.length; i++) {
      if (i > 0 && (d.length - i) % 3 == 0) b.write('.');
      b.write(d[i]);
    }
    return '${km < 0 ? '-' : ''}$b';
  }

  String spaceMemberNameById(String id) {
    final m = _findSpaceMemberById(id);
    return m?.name ?? id;
  }

  // --- Lịch học thêm / đưa đón
  List<ClassSchedule> get classSchedules => List.unmodifiable(_classSchedules);

  List<ClassSchedule> classesOn(DateTime d) {
    final list = _classSchedules.where((c) => c.occursOn(d)).toList()
      ..sort((a, b) => a.time.compareTo(b.time));
    return list;
  }

  void saveClassSchedule(ClassSchedule c) {
    final i = _classSchedules.indexWhere((x) => x.id == c.id);
    if (i == -1) {
      _classSchedules.add(c);
    } else {
      _classSchedules[i] = c;
    }
    _commit();
  }

  void removeClassSchedule(String id) {
    _classSchedules.removeWhere((c) => c.id == id);
    _commit();
  }

  // --- Học tập (Gia đình)
  final List<StudentProfile> _studentProfiles = [];
  final List<TermResult> _termResults = [];
  final List<SchoolFee> _schoolFees = [];

  /// Children shown on the study screen: family members who are someone's
  /// child or grandchild, plus anyone with study records.
  List<SpaceMember> get studentMembers {
    final members = spaceSettings(AppSpace.family).members;
    final used = <String>{
      for (final p in _studentProfiles) p.personId,
      for (final c in _classSchedules) c.personId,
      for (final e
          in _examSchedules.where((e) => e.spaceOwner == AppSpace.family))
        ...e.memberIds,
    };
    return members
        .where((m) =>
            used.contains(m.id) ||
            RegExp(r'^(con|cháu|bé)', caseSensitive: false)
                .hasMatch(m.relation.trim()))
        .toList();
  }

  StudentProfile? studentProfileFor(String personId) =>
      _studentProfiles.where((p) => p.personId == personId).firstOrNull;

  void saveStudentProfile(StudentProfile p) {
    _studentProfiles.removeWhere((x) => x.personId == p.personId);
    _studentProfiles.add(p);
    _commit();
  }

  /// Oldest first (for the progress chart).
  List<TermResult> termResultsFor(String personId) =>
      _termResults.where((r) => r.personId == personId).toList()
        ..sort((a, b) => a.sortKey.compareTo(b.sortKey));

  /// False when the child already has a result for that term of that
  /// school year (edit that one instead).
  bool saveTermResult(TermResult r) {
    if (_termResults.any((x) =>
        x.id != r.id &&
        x.personId == r.personId &&
        x.schoolYear == r.schoolYear &&
        x.term == r.term)) {
      return false;
    }
    final i = _termResults.indexWhere((x) => x.id == r.id);
    if (i == -1) {
      _termResults.add(r);
    } else {
      _termResults[i] = r;
    }
    _commit();
    return true;
  }

  void removeTermResult(String id) {
    _termResults.removeWhere((r) => r.id == id);
    _commit();
  }

  /// Unpaid first, soonest due first.
  List<SchoolFee> schoolFeesFor([String? personId]) {
    final list = _schoolFees
        .where((f) => personId == null || f.personId == personId)
        .toList()
      ..sort((a, b) {
        if (a.paid != b.paid) return a.paid ? 1 : -1;
        return (parseDdMmYyyy(a.dueDate) ?? DateTime(2100))
            .compareTo(parseDdMmYyyy(b.dueDate) ?? DateTime(2100));
      });
    return list;
  }

  void saveSchoolFee(SchoolFee f) {
    final i = _schoolFees.indexWhere((x) => x.id == f.id);
    if (i == -1) {
      _schoolFees.add(f);
    } else {
      _schoolFees[i] = f;
    }
    _commit();
  }

  void removeSchoolFee(String id) {
    _schoolFees.removeWhere((f) => f.id == id);
    _commit();
  }

  /// Pays a fee: logged in Thu chi ("Học tập") when [toFinance]; a monthly
  /// or per-term fee moves its due date on instead of being closed.
  void paySchoolFee(String id, {bool toFinance = true}) {
    final i = _schoolFees.indexWhere((f) => f.id == id);
    if (i == -1) return;
    final f = _schoolFees[i];
    if (f.paid) return;
    var expenseId = '';
    if (toFinance && f.amount > 0) {
      final who = spaceMemberNameById(f.personId);
      expenseId = _assetExpense('${f.title}${who.isEmpty ? '' : ' ($who)'}',
              f.amount, AppSpace.family, 'Học tập')
          .id;
    }
    final due = parseDdMmYyyy(f.dueDate) ?? hubNow();
    final paidFee = f.copyWith(
        prevDueDate: f.dueDate,
        lastExpenseId: expenseId,
        lastPaidOn: formatDdMmYyyy(hubNow()));
    _schoolFees[i] = switch (f.repeat) {
      'monthly' => paidFee.copyWith(dueDate: formatDdMmYyyy(addMonths(due, 1))),
      'term' => paidFee.copyWith(dueDate: formatDdMmYyyy(addMonths(due, 5))),
      _ => paidFee.copyWith(paid: true),
    };
    _commit();
  }

  /// Takes back the last "Đã đóng": due date back, Thu chi line removed.
  bool undoSchoolFee(String id) {
    final i = _schoolFees.indexWhere((f) => f.id == id);
    if (i == -1 || _schoolFees[i].prevDueDate.isEmpty) return false;
    final f = _schoolFees[i];
    if (f.lastExpenseId.isNotEmpty)
      _expenses.removeWhere((e) => e.id == f.lastExpenseId);
    _schoolFees[i] = f.copyWith(
        dueDate: f.prevDueDate,
        paid: false,
        prevDueDate: '',
        lastExpenseId: '',
        lastPaidOn: '');
    _commit();
    return true;
  }

  /// School events (họp phụ huynh, nộp giấy tờ, nghỉ học…) from today on.
  List<CustomCalendarEvent> upcomingSchoolEvents([DateTime? now]) {
    final t = now ?? hubNow();
    final today = DateTime(t.year, t.month, t.day);
    return _customEvents
        .where((e) =>
            e.branch == schoolEventBranch &&
            !e.solarDate.toDateTime().isBefore(today))
        .toList()
      ..sort((a, b) =>
          a.solarDate.toDateTime().compareTo(b.solarDate.toDateTime()));
  }

  void saveExamResult(String examId, String result) {
    final i = _examSchedules.indexWhere((e) => e.id == examId);
    if (i == -1) return;
    _examSchedules[i] = _examSchedules[i].copyWith(result: result.trim());
    _commit();
  }

  /// Study reminders: exams within 3 days, school events within 2, fees
  /// due within 5 (or late), and today's pick-ups for whoever drives.
  List<({String id, String title, String body, String when})> studyReminders(
      [DateTime? now]) {
    final t = now ?? hubNow();
    final today = DateTime(t.year, t.month, t.day);
    final out = <({String id, String title, String body, String when})>[];
    String name(String id) => spaceMemberNameById(id);
    String soon(int left) => left == 0
        ? appL10n.commonToday
        : left == 1
            ? appL10n.studyWhenTomorrow
            : appL10n.notifDaysLeft(left);
    for (final e in _examSchedules
        .where((e) => e.spaceOwner == AppSpace.family && e.result.isEmpty)) {
      final d = parseDdMmYyyy(e.examDate);
      if (d == null) continue;
      final left = _calendarDayDiff(today, d);
      if (left < 0 || left > 3) continue;
      out.add((
        id: 'exam_${e.id}',
        title: appL10n.studyExamSoon(soon(left), e.studentName, e.title),
        body: [
          if (e.subject.isNotEmpty) e.subject,
          if (e.time.isNotEmpty) appL10n.studyAtTime(e.time),
          e.examDate
        ].join(' · '),
        when: e.examDate,
      ));
    }
    // Exams just taken (last 7 days) with no mark yet.
    for (final e in _examSchedules
        .where((e) => e.spaceOwner == AppSpace.family && e.result.isEmpty)) {
      final d = parseDdMmYyyy(e.examDate);
      if (d == null) continue;
      final ago = _calendarDayDiff(d, today);
      if (ago < 1 || ago > 7) continue;
      out.add((
        id: 'exam_result_${e.id}',
        title: appL10n.studyRecordMark(e.studentName, e.title),
        body: appL10n.studyRecordMarkBody(e.examDate),
        when: e.examDate,
      ));
    }
    for (final ev in upcomingSchoolEvents(today)) {
      final left = _calendarDayDiff(today, ev.solarDate.toDateTime());
      if (left > 2) continue;
      out.add((
        id: 'school_${ev.id}',
        title: appL10n.studySchoolEventSoon(soon(left), ev.title),
        body: ev.note.isEmpty ? ev.solarDate.formatted : ev.note,
        when: ev.solarDate.formatted,
      ));
    }
    for (final f in _schoolFees.where((f) => !f.paid)) {
      final d = parseDdMmYyyy(f.dueDate);
      if (d == null) continue;
      final left = _calendarDayDiff(today, d);
      if (left > 5) continue;
      out.add((
        id: 'fee_${f.id}',
        title: left < 0
            ? appL10n.studyFeeOverdue(f.title)
            : appL10n.studyFeeSoon(f.title),
        body: appL10n.studyFeeBody(
            name(f.personId), formatVnd(f.amount), f.dueDate),
        when: f.dueDate,
      ));
    }
    final me = spaceMemberForPerson(actorPersonIdFor(AppSpace.family))?.id;
    for (final c in classesOn(today)) {
      if (c.driverId.isEmpty || c.driverId != me) continue;
      out.add((
        id: 'pickup_${c.id}_${today.month}_${today.day}',
        title: appL10n.studyPickupToday(c.personName),
        body:
            '${c.subject}${c.time.isEmpty ? '' : ' ${appL10n.studyAtTime(c.time)}'}${c.place.isEmpty ? '' : ' · ${c.place}'}',
        when: appL10n.commonToday,
      ));
    }
    return out;
  }

  // --- Hạn giấy tờ
  /// Papers expiring within 90 days (or already expired), soonest first.
  /// Things already late, for the "Cần làm ngay" box on Hôm nay:
  /// forgotten doses, overdue tasks, plan steps, bills, installments,
  /// expired papers. [space] null = every space.
  List<({String kind, String id, String title, String detail})> urgentNow(
      {AppSpace? space, DateTime? now}) {
    final t = now ?? hubNow();
    bool inSpace(AppSpace s) => space == null || s == space;
    final out = <({String kind, String id, String title, String detail})>[];
    for (final d in missedDoses(now: t)) {
      if (!inSpace(d.spaceOwner)) continue;
      out.add((
        kind: 'dose',
        id: '${d.alarmId}',
        title: appL10n.urgentDoseTitle(d.memberName, d.title),
        detail: appL10n.urgentDoseDetail(d.timeLabel)
      ));
    }
    for (final task in overdueTasks(now: t)) {
      if (!inSpace(task.spaceOwner)) continue;
      out.add((
        kind: 'task',
        id: task.id,
        title: task.title,
        detail: appL10n.urgentOverdueOn(
            task.dueDate.length >= 5
                ? task.dueDate.substring(0, 5)
                : task.dueDate,
            resolveMemberNames(task.assigneeIds, task.assignee))
      ));
    }
    final today = DateTime(t.year, t.month, t.day);
    for (final (plan, step) in planStepsDue(now: t)) {
      if (!inSpace(plan.spaceOwner)) continue;
      final d = parseDdMmYyyy(step.dueDate)!;
      if (!d.isBefore(today)) continue;
      out.add((
        kind: 'pstep',
        id: plan.id,
        title: step.title,
        detail: appL10n.urgentOverdueOn(step.dueDate.substring(0, 5), plan.title)
      ));
    }
    for (final b in billsDue(now: t, days: -1)) {
      if (!inSpace(b.bill.spaceOwner)) continue;
      out.add((
        kind: 'bill',
        id: b.bill.id,
        title: appL10n.urgentNotPaid(b.bill.title),
        detail: appL10n.notifOverdueDays(-b.daysLeft)
      ));
    }
    if (inSpace(AppSpace.family)) {
      for (final f in _schoolFees.where((f) => !f.paid)) {
        final d = parseDdMmYyyy(f.dueDate);
        if (d == null || !d.isBefore(today)) continue;
        out.add((
          kind: 'fee',
          id: f.id,
          title: appL10n.urgentNotPaid(f.title),
          detail: appL10n.urgentOverdueDaysWho(
              today.difference(d).inDays, spaceMemberNameById(f.personId)),
        ));
      }
    }
    for (final l in loansDue(now: t, days: -1)) {
      if (!inSpace(l.loan.spaceOwner)) continue;
      out.add((
        kind: 'loan',
        id: l.loan.id,
        title: l.loan.isLend
            ? appL10n.urgentLendNotPaid(l.loan.lender)
            : appL10n.urgentLoanNotPaid(l.loan.title),
        detail: appL10n.notifOverdueDays(-l.daysLeft)
      ));
    }
    // Driving with an expired inspection or insurance gets fined.
    for (final d in vehicleDeadlines(now: t)) {
      if (d.daysLeft >= 0 || !inSpace(d.space)) continue;
      out.add((
        kind: 'asset',
        id: d.assetId,
        title: '${d.what}: ${d.assetName}',
        detail: deadlineText(d)
      ));
    }
    if (PlatformCapabilities.canAccessVault) {
      for (final e in expiringDocs(t)) {
        if (e.daysLeft >= 0) continue;
        out.add((
          kind: 'doc',
          id: e.doc.id,
          title: appL10n.urgentDocExpired(e.doc.title),
          detail: appL10n.urgentDocExpiredOn(e.doc.expiryDate)
        ));
      }
    }
    return out;
  }

  List<({VaultDocument doc, int daysLeft})> expiringDocs([DateTime? now]) {
    final at = now ?? hubNow();
    final today = DateTime(at.year, at.month, at.day);
    final out = <({VaultDocument doc, int daysLeft})>[];
    for (final d in _vaultDocs) {
      final exp = parseDdMmYyyy(d.expiryDate);
      if (exp == null) continue;
      final left = _calendarDayDiff(today, exp);
      if (left <= docExpiryRemindDays.first) out.add((doc: d, daysLeft: left));
    }
    out.sort((a, b) => a.daysLeft.compareTo(b.daysLeft));
    return out;
  }

  // --- Bảo dưỡng xe
  VehicleRecord? vehicleById(String id) =>
      _vehicles.where((v) => v.id == id).firstOrNull;

  /// Newest first (by date, then km).
  List<MaintenanceLog> maintenanceFor(String vehicleId) {
    final list =
        _maintenanceLogs.where((m) => m.vehicleId == vehicleId).toList()
          ..sort((a, b) {
            final da = parseDdMmYyyy(a.date) ?? DateTime(2000);
            final db = parseDdMmYyyy(b.date) ?? DateTime(2000);
            final c = db.compareTo(da);
            return c != 0 ? c : b.km.compareTo(a.km);
          });
    return list;
  }

  /// Next service of each kind for a vehicle (latest log of that kind): due
  /// at a km reading or a date, whichever comes first. [kmLeft] is huge when
  /// the service has no km mark; [daysLeft] is null when it has no date.
  List<({MaintenanceLog log, int kmLeft, int? daysLeft})> nextServices(
      String vehicleId,
      {DateTime? now}) {
    final v = vehicleById(vehicleId);
    if (v == null) return const [];
    final today = _dateOnly(now ?? hubNow());
    final seen = <String>{};
    final out = <({MaintenanceLog log, int kmLeft, int? daysLeft})>[];
    for (final m in maintenanceFor(vehicleId)) {
      if (!m.isService || !seen.add(m.kind)) continue;
      final nd = parseDdMmYyyy(m.nextDate);
      if (m.nextKm <= 0 && nd == null) continue;
      out.add((
        log: m,
        kmLeft: m.nextKm > 0 ? m.nextKm - v.odometerKm : 1 << 30,
        daysLeft: nd?.difference(today).inDays,
      ));
    }
    int urgency(({MaintenanceLog log, int kmLeft, int? daysLeft}) n) => [
          n.kmLeft ~/ 30,
          n.daysLeft ?? (1 << 30)
        ].reduce((a, b) => a < b ? a : b);
    out.sort((a, b) => urgency(a).compareTo(urgency(b)));
    return out;
  }

  bool _serviceSoon(({MaintenanceLog log, int kmLeft, int? daysLeft}) n) =>
      n.kmLeft <= maintenanceSoonKm ||
      (n.daysLeft != null && n.daysLeft! <= maintenanceSoonDays);

  List<({VehicleRecord vehicle, MaintenanceLog log, int kmLeft, int? daysLeft})>
      get servicesDue {
    final out = <({
      VehicleRecord vehicle,
      MaintenanceLog log,
      int kmLeft,
      int? daysLeft
    })>[];
    for (final v in _vehicles) {
      for (final n in nextServices(v.id)) {
        if (_serviceSoon(n)) {
          out.add(
              (vehicle: v, log: n.log, kmLeft: n.kmLeft, daysLeft: n.daysLeft));
        }
      }
    }
    return out;
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static int _calendarDayDiff(DateTime from, DateTime to) =>
      DateTime.utc(to.year, to.month, to.day)
          .difference(DateTime.utc(from.year, from.month, from.day))
          .inDays;

  static DateTime addMonths(DateTime d, int months) {
    final y = d.year + (d.month - 1 + months) ~/ 12;
    final m = (d.month - 1 + months) % 12 + 1;
    final last = DateTime(y, m + 1, 0).day;
    return DateTime(y, m, d.day > last ? last : d.day);
  }

  /// Date the battery rent is due this month (or next, once paid).
  DateTime? batteryRentDue(VehicleRecord v, {DateTime? now}) {
    if (!v.rentsBattery) return null;
    final today = _dateOnly(now ?? hubNow());
    final key = '${today.year}-${today.month.toString().padLeft(2, '0')}';
    final day = v.batteryRentDay.clamp(1, 28);
    final thisMonth = DateTime(today.year, today.month, day);
    return v.batteryRentPaidMonth == key ? addMonths(thisMonth, 1) : thisMonth;
  }

  /// Dates coming up for vehicles: inspection, insurance, road fee, battery
  /// warranty (owned) and battery rent. [withinDays] ahead, plus overdue.
  List<AssetDeadline> vehicleDeadlines(
      {DateTime? now, int withinDays = 30, AppSpace? space}) {
    final today = _dateOnly(now ?? hubNow());
    final out = <AssetDeadline>[];
    for (final v in _vehicles) {
      if (space != null && v.spaceOwner != space) continue;
      void add(String kind, String what, DateTime? d,
          {int window = 30, bool keepPast = true}) {
        if (d == null) return;
        final left = _calendarDayDiff(today, d);
        if (left > window || (!keepPast && left < 0)) return;
        out.add(AssetDeadline(
          assetId: v.id,
          assetName: v.name,
          space: v.spaceOwner,
          kind: kind,
          what: what,
          date: d,
          daysLeft: left,
          isVehicle: true,
        ));
      }

      final k = v.kindInfo;
      if (k.isCar) {
        add('inspection', appL10n.vehicleInspection,
            parseDdMmYyyy(v.inspectionDue), window: withinDays);
        add('roadFee', appL10n.vehicleRoadFee, parseDdMmYyyy(v.roadFeeDue),
            window: withinDays);
      }
      add('insurance', appL10n.vehicleInsurance,
          parseDdMmYyyy(v.insuranceDue), window: withinDays);
      if (k.electric && !v.rentsBattery) {
        add('batteryWarranty', appL10n.vehicleBatteryWarranty,
            parseDdMmYyyy(v.batteryWarrantyUntil),
            window: withinDays, keepPast: false);
      }
      add('batteryRent', appL10n.vehicleBatteryRentDue,
          batteryRentDue(v, now: today), window: 5);
    }
    out.sort((a, b) => a.daysLeft.compareTo(b.daysLeft));
    return out;
  }

  ExpenseRecord _assetExpense(
      String title, int cost, AppSpace space, String category) {
    final e = ExpenseRecord(
      id: _newUniqueId('exp', _expenses.map((e) => e.id)),
      title: title,
      amount: cost,
      category: category,
      isShared: space == AppSpace.family,
      date: expenseDateStamp(),
      familyId: space == AppSpace.family ? 'fam-100' : null,
      spaceOwner: space == AppSpace.clan ? AppSpace.family : space,
    );
    _expenses.insert(0, e);
    return e;
  }

  /// Logs a service (or a repair, charging…); the vehicle's ODO follows
  /// when the reading is higher. The next one is set from the vehicle
  /// kind's interval (km and months) unless given. [toFinance] also puts
  /// the cost in Thu chi under "Xe cộ".
  MaintenanceLog addMaintenance({
    required String vehicleId,
    required String kind,
    required int km,
    int? nextKm,
    String? nextDate,
    int cost = 0,
    String note = '',
    DateTime? at,
    bool toFinance = false,
    String prevValue = '',
  }) {
    final v = vehicleById(vehicleId);
    final day = at ?? hubNow();
    final exp = (toFinance && cost > 0 && v != null)
        ? _assetExpense(
            '$kind: ${v.name}', cost, v.spaceOwner, vehicleExpenseCategory)
        : null;
    final gap = v?.kindInfo.services[kind] ??
        (maintenanceKinds[kind] == null
            ? null
            : (km: maintenanceKinds[kind]!, months: 0));
    final log = MaintenanceLog(
      id: 'mt_${hubNow().microsecondsSinceEpoch}',
      vehicleId: vehicleId,
      kind: kind,
      km: km,
      nextKm:
          nextKm ?? ((gap == null || gap.km == 0 || km <= 0) ? 0 : km + gap.km),
      nextDate: nextDate ??
          ((gap == null || gap.months == 0)
              ? ''
              : formatDdMmYyyy(addMonths(day, gap.months))),
      date: formatDdMmYyyy(day),
      cost: cost,
      note: note,
      expenseId: exp?.id,
      prevValue: prevValue,
    );
    _maintenanceLogs.add(log);
    final i = _vehicles.indexWhere((v) => v.id == vehicleId);
    if (i != -1 && km > _vehicles[i].odometerKm) {
      _vehicles[i] = _vehicles[i].copyWith(odometerKm: km);
    }
    _commit();
    return log;
  }

  /// Logs an inspection (đăng kiểm) and sets the next due date.
  void recordInspection(String vehicleId,
      {required DateTime nextDue,
      int cost = 0,
      bool toFinance = false,
      DateTime? at}) {
    final v = vehicleById(vehicleId);
    if (v == null) return;
    addMaintenance(
      vehicleId: vehicleId,
      kind: 'Đăng kiểm',
      km: v.odometerKm,
      nextKm: 0,
      nextDate: '',
      cost: cost,
      at: at,
      note: appL10n.vehicleInspectionNewDue(formatDdMmYyyy(nextDue)),
      toFinance: toFinance,
      prevValue: v.inspectionDue.isEmpty ? '-' : v.inspectionDue,
    );
    final i = _vehicles.indexWhere((x) => x.id == vehicleId);
    _vehicles[i] = _vehicles[i].copyWith(
        inspectionDue: formatDdMmYyyy(nextDue), inspectionBooked: false);
    _commit();
  }

  /// Marks the battery rent paid for the month it is due (this month, or
  /// next month once this one is paid); returns that month as "m/yyyy".
  String? payBatteryRent(String vehicleId,
      {bool toFinance = true, DateTime? now}) {
    final v = vehicleById(vehicleId);
    if (v == null || !v.rentsBattery) return null;
    final due = batteryRentDue(v, now: now)!;
    addMaintenance(
      vehicleId: vehicleId,
      kind: 'Thuê pin',
      km: v.odometerKm,
      nextKm: 0,
      nextDate: '',
      cost: v.batteryRent,
      at: now,
      note: appL10n.financeMonthYear('${due.month}', due.year),
      toFinance: toFinance,
      prevValue: v.batteryRentPaidMonth.isEmpty ? '-' : v.batteryRentPaidMonth,
    );
    final i = _vehicles.indexWhere((x) => x.id == vehicleId);
    _vehicles[i] = _vehicles[i].copyWith(
        batteryRentPaidMonth:
            '${due.year}-${due.month.toString().padLeft(2, '0')}');
    _commit();
    return '${due.month}/${due.year}';
  }

  /// Everything logged for the vehicle this year (services, inspection,
  /// charging, rent, repairs).
  int vehicleCostThisYear(String vehicleId, {DateTime? now}) {
    final y = (now ?? hubNow()).year;
    return _maintenanceLogs
        .where(
            (m) => m.vehicleId == vehicleId && parseDdMmYyyy(m.date)?.year == y)
        .fold(0, (a, m) => a + m.cost);
  }

  /// Deletes a log and what it wrote: its Thu chi entry and, for the
  /// latest inspection or battery rent, the due date / paid month it set.
  void removeMaintenance(String id) {
    final m = _maintenanceLogs.where((x) => x.id == id).firstOrNull;
    if (m == null) return;
    final latestOfKind =
        maintenanceFor(m.vehicleId).where((x) => x.kind == m.kind).firstOrNull;
    _maintenanceLogs.remove(m);
    if (m.expenseId != null) _expenses.removeWhere((e) => e.id == m.expenseId);
    final i = _vehicles.indexWhere((v) => v.id == m.vehicleId);
    if (i != -1 && latestOfKind?.id == m.id && m.prevValue.isNotEmpty) {
      if (m.kind == 'Đăng kiểm') {
        _vehicles[i] = _vehicles[i]
            .copyWith(inspectionDue: m.prevValue == '-' ? '' : m.prevValue);
      } else if (m.kind == 'Thuê pin') {
        _vehicles[i] = _vehicles[i].copyWith(
            batteryRentPaidMonth: m.prevValue == '-' ? '' : m.prevValue);
      }
    }
    _commit();
  }

  /// Highest km written in the vehicle's log (0 when none).
  int maxLoggedKm(String vehicleId) => _maintenanceLogs
      .where((m) => m.vehicleId == vehicleId)
      .fold(0, (a, m) => m.km > a ? m.km : a);

  /// A reason to double-check a km reading before saving it, or null:
  /// lower than one already logged, or far above the dashboard ODO
  /// (usually an extra zero).
  String? odometerCheck(String vehicleId, int km) {
    final v = vehicleById(vehicleId);
    if (v == null || km <= 0) return null;
    final logged = maxLoggedKm(vehicleId);
    if (km < logged) {
      return appL10n.vehicleOdoBelowLog(formatKm(logged), formatKm(km));
    }
    if (v.odometerKm > 0 && km > v.odometerKm + 20000) {
      return appL10n.vehicleOdoJump(
          formatKm(v.odometerKm), formatKm(km - v.odometerKm));
    }
    return null;
  }

  /// Updates the ODO only (e.g. read off the dashboard).
  void setOdometer(String vehicleId, int km) {
    final i = _vehicles.indexWhere((v) => v.id == vehicleId);
    if (i == -1) return;
    _vehicles[i] = _vehicles[i].copyWith(odometerKm: km);
    _commit();
  }

  /// Records the battery health read off the car or the service.
  void setBatteryHealth(String vehicleId, int percent, {DateTime? at}) {
    final i = _vehicles.indexWhere((v) => v.id == vehicleId);
    if (i == -1) return;
    _vehicles[i] = _vehicles[i].copyWith(
        batteryHealth: percent.clamp(0, 100),
        batteryCheckedDate: formatDdMmYyyy(at ?? hubNow()));
    _commit();
  }

  // --- Gia dụng & thợ
  List<HomeAppliance> get appliances => List.unmodifiable(_appliances);
  HomeAppliance? applianceById(String id) =>
      _appliances.where((a) => a.id == id).firstOrNull;

  void saveAppliance(HomeAppliance a) {
    final i = _appliances.indexWhere((x) => x.id == a.id);
    if (i == -1) {
      _appliances.add(a);
    } else {
      _appliances[i] = a;
    }
    _commit();
  }

  void removeAppliance(String id) {
    _appliances.removeWhere((a) => a.id == id);
    _applianceRepairs.removeWhere((r) => r.applianceId == id);
    _commit();
  }

  final List<ApplianceRepair> _applianceRepairs = [];

  /// Newest first.
  List<ApplianceRepair> repairsFor(String applianceId) =>
      _applianceRepairs.where((r) => r.applianceId == applianceId).toList()
        ..sort((a, b) => (parseDdMmYyyy(b.date) ?? DateTime(2000))
            .compareTo(parseDdMmYyyy(a.date) ?? DateTime(2000)));

  ApplianceRepair addApplianceRepair({
    required String applianceId,
    required String issue,
    String repairer = '',
    int cost = 0,
    String note = '',
    DateTime? at,
    bool isCare = false,
    bool toFinance = false,
  }) {
    final a = applianceById(applianceId);
    final exp = (toFinance && cost > 0 && a != null)
        ? _assetExpense(
            isCare
                ? appL10n.applianceCareExpense(issue, a.name)
                : appL10n.applianceRepairExpense(issue, a.name),
            cost,
            AppSpace.family,
            'Hóa đơn') // l10n-ignore: saved category
        : null;
    final r = ApplianceRepair(
      id: 'rp_${hubNow().microsecondsSinceEpoch}',
      applianceId: applianceId,
      date: formatDdMmYyyy(at ?? hubNow()),
      issue: issue,
      repairer: repairer,
      cost: cost,
      note: note,
      isCare: isCare,
      expenseId: exp?.id,
      prevValue: a?.lastCareDate ?? '',
    );
    _applianceRepairs.add(r);
    if (isCare && a != null) {
      // A care written late (older date) does not move the date back.
      final last = parseDdMmYyyy(a.lastCareDate);
      final d = parseDdMmYyyy(r.date);
      if (last == null || (d != null && d.isAfter(last))) {
        final i = _appliances.indexWhere((x) => x.id == applianceId);
        _appliances[i] = a.copyWith(lastCareDate: r.date);
      }
    }
    _commit();
    return r;
  }

  /// Deletes a repair or care and its Thu chi entry; a care puts the
  /// appliance's last care date back to the one before it.
  void removeApplianceRepair(String id) {
    final r = _applianceRepairs.where((x) => x.id == id).firstOrNull;
    if (r == null) return;
    _applianceRepairs.remove(r);
    if (r.expenseId != null) _expenses.removeWhere((e) => e.id == r.expenseId);
    final i = _appliances.indexWhere((x) => x.id == r.applianceId);
    if (r.isCare && i != -1 && _appliances[i].lastCareDate == r.date) {
      DateTime? best = parseDdMmYyyy(r.prevValue);
      var bestText = r.prevValue;
      for (final o in _applianceRepairs
          .where((x) => x.applianceId == r.applianceId && x.isCare)) {
        final d = parseDdMmYyyy(o.date);
        if (d != null && (best == null || d.isAfter(best))) {
          best = d;
          bestText = o.date;
        }
      }
      _appliances[i] = _appliances[i].copyWith(lastCareDate: bestText);
    }
    _commit();
  }

  /// When the periodic care is next due (from the last one, else the
  /// purchase date); null when the appliance has none.
  DateTime? nextCareDate(HomeAppliance a) {
    if (a.careEveryMonths <= 0) return null;
    final base = parseDdMmYyyy(a.lastCareDate) ?? parseDdMmYyyy(a.boughtDate);
    if (base == null) return null;
    return addMonths(base, a.careEveryMonths);
  }

  int applianceCostTotal(String applianceId) =>
      repairsFor(applianceId).fold(0, (a, r) => a + r.cost);

  /// Warranty ending soon and periodic care coming due (or overdue).
  List<AssetDeadline> applianceDeadlines({DateTime? now, int withinDays = 30}) {
    final today = _dateOnly(now ?? hubNow());
    final out = <AssetDeadline>[];
    for (final a in _appliances) {
      final w = parseDdMmYyyy(a.warrantyUntil);
      if (w != null) {
        final left = _calendarDayDiff(today, w);
        if (left >= 0 && left <= withinDays) {
          out.add(AssetDeadline(
              assetId: a.id,
              assetName: a.name,
              space: AppSpace.family,
              kind: 'warranty',
              what: appL10n.applianceWarrantyEnded,
              date: w,
              daysLeft: left,
              isVehicle: false));
        }
      }
      final c = nextCareDate(a);
      if (c != null) {
        final left = _calendarDayDiff(today, c);
        if (left <= 7) {
          out.add(AssetDeadline(
              assetId: a.id,
              assetName: a.name,
              space: AppSpace.family,
              kind: 'care',
              what: a.careTask.isEmpty ? appL10n.applianceDefaultCare : a.careTask,
              date: c,
              daysLeft: left,
              isVehicle: false));
        }
      }
    }
    out.sort((a, b) => a.daysLeft.compareTo(b.daysLeft));
    return out;
  }

  // --- Sổ Vàng Khuyến Học
  final List<ScholarshipRound> _scholarshipRounds = [];

  /// Newest school year first.
  List<ScholarshipRound> get scholarshipRounds => [..._scholarshipRounds]
    ..sort((a, b) => b.schoolYear.compareTo(a.schoolYear));

  ScholarshipRound? get openScholarshipRound =>
      scholarshipRounds.where((r) => !r.closed).firstOrNull;

  ScholarshipRound? scholarshipRoundById(String id) =>
      _scholarshipRounds.where((r) => r.id == id).firstOrNull;

  /// The round of an award: by id, else by school year (older saves).
  ScholarshipRound? roundOfAward(ScholarshipAward a) =>
      scholarshipRoundById(a.roundId) ??
      _scholarshipRounds.where((r) => r.schoolYear == a.schoolYear).firstOrNull;

  List<ScholarshipAward> awardsInRound(String roundId) => _scholarshipAwards
      .where((a) =>
          a.spaceOwner == AppSpace.clan && roundOfAward(a)?.id == roundId)
      .toList();

  /// Awards matching no round (school years without one).
  List<ScholarshipAward> get awardsWithoutRound => _scholarshipAwards
      .where((a) => a.spaceOwner == AppSpace.clan && roundOfAward(a) == null)
      .toList();

  ({int awarded, int waiting, int count}) scholarshipTotals(String roundId) {
    var awarded = 0, waiting = 0;
    final list = awardsInRound(roundId);
    for (final a in list) {
      if (a.claimed) {
        awarded += a.rewardAmount;
      } else {
        waiting += a.rewardAmount;
      }
    }
    return (awarded: awarded, waiting: waiting, count: list.length);
  }

  bool saveScholarshipRound(ScholarshipRound r) {
    if (!canReviewScholarship) return false;
    final round = r.id.isEmpty
        ? ScholarshipRound.fromJson({
            ...r.toJson(),
            'id': _newUniqueId('sr', _scholarshipRounds.map((x) => x.id)),
          })
        : r;
    final i = _scholarshipRounds.indexWhere((x) => x.id == round.id);
    if (i == -1) {
      _scholarshipRounds.add(round);
    } else {
      _scholarshipRounds[i] = round;
    }
    // Hồ sơ nộp trước khi có đợt (bản cũ cho nộp khi chưa mở đợt): còn chờ
    // và cùng năm học thì gắn vào đợt vừa mở để ban thấy trong đợt.
    if (!round.closed) {
      for (var k = 0; k < _scholarshipSubmissions.length; k++) {
        final sub = _scholarshipSubmissions[k];
        if (sub.roundId.isEmpty &&
            sub.status == 'pending' &&
            sub.schoolYear == round.schoolYear) {
          _scholarshipSubmissions[k] = sub.copyWith(roundId: round.id);
        }
      }
    }
    _commit();
    return true;
  }

  List<ScholarshipSubmission> get scholarshipSubmissions {
    final list = [..._scholarshipSubmissions]
      ..sort((a, b) => b.submittedAtIso.compareTo(a.submittedAtIso));
    return list;
  }

  List<ScholarshipSubmission> get pendingScholarships =>
      scholarshipSubmissions.where((s) => s.status == 'pending').toList();

  /// What the acting person sent (to follow and resubmit).
  List<ScholarshipSubmission> get myScholarshipSubmissions {
    final actor = actorPersonIdFor(AppSpace.clan);
    return scholarshipSubmissions
        .where((s) => s.submittedById.isNotEmpty
            ? s.submittedById == actor
            : s.submittedBy == actingDisplayName)
        .toList();
  }

  /// The scholarship board: clan admins and editors.
  bool get canReviewScholarship => hasClanDuty(ClanDuty.scholarship);

  /// Mở sẵn một đợt nhận hồ sơ (không cần quyền ban) cho test.
  @visibleForTesting
  void openScholarshipRoundForTest({String schoolYear = '2026-2027'}) {
    _scholarshipRounds.add(ScholarshipRound(
      id: _newUniqueId('sr', _scholarshipRounds.map((x) => x.id)),
      schoolYear: schoolYear,
    ));
    _commit();
  }

  /// Thêm thẳng một hồ sơ (dữ liệu bản cũ chưa gắn đợt) cho test.
  @visibleForTesting
  void addScholarshipSubmissionForTest(ScholarshipSubmission sub) {
    _scholarshipSubmissions.add(sub);
    _commit();
  }

  /// Vì sao chưa nộp thành tích được lúc này: chưa mở đợt, hoặc đợt đã hết
  /// hạn nộp. Null khi đang nhận hồ sơ.
  String? scholarshipSubmitClosedReason({DateTime? now}) {
    final round = openScholarshipRound;
    if (round == null) return appL10n.scholarNoRoundThisYear;
    final d = now ?? hubNow();
    final due = parseDdMmYyyy(round.deadline);
    if (due != null && DateTime(d.year, d.month, d.day).isAfter(due)) {
      return appL10n.scholarRoundClosed(round.schoolYear, round.deadline);
    }
    return null;
  }

  /// Why a submission cannot be sent now, or null when it can: the open
  /// round's deadline has passed, or the same person already has this
  /// achievement waiting or approved in the round.
  String? scholarshipBlockReason({
    required String studentName,
    String personId = '',
    String category = '',
    DateTime? now,
  }) {
    if (studentName.trim().isEmpty) return appL10n.scholarPickPerson;
    // Chỉ nhận hồ sơ khi có đợt đang mở và còn hạn.
    final closed = scholarshipSubmitClosedReason(now: now);
    if (closed != null) return closed;
    final round = openScholarshipRound!;
    final year = round.schoolYear;
    final same = _scholarshipSubmissions.any((x) =>
        x.status != 'rejected' &&
        (personId.isNotEmpty
            ? x.personId == personId
            : x.studentName == studentName.trim()) &&
        x.category == category &&
        (x.roundId == round.id ||
            (x.roundId.isEmpty && x.schoolYear == year)));
    if (same)
      return appL10n.scholarAlreadySubmitted(studentName.trim());
    return null;
  }

  String nextScholarshipSubmissionId() {
    final uid = _authAccount.cloudUid?.trim() ?? '';
    final prefix = (isClanCloudBound && uid.isNotEmpty) ? 'sub_$uid' : 'ss';
    return _newUniqueId(prefix, _scholarshipSubmissions.map((s) => s.id));
  }

  /// Null when [scholarshipBlockReason] says no.
  ScholarshipSubmission? submitScholarship({
    String? id,
    required String studentName,
    String personId = '',
    required String achievement,
    String schoolYear = '',
    String category = '',
    String? photoPath,
  }) {
    if (scholarshipBlockReason(
            studentName: studentName, personId: personId, category: category) !=
        null) {
      return null;
    }
    final round = openScholarshipRound;
    final sub = ScholarshipSubmission(
      id: (id != null && id.isNotEmpty) ? id : nextScholarshipSubmissionId(),
      studentName: studentName.trim(),
      personId: personId,
      achievement: achievement.trim(),
      schoolYear: schoolYear.trim().isNotEmpty
          ? normalizeSchoolYear(schoolYear)
          : (round?.schoolYear ?? schoolYearOf(hubNow())),
      photoPath: photoPath,
      submittedBy: actingDisplayName,
      submittedById: actorPersonIdFor(AppSpace.clan),
      submittedAtIso: hubNow().toIso8601String(),
      category: category,
      roundId: round?.id ?? '',
    );
    _scholarshipSubmissions.add(sub);
    _commit();
    return sub;
  }

  /// A returned submission, fixed and sent again by whoever sent it.
  bool resubmitScholarship(String id,
      {required String achievement,
      required String category,
      String? photoPath}) {
    final i = _scholarshipSubmissions.indexWhere((x) => x.id == id);
    if (i == -1) return false;
    final sub = _scholarshipSubmissions[i];
    if (sub.status != 'rejected' ||
        !myScholarshipSubmissions.any((x) => x.id == id)) {
      return false;
    }
    // The round has been closed: too late to send again.
    if (scholarshipRoundById(sub.roundId)?.closed ?? false) return false;
    _scholarshipSubmissions[i] = sub.copyWith(
      achievement: achievement.trim(),
      category: category,
      photoPath: photoPath,
      clearPhoto: photoPath == null,
      status: 'pending',
      reviewNote: '',
      submittedAtIso: hubNow().toIso8601String(),
    );
    _commit();
    return true;
  }

  /// Thay mọi tham chiếu ảnh [oldRef] sang [newRef] trên các bản ghi hiện có
  /// (vd sau khi bản ghi cục bộ được gắn vào gia đình/dòng họ và tải lên Storage).
  /// Truyền [onlySpace] để cô lập trong đúng không gian (Gia đình hoặc Dòng họ).
  bool replaceMediaRef(
    String oldRef,
    String newRef, {
    AppSpace? onlySpace,
    String? onlyCollection,
    String? onlyRecordId,
  }) {
    if (oldRef.isEmpty || oldRef == newRef) return false;
    var changed = false;
    final includeFamily = onlySpace == null || onlySpace == AppSpace.family;
    final includeClan = onlySpace == null || onlySpace == AppSpace.clan;
    bool matchesCollection(String name) =>
        onlyCollection == null || onlyCollection == name;
    bool matchesRecord(String id) => onlyRecordId == null || onlyRecordId == id;

    final isClanGenealogyRef = !isStorageRef(newRef) ||
        extractStoragePath(newRef).contains('/media/genealogy/');
    final allowProfileAndPersons = matchesCollection('persons') &&
        (onlySpace == null ||
            (onlySpace == AppSpace.family && !_isClanStorageRef(newRef)) ||
            (onlySpace == AppSpace.clan &&
                !isCloudBound &&
                !_isFamilyStorageRef(newRef) &&
                isClanGenealogyRef));

    if (allowProfileAndPersons &&
        matchesRecord(myPersonId) &&
        _userProfile.avatarPath == oldRef) {
      _userProfile = _userProfile.copyWith(avatarPath: newRef);
      changed = true;
    }

    if (allowProfileAndPersons) {
      for (final entry in _persons.entries.toList()) {
        if (matchesRecord(entry.key) && entry.value.avatarPath == oldRef) {
          _persons[entry.key] = entry.value.copyWith(avatarPath: newRef);
          changed = true;
        }
      }
    }

    if (matchesCollection('persons')) {
      for (var i = 0; i < _spaceInstances.length; i++) {
        final inst = _spaceInstances[i];
        if (onlySpace != null && inst.type != onlySpace) continue;
        if (inst.type == AppSpace.clan &&
            onlySpace == AppSpace.clan &&
            !isClanGenealogyRef) {
          continue;
        }
        var instChanged = false;
        final updatedMembers = inst.settings.members.map((m) {
          if (!matchesRecord(m.effectivePersonId) || m.avatarPath != oldRef) {
            return m;
          }
          instChanged = true;
          return m.copyWith(avatarPath: newRef);
        }).toList();
        if (instChanged) {
          final nextSettings = inst.settings.copyWith(members: updatedMembers);
          _spaceInstances[i] = inst.copyWith(settings: nextSettings);
          if (_activeSpaceInstanceIds[inst.type] == inst.id) {
            _spaceSettings[inst.type] = nextSettings;
          }
          changed = true;
        }
      }

      for (final sp in AppSpace.values) {
        if (onlySpace != null && sp != onlySpace) continue;
        if (sp == AppSpace.clan &&
            onlySpace == AppSpace.clan &&
            !isClanGenealogyRef) {
          continue;
        }
        final cfg = _spaceSettings[sp];
        if (cfg == null) continue;
        var cfgChanged = false;
        final updatedMembers = cfg.members.map((m) {
          if (!matchesRecord(m.effectivePersonId) || m.avatarPath != oldRef) {
            return m;
          }
          cfgChanged = true;
          return m.copyWith(avatarPath: newRef);
        }).toList();
        if (cfgChanged) {
          _spaceSettings[sp] = cfg.copyWith(members: updatedMembers);
          changed = true;
        }
      }
    }

    if (includeClan &&
        matchesCollection('genealogy') &&
        (onlySpace == null || isClanGenealogyRef)) {
      final snap = genealogy.takeSnapshot();
      var genChanged = false;
      final nextMembers = <ClanMember>[];
      for (final m in snap.members) {
        if (!matchesRecord(m.id)) {
          nextMembers.add(m);
          continue;
        }
        final hitPortrait = m.portraitPath == oldRef;
        final hitBurial = m.burialPhotoPath == oldRef;
        if (hitPortrait || hitBurial) {
          genChanged = true;
          nextMembers.add(
            m.copyWith(
              portraitPath: hitPortrait ? newRef : null,
              burialPhotoPath: hitBurial ? newRef : null,
            ),
          );
        } else {
          nextMembers.add(m);
        }
      }
      if (genChanged) {
        _suppressGenealogyListener = true;
        try {
          genealogy.restoreSnapshot((
            egoMemberId: snap.egoMemberId,
            members: nextMembers,
            edges: snap.edges,
            history: snap.history,
          ));
        } finally {
          _suppressGenealogyListener = false;
        }
        changed = true;
      }
    }

    if (matchesCollection('heritageArticles')) {
      for (var i = 0; i < _heritageArticles.length; i++) {
        final a = _heritageArticles[i];
        if (onlySpace != null && a.spaceOwner != onlySpace) continue;
        if (!matchesRecord(a.id)) continue;
        final hitSingle = a.imagePath == oldRef;
        final hitList = a.imagePaths.contains(oldRef);
        if (hitSingle || hitList) {
          _heritageArticles[i] = a.copyWith(
            imagePath: hitSingle ? newRef : a.imagePath,
            imagePaths: hitList
                ? [for (final p in a.imagePaths) p == oldRef ? newRef : p]
                : a.imagePaths,
          );
          changed = true;
        }
      }
    }

    if (includeFamily && matchesCollection('appliances')) {
      for (var i = 0; i < _appliances.length; i++) {
        final a = _appliances[i];
        if (!matchesRecord(a.id)) continue;
        if (a.photos.contains(oldRef)) {
          _appliances[i] = a.copyWith(
            photos: [for (final p in a.photos) p == oldRef ? newRef : p],
          );
          changed = true;
        }
      }
    }

    if (includeFamily && matchesCollection('medicalVisits')) {
      for (var i = 0; i < _medicalVisits.length; i++) {
        final v = _medicalVisits[i];
        if (!matchesRecord(v.id)) continue;
        if (v.prescriptionPhoto == oldRef) {
          _medicalVisits[i] = MedicalVisit(
            id: v.id,
            personId: v.personId,
            personName: v.personName,
            date: v.date,
            place: v.place,
            diagnosis: v.diagnosis,
            note: v.note,
            prescriptionPhoto: newRef,
            nextVisit: v.nextVisit,
            cost: v.cost,
          );
          changed = true;
        }
      }
    }

    if (includeFamily && matchesCollection('termResults')) {
      for (var i = 0; i < _termResults.length; i++) {
        final r = _termResults[i];
        if (!matchesRecord(r.id)) continue;
        if (r.photoPath == oldRef) {
          _termResults[i] = TermResult(
            id: r.id,
            personId: r.personId,
            schoolYear: r.schoolYear,
            term: r.term,
            average: r.average,
            rating: r.rating,
            note: r.note,
            photoPath: newRef,
          );
          changed = true;
        }
      }
    }

    if (includeClan && matchesCollection('scholarshipSubmissions')) {
      for (var i = 0; i < _scholarshipSubmissions.length; i++) {
        final s = _scholarshipSubmissions[i];
        if (!matchesRecord(s.id)) continue;
        if (s.photoPath == oldRef) {
          _scholarshipSubmissions[i] = s.copyWith(photoPath: newRef);
          changed = true;
        }
      }
    }

    if (includeClan && matchesCollection('scholarshipAwards')) {
      for (var i = 0; i < _scholarshipAwards.length; i++) {
        final a = _scholarshipAwards[i];
        if (!matchesRecord(a.id)) continue;
        if (a.photoPath == oldRef) {
          _scholarshipAwards[i] = a.copyWith(photoPath: newRef);
          changed = true;
        }
      }
    }

    if (includeClan && matchesCollection('fundEntries')) {
      for (var i = 0; i < _fundEntries.length; i++) {
        final e = _fundEntries[i];
        if (!matchesRecord(e.id)) continue;
        if (e.receiptPath == oldRef) {
          _fundEntries[i] = FundEntry(
            id: e.id,
            campaignId: e.campaignId,
            kind: e.kind,
            personName: e.personName,
            personId: e.personId,
            amount: e.amount,
            units: e.units,
            note: e.note,
            atIso: e.atIso,
            confirmed: e.confirmed,
            confirmedBy: e.confirmedBy,
            voidOf: e.voidOf,
            receiptPath: newRef,
            recordedBy: e.recordedBy,
          );
          changed = true;
        }
      }
    }

    if (changed) {
      _commit();
    }
    return changed;
  }

  Future<void>? _promotingLocalMedia;
  bool _promoteLocalMediaAgain = false;
  CloudMediaService? _pendingPromoteMedia;

  /// Nâng cấp các tham chiếu ảnh cục bộ (`local_media:...` hoặc ref `families/`
  /// tạm trên cây họ trước khi gắn họ) sang `storage:...` thuộc không gian đích
  /// bằng [CloudMediaService.copyOrReuploadRef] + [replaceMediaRef].
  /// Tuần tự hoá các lần gọi chồng chéo để tránh sao chép/tải lên trùng lặp.
  Future<void> promoteLocalMediaForBoundSpaces(CloudMediaService media) async {
    if (isExploreMode) return;
    final inFlight = _promotingLocalMedia;
    if (inFlight != null) {
      _promoteLocalMediaAgain = true;
      _pendingPromoteMedia = media;
      await inFlight;
      return;
    }
    final completer = Completer<void>();
    _promotingLocalMedia = completer.future;
    var currentMedia = media;
    try {
      do {
        _promoteLocalMediaAgain = false;
        _pendingPromoteMedia = null;
        await _runPromoteLocalMediaForBoundSpaces(currentMedia);
        if (_pendingPromoteMedia != null) {
          currentMedia = _pendingPromoteMedia!;
        }
      } while (_promoteLocalMediaAgain && !isExploreMode);
      completer.complete();
    } catch (e, st) {
      completer.completeError(e, st);
      rethrow;
    } finally {
      if (identical(_promotingLocalMedia, completer.future)) {
        _promotingLocalMedia = null;
      }
    }
  }

  Future<void> _runPromoteLocalMediaForBoundSpaces(
    CloudMediaService media,
  ) async {
    if (isExploreMode) return;
    final famId = isCloudBound ? cloudFamilyId : null;
    final cid = isClanCloudBound ? cloudClanId : null;

    // 1. Ảnh đại diện của chính mình (Gia đình và/hoặc Dòng họ).
    final selfAvatar = _userProfile.avatarPath;
    final clanPid = myClanPersonId;
    if (selfAvatar != null && isLocalCacheRef(selfAvatar)) {
      if (famId != null && famId.isNotEmpty && !isSeniorAccount) {
        try {
          final famRef = await media.copyOrReuploadRef(
            selfAvatar,
            targetSpaceScope: 'family',
            targetSpaceId: famId,
            targetCategory: 'avatars',
            targetRecordId: myPersonId.isNotEmpty ? myPersonId : 'self',
            fieldName: 'avatarPath',
            isExploreMode: isExploreMode,
          );
          if (famRef != selfAvatar) {
            if (_userProfile.avatarPath == selfAvatar) {
              _userProfile = _userProfile.copyWith(avatarPath: famRef);
            }
            if (myPersonId.isNotEmpty) {
              syncPersonFields(
                personId: myPersonId,
                avatarPath: famRef,
                syncGenealogy: false,
              );
            }
            _commit();
          }
        } catch (_) {}
      }
      if (cid != null &&
          cid.isNotEmpty &&
          clanPid.isNotEmpty &&
          !clanRole.isViewer) {
        try {
          final clanRef = await media.copyOrReuploadRef(
            selfAvatar,
            targetSpaceScope: 'clan',
            targetSpaceId: cid,
            targetCategory: 'genealogy',
            targetRecordId: clanPid,
            fieldName: 'portraitPath',
            isExploreMode: isExploreMode,
          );
          if (clanRef != selfAvatar && !_isFamilyStorageRef(clanRef)) {
            if (famId == null || famId.isEmpty) {
              if (_userProfile.avatarPath == selfAvatar) {
                _userProfile = _userProfile.copyWith(avatarPath: clanRef);
              }
            }
            _setClanAvatarLocal(
              clanPid,
              clanRef,
              updatePersonIfNoFamily: famId == null || famId.isEmpty,
            );
            _commit();
          }
        } catch (_) {}
      }
    } else if (selfAvatar != null &&
        _isFamilyStorageRef(selfAvatar) &&
        cid != null &&
        cid.isNotEmpty &&
        clanPid.isNotEmpty &&
        !clanRole.isViewer) {
      final gm = genealogy.findMember(clanPid);
      if (gm != null &&
          (gm.portraitPath == null ||
              gm.portraitPath!.isEmpty ||
              _isFamilyStorageRef(gm.portraitPath))) {
        await _copyProfileAvatarToClan(
          sourceRef: selfAvatar,
          clanId: cid,
          clanPersonId: clanPid,
          media: media,
        );
      }
    }

    // 2. Các bản ghi Gia đình (chỉ thay trong phạm vi Gia đình và đúng bản ghi).
    if (famId != null && famId.isNotEmpty && !isSeniorAccount) {
      for (final entry in _persons.entries.toList()) {
        final av = entry.value.avatarPath;
        if (av != null && isLocalCacheRef(av)) {
          try {
            final ref = await media.copyOrReuploadRef(
              av,
              targetSpaceScope: 'family',
              targetSpaceId: famId,
              targetCategory: 'avatars',
              targetRecordId: entry.key,
              fieldName: 'avatarPath',
              isExploreMode: isExploreMode,
            );
            replaceMediaRef(
              av,
              ref,
              onlySpace: AppSpace.family,
              onlyCollection: 'persons',
              onlyRecordId: entry.key,
            );
          } catch (_) {}
        }
      }
      for (final a in List<HeritageArticle>.from(_heritageArticles)) {
        if (a.spaceOwner != AppSpace.family) continue;
        final refs = <String>{
          ...a.imagePaths,
          if (a.imagePath != null) a.imagePath!,
        };
        for (final pth in refs) {
          if (!isLocalCacheRef(pth)) continue;
          try {
            final ref = await media.copyOrReuploadRef(
              pth,
              targetSpaceScope: 'family',
              targetSpaceId: famId,
              targetCategory: 'heritage',
              targetRecordId: a.id,
              fieldName: 'imagePaths',
              isExploreMode: isExploreMode,
            );
            replaceMediaRef(
              pth,
              ref,
              onlySpace: AppSpace.family,
              onlyCollection: 'heritageArticles',
              onlyRecordId: a.id,
            );
          } catch (_) {}
        }
      }
      for (final a in List<HomeAppliance>.from(_appliances)) {
        for (final pth in a.photos) {
          if (!isLocalCacheRef(pth)) continue;
          try {
            final ref = await media.copyOrReuploadRef(
              pth,
              targetSpaceScope: 'family',
              targetSpaceId: famId,
              targetCategory: 'appliances',
              targetRecordId: a.id,
              fieldName: 'photos',
              isExploreMode: isExploreMode,
            );
            replaceMediaRef(
              pth,
              ref,
              onlySpace: AppSpace.family,
              onlyCollection: 'appliances',
              onlyRecordId: a.id,
            );
          } catch (_) {}
        }
      }
      for (final v in List<MedicalVisit>.from(_medicalVisits)) {
        final pth = v.prescriptionPhoto;
        if (pth == null || !isLocalCacheRef(pth)) continue;
        try {
          final ref = await media.copyOrReuploadRef(
            pth,
            targetSpaceScope: 'family',
            targetSpaceId: famId,
            targetCategory: 'medical',
            targetRecordId: v.id,
            fieldName: 'prescriptionPhoto',
            isExploreMode: isExploreMode,
          );
          replaceMediaRef(
            pth,
            ref,
            onlySpace: AppSpace.family,
            onlyCollection: 'medicalVisits',
            onlyRecordId: v.id,
          );
        } catch (_) {}
      }
      for (final r in List<TermResult>.from(_termResults)) {
        final pth = r.photoPath;
        if (pth == null || !isLocalCacheRef(pth)) continue;
        try {
          final ref = await media.copyOrReuploadRef(
            pth,
            targetSpaceScope: 'family',
            targetSpaceId: famId,
            targetCategory: 'education',
            targetRecordId: r.id,
            fieldName: 'photoPath',
            isExploreMode: isExploreMode,
          );
          replaceMediaRef(
            pth,
            ref,
            onlySpace: AppSpace.family,
            onlyCollection: 'termResults',
            onlyRecordId: r.id,
          );
        } catch (_) {}
      }
    }

    // 3. Các bản ghi Dòng họ (chỉ thay trong phạm vi Dòng họ và đúng bản ghi).
    if (cid != null && cid.isNotEmpty) {
      final clanSide = spaceSettings(AppSpace.clan).clanSide;
      for (final m in List<ClanMember>.from(genealogy.members)) {
        if (!isClanSide(m.side, clanSide)) continue;
        if (!canEditTreePerson(m.id) && !canSelfEditTreePerson(m.id)) continue;
        final pRef = m.portraitPath;
        if (pRef != null &&
            (isLocalCacheRef(pRef) || _isFamilyStorageRef(pRef))) {
          try {
            final ref = await media.copyOrReuploadRef(
              pRef,
              targetSpaceScope: 'clan',
              targetSpaceId: cid,
              targetCategory: 'genealogy',
              targetRecordId: m.id,
              fieldName: 'portraitPath',
              isExploreMode: isExploreMode,
            );
            if (!_isFamilyStorageRef(ref)) {
              _setClanAvatarLocal(m.id, ref);
              _commit();
            }
          } catch (_) {}
        }
        final bRef = m.burialPhotoPath;
        if (bRef != null &&
            (isLocalCacheRef(bRef) || _isFamilyStorageRef(bRef))) {
          try {
            final ref = await media.copyOrReuploadRef(
              bRef,
              targetSpaceScope: 'clan',
              targetSpaceId: cid,
              targetCategory: 'genealogy',
              targetRecordId: m.id,
              fieldName: 'burialPhotoPath',
              isExploreMode: isExploreMode,
            );
            final cur = genealogy.findMember(m.id);
            if (cur != null && cur.burialPhotoPath == bRef && ref != bRef) {
              _suppressGenealogyListener = true;
              try {
                genealogy.updateMember(cur.copyWith(burialPhotoPath: ref));
              } finally {
                _suppressGenealogyListener = false;
              }
              _commit();
            }
          } catch (_) {}
        }
      }
      if (canEditHeritage(AppSpace.clan)) {
        for (final a in List<HeritageArticle>.from(_heritageArticles)) {
          if (a.spaceOwner != AppSpace.clan) continue;
          final refs = <String>{
            ...a.imagePaths,
            if (a.imagePath != null) a.imagePath!,
          };
          for (final pth in refs) {
            if (!isLocalCacheRef(pth)) continue;
            try {
              final ref = await media.copyOrReuploadRef(
                pth,
                targetSpaceScope: 'clan',
                targetSpaceId: cid,
                targetCategory: 'heritage',
                targetRecordId: a.id,
                fieldName: 'imagePaths',
                isExploreMode: isExploreMode,
              );
              replaceMediaRef(
                pth,
                ref,
                onlySpace: AppSpace.clan,
                onlyCollection: 'heritageArticles',
                onlyRecordId: a.id,
              );
            } catch (_) {}
          }
        }
      }
      for (final s
          in List<ScholarshipSubmission>.from(_scholarshipSubmissions)) {
        final pth = s.photoPath;
        if (pth == null || !isLocalCacheRef(pth)) continue;
        final allowed = canReviewScholarship ||
            (!clanRole.isViewer &&
                s.submittedById == clanPid &&
                s.status != 'approved');
        if (!allowed) continue;
        try {
          final ref = await media.copyOrReuploadRef(
            pth,
            targetSpaceScope: 'clan',
            targetSpaceId: cid,
            targetCategory: 'scholarship',
            targetRecordId: s.id,
            fieldName: 'photoPath',
            isExploreMode: isExploreMode,
          );
          replaceMediaRef(
            pth,
            ref,
            onlySpace: AppSpace.clan,
            onlyCollection: 'scholarshipSubmissions',
            onlyRecordId: s.id,
          );
        } catch (_) {}
      }
      if (canReviewScholarship) {
        for (final a in List<ScholarshipAward>.from(_scholarshipAwards)) {
          final pth = a.photoPath;
          if (pth == null || !isLocalCacheRef(pth)) continue;
          try {
            final ref = await media.copyOrReuploadRef(
              pth,
              targetSpaceScope: 'clan',
              targetSpaceId: cid,
              targetCategory: 'scholarship',
              targetRecordId: a.id,
              fieldName: 'photoPath',
              isExploreMode: isExploreMode,
            );
            replaceMediaRef(
              pth,
              ref,
              onlySpace: AppSpace.clan,
              onlyCollection: 'scholarshipAwards',
              onlyRecordId: a.id,
            );
          } catch (_) {}
        }
      }
      if (clanRole.hasDuty('treasurer') || clanRole.hasDuty('scholarship')) {
        for (final e in List<FundEntry>.from(_fundEntries)) {
          final pth = e.receiptPath;
          if (pth == null || !isLocalCacheRef(pth)) continue;
          try {
            final ref = await media.copyOrReuploadRef(
              pth,
              targetSpaceScope: 'clan',
              targetSpaceId: cid,
              targetCategory: 'fund',
              targetRecordId: e.id,
              fieldName: 'receiptPath',
              isExploreMode: isExploreMode,
            );
            replaceMediaRef(
              pth,
              ref,
              onlySpace: AppSpace.clan,
              onlyCollection: 'fundEntries',
              onlyRecordId: e.id,
            );
          } catch (_) {}
        }
      }
    }
  }

  /// Approve puts the student on the golden board with [reward];
  /// reject keeps the reason. Either way the sender is told.
  bool reviewScholarship(String id,
      {required bool approve, int reward = 0, String note = ''}) {
    if (!canReviewScholarship) return false;
    final i = _scholarshipSubmissions.indexWhere((x) => x.id == id);
    if (i == -1 || _scholarshipSubmissions[i].status != 'pending') return false;
    final sub = _scholarshipSubmissions[i];
    _scholarshipSubmissions[i] =
        sub.withStatus(approve ? 'approved' : 'rejected', note.trim());
    final awardId = 'aw_${sub.id}';
    if (approve) {
      _scholarshipAwards.insert(
        0,
        ScholarshipAward(
          id: awardId,
          studentName: sub.studentName,
          achievement: sub.achievement,
          schoolYear: sub.schoolYear,
          rewardAmount: reward,
          claimed: false,
          spaceOwner: AppSpace.clan,
          memberIds: sub.personId.isEmpty ? const [] : [sub.personId],
          roundId: sub.roundId,
          category: sub.category,
          photoPath: sub.photoPath,
        ),
      );
      final srcPhoto = sub.photoPath;
      final media = mediaService;
      final cid = cloudClanId;
      if (srcPhoto != null &&
          srcPhoto.trim().isNotEmpty &&
          media != null &&
          isClanCloudBound &&
          cid != null &&
          cid.isNotEmpty &&
          !isExploreMode) {
        unawaited(_copyScholarshipPhotoToAward(
          awardId: awardId,
          sourceRef: srcPhoto,
          clanId: cid,
          media: media,
        ));
      }
    }
    final now = hubNow();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    _savedNotifications.insert(
      0,
      HubNotification(
        id: 'notif_sch_${sub.id}_${now.microsecondsSinceEpoch}',
        space: AppSpace.clan,
        priority: approve
            ? NotificationPriority.p3Social
            : NotificationPriority.p2Reminder,
        category: NotificationCategory.approval,
        title: approve
            ? appL10n.scholarApprovedTitle(sub.studentName)
            : appL10n.scholarReturnedTitle(sub.studentName),
        body: approve
            ? (reward > 0
                ? appL10n.scholarApprovedReward(sub.title, formatVnd(reward))
                : sub.title)
            : (note.trim().isEmpty
                ? appL10n.scholarReturnedBody
                : appL10n.scholarReturnedBodyReason(note.trim())),
        createdAtIso: now.toIso8601String(),
        timeLabel: appL10n.notifTimeToday('$hh:$mm'),
      ),
    );
    _commit();
    return true;
  }

  Future<void> _copyScholarshipPhotoToAward({
    required String awardId,
    required String sourceRef,
    required String clanId,
    required CloudMediaService media,
  }) async {
    try {
      final copiedRef = await media.copyOrReuploadRef(
        sourceRef,
        targetSpaceScope: 'clan',
        targetSpaceId: clanId,
        targetCategory: 'scholarship',
        targetRecordId: awardId,
        fieldName: 'photoPath',
        isExploreMode: isExploreMode,
      );
      if (copiedRef == sourceRef) return;
      final idx = _scholarshipAwards.indexWhere((a) => a.id == awardId);
      if (idx == -1) return;
      if (_scholarshipAwards[idx].photoPath != sourceRef) return;
      _scholarshipAwards[idx] =
          _scholarshipAwards[idx].copyWith(photoPath: copiedRef);
      _commit();
    } catch (_) {}
  }

  /// The sender takes back a submission not yet reviewed.
  bool withdrawScholarship(String id) {
    final sub = _scholarshipSubmissions.where((x) => x.id == id).firstOrNull;
    if (sub == null ||
        sub.status != 'pending' ||
        !myScholarshipSubmissions.any((x) => x.id == id)) {
      return false;
    }
    _scholarshipSubmissions.removeWhere((x) => x.id == id);
    _commit();
    return true;
  }

  /// Why the reward cannot be handed over through the fund now.
  String? awardBlockReason(ScholarshipAward a) {
    final campaign = fundCampaignById(roundOfAward(a)?.fundCampaignId ?? '');
    if (campaign == null || a.rewardAmount <= 0) return null;
    if (campaign.closed)
      return appL10n.scholarFundClosed(campaign.title);
    return null;
  }

  /// "Lễ trao thưởng" within 3 days, for the family of each student still
  /// to be awarded.
  List<HubNotification> scholarshipCeremonyNotes(DateTime now) {
    final out = <HubNotification>[];
    final me = actorPersonIdFor(AppSpace.clan);
    final today = DateTime(now.year, now.month, now.day);
    for (final r in _scholarshipRounds) {
      final day = parseDdMmYyyy(r.awardDate);
      if (day == null) continue;
      final left = day.difference(today).inDays;
      if (left < 0 || left > 3) continue;
      final mine = awardsInRound(r.id).where((a) {
        if (a.claimed) return false;
        if (a.memberIds.contains(me)) return true;
        final sub = _scholarshipSubmissions
            .where((x) => 'aw_${x.id}' == a.id)
            .firstOrNull;
        return sub != null && sub.submittedById == me;
      }).toList();
      if (mine.isEmpty) continue;
      out.add(HubNotification(
        id: 'live_scholar_day_${r.id}',
        space: AppSpace.clan,
        priority: NotificationPriority.p2Reminder,
        category: NotificationCategory.task,
        title: left == 0
            ? appL10n.scholarCeremonyToday
            : appL10n.scholarCeremonyInDays(left),
        body: appL10n.scholarCeremonyBody(
            mine.map((a) => a.studentName).toSet().join(', '), r.awardDate),
        createdAtIso: now.toIso8601String(),
        timeLabel: r.awardDate,
      ));
    }
    return out;
  }

  /// Hands the reward over: logged as an expense of the round's fund
  /// campaign (when it has one), so the clan fund balance follows.
  bool markScholarshipAwarded(String id) {
    if (!canReviewScholarship) return false;
    final i = _scholarshipAwards.indexWhere((a) => a.id == id);
    if (i == -1 || _scholarshipAwards[i].claimed) return false;
    final a = _scholarshipAwards[i];
    if (awardBlockReason(a) != null) return false;
    final campaign = roundOfAward(a)?.fundCampaignId ?? '';
    var entryId = '';
    if (campaign.isNotEmpty &&
        a.rewardAmount > 0 &&
        fundCampaignById(campaign) != null) {
      entryId = recordFundExpense(
            campaignId: campaign,
            title: appL10n.scholarAwardExpense(a.studentName, a.title),
            amount: a.rewardAmount,
          )?.id ??
          '';
    }
    _scholarshipAwards[i] = a.copyWith(claimed: true, fundEntryId: entryId);
    _commit();
    return true;
  }

  /// Undoes [markScholarshipAwarded]; the fund expense is cancelled with
  /// an adjusting entry (the ledger never deletes).
  bool undoScholarshipAwarded(String id) {
    if (!canReviewScholarship) return false;
    final i = _scholarshipAwards.indexWhere((a) => a.id == id);
    if (i == -1 || !_scholarshipAwards[i].claimed) return false;
    final a = _scholarshipAwards[i];
    if (a.fundEntryId.isNotEmpty) {
      voidFundEntry(a.fundEntryId,
          reason: appL10n.scholarAwardUndo(a.studentName));
    }
    _scholarshipAwards[i] = a.copyWith(claimed: false, fundEntryId: '');
    _commit();
    return true;
  }

  // ==================== TIỆN ÍCH (Today mini apps) ====================
  final List<SplitRecord> _splits = [];
  final List<String> _wheelOptions = [];

  List<SplitRecord> get splits {
    final list = [..._splits]..sort((a, b) => b.atIso.compareTo(a.atIso));
    return list;
  }

  SplitRecord addSplit({
    required String title,
    required int total,
    required List<String> names,
    DateTime? at,
  }) {
    final r = SplitRecord(
      id: 'split_${hubNow().microsecondsSinceEpoch}',
      title: title.trim().isEmpty ? 'Chia tiền' : title.trim(),
      total: total,
      atIso: (at ?? hubNow()).toIso8601String(),
      shares: [for (final n in names) SplitShare(name: n, amount: 0)],
    ).recomputed();
    _splits.add(r);
    _commit();
    return r;
  }

  void _updateSplit(String id, SplitRecord Function(SplitRecord) f) {
    final i = _splits.indexWhere((x) => x.id == id);
    if (i == -1) return;
    _splits[i] = f(_splits[i]);
    _commit();
  }

  void setSplitAdvanced(String id, int index, int amount) =>
      _updateSplit(id, (r) {
        if (index < 0 || index >= r.shares.length) return r;
        final shares = [...r.shares];
        shares[index] =
            shares[index].copyWith(advanced: amount < 0 ? 0 : amount);
        return r.copyWith(shares: shares);
      });

  void setSplitWeight(String id, int index, double weight) =>
      _updateSplit(id, (r) {
        if (index < 0 || index >= r.shares.length || weight <= 0) return r;
        final shares = [...r.shares];
        shares[index] = shares[index].copyWith(weight: weight);
        return r.copyWith(shares: shares).recomputed();
      });

  void setSplitTotal(String id, int total) => _updateSplit(
      id, (r) => total <= 0 ? r : r.copyWith(total: total).recomputed());

  void removeSplit(String id) {
    _splits.removeWhere((x) => x.id == id);
    _commit();
  }

  List<String> get wheelOptions => List.unmodifiable(_wheelOptions);

  void setWheelOptions(List<String> options) {
    _wheelOptions
      ..clear()
      ..addAll([
        for (final o in options)
          if (o.trim().isNotEmpty) o.trim()
      ]);
    _commit();
  }

  // ==================== CLAN FUND BY CAMPAIGN (DEC-008) ====================
  final List<FundCampaign> _fundCampaigns = [];
  final List<FundEntry> _fundEntries = [];
  FundAccount _fundAccount = const FundAccount();

  FundAccount get fundAccount => _fundAccount;

  /// Treasurer and the control board: clan admins and editors.
  bool get canManageFund => hasClanDuty(ClanDuty.treasurer);

  /// Open campaigns first, newest first.
  List<FundCampaign> get fundCampaigns {
    final list = [..._fundCampaigns];
    list.sort((a, b) {
      if (a.closed != b.closed) return a.closed ? 1 : -1;
      return b.createdAt.compareTo(a.createdAt);
    });
    return list;
  }

  FundCampaign? fundCampaignById(String id) {
    for (final c in _fundCampaigns) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// Ledger of a campaign, newest first. Nothing is ever removed.
  List<FundEntry> fundEntriesFor(String campaignId) {
    final list = _fundEntries.where((e) => e.campaignId == campaignId).toList()
      ..sort((a, b) => b.atIso.compareTo(a.atIso));
    return list;
  }

  FundEntry? fundEntryById(String id) {
    for (final e in _fundEntries) {
      if (e.id == id) return e;
    }
    return null;
  }

  /// The void entry that cancels [id], if any.
  FundEntry? voidOfFundEntry(String id) {
    for (final e in _fundEntries) {
      if (e.isVoid && e.voidOf == id) return e;
    }
    return null;
  }

  bool isFundEntryVoided(String id) => voidOfFundEntry(id) != null;

  FundTotals fundTotals(String campaignId) {
    var collected = 0, spent = 0, pending = 0;
    final people = <String>{};
    for (final e in _fundEntries) {
      if (e.campaignId != campaignId || e.isVoid) continue;
      if (isFundEntryVoided(e.id)) continue;
      if (e.isIn && !e.confirmed) {
        pending += e.amount;
      } else if (e.isIn) {
        collected += e.amount;
        if (e.personId != fundCarryId) people.add(e.personId ?? e.personName);
      } else if (e.isOut) {
        spent += e.amount;
      }
    }
    return FundTotals(
        collected: collected,
        spent: spent,
        pending: pending,
        contributors: people.length);
  }

  /// Transfers waiting for the treasurer, across campaigns.
  List<FundEntry> get pendingFundEntries => _fundEntries
      .where((e) => e.isIn && !e.confirmed && !isFundEntryVoided(e.id))
      .toList();

  /// Outsiders see "Tên – Đã đóng"; the treasurer, the board and the
  /// contributor see the amount.
  bool canSeeFundAmount(FundCampaign c, [FundEntry? e]) {
    if (!c.hideAmounts || canManageFund) return true;
    if (e == null) return false;
    return e.personId != null && e.personId == actorPersonIdFor(AppSpace.clan);
  }

  String fundTransferMessage(FundCampaign c, String name) => '$name ${c.title}';

  static final math.Random _fundIdRandom = math.Random.secure();
  static const _fundIdChars = '0123456789abcdefghijklmnopqrstuvwxyz';

  String _newUniqueId(
    String prefix, [
    Iterable<String> existingIds = const [],
  ]) {
    final existing =
        existingIds is Set<String> ? existingIds : existingIds.toSet();
    while (true) {
      final us = hubNow().microsecondsSinceEpoch;
      final suffix = String.fromCharCodes([
        for (var i = 0; i < 6; i++)
          _fundIdChars.codeUnitAt(_fundIdRandom.nextInt(_fundIdChars.length)),
      ]);
      final id = '${prefix}_${us}_$suffix';
      if (!existing.contains(id)) return id;
    }
  }

  String newUniqueId(
    String prefix, [
    Iterable<String> existingIds = const [],
  ]) =>
      _newUniqueId(prefix, existingIds);

  String _newFundId(String prefix) => _newUniqueId(
        prefix,
        [
          for (final e in _fundEntries) e.id,
          for (final c in _fundCampaigns) c.id,
        ],
      );

  FundCampaign createFundCampaign({
    required String title,
    int goal = 0,
    String deadline = '',
    String mode = 'free',
    int perUnit = 0,
    bool hideAmounts = true,
  }) {
    final c = FundCampaign(
      id: _newFundId('fund'),
      title: title.trim(),
      goal: goal,
      deadline: deadline,
      mode: mode,
      perUnit: mode == 'free' ? 0 : perUnit,
      hideAmounts: hideAmounts,
      createdAt: hubNow().toIso8601String(),
    );
    _fundCampaigns.add(c);
    _commit();
    return c;
  }

  void updateFundCampaign(FundCampaign c) {
    if (!canManageFund) return;
    final i = _fundCampaigns.indexWhere((x) => x.id == c.id);
    if (i == -1) return;
    _fundCampaigns[i] = c;
    _commit();
  }

  void setFundAccount(FundAccount a) {
    _fundAccount = a;
    _commit();
  }

  /// A contribution. Recorded by the treasurer it counts at once; sent by
  /// a relative after a transfer it waits for confirmation.
  /// Null when the amount is not above zero, the name is empty or the
  /// campaign is closed (đã đóng sổ).
  FundEntry? recordFundContribution({
    required String campaignId,
    required String personName,
    String? personId,
    required int amount,
    int units = 0,
    String note = '',
    bool byTransfer = false,
    DateTime? at,
  }) {
    final c = fundCampaignById(campaignId);
    if (c == null || c.closed || amount <= 0 || personName.trim().isEmpty)
      return null;
    final confirmed = canManageFund && !byTransfer;
    final e = FundEntry(
      id: _newFundId('fe'),
      campaignId: campaignId,
      kind: 'in',
      personName: personName.trim(),
      personId: personId,
      amount: amount,
      units: units,
      note: note.trim(),
      atIso: (at ?? hubNow()).toIso8601String(),
      confirmed: confirmed,
      confirmedBy: confirmed ? actingDisplayName : '',
      recordedBy: actingDisplayName,
    );
    _fundEntries.add(e);
    _commit();
    return e;
  }

  String nextFundEntryId() => _newFundId('fe');

  /// An expense paid from the campaign (treasurer only).
  FundEntry? recordFundExpense({
    String? id,
    required String campaignId,
    required String title,
    required int amount,
    String? receiptPath,
    DateTime? at,
  }) {
    final c = fundCampaignById(campaignId);
    if (!canManageFund || amount <= 0 || c == null || c.closed) return null;
    final e = FundEntry(
      id: (id != null && id.isNotEmpty) ? id : _newFundId('fe'),
      campaignId: campaignId,
      kind: 'out',
      personName: actingDisplayName,
      amount: amount,
      note: title.trim(),
      atIso: (at ?? hubNow()).toIso8601String(),
      receiptPath: receiptPath,
      recordedBy: actingDisplayName,
    );
    _fundEntries.add(e);
    _commit();
    return e;
  }

  bool confirmFundEntry(String id) {
    if (!canManageFund) return false;
    final i = _fundEntries.indexWhere((e) => e.id == id);
    if (i == -1 || _fundEntries[i].confirmed) return false;
    _fundEntries[i] = _fundEntries[i].confirm(actingDisplayName);
    _commit();
    return true;
  }

  /// Cancels an entry with a void entry kept forever (no delete).
  FundEntry? voidFundEntry(String id, {required String reason}) {
    if (!canManageFund) return null;
    final target = fundEntryById(id);
    if (target == null || target.isVoid || isFundEntryVoided(id)) return null;
    final e = FundEntry(
      id: _newFundId('fe'),
      campaignId: target.campaignId,
      kind: 'void',
      personName: actingDisplayName,
      amount: target.amount,
      note: reason.trim(),
      atIso: hubNow().toIso8601String(),
      voidOf: id,
      recordedBy: actingDisplayName,
    );
    _fundEntries.add(e);
    _commit();
    return e;
  }

  /// Marks money carried from another campaign (not a person).
  static const fundCarryId = 'carry';

  /// Treasurer did not see a transfer arrive: the pending entry is voided
  /// with the reason, and the sender is told in Hộp thư.
  bool rejectFundEntry(String id, {required String reason}) {
    final e = fundEntryById(id);
    if (e == null || !e.isIn || e.confirmed) return false;
    return voidFundEntry(id,
            reason: reason.trim().isEmpty ? appL10n.fundNotReceived : reason) !=
        null;
  }

  /// What the campaign should collect: per đinh × living đinh in the tree.
  /// Null when it cannot be known (per hộ or tuỳ tâm).
  int? fundExpected(FundCampaign c) {
    if (c.mode != 'dinh' || c.perUnit <= 0) return null;
    return c.perUnit * genealogy.dinhCount();
  }

  /// Đinh already paid for (sum of units on counted contributions).
  int fundUnitsPaid(String campaignId) {
    var n = 0;
    for (final e in _fundEntries) {
      if (e.campaignId != campaignId || !e.isIn || !e.confirmed) continue;
      if (e.personId == fundCarryId || isFundEntryVoided(e.id)) continue;
      n += e.units;
    }
    return n;
  }

  /// Did [personId] give to this campaign? Only what the treasurer has
  /// confirmed counts: a transfer the member only reported is not money in
  /// the fund yet, so the deadline reminder keeps running (Gói 3, L2).
  bool hasGivenToFund(String campaignId, String personId) => _fundEntries.any(
      (e) =>
          e.campaignId == campaignId &&
          e.isIn &&
          e.confirmed &&
          e.personId == personId &&
          !isFundEntryVoided(e.id));

  /// Has [personId] reported a transfer to this campaign that the treasurer
  /// has not confirmed yet?
  bool hasPendingFundGift(String campaignId, String personId) =>
      _fundEntries.any((e) =>
          e.campaignId == campaignId &&
          e.isIn &&
          !e.confirmed &&
          e.personId == personId &&
          !isFundEntryVoided(e.id));

  /// Moves what is left of [fromId] into [toId]: an expense on one side,
  /// a counted contribution on the other, both in the ledgers.
  bool carryFundBalance(String fromId, String toId) {
    final from = fundCampaignById(fromId);
    final to = fundCampaignById(toId);
    if (!canManageFund ||
        from == null ||
        to == null ||
        fromId == toId ||
        to.closed) return false;
    final left = fundTotals(fromId).balance;
    if (left <= 0) return false;
    final now = hubNow();
    _fundEntries.add(FundEntry(
      id: _newFundId('fe'),
      campaignId: fromId,
      kind: 'out',
      personName: actingDisplayName,
      amount: left,
      note: appL10n.fundCarryOutNote(to.title),
      atIso: now.toIso8601String(),
      recordedBy: actingDisplayName,
    ));
    _fundEntries.add(FundEntry(
      id: _newFundId('fe'),
      campaignId: toId,
      kind: 'in',
      personName: appL10n.fundCarryInName(from.title),
      personId: fundCarryId,
      amount: left,
      atIso: now.toIso8601String(),
      confirmed: true,
      confirmedBy: actingDisplayName,
      recordedBy: actingDisplayName,
    ));
    _commit();
    return true;
  }

  /// Notes for Hộp thư: the sender hears back on a transfer; members who
  /// have not given yet hear of a deadline within 7 days.
  List<HubNotification> fundNotifications(DateTime now) {
    final out = <HubNotification>[];
    final me = actorPersonIdFor(AppSpace.clan);
    final today = DateTime(now.year, now.month, now.day);
    for (final e in _fundEntries) {
      if (!e.isIn || e.personId != me || e.recordedBy != actingDisplayName)
        continue;
      final c = fundCampaignById(e.campaignId);
      if (c == null) continue;
      final v = voidOfFundEntry(e.id);
      if (v != null && !e.confirmed) {
        if (now.difference(v.at).inDays > 14) continue;
        out.add(HubNotification(
          id: 'live_fund_reject_${e.id}',
          space: AppSpace.clan,
          priority: NotificationPriority.p1Action,
          category: NotificationCategory.approval,
          title: appL10n.fundRejectTitle('${formatKm(e.amount)}$vndSign'),
          body: '${c.title}: ${v.note}',
          createdAtIso: v.atIso,
          timeLabel: appL10n.fundCheckAgain,
        ));
      } else if (e.confirmed &&
          e.confirmedBy.isNotEmpty &&
          e.confirmedBy != e.recordedBy) {
        if (now.difference(e.at).inDays > 14) continue;
        out.add(HubNotification(
          id: 'live_fund_ok_${e.id}',
          space: AppSpace.clan,
          priority: NotificationPriority.p3Social,
          category: NotificationCategory.approval,
          title: appL10n.fundOkTitle('${formatKm(e.amount)}$vndSign'),
          body: appL10n.fundOkBody(c.title, e.confirmedBy),
          createdAtIso: e.atIso,
          timeLabel: appL10n.fundRecorded,
        ));
      }
    }
    for (final c in _fundCampaigns) {
      if (c.closed || c.deadline.isEmpty || hasGivenToFund(c.id, me)) continue;
      final due = parseDdMmYyyy(c.deadline);
      if (due == null) continue;
      final left = due.difference(today).inDays;
      if (left < 0 || left > 7) continue;
      final note = HubNotification(
        id: 'live_fund_due_${c.id}',
        space: AppSpace.clan,
        priority: NotificationPriority.p2Reminder,
        category: NotificationCategory.task,
        title: appL10n.fundDueTitle(c.title),
        body: left == 0
            ? appL10n.fundDueToday
            : appL10n.fundDueInDays(left, c.deadline),
        createdAtIso: now.toIso8601String(),
        timeLabel: appL10n.notifDueDate(c.deadline),
      );
      // Đã báo chuyển khoản mà thủ quỹ chưa xác nhận: vẫn nhắc, kèm lời
      // cho biết khoản đó đang chờ, để không chuyển thêm lần nữa.
      out.add(hasPendingFundGift(c.id, me)
          ? note.copyWith(body: appL10n.fundDuePendingBody(c.deadline))
          : note);
    }
    return out;
  }

  // ==================== VAULT & EMERGENCY ACCESS ====================
  final List<VaultDocument> _vaultDocs = [];

  final List<VaultAuditEntry> _vaultAuditLogs = [];

  EmergencyBreakGlassGrant _emergencyGrant = EmergencyBreakGlassGrant(
    grantedToName: '',
    grantedToRelation: '',
    active: false,
    expiresAt: DateTime.fromMillisecondsSinceEpoch(0),
  );

  List<VaultDocument> get vaultDocs => List.unmodifiable(_vaultDocs);

  List<VaultDocument> vaultDocsForSpace([AppSpace? space]) {
    final code = spaceToOwnerCode(space ?? _activeSpace);
    return _vaultDocs.where((d) => d.spaceOwner == code).toList();
  }

  List<VaultDocument> get visibleVaultDocs => vaultDocsForSpace(_activeSpace);

  List<VaultAuditEntry> get vaultAuditLogs =>
      List.unmodifiable(_vaultAuditLogs);
  EmergencyBreakGlassGrant get emergencyGrant => _emergencyGrant;

  void logVaultAudit(String action) {
    final now = hubNow();
    final ts =
        '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    _vaultAuditLogs.insert(0, VaultAuditEntry(timestamp: ts, action: action));
    if (_vaultAuditLogs.length > 30) {
      _vaultAuditLogs.removeLast();
    }
    _commit();
  }

  static const List<int> _vaultRemindDays = [...docExpiryRemindDays, 0];

  static int _vaultAlarmId(String docId, int daysBefore) =>
      1200000000 + ((docId.hashCode ^ daysBefore) & 0x0FFFFFFF);

  static String _vaultReminderPayload(String docId) => jsonEncode({
        'type': 'vault',
        'space': 'personal',
        'targetId': docId,
        'familyId': '',
        'clanId': '',
        'alertId': '',
      });

  bool _hasFutureVaultReminder(VaultDocument doc, [DateTime? now]) {
    final exp = parseDdMmYyyy(doc.expiryDate);
    if (exp == null) return false;
    final t = now ?? hubNow();
    for (final days in _vaultRemindDays) {
      final at = DateTime(exp.year, exp.month, exp.day - days, 8, 0);
      if (at.isAfter(t)) return true;
    }
    return false;
  }

  Future<void> _cancelVaultDocReminders(String docId) async {
    for (final days in _vaultRemindDays) {
      try {
        await alarmService.cancelReminder(_vaultAlarmId(docId, days));
      } catch (_) {}
    }
  }

  Future<void> _scheduleVaultDocReminders(VaultDocument doc) async {
    if (isExploreMode) return;
    await _cancelVaultDocReminders(doc.id);
    if (!_appSettings.notifyBillsAndVehicles) return;
    final exp = parseDdMmYyyy(doc.expiryDate);
    if (exp == null) return;
    final now = hubNow();
    final payload = _vaultReminderPayload(doc.id);
    for (final days in _vaultRemindDays) {
      final at = DateTime(exp.year, exp.month, exp.day - days, 8, 0);
      if (!at.isAfter(now)) continue;
      try {
        await alarmService.scheduleOneShotReminder(
          id: _vaultAlarmId(doc.id, days),
          title: days == 0
              ? appL10n.vaultReminderDueToday
              : appL10n.vaultReminderTitle,
          body: appL10n.vaultReminderBody,
          time: at,
          payload: payload,
        );
      } catch (_) {}
    }
  }

  void addVaultDocument(VaultDocument doc) {
    final normalized = doc.updatedAtIso.isEmpty
        ? doc.copyWith(updatedAtIso: hubNow().toUtc().toIso8601String())
        : doc;
    _vaultDocs.insert(0, normalized);
    if (!isExploreMode &&
        _appSettings.notifyBillsAndVehicles &&
        _hasFutureVaultReminder(normalized)) {
      unawaited(requestNotificationPermissionIfNeeded());
    }
    unawaited(_scheduleVaultDocReminders(normalized));
    logVaultAudit(appL10n.vaultAuditAdd(normalized.title));
    if (!isExploreMode) {
      final cb = onVaultDocumentUpserted;
      if (cb != null) {
        unawaited(cb(normalized).catchError((Object _) {}));
      }
    }
  }

  void updateVaultDocument(VaultDocument updated) {
    final idx = _vaultDocs.indexWhere((d) => d.id == updated.id);
    if (idx != -1) {
      final previous = _vaultDocs[idx];
      final nextIso = (updated.updatedAtIso.isEmpty ||
              updated.updatedAtIso == previous.updatedAtIso)
          ? hubNow().toUtc().toIso8601String()
          : updated.updatedAtIso;
      final normalized = updated.copyWith(updatedAtIso: nextIso);
      _vaultDocs[idx] = normalized;
      if (!isExploreMode &&
          _appSettings.notifyBillsAndVehicles &&
          _hasFutureVaultReminder(normalized)) {
        unawaited(requestNotificationPermissionIfNeeded());
      }
      unawaited(_scheduleVaultDocReminders(normalized));
      logVaultAudit(appL10n.vaultAuditUpdate(normalized.title));
      if (!isExploreMode) {
        final cb = onVaultDocumentUpserted;
        if (cb != null) {
          unawaited(cb(normalized).catchError((Object _) {}));
        }
      }
    }
  }

  Future<void> removeVaultDocument(String id) async {
    final idx = _vaultDocs.indexWhere((d) => d.id == id);
    if (idx == -1) return;
    final removed = _vaultDocs.removeAt(idx);
    if (!isExploreMode) {
      await _cancelVaultDocReminders(removed.id);
    }
    await cryptoService.deleteStoredFile(removed.encryptedFilePath);
    for (final pth in removed.pagePaths) {
      await cryptoService.deleteStoredFile(pth);
    }
    logVaultAudit(appL10n.vaultAuditDelete(removed.title));
    if (!isExploreMode) {
      final cb = onVaultDocumentDeleted;
      if (cb != null) {
        try {
          await cb(removed.id);
        } catch (_) {}
      }
    }
  }

  /// Áp một giấy tờ Két từ luồng đồng bộ riêng theo tài khoản (`users/{uid}/vault*`)
  /// mà không kích hoạt callback đẩy ngược hay phát `localChanges`.
  void upsertVaultDocumentFromSync(VaultDocument doc) {
    final idx = _vaultDocs.indexWhere((d) => d.id == doc.id);
    if (idx == -1) {
      _vaultDocs.insert(0, doc);
    } else {
      _vaultDocs[idx] = doc;
    }
    if (!isExploreMode) {
      unawaited(_scheduleVaultDocReminders(doc));
    }
    _changedWithoutSync();
  }

  /// Cập nhật tham chiếu tệp v2 sau khi re-encrypt hoặc nạp lại mà không ghi đè cloud.
  void updateVaultDocumentLocalRefsOnly(VaultDocument updated) {
    final idx = _vaultDocs.indexWhere((d) => d.id == updated.id);
    if (idx == -1) return;
    _vaultDocs[idx] = updated;
    _changedWithoutSync();
  }

  /// Xoá giấy tờ Két nhận lệnh xoá (`deleted: true`) từ máy khác, kèm huỷ nhắc hạn và tệp `.enc` cục bộ.
  Future<void> removeVaultDocumentFromSync(String id) async {
    final idx = _vaultDocs.indexWhere((d) => d.id == id);
    if (idx == -1) return;
    final removed = _vaultDocs.removeAt(idx);
    if (!isExploreMode) {
      await _cancelVaultDocReminders(removed.id);
    }
    try {
      await cryptoService.deleteStoredFile(removed.encryptedFilePath);
    } catch (_) {}
    for (final pth in removed.pagePaths) {
      try {
        await cryptoService.deleteStoredFile(pth);
      } catch (_) {}
    }
    _changedWithoutSync();
  }

  bool configureEmergencyBreakGlass({
    required String grantedToName,
    required String grantedToRelation,
    required bool active,
    required Duration duration,
  }) {
    if (!canManageVaultBreakGlass(AppSpace.family)) return false;
    _emergencyGrant = EmergencyBreakGlassGrant(
      grantedToName: grantedToName,
      grantedToRelation: grantedToRelation,
      active: active,
      expiresAt: hubNow().add(duration),
    );
    logVaultAudit(active
        ? appL10n.vaultAuditBreakGlassOn(grantedToName, duration.inHours)
        : appL10n.vaultAuditBreakGlassOff);
    return true;
  }

  /// Nâng cấp an toàn toàn bộ tệp giấy tờ Két từ v1 lên v2 (AES-256-GCM):
  /// ghi tệp v2 tách biệt -> đọc lại xác minh -> lưu bền vững state & DEK -> chỉ sau đó mới xoá v1.
  Future<VaultMigrationReport> migrateVaultV1ToV2({
    required Uint8List dek,
    bool persistDekToKeyStorage = true,
  }) async {
    final docsToMigrate = <VaultMigratableDocument>[
      for (final doc in _vaultDocs)
        VaultMigratableDocument(
          docId: doc.id,
          mainAttachment: doc.hasEncryptedAttachment
              ? VaultFileRefPair(
                  fileRef: doc.encryptedFilePath!,
                  ivBase64: doc.ivBase64!,
                )
              : null,
          pageAttachments: [
            for (var i = 0;
                i < doc.pagePaths.length && i < doc.pageIvs.length;
                i++)
              VaultFileRefPair(
                fileRef: doc.pagePaths[i],
                ivBase64: doc.pageIvs[i],
              ),
          ],
        ),
    ];

    var dekPersisted = false;
    final report = await cryptoService.migrateV1DocumentsToV2(
      documents: docsToMigrate,
      dek: dek,
      onDocumentUpdated: (migrated) async {
        final idx = _vaultDocs.indexWhere((d) => d.id == migrated.docId);
        if (idx == -1) return;
        final previous = _vaultDocs[idx];
        final updated = previous.copyWith(
          encryptedFilePath: migrated.mainAttachment?.fileRef,
          ivBase64: migrated.mainAttachment?.ivBase64,
          pagePaths: [
            for (final p in migrated.pageAttachments) p.fileRef,
          ],
          pageIvs: [
            for (final p in migrated.pageAttachments) p.ivBase64,
          ],
        );
        _vaultDocs[idx] = updated;
        var wroteStorage = false;
        try {
          await storage.writeJson(_activeStorageKey, toJson());
          wroteStorage = true;
          if (!dekPersisted) {
            await cryptoService.setActiveDek(
              dek,
              persist: persistDekToKeyStorage,
            );
            dekPersisted = true;
          }
        } catch (_) {
          _vaultDocs[idx] = previous;
          if (wroteStorage) {
            try {
              await storage.writeJson(_activeStorageKey, toJson());
            } catch (_) {}
          }
          rethrow;
        }
        _invalidateComputedCaches();
        notifyListeners();
      },
    );

    if (!dekPersisted) {
      await cryptoService.setActiveDek(dek, persist: persistDekToKeyStorage);
    }
    return report;
  }

  // ==================== HEALTH / VACCINATION ====================
  final List<VaccineShot> _vaccines = [];

  List<VaccineShot> get vaccines => List.unmodifiable(_vaccines);
  List<VaccineShot> vaccinesForSpace([AppSpace? space]) {
    final target = space ?? _activeSpace;
    return _vaccines.where((v) => v.spaceOwner == target).toList();
  }

  void addVaccine(VaccineShot shot) {
    _vaccines.insert(0, shot);
    _commit();
  }

  void updateVaccine(VaccineShot updated) {
    final idx = _vaccines.indexWhere((v) => v.id == updated.id);
    if (idx != -1) {
      _vaccines[idx] = updated;
      _commit();
    }
  }

  void removeVaccine(String id) {
    _vaccines.removeWhere((v) => v.id == id);
    _commit();
  }

  void toggleVaccine(String id) {
    final idx = _vaccines.indexWhere((v) => v.id == id);
    if (idx != -1) {
      _vaccines[idx] =
          _vaccines[idx].copyWith(completed: !_vaccines[idx].completed);
      _commit();
    }
  }

  // ==================== VEHICLES ====================
  final List<VehicleRecord> _vehicles = [];

  List<VehicleRecord> get vehicles => List.unmodifiable(_vehicles);
  List<VehicleRecord> vehiclesForSpace([AppSpace? space]) {
    final target = space ?? _activeSpace;
    return _vehicles.where((v) => v.spaceOwner == target).toList();
  }

  /// Another vehicle already has this plate (spaces and dots ignored).
  VehicleRecord? vehicleWithPlate(String plate, {String? exceptId}) {
    String norm(String x) =>
        x.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    final p = norm(plate);
    if (p.isEmpty) return null;
    return _vehicles
        .where((v) => v.id != exceptId && norm(v.plate) == p)
        .firstOrNull;
  }

  void addVehicle(VehicleRecord v) {
    _vehicles.insert(0, v);
    _commit();
  }

  void updateVehicle(VehicleRecord updated) {
    final idx = _vehicles.indexWhere((v) => v.id == updated.id);
    if (idx != -1) {
      _vehicles[idx] = updated;
      _commit();
    }
  }

  /// Removes the vehicle and its log. What was already written in Thu chi
  /// stays: that money was spent.
  void removeVehicle(String id) {
    _vehicles.removeWhere((v) => v.id == id);
    _maintenanceLogs.removeWhere((m) => m.vehicleId == id);
    _commit();
  }

  void toggleInspectionBooked(String id) {
    final idx = _vehicles.indexWhere((v) => v.id == id);
    if (idx != -1) {
      _vehicles[idx] = _vehicles[idx].copyWith(
        inspectionBooked: !_vehicles[idx].inspectionBooked,
      );
      _commit();
    }
  }

  // ==================== SHARED NOTES ====================
  final List<SharedNote> _sharedNotes = [];

  List<SharedNote> get sharedNotes => List.unmodifiable(_sharedNotes);

  List<SharedNote> notesForSpace([AppSpace? space]) {
    final code = spaceToOwnerCode(space ?? _activeSpace);
    final filtered = _sharedNotes.where((n) => n.spaceOwner == code).toList();
    // Pinned first, then the latest saved; old notes keep their order.
    final order = {for (var i = 0; i < filtered.length; i++) filtered[i].id: i};
    filtered.sort((a, b) {
      final p = (b.pinned ? 1 : 0).compareTo(a.pinned ? 1 : 0);
      if (p != 0) return p;
      final t = b.updatedAtIso.compareTo(a.updatedAtIso);
      return t != 0 ? t : order[a.id]!.compareTo(order[b.id]!);
    });
    return filtered;
  }

  List<SharedNote> get visibleNotes => notesForSpace(_activeSpace);

  void addSharedNote(
    String title,
    String content, {
    String? spaceOwner,
    bool isSensitive = false,
    String wifiSsid = '',
    String wifiPassword = '',
    String wifiSecurity = 'WPA',
  }) {
    if (title.trim().isEmpty ||
        (content.trim().isEmpty && wifiSsid.trim().isEmpty)) return;
    _sharedNotes.insert(
      0,
      SharedNote(
        id: _newUniqueId('note', _sharedNotes.map((n) => n.id)),
        title: title.trim(),
        content: content.trim(),
        updatedBy: actingDisplayName,
        spaceOwner: spaceOwner ?? spaceToOwnerCode(_activeSpace),
        isSensitive: isSensitive,
        wifiSsid: wifiSsid.trim(),
        wifiPassword: wifiPassword,
        wifiSecurity: wifiSecurity,
        updatedAtIso: hubNow().toIso8601String(),
      ),
    );
    _commit();
  }

  /// Saves an edit; the note shows who changed it last, and when.
  void updateSharedNote(SharedNote updated) {
    final idx = _sharedNotes.indexWhere((n) => n.id == updated.id);
    if (idx != -1) {
      _sharedNotes[idx] = updated.copyWith(
          updatedBy: actingDisplayName,
          updatedAtIso: hubNow().toIso8601String());
      _commit();
    }
  }

  void togglePinNote(String id) {
    final idx = _sharedNotes.indexWhere((n) => n.id == id);
    if (idx != -1) {
      _sharedNotes[idx] =
          _sharedNotes[idx].copyWith(pinned: !_sharedNotes[idx].pinned);
      _commit();
    }
  }

  void removeSharedNote(String id) {
    _sharedNotes.removeWhere((n) => n.id == id);
    _commit();
  }

  // ==================== EDUCATION & SCHOLARSHIP FUND ====================
  final List<ExamSchedule> _examSchedules = [];

  final List<ScholarshipAward> _scholarshipAwards = [];

  List<ExamSchedule> get examSchedules => List.unmodifiable(_examSchedules);
  List<ExamSchedule> examsForSpace([AppSpace? space]) {
    final target = space ?? _activeSpace;
    return _examSchedules.where((e) => e.spaceOwner == target).toList();
  }

  List<ScholarshipAward> get scholarshipAwards =>
      List.unmodifiable(_scholarshipAwards);
  List<ScholarshipAward> scholarshipsForSpace([AppSpace? space]) {
    final target = space ?? _activeSpace;
    return _scholarshipAwards.where((a) => a.spaceOwner == target).toList();
  }

  void addExamSchedule(ExamSchedule exam) {
    _examSchedules.insert(0, exam);
    _commit();
  }

  void updateExamSchedule(ExamSchedule updated) {
    final idx = _examSchedules.indexWhere((e) => e.id == updated.id);
    if (idx != -1) {
      _examSchedules[idx] = updated;
      _commit();
    }
  }

  void removeExamSchedule(String id) {
    _examSchedules.removeWhere((e) => e.id == id);
    _commit();
  }

  /// The board writes straight onto the golden board (no submission).
  bool addScholarshipAward(ScholarshipAward award) {
    if (!canReviewScholarship) return false;
    final a = award.id.isEmpty
        ? ScholarshipAward.fromJson({
            ...award.toJson(),
            'id': _newUniqueId('aw', _scholarshipAwards.map((x) => x.id)),
          })
        : award;
    _scholarshipAwards.insert(0, a);
    _commit();
    return true;
  }

  bool removeScholarshipAward(String id) {
    if (!canReviewScholarship) return false;
    // A reward already paid from the fund: take that spending back too.
    final a = _scholarshipAwards.where((x) => x.id == id).firstOrNull;
    if (a != null && a.claimed && a.fundEntryId.isNotEmpty) {
      voidFundEntry(a.fundEntryId, reason: appL10n.scholarAwardDelete(a.studentName));
    }
    _scholarshipAwards.removeWhere((a) => a.id == id);
    _commit();
    return true;
  }

  bool updateScholarshipAward(ScholarshipAward updated) {
    if (!canReviewScholarship) return false;
    final idx = _scholarshipAwards.indexWhere((a) => a.id == updated.id);
    if (idx == -1) return false;
    _scholarshipAwards[idx] = updated;
    _commit();
    return true;
  }

  // ==================== SENIOR SPEED-DIAL CONTACTS ====================
  final List<SeniorContact> _seniorContacts = [];

  /// Most called first (order kept for ties).
  List<SeniorContact> get seniorContacts {
    final list = [..._seniorContacts];
    final order = {for (var i = 0; i < list.length; i++) list[i].id: i};
    list.sort((a, b) {
      final c = b.callCount.compareTo(a.callCount);
      return c != 0 ? c : order[a.id]!.compareTo(order[b.id]!);
    });
    return List.unmodifiable(list);
  }

  void noteSeniorCall(String contactId) {
    final i = _seniorContacts.indexWhere((c) => c.id == contactId);
    if (i == -1) return;
    _seniorContacts[i] = _seniorContacts[i]
        .copyWith(callCount: _seniorContacts[i].callCount + 1);
    _commit();
  }

  // ==================== SOS (DEC-029) ====================
  final List<SosLogEntry> _sosLog = [];
  List<SosLogEntry> get sosLog => List.unmodifiable(_sosLog);

  /// People SOS calls (in order) and texts: the configured list, else the
  /// emergency contact, else the first quick-call contact. Max 3.
  /// "0912 345.678" -> "0912345678"; a leading + is kept. What the phone
  /// dials and what SOS compares.
  static String sosDialable(String phone) {
    final t = phone.trim();
    final digits = t.replaceAll(RegExp(r'[^0-9]'), '');
    return t.startsWith('+') ? '+$digits' : digits;
  }

  /// Why an SOS number would not work, or null. 115/113/114 are fine.
  static String? sosPhoneProblem(String phone) {
    final d = sosDialable(phone).replaceFirst('+', '');
    if (d.isEmpty) return null;
    if (const {'112', '113', '114', '115'}.contains(d)) return null;
    if (d.length < 9 || d.length > 13)
      return appL10n.sosPhoneTooShort(phone.trim());
    return null;
  }

  List<SosContact> get sosContacts {
    final seen = <String>{};
    final configured = [
      for (final c in _userProfile.sosContacts)
        if (sosDialable(c.phone).isNotEmpty && seen.add(sosDialable(c.phone)))
          SosContact(name: c.name, phone: sosDialable(c.phone)),
    ];
    if (configured.isNotEmpty) return configured.take(3).toList();
    if (_userProfile.emergencyContactPhone.trim().isNotEmpty) {
      return [
        SosContact(
          name: _userProfile.emergencyContactName,
          phone: sosDialable(_userProfile.emergencyContactPhone),
        ),
      ];
    }
    final quick = _seniorContacts.where((c) => c.phone.trim().isNotEmpty);
    return quick.isEmpty
        ? const []
        : [
            SosContact(
                name: quick.first.name, phone: sosDialable(quick.first.phone))
          ];
  }

  /// Whom the countdown calls: the first family contact (default) or 115.
  /// Falls back to 115 when nobody is set up.
  ({String name, String phone}) get sosFirstCall {
    final list = sosContacts;
    if (_userProfile.sosCallFirst == '115' || list.isEmpty) {
      return (name: appL10n.sosEmergency115, phone: '115');
    }
    return (name: list.first.name, phone: list.first.phone);
  }

  /// Name family will recognise in the SOS text.
  String get sosSenderName {
    final nick = _userProfile.nickname.trim();
    return nick.isNotEmpty ? nick : _userProfile.fullName.trim();
  }

  /// Age in full years on [now]: exact when the day and month are known
  /// ("dd/mm/yyyy"), else from the year alone. Null when unknown or the
  /// date is in the future.
  static int? ageOn(String? birthDate, int? birthYear, DateTime now) {
    final parts = (birthDate ?? '').split('/');
    final d = parts.length == 3 ? int.tryParse(parts[0]) : null;
    final m = parts.length == 3 ? int.tryParse(parts[1]) : null;
    final y = parts.length == 3 ? int.tryParse(parts[2]) : birthYear;
    final year = y ?? birthYear;
    if (year == null) return null;
    var age = now.year - year;
    if (d != null &&
        m != null &&
        (now.month < m || (now.month == m && now.day < d))) age--;
    return age < 0 ? null : age;
  }

  /// Days until the next birthday from "dd/mm" or "dd/mm/yyyy"; 29/02 is
  /// kept on 28/02 in other years. Null when the date is not valid.
  static int? daysToBirthday(String? date, DateTime now) {
    final parts = (date ?? '').split('/');
    if (parts.length < 2) return null;
    final d = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (d == null || m == null || m < 1 || m > 12 || d < 1 || d > 31)
      return null;
    final today = DateTime(now.year, now.month, now.day);
    DateTime on(int y) {
      final last = DateTime(y, m + 1, 0).day;
      return DateTime(y, m, d > last ? last : d);
    }

    var next = on(now.year);
    if (next.isBefore(today)) next = on(now.year + 1);
    return _calendarDayDiff(today, next);
  }

  /// SOS text: who, when, where (with accuracy), home address, battery.
  /// Short and in this order so the most useful facts survive truncation.
  String buildSosMessage({
    required DateTime at,
    double? lat,
    double? lng,
    double? accuracyM,
    int? batteryPercent,
    bool isTest = false,
    bool locationIsOld = false,
  }) {
    final hh = at.hour.toString().padLeft(2, '0');
    final mm = at.minute.toString().padLeft(2, '0');
    final t = appL10n;
    final b = StringBuffer();
    if (isTest) b.write('${t.sosSmsTestTag} ');
    b.write(t.sosSmsHeader(sosSenderName.toUpperCase(), '$hh:$mm'));
    if (lat != null && lng != null) {
      b.write(' ${t.sosSmsLocation('https://maps.google.com/?q='
          '${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}')}');
      if (locationIsOld) {
        b.write(' ${t.sosSmsLocationOld}');
      } else if (accuracyM != null) {
        b.write(' ${t.sosSmsAccuracy(accuracyM.round())}');
      }
      b.write('.');
    } else {
      b.write(' ${t.sosSmsNoLocation}');
    }
    final home = _userProfile.homeAddress.trim();
    if (home.isNotEmpty) b.write(' ${t.sosSmsHome(home)}');
    if (batteryPercent != null) b.write(' ${t.sosSmsBattery(batteryPercent)}');
    b.write(' ${t.sosSmsCallBack}');
    return b.toString();
  }

  void recordSos(String summary, {bool isTest = false, DateTime? at}) {
    _sosLog.insert(
      0,
      SosLogEntry(
        atIso: (at ?? hubNow()).toIso8601String(),
        summary: summary,
        isTest: isTest,
      ),
    );
    if (_sosLog.length > 20) _sosLog.removeRange(20, _sosLog.length);
    _commit();
  }

  void addSeniorContact(SeniorContact c) {
    _seniorContacts.add(c);
    _commit();
  }

  void updateSeniorContact(SeniorContact updated) {
    final idx = _seniorContacts.indexWhere((c) => c.id == updated.id);
    if (idx != -1) {
      _seniorContacts[idx] = updated;
      _commit();
    }
  }

  void removeSeniorContact(String id) {
    _seniorContacts.removeWhere((c) => c.id == id);
    _commit();
  }

  // ==================== UNIFIED CALENDAR AGGREGATOR ====================
  // Only true standalone events are stored here; module deadlines (Vaccines,
  // Vehicles, Exams, Bills, Loans, Genealogy Anniversaries) aggregate live.
  final List<CustomCalendarEvent> _customEvents = [];

  List<CustomCalendarEvent> get customEvents =>
      List.unmodifiable(_customEvents);

  void addCustomEvent(CustomCalendarEvent event) {
    final e = event.id.isEmpty
        ? CustomCalendarEvent.fromJson({
            ...event.toJson(),
            'id': _newUniqueId('ev', _customEvents.map((x) => x.id)),
          })
        : event;
    _customEvents.add(e);
    if (!isExploreMode && eventReminderTime(e) != null) {
      unawaited(requestNotificationPermissionIfNeeded());
    }
    unawaited(_scheduleEventReminder(e));
    _commit();
  }

  void updateCustomEvent(CustomCalendarEvent updated) {
    final idx = _customEvents.indexWhere((e) => e.id == updated.id);
    if (idx != -1) {
      _customEvents[idx] = updated;
      if (!isExploreMode && eventReminderTime(updated) != null) {
        unawaited(requestNotificationPermissionIfNeeded());
      }
      unawaited(_scheduleEventReminder(updated));
      _commit();
    }
  }

  /// Lunar day/month of a death anniversary, with the leap mark when needed.
  static String _lunarDayMonth(ClanMember m) {
    final dm = '${m.deathLunarDay}/${m.deathLunarMonth}';
    return m.deathLunarLeap ? appL10n.lunarShortLeap(dm) : dm;
  }

  String _eventSubtitle(CustomCalendarEvent ev) {
    final t = [
      if (ev.timeLabel.isNotEmpty) ev.timeLabel,
      if (ev.place.isNotEmpty) ev.place,
      if (ev.attendeeNames.isNotEmpty) ev.attendeeNames.join(', '),
      if (ev.endDate != null)
        appL10n.healthUntil(
            '${ev.endDate!.day.toString().padLeft(2, '0')}/${ev.endDate!.month.toString().padLeft(2, '0')}'),
      if (ev.note.isNotEmpty) ev.note,
    ].join(' • ');
    return t.isEmpty ? ev.branch : t;
  }

  /// Next day (from [from]) the event happens, within about a year.
  DateTime? nextEventDay(CustomCalendarEvent ev, DateTime from) {
    final start = DateTime(from.year, from.month, from.day);
    for (var i = 0; i <= 400; i++) {
      final d = start.add(Duration(days: i));
      if (ev.occursOn(SolarDate.fromDateTime(d))) {
        // A multi-day event counts from its first day only.
        if (ev.endDate != null && !ev.repeatYearlySolar && !ev.isLunarYearly) {
          return d == ev.solarDate.toDateTime() ? d : null;
        }
        return d;
      }
    }
    return null;
  }

  /// When the next reminder of [ev] goes off, or null.
  DateTime? eventReminderTime(CustomCalendarEvent ev, [DateTime? now]) {
    final t = now ?? hubNow();
    if (ev.remindBefore == null) return null;
    final parts = (ev.startTime.isEmpty ? '08:00' : ev.startTime).split(':');
    final h = int.tryParse(parts.first) ?? 8;
    final m = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    var from = t.subtract(Duration(minutes: ev.remindBefore!));
    for (var i = 0; i < 3; i++) {
      final day = nextEventDay(ev, from);
      if (day == null) return null;
      final at = DateTime(day.year, day.month, day.day, h, m)
          .subtract(Duration(minutes: ev.remindBefore!));
      if (at.isAfter(t)) return at;
      from = day.add(const Duration(days: 1));
    }
    return null;
  }

  static int _eventAlarmId(String id) => 800000000 + (id.hashCode & 0x0FFFFFFF);

  Future<void> _scheduleEventReminder(CustomCalendarEvent ev) async {
    if (isExploreMode) return;
    final id = _eventAlarmId(ev.id);
    try {
      await alarmService.cancelReminder(id);
    } catch (_) {}
    final at = eventReminderTime(ev);
    if (at == null) return;
    try {
      await alarmService.scheduleOneShotReminder(
        id: id,
        title: ev.remindBefore == 0
            ? appL10n.taskReminderNow(ev.title)
            : appL10n.notifUpcoming(ev.title),
        body: [
          if (ev.timeLabel.isNotEmpty) ev.timeLabel,
          if (ev.place.isNotEmpty) ev.place,
        ].join(' · '),
        time: at,
      );
    } catch (_) {}
  }

  /// Events with a reminder whose reminder time has come and that have not
  /// started yet (shown in Hộp thư).
  List<({CustomCalendarEvent event, DateTime day})> eventsToRemind(
      [DateTime? now]) {
    final t = now ?? hubNow();
    final out = <({CustomCalendarEvent event, DateTime day})>[];
    for (final ev in _customEvents) {
      if (ev.remindBefore == null) continue;
      final day = nextEventDay(ev, t);
      if (day == null) continue;
      final parts = (ev.startTime.isEmpty ? '08:00' : ev.startTime).split(':');
      final startAt = DateTime(
          day.year,
          day.month,
          day.day,
          int.tryParse(parts.first) ?? 8,
          parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0);
      final remindAt = startAt.subtract(Duration(minutes: ev.remindBefore!));
      if (!t.isBefore(remindAt) && t.isBefore(startAt))
        out.add((event: ev, day: day));
    }
    return out;
  }

  void removeCustomEvent(String id) {
    _customEvents.removeWhere((e) => e.id == id);
    alarmService.cancelReminder(_eventAlarmId(id));
    _commit();
  }

  static String formatDdMmYyyy(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  static DateTime? parseDdMmYyyy(String raw) {
    final match = RegExp(r'(\d{1,2})/(\d{1,2})/(\d{4})').firstMatch(raw);
    if (match == null) return null;
    final d = int.tryParse(match.group(1)!);
    final m = int.tryParse(match.group(2)!);
    final y = int.tryParse(match.group(3)!);
    if (d == null || m == null || y == null) return null;
    if (m < 1 || m > 12 || d < 1 || d > 31) return null;
    return DateTime(y, m, d);
  }

  static bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// Aggregates all scheduled items across every space and module for a date.
  /// Past due and not done: one-time tasks, this month's bills, loan
  /// installments, vaccines, vehicle inspections.
  bool isCalendarItemOverdue(UnifiedCalendarItem it, [DateTime? now]) {
    final t = now ?? hubNow();
    final today = DateTime(t.year, t.month, t.day);
    if (it.isCompleted || !it.date.isBefore(today)) return false;
    if (it.id.startsWith('u_bill_')) {
      return it.date.year == today.year && it.date.month == today.month;
    }
    if (it.id.startsWith('u_loan_') ||
        it.id.startsWith('u_vac_') ||
        it.id.startsWith('u_veh_insp_') ||
        it.id.startsWith('u_pstep_')) {
      return true;
    }
    if (it.id.startsWith('u_task_')) {
      for (final task in _tasks) {
        if (task.id == it.sourceId) return task.recurrence == 'Một lần';
      }
    }
    return false;
  }

  /// Overdue items of the last [days] days, oldest first.
  List<UnifiedCalendarItem> overdueCalendarItems(
      {AppSpace? spaceFilter, int days = 30, DateTime? now}) {
    final t = now ?? hubNow();
    final today = DateTime(t.year, t.month, t.day);
    final out = <UnifiedCalendarItem>[];
    for (var i = days; i >= 1; i--) {
      final d = today.subtract(Duration(days: i));
      for (final it in unifiedEventsForDate(d, spaceFilter: spaceFilter)) {
        if (isCalendarItemOverdue(it, t)) out.add(it);
      }
    }
    return out;
  }

  List<UnifiedCalendarItem> unifiedEventsForDate(
    DateTime rawDate, {
    AppSpace? spaceFilter,
    CalendarSourceType? typeFilter,
  }) {
    final date = DateTime(rawDate.year, rawDate.month, rawDate.day);
    final cacheKey =
        '${date.year}-${date.month}-${date.day}-${spaceFilter?.name ?? 'all'}-${typeFilter?.name ?? 'all'}-${PlatformCapabilities.canAccessVault}';
    if (_calendarCacheRevision != _stateRevision) {
      _calendarCache.clear();
      _calendarCacheRevision = _stateRevision;
    } else {
      final cached = _calendarCache[cacheKey];
      if (cached != null) return cached;
    }
    final solar = SolarDate(day: date.day, month: date.month, year: date.year);
    final lunar = VietnameseLunarCalendar.solarToLunar(solar);
    final items = <UnifiedCalendarItem>[];

    bool matches(AppSpace space, CalendarSourceType type) {
      if (spaceFilter != null && space != spaceFilter) return false;
      if (typeFilter != null && type != typeFilter) return false;
      return true;
    }

    // 1. Genealogy Death Anniversaries (Clan), within the chosen scope
    if (matches(AppSpace.clan, CalendarSourceType.anniversary)) {
      for (final m in genealogy.members) {
        if (!isAnniversaryInScope(m)) continue;
        if (!m.isAlive &&
            m.deathLunarDay != null &&
            m.deathLunarMonth != null) {
          final annivSolar = VietnameseLunarCalendar.getDeathAnniversarySolar(
            m.deathLunarDay!,
            m.deathLunarMonth!,
            m.deathLunarLeap,
            lunar.year,
          );
          if (annivSolar == solar) {
            items.add(UnifiedCalendarItem(
              id: 'u_anniv_${VietnameseLunarCalendar.anniversaryOccurrenceKey(m.id, solar)}',
              sourceId: m.id,
              sourceType: CalendarSourceType.anniversary,
              space: AppSpace.clan,
              date: date,
              title: appL10n.commonAnniversaryOf(m.relation, m.name),
              subtitle: m.biography.isNotEmpty
                  ? m.biography
                  : appL10n.calAnnivClanSub(m.branch),
              lunarLabel:
                  appL10n.calLunarDateLabel(_lunarDayMonth(m)),
              heritageKeyword: 'Giỗ', // l10n-ignore: matched keyword
              burialMemberId: m.id,
              familySide: familySideOf(m),
            ));
          }
        }
      }
    }

    // 2. Vietnamese Cultural Calendar: Rằm, Mùng 1, Exact 24 Tiết Khí & National/Traditional Holidays
    final culturalMarkers =
        VietnameseLunarCalendar.getCulturalMarkersForDate(date);
    for (final mk in culturalMarkers) {
      final mkSpace = mk.kind == CulturalMarkerKind.solarHoliday
          ? AppSpace.family
          : AppSpace.clan;
      // Holidays and solar terms are for everyone: shown whatever the
      // space filter.
      final allowType =
          typeFilter == null || typeFilter == CalendarSourceType.holiday;
      if (allowType) {
        items.add(UnifiedCalendarItem(
          id: 'u_hol_${mk.id}_${date.year}_${date.month}_${date.day}',
          sourceId: mk.id,
          sourceType: CalendarSourceType.holiday,
          space: mkSpace,
          date: date,
          title: mk.title,
          subtitle: mk.subtitle,
          lunarLabel: lunar.fullLabel,
          heritageKeyword: mk.heritageKeyword,
          isTombSweepingOccasion: mk.isTombSweepingOccasion,
          isCommon: true,
        ));
      }
    }

    // 3. Standalone Custom Events
    for (final ev in _customEvents) {
      if (ev.occursOn(solar)) {
        final type = ev.isClanAnniversary
            ? CalendarSourceType.anniversary
            : CalendarSourceType.event;
        if (matches(ev.spaceOwner, type)) {
          items.add(UnifiedCalendarItem(
            id: 'u_ev_${ev.id}',
            sourceId: ev.id,
            sourceType: type,
            space: ev.spaceOwner,
            date: date,
            title:
                ev.timeLabel.isEmpty ? ev.title : '${ev.startTime} ${ev.title}',
            subtitle: _eventSubtitle(ev),
            lunarLabel: ev.lunarLabelOn(solar),
            familySide: ev.isClanAnniversary && ev.spaceOwner == AppSpace.clan
                ? (spaceSettings(AppSpace.clan).clanSide.isEmpty
                    ? null
                    : spaceSettings(AppSpace.clan).clanSide)
                : null,
          ));
        }
      }
    }

    // 4. Recurring Bills (monthly due day)
    final lastDayOfMonth = DateTime(date.year, date.month + 1, 0).day;
    for (final bill in _recurringBills) {
      final effectiveDay = bill.dueDayOfMonth.clamp(1, lastDayOfMonth);
      if (date.day == effectiveDay &&
          matches(bill.spaceOwner, CalendarSourceType.finance)) {
        items.add(UnifiedCalendarItem(
          id: 'u_bill_${bill.id}_${date.year}_${date.month}',
          sourceId: bill.id,
          sourceType: CalendarSourceType.finance,
          space: bill.spaceOwner,
          date: date,
          title: appL10n.calItemBillDue(bill.title),
          subtitle: bill.paidThisMonth
              ? appL10n.calItemBillPaidThisMonth
              : appL10n.calItemBillMonthlyOn(bill.dueDayOfMonth),
          isCompleted: bill.paidThisMonth,
          amountVnd: bill.estimatedAmount.toDouble(),
        ));
      }
    }

    // 5. Loan Payment Deadlines
    for (final loan in _loans) {
      final due = parseDdMmYyyy(loan.dueDate);
      if (due != null &&
          _isSameDay(due, date) &&
          matches(loan.spaceOwner, CalendarSourceType.finance)) {
        items.add(UnifiedCalendarItem(
          id: 'u_loan_${loan.id}',
          sourceId: loan.id,
          sourceType: CalendarSourceType.finance,
          space: loan.spaceOwner,
          date: date,
          title: appL10n.calItemInstallment(loan.title),
          subtitle: loan.lender,
          isCompleted: loan.paidThisMonth,
          amountVnd: loan.monthlyPayment.toDouble(),
        ));
      }
    }

    // 6. Vaccine Shots (Health)
    for (final shot in _vaccines) {
      final dt = parseDdMmYyyy(shot.scheduledDate);
      if (dt != null &&
          _isSameDay(dt, date) &&
          matches(shot.spaceOwner, CalendarSourceType.health)) {
        items.add(UnifiedCalendarItem(
          id: 'u_vac_${shot.id}',
          sourceId: shot.id,
          sourceType: CalendarSourceType.health,
          space: shot.spaceOwner,
          date: date,
          title: appL10n.calItemVaccine(shot.name),
          subtitle: '${shot.memberName} • ${shot.clinicNote}',
          isCompleted: shot.completed,
        ));
      }
    }

    // 6b. Follow-up visits (tái khám)
    if (matches(AppSpace.family, CalendarSourceType.health)) {
      for (final v in _medicalVisits) {
        final dt = parseDdMmYyyy(v.nextVisit);
        if (dt == null || !_isSameDay(dt, date)) continue;
        items.add(UnifiedCalendarItem(
          id: 'u_revisit_${v.id}',
          sourceId: v.id,
          sourceType: CalendarSourceType.health,
          space: AppSpace.family,
          date: date,
          title: appL10n.calItemRevisit(v.personName),
          subtitle: [
            if (v.place.isNotEmpty) v.place,
            if (v.diagnosis.isNotEmpty) v.diagnosis
          ].join(' • '),
        ));
      }
    }

    // 7. Exam Schedules (Education)
    for (final exam in _examSchedules) {
      final dt = parseDdMmYyyy(exam.examDate);
      if (dt != null &&
          _isSameDay(dt, date) &&
          matches(exam.spaceOwner, CalendarSourceType.education)) {
        items.add(UnifiedCalendarItem(
          id: 'u_exam_${exam.id}',
          sourceId: exam.id,
          sourceType: CalendarSourceType.education,
          space: exam.spaceOwner,
          date: date,
          title: exam.title,
          subtitle: '${exam.studentName} • ${exam.notes}',
        ));
      }
    }

    // 8. Vehicle Inspection & Insurance Deadlines
    for (final v in _vehicles) {
      final insp = v.kindInfo.isCar ? parseDdMmYyyy(v.inspectionDue) : null;
      final road = v.kindInfo.isCar ? parseDdMmYyyy(v.roadFeeDue) : null;
      if (road != null &&
          _isSameDay(road, date) &&
          matches(v.spaceOwner, CalendarSourceType.vehicle)) {
        items.add(UnifiedCalendarItem(
          id: 'u_veh_road_${v.id}',
          sourceId: v.id,
          sourceType: CalendarSourceType.vehicle,
          space: v.spaceOwner,
          date: date,
          title: appL10n.calItemRoadFee(v.name, v.plate),
          subtitle: appL10n.calItemRoadFeeSub,
        ));
      }
      final rent = batteryRentDue(v, now: date);
      if (rent != null &&
          _isSameDay(rent, date) &&
          matches(v.spaceOwner, CalendarSourceType.vehicle)) {
        items.add(UnifiedCalendarItem(
          id: 'u_veh_rent_${v.id}',
          sourceId: v.id,
          sourceType: CalendarSourceType.vehicle,
          space: v.spaceOwner,
          date: date,
          title: appL10n.calItemBatteryRent(v.name),
          subtitle: formatVnd(v.batteryRent),
        ));
      }
      if (insp != null &&
          _isSameDay(insp, date) &&
          matches(v.spaceOwner, CalendarSourceType.vehicle)) {
        items.add(UnifiedCalendarItem(
          id: 'u_veh_insp_${v.id}',
          sourceId: v.id,
          sourceType: CalendarSourceType.vehicle,
          space: v.spaceOwner,
          date: date,
          title: appL10n.calItemInspection(v.name, v.plate),
          subtitle: appL10n.calItemInspectionSub,
        ));
      }
      final ins = parseDdMmYyyy(v.insuranceDue);
      if (ins != null &&
          _isSameDay(ins, date) &&
          matches(v.spaceOwner, CalendarSourceType.vehicle)) {
        items.add(UnifiedCalendarItem(
          id: 'u_veh_ins_${v.id}',
          sourceId: v.id,
          sourceType: CalendarSourceType.vehicle,
          space: v.spaceOwner,
          date: date,
          title: appL10n.calItemInsurance(v.name, v.plate),
          subtitle: appL10n.calItemInsuranceSub,
        ));
      }
    }

    // 9. Household Tasks & To-dos (due date, weekday repeat, hourly repeat)
    for (final task in _tasks) {
      final dt = parseDdMmYyyy(task.dueDate);
      final matchesRecurrence = task.occursOnDate(date, dt);
      if (matchesRecurrence &&
          matches(task.spaceOwner, CalendarSourceType.task)) {
        final assigneeLabel =
            resolveMemberNames(task.assigneeIds, task.assignee);
        items.add(UnifiedCalendarItem(
          id: 'u_task_${task.id}_${date.year}_${date.month}_${date.day}',
          sourceId: task.id,
          sourceType: CalendarSourceType.task,
          space: task.spaceOwner,
          date: date,
          title: task.title,
          subtitle: '$assigneeLabel • ${task.scheduleSummary}',
          isCompleted: task.isCompletedAt(),
        ));
      }
    }

    // 10a. Plan steps on their due day.
    for (final plan in _plans) {
      if (plan.closed || !matches(plan.spaceOwner, CalendarSourceType.plan))
        continue;
      for (final st in plan.steps) {
        final d = parseDdMmYyyy(st.dueDate);
        if (d == null || !_isSameDay(d, date)) continue;
        items.add(UnifiedCalendarItem(
          id: 'u_pstep_${st.id}',
          sourceId: plan.id,
          sourceType: CalendarSourceType.plan,
          space: plan.spaceOwner,
          date: date,
          title: st.title,
          subtitle:
              '${plan.title}${st.assignee.isNotEmpty ? ' • ${resolveMemberName(st.assigneeId, st.assignee)}' : ''}',
          isCompleted: st.done,
        ));
      }
    }

    // 10. Family / Clan Plans (start & end dates)
    for (final plan in _plans) {
      final start = parseDdMmYyyy(plan.startDate);
      final end = parseDdMmYyyy(plan.endDate);
      if (matches(plan.spaceOwner, CalendarSourceType.plan)) {
        if (start != null && _isSameDay(start, date)) {
          items.add(UnifiedCalendarItem(
            id: 'u_plan_start_${plan.id}',
            sourceId: plan.id,
            sourceType: CalendarSourceType.plan,
            space: plan.spaceOwner,
            date: date,
            title: appL10n.calItemPlanStart(plan.title),
            subtitle:
                appL10n.calItemPlanLeader(
              plan.leader, plan.completedSteps, plan.steps.length),
            isCompleted: plan.steps.isNotEmpty &&
                plan.completedSteps == plan.steps.length,
          ));
        } else if (end != null && _isSameDay(end, date)) {
          items.add(UnifiedCalendarItem(
            id: 'u_plan_end_${plan.id}',
            sourceId: plan.id,
            sourceType: CalendarSourceType.plan,
            space: plan.spaceOwner,
            date: date,
            title: appL10n.calItemPlanEnd(plan.title),
            subtitle:
                appL10n.calItemPlanLeader(
              plan.leader, plan.completedSteps, plan.steps.length),
            isCompleted: plan.steps.isNotEmpty &&
                plan.completedSteps == plan.steps.length,
          ));
        }
      }
    }

    // 11. Paper expiry and the 90/30-day reminders (DEC-014)
    if (PlatformCapabilities.canAccessVault) {
      for (final d in _vaultDocs) {
        final exp = parseDdMmYyyy(d.expiryDate);
        if (exp == null) continue;
        final space = ownerCodeToSpace(d.spaceOwner);
        if (!matches(space, CalendarSourceType.event)) continue;
        final left = _calendarDayDiff(date, exp);
        if (left == 0 || docExpiryRemindDays.contains(left)) {
          items.add(UnifiedCalendarItem(
            id: 'u_docexp_${d.id}_$left',
            sourceId: d.id,
            sourceType: CalendarSourceType.event,
            space: space,
            date: date,
            title: left == 0
                ? appL10n.calItemDocExpired(d.title)
                : appL10n.calItemDocExpiresIn(left, d.title),
            subtitle: appL10n.calItemDocSub(d.type, d.expiryDate),
          ));
        }
      }
    }

    // 12. Extra classes and school runs by weekday (DEC-013)
    if (matches(AppSpace.family, CalendarSourceType.education)) {
      for (final c in classesOn(date)) {
        items.add(UnifiedCalendarItem(
          id: 'u_class_${c.id}_${date.year}_${date.month}_${date.day}',
          sourceId: c.id,
          sourceType: CalendarSourceType.education,
          space: AppSpace.family,
          date: date,
          title:
              '${c.time.isEmpty ? '' : '${c.time} '}${c.subject}: ${c.personName}',
          subtitle: [
            if (c.place.isNotEmpty) c.place,
            if (c.driver.isNotEmpty) appL10n.eduDriverLine(c.driver),
          ].join(' • '),
        ));
      }
    }

    final frozen = List<UnifiedCalendarItem>.unmodifiable(items);
    _calendarCache[cacheKey] = frozen;
    return frozen;
  }

  List<UnifiedCalendarItem> unifiedEventsInRange(
    DateTime start,
    DateTime end, {
    AppSpace? spaceFilter,
    CalendarSourceType? typeFilter,
  }) {
    final result = <UnifiedCalendarItem>[];
    var cursor = DateTime(start.year, start.month, start.day);
    final endDay = DateTime(end.year, end.month, end.day);
    while (!cursor.isAfter(endDay)) {
      result.addAll(unifiedEventsForDate(
        cursor,
        spaceFilter: spaceFilter,
        typeFilter: typeFilter,
      ));
      cursor = cursor.add(const Duration(days: 1));
    }
    return result;
  }

  List<UnifiedCalendarItem> todayUnifiedItems({AppSpace? spaceFilter}) =>
      unifiedEventsForDate(hubNow(), spaceFilter: spaceFilter);

  List<UnifiedCalendarItem> upcomingUnifiedItems({
    int days = 7,
    AppSpace? spaceFilter,
  }) {
    final now = hubNow();
    final tomorrow =
        DateTime(now.year, now.month, now.day).add(const Duration(days: 1));
    return unifiedEventsInRange(
      tomorrow,
      tomorrow.add(Duration(days: days - 1)),
      spaceFilter: spaceFilter,
    );
  }

  /// Backwards-compatible per-date custom/anniversary event query.
  List<CustomCalendarEvent> eventsForDate(SolarDate date) {
    final results = <CustomCalendarEvent>[];
    for (final ev in _customEvents) {
      if (ev.occursOn(date)) results.add(ev);
    }

    final lunar = VietnameseLunarCalendar.solarToLunar(date);
    for (final m in genealogy.members) {
      if (!m.isAlive && m.deathLunarDay != null && m.deathLunarMonth != null) {
        final solarForLunarYear =
            VietnameseLunarCalendar.getDeathAnniversarySolar(
          m.deathLunarDay!,
          m.deathLunarMonth!,
          m.deathLunarLeap,
          lunar.year,
        );
        if (solarForLunarYear == date) {
          results.add(CustomCalendarEvent(
            id: 'anniv_${VietnameseLunarCalendar.anniversaryOccurrenceKey(m.id, date)}',
            title: appL10n.commonAnniversaryOf(m.relation, m.name),
            solarDate: date,
            lunarLabel:
                appL10n.calAnnivLunarAtHall(_lunarDayMonth(m)),
            isClanAnniversary: true,
            branch: m.branch,
            note: m.biography.isNotEmpty
                ? m.biography
                : appL10n.calAnnivAutoNote,
            isEditable: false,
            spaceOwner: AppSpace.clan,
          ));
        }
      }
    }

    if (VietnameseLunarCalendar.isFullOrNewMoon(lunar)) {
      results.add(CustomCalendarEvent(
        id: 'moon_${date.year}_${date.month}_${date.day}',
        title: lunar.day == 15
            ? appL10n.markerLunarFullTitle(lunar.month)
            : appL10n.markerLunarFirstTitle(lunar.month),
        solarDate: date,
        lunarLabel: lunar.fullLabel,
        isClanAnniversary: false,
        branch: appL10n.commonLunarCalendar,
        note: appL10n.calMoonNote,
        isEditable: false,
        spaceOwner: AppSpace.clan,
      ));
    }

    return results;
  }

  /// Bên Nội / Bên Ngoại / Nhà thông gia of a family-tree person, seen
  /// from me (DEC-005).
  String familySideOf(ClanMember m) {
    switch (m.side) {
      case 'MATERNAL':
        return 'ngoai';
      case 'SPOUSE':
        return 'thongGia';
      default:
        final clanSide = spaceSettings(AppSpace.clan).clanSide;
        return clanSide.isEmpty ? 'noi' : clanSide;
    }
  }

  /// My direct line: ancestors, their brothers and sisters (cô dì chú bác),
  /// plus the clan founder (Giỗ Tổ).
  Set<String>? _directLineCache;
  int _directLineRev = -1;

  Set<String> _directLineIds() {
    if (_directLineCache != null && _directLineRev == _stateRevision) {
      return _directLineCache!;
    }
    _directLineRev = _stateRevision;
    return _directLineCache = _computeDirectLineIds();
  }

  Set<String> _computeDirectLineIds() {
    final ego = genealogy.egoMember;
    if (ego == null) return const {};
    final byId = {for (final m in genealogy.members) m.id: m};
    final ancestors = <String>[];
    var cur = ego.parentId;
    while (cur != null && byId.containsKey(cur) && !ancestors.contains(cur)) {
      ancestors.add(cur);
      cur = byId[cur]!.parentId;
    }
    final out = <String>{...ancestors};
    // Siblings of each ancestor (children of the ancestor's parent).
    for (final a in ancestors) {
      final p = byId[a]!.parentId;
      if (p == null) continue;
      for (final m in genealogy.members) {
        if (m.parentId == p) out.add(m.id);
      }
    }
    // Founder: the earliest generation in the tree.
    if (genealogy.members.isNotEmpty) {
      final minGen = genealogy.members
          .map((m) => m.generation)
          .reduce((a, b) => a < b ? a : b);
      for (final m in genealogy.members) {
        if (m.generation == minGen) out.add(m.id);
      }
    }
    return out;
  }

  /// Close family on the tree (DEC-006): my parents and grandparents and
  /// everyone descending from my grandparents (siblings, cô dì chú bác,
  /// cousins…), plus my own descendants.
  Set<String> closeFamilyIds() {
    final ego = genealogy.egoMember;
    if (ego == null) return const {};
    final byId = {for (final m in genealogy.members) m.id: m};
    final roots = <String>{ego.id};
    var cur = ego.parentId;
    for (var depth = 0; depth < 2 && cur != null; depth++) {
      roots.add(cur);
      cur = byId[cur]?.parentId;
    }
    final children = <String, List<String>>{};
    for (final m in genealogy.members) {
      if (m.parentId != null) {
        children.putIfAbsent(m.parentId!, () => []).add(m.id);
      }
    }
    final out = <String>{...roots};
    final stack = [...roots];
    while (stack.isNotEmpty) {
      final id = stack.removeLast();
      for (final c in children[id] ?? const <String>[]) {
        if (out.add(c)) stack.add(c);
      }
    }
    // Spouses of close family are close too.
    for (final m in genealogy.members) {
      if (m.spouseId != null && out.contains(m.spouseId)) out.add(m.id);
    }
    return out;
  }

  /// Whether I may see this person's phone and address (DEC-006): myself,
  /// my own family space, close family on the tree, or they share it with
  /// the whole clan.
  bool canSeeContactOf(String personId) {
    if (personId == actorPersonIdFor(AppSpace.family) ||
        personId == actorPersonIdFor(AppSpace.clan) ||
        personId == currentActorPersonId) {
      return true;
    }
    final inMyFamily = spaceSettings(AppSpace.family)
        .members
        .any((m) => m.effectivePersonId == personId);
    if (inMyFamily) return true;
    final tree = genealogy.findMember(personId);
    if (tree == null) return true; // not a clan record: family data
    if (tree.shareContactWithClan) return true;
    return closeFamilyIds().contains(personId);
  }

  /// Whether a giỗ is reminded under the clan's scope setting (DEC-005).
  bool isAnniversaryInScope(ClanMember m) {
    final scope = spaceSettings(AppSpace.clan).anniversaryScope;
    if (scope >= 3) return true;
    if (_directLineIds().contains(m.id)) return true;
    if (scope == 2) {
      final ego = genealogy.egoMember;
      return ego != null && m.branch == ego.branch;
    }
    return false;
  }

  ({ClanMember member, SolarDate solarDate, int daysUntil})? getNextAnniversary(
    DateTime referenceDate,
  ) {
    final today =
        DateTime(referenceDate.year, referenceDate.month, referenceDate.day);
    ({ClanMember member, SolarDate solarDate, int daysUntil})? best;

    for (final m in genealogy.members) {
      if (!isAnniversaryInScope(m)) continue;
      if (!m.isAlive && m.deathLunarDay != null && m.deathLunarMonth != null) {
        final upcoming = VietnameseLunarCalendar.getUpcomingAnniversarySolar(
          m.deathLunarDay!,
          m.deathLunarMonth!,
          m.deathLunarLeap,
          today,
        );
        final diff = _calendarDayDiff(today, upcoming.toDateTime());
        if (best == null || diff < best.daysUntil) {
          best = (member: m, solarDate: upcoming, daysUntil: diff);
        }
      }
    }
    return best;
  }

  // ==================== BACKUP, RESTORE & RESET ====================
  /// Snapshot of all data, taken just before a delete so the "Hoàn tác"
  /// SnackBar can put everything back exactly as it was.
  String takeUndoSnapshot() => jsonEncode(toJson());

  /// Restores a snapshot from [takeUndoSnapshot].
  ///
  /// [after]: a second snapshot taken right after the action. When the
  /// phone is bound to a family on the server, other phones may have changed
  /// data since the action: then only records that still look exactly as the
  /// action left them go back (see [mergeUndo]); everything else stays.
  /// Without [after], or when not bound, the whole snapshot comes back.
  void restoreUndoSnapshot(String snapshot, {String? after}) {
    if (after == null || !isAnyCloudBound) {
      importBackupJson(snapshot);
      return;
    }
    final Map<String, dynamic> before;
    final Map<String, dynamic> done;
    try {
      before = jsonDecode(snapshot) as Map<String, dynamic>;
      done = jsonDecode(after) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final merged = mergeUndo(
      before: before,
      after: done,
      current: jsonDecode(jsonEncode(toJson())) as Map<String, dynamic>,
    );
    importBackupJson(jsonEncode(merged));
  }

  String exportBackupJson() =>
      const JsonEncoder.withIndent('  ').convert(toJson());

  /// Replaces the data with a backup. A file that is not a Family Hub
  /// backup is refused; one that breaks halfway leaves the data as it was.
  bool importBackupJson(String rawJson) {
    Map<String, dynamic> decoded;
    try {
      final d = jsonDecode(rawJson.trim());
      if (d is! Map<String, dynamic>) return false;
      decoded = d;
    } catch (_) {
      return false;
    }
    if (!decoded.containsKey('spaceSettings') &&
        !decoded.containsKey('authAccount')) {
      return false;
    }
    final before = toJson();
    // Gắn với nhà trên server là việc của máy, không theo bản sao lưu:
    // khôi phục hay hoàn tác không bao giờ gắn hay bỏ gắn tài khoản.
    final cloud = _authAccount;
    try {
      _applyJson(decoded);
      _authAccount = _authAccount.copyWith(clearCloud: true).copyWith(
            cloudUid: cloud.cloudUid,
            cloudFamilyId: cloud.cloudFamilyId,
            cloudPersonId: cloud.cloudPersonId,
            cloudLevel: cloud.cloudLevel,
            cloudClanId: cloud.cloudClanId,
            cloudClanPersonId: cloud.cloudClanPersonId,
            cloudClanLevel: cloud.cloudClanLevel,
            cloudClanDuties: cloud.cloudClanDuties,
            cloudClanBranchKey: cloud.cloudClanBranchKey,
          );
      _commit();
      return true;
    } catch (_) {
      try {
        _applyJson(jsonDecode(jsonEncode(before)) as Map<String, dynamic>);
      } catch (_) {}
      _invalidateComputedCaches();
      notifyListeners();
      return false;
    }
  }

  // ==================== FULL JSON SERIALIZATION ====================
  Map<String, dynamic> toJson() {
    _syncActiveSpaceInstance();
    return {
      'activeSpace': _activeSpace.name,
      'isSeniorMode': _isSeniorMode,
      'backendUrl': _backendUrl,
      'authAccount': _authAccount.toJson(),
      'persons': _persons.values.map((e) => e.toJson()).toList(),
      'spaceInstances': _spaceInstances.map((e) => e.toJson()).toList(),
      'clanEnabled': _clanEnabled,
      'activeSpaceInstanceIds': {
        for (final entry in _activeSpaceInstanceIds.entries)
          entry.key.name: entry.value,
      },
      'spaceInvites': _spaceInvites.map((e) => e.toJson()).toList(),
      'claimRequests': _claimRequests.map((e) => e.toJson()).toList(),
      'savedNotifications': _savedNotifications.map((e) => e.toJson()).toList(),
      'readNotificationIds': _readNotificationIds.toList(),
      'archivedNotificationIds': _archivedNotificationIds.toList(),
      'snoozedNotificationUntilIso': _snoozedNotificationUntilIso,
      'familyMessages': _familyMessages.map((e) => e.toJson()).toList(),
      'eventRsvps': _eventRsvps.map((e) => e.toJson()).toList(),
      'eventInvitations': _invitations.map((e) => e.toJson()).toList(),
      'treeChanges': _treeChanges.map((e) => e.toJson()).toList(),
      'mergeSnapshots': _mergeSnapshots,
      'appSettings': _appSettings.toJson(),
      'userProfile': _userProfile.toJson(),
      'spaceSettings': {
        for (final entry in _spaceSettings.entries)
          entry.key.name: entry.value.toJson(),
      },
      'careLastContactedIso': _careLastContactedIso,
      'careSnoozedUntilIso': _careSnoozedUntilIso,
      'careMutedPersonIds': _careMutedPersonIds.toList(),
      'loveMessages': _loveMessages.map((e) => e.toJson()).toList(),
      'medicineDoses': _medicineDoses.map((e) => e.toJson()).toList(),
      'menu': _menu,
      'mealSlots': _mealSlots,
      'dishes': _dishes.map((e) => e.toJson()).toList(),
      'shoppingList': _shoppingList.map((e) => e.toJson()).toList(),
      'expenses': _expenses.map((e) => e.toJson()).toList(),
      'recurringBills': _recurringBills.map((e) => e.toJson()).toList(),
      'loans': _loans.map((e) => e.toJson()).toList(),
      'categoryBudgets': _categoryBudgets,
      'fundCampaigns': _fundCampaigns.map((e) => e.toJson()).toList(),
      'fundEntries': _fundEntries.map((e) => e.toJson()).toList(),
      'fundAccount': _fundAccount.toJson(),
      'splits': _splits.map((e) => e.toJson()).toList(),
      'wheelOptions': _wheelOptions,
      'medicalVisits': _medicalVisits.map((e) => e.toJson()).toList(),
      'medicineStocks': _medicineStocks.map((e) => e.toJson()).toList(),
      'medTakes': _medTakes.map((e) => e.toJson()).toList(),
      'vitals': _vitals.map((e) => e.toJson()).toList(),
      'dietTags': _dietTags,
      'classSchedules': _classSchedules.map((e) => e.toJson()).toList(),
      'studentProfiles': _studentProfiles.map((e) => e.toJson()).toList(),
      'termResults': _termResults.map((e) => e.toJson()).toList(),
      'schoolFees': _schoolFees.map((e) => e.toJson()).toList(),
      'maintenanceLogs': _maintenanceLogs.map((e) => e.toJson()).toList(),
      'appliances': _appliances.map((e) => e.toJson()).toList(),
      'applianceRepairs': _applianceRepairs.map((e) => e.toJson()).toList(),
      'scholarshipSubmissions':
          _scholarshipSubmissions.map((e) => e.toJson()).toList(),
      'scholarshipRounds': _scholarshipRounds.map((e) => e.toJson()).toList(),
      'vaultDocs': _vaultDocs.map((e) => e.toJson()).toList(),
      'vaultAuditLogs': _vaultAuditLogs.map((e) => e.toJson()).toList(),
      'emergencyGrant': _emergencyGrant.toJson(),
      'vaccines': _vaccines.map((e) => e.toJson()).toList(),
      'vehicles': _vehicles.map((e) => e.toJson()).toList(),
      'sharedNotes': _sharedNotes.map((e) => e.toJson()).toList(),
      'examSchedules': _examSchedules.map((e) => e.toJson()).toList(),
      'scholarshipAwards': _scholarshipAwards.map((e) => e.toJson()).toList(),
      'seniorContacts': _seniorContacts.map((e) => e.toJson()).toList(),
      'sosLog': _sosLog.map((e) => e.toJson()).toList(),
      'customEvents': _customEvents.map((e) => e.toJson()).toList(),
      'tasks': _tasks.map((e) => e.toJson()).toList(),
      'plans': _plans.map((e) => e.toJson()).toList(),
      'heritageArticles': _heritageArticles.map((e) => e.toJson()).toList(),
      'actingMemberId': _actingMemberId,
      'genealogy': genealogy.toJson(),
    };
  }

  /// [partial]: chỉ chạm vào các khoá có trong [j] (dùng cho đồng bộ).
  /// [protectFundEntries]: khi nhận từ xa, sổ quỹ chỉ thêm, không xoá và chỉ
  /// nhận chuyển trạng thái xác nhận `false -> true`.
  void _applyJson(
    Map<String, dynamic> j, {
    bool partial = false,
    bool rebuildPersons = true,
    bool protectFundEntries = false,
    SyncScope? remoteScope,
  }) {
    if (j['activeSpace'] is String) {
      _activeSpace = AppSpace.values.firstWhere(
        (s) => s.name == j['activeSpace'],
        orElse: () => AppSpace.family,
      );
    }
    if (j['isSeniorMode'] is bool) _isSeniorMode = j['isSeniorMode'] as bool;
    if (j['backendUrl'] is String) _backendUrl = j['backendUrl'] as String;
    if (j.containsKey('actingMemberId')) {
      _actingMemberId = j['actingMemberId'] as String?;
    }
    if (j['authAccount'] is Map<String, dynamic>) {
      _authAccount =
          AuthAccount.fromJson(j['authAccount'] as Map<String, dynamic>);
    }

    if (j['appSettings'] is Map<String, dynamic>) {
      _appSettings =
          AppSettings.fromJson(j['appSettings'] as Map<String, dynamic>);
    }
    if (j['userProfile'] is Map<String, dynamic>) {
      final incoming = UserProfileSettings.fromJson(
          j['userProfile'] as Map<String, dynamic>);
      _userProfile = (remoteScope == SyncScope.personal &&
              incoming.email.trim().isEmpty &&
              _userProfile.email.trim().isNotEmpty)
          ? incoming.copyWith(email: _userProfile.email)
          : incoming;
    }

    final defaults = SpaceSettings.createDefaults();
    if (j['spaceSettings'] is Map<String, dynamic>) {
      final rawSpaces = j['spaceSettings'] as Map<String, dynamic>;
      for (final space in AppSpace.values) {
        final rawSpace = rawSpaces[space.name];
        if (rawSpace is Map<String, dynamic>) {
          _spaceSettings[space] =
              SpaceSettings.fromJson(rawSpace, defaults[space]!);
        }
      }
    } else if (j['enabledModules'] is Map<String, dynamic>) {
      // Legacy fallback migration from v1-v4 single enabledModules map
      final mods = j['enabledModules'] as Map<String, dynamic>;
      final currentFam = _spaceSettings[AppSpace.family]!;
      final nextMap = Map<OptionalModule, bool>.from(currentFam.enabledModules);
      for (final m in OptionalModule.values) {
        if (mods[m.name] is bool) nextMap[m] = mods[m.name] as bool;
      }
      _spaceSettings[AppSpace.family] =
          currentFam.copyWith(enabledModules: nextMap);
    }

    if (!partial || j.containsKey('clanEnabled')) {
      _clanEnabled = j['clanEnabled'] as bool? ?? true;
    }
    if (j['spaceInstances'] is List<dynamic>) {
      final rawInstances = j['spaceInstances'] as List<dynamic>;
      if (rawInstances.isNotEmpty) {
        _spaceInstances
          ..clear()
          ..addAll(rawInstances.map((e) {
            final map = e as Map<String, dynamic>;
            return SpaceInstance.fromJson(map, defaults);
          }));
      }
    } else if (!partial) {
      _spaceInstances.clear();
      _initDefaultSpaceInstances();
    }

    if (j['activeSpaceInstanceIds'] is Map<String, dynamic>) {
      final rawActive = j['activeSpaceInstanceIds'] as Map<String, dynamic>;
      for (final sp in AppSpace.values) {
        final id = rawActive[sp.name] as String?;
        if (id != null && id.isNotEmpty) {
          _activeSpaceInstanceIds[sp] = id;
          final found = _spaceInstances.where((s) => s.id == id).toList();
          if (found.isNotEmpty) {
            _spaceSettings[sp] = found.first.settings;
          }
        }
      }
    }

    void loadList<T>(
      String key,
      List<T> target,
      T Function(Map<String, dynamic>) parser,
    ) {
      final raw = j[key] as List<dynamic>?;
      if (raw != null) {
        if (partial) {
          // Đọc hết trước; một bản ghi hỏng thì danh sách cũ còn nguyên.
          final parsed = [
            for (final e in raw) parser(e as Map<String, dynamic>),
          ];
          target
            ..clear()
            ..addAll(parsed);
          return;
        }
        target
          ..clear()
          ..addAll(raw.map((e) => parser(e as Map<String, dynamic>)));
      }
    }

    if (j['persons'] is List<dynamic>) {
      _persons.clear();
      for (final item in j['persons'] as List<dynamic>) {
        final p = PersonRecord.fromJson(item as Map<String, dynamic>);
        _persons[p.id] = p;
      }
    }
    loadList('spaceInvites', _spaceInvites, SpaceInvite.fromJson);
    loadList('claimRequests', _claimRequests, ProfileClaimRequest.fromJson);
    loadList(
        'savedNotifications', _savedNotifications, HubNotification.fromJson);
    if (j['readNotificationIds'] is List<dynamic>) {
      _readNotificationIds
        ..clear()
        ..addAll((j['readNotificationIds'] as List<dynamic>)
            .map((e) => e.toString()));
    }
    if (j['archivedNotificationIds'] is List<dynamic>) {
      _archivedNotificationIds
        ..clear()
        ..addAll((j['archivedNotificationIds'] as List<dynamic>)
            .map((e) => e.toString()));
    }
    if (j['snoozedNotificationUntilIso'] is Map<String, dynamic>) {
      _snoozedNotificationUntilIso
        ..clear()
        ..addAll((j['snoozedNotificationUntilIso'] as Map<String, dynamic>)
            .map((k, v) => MapEntry(k, v.toString())));
    }
    if (!partial) {
      pruneNotifications(commit: false);
      loadList('familyMessages', _familyMessages, FamilyMessage.fromJson);
    } else {
      List<FamilyMessage>? nextFamilyMessages;
      if (j.containsKey('familyMessages') && j['familyMessages'] != null) {
        final raw = j['familyMessages'] as List<dynamic>;
        final incoming = [
          for (final e in raw)
            FamilyMessage.fromJson(
              e is Map<String, dynamic>
                  ? e
                  : Map<String, dynamic>.from(e as Map),
            ),
        ];
        final hasDirectInIncoming = !j.containsKey('directMessages') &&
            remoteScope == null &&
            incoming.any((m) => m.channel == MessageChannelType.direct);
        if (hasDirectInIncoming) {
          nextFamilyMessages = incoming;
        } else if (remoteScope == SyncScope.family) {
          nextFamilyMessages = [
            for (final m in incoming)
              if (m.channel != MessageChannelType.direct &&
                  m.channel != MessageChannelType.clanBroadcast)
                m,
            for (final m in _familyMessages)
              if (m.channel == MessageChannelType.direct ||
                  m.channel == MessageChannelType.clanBroadcast)
                m,
          ];
        } else if (remoteScope == SyncScope.clan) {
          nextFamilyMessages = [
            for (final m in incoming)
              if (m.channel == MessageChannelType.clanBroadcast) m,
            for (final m in _familyMessages)
              if (m.channel != MessageChannelType.clanBroadcast) m,
          ];
        } else {
          nextFamilyMessages = [
            for (final m in incoming)
              if (m.channel != MessageChannelType.direct) m,
            for (final m in _familyMessages)
              if (m.channel == MessageChannelType.direct) m,
          ];
        }
      }
      if (j.containsKey('directMessages') && j['directMessages'] != null) {
        final rawDm = j['directMessages'] as List<dynamic>;
        final incomingDm = [
          for (final e in rawDm)
            FamilyMessage.fromJson(
              e is Map<String, dynamic>
                  ? e
                  : Map<String, dynamic>.from(e as Map),
            ),
        ];
        final base = nextFamilyMessages ?? _familyMessages;
        nextFamilyMessages = [
          for (final m in incomingDm)
            if (m.channel == MessageChannelType.direct) m,
          for (final m in base)
            if (m.channel != MessageChannelType.direct) m,
        ];
      }
      if (nextFamilyMessages != null) {
        _familyMessages
          ..clear()
          ..addAll(nextFamilyMessages);
      }
    }
    loadList('eventRsvps', _eventRsvps, EventRsvp.fromJson);
    loadList('eventInvitations', _invitations, EventInvitation.fromJson);
    loadList('treeChanges', _treeChanges, TreeChangeRequest.fromJson);
    if (j['mergeSnapshots'] is List<dynamic>) {
      _mergeSnapshots
        ..clear()
        ..addAll((j['mergeSnapshots'] as List<dynamic>)
            .map((e) => Map<String, dynamic>.from(e as Map)));
    }

    if (j['careLastContactedIso'] is Map<String, dynamic>) {
      _careLastContactedIso
        ..clear()
        ..addAll((j['careLastContactedIso'] as Map<String, dynamic>)
            .map((k, v) => MapEntry(k, v.toString())));
    }
    if (j['careSnoozedUntilIso'] is Map<String, dynamic>) {
      _careSnoozedUntilIso
        ..clear()
        ..addAll((j['careSnoozedUntilIso'] as Map<String, dynamic>)
            .map((k, v) => MapEntry(k, v.toString())));
    }
    if (j['careMutedPersonIds'] is List<dynamic>) {
      _careMutedPersonIds
        ..clear()
        ..addAll((j['careMutedPersonIds'] as List<dynamic>)
            .map((e) => e.toString()));
    }
    loadList('loveMessages', _loveMessages, LoveMessage.fromJson);
    loadList('medicineDoses', _medicineDoses, MedicineDose.fromJson);
    loadList('dishes', _dishes, KitchenDish.fromJson);
    if (j['mealSlots'] is List && (j['mealSlots'] as List).isNotEmpty) {
      _mealSlots
        ..clear()
        ..addAll([for (final x in j['mealSlots'] as List) x.toString()]);
    }
    if (j['menu'] is Map) {
      _menu
        ..clear()
        ..addAll((j['menu'] as Map).map((day, meals) => MapEntry(
            day.toString(),
            (meals as Map).map((slot, list) => MapEntry(slot.toString(),
                [for (final n in list as List) n.toString()])))));
    } else if (j['weeklyMeals'] is Map) {
      // Older saves: 7 lines "Thứ 2…Chủ Nhật" become this week's dinners.
      final monday = weekStartOf(hubNow());
      const order = [
        'Thứ 2',
        'Thứ 3',
        'Thứ 4',
        'Thứ 5',
        'Thứ 6',
        'Thứ 7',
        'Chủ Nhật'
      ];
      final old = j['weeklyMeals'] as Map;
      _menu.clear();
      for (var i = 0; i < 7; i++) {
        final line = old[order[i]]?.toString() ?? '';
        final names = [
          for (final p in line.split(RegExp(r'\s*(?:\+|,|;)\s*')))
            if (p.trim().isNotEmpty) p.trim()
        ];
        if (names.isNotEmpty) {
          _menu[menuDayKey(monday.add(Duration(days: i)))] = {'toi': names};
        }
      }
    }
    loadList('shoppingList', _shoppingList, ShoppingItem.fromJson);
    loadList('expenses', _expenses, ExpenseRecord.fromJson);
    loadList('recurringBills', _recurringBills, RecurringBill.fromJson);
    loadList('loans', _loans, LoanRecord.fromJson);
    loadList('fundCampaigns', _fundCampaigns, FundCampaign.fromJson);
    loadList('splits', _splits, SplitRecord.fromJson);
    if (j['wheelOptions'] is List) {
      _wheelOptions
        ..clear()
        ..addAll([for (final o in j['wheelOptions'] as List) o.toString()]);
    }
    loadList('medicalVisits', _medicalVisits, MedicalVisit.fromJson);
    loadList('medicineStocks', _medicineStocks, MedicineStock.fromJson);
    loadList('medTakes', _medTakes, MedTake.fromJson);
    loadList('vitals', _vitals, VitalReading.fromJson);
    loadList('classSchedules', _classSchedules, ClassSchedule.fromJson);
    loadList('studentProfiles', _studentProfiles, StudentProfile.fromJson);
    loadList('termResults', _termResults, TermResult.fromJson);
    loadList('schoolFees', _schoolFees, SchoolFee.fromJson);
    loadList('maintenanceLogs', _maintenanceLogs, MaintenanceLog.fromJson);
    loadList('appliances', _appliances, HomeAppliance.fromJson);
    loadList('applianceRepairs', _applianceRepairs, ApplianceRepair.fromJson);
    loadList('scholarshipSubmissions', _scholarshipSubmissions,
        ScholarshipSubmission.fromJson);
    loadList(
        'scholarshipRounds', _scholarshipRounds, ScholarshipRound.fromJson);
    if (j['dietTags'] is Map) {
      _dietTags
        ..clear()
        ..addAll((j['dietTags'] as Map).map((k, v) =>
            MapEntry(k.toString(), [for (final t in v as List) t.toString()])));
    }
    if (protectFundEntries) {
      if (j.containsKey('fundEntries') && j['fundEntries'] != null) {
        final raw = j['fundEntries'] as List<dynamic>;
        final incoming = [
          for (final e in raw)
            FundEntry.fromJson(
              e is Map<String, dynamic>
                  ? e
                  : Map<String, dynamic>.from(e as Map),
            ),
        ];
        _mergeRemoteFundEntries(incoming);
      }
    } else {
      loadList('fundEntries', _fundEntries, FundEntry.fromJson);
    }
    if (j['fundAccount'] is Map) {
      _fundAccount = FundAccount.fromJson(
          Map<String, dynamic>.from(j['fundAccount'] as Map));
    }
    if (j['categoryBudgets'] is Map) {
      _categoryBudgets
        ..clear()
        ..addAll((j['categoryBudgets'] as Map).map((k, v) => MapEntry(
            k.toString(),
            (v as Map)
                .map((c, a) => MapEntry(c.toString(), (a as num).toInt())))));
    }
    loadList('vaultDocs', _vaultDocs, VaultDocument.fromJson);
    loadList('vaultAuditLogs', _vaultAuditLogs, VaultAuditEntry.fromJson);
    if (j['emergencyGrant'] is Map<String, dynamic>) {
      _emergencyGrant = EmergencyBreakGlassGrant.fromJson(
          j['emergencyGrant'] as Map<String, dynamic>);
    }
    loadList('vaccines', _vaccines, VaccineShot.fromJson);
    loadList('vehicles', _vehicles, VehicleRecord.fromJson);
    loadList('sharedNotes', _sharedNotes, SharedNote.fromJson);
    loadList('examSchedules', _examSchedules, ExamSchedule.fromJson);
    loadList(
        'scholarshipAwards', _scholarshipAwards, ScholarshipAward.fromJson);
    loadList('seniorContacts', _seniorContacts, SeniorContact.fromJson);
    loadList('sosLog', _sosLog, SosLogEntry.fromJson);
    loadList('customEvents', _customEvents, CustomCalendarEvent.fromJson);
    loadList('tasks', _tasks, HouseholdTask.fromJson);
    loadList('plans', _plans, FamilyPlan.fromJson);
    loadList('heritageArticles', _heritageArticles, HeritageArticle.fromJson);
    if (j['genealogy'] is Map<String, dynamic>) {
      _suppressGenealogyListener = true;
      genealogy.loadFromJson(j['genealogy'] as Map<String, dynamic>);
      _suppressGenealogyListener = false;
    }
    if (rebuildPersons) {
      _rebuildPersonRegistry(
        preserveExisting: partial || j.containsKey('persons'),
      );
    }
  }

  void _mergeRemoteFundEntries(List<FundEntry> incoming) {
    final existingById = {for (final e in _fundEntries) e.id: e};
    final seen = <String>{};
    final merged = <FundEntry>[];
    for (final inc in incoming) {
      if (!seen.add(inc.id)) continue;
      final old = existingById[inc.id];
      if (old == null) {
        merged.add(inc);
      } else if (!old.confirmed && inc.confirmed) {
        merged.add(old.confirm(inc.confirmedBy));
      } else {
        merged.add(old);
      }
    }
    for (final old in _fundEntries) {
      if (!seen.contains(old.id)) {
        merged.add(old);
      }
    }
    _fundEntries
      ..clear()
      ..addAll(merged);
  }
}

class FamilyHubScope extends InheritedNotifier<FamilyHubState> {
  const FamilyHubScope({
    super.key,
    required FamilyHubState state,
    required super.child,
  }) : super(notifier: state);

  static FamilyHubState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<FamilyHubScope>();
    assert(scope != null, 'No FamilyHubScope found in context');
    return scope!.notifier!;
  }

  static FamilyHubState? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<FamilyHubScope>()
        ?.notifier;
  }
}

String _capitalizeFirst(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
