import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/utils/date_format.dart';

// Việc & Kế hoạch: quá hạn, lặp hằng tháng cuối tháng, nhóm việc, ai đã
// làm, nhắc giờ, báo người được giao, quyền việc của họ, hạn đầu việc,
// kế hoạch đã xong, ghi chi.
String dmy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

HouseholdTask task(String id, {String due = '', String rec = 'Một lần', AppSpace space = AppSpace.family,
        List<String> ids = const [], String? time, int? remind}) =>
    HouseholdTask(
      id: id,
      title: 'Việc $id',
      assignee: '',
      assigneeIds: ids,
      dueDate: due,
      recurrence: rec,
      spaceOwner: space,
      dueTime: time,
      remindBefore: remind,
    );

void main() {
  final today = DateTime.now();
  final t0 = DateTime(today.year, today.month, today.day);

  test('one-time task past its day stays visible as overdue', () {
    final s = FamilyHubState.sample();
    s.addTask(task('late', due: dmy(t0.subtract(const Duration(days: 3)))));
    s.addTask(task('daily', due: dmy(t0.subtract(const Duration(days: 3))), rec: 'Hằng ngày'));
    expect(s.todayTasks().map((t) => t.id), containsAll(['late', 'daily']));
    expect(s.overdueTasks().map((t) => t.id), contains('late'));
    expect(s.overdueTasks().map((t) => t.id), isNot(contains('daily')));
    final late = s.tasks.firstWhere((t) => t.id == 'late');
    expect(s.taskGroup(late), TaskGroup.overdue);
    final n = s.computeInboxNotifications().where((x) => x.id == 'live_task_late').single;
    expect(n.title, startsWith('Quá hạn'));
    s.toggleTaskCompleted('late');
    expect(s.overdueTasks().map((t) => t.id), isNot(contains('late')));
  });

  test('one-time task with a time is overdue as soon as its time passes', () {
    final s = FamilyHubState.sample();
    final day = DateTime(2026, 12, 11);
    s.addTask(task('at5pm', due: '11/12/2026', time: '17:00'));
    s.addTask(task('noTime', due: '11/12/2026'));
    final at5pm = s.tasks.firstWhere((t) => t.id == 'at5pm');
    final noTime = s.tasks.firstWhere((t) => t.id == 'noTime');

    final before = DateTime(2026, 12, 11, 16, 59);
    expect(s.taskGroup(at5pm, before), TaskGroup.today);
    expect(s.overdueTasks(now: before).map((t) => t.id), isNot(contains('at5pm')));

    final after = DateTime(2026, 12, 11, 19, 4);
    expect(s.taskGroup(at5pm, after), TaskGroup.overdue);
    expect(s.overdueTasks(now: after).map((t) => t.id), contains('at5pm'));
    expect(s.todayTasks(now: after).map((t) => t.id), contains('at5pm'));
    // Không ghi giờ: vẫn tính quá hạn từ ngày hôm sau.
    expect(s.taskGroup(noTime, after), TaskGroup.today);
    expect(s.taskGroup(noTime, day.add(const Duration(days: 1))), TaskGroup.overdue);

    // Lịch: nhãn Quá hạn trên mục của ngày hôm nay.
    final item = s
        .unifiedEventsForDate(day)
        .firstWhere((i) => i.sourceId == 'at5pm');
    expect(s.isCalendarItemOverdue(item, before), isFalse);
    expect(s.isCalendarItemOverdue(item, after), isTrue);

    s.toggleTaskCompleted('at5pm');
    expect(s.overdueTasks(now: after).map((t) => t.id), isNot(contains('at5pm')));
  });

  test('parseHhMm reads hours and minutes, rejects bad values', () {
    expect(parseHhMm('07:30'), (hour: 7, minute: 30));
    expect(parseHhMm('7:05'), (hour: 7, minute: 5));
    expect(parseHhMm(' 23:59 '), (hour: 23, minute: 59));
    expect(parseHhMm(null), isNull);
    expect(parseHhMm(''), isNull);
    expect(parseHhMm('24:00'), isNull);
    expect(parseHhMm('10:60'), isNull);
    expect(parseHhMm('10h30'), isNull);
  });

  test('monthly on the 31st falls on the last day of short months', () {
    final t = task('m', due: '31/01/2027', rec: 'Hằng tháng');
    final due = parseDdMmYyyy(t.dueDate);
    expect(t.occursOnDate(DateTime(2027, 4, 30), due), isTrue);
    expect(t.occursOnDate(DateTime(2027, 2, 28), due), isTrue);
    expect(t.occursOnDate(DateTime(2027, 2, 27), due), isFalse);
    expect(t.occursOnDate(DateTime(2027, 3, 31), due), isTrue);
    expect(t.occursOnDate(DateTime(2027, 3, 30), due), isFalse);
  });

  test('tasks are grouped: overdue, today, upcoming, no due, done', () {
    final s = FamilyHubState.sample();
    final list = [
      task('a', due: dmy(t0.subtract(const Duration(days: 1)))),
      task('b', due: dmy(t0)),
      task('c', due: dmy(t0.add(const Duration(days: 5)))),
      task('d'),
    ];
    for (final t in list) {
      s.addTask(t);
    }
    s.addTask(task('e', due: dmy(t0)));
    s.toggleTaskCompleted('e');
    final g = s.groupTasks(s.tasks.where((t) => 'abcde'.contains(t.id) && t.id.length == 1));
    expect(g[TaskGroup.overdue]!.map((t) => t.id), ['a']);
    expect(g[TaskGroup.today]!.map((t) => t.id), ['b']);
    expect(g[TaskGroup.upcoming]!.map((t) => t.id), ['c']);
    expect(g[TaskGroup.noDue]!.map((t) => t.id), ['d']);
    expect(g[TaskGroup.done]!.map((t) => t.id), ['e']);
  });

  test('ticking done records who and when; unticking takes it back', () {
    final s = FamilyHubState.sample();
    s.addTask(task('chore', due: dmy(t0), rec: 'Hằng ngày'));
    s.toggleTaskCompleted('chore');
    var t = s.tasks.firstWhere((x) => x.id == 'chore');
    expect(t.history.length, 1);
    expect(t.history.first.byName, s.actingDisplayName);
    s.toggleTaskCompleted('chore');
    t = s.tasks.firstWhere((x) => x.id == 'chore');
    expect(t.history, isEmpty);
  });

  test('timed task schedules a reminder before its time', () async {
    final alarms = MockLocalAlarmService();
    final s = FamilyHubState.sample(alarmService: alarms);
    final tomorrow = t0.add(const Duration(days: 1));
    s.addTask(task('dentist', due: dmy(tomorrow), time: '08:00', remind: 60));
    final at = s.taskReminderTime(s.tasks.firstWhere((t) => t.id == 'dentist'))!;
    expect(at, DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 7));
    await Future<void>.delayed(Duration.zero);
    final active = await alarms.getActiveAlarms();
    expect(active.any((a) => a.title.contains('Việc dentist') && a.scheduledTime == at), isTrue);
    // No reminder chosen: nothing scheduled.
    s.addTask(task('quiet', due: dmy(tomorrow), time: '08:00'));
    expect(s.taskReminderTime(s.tasks.firstWhere((t) => t.id == 'quiet')), isNull);
  });

  test('people given a task get a note in Hộp thư; giving it to yourself does not', () {
    final s = FamilyHubState.sample();
    final me = s.currentActorPersonId;
    s.addTask(task('mine', due: dmy(t0), ids: [me]));
    s.addTask(task('theirs', due: dmy(t0), ids: const ['fm2']));
    final notes = s.computeInboxNotifications().where((n) => n.id.startsWith('notif_assign_')).toList();
    expect(notes.where((n) => n.actionTargetId == 'mine'), isEmpty);
    expect(notes.where((n) => n.actionTargetId == 'theirs'), hasLength(1));
    expect(s.tasks.firstWhere((t) => t.id == 'theirs').createdByName, s.actingDisplayName);
  });

  test('clan tasks: members only tick off their own, editors manage', () {
    final s = FamilyHubState.sample();
    s.addSpaceMember(
      AppSpace.clan,
      const SpaceMember(id: 'cm_x', name: 'Nguyễn Văn Lâm', relation: 'Chú', role: 'Thành viên họ'),
    );
    s.addTask(task('clan_mine', due: dmy(t0), space: AppSpace.clan, ids: const ['cm_x']));
    s.addTask(task('clan_other', due: dmy(t0), space: AppSpace.clan, ids: const ['cm2']));
    s.setActingMember('cm_x');
    final mine = s.tasks.firstWhere((t) => t.id == 'clan_mine');
    final other = s.tasks.firstWhere((t) => t.id == 'clan_other');
    expect(s.canAddTaskIn(AppSpace.clan), isFalse);
    expect(s.canEditTask(mine), isFalse);
    expect(s.canCompleteTask(mine), isTrue);
    expect(s.canCompleteTask(other), isFalse);
    s.toggleTaskCompleted('clan_other');
    expect(s.tasks.firstWhere((t) => t.id == 'clan_other').completed, isFalse);
    s.setActingMember('cm2'); // branch editor
    expect(s.canEditTask(other), isTrue);
    expect(s.canAddTaskIn(AppSpace.clan), isTrue);
  });

  test('plan steps with a due day show up when due; finished plans move away', () {
    final s = FamilyHubState.sample();
    s.addPlan(FamilyPlan(
      id: 'p1',
      title: 'Sửa nhà',
      startDate: dmy(t0.subtract(const Duration(days: 10))),
      endDate: dmy(t0.subtract(const Duration(days: 1))),
      leader: '',
      steps: [
        PlanStep(id: 's1', title: 'Gọi thợ', dueDate: dmy(t0.subtract(const Duration(days: 2)))),
        PlanStep(id: 's2', title: 'Mua gạch', dueDate: dmy(t0.add(const Duration(days: 2)))),
      ],
    ));
    expect(s.planStepsDue().map((e) => e.$2.id), contains('s1'));
    expect(s.planStepsDue().map((e) => e.$2.id), isNot(contains('s2')));
    final p = s.plans.firstWhere((x) => x.id == 'p1');
    expect(s.isPlanFinished(p), isFalse); // steps left
    s.movePlanStep('p1', 's2', -1);
    expect(s.plans.firstWhere((x) => x.id == 'p1').steps.first.id, 's2');
    s.setPlanClosed('p1', true);
    expect(s.isPlanFinished(s.plans.firstWhere((x) => x.id == 'p1')), isTrue);
    expect(s.planStepsDue().map((e) => e.$2.id), isNot(contains('s1')));
    expect(s.unifiedEventsForDate(t0.add(const Duration(days: 2))).any((i) => i.id == 'u_pstep_s2'), isFalse);
  });

  test('plan spending goes to Thu chi, or to Quỹ họ for clan plans', () {
    final s = FamilyHubState.sample();
    s.addPlan(const FamilyPlan(id: 'pf', title: 'Du lịch', startDate: '01/12/2026', endDate: '', leader: ''));
    final before = s.expenses.length;
    expect(s.recordPlanExpense('pf', amount: 1200000, title: 'Vé xe'), isTrue);
    expect(s.expenses.length, before + 1);
    expect(s.expenses.first.category, 'Kế hoạch');
    expect(s.expenses.first.title, 'Vé xe (Du lịch)');
    expect(s.plans.firstWhere((p) => p.id == 'pf').spentVnd, 1200000);

    s.addPlan(const FamilyPlan(
        id: 'pc', title: 'Tu sửa từ đường', startDate: '01/12/2026', endDate: '', leader: '', spaceOwner: AppSpace.clan));
    expect(s.recordPlanExpense('pc', amount: 500000, title: 'Xi măng'), isFalse); // no fund round
    final round = s.fundCampaigns.firstWhere((c) => !c.closed);
    s.setActingMember('cm1'); // admin
    expect(s.recordPlanExpense('pc', amount: 500000, title: 'Xi măng', campaignId: round.id), isTrue);
    expect(s.plans.firstWhere((p) => p.id == 'pc').spentVnd, 500000);
  });

  test('templates: nobody pre-assigned, every step has a due day', () {
    final s = FamilyHubState.sample();
    final t = planTemplatesFor(AppSpace.family).firstWhere((x) => x.id == 'khambenh');
    final p = s.createPlanFromTemplate(t, from: DateTime(2027, 3, 1));
    expect(p.leader, '');
    expect(p.steps.every((st) => st.dueDate.isNotEmpty), isTrue);
    expect(p.steps.first.dueDate, '01/03/2027');
    expect(p.steps.last.dueDate, p.endDate);
  });

  test('new fields saved and read back', () {
    final s = FamilyHubState.sample();
    s.addTask(task('rt', due: dmy(t0), rec: 'Hằng ngày', time: '19:00', remind: 15));
    s.toggleTaskCompleted('rt');
    s.addPlan(FamilyPlan(
      id: 'pr',
      title: 'X',
      startDate: dmy(t0),
      endDate: '',
      leader: '',
      closed: true,
      steps: const [PlanStep(id: 'sr', title: 'Y', dueDate: '05/12/2026', note: 'ghi chú')],
    ));
    final back = FamilyHubState()..importBackupJson(s.exportBackupJson());
    final t = back.tasks.firstWhere((x) => x.id == 'rt');
    expect(t.remindBefore, 15);
    expect(t.history, hasLength(1));
    expect(t.createdByName, isNotEmpty);
    final p = back.plans.firstWhere((x) => x.id == 'pr');
    expect(p.closed, isTrue);
    expect(p.steps.single.dueDate, '05/12/2026');
    expect(p.steps.single.note, 'ghi chú');
  });

  group('Task completion lock until due date', () {
    test('one-time task locks before due date, unlocks on due day before dueTime, and leaves overdue/nodue unlocked', () {
      final s = FamilyHubState.sample();
      addTearDown(s.dispose);
      final beforeDue = DateTime(2026, 12, 11, 9, 0);
      final onDueDayEarly = DateTime(2026, 12, 12, 7, 0);
      final tomorrow = DateTime(2026, 12, 12);
      final yesterday = DateTime(2026, 12, 10);

      s.addTask(task('fut', due: dmy(tomorrow), time: '18:00'));
      s.addTask(task('late', due: dmy(yesterday), time: '09:00'));
      s.addTask(task('nodue'));

      final fut = s.tasks.firstWhere((x) => x.id == 'fut');
      final late = s.tasks.firstWhere((x) => x.id == 'late');
      final nodue = s.tasks.firstWhere((x) => x.id == 'nodue');

      expect(s.isTaskLockedUntilDueDate(fut, now: beforeDue), isTrue);
      expect(s.canCompleteTask(fut, now: beforeDue), isFalse);
      s.toggleTaskCompleted('fut', now: beforeDue);
      expect(s.tasks.firstWhere((x) => x.id == 'fut').completed, isFalse);
      expect(s.tasks.firstWhere((x) => x.id == 'fut').history, isEmpty);

      // Overdue and no-due tasks stay unlocked.
      expect(s.isTaskLockedUntilDueDate(late, now: beforeDue), isFalse);
      expect(s.canCompleteTask(late, now: beforeDue), isTrue);
      s.toggleTaskCompleted('late', now: beforeDue);
      expect(s.tasks.firstWhere((x) => x.id == 'late').completed, isTrue);
      s.toggleTaskCompleted('late', now: beforeDue);
      expect(s.tasks.firstWhere((x) => x.id == 'late').completed, isFalse);

      expect(s.isTaskLockedUntilDueDate(nodue, now: beforeDue), isFalse);
      expect(s.canCompleteTask(nodue, now: beforeDue), isTrue);
      s.toggleTaskCompleted('nodue', now: beforeDue);
      expect(s.tasks.firstWhere((x) => x.id == 'nodue').completed, isTrue);

      // Reaching due day (even before 18:00) unlocks completion and undo.
      expect(s.isTaskLockedUntilDueDate(fut, now: onDueDayEarly), isFalse);
      expect(s.canCompleteTask(fut, now: onDueDayEarly), isTrue);
      s.toggleTaskCompleted('fut', now: onDueDayEarly);
      expect(s.tasks.firstWhere((x) => x.id == 'fut').completed, isTrue);
      expect(s.tasks.firstWhere((x) => x.id == 'fut').history, hasLength(1));
      s.toggleTaskCompleted('fut', now: onDueDayEarly);
      expect(s.tasks.firstWhere((x) => x.id == 'fut').completed, isFalse);
    });

    test('recurring tasks enforce occurrence-day lock and calendar future-date lock', () {
      final s = FamilyHubState.sample();
      addTearDown(s.dispose);
      final monday = DateTime(2026, 12, 7, 9, 0);
      final tuesday = DateTime(2026, 12, 8, 9, 0);
      final wednesday = DateTime(2026, 12, 9, 9, 0);
      final thursday = DateTime(2026, 12, 10, 9, 0);

      s.addTask(HouseholdTask(
        id: 'wday',
        title: 'Đổ rác thứ 2-4-6',
        assignee: '',
        dueDate: dmy(monday),
        recurrence: 'Theo thứ',
        repeatWeekdays: const [DateTime.monday, DateTime.wednesday, DateTime.friday],
      ));
      s.addTask(task('mon', due: '20/12/2026', rec: 'Hằng tháng'));
      s.addTask(task('daily', due: dmy(tuesday), rec: 'Hằng ngày'));

      final wday = s.tasks.firstWhere((x) => x.id == 'wday');
      expect(s.isTaskLockedUntilDueDate(wday, now: tuesday), isTrue);
      expect(s.canCompleteTask(wday, now: tuesday), isFalse);
      s.toggleTaskCompleted('wday', now: tuesday);
      expect(s.tasks.firstWhere((x) => x.id == 'wday').isCompletedAt(tuesday), isFalse);

      expect(s.isTaskLockedUntilDueDate(wday, now: wednesday), isFalse);
      expect(s.canCompleteTask(wday, now: wednesday), isTrue);
      s.toggleTaskCompleted('wday', now: wednesday);
      expect(s.tasks.firstWhere((x) => x.id == 'wday').isCompletedAt(wednesday), isTrue);

      // Monthly task with future start date 20/12/2026 must not occur on 20/11/2026 or unlock on 09/12/2026.
      final mon = s.tasks.firstWhere((x) => x.id == 'mon');
      final monDue = DateTime(2026, 12, 20);
      expect(mon.occursOnDate(DateTime(2026, 11, 20), monDue), isFalse);
      expect(mon.occursOnDate(DateTime(2026, 12, 9), monDue), isFalse);
      expect(s.isTaskLockedUntilDueDate(mon, now: wednesday), isTrue);
      expect(s.canCompleteTask(mon, now: wednesday), isFalse);
      expect(mon.occursOnDate(DateTime(2026, 12, 20), monDue), isTrue);
      expect(s.isTaskLockedUntilDueDate(mon, now: DateTime(2026, 12, 20, 8, 0)), isFalse);
      expect(s.canCompleteTask(mon, now: DateTime(2026, 12, 20, 8, 0)), isTrue);

      // Daily task completed on Wednesday shows incomplete on Thursday's calendar and locks toggling for Thursday.
      s.toggleTaskCompleted('daily', now: wednesday);
      final daily = s.tasks.firstWhere((x) => x.id == 'daily');
      expect(daily.isCompletedAt(wednesday), isTrue);
      expect(s.canCompleteTask(daily, now: wednesday, onDate: thursday), isFalse);
      final thuItem = s
          .unifiedEventsForDate(thursday)
          .firstWhere((e) => e.sourceId == 'daily');
      expect(thuItem.isCompleted, isFalse);
    });
  });
}
