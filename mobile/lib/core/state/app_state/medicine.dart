part of '../app_state.dart';

/// Thuốc: lịch uống, đánh dấu đã uống, báo thức trên máy.
extension FamilyHubMedicine on FamilyHubState {
  List<MedicineDose> get medicineDoses => List.unmodifiable(_medicineDoses);
  List<MedicineDose> medicinesForSpace([AppSpace? space]) {
    final target = space ?? _activeSpace;
    return _medicineDoses.where((d) => d.spaceOwner == target).toList();
  }

  Future<void> _scheduleInitialAlarms() async {
    if (isExploreMode || !_appSettings.notifyMedicine) return;
    for (final dose in List<MedicineDose>.from(_medicineDoses)) {
      if (dose.alarmEnabled) await _rescheduleDose(dose);
    }
  }
  List<MedTake> get medTakes => List.unmodifiable(_medTakes);

  /// Doses due on [day] (inside their course, on their weekday), by time.
  List<MedicineDose> dosesOn(DateTime day, {AppSpace? space}) => _medicineDoses
      .where((d) => (space == null || d.spaceOwner == space) && d.activeOn(day))
      .toList()
    ..sort((a, b) => a.minuteOfDay.compareTo(b.minuteOfDay));

  List<MedicineDose> dosesToday({AppSpace? space, DateTime? now}) =>
      dosesOn(now ?? hubNow(), space: space);

  /// Latest [MedTake] log for [d] on [on]'s calendar day, if any.
  MedTake? doseTakeOn(MedicineDose d, [DateTime? on]) {
    final key = MedicineDose.dayKey(on ?? hubNow());
    for (var i = _medTakes.length - 1; i >= 0; i--) {
      final m = _medTakes[i];
      if (m.alarmId == d.alarmId && m.day == key) return m;
    }
    return null;
  }

  /// Whether [d] is taken on [on], using `_medTakes` as the single source of
  /// truth so cross-device ticks and unticks converge cleanly.
  bool isDoseTakenOn(MedicineDose d, [DateTime? on]) =>
      doseTakeOn(d, on ?? hubNow()) != null;

  String? doseTakenAtLabelOn(MedicineDose d, [DateTime? on]) {
    final t = on ?? hubNow();
    final take = doseTakeOn(d, t);
    if (take == null) return null;
    final parsed = DateTime.tryParse(take.atIso);
    if (parsed != null) return formatHhMm(parsed.hour, parsed.minute);
    return d.takenOnDay(t) ? d.takenAtLabel : null;
  }

  String doseTakenByOn(MedicineDose d, [DateTime? on]) {
    final t = on ?? hubNow();
    final take = doseTakeOn(d, t);
    if (take == null) return '';
    if (take.byName.isNotEmpty) return take.byName;
    return d.takenOnDay(t) ? d.takenBy : '';
  }

  void _backfillMedTakesFromLegacyDoses([DateTime? now]) {
    final t = now ?? hubNow();
    for (final d in _medicineDoses) {
      final day = d.takenOn.isNotEmpty
          ? d.takenOn
          : (d.takenOnDay(t) ? MedicineDose.dayKey(t) : '');
      if (day.isEmpty ||
          _medTakes.any((m) => m.alarmId == d.alarmId && m.day == day)) {
        continue;
      }
      var at = t;
      final parts = day.split('-');
      if (parts.length == 3) {
        final y = int.tryParse(parts[0]);
        final m = int.tryParse(parts[1]);
        final da = int.tryParse(parts[2]);
        if (y != null && m != null && da != null) {
          var hh = 0;
          var mm = 0;
          final lbl = d.takenAtLabel ?? '';
          final hm = lbl.split(':');
          if (hm.length == 2) {
            hh = int.tryParse(hm[0]) ?? 0;
            mm = int.tryParse(hm[1]) ?? 0;
          }
          at = DateTime(y, m, da, hh, mm);
        }
      }
      _medTakes.add(MedTake(
        alarmId: d.alarmId,
        groupKey: d.groupKey,
        day: day,
        atIso: at.toIso8601String(),
        byName: d.takenBy,
        pills: d.pillsPerDose,
      ));
    }
  }

