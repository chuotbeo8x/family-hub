import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_family_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:family_hub/features/senior/presentation/emergency_card.dart';
import 'package:family_hub/features/today/presentation/today_screen.dart';
import 'package:family_hub/main.dart';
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
        detailPane: const Focus(
          autofocus: true,
          child: Text('Chi tiet 1440'),
        ),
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

    testWidgets(
        'cung cap dung HubLayoutScope.maybeWidthOf o nhanh 1 cot va 2 cot trai/phai',
        (t) async {
      // 1 cot tai 390x844 -> availableWidth = 390.
      double? listScope;
      double? detailScope;
      setViewport(t, const Size(390, 844));
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HubListDetail(
              listBuilder: (ctx, isSplit) {
                listScope = HubLayoutScope.maybeWidthOf(ctx);
                return const SizedBox.shrink();
              },
              detailPane: Builder(
                builder: (ctx) {
                  detailScope = HubLayoutScope.maybeWidthOf(ctx);
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        ),
      );
      expect(listScope, 390.0);
      expect(detailScope, isNull);

      // 2 cot tai 1180x820 doc lap -> trai 340, phai 1180 - 340 - 1 = 839.
      listScope = null;
      detailScope = null;
      setViewport(t, const Size(1180, 820));
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HubListDetail(
              listBuilder: (ctx, isSplit) {
                listScope = HubLayoutScope.maybeWidthOf(ctx);
                return const SizedBox.shrink();
              },
              detailPane: Builder(
                builder: (ctx) {
                  detailScope = HubLayoutScope.maybeWidthOf(ctx);
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        ),
      );
      expect(listScope, 340.0);
      expect(detailScope, 1180.0 - 340.0 - 1.0);

      // 2 cot tai 1440x900 doc lap -> trai 380, phai 1440 - 380 - 1 = 1059.
      listScope = null;
      detailScope = null;
      setViewport(t, const Size(1440, 900));
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HubListDetail(
              listBuilder: (ctx, isSplit) {
                listScope = HubLayoutScope.maybeWidthOf(ctx);
                return const SizedBox.shrink();
              },
              detailPane: Builder(
                builder: (ctx) {
                  detailScope = HubLayoutScope.maybeWidthOf(ctx);
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        ),
      );
      expect(listScope, 380.0);
      expect(detailScope, 1440.0 - 380.0 - 1.0);
    });

    testWidgets(
        'khong overflow khi splitBreakpoint tuy bien nho hon expandedListWidth (300 tai 320px)',
        (t) async {
      double? leftScope;
      double? rightScope;
      setViewport(t, const Size(390, 844));
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 320,
                height: 500,
                child: HubListDetail(
                  splitBreakpoint: 300,
                  listBuilder: (ctx, isSplit) {
                    leftScope = HubLayoutScope.maybeWidthOf(ctx);
                    return Container(
                      key: const Key('clamped-list-pane'),
                      child: const Text('Danh sach hep'),
                    );
                  },
                  detailPane: Builder(
                    builder: (ctx) {
                      rightScope = HubLayoutScope.maybeWidthOf(ctx);
                      return const SizedBox.shrink();
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      expect(t.takeException(), isNull);
      expect(t.getSize(find.byKey(const Key('clamped-list-pane'))).width, 319.0);
      expect(leftScope, 319.0);
      expect(rightScope, 0.0);
    });

    testWidgets(
        'nhan Tab trong HubListDetail di chuyen duoc ra widget ben ngoai, khong bi nhot',
        (t) async {
      setViewport(t, const Size(1180, 820));
      final sidebarFocus = FocusNode();
      final listFocus = FocusNode();
      final detailFocus = FocusNode();
      addTearDown(() {
        sidebarFocus.dispose();
        listFocus.dispose();
        detailFocus.dispose();
      });

      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                SizedBox(
                  width: 220,
                  child: OutlinedButton(
                    focusNode: sidebarFocus,
                    onPressed: () {},
                    child: const Text('Sidebar'),
                  ),
                ),
                Expanded(
                  child: HubListDetail(
                    onCloseDetail: () {},
                    listBuilder: (_, __) => OutlinedButton(
                      focusNode: listFocus,
                      autofocus: true,
                      onPressed: () {},
                      child: const Text('Nut danh sach'),
                    ),
                    detailPane: OutlinedButton(
                      focusNode: detailFocus,
                      onPressed: () {},
                      child: const Text('Nut chi tiet'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      expect(listFocus.hasPrimaryFocus, isTrue);

      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      expect(detailFocus.hasPrimaryFocus, isTrue);

      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      expect(sidebarFocus.hasPrimaryFocus, isTrue);
    });

    testWidgets(
        'thay doi onCloseDetail giua null va non-null khong remount hay mat chu dang nhap',
        (t) async {
      setViewport(t, const Size(1180, 820));
      var showDetail = false;
      late StateSetter updateParent;

      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                updateParent = setState;
                return HubListDetail(
                  listBuilder: (_, __) => const _StatefulListInput(),
                  detailPane: showDetail ? const Text('Chi tiet moi') : null,
                  onCloseDetail: showDetail
                      ? () => setState(() => showDetail = false)
                      : null,
                );
              },
            ),
          ),
        ),
      );

      await t.enterText(find.byKey(const Key('list-search-input')), 'Gia ky');
      await t.pump();
      expect(find.text('Gia ky'), findsOneWidget);

      updateParent(() => showDetail = true);
      await t.pump();
      expect(find.text('Chi tiet moi'), findsOneWidget);
      final afterOpen = t.widget<TextField>(
        find.byKey(const Key('list-search-input')),
      );
      expect(afterOpen.controller?.text, 'Gia ky');

      updateParent(() => showDetail = false);
      await t.pump();
      final afterClose = t.widget<TextField>(
        find.byKey(const Key('list-search-input')),
      );
      expect(afterClose.controller?.text, 'Gia ky');
    });
  });

  group('showHubAdaptiveSheet', () {
    Future<void> openSheet(
      WidgetTester t, {
      required Size viewport,
      double dialogMaxWidth = 520,
      double sheetMaxWidth = HubBreakpoints.maxFormWidth,
      bool barrierDismissible = true,
      Widget? child,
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
                    sheetMaxWidth: sheetMaxWidth,
                    barrierDismissible: barrierDismissible,
                    builder: (_) =>
                        child ??
                        const SizedBox(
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

    testWidgets(
        '800x600 va 820x1180 voi dialogMaxWidth=420 bi gioi han <= 420, va sheetMaxWidth=700 bi kep tran <= 560',
        (t) async {
      for (final size in [const Size(800, 600), const Size(820, 1180)]) {
        await openSheet(t, viewport: size, dialogMaxWidth: 420);
        expect(find.byType(BottomSheet), findsOneWidget, reason: '$size');
        expect(
          t.getSize(find.byKey(const Key('adaptive-sheet-body'))).width,
          lessThanOrEqualTo(420.0),
          reason: 'dialogMaxWidth=420 at $size',
        );
        Navigator.of(t.element(find.byType(BottomSheet))).pop();
        await t.pumpAndSettle();

        await openSheet(t, viewport: size, sheetMaxWidth: 700);
        expect(find.byType(BottomSheet), findsOneWidget, reason: '$size');
        expect(
          t.getSize(find.byKey(const Key('adaptive-sheet-body'))).width,
          lessThanOrEqualTo(560.0),
          reason: 'sheetMaxWidth=700 clamped at $size',
        );
        Navigator.of(t.element(find.byType(BottomSheet))).pop();
        await t.pumpAndSettle();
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

    testWidgets(
        '1180x820: Dialog chi co Text dong duoc bang Esc, Dialog co TextField(autofocus: true) giu focus',
        (t) async {
      // Dialog chi co Text (khong co nut/TextField).
      await openSheet(
        t,
        viewport: const Size(1180, 820),
        child: const Padding(
          padding: EdgeInsets.all(16),
          child: Text('Chi co chu'),
        ),
      );
      expect(find.byType(Dialog), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);

      // Dialog co TextField(autofocus: true).
      final inputFocus = FocusNode();
      final inputCtrl = TextEditingController();
      addTearDown(() {
        inputFocus.dispose();
        inputCtrl.dispose();
      });
      await openSheet(
        t,
        viewport: const Size(1180, 820),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            key: const Key('dialog-autofocus-input'),
            controller: inputCtrl,
            focusNode: inputFocus,
            autofocus: true,
          ),
        ),
      );
      expect(find.byType(Dialog), findsOneWidget);
      expect(inputFocus.hasPrimaryFocus, isTrue);

      // Khi dang composing IME trong Dialog -> Esc khong duoc dong Dialog.
      inputCtrl.value = const TextEditingValue(
        text: 'an',
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange(start: 0, end: 2),
      );
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);

      // Het composing -> Esc dong Dialog binh thuong.
      inputCtrl.value = const TextEditingValue(
        text: 'an',
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange.empty,
      );
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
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

  group('Fallback unbounded width (Minor #1)', () {
    testWidgets(
        'HubContentFrame, HubListDetail va HubPage trong SingleChildScrollView ngang khong loi va dung fallback',
        (t) async {
      // HubContentFrame trong SingleChildScrollView ngang + HubLayoutScope(640).
      setViewport(t, const Size(1180, 820));
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HubLayoutScope(
              availableWidth: 640,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: HubContentFrame(
                  maxWidth: 720,
                  child: Container(
                    key: const Key('unbounded-content-frame'),
                    height: 80,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(t.takeException(), isNull);
      expect(
        t.getSize(find.byKey(const Key('unbounded-content-frame'))).width,
        640.0,
      );

      // HubListDetail trong SingleChildScrollView ngang + HubLayoutScope(1000).
      double? unboundedLeftScope;
      double? unboundedRightScope;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HubLayoutScope(
              availableWidth: 1000,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: HubListDetail(
                  listBuilder: (ctx, isSplit) {
                    unboundedLeftScope = HubLayoutScope.maybeWidthOf(ctx);
                    return Container(
                      key: const Key('unbounded-list-pane'),
                      child: const Text('Danh sach'),
                    );
                  },
                  detailPane: Builder(
                    builder: (ctx) {
                      unboundedRightScope = HubLayoutScope.maybeWidthOf(ctx);
                      return const Text('Chi tiet');
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(t.takeException(), isNull);
      expect(
        t.getSize(find.byKey(const Key('unbounded-list-pane'))).width,
        340.0,
      );
      expect(unboundedLeftScope, 340.0);
      expect(unboundedRightScope, 1000.0 - 340.0 - 1.0);

      // HubPage trong SingleChildScrollView ngang + HubLayoutScope(960).
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HubLayoutScope(
              availableWidth: 960,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: HubPage(
                  children: [
                    Container(
                      key: const Key('unbounded-hub-page-item'),
                      height: 80,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      expect(t.takeException(), isNull);
      final pageItemRect =
          t.getRect(find.byKey(const Key('unbounded-hub-page-item')));
      expect(pageItemRect.width, 720.0);
      expect(pageItemRect.left, (960.0 - 720.0) / 2);

      // HubListDetail 1 cot trong SingleChildScrollView ngang + HubLayoutScope(500).
      double? singleScope;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HubLayoutScope(
              availableWidth: 500,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: HubListDetail(
                  listBuilder: (ctx, isSplit) {
                    singleScope = HubLayoutScope.maybeWidthOf(ctx);
                    return Container(
                      key: const Key('unbounded-single-pane'),
                      child: const Text('Danh sach 1 cot'),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
      expect(t.takeException(), isNull);
      expect(singleScope, 500.0);
      expect(
        t.getSize(find.byKey(const Key('unbounded-single-pane'))).width,
        500.0,
      );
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

    testWidgets(
        'HubClickable reset _hovered ve false khi chuyen sang onTap: null luc dang hover',
        (t) async {
      var enabled = true;
      late StateSetter updateState;

      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: StatefulBuilder(
                builder: (context, setState) {
                  updateState = setState;
                  return HubClickable(
                    borderRadius: HubRadius.smAll,
                    onTap: enabled ? () {} : null,
                    child: const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text('Nut hover'),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );

      final gesture = await t.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await gesture.moveTo(t.getCenter(find.text('Nut hover')));
      await t.pump();

      final hoveredFg = t
          .widget<AnimatedContainer>(
            find.descendant(
              of: find.byType(HubClickable),
              matching: find.byType(AnimatedContainer),
            ),
          )
          .foregroundDecoration as BoxDecoration?;
      expect(hoveredFg?.color?.a, greaterThan(0));

      // Chuyen sang disabled khi con tro van o ben trong.
      updateState(() => enabled = false);
      await t.pump();
      final disabledFg = t
          .widget<AnimatedContainer>(
            find.descendant(
              of: find.byType(HubClickable),
              matching: find.byType(AnimatedContainer),
            ),
          )
          .foregroundDecoration as BoxDecoration?;
      expect(disabledFg?.color, Colors.transparent);

      // Di chuyen chuot ra ngoai khi dang disabled, sau do bat lai: khong bi ket hover.
      await gesture.moveTo(Offset.zero);
      await t.pump();
      updateState(() => enabled = true);
      await t.pump();
      final reenabledFg = t
          .widget<AnimatedContainer>(
            find.descendant(
              of: find.byType(HubClickable),
              matching: find.byType(AnimatedContainer),
            ),
          )
          .foregroundDecoration as BoxDecoration?;
      expect(reenabledFg?.color, Colors.transparent);
    });

    testWidgets('HubEscShortcut bat phim Escape goi onEscape va bo qua KeyRepeat/KeyUp',
        (t) async {
      var escapeCount = 0;
      await t.pumpWidget(
        MaterialApp(
          home: HubEscShortcut(
            onEscape: () => escapeCount++,
            child: const Focus(
              autofocus: true,
              child: Text('Khung'),
            ),
          ),
        ),
      );

      await t.sendKeyDownEvent(LogicalKeyboardKey.escape);
      await t.pump();
      expect(escapeCount, 1);

      await t.sendKeyRepeatEvent(LogicalKeyboardKey.escape);
      await t.pump();
      expect(escapeCount, 1);

      await t.sendKeyUpEvent(LogicalKeyboardKey.escape);
      await t.pump();
      expect(escapeCount, 1);
    });

    testWidgets(
        'TextField(autofocus: true) trong HubEscShortcut giu focus va IME composing chan Esc',
        (t) async {
      final controller = TextEditingController();
      final focusNode = FocusNode();
      var escaped = false;
      addTearDown(() {
        controller.dispose();
        focusNode.dispose();
      });

      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HubEscShortcut(
              onEscape: () => escaped = true,
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                autofocus: true,
              ),
            ),
          ),
        ),
      );

      expect(focusNode.hasPrimaryFocus, isTrue);

      // Mo trang thai composing IME tieng Viet -> Esc khong duoc kich hoat onEscape.
      controller.value = const TextEditingValue(
        text: 'an',
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange(start: 0, end: 2),
      );
      await t.pump();

      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pump();
      expect(escaped, isFalse);

      // Khi het composing -> Esc kich hoat onEscape.
      controller.value = const TextEditingValue(
        text: 'an',
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange.empty,
      );
      await t.pump();

      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pump();
      expect(escaped, isTrue);
    });
  });

  group('_FamilyHubShell thich ung', () {
    FamilyHubState createShellState({
      bool isExploreMode = false,
      bool showSosButton = true,
      bool showPrivacyButton = true,
    }) {
      final state = FamilyHubState.sample(
        storage: MemoryKeyValueStore(),
        alarmService: MockLocalAlarmService(),
        isExploreMode: isExploreMode,
      );
      state.updateAppSettings(
        state.appSettings.copyWith(
          showSosButton: showSosButton,
          showPrivacyButtonOnAppBar: showPrivacyButton,
        ),
      );
      addTearDown(state.dispose);
      return state;
    }

    CloudServices createShellCloud(WidgetTester t, FamilyHubState state) {
      final store = MemoryKeyValueStore();
      final auth = FakeAuthService();
      final remote = MemoryRemoteStore.client(MemoryBackend(), 'shell_test_dev');
      final sync = SyncEngine(
        state: state,
        remote: remote,
        local: store,
        deviceId: 'shell_test_dev',
      );
      final family = CloudFamilyService(
        remote: remote,
        state: state,
        sync: sync,
      );
      addTearDown(() {
        sync.stop();
      });
      return CloudServices(auth: auth, family: family, sync: sync);
    }

    Finder insideLeftRegion(WidgetTester t, Finder base, double maxRight) {
      final matched = <Element>{};
      for (final el in base.evaluate()) {
        final box = el.renderObject;
        if (box is RenderBox && box.hasSize) {
          final center = box.localToGlobal(box.size.center(Offset.zero));
          if (center.dx < maxRight) matched.add(el);
        }
      }
      return find.byElementPredicate(matched.contains);
    }

    testWidgets(
        '390x844 (compact): giu bottom dock (caption 12px) va AppBar day du, khong co thanh ben',
        (t) async {
      setViewport(t, const Size(390, 844));
      final state = createShellState();
      final unread = state.totalUnreadInboxCount;
      expect(unread, greaterThan(0));

      await t.pumpWidget(FamilyHubApp(initialState: state));
      await t.pumpAndSettle();

      expect(t.takeException(), isNull);
      expect(find.byType(HubAdaptiveScaffold), findsOneWidget);
      expect(find.byType(AppBar), findsOneWidget);

      // Khong co thanh ben trai -> TodayScreen bat dau tai x = 0 va scope = 390.
      final todayRect = t.getRect(find.byType(TodayScreen));
      expect(todayRect.left, 0.0);
      expect(
        HubLayoutScope.maybeWidthOf(t.element(find.byType(TodayScreen))),
        390.0,
      );

      // AppBar giu nguyen space pill, chuong Hop thu + badge, Cai dat, Rieng tu, SOS.
      final spacePillFinder = find.text(state.spaceTitle);
      expect(spacePillFinder, findsOneWidget);
      expect(t.getRect(spacePillFinder).top, lessThan(80.0));
      expect(find.byTooltip('Hộp thư & Thông báo'), findsOneWidget);
      expect(find.text(unread > 99 ? '99+' : '$unread'), findsWidgets);
      expect(find.byTooltip('Cài đặt'), findsOneWidget);
      expect(find.byTooltip('Ẩn số tiền và số điện thoại'), findsOneWidget);
      expect(find.byType(SosHeaderButton), findsOneWidget);

      // Bottom dock nam o day (y > 740) va nhan dung HubFontSize.caption (12px).
      final dockTodayFinder = find.byWidgetPredicate((w) {
        if (w is! Text || w.data != 'Hôm nay') return false;
        return true;
      });
      final dockMatches = dockTodayFinder.evaluate().toList();
      final bottomMatches = dockMatches.where((el) {
        final box = el.renderObject;
        if (box is! RenderBox || !box.hasSize) return false;
        return box.localToGlobal(Offset.zero).dy > 740.0;
      }).toList();
      expect(bottomMatches, hasLength(1));
      final bottomText = bottomMatches.first.widget as Text;
      expect(bottomText.style?.fontSize, HubFontSize.caption);
    });

    testWidgets(
        '800x600 va 820x1180 (medium): rail 96px chu 13px + AppBar, availableWidth = width - 96',
        (t) async {
      for (final size in [const Size(800, 600), const Size(820, 1180)]) {
        setViewport(t, size);
        final state = createShellState();

        await t.pumpWidget(FamilyHubApp(initialState: state));
        await t.pumpAndSettle();

        expect(t.takeException(), isNull, reason: '$size');
        expect(find.byType(HubAdaptiveScaffold), findsOneWidget, reason: '$size');
        expect(find.byType(AppBar), findsOneWidget, reason: '$size');
        expect(find.text('GIỮ NẾP NHÀ · NỐI DÒNG HỌ'), findsNothing, reason: '$size');

        final expectedBodyWidth = size.width - HubBreakpoints.compactRailWidth;
        expect(
          t.getRect(find.byType(TodayScreen)).left,
          HubBreakpoints.compactRailWidth,
          reason: '$size',
        );
        expect(
          HubLayoutScope.maybeWidthOf(t.element(find.byType(TodayScreen))),
          expectedBodyWidth,
          reason: '$size',
        );

        // Nhan trong rail rong 96px dung fontSize 13px.
        final railToday = insideLeftRegion(
          t,
          find.text('Hôm nay'),
          HubBreakpoints.compactRailWidth,
        );
        expect(railToday, findsOneWidget, reason: '$size');
        expect(t.widget<Text>(railToday).style?.fontSize, 13.0, reason: '$size');

        // Noi dung tab khong bi co thanh 624px.
        final filterRect = t.getRect(find.byType(HubSpaceFilterBar));
        expect(
          filterRect.width,
          expectedBodyWidth - HubSpacing.md * 2,
          reason: '$size',
        );
      }
    });

    testWidgets(
        '1180x820 (expanded) va 1440x900 (large): an AppBar, sidebar 220/240px du nut va banner, availableWidth dung chuan',
        (t) async {
      for (final scenario in [
        (size: const Size(1180, 820), sidebarWidth: 220.0),
        (size: const Size(1440, 900), sidebarWidth: 240.0),
      ]) {
        setViewport(t, scenario.size);
        final state = createShellState(isExploreMode: true);
        state.setActingMember(state.spaceSettings(AppSpace.family).members.first.id);
        state.setCloudSessionExpired(true);
        final cloud = createShellCloud(t, state);
        final unread = state.totalUnreadInboxCount;
        final unreadLabel = unread > 99 ? '99+' : '$unread';

        await t.pumpWidget(FamilyHubApp(initialState: state, cloud: cloud));
        await t.pumpAndSettle();

        expect(t.takeException(), isNull, reason: '${scenario.size}');
        expect(find.byType(HubAdaptiveScaffold), findsOneWidget);
        expect(find.byType(AppBar), findsNothing, reason: '${scenario.size}');

        final expectedBodyWidth = scenario.size.width - scenario.sidebarWidth;
        expect(
          t.getRect(find.byType(TodayScreen)).left,
          scenario.sidebarWidth,
          reason: '${scenario.size}',
        );
        expect(
          HubLayoutScope.maybeWidthOf(t.element(find.byType(TodayScreen))),
          expectedBodyWidth,
          reason: '${scenario.size}',
        );

        // Noi dung TodayScreen tren man rong dung maxWidth 1160 va can giua can doi ben phai sidebar.
        final wideBodyFinder = find.byKey(const Key('today-wide-body'));
        expect(wideBodyFinder, findsOneWidget, reason: '${scenario.size}');
        final wideBodyRect = t.getRect(wideBodyFinder);
        expect(
          wideBodyRect.width,
          math.min(
            expectedBodyWidth - HubSpacing.md * 2,
            HubBreakpoints.maxWideContentWidth,
          ),
          reason: '${scenario.size}',
        );
        expect(
          (wideBodyRect.left - scenario.sidebarWidth) -
              (scenario.size.width - wideBodyRect.right),
          closeTo(0.0, 0.01),
          reason: '${scenario.size}',
        );

        // Thanh ben hien thi day du brand, khong gian, 4 muc chinh, Hop thu + badge, Cai dat, Rieng tu, SOS.
        expect(
          insideLeftRegion(
            t,
            find.bySemanticsLabel('Gia Ký, giữ nếp nhà, nối dòng họ'),
            scenario.sidebarWidth,
          ),
          findsOneWidget,
        );
        expect(
          insideLeftRegion(t, find.text(state.spaceTitle), scenario.sidebarWidth),
          findsOneWidget,
        );
        // Ô không gian ghi loại không gian dưới tên (không còn 3 nút riêng).
        expect(
          insideLeftRegion(
            t,
            find.text(state.activeSpace.shortLabel),
            scenario.sidebarWidth,
          ),
          findsWidgets,
          reason: '${scenario.size}',
        );
        for (final navLabel in [
          'Hôm nay',
          'Lịch',
          'Sổ tay',
          state.spaceHubNavLabel,
        ]) {
          expect(
            insideLeftRegion(t, find.text(navLabel), scenario.sidebarWidth),
            findsWidgets,
            reason: '$navLabel at ${scenario.size}',
          );
        }
        expect(
          insideLeftRegion(
            t,
            find.byTooltip('Hộp thư & Thông báo'),
            scenario.sidebarWidth,
          ),
          findsOneWidget,
        );
        expect(
          insideLeftRegion(t, find.text(unreadLabel), scenario.sidebarWidth),
          findsOneWidget,
        );
        expect(
          insideLeftRegion(t, find.byTooltip('Cài đặt'), scenario.sidebarWidth),
          findsOneWidget,
        );
        expect(
          insideLeftRegion(
            t,
            find.byTooltip('Ẩn số tiền và số điện thoại'),
            scenario.sidebarWidth,
          ),
          findsOneWidget,
        );
        expect(
          insideLeftRegion(
            t,
            find.byType(SosHeaderButton),
            scenario.sidebarWidth,
          ),
          findsOneWidget,
        );

        // Ca 3 banner van hien thi day du o phan than ben phai.
        expect(find.text('Bạn đang xem thử dữ liệu mẫu'), findsOneWidget);
        expect(find.byType(SessionExpiredBanner), findsOneWidget);
        expect(
          find.text('Đang xem như ${state.actingDisplayName}'),
          findsOneWidget,
        );
      }
    });

    testWidgets(
        '1180x820 & 1440x900: HubPage trong HubAdaptiveScaffold dat dung 720px can giua, khong bi bop 624px',
        (t) async {
      for (final scenario in [
        (size: const Size(1180, 820), sidebarWidth: 220.0),
        (size: const Size(1440, 900), sidebarWidth: 240.0),
      ]) {
        setViewport(t, scenario.size);
        const itemKey = Key('adaptive-shell-hub-page-item');
        await t.pumpWidget(
          MaterialApp(
            home: HubAdaptiveScaffold(
              expandedSidebar: SizedBox(width: scenario.sidebarWidth),
              body: HubPage(
                children: [Container(key: itemKey, height: 80)],
              ),
            ),
          ),
        );

        final rect = t.getRect(find.byKey(itemKey));
        expect(rect.width, 720.0, reason: '${scenario.size}');
        final expectedMargin =
            (scenario.size.width - scenario.sidebarWidth - 720.0) / 2;
        expect(rect.left - scenario.sidebarWidth, expectedMargin);
        expect(scenario.size.width - rect.right, expectedMargin);
      }
    });

    testWidgets(
        '1180x820: bam chuyen tab, chuyen khong gian, bat/tat Rieng tu, mo SpacePicker va tuan thu guard Dong ho',
        (t) async {
      setViewport(t, const Size(1180, 820));
      final state = createShellState();

      await t.pumpWidget(FamilyHubApp(initialState: state));
      await t.pumpAndSettle();

      // Chuyen 4 tab qua thanh ben.
      await t.tap(insideLeftRegion(t, find.text('Lịch'), 220.0));
      await t.pumpAndSettle();
      expect(state.currentTabIndex, 1);

      await t.tap(insideLeftRegion(t, find.text('Sổ tay'), 220.0));
      await t.pumpAndSettle();
      expect(state.currentTabIndex, 2);

      final familyNavInSidebar = insideLeftRegion(t, find.text('Gia đình'), 220.0);
      await t.tap(familyNavInSidebar.last);
      await t.pumpAndSettle();
      expect(state.currentTabIndex, 3);

      await t.tap(insideLeftRegion(t, find.text('Hôm nay'), 220.0));
      await t.pumpAndSettle();
      expect(state.currentTabIndex, 0);

      // Chuyen khong gian Ca nhan -> Dong ho qua o chon khong gian.
      Future<void> pickSpace(AppSpace sp) async {
        await t.tap(insideLeftRegion(t, find.text(state.spaceTitle), 220.0).first);
        await t.pumpAndSettle();
        await t.tap(find.byIcon(sp.icon).last);
        await t.pumpAndSettle();
      }

      await pickSpace(AppSpace.personal);
      expect(state.activeSpace, AppSpace.personal);
      expect(state.spaceHubNavLabel, 'Cá nhân');

      await pickSpace(AppSpace.clan);
      expect(state.activeSpace, AppSpace.clan);
      expect(state.spaceHubNavLabel, 'Dòng họ');

      // Bat che do Rieng tu qua thanh ben.
      await t.tap(find.byTooltip('Ẩn số tiền và số điện thoại'));
      await t.pumpAndSettle();
      expect(state.isPrivacyMode, isTrue);
      expect(find.byTooltip('Tắt chế độ riêng tư'), findsOneWidget);

      // Bam ten khong gian hien tai mo hop chon khong gian.
      await t.tap(insideLeftRegion(t, find.text(state.spaceTitle), 220.0));
      await t.pumpAndSettle();
      expect(find.text('Chuyển không gian'), findsOneWidget);
      Navigator.of(t.element(find.text('Chuyển không gian'))).pop();
      await t.pumpAndSettle();

      expect(t.takeException(), isNull);
    });

    testWidgets(
        '1180x820: khi chua tham gia Dong ho (!hasClan), o chon khong gian co loi vao Dong ho',
        (t) async {
      setViewport(t, const Size(1180, 820));
      final noClanState = FamilyHubState(
        storage: MemoryKeyValueStore(),
        alarmService: MockLocalAlarmService(),
      )..completeOnboardingCreateNew(
          fullName: 'Lê Văn Nam',
          familyName: 'Nhà Nam',
        );
      addTearDown(noClanState.dispose);
      expect(noClanState.hasClan, isFalse);

      await t.pumpWidget(FamilyHubApp(initialState: noClanState));
      await t.pumpAndSettle();

      await t.tap(
          insideLeftRegion(t, find.text(noClanState.spaceTitle), 220.0).first);
      await t.pumpAndSettle();
      expect(noClanState.activeSpace, AppSpace.family);
      expect(find.text('Chuyển không gian'), findsOneWidget);
      expect(
        find.text('Chưa vào dòng họ nào. Nhập mã mời hoặc tạo mới.'),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    });

    testWidgets('1180x520 (man thap): sidebar khong overflow RenderFlex',
        (t) async {
      setViewport(t, const Size(1180, 520));
      final state = createShellState();

      await t.pumpWidget(FamilyHubApp(initialState: state));
      await t.pumpAndSettle();

      expect(t.takeException(), isNull);
      expect(find.byType(AppBar), findsNothing);
    });
  });
}

class _StatefulListInput extends StatefulWidget {
  const _StatefulListInput();

  @override
  State<_StatefulListInput> createState() => _StatefulListInputState();
}

class _StatefulListInputState extends State<_StatefulListInput> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: const Key('list-search-input'),
      controller: _controller,
    );
  }
}
