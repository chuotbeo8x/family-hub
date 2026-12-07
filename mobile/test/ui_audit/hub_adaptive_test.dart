import 'dart:ui' show PointerDeviceKind;

import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  void setViewport(WidgetTester t, Size size) {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1.0;
    addTearDown(() {
      t.view.resetPhysicalSize();
      t.view.resetDevicePixelRatio();
    });
  }

  group('HubBreakpoints & hubWindowClassOf', () {
    test('phan loai dung 4 muc cua so theo chuan Material 3', () {
      expect(HubBreakpoints.medium, 600.0);
      expect(HubBreakpoints.expanded, 840.0);
      expect(HubBreakpoints.large, 1200.0);
      expect(HubBreakpoints.maxFormWidth, 560.0);
      expect(HubBreakpoints.maxWideContentWidth, 1160.0);
      expect(HubBreakpoints.compactRailWidth, 96.0);
      expect(HubBreakpoints.expandedSidebarWidth, 220.0);
      expect(HubBreakpoints.largeSidebarWidth, 240.0);

      for (final w in [0.0, 390.0, 599.9]) {
        expect(hubWindowClassOf(w), HubWindowClass.compact, reason: 'width=$w');
      }
      for (final w in [600.0, 800.0, 820.0, 839.9]) {
        expect(hubWindowClassOf(w), HubWindowClass.medium, reason: 'width=$w');
      }
      for (final w in [840.0, 1180.0, 1199.9]) {
        expect(hubWindowClassOf(w), HubWindowClass.expanded, reason: 'width=$w');
      }
      for (final w in [1200.0, 1440.0]) {
        expect(hubWindowClassOf(w), HubWindowClass.large, reason: 'width=$w');
      }
    });
  });

  group('HubWindowContext', () {
    Future<void> expectContextAt(
      WidgetTester t,
      Size size, {
      required HubWindowClass expectedClass,
      required bool compact,
      required bool mediumOrWider,
      required bool split,
      required bool dialogOverlay,
      required bool large,
    }) async {
      setViewport(t, size);
      late HubWindowClass gotClass;
      late bool gotCompact;
      late bool gotMediumOrWider;
      late bool gotSplit;
      late bool gotDialogOverlay;
      late bool gotLarge;

      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              gotClass = context.hubWindowClass;
              gotCompact = context.isCompactWindow;
              gotMediumOrWider = context.isMediumOrWider;
              gotSplit = context.hubUsesSplitView;
              gotDialogOverlay = context.hubUsesDialogOverlay;
              gotLarge = context.isLargeWindow;
              return const SizedBox();
            },
          ),
        ),
      );

      expect(gotClass, expectedClass);
      expect(gotCompact, compact);
      expect(gotMediumOrWider, mediumOrWider);
      expect(gotSplit, split);
      expect(gotDialogOverlay, dialogOverlay);
      expect(gotLarge, large);
    }

    testWidgets('390x844 la compact', (t) async {
      await expectContextAt(
        t,
        const Size(390, 844),
        expectedClass: HubWindowClass.compact,
        compact: true,
        mediumOrWider: false,
        split: false,
        dialogOverlay: false,
        large: false,
      );
    });

    testWidgets('800x600 la medium va khong dung dialog/split', (t) async {
      await expectContextAt(
        t,
        const Size(800, 600),
        expectedClass: HubWindowClass.medium,
        compact: false,
        mediumOrWider: true,
        split: false,
        dialogOverlay: false,
        large: false,
      );
    });

    testWidgets('820x1180 la medium va khong dung dialog/split', (t) async {
      await expectContextAt(
        t,
        const Size(820, 1180),
        expectedClass: HubWindowClass.medium,
        compact: false,
        mediumOrWider: true,
        split: false,
        dialogOverlay: false,
        large: false,
      );
    });

    testWidgets('840x820 la expanded va dung split/dialog', (t) async {
      await expectContextAt(
        t,
        const Size(840, 820),
        expectedClass: HubWindowClass.expanded,
        compact: false,
        mediumOrWider: true,
        split: true,
        dialogOverlay: true,
        large: false,
      );
    });

    testWidgets('1180x820 la expanded', (t) async {
      await expectContextAt(
        t,
        const Size(1180, 820),
        expectedClass: HubWindowClass.expanded,
        compact: false,
        mediumOrWider: true,
        split: true,
        dialogOverlay: true,
        large: false,
      );
    });

    testWidgets('1440x900 la large', (t) async {
      await expectContextAt(
        t,
        const Size(1440, 900),
        expectedClass: HubWindowClass.large,
        compact: false,
        mediumOrWider: true,
        split: true,
        dialogOverlay: true,
        large: true,
      );
    });
  });

  group('HubAdaptiveScaffold & HubLayoutScope', () {
    Widget buildShell({
      required ValueSetter<double?> onWidth,
      bool showAppBarOnExpanded = false,
      double railWidth = 96,
      double sidebarWidth = 220,
    }) {
      return MaterialApp(
        home: HubAdaptiveScaffold(
          appBar: AppBar(title: const Text('Tieu de AppBar')),
          bottomNavigationBar: const SizedBox(
            key: Key('bottom-dock'),
            height: 64,
            child: Text('Bottom Dock'),
          ),
          compactRail: SizedBox(
            key: const Key('compact-rail'),
            width: railWidth,
            child: const Text('Compact Rail'),
          ),
          expandedSidebar: SizedBox(
            key: const Key('expanded-sidebar'),
            width: sidebarWidth,
            child: const Text('Expanded Sidebar'),
          ),
          floatingActionButton: const FloatingActionButton(
            onPressed: null,
            child: Icon(Icons.add),
          ),
          showAppBarOnExpanded: showAppBarOnExpanded,
          body: Builder(
            builder: (context) {
              onWidth(HubLayoutScope.maybeWidthOf(context));
              return const Center(child: Text('Noi dung chinh'));
            },
          ),
        ),
      );
    }

    testWidgets('390x844 hien appBar, bottomDock, an rail/sidebar va width=390',
        (t) async {
      setViewport(t, const Size(390, 844));
      double? scopedWidth;
      await t.pumpWidget(buildShell(onWidth: (w) => scopedWidth = w));

      expect(find.text('Tieu de AppBar'), findsOneWidget);
      expect(find.byKey(const Key('bottom-dock')), findsOneWidget);
      expect(find.byKey(const Key('compact-rail')), findsNothing);
      expect(find.byKey(const Key('expanded-sidebar')), findsNothing);
      expect(find.text('Noi dung chinh'), findsOneWidget);
      expect(scopedWidth, 390.0);
    });

    testWidgets('820x1180 hien appBar + compactRail, an bottomDock, width=724',
        (t) async {
      setViewport(t, const Size(820, 1180));
      double? scopedWidth;
      await t.pumpWidget(buildShell(onWidth: (w) => scopedWidth = w));

      expect(find.text('Tieu de AppBar'), findsOneWidget);
      expect(find.byKey(const Key('compact-rail')), findsOneWidget);
      expect(find.byKey(const Key('bottom-dock')), findsNothing);
      expect(find.byKey(const Key('expanded-sidebar')), findsNothing);
      expect(scopedWidth, 820.0 - 96.0);
      final railRect = t.getRect(find.byKey(const Key('compact-rail')));
      final bodyRect = t.getRect(find.text('Noi dung chinh'));
      expect(railRect.left, 0);
      expect(bodyRect.left, greaterThanOrEqualTo(railRect.right));
    });

    testWidgets(
        '1180x820 hien expandedSidebar 220, an appBar mac dinh va width=960',
        (t) async {
      setViewport(t, const Size(1180, 820));
      double? scopedWidth;
      await t.pumpWidget(
        buildShell(onWidth: (w) => scopedWidth = w, sidebarWidth: 220),
      );

      expect(find.text('Tieu de AppBar'), findsNothing);
      expect(find.byKey(const Key('expanded-sidebar')), findsOneWidget);
      expect(find.byKey(const Key('compact-rail')), findsNothing);
      expect(find.byKey(const Key('bottom-dock')), findsNothing);
      expect(scopedWidth, 960.0);
    });

    testWidgets(
        '1440x900 hien expandedSidebar 240, co the hien appBar khi showAppBarOnExpanded=true, width=1200',
        (t) async {
      setViewport(t, const Size(1440, 900));
      double? scopedWidth;
      await t.pumpWidget(
        buildShell(
          onWidth: (w) => scopedWidth = w,
          sidebarWidth: 240,
          showAppBarOnExpanded: true,
        ),
      );

      expect(find.text('Tieu de AppBar'), findsOneWidget);
      expect(find.byKey(const Key('expanded-sidebar')), findsOneWidget);
      expect(find.byKey(const Key('compact-rail')), findsNothing);
      expect(find.byKey(const Key('bottom-dock')), findsNothing);
      expect(scopedWidth, 1200.0);
    });
  });

  group('HubContentFrame, HubPage va hubPagePadding', () {
    testWidgets(
        '1440x900 co compactRail 96px: HubContentFrame can giua vung 1344px dung 720px',
        (t) async {
      setViewport(t, const Size(1440, 900));
      const childKey = Key('content-frame-child');
      await t.pumpWidget(
        MaterialApp(
          home: HubAdaptiveScaffold(
            compactRail: const SizedBox(width: 96),
            expandedSidebar: const SizedBox(width: 96),
            body: HubContentFrame(
              maxWidth: 720,
              child: Container(key: childKey, height: 100),
            ),
          ),
        ),
      );

      final rect = t.getRect(find.byKey(childKey));
      expect(rect.width, 720.0);
      // Vung con lai bat dau tai x = 96, rong 1344 -> le trai va phai trong vung = (1344 - 720) / 2 = 312.
      expect(rect.left - 96.0, 312.0);
      expect(1440.0 - rect.right, 312.0);
    });

    testWidgets(
        '1440x900 co rail 96px: HubPage can giua vung 1344px dung 720px, khong lech tam hay co 624px',
        (t) async {
      setViewport(t, const Size(1440, 900));
      const itemKey = Key('hub-page-item');
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                const SizedBox(width: 96),
                Expanded(
                  child: HubPage(
                    children: [
                      Container(key: itemKey, height: 80),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      final rect = t.getRect(find.byKey(itemKey));
      expect(rect.width, 720.0);
      expect(rect.left - 96.0, 312.0);
      expect(1440.0 - rect.right, 312.0);
    });

    testWidgets(
        '820x1180 co rail 96px (vung 724px): HubPage dung le 16 (692px) khong bi co thanh 624px',
        (t) async {
      setViewport(t, const Size(820, 1180));
      const itemKey = Key('hub-page-item-820');
      late EdgeInsets resolvedPadding;

      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                const SizedBox(width: 96),
                Expanded(
                  child: HubLayoutScope(
                    availableWidth: 724,
                    child: Builder(
                      builder: (context) {
                        resolvedPadding = hubPagePadding(context);
                        return HubPage(
                          children: [
                            Container(key: itemKey, height: 80),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      expect(resolvedPadding.left, HubSpacing.md);
      expect(resolvedPadding.right, HubSpacing.md);
      final rect = t.getRect(find.byKey(itemKey));
      expect(rect.width, 724.0 - HubSpacing.md * 2);
      expect(rect.left - 96.0, HubSpacing.md);
    });

    testWidgets('390x844: hubPagePadding va HubPage giu nguyen le ngang 16',
        (t) async {
      setViewport(t, const Size(390, 844));
      const itemKey = Key('hub-page-item-390');
      late EdgeInsets padding;

      await t.pumpWidget(
        MaterialApp(
          home: HubAdaptiveScaffold(
            body: Builder(
              builder: (context) {
                padding = hubPagePadding(context);
                return HubPage(
                  children: [Container(key: itemKey, height: 80)],
                );
              },
            ),
          ),
        ),
      );

      expect(padding.left, HubSpacing.md);
      expect(padding.right, HubSpacing.md);
      final rect = t.getRect(find.byKey(itemKey));
      expect(rect.left, HubSpacing.md);
      expect(rect.width, 390.0 - HubSpacing.md * 2);
    });
  });

  group('HubListDetail', () {
    Future<void> pumpListDetail(
      WidgetTester t, {
      required Size viewport,
      double? sidebarWidth,
      Widget? detailPane,
      Widget? emptyDetail,
      bool forceSinglePane = false,
      VoidCallback? onCloseDetail,
      required ValueSetter<bool> onSplitSeen,
    }) async {
      setViewport(t, viewport);
      final listDetail = HubListDetail(
        detailPane: detailPane,
        emptyDetail: emptyDetail,
        forceSinglePane: forceSinglePane,
        onCloseDetail: onCloseDetail,
        listBuilder: (context, isSplit) {
          onSplitSeen(isSplit);
          return Container(
            key: const Key('list-pane'),
            alignment: Alignment.topLeft,
            child: const Text('Danh sach'),
          );
        },
      );

      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: sidebarWidth == null
                ? listDetail
                : Row(
                    children: [
                      SizedBox(width: sidebarWidth),
                      Expanded(child: listDetail),
                    ],
                  ),
          ),
        ),
      );
    }

    testWidgets('390x844, 800x600, 820x1180 va 900x800 trong sidebar 220px chi hien 1 cot',
        (t) async {
      for (final scenario in [
        (size: const Size(390, 844), sidebar: null),
        (size: const Size(800, 600), sidebar: null),
        (size: const Size(820, 1180), sidebar: null),
        (size: const Size(900, 800), sidebar: 220.0),
      ]) {
        bool? seenSplit;
        await pumpListDetail(
          t,
          viewport: scenario.size,
          sidebarWidth: scenario.sidebar,
          detailPane: const Text('Chi tiet'),
          emptyDetail: const Text('Chon mot muc'),
          onSplitSeen: (s) => seenSplit = s,
        );

        expect(seenSplit, isFalse, reason: '${scenario.size} sidebar=${scenario.sidebar}');
        expect(find.byKey(const Key('list-pane')), findsOneWidget);
        expect(find.byType(VerticalDivider), findsNothing);
        expect(find.text('Chi tiet'), findsNothing);
        expect(find.text('Chon mot muc'), findsNothing);
      }
    });

    testWidgets('840x820 doc lap hien 2 khung voi cot trai 340px + VerticalDivider',
        (t) async {
      bool? seenSplit;
      await pumpListDetail(
        t,
        viewport: const Size(840, 820),
        detailPane: const Text('Chi tiet 840'),
        onSplitSeen: (s) => seenSplit = s,
      );

      expect(seenSplit, isTrue);
      expect(t.getSize(find.byKey(const Key('list-pane'))).width, 340.0);
      expect(find.byType(VerticalDivider), findsOneWidget);
      expect(find.text('Chi tiet 840'), findsOneWidget);
    });

    testWidgets('1180x820 trong sidebar 220px (con 960) hien 2 khung voi cot trai 340px',
        (t) async {
      bool? seenSplit;
      await pumpListDetail(
        t,
        viewport: const Size(1180, 820),
        sidebarWidth: 220,
        detailPane: null,
        emptyDetail: const Text('Chua chon muc'),
        onSplitSeen: (s) => seenSplit = s,
      );

      expect(seenSplit, isTrue);
      expect(t.getSize(find.byKey(const Key('list-pane'))).width, 340.0);
      expect(find.byType(VerticalDivider), findsOneWidget);
      expect(find.text('Chua chon muc'), findsOneWidget);
    });

    testWidgets('1440x900 trong sidebar 240px (con 1200) hien 2 khung voi cot trai 380px va Esc goi onCloseDetail',
        (t) async {
      bool? seenSplit;
      var closed = false;
      await pumpListDetail(
        t,
        viewport: const Size(1440, 900),
        sidebarWidth: 240,
        detailPane: const Text('Chi tiet 1440'),
        onCloseDetail: () => closed = true,
        onSplitSeen: (s) => seenSplit = s,
      );

      expect(seenSplit, isTrue);
      expect(t.getSize(find.byKey(const Key('list-pane'))).width, 380.0);
      expect(find.byType(VerticalDivider), findsOneWidget);
      expect(find.text('Chi tiet 1440'), findsOneWidget);

      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pump();
      expect(closed, isTrue);
    });

    testWidgets('forceSinglePane=true ep 1 cot du dang o 1440x900', (t) async {
      bool? seenSplit;
      await pumpListDetail(
        t,
        viewport: const Size(1440, 900),
        detailPane: const Text('Chi tiet an'),
        forceSinglePane: true,
        onSplitSeen: (s) => seenSplit = s,
      );

      expect(seenSplit, isFalse);
      expect(find.byKey(const Key('list-pane')), findsOneWidget);
      expect(find.byType(VerticalDivider), findsNothing);
      expect(find.text('Chi tiet an'), findsNothing);
    });
  });

  group('showHubAdaptiveSheet', () {
    Future<void> openSheet(
      WidgetTester t, {
      required Size viewport,
      double dialogMaxWidth = 520,
      bool barrierDismissible = true,
    }) async {
      setViewport(t, viewport);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  showHubAdaptiveSheet<void>(
                    context: context,
                    dialogMaxWidth: dialogMaxWidth,
                    barrierDismissible: barrierDismissible,
                    builder: (_) => const SizedBox(
                      key: Key('adaptive-sheet-body'),
                      width: 1000,
                      height: 200,
                      child: Text('Noi dung sheet'),
                    ),
                  );
                },
                child: const Text('Mo sheet'),
              ),
            ),
          ),
        ),
      );

      await t.tap(find.text('Mo sheet'));
      await t.pumpAndSettle();
    }

    testWidgets('390x844 mo BottomSheet, khong mo Dialog/AlertDialog', (t) async {
      await openSheet(t, viewport: const Size(390, 844));
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Noi dung sheet'), findsOneWidget);
    });

    testWidgets('800x600 va 820x1180 mo BottomSheet gioi han <= 560px', (t) async {
      for (final size in [const Size(800, 600), const Size(820, 1180)]) {
        await openSheet(t, viewport: size);
        expect(find.byType(BottomSheet), findsOneWidget, reason: '$size');
        expect(find.byType(Dialog), findsNothing, reason: '$size');
        expect(find.byType(AlertDialog), findsNothing, reason: '$size');
        expect(
          t.getSize(find.byKey(const Key('adaptive-sheet-body'))).width,
          lessThanOrEqualTo(560.0),
          reason: '$size',
        );

        Navigator.of(t.element(find.byType(BottomSheet))).pop();
        await t.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing, reason: '$size');
      }
    });

    testWidgets('840x820, 1180x820 va 1440x900 mo Dialog (khong AlertDialog), <= dialogMaxWidth, Esc dong khi barrierDismissible=true',
        (t) async {
      for (final size in [
        const Size(840, 820),
        const Size(1180, 820),
        const Size(1440, 900),
      ]) {
        await openSheet(
          t,
          viewport: size,
          dialogMaxWidth: 480,
          barrierDismissible: true,
        );
        expect(find.byType(Dialog), findsOneWidget, reason: '$size');
        expect(find.byType(AlertDialog), findsNothing, reason: '$size');
        expect(find.byType(BottomSheet), findsNothing, reason: '$size');
        expect(
          t.getSize(find.byKey(const Key('adaptive-sheet-body'))).width,
          lessThanOrEqualTo(480.0),
          reason: '$size',
        );

        await t.sendKeyEvent(LogicalKeyboardKey.escape);
        await t.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing, reason: 'Esc closes at $size');
      }
    });

    testWidgets('1180x820 khong tu dong bang Esc khi barrierDismissible=false',
        (t) async {
      await openSheet(
        t,
        viewport: const Size(1180, 820),
        barrierDismissible: false,
      );
      expect(find.byType(Dialog), findsOneWidget);

      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
    });
  });

  group('HubClickable & HubEscShortcut', () {
    testWidgets('HubClickable co con tro click, Semantics button, kich hoat onTap va tinh trong suot',
        (t) async {
      var tapped = false;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: HubClickable(
                borderRadius: HubRadius.smAll,
                onTap: () => tapped = true,
                child: const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('Bam vao day'),
                ),
              ),
            ),
          ),
        ),
      );

      final mouseRegion = t.widget<MouseRegion>(
        find
            .descendant(
              of: find.byType(HubClickable),
              matching: find.byType(MouseRegion),
            )
            .first,
      );
      expect(mouseRegion.cursor, SystemMouseCursors.click);

      final semanticsFinder = find.descendant(
        of: find.byType(HubClickable),
        matching: find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.button == true,
        ),
      );
      expect(semanticsFinder, findsOneWidget);

      // Trang thai tinh khong hover: lop phu trong suot hoan toan.
      final decorated = t.widget<AnimatedContainer>(
        find.descendant(
          of: find.byType(HubClickable),
          matching: find.byType(AnimatedContainer),
        ),
      );
      final fg = decorated.foregroundDecoration as BoxDecoration?;
      expect(fg?.color, Colors.transparent);

      // Hover bang chuot tao lop phu nhe.
      final gesture = await t.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await gesture.moveTo(t.getCenter(find.text('Bam vao day')));
      await t.pump();
      final hovered = t.widget<AnimatedContainer>(
        find.descendant(
          of: find.byType(HubClickable),
          matching: find.byType(AnimatedContainer),
        ),
      );
      final fgHover = hovered.foregroundDecoration as BoxDecoration?;
      expect(fgHover?.color?.a, greaterThan(0));

      await t.tap(find.text('Bam vao day'));
      expect(tapped, isTrue);
    });

    testWidgets('HubEscShortcut bat phim Escape goi onEscape', (t) async {
      var escaped = false;
      await t.pumpWidget(
        MaterialApp(
          home: HubEscShortcut(
            onEscape: () => escaped = true,
            child: const Text('Khung'),
          ),
        ),
      );

      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pump();
      expect(escaped, isTrue);
    });
  });
}