  void _reconcileMedicineDosesWithTakes([DateTime? now]) {
    final t = now ?? hubNow();
    final todayKey = MedicineDose.dayKey(t);
    for (var i = 0; i < _medicineDoses.length; i++) {
      final d = _medicineDoses[i];
      final take = doseTakeOn(d, t);
      if (take != null) {
        final parsed = DateTime.tryParse(take.atIso);
        final label = parsed != null
            ? formatHhMm(parsed.hour, parsed.minute)
            : (d.takenOn == todayKey ? d.takenAtLabel : null);
        final by = take.byName.isNotEmpty
            ? take.byName
            : (d.takenOn == todayKey ? d.takenBy : '');
        if (d.takenOn != todayKey ||
            d.takenAtLabel != label ||
            d.takenBy != by) {
          _medicineDoses[i] = d.copyWith(
            takenOn: todayKey,
            takenAtLabel: label,
            clearTakenAt: label == null,
            takenBy: by,
          );
        }
      } else if (d.takenOnDay(t)) {
        _medicineDoses[i] = d.copyWith(
          takenOn: '',
          clearTakenAt: true,
          takenBy: '',
        );
      }
    }
  }

  /// Due today, an hour past their time and not ticked.
  List<MedicineDose> missedDoses({DateTime? now, AppSpace? space}) {
    final t = now ?? hubNow();
    final minute = t.hour * 60 + t.minute;
    return dosesOn(t, space: space)
        .where((d) =>
            !isDoseTakenOn(d, t) && minute >= d.minuteOfDay + FamilyHubState.medMissedAfterMinutes)
        .toList();
  }

  /// Ticks of a medicine (all its times) in the last [days] days.
  List<MedTake> medLogFor(String groupKey, {int days = 7, DateTime? now}) {
    final t = now ?? hubNow();
    final from = MedicineDose.dayKey(DateTime(t.year, t.month, t.day - (days - 1)));
    return _medTakes
        .where((m) => m.groupKey == groupKey && m.day.compareTo(from) >= 0)
        .toList()
      ..sort((a, b) => b.atIso.compareTo(a.atIso));
  }

  /// Doses of a medicine due over the last [days] days, and how many were
  /// ticked ("6/7 lần").
  ({int due, int taken}) medAdherence(String groupKey,
      {int days = 7, DateTime? now}) {
    final t = now ?? hubNow();
    final doses = _medicineDoses.where((d) => d.groupKey == groupKey).toList();
    var due = 0, taken = 0;
    for (var i = 0; i < days; i++) {
      final day = DateTime(t.year, t.month, t.day - i);
      final key = MedicineDose.dayKey(day);
      for (final d in doses) {
        if (!d.activeOn(day)) continue;
        if (i == 0 && t.hour * 60 + t.minute < d.minuteOfDay)
          continue; // not yet
        due++;
        if (_medTakes.any((m) => m.alarmId == d.alarmId && m.day == key))
          taken++;
      }
    }
    return (due: due, taken: taken);
  }

  /// One entry per medicine: its doses (one per time), first dose as the
  /// face of the group.
  List<List<MedicineDose>> medicineGroups([AppSpace? space]) {
    final map = <String, List<MedicineDose>>{};
    for (final d in _medicineDoses) {
      if (space != null && d.spaceOwner != space) continue;
      map.putIfAbsent(d.groupKey, () => []).add(d);
    }
    return [
      for (final g in map.values)
        g..sort((a, b) => a.minuteOfDay.compareTo(b.minuteOfDay)),
    ];
  }

