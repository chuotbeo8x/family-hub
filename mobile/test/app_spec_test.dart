import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/security/vault_crypto_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/utils/lunar_calendar.dart';
import 'package:family_hub/core/widgets/hub_date_time_picker.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:family_hub/main.dart';
import 'support/tap_back.dart';

void main() {
  group('Ho Ngoc Duc Lunar Calendar (Dart)', () {
    test('converts Tet Nguyen Dan 2024 accurately (2024-02-10 -> 1/1/2024)', () {
      final lunar = VietnameseLunarCalendar.solarToLunar(
        const SolarDate(day: 10, month: 2, year: 2024),
      );
      expect(lunar, const LunarDate(day: 1, month: 1, year: 2024, leap: false));
      expect(VietnameseLunarCalendar.getCanChiYear(2024), 'Giáp Thìn');
    });

    test('calculates 2026 Mid-Autumn death anniversary accurately (15/8 -> 25/9/2026)', () {
      final solar =
          VietnameseLunarCalendar.getDeathAnniversarySolar(15, 8, false, 2026);
      expect(solar, const SolarDate(day: 25, month: 9, year: 2026));
      expect(VietnameseLunarCalendar.getCanChiYear(2026), 'Bính Ngọ');
    });

    test('handles leap-month death anniversary safely in non-leap year without crashing', () {
      final solar =
          VietnameseLunarCalendar.getDeathAnniversarySolar(15, 4, true, 2026);
      expect(solar.year, 2026);
      expect(solar.month, greaterThanOrEqualTo(5));
    });
  });

  group('Real AES-256-CBC Vault Cryptography', () {
    test('encrypts and decrypts document bytes cleanly without data loss', () {
      final crypto = VaultCryptoService();
      final secretText = 'CCCD 030088001234 - Sổ Đỏ Căn hộ A12 (Bảo mật)';
      final plainBytes = Uint8List.fromList(utf8.encode(secretText));

      final encrypted = crypto.encryptBytes(plainBytes);
      expect(encrypted.cipherBytes, isNot(equals(plainBytes)));
      expect(encrypted.ivBase64, isNotEmpty);

      final decrypted = crypto.decryptBytes(
        encrypted.cipherBytes,
        encrypted.ivBase64,
      );
      expect(utf8.decode(decrypted), secretText);
    });
  });

  group('Genealogy Graph Review Focus & Full CRUD', () {
    test('rejects cyclic parent-child relationship with CYCLIC_RELATIONSHIP_ERROR', () {
      final g = GenealogyState.sample();
      final res = g.linkParentChild('m4', 'm1');
      expect(res.valid, isFalse);
      expect(res.error, 'CYCLIC_RELATIONSHIP_ERROR');
    });

    test('detects duplicate shadow profiles by name, branch, and birth year', () {
      final g = GenealogyState.sample();
      final dups = g.findPotentialDuplicates(
        name: 'Nguyễn Bá Thứ',
        branch: 'Chi 2 (Thứ)',
        birthYear: 1936,
      );
      expect(dups.length, 1);
      expect(dups.first.id, 'm3');
    });

    test('updates member details, switches Ego focus, and filters by search/branch', () {
      final g = GenealogyState.sample();
      final m8 = g.findMember('m8')!;
      final res = g.updateMember(m8.copyWith(biography: 'Giải Nhất Toán cấp Quận'));
      expect(res.valid, isTrue);
      expect(g.findMember('m8')?.biography, 'Giải Nhất Toán cấp Quận');

      g.setEgoMember('m4');
      expect(g.egoMember?.id, 'm4');

      final found = g.searchMembers(query: 'Cường', branch: 'Chi 1 (Trưởng)');
      expect(found.length, 1);
      expect(found.first.id, 'm4');
    });
  });

  group('Phase 1 Persistence, Space Isolation & Full CRUD', () {
    test('persists and restores all modules across app restarts via LocalKeyValueStore', () async {
      final store = MemoryKeyValueStore();
      final s1 = FamilyHubState.sample(storage: store);

      s1.addExpense(const ExpenseRecord(
        id: 'persisted_exp',
        title: 'Mua sách giáo khoa',
        amount: 320000,
        category: 'Học tập',
        isShared: true,
        date: 'Hôm nay',
      ));
      s1.addLoan(const LoanRecord(
        id: 'persisted_loan',
        title: 'Vay sửa nhà',
        lender: 'BIDV',
        originalAmount: 100000000,
        remainingAmount: 80000000,
        monthlyPayment: 5000000,
        dueDate: '10/12/2026',
      ));
      s1.addSharedNote('Ghi chú cá nhân bí mật', 'Nội dung riêng', spaceOwner: 'PERSONAL');
      await s1.addMedicineDose(
        title: 'Thuốc trưa',
        timeLabel: '12:30',
        dosage: '1 viên Vitamin C',
        memberName: 'Mẹ Hoa',
      );
      await Future<void>.delayed(Duration.zero);

      // Simulate fresh app restart
      final s2 = FamilyHubState(storage: store);
      await s2.loadFromStorage();

      expect(s2.expenses.any((e) => e.id == 'persisted_exp'), isTrue);
      expect(s2.loans.any((l) => l.id == 'persisted_loan'), isTrue);
      expect(s2.medicineDoses.any((m) => m.title == 'Thuốc trưa'), isTrue);

      // Verify space isolation on notes
      s2.setSpace(AppSpace.personal);
      expect(s2.visibleNotes.any((n) => n.title == 'Ghi chú cá nhân bí mật'), isTrue);
      expect(s2.visibleNotes.every((n) => n.spaceOwner == 'PERSONAL'), isTrue);

      s2.setSpace(AppSpace.family);
      expect(s2.visibleNotes.any((n) => n.title == 'Ghi chú cá nhân bí mật'), isFalse);
    });

    test('promotes only selected personal expense to family without leaking others', () {
      final state = FamilyHubState.sample();
      state.addExpense(const ExpenseRecord(
        id: 'priv_a',
        title: 'Chi tiêu cá nhân A',
        amount: 100000,
        category: 'Cá nhân',
        isShared: false,
        date: 'Hôm nay',
      ));
      state.addExpense(const ExpenseRecord(
        id: 'priv_b',
        title: 'Chi tiêu cá nhân B (bí mật)',
        amount: 200000,
        category: 'Cá nhân',
        isShared: false,
        date: 'Hôm nay',
      ));

      final promoted =
          state.promoteExpenseToFamily('priv_a', targetFamilyId: 'fam-100');
      expect(promoted, isTrue);

      final expA = state.expenses.firstWhere((e) => e.id == 'priv_a');
      final expB = state.expenses.firstWhere((e) => e.id == 'priv_b');
      expect(expA.isShared, isTrue);
      expect(expA.familyId, 'fam-100');
      expect(expB.isShared, isFalse);
      expect(expB.familyId, isNull);
    });

    test('parses Vietnamese quick-log expense accurately', () {
      final parsed =
          FamilyHubState.parseQuickExpense('mua sua cho con 250k quy chung');
      expect(parsed, isNotNull);
      expect(parsed!.amount, 250000);
      expect(parsed.isFamily, isTrue);
      expect(parsed.description, 'mua sua cho con');
    });

    test('keeps the daily alarm when a dose is taken; cancels it when deleted', () async {
      final alarmService = MockLocalAlarmService();
      final state = FamilyHubState.sample(alarmService: alarmService);
      await Future<void>.delayed(Duration.zero);

      final beforeAlarms = await alarmService.getActiveAlarms();
      expect(beforeAlarms.any((a) => a.id == 101), isTrue);

      await state.toggleMedicineTaken(101);
      final afterAlarms = await alarmService.getActiveAlarms();
      // Daily alarm: still needed tomorrow.
      expect(afterAlarms.any((a) => a.id == 101), isTrue);

      await state.removeMedicineDose(102);
      final afterDelete = await alarmService.getActiveAlarms();
      expect(afterDelete.any((a) => a.id == 102), isFalse);
    });
  });

  group('3-Tier Settings, Per-Space Modules, Unified Calendar & Backup', () {
    test('persists AppSettings, UserProfileSettings, and SpaceSettings across restarts', () async {
      final store = MemoryKeyValueStore();
      final s1 = FamilyHubState.sample(storage: store);

      s1.updateAppSettings(s1.appSettings.copyWith(
        themePreference: AppThemePreference.dark,
        textScale: 1.12,
        vaultPin: '5678',
      ));
      s1.updateUserProfile(s1.userProfile.copyWith(
        fullName: 'Nguyễn Minh Quân',
        emergencyContactPhone: '0999888777',
      ));
      s1.updateSpaceSettings(s1.spaceSettings(AppSpace.family).copyWith(
        name: 'Nhà Quân & Lan',
        monthlyBudget: 35000000,
      ));
      s1.addSpaceMember(
        AppSpace.family,
        const SpaceMember(
          id: 'mem_new',
          name: 'Bé Bơ',
          relation: 'Con gái',
          role: 'Thành viên',
        ),
      );
      await Future<void>.delayed(Duration.zero);

      final s2 = FamilyHubState(storage: store);
      await s2.loadFromStorage();

      expect(s2.appSettings.themePreference, AppThemePreference.dark);
      expect(s2.appSettings.textScale, 1.12);
      expect(s2.appSettings.vaultPin, '5678');
      expect(s2.userProfile.fullName, 'Nguyễn Minh Quân');
      expect(s2.userProfile.emergencyContactPhone, '0999888777');
      expect(s2.spaceSettings(AppSpace.family).name, 'Nhà Quân & Lan');
      expect(
        s2.spaceSettings(AppSpace.family).members.any((m) => m.id == 'mem_new'),
        isTrue,
      );
    });

    test('toggles optional modules independently per space', () {
      final state = FamilyHubState.sample();
      // Default: mealPlan is ON in family, OFF in personal & clan
      expect(state.isModuleEnabled(OptionalModule.mealPlan, AppSpace.family), isTrue);
      expect(state.isModuleEnabled(OptionalModule.mealPlan, AppSpace.personal), isFalse);
      expect(state.isModuleEnabled(OptionalModule.scholarship, AppSpace.clan), isTrue);

      // Turn OFF vehicles only in personal; family stays ON
      state.toggleModule(OptionalModule.vehicles, false, AppSpace.personal);
      expect(state.isModuleEnabled(OptionalModule.vehicles, AppSpace.personal), isFalse);
      expect(state.isModuleEnabled(OptionalModule.vehicles, AppSpace.family), isTrue);
    });

    test('aggregates module deadlines into UnifiedCalendarItem and filters by space', () {
      final state = FamilyHubState.sample();
      // Seed vaccine vac_3 is on 10/12/2026 (family)
      final dec10All = state.unifiedEventsForDate(DateTime(2026, 12, 10));
      expect(
        dec10All.any((e) =>
            e.sourceType == CalendarSourceType.health &&
            e.space == AppSpace.family),
        isTrue,
      );

      // Filtering by Clan must exclude Family vaccine
      final dec10Clan = state.unifiedEventsForDate(
        DateTime(2026, 12, 10),
        spaceFilter: AppSpace.clan,
      );
      expect(
        dec10Clan.any((e) => e.sourceType == CalendarSourceType.health),
        isFalse,
      );

      // Seed vehicle inspection on 16/12/2026 (family)
      final dec16Veh = state.unifiedEventsForDate(
        DateTime(2026, 12, 16),
        typeFilter: CalendarSourceType.vehicle,
      );
      expect(dec16Veh.length, 1);
      expect(dec16Veh.first.title, contains('Mazda 3'));
    });

    test('exports and imports JSON backup cleanly', () {
      final s1 = FamilyHubState.sample();
      s1.updateUserProfile(s1.userProfile.copyWith(fullName: 'Trần Văn Nam'));
      final backup = s1.exportBackupJson();

      final s2 = FamilyHubState();
      expect(s2.importBackupJson(backup), isTrue);
      expect(s2.userProfile.fullName, 'Trần Văn Nam');
      expect(s2.importBackupJson('not-valid-json'), isFalse);
    });
  });

  group('FamilyHubApp Widget & Spec Integration Tests', () {
    testWidgets(
        'renders 4-tab navigation, Week Calendar, Feature Grid Notebook, 3-Tier Settings, and Senior Mode',
        (WidgetTester tester) async {
      await tester.pumpWidget(FamilyHubApp(initialState: FamilyHubState.sample()));
      await tester.pumpAndSettle();

      // Tab 1: Hôm Nay shows icon-only all-spaces filter & Nhịp cầu yêu thương
      expect(find.byTooltip('Tất cả hôm nay'), findsOneWidget);
      expect(find.text('Tất cả hôm nay'), findsNothing);
      expect(find.textContaining('Giờ Hoàng đạo'), findsOneWidget);
      expect(find.text('Hôm nay'), findsOneWidget);
      expect(find.text('Lịch'), findsOneWidget);
      expect(find.text('Sổ tay'), findsOneWidget);
      expect(find.text('Gia đình'), findsWidgets);

      // Tab 2: Lịch defaults to Week View with icon-only All Space filter
      await tester.tap(find.text('Lịch'));
      await tester.pumpAndSettle();
      expect(find.text('Tuần'), findsOneWidget);
      expect(find.text('Tháng'), findsOneWidget);
      expect(find.byTooltip('Tất cả không gian'), findsOneWidget);

      // Tab 3: Sổ Tay opens as 2-Tier Functional Group Grid WITHOUT redundant Tuỳ chỉnh button
      await tester.tap(find.text('Sổ tay'));
      await tester.pumpAndSettle();
      expect(find.text('Sổ tay gia đình'), findsOneWidget);
      expect(find.text('Tài chính'), findsOneWidget);
      expect(find.text('Công việc & kế hoạch'), findsOneWidget);
      expect(find.text('Nếp nhà & ghi chép'), findsOneWidget);
      expect(find.text('Tuỳ chỉnh'), findsNothing);

      // AppBar eye icon toggles Privacy Mode (NOT Senior Mode!)
      // No banner any more: the eye button itself shows the state.
      await tester.tap(find.byTooltip('Ẩn số tiền và số điện thoại'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Tắt chế độ riêng tư'), findsOneWidget);
      expect(find.textContaining('Chế độ Riêng tư đang bật'), findsNothing);
      await tester.tap(find.byTooltip('Tắt chế độ riêng tư'));
      await tester.pumpAndSettle();
      expect(
          find.byTooltip('Ẩn số tiền và số điện thoại'), findsOneWidget);

      // Open 3-Tier Settings from AppBar & switch to Senior Mode from Settings -> Ứng dụng
      await tester.tap(find.byTooltip('Cài đặt'));
      await tester.pumpAndSettle();
      expect(find.text('Ứng dụng'), findsOneWidget);
      expect(find.text('Cá nhân'), findsOneWidget);
      expect(find.text('Không gian'), findsOneWidget);

      // Let the earlier SnackBar disappear so it does not cover the switch.
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Chế độ Người cao tuổi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chế độ Người cao tuổi'));
      await tester.pumpAndSettle();

      // Settings auto-closes into Senior Mode
      expect(find.text('BÁO ĐỘNG KHẨN CẤP (SOS)'), findsOneWidget);
      expect(find.text('Về giao diện thường'), findsOneWidget);
    });

    testWidgets(
        'opens spacious full-screen form page instead of AlertDialog when adding a calendar event',
        (WidgetTester tester) async {
      await tester.pumpWidget(FamilyHubApp(initialState: FamilyHubState.sample()));
      await tester.pumpAndSettle();

      // Go to Tab 2 (Lịch)
      await tester.tap(find.text('Lịch'));
      await tester.pumpAndSettle();

      // Tap "Thêm sự kiện" FAB
      await tester.tap(find.text('Thêm sự kiện'));
      await tester.pumpAndSettle();

      // Must NOT open a cramped AlertDialog — must open a full-screen Scaffold form
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Thêm sự kiện'), findsOneWidget);
      expect(find.text('Lưu'), findsWidgets);

      // Enter an event title and save
      await tester.enterText(find.byType(TextField).first, 'Họp mặt cuối tuần');
      await tester.tap(find.text('Lưu').first);
      await tester.pumpAndSettle();

      // Returned to CalendarScreen (form closed) and event is visible in Day & Week Summary
      expect(find.text('Tên sự kiện'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Họp mặt cuối tuần').first,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Họp mặt cuối tuần'), findsWidgets);
    });

    test('persists HouseholdTask, FamilyPlan, and HeritageArticle and syncs tasks/plans to Calendar', () async {
      final store = MemoryKeyValueStore();
      final s1 = FamilyHubState.sample(storage: store);
      await s1.loadFromStorage();

      s1.addTask(const HouseholdTask(
        id: 'task_test_1',
        title: 'Vệ sinh điều hòa phòng ngủ',
        assignee: 'Nguyễn Hùng',
        assigneeIds: ['fm1'],
        dueDate: '22/12/2026',
        recurrence: 'Một lần',
        spaceOwner: AppSpace.family,
      ));
      s1.addPlan(const FamilyPlan(
        id: 'plan_test_1',
        title: 'Sửa lại tủ bếp cuối năm',
        startDate: '24/12/2026',
        endDate: '28/12/2026',
        leader: 'Trần Thị Mai',
        leaderId: 'fm2',
        budgetVnd: 15000000,
        spaceOwner: AppSpace.family,
        steps: [
          PlanStep(id: 'st_1', title: 'Đo đạc kích thước', done: true),
          PlanStep(id: 'st_2', title: 'Chọn gỗ chống ẩm', done: false),
        ],
      ));
      s1.addHeritageArticle(const HeritageArticle(
        id: 'her_test_1',
        title: 'Văn khấn Giao Thừa ngoài trời',
        category: 'Văn cúng',
        author: 'Bác Cả',
        summary: 'Bài khấn đêm 30 Tết',
        content: 'Nam mô A Di Đà Phật...',
        updatedAt: '26/11/2026',
        spaceOwner: AppSpace.clan,
      ));

      // Calendar aggregation checks
      final dec22 = s1.unifiedEventsForDate(
        DateTime(2026, 12, 22),
        typeFilter: CalendarSourceType.task,
      );
      expect(dec22.any((e) => e.title == 'Vệ sinh điều hòa phòng ngủ'), isTrue);

      final dec24 = s1.unifiedEventsForDate(
        DateTime(2026, 12, 24),
        typeFilter: CalendarSourceType.plan,
      );
      expect(dec24.any((e) => e.title.contains('Sửa lại tủ bếp cuối năm')), isTrue);

      // Restore into fresh instance
      final s2 = FamilyHubState(storage: store);
      await s2.loadFromStorage();
      expect(s2.tasks.any((t) => t.id == 'task_test_1'), isTrue);
      expect(s2.plans.any((p) => p.id == 'plan_test_1' && p.completedSteps == 1), isTrue);
      expect(
        s2.heritageArticlesForSpace(AppSpace.clan).any((a) => a.id == 'her_test_1'),
        isTrue,
      );
    });

    test('enforces SpaceAccessLevel permissions, last-admin protection, dynamic member resolution, and sensitive note persistence', () async {
      final store = MemoryKeyValueStore();
      final state = FamilyHubState.sample(storage: store);
      await state.loadFromStorage();

      // Default Family has 2 admins (fm1, fm2). Demote fm2 -> succeeds.
      final fm2 = state.spaceSettings(AppSpace.family).members.firstWhere((m) => m.id == 'fm2');
      expect(
        state.updateSpaceMember(AppSpace.family, fm2.copyWith(accessLevel: SpaceAccessLevel.member)),
        isTrue,
      );

      // Now fm1 is the ONLY admin -> cannot demote or remove fm1 (Last-Admin Protection!)
      final fm1 = state.spaceSettings(AppSpace.family).members.firstWhere((m) => m.id == 'fm1');
      expect(state.canRemoveSpaceMember(AppSpace.family, 'fm1'), isFalse);
      expect(state.removeSpaceMember(AppSpace.family, 'fm1'), isFalse);
      expect(
        state.updateSpaceMember(AppSpace.family, fm1.copyWith(accessLevel: SpaceAccessLevel.member)),
        isFalse,
      );

      // Dynamic member resolution when renaming a SpaceMember
      expect(
        state.updateSpaceMember(AppSpace.family, fm1.copyWith(name: 'Nguyễn Văn Hùng')),
        isTrue,
      );
      final task1 = state.tasks.firstWhere((t) => t.id == 'task_1');
      expect(state.resolveMemberNames(task1.assigneeIds, task1.assignee), 'Nguyễn Văn Hùng');

      // Role preview permission matrix (fm3 = member, fm4 = viewer)
      state.setActingMember('fm3');
      expect(state.currentAccessLevel(AppSpace.family), SpaceAccessLevel.member);
      expect(state.canManageSpace(AppSpace.family), isFalse);
      expect(state.canEditFinance(AppSpace.family), isFalse);
      expect(state.canAccessSharedVault(AppSpace.family), isFalse);
      expect(state.canDeleteRecords(AppSpace.family), isFalse);
      expect(state.isTaskAssignedToActingMember(task1), isFalse);

      // Reset to main account (admin)
      state.setActingMember(null);
      expect(state.canManageSpace(AppSpace.family), isTrue);
      expect(state.canEditFinance(AppSpace.family), isTrue);
      expect(state.canAccessSharedVault(AppSpace.family), isTrue);
      expect(state.isTaskAssignedToActingMember(task1), isTrue);

      // Sensitive Note persistence round-trip
      state.addSharedNote(
        'Mã két sắt phòng ngủ',
        '886622',
        spaceOwner: 'FAMILY',
        isSensitive: true,
      );
      final restored = FamilyHubState(storage: store);
      await restored.loadFromStorage();
      final savedNote = restored.visibleNotes.firstWhere((n) => n.title == 'Mã két sắt phòng ngủ');
      expect(savedNote.isSensitive, isTrue);
    });

    testWidgets(
        'opens Nếp Nhà reader from 2-tier Sổ Tay; delete offers Hoàn tác',
        (WidgetTester tester) async {
      final state = FamilyHubState.sample();
      await tester.pumpWidget(FamilyHubApp(initialState: state));
      await tester.pumpAndSettle();

      // Switch to Sổ Tay tab
      await tester.tap(find.text('Sổ tay'));
      await tester.pumpAndSettle();

      // Bring Nếp nhà & ghi chép card into viewport and open it
      await tester.ensureVisible(find.text('Nếp nhà & ghi chép'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nếp nhà & ghi chép'));
      await tester.pumpAndSettle();

      // Shows 2-tier sub-tabs (Nếp Nhà + Ghi chú nhanh) and article title
      expect(find.text('Nếp nhà'), findsWidgets);
      expect(find.text('Ghi chú nhanh'), findsOneWidget);
      expect(find.text('Văn khấn Rằm & Mùng 1 hằng tháng tại gia'), findsOneWidget);

      // Tap article to open full-screen book reader
      await tester.tap(find.text('Văn khấn Rằm & Mùng 1 hằng tháng tại gia'));
      await tester.pumpAndSettle();
      expect(find.text('A+'), findsOneWidget);

      // Delete removes the article at once and offers "Hoàn tác"
      // (no "are you sure?" dialog); Hoàn tác brings it back.
      final before = state.heritageArticles.length;
      await tester.scrollUntilVisible(find.text('Xoá bài viết này'), 300,
          scrollable: find
              .descendant(
                  of: find.byType(ListView).first,
                  matching: find.byType(Scrollable))
              .first);
      await tester.ensureVisible(find.text('Xoá bài viết này'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xoá bài viết này'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(state.heritageArticles.length, before - 1);
      expect(find.text('Đã xoá bài viết.'), findsOneWidget);

      await tester.tap(find.text('Hoàn tác'));
      await tester.pumpAndSettle();
      expect(state.heritageArticles.length, before);
    });

    testWidgets(
        'masks sensitive notes in list and requires Method A App PIN verification before revealing content',
        (WidgetTester tester) async {
      final state = FamilyHubState.sample();
      state.updateAppPin('1234');
      await tester.pumpWidget(FamilyHubApp(initialState: state));
      await tester.pumpAndSettle();

      // Go to Sổ Tay -> Nếp nhà & ghi chép -> Ghi chú nhanh
      await tester.tap(find.text('Sổ tay'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Nếp nhà & ghi chép'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nếp nhà & ghi chép'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ghi chú nhanh'));
      await tester.pumpAndSettle();

      // Sensitive seed note is masked and secret password is NOT exposed in list
      expect(find.text('Mật Khẩu Wifi & Khoá Cửa Thông Minh'), findsOneWidget);
      expect(find.text('Nhạy cảm'), findsOneWidget);
      expect(find.text('•••••••• • Chạm để mở'), findsOneWidget);
      expect(find.textContaining('HungMai2026@'), findsNothing);

      // Tap sensitive note -> prompts Method A App PIN dialog (biometrics unsupported in test)
      await tester.tap(find.text('Mật Khẩu Wifi & Khoá Cửa Thông Minh'));
      await tester.pumpAndSettle();
      expect(find.text('Mở ghi chú nhạy cảm'), findsOneWidget);

      // Enter App PIN 1234 and confirm -> reveals actual note content & unlocks security session
      await tester.enterText(find.byType(TextField).last, '1234');
      await tester.tap(find.text('Xác nhận'));
      await tester.pumpAndSettle();
      expect(find.text('Đã mở khoá'), findsOneWidget);
      expect(find.textContaining('HungMai2026@'), findsOneWidget);
      expect(state.isSecuritySessionUnlocked, isTrue);
    });
  });

  group('v9 Upgrades: Vietnamese Utils, Solar Terms, Task Recurrence, Method A Security, CareEngine, Burial & Privacy', () {
    test('normalizes Vietnamese accents, parses Google Maps coords, masks money/phone, and computes Haversine distance', () {
      expect(normalizeVietnamese('Đặng Thị Hồng Ngọc'), 'dang thi hong ngoc');
      expect(matchesVietnameseQuery('Nguyễn Bá Thứ', 'nguyen ba thu'), isTrue);
      expect(matchesVietnameseQuery('Hải Dương', 'hai duong'), isTrue);
      expect(matchesVietnameseQuery('Hà Nội', 'da nang'), isFalse);

      expect(maskMoneyText('12,500,000 đ', true), '•••••••• đ');
      expect(maskPhoneText('0987654321', true), '0987 ••• 21');

      final c1 = parseGoogleMapsCoords(
          'https://www.google.com/maps/@20.937312,106.314567,17z');
      expect(c1, isNotNull);
      expect(c1!.lat, closeTo(20.937312, 0.0001));
      expect(c1.lng, closeTo(106.314567, 0.0001));

      final c2 = parseGoogleMapsCoords('https://maps.google.com/?q=21.0285,105.8542');
      expect(c2, isNotNull);
      expect(c2!.lat, closeTo(21.0285, 0.0001));

      final c3 = parseGoogleMapsCoords('10.7769, 106.7009');
      expect(c3, isNotNull);
      expect(c3!.lng, closeTo(106.7009, 0.0001));

      final hn = VietnamLocationCatalog.findByText('Hà Nội')!;
      final hd = VietnamLocationCatalog.findByText('Hải Dương')!;
      expect(hd.name, 'Hải Phòng');
      final km = VietnamLocationCatalog.haversineKm(hn.lat, hn.lng, hd.lat, hd.lng);
      expect(km, greaterThan(70));
      expect(km, lessThan(110));
    });

    test('computes astronomical 24 Tiết Khí (Thanh Minh) and Vietnamese cultural holiday markers', () {
      // Thanh Minh starts around April 4–5 every year
      final aprilStarts = <String>[];
      for (var d = 1; d <= 10; d++) {
        final s = VietnameseLunarCalendar.getSolarTermStartOnDate(
          SolarDate(day: d, month: 4, year: 2026),
        );
        if (s != null) aprilStarts.add(s);
      }
      expect(aprilStarts, contains('Thanh Minh'));

      // Women's Day (8/3) & Vietnamese Women's Day (20/10)
      final mar8 = VietnameseLunarCalendar.getCulturalMarkersForDate(DateTime(2026, 3, 8));
      expect(mar8.any((m) => m.title.contains('8/3')), isTrue);
      final oct20 = VietnameseLunarCalendar.getCulturalMarkersForDate(DateTime(2026, 10, 20));
      expect(oct20.any((m) => m.title.contains('20/10')), isTrue);

      // Mid-Autumn Festival 15/8/2026 Lunar -> 25/9/2026 Solar
      final midAutumn = VietnameseLunarCalendar.getCulturalMarkersForDate(DateTime(2026, 9, 25));
      expect(midAutumn.any((m) => m.title.contains('Trung Thu')), isTrue);

      // Regular Full Moon (15/6/2026 Lunar) emits fullOrNewMoon marker
      final regularFullMoonSolar =
          VietnameseLunarCalendar.getDeathAnniversarySolar(15, 6, false, 2026);
      final regularFullMoon = VietnameseLunarCalendar.getCulturalMarkersForDate(
          regularFullMoonSolar.toDateTime());
      expect(
        regularFullMoon.any((m) => m.kind == CulturalMarkerKind.fullOrNewMoon),
        isTrue,
      );

      // Vu Lan 15/7/2026 Lunar
      final vuLanSolar = VietnameseLunarCalendar.getDeathAnniversarySolar(15, 7, false, 2026);
      final vuLan = VietnameseLunarCalendar.getCulturalMarkersForDate(vuLanSolar.toDateTime());
      expect(vuLan.any((m) => m.title.contains('Vu Lan')), isTrue);
    });

    test('supports Weekday (T2-CN) and Hourly task recurrence with automatic per-period reset', () {
      final weekdayTask = HouseholdTask(
        id: 'tw_1',
        title: 'Đổ rác đầu ngõ',
        assignee: 'Nguyễn Hùng',
        dueDate: '23/11/2026',
        dueTime: '19:30',
        recurrence: 'Theo thứ',
        repeatWeekdays: const [DateTime.monday, DateTime.wednesday, DateTime.friday],
        completed: true,
        lastCompletedAt: DateTime(2026, 11, 23, 19, 45).toIso8601String(),
      );
      expect(weekdayTask.scheduleSummary, 'T2, T4, T6 • 19:30');
      expect(weekdayTask.occursOnDate(DateTime(2026, 11, 23), DateTime(2026, 11, 23)), isTrue); // Mon
      expect(weekdayTask.occursOnDate(DateTime(2026, 11, 24), DateTime(2026, 11, 23)), isFalse); // Tue
      expect(weekdayTask.occursOnDate(DateTime(2026, 11, 25), DateTime(2026, 11, 23)), isTrue); // Wed
      expect(weekdayTask.isCompletedAt(DateTime(2026, 11, 23, 21, 0)), isTrue);
      expect(weekdayTask.isCompletedAt(DateTime(2026, 11, 25, 8, 0)), isFalse);

      final hourlyTask = HouseholdTask(
        id: 'th_1',
        title: 'Uống nước & đứng dậy vận động',
        assignee: 'Nguyễn Hùng',
        dueDate: '23/11/2026',
        recurrence: 'Theo giờ',
        repeatIntervalHours: 2,
        activeStartHour: 8,
        activeEndHour: 20,
        completed: true,
        lastCompletedAt: DateTime(2026, 11, 23, 10, 0).toIso8601String(),
      );
      expect(hourlyTask.scheduleSummary, 'Mỗi 2h (08h–20h)');
      expect(hourlyTask.isCompletedAt(DateTime(2026, 11, 23, 11, 30)), isTrue);
      expect(hourlyTask.isCompletedAt(DateTime(2026, 11, 23, 12, 10)), isFalse);
    });

    test('hashes App PIN with PBKDF2 and enforces Method A session auto-lock', () {
      final crypto = VaultCryptoService();
      final hashed = crypto.hashPin('2468');
      expect(hashed, startsWith('pbkdf2:'));
      expect(crypto.verifyPin('2468', hashed), isTrue);
      expect(crypto.verifyPin('9999', hashed), isFalse);

      final state = FamilyHubState.sample();
      expect(state.isSecuritySessionUnlocked, isFalse);
      state.updateAppPin('2468');
      expect(state.verifyAppPin('2468'), isTrue);
      expect(state.verifyAppPin('1234'), isFalse);
      expect(state.appSettings.vaultPinInitialized, isTrue);

      state.markSecurityUnlocked();
      expect(state.isSecuritySessionUnlocked, isTrue);
      state.lockSecurityNow();
      expect(state.isSecuritySessionUnlocked, isFalse);
    });

    test('CareEngine auto-ranks by weather, GPS distance, snooze, mute, and contact status', () {
      final state = FamilyHubState.sample();
      // User is in Hà Nội, relatives in Hải Dương (~58km) get severe weather boost
      state.setUserLocationForTest(21.0285, 105.8542);
      state.setProvinceWeatherForTest(
        'Hải Dương',
        WeatherSnapshot(
          tempC: 12.0,
          weatherCode: 95,
          fetchedAt: DateTime.now(),
        ),
      );

      final suggestions = state.computeCareSuggestions();
      expect(suggestions, isNotEmpty);
      final top = suggestions.first;
      expect(top.contextTag, 'Thời tiết');
      expect(top.distanceKm, isNotNull);
      expect(top.distanceKm!, greaterThan(30));
      expect(
        suggestions.any((c) =>
            c.personName.contains('Hoa') &&
            c.contextTag == 'Thời tiết' &&
            (c.distanceKm ?? 0) > 30),
        isTrue,
      );

      // Snooze hides person temporarily; unmuteAll restores them
      state.snoozeCarePerson(top.personId, days: 3);
      expect(
        state.computeCareSuggestions().any((c) => c.personId == top.personId),
        isFalse,
      );
      state.unmuteAllCarePeople();
      expect(
        state.computeCareSuggestions().any((c) => c.personId == top.personId),
        isTrue,
      );

      // Mute hides person permanently until restored
      state.muteCarePerson(top.personId);
      expect(
        state.computeCareSuggestions().any((c) => c.personId == top.personId),
        isFalse,
      );
    });

    test('persists ClanMember burial GPS/place and applies Privacy Mode masking', () async {
      final store = MemoryKeyValueStore();
      final s1 = FamilyHubState.sample(storage: store);
      final m1 = s1.genealogy.findMember('m1')!;
      expect(m1.hasBurialCoords, isTrue);
      expect(m1.burialMapsUrl, contains('google.com/maps'));

      s1.genealogy.updateMember(m1.copyWith(
        burialPlace: 'Nghĩa trang Đồi Thông, Hải Dương',
        burialLat: 20.9501,
        burialLng: 106.3202,
      ));
      s1.togglePrivacyMode(true);
      expect(s1.maskMoney('5,000,000 đ'), '•••••••• đ');
      expect(s1.maskPhone('0987654321'), '0987 ••• 21');
      s1.togglePrivacyMode(false);
      expect(s1.maskMoney('5,000,000 đ'), '5,000,000 đ');

      await Future<void>.delayed(Duration.zero);
      final s2 = FamilyHubState(storage: store);
      await s2.loadFromStorage();
      final restoredM1 = s2.genealogy.findMember('m1')!;
      expect(restoredM1.burialPlace, 'Nghĩa trang Đồi Thông, Hải Dương');
      expect(restoredM1.burialLat, closeTo(20.9501, 0.0001));
    });

    test('memoizes CareEngine and unifiedEventsForDate by stateRevision and invalidates on mutation', () {
      final state = FamilyHubState.sample();
      final today = DateTime.now();
      final rev0 = state.stateRevision;

      final ev1 = state.unifiedEventsForDate(today);
      final ev2 = state.unifiedEventsForDate(today);
      expect(identical(ev1, ev2), isTrue);

      final care1 = state.computeCareSuggestions();
      final care2 = state.computeCareSuggestions();
      expect(identical(care1, care2), isTrue);

      // Switching tabs should NOT invalidate data caches
      state.setTabIndex(1);
      expect(state.stateRevision, rev0);
      expect(identical(ev1, state.unifiedEventsForDate(today)), isTrue);

      // Data mutation bumps stateRevision and invalidates caches
      state.addTask(HouseholdTask(
        id: 't_cache_test',
        title: 'Kiểm tra cache v10',
        assignee: 'An',
        dueDate:
            '${today.day.toString().padLeft(2, '0')}/${today.month.toString().padLeft(2, '0')}/${today.year}',
        dueTime: '10:00',
        spaceOwner: AppSpace.family,
      ));
      expect(state.stateRevision, greaterThan(rev0));
      final ev3 = state.unifiedEventsForDate(today);
      expect(identical(ev1, ev3), isFalse);
      expect(ev3.any((e) => e.title == 'Kiểm tra cache v10'), isTrue);

      // Undo helpers for snooze & mute restore the person immediately
      final firstCare = state.computeCareSuggestions().first;
      state.snoozeCarePerson(firstCare.personId);
      expect(
        state.computeCareSuggestions().any((c) => c.personId == firstCare.personId),
        isFalse,
      );
      state.unsnoozeCarePerson(firstCare.personId);
      expect(
        state.computeCareSuggestions().any((c) => c.personId == firstCare.personId),
        isTrue,
      );

      state.muteCarePerson(firstCare.personId);
      expect(
        state.computeCareSuggestions().any((c) => c.personId == firstCare.personId),
        isFalse,
      );
      state.unmuteCarePerson(firstCare.personId);
      expect(
        state.computeCareSuggestions().any((c) => c.personId == firstCare.personId),
        isTrue,
      );
    });

    testWidgets('renders all 4 tabs cleanly in Dark Mode with dynamic space accent', (tester) async {
      final state = FamilyHubState.sample();
      state.updateAppSettings(
        state.appSettings.copyWith(themePreference: AppThemePreference.dark),
      );

      await tester.pumpWidget(FamilyHubApp(initialState: state));
      await tester.pumpAndSettle();

      // Tab 1: Today
      expect(find.textContaining('Giờ Hoàng đạo'), findsOneWidget);

      // Tab 2: Calendar
      await tester.tap(find.text('Lịch'));
      await tester.pumpAndSettle();
      expect(find.text('Tuần'), findsOneWidget);

      // Tab 3: Notebook
      await tester.tap(find.text('Sổ tay'));
      await tester.pumpAndSettle();
      expect(find.text('Sổ tay gia đình'), findsOneWidget);

      // Tab 4: Space Hub (Family -> Clan Genealogy)
      await tester.tap(find.text('Gia đình').last);
      await tester.pumpAndSettle();
      state.setSpace(AppSpace.clan);
      await tester.pumpAndSettle();
      expect(find.text('Cây phụ hệ'), findsOneWidget);
      expect(find.text('Mạng lưới 360°'), findsOneWidget);
    });
  });

  group('v11 Member Lifecycle, Identity, Onboarding, Invites, Merge & Multi-Space', () {
    test('RelativeKinshipResolver computes perspective-aware Vietnamese relations', () {
      final state = FamilyHubState.sample();
      // From Nguyễn Hùng (m5)
      expect(state.relativeRelationFor('m5'), 'Bản thân');
      expect(state.relativeRelationFor('m6'), 'Vợ');
      expect(state.relativeRelationFor('m8'), contains('Con'));
      expect(state.relativeRelationFor('m3'), 'Bố');

      // Switch acting member to Trần Thị Mai (fm2 -> m6)
      state.setActingMember('fm2');
      expect(state.relativeRelationFor('m6'), 'Bản thân');
      expect(state.relativeRelationFor('m5'), 'Chồng');
      expect(state.relativeRelationFor('m3'), 'Bố chồng');

      // Switch acting member to Nguyễn Minh An (fm3 -> m8)
      state.setActingMember('fm3');
      expect(state.relativeRelationFor('m8'), 'Bản thân');
      expect(state.relativeRelationFor('m5'), 'Bố');
      expect(state.relativeRelationFor('m6'), 'Mẹ');
    });

    test('Unified PersonRegistry syncs edits across Family, Clan, Genealogy and respects sharePhoneWithClan', () {
      final state = FamilyHubState.sample();
      // Verify seed bug fix: linkedGenealogyMemberId points to m5 and Mai phone matches
      expect(state.userProfile.linkedGenealogyMemberId, 'm5');
      expect(state.genealogy.findMember('m6')?.phone, '0988222333');

      // Disable sharing phone with Clan, then update Hùng's profile
      state.updateUserProfile(
        state.userProfile.copyWith(
          fullName: 'Nguyễn Khắc Hùng',
          phone: '0911222333',
          sharePhoneWithClan: false,
        ),
      );
      expect(
        state.spaceSettings(AppSpace.family).members.firstWhere((m) => m.id == 'fm1').name,
        'Nguyễn Khắc Hùng',
      );
      expect(
        state.spaceSettings(AppSpace.family).members.firstWhere((m) => m.id == 'fm1').phone,
        '0911222333',
      );
      // Clan & Genealogy name syncs, but phone stays private when sharePhoneWithClan == false
      expect(state.genealogy.findMember('m5')?.name, 'Nguyễn Khắc Hùng');
      expect(state.genealogy.findMember('m5')?.phone, isNot('0911222333'));
    });

    test('First-run onboarding, real workspace creation, and Firebase user sync', () async {
      final storage = MemoryKeyValueStore();
      final state = FamilyHubState(storage: storage);
      await state.loadFromStorage(enableFirstRunOnboarding: true);
      expect(state.needsOnboarding, isTrue);

      state.completeOnboardingCreateNew(
        fullName: 'Lê Minh Quân',
        nickname: 'Quân',
        gender: PersonGender.male,
        birthDate: '12/05/1991',
        phone: '0912000111',
        province: 'Đà Nẵng',
        familyName: 'Tổ ấm Quân – Linh',
        clanName: 'Dòng họ Lê',
        quickRelatives: const [
          (
            name: 'Phạm Thùy Linh',
            relation: 'Vợ',
            gender: PersonGender.female,
            phone: '0912000222',
          ),
          (
            name: 'Lê Gia Huy',
            relation: 'Con trai',
            gender: PersonGender.male,
            phone: '',
          ),
        ],
      );

      expect(state.needsOnboarding, isFalse);
      expect(state.isExploreMode, isFalse);
      expect(state.expenses, isEmpty);
      expect(state.tasks, isEmpty);
      expect(state.spaceSettings(AppSpace.family).name, 'Tổ ấm Quân – Linh');
      expect(state.spaceSettings(AppSpace.family).members.length, 3);
      expect(state.genealogy.members.length, 3);

      // Sync from Firebase AuthUser -> updates email/provider while keeping profile name
      state.syncFromFirebaseUser(const AuthUser(
        uid: 'fb_quan_1',
        email: 'quan@example.com',
        displayName: 'Quan Firebase',
        providers: ['google.com'],
        emailVerified: true,
      ));
      expect(state.authAccount.provider, AuthProviderType.google);
      expect(state.authAccount.isVerified, isTrue);
      expect(state.authAccount.isCloudAuthenticated, isTrue);
      expect(state.authAccount.displayName, 'Lê Minh Quân');
      expect(state.authAccount.email, 'quan@example.com');
      expect(state.userProfile.email, 'quan@example.com');

      state.unbindCloudIdentity();
      expect(state.authAccount.cloudUid, isNull);
      expect(state.spaceSettings(AppSpace.family).members.length, 3);
    });

    test('Direct 1-1 invite, Senior Companion QR pairing, Group verified-phone auto-claim & Admin claim approval', () {
      final state = FamilyHubState.sample();

      // 1. Direct 1-1 Invite for Trần Thị Mai (m6)
      final directInv = state.createSpaceInvite(
        space: AppSpace.family,
        targetPersonId: 'm6',
        targetPersonName: 'Trần Thị Mai',
      )!;
      expect(directInv.code.startsWith('FH-'), isTrue);
      expect(state.personForId('m6')?.lifecycleStatus, PersonLifecycleStatus.invited);

      final directRes = state.redeemInviteCode(
        code: directInv.code,
        requesterName: 'Trần Thị Mai',
        requesterPhone: '0988222333',
      );
      expect(directRes.success, isTrue);
      expect(directRes.linkedPersonId, 'm6');
      expect(state.personForId('m6')?.lifecycleStatus, PersonLifecycleStatus.claimed);

      // 2. Senior Companion QR Pairing for Bà Hoa (p_hoa)
      final seniorInv = state.createSpaceInvite(
        space: AppSpace.family,
        targetPersonId: 'p_hoa',
        targetPersonName: 'Bà Nguyễn Thị Hoa',
        isSeniorPairing: true,
      )!;
      expect(seniorInv.code.startsWith('SR-'), isTrue);
      final seniorRes = state.redeemInviteCode(
        code: seniorInv.code,
        requesterName: 'Bà Hoa',
      );
      expect(seniorRes.success, isTrue);
      expect(seniorRes.enteredSeniorMode, isTrue);
      expect(state.isSeniorMode, isTrue);
      expect(state.authAccount.provider, AuthProviderType.seniorQr);

      // 3. Group Invite: name-only shadow match creates pending ProfileClaimRequest -> Admin approves
      state.toggleSeniorMode(false);
      final groupInv = state.createSpaceInvite(space: AppSpace.clan)!;
      expect(groupInv.code.startsWith('CL-'), isTrue);

      final pendingRes = state.redeemInviteCode(
        code: groupInv.code,
        requesterName: 'Nguyễn Minh Tuấn',
        requesterPhone: '0905777888',
        requesterPhoneVerified: false,
      );
      expect(pendingRes.success, isTrue);
      expect(pendingRes.pendingApproval, isTrue);
      expect(pendingRes.claimRequestId, isNotNull);
      expect(state.pendingClaimRequests.length, 1);

      state.approveClaimRequest(pendingRes.claimRequestId!);
      expect(state.pendingClaimRequests, isEmpty);
      expect(
        state.personForId(pendingRes.linkedPersonId)?.lifecycleStatus,
        PersonLifecycleStatus.claimed,
      );
    });

    test('Duplicate merge preserves edges without self-loops, admin transfer is safe, and Multi-Space 1-N persists', () async {
      final storage = MemoryKeyValueStore();
      final state = FamilyHubState.sample(storage: storage);

      // Add a duplicate shadow person for Nguyễn Minh An
      state.addSpaceMember(
        AppSpace.clan,
        const SpaceMember(
          id: 'cm_dup_an',
          personId: 'p_dup_an',
          name: 'Nguyễn Minh An',
          relation: 'Cháu',
          role: 'Thành viên',
          phone: '0977888999',
        ),
      );
      expect(state.personForId('p_dup_an'), isNotNull);

      final merged = state.mergeDuplicatePersons(
        primaryPersonId: 'm8',
        duplicatePersonId: 'p_dup_an',
      );
      expect(merged, isTrue);
      expect(state.personForId('p_dup_an'), isNull);
      expect(state.personForId('m8')?.phone, '0977888999');
      expect(
        state.genealogy.edges.any((e) => e.from == e.to),
        isFalse,
      );

      // Safe 2-step Admin transfer in Clan
      final transferred = state.transferSpaceAdmin(
        space: AppSpace.clan,
        fromMemberId: 'cm1',
        toMemberId: 'cm2',
      );
      expect(transferred, isTrue);
      expect(state.spaceSettings(AppSpace.clan).clanHeadName, 'Nguyễn Minh Tuấn');

      // 1-N Multi-Family & Multi-Clan Spaces + JSON round-trip persistence
      final secondFam = state.createAdditionalSpace(
        type: AppSpace.family,
        name: 'Nhà Ông Bà Ngoại',
        subtitle: 'Chăm sóc Ông Bà Ngoại',
      );
      final secondClan = state.createAdditionalSpace(
        type: AppSpace.clan,
        name: 'Họ Trần Bên Ngoại',
        clanBranch: 'Chi 1 Nam Định',
      );
      expect(state.spacesOfType(AppSpace.family).length, 2);
      expect(state.spacesOfType(AppSpace.clan).length, 2);
      expect(state.activeSpaceInstanceId(AppSpace.clan), secondClan.id);

      // Wait for persistence & reload in fresh instance
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final reloaded = FamilyHubState(storage: storage);
      await reloaded.loadFromStorage();
      expect(reloaded.spacesOfType(AppSpace.family).length, 2);
      expect(reloaded.spacesOfType(AppSpace.clan).length, 2);
      expect(
        reloaded.spacesOfType(AppSpace.family).any((s) => s.id == secondFam.id),
        isTrue,
      );
      reloaded.selectSpaceInstance(secondFam.id);
      expect(reloaded.spaceTitle, 'Nhà Ông Bà Ngoại');
    });

    testWidgets('OnboardingScreen without cloud renders Bắt đầu + Dùng thử and enters Explore Mode', (tester) async {
      final state = FamilyHubState(storage: MemoryKeyValueStore());
      addTearDown(state.dispose);

      await tester.pumpWidget(FamilyHubApp(initialState: state));
      await tester.pumpAndSettle();

      expect(find.text('Bắt đầu'), findsOneWidget);
      expect(find.text('Dùng thử với dữ liệu mẫu'), findsOneWidget);
      expect(find.text('Tôi có mã mời'), findsNothing);
      expect(find.text('Máy của ông bà'), findsNothing);

      // Tap Explore mode -> enters main shell with Explore Mode banner
      final exploreBtn = find.text('Dùng thử với dữ liệu mẫu');
      await tester.ensureVisible(exploreBtn);
      await tester.pumpAndSettle();
      await tester.tap(exploreBtn);
      await tester.pumpAndSettle();

      expect(state.needsOnboarding, isFalse);
      expect(state.isExploreMode, isTrue);
      expect(find.text('Thoát dùng thử'), findsOneWidget);
    });
  });

  group('v12 Notifications, Action Inbox, Contextual Messaging & Event RSVP', () {
    test('Quiet Hours defers P2 reminders but ALWAYS delivers P0 Emergency alerts', () async {
      final mockAlarm = MockLocalAlarmService();
      final state = FamilyHubState.sample(alarmService: mockAlarm);

      expect(isWithinQuietHours(DateTime(2026, 11, 26, 23, 15), '22:00', '06:30'), isTrue);
      expect(isWithinQuietHours(DateTime(2026, 11, 26, 7, 30), '22:00', '06:30'), isFalse);

      final lateNight = DateTime(2026, 11, 26, 23, 30);
      final p2Sent = await state.dispatchLocalNotification(
        notification: const HubNotification(
          id: 'n_p2_test',
          space: AppSpace.family,
          priority: NotificationPriority.p2Reminder,
          category: NotificationCategory.finance,
          title: 'Nhắc thanh toán tiền mạng',
          body: 'Hạn ngày 28 hàng tháng',
          createdAtIso: '2026-11-26T23:30:00.000',
          timeLabel: '23:30',
        ),
        nowOverride: lateNight,
      );
      expect(p2Sent, isFalse);
      expect(mockAlarm.instantDispatches, isEmpty);

      final p0Sent = await state.dispatchLocalNotification(
        notification: const HubNotification(
          id: 'n_p0_test',
          space: AppSpace.family,
          priority: NotificationPriority.p0Emergency,
          category: NotificationCategory.security,
          title: 'SOS khẩn cấp từ Ông Nội',
          body: 'Cần hỗ trợ ngay',
          createdAtIso: '2026-11-26T23:31:00.000',
          timeLabel: '23:31',
        ),
        nowOverride: lateNight,
      );
      expect(p0Sent, isTrue);
      expect(mockAlarm.instantDispatches.length, 1);
      expect(mockAlarm.instantDispatches.first.channelId, 'family_hub_emergency');

      // Priority ordering: P0 always surfaces at index 0
      final notifs = state.computeInboxNotifications();
      expect(notifs.first.priority, NotificationPriority.p0Emergency);

      // Mark all read clears unreadNotificationCount
      state.markAllNotificationsRead();
      expect(state.unreadNotificationCount, 0);
    });

    test('3-Channel Messaging supports Smart Expense/Task conversion, reactions, Clan permission, and Senior 1-tap reply', () {
      final state = FamilyHubState.sample();
      final initialExpenses = state.expenses.length;
      final initialTasks = state.tasks.length;

      // Send Family Chat message with Vietnamese expense amount
      final msg = state.sendFamilyMessage(
        channel: MessageChannelType.familyChat,
        content: 'Anh mua trái cây thắp hương 280k quỹ gia đình nhé',
      );
      expect(msg, isNotNull);
      expect(msg!.detectedExpenseAmount, 280000);

      // Convert message to Expense & Task in 1 tap
      expect(state.convertMessageToExpense(msg.id), isTrue);
      expect(state.expenses.length, initialExpenses + 1);
      expect(state.convertMessageToExpense(msg.id), isFalse); // idempotent

      expect(state.convertMessageToTask(msg.id), isTrue);
      expect(state.tasks.length, initialTasks + 1);

      // Toggle reaction & pin
      state.toggleReactionOnMessage(msg.id, '❤️');
      state.togglePinFamilyMessage(msg.id);
      final updated = state
          .messagesForChannel(MessageChannelType.familyChat)
          .firstWhere((m) => m.id == msg.id);
      expect(updated.isPinned, isTrue);
      expect(updated.reactions['❤️'], isNotEmpty);

      // Clan Broadcast anti-spam permission: regular member cannot post
      state.setActingMember('fm3'); // member level
      expect(state.canPostToChannel(MessageChannelType.clanBroadcast), isFalse);
      state.setActingMember(null); // back to admin

      // Senior 1-tap quick reply creates mailbox message & notification
      final beforeSenior = state.messagesForChannel(MessageChannelType.seniorMailbox).length;
      state.sendSeniorQuickReply('Đã đọc, cảm ơn con nhiều');
      expect(
        state.messagesForChannel(MessageChannelType.seniorMailbox).length,
        beforeSenior + 1,
      );
    });

    test('Event RSVP calculates banquet tables accurately and persists across restarts', () async {
      final storage = MemoryKeyValueStore();
      final state = FamilyHubState.sample(storage: storage);

      // Keep the seed invitation open whatever today's date is.
      state.updateInvitation(
          state.invitationById('inv_1')!.copyWith(clearDeadline: true));
      // Seed inv_1 has 4+1 (5) + 2+2 (4) = 9 people -> 2 tables
      final initial = state.rsvpSummaryForEvent('inv_1');
      expect(initial.totalPeople, 9);
      expect(initial.estimatedTables, 2);

      // Submit Hùng's RSVP: 2 adults + 2 children = +4 -> 13 people -> ceil(13/6) = 3 mâm cỗ!
      state.submitEventRsvp(
        eventId: 'inv_1',
        eventTitle: 'Họp trù bị & Lễ Giỗ Tổ Đại Tộc',
        space: AppSpace.clan,
        status: RsvpStatus.going,
        adultsCount: 2,
        childrenCount: 2,
        note: 'Nhà Hùng Mai có mặt đầy đủ',
      );
      final updated = state.rsvpSummaryForEvent('inv_1');
      expect(updated.totalPeople, 13);
      expect(updated.estimatedTables, 3);

      // Persist & reload
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final reloaded = FamilyHubState(storage: storage);
      await reloaded.loadFromStorage();
      expect(reloaded.rsvpSummaryForEvent('inv_1').totalPeople, 13);
      expect(reloaded.rsvpSummaryForEvent('inv_1').estimatedTables, 3);
    });

    testWidgets('AppBar Bell opens InboxHubScreen and navigates Notifications, Messages & RSVP tabs', (tester) async {
      final state = FamilyHubState.sample();
      await tester.pumpWidget(FamilyHubApp(initialState: state));
      await tester.pumpAndSettle();

      // Tap Bell button on AppBar
      await tester.tap(find.byTooltip('Hộp thư & Thông báo'));
      await tester.pumpAndSettle();

      expect(find.text('Hộp thư & thông báo'), findsOneWidget);

      // Switch to Tin nhắn tab
      await tester.tap(find.textContaining('Tin nhắn'));
      await tester.pumpAndSettle();
      // Conversation list → family chat → thread of replies.
      expect(find.text('Thư ông bà'), findsOneWidget);
      await tester.tap(find.text('Cả nhà'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Ghi Thu Chi (420k)'), findsOneWidget);
      await tester.tap(find.text('2 trả lời'));
      await tester.pumpAndSettle();
      expect(find.text('Chuỗi trả lời'), findsOneWidget);
      expect(find.textContaining('để em đặt gà'), findsOneWidget);
      await tester.tapBack();
      await tester.pumpAndSettle();
      await tester.tapBack();
      await tester.pumpAndSettle();

      // Switch to Duyệt & RSVP tab
      await tester.tap(find.textContaining('Cần duyệt'));
      await tester.pumpAndSettle();
      expect(find.text('Lời mời (2)'), findsOneWidget);
      expect(find.text('Lễ Giỗ Tổ Đại Tộc'), findsOneWidget);
    });
  });

  group('v13 UX Deep Review, Unified Date/Time Pickers & Scalable Pagination', () {
    test('MedicineDose v13 schedule fields & toggleMedicineAlarmEnabled persist cleanly', () async {
      final storage = MemoryKeyValueStore();
      final mockAlarm = MockLocalAlarmService();
      final state = FamilyHubState.sample(storage: storage, alarmService: mockAlarm);

      await state.addMedicineDose(
        title: 'Vitamin D3 + Canxi',
        timeLabel: '07:30',
        dosage: '1 viên sáng',
        memberName: 'Bà Nội',
        alarmEnabled: true,
        mealTiming: 'Trước ăn',
        repeatDays: const [1, 3, 5],
      );

      final added = state.medicineDoses.last;
      expect(added.mealTiming, 'Trước ăn');
      expect(added.repeatDays, [1, 3, 5]);
      expect(added.repeatLabel, 'T2, T4, T6');
      expect(added.alarmEnabled, isTrue);
      expect(added.scheduleSummary, contains('07:30'));
      expect(added.scheduleSummary, contains('Trước ăn'));

      // Thuốc uống T2, T4, T6: ba nhắc lặp theo tuần, không nhắc mỗi ngày.
      final doseIds = medicineAlarmIds(added.alarmId).toSet();
      final activeBefore = await mockAlarm.getActiveAlarms();
      expect(activeBefore.where((a) => doseIds.contains(a.id)), hasLength(3));
      expect(activeBefore.any((a) => a.id == added.alarmId), isFalse);

      // Toggle alarm off cancels native reminder
      await state.toggleMedicineAlarmEnabled(added.alarmId);
      final muted =
          state.medicineDoses.firstWhere((m) => m.alarmId == added.alarmId);
      expect(muted.alarmEnabled, isFalse);
      final activeAfter = await mockAlarm.getActiveAlarms();
      expect(activeAfter.any((a) => doseIds.contains(a.id)), isFalse);

      // Reload from storage verifies full v13 JSON round-trip
      final reloaded = FamilyHubState(storage: storage, alarmService: mockAlarm);
      await reloaded.loadFromStorage();
      final persisted =
          reloaded.medicineDoses.firstWhere((m) => m.alarmId == added.alarmId);
      expect(persisted.alarmEnabled, isFalse);
      expect(persisted.mealTiming, 'Trước ăn');
      expect(persisted.repeatDays, [1, 3, 5]);
    });

    test('CalendarNavIntent opens Calendar tab with Week Summary scroll intent and consumes once', () {
      final state = FamilyHubState.sample();
      expect(state.pendingCalendarIntent, isNull);

      state.openCalendarWithIntent(
        scrollToWeekSummary: true,
        spaceFilter: AppSpace.family,
      );
      expect(state.currentTabIndex, 1); // Calendar tab
      expect(state.pendingCalendarIntent, isNotNull);
      expect(state.pendingCalendarIntent!.scrollToWeekSummary, isTrue);
      expect(state.pendingCalendarIntent!.spaceFilter, AppSpace.family);

      final consumed = state.consumeCalendarNavIntent();
      expect(consumed?.scrollToWeekSummary, isTrue);
      expect(state.pendingCalendarIntent, isNull);
    });

    test('HubDatePickerField & HubTimePickerField parse and format Vietnamese dates/times accurately', () {
      final full = HubDatePickerField.parseDate('15/08/1990');
      expect(full, DateTime(1990, 8, 15));
      expect(HubDatePickerField.formatFullDate(full!), '15/08/1990');

      final short = HubDatePickerField.parseDate('20/11');
      expect(short?.day, 20);
      expect(short?.month, 11);
      expect(HubDatePickerField.formatDayMonth(5, 9), '05/09');

      final t = HubTimePickerField.parseTime('21:45');
      expect(t, const TimeOfDay(hour: 21, minute: 45));
      expect(HubTimePickerField.formatTime(t), '21:45');
      expect(HubTimePickerField.parseTime('invalid'), const TimeOfDay(hour: 8, minute: 0));
    });

    testWidgets('Today screen shows Dynamic Hero, Care Carousel, My Tasks count chips & Week Summary deep-link', (tester) async {
      final state = FamilyHubState.sample();
      await tester.pumpWidget(FamilyHubApp(initialState: state));
      await tester.pumpAndSettle();

      final verticalScroll = find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      );

      // Dynamic Hero Greeting & Auspicious Hours (no fake profile weather/location)
      expect(find.textContaining('Chào buổi'), findsOneWidget);
      expect(find.textContaining('Giờ Hoàng đạo'), findsOneWidget);

      // Tasks come first now, with count chips (Tất cả vs Của tôi)
      await tester.scrollUntilVisible(
        find.textContaining('Việc hôm nay'),
        250,
        scrollable: verticalScroll.first,
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Tất cả ('), findsOneWidget);
      expect(find.textContaining('Của tôi ('), findsOneWidget);

      // Care Circle Carousel sits below the day's agenda
      await tester.scrollUntilVisible(
        find.text('Nhịp cầu yêu thương'),
        250,
        scrollable: verticalScroll.first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Nhịp cầu yêu thương'), findsOneWidget);

      // 7 ngày tới is above Nhịp cầu: scroll back up to it, tap Xem tất cả
      await tester.scrollUntilVisible(
        find.textContaining('7 ngày tới'),
        -250,
        scrollable: verticalScroll.first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xem tất cả').last);
      await tester.pumpAndSettle();

      expect(state.currentTabIndex, 1);
      expect(find.textContaining('Tổng hợp trong tuần'), findsOneWidget);
    });

    testWidgets('Finances screen clarifies Quick Expense vs Detailed FAB and paginates 25+ expenses', (tester) async {
      final state = FamilyHubState.sample();
      // Seed 24 additional expenses so total > 20 triggers windowed pagination
      for (var i = 0; i < 24; i++) {
        state.addExpense(ExpenseRecord(
          id: 'seed_exp_$i',
          title: 'Chi tiêu mẫu #$i',
          amount: 50000 + i * 1000,
          category: 'Ăn uống',
          isShared: true,
          date: 'Hôm nay',
        ));
      }

      await tester.pumpWidget(FamilyHubApp(initialState: state));
      await tester.pumpAndSettle();

      final verticalScroll = find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      );

      // Switch to Sổ Tay tab -> open Tài chính card
      await tester.tap(find.text('Sổ tay'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Tài chính'),
        150,
        scrollable: verticalScroll.first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tài chính'));
      await tester.pumpAndSettle();

      expect(find.text('Ghi nhanh khoản chi'), findsOneWidget);
      // Quick log pinned at the bottom; the detailed form opens from its ⚙.
      expect(find.byTooltip('Thu / chi chi tiết'), findsOneWidget);

      // Scroll to Load More button for windowed 20-item history
      await tester.scrollUntilVisible(
        find.textContaining('Xem thêm ('),
        400,
        scrollable: verticalScroll.last,
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Xem thêm ('), findsOneWidget);

      // Tap Load More loads remaining transactions
      await tester.tap(find.textContaining('Xem thêm ('));
      await tester.pumpAndSettle();
      expect(find.textContaining('Xem thêm ('), findsNothing);
    });
  });

  group('v14 Today Hero Card Option A & Living Seasonal Themes', () {
    test('SeasonalThemeResolver accurately detects Lunar/Solar holidays and resolves Tet > Valentine priority', () {
      // Tết Nguyên Đán 2024: 10/02/2024 (Mùng 1 Tết) & 14/02/2024 (Mùng 5 Tết == Valentine!)
      expect(
        SeasonalThemeResolver.detectForDate(DateTime(2024, 2, 10)),
        SeasonalThemeId.tet,
      );
      // Priority conflict check: 14/02/2024 is Mùng 5 Tết -> Tet takes priority over Valentine!
      expect(
        SeasonalThemeResolver.detectForDate(DateTime(2024, 2, 14)),
        SeasonalThemeId.tet,
      );
      // Normal year Valentine (14/02/2025 is 17/1 ÂL -> Valentine!)
      expect(
        SeasonalThemeResolver.detectForDate(DateTime(2025, 2, 14)),
        SeasonalThemeId.valentine,
      );
      // Christmas & New Year
      expect(
        SeasonalThemeResolver.detectForDate(DateTime(2026, 12, 24)),
        SeasonalThemeId.christmas,
      );
      expect(
        SeasonalThemeResolver.detectForDate(DateTime(2026, 1, 1)),
        SeasonalThemeId.newYear,
      );
      // Women's Day (8/3 & 20/10)
      expect(
        SeasonalThemeResolver.detectForDate(DateTime(2026, 3, 8)),
        SeasonalThemeId.womensDay,
      );
      expect(
        SeasonalThemeResolver.detectForDate(DateTime(2026, 10, 20)),
        SeasonalThemeId.womensDay,
      );
      // Mid-Autumn 2026: 25/09/2026 = 15/8 ÂL
      expect(
        SeasonalThemeResolver.detectForDate(DateTime(2026, 9, 25)),
        SeasonalThemeId.midAutumn,
      );
      // Personal Birthday fallback when not a major holiday
      expect(
        SeasonalThemeResolver.detectForDate(
          DateTime(2026, 6, 15),
          userBirthDate: '15/06/1988',
        ),
        SeasonalThemeId.birthday,
      );
    });

    test('AppSettings persists autoSeasonalTheme & seasonalThemeOverride across restarts', () async {
      final storage = MemoryKeyValueStore();
      final state = FamilyHubState.sample(storage: storage);
      state.updateAppSettings(state.appSettings.copyWith(
        autoSeasonalTheme: false,
        seasonalThemeOverride: 'tet',
      ));
      expect(state.activeSeasonalTheme.id, SeasonalThemeId.tet);

      final reloaded = FamilyHubState(storage: storage);
      await reloaded.loadFromStorage();
      expect(reloaded.appSettings.autoSeasonalTheme, isFalse);
      expect(reloaded.appSettings.seasonalThemeOverride, 'tet');
      expect(reloaded.activeSeasonalTheme.id, SeasonalThemeId.tet);
    });

    testWidgets('Today Hero Card uses Option A layout and reacts live to Seasonal Theme override', (tester) async {
      final state = FamilyHubState.sample();
      state.updateAppSettings(state.appSettings.copyWith(
        seasonalThemeOverride: 'tet',
      ));

      await tester.pumpWidget(FamilyHubApp(initialState: state));
      await tester.pumpAndSettle();

      // Option A rows: Greeting row, Full Lunar row, Auspicious Hours row, Tet badge & greeting
      expect(find.textContaining('Chào buổi'), findsOneWidget);
      expect(find.textContaining('ÂL • Năm'), findsOneWidget);
      expect(find.textContaining('Giờ Hoàng đạo:'), findsOneWidget);
      // The season name label was removed from the card (the colours and
      // greeting already show the season).
      expect(find.text('Tết Cổ Truyền'), findsNothing);
    });

    test(
      'N-05: mergeDuplicatePersons gộp cả khi gmPrimary == null, cập nhật motherId và giữ nguyên genealogy.history',
      () {
        final state = FamilyHubState()
          ..completeOnboardingCreateNew(
            fullName: 'Người Quản Trị',
            familyName: 'Nhà Họ',
          );
        state.genealogy.addMember(const ClanMember(
          id: 'gm_dup_mother',
          name: 'Bà Lan Trùng',
          relation: 'Mẹ',
          branch: 'Chi 1',
          generation: 2,
          side: 'PATERNAL',
          gender: 'female',
        ));
        state.genealogy.addMember(const ClanMember(
          id: 'gm_child',
          name: 'Con Gái',
          relation: 'Cháu',
          branch: 'Chi 1',
          generation: 3,
          side: 'PATERNAL',
          motherId: 'gm_dup_mother',
        ));
        state.syncPersonFields(personId: 'p_primary_offtree', fullName: 'Bà Lan Chính');
        state.syncPersonFields(personId: 'gm_dup_mother', fullName: 'Bà Lan Trùng');
        final historyBefore = state.genealogy.history.length;
        expect(historyBefore, greaterThan(0));
        expect(state.genealogy.findMember('p_primary_offtree'), isNull);

        final merged = state.mergeDuplicatePersons(
          primaryPersonId: 'p_primary_offtree',
          duplicatePersonId: 'gm_dup_mother',
        );
        expect(merged, isTrue);
        expect(state.genealogy.findMember('gm_dup_mother'), isNull);
        expect(state.genealogy.findMember('p_primary_offtree'), isNotNull);
        expect(
          state.genealogy.findMember('gm_child')?.motherId,
          'p_primary_offtree',
        );
        expect(state.genealogy.history.length, historyBefore);
      },
    );
  });
}
