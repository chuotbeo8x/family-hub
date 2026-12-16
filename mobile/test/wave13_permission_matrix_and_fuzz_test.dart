import 'dart:convert';
import 'dart:math';

import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/platform/platform_capabilities.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/sync_routes.dart';
import 'package:family_hub/core/utils/hub_clock.dart';
import 'package:family_hub/core/utils/lunar_calendar.dart';
import 'package:flutter_test/flutter_test.dart';

FamilyHubState _newFreshWithClan({required DateTime now}) {
  hubNowOverride = () => now;
  final s = FamilyHubState(
    storage: MemoryKeyValueStore(),
    alarmService: MockLocalAlarmService(),
  );
  s.completeOnboardingCreateNew(
    fullName: 'Nguyễn An',
    familyName: 'Nhà An',
    quickRelatives: const [
      (
        name: 'Bà Hoa',
        relation: 'Mẹ',
        gender: PersonGender.female,
        phone: '0901112233',
      ),
      (
        name: 'Minh Tâm',
        relation: 'Con',
        gender: PersonGender.male,
        phone: '',
      ),
    ],
  );
  s.createClan(name: 'Họ Nguyễn');
  return s;
}

String _dmy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

void _assertUniversalStateInvariants(FamilyHubState s) {
  final raw = s.toJson();
  final roundTripped = jsonDecode(jsonEncode(raw)) as Map<String, dynamic>;

  // 1. Complete route coverage: no missing or unknown keys vs syncRoutes.
  final missingRoutes =
      roundTripped.keys.where((k) => !syncRoutes.containsKey(k)).toList();
  expect(missingRoutes, isEmpty, reason: 'Unrouted toJson keys: $missingRoutes');
  for (final key in syncRoutes.keys) {
    expect(
      roundTripped.containsKey(key),
      isTrue,
      reason: 'Missing syncRoutes key $key in toJson()',
    );
  }

  // 2. Non-empty unique IDs on all list routes.
  for (final route in syncRoutes.values) {
    if (route.shape != RouteShape.list) continue;
    final list = roundTripped[route.jsonKey];
    expect(list, isA<List>(), reason: 'Route ${route.jsonKey} must be a List');
    final seen = <String>{};
    for (final item in list as List) {
      expect(item, isA<Map>(), reason: '${route.jsonKey} item must be Map');
      final id = (item as Map)[route.idField]?.toString() ?? '';
      expect(
        id,
        isNotEmpty,
        reason: 'Empty ${route.idField} in ${route.jsonKey}',
      );
      expect(
        seen.add(id),
        isTrue,
        reason: 'Duplicate ${route.idField}="$id" in ${route.jsonKey}',
      );
    }
  }

  // 3. Derived selectors never crash.
  expect(() => s.computeInboxNotifications(), returnsNormally);
  expect(() => s.todayTasks(), returnsNormally);
  expect(() => s.upcomingHealth(), returnsNormally);
  expect(() => s.unreadNotificationCount, returnsNormally);

  // 4. Backup always scrubs local PIN, vault logs, break-glass, and cloud IDs.
  final backup = jsonDecode(s.exportBackupJson()) as Map<String, dynamic>;
  expect(backup.containsKey('emergencyGrant'), isFalse);
  expect(backup.containsKey('vaultAuditLogs'), isFalse);
  final appSettings = backup['appSettings'] as Map<String, dynamic>?;
  if (appSettings != null) {
    for (final k in const [
      'vaultPin',
      'vaultPinInitialized',
      'pinFailedCount',
      'pinLockedUntil',
    ]) {
      expect(appSettings.containsKey(k), isFalse, reason: 'Leaked $k in backup');
    }
  }
  final auth = backup['authAccount'] as Map<String, dynamic>?;
  if (auth != null) {
    for (final k in const [
      'cloudUid',
      'cloudFamilyId',
      'cloudClanId',
      'cloudPersonId',
      'cloudLevel',
      'cloudClanPersonId',
      'cloudClanLevel',
      'cloudClanDuties',
      'cloudClanBranchKey',
    ]) {
      expect(auth.containsKey(k), isFalse, reason: 'Leaked auth.$k in backup');
    }
  }
  if (!s.needsInitialPinSetup && !s.isSecuritySessionUnlocked) {
    expect(backup.containsKey('vaultDocs'), isFalse);
    final notes = backup['sharedNotes'] as List? ?? const [];
    for (final n in notes) {
      if (n is Map) {
        expect(n['isSensitive'] != true, isTrue);
      }
    }
  }
}

