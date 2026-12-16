import 'package:family_hub/core/l10n/app_locale.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/notifications/local_alarm_service_io.dart';
import 'package:family_hub/core/notifications/notification_deep_link.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/utils/hub_clock.dart';
import 'package:family_hub/core/utils/lunar_calendar.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:family_hub/features/calendar/presentation/calendar_screen.dart';
import 'package:family_hub/features/inbox/presentation/inbox_hub_screen.dart';
import 'package:family_hub/features/settings/presentation/settings_screen.dart';
import 'package:family_hub/main.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

class _Wave2RecordingAlarmService extends MockLocalAlarmService {
  int requestPermissionCalls = 0;
  int medicineScheduleCalls = 0;
  int oneShotScheduleCalls = 0;
  final List<int> cancelledIds = [];

  @override
  Future<bool> requestNotificationPermission() {
    requestPermissionCalls++;
    return super.requestNotificationPermission();
  }

  @override
  Future<void> scheduleMedicineReminder({
    required int id,
    required String title,
    required String body,
    required DateTime time,
    bool weekly = false,
    String? payload,
  }) {
    medicineScheduleCalls++;
    return super.scheduleMedicineReminder(
      id: id,
      title: title,
      body: body,
      time: time,
      weekly: weekly,
      payload: payload,
    );
  }

  @override
  Future<void> scheduleOneShotReminder({
    required int id,
    required String title,
    required String body,
    required DateTime time,
    bool isEmergency = false,
    String? payload,
  }) {
    oneShotScheduleCalls++;
    return super.scheduleOneShotReminder(
      id: id,
      title: title,
      body: body,
      time: time,
      isEmergency: isEmergency,
      payload: payload,
    );
  }

  @override
  Future<void> cancelReminder(int id) {
    cancelledIds.add(id);
    return super.cancelReminder(id);
  }

  void clearCounters() {
    requestPermissionCalls = 0;
    medicineScheduleCalls = 0;
    oneShotScheduleCalls = 0;
    cancelledIds.clear();
  }
}

