import 'package:family_hub/admin/admin_api.dart';
import 'package:family_hub/admin/admin_app.dart';
import 'package:family_hub/core/auth/auth_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Máy chủ giả: trả dữ liệu cố định, ghi lại lệnh đã gọi.
class FakeAdminApi implements AdminApi {
  FakeAdminApi({this.admin = true});
  bool admin;
  bool qrOnly = true;
  bool minhDisabled = false;
  String plan = 'free';
  Map<String, dynamic>? savedLimits;
  Map<String, dynamic> minBuild = {'android': 3, 'web': 0};
  final List<String> calls = [];
  final List<Map<String, dynamic>> args = [];

  Map<String, dynamic> get _minh => {
        'uid': 'minh',
        'email': 'minh@example.com',
        'name': 'Minh',
        'disabled': minhDisabled,
        'lastActiveAt': '2026-12-07T10:00:00Z',
        'familyId': 'F1',
        'familyName': 'Nhà Lan',
        'clanId': '',
        'clanName': '',
      };

  Map<String, dynamic> get _f1 => {
        'kind': 'families',
        'id': 'F1',
        'name': 'Nhà Lan',
        'memberCount': 2,
        'adminCount': 1,
        'plan': plan,
        'planUntil': '',
      };

  static const _c1 = {
    'kind': 'clans',
    'id': 'C1',
    'name': 'Họ Nguyễn',
    'memberCount': 5,
    'adminCount': 0,
    'plan': 'free',
    'planUntil': '',
  };

