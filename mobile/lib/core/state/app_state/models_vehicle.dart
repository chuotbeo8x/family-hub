part of '../app_state.dart';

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
      spaceOwner: parseAppSpace(j['spaceOwner'], AppSpace.family),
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
