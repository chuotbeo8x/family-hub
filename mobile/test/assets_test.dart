import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';

// Phương tiện (petrol and electric) and Gia dụng.
void main() {
  VehicleRecord ev({int rent = 0, String warranty = ''}) => VehicleRecord(
        id: 'veh_ev',
        name: 'VinFast Evo',
        plate: '29MĐ1-123.45',
        driver: '',
        odometerKm: 4800,
        inspectionDue: '',
        insuranceDue: '',
        kind: 'emoto',
        batteryRent: rent,
        batteryRentDay: 10,
        batteryWarrantyUntil: warranty,
      );

  test('services come due by km or by months, whichever first', () {
    final s = FamilyHubState();
    s.addVehicle(ev());
    final now = DateTime(2026, 11, 29);
    // Battery check every 5.000 km or 6 months.
    s.addMaintenance(vehicleId: 'veh_ev', kind: 'Kiểm tra pin và hệ thống điện', km: 1000,
        at: DateTime(2026, 5, 1));
    final n = s.nextServices('veh_ev', now: now).first;
    expect(n.log.nextKm, 6000);
    expect(n.log.nextDate, '01/11/2026');
    expect(n.daysLeft, lessThan(0)); // the date came first
    expect(FamilyHubState.serviceDueText(n.log, n.kmLeft, n.daysLeft), contains('quá hạn'));
  });

  test('electric: no oil change, rent reminded and paid into Thu chi', () {
    final s = FamilyHubState();
    s.addVehicle(ev(rent: 350000));
    final k = s.vehicleById('veh_ev')!.kindInfo;
    expect(k.services.keys, isNot(contains('Thay dầu')));
    final now = DateTime(2026, 11, 8);
    final due = s.vehicleDeadlines(now: now).where((d) => d.assetId == 'veh_ev');
    expect(due.map((d) => d.what), contains('Tiền thuê pin'));
    final before = s.expenses.length;
    s.payBatteryRent('veh_ev', now: now);
    expect(s.expenses.length, before + 1);
    expect(s.expenses.first.category, vehicleExpenseCategory);
    expect(s.batteryRentDue(s.vehicleById('veh_ev')!, now: now), DateTime(2026, 12, 10));
    expect(s.vehicleCostThisYear('veh_ev', now: now), 350000);
  });

  test('owned battery: warranty reminded; rented battery: not', () {
    final s = FamilyHubState();
    final now = DateTime(2026, 11, 29);
    s.addVehicle(ev(warranty: '20/12/2026'));
    expect(s.vehicleDeadlines(now: now).any((d) => d.what == 'Bảo hành pin'), isTrue);
    s.updateVehicle(ev(rent: 300000, warranty: '20/12/2026'));
    expect(s.vehicleDeadlines(now: now).any((d) => d.what == 'Bảo hành pin'), isFalse);
  });

  test('car dates: inspection, road fee, insurance; inspection logged', () {
    final s = FamilyHubState.sample();
    final now = DateTime(2026, 11, 29);
    // Seed Mazda: inspection 16/12/2026.
    expect(
        s.vehicleDeadlines(now: now).any((d) => d.assetId == 'veh_1' && d.what == 'Đăng kiểm'), isTrue);
    s.recordInspection('veh_1', nextDue: DateTime(2027, 12, 16), cost: 340000, toFinance: true);
    expect(s.vehicleById('veh_1')!.inspectionDue, '16/12/2027');
    expect(
        s.vehicleDeadlines(now: now).any((d) => d.assetId == 'veh_1' && d.what == 'Đăng kiểm'), isFalse);
    expect(s.maintenanceFor('veh_1').first.kind, 'Đăng kiểm');
    // Motorbikes never ask for inspection.
    expect(s.vehicleDeadlines(now: now).any((d) => d.assetId == 'veh_2' && d.what == 'Đăng kiểm'), isFalse);
  });

  test('older saves: "Không bắt buộc" becomes a motorbike with no date', () {
    final v = VehicleRecord.fromJson({
      'id': 'x', 'name': 'Wave', 'plate': '29A', 'driver': '', 'odometerKm': 100,
      'inspectionDue': 'Không bắt buộc', 'insuranceDue': '',
    });
    expect(v.kind, 'moto');
    expect(v.inspectionDue, '');
  });

  test('appliances: warranty soon, care due, repairs and cost', () {
    final s = FamilyHubState();
    final now = DateTime(2026, 11, 29);
    s.saveAppliance(const HomeAppliance(
      id: 'ap_x',
      name: 'Máy lọc nước',
      boughtDate: '01/05/2026',
      warrantyUntil: '20/12/2026',
      careEveryMonths: 6,
      careTask: 'Thay lõi lọc',
    ));
    final due = s.applianceDeadlines(now: now).where((d) => d.assetId == 'ap_x').map((d) => d.what);
    expect(due, containsAll(['Hết bảo hành', 'Thay lõi lọc']));
    s.addApplianceRepair(applianceId: 'ap_x', issue: 'Thay lõi lọc', cost: 450000, isCare: true,
        at: DateTime(2026, 11, 29));
    expect(s.applianceById('ap_x')!.lastCareDate, '29/11/2026');
    expect(s.nextCareDate(s.applianceById('ap_x')!), DateTime(2027, 5, 29));
    s.addApplianceRepair(applianceId: 'ap_x', issue: 'Rò nước', cost: 200000, toFinance: true);
    expect(s.applianceCostTotal('ap_x'), 650000);
    final back = FamilyHubState()..importBackupJson(s.exportBackupJson());
    expect(back.repairsFor('ap_x').length, 2);
    expect(back.applianceById('ap_x')!.careTask, 'Thay lõi lọc');
  });

  test('M-06: removeApplianceRepair nối lại prevValue khi xoá bản ghi giữa', () {
    final s = FamilyHubState();
    s.saveAppliance(const HomeAppliance(
      id: 'ap_chain',
      name: 'Máy lạnh',
      boughtDate: '01/01/2026',
      careEveryMonths: 3,
      careTask: 'Vệ sinh',
    ));
    final r1 = s.addApplianceRepair(
      applianceId: 'ap_chain',
      issue: 'Vệ sinh 1',
      isCare: true,
      at: DateTime(2026, 2, 1),
    )!;
    final r2 = s.addApplianceRepair(
      applianceId: 'ap_chain',
      issue: 'Vệ sinh 2',
      isCare: true,
      at: DateTime(2026, 5, 1),
    )!;
    final r3 = s.addApplianceRepair(
      applianceId: 'ap_chain',
      issue: 'Vệ sinh 3',
      isCare: true,
      at: DateTime(2026, 8, 1),
    )!;
    expect(s.applianceById('ap_chain')!.lastCareDate, '01/08/2026');

    // Xoá bản ghi giữa (r2) rồi xoá tiếp bản ghi mới nhất (r3) -> phải lùi về r1 (01/02/2026).
    s.removeApplianceRepair(r2.id);
    expect(s.applianceById('ap_chain')!.lastCareDate, '01/08/2026');
    s.removeApplianceRepair(r3.id);
    expect(s.applianceById('ap_chain')!.lastCareDate, '01/02/2026');
    s.removeApplianceRepair(r1.id);
    expect(s.applianceById('ap_chain')!.lastCareDate, '');
  });
}