  /// What the person using the phone has today, by time: events (theirs
  /// or the family's), visits, shots, tasks given to them. Medicines are
  /// shown on their own.
  List<({String time, String title, String detail, IconData icon})>
      seniorAgendaToday([DateTime? now]) {
    final t = now ?? hubNow();
    final day = SolarDate.fromDateTime(t);
    final me = actingDisplayName.toLowerCase();
    final famPid = actorPersonIdFor(AppSpace.family);
    final famMember = actingMemberForSpace(AppSpace.family);
    final out = <({String time, String title, String detail, IconData icon})>[];
    bool mine(List<String> names) =>
        names.isEmpty ||
        names.any((n) => n.toLowerCase() == me || n == 'Cả nhà'); // l10n-ignore: saved value
    bool matchesActorIds(List<String> ids) =>
        (famPid.isNotEmpty && ids.contains(famPid)) ||
        (famMember != null &&
            (ids.contains(famMember.id) ||
                ids.contains(famMember.effectivePersonId)));
    for (final ev in _customEvents) {
      final attendeeMatch = ev.attendeeIds.isEmpty
          ? mine(ev.attendeeNames)
          : (matchesActorIds(ev.attendeeIds) || mine(ev.attendeeNames));
      if (ev.spaceOwner == AppSpace.clan ||
          !ev.occursOn(day) ||
          !attendeeMatch) continue;
      out.add((
        time: ev.startTime,
        title: ev.title,
        detail: [
          if (ev.place.isNotEmpty) ev.place,
          if (ev.note.isNotEmpty) ev.note
        ].join(' · '),
        icon: Icons.event_rounded,
      ));
    }
    final key = formatDdMmYyyy(t);
    for (final v in _medicalVisits) {
      if (v.nextVisit == key &&
          ((v.personId.isNotEmpty && matchesActorIds([v.personId])) ||
              v.personName.toLowerCase() == me)) {
        out.add((
          time: '',
          title: appL10n.seniorAgendaRecheck,
          detail: v.place,
          icon: Icons.local_hospital_outlined
        ));
      }
    }
    for (final v in _vaccines) {
      if (v.completed ||
          v.spaceOwner == AppSpace.clan ||
          v.scheduledDate != key) {
        continue;
      }
      if (matchesActorIds(v.memberIds) || v.memberName.toLowerCase() == me) {
        out.add((
          time: '',
          title: appL10n.seniorAgendaVaccine(v.name),
          detail: v.clinicNote,
          icon: Icons.vaccines_outlined
        ));
      }
    }
    for (final task in todayTasks(now: t)) {
      if (task.spaceOwner == AppSpace.clan ||
          task.isCompletedAt(t) ||
          !isTaskAssignedToActingMember(task)) {
        continue;
      }
      out.add((
        time: task.dueTime ?? '',
        title: task.title,
        detail: task.note,
        icon: Icons.task_alt_rounded
      ));
    }
    out.sort((a, b) => (a.time.isEmpty ? '99' : a.time)
        .compareTo(b.time.isEmpty ? '99' : b.time));
    return out;
  }

  /// Senior screen: today's doses of the person using the phone, or family
  /// doses when a caregiver is previewing Senior Mode (never leak another
  /// person's doses to a viewer/senior who has none).
  List<MedicineDose> seniorDosesToday([DateTime? now]) {
    final all = dosesToday(now: now)
        .where((d) => d.spaceOwner != AppSpace.clan)
        .toList();
    final me = actingDisplayName.toLowerCase();
    final mine = all
        .where((d) {
          final m = actingMemberForSpace(d.spaceOwner);
          final actorPid = actorPersonIdFor(d.spaceOwner);
          return d.memberName.toLowerCase() == me ||
              (actorPid.isNotEmpty && d.memberIds.contains(actorPid)) ||
              (m != null &&
                  (d.memberIds.contains(m.id) ||
                      d.memberIds.contains(m.effectivePersonId)));
        })
        .toList();
    if (mine.isNotEmpty) return mine;
    if (!canEditHealth(AppSpace.family)) return <MedicineDose>[];
    final fam = all.where((d) => d.spaceOwner == AppSpace.family).toList();
    return fam.isEmpty ? all : fam;
  }

  /// Health editing: anyone above "Cần chăm sóc" (except cloud-bound seniors).
  bool canEditHealth([AppSpace? space]) {
    final target = space ?? _activeSpace;
    if (target == AppSpace.family && isSeniorAccount) return false;
    return currentAccessLevel(target) != SpaceAccessLevel.viewer;
  }

