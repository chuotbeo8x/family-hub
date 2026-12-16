part of '../app_state.dart';

/// Xe: danh sách xe, thêm, sửa, xoá, đánh dấu đã hẹn đăng kiểm.
extension FamilyHubVehicles on FamilyHubState {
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
    if (!canEditAssets(v.spaceOwner)) return;
    final next = v.id.isEmpty
        ? VehicleRecord.fromJson({
            ...v.toJson(),
            'id': _newUniqueId('veh', _vehicles.map((x) => x.id)),
          })
        : v;
    _vehicles.insert(0, next);
    _commit();
  }

  void updateVehicle(VehicleRecord updated) {
    final idx = _vehicles.indexWhere((v) => v.id == updated.id);
    if (idx == -1) return;
    if (!canEditAssets(_vehicles[idx].spaceOwner) ||
        !canEditAssets(updated.spaceOwner)) {
      return;
    }
    _vehicles[idx] = updated;
    _commit();
  }

  /// Removes the vehicle and its log. What was already written in Thu chi
  /// stays: that money was spent.
  void removeVehicle(String id) {
    final idx = _vehicles.indexWhere((v) => v.id == id);
    if (idx == -1 || !canEditAssets(_vehicles[idx].spaceOwner)) return;
    _vehicles.removeAt(idx);
    _maintenanceLogs.removeWhere((m) => m.vehicleId == id);
    _commit();
  }

  void toggleInspectionBooked(String id) {
    final idx = _vehicles.indexWhere((v) => v.id == id);
    if (idx == -1 || !canEditAssets(_vehicles[idx].spaceOwner)) return;
    _vehicles[idx] = _vehicles[idx].copyWith(
      inspectionBooked: !_vehicles[idx].inspectionBooked,
    );
    _commit();
  }
}
