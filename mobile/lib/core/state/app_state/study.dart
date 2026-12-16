part of '../app_state.dart';

/// Học tập: tên người trong không gian, lớp học thêm, hồ sơ học sinh, kết quả học kỳ, học phí, nhắc học.
extension FamilyHubStudy on FamilyHubState {
  String spaceMemberNameById(String id) {
    final m = _findSpaceMemberById(id) ?? spaceMemberForPerson(id);
    return m?.name ?? id;
  }

  bool _studyPersonMatches(String recordPersonId, String queryId) {
    if (recordPersonId == queryId) return true;
    final m = _findSpaceMemberById(queryId) ?? spaceMemberForPerson(queryId);
    if (m == null) return false;
    return recordPersonId == m.id || recordPersonId == m.effectivePersonId;
  }

  // --- Lịch học thêm / đưa đón
  List<ClassSchedule> get classSchedules => List.unmodifiable(_classSchedules);

  List<ClassSchedule> classesOn(DateTime d) {
    final list = _classSchedules.where((c) => c.occursOn(d)).toList()
      ..sort((a, b) => a.time.compareTo(b.time));
    return list;
  }

  void saveClassSchedule(ClassSchedule c) {
    if (!canEditStudy(AppSpace.family)) return;
    final nextId = c.id.isEmpty
        ? _newUniqueId('cls', _classSchedules.map((x) => x.id))
        : c.id;
    final next = ClassSchedule.fromJson({
      ...c.toJson(),
      'id': nextId,
    });
    final i = _classSchedules.indexWhere((x) => x.id == next.id);
    if (i == -1) {
      _classSchedules.add(next);
    } else {
      _classSchedules[i] = next;
    }
    _commit();
  }

  void removeClassSchedule(String id) {
    if (!canEditStudy(AppSpace.family)) return;
    _classSchedules.removeWhere((c) => c.id == id);
    _commit();
  }

  /// Children shown on the study screen: family members who are someone's
  /// child or grandchild, plus anyone with study records.
  List<SpaceMember> get studentMembers {
    final members = spaceSettings(AppSpace.family).members;
    final used = <String>{
      for (final p in _studentProfiles) p.personId,
      for (final c in _classSchedules) c.personId,
      for (final r in _termResults) r.personId,
      for (final f in _schoolFees) f.personId,
      for (final e
          in _examSchedules.where((e) => e.spaceOwner == AppSpace.family))
        ...e.memberIds,
    };
    return members
        .where((m) =>
            used.contains(m.id) ||
            used.contains(m.effectivePersonId) ||
            RegExp(r'^(con|cháu|bé)', caseSensitive: false)
                .hasMatch(m.relation.trim()))
        .toList();
  }

  StudentProfile? studentProfileFor(String personId) => _studentProfiles
      .where((p) => _studyPersonMatches(p.personId, personId))
      .firstOrNull;

  void saveStudentProfile(StudentProfile p) {
    if (!canEditStudy(AppSpace.family)) return;
    _studentProfiles.removeWhere((x) => x.personId == p.personId);
    _studentProfiles.add(p);
    _commit();
  }

  /// Oldest first (for the progress chart).
  List<TermResult> termResultsFor(String personId) => _termResults
      .where((r) => _studyPersonMatches(r.personId, personId))
      .toList()
    ..sort((a, b) => a.sortKey.compareTo(b.sortKey));

  /// False when the child already has a result for that term of that
  /// school year (edit that one instead).
  bool saveTermResult(TermResult r) {
    if (!canEditStudy(AppSpace.family)) return false;
    final nextId =
        r.id.isEmpty ? _newUniqueId('tr', _termResults.map((x) => x.id)) : r.id;
    final next = TermResult.fromJson({
      ...r.toJson(),
      'id': nextId,
    });
    if (_termResults.any((x) =>
        x.id != next.id &&
        x.personId == next.personId &&
        x.schoolYear == next.schoolYear &&
        x.term == next.term)) {
      return false;
    }
    final i = _termResults.indexWhere((x) => x.id == next.id);
    if (i == -1) {
      _termResults.add(next);
    } else {
      _termResults[i] = next;
    }
    _commit();
    return true;
  }

  void removeTermResult(String id) {
    if (!canEditStudy(AppSpace.family)) return;
    _termResults.removeWhere((r) => r.id == id);
    _commit();
  }

