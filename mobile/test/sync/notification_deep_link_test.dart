import 'dart:async';

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/cloud/sos_alert_service.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/notifications/notification_deep_link.dart';
import 'package:family_hub/core/notifications/push_token_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/widgets/intro_splash.dart';
import 'package:family_hub/features/calendar/presentation/calendar_screen.dart';
import 'package:family_hub/features/events/presentation/invitation_screens.dart';
import 'package:family_hub/features/inbox/presentation/conversation_screens.dart';
import 'package:family_hub/features/inbox/presentation/inbox_hub_screen.dart';
import 'package:family_hub/features/notebook/presentation/tasks_plans_views.dart';
import 'package:family_hub/features/senior/presentation/incoming_sos_alert_screen.dart';
import 'package:family_hub/features/settings/presentation/settings_screen.dart';
import 'package:family_hub/features/vault/presentation/vault_screen.dart';
import 'package:family_hub/features/vehicles/presentation/vehicle_screens.dart';
import 'package:family_hub/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/tap_back.dart';

final _emojiRegex = RegExp(
  r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]',
  unicode: true,
);

class _FailingReadRemote implements RemoteStore {
  _FailingReadRemote(this._inner);
  final MemoryRemoteStore _inner;

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) =>
      _inner.apply(ops, deviceId: deviceId);

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String collectionPath, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) =>
      throw const RemoteOfflineException();

  @override
  Future<Map<String, dynamic>?> getDoc(String collectionPath, String id) =>
      throw const RemoteOfflineException();

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) =>
      _inner.watch(collectionPath, filter: filter);
}

Future<void> _settle(WidgetTester t, {bool Function()? until}) async {
  for (var i = 0; i < 40 && !(until?.call() ?? false); i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 60));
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

Future<({
  CloudServices cloud,
  FamilyHubState state,
  MemoryPushMessagingAdapter pushAdapter,
  MockLocalAlarmService alarms,
  MemoryBackend backend,
  AuthUser user,
})> _setupCloudDevice(
  WidgetTester t, {
  bool initialPermission = true,
  bool grantOnRequest = true,
  Map<String, dynamic>? initialMessage,
  bool withClan = true,
  bool failSosFetch = false,
}) async {
  final backend = MemoryBackend();
  final appStore = MemoryKeyValueStore();
  final syncStore = MemoryKeyValueStore();
  final alarms = MockLocalAlarmService();
  final pushAdapter = MemoryPushMessagingAdapter(
    initialToken: 'fcm_deep_link_1',
    initialPermission: initialPermission,
    grantOnRequest: grantOnRequest,
    initialMessage: initialMessage,
  );
  final state = FamilyHubState(storage: appStore, alarmService: alarms);
  state.completeOnboardingCreateNew(
    fullName: 'Nguyễn Hùng',
    familyName: 'Nhà Hùng',
  );
  if (withClan) {
    state.createClan(name: 'Họ Nguyễn');
  }

  final auth = FakeAuthService(
    fakeGoogleEmail: 'hung@example.com',
    fakeGoogleName: 'Nguyễn Hùng',
  );
  final user = await _await(t, auth.signInWithGoogle());

  final cloud = await _await(
    t,
    buildCloudServicesWith(
      state: state,
      appStore: appStore,
      syncStore: syncStore,
      auth: auth,
      remoteFactory: (id) => MemoryRemoteStore.client(backend, id),
      pushAdapter: pushAdapter,
      sosAlerts: failSosFetch
          ? SosAlertService(
              remote: _FailingReadRemote(MemoryRemoteStore.client(backend, 'f')),
              state: state,
              deviceId: 'dev_fail',
              auth: auth,
            )
          : null,
    ),
  );

  await _await(t, cloud.family.createFamily(user));
  if (withClan) {
    await _await(t, cloud.clan!.createClan(user));
  }
  await _await(t, cloud.sync.stop());
  await _await(t, cloud.clanSync?.stop() ?? Future<void>.value());

  addTearDown(() async {
    await _await(t, cloud.push?.dispose() ?? Future<void>.value());
    await _await(t, cloud.clanSync?.stop() ?? Future<void>.value());
    await _await(t, cloud.sync.stop());
    await _await(t, pushAdapter.dispose());
    state.dispose();
  });

  return (
    cloud: cloud,
    state: state,
    pushAdapter: pushAdapter,
    alarms: alarms,
    backend: backend,
    user: user,
  );
}

void _expectSingleLineText(WidgetTester t, String text) {
  final finder = find.text(text);
  expect(finder, findsWidgets, reason: 'Thiếu nhãn "$text"');
  final w = t.widget<Text>(finder.last);
  expect(w.maxLines, 1, reason: '"$text" cần maxLines: 1');
  expect(w.softWrap, isFalse, reason: '"$text" cần softWrap: false');
}

