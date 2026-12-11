// Đợt 2 nấc 2c: care (DEC-013), assets (DEC-014) and the scholarship
// golden board (DEC-016 part 2).

import '../l10n/app_locale.dart';
import 'settings_models.dart';
import '../utils/date_format.dart';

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

  /// What the visit cost (đồng), 0 = not noted.
  final int cost;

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
    this.cost = 0,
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
        if (cost > 0) 'cost': cost,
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
        cost: (j['cost'] as num?)?.toInt() ?? 0,
      );
}

/// Childhood shots by age in months (Tiêm chủng mở rộng and common
/// services), for reference: the health station has the final say.
const childVaccineSchedule = <({String name, int months})>[
  (name: 'Viêm gan B sơ sinh', months: 0), // l10n-ignore: saved value
  (name: 'Lao (BCG)', months: 1),
  (name: '6 trong 1 – mũi 1', months: 2), // l10n-ignore: saved value
  (name: 'Bại liệt uống – lần 1', months: 2), // l10n-ignore: saved value
  (name: 'Phế cầu – mũi 1', months: 2), // l10n-ignore: saved value
  (name: '6 trong 1 – mũi 2', months: 3), // l10n-ignore: saved value
  (name: 'Bại liệt uống – lần 2', months: 3), // l10n-ignore: saved value
  (name: '6 trong 1 – mũi 3', months: 4), // l10n-ignore: saved value
  (name: 'Bại liệt uống – lần 3', months: 4), // l10n-ignore: saved value
  (name: 'Bại liệt tiêm (IPV)', months: 5), // l10n-ignore: saved value
  (name: 'Cúm – mũi 1', months: 6), // l10n-ignore: saved value
  (name: 'Sởi', months: 9), // l10n-ignore: saved value
  (name: 'Viêm não Nhật Bản – mũi 1', months: 12), // l10n-ignore: saved value
  (name: 'Viêm não Nhật Bản – mũi 2', months: 13), // l10n-ignore: saved value
  (name: 'Thuỷ đậu', months: 12), // l10n-ignore: saved value
  (name: 'Sởi – Rubella', months: 18), // l10n-ignore: saved value
  (name: 'Bạch hầu – Ho gà – Uốn ván nhắc lại', months: 18), // l10n-ignore: saved value
  (name: 'Viêm não Nhật Bản – mũi 3', months: 24), // l10n-ignore: saved value
];

/// One ticked dose: the medicine log ("nhật ký uống thuốc").
class MedTake {
  final int alarmId;
  final String groupKey;
  final String day; // yyyy-mm-dd
  final String atIso;
  final String byName;
  final double pills;

  const MedTake({
    required this.alarmId,
    required this.groupKey,
    required this.day,
    required this.atIso,
    this.byName = '',
    this.pills = 1,
  });

  /// Mã để đồng bộ: mỗi liều mỗi ngày một lần đánh dấu (suy ra, không đọc lại).
  String get id => '${alarmId}_$day';

  Map<String, dynamic> toJson() => {
        'id': id,
        'alarmId': alarmId,
        'groupKey': groupKey,
        'day': day,
        'atIso': atIso,
        'byName': byName,
        'pills': pills,
      };

  factory MedTake.fromJson(Map<String, dynamic> j) => MedTake(
        alarmId: (j['alarmId'] as num).toInt(),
        groupKey: j['groupKey'] as String? ?? '',
        day: j['day'] as String? ?? '',
        atIso: j['atIso'] as String? ?? '',
        byName: j['byName'] as String? ?? '',
        pills: (j['pills'] as num?)?.toDouble() ?? 1,
      );
}

