part of '../app_state.dart';

/// Hộp thư: gom thông báo, đã đọc, hoãn nhắc, tắt theo loại, giờ yên tĩnh, dọn thông báo cũ.
extension FamilyHubInbox on FamilyHubState {
  String get currentActorPersonId {
    if (isAnyCloudBound) {
      return (_activeSpace == AppSpace.clan && isClanCloudBound)
          ? myClanPersonId
          : myPersonId;
    }
    if (_actingMemberId != null) {
      return actingMemberForSpace()?.effectivePersonId ?? myPersonId;
    }
    return myPersonId;
  }

  /// Mã người đại diện cho tài khoản trong từng không gian (`family` / `clan` / `personal`),
  /// độc lập với tab đang mở (`_activeSpace`).
  String actorPersonIdFor(AppSpace space) {
    if (space == AppSpace.clan && isClanCloudBound) return myClanPersonId;
    if (isAnyCloudBound) return myPersonId;
    if (_actingMemberId != null) {
      return actingMemberForSpace(space)?.effectivePersonId ??
          (space == AppSpace.clan ? myClanPersonId : myPersonId);
    }
    return space == AppSpace.clan ? myClanPersonId : myPersonId;
  }

  /// Dynamically aggregates actionable notifications from all modules + saved history.
  List<HubNotification> computeInboxNotifications({
    AppSpace? spaceFilter,
    bool unreadOnly = false,
    bool actionableOnly = false,
    DateTime? referenceTime,
  }) {
    final now = referenceTime ?? hubNow();
    final currentKey =
        '${now.year}-${now.month}-${now.day}-${now.hour}:${now.minute}';
    List<HubNotification> base;

    if (referenceTime == null &&
        _inboxCacheRevision == _stateRevision &&
        _inboxCacheCanAccessVault == PlatformCapabilities.canAccessVault &&
        _inboxCacheTimeKey == currentKey &&
        _cachedInboxNotifications != null) {
      base = _cachedInboxNotifications!;
    } else {
      final list = <HubNotification>[];
      // Late items go first within the same priority.
      final lateIds = <String>{};
      final nowIso = now.toIso8601String();

      bool isSnoozed(String id) {
        final raw = _snoozedNotificationUntilIso[id];
        if (raw == null) return false;
        final until = DateTime.tryParse(raw);
        return until != null && now.isBefore(until);
      }

      void addItem(HubNotification n) {
        if (_archivedNotificationIds.contains(n.id)) return;
        if (isSnoozed(n.id)) return;
        final isRead = n.isRead || _readNotificationIds.contains(n.id);
        list.add(n.copyWith(isRead: isRead));
      }

      // 0. SOS presses on this phone (latest 5): what happened and when.
      for (final e in _sosLog.take(5)) {
        final at = DateTime.tryParse(e.atIso) ?? now;
        final recent = now.difference(at).inHours < 24;
        final hhmm =
            formatHhMm(at.hour, at.minute);
        addItem(HubNotification(
          id: 'sos_${e.atIso}',
          space: AppSpace.family,
          priority: (!e.isTest && recent)
              ? NotificationPriority.p0Emergency
              : NotificationPriority.p2Reminder,
          category: NotificationCategory.security,
          title: e.isTest
              ? appL10n.notifSosTest(hhmm)
              : appL10n.notifSosPressed(hhmm),
          body: e.summary,
          createdAtIso: e.atIso,
          timeLabel: '${at.day}/${at.month} $hhmm',
          isRead: e.isTest,
        ));
      }

      // 1. P0 Emergency: Active Break-Glass 48h Vault Unlock Alert
      if (PlatformCapabilities.canAccessVault &&
          _emergencyGrant.isValidAt(now)) {
        final canManageBreakGlass = canManageVaultBreakGlass(AppSpace.family);
        addItem(HubNotification(
          id: 'live_break_glass',
          space: AppSpace.family,
          priority: NotificationPriority.p0Emergency,
          category: NotificationCategory.security,
          title: appL10n.notifBreakGlassTitle,
          body: appL10n.notifBreakGlassBody(
              _emergencyGrant.grantedToName,
              '${_emergencyGrant.expiresAt.hour}:${_emergencyGrant.expiresAt.minute.toString().padLeft(2, '0')}'),
          createdAtIso: nowIso,
          timeLabel: appL10n.notifActiveNow,
          actionType: canManageBreakGlass
              ? NotificationActionType.cancelBreakGlass
              : NotificationActionType.none,
          actionTargetId: canManageBreakGlass ? 'break_glass' : null,
          actionLabel: canManageBreakGlass ? appL10n.notifRevokeNow : null,
        ));
      }

      // 2. P1 Action: Pending ProfileClaimRequests (reviewers/admins only)
      for (final req in reviewableClaimRequests) {
        addItem(HubNotification(
          id: 'live_claim_${req.id}',
          space: req.spaceType,
          priority: NotificationPriority.p1Action,
          category: NotificationCategory.approval,
          title: appL10n.notifClaimTitle(req.targetPersonName),
          body: appL10n.notifClaimBody(req.requesterName, req.matchReason),
          createdAtIso: req.createdAtIso,
          timeLabel: appL10n.notifWaitingApproval,
          actionType: NotificationActionType.approveClaim,
          actionTargetId: req.id,
          actionLabel: appL10n.notifApproveNow,
        ));
      }

      // 3. P1/P2 Medicine Reminders (respects AppSettings.notifyMedicine)
      if (_appSettings.notifyMedicine) {
        final missed = missedDoses(now: now).map((d) => d.alarmId).toSet();
        for (final dose in dosesToday(now: now)) {
          if (isDoseTakenOn(dose, now)) continue;
          final late = missed.contains(dose.alarmId);
          final canMark = canMarkDose(dose);
          if (late) lateIds.add('live_med_${dose.alarmId}');
          addItem(HubNotification(
            id: 'live_med_${dose.alarmId}',
            space: dose.spaceOwner,
            priority: NotificationPriority.p1Action,
            category: NotificationCategory.medicine,
            title: late
                ? appL10n.notifMedMissed(
                    dose.memberName, dose.title, dose.timeLabel)
                : appL10n.notifMedReminder(dose.title, dose.timeLabel),
            body: late
                ? appL10n.notifMedMissedBody
                : '${dose.memberName} • ${dose.dosage}',
            createdAtIso: nowIso,
            timeLabel: appL10n.notifTimeToday(dose.timeLabel),
            actionType: canMark
                ? NotificationActionType.markMedicineTaken
                : NotificationActionType.none,
            actionTargetId: canMark ? dose.alarmId.toString() : null,
            actionLabel: canMark ? appL10n.notifMedTakenNow : null,
          ));
        }
      }

      // 4. P2 Upcoming Clan Death Anniversaries (respects AppSettings.notifyAnniversary)
      if (_appSettings.notifyAnniversary) {
        final remindBefore =
            spaceSettings(AppSpace.clan).anniversaryRemindDaysBefore;
        // Mọi giỗ sắp tới, không chỉ giỗ gần nhất: hai giỗ cùng tuần đều hiện.
        for (final nextAnniv in upcomingAnniversaries(now,
            withinDays: remindBefore + 14)) {
          final annivInvite = invitationForEventKey(
              'u_anniv_${VietnameseLunarCalendar.anniversaryOccurrenceKey(nextAnniv.member.id, nextAnniv.occurrence)}');
          final daysText = nextAnniv.daysUntil == 0
              ? appL10n.commonToday
              : appL10n.notifInDays(nextAnniv.daysUntil);
          addItem(HubNotification(
            id: 'live_anniv_${VietnameseLunarCalendar.anniversaryOccurrenceKey(nextAnniv.member.id, nextAnniv.occurrence)}',
            space: AppSpace.clan,
            priority: nextAnniv.daysUntil <= remindBefore
                ? NotificationPriority.p1Action
                : NotificationPriority.p2Reminder,
            category: NotificationCategory.anniversary,
            title: nextAnniv.daysUntil == 0
                ? (nextAnniv.occurrence.isEve
                    ? appL10n.notifAnnivEveToday(
                        nextAnniv.member.relation, nextAnniv.member.name)
                    : appL10n.notifAnnivToday(
                        nextAnniv.member.relation, nextAnniv.member.name))
                : appL10n.notifAnnivInDays(nextAnniv.daysUntil,
                    nextAnniv.member.relation, nextAnniv.member.name),
            body: appL10n.notifAnnivBody(nextAnniv.member.deathLunarLabel ?? '',
                nextAnniv.solarDate.formatted),
            createdAtIso: nowIso,
            timeLabel: daysText,
            // Points at the invitation for this giỗ when someone sent one.
            actionType: annivInvite == null
                ? NotificationActionType.none
                : NotificationActionType.openRsvp,
            actionTargetId: annivInvite?.id,
            actionLabel: annivInvite == null ? null : appL10n.msgAnswerInvitation,
          ));
        }
      }

      // 5. P2 Unpaid Recurring Bills (respects AppSettings.notifyBillsAndVehicles)
      if (_appSettings.notifyBillsAndVehicles) {
        // Only bills due within 3 days or late, not every unpaid one.
        for (final due in billsDue(now: now)) {
          final bill = due.bill;
          final amt = bill.lastPaidAmount > 0
              ? bill.lastPaidAmount
              : bill.estimatedAmount;
          if (due.daysLeft < 0) lateIds.add('live_bill_${bill.id}');
          final canPay = canEditFinance(bill.spaceOwner);
          addItem(HubNotification(
            id: 'live_bill_${bill.id}',
            space: bill.spaceOwner,
            priority: NotificationPriority.p2Reminder,
            category: NotificationCategory.finance,
            title: appL10n.notifBillTitle(bill.title),
            body: appL10n.notifBillBody(formatVnd(amt), bill.dueDayOfMonth),
            createdAtIso: nowIso,
            timeLabel: due.daysLeft < 0
                ? appL10n.notifOverdueDays(-due.daysLeft)
                : (due.daysLeft == 0
                    ? appL10n.notifDueToday
                    : appL10n.notifDaysLeft(due.daysLeft)),
            actionType: canPay
                ? NotificationActionType.markBillPaid
                : NotificationActionType.none,
            actionTargetId: canPay ? bill.id : null,
            actionLabel: canPay ? appL10n.commonPaid : null,
          ));
        }
        for (final due in loansDue(now: now)) {
          final l = due.loan;
          final dueDay = effectiveLoanDueDay(l);
          if (!l.isLend && due.daysLeft < 0) lateIds.add('live_loan_${l.id}');
          addItem(HubNotification(
            id: 'live_loan_${l.id}',
            space: l.spaceOwner,
            priority: NotificationPriority.p2Reminder,
            category: NotificationCategory.finance,
            title: l.isLend
                ? appL10n.notifLoanLendDue(l.lender, l.title)
                : (due.daysLeft < 0
                    ? appL10n.notifLoanOverdue(l.title)
                    : appL10n.notifLoanDaysLeft(due.daysLeft, l.title)),
            body: appL10n.notifLoanBody(formatVnd(l.monthlyPayment), dueDay,
                formatVnd(l.remainingAmount)),
            createdAtIso: nowIso,
            timeLabel: appL10n.notifDayOfMonth(dueDay),
          ));
        }
      }

      // 6. P2 Today's unfinished Household Tasks (respects AppSettings.notifyTasks)
      if (_appSettings.notifyTasks) {
        for (final task in todayTasks(now: now)) {
          if (task.isCompletedAt(now)) continue;
          final late = task.isOverdueAt(now, parseDdMmYyyy(task.dueDate));
          final canComplete = canCompleteTask(task, now: now);
          if (late) lateIds.add('live_task_${task.id}');
          addItem(HubNotification(
            id: 'live_task_${task.id}',
            space: task.spaceOwner,
            priority: NotificationPriority.p2Reminder,
            category: NotificationCategory.task,
            title: late
                ? appL10n.notifOverdueItem(task.dueDate, task.title)
                : appL10n.notifTaskTodo(task.title),
            body:
                '${resolveMemberNames(task.assigneeIds, task.assignee)} • ${task.scheduleSummary}',
            createdAtIso: nowIso,
            timeLabel: task.scheduleSummary,
            actionType: canComplete
                ? NotificationActionType.completeTask
                : NotificationActionType.none,
            actionTargetId: canComplete ? task.id : null,
            actionLabel: canComplete ? appL10n.commonCompleted : null,
          ));
        }
        for (final (plan, step) in planStepsDue(now: now)) {
          final late = parseDdMmYyyy(step.dueDate)!
              .isBefore(dateOnly(now));
          if (late) lateIds.add('live_pstep_${step.id}');
          addItem(HubNotification(
            id: 'live_pstep_${step.id}',
            space: plan.spaceOwner,
            priority: NotificationPriority.p2Reminder,
            category: NotificationCategory.task,
            title: late
                ? appL10n.notifOverdueItem(step.dueDate, step.title)
                : appL10n.notifPlanStep(step.title),
            body:
                '${plan.title}${step.assignee.isNotEmpty ? ' · ${resolveMemberName(step.assigneeId, step.assignee)}' : ''}',
            createdAtIso: nowIso,
            timeLabel: step.dueDate,
          ));
        }
      }

      // 5b. Events with a reminder (respects AppSettings.notifyInvitations).
      if (_appSettings.notifyInvitations) {
        for (final r in eventsToRemind(now)) {
          final ev = r.event;
          final when =
              isSameDay(r.day, now) ? appL10n.commonToday : '${r.day.day}/${r.day.month}';
          addItem(HubNotification(
            id: 'live_event_${ev.id}',
            space: ev.spaceOwner,
            priority: NotificationPriority.p2Reminder,
            category: NotificationCategory.task,
            title: appL10n.notifUpcoming(ev.title),
            body: [
              when,
              if (ev.timeLabel.isNotEmpty) ev.timeLabel,
              if (ev.place.isNotEmpty) ev.place
            ].join(' · '),
            createdAtIso: nowIso,
            timeLabel: when,
          ));
        }
      }

      // 6a. Vaccines 3 days ahead (and late ones), follow-up visits.
      if (_appSettings.notifyMedicine) {
        for (final v in upcomingHealth(now: now)) {
          addItem(HubNotification(
            id: 'live_health_${v.id}',
            space: v.space,
            priority: NotificationPriority.p2Reminder,
            category: NotificationCategory.medicine,
            title: v.title,
            body: v.body,
            createdAtIso: nowIso,
            timeLabel: v.date,
          ));
        }
      }

      // 6b. Care and asset reminders (DEC-013, DEC-014, DEC-016)
      if (_appSettings.notifyMedicine) {
        for (final low in lowMedicines(now)) {
          addItem(HubNotification(
            id: 'live_stock_${low.dose.alarmId}',
            space: low.dose.spaceOwner,
            priority: low.daysLeft <= 2
                ? NotificationPriority.p1Action
                : NotificationPriority.p2Reminder,
            category: NotificationCategory.medicine,
            title: low.daysLeft == 0
                ? appL10n.notifMedOut(low.dose.title)
                : appL10n.notifMedLow(low.dose.title, low.daysLeft),
            body: appL10n.notifMedLowBody(low.dose.memberName),
            createdAtIso: nowIso,
            timeLabel: appL10n.notifDaysLeft(low.daysLeft),
          ));
        }
      }
      if (_appSettings.notifyCareCircle) {
        for (final a in vitalAlerts(now)) {
          addItem(HubNotification(
            id: 'live_vital_${a.reading.id}',
            space: AppSpace.family,
            priority: NotificationPriority.p1Action,
            category: NotificationCategory.care,
            title: '${a.warning}: ${a.reading.personName}',
            body: appL10n.notifVitalBody(
                vitalKindLabel(a.reading.kind), a.reading.display),
            createdAtIso: a.reading.atIso,
            timeLabel: '${a.reading.at.day}/${a.reading.at.month}',
          ));
        }
      }
      if (_appSettings.notifyBillsAndVehicles) {
        if (PlatformCapabilities.canAccessVault) {
          for (final e in expiringDocs(now)) {
            addItem(HubNotification(
              id: 'live_docexp_${e.doc.id}_${e.daysLeft <= 30 ? 30 : 90}',
              space: ownerCodeToSpace(e.doc.spaceOwner),
              priority: e.daysLeft <= 30
                  ? NotificationPriority.p1Action
                  : NotificationPriority.p2Reminder,
              category: NotificationCategory.security,
              title: e.daysLeft < 0
                  ? appL10n.notifDocExpired(e.doc.title)
                  : appL10n.notifDocExpiresIn(e.doc.type, e.daysLeft),
              body: appL10n.notifDocBody(e.doc.title, e.doc.expiryDate),
              createdAtIso: nowIso,
              timeLabel: appL10n.notifDueDate(e.doc.expiryDate),
            ));
          }
        }
        for (final d in servicesDue) {
          addItem(HubNotification(
            id: 'live_service_${d.log.id}',
            space: d.vehicle.spaceOwner,
            priority: NotificationPriority.p2Reminder,
            category: NotificationCategory.task,
            title: '${d.log.kind}: ${d.vehicle.name}',
            body: FamilyHubState.serviceDueText(d.log, d.kmLeft, d.daysLeft),
            createdAtIso: nowIso,
            timeLabel: 'ODO ${FamilyHubState.formatKm(d.vehicle.odometerKm)} km',
          ));
        }
        for (final d in [
          ...vehicleDeadlines(now: now),
          ...applianceDeadlines(now: now),
        ]) {
          addItem(HubNotification(
            id: 'live_asset_${d.assetId}_${d.kind}_${formatDdMmYyyy(d.date)}',
            space: d.space,
            priority: d.daysLeft < 0
                ? NotificationPriority.p1Action
                : NotificationPriority.p2Reminder,
            category: d.isVehicle
                ? NotificationCategory.task
                : NotificationCategory.security,
            title: '${d.what}: ${d.assetName}',
            body: FamilyHubState.deadlineText(d),
            createdAtIso: nowIso,
            timeLabel: appL10n.notifDueDate(formatDdMmYyyy(d.date)),
          ));
        }
      }
      if (hasClan &&
          isModuleEnabled(OptionalModule.scholarship, AppSpace.clan) &&
          canReviewScholarship) {
        for (final sub in pendingScholarships) {
          final sender =
              personDisplayName(sub.submittedById, fallback: sub.submittedBy);
          addItem(HubNotification(
            id: 'live_scholar_${sub.id}',
            space: AppSpace.clan,
            priority: NotificationPriority.p1Action,
            category: NotificationCategory.approval,
            title: appL10n.notifScholarReview(sub.studentName),
            body: appL10n.notifScholarReviewBody(sub.title, sender),
            createdAtIso: sub.submittedAtIso,
            timeLabel: appL10n.notifWaitingApproval,
          ));
        }
      }
      if (isModuleEnabled(OptionalModule.education, AppSpace.family)) {
        for (final r in studyReminders(now)) {
          if (r.id.startsWith('fee_') &&
              (parseDdMmYyyy(r.when)
                      ?.isBefore(dateOnly(now)) ??
                  false)) {
            lateIds.add('live_study_${r.id}');
          }
          addItem(HubNotification(
            id: 'live_study_${r.id}',
            space: AppSpace.family,
            priority: NotificationPriority.p2Reminder,
            category: NotificationCategory.task,
            title: r.title,
            body: r.body,
            createdAtIso: nowIso,
            timeLabel: r.when,
          ));
        }
      }
      if (hasClan) {
        fundNotifications(now).forEach(addItem);
      }
      if (hasClan &&
          isModuleEnabled(OptionalModule.scholarship, AppSpace.clan)) {
        scholarshipCeremonyNotes(now).forEach(addItem);
        for (final sub in myScholarshipSubmissions) {
          if (sub.status != 'approved' && sub.status != 'rejected') continue;
          final savedPrefix = 'notif_sch_${sub.id}_${sub.status}';
          if (_savedNotifications.any((n) => n.id.startsWith(savedPrefix))) {
            continue;
          }
          final approve = sub.status == 'approved';
          final award = approve
              ? _scholarshipAwards
                  .where((a) => a.id == 'aw_${sub.id}')
                  .firstOrNull
              : null;
          final reward = award?.rewardAmount ?? 0;
          addItem(HubNotification(
            id: 'live_scholar_result_${sub.id}_${sub.status}',
            space: AppSpace.clan,
            priority: approve
                ? NotificationPriority.p3Social
                : NotificationPriority.p2Reminder,
            category: NotificationCategory.approval,
            title: approve
                ? appL10n.scholarApprovedTitle(sub.studentName)
                : appL10n.scholarReturnedTitle(sub.studentName),
            body: approve
                ? (reward > 0
                    ? appL10n.scholarApprovedReward(
                        sub.title, formatVnd(reward))
                    : sub.title)
                : (sub.reviewNote.trim().isEmpty
                    ? appL10n.scholarReturnedBody
                    : appL10n.scholarReturnedBodyReason(
                        sub.reviewNote.trim())),
            createdAtIso: sub.submittedAtIso,
            timeLabel:
                approve ? appL10n.scholarApproved : appL10n.scholarReturned,
          ));
        }
      }
      // Scholarship round closing within a week.
      final round = openScholarshipRound;
      final due = round == null ? null : parseDdMmYyyy(round.deadline);
      if (hasClan &&
          round != null &&
          due != null &&
          isModuleEnabled(OptionalModule.scholarship, AppSpace.clan)) {
        final left =
            daysBetween(now, due);
        if (left >= 0 && left <= 7) {
          addItem(HubNotification(
            id: 'live_scholar_round_${round.id}',
            space: AppSpace.clan,
            priority: NotificationPriority.p2Reminder,
            category: NotificationCategory.task,
            title: appL10n.notifScholarRoundClosing(round.schoolYear),
            body: left == 0
                ? appL10n.notifScholarRoundToday(round.deadline)
                : appL10n.notifScholarRoundDays(left, round.deadline),
            createdAtIso: nowIso,
            timeLabel: appL10n.notifDueDate(round.deadline),
          ));
        }
      }

      // 7. Saved / pushed notification history
      for (final saved in _savedNotifications) {
        addItem(saved);
      }

      // Late things first within the same priority.
      bool late(HubNotification n) => lateIds.contains(n.id);
      list.sort((a, b) {
        final byPrio = a.priority.sortWeight.compareTo(b.priority.sortWeight);
        if (byPrio != 0) return byPrio;
        if (a.isRead != b.isRead) return a.isRead ? 1 : -1;
        final la = late(a), lb = late(b);
        if (la != lb) return la ? -1 : 1;
        return b.createdAtIso.compareTo(a.createdAtIso);
      });

      base = List<HubNotification>.unmodifiable(list);
      if (referenceTime == null) {
        _cachedInboxNotifications = base;
        _inboxCacheRevision = _stateRevision;
        _inboxCacheCanAccessVault = PlatformCapabilities.canAccessVault;
        _inboxCacheTimeKey = currentKey;
      }
    }

    return base.where((n) {
      if (spaceFilter != null && n.space != spaceFilter) return false;
      if (unreadOnly && n.isRead) return false;
      if (actionableOnly &&
          n.priority != NotificationPriority.p0Emergency &&
          n.priority != NotificationPriority.p1Action) {
        return false;
      }
      return true;
    }).toList();
  }

