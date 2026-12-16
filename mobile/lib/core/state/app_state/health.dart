part of '../app_state.dart';

/// Sức khoẻ: khám bệnh, tái khám, kho thuốc, chỉ số sức khoẻ, chế độ ăn.
extension FamilyHubHealth on FamilyHubState {
  // --- Sổ khám bệnh
  /// Vaccines due within 3 days or late (not given), follow-up visits
  /// within 3 days.
  List<({String id, AppSpace space, String title, String body, String date})>
      upcomingHealth({DateTime? now, int days = 3}) {
    final t = now ?? hubNow();
    final today = dateOnly(t);
    final out = <({
      String id,
      AppSpace space,
      String title,
      String body,
      String date
    })>[];
    String when(int left) => left < 0
        ? appL10n.healthDueOverdue(-left)
        : (left == 0
            ? appL10n.healthDueToday
            : appL10n.healthDueInDays(left));
    for (final v in _vaccines) {
      final d = parseDdMmYyyy(v.scheduledDate);
      if (v.completed || d == null) continue;
      final left = daysBetween(today, d);
      if (left > days || left < -30) continue;
      out.add((
        id: 'vac_${v.id}',
        space: v.spaceOwner,
        title: appL10n.healthVaccineReminder(v.name, v.memberName, when(left)),
        body: [v.scheduledDate, if (v.clinicNote.isNotEmpty) v.clinicNote]
            .join(' · '),
        date: v.scheduledDate,
      ));
    }
    for (final v in _medicalVisits) {
      final d = parseDdMmYyyy(v.nextVisit);
      if (d == null) continue;
      final left = daysBetween(today, d);
      if (left > days || left < 0) continue;
      out.add((
        id: 'revisit_${v.id}',
        space: AppSpace.family,
        title: appL10n.healthRevisitReminder(v.personName, when(left)),
        body: [
          v.nextVisit,
          if (v.place.isNotEmpty) v.place,
          if (v.diagnosis.isNotEmpty) v.diagnosis
        ].join(' · '),
        date: v.nextVisit,
      ));
    }
    return out;
  }

  List<MedicalVisit> get medicalVisits {
    final list = [..._medicalVisits];
    list.sort((a, b) => (parseDdMmYyyy(b.date) ?? DateTime(2000))
        .compareTo(parseDdMmYyyy(a.date) ?? DateTime(2000)));
    return list;
  }

  List<MedicalVisit> medicalVisitsFor(String personId) =>
      medicalVisits.where((v) => v.personId == personId).toList();

  /// Saves a visit; [toFinance] writes its cost to Thu chi ("Y tế") once.
  void saveMedicalVisit(MedicalVisit v, {bool toFinance = false}) {
    if (!canEditHealth(AppSpace.family)) return;
    final i = _medicalVisits.indexWhere((x) => x.id == v.id);
    final costAdded =
        v.cost > 0 && (i == -1 || _medicalVisits[i].cost != v.cost);
    if (i == -1) {
      _medicalVisits.add(v);
    } else {
      _medicalVisits[i] = v;
    }
    if (toFinance && costAdded && canEditFinance(AppSpace.family)) {
      final expId = 'exp_visit_${v.id}';
      final title = v.diagnosis.isNotEmpty
          ? appL10n.healthVisitExpenseWith(v.personName, v.diagnosis)
          : appL10n.healthVisitExpense(v.personName);
      final expIdx = _expenses.indexWhere((e) => e.id == expId);
      if (expIdx != -1) {
        _expenses[expIdx] = _expenses[expIdx].copyWith(
          title: title,
          amount: v.cost,
          date: v.date,
        );
      } else {
        addExpense(ExpenseRecord(
          id: expId,
          title: title,
          amount: v.cost,
          category: 'Y tế', // l10n-ignore: saved value
          isShared: true,
          date: v.date,
          spaceOwner: AppSpace.family,
        ));
      }
    }
    _commit();
  }

  /// "Đưa … đi tái khám" as a task on the follow-up day.
  HouseholdTask? addRevisitTask(MedicalVisit v,
      {List<String> assigneeIds = const [], String assignee = ''}) {
    if (!canEditHealth(AppSpace.family) || !canAddTaskIn(AppSpace.family)) {
      return null;
    }
    if (parseDdMmYyyy(v.nextVisit) == null) return null;
    final t = HouseholdTask(
      id: _newUniqueId('task_revisit_${v.id}', _tasks.map((t) => t.id)),
      title: v.place.isNotEmpty
          ? appL10n.healthRevisitTaskAt(v.personName, v.place)
          : appL10n.healthRevisitTask(v.personName),
      assignee: assignee.isEmpty ? 'Chưa giao' : assignee, // l10n-ignore: saved value
      assigneeIds: assigneeIds,
      dueDate: v.nextVisit,
      category: 'Việc nhà', // l10n-ignore: saved value
      note: v.diagnosis.isEmpty
          ? appL10n.healthRevisitTaskNote
          : appL10n.healthRevisitTaskNoteWith(v.diagnosis),
      spaceOwner: AppSpace.family,
    );
    addTask(t);
    return t;
  }

