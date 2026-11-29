// Đợt 2 nấc 2c: care (DEC-013), assets (DEC-014) and the scholarship
// golden board (DEC-016 part 2).

import 'settings_models.dart';

/// A doctor's visit with the prescription photo (DEC-013).
class MedicalVisit {
  final String id;
  final String personId;
  final String personName;

  /// dd/mm/yyyy.
  final String date;
  final String place;
  final String diagnosis;
  final String note;
  final String? prescriptionPhoto;
  final String nextVisit;

  const MedicalVisit({
    required this.id,
    this.personId = '',
    required this.personName,
    required this.date,
    this.place = '',
    this.diagnosis = '',
    this.note = '',
    this.prescriptionPhoto,
    this.nextVisit = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'personId': personId,
        'personName': personName,
        'date': date,
        'place': place,
        'diagnosis': diagnosis,
        'note': note,
        'prescriptionPhoto': prescriptionPhoto,
        'nextVisit': nextVisit,
      };

  factory MedicalVisit.fromJson(Map<String, dynamic> j) => MedicalVisit(
        id: j['id'] as String,
        personId: j['personId'] as String? ?? '',
        personName: j['personName'] as String? ?? '',
        date: j['date'] as String? ?? '',
        place: j['place'] as String? ?? '',
        diagnosis: j['diagnosis'] as String? ?? '',
        note: j['note'] as String? ?? '',
        prescriptionPhoto: j['prescriptionPhoto'] as String?,
        nextVisit: j['nextVisit'] as String? ?? '',
      );
}

/// Pills counted for one medicine (by its alarm id).
class MedicineStock {
  final int alarmId;
  final int pillsLeft;
  final double perDay;
  final String countedAtIso;

  const MedicineStock({
    required this.alarmId,
    required this.pillsLeft,
    required this.perDay,
    required this.countedAtIso,
  });

  /// Days the pills still last on [now] (counting down from the count).
  int daysLeft(DateTime now) {
    if (perDay <= 0) return 999;
    final counted = DateTime.tryParse(countedAtIso) ?? now;
    final start = DateTime(counted.year, counted.month, counted.day);
    final today = DateTime(now.year, now.month, now.day);
    final passed = today.difference(start).inDays.clamp(0, 100000);
    final left = (pillsLeft / perDay).floor() - passed;
    return left < 0 ? 0 : left;
  }

  int pillsNow(DateTime now) {
    final counted = DateTime.tryParse(countedAtIso) ?? now;
    final passed = DateTime(now.year, now.month, now.day)
        .difference(DateTime(counted.year, counted.month, counted.day))
        .inDays
        .clamp(0, 100000);
    final v = pillsLeft - (passed * perDay).round();
    return v < 0 ? 0 : v;
  }

  Map<String, dynamic> toJson() => {
        'alarmId': alarmId,
        'pillsLeft': pillsLeft,
        'perDay': perDay,
        'countedAtIso': countedAtIso,
      };

  factory MedicineStock.fromJson(Map<String, dynamic> j) => MedicineStock(
        alarmId: (j['alarmId'] as num).toInt(),
        pillsLeft: (j['pillsLeft'] as num?)?.toInt() ?? 0,
        perDay: (j['perDay'] as num?)?.toDouble() ?? 1,
        countedAtIso: j['countedAtIso'] as String? ?? '',
      );
}

/// Reminder to buy more when the pills last this many days or fewer.
const medicineLowDays = 5;

/// 'bp' huyết áp (mmHg, value/value2), 'sugar' đường huyết (mmol/L),
/// 'weight' cân nặng (kg).
const vitalKindLabels = {
  'bp': 'Huyết áp',
  'sugar': 'Đường huyết',
  'weight': 'Cân nặng',
};

const vitalUnits = {'bp': 'mmHg', 'sugar': 'mmol/L', 'weight': 'kg'};

class VitalReading {
  final String id;
  final String personId;
  final String personName;
  final String kind;
  final double value;

  /// Diastolic for blood pressure.
  final double? value2;
  final String atIso;
  final String note;

