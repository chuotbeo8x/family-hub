part of '../app_state.dart';

/// Ngày cúng giỗ gần nhất của một người: [solarDate] là ngày của
/// [occurrence], [daysUntil] tính từ hôm nay.
typedef NextAnniversary = ({
  ClanMember member,
  SolarDate solarDate,
  int daysUntil,
  AnniversaryOccurrence occurrence,
});

/// Lịch chung: gom việc, hạn, giỗ, sự kiện của mọi khu vực theo ngày; nhắc sự kiện
/// trên máy; họ gần (dùng cho giỗ trong phạm vi và quyền xem số điện thoại).
extension FamilyHubCalendar on FamilyHubState {
  List<CustomCalendarEvent> get customEvents =>
      List.unmodifiable(_customEvents);

  bool canAddCustomEventIn(AppSpace space) => canAddTaskIn(space);

  bool canEditCustomEvent(CustomCalendarEvent ev) =>
      canAddCustomEventIn(ev.spaceOwner);

  bool canDeleteCustomEvent(CustomCalendarEvent ev) =>
      canEditCustomEvent(ev) && canDeleteRecords(ev.spaceOwner);

  void addCustomEvent(CustomCalendarEvent event) {
    if (!canAddCustomEventIn(event.spaceOwner)) return;
    final e = event.id.isEmpty
        ? CustomCalendarEvent.fromJson({
            ...event.toJson(),
            'id': _newUniqueId('ev', _customEvents.map((x) => x.id)),
          })
        : event;
    _customEvents.add(e);
    if (!isExploreMode &&
        _appSettings.notifyInvitations &&
        eventReminderTime(e) != null) {
      unawaited(requestNotificationPermissionIfNeeded());
    }
    unawaited(_scheduleEventReminder(e));
    _commit();
  }

  void updateCustomEvent(CustomCalendarEvent updated) {
    final idx = _customEvents.indexWhere((e) => e.id == updated.id);
    if (idx == -1) return;
    if (!canEditCustomEvent(_customEvents[idx]) ||
        !canAddCustomEventIn(updated.spaceOwner)) {
      return;
    }
    _customEvents[idx] = updated;
    if (!isExploreMode &&
        _appSettings.notifyInvitations &&
        eventReminderTime(updated) != null) {
      unawaited(requestNotificationPermissionIfNeeded());
    }
    unawaited(_scheduleEventReminder(updated));
    _commit();
  }

  String _eventSubtitle(CustomCalendarEvent ev) {
    final t = [
      if (ev.timeLabel.isNotEmpty) ev.timeLabel,
      if (ev.place.isNotEmpty) ev.place,
      if (ev.attendeeNames.isNotEmpty) ev.attendeeNames.join(', '),
      if (ev.endDate != null)
        appL10n.healthUntil(
            formatDdMm(ev.endDate!.toDateTime())),
      if (ev.note.isNotEmpty) ev.note,
    ].join(' • ');
    return t.isEmpty ? ev.branch : t;
  }

  /// Next day (from [from]) the event happens, within about a year.
  DateTime? nextEventDay(CustomCalendarEvent ev, DateTime from) {
    final start = dateOnly(from);
    for (var i = 0; i <= 400; i++) {
      final d = DateTime(start.year, start.month, start.day + i);
      if (ev.occursOn(SolarDate.fromDateTime(d))) {
        // A multi-day event counts from its first day only.
        if (ev.endDate != null && !ev.repeatYearlySolar && !ev.isLunarYearly) {
          return d == ev.solarDate.toDateTime() ? d : null;
        }
        return d;
      }
    }
    return null;
  }

  /// When the next reminder of [ev] goes off, or null.
  DateTime? eventReminderTime(CustomCalendarEvent ev, [DateTime? now]) {
    final t = now ?? hubNow();
    if (ev.remindBefore == null) return null;
    final parts = (ev.startTime.isEmpty ? '08:00' : ev.startTime).split(':');
    final h = int.tryParse(parts.first) ?? 8;
    final m = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    var from = t.subtract(Duration(minutes: ev.remindBefore!));
    for (var i = 0; i < 3; i++) {
      final day = nextEventDay(ev, from);
      if (day == null) return null;
      final at = DateTime(day.year, day.month, day.day, h, m)
          .subtract(Duration(minutes: ev.remindBefore!));
      if (at.isAfter(t)) return at;
      from = DateTime(day.year, day.month, day.day + 1);
    }
    return null;
  }

