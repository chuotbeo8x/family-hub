import 'dart:io';

import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/utils/hub_clock.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:family_hub/features/clan_fund/presentation/clan_fund_screen.dart';
import 'package:family_hub/features/hub/presentation/space_hub_screen.dart';
import 'package:family_hub/features/members/presentation/member_profile_screen.dart';
import 'package:family_hub/features/scholarship/presentation/scholarship_screens.dart';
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

  FamilyHubState createState(WidgetTester t, {AppSpace space = AppSpace.family}) {
    hubNowOverride = () => DateTime(2026, 12, 7, 7, 30);
    addTearDown(() => hubNowOverride = null);
    final state = FamilyHubState.sample(
      storage: MemoryKeyValueStore(),
      alarmService: MockLocalAlarmService(),
    )..setSpace(space);
    addTearDown(state.dispose);
    return state;
  }

  Future<void> pumpHost(WidgetTester t, FamilyHubState state, Widget home) async {
    await t.pumpWidget(
      FamilyHubScope(
        state: state,
        child: MaterialApp(
          key: UniqueKey(),
          theme: AppTheme.lightTheme,
          home: home,
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }

  testWidgets('1440x900 SpaceHubScreen Gia đình: 2 khung, bấm thành viên cập nhật hồ sơ phải', (t) async {
    final state = createState(t, space: AppSpace.family);
    setViewport(t, const Size(1440, 900));
    await pumpHost(t, state, const Scaffold(body: SpaceHubScreen()));

    expect(find.byType(HubListDetail), findsOneWidget);
    final divX = t.getRect(find.byType(VerticalDivider)).left;
    expect(divX, closeTo(420, 2));

    expect(t.getRect(find.text('Mở cây gia phả')).right, lessThan(divX));
    expect(find.byType(MemberProfileBody), findsOneWidget);
    expect(t.getRect(find.byType(MemberProfileBody)).left, greaterThan(divX));
    expect(t.getRect(find.text('Vitamin Tổng Hợp & Omega 3')).left, greaterThan(divX));

    await t.tap(find.text('Trần Thị Mai').first);
    await t.pumpAndSettle();

    expect(find.byType(MemberProfileScreen), findsNothing);
    expect(find.byType(MemberProfileBody), findsOneWidget);
    expect(t.getRect(find.text('Nhắn')).left, greaterThan(divX));
    expect(t.getRect(find.text('Gọi')).left, greaterThan(divX));
    final selectedMat = t.widget<Material>(
      find.ancestor(
        of: find.widgetWithText(HubMemberRow, 'Trần Thị Mai'),
        matching: find.byType(Material),
      ).first,
    );
    expect(selectedMat.color, isNotNull);
  });

  testWidgets('1440x900 SpaceHubScreen Cá nhân: 2 cột hồ sơ và cài đặt cạnh nhau', (t) async {
    final state = createState(t, space: AppSpace.personal);
    setViewport(t, const Size(1440, 900));
    await pumpHost(t, state, const Scaffold(body: SpaceHubScreen()));

    final profileCard = find.ancestor(
      of: find.text('Sửa hồ sơ'),
      matching: find.byType(SoftSurfaceCard),
    );
    final settingsCard = find.ancestor(
      of: find.text('Chế độ người cao tuổi'),
      matching: find.byType(SoftSurfaceCard),
    );
    expect(profileCard, findsOneWidget);
    expect(settingsCard, findsOneWidget);
    expect(t.getRect(profileCard).right, lessThan(t.getRect(settingsCard).left));
  });

  testWidgets('1440x900 MemberProfileScreen độc lập: <= 760px và nút Gọi <= 240px', (t) async {
    final state = createState(t, space: AppSpace.family);
    setViewport(t, const Size(1440, 900));
    await pumpHost(t, state, const MemberProfileScreen(personId: 'p_hoa'));

    final headerCard = find.ancestor(
      of: find.text('Bà Nguyễn Thị Hoa'),
      matching: find.byType(SoftSurfaceCard),
    ).first;
    expect(t.getSize(headerCard).width, lessThanOrEqualTo(760));

    final callBtn = find.ancestor(
      of: find.text('Gọi'),
      matching: find.byType(InkWell),
    );
    expect(callBtn, findsOneWidget);
    expect(t.getSize(callBtn).width, lessThanOrEqualTo(240));
  });

  testWidgets('1440x900 openMemberProfile đẩy MemberProfileScreen và Esc đóng lại', (t) async {
    final state = createState(t, space: AppSpace.family);
    setViewport(t, const Size(1440, 900));
    await pumpHost(t, state, const Scaffold(body: SizedBox.shrink()));

    final pushFuture = openMemberProfile(t.element(find.byType(Scaffold)), 'p_hoa');
    await t.pumpAndSettle();
    expect(find.byType(MemberProfileScreen), findsOneWidget);

    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.byType(MemberProfileScreen), findsNothing);
    await pushFuture;
  });

  testWidgets('1440x900 ClanFundScreen: 2 khung, nút tạo đợt ở cột trái, bấm đổi đợt phải và QR dialog', (t) async {
    final state = createState(t, space: AppSpace.clan);
    setViewport(t, const Size(1440, 900));
    await pumpHost(t, state, const ClanFundScreen());

    expect(find.byType(HubListDetail), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    final divX = t.getRect(find.byType(VerticalDivider)).left;
    expect(divX, closeTo(420, 2));

    expect(t.getRect(find.text('Tạo đợt quỹ')).right, lessThan(divX));
    expect(find.byType(FundCampaignBody), findsOneWidget);
    expect(t.getRect(find.text('Đặt cọc mâm lễ')).left, greaterThan(divX));

    await t.tap(find.text('Khuyến học 2026').first);
    await t.pumpAndSettle();

    expect(find.byType(FundCampaignScreen), findsNothing);
    expect(t.getRect(find.text('Anh Nguyễn Văn Nam')).left, greaterThan(divX));

    final qrFuture = showFundQrSheet(
      t.element(find.byType(FundCampaignBody)),
      state.fundCampaignById('fund_khuyenhoc')!,
      personName: 'Nguyễn Hùng',
      amount: 500000,
    );
    await t.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(HubSheetHandle), findsNothing);
    final closeBtn = find.descendant(of: find.byType(Dialog), matching: find.byType(CloseButton));
    expect(closeBtn, findsOneWidget);
    await t.tap(closeBtn);
    await t.pumpAndSettle();
    await qrFuture;
  });

  testWidgets('1440x900 ScholarshipView: 2 khung, duyệt inline ở cột phải, xem đợt cũ và embedded 1 cột', (t) async {
    final state = createState(t, space: AppSpace.clan);
    setViewport(t, const Size(1440, 900));
    await pumpHost(t, state, Scaffold(appBar: AppBar(title: const Text('Khuyến học')), body: const ScholarshipView()));

    expect(find.byType(HubListDetail), findsOneWidget);
    final divX = t.getRect(find.byType(VerticalDivider)).left;
    expect(divX, closeTo(420, 2));

    final submitBtn = find.ancestor(
      of: find.text('Nộp thành tích'),
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    );
    expect(t.getSize(submitBtn).width, lessThanOrEqualTo(420));
    expect(t.getRect(submitBtn).right, lessThan(divX));

    final boardHeader = find.text('Bảng vàng 2025–2026 (0)');
    expect(t.getRect(boardHeader).left, greaterThan(divX));
    expect(t.getRect(submitBtn).left, lessThan(t.getRect(boardHeader).left));

    await t.tap(find.byType(ScholarshipReviewRow).first);
    await t.pumpAndSettle();

    expect(t.getRect(find.text('Duyệt, lên Bảng vàng')).left, greaterThan(divX));
    expect(t.getRect(find.text('Trả lại để sửa')).left, greaterThan(divX));

    await t.ensureVisible(find.text('Đợt 2024–2025'));
    await t.tap(find.text('Đợt 2024–2025'));
    await t.pumpAndSettle();

    expect(find.byType(ScholarshipRoundScreen), findsNothing);
    expect(t.getRect(find.text('Nguyễn Khắc Bảo')).left, greaterThan(divX));
    expect(t.getRect(find.text('Về đợt hiện tại')).left, greaterThan(divX));

    await t.tap(find.text('Nguyễn Khắc Bảo').first);
    await t.pumpAndSettle();
    expect(t.getRect(find.text('Xoá khỏi Bảng vàng')).left, greaterThan(divX));

    await pumpHost(t, state, const Scaffold(body: ScholarshipView(embedded: true)));
    expect(find.byType(VerticalDivider), findsNothing);
  });

  testWidgets('390x844 giữ 1 cột trên SpaceHubScreen Gia đình và FAB trên ClanFundScreen', (t) async {
    final famState = createState(t, space: AppSpace.family);
    setViewport(t, const Size(390, 844));
    await pumpHost(t, famState, const Scaffold(body: SpaceHubScreen()));

    expect(find.byType(VerticalDivider), findsNothing);
    expect(find.byType(MemberProfileBody), findsNothing);

    await t.tap(find.text('Trần Thị Mai'));
    await t.pumpAndSettle();
    expect(find.byType(MemberProfileScreen), findsOneWidget);

    final clanState = createState(t, space: AppSpace.clan);
    await pumpHost(t, clanState, const ClanFundScreen());
    expect(find.byType(VerticalDivider), findsNothing);
    expect(find.byType(FloatingActionButton), findsOneWidget);
  });
}
