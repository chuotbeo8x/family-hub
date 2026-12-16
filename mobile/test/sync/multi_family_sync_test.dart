// Đồng bộ nhiều nhà (DEC-034): tạo 2 nhà -> chuyển qua lại không ghi đè ->
// đăng xuất -> đăng nhập lại vẫn đủ cả 2 nhà; chặn + báo rõ khi chạm giới hạn
// hoặc không có quyền tạo thêm.
import 'dart:typed_data';

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/cloud/usage_limits.dart';
import 'package:family_hub/core/media/media_local_cache.dart';
import 'package:family_hub/core/media/memory_storage_backend.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:family_hub/features/onboarding/presentation/account_identity_sheets.dart';
import 'package:family_hub/features/settings/presentation/settings_screen.dart';
import 'package:family_hub/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

Future<T> _awaitInTest<T>(WidgetTester t, Future<T> future) async {
  var done = false;
  late T result;
  Object? err;
  StackTrace? st;
  future.then((v) {
    result = v;
    done = true;
  }, onError: (Object e, StackTrace s) {
    err = e;
    st = s;
    done = true;
  });
  for (var i = 0; i < 400 && !done; i++) {
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)));
    await t.pump(const Duration(milliseconds: 20));
  }
  if (!done) {
    throw StateError('Timed out waiting for async future in widget test');
  }
  if (err != null) {
    Error.throwWithStackTrace(err!, st ?? StackTrace.current);
  }
  return result;
}

Future<void> _pumpFrames(WidgetTester t, [int count = 12]) async {
  for (var i = 0; i < count; i++) {
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)));
    await t.pump(const Duration(milliseconds: 50));
  }
}

Future<
        ({
          CloudServices cloud,
          FamilyHubState state,
          FakeAuthService auth,
          MemoryKeyValueStore syncStore,
        })>
    _buildSetup(MemoryBackend backend, [WidgetTester? t]) async {
  final appStore = MemoryKeyValueStore();
  final syncStore = MemoryKeyValueStore();
  final auth = FakeAuthService(
    fakeGoogleEmail: 'hung@example.com',
    fakeGoogleName: 'Nguyễn Hùng',
  );
  final state = FamilyHubState(storage: appStore);
  final cloud = await buildCloudServicesWith(
    state: state,
    appStore: appStore,
    syncStore: syncStore,
    auth: auth,
    remoteFactory: (id) => MemoryRemoteStore.client(backend, id),
  );
  addTearDown(() async {
    if (t != null) {
      await _awaitInTest(t, cloud.personalSync?.stop() ?? Future<void>.value());
      await _awaitInTest(t, cloud.clanSync?.stop() ?? Future<void>.value());
      await _awaitInTest(t, cloud.sync.stop());
    } else {
      await cloud.personalSync?.stop();
      await cloud.clanSync?.stop();
      await cloud.sync.stop();
    }
    state.dispose();
  });
  return (cloud: cloud, state: state, auth: auth, syncStore: syncStore);
}