  Future<void> _scheduleEventReminder(CustomCalendarEvent ev) async {
    if (isExploreMode) return;
    final id = FamilyHubState._eventAlarmId(ev.id);
    try {
      await alarmService.cancelReminder(id);
    } catch (_) {}
    if (!_appSettings.notifyInvitations) return;
    final at = eventReminderTime(ev);
    if (at == null) return;
    final eventDay = at.add(Duration(minutes: ev.remindBefore ?? 0));
    final payload = jsonEncode({
      'type': 'event',
      'space': ev.spaceOwner.name,
      'targetId': ev.id,
      'focusDate': formatDdMmYyyy(eventDay),
      'familyId': '',
      'clanId': '',
      'alertId': '',
    });
    try {
      await alarmService.scheduleOneShotReminder(
        id: id,
        title: ev.remindBefore == 0
            ? appL10n.taskReminderNow(ev.title)
            : appL10n.notifUpcoming(ev.title),
        body: [
          if (ev.timeLabel.isNotEmpty) ev.timeLabel,
          if (ev.place.isNotEmpty) ev.place,
        ].join(' · '),
        time: at,
        payload: payload,
      );
    } catch (_) {}
  }

  /// Events with a reminder whose reminder time has come and that have not
  /// started yet (shown in Hộp thư).
  List<({CustomCalendarEvent event, DateTime day})> eventsToRemind(
      [DateTime? now]) {
    final t = now ?? hubNow();
    final out = <({CustomCalendarEvent event, DateTime day})>[];
    for (final ev in _customEvents) {
      if (ev.remindBefore == null) continue;
      final day = nextEventDay(ev, t);
      if (day == null) continue;
      final parts = (ev.startTime.isEmpty ? '08:00' : ev.startTime).split(':');
      final startAt = DateTime(
          day.year,
          day.month,
          day.day,
          int.tryParse(parts.first) ?? 8,
          parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0);
      final remindAt = startAt.subtract(Duration(minutes: ev.remindBefore!));
      if (!t.isBefore(remindAt) && t.isBefore(startAt))
        out.add((event: ev, day: day));
    }
    return out;
  }

  void removeCustomEvent(String id) {
    final idx = _customEvents.indexWhere((e) => e.id == id);
    if (idx == -1 || !canDeleteCustomEvent(_customEvents[idx])) return;
    _customEvents.removeAt(idx);
    if (!isExploreMode) {
      unawaited(
        alarmService
            .cancelReminder(FamilyHubState._eventAlarmId(id))
            .catchError((Object _) {}),
      );
    }
    _commit();
  }

  /// Aggregates all scheduled items across every space and module for a date.
  /// Past due and not done: one-time tasks (from their due time), this
  /// month's bills, loan installments, vaccines, vehicle inspections.
  bool isCalendarItemOverdue(UnifiedCalendarItem it, [DateTime? now]) {
    final t = now ?? hubNow();
    final today = dateOnly(t);
    if (it.isCompleted) return false;
    if (it.id.startsWith('u_task_')) {
      // Việc một lần: quá hạn ngay khi qua giờ hạn (xem isOverdueAt).
      for (final task in _tasks) {
        if (task.id == it.sourceId) return task.isOverdueAt(t, it.date);
      }
      return false;
    }
    if (!it.date.isBefore(today)) return false;
    if (it.id.startsWith('u_bill_')) {
      return it.date.year == today.year && it.date.month == today.month;
    }
    if (it.id.startsWith('u_loan_')) {
      final loan = _loans.where((l) => l.id == it.sourceId).firstOrNull;
      if (loan != null && loan.dueDay > 0) {
        return it.date.year == today.year && it.date.month == today.month;
      }
      return true;
    }
    if (it.id.startsWith('u_vac_') ||
        it.id.startsWith('u_veh_insp_') ||
        it.id.startsWith('u_pstep_')) {
      return true;
    }
    return false;
  }

  /// Overdue items of the last [days] days (including timed tasks past due today), oldest first.
  List<UnifiedCalendarItem> overdueCalendarItems({
    AppSpace? spaceFilter,
    CalendarSourceType? typeFilter,
    int days = 30,
    DateTime? now,
  }) {
    final t = now ?? hubNow();
    final today = dateOnly(t);
    final out = <UnifiedCalendarItem>[];
    for (var i = days; i >= 0; i--) {
      final d = DateTime(today.year, today.month, today.day - i);
      for (final it in unifiedEventsForDate(
        d,
        spaceFilter: spaceFilter,
        typeFilter: typeFilter,
      )) {
        if (isCalendarItemOverdue(it, t)) out.add(it);
      }
    }
    return out;
  }

