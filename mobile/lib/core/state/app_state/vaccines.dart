part of '../app_state.dart';

/// Tiêm chủng: danh sách mũi tiêm, thêm, sửa, xoá, đánh dấu đã tiêm.
extension FamilyHubVaccines on FamilyHubState {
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
      if (!canEditHealth(_vaccines[idx].spaceOwner)) return;
      _vaccines[idx] =
          _vaccines[idx].copyWith(completed: !_vaccines[idx].completed);
      _commit();
    }
  }
}