  const VitalReading({
    required this.id,
    this.personId = '',
    required this.personName,
    required this.kind,
    required this.value,
    this.value2,
    required this.atIso,
    this.note = '',
  });

  DateTime get at => DateTime.tryParse(atIso) ?? DateTime(2000);

  String get display {
    String n(double v) =>
        v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);
    final unit = vitalUnits[kind] ?? '';
    return kind == 'bp'
        ? '${n(value)}/${n(value2 ?? 0)} $unit'
        : '${n(value)} $unit';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'personId': personId,
        'personName': personName,
        'kind': kind,
        'value': value,
        'value2': value2,
        'atIso': atIso,
        'note': note,
      };

  factory VitalReading.fromJson(Map<String, dynamic> j) => VitalReading(
        id: j['id'] as String,
        personId: j['personId'] as String? ?? '',
        personName: j['personName'] as String? ?? '',
        kind: j['kind'] as String? ?? 'bp',
        value: (j['value'] as num?)?.toDouble() ?? 0,
        value2: (j['value2'] as num?)?.toDouble(),
        atIso: j['atIso'] as String? ?? '',
        note: j['note'] as String? ?? '',
      );
}

/// Why a reading is out of range, or null when it is fine.
/// Huyết áp ≥ 140/90 cao, < 90/60 thấp; đường huyết ≥ 7.0 cao, < 3.9 thấp;
/// cân nặng đổi từ 3 kg so với lần trước.
String? vitalWarning(VitalReading r, {VitalReading? previous}) {
  switch (r.kind) {
    case 'bp':
      final dia = r.value2 ?? 0;
      if (r.value >= 140 || dia >= 90) return 'Huyết áp cao';
      if (r.value < 90 || (dia > 0 && dia < 60)) return 'Huyết áp thấp';
    case 'sugar':
      if (r.value >= 7.0) return 'Đường huyết cao';
      if (r.value < 3.9) return 'Đường huyết thấp';
    case 'weight':
      if (previous != null && (r.value - previous.value).abs() >= 3) {
        return r.value > previous.value ? 'Tăng cân nhanh' : 'Sụt cân nhanh';
      }
  }
  return null;
}

/// Extra class or school run repeating on weekdays (DEC-013).
class ClassSchedule {
  final String id;
  final String personId;
  final String personName;
  final String subject;

  /// 1 = Thứ 2 … 7 = Chủ nhật.
  final List<int> weekdays;
  final String time;
  final String place;
  final String driver;

  const ClassSchedule({
    required this.id,
    this.personId = '',
    required this.personName,
    required this.subject,
    required this.weekdays,
    this.time = '',
    this.place = '',
    this.driver = '',
  });

  bool occursOn(DateTime d) => weekdays.contains(d.weekday);

  String get daysLabel {
    const names = {1: 'T2', 2: 'T3', 3: 'T4', 4: 'T5', 5: 'T6', 6: 'T7', 7: 'CN'};
    final s = [...weekdays]..sort();
    return s.map((d) => names[d]).join(', ');
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'personId': personId,
        'personName': personName,
        'subject': subject,
        'weekdays': weekdays,
        'time': time,
        'place': place,
        'driver': driver,
      };

  factory ClassSchedule.fromJson(Map<String, dynamic> j) => ClassSchedule(
        id: j['id'] as String,
        personId: j['personId'] as String? ?? '',
        personName: j['personName'] as String? ?? '',
        subject: j['subject'] as String? ?? '',
        weekdays: [for (final d in (j['weekdays'] as List? ?? const [])) (d as num).toInt()],
        time: j['time'] as String? ?? '',
        place: j['place'] as String? ?? '',
        driver: j['driver'] as String? ?? '',
      );
}

/// A service done on a vehicle at an odometer reading (DEC-014).
class MaintenanceLog {
  final String id;
  final String vehicleId;
  final String kind;
  final int km;

  /// Km of the next one of the same kind; 0 = none.
  final int nextKm;

  /// dd/mm/yyyy.
  final String date;
  final int cost;
  final String note;