  List<UnifiedCalendarItem> unifiedEventsForDate(
    DateTime rawDate, {
    AppSpace? spaceFilter,
    CalendarSourceType? typeFilter,
  }) {
    final now = hubNow();
    final date = dateOnly(rawDate);
    final clockPart = isSameDay(date, now)
        ? '${now.hour}:${now.minute}'
        : '${now.year}-${now.month}-${now.day}';
    final cacheKey =
        '${date.year}-${date.month}-${date.day}-$clockPart-${spaceFilter?.name ?? 'all'}-${typeFilter?.name ?? 'all'}-${PlatformCapabilities.canAccessVault}';
    if (_calendarCacheRevision != _stateRevision) {
      _calendarCache.clear();
      _calendarCacheRevision = _stateRevision;
    } else {
      final cached = _calendarCache[cacheKey];
      if (cached != null) return cached;
    }
    final solar = SolarDate(day: date.day, month: date.month, year: date.year);
    final lunar = VietnameseLunarCalendar.solarToLunar(solar);
    final items = <UnifiedCalendarItem>[];

    bool matches(AppSpace space, CalendarSourceType type) {
      if (spaceFilter != null && space != spaceFilter) return false;
      if (typeFilter != null && type != typeFilter) return false;
      return true;
    }

    // 1. Genealogy Death Anniversaries (Clan), within the chosen scope
    if (matches(AppSpace.clan, CalendarSourceType.anniversary)) {
      for (final m in genealogy.members) {
        if (!isAnniversaryInScope(m)) continue;
        for (final occ in anniversaryOccurrencesOn(m, solar)) {
          final note = anniversaryNote(m, occ);
          final sub = m.biography.isNotEmpty
              ? m.biography
              : appL10n.calAnnivClanSub(m.branch);
          items.add(UnifiedCalendarItem(
            id: 'u_anniv_${VietnameseLunarCalendar.anniversaryOccurrenceKey(m.id, occ)}',
            sourceId: m.id,
            sourceType: CalendarSourceType.anniversary,
            space: AppSpace.clan,
            date: date,
            title: anniversaryTitle(m, occ),
            subtitle: note == null ? sub : '$note • $sub',
            lunarLabel:
                appL10n.calLunarDateLabel(FamilyHubState._lunarDayMonth(m)),
            heritageKeyword: 'Giỗ', // l10n-ignore: matched keyword
            burialMemberId: m.id,
            familySide: familySideOf(m),
          ));
        }
      }
    }

    // 2. Vietnamese Cultural Calendar: Rằm, Mùng 1, Exact 24 Tiết Khí & National/Traditional Holidays
    final culturalMarkers =
        VietnameseLunarCalendar.getCulturalMarkersForDate(date);
    for (final mk in culturalMarkers) {
      final mkSpace = mk.kind == CulturalMarkerKind.solarHoliday
          ? AppSpace.family
          : AppSpace.clan;
      // Holidays and solar terms are for everyone: shown whatever the
      // space filter.
      final allowType =
          typeFilter == null || typeFilter == CalendarSourceType.holiday;
      if (allowType) {
        items.add(UnifiedCalendarItem(
          id: 'u_hol_${mk.id}_${date.year}_${date.month}_${date.day}',
          sourceId: mk.id,
          sourceType: CalendarSourceType.holiday,
          space: mkSpace,
          date: date,
          title: mk.title,
          subtitle: mk.subtitle,
          lunarLabel: lunar.fullLabel,
          heritageKeyword: mk.heritageKeyword,
          isTombSweepingOccasion: mk.isTombSweepingOccasion,
          isCommon: true,
        ));
      }
    }

    // 3. Standalone Custom Events
    for (final ev in _customEvents) {
      if (ev.occursOn(solar)) {
        final type = ev.isClanAnniversary
            ? CalendarSourceType.anniversary
            : CalendarSourceType.event;
        if (matches(ev.spaceOwner, type)) {
          items.add(UnifiedCalendarItem(
            id: 'u_ev_${ev.id}',
            sourceId: ev.id,
            sourceType: type,
            space: ev.spaceOwner,
            date: date,
            title:
                ev.timeLabel.isEmpty ? ev.title : '${ev.startTime} ${ev.title}',
            subtitle: _eventSubtitle(ev),
            lunarLabel: ev.lunarLabelOn(solar),
            familySide: ev.isClanAnniversary && ev.spaceOwner == AppSpace.clan
                ? (spaceSettings(AppSpace.clan).clanSide.isEmpty
                    ? null
                    : spaceSettings(AppSpace.clan).clanSide)
                : null,
          ));
        }
      }
    }

    // 4. Recurring Bills (monthly due day)
    final lastDayOfMonth = DateTime(date.year, date.month + 1, 0).day;
    for (final bill in _recurringBills) {
      final effectiveDay = bill.dueDayOfMonth.clamp(1, lastDayOfMonth);
      if (date.day == effectiveDay &&
          matches(bill.spaceOwner, CalendarSourceType.finance)) {
        final paid = bill.paidIn(date);
        items.add(UnifiedCalendarItem(
          id: 'u_bill_${bill.id}_${date.year}_${date.month}',
          sourceId: bill.id,
          sourceType: CalendarSourceType.finance,
          space: bill.spaceOwner,
          date: date,
          title: appL10n.calItemBillDue(bill.title),
          subtitle: paid
              ? appL10n.calItemBillPaidThisMonth
              : appL10n.calItemBillMonthlyOn(bill.dueDayOfMonth),
          isCompleted: paid,
          amountVnd: bill.estimatedAmount.toDouble(),
        ));
      }
    }

    // 5. Loan Payment Deadlines
    for (final loan in _loans) {
      final paid = isLoanPaidOnDate(loan, date, now: now);
      if (loan.isSettled && !paid) continue;
      final parsedDue = parseDdMmYyyy(loan.dueDate);
      final dueDayMatch = loan.dueDay > 0
          ? date.day == loan.dueDay.clamp(1, lastDayOfMonth)
          : (parsedDue != null && isSameDay(parsedDue, date));
      if (dueDayMatch && matches(loan.spaceOwner, CalendarSourceType.finance)) {
        items.add(UnifiedCalendarItem(
          id: 'u_loan_${loan.id}_${date.year}_${date.month}',
          sourceId: loan.id,
          sourceType: CalendarSourceType.finance,
          space: loan.spaceOwner,
          date: date,
          title: appL10n.calItemInstallment(loan.title),
          subtitle: loan.lender,
          isCompleted: paid,
          amountVnd: loan.monthlyPayment.toDouble(),
        ));
      }
    }

    // 6. Vaccine Shots (Health)
    for (final shot in _vaccines) {
      final dt = parseDdMmYyyy(shot.scheduledDate);
      if (dt != null &&
          isSameDay(dt, date) &&
          matches(shot.spaceOwner, CalendarSourceType.health)) {
        items.add(UnifiedCalendarItem(
          id: 'u_vac_${shot.id}',
          sourceId: shot.id,
          sourceType: CalendarSourceType.health,
          space: shot.spaceOwner,
          date: date,
          title: appL10n.calItemVaccine(shot.name),
          subtitle: '${shot.memberName} • ${shot.clinicNote}',
          isCompleted: shot.completed,
        ));
      }
    }

    // 6b. Follow-up visits (tái khám)
    if (matches(AppSpace.family, CalendarSourceType.health)) {
      for (final v in _medicalVisits) {
        final dt = parseDdMmYyyy(v.nextVisit);
        if (dt == null || !isSameDay(dt, date)) continue;
        items.add(UnifiedCalendarItem(
          id: 'u_revisit_${v.id}',
          sourceId: v.id,
          sourceType: CalendarSourceType.health,
          space: AppSpace.family,
          date: date,
          title: appL10n.calItemRevisit(v.personName),
          subtitle: [
            if (v.place.isNotEmpty) v.place,
            if (v.diagnosis.isNotEmpty) v.diagnosis
          ].join(' • '),
        ));
      }
    }

    // 7. Exam Schedules (Education)
    for (final exam in _examSchedules) {
      final dt = parseDdMmYyyy(exam.examDate);
      if (dt != null &&
          isSameDay(dt, date) &&
          matches(exam.spaceOwner, CalendarSourceType.education)) {
        items.add(UnifiedCalendarItem(
          id: 'u_exam_${exam.id}',
          sourceId: exam.id,
          sourceType: CalendarSourceType.education,
          space: exam.spaceOwner,
          date: date,
          title: exam.title,
          subtitle: '${exam.studentName} • ${exam.notes}',
        ));
      }
    }

    // 8. Vehicle Inspection & Insurance Deadlines
    for (final v in _vehicles) {
      final insp = v.kindInfo.isCar ? parseDdMmYyyy(v.inspectionDue) : null;
      final road = v.kindInfo.isCar ? parseDdMmYyyy(v.roadFeeDue) : null;
      if (road != null &&
          isSameDay(road, date) &&
          matches(v.spaceOwner, CalendarSourceType.vehicle)) {
        items.add(UnifiedCalendarItem(
          id: 'u_veh_road_${v.id}',
          sourceId: v.id,
          sourceType: CalendarSourceType.vehicle,
          space: v.spaceOwner,
          date: date,
          title: appL10n.calItemRoadFee(v.name, v.plate),
          subtitle: appL10n.calItemRoadFeeSub,
        ));
      }
      final rent = batteryRentDue(v, now: date);
      if (rent != null &&
          isSameDay(rent, date) &&
          matches(v.spaceOwner, CalendarSourceType.vehicle)) {
        items.add(UnifiedCalendarItem(
          id: 'u_veh_rent_${v.id}_${date.year}_${date.month}',
          sourceId: v.id,
          sourceType: CalendarSourceType.vehicle,
          space: v.spaceOwner,
          date: date,
          title: appL10n.calItemBatteryRent(v.name),
          subtitle: formatVnd(v.batteryRent),
        ));
      }
      if (insp != null &&
          isSameDay(insp, date) &&
          matches(v.spaceOwner, CalendarSourceType.vehicle)) {
        items.add(UnifiedCalendarItem(
          id: 'u_veh_insp_${v.id}',
          sourceId: v.id,
          sourceType: CalendarSourceType.vehicle,
          space: v.spaceOwner,
          date: date,
          title: appL10n.calItemInspection(v.name, v.plate),
          subtitle: appL10n.calItemInspectionSub,
        ));
      }
      final ins = parseDdMmYyyy(v.insuranceDue);
      if (ins != null &&
          isSameDay(ins, date) &&
          matches(v.spaceOwner, CalendarSourceType.vehicle)) {
        items.add(UnifiedCalendarItem(
          id: 'u_veh_ins_${v.id}',
          sourceId: v.id,
          sourceType: CalendarSourceType.vehicle,
          space: v.spaceOwner,
          date: date,
          title: appL10n.calItemInsurance(v.name, v.plate),
          subtitle: appL10n.calItemInsuranceSub,
        ));
      }
    }

    // 9. Household Tasks & To-dos (due date, weekday repeat, hourly repeat)
    for (final task in _tasks) {
      final dt = parseDdMmYyyy(task.dueDate);
      final matchesRecurrence = task.occursOnDate(date, dt);
      if (matchesRecurrence &&
          matches(task.spaceOwner, CalendarSourceType.task)) {
        final assigneeLabel =
            resolveMemberNames(task.assigneeIds, task.assignee);
        items.add(UnifiedCalendarItem(
          id: 'u_task_${task.id}_${date.year}_${date.month}_${date.day}',
          sourceId: task.id,
          sourceType: CalendarSourceType.task,
          space: task.spaceOwner,
          date: date,
          title: task.title,
          subtitle: '$assigneeLabel • ${task.scheduleSummary}',
          isCompleted: task.isCompletedAt(isSameDay(date, now) ? now : date),
        ));
      }
    }

    // 10a. Plan steps on their due day.
    for (final plan in _plans) {
      if (plan.closed || !matches(plan.spaceOwner, CalendarSourceType.plan))
        continue;
      for (final st in plan.steps) {
        final d = parseDdMmYyyy(st.dueDate);
        if (d == null || !isSameDay(d, date)) continue;
        final who = resolveMemberName(st.assigneeId, st.assignee);
        items.add(UnifiedCalendarItem(
          id: 'u_pstep_${st.id}',
          sourceId: plan.id,
          sourceType: CalendarSourceType.plan,
          space: plan.spaceOwner,
          date: date,
          title: st.title,
          subtitle: '${plan.title}${who.isNotEmpty ? ' • $who' : ''}',
          isCompleted: st.done,
        ));
      }
    }

    // 10. Family / Clan Plans (start & end dates)
    for (final plan in _plans) {
      final start = parseDdMmYyyy(plan.startDate);
      final end = parseDdMmYyyy(plan.endDate);
      if (matches(plan.spaceOwner, CalendarSourceType.plan)) {
        final leaderName = resolveMemberName(plan.leaderId, plan.leader);
        final planDone = plan.closed ||
            (plan.steps.isNotEmpty &&
                plan.completedSteps == plan.steps.length);
        if (start != null && isSameDay(start, date)) {
          items.add(UnifiedCalendarItem(
            id: 'u_plan_start_${plan.id}',
            sourceId: plan.id,
            sourceType: CalendarSourceType.plan,
            space: plan.spaceOwner,
            date: date,
            title: appL10n.calItemPlanStart(plan.title),
            subtitle: appL10n.calItemPlanLeader(
                leaderName, plan.completedSteps, plan.steps.length),
            isCompleted: planDone,
          ));
        } else if (end != null && isSameDay(end, date)) {
          items.add(UnifiedCalendarItem(
            id: 'u_plan_end_${plan.id}',
            sourceId: plan.id,
            sourceType: CalendarSourceType.plan,
            space: plan.spaceOwner,
            date: date,
            title: appL10n.calItemPlanEnd(plan.title),
            subtitle: appL10n.calItemPlanLeader(
                leaderName, plan.completedSteps, plan.steps.length),
            isCompleted: planDone,
          ));
        }
      }
    }

    // 11. Paper expiry and the 90/30-day reminders (DEC-014)
    if (PlatformCapabilities.canAccessVault) {
      for (final d in _vaultDocs) {
        final exp = parseDdMmYyyy(d.expiryDate);
        if (exp == null) continue;
        final space = ownerCodeToSpace(d.spaceOwner);
        if (!matches(space, CalendarSourceType.event)) continue;
        final left = daysBetween(date, exp);
        if (left == 0 || docExpiryRemindDays.contains(left)) {
          items.add(UnifiedCalendarItem(
            id: 'u_docexp_${d.id}_$left',
            sourceId: d.id,
            sourceType: CalendarSourceType.event,
            space: space,
            date: date,
            title: left == 0
                ? appL10n.calItemDocExpired(d.title)
                : appL10n.calItemDocExpiresIn(left, d.title),
            subtitle: appL10n.calItemDocSub(d.type, d.expiryDate),
          ));
        }
      }
    }

    // 12. Extra classes and school runs by weekday (DEC-013)
    if (matches(AppSpace.family, CalendarSourceType.education)) {
      for (final c in classesOn(date)) {
        items.add(UnifiedCalendarItem(
          id: 'u_class_${c.id}_${date.year}_${date.month}_${date.day}',
          sourceId: c.id,
          sourceType: CalendarSourceType.education,
          space: AppSpace.family,
          date: date,
          title:
              '${c.time.isEmpty ? '' : '${c.time} '}${c.subject}: ${c.personName}',
          subtitle: [
            if (c.place.isNotEmpty) c.place,
            if (c.driver.isNotEmpty) appL10n.eduDriverLine(c.driver),
          ].join(' • '),
        ));
      }
    }

    final frozen = List<UnifiedCalendarItem>.unmodifiable(items);
    _calendarCache[cacheKey] = frozen;
    return frozen;
  }