  int get unreadNotificationCount =>
      computeInboxNotifications(unreadOnly: true).length;

  int unreadMessagesCount([MessageChannelType? channel]) {
    return _familyMessages.where((m) {
      if (channel != null && m.channel != channel) return false;
      if (m.channel == MessageChannelType.clanBroadcast && !hasClan) {
        return false;
      }
      if (!_visibleToActor(m)) return false;
      final actor = actorPersonIdFor(m.channel.space);
      if (actor.isEmpty) return false;
      return !m.isReadBy(actor);
    }).length;
  }

  int get totalUnreadInboxCount =>
      unreadNotificationCount + unreadMessagesCount();

  bool get isCurrentlyInQuietHours =>
      _appSettings.quietHoursEnabled &&
      isWithinQuietHours(
        hubNow(),
        _appSettings.quietStart,
        _appSettings.quietEnd,
      );

  /// Dispatches a local OS notification respecting Quiet Hours (P0 Emergency always bypasses).
  Future<bool> dispatchLocalNotification({
    required HubNotification notification,
    DateTime? nowOverride,
  }) async {
    _savedNotifications.insert(0, notification);
    pruneNotifications(nowOverride: nowOverride, commit: false);
    _commit();

    final now = nowOverride ?? hubNow();
    final isEmergency =
        notification.priority == NotificationPriority.p0Emergency;
    final inQuiet = _appSettings.quietHoursEnabled &&
        isWithinQuietHours(now, _appSettings.quietStart, _appSettings.quietEnd);
    if (inQuiet && !isEmergency) {
      return false; // Deferred for Daily Digest / Quiet Hours end
    }

    final linkType = switch (notification.actionType) {
      NotificationActionType.completeTask => 'task',
      NotificationActionType.markMedicineTaken => 'medicine',
      NotificationActionType.openRsvp => 'invitation',
      NotificationActionType.openMessages => 'message',
      _ => switch (notification.category) {
          NotificationCategory.medicine => 'medicine',
          NotificationCategory.task => 'task',
          NotificationCategory.anniversary => 'anniversary',
          NotificationCategory.message => 'message',
          _ => 'inbox',
        },
    };
    final payload = jsonEncode({
      'type': linkType,
      'space': notification.space.name,
      'targetId': notification.actionTargetId ?? notification.id,
      'familyId': '',
      'clanId': '',
      'alertId': '',
    });

    await alarmService.showInstantNotification(
      id: FamilyHubState.instantNotificationId(notification.id),
      title: notification.title,
      body: notification.body,
      isEmergency: isEmergency,
      isMessage: notification.category == NotificationCategory.message,
      payload: payload,
    );
    return true;
  }