  /// Unpaid first, soonest due first.
  List<SchoolFee> schoolFeesFor([String? personId]) {
    final list = _schoolFees
        .where((f) => personId == null || _studyPersonMatches(f.personId, personId))
        .toList()
      ..sort((a, b) {
        if (a.paid != b.paid) return a.paid ? 1 : -1;
        return (parseDdMmYyyy(a.dueDate) ?? DateTime(2100))
            .compareTo(parseDdMmYyyy(b.dueDate) ?? DateTime(2100));
      });
    return list;
  }

  void saveSchoolFee(SchoolFee f) {
    if (!canEditFinance(AppSpace.family)) return;
    final nextId =
        f.id.isEmpty ? _newUniqueId('sf', _schoolFees.map((x) => x.id)) : f.id;
    final i = _schoolFees.indexWhere((x) => x.id == nextId);
    final wasPaid = i != -1 && _schoolFees[i].paid;
    var next = SchoolFee.fromJson({
      ...f.toJson(),
      'id': nextId,
    });
    if (next.paid &&
        !wasPaid &&
        isSchoolFeeLockedUntilDueDate(next.copyWith(paid: false))) {
      next = next.copyWith(paid: false);
    }
    if (i == -1) {
      _schoolFees.add(next);
    } else {
      _schoolFees[i] = next;
    }
    _commit();
  }

  void removeSchoolFee(String id) {
    if (!canEditFinance(AppSpace.family)) return;
    _schoolFees.removeWhere((f) => f.id == id);
    _commit();
  }

  bool isSchoolFeeLockedUntilDueDate(SchoolFee f, {DateTime? now}) {
    if (f.paid) return false;
    final due = parseDdMmYyyy(f.dueDate);
    if (due == null) return false;
    final today = dateOnly(now ?? hubNow());
    if (f.repeat == 'monthly' || f.repeat == 'term') {
      return due.year > today.year ||
          (due.year == today.year && due.month > today.month);
    }
    return dateOnly(due).isAfter(today);
  }

  bool canPaySchoolFee(SchoolFee f, {DateTime? now}) =>
      !f.paid &&
      canEditFinance(AppSpace.family) &&
      !isSchoolFeeLockedUntilDueDate(f, now: now);

  /// Pays a fee: logged in Thu chi ("Học tập") when [toFinance]; a monthly
  /// or per-term fee moves its due date on instead of being closed.
  void paySchoolFee(String id, {bool toFinance = true, DateTime? now}) {
    final i = _schoolFees.indexWhere((f) => f.id == id);
    if (i == -1) return;
    final f = _schoolFees[i];
    final t = now ?? hubNow();
    if (!canPaySchoolFee(f, now: t)) return;
    var expenseId = '';
    if (toFinance && f.amount > 0) {
      final who = spaceMemberNameById(f.personId);
      expenseId = _assetExpense(
              '${f.title}${who.isEmpty ? '' : ' ($who)'}',
              f.amount,
              AppSpace.family,
              'Học tập', // l10n-ignore: saved value
              at: t)
          .id;
    }
    final due = parseDdMmYyyy(f.dueDate) ?? t;
    final paidFee = f.copyWith(
        prevDueDate: f.dueDate,
        lastExpenseId: expenseId,
        lastPaidOn: formatDdMmYyyy(t));
    _schoolFees[i] = switch (f.repeat) {
      'monthly' => paidFee.copyWith(dueDate: formatDdMmYyyy(FamilyHubState.addMonths(due, 1))),
      'term' => paidFee.copyWith(dueDate: formatDdMmYyyy(FamilyHubState.addMonths(due, 5))),
      _ => paidFee.copyWith(paid: true),
    };
    _commit();
  }

  /// Takes back the last "Đã đóng": due date back, Thu chi line removed.
  bool undoSchoolFee(String id) {
    if (!canEditFinance(AppSpace.family)) return false;
    final i = _schoolFees.indexWhere((f) => f.id == id);
    if (i == -1 || _schoolFees[i].prevDueDate.isEmpty) return false;
    final f = _schoolFees[i];
    if (f.lastExpenseId.isNotEmpty)
      _expenses.removeWhere((e) => e.id == f.lastExpenseId);
    _schoolFees[i] = f.copyWith(
        dueDate: f.prevDueDate,
        paid: false,
        prevDueDate: '',
        lastExpenseId: '',
        lastPaidOn: '');
    _commit();
    return true;
  }