  List<UnifiedCalendarItem> unifiedEventsInRange(
    DateTime start,
    DateTime end, {
    AppSpace? spaceFilter,
    CalendarSourceType? typeFilter,
  }) {
    final result = <UnifiedCalendarItem>[];
    var cursor = dateOnly(start);
    final endDay = dateOnly(end);
    while (!cursor.isAfter(endDay)) {
      result.addAll(unifiedEventsForDate(
        cursor,
        spaceFilter: spaceFilter,
        typeFilter: typeFilter,
      ));
      cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
    }
    return result;
  }

  List<UnifiedCalendarItem> todayUnifiedItems({AppSpace? spaceFilter}) =>
      unifiedEventsForDate(hubNow(), spaceFilter: spaceFilter);

  List<UnifiedCalendarItem> upcomingUnifiedItems({
    int days = 7,
    AppSpace? spaceFilter,
  }) {
    final now = hubNow();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    return unifiedEventsInRange(
      tomorrow,
      DateTime(tomorrow.year, tomorrow.month, tomorrow.day + days - 1),
      spaceFilter: spaceFilter,
    );
  }

  /// Backwards-compatible per-date custom/anniversary event query.
  List<CustomCalendarEvent> eventsForDate(SolarDate date) {
    final results = <CustomCalendarEvent>[];
    for (final ev in _customEvents) {
      if (ev.occursOn(date)) results.add(ev);
    }

    final lunar = VietnameseLunarCalendar.solarToLunar(date);
    for (final m in genealogy.members) {
      for (final occ in anniversaryOccurrencesOn(m, date)) {
        final why = anniversaryNote(m, occ);
        final note =
            m.biography.isNotEmpty ? m.biography : appL10n.calAnnivAutoNote;
        results.add(CustomCalendarEvent(
          id: 'anniv_${VietnameseLunarCalendar.anniversaryOccurrenceKey(m.id, occ)}',
          title: anniversaryTitle(m, occ),
          solarDate: date,
          lunarLabel:
              appL10n.calAnnivLunarAtHall(FamilyHubState._lunarDayMonth(m)),
          isClanAnniversary: true,
          branch: m.branch,
          note: why == null ? note : '$why. $note',
          isEditable: false,
          spaceOwner: AppSpace.clan,
        ));
      }
    }

    if (VietnameseLunarCalendar.isFullOrNewMoon(lunar)) {
      results.add(CustomCalendarEvent(
        id: 'moon_${date.year}_${date.month}_${date.day}',
        title: lunar.day == 15
            ? appL10n.markerLunarFullTitle(lunar.month)
            : appL10n.markerLunarFirstTitle(lunar.month),
        solarDate: date,
        lunarLabel: lunar.fullLabel,
        isClanAnniversary: false,
        branch: appL10n.commonLunarCalendar,
        note: appL10n.calMoonNote,
        isEditable: false,
        spaceOwner: AppSpace.clan,
      ));
    }

    return results;
  }

