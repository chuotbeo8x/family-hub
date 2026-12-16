import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_family_service.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/utils/lunar_calendar.dart';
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

class _DelayedAsyncAlarmService extends _RecordingAlarmService {
  final List<String> ops = [];

  @override
  Future<void> cancelReminder(int id) async {
    cancelledIds.add(id);
    ops.add('cancel_start:$id');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await super.cancelReminder(id);
    ops.add('cancel_end:$id');
  }

  @override
  Future<void> scheduleMedicineReminder({
    required int id,
    required String title,
    required String body,
    required DateTime time,
    bool weekly = false,
    String? payload,
  }) async {
    ops.add('med_start:$id');
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await super.scheduleMedicineReminder(
      id: id,
      title: title,
      body: body,
      time: time,
      weekly: weekly,
      payload: payload,
    );
    ops.add('med_end:$id');
  }

  @override
  Future<void> scheduleOneShotReminder({
    required int id,
    required String title,
    required String body,
    required DateTime time,
    bool isEmergency = false,
    String? payload,
  }) async {
    ops.add('one_start:$id');
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await super.scheduleOneShotReminder(
      id: id,
      title: title,
      body: body,
      time: time,
      isEmergency: isEmergency,
      payload: payload,
    );
    ops.add('one_end:$id');
  }
}

String _ddMmYyyy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

HouseholdTask _futureTask(String id, {String title = 'Việc thật'}) {
  final d = DateTime.now().add(const Duration(days: 2));
  return HouseholdTask(
    id: id,
    title: title,
    assignee: 'Bình',
    dueDate: _ddMmYyyy(d),
    dueTime: '09:00',
    remindBefore: 30,
    spaceOwner: AppSpace.family,
  );
}

CustomCalendarEvent _futureEvent(String id, {String title = 'Sự kiện thật'}) {
  final d = DateTime.now().add(const Duration(days: 3));
  return CustomCalendarEvent(
    id: id,
    title: title,
    solarDate: SolarDate(day: d.day, month: d.month, year: d.year),
    lunarLabel: 'Ngày tốt',
    startTime: '10:00',
    remindBefore: 15,
    spaceOwner: AppSpace.family,
  );
}

