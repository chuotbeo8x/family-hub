part of '../app_state.dart';

/// Két giấy tờ: đọc, thêm, sửa, xoá giấy tờ, nhật ký truy cập và nhắc hạn trên máy.
extension FamilyHubVault on FamilyHubState {
  List<VaultDocument> get vaultDocs => List.unmodifiable(_vaultDocs);

  List<VaultDocument> vaultDocsForSpace([AppSpace? space]) {
    final code = spaceToOwnerCode(space ?? activeSpace);
    return _vaultDocs.where((d) => d.spaceOwner == code).toList();
  }

  List<VaultDocument> get visibleVaultDocs => vaultDocsForSpace(activeSpace);

  List<VaultAuditEntry> get vaultAuditLogs =>
      List.unmodifiable(_vaultAuditLogs);
  EmergencyBreakGlassGrant get emergencyGrant => _emergencyGrant;

  void logVaultAudit(String action) {
    final now = hubNow();
    final ts =
        '${formatDdMm(now)} ${formatHhMm(now.hour, now.minute)}';
    _vaultAuditLogs.insert(0, VaultAuditEntry(timestamp: ts, action: action));
    if (_vaultAuditLogs.length > 30) {
      _vaultAuditLogs.removeLast();
    }
    _commit();
  }

  bool _hasFutureVaultReminder(VaultDocument doc, [DateTime? now]) {
    final exp = parseDdMmYyyy(doc.expiryDate);
    if (exp == null) return false;
    final t = now ?? hubNow();
    for (final days in FamilyHubState._vaultRemindDays) {
      final at = DateTime(exp.year, exp.month, exp.day - days, 8, 0);
      if (at.isAfter(t)) return true;
    }
    return false;
  }

  Future<void> _cancelVaultDocReminders(String docId) async {
    for (final days in FamilyHubState._vaultRemindDays) {
      try {
        await alarmService.cancelReminder(FamilyHubState._vaultAlarmId(docId, days));
      } catch (_) {}
    }
  }

  Future<void> _scheduleVaultDocReminders(VaultDocument doc) async {
    if (isExploreMode) return;
    await _cancelVaultDocReminders(doc.id);
    if (!_appSettings.notifyBillsAndVehicles) return;
    final exp = parseDdMmYyyy(doc.expiryDate);
    if (exp == null) return;
    final now = hubNow();
    final payload = FamilyHubState._vaultReminderPayload(doc.id);
    for (final days in FamilyHubState._vaultRemindDays) {
      final at = DateTime(exp.year, exp.month, exp.day - days, 8, 0);
      if (!at.isAfter(now)) continue;
      try {
        await alarmService.scheduleOneShotReminder(
          id: FamilyHubState._vaultAlarmId(doc.id, days),
          title: days == 0
              ? appL10n.vaultReminderDueToday
              : appL10n.vaultReminderTitle,
          body: appL10n.vaultReminderBody,
          time: at,
          payload: payload,
        );
      } catch (_) {}
    }
  }

  void addVaultDocument(VaultDocument doc) {
    if (!canEditVault(ownerCodeToSpace(doc.spaceOwner))) return;
    final withId = doc.id.trim().isEmpty
        ? VaultDocument.fromJson({
            ...doc.toJson(),
            'id': _newUniqueId('vdoc', _vaultDocs.map((d) => d.id)),
          })
        : doc;
    final normalized = withId.updatedAtIso.isEmpty
        ? withId.copyWith(updatedAtIso: hubNow().toUtc().toIso8601String())
        : withId;
    _vaultDocs.insert(0, normalized);
    if (!isExploreMode &&
        _appSettings.notifyBillsAndVehicles &&
        _hasFutureVaultReminder(normalized)) {
      unawaited(requestNotificationPermissionIfNeeded());
    }
    unawaited(_scheduleVaultDocReminders(normalized));
    logVaultAudit(appL10n.vaultAuditAdd(normalized.title));
    if (!isExploreMode) {
      final cb = onVaultDocumentUpserted;
      if (cb != null) {
        unawaited(cb(normalized).catchError((Object _) {}));
      }
    }
  }