  Future<bool> sendTestNotification() async {
    final now = hubNow();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    return dispatchLocalNotification(
      notification: HubNotification(
        id: 'notif_test_${now.millisecondsSinceEpoch}',
        space: _activeSpace,
        priority: NotificationPriority.p1Action,
        category: NotificationCategory.message,
        title: appL10n.notifTestTitle,
        body: appL10n.notifTestBody(
            '$hh:$mm',
            _appSettings.dailyDigestEnabled
                ? _appSettings.dailyDigestTime
                : appL10n.notifDigestOff),
        createdAtIso: now.toIso8601String(),
        timeLabel: appL10n.notifTimeToday('$hh:$mm'),
      ),
    );
  }

  void markNotificationRead(String id) {
    _readNotificationIds.add(id);
    final idx = _savedNotifications.indexWhere((n) => n.id == id);
    if (idx != -1) {
      _savedNotifications[idx] =
          _savedNotifications[idx].copyWith(isRead: true);
    }
    _commit();
  }

  /// Marks a batch (one group or one section) as read with one save.
  void markNotificationsRead(Iterable<String> ids) {
    final set = ids.toSet();
    if (set.isEmpty) return;
    _readNotificationIds.addAll(set);
    for (var i = 0; i < _savedNotifications.length; i++) {
      if (set.contains(_savedNotifications[i].id)) {
        _savedNotifications[i] = _savedNotifications[i].copyWith(isRead: true);
      }
    }
    _commit();
  }

