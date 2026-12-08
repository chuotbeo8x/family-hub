import 'package:family_hub/admin/admin_api.dart';
import 'package:family_hub/admin/admin_app.dart';
import 'package:family_hub/core/auth/auth_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Máy chủ giả: trả dữ liệu cố định, ghi lại lệnh đã gọi.
class FakeAdminApi implements AdminApi {
  FakeAdminApi({this.admin = true});
  bool admin;
  bool qrOnly = true;
  bool minhDisabled = false;
  String plan = 'free';
  final List<String> calls = [];
  final List<Map<String, dynamic>> args = [];

  @override
  Future<Map<String, dynamic>> run(String action,
      [Map<String, dynamic> a = const {}]) async {
    calls.add(action);
    args.add(a);
    if (action == 'whoAmI') return {'isAdmin': admin};
    if (!admin) throw const AdminFailure('Không có quyền.');
    switch (action) {
      case 'overview':
        return {
          'users': 12,
          'activeUsers7d': 5,
          'disabledUsers': 1,
          'families': 3,
          'clans': 1,
          'qrLoginOnly': qrOnly,
        };
      case 'setConfig':
        qrOnly = a['qrLoginOnly'] as bool;
        return {'ok': true};
      case 'searchUsers':
        return {
          'users': [
            {
              'uid': 'minh',
              'email': 'minh@example.com',
              'name': 'Minh',
              'disabled': minhDisabled,
              'lastActiveAt': '2026-12-07T10:00:00Z',
            }
          ],
          'total': 1,
        };
      case 'getUser':
        return {
          'user': {
            'uid': 'minh',
            'email': 'minh@example.com',
            'name': 'Minh',
            'providers': ['google.com', 'password'],
            'disabled': minhDisabled,
            'createdAt': '2026-01-01T00:00:00Z',
            'lastActiveAt': '2026-12-07T10:00:00Z',
          },
          'family': {'id': 'F1', 'name': 'Nhà Lan', 'level': 'member'},
          'clan': null,
          'sysAdmin': false,
        };
      case 'setUserDisabled':
        minhDisabled = a['disabled'] as bool;
        return {'ok': true};
      case 'listSpaces':
        return {
          'spaces': [
            {
              'id': 'F1',
              'name': 'Nhà Lan',
              'memberCount': 2,
              'admins': [
                {'uid': 'lan', 'name': 'Lan', 'level': 'admin'}
              ],
              'plan': plan,
              'planUntil': '',
            }
          ]
        };
      case 'getSpace':
        return {
          'id': 'F1',
          'name': 'Nhà Lan',
          'plan': plan,
          'planUntil': '',
          'members': [
            {'uid': 'lan', 'name': 'Lan', 'level': 'admin'},
            {'uid': 'minh', 'name': 'Minh', 'level': 'member'},
          ],
        };
      case 'setSpaceAdmin':
      case 'revokeSessions':
        return {'ok': true};
      case 'setSpacePlan':
        plan = a['plan'] as String;
        return {'ok': true};
      case 'auditLog':
        return {
          'entries': [
            {
              'action': 'setConfig',
              'target': 'appConfig/web',
              'detail': {'qrLoginOnly': false},
              'atMs': 0,
            }
          ]
        };
    }
    throw AdminFailure('Lệnh lạ $action');
  }
}

Future<FakeAuthService> _signedIn() async {
  final auth = FakeAuthService(fakeGoogleEmail: 'boss@example.com');
  await auth.signInWithGoogle();
  return auth;
}

Future<void> _pump(WidgetTester t, AuthService auth, AdminApi api) async {
  t.view.physicalSize = const Size(1280, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(AdminApp(auth: auth, api: api));
  await _settle(t);
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 3; i++) {
    await t.pump();
    await t.pumpAndSettle();
  }
}

void main() {
  testWidgets('chưa đăng nhập: chỉ có nút Google', (t) async {
    final api = FakeAdminApi();
    await _pump(t, FakeAuthService(), api);
    expect(find.text('Đăng nhập bằng Google'), findsOneWidget);
    expect(api.calls, isEmpty);
    await t.tap(find.text('Đăng nhập bằng Google'));
    await _settle(t);
    expect(api.calls.first, 'whoAmI');
    expect(find.text('Tổng quan'), findsWidgets);
  });

  testWidgets('tài khoản không phải quản trị hệ thống: bị chặn', (t) async {
    final api = FakeAdminApi(admin: false);
    await _pump(t, await _signedIn(), api);
    expect(find.textContaining('không có quyền'), findsOneWidget);
    expect(find.text('Tổng quan'), findsNothing);
    expect(api.calls, ['whoAmI']);
  });

  testWidgets('tổng quan: số liệu và công tắc QR', (t) async {
    final api = FakeAdminApi();
    await _pump(t, await _signedIn(), api);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('Hoạt động 7 ngày'), findsOneWidget);
    final sw = find.byKey(const ValueKey('admin_qr_switch'));
    expect(t.widget<SwitchListTile>(sw).value, isTrue);
    await t.tap(sw);
    await _settle(t);
    expect(api.qrOnly, isFalse);
    expect(t.widget<SwitchListTile>(sw).value, isFalse);
  });

  testWidgets('tài khoản: tìm, xem, khoá có hỏi lại', (t) async {
    final api = FakeAdminApi();
    await _pump(t, await _signedIn(), api);
    await t.tap(find.text('Tài khoản').first);
    await _settle(t);
    await t.tap(find.text('Minh'));
    await _settle(t);
    expect(find.text('Google, Email'), findsOneWidget);
    expect(find.text('Nhà Lan · Thành viên'), findsOneWidget);

    await t.tap(find.text('Khoá tài khoản'));
    await _settle(t);
    expect(find.text('Khoá tài khoản này?'), findsOneWidget);
    await t.tap(find.text('Khoá'));
    await _settle(t);
    expect(api.minhDisabled, isTrue);
    expect(find.text('Mở khoá'), findsOneWidget);
  });

  testWidgets('nhà: đổi gói và trao quyền quản trị', (t) async {
    final api = FakeAdminApi();
    await _pump(t, await _signedIn(), api);
    await t.tap(find.text('Nhà').first);
    await _settle(t);
    expect(find.textContaining('Gói: Miễn phí'), findsOneWidget);
    await t.tap(find.text('Nhà Lan'));
    await _settle(t);

    await t.tap(find.text('Đổi gói'));
    await _settle(t);
    await t.tap(find.text('Mở rộng'));
    await _settle(t);
    await t.tap(find.text('Lưu'));
    await _settle(t);
    expect(api.plan, 'plus');
    expect(find.text('Mở rộng'), findsOneWidget);

    await t.tap(find.byTooltip('Thêm'));
    await _settle(t);
    await t.tap(find.text('Trao quyền quản trị'));
    await _settle(t);
    await t.tap(find.text('Trao quyền'));
    await _settle(t);
    final i = api.calls.lastIndexOf('setSpaceAdmin');
    expect(api.args[i], {'kind': 'families', 'id': 'F1', 'uid': 'minh'});
  });

  testWidgets('nhật ký', (t) async {
    final api = FakeAdminApi();
    await _pump(t, await _signedIn(), api);
    await t.tap(find.text('Nhật ký'));
    await _settle(t);
    expect(find.text('Đổi cấu hình'), findsOneWidget);
  });
}
