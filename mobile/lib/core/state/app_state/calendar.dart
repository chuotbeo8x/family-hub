part of '../app_state.dart';

/// Lịch chung: gom việc, hạn, giỗ, sự kiện của mọi khu vực theo ngày; nhắc sự kiện
/// trên máy; họ gần (dùng cho giỗ trong phạm vi và quyền xem số điện thoại).
extension FamilyHubCalendar on FamilyHubState {
  List<CustomCalendarEvent> get customEvents =>
      List.unmodifiable(_customEvents);

  void addCustomEvent(CustomCalendarEvent event) {
    final e = event.id.isEmpty
        ? CustomCalendarEvent.fromJson({
            ...event.toJson(),
            'id': _newUniqueId('ev', _customEvents.map((x) => x.id)),
          })
        : event;
    _customEvents.add(e);
    if (!isExploreMode && eventReminderTime(e) != null) {
      unawaited(requestNotificationPermissionIfNeeded());
    }
    unawaited(_scheduleEventReminder(e));
    _commit();
  }

  void updateCustomEvent(CustomCalendarEvent updated) {
    final idx = _customEvents.indexWhere((e) => e.id == updated.id);
    if (idx != -1) {
      _customEvents[idx] = updated;
      if (!isExploreMode && eventReminderTime(updated) != null) {
        unawaited(requestNotificationPermissionIfNeeded());
      }
      unawaited(_scheduleEventReminder(updated));
      _commit();
    }
  }

  String _eventSubtitle(CustomCalendarEvent ev) {
    final t = [
      if (ev.timeLabel.isNotEmpty) ev.timeLabel,
      if (ev.place.isNotEmpty) ev.place,
      if (ev.attendeeNames.isNotEmpty) ev.attendeeNames.join(', '),
      if (ev.endDate != null)
        appL10n.healthUntil(
            '${ev.endDate!.day.toString().padLeft(2, '0')}/${ev.endDate!.month.toString().padLeft(2, '0')}'),
      if (ev.note.isNotEmpty) ev.note,
    ].join(' • ');
    return t.isEmpty ? ev.branch : t;
  }

  /// Next day (from [from]) the event happens, within about a year.
  DateTime? nextEventDay(CustomCalendarEvent ev, DateTime from) {
    final start = DateTime(from.year, from.month, from.day);
    for (var i = 0; i <= 400; i++) {
      final d = start.add(Duration(days: i));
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
      from = day.add(const Duration(days: 1));
    }
    return null;
  }

  Future<void> _scheduleEventReminder(CustomCalendarEvent ev) async {
    if (isExploreMode) return;
    final id = FamilyHubState._eventAlarmId(ev.id);
    try {
      await alarmService.cancelReminder(id);
    } catch (_) {}
    final at = eventReminderTime(ev);
    if (at == null) return;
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
    _customEvents.removeWhere((e) => e.id == id);
    alarmService.cancelReminder(FamilyHubState._eventAlarmId(id));
    _commit();
  }

  /// Aggregates all scheduled items across every space and module for a date.
  /// Past due and not done: one-time tasks, this month's bills, loan
  /// installments, vaccines, vehicle inspections.
  bool isCalendarItemOverdue(UnifiedCalendarItem it, [DateTime? now]) {
    final t = now ?? hubNow();
    final today = DateTime(t.year, t.month, t.day);
    if (it.isCompleted || !it.date.isBefore(today)) return false;
    if (it.id.startsWith('u_bill_')) {
      return it.date.year == today.year && it.date.month == today.month;
    }
    if (it.id.startsWith('u_loan_') ||
        it.id.startsWith('u_vac_') ||
        it.id.startsWith('u_veh_insp_') ||
        it.id.startsWith('u_pstep_')) {
      return true;
    }
    if (it.id.startsWith('u_task_')) {
      for (final task in _tasks) {
        if (task.id == it.sourceId) return task.recurrence == 'Một lần';
      }
    }
    return false;
  }

