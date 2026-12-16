import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_family_service.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/security/vault_crypto_service.dart';
import 'package:family_hub/core/security/vault_file_store_io.dart';
import 'package:family_hub/core/security/vault_key_storage.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:flutter_test/flutter_test.dart';

class _RecordingAlarmService extends MockLocalAlarmService {
  final List<int> scheduledIds = [];
  final List<int> cancelledIds = [];

  @override
  Future<void> cancelReminder(int id) {
    cancelledIds.add(id);
    return super.cancelReminder(id);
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
    scheduledIds.add(id);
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
    scheduledIds.add(id);
    return super.scheduleOneShotReminder(
      id: id,
      title: title,
      body: body,
      time: time,
      isEmergency: isEmergency,
      payload: payload,
    );
  }
}

class _Clock {
  DateTime now = DateTime.utc(2026, 12, 5, 9, 0);
  DateTime call() => now;
}

class _TestDevice {
  _TestDevice(
    this.id,
    this.backend,
    this.clock, {
    MemoryKeyValueStore? store,
    _RecordingAlarmService? alarms,
  })  : store = store ?? MemoryKeyValueStore(),
        alarms = alarms ?? _RecordingAlarmService();

  final String id;
  final MemoryBackend backend;
  final _Clock clock;
  final MemoryKeyValueStore store;
  final _RecordingAlarmService alarms;
  late FamilyHubState state;
  late MemoryRemoteStore remote;
  late SyncEngine sync;
  late CloudFamilyService cloud;

  void initEmpty({VaultCryptoService? cryptoService}) {
    state = FamilyHubState(
      storage: store,
      alarmService: alarms,
      cryptoService: cryptoService,
    );
    _wire();
  }

  Future<void> reopen() async {
    state = FamilyHubState(storage: store, alarmService: alarms);
    await state.loadFromStorage(enableFirstRunOnboarding: true);
    _wire();
  }

  void _wire() {
    remote = MemoryRemoteStore.client(backend, id);
    sync = SyncEngine(
      state: state,
      remote: remote,
      local: store,
      deviceId: id,
    );
    cloud = CloudFamilyService(
      remote: remote,
      state: state,
      sync: sync,
      now: clock.call,
    );
  }
}

Future<void> _settle() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

