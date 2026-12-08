import 'dart:io';

import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/utils/hub_clock.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:family_hub/features/calendar/presentation/calendar_item_detail_sheet.dart';
import 'package:family_hub/features/calendar/presentation/calendar_screen.dart';
import 'package:family_hub/main.dart';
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

  FamilyHubState createSampleState(WidgetTester t) {
    hubNowOverride = () => DateTime(2026, 12, 7, 7, 30);
    addTearDown(() => hubNowOverride = null);
    final state = FamilyHubState.sample(
      storage: MemoryKeyValueStore(),
      alarmService: MockLocalAlarmService(),
    )..setTabIndex(1);
    addTearDown(state.dispose);
    return state;
  }

  Future<void> pumpApp(WidgetTester t, FamilyHubState state, Key key) async {
    await t.pumpWidget(
      FamilyHubApp(key: key, initialState: state),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }

  testWidgets(
    '1180x820 va 1440x900: Lich 2 cot, Thang 12 / 2026 hien du o trai, Qua han & Ngay o phai, nut inline',
    (t) async {
      for (final size in [const Size(1180, 820), const Size(1440, 900)]) {
        setViewport(t, size);
        final state = createSampleState(t);
        await pumpApp(t, state, ValueKey('cal-wide-$size'));

        final calFinder = find.byType(CalendarScreen);
        expect(calFinder, findsOneWidget, reason: '$size');
        expect(
          find.descendant(of: calFinder, matching: find.byType(HubListDetail)),
          findsOneWidget,
          reason: '$size',
        );
        final divFinder = find.descendant(
          of: calFinder,
          matching: find.byType(VerticalDivider),
        );
        expect(divFinder, findsOneWidget, reason: '$size');
        final divX = t.getRect(divFinder).left;

        expect(
          find.descendant(of: calFinder, matching: find.byType(FloatingActionButton)),
          findsNothing,
          reason: '$size',
        );

        await t.tap(find.descendant(of: calFinder, matching: find.text('Tháng')));
        await t.pumpAndSettle();

        final monthTitle = find.text('Tháng 12 / 2026');
        expect(monthTitle, findsOneWidget, reason: '$size');
        final titleRect = t.getRect(monthTitle);
        expect(titleRect.top, greaterThanOrEqualTo(0), reason: '$size');
        expect(titleRect.right, lessThan(divX), reason: '$size');

        final monthDay15 = find.descendant(
          of: calFinder,
          matching: find.text('15'),
        ).first;
        expect(t.getRect(monthDay15).right, lessThan(divX), reason: '$size');

        final addBtn = find.descendant(
          of: calFinder,
          matching: find.text('Thêm sự kiện'),
        );
        expect(addBtn, findsOneWidget, reason: '$size');
        expect(t.getRect(addBtn).right, lessThan(divX), reason: '$size');

        final overdueHeader = find.textContaining('Quá hạn (');
        expect(overdueHeader, findsOneWidget, reason: '$size');
        expect(t.getRect(overdueHeader).left, greaterThan(divX), reason: '$size');

        final dayHeader = find.text('Ngày 7/12/2026 (4)');
        expect(dayHeader, findsOneWidget, reason: '$size');
        expect(t.getRect(dayHeader).left, greaterThan(divX), reason: '$size');
      }
    },
  );

  testWidgets(
    '1440x900: bam the lich mo chi tiet ngay o cot phai, nut Dong tat card, o ngay dung con tro click',
    (t) async {
      setViewport(t, const Size(1440, 900));
      final state = createSampleState(t);
      await pumpApp(t, state, const ValueKey('cal-detail-1440'));

      final calFinder = find.byType(CalendarScreen);
      final divX = t
          .getRect(find.descendant(of: calFinder, matching: find.byType(VerticalDivider)))
          .left;

      final dayClickable = find
          .ancestor(
            of: find.descendant(of: calFinder, matching: find.text('10')).first,
            matching: find.byType(HubClickable),
          )
          .first;
      final dayMouseRegion = t.widget<MouseRegion>(
        find
            .descendant(
              of: dayClickable,
              matching: find.byType(MouseRegion),
            )
            .first,
      );
      expect(dayMouseRegion.cursor, SystemMouseCursors.click);

      const targetTitle = 'Thay lõi lọc nước RO số 1, 2, 3 ở bếp';
      final itemCard = find.descendant(
        of: calFinder,
        matching: find.text(targetTitle),
      ).first;
      expect(t.getRect(itemCard).left, greaterThan(divX));

      await t.tap(itemCard);
      await t.pumpAndSettle();

      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);

      final detailBody = find.byType(UnifiedCalendarItemDetailBody);
      expect(detailBody, findsOneWidget);
      expect(t.getRect(detailBody).left, greaterThan(divX));
      expect(
        find.descendant(
          of: detailBody,
          matching: find.text('Đánh dấu đã hoàn thành'),
        ),
        findsOneWidget,
      );

      await t.tap(find.descendant(of: detailBody, matching: find.text('Đánh dấu đã hoàn thành')));
      await t.pumpAndSettle();
      expect(find.byType(UnifiedCalendarItemDetailBody), findsOneWidget);
      expect(
        find.descendant(of: detailBody, matching: find.text('Đánh dấu chưa xong')),
        findsOneWidget,
      );

      await t.tap(find.descendant(of: detailBody, matching: find.byTooltip('Đóng')));
      await t.pumpAndSettle();
      expect(find.byType(UnifiedCalendarItemDetailBody), findsNothing);
    },
  );

  testWidgets(
    '1440x900: bam muc Qua han va danh dau hoan thanh cap nhat nut hoan tac tai cho trong panel phai',
    (t) async {
      setViewport(t, const Size(1440, 900));
      final state = createSampleState(t);
      await pumpApp(t, state, const ValueKey('cal-overdue-1440'));

      final calFinder = find.byType(CalendarScreen);
      final divX = t
          .getRect(find.descendant(of: calFinder, matching: find.byType(VerticalDivider)))
          .left;

      expect(find.textContaining('Quá hạn ('), findsOneWidget);
      const overdueTitle = 'Kỳ trả góp: Trả góp Đồng hồ thể thao cá nhân';
      final overdueCard = find.descendant(
        of: calFinder,
        matching: find.text(overdueTitle),
      );
      expect(overdueCard, findsOneWidget);
      expect(t.getRect(overdueCard).left, greaterThan(divX));

      await t.tap(overdueCard);
      await t.pumpAndSettle();

      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);

      final detailBody = find.byType(UnifiedCalendarItemDetailBody);
      expect(detailBody, findsOneWidget);
      expect(t.getRect(detailBody).left, greaterThan(divX));

      final confirmBtn = find.descendant(
        of: detailBody,
        matching: find.text('Xác nhận đã đóng kỳ này'),
      );
      expect(confirmBtn, findsOneWidget);

      await t.tap(confirmBtn);
      await t.pumpAndSettle();

      expect(find.byType(UnifiedCalendarItemDetailBody), findsOneWidget);
      expect(
        find.descendant(
          of: detailBody,
          matching: find.text('Hoàn tác kỳ này'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: detailBody,
          matching: find.text('Xác nhận đã đóng kỳ này'),
        ),
        findsNothing,
      );
    },
  );

  testWidgets(
    '1180x820 va 1440x900: thanh Loc lich kieu chip giong man Hom nay, bam chip loc theo khong gian',
    (t) async {
      for (final size in [const Size(1180, 820), const Size(1440, 900)]) {
        setViewport(t, size);
        final state = createSampleState(t);
        await pumpApp(t, state, ValueKey('cal-filter-$size'));

        final calFinder = find.byType(CalendarScreen);
        expect(
          find.descendant(of: calFinder, matching: find.text('Lọc lịch:')),
          findsOneWidget,
          reason: '$size',
        );
        expect(
          find.descendant(of: calFinder, matching: find.byType(HubSpaceFilterBar)),
          findsNothing,
          reason: '$size',
        );
        final bar = find.descendant(
          of: calFinder,
          matching: find.byType(HubWideSpaceFilterBar),
        );
        expect(bar, findsOneWidget, reason: '$size');
        expect(find.byTooltip('Tất cả lịch'), findsOneWidget, reason: '$size');
        expect(t.widget<HubWideSpaceFilterBar>(bar).selectedSpace, isNull);
        expect(find.text('Ngày 7/12/2026 (4)'), findsOneWidget, reason: '$size');

        // Nhãn và 4 chip nằm trên cùng một dòng
        final labelY = t.getCenter(find.descendant(of: bar, matching: find.text('Lọc lịch:'))).dy;
        final clanY = t.getCenter(find.descendant(of: bar, matching: find.text(AppSpace.clan.shortLabel))).dy;
        expect((clanY - labelY).abs(), lessThan(4), reason: '$size');

        await t.tap(find.descendant(
          of: bar,
          matching: find.text(AppSpace.personal.shortLabel),
        ));
        await t.pumpAndSettle();
        expect(
          t.widget<HubWideSpaceFilterBar>(bar).selectedSpace,
          AppSpace.personal,
          reason: '$size',
        );
        expect(find.text('Ngày 7/12/2026 (4)'), findsNothing, reason: '$size');

        await t.tap(find.descendant(of: bar, matching: find.text('Tất cả')));
        await t.pumpAndSettle();
        expect(t.widget<HubWideSpaceFilterBar>(bar).selectedSpace, isNull);
        expect(find.text('Ngày 7/12/2026 (4)'), findsOneWidget, reason: '$size');
      }
    },
  );

  testWidgets('390x844: giu 1 cot va hien FloatingActionButton', (t) async {
    setViewport(t, const Size(390, 844));
    final state = createSampleState(t);
    await pumpApp(t, state, const ValueKey('cal-mobile-390'));

    final calFinder = find.byType(CalendarScreen);
    expect(
      find.descendant(of: calFinder, matching: find.byType(VerticalDivider)),
      findsNothing,
    );
    expect(
      find.descendant(of: calFinder, matching: find.byType(HubSpaceFilterBar)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: calFinder, matching: find.byType(HubWideSpaceFilterBar)),
      findsNothing,
    );
    expect(
      find.descendant(of: calFinder, matching: find.byType(FloatingActionButton)),
      findsOneWidget,
    );
  });
}