  /// Bên Nội / Bên Ngoại / Nhà thông gia of a family-tree person, seen
  /// from me (DEC-005).
  String familySideOf(ClanMember m) {
    switch (m.side) {
      case 'MATERNAL':
        return 'ngoai';
      case 'SPOUSE':
        return 'thongGia';
      default:
        final clanSide = spaceSettings(AppSpace.clan).clanSide;
        return clanSide.isEmpty ? 'noi' : clanSide;
    }
  }

  Set<String> _directLineIds() {
    if (_directLineCache != null && _directLineRev == _stateRevision) {
      return _directLineCache!;
    }
    _directLineRev = _stateRevision;
    return _directLineCache = _computeDirectLineIds();
  }

  ClanMember? _privacyAnchorMember() {
    final actorId = actorPersonIdFor(AppSpace.clan);
    if (actorId.isNotEmpty) {
      final found = genealogy.findMember(actorId);
      if (found != null) return found;
    }
    if (isClanCloudBound) return null;
    return genealogy.egoMember;
  }

  static bool _isValidLunarMonthDay(int? day, int? month) =>
      day != null && month != null && day >= 1 && day <= 30 && month >= 1 && month <= 12;

  Set<String> _computeDirectLineIds() {
    final ego = _privacyAnchorMember();
    if (ego == null) return const {};
    final byId = {for (final m in genealogy.members) m.id: m};
    final ancestors = <String>[];
    var cur = ego.parentId;
    while (cur != null && byId.containsKey(cur) && !ancestors.contains(cur)) {
      ancestors.add(cur);
      cur = byId[cur]!.parentId;
    }
    final out = <String>{...ancestors};
    // Siblings of each ancestor (children of the ancestor's parent).
    for (final a in ancestors) {
      final p = byId[a]!.parentId;
      if (p == null) continue;
      for (final m in genealogy.members) {
        if (m.parentId == p) out.add(m.id);
      }
    }
    // Founder: the earliest generation in the tree.
    if (genealogy.members.isNotEmpty) {
      final minGen = genealogy.members
          .map((m) => m.generation)
          .reduce((a, b) => a < b ? a : b);
      for (final m in genealogy.members) {
        if (m.generation == minGen) out.add(m.id);
      }
    }
    return out;
  }