void main() {
  test(
      '1. Máy mới mở loadFromStorage(enableFirstRunOnboarding: true) khi storage trống thì trống và không đặt nhắc giờ nào',
      () async {
    final store = MemoryKeyValueStore();
    final alarms = _RecordingAlarmService();
    final state = FamilyHubState(storage: store, alarmService: alarms);

    await state.loadFromStorage(enableFirstRunOnboarding: true);

    expect(state.needsOnboarding, isTrue);
    expect(state.isExploreMode, isFalse);
    expect(state.expenses, isEmpty);
    expect(state.tasks, isEmpty);
    expect(state.medicineDoses, isEmpty);
    expect(state.vaultDocs, isEmpty);
    expect(state.genealogy.members, isEmpty);
    expect(state.genealogy.history, isEmpty);
    expect(state.allPersons, isEmpty);
    expect(alarms.scheduledIds, isEmpty);
    expect(await alarms.getActiveAlarms(), isEmpty);
    expect(await store.readJson(FamilyHubState.storageKey), isNull);
    expect(await store.readJson(FamilyHubState.demoStorageKey), isNull);
  });

  group('2. enterExploreMode tách kho family_hub_demo', () {
    test(
        'khi chưa có sổ thật: ghi vào family_hub_demo, family_hub_state_v1 vẫn null, thêm thuốc/việc/sự kiện không đặt nhắc và không phát localChanges',
        () async {
      final store = MemoryKeyValueStore();
      final alarms = _RecordingAlarmService();
      final state = FamilyHubState(storage: store, alarmService: alarms);
      await state.loadFromStorage(enableFirstRunOnboarding: true);

      var localEvents = 0;
      final sub = state.localChanges.listen((_) => localEvents++);

      await state.enterExploreMode();
      await Future<void>.delayed(Duration.zero);

      expect(state.isExploreMode, isTrue);
      expect(state.needsOnboarding, isFalse);
      expect(state.expenses.any((e) => e.id == 'exp_1'), isTrue);
      expect(await store.readJson(FamilyHubState.demoStorageKey), isNotNull);
      expect(await store.readJson(FamilyHubState.storageKey), isNull);
      expect(alarms.scheduledIds, isEmpty);
      expect(await alarms.getActiveAlarms(), isEmpty);
      expect(localEvents, 0);

      await state.addMedicineDose(
        title: 'Thuốc thử',
        timeLabel: '08:30',
        dosage: '1 viên',
        memberName: 'Nguyễn Hùng',
      );
      state.addTask(_futureTask('demo_t1', title: 'Việc thử có nhắc'));
      state.addCustomEvent(
          _futureEvent('demo_ev1', title: 'Sự kiện thử có nhắc'));
      await Future<void>.delayed(Duration.zero);

      expect(alarms.scheduledIds, isEmpty);
      expect(await alarms.getActiveAlarms(), isEmpty);
      expect(localEvents, 0);
      expect(await store.readJson(FamilyHubState.storageKey), isNull);

      final demoJson = await store.readJson(FamilyHubState.demoStorageKey);
      expect(demoJson, isNotNull);
      final demoTasks = (demoJson!['tasks'] as List).cast<Map>();
      expect(demoTasks.any((t) => t['id'] == 'demo_t1'), isTrue);
      final demoDoses = (demoJson['medicineDoses'] as List).cast<Map>();
      expect(demoDoses.any((d) => d['title'] == 'Thuốc thử'), isTrue);
      final demoEvents = (demoJson['customEvents'] as List).cast<Map>();
      expect(demoEvents.any((e) => e['id'] == 'demo_ev1'), isTrue);

      await sub.cancel();
    });

    test(
        'khi đã có sổ thật: lưu sổ thật vào family_hub_state_v1, mọi thao tác dùng thử chỉ ghi family_hub_demo và không đụng sổ thật',
        () async {
      final store = MemoryKeyValueStore();
      final alarms = _RecordingAlarmService();
      final state = FamilyHubState(storage: store, alarmService: alarms);
      state.completeOnboardingCreateNew(
        fullName: 'Trần Văn Bình',
        familyName: 'Nhà Bình',
      );
      state.addExpense(const ExpenseRecord(
        id: 'real_exp_1',
        title: 'Chi tiêu thật',
        amount: 150000,
        category: 'Sinh hoạt',
        isShared: true,
        date: '04/12/2026',
        spaceOwner: AppSpace.family,
      ));
      await state.flushPersistence();
      final realBefore = await store.readJson(FamilyHubState.storageKey);
      expect(realBefore, isNotNull);

      alarms.scheduledIds.clear();
      var localEvents = 0;
      final sub = state.localChanges.listen((_) => localEvents++);

      await state.enterExploreMode();
      await state.addMedicineDose(
        title: 'Thuốc mẫu thêm',
        timeLabel: '07:00',
        dosage: '1 viên',
        memberName: 'Nguyễn Hùng',
      );
      state.addTask(_futureTask('demo_t2', title: 'Việc mẫu thêm'));
      await Future<void>.delayed(Duration.zero);

      expect(alarms.scheduledIds, isEmpty);
      expect(localEvents, 0);
      expect(await store.readJson(FamilyHubState.demoStorageKey), isNotNull);
      final realAfter = await store.readJson(FamilyHubState.storageKey);
      expect(realAfter, equals(realBefore));

      await sub.cancel();
    });

    test('chặn enterExploreMode khi isCloudBound == true', () async {
      final state = FamilyHubState();
      state.completeOnboardingCreateNew(
        fullName: 'Trần Văn Bình',
        familyName: 'Nhà Bình',
      );
      state.bindCloudIdentity(
        uid: 'uid_1',
        personId: state.authAccount.claimedPersonId!,
        level: SpaceAccessLevel.admin,
        familyId: 'fam_1',
      );

      await expectLater(state.enterExploreMode(), throwsStateError);
    });
  });

  test(
      '3. exitExploreMode khi chưa có sổ thật: xoá family_hub_demo, family_hub_state_v1 vẫn null, về needsOnboarding == true và danh sách trống',
      () async {
    final store = MemoryKeyValueStore();
    final alarms = _RecordingAlarmService();
    final state = FamilyHubState(storage: store, alarmService: alarms);
    await state.loadFromStorage(enableFirstRunOnboarding: true);
    await state.enterExploreMode();
    state.addTask(_futureTask('demo_tmp', title: 'Việc lúc xem thử'));
    await Future<void>.delayed(Duration.zero);

    await state.exitExploreMode();
    await Future<void>.delayed(Duration.zero);

    expect(await store.readJson(FamilyHubState.demoStorageKey), isNull);
    expect(await store.readJson(FamilyHubState.storageKey), isNull);
    expect(state.needsOnboarding, isTrue);
    expect(state.isExploreMode, isFalse);
    expect(state.expenses, isEmpty);
    expect(state.tasks, isEmpty);
    expect(state.medicineDoses, isEmpty);
    expect(state.vaultDocs, isEmpty);
    expect(state.genealogy.members, isEmpty);
    expect(state.genealogy.history, isEmpty);
    expect(state.allPersons, isEmpty);
    expect(alarms.scheduledIds, isEmpty);
  });

  test(
      '4. exitExploreMode khi đã có sổ thật: xoá family_hub_demo, nạp lại đúng dữ liệu sổ thật không lẫn mục mẫu, và đặt lại nhắc cho dữ liệu thật',
      () async {
    final store = MemoryKeyValueStore();
    final alarms = _RecordingAlarmService();
    final state = FamilyHubState(storage: store, alarmService: alarms);
    state.completeOnboardingCreateNew(
      fullName: 'Trần Văn Bình',
      familyName: 'Nhà Bình',
    );
    state.updateUserProfile(
      state.userProfile.copyWith(email: 'binh@example.com'),
    );
    state.addExpense(const ExpenseRecord(
      id: 'real_exp_1',
      title: 'Chi tiêu thật',
      amount: 250000,
      category: 'Sinh hoạt',
      isShared: true,
      date: '04/12/2026',
      spaceOwner: AppSpace.family,
    ));
    state.addTask(_futureTask('real_task_1', title: 'Việc thật'));
    state.addVaultDocument(const VaultDocument(
      id: 'real_v1',
      title: 'Sổ hộ khẩu thật',
      type: 'Giấy tờ',
      encryptedSize: '1 MB',
      updatedAt: '04/12/2026',
    ));
    await state.addMedicineDose(
      title: 'Thuốc thật',
      timeLabel: '07:30',
      dosage: '1 viên',
      memberName: 'Trần Văn Bình',
    );
    final realDoseId = state.medicineDoses.single.alarmId;
    await state.flushPersistence();

    await state.enterExploreMode();
    expect(state.expenses.any((e) => e.id == 'exp_1'), isTrue);
    expect(state.expenses.any((e) => e.id == 'real_exp_1'), isFalse);

    alarms.scheduledIds.clear();
    await state.exitExploreMode();
    await Future<void>.delayed(Duration.zero);

    expect(await store.readJson(FamilyHubState.demoStorageKey), isNull);
    expect(state.needsOnboarding, isFalse);
    expect(state.isExploreMode, isFalse);
    expect(state.userProfile.fullName, 'Trần Văn Bình');
    expect(state.userProfile.email, 'binh@example.com');
    expect(state.expenses.map((e) => e.id), ['real_exp_1']);
    expect(state.tasks.map((t) => t.id), ['real_task_1']);
    expect(state.vaultDocs.map((d) => d.id), ['real_v1']);
    expect(state.medicineDoses.map((d) => d.alarmId), [realDoseId]);
    expect(state.expenses.any((e) => e.id == 'exp_1'), isFalse);

    final activeIds = (await alarms.getActiveAlarms()).map((a) => a.id).toSet();
    expect(activeIds, contains(realDoseId));
    expect(alarms.scheduledIds, contains(realDoseId));
    expect(alarms.scheduledIds.length, greaterThanOrEqualTo(2));

    // Mở lại app khi vẫn đang ở chế độ dùng thử (family_hub_demo còn trên đĩa):
    // không đặt nhắc nào lúc mở, thoát dùng thử thì khôi phục đúng sổ thật.
    await state.enterExploreMode();
    final alarmsOnReopen = _RecordingAlarmService();
    final reopened =
        FamilyHubState(storage: store, alarmService: alarmsOnReopen);
    await reopened.loadFromStorage(enableFirstRunOnboarding: true);
    expect(reopened.isExploreMode, isTrue);
    expect(alarmsOnReopen.scheduledIds, isEmpty);
    expect(await alarmsOnReopen.getActiveAlarms(), isEmpty);

    await reopened.exitExploreMode();
    expect(reopened.isExploreMode, isFalse);
    expect(reopened.expenses.map((e) => e.id), ['real_exp_1']);
    expect(
        (await alarmsOnReopen.getActiveAlarms()).map((a) => a.id),
        contains(realDoseId));
    reopened.dispose();
  });

  group('5. Nâng cấp máy cũ có isExploreMode hoặc onboardingCompleted == false (không có cloud)', () {
    for (final label in ['còn cờ isExploreMode', 'onboardingCompleted == false']) {
      test(label, () async {
        final store = MemoryKeyValueStore();
        final legacy = FamilyHubState.sample(storage: MemoryKeyValueStore());
        final json = legacy.toJson();
        final auth = Map<String, dynamic>.from(json['authAccount'] as Map);
        if (label == 'còn cờ isExploreMode') {
          auth['isExploreMode'] = true;
          auth['onboardingCompleted'] = true;
        } else {
          auth['isExploreMode'] = false;
          auth['onboardingCompleted'] = false;
        }
        json['authAccount'] = auth;
        await store.writeJson(FamilyHubState.storageKey, json);
        legacy.dispose();

        final alarms = _RecordingAlarmService();
        await alarms.scheduleMedicineReminder(
          id: 101,
          title: 'Mẫu 101',
          body: 'Mẫu',
          time: DateTime(2026, 12, 5, 8, 0),
        );
        await alarms.scheduleMedicineReminder(
          id: 9100,
          title: 'Mẫu 9100',
          body: 'Mẫu',
          time: DateTime(2026, 12, 5, 7, 0),
        );
        await alarms.scheduleOneShotReminder(
          id: 555,
          title: 'Nhắc cũ bất kỳ',
          body: 'Cũ',
          time: DateTime.now().add(const Duration(hours: 2)),
        );
        alarms.scheduledIds.clear();

        final upgraded = FamilyHubState(storage: store, alarmService: alarms);
        await upgraded.loadFromStorage(enableFirstRunOnboarding: true);

        expect(await store.readJson(FamilyHubState.storageKey), isNull);
        expect(alarms.cancelAllCalls, 1);
        expect(await alarms.getActiveAlarms(), isEmpty);
        expect(alarms.scheduledIds, isEmpty);
        expect(upgraded.needsOnboarding, isTrue);
        expect(upgraded.isExploreMode, isFalse);
        expect(upgraded.expenses, isEmpty);
        expect(upgraded.tasks, isEmpty);
        expect(upgraded.medicineDoses, isEmpty);
      });
    }
  });

  group('6. An toàn cloud khi nâng cấp máy cũ', () {
    test(
        'có cloudUid + cloudFamilyId dù onboardingCompleted == false và kèm isExploreMode vẫn KHÔNG xoá family_hub_state_v1',
        () async {
      final store = MemoryKeyValueStore();
      final seed = FamilyHubState(storage: MemoryKeyValueStore());
      seed.completeOnboardingCreateNew(
        fullName: 'Người Cloud',
        familyName: 'Nhà Cloud',
      );
      seed.addExpense(const ExpenseRecord(
        id: 'cloud_exp_1',
        title: 'Chi trên cloud',
        amount: 99000,
        category: 'Sinh hoạt',
        isShared: true,
        date: '04/12/2026',
        spaceOwner: AppSpace.family,
      ));
      final json = seed.toJson();
      final auth = Map<String, dynamic>.from(json['authAccount'] as Map);
      auth['cloudUid'] = 'uid_cloud_1';
      auth['cloudFamilyId'] = 'fam_cloud_1';
      auth['onboardingCompleted'] = false;
      auth['isExploreMode'] = true;
      json['authAccount'] = auth;
      await store.writeJson(FamilyHubState.storageKey, json);
      seed.dispose();

      final upgraded = FamilyHubState(storage: store);
      await upgraded.loadFromStorage(enableFirstRunOnboarding: true);

      expect(await store.readJson(FamilyHubState.storageKey), isNotNull);
      expect(upgraded.isCloudBound, isTrue);
      expect(upgraded.cloudFamilyId, 'fam_cloud_1');
      expect(upgraded.authAccount.cloudUid, 'uid_cloud_1');
      expect(upgraded.isExploreMode, isFalse);
      expect(upgraded.expenses.map((e) => e.id), ['cloud_exp_1']);
    });

    test(
        'chỉ có cloudUid hoặc chỉ có cloudFamilyId (thiếu cờ onboardingCompleted) cũng KHÔNG xoá family_hub_state_v1',
        () async {
      for (final authPatch in [
        {'cloudUid': 'uid_only', 'onboardingCompleted': false},
        {'cloudFamilyId': 'fam_only'},
      ]) {
        final store = MemoryKeyValueStore();
        final seed = FamilyHubState(storage: MemoryKeyValueStore());
        seed.completeOnboardingCreateNew(
          fullName: 'Người Cloud',
          familyName: 'Nhà Cloud',
        );
        seed.addTask(_futureTask('cloud_t1', title: 'Việc cloud'));
        final json = seed.toJson();
        final auth = Map<String, dynamic>.from(json['authAccount'] as Map);
        auth.remove('onboardingCompleted');
        auth.addAll(authPatch);
        json['authAccount'] = auth;
        await store.writeJson(FamilyHubState.storageKey, json);
        seed.dispose();

        final upgraded = FamilyHubState(storage: store);
        await upgraded.loadFromStorage(enableFirstRunOnboarding: true);

        expect(await store.readJson(FamilyHubState.storageKey), isNotNull);
        expect(upgraded.tasks.map((t) => t.id), ['cloud_t1']);
      }
    });
  });

  group('7. Nâng cấp máy cũ đã có sổ thật: dọn 1 lần giá trị trùng chữ mẫu, giữ nguyên giá trị tự đặt & ngân sách/PIN', () {
    test(
        'xoá/thay email mẫu, emergencyGrant mẫu, clan fields mẫu, genealogy.history; giữ nguyên monthlyBudget (kể cả 25tr/8tr) và vaultPin (kể cả 1234)',
        () async {
      final store = MemoryKeyValueStore();
      final seed = FamilyHubState.sample(storage: MemoryKeyValueStore());
      seed.genealogy.updateMember(
        seed.genealogy.findMember('m4')!.copyWith(biography: 'Sửa cũ'),
      );
      expect(seed.genealogy.history, isNotEmpty);

      final json = seed.toJson();
      final auth = Map<String, dynamic>.from(json['authAccount'] as Map);
      auth['onboardingCompleted'] = true;
      auth['isExploreMode'] = false;
      json['authAccount'] = auth;
      await store.writeJson(FamilyHubState.storageKey, json);
      seed.dispose();

      final alarms = _RecordingAlarmService();
      final upgraded = FamilyHubState(storage: store, alarmService: alarms);
      await upgraded.loadFromStorage(
        enableFirstRunOnboarding: true,
        signedInEmail: 'that@gmail.com',
      );

      expect(upgraded.needsOnboarding, isFalse);
      expect(upgraded.authAccount.email, 'that@gmail.com');
      expect(upgraded.userProfile.email, 'that@gmail.com');
      expect(upgraded.emergencyGrant.grantedToName, '');
      expect(upgraded.emergencyGrant.active, isFalse);

      final clan = upgraded.spaceSettings(AppSpace.clan);
      expect(clan.clanHometown, '');
      expect(clan.clanHeadName, '');
      expect(clan.clanBranch, '');
      expect(clan.genealogyBookPreface, '');
      final clanInstance = upgraded
          .spacesOfType(AppSpace.clan)
          .firstWhere((i) => i.id == upgraded.activeSpaceInstanceId(AppSpace.clan));
      expect(clanInstance.settings.clanHometown, '');
      expect(clanInstance.settings.clanHeadName, '');
      expect(clanInstance.settings.clanBranch, '');
      expect(clanInstance.settings.genealogyBookPreface, '');

      expect(upgraded.genealogy.history, isEmpty);

      // Không động vào monthlyBudget và vaultPin
      expect(upgraded.spaceSettings(AppSpace.family).monthlyBudget, 25000000);
      expect(upgraded.spaceSettings(AppSpace.personal).monthlyBudget, 8000000);
      expect(upgraded.appSettings.vaultPin, '1234');
      expect(upgraded.appSettings.vaultPinInitialized, isTrue);

      final mark = await store.readJson(FamilyHubState.migrationCleanSampleV1Key);
      expect(mark?['done'], isTrue);
    });

    test(
        'khi không truyền signedInEmail thì xoá email mẫu thành rỗng, vẫn xoá Trần Thị Mai (Vợ), và giữ nguyên giá trị người dùng đã sửa khác mẫu',
        () async {
      final store = MemoryKeyValueStore();
      final seed = FamilyHubState.sample(storage: MemoryKeyValueStore());
      final json = seed.toJson();
      final auth = Map<String, dynamic>.from(json['authAccount'] as Map);
      auth['onboardingCompleted'] = true;
      auth['isExploreMode'] = false;
      auth['email'] = 'hung.nguyen@familyhub.vn';
      json['authAccount'] = auth;

      final profile = Map<String, dynamic>.from(json['userProfile'] as Map);
      profile['email'] = 'rieng@example.com';
      json['userProfile'] = profile;

      json['emergencyGrant'] = {
        'grantedToName': 'Trần Thị Mai (Vợ)',
        'grantedToRelation': 'Vợ',
        'active': true,
        'expiresAtIso': DateTime.now().add(const Duration(hours: 12)).toIso8601String(),
      };

      final spaces = Map<String, dynamic>.from(json['spaceSettings'] as Map);
      final clan = Map<String, dynamic>.from(spaces['clan'] as Map);
      clan['clanHometown'] = 'Nam Định';
      clan['clanHeadName'] = 'Bác Tư';
      clan['clanBranch'] = 'Chi 3';
      clan['genealogyBookPreface'] = 'Lời tựa tự viết';
      spaces['clan'] = clan;
      json['spaceSettings'] = spaces;

      final instances = (json['spaceInstances'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      for (var i = 0; i < instances.length; i++) {
        if (instances[i]['type'] == 'clan') {
          instances[i]['settings'] = clan;
        }
      }
      json['spaceInstances'] = instances;

      await store.writeJson(FamilyHubState.storageKey, json);
      seed.dispose();

      final upgraded = FamilyHubState(storage: store);
      await upgraded.loadFromStorage(enableFirstRunOnboarding: true);

      expect(upgraded.authAccount.email, '');
      expect(upgraded.userProfile.email, 'rieng@example.com');
      expect(upgraded.emergencyGrant.grantedToName, '');
      expect(upgraded.emergencyGrant.active, isFalse);
      final upgradedClan = upgraded.spaceSettings(AppSpace.clan);
      expect(upgradedClan.clanHometown, 'Nam Định');
      expect(upgradedClan.clanHeadName, 'Bác Tư');
      expect(upgradedClan.clanBranch, 'Chi 3');
      expect(upgradedClan.genealogyBookPreface, 'Lời tựa tự viết');
    });

    test(
        'chỉ dọn 1 lần: lần mở app thứ 2 không dọn lại dữ liệu mới gõ trùng chữ mẫu và không gọi cancelAll lần 2',
        () async {
      final store = MemoryKeyValueStore();
      final seed = FamilyHubState(storage: MemoryKeyValueStore());
      seed.completeOnboardingCreateNew(
        fullName: 'Lê Văn An',
        familyName: 'Nhà An',
      );
      await store.writeJson(FamilyHubState.storageKey, seed.toJson());
      seed.dispose();

      final alarms1 = _RecordingAlarmService();
      final open1 = FamilyHubState(storage: store, alarmService: alarms1);
      await open1.loadFromStorage(enableFirstRunOnboarding: true);
      expect(alarms1.cancelAllCalls, 1);

      // Sau khi đã nâng cấp xong, người dùng tự đặt lại các giá trị tình cờ trùng mẫu và sửa cây.
      open1.updateUserProfile(
        open1.userProfile.copyWith(email: 'hung.nguyen@familyhub.vn'),
      );
      open1.updateSpaceSettings(
        open1.spaceSettings(AppSpace.clan).copyWith(clanBranch: 'Chi 2'),
      );
      final selfId = open1.authAccount.claimedPersonId!;
      final selfNode = open1.genealogy.findMember(selfId)!;
      open1.genealogy.updateMember(selfNode.copyWith(biography: 'Mới viết'));
      expect(open1.genealogy.history, isNotEmpty);
      await open1.flushPersistence();
      open1.dispose();

      final alarms2 = _RecordingAlarmService();
      final open2 = FamilyHubState(storage: store, alarmService: alarms2);
      await open2.loadFromStorage(enableFirstRunOnboarding: true);

      expect(alarms2.cancelAllCalls, 0);
      expect(open2.userProfile.email, 'hung.nguyen@familyhub.vn');
      expect(open2.spaceSettings(AppSpace.clan).clanBranch, 'Chi 2');
      expect(open2.genealogy.history, isNotEmpty);
      open2.dispose();
    });
  });

  test(
      '8. Huỷ nhắc máy cũ khi nâng cấp: gọi cancelAll() đúng 1 lần xoá sạch nhắc cũ (555, 101, 9100) và đặt lại đúng 3 nhắc thật; lần mở lại thứ 2 không gọi cancelAll()',
      () async {
    final store = MemoryKeyValueStore();
    final seed = FamilyHubState(storage: MemoryKeyValueStore());
    seed.completeOnboardingCreateNew(
      fullName: 'Lê Văn An',
      familyName: 'Nhà An',
    );
    await seed.addMedicineDose(
      title: 'Thuốc thật 2001',
      timeLabel: '08:00',
      dosage: '1 viên',
      memberName: 'Lê Văn An',
    );
    final doseId = seed.medicineDoses.single.alarmId;
    seed.addTask(_futureTask('t_real', title: 'Việc thật'));
    seed.addCustomEvent(_futureEvent('ev_real', title: 'Sự kiện thật'));
    await store.writeJson(FamilyHubState.storageKey, seed.toJson());
    seed.dispose();

    final alarms1 = _RecordingAlarmService();
    await alarms1.scheduleOneShotReminder(
      id: 555,
      title: 'Nhắc cũ 555',
      body: 'Cũ',
      time: DateTime.now().add(const Duration(hours: 2)),
    );
    await alarms1.scheduleMedicineReminder(
      id: 101,
      title: 'Mẫu 101',
      body: 'Cũ',
      time: DateTime(2026, 12, 5, 8, 0),
    );
    await alarms1.scheduleMedicineReminder(
      id: 9100,
      title: 'Mẫu 9100',
      body: 'Cũ',
      time: DateTime(2026, 12, 5, 7, 0),
    );
    alarms1.scheduledIds.clear();

    final s1 = FamilyHubState(storage: store, alarmService: alarms1);
    await s1.loadFromStorage(enableFirstRunOnboarding: true);

    expect(alarms1.cancelAllCalls, 1);
    final active1 = await alarms1.getActiveAlarms();
    final activeIds1 = active1.map((a) => a.id).toSet();
    expect(activeIds1, isNot(contains(555)));
    expect(activeIds1, isNot(contains(101)));
    expect(activeIds1, isNot(contains(9100)));
    expect(active1.length, 3);
    expect(activeIds1, contains(doseId));
    expect(alarms1.scheduledIds.toSet(), activeIds1);
    s1.dispose();

    final alarms2 = _RecordingAlarmService();
    final s2 = FamilyHubState(storage: store, alarmService: alarms2);
    await s2.loadFromStorage(enableFirstRunOnboarding: true);
    expect(alarms2.cancelAllCalls, 0);
    s2.dispose();
  });

  test(
      '9. CloudFamilyService không chặn khoản chi id "exp_1" khi không ở isExploreMode; vẫn chặn khi isExploreMode == true',
      () async {
    final backend = MemoryBackend();
    final store = MemoryKeyValueStore();
    final state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(
      fullName: 'Lê Văn An',
      familyName: 'Nhà An',
    );
    state.addExpense(const ExpenseRecord(
      id: 'exp_1',
      title: 'Khoản chi thật tình cờ trùng mã',
      amount: 100000,
      category: 'Sinh hoạt',
      isShared: true,
      date: '04/12/2026',
      spaceOwner: AppSpace.family,
    ));

    final remote = MemoryRemoteStore.client(backend, 'A');
    final sync = SyncEngine(
      state: state,
      remote: remote,
      local: store,
      deviceId: 'A',
    );
    final cloud = CloudFamilyService(remote: remote, state: state, sync: sync);
    const user = AuthUser(uid: 'uid_a', displayName: 'Lê Văn An');

    final fid = await cloud.createFamily(user);
    expect(state.isCloudBound, isTrue);
    expect(state.cloudFamilyId, fid);
    await sync.stop();

    // Khi isExploreMode == true thì vẫn chặn
    final store2 = MemoryKeyValueStore();
    final demoState = FamilyHubState(storage: store2);
    await demoState.enterExploreMode();
    final remote2 = MemoryRemoteStore.client(backend, 'B');
    final sync2 = SyncEngine(
      state: demoState,
      remote: remote2,
      local: store2,
      deviceId: 'B',
    );
    final cloud2 =
        CloudFamilyService(remote: remote2, state: demoState, sync: sync2);
    const user2 = AuthUser(uid: 'uid_b', displayName: 'Người thử');

    await expectLater(cloud2.createFamily(user2), throwsStateError);
    await sync2.stop();
  });

  test(
      '10. LocalAlarmService bất đồng bộ có độ trễ giữa cancelReminder và scheduleOneShotReminder: sau await loadFromStorage() và await exitExploreMode(), nhắc thuốc, việc và CustomCalendarEvent đều đặt xong và không bị cancelReminder chạy sau xoá mất',
      () async {
    final store = MemoryKeyValueStore();
    final seed = FamilyHubState(storage: MemoryKeyValueStore());
    seed.completeOnboardingCreateNew(
      fullName: 'Lê Văn An',
      familyName: 'Nhà An',
    );
    await seed.addMedicineDose(
      title: 'Thuốc thật',
      timeLabel: '08:00',
      dosage: '1 viên',
      memberName: 'Lê Văn An',
    );
    final doseId = seed.medicineDoses.single.alarmId;
    seed.addTask(_futureTask('t_async', title: 'Việc thật async'));
    seed.addCustomEvent(_futureEvent('ev_async', title: 'Sự kiện thật async'));
    await store.writeJson(FamilyHubState.storageKey, seed.toJson());
    seed.dispose();

    // 10a: loadFromStorage với nâng cấp (!migrationDone) gọi _rescheduleAllRealAlarms
    final alarms1 = _DelayedAsyncAlarmService();
    final s1 = FamilyHubState(storage: store, alarmService: alarms1);
    await s1.loadFromStorage(enableFirstRunOnboarding: true);

    final activeImmediate1 = await alarms1.getActiveAlarms();
    expect(activeImmediate1.length, 3);
    expect(activeImmediate1.map((a) => a.id), contains(doseId));
    expect(
        activeImmediate1.any((a) => a.title.contains('Việc thật async')), isTrue);
    expect(activeImmediate1.any((a) => a.title.contains('Sự kiện thật async')),
        isTrue);

    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect((await alarms1.getActiveAlarms()).length, 3);
    for (final one in activeImmediate1.where((a) => a.id != doseId)) {
      expect(alarms1.ops.indexOf('cancel_end:${one.id}'),
          lessThan(alarms1.ops.indexOf('one_start:${one.id}')));
    }

    // 10b: exitExploreMode gọi _rescheduleAllRealAlarms
    await s1.enterExploreMode();
    s1.dispose();

    final alarms2 = _DelayedAsyncAlarmService();
    final s2 = FamilyHubState(storage: store, alarmService: alarms2);
    await s2.loadFromStorage(enableFirstRunOnboarding: true);
    expect(s2.isExploreMode, isTrue);
    expect(await alarms2.getActiveAlarms(), isEmpty);

    await s2.exitExploreMode();
    final activeImmediate2 = await alarms2.getActiveAlarms();
    expect(activeImmediate2.length, 3);
    expect(activeImmediate2.map((a) => a.id), contains(doseId));
    expect(
        activeImmediate2.any((a) => a.title.contains('Việc thật async')), isTrue);
    expect(activeImmediate2.any((a) => a.title.contains('Sự kiện thật async')),
        isTrue);

    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect((await alarms2.getActiveAlarms()).length, 3);
    for (final one in activeImmediate2.where((a) => a.id != doseId)) {
      expect(alarms2.ops.indexOf('cancel_end:${one.id}'),
          lessThan(alarms2.ops.indexOf('one_start:${one.id}')));
    }
    s2.dispose();
  });

  test(
      '11. applyRemoteJson khi isExploreMode == true thì _reconcileAlarms không gọi cancelReminder hay schedule*',
      () async {
    final store = MemoryKeyValueStore();
    final alarms = _RecordingAlarmService();
    final state = FamilyHubState(storage: store, alarmService: alarms);
    await state.enterExploreMode();
    alarms.scheduledIds.clear();
    alarms.cancelledIds.clear();

    state.applyRemoteJson({
      'medicineDoses': [
        const MedicineDose(
          alarmId: 424242,
          title: 'Thuốc từ xa',
          timeLabel: '09:00',
          dosage: '1 viên',
          memberName: 'Bình',
          spaceOwner: AppSpace.family,
        ).toJson(),
      ],
      'tasks': [_futureTask('remote_t1', title: 'Việc từ xa').toJson()],
      'customEvents': [
        _futureEvent('remote_ev1', title: 'Sự kiện từ xa').toJson()
      ],
    });
    await Future<void>.delayed(Duration.zero);

    expect(alarms.cancelledIds, isEmpty);
    expect(alarms.scheduledIds, isEmpty);
    expect(await alarms.getActiveAlarms(), isEmpty);
    state.dispose();
  });

  group('12. Rời Dùng thử sang luồng thật dọn family_hub_demo và tối ưu cancelAll', () {
    test(
        'completeOnboardingCreateNew từ Dùng thử xoá demoStorageKey, mở lại app không bật ngược về dữ liệu mẫu',
        () async {
      final store = MemoryKeyValueStore();
      final alarms = _RecordingAlarmService();
      final state = FamilyHubState(storage: store, alarmService: alarms);
      await state.loadFromStorage(enableFirstRunOnboarding: true);
      await state.enterExploreMode();
      expect(await store.readJson(FamilyHubState.demoStorageKey), isNotNull);

      final callsBefore = alarms.cancelAllCalls;
      state.completeOnboardingCreateNew(
        fullName: 'Lê Văn An',
        familyName: 'Nhà An',
      );
      await state.flushPersistence();
      await Future<void>.delayed(Duration.zero);

      expect(state.isExploreMode, isFalse);
      expect(state.needsOnboarding, isFalse);
      expect(alarms.cancelAllCalls - callsBefore, 1);
      expect(await store.readJson(FamilyHubState.demoStorageKey), isNull);
      expect(await store.readJson(FamilyHubState.storageKey), isNotNull);

      final reopened = FamilyHubState(storage: store);
      await reopened.loadFromStorage(enableFirstRunOnboarding: true);
      expect(reopened.isExploreMode, isFalse);
      expect(reopened.needsOnboarding, isFalse);
      expect(reopened.userProfile.fullName, 'Lê Văn An');
      expect(reopened.expenses.any((e) => e.id == 'exp_1'), isFalse);
      reopened.dispose();
      state.dispose();
    });

    test('completeOnboardingCreateNew trên state trống mới tinh không gọi cancelAll thừa',
        () async {
      final store = MemoryKeyValueStore();
      final alarms = _RecordingAlarmService();
      final state = FamilyHubState(storage: store, alarmService: alarms);
      await state.loadFromStorage(enableFirstRunOnboarding: true);
      final callsBefore = alarms.cancelAllCalls;

      state.completeOnboardingCreateNew(
        fullName: 'Lê Văn An',
        familyName: 'Nhà An',
      );
      await Future<void>.delayed(Duration.zero);

      expect(alarms.cancelAllCalls - callsBefore, 0);
      state.dispose();
    });

    test(
        'completeOnboardingCloud từ Dùng thử xoá demoStorageKey, mở lại app không bật ngược về dữ liệu mẫu',
        () async {
      final store = MemoryKeyValueStore();
      final state = FamilyHubState(storage: store);
      await state.loadFromStorage(enableFirstRunOnboarding: true);
      await state.enterExploreMode();
      expect(await store.readJson(FamilyHubState.demoStorageKey), isNotNull);

      state.completeOnboardingCloud();
      await state.flushPersistence();
      await Future<void>.delayed(Duration.zero);

      expect(state.isExploreMode, isFalse);
      expect(state.needsOnboarding, isFalse);
      expect(await store.readJson(FamilyHubState.demoStorageKey), isNull);
      expect(await store.readJson(FamilyHubState.storageKey), isNotNull);

      final reopened = FamilyHubState(storage: store);
      await reopened.loadFromStorage(enableFirstRunOnboarding: true);
      expect(reopened.isExploreMode, isFalse);
      expect(reopened.needsOnboarding, isFalse);
      reopened.dispose();
      state.dispose();
    });

    test(
        'redeemInviteCode từ Dùng thử xoá demoStorageKey, mở lại app không bật ngược về dữ liệu mẫu',
        () async {
      final store = MemoryKeyValueStore();
      final state = FamilyHubState(storage: store);
      await state.loadFromStorage(enableFirstRunOnboarding: true);
      await state.enterExploreMode();
      final inv = state.createSpaceInvite(
        space: AppSpace.family,
        targetPersonId: 'm6',
        targetPersonName: 'Trần Thị Mai',
      )!;
      await state.flushPersistence();
      expect(await store.readJson(FamilyHubState.demoStorageKey), isNotNull);

      final res = state.redeemInviteCode(
        code: inv.code,
        requesterName: 'Trần Thị Mai',
        requesterPhone: '0988222333',
      );
      expect(res.success, isTrue);
      await state.flushPersistence();
      await Future<void>.delayed(Duration.zero);

      expect(state.isExploreMode, isFalse);
      expect(await store.readJson(FamilyHubState.demoStorageKey), isNull);

      final reopened = FamilyHubState(storage: store);
      await reopened.loadFromStorage(enableFirstRunOnboarding: true);
      expect(reopened.isExploreMode, isFalse);
      expect(reopened.needsOnboarding, isFalse);
      reopened.dispose();
      state.dispose();
    });
  });
}