  Map<String, dynamic> _page(List<Map<String, dynamic>> items,
          {int? total, String? next}) =>
      {'items': items, 'total': total ?? items.length, 'next': next};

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
          'users': 1240,
          'activeUsers7d': 5,
          'disabledUsers': 1,
          'families': 3,
          'clans': 1,
          'spacesWithoutAdmin': 1,
          'indexStale': false,
        };
      case 'getConfig':
        return {'qrLoginOnly': qrOnly};
      case 'getVersionPolicy':
        return {'minBuild': minBuild};
      case 'setVersionPolicy':
        minBuild = Map<String, dynamic>.from(a['minBuild'] as Map);
        return {'minBuild': minBuild};
      case 'setConfig':
        qrOnly = a['qrLoginOnly'] as bool;
        return {'ok': true};
      case 'search':
        switch (a['type']) {
          case 'all':
            return {
              'users': _page([_minh]),
              'families': _page([_f1]),
              'clans': _page([_c1], total: 7),
            };
          case 'users':
            // 30 người: trang đầu 25, trang sau 5.
            final second = a['cursor'] == 'c1';
            return _page([
              for (var i = second ? 25 : 0; i < (second ? 30 : 25); i++)
                {'uid': 'u$i', 'name': 'Người $i', 'email': 'u$i@x.vn'}
            ], total: 30, next: second ? null : 'c1');
          case 'families':
            return _page([_f1]);
          case 'clans':
          case 'noAdmin':
            return _page([_c1]);
          case 'disabled':
            return _page([if (minhDisabled) _minh]);
        }
        throw AdminFailure('Loại lạ ${a['type']}');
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
      case 'getSpace':
        if (a['kind'] == 'clans') {
          return {
            'id': 'C1',
            'kind': 'clans',
            'name': 'Họ Nguyễn',
            'plan': 'free',
            'planUntil': '',
            'memberCount': 1,
            'adminCount': 1,
            'related': [
              {'kind': 'families', 'id': 'F1', 'name': 'Nhà Lan', 'count': 1}
            ],
            'relatedCapped': false,
          };
        }
        return {
          'id': 'F1',
          'kind': 'families',
          'name': 'Nhà Lan',
          'plan': plan,
          'planUntil': '',
          'memberCount': 2,
          'adminCount': 1,
          'related': [
            {'kind': 'clans', 'id': 'C1', 'name': 'Họ Nguyễn', 'count': 1}
          ],
          'relatedCapped': false,
        };
      case 'spaceMembers':
        if (a['kind'] == 'clans') {
          return _page([
            {'uid': 'lan', 'name': 'Lan', 'level': 'admin', 'email': ''},
          ]);
        }
        return _page([
          {
            'uid': 'lan',
            'name': 'Lan',
            'level': 'admin',
            'email': 'lan@example.com'
          },
          {
            'uid': 'minh',
            'name': 'Minh',
            'level': 'member',
            'email': 'minh@example.com'
          },
        ]);
      case 'setSpaceAdmin':
      case 'revokeSessions':
        return {'ok': true};
      case 'setSpacePlan':
        plan = a['plan'] as String;
        return {'ok': true};
      case 'getLimits':
        const defaults = {
          'free': {
            'familyMembers': 8,
            'familyStorageMb': 500,
            'familyGenerations': 4,
            'clanMembers': 30,
            'clanPersons': 300,
            'clanStorageMb': 1024,
          },
          'plus': {
            'familyMembers': -1,
            'familyStorageMb': 10240,
            'familyGenerations': 5,
            'clanMembers': -1,
            'clanPersons': -1,
            'clanStorageMb': 51200,
          },
          'account': {
            'familiesCreated': 2,
            'clansCreated': 1,
            'vaultDocs': 10,
            'vaultStorageMb': 200,
          },
        };
        return {'limits': savedLimits ?? defaults, 'defaults': defaults};
      case 'setLimits':
        savedLimits = asMap(a['limits']);
        return {'limits': savedLimits};
      case 'recountAllUsage':
        return switch (a['stage']) {
          'families' => {'done': false, 'stage': 'clans', 'cursor': ''},
          'clans' => {'done': false, 'stage': 'users', 'cursor': ''},
          _ => {'done': true},
        };
      case 'auditLog':
        return _page([
          {
            'action': 'setConfig',
            'target': 'appConfig/web',
            'detail': {'qrLoginOnly': false},
            'atMs': 0,
          }
        ]);
      case 'rebuildIndex':
        return switch (a['stage']) {
          'users' => a['cursor'] == ''
              ? {
                  'stage': 'users',
                  'cursor': 'p2',
                  'done': false,
                  'processed': 500
                }
              : {
                  'stage': 'families',
                  'cursor': '',
                  'done': false,
                  'processed': 20
                },
          'families' => {
              'stage': 'clans',
              'cursor': '',
              'done': false,
              'processed': 3
            },
          _ => {'stage': 'clans', 'cursor': '', 'done': true, 'processed': 1},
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

  testWidgets('tổng quan: số liệu và việc cần xử lý', (t) async {
    final api = FakeAdminApi();
    await _pump(t, await _signedIn(), api);
    expect(find.text('1.240'), findsOneWidget);
    expect(find.text('Hoạt động 7 ngày'), findsOneWidget);
    expect(find.text('1 nhà hoặc họ chưa có quản trị.'), findsOneWidget);
    expect(find.textContaining('Dữ liệu tìm kiếm chưa dựng'), findsNothing);
    await t.tap(find.text('Xem').first);
    await _settle(t);
    final i = api.calls.lastIndexOf('search');
    expect(api.args[i]['type'], 'noAdmin');
    expect(find.text('Họ Nguyễn'), findsOneWidget);
  });

  testWidgets('cấu hình đăng nhập: công tắc QR', (t) async {
    final api = FakeAdminApi();
    await _pump(t, await _signedIn(), api);
    await t.tap(find.text('Đăng nhập'));
    await _settle(t);
    final sw = find.byKey(const ValueKey('admin_qr_switch'));
    expect(t.widget<Switch>(sw).value, isTrue);
    await t.tap(sw);
    await _settle(t);
    expect(api.qrOnly, isFalse);
    expect(t.widget<Switch>(sw).value, isFalse);
  });

  Future<void> search(WidgetTester t, String q) async {
    await t.enterText(find.byKey(const ValueKey('admin_search')), q);
    await t.testTextInput.receiveAction(TextInputAction.search);
    await _settle(t);
  }

  testWidgets('một ô tìm: ra cả người, nhà, họ; lọc theo loại', (t) async {
    final api = FakeAdminApi();
    await _pump(t, await _signedIn(), api);
    await search(t, 'nguyen');
    final i = api.calls.lastIndexOf('search');
    expect(api.args[i], {'query': 'nguyen', 'type': 'all'});
    expect(find.text('Người (1)'), findsOneWidget);
    expect(find.text('Nhà (1)'), findsOneWidget);
    expect(find.text('Dòng họ (7)'), findsOneWidget);

    // Dòng họ có 7 mà chỉ hiện 1: có link Xem tất cả sang bộ lọc Dòng họ.
    await t.tap(find.text('Xem tất cả'));
    await _settle(t);
    final j = api.calls.lastIndexOf('search');
    expect(api.args[j], {'query': 'nguyen', 'type': 'clans'});
    expect(find.text('Đang xem 1 trên 1'), findsOneWidget);
  });

  testWidgets('phân trang: 25 dòng, Tải thêm lấy trang sau', (t) async {
    final api = FakeAdminApi();
    await _pump(t, await _signedIn(), api);
    await search(t, 'nguoi');
    await t.tap(find.text('Người').first);
    await _settle(t);
    expect(find.text('Đang xem 25 trên 30'), findsOneWidget);
    await t.ensureVisible(find.text('Tải thêm'));
    await t.pumpAndSettle();
    await t.tap(find.text('Tải thêm'));
    await _settle(t);
    final i = api.calls.lastIndexOf('search');
    expect(api.args[i]['cursor'], 'c1');
    expect(find.text('Đang xem 30 trên 30'), findsOneWidget);
    expect(find.text('Tải thêm'), findsNothing);
  });

  testWidgets('người -> nhà -> dòng họ liên quan -> các nhà trong họ',
      (t) async {
    final api = FakeAdminApi();
    await _pump(t, await _signedIn(), api);
    await search(t, 'minh');
    await t.tap(find.text('Minh'));
    await _settle(t);
    expect(find.text('Google, Email'), findsOneWidget);
    expect(find.text('Thành viên'), findsOneWidget); // vai trò trong nhà

    await t.tap(find.text('Nhà Lan'));
    await _settle(t);
    expect(find.text('Thành viên (2)'), findsOneWidget);
    expect(find.text('Dòng họ liên quan (1)'), findsOneWidget);

    await t.tap(find.text('Họ Nguyễn'));
    await _settle(t);
    expect(find.text('Các nhà trong họ (1)'), findsOneWidget);

    // Vệt đường dẫn: bấm về trang người.
    await t.tap(find.text('Minh'));
    await _settle(t);
    expect(find.text('Google, Email'), findsOneWidget);
  });

  testWidgets('tài khoản: khoá có hỏi lại', (t) async {
    final api = FakeAdminApi();
    await _pump(t, await _signedIn(), api);
    await search(t, 'minh');
    await t.tap(find.text('Minh'));
    await _settle(t);
    await t.tap(find.text('Khoá tài khoản'));
    await _settle(t);
    expect(find.text('Khoá tài khoản này?'), findsOneWidget);
    await t.tap(find.text('Khoá'));
    await _settle(t);
    expect(api.minhDisabled, isTrue);
    expect(find.text('Mở khoá'), findsOneWidget);
    expect(find.text('Đang khoá'), findsOneWidget);
  });

  testWidgets('nhà: đổi gói và trao quyền quản trị', (t) async {
    final api = FakeAdminApi();
    await _pump(t, await _signedIn(), api);
    await search(t, 'lan');
    await t.tap(find.text('Nhà Lan').last);
    await _settle(t);
    expect(find.text('Miễn phí'), findsOneWidget);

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

  testWidgets('dựng lại dữ liệu tìm kiếm: chạy hết các đợt', (t) async {
    final api = FakeAdminApi();
    await _pump(t, await _signedIn(), api);
    await t.tap(find.text('Dữ liệu tìm kiếm'));
    await _settle(t);
    await t.tap(find.text('Dựng lại từ đầu'));
    await _settle(t);
    expect(api.calls.where((c) => c == 'rebuildIndex').length, 4);
    expect(find.text('Đã xong'), findsOneWidget);
    expect(find.text('520'), findsOneWidget);
  });

  testWidgets('nhật ký', (t) async {
    final api = FakeAdminApi();
    await _pump(t, await _signedIn(), api);
    await t.tap(find.text('Nhật ký'));
    await _settle(t);
    expect(find.text('Đổi cấu hình'), findsOneWidget);
  });

  testWidgets('giới hạn miễn phí: sửa số, chặn số sai, lưu; đếm lại', (t) async {
    final api = FakeAdminApi();
    await _pump(t, await _signedIn(), api);
    await t.tap(find.text('Giới hạn miễn phí'));
    await _settle(t);
    final members = find.byKey(const ValueKey('limit_free_familyMembers'));
    expect(t.widget<TextField>(members).controller!.text, '8');

    await t.enterText(members, 'tám');
    await t.tap(find.byKey(const ValueKey('limits_save')));
    await _settle(t);
    expect(find.text('Nhập số nguyên'), findsOneWidget);
    expect(api.calls, isNot(contains('setLimits')));

    await t.enterText(members, '12');
    await t.enterText(
        find.byKey(const ValueKey('limit_account_vaultDocs')), '-1');
    // Ô Két ở cuối trang: bỏ chọn ô rồi cuộn về đầu để bấm Lưu.
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pumpAndSettle();
    await t.drag(find.byType(ListView).first, const Offset(0, 3000));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('limits_save')));
    await _settle(t);
    expect(api.savedLimits?['free']['familyMembers'], 12);
    expect(api.savedLimits?['account']['vaultDocs'], -1);
    expect(api.savedLimits?['account']['clansCreated'], 1);
    expect(find.text('Đã lưu. Số mới có hiệu lực ngay.'), findsOneWidget);

    await t.ensureVisible(find.text('Đếm lại tất cả'));
    await t.pumpAndSettle();
    await t.tap(find.text('Đếm lại tất cả'));
    await _settle(t);
    expect(api.calls.where((c) => c == 'recountAllUsage').length, 3);
    expect(find.text('Đã đếm lại xong.'), findsOneWidget);
  });

  testWidgets('phiên bản app: chặn số sai, hỏi lại khi nâng, báo bản web mới nhất',
      (t) async {
    PackageInfo.setMockInitialValues(
      appName: 'Gia Ký',
      packageName: 'com.giaky.familyhub',
      version: '1.0.0',
      buildNumber: '9',
      buildSignature: '',
    );
    final api = FakeAdminApi();
    await _pump(t, await _signedIn(), api);
    await t.tap(find.text('Phiên bản app'));
    await _settle(t);
    final android = find.byKey(const ValueKey('min_build_android'));
    final web = find.byKey(const ValueKey('min_build_web'));
    expect(t.widget<TextField>(android).controller!.text, '3');
    expect(t.widget<TextField>(web).controller!.text, '0');
    expect(find.text('Bản web mới nhất: 9'), findsOneWidget);

    await t.enterText(android, '-1');
    await t.tap(find.byKey(const ValueKey('version_save')));
    await _settle(t);
    expect(find.text('Nhỏ nhất là 0 (không buộc)'), findsOneWidget);
    expect(api.calls, isNot(contains('setVersionPolicy')));

    // Nâng số: hỏi lại; số web cao hơn bản web mới nhất thì cảnh báo thêm.
    await t.enterText(android, '5');
    await t.enterText(web, '12');
    await t.tap(find.byKey(const ValueKey('version_save')));
    await _settle(t);
    expect(find.text('Buộc cập nhật?'), findsOneWidget);
    expect(find.textContaining('mọi người dùng web bị chặn'), findsOneWidget);
    await t.tap(find.text('Huỷ'));
    await _settle(t);
    expect(api.calls, isNot(contains('setVersionPolicy')));

    await t.enterText(web, '9');
    await t.tap(find.byKey(const ValueKey('version_save')));
    await _settle(t);
    expect(find.textContaining('mọi người dùng web bị chặn'), findsNothing);
    await t.tap(find.widgetWithText(FilledButton, 'Lưu').last);
    await _settle(t);
    expect(api.minBuild, {'android': 5, 'web': 9});
    expect(find.text('Đã lưu. App đang mở cũng nhận số mới ngay.'),
        findsOneWidget);

    // Hạ số (gỡ chặn) thì lưu luôn, không hỏi.
    await t.enterText(find.byKey(const ValueKey('min_build_android')), '0');
    await t.tap(find.byKey(const ValueKey('version_save')));
    await _settle(t);
    expect(find.text('Buộc cập nhật?'), findsNothing);
    expect(api.minBuild, {'android': 0, 'web': 9});
  });

  test('ô số bản tối thiểu: chỉ nhận số nguyên từ 0', () {
    expect(minBuildInputError('0'), isNull);
    expect(minBuildInputError(' 12 '), isNull);
    expect(minBuildInputError('-1'), isNotNull);
    expect(minBuildInputError('1.5'), isNotNull);
    expect(minBuildInputError(''), isNotNull);
  });

  test('ô số giới hạn: chỉ nhận số nguyên từ -1', () {
    expect(limitInputError('0'), isNull);
    expect(limitInputError(' -1 '), isNull);
    expect(limitInputError('-2'), isNotNull);
    expect(limitInputError('1.5'), isNotNull);
    expect(limitInputError(''), isNotNull);
  });
}
