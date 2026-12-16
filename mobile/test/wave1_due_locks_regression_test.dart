import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_family_service.dart';
import 'package:family_hub/core/cloud/invite_redeem_client.dart';
import 'package:family_hub/core/l10n/app_locale.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/utils/hub_clock.dart';
import 'package:family_hub/features/calendar/presentation/calendar_item_detail_sheet.dart';
import 'package:family_hub/features/education/presentation/education_screens.dart';
import 'package:family_hub/features/notebook/presentation/item_detail_sheets.dart';
import 'package:family_hub/features/notebook/presentation/notebook_hub_screen.dart';
import 'package:family_hub/features/senior/presentation/senior_dashboard_screen.dart';
import 'package:family_hub/features/vehicles/presentation/vehicle_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _SyncDevice {
  _SyncDevice(this.backend, this.id)
      : auth = FakeAuthService(),
        store = MemoryKeyValueStore() {
    state = FamilyHubState(storage: store);
  }

  final MemoryBackend backend;
  final String id;
  final FakeAuthService auth;
  final MemoryKeyValueStore store;
  late FamilyHubState state;
  late MemoryRemoteStore remote;
  late SyncEngine sync;
  late CloudFamilyService family;

  void wire() {
    remote = MemoryRemoteStore.client(backend, id);
    sync = SyncEngine(state: state, remote: remote, local: store, deviceId: id);
    family = CloudFamilyService(
      remote: remote,
      state: state,
      sync: sync,
      inviteClient: MemoryInviteRedeemClient(remote: remote, deviceId: id),
    );
  }
}

Future<void> _settleSync(WidgetTester t, {bool Function()? until}) async {
  for (var i = 0; i < 40 && !(until?.call() ?? false); i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 80));
  }
  await t.pumpAndSettle();
}

Future<T> _awaitSync<T>(WidgetTester t, Future<T> future) async {
  var done = false;
  late T value;
  Object? error;
  future.then((v) {
    value = v;
    done = true;
  }, onError: (Object e) {
    error = e;
    done = true;
  });
  await _settleSync(t, until: () => done);
  if (!done) fail('Sync future timed out');
  if (error != null) throw error!;
  return value;
}

