import 'dart:io';

import 'package:family_hub/core/l10n/app_locale.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/notifications/local_alarm_service_io.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/utils/date_format.dart';
import 'package:family_hub/core/utils/hub_clock.dart';
import 'package:family_hub/core/utils/lunar_calendar.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:family_hub/core/widgets/hub_date_time_picker.dart';
import 'package:family_hub/features/calendar/presentation/calendar_item_detail_sheet.dart';
import 'package:family_hub/features/inbox/presentation/inbox_hub_screen.dart';
import 'package:family_hub/features/notebook/presentation/tasks_plans_views.dart';
import 'package:family_hub/features/today/presentation/today_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _TogglePermissionAlarmService extends MockLocalAlarmService {
  bool granted;
  _TogglePermissionAlarmService({this.granted = false});

  @override
  Future<bool> hasNotificationPermission() async => granted;

  @override
  Future<bool> requestNotificationPermission() async => granted;
}

File _mobileFile(String relativePath) {
  final direct = File(relativePath);
  if (direct.existsSync()) return direct;
  return File('mobile/$relativePath');
}

Future<void> _loadFonts() async {
  final loader = FontLoader(AppTheme.fontFamily);
  for (final w in const ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final f = _mobileFile('assets/fonts/google_sans_flex/GoogleSansFlex-$w.ttf');
    if (f.existsSync()) {
      loader.addFont(
        Future<ByteData>.value(ByteData.sublistView(await f.readAsBytes())),
      );
    }
  }
  await loader.load();
}

