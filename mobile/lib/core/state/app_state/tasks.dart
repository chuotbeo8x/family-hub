part of '../app_state.dart';

/// Việc nhà và việc cần làm: giao việc, nhắc, đánh dấu xong.
extension FamilyHubTasks on FamilyHubState {
  List<HouseholdTask> get tasks => List.unmodifiable(_tasks);

  List<HouseholdTask> tasksForSpace([AppSpace? space]) {
    final target = space ?? _activeSpace;
    return _tasks.where((t) => t.spaceOwner == target).toList();
  }

  /// Today's tasks plus one-time tasks that slipped past their day.
  List<HouseholdTask> todayTasks({AppSpace? spaceFilter, DateTime? now}) {
    final today = now ?? hubNow();
    return _tasks.where((t) {
      if (spaceFilter != null && t.spaceOwner != spaceFilter) return false;
      final due = parseDdMmYyyy(t.dueDate);
      return t.occursOnDate(today, due) || t.isOverdueAt(today, due);
    }).toList();
  }

  /// One-time tasks past their day and not done, oldest first.
  List<HouseholdTask> overdueTasks({AppSpace? spaceFilter, DateTime? now}) {
    final t0 = now ?? hubNow();
    final out = _tasks.where((t) {
      if (spaceFilter != null && t.spaceOwner != spaceFilter) return false;
      return t.isOverdueAt(t0, parseDdMmYyyy(t.dueDate));
    }).toList()
      ..sort((a, b) =>
          parseDdMmYyyy(a.dueDate)!.compareTo(parseDdMmYyyy(b.dueDate)!));
    return out;
  }

  TaskGroup taskGroup(HouseholdTask t, [DateTime? now]) =>
      t.groupAt(now ?? hubNow(), parseDdMmYyyy(t.dueDate));

  /// Tasks split into Quá hạn / Hôm nay / Sắp tới / Không có hạn / Đã xong,
  /// each sorted by its next day and time.
  Map<TaskGroup, List<HouseholdTask>> groupTasks(Iterable<HouseholdTask> list,
      [DateTime? now]) {
    final t0 = now ?? hubNow();
    // Ngày tới của mỗi việc tính một lần rồi mới xếp: tính trong hàm so
    // sánh thì mỗi việc bị tính lại nhiều lần (việc lặp quét tới 62 ngày,
    // việc theo ngày âm đổi lịch từng ngày), 500 việc mất cả trăm mili giây.
    final keyed = {
      for (final g in TaskGroup.values)
        g: <({HouseholdTask task, DateTime next})>[],
    };
    for (final t in list) {
      final due = parseDdMmYyyy(t.dueDate);
      keyed[t.groupAt(t0, due)]!.add((
        task: t,
        next: t.nextOccurrence(t0, due) ?? DateTime(9999),
      ));
    }
    int cmp(({HouseholdTask task, DateTime next}) a,
        ({HouseholdTask task, DateTime next}) b) {
      final c = a.next.compareTo(b.next);
      return c != 0
          ? c
          : (a.task.dueTime ?? '99').compareTo(b.task.dueTime ?? '99');
    }

    return {
      for (final e in keyed.entries)
        e.key: [for (final k in e.value..sort(cmp)) k.task],
    };
  }

  /// Family and personal tasks: anyone but a viewer. Clan tasks: admins
  /// and branch editors (DEC-002).
  bool canEditTask(HouseholdTask t) {
    final lvl = currentAccessLevel(t.spaceOwner);
    if (t.spaceOwner == AppSpace.clan) {
      return lvl == SpaceAccessLevel.admin || lvl == SpaceAccessLevel.manager;
    }
    if (t.spaceOwner == AppSpace.family && isSeniorAccount) return false;
    return lvl != SpaceAccessLevel.viewer;
  }

  /// Role/assignee permission to complete [t] (independent of due-date lock).
  bool hasTaskCompletionPermission(HouseholdTask t) {
    if (t.spaceOwner == AppSpace.family && isSeniorAccount) return false;
    return canEditTask(t) ||
        (currentAccessLevel(t.spaceOwner) != SpaceAccessLevel.viewer &&
            isTaskAssignedToActingMember(t));
  }

  /// True when [t] has not yet reached its due day (or [onDate] is not eligible).
  bool isTaskLockedUntilDueDate(
    HouseholdTask t, {
    DateTime? now,
    DateTime? onDate,
  }) =>
      !t.canToggleCompletedAt(
        now ?? hubNow(),
        parseDdMmYyyy(t.dueDate),
        onDate: onDate,
      );

