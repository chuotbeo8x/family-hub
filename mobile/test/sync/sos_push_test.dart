import 'dart:async';

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/cloud/sos_alert_service.dart';
import 'package:family_hub/core/l10n/app_locale.dart';
import 'package:family_hub/core/notifications/push_token_service.dart';
import 'package:family_hub/core/services/sos_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/features/senior/presentation/incoming_sos_alert_screen.dart';
import 'package:family_hub/features/senior/presentation/sos_screen.dart';
import 'package:family_hub/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _emojiRegex = RegExp(
  r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]',
  unicode: true,
);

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

Future<({CloudServices cloud, FamilyHubState state})> _makeCloudBoundState(
  WidgetTester t, {
  required MemoryBackend backend,
  String fullName = 'Bà Hoa',
  String homeAddress = 'Số 12 ngõ 5 Đông Sơn',
  List<SosContact> contacts = const [
    SosContact(name: 'Anh Hùng', phone: '0987654321'),
  ],
}) async {
  final appStore = MemoryKeyValueStore();
  final syncStore = MemoryKeyValueStore();
  final auth = FakeAuthService(
    fakeGoogleEmail: 'hoa@example.com',
    fakeGoogleName: fullName,
  );
  final pushAdapter = MemoryPushMessagingAdapter(initialPermission: false);
  final state = FamilyHubState(storage: appStore);

  final cloud = await _await(
    t,
    buildCloudServicesWith(
      state: state,
      appStore: appStore,
      syncStore: syncStore,
      auth: auth,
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

  final user = await _await(t, auth.signInWithGoogle());
  state.completeOnboardingCreateNew(
    fullName: fullName,
    familyName: 'Nhà Hoa',
  );
  state.updateUserProfile(
    state.userProfile.copyWith(
      nickname: fullName,
      homeAddress: homeAddress,
      sosContacts: contacts,
    ),
  );
  await _await(t, cloud.family.createFamily(user));
  return (cloud: cloud, state: state);
}

void main() {
  setUp(() {
    SosService.debugBatteryOverride = 18;
  });

  tearDown(() {
    SosService.debugCallOverride = null;
    SosService.debugBatteryOverride = null;
  });

  testWidgets(
    'SosScreen gửi bản ghi vào families/{fid}/sosAlerts khi bấm Báo khẩn cho cả nhà (không tự gọi)',
    (t) async {
      final calls = <String>[];
      SosService.debugCallOverride = (phone) async {
        calls.add(phone);
        return SosCallResult.dialer;
      };

      final backend = MemoryBackend();
      final setup = await _makeCloudBoundState(t, backend: backend);
      final cloud = setup.cloud;
      final state = setup.state;
      final fid = state.cloudFamilyId!;
      final reader = MemoryRemoteStore.client(backend, 'reader');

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
                    child: TextButton(
                      onPressed: () => SosScreen.open(ctx),
                      child: const Text('open'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await t.tap(find.text('open'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));

      // Mở màn hình không tự gửi SOS hay tự gọi.
      expect(calls, isEmpty);
      expect(
        await _await(t, reader.fetchAll('families/$fid/sosAlerts')),
        isEmpty,
      );

      // Bấm "Báo khẩn cho cả nhà" -> gửi bản ghi sosAlerts lên server, vẫn không tự gọi.
      await t.tap(find.byKey(const ValueKey('sos-send-alert')));
      await _settle(t);

      expect(calls, isEmpty);
      expect(find.text('Đã báo khẩn cho cả nhà'), findsOneWidget);
      final docs = await _await(t, reader.fetchAll('families/$fid/sosAlerts'));
      expect(docs, hasLength(1));
      final alert = docs.values.single;
      expect(alert['familyId'], fid);
      expect(alert['senderUid'], cloud.auth.currentUser?.uid);
      expect(alert['senderName'], 'Bà Hoa');
      expect(alert['isTest'], isFalse);
      expect(alert['batteryPercent'], 18);
      expect(alert['homeAddress'], 'Số 12 ngõ 5 Đông Sơn');
      expect(alert['calledName'], 'Anh Hùng');
      expect(alert['calledPhone'], '0987654321');
      expect((alert['atIso'] as String?)?.isNotEmpty, isTrue);

      await t.ensureVisible(find.text('Xong', skipOffstage: false));
      await t.pumpAndSettle();
      await t.tap(find.text('Xong'));
      await _settle(t);
    },
  );

  testWidgets(
    'mất mạng: màn SOS KHÔNG báo "Đã báo khẩn" khi bản ghi còn chờ; có mạng lại mới báo',
    (t) async {
      SosService.debugCallOverride = (phone) async => SosCallResult.dialer;
      final backend = MemoryBackend();
      final setup = await _makeCloudBoundState(t, backend: backend);
      final cloud = setup.cloud;
      final state = setup.state;
      final fid = state.cloudFamilyId!;
      final reader = MemoryRemoteStore.client(backend, 'reader');

      final sosRemote = MemoryRemoteStore.client(backend, 'sos_dev')
        ..offline = true;
      final offlineCloud = CloudServices(
        auth: cloud.auth,
        family: cloud.family,
        sync: cloud.sync,
        clan: cloud.clan,
        clanSync: cloud.clanSync,
        push: cloud.push,
        sosAlerts: SosAlertService(
          remote: sosRemote,
          state: state,
          deviceId: 'sos_dev',
          auth: cloud.auth,
        ),
      );

      await t.pumpWidget(
        CloudScope(
          services: offlineCloud,
          child: FamilyHubScope(
            state: state,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: Builder(
                builder: (ctx) => Scaffold(
                  body: Center(
                    child: TextButton(
                      onPressed: () => SosScreen.open(ctx),
                      child: const Text('open'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('open'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));

      await t.tap(find.byKey(const ValueKey('sos-send-alert')));
      await _settle(t);

      expect(find.text(appL10n.sosAlertSentButton), findsNothing);
      expect(find.text(appL10n.sosAlertQueuedButton), findsOneWidget);
      expect(find.text(appL10n.sosAlertQueuedNote), findsOneWidget);
      expect(sosRemote.queuedWriteCount, 1);
      expect(
        await _await(t, reader.fetchAll('families/$fid/sosAlerts')),
        isEmpty,
      );

      // Bấm lại khi đang chờ mạng không tạo thêm bản ghi.
      await t.tap(find.byKey(const ValueKey('sos-send-alert')));
      await _settle(t);
      expect(sosRemote.queuedWriteCount, 1);

      // Có mạng lại: bản ghi tới server, màn hình mới báo đã gửi.
      sosRemote.offline = false;
      await _settle(t);
      expect(find.text(appL10n.sosAlertSentButton), findsOneWidget);
      expect(find.text(appL10n.sosAlertDeliveredLateNote), findsOneWidget);
      expect(
        await _await(t, reader.fetchAll('families/$fid/sosAlerts')),
        hasLength(1),
      );

      await t.ensureVisible(find.text('Xong', skipOffstage: false));
      await t.pumpAndSettle();
      await t.tap(find.text('Xong'));
      await _settle(t);
    },
  );

  testWidgets(
    'SosAlertService: online thì sent, mất mạng thì queued, server từ chối thì delivered false',
    (t) async {
      final backend = MemoryBackend();
      final setup = await _makeCloudBoundState(t, backend: backend);
      final state = setup.state;
      final fid = state.cloudFamilyId!;
      final reader = MemoryRemoteStore.client(backend, 'reader');

      final remote = MemoryRemoteStore.client(backend, 'svc_dev');
      final service = SosAlertService(
        remote: remote,
        state: state,
        deviceId: 'svc_dev',
        auth: setup.cloud.auth,
      );

      final sent = await _await(t, service.sendSosAlert(batteryPercent: 40));
      expect(sent!.status, SosSendStatus.sent);
      expect(sent.delivered, isNull);

      remote.offline = true;
      final queued = await _await(t, service.sendSosAlert(batteryPercent: 40));
      expect(queued!.status, SosSendStatus.queued);
      remote.rejectQueued(const RemotePermissionException('từ chối'));
      expect(await _await(t, queued.delivered!), isFalse);

      final docs = await _await(t, reader.fetchAll('families/$fid/sosAlerts'));
      expect(docs.keys, [sent.alert.id]);
    },
  );

  testWidgets(
    'thử SOS (isTest: true) và Dùng thử (isExploreMode: true) KHÔNG ghi sosAlerts lên server',
    (t) async {
      final calls = <String>[];
      SosService.debugCallOverride = (phone) async {
        calls.add(phone);
        return SosCallResult.dialer;
      };

      final backend = MemoryBackend();
      final setup = await _makeCloudBoundState(t, backend: backend);
      final cloud = setup.cloud;
      final state = setup.state;
      final fid = state.cloudFamilyId!;
      final reader = MemoryRemoteStore.client(backend, 'reader');

      // 1. Thử SOS (isTest: true) trên tài khoản đã gắn nhà trên cloud.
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
                    child: TextButton(
                      onPressed: () => SosScreen.open(ctx, isTest: true),
                      child: const Text('open_test'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await t.tap(find.text('open_test'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await t.tap(find.byKey(const ValueKey('sos-send-alert')));
      await _settle(t);

      expect(calls, isEmpty);
      expect(
        await _await(t, reader.fetchAll('families/$fid/sosAlerts')),
        isEmpty,
      );

      await t.ensureVisible(find.text('Xong', skipOffstage: false));
      await t.pumpAndSettle();
      await t.tap(find.text('Xong'));
      await _settle(t);

      // 2. Chế độ Dùng thử (isExploreMode: true): không ghi sosAlerts lên server.
      final exploreStore = MemoryKeyValueStore();
      final exploreState = FamilyHubState(storage: exploreStore);
      exploreState.enterExploreMode();
      addTearDown(exploreState.dispose);

      final exploreRemote = MemoryRemoteStore.client(backend, 'explore_dev');
      final exploreSos = SosAlertService(
        remote: exploreRemote,
        state: exploreState,
        deviceId: 'explore_dev',
      );
      final res = await _await(
        t,
        exploreSos.sendSosAlert(
          batteryPercent: 50,
          calledName: 'Anh Hùng',
          calledPhone: '0987654321',
        ),
      );
      expect(res, isNull);
      expect(
        await _await(t, reader.fetchAll('families/$fid/sosAlerts')),
        isEmpty,
      );
    },
  );

  test(
    'SosAlertService.fetchAlert đọc đúng IncomingSosAlert từ families/{fid}/sosAlerts/{alertId} và xử lý null an toàn khi mất mạng',
    () async {
      final backend = MemoryBackend();
      final writer = MemoryRemoteStore.client(backend, 'senior_dev');
      final reader = MemoryRemoteStore.client(backend, 'child_dev');
      final state = FamilyHubState(storage: MemoryKeyValueStore());
      addTearDown(state.dispose);

      await writer.apply(
        [
          UpsertOp(
            'families/F1/sosAlerts',
            'alert_1',
            {
              'id': 'alert_1',
              'familyId': 'F1',
              'senderUid': 'u_senior',
              'senderPersonId': 'p_senior',
              'senderName': 'Bà Hoa',
              'atIso': '2026-12-06T02:10:00.000Z',
              'lat': 21.0285,
              'lng': 105.8542,
              'accuracyM': 14.5,
              'locationIsOld': false,
              'batteryPercent': 18,
              'homeAddress': 'Số 12 ngõ 5 Đông Sơn',
              'calledName': 'Anh Hùng',
              'calledPhone': '0987654321',
              'isTest': false,
            },
          ),
        ],
        deviceId: 'senior_dev',
      );

      final service = SosAlertService(
        remote: reader,
        state: state,
        deviceId: 'child_dev',
      );

      final fetched = await service.fetchAlert('F1', 'alert_1');
      expect(fetched, isNotNull);
      expect(fetched!.id, 'alert_1');
      expect(fetched.familyId, 'F1');
      expect(fetched.senderUid, 'u_senior');
      expect(fetched.senderPersonId, 'p_senior');
      expect(fetched.senderName, 'Bà Hoa');
      expect(fetched.atIso, '2026-12-06T02:10:00.000Z');
      expect(fetched.lat, 21.0285);
      expect(fetched.lng, 105.8542);
      expect(fetched.accuracyM, 14.5);
      expect(fetched.locationIsOld, isFalse);
      expect(fetched.batteryPercent, 18);
      expect(fetched.homeAddress, 'Số 12 ngõ 5 Đông Sơn');
      expect(fetched.calledName, 'Anh Hùng');
      expect(fetched.calledPhone, '0987654321');
      expect(fetched.toJson()['senderName'], 'Bà Hoa');

      expect(await service.fetchAlert('F1', 'missing_id'), isNull);

      reader.offline = true;
      expect(await service.fetchAlert('F1', 'alert_1'), isNull);
    },
  );

  testWidgets(
    'IncomingSosAlertScreen hiển thị đủ thông tin người bấm, pin, vị trí và nút gọi lại; đạt textScale 1.6',
    (t) async {
      await t.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => t.binding.setSurfaceSize(null));

      String? dialedPhone;
      IncomingSosAlert? mappedAlert;

      const alert = IncomingSosAlert(
        id: 'alert_ui_1',
        familyId: 'F1',
        senderUid: 'u_senior',
        senderPersonId: 'p_senior',
        senderName: 'Bà Hoa',
        atIso: '2026-12-06T02:10:00.000Z',
        lat: 21.0285,
        lng: 105.8542,
        accuracyM: 15,
        locationIsOld: false,
        batteryPercent: 18,
        homeAddress: 'Số 12 ngõ 5 Đông Sơn',
        calledName: 'Anh Hùng',
        calledPhone: '0987654321',
      );

      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.seniorTheme,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(390, 844),
              textScaler: TextScaler.linear(1.6),
            ),
            child: IncomingSosAlertScreen(
              alert: alert,
              onCallPressed: (phone) => dialedPhone = phone,
              onOpenMapPressed: (a) => mappedAlert = a,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();

      expect(find.textContaining('Bà Hoa'), findsAtLeastNWidgets(1));
      expect(find.textContaining('18%'), findsOneWidget);
      expect(find.textContaining('21.02850'), findsOneWidget);
      expect(find.textContaining('105.85420'), findsOneWidget);
      expect(find.textContaining('Số 12 ngõ 5 Đông Sơn'), findsOneWidget);

      // Không emoji trên toàn bộ văn bản hiển thị.
      for (final widget in t.widgetList<Text>(find.byType(Text))) {
        final content = widget.data ?? '';
        expect(_emojiRegex.hasMatch(content), isFalse, reason: content);
      }

      // Kiểm chứng các nút bấm ở chế độ Người cao tuổi giữ 1 dòng.
      for (final label in ['Gọi 0987654321', 'Mở Google Maps', 'Đóng']) {
        final finder = find.text(label);
        expect(finder, findsOneWidget, reason: 'Thiếu nút "$label"');
        final txt = t.widget<Text>(finder);
        expect(txt.maxLines, 1, reason: '"$label" maxLines');
        expect(txt.softWrap, isFalse, reason: '"$label" softWrap');
        expect(
          find.ancestor(of: finder, matching: find.byType(FittedBox)),
          findsOneWidget,
          reason: '"$label" FittedBox',
        );
      }

      await t.ensureVisible(find.text('Mở Google Maps'));
      await t.pumpAndSettle();
      await t.tap(find.text('Mở Google Maps'));
      await t.pump();
      expect(mappedAlert?.id, 'alert_ui_1');

      await t.ensureVisible(find.text('Gọi 0987654321'));
      await t.pumpAndSettle();
      await t.tap(find.text('Gọi 0987654321'));
      await t.pump();
      expect(dialedPhone, '0987654321');

      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'mở SosScreen không tự đếm ngược hay tự gọi; chỉ mở bàn phím khi người dùng bấm gọi',
    (t) async {
      final calls = <String>[];
      SosService.debugCallOverride = (phone) async {
        calls.add(phone);
        return SosCallResult.dialer;
      };

      final backend = MemoryBackend();
      final setup = await _makeCloudBoundState(t, backend: backend);
      final cloud = setup.cloud;
      final state = setup.state;
      final fid = state.cloudFamilyId!;
      final reader = MemoryRemoteStore.client(backend, 'reader');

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
                    child: TextButton(
                      onPressed: () => SosScreen.open(ctx),
                      child: const Text('open_sos'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await t.tap(find.text('open_sos'));
      await t.pump();
      await t.pump(const Duration(seconds: 6));

      expect(calls, isEmpty);
      expect(
        await _await(t, reader.fetchAll('families/$fid/sosAlerts')),
        isEmpty,
      );

      await t.tap(find.text('Gọi Anh Hùng'));
      await t.pump();
      expect(calls, ['0987654321']);

      await t.ensureVisible(find.text('Xong', skipOffstage: false));
      await t.pumpAndSettle();
      await t.tap(find.text('Xong'));
      await _settle(t);
    },
  );
}