  /// The person being cared for ticks their own doses; family members tick
  /// anyone's.
  bool canMarkDose(MedicineDose d) {
    if (canEditHealth(d.spaceOwner)) return true;
    final actorPid = actorPersonIdFor(d.spaceOwner);
    if (actorPid.isNotEmpty && d.memberIds.contains(actorPid)) return true;
    final me = actingMemberForSpace(d.spaceOwner);
    if (me == null) return false;
    return d.memberIds.contains(me.id) ||
        d.memberIds.contains(me.effectivePersonId) ||
        d.memberName.toLowerCase() == me.name.toLowerCase();
  }

  /// Huỷ mọi nhắc của một liều: nhắc hằng ngày và các nhắc theo thứ / theo
  /// từng ngày của đợt (xem [medicineAlarmIds]).
  Future<void> _cancelDoseAlarms(int alarmId) async {
    await alarmService.cancelReminder(alarmId);
    await Future.wait([
      for (final id in medicineAlarmIds(alarmId).skip(1))
        alarmService.cancelReminder(id),
    ]);
  }

  /// Đặt lại nhắc của một liều theo đúng lịch: ngày bắt đầu, thứ trong tuần,
  /// ngày kết thúc (xem [planMedicineAlarms]). Tắt nhắc hay hết đợt thì không
  /// đặt gì.
  Future<void> _rescheduleDose(MedicineDose d) async {
    await _cancelDoseAlarms(d.alarmId);
    if (isExploreMode || !d.alarmEnabled || !_appSettings.notifyMedicine) {
      return;
    }
    final title = '${d.title} (${d.memberName})';
    final body = '${d.mealTiming} • ${d.dosage}';
    final payload = jsonEncode({
      'type': 'medicine',
      'space': d.spaceOwner.name,
      'targetId': '${d.alarmId}',
      'familyId': '',
      'clanId': '',
      'alertId': '',
    });
    for (final slot in planMedicineAlarms(d, hubNow())) {
      switch (slot.repeat) {
        case MedicineAlarmRepeat.once:
          await alarmService.scheduleOneShotReminder(
              id: slot.id,
              title: title,
              body: body,
              time: slot.first,
              payload: payload);
        case MedicineAlarmRepeat.daily:
          await alarmService.scheduleMedicineReminder(
              id: slot.id,
              title: title,
              body: body,
              time: slot.first,
              payload: payload);
        case MedicineAlarmRepeat.weekly:
          await alarmService.scheduleMedicineReminder(
              id: slot.id,
              title: title,
              body: body,
              time: slot.first,
              weekly: true,
              payload: payload);
      }
    }
  }

  int _nextAlarmId() {
    // Ngẫu nhiên: hai máy cùng tạo liều thì ít khi trùng mã nhắc. Khoảng
    // này không đụng FamilyHubState._taskAlarmId (từ 700000000) và FamilyHubState._eventAlarmId (800000000).
    final rnd = math.Random();
    int id;
    do {
      id = 1000 + rnd.nextInt(600000000 - 1000);
    } while (_medicineDoses.any((d) => d.alarmId == id));
    return id;
  }

  Future<void> addMedicineDose({
    required String title,
    required String timeLabel,
    required String dosage,
    required String memberName,
    AppSpace? spaceOwner,
    bool alarmEnabled = true,
    String mealTiming = 'Sau ăn',
    List<int> repeatDays = const [],
    List<String> memberIds = const [],
  }) =>
      saveMedicine(
        title: title,
        times: [timeLabel],
        dosage: dosage,
        memberName: memberName,
        memberIds: memberIds,
        spaceOwner: spaceOwner,
        alarmEnabled: alarmEnabled,
        mealTiming: mealTiming,
        repeatDays: repeatDays,
      );