/// Pills counted for one medicine (kept on one of its doses).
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
    final start = dateOnly(counted);
    final today = dateOnly(now);
    final passed = today.difference(start).inDays.clamp(0, 100000);
    final left = (pillsLeft / perDay).floor() - passed;
    return left < 0 ? 0 : left;
  }

  int pillsNow(DateTime now) {
    final counted = DateTime.tryParse(countedAtIso) ?? now;
    final passed = dateOnly(now)
        .difference(dateOnly(counted))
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
const vitalKinds = ['bp', 'sugar', 'weight'];

String vitalKindLabel(String kind, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (kind) {
    'bp' => t.vitalKindBp,
    'sugar' => t.vitalKindSugar,
    'weight' => t.vitalKindWeight,
    _ => kind,
  };
}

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
String? vitalWarning(VitalReading r,
    {VitalReading? previous, AppLocalizations? l10n}) {
  final t = l10n ?? appL10n;
  switch (r.kind) {
    case 'bp':
      final dia = r.value2 ?? 0;
      if (r.value >= 140 || dia >= 90) return t.vitalWarnHighBp;
      if (r.value < 90 || (dia > 0 && dia < 60)) return t.vitalWarnLowBp;
    case 'sugar':
      if (r.value >= 7.0) return t.vitalWarnHighSugar;
      if (r.value < 3.9) return t.vitalWarnLowSugar;
    case 'weight':
      if (previous != null && (r.value - previous.value).abs() >= 3) {
        return r.value > previous.value
            ? t.vitalWarnWeightUp
            : t.vitalWarnWeightDown;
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

  /// Who takes the child (a member id when picked, else just the name).
  final String driver;
  final String driverId;

  /// Monthly fee in đ; 0 = not entered.
  final int monthlyFee;

  const ClassSchedule({
    required this.id,
    this.personId = '',
    required this.personName,
    required this.subject,
    required this.weekdays,
    this.time = '',
    this.place = '',
    this.driver = '',
    this.driverId = '',
    this.monthlyFee = 0,
  });

  bool occursOn(DateTime d) => weekdays.contains(d.weekday);

  String get daysLabel => daysLabelIn();

  String daysLabelIn([AppLocalizations? l10n]) {
    final s = [...weekdays]..sort();
    return s.map((d) => weekdayShortName(d, l10n)).join(', ');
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
        'driverId': driverId,
        'monthlyFee': monthlyFee,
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
        driverId: j['driverId'] as String? ?? '',
        monthlyFee: (j['monthlyFee'] as num?)?.toInt() ?? 0,
      );
}

/// A child's school card: school, class, the homeroom teacher, the class
/// group link (Zalo…). One per child, keyed by member id.
class StudentProfile {
  final String personId;
  final String school;
  final String className;
  final String teacherName;
  final String teacherPhone;
  final String groupLink;

  const StudentProfile({
    required this.personId,
    this.school = '',
    this.className = '',
    this.teacherName = '',
    this.teacherPhone = '',
    this.groupLink = '',
  });

  Map<String, dynamic> toJson() => {
        'personId': personId,
        'school': school,
        'className': className,
        'teacherName': teacherName,
        'teacherPhone': teacherPhone,
        'groupLink': groupLink,
      };

  factory StudentProfile.fromJson(Map<String, dynamic> j) => StudentProfile(
        personId: j['personId'] as String? ?? '',
        school: j['school'] as String? ?? '',
        className: j['className'] as String? ?? '',
        teacherName: j['teacherName'] as String? ?? '',
        teacherPhone: j['teacherPhone'] as String? ?? '',
        groupLink: j['groupLink'] as String? ?? '',
      );
}

/// Ratings on the school report (Thông tư 22).
/// Saved as these Vietnamese words; show them with [termRatingLabel].
const termRatings = ['Tốt', 'Khá', 'Đạt', 'Chưa đạt']; // l10n-ignore: saved values
/// Saved as these Vietnamese words; show them with [termNameLabel].
const termNames = ['Học kỳ I', 'Học kỳ II', 'Cả năm']; // l10n-ignore: saved values

/// Name of a saved term ([termNames]); an unknown value is shown as is.
String termNameLabel(String term, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (termNames.indexOf(term)) {
    0 => t.eduTermOne,
    1 => t.eduTermTwo,
    2 => t.eduTermYear,
    _ => term,
  };
}

/// Short name of a saved term for the progress chart.
String termShortLabel(String term, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (termNames.indexOf(term)) {
    0 => t.eduTermShortOne,
    2 => t.eduTermShortYear,
    _ => t.eduTermShortTwo,
  };
}

/// Name of a saved rating ([termRatings]); an unknown value is shown as is.
String termRatingLabel(String rating, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (termRatings.indexOf(rating)) {
    0 => t.eduRatingGood,
    1 => t.eduRatingFair,
    2 => t.eduRatingPass,
    3 => t.eduRatingNotYet,
    _ => rating,
  };
}

/// A term's result: average, rating, a note, the report card photo.
class TermResult {
  final String id;
  final String personId;
  final String schoolYear;
  final String term;

  /// Average mark on 10, 0 = not entered.
  final double average;
  final String rating;
  final String note;
  final String? photoPath;

  const TermResult({
    required this.id,
    required this.personId,
    required this.schoolYear,
    required this.term,
    this.average = 0,
    this.rating = '',
    this.note = '',
    this.photoPath,
  });

  /// Sort key: school year then term order.
  String get sortKey => '$schoolYear-${termNames.indexOf(term)}';

  Map<String, dynamic> toJson() => {
        'id': id,
        'personId': personId,
        'schoolYear': schoolYear,
        'term': term,
        'average': average,
        'rating': rating,
        'note': note,
        'photoPath': photoPath,
      };

  factory TermResult.fromJson(Map<String, dynamic> j) => TermResult(
        id: j['id'] as String,
        personId: j['personId'] as String? ?? '',
        schoolYear: j['schoolYear'] as String? ?? '',
        term: j['term'] as String? ?? '',
        average: (j['average'] as num?)?.toDouble() ?? 0,
        rating: j['rating'] as String? ?? '',
        note: j['note'] as String? ?? '',
        photoPath: j['photoPath'] as String?,
      );
}

/// Something to pay for a child's schooling: tuition by term, extra
/// classes by month, class fund… "Đã đóng" logs it in Thu chi; a monthly
/// one moves on to next month.
class SchoolFee {
  final String id;
  final String personId;
  final String title;
  final int amount;

  /// dd/mm/yyyy.
  final String dueDate;

  /// 'once' | 'monthly' | 'term' (every 5 months).
  final String repeat;
  final bool paid;

  /// The last payment, so a mistaken "Đã đóng" can be taken back: the
  /// due date before it and the Thu chi line it wrote.
  final String prevDueDate;
  final String lastExpenseId;
  final String lastPaidOn;

  const SchoolFee({
    required this.id,
    required this.personId,
    required this.title,
    required this.amount,
    required this.dueDate,
    this.repeat = 'once',
    this.paid = false,
    this.prevDueDate = '',
    this.lastExpenseId = '',
    this.lastPaidOn = '',
  });

  SchoolFee copyWith({
    String? dueDate,
    bool? paid,
    String? prevDueDate,
    String? lastExpenseId,
    String? lastPaidOn,
  }) =>
      SchoolFee(
        id: id,
        personId: personId,
        title: title,
        amount: amount,
        dueDate: dueDate ?? this.dueDate,
        repeat: repeat,
        paid: paid ?? this.paid,
        prevDueDate: prevDueDate ?? this.prevDueDate,
        lastExpenseId: lastExpenseId ?? this.lastExpenseId,
        lastPaidOn: lastPaidOn ?? this.lastPaidOn,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'personId': personId,
        'title': title,
        'amount': amount,
        'dueDate': dueDate,
        'repeat': repeat,
        'paid': paid,
        if (prevDueDate.isNotEmpty) 'prevDueDate': prevDueDate,
        if (lastExpenseId.isNotEmpty) 'lastExpenseId': lastExpenseId,
        if (lastPaidOn.isNotEmpty) 'lastPaidOn': lastPaidOn,
      };

  factory SchoolFee.fromJson(Map<String, dynamic> j) => SchoolFee(
        id: j['id'] as String,
        personId: j['personId'] as String? ?? '',
        title: j['title'] as String? ?? '',
        amount: (j['amount'] as num?)?.toInt() ?? 0,
        dueDate: j['dueDate'] as String? ?? '',
        repeat: j['repeat'] as String? ?? 'once',
        paid: j['paid'] as bool? ?? false,
        prevDueDate: j['prevDueDate'] as String? ?? '',
        lastExpenseId: j['lastExpenseId'] as String? ?? '',
        lastPaidOn: j['lastPaidOn'] as String? ?? '',
      );
}

/// Branch name that marks a calendar event as a school one (họp phụ
/// huynh, nộp giấy tờ, ngày nghỉ…).
const schoolEventBranch = 'Trường học'; // l10n-ignore: saved value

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

  /// The Thu chi entry this log wrote, so deleting the log removes it too.
  final String? expenseId;

  /// What the log replaced (old inspection due date, old rent month), put
  /// back when the log is deleted.
  final String prevValue;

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
    this.expenseId,
    this.prevValue = '',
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
        if (expenseId != null) 'expenseId': expenseId,
        if (prevValue.isNotEmpty) 'prevValue': prevValue,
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
        expenseId: j['expenseId'] as String?,
        prevValue: j['prevValue'] as String? ?? '',
      );
}

/// One kind of vehicle and what it needs.
class VehicleKind {
  final String id;
  final bool electric;

  /// Cars need periodic inspection (đăng kiểm) and a road fee.
  final bool isCar;

  /// E-bikes may have no plate.
  final bool needsPlate;

  /// Services and how far apart they are: (km, months); 0 = not used.
  final Map<String, ({int km, int months})> services;

  const VehicleKind({
    required this.id,
    required this.electric,
    required this.isCar,
    required this.needsPlate,
    required this.services,
  });

  String get label => labelIn();

  String labelIn([AppLocalizations? l10n]) {
    final t = l10n ?? appL10n;
    return switch (id) {
      'car' => t.vehicleKindCar,
      'ecar' => t.vehicleKindEcar,
      'moto' => t.vehicleKindMoto,
      'emoto' => t.vehicleKindEmoto,
      'ebike' => t.vehicleKindEbike,
      _ => id,
    };
  }
}

const vehicleKinds = <VehicleKind>[
  VehicleKind(
    id: 'car',
    electric: false,
    isCar: true,
    needsPlate: true,
    services: {
      'Thay dầu': (km: 5000, months: 6), // l10n-ignore: saved value
      'Bảo dưỡng định kỳ': (km: 10000, months: 12), // l10n-ignore: saved value
      'Thay lọc gió': (km: 10000, months: 12), // l10n-ignore: saved value
      'Thay má phanh': (km: 20000, months: 24), // l10n-ignore: saved value
      'Thay dầu phanh': (km: 40000, months: 24), // l10n-ignore: saved value
      'Thay lốp': (km: 40000, months: 48), // l10n-ignore: saved value
    },
  ),
  VehicleKind(
    id: 'ecar',
    electric: true,
    isCar: true,
    needsPlate: true,
    services: {
      'Kiểm tra pin và hệ thống điện': (km: 12000, months: 12), // l10n-ignore: saved value
      'Bảo dưỡng định kỳ': (km: 12000, months: 12), // l10n-ignore: saved value
      'Thay lọc gió điều hoà': (km: 12000, months: 12), // l10n-ignore: saved value
      'Thay má phanh': (km: 30000, months: 24), // l10n-ignore: saved value
      'Thay dầu phanh': (km: 40000, months: 24), // l10n-ignore: saved value
      'Thay lốp': (km: 40000, months: 48), // l10n-ignore: saved value
    },
  ),
  VehicleKind(
    id: 'moto',
    electric: false,
    isCar: false,
    needsPlate: true,
    services: {
      'Thay dầu': (km: 2000, months: 3), // l10n-ignore: saved value
      'Bảo dưỡng định kỳ': (km: 5000, months: 6), // l10n-ignore: saved value
      'Thay má phanh': (km: 10000, months: 12), // l10n-ignore: saved value
      'Thay lốp': (km: 20000, months: 36), // l10n-ignore: saved value
    },
  ),
  VehicleKind(
    id: 'emoto',
    electric: true,
    isCar: false,
    needsPlate: true,
    services: {
      'Kiểm tra pin và hệ thống điện': (km: 5000, months: 6), // l10n-ignore: saved value
      'Bảo dưỡng định kỳ': (km: 5000, months: 6), // l10n-ignore: saved value
      'Thay má phanh': (km: 8000, months: 12), // l10n-ignore: saved value
      'Thay lốp': (km: 15000, months: 36), // l10n-ignore: saved value
    },
  ),
  VehicleKind(
    id: 'ebike',
    electric: true,
    isCar: false,
    needsPlate: false,
    services: {
      'Kiểm tra pin': (km: 0, months: 6), // l10n-ignore: saved value
      'Bảo dưỡng định kỳ': (km: 0, months: 6), // l10n-ignore: saved value
      'Thay lốp': (km: 0, months: 24), // l10n-ignore: saved value
    },
  ),
];

VehicleKind vehicleKindOf(String id) =>
    vehicleKinds.firstWhere((k) => k.id == id, orElse: () => vehicleKinds.first);

/// The name of a service or log entry to show. They are saved in Vietnamese
/// ([VehicleKind.services], [vehicleOtherLogKinds]); a name the user typed or
/// one not known here is shown as saved.
String vehicleServiceLabel(String kind, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (kind) {
    'Thay dầu' => t.vehicleSvcOilChange, // l10n-ignore: saved value
    'Bảo dưỡng định kỳ' => t.vehicleSvcRoutine, // l10n-ignore: saved value
    'Thay lọc gió' => t.vehicleSvcAirFilter, // l10n-ignore: saved value
    'Thay má phanh' => t.vehicleSvcBrakePads, // l10n-ignore: saved value
    'Thay dầu phanh' => t.vehicleSvcBrakeFluid, // l10n-ignore: saved value
    'Thay lốp' => t.vehicleSvcTyres, // l10n-ignore: saved value
    'Kiểm tra pin và hệ thống điện' => t.vehicleSvcBatteryAndElectrics, // l10n-ignore: saved value
    'Thay lọc gió điều hoà' => t.vehicleSvcCabinFilter, // l10n-ignore: saved value
    'Kiểm tra pin' => t.vehicleSvcBatteryCheck, // l10n-ignore: saved value
    'Đăng kiểm' => t.vehicleInspection, // l10n-ignore: saved value
    'Sửa chữa' => t.vehicleLogRepair, // l10n-ignore: saved value
    'Sạc điện' => t.vehicleLogCharge, // l10n-ignore: saved value
    'Thuê pin' => t.vehicleLogBatteryRent, // l10n-ignore: saved value
    _ => kind,
  };
}

/// Log entries that are not services with a "next one".
const vehicleOtherLogKinds = {'Đăng kiểm', 'Sửa chữa', 'Sạc điện', 'Thuê pin'}; // l10n-ignore: saved value

/// Finance category for everything spent on vehicles.
const vehicleExpenseCategory = 'Xe cộ'; // l10n-ignore: saved value

/// Remind of a date-based service this many days ahead.
const maintenanceSoonDays = 14;

/// Common services and how far apart they are, in km (older callers).
const maintenanceKinds = <String, int>{
  'Thay dầu': 3000, // l10n-ignore: saved value
  'Thay lọc gió': 10000, // l10n-ignore: saved value
  'Thay lốp': 40000, // l10n-ignore: saved value
  'Bảo dưỡng định kỳ': 5000, // l10n-ignore: saved value
  'Thay má phanh': 20000, // l10n-ignore: saved value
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

  /// The Thu chi entry this wrote, removed with it.
  final String? expenseId;

  /// The appliance's last care date before this one, put back on delete.
  final String prevValue;

  const ApplianceRepair({
    required this.id,
    required this.applianceId,
    required this.date,
    required this.issue,
    this.repairer = '',
    this.cost = 0,
    this.note = '',
    this.isCare = false,
    this.expenseId,
    this.prevValue = '',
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
        if (expenseId != null) 'expenseId': expenseId,
        if (prevValue.isNotEmpty) 'prevValue': prevValue,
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
        expenseId: j['expenseId'] as String?,
        prevValue: j['prevValue'] as String? ?? '',
      );
}

/// Something about a vehicle or an appliance coming due (or overdue).
class AssetDeadline {
  final String assetId;
  final String assetName;
  final AppSpace space;

  /// Stable id of what is due (inspection, insurance, warranty, care…),
  /// for notification ids and icons.
  final String kind;

  /// Words for what is due, in the app's language.
  final String what;
  final DateTime date;

  /// Negative when already past.
  final int daysLeft;
  final bool isVehicle;

  const AssetDeadline({
    required this.assetId,
    required this.assetName,
    required this.space,
    this.kind = '',
    required this.what,
    required this.date,
    required this.daysLeft,
    required this.isVehicle,
  });
}

/// A certificate sent by a parent, waiting for the scholarship board
/// (DEC-016 part 2). Approved ones go on the golden board.
/// Kinds of achievement and the default reward of each (the clan edits
/// its own rates per round). 0 = the board decides.
const scholarshipCategories = <({String id, int reward})>[
  (id: 'hsg_truong', reward: 200000),
  (id: 'hsg_huyen', reward: 300000),
  (id: 'hsg_tinh', reward: 500000),
  (id: 'hsg_qg', reward: 1000000),
  (id: 'dai_hoc', reward: 1000000),
  (id: 'thu_khoa', reward: 2000000),
  (id: 'khac', reward: 0),
];

/// "Học sinh giỏi cấp xã / phường · môn Toán": category label, then the
/// achievement; "khac" (other) shows the achievement alone.
String scholarshipTitle(String category, String achievement,
    [AppLocalizations? l10n]) {
  final c = scholarshipCategoryLabel(category, l10n);
  if (c.isEmpty || category == 'khac') return achievement;
  return achievement.isEmpty ? c : '$c · $achievement';
}

/// Name of an achievement kind; '' for an unknown id.
String scholarshipCategoryLabel(String id, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (id) {
    'hsg_truong' => t.scholarCatSchool,
    'hsg_huyen' => t.scholarCatCommune,
    'hsg_tinh' => t.scholarCatProvince,
    'hsg_qg' => t.scholarCatNational,
    'dai_hoc' => t.scholarCatUniversity,
    'thu_khoa' => t.scholarCatTopScorer,
    'khac' => t.commonOther,
    _ => '',
  };
}

/// "2025–2026" for the school year that [d] falls in (starts in September).
String schoolYearOf(DateTime d) {
  final y = d.month >= 9 ? d.year : d.year - 1;
  return '$y–${y + 1}';
}

/// Older saves wrote "2025 - 2026" or "2025-2026".
String normalizeSchoolYear(String raw) {
  final m = RegExp(r'(\d{4})\D+(\d{4})').firstMatch(raw);
  return m == null ? raw.trim() : '${m.group(1)}–${m.group(2)}';
}

/// One scholarship round, usually one per school year: submissions are
/// due by [deadline], rewards handed out on [awardDate] (often Giỗ Tổ),
/// paid from the clan fund campaign [fundCampaignId].
class ScholarshipRound {
  final String id;
  final String schoolYear;

  /// dd/mm/yyyy or ''.
  final String deadline;
  final String awardDate;
  final String fundCampaignId;
  final bool closed;

  /// Reward per category id; missing = the default in [scholarshipCategories].
  final Map<String, int> rates;

  const ScholarshipRound({
    required this.id,
    required this.schoolYear,
    this.deadline = '',
    this.awardDate = '',
    this.fundCampaignId = '',
    this.closed = false,
    this.rates = const {},
  });

  int rateFor(String category) =>
      rates[category] ??
      scholarshipCategories.where((c) => c.id == category).firstOrNull?.reward ??
      0;

  ScholarshipRound copyWith({
    String? schoolYear,
    String? deadline,
    String? awardDate,
    String? fundCampaignId,
    bool? closed,
    Map<String, int>? rates,
  }) =>
      ScholarshipRound(
        id: id,
        schoolYear: schoolYear ?? this.schoolYear,
        deadline: deadline ?? this.deadline,
        awardDate: awardDate ?? this.awardDate,
        fundCampaignId: fundCampaignId ?? this.fundCampaignId,
        closed: closed ?? this.closed,
        rates: rates ?? this.rates,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'schoolYear': schoolYear,
        'deadline': deadline,
        'awardDate': awardDate,
        'fundCampaignId': fundCampaignId,
        'closed': closed,
        'rates': rates,
      };

  factory ScholarshipRound.fromJson(Map<String, dynamic> j) => ScholarshipRound(
        id: j['id'] as String,
        schoolYear: j['schoolYear'] as String? ?? '',
        deadline: j['deadline'] as String? ?? '',
        awardDate: j['awardDate'] as String? ?? '',
        fundCampaignId: j['fundCampaignId'] as String? ?? '',
        closed: j['closed'] as bool? ?? false,
        rates: {
          for (final e in ((j['rates'] as Map?) ?? const {}).entries)
            e.key.toString(): (e.value as num).toInt(),
        },
      );
}

class ScholarshipSubmission {
  final String id;
  final String studentName;
  final String personId;

  /// Details: subject, school… (the kind is in [category]).
  final String achievement;
  final String schoolYear;
  final String? photoPath;
  final String submittedBy;
  final String submittedAtIso;

  /// 'pending' | 'approved' | 'rejected'.
  final String status;
  final String reviewNote;

  /// See [scholarshipCategories]; '' on older saves.
  final String category;
  final String roundId;

  /// Who sent it (to tell them the result).
  final String submittedById;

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
    this.category = '',
    this.roundId = '',
    this.submittedById = '',
  });

  /// "Học sinh giỏi cấp xã / phường · môn Toán".
  String get title => titleIn();

  String titleIn([AppLocalizations? l10n]) =>
      scholarshipTitle(category, achievement, l10n);

  ScholarshipSubmission withStatus(String s, String note) => copyWith(status: s, reviewNote: note);

  ScholarshipSubmission copyWith({
    String? achievement,
    String? category,
    String? photoPath,
    bool clearPhoto = false,
    String? status,
    String? reviewNote,
    String? submittedAtIso,
    String? roundId,
  }) =>
      ScholarshipSubmission(
        id: id,
        studentName: studentName,
        personId: personId,
        achievement: achievement ?? this.achievement,
        schoolYear: schoolYear,
        photoPath: clearPhoto ? null : (photoPath ?? this.photoPath),
        submittedBy: submittedBy,
        submittedAtIso: submittedAtIso ?? this.submittedAtIso,
        status: status ?? this.status,
        reviewNote: reviewNote ?? this.reviewNote,
        category: category ?? this.category,
        roundId: roundId ?? this.roundId,
        submittedById: submittedById,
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
        'category': category,
        'roundId': roundId,
        'submittedById': submittedById,
      };

  factory ScholarshipSubmission.fromJson(Map<String, dynamic> j) =>
      ScholarshipSubmission(
        id: j['id'] as String,
        studentName: j['studentName'] as String? ?? '',
        personId: j['personId'] as String? ?? '',
        achievement: j['achievement'] as String? ?? '',
        schoolYear: normalizeSchoolYear(j['schoolYear'] as String? ?? ''),
        photoPath: j['photoPath'] as String?,
        submittedBy: j['submittedBy'] as String? ?? '',
        submittedAtIso: j['submittedAtIso'] as String? ?? '',
        status: j['status'] as String? ?? 'pending',
        reviewNote: j['reviewNote'] as String? ?? '',
        category: j['category'] as String? ?? '',
        roundId: j['roundId'] as String? ?? '',
        submittedById: j['submittedById'] as String? ?? '',
      );
}

