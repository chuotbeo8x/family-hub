part of '../app_state.dart';

/// Chăm sóc xe: bảo dưỡng, đăng kiểm, thuê pin, số km, chi phí trong năm.
extension FamilyHubVehicleCare on FamilyHubState {
  // --- Bảo dưỡng xe
  VehicleRecord? vehicleById(String id) =>
      _vehicles.where((v) => v.id == id).firstOrNull;

  /// Newest first (by date, km, then insertion order).
  List<MaintenanceLog> maintenanceFor(String vehicleId) {
    final list =
        _maintenanceLogs.where((m) => m.vehicleId == vehicleId).toList()
          ..sort((a, b) {
            final da = parseDdMmYyyy(a.date) ?? DateTime(2000);
            final db = parseDdMmYyyy(b.date) ?? DateTime(2000);
            final c = db.compareTo(da);
            if (c != 0) return c;
            final k = b.km.compareTo(a.km);
            if (k != 0) return k;
            return _maintenanceLogs
                .indexOf(b)
                .compareTo(_maintenanceLogs.indexOf(a));
          });
    return list;
  }

  /// Next service of each kind for a vehicle (latest log of that kind): due
  /// at a km reading or a date, whichever comes first. [kmLeft] is huge when
  /// the service has no km mark; [daysLeft] is null when it has no date.
  List<({MaintenanceLog log, int kmLeft, int? daysLeft})> nextServices(
      String vehicleId,
      {DateTime? now}) {
    final v = vehicleById(vehicleId);
    if (v == null) return const [];
    final today = dateOnly(now ?? hubNow());
    final seen = <String>{};
    final out = <({MaintenanceLog log, int kmLeft, int? daysLeft})>[];
    for (final m in maintenanceFor(vehicleId)) {
      if (!m.isService || !seen.add(m.kind)) continue;
      final nd = parseDdMmYyyy(m.nextDate);
      if (m.nextKm <= 0 && nd == null) continue;
      out.add((
        log: m,
        kmLeft: m.nextKm > 0 ? m.nextKm - v.odometerKm : 1 << 30,
        daysLeft: nd == null ? null : daysBetween(today, nd),
      ));
    }
    int urgency(({MaintenanceLog log, int kmLeft, int? daysLeft}) n) => [
          n.kmLeft ~/ 30,
          n.daysLeft ?? (1 << 30)
        ].reduce((a, b) => a < b ? a : b);
    out.sort((a, b) => urgency(a).compareTo(urgency(b)));
    return out;
  }

  bool _serviceSoon(({MaintenanceLog log, int kmLeft, int? daysLeft}) n) =>
      n.kmLeft <= maintenanceSoonKm ||
      (n.daysLeft != null && n.daysLeft! <= maintenanceSoonDays);

  List<({VehicleRecord vehicle, MaintenanceLog log, int kmLeft, int? daysLeft})>
      get servicesDue {
    final out = <({
      VehicleRecord vehicle,
      MaintenanceLog log,
      int kmLeft,
      int? daysLeft
    })>[];
    for (final v in _vehicles) {
      for (final n in nextServices(v.id)) {
        if (_serviceSoon(n)) {
          out.add(
              (vehicle: v, log: n.log, kmLeft: n.kmLeft, daysLeft: n.daysLeft));
        }
      }
    }
    return out;
  }

  /// Date the battery rent is due this month (or next, once paid).
  DateTime? batteryRentDue(VehicleRecord v, {DateTime? now}) {
    if (!v.rentsBattery) return null;
    final today = dateOnly(now ?? hubNow());
    final key = '${today.year}-${today.month.toString().padLeft(2, '0')}';
    final day = v.batteryRentDay.clamp(1, 28);
    final thisMonth = DateTime(today.year, today.month, day);
    return v.batteryRentPaidMonth.compareTo(key) >= 0
        ? FamilyHubState.addMonths(thisMonth, 1)
        : thisMonth;
  }

  bool isBatteryRentPaidForMonth(VehicleRecord v, {DateTime? now}) {
    if (!v.rentsBattery) return false;
    final today = dateOnly(now ?? hubNow());
    final key = '${today.year}-${today.month.toString().padLeft(2, '0')}';
    return v.batteryRentPaidMonth.compareTo(key) >= 0;
  }

