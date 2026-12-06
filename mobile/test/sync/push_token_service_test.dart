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

      await _tapText(t, 'Tạo gia đình mới');
      await _tapText(t, 'Tiếp tục với Google');
      await t.enterText(
        find.widgetWithText(TextField, 'Họ và tên'),
        'Trần Bình',
      );
      await _tapText(t, 'Tiếp tục');
      await _tapText(t, 'Hoàn tất');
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
      });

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
  });
}
