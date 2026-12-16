import 'package:family_hub/core/l10n/app_locale.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/utils/date_format.dart';
import 'package:family_hub/core/utils/hub_clock.dart';
import 'package:family_hub/core/utils/lunar_calendar.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:family_hub/core/widgets/hub_select.dart';
import 'package:family_hub/features/calendar/presentation/calendar_item_detail_sheet.dart';
import 'package:family_hub/features/calendar/presentation/calendar_screen.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:family_hub/features/notebook/presentation/item_detail_sheets.dart';
import 'package:family_hub/features/notebook/presentation/tasks_plans_views.dart';
import 'package:family_hub/features/today/presentation/today_screen.dart';
import 'package:family_hub/features/today/today_summary.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

FamilyHubState _cleanState(
  WidgetTester? t, {
  required DateTime now,
  bool withClan = true,
  AppSpace space = AppSpace.family,
}) {
  hubNowOverride = () => now;
  final state = FamilyHubState(
    storage: MemoryKeyValueStore(),
    alarmService: MockLocalAlarmService(),
  );
  state.completeOnboardingCreateNew(
    fullName: 'Nguyễn An',
    familyName: 'Gia đình An',
  );
  if (withClan) {
    state.createClan(name: 'Họ Nguyễn');
  }
  state.setSpace(space);
  if (t != null) {
    addTearDown(() => hubNowOverride = null);
    addTearDown(state.dispose);
  }
  return state;
}

void _setViewport(WidgetTester t, Size size) {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
}

Widget _wrapApp(FamilyHubState state, Widget home) {
  return FamilyHubScope(
    state: state,
    child: MaterialApp(
      theme: AppTheme.lightTheme,
      localizationsDelegates: kAppLocalizationsDelegates,
      supportedLocales: kAppSupportedLocales,
      locale: const Locale('vi'),
      home: home,
    ),
  );
}

