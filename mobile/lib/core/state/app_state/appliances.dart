part of '../app_state.dart';

/// Đồ dùng: danh sách, sửa chữa, ngày chăm sóc, hạn bảo hành.
extension FamilyHubAppliances on FamilyHubState {
  // --- Gia dụng & thợ
  List<HomeAppliance> get appliances => List.unmodifiable(_appliances);
  HomeAppliance? applianceById(String id) =>
      _appliances.where((a) => a.id == id).firstOrNull;

  void saveAppliance(HomeAppliance a) {
    if (!canEditAssets(AppSpace.family)) return;
    final next = a.id.isEmpty
        ? HomeAppliance.fromJson({
            ...a.toJson(),
            'id': _newUniqueId('ap', _appliances.map((x) => x.id)),
          })
        : a;
    final i = _appliances.indexWhere((x) => x.id == next.id);
    if (i == -1) {
      _appliances.add(next);
    } else {
      _appliances[i] = next;
    }
    _commit();
  }

  void removeAppliance(String id) {
    if (!canEditAssets(AppSpace.family)) return;
    _appliances.removeWhere((a) => a.id == id);
    _applianceRepairs.removeWhere((r) => r.applianceId == id);
    _commit();
  }

  /// Newest first.
  List<ApplianceRepair> repairsFor(String applianceId) =>
      _applianceRepairs.where((r) => r.applianceId == applianceId).toList()
        ..sort((a, b) => (parseDdMmYyyy(b.date) ?? DateTime(2000))
            .compareTo(parseDdMmYyyy(a.date) ?? DateTime(2000)));

  ApplianceRepair? addApplianceRepair({
    required String applianceId,
    required String issue,
    String repairer = '',
    int cost = 0,
    String note = '',
    DateTime? at,
    bool isCare = false,
    bool toFinance = false,
  }) {
    final a = applianceById(applianceId);
    if (a == null || !canEditAssets(AppSpace.family)) return null;
    final day = at ?? hubNow();
    final exp = (toFinance && cost > 0 && canEditFinance(AppSpace.family))
        ? _assetExpense(
            isCare
                ? appL10n.applianceCareExpense(issue, a.name)
                : appL10n.applianceRepairExpense(issue, a.name),
            cost,
            AppSpace.family,
            'Hóa đơn', // l10n-ignore: saved category
            at: day)
        : null;
    final r = ApplianceRepair(
      id: _newUniqueId('rp', _applianceRepairs.map((x) => x.id)),
      applianceId: applianceId,
      date: formatDdMmYyyy(day),
      issue: issue,
      repairer: repairer,
      cost: cost,
      note: note,
      isCare: isCare,
      expenseId: exp?.id,
      prevValue: a.lastCareDate,
    );
    _applianceRepairs.add(r);
    if (isCare) {
      // A care written late (older date) does not move the date back.
      final last = parseDdMmYyyy(a.lastCareDate);
      final d = parseDdMmYyyy(r.date);
      if (last == null || (d != null && d.isAfter(last))) {
        final i = _appliances.indexWhere((x) => x.id == applianceId);
        if (i != -1) {
          _appliances[i] = a.copyWith(lastCareDate: r.date);
        }
      }
    }
    _commit();
    return r;
  }

  /// Deletes a repair or care and its Thu chi entry; a care puts the
  /// appliance's last care date back to the one before it.
  void removeApplianceRepair(String id) {
    if (!canEditAssets(AppSpace.family)) return;
    final r = _applianceRepairs.where((x) => x.id == id).firstOrNull;
    if (r == null) return;
    if (r.expenseId != null && !canEditFinance(AppSpace.family)) return;
    _applianceRepairs.remove(r);
    if (r.expenseId != null) _expenses.removeWhere((e) => e.id == r.expenseId);
    if (r.isCare) {
      for (var k = 0; k < _applianceRepairs.length; k++) {
        final o = _applianceRepairs[k];
        if (o.applianceId == r.applianceId &&
            o.isCare &&
            o.prevValue == r.date) {
          _applianceRepairs[k] = ApplianceRepair(
            id: o.id,
            applianceId: o.applianceId,
            date: o.date,
            issue: o.issue,
            repairer: o.repairer,
            cost: o.cost,
            note: o.note,
            isCare: o.isCare,
            expenseId: o.expenseId,
            prevValue: r.prevValue,
          );
        }
      }
    }
    final i = _appliances.indexWhere((x) => x.id == r.applianceId);
    if (r.isCare && i != -1 && _appliances[i].lastCareDate == r.date) {
      DateTime? best = parseDdMmYyyy(r.prevValue);
      var bestText = r.prevValue;
      for (final o in _applianceRepairs
          .where((x) => x.applianceId == r.applianceId && x.isCare)) {
        final d = parseDdMmYyyy(o.date);
        if (d != null && (best == null || d.isAfter(best))) {
          best = d;
          bestText = o.date;
        }
      }
      _appliances[i] = _appliances[i].copyWith(lastCareDate: bestText);
    }
    _commit();
  }

  /// When the periodic care is next due (from the last one, else the
  /// purchase date); null when the appliance has none.
  DateTime? nextCareDate(HomeAppliance a) {
    if (a.careEveryMonths <= 0) return null;
    final base = parseDdMmYyyy(a.lastCareDate) ?? parseDdMmYyyy(a.boughtDate);
    if (base == null) return null;
    return FamilyHubState.addMonths(base, a.careEveryMonths);
  }

  int applianceCostTotal(String applianceId) =>
      repairsFor(applianceId).fold(0, (a, r) => a + r.cost);

  /// Warranty ending soon and periodic care coming due (or overdue).
  List<AssetDeadline> applianceDeadlines({DateTime? now, int withinDays = 30}) {
    final today = dateOnly(now ?? hubNow());
    final out = <AssetDeadline>[];
    for (final a in _appliances) {
      final w = parseDdMmYyyy(a.warrantyUntil);
      if (w != null) {
        final left = daysBetween(today, w);
        if (left >= 0 && left <= withinDays) {
          out.add(AssetDeadline(
              assetId: a.id,
              assetName: a.name,
              space: AppSpace.family,
              kind: 'warranty',
              what: appL10n.applianceWarrantyEnded,
              date: w,
              daysLeft: left,
              isVehicle: false));
        }
      }
      final c = nextCareDate(a);
      if (c != null) {
        final left = daysBetween(today, c);
        if (left <= 7) {
          out.add(AssetDeadline(
              assetId: a.id,
              assetName: a.name,
              space: AppSpace.family,
              kind: 'care',
              what: a.careTask.isEmpty ? appL10n.applianceDefaultCare : a.careTask,
              date: c,
              daysLeft: left,
              isVehicle: false));
        }
      }
    }
    out.sort((a, b) => a.daysLeft.compareTo(b.daysLeft));
    return out;
  }
}