  /// School events (họp phụ huynh, nộp giấy tờ, nghỉ học…) from today on.
  List<CustomCalendarEvent> upcomingSchoolEvents([DateTime? now]) {
    final t = now ?? hubNow();
    final today = dateOnly(t);
    return _customEvents
        .where((e) =>
            e.branch == schoolEventBranch &&
            !e.solarDate.toDateTime().isBefore(today))
        .toList()
      ..sort((a, b) =>
          a.solarDate.toDateTime().compareTo(b.solarDate.toDateTime()));
  }

  void saveExamResult(String examId, String result) {
    final i = _examSchedules.indexWhere((e) => e.id == examId);
    if (i == -1 || !canEditStudy(_examSchedules[i].spaceOwner)) return;
    _examSchedules[i] = _examSchedules[i].copyWith(result: result.trim());
    _commit();
  }

  /// Study reminders: exams within 3 days, school events within 2, fees
  /// due within 5 (or late), and today's pick-ups for whoever drives.
  List<({String id, String title, String body, String when})> studyReminders(
      [DateTime? now]) {
    final t = now ?? hubNow();
    final today = dateOnly(t);
    final out = <({String id, String title, String body, String when})>[];
    String name(String id) => spaceMemberNameById(id);
    String soon(int left) => left == 0
        ? appL10n.commonToday
        : left == 1
            ? appL10n.studyWhenTomorrow
            : appL10n.notifDaysLeft(left);
    for (final e in _examSchedules
        .where((e) => e.spaceOwner == AppSpace.family && e.result.isEmpty)) {
      final d = parseDdMmYyyy(e.examDate);
      if (d == null) continue;
      final left = daysBetween(today, d);
      if (left < 0 || left > 3) continue;
      out.add((
        id: 'exam_${e.id}',
        title: appL10n.studyExamSoon(soon(left), e.studentName, e.title),
        body: [
          if (e.subject.isNotEmpty) e.subject,
          if (e.time.isNotEmpty) appL10n.studyAtTime(e.time),
          e.examDate
        ].join(' · '),
        when: e.examDate,
      ));
    }
    // Exams just taken (last 7 days) with no mark yet.
    for (final e in _examSchedules
        .where((e) => e.spaceOwner == AppSpace.family && e.result.isEmpty)) {
      final d = parseDdMmYyyy(e.examDate);
      if (d == null) continue;
      final ago = daysBetween(d, today);
      if (ago < 1 || ago > 7) continue;
      out.add((
        id: 'exam_result_${e.id}',
        title: appL10n.studyRecordMark(e.studentName, e.title),
        body: appL10n.studyRecordMarkBody(e.examDate),
        when: e.examDate,
      ));
    }
    for (final ev in upcomingSchoolEvents(today)) {
      final left = daysBetween(today, ev.solarDate.toDateTime());
      if (left > 2) continue;
      out.add((
        id: 'school_${ev.id}',
        title: appL10n.studySchoolEventSoon(soon(left), ev.title),
        body: ev.note.isEmpty ? ev.solarDate.formatted : ev.note,
        when: ev.solarDate.formatted,
      ));
    }
    for (final f in _schoolFees.where((f) => !f.paid)) {
      final d = parseDdMmYyyy(f.dueDate);
      if (d == null) continue;
      final left = daysBetween(today, d);
      if (left > 5) continue;
      out.add((
        id: 'fee_${f.id}',
        title: left < 0
            ? appL10n.studyFeeOverdue(f.title)
            : appL10n.studyFeeSoon(f.title),
        body: appL10n.studyFeeBody(
            name(f.personId), formatVnd(f.amount), f.dueDate),
        when: f.dueDate,
      ));
    }
    final actorPid = actorPersonIdFor(AppSpace.family);
    final me = spaceMemberForPerson(actorPid)?.id;
    for (final c in classesOn(today)) {
      if (c.driverId.isEmpty || (c.driverId != actorPid && c.driverId != me)) {
        continue;
      }
      out.add((
        id: 'pickup_${c.id}_${today.month}_${today.day}',
        title: appL10n.studyPickupToday(c.personName),
        body:
            '${c.subject}${c.time.isEmpty ? '' : ' ${appL10n.studyAtTime(c.time)}'}${c.place.isEmpty ? '' : ' · ${c.place}'}',
        when: appL10n.commonToday,
      ));
    }
    return out;
  }
}