void main() {
  tearDown(() {
    hubNowOverride = null;
  });

  group('Wave 3 Group 1: Tasks & Plans core state', () {
    test(
      'createPlanFromTemplate honors activeSpace isolation and DST-safe dates',
      () {
        final now = DateTime(2026, 3, 28, 9, 0);
        final state = _cleanState(null, now: now, space: AppSpace.personal);
        addTearDown(() {
          hubNowOverride = null;
          state.dispose();
        });

        final personalTpls = planTemplatesFor(AppSpace.personal, appL10n);
        expect(personalTpls, isNotEmpty);

        final created = state.createPlanFromTemplate(personalTpls.first, from: now);
        expect(created.spaceOwner, AppSpace.personal);
        expect(
          state.plansForSpace(AppSpace.personal).map((p) => p.id),
          contains(created.id),
        );
        expect(
          state.plansForSpace(AppSpace.family).map((p) => p.id),
          isNot(contains(created.id)),
        );
        expect(
          state.plansForSpace(AppSpace.clan).map((p) => p.id),
          isNot(contains(created.id)),
        );

        final expectedEnd = DateTime(
          now.year,
          now.month,
          now.day + personalTpls.first.days,
        );
        expect(created.startDate, formatDdMmYyyy(now));
        expect(created.endDate, formatDdMmYyyy(expectedEnd));
      },
    );

    test(
      'Plans and Tasks permission guards enforce viewer and member restrictions',
      () {
        final now = DateTime(2026, 12, 15, 9, 0);
        final state = _cleanState(null, now: now, space: AppSpace.family);
        addTearDown(() {
          hubNowOverride = null;
          state.dispose();
        });

        const viewer = SpaceMember(
          id: 'fm_viewer',
          name: 'Khách Xem',
          relation: 'Cháu',
          role: 'Xem',
          accessLevel: SpaceAccessLevel.viewer,
        );
        const member = SpaceMember(
          id: 'fm_member',
          name: 'Thành Viên',
          relation: 'Con',
          role: 'Thành viên',
          accessLevel: SpaceAccessLevel.member,
        );
        state.addSpaceMember(AppSpace.family, viewer);
        state.addSpaceMember(AppSpace.family, member);

        state.addTask(HouseholdTask(
          id: 't_admin',
          title: 'Việc admin',
          assignee: 'Nguyễn An',
          dueDate: formatDdMmYyyy(now),
          spaceOwner: AppSpace.family,
        ));
        state.addPlan(FamilyPlan(
          id: 'p_admin',
          title: 'Kế hoạch chung',
          startDate: formatDdMmYyyy(now),
          endDate: '20/12/2026',
          leader: 'Nguyễn An',
          budgetVnd: 500000,
          spaceOwner: AppSpace.family,
          steps: [
            PlanStep(
              id: 's1',
              title: 'Bước 1',
              dueDate: formatDdMmYyyy(now),
            ),
          ],
        ));

        // Viewer in Family: blocked on all mutations.
        state.setActingMember(viewer.id);
        state.addTask(const HouseholdTask(
          id: 't_blocked_v',
          title: 'Bị chặn',
          assignee: 'Khách Xem',
          dueDate: '15/12/2026',
          spaceOwner: AppSpace.family,
        ));
        expect(state.tasks.any((t) => t.id == 't_blocked_v'), isFalse);

        state.updateTask(state.tasks.first.copyWith(title: 'Đã sửa'));
        expect(state.tasks.firstWhere((t) => t.id == 't_admin').title, 'Việc admin');

        state.removeTask('t_admin');
        expect(state.tasks.any((t) => t.id == 't_admin'), isTrue);

        state.addPlan(const FamilyPlan(
          id: 'p_blocked_v',
          title: 'KH chặn',
          startDate: '15/12/2026',
          endDate: '16/12/2026',
          leader: 'Khách Xem',
          spaceOwner: AppSpace.family,
        ));
        expect(state.plans.any((p) => p.id == 'p_blocked_v'), isFalse);

        state.updatePlan(state.plans.first.copyWith(title: 'Sửa KH'));
        expect(state.plans.firstWhere((p) => p.id == 'p_admin').title, 'Kế hoạch chung');

        state.togglePlanStep('p_admin', 's1');
        expect(state.plans.firstWhere((p) => p.id == 'p_admin').steps.first.done, isFalse);

        state.addPlanStep('p_admin', const PlanStep(id: 's2', title: 'Bước 2'));
        expect(state.plans.firstWhere((p) => p.id == 'p_admin').steps.length, 1);

        state.updatePlanStep('p_admin', const PlanStep(id: 's1', title: 'Sửa S1'));
        expect(state.plans.firstWhere((p) => p.id == 'p_admin').steps.first.title, 'Bước 1');

        state.movePlanStep('p_admin', 's1', 1);
        state.removePlanStep('p_admin', 's1');
        state.removePlan('p_admin');
        expect(state.plans.any((p) => p.id == 'p_admin'), isTrue);
        expect(
          state.recordPlanExpense('p_admin', amount: 50000, title: 'Mua đồ'),
          isFalse,
        );

        // Member in Family: can add/edit plan & toggle step, cannot delete or spend finance.
        state.setActingMember(member.id);
        state.addTask(const HouseholdTask(
          id: 't_member',
          title: 'Việc thành viên',
          assignee: 'Thành Viên',
          dueDate: '15/12/2026',
          spaceOwner: AppSpace.family,
        ));
        expect(state.tasks.any((t) => t.id == 't_member'), isTrue);

        state.removeTask('t_admin');
        expect(state.tasks.any((t) => t.id == 't_admin'), isTrue);

        state.addPlan(const FamilyPlan(
          id: 'p_member',
          title: 'KH thành viên',
          startDate: '15/12/2026',
          endDate: '20/12/2026',
          leader: 'Thành Viên',
          spaceOwner: AppSpace.family,
        ));
        expect(state.plans.any((p) => p.id == 'p_member'), isTrue);

        state.togglePlanStep('p_admin', 's1');
        expect(state.plans.firstWhere((p) => p.id == 'p_admin').steps.first.done, isTrue);

        state.removePlanStep('p_admin', 's1');
        expect(state.plans.firstWhere((p) => p.id == 'p_admin').steps.length, 1);

        state.removePlan('p_admin');
        expect(state.plans.any((p) => p.id == 'p_admin'), isTrue);

        expect(
          state.recordPlanExpense('p_admin', amount: 50000, title: 'Mua đồ'),
          isFalse,
        );
        expect(state.plans.firstWhere((p) => p.id == 'p_admin').spentVnd, 0);
      },
    );

    test(
      'updateTask resets completion when completed one-time task with null lastCompletedAt converts to recurring and skips self notify when actingMemberId is null',
      () {
        final now = DateTime(2026, 12, 15, 9, 0);
        final state = _cleanState(null, now: now, space: AppSpace.family);
        addTearDown(() {
          hubNowOverride = null;
          state.dispose();
        });

        const legacyCompleted = HouseholdTask(
          id: 't_legacy',
          title: 'Lau bàn',
          assignee: 'Nguyễn An',
          dueDate: '15/12/2026',
          recurrence: 'Một lần',
          completed: true,
          lastCompletedAt: null,
          spaceOwner: AppSpace.family,
        );
        state.addTask(legacyCompleted);

        state.updateTask(legacyCompleted.copyWith(recurrence: 'Hằng ngày'));
        final updated = state.tasks.firstWhere((t) => t.id == 't_legacy');
        expect(updated.completed, isFalse);
        expect(updated.lastCompletedAt, isNull);
        expect(updated.isCompletedAt(now), isFalse);

        // Self-assignment with _actingMemberId == null should not create a task_assign self-notification.
        expect(state.actingMemberId, isNull);
        state.addTask(const HouseholdTask(
          id: 't_self',
          title: 'Việc bản thân',
          assignee: 'Nguyễn An',
          assigneeIds: ['self'],
          dueDate: '15/12/2026',
          spaceOwner: AppSpace.family,
        ));
        final notifs = state.computeInboxNotifications(referenceTime: now);
        expect(
          notifs.where((n) =>
              n.id.startsWith('notif_task_assign_') &&
              n.actionTargetId == 't_self'),
          isEmpty,
        );
      },
    );
  });

  group('Wave 3 Group 2: Calendar backend queries, subtitles & yearly invites', () {
    test(
      'canAddCustomEventIn, updateCustomEvent, and removeCustomEvent enforce viewer/member RBAC rules',
      () {
        final now = DateTime(2026, 12, 15, 9, 0);
        final state = _cleanState(null, now: now, withClan: true);
        addTearDown(() {
          hubNowOverride = null;
          state.dispose();
        });
        expect(state.hasClan, isTrue);
        expect(state.canAddCustomEventIn(AppSpace.clan), isTrue);

        const viewer = SpaceMember(
          id: 'fm_v2',
          name: 'Viewer',
          relation: 'Em',
          role: 'Xem',
          accessLevel: SpaceAccessLevel.viewer,
        );
        const member = SpaceMember(
          id: 'fm_m2',
          name: 'Member',
          relation: 'Con',
          role: 'Thành viên',
          accessLevel: SpaceAccessLevel.member,
        );
        state.addSpaceMember(AppSpace.family, viewer);
        state.addSpaceMember(AppSpace.family, member);

        final famEv = CustomCalendarEvent(
          id: 'ev_fam',
          title: 'Họp nhà',
          solarDate: SolarDate.fromDateTime(now),
          lunarLabel: '',
          spaceOwner: AppSpace.family,
        );
        state.addCustomEvent(famEv);

        state.setActingMember(viewer.id);
        expect(state.canAddCustomEventIn(AppSpace.family), isFalse);
        expect(state.canEditCustomEvent(famEv), isFalse);
        expect(state.canDeleteCustomEvent(famEv), isFalse);
        state.addCustomEvent(CustomCalendarEvent(
          id: 'ev_v_blocked',
          title: 'Bị chặn',
          solarDate: SolarDate.fromDateTime(now),
          lunarLabel: '',
          spaceOwner: AppSpace.family,
        ));
        state.updateCustomEvent(famEv.copyWith(title: 'Viewer Sửa'));
        state.removeCustomEvent(famEv.id);
        expect(state.customEvents.any((e) => e.id == 'ev_v_blocked'), isFalse);
        expect(state.customEvents.firstWhere((e) => e.id == 'ev_fam').title, 'Họp nhà');

        state.setActingMember(member.id);
        expect(state.canAddCustomEventIn(AppSpace.family), isTrue);
        expect(state.canEditCustomEvent(famEv), isTrue);
        expect(state.canDeleteCustomEvent(famEv), isFalse);
        state.updateCustomEvent(famEv.copyWith(title: 'Member Sửa'));
        expect(state.customEvents.firstWhere((e) => e.id == 'ev_fam').title, 'Member Sửa');
        state.removeCustomEvent(famEv.id);
        expect(state.customEvents.any((e) => e.id == 'ev_fam'), isTrue);
      },
    );

    test(
      'overdueCalendarItems filters by typeFilter, plan subtitles/closed resolve live, and urgent formats single-digit dd/MM',
      () {
        final now = DateTime(2026, 3, 10, 9, 0);
        final state = _cleanState(null, now: now);
        addTearDown(() {
          hubNowOverride = null;
          state.dispose();
        });

        const assignee = SpaceMember(
          id: 'fm_b',
          name: 'Minh Bảo',
          relation: 'Con',
          role: 'Thành viên',
          accessLevel: SpaceAccessLevel.member,
        );
        state.addSpaceMember(AppSpace.family, assignee);

        state.addTask(const HouseholdTask(
          id: 't_od',
          title: 'Việc quá hạn',
          assignee: 'Old Name',
          assigneeIds: ['fm_b'],
          dueDate: '5/3/2026',
          spaceOwner: AppSpace.family,
        ));
        state.addRecurringBill(const RecurringBill(
          id: 'bill_od',
          title: 'Tiền nước',
          estimatedAmount: 200000,
          dueDayOfMonth: 5,
          spaceOwner: AppSpace.family,
        ));
        state.addPlan(const FamilyPlan(
          id: 'plan_closed',
          title: 'Sửa mái nhà',
          startDate: '10/03/2026',
          endDate: '12/03/2026',
          leader: 'Legacy Lead',
          leaderId: 'fm_b',
          closed: true,
          spaceOwner: AppSpace.family,
        ));
        state.addPlan(const FamilyPlan(
          id: 'plan_open',
          title: 'Dọn sân vườn',
          startDate: '01/03/2026',
          endDate: '20/03/2026',
          leader: 'Legacy Lead',
          leaderId: 'fm_b',
          closed: false,
          spaceOwner: AppSpace.family,
          steps: [
            PlanStep(
              id: 'st_od',
              title: 'Mua ngói',
              assignee: 'Old Step Name',
              assigneeId: 'fm_b',
              dueDate: '5/3/2026',
            ),
          ],
        ));

        final onlyTasks = state.overdueCalendarItems(
          typeFilter: CalendarSourceType.task,
          now: now,
        );
        expect(onlyTasks.any((i) => i.sourceId == 't_od'), isTrue);
        expect(onlyTasks.any((i) => i.sourceId == 'bill_od'), isFalse);

        final onlyFinance = state.overdueCalendarItems(
          typeFilter: CalendarSourceType.finance,
          now: now,
        );
        expect(onlyFinance.any((i) => i.sourceId == 'bill_od'), isTrue);
        expect(onlyFinance.any((i) => i.sourceId == 't_od'), isFalse);

        final startDayItems = state.unifiedEventsForDate(now);
        final planStart =
            startDayItems.firstWhere((i) => i.id == 'u_plan_start_plan_closed');
        expect(planStart.isCompleted, isTrue);
        expect(planStart.subtitle, contains('Minh Bảo'));

        final stepDayItems = state.unifiedEventsForDate(DateTime(2026, 3, 5));
        final pstep = stepDayItems.firstWhere((i) => i.id == 'u_pstep_st_od');
        expect(pstep.subtitle, contains('Dọn sân vườn'));
        expect(pstep.subtitle, contains('Minh Bảo'));

        final urgent = state.urgentNow(now: now);
        final taskUrgent =
            urgent.firstWhere((u) => u.kind == 'task' && u.id == 't_od');
        expect(taskUrgent.detail, contains('05/03'));
        expect(taskUrgent.detail, isNot(contains('5/3/2')));

        final stepUrgent =
            urgent.firstWhere((u) => u.kind == 'pstep' && u.id == 'plan_open');
        expect(stepUrgent.detail, contains('05/03'));
      },
    );

    test(
      'invitationKeyForItem scopes yearly solar events by year and lunar helpers avoid Duration DST drift',
      () {
        final now = DateTime(2026, 5, 3, 9, 0);
        final state = _cleanState(null, now: now);
        addTearDown(() {
          hubNowOverride = null;
          state.dispose();
        });

        final solarAnnual = CustomCalendarEvent(
          id: 'ev_bday',
          title: 'Sinh nhật An',
          solarDate: const SolarDate(day: 3, month: 5, year: 2020),
          lunarLabel: '',
          repeatYearlySolar: true,
          spaceOwner: AppSpace.family,
        );
        state.addCustomEvent(solarAnnual);

        final item2026 = state
            .unifiedEventsForDate(DateTime(2026, 5, 3))
            .firstWhere((i) => i.sourceId == 'ev_bday');
        final item2027 = state
            .unifiedEventsForDate(DateTime(2027, 5, 3))
            .firstWhere((i) => i.sourceId == 'ev_bday');
        expect(state.invitationKeyForItem(item2026), 'ev_bday@2026');
        expect(state.invitationKeyForItem(item2027), 'ev_bday@2027');

        // Lunar New Year's Eve sanity (Feb 16 2026 is 29 Tet 2025 -> next day is 1/1 lunar 2026).
        expect(
          VietnameseLunarCalendar.isLunarNewYearsEve(DateTime(2026, 2, 16)),
          isTrue,
        );
        expect(
          VietnameseLunarCalendar.isLunarNewYearsEve(DateTime(2026, 2, 17)),
          isFalse,
        );

        // Day 30 lunar task matches day 29 of a 29-day lunar month cleanly.
        const lunar30Task = HouseholdTask(
          id: 't_l30',
          title: 'Cúng tất niên',
          assignee: 'Nguyễn An',
          dueDate: '16/02/2026',
          recurrence: 'Âm lịch',
          lunarDays: [30],
        );
        expect(
          lunar30Task.occursOnDate(DateTime(2026, 2, 16), DateTime(2026, 2, 16)),
          isTrue,
        );
      },
    );
  });

  group('Wave 3 Group 3: Calendar UI intent reset, side filter, week dedupe & split ghost', () {
    testWidgets(
      'openCalendarWithIntent unconditionally resets spaceFilter, typeFilter, and sideFilter',
      (t) async {
        final now = DateTime(2026, 12, 15, 9, 0);
        final state = _cleanState(t, now: now, space: AppSpace.personal);
        state.addCustomEvent(CustomCalendarEvent(
          id: 'ev_personal_1',
          title: 'Sự kiện Cá Nhân',
          solarDate: SolarDate.fromDateTime(now),
          lunarLabel: '',
          spaceOwner: AppSpace.personal,
        ));
        state.addCustomEvent(CustomCalendarEvent(
          id: 'ev_family_1',
          title: 'Sự kiện Gia Đình',
          solarDate: SolarDate.fromDateTime(now),
          lunarLabel: '',
          spaceOwner: AppSpace.family,
        ));

        _setViewport(t, const Size(430, 900));
        await t.pumpWidget(_wrapApp(state, const CalendarScreen()));
        await t.pumpAndSettle();

        // Filter to Family space and Anniversary type (which reveals the Side filter bar).
        await t.tap(find.text(appL10n.commonFamily).first);
        await t.pumpAndSettle();
        await t.tap(find.text(CalendarSourceType.anniversary.labelIn(appL10n)).first);
        await t.pumpAndSettle();
        expect(find.text(appL10n.commonPaternalSide), findsOneWidget);
        await t.tap(find.text(appL10n.commonPaternalSide));
        await t.pumpAndSettle();

        // While filtered to Anniversary + Family, custom event 'Sự kiện Cá Nhân' is filtered out.
        expect(find.text('Sự kiện Cá Nhân'), findsNothing);

        // Fire openCalendarWithIntent(spaceFilter: null) -> must reset space, type & side filters!
        state.openCalendarWithIntent(focusDate: now, spaceFilter: null);
        await t.pumpAndSettle();

        expect(find.text('Sự kiện Cá Nhân'), findsWidgets);
        expect(find.text('Sự kiện Gia Đình'), findsWidgets);
        expect(find.text(appL10n.commonPaternalSide), findsNothing);
      },
    );

    testWidgets(
      'side filter consistently filters paternal/maternal anniversaries and weekItems keeps all one-time tasks',
      (t) async {
        final now = DateTime(2026, 12, 15, 9, 0); // Tuesday
        final state = _cleanState(t, now: now);
        state.updateSpaceSettings(
          state.spaceSettings(AppSpace.clan).copyWith(anniversaryScope: 3),
        );

        final todayLunar =
            VietnameseLunarCalendar.solarToLunar(SolarDate.fromDateTime(now));
        final tomorrow = DateTime(now.year, now.month, now.day + 1);
        final tomorrowLunar = VietnameseLunarCalendar.solarToLunar(
          SolarDate.fromDateTime(tomorrow),
        );

        state.genealogy.addMember(ClanMember(
          id: 'm_pat',
          name: 'Cụ Nội An',
          relation: 'Ông nội',
          branch: 'Chi 1',
          generation: 1,
          isAlive: false,
          deathLunarDay: todayLunar.day,
          deathLunarMonth: todayLunar.month,
          deathLunarLeap: todayLunar.leap,
          side: 'PATERNAL',
        ));
        state.genealogy.addMember(ClanMember(
          id: 'm_mat',
          name: 'Cụ Ngoại Bình',
          relation: 'Ông ngoại',
          branch: 'Bên Ngoại',
          generation: 1,
          isAlive: false,
          deathLunarDay: tomorrowLunar.day,
          deathLunarMonth: tomorrowLunar.month,
          deathLunarLeap: tomorrowLunar.leap,
          side: 'MATERNAL',
        ));

        state.addTask(HouseholdTask(
          id: 't_once_1',
          title: 'Một lần thứ 1',
          assignee: 'Nguyễn An',
          dueDate: formatDdMmYyyy(now),
          recurrence: 'Một lần',
          spaceOwner: AppSpace.family,
        ));
        state.addTask(HouseholdTask(
          id: 't_once_2',
          title: 'Một lần thứ 2',
          assignee: 'Nguyễn An',
          dueDate: formatDdMmYyyy(tomorrow),
          recurrence: 'Một lần',
          spaceOwner: AppSpace.family,
        ));
        state.addTask(HouseholdTask(
          id: 't_daily_1',
          title: 'Đọc sách hằng ngày',
          assignee: 'Nguyễn An',
          dueDate: formatDdMmYyyy(DateTime(now.year, now.month, now.day - 1)),
          recurrence: 'Hằng ngày',
          spaceOwner: AppSpace.family,
        ));

        _setViewport(t, const Size(430, 950));
        await t.pumpWidget(_wrapApp(state, const CalendarScreen()));
        await t.pumpAndSettle();

        // In default "All", both one-time tasks appear in week summary, and daily task is deduped to once.
        expect(find.text('Một lần thứ 1'), findsWidgets);
        expect(find.text('Một lần thứ 2'), findsWidgets);
        // Day agenda (today) + deduped week summary = max 2 widgets (not 7!).
        expect(find.text('Đọc sách hằng ngày').evaluate().length, lessThanOrEqualTo(2));

        // Filter to Anniversary + Maternal side -> only Cụ Ngoại Bình appears, Cụ Nội An is excluded.
        await t.tap(find.text(CalendarSourceType.anniversary.labelIn(appL10n)).first);
        await t.pumpAndSettle();
        await t.tap(find.descendant(
          of: find.byType(HubSegmentedBar<String>),
          matching: find.text(appL10n.commonMaternalSide),
        ));
        await t.pumpAndSettle();

        expect(find.textContaining('Cụ Ngoại Bình'), findsWidgets);
        expect(find.text(appL10n.calendarNothingThisDay), findsOneWidget);
        expect(find.text(appL10n.calendarItemCount(1)), findsOneWidget);
      },
    );

    testWidgets(
      'split view removes deleted event detail without stale ghost fallback',
      (t) async {
        final now = DateTime(2026, 12, 15, 9, 0);
        final state = _cleanState(t, now: now);
        state.addCustomEvent(CustomCalendarEvent(
          id: 'ev_split',
          title: 'Sự kiện Split',
          solarDate: SolarDate.fromDateTime(now),
          lunarLabel: '',
          note: 'Ghi chú riêng biệt split',
          spaceOwner: AppSpace.family,
        ));

        _setViewport(t, const Size(1200, 860));
        await t.pumpWidget(_wrapApp(state, const CalendarScreen()));
        await t.pumpAndSettle();

        // Select the event on the wide split layout.
        await t.tap(find.text('Sự kiện Split').first);
        await t.pumpAndSettle();
        expect(find.byType(UnifiedCalendarItemDetailBody), findsOneWidget);
        expect(find.text('Ghi chú riêng biệt split'), findsWidgets);

        // Delete it from state -> detail pane must clear instead of keeping ghost fallback.
        state.removeCustomEvent('ev_split');
        await t.pumpAndSettle();

        expect(find.byType(UnifiedCalendarItemDetailBody), findsNothing);
        expect(find.text('Sự kiện Split'), findsNothing);
        expect(find.text('Ghi chú riêng biệt split'), findsNothing);
      },
    );
  });

  group('Wave 3 Group 4: Calendar Add/Edit form permissions & validation', () {
    testWidgets(
      'viewer sees only Personal space chip in Add Event form and hides Edit/Delete on Family event; member sees Edit but not Delete',
      (t) async {
        final now = DateTime(2026, 12, 15, 9, 0);
        final state = _cleanState(t, now: now);

        const viewer = SpaceMember(
          id: 'fm_ui_viewer',
          name: 'Viewer UI',
          relation: 'Cháu',
          role: 'Xem',
          accessLevel: SpaceAccessLevel.viewer,
        );
        const member = SpaceMember(
          id: 'fm_ui_member',
          name: 'Member UI',
          relation: 'Con',
          role: 'Thành viên',
          accessLevel: SpaceAccessLevel.member,
        );
        state.addSpaceMember(AppSpace.family, viewer);
        state.addSpaceMember(AppSpace.family, member);

        final famEv = CustomCalendarEvent(
          id: 'ev_fam_ui',
          title: 'Họp cuối tuần',
          solarDate: SolarDate.fromDateTime(now),
          lunarLabel: '',
          spaceOwner: AppSpace.family,
        );
        state.addCustomEvent(famEv);

        // 0. Admin without Clan (!hasClan): Add Event form offers Personal & Family, hides Clan.
        final noClanState = _cleanState(t, now: now, withClan: false);
        _setViewport(t, const Size(430, 900));
        await t.pumpWidget(_wrapApp(noClanState, const CalendarScreen()));
        await t.pumpAndSettle();
        await t.tap(find.text(appL10n.calendarAddEvent));
        await t.pumpAndSettle();
        final noClanChips = find.byType(HubChoiceChips<AppSpace>);
        expect(
          find.descendant(of: noClanChips, matching: find.text(appL10n.commonPersonal)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: noClanChips, matching: find.text(appL10n.commonFamily)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: noClanChips, matching: find.text(appL10n.commonClan)),
          findsNothing,
        );
        Navigator.of(t.element(noClanChips)).pop();
        await t.pumpAndSettle();

        // 1. Viewer opens Add Event form -> Personal chip offered, Family/Clan chips absent.
        state.setActingMember(viewer.id);
        await t.pumpWidget(_wrapApp(state, const CalendarScreen()));
        await t.pumpAndSettle();

        await t.tap(find.text(appL10n.calendarAddEvent));
        await t.pumpAndSettle();

        final spaceChips = find.byType(HubChoiceChips<AppSpace>);
        expect(spaceChips, findsOneWidget);
        expect(
          find.descendant(of: spaceChips, matching: find.text(appL10n.commonPersonal)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: spaceChips, matching: find.text(appL10n.commonFamily)),
          findsNothing,
        );
        expect(
          find.descendant(of: spaceChips, matching: find.text(appL10n.commonClan)),
          findsNothing,
        );
        Navigator.of(t.element(spaceChips)).pop();
        await t.pumpAndSettle();

        // 2. Detail body for Family event as viewer hides both Edit and Delete.
        final famItem = state
            .unifiedEventsForDate(now)
            .firstWhere((i) => i.sourceId == 'ev_fam_ui');
        await t.pumpWidget(_wrapApp(
          state,
          Scaffold(
            body: SingleChildScrollView(
              child: AnimatedBuilder(
                animation: state,
                builder: (_, __) => UnifiedCalendarItemDetailBody(
                  state: state,
                  item: famItem,
                  onEditCustomEvent: (_) {},
                ),
              ),
            ),
          ),
        ));
        await t.pumpAndSettle();
        expect(find.text(appL10n.commonEdit), findsNothing);
        expect(find.text(appL10n.commonDelete), findsNothing);

        // 3. Switch to Family member -> Edit is shown, Delete stays hidden.
        state.setActingMember(member.id);
        await t.pumpAndSettle();
        expect(find.text(appL10n.commonEdit), findsOneWidget);
        expect(find.text(appL10n.commonDelete), findsNothing);
      },
    );

    testWidgets(
      'editing event preserves lunar fields, yearly toggle clears multi-day endDate, and same-day endTime <= startTime rejects save',
      (t) async {
        final now = DateTime(2026, 12, 15, 9, 0);
        final state = _cleanState(t, now: now);

        // Case A: Existing lunar event keeps lunarDay/lunarMonth/lunarLeap after save.
        final todayLunar =
            VietnameseLunarCalendar.solarToLunar(SolarDate.fromDateTime(now));
        state.addCustomEvent(CustomCalendarEvent(
          id: 'ev_lunar_keep',
          title: 'Ngày giỗ Âm',
          solarDate: SolarDate.fromDateTime(now),
          lunarLabel: todayLunar.shortLabel,
          lunarDay: todayLunar.day,
          lunarMonth: todayLunar.month,
          lunarLeap: todayLunar.leap,
          repeatYearlyLunar: true,
          spaceOwner: AppSpace.family,
        ));

        // Case B: Existing multi-day event -> turning ON repeatYearlySolar ignores & clears endDate.
        state.addCustomEvent(CustomCalendarEvent(
          id: 'ev_multi_end',
          title: 'Kỷ niệm sửa',
          solarDate: SolarDate.fromDateTime(now),
          lunarLabel: '',
          endDate: SolarDate.fromDateTime(DateTime(2026, 12, 18)),
          spaceOwner: AppSpace.family,
        ));

        // Case C: Same-day event with explicit endDate == solarDate and endTime <= startTime fails validation.
        state.addCustomEvent(CustomCalendarEvent(
          id: 'ev_bad_time',
          title: 'Sai giờ',
          solarDate: SolarDate.fromDateTime(now),
          lunarLabel: '',
          endDate: SolarDate.fromDateTime(now),
          startTime: '14:00',
          endTime: '10:00',
          spaceOwner: AppSpace.family,
        ));

        _setViewport(t, const Size(430, 900));
        await t.pumpWidget(_wrapApp(state, const CalendarScreen()));
        await t.pumpAndSettle();

        // A: Tap 'Ngày giỗ Âm' -> Edit -> Save without altering date -> lunarDay/Month preserved.
        await t.tap(find.text('Ngày giỗ Âm').first);
        await t.pumpAndSettle();
        await t.tap(find.text(appL10n.commonEdit).last);
        await t.pumpAndSettle();
        await t.tap(find.text(appL10n.commonSave).last);
        await t.pumpAndSettle();
        final savedLunar =
            state.customEvents.firstWhere((e) => e.id == 'ev_lunar_keep');
        expect(savedLunar.lunarDay, todayLunar.day);
        expect(savedLunar.lunarMonth, todayLunar.month);
        expect(savedLunar.lunarLeap, todayLunar.leap);

        // B: Tap 'Kỷ niệm sửa' -> Edit -> toggle repeatYearlySolar -> Save clears endDate!
        await t.tap(find.text('Kỷ niệm sửa').first);
        await t.pumpAndSettle();
        await t.tap(find.text(appL10n.commonEdit).last);
        await t.pumpAndSettle();

        await t.ensureVisible(find.text(appL10n.calendarRepeatYearly));
        await t.tap(find.text(appL10n.calendarRepeatYearly));
        await t.pumpAndSettle();
        await t.tap(find.text(appL10n.commonSave).last);
        await t.pumpAndSettle();
        final updatedMulti =
            state.customEvents.firstWhere((e) => e.id == 'ev_multi_end');
        expect(updatedMulti.repeatYearlySolar, isTrue);
        expect(updatedMulti.endDate, isNull);

        // C: Tap '14:00 Sai giờ' -> Edit -> Save rejects same-day endTime <= startTime with calendarEndTimeBeforeStart.
        await t.tap(find.text('14:00 Sai giờ').first);
        await t.pumpAndSettle();
        await t.tap(find.text(appL10n.commonEdit).last);
        await t.pumpAndSettle();
        await t.tap(find.text(appL10n.commonSave).last);
        await t.pumpAndSettle();
        expect(find.text(appL10n.calendarEndTimeBeforeStart), findsOneWidget);
      },
    );
  });

  group('Wave 3 Group 5: Calendar item detail sheet reactivity & plan actions', () {
    testWidgets(
      'detail body updates live when overdue task is completed and supports plan step toggle & openPlanDetail',
      (t) async {
        final now = DateTime(2026, 12, 15, 9, 0);
        final yesterday = DateTime(2026, 12, 14);
        final state = _cleanState(t, now: now);

        state.addTask(HouseholdTask(
          id: 't_live_od',
          title: 'Dọn sân',
          assignee: 'Nguyễn An',
          dueDate: formatDdMmYyyy(yesterday),
          spaceOwner: AppSpace.family,
        ));
        state.addPlan(FamilyPlan(
          id: 'p_detail',
          title: 'Kế hoạch Tết',
          startDate: formatDdMmYyyy(now),
          endDate: '25/12/2026',
          leader: 'Nguyễn An',
          spaceOwner: AppSpace.family,
          steps: [
            PlanStep(
              id: 'ps_live',
              title: 'Đặt bánh chưng',
              dueDate: formatDdMmYyyy(yesterday),
            ),
          ],
        ));

        final staleTaskItem = state
            .unifiedEventsForDate(yesterday)
            .firstWhere((i) => i.sourceId == 't_live_od');

        _setViewport(t, const Size(430, 900));
        await t.pumpWidget(_wrapApp(
          state,
          Scaffold(
            body: SingleChildScrollView(
              child: AnimatedBuilder(
                animation: state,
                builder: (_, __) => UnifiedCalendarItemDetailBody(
                  state: state,
                  item: staleTaskItem,
                ),
              ),
            ),
          ),
        ));
        await t.pumpAndSettle();

        expect(find.text(appL10n.commonOverdue), findsOneWidget);
        expect(find.text(appL10n.calendarMarkDone), findsOneWidget);

        // Completing the overdue task updates the sheet live without re-opening.
        await t.tap(find.text(appL10n.calendarMarkDone));
        await t.pumpAndSettle();
        expect(find.text(appL10n.commonOverdue), findsNothing);
        expect(find.text(appL10n.calendarMarkNotDone), findsOneWidget);

        // Now render plan step item and test step toggle + jump to plan detail.
        final stepItem = state
            .unifiedEventsForDate(yesterday)
            .firstWhere((i) => i.id == 'u_pstep_ps_live');
        await t.pumpWidget(_wrapApp(
          state,
          Scaffold(
            body: SingleChildScrollView(
              child: AnimatedBuilder(
                animation: state,
                builder: (_, __) => UnifiedCalendarItemDetailBody(
                  state: state,
                  item: stepItem,
                ),
              ),
            ),
          ),
        ));
        await t.pumpAndSettle();

        expect(find.text(appL10n.commonOverdue), findsOneWidget);
        await t.tap(find.text(appL10n.calendarMarkDone));
        await t.pumpAndSettle();
        expect(
          state.plans.firstWhere((p) => p.id == 'p_detail').steps.first.done,
          isTrue,
        );
        expect(find.text(appL10n.commonOverdue), findsNothing);

        // Tapping 'Kế hoạch' button navigates to PlanDetailPage (pill appears first).
        await t.tap(find.text(appL10n.notebookPlan).last);
        await t.pumpAndSettle();
        expect(find.text('Kế hoạch Tết'), findsOneWidget);
      },
    );
  });

  group('Wave 3 Group 6: Notebook Tasks & Plans UI gates and picker preservation', () {
    testWidgets(
      'showTaskDetail and PlanDetailBody respect clan invite and finance/delete permissions, and plan editor preserves legacy leader',
      (t) async {
        final now = DateTime(2026, 12, 15, 9, 0);
        final state = _cleanState(t, now: now, withClan: true);

        const clanMember = SpaceMember(
          id: 'cm_regular',
          name: 'Thành viên họ',
          relation: 'Cháu',
          role: 'Thành viên',
          accessLevel: SpaceAccessLevel.member,
        );
        const famMember = SpaceMember(
          id: 'fm_regular',
          name: 'Thành viên nhà',
          relation: 'Con',
          role: 'Thành viên',
          accessLevel: SpaceAccessLevel.member,
        );
        state.addSpaceMember(AppSpace.clan, clanMember);
        state.addSpaceMember(AppSpace.family, famMember);

        final clanTask = HouseholdTask(
          id: 't_clan',
          title: 'Dọn từ đường',
          assignee: 'Nguyễn An',
          dueDate: formatDdMmYyyy(now),
          spaceOwner: AppSpace.clan,
        );
        state.addTask(clanTask);
        state.addPlan(FamilyPlan(
          id: 'p_fam_legacy',
          title: 'Sửa bếp',
          startDate: formatDdMmYyyy(now),
          endDate: '20/12/2026',
          leader: 'Bà Ngoại',
          leaderId: null,
          budgetVnd: 1000000,
          spaceOwner: AppSpace.family,
          steps: const [PlanStep(id: 's_leg', title: 'Đo bếp')],
        ));

        _setViewport(t, const Size(430, 900));

        // 1. Clan member cannot see Invite action on Clan task detail.
        state.setActingMember(clanMember.id);
        await t.pumpWidget(_wrapApp(
          state,
          Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: ElevatedButton(
                  onPressed: () => showTaskDetail(ctx, state, clanTask),
                  child: const Text('Mở việc họ'),
                ),
              ),
            ),
          ),
        ));
        await t.pumpAndSettle();
        await t.tap(find.text('Mở việc họ'));
        await t.pumpAndSettle();
        expect(find.text(appL10n.commonInviteJoin), findsNothing);
        Navigator.of(t.element(find.text('Dọn từ đường').last)).pop();
        await t.pumpAndSettle();

        // 2. Family member cannot spend in PlanDetailBody or delete plan step.
        state.setActingMember(famMember.id);
        await t.pumpWidget(_wrapApp(
          state,
          Scaffold(
            body: PlanDetailBody(state: state, planId: 'p_fam_legacy'),
          ),
        ));
        await t.pumpAndSettle();
        expect(find.text(appL10n.notebookRecordSpend), findsNothing);

        // Open step detail -> Delete button must be hidden for member.
        await t.tap(find.text('Đo bếp'));
        await t.pumpAndSettle();
        expect(find.text(appL10n.commonDelete), findsNothing);
        Navigator.of(t.element(find.text('Đo bếp').last)).pop();
        await t.pumpAndSettle();

        // 3. Admin opens PlanEditor on legacy leader plan and saves without changing leader -> 'Bà Ngoại' preserved!
        state.setActingMember(null);
        await t.pumpWidget(_wrapApp(
          state,
          Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: ElevatedButton(
                  onPressed: () => PlansModuleView.openPlanEditor(
                    ctx,
                    state,
                    existing: state.plans.firstWhere((p) => p.id == 'p_fam_legacy'),
                  ),
                  child: const Text('Sửa KH'),
                ),
              ),
            ),
          ),
        ));
        await t.pumpAndSettle();
        await t.tap(find.text('Sửa KH'));
        await t.pumpAndSettle();
        await t.tap(find.text(appL10n.commonSave).last);
        await t.pumpAndSettle();

        final preserved = state.plans.firstWhere((p) => p.id == 'p_fam_legacy');
        expect(preserved.leader, 'Bà Ngoại');
        expect(preserved.leaderId, isNull);
      },
    );
  });

  group('Wave 3 Group 7: TodayScreen schedule, hero count, urgent & next-7-days link', () {
    testWidgets(
      'excludes u_pstep_ from schedule, excludes completed from hero count, gates urgent task action, formats dates, and sets focusDate',
      (t) async {
        final now = DateTime(2026, 3, 10, 9, 0);
        final state = _cleanState(t, now: now, space: AppSpace.family);

        const viewer = SpaceMember(
          id: 'fm_today_v',
          name: 'Viewer Today',
          relation: 'Cháu',
          role: 'Xem',
          accessLevel: SpaceAccessLevel.viewer,
        );
        state.addSpaceMember(AppSpace.family, viewer);

        state.addTask(const HouseholdTask(
          id: 't_done_today',
          title: 'Việc đã xong hôm nay',
          assignee: 'Nguyễn An',
          dueDate: '10/03/2026',
          completed: true,
          lastCompletedAt: '2026-03-10T08:00:00.000',
          spaceOwner: AppSpace.family,
        ));
        state.addTask(const HouseholdTask(
          id: 't_od_single',
          title: 'Đóng tiền rác',
          assignee: 'Nguyễn An',
          dueDate: '5/3/2026',
          spaceOwner: AppSpace.family,
        ));
        state.addPlan(const FamilyPlan(
          id: 'p_today_step',
          title: 'Dọn kho',
          startDate: '01/03/2026',
          endDate: '20/03/2026',
          leader: 'Nguyễn An',
          spaceOwner: AppSpace.family,
          steps: [
            PlanStep(
              id: 'ps_today',
              title: 'Thu gom thùng giấy',
              dueDate: '10/03/2026',
            ),
            PlanStep(
              id: 'ps_od_single',
              title: 'Mua chổi',
              dueDate: '5/3/2026',
            ),
          ],
        ));
        // Upcoming event in next 7 days so "7 ngày tới → Xem tất cả" renders.
        state.addCustomEvent(CustomCalendarEvent(
          id: 'ev_upcoming',
          title: 'Liên hoan cuối tuần',
          solarDate: SolarDate.fromDateTime(DateTime(2026, 3, 12)),
          lunarLabel: '',
          spaceOwner: AppSpace.family,
        ));

        _setViewport(t, const Size(430, 960));
        await t.pumpWidget(_wrapApp(state, const Scaffold(body: TodayScreen())));
        await t.pumpAndSettle();

        // Hero pendingCount excludes completed today items.
        final todayActionablePending = state
            .todayUnifiedItems(spaceFilter: AppSpace.family)
            .where((i) => isActionableCalendarItem(i) && !i.isCompleted)
            .length;
        expect(
          find.text(appL10n.todayPendingTasks(todayActionablePending)),
          findsOneWidget,
        );

        // Plan step is excluded from top Today schedule (appears only lower down in Plan steps section).
        expect(find.text('Thu gom thùng giấy'), findsNothing);

        // Single-digit overdue dates formatted as '05/03'.
        expect(find.textContaining('05/03'), findsWidgets);

        // Admin sees 'Xong' urgent button for 'Đóng tiền rác'.
        expect(find.text(appL10n.commonDone), findsWidgets);

        // Switch to viewer -> urgent 'Xong' button is gated/removed for the overdue task.
        state.setActingMember(viewer.id);
        await t.pumpAndSettle();
        expect(find.text(appL10n.commonDone), findsNothing);

        // Scroll to Plan steps section -> 'Thu gom thùng giấy' appears once.
        await t.scrollUntilVisible(
          find.text('Thu gom thùng giấy'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pumpAndSettle();
        expect(find.text('Thu gom thùng giấy'), findsOneWidget);

        // Scroll to "7 ngày tới" and tap "Xem tất cả" -> pendingCalendarIntent gets focusDate == now.
        final viewAllFinder = find.text(appL10n.commonViewAll).last;
        await t.scrollUntilVisible(
          viewAllFinder,
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pumpAndSettle();
        await t.tap(viewAllFinder);
        await t.pumpAndSettle();

        final intent = state.pendingCalendarIntent;
        expect(intent, isNotNull);
        expect(intent!.focusDate, isNotNull);
        expect(isSameDay(intent.focusDate!, now), isTrue);
        expect(intent.scrollToWeekSummary, isTrue);
      },
    );
  });
}
