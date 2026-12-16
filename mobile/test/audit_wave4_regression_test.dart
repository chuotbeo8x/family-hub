import 'dart:async';
import 'dart:io';

import 'package:family_hub/admin/admin_api.dart';
import 'package:family_hub/admin/admin_app.dart';
import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/l10n/app_locale.dart';
import 'package:family_hub/core/media/media_local_cache.dart';
import 'package:family_hub/core/media/media_refs.dart';
import 'package:family_hub/core/media/memory_storage_backend.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/security/vault_crypto_service.dart';
import 'package:family_hub/core/security/vault_file_store.dart';
import 'package:family_hub/core/security/vault_key_storage.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/utils/hub_clock.dart';
import 'package:family_hub/core/widgets/hub_select.dart';
import 'package:family_hub/features/calendar/presentation/calendar_item_detail_sheet.dart';
import 'package:family_hub/features/finances/presentation/finances_screen.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:family_hub/features/genealogy/data/genealogy_table.dart';
import 'package:family_hub/features/genealogy/presentation/tomb_journey_screen.dart';
import 'package:family_hub/features/settings/presentation/settings_screen.dart';
import 'package:family_hub/features/vault/presentation/vault_screen.dart';
import 'package:family_hub/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

Uint8List _makePng({int width = 120, int height = 120}) {
  final image = img.Image(width: width, height: height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      image.setPixelRgb(x, y, 200, 110, 60);
    }
  }
  return Uint8List.fromList(img.encodePng(image));
}

Future<void> _loadFonts() async {
  final loader = FontLoader(AppTheme.fontFamily);
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final p = File('assets/fonts/google_sans_flex/GoogleSansFlex-$w.ttf').existsSync()
        ? 'assets/fonts/google_sans_flex/GoogleSansFlex-$w.ttf'
        : 'mobile/assets/fonts/google_sans_flex/GoogleSansFlex-$w.ttf';
    if (File(p).existsSync()) {
      loader.addFont(Future.value(ByteData.sublistView(await File(p).readAsBytes())));
    }
  }
  await loader.load();
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 40; i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 30));
  }
  await t.pumpAndSettle();
}

Future<T> _awaitFuture<T>(WidgetTester t, Future<T> future) async {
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
  for (var i = 0; i < 60 && !done; i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 30));
  }
  await t.pumpAndSettle();
  if (!done) fail('Timed out waiting for async operation');
  if (error != null) throw error!;
  return value;
}

class _Clock {
  DateTime now = DateTime.utc(2026, 12, 15, 8);
  DateTime call() => now;
}

class _SpyAuthService implements AuthService {
  _SpyAuthService(this._controller);
  final StreamController<AuthUser?> _controller;

  @override
  Stream<AuthUser?> get userChanges => _controller.stream;

  @override
  AuthUser? get currentUser => const AuthUser(uid: 'adm_1', email: 'a@b.vn');

  @override
  Future<AuthUser> signInWithGoogle() => throw UnimplementedError();

  @override
  Future<AuthUser> signInWithEmail(String email, String password) =>
      throw UnimplementedError();

  @override
  Future<AuthUser> registerWithEmail(String email, String password,
          {required String displayName}) =>
      throw UnimplementedError();

  @override
  Future<void> sendPasswordReset(String email) => throw UnimplementedError();

  @override
  Future<AuthUser> linkGoogle() => throw UnimplementedError();

  @override
  Future<AuthUser> setPassword(String password) => throw UnimplementedError();

  @override
  Future<AuthUser> signInWithCustomToken(String token) =>
      throw UnimplementedError();

  @override
  Future<bool> verifySession() async => true;

  @override
  Future<void> signOut() async {}
}

class _FakeAdminApi implements AdminApi {
  @override
  Future<Map<String, dynamic>> run(String action,
      [Map<String, dynamic> args = const {}]) async {
    return {'isAdmin': false};
  }
}

