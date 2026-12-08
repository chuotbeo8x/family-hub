import 'dart:io';

import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/utils/hub_clock.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:family_hub/features/genealogy/presentation/genealogy_dual_view.dart';
import 'package:family_hub/features/genealogy/widgets/ego_network_graph_widget.dart';
import 'package:family_hub/features/genealogy/widgets/patrilineal_tree_widget.dart';
import 'package:family_hub/features/hub/presentation/space_hub_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
    )..setSpace(AppSpace.clan);
    addTearDown(state.dispose);
    return state;
  }

  Future<void> pumpHost(WidgetTester t, FamilyHubState state, Widget body, Key key) async {
    await t.pumpWidget(
      FamilyHubScope(
        state: state,
        child: MaterialApp(
          key: key,
          theme: AppTheme.lightTheme,
          home: Scaffold(body: body),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }

  testWidgets(
    '1440x900 GenealogyDualView: toolbar gon, nut zoom, con tro click, panel phai va Esc/Dong',
    (t) async {
      setViewport(t, const Size(1440, 900));
      final state = createState(t);
      await pumpHost(
        t,
        state,
        GenealogyDualView(state: state.genealogy),
        const ValueKey('gen-1440'),
      );

      final segBar = find.byType(HubSegmentedBar<GenealogyViewMode>);
      expect(segBar, findsOneWidget);
      expect(t.getSize(segBar).width, lessThanOrEqualTo(420));

      final searchField = find.widgetWithText(TextField, 'Tìm tên');
      final searchBox = find
          .ancestor(of: searchField, matching: find.byType(Container))
          .first;
      expect(t.getSize(searchBox).width, lessThanOrEqualTo(360));

      expect(find.byTooltip('Thu nhỏ'), findsOneWidget);
      expect(find.byTooltip('Đặt giữa'), findsOneWidget);
      expect(find.byTooltip('Phóng to'), findsOneWidget);

      final viewer = t.widget<InteractiveViewer>(find.byType(InteractiveViewer));
      final initialScale = viewer.transformationController!.value.getMaxScaleOnAxis();
      await t.tap(find.byTooltip('Phóng to'));
      await t.pumpAndSettle();
      final zoomed = viewer.transformationController!.value.getMaxScaleOnAxis();
      expect(zoomed, greaterThan(initialScale));
      await t.tap(find.byTooltip('Thu nhỏ'));
      await t.pumpAndSettle();
      expect(viewer.transformationController!.value.getMaxScaleOnAxis(), lessThan(zoomed));
      await t.tap(find.byTooltip('Đặt giữa'));
      await t.pumpAndSettle();
      expect(viewer.transformationController!.value.getMaxScaleOnAxis(), closeTo(1.0, 0.01));

      final memberClickable = find
          .ancestor(of: find.text('Nguyễn Khắc Cường').first, matching: find.byType(HubClickable))
          .first;
      final mouseRegion = t.widget<MouseRegion>(
        find.descendant(of: memberClickable, matching: find.byType(MouseRegion)).first,
      );
      expect(mouseRegion.cursor, SystemMouseCursors.click);

      await t.tap(find.text('Nguyễn Khắc Cường').first);
      await t.pumpAndSettle();

      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(Dialog), findsNothing);
      final divFinder = find.byType(VerticalDivider);
      expect(divFinder, findsOneWidget);
      final divX = t.getRect(divFinder).left;

      expect(find.byType(PatrilinealTreeWidget), findsOneWidget);
      expect(t.widget<PatrilinealTreeWidget>(find.byType(PatrilinealTreeWidget)).selectedMemberId, 'm4');
      expect(t.getRect(find.text('Nguyễn Khắc Cường').first).right, lessThan(divX));
      expect(t.getRect(find.text('Chi tiết thành viên')).left, greaterThan(divX));
      expect(t.getRect(find.text('Tâm 360°')).left, greaterThan(divX));
      expect(t.getRect(find.text('Gọi')).left, greaterThan(divX));

      final fatherInPanel = find.text('Nguyễn Khắc Trưởng').last;
      expect(t.getRect(fatherInPanel).left, greaterThan(divX));
      await t.tap(fatherInPanel);
      await t.pumpAndSettle();
      expect(find.byType(VerticalDivider), findsOneWidget);
      expect(t.widget<PatrilinealTreeWidget>(find.byType(PatrilinealTreeWidget)).selectedMemberId, 'm2');

      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(find.byType(VerticalDivider), findsNothing);
      expect(find.text('Chi tiết thành viên'), findsNothing);

      await t.tap(find.text('Nguyễn Khắc Cường').first);
      await t.pumpAndSettle();
      expect(find.byType(VerticalDivider), findsOneWidget);
      await t.tap(find.byTooltip('Đóng'));
      await t.pumpAndSettle();
      expect(find.byType(VerticalDivider), findsNothing);
    },
  );

  testWidgets(
    '1180x820 SpaceHubScreen Dong ho: toolbar 2 hang gon, Enter mo chi tiet va giu panel khi doi 360',
    (t) async {
      setViewport(t, const Size(1180, 820));
      final state = createState(t);
      await pumpHost(t, state, const SpaceHubScreen(), const ValueKey('gen-1180'));

      final segBar = find.byType(HubSegmentedBar<GenealogyViewMode>);
      expect(t.getSize(segBar).width, lessThanOrEqualTo(420));
      final searchField = find.widgetWithText(TextField, 'Tìm tên');
      final searchBox = find
          .ancestor(of: searchField, matching: find.byType(Container))
          .first;
      expect(t.getSize(searchBox).width, lessThanOrEqualTo(360));

      await t.enterText(searchField, 'Trần Thị Mai');
      await t.pumpAndSettle();
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();

      final divX = t.getRect(find.byType(VerticalDivider)).left;
      expect(t.getRect(find.text('Chi tiết thành viên')).left, greaterThan(divX));
      final panelMaterial = find
          .ancestor(
            of: find.text('Chi tiết thành viên'),
            matching: find.byType(Material),
          )
          .first;
      expect(t.getSize(panelMaterial).width, 360.0);
      final egoBtn = find.text('Tâm 360°');
      expect(t.getRect(egoBtn).left, greaterThan(divX));

      await t.ensureVisible(egoBtn);
      await t.pumpAndSettle();
      await t.tap(egoBtn);
      await t.pumpAndSettle();
      expect(find.byType(EgoNetworkGraphWidget), findsOneWidget);
      expect(find.byType(VerticalDivider), findsOneWidget);
      final egoCenter = find
          .ancestor(of: find.text('TRUNG TÂM'), matching: find.byType(HubClickable))
          .first;
      final egoCursor = t.widget<MouseRegion>(
        find.descendant(of: egoCenter, matching: find.byType(MouseRegion)).first,
      );
      expect(egoCursor.cursor, SystemMouseCursors.click);
    },
  );

  testWidgets(
    '1440x900 GenealogyDualView: xoa thanh vien trong panel phai, xac nhan dialog tu dong dong panel va xoa khoi cay',
    (t) async {
      setViewport(t, const Size(1440, 900));
      final state = createState(t);
      await pumpHost(
        t,
        state,
        GenealogyDualView(state: state.genealogy),
        const ValueKey('gen-delete-1440'),
      );

      expect(state.genealogy.findMember('m4'), isNotNull);
      await t.tap(find.text('Nguyễn Khắc Cường').first);
      await t.pumpAndSettle();

      final divFinder = find.byType(VerticalDivider);
      expect(divFinder, findsOneWidget);
      final divX = t.getRect(divFinder).left;
      expect(t.getRect(find.text('Chi tiết thành viên')).left, greaterThan(divX));

      // Xoá nằm trong "Thêm" (sheet), không chiếm một nút riêng.
      final moreBtn = find.text('Thêm');
      expect(moreBtn, findsOneWidget);
      expect(t.getRect(moreBtn).left, greaterThan(divX));

      await t.ensureVisible(moreBtn);
      await t.pumpAndSettle();
      await t.tap(moreBtn);
      await t.pumpAndSettle();
      await t.tap(find.text('Xoá khỏi gia phả'));
      await t.pumpAndSettle();

      expect(find.text('Xóa hồ sơ thành viên?'), findsOneWidget);
      await t.tap(find.text('Xoá vĩnh viễn'));
      await t.pumpAndSettle();

      expect(find.byType(VerticalDivider), findsNothing);
      expect(find.text('Chi tiết thành viên'), findsNothing);
      expect(state.genealogy.findMember('m4'), isNull);
      expect(find.text('Nguyễn Khắc Cường'), findsNothing);
    },
  );

  testWidgets(
    '390x844 giu goi y cham, khong co thanh zoom va bam thanh vien mo BottomSheet co HubSheetHandle',
    (t) async {
      setViewport(t, const Size(390, 844));
      final state = createState(t);
      await pumpHost(t, state, GenealogyDualView(state: state.genealogy), const ValueKey('gen-390'));

      expect(find.text('Chạm vào người để xem'), findsOneWidget);
      expect(find.byTooltip('Thu nhỏ'), findsNothing);
      expect(find.byTooltip('Đặt giữa'), findsNothing);
      expect(find.byTooltip('Phóng to'), findsNothing);

      await t.tap(find.text('Nguyễn Khắc Cường').first);
      await t.pumpAndSettle();

      expect(find.byType(VerticalDivider), findsNothing);
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.byType(HubSheetHandle), findsOneWidget);
    },
  );

  // L-008 #3: tu 840px the gia pha rong hon, ten hien du tren mot dong.
  Finder inTree(Finder f) => find.descendant(of: find.byType(PatrilinealTreeWidget), matching: f);

  double cardWidth(WidgetTester t, String name) => t
      .getSize(find.ancestor(of: inTree(find.text(name)).first, matching: find.byType(HubClickable)).first)
      .width;

  void expectNoTruncation(WidgetTester t, Type graph) {
    final paragraphs = t.renderObjectList<RenderParagraph>(
      find.descendant(of: find.byType(graph), matching: find.byType(RichText)),
    );
    expect(paragraphs, isNotEmpty);
    for (final p in paragraphs) {
      expect(p.didExceedMaxLines, isFalse, reason: 'bi cat: "${p.text.toPlainText()}"');
    }
  }

  for (final size in const [Size(1440, 900), Size(1180, 820)]) {
    testWidgets('${size.width.toInt()}: the gia pha rong ${PatrilinealTreeWidget.wideCardWidth.toInt()}px, ten khong bi cat, co tooltip ten day du',
        (t) async {
      setViewport(t, size);
      final state = createState(t);
      await pumpHost(t, state, GenealogyDualView(state: state.genealogy), ValueKey('gen-wide-$size'));

      expect(t.widget<PatrilinealTreeWidget>(find.byType(PatrilinealTreeWidget)).wideCards, isTrue);
      expect(cardWidth(t, 'Nguyễn Khắc Cường'), 244.0);
      expectNoTruncation(t, PatrilinealTreeWidget);
      for (final name in ['Nguyễn Khắc Khởi', 'Nguyễn Khắc Trưởng', 'Nguyễn Khắc Cường', 'Trần Thị Mai']) {
        final tip = find.ancestor(of: inTree(find.text(name)).first, matching: find.byType(Tooltip)).first;
        expect(t.widget<Tooltip>(tip).message, name);
      }

      await t.tap(find.text('Mạng lưới 360°').first);
      await t.pumpAndSettle();
      expect(t.widget<EgoNetworkGraphWidget>(find.byType(EgoNetworkGraphWidget)).wideCards, isTrue);
      expectNoTruncation(t, EgoNetworkGraphWidget);
      expect(
        find.descendant(of: find.byType(EgoNetworkGraphWidget), matching: find.byType(Tooltip)),
        findsWidgets,
      );
    });
  }

  testWidgets('390x844: the gia pha giu 192px va khong them Tooltip', (t) async {
    setViewport(t, const Size(390, 844));
    final state = createState(t);
    await pumpHost(t, state, GenealogyDualView(state: state.genealogy), const ValueKey('gen-390-cards'));

    expect(t.widget<PatrilinealTreeWidget>(find.byType(PatrilinealTreeWidget)).wideCards, isFalse);
    expect(cardWidth(t, 'Nguyễn Khắc Cường'), 192.0);
    expect(inTree(find.byType(Tooltip)), findsNothing);
  });

  for (final large in [false, true]) {
    testWidgets('ten that dai "Nguyễn Thị Phương Thảo" vua mot dong o the cay va the vong ngoai (largeText=$large)',
        (t) async {
      setViewport(t, const Size(1440, 900));
      const members = [
        ClanMember(id: 'r', name: 'Nguyễn Văn Hùng', relation: 'Ông', branch: 'Chi 1', generation: 1),
        ClanMember(
          id: 'c',
          name: 'Nguyễn Thị Phương Thảo',
          relation: 'Con gái',
          branch: 'Chi 1',
          generation: 2,
          parentId: 'r',
          side: 'SELF',
        ),
      ];
      final cases = <(Widget, double)>[
        (
          PatrilinealTreeWidget(members: members, wideCards: true, largeText: large, selectedMemberId: 'c'),
          large ? 272.0 : 244.0,
        ),
        (
          EgoNetworkGraphWidget(members: members, egoMemberId: 'r', wideCards: true, largeText: large, selectedMemberId: 'c'),
          large ? 188.0 : 176.0,
        ),
      ];
      for (final (graph, width) in cases) {
        await t.pumpWidget(MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(body: SingleChildScrollView(child: Center(child: graph))),
        ));
        final name = find.descendant(of: find.byType(graph.runtimeType), matching: find.text('Nguyễn Thị Phương Thảo'));
        expect(t.getSize(find.ancestor(of: name, matching: find.byType(HubClickable)).first).width, width);
        expectNoTruncation(t, graph.runtimeType);
      }
    });
  }
}