void main() {
  setUpAll(_loadFonts);

  tearDown(() {
    hubNowOverride = null;
  });

  group('Android local notification configuration', () {
    test('AndroidManifest declares flutter_local_notifications receivers without exact-alarm permissions', () {
      final manifest = _mobileFile('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest, contains('com.dexterous.flutterlocalnotifications.ActionBroadcastReceiver'));
      expect(manifest, contains('com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver'));
      expect(manifest, contains('com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver'));
      expect(manifest, contains('android.intent.action.BOOT_COMPLETED'));
      expect(manifest, contains('android.intent.action.MY_PACKAGE_REPLACED'));
      expect(manifest, isNot(contains('android.permission.USE_EXACT_ALARM')));
      expect(manifest, isNot(contains('android.permission.SCHEDULE_EXACT_ALARM')));
      expect(manifest, isNot(contains('android.permission.USE_FULL_SCREEN_INTENT')));
    });

    test('NativeLocalAlarmService uses valid bare drawable icon name kept in keep.xml', () {
      expect(NativeLocalAlarmService.defaultAndroidNotificationIcon, 'ic_stat_giaky');
      expect(NativeLocalAlarmService.defaultAndroidNotificationIcon, isNot(startsWith('@drawable/')));
      expect(_mobileFile('android/app/src/main/res/drawable-hdpi/ic_stat_giaky.png').existsSync(), isTrue);
      final keepXml = _mobileFile('android/app/src/main/res/raw/keep.xml').readAsStringSync();
      expect(keepXml, contains('ic_stat_giaky'));
    });
  });

  group('Alarm lifecycle & notification toggles', () {
    test('normal loadFromStorage (migration already done) reschedules medicine, task, event, and vault reminders', () async {
      hubNowOverride = () => DateTime(2026, 12, 10, 9, 0);
      final store = MemoryKeyValueStore();
      await store.writeJson(FamilyHubState.migrationCleanSampleV1Key, {'done': true});
      await store.writeJson(FamilyHubState.migrationProvinces34V1Key, {'done': true});

      final seed = FamilyHubState(storage: MemoryKeyValueStore(), alarmService: MockLocalAlarmService());
      await seed.loadFromStorage(enableFirstRunOnboarding: false);
      await seed.addMedicineDose(
        title: 'Thuốc huyết áp',
        timeLabel: '07:00',
        dosage: '1 viên',
        memberName: 'Bố',
      );
      seed.addTask(HouseholdTask(
        id: 'task_future',
        title: 'Nộp tiền điện',
        assignee: 'An',
        dueDate: '12/12/2026',
        dueTime: '18:00',
        remindBefore: 15,
      ));
      seed.addCustomEvent(CustomCalendarEvent(
        id: 'ev_future',
        title: 'Họp gia đình',
        solarDate: const SolarDate(day: 14, month: 12, year: 2026),
        lunarLabel: '',
        startTime: '19:30',
        endTime: '20:30',
        remindBefore: 30,
      ));
      seed.addVaultDocument(const VaultDocument(
        id: 'vault_future',
        title: 'Bảo hiểm xe máy',
        type: 'Bảo hiểm',
        encryptedSize: '1 MB',
        updatedAt: '10/12/2026',
        expiryDate: '25/12/2026',
      ));
      await store.writeJson(FamilyHubState.storageKey, seed.toJson());
      seed.dispose();

      final alarms = MockLocalAlarmService();
      final loaded = FamilyHubState(storage: store, alarmService: alarms);
      addTearDown(loaded.dispose);
      await loaded.loadFromStorage(enableFirstRunOnboarding: true);

      final active = await alarms.getActiveAlarms();
      expect(active.any((a) => a.title.contains('Thuốc huyết áp')), isTrue);
      expect(active.any((a) => a.title.contains('Nộp tiền điện')), isTrue);
      expect(active.any((a) => a.title.contains('Họp gia đình')), isTrue);
      expect(active.any((a) => a.payload != null && a.payload!.contains('vault_future')), isTrue);
    });

    test('toggling notifyTasks and notifyMedicine cancels and reschedules device alarms immediately', () async {
      hubNowOverride = () => DateTime(2026, 12, 10, 9, 0);
      final alarms = MockLocalAlarmService();
      final s = FamilyHubState.sample(alarmService: alarms);
      addTearDown(s.dispose);

      await s.addMedicineDose(
        title: 'Vitamin D',
        timeLabel: '08:00',
        dosage: '1 viên',
        memberName: 'Bé',
      );
      s.addTask(HouseholdTask(
        id: 't_toggle',
        title: 'Gọi thợ điện',
        assignee: 'An',
        dueDate: '11/12/2026',
        dueTime: '10:00',
        remindBefore: 15,
      ));
      await Future<void>.delayed(Duration.zero);

      var active = await alarms.getActiveAlarms();
      expect(active.any((a) => a.title.contains('Gọi thợ điện')), isTrue);
      expect(active.any((a) => a.title.contains('Vitamin D')), isTrue);

      s.updateAppSettings(s.appSettings.copyWith(notifyTasks: false, notifyMedicine: false));
      await Future<void>.delayed(Duration.zero);
      active = await alarms.getActiveAlarms();
      expect(active.any((a) => a.title.contains('Gọi thợ điện')), isFalse);
      expect(active.any((a) => a.title.contains('Vitamin D')), isFalse);

      s.updateAppSettings(s.appSettings.copyWith(notifyTasks: true, notifyMedicine: true));
      await Future<void>.delayed(Duration.zero);
      active = await alarms.getActiveAlarms();
      expect(active.any((a) => a.title.contains('Gọi thợ điện')), isTrue);
      expect(active.any((a) => a.title.contains('Vitamin D')), isTrue);
    });

    test('refreshDeviceAlarmsOnResume and permission grant reschedule missing alarms without duplicating steady state', () async {
      hubNowOverride = () => DateTime(2026, 12, 10, 9, 0);
      final alarms = _TogglePermissionAlarmService(granted: false);
      final s = FamilyHubState(storage: MemoryKeyValueStore(), alarmService: alarms);
      addTearDown(s.dispose);
      await s.loadFromStorage(enableFirstRunOnboarding: false);
      s.completeOnboardingCreateNew(fullName: 'An', familyName: 'Nhà An');

      s.addTask(HouseholdTask(
        id: 't_perm',
        title: 'Đón con',
        assignee: 'An',
        dueDate: '11/12/2026',
        dueTime: '16:30',
        remindBefore: 15,
      ));
      await Future<void>.delayed(Duration.zero);

      // First startup snapshot records denied without rescheduling.
      await s.syncAlarmTimeZone();
      // Drop in-memory alarms as if OS dropped pre-permission schedules.
      await alarms.cancelAll();
      expect(await alarms.getActiveAlarms(), isEmpty);

      // Still denied on resume -> does not reschedule needlessly.
      await s.refreshDeviceAlarmsOnResume();
      expect(await alarms.getActiveAlarms(), isEmpty);

      // User enables notification permission in Android Settings, then resumes app.
      alarms.granted = true;
      await s.refreshDeviceAlarmsOnResume();
      expect((await alarms.getActiveAlarms()).any((a) => a.title.contains('Đón con')), isTrue);

      // Day rolls forward while permission stays true -> reschedules for the new day.
      await alarms.cancelAll();
      hubNowOverride = () => DateTime(2026, 12, 11, 8, 0);
      await s.refreshDeviceAlarmsOnResume();
      expect((await alarms.getActiveAlarms()).any((a) => a.title.contains('Đón con')), isTrue);
    });
  });

  group('Overdue detection, tags, and task form defaults', () {
    test('overdueCalendarItems includes same-day timed overdue tasks and excludes future or completed tasks', () {
      final now = DateTime(2026, 12, 11, 17, 5);
      final s = FamilyHubState.sample(alarmService: MockLocalAlarmService());
      addTearDown(s.dispose);
      s.addTask(HouseholdTask(
        id: 'today_late',
        title: 'Việc quá giờ hôm nay',
        assignee: 'An',
        dueDate: '11/12/2026',
        dueTime: '17:00',
      ));
      s.addTask(HouseholdTask(
        id: 'today_future',
        title: 'Việc chưa tới giờ hôm nay',
        assignee: 'An',
        dueDate: '11/12/2026',
        dueTime: '19:00',
      ));
      s.addTask(HouseholdTask(
        id: 'today_done',
        title: 'Việc đã xong hôm nay',
        assignee: 'An',
        dueDate: '11/12/2026',
        dueTime: '16:00',
        completed: true,
      ));

      final overdueIds = s.overdueCalendarItems(now: now).map((e) => e.sourceId).toList();
      expect(overdueIds, contains('today_late'));
      expect(overdueIds, isNot(contains('today_future')));
      expect(overdueIds, isNot(contains('today_done')));
    });

    testWidgets('TasksModuleView, TodayScreen, and UnifiedCalendarItemDetailBody display Quá hạn StatusPill and refresh on clock change', (t) async {
      hubNowOverride = () => DateTime(2026, 12, 11, 16, 55);
      final state = FamilyHubState.sample(
        storage: MemoryKeyValueStore(),
        alarmService: MockLocalAlarmService(),
      )..setSpace(AppSpace.family);
      addTearDown(state.dispose);

      // Mark existing overdue tasks completed so we isolate our timed task cleanly.
      for (final lateTask in List<HouseholdTask>.from(state.overdueTasks(now: hubNow()))) {
        state.toggleTaskCompleted(lateTask.id);
      }
      state.addTask(HouseholdTask(
        id: 'timed_check',
        title: 'Kiểm tra van nước',
        assignee: 'An',
        dueDate: '11/12/2026',
        dueTime: '17:00',
      ));

      await t.pumpWidget(
        FamilyHubScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(body: TasksModuleView(state: state)),
          ),
        ),
      );
      await t.pumpAndSettle();

      // At 16:55, not overdue yet -> no StatusPill('Quá hạn').
      expect(
        find.descendant(
          of: find.byType(StatusPill),
          matching: find.text('Quá hạn'),
        ),
        findsNothing,
      );

      // Clock advances past 17:00 and live ticker calls refreshClockDependentViews().
      hubNowOverride = () => DateTime(2026, 12, 11, 17, 1);
      state.refreshClockDependentViews();
      await t.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(StatusPill),
          matching: find.text('Quá hạn'),
        ),
        findsWidgets,
      );

      // TodayScreen also displays StatusPill('Quá hạn') and missed time caption.
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);

      await t.pumpWidget(
        FamilyHubScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(body: TodayScreen()),
          ),
        ),
      );
      await t.pumpAndSettle();

      await t.scrollUntilVisible(
        find.text('Kiểm tra van nước'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(TodayScreen),
          matching: find.byWidgetPredicate(
            (w) => w is StatusPill && w.label == 'Quá hạn',
          ),
        ),
        findsWidgets,
      );
      expect(find.textContaining('Quá hạn 11/12 lúc 17:00'), findsOneWidget);

      // Calendar item detail sheet also renders StatusPill('Quá hạn').
      final calItem = state
          .overdueCalendarItems(now: hubNow())
          .firstWhere((e) => e.sourceId == 'timed_check');
      await t.pumpWidget(
        FamilyHubScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: UnifiedCalendarItemDetailBody(
                  item: calItem,
                  state: state,
                  embedded: true,
                  onClose: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(UnifiedCalendarItemDetailBody),
          matching: find.byWidgetPredicate(
            (w) => w is StatusPill && w.label == 'Quá hạn',
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('openTaskForm auto-fills today dueDate and defaults on-time reminder when picking dueTime', (t) async {
      hubNowOverride = () => DateTime(2026, 12, 11, 7, 0);
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);

      final alarms = MockLocalAlarmService();
      final state = FamilyHubState.sample(
        storage: MemoryKeyValueStore(),
        alarmService: alarms,
      )..setSpace(AppSpace.family);
      addTearDown(state.dispose);

      await t.pumpWidget(
        FamilyHubScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: Builder(
                builder: (ctx) => Center(
                  child: ElevatedButton(
                    onPressed: () => openTaskForm(ctx, state),
                    child: const Text('OpenForm'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();

      await t.tap(find.text('OpenForm'));
      await t.pumpAndSettle();

      // Enter task title in first TextField.
      await t.enterText(find.byType(TextField).first, 'Nhắc tắt bếp');
      await t.pumpAndSettle();

      // Open HubTimePickerField (initialTime defaults to 08:00) and confirm.
      await t.ensureVisible(find.byType(HubTimePickerField));
      await t.tap(find.byType(HubTimePickerField));
      await t.pumpAndSettle();
      await t.tap(find.text(appL10n.pickerChooseTime));
      await t.pumpAndSettle();

      // Today's formatted dueDate appears automatically in HubDatePickerField.
      expect(find.text(formatDdMmYyyy(DateTime(2026, 12, 11))), findsOneWidget);

      // Save task.
      await t.tap(find.text(appL10n.commonSave));
      await t.pumpAndSettle();

      final created = state.tasks.firstWhere((x) => x.title == 'Nhắc tắt bếp');
      expect(created.dueDate, '11/12/2026');
      expect(created.dueTime, '08:00');
      expect(created.remindBefore, 0);

      final active = await alarms.getActiveAlarms();
      expect(
        active.any((a) =>
            a.title.contains('Nhắc tắt bếp') &&
            a.scheduledTime == DateTime(2026, 12, 11, 8, 0)),
        isTrue,
      );
    });
  });

  group('Future task completion lock regression', () {
    testWidgets('UnifiedCalendarItemDetailBody hides CTA and shows unlock date for future occurrence', (t) async {
      hubNowOverride = () => DateTime(2026, 12, 11, 9, 0);
      final state = FamilyHubState(
        storage: MemoryKeyValueStore(),
        alarmService: MockLocalAlarmService(),
      )..setSpace(AppSpace.family);
      addTearDown(state.dispose);

      state.addTask(HouseholdTask(
        id: 'daily_future_cal',
        title: 'Tưới cây ban công',
        assignee: '',
        dueDate: '11/12/2026',
        recurrence: 'Hằng ngày',
      ));
      state.toggleTaskCompleted('daily_future_cal');

      final tomorrow = DateTime(2026, 12, 12);
      final calItem = state
          .unifiedEventsForDate(tomorrow)
          .firstWhere((e) => e.sourceId == 'daily_future_cal');
      expect(calItem.isCompleted, isFalse);

      await t.pumpWidget(
        FamilyHubScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: UnifiedCalendarItemDetailBody(
                  item: calItem,
                  state: state,
                  embedded: true,
                  onClose: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();

      expect(find.text(appL10n.calendarMarkDone), findsNothing);
      expect(find.text(appL10n.calendarMarkNotDone), findsNothing);
      expect(find.text(appL10n.taskLockedUntilDueDate(formatDdMm(tomorrow))), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
    });

    testWidgets('TasksModuleView locks future task until due day and unlocks when clock advances', (t) async {
      hubNowOverride = () => DateTime(2026, 12, 11, 9, 0);
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);

      final state = FamilyHubState(
        storage: MemoryKeyValueStore(),
        alarmService: MockLocalAlarmService(),
      )..setSpace(AppSpace.family);
      addTearDown(state.dispose);

      state.addTask(HouseholdTask(
        id: 'fut_ui_task',
        title: 'Nộp hồ sơ thuế',
        assignee: '',
        dueDate: '12/12/2026',
        dueTime: '14:00',
      ));

      await t.pumpWidget(
        FamilyHubScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(body: TasksModuleView(state: state)),
          ),
        ),
      );
      await t.pumpAndSettle();

      expect(find.text('Nộp hồ sơ thuế'), findsOneWidget);
      expect(find.byType(Checkbox), findsNothing);
      final lockIcon = find.byIcon(Icons.lock_outline_rounded);
      expect(lockIcon, findsOneWidget);

      await t.tap(lockIcon);
      await t.pumpAndSettle();
      expect(
        find.text(appL10n.taskLockedUntilDueDate('12/12')),
        findsOneWidget,
      );
      expect(state.tasks.single.completed, isFalse);

      // Let the lock SnackBar finish auto-dismissing, then advance clock to due date 12/12/2026.
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      hubNowOverride = () => DateTime(2026, 12, 12, 8, 0);
      state.refreshClockDependentViews();
      await t.pumpAndSettle();

      expect(find.byIcon(Icons.lock_outline_rounded), findsNothing);
      final cb = find.byType(Checkbox);
      expect(cb, findsOneWidget);
      await t.tap(cb);
      await t.pumpAndSettle();
      expect(state.tasks.single.completed, isTrue);
    });

    testWidgets('InboxHubScreen hides quick-complete action for locked future task notification and unlocks on due date', (t) async {
      hubNowOverride = () => DateTime(2026, 12, 11, 9, 0);
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);

      final state = FamilyHubState(
        storage: MemoryKeyValueStore(),
        alarmService: MockLocalAlarmService(),
      )..setSpace(AppSpace.family);
      addTearDown(state.dispose);

      final futTask = HouseholdTask(
        id: 'inbox_fut',
        title: 'Đóng học phí kỳ 2',
        assignee: '',
        dueDate: '12/12/2026',
      );
      state.addTask(futTask);
      expect(state.hasTaskCompletionPermission(futTask), isTrue);

      await state.dispatchLocalNotification(
        notification: HubNotification(
          id: 'notif_fut_task',
          space: AppSpace.family,
          priority: NotificationPriority.p1Action,
          category: NotificationCategory.task,
          title: 'Nhắc việc: Đóng học phí kỳ 2',
          body: 'Hạn 12/12',
          createdAtIso: hubNow().toIso8601String(),
          timeLabel: 'Ngày mai',
          actionType: NotificationActionType.completeTask,
          actionTargetId: 'inbox_fut',
          actionLabel: appL10n.commonDone,
        ),
      );

      await t.pumpWidget(
        FamilyHubScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const InboxHubScreen(),
          ),
        ),
      );
      await t.pumpAndSettle();

      expect(find.text('Nhắc việc: Đóng học phí kỳ 2'), findsOneWidget);
      expect(find.text(appL10n.commonDone), findsNothing);

      // Clock reaches due date 12/12/2026 -> quick action becomes visible and completes the task.
      hubNowOverride = () => DateTime(2026, 12, 12, 8, 0);
      state.refreshClockDependentViews();
      await t.pumpAndSettle();

      final doneBtn = find.text(appL10n.commonDone);
      expect(doneBtn, findsWidgets);
      await t.tap(doneBtn.first);
      await t.pumpAndSettle();
      expect(state.tasks.firstWhere((x) => x.id == 'inbox_fut').completed, isTrue);
    });
  });
}