  /// Undo for [markNotificationsRead].
  void markNotificationsUnread(Iterable<String> ids) {
    final set = ids.toSet();
    if (set.isEmpty) return;
    _readNotificationIds.removeAll(set);
    for (var i = 0; i < _savedNotifications.length; i++) {
      if (set.contains(_savedNotifications[i].id)) {
        _savedNotifications[i] = _savedNotifications[i].copyWith(isRead: false);
      }
    }
    _commit();
  }

  void markAllNotificationsRead() {
    for (final n in computeInboxNotifications()) {
      _readNotificationIds.add(n.id);
    }
    for (var i = 0; i < _savedNotifications.length; i++) {
      _savedNotifications[i] = _savedNotifications[i].copyWith(isRead: true);
    }
    _commit();
  }

  void snoozeNotification(String id, Duration duration) {
    _snoozedNotificationUntilIso[id] = hubNow().add(duration).toIso8601String();
    _commit();
  }

  /// Settings switch that turns a kind of reminder off, or null when that
  /// kind cannot be muted from here.
  String? muteLabelFor(NotificationCategory c) => switch (c) {
        NotificationCategory.medicine => appL10n.notifMuteMedicine,
        NotificationCategory.anniversary => appL10n.notifMuteAnniversary,
        NotificationCategory.finance => appL10n.notifMuteFinance,
        NotificationCategory.care => appL10n.notifMuteCare,
        NotificationCategory.task => appL10n.settingsNotifTasks,
        _ => null,
      };