String _futureDate(int daysAhead) {
  final d = DateTime.now().add(Duration(days: daysAhead));
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

void main() {
  test(
      '1. Máy mới mở lên không có dữ liệu mẫu và không đặt nhắc nào',
      () async {
    final store = MemoryKeyValueStore();
    final alarms = _RecordingAlarmService();
    final state = FamilyHubState(storage: store, alarmService: alarms);
    addTearDown(state.dispose);

    await state.loadFromStorage(enableFirstRunOnboarding: true);

    expect(state.needsOnboarding, isTrue);
    expect(state.isExploreMode, isFalse);

    expect(state.expenses, isEmpty);
    expect(state.medicineDoses, isEmpty);
    expect(state.tasks, isEmpty);
    expect(state.customEvents, isEmpty);
    expect(state.vaultDocs, isEmpty);
    expect(state.appSettings.vaultPin, isEmpty);
    expect(state.appSettings.vaultPinInitialized, isFalse);
    expect(state.verifyAppPin('1234'), isFalse);

    expect(state.genealogy.members, isEmpty);
    expect(state.genealogy.history, isEmpty);
    expect(state.allPersons, isEmpty);
    expect(state.spaceSettings(AppSpace.family).members, isEmpty);
    expect(state.spaceSettings(AppSpace.clan).members, isEmpty);

    final clan = state.spaceSettings(AppSpace.clan);
    expect(clan.clanHometown, isEmpty);
    expect(clan.clanHeadName, isEmpty);
    expect(clan.clanBranch, isEmpty);
    expect(clan.genealogyBookPreface, isEmpty);

    expect(state.authAccount.email, isEmpty);
    expect(state.userProfile.email, isEmpty);
    expect(state.userProfile.fullName, isEmpty);
    expect(state.emergencyGrant.grantedToName, isEmpty);
    expect(state.emergencyGrant.active, isFalse);

    final serialized = jsonEncode(state.toJson());
    expect(serialized, isNot(contains('hung.nguyen@familyhub.vn')));
    expect(serialized, isNot(contains('Trần Thị Mai')));

    expect(alarms.scheduledIds, isEmpty);
    expect(await alarms.getActiveAlarms(), isEmpty);
    expect(await store.readJson(FamilyHubState.storageKey), isNull);
    expect(await store.readJson(FamilyHubState.demoStorageKey), isNull);
  });

  test(
      '2. "Dùng thử" rồi thoát thì sổ thật vẫn trống',
      () async {
    final store = MemoryKeyValueStore();
    final alarms = _RecordingAlarmService();
    final state = FamilyHubState(storage: store, alarmService: alarms);
    addTearDown(state.dispose);

    await state.loadFromStorage(enableFirstRunOnboarding: true);
    await state.enterExploreMode();

    expect(state.isExploreMode, isTrue);
    expect(state.needsOnboarding, isFalse);
    expect(state.expenses, isNotEmpty);
    expect(state.tasks, isNotEmpty);
    expect(state.vaultDocs, isNotEmpty);
    expect(state.genealogy.members, isNotEmpty);
    expect(alarms.scheduledIds, isEmpty);
    expect(await alarms.getActiveAlarms(), isEmpty);

    // Sửa và thêm dữ liệu trong chế độ dùng thử
    state.addSharedNote('Ghi chú dùng thử', 'Chỉ nằm ở bản mẫu',
        spaceOwner: 'PERSONAL');
    state.addExpense(const ExpenseRecord(
      id: 'demo_exp_extra',
      title: 'Chi tiêu dùng thử',
      amount: 95000,
      category: 'Sinh hoạt',
      isShared: true,
      date: '05/12/2026',
      spaceOwner: AppSpace.family,
    ));
    state.addTask(HouseholdTask(
      id: 'demo_task_extra',
      title: 'Việc dùng thử có nhắc',
      assignee: 'Nguyễn Hùng',
      dueDate: _futureDate(2),
      dueTime: '09:00',
      remindBefore: 15,
      spaceOwner: AppSpace.family,
    ));
    await state.addMedicineDose(
      title: 'Thuốc dùng thử',
      timeLabel: '08:30',
      dosage: '1 viên',
      memberName: 'Nguyễn Hùng',
    );
    state.updateUserProfile(
      state.userProfile.copyWith(fullName: 'Tên Sửa Trong Dùng Thử'),
    );
    await state.flushPersistence();
    await _settle();

    final demoJson = await store.readJson(FamilyHubState.demoStorageKey);
    expect(demoJson, isNotNull);
    expect(jsonEncode(demoJson), contains('demo_exp_extra'));
    expect(jsonEncode(demoJson), contains('Ghi chú dùng thử'));
    expect(jsonEncode(demoJson), contains('Tên Sửa Trong Dùng Thử'));
    expect(await store.readJson(FamilyHubState.storageKey), isNull);
    expect(alarms.scheduledIds, isEmpty);
    expect(await alarms.getActiveAlarms(), isEmpty);

    await state.exitExploreMode();
    await _settle();

    expect(state.isExploreMode, isFalse);
    expect(state.needsOnboarding, isTrue);
    expect(state.expenses, isEmpty);
    expect(state.tasks, isEmpty);
    expect(state.medicineDoses, isEmpty);
    expect(state.customEvents, isEmpty);
    expect(state.sharedNotes, isEmpty);
    expect(state.vaultDocs, isEmpty);
    expect(state.genealogy.members, isEmpty);
    expect(state.genealogy.history, isEmpty);
    expect(state.allPersons, isEmpty);
    expect(state.userProfile.fullName, isEmpty);
    expect(state.appSettings.vaultPin, isEmpty);
    expect(await store.readJson(FamilyHubState.storageKey), isNull);
    expect(await store.readJson(FamilyHubState.demoStorageKey), isNull);
    expect(alarms.scheduledIds, isEmpty);
    expect(await alarms.getActiveAlarms(), isEmpty);
  });

  test(
      '3. Tạo nhà, sửa tên thì members/{uid}.name đổi theo (cả quản trị lẫn thành viên thường)',
      () async {
    final clock = _Clock();
    final backend = MemoryBackend(clock: clock.call);

    final admin = _TestDevice('A', backend, clock)..initEmpty();
    admin.state.completeOnboardingCreateNew(
      fullName: 'Nguyễn Hồ Sơ Quản Trị',
      familyName: 'Nhà Họ Nguyễn',
    );
    const adminUser = AuthUser(
      uid: 'uid_admin_e2e',
      email: 'admin@example.com',
      displayName: 'Google Display Admin',
      providers: ['google.com'],
    );

    final member = _TestDevice('B', backend, clock)..initEmpty();
    member.state.completeOnboardingCreateNew(
      fullName: 'Trần Hồ Sơ Thành Viên',
      familyName: 'Nhà Riêng B',
    );
    const memberUser = AuthUser(
      uid: 'uid_member_e2e',
      email: 'member@example.com',
      displayName: 'Google Display Member',
      providers: ['google.com'],
    );

    addTearDown(() async {
      await admin.sync.stop();
      await member.sync.stop();
      admin.state.dispose();
      member.state.dispose();
    });

    // 1. Quản trị tạo nhà -> members/{adminUid}.name dùng tên hồ sơ (không dùng displayName Google)
    final fid = await admin.cloud.createFamily(adminUser);
    await admin.sync.flush();
    await _settle();

    final adminServerInitial =
        await admin.remote.getDoc('families/$fid/members', adminUser.uid);
    expect(adminServerInitial, isNotNull);
    expect(adminServerInitial!['name'], 'Nguyễn Hồ Sơ Quản Trị');

    // 2. Quản trị đổi tên hồ sơ -> members/{adminUid}.name, PersonRecord, SpaceMember và cây gia phả đều đổi theo
    final adminPid = admin.state.myPersonId;
    admin.state.updateUserProfile(
      admin.state.userProfile.copyWith(fullName: 'Nguyễn Quản Trị Đã Sửa'),
    );
    await admin.sync.flush();
    await _settle();

    final adminServerUpdated =
        await admin.remote.getDoc('families/$fid/members', adminUser.uid);
    expect(adminServerUpdated!['name'], 'Nguyễn Quản Trị Đã Sửa');
    expect(admin.state.personForId(adminPid)!.fullName,
        'Nguyễn Quản Trị Đã Sửa');
    expect(
      admin.state
          .spaceSettings(AppSpace.family)
          .members
          .firstWhere((m) => m.effectivePersonId == adminPid)
          .name,
      'Nguyễn Quản Trị Đã Sửa',
    );
    expect(
      admin.state.genealogy.findMember(adminPid)!.name,
      'Nguyễn Quản Trị Đã Sửa',
    );

    // 3. Thành viên thường vào nhà bằng mã mời với tên hồ sơ riêng
    final code = await admin.cloud.createInviteCode();
    final joinRes = await member.cloud.joinWithCode(memberUser, code);
    expect(joinRes, JoinResult.joined);
    await member.sync.flush();
    await _settle();

    final memberServerInitial =
        await member.remote.getDoc('families/$fid/members', memberUser.uid);
    expect(memberServerInitial, isNotNull);
    expect(memberServerInitial!['name'], 'Trần Hồ Sơ Thành Viên');
    expect(memberServerInitial['level'], 'member');

    // 4. Thành viên thường sửa tên hồ sơ -> members/{memberUid}.name cũng đổi theo trên server
    final memberPid = member.state.myPersonId;
    member.state.updateUserProfile(
      member.state.userProfile.copyWith(fullName: 'Trần Thành Viên Đã Sửa'),
    );
    await member.sync.flush();
    await _settle();

    final memberServerUpdated =
        await member.remote.getDoc('families/$fid/members', memberUser.uid);
    expect(memberServerUpdated!['name'], 'Trần Thành Viên Đã Sửa');
    expect(member.state.personForId(memberPid)!.fullName,
        'Trần Thành Viên Đã Sửa');
    expect(
      member.state
          .spaceSettings(AppSpace.family)
          .members
          .firstWhere((m) => m.effectivePersonId == memberPid)
          .name,
      'Trần Thành Viên Đã Sửa',
    );
    expect(
      admin.state
          .spaceSettings(AppSpace.family)
          .members
          .firstWhere((m) => m.effectivePersonId == memberPid)
          .name,
      'Trần Thành Viên Đã Sửa',
    );
  });

  test(
      '4. Đăng nhập ở máy thứ hai thì hồ sơ trỏ đúng người',
      () async {
    final clock = _Clock();
    final backend = MemoryBackend(clock: clock.call);
    const sameUser = AuthUser(
      uid: 'uid_multi_device',
      email: 'nha@example.com',
      displayName: 'Tài Khoản Google',
      providers: ['google.com'],
    );

    final device1 = _TestDevice('D1', backend, clock)..initEmpty();
    device1.state.completeOnboardingCreateNew(
      fullName: 'Lê Văn Minh',
      nickname: 'Anh Minh',
      gender: PersonGender.male,
      birthDate: '18/05/1986',
      phone: '0912345678',
      province: 'Đà Nẵng',
      familyName: 'Nhà Anh Minh',
      quickRelatives: const [
        (
          name: 'Phạm Thị Lan',
          relation: 'Vợ',
          gender: PersonGender.female,
          phone: '0987654321',
        ),
      ],
    );

    final device2 = _TestDevice('D2', backend, clock)..initEmpty();
    await device2.state.loadFromStorage(enableFirstRunOnboarding: true);
    expect(device2.state.needsOnboarding, isTrue);

    addTearDown(() async {
      await device1.sync.stop();
      await device2.sync.stop();
      device1.state.dispose();
      device2.state.dispose();
    });

    await device1.cloud.createFamily(sameUser);
    await device1.sync.flush();
    await _settle();

    final expectedPid = device1.state.myPersonId;
    expect(expectedPid, isNotEmpty);
    expect(device1.state.genealogy.findMember(expectedPid), isNotNull);

    final resumed = await device2.cloud.resumeFamily(sameUser);
    expect(resumed, isTrue);
    await _settle();

    expect(device2.state.myPersonId, isNotEmpty);
    expect(device2.state.myPersonId, expectedPid);
    expect(device2.state.myPersonId, device2.state.authAccount.cloudPersonId);
    expect(device2.state.authAccount.claimedPersonId, device2.state.myPersonId);
    expect(
      device2.state.userProfile.linkedGenealogyMemberId,
      device2.state.myPersonId,
    );

    final fmSelf = device2.state
        .spaceSettings(AppSpace.family)
        .members
        .where((m) => m.id == 'fm_self')
        .firstOrNull;
    expect(fmSelf, isNotNull);
    expect(fmSelf!.effectivePersonId, device2.state.myPersonId);
    expect(fmSelf.name, 'Lê Văn Minh');

    expect(device2.state.userProfile.fullName, 'Lê Văn Minh');
    expect(device2.state.userProfile.nickname, 'Anh Minh');
    expect(device2.state.userProfile.gender, PersonGender.male);
    expect(device2.state.userProfile.birthDate, '18/05/1986');
    expect(device2.state.userProfile.phone, '0912345678');
    expect(device2.state.userProfile.province, 'Đà Nẵng');

    final personOnDevice2 = device2.state.personForId(device2.state.myPersonId);
    expect(personOnDevice2, isNotNull);
    expect(personOnDevice2!.fullName, 'Lê Văn Minh');
    expect(personOnDevice2.province, 'Đà Nẵng');

    // Khi người này có trên cây gia phả và mở lại máy 2: egoMemberId cũng trỏ đúng
    device2.state.genealogy.addMember(ClanMember(
      id: expectedPid,
      name: 'Lê Văn Minh',
      relation: 'Tôi (Chủ hộ)',
      branch: 'Chi chính',
      generation: 2,
      isAlive: true,
    ));
    await device2.state.flushPersistence();
    await device2.sync.stop();
    await device2.reopen();
    expect(device2.state.myPersonId, expectedPid);
    expect(device2.state.genealogy.egoMemberId, expectedPid);
  });

  test(
      '5. Chọn "Tôi trên cây" không đổi tên người khác',
      () async {
    final state = FamilyHubState(storage: MemoryKeyValueStore());
    addTearDown(state.dispose);

    state.completeOnboardingCreateNew(
      fullName: 'Nguyễn Văn A',
      nickname: 'Anh A',
      gender: PersonGender.male,
      birthDate: '10/03/1990',
      phone: '0901112223',
      province: 'Hà Nội',
      familyName: 'Nhà A',
    );
    final personAId = state.myPersonId;
    expect(state.personForId(personAId)!.lifecycleStatus,
        PersonLifecycleStatus.claimed);

    const personBId = 'gm_person_b';
    state.genealogy.addMember(const ClanMember(
      id: personBId,
      name: 'Trần Thị B',
      relation: 'Cô',
      branch: 'Chi 1',
      generation: 1,
      birthDate: '22/11/1972',
      birthYear: 1972,
      phone: '0988777666',
      province: 'Huế',
      gender: 'female',
      isAlive: true,
    ));
    state.addSpaceMember(
      AppSpace.family,
      const SpaceMember(
        id: 'fm_b',
        personId: personBId,
        name: 'Trần Thị B',
        relation: 'Cô',
        role: 'Thành viên',
        phone: '0988777666',
        province: 'Huế',
        birthDate: '22/11/1972',
      ),
    );
    state.syncPersonFields(
      personId: personBId,
      birthDate: '22/11/1972',
      gender: PersonGender.female,
    );

    final personBRecordBefore = state.personForId(personBId)!;
    final personBTreeBefore = state.genealogy.findMember(personBId)!;
    expect(personBRecordBefore.lifecycleStatus, PersonLifecycleStatus.managed);

    state.linkMyGenealogyMember(personBId);

    expect(state.userProfile.linkedGenealogyMemberId, personBId);
    expect(state.authAccount.claimedPersonId, personBId);
    expect(state.myPersonId, personBId);
    expect(state.genealogy.egoMemberId, personBId);

    // Person A bị bỏ đánh dấu claimed nhưng giữ nguyên dữ liệu
    final personAAfter = state.personForId(personAId)!;
    expect(personAAfter.lifecycleStatus, PersonLifecycleStatus.managed);
    expect(personAAfter.claimedByAccountId, isNull);
    expect(personAAfter.fullName, 'Nguyễn Văn A');

    // Person B trở thành claimed và giữ nguyên tên, SĐT, ngày sinh, năm sinh, giới tính
    final personBAfter = state.personForId(personBId)!;
    expect(personBAfter.lifecycleStatus, PersonLifecycleStatus.claimed);
    expect(personBAfter.claimedByAccountId, state.authAccount.id);
    expect(personBAfter.fullName, personBRecordBefore.fullName);
    expect(personBAfter.phone, personBRecordBefore.phone);
    expect(personBAfter.birthDate, personBRecordBefore.birthDate);
    expect(personBAfter.birthYear, personBRecordBefore.birthYear);
    expect(personBAfter.gender, personBRecordBefore.gender);

    final personBTreeAfter = state.genealogy.findMember(personBId)!;
    expect(personBTreeAfter.name, personBTreeBefore.name);
    expect(personBTreeAfter.phone, personBTreeBefore.phone);
    expect(personBTreeAfter.birthDate, personBTreeBefore.birthDate);
    expect(personBTreeAfter.birthYear, personBTreeBefore.birthYear);
    expect(personBTreeAfter.gender, personBTreeBefore.gender);
  });

  test(
      '6. Đăng xuất rồi đăng nhập tài khoản khác thì không còn gì của người trước',
      () async {
    final clock = _Clock();
    final backend = MemoryBackend(clock: clock.call);
    final sharedStore = MemoryKeyValueStore();
    final alarmsA = _RecordingAlarmService();

    final tempDir = Directory.systemTemp.createTempSync('fh_e2e_account_a_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final crypto = VaultCryptoService(
      keyStorage: MemoryVaultKeyStorage(),
      fileStore: IoVaultFileStore(directoryPath: tempDir.path),
    );
    final enc = crypto.encryptBytes(Uint8List.fromList([1, 2, 3, 4, 5]));
    final encFile = File('${tempDir.path}/so_do_a.enc')
      ..writeAsBytesSync(enc.cipherBytes);
    final pageFile = File('${tempDir.path}/so_do_a_p2.enc')
      ..writeAsBytesSync(enc.cipherBytes);

    final auth = FakeAuthService();
    final userA = await auth.registerWithEmail(
      'account_a@example.com',
      'secret123',
      displayName: 'Nguyễn Văn A',
    );
    final devA = _TestDevice(
      'DEV_A',
      backend,
      clock,
      store: sharedStore,
      alarms: alarmsA,
    )..initEmpty(cryptoService: crypto);
    devA.state.completeOnboardingCreateNew(
      fullName: 'Nguyễn Văn A',
      nickname: 'Anh A',
      gender: PersonGender.male,
      birthDate: '01/01/1985',
      phone: '0901234567',
      province: 'Hà Nội',
      familyName: 'Nhà Tài Khoản A',
      quickRelatives: const [
        (
          name: 'Lê Thị A2',
          relation: 'Vợ',
          gender: PersonGender.female,
          phone: '0907654321',
        ),
      ],
    );
    final fidA = await devA.cloud.createFamily(userA);

    // Dữ liệu Gia đình
    devA.state.addTask(HouseholdTask(
      id: 'task_fam_a',
      title: 'Việc nhà A',
      assignee: 'Nguyễn Văn A',
      dueDate: _futureDate(2),
      dueTime: '09:00',
      remindBefore: 15,
      spaceOwner: AppSpace.family,
    ));
    devA.state.addExpense(const ExpenseRecord(
      id: 'exp_fam_a',
      title: 'Tiền điện nhà A',
      amount: 500000,
      category: 'Hoá đơn',
      isShared: true,
      date: '05/12/2026',
      spaceOwner: AppSpace.family,
    ));

    // Dữ liệu Cá nhân
    devA.state.addTask(const HouseholdTask(
      id: 'task_pers_a',
      title: 'Việc riêng của A',
      assignee: 'Nguyễn Văn A',
      dueDate: '10/12/2026',
      spaceOwner: AppSpace.personal,
    ));
    devA.state.addExpense(const ExpenseRecord(
      id: 'exp_pers_a',
      title: 'Cà phê riêng A',
      amount: 45000,
      category: 'Cá nhân',
      isShared: false,
      date: '05/12/2026',
      spaceOwner: AppSpace.personal,
    ));
    devA.state.addSharedNote('Ghi chú mật của A', 'Nội dung bí mật A',
        spaceOwner: 'PERSONAL');

    // Dữ liệu Dòng họ
    devA.state.createClan(
      name: 'Đại Tộc Nguyễn A',
      templePlace: 'Từ đường Chi 3',
      side: 'noi',
    );
    devA.state.updateSpaceSettings(
      devA.state.spaceSettings(AppSpace.clan).copyWith(
            clanBranch: 'Chi 3',
            clanHeadName: 'Cụ Nguyễn A',
            clanHometown: 'Nam Định',
            genealogyBookPreface: 'Lời tựa gia phả A',
          ),
    );
    devA.state.addTask(const HouseholdTask(
      id: 'task_clan_a',
      title: 'Giỗ họ A',
      assignee: '',
      dueDate: '20/12/2026',
      spaceOwner: AppSpace.clan,
    ));

    // Gia phả + lịch sử sửa cây
    final selfTreeId = devA.state.myPersonId;
    devA.state.genealogy.addMember(
      ClanMember(
        id: 'gm_child_a',
        name: 'Nguyễn Con A',
        relation: 'Con trai',
        branch: 'Chi chính',
        generation: 3,
        isAlive: true,
        parentId: selfTreeId,
      ),
    );
    devA.state.genealogy.updateMember(
      devA.state.genealogy.findMember(selfTreeId)!.copyWith(
            biography: 'Tiểu sử của A',
          ),
    );
    expect(devA.state.genealogy.history, isNotEmpty);

    // Két giấy tờ (tệp mã hoá thật trên đĩa + PIN riêng) + nhắc thuốc
    devA.state.addVaultDocument(VaultDocument(
      id: 'vault_a_1',
      title: 'Sổ đỏ của A',
      type: 'Sổ Đỏ',
      encryptedSize: '2 KB',
      updatedAt: '05/12/2026',
      spaceOwner: 'PERSONAL',
      encryptedFilePath: encFile.path,
      pagePaths: [pageFile.path],
      ivBase64: enc.ivBase64,
    ));
    devA.state.updateAppPin('7391');
    devA.state.markSecurityUnlocked();
    await devA.state.addMedicineDose(
      title: 'Thuốc của A',
      timeLabel: '07:30',
      dosage: '1 viên',
      memberName: 'Nguyễn Văn A',
      spaceOwner: AppSpace.personal,
    );

    await devA.sync.flush();
    await devA.state.flushPersistence();
    await sharedStore.writeJson(FamilyHubState.demoStorageKey, {'demo': true});
    await _settle();

    expect(encFile.existsSync(), isTrue);
    expect(pageFile.existsSync(), isTrue);
    expect(devA.state.isSecuritySessionUnlocked, isTrue);
    expect(await alarmsA.getActiveAlarms(), isNotEmpty);

    // Đăng xuất tài khoản A
    await devA.cloud.signOutAndClear();
    await auth.signOut();
    await _settle();

    expect(await sharedStore.readJson(FamilyHubState.storageKey), isNull);
    expect(await sharedStore.readJson(FamilyHubState.demoStorageKey), isNull);
    expect(await sharedStore.readJson('sync_shadow_$fidA'), isNull);
    expect(encFile.existsSync(), isFalse);
    expect(pageFile.existsSync(), isFalse);
    expect(alarmsA.cancelAllCalls, greaterThanOrEqualTo(1));
    expect(await alarmsA.getActiveAlarms(), isEmpty);

    expect(devA.state.needsOnboarding, isTrue);
    expect(devA.state.isCloudBound, isFalse);
    expect(devA.state.tasks, isEmpty);
    expect(devA.state.expenses, isEmpty);
    expect(devA.state.sharedNotes, isEmpty);
    expect(devA.state.vaultDocs, isEmpty);
    expect(devA.state.medicineDoses, isEmpty);
    expect(devA.state.genealogy.members, isEmpty);
    expect(devA.state.genealogy.history, isEmpty);
    expect(devA.state.hasClan, isFalse);
    expect(devA.state.appSettings.vaultPin, isEmpty);
    expect(devA.state.userProfile.fullName, isEmpty);
    expect(devA.state.isSecuritySessionUnlocked, isFalse);
    devA.state.dispose();

    // Mô phỏng khởi động lại app trên cùng kho lưu trữ, rồi đăng nhập tài khoản B
    final alarmsB = _RecordingAlarmService();
    final devB = _TestDevice(
      'DEV_B',
      backend,
      clock,
      store: sharedStore,
      alarms: alarmsB,
    );
    await devB.reopen();
    addTearDown(() async {
      await devB.sync.stop();
      devB.state.dispose();
    });

    expect(devB.state.needsOnboarding, isTrue);
    expect(devB.state.isExploreMode, isFalse);
    expect(devB.state.tasks, isEmpty);
    expect(devB.state.expenses, isEmpty);
    expect(devB.state.sharedNotes, isEmpty);
    expect(devB.state.vaultDocs, isEmpty);
    expect(devB.state.genealogy.members, isEmpty);
    expect(devB.state.appSettings.vaultPin, isEmpty);
    expect(alarmsB.scheduledIds, isEmpty);

    final userB = await auth.registerWithEmail(
      'account_b@example.com',
      'secret456',
      displayName: 'Trần Thị B',
    );
    devB.state.completeOnboardingCreateNew(
      fullName: 'Trần Thị B',
      familyName: 'Nhà Tài Khoản B',
    );
    final fidB = await devB.cloud.createFamily(userB);
    await devB.sync.flush();
    await devB.state.flushPersistence();
    await _settle();

    expect(fidB, isNot(fidA));
    expect(devB.state.needsOnboarding, isFalse);
    expect(devB.state.tasks, isEmpty);
    expect(devB.state.expenses, isEmpty);
    expect(devB.state.sharedNotes, isEmpty);
    expect(devB.state.vaultDocs, isEmpty);
    expect(devB.state.medicineDoses, isEmpty);
    expect(devB.state.hasClan, isFalse);
    expect(devB.state.spaceSettings(AppSpace.clan).clanHometown, isEmpty);
    expect(devB.state.spaceSettings(AppSpace.clan).genealogyBookPreface, isEmpty);
    expect(devB.state.appSettings.vaultPin, isEmpty);
    expect(devB.state.verifyAppPin('7391'), isFalse);
    expect(devB.state.userProfile.fullName, 'Trần Thị B');
    expect(devB.state.userProfile.email, 'account_b@example.com');
    expect(devB.state.genealogy.members.map((m) => m.name), ['Trần Thị B']);
    expect(devB.state.genealogy.history, isEmpty);

    final dumpB = jsonEncode(devB.state.toJson());
    expect(dumpB, isNot(contains('account_a@example.com')));
    expect(dumpB, isNot(contains('Nguyễn Văn A')));
    expect(dumpB, isNot(contains('Nhà Tài Khoản A')));
    expect(dumpB, isNot(contains('Đại Tộc Nguyễn A')));
    expect(dumpB, isNot(contains('Ghi chú mật của A')));
    expect(dumpB, isNot(contains('Sổ đỏ của A')));
    expect(dumpB, isNot(contains('Thuốc của A')));
  });
}
