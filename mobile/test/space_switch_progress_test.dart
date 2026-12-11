import 'dart:async';

import 'package:family_hub/app/space_switch_progress.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<BuildContext> pumpHost(WidgetTester t) async {
    late BuildContext ctx;
    await t.pumpWidget(MaterialApp(
      home: Builder(builder: (c) {
        ctx = c;
        return const Scaffold(body: SizedBox.shrink());
      }),
    ));
    return ctx;
  }

  testWidgets('bấm đổi nhà: hộp chờ hiện ngay, xong thì tự đóng', (t) async {
    final ctx = await pumpHost(t);
    final done = Completer<void>();
    var finished = false;

    unawaited(runSpaceSwitchWithProgress(
      ctx,
      title: 'Nhà Ngoại',
      action: () => done.future,
    ).then((_) => finished = true));
    await t.pump();

    // Chưa có trả lời từ máy chủ mà hộp chờ đã hiện.
    expect(find.byKey(const ValueKey('space_switch_progress')), findsOneWidget);
    expect(find.textContaining('Nhà Ngoại'), findsOneWidget);
    expect(finished, isFalse);

    done.complete();
    await t.pumpAndSettle();

    expect(find.byKey(const ValueKey('space_switch_progress')), findsNothing);
    expect(finished, isTrue);
  });

  testWidgets('đổi nhà lỗi: hộp chờ vẫn đóng và lỗi được báo lên', (t) async {
    final ctx = await pumpHost(t);
    Object? caught;

    unawaited(runSpaceSwitchWithProgress(
      ctx,
      title: 'Nhà Ngoại',
      action: () async => throw StateError('mất mạng'),
    ).catchError((Object e) {
      caught = e;
    }));
    await t.pumpAndSettle();

    expect(find.byKey(const ValueKey('space_switch_progress')), findsNothing);
    expect(caught, isA<StateError>());
  });
}