  bool canPayBatteryRent(VehicleRecord v, {DateTime? now}) =>
      v.rentsBattery &&
      canEditFinance(v.spaceOwner) &&
      !isBatteryRentPaidForMonth(v, now: now);

  /// Dates coming up for vehicles: inspection, insurance, road fee, battery
  /// warranty (owned) and battery rent. [withinDays] ahead, plus overdue.
  List<AssetDeadline> vehicleDeadlines(
      {DateTime? now, int withinDays = 30, AppSpace? space}) {
    final today = dateOnly(now ?? hubNow());
    final out = <AssetDeadline>[];
    for (final v in _vehicles) {
      if (space != null && v.spaceOwner != space) continue;
      void add(String kind, String what, DateTime? d,
          {int window = 30, bool keepPast = true}) {
        if (d == null) return;
        final left = daysBetween(today, d);
        if (left > window || (!keepPast && left < 0)) return;
        out.add(AssetDeadline(
          assetId: v.id,
          assetName: v.name,
          space: v.spaceOwner,
          kind: kind,
          what: what,
          date: d,
          daysLeft: left,
          isVehicle: true,
        ));
      }

      final k = v.kindInfo;
      if (k.isCar) {
        add('inspection', appL10n.vehicleInspection,
            parseDdMmYyyy(v.inspectionDue), window: withinDays);
        add('roadFee', appL10n.vehicleRoadFee, parseDdMmYyyy(v.roadFeeDue),
            window: withinDays);
      }
      add('insurance', appL10n.vehicleInsurance,
          parseDdMmYyyy(v.insuranceDue), window: withinDays);
      if (k.electric && !v.rentsBattery) {
        add('batteryWarranty', appL10n.vehicleBatteryWarranty,
            parseDdMmYyyy(v.batteryWarrantyUntil),
            window: withinDays, keepPast: false);
      }
      add('batteryRent', appL10n.vehicleBatteryRentDue,
          batteryRentDue(v, now: today), window: 5);
    }
    out.sort((a, b) => a.daysLeft.compareTo(b.daysLeft));
    return out;
  }

  ExpenseRecord _assetExpense(
      String title, int cost, AppSpace space, String category,
      {DateTime? at}) {
    final targetSpace = space == AppSpace.clan ? AppSpace.family : space;
    final e = ExpenseRecord(
      id: _newUniqueId('exp', _expenses.map((e) => e.id)),
      title: title,
      amount: cost,
      category: category,
      isShared: targetSpace == AppSpace.family,
      date: FamilyHubState.expenseDateStamp(at ?? hubNow()),
      familyId: targetSpace == AppSpace.family ? 'fam-100' : null,
      spaceOwner: targetSpace,
    );
    _expenses.insert(0, e);
    return e;
  }

  MaintenanceLog _insertMaintenance(
    VehicleRecord v, {
    required String kind,
    required int km,
    int? nextKm,
    String? nextDate,
    int cost = 0,
    String note = '',
    DateTime? at,
    bool toFinance = false,
    String prevValue = '',
  }) {
    final day = at ?? hubNow();
    final exp = (toFinance && cost > 0 && canEditFinance(v.spaceOwner))
        ? _assetExpense(
            '$kind: ${v.name}', cost, v.spaceOwner, vehicleExpenseCategory,
            at: day)
        : null;
    final gap = v.kindInfo.services[kind] ??
        (maintenanceKinds[kind] == null
            ? null
            : (km: maintenanceKinds[kind]!, months: 0));
    final log = MaintenanceLog(
      id: _newUniqueId('mt', _maintenanceLogs.map((m) => m.id)),
      vehicleId: v.id,
      kind: kind,
      km: km,
      nextKm:
          nextKm ?? ((gap == null || gap.km == 0 || km <= 0) ? 0 : km + gap.km),
      nextDate: nextDate ??
          ((gap == null || gap.months == 0)
              ? ''
              : formatDdMmYyyy(FamilyHubState.addMonths(day, gap.months))),
      date: formatDdMmYyyy(day),
      cost: cost,
      note: note,
      expenseId: exp?.id,
      prevValue: prevValue,
    );
    _maintenanceLogs.add(log);
    final i = _vehicles.indexWhere((x) => x.id == v.id);
    if (i != -1 && km > _vehicles[i].odometerKm) {
      _vehicles[i] = _vehicles[i].copyWith(odometerKm: km);
    }
    return log;
  }