/// Kinds of papers whose expiry is reminded (DEC-014).
const expiringDocTypes = [
  'Hộ chiếu', // l10n-ignore: saved value
  'CCCD',
  'Bằng lái', // l10n-ignore: saved value
  'Bảo hiểm', // l10n-ignore: saved value
  'Hợp đồng thuê nhà', // l10n-ignore: saved value
];

/// Reminder points before a paper expires, in days.
const docExpiryRemindDays = [90, 30];

/// Giá trị "uống lúc" của thuốc, lưu bằng chữ tiếng Việt nên giữ nguyên.
const kMealTimings = ['Trước ăn', 'Sau ăn', 'Trước ngủ', 'Bất kỳ']; // l10n-ignore: saved value

/// Chữ hiển thị cho giá trị "uống lúc" đã lưu; giá trị lạ trả về nguyên văn.
String mealTimingLabel(String value, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (value) {
    'Trước ăn' => t.careMealBefore, // l10n-ignore: saved value
    'Sau ăn' => t.careMealAfter, // l10n-ignore: saved value
    'Trước ngủ' || 'Trước khi ngủ' => t.careMealBedtime, // l10n-ignore: saved value
    'Bất kỳ' => t.careMealAnytime, // l10n-ignore: saved value
    _ => value,
  };
}
