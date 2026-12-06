import 'dart:async';
import 'dart:typed_data';

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/media/cloud_media_service.dart';
import 'package:family_hub/core/media/media_compress_service.dart';
import 'package:family_hub/core/media/media_local_cache.dart';
import 'package:family_hub/core/media/media_pick_helper.dart';
import 'package:family_hub/core/media/media_refs.dart';
import 'package:family_hub/core/media/memory_storage_backend.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:family_hub/core/widgets/hub_remote_image.dart';
import 'package:family_hub/features/appliances/presentation/appliance_screens.dart';
import 'package:family_hub/features/care/presentation/care_screens.dart';
import 'package:family_hub/features/clan_fund/presentation/clan_fund_screen.dart';
import 'package:family_hub/features/education/presentation/education_screens.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:family_hub/features/genealogy/presentation/genealogy_dual_view.dart';
import 'package:family_hub/features/members/presentation/member_profile_screen.dart';
import 'package:family_hub/features/notebook/presentation/heritage_module_view.dart';
import 'package:family_hub/features/scholarship/presentation/scholarship_screens.dart';
import 'package:family_hub/features/settings/presentation/settings_screen.dart';
import 'package:family_hub/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

Uint8List _makePng({int width = 1200, int height = 800, int r = 210}) {
  final image = img.Image(width: width, height: height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      image.setPixelRgb(x, y, r, 110, 60);
    }
  }
  return Uint8List.fromList(img.encodePng(image));
}

Future<void> _settle(WidgetTester t, {bool Function()? until}) async {
  for (var i = 0; i < 60 && !(until?.call() ?? false); i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 40));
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
  await _settle(t, until: () => done);
  if (!done) fail('Chờ bất đồng bộ quá lâu');
  if (error != null) throw error!;
  return value;
}

class _Clock {
  DateTime now = DateTime.utc(2026, 12, 6, 8);
  DateTime call() => now;
}

class _RulesRemote implements RemoteStore {
  _RulesRemote(this._inner, {this.onUpsert});

  final MemoryRemoteStore _inner;
  final void Function(UpsertOp op)? onUpsert;

  bool get offline => _inner.offline;
  set offline(bool value) => _inner.offline = value;

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) async {
    await _inner.apply(ops, deviceId: deviceId);
    for (final op in ops) {
      if (op is UpsertOp) onUpsert?.call(op);
    }
  }

  @override
  Stream<List<RemoteChange>> watch(String path, {QueryFilter? filter}) =>
      _inner.watch(path, filter: filter);

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String path, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) =>
      _inner.fetchAll(path, serverOnly: serverOnly, filter: filter);

  @override
  Future<Map<String, dynamic>?> getDoc(String path, String id) =>
      _inner.getDoc(path, id);
}

Future<CloudServices> _makeCloud({
  required FamilyHubState state,
  required MemoryKeyValueStore appStore,
  required MemoryKeyValueStore syncStore,
  required FakeAuthService auth,
  required MemoryBackend backend,
  required MemoryStorageBackend storage,
  required MemoryMediaLocalCache cache,
  required String deviceId,
  _Clock? clock,
  void Function(UpsertOp op)? onUpsert,
}) =>
    buildCloudServicesWith(
      state: state,
      appStore: appStore,
      syncStore: syncStore,
      auth: auth,
      storageBackend: storage,
      mediaCache: cache,
      remoteFactory: (id) => _RulesRemote(
        MemoryRemoteStore.client(backend, deviceId),
        onUpsert: onUpsert,
      ),
    );

Widget _wrapApp({
  required FamilyHubState state,
  CloudServices? cloud,
  required Widget child,
}) {
  Widget tree = FamilyHubScope(
    state: state,
    child: MaterialApp(home: child),
  );
  if (cloud != null) {
    tree = CloudScope(services: cloud, child: tree);
  }
  return tree;
}

