part of '../app_state.dart';

/// Đồ dùng: danh sách, sửa chữa, ngày chăm sóc, hạn bảo hành.
extension FamilyHubAppliances on FamilyHubState {
  // --- Gia dụng & thợ
  List<HomeAppliance> get appliances => List.unmodifiable(_appliances);
  HomeAppliance? applianceById(String id) =>
      _appliances.where((a) => a.id == id).firstOrNull;

  void saveAppliance(HomeAppliance a) {
    final i = _appliances.indexWhere((x) => x.id == a.id);
    if (i == -1) {
      _appliances.add(a);
    } else {
      _appliances[i] = a;
    }
    _commit();
  }

  void removeAppliance(String id) {
    _appliances.removeWhere((a) => a.id == id);
    _applianceRepairs.removeWhere((r) => r.applianceId == id);
    _commit();
  }

  /// Newest first.
  List<ApplianceRepair> repairsFor(String applianceId) =>
      _applianceRepairs.where((r) => r.applianceId == applianceId).toList()
        ..sort((a, b) => (FamilyHubState.parseDdMmYyyy(b.date) ?? DateTime(2000))
            .compareTo(FamilyHubState.parseDdMmYyyy(a.date) ?? DateTime(2000)));

  ApplianceRepair addApplianceRepair({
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
    final exp = (toFinance && cost > 0 && a != null)
        ? _assetExpense(
            isCare
                ? appL10n.applianceCareExpense(issue, a.name)
                : appL10n.applianceRepairExpense(issue, a.name),
            cost,
            AppSpace.family,
            'Hóa đơn') // l10n-ignore: saved category
        : null;
    final r = ApplianceRepair(
      id: 'rp_${hubNow().microsecondsSinceEpoch}',
      applianceId: applianceId,
      date: FamilyHubState.formatDdMmYyyy(at ?? hubNow()),
      issue: issue,
      repairer: repairer,
      cost: cost,
      note: note,
      isCare: isCare,
      expenseId: exp?.id,
      prevValue: a?.lastCareDate ?? '',
    );
    _applianceRepairs.add(r);
    if (isCare && a != null) {
      // A care written late (older date) does not move the date back.
      final last = FamilyHubState.parseDdMmYyyy(a.lastCareDate);
      final d = FamilyHubState.parseDdMmYyyy(r.date);
      if (last == null || (d != null && d.isAfter(last))) {
        final i = _appliances.indexWhere((x) => x.id == applianceId);
        _appliances[i] = a.copyWith(lastCareDate: r.date);
      }
    }
    _commit();
    return r;
  }

  /// Deletes a repair or care and its Thu chi entry; a care puts the
  /// appliance's last care date back to the one before it.
  void removeApplianceRepair(String id) {
    final r = _applianceRepairs.where((x) => x.id == id).firstOrNull;
    if (r == null) return;
    _applianceRepairs.remove(r);
    if (r.expenseId != null) _expenses.removeWhere((e) => e.id == r.expenseId);
    final i = _appliances.indexWhere((x) => x.id == r.applianceId);
    if (r.isCare && i != -1 && _appliances[i].lastCareDate == r.date) {
      DateTime? best = FamilyHubState.parseDdMmYyyy(r.prevValue);
      var bestText = r.prevValue;
      for (final o in _applianceRepairs
          .where((x) => x.applianceId == r.applianceId && x.isCare)) {
        final d = FamilyHubState.parseDdMmYyyy(o.date);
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
    final base = FamilyHubState.parseDdMmYyyy(a.lastCareDate) ?? FamilyHubState.parseDdMmYyyy(a.boughtDate);
    if (base == null) return null;
    return FamilyHubState.addMonths(base, a.careEveryMonths);
  }

  int applianceCostTotal(String applianceId) =>
      repairsFor(applianceId).fold(0, (a, r) => a + r.cost);

  /// Warranty ending soon and periodic care coming due (or overdue).
  List<AssetDeadline> applianceDeadlines({DateTime? now, int withinDays = 30}) {
    final today = FamilyHubState._dateOnly(now ?? hubNow());
    final out = <AssetDeadline>[];
    for (final a in _appliances) {
      final w = FamilyHubState.parseDdMmYyyy(a.warrantyUntil);
      if (w != null) {
        final left = FamilyHubState._calendarDayDiff(today, w);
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
        final left = FamilyHubState._calendarDayDiff(today, c);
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