FamilyHubState _cleanState(
  WidgetTester? t, {
  required DateTime now,
  _Wave2RecordingAlarmService? alarms,
}) {
  hubNowOverride = () => now;
  final state = FamilyHubState(
    storage: MemoryKeyValueStore(),
    alarmService: alarms ?? _Wave2RecordingAlarmService(),
  );
  state.completeOnboardingCreateNew(
    fullName: 'Nguyễn An',
    familyName: 'Gia đình An',
  );
  state.setSpace(AppSpace.family);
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

Future<void> _pumpInbox(WidgetTester t, FamilyHubState state) async {
  _setViewport(t, const Size(420, 860));
  await t.pumpWidget(
    FamilyHubScope(
      state: state,
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: const InboxHubScreen(initialTab: 0),
      ),
    ),
  );
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

Future<void> _expandGroupsAndScrollTo(WidgetTester t, Finder target) async {
  for (var i = 0; i < 6; i++) {
    final collapsed = find.byIcon(Icons.expand_more_rounded);
    if (collapsed.evaluate().isEmpty) break;
    await t.tap(collapsed.first);
    await t.pumpAndSettle();
  }
  await t.scrollUntilVisible(
    target,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() {
    tz_data.initializeTimeZones();
  });

  tearDown(() {
    hubNowOverride = null;
  });

  group('Wave 2: Alarm IDs & Medicine Scheduling', () {
    test('các dải mã báo thức tách bạch hoàn toàn và ổn định', () {
      const inputs = ['same_id', 'task_1', 'ev_1', 'doc_1', 'push_1', 'abc'];
      final allIds = <int>{};
      for (final key in inputs) {
        final taskId = FamilyHubState.taskAlarmId(key);
        final eventId = FamilyHubState.eventAlarmId(key);
        final instantId = FamilyHubState.instantNotificationId(key);
        final pushId = FamilyHubState.foregroundPushNotificationId(key);
        final vaultId = FamilyHubState.vaultAlarmId(key, 30);
        final medSlotId = medicineSlotAlarmId(4242, inputs.indexOf(key) + 1);

        expect(taskId, inInclusiveRange(700000000, 799999999));
        expect(eventId, inInclusiveRange(800000000, 899999999));
        expect(instantId, inInclusiveRange(900000000, 999999999));
        expect(pushId, inInclusiveRange(1000000000, 1099999999));
        expect(vaultId, inInclusiveRange(1200000000, 1399999999));
        expect(medSlotId, inInclusiveRange(1500000000, 2139999999));

        expect(taskId, equals(FamilyHubState.taskAlarmId(key)));
        expect(eventId, equals(FamilyHubState.eventAlarmId(key)));
        expect(instantId, equals(FamilyHubState.instantNotificationId(key)));
        expect(
          pushId,
          equals(FamilyHubState.foregroundPushNotificationId(key)),
        );
        expect(vaultId, equals(FamilyHubState.vaultAlarmId(key, 30)));

        final bandSet = {taskId, eventId, instantId, pushId, vaultId, medSlotId};
        expect(bandSet.length, 6);
        allIds.addAll(bandSet);
      }
      expect(allIds.length, inputs.length * 6);
    });

    test('resolveMedicineMatchComponents không đặt lặp sớm cho liều bắt đầu ở tương lai', () {
      final loc = tz.getLocation('Asia/Ho_Chi_Minh');
      final now = tz.TZDateTime(loc, 2026, 12, 16, 9, 0); // Thứ 4

      // Chưa tới ngày bắt đầu (20/12 > 17/12): một lần (null), không lặp sớm ngày mai.
      final futureDaily = tz.TZDateTime(loc, 2026, 12, 20, 8, 0);
      expect(
        NativeLocalAlarmService.resolveMedicineMatchComponents(
          futureDaily,
          now,
          weekly: false,
        ),
        isNull,
      );

      // Liều hằng ngày đang hiệu lực (lần kế 17/12 08:00): lặp theo giờ hằng ngày.
      final activeDaily = tz.TZDateTime(loc, 2026, 12, 17, 8, 0);
      expect(
        NativeLocalAlarmService.resolveMedicineMatchComponents(
          activeDaily,
          now,
          weekly: false,
        ),
        DateTimeComponents.time,
      );

      // Liều theo thứ đang hiệu lực (thứ 2 tới 21/12 08:00): lặp theo thứ + giờ.
      final activeWeekly = tz.TZDateTime(loc, 2026, 12, 21, 8, 0);
      expect(
        NativeLocalAlarmService.resolveMedicineMatchComponents(
          activeWeekly,
          now,
          weekly: true,
        ),
        DateTimeComponents.dayOfWeekAndTime,
      );

      // Liều theo thứ bắt đầu tuần sau nữa (28/12 > 21/12): một lần (null).
      final futureWeekly = tz.TZDateTime(loc, 2026, 12, 28, 8, 0);
      expect(
        NativeLocalAlarmService.resolveMedicineMatchComponents(
          futureWeekly,
          now,
          weekly: true,
        ),
        isNull,
      );
    });
  });

  group('Wave 2: Payloads, Deep Links & Event DST', () {
    test('thuốc, việc nhà, sự kiện và dispatchLocalNotification gắn payload JSON đầy đủ', () async {
      final now = DateTime(2026, 12, 16, 8, 0);
      hubNowOverride = () => now;
      final alarms = _Wave2RecordingAlarmService();
      final state = FamilyHubState(
        storage: MemoryKeyValueStore(),
        alarmService: alarms,
      );
      addTearDown(state.dispose);
      state.completeOnboardingCreateNew(
        fullName: 'Nguyễn An',
        familyName: 'Gia đình An',
      );
      state.setSpace(AppSpace.family);

      await state.addMedicineDose(
        title: 'Vitamin D3',
        timeLabel: '20:00',
        dosage: '1 viên',
        memberName: 'Nguyễn An',
      );
      state.addTask(
        const HouseholdTask(
          id: 't_payload_1',
          title: 'Đóng tiền điện',
          assignee: 'Nguyễn An',
          dueDate: '16/12/2026',
          dueTime: '18:00',
          remindBefore: 30,
        ),
      );
      state.addCustomEvent(
        const CustomCalendarEvent(
          id: 'ev_payload_1',
          title: 'Họp lớp',
          solarDate: SolarDate(day: 20, month: 12, year: 2026),
          lunarLabel: '12/11 Âm',
          startTime: '19:00',
          remindBefore: 60,
        ),
      );
      await state.dispatchLocalNotification(
        nowOverride: now,
        notification: HubNotification(
          id: 'inst_1',
          space: AppSpace.family,
          priority: NotificationPriority.p2Reminder,
          category: NotificationCategory.task,
          title: 'Nhắc thử',
          body: 'Nội dung',
          createdAtIso: now.toIso8601String(),
          timeLabel: 'Vừa xong',
          actionType: NotificationActionType.completeTask,
          actionTargetId: 't_payload_1',
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final scheduled = await alarms.getActiveAlarms();
      final medAlarm = scheduled.firstWhere(
        (a) => a.id == state.medicineDoses.first.alarmId,
      );
      final medLink = NotificationDeepLink.decodePayload(medAlarm.payload);
      expect(medLink, isNotNull);
      expect(medLink!.type, 'medicine');
      expect(medLink.targetId, '${state.medicineDoses.first.alarmId}');
      expect(medLink.appSpace, AppSpace.family);

      final taskAlarm = scheduled.firstWhere(
        (a) => a.id == FamilyHubState.taskAlarmId('t_payload_1'),
      );
      final taskLink = NotificationDeepLink.decodePayload(taskAlarm.payload);
      expect(taskLink, isNotNull);
      expect(taskLink!.type, 'task');
      expect(taskLink.targetId, 't_payload_1');

      final eventAlarm = scheduled.firstWhere(
        (a) => a.id == FamilyHubState.eventAlarmId('ev_payload_1'),
      );
      final eventLink = NotificationDeepLink.decodePayload(eventAlarm.payload);
      expect(eventLink, isNotNull);
      expect(eventLink!.type, 'event');
      expect(eventLink.targetId, 'ev_payload_1');
      expect(eventLink.extras['focusDate'], '20/12/2026');

      expect(alarms.instantDispatches, hasLength(1));
      expect(
        alarms.instantDispatches.single.id,
        FamilyHubState.instantNotificationId('inst_1'),
      );
      final instLink =
          NotificationDeepLink.decodePayload(alarms.instantDispatches.single.payload);
      expect(instLink, isNotNull);
      expect(instLink!.type, 'task');
      expect(instLink.targetId, 't_payload_1');
    });

    testWidgets('NotificationDeepLinkRouter mở đúng medicine, event và inbox ở chế độ thường & Cao tuổi', (t) async {
      final now = DateTime(2026, 12, 16, 10, 0);
      final state = _cleanState(t, now: now);

      await t.pumpWidget(FamilyHubApp(initialState: state));
      await t.pumpAndSettle();

      BuildContext ctx() => t.element(find.byType(Scaffold).first);

      // Normal mode: medicine -> opens 'health' notebook module
      final medOpened = await NotificationDeepLinkRouter.open(
        ctx(),
        state,
        null,
        const NotificationDeepLink(type: 'medicine', space: 'personal', targetId: '11'),
      );
      expect(medOpened, isTrue);
      expect(state.activeSpace, AppSpace.personal);
      expect(state.consumeNotebookModule(), 'health');

      // Normal mode: event -> sets calendar intent with focusDate & spaceFilter
      final eventOpened = await NotificationDeepLinkRouter.open(
        ctx(),
        state,
        null,
        const NotificationDeepLink(
          type: 'event',
          space: 'family',
          targetId: 'ev_1',
          extras: {'focusDate': '25/12/2026'},
        ),
      );
      expect(eventOpened, isTrue);
      final intent = state.consumeCalendarNavIntent();
      expect(intent, isNotNull);
      expect(intent!.focusDate, DateTime(2026, 12, 25));
      expect(intent.spaceFilter, AppSpace.family);

      // inbox -> pushes InboxHubScreen
      final inboxOpened = await NotificationDeepLinkRouter.open(
        ctx(),
        state,
        null,
        const NotificationDeepLink(type: 'inbox', space: 'family'),
      );
      expect(inboxOpened, isTrue);
      await t.pumpAndSettle();
      expect(find.byType(InboxHubScreen), findsOneWidget);
      Navigator.of(t.element(find.byType(InboxHubScreen))).pop();
      await t.pumpAndSettle();

      // Switch to Senior mode
      state.updateAppSettings(state.appSettings.copyWith(launchInSeniorMode: true));
      await t.pumpAndSettle();
      expect(state.isSeniorMode, isTrue);

      final seniorMed = await NotificationDeepLinkRouter.open(
        ctx(),
        state,
        null,
        const NotificationDeepLink(type: 'medicine', space: 'family', targetId: '11'),
      );
      expect(seniorMed, isTrue);
      expect(state.pendingNotebookModule, isNull);
      expect(state.activeSpace, AppSpace.family);

      final seniorEvent = await NotificationDeepLinkRouter.open(
        ctx(),
        state,
        null,
        const NotificationDeepLink(
          type: 'event',
          space: 'family',
          targetId: 'ev_1',
          extras: {'focusDate': '26/12/2026'},
        ),
      );
      expect(seniorEvent, isTrue);
      await t.pumpAndSettle();
      expect(find.byType(CalendarScreen), findsOneWidget);
      Navigator.of(t.element(find.byType(CalendarScreen))).pop();
      await t.pumpAndSettle();

      await t.pumpWidget(const SizedBox());
    });

    test('bật/tắt notifyInvitations huỷ và đặt lại chuông sự kiện; nextEventDay chuẩn qua năm/tháng', () async {
      final now = DateTime(2026, 12, 30, 8, 0);
      hubNowOverride = () => now;
      final alarms = _Wave2RecordingAlarmService();
      final state = FamilyHubState(
        storage: MemoryKeyValueStore(),
        alarmService: alarms,
      );
      addTearDown(state.dispose);
      state.completeOnboardingCreateNew(
        fullName: 'Nguyễn An',
        familyName: 'Gia đình An',
      );
      state.setSpace(AppSpace.family);

      const ev = CustomCalendarEvent(
        id: 'ev_ny_1',
        title: 'Chúc mừng năm mới',
        solarDate: SolarDate(day: 2, month: 1, year: 2027),
        lunarLabel: '24/11 Âm',
        startTime: '09:00',
        remindBefore: 60,
        repeatYearlySolar: true,
      );
      state.addCustomEvent(ev);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final evAlarmId = FamilyHubState.eventAlarmId('ev_ny_1');
      expect((await alarms.getActiveAlarms()).any((a) => a.id == evAlarmId), isTrue);
      expect(state.nextEventDay(ev, now), DateTime(2027, 1, 2));
      expect(state.eventReminderTime(ev, now), DateTime(2027, 1, 2, 8, 0));

      // Tắt notifyInvitations -> huỷ nhắc sự kiện
      state.updateAppSettings(state.appSettings.copyWith(notifyInvitations: false));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect((await alarms.getActiveAlarms()).any((a) => a.id == evAlarmId), isFalse);
      expect(alarms.cancelledIds, contains(evAlarmId));

      // Bật lại notifyInvitations -> đặt lại nhắc sự kiện
      state.updateAppSettings(state.appSettings.copyWith(notifyInvitations: true));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect((await alarms.getActiveAlarms()).any((a) => a.id == evAlarmId), isTrue);
    });
  });

  group('Wave 2: Quiet Hours & Settings Test Notif', () {
    test('isWithinQuietHours an toàn trước chuỗi sai định dạng', () {
      final probe = DateTime(2026, 12, 16, 0, 15);
      expect(isWithinQuietHours(probe, '', '06:00'), isFalse);
      expect(isWithinQuietHours(probe, 'invalid', '06:00'), isFalse);
      expect(isWithinQuietHours(probe, '25:00', '06:00'), isFalse);
      expect(isWithinQuietHours(probe, '22:99', '06:00'), isFalse);
      expect(isWithinQuietHours(probe, '-1:00', '06:00'), isFalse);
      expect(isWithinQuietHours(probe, '22:00', 'bad'), isFalse);
      expect(isWithinQuietHours(probe, '22:00', '22:00'), isFalse);

      expect(
        isWithinQuietHours(DateTime(2026, 12, 16, 23, 0), '22:00', '06:30'),
        isTrue,
      );
      expect(
        isWithinQuietHours(DateTime(2026, 12, 16, 12, 0), '22:00', '06:30'),
        isFalse,
      );
      expect(
        isWithinQuietHours(DateTime(2026, 12, 16, 14, 0), '13:00', '15:00'),
        isTrue,
      );
    });

    testWidgets('nút Gửi thử thông báo gọi requestNotificationPermissionIfNeeded(force: true) và gửi thông báo', (t) async {
      final now = DateTime(2026, 12, 16, 10, 0);
      final alarms = _Wave2RecordingAlarmService();
      final state = _cleanState(t, now: now, alarms: alarms);

      // Verify denied permission still reports false cleanly via state
      alarms.grantOnPermissionRequest = false;
      expect(await state.requestNotificationPermissionIfNeeded(force: true), isFalse);
      expect(alarms.requestPermissionCalls, 1);

      alarms.clearCounters();
      alarms.grantOnPermissionRequest = true;

      _setViewport(t, const Size(430, 900));
      await t.pumpWidget(
        FamilyHubScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(body: SettingsScreen(initialTab: 0)),
          ),
        ),
      );
      await t.pumpAndSettle();

      final btn = find.text(appL10n.settingsSendTestNotif);
      await t.scrollUntilVisible(
        btn,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      await t.tap(btn);
      await t.pumpAndSettle();

      expect(alarms.requestPermissionCalls, 1);
      expect(alarms.instantDispatches, hasLength(1));
      expect(find.text(appL10n.settingsTestNotifSent), findsOneWidget);
    });
  });

  group('Wave 2: Inbox Compute, Guards & Routing', () {
    test('computeInboxNotifications: dueDay khoản vay, gating từng loại, mute category và quyền xem', () async {
      final now = DateTime(2026, 12, 16, 10, 0);
      hubNowOverride = () => now;
      final alarms = _Wave2RecordingAlarmService();
      final state = FamilyHubState(
        storage: MemoryKeyValueStore(),
        alarmService: alarms,
      );
      addTearDown(state.dispose);
      state.completeOnboardingCreateNew(
        fullName: 'Nguyễn An',
        familyName: 'Gia đình An',
      );
      state.setSpace(AppSpace.family);

      state.addSpaceMember(
        AppSpace.family,
        const SpaceMember(
          id: 'm_viewer',
          name: 'Người Xem',
          relation: 'Cháu',
          role: 'Chỉ xem',
          accessLevel: SpaceAccessLevel.viewer,
        ),
      );

      // Loan dueDay == 0 falls back to dueDate day (18, within 3-day window)
      state.addLoan(
        const LoanRecord(
          id: 'loan_d0',
          title: 'Vay sửa nhà',
          lender: 'Ngân hàng A',
          remainingAmount: 50000000,
          monthlyPayment: 2000000,
          dueDate: '18/12/2026',
          dueDay: 0,
        ),
      );

      await state.addMedicineDose(
        title: 'Thuốc ho',
        timeLabel: '08:00',
        dosage: '1 viên',
        memberName: 'Nguyễn An',
      );
      state.addTask(
        const HouseholdTask(
          id: 'task_gate',
          title: 'Quét sân',
          assignee: 'Nguyễn An',
          dueDate: '16/12/2026',
        ),
      );
      state.addCustomEvent(
        const CustomCalendarEvent(
          id: 'ev_gate',
          title: 'Tiệc tối',
          solarDate: SolarDate(day: 16, month: 12, year: 2026),
          lunarLabel: '08/11 Âm',
          startTime: '10:15',
          remindBefore: 30,
        ),
      );
      state.addVital(
        personId: 'p1',
        personName: 'Bà Nội',
        kind: 'bp',
        value: 185,
        value2: 110,
        at: now,
      );
      state.addRecurringBill(
        const RecurringBill(
          id: 'bill_gate',
          title: 'Tiền internet',
          estimatedAmount: 250000,
          dueDayOfMonth: 16,
        ),
      );

      // Inject a pending ProfileClaimRequest
      state.applyRemoteJson({
        'claimRequests': [
          const ProfileClaimRequest(
            id: 'claim_1',
            spaceInstanceId: 'family_default',
            spaceType: AppSpace.family,
            targetPersonId: 'p1',
            targetPersonName: 'Bà Nội',
            requesterName: 'Nguyễn Bình',
            requesterAccountId: 'acc_2',
            matchReason: 'Khớp tên',
            createdAtIso: '2026-12-16T09:00:00.000',
          ).toJson(),
        ],
      });

      final initial = state.computeInboxNotifications(referenceTime: now);
      final loanNotif = initial.firstWhere((n) => n.id == 'live_loan_loan_d0');
      expect(loanNotif.body, contains('18'));
      expect(loanNotif.timeLabel, contains('18'));
      expect(initial.any((n) => n.id == 'live_claim_claim_1'), isTrue);
      expect(initial.any((n) => n.id == 'live_task_task_gate'), isTrue);
      expect(initial.any((n) => n.id == 'live_event_ev_gate'), isTrue);
      expect(initial.any((n) => n.id.startsWith('live_med_')), isTrue);
      expect(initial.any((n) => n.id.startsWith('live_vital_')), isTrue);

      // Category mute helper includes NotificationCategory.task
      expect(state.muteLabelFor(NotificationCategory.task), isNotNull);
      state.muteNotificationCategory(NotificationCategory.task, mute: true);
      expect(state.appSettings.notifyTasks, isFalse);
      final afterTasksOff = state.computeInboxNotifications(referenceTime: now);
      expect(afterTasksOff.any((n) => n.id == 'live_task_task_gate'), isFalse);

      state.updateAppSettings(
        state.appSettings.copyWith(
          notifyInvitations: false,
          notifyMedicine: false,
          notifyCareCircle: false,
        ),
      );
      final afterMoreOff = state.computeInboxNotifications(referenceTime: now);
      expect(afterMoreOff.any((n) => n.id == 'live_event_ev_gate'), isFalse);
      expect(afterMoreOff.any((n) => n.id.startsWith('live_med_')), isFalse);
      expect(afterMoreOff.any((n) => n.id.startsWith('live_vital_')), isFalse);

      // Re-enable toggles and switch to viewer acting member
      state.updateAppSettings(
        state.appSettings.copyWith(
          notifyTasks: true,
          notifyInvitations: true,
          notifyMedicine: true,
          notifyCareCircle: true,
        ),
      );
      state.setActingMember('m_viewer');

      final viewerFeed = state.computeInboxNotifications(referenceTime: now);
      expect(viewerFeed.any((n) => n.id == 'live_claim_claim_1'), isFalse);
      final viewerMed = viewerFeed.firstWhere((n) => n.id.startsWith('live_med_'));
      expect(viewerMed.actionType, NotificationActionType.none);
      final viewerBill = viewerFeed.firstWhere((n) => n.id == 'live_bill_bill_gate');
      expect(viewerBill.actionType, NotificationActionType.none);
    });

    testWidgets('bấm từng dòng live_loan_, live_pstep_, live_service_, live_study_, live_vital_ điều hướng đúng module', (t) async {
      final now = DateTime(2026, 12, 16, 10, 0);

      // 1. live_loan_ -> 'loans'
      {
        final state = _cleanState(t, now: now);
        state.addLoan(
          const LoanRecord(
            id: 'l_nav',
            title: 'Trả góp tủ lạnh',
            lender: 'HomeCredit',
            remainingAmount: 5000000,
            monthlyPayment: 500000,
            dueDate: '16/12/2026',
            dueDay: 16,
          ),
        );
        await _pumpInbox(t, state);
        final target = find.textContaining('Trả góp tủ lạnh');
        await _expandGroupsAndScrollTo(t, target);
        await t.tap(target.first);
        await t.pumpAndSettle();
        expect(state.consumeNotebookModule(), 'loans');
      }

      // 2. live_pstep_ -> 'plans'
      {
        final state = _cleanState(t, now: now);
        state.addPlan(
          const FamilyPlan(
            id: 'pl_nav',
            title: 'Sửa mái hiên',
            startDate: '10/12/2026',
            endDate: '20/12/2026',
            leader: 'Nguyễn An',
            steps: [
              PlanStep(
                id: 'ps_nav',
                title: 'Mua tôn lạnh',
                dueDate: '16/12/2026',
              ),
            ],
          ),
        );
        await _pumpInbox(t, state);
        final target = find.textContaining('Mua tôn lạnh');
        await _expandGroupsAndScrollTo(t, target);
        await t.tap(target.first);
        await t.pumpAndSettle();
        expect(state.consumeNotebookModule(), 'plans');
      }

      // 3. live_service_ -> 'vehicles'
      {
        final state = _cleanState(t, now: now);
        state.addVehicle(
          const VehicleRecord(
            id: 'v_nav',
            name: 'Xe máy Vision',
            plate: '29A1-12345',
            driver: 'Nguyễn An',
            odometerKm: 5000,
            inspectionDue: '',
            insuranceDue: '',
          ),
        );
        state.addMaintenance(
          vehicleId: 'v_nav',
          kind: 'Thay nhớt',
          km: 5000,
          nextKm: 5100,
          nextDate: '17/12/2026',
          at: DateTime(2026, 12, 1),
        );
        await _pumpInbox(t, state);
        final target = find.textContaining('Xe máy Vision');
        await _expandGroupsAndScrollTo(t, target);
        await t.tap(target.first);
        await t.pumpAndSettle();
        expect(state.consumeNotebookModule(), 'vehicles');
      }

      // 4. live_study_ -> 'education'
      {
        final state = _cleanState(t, now: now);
        state.addExamSchedule(
          const ExamSchedule(
            id: 'ex_nav',
            studentName: 'Bé Bắp',
            title: 'Thi Toán cuối kỳ',
            examDate: '17/12/2026',
          ),
        );
        await _pumpInbox(t, state);
        final target = find.textContaining('Thi Toán cuối kỳ');
        await _expandGroupsAndScrollTo(t, target);
        await t.tap(target.first);
        await t.pumpAndSettle();
        expect(state.consumeNotebookModule(), 'education');
      }

      // 5. live_vital_ -> 'health'
      {
        final state = _cleanState(t, now: now);
        state.addVital(
          personId: 'p_vital',
          personName: 'Ông Nội',
          kind: 'bp',
          value: 190,
          value2: 110,
          at: now,
        );
        await _pumpInbox(t, state);
        final target = find.textContaining('Ông Nội');
        await _expandGroupsAndScrollTo(t, target);
        await t.tap(target.first);
        await t.pumpAndSettle();
        expect(state.consumeNotebookModule(), 'health');
      }
    });

    testWidgets('nút thao tác Inbox không đảo ngược mục đã xong và không đánh dấu đã đọc khi bị khoá hoặc thiếu quyền', (t) async {
      final now = DateTime(2026, 12, 16, 10, 0);

      // 1. Saved notification for future locked task hides button and stays unread
      {
        final state = _cleanState(t, now: now);
        state.addTask(
          const HouseholdTask(
            id: 'task_future_lock',
            title: 'Việc ngày mai',
            assignee: 'Nguyễn An',
            dueDate: '17/12/2026',
          ),
        );
        await state.dispatchLocalNotification(
          nowOverride: now,
          notification: HubNotification(
            id: 'saved_locked_task',
            space: AppSpace.family,
            priority: NotificationPriority.p2Reminder,
            category: NotificationCategory.task,
            title: 'Nhắc việc bị khoá',
            body: 'Ngày mai mới tới hạn',
            createdAtIso: now.toIso8601String(),
            timeLabel: 'Vừa xong',
            actionType: NotificationActionType.completeTask,
            actionTargetId: 'task_future_lock',
            actionLabel: appL10n.commonCompleted,
          ),
        );
        await _pumpInbox(t, state);
        expect(find.byType(HubRowAction), findsNothing);
      }

      // 2. Medicine dose already taken right before tap is NOT flipped back to untaken
      {
        final state = _cleanState(t, now: now);
        await state.addMedicineDose(
          title: 'Omega 3',
          timeLabel: '08:00',
          dosage: '1 viên',
          memberName: 'Nguyễn An',
        );
        final dose = state.medicineDoses.first;
        await _pumpInbox(t, state);
        final medBtn = find.byType(HubRowAction).first;

        await state.toggleMedicineTaken(dose.alarmId, now: now);
        expect(state.isDoseTakenOn(state.medicineDoses.first, now), isTrue);

        await t.tap(medBtn);
        await t.pumpAndSettle();
        expect(state.isDoseTakenOn(state.medicineDoses.first, now), isTrue);
      }

      // 3. Bill already paid right before tap is NOT flipped back to unpaid
      {
        final state = _cleanState(t, now: now);
        state.addRecurringBill(
          const RecurringBill(
            id: 'bill_stale',
            title: 'Tiền nước',
            estimatedAmount: 150000,
            dueDayOfMonth: 16,
          ),
        );
        await _pumpInbox(t, state);
        final billBtn = find.byType(HubRowAction).first;

        state.toggleRecurringBillPaid('bill_stale', now: now);
        expect(state.recurringBills.first.paidIn(now), isTrue);

        await t.tap(billBtn);
        await t.pumpAndSettle();
        expect(state.recurringBills.first.paidIn(now), isTrue);
      }

      // 4. Unauthorized tap after switching to viewer leaves notification unread and task incomplete
      {
        final state = _cleanState(t, now: now);
        state.addSpaceMember(
          AppSpace.family,
          const SpaceMember(
            id: 'm_viewer_tap',
            name: 'Khách',
            relation: 'Khách',
            role: 'Chỉ xem',
            accessLevel: SpaceAccessLevel.viewer,
          ),
        );
        state.addTask(
          const HouseholdTask(
            id: 'task_unauth',
            title: 'Tưới cây',
            assignee: 'Nguyễn An',
            dueDate: '16/12/2026',
          ),
        );
        await _pumpInbox(t, state);
        final taskBtn = find.byType(HubRowAction).first;

        state.setActingMember('m_viewer_tap');
        await t.tap(taskBtn);
        await t.pumpAndSettle();

        expect(state.tasks.first.isCompletedAt(now), isFalse);
        state.setActingMember(null);
        final notif = state
            .computeInboxNotifications(referenceTime: now)
            .firstWhere((n) => n.id == 'live_task_task_unauth');
        expect(notif.isRead, isFalse);
      }
    });
  });

  group('Wave 2: Midnight Rollover', () {
    testWidgets('đồng hồ nhảy qua nửa đêm tự làm mới báo thức cho ngày mới', (t) async {
      final beforeMidnight = DateTime(2026, 12, 15, 23, 59, 40);
      hubNowOverride = () => beforeMidnight;
      final alarms = _Wave2RecordingAlarmService();
      final state = FamilyHubState(
        storage: MemoryKeyValueStore(),
        alarmService: alarms,
      );
      addTearDown(() => hubNowOverride = null);
      addTearDown(state.dispose);
      await state.loadFromStorage(enableFirstRunOnboarding: false);
      state.completeOnboardingCreateNew(
        fullName: 'Nguyễn An',
        familyName: 'Gia đình An',
      );
      state.setSpace(AppSpace.family);

      await state.addMedicineDose(
        title: 'Thuốc tối',
        timeLabel: '21:00',
        dosage: '1 viên',
        memberName: 'Nguyễn An',
      );
      await t.pumpWidget(FamilyHubApp(initialState: state));
      await t.pumpAndSettle();

      alarms.clearCounters();
      hubNowOverride = () => DateTime(2026, 12, 16, 0, 0, 15);
      await t.pump(const Duration(seconds: 31));
      await t.pump();
      await t.pumpAndSettle();

      expect(alarms.medicineScheduleCalls, greaterThan(0));

      await t.pumpWidget(const SizedBox());
    });
  });
}
