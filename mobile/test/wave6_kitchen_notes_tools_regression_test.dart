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
import 'package:family_hub/features/kitchen/presentation/kitchen_screens.dart';
import 'package:family_hub/features/notebook/presentation/item_detail_sheets.dart';
import 'package:family_hub/features/notebook/presentation/notebook_hub_screen.dart';
import 'package:family_hub/features/tools/presentation/tools_screens.dart';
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

SpaceMember _addSpaceMember(
  FamilyHubState state, {
  required AppSpace space,
  required String id,
  required String personId,
  required String name,
  SpaceAccessLevel accessLevel = SpaceAccessLevel.member,
}) {
  final member = SpaceMember(
    id: id,
    personId: personId,
    name: name,
    relation: 'Thành viên',
    role: 'Thành viên',
    accessLevel: accessLevel,
  );
  state.addSpaceMember(space, member);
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

Widget _wrapApp(
  FamilyHubState state,
  Widget home, {
  Size size = const Size(412, 900),
}) {
  return FamilyHubScope(
    state: state,
    child: MediaQuery(
      data: MediaQueryData(size: size),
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

  group('Wave 6 Group 1: Kitchen RBAC & checkoutShopping', () {
    test('viewer blocked; member edits kitchen but cannot checkoutShopping', () {
      final now = DateTime(2026, 12, 16, 10, 0);
      final s = _cleanState(now: now, withClan: true);
      addTearDown(s.dispose);

      _addSpaceMember(
        s,
        space: AppSpace.family,
        id: 'm_kview',
        personId: 'p_kview',
        name: 'Cháu Xem',
        accessLevel: SpaceAccessLevel.viewer,
      );
      _addSpaceMember(
        s,
        space: AppSpace.family,
        id: 'm_kmem',
        personId: 'p_kmem',
        name: 'Thành Viên Bếp',
        accessLevel: SpaceAccessLevel.member,
      );

      final dish = s.saveDish(
        const KitchenDish(
          id: '',
          name: 'Canh chua',
          ingredients: ['Cà chua', 'Cá'],
        ),
      )!;
      final today = dateOnly(now);
      s.setDishes(today, 'toi', ['Canh chua']);
      s.addShoppingText('Cà chua 1kg');
      final item = s.pendingShopping.firstWhere((x) => x.name == 'Cà chua');
      s.toggleShoppingItem(item.id);
      expect(s.boughtShoppingItems.length, 1);

      // Viewer cannot mutate dishes, menu, or shopping list.
      s.setActingMember('m_kview');
      expect(s.canEditKitchen(), isFalse);
      expect(
        s.saveDish(const KitchenDish(id: '', name: 'Món lậu')),
        isNull,
      );
      s.removeDish(dish.id);
      expect(s.dishes.any((d) => d.id == dish.id), isTrue);
      s.setMealSlots(['sang']);
      expect(s.mealSlots, contains('toi'));
      s.setDishes(today, 'sang', ['Phở']);
      expect(s.dishesFor(today, 'sang'), isEmpty);
      s.setDishes(today, 'toi', const []);
      expect(s.dishesFor(today, 'toi'), ['Canh chua']);
      expect(s.copyLastWeekMenu(today), 0);
      expect(s.addShoppingText('Thịt bò'), 0);
      expect(s.addShoppingFromMenu(['Cá']), 0);
      s.toggleShoppingItem(item.id);
      expect(s.boughtShoppingItems.length, 1);
      s.updateShoppingItem(item.copyWith(name: 'Đổi tên'));
      expect(s.shoppingList.firstWhere((x) => x.id == item.id).name, 'Cà chua');
      s.removeShoppingItem(item.id);
      expect(s.shoppingList.any((x) => x.id == item.id), isTrue);
      s.clearBoughtShopping();
      expect(s.boughtShoppingItems.length, 1);
      expect(s.checkoutShopping(total: 50000), isNull);
      expect(s.boughtShoppingItems.length, 1);

      // Member can edit dishes/menu/shopping, but checkoutShopping must NOT
      // succeed AND must NOT delete bought items before returning null.
      s.setActingMember('m_kmem');
      expect(s.canEditKitchen(), isTrue);
      expect(s.canEditFinance(AppSpace.family), isFalse);
      expect(s.addShoppingText('Hành lá'), 1);
      final expCountBefore = s.expenses.length;
      expect(s.checkoutShopping(total: 80000), isNull);
      expect(s.expenses.length, expCountBefore);
      expect(s.boughtShoppingItems.any((x) => x.id == item.id), isTrue);

      // Admin checks out cleanly and records 'Sinh hoạt' expense.
      s.setActingMember(null);
      final exp = s.checkoutShopping(total: 80000, note: 'Chợ sáng');
      expect(exp, isNotNull);
      expect(exp!.category, 'Sinh hoạt');
      expect(s.boughtShoppingItems, isEmpty);
      expect(s.expenses.length, expCountBefore + 1);
    });

    testWidgets('senior device cannot mutate kitchen', (t) async {
      final now = DateTime(2026, 12, 16, 10, 0);
      final backend = MemoryBackend();
      final senior = await _pairSeniorDevice(t, backend, now: now);

      expect(senior.isSeniorAccount, isTrue);
      expect(senior.canEditKitchen(), isFalse);
      expect(
        senior.saveDish(const KitchenDish(id: '', name: 'Món senior')),
        isNull,
      );
      expect(senior.addShoppingText('Rau cải'), 0);
      expect(senior.checkoutShopping(total: 50000), isNull);
    });
  });

  group('Wave 6 Group 2: Kitchen data integrity, parser & DST', () {
    test('parseShoppingInput keeps decimal commas; IDs unique; custom categories & diet conflicts', () {
      final parsed = parseShoppingInput('1,5kg thịt bò, 2,5 lạng hành; trứng');
      expect(parsed.length, 3);
      expect(parsed[0].name, 'thịt bò');
      expect(parsed[0].quantity, '1,5kg');
      expect(parsed[1].name, 'hành');
      expect(parsed[1].quantity, '2,5 lạng');
      expect(parsed[2].name, 'trứng');

      final now = DateTime(2026, 12, 16, 11, 0);
      final s = _cleanState(now: now, withClan: true);
      addTearDown(s.dispose);

      // Unique IDs even under frozen hubNow clock.
      final dishIds = <String>{};
      for (var i = 0; i < 6; i++) {
        final d = s.saveDish(KitchenDish(id: '', name: 'Món thử $i'))!;
        dishIds.add(d.id);
      }
      expect(dishIds.length, 6);
      expect(s.saveDish(const KitchenDish(id: '', name: '   ')), isNull);

      s.addShoppingText('Cà rốt, Khoai tây, Tỏi');
      final shopIds = s.pendingShopping.map((e) => e.id).toSet();
      expect(shopIds.length, s.pendingShopping.length);

      // Custom category appears in shoppingByCategory; clan items isolated.
      final target = s.pendingShopping.first;
      s.updateShoppingItem(target.copyWith(category: 'Đồ cho mèo'));
      expect(
        s.shoppingByCategory.any((g) => g.category == 'Đồ cho mèo'),
        isTrue,
      );
      s.applyRemoteJson({
        'shoppingList': [
          const ShoppingItem(
            id: 'sh_clan_1',
            name: 'Hương trầm',
            spaceOwner: AppSpace.clan,
          ).toJson(),
          target.toJson(),
        ],
      });
      expect(
        s.pendingShopping.any((x) => x.id == 'sh_clan_1'),
        isFalse,
      );
      expect(
        s.shoppingByCategory.any(
          (g) => g.items.any((x) => x.id == 'sh_clan_1'),
        ),
        isFalse,
      );
      s.toggleShoppingItem('sh_clan_1');
      s.removeShoppingItem('sh_clan_1');
      expect(
        s.shoppingList.firstWhere((x) => x.id == 'sh_clan_1').bought,
        isFalse,
      );

      // Diet conflicts check segmented dishes without merging boundary words.
      s.setDietTags('fm_hoa', ['Kiêng cá']);
      s.saveDish(const KitchenDish(
        id: '',
        name: 'Thịt kho',
        ingredients: ['Thịt ba chỉ'],
      ));
      s.saveDish(const KitchenDish(
        id: '',
        name: 'Cá kho',
        ingredients: ['Cá trắm'],
      ));
      expect(s.dietConflictsForDishes(['Thịt kho']), isEmpty);
      expect(s.dietConflictsForDishes(['Cá kho']), isNotEmpty);

      // DST-safe weekStartOf and copyLastWeekMenu.
      final dstSunday = DateTime(2026, 3, 29, 23, 30);
      final monday = weekStartOf(dstSunday);
      expect(monday, DateTime(2026, 3, 23));
      final prevMonday = DateTime(monday.year, monday.month, monday.day - 7);
      s.setDishes(prevMonday, 'trua', ['Canh bí']);
      expect(s.copyLastWeekMenu(monday), 1);
      expect(s.dishesFor(monday, 'trua'), ['Canh bí']);
    });
  });

  group('Wave 6 Group 3: Shared Notes RBAC & canonical isolation', () {
    test('space RBAC, cross-space move prevention, canonical spaceOwner', () {
      final now = DateTime(2026, 12, 16, 12, 0);
      final s = _cleanState(now: now, withClan: true);
      addTearDown(s.dispose);

      _addSpaceMember(
        s,
        space: AppSpace.family,
        id: 'm_nview',
        personId: 'p_nview',
        name: 'Người xem',
        accessLevel: SpaceAccessLevel.viewer,
      );
      _addSpaceMember(
        s,
        space: AppSpace.family,
        id: 'm_nmem',
        personId: 'p_nmem',
        name: 'Thành viên nhà',
        accessLevel: SpaceAccessLevel.member,
      );
      _addSpaceMember(
        s,
        space: AppSpace.clan,
        id: 'm_cmem',
        personId: 'p_nmem',
        name: 'Thành viên họ',
        accessLevel: SpaceAccessLevel.member,
      );

      // Canonical spaceOwner in SharedNote.fromJson & addSharedNote.
      final parsedNote = SharedNote.fromJson({
        'id': 'n_raw_1',
        'title': 'Mã kho',
        'content': '1234',
        'updatedBy': 'Nguyễn An',
        'spaceOwner': 'personal',
      });
      expect(parsedNote.spaceOwner, 'PERSONAL');

      // Seed Family & Clan notes as admin.
      s.addSharedNote('Wi-Fi nhà', 'pass1234', spaceOwner: 'FAMILY');
      s.addSharedNote('Quy ước họ', 'Nội dung họ', spaceOwner: 'CLAN');
      final famNote =
          s.notesForSpace(AppSpace.family).firstWhere((n) => n.title == 'Wi-Fi nhà');
      final clanNote =
          s.notesForSpace(AppSpace.clan).firstWhere((n) => n.title == 'Quy ước họ');

      // Viewer: allowed in Personal, blocked in Family & Clan.
      s.setActingMember('m_nview');
      expect(s.canEditSharedNotes(AppSpace.personal), isTrue);
      expect(s.canEditSharedNotes(AppSpace.family), isFalse);
      expect(s.canEditSharedNotes(AppSpace.clan), isFalse);
      s.addSharedNote('Ghi chú cá nhân', 'Riêng', spaceOwner: 'PERSONAL');
      expect(
        s.notesForSpace(AppSpace.personal).any((n) => n.title == 'Ghi chú cá nhân'),
        isTrue,
      );
      s.addSharedNote('Lậu nhà', 'Không được', spaceOwner: 'FAMILY');
      expect(
        s.notesForSpace(AppSpace.family).any((n) => n.title == 'Lậu nhà'),
        isFalse,
      );
      s.removeSharedNote(famNote.id);
      expect(
        s.notesForSpace(AppSpace.family).any((n) => n.id == famNote.id),
        isTrue,
      );

      // Member: allowed in Family, blocked in Clan, cannot move across spaces.
      s.setActingMember('m_nmem');
      expect(s.canEditSharedNotes(AppSpace.family), isTrue);
      expect(s.canEditSharedNotes(AppSpace.clan), isFalse);
      s.addSharedNote('Ghi chú dòng họ', 'Không cho phép', spaceOwner: 'CLAN');
      expect(
        s.notesForSpace(AppSpace.clan).any((n) => n.title == 'Ghi chú dòng họ'),
        isFalse,
      );
      // Cannot move Family note -> Clan or Clan note -> Family.
      s.updateSharedNote(famNote.copyWith(spaceOwner: 'CLAN'));
      expect(
        s.notesForSpace(AppSpace.family).any((n) => n.id == famNote.id),
        isTrue,
      );
      s.updateSharedNote(clanNote.copyWith(spaceOwner: 'FAMILY'));
      expect(
        s.notesForSpace(AppSpace.clan).any((n) => n.id == clanNote.id),
        isTrue,
      );

      // Rejects blank title or empty body+wifiSsid.
      s.setActingMember(null);
      final famBefore = s.notesForSpace(AppSpace.family).length;
      s.addSharedNote('   ', 'Nội dung', spaceOwner: 'FAMILY');
      s.addSharedNote('Tiêu đề', '   ', spaceOwner: 'FAMILY');
      expect(s.notesForSpace(AppSpace.family).length, famBefore);
    });
  });

  group('Wave 6 Group 4: Tools splitAmounts & addSplit validation', () {
    test('splitAmounts handles NaN/Infinity/zero weights and remainder placement', () {
      // Non-finite and non-positive weights fallback safely to zero shares.
      final bad = splitAmounts(100000, [double.nan, double.infinity, -1, 0]);
      expect(bad, [0, 0, 0, 0]);

      // Zero weight at index 0 stays 0; tie-break remainder goes to first
      // positive-weight share (index 1), never to zero-weight index 0.
      final skewed = splitAmounts(100000, [0, 1, 2]);
      expect(skewed, [0, 33000, 67000]);
      final tied = splitAmounts(100000, [0, 1, 1, 1]);
      expect(tied, [0, 34000, 33000, 33000]);

      final now = DateTime(2026, 12, 16, 13, 0);
      final s = _cleanState(now: now);
      addTearDown(s.dispose);

      expect(s.addSplit(title: 'Test', total: 0, names: ['A']), isNull);
      expect(s.addSplit(title: 'Test', total: 100000, names: const []), isNull);
      expect(
        s.addSplit(title: 'Test', total: 100000, names: const [' ', '']),
        isNull,
      );

      // Deduplicates case-insensitively.
      final dedup = s.addSplit(
        title: 'Đi ăn',
        total: 100000,
        names: const ['An', ' an ', 'Bình'],
      )!;
      expect(dedup.shares.map((x) => x.name).toList(), ['An', 'Bình']);

      // Ignores non-finite / non-positive weight updates.
      s.setSplitWeight(dedup.id, 0, double.nan);
      s.setSplitWeight(dedup.id, 0, double.infinity);
      s.setSplitWeight(dedup.id, 0, -2);
      expect(s.splits.first.shares[0].weight, 1.0);
    });
  });

  group('Wave 6 Group 5: UI Widget Verification', () {
    testWidgets('Kitchen views gate edits for viewer & member vs admin checkout', (t) async {
      final now = DateTime(2026, 12, 16, 14, 0);
      final s = _cleanState(now: now);
      addTearDown(s.dispose);

      _addSpaceMember(
        s,
        space: AppSpace.family,
        id: 'm_uiview',
        personId: 'p_uiview',
        name: 'Người xem',
        accessLevel: SpaceAccessLevel.viewer,
      );
      _addSpaceMember(
        s,
        space: AppSpace.family,
        id: 'm_uimem',
        personId: 'p_uimem',
        name: 'Thành viên',
        accessLevel: SpaceAccessLevel.member,
      );

      s.saveDish(const KitchenDish(id: '', name: 'Canh bí'));
      s.addShoppingText('Thịt lợn');
      final sh = s.pendingShopping.first;
      s.toggleShoppingItem(sh.id);

      // Viewer: read-only MealPlanView, DishLibraryScreen, ShoppingListView.
      s.setActingMember('m_uiview');
      await t.pumpWidget(_wrapApp(s, const MealPlanView()));
      await t.pumpAndSettle();
      expect(find.text(appL10n.kitchenCopyLastWeek), findsNothing);
      expect(find.byIcon(Icons.shopping_cart_checkout_rounded), findsNothing);

      await t.pumpWidget(_wrapApp(s, const DishLibraryScreen()));
      await t.pumpAndSettle();
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.text(appL10n.kitchenAddDish), findsNothing);
      await t.tap(find.text('Canh bí'));
      await t.pumpAndSettle();
      expect(find.text(appL10n.commonEdit), findsNothing);
      expect(find.text(appL10n.kitchenDeleteDish), findsNothing);

      await t.pumpWidget(_wrapApp(s, const Scaffold(body: ShoppingListView())));
      await t.pumpAndSettle();
      expect(find.text(appL10n.kitchenAddItemsField), findsNothing);
      expect(find.text(appL10n.kitchenCheckout), findsNothing);
      expect(find.text(appL10n.kitchenClearOnly), findsNothing);

      // Member: sees quick-add & clear-only, NOT checkout button.
      s.setActingMember('m_uimem');
      await t.pumpWidget(_wrapApp(s, const Scaffold(body: ShoppingListView())));
      await t.pumpAndSettle();
      expect(find.text(appL10n.kitchenAddItemsField), findsOneWidget);
      expect(find.text(appL10n.kitchenClearOnly), findsOneWidget);
      expect(find.text(appL10n.kitchenCheckout), findsNothing);

      // Admin: sees checkout button.
      s.setActingMember(null);
      await t.pumpWidget(_wrapApp(s, const Scaffold(body: ShoppingListView())));
      await t.pumpAndSettle();
      expect(find.text(appL10n.kitchenCheckout), findsOneWidget);
    });

    testWidgets('Shared Notes autoLockMinutes==0 per-note unlock and viewer RBAC UI', (t) async {
      final now = DateTime(2026, 12, 16, 14, 15);
      final s = _cleanState(now: now);
      addTearDown(s.dispose);

      _addSpaceMember(
        s,
        space: AppSpace.family,
        id: 'm_nview_ui',
        personId: 'p_nview_ui',
        name: 'Người xem ghi chú',
        accessLevel: SpaceAccessLevel.viewer,
      );

      s.updateAppPin('1234');
      s.updateAppSettings(s.appSettings.copyWith(autoLockMinutes: 0));
      s.addSharedNote(
        'Mật khẩu két',
        'Secret Alpha 99',
        spaceOwner: 'FAMILY',
        isSensitive: true,
      );
      s.addSharedNote(
        'Mã cửa sau',
        'Secret Beta 88',
        spaceOwner: 'FAMILY',
        isSensitive: true,
      );

      t.view.physicalSize = const Size(1440, 900);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);

      await t.pumpWidget(
        _wrapApp(s, NotesModuleView(state: s), size: const Size(1440, 900)),
      );
      await t.pumpAndSettle();

      // Initially selected note ('Mã cửa sau', inserted last) starts locked.
      expect(find.text('Secret Beta 88'), findsNothing);
      expect(find.text(appL10n.notebookNoteUnlockToView), findsOneWidget);

      await t.tap(find.text(appL10n.notebookNoteUnlockToView));
      await t.pumpAndSettle();
      await t.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        '1234',
      );
      await t.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(FilledButton),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Secret Beta 88'), findsOneWidget);

      // Selecting another sensitive note prompts PIN again when autoLockMinutes == 0.
      await t.tap(find.text('Mật khẩu két').first);
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Secret Alpha 99'), findsNothing);

      // Cancel PIN dialog and verify secret remains hidden.
      await t.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextButton),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Secret Alpha 99'), findsNothing);
      expect(find.text('Secret Beta 88'), findsOneWidget);

      // Family viewer sees normal note content without add/edit/delete/pin controls.
      s.addSharedNote(
        'Ghi chú chung thường',
        'Nội dung đọc chung',
        spaceOwner: 'FAMILY',
      );
      s.setActingMember('m_nview_ui');
      await t.pumpWidget(
        _wrapApp(
          s,
          NotesModuleView(key: const ValueKey('viewer_notes'), state: s),
          size: const Size(1440, 900),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Nội dung đọc chung'), findsWidgets);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.text(appL10n.notebookNoteAdd), findsNothing);
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
      expect(find.byIcon(Icons.delete_outline_rounded), findsNothing);
      expect(find.byIcon(Icons.push_pin_outlined), findsNothing);
      expect(find.byIcon(Icons.push_pin_rounded), findsNothing);
    });

    testWidgets('showExamDetail hides Edit and Delete for viewer', (t) async {
      final now = DateTime(2026, 12, 16, 14, 30);
      final s = _cleanState(now: now);
      addTearDown(s.dispose);

      _addSpaceMember(
        s,
        space: AppSpace.family,
        id: 'm_exview',
        personId: 'p_exview',
        name: 'Người xem thi',
        accessLevel: SpaceAccessLevel.viewer,
      );
      s.setActingMember('m_exview');
      expect(s.canEditStudy(AppSpace.family), isFalse);

      const exam = ExamSchedule(
        id: 'ex_test_1',
        studentName: 'Bé Bắp',
        title: 'Thi Toán HK1',
        examDate: '20/12/2026',
        spaceOwner: AppSpace.family,
      );

      await t.pumpWidget(
        _wrapApp(
          s,
          Builder(
            builder: (ctx) => Center(
              child: FilledButton(
                onPressed: () => showExamDetail(ctx, s, exam),
                child: const Text('Mở thi'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Mở thi'));
      await t.pumpAndSettle();

      expect(find.text('Thi Toán HK1'), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
      expect(find.byIcon(Icons.delete_outline_rounded), findsNothing);
    });

    testWidgets('WheelScreen disables inputs while spinning and resolves winner', (t) async {
      final now = DateTime(2026, 12, 16, 15, 0);
      final s = _cleanState(now: now)..setWheelOptions(const ['Phở bò', 'Bún chả']);
      addTearDown(s.dispose);

      t.view.physicalSize = const Size(1440, 1000);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);

      await t.pumpWidget(
        _wrapApp(s, const WheelScreen(), size: const Size(1440, 1000)),
      );
      await t.pumpAndSettle();

      final spinBtn = find.text(appL10n.toolsSpin);
      await t.ensureVisible(spinBtn);
      await t.tap(spinBtn);
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));

      final field = t.widget<TextField>(
        find.byKey(const ValueKey('wheel_option_0')),
      );
      expect(field.enabled, isFalse);

      await t.pumpAndSettle();
      final fieldAfter = t.widget<TextField>(
        find.byKey(const ValueKey('wheel_option_0')),
      );
      expect(fieldAfter.enabled, isTrue);
      expect(
        find.text(appL10n.toolsResult('Phở bò')).evaluate().isNotEmpty ||
            find.text(appL10n.toolsResult('Bún chả')).evaluate().isNotEmpty,
        isTrue,
      );
    });

    testWidgets('SplitDetailScreen PopScope flushes pending _AdvancedField edit on pop', (t) async {
      final now = DateTime(2026, 12, 16, 15, 15);
      final s = _cleanState(now: now);
      addTearDown(s.dispose);
      final r = s.addSplit(title: 'Cà phê', total: 200000, names: ['An', 'Bình'])!;
      final navKey = GlobalKey<NavigatorState>();

      await t.pumpWidget(
        FamilyHubScope(
          state: s,
          child: MaterialApp(
            navigatorKey: navKey,
            theme: AppTheme.lightTheme,
            localizationsDelegates: kAppLocalizationsDelegates,
            supportedLocales: kAppSupportedLocales,
            locale: const Locale('vi'),
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () => openSplitDetail(ctx, r.id),
                    child: const Text('Mở chia tiền'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await t.tap(find.text('Mở chia tiền'));
      await t.pumpAndSettle();

      // Enter advance without tapping outside or submitting before popping.
      await t.enterText(find.byType(TextField).first, '150000');
      await t.pump();

      navKey.currentState!.pop();
      await t.pumpAndSettle();

      expect(s.splits.first.shares[0].advanced, 150000);
    });
  });
}
