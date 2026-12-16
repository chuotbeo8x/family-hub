part of '../app_state.dart';

/// Tiêm chủng: danh sách mũi tiêm, thêm, sửa, xoá, đánh dấu đã tiêm.
extension FamilyHubVaccines on FamilyHubState {
  List<VaccineShot> get vaccines => List.unmodifiable(_vaccines);
  List<VaccineShot> vaccinesForSpace([AppSpace? space]) {
    final target = space ?? _activeSpace;
    return _vaccines.where((v) => v.spaceOwner == target).toList();
  }

  void addVaccine(VaccineShot shot) {
    if (!canEditHealth(shot.spaceOwner)) return;
    final next = shot.id.trim().isEmpty
        ? VaccineShot.fromJson({
            ...shot.toJson(),
            'id': _newUniqueId('vac', _vaccines.map((v) => v.id)),
          })
        : shot;
    _vaccines.insert(0, next);
    _commit();
  }

  void updateVaccine(VaccineShot updated) {
    final idx = _vaccines.indexWhere((v) => v.id == updated.id);
    if (idx == -1) return;
    final current = _vaccines[idx];
    if (!canEditHealth(current.spaceOwner) ||
        !canEditHealth(updated.spaceOwner)) {
      return;
    }
    if (!current.completed &&
        updated.completed &&
        isVaccineLockedUntilDueDate(updated.copyWith(completed: false))) {
      return;
    }
    _vaccines[idx] = updated;
    _commit();
  }

  void removeVaccine(String id) {
    final idx = _vaccines.indexWhere((v) => v.id == id);
    if (idx == -1) return;
    if (!canEditHealth(_vaccines[idx].spaceOwner)) return;
    _vaccines.removeAt(idx);
    _commit();
  }

  bool isVaccineLockedUntilDueDate(VaccineShot shot, {DateTime? now}) {
    if (shot.completed) return false;
    final due = parseDdMmYyyy(shot.scheduledDate);
    if (due == null) return false;
    return dateOnly(due).isAfter(dateOnly(now ?? hubNow()));
  }

  bool canToggleVaccine(VaccineShot shot, {DateTime? now}) =>
      canEditHealth(shot.spaceOwner) &&
      !isVaccineLockedUntilDueDate(shot, now: now);

  void toggleVaccine(String id, {DateTime? now}) {
    final idx = _vaccines.indexWhere((v) => v.id == id);
    if (idx != -1) {
      if (!canToggleVaccine(_vaccines[idx], now: now)) return;
      _vaccines[idx] =
          _vaccines[idx].copyWith(completed: !_vaccines[idx].completed);
      _commit();
    }
  }
}
