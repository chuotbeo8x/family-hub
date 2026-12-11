// Máy đăng nhập web (DEC-039, docs/features/may-dang-nhap-web.md).
import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_family_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/cloud/web_session_service.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/features/settings/presentation/web_devices_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _uid = 'u_lan';
const _path = 'users/$_uid/webSessions';
const _user = AuthUser(uid: _uid, email: 'lan@example.com');

Future<void> _settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

class _Harness {
  _Harness({DateTime? start}) : now = start ?? DateTime.utc(2026, 12, 11, 3) {
    backend = MemoryBackend(clock: () => now);
    server = MemoryRemoteStore.client(backend, 'server');
  }

  DateTime now;
  late final MemoryBackend backend;
  late final MemoryRemoteStore server;
  final store = MemoryKeyValueStore();

  WebSessionService service({bool isWeb = true, String device = 'd_web'}) {
    final remote = MemoryRemoteStore.client(backend, device);
    return WebSessionService(
      remote: remote,
      store: store,
      deviceId: device,
      api: MemoryWebSessionApi(remote: remote, uid: () => _uid),
      isWeb: isWeb,
      clock: () => now,
    );
  }

  Future<Map<String, Map<String, dynamic>>> rows() => server.fetchAll(_path);
}

void main() {
  group('Bản web tự gắn vào dòng của mình', () {
    test('điện thoại không ghi dòng nào', () async {
      final h = _Harness();
      final s = h.service(isWeb: false);
      await s.attach(_user, onKicked: (_) => fail('không được đẩy ra'));
      expect(await h.rows(), isEmpty);
      expect(s.currentSessionId, isNull);
    });

    test('đăng nhập bằng QR: ghi dòng "Quét mã QR" và nhớ mã dòng', () async {
      final h = _Harness();
      final s = h.service();
      s.markNextSignInMethod(WebSessionMethod.qr);
      await s.attach(_user, onKicked: (_) => fail('không được đẩy ra'));
      final rows = await h.rows();
      expect(rows.keys, [s.currentSessionId]);
      expect(rows.values.single['method'], 'qr');
      expect((await h.store.readJson('web_session'))?['id'], s.currentSessionId);
    });

    test('không đánh dấu thì đoán theo tài khoản Google', () async {
      final h = _Harness();
      final s = h.service();
      await s.attach(
        const AuthUser(uid: _uid, providers: ['google.com']),
        onKicked: (_) {},
      );
      expect((await h.rows()).values.single['method'], 'google');
    });

    test('dòng bị xoá từ điện thoại: máy web bị đẩy ra một lần', () async {
      final h = _Harness();
      final s = h.service();
      final kicks = <WebSessionKick>[];
      s.markNextSignInMethod(WebSessionMethod.email);
      await s.attach(_user, onKicked: kicks.add);
      final id = s.currentSessionId!;

      final phone = h.service(isWeb: false, device: 'd_phone');
      await phone.signOutSession(_uid, id);
      await _settle();

      expect(kicks, [WebSessionKick.remote]);
      expect(await h.store.readJson('web_session'), isNull);
      expect(s.currentSessionId, isNull);
    });

    test('mở lại khi dòng đã bị xoá lúc máy tắt: bị đẩy ra ngay', () async {
      final h = _Harness();
      final first = h.service();
      first.markNextSignInMethod(WebSessionMethod.qr);
      await first.attach(_user, onKicked: (_) {});
      final id = first.currentSessionId!;
      await first.detach();
      await h.server.apply([DeleteOp(_path, id)], deviceId: 'd_phone');

      final reopened = h.service();
      final kicks = <WebSessionKick>[];
      await reopened.attach(_user, onKicked: kicks.add);
      expect(kicks, [WebSessionKick.remote]);
      expect(await h.rows(), isEmpty);
    });

    test('mở lại sau hơn 30 ngày bỏ không: tự đăng xuất và xoá dòng', () async {
      final h = _Harness();
      final first = h.service();
      first.markNextSignInMethod(WebSessionMethod.qr);
      await first.attach(_user, onKicked: (_) {});
      await first.detach();

      h.now = h.now.add(const Duration(days: 31));
      final reopened = h.service();
      final kicks = <WebSessionKick>[];
      await reopened.attach(_user, onKicked: kicks.add);
      expect(kicks, [WebSessionKick.idle]);
      expect(await h.rows(), isEmpty);
    });

    test('mở lại trong hạn: dùng lại dòng cũ và cập nhật lần dùng', () async {
      final h = _Harness();
      final first = h.service();
      first.markNextSignInMethod(WebSessionMethod.qr);
      await first.attach(_user, onKicked: (_) {});
      final id = first.currentSessionId!;
      await first.detach();

      h.now = h.now.add(const Duration(days: 3));
      final reopened = h.service();
      await reopened.attach(_user, onKicked: (_) => fail('không được đẩy ra'));
      expect(reopened.currentSessionId, id);
      final rows = await h.rows();
      expect(rows.keys, [id]);
      expect(
        DateTime.parse(rows[id]!['_at'] as String),
        h.now,
      );
      expect(rows[id]!['method'], 'qr');
    });

    test('đăng nhập lại (có đánh dấu) thì ghi dòng mới, không kiểm dòng cũ', () async {
      final h = _Harness();
      final first = h.service();
      first.markNextSignInMethod(WebSessionMethod.qr);
      await first.attach(_user, onKicked: (_) {});
      final oldId = first.currentSessionId!;
      await first.detach();
      await h.server.apply([DeleteOp(_path, oldId)], deviceId: 'd_phone');

      final again = h.service();
      again.markNextSignInMethod(WebSessionMethod.email);
      await again.attach(_user, onKicked: (_) => fail('không được đẩy ra'));
      expect(again.currentSessionId, isNot(oldId));
      expect((await h.rows()).values.single['method'], 'email');
    });

    test('đăng xuất thường trên web: xoá dòng của mình, không báo bị đẩy ra', () async {
      final h = _Harness();
      final s = h.service();
      s.markNextSignInMethod(WebSessionMethod.qr);
      await s.attach(_user, onKicked: (_) => fail('không được đẩy ra'));
      await s.endCurrent();
      await _settle();
      expect(await h.rows(), isEmpty);
      expect(await h.store.readJson('web_session'), isNull);
    });
  });

  group('Danh sách và đăng xuất từ điện thoại', () {
    test('liệt kê mới dùng trước, bỏ dòng quá 30 ngày, cập nhật khi xoá', () async {
      final h = _Harness();
      final now = h.now;
      Future<void> seed(String id, DateTime at, String browser) async {
        h.now = at;
        await h.server.apply([
          UpsertOp(_path, id, {
            'browser': browser,
            'os': 'Windows',
            'method': 'qr',
            'createdAt': at.toIso8601String(),
          }),
        ], deviceId: 'server');
      }

      await seed('cu', now.subtract(const Duration(days: 40)), 'Edge');
      await seed('a', now.subtract(const Duration(days: 2)), 'Firefox');
      await seed('b', now.subtract(const Duration(hours: 1)), 'Chrome');
      h.now = now;

      final phone = h.service(isWeb: false, device: 'd_phone');
      final seen = <List<String>>[];
      final sub = phone
          .watchSessions(_uid)
          .listen((l) => seen.add([for (final s in l) s.id]));
      await _settle();
      expect(seen.last, ['b', 'a']);

      await phone.signOutSession(_uid, 'b');
      await _settle();
      expect(seen.last, ['a']);
      await sub.cancel();
    });

    test('đăng xuất tất cả: xoá hết dòng và trả vé đăng nhập lại', () async {
      final h = _Harness();
      final web = h.service();
      web.markNextSignInMethod(WebSessionMethod.qr);
      await web.attach(_user, onKicked: (_) {});
      final phone = h.service(isWeb: false, device: 'd_phone');
      final token = await phone.signOutAll();
      await _settle();
      expect(token, 'mem_senior_token_$_uid');
      expect(await h.rows(), isEmpty);
    });
  });

  group('Màn Máy đăng nhập web', () {
    ({CloudServices cloud, FakeAuthService auth, _Harness h}) harness(
        WidgetTester t) {
      final h = _Harness();
      final store = MemoryKeyValueStore();
      final state =
          FamilyHubState(storage: store, alarmService: MockLocalAlarmService());
      final auth = FakeAuthService();
      final remote = MemoryRemoteStore.client(h.backend, 'd_phone');
      final sync = SyncEngine(
          state: state, remote: remote, local: store, deviceId: 'd_phone');
      final family = CloudFamilyService(remote: remote, state: state, sync: sync);
      final cloud = CloudServices(
        auth: auth,
        family: family,
        sync: sync,
        webSessions: h.service(isWeb: false, device: 'd_phone'),
      );
      addTearDown(() {
        sync.stop();
        state.dispose();
      });
      return (cloud: cloud, auth: auth, h: h);
    }

    Future<void> pump(WidgetTester t, CloudServices cloud, DateTime now) async {
      await t.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        home: WebDevicesScreen(cloud: cloud, uid: _uid, clock: () => now),
      ));
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
    }

    testWidgets('chưa có máy nào: báo trống', (t) async {
      final x = harness(t);
      await pump(t, x.cloud, x.h.now);
      expect(find.text('Chưa có máy web nào đăng nhập tài khoản này.'),
          findsOneWidget);
      expect(find.text('Máy đang tắt sẽ thoát khi mở lại.'), findsOneWidget);
    });

    testWidgets('hiện dòng máy và đăng xuất được sau khi hỏi lại', (t) async {
      final x = harness(t);
      final at = DateTime(2026, 12, 5, 21, 10);
      x.h.now = at.toUtc();
      await x.h.server.apply([
        UpsertOp(_path, 's1', {
          'browser': 'Chrome',
          'os': 'Windows',
          'method': 'qr',
          'createdAt': at.toUtc().toIso8601String(),
        }),
      ], deviceId: 'server');
      await pump(t, x.cloud, at.add(const Duration(days: 1)));

      expect(find.text('Chrome trên Windows'), findsOneWidget);
      expect(
        find.text('Quét mã QR · Đăng nhập 05/12 · Dùng gần nhất hôm qua 21:10'),
        findsOneWidget,
      );

      await t.tap(find.text('Đăng xuất').first);
      await t.pumpAndSettle();
      expect(find.text('Đăng xuất Chrome trên Windows?'), findsOneWidget);
      await t.tap(find.text('Đăng xuất').last);
      await t.pumpAndSettle();

      expect(find.text('Chrome trên Windows'), findsNothing);
      expect(await x.h.rows(), isEmpty);
    });

    testWidgets('đăng xuất tất cả: điện thoại đăng nhập lại ngay', (t) async {
      final x = harness(t);
      await x.auth.signInWithCustomToken('mem_senior_token_$_uid');
      await x.h.server.apply([
        UpsertOp(_path, 's1', {
          'browser': '',
          'os': '',
          'method': 'google',
          'createdAt': x.h.now.toIso8601String(),
        }),
      ], deviceId: 'server');
      await pump(t, x.cloud, x.h.now);
      expect(find.text('Trình duyệt'), findsOneWidget);

      await t.tap(find.byKey(const ValueKey('web-sessions-sign-out-all')));
      await t.pumpAndSettle();
      expect(find.text('Những máy này phải đăng nhập lại.'), findsOneWidget);
      await t.tap(find.text('Đăng xuất tất cả'));
      await t.pumpAndSettle();

      expect(await x.h.rows(), isEmpty);
      expect(x.auth.currentUser?.uid, _uid);
      expect(find.text('Đã đăng xuất tất cả máy web.'), findsOneWidget);
    });
  });
}