  /// Adds the childhood shots for a child born on [birth]. Shots before
  /// today are marked given when [pastGiven].
  int addVaccineSeries({
    required String memberName,
    List<String> memberIds = const [],
    required DateTime birth,
    bool pastGiven = true,
    DateTime? now,
  }) {
    if (!canEditHealth(AppSpace.family)) return 0;
    final t = now ?? hubNow();
    final today = dateOnly(t);
    var n = 0;
    final stamp = hubNow().microsecondsSinceEpoch;
    for (final v in childVaccineSchedule) {
      final d = clampedMonthDay(birth.year + (birth.month - 1 + v.months) ~/ 12,
          (birth.month - 1 + v.months) % 12 + 1, birth.day);
      final exists = _vaccines.any((x) =>
          x.name == v.name &&
          (x.memberIds.any(memberIds.contains) || x.memberName == memberName));
      if (exists) continue;
      _vaccines.add(VaccineShot(
        id: 'vac_${stamp}_$n',
        memberName: memberName,
        memberIds: memberIds,
        name: v.name,
        scheduledDate:
            formatDdMmYyyy(d),
        completed: pastGiven && d.isBefore(today),
        spaceOwner: AppSpace.family,
      ));
      n++;
    }
    if (n > 0) _commit();
    return n;
  }

  void removeMedicalVisit(String id) {
    if (!canEditHealth(AppSpace.family)) return;
    _medicalVisits.removeWhere((v) => v.id == id);
    _commit();
  }

  // --- Tồn thuốc
  /// The count of the medicine [alarmId] belongs to (kept on one of its
  /// doses).
  MedicineStock? medicineStockFor(int alarmId) {
    final dose = _medicineDoses.where((d) => d.alarmId == alarmId).firstOrNull;
    if (dose == null) {
      return _medicineStocks.where((st) => st.alarmId == alarmId).firstOrNull;
    }
    return medicineStockForGroup(dose.groupKey);
  }

  MedicineStock? medicineStockForGroup(String groupKey) {
    final ids = _medicineDoses
        .where((d) => d.groupKey == groupKey)
        .map((d) => d.alarmId)
        .toSet();
    return _medicineStocks.where((st) => ids.contains(st.alarmId)).firstOrNull;
  }

  /// Pills a day by the schedule (all times, weekdays averaged).
  double medPerDay(String groupKey) {
    var sum = 0.0;
    for (final d in _medicineDoses.where((d) => d.groupKey == groupKey)) {
      sum +=
          d.pillsPerDose * (d.repeatDays.isEmpty ? 1 : d.repeatDays.length / 7);
    }
    return sum;
  }

  /// Pills left: ticked doses come off at once; days nobody ticked still
  /// count by the schedule, so the warning is never late.
  int medPillsNow(String groupKey, [DateTime? now]) {
    final st = medicineStockForGroup(groupKey);
    if (st == null) return 0;
    final t = now ?? hubNow();
    final countedAt = DateTime.tryParse(st.countedAtIso);
    final planned = st.pillsLeft - st.pillsNow(t);
    final ticked = _medTakes
        .where((m) {
          if (m.groupKey != groupKey) return false;
          final mt = DateTime.tryParse(m.atIso);
          if (mt != null && countedAt != null) {
            return !mt.isBefore(countedAt) && !mt.isAfter(t);
          }
          return m.atIso.compareTo(st.countedAtIso) >= 0;
        })
        .fold<double>(0, (a, m) => a + m.pills);
    final used = ticked > planned ? ticked.round() : planned;
    final left = st.pillsLeft - used;
    return left < 0 ? 0 : left;
  }

  int medDaysLeft(String groupKey, [DateTime? now]) {
    final st = medicineStockForGroup(groupKey);
    if (st == null) return 999;
    final per = st.perDay > 0 ? st.perDay : medPerDay(groupKey);
    if (per <= 0) return 999;
    return (medPillsNow(groupKey, now) / per).floor();
  }

  /// Counts the pills of the medicine [alarmId] belongs to. [perDay] <= 0
  /// takes it from the schedule.
  void setMedicineStock(int alarmId, int pills, double perDay, {DateTime? at}) {
    final dose = _medicineDoses.where((d) => d.alarmId == alarmId).firstOrNull;
    final targetSpace = dose?.spaceOwner ??
        (_activeSpace == AppSpace.clan ? AppSpace.family : _activeSpace);
    if (!canEditHealth(targetSpace)) return;
    final group = dose?.groupKey;
    final ids = group == null
        ? {alarmId}
        : _medicineDoses
            .where((d) => d.groupKey == group)
            .map((d) => d.alarmId)
            .toSet();
    _medicineStocks.removeWhere((x) => ids.contains(x.alarmId));
    final per = perDay > 0 ? perDay : (group == null ? 0.0 : medPerDay(group));
    if (pills > 0 && per > 0) {
      _medicineStocks.add(MedicineStock(
        alarmId: alarmId,
        pillsLeft: pills,
        perDay: per,
        countedAtIso: (at ?? hubNow()).toIso8601String(),
      ));
    }
    _commit();
  }

