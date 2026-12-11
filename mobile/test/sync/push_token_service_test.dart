import 'dart:async';

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/notifications/push_token_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/utils/lunar_calendar.dart';
import 'package:family_hub/features/hub/presentation/clan_start.dart';
import 'package:family_hub/features/settings/presentation/account_sync_section.dart';
import 'package:family_hub/features/settings/presentation/clan_cloud_section.dart';
import 'package:family_hub/features/settings/presentation/settings_screen.dart';
import 'package:family_hub/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _SpyAlarmService extends MockLocalAlarmService {
  int initCalls = 0;
  int hasPermissionCalls = 0;
  int requestPermissionCalls = 0;
  bool permissionGranted = false;
  bool grantOnRequest = true;

  @override
  Future<void> initialize({
    void Function(String? payload)? onNotificationTap,
  }) async {
    initCalls++;
    await super.initialize(onNotificationTap: onNotificationTap);
  }

  @override
  Future<bool> hasNotificationPermission() async {
    hasPermissionCalls++;
    return permissionGranted;
  }

  @override
  Future<bool> requestNotificationPermission() async {
    requestPermissionCalls++;
    if (grantOnRequest) permissionGranted = true;
    return permissionGranted;
  }
}

class _OrderSpyRemote implements RemoteStore {
  _OrderSpyRemote(this._inner, this.events);

  final MemoryRemoteStore _inner;
  final List<String> events;
  bool offlineOnApply = false;
  void Function(List<RemoteOp> ops)? onApply;

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) async {
    for (final op in ops) {
      if (op is DeleteOp && op.path.contains('/devices')) {
        events.add('delete_device:${op.path}/${op.id}');
      } else if (op is UpsertOp && op.path.contains('/devices')) {
        events.add('upsert_device:${op.path}/${op.id}');
      }
    }
    onApply?.call(ops);
    if (offlineOnApply) throw const RemoteOfflineException();
    await _inner.apply(ops, deviceId: deviceId);
  }

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String collectionPath, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) =>
      _inner.fetchAll(collectionPath, serverOnly: serverOnly, filter: filter);

  @override
  Future<Map<String, dynamic>?> getDoc(String collectionPath, String id) =>
      _inner.getDoc(collectionPath, id);

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) =>
      _inner.watch(collectionPath, filter: filter);
}

class _OrderSpyAuth extends FakeAuthService {
  _OrderSpyAuth(this.events);
  final List<String> events;

  @override
  Future<void> signOut() {
    events.add('auth_sign_out');
    return super.signOut();
  }
}

class _ControllablePushAdapter extends MemoryPushMessagingAdapter {
  _ControllablePushAdapter({
    super.initialToken = 'fcm_race_1',
    super.initialPermission = false,
    super.grantOnRequest = true,
  });

  Completer<bool>? requestPermissionCompleter;
  Completer<bool>? hasPermissionCompleter;
  Completer<String?>? getTokenCompleter;

  @override
  Future<bool> requestPermission() async {
    requestPermissionCalls++;
    final c = requestPermissionCompleter;
    if (c != null) {
      final granted = await c.future;
      if (granted) hasPermissionValue = true;
      return granted;
    }
    if (grantOnRequest) {
      hasPermissionValue = true;
    }
    return hasPermissionValue;
  }

  @override
  Future<bool> hasPermission() async {
    hasPermissionCalls++;
    final c = hasPermissionCompleter;
    if (c != null) {
      return c.future;
    }
    return hasPermissionValue;
  }

  @override
  Future<String?> getToken() async {
    getTokenCalls++;
    final c = getTokenCompleter;
    if (c != null) {
      return c.future;
    }
    return token;
  }
}

Future<void> _settle(WidgetTester t, {bool Function()? until}) async {
  for (var i = 0; i < 40 && !(until?.call() ?? false); i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 80));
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

Future<void> _tapText(WidgetTester t, String text) async {
  final f = find.text(text).last;
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await _settle(t);
}