  /// Clan members may tick off tasks given to them, once due.
  bool canCompleteTask(
    HouseholdTask t, {
    DateTime? now,
    DateTime? onDate,
  }) =>
      hasTaskCompletionPermission(t) &&
      !isTaskLockedUntilDueDate(t, now: now, onDate: onDate);

  bool canAddTaskIn(AppSpace space) {
    final lvl = currentAccessLevel(space);
    if (space == AppSpace.clan)
      return lvl == SpaceAccessLevel.admin || lvl == SpaceAccessLevel.manager;
    if (space == AppSpace.family && isSeniorAccount) return false;
    return lvl != SpaceAccessLevel.viewer;
  }

  void addTask(HouseholdTask task) {
    if (!canAddTaskIn(task.spaceOwner)) return;
    final nextId = task.id.isEmpty
        ? _newUniqueId('task', _tasks.map((x) => x.id))
        : task.id;
    final t = (task.createdById.isNotEmpty && task.id.isNotEmpty)
        ? task
        : HouseholdTask.fromJson({
            ...task.toJson(),
            'id': nextId,
            if (task.createdById.isEmpty) ...{
              'createdById': actorPersonIdFor(task.spaceOwner),
              'createdByName': actingDisplayName,
            },
          });
    _tasks.insert(0, t);
    _notifyAssigned(t, t.assigneeIds);
    if (!isExploreMode &&
        _appSettings.notifyTasks &&
        taskReminderTime(t) != null) {
      unawaited(requestNotificationPermissionIfNeeded());
    }
    unawaited(_scheduleTaskReminder(t));
    _commit();
  }

  void updateTask(HouseholdTask updated) {
    final idx = _tasks.indexWhere((t) => t.id == updated.id);
    if (idx != -1) {
      final before = _tasks[idx];
      if (!canEditTask(before) || !canAddTaskIn(updated.spaceOwner)) return;
      final now = hubNow();
      final today = dateOnly(now);
      final newDue = parseDdMmYyyy(updated.dueDate);
      final isOneTime = updated.recurrence == 'Một lần'; // l10n-ignore: saved value
      final movedToFuture = isOneTime
          ? (newDue != null && dateOnly(newDue).isAfter(today))
          : !updated.occursOnDate(today, newDue);
      final recurrenceChanged = before.recurrence != updated.recurrence;
      final dueChanged = before.dueDate != updated.dueDate;
      bool sameInts(List<int> a, List<int> b) {
        if (a.length != b.length) return false;
        for (var i = 0; i < a.length; i++) {
          if (a[i] != b[i]) return false;
        }
        return true;
      }

      final patternChanged =
          !sameInts(updated.repeatWeekdays, before.repeatWeekdays) ||
          !sameInts(updated.lunarDays, before.lunarDays);
      final completedInNewSchedule = isOneTime
          ? before.isCompletedAt(now)
          : (before.lastCompletedAt != null && updated.isCompletedAt(now));
      final shouldResetCompletion =
          (recurrenceChanged && (!completedInNewSchedule || movedToFuture)) ||
          (dueChanged && movedToFuture) ||
          (patternChanged && !updated.occursOnDate(today, newDue));
      final normalized = shouldResetCompletion
          ? updated.copyWith(completed: false, clearLastCompletedAt: true)
          : updated;
      _tasks[idx] = normalized;
      _notifyAssigned(
          normalized,
          normalized.assigneeIds
              .where((id) => !before.assigneeIds.contains(id))
              .toList());
      if (!isExploreMode &&
          _appSettings.notifyTasks &&
          taskReminderTime(normalized) != null) {
        unawaited(requestNotificationPermissionIfNeeded());
      }
      unawaited(_scheduleTaskReminder(normalized));
      _commit();
    }
  }

