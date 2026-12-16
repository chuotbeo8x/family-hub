import 'dart:async';
import 'dart:io';

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_clan_service.dart';
import 'package:family_hub/core/cloud/cloud_family_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/security/vault_crypto_service.dart';
import 'package:family_hub/core/security/vault_file_store_io.dart';
import 'package:family_hub/core/security/vault_key_storage.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/sync/sync_space.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:family_hub/features/onboarding/presentation/onboarding_screen.dart';
import 'package:family_hub/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Clock {
  DateTime now = DateTime.utc(2026, 12, 5, 10);
  DateTime call() => now;
}

class _QueueRemote implements RemoteStore {
  _QueueRemote(this._inner);
  final MemoryRemoteStore _inner;

  bool get offline => _inner.offline;
  set offline(bool v) {
    _inner.offline = v;
    if (!v && firestoreLike) {
      for (final ops in queued) {
        _inner.apply(ops, deviceId: _queuedBy);
        batches.add(ops);
        onLateDone?.call();
      }
      queued.clear();
    }
  }

  bool firestoreLike = false;
  void Function()? onQueued;
  void Function()? onLateDone;
  final List<List<RemoteOp>> queued = [];
  String _queuedBy = '';
  final List<List<RemoteOp>> batches = [];

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) async {
    if (offline && firestoreLike) {
      queued.add(ops);
      _queuedBy = deviceId;
      onQueued?.call();
      return;
    }
    await _inner.apply(ops, deviceId: deviceId);
    batches.add(ops);
  }

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) =>
      _inner.watch(collectionPath, filter: filter);

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String path, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) {
    if (offline && firestoreLike && !serverOnly) return Future.value({});
    return _inner.fetchAll(path, serverOnly: serverOnly, filter: filter);
  }

  @override
  Future<Map<String, dynamic>?> getDoc(String path, String id) =>
      _inner.getDoc(path, id);
}

class _Device {
  _Device(
    this.backend,
    this.id,
    this.clock, {
    FakeAuthService? auth,
    LocalKeyValueStore? store,
  })  : auth = auth ?? FakeAuthService(),
        store = store ?? MemoryKeyValueStore();

  final MemoryBackend backend;
  final String id;
  final _Clock clock;
  final FakeAuthService auth;
  final LocalKeyValueStore store;
  late FamilyHubState state;
  late _QueueRemote remote;
  late SyncEngine sync;
  late SyncEngine clanSync;
  late CloudFamilyService family;
  late CloudClanService clan;

  void fresh() {
    state = FamilyHubState(storage: store);
    _wire();
  }

  void withLocalBook({
    String? fullName,
    String? familyName,
    VaultCryptoService? cryptoService,
  }) {
    state = FamilyHubState(storage: store, cryptoService: cryptoService);
    state.completeOnboardingCreateNew(
      fullName: fullName ?? 'Người $id',
      familyName: familyName ?? 'Nhà $id',
    );
    _wire();
  }

  Future<void> reopen() async {
    state = FamilyHubState(storage: store);
    await state.loadFromStorage(enableFirstRunOnboarding: true);
    _wire();
  }

  void _wire() {
    remote = _QueueRemote(MemoryRemoteStore.client(backend, id));
    sync = SyncEngine(
      state: state,
      remote: remote,
      local: store,
      deviceId: id,
      pullRetryInterval: const Duration(milliseconds: 50),
    );
    clanSync = SyncEngine(
      state: state,
      remote: remote,
      local: store,
      deviceId: id,
      space: SyncSpaceConfig.clan(
        state,
        clanSide: () => state.spaceSettings(AppSpace.clan).clanSide,
      ),
      pullRetryInterval: const Duration(milliseconds: 50),
    );
    remote.onQueued = () {
      if (sync.status.value != SyncStatus.off) sync.reportQueued();
      if (clanSync.status.value != SyncStatus.off) clanSync.reportQueued();
    };
    remote.onLateDone = () {
      if (sync.status.value != SyncStatus.off) sync.reportLateDone();
      if (clanSync.status.value != SyncStatus.off) clanSync.reportLateDone();
    };
    family = CloudFamilyService(
      remote: remote,
      state: state,
      sync: sync,
      now: clock.call,
    );
    clan = CloudClanService(
      remote: remote,
      state: state,
      clanSync: clanSync,
      now: clock.call,
    );
  }

  CloudServices get services => CloudServices(
        auth: auth,
        family: family,
        sync: sync,
        clan: clan,
        clanSync: clanSync,
      );
}

Future<void> _settle(WidgetTester t, {bool Function()? until}) async {
  for (var i = 0; i < 40 && !(until?.call() ?? false); i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 50));
  }
  await t.pumpAndSettle();
}

Future<T> _await<T>(WidgetTester t, Future<T> future) async {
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
  await _settle(t, until: () => done);
  if (!done) fail('Chờ quá lâu');
  if (error != null) throw error!;
  return value;
}

Future<void> _stop(WidgetTester t, _Device d) async {
  await _await(t, d.clanSync.stop());
  await _await(t, d.sync.stop());
  await _await(t, d.state.flushPersistence());
  d.state.dispose();
}

