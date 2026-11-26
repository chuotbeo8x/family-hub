import 'package:flutter/material.dart';
import '../notifications/local_alarm_service.dart';
import '../security/vault_crypto_service.dart';
import '../storage/local_database.dart';
import '../utils/lunar_calendar.dart';
import '../../features/genealogy/data/genealogy_state.dart';

enum AppSpace {
  personal,
  family,
  clan,
}

enum OptionalModule {
  vehicles,
  education,
  loans,
  health,
  notes,
  mealPlan,
  scholarship,
  genealogyBook,
}

class ModuleMeta {
  final OptionalModule id;
  final String title;
  final String subtitle;
  final IconData icon;

  const ModuleMeta({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
  });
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

class CareSuggestion {
  final String id;
  final String personName;
  final String phone;
  final String reason;
  final String suggestedMessage;
  final bool contacted;
  final String? lastContactedAt;

  const CareSuggestion({
    required this.id,
    required this.personName,
    required this.phone,
    required this.reason,
    required this.suggestedMessage,
    this.contacted = false,
    this.lastContactedAt,
  });

  CareSuggestion copyWith({
    String? personName,
    String? phone,
    String? reason,
    String? suggestedMessage,
    bool? contacted,
    String? lastContactedAt,
  }) =>
      CareSuggestion(
        id: id,
        personName: personName ?? this.personName,
        phone: phone ?? this.phone,
        reason: reason ?? this.reason,
        suggestedMessage: suggestedMessage ?? this.suggestedMessage,
        contacted: contacted ?? this.contacted,
        lastContactedAt: lastContactedAt ?? this.lastContactedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'personName': personName,
        'phone': phone,
        'reason': reason,
        'suggestedMessage': suggestedMessage,
        'contacted': contacted,
        'lastContactedAt': lastContactedAt,
      };

  factory CareSuggestion.fromJson(Map<String, dynamic> j) => CareSuggestion(
        id: j['id'] as String,
        personName: j['personName'] as String,
        phone: j['phone'] as String,
        reason: j['reason'] as String,
        suggestedMessage: j['suggestedMessage'] as String,
        contacted: j['contacted'] as bool? ?? false,
        lastContactedAt: j['lastContactedAt'] as String?,
      );
}

class MedicineDose {
  final int alarmId;
  final String title;
  final String timeLabel;
  final String dosage;
  final String memberName;
  final bool taken;
  final String? takenAtLabel;

  const MedicineDose({
    required this.alarmId,
    required this.title,
    required this.timeLabel,
    required this.dosage,
    required this.memberName,
    this.taken = false,
    this.takenAtLabel,
  });

  MedicineDose copyWith({
    String? title,
    String? timeLabel,
    String? dosage,
    String? memberName,
    bool? taken,
    String? takenAtLabel,
    bool clearTakenAt = false,
  }) =>
      MedicineDose(
        alarmId: alarmId,
        title: title ?? this.title,
        timeLabel: timeLabel ?? this.timeLabel,
        dosage: dosage ?? this.dosage,
        memberName: memberName ?? this.memberName,
        taken: taken ?? this.taken,
        takenAtLabel: clearTakenAt ? null : (takenAtLabel ?? this.takenAtLabel),
      );

  Map<String, dynamic> toJson() => {
        'alarmId': alarmId,
        'title': title,
        'timeLabel': timeLabel,
        'dosage': dosage,
        'memberName': memberName,
        'taken': taken,
        'takenAtLabel': takenAtLabel,
      };

  factory MedicineDose.fromJson(Map<String, dynamic> j) => MedicineDose(
        alarmId: (j['alarmId'] as num).toInt(),
        title: j['title'] as String,
        timeLabel: j['timeLabel'] as String,
        dosage: j['dosage'] as String,
        memberName: j['memberName'] as String,
        taken: j['taken'] as bool? ?? false,
        takenAtLabel: j['takenAtLabel'] as String?,
      );
}

class ShoppingItem {
  final String id;
  final String name;
  final String? boughtBy;
  final bool bought;

  const ShoppingItem({
    required this.id,
    required this.name,
    this.boughtBy,
    this.bought = false,
  });

  ShoppingItem copyWith({bool? bought, String? boughtBy}) => ShoppingItem(
        id: id,
        name: name,
        boughtBy: boughtBy ?? this.boughtBy,
        bought: bought ?? this.bought,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'boughtBy': boughtBy,
        'bought': bought,
      };

  factory ShoppingItem.fromJson(Map<String, dynamic> j) => ShoppingItem(
        id: j['id'] as String,
        name: j['name'] as String,
        boughtBy: j['boughtBy'] as String?,
        bought: j['bought'] as bool? ?? false,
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
  });

  ExpenseRecord copyWith({
    String? title,
    int? amount,
    String? category,
    bool? isShared,
    bool? isIncome,
    String? date,
    String? note,
    String? familyId,
  }) =>
      ExpenseRecord(
        id: id,
        title: title ?? this.title,
        amount: amount ?? this.amount,
        category: category ?? this.category,
        isShared: isShared ?? this.isShared,
        isIncome: isIncome ?? this.isIncome,
        date: date ?? this.date,
        note: note ?? this.note,
        familyId: familyId ?? this.familyId,
      );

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
      };

  factory ExpenseRecord.fromJson(Map<String, dynamic> j) => ExpenseRecord(
        id: j['id'] as String,
        title: j['title'] as String,
        amount: (j['amount'] as num).toInt(),
        category: j['category'] as String,
        isShared: j['isShared'] as bool? ?? false,
        isIncome: j['isIncome'] as bool? ?? false,
        date: j['date'] as String,
        note: j['note'] as String? ?? '',
        familyId: j['familyId'] as String?,
      );
}

class RecurringBill {
  final String id;
  final String title;
  final int estimatedAmount;
  final int dueDayOfMonth;
  final bool paidThisMonth;

  const RecurringBill({
    required this.id,
    required this.title,
    required this.estimatedAmount,
    required this.dueDayOfMonth,
    this.paidThisMonth = false,
  });

  RecurringBill copyWith({
    String? title,
    int? estimatedAmount,
    int? dueDayOfMonth,
    bool? paidThisMonth,
  }) =>
      RecurringBill(
        id: id,
        title: title ?? this.title,
        estimatedAmount: estimatedAmount ?? this.estimatedAmount,
        dueDayOfMonth: dueDayOfMonth ?? this.dueDayOfMonth,
        paidThisMonth: paidThisMonth ?? this.paidThisMonth,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'estimatedAmount': estimatedAmount,
        'dueDayOfMonth': dueDayOfMonth,
        'paidThisMonth': paidThisMonth,
      };

  factory RecurringBill.fromJson(Map<String, dynamic> j) => RecurringBill(
        id: j['id'] as String,
        title: j['title'] as String,
        estimatedAmount: (j['estimatedAmount'] as num).toInt(),
        dueDayOfMonth: (j['dueDayOfMonth'] as num).toInt(),
        paidThisMonth: j['paidThisMonth'] as bool? ?? false,
      );
}

class ParsedQuickExpense {
  final int amount;
  final String description;
  final bool isFamily;