void main() {
  test(
      'tạo 2 nhà -> chuyển qua lại không ghi đè -> đăng xuất -> đăng nhập lại vẫn đủ 2 nhà',
      () async {
    final backend = MemoryBackend();
    final setup = await _buildSetup(backend);
    final cloud = setup.cloud;
    final state = setup.state;
    final user = await setup.auth.signInWithGoogle();

    // Tạo Nhà 1
    state.completeOnboardingCreateNew(
      fullName: 'Nguyễn Hùng',
      familyName: 'Nhà Nội',
    );
    final fid1 = await cloud.family.createFamily(user);
    state.addTask(HouseholdTask(
      id: 'task_noi',
      title: 'Mua hoa cúng nhà nội',
      assignee: 'Nguyễn Hùng',
      dueDate: '09/12/2026',
    ));
    await cloud.sync.flush();

    // Tạo Nhà 2
    final fid2 = await cloud.family.createAdditionalFamily(
      user,
      name: 'Nhà Ngoại',
    );
    expect(fid2, isNot(fid1));
    expect(state.cloudFamilyId, fid2);
    expect(state.spaceSettings(AppSpace.family).name, 'Nhà Ngoại');
    // Dữ liệu nhà 1 không lẫn sang nhà 2.
    expect(state.tasks.where((x) => x.id == 'task_noi'), isEmpty);

    state.addTask(HouseholdTask(
      id: 'task_ngoai',
      title: 'Thăm ông bà ngoại',
      assignee: 'Nguyễn Hùng',
      dueDate: '09/12/2026',
    ));
    await cloud.sync.flush();

    // Bộ chọn không gian có đủ cả 2 nhà.
    final famSpaces = state.spacesOfType(AppSpace.family);
    expect(famSpaces.map((s) => s.id), containsAll([fid1, fid2]));

    // Chuyển lại Nhà 1 -> dữ liệu Nhà 1 còn nguyên vẹn.
    await cloud.family.switchFamily(user, fid1);
    await cloud.family.settleSwitch();
    expect(state.cloudFamilyId, fid1);
    expect(state.spaceSettings(AppSpace.family).name, 'Nhà Nội');
    expect(state.tasks.any((x) => x.id == 'task_noi'), isTrue);
    expect(state.tasks.any((x) => x.id == 'task_ngoai'), isFalse);

    // Đăng xuất sạch dữ liệu trên máy.
    await cloud.family.signOutAndClear();
    expect(state.isCloudBound, isFalse);

    // Đăng nhập lại -> tìm thấy và khôi phục đủ cả 2 nhà!
    final found = await cloud.family.findFamily(user);
    expect(found, isNotNull);
    await cloud.family.enterFamily(user, found!);

    final restoredSpaces = state.spacesOfType(AppSpace.family);
    expect(restoredSpaces, hasLength(2));
    expect(restoredSpaces.map((s) => s.id), containsAll([fid1, fid2]));
    expect(
      restoredSpaces.map((s) => s.settings.name),
      containsAll(['Nhà Nội', 'Nhà Ngoại']),
    );

    // Chuyển sang Nhà 2 sau khi đăng nhập lại -> vẫn đủ dữ liệu Nhà 2.
    await cloud.family.switchFamily(user, fid2);
    await cloud.family.settleSwitch();
    expect(state.spaceSettings(AppSpace.family).name, 'Nhà Ngoại');
    expect(state.tasks.any((x) => x.id == 'task_ngoai'), isTrue);
  });

  testWidgets(
      'chạm giới hạn 2 nhà (DEC-034): showCreateSpaceSheet chặn và hiện bảng thông báo, không tạo nhà thứ 3',
      (t) async {
    final backend = MemoryBackend();
    late CloudServices cloud;
    late FamilyHubState state;
    await t.runAsync(() async {
      final setup = await _buildSetup(backend, t);
      cloud = setup.cloud;
      state = setup.state;
      final user = await setup.auth.signInWithGoogle();
      state.completeOnboardingCreateNew(
        fullName: 'Nguyễn Hùng',
        familyName: 'Nhà 1',
      );
      await cloud.family.createFamily(user);
      await cloud.family.createAdditionalFamily(user, name: 'Nhà 2');
      // Server ghi nhận tài khoản đã tạo đủ 2 nhà (mặc định DEC-034 = 2).
      final writer = MemoryRemoteStore.client(backend, 'srv');
      await writer.apply([
        UpsertOp('userUsage', user.uid, {'familiesCreated': 2}),
      ], deviceId: 'srv');
    });

    await t.pumpWidget(
      CloudScope(
        services: cloud,
        child: FamilyHubScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () => showCreateSpaceSheet(ctx, state),
                    child: const Text('Mở tạo nhà'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await t.tap(find.text('Mở tạo nhà'));
    await t.pumpAndSettle();

    await t.enterText(find.byType(TextField).first, 'Nhà 3');
    await t.tap(find.text('Tạo không gian'));
    for (var i = 0; i < 10; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump(const Duration(milliseconds: 50));
    }

    // Hiện bảng báo giới hạn và KHÔNG tạo thêm nhà thứ 3.
    expect(find.textContaining('2'), findsWidgets);
    expect(state.spacesOfType(AppSpace.family), hasLength(2));
    expect(
      state.spacesOfType(AppSpace.family).map((s) => s.settings.name),
      isNot(contains('Nhà 3')),
    );
  });

  test(
      'quản trị hệ thống (sysAdmins) không bị chặn giới hạn 2 nhà, tạo được nhà thứ 3',
      () async {
    final backend = MemoryBackend();
    final setup = await _buildSetup(backend);
    final cloud = setup.cloud;
    final state = setup.state;
    final user = await setup.auth.signInWithGoogle();

    state.completeOnboardingCreateNew(
      fullName: 'Nguyễn Hùng',
      familyName: 'Nhà 1',
    );
    await cloud.family.createFamily(user);
    await cloud.family.createAdditionalFamily(user, name: 'Nhà 2');

    final writer = MemoryRemoteStore.client(backend, 'srv');
    await writer.apply([
      UpsertOp('userUsage', user.uid, {'familiesCreated': 2}),
      UpsertOp('sysAdmins', user.uid, {'active': true}),
    ], deviceId: 'srv');

    final blocked =
        await cloud.usageLimits!.checkCreateSpace(LimitSpace.family);
    expect(blocked, isNull);

    await cloud.family.createAdditionalFamily(user, name: 'Nhà 3');
    expect(state.spacesOfType(AppSpace.family), hasLength(3));
    expect(state.spaceSettings(AppSpace.family).name, 'Nhà 3');
  });

  test(
      'Sổ Cá Nhân đồng bộ riêng lên users/{uid}/personal/v1: không rò sang Nhà và còn nguyên sau đăng xuất -> đăng nhập lại',
      () async {
    final backend = MemoryBackend();
    final setup = await _buildSetup(backend);
    final cloud = setup.cloud;
    final state = setup.state;
    final user = await setup.auth.signInWithGoogle();

    state.completeOnboardingCreateNew(
      fullName: 'Nguyễn Hùng',
      familyName: 'Nhà Hùng',
    );
    final fid = await cloud.family.createFamily(user);
    await cloud.personalSync!.startSpace('${user.uid}/personal/v1');

    // Tạo việc cá nhân & ghi chú cá nhân.
    state.addTask(HouseholdTask(
      id: 'task_personal_1',
      title: 'Khám sức khoẻ định kỳ riêng',
      assignee: 'Nguyễn Hùng',
      dueDate: '10/12/2026',
      spaceOwner: AppSpace.personal,
    ));
    await cloud.personalSync!.flush();
    await cloud.sync.flush();

    // Tuyệt đối không rò sang families/{fid}/tasks.
    final reader = MemoryRemoteStore.client(backend, 'reader');
    final famTasks = await reader.fetchAll('families/$fid/tasks');
    expect(famTasks.containsKey('task_personal_1'), isFalse);

    // Đã lưu đúng vào users/{uid}/personal/v1/tasks.
    final personalTasks =
        await reader.fetchAll('users/${user.uid}/personal/v1/tasks');
    expect(personalTasks.containsKey('task_personal_1'), isTrue);

    // Đăng xuất sạch dữ liệu máy.
    await cloud.signOutAndClear();
    expect(state.tasks.any((x) => x.id == 'task_personal_1'), isFalse);

    // Đăng nhập lại -> kéo lại Sổ Cá Nhân từ users/{uid}/personal/v1.
    await cloud.personalSync!.startSpace('${user.uid}/personal/v1');
    expect(
      state.tasks.any((x) =>
          x.id == 'task_personal_1' && x.spaceOwner == AppSpace.personal),
      isTrue,
    );
  });

  test(
      'đổi tên nhà và tên Sổ Cá Nhân đồng bộ lên Firestore và giữ đúng sau đăng xuất -> đăng nhập lại',
      () async {
    final backend = MemoryBackend();
    final setup = await _buildSetup(backend);
    final cloud = setup.cloud;
    final state = setup.state;
    final user = await setup.auth.signInWithGoogle();

    state.completeOnboardingCreateNew(
      fullName: 'Nguyễn Hùng',
      familyName: 'Nhà Cũ',
    );
    final fid = await cloud.family.createFamily(user);
    await cloud.personalSync!.startSpace('${user.uid}/personal/v1');

    // Đổi tên Nhà + tên Sổ Cá Nhân.
    state.updateSpaceSettings(
      state.spaceSettings(AppSpace.family).copyWith(name: 'Nhà Mới'),
    );
    await cloud.family.updateFamilyName('Nhà Mới');
    state.updateSpaceSettings(
      state.spaceSettings(AppSpace.personal).copyWith(name: 'Sổ Riêng Hùng'),
    );
    await cloud.sync.flush();
    await cloud.personalSync!.flush();

    // Kiểm tra tài liệu gốc families/{fid}.name đã cập nhật.
    final reader = MemoryRemoteStore.client(backend, 'reader');
    final famDoc = await reader.getDoc('families', fid);
    expect(famDoc?['name'], 'Nhà Mới');

    // Đăng xuất -> đăng nhập lại: cả tên Nhà lẫn tên Sổ Cá Nhân đều đúng tên mới.
    await cloud.signOutAndClear();
    final found = await cloud.family.findFamily(user);
    expect(found?.familyName, 'Nhà Mới');
    await cloud.family.enterFamily(user, found!);
    await cloud.personalSync!.startSpace('${user.uid}/personal/v1');

    expect(state.spaceSettings(AppSpace.family).name, 'Nhà Mới');
    expect(state.spaceSettings(AppSpace.personal).name, 'Sổ Riêng Hùng');
  });

  test(
      'hồ sơ cá nhân, vòng quay, chia tiền, thông báo, tắt nhắc hỏi thăm đồng bộ qua Sổ Cá Nhân và không rò sang nhà',
      () async {
    final backend = MemoryBackend();
    final setup = await _buildSetup(backend);
    final cloud = setup.cloud;
    final state = setup.state;
    final user = await setup.auth.signInWithGoogle();

    state.completeOnboardingCreateNew(
      fullName: 'Nguyễn Hùng',
      familyName: 'Nhà Hùng',
    );
    final fid = await cloud.family.createFamily(user);
    await cloud.personalSync!.startSpace('${user.uid}/personal/v1');

    // Cập nhật hồ sơ cá nhân (địa chỉ nhà, nhóm máu, ghi chú y tế, liên hệ SOS).
    state.updateUserProfile(
      state.userProfile.copyWith(
        homeAddress: '123 Lê Lợi, Q1',
        bloodType: 'AB+',
        medicalNotes: 'Dị ứng hải sản',
        sosContacts: const [
          SosContact(name: 'Trần Mai', phone: '0909123456'),
        ],
      ),
    );
    // Cập nhật vòng quay, tắt nhắc hỏi thăm, chia tiền, trạng thái thông báo.
    state.setWheelOptions(const ['Phở bò', 'Bún chả', 'Cơm tấm']);
    state.muteCarePerson('person_remote_1');
    state.markNotificationRead('notif_test_1');
    final split = state.addSplit(
      title: 'Ăn trưa văn phòng',
      total: 300000,
      names: const ['Hùng', 'An'],
    )!;

    await cloud.sync.flush();
    await cloud.personalSync!.flush();

    // Không rò sang families/{fid}.
    final reader = MemoryRemoteStore.client(backend, 'reader');
    expect(await reader.fetchAll('families/$fid/userProfile'), isEmpty);
    expect(await reader.fetchAll('families/$fid/wheelOptions'), isEmpty);
    expect(await reader.fetchAll('families/$fid/splits'), isEmpty);

    // Đã lưu đúng vào users/{uid}/personal/v1.
    final remoteProfile =
        await reader.fetchAll('users/${user.uid}/personal/v1/userProfile');
    expect(remoteProfile.containsKey('value'), isTrue);

    // Đăng xuất sạch dữ liệu máy -> đăng nhập lại.
    await cloud.signOutAndClear();
    expect(state.userProfile.homeAddress, isEmpty);
    expect(state.wheelOptions, isEmpty);
    expect(state.splits, isEmpty);

    await cloud.personalSync!.startSpace('${user.uid}/personal/v1');
    expect(state.userProfile.homeAddress, '123 Lê Lợi, Q1');
    expect(state.userProfile.bloodType, 'AB+');
    expect(state.userProfile.medicalNotes, 'Dị ứng hải sản');
    expect(state.userProfile.sosContacts, hasLength(1));
    expect(state.userProfile.sosContacts.first.phone, '0909123456');
    expect(state.wheelOptions, ['Phở bò', 'Bún chả', 'Cơm tấm']);
    final afterJson = state.toJson();
    expect(
      (afterJson['careMutedPersonIds'] as List).contains('person_remote_1'),
      isTrue,
    );
    expect(
      (afterJson['readNotificationIds'] as List).contains('notif_test_1'),
      isTrue,
    );
    expect(state.splits.any((s) => s.id == split.id), isTrue);
  });

  test(
      'đổi qua lại hai nhà: nhà cũ giữ trên máy, quay lại chỉ nhận phần đổi, '
      'đăng xuất thì xoá hết', () async {
    final backend = MemoryBackend();
    final setup = await _buildSetup(backend);
    final cloud = setup.cloud;
    final state = setup.state;
    final user = await setup.auth.signInWithGoogle();

    state.completeOnboardingCreateNew(
      fullName: 'Nguyễn Hùng',
      familyName: 'Nhà Nội',
    );
    final fid1 = await cloud.family.createFamily(user);
    for (final id in ['task_a', 'task_b']) {
      state.addTask(HouseholdTask(
        id: id,
        title: 'Việc $id',
        assignee: 'Nguyễn Hùng',
        dueDate: '09/12/2026',
      ));
    }
    await cloud.sync.flush();

    final fid2 = await cloud.family.createAdditionalFamily(
      user,
      name: 'Nhà Ngoại',
    );
    // Nhà Nội được cất lại trên máy, kèm shadow của nó.
    expect(await setup.syncStore.readJson('sync_local_copy_$fid1'), isNotNull);
    expect(await setup.syncStore.readJson('sync_shadow_$fid1'), isNotNull);
    state.addTask(HouseholdTask(
      id: 'task_ngoai',
      title: 'Thăm ông bà ngoại',
      assignee: 'Nguyễn Hùng',
      dueDate: '10/12/2026',
    ));
    await cloud.sync.flush();

    // Lúc mình đang ở Nhà Ngoại, máy khác thêm một việc và xoá một việc
    // của Nhà Nội.
    final other = MemoryRemoteStore.client(backend, 'other');
    await other.apply([
      UpsertOp(
        'families/$fid1/tasks',
        'task_moi',
        HouseholdTask(
          id: 'task_moi',
          title: 'Việc mới từ máy khác',
          assignee: 'Nguyễn Hùng',
          dueDate: '11/12/2026',
        ).toJson(),
      ),
      DeleteOp('families/$fid1/tasks', 'task_b'),
      // App ghi sổ xoá cùng lệnh xoá; máy khác biết việc bị xoá qua sổ này.
      UpsertOp(
        'families/$fid1/$syncDeletesCollection',
        syncDeleteLogId('tasks', 'task_b'),
        const {'coll': 'tasks', 'docId': 'task_b'},
      ),
    ], deviceId: 'other');

    await cloud.family.switchFamily(user, fid1);
    await cloud.family.settleSwitch();
    expect(state.cloudFamilyId, fid1);
    expect(state.spaceSettings(AppSpace.family).name, 'Nhà Nội');
    final ids = state.tasks.map((t) => t.id).toSet();
    expect(ids, containsAll(['task_a', 'task_moi']));
    expect(ids, isNot(contains('task_b')),
        reason: 'việc máy khác đã xoá không quay lại');
    expect(ids, isNot(contains('task_ngoai')),
        reason: 'không lẫn dữ liệu Nhà Ngoại');
    await cloud.sync.flush();
    final remote1 = (await other.fetchAll('families/$fid1/tasks')).keys;
    expect(remote1, containsAll(['task_a', 'task_moi']));
    expect(remote1, isNot(contains('task_b')),
        reason: 'không gửi lại việc đã bị xoá');
    expect(remote1, isNot(contains('task_ngoai')));
    // Nhà Ngoại giờ là bản cất trên máy.
    expect(await setup.syncStore.readJson('sync_local_copy_$fid2'), isNotNull);

    await cloud.family.switchFamily(user, fid2);
    await cloud.family.settleSwitch();
    expect(state.spaceSettings(AppSpace.family).name, 'Nhà Ngoại');
    expect(state.tasks.any((t) => t.id == 'task_ngoai'), isTrue);
    expect(state.tasks.any((t) => t.id == 'task_a'), isFalse);
    final remote2 = (await other.fetchAll('families/$fid2/tasks')).keys;
    expect(remote2, isNot(contains('task_a')));

    await cloud.family.signOutAndClear();
    for (final fid in [fid1, fid2]) {
      expect(await setup.syncStore.readJson('sync_local_copy_$fid'), isNull);
      expect(await setup.syncStore.readJson('sync_shadow_$fid'), isNull);
    }
    expect(await setup.syncStore.readJson('sync_local_copy_ids'), isNull);
  });

  test(
      'đổi sang nhà đã có trên máy: màn đổi ngay, phần với máy chủ chạy nền',
      () async {
    final backend = MemoryBackend();
    final setup = await _buildSetup(backend);
    final cloud = setup.cloud;
    final state = setup.state;
    final user = await setup.auth.signInWithGoogle();

    state.completeOnboardingCreateNew(
      fullName: 'Nguyễn Hùng',
      familyName: 'Nhà Nội',
    );
    final fid1 = await cloud.family.createFamily(user);
    state.addTask(HouseholdTask(
      id: 'task_noi',
      title: 'Việc nhà nội',
      assignee: 'Nguyễn Hùng',
      dueDate: '09/12/2026',
    ));
    await cloud.sync.flush();
    final fid2 = await cloud.family.createAdditionalFamily(
      user,
      name: 'Nhà Ngoại',
    );
    await cloud.sync.flush();

    // Bản cất có kèm mình là ai trong nhà, để quay lại không cần hỏi trước.
    final copy = await setup.syncStore.readJson('sync_local_copy_$fid1');
    expect((copy!['member'] as Map)['personId'], isNotEmpty);

    await cloud.family.switchFamily(user, fid1);
    // Chưa chờ phần chạy nền: màn hình đã là Nhà Nội với dữ liệu trên máy.
    expect(state.cloudFamilyId, fid1);
    expect(state.spaceSettings(AppSpace.family).name, 'Nhà Nội');
    expect(state.tasks.any((x) => x.id == 'task_noi'), isTrue);
    expect(cloud.family.switchingListenable.value, isTrue);

    await cloud.family.settleSwitch();
    expect(cloud.family.switchingListenable.value, isFalse);
    expect(cloud.family.switchErrorListenable.value, isNull);
    final other = MemoryRemoteStore.client(backend, 'other');
    final pointer = await other.getDoc('users', user.uid);
    expect(pointer?['familyId'], fid1, reason: 'lần mở app sau vào Nhà Nội');
    expect(pointer?['familyIds'], containsAll([fid1, fid2]));
  });

  test(
      'đổi sang nhà mình đã bị bỏ ra: quay về nhà cũ và báo lỗi',
      () async {
    final backend = MemoryBackend();
    final setup = await _buildSetup(backend);
    final cloud = setup.cloud;
    final state = setup.state;
    final user = await setup.auth.signInWithGoogle();

    state.completeOnboardingCreateNew(
      fullName: 'Nguyễn Hùng',
      familyName: 'Nhà Nội',
    );
    final fid1 = await cloud.family.createFamily(user);
    await cloud.sync.flush();
    final fid2 = await cloud.family.createAdditionalFamily(
      user,
      name: 'Nhà Ngoại',
    );
    await cloud.sync.flush();

    final other = MemoryRemoteStore.client(backend, 'other');
    await other.apply([
      DeleteOp('families/$fid1/members', user.uid),
    ], deviceId: 'other');

    await cloud.family.switchFamily(user, fid1);
    await cloud.family.settleSwitch();
    expect(state.cloudFamilyId, fid2);
    expect(state.spaceSettings(AppSpace.family).name, 'Nhà Ngoại');
    expect(cloud.family.switchErrorListenable.value, isA<StateError>());
    expect(await setup.syncStore.readJson('sync_local_copy_$fid1'), isNull);
    expect(cloud.family.switchingListenable.value, isFalse);
  });

  test(
      'bị mời ra khỏi nhà đang cất trên máy: lần nạp danh sách nhà sau xoá '
      'bản cất đó; đổi qua lại vẫn giữ đúng tên nhà', () async {
    final backend = MemoryBackend();
    final setup = await _buildSetup(backend);
    final cloud = setup.cloud;
    final state = setup.state;
    final user = await setup.auth.signInWithGoogle();

    state.completeOnboardingCreateNew(
      fullName: 'Nguyễn Hùng',
      familyName: 'Nhà Nội',
    );
    final fid1 = await cloud.family.createFamily(user);
    await cloud.sync.flush();
    final fid2 = await cloud.family.createAdditionalFamily(
      user,
      name: 'Nhà Ngoại',
    );
    await cloud.sync.flush();

    await cloud.family.switchFamily(user, fid1);
    await cloud.family.settleSwitch();
    await cloud.family.switchFamily(user, fid2);
    await cloud.family.settleSwitch();
    final names = {
      for (final s in state.spacesOfType(AppSpace.family)) s.id: s.settings.name,
    };
    expect(names[fid1], 'Nhà Nội');
    expect(names[fid2], 'Nhà Ngoại');
    expect(await setup.syncStore.readJson('sync_local_copy_$fid1'), isNotNull);

    final other = MemoryRemoteStore.client(backend, 'other');
    await other.apply([
      DeleteOp('families/$fid1/members', user.uid),
    ], deviceId: 'other');

    await cloud.family.refreshKnownFamilies(user);
    expect(await setup.syncStore.readJson('sync_local_copy_$fid1'), isNull);
    expect(await setup.syncStore.readJson('sync_shadow_$fid1'), isNull);
    expect(state.cloudFamilyId, fid2);
    expect(state.spacesOfType(AppSpace.family).map((s) => s.id),
        isNot(contains(fid1)));
  });

  testWidgets(
      'N-02: bấm nút bánh răng của gia đình chưa active chuyển sang đúng cloudFamilyId trước khi mở Cài đặt',
      (t) async {
    final backend = MemoryBackend();
    late CloudServices cloud;
    late FamilyHubState state;
    late String fid1;
    late String fid2;
    await _awaitInTest(t, () async {
      final setup = await _buildSetup(backend, t);
      cloud = setup.cloud;
      state = setup.state;
      final user = await setup.auth.signInWithGoogle();
      state.completeOnboardingCreateNew(
        fullName: 'Nguyễn Hùng',
        familyName: 'Nhà Nội',
      );
      fid1 = await cloud.family.createFamily(user);
      fid2 = await cloud.family.createAdditionalFamily(
        user,
        name: 'Nhà Ngoại',
      );
      await cloud.family.switchFamily(user, fid1);
      await cloud.family.settleSwitch();
    }());
    expect(state.cloudFamilyId, fid1);

    await t.binding.setSurfaceSize(const Size(412, 900));
    addTearDown(() async {
      await t.pumpWidget(const SizedBox.shrink());
      await _pumpFrames(t, 4);
      await t.binding.setSurfaceSize(null);
    });

    await t.pumpWidget(FamilyHubApp(initialState: state, cloud: cloud));
    await _pumpFrames(t, 8);

    // Mở bộ chọn Không gian trên AppBar
    await t.tap(find.byIcon(Icons.keyboard_arrow_down_rounded).first);
    await _pumpFrames(t, 12);

    final ngoaiCard = find.ancestor(
      of: find.text('Nhà Ngoại'),
      matching: find.byType(SoftSurfaceCard),
    );
    expect(ngoaiCard, findsOneWidget);
    final gearBtn = find.descendant(
      of: ngoaiCard,
      matching: find.byIcon(Icons.settings_outlined),
    );
    await t.tap(gearBtn);
    await _pumpFrames(t, 12);
    await _awaitInTest(t, cloud.family.settleSwitch());
    await _pumpFrames(t, 12);

    expect(state.cloudFamilyId, fid2);
    expect(state.spaceSettings(AppSpace.family).name, 'Nhà Ngoại');
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  testWidgets(
      'N-07 & Minor #1: switchFamily khi gắn FamilyHubApp giữ cache media của nhà cũ và unmount dừng personalSync',
      (t) async {
    final backend = MemoryBackend();
    final appStore = MemoryKeyValueStore();
    final syncStore = MemoryKeyValueStore();
    final cache = MemoryMediaLocalCache();
    final storage = MemoryStorageBackend();
    final auth = FakeAuthService(
      fakeGoogleEmail: 'hung@example.com',
      fakeGoogleName: 'Nguyễn Hùng',
    );
    final state = FamilyHubState(storage: appStore);
    late CloudServices cloud;
    late AuthUser user;
    late String fid1;
    late String fid2;
    late String stagedRef1;
    await _awaitInTest(t, () async {
      cloud = await buildCloudServicesWith(
        state: state,
        appStore: appStore,
        syncStore: syncStore,
        auth: auth,
        storageBackend: storage,
        mediaCache: cache,
        remoteFactory: (id) => MemoryRemoteStore.client(backend, id),
      );
      user = await auth.signInWithGoogle();
      state.completeOnboardingCreateNew(
        fullName: 'Nguyễn Hùng',
        familyName: 'Nhà Nội',
      );
      fid1 = await cloud.family.createFamily(user);
      final png =
          Uint8List.fromList(img.encodePng(img.Image(width: 64, height: 64)));
      stagedRef1 = await cloud.media!.stageImage(
        rawBytes: png,
        spaceScope: 'family',
        spaceId: fid1,
        category: 'avatars',
        recordId: state.myPersonId,
        fieldName: 'avatarPath',
      );
      state
          .updateUserProfile(state.userProfile.copyWith(avatarPath: stagedRef1));
      await cloud.sync.flush();
      fid2 = await cloud.family.createAdditionalFamily(user, name: 'Nhà Ngoại');
      await cloud.family.switchFamily(user, fid1);
      await cloud.family.settleSwitch();
    }());
    addTearDown(() async {
      await _awaitInTest(
          t, cloud.personalSync?.stop() ?? Future<void>.value());
      await _awaitInTest(t, cloud.clanSync?.stop() ?? Future<void>.value());
      await _awaitInTest(t, cloud.sync.stop());
      state.dispose();
    });

    await t.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(FamilyHubApp(initialState: state, cloud: cloud));
    await _pumpFrames(t, 8);

    final cachePath1 = stagedRef1.substring('storage:'.length);
    expect(await _awaitInTest(t, cache.readBytes(cachePath1)), isNotNull);

    await _awaitInTest(t, () async {
      await cloud.family.switchFamily(user, fid2);
      await cloud.family.settleSwitch();
    }());
    await _pumpFrames(t, 4);

    expect(state.cloudFamilyId, fid2);
    expect(
      await _awaitInTest(t, cache.readBytes(cachePath1)),
      isNotNull,
      reason:
          'AppRoot không được xoá cache media của fid1 khi chuyển sang fid2',
    );

    // Unmount FamilyHubApp -> AppRoot.dispose() phải dừng cả personalSync.
    await t.pumpWidget(const SizedBox.shrink());
    await _pumpFrames(t, 4);
    expect(cloud.personalSync?.status.value, SyncStatus.off);
  });
}