  void updateVaultDocument(VaultDocument updated) {
    final idx = _vaultDocs.indexWhere((d) => d.id == updated.id);
    if (idx == -1) return;
    final previous = _vaultDocs[idx];
    if (!canEditVault(ownerCodeToSpace(previous.spaceOwner)) ||
        !canEditVault(ownerCodeToSpace(updated.spaceOwner))) {
      return;
    }
    final nextIso = (updated.updatedAtIso.isEmpty ||
            updated.updatedAtIso == previous.updatedAtIso)
        ? hubNow().toUtc().toIso8601String()
        : updated.updatedAtIso;
    final normalized = updated.copyWith(updatedAtIso: nextIso);
    _vaultDocs[idx] = normalized;
    if (!isExploreMode &&
        _appSettings.notifyBillsAndVehicles &&
        _hasFutureVaultReminder(normalized)) {
      unawaited(requestNotificationPermissionIfNeeded());
    }
    unawaited(_scheduleVaultDocReminders(normalized));
    logVaultAudit(appL10n.vaultAuditUpdate(normalized.title));
    if (!isExploreMode) {
      final cb = onVaultDocumentUpserted;
      if (cb != null) {
        unawaited(cb(normalized).catchError((Object _) {}));
      }
    }
  }

  Future<void> removeVaultDocument(String id) async {
    final idx = _vaultDocs.indexWhere((d) => d.id == id);
    if (idx == -1) return;
    if (!canEditVault(ownerCodeToSpace(_vaultDocs[idx].spaceOwner))) return;
    final removed = _vaultDocs.removeAt(idx);
    if (!isExploreMode) {
      await _cancelVaultDocReminders(removed.id);
    }
    await cryptoService.deleteStoredFile(removed.encryptedFilePath);
    for (final pth in removed.pagePaths) {
      await cryptoService.deleteStoredFile(pth);
    }
    logVaultAudit(appL10n.vaultAuditDelete(removed.title));
    if (!isExploreMode) {
      final cb = onVaultDocumentDeleted;
      if (cb != null) {
        try {
          await cb(removed.id);
        } catch (_) {}
      }
    }
  }

  /// Áp một giấy tờ Két từ luồng đồng bộ riêng theo tài khoản (`users/{uid}/vault*`)
  /// mà không kích hoạt callback đẩy ngược hay phát `localChanges`.
  void upsertVaultDocumentFromSync(VaultDocument doc) {
    final idx = _vaultDocs.indexWhere((d) => d.id == doc.id);
    if (idx == -1) {
      _vaultDocs.insert(0, doc);
    } else {
      _vaultDocs[idx] = doc;
    }
    if (!isExploreMode) {
      unawaited(_scheduleVaultDocReminders(doc));
    }
    _changedWithoutSync();
  }

  /// Cập nhật tham chiếu tệp v2 sau khi re-encrypt hoặc nạp lại mà không ghi đè cloud.
  void updateVaultDocumentLocalRefsOnly(VaultDocument updated) {
    final idx = _vaultDocs.indexWhere((d) => d.id == updated.id);
    if (idx == -1) return;
    _vaultDocs[idx] = updated;
    _changedWithoutSync();
  }

  /// Xoá giấy tờ Két nhận lệnh xoá (`deleted: true`) từ máy khác, kèm huỷ nhắc hạn và tệp `.enc` cục bộ.
  Future<void> removeVaultDocumentFromSync(String id) async {
    final idx = _vaultDocs.indexWhere((d) => d.id == id);
    if (idx == -1) return;
    final removed = _vaultDocs.removeAt(idx);
    if (!isExploreMode) {
      await _cancelVaultDocReminders(removed.id);
    }
    try {
      await cryptoService.deleteStoredFile(removed.encryptedFilePath);
    } catch (_) {}
    for (final pth in removed.pagePaths) {
      try {
        await cryptoService.deleteStoredFile(pth);
      } catch (_) {}
    }
    _changedWithoutSync();
  }
}