void main() {
  group('PushTokenService & xin quyền thông báo đúng lúc', () {
    test('mở app mới hoặc loadFromStorage KHÔNG tự gọi requestPermission',
        () async {
      final appStore = MemoryKeyValueStore();
      final syncStore = MemoryKeyValueStore();
      final alarms = _SpyAlarmService();
      final pushAdapter = MemoryPushMessagingAdapter(
        initialPermission: false,
        grantOnRequest: true,
      );
      final backend = MemoryBackend();

      final state = FamilyHubState(storage: appStore, alarmService: alarms);
      await state.loadFromStorage(enableFirstRunOnboarding: true);

      expect(alarms.initCalls, 1);
      expect(alarms.requestPermissionCalls, 0);
      expect(pushAdapter.requestPermissionCalls, 0);

      // Kể cả khi buildCloudServicesWith khi đã có sổ lưu trữ & chưa có quyền.
      final cloud = await buildCloudServicesWith(
        state: state,
        appStore: appStore,
        syncStore: syncStore,
        auth: FakeAuthService(),
        remoteFactory: (id) => MemoryRemoteStore.client(backend, id),
        pushAdapter: pushAdapter,
      );
      addTearDown(() async {
        await cloud.push?.dispose();
        await cloud.clanSync?.stop();
        await cloud.sync.stop();
        await pushAdapter.dispose();
        state.dispose();
      });

      final u = await cloud.auth.signInWithGoogle();
      state.completeOnboardingCreateNew(
        fullName: 'Nguyễn An',
        familyName: 'Nhà An',
      );
      await cloud.family.createFamily(u);
      await state.flushPersistence();
      await cloud.sync.stop();
      await cloud.clanSync?.stop();

      // Mở lại từ storage với tài khoản đã gắn nhà nhưng chưa cấp quyền OS.
      final alarmsReopen = _SpyAlarmService();
      final pushAdapterReopen = MemoryPushMessagingAdapter(
        initialPermission: false,
        grantOnRequest: true,
      );
      final reopened = FamilyHubState(
        storage: appStore,
        alarmService: alarmsReopen,
      );
      await reopened.loadFromStorage(enableFirstRunOnboarding: true);

      expect(alarmsReopen.initCalls, 1);
      expect(alarmsReopen.requestPermissionCalls, 0);
      expect(pushAdapterReopen.requestPermissionCalls, 0);

      final cloudReopen = await buildCloudServicesWith(
        state: reopened,
        appStore: appStore,
        syncStore: syncStore,
        auth: cloud.auth,
        remoteFactory: (id) => MemoryRemoteStore.client(backend, id),
        pushAdapter: pushAdapterReopen,
      );
      await cloudReopen.push!.syncIfPermitted(
        uid: u.uid,
        settings: reopened.appSettings,
      );
      expect(pushAdapterReopen.requestPermissionCalls, 0);
      expect(pushAdapterReopen.getTokenCalls, 0);
      final check = MemoryRemoteStore.client(backend, 'check');
      expect(
        await check.getDoc('users/${u.uid}/devices', cloudReopen.sync.deviceId),
        isNull,
      );

      await cloudReopen.push?.dispose();
      await cloudReopen.clanSync?.stop();
      await cloudReopen.sync.stop();
      await pushAdapterReopen.dispose();
      reopened.dispose();
    });

    testWidgets(
        'sau khi vào nhà và đồng ý quyền, lưu đúng users/{uid}/devices/{deviceId} với cùng deviceId của SyncEngine',
        (t) async {
      await t.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => t.binding.setSurfaceSize(null));

      final appStore = MemoryKeyValueStore();
      final syncStore = MemoryKeyValueStore();
      final alarms = _SpyAlarmService();
      final pushAdapter = MemoryPushMessagingAdapter(
        initialToken: 'fcm_tok_created_1',
        initialPermission: false,
        grantOnRequest: true,
      );
      final backend = MemoryBackend();
      final state = FamilyHubState(storage: appStore, alarmService: alarms);
      final cloud = await buildCloudServicesWith(
        state: state,
        appStore: appStore,
        syncStore: syncStore,
        auth: FakeAuthService(),
        remoteFactory: (id) => MemoryRemoteStore.client(backend, id),
        pushAdapter: pushAdapter,
      );

      await t.pumpWidget(FamilyHubApp(initialState: state, cloud: cloud));
      await _settle(t);

      // Chưa vào nhà -> chưa xin quyền.
      expect(pushAdapter.requestPermissionCalls, 0);

      await _tapText(t, 'Bắt đầu');
      await _tapText(t, 'Tiếp tục với Google');
      await _tapText(t, 'Tạo nhà mới');
      await t.enterText(
        find.widgetWithText(TextField, 'Họ và tên'),
        'Trần Bình',
      );
      await _tapText(t, 'Tiếp tục');
      await _tapText(t, 'Tạo nhà');
      await _tapText(t, 'Xong, vào nhà');
      await _settle(t);

      expect(state.needsOnboarding, isFalse);
      expect(state.isCloudBound, isTrue);
      expect(pushAdapter.requestPermissionCalls, greaterThanOrEqualTo(1));

      final uid = cloud.auth.currentUser!.uid;
      final deviceId = cloud.sync.deviceId;
      final check = MemoryRemoteStore.client(backend, 'check');
      final doc = await _await(t, check.getDoc('users/$uid/devices', deviceId));
      expect(doc, isNotNull);
      expect(doc!['fcmToken'], 'fcm_tok_created_1');
      expect(doc['platform'], anyOf('android', 'ios', 'web'));
      expect(doc['notifyMessages'], isTrue);
      expect(doc['notifyTasks'], isTrue);
      expect(doc['notifyInvitations'], isTrue);
      expect(doc['notifyMemberJoined'], isTrue);
      expect(doc['notifyAnniversary'], isTrue);
      expect(doc['notifyBillsAndVehicles'], isTrue);
      expect(doc['showDmPreviewOnLockScreen'], isFalse);
      expect(doc['quietHoursEnabled'], isTrue);
      expect(doc['quietStart'], '22:00');
      expect(doc['quietEnd'], '06:30');
      expect(doc['timezoneOffsetMinutes'], isA<int>());
      expect(doc['language'], 'vi');
      expect((doc['updatedAtIso'] as String).isNotEmpty, isTrue);

      await _await(t, cloud.clanSync!.stop());
      await _await(t, cloud.sync.stop());
      await _await(t, cloud.push!.dispose());
      await _await(t, pushAdapter.dispose());
      state.dispose();
    });

    test(
        'bản Dùng thử isExploreMode không bao giờ đăng ký hay ghi token lên Firestore',
        () async {
      final appStore = MemoryKeyValueStore();
      final syncStore = MemoryKeyValueStore();
      final alarms = _SpyAlarmService();
      final pushAdapter = MemoryPushMessagingAdapter(
        initialToken: 'fcm_tok_explore',
        initialPermission: true,
        grantOnRequest: true,
      );
      final backend = MemoryBackend();
      final state = FamilyHubState(storage: appStore, alarmService: alarms);
      await state.enterExploreMode();

      final cloud = await buildCloudServicesWith(
        state: state,
        appStore: appStore,
        syncStore: syncStore,
        auth: FakeAuthService(),
        remoteFactory: (id) => MemoryRemoteStore.client(backend, id),
        pushAdapter: pushAdapter,
      );
      addTearDown(() async {
        await cloud.push?.dispose();
        await cloud.clanSync?.stop();
        await cloud.sync.stop();
        await pushAdapter.dispose();
        state.dispose();
      });

      final registered = await cloud.push!.requestPermissionAndRegister(
        uid: 'u_explore',
        settings: state.appSettings,
      );
      await cloud.push!.syncIfPermitted(
        uid: 'u_explore',
        settings: state.appSettings,
      );
      pushAdapter.emitTokenRefresh('fcm_tok_explore_2');
      await Future<void>.delayed(Duration.zero);

      expect(registered, isFalse);
      expect(pushAdapter.requestPermissionCalls, 0);
      expect(pushAdapter.getTokenCalls, 0);

      // Đặt nhắc thuốc ở bản Dùng thử cũng không xin quyền.
      await state.addMedicineDose(
        title: 'Vitamin',
        timeLabel: '08:00',
        dosage: '1 viên',
        memberName: 'Nguyễn Hùng',
      );
      expect(alarms.requestPermissionCalls, 0);

      final check = MemoryRemoteStore.client(backend, 'check');
      expect(await check.fetchAll('users/u_explore/devices'), isEmpty);
    });

    test('onTokenRefresh tự cập nhật fcmToken mới lên users/{uid}/devices/{deviceId}',
        () async {
      final appStore = MemoryKeyValueStore();
      final syncStore = MemoryKeyValueStore();
      final pushAdapter = MemoryPushMessagingAdapter(
        initialToken: 'fcm_old_1',
        initialPermission: true,
        grantOnRequest: true,
      );
      final backend = MemoryBackend();
      final state = FamilyHubState(storage: appStore);
      final cloud = await buildCloudServicesWith(
        state: state,
        appStore: appStore,
        syncStore: syncStore,
        auth: FakeAuthService(),
        remoteFactory: (id) => MemoryRemoteStore.client(backend, id),
        pushAdapter: pushAdapter,
      );
      addTearDown(() async {
        await cloud.push?.dispose();
        await cloud.clanSync?.stop();
        await cloud.sync.stop();
        await pushAdapter.dispose();
        state.dispose();
      });

      final u = await cloud.auth.signInWithGoogle();
      state.completeOnboardingCreateNew(
        fullName: 'Lê Minh',
        familyName: 'Nhà Minh',
      );
      await cloud.family.createFamily(u);
      await cloud.push!.syncIfPermitted(
        uid: u.uid,
        settings: state.appSettings,
      );

      final deviceId = cloud.sync.deviceId;
      final check = MemoryRemoteStore.client(backend, 'check');
      expect(
        (await check.getDoc('users/${u.uid}/devices', deviceId))?['fcmToken'],
        'fcm_old_1',
      );

      pushAdapter.emitTokenRefresh('fcm_rotated_99');
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(
        (await check.getDoc('users/${u.uid}/devices', deviceId))?['fcmToken'],
        'fcm_rotated_99',
      );
    });

    test(
        'signOutAndClear xoá doc users/{uid}/devices/{deviceId} TRƯỚC khi đăng xuất Auth và xoá dữ liệu máy',
        () async {
      final events = <String>[];
      final appStore = MemoryKeyValueStore();
      final syncStore = MemoryKeyValueStore();
      final backend = MemoryBackend();
      final auth = _OrderSpyAuth(events);
      final pushAdapter = MemoryPushMessagingAdapter(
        initialToken: 'fcm_signout_1',
        initialPermission: false,
        grantOnRequest: true,
      );
      final state = FamilyHubState(storage: appStore);

      _OrderSpyRemote? spyRemote;
      final cloud = await buildCloudServicesWith(
        state: state,
        appStore: appStore,
        syncStore: syncStore,
        auth: auth,
        remoteFactory: (id) {
          return spyRemote ??= _OrderSpyRemote(
            MemoryRemoteStore.client(backend, id),
            events,
          );
        },
        pushAdapter: pushAdapter,
      );
      addTearDown(() async {
        await cloud.push?.dispose();
        await cloud.clanSync?.stop();
        await cloud.sync.stop();
        await pushAdapter.dispose();
        state.dispose();
      });

      final u = await auth.signInWithGoogle();
      state.completeOnboardingCreateNew(
        fullName: 'Phạm Lan',
        familyName: 'Nhà Lan',
      );
      await cloud.family.createFamily(u);
      state.createClan(name: 'Họ Phạm');
      await cloud.clan!.createClan(u);
      await cloud.push!.requestPermissionAndRegister(
        uid: u.uid,
        settings: state.appSettings,
      );

      final deviceId = cloud.sync.deviceId;
      final check = MemoryRemoteStore.client(backend, 'check');
      expect(await check.getDoc('users/${u.uid}/devices', deviceId), isNotNull);

      spyRemote!.onApply = (ops) {
        if (ops.any((o) => o is DeleteOp && o.path == 'users/${u.uid}/devices')) {
          expect(auth.currentUser, isNotNull);
          expect(state.isCloudBound, isTrue);
          expect(state.isClanCloudBound, isTrue);
        }
      };

      await cloud.signOutAndClear();
      events.add('after_signOutAndClear');
      await cloud.auth.signOut();

      final deleteIdx =
          events.indexOf('delete_device:users/${u.uid}/devices/$deviceId');
      final afterClearIdx = events.indexOf('after_signOutAndClear');
      final authSignOutIdx = events.indexOf('auth_sign_out');
      expect(deleteIdx, greaterThanOrEqualTo(0));
      expect(deleteIdx, lessThan(afterClearIdx));
      expect(afterClearIdx, lessThan(authSignOutIdx));
      expect(await check.getDoc('users/${u.uid}/devices', deviceId), isNull);
      expect(state.needsOnboarding, isTrue);
      expect(state.isAnyCloudBound, isFalse);

      // Lỗi mạng lúc đăng xuất vẫn xoá sạch máy không văng lỗi.
      final u2 = await auth.signInWithGoogle();
      state.completeOnboardingCreateNew(fullName: 'Lan 2', familyName: 'Nhà 2');
      await cloud.family.createFamily(u2);
      await cloud.push!.requestPermissionAndRegister(
        uid: u2.uid,
        settings: state.appSettings,
      );
      spyRemote!.offlineOnApply = true;
      await cloud.signOutAndClear();
      expect(state.needsOnboarding, isTrue);
      expect(state.isCloudBound, isFalse);
    });

    test(
        'đặt nhắc thuốc/việc/sự kiện lần đầu mới gọi requestNotificationPermission',
        () async {
      // 1. Nhắc thuốc: chỉ hỏi khi có thuốc bật nhắc lần đầu.
      final medAlarms = _SpyAlarmService();
      final medState = FamilyHubState(alarmService: medAlarms);
      medState.completeOnboardingCreateNew(
        fullName: 'Ông A',
        familyName: 'Nhà A',
      );
      expect(medAlarms.requestPermissionCalls, 0);

      await medState.addMedicineDose(
        title: 'Thuốc tắt nhắc',
        timeLabel: '08:00',
        dosage: '1 viên',
        memberName: 'Ông A',
        alarmEnabled: false,
      );
      expect(medAlarms.requestPermissionCalls, 0);

      await medState.addMedicineDose(
        title: 'Thuốc huyết áp',
        timeLabel: '07:00',
        dosage: '1 viên',
        memberName: 'Ông A',
        alarmEnabled: true,
      );
      expect(medAlarms.requestPermissionCalls, 1);

      await medState.addMedicineDose(
        title: 'Thuốc tối',
        timeLabel: '20:00',
        dosage: '1 viên',
        memberName: 'Ông A',
        alarmEnabled: true,
      );
      expect(medAlarms.requestPermissionCalls, 1);
      medState.dispose();

      // 2. Nhắc việc: việc không đặt nhắc không hỏi, việc có nhắc mới hỏi.
      final taskAlarms = _SpyAlarmService();
      final taskState = FamilyHubState(alarmService: taskAlarms);
      taskState.completeOnboardingCreateNew(
        fullName: 'Chị B',
        familyName: 'Nhà B',
      );
      final tomorrow = DateTime.now().add(const Duration(days: 2));
      final dmy =
          '${tomorrow.day.toString().padLeft(2, '0')}/${tomorrow.month.toString().padLeft(2, '0')}/${tomorrow.year}';

      taskState.addTask(HouseholdTask(
        id: 't_no_remind',
        title: 'Việc không nhắc',
        assignee: '',
        dueDate: dmy,
      ));
      await Future<void>.delayed(Duration.zero);
      expect(taskAlarms.requestPermissionCalls, 0);

      taskState.addTask(HouseholdTask(
        id: 't_with_remind',
        title: 'Việc có nhắc',
        assignee: '',
        dueDate: dmy,
        dueTime: '09:00',
        remindBefore: 15,
      ));
      await Future<void>.delayed(Duration.zero);
      expect(taskAlarms.requestPermissionCalls, 1);
      taskState.dispose();

      // 3. Sự kiện có nhắc giờ mới hỏi.
      final evAlarms = _SpyAlarmService();
      final evState = FamilyHubState(alarmService: evAlarms);
      evState.completeOnboardingCreateNew(
        fullName: 'Anh C',
        familyName: 'Nhà C',
      );
      evState.addCustomEvent(CustomCalendarEvent(
        id: 'ev_1',
        title: 'Họp gia đình',
        solarDate: SolarDate.fromDateTime(tomorrow),
        lunarLabel: 'Ngày tốt',
        startTime: '10:00',
        remindBefore: 30,
      ));
      await Future<void>.delayed(Duration.zero);
      expect(evAlarms.requestPermissionCalls, 1);
      evState.dispose();
    });

    testWidgets(
        'SettingsScreen: bật công tắc thông báo mới xin quyền và đồng bộ tuỳ chọn mới lên devices',
        (t) async {
      await t.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => t.binding.setSurfaceSize(null));

      final appStore = MemoryKeyValueStore();
      final syncStore = MemoryKeyValueStore();
      final alarms = _SpyAlarmService();
      final pushAdapter = MemoryPushMessagingAdapter(
        initialToken: 'fcm_settings_1',
        initialPermission: false,
        grantOnRequest: true,
      );
      final backend = MemoryBackend();
      final state = FamilyHubState(storage: appStore, alarmService: alarms);
      state.completeOnboardingCreateNew(
        fullName: 'Chú Tư',
        familyName: 'Nhà Tư',
      );
      state.updateAppSettings(
        state.appSettings.copyWith(
          notifyMessages: false,
          notifyTasks: false,
          showDmPreviewOnLockScreen: false,
        ),
      );
      final cloud = await buildCloudServicesWith(
        state: state,
        appStore: appStore,
        syncStore: syncStore,
        auth: FakeAuthService(),
        remoteFactory: (id) => MemoryRemoteStore.client(backend, id),
        pushAdapter: pushAdapter,
      );

      final u = await _await(t, cloud.auth.signInWithGoogle());
      await _await(t, cloud.family.createFamily(u));

      await t.pumpWidget(
        CloudScope(
          services: cloud,
          child: FamilyHubScope(
            state: state,
            child: const MaterialApp(
              home: SettingsScreen(initialTab: 0),
            ),
          ),
        ),
      );
      await _settle(t);

      expect(pushAdapter.requestPermissionCalls, 0);

      await t.scrollUntilVisible(
        find.text('Tin nhắn gia đình và dòng họ'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await _tapText(t, 'Tin nhắn gia đình và dòng họ');
      expect(state.appSettings.notifyMessages, isTrue);
      expect(pushAdapter.requestPermissionCalls, 1);

      final check = MemoryRemoteStore.client(backend, 'check');
      final docAfterMsg = await _await(
        t,
        check.getDoc('users/${u.uid}/devices', cloud.sync.deviceId),
      );
      expect(docAfterMsg?['notifyMessages'], isTrue);
      expect(docAfterMsg?['showDmPreviewOnLockScreen'], isFalse);

      await t.scrollUntilVisible(
        find.text('Hiện nội dung tin nhắn riêng ở màn hình khoá'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await _tapText(t, 'Hiện nội dung tin nhắn riêng ở màn hình khoá');
      expect(state.appSettings.showDmPreviewOnLockScreen, isTrue);
      final docAfterPreview = await _await(
        t,
        check.getDoc('users/${u.uid}/devices', cloud.sync.deviceId),
      );
      expect(docAfterPreview?['showDmPreviewOnLockScreen'], isTrue);

      await _await(t, cloud.clanSync!.stop());
      await _await(t, cloud.sync.stop());
      await _await(t, cloud.push!.dispose());
      await _await(t, pushAdapter.dispose());
      state.dispose();
    });

    testWidgets(
        'mở FamilyHubApp khi đã có quyền OS & đã gắn cloud tự đồng bộ device doc không cần xin lại quyền',
        (t) async {
      await t.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => t.binding.setSurfaceSize(null));

      final appStore = MemoryKeyValueStore();
      final syncStore = MemoryKeyValueStore();
      final pushAdapter = MemoryPushMessagingAdapter(
        initialToken: 'fcm_already_permitted',
        initialPermission: true,
        grantOnRequest: true,
      );
      final backend = MemoryBackend();
      final state = FamilyHubState(storage: appStore);
      state.completeOnboardingCreateNew(
        fullName: 'Bác Ba',
        familyName: 'Nhà Ba',
      );
      final cloud = await buildCloudServicesWith(
        state: state,
        appStore: appStore,
        syncStore: syncStore,
        auth: FakeAuthService(),
        remoteFactory: (id) => MemoryRemoteStore.client(backend, id),
        pushAdapter: pushAdapter,
      );
      final u = await _await(t, cloud.auth.signInWithGoogle());
      await _await(t, cloud.family.createFamily(u));
      await _await(t, cloud.sync.stop());

      await t.pumpWidget(FamilyHubApp(initialState: state, cloud: cloud));
      await _settle(t);

      expect(pushAdapter.requestPermissionCalls, 0);
      final check = MemoryRemoteStore.client(backend, 'check');
      final doc = await _await(
        t,
        check.getDoc('users/${u.uid}/devices', cloud.sync.deviceId),
      );
      expect(doc?['fcmToken'], 'fcm_already_permitted');

      await _await(t, cloud.clanSync!.stop());
      await _await(t, cloud.sync.stop());
      await _await(t, cloud.push!.dispose());
      await _await(t, pushAdapter.dispose());
      state.dispose();
    });

    test(
        'AppSettings.fromJson tương thích ngược và LocalAlarmService truyền payload qua onNotificationTap',
        () async {
      final legacy = AppSettings.fromJson(const {});
      expect(legacy.notifyMessages, isTrue);
      expect(legacy.notifyTasks, isTrue);
      expect(legacy.notifyInvitations, isTrue);
      expect(legacy.notifyMemberJoined, isTrue);
      expect(legacy.showDmPreviewOnLockScreen, isFalse);

      final prefs = DeviceNotificationPrefs.fromAppSettings(
        legacy,
        timezoneOffsetMinutes: 420,
      );
      expect(prefs.toMap(), {
        'notifyMessages': true,
        'notifyTasks': true,
        'notifyInvitations': true,
        'notifyMemberJoined': true,
        'notifyAnniversary': true,
        'notifyBillsAndVehicles': true,
        'showDmPreviewOnLockScreen': false,
        'quietHoursEnabled': true,
        'quietStart': '22:00',
        'quietEnd': '06:30',
        'timezoneOffsetMinutes': 420,
        'language': 'vi',
      });
      expect(
        DeviceNotificationPrefs.fromAppSettings(
          legacy,
          timezoneOffsetMinutes: 420,
          language: 'en',
        ).toMap()['language'],
        'en',
      );
      expect(
        prefs ==
            DeviceNotificationPrefs.fromAppSettings(
              legacy,
              timezoneOffsetMinutes: 420,
              language: 'en',
            ),
        isFalse,
      );

      final alarms = MockLocalAlarmService();
      String? tappedPayload;
      await alarms.initialize(onNotificationTap: (p) => tappedPayload = p);
      await alarms.showInstantNotification(
        id: 77,
        title: 'Tin mới',
        body: 'Nội dung',
        isMessage: true,
        payload: '{"type":"dm","senderPersonId":"p_1"}',
      );
      expect(alarms.instantDispatches.single.payload,
          '{"type":"dm","senderPersonId":"p_1"}');
      alarms.simulateNotificationTap(alarms.instantDispatches.single.payload);
      expect(tappedPayload, '{"type":"dm","senderPersonId":"p_1"}');
    });

    testWidgets(
        'Important 1: unmount FamilyHubApp gọi dispose PushTokenService, emitTokenRefresh sau đó không ghi doc',
        (t) async {
      await t.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => t.binding.setSurfaceSize(null));

      final events = <String>[];
      final appStore = MemoryKeyValueStore();
      final syncStore = MemoryKeyValueStore();
      final pushAdapter = MemoryPushMessagingAdapter(
        initialToken: 'fcm_before_unmount',
        initialPermission: true,
        grantOnRequest: true,
      );
      final backend = MemoryBackend();
      final state = FamilyHubState(storage: appStore);
      state.completeOnboardingCreateNew(
        fullName: 'Cô Mai',
        familyName: 'Nhà Mai',
      );
      final cloud = await buildCloudServicesWith(
        state: state,
        appStore: appStore,
        syncStore: syncStore,
        auth: FakeAuthService(),
        remoteFactory: (id) => _OrderSpyRemote(
          MemoryRemoteStore.client(backend, id),
          events,
        ),
        pushAdapter: pushAdapter,
      );

      final u = await _await(t, cloud.auth.signInWithGoogle());
      await _await(t, cloud.family.createFamily(u));
      await _await(t, cloud.sync.stop());

      await t.pumpWidget(FamilyHubApp(initialState: state, cloud: cloud));
      await _settle(t);

      final deviceId = cloud.sync.deviceId;
      final check = MemoryRemoteStore.client(backend, 'check');
      expect(
        (await _await(t, check.getDoc('users/${u.uid}/devices', deviceId)))?[
            'fcmToken'],
        'fcm_before_unmount',
      );

      events.clear();
      // Unmount FamilyHubApp.
      await t.pumpWidget(const SizedBox.shrink());
      await _settle(t);

      pushAdapter.emitTokenRefresh('fcm_after_unmount');
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await t.pump();

      expect(
        events.where((e) => e.startsWith('upsert_device:')),
        isEmpty,
      );
      expect(
        (await _await(t, check.getDoc('users/${u.uid}/devices', deviceId)))?[
            'fcmToken'],
        'fcm_before_unmount',
      );

      await _await(t, pushAdapter.dispose());
      state.dispose();
    });

    testWidgets(
        'Minor 1: SettingsScreen khi !isAnyCloudBound (sau leaveFamily) bật công tắc chỉ xin quyền cục bộ, không ghi devices',
        (t) async {
      await t.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => t.binding.setSurfaceSize(null));

      final appStore = MemoryKeyValueStore();
      final syncStore = MemoryKeyValueStore();
      final alarms = _SpyAlarmService();
      final pushAdapter = MemoryPushMessagingAdapter(
        initialToken: 'fcm_left_1',
        initialPermission: false,
        grantOnRequest: true,
      );
      final backend = MemoryBackend();
      final state = FamilyHubState(storage: appStore, alarmService: alarms);
      state.completeOnboardingCreateNew(
        fullName: 'Chú Năm',
        familyName: 'Nhà Năm',
      );
      final cloud = await buildCloudServicesWith(
        state: state,
        appStore: appStore,
        syncStore: syncStore,
        auth: FakeAuthService(),
        remoteFactory: (id) => MemoryRemoteStore.client(backend, id),
        pushAdapter: pushAdapter,
      );
      Future<void> stopCloud(
        CloudServices c,
        MemoryPushMessagingAdapter a,
        FamilyHubState s,
      ) async {
        await _await(t, c.push?.dispose() ?? Future<void>.value());
        await _await(t, c.clanSync?.stop() ?? Future<void>.value());
        await _await(t, c.sync.stop());
        await _await(t, a.dispose());
        s.dispose();
      }

      addTearDown(() => stopCloud(cloud, pushAdapter, state));

      final u = await _await(t, cloud.auth.signInWithGoogle());
      await _await(t, cloud.family.createFamily(u));
      await _await(
        t,
        cloud.family.deleteFamily(
          confirmName: state.spaceSettings(AppSpace.family).name,
        ),
      );
      expect(state.isAnyCloudBound, isFalse);
      expect(cloud.auth.currentUser, isNotNull);

      state.updateAppSettings(
        state.appSettings.copyWith(
          notifyMessages: false,
          showDmPreviewOnLockScreen: false,
        ),
      );

      await t.pumpWidget(
        CloudScope(
          services: cloud,
          child: FamilyHubScope(
            state: state,
            child: const MaterialApp(
              home: SettingsScreen(initialTab: 0),
            ),
          ),
        ),
      );
      await _settle(t);

      await t.scrollUntilVisible(
        find.text('Tin nhắn gia đình và dòng họ'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await _tapText(t, 'Tin nhắn gia đình và dòng họ');
      expect(state.appSettings.notifyMessages, isTrue);
      expect(alarms.requestPermissionCalls, 1);
      expect(pushAdapter.requestPermissionCalls, 0);

      await t.scrollUntilVisible(
        find.text('Hiện nội dung tin nhắn riêng ở màn hình khoá'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await _tapText(t, 'Hiện nội dung tin nhắn riêng ở màn hình khoá');
      expect(state.appSettings.showDmPreviewOnLockScreen, isTrue);

      final check = MemoryRemoteStore.client(backend, 'check');
      expect(
        await _await(
          t,
          check.getDoc('users/${u.uid}/devices', cloud.sync.deviceId),
        ),
        isNull,
      );

      // Khi đã gắn nhà nhưng cloudSessionExpired == true cũng không gọi push.
      await _await(t, cloud.family.createFamily(u));
      state.setCloudSessionExpired(true);
      state.updateAppSettings(
        state.appSettings.copyWith(notifyMessages: false),
      );
      await _settle(t);

      await t.scrollUntilVisible(
        find.text('Tin nhắn gia đình và dòng họ'),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      await _tapText(t, 'Tin nhắn gia đình và dòng họ');
      expect(pushAdapter.requestPermissionCalls, 0);
      expect(
        await _await(
          t,
          check.getDoc('users/${u.uid}/devices', cloud.sync.deviceId),
        ),
        isNull,
      );
    });

    test(
        'Minor 2: unregisterCurrentDevice xen giữa await requestPermission / hasPermission / getToken không ghi đè lại doc',
        () async {
      final backend = MemoryBackend();
      final remote = MemoryRemoteStore.client(backend, 'dev_race');
      final check = MemoryRemoteStore.client(backend, 'check');
      final adapter = _ControllablePushAdapter(
        initialToken: 'fcm_initial_race',
        initialPermission: true,
        grantOnRequest: true,
      );
      final service = PushTokenService(
        adapter: adapter,
        remote: remote,
        deviceId: 'dev_race',
      );
      addTearDown(() async {
        await service.dispose();
        await adapter.dispose();
      });

      const settings = AppSettings();
      // 1. Ghi sẵn doc, rồi gọi requestPermissionAndRegister với permission prompt bị treo.
      await service.syncIfPermitted(uid: 'u_race', settings: settings);
      expect(await check.getDoc('users/u_race/devices', 'dev_race'), isNotNull);

      final permCompleter = Completer<bool>();
      adapter.requestPermissionCompleter = permCompleter;
      final reqFuture = service.requestPermissionAndRegister(
        uid: 'u_race',
        settings: settings,
      );
      await Future<void>.delayed(Duration.zero);
      expect(adapter.requestPermissionCalls, 1);

      // Đăng xuất (xoá doc) xen giữa lúc đang chờ prompt quyền.
      await service.unregisterCurrentDevice('u_race');
      expect(await check.getDoc('users/u_race/devices', 'dev_race'), isNull);

      // Người dùng bấm đồng ý muộn sau khi đã đăng xuất -> tuyệt đối không ghi lại doc.
      permCompleter.complete(true);
      final registered = await reqFuture;
      expect(registered, isFalse);
      expect(await check.getDoc('users/u_race/devices', 'dev_race'), isNull);

      // 2. unregisterCurrentDevice xen giữa await hasPermission() trong syncIfPermitted.
      adapter.requestPermissionCompleter = null;
      await service.requestPermissionAndRegister(uid: 'u_race', settings: settings);
      expect(await check.getDoc('users/u_race/devices', 'dev_race'), isNotNull);

      final hasPermCompleter = Completer<bool>();
      adapter.hasPermissionCompleter = hasPermCompleter;
      final syncFuture = service.syncIfPermitted(uid: 'u_race', settings: settings);
      await Future<void>.delayed(Duration.zero);

      await service.unregisterCurrentDevice('u_race');
      hasPermCompleter.complete(true);
      await syncFuture;
      expect(await check.getDoc('users/u_race/devices', 'dev_race'), isNull);

      // 3. unregisterCurrentDevice xen giữa await getToken() trong _writeDeviceDoc.
      adapter.hasPermissionCompleter = null;
      final tokenCompleter = Completer<String?>();
      adapter.getTokenCompleter = tokenCompleter;
      final syncFuture2 = service.syncIfPermitted(uid: 'u_race', settings: settings);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      await service.unregisterCurrentDevice('u_race');
      tokenCompleter.complete('fcm_late_token');
      await syncFuture2;
      expect(await check.getDoc('users/u_race/devices', 'dev_race'), isNull);
    });

    testWidgets(
        'Minor 3: tạo/vào nhà ở AccountSyncSection và tạo/vào họ ở ClanCloudSection & ClanStartPanel gọi xin quyền push',
        (t) async {
      await t.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => t.binding.setSurfaceSize(null));

      final backend = MemoryBackend();
      final check = MemoryRemoteStore.client(backend, 'check');

      Future<void> stopCloud(
        CloudServices c,
        MemoryPushMessagingAdapter a,
        FamilyHubState s,
      ) async {
        await _await(t, c.push?.dispose() ?? Future<void>.value());
        await _await(t, c.clanSync?.stop() ?? Future<void>.value());
        await _await(t, c.sync.stop());
        await _await(t, a.dispose());
        s.dispose();
      }

      // 1a. AccountSyncSection: tạo nhà từ Cài đặt ("Đưa sổ này lên máy chủ")
      final store1 = MemoryKeyValueStore();
      final syncStore1 = MemoryKeyValueStore();
      final adapter1 = MemoryPushMessagingAdapter(
        initialToken: 'fcm_acct_create',
        initialPermission: false,
        grantOnRequest: true,
      );
      final state1 = FamilyHubState(
        storage: store1,
        alarmService: _SpyAlarmService(),
      );
      state1.completeOnboardingCreateNew(fullName: 'Bác Hai', familyName: 'Nhà Hai');
      final cloud1 = await buildCloudServicesWith(
        state: state1,
        appStore: store1,
        syncStore: syncStore1,
        auth: FakeAuthService(),
        remoteFactory: (id) => MemoryRemoteStore.client(backend, id),
        pushAdapter: adapter1,
      );
      addTearDown(() => stopCloud(cloud1, adapter1, state1));

      await t.pumpWidget(
        CloudScope(
          services: cloud1,
          child: FamilyHubScope(
            state: state1,
            child: const MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(child: AccountSyncSection()),
              ),
            ),
          ),
        ),
      );
      await _settle(t);
      await _tapText(t, 'Đăng nhập');
      await _tapText(t, 'Tiếp tục với Google');
      await _tapText(t, 'Đưa sổ này lên mạng');

      final u1 = cloud1.auth.currentUser!;
      expect(adapter1.requestPermissionCalls, 1);
      expect(
        (await _await(
          t,
          check.getDoc('users/${u1.uid}/devices', cloud1.sync.deviceId),
        ))?['fcmToken'],
        'fcm_acct_create',
      );
      final famInviteCode = await _await(t, cloud1.family.createInviteCode());

      // 1b. AccountSyncSection: vào nhà bằng mã mời từ Cài đặt
      final store1b = MemoryKeyValueStore();
      final syncStore1b = MemoryKeyValueStore();
      final adapter1b = MemoryPushMessagingAdapter(
        initialToken: 'fcm_acct_join',
        initialPermission: false,
        grantOnRequest: true,
      );
      final auth1b = FakeAuthService(fakeGoogleEmail: 'join_fam@example.com');
      await _await(
        t,
        auth1b.registerWithEmail('skip_1b@example.com', 'secret1', displayName: 'S'),
      );
      await _await(t, auth1b.signOut());
      final state1b = FamilyHubState(
        storage: store1b,
        alarmService: _SpyAlarmService(),
      );
      state1b.completeOnboardingCreateNew(fullName: 'Cô Tám', familyName: 'Nhà Tám');
      final cloud1b = await buildCloudServicesWith(
        state: state1b,
        appStore: store1b,
        syncStore: syncStore1b,
        auth: auth1b,
        remoteFactory: (id) => MemoryRemoteStore.client(backend, id),
        pushAdapter: adapter1b,
      );
      addTearDown(() => stopCloud(cloud1b, adapter1b, state1b));

      await t.pumpWidget(
        CloudScope(
          services: cloud1b,
          child: FamilyHubScope(
            state: state1b,
            child: const MaterialApp(
              key: ValueKey('m3_1b'),
              home: Scaffold(
                body: SingleChildScrollView(child: AccountSyncSection()),
              ),
            ),
          ),
        ),
      );
      await _settle(t);
      await _tapText(t, 'Đăng nhập');
      await _tapText(t, 'Tiếp tục với Google');
      await _tapText(t, 'Vào nhà bằng mã');
      await t.enterText(
        find.widgetWithText(TextField, 'Mã mời'),
        famInviteCode,
      );
      await _tapText(t, 'Vào nhà');

      final u1b = cloud1b.auth.currentUser!;
      expect(adapter1b.requestPermissionCalls, 1);
      expect(
        (await _await(
          t,
          check.getDoc('users/${u1b.uid}/devices', cloud1b.sync.deviceId),
        ))?['fcmToken'],
        'fcm_acct_join',
      );

      // 1c. AccountSyncSection: enterFamily (tài khoản đã có nhà trên server)
      final store1c = MemoryKeyValueStore();
      final syncStore1c = MemoryKeyValueStore();
      final adapter1c = MemoryPushMessagingAdapter(
        initialToken: 'fcm_acct_enter',
        initialPermission: false,
        grantOnRequest: true,
      );
      final auth1c = FakeAuthService(fakeGoogleEmail: 'join_fam@example.com');
      await _await(
        t,
        auth1c.registerWithEmail('skip_1c@example.com', 'secret1', displayName: 'S'),
      );
      await _await(t, auth1c.signOut());
      final state1c = FamilyHubState(
        storage: store1c,
        alarmService: _SpyAlarmService(),
      );
      state1c.completeOnboardingCreateNew(fullName: 'Cô Tám', familyName: 'Nhà Tám');
      final cloud1c = await buildCloudServicesWith(
        state: state1c,
        appStore: store1c,
        syncStore: syncStore1c,
        auth: auth1c,
        remoteFactory: (id) => MemoryRemoteStore.client(backend, id),
        pushAdapter: adapter1c,
      );
      addTearDown(() => stopCloud(cloud1c, adapter1c, state1c));

      await t.pumpWidget(
        CloudScope(
          services: cloud1c,
          child: FamilyHubScope(
            state: state1c,
            child: const MaterialApp(
              key: ValueKey('m3_1c'),
              home: Scaffold(
                body: SingleChildScrollView(child: AccountSyncSection()),
              ),
            ),
          ),
        ),
      );
      await _settle(t);
      await _tapText(t, 'Đăng nhập');
      await _tapText(t, 'Tiếp tục với Google');

      expect(adapter1c.requestPermissionCalls, 1);
      expect(
        (await _await(
          t,
          check.getDoc('users/${u1b.uid}/devices', cloud1c.sync.deviceId),
        ))?['fcmToken'],
        'fcm_acct_enter',
      );

      // 2a. ClanCloudSection: lập họ trên máy chủ
      final store2 = MemoryKeyValueStore();
      final syncStore2 = MemoryKeyValueStore();
      final adapter2 = MemoryPushMessagingAdapter(
        initialToken: 'fcm_clan_sec',
        initialPermission: false,
        grantOnRequest: true,
      );
      final auth2 = FakeAuthService();
      await _await(
        t,
        auth2.registerWithEmail('skip_2a@example.com', 'secret1', displayName: 'S'),
      );
      await _await(
        t,
        auth2.registerWithEmail('skip_2b@example.com', 'secret1', displayName: 'S'),
      );
      await _await(t, auth2.signOut());
      final state2 = FamilyHubState(
        storage: store2,
        alarmService: _SpyAlarmService(),
      );
      state2.completeOnboardingCreateNew(fullName: 'Ông Ba', familyName: 'Nhà Ba');
      state2.createClan(name: 'Họ Ba');
      final cloud2 = await buildCloudServicesWith(
        state: state2,
        appStore: store2,
        syncStore: syncStore2,
        auth: auth2,
        remoteFactory: (id) => MemoryRemoteStore.client(backend, id),
        pushAdapter: adapter2,
      );
      addTearDown(() => stopCloud(cloud2, adapter2, state2));
      await _await(t, cloud2.auth.signInWithGoogle());

      await t.pumpWidget(
        CloudScope(
          services: cloud2,
          child: FamilyHubScope(
            state: state2,
            child: const MaterialApp(
              key: ValueKey('m3_2a'),
              home: Scaffold(
                body: SingleChildScrollView(child: ClanCloudSection()),
              ),
            ),
          ),
        ),
      );
      await _settle(t);
      await _tapText(t, 'Lập dòng họ trên mạng');

      final u2 = cloud2.auth.currentUser!;
      expect(adapter2.requestPermissionCalls, 1);
      expect(
        (await _await(
          t,
          check.getDoc('users/${u2.uid}/devices', cloud2.sync.deviceId),
        ))?['fcmToken'],
        'fcm_clan_sec',
      );
      final clanInviteCode = await _await(t, cloud2.clan!.createClanInvite());

      // 2b. ClanCloudSection: vào họ bằng mã mời từ Cài đặt
      final store2b = MemoryKeyValueStore();
      final syncStore2b = MemoryKeyValueStore();
      final adapter2b = MemoryPushMessagingAdapter(
        initialToken: 'fcm_clan_join',
        initialPermission: false,
        grantOnRequest: true,
      );
      final auth2b = FakeAuthService();
      for (var i = 0; i < 3; i++) {
        await _await(
          t,
          auth2b.registerWithEmail('skip_2b_$i@example.com', 'secret1', displayName: 'S'),
        );
      }
      await _await(t, auth2b.signOut());
      final state2b = FamilyHubState(
        storage: store2b,
        alarmService: _SpyAlarmService(),
      );
      state2b.completeOnboardingCreateNew(fullName: 'Chị Bảy', familyName: 'Nhà Bảy');
      final cloud2b = await buildCloudServicesWith(
        state: state2b,
        appStore: store2b,
        syncStore: syncStore2b,
        auth: auth2b,
        remoteFactory: (id) => MemoryRemoteStore.client(backend, id),
        pushAdapter: adapter2b,
      );
      addTearDown(() => stopCloud(cloud2b, adapter2b, state2b));
      await _await(t, cloud2b.auth.signInWithGoogle());

      await t.pumpWidget(
        CloudScope(
          services: cloud2b,
          child: FamilyHubScope(
            state: state2b,
            child: const MaterialApp(
              key: ValueKey('m3_2b'),
              home: Scaffold(
                body: SingleChildScrollView(child: ClanCloudSection()),
              ),
            ),
          ),
        ),
      );
      await _settle(t);
      await _tapText(t, 'Vào họ bằng mã mời');
      await t.enterText(
        find.widgetWithText(TextField, 'Mã mời'),
        clanInviteCode,
      );
      await _tapText(t, 'Vào họ');

      final u2b = cloud2b.auth.currentUser!;
      expect(adapter2b.requestPermissionCalls, 1);
      expect(
        (await _await(
          t,
          check.getDoc('users/${u2b.uid}/devices', cloud2b.sync.deviceId),
        ))?['fcmToken'],
        'fcm_clan_join',
      );

      // 2c. ClanCloudSection: _signIn tự resumeClan
      final store2c = MemoryKeyValueStore();
      final syncStore2c = MemoryKeyValueStore();
      final adapter2c = MemoryPushMessagingAdapter(
        initialToken: 'fcm_clan_resume',
        initialPermission: false,
        grantOnRequest: true,
      );
      final auth2c = FakeAuthService();
      for (var i = 0; i < 3; i++) {
        await _await(
          t,
          auth2c.registerWithEmail('skip_2c_$i@example.com', 'secret1', displayName: 'S'),
        );
      }
      await _await(t, auth2c.signOut());
      final state2c = FamilyHubState(
        storage: store2c,
        alarmService: _SpyAlarmService(),
      );
      state2c.completeOnboardingCreateNew(fullName: 'Chị Bảy', familyName: 'Nhà Bảy');
      final cloud2c = await buildCloudServicesWith(
        state: state2c,
        appStore: store2c,
        syncStore: syncStore2c,
        auth: auth2c,
        remoteFactory: (id) => MemoryRemoteStore.client(backend, id),
        pushAdapter: adapter2c,
      );
      addTearDown(() => stopCloud(cloud2c, adapter2c, state2c));

      await t.pumpWidget(
        CloudScope(
          services: cloud2c,
          child: FamilyHubScope(
            state: state2c,
            child: const MaterialApp(
              key: ValueKey('m3_2c'),
              home: Scaffold(
                body: SingleChildScrollView(child: ClanCloudSection()),
              ),
            ),
          ),
        ),
      );
      await _settle(t);
      await _tapText(t, 'Đăng nhập để dùng dòng họ trên mạng');
      await _tapText(t, 'Tiếp tục với Google');

      expect(adapter2c.requestPermissionCalls, 1);
      expect(
        (await _await(
          t,
          check.getDoc('users/${u2b.uid}/devices', cloud2c.sync.deviceId),
        ))?['fcmToken'],
        'fcm_clan_resume',
      );

      // 3. ClanStartPanel: "Khởi tạo dòng họ mới" khi đã đăng nhập
      final store3 = MemoryKeyValueStore();
      final syncStore3 = MemoryKeyValueStore();
      final adapter3 = MemoryPushMessagingAdapter(
        initialToken: 'fcm_clan_start',
        initialPermission: false,
        grantOnRequest: true,
      );
      final auth3 = FakeAuthService();
      for (var i = 0; i < 4; i++) {
        await _await(
          t,
          auth3.registerWithEmail('skip_3_$i@example.com', 'secret1', displayName: 'S'),
        );
      }
      await _await(t, auth3.signOut());
      final state3 = FamilyHubState(
        storage: store3,
        alarmService: _SpyAlarmService(),
      );
      state3.completeOnboardingCreateNew(fullName: 'Cô Tư', familyName: 'Nhà Tư');
      final cloud3 = await buildCloudServicesWith(
        state: state3,
        appStore: store3,
        syncStore: syncStore3,
        auth: auth3,
        remoteFactory: (id) => MemoryRemoteStore.client(backend, id),
        pushAdapter: adapter3,
      );
      addTearDown(() => stopCloud(cloud3, adapter3, state3));
      await _await(t, cloud3.auth.signInWithGoogle());

      await t.pumpWidget(
        CloudScope(
          services: cloud3,
          child: FamilyHubScope(
            state: state3,
            child: const MaterialApp(
              key: ValueKey('m3_3'),
              home: Scaffold(body: ClanStartPanel()),
            ),
          ),
        ),
      );
      await _settle(t);
      await _tapText(t, 'Tạo dòng họ mới');
      await t.enterText(
        find.widgetWithText(TextField, 'Tên dòng họ'),
        'Họ Tư',
      );
      await _tapText(t, 'Tạo');

      final u3 = cloud3.auth.currentUser!;
      expect(adapter3.requestPermissionCalls, 1);
      expect(
        (await _await(
          t,
          check.getDoc('users/${u3.uid}/devices', cloud3.sync.deviceId),
        ))?['fcmToken'],
        'fcm_clan_start',
      );
    });
  });
}
