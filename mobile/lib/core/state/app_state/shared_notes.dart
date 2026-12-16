part of '../app_state.dart';

/// Sổ ghi chú chung: lọc theo không gian, thêm, sửa, ghim, xoá.
extension FamilyHubSharedNotes on FamilyHubState {
  List<SharedNote> get sharedNotes => List.unmodifiable(_sharedNotes);

  List<SharedNote> notesForSpace([AppSpace? space]) {
    final target = space ?? _activeSpace;
    final filtered = _sharedNotes
        .where((n) => ownerCodeToSpace(n.spaceOwner) == target)
        .toList();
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
    final targetSpace =
        spaceOwner == null ? _activeSpace : ownerCodeToSpace(spaceOwner);
    if (!canEditSharedNotes(targetSpace)) return;
    if (title.trim().isEmpty ||
        (content.trim().isEmpty && wifiSsid.trim().isEmpty)) return;
    _sharedNotes.insert(
      0,
      SharedNote(
        id: _newUniqueId('note', _sharedNotes.map((n) => n.id)),
        title: title.trim(),
        content: content.trim(),
        updatedBy: actingDisplayName,
        spaceOwner: spaceToOwnerCode(targetSpace),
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
    if (idx == -1) return;
    if (updated.title.trim().isEmpty ||
        (updated.content.trim().isEmpty && updated.wifiSsid.trim().isEmpty)) {
      return;
    }
    final oldSpace = ownerCodeToSpace(_sharedNotes[idx].spaceOwner);
    final newSpace = ownerCodeToSpace(updated.spaceOwner);
    if (!canEditSharedNotes(oldSpace) || !canEditSharedNotes(newSpace)) return;
    _sharedNotes[idx] = updated.copyWith(
      title: updated.title.trim(),
      content: updated.content.trim(),
      wifiSsid: updated.wifiSsid.trim(),
      spaceOwner: spaceToOwnerCode(newSpace),
      updatedBy: actingDisplayName,
      updatedAtIso: hubNow().toIso8601String(),
    );
    _commit();
  }

  void togglePinNote(String id) {
    final idx = _sharedNotes.indexWhere((n) => n.id == id);
    if (idx == -1) return;
    if (!canEditSharedNotes(ownerCodeToSpace(_sharedNotes[idx].spaceOwner))) {
      return;
    }
    _sharedNotes[idx] =
        _sharedNotes[idx].copyWith(pinned: !_sharedNotes[idx].pinned);
    _commit();
  }

  void removeSharedNote(String id) {
    final idx = _sharedNotes.indexWhere((n) => n.id == id);
    if (idx == -1) return;
    if (!canEditSharedNotes(ownerCodeToSpace(_sharedNotes[idx].spaceOwner))) {
      return;
    }
    _sharedNotes.removeAt(idx);
    _commit();
  }
}