  void muteNotificationCategory(NotificationCategory c, {bool mute = true}) {
    final s0 = _appSettings;
    final next = switch (c) {
      NotificationCategory.medicine => s0.copyWith(notifyMedicine: !mute),
      NotificationCategory.anniversary => s0.copyWith(notifyAnniversary: !mute),
      NotificationCategory.finance =>
        s0.copyWith(notifyBillsAndVehicles: !mute),
      NotificationCategory.care => s0.copyWith(notifyCareCircle: !mute),
      NotificationCategory.task => s0.copyWith(notifyTasks: !mute),
      _ => s0,
    };
    updateAppSettings(next);
  }

  /// Messages of a conversation (threads included) containing [query].
  List<FamilyMessage> searchConversation(String key, String query) {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final roots = {for (final r in threadRoots(key)) r.id};
    final list = _familyMessages
        .where((m) =>
            (m.conversationKey == key ||
                (m.threadRootId != null && roots.contains(m.threadRootId))) &&
            _visibleToActor(m) &&
            matchesVietnameseQuery('${m.content} ${m.senderName}', q))
        .toList()
      ..sort((a, b) => b.createdAtIso.compareTo(a.createdAtIso));
    return list;
  }

  /// Tự động dọn rác thông báo:
  /// - Xoá hẳn thông báo lưu đã quá 30 ngày hoặc đã lưu trữ.
  /// - Giữ tối đa [FamilyHubState.maxSavedNotifications] thông báo lưu mới nhất.
  /// - Dọn lịch hoãn nhắc đã hết hạn và cắt gọn tập ID đọc/ẩn nếu phình lớn.
  /// Trả về tổng số mục đã dọn.
  int pruneNotifications({DateTime? nowOverride, bool commit = true}) {
    final now = nowOverride ?? hubNow();
    final cutoff = now.subtract(FamilyHubState.notificationRetention);
    var removed = 0;

    final beforeSaved = _savedNotifications.length;
    _savedNotifications.removeWhere((n) {
      if (_archivedNotificationIds.contains(n.id)) return true;
      final created = DateTime.tryParse(n.createdAtIso);
      return created != null && created.isBefore(cutoff);
    });
    if (_savedNotifications.length > FamilyHubState.maxSavedNotifications) {
      _savedNotifications.sort(
        (a, b) => b.createdAtIso.compareTo(a.createdAtIso),
      );
      _savedNotifications.removeRange(
        FamilyHubState.maxSavedNotifications,
        _savedNotifications.length,
      );
    }
    removed += beforeSaved - _savedNotifications.length;

    final expiredSnoozeKeys = <String>[];
    _snoozedNotificationUntilIso.forEach((id, iso) {
      final until = DateTime.tryParse(iso);
      if (until == null || !until.isAfter(now)) {
        expiredSnoozeKeys.add(id);
      }
    });
    for (final k in expiredSnoozeKeys) {
      _snoozedNotificationUntilIso.remove(k);
    }
    removed += expiredSnoozeKeys.length;

    void trimIdSet(Set<String> set) {
      if (set.length <= FamilyHubState.maxNotificationStateIds) return;
      final keep = set.skip(set.length - FamilyHubState.maxNotificationStateIds).toList();
      removed += set.length - keep.length;
      set
        ..clear()
        ..addAll(keep);
    }

    trimIdSet(_readNotificationIds);
    trimIdSet(_archivedNotificationIds);

    if (removed > 0 && commit) _commit();
    return removed;
  }