  /// Close family on the tree (DEC-006): my parents and grandparents and
  /// everyone descending from my grandparents (siblings, cô dì chú bác,
  /// cousins…), plus my own descendants.
  Set<String> closeFamilyIds() {
    final ego = _privacyAnchorMember();
    if (ego == null) return const {};
    final byId = {for (final m in genealogy.members) m.id: m};
    final roots = <String>{ego.id};
    var cur = ego.parentId;
    for (var depth = 0; depth < 2 && cur != null; depth++) {
      roots.add(cur);
      cur = byId[cur]?.parentId;
    }
    final children = <String, List<String>>{};
    for (final m in genealogy.members) {
      if (m.parentId != null) {
        children.putIfAbsent(m.parentId!, () => []).add(m.id);
      }
    }
    final out = <String>{...roots};
    final stack = [...roots];
    while (stack.isNotEmpty) {
      final id = stack.removeLast();
      for (final c in children[id] ?? const <String>[]) {
        if (out.add(c)) stack.add(c);
      }
    }
    // Spouses of close family are close too.
    for (final m in genealogy.members) {
      if (m.spouseId != null && out.contains(m.spouseId)) out.add(m.id);
    }
    return out;
  }

  /// Whether I may see this person's phone and address (DEC-006): myself,
  /// my own family space, close family on the tree, or they share it with
  /// the whole clan.
  bool canSeeContactOf(String personId) {
    if (personId == actorPersonIdFor(AppSpace.family) ||
        personId == actorPersonIdFor(AppSpace.clan) ||
        personId == currentActorPersonId) {
      return true;
    }
    final inMyFamily = spaceSettings(AppSpace.family)
        .members
        .any((m) => m.effectivePersonId == personId);
    if (inMyFamily) return true;
    final tree = genealogy.findMember(personId);
    if (tree == null) return true; // not a clan record: family data
    if (tree.shareContactWithClan) return true;
    return closeFamilyIds().contains(personId);
  }

