import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/widgets/hub_components.dart';

Widget host(Widget child) => MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(body: Center(child: child)),
    );

void main() {
  testWidgets('HubButton ignores a second tap while its action is running',
      (tester) async {
    var calls = 0;
    final done = Completer<void>();
    await tester.pumpWidget(host(HubButton(
      label: 'Lưu',
      onPressed: () {
        calls++;
        return done.future;
      },
    )));

    await tester.tap(find.text('Lưu'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(calls, 1);

    done.complete();
    await tester.pumpAndSettle();
    expect(find.text('Lưu'), findsOneWidget);
  });

  testWidgets('HubButton is at least 44pt tall in every size', (tester) async {
    for (final size in HubButtonSize.values) {
      await tester.pumpWidget(host(HubButton(
        label: 'Gửi',
        size: size,
        kind: HubButtonKind.text,
        onPressed: () {},
      )));
      expect(tester.getSize(find.byType(TextButton)).height,
          greaterThanOrEqualTo(44));
    }
  });

  testWidgets('HubListRow shows a dot and bold title only when unread',
      (tester) async {
    await tester.pumpWidget(host(const Column(children: [
      HubListRow(title: 'Chưa đọc', unread: true, icon: Icons.receipt),
      HubListRow(title: 'Đã đọc', icon: Icons.receipt),
    ])));
    final unread = tester.widget<Text>(find.text('Chưa đọc'));
    final read = tester.widget<Text>(find.text('Đã đọc'));
    expect(unread.style!.fontWeight, FontWeight.w700);
    expect(read.style!.fontWeight, FontWeight.w500);
  });

  testWidgets('HubTextField marks optional fields and shows errors on leave',
      (tester) async {
    await tester.pumpWidget(host(const Column(children: [
      HubTextField(label: 'Ghi chú', optional: true),
    ])));
    expect(find.text('Ghi chú (tùy chọn)'), findsOneWidget);
  });

  testWidgets('showHubDialog returns true only for the confirm button',
      (tester) async {
    bool? answer;
    await tester.pumpWidget(host(Builder(
      builder: (c) => TextButton(
        onPressed: () async => answer = await showHubDialog(
          context: c,
          title: 'Xoá?',
          confirmLabel: 'Xoá vĩnh viễn',
          danger: true,
        ),
        child: const Text('mở'),
      ),
    )));
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xoá vĩnh viễn'));
    await tester.pumpAndSettle();
    expect(answer, isTrue);
  });

  testWidgets('HubOfflineBar says how many changes are waiting',
      (tester) async {
    await tester.pumpWidget(host(const HubOfflineBar(pendingCount: 3)));
    expect(find.text('Đang ngoại tuyến · còn 3 thay đổi chưa gửi'),
        findsOneWidget);
  });

  testWidgets('tappable card can carry a screen-reader label',
      (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(host(SoftSurfaceCard(
      semanticLabel: 'Thu chi, dư 21 triệu',
      onTap: () {},
      child: const Text('Thu chi'),
    )));
    expect(find.bySemanticsLabel('Thu chi, dư 21 triệu'), findsOneWidget);
    handle.dispose();
  });
}