  /// Date of the next one of the same kind (dd/mm/yyyy), '' = none. The
  /// next service is due at [nextKm] or this date, whichever comes first.
  final String nextDate;

  const MaintenanceLog({
    required this.id,
    required this.vehicleId,
    required this.kind,
    required this.km,
    this.nextKm = 0,
    required this.date,
    this.cost = 0,
    this.note = '',
    this.nextDate = '',
  });

  /// Not a service with a next one: inspection, charging, rent, repairs.
  bool get isService => !vehicleOtherLogKinds.contains(kind);

  Map<String, dynamic> toJson() => {
        'id': id,
        'vehicleId': vehicleId,
        'kind': kind,
        'km': km,
        'nextKm': nextKm,
        'date': date,
        'cost': cost,
        'note': note,
        'nextDate': nextDate,
      };

  factory MaintenanceLog.fromJson(Map<String, dynamic> j) => MaintenanceLog(
        id: j['id'] as String,
        vehicleId: j['vehicleId'] as String? ?? '',
        kind: j['kind'] as String? ?? '',
        km: (j['km'] as num?)?.toInt() ?? 0,
        nextKm: (j['nextKm'] as num?)?.toInt() ?? 0,
        date: j['date'] as String? ?? '',
        cost: (j['cost'] as num?)?.toInt() ?? 0,
        note: j['note'] as String? ?? '',
        nextDate: j['nextDate'] as String? ?? '',
      );
}

/// One kind of vehicle and what it needs.
class VehicleKind {
  final String id;
  final String label;
  final bool electric;

  /// Cars need periodic inspection (đăng kiểm) and a road fee.
  final bool isCar;

  /// E-bikes may have no plate.
  final bool needsPlate;

  /// Services and how far apart they are: (km, months); 0 = not used.
  final Map<String, ({int km, int months})> services;

  const VehicleKind({
    required this.id,
    required this.label,
    required this.electric,
    required this.isCar,
    required this.needsPlate,
    required this.services,
  });
}

const vehicleKinds = <VehicleKind>[
  VehicleKind(
    id: 'car',
    label: 'Ô tô xăng, dầu',
    electric: false,
    isCar: true,
    needsPlate: true,
    services: {
      'Thay dầu': (km: 5000, months: 6),
      'Bảo dưỡng định kỳ': (km: 10000, months: 12),
      'Thay lọc gió': (km: 10000, months: 12),
      'Thay má phanh': (km: 20000, months: 24),
      'Thay dầu phanh': (km: 40000, months: 24),
      'Thay lốp': (km: 40000, months: 48),
    },
  ),
  VehicleKind(
    id: 'ecar',
    label: 'Ô tô điện',
    electric: true,
    isCar: true,
    needsPlate: true,
    services: {
      'Kiểm tra pin và hệ thống điện': (km: 12000, months: 12),
      'Bảo dưỡng định kỳ': (km: 12000, months: 12),
      'Thay lọc gió điều hoà': (km: 12000, months: 12),
      'Thay má phanh': (km: 30000, months: 24),
      'Thay dầu phanh': (km: 40000, months: 24),
      'Thay lốp': (km: 40000, months: 48),
    },
  ),
  VehicleKind(
    id: 'moto',
    label: 'Xe máy xăng',
    electric: false,
    isCar: false,
    needsPlate: true,
    services: {
      'Thay dầu': (km: 2000, months: 3),
      'Bảo dưỡng định kỳ': (km: 5000, months: 6),
      'Thay má phanh': (km: 10000, months: 12),
      'Thay lốp': (km: 20000, months: 36),
    },
  ),
  VehicleKind(
    id: 'emoto',
    label: 'Xe máy điện',
    electric: true,
    isCar: false,
    needsPlate: true,
    services: {
      'Kiểm tra pin và hệ thống điện': (km: 5000, months: 6),
      'Bảo dưỡng định kỳ': (km: 5000, months: 6),
      'Thay má phanh': (km: 8000, months: 12),
      'Thay lốp': (km: 15000, months: 36),
    },
  ),
  VehicleKind(
    id: 'ebike',
    label: 'Xe đạp điện',
    electric: true,
    isCar: false,
    needsPlate: false,
    services: {
      'Kiểm tra pin': (km: 0, months: 6),
      'Bảo dưỡng định kỳ': (km: 0, months: 6),
      'Thay lốp': (km: 0, months: 24),
    },
  ),
];