  /// Medicines lasting [medicineLowDays] days or fewer (one per medicine).
  List<({MedicineDose dose, int daysLeft})> lowMedicines(
      [DateTime? now, AppSpace? space]) {
    final at = now ?? hubNow();
    final today = dateOnly(at);
    final out = <({MedicineDose dose, int daysLeft})>[];
    for (final g in medicineGroups(space)) {
      final end = parseDdMmYyyy(g.first.endDate);
      if (end != null && end.isBefore(today)) continue;
      if (medicineStockForGroup(g.first.groupKey) == null) continue;
      final left = medDaysLeft(g.first.groupKey, at);
      if (left <= medicineLowDays) out.add((dose: g.first, daysLeft: left));
    }
    out.sort((a, b) => a.daysLeft.compareTo(b.daysLeft));
    return out;
  }

  // --- Chỉ số sức khoẻ
  List<VitalReading> vitalsFor(String personId, {String? kind}) {
    final list = _vitals
        .where(
            (v) => v.personId == personId && (kind == null || v.kind == kind))
        .toList()
      ..sort((a, b) => b.atIso.compareTo(a.atIso));
    return list;
  }

  /// People with readings, newest first.
  List<({String personId, String personName})> get vitalPeople {
    final seen = <String>{};
    final out = <({String personId, String personName})>[];
    for (final v in [..._vitals]..sort((a, b) => b.atIso.compareTo(a.atIso))) {
      if (seen.add(v.personId))
        out.add((personId: v.personId, personName: v.personName));
    }
    return out;
  }

  String? warningFor(VitalReading r) {
    final same = vitalsFor(r.personId, kind: r.kind);
    final i = same.indexWhere((x) => x.id == r.id);
    final prev = i >= 0 && i + 1 < same.length ? same[i + 1] : null;
    return vitalWarning(r, previous: prev);
  }

  /// Latest reading of each kind that is out of range, within 3 days.
  List<({VitalReading reading, String warning})> vitalAlerts([DateTime? now]) {
    final at = now ?? hubNow();
    final out = <({VitalReading reading, String warning})>[];
    for (final p in vitalPeople) {
      for (final kind in vitalKinds) {
        final list = vitalsFor(p.personId, kind: kind);
        if (list.isEmpty) continue;
        final r = list.first;
        if (daysBetween(r.at, at) > 3) continue;
        final w = warningFor(r);
        if (w != null) out.add((reading: r, warning: w));
      }
    }
    return out;
  }

  /// Records a reading; an out-of-range one is announced to the family.
  VitalReading? addVital({
    required String personId,
    required String personName,
    required String kind,
    required double value,
    double? value2,
    String note = '',
    DateTime? at,
  }) {
    if (!canEditHealth(AppSpace.family)) return null;
    final r = VitalReading(
      id: _newUniqueId(
        'vt_${hubNow().microsecondsSinceEpoch}',
        _vitals.map((v) => v.id),
      ),
      personId: personId,
      personName: personName,
      kind: kind,
      value: value,
      value2: value2,
      atIso: (at ?? hubNow()).toIso8601String(),
      note: note,
    );
    _vitals.add(r);
    final w = warningFor(r);
    if (w != null) {
      _familyMessages.insert(
        0,
        FamilyMessage(
          id: 'fmsg_vital_${r.id}',
          senderPersonId: actorPersonIdFor(AppSpace.family),
          senderName: actingDisplayName,
          content: appL10n.vitalFamilyAlert(
              w, personName, vitalKindLabel(kind).toLowerCase(), r.display),
          createdAtIso: r.atIso,
          timeLabel: appL10n.sosIncomingJustNow,
          channel: MessageChannelType.familyChat,
        ),
      );
    }
    _commit();
    return r;
  }

  void removeVital(String id) {
    if (!canEditHealth(AppSpace.family)) return;
    _vitals.removeWhere((v) => v.id == id);
    _commit();
  }

  // --- Kiêng ăn / dị ứng
  Map<String, List<String>> get dietTags => {
        for (final e in _dietTags.entries) e.key: List.unmodifiable(e.value),
      };

  void setDietTags(String personId, List<String> tags) {
    if (!canEditHealth(AppSpace.family)) return;
    final clean = [
      for (final t in tags)
        if (t.trim().isNotEmpty) t.trim()
    ];
    if (clean.isEmpty) {
      _dietTags.remove(personId);
    } else {
      _dietTags[personId] = clean;
    }
    _commit();
  }
}
