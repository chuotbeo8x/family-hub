// L-006: màn xin quyền một lần ở cuối luồng bắt đầu.
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/features/onboarding/presentation/permission_primer_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Fake {
  _Fake({this.notif = false, this.loc = false, this.grant = true});
  bool notif;
  bool loc;
  final bool grant;
  int notifRequests = 0;
  int locRequests = 0;

  PermissionPrimerActions get actions => PermissionPrimerActions(
        hasNotification: () async => notif,
        requestNotification: () async {
          notifRequests++;
          notif = grant;
          return grant;
        },
        hasLocation: () async => loc,
        requestLocation: () async {
          locRequests++;
          loc = grant;
          return grant;
        },
      );
}

Future<({FamilyHubState state, List<int> done})> _pump(
  WidgetTester t,
  _Fake fake,
) async {
  final state = FamilyHubState(
    storage: MemoryKeyValueStore(),
    alarmService: MockLocalAlarmService(),
  );
  final done = <int>[];
  await t.pumpWidget(
    FamilyHubScope(
      state: state,
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: PermissionPrimerScreen(
            actions: fake.actions,
            onDone: () => done.add(1),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  return (state: state, done: done);
}

void main() {
  testWidgets('chỉ hiện quyền chưa cho phép', (t) async {
    final r = await _pump(t, _Fake(notif: true));
    expect(find.text('Để Gia Ký nhắc đúng lúc'), findsOneWidget);
    expect(find.text('Vị trí'), findsOneWidget);
    expect(find.text('Thông báo'), findsNothing);
    r.state.dispose();
  });

  testWidgets('Cho phép vị trí: xin 1 lần, dòng đổi thành Đã bật', (t) async {
    final fake = _Fake(notif: true);
    final r = await _pump(t, fake);
    await t.tap(find.text('Cho phép'));
    await t.pumpAndSettle();
    expect(fake.locRequests, 1);
    expect(find.text('Đã bật'), findsOneWidget);
    expect(find.text('Cho phép'), findsNothing);
    // Đã bật hết: nút dưới là Tiếp tục.
    expect(find.text('Tiếp tục'), findsOneWidget);
    await t.tap(find.text('Tiếp tục'));
    await t.pumpAndSettle();
    expect(r.done, [1]);
    expect(r.state.permissionPrimerSeen, isTrue);
    r.state.dispose();
  });

  testWidgets('Từ chối: ghi Chưa bật, vẫn Để sau được', (t) async {
    final fake = _Fake(grant: false);
    final r = await _pump(t, fake);
    expect(find.text('Thông báo'), findsOneWidget);
    expect(find.text('Vị trí'), findsOneWidget);
    await t.tap(find.text('Cho phép').first);
    await t.pumpAndSettle();
    expect(fake.notifRequests, 1);
    expect(find.text('Chưa bật'), findsOneWidget);
    await t.tap(find.text('Để sau'));
    await t.pumpAndSettle();
    expect(r.done, [1]);
    expect(r.state.permissionPrimerSeen, isTrue);
    expect(fake.locRequests, 0);
    r.state.dispose();
  });

  testWidgets('Để sau: gọi onDone một lần dù bấm hai lần', (t) async {
    final r = await _pump(t, _Fake());
    await t.tap(find.text('Để sau'));
    await t.tap(find.text('Để sau'), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(r.done, [1]);
    r.state.dispose();
  });

  test('shouldShowPermissionPrimer', () async {
    expect(
      await shouldShowPermissionPrimer(_Fake().actions, isMobileNative: false),
      isFalse,
    );
    expect(
      await shouldShowPermissionPrimer(
        _Fake(notif: true, loc: true).actions,
        isMobileNative: true,
      ),
      isFalse,
    );
    expect(
      await shouldShowPermissionPrimer(
        _Fake(notif: true).actions,
        isMobileNative: true,
      ),
      isTrue,
    );
  });
}