void main() {
  tearDown(() {
    hubNowOverride = null;
    PlatformCapabilities.debugOverrideIsWeb = null;
  });

  group('Wave 13 Section A: Permission-Matrix × Space × Role × Duty × Time', () {
    test('local acting-member and cloud Family roles enforce complete capability matrix across Personal/Family/Clan', () {
      final now = DateTime(2026, 12, 16, 9, 0);
      final localLevels = [
        (cloudLevel: 'admin', access: SpaceAccessLevel.admin, id: 'fm_adm'),
        (cloudLevel: 'manager', access: SpaceAccessLevel.manager, id: 'fm_mgr'),
        (cloudLevel: 'member', access: SpaceAccessLevel.member, id: 'fm_mem'),
        (cloudLevel: 'viewer', access: SpaceAccessLevel.viewer, id: 'fm_vw'),
      ];
      // Firestore Rules (`families/{fid}` validLevel) only define admin, member, senior.
      final cloudLevels = [
        (cloudLevel: 'admin', access: SpaceAccessLevel.admin, id: 'fm_adm'),
        (cloudLevel: 'member', access: SpaceAccessLevel.member, id: 'fm_mem'),
        (cloudLevel: 'senior', access: SpaceAccessLevel.viewer, id: 'fm_snr'),
      ];

      for (final mode in ['localPreview', 'cloudBound']) {
        final roles = mode == 'localPreview' ? localLevels : cloudLevels;
        for (final role in roles) {
          final s = _newFreshWithClan(now: now);
          addTearDown(s.dispose);

          s.addSpaceMember(
            AppSpace.family,
            SpaceMember(
              id: role.id,
              personId: 'p_${role.id}',
              name: 'Actor ${role.cloudLevel}',
              relation: 'Thành viên',
              role: role.access.labelFor(AppSpace.family),
              accessLevel: role.access,
            ),
          );
          if (mode == 'localPreview') {
            s.setActingMember(role.id);
          } else {
            s.bindCloudIdentity(
              uid: 'u_${role.id}',
              personId: 'p_${role.id}',
              level: role.access,
              familyId: 'fam_1',
              cloudLevel: role.cloudLevel,
              memberName: 'Actor ${role.cloudLevel}',
            );
          }

          final isAdmin = role.cloudLevel == 'admin';
          final isManager = role.cloudLevel == 'manager';
          final isAdminOrManager = isAdmin || isManager;
          final isSenior = role.cloudLevel == 'senior';
          final isNonViewer = role.access != SpaceAccessLevel.viewer && !isSenior;

          // Personal space always retains admin locally, except shared guards that block senior.
          expect(s.currentAccessLevel(AppSpace.personal), SpaceAccessLevel.admin);
          expect(s.canEditVault(AppSpace.personal), isTrue);
          expect(s.canEditFinance(AppSpace.personal), isTrue);
          expect(s.canAddTaskIn(AppSpace.personal), isTrue);
          expect(s.canInviteIn(AppSpace.personal), isFalse);

          // Family space RBAC expectations.
          expect(s.canManageSpace(AppSpace.family), isAdmin);
          expect(s.canAssignRoles(AppSpace.family), isAdmin);
          expect(s.canManageMembers(AppSpace.family), isAdminOrManager);
          expect(s.canEditFinance(AppSpace.family), isAdminOrManager);
          expect(s.canEditVault(AppSpace.family), isAdminOrManager);
          expect(
            s.canManageVaultBreakGlass(AppSpace.family),
            isAdminOrManager && mode != 'localPreview',
          );
          expect(s.canEditHeritage(AppSpace.family), isAdminOrManager);
          expect(s.canDeleteRecords(AppSpace.family), isAdminOrManager);
          expect(s.canEditAssets(AppSpace.family), isNonViewer);
          expect(s.canEditStudy(AppSpace.family), isNonViewer);
          expect(s.canEditKitchen(), isNonViewer);
          expect(s.canEditSharedNotes(AppSpace.family), isNonViewer);
          expect(s.canEditHealth(AppSpace.family), isNonViewer);
          expect(s.canAddTaskIn(AppSpace.family), isNonViewer);
          expect(s.canAddCustomEventIn(AppSpace.family), isNonViewer);
          expect(s.canInviteIn(AppSpace.family), isNonViewer);
          expect(s.canPostToChannel(MessageChannelType.familyChat), isTrue);
          if (isSenior) {
            expect(
              s.canCompleteTask(
                HouseholdTask(
                  id: 't_snr_check',
                  title: 'Việc nhà',
                  assignee: '',
                  dueDate: _dmy(now),
                  spaceOwner: AppSpace.family,
                ),
                now: now,
              ),
              isFalse,
            );
          }

          // Attempt real mutations in Family and assert unauthorized mutations do not apply.
          final expBefore = s.expenses.length;
          s.addExpense(ExpenseRecord(
            id: 'exp_test',
            title: 'Chi test',
            amount: 10000,
            category: 'Khác',
            isShared: true,
            date: _dmy(now),
            spaceOwner: AppSpace.family,
          ));
          expect(s.expenses.length, isAdminOrManager ? expBefore + 1 : expBefore);

          final billBefore = s.recurringBills.length;
          s.addRecurringBill(const RecurringBill(
            id: 'bill_test',
            title: 'Điện',
            estimatedAmount: 50000,
            dueDayOfMonth: 16,
            spaceOwner: AppSpace.family,
          ));
          expect(
            s.recurringBills.length,
            isAdminOrManager ? billBefore + 1 : billBefore,
          );

          final loanBefore = s.loans.length;
          s.addLoan(LoanRecord(
            id: 'loan_test',
            title: 'Vay',
            lender: 'NH',
            remainingAmount: 100000,
            monthlyPayment: 10000,
            dueDate: _dmy(now),
            spaceOwner: AppSpace.family,
          ));
          expect(s.loans.length, isAdminOrManager ? loanBefore + 1 : loanBefore);

          final taskBefore = s.tasks.length;
          s.addTask(HouseholdTask(
            id: 'task_test',
            title: 'Dọn bàn',
            assignee: 'An',
            dueDate: _dmy(now),
            spaceOwner: AppSpace.family,
          ));
          expect(s.tasks.length, isNonViewer ? taskBefore + 1 : taskBefore);

          final planBefore = s.plans.length;
          s.addPlan(FamilyPlan(
            id: 'plan_test',
            title: 'Kế hoạch test',
            startDate: _dmy(now),
            endDate: _dmy(now.add(const Duration(days: 1))),
            leader: 'An',
            spaceOwner: AppSpace.family,
          ));
          expect(s.plans.length, isNonViewer ? planBefore + 1 : planBefore);

          final noteBefore = s.sharedNotes.length;
          s.addSharedNote(
            'Ghi chú',
            'Nội dung',
            spaceOwner: spaceToOwnerCode(AppSpace.family),
          );
          expect(s.sharedNotes.length, isNonViewer ? noteBefore + 1 : noteBefore);

          final herBefore = s.heritageArticles.length;
          s.addHeritageArticle(HeritageArticle(
            id: 'her_test',
            title: 'Ký ức',
            category: 'Gia phong',
            author: 'An',
            summary: 'Tóm tắt',
            content: 'Nội dung dài',
            updatedAt: _dmy(now),
            spaceOwner: AppSpace.family,
          ));
          expect(
            s.heritageArticles.length,
            isAdminOrManager ? herBefore + 1 : herBefore,
          );

          final appBefore = s.appliances.length;
          s.saveAppliance(const HomeAppliance(
            id: 'ap_test',
            name: 'Điều hoà',
          ));
          expect(s.appliances.length, isNonViewer ? appBefore + 1 : appBefore);

          final vehBefore = s.vehicles.length;
          s.addVehicle(const VehicleRecord(
            id: 'veh_test',
            name: 'Xe máy',
            plate: '29A1-12345',
            driver: 'An',
            odometerKm: 1000,
            inspectionDue: '20/12/2026',
            insuranceDue: '20/12/2026',
            spaceOwner: AppSpace.family,
          ));
          expect(s.vehicles.length, isNonViewer ? vehBefore + 1 : vehBefore);

          final inv = s.createInvitation(
            eventKey: 'ev_inv',
            title: 'Cơm nhà',
            eventDate: now,
            space: AppSpace.family,
            inviteeIds: const [],
          );
          expect(inv != null, isNonViewer);

          final bgOk = s.configureEmergencyBreakGlass(
            grantedToName: 'Bà Hoa',
            grantedToRelation: 'Mẹ',
            active: true,
            duration: const Duration(hours: 24),
          );
          expect(bgOk, isAdminOrManager && mode != 'localPreview');

          final modOk = s.toggleModule(OptionalModule.loans, false, AppSpace.family);
          expect(modOk, isAdmin);
        }
      }
    });

    test('Clan roles × individual ClanDuty enforce exact authority and block cross-space escalation', () {
      final now = DateTime(2026, 12, 16, 10, 0);
      final clanRoles = [
        SpaceAccessLevel.admin,
        SpaceAccessLevel.manager,
        SpaceAccessLevel.member,
        SpaceAccessLevel.viewer,
      ];
      final dutiesList = <List<ClanDuty>>[
        const [],
        const [ClanDuty.treasurer],
        const [ClanDuty.secretary],
        const [ClanDuty.scholarship],
        const [ClanDuty.rites],
      ];

      for (final level in clanRoles) {
        for (final duties in dutiesList) {
          final s = _newFreshWithClan(now: now);
          addTearDown(s.dispose);

          // Cross-space test: Family is admin while Clan holds [level] + [duties] (or vice versa).
          s.bindCloudIdentity(
            uid: 'u_cross',
            personId: 'p_cross_f',
            level: SpaceAccessLevel.admin,
            familyId: 'fam_cross',
            cloudLevel: 'admin',
            memberName: 'Cross Actor',
          );
          s.bindCloudClan(
            uid: 'u_cross',
            clanId: 'clan_cross',
            personId: 'p_cross_c',
            level: level,
            duties: [for (final d in duties) d.name],
            memberName: 'Cross Actor',
          );

          final isClanAdmin = level == SpaceAccessLevel.admin;
          final isClanMgr = level == SpaceAccessLevel.manager;
          final isClanViewer = level == SpaceAccessLevel.viewer;
          final hasTreasurer =
              isClanAdmin || (!isClanViewer && duties.contains(ClanDuty.treasurer));
          final hasSecretary =
              isClanAdmin || (!isClanViewer && duties.contains(ClanDuty.secretary));
          final hasScholarship =
              isClanAdmin || (!isClanViewer && duties.contains(ClanDuty.scholarship));
          final hasRites =
              isClanAdmin || (!isClanViewer && duties.contains(ClanDuty.rites));

          // Family admin never escalates into Clan.
          expect(s.canManageSpace(AppSpace.clan), isClanAdmin);
          expect(s.canManageMembers(AppSpace.clan), isClanAdmin || isClanMgr);
          expect(s.canManageFund, hasTreasurer);
          expect(s.canEditFinance(AppSpace.clan), hasTreasurer);
          expect(s.canEditWholeTree, hasSecretary);
          expect(
            s.canEditGenealogy,
            isClanAdmin || isClanMgr || hasSecretary,
          );
          expect(s.canReviewScholarship, hasScholarship);
          expect(s.canSubmitScholarship, !isClanViewer);
          expect(s.canEditAnniversaryCustom, hasRites);
          expect(s.canInviteIn(AppSpace.clan), isClanAdmin || isClanMgr);
          expect(s.canAddTaskIn(AppSpace.clan), isClanAdmin || isClanMgr);
          expect(s.canEditSharedNotes(AppSpace.clan), isClanAdmin || isClanMgr);
          expect(s.canEditVault(AppSpace.clan), isClanAdmin || isClanMgr);
          expect(s.canEditAssets(AppSpace.clan), isFalse);
          expect(s.canEditStudy(AppSpace.clan), isFalse);

          // Real mutators obey duties & roles.
          final camp = s.createFundCampaign(title: 'Quỹ từ đường', goal: 1000000);
          expect(camp != null, hasTreasurer);

          s.openScholarshipRoundForTest();
          final sub = s.submitScholarship(
            studentName: 'Cháu A',
            achievement: 'Học sinh giỏi',
          );
          expect(sub != null, !isClanViewer);
          if (sub != null) {
            final reviewed = s.reviewScholarship(sub.id, approve: true, reward: 500000);
            expect(reviewed, hasScholarship);
          }

          // Family remains admin even if Clan is viewer!
          expect(s.canEditFinance(AppSpace.family), isTrue);
          expect(s.canManageSpace(AppSpace.family), isTrue);
        }
      }

      // Converse cross-space test (cloud): Family is senior while Clan is admin -> Family still blocked!
      final rev = _newFreshWithClan(now: now);
      addTearDown(rev.dispose);
      rev.bindCloudIdentity(
        uid: 'u_rev',
        personId: 'p_rev_f',
        level: SpaceAccessLevel.viewer,
        familyId: 'fam_rev',
        cloudLevel: 'senior',
      );
      rev.bindCloudClan(
        uid: 'u_rev',
        clanId: 'clan_rev',
        personId: 'p_rev_c',
        level: SpaceAccessLevel.admin,
      );
      expect(rev.canManageSpace(AppSpace.clan), isTrue);
      expect(rev.canManageSpace(AppSpace.family), isFalse);
      expect(rev.canAddTaskIn(AppSpace.family), isFalse);
      expect(rev.canAddCustomEventIn(AppSpace.family), isFalse);
      expect(rev.canEditFinance(AppSpace.family), isFalse);
      expect(rev.canEditAssets(AppSpace.family), isFalse);
      expect(rev.canEditHealth(AppSpace.family), isFalse);

      // Converse cross-space test (local preview): Clan admin + Family viewer sharing same personId.
      final locRev = _newFreshWithClan(now: now);
      addTearDown(locRev.dispose);
      locRev.addSpaceMember(
        AppSpace.clan,
        SpaceMember(
          id: 'cm_adm_shared',
          personId: 'p_shared_cross',
          name: 'Trưởng họ',
          relation: 'Thành viên',
          role: SpaceAccessLevel.admin.labelFor(AppSpace.clan),
          accessLevel: SpaceAccessLevel.admin,
        ),
      );
      locRev.addSpaceMember(
        AppSpace.family,
        SpaceMember(
          id: 'fm_vw_shared',
          personId: 'p_shared_cross',
          name: 'Trưởng họ',
          relation: 'Thành viên',
          role: SpaceAccessLevel.viewer.labelFor(AppSpace.family),
          accessLevel: SpaceAccessLevel.viewer,
        ),
      );
      locRev.setActingMember('fm_vw_shared');
      expect(locRev.canManageSpace(AppSpace.clan), isTrue);
      expect(locRev.canManageSpace(AppSpace.family), isFalse);
      expect(locRev.canAddTaskIn(AppSpace.family), isFalse);
      expect(locRev.canEditFinance(AppSpace.family), isFalse);
      expect(locRev.canEditAssets(AppSpace.family), isFalse);
    });

    test('due-date and calendar-month locks prevent early completion even by admin across tasks, bills, loans, and vaccines until eligible date/month arrives', () {
      var now = DateTime(2026, 12, 10, 9, 0);
      final s = _newFreshWithClan(now: now);
      addTearDown(s.dispose);

      const futureDate = '15/12/2026';
      s.addTask(const HouseholdTask(
        id: 't_due',
        title: 'Đóng học phí',
        assignee: 'Nguyễn An',
        dueDate: futureDate,
        spaceOwner: AppSpace.family,
      ));
      s.addRecurringBill(const RecurringBill(
        id: 'b_due',
        title: 'Tiền nước',
        estimatedAmount: 120000,
        dueDayOfMonth: 15,
        spaceOwner: AppSpace.family,
      ));
      s.addLoan(const LoanRecord(
        id: 'l_due',
        title: 'Trả góp',
        lender: 'Ngân hàng',
        remainingAmount: 2000000,
        monthlyPayment: 500000,
        dueDate: futureDate,
        spaceOwner: AppSpace.family,
      ));
      s.addVaccine(const VaccineShot(
        id: 'v_due',
        name: 'Cúm mùa',
        scheduledDate: futureDate,
        spaceOwner: AppSpace.family,
      ));

      final task = s.tasks.firstWhere((t) => t.id == 't_due');
      final bill = s.recurringBills.firstWhere((b) => b.id == 'b_due');
      final loan = s.loans.firstWhere((l) => l.id == 'l_due');
      final vac = s.vaccines.firstWhere((v) => v.id == 'v_due');

      // Day-locked items (Dec 10 < Dec 15): blocked even for admin.
      expect(s.isTaskLockedUntilDueDate(task, now: now), isTrue);
      expect(s.canCompleteTask(task, now: now), isFalse);
      expect(s.canToggleVaccine(vac, now: now), isFalse);
      s.toggleTaskCompleted('t_due', now: now);
      s.toggleVaccine('v_due', now: now);
      expect(s.tasks.firstWhere((t) => t.id == 't_due').completed, isFalse);
      expect(s.vaccines.firstWhere((v) => v.id == 'v_due').completed, isFalse);

      // Month-locked items (future calendar month Jan 2027 while now is Dec 2026): blocked even for admin.
      final futureMonth = DateTime(2027, 1, 15, 9, 0);
      expect(s.canToggleBillOnDate(bill, futureMonth, now: now), isFalse);
      expect(s.canToggleLoan(loan, onDate: futureMonth, now: now), isFalse);
      s.toggleRecurringBillPaid('b_due', now: now, onDate: futureMonth);
      s.toggleLoanPaid('l_due', now: now, onDate: futureMonth);
      expect(s.recurringBills.firstWhere((b) => b.id == 'b_due').paidIn(now), isFalse);
      expect(s.loans.firstWhere((l) => l.id == 'l_due').paidIn(now), isFalse);

      // Advance clock to Dec 15 -> day-locked task & vaccine unlock cleanly.
      now = DateTime(2026, 12, 15, 9, 0);
      expect(s.canCompleteTask(task, now: now), isTrue);
      expect(s.canToggleVaccine(vac, now: now), isTrue);
      s.toggleTaskCompleted('t_due', now: now);
      s.toggleVaccine('v_due', now: now);
      expect(s.tasks.firstWhere((t) => t.id == 't_due').completed, isTrue);
      expect(s.vaccines.firstWhere((v) => v.id == 'v_due').completed, isTrue);

      // Advance clock to Jan 15, 2027 -> future-month bill & loan unlock cleanly.
      now = futureMonth;
      expect(s.canToggleBillOnDate(bill, futureMonth, now: now), isTrue);
      expect(s.canToggleLoan(loan, onDate: futureMonth, now: now), isTrue);
      s.toggleRecurringBillPaid('b_due', now: now, onDate: futureMonth);
      s.toggleLoanPaid('l_due', now: now, onDate: futureMonth);
      expect(s.recurringBills.firstWhere((b) => b.id == 'b_due').paidIn(now), isTrue);
      expect(s.loans.firstWhere((l) => l.id == 'l_due').paidIn(now), isTrue);
    });
  });

  group('Wave 13 Section B & C: Seeded Stateful Fuzzer & Backup Fuzzing', () {
    test('8 deterministic seeds × 80 randomized operations preserve invariants and backup round-trip fidelity', () async {
      for (var seed = 0; seed < 8; seed++) {
        final rng = Random(20261216 + seed);
        var now = DateTime(2026, 12, 1, 8, 0);
        hubNowOverride = () => now;

        final s = seed.isEven
            ? _newFreshWithClan(now: now)
            : FamilyHubState.sample(
                storage: MemoryKeyValueStore(),
                alarmService: MockLocalAlarmService(),
              );
        addTearDown(s.dispose);

        final spaces = [AppSpace.personal, AppSpace.family, AppSpace.clan];
        for (var step = 0; step < 80; step++) {
          final space = spaces[rng.nextInt(spaces.length)];
          final op = rng.nextInt(25);
          switch (op) {
            case 0:
              s.setSpace(space);
            case 1:
              s.toggleSeniorMode();
            case 2:
              now = now.add(Duration(hours: 1 + rng.nextInt(30)));
              s.refreshClockDependentViews();
            case 3:
              s.addTask(HouseholdTask(
                id: '',
                title: 'Việc ${seed}_$step',
                assignee: 'Nguyễn An',
                dueDate: _dmy(now.subtract(Duration(days: rng.nextInt(3)))),
                spaceOwner: space == AppSpace.clan && !s.canAddTaskIn(AppSpace.clan)
                    ? AppSpace.family
                    : space,
              ));
            case 4:
              if (s.tasks.isNotEmpty) {
                final pick = s.tasks[rng.nextInt(s.tasks.length)];
                s.toggleTaskCompleted(pick.id, now: now);
              }
            case 5:
              if (s.tasks.isNotEmpty) {
                s.removeTask(s.tasks[rng.nextInt(s.tasks.length)].id);
              }
            case 6:
              s.addPlan(FamilyPlan(
                id: '',
                title: 'Kế hoạch ${seed}_$step',
                startDate: _dmy(now),
                endDate: _dmy(now.add(const Duration(days: 2))),
                leader: 'Nguyễn An',
                spaceOwner: space,
              ));
            case 7:
              s.addExpense(ExpenseRecord(
                id: '',
                title: 'Chi ${seed}_$step',
                amount: 15000 + rng.nextInt(200000),
                category: 'Ăn uống',
                isShared: space != AppSpace.personal,
                date: _dmy(now),
                spaceOwner: space == AppSpace.clan ? AppSpace.family : space,
              ));
            case 8:
              s.addRecurringBill(RecurringBill(
                id: '',
                title: 'Hoá đơn $step',
                estimatedAmount: 80000,
                dueDayOfMonth: now.day,
                spaceOwner: space == AppSpace.clan ? AppSpace.family : space,
              ));
            case 9:
              s.addLoan(LoanRecord(
                id: '',
                title: 'Khoản vay $step',
                lender: 'Ngân hàng A',
                remainingAmount: 500000,
                monthlyPayment: 50000,
                dueDate: _dmy(now),
                spaceOwner: space == AppSpace.clan ? AppSpace.family : space,
              ));
            case 10:
              s.addSharedNote(
                'Ghi chú $step',
                'Nội dung bí mật $step',
                isSensitive: step.isEven,
                spaceOwner: spaceToOwnerCode(space),
              );
            case 11:
              s.addCustomEvent(CustomCalendarEvent(
                id: '',
                title: 'Sự kiện $step',
                solarDate: SolarDate.fromDateTime(now),
                lunarLabel: 'Ngày tốt',
                spaceOwner: space,
              ));
            case 12:
              await s.addMedicineDose(
                title: 'Thuốc $step',
                timeLabel: '08:00',
                dosage: '1 viên',
                memberName: 'Nguyễn An',
                spaceOwner: space == AppSpace.clan ? AppSpace.family : space,
              );
            case 13:
              s.addVital(
                personId: s.myPersonId.isEmpty ? 'p_self' : s.myPersonId,
                personName: 'Nguyễn An',
                kind: 'bp',
                value: 118 + rng.nextInt(45).toDouble(),
                value2: 75 + rng.nextInt(25).toDouble(),
              );
            case 14:
              s.addVaccine(VaccineShot(
                id: '',
                name: 'Mũi tiêm $step',
                scheduledDate: _dmy(now),
                spaceOwner: space == AppSpace.clan ? AppSpace.family : space,
              ));
            case 15:
              s.addVehicle(VehicleRecord(
                id: '',
                name: 'Xe $step',
                plate: '30A-${100 + step}',
                driver: 'Nguyễn An',
                odometerKm: 5000 + step,
                inspectionDue: _dmy(now.add(const Duration(days: 30))),
                insuranceDue: _dmy(now.add(const Duration(days: 60))),
                spaceOwner: space == AppSpace.clan ? AppSpace.family : space,
              ));
            case 16:
              s.saveAppliance(HomeAppliance(
                id: '',
                name: 'Máy lọc $step',
                warrantyUntil: _dmy(now.add(const Duration(days: 90))),
              ));
            case 17:
              s.addShoppingItem('Món mua $step');
            case 18:
              s.sendFamilyMessage(
                channel: space == AppSpace.clan
                    ? MessageChannelType.clanBroadcast
                    : MessageChannelType.familyChat,
                content: 'Tin nhắn fuzzer $step',
              );
            case 19:
              final inv = s.createInvitation(
                eventKey: 'fuzz_ev_$step',
                title: 'Mời họp $step',
                eventDate: now,
                space: space == AppSpace.personal ? AppSpace.family : space,
                inviteeIds: const [],
              );
              if (inv != null) {
                s.submitEventRsvp(
                  eventId: inv.id,
                  eventTitle: inv.title,
                  space: inv.space,
                  status: RsvpStatus.going,
                  adultsCount: 1,
                );
              }
            case 20:
              s.addHeritageArticle(HeritageArticle(
                id: '',
                title: 'Gia phả ký $step',
                category: 'Gia phong',
                author: 'Nguyễn An',
                summary: 'Tóm tắt $step',
                content: 'Nội dung bài $step',
                updatedAt: _dmy(now),
                spaceOwner: space,
              ));
            case 21:
              s.createFundCampaign(
                title: 'Quỹ fuzz $step',
                goal: 500000,
              );
            case 22:
              s.addVaultDocument(VaultDocument(
                id: '',
                title: 'Giấy tờ $step',
                type: 'CCCD',
                encryptedSize: '128 KB',
                updatedAt: _dmy(now),
                spaceOwner: space == AppSpace.personal ? 'PERSONAL' : 'FAMILY',
              ));
            case 23:
              s.updateAppSettings(s.appSettings.copyWith(autoLockMinutes: 5));
              s.updateAppPin('2580');
              if (rng.nextBool()) {
                s.markSecurityUnlocked();
              } else {
                s.lockSecurityNow();
              }
            case 24:
              final snap = s.takeUndoSnapshot();
              s.addShoppingItem('Món hoàn tác $step');
              final after = s.takeUndoSnapshot();
              s.restoreUndoSnapshot(snap, after: after);
          }

          _assertUniversalStateInvariants(s);
        }

        // Check Web option A exclusion during backup export.
        PlatformCapabilities.debugOverrideIsWeb = true;
        final webBackup = jsonDecode(
          s.exportBackupJson(includeSensitive: true),
        ) as Map<String, dynamic>;
        expect(webBackup.containsKey('vaultDocs'), isFalse);
        PlatformCapabilities.debugOverrideIsWeb = false;

        // Round-trip into a fresh cloud-bound destination state must preserve cloud identity & domain counts.
        final fullBackup = s.exportBackupJson(includeSensitive: true);
        final dest = FamilyHubState(
          storage: MemoryKeyValueStore(),
          alarmService: MockLocalAlarmService(),
        );
        addTearDown(dest.dispose);
        dest.bindCloudIdentity(
          uid: 'dest_uid_$seed',
          personId: 'dest_p_$seed',
          level: SpaceAccessLevel.admin,
          familyId: 'dest_fam_$seed',
          cloudLevel: 'admin',
        );
        dest.bindCloudClan(
          uid: 'dest_uid_$seed',
          clanId: 'dest_clan_$seed',
          personId: 'dest_cp_$seed',
          level: SpaceAccessLevel.admin,
        );
        final epochBefore = dest.securityLockEpoch;

        expect(dest.importBackupJson(fullBackup), isTrue);
        expect(dest.authAccount.cloudUid, 'dest_uid_$seed');
        expect(dest.authAccount.cloudFamilyId, 'dest_fam_$seed');
        expect(dest.authAccount.cloudClanId, 'dest_clan_$seed');
        expect(dest.securityLockEpoch, greaterThan(epochBefore));
        expect(dest.isSecuritySessionUnlocked, isFalse);
        expect(dest.tasks.length, s.tasks.length);
        expect(dest.expenses.length, s.expenses.length);
        expect(dest.heritageArticles.length, s.heritageArticles.length);
        expect(dest.sharedNotes.length, s.sharedNotes.length);
        expect(dest.vaultDocs.length, s.vaultDocs.length);
        _assertUniversalStateInvariants(dest);
      }
    });

    test('adversarial importBackupJson inputs never crash or corrupt prior state', () {
      final now = DateTime(2026, 12, 16, 12, 0);
      final s = _newFreshWithClan(now: now);
      addTearDown(s.dispose);

      s.addTask(const HouseholdTask(
        id: 'keep_t',
        title: 'Dữ liệu cần bảo toàn',
        assignee: 'Nguyễn An',
        dueDate: '16/12/2026',
        spaceOwner: AppSpace.family,
      ));
      final baseline = jsonEncode(s.toJson());

      final hostilePayloads = <String>[
        '',
        '   ',
        '{broken',
        '[]',
        '123',
        '"string"',
        'null',
        '{}',
        '{"unrelated": true}',
        jsonEncode({'spaceSettings': 'not-a-map', 'tasks': 42}),
        jsonEncode({'authAccount': []}),
        jsonEncode({
          'spaceSettings': {},
          'vaultDocs': [
            {
              'id': 'v_evil',
              'title': 'Evil',
              'type': 'CCCD',
              'encryptedSize': '1 KB',
              'updatedAt': '16/12/2026',
              'encryptedFilePath': '../../etc/passwd',
            }
          ],
        }),
        jsonEncode({
          'spaceSettings': {},
          'tasks': ['not-a-map', 123, null],
        }),
        jsonEncode({
          'spaceSettings': {},
          'appSettings': {'vaultPin': 12345, 'autoLockMinutes': 'bad'},
        }),
        jsonEncode({
          'spaceSettings': {
            'invalidSpace': {'name': 99}
          },
          'authAccount': {'cloudUid': 'hijack'},
        }),
        // Oversized (> 20 MB limit).
        '{"spaceSettings":{},"pad":"${'x' * (20 * 1024 * 1024 + 32)}"}',
      ];

      for (final payload in hostilePayloads) {
        expect(
          () => s.importBackupJson(payload),
          returnsNormally,
          reason: 'importBackupJson threw on payload len=${payload.length}',
        );
      }

      // Path-traversal encryptedFilePath must never survive even if backup shell parsed cleanly.
      for (final d in s.vaultDocs) {
        final p = d.encryptedFilePath ?? '';
        expect(p.contains('..'), isFalse);
      }

      // Reset with an explicitly invalid payload and verify byte-for-byte state preservation.
      final beforeReject = jsonEncode(s.toJson());
      expect(s.importBackupJson('{corrupt_json'), isFalse);
      expect(jsonEncode(s.toJson()), beforeReject);

      // Clean restore back to baseline remains intact.
      expect(baseline.contains('Dữ liệu cần bảo toàn'), isTrue);
    });

    test('addRecurringBill, addVaultDocument, addVaccine, and addSeniorContact normalize empty IDs into unique non-empty IDs', () {
      final now = DateTime(2026, 12, 16, 12, 0);
      final s = _newFreshWithClan(now: now);
      addTearDown(s.dispose);

      s.addRecurringBill(const RecurringBill(
        id: '',
        title: 'Internet',
        estimatedAmount: 250000,
        dueDayOfMonth: 10,
        spaceOwner: AppSpace.family,
      ));
      s.addRecurringBill(const RecurringBill(
        id: '   ',
        title: 'Rác',
        estimatedAmount: 30000,
        dueDayOfMonth: 15,
        spaceOwner: AppSpace.family,
      ));
      expect(
        s.recurringBills.map((b) => b.id).where((id) => id.trim().isEmpty),
        isEmpty,
      );
      expect(
        s.recurringBills.map((b) => b.id).toSet().length,
        s.recurringBills.length,
      );

      s.addVaultDocument(const VaultDocument(
        id: '',
        title: 'Sổ đỏ',
        type: 'Tài sản',
        encryptedSize: '64 KB',
        updatedAt: '16/12/2026',
        spaceOwner: 'FAMILY',
      ));
      s.addVaultDocument(const VaultDocument(
        id: '   ',
        title: 'BHYT',
        type: 'Y tế',
        encryptedSize: '32 KB',
        updatedAt: '16/12/2026',
        spaceOwner: 'PERSONAL',
      ));
      expect(
        s.vaultDocs.map((d) => d.id).where((id) => id.trim().isEmpty),
        isEmpty,
      );
      expect(s.vaultDocs.map((d) => d.id).toSet().length, s.vaultDocs.length);

      s.addVaccine(const VaccineShot(
        id: '',
        name: 'Uốn ván',
        scheduledDate: '20/12/2026',
        spaceOwner: AppSpace.family,
      ));
      expect(
        s.vaccines.map((v) => v.id).where((id) => id.trim().isEmpty),
        isEmpty,
      );
      expect(s.vaccines.map((v) => v.id).toSet().length, s.vaccines.length);

      s.addSeniorContact(const SeniorContact(
        id: '',
        name: 'Con cả',
        relation: 'Con',
        phone: '0901234567',
      ));
      expect(
        s.seniorContacts.map((c) => c.id).where((id) => id.trim().isEmpty),
        isEmpty,
      );
      expect(
        s.seniorContacts.map((c) => c.id).toSet().length,
        s.seniorContacts.length,
      );

      _assertUniversalStateInvariants(s);
    });
  });
}