  /// Overdue items of the last [days] days, oldest first.
  List<UnifiedCalendarItem> overdueCalendarItems(
      {AppSpace? spaceFilter, int days = 30, DateTime? now}) {
    final t = now ?? hubNow();
    final today = DateTime(t.year, t.month, t.day);
    final out = <UnifiedCalendarItem>[];
    for (var i = days; i >= 1; i--) {
      final d = today.subtract(Duration(days: i));
      for (final it in unifiedEventsForDate(d, spaceFilter: spaceFilter)) {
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
    final date = DateTime(rawDate.year, rawDate.month, rawDate.day);
    final cacheKey =
        '${date.year}-${date.month}-${date.day}-${spaceFilter?.name ?? 'all'}-${typeFilter?.name ?? 'all'}-${PlatformCapabilities.canAccessVault}';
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
        if (!m.isAlive &&
            m.deathLunarDay != null &&
            m.deathLunarMonth != null) {
          final annivSolar = VietnameseLunarCalendar.getDeathAnniversarySolar(
            m.deathLunarDay!,
            m.deathLunarMonth!,
            m.deathLunarLeap,
            lunar.year,
          );
          if (annivSolar == solar) {
            items.add(UnifiedCalendarItem(
              id: 'u_anniv_${VietnameseLunarCalendar.anniversaryOccurrenceKey(m.id, solar)}',
              sourceId: m.id,
              sourceType: CalendarSourceType.anniversary,
              space: AppSpace.clan,
              date: date,
              title: appL10n.commonAnniversaryOf(m.relation, m.name),
              subtitle: m.biography.isNotEmpty
                  ? m.biography
                  : appL10n.calAnnivClanSub(m.branch),
              lunarLabel:
                  appL10n.calLunarDateLabel(FamilyHubState._lunarDayMonth(m)),
              heritageKeyword: 'Giỗ', // l10n-ignore: matched keyword
              burialMemberId: m.id,
              familySide: familySideOf(m),
            ));
          }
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
        items.add(UnifiedCalendarItem(
          id: 'u_bill_${bill.id}_${date.year}_${date.month}',
          sourceId: bill.id,
          sourceType: CalendarSourceType.finance,
          space: bill.spaceOwner,
          date: date,
          title: appL10n.calItemBillDue(bill.title),
          subtitle: bill.paidThisMonth
              ? appL10n.calItemBillPaidThisMonth
              : appL10n.calItemBillMonthlyOn(bill.dueDayOfMonth),
          isCompleted: bill.paidThisMonth,
          amountVnd: bill.estimatedAmount.toDouble(),
        ));
      }
    }

    // 5. Loan Payment Deadlines
    for (final loan in _loans) {
      final due = FamilyHubState.parseDdMmYyyy(loan.dueDate);
      if (due != null &&
          FamilyHubState._isSameDay(due, date) &&
          matches(loan.spaceOwner, CalendarSourceType.finance)) {
        items.add(UnifiedCalendarItem(
          id: 'u_loan_${loan.id}',
          sourceId: loan.id,
          sourceType: CalendarSourceType.finance,
          space: loan.spaceOwner,
          date: date,
          title: appL10n.calItemInstallment(loan.title),
          subtitle: loan.lender,
          isCompleted: loan.paidThisMonth,
          amountVnd: loan.monthlyPayment.toDouble(),
        ));
      }
    }

    // 6. Vaccine Shots (Health)
    for (final shot in _vaccines) {
      final dt = FamilyHubState.parseDdMmYyyy(shot.scheduledDate);
      if (dt != null &&
          FamilyHubState._isSameDay(dt, date) &&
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
        final dt = FamilyHubState.parseDdMmYyyy(v.nextVisit);
        if (dt == null || !FamilyHubState._isSameDay(dt, date)) continue;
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
      final dt = FamilyHubState.parseDdMmYyyy(exam.examDate);
      if (dt != null &&
          FamilyHubState._isSameDay(dt, date) &&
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
      final insp = v.kindInfo.isCar ? FamilyHubState.parseDdMmYyyy(v.inspectionDue) : null;
      final road = v.kindInfo.isCar ? FamilyHubState.parseDdMmYyyy(v.roadFeeDue) : null;
      if (road != null &&
          FamilyHubState._isSameDay(road, date) &&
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
          FamilyHubState._isSameDay(rent, date) &&
          matches(v.spaceOwner, CalendarSourceType.vehicle)) {
        items.add(UnifiedCalendarItem(
          id: 'u_veh_rent_${v.id}',
          sourceId: v.id,
          sourceType: CalendarSourceType.vehicle,
          space: v.spaceOwner,
          date: date,
          title: appL10n.calItemBatteryRent(v.name),
          subtitle: formatVnd(v.batteryRent),
        ));
      }
      if (insp != null &&
          FamilyHubState._isSameDay(insp, date) &&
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
      final ins = FamilyHubState.parseDdMmYyyy(v.insuranceDue);
      if (ins != null &&
          FamilyHubState._isSameDay(ins, date) &&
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
      final dt = FamilyHubState.parseDdMmYyyy(task.dueDate);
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
          isCompleted: task.isCompletedAt(),
        ));
      }
    }

    // 10a. Plan steps on their due day.
    for (final plan in _plans) {
      if (plan.closed || !matches(plan.spaceOwner, CalendarSourceType.plan))
        continue;
      for (final st in plan.steps) {
        final d = FamilyHubState.parseDdMmYyyy(st.dueDate);
        if (d == null || !FamilyHubState._isSameDay(d, date)) continue;
        items.add(UnifiedCalendarItem(
          id: 'u_pstep_${st.id}',
          sourceId: plan.id,
          sourceType: CalendarSourceType.plan,
          space: plan.spaceOwner,
          date: date,
          title: st.title,
          subtitle:
              '${plan.title}${st.assignee.isNotEmpty ? ' • ${resolveMemberName(st.assigneeId, st.assignee)}' : ''}',
          isCompleted: st.done,
        ));
      }
    }

    // 10. Family / Clan Plans (start & end dates)
    for (final plan in _plans) {
      final start = FamilyHubState.parseDdMmYyyy(plan.startDate);
      final end = FamilyHubState.parseDdMmYyyy(plan.endDate);
      if (matches(plan.spaceOwner, CalendarSourceType.plan)) {
        if (start != null && FamilyHubState._isSameDay(start, date)) {
          items.add(UnifiedCalendarItem(
            id: 'u_plan_start_${plan.id}',
            sourceId: plan.id,
            sourceType: CalendarSourceType.plan,
            space: plan.spaceOwner,
            date: date,
            title: appL10n.calItemPlanStart(plan.title),
            subtitle:
                appL10n.calItemPlanLeader(
              plan.leader, plan.completedSteps, plan.steps.length),
            isCompleted: plan.steps.isNotEmpty &&
                plan.completedSteps == plan.steps.length,
          ));
        } else if (end != null && FamilyHubState._isSameDay(end, date)) {
          items.add(UnifiedCalendarItem(
            id: 'u_plan_end_${plan.id}',
            sourceId: plan.id,
            sourceType: CalendarSourceType.plan,
            space: plan.spaceOwner,
            date: date,
            title: appL10n.calItemPlanEnd(plan.title),
            subtitle:
                appL10n.calItemPlanLeader(
              plan.leader, plan.completedSteps, plan.steps.length),
            isCompleted: plan.steps.isNotEmpty &&
                plan.completedSteps == plan.steps.length,
          ));
        }
      }
    }

    // 11. Paper expiry and the 90/30-day reminders (DEC-014)
    if (PlatformCapabilities.canAccessVault) {
      for (final d in _vaultDocs) {
        final exp = FamilyHubState.parseDdMmYyyy(d.expiryDate);
        if (exp == null) continue;
        final space = ownerCodeToSpace(d.spaceOwner);
        if (!matches(space, CalendarSourceType.event)) continue;
        final left = FamilyHubState._calendarDayDiff(date, exp);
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
    var cursor = DateTime(start.year, start.month, start.day);
    final endDay = DateTime(end.year, end.month, end.day);
    while (!cursor.isAfter(endDay)) {
      result.addAll(unifiedEventsForDate(
        cursor,
        spaceFilter: spaceFilter,
        typeFilter: typeFilter,
      ));
      cursor = cursor.add(const Duration(days: 1));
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
    final tomorrow =
        DateTime(now.year, now.month, now.day).add(const Duration(days: 1));
    return unifiedEventsInRange(
      tomorrow,
      tomorrow.add(Duration(days: days - 1)),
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
      if (!m.isAlive && m.deathLunarDay != null && m.deathLunarMonth != null) {
        final solarForLunarYear =
            VietnameseLunarCalendar.getDeathAnniversarySolar(
          m.deathLunarDay!,
          m.deathLunarMonth!,
          m.deathLunarLeap,
          lunar.year,
        );
        if (solarForLunarYear == date) {
          results.add(CustomCalendarEvent(
            id: 'anniv_${VietnameseLunarCalendar.anniversaryOccurrenceKey(m.id, date)}',
            title: appL10n.commonAnniversaryOf(m.relation, m.name),
            solarDate: date,
            lunarLabel:
                appL10n.calAnnivLunarAtHall(FamilyHubState._lunarDayMonth(m)),
            isClanAnniversary: true,
            branch: m.branch,
            note: m.biography.isNotEmpty
                ? m.biography
                : appL10n.calAnnivAutoNote,
            isEditable: false,
            spaceOwner: AppSpace.clan,
          ));
        }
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

  Set<String> _computeDirectLineIds() {
    final ego = genealogy.egoMember;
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
    final ego = genealogy.egoMember;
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
      final ego = genealogy.egoMember;
      return ego != null && m.branch == ego.branch;
    }
    return false;
  }

  ({ClanMember member, SolarDate solarDate, int daysUntil})? getNextAnniversary(
    DateTime referenceDate,
  ) {
    final today =
        DateTime(referenceDate.year, referenceDate.month, referenceDate.day);
    ({ClanMember member, SolarDate solarDate, int daysUntil})? best;

    for (final m in genealogy.members) {
      if (!isAnniversaryInScope(m)) continue;
      if (!m.isAlive && m.deathLunarDay != null && m.deathLunarMonth != null) {
        final upcoming = VietnameseLunarCalendar.getUpcomingAnniversarySolar(
          m.deathLunarDay!,
          m.deathLunarMonth!,
          m.deathLunarLeap,
          today,
        );
        final diff = FamilyHubState._calendarDayDiff(today, upcoming.toDateTime());
        if (best == null || diff < best.daysUntil) {
          best = (member: m, solarDate: upcoming, daysUntil: diff);
        }
      }
    }
    return best;
  }
}