  /// Whether a giỗ is reminded under the clan's scope setting (DEC-005).
  bool isAnniversaryInScope(ClanMember m) {
    final scope = spaceSettings(AppSpace.clan).anniversaryScope;
    if (scope >= 3) return true;
    if (_directLineIds().contains(m.id)) return true;
    if (scope == 2) {
      final ego = _privacyAnchorMember();
      return ego != null && m.branch == ego.branch;
    }
    return false;
  }

  /// Ngày cúng giỗ gần nhất (từ hôm nay trở đi) trong phạm vi nhắc, theo
  /// nếp giỗ của họ.
  NextAnniversary? getNextAnniversary(DateTime referenceDate) {
    final today = dateOnly(referenceDate);
    final custom = anniversaryCustom;
    NextAnniversary? best;

    for (final m in genealogy.members) {
      if (!isAnniversaryInScope(m)) continue;
      if (!m.isAlive && _isValidLunarMonthDay(m.deathLunarDay, m.deathLunarMonth)) {
        final occ = nextAnniversaryOccurrences(
          m.deathLunarDay!,
          m.deathLunarMonth!,
          m.deathLunarLeap,
          today,
          custom,
        ).where((o) => !o.solar.toDateTime().isBefore(today)).firstOrNull;
        if (occ == null) continue;
        final diff =
            daysBetween(today, occ.solar.toDateTime());
        if (best == null || diff < best.daysUntil) {
          best = (
            member: m,
            solarDate: occ.solar,
            daysUntil: diff,
            occurrence: occ,
          );
        }
      }
    }
    return best;
  }