  /// "Việc mới giao cho bạn" in Hộp thư for the people given a task
  /// (not for giving it to yourself).
  void _notifyAssigned(HouseholdTask t, List<String> newIds) {
    final me = actorPersonIdFor(t.spaceOwner);
    final ids = newIds
        .where((id) =>
            id != me &&
            id != (actingMemberForSpace(t.spaceOwner)?.id ?? '') &&
            !(_actingMemberId == null && id == 'self'))
        .toList();
    if (ids.isEmpty) return;
    final names = resolveMemberNames(ids, '');
    final now = hubNow();
    final due = t.hasDue ? appL10n.notifTaskDue(t.dueDate) : '';
    _savedNotifications.insert(
      0,
      HubNotification(
        id: 'notif_assign_${t.id}_${now.microsecondsSinceEpoch}',
        space: t.spaceOwner,
        priority: NotificationPriority.p2Reminder,
        category: NotificationCategory.task,
        title: appL10n.notifTaskAssigned(actingDisplayName, names),
        body: '${t.title}$due',
        createdAtIso: now.toIso8601String(),
        timeLabel: appL10n.notifTimeToday(
            formatHhMm(now.hour, now.minute)),
        actionType: NotificationActionType.completeTask,
        actionTargetId: t.id,
        actionLabel: appL10n.commonCompleted,
      ),
    );
  }

  /// When the next reminder of [t] fires, or null (no time, no reminder,
  /// done for this round).
  DateTime? taskReminderTime(HouseholdTask t, [DateTime? now]) {
    if (t.recurrence == 'Một lần' && t.completed) return null; // l10n-ignore: saved value
    final t0 = now ?? hubNow();
    if (t.remindBefore == null ||
        t.dueTime == null ||
        t.recurrence == 'Theo giờ') return null; // l10n-ignore: saved value
    final parts = t.dueTime!.split(':');
    final h = int.tryParse(parts.first);
    final m = parts.length > 1 ? int.tryParse(parts[1]) : 0;
    if (h == null || m == null) return null;
    final due = parseDdMmYyyy(t.dueDate);
    var from = t0;
    for (var i = 0; i < 3; i++) {
      final day = t.nextOccurrence(from, due);
      if (day == null) return null;
      final at = DateTime(day.year, day.month, day.day, h, m)
          .subtract(Duration(minutes: t.remindBefore!));
      final doneThisRound = isSameDay(day, t0) && t.isCompletedAt(t0);
      if (at.isAfter(t0) && !doneThisRound) return at;
      if (t.recurrence == 'Một lần') return null;
      from = DateTime(day.year, day.month, day.day + 1);
    }
    return null;
  }

  Future<void> _scheduleTaskReminder(HouseholdTask t) async {
    if (isExploreMode) return;
    final id = FamilyHubState._taskAlarmId(t.id);
    try {
      await alarmService.cancelReminder(id);
    } catch (_) {}
    if (!_appSettings.notifyTasks) return;
    final at = taskReminderTime(t);
    if (at == null) return;
    final payload = jsonEncode({
      'type': 'task',
      'space': t.spaceOwner.name,
      'targetId': t.id,
      'familyId': '',
      'clanId': '',
      'alertId': '',
    });
    try {
      await alarmService.scheduleOneShotReminder(
        id: id,
        title: t.remindBefore == 0
            ? appL10n.taskReminderNow(t.title)
            : appL10n.taskReminderSoon(t.title),
        body: '${t.dueTime} · ${resolveMemberNames(t.assigneeIds, t.assignee)}',
        time: at,
        payload: payload,
      );
    } catch (_) {}
  }

  void toggleTaskCompleted(String id, {DateTime? now, DateTime? onDate}) {
    final idx = _tasks.indexWhere((t) => t.id == id);
    if (idx != -1) {
      final t = _tasks[idx];
      final t0 = now ?? hubNow();
      if (!canCompleteTask(t, now: t0, onDate: onDate)) return;
      final nowDone = !t.isCompletedAt(t0);
      final history = nowDone
          ? [
              TaskDone(
                  byId: actorPersonIdFor(t.spaceOwner),
                  byName: actingDisplayName,
                  atIso: t0.toIso8601String()),
              ...t.history,
            ].take(20).toList()
          : (t.history.isNotEmpty ? t.history.sublist(1) : t.history);
      _tasks[idx] = t.copyWith(
        completed: nowDone,
        lastCompletedAt: nowDone ? t0.toIso8601String() : null,
        clearLastCompletedAt: !nowDone,
        history: history,
      );
      unawaited(_scheduleTaskReminder(_tasks[idx]));
      _commit();
    }
  }

  void removeTask(String id) {
    final idx = _tasks.indexWhere((t) => t.id == id);
    if (idx == -1 ||
        !canEditTask(_tasks[idx]) ||
        !canDeleteRecords(_tasks[idx].spaceOwner)) {
      return;
    }
    _tasks.removeAt(idx);
    if (!isExploreMode) {
      unawaited(
        alarmService
            .cancelReminder(FamilyHubState._taskAlarmId(id))
            .catchError((Object _) {}),
      );
    }
    _commit();
  }
}
