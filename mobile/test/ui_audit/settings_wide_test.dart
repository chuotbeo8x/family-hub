import 'dart:io';

import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/utils/hub_clock.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:family_hub/features/settings/presentation/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _loadFonts() async {
  final loader = FontLoader(AppTheme.fontFamily);
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final p = File('assets/fonts/google_sans_flex/GoogleSansFlex-$w.ttf').existsSync()
        ? 'assets/fonts/google_sans_flex/GoogleSansFlex-$w.ttf'
        : 'mobile/assets/fonts/google_sans_flex/GoogleSansFlex-$w.ttf';
    if (File(p).existsSync()) {
      loader.addFont(Future.value(ByteData.sublistView(await File(p).readAsBytes())));
    }
  }
  await loader.load();
}

void main() {
  setUpAll(_loadFonts);

  void setViewport(WidgetTester t, Size size) {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
  }

  FamilyHubState createState(WidgetTester t) {
    hubNowOverride = () => DateTime(2026, 12, 7, 7, 30);
    addTearDown(() => hubNowOverride = null);
    final state = FamilyHubState.sample(
      storage: MemoryKeyValueStore(),
      alarmService: MockLocalAlarmService(),
    )..setSpace(AppSpace.family);
    addTearDown(state.dispose);
    return state;
  }

  Future<void> pumpSettings(WidgetTester t, FamilyHubState state) async {
    await t.pumpWidget(
      FamilyHubScope(
        state: state,
        child: MaterialApp(
          key: UniqueKey(),
          theme: AppTheme.lightTheme,
          home: const SettingsScreen(initialTab: 0),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }

  testWidgets('1440x900: 2 cot danh muc trai ~240px, bo tab AppBar, the <= 720px va bam doi Khong gian Dong ho', (t) async {
    final state = createState(t);
    setViewport(t, const Size(1440, 900));
    await pumpSettings(t, state);

    expect(t.widget<AppBar>(find.byType(AppBar)).bottom, isNull);
    expect(find.byKey(const ValueKey('settings_tier_tab_bar')), findsNothing);

    final divX = t.getRect(find.byType(VerticalDivider)).left;
    expect(divX, closeTo(240, 2));
    for (final label in [
      'Ứng dụng',
      'Cá nhân',
      'Không gian',
      'Không gian Cá nhân',
      'Không gian Gia đình',
      'Không gian Dòng họ',
    ]) {
      expect(t.getRect(find.text(label)).right, lessThan(divX));
    }

    final appCard = find.ancestor(of: find.text('Giao diện màn hình'), matching: find.byType(SoftSurfaceCard));
    expect(t.getRect(appCard).left, greaterThan(divX));
    expect(t.getSize(appCard).width, lessThanOrEqualTo(720));

    await t.tap(find.text('Cá nhân'));
    await t.pumpAndSettle();
    final privacyCard = find.ancestor(
      of: find.text('Ghi nhanh chi tiêu vào Quỹ Gia Đình'),
      matching: find.byType(SoftSurfaceCard),
    );
    expect(t.getRect(privacyCard).left, greaterThan(divX));
    expect(t.getSize(privacyCard).width, lessThanOrEqualTo(720));

    await t.tap(find.text('Không gian'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings_space_bottom_bar')), findsNothing);

    await t.tap(find.text('Không gian Dòng họ'));
    await t.pumpAndSettle();
    expect(t.getRect(find.textContaining('Phân cấp Quản trị Dòng họ')).left, greaterThan(divX));
    expect(t.getRect(find.text('Ban và nhiệm vụ')).left, greaterThan(divX));

    await t.ensureVisible(find.text('Ai làm được gì'));
    await t.pumpAndSettle();
    await t.tap(find.text('Ai làm được gì'));
    await t.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(HubSheetHandle), findsNothing);
    await t.tap(find.descendant(of: find.byType(Dialog), matching: find.byType(CloseButton)));
    await t.pumpAndSettle();

    await t.ensureVisible(find.text('Ban lễ nghi'));
    await t.pumpAndSettle();
    await t.tap(find.text('Ban lễ nghi'));
    await t.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(HubSheetHandle), findsNothing);
    await t.tap(find.descendant(of: find.byType(Dialog), matching: find.byType(CloseButton)));
    await t.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('1440x900: SettingsScreen khi duoc push cho phep nhan Esc de dong', (t) async {
    final state = createState(t);
    setViewport(t, const Size(1440, 900));
    await t.pumpWidget(
      FamilyHubScope(
        state: state,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Builder(
              builder: (ctx) => FilledButton(
                onPressed: () => Navigator.of(ctx).push(HubPageRoute<void>(builder: (_) => const SettingsScreen())),
                child: const Text('Mở cài đặt'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Mở cài đặt'));
    await t.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);

    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsNothing);
  });

  testWidgets('820x1180: giu AppBar.bottom nhung dai tab <= 720px, khong co VerticalDivider', (t) async {
    final state = createState(t);
    setViewport(t, const Size(820, 1180));
    await pumpSettings(t, state);

    expect(find.byType(VerticalDivider), findsNothing);
    expect(t.widget<AppBar>(find.byType(AppBar)).bottom, isNotNull);

    final tabBar = find.byKey(const ValueKey('settings_tier_tab_bar'));
    expect(tabBar, findsOneWidget);
    expect(t.getSize(tabBar).width, lessThanOrEqualTo(720));

    await t.tap(find.text('Không gian'));
    await t.pumpAndSettle();
    final spaceBar = find.byKey(const ValueKey('settings_space_bottom_bar'));
    expect(spaceBar, findsOneWidget);
    expect(t.getSize(spaceBar).width, lessThanOrEqualTo(720));
  });

  testWidgets('390x844: giu nguyen AppBar.bottom 3 tab va bottom sheet clan_roles', (t) async {
    final state = createState(t);
    setViewport(t, const Size(390, 844));
    await pumpSettings(t, state);

    expect(find.byType(VerticalDivider), findsNothing);
    expect(t.widget<AppBar>(find.byType(AppBar)).bottom, isNotNull);
    expect(find.text('Ứng dụng'), findsOneWidget);
    expect(find.text('Cá nhân'), findsOneWidget);
    expect(find.text('Không gian'), findsOneWidget);

    await t.tap(find.text('Không gian'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings_space_bottom_bar')), findsOneWidget);

    await t.tap(find.text('Dòng họ'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('Ai làm được gì'),
      250,
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .first,
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Ai làm được gì'));
    await t.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(find.byType(HubSheetHandle), findsOneWidget);
  });
}