  const ParsedQuickExpense({
    required this.amount,
    required this.description,
    required this.isFamily,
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
  final bool paidThisMonth;

  const LoanRecord({
    required this.id,
    required this.title,
    required this.lender,
    this.originalAmount = 0,
    required this.remainingAmount,
    required this.monthlyPayment,
    required this.dueDate,
    this.note = '',
    this.paidThisMonth = false,
  });

  LoanRecord copyWith({
    String? title,
    String? lender,
    int? originalAmount,
    int? remainingAmount,
    int? monthlyPayment,
    String? dueDate,
    String? note,
    bool? paidThisMonth,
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
        paidThisMonth: paidThisMonth ?? this.paidThisMonth,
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
        'paidThisMonth': paidThisMonth,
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
        paidThisMonth: j['paidThisMonth'] as bool? ?? false,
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
  });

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
  }) =>
      VaultDocument(
        id: id,
        title: title ?? this.title,
        type: type ?? this.type,
        encryptedSize: encryptedSize ?? this.encryptedSize,
        updatedAt: updatedAt ?? this.updatedAt,
        spaceOwner: spaceOwner ?? this.spaceOwner,
        note: note ?? this.note,
        encryptedFilePath: encryptedFilePath ?? this.encryptedFilePath,
        ivBase64: ivBase64 ?? this.ivBase64,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'type': type,
        'encryptedSize': encryptedSize,
        'updatedAt': updatedAt,
        'spaceOwner': spaceOwner,
        'note': note,
        'encryptedFilePath': encryptedFilePath,
        'ivBase64': ivBase64,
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
            DateTime.tryParse(j['expiresAt'] as String? ?? '') ?? DateTime.now(),
      );
}

class VehicleRecord {
  final String id;
  final String name;
  final String plate;
  final String driver;
  final int odometerKm;
  final String inspectionDue;
  final String insuranceDue;
  final String maintenanceNote;
  final bool inspectionBooked;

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
  });

  VehicleRecord copyWith({
    String? name,
    String? plate,
    String? driver,
    int? odometerKm,
    String? inspectionDue,
    String? insuranceDue,
    String? maintenanceNote,
    bool? inspectionBooked,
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
      };

  factory VehicleRecord.fromJson(Map<String, dynamic> j) => VehicleRecord(
        id: j['id'] as String,
        name: j['name'] as String,
        plate: j['plate'] as String,
        driver: j['driver'] as String,
        odometerKm: (j['odometerKm'] as num).toInt(),
        inspectionDue: j['inspectionDue'] as String,
        insuranceDue: j['insuranceDue'] as String,
        maintenanceNote: j['maintenanceNote'] as String? ?? '',
        inspectionBooked: j['inspectionBooked'] as bool? ?? false,
      );
}

class VaccineShot {
  final String id;
  final String memberName;
  final String name;
  final String scheduledDate;
  final String clinicNote;
  final bool completed;

  const VaccineShot({
    required this.id,
    this.memberName = 'Bé Bắp (18T)',
    required this.name,
    required this.scheduledDate,
    this.clinicNote = '',
    this.completed = false,
  });

  VaccineShot copyWith({
    String? memberName,
    String? name,
    String? scheduledDate,
    String? clinicNote,
    bool? completed,
  }) =>
      VaccineShot(
        id: id,
        memberName: memberName ?? this.memberName,
        name: name ?? this.name,
        scheduledDate: scheduledDate ?? this.scheduledDate,
        clinicNote: clinicNote ?? this.clinicNote,
        completed: completed ?? this.completed,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'memberName': memberName,
        'name': name,
        'scheduledDate': scheduledDate,
        'clinicNote': clinicNote,
        'completed': completed,
      };

  factory VaccineShot.fromJson(Map<String, dynamic> j) => VaccineShot(
        id: j['id'] as String,
        memberName: j['memberName'] as String? ?? 'Bé Bắp (18T)',
        name: j['name'] as String,
        scheduledDate: j['scheduledDate'] as String,
        clinicNote: j['clinicNote'] as String? ?? '',
        completed: j['completed'] as bool? ?? false,
      );
}

class ExamSchedule {
  final String id;
  final String studentName;
  final String title;
  final String examDate;
  final String notes;

  const ExamSchedule({
    required this.id,
    required this.studentName,
    required this.title,
    required this.examDate,
    this.notes = '',
  });

  ExamSchedule copyWith({
    String? studentName,
    String? title,
    String? examDate,
    String? notes,
  }) =>
      ExamSchedule(
        id: id,
        studentName: studentName ?? this.studentName,
        title: title ?? this.title,
        examDate: examDate ?? this.examDate,
        notes: notes ?? this.notes,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'studentName': studentName,
        'title': title,
        'examDate': examDate,
        'notes': notes,
      };

  factory ExamSchedule.fromJson(Map<String, dynamic> j) => ExamSchedule(
        id: j['id'] as String,
        studentName: j['studentName'] as String,
        title: j['title'] as String,
        examDate: j['examDate'] as String,
        notes: j['notes'] as String? ?? '',
      );
}

class SharedNote {
  final String id;
  final String title;
  final String content;
  final String updatedBy;
  final String spaceOwner; // 'FAMILY' | 'PERSONAL'
  final bool pinned;

  const SharedNote({
    required this.id,
    required this.title,
    required this.content,
    required this.updatedBy,
    this.spaceOwner = 'FAMILY',
    this.pinned = false,
  });

  SharedNote copyWith({
    String? title,
    String? content,
    String? updatedBy,
    String? spaceOwner,
    bool? pinned,
  }) =>
      SharedNote(
        id: id,
        title: title ?? this.title,
        content: content ?? this.content,
        updatedBy: updatedBy ?? this.updatedBy,
        spaceOwner: spaceOwner ?? this.spaceOwner,
        pinned: pinned ?? this.pinned,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'content': content,
        'updatedBy': updatedBy,
        'spaceOwner': spaceOwner,
        'pinned': pinned,
      };

  factory SharedNote.fromJson(Map<String, dynamic> j) => SharedNote(
        id: j['id'] as String,
        title: j['title'] as String,
        content: j['content'] as String,
        updatedBy: j['updatedBy'] as String,
        spaceOwner: j['spaceOwner'] as String? ?? 'FAMILY',
        pinned: j['pinned'] as bool? ?? false,
      );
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

  const CustomCalendarEvent({
    required this.id,
    required this.title,
    required this.solarDate,
    required this.lunarLabel,
    this.isClanAnniversary = false,
    this.branch = 'Gia Đình',
    this.note = '',
    this.isEditable = true,
  });

  CustomCalendarEvent copyWith({
    String? title,
    SolarDate? solarDate,
    String? lunarLabel,
    bool? isClanAnniversary,
    String? branch,
    String? note,
  }) =>
      CustomCalendarEvent(
        id: id,
        title: title ?? this.title,
        solarDate: solarDate ?? this.solarDate,
        lunarLabel: lunarLabel ?? this.lunarLabel,
        isClanAnniversary: isClanAnniversary ?? this.isClanAnniversary,
        branch: branch ?? this.branch,
        note: note ?? this.note,
        isEditable: isEditable,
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
      };

  factory CustomCalendarEvent.fromJson(Map<String, dynamic> j) =>
      CustomCalendarEvent(
        id: j['id'] as String,
        title: j['title'] as String,
        solarDate: SolarDate(
          day: (j['day'] as num).toInt(),
          month: (j['month'] as num).toInt(),
          year: (j['year'] as num).toInt(),
        ),
        lunarLabel: j['lunarLabel'] as String,
        isClanAnniversary: j['isClanAnniversary'] as bool? ?? false,
        branch: j['branch'] as String? ?? 'Gia Đình',
        note: j['note'] as String? ?? '',
      );
}