Future<void> _tapText(
  WidgetTester t,
  String text, {
  bool Function()? until,
}) async {
  final f = find.text(text).last;
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await _settle(t, until: until);
}

Future<void> _pumpApp(WidgetTester t, _Device d, {Key? key}) async {
  await t.binding.setSurfaceSize(const Size(800, 1600));
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(
    FamilyHubApp(key: key, initialState: d.state, cloud: d.services),
  );
  await _settle(t);
}

Future<void> _unmountApp(WidgetTester t) async {
  await t.pumpWidget(const SizedBox.shrink());
  await _settle(t);
}

HouseholdTask _task(
  String id,
  String title, {
  AppSpace space = AppSpace.clan,
}) =>
    HouseholdTask(
      id: id,
      title: title,
      assignee: '',
      dueDate: '',
      spaceOwner: space,
    );

void main() {
  group('1. Khôi phục máy mới và mở lại app', () {
    testWidgets(
        'máy mới gắn cả 2 (nhà + họ) và mở lại app qua FamilyHubApp chạy cả sync và clanSync',
        (t) async {
      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final a = _Device(backend, 'A', clock)
        ..withLocalBook(fullName: 'Lê Văn A', familyName: 'Nhà Họ Lê');
      final ua = await _await(t, a.auth.signInWithGoogle());
      final fid = await _await(t, a.family.createFamily(ua));
      a.state.createClan(name: 'Họ Lê');
      a.state.genealogy.addMember(const ClanMember(
        id: 'p_root',
        name: 'Cụ Lê Tổ',
        relation: 'Cụ tổ',
        branch: 'Đại Tôn',
        generation: 1,
        side: 'PATERNAL',
      ));
      final cid = await _await(t, a.clan.createClan(ua));
      a.state.addTask(_task('t_fam_1', 'Việc nhà', space: AppSpace.family));
      a.state.addTask(_task('t_clan_1', 'Việc họ', space: AppSpace.clan));
      await _await(t, a.sync.flush());
      await _await(t, a.clanSync.flush());
      await _stop(t, a);

      // Máy mới hoàn toàn trống đăng nhập cùng tài khoản -> vào lại cả 2.
      final b = _Device(backend, 'B', clock)..fresh();
      final ub = await _await(t, b.auth.signInWithGoogle());
      expect(await _await(t, b.family.resumeFamily(ub)), isTrue);
      expect(await _await(t, b.clan.resumeClan(ub)), isTrue);
      b.state.completeOnboardingCloud();
      await _settle(t);

      expect(b.state.needsOnboarding, isFalse);
      expect(b.state.isCloudBound, isTrue);
      expect(b.state.isClanCloudBound, isTrue);
      expect(b.state.hasClan, isTrue);
      expect(b.sync.spaceId, fid);
      expect(b.clanSync.spaceId, cid);
      expect(b.sync.status.value, SyncStatus.synced);
      expect(b.clanSync.status.value, SyncStatus.synced);
      expect(b.state.tasks.map((x) => x.id), containsAll(['t_fam_1', 't_clan_1']));
      expect(b.state.genealogy.findMember('p_root')?.name, 'Cụ Lê Tổ');

      // Đóng app rồi mở lại bằng FamilyHubApp -> _resumeSync mở lại cả sync và clanSync.
      await _stop(t, b);
      await _await(t, b.reopen());
      addTearDown(() => _stop(t, b));

      await _pumpApp(t, b);
      await _settle(
        t,
        until: () =>
            b.sync.status.value == SyncStatus.synced &&
            b.clanSync.status.value == SyncStatus.synced,
      );
      expect(b.sync.spaceId, fid);
      expect(b.clanSync.spaceId, cid);
      expect(b.sync.status.value, SyncStatus.synced);
      expect(b.clanSync.status.value, SyncStatus.synced);
    });

    testWidgets(
        'máy mới chỉ gắn họ: myPersonId == cloudClanPersonId, gieo fullName, '
        'hasClan == true, egoMemberId == myClanPersonId với 0 localChanges, '
        'needsOnboarding == false, mở lại app và xử lý hết phiên',
        (t) async {
      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final a = _Device(backend, 'A', clock)
        ..withLocalBook(fullName: 'Trần Văn A', familyName: 'Nhà A');
      final ua = await _await(t, a.auth.signInWithGoogle());
      final aSelfPid = a.state.myPersonId;
      a.state.createClan(name: 'Họ Trần');
      a.state.genealogy.addMember(const ClanMember(
        id: 'p_tran_root',
        name: 'Cụ Trần Tổ',
        relation: 'Cụ tổ',
        branch: 'Chi 1',
        generation: 1,
        side: 'PATERNAL',
      ));
      a.state.addTask(_task('t_clan_only', 'Sửa nhà thờ'));
      final cid = await _await(t, a.clan.createClan(ua));
      await _await(t, a.clanSync.flush());
      await _stop(t, a);

      // Máy mới trống hoàn toàn (chỉ có họ, không có nhà).
      final b = _Device(backend, 'B', clock)..fresh();
      final ub = await _await(t, b.auth.signInWithGoogle());
      var localChangesCount = 0;
      final sub = b.state.localChanges.listen((_) => localChangesCount++);
      addTearDown(sub.cancel);

      expect(await _await(t, b.family.resumeFamily(ub)), isFalse);
      expect(await _await(t, b.clan.resumeClan(ub)), isTrue);
      b.state.completeOnboardingCloud();
      await _settle(t);

      expect(localChangesCount, 0);
      expect(b.state.isCloudBound, isFalse);
      expect(b.state.isClanCloudBound, isTrue);
      expect(b.state.isAnyCloudBound, isTrue);
      expect(b.state.cloudClanId, cid);
      expect(b.state.myPersonId, b.state.authAccount.cloudClanPersonId);
      expect(b.state.myClanPersonId, aSelfPid);
      expect(b.state.myPersonId, aSelfPid);
      expect(b.state.userProfile.fullName, 'Trần Văn A');
      expect(b.state.hasClan, isTrue);
      expect(b.state.genealogy.egoMemberId, b.state.myClanPersonId);
      expect(b.state.needsOnboarding, isFalse);
      expect(b.state.tasks.map((x) => x.id), contains('t_clan_only'));

      // Đóng app rồi mở lại khi chỉ gắn họ (còn phiên) -> chỉ clanSync chạy.
      await _stop(t, b);
      await _await(t, b.reopen());
      await _pumpApp(t, b, key: const ValueKey('clan_only_online'));
      await _settle(t, until: () => b.clanSync.status.value == SyncStatus.synced);

      expect(b.sync.status.value, SyncStatus.off);
      expect(b.clanSync.status.value, SyncStatus.synced);
      expect(b.clanSync.spaceId, cid);

      // Mở lại khi hết phiên (currentUser == null) -> báo hết phiên và không chạy clanSync.
      await _unmountApp(t);
      await _stop(t, b);
      await _await(t, b.auth.signOut());
      await _await(t, b.reopen());
      await _pumpApp(t, b, key: const ValueKey('clan_only_signed_out'));

      expect(b.state.cloudSessionExpired, isTrue);
      expect(b.clanSync.status.value, SyncStatus.off);
      expect(find.text('Bạn cần đăng nhập lại'), findsOneWidget);

      // Đăng nhập nhầm tài khoản khác -> vẫn giữ trạng thái hết phiên, không bật clanSync.
      await _await(
        t,
        b.auth.registerWithEmail(
          'wrong@example.com',
          'secret1',
          displayName: 'Người Khác',
        ),
      );
      await _settle(t);
      expect(b.state.cloudSessionExpired, isTrue);
      expect(b.clanSync.status.value, SyncStatus.off);

      // Đăng nhập đúng tài khoản -> tự nối lại clanSync.
      await _await(t, b.auth.signInWithGoogle());
      await _settle(t, until: () => b.clanSync.status.value == SyncStatus.synced);
      expect(b.state.cloudSessionExpired, isFalse);
      expect(b.clanSync.status.value, SyncStatus.synced);

      // Mở lại khi verifySession() trả false -> báo hết phiên và dừng clanSync.
      await _unmountApp(t);
      await _stop(t, b);
      await _await(t, b.reopen());
      b.auth.sessionExpired = true;
      await _pumpApp(t, b, key: const ValueKey('clan_only_verify_expired'));

      expect(b.state.cloudSessionExpired, isTrue);
      expect(b.clanSync.status.value, SyncStatus.off);
      expect(find.text('Bạn cần đăng nhập lại'), findsOneWidget);
      await _unmountApp(t);
      await _stop(t, b);
    });

    test('migrateSyncKeys chuyển đúng khoá cho cả cloudFamilyId và cloudClanId',
        () async {
      final from = MemoryKeyValueStore();
      final to = MemoryKeyValueStore();
      const fid = 'f_12345678901234567890';
      const cid = 'c_12345678901234567890';
      await from.writeJson('sync_device_id', {'id': 'd_saved'});
      await from.writeJson('sync_shadow_$fid', {'tasks': []});
      await from.writeJson('sync_member_name_$fid', {'name': 'Tên Nhà'});
      await from.writeJson('sync_shadow_$cid', {'clanPersons': []});
      await from.writeJson('sync_member_name_$cid', {'name': 'Tên Họ'});
      await from.writeJson('app_state_v1', {'activeSpace': 'clan'});

      await migrateSyncKeys(from, to, shadowIds: [fid, cid]);

      expect(await to.readJson('sync_device_id'), {'id': 'd_saved'});
      expect(await to.readJson('sync_shadow_$fid'), {'tasks': []});
      expect(await to.readJson('sync_member_name_$fid'), {'name': 'Tên Nhà'});
      expect(await to.readJson('sync_shadow_$cid'), {'clanPersons': []});
      expect(await to.readJson('sync_member_name_$cid'), {'name': 'Tên Họ'});
      expect(await from.readJson('sync_shadow_$fid'), isNull);
      expect(await from.readJson('sync_member_name_$fid'), isNull);
      expect(await from.readJson('sync_shadow_$cid'), isNull);
      expect(await from.readJson('sync_member_name_$cid'), isNull);
      expect(await from.readJson('app_state_v1'), {'activeSpace': 'clan'});

      // Hỗ trợ truyền tường minh cloudFamilyId và cloudClanId.
      final from2 = MemoryKeyValueStore();
      final to2 = MemoryKeyValueStore();
      await from2.writeJson('sync_shadow_$fid', {'v': 1});
      await from2.writeJson('sync_shadow_$cid', {'v': 2});
      await from2.writeJson('sync_member_name_$cid', {'name': 'Họ'});
      await migrateSyncKeys(
        from2,
        to2,
        cloudFamilyId: fid,
        cloudClanId: cid,
      );
      expect(await to2.readJson('sync_shadow_$fid'), {'v': 1});
      expect(await to2.readJson('sync_shadow_$cid'), {'v': 2});
      expect(await to2.readJson('sync_member_name_$cid'), {'name': 'Họ'});
      expect(await from2.readJson('sync_shadow_$fid'), isNull);
      expect(await from2.readJson('sync_shadow_$cid'), isNull);
      expect(await from2.readJson('sync_member_name_$cid'), isNull);
    });

    test('buildCloudServicesWith nối đủ clan, clanSync và migrate cả fid lẫn cid',
        () async {
      final appStore = MemoryKeyValueStore();
      final syncStore = MemoryKeyValueStore();
      final state = FamilyHubState(storage: appStore);
      const fid = 'f_11111111111111111111';
      const cid = 'c_22222222222222222222';
      state.bindCloudIdentity(
        uid: 'u1',
        personId: 'p1',
        level: SpaceAccessLevel.admin,
        familyId: fid,
      );
      state.bindCloudClan(
        uid: 'u1',
        clanId: cid,
        personId: 'p1',
        level: SpaceAccessLevel.admin,
      );
      await appStore.writeJson('sync_shadow_$fid', {'tasks': []});
      await appStore.writeJson('sync_shadow_$cid', {'clanPersons': []});
      await appStore.writeJson('sync_member_name_$cid', {'name': 'Nguyễn A'});

      final backend = MemoryBackend();
      final cloud = await buildCloudServicesWith(
        state: state,
        appStore: appStore,
        syncStore: syncStore,
        auth: FakeAuthService(),
        remoteFactory: (deviceId) => MemoryRemoteStore.client(backend, deviceId),
      );
      addTearDown(() async {
        await cloud.clanSync?.stop();
        await cloud.sync.stop();
        state.dispose();
      });

      expect(cloud.clan, isNotNull);
      expect(cloud.clanSync, isNotNull);
      expect(await syncStore.readJson('sync_shadow_$fid'), {'tasks': []});
      expect(await syncStore.readJson('sync_shadow_$cid'), {'clanPersons': []});
      expect(await syncStore.readJson('sync_member_name_$cid'),
          {'name': 'Nguyễn A'});
      expect(await appStore.readJson('sync_shadow_$fid'), isNull);
      expect(await appStore.readJson('sync_shadow_$cid'), isNull);
    });
  });

  group('2. FamilyHubApp dispose()', () {
    testWidgets('huỷ shell dừng cả sync và clanSync', (t) async {
      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final d = _Device(backend, 'A', clock)
        ..withLocalBook(fullName: 'Nguyễn An', familyName: 'Nhà An');
      final u = await _await(t, d.auth.signInWithGoogle());
      await _await(t, d.family.createFamily(u));
      d.state.createClan(name: 'Họ Nguyễn');
      await _await(t, d.clan.createClan(u));
      await _await(t, d.sync.stop());
      await _await(t, d.clanSync.stop());

      await _pumpApp(t, d);
      await _settle(
        t,
        until: () =>
            d.sync.status.value == SyncStatus.synced &&
            d.clanSync.status.value == SyncStatus.synced,
      );
      expect(d.sync.status.value, SyncStatus.synced);
      expect(d.clanSync.status.value, SyncStatus.synced);

      // Gỡ FamilyHubApp khỏi cây widget -> dispose() phải dừng cả hai engine.
      await t.pumpWidget(const SizedBox.shrink());
      await _settle(t);

      expect(d.sync.status.value, SyncStatus.off);
      expect(d.clanSync.status.value, SyncStatus.off);
      await _await(t, d.state.flushPersistence());
      d.state.dispose();
    });
  });

  group('3. signOutAndClear()', () {
    test(
        'xoá sạch cả hai không gian (shadow & memberName của fid/cid, Cá nhân, Két)',
        () async {
      final tempDir = Directory.systemTemp.createTempSync('fh_clan_signout_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final encFile = File('${tempDir.path}/vault.enc')
        ..writeAsBytesSync([1, 2, 3, 4]);
      final pageFile = File('${tempDir.path}/vault_p2.enc')
        ..writeAsBytesSync([5, 6, 7, 8]);

      final crypto = VaultCryptoService(
        keyStorage: MemoryVaultKeyStorage(),
        fileStore: IoVaultFileStore(directoryPath: tempDir.path),
      );
      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final a = _Device(backend, 'A', clock)
        ..withLocalBook(
          fullName: 'Phạm Văn A',
          familyName: 'Nhà Phạm',
          cryptoService: crypto,
        );
      final u = await a.auth.signInWithGoogle();
      final fid = await a.family.createFamily(u);
      a.state.createClan(name: 'Họ Phạm');
      final cid = await a.clan.createClan(u);
      addTearDown(() async {
        await a.clanSync.stop();
        await a.sync.stop();
        a.state.dispose();
      });

      a.state.addShoppingText('Rau muống');
      a.state.addTask(_task('t_fam', 'Lau nhà', space: AppSpace.family));
      a.state.addTask(_task('t_clan', 'Quét từ đường', space: AppSpace.clan));
      a.state.addTask(_task('t_pers', 'Đọc sách', space: AppSpace.personal));
      a.state.addSharedNote('Ghi chú riêng', 'Bí mật', spaceOwner: 'PERSONAL');
      a.state.addVaultDocument(VaultDocument(
        id: 'v_1',
        title: 'Hộ chiếu',
        type: 'Khác',
        encryptedSize: '1 KB',
        updatedAt: '05/12/2026',
        spaceOwner: 'PERSONAL',
        encryptedFilePath: encFile.path,
        pagePaths: [pageFile.path],
      ));
      a.state.updateAppPin('2468');
      await a.sync.flush();
      await a.clanSync.flush();
      await a.state.flushPersistence();
      await a.store.writeJson(FamilyHubState.demoStorageKey, {'demo': true});
      await a.store.writeJson('sync_member_name_$fid', {'name': 'Phạm Văn A'});
      await a.store.writeJson('sync_member_name_$cid', {'name': 'Phạm Văn A'});

      expect(await a.store.readJson('sync_shadow_$fid'), isNotNull);
      expect(await a.store.readJson('sync_shadow_$cid'), isNotNull);
      expect(await a.store.readJson('sync_member_name_$fid'), isNotNull);
      expect(await a.store.readJson('sync_member_name_$cid'), isNotNull);

      final serverFamBefore = await a.remote.fetchAll('families/$fid/tasks');
      final serverClanBefore = await a.remote.fetchAll('clans/$cid/tasks');
      final opsBefore = backend.opsApplied;
      var emitted = 0;
      final sub = a.state.localChanges.listen((_) => emitted++);

      await a.services.signOutAndClear();
      await sub.cancel();

      expect(emitted, 0);
      expect(a.sync.status.value, SyncStatus.off);
      expect(a.clanSync.status.value, SyncStatus.off);
      expect(await a.store.readJson('sync_shadow_$fid'), isNull);
      expect(await a.store.readJson('sync_shadow_$cid'), isNull);
      expect(await a.store.readJson('sync_member_name_$fid'), isNull);
      expect(await a.store.readJson('sync_member_name_$cid'), isNull);
      expect(await a.store.readJson(FamilyHubState.storageKey), isNull);
      expect(await a.store.readJson(FamilyHubState.demoStorageKey), isNull);
      expect(a.state.needsOnboarding, isTrue);
      expect(a.state.isCloudBound, isFalse);
      expect(a.state.isClanCloudBound, isFalse);
      expect(a.state.isAnyCloudBound, isFalse);
      expect(a.state.hasClan, isFalse);
      expect(a.state.authAccount.cloudUid, isNull);
      expect(a.state.cloudFamilyId, isNull);
      expect(a.state.cloudClanId, isNull);
      expect(a.state.tasks, isEmpty);
      expect(a.state.shoppingList, isEmpty);
      expect(a.state.sharedNotes, isEmpty);
      expect(a.state.vaultDocs, isEmpty);
      expect(a.state.appSettings.vaultPin, isEmpty);
      expect(a.state.appSettings.vaultPinInitialized, isFalse);
      expect(encFile.existsSync(), isFalse);
      expect(pageFile.existsSync(), isFalse);
      expect(a.state.genealogy.members, isEmpty);

      // Dữ liệu trên server không bị xoá.
      expect(backend.opsApplied, opsBefore);
      expect(await a.remote.fetchAll('families/$fid/tasks'), serverFamBefore);
      expect(await a.remote.fetchAll('clans/$cid/tasks'), serverClanBefore);
    });
  });

  group('4. Rời một bên vẫn mở & khôi phục được bên còn lại', () {
    testWidgets(
        'rời họ giữ nhà -> mở lại app vẫn chạy familySync và resumeFamily vẫn true',
        (t) async {
      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final a = _Device(backend, 'A', clock)
        ..withLocalBook(fullName: 'Admin A', familyName: 'Nhà A');
      final ua = await _await(t, a.auth.signInWithGoogle());
      await _await(t, a.family.createFamily(ua));
      a.state.createClan(name: 'Họ Vũ');
      await _await(t, a.clan.createClan(ua));
      final clanCode = await _await(t, a.clan.createClanInvite());
      addTearDown(() => _stop(t, a));

      final bAuth = FakeAuthService(fakeGoogleEmail: 'b@example.com');
      await _await(
          t, bAuth.registerWithEmail('s@example.com', 'secret1', displayName: 'S'));
      await _await(t, bAuth.signOut());
      final b = _Device(backend, 'B', clock, auth: bAuth)
        ..withLocalBook(fullName: 'Thành Viên B', familyName: 'Nhà B');
      final ub = await _await(t, b.auth.signInWithGoogle());
      final bFid = await _await(t, b.family.createFamily(ub));
      await _await(t, b.clan.joinClanWithCode(ub, clanCode));
      b.state.addTask(_task('t_b_fam_keep', 'Việc nhà B', space: AppSpace.family));
      await _await(t, b.sync.flush());

      await _await(t, b.clan.leaveClan());
      await _stop(t, b);

      // Mở lại B qua FamilyHubApp -> chỉ bật sync nhà.
      await _await(t, b.reopen());
      await _pumpApp(t, b);
      await _settle(t, until: () => b.sync.status.value == SyncStatus.synced);

      expect(b.state.isCloudBound, isTrue);
      expect(b.state.isClanCloudBound, isFalse);
      expect(b.sync.status.value, SyncStatus.synced);
      expect(b.sync.spaceId, bFid);
      expect(b.clanSync.status.value, SyncStatus.off);
      expect(b.state.tasks.map((x) => x.id), contains('t_b_fam_keep'));
      await _unmountApp(t);
      await _stop(t, b);

      // Máy mới đăng nhập cùng tài khoản B -> chỉ khôi phục nhà.
      final b2 = _Device(backend, 'B2', clock, auth: bAuth)..fresh();
      final ub2 = b2.auth.currentUser!;
      expect(await _await(t, b2.family.resumeFamily(ub2)), isTrue);
      expect(await _await(t, b2.clan.resumeClan(ub2)), isFalse);
      expect(b2.state.cloudFamilyId, bFid);
      await _stop(t, b2);
    });

    testWidgets(
        'rời nhà giữ họ -> mở lại app vẫn chạy clanSync và resumeClan vẫn true',
        (t) async {
      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final a = _Device(backend, 'A', clock)
        ..withLocalBook(fullName: 'Admin A', familyName: 'Nhà A');
      final ua = await _await(t, a.auth.signInWithGoogle());
      await _await(t, a.family.createFamily(ua));
      final famCode = await _await(t, a.family.createInviteCode());
      a.state.createClan(name: 'Họ Hoàng');
      final cid = await _await(t, a.clan.createClan(ua));
      final clanCode = await _await(t, a.clan.createClanInvite());
      addTearDown(() => _stop(t, a));

      final bAuth = FakeAuthService(fakeGoogleEmail: 'b@example.com');
      await _await(
          t, bAuth.registerWithEmail('s@example.com', 'secret1', displayName: 'S'));
      await _await(t, bAuth.signOut());
      final b = _Device(backend, 'B', clock, auth: bAuth)
        ..withLocalBook(fullName: 'Thành Viên B', familyName: 'Nhà B');
      final ub = await _await(t, b.auth.signInWithGoogle());
      await _await(t, b.family.joinWithCode(ub, famCode));
      await _await(t, b.clan.joinClanWithCode(ub, clanCode));
      a.state.addTask(_task('t_clan_keep', 'Việc họ giữ', space: AppSpace.clan));
      await _await(t, a.clanSync.flush());
      await _settle(t);

      await _await(t, b.family.leaveFamily());
      await _stop(t, b);

      // Mở lại B qua FamilyHubApp -> chỉ bật clanSync.
      await _await(t, b.reopen());
      await _pumpApp(t, b);
      await _settle(t, until: () => b.clanSync.status.value == SyncStatus.synced);

      expect(b.state.isCloudBound, isFalse);
      expect(b.state.isClanCloudBound, isTrue);
      expect(b.sync.status.value, SyncStatus.off);
      expect(b.clanSync.status.value, SyncStatus.synced);
      expect(b.clanSync.spaceId, cid);
      expect(b.state.tasks.map((x) => x.id), contains('t_clan_keep'));
      await _unmountApp(t);
      await _stop(t, b);

      // Máy mới đăng nhập cùng tài khoản B -> chỉ khôi phục họ.
      final b2 = _Device(backend, 'B2', clock, auth: bAuth)..fresh();
      final ub2 = b2.auth.currentUser!;
      expect(await _await(t, b2.family.resumeFamily(ub2)), isFalse);
      expect(await _await(t, b2.clan.resumeClan(ub2)), isTrue);
      expect(b2.state.cloudClanId, cid);
      await _stop(t, b2);
    });
  });

  group('5. Khởi động offline từ clan shadow trên máy', () {
    testWidgets(
        'mở app lúc mất mạng có shadow họ cũ: sửa việc họ được xếp hàng và gửi khi có mạng',
        (t) async {
      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final a = _Device(backend, 'A', clock)
        ..withLocalBook(fullName: 'Admin A', familyName: 'Nhà A');
      final ua = await _await(t, a.auth.signInWithGoogle());
      a.state.createClan(name: 'Họ Đinh');
      final cid = await _await(t, a.clan.createClan(ua));
      final code = await _await(t, a.clan.createClanInvite());
      addTearDown(() => _stop(t, a));

      final bAuth = FakeAuthService(fakeGoogleEmail: 'b@example.com');
      await _await(
          t, bAuth.registerWithEmail('s@example.com', 'secret1', displayName: 'S'));
      await _await(t, bAuth.signOut());
      final b = _Device(backend, 'B', clock, auth: bAuth)
        ..withLocalBook(fullName: 'Thành Viên B', familyName: 'Nhà B');
      final ub = await _await(t, b.auth.signInWithGoogle());
      await _await(t, b.clan.joinClanWithCode(ub, code));
      final mgrAuth = b.auth.currentUser!;
      await _await(t, a.clan.setMemberLevel(mgrAuth.uid, 'manager'));
      await _settle(t);
      expect(await b.store.readJson('sync_shadow_$cid'), isNotNull);

      // Đóng B rồi mở lại lúc mất mạng hoàn toàn.
      await _stop(t, b);
      await _await(t, b.reopen());
      b.remote.firestoreLike = true;
      b.remote.offline = true;
      addTearDown(() => _stop(t, b));

      await _pumpApp(t, b);
      expect(b.clanSync.status.value, SyncStatus.offline);

      // Thêm việc họ lúc mất mạng -> xếp hàng ngay nhờ shadow họ đã lưu.
      b.state.addTask(_task('t_clan_offline', 'Mua hương offline'));
      await _await(t, b.clanSync.flush());
      expect(
        b.remote.queued.expand((q) => q).map((op) => op.id),
        contains('t_clan_offline'),
      );
      expect(
        b.remote.queued.expand((q) => q).whereType<DeleteOp>(),
        isEmpty,
      );

      // Có mạng trở lại -> đồng bộ lên và máy A nhận được.
      b.remote.offline = false;
      await _await(t, b.clanSync.flush());
      await _settle(t);
      expect(b.clanSync.status.value, SyncStatus.synced);
      expect(a.state.tasks.map((x) => x.id), contains('t_clan_offline'));
    });
  });

  group('6. OnboardingScreen đăng nhập tài khoản có họ', () {
    testWidgets(
        'đăng nhập tài khoản chỉ có họ -> vào thẳng app qua completeOnboardingCloud()',
        (t) async {
      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final a = _Device(backend, 'A', clock)
        ..withLocalBook(fullName: 'Trần Văn An', familyName: 'Nhà A');
      final ua = await _await(t, a.auth.signInWithGoogle());
      final aSelfPid = a.state.myPersonId;
      a.state.createClan(name: 'Họ Trần');
      a.state.genealogy.addMember(const ClanMember(
        id: 'p_tran_to',
        name: 'Cụ Trần Tổ',
        relation: 'Cụ tổ',
        branch: 'Đại Tôn',
        generation: 1,
        side: 'PATERNAL',
      ));
      final cid = await _await(t, a.clan.createClan(ua));
      await _await(t, a.clanSync.flush());
      await _stop(t, a);

      // Máy mới ở màn chào (needsOnboarding == true), đăng nhập cùng tài khoản Google.
      final b = _Device(backend, 'B', clock)..fresh();
      addTearDown(() => _stop(t, b));
      await _pumpApp(t, b);

      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(b.state.needsOnboarding, isTrue);

      await _tapText(t, 'Bắt đầu');
      await _tapText(
        t,
        'Tiếp tục với Google',
        until: () => !b.state.needsOnboarding,
      );

      expect(b.state.needsOnboarding, isFalse);
      expect(b.state.isCloudBound, isFalse);
      expect(b.state.isClanCloudBound, isTrue);
      expect(b.state.hasClan, isTrue);
      expect(b.state.cloudClanId, cid);
      expect(b.state.myPersonId, b.state.authAccount.cloudClanPersonId);
      expect(b.state.myClanPersonId, aSelfPid);
      expect(b.state.userProfile.fullName, 'Trần Văn An');
      expect(b.state.genealogy.egoMemberId, b.state.myClanPersonId);
      expect(b.state.genealogy.findMember('p_tran_to')?.name, 'Cụ Trần Tổ');
      expect(b.clanSync.status.value, SyncStatus.synced);
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(find.text('Hôm nay'), findsWidgets);
      expect(t.takeException(), isNull);
    });

    testWidgets(
        'đăng nhập tài khoản có cả nhà lẫn họ -> vào cả nhà lẫn họ và hoàn tất onboarding',
        (t) async {
      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final a = _Device(backend, 'A', clock)
        ..withLocalBook(fullName: 'Lê Văn Hùng', familyName: 'Nhà Họ Lê');
      final ua = await _await(t, a.auth.signInWithGoogle());
      final fid = await _await(t, a.family.createFamily(ua));
      a.state.createClan(name: 'Họ Lê');
      a.state.genealogy.addMember(const ClanMember(
        id: 'p_le_to',
        name: 'Cụ Lê Tổ',
        relation: 'Cụ tổ',
        branch: 'Đại Tôn',
        generation: 1,
        side: 'PATERNAL',
      ));
      final cid = await _await(t, a.clan.createClan(ua));
      await _await(t, a.sync.flush());
      await _await(t, a.clanSync.flush());
      await _stop(t, a);

      final b = _Device(backend, 'B', clock)..fresh();
      addTearDown(() => _stop(t, b));
      await _pumpApp(t, b);

      await _tapText(t, 'Bắt đầu');
      await _tapText(
        t,
        'Tiếp tục với Google',
        until: () => !b.state.needsOnboarding,
      );

      expect(b.state.needsOnboarding, isFalse);
      expect(b.state.isCloudBound, isTrue);
      expect(b.state.isClanCloudBound, isTrue);
      expect(b.state.cloudFamilyId, fid);
      expect(b.state.cloudClanId, cid);
      expect(b.state.hasClan, isTrue);
      expect(b.state.genealogy.findMember('p_le_to')?.name, 'Cụ Lê Tổ');
      expect(b.sync.status.value, SyncStatus.synced);
      expect(b.clanSync.status.value, SyncStatus.synced);
      expect(find.text('Đã vào lại nhà Nhà Họ Lê'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets(
        'T11-M2: resumeClan ném lỗi khi found == null thì giữ ở màn chào và báo lỗi; '
        'khi found != null thì vẫn vào nhà kèm cảnh báo nhẹ', (t) async {
      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);

      // 1) Tài khoản chỉ có họ (found == null)
      final a = _Device(backend, 'A', clock)
        ..withLocalBook(fullName: 'Trần Văn A', familyName: 'Nhà A');
      final ua = await _await(t, a.auth.signInWithGoogle());
      a.state.createClan(name: 'Họ Trần');
      await _await(t, a.clan.createClan(ua));
      await _stop(t, a);

      final b = _Device(backend, 'B', clock)..fresh();
      final bFailServices = CloudServices(
        auth: b.auth,
        family: b.family,
        sync: b.sync,
        clan: CloudClanService(
          remote: _ClanResumeFailRemote(b.remote),
          state: b.state,
          clanSync: b.clanSync,
          now: clock.call,
        ),
        clanSync: b.clanSync,
      );
      addTearDown(() => _stop(t, b));
      await t.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        FamilyHubApp(initialState: b.state, cloud: bFailServices),
      );
      await _settle(t);

      await _tapText(t, 'Bắt đầu');
      await _tapText(t, 'Tiếp tục với Google');

      expect(b.state.needsOnboarding, isTrue);
      expect(b.state.isClanCloudBound, isFalse);
      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(find.text('Chưa làm được. Thử lại sau.'), findsOneWidget);

      // 2) Tài khoản có cả nhà và họ (found != null) nhưng resumeClan ném lỗi -> vẫn vào nhà
      final cAuth = FakeAuthService(fakeGoogleEmail: 'c@example.com');
      await _await(
          t, cAuth.registerWithEmail('c1@example.com', 'secret1', displayName: 'C1'));
      await _await(t, cAuth.signOut());
      final c = _Device(backend, 'C', clock, auth: cAuth)
        ..withLocalBook(fullName: 'Lê Văn C', familyName: 'Nhà Họ Lê C');
      final uc = await _await(t, c.auth.signInWithGoogle());
      final fidC = await _await(t, c.family.createFamily(uc));
      c.state.createClan(name: 'Họ Lê C');
      await _await(t, c.clan.createClan(uc));
      await _stop(t, c);
      await _await(t, cAuth.signOut());

      final d = _Device(backend, 'D', clock, auth: cAuth)..fresh();
      final dFailServices = CloudServices(
        auth: d.auth,
        family: d.family,
        sync: d.sync,
        clan: CloudClanService(
          remote: _ClanResumeFailRemote(d.remote),
          state: d.state,
          clanSync: d.clanSync,
          now: clock.call,
        ),
        clanSync: d.clanSync,
      );
      addTearDown(() => _stop(t, d));
      await t.pumpWidget(
        FamilyHubApp(
          key: const ValueKey('resume_fail_with_family'),
          initialState: d.state,
          cloud: dFailServices,
        ),
      );
      await _settle(t);

      await _tapText(t, 'Bắt đầu');
      await _tapText(
        t,
        'Tiếp tục với Google',
        until: () => !d.state.needsOnboarding,
      );

      expect(d.state.needsOnboarding, isFalse);
      expect(d.state.isCloudBound, isTrue);
      expect(d.state.cloudFamilyId, fidC);
      expect(d.state.isClanCloudBound, isFalse);
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(
        find.text('Đã vào gia đình, nhưng chưa tải được dòng họ lúc này.'),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    });
  });
}

class _ClanResumeFailRemote implements RemoteStore {
  _ClanResumeFailRemote(this._inner);
  final RemoteStore _inner;

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) =>
      _inner.apply(ops, deviceId: deviceId);

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) =>
      _inner.watch(collectionPath, filter: filter);

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String path, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) =>
      _inner.fetchAll(path, serverOnly: serverOnly, filter: filter);

  @override
  Future<Map<String, dynamic>?> getDoc(String path, String id) {
    if (path.startsWith('clans/') && path.endsWith('/members')) {
      return Future.error(StateError('Không tải được dòng họ'));
    }
    return _inner.getDoc(path, id);
  }
}
