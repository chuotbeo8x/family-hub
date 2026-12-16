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
import 'package:family_hub/core/utils/date_format.dart';
import 'package:family_hub/core/utils/hub_clock.dart';
import 'package:family_hub/features/appliances/presentation/appliance_screens.dart';
import 'package:family_hub/features/clan_fund/presentation/clan_fund_screen.dart';
import 'package:family_hub/features/education/presentation/education_screens.dart';
import 'package:family_hub/features/finances/presentation/finances_screen.dart';
import 'package:family_hub/features/vehicles/presentation/vehicle_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _SyncDevice {
  _SyncDevice(this.backend, this.id)
      : auth = FakeAuthService(),
        store = MemoryKeyValueStore() {
    state = FamilyHubState(
      storage: store,
      alarmService: MockLocalAlarmService(),
    );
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

FamilyHubState _cleanState({
  required DateTime now,
  bool withClan = false,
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
    quickRelatives: const [
      (
        name: 'Bà Hoa',
        relation: 'Mẹ',
        gender: PersonGender.female,
        phone: '0901112233',
      ),
      (
        name: 'Bé Bắp',
        relation: 'Con',
        gender: PersonGender.male,
        phone: '',
      ),
    ],
  );
  if (withClan) {
    state.createClan(name: 'Họ Nguyễn');
  }
  state.setSpace(space);
  return state;
}

SpaceMember _addFamilyMember(
  FamilyHubState state, {
  required String id,
  required String personId,
  required String name,
  String relation = 'Thành viên',
  SpaceAccessLevel accessLevel = SpaceAccessLevel.member,
}) {
  final member = SpaceMember(
    id: id,
    personId: personId,
    name: name,
    relation: relation,
    role: 'Thành viên',
    accessLevel: accessLevel,
  );
  state.addSpaceMember(AppSpace.family, member);
  return member;
}

Future<FamilyHubState> _pairSeniorDevice(
  WidgetTester t,
  MemoryBackend backend, {
  required DateTime now,
}) async {
  hubNowOverride = () => now;
  final admin = _SyncDevice(backend, 'ADMIN');
  admin.state.completeOnboardingCreateNew(
    fullName: 'Con Cả',
    familyName: 'Gia đình Trần',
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
  final senior = _SyncDevice(backend, 'SENIOR')..wire();
  addTearDown(admin.state.dispose);
  addTearDown(senior.state.dispose);

  final ua = await _awaitSync(t, admin.auth.signInWithGoogle());
  await _awaitSync(t, admin.family.createFamily(ua));
  final baPid =
      admin.state.allPersons.firstWhere((p) => p.fullName == 'Bà Nội').id;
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
  return senior.state;
}

Widget _wrapApp(FamilyHubState state, Widget home) {
  return FamilyHubScope(
    state: state,
    child: MediaQuery(
      data: const MediaQueryData(size: Size(412, 1600)),
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        localizationsDelegates: kAppLocalizationsDelegates,
        supportedLocales: kAppSupportedLocales,
        locale: const Locale('vi'),
        home: home,
      ),
    ),
  );
}

void main() {
  tearDown(() {
    hubNowOverride = null;
  });

  group('Wave 5 Group 1: Finances RBAC, clan rejection, copyWith & billsDue', () {
    test('viewer and clan space cannot mutate budgets, expenses or bills', () {
      final now = DateTime(2026, 12, 16, 9, 0);
      final s = _cleanState(now: now, withClan: true);
      addTearDown(s.dispose);

      // Seed valid personal & family bills and expenses as owner first.
      s.setCategoryBudget('Ăn uống', 3000000, space: AppSpace.family);
      s.addExpense(ExpenseRecord(
        id: 'exp_p1',
        title: 'Cà phê',
        amount: 50000,
        category: 'Ăn uống',
        isShared: false,
        date: '16/12/2026',
        spaceOwner: AppSpace.personal,
      ));
      s.addExpense(ExpenseRecord(
        id: 'exp_f1',
        title: 'Tiền chợ',
        amount: 200000,
        category: 'Ăn uống',
        isShared: true,
        date: '16/12/2026',
        familyId: 'fam-100',
        spaceOwner: AppSpace.family,
      ));
      s.addRecurringBill(const RecurringBill(
        id: 'bill_f1',
        title: 'Tiền điện',
        estimatedAmount: 500000,
        dueDayOfMonth: 16,
        spaceOwner: AppSpace.family,
      ));
      s.addRecurringBill(const RecurringBill(
        id: 'bill_p1',
        title: 'Gói cước di động',
        estimatedAmount: 120000,
        dueDayOfMonth: 16,
        spaceOwner: AppSpace.personal,
      ));

      // Clan recurring bill must always be rejected even for treasurer/owner.
      s.addRecurringBill(const RecurringBill(
        id: 'bill_clan_bad',
        title: 'Hóa đơn họ',
        estimatedAmount: 300000,
        dueDayOfMonth: 16,
        spaceOwner: AppSpace.clan,
      ));
      expect(s.recurringBills.any((b) => b.id == 'bill_clan_bad'), isFalse);

      // Non-treasurer in clan cannot mutate clan budgets or expenses.
      s.addSpaceMember(
        AppSpace.clan,
        const SpaceMember(
          id: 'cm_nontreas',
          personId: 'p_nontreas',
          name: 'Thành viên họ',
          relation: 'Cháu',
          role: 'Thành viên',
          accessLevel: SpaceAccessLevel.member,
        ),
      );
      s.setSpace(AppSpace.clan);
      s.setActingMember('cm_nontreas');
      expect(s.canEditFinance(AppSpace.clan), isFalse);
      s.setCategoryBudget('Cúng giỗ', 999999, space: AppSpace.clan);
      expect(s.categoryBudgetsFor(AppSpace.clan), isEmpty);
      s.addExpense(ExpenseRecord(
        id: 'exp_clan_bad',
        title: 'Không hợp lệ',
        amount: 100000,
        category: 'Khác',
        isShared: false,
        date: '16/12/2026',
        spaceOwner: AppSpace.clan,
      ));
      expect(s.expenses.any((e) => e.id == 'exp_clan_bad'), isFalse);

      // Viewer in family space cannot mutate family finances or promote.
      s.setSpace(AppSpace.family);
      s.setActingMember(null);
      _addFamilyMember(
        s,
        id: 'm_view',
        personId: 'p_view',
        name: 'Người Xem',
        accessLevel: SpaceAccessLevel.viewer,
      );
      s.setActingMember('m_view');
      expect(s.canEditFinance(AppSpace.family), isFalse);
      expect(s.canEditFinance(AppSpace.personal), isTrue);

      s.setCategoryBudget('Ăn uống', 9000000, space: AppSpace.family);
      expect(s.categoryBudgetsFor(AppSpace.family)['Ăn uống'], 3000000);

      s.addExpense(ExpenseRecord(
        id: 'exp_view_f',
        title: 'Thu chi trái phép',
        amount: 400000,
        category: 'Khác',
        isShared: true,
        date: '16/12/2026',
        familyId: 'fam-100',
        spaceOwner: AppSpace.family,
      ));
      expect(s.expenses.any((e) => e.id == 'exp_view_f'), isFalse);

      s.updateExpense(s.expenses.firstWhere((e) => e.id == 'exp_f1').copyWith(
            title: 'Đã sửa trái phép',
          ));
      expect(
        s.expenses.firstWhere((e) => e.id == 'exp_f1').title,
        'Tiền chợ',
      );
      s.removeExpense('exp_f1');
      expect(s.expenses.any((e) => e.id == 'exp_f1'), isTrue);

      expect(s.promoteExpenseToFamily('exp_p1'), isFalse);
      expect(
        s.expenses.firstWhere((e) => e.id == 'exp_p1').spaceOwner,
        AppSpace.personal,
      );

      final billF1 = s.recurringBills.firstWhere((b) => b.id == 'bill_f1');
      expect(s.canToggleBillOnDate(billF1, now), isFalse);
      s.toggleRecurringBillPaid('bill_f1', now: now);
      expect(
        s.recurringBills.firstWhere((b) => b.id == 'bill_f1').paidIn(now),
        isFalse,
      );
      s.updateRecurringBill(const RecurringBill(
        id: 'bill_f1',
        title: 'Điện sửa',
        estimatedAmount: 900000,
        dueDayOfMonth: 16,
        spaceOwner: AppSpace.family,
      ));
      expect(
        s.recurringBills.firstWhere((b) => b.id == 'bill_f1').title,
        'Tiền điện',
      );
      s.removeRecurringBill('bill_f1');
      expect(s.recurringBills.any((b) => b.id == 'bill_f1'), isTrue);

      // billsDue scopes accurately by space.
      expect(
        s.billsDue(now: now, space: AppSpace.family).map((x) => x.bill.id),
        contains('bill_f1'),
      );
      expect(
        s.billsDue(now: now, space: AppSpace.family).map((x) => x.bill.id),
        isNot(contains('bill_p1')),
      );
      expect(
        s.billsDue(now: now, space: AppSpace.personal).map((x) => x.bill.id),
        equals(['bill_p1']),
      );
      expect(s.billsDue(now: now, space: AppSpace.clan), isEmpty);

      // ExpenseRecord.copyWith preserves clan and clears familyId when leaving family.
      final clanExp = ExpenseRecord(
        id: 'ec1',
        title: 'Clan',
        amount: 10000,
        category: 'Khác',
        isShared: false,
        date: '16/12/2026',
        spaceOwner: AppSpace.clan,
      );
      final clanCopied = clanExp.copyWith(isShared: true);
      expect(clanCopied.spaceOwner, AppSpace.clan);
      expect(clanCopied.familyId, isNull);

      final famExp = ExpenseRecord(
        id: 'ef1',
        title: 'Fam',
        amount: 10000,
        category: 'Khác',
        isShared: true,
        date: '16/12/2026',
        familyId: 'fam-100',
        spaceOwner: AppSpace.family,
      );
      final personalCopied = famExp.copyWith(isShared: false);
      expect(personalCopied.spaceOwner, AppSpace.personal);
      expect(personalCopied.familyId, isNull);
    });

    testWidgets('senior account cannot edit family finances', (t) async {
      final now = DateTime(2026, 12, 16, 9, 0);
      final backend = MemoryBackend();
      final seniorState = await _pairSeniorDevice(t, backend, now: now);

      expect(seniorState.isSeniorAccount, isTrue);
      expect(seniorState.canEditFinance(AppSpace.family), isFalse);

      final beforeCount = seniorState.expenses.length;
      seniorState.addExpense(ExpenseRecord(
        id: 'exp_sr',
        title: 'Chi gia đình từ senior',
        amount: 150000,
        category: 'Khác',
        isShared: true,
        date: '16/12/2026',
        spaceOwner: AppSpace.family,
      ));
      expect(seniorState.expenses.length, beforeCount);
    });
  });

  group('Wave 5 Group 2: Loans RBAC, ID normalization & undo clamp', () {
    test('viewer and clan cannot edit loans; undo clamps to originalAmount', () {
      final now = DateTime(2026, 12, 16, 10, 0);
      final s = _cleanState(now: now, withClan: true);
      addTearDown(s.dispose);

      // Empty ID normalized and clan space rejected.
      s.addLoan(const LoanRecord(
        id: '',
        title: 'Vay mua xe',
        lender: 'Ngân hàng',
        originalAmount: 10000000,
        remainingAmount: 2000000,
        monthlyPayment: 1000000,
        dueDate: '12/2027',
        dueDay: 16,
        spaceOwner: AppSpace.family,
      ));
      s.addLoan(const LoanRecord(
        id: 'loan_p',
        title: 'Cho bạn vay',
        lender: 'Bạn A',
        originalAmount: 2000000,
        remainingAmount: 2000000,
        monthlyPayment: 500000,
        dueDate: '12/2027',
        dueDay: 16,
        direction: 'lend',
        spaceOwner: AppSpace.personal,
      ));
      s.addLoan(const LoanRecord(
        id: 'loan_clan',
        title: 'Vay họ',
        lender: 'Quỹ',
        originalAmount: 1000000,
        remainingAmount: 1000000,
        monthlyPayment: 500000,
        dueDate: '12/2027',
        dueDay: 16,
        spaceOwner: AppSpace.clan,
      ));

      expect(s.loans.any((l) => l.id == 'loan_clan'), isFalse);
      final famLoan = s.loans.firstWhere((l) => l.title == 'Vay mua xe');
      expect(famLoan.id, isNotEmpty);

      // loansDue scopes by space.
      expect(
        s.loansDue(now: now, space: AppSpace.family).map((x) => x.loan.id),
        equals([famLoan.id]),
      );
      expect(
        s.loansDue(now: now, space: AppSpace.personal).map((x) => x.loan.id),
        equals(['loan_p']),
      );
      expect(s.loansDue(now: now, space: AppSpace.clan), isEmpty);

      // Pay family loan -> writes expense with category 'Trả nợ' and familyId.
      s.toggleLoanPaid(famLoan.id, now: now);
      final paidFamLoan = s.loans.firstWhere((l) => l.id == famLoan.id);
      expect(paidFamLoan.paidIn(now), isTrue);
      expect(paidFamLoan.remainingAmount, 1000000);
      final payExp = s.expenses.firstWhere(
        (e) => e.category == 'Trả nợ' && e.title.contains('Vay mua xe'),
      );
      expect(payExp.spaceOwner, AppSpace.family);
      expect(payExp.familyId, isNotNull);

      // Viewer cannot mutate or toggle family loans.
      _addFamilyMember(
        s,
        id: 'm_lview',
        personId: 'p_lview',
        name: 'Khách xem',
        accessLevel: SpaceAccessLevel.viewer,
      );
      s.setActingMember('m_lview');
      expect(s.canToggleLoan(paidFamLoan, now: now), isFalse);
      s.toggleLoanPaid(famLoan.id, now: now);
      expect(
        s.loans.firstWhere((l) => l.id == famLoan.id).paidIn(now),
        isTrue,
      );
      s.updateLoan(paidFamLoan.copyWith(title: 'Bị sửa'));
      expect(
        s.loans.firstWhere((l) => l.id == famLoan.id).title,
        'Vay mua xe',
      );
      s.removeLoan(famLoan.id);
      expect(s.loans.any((l) => l.id == famLoan.id), isTrue);

      // Restore owner: test undo remainingAmount clamp to originalAmount.
      s.setActingMember(null);
      s.addLoan(const LoanRecord(
        id: 'loan_clamp',
        title: 'Khoản test giới hạn',
        lender: 'Bank',
        originalAmount: 1000000,
        remainingAmount: 800000,
        monthlyPayment: 500000,
        dueDate: '12/2027',
        dueDay: 16,
        paidMonth: '2026-12',
        spaceOwner: AppSpace.personal,
      ));
      s.toggleLoanPaid('loan_clamp', now: now);
      final afterUndo = s.loans.firstWhere((l) => l.id == 'loan_clamp');
      expect(afterUndo.paidIn(now), isFalse);
      expect(afterUndo.remainingAmount, lessThanOrEqualTo(1000000));
    });
  });

  group('Wave 5 Group 3: Vehicles RBAC, tie-order, date stamp & M-06 chain delete', () {
    test('non-editors blocked; same-day sort & 2-step chain delete revert state',
        () {
      final now = DateTime(2026, 12, 16, 11, 0);
      final s = _cleanState(now: now, withClan: true);
      addTearDown(s.dispose);

      // Empty vehicle ID normalized; clan vehicle blocked.
      s.addVehicle(const VehicleRecord(
        id: '',
        name: 'VF8 Gia Đình',
        plate: '30A-12345',
        driver: 'Nguyễn An',
        odometerKm: 10000,
        inspectionDue: '16/12/2026',
        insuranceDue: '16/12/2027',
        kind: 'ecar',
        batteryRent: 1500000,
        batteryRentDay: 16,
        spaceOwner: AppSpace.family,
      ));
      s.addVehicle(const VehicleRecord(
        id: 'veh_clan',
        name: 'Xe họ',
        plate: '30B-99999',
        driver: 'An',
        odometerKm: 0,
        inspectionDue: '',
        insuranceDue: '',
        spaceOwner: AppSpace.clan,
      ));
      expect(s.vehicles.any((v) => v.id == 'veh_clan'), isFalse);
      final veh = s.vehicles.firstWhere((v) => v.name == 'VF8 Gia Đình');
      expect(veh.id, startsWith('veh_'));

      // Tie-order: two logs on same date show newer-added first.
      final customDay = DateTime(2026, 11, 10, 8, 30);
      final m1 = s.addMaintenance(
        vehicleId: veh.id,
        kind: 'Sửa chữa',
        km: 10100,
        cost: 200000,
        note: 'Lần 1',
        at: customDay,
        toFinance: true,
      )!;
      final m2 = s.addMaintenance(
        vehicleId: veh.id,
        kind: 'Sửa chữa',
        km: 10200,
        cost: 300000,
        note: 'Lần 2',
        at: customDay,
        toFinance: true,
      )!;
      expect(s.maintenanceFor(veh.id).first.id, m2.id);
      expect(s.maintenanceFor(veh.id)[1].id, m1.id);

      // Asset expense is stamped on customDay (dd/mm/yyyy), not hubNow().
      final exp1 = s.expenses.firstWhere((e) => e.id == m1.expenseId);
      expect(exp1.date, formatDdMmYyyy(customDay));

      // M-06 2-step chain delete on inspection:
      // #1 changes 16/12/2026 -> 16/12/2027, #2 changes 16/12/2027 -> 16/12/2028.
      s.recordInspection(
        veh.id,
        nextDue: DateTime(2027, 12, 16),
        cost: 340000,
        toFinance: true,
        at: now,
      );
      expect(
        s.vehicles.firstWhere((v) => v.id == veh.id).inspectionDue,
        '16/12/2027',
      );
      s.recordInspection(
        veh.id,
        nextDue: DateTime(2028, 12, 16),
        cost: 350000,
        toFinance: true,
        at: now,
      );
      expect(
        s.vehicles.firstWhere((v) => v.id == veh.id).inspectionDue,
        '16/12/2028',
      );

      final inspLogs = s
          .maintenanceFor(veh.id)
          .where((x) => x.kind == 'Đăng kiểm')
          .toList();
      expect(inspLogs.length, 2);
      final insp2 = inspLogs[0];
      final insp1 = inspLogs[1];
      final insp1ExpId = insp1.expenseId!;
      final insp2ExpId = insp2.expenseId!;
      expect(s.expenses.any((e) => e.id == insp1ExpId), isTrue);
      expect(s.expenses.any((e) => e.id == insp2ExpId), isTrue);

      // Deleting older inspection #1 keeps 16/12/2028 and passes prevValue to #2.
      s.removeMaintenance(insp1.id);
      expect(
        s.vehicles.firstWhere((v) => v.id == veh.id).inspectionDue,
        '16/12/2028',
      );
      expect(s.expenses.any((e) => e.id == insp1ExpId), isFalse);

      // Deleting newer inspection #2 reverts inspectionDue all the way back to 16/12/2026.
      s.removeMaintenance(insp2.id);
      expect(
        s.vehicles.firstWhere((v) => v.id == veh.id).inspectionDue,
        '16/12/2026',
      );
      expect(s.expenses.any((e) => e.id == insp2ExpId), isFalse);

      // M-06 chain delete on battery rent reverts paid month and removes expense.
      final rentLabel = s.payBatteryRent(veh.id, toFinance: true, now: now);
      expect(rentLabel, '12/2026');
      expect(
        s.vehicles.firstWhere((v) => v.id == veh.id).batteryRentPaidMonth,
        '2026-12',
      );
      final rentLog = s.maintenanceFor(veh.id).firstWhere(
            (x) => x.kind == 'Thuê pin',
          );
      final rentExpId = rentLog.expenseId!;
      expect(s.expenses.any((e) => e.id == rentExpId), isTrue);
      s.removeMaintenance(rentLog.id);
      expect(
        s.vehicles.firstWhere((v) => v.id == veh.id).batteryRentPaidMonth,
        isEmpty,
      );
      expect(s.expenses.any((e) => e.id == rentExpId), isFalse);

      // Viewer cannot mutate vehicles or maintenance.
      _addFamilyMember(
        s,
        id: 'm_vview',
        personId: 'p_vview',
        name: 'Em Út',
        accessLevel: SpaceAccessLevel.viewer,
      );
      s.setActingMember('m_vview');
      expect(s.canEditAssets(AppSpace.family), isFalse);
      expect(s.canPayBatteryRent(s.vehicles.first, now: now), isFalse);

      s.setOdometer(veh.id, 99999);
      s.setBatteryHealth(veh.id, 77);
      s.toggleInspectionBooked(veh.id);
      expect(
        s.vehicles.firstWhere((v) => v.id == veh.id).odometerKm,
        10200,
      );
      expect(
        s.vehicles.firstWhere((v) => v.id == veh.id).inspectionBooked,
        isFalse,
      );
      expect(
        s.addMaintenance(
          vehicleId: veh.id,
          kind: 'Thay lốp',
          km: 10300,
          at: now,
        ),
        isNull,
      );
      s.removeMaintenance(m1.id);
      expect(s.maintenanceFor(veh.id).any((x) => x.id == m1.id), isTrue);
      s.removeVehicle(veh.id);
      expect(s.vehicles.any((v) => v.id == veh.id), isTrue);
    });
  });

  group('Wave 5 Group 4: Appliances RBAC, ID normalization & date stamp', () {
    test('non-editors blocked; repair logs stamp custom date and chain delete', () {
      final now = DateTime(2026, 12, 16, 12, 0);
      final s = _cleanState(now: now, withClan: true);
      addTearDown(s.dispose);

      s.saveAppliance(const HomeAppliance(
        id: '',
        name: 'Máy lọc nước',
        brand: 'Karofi',
        careEveryMonths: 6,
      ));
      final app = s.appliances.firstWhere((a) => a.name == 'Máy lọc nước');
      expect(app.id, startsWith('ap_'));

      final repairDay = DateTime(2026, 11, 10, 9, 0);
      final rep = s.addApplianceRepair(
        applianceId: app.id,
        issue: 'Thay lõi lọc thô',
        cost: 350000,
        at: repairDay,
        isCare: true,
        toFinance: true,
      )!;
      expect(rep.id, startsWith('rp_'));
      final exp = s.expenses.firstWhere((e) => e.id == rep.expenseId);
      expect(exp.date, formatDdMmYyyy(repairDay));

      // Viewer cannot mutate or delete appliances/repairs.
      _addFamilyMember(
        s,
        id: 'm_aview',
        personId: 'p_aview',
        name: 'Chú Tám',
        accessLevel: SpaceAccessLevel.viewer,
      );
      s.setActingMember('m_aview');
      expect(
        s.addApplianceRepair(applianceId: app.id, issue: 'Hỏng van'),
        isNull,
      );
      s.removeApplianceRepair(rep.id);
      expect(s.repairsFor(app.id).any((x) => x.id == rep.id), isTrue);
      s.removeAppliance(app.id);
      expect(s.appliances.any((x) => x.id == app.id), isTrue);

      // Owner removes repair and verifies finance entry removed cleanly.
      s.setActingMember(null);
      s.removeApplianceRepair(rep.id);
      expect(s.repairsFor(app.id), isEmpty);
      expect(s.expenses.any((e) => e.id == exp.id), isFalse);
    });
  });

  group('Wave 5 Group 5: Study & Exams RBAC, fee lock bypass & person mapping', () {
    test('fee future lock, effectivePersonId mapping, and RBAC hold', () {
      final now = DateTime(2026, 12, 16, 13, 0);
      final s = _cleanState(now: now, withClan: true);
      addTearDown(s.dispose);

      final childMember = _addFamilyMember(
        s,
        id: 'm_child',
        personId: 'p_child',
        name: 'Bé Bắp Học',
        relation: 'Con',
        accessLevel: SpaceAccessLevel.member,
      );

      // Save profile under personId; verify lookup via both personId and memberId.
      s.saveStudentProfile(StudentProfile(
        personId: childMember.personId!,
        school: 'THCS Dịch Vọng',
        className: '7A1',
      ));
      expect(s.studentProfileFor(childMember.id)?.school, 'THCS Dịch Vọng');
      expect(
        s.studentProfileFor(childMember.personId!)?.school,
        'THCS Dịch Vọng',
      );
      expect(
        s.studentMembers.any((m) => m.id == childMember.id),
        isTrue,
      );

      // Future school fee cannot bypass lock via saveSchoolFee(..., paid: true).
      s.saveSchoolFee(SchoolFee(
        id: '',
        personId: childMember.personId!,
        title: 'Học phí tháng 1',
        amount: 2000000,
        dueDate: '25/12/2026',
        paid: true,
      ));
      expect(
        s.schoolFeesFor(childMember.id).any((f) => f.paid),
        isFalse,
      );

      // Due-today school fee can be paid on date t and stamps 'Học tập' expense at t.
      s.saveSchoolFee(SchoolFee(
        id: '',
        personId: childMember.personId!,
        title: 'Học phí tháng 12',
        amount: 1800000,
        dueDate: '16/12/2026',
      ));
      final dueFee = s
          .schoolFeesFor(childMember.id)
          .firstWhere((f) => f.title == 'Học phí tháng 12');
      expect(dueFee.id, startsWith('sf_'));

      s.paySchoolFee(dueFee.id, toFinance: true, now: now);
      final paidFee =
          s.schoolFeesFor(childMember.id).firstWhere((f) => f.id == dueFee.id);
      expect(paidFee.paid, isTrue);
      final feeExp = s.expenses.firstWhere((e) => e.id == paidFee.lastExpenseId);
      expect(feeExp.category, 'Học tập');
      expect(feeExp.date, formatDdMmYyyy(now));

      // ClassSchedule + driverId matching works across personId & memberId.
      final famActor = s.actingMemberForSpace(AppSpace.family);
      s.saveClassSchedule(ClassSchedule(
        id: '',
        personId: childMember.personId!,
        personName: childMember.name,
        subject: 'Toán nâng cao',
        weekdays: [now.weekday],
        time: '18:00',
        driver: 'Nguyễn An',
        driverId: famActor?.personId ?? famActor?.id ?? '',
      ));
      expect(
        s
            .studyReminders(now)
            .any((r) => r.id.startsWith('pickup_') && r.title.contains(childMember.name)),
        isTrue,
      );

      // Exam normalization & saveExamResult.
      s.addExamSchedule(ExamSchedule(
        id: '',
        studentName: childMember.name,
        title: 'Thi học kỳ I',
        examDate: '20/12/2026',
        memberIds: [childMember.personId!],
      ));
      final exam = s.examSchedules.firstWhere((e) => e.title == 'Thi học kỳ I');
      expect(exam.id, startsWith('ex_'));
      s.saveExamResult(exam.id, '9.5');
      expect(
        s.examSchedules.firstWhere((e) => e.id == exam.id).result,
        '9.5',
      );

      // Viewer cannot mutate study/exam/fees.
      _addFamilyMember(
        s,
        id: 'm_sview',
        personId: 'p_sview',
        name: 'Người xem học',
        accessLevel: SpaceAccessLevel.viewer,
      );
      s.setActingMember('m_sview');
      expect(s.canEditStudy(AppSpace.family), isFalse);

      final trCountBefore = s.termResultsFor(childMember.id).length;
      expect(
        s.saveTermResult(TermResult(
          id: '',
          personId: childMember.personId!,
          schoolYear: '2026–2027',
          term: 'Học kỳ I',
          average: 9.0,
        )),
        isFalse,
      );
      expect(s.termResultsFor(childMember.id).length, trCountBefore);

      s.saveExamResult(exam.id, '0.0');
      expect(
        s.examSchedules.firstWhere((e) => e.id == exam.id).result,
        '9.5',
      );
      s.removeExamSchedule(exam.id);
      expect(s.examSchedules.any((e) => e.id == exam.id), isTrue);
    });
  });

  group('Wave 5 Group 6: Vault, Break-Glass & Cross-Space isolation', () {
    testWidgets('senior blocked from family vault & urgent/inbox isolate docs',
        (t) async {
      final now = DateTime(2026, 12, 16, 10, 0);
      final backend = MemoryBackend();
      final seniorState = await _pairSeniorDevice(t, backend, now: now);

      expect(seniorState.canAccessSharedVault(AppSpace.family), isFalse);
      expect(seniorState.canEditVault(AppSpace.family), isFalse);

      // Seed expired (yesterday) family & personal docs via sync JSON.
      seniorState.applyRemoteJson({
        'vaultDocs': [
          const VaultDocument(
            id: 'doc_fam_exp',
            title: 'Hợp đồng gia đình',
            type: 'Hợp đồng',
            encryptedSize: '1 MB',
            updatedAt: '01/12/2026',
            spaceOwner: 'FAMILY',
            expiryDate: '15/12/2026',
          ).toJson(),
          const VaultDocument(
            id: 'doc_per_exp',
            title: 'Thẻ cá nhân',
            type: 'Giấy tờ tuỳ thân',
            encryptedSize: '1 MB',
            updatedAt: '01/12/2026',
            spaceOwner: 'PERSONAL',
            expiryDate: '15/12/2026',
          ).toJson(),
        ],
      });

      // Senior attempts to add/update/remove a FAMILY doc -> blocked!
      seniorState.addVaultDocument(const VaultDocument(
        id: 'doc_sr_add',
        title: 'Thêm trái phép',
        type: 'Khác',
        encryptedSize: '10 KB',
        updatedAt: '16/12/2026',
        spaceOwner: 'FAMILY',
      ));
      expect(seniorState.vaultDocs.any((d) => d.id == 'doc_sr_add'), isFalse);

      seniorState.updateVaultDocument(const VaultDocument(
        id: 'doc_fam_exp',
        title: 'Sửa trái phép',
        type: 'Hợp đồng',
        encryptedSize: '1 MB',
        updatedAt: '16/12/2026',
        spaceOwner: 'FAMILY',
      ));
      expect(
        seniorState.vaultDocs
            .firstWhere((d) => d.id == 'doc_fam_exp')
            .title,
        'Hợp đồng gia đình',
      );

      await seniorState.removeVaultDocument('doc_fam_exp');
      expect(seniorState.vaultDocs.any((d) => d.id == 'doc_fam_exp'), isTrue);

      // Senior must NOT see Family vault docs in expiringDocs, urgentNow or inbox.
      expect(
        seniorState
            .expiringDocs(now, AppSpace.family)
            .any((e) => e.doc.id == 'doc_fam_exp'),
        isFalse,
      );
      expect(
        seniorState
            .urgentNow(space: AppSpace.family, now: now)
            .any((u) => u.id == 'doc_fam_exp'),
        isFalse,
      );
      expect(
        seniorState
            .computeInboxNotifications(referenceTime: now)
            .any((n) => n.id.contains('doc_fam_exp')),
        isFalse,
      );
    });

    test('break-glass and personal/family expiringDocs isolation', () {
      final now = DateTime(2026, 12, 16, 10, 0);
      final s = _cleanState(now: now);
      addTearDown(s.dispose);

      s.addVaultDocument(const VaultDocument(
        id: 'doc_fam_1',
        title: 'Sổ đỏ nhà',
        type: 'Nhà đất',
        encryptedSize: '2 MB',
        updatedAt: '16/12/2026',
        spaceOwner: 'FAMILY',
        expiryDate: '15/12/2026',
      ));
      s.addVaultDocument(const VaultDocument(
        id: 'doc_per_1',
        title: 'Hộ chiếu riêng',
        type: 'Hộ chiếu',
        encryptedSize: '1 MB',
        updatedAt: '16/12/2026',
        spaceOwner: 'PERSONAL',
        expiryDate: '15/12/2026',
      ));

      expect(
        s.expiringDocs(now, AppSpace.personal).map((e) => e.doc.id),
        equals(['doc_per_1']),
      );
      expect(
        s.expiringDocs(now, AppSpace.family).map((e) => e.doc.id),
        equals(['doc_fam_1']),
      );
      expect(
        s.urgentNow(space: AppSpace.personal, now: now).map((u) => u.id),
        contains('doc_per_1'),
      );
      expect(
        s.urgentNow(space: AppSpace.personal, now: now).map((u) => u.id),
        isNot(contains('doc_fam_1')),
      );

      // Viewer (preview mode) cannot configure Break-Glass; owner (non-preview) can.
      _addFamilyMember(
        s,
        id: 'm_bgview',
        personId: 'p_bgview',
        name: 'Người xem két',
        accessLevel: SpaceAccessLevel.viewer,
      );
      s.setActingMember('m_bgview');
      expect(
        s.configureEmergencyBreakGlass(
          grantedToName: 'Bà Hoa',
          grantedToRelation: 'Mẹ',
          active: true,
          duration: const Duration(hours: 24),
        ),
        isFalse,
      );
      s.setActingMember(null);
      expect(
        s.configureEmergencyBreakGlass(
          grantedToName: 'Bà Hoa',
          grantedToRelation: 'Mẹ',
          active: true,
          duration: const Duration(hours: 24),
        ),
        isTrue,
      );
      expect(s.emergencyGrant.isValidAt(now), isTrue);
    });
  });

  group('Wave 5 Group 7: Clan Fund RBAC, display rename, date math & tools', () {
    test('treasurer gating, viewer block, calendar days & addSplit IDs', () {
      final lateEvening = DateTime(2026, 12, 16, 23, 50);
      final s =
          _cleanState(now: lateEvening, withClan: true, space: AppSpace.clan);
      addTearDown(s.dispose);

      // Empty campaign title is rejected even for treasurer.
      expect(s.createFundCampaign(title: '   '), isNull);

      // Create valid campaign due tomorrow (17/12/2026) and set fund account.
      final c = s.createFundCampaign(
        title: 'Giỗ Tổ 2026',
        deadline: '17/12/2026',
      )!;
      s.setFundAccount(const FundAccount(
        bankBin: '970415',
        accountNo: '11223344',
        accountName: 'QUY HO NGUYEN',
      ));
      expect(s.fundAccount.accountName, 'QUY HO NGUYEN');

      // Add a regular clan member and a clan viewer.
      s.addSpaceMember(
        AppSpace.clan,
        const SpaceMember(
          id: 'cm_member',
          personId: 'p_cm_member',
          name: 'Chú Bảy',
          relation: 'Chú',
          role: 'Thành viên',
          accessLevel: SpaceAccessLevel.member,
        ),
      );
      s.addSpaceMember(
        AppSpace.clan,
        const SpaceMember(
          id: 'cm_viewer',
          personId: 'p_cm_viewer',
          name: 'Cháu Khách',
          relation: 'Cháu',
          role: 'Khách',
          accessLevel: SpaceAccessLevel.viewer,
        ),
      );

      // Non-treasurer member cannot create campaign or change fund account,
      // but CAN submit a pending contribution.
      s.setActingMember('cm_member');
      expect(s.canManageFund, isFalse);
      expect(s.createFundCampaign(title: 'Đợt trái phép'), isNull);
      s.setFundAccount(const FundAccount(
        bankBin: '970436',
        accountNo: '999999',
        accountName: 'FAKE',
      ));
      expect(s.fundAccount.accountName, 'QUY HO NGUYEN');

      final pending = s.recordFundContribution(
        campaignId: c.id,
        personName: 'Chú Bảy',
        personId: 'p_cm_member',
        amount: 500000,
      );
      expect(pending, isNotNull);
      expect(pending!.confirmed, isFalse);

      // While pending, fundNotifications shows live_fund_due_${c.id} with pending body.
      final pendingNotifs = s.fundNotifications(lateEvening);
      final dueWhilePending = pendingNotifs
          .firstWhere((n) => n.id == 'live_fund_due_${c.id}');
      expect(dueWhilePending.body, appL10n.fundDuePendingBody('17/12/2026'));

      // Treasurer confirms it, then member renames display name:
      // fundNotifications must match confirmed gift via personId (dropping live_fund_due)
      // and keep live_fund_ok without comparing confirmedBy against renamed actingDisplayName.
      s.setActingMember(null);
      expect(s.confirmFundEntry(pending.id), isTrue);
      final cmMember = s
          .spaceSettings(AppSpace.clan)
          .members
          .firstWhere((m) => m.id == 'cm_member');
      s.updateSpaceMember(
        AppSpace.clan,
        cmMember.copyWith(name: 'Ông Bảy Mới'),
      );
      s.setActingMember('cm_member');
      final afterConfirm = s.fundNotifications(lateEvening);
      expect(
        afterConfirm.any((n) => n.id == 'live_fund_due_${c.id}'),
        isFalse,
      );
      expect(
        afterConfirm.any((n) => n.id == 'live_fund_ok_${pending.id}'),
        isTrue,
      );

      // Viewer in clan cannot contribute; still sees due notification with 1 calendar day left at 23:50.
      s.setActingMember('cm_viewer');
      expect(
        s.recordFundContribution(
          campaignId: c.id,
          personName: 'Cháu Khách',
          personId: 'p_cm_viewer',
          amount: 100000,
        ),
        isNull,
      );
      final viewerNotifs = s.fundNotifications(lateEvening);
      final dueForViewer =
          viewerNotifs.firstWhere((n) => n.id == 'live_fund_due_${c.id}');
      expect(dueForViewer.body, appL10n.fundDueInDays(1, '17/12/2026'));

      // addSplit creates unique IDs even on rapid consecutive calls.
      final splitIds = <String>{};
      for (var i = 0; i < 10; i++) {
        final r = s.addSplit(
          title: 'Chia tiền $i',
          total: 100000,
          names: const ['A', 'B'],
          at: lateEvening,
        )!;
        splitIds.add(r.id);
      }
      expect(splitIds.length, 10);
    });
  });

  group('Wave 5 Group 8: UI widget RBAC gating', () {
    testWidgets('VehiclesView & VehicleDetailBody hide edit controls from viewer',
        (t) async {
      final now = DateTime(2026, 12, 16, 10, 0);
      final s = _cleanState(now: now);
      addTearDown(s.dispose);

      s.addVehicle(const VehicleRecord(
        id: 'veh_ui',
        name: 'Air Blade',
        plate: '29D1-11111',
        driver: 'Nguyễn An',
        odometerKm: 5000,
        inspectionDue: '',
        insuranceDue: '20/12/2026',
        kind: 'moto',
        spaceOwner: AppSpace.family,
      ));
      _addFamilyMember(
        s,
        id: 'm_ui_v',
        personId: 'p_ui_v',
        name: 'Xem Xe',
        accessLevel: SpaceAccessLevel.viewer,
      );

      // Owner sees FAB to add vehicle.
      await t.pumpWidget(_wrapApp(s, const VehiclesView()));
      await t.pumpAndSettle();
      expect(find.byType(FloatingActionButton), findsOneWidget);

      // Viewer does NOT see FAB or VehicleDetailBody edit controls.
      s.setActingMember('m_ui_v');
      await t.pumpWidget(_wrapApp(s, const VehiclesView()));
      await t.pumpAndSettle();
      expect(find.byType(FloatingActionButton), findsNothing);

      await t.pumpWidget(
        _wrapApp(s, const Scaffold(body: VehicleDetailBody(vehicleId: 'veh_ui'))),
      );
      await t.pumpAndSettle();
      expect(find.byType(FloatingActionButton), findsNothing);
    });

    testWidgets(
        'AppliancesView, EducationView, FinancesScreen & FundCampaignScreen respect RBAC',
        (t) async {
      final now = DateTime(2026, 12, 16, 10, 0);
      final s = _cleanState(now: now, withClan: true);
      addTearDown(s.dispose);

      s.saveAppliance(const HomeAppliance(
        id: 'ap_ui',
        name: 'Tủ lạnh',
        brand: 'LG',
      ));
      _addFamilyMember(
        s,
        id: 'm_ui_viewer',
        personId: 'p_ui_viewer',
        name: 'Người Xem Chung',
        accessLevel: SpaceAccessLevel.viewer,
      );

      // AppliancesView: viewer has no add FAB.
      s.setActingMember('m_ui_viewer');
      await t.pumpWidget(_wrapApp(s, const AppliancesView()));
      await t.pumpAndSettle();
      expect(find.byType(FloatingActionButton), findsNothing);

      await t.pumpWidget(_wrapApp(
        s,
        const Scaffold(body: ApplianceDetailBody(applianceId: 'ap_ui')),
      ));
      await t.pumpAndSettle();
      expect(find.byIcon(Icons.edit_outlined), findsNothing);

      // EducationView: viewer has no add FAB.
      await t.pumpWidget(_wrapApp(s, const EducationView()));
      await t.pumpAndSettle();
      expect(find.byType(FloatingActionButton), findsNothing);

      // FinancesScreen: viewer in Family sees no budget action button or quick tune button.
      await t.pumpWidget(_wrapApp(s, const FinancesScreen()));
      await t.pumpAndSettle();
      expect(find.byIcon(Icons.tune_rounded), findsNothing);
      expect(find.text(appL10n.financeBudget), findsNothing);

      // Owner DOES see budget action on FinancesScreen.
      s.setActingMember(null);
      await t.pumpWidget(_wrapApp(s, const FinancesScreen()));
      await t.pumpAndSettle();
      expect(find.text(appL10n.financeBudget), findsOneWidget);

      // ClanFundScreen / FundCampaignScreen: clan viewer cannot contribute.
      s.setSpace(AppSpace.clan);
      final c = s.createFundCampaign(title: 'Quỹ Mừng Thọ')!;
      s.addSpaceMember(
        AppSpace.clan,
        const SpaceMember(
          id: 'cm_ui_view',
          personId: 'p_cm_ui_view',
          name: 'Khách Quỹ',
          relation: 'Cháu',
          role: 'Khách',
          accessLevel: SpaceAccessLevel.viewer,
        ),
      );
      s.setActingMember('cm_ui_view');
      await t.pumpWidget(_wrapApp(s, const ClanFundScreen()));
      await t.pumpAndSettle();
      expect(find.byType(FloatingActionButton), findsNothing);

      await t.pumpWidget(_wrapApp(s, FundCampaignScreen(campaignId: c.id)));
      await t.pumpAndSettle();
      expect(find.byType(FloatingActionButton), findsNothing);
    });
  });
}