  /// Mọi giỗ trong phạm vi nhắc có ngày cúng từ hôm nay tới [withinDays]
  /// ngày sau, mỗi người một lần (ngày cúng sớm nhất), gần trước. Hai giỗ
  /// rơi cùng ngày thì giữ thứ tự trong gia phả.
  List<NextAnniversary> upcomingAnniversaries(
    DateTime referenceDate, {
    required int withinDays,
  }) {
    final today = dateOnly(referenceDate);
    final custom = anniversaryCustom;
    final found = <({int order, NextAnniversary item})>[];
    var order = 0;
    for (final m in genealogy.members) {
      order++;
      if (!isAnniversaryInScope(m)) continue;
      if (m.isAlive || !_isValidLunarMonthDay(m.deathLunarDay, m.deathLunarMonth)) {
        continue;
      }
      final occ = nextAnniversaryOccurrences(
        m.deathLunarDay!,
        m.deathLunarMonth!,
        m.deathLunarLeap,
        today,
        custom,
      ).where((o) => !o.solar.toDateTime().isBefore(today)).firstOrNull;
      if (occ == null) continue;
      final diff =
          daysBetween(today, occ.solar.toDateTime());
      if (diff > withinDays) continue;
      found.add((
        order: order,
        item: (member: m, solarDate: occ.solar, daysUntil: diff, occurrence: occ),
      ));
    }
    found.sort((a, b) {
      final byDay = a.item.daysUntil.compareTo(b.item.daysUntil);
      return byDay != 0 ? byDay : a.order.compareTo(b.order);
    });
    return [for (final f in found) f.item];
  }

  /// Nếp giỗ của họ (DEC-036). Giỗ chỉ có trong gia phả của họ.
  AnniversaryCustom get anniversaryCustom =>
      spaceSettings(AppSpace.clan).anniversaryCustom;

  /// Quản trị họ và Ban lễ nghi đổi được nếp giỗ.
  bool get canEditAnniversaryCustom => hasClanDuty(ClanDuty.rites);

  /// Đổi nếp giỗ của họ; không có quyền thì không làm gì.
  void setAnniversaryCustom({
    AnniversaryLeapRule? leapRule,
    AnniversaryObserve? observe,
  }) {
    if (!canEditAnniversaryCustom) return;
    final cfg = spaceSettings(AppSpace.clan);
    updateSpaceSettings(cfg.copyWith(
      anniversaryLeapRule: leapRule?.name,
      anniversaryObserve: observe?.name,
    ));
  }

  /// Các ngày cúng giỗ của [m] rơi đúng [solar], theo nếp giỗ của họ.
  List<AnniversaryOccurrence> anniversaryOccurrencesOn(
    ClanMember m,
    SolarDate solar,
  ) {
    if (m.isAlive || !_isValidLunarMonthDay(m.deathLunarDay, m.deathLunarMonth)) {
      return const [];
    }
    final lunarYear = VietnameseLunarCalendar.solarToLunar(solar).year;
    final custom = anniversaryCustom;
    // Năm âm sau: tiên thường của giỗ mùng 1 Tết rơi vào cuối năm âm trước.
    return [
      for (final y in [lunarYear, lunarYear + 1])
        ...anniversaryOccurrences(m.deathLunarDay!, m.deathLunarMonth!,
            m.deathLunarLeap, y, custom),
    ].where((o) => o.solar == solar).toList();
  }

  /// Tên của một ngày cúng: "Giỗ …" hay "Tiên thường: giỗ …".
  String anniversaryTitle(ClanMember m, AnniversaryOccurrence occurrence) =>
      occurrence.isEve
          ? appL10n.calAnnivEveOf(m.relation, m.name)
          : appL10n.commonAnniversaryOf(m.relation, m.name);

  /// Vì sao ngày cúng này khác ngày mất trong gia phả, hoặc null.
  String? anniversaryNote(ClanMember m, AnniversaryOccurrence occurrence) {
    final month = m.deathLunarMonth ?? 0;
    final parts = <String>[
      if (occurrence.isEve) appL10n.annivNoteEve,
      for (final n in occurrence.notes)
        switch (n) {
          AnniversaryNote.shortMonth => appL10n.annivNoteShortMonth,
          AnniversaryNote.leapAsRegular =>
            appL10n.annivNoteLeapAsRegular(month),
          AnniversaryNote.leapThisYear => appL10n.annivNoteLeapThisYear(month),
        },
    ];
    return parts.isEmpty ? null : parts.join('. ');
  }
}