  /// Logs a service (or a repair, charging…); the vehicle's ODO follows
  /// when the reading is higher. The next one is set from the vehicle
  /// kind's interval (km and months) unless given. [toFinance] also puts
  /// the cost in Thu chi under "Xe cộ".
  MaintenanceLog? addMaintenance({
    required String vehicleId,
    required String kind,
    required int km,
    int? nextKm,
    String? nextDate,
    int cost = 0,
    String note = '',
    DateTime? at,
    bool toFinance = false,
    String prevValue = '',
  }) {
    final v = vehicleById(vehicleId);
    if (v == null || !canEditAssets(v.spaceOwner)) return null;
    final log = _insertMaintenance(
      v,
      kind: kind,
      km: km,
      nextKm: nextKm,
      nextDate: nextDate,
      cost: cost,
      note: note,
      at: at,
      toFinance: toFinance,
      prevValue: prevValue,
    );
    _commit();
    return log;
  }

  /// Logs an inspection (đăng kiểm) and sets the next due date.
  void recordInspection(String vehicleId,
      {required DateTime nextDue,
      int cost = 0,
      bool toFinance = false,
      DateTime? at}) {
    final v = vehicleById(vehicleId);
    if (v == null || !canEditAssets(v.spaceOwner)) return;
    _insertMaintenance(
      v,
      kind: 'Đăng kiểm', // l10n-ignore: saved value, shown through its label
      km: v.odometerKm,
      nextKm: 0,
      nextDate: '',
      cost: cost,
      at: at,
      note: appL10n.vehicleInspectionNewDue(formatDdMmYyyy(nextDue)),
      toFinance: toFinance,
      prevValue: v.inspectionDue.isEmpty ? '-' : v.inspectionDue,
    );
    final i = _vehicles.indexWhere((x) => x.id == vehicleId);
    if (i != -1) {
      _vehicles[i] = _vehicles[i].copyWith(
          inspectionDue: formatDdMmYyyy(nextDue), inspectionBooked: false);
    }
    _commit();
  }

  /// Marks the battery rent paid for the month it is due (this month, or
  /// next month once this one is paid); returns that month as "m/yyyy".
  String? payBatteryRent(String vehicleId,
      {bool toFinance = true, DateTime? now}) {
    final v = vehicleById(vehicleId);
    if (v == null || !canPayBatteryRent(v, now: now)) return null;
    final due = batteryRentDue(v, now: now)!;
    _insertMaintenance(
      v,
      kind: 'Thuê pin', // l10n-ignore: saved value, shown through its label
      km: v.odometerKm,
      nextKm: 0,
      nextDate: '',
      cost: v.batteryRent,
      at: now,
      note: appL10n.financeMonthYear('${due.month}', due.year),
      toFinance: toFinance,
      prevValue: v.batteryRentPaidMonth.isEmpty ? '-' : v.batteryRentPaidMonth,
    );
    final i = _vehicles.indexWhere((x) => x.id == vehicleId);
    if (i != -1) {
      _vehicles[i] = _vehicles[i].copyWith(
          batteryRentPaidMonth:
              '${due.year}-${due.month.toString().padLeft(2, '0')}');
    }
    _commit();
    return '${due.month}/${due.year}';
  }

  /// Everything logged for the vehicle this year (services, inspection,
  /// charging, rent, repairs).
  int vehicleCostThisYear(String vehicleId, {DateTime? now}) {
    final y = (now ?? hubNow()).year;
    return _maintenanceLogs
        .where(
            (m) => m.vehicleId == vehicleId && parseDdMmYyyy(m.date)?.year == y)
        .fold(0, (a, m) => a + m.cost);
  }

