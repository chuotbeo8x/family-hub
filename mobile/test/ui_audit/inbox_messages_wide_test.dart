import 'dart:io';

import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/utils/hub_clock.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:family_hub/features/inbox/presentation/conversation_screens.dart';
import 'package:family_hub/features/inbox/presentation/inbox_hub_screen.dart';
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

  Future<void> pumpInbox(
    WidgetTester t,
    FamilyHubState state, {
    int initialTab = 0,
  }) async {
    await t.pumpWidget(
      FamilyHubScope(
        state: state,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: InboxHubScreen(initialTab: initialTab),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }

  testWidgets('1440x900 tab Thong bao: thanh tab <= 720px, 2 cot, chon cap nhat chi tiet tai cho', (t) async {
    final state = createState(t);
    setViewport(t, const Size(1440, 900));
    await pumpInbox(t, state, initialTab: 0);

    final topBar = find.byType(HubSegmentedBar<int>);
    expect(topBar, findsOneWidget);
    expect(t.getSize(topBar).width, lessThanOrEqualTo(720));

    expect(find.byType(HubListDetail), findsOneWidget);
    final divX = t.getRect(find.byType(VerticalDivider)).left;
    expect(divX, closeTo(440, 2));

    final targetTitle = find.text('Trần Thị Mai vừa nhắn trong Góc Gia Đình');
    await t.scrollUntilVisible(
      targetTitle,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    await t.tap(targetTitle.first);
    await t.pumpAndSettle();

    expect(find.byType(ConversationScreen), findsNothing);
    final detailBody = find.text('Anh ơi chiều nay nhớ mua sữa cho Bắp 420k quỹ gia đình nhé!').last;
    expect(t.getRect(detailBody).left, greaterThan(divX));
    expect(t.getRect(find.text('Nhắc lại sau 30 phút')).left, greaterThan(divX));
    expect(t.getRect(find.text('Ẩn thông báo')).left, greaterThan(divX));
    expect(t.takeException(), isNull);

    // Bam Xem tren thong bao tin nhan o man rong chuyen thang sang tab Tin nhan, khong push man moi.
    final viewBtn = find.descendant(
      of: find.byType(HubButton),
      matching: find.text('Xem'),
    );
    expect(t.getRect(viewBtn.last).left, greaterThan(divX));
    await t.tap(viewBtn.last);
    await t.pumpAndSettle();
    expect(find.byType(ConversationScreen), findsNothing);
    expect(find.byType(ConversationBody), findsOneWidget);
    expect(find.text('Nhắn cả nhà'), findsOneWidget);
  });

  testWidgets('1440x900 tab Tin nhan: 2-3 khung, gioi han <= 820px, mo va dong ngan chuoi tra loi', (t) async {
    final state = createState(t);
    setViewport(t, const Size(1440, 900));
    await pumpInbox(t, state, initialTab: 1);

    expect(find.byType(HubListDetail), findsOneWidget);
    final divX = t.getRect(find.byType(VerticalDivider)).left;
    expect(divX, closeTo(360, 2));

    expect(t.getRect(find.text('Cả nhà').first).right, lessThan(divX));
    expect(t.getRect(find.text('Thư ông bà')).right, lessThan(divX));
    expect(t.getSize(find.ancestor(of: find.text('Cả nhà').first, matching: find.byType(HubListRow))).width, lessThanOrEqualTo(380));

    expect(find.byType(ConversationBody), findsOneWidget);
    expect(find.text('Nhắn cả nhà'), findsOneWidget);
    expect(t.getRect(find.byType(MessageComposer)).left, greaterThan(divX));
    expect(t.getSize(find.byType(MessageComposer)).width, lessThanOrEqualTo(820));
    for (final e in find.byType(MessageCard).evaluate()) {
      expect(e.size!.width, lessThanOrEqualTo(820));
    }

    // Chon cuoc tro chuyen DM cap nhat ben phai, khong push ConversationScreen.
    await t.tap(find.text('Trần Thị Mai').first);
    await t.pumpAndSettle();
    expect(find.byType(ConversationScreen), findsNothing);
    expect(find.text('Nhắn Trần Thị Mai'), findsOneWidget);

    // Quay lai Ca nha va mo chuoi tra loi o ngan phu thu 3 ben phai.
    await t.tap(find.text('Cả nhà').first);
    await t.pumpAndSettle();
    await t.tap(find.text('2 trả lời'));
    await t.pumpAndSettle();

    expect(find.byType(ThreadScreen), findsNothing);
    expect(find.byType(ThreadBody), findsOneWidget);
    expect(find.text('Chuỗi trả lời'), findsOneWidget);
    expect(
      t.getRect(find.byType(ThreadBody)).left,
      greaterThanOrEqualTo(t.getRect(find.byType(ConversationBody)).right),
    );

    await t.tap(find.byTooltip('Đóng'));
    await t.pumpAndSettle();
    expect(find.byType(ThreadBody), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('1180x820 tab Tin nhan: bam chuoi tra loi mo Dialog <= 560px', (t) async {
    final state = createState(t);
    setViewport(t, const Size(1180, 820));
    await pumpInbox(t, state, initialTab: 1);

    expect(find.byType(ConversationBody), findsOneWidget);
    await t.tap(find.text('2 trả lời'));
    await t.pumpAndSettle();

    final dialogFinder = find.byType(Dialog);
    expect(dialogFinder, findsOneWidget);
    final dialogSurface = find
        .descendant(of: dialogFinder, matching: find.byType(Material))
        .first;
    expect(t.getSize(dialogSurface).width, lessThanOrEqualTo(560));
    final dialogThread = find.descendant(
      of: dialogFinder,
      matching: find.byType(ThreadBody),
    );
    expect(dialogThread, findsOneWidget);
    expect(t.getSize(dialogThread).width, lessThanOrEqualTo(560));

    await t.tap(find.byTooltip('Đóng'));
    await t.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('1440x900 tab Can duyet: Can duyet ben trai va Loi moi ben phai song song', (t) async {
    final state = createState(t);
    setViewport(t, const Size(1440, 900));
    await pumpInbox(t, state, initialTab: 2);

    // Hai cột ngang hàng, cùng mép trên.
    final leftRect = t.getRect(find.textContaining('Duyệt nhận hồ sơ thành viên'));
    final rightRect = t.getRect(find.text('Lời mời (2)'));
    expect(leftRect.right, lessThan(rightRect.left));
    expect(leftRect.top, closeTo(rightRect.top, 2));
    expect(t.getRect(find.text('Lễ Giỗ Tổ Đại Tộc')).left, greaterThan(leftRect.right));

    // Bấm lời mời: mở hộp chi tiết giữa màn, không đẩy sang trang mới.
    await t.tap(find.text('Lễ Giỗ Tổ Đại Tộc'));
    await t.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('390x844 tab Tin nhan: giu 1 cot don va bam de push ConversationScreen', (t) async {
    final state = createState(t);
    setViewport(t, const Size(390, 844));
    await pumpInbox(t, state, initialTab: 1);

    expect(find.byType(VerticalDivider), findsNothing);
    expect(find.byType(MessageComposer), findsNothing);
    expect(find.byType(ConversationBody), findsNothing);

    await t.tap(find.text('Cả nhà'));
    await t.pumpAndSettle();
    expect(find.byType(ConversationScreen), findsOneWidget);
    expect(find.byType(MessageComposer), findsOneWidget);
    expect(find.text('Nhắn cả nhà'), findsOneWidget);
  });
}