void main() {
  test(
      'NotificationDeepLink.fromPayloadMap và encode/decode đọc đúng đủ 9 loại payload',
      () {
    final samples = <Map<String, dynamic>>[
      {
        'type': 'sos',
        'space': 'family',
        'targetId': 'sos_123',
        'familyId': 'fam_1',
        'clanId': '',
        'alertId': 'sos_123',
        'senderName': 'Bà Hoa',
        'batteryPercent': '22',
        'homeAddress': 'Số 10 Đông Sơn',
        'calledPhone': '0987654321',
      },
      {
        'type': 'dm',
        'space': 'family',
        'targetId': 'dm:p_me|p_vo',
        'familyId': 'fam_1',
        'clanId': '',
        'alertId': '',
      },
      {
        'type': 'message',
        'space': 'clan',
        'targetId': 'clanBroadcast',
        'familyId': '',
        'clanId': 'clan_1',
        'alertId': '',
      },
      {
        'type': 'invitation',
        'space': 'family',
        'targetId': 'inv_gio_1',
        'familyId': 'fam_1',
        'clanId': '',
        'alertId': '',
      },
      {
        'type': 'task',
        'space': 'clan',
        'targetId': 'task_99',
        'familyId': '',
        'clanId': 'clan_1',
        'alertId': '',
      },
      {
        'type': 'anniversary',
        'space': 'clan',
        'targetId': 'p_ong_noi',
        'familyId': '',
        'clanId': 'clan_1',
        'alertId': '',
        'focusDate': '2026-09-12',
      },
      {
        'type': 'vehicle',
        'space': 'family',
        'targetId': 'veh_1',
        'familyId': 'fam_1',
        'clanId': '',
        'alertId': '',
      },
      {
        'type': 'vault',
        'space': 'personal',
        'targetId': 'doc_vault_1',
        'familyId': '',
        'clanId': '',
        'alertId': '',
      },
      {
        'type': 'member',
        'space': 'clan',
        'targetId': 'uid_new_1',
        'familyId': '',
        'clanId': 'clan_1',
        'alertId': '',
      },
    ];

    final expectedSpaces = {
      'sos': AppSpace.family,
      'dm': AppSpace.family,
      'message': AppSpace.clan,
      'invitation': AppSpace.family,
      'task': AppSpace.clan,
      'anniversary': AppSpace.clan,
      'vehicle': AppSpace.family,
      'vault': AppSpace.personal,
      'member': AppSpace.clan,
    };

    for (final raw in samples) {
      final link = NotificationDeepLink.fromPayloadMap(raw);
      expect(link.type, raw['type']);
      expect(link.space, raw['space']);
      expect(link.targetId, raw['targetId']);
      expect(link.familyId, raw['familyId']);
      expect(link.clanId, raw['clanId']);
      expect(link.alertId, raw['alertId']);
      expect(link.appSpace, expectedSpaces[raw['type']]);

      final encoded = link.encodePayload();
      final decoded = NotificationDeepLink.decodePayload(encoded);
      expect(decoded, isNotNull);
      expect(decoded!.type, link.type);
      expect(decoded.space, link.space);
      expect(decoded.targetId, link.targetId);
      expect(decoded.familyId, link.familyId);
      expect(decoded.clanId, link.clanId);
      expect(decoded.alertId, link.alertId);
      expect(decoded.appSpace, link.appSpace);
      if (raw['type'] == 'sos') {
        expect(decoded.extras['senderName'], 'Bà Hoa');
        expect(decoded.extras['calledPhone'], '0987654321');
      }
      if (raw['type'] == 'anniversary') {
        expect(decoded.extras['focusDate'], '2026-09-12');
      }
    }

    // Payload thực tế từ Task 8 (nhắc hạn Két cục bộ).
    const vaultJson =
        '{"type":"vault","space":"personal","targetId":"v_hc_1","familyId":"","clanId":"","alertId":""}';
    final vaultDecoded = NotificationDeepLink.decodePayload(vaultJson);
    expect(vaultDecoded, isNotNull);
    expect(vaultDecoded!.type, 'vault');
    expect(vaultDecoded.appSpace, AppSpace.personal);
    expect(vaultDecoded.targetId, 'v_hc_1');

    // Payload lồng trong `data` như FCM RemoteMessage.
    final nested = NotificationDeepLink.fromPayloadMap({
      'title': 'KHẨN CẤP: Bà Lan vừa bấm SOS',
      'body': 'Cần giúp ngay',
      'data': {
        'type': 'sos',
        'space': 'family',
        'targetId': 'sos_nested',
        'familyId': 'fam_9',
        'clanId': '',
        'alertId': 'sos_nested',
      },
    });
    expect(nested.type, 'sos');
    expect(nested.alertId, 'sos_nested');
    expect(nested.familyId, 'fam_9');
    expect(nested.extras['title'], 'KHẨN CẤP: Bà Lan vừa bấm SOS');

    expect(NotificationDeepLink.decodePayload(null), isNull);
    expect(NotificationDeepLink.decodePayload(''), isNull);
    expect(NotificationDeepLink.decodePayload('not-json'), isNull);
    expect(NotificationDeepLink.decodePayload('{}'), isNull);
  });

  testWidgets(
      'bấm thông báo sos (kể cả fallback mất mạng), dm, message, invitation, task, anniversary, vehicle, vault, member mở đúng màn và đúng không gian',
      (t) async {
    await t.binding.setSurfaceSize(const Size(420, 880));
    addTearDown(() => t.binding.setSurfaceSize(null));

    final setup = await _setupCloudDevice(t);
    final state = setup.state;
    final cloud = setup.cloud;
    final fid = state.cloudFamilyId!;
    final cid = state.cloudClanId!;

    // Seed dữ liệu đích trong state & backend.
    final writer = MemoryRemoteStore.client(setup.backend, 'writer');
    await _await(
      t,
      writer.apply([
        UpsertOp('families/$fid/sosAlerts', 'sos_online_1', {
          'id': 'sos_online_1',
          'familyId': fid,
          'senderUid': 'uid_ba',
          'senderPersonId': 'p_ba',
          'senderName': 'Bà Nội',
          'atIso': '2026-12-06T03:00:00.000Z',
          'lat': 21.0285,
          'lng': 105.8542,
          'batteryPercent': 15,
          'homeAddress': '18 Hàng Bài, Hà Nội',
          'calledName': 'Anh Hùng',
          'calledPhone': '0911222333',
        }),
      ], deviceId: 'writer'),
    );

    state.addSpaceMember(
      AppSpace.family,
      const SpaceMember(
        id: 'm_vo',
        personId: 'p_vo',
        name: 'Trần Thị Mai',
        relation: 'Vợ',
        role: 'Thành viên',
        phone: '0988222333',
      ),
    );

    final inv = state.createInvitation(
      eventKey: 'ev_gio_1',
      title: 'Cỗ giỗ cụ Tổ',
      eventDate: DateTime(2026, 12, 20, 10, 30),
      space: AppSpace.clan,
      inviteeIds: const ['p_self'],
    )!;

    const veh = VehicleRecord(
      id: 'veh_1',
      name: 'Toyota Vios',
      plate: '30A-123.45',
      driver: 'Nguyễn Hùng',
      odometerKm: 25000,
      inspectionDue: '20/12/2026',
      insuranceDue: '20/12/2026',
      spaceOwner: AppSpace.family,
    );
    state.addVehicle(veh);

    late BuildContext navCtx;
    await t.pumpWidget(
      CloudScope(
        services: cloud,
        child: FamilyHubScope(
          state: state,
          child: MaterialApp(
            home: Builder(
              builder: (ctx) {
                navCtx = ctx;
                return const Scaffold(body: Text('home'));
              },
            ),
          ),
        ),
      ),
    );
    await _settle(t);

    // 1. SOS online -> fetchAlert từ server (gọi trùng lúc đang mở không chồng thêm màn).
    await _await(
      t,
      NotificationDeepLinkRouter.open(
        navCtx,
        state,
        cloud,
        NotificationDeepLink(
          type: 'sos',
          space: 'family',
          targetId: 'sos_online_1',
          familyId: fid,
          alertId: 'sos_online_1',
        ),
      ),
    );
    await _await(
      t,
      NotificationDeepLinkRouter.open(
        navCtx,
        state,
        cloud,
        NotificationDeepLink(
          type: 'sos',
          space: 'family',
          targetId: 'sos_online_1',
          familyId: fid,
          alertId: 'sos_online_1',
        ),
      ),
    );
    await _settle(t);
    expect(find.byType(IncomingSosAlertScreen), findsOneWidget);
    expect(find.text('Bà Nội vừa bấm SOS'), findsOneWidget);
    expect(find.textContaining('18 Hàng Bài'), findsOneWidget);
    await t.tap(find.text('Đóng'));
    await _settle(t);
    expect(find.byType(IncomingSosAlertScreen), findsNothing);

    // 1b. SOS mất mạng -> fallback từ extras/payload.
    final offlineSos = SosAlertService(
      remote: _FailingReadRemote(MemoryRemoteStore.client(setup.backend, 'off')),
      state: state,
      deviceId: 'dev_off',
      auth: cloud.auth,
    );
    final offlineCloud = CloudServices(
      auth: cloud.auth,
      family: cloud.family,
      sync: cloud.sync,
      clan: cloud.clan,
      clanSync: cloud.clanSync,
      push: cloud.push,
      sosAlerts: offlineSos,
    );
    await _await(
      t,
      NotificationDeepLinkRouter.open(
        navCtx,
        state,
        offlineCloud,
        const NotificationDeepLink(
          type: 'sos',
          space: 'family',
          targetId: 'sos_offline_9',
          familyId: 'fam_x',
          alertId: 'sos_offline_9',
          extras: {
            'senderName': 'Ông Ngoại',
            'batteryPercent': '11',
            'homeAddress': 'Ngõ 4 Giải Phóng',
            'calledPhone': '0909888777',
          },
        ),
      ),
    );
    await _settle(t);
    expect(find.byType(IncomingSosAlertScreen), findsOneWidget);
    expect(find.text('Ông Ngoại vừa bấm SOS'), findsOneWidget);
    expect(find.textContaining('Ngõ 4 Giải Phóng'), findsOneWidget);
    await t.tap(find.text('Đóng'));
    await _settle(t);

    // 2. DM -> ConversationScreen đúng khoá dm.
    final dmKey = state.directKeyWith('p_vo');
    await _await(
      t,
      NotificationDeepLinkRouter.open(
        navCtx,
        state,
        cloud,
        NotificationDeepLink(
          type: 'dm',
          space: 'family',
          targetId: dmKey,
          familyId: fid,
        ),
      ),
    );
    await _settle(t);
    expect(find.byType(ConversationScreen), findsOneWidget);
    final dmScreen = t.widget<ConversationScreen>(find.byType(ConversationScreen));
    expect(dmScreen.conversationKey, dmKey);
    Navigator.of(navCtx).pop();
    await _settle(t);

    // 3. Message -> ConversationScreen đúng kênh (familyChat / clanBroadcast).
    await _await(
      t,
      NotificationDeepLinkRouter.open(
        navCtx,
        state,
        cloud,
        NotificationDeepLink(
          type: 'message',
          space: 'clan',
          targetId: 'clanBroadcast',
          clanId: cid,
        ),
      ),
    );
    await _settle(t);
    expect(find.byType(ConversationScreen), findsOneWidget);
    expect(
      t.widget<ConversationScreen>(find.byType(ConversationScreen)).conversationKey,
      'clanBroadcast',
    );
    Navigator.of(navCtx).pop();
    await _settle(t);

    // 4. Invitation -> InvitationScreen đúng invId.
    await _await(
      t,
      NotificationDeepLinkRouter.open(
        navCtx,
        state,
        cloud,
        NotificationDeepLink(
          type: 'invitation',
          space: 'clan',
          targetId: inv.id,
          clanId: cid,
        ),
      ),
    );
    await _settle(t);
    expect(find.byType(InvitationScreen), findsOneWidget);
    expect(find.text('Cỗ giỗ cụ Tổ'), findsOneWidget);
    Navigator.of(navCtx).pop();
    await _settle(t);

    // 4b. Invitation chưa sync về máy -> mở tab Cần duyệt & lời mời trong InboxHubScreen.
    await _await(
      t,
      NotificationDeepLinkRouter.open(
        navCtx,
        state,
        cloud,
        NotificationDeepLink(
          type: 'invitation',
          space: 'family',
          targetId: 'inv_missing',
          familyId: fid,
        ),
      ),
    );
    await _settle(t);
    expect(find.byType(InboxHubScreen), findsOneWidget);
    expect(
      t.widget<InboxHubScreen>(find.byType(InboxHubScreen)).initialTab,
      2,
    );
    Navigator.of(navCtx).pop();
    await _settle(t);

    // 5. Task -> openNotebookModule('tasks', space: link.appSpace).
    await _await(
      t,
      NotificationDeepLinkRouter.open(
        navCtx,
        state,
        cloud,
        NotificationDeepLink(
          type: 'task',
          space: 'clan',
          targetId: 'task_1',
          clanId: cid,
        ),
      ),
    );
    expect(state.currentTabIndex, 2);
    expect(state.activeSpace, AppSpace.clan);
    expect(state.consumeNotebookModule(), 'tasks');

    // 6. Anniversary -> openCalendarWithIntent đúng ngày + spaceFilter (và fallback DateTime.now()).
    await _await(
      t,
      NotificationDeepLinkRouter.open(
        navCtx,
        state,
        cloud,
        NotificationDeepLink(
          type: 'anniversary',
          space: 'clan',
          targetId: 'p_ong',
          clanId: cid,
          extras: const {'focusDate': '2026-10-15'},
        ),
      ),
    );
    expect(state.currentTabIndex, 1);
    final calIntent = state.consumeCalendarNavIntent();
    expect(calIntent, isNotNull);
    expect(calIntent!.spaceFilter, AppSpace.clan);
    expect(calIntent.focusDate, DateTime(2026, 10, 15));

    await _await(
      t,
      NotificationDeepLinkRouter.open(
        navCtx,
        state,
        cloud,
        NotificationDeepLink(
          type: 'anniversary',
          space: 'family',
          targetId: 'ev_1',
          familyId: fid,
        ),
      ),
    );
    final fallbackCalIntent = state.consumeCalendarNavIntent();
    expect(fallbackCalIntent, isNotNull);
    expect(fallbackCalIntent!.spaceFilter, AppSpace.family);
    expect(fallbackCalIntent.focusDate, isNotNull);

    // 7. Vehicle -> mở đúng xe khi có id, hoặc module vehicles.
    await _await(
      t,
      NotificationDeepLinkRouter.open(
        navCtx,
        state,
        cloud,
        NotificationDeepLink(
          type: 'vehicle',
          space: 'family',
          targetId: 'veh_1',
          familyId: fid,
        ),
      ),
    );
    await _settle(t);
    expect(find.byType(VehicleDetailScreen), findsOneWidget);
    expect(find.text('Toyota Vios'), findsOneWidget);
    Navigator.of(navCtx).pop();
    await _settle(t);

    await _await(
      t,
      NotificationDeepLinkRouter.open(
        navCtx,
        state,
        cloud,
        NotificationDeepLink(
          type: 'vehicle',
          space: 'family',
          targetId: 'veh_unknown',
          familyId: fid,
        ),
      ),
    );
    expect(state.currentTabIndex, 2);
    expect(state.activeSpace, AppSpace.family);
    expect(state.consumeNotebookModule(), 'vehicles');

    // 8. Vault -> openNotebookModule('vault', space: AppSpace.personal).
    await _await(
      t,
      NotificationDeepLinkRouter.open(
        navCtx,
        state,
        cloud,
        const NotificationDeepLink(
          type: 'vault',
          space: 'personal',
          targetId: 'doc_1',
        ),
      ),
    );
    expect(state.currentTabIndex, 2);
    expect(state.activeSpace, AppSpace.personal);
    expect(state.consumeNotebookModule(), 'vault');

    // 9. Member -> mở SettingsScreen(initialTab: 2, initialSpace: link.appSpace).
    await _await(
      t,
      NotificationDeepLinkRouter.open(
        navCtx,
        state,
        cloud,
        NotificationDeepLink(
          type: 'member',
          space: 'clan',
          targetId: 'uid_new',
          clanId: cid,
        ),
      ),
    );
    await _settle(t);
    expect(find.byType(SettingsScreen), findsOneWidget);
    final settingsWidget =
        t.widget<SettingsScreen>(find.byType(SettingsScreen));
    expect(settingsWidget.initialTab, 2);
    expect(settingsWidget.initialSpace, AppSpace.clan);
    Navigator.of(navCtx).pop();
    await _settle(t);

    // 10. InboxHubScreen: bấm thông báo security (SOS log) mở hộp thoại chi tiết SOS.
    state.recordSos('Đã gọi Anh Hùng (0987654321)', isTest: false);
    await _await(
      t,
      state.dispatchLocalNotification(
        notification: const HubNotification(
          id: 'sec_other_1',
          space: AppSpace.family,
          priority: NotificationPriority.p1Action,
          category: NotificationCategory.security,
          title: 'Kiểm tra quyền thiết bị',
          body: 'Có thiết bị mới vừa đăng nhập lúc 09:00.',
          createdAtIso: '2026-12-06T02:00:00.000Z',
          timeLabel: '09:00',
        ),
      ),
    );
    unawaited(
      Navigator.of(navCtx).push(
        MaterialPageRoute<void>(builder: (_) => const InboxHubScreen(initialTab: 0)),
      ),
    );
    await _settle(t);
    await t.tap(find.textContaining('Đã bấm SOS lúc').first);
    await _settle(t);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.textContaining('Anh Hùng'), findsWidgets);
    await t.tap(find.text('Đóng'));
    await _settle(t);

    // 10b. Mục NotificationCategory.security không phải sos_ không lấy nhầm chi tiết SOS cũ.
    await t.tap(find.text('Kiểm tra quyền thiết bị').first);
    await _settle(t);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Có thiết bị mới vừa đăng nhập lúc 09:00.'), findsOneWidget);
    expect(find.textContaining('Anh Hùng'), findsNothing);
    await t.tap(find.text('Đóng'));
    await _settle(t);
    Navigator.of(navCtx).pop();
    await _settle(t);
  });

  testWidgets(
      'luồng main.dart xử lý foreground message -> local notification, onMessageOpenedApp, và getInitialMessage sau first frame; dọn subscription khi dispose',
      (t) async {
    await t.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => t.binding.setSurfaceSize(null));

    final setup = await _setupCloudDevice(
      t,
      initialMessage: {
        'type': 'invitation',
        'space': 'family',
        'targetId': 'inv_cold_1',
        'familyId': 'fam_1',
        'clanId': '',
        'alertId': '',
      },
    );
    final state = setup.state;
    final cloud = setup.cloud;
    final fid = state.cloudFamilyId!;
    final coldInv = state.createInvitation(
      eventKey: 'ev_cold_1',
      title: 'Tiệc tất niên',
      eventDate: DateTime(2026, 12, 30),
      space: AppSpace.family,
      inviteeIds: const ['p_self'],
    )!;
    setup.pushAdapter.initialMessage = {
      'type': 'invitation',
      'space': 'family',
      'targetId': coldInv.id,
      'familyId': fid,
      'clanId': '',
      'alertId': '',
    };

    await t.pumpWidget(FamilyHubApp(initialState: state, cloud: cloud));
    await _settle(t);

    // 1. getInitialMessage() sau first frame mở đúng InvitationScreen.
    expect(find.byType(InvitationScreen), findsOneWidget);
    expect(find.text('Tiệc tất niên'), findsOneWidget);
    await t.tapBack();
    await _settle(t);
    expect(find.byType(InvitationScreen), findsNothing);

    // 2. onForegroundMessage -> showInstantNotification đúng 3 kênh, KHÔNG tự đẩy màn SOS (và không nhân đôi khi trùng alertId).
    setup.pushAdapter.emitForegroundMessage({
      'messageId': 'm_sos_fg',
      'title': 'KHẨN CẤP: Bà Hoa vừa bấm SOS',
      'body': 'Cần giúp ngay',
      'type': 'sos',
      'space': 'family',
      'targetId': 'sos_fg_1',
      'familyId': fid,
      'clanId': '',
      'alertId': 'sos_fg_1',
      'senderName': 'Bà Hoa',
      'calledPhone': '0987654321',
    });
    setup.pushAdapter.emitForegroundMessage({
      'messageId': 'm_sos_fg_dup',
      'title': 'KHẨN CẤP: Bà Hoa vừa bấm SOS',
      'body': 'Cần giúp ngay',
      'type': 'sos',
      'space': 'family',
      'targetId': 'sos_fg_1',
      'familyId': fid,
      'clanId': '',
      'alertId': 'sos_fg_1',
      'senderName': 'Bà Hoa',
      'calledPhone': '0987654321',
    });
    setup.pushAdapter.emitForegroundMessage({
      'messageId': 'm_dm_fg',
      'title': 'Tin nhắn riêng từ Vợ',
      'body': 'Nhớ mua sữa',
      'type': 'dm',
      'space': 'family',
      'targetId': 'dm:p_self|p_vo',
      'familyId': fid,
      'clanId': '',
      'alertId': '',
    });
    setup.pushAdapter.emitForegroundMessage({
      'messageId': 'm_task_fg',
      'title': 'Giao việc mới',
      'body': 'Quét sân',
      'type': 'task',
      'space': 'family',
      'targetId': 'task_fg_1',
      'familyId': fid,
      'clanId': '',
      'alertId': '',
    });
    await _settle(t);

    // Foreground SOS không tự đẩy IncomingSosAlertScreen.
    expect(find.byType(IncomingSosAlertScreen), findsNothing);
    expect(setup.alarms.instantDispatches, hasLength(3));
    expect(
      setup.alarms.instantDispatches[0].channelId,
      'family_hub_emergency',
    );
    expect(
      setup.alarms.instantDispatches[1].channelId,
      'family_hub_messages',
    );
    expect(
      setup.alarms.instantDispatches[2].channelId,
      'family_hub_reminders',
    );

    // 3. Bấm local notification (simulateNotificationTap) -> mở đúng màn SOS.
    setup.alarms.simulateNotificationTap(
      setup.alarms.instantDispatches[0].payload,
    );
    await _settle(t);
    expect(find.byType(IncomingSosAlertScreen), findsOneWidget);
    expect(find.text('Bà Hoa vừa bấm SOS'), findsOneWidget);
    await t.tap(find.text('Đóng'));
    await _settle(t);

    // 4. Bấm local notification Vault (payload từ Task 8) -> mở đúng Sổ tay Két cá nhân.
    setup.alarms.simulateNotificationTap(
      '{"type":"vault","space":"personal","targetId":"v_1","familyId":"","clanId":"","alertId":""}',
    );
    await _settle(t);
    expect(state.currentTabIndex, 2);
    expect(state.activeSpace, AppSpace.personal);
    expect(find.byType(VaultScreen), findsOneWidget);
    await t.tapBack();
    await _settle(t);

    // 5. onMessageOpenedApp -> mở đúng cuộc trò chuyện DM.
    setup.pushAdapter.emitMessageOpenedApp({
      'type': 'dm',
      'space': 'family',
      'targetId': 'dm:p_self|p_vo',
      'familyId': fid,
      'clanId': '',
      'alertId': '',
    });
    await _settle(t);
    expect(find.byType(ConversationScreen), findsOneWidget);
    await t.tapBack();
    await _settle(t);

    // 6. Dispose FamilyHubApp: dọn hết subscription & callback, không văng lỗi khi phát lại.
    await t.pumpWidget(const SizedBox.shrink());
    await _settle(t);
    expect(state.onAppSettingsChanged, isNull);
    expect(state.onNotificationPermissionGranted, isNull);

    final countBeforeDispose = setup.alarms.instantDispatches.length;
    setup.pushAdapter.emitForegroundMessage({
      'messageId': 'm_after_dispose',
      'title': 'Sau dispose',
      'body': 'Không được xử lý',
      'type': 'message',
      'space': 'family',
      'targetId': 'familyChat',
      'familyId': fid,
    });
    setup.pushAdapter.emitMessageOpenedApp({
      'type': 'dm',
      'space': 'family',
      'targetId': 'dm:p_self|p_vo',
      'familyId': fid,
    });
    setup.alarms.simulateNotificationTap(
      '{"type":"vault","space":"personal","targetId":"v_2"}',
    );
    await _settle(t);
    expect(setup.alarms.instantDispatches.length, countBeforeDispose);
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'khi chưa onboarding xong hoặc đang ở isExploreMode, xử lý thông báo an toàn và không đẩy DeviceNotificationPrefs lên server',
      (t) async {
    final backend = MemoryBackend();
    final appStore = MemoryKeyValueStore();
    final syncStore = MemoryKeyValueStore();
    final alarms = MockLocalAlarmService();
    final pushAdapter = MemoryPushMessagingAdapter(
      initialToken: 'fcm_safe_1',
      initialPermission: true,
      grantOnRequest: true,
      initialMessage: const {
        'type': 'sos',
        'space': 'family',
        'targetId': 'sos_guard_1',
        'familyId': 'fam_x',
        'alertId': 'sos_guard_1',
        'senderName': 'Bà Năm',
      },
    );
    final state = FamilyHubState(storage: appStore, alarmService: alarms);
    // Đang ở chế độ Dùng thử (explore).
    await state.enterExploreMode();
    final cloud = await _await(
      t,
      buildCloudServicesWith(
        state: state,
        appStore: appStore,
        syncStore: syncStore,
        auth: FakeAuthService(),
        remoteFactory: (id) => MemoryRemoteStore.client(backend, id),
        pushAdapter: pushAdapter,
      ),
    );
    addTearDown(() async {
      await _await(t, cloud.push?.dispose() ?? Future<void>.value());
      await _await(t, cloud.clanSync?.stop() ?? Future<void>.value());
      await _await(t, cloud.sync.stop());
      await _await(t, pushAdapter.dispose());
      state.dispose();
    });

    await t.pumpWidget(FamilyHubApp(initialState: state, cloud: cloud));
    await _settle(t);

    expect(find.byType(IncomingSosAlertScreen), findsNothing);
    state.updateAppSettings(
      state.appSettings.copyWith(notifyMessages: false, quietHoursEnabled: false),
    );
    pushAdapter.emitForegroundMessage({
      'type': 'dm',
      'space': 'family',
      'targetId': 'dm:a|b',
    });
    pushAdapter.emitMessageOpenedApp({
      'type': 'sos',
      'space': 'family',
      'targetId': 'sos_guard_2',
      'alertId': 'sos_guard_2',
    });
    await _settle(t);
    expect(alarms.instantDispatches, isEmpty);
    expect(find.byType(IncomingSosAlertScreen), findsNothing);
    expect(t.takeException(), isNull);

    // Chưa hoàn tất onboarding (!onboardingCompleted) -> an toàn, không crash, không đẩy prefs lên server.
    await t.pumpWidget(const SizedBox.shrink());
    await _settle(t);

    final onboardStore = MemoryKeyValueStore();
    final onboardSyncStore = MemoryKeyValueStore();
    final onboardAlarms = MockLocalAlarmService();
    final onboardPushAdapter = MemoryPushMessagingAdapter(
      initialToken: 'fcm_onboard_1',
      initialPermission: true,
      grantOnRequest: true,
      initialMessage: const {
        'type': 'sos',
        'space': 'family',
        'targetId': 'sos_onb_1',
        'familyId': 'fam_onb',
        'alertId': 'sos_onb_1',
      },
    );
    final onboardState = FamilyHubState(
      storage: onboardStore,
      alarmService: onboardAlarms,
    );
    await onboardState.loadFromStorage(enableFirstRunOnboarding: true);
    expect(onboardState.needsOnboarding, isTrue);

    final onboardAuth = FakeAuthService();
    final onboardUser = await _await(t, onboardAuth.signInWithGoogle());
    final onboardCloud = await _await(
      t,
      buildCloudServicesWith(
        state: onboardState,
        appStore: onboardStore,
        syncStore: onboardSyncStore,
        auth: onboardAuth,
        remoteFactory: (id) => MemoryRemoteStore.client(backend, id),
        pushAdapter: onboardPushAdapter,
      ),
    );
    addTearDown(() async {
      await _await(t, onboardCloud.push?.dispose() ?? Future<void>.value());
      await _await(t, onboardCloud.clanSync?.stop() ?? Future<void>.value());
      await _await(t, onboardCloud.sync.stop());
      await _await(t, onboardPushAdapter.dispose());
      onboardState.dispose();
    });

    await t.pumpWidget(
      FamilyHubApp(initialState: onboardState, cloud: onboardCloud),
    );
    await _settle(t);

    onboardState.updateAppSettings(
      onboardState.appSettings.copyWith(notifyMessages: false),
    );
    onboardPushAdapter.emitForegroundMessage({
      'type': 'dm',
      'space': 'family',
      'targetId': 'dm:a|b',
    });
    onboardAlarms.simulateNotificationTap(
      '{"type":"vault","space":"personal","targetId":"v_1"}',
    );
    await _settle(t);

    expect(onboardAlarms.instantDispatches, isEmpty);
    expect(find.byType(IncomingSosAlertScreen), findsNothing);
    final check = MemoryRemoteStore.client(backend, 'check_onb');
    expect(
      await _await(t, check.fetchAll('users/${onboardUser.uid}/devices')),
      isEmpty,
    );
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'màn Cài đặt có đủ công tắc từng loại thông báo và dòng SOS không tắt được',
      (t) async {
    await t.binding.setSurfaceSize(const Size(600, 1400));
    addTearDown(() => t.binding.setSurfaceSize(null));

    final setup = await _setupCloudDevice(
      t,
      initialPermission: false,
      grantOnRequest: true,
    );

    await t.pumpWidget(
      CloudScope(
        services: setup.cloud,
        child: FamilyHubScope(
          state: setup.state,
          child: const MaterialApp(
            home: SettingsScreen(initialTab: 0),
          ),
        ),
      ),
    );
    await _settle(t);

    final scrollable = find.byType(Scrollable).first;
    final expectedTitles = [
      'Cảnh báo khẩn cấp (SOS)',
      'Nhắc uống thuốc đúng giờ',
      'Nhắc ngày giỗ & ngày lễ Âm lịch',
      'Nhắc hạn hóa đơn, trả góp & đăng kiểm xe',
      'Nhắc hỏi thăm người thân',
      'Tin nhắn gia đình và dòng họ',
      'Nhắc việc nhà và giao việc',
      'Lời mời và sự kiện',
      'Thành viên mới vào nhà hoặc họ',
      'Hiện nội dung tin nhắn riêng ở màn hình khoá',
      'Giờ yên lặng ban đêm',
      'Gom các nhắc thành một bản tin',
    ];

    for (final title in expectedTitles) {
      await t.scrollUntilVisible(find.text(title), 250, scrollable: scrollable);
      expect(find.text(title), findsOneWidget);
      expect(_emojiRegex.hasMatch(title), isFalse);
    }

    await t.scrollUntilVisible(
      find.text('Cảnh báo khẩn cấp (SOS)'),
      -250,
      scrollable: scrollable,
    );
    expect(find.text('Luôn bật, không thể tắt'), findsOneWidget);

    // Hàng SOS bị khoá cứng: value == true và onChanged == null, bấm không tắt được.
    final sosTileFinder = find.ancestor(
      of: find.text('Cảnh báo khẩn cấp (SOS)'),
      matching: find.byType(SwitchListTile),
    );
    expect(sosTileFinder, findsOneWidget);
    final sosTile = t.widget<SwitchListTile>(sosTileFinder);
    expect(sosTile.value, isTrue);
    expect(sosTile.onChanged, isNull);
    await t.tap(sosTileFinder);
    await _settle(t);
    expect(t.widget<SwitchListTile>(sosTileFinder).value, isTrue);

    // Bật 1 công tắc thông báo khi chưa có quyền OS -> tự xin quyền OS.
    setup.state.updateAppSettings(
      setup.state.appSettings.copyWith(notifyTasks: false),
    );
    await _settle(t);
    await t.scrollUntilVisible(
      find.text('Nhắc việc nhà và giao việc'),
      250,
      scrollable: scrollable,
    );
    expect(setup.pushAdapter.requestPermissionCalls, 0);
    await t.tap(find.text('Nhắc việc nhà và giao việc'));
    await _settle(t);
    expect(setup.state.appSettings.notifyTasks, isTrue);
    expect(setup.pushAdapter.requestPermissionCalls, 1);
  });

  testWidgets(
      'bật/tắt công tắc thông báo tự đồng bộ lại DeviceNotificationPrefs lên users/{uid}/devices/{deviceId}',
      (t) async {
    await t.binding.setSurfaceSize(const Size(600, 1400));
    addTearDown(() => t.binding.setSurfaceSize(null));

    final setup = await _setupCloudDevice(t, initialPermission: true);
    final uid = setup.user.uid;
    final deviceId = setup.cloud.sync.deviceId;
    final check = MemoryRemoteStore.client(setup.backend, 'check');

    await t.pumpWidget(
      FamilyHubApp(initialState: setup.state, cloud: setup.cloud),
    );
    await _settle(t);

    final initialDoc =
        await _await(t, check.getDoc('users/$uid/devices', deviceId));
    expect(initialDoc?['notifyMessages'], isTrue);
    expect(initialDoc?['notifyTasks'], isTrue);
    expect(initialDoc?['notifyInvitations'], isTrue);
    expect(initialDoc?['notifyMemberJoined'], isTrue);
    expect(initialDoc?['quietHoursEnabled'], isTrue);

    // Đổi trực tiếp qua state.updateAppSettings(...) -> listener / callback tự đồng bộ server.
    setup.state.updateAppSettings(
      setup.state.appSettings.copyWith(
        notifyTasks: false,
        notifyInvitations: false,
        notifyMemberJoined: false,
        quietHoursEnabled: false,
        showDmPreviewOnLockScreen: true,
      ),
    );
    await _settle(t);

    final updatedDoc =
        await _await(t, check.getDoc('users/$uid/devices', deviceId));
    expect(updatedDoc?['notifyTasks'], isFalse);
    expect(updatedDoc?['notifyInvitations'], isFalse);
    expect(updatedDoc?['notifyMemberJoined'], isFalse);
    expect(updatedDoc?['quietHoursEnabled'], isFalse);
    expect(updatedDoc?['showDmPreviewOnLockScreen'], isTrue);
  });

  testWidgets(
      'chế độ Người cao tuổi textScale 1.6 ở màn Cài đặt thông báo không tràn/xuống dòng',
      (t) async {
    const phoneSize = Size(390, 844);
    await t.binding.setSurfaceSize(phoneSize);
    addTearDown(() => t.binding.setSurfaceSize(null));

    final state = FamilyHubState(storage: MemoryKeyValueStore());
    state.completeOnboardingCreateNew(
      fullName: 'Ông Nguyễn Văn An',
      familyName: 'Nhà An',
    );
    state.toggleSeniorMode(true);
    state.updateAppSettings(state.appSettings.copyWith(textScale: 1.6));
    addTearDown(state.dispose);

    await t.pumpWidget(
      FamilyHubScope(
        state: state,
        child: MaterialApp(
          theme: AppTheme.seniorTheme,
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            return MediaQuery(
              data: mq.copyWith(textScaler: const TextScaler.linear(1.6)),
              child: child!,
            );
          },
          home: const SettingsScreen(initialTab: 0),
        ),
      ),
    );
    await _settle(t);
    expect(t.takeException(), isNull);

    final scrollable = find.byType(Scrollable).first;
    final labels = [
      'Cảnh báo khẩn cấp (SOS)',
      'Luôn bật, không thể tắt',
      'Nhắc uống thuốc đúng giờ',
      'Nhắc ngày giỗ & ngày lễ Âm lịch',
      'Nhắc hạn hóa đơn, trả góp & đăng kiểm xe',
      'Nhắc hỏi thăm người thân',
      'Tin nhắn gia đình và dòng họ',
      'Nhắc việc nhà và giao việc',
      'Lời mời và sự kiện',
      'Thành viên mới vào nhà hoặc họ',
      'Hiện nội dung tin nhắn riêng ở màn hình khoá',
      'Giờ yên lặng ban đêm',
      'Gom các nhắc thành một bản tin',
      'Gửi thử thông báo',
    ];

    for (final label in labels) {
      await t.scrollUntilVisible(
        find.text(label),
        220,
        scrollable: scrollable,
      );
      await _settle(t);
      expect(t.takeException(), isNull, reason: 'Tràn giao diện ở "$label"');
      _expectSingleLineText(t, label);
    }

    // Kiểm tra thêm phần chọn giờ bản tin sáng (khi dailyDigestEnabled == true) không tràn ở 390x844 textScale 1.6.
    await t.scrollUntilVisible(
      find.text('Khung giờ nhận bản tin sáng'),
      220,
      scrollable: scrollable,
    );
    await _settle(t);
    expect(find.text('06:30'), findsOneWidget);
    expect(find.text('07:30'), findsOneWidget);
    expect(find.text('08:30'), findsOneWidget);
    expect(t.takeException(), isNull);

    // Kiểm tra thêm mọi Text hiện tại không chứa emoji.
    for (final textWidget in t.widgetList<Text>(find.byType(Text))) {
      final data = textWidget.data;
      if (data != null) {
        expect(_emojiRegex.hasMatch(data), isFalse, reason: 'Có emoji: $data');
      }
    }
  });

  testWidgets(
      'cold-start từ thông báo cục bộ (nhắc hạn Két) và non-SOS getInitialMessage tắt IntroSplash ngay để không che màn đích',
      (t) async {
    await t.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => t.binding.setSurfaceSize(null));

    // 1. Cold-start từ non-SOS getInitialMessage (dm) với showIntro: true (và đồng thời có pendingLaunchPayload) -> mở dm 1 lần, tắt IntroSplash ngay.
    final setup = await _setupCloudDevice(t);
    setup.alarms.pendingLaunchPayload =
        '{"type":"vault","space":"personal","targetId":"v_ignored","familyId":"","clanId":"","alertId":""}';
    setup.state.addSpaceMember(
      AppSpace.family,
      const SpaceMember(
        id: 'm_vo',
        personId: 'p_vo',
        name: 'Trần Thị Mai',
        relation: 'Vợ',
        role: 'Thành viên',
        phone: '0988222333',
      ),
    );
    final dmKey = setup.state.directKeyWith('p_vo');
    setup.pushAdapter.initialMessage = {
      'type': 'dm',
      'space': 'family',
      'targetId': dmKey,
      'familyId': setup.state.cloudFamilyId!,
    };

    await t.pumpWidget(
      FamilyHubApp(
        initialState: setup.state,
        cloud: setup.cloud,
        showIntro: true,
      ),
    );
    await t.pump();
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 250));

    expect(find.byType(IntroSplash), findsNothing);
    expect(find.byType(ConversationScreen), findsOneWidget);
    expect(find.byType(VaultScreen), findsNothing);
    await t.pumpAndSettle();

    // 2. Cold-start từ thông báo cục bộ nhắc hạn Két (không có cloud) với showIntro: true -> mở VaultScreen và tắt IntroSplash.
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();

    final localAlarms = MockLocalAlarmService(
      pendingLaunchPayload:
          '{"type":"vault","space":"personal","targetId":"v_hc_1","familyId":"","clanId":"","alertId":""}',
    );
    final localState = FamilyHubState(
      storage: MemoryKeyValueStore(),
      alarmService: localAlarms,
    );
    localState.completeOnboardingCreateNew(
      fullName: 'Nguyễn An',
      familyName: 'Nhà An',
    );
    addTearDown(localState.dispose);

    await t.pumpWidget(
      FamilyHubApp(
        key: const ValueKey('local_cold_start_app'),
        initialState: localState,
        showIntro: true,
      ),
    );
    await t.pump();
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 250));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));

    expect(find.byType(IntroSplash), findsNothing);
    expect(localState.currentTabIndex, 2);
    expect(localState.activeSpace, AppSpace.personal);
    expect(find.byType(VaultScreen), findsOneWidget);
    await t.pumpAndSettle();
  });

  testWidgets(
      'chế độ Người cao tuổi (isSeniorMode == true) bấm deep link task, anniversary, vault, vehicle vẫn mở đúng màn qua Navigator',
      (t) async {
    await t.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => t.binding.setSurfaceSize(null));

    final setup = await _setupCloudDevice(t);
    final state = setup.state;
    final cloud = setup.cloud;
    state.toggleSeniorMode(true);
    state.addVehicle(
      const VehicleRecord(
        id: 'veh_senior_1',
        name: 'Honda Lead',
        plate: '29B1-555.66',
        driver: 'Bà Nội',
        odometerKm: 12000,
        inspectionDue: '20/12/2026',
        insuranceDue: '20/12/2026',
        spaceOwner: AppSpace.family,
      ),
    );

    await t.pumpWidget(FamilyHubApp(initialState: state, cloud: cloud));
    await _settle(t);
    expect(find.text('CHẾ ĐỘ NGƯỜI CAO TUỔI'), findsOneWidget);

    // 1. task -> đẩy TasksModuleView lên Navigator.
    setup.pushAdapter.emitMessageOpenedApp({
      'type': 'task',
      'space': 'family',
      'targetId': 't1',
      'familyId': state.cloudFamilyId!,
    });
    await _settle(t);
    expect(find.byType(TasksModuleView), findsOneWidget);
    await t.tapBack();
    await _settle(t);

    // 2. anniversary -> đẩy CalendarScreen lên Navigator.
    setup.pushAdapter.emitMessageOpenedApp({
      'type': 'anniversary',
      'space': 'clan',
      'targetId': 'p_ong',
      'clanId': state.cloudClanId!,
      'focusDate': '2026-10-15',
    });
    await _settle(t);
    expect(find.byType(CalendarScreen), findsOneWidget);
    await t.tapBack();
    await _settle(t);

    // 3. vault -> đẩy VaultScreen lên Navigator.
    setup.alarms.simulateNotificationTap(
      '{"type":"vault","space":"personal","targetId":"v_1","familyId":"","clanId":"","alertId":""}',
    );
    await _settle(t);
    expect(find.byType(VaultScreen), findsOneWidget);
    await t.tapBack();
    await _settle(t);

    // 4a. vehicle (không có id sẵn) -> đẩy VehiclesView lên Navigator.
    setup.pushAdapter.emitMessageOpenedApp({
      'type': 'vehicle',
      'space': 'family',
      'targetId': 'veh_unknown',
      'familyId': state.cloudFamilyId!,
    });
    await _settle(t);
    expect(find.byType(VehiclesView), findsOneWidget);
    await t.tapBack();
    await _settle(t);

    // 4b. vehicle (có id sẵn) -> đẩy VehicleDetailScreen.
    setup.pushAdapter.emitMessageOpenedApp({
      'type': 'vehicle',
      'space': 'family',
      'targetId': 'veh_senior_1',
      'familyId': state.cloudFamilyId!,
    });
    await _settle(t);
    expect(find.byType(VehicleDetailScreen), findsOneWidget);
    expect(find.text('Honda Lead'), findsOneWidget);
    await t.tapBack();
    await _settle(t);

    expect(t.takeException(), isNull);
  });

  testWidgets(
      'thông báo gộp việc trong ngày (type today) đóng màn đang mở và về tab Hôm nay',
      (t) async {
    await t.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => t.binding.setSurfaceSize(null));

    final setup = await _setupCloudDevice(t);
    final state = setup.state;
    await t.pumpWidget(FamilyHubApp(initialState: state, cloud: setup.cloud));
    await _settle(t);

    state.setTabIndex(2);
    setup.pushAdapter.emitMessageOpenedApp({
      'type': 'vehicle',
      'space': 'family',
      'targetId': 'veh_unknown',
      'familyId': state.cloudFamilyId!,
    });
    await _settle(t);
    expect(find.byType(VehiclesView), findsOneWidget);

    setup.pushAdapter.emitMessageOpenedApp({
      'type': 'today',
      'space': 'family',
      'targetId': '',
      'familyId': '',
      'clanId': '',
      'alertId': '',
    });
    await _settle(t);
    expect(find.byType(VehiclesView), findsNothing);
    expect(state.currentTabIndex, 0);
    expect(t.takeException(), isNull);
  });
}
