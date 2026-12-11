part of '../app_state.dart';

/// Sổ ghi chú chung: lọc theo không gian, thêm, sửa, ghim, xoá.
extension FamilyHubSharedNotes on FamilyHubState {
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
}
