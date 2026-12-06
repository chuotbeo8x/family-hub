import 'dart:async';

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/cloud/sos_alert_service.dart';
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
    'SosScreen._callFirst gửi ngay bản ghi vào families/{fid}/sosAlerts trước khi đóng màn hình',
    (t) async {
      final callCompleter = Completer<SosCallResult>();
      final calls = <String>[];
      SosService.debugCallOverride = (phone) {
        calls.add(phone);
        return callCompleter.future;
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

      // Trước khi hết đếm ngược, chưa được gửi SOS lên server.
      expect(
        await _await(t, reader.fetchAll('families/$fid/sosAlerts')),
        isEmpty,
      );

      // Bấm "Gọi ngay" -> gửi ngay bản ghi sosAlerts khi cuộc gọi còn chưa xong.
      await t.tap(find.text('Gọi ngay'));
      await t.pump();
      await t.runAsync(() => Future<void>.delayed(Duration.zero));

      expect(calls, ['0987654321']);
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

      callCompleter.complete(SosCallResult.called);
      await _settle(t);

      await t.ensureVisible(find.text('Xong', skipOffstage: false));
      await t.pumpAndSettle();
      await t.tap(find.text('Xong'));
      await _settle(t);
    },
  );

  testWidgets(
    'thử SOS (isTest: true) và Dùng thử (isExploreMode: true) KHÔNG ghi sosAlerts lên server',
    (t) async {
      final calls = <String>[];
      SosService.debugCallOverride = (phone) async {
        calls.add(phone);
        return SosCallResult.called;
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
      await t.tap(find.text('Gọi ngay'));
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
    'hết 5 giây đếm ngược SOS tự gọi _callFirst() và gửi sosAlerts lên server',
    (t) async {
      final calls = <String>[];
      SosService.debugCallOverride = (phone) async {
        calls.add(phone);
        return SosCallResult.called;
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
                      child: const Text('open_countdown'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await t.tap(find.text('open_countdown'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('5'), findsOneWidget);

      // Trước khi hết 5 giây: chưa gọi và chưa ghi sosAlerts.
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(seconds: 1));
      }
      expect(find.text('1'), findsOneWidget);
      expect(calls, isEmpty);
      expect(
        await _await(t, reader.fetchAll('families/$fid/sosAlerts')),
        isEmpty,
      );

      // Giây thứ 5 -> tự gọi _callFirst() và đẩy bản ghi sosAlerts.
      await t.pump(const Duration(seconds: 1));
      await t.pump();
      await t.runAsync(() => Future<void>.delayed(Duration.zero));

      expect(calls, ['0987654321']);
      expect(find.text('Đã gọi Anh Hùng'), findsOneWidget);
      final docs = await _await(t, reader.fetchAll('families/$fid/sosAlerts'));
      expect(docs, hasLength(1));
      final alert = docs.values.single;
      expect(alert['familyId'], fid);
      expect(alert['senderName'], 'Bà Hoa');
      expect(alert['calledPhone'], '0987654321');
      expect(alert['isTest'], isFalse);

      await t.ensureVisible(find.text('Xong', skipOffstage: false));
      await t.pumpAndSettle();
      await t.tap(find.text('Xong'));
      await _settle(t);
    },
  );
}