VehicleKind vehicleKindOf(String id) =>
    vehicleKinds.firstWhere((k) => k.id == id, orElse: () => vehicleKinds.first);

/// Log entries that are not services with a "next one".
const vehicleOtherLogKinds = {'Đăng kiểm', 'Sửa chữa', 'Sạc điện', 'Thuê pin'};

/// Finance category for everything spent on vehicles.
const vehicleExpenseCategory = 'Xe cộ';

/// Remind of a date-based service this many days ahead.
const maintenanceSoonDays = 14;

/// Common services and how far apart they are, in km (older callers).
const maintenanceKinds = <String, int>{
  'Thay dầu': 3000,
  'Thay lọc gió': 10000,
  'Thay lốp': 40000,
  'Bảo dưỡng định kỳ': 5000,
  'Thay má phanh': 20000,
};

/// Remind when the next service is this close.
const maintenanceSoonKm = 300;

/// A home appliance with its warranty and the trusted repairer (DEC-014).
class HomeAppliance {
  final String id;
  final String name;
  final String brand;

  /// dd/mm/yyyy or ''.
  final String boughtDate;
  final String warrantyUntil;
  final String repairerName;
  final String repairerPhone;
  final String note;

  /// Photos of the warranty card or receipt (file paths on the phone).
  final List<String> photos;

  /// Periodic care, e.g. "Vệ sinh" every 6 months; 0 = none.
  final int careEveryMonths;
  final String careTask;

  /// Last time the care was done, dd/mm/yyyy or ''.
  final String lastCareDate;

  const HomeAppliance({
    required this.id,
    required this.name,
    this.brand = '',
    this.boughtDate = '',
    this.warrantyUntil = '',
    this.repairerName = '',
    this.repairerPhone = '',
    this.note = '',
    this.photos = const [],
    this.careEveryMonths = 0,
    this.careTask = '',
    this.lastCareDate = '',
  });

  HomeAppliance copyWith({List<String>? photos, String? lastCareDate}) => HomeAppliance(
        id: id,
        name: name,
        brand: brand,
        boughtDate: boughtDate,
        warrantyUntil: warrantyUntil,
        repairerName: repairerName,
        repairerPhone: repairerPhone,
        note: note,
        photos: photos ?? this.photos,
        careEveryMonths: careEveryMonths,
        careTask: careTask,
        lastCareDate: lastCareDate ?? this.lastCareDate,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'brand': brand,
        'boughtDate': boughtDate,
        'warrantyUntil': warrantyUntil,
        'repairerName': repairerName,
        'repairerPhone': repairerPhone,
        'note': note,
        'photos': photos,
        'careEveryMonths': careEveryMonths,
        'careTask': careTask,
        'lastCareDate': lastCareDate,
      };

  factory HomeAppliance.fromJson(Map<String, dynamic> j) => HomeAppliance(
        id: j['id'] as String,
        name: j['name'] as String? ?? '',
        brand: j['brand'] as String? ?? '',
        boughtDate: j['boughtDate'] as String? ?? '',
        warrantyUntil: j['warrantyUntil'] as String? ?? '',
        repairerName: j['repairerName'] as String? ?? '',
        repairerPhone: j['repairerPhone'] as String? ?? '',
        note: j['note'] as String? ?? '',
        photos: [for (final p in (j['photos'] as List? ?? const [])) p.toString()],
        careEveryMonths: (j['careEveryMonths'] as num?)?.toInt() ?? 0,
        careTask: j['careTask'] as String? ?? '',
        lastCareDate: j['lastCareDate'] as String? ?? '',
      );
}

/// A repair or a periodic care done on an appliance.
class ApplianceRepair {
  final String id;
  final String applianceId;