  /// Deletes a log and what it wrote: its Thu chi entry and, for the
  /// latest inspection or battery rent, the due date / paid month it set.
  void removeMaintenance(String id) {
    final m = _maintenanceLogs.where((x) => x.id == id).firstOrNull;
    if (m == null) return;
    final vehicle = vehicleById(m.vehicleId);
    final targetSpace = vehicle?.spaceOwner ?? _activeSpace;
    if (!canEditAssets(targetSpace)) return;
    if (m.expenseId != null && !canEditFinance(targetSpace)) return;

    final sameKind =
        maintenanceFor(m.vehicleId).where((x) => x.kind == m.kind).toList();
    final pos = sameKind.indexWhere((x) => x.id == m.id);
    if (pos > 0 &&
        (m.kind == 'Đăng kiểm' || m.kind == 'Thuê pin') && // l10n-ignore: saved value
        m.prevValue.isNotEmpty) {
      final newer = sameKind[pos - 1];
      final newerIdx = _maintenanceLogs.indexWhere((x) => x.id == newer.id);
      if (newerIdx != -1) {
        _maintenanceLogs[newerIdx] = MaintenanceLog(
          id: newer.id,
          vehicleId: newer.vehicleId,
          kind: newer.kind,
          km: newer.km,
          nextKm: newer.nextKm,
          date: newer.date,
          cost: newer.cost,
          note: newer.note,
          nextDate: newer.nextDate,
          expenseId: newer.expenseId,
          prevValue: m.prevValue,
        );
      }
    }

    _maintenanceLogs.remove(m);
    if (m.expenseId != null) _expenses.removeWhere((e) => e.id == m.expenseId);
    final i = _vehicles.indexWhere((v) => v.id == m.vehicleId);
    if (i != -1 && pos == 0 && m.prevValue.isNotEmpty) {
      if (m.kind == 'Đăng kiểm') { // l10n-ignore: saved value
        _vehicles[i] = _vehicles[i]
            .copyWith(inspectionDue: m.prevValue == '-' ? '' : m.prevValue);
      } else if (m.kind == 'Thuê pin') { // l10n-ignore: saved value
        _vehicles[i] = _vehicles[i].copyWith(
            batteryRentPaidMonth: m.prevValue == '-' ? '' : m.prevValue);
      }
    }
    _commit();
  }

  /// Highest km written in the vehicle's log (0 when none).
  int maxLoggedKm(String vehicleId) => _maintenanceLogs
      .where((m) => m.vehicleId == vehicleId)
      .fold(0, (a, m) => m.km > a ? m.km : a);

  /// A reason to double-check a km reading before saving it, or null:
  /// lower than one already logged, or far above the dashboard ODO
  /// (usually an extra zero).
  String? odometerCheck(String vehicleId, int km) {
    final v = vehicleById(vehicleId);
    if (v == null || km <= 0) return null;
    final logged = maxLoggedKm(vehicleId);
    if (km < logged) {
      return appL10n.vehicleOdoBelowLog(FamilyHubState.formatKm(logged), FamilyHubState.formatKm(km));
    }
    if (v.odometerKm > 0 && km > v.odometerKm + 20000) {
      return appL10n.vehicleOdoJump(
          FamilyHubState.formatKm(v.odometerKm), FamilyHubState.formatKm(km - v.odometerKm));
    }
    return null;
  }

  /// Updates the ODO only (e.g. read off the dashboard).
  void setOdometer(String vehicleId, int km) {
    final i = _vehicles.indexWhere((v) => v.id == vehicleId);
    if (i == -1 || km < 0 || !canEditAssets(_vehicles[i].spaceOwner)) return;
    _vehicles[i] = _vehicles[i].copyWith(odometerKm: km);
    _commit();
  }

  /// Records the battery health read off the car or the service.
  void setBatteryHealth(String vehicleId, int percent, {DateTime? at}) {
    final i = _vehicles.indexWhere((v) => v.id == vehicleId);
    if (i == -1 || !canEditAssets(_vehicles[i].spaceOwner)) return;
    _vehicles[i] = _vehicles[i].copyWith(
        batteryHealth: percent.clamp(0, 100),
        batteryCheckedDate: formatDdMmYyyy(at ?? hubNow()));
    _commit();
  }
}