void main() {
  tearDown(() {
    MediaPickHelper.testPickerOverride = null;
  });

  group('Ảnh đại diện (Lựa chọn A) & Phân quyền Senior', () {
    testWidgets(
      'đổi ảnh đại diện trong Hồ sơ nén 512px, đồng bộ families/ và chép bản riêng sang portraitPath dòng họ cho người họ khác nhà đọc được',
      (t) async {
        final clock = _Clock();
        final backend = MemoryBackend(clock: clock.call);
        final cacheA = MemoryMediaLocalCache();
        final cacheB = MemoryMediaLocalCache();
        final authA = FakeAuthService();
        final authB = FakeAuthService();
        await _awaitFuture(
          t,
          authB.registerWithEmail('other@example.com', 'secret123',
              displayName: 'Người Họ Khác Nhà'),
        );

        final stateA = FamilyHubState(storage: MemoryKeyValueStore())
          ..completeOnboardingCreateNew(
            fullName: 'Nguyễn An',
            familyName: 'Nhà An',
          )
          ..createClan(name: 'Họ Nguyễn');
        final stateB = FamilyHubState(storage: MemoryKeyValueStore())
          ..completeOnboardingCreateNew(
            fullName: 'Trần Bình',
            familyName: 'Nhà Khác',
          );

        late MemoryStorageBackend storage;
        // Mô phỏng luật Storage: người họ B (không ở F1) bị từ chối đọc families/f_...
        var activeReaderUid = '';
        String? fid;
        storage = MemoryStorageBackend(
          shouldRejectUnauthorized: (path, op) =>
              op == 'get' &&
              activeReaderUid == 'uid_b' &&
              fid != null &&
              path.startsWith('families/$fid/'),
        );

        final userA = await _awaitFuture(t, authA.signInWithGoogle());
        final userB = authB.currentUser!;

        final cloudA = await _awaitFuture(
          t,
          _makeCloud(
            state: stateA,
            appStore: MemoryKeyValueStore(),
            syncStore: MemoryKeyValueStore(),
            auth: authA,
            backend: backend,
            storage: storage,
            cache: cacheA,
            deviceId: 'DEV_A',
            clock: clock,
          ),
        );
        final cloudB = await _awaitFuture(
          t,
          _makeCloud(
            state: stateB,
            appStore: MemoryKeyValueStore(),
            syncStore: MemoryKeyValueStore(),
            auth: authB,
            backend: backend,
            storage: storage,
            cache: cacheB,
            deviceId: 'DEV_B',
            clock: clock,
          ),
        );
        addTearDown(() async {
          await _awaitFuture(t, cloudA.sync.stop());
          await _awaitFuture(t, cloudA.clanSync?.stop() ?? Future.value());
          await _awaitFuture(t, cloudB.sync.stop());
          await _awaitFuture(t, cloudB.clanSync?.stop() ?? Future.value());
          stateA.dispose();
          stateB.dispose();
        });

        fid = await _awaitFuture(t, cloudA.family.createFamily(userA));
        final cid = await _awaitFuture(t, cloudA.clan!.createClan(userA));
        final clanCode = await _awaitFuture(t, cloudA.clan!.createClanInvite());
        await _awaitFuture(t, cloudB.clan!.joinClanWithCode(userB, clanCode));
        await _settle(t);

        await t.binding.setSurfaceSize(const Size(800, 1600));
        addTearDown(() => t.binding.setSurfaceSize(null));

        final bigAvatarPng = _makePng(width: 1200, height: 800, r: 190);
        MediaPickHelper.testPickerOverride = ({
          required ImageSource source,
          required bool multi,
        }) async =>
            [bigAvatarPng];

        await t.pumpWidget(
          _wrapApp(
            state: stateA,
            cloud: cloudA,
            child: const SettingsScreen(initialTab: 1),
          ),
        );
        await _settle(t);

        // Mở form Sửa hồ sơ cá nhân, chọn ảnh đại diện và lưu.
        await t.tap(find.byTooltip('Sửa hồ sơ'));
        await _settle(t);
        await t.tap(find.text('Chọn ảnh'));
        await _settle(t);
        await t.tap(find.text('Lưu hồ sơ'));
        await _settle(t);
        await _awaitFuture(t, cloudA.sync.flush());
        await _awaitFuture(t, cloudA.clanSync!.flush());
        await _settle(t);

        final famRef = stateA.userProfile.avatarPath;
        expect(famRef, isNotNull);
        expect(isStorageRef(famRef), isTrue);
        final famPath = extractStoragePath(famRef!);
        expect(famPath, startsWith('families/$fid/media/avatars/${stateA.myPersonId}/'));
        expect(storage.contains(famPath), isTrue);

        // Kiểm tra nén tối đa 512px.
        final famBytes = await _awaitFuture(t, storage.getBytes(famPath));
        final decodedFam = img.decodeJpg(famBytes!)!;
        expect(decodedFam.width, 512);
        expect(decodedFam.height, 341);

        // PersonRecord & SpaceMember Gia đình mang đúng ref Gia đình.
        expect(stateA.personForId(stateA.myPersonId)?.avatarPath, famRef);
        expect(
          stateA
              .spaceSettings(AppSpace.family)
              .members
              .firstWhere((m) => m.effectivePersonId == stateA.myPersonId)
              .avatarPath,
          famRef,
        );

        // Lựa chọn A: Cây Dòng họ mang bản chép riêng dưới clans/{cid}/media/genealogy/{myClanPersonId}/...
        final clanPid = stateA.myClanPersonId;
        final clanPortrait = stateA.genealogy.findMember(clanPid)?.portraitPath;
        expect(clanPortrait, isNotNull);
        expect(isStorageRef(clanPortrait), isTrue);
        expect(clanPortrait, isNot(famRef));
        final clanPath = extractStoragePath(clanPortrait!);
        expect(clanPath, startsWith('clans/$cid/media/genealogy/$clanPid/'));
        expect(storage.contains(clanPath), isTrue);

        // Người B ở họ C1 nhưng KHÔNG ở nhà F1 vẫn đọc được ảnh của A trên cây họ!
        activeReaderUid = 'uid_b';
        final treeMemberOnB = stateB.genealogy.findMember(clanPid);
        expect(treeMemberOnB?.portraitPath, clanPortrait);
        final bytesOnB = await _awaitFuture(
          t,
          cloudB.media!.resolveBytes(clanPortrait),
        );
        expect(bytesOnB, isNotNull);
        expect(bytesOnB, isNotEmpty);

        // Không được phép dùng ref families/ trên B.
        expect(
          () => cloudB.media!.resolveBytes(famRef),
          returnsNormally,
        );
        expect(await _awaitFuture(t, cloudB.media!.resolveBytes(famRef)), isNull);
        activeReaderUid = '';

        // PersonMonogramAvatar dùng HubRemoteImage khi có avatarPath và monogram khi rỗng.
        await t.pumpWidget(
          _wrapApp(
            state: stateA,
            cloud: cloudA,
            child: Column(
              children: [
                PersonMonogramAvatar(name: 'Nguyễn An', avatarPath: famRef),
                const PersonMonogramAvatar(name: 'Trần Bình'),
              ],
            ),
          ),
        );
        await _settle(t);
        expect(find.byType(Image), findsOneWidget);
        expect(find.text('TB'), findsOneWidget);

        // Mở MemberProfileScreen và xoá ảnh đại diện -> xoá ở cả Gia đình lẫn Dòng họ.
        await t.pumpWidget(
          _wrapApp(
            state: stateA,
            cloud: cloudA,
            child: MemberProfileScreen(personId: stateA.myPersonId),
          ),
        );
        await _settle(t);
        expect(find.text('Xoá ảnh'), findsOneWidget);
        await t.tap(find.text('Xoá ảnh'));
        await _settle(t);

        expect(stateA.userProfile.avatarPath, isNull);
        expect(stateA.personForId(stateA.myPersonId)?.avatarPath, isNull);
        expect(stateA.genealogy.findMember(clanPid)?.portraitPath, isNull);
      },
    );

    testWidgets(
      'chặn đổi/xoá ảnh đại diện khi cloudLevel == senior trên UI và state',
      (t) async {
        final state = FamilyHubState(storage: MemoryKeyValueStore())
          ..completeOnboardingCreateNew(
            fullName: 'Bà Nội',
            familyName: 'Nhà Nội',
          );
        state.bindCloudIdentity(
          uid: 'senior_uid',
          personId: state.myPersonId,
          level: SpaceAccessLevel.viewer,
          familyId: 'fam_sen',
          cloudLevel: 'senior',
        );
        addTearDown(state.dispose);

        // Thử đổi avatar qua updateUserProfile bị chặn.
        state.updateUserProfile(
          state.userProfile.copyWith(
            avatarPath: 'storage:families/fam_sen/media/avatars/p/hack.jpg',
          ),
        );
        expect(state.userProfile.avatarPath, isNull);

        await t.binding.setSurfaceSize(const Size(800, 1600));
        addTearDown(() => t.binding.setSurfaceSize(null));

        // Trong Settings -> Hồ sơ cá nhân, senior không thấy nút chọn/chụp/đổi/xoá ảnh.
        await t.pumpWidget(
          _wrapApp(
            state: state,
            child: const SettingsScreen(initialTab: 1),
          ),
        );
        await _settle(t);
        await t.tap(find.byTooltip('Sửa hồ sơ'));
        await _settle(t);
        expect(find.text('Chọn ảnh'), findsNothing);
        expect(find.text('Chụp ảnh'), findsNothing);
        expect(find.text('Đổi ảnh'), findsNothing);

        // Trên MemberProfileScreen, senior không thấy nút Đổi ảnh/Chọn ảnh.
        await t.pumpWidget(
          _wrapApp(
            state: state,
            child: MemberProfileScreen(personId: state.myPersonId),
          ),
        );
        await _settle(t);
        expect(find.text('Chọn ảnh'), findsNothing);
        expect(find.text('Đổi ảnh'), findsNothing);
      },
    );

    testWidgets(
      'member thường tự đổi avatar đồng bộ lên members/{uid}.avatarPath và persons sang máy Quản trị & máy thứ hai',
      (t) async {
        final clock = _Clock();
        final backend = MemoryBackend(clock: clock.call);
        final storage = MemoryStorageBackend();

        final authAdmin = FakeAuthService();
        final authMem = FakeAuthService();
        final adminUser = await _awaitFuture(t, authAdmin.signInWithGoogle());
        await _awaitFuture(
          t,
          authMem.registerWithEmail('mem@example.com', 'secret123',
              displayName: 'Thành Viên B'),
        );
        final memUser = authMem.currentUser!;

        final adminState = FamilyHubState(storage: MemoryKeyValueStore())
          ..completeOnboardingCreateNew(
              fullName: 'Quản Trị', familyName: 'Nhà A');
        final memState1 = FamilyHubState(storage: MemoryKeyValueStore())
          ..completeOnboardingCreateNew(
              fullName: 'Thành Viên B', familyName: 'Nhà B');
        final memState2 = FamilyHubState(storage: MemoryKeyValueStore());

        final adminCloud = await _awaitFuture(
          t,
          _makeCloud(
            state: adminState,
            appStore: MemoryKeyValueStore(),
            syncStore: MemoryKeyValueStore(),
            auth: authAdmin,
            backend: backend,
            storage: storage,
            cache: MemoryMediaLocalCache(),
            deviceId: 'ADM',
            clock: clock,
          ),
        );
        final memCloud1 = await _awaitFuture(
          t,
          _makeCloud(
            state: memState1,
            appStore: MemoryKeyValueStore(),
            syncStore: MemoryKeyValueStore(),
            auth: authMem,
            backend: backend,
            storage: storage,
            cache: MemoryMediaLocalCache(),
            deviceId: 'MEM1',
            clock: clock,
          ),
        );
        final memCloud2 = await _awaitFuture(
          t,
          _makeCloud(
            state: memState2,
            appStore: MemoryKeyValueStore(),
            syncStore: MemoryKeyValueStore(),
            auth: authMem,
            backend: backend,
            storage: storage,
            cache: MemoryMediaLocalCache(),
            deviceId: 'MEM2',
            clock: clock,
          ),
        );
        addTearDown(() async {
          await _awaitFuture(t, adminCloud.sync.stop());
          await _awaitFuture(t, memCloud1.sync.stop());
          await _awaitFuture(t, memCloud2.sync.stop());
          adminState.dispose();
          memState1.dispose();
          memState2.dispose();
        });

        final fid = await _awaitFuture(t, adminCloud.family.createFamily(adminUser));
        final code = await _awaitFuture(t, adminCloud.family.createInviteCode());
        await _awaitFuture(t, memCloud1.family.joinWithCode(memUser, code));
        await _settle(t);

        final memPid = memState1.myPersonId;
        final avRef = await _awaitFuture(
          t,
          memCloud1.media!.stageImage(
            rawBytes: _makePng(width: 600, height: 600),
            spaceScope: 'family',
            spaceId: fid,
            category: 'avatars',
            recordId: memPid,
            fieldName: 'avatarPath',
            maxLongEdge: MediaCompressService.avatarMaxLongEdge,
          ),
        );
        memState1.updateUserProfile(
          memState1.userProfile.copyWith(avatarPath: avRef),
        );
        await _awaitFuture(t, memCloud1.sync.flush());
        await _settle(t);

        // Quản trị thấy ngay trên cả SpaceMember và PersonRecord.
        expect(adminState.personForId(memPid)?.avatarPath, avRef);
        expect(
          adminState
              .spaceSettings(AppSpace.family)
              .members
              .firstWhere((m) => m.effectivePersonId == memPid)
              .avatarPath,
          avRef,
        );

        // Máy thứ hai của member B đăng nhập nhận đúng avatarPath từ members/{uid} / persons.
        expect(await _awaitFuture(t, memCloud2.family.resumeFamily(memUser)), isTrue);
        await _settle(t);
        expect(memState2.userProfile.avatarPath, avRef);
        expect(memState2.personForId(memPid)?.avatarPath, avRef);
      },
    );
  });

  group('7 màn ảnh UI + Minor T3 + FundEntry bất biến + Undo + Promotion', () {
    testWidgets(
      'GenealogyDualView chọn portrait 512px & burialPhoto 1600px, Minor T3 tự flush khi clanSync đang ở SyncStatus.synced đẩy xong clanPersons',
      (t) async {
        final clock = _Clock();
        final backend = MemoryBackend(clock: clock.call);
        final appStore = MemoryKeyValueStore();
        final syncStore = MemoryKeyValueStore();
        final cache = MemoryMediaLocalCache();
        final auth = FakeAuthService();
        final state = FamilyHubState(storage: appStore)
          ..completeOnboardingCreateNew(
              fullName: 'Nguyễn Hùng', familyName: 'Nhà Hùng')
          ..createClan(name: 'Họ Nguyễn');
        final user = await _awaitFuture(t, auth.signInWithGoogle());

        final syncedPersonIds = <String>{};
        final storage = MemoryStorageBackend(
          shouldRejectUnauthorized: (path, op) {
            if (op == 'put' && path.contains('/media/genealogy/')) {
              final parts = path.split('/');
              final idx = parts.indexOf('genealogy');
              if (idx != -1 && idx + 1 < parts.length) {
                final pid = parts[idx + 1];
                return !syncedPersonIds.contains(pid);
              }
            }
            return false;
          },
        );
        final cloud = await _awaitFuture(
          t,
          _makeCloud(
            state: state,
            appStore: appStore,
            syncStore: syncStore,
            auth: auth,
            backend: backend,
            storage: storage,
            cache: cache,
            deviceId: 'GEN_DEV',
            clock: clock,
            onUpsert: (op) {
              if (op.path.endsWith('/clanPersons')) {
                syncedPersonIds.add(op.id);
              }
            },
          ),
        );
        final cid = await _awaitFuture(t, cloud.clan!.createClan(user));

        await t.binding.setSurfaceSize(const Size(800, 1600));
        addTearDown(() => t.binding.setSurfaceSize(null));

        await t.pumpWidget(
          FamilyHubApp(initialState: state, cloud: cloud),
        );
        await _settle(
          t,
          until: () => cloud.clanSync!.status.value == SyncStatus.synced,
        );
        expect(cloud.clanSync!.status.value, SyncStatus.synced);

        // Chuyển sang widget GenealogyDualView (vẫn giữ FamilyHubApp hay mở trực tiếp trong app).
        // Mở từ nút + Thêm thành viên trên GenealogyDualView.
        await t.pumpWidget(
          _wrapApp(
            state: state,
            cloud: cloud,
            child: Scaffold(
              body: GenealogyDualView(state: state.genealogy),
            ),
          ),
        );
        await _settle(t);

        // Giả lập thêm trực tiếp qua FamilyHubApp listener cho Minor T3 bằng cách giữ FamilyHubApp ở tree.
        await t.pumpWidget(FamilyHubApp(initialState: state, cloud: cloud));
        await _settle(t);

        final portraitRaw = _makePng(width: 1200, height: 1200, r: 100);
        final burialRaw = _makePng(width: 2400, height: 1600, r: 150);
        var pickCount = 0;
        MediaPickHelper.testPickerOverride = ({
          required ImageSource source,
          required bool multi,
        }) async {
          pickCount++;
          return [pickCount == 1 ? portraitRaw : burialRaw];
        };

        // Mở GenealogyDualView qua Navigator trên FamilyHubApp để giữ listener của FamilyHubApp hoạt động!
        final navCtx = t.element(find.byType(Scaffold).first);
        unawaited(
          Navigator.of(navCtx).push(
            MaterialPageRoute<void>(
              builder: (_) => Scaffold(
                body: GenealogyDualView(state: state.genealogy),
              ),
            ),
          ),
        );
        await _settle(t);

        await t.tap(find.byIcon(Icons.person_add_alt_1_rounded));
        await _settle(t);

        await t.enterText(
          find.widgetWithText(TextField, 'Họ và tên'),
          'Cụ Tổ Mới',
        );
        await t.tap(find.text('Nam'));
        await _settle(t);

        // Chọn ảnh chân dung (512px)
        await t.ensureVisible(find.text('Thêm ảnh chân dung'));
        await t.tap(find.text('Thêm ảnh chân dung'));
        await _settle(t);

        // Tắt Còn sống để hiện Ảnh bia mộ (1600px)
        await t.ensureVisible(find.text('Còn sống'));
        await t.tap(find.text('Còn sống'));
        await _settle(t);
        await t.ensureVisible(find.text('Ảnh bia mộ'));
        await t.tap(find.text('Ảnh bia mộ'));
        await _settle(t);

        await t.tap(find.text('Lưu hồ sơ'));
        await _settle(t);

        final added = state.genealogy.members
            .firstWhere((m) => m.name == 'Cụ Tổ Mới');
        expect(isStorageRef(added.portraitPath), isTrue);
        expect(isStorageRef(added.burialPhotoPath), isTrue);
        final pPath = extractStoragePath(added.portraitPath!);
        final bPath = extractStoragePath(added.burialPhotoPath!);
        expect(pPath, startsWith('clans/$cid/media/genealogy/${added.id}/'));
        expect(bPath, startsWith('clans/$cid/media/genealogy/${added.id}/'));

        // Chờ 800ms debounce của clanSync đẩy clanPersons lên server -> Minor T3 tự flushQueue mà không cần restart!
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 950)));
        await _settle(
          t,
          until: () =>
              syncedPersonIds.contains(added.id) &&
              storage.contains(pPath) &&
              storage.contains(bPath),
        );

        expect(syncedPersonIds.contains(added.id), isTrue);
        expect(storage.contains(pPath), isTrue);
        expect(storage.contains(bPath), isTrue);

        // Kiểm tra kích thước nén: portrait <= 512, burial <= 1600.
        final pDecoded = img.decodeJpg((await _awaitFuture(t, storage.getBytes(pPath)))!)!;
        final bDecoded = img.decodeJpg((await _awaitFuture(t, storage.getBytes(bPath)))!)!;
        expect(pDecoded.width, 512);
        expect(bDecoded.width, 1600);

        await t.pumpWidget(const SizedBox.shrink());
        await _settle(t);
        await _awaitFuture(t, cloud.clanSync!.stop());
        await _awaitFuture(t, cloud.sync.stop());
        state.dispose();
      },
    );

    testWidgets(
      'HeritageModuleView: đa ảnh, HubRemoteImage khi đọc và đổi spaceOwner từ Gia đình sang Dòng họ chép ảnh sang đường dẫn Storage đích',
      (t) async {
        final clock = _Clock();
        final backend = MemoryBackend(clock: clock.call);
        final storage = MemoryStorageBackend();
        final auth = FakeAuthService();
        final state = FamilyHubState(storage: MemoryKeyValueStore())
          ..completeOnboardingCreateNew(
              fullName: 'Nguyễn An', familyName: 'Nhà An')
          ..createClan(name: 'Họ Nguyễn');
        final user = await _awaitFuture(t, auth.signInWithGoogle());
        final cloud = await _awaitFuture(
          t,
          _makeCloud(
            state: state,
            appStore: MemoryKeyValueStore(),
            syncStore: MemoryKeyValueStore(),
            auth: auth,
            backend: backend,
            storage: storage,
            cache: MemoryMediaLocalCache(),
            deviceId: 'HER_DEV',
            clock: clock,
          ),
        );
        addTearDown(() async {
          await _awaitFuture(t, cloud.sync.stop());
          await _awaitFuture(t, cloud.clanSync!.stop());
          state.dispose();
        });
        final fid = await _awaitFuture(t, cloud.family.createFamily(user));
        final cid = await _awaitFuture(t, cloud.clan!.createClan(user));

        await t.binding.setSurfaceSize(const Size(800, 1600));
        addTearDown(() => t.binding.setSurfaceSize(null));

        MediaPickHelper.testPickerOverride = ({
          required ImageSource source,
          required bool multi,
        }) async =>
            [_makePng(width: 800, height: 600)];

        state.setSpace(AppSpace.family);
        await t.pumpWidget(
          _wrapApp(
            state: state,
            cloud: cloud,
            child: HeritageModuleView(state: state),
          ),
        );
        await _settle(t);

        await t.tap(find.text('Viết bài mới'));
        await _settle(t);

        await t.enterText(
          find.widgetWithText(TextField, 'Tiêu đề bài viết'),
          'Gia phong nhà họ',
        );
        await t.enterText(
          find.byType(TextField).last,
          'Nội dung bài viết gia phong.',
        );

        await t.ensureVisible(find.text('Thêm ảnh'));
        await t.tap(find.text('Thêm ảnh'));
        await _settle(t);

        // Trước khi lưu đổi không gian lưu trữ từ Gia đình sang Dòng họ!
        await t.ensureVisible(find.text('Dòng họ'));
        await t.tap(find.text('Dòng họ'));
        await _settle(t);

        await t.tap(find.text('Lưu bài'));
        await _settle(t);

        final saved = state.heritageArticles
            .firstWhere((a) => a.title == 'Gia phong nhà họ');
        expect(saved.spaceOwner, AppSpace.clan);
        expect(saved.photos, hasLength(1));
        expect(isStorageRef(saved.photos.first), isTrue);
        final clanPath = extractStoragePath(saved.photos.first);
        expect(clanPath, startsWith('clans/$cid/media/heritage/${saved.id}/'));
        expect(clanPath, isNot(startsWith('families/$fid/')));
        expect(storage.contains(clanPath), isTrue);

        // Mở đọc bài viết: hiển thị ảnh qua HubRemoteImage.
        await t.pumpWidget(
          _wrapApp(
            state: state,
            cloud: cloud,
            child: HeritageArticleReaderPage(state: state, articleId: saved.id),
          ),
        );
        await _settle(t);
        expect(find.byType(HubRemoteImage), findsWidgets);
        expect(find.byType(Image), findsOneWidget);
      },
    );

    testWidgets(
      'Appliances, MedicalVisit, TermResult -> Scholarship (sub_<uid>_... + reviewScholarship copy độc lập sang aw_<sub.id>)',
      (t) async {
        final clock = _Clock();
        final backend = MemoryBackend(clock: clock.call);
        final storage = MemoryStorageBackend();
        final auth = FakeAuthService();
        final state = FamilyHubState(storage: MemoryKeyValueStore())
          ..completeOnboardingCreateNew(
              fullName: 'Nguyễn An', familyName: 'Nhà An')
          ..createClan(name: 'Họ Nguyễn');
        final user = await _awaitFuture(t, auth.signInWithGoogle());
        final cloud = await _awaitFuture(
          t,
          _makeCloud(
            state: state,
            appStore: MemoryKeyValueStore(),
            syncStore: MemoryKeyValueStore(),
            auth: auth,
            backend: backend,
            storage: storage,
            cache: MemoryMediaLocalCache(),
            deviceId: 'MOD_DEV',
            clock: clock,
          ),
        );
        addTearDown(() async {
          await _awaitFuture(t, cloud.sync.stop());
          await _awaitFuture(t, cloud.clanSync!.stop());
          state.dispose();
        });
        final fid = await _awaitFuture(t, cloud.family.createFamily(user));
        final cid = await _awaitFuture(t, cloud.clan!.createClan(user));

        state.saveScholarshipRound(
          const ScholarshipRound(
            id: 'sr_1',
            schoolYear: '2026–2027',
            deadline: '31/12/2099',
            awardDate: '15/01/2100',
          ),
        );

        await t.binding.setSurfaceSize(const Size(800, 1600));
        addTearDown(() => t.binding.setSurfaceSize(null));

        MediaPickHelper.testPickerOverride = ({
          required ImageSource source,
          required bool multi,
        }) async =>
            [_makePng(width: 900, height: 600)];

        // 1. Appliances: thêm ảnh ở ApplianceDetailScreen
        state.saveAppliance(const HomeAppliance(id: 'ap_1', name: 'Điều hoà'));
        await t.pumpWidget(
          _wrapApp(
            state: state,
            cloud: cloud,
            child: const ApplianceDetailScreen(applianceId: 'ap_1'),
          ),
        );
        await _settle(t);
        await t.tap(find.text('Chọn ảnh'));
        await _settle(t);
        final apRef = state.applianceById('ap_1')!.photos.single;
        expect(extractStoragePath(apRef), startsWith('families/$fid/media/appliances/ap_1/'));
        expect(find.byType(HubRemoteImage), findsOneWidget);

        // 2. MedicalVisit: thêm ảnh đơn thuốc qua form
        await t.pumpWidget(
          _wrapApp(
            state: state,
            cloud: cloud,
            child: const MedicalVisitsScreen(),
          ),
        );
        await _settle(t);
        await t.tap(find.text('Ghi lần khám'));
        await _settle(t);
        await t.tap(find.text('Chọn người'));
        await _settle(t);
        await t.tap(find.text('Nguyễn An').last);
        await _settle(t);
        await t.ensureVisible(find.text('Chọn ảnh'));
        await t.tap(find.text('Chọn ảnh'));
        await _settle(t);
        await t.tap(find.text('Lưu'));
        await _settle(t);
        final visit = state.medicalVisits.first;
        expect(isStorageRef(visit.prescriptionPhoto), isTrue);
        expect(
          extractStoragePath(visit.prescriptionPhoto!),
          startsWith('families/$fid/media/medical/${visit.id}/'),
        );

        // 3. TermResult -> nộp sang Scholarship -> reviewScholarship -> xoá submission không làm hỏng Award
        final trPhoto = await _awaitFuture(
          t,
          cloud.media!.stageImage(
            rawBytes: _makePng(width: 1000, height: 700),
            spaceScope: 'family',
            spaceId: fid,
            category: 'education',
            recordId: 'tr_1',
            fieldName: 'photoPath',
          ),
        );
        final child = state.spaceSettings(AppSpace.family).members.first;
        state.saveTermResult(
          TermResult(
            id: 'tr_1',
            personId: child.id,
            schoolYear: '2026–2027',
            term: 'Học kỳ I',
            photoPath: trPhoto,
          ),
        );

        await t.pumpWidget(
          _wrapApp(
            state: state,
            cloud: cloud,
            child: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () => showScholarshipSubmitForm(
                      ctx,
                      personId: child.effectivePersonId,
                      personName: child.name,
                      photoPath: trPhoto,
                    ),
                    child: const Text('Nộp từ học kỳ'),
                  ),
                ),
              ),
            ),
          ),
        );
        await _settle(t);
        await t.tap(find.text('Nộp từ học kỳ'));
        await _settle(t);
        await t.tap(find.text('Gửi ban khuyến học'));
        await _settle(t);

        final sub = state.scholarshipSubmissions.last;
        expect(sub.id, startsWith('sub_${user.uid}_'));
        expect(isStorageRef(sub.photoPath), isTrue);
        final subStoragePath = extractStoragePath(sub.photoPath!);
        expect(
          subStoragePath,
          startsWith('clans/$cid/media/scholarship/${sub.id}/'),
        );
        expect(storage.contains(subStoragePath), isTrue);

        // Duyệt sang Bảng vàng -> copy sang thư mục độc lập aw_${sub.id}
        expect(state.reviewScholarship(sub.id, approve: true, reward: 500000), isTrue);
        await _settle(t);

        final award = state.scholarshipAwards.firstWhere((a) => a.id == 'aw_${sub.id}');
        expect(isStorageRef(award.photoPath), isTrue);
        final awardStoragePath = extractStoragePath(award.photoPath!);
        expect(
          awardStoragePath,
          startsWith('clans/$cid/media/scholarship/aw_${sub.id}/'),
        );
        expect(awardStoragePath, isNot(subStoragePath));
        expect(storage.contains(awardStoragePath), isTrue);

        // Xoá ảnh của submission trên Storage không làm mất ảnh của Award!
        await _awaitFuture(t, storage.delete(subStoragePath));
        expect(storage.contains(awardStoragePath), isTrue);
        expect(
          await _awaitFuture(t, cloud.media!.resolveBytes(award.photoPath)),
          isNotNull,
        );
      },
    );

    testWidgets(
      'FundEntry.receiptPath mang sẵn storage:... ref hợp lệ ngay lúc tạo chi offline mà không cần update doc sau đó',
      (t) async {
        final clock = _Clock();
        final backend = MemoryBackend(clock: clock.call);
        final storage = MemoryStorageBackend()..offline = true;
        final auth = FakeAuthService();
        final state = FamilyHubState(storage: MemoryKeyValueStore())
          ..completeOnboardingCreateNew(
              fullName: 'Thủ Quỹ', familyName: 'Nhà Q')
          ..createClan(name: 'Họ Nguyễn');
        final user = await _awaitFuture(t, auth.signInWithGoogle());
        final cloud = await _awaitFuture(
          t,
          _makeCloud(
            state: state,
            appStore: MemoryKeyValueStore(),
            syncStore: MemoryKeyValueStore(),
            auth: auth,
            backend: backend,
            storage: storage,
            cache: MemoryMediaLocalCache(),
            deviceId: 'FUND_DEV',
            clock: clock,
          ),
        );
        addTearDown(() async {
          await _awaitFuture(t, cloud.sync.stop());
          await _awaitFuture(t, cloud.clanSync!.stop());
          state.dispose();
        });
        await _awaitFuture(t, cloud.family.createFamily(user));
        final cid = await _awaitFuture(t, cloud.clan!.createClan(user));

        final campaign = state.createFundCampaign(title: 'Giỗ Tổ 2026', goal: 5000000);
        state.recordFundContribution(
          campaignId: campaign.id,
          personName: 'Thủ Quỹ',
          amount: 1000000,
        );

        await t.binding.setSurfaceSize(const Size(800, 1600));
        addTearDown(() => t.binding.setSurfaceSize(null));

        MediaPickHelper.testPickerOverride = ({
          required ImageSource source,
          required bool multi,
        }) async =>
            [_makePng(width: 800, height: 800)];

        await t.pumpWidget(
          _wrapApp(
            state: state,
            cloud: cloud,
            child: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () => showFundExpenseForm(ctx, campaign),
                    child: const Text('Mở ghi chi'),
                  ),
                ),
              ),
            ),
          ),
        );
        await _settle(t);

        await t.tap(find.text('Mở ghi chi'));
        await _settle(t);
        await t.enterText(
          find.widgetWithText(TextField, 'Chi cho việc gì'),
          'Mua hương hoa',
        );
        await t.enterText(
          find.widgetWithText(TextField, 'Số tiền'),
          '200000',
        );
        await t.tap(find.text('Chọn ảnh'));
        await _settle(t);
        await t.tap(find.text('Ghi vào sổ'));
        await _settle(t);

        final entry = state.fundEntriesFor(campaign.id).firstWhere((e) => e.isOut);
        expect(isStorageRef(entry.receiptPath), isTrue);
        final fundPath = extractStoragePath(entry.receiptPath!);
        expect(fundPath, startsWith('clans/$cid/media/fund/${entry.id}/'));
        // Mất mạng nên chưa lên Storage, nhưng xem offline từ cache vẫn đọc được!
        expect(storage.contains(fundPath), isFalse);
        expect(
          await _awaitFuture(t, cloud.media!.resolveBytes(entry.receiptPath)),
          isNotNull,
        );

        // Có mạng lại -> flushQueue đẩy ảnh lên Storage mà KHÔNG sửa đổi entry.receiptPath.
        storage.offline = false;
        final uploaded = await _awaitFuture(t, cloud.media!.flushQueue());
        expect(uploaded, 1);
        expect(storage.contains(fundPath), isTrue);
        expect(state.fundEntryById(entry.id)?.receiptPath, entry.receiptPath);
      },
    );

    testWidgets(
      'xoá qua deleteWithUndo rồi bấm Hoàn tác trong 5s giữ nguyên ảnh; local_media: đổi sang storage: qua replaceMediaRef khi gắn cloud; clear data dọn cache',
      (t) async {
        final clock = _Clock();
        final backend = MemoryBackend(clock: clock.call);
        final storage = MemoryStorageBackend();
        final cache = MemoryMediaLocalCache();
        final auth = FakeAuthService();
        final state = FamilyHubState(storage: MemoryKeyValueStore())
          ..completeOnboardingCreateNew(
              fullName: 'Nguyễn An', familyName: 'Nhà An')
          ..createClan(name: 'Họ Nguyễn');

        final cloud = await _awaitFuture(
          t,
          _makeCloud(
            state: state,
            appStore: MemoryKeyValueStore(),
            syncStore: MemoryKeyValueStore(),
            auth: auth,
            backend: backend,
            storage: storage,
            cache: cache,
            deviceId: 'UNDO_DEV',
            clock: clock,
          ),
        );
        addTearDown(() async {
          await _awaitFuture(t, cloud.sync.stop());
          await _awaitFuture(t, cloud.clanSync!.stop());
          state.dispose();
        });

        // 1. Tạo ảnh cục bộ (chưa gắn cloud) -> trả local_media:...
        final localHerRef = await _awaitFuture(
          t,
          cloud.media!.stageImage(
            rawBytes: _makePng(width: 700, height: 500),
            spaceScope: 'family',
            spaceId: null,
            category: 'heritage',
            recordId: 'her_local',
            fieldName: 'imagePaths',
          ),
        );
        final localAvatarRef = await _awaitFuture(
          t,
          cloud.media!.stageImage(
            rawBytes: _makePng(width: 400, height: 400),
            spaceScope: 'family',
            spaceId: null,
            category: 'avatars',
            recordId: state.myPersonId,
            fieldName: 'avatarPath',
            maxLongEdge: MediaCompressService.avatarMaxLongEdge,
          ),
        );
        expect(isLocalCacheRef(localHerRef), isTrue);
        expect(isLocalCacheRef(localAvatarRef), isTrue);

        state.updateUserProfile(
          state.userProfile.copyWith(avatarPath: localAvatarRef),
        );
        state.addHeritageArticle(
          HeritageArticle(
            id: 'her_local',
            title: 'Bài viết cục bộ',
            category: 'Gia phong',
            author: 'Nguyễn An',
            summary: 'Tóm tắt',
            content: 'Nội dung',
            updatedAt: '06/12/2026',
            imagePath: localHerRef,
            imagePaths: [localHerRef],
            spaceOwner: AppSpace.family,
          ),
        );

        // 2. Đăng nhập và gắn cloud -> local_media: được nâng cấp sang storage: qua replaceMediaRef!
        await t.binding.setSurfaceSize(const Size(800, 1600));
        addTearDown(() => t.binding.setSurfaceSize(null));
        await t.pumpWidget(FamilyHubApp(initialState: state, cloud: cloud));
        await _settle(t);

        final user = await _awaitFuture(t, auth.signInWithGoogle());
        final fid = await _awaitFuture(t, cloud.family.createFamily(user));
        final cid = await _awaitFuture(t, cloud.clan!.createClan(user));
        await _settle(
          t,
          until: () =>
              isStorageRef(state.userProfile.avatarPath) &&
              isStorageRef(state.heritageArticles
                  .firstWhere((a) => a.id == 'her_local')
                  .imagePath),
        );

        final promotedHer =
            state.heritageArticles.firstWhere((a) => a.id == 'her_local');
        expect(isStorageRef(promotedHer.imagePath), isTrue);
        expect(
          extractStoragePath(promotedHer.imagePath!),
          startsWith('families/$fid/media/heritage/her_local/'),
        );
        expect(storage.contains(extractStoragePath(promotedHer.imagePath!)), isTrue);
        expect(isStorageRef(state.userProfile.avatarPath), isTrue);
        expect(
          extractStoragePath(state.userProfile.avatarPath!),
          startsWith('families/$fid/media/avatars/${state.myPersonId}/'),
        );
        final clanPortrait =
            state.genealogy.findMember(state.myClanPersonId)?.portraitPath;
        expect(isStorageRef(clanPortrait), isTrue);
        expect(
          extractStoragePath(clanPortrait!),
          startsWith('clans/$cid/media/genealogy/${state.myClanPersonId}/'),
        );

        // 3. Xoá bài viết qua deleteWithUndo rồi bấm Hoàn tác trong 5s -> ảnh vẫn còn nguyên!
        await t.pumpWidget(
          _wrapApp(
            state: state,
            cloud: cloud,
            child: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => Navigator.of(ctx).push(
                      MaterialPageRoute<void>(
                        builder: (_) => HeritageArticleReaderPage(
                          state: state,
                          articleId: 'her_local',
                        ),
                      ),
                    ),
                    child: const Text('Mở bài viết'),
                  ),
                ),
              ),
            ),
          ),
        );
        await _settle(t);
        await t.tap(find.text('Mở bài viết'));
        await _settle(t);
        await t.ensureVisible(find.text('Xóa bài viết này'));
        await t.tap(find.text('Xóa bài viết này'));
        await _settle(t);
        expect(
          state.heritageArticles.any((a) => a.id == 'her_local'),
          isFalse,
        );
        // Bấm Hoàn tác
        await t.tap(find.text('Hoàn tác'));
        await _settle(t);

        final restored =
            state.heritageArticles.firstWhere((a) => a.id == 'her_local');
        expect(restored.imagePath, promotedHer.imagePath);
        expect(
          await _awaitFuture(t, cloud.media!.resolveBytes(restored.imagePath)),
          isNotNull,
        );

        // 4. clearFamilyData & clearClanData dọn cache tương ứng và dọn ref cross-space.
        final famAvatarPath = extractStoragePath(state.userProfile.avatarPath!);
        final clanPortraitPath = extractStoragePath(clanPortrait);
        expect(await _awaitFuture(t, cache.readBytes(famAvatarPath)), isNotNull);
        expect(await _awaitFuture(t, cache.readBytes(clanPortraitPath)), isNotNull);

        state.clearFamilyData();
        await _settle(t);
        expect(await _awaitFuture(t, cache.readBytes(famAvatarPath)), isNull);
        expect(state.userProfile.avatarPath, isNull);
        expect(await _awaitFuture(t, cache.readBytes(clanPortraitPath)), isNotNull);

        state.clearClanData();
        await _settle(t);
        expect(await _awaitFuture(t, cache.readBytes(clanPortraitPath)), isNull);

        await t.pumpWidget(const SizedBox.shrink());
        await _settle(t);
      },
    );
  });
}