void main() {
  setUpAll(_loadFonts);

  Widget wrapWithScope(FamilyHubState state, Widget child,
      {TextScaler? textScaler}) {
    return FamilyHubScope(
      state: state,
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        locale: currentAppLocale(),
        supportedLocales: kAppSupportedLocales,
        localizationsDelegates: kAppLocalizationsDelegates,
        builder: (ctx, w) => MediaQuery(
          data: MediaQuery.of(ctx).copyWith(
            textScaler: textScaler ?? MediaQuery.textScalerOf(ctx),
          ),
          child: w!,
        ),
        home: Scaffold(body: child),
      ),
    );
  }

  group('Wave 4 regression tests (M-03, M-04, M-05, M-08, M-09)', () {
    testWidgets(
      'M-03: thành viên tự sửa chỉ quảng bá portraitPath, không quảng bá burialPhotoPath',
      (t) async {
        final clock = _Clock();
        final backend = MemoryBackend(clock: clock.call);
        final storage = MemoryStorageBackend();
        final cacheA = MemoryMediaLocalCache();
        final cacheB = MemoryMediaLocalCache();

        final stateA = FamilyHubState(storage: MemoryKeyValueStore())
          ..completeOnboardingCreateNew(fullName: 'Trưởng Họ', familyName: 'Nhà A')
          ..createClan(name: 'Họ Trần');
        const selfPid = 'p_member_self';
        stateA.genealogy.addMember(const ClanMember(
          id: selfPid,
          name: 'Thành Viên B',
          relation: 'Con',
          branch: 'Chi 1',
          generation: 2,
          side: 'PATERNAL',
        ));
        final authA = FakeAuthService();
        final cloudA = await _awaitFuture(
          t,
          buildCloudServicesWith(
            state: stateA,
            appStore: MemoryKeyValueStore(),
            syncStore: MemoryKeyValueStore(),
            auth: authA,
            storageBackend: storage,
            mediaCache: cacheA,
            remoteFactory: (_) => MemoryRemoteStore.client(backend, 'DEV_A'),
          ),
        );
        final userA = await _awaitFuture(t, authA.signInWithGoogle());
        final cid = await _awaitFuture(t, cloudA.clan!.createClan(userA));
        await _settle(t);
        final invite = await _awaitFuture(
          t,
          cloudA.clan!.createClanInvite(
            presetLevel: 'member',
            targetPersonId: selfPid,
          ),
        );

        final authB = FakeAuthService();
        await _awaitFuture(
          t,
          authB.registerWithEmail('dummy@x.vn', 'Pass1234!', displayName: 'Dummy'),
        );
        await _awaitFuture(t, authB.signOut());
        final userB = await _awaitFuture(
          t,
          authB.registerWithEmail('mem@x.vn', 'Pass1234!', displayName: 'Thành Viên B'),
        );
        final stateB = FamilyHubState(storage: MemoryKeyValueStore())
          ..completeOnboardingCreateNew(fullName: 'Thành Viên B', familyName: 'Nhà B');
        final cloudB = await _awaitFuture(
          t,
          buildCloudServicesWith(
            state: stateB,
            appStore: MemoryKeyValueStore(),
            syncStore: MemoryKeyValueStore(),
            auth: authB,
            storageBackend: storage,
            mediaCache: cacheB,
            remoteFactory: (_) => MemoryRemoteStore.client(backend, 'DEV_B'),
          ),
        );
        addTearDown(() async {
          await _awaitFuture(t, cloudA.sync.stop());
          await _awaitFuture(t, cloudA.clanSync?.stop() ?? Future.value());
          await _awaitFuture(t, cloudA.personalSync?.stop() ?? Future.value());
          await _awaitFuture(t, cloudB.sync.stop());
          await _awaitFuture(t, cloudB.clanSync?.stop() ?? Future.value());
          await _awaitFuture(t, cloudB.personalSync?.stop() ?? Future.value());
          stateA.dispose();
          stateB.dispose();
        });

        await _awaitFuture(t, cloudB.clan!.joinClanWithCode(userB, invite));
        await _settle(t);
        expect(stateB.canEditTreePerson(selfPid), isFalse);
        expect(stateB.canSelfEditTreePerson(selfPid), isTrue);

        final portraitLocal = await _awaitFuture(
          t,
          cloudB.media!.stageImage(
            rawBytes: _makePng(),
            spaceScope: 'clan',
            spaceId: cid,
            category: 'genealogy',
            recordId: selfPid,
            fieldName: 'portraitPath',
          ),
        );
        final burialLocal = await _awaitFuture(
          t,
          cloudB.media!.stageImage(
            rawBytes: _makePng(),
            spaceScope: 'clan',
            spaceId: cid,
            category: 'genealogy',
            recordId: selfPid,
            fieldName: 'burialPhotoPath',
          ),
        );
        final cur = stateB.genealogy.findMember(selfPid)!;
        stateB.genealogy.updateMember(
          cur.copyWith(portraitPath: portraitLocal, burialPhotoPath: burialLocal),
        );

        await _awaitFuture(t, stateB.promoteLocalMediaForBoundSpaces(cloudB.media!));

        final after = stateB.genealogy.findMember(selfPid)!;
        expect(extractStoragePath(after.portraitPath ?? ''),
            startsWith('clans/$cid/media/genealogy/$selfPid/'));
        expect(after.burialPhotoPath, burialLocal);
      },
    );

    testWidgets(
      'M-03: TombJourneyScreen ẩn nút chỉnh tình trạng mộ khi không có quyền canEditTreePerson',
      (t) async {
        final state = FamilyHubState.sample(
          storage: MemoryKeyValueStore(),
          alarmService: MockLocalAlarmService(),
        )..setSpace(AppSpace.clan);
        addTearDown(state.dispose);

        final cfg = state.spaceSettings(AppSpace.clan);
        state.updateSpaceSettings(cfg.copyWith(
          members: [
            ...cfg.members,
            const SpaceMember(
              id: 'mem_viewer_tomb',
              name: 'Thành Viên Xem Mộ',
              relation: 'Cháu',
              role: 'Thành viên',
              accessLevel: SpaceAccessLevel.member,
            ),
          ],
        ));
        state.setActingMember('mem_viewer_tomb');

        final grave = state.genealogy.members.firstWhere(
          (m) => !m.isAlive && m.hasBurialInfo,
        );
        expect(state.canEditTreePerson(grave.id), isFalse);

        await t.pumpWidget(wrapWithScope(state, const TombJourneyScreen()));
        await t.pumpAndSettle();

        await t.tap(find.textContaining(grave.name).first);
        await t.pumpAndSettle();

        expect(find.byType(CheckboxListTile), findsOneWidget);
        expect(find.byType(HubChoiceChips<String>), findsNothing);
        expect(find.byType(TextField), findsNothing);
        expect(find.widgetWithText(FilledButton, appL10n.commonSave), findsNothing);
      },
    );

    testWidgets(
      'M-04: rào quyền SettingsScreen, FinancesScreen, Calendar detail sheet và Vault Break-Glass',
      (t) async {
        hubNowOverride = () => DateTime(2026, 12, 15, 9, 0);
        addTearDown(() => hubNowOverride = null);

        final crypto = VaultCryptoService(
          fileStore: MemoryVaultFileStore(),
          keyStorage: MemoryVaultKeyStorage(),
        );
        final dek = crypto.cryptoV2.generateDek();
        await crypto.setActiveDek(dek);
        final stored = await crypto.encryptBytesAndStore(
          _makePng(),
          'bg_doc',
          docId: 'doc_bg_1',
        );

        final state = FamilyHubState.sample(
          storage: MemoryKeyValueStore(),
          alarmService: MockLocalAlarmService(),
          cryptoService: crypto,
        )..setSpace(AppSpace.family);
        addTearDown(state.dispose);

        state.markSecurityUnlocked();
        state.addVaultDocument(VaultDocument(
          id: 'doc_bg_1',
          title: 'Hồ sơ Break-Glass mẫu',
          type: 'Hộ chiếu',
          encryptedSize: '1 ảnh · đã khoá',
          updatedAt: '15/12/2026',
          spaceOwner: 'FAMILY',
          encryptedFilePath: stored.encryptedFilePath,
          ivBase64: stored.ivBase64,
        ));
        state.addRecurringBill(const RecurringBill(
          id: 'bill_guard_1',
          title: 'Tiền nước mẫu',
          estimatedAmount: 200000,
          dueDayOfMonth: 15,
          spaceOwner: AppSpace.family,
        ));
        state.addLoan(const LoanRecord(
          id: 'loan_guard_1',
          title: 'Khoản vay mẫu',
          lender: 'Ngân hàng A',
          remainingAmount: 5000000,
          monthlyPayment: 1000000,
          dueDate: '15/12/2026',
          spaceOwner: AppSpace.family,
        ));
        state.addVaccine(const VaccineShot(
          id: 'vac_guard_1',
          name: 'Cúm mùa mẫu',
          scheduledDate: '15/12/2026',
          spaceOwner: AppSpace.family,
        ));
        state.addTask(const HouseholdTask(
          id: 'task_guard_1',
          title: 'Việc nhà mẫu',
          assignee: 'Bố',
          dueDate: '15/12/2026',
          spaceOwner: AppSpace.family,
        ));
        state.addHeritageArticle(const HeritageArticle(
          id: 'her_prayer_guard',
          title: 'Văn khấn Giỗ',
          category: 'Văn cúng',
          author: 'Bác Cả',
          summary: 'Tóm tắt',
          content: 'Nội dung',
          updatedAt: '15/12/2026',
          spaceOwner: AppSpace.clan,
        ));

        // Cấp quyền Break-Glass trước cho thành viên viewer sắp đóng vai.
        const viewerName = 'Ông Nội Viewer';
        expect(
          state.configureEmergencyBreakGlass(
            grantedToName: viewerName,
            grantedToRelation: 'Ông nội',
            active: true,
            duration: const Duration(hours: 12),
          ),
          isTrue,
        );

        final famCfg = state.spaceSettings(AppSpace.family);
        state.updateSpaceSettings(famCfg.copyWith(
          members: [
            ...famCfg.members,
            const SpaceMember(
              id: 'mem_viewer_all',
              name: viewerName,
              relation: 'Ông nội',
              role: 'Chỉ xem',
              accessLevel: SpaceAccessLevel.viewer,
            ),
          ],
        ));
        final clanCfg = state.spaceSettings(AppSpace.clan);
        state.updateSpaceSettings(clanCfg.copyWith(
          members: [
            ...clanCfg.members,
            const SpaceMember(
              id: 'mem_viewer_clan',
              name: viewerName,
              relation: 'Thành viên',
              role: 'Chỉ xem',
              accessLevel: SpaceAccessLevel.viewer,
            ),
          ],
        ));

        // Đang là clan/viewer -> thử thêm bill vào clan bị chặn.
        state.addRecurringBill(const RecurringBill(
          id: 'bill_clan_blocked',
          title: 'Hoá đơn họ',
          estimatedAmount: 100000,
          dueDayOfMonth: 10,
          spaceOwner: AppSpace.clan,
        ));
        expect(
          state.recurringBills.any((b) => b.id == 'bill_clan_blocked'),
          isFalse,
        );

        // Chuyển sang người xem hạn chế.
        state.setActingMember('mem_viewer_all');
        expect(state.canEditFinance(AppSpace.family), isFalse);
        expect(state.canEditHealth(AppSpace.family), isFalse);
        expect(state.canEditHeritage(AppSpace.clan), isFalse);
        expect(state.canAccessSharedVault(AppSpace.family), isTrue);
        expect(state.canEditVault(AppSpace.family), isFalse);
        expect(state.canEditVault(AppSpace.personal), isTrue);

        // Chốt lại các hàm ghi state không cho viewer thay đổi dữ liệu.
        state.addRecurringBill(const RecurringBill(
          id: 'bill_viewer_blocked',
          title: 'Bị chặn',
          estimatedAmount: 100000,
          dueDayOfMonth: 10,
          spaceOwner: AppSpace.family,
        ));
        expect(
          state.recurringBills.any((b) => b.id == 'bill_viewer_blocked'),
          isFalse,
        );
        state.toggleRecurringBillPaid('bill_guard_1');
        expect(
          state.recurringBills.firstWhere((b) => b.id == 'bill_guard_1').paidThisMonth,
          isFalse,
        );
        state.toggleLoanPaid('loan_guard_1');
        expect(
          state.loans.firstWhere((l) => l.id == 'loan_guard_1').paidThisMonth,
          isFalse,
        );
        state.toggleVaccine('vac_guard_1');
        expect(
          state.vaccines.firstWhere((v) => v.id == 'vac_guard_1').completed,
          isFalse,
        );
        state.assignPrayer('her_prayer_guard', 'Giỗ');
        expect(
          state.heritageArticles
              .firstWhere((a) => a.id == 'her_prayer_guard')
              .occasions,
          isEmpty,
        );

        // 1. VaultScreen với Break-Glass chỉ đọc: xem được nhưng ẩn nút Thêm / Sửa / Xoá.
        t.view.physicalSize = const Size(1280, 900);
        t.view.devicePixelRatio = 1.0;
        addTearDown(t.view.reset);

        await t.pumpWidget(wrapWithScope(state, const VaultScreen()));
        await t.pumpAndSettle();
        expect(find.text('Hồ sơ Break-Glass mẫu'), findsAtLeastNWidgets(1));
        expect(find.byIcon(Icons.add_rounded), findsNothing);
        expect(find.byIcon(Icons.edit_outlined), findsNothing);
        expect(find.byIcon(Icons.delete_outline_rounded), findsNothing);

        // 2. FinancesScreen của viewer: ẩn nút + Thêm hoá đơn.
        t.view.physicalSize = const Size(390, 844);
        await t.pumpWidget(wrapWithScope(state, const FinancesScreen()));
        await t.pumpAndSettle();
        expect(find.text(appL10n.financeAddBillAction), findsNothing);

        // 3. UnifiedCalendarItemDetailBody: ẩn nút thao tác cho viewer.
        for (final entry in <(String id, String src, CalendarSourceType type, AppSpace sp, String label)>[
          ('u_task_task_guard_1', 'task_guard_1', CalendarSourceType.task, AppSpace.family, appL10n.calendarMarkDone),
          ('u_bill_bill_guard_1', 'bill_guard_1', CalendarSourceType.finance, AppSpace.family, appL10n.calendarMarkPaid),
          ('u_loan_loan_guard_1', 'loan_guard_1', CalendarSourceType.finance, AppSpace.family, appL10n.calendarConfirmPaidThisPeriod),
          ('u_vac_vac_guard_1', 'vac_guard_1', CalendarSourceType.health, AppSpace.family, appL10n.calendarMarkVaccinated),
          ('u_anniv_p1', 'p1', CalendarSourceType.anniversary, AppSpace.clan, appL10n.calendarAssignPrayer),
        ]) {
          await t.pumpWidget(
            wrapWithScope(
              state,
              SingleChildScrollView(
                child: UnifiedCalendarItemDetailBody(
                  state: state,
                  embedded: true,
                  item: UnifiedCalendarItem(
                    id: entry.$1,
                    sourceId: entry.$2,
                    sourceType: entry.$3,
                    space: entry.$4,
                    date: DateTime(2026, 12, 15),
                    title: 'Mục thử',
                    subtitle: 'Phụ đề',
                    heritageKeyword: 'Giỗ',
                  ),
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
          expect(find.text(entry.$5), findsNothing, reason: 'Expected hidden ${entry.$5}');
        }

        // 4. SettingsScreen tab Không gian cho non-admin: ẩn nút sửa thông tin họ & ngân sách, khoá switch.
        t.view.physicalSize = const Size(1280, 900);
        state.setSpace(AppSpace.clan);
        state.setActingMember('mem_viewer_clan');
        await t.pumpWidget(
          wrapWithScope(
            state,
            const SettingsScreen(
              key: ValueKey('settings_clan_guard'),
              initialTab: 2,
              initialSpace: AppSpace.clan,
            ),
          ),
        );
        await t.pumpAndSettle();
        final spaceScroll = find.byType(Scrollable).last;
        await t.scrollUntilVisible(
          find.text(appL10n.settingsClanIsYour),
          300,
          scrollable: spaceScroll,
        );
        await t.scrollUntilVisible(
          find.text(appL10n.settingsRequireApproval),
          300,
          scrollable: spaceScroll,
        );
        await t.pumpAndSettle();

        expect(find.text(appL10n.settingsEditClanInfo), findsNothing);
        final chips = t.widget<HubChoiceChips<String>>(
          find.ancestor(
            of: find.text(appL10n.settingsClanIsYour),
            matching: find.byType(HubChoiceChips<String>),
          ),
        );
        expect(chips.onChanged, isNull);
        final hideDivorcedSwitch = t.widget<SwitchListTile>(
          find.ancestor(
            of: find.text(appL10n.settingsHideDivorced),
            matching: find.byType(SwitchListTile),
          ),
        );
        final reqApprovalSwitch = t.widget<SwitchListTile>(
          find.ancestor(
            of: find.text(appL10n.settingsRequireApproval),
            matching: find.byType(SwitchListTile),
          ),
        );
        expect(hideDivorcedSwitch.onChanged, isNull);
        expect(reqApprovalSwitch.onChanged, isNull);

        state.setSpace(AppSpace.family);
        state.setActingMember('mem_viewer_all');
        await t.pumpWidget(
          wrapWithScope(
            state,
            const SettingsScreen(
              key: ValueKey('settings_fam_guard'),
              initialTab: 2,
              initialSpace: AppSpace.family,
            ),
          ),
        );
        await t.pumpAndSettle();
        await t.scrollUntilVisible(
          find.text(appL10n.settingsMonthlyBudget),
          300,
          scrollable: find.byType(Scrollable).last,
        );
        await t.pumpAndSettle();
        expect(find.text(appL10n.settingsEditBudget), findsNothing);
      },
    );

    test('M-05: exportGenealogyCsv và bookOrder hỗ trợ Họ Ngoại (clanSide == ngoai)', () {
      final genealogy = GenealogyState()
        ..addMember(const ClanMember(
          id: 'pat_1',
          name: 'Cụ Nội A',
          relation: 'Cụ nội',
          branch: 'Chi 1',
          generation: 1,
          side: 'PATERNAL',
        ))
        ..addMember(const ClanMember(
          id: 'mat_1',
          name: 'Cụ Ngoại B',
          relation: 'Cụ ngoại',
          branch: 'Chi 1',
          generation: 1,
          side: 'MATERNAL',
        ))
        ..addMember(const ClanMember(
          id: 'sp_mat_1',
          name: 'Bà Ngoại C',
          relation: 'Cụ bà',
          branch: 'Chi 1',
          generation: 1,
          side: 'SPOUSE',
          spouseId: 'mat_1',
        ));

      final ngoaiCsv = exportGenealogyCsv(genealogy, clanSide: 'ngoai');
      expect(ngoaiCsv, contains('Cụ Ngoại B'));
      expect(ngoaiCsv, contains('Bà Ngoại C'));
      expect(ngoaiCsv, isNot(contains('Cụ Nội A')));

      final order = genealogy.bookOrder('ngoai');
      expect(order.first.id, 'mat_1');
    });

    testWidgets(
      'M-08: AdminGate huỷ listener khi dispose và invalidateLanguageCaches xoá cache ngôn ngữ cũ',
      (t) async {
        var cancelled = false;
        final controller = StreamController<AuthUser?>(
          onCancel: () {
            cancelled = true;
          },
        );
        addTearDown(() async {
          if (!controller.isClosed) await controller.close();
        });

        await t.pumpWidget(
          MaterialApp(
            locale: currentAppLocale(),
            supportedLocales: kAppSupportedLocales,
            localizationsDelegates: kAppLocalizationsDelegates,
            home: AdminGate(
              auth: _SpyAuthService(controller),
              api: _FakeAdminApi(),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(cancelled, isFalse);

        await t.pumpWidget(const SizedBox.shrink());
        await t.pumpAndSettle();
        expect(cancelled, isTrue);

        // Kiểm tra làm mới cache Hộp thư + Lịch khi đổi ngôn ngữ.
        hubNowOverride = () => DateTime(2026, 12, 15, 8, 30);
        addTearDown(() => hubNowOverride = null);
        appLanguage.value = AppLanguage.vi;
        addTearDown(() => appLanguage.value = AppLanguage.vi);

        final state = FamilyHubState(storage: MemoryKeyValueStore())
          ..completeOnboardingCreateNew(fullName: 'An', familyName: 'Nhà An')
          ..recordSos('SOS thử', isTest: true);
        addTearDown(state.dispose);

        final viNotifs = state.computeInboxNotifications();
        final viCal = state.unifiedEventsForDate(DateTime(2026, 12, 15));
        expect(viNotifs, isNotEmpty);
        final firstViTitle = viNotifs.first.title;
        expect(viCal, isNotNull);

        appLanguage.value = AppLanguage.en;
        // Trước khi invalidate, cache cũ vẫn giữ nếu revision chưa đổi; sau invalidate phải đổi sang tiếng Anh.
        state.invalidateLanguageCaches();
        final enNotifs = state.computeInboxNotifications();
        expect(enNotifs.first.title, isNot(firstViTitle));
      },
    );

    testWidgets(
      'M-09: expensesCsv bọc chuỗi có CR/LF và QuickEntry không tràn ở 360px + textScaler 1.6x',
      (t) async {
        hubNowOverride = () => DateTime(2026, 12, 7, 8, 0);
        addTearDown(() => hubNowOverride = null);

        final state = FamilyHubState.sample(
          storage: MemoryKeyValueStore(),
          alarmService: MockLocalAlarmService(),
        );
        addTearDown(state.dispose);

        state.addExpense(const ExpenseRecord(
          id: 'exp_multiline',
          title: 'Đi chợ\nsáng',
          amount: 50000,
          category: 'Sinh hoạt',
          isShared: true,
          date: '07/12/2026',
          note: 'Dòng 1\r\nDòng 2',
          spaceOwner: AppSpace.family,
        ));
        final csv = state.expensesCsv(2026, space: AppSpace.family);
        expect(csv, contains('"Đi chợ\nsáng"'));
        expect(csv, contains('"Dòng 1\r\nDòng 2"'));

        t.view.physicalSize = const Size(360, 800);
        t.view.devicePixelRatio = 1.0;
        addTearDown(t.view.reset);

        for (final space in [AppSpace.family, AppSpace.personal]) {
          state.setSpace(space);
          await t.pumpWidget(
            wrapWithScope(
              state,
              const FinancesScreen(),
              textScaler: const TextScaler.linear(1.6),
            ),
          );
          await t.pumpAndSettle();
          expect(t.takeException(), isNull, reason: 'Overflow in $space at 360px 1.6x');
        }
      },
    );
  });
}