  /// Adds or edits a medicine taken at one or more [times] a day. The old
  /// doses of [groupKey] are replaced; times kept keep their alarm and
  /// today's tick.
  Future<String> saveMedicine({
    String? groupKey,
    required String title,
    required List<String> times,
    required String dosage,
    required String memberName,
    List<String> memberIds = const [],
    AppSpace? spaceOwner,
    bool alarmEnabled = true,
    String mealTiming = 'Sau ăn', // l10n-ignore: saved value
    List<int> repeatDays = const [],
    String startDate = '',
    String endDate = '',
    double pillsPerDose = 1,
  }) async {
    final old = groupKey == null
        ? <MedicineDose>[]
        : _medicineDoses.where((d) => d.groupKey == groupKey).toList();
    final rawTarget =
        old.isNotEmpty ? old.first.spaceOwner : (spaceOwner ?? _activeSpace);
    final targetSpace =
        rawTarget == AppSpace.clan ? AppSpace.family : rawTarget;
    if (!canEditHealth(targetSpace)) {
      return old.isNotEmpty ? old.first.groupKey : '';
    }
    final safePills = pillsPerDose > 0 ? pillsPerDose : 1.0;
    final gid = old.isNotEmpty
        ? (old.first.groupId.isNotEmpty
            ? old.first.groupId
            : 'mg_${old.first.alarmId}')
        : _newUniqueId(
            'mg_${hubNow().microsecondsSinceEpoch}',
            _medicineDoses.map((d) => d.groupKey),
          );
    final uniqueTimes = {for (final t in times) t.trim()}
        .where((t) => t.isNotEmpty)
        .toList()
      ..sort();
    final kept = <MedicineDose>[];
    for (final t in uniqueTimes) {
      final prev = old.where((d) => d.timeLabel == t).firstOrNull;
      final base = prev ??
          MedicineDose(
            alarmId: _nextAlarmId(),
            title: title,
            timeLabel: t,
            dosage: dosage,
            memberName: memberName,
          );
      final d = base.copyWith(
        title: title.trim(),
        timeLabel: t,
        dosage: dosage.trim(),
        memberName: memberName.trim(),
        memberIds: memberIds,
        spaceOwner: targetSpace,
        alarmEnabled: alarmEnabled,
        mealTiming: mealTiming,
        repeatDays: repeatDays,
        groupId: gid,
        startDate: startDate,
        endDate: endDate,
        pillsPerDose: safePills,
      );
      kept.add(d);
      // Placeholders above take an id the loop must not hand out twice.
      if (prev == null) _medicineDoses.add(d);
    }
    for (final d in old) {
      if (!kept.any((k) => k.alarmId == d.alarmId)) {
        _medicineDoses.removeWhere((x) => x.alarmId == d.alarmId);
        await _cancelDoseAlarms(d.alarmId);
      }
    }
    if (!isExploreMode &&
        alarmEnabled &&
        _appSettings.notifyMedicine &&
        kept.isNotEmpty) {
      await requestNotificationPermissionIfNeeded();
    }
    for (final d in kept) {
      final i = _medicineDoses.indexWhere((x) => x.alarmId == d.alarmId);
      _medicineDoses[i] = d;
      await _rescheduleDose(d);
    }
    // A count kept on an old dose moves to the group.
    if (old.isNotEmpty && medicineStockForGroup(gid) == null) {
      for (final d in old) {
        final st = medicineStockFor(d.alarmId);
        if (st != null) {
          _medicineStocks.removeWhere((x) => x.alarmId == st.alarmId);
          _medicineStocks.add(MedicineStock(
              alarmId: kept.first.alarmId,
              pillsLeft: st.pillsLeft,
              perDay: st.perDay,
              countedAtIso: st.countedAtIso));
          break;
        }
      }
    }
    if (groupKey != null && groupKey != gid) {
      for (var i = 0; i < _medTakes.length; i++) {
        final m = _medTakes[i];
        if (m.groupKey == groupKey) {
          _medTakes[i] = MedTake(
            alarmId: m.alarmId,
            groupKey: gid,
            day: m.day,
            atIso: m.atIso,
            byName: m.byName,
            pills: m.pills,
          );
        }
      }
    }
    _commit();
    return gid;
  }