class ScholarshipAward {
  final String id;
  final String studentName;
  final String achievement;
  final String schoolYear;
  final int rewardAmount;
  final bool claimed;

  const ScholarshipAward({
    required this.id,
    required this.studentName,
    required this.achievement,
    required this.schoolYear,
    required this.rewardAmount,
    this.claimed = true,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'studentName': studentName,
        'achievement': achievement,
        'schoolYear': schoolYear,
        'rewardAmount': rewardAmount,
        'claimed': claimed,
      };

  factory ScholarshipAward.fromJson(Map<String, dynamic> j) => ScholarshipAward(
        id: j['id'] as String,
        studentName: j['studentName'] as String,
        achievement: j['achievement'] as String,
        schoolYear: j['schoolYear'] as String,
        rewardAmount: (j['rewardAmount'] as num).toInt(),
        claimed: j['claimed'] as bool? ?? true,
      );
}

class SeniorContact {
  final String id;
  final String name;
  final String relation;
  final String phone;

  const SeniorContact({
    required this.id,
    required this.name,
    required this.relation,
    required this.phone,
  });

  SeniorContact copyWith({String? name, String? relation, String? phone}) =>
      SeniorContact(
        id: id,
        name: name ?? this.name,
        relation: relation ?? this.relation,
        phone: phone ?? this.phone,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'relation': relation,
        'phone': phone,
      };

  factory SeniorContact.fromJson(Map<String, dynamic> j) => SeniorContact(
        id: j['id'] as String,
        name: j['name'] as String,
        relation: j['relation'] as String,
        phone: j['phone'] as String,
      );
}

/// Central SQLite-persisted application state for Family Hub & Clan OS (Phase 1).
class FamilyHubState extends ChangeNotifier {
  static const String _storageKey = 'family_hub_state_v1';

  final LocalAlarmService alarmService;
  final LocalKeyValueStore storage;
  final VaultCryptoService cryptoService;
  final GenealogyState genealogy;

  bool _hydrated = false;
  bool get isHydrated => _hydrated;

  FamilyHubState({
    LocalAlarmService? alarmService,
    LocalKeyValueStore? storage,
    VaultCryptoService? cryptoService,
    GenealogyState? genealogy,
  })  : alarmService = alarmService ?? MockLocalAlarmService(),
        storage = storage ?? MemoryKeyValueStore(),
        cryptoService = cryptoService ?? VaultCryptoService(),
        genealogy = genealogy ?? GenealogyState() {
    this.genealogy.addListener(_onGenealogyChanged);
    _scheduleInitialAlarms();
  }

  void _onGenealogyChanged() {
    _persist();
    notifyListeners();
  }

  @override
  void dispose() {
    genealogy.removeListener(_onGenealogyChanged);
    super.dispose();
  }

  /// Hydrates all state from SQLite on app startup.
  Future<void> loadFromStorage() async {
    try {
      await alarmService.initialize();
      final saved = await storage.readJson(_storageKey);
      if (saved != null) {
        _applyJson(saved);
      }
    } catch (_) {
      // Keep default seed data if storage is unavailable
    } finally {
      _hydrated = true;
      await _scheduleInitialAlarms();
      notifyListeners();
    }
  }

  Future<void> _persist() async {
    try {
      await storage.writeJson(_storageKey, toJson());
    } catch (_) {}
  }

  void _commit() {
    _persist();
    notifyListeners();
  }

  // ==================== SPACE & NAVIGATION ====================
  AppSpace _activeSpace = AppSpace.family;
  bool _isSeniorMode = false;
  int _currentTabIndex = 0;
  String _backendUrl = 'http://10.0.2.2:3000';

  AppSpace get activeSpace => _activeSpace;
  bool get isSeniorMode => _isSeniorMode;
  int get currentTabIndex => _currentTabIndex;
  String get backendUrl => _backendUrl;

  String get spaceTitle {
    switch (_activeSpace) {
      case AppSpace.personal:
        return 'Sổ Cá Nhân (Nguyễn Hùng)';
      case AppSpace.family:
        return 'Tổ Ấm Nhỏ (Hùng & Mai)';
      case AppSpace.clan:
        return 'Đại Tộc Nguyễn Văn (Chi 2)';
    }
  }