  void archiveNotification(String id) {
    final beforeLen = _savedNotifications.length;
    _savedNotifications.removeWhere((n) => n.id == id);
    final wasSaved = _savedNotifications.length < beforeLen;
    _snoozedNotificationUntilIso.remove(id);
    if (wasSaved) {
      // Thông báo lưu tĩnh: xoá hẳn, không để rác trong _archivedNotificationIds.
      _readNotificationIds.remove(id);
    } else {
      // Thông báo động sinh từ lịch/hóa đơn: ghi nhận ẩn để không hiện lại.
      _archivedNotificationIds.add(id);
    }
    pruneNotifications(commit: false);
    _commit();
  }

  /// Chủ động dọn toàn bộ thông báo đã đọc (xoá hẳn thông báo lưu, ẩn thông báo động).
  int clearReadNotifications() {
    final visible = computeInboxNotifications();
    final readIds = <String>{
      for (final n in visible)
        if (n.isRead) n.id,
      for (final n in _savedNotifications)
        if (n.isRead || _readNotificationIds.contains(n.id)) n.id,
    };
    if (readIds.isEmpty) return 0;

    final savedIds = {for (final n in _savedNotifications) n.id};
    _savedNotifications.removeWhere((n) => readIds.contains(n.id));
    for (final id in readIds) {
      _snoozedNotificationUntilIso.remove(id);
      if (savedIds.contains(id)) {
        _readNotificationIds.remove(id);
      } else {
        _archivedNotificationIds.add(id);
      }
    }
    pruneNotifications(commit: false);
    _commit();
    return readIds.length;
  }

  /// Chủ động dọn sạch toàn bộ thông báo đang hiện trong hộp thư.
  int clearAllNotifications() {
    final visible = computeInboxNotifications();
    final savedIds = {for (final n in _savedNotifications) n.id};
    final count = {
      for (final n in visible) n.id,
      ...savedIds,
    }.length;
    if (count == 0) return 0;

    _savedNotifications.clear();
    _snoozedNotificationUntilIso.clear();
    _readNotificationIds.removeAll(savedIds);
    for (final n in visible) {
      if (!savedIds.contains(n.id)) {
        _archivedNotificationIds.add(n.id);
      }
    }
    pruneNotifications(commit: false);
    _commit();
    return count;
  }
}