  Future<void> removeMedicine(String groupKey) async {
    final matches =
        _medicineDoses.where((d) => d.groupKey == groupKey).toList();
    if (matches.isEmpty || !matches.every((d) => canEditHealth(d.spaceOwner))) {
      return;
    }
    final ids = matches.map((d) => d.alarmId).toSet();
    // Xoá hết trong một lần (đồng bộ) rồi mới huỷ nhắc: hoàn tác chụp ảnh
    // ngay sau lệnh xoá, nên mọi liều phải biến mất trước lần await đầu tiên.
    _medicineDoses.removeWhere((d) => ids.contains(d.alarmId));
    _medicineStocks.removeWhere((x) => ids.contains(x.alarmId));
    _commit();
    for (final id in ids) {
      await _cancelDoseAlarms(id);
    }
  }

  Future<void> updateMedicineDose(MedicineDose updated) async {
    final idx = _medicineDoses.indexWhere((d) => d.alarmId == updated.alarmId);
    if (idx == -1) return;
    if (!canEditHealth(_medicineDoses[idx].spaceOwner) ||
        !canEditHealth(updated.spaceOwner)) {
      return;
    }
    _medicineDoses[idx] = updated;
    if (!isExploreMode && updated.alarmEnabled && _appSettings.notifyMedicine) {
      await requestNotificationPermissionIfNeeded();
    }
    await _rescheduleDose(updated);
    _commit();
  }

  Future<void> toggleMedicineAlarmEnabled(int alarmId) async {
    final idx = _medicineDoses.indexWhere((d) => d.alarmId == alarmId);
    if (idx == -1) return;
    final current = _medicineDoses[idx];
    if (!canEditHealth(current.spaceOwner)) return;
    // Muting or unmuting a medicine applies to all its times.
    final next = !current.alarmEnabled;
    if (!isExploreMode && next && _appSettings.notifyMedicine) {
      await requestNotificationPermissionIfNeeded();
    }
    for (var i = 0; i < _medicineDoses.length; i++) {
      if (_medicineDoses[i].groupKey == current.groupKey) {
        _medicineDoses[i] = _medicineDoses[i].copyWith(alarmEnabled: next);
        await _rescheduleDose(_medicineDoses[i]);
      }
    }
    _commit();
  }

  Future<void> removeMedicineDose(int alarmId) async {
    final idx = _medicineDoses.indexWhere((d) => d.alarmId == alarmId);
    if (idx == -1 || !canEditHealth(_medicineDoses[idx].spaceOwner)) return;
    _medicineDoses.removeWhere((d) => d.alarmId == alarmId);
    _medicineStocks.removeWhere((x) => x.alarmId == alarmId);
    await _cancelDoseAlarms(alarmId);
    _commit();
  }

  /// Ticks today's dose (logged with who and when) or takes the tick back.
  /// The daily alarm stays: it is for tomorrow too.
  Future<void> toggleMedicineTaken(int alarmId, {DateTime? now}) async {
    final idx = _medicineDoses.indexWhere((d) => d.alarmId == alarmId);
    if (idx == -1) return;
    final current = _medicineDoses[idx];
    if (!canMarkDose(current)) return;
    final t = now ?? hubNow();
    final today = MedicineDose.dayKey(t);
    final nextTaken = !isDoseTakenOn(current, t);
    if (nextTaken && !current.activeOn(t)) return;
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');

    _medicineDoses[idx] = current.copyWith(
      takenOn: nextTaken ? today : '',
      takenAtLabel: nextTaken ? '$hh:$mm' : null,
      clearTakenAt: !nextTaken,
      takenBy: nextTaken ? actingDisplayName : '',
    );
    _medTakes.removeWhere((m) => m.alarmId == alarmId && m.day == today);
    if (nextTaken) {
      _medTakes.add(MedTake(
        alarmId: alarmId,
        groupKey: current.groupKey,
        day: today,
        atIso: t.toIso8601String(),
        byName: actingDisplayName,
        pills: current.pillsPerDose,
      ));
      // Keep about two months of log.
      final cutoff =
          MedicineDose.dayKey(DateTime(t.year, t.month, t.day - 60));
      _medTakes.removeWhere((m) => m.day.compareTo(cutoff) < 0);
    }
    _commit();
  }
}

/// Cách lặp của một nhắc uống thuốc.
enum MedicineAlarmRepeat { once, daily, weekly }

