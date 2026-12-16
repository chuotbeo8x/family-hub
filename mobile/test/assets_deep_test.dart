import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';

// Xe & Gia dụng: xoá nhật ký thì xoá luôn khoản Thu chi và trả lại hạn cũ,
// số km bất thường được hỏi lại, biển số không trùng, hạn quá lên
// "Cần làm ngay", nhắc năm sau không bị coi là đã đọc.
String dmy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

VehicleRecord car({String id = 'v1', String insp = '', String ins = '', int odo = 30000}) =>
    VehicleRecord(
        id: id, name: 'Xe thử', plate: '30A-123.45', driver: '', odometerKm: odo,
        inspectionDue: insp, insuranceDue: ins);

void main() {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);

  test('deleting a log removes its Thu chi entry; inspection due goes back', () {
    final s = FamilyHubState();
    final old = dmy(today.add(const Duration(days: 10)));
    s.addVehicle(car(insp: old));
    final n0 = s.expenses.length;
    s.addMaintenance(vehicleId: 'v1', kind: 'Thay dầu', km: 30500, cost: 500000, toFinance: true);
    expect(s.expenses.length, n0 + 1);
    final log = s.maintenanceFor('v1').first;
    s.removeMaintenance(log.id);
    expect(s.expenses.length, n0);

    final next = today.add(const Duration(days: 730));
    s.recordInspection('v1', nextDue: next, cost: 340000, toFinance: true);
    expect(s.vehicleById('v1')!.inspectionDue, dmy(next));
    s.removeMaintenance(s.maintenanceFor('v1').firstWhere((m) => m.kind == 'Đăng kiểm').id);
    expect(s.vehicleById('v1')!.inspectionDue, old);
    expect(s.expenses.length, n0);
  });

  test('battery rent: delete puts the paid month back', () {
    final s = FamilyHubState();
    s.addVehicle(const VehicleRecord(
        id: 'e1', name: 'VF', plate: '30K-1', driver: '', odometerKm: 1000,
        inspectionDue: '', insuranceDue: '', kind: 'ecar', batteryRent: 1800000, batteryRentDay: 5));
    final month = s.payBatteryRent('e1', toFinance: false, now: today);
    expect(month, isNotNull);
    expect(s.vehicleById('e1')!.batteryRentPaidMonth, isNotEmpty);
    s.removeMaintenance(s.maintenanceFor('e1').first.id);
    expect(s.vehicleById('e1')!.batteryRentPaidMonth, '');
  });

  test('odometer check, duplicate plate, removing a vehicle clears its log', () {
    final s = FamilyHubState();
    s.addVehicle(car(odo: 30000));
    s.addMaintenance(vehicleId: 'v1', kind: 'Thay dầu', km: 31000);
    expect(s.odometerCheck('v1', 31500), isNull);
    expect(s.odometerCheck('v1', 3100), isNotNull); // lower than logged
    expect(s.odometerCheck('v1', 310000), isNotNull); // extra zero
    expect(s.vehicleWithPlate('30a 12345'), isNotNull);
    expect(s.vehicleWithPlate('30a 12345', exceptId: 'v1'), isNull);
    s.removeVehicle('v1');
    expect(s.maintenanceFor('v1'), isEmpty);
  });

  test('overdue inspection is urgent; reminder id changes with the date', () {
    final s = FamilyHubState();
    s.addVehicle(car(id: 'v9', insp: dmy(today.subtract(const Duration(days: 3)))));
    expect(s.urgentNow().where((u) => u.kind == 'asset' && u.id == 'v9'), isNotEmpty);
    final ids = s.computeInboxNotifications().map((n) => n.id).where((i) => i.startsWith('live_asset_v9_')).toList();
    expect(ids.single, contains(dmy(today.subtract(const Duration(days: 3)))));
  });

  test('appliance care: older entry keeps the date; delete restores and removes Thu chi', () {
    final s = FamilyHubState();
    s.saveAppliance(const HomeAppliance(
        id: 'a1', name: 'Máy lọc nước', careEveryMonths: 6, careTask: 'Thay lõi', lastCareDate: '01/01/2026'));
    final n0 = s.expenses.length;
    final r = s.addApplianceRepair(
        applianceId: 'a1', issue: 'Thay lõi', isCare: true, at: today, cost: 400000, toFinance: true)!;
    expect(s.applianceById('a1')!.lastCareDate, dmy(today));
    expect(s.expenses.length, n0 + 1);
    s.addApplianceRepair(applianceId: 'a1', issue: 'Thay lõi', isCare: true, at: DateTime(2025, 6, 1));
    expect(s.applianceById('a1')!.lastCareDate, dmy(today));
    s.removeApplianceRepair(r.id);
    expect(s.applianceById('a1')!.lastCareDate, '01/01/2026');
    expect(s.expenses.length, n0);
  });
}