  /// dd/mm/yyyy.
  final String date;
  final String issue;
  final String repairer;
  final int cost;
  final String note;

  /// True for the periodic care (vệ sinh, thay lõi…), false for a repair.
  final bool isCare;

  const ApplianceRepair({
    required this.id,
    required this.applianceId,
    required this.date,
    required this.issue,
    this.repairer = '',
    this.cost = 0,
    this.note = '',
    this.isCare = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'applianceId': applianceId,
        'date': date,
        'issue': issue,
        'repairer': repairer,
        'cost': cost,
        'note': note,
        'isCare': isCare,
      };

  factory ApplianceRepair.fromJson(Map<String, dynamic> j) => ApplianceRepair(
        id: j['id'] as String,
        applianceId: j['applianceId'] as String? ?? '',
        date: j['date'] as String? ?? '',
        issue: j['issue'] as String? ?? '',
        repairer: j['repairer'] as String? ?? '',
        cost: (j['cost'] as num?)?.toInt() ?? 0,
        note: j['note'] as String? ?? '',
        isCare: j['isCare'] as bool? ?? false,
      );
}

/// Something about a vehicle or an appliance coming due (or overdue).
class AssetDeadline {
  final String assetId;
  final String assetName;
  final AppSpace space;

  /// What is due: 'Đăng kiểm', 'Bảo hiểm', 'Bảo hành'…
  final String what;
  final DateTime date;

  /// Negative when already past.
  final int daysLeft;
  final bool isVehicle;

  const AssetDeadline({
    required this.assetId,
    required this.assetName,
    required this.space,
    required this.what,
    required this.date,
    required this.daysLeft,
    required this.isVehicle,
  });
}

/// A certificate sent by a parent, waiting for the scholarship board
/// (DEC-016 part 2). Approved ones go on the golden board.
class ScholarshipSubmission {
  final String id;
  final String studentName;
  final String personId;
  final String achievement;
  final String schoolYear;
  final String? photoPath;
  final String submittedBy;
  final String submittedAtIso;

  /// 'pending' | 'approved' | 'rejected'.
  final String status;
  final String reviewNote;

  const ScholarshipSubmission({
    required this.id,
    required this.studentName,
    this.personId = '',
    required this.achievement,
    required this.schoolYear,
    this.photoPath,
    required this.submittedBy,
    required this.submittedAtIso,
    this.status = 'pending',
    this.reviewNote = '',
  });

  ScholarshipSubmission withStatus(String s, String note) => ScholarshipSubmission(
        id: id,
        studentName: studentName,
        personId: personId,
        achievement: achievement,
        schoolYear: schoolYear,
        photoPath: photoPath,
        submittedBy: submittedBy,
        submittedAtIso: submittedAtIso,
        status: s,
        reviewNote: note,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'studentName': studentName,
        'personId': personId,
        'achievement': achievement,
        'schoolYear': schoolYear,
        'photoPath': photoPath,
        'submittedBy': submittedBy,
        'submittedAtIso': submittedAtIso,
        'status': status,
        'reviewNote': reviewNote,
      };

  factory ScholarshipSubmission.fromJson(Map<String, dynamic> j) =>
      ScholarshipSubmission(
        id: j['id'] as String,
        studentName: j['studentName'] as String? ?? '',
        personId: j['personId'] as String? ?? '',
        achievement: j['achievement'] as String? ?? '',
        schoolYear: j['schoolYear'] as String? ?? '',
        photoPath: j['photoPath'] as String?,
        submittedBy: j['submittedBy'] as String? ?? '',
        submittedAtIso: j['submittedAtIso'] as String? ?? '',
        status: j['status'] as String? ?? 'pending',
        reviewNote: j['reviewNote'] as String? ?? '',
      );
}

/// Kinds of papers whose expiry is reminded (DEC-014).
const expiringDocTypes = [
  'Hộ chiếu',
  'CCCD',
  'Bằng lái',
  'Bảo hiểm',
  'Hợp đồng thuê nhà',
];

/// Reminder points before a paper expires, in days.
const docExpiryRemindDays = [90, 30];