void main() {
  tearDown(() {
    hubNowOverride = null;
  });

  group('Tasks: hourly completion, edit resets, recurrence, and live sheets', () {
    testWidgets('hourly task isCompletedAt rejects negative diff and Calendar detail toggles properly', (t) async {
      hubNowOverride = () => DateTime(2026, 12, 11, 9, 0);
      final state = FamilyHubState(
        storage: MemoryKeyValueStore(),
        alarmService: MockLocalAlarmService(),
      )..setSpace(AppSpace.family);
      addTearDown(state.dispose);

      state.addTask(const HouseholdTask(
        id: 'hr_1',
        title: 'Uống nước',
        assignee: '',
        dueDate: '11/12/2026',
        recurrence: 'Theo giờ',
        repeatIntervalHours: 2,
      ));
      state.toggleTaskCompleted('hr_1');
      expect(state.tasks.single.isCompletedAt(DateTime(2026, 12, 11, 10, 0)), isTrue);

      // Past days and next day are NEVER marked completed due to negative/rollover diff.
      expect(state.tasks.single.isCompletedAt(DateTime(2026, 12, 10, 0, 0)), isFalse);
      expect(state.tasks.single.isCompletedAt(DateTime(2026, 12, 12, 0, 0)), isFalse);
      final dec10Item = state
          .unifiedEventsForDate(DateTime(2026, 12, 10))
          .firstWhere((e) => e.sourceId == 'hr_1');
      expect(dec10Item.isCompleted, isFalse);

      // Same day after 2h cycle (14:00): Calendar shows uncompleted & marks done cleanly.
      hubNowOverride = () => DateTime(2026, 12, 11, 14, 0);
      final dec11Item = state
          .unifiedEventsForDate(DateTime(2026, 12, 11))
          .firstWhere((e) => e.sourceId == 'hr_1');
      expect(dec11Item.isCompleted, isFalse);

      await t.pumpWidget(
        FamilyHubScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: UnifiedCalendarItemDetailBody(
                  state: state,
                  item: dec11Item,
                  embedded: true,
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();

      expect(find.text(appL10n.calendarMarkDone), findsOneWidget);
      await t.tap(find.text(appL10n.calendarMarkDone));
      await t.pumpAndSettle();
      expect(state.tasks.single.isCompletedAt(DateTime(2026, 12, 11, 14, 0)), isTrue);
      expect(state.tasks.single.history, hasLength(2));
    });

    test('updateTask resets stale completion; taskReminderTime skips completed one-time; weekly lock & >62d monthly', () {
      hubNowOverride = () => DateTime(2026, 12, 11, 9, 0);
      final state = FamilyHubState(
        storage: MemoryKeyValueStore(),
        alarmService: MockLocalAlarmService(),
      )..setSpace(AppSpace.family);
      addTearDown(state.dispose);

      // 1. Daily task ticked yesterday (uncompleted today) changed to future one-time resets completed=false.
      state.addTask(const HouseholdTask(
        id: 't_daily',
        title: 'Lau bàn',
        assignee: '',
        dueDate: '10/12/2026',
        recurrence: 'Hằng ngày',
        completed: true,
        lastCompletedAt: '2026-12-10T08:00:00.000',
      ));
      expect(state.tasks.firstWhere((t) => t.id == 't_daily').isCompletedAt(hubNow()), isFalse);
      state.updateTask(state.tasks.firstWhere((t) => t.id == 't_daily').copyWith(
            recurrence: 'Một lần',
            dueDate: '20/12/2026',
          ));
      final converted = state.tasks.firstWhere((t) => t.id == 't_daily');
      expect(converted.completed, isFalse);
      expect(converted.lastCompletedAt, isNull);
      expect(state.isTaskLockedUntilDueDate(converted), isTrue);

      // 2. Completed one-time task moved to future resets completed & completed one-time gets no reminder.
      state.addTask(const HouseholdTask(
        id: 't_once',
        title: 'Đóng tiền',
        assignee: '',
        dueDate: '11/12/2026',
        dueTime: '18:00',
        remindBefore: 15,
      ));
      state.toggleTaskCompleted('t_once');
      var once = state.tasks.firstWhere((t) => t.id == 't_once');
      expect(once.completed, isTrue);
      expect(state.taskReminderTime(once), isNull);
      state.updateTask(once.copyWith(dueDate: '20/12/2026'));
      once = state.tasks.firstWhere((t) => t.id == 't_once');
      expect(once.completed, isFalse);
      expect(state.taskReminderTime(once), DateTime(2026, 12, 20, 17, 45));

      // 3. Weekly task starting next Friday (18/12) is locked on Friday 11/12.
      final weekly = const HouseholdTask(
        id: 't_week',
        title: 'Học nhóm',
        assignee: '',
        dueDate: '18/12/2026',
        recurrence: 'Hằng tuần',
      );
      expect(weekly.occursOnDate(DateTime(2026, 12, 11), DateTime(2026, 12, 18)), isFalse);
      expect(state.isTaskLockedUntilDueDate(weekly), isTrue);
      expect(state.canCompleteTask(weekly), isFalse);

      // 4. Monthly task starting > 62 days ahead still finds nextOccurrence and reminder time.
      const farMonthly = HouseholdTask(
        id: 't_far_mon',
        title: 'Định kỳ quý',
        assignee: '',
        dueDate: '01/03/2027',
        dueTime: '08:00',
        remindBefore: 15,
        recurrence: 'Hằng tháng',
      );
      expect(farMonthly.nextOccurrence(hubNow(), DateTime(2027, 3, 1)), DateTime(2027, 3, 1));
      expect(state.taskReminderTime(farMonthly), DateTime(2027, 3, 1, 7, 45));
    });

    testWidgets('showTaskDetail updates live across midnight and unlocks completion button', (t) async {
      hubNowOverride = () => DateTime(2026, 12, 11, 23, 55);
      final state = FamilyHubState(
        storage: MemoryKeyValueStore(),
        alarmService: MockLocalAlarmService(),
      )..setSpace(AppSpace.family);
      addTearDown(state.dispose);

      const futTask = HouseholdTask(
        id: 'live_sheet_t',
        title: 'Gửi báo cáo năm',
        assignee: '',
        dueDate: '12/12/2026',
      );
      state.addTask(futTask);

      await t.pumpWidget(
        FamilyHubScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Builder(
              builder: (ctx) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => showTaskDetail(ctx, state, futTask),
                  child: const Text('OpenTask'),
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('OpenTask'));
      await t.pumpAndSettle();

      expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
      expect(find.text(appL10n.commonMarkDone), findsNothing);

      hubNowOverride = () => DateTime(2026, 12, 12, 0, 1);
      state.refreshClockDependentViews();
      await t.pumpAndSettle();

      expect(find.text(appL10n.commonMarkDone), findsOneWidget);
      await t.tap(find.text(appL10n.commonMarkDone));
      await t.pumpAndSettle();
      expect(state.tasks.single.completed, isTrue);
    });
  });

  group('Vaccines: due-date completion lock', () {
    testWidgets('future vaccine locked in state, showVaccineDetail, and Calendar until due day', (t) async {
      hubNowOverride = () => DateTime(2026, 12, 16, 9, 0);
      final state = FamilyHubState(
        storage: MemoryKeyValueStore(),
        alarmService: MockLocalAlarmService(),
      )..setSpace(AppSpace.family);
      addTearDown(state.dispose);

      const shot = VaccineShot(
        id: 'vac_fut',
        name: 'Cúm mùa 2026',
        scheduledDate: '25/12/2026',
        spaceOwner: AppSpace.family,
      );
      state.addVaccine(shot);

      expect(state.isVaccineLockedUntilDueDate(shot), isTrue);
      expect(state.canToggleVaccine(shot), isFalse);
      state.toggleVaccine('vac_fut');
      expect(state.vaccines.single.completed, isFalse);

      // Calendar detail sheet hides toggle button for future vaccine.
      final calItem = state
          .unifiedEventsForDate(DateTime(2026, 12, 25))
          .firstWhere((e) => e.sourceId == 'vac_fut');
      await t.pumpWidget(
        FamilyHubScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: UnifiedCalendarItemDetailBody(
                  state: state,
                  item: calItem,
                  embedded: true,
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text(appL10n.calendarMarkVaccinated), findsNothing);
      expect(find.text(appL10n.taskLockedUntilDueDate('25/12')), findsOneWidget);

      // Open live showVaccineDetail sheet before due date -> locked; advance clock -> unlocks!
      await t.pumpWidget(
        FamilyHubScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Builder(
              builder: (ctx) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => showVaccineDetail(ctx, state, shot),
                  child: const Text('OpenVac'),
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('OpenVac'));
      await t.pumpAndSettle();
      expect(find.text(appL10n.notebookVaccinated), findsNothing);
      expect(find.text(appL10n.taskLockedUntilDueDate('25/12')), findsOneWidget);

      hubNowOverride = () => DateTime(2026, 12, 25, 8, 0);
      state.refreshClockDependentViews();
      await t.pumpAndSettle();
      expect(find.text(appL10n.notebookVaccinated), findsOneWidget);
      await t.tap(find.text(appL10n.notebookVaccinated));
      await t.pumpAndSettle();
      expect(state.vaccines.single.completed, isTrue);
    });
  });

  group('Medicine: activeOn lock, deduplicated MedTakes, and Senior sync', () {
    test('toggleMedicineTaken enforces activeOn, deduplicates MedTakes, and rolls seed taken', () async {
      final wed = DateTime(2026, 12, 16, 9, 0);
      hubNowOverride = () => wed;
      final state = FamilyHubState(
        storage: MemoryKeyValueStore(),
        alarmService: MockLocalAlarmService(),
      )..setSpace(AppSpace.family);
      addTearDown(state.dispose);

      // Future startDate, off-weekday repeatDays, and ended course cannot be marked taken.
      await state.saveMedicine(
        title: 'Thuốc tương lai',
        times: const ['08:00'],
        dosage: '1 viên',
        memberName: 'Bố',
        startDate: '25/12/2026',
        alarmEnabled: false,
      );
      await state.saveMedicine(
        title: 'Thuốc T2-T4',
        times: const ['08:00'],
        dosage: '1 viên',
        memberName: 'Bố',
        repeatDays: const [DateTime.monday, DateTime.tuesday],
        alarmEnabled: false,
      );
      await state.saveMedicine(
        title: 'Thuốc hằng ngày',
        times: const ['08:00'],
        dosage: '1 viên',
        memberName: 'Bà',
        alarmEnabled: false,
      );
      final futDose = state.medicineDoses.firstWhere((d) => d.title == 'Thuốc tương lai');
      final offDose = state.medicineDoses.firstWhere((d) => d.title == 'Thuốc T2-T4');
      final activeDose = state.medicineDoses.firstWhere((d) => d.title == 'Thuốc hằng ngày');

      state.setMedicineStock(activeDose.alarmId, 30, 1, at: wed);
      await state.toggleMedicineTaken(futDose.alarmId, now: wed);
      await state.toggleMedicineTaken(offDose.alarmId, now: wed);
      expect(state.medTakes, isEmpty);

      // Marking active dose once logs 1 MedTake and decrements stock once;
      // stale dose metadata still resolves taken via _medTakes without duplicate entries.
      await state.toggleMedicineTaken(activeDose.alarmId, now: wed);
      expect(state.medTakes, hasLength(1));
      expect(state.medPillsNow(activeDose.groupKey, wed), 29);

      // Seed taken resets across midnight.
      const seedDose = MedicineDose(
        alarmId: 909,
        title: 'Seed',
        timeLabel: '08:00',
        dosage: '1v',
        memberName: 'Bố',
        taken: true,
      );
      expect(seedDose.takenOnDay(wed), isTrue);
      expect(seedDose.takenOnDay(DateTime(2026, 12, 17, 8, 0)), isFalse);
    });

    test('seniorDosesToday matches SpaceMember id fm5 cleanly', () {
      hubNowOverride = () => DateTime(2026, 12, 16, 9, 0);
      final s = FamilyHubState.sample()..setActingMember('fm5');
      addTearDown(s.dispose);
      final seniorDoses = s.seniorDosesToday();
      expect(seniorDoses, isNotEmpty);
      expect(seniorDoses.every((d) => d.memberIds.contains('fm5') || d.memberName == s.actingDisplayName), isTrue);
    });

    testWidgets('Senior Mode medicine confirmation syncs via medTakes to Admin and survives pull on Senior phone', (t) async {
      hubNowOverride = () => DateTime(2026, 12, 16, 8, 5);
      final backend = MemoryBackend();
      final admin = _SyncDevice(backend, 'ADMIN');
      admin.state.completeOnboardingCreateNew(
        fullName: 'Con Cả',
        familyName: 'Nhà Họ Trần',
        quickRelatives: const [
          (
            name: 'Bà Nội',
            relation: 'Mẹ',
            gender: PersonGender.female,
            phone: '0902223344',
          ),
        ],
      );
      admin.wire();

      final senior = _SyncDevice(backend, 'SENIOR');
      senior.wire();

      final ua = await _awaitSync(t, admin.auth.signInWithGoogle());
      final fid = await _awaitSync(t, admin.family.createFamily(ua));
      final baPid =
          admin.state.allPersons.firstWhere((p) => p.fullName == 'Bà Nội').id;
      await _awaitSync(
        t,
        admin.state.addMedicineDose(
          title: 'Thuốc huyết áp',
          timeLabel: '07:00',
          dosage: '1 viên',
          memberName: 'Bà Nội',
          memberIds: [baPid],
        ),
      );
      await _awaitSync(t, admin.sync.flush());
      await _settleSync(t);

      final code = await _awaitSync(
        t,
        admin.family.createInviteCode(
          ttl: const Duration(minutes: 30),
          maxUses: 1,
          presetLevel: 'senior',
          targetPersonId: baPid,
          targetName: 'Bà Nội',
        ),
      );
      final outcome = await _awaitSync(
        t,
        senior.family.joinAsSeniorWithCode(senior.auth, code),
      );
      expect(outcome.result, JoinResult.joined);
      await _settleSync(t);

      final seniorDoseId = senior.state.medicineDoses
          .firstWhere((d) => d.title == 'Thuốc huyết áp')
          .alarmId;
      await _awaitSync(t, senior.state.toggleMedicineTaken(seniorDoseId));
      await _awaitSync(t, senior.sync.flush());
      await _settleSync(t);

      // Push an updated medicineDoses doc from Admin (still with takenOn: '') down to Senior.
      final adminBefore =
          admin.state.medicineDoses.firstWhere((d) => d.title == 'Thuốc huyết áp');
      await _awaitSync(
        t,
        admin.state.saveMedicine(
          groupKey: adminBefore.groupKey,
          title: adminBefore.title,
          times: [adminBefore.timeLabel],
          dosage: '1 viên/lần',
          memberName: adminBefore.memberName,
          memberIds: adminBefore.memberIds,
          alarmEnabled: adminBefore.alarmEnabled,
        ),
      );
      await _awaitSync(t, admin.sync.flush());
      await _settleSync(t);

      final adminDose =
          admin.state.medicineDoses.firstWhere((d) => d.title == 'Thuốc huyết áp');
      expect(admin.state.medTakes.where((m) => m.alarmId == adminDose.alarmId), isNotEmpty);
      expect(admin.state.isDoseTakenOn(adminDose), isTrue);
      expect(admin.state.missedDoses().any((d) => d.alarmId == adminDose.alarmId), isFalse);
      expect(admin.state.doseTakenByOn(adminDose), isNotEmpty);

      // Even if dose.takenOn remained empty from cloud medicineDoses, SeniorDashboardScreen sees taken via _medTakes.
      await t.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        FamilyHubScope(
          state: senior.state,
          child: MaterialApp(
            theme: AppTheme.seniorTheme,
            home: const SeniorDashboardScreen(),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text(appL10n.seniorDoseConfirmed), findsOneWidget);

      await _awaitSync(t, admin.sync.stop());
      await _awaitSync(t, senior.sync.stop());
      admin.state.dispose();
      senior.state.dispose();
      expect(fid, isNotEmpty);
    });
  });

  group('Bills & Loans: month scope, future lock, calendar loans, and final-installment undo', () {
    testWidgets('bills lock future/past month on Calendar; user loans show on Calendar & final installment undoes cleanly', (t) async {
      hubNowOverride = () => DateTime(2026, 12, 16, 10, 0);
      final state = FamilyHubState(
        storage: MemoryKeyValueStore(),
        alarmService: MockLocalAlarmService(),
      )..setSpace(AppSpace.family);
      addTearDown(state.dispose);

      // Seed paid bill only holds in Dec 2026, not Jan 2027.
      const seedBill = RecurringBill(
        id: 'b_seed',
        title: 'Nước sạch',
        estimatedAmount: 200000,
        dueDayOfMonth: 15,
        paidThisMonth: true,
      );
      expect(seedBill.paidIn(DateTime(2026, 12, 15)), isTrue);
      expect(seedBill.paidIn(DateTime(2027, 1, 15)), isFalse);

      state.addRecurringBill(const RecurringBill(
        id: 'b_dec',
        title: 'Tiền Điện',
        estimatedAmount: 500000,
        dueDayOfMonth: 15,
      ));
      state.toggleRecurringBillPaid('b_dec');
      expect(state.recurringBills.single.paidIn(DateTime(2026, 12, 15)), isTrue);

      // Future month (15/01/2027) item must be uncompleted and locked against unticking Dec 2026!
      final janItem = state
          .unifiedEventsForDate(DateTime(2027, 1, 15))
          .firstWhere((e) => e.sourceId == 'b_dec');
      expect(janItem.isCompleted, isFalse);
      state.toggleRecurringBillPaid('b_dec', onDate: DateTime(2027, 1, 15));
      expect(state.recurringBills.single.paidIn(DateTime(2026, 12, 15)), isTrue);

      await t.pumpWidget(
        FamilyHubScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: UnifiedCalendarItemDetailBody(
                  state: state,
                  item: janItem,
                  embedded: true,
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text(appL10n.calendarMarkPaid), findsNothing);
      expect(find.text(appL10n.calendarMarkUnpaid), findsNothing);
      expect(find.text(appL10n.taskLockedUntilDueDate('01/01')), findsOneWidget);

      // User loan with dueDay=18 shows on Calendar; settled loan excluded from overdue; 0đ loan guarded; final installment undo works.
      state.addLoan(const LoanRecord(
        id: 'l_user',
        title: 'Trả góp xe',
        lender: 'VPBank',
        originalAmount: 3000000,
        remainingAmount: 1500000,
        monthlyPayment: 1500000,
        dueDate: '',
        dueDay: 18,
      ));
      state.addLoan(const LoanRecord(
        id: 'l_settled',
        title: 'Đã xong',
        lender: 'Bạn',
        remainingAmount: 0,
        monthlyPayment: 500000,
        dueDate: '05/12/2026',
      ));
      state.addLoan(const LoanRecord(
        id: 'l_zero',
        title: 'Không kỳ',
        lender: 'Cô',
        remainingAmount: 2000000,
        monthlyPayment: 0,
        dueDate: '',
        dueDay: 18,
      ));

      expect(
        state.unifiedEventsForDate(DateTime(2026, 12, 18)).any((e) => e.sourceId == 'l_user'),
        isTrue,
      );
      expect(
        state.overdueCalendarItems().any((e) => e.sourceId == 'l_settled'),
        isFalse,
      );
      final zeroLoan = state.loans.firstWhere((l) => l.id == 'l_zero');
      expect(state.canToggleLoan(zeroLoan), isFalse);
      state.toggleLoanPaid('l_zero');
      expect(state.expenses.any((e) => e.id.startsWith('loan_exp_l_zero')), isFalse);

      // Pay final installment -> remaining=0, still canToggleLoan == true (undo allowed!).
      state.toggleLoanPaid('l_user');
      final settledNow = state.loans.firstWhere((l) => l.id == 'l_user');
      expect(settledNow.isSettled, isTrue);
      expect(state.canToggleLoan(settledNow), isTrue);

      state.toggleLoanPaid('l_user');
      final undoneLoan = state.loans.firstWhere((l) => l.id == 'l_user');
      expect(undoneLoan.isSettled, isFalse);
      expect(undoneLoan.remainingAmount, 1500000);
      expect(state.expenses.any((e) => e.id.startsWith('loan_exp_l_user')), isFalse);

      // Re-pay and verify mobile Loans module still keeps Undo button when settled in current month.
      state.toggleLoanPaid('l_user');
      t.view.physicalSize = const Size(500, 900);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);

      await t.pumpWidget(
        FamilyHubScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const NotebookHubScreen(),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text(appL10n.notebookGroupFinance));
      await t.pumpAndSettle();
      await t.tap(find.text(appL10n.notebookModuleLoans).last);
      await t.pumpAndSettle();
      expect(find.text(appL10n.notebookLoanPeriodDone), findsWidgets);
      await t.tap(find.text(appL10n.notebookLoanPeriodDone).first);
      await t.pumpAndSettle();
      final mobileUndone = state.loans.firstWhere((l) => l.id == 'l_user');
      expect(mobileUndone.isSettled, isFalse);
      expect(mobileUndone.remainingAmount, 1500000);

      // Monthly dueDay loan does not create phantom previous-month overdue and locks past & future months.
      expect(state.overdueCalendarItems().any((e) => e.sourceId == 'l_user'), isFalse);
      expect(state.isLoanLockedForDate(mobileUndone, onDate: DateTime(2026, 11, 18)), isTrue);
      expect(state.isLoanLockedForDate(mobileUndone, onDate: DateTime(2027, 1, 18)), isTrue);

      // Past fixed-dueDate loan shows in overdue, unlocks to confirm & undo cleanly.
      state.addLoan(const LoanRecord(
        id: 'l_overdue_fixed',
        title: 'Quá hạn cố định',
        lender: 'Ngân hàng A',
        remainingAmount: 3000000,
        monthlyPayment: 1500000,
        dueDate: '27/11/2026',
        dueDay: 0,
      ));
      expect(state.overdueCalendarItems().any((e) => e.sourceId == 'l_overdue_fixed'), isTrue);
      final overdueFixed = state.loans.firstWhere((l) => l.id == 'l_overdue_fixed');
      expect(state.canToggleLoan(overdueFixed, onDate: DateTime(2026, 11, 27)), isTrue);
      state.toggleLoanPaid('l_overdue_fixed', onDate: DateTime(2026, 11, 27));
      final overduePaid = state.loans.firstWhere((l) => l.id == 'l_overdue_fixed');
      expect(state.isLoanPaidOnDate(overduePaid, DateTime(2026, 11, 27)), isTrue);
      expect(state.overdueCalendarItems().any((e) => e.sourceId == 'l_overdue_fixed'), isFalse);
      state.toggleLoanPaid('l_overdue_fixed', onDate: DateTime(2026, 11, 27));
      expect(state.loans.firstWhere((l) => l.id == 'l_overdue_fixed').remainingAmount, 3000000);

      // Future fixed-dueDate loan stays locked.
      state.addLoan(const LoanRecord(
        id: 'l_future_fixed',
        title: 'Kỳ tương lai cố định',
        lender: 'Ngân hàng B',
        remainingAmount: 3000000,
        monthlyPayment: 1500000,
        dueDate: '15/01/2027',
        dueDay: 0,
      ));
      final futureFixed = state.loans.firstWhere((l) => l.id == 'l_future_fixed');
      expect(state.isLoanLockedForDate(futureFixed, onDate: DateTime(2027, 1, 15)), isTrue);
      expect(state.canToggleLoan(futureFixed, onDate: DateTime(2027, 1, 15)), isFalse);
    });
  });

  group('EV Battery Rent & School Fees: period locks and undo', () {
    testWidgets('EV payBatteryRent locks same month and VehicleDetailBody shows lock icon', (t) async {
      hubNowOverride = () => DateTime(2026, 12, 16, 9, 0);
      final state = FamilyHubState(
        storage: MemoryKeyValueStore(),
        alarmService: MockLocalAlarmService(),
      )..setSpace(AppSpace.family);
      addTearDown(state.dispose);

      state.addVehicle(const VehicleRecord(
        id: 'ev_1',
        name: 'VF3',
        plate: '30K-999.99',
        driver: '',
        odometerKm: 1000,
        inspectionDue: '',
        insuranceDue: '',
        kind: 'ecar',
        batteryRent: 900000,
        batteryRentDay: 5,
      ));

      expect(state.payBatteryRent('ev_1'), '12/2026');
      expect(state.vehicleById('ev_1')!.batteryRentPaidMonth, '2026-12');
      expect(state.batteryRentDue(state.vehicleById('ev_1')!), DateTime(2027, 1, 5));
      expect(state.canPayBatteryRent(state.vehicleById('ev_1')!), isFalse);

      // Second payment in same month is blocked.
      expect(state.payBatteryRent('ev_1'), isNull);
      expect(state.expenses.where((e) => e.category == vehicleExpenseCategory), hasLength(1));

      // Unique calendar IDs for rent events.
      final janRent = state
          .unifiedEventsForDate(DateTime(2027, 1, 5))
          .firstWhere((e) => e.id.startsWith('u_veh_rent_ev_1'));
      expect(janRent.id, 'u_veh_rent_ev_1_2027_1');

      await t.pumpWidget(
        FamilyHubScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(
              body: VehicleDetailBody(vehicleId: 'ev_1'),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
      expect(find.text(appL10n.commonPaid), findsNothing);
    });

    testWidgets('SchoolFee locks next month after payment, locks future once-fee, blocks viewer, and preserves undo', (t) async {
      hubNowOverride = () => DateTime(2026, 12, 16, 9, 0);
      final state = FamilyHubState.sample()..setSpace(AppSpace.family);
      addTearDown(state.dispose);

      // Remove pre-seeded sf_1? Or add dedicated monthly & future-once fees for fm3.
      state.saveSchoolFee(const SchoolFee(
        id: 'sf_mon',
        personId: 'fm3',
        title: 'Học phí Toán',
        amount: 600000,
        dueDate: '15/12/2026',
        repeat: 'monthly',
      ));
      state.saveSchoolFee(const SchoolFee(
        id: 'sf_fut',
        personId: 'fm3',
        title: 'Đồng phục tháng sau',
        amount: 250000,
        dueDate: '10/01/2027',
        repeat: 'once',
      ));

      final expBefore = state.expenses.length;
      state.paySchoolFee('sf_mon');
      expect(state.expenses.length, expBefore + 1);
      final afterPay = state.schoolFeesFor().firstWhere((f) => f.id == 'sf_mon');
      expect(afterPay.dueDate, '15/01/2027');
      expect(state.isSchoolFeeLockedUntilDueDate(afterPay), isTrue);
      expect(state.canPaySchoolFee(afterPay), isFalse);

      // Second pay immediately in Dec 2026 is blocked (no duplicate expense).
      state.paySchoolFee('sf_mon');
      expect(state.expenses.length, expBefore + 1);

      // Future one-time fee is also locked until due date.
      final futFee = state.schoolFeesFor().firstWhere((f) => f.id == 'sf_fut');
      expect(state.isSchoolFeeLockedUntilDueDate(futFee), isTrue);
      state.paySchoolFee('sf_fut');
      expect(state.schoolFeesFor().firstWhere((f) => f.id == 'sf_fut').paid, isFalse);

      // UI shows lock icon for future fees on mobile list, and showFeeForm edit preserves undo metadata.
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);

      await t.pumpWidget(
        FamilyHubScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: Builder(
                builder: (btnCtx) => ElevatedButton(
                  onPressed: () => showFeeForm(
                    btnCtx,
                    existing: state.schoolFeesFor().firstWhere((f) => f.id == 'sf_mon'),
                  ),
                  child: const Text('OpenFeeEdit'),
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('OpenFeeEdit'));
      await t.pumpAndSettle();
      await t.tap(find.text(appL10n.commonSave));
      await t.pumpAndSettle();
      final editedFee = state.schoolFeesFor().firstWhere((f) => f.id == 'sf_mon');
      expect(editedFee.prevDueDate, '15/12/2026');
      expect(editedFee.lastExpenseId, isNotEmpty);
      expect(editedFee.lastPaidOn, isNotEmpty);

      await t.pumpWidget(
        FamilyHubScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(body: EducationView()),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byIcon(Icons.lock_outline_rounded), findsWidgets);

      // Viewer cannot pay or undo due fees.
      state.saveSchoolFee(const SchoolFee(
        id: 'sf_due_now',
        personId: 'fm3',
        title: 'Quỹ lớp',
        amount: 100000,
        dueDate: '16/12/2026',
        repeat: 'once',
      ));
      state.setActingMember('fm5'); // Bà Nội (viewer)
      state.paySchoolFee('sf_due_now');
      expect(state.schoolFeesFor().firstWhere((f) => f.id == 'sf_due_now').paid, isFalse);
      expect(state.undoSchoolFee('sf_mon'), isFalse);
    });
  });
}