  String get spaceHubNavLabel {
    switch (_activeSpace) {
      case AppSpace.personal:
        return 'Cá Nhân';
      case AppSpace.family:
        return 'Gia Đình';
      case AppSpace.clan:
        return 'Dòng Họ';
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

  void setBackendUrl(String url) {
    _backendUrl = url.trim();
    _commit();
  }

  // ==================== OPTIONAL MODULES ====================
  static const List<ModuleMeta> optionalModulesMeta = [
    ModuleMeta(
      id: OptionalModule.vehicles,
      title: 'Phương Tiện Xe Cộ',
      subtitle: 'Hạn đăng kiểm, bảo hiểm, thay dầu',
      icon: Icons.directions_car_rounded,
    ),
    ModuleMeta(
      id: OptionalModule.education,
      title: 'Học Tập & Giáo Dục',
      subtitle: 'Lịch thi, kết nối Quỹ Khuyến Học dòng họ',
      icon: Icons.school_rounded,
    ),
    ModuleMeta(
      id: OptionalModule.loans,
      title: 'Quản Lý Khoản Vay & Nợ',
      subtitle: 'Theo dõi dư nợ giảm dần, hạn trả góp',
      icon: Icons.credit_card_rounded,
    ),
    ModuleMeta(
      id: OptionalModule.health,
      title: 'Sổ Tiêm Chủng & Tủ Thuốc',
      subtitle: 'Theo dõi tiêm chủng bé & tủ thuốc gia đình',
      icon: Icons.medical_services_rounded,
    ),
    ModuleMeta(
      id: OptionalModule.notes,
      title: 'Ghi Chú Dùng Chung',
      subtitle: 'Mật khẩu Wifi, mã khóa cửa, dặn dò chung',
      icon: Icons.sticky_note_2_rounded,
    ),
    ModuleMeta(
      id: OptionalModule.mealPlan,
      title: 'Kế Hoạch Thực Đơn Tuần',
      subtitle: 'Bữa tối hôm nay & danh sách đi chợ đồng bộ',
      icon: Icons.restaurant_menu_rounded,
    ),
    ModuleMeta(
      id: OptionalModule.scholarship,
      title: 'Quỹ Khuyến Học & Sổ Vàng',
      subtitle: 'Khen thưởng học sinh giỏi trong dòng họ',
      icon: Icons.emoji_events_rounded,
    ),
    ModuleMeta(
      id: OptionalModule.genealogyBook,
      title: 'Xuất Bản Sách Gia Phả PDF',
      subtitle: 'Tổng hợp phả đồ & gia sử ra file PDF in ấn',
      icon: Icons.menu_book_rounded,
    ),
  ];

  final Map<OptionalModule, bool> _enabledModules = {
    OptionalModule.vehicles: true,
    OptionalModule.education: true,
    OptionalModule.loans: true,
    OptionalModule.health: true,
    OptionalModule.notes: true,
    OptionalModule.mealPlan: true,
    OptionalModule.scholarship: true,
    OptionalModule.genealogyBook: true,
  };

  bool isModuleEnabled(OptionalModule module) =>
      _enabledModules[module] ?? false;

  void toggleModule(OptionalModule module, bool enabled) {
    _enabledModules[module] = enabled;
    _commit();
  }

  // ==================== NHỊP CẦU YÊU THƯƠNG (CORE) ====================
  final List<CareSuggestion> _careSuggestions = [
    const CareSuggestion(
      id: 'care_1',
      personName: 'Mẹ Hoa (Quê Nam Sách)',
      phone: '0913222444',
      reason:
          'Hôm nay ở quê trời rét đậm 13°C và đã 6 ngày bạn chưa gọi điện hỏi thăm Mẹ Hoa.',
      suggestedMessage:
          'Mẹ ơi quê rét đậm, mẹ nhớ giữ ấm cổ và bật bình nóng lạnh tắm sớm nhé ạ. Tối con xong việc con gọi mẹ nha!',
    ),
    const CareSuggestion(
      id: 'care_2',
      personName: 'Bác Cả Nguyễn Khắc Cường',
      phone: '0912345678',
      reason:
          'Sắp tới có lễ Giỗ Cụ Thứ Chi 2. Hãy gọi hỏi thăm sức khỏe Bác và bàn chuyện mâm cỗ họ.',
      suggestedMessage:
          'Cháu chào Bác Cả ạ, cuối tuần giỗ Cụ cháu xin phép qua sớm phụ gia đình chuẩn bị ạ!',
    ),
  ];

  final List<LoveMessage> _loveMessages = [
    const LoveMessage(
      id: 'lm_1',
      sender: 'Con Trai (Hùng)',
      recipient: 'Mẹ Hoa',
      message:
          'Mẹ ơi quê rét đậm, mẹ nhớ giữ ấm cổ và ăn cơm đúng giờ nhé ạ. Tối con xong việc con gọi mẹ nha!',
      timestampLabel: 'Hôm nay, 08:30',
    ),
  ];

  List<CareSuggestion> get careSuggestions =>
      List.unmodifiable(_careSuggestions);
  List<LoveMessage> get loveMessages => List.unmodifiable(_loveMessages);

  void addCareSuggestion(CareSuggestion item) {
    _careSuggestions.insert(0, item);
    _commit();
  }

  void updateCareSuggestion(CareSuggestion updated) {
    final idx = _careSuggestions.indexWhere((c) => c.id == updated.id);
    if (idx != -1) {
      _careSuggestions[idx] = updated;
      _commit();
    }
  }

  void removeCareSuggestion(String id) {
    _careSuggestions.removeWhere((c) => c.id == id);
    _commit();
  }

  void markCareContacted(String id) {
    final idx = _careSuggestions.indexWhere((c) => c.id == id);
    if (idx != -1) {
      final now = DateTime.now();
      final ts =
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')} • ${now.day}/${now.month}';
      _careSuggestions[idx] = _careSuggestions[idx].copyWith(
        contacted: true,
        lastContactedAt: ts,
      );
      _commit();
    }
  }

  void sendLoveMessage({
    required String sender,
    required String recipient,
    required String message,
    String? suggestionId,
  }) {
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    _loveMessages.insert(
      0,
      LoveMessage(
        id: 'lm_${now.millisecondsSinceEpoch}',
        sender: sender,
        recipient: recipient,
        message: message.trim(),
        timestampLabel: 'Hôm nay, $hh:$mm',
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
    _commit();
  }

  // ==================== MEDICINE & LOCAL ALARMS ====================
  final List<MedicineDose> _medicineDoses = [
    const MedicineDose(
      alarmId: 101,
      title: 'Thuốc Uống Sáng',
      timeLabel: '08:00',
      dosage: '1 viên Amlodipine 5mg (Huyết áp) - Sau ăn sáng',
      memberName: 'Bố Dũng / Ông Nội',
    ),
    const MedicineDose(
      alarmId: 102,
      title: 'Thuốc Uống Tối',
      timeLabel: '20:00',
      dosage: '1 viên Canxi & Vitamin D3 - Sau ăn tối',
      memberName: 'Mẹ Hoa / Bà Nội',
    ),
  ];

  List<MedicineDose> get medicineDoses => List.unmodifiable(_medicineDoses);

  DateTime _timeFromLabel(String label) {
    final now = DateTime.now();
    final parts = label.split(':');
    final h = int.tryParse(parts[0]) ?? 8;
    final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    return DateTime(now.year, now.month, now.day, h.clamp(0, 23), m.clamp(0, 59));
  }

  Future<void> _scheduleInitialAlarms() async {
    for (final dose in List<MedicineDose>.from(_medicineDoses)) {
      if (!dose.taken) {
        await alarmService.scheduleMedicineReminder(
          id: dose.alarmId,
          title: '${dose.title} (${dose.memberName})',
          body: dose.dosage,
          time: _timeFromLabel(dose.timeLabel),
        );
      }
    }
  }

  Future<void> addMedicineDose({
    required String title,
    required String timeLabel,
    required String dosage,
    required String memberName,
  }) async {
    final newId = DateTime.now().millisecondsSinceEpoch % 100000 + 200;
    final dose = MedicineDose(
      alarmId: newId,
      title: title.trim(),
      timeLabel: timeLabel.trim(),
      dosage: dosage.trim(),
      memberName: memberName.trim(),
    );
    _medicineDoses.add(dose);
    await alarmService.scheduleMedicineReminder(
      id: dose.alarmId,
      title: '${dose.title} (${dose.memberName})',
      body: dose.dosage,
      time: _timeFromLabel(dose.timeLabel),
    );
    _commit();
  }

  Future<void> updateMedicineDose(MedicineDose updated) async {
    final idx = _medicineDoses.indexWhere((d) => d.alarmId == updated.alarmId);
    if (idx == -1) return;
    _medicineDoses[idx] = updated;
    await alarmService.cancelReminder(updated.alarmId);
    if (!updated.taken) {
      await alarmService.scheduleMedicineReminder(
        id: updated.alarmId,
        title: '${updated.title} (${updated.memberName})',
        body: updated.dosage,
        time: _timeFromLabel(updated.timeLabel),
      );
    }
    _commit();
  }

  Future<void> removeMedicineDose(int alarmId) async {
    _medicineDoses.removeWhere((d) => d.alarmId == alarmId);
    await alarmService.cancelReminder(alarmId);
    _commit();
  }

  Future<void> toggleMedicineTaken(int alarmId) async {
    final idx = _medicineDoses.indexWhere((d) => d.alarmId == alarmId);
    if (idx == -1) return;
    final current = _medicineDoses[idx];
    final nextTaken = !current.taken;
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');

    _medicineDoses[idx] = current.copyWith(
      taken: nextTaken,
      takenAtLabel: nextTaken ? '$hh:$mm' : null,
      clearTakenAt: !nextTaken,
    );

    if (nextTaken) {
      await alarmService.cancelReminder(alarmId);
    } else {
      await alarmService.scheduleMedicineReminder(
        id: alarmId,
        title: '${current.title} (${current.memberName})',
        body: current.dosage,
        time: _timeFromLabel(current.timeLabel),
      );
    }
    _commit();
  }

  // ==================== MEAL PLAN & SHOPPING LIST ====================
  String _tonightDinner = 'Thịt bò xào ớt chuông + Canh cua mồng tơi';
  String _dinnerPlanner = 'Mẹ Mai lên thực đơn';

  final Map<String, String> _weeklyMeals = {
    'Thứ 2': 'Cá kho tộ + Rau muống luộc + Canh chua',
    'Thứ 3': 'Gà rang gừng + Đậu phụ sốt cà chua',
    'Thứ 4': 'Sườn xào chua ngọt + Canh bí xanh tôm',
    'Thứ 5': 'Thịt bò xào ớt chuông + Canh cua mồng tơi',
    'Thứ 6': 'Tôm rim thịt + Cải chip xào nấm',
    'Thứ 7': 'Lẩu gà lá é sum vầy cuối tuần',
    'Chủ Nhật': 'Mâm cỗ Giỗ Cụ tại Nhà thờ Họ',
  };

  final List<ShoppingItem> _shoppingList = [
    const ShoppingItem(
      id: 'sh_1',
      name: '1 vỉ trứng gà ta',
      boughtBy: 'Bố Hùng đã mua',
      bought: true,
    ),
    const ShoppingItem(
      id: 'sh_2',
      name: 'Rau mồng tơi & cua đồng xay',
      bought: false,
    ),
    const ShoppingItem(
      id: 'sh_3',
      name: '300g thịt bò thăn & ớt chuông',
      bought: false,
    ),
  ];

  String get tonightDinner => _tonightDinner;
  String get dinnerPlanner => _dinnerPlanner;
  Map<String, String> get weeklyMeals => Map.unmodifiable(_weeklyMeals);
  List<ShoppingItem> get shoppingList => List.unmodifiable(_shoppingList);

  void toggleShoppingItem(String id) {
    final idx = _shoppingList.indexWhere((s) => s.id == id);
    if (idx != -1) {
      final item = _shoppingList[idx];
      _shoppingList[idx] = item.copyWith(
        bought: !item.bought,
        boughtBy: !item.bought ? 'Đã mua' : null,
      );
      _commit();
    }
  }

  void addShoppingItem(String name) {
    if (name.trim().isEmpty) return;
    _shoppingList.add(ShoppingItem(
      id: 'sh_${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim(),
    ));
    _commit();
  }

  void removeShoppingItem(String id) {
    _shoppingList.removeWhere((s) => s.id == id);
    _commit();
  }

  void updateTonightDinner(String menu, {String? planner}) {
    if (menu.trim().isEmpty) return;
    _tonightDinner = menu.trim();
    if (planner != null) _dinnerPlanner = planner;
    _commit();
  }

  void updateWeeklyMeal(String dayKey, String menu) {
    if (menu.trim().isEmpty) return;
    _weeklyMeals[dayKey] = menu.trim();
    _commit();
  }

  // ==================== FINANCES & RECURRING BILLS ====================
  final List<ExpenseRecord> _expenses = [
    const ExpenseRecord(
      id: 'inc_1',
      title: 'Đóng góp Quỹ sinh hoạt tháng 11 (Hùng & Mai)',
      amount: 24000000,
      category: 'Ngân sách',
      isShared: true,
      isIncome: true,
      date: '01/11',
      note: 'Quỹ cố định đầu tháng của 2 vợ chồng',
      familyId: 'fam-100',
    ),
    const ExpenseRecord(
      id: 'exp_1',
      title: 'Đi chợ & Bỉm sữa Bé Bắp',
      amount: 520000,
      category: 'Sinh hoạt',
      isShared: true,
      date: 'Hôm nay',
      note: 'Siêu thị WinMart gần nhà',
      familyId: 'fam-100',
    ),
    const ExpenseRecord(
      id: 'exp_2',
      title: 'Tiền điện & Nước tháng 11',
      amount: 1450000,
      category: 'Hóa đơn',
      isShared: true,
      date: 'Hôm qua',
      note: 'Thanh toán qua App ngân hàng',
      familyId: 'fam-100',
    ),
    const ExpenseRecord(
      id: 'exp_3',
      title: 'Cafe sáng gặp bạn bè',
      amount: 45000,
      category: 'Cá nhân',
      isShared: false,
      date: '24/11',
      note: 'Chi tiêu cá nhân riêng tư',
    ),
    const ExpenseRecord(
      id: 'exp_4',
      title: 'Đóng Quỹ Khuyến Học Đại Tộc',
      amount: 1000000,
      category: 'Dòng họ',
      isShared: true,
      date: '20/11',
      note: 'Chuyển khoản Bác Cả Trưởng Họ',
      familyId: 'fam-100',
    ),
  ];

  final List<RecurringBill> _recurringBills = [
    const RecurringBill(
      id: 'bill_1',
      title: 'Tiền Điện EVN Hộ Gia Đình',
      estimatedAmount: 1200000,
      dueDayOfMonth: 15,
      paidThisMonth: true,
    ),
    const RecurringBill(
      id: 'bill_2',
      title: 'Internet Cáp Quang & Truyền Hình',
      estimatedAmount: 265000,
      dueDayOfMonth: 28,
      paidThisMonth: false,
    ),
    const RecurringBill(
      id: 'bill_3',
      title: 'Phí Quản Lý & Gửi Xe Chung Cư',
      estimatedAmount: 1650000,
      dueDayOfMonth: 5,
      paidThisMonth: false,
    ),
  ];

  List<ExpenseRecord> get expenses => List.unmodifiable(_expenses);
  List<RecurringBill> get recurringBills => List.unmodifiable(_recurringBills);

  int get sharedIncomeTotal => _expenses
      .where((e) => e.isShared && e.isIncome)
      .fold(0, (sum, e) => sum + e.amount);

  int get sharedExpenseTotal => _expenses
      .where((e) => e.isShared && !e.isIncome)
      .fold(0, (sum, e) => sum + e.amount);

  int get sharedBalance => sharedIncomeTotal - sharedExpenseTotal;

  Map<String, int> get expenseByCategory {
    final map = <String, int>{};
    for (final e in _expenses.where((e) => !e.isIncome)) {
      map[e.category] = (map[e.category] ?? 0) + e.amount;
    }
    return map;
  }

  void addExpense(ExpenseRecord record) {
    _expenses.insert(0, record);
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

  void toggleRecurringBillPaid(String id) {
    final idx = _recurringBills.indexWhere((b) => b.id == id);
    if (idx == -1) return;
    final bill = _recurringBills[idx];
    final nextPaid = !bill.paidThisMonth;
    _recurringBills[idx] = bill.copyWith(paidThisMonth: nextPaid);
    if (nextPaid) {
      _expenses.insert(
        0,
        ExpenseRecord(
          id: 'bill_exp_${DateTime.now().millisecondsSinceEpoch}',
          title: bill.title,
          amount: bill.estimatedAmount,
          category: 'Hóa đơn',
          isShared: true,
          date: 'Hôm nay',
          note: 'Thanh toán hóa đơn định kỳ ngày ${bill.dueDayOfMonth} hàng tháng',
          familyId: 'fam-100',
        ),
      );
    }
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

    var description = trimmed
        .replaceFirst(match.group(0)!, '')
        .replaceAll(familyRegex, '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (description.isEmpty) {
      description = 'Chi tiêu nhanh';
    }

    return ParsedQuickExpense(
      amount: amount,
      description: description,
      isFamily: isFamily,
    );
  }

  // ==================== LOANS (OPTIONAL) ====================
  final List<LoanRecord> _loans = [
    const LoanRecord(
      id: 'loan_1',
      title: 'Khoản vay mua Căn hộ A12',
      lender: 'Vietcombank',
      originalAmount: 900000000,
      remainingAmount: 640000000,
      monthlyPayment: 8500000,
      dueDate: '05/12/2026',
      note: 'Lãi suất ưu đãi 7.8%/năm, tự động trích nợ ngày 05 hàng tháng.',
    ),
    const LoanRecord(
      id: 'loan_2',
      title: 'Trả góp Laptop học tập Cháu Minh',
      lender: '0% Thẻ tín dụng',
      originalAmount: 19200000,
      remainingAmount: 9600000,
      monthlyPayment: 1600000,
      dueDate: '15/12/2026',
      note: 'Kỳ hạn 12 tháng, còn 6 kỳ cuối.',
    ),
  ];

  List<LoanRecord> get loans => List.unmodifiable(_loans);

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

  void toggleLoanPaid(String id) {
    final idx = _loans.indexWhere((l) => l.id == id);
    if (idx != -1) {
      final current = _loans[idx];
      final nextPaid = !current.paidThisMonth;
      _loans[idx] = current.copyWith(
        paidThisMonth: nextPaid,
        remainingAmount: nextPaid
            ? (current.remainingAmount - current.monthlyPayment)
                .clamp(0, 1 << 60)
            : current.remainingAmount + current.monthlyPayment,
      );
      _commit();
    }
  }

  // ==================== VAULT AES-256 & BREAK-GLASS (CORE) ====================
  final List<VaultDocument> _vaultDocs = [
    const VaultDocument(
      id: 'v1',
      title: 'Căn Cước Công Dân (Chủ hộ - Nguyễn Hùng)',
      type: 'CCCD',
      encryptedSize: '1.2 MB • AES-256',
      updatedAt: '12/10/2026',
      spaceOwner: 'PERSONAL',
      note: 'Số CCCD: 03008800**** • Cấp tại Cục CSQLHC về TTXH',
    ),
    const VaultDocument(
      id: 'v2',
      title: 'Căn Cước Công Dân (Trần Thị Mai)',
      type: 'CCCD',
      encryptedSize: '1.1 MB • AES-256',
      updatedAt: '12/10/2026',
      spaceOwner: 'FAMILY',
      note: 'Lưu bản scan 2 mặt mã hóa AES-256',
    ),
    const VaultDocument(
      id: 'v3',
      title: 'Sổ Đỏ Nhà Đất Thổ Cư Căn hộ A12',
      type: 'Sổ Đỏ',
      encryptedSize: '4.8 MB • AES-256',
      updatedAt: '05/08/2026',
      spaceOwner: 'FAMILY',
      note: 'Bản gốc cất trong két sắt tại phòng ngủ chính',
    ),
    const VaultDocument(
      id: 'v4',
      title: 'Thẻ BHYT & Sổ Bệnh Án Ông Nội',
      type: 'BHYT',
      encryptedSize: '850 KB • AES-256',
      updatedAt: '19/11/2026',
      spaceOwner: 'FAMILY',
      note: 'Hồ sơ khám tim mạch BV Bạch Mai • Có quyền Break-Glass khi cấp cứu',
    ),
  ];

  final List<VaultAuditEntry> _vaultAuditLogs = [
    const VaultAuditEntry(
      timestamp: 'Hôm nay 08:00',
      action: 'Khởi tạo kho mã hóa AES-256 trên thiết bị',
    ),
  ];

  EmergencyBreakGlassGrant _emergencyGrant = EmergencyBreakGlassGrant(
    grantedToName: 'Trần Thị Mai',
    grantedToRelation: 'Vợ (Quản trị Quỹ)',
    active: false,
    expiresAt: DateTime.now().add(const Duration(hours: 24)),
  );

  List<VaultDocument> get vaultDocs => List.unmodifiable(_vaultDocs);
  List<VaultDocument> get visibleVaultDocs {
    if (_activeSpace == AppSpace.personal) {
      return _vaultDocs.where((d) => d.spaceOwner == 'PERSONAL').toList();
    }
    return List.unmodifiable(_vaultDocs);
  }

  List<VaultAuditEntry> get vaultAuditLogs => List.unmodifiable(_vaultAuditLogs);
  EmergencyBreakGlassGrant get emergencyGrant => _emergencyGrant;

  void logVaultAudit(String action) {
    final now = DateTime.now();
    final ts =
        '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    _vaultAuditLogs.insert(0, VaultAuditEntry(timestamp: ts, action: action));
    if (_vaultAuditLogs.length > 30) {
      _vaultAuditLogs.removeLast();
    }
    _commit();
  }

  void addVaultDocument(VaultDocument doc) {
    _vaultDocs.insert(0, doc);
    logVaultAudit('Thêm & mã hóa AES-256: ${doc.title}');
  }

  void updateVaultDocument(VaultDocument updated) {
    final idx = _vaultDocs.indexWhere((d) => d.id == updated.id);
    if (idx != -1) {
      _vaultDocs[idx] = updated;
      logVaultAudit('Cập nhật giấy tờ: ${updated.title}');
    }
  }

  Future<void> removeVaultDocument(String id) async {
    final idx = _vaultDocs.indexWhere((d) => d.id == id);
    if (idx == -1) return;
    final removed = _vaultDocs.removeAt(idx);
    await cryptoService.deleteStoredFile(removed.encryptedFilePath);
    logVaultAudit('Xóa giấy tờ: ${removed.title}');
  }

  void configureEmergencyBreakGlass({
    required String grantedToName,
    required String grantedToRelation,
    required bool active,
    required Duration duration,
  }) {
    _emergencyGrant = EmergencyBreakGlassGrant(
      grantedToName: grantedToName,
      grantedToRelation: grantedToRelation,
      active: active,
      expiresAt: DateTime.now().add(duration),
    );
    logVaultAudit(active
        ? 'Bật Break-Glass cho $grantedToName (${duration.inHours}h)'
        : 'Thu hồi quyền Break-Glass');
  }

  // ==================== HEALTH / VACCINATION (OPTIONAL) ====================
  final List<VaccineShot> _vaccines = [
    const VaccineShot(
      id: 'vac_1',
      memberName: 'Bé Bắp (18 tháng)',
      name: '6 trong 1 (Mũi nhắc lại 18 tháng)',
      scheduledDate: '12/09/2026',
      clinicNote: 'VNVC Trường Chinh • Không sốt sau tiêm',
      completed: true,
    ),
    const VaccineShot(
      id: 'vac_2',
      memberName: 'Bé Bắp (18 tháng)',
      name: 'Viêm não Nhật Bản (Mũi 2)',
      scheduledDate: '20/10/2026',
      clinicNote: 'VNVC Trường Chinh',
      completed: true,
    ),
    const VaccineShot(
      id: 'vac_3',
      memberName: 'Bé Bắp (18 tháng)',
      name: 'Sởi - Quai bị - Rubella (MMR II)',
      scheduledDate: '10/12/2026',
      clinicNote: 'Dự kiến đặt lịch sáng Thứ 5',
      completed: false,
    ),
  ];

  List<VaccineShot> get vaccines => List.unmodifiable(_vaccines);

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

  // ==================== VEHICLES (OPTIONAL) ====================
  final List<VehicleRecord> _vehicles = [
    const VehicleRecord(
      id: 'veh_1',
      name: 'Mazda 3 Luxury',
      plate: '30G-882.91',
      driver: 'Bố Hùng',
      odometerKm: 34200,
      inspectionDue: '16/12/2026',
      insuranceDue: '01/03/2027',
      maintenanceNote: 'Thay dầu định kỳ mốc 35,000 km tại Mazda Giải Phóng.',
    ),
    const VehicleRecord(
      id: 'veh_2',
      name: 'Honda Lead 125',
      plate: '29D2-514.20',
      driver: 'Mẹ Mai',
      odometerKm: 18900,
      inspectionDue: 'Không bắt buộc',
      insuranceDue: '15/05/2027',
      maintenanceNote: 'Vừa thay dầu máy & dầu láp ở mốc 18,500 km.',
    ),
  ];

  List<VehicleRecord> get vehicles => List.unmodifiable(_vehicles);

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

  void removeVehicle(String id) {
    _vehicles.removeWhere((v) => v.id == id);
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

  // ==================== SHARED NOTES (OPTIONAL) ====================
  final List<SharedNote> _sharedNotes = [
    const SharedNote(
      id: 'note_1',
      title: 'Mật Khẩu Wifi & Khóa Cửa Thông Minh',
      content:
          '• Wifi phòng khách: ToAmHungMai_5G / Pass: HungMai2026@\n• Mã cửa từ (Khách khẩn cấp): *#889922#',
      updatedBy: 'Nguyễn Hùng',
      spaceOwner: 'FAMILY',
      pinned: true,
    ),
    const SharedNote(
      id: 'note_2',
      title: 'Số điện thoại Thợ Sửa Điện Nước & Bác Sĩ Nhi',
      content:
          '• Anh Toàn (Điện nước chung cư): 0988.112.334\n• BS. Minh (Phòng khám Nhi gần nhà): 0912.667.889',
      updatedBy: 'Trần Thị Mai',
      spaceOwner: 'FAMILY',
    ),
    const SharedNote(
      id: 'note_3',
      title: 'Ghi chú cá nhân công việc',
      content: 'Chuẩn bị tài liệu kiểm tra sức khỏe định kỳ tháng 12.',
      updatedBy: 'Nguyễn Hùng',
      spaceOwner: 'PERSONAL',
    ),
  ];

  List<SharedNote> get sharedNotes => List.unmodifiable(_sharedNotes);

  List<SharedNote> get visibleNotes {
    final filtered = _activeSpace == AppSpace.personal
        ? _sharedNotes.where((n) => n.spaceOwner == 'PERSONAL').toList()
        : _sharedNotes.where((n) => n.spaceOwner == 'FAMILY').toList();
    filtered.sort((a, b) => (b.pinned ? 1 : 0).compareTo(a.pinned ? 1 : 0));
    return filtered;
  }

  void addSharedNote(String title, String content, {String? spaceOwner}) {
    if (title.trim().isEmpty || content.trim().isEmpty) return;
    _sharedNotes.insert(
      0,
      SharedNote(
        id: 'note_${DateTime.now().millisecondsSinceEpoch}',
        title: title.trim(),
        content: content.trim(),
        updatedBy: 'Nguyễn Hùng',
        spaceOwner: spaceOwner ??
            (_activeSpace == AppSpace.personal ? 'PERSONAL' : 'FAMILY'),
      ),
    );
    _commit();
  }

  void updateSharedNote(SharedNote updated) {
    final idx = _sharedNotes.indexWhere((n) => n.id == updated.id);
    if (idx != -1) {
      _sharedNotes[idx] = updated;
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

  // ==================== EDUCATION & SCHOLARSHIP FUND (OPTIONAL) ====================
  final List<ExamSchedule> _examSchedules = [
    const ExamSchedule(
      id: 'ex_1',
      studentName: 'Nguyễn Minh An (Lớp 7)',
      title: 'Kỳ thi Học kỳ I - Toán & Tiếng Anh',
      examDate: '18/12/2026',
      notes: 'Ôn tập chương Hình học tam giác & Unit 4-6',
    ),
  ];

  final List<ScholarshipAward> _scholarshipAwards = [
    const ScholarshipAward(
      id: 'sch_1',
      studentName: 'Nguyễn Minh An (Cháu Minh - Lớp 7)',
      achievement: 'Học Sinh Giỏi Cấp Quận môn Toán',
      schoolYear: '2025 - 2026',
      rewardAmount: 500000,
      claimed: true,
    ),
    const ScholarshipAward(
      id: 'sch_2',
      studentName: 'Nguyễn Khắc Bảo (Chi 1 - Lớp 12)',
      achievement: 'Đỗ Đại học Bách Khoa Hà Nội',
      schoolYear: '2025 - 2026',
      rewardAmount: 2000000,
      claimed: true,
    ),
  ];

  List<ExamSchedule> get examSchedules => List.unmodifiable(_examSchedules);
  List<ScholarshipAward> get scholarshipAwards =>
      List.unmodifiable(_scholarshipAwards);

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

  void addScholarshipAward(ScholarshipAward award) {
    _scholarshipAwards.insert(0, award);
    _commit();
  }

  void removeScholarshipAward(String id) {
    _scholarshipAwards.removeWhere((a) => a.id == id);
    _commit();
  }

  // ==================== SENIOR SPEED-DIAL CONTACTS ====================
  final List<SeniorContact> _seniorContacts = [
    const SeniorContact(
      id: 'sc_1',
      name: 'Nguyễn Hùng',
      relation: 'Con Trai',
      phone: '0987654321',
    ),
    const SeniorContact(
      id: 'sc_2',
      name: 'Trần Thị Mai',
      relation: 'Con Dâu',
      phone: '0909112233',
    ),
  ];

  List<SeniorContact> get seniorContacts => List.unmodifiable(_seniorContacts);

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

  // ==================== CALENDAR EVENTS (DYNAMIC + CUSTOM) ====================
  final List<CustomCalendarEvent> _customEvents = [
    const CustomCalendarEvent(
      id: 'ev_1',
      title: 'Họp trù bị Ban Trị Sự Dòng Họ',
      solarDate: SolarDate(day: 26, month: 11, year: 2026),
      lunarLabel: '17/10 Âm lịch • 19:30',
      isClanAnniversary: false,
      branch: 'Đại Tôn',
      note: 'Thống nhất lịch tu bổ Nhà thờ Họ & Quỹ Khuyến Học 2027',
    ),
    const CustomCalendarEvent(
      id: 'ev_2',
      title: 'Tiêm Sởi - Quai bị - Rubella (Bé Bắp)',
      solarDate: SolarDate(day: 10, month: 12, year: 2026),
      lunarLabel: '02/11 Âm lịch • 09:00',
      isClanAnniversary: false,
      branch: 'Y Tế',
      note: 'VNVC Trường Chinh — nhớ mang sổ tiêm chủng',
    ),
    const CustomCalendarEvent(
      id: 'ev_3',
      title: 'Hạn Đăng Kiểm Mazda 3 (30G-882.91)',
      solarDate: SolarDate(day: 16, month: 12, year: 2026),
      lunarLabel: '08/11 Âm lịch',
      isClanAnniversary: false,
      branch: 'Xe Cộ',
      note: 'Đem theo đăng ký xe, bảo hiểm TNDS còn hạn',
    ),
  ];

  void addCustomEvent(CustomCalendarEvent event) {
    _customEvents.add(event);
    _commit();
  }

  void updateCustomEvent(CustomCalendarEvent updated) {
    final idx = _customEvents.indexWhere((e) => e.id == updated.id);
    if (idx != -1) {
      _customEvents[idx] = updated;
      _commit();
    }
  }

  void removeCustomEvent(String id) {
    _customEvents.removeWhere((e) => e.id == id);
    _commit();
  }

  List<CustomCalendarEvent> eventsForDate(SolarDate date) {
    final results = <CustomCalendarEvent>[];
    for (final ev in _customEvents) {
      if (ev.solarDate == date) results.add(ev);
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
            id: 'anniv_${m.id}_${date.year}',
            title: 'Giỗ ${m.relation} (${m.name})',
            solarDate: date,
            lunarLabel:
                '${m.deathLunarDay}/${m.deathLunarMonth}${m.deathLunarLeap ? " nhuận" : ""} Âm lịch • Nhà thờ Họ',
            isClanAnniversary: true,
            branch: m.branch,
            note: m.biography.isNotEmpty
                ? m.biography
                : 'Tự động tính từ Cây Phả Hệ theo thuật toán Hồ Ngọc Đức.',
            isEditable: false,
          ));
        }
      }
    }

    if (VietnameseLunarCalendar.isFullOrNewMoon(lunar)) {
      results.add(CustomCalendarEvent(
        id: 'moon_${date.year}_${date.month}_${date.day}',
        title: lunar.day == 15
            ? 'Ngày Rằm Tháng ${lunar.month} Âm Lịch'
            : 'Mùng 1 Tháng ${lunar.month} Âm Lịch',
        solarDate: date,
        lunarLabel: lunar.fullLabel,
        isClanAnniversary: false,
        branch: 'Âm Lịch',
        note: 'Ngày lễ truyền thống thắp hương gia tiên.',
        isEditable: false,
      ));
    }

    return results;
  }

  ({ClanMember member, SolarDate solarDate, int daysUntil})? getNextAnniversary(
    DateTime referenceDate,
  ) {
    final today =
        DateTime(referenceDate.year, referenceDate.month, referenceDate.day);
    ({ClanMember member, SolarDate solarDate, int daysUntil})? best;

    for (final m in genealogy.members) {
      if (!m.isAlive && m.deathLunarDay != null && m.deathLunarMonth != null) {
        final upcoming = VietnameseLunarCalendar.getUpcomingAnniversarySolar(
          m.deathLunarDay!,
          m.deathLunarMonth!,
          m.deathLunarLeap,
          today,
        );
        final diff = upcoming.toDateTime().difference(today).inDays;
        if (best == null || diff < best.daysUntil) {
          best = (member: m, solarDate: upcoming, daysUntil: diff);
        }
      }
    }
    return best;
  }

  // ==================== FULL JSON SERIALIZATION (SQLite) ====================
  Map<String, dynamic> toJson() => {
        'activeSpace': _activeSpace.name,
        'isSeniorMode': _isSeniorMode,
        'backendUrl': _backendUrl,
        'enabledModules': _enabledModules.map((k, v) => MapEntry(k.name, v)),
        'careSuggestions': _careSuggestions.map((e) => e.toJson()).toList(),
        'loveMessages': _loveMessages.map((e) => e.toJson()).toList(),
        'medicineDoses': _medicineDoses.map((e) => e.toJson()).toList(),
        'tonightDinner': _tonightDinner,
        'dinnerPlanner': _dinnerPlanner,
        'weeklyMeals': _weeklyMeals,
        'shoppingList': _shoppingList.map((e) => e.toJson()).toList(),
        'expenses': _expenses.map((e) => e.toJson()).toList(),
        'recurringBills': _recurringBills.map((e) => e.toJson()).toList(),
        'loans': _loans.map((e) => e.toJson()).toList(),
        'vaultDocs': _vaultDocs.map((e) => e.toJson()).toList(),
        'vaultAuditLogs': _vaultAuditLogs.map((e) => e.toJson()).toList(),
        'emergencyGrant': _emergencyGrant.toJson(),
        'vaccines': _vaccines.map((e) => e.toJson()).toList(),
        'vehicles': _vehicles.map((e) => e.toJson()).toList(),
        'sharedNotes': _sharedNotes.map((e) => e.toJson()).toList(),
        'examSchedules': _examSchedules.map((e) => e.toJson()).toList(),
        'scholarshipAwards': _scholarshipAwards.map((e) => e.toJson()).toList(),
        'seniorContacts': _seniorContacts.map((e) => e.toJson()).toList(),
        'customEvents': _customEvents.map((e) => e.toJson()).toList(),
        'genealogy': genealogy.toJson(),
      };

  void _applyJson(Map<String, dynamic> j) {
    if (j['activeSpace'] is String) {
      _activeSpace = AppSpace.values.firstWhere(
        (s) => s.name == j['activeSpace'],
        orElse: () => AppSpace.family,
      );
    }
    if (j['isSeniorMode'] is bool) _isSeniorMode = j['isSeniorMode'] as bool;
    if (j['backendUrl'] is String) _backendUrl = j['backendUrl'] as String;

    if (j['enabledModules'] is Map<String, dynamic>) {
      final mods = j['enabledModules'] as Map<String, dynamic>;
      for (final m in OptionalModule.values) {
        if (mods[m.name] is bool) _enabledModules[m] = mods[m.name] as bool;
      }
    }

    void loadList<T>(
      String key,
      List<T> target,
      T Function(Map<String, dynamic>) parser,
    ) {
      final raw = j[key] as List<dynamic>?;
      if (raw != null) {
        target
          ..clear()
          ..addAll(raw.map((e) => parser(e as Map<String, dynamic>)));
      }
    }

    loadList('careSuggestions', _careSuggestions, CareSuggestion.fromJson);
    loadList('loveMessages', _loveMessages, LoveMessage.fromJson);
    loadList('medicineDoses', _medicineDoses, MedicineDose.fromJson);
    if (j['tonightDinner'] is String) {
      _tonightDinner = j['tonightDinner'] as String;
    }
    if (j['dinnerPlanner'] is String) {
      _dinnerPlanner = j['dinnerPlanner'] as String;
    }
    if (j['weeklyMeals'] is Map<String, dynamic>) {
      _weeklyMeals
        ..clear()
        ..addAll((j['weeklyMeals'] as Map<String, dynamic>)
            .map((k, v) => MapEntry(k, v.toString())));
    }
    loadList('shoppingList', _shoppingList, ShoppingItem.fromJson);
    loadList('expenses', _expenses, ExpenseRecord.fromJson);
    loadList('recurringBills', _recurringBills, RecurringBill.fromJson);
    loadList('loans', _loans, LoanRecord.fromJson);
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
    loadList('scholarshipAwards', _scholarshipAwards, ScholarshipAward.fromJson);
    loadList('seniorContacts', _seniorContacts, SeniorContact.fromJson);
    loadList('customEvents', _customEvents, CustomCalendarEvent.fromJson);
    if (j['genealogy'] is Map<String, dynamic>) {
      genealogy.loadFromJson(j['genealogy'] as Map<String, dynamic>);
    }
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
    return context.dependOnInheritedWidgetOfExactType<FamilyHubScope>()?.notifier;
  }
}