/// Một nhắc cần đặt cho một liều: kêu lần đầu ở [first], rồi lặp theo [repeat]
/// (mỗi tuần thì vào thứ của [first]).
class MedicineAlarmSlot {
  const MedicineAlarmSlot({
    required this.id,
    required this.first,
    required this.repeat,
  });

  final int id;
  final DateTime first;
  final MedicineAlarmRepeat repeat;
}

/// Số nhắc theo từng ngày tối đa đặt trước cho thuốc có ngày kết thúc. App
/// đặt lại mỗi lần mở, nên đợt dài hơn vẫn được nhắc đủ.
const int medicineCourseAlarmDays = 32;

/// Mã nhắc phụ của liều [alarmId]: ô 1–7 cho nhắc theo thứ (1 = thứ 2), ô
/// 8 trở đi cho nhắc từng ngày của đợt. Nằm trong khoảng 1.500.000.000 tới
/// 2.140.000.000, không đụng mã nhắc của việc, sự kiện và Két.
int medicineSlotAlarmId(int alarmId, int slot) =>
    1500000000 + ((alarmId * 40 + slot) % 640000000);

/// Mọi mã nhắc một liều có thể dùng: mã chính rồi các mã phụ.
List<int> medicineAlarmIds(int alarmId) => [
      alarmId,
      for (var slot = 1; slot < 8 + medicineCourseAlarmDays; slot++)
        medicineSlotAlarmId(alarmId, slot),
    ];

/// Các nhắc cần đặt cho liều [d] tính từ [now], theo đúng lịch đã chọn:
/// - chưa tới ngày bắt đầu thì lần kêu đầu là ngày bắt đầu;
/// - có ngày kết thúc: nhắc từng ngày uống cho tới hết đợt (tối đa
///   [medicineCourseAlarmDays] ngày, đặt lại khi mở app), hết đợt thì không;
/// - không có ngày kết thúc: mỗi ngày, hoặc mỗi tuần vào từng thứ đã chọn.
List<MedicineAlarmSlot> planMedicineAlarms(MedicineDose d, DateTime now) {
  final minute = d.minuteOfDay;
  DateTime at(DateTime day) =>
      DateTime(day.year, day.month, day.day, minute ~/ 60, minute % 60);
  DateTime nextDay(DateTime day) => DateTime(day.year, day.month, day.day + 1);

  final today = dateOnly(now);
  final start = parseDdMmYyyy(d.startDate);
  final end = parseDdMmYyyy(d.endDate);
  if (end != null && today.isAfter(end)) return const [];

  // Ngày đầu còn kêu được: không trước hôm nay, không trước ngày bắt đầu;
  // giờ hôm nay đã qua thì từ ngày mai.
  var from = start != null && start.isAfter(today) ? start : today;
  if (!at(from).isAfter(now)) from = nextDay(from);

  if (end != null) {
    final out = <MedicineAlarmSlot>[];
    var day = from;
    for (var i = 0;
        i < 400 && !day.isAfter(end) && out.length < medicineCourseAlarmDays;
        i++, day = nextDay(day)) {
      if (!d.activeOn(day)) continue;
      out.add(MedicineAlarmSlot(
        id: medicineSlotAlarmId(d.alarmId, 8 + out.length),
        first: at(day),
        repeat: MedicineAlarmRepeat.once,
      ));
    }
    return out;
  }

  final weekdays = {
    for (final w in d.repeatDays)
      if (w >= 1 && w <= 7) w,
  }.toList()
    ..sort();
  if (weekdays.isEmpty) {
    return [
      MedicineAlarmSlot(
        id: d.alarmId,
        first: at(from),
        repeat: MedicineAlarmRepeat.daily,
      ),
    ];
  }
  return [
    for (final w in weekdays)
      MedicineAlarmSlot(
        id: medicineSlotAlarmId(d.alarmId, w),
        first: at(DateTime(
            from.year, from.month, from.day + (w - from.weekday) % 7)),
        repeat: MedicineAlarmRepeat.weekly,
      ),
  ];
}
