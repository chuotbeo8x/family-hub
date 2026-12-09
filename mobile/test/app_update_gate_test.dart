import 'dart:async';

import 'package:family_hub/core/cloud/app_update_policy.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/widgets/app_update_gate.dart';
import 'package:family_hub/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> cfg(Object? android, [Object? web]) => {
      'minBuild': {'android': android, 'web': web},
    };

void main() {
  group('đọc số bản tối thiểu', () {
    test('thiếu, sai kiểu, không dương thì 0 (không chặn)', () {
      expect(minBuildFor(null, UpdatePlatform.android), 0);
      expect(minBuildFor({}, UpdatePlatform.android), 0);
      expect(minBuildFor({'minBuild': 5}, UpdatePlatform.android), 0);
      expect(minBuildFor(cfg('5'), UpdatePlatform.android), 0);
      expect(minBuildFor(cfg(-2), UpdatePlatform.android), 0);
      expect(minBuildFor(cfg(2.5), UpdatePlatform.android), 0);
      expect(minBuildFor(cfg(7, 4), UpdatePlatform.android), 7);
      expect(minBuildFor(cfg(7, 4), UpdatePlatform.web), 4);
      // Firestore web có thể trả số nguyên dưới dạng double.
      expect(minBuildFor(cfg(7.0), UpdatePlatform.android), 7);
    });

    test('số bản đang chạy', () {
      expect(parseBuildNumber('12'), 12);
      expect(parseBuildNumber(' 3 '), 3);
      expect(parseBuildNumber(''), isNull);
      expect(parseBuildNumber('0'), isNull);
      expect(parseBuildNumber('1.0.0'), isNull);
    });

    test('chỉ chặn khi bản đang chạy thấp hơn số tối thiểu', () {
      final p = AppUpdatePolicy(
        platform: UpdatePlatform.android,
        currentBuild: 5,
        config: const Stream.empty(),
        openUpdate: () async {},
      );
      expect(p.requiresUpdate(null), isFalse);
      expect(p.requiresUpdate(cfg(0)), isFalse);
      expect(p.requiresUpdate(cfg(5)), isFalse);
      expect(p.requiresUpdate(cfg(4)), isFalse);
      expect(p.requiresUpdate(cfg(6)), isTrue);
      // Số của web không chặn app Android.
      expect(p.requiresUpdate(cfg(0, 99)), isFalse);
    });
  });

  group('màn chặn', () {
    late StreamController<Map<String, dynamic>?> ctrl;
    late int opened;

    AppUpdatePolicy policy(UpdatePlatform platform) => AppUpdatePolicy(
          platform: platform,
          currentBuild: 5,
          config: ctrl.stream,
          openUpdate: () async => opened++,
        );

    Widget host(AppUpdatePolicy? p) => MaterialApp(
          builder: (context, child) => AppUpdateGate(policy: p, child: child!),
          home: const Scaffold(body: Text('Trang chính')),
        );

    setUp(() {
      ctrl = StreamController<Map<String, dynamic>?>.broadcast();
      opened = 0;
    });
    tearDown(() => ctrl.close());

    // Sự kiện của luồng tới sau một khung hình: bơm hai lần cho chắc.
    Future<void> emit(WidgetTester t, Map<String, dynamic>? data) async {
      ctrl.add(data);
      await t.pump();
      await t.pump();
    }

    final screen = find.byKey(const ValueKey('update_required_screen'));

    testWidgets('Android: chặn khi số tối thiểu tăng, bấm mở Google Play, gỡ chặn khi hạ số',
        (t) async {
      await t.pumpWidget(host(policy(UpdatePlatform.android)));
      expect(find.text('Trang chính'), findsOneWidget);

      await emit(t, null);
      expect(screen, findsNothing);

      await emit(t, cfg(6));
      expect(screen, findsOneWidget);
      expect(find.text('Trang chính'), findsNothing);
      expect(find.text('Cần cập nhật app'), findsOneWidget);
      await t.tap(find.text('Mở Google Play'));
      await t.pumpAndSettle();
      expect(opened, 1);

      await emit(t, cfg(5));
      expect(screen, findsNothing);
      expect(find.text('Trang chính'), findsOneWidget);
    });

    testWidgets('web: nút tải lại trang', (t) async {
      await t.pumpWidget(host(policy(UpdatePlatform.web)));
      await emit(t, cfg(99, 8));
      expect(find.text('Đã có bản mới'), findsOneWidget);
      await t.tap(find.text('Tải lại trang'));
      await t.pumpAndSettle();
      expect(opened, 1);
    });

    testWidgets('lỗi đọc cấu hình: giữ nguyên, không chặn oan', (t) async {
      await t.pumpWidget(host(policy(UpdatePlatform.android)));
      ctrl.addError(Exception('mất mạng'));
      await t.pump();
      expect(screen, findsNothing);
      expect(find.text('Trang chính'), findsOneWidget);
    });

    testWidgets('không có chính sách (không Firebase, iOS, máy tính): không kiểm',
        (t) async {
      await t.pumpWidget(host(null));
      expect(find.text('Trang chính'), findsOneWidget);
      expect(ctrl.hasListener, isFalse);
    });

    testWidgets('app thật: màn chặn che cả màn chào và app', (t) async {
      await t.pumpWidget(FamilyHubApp(
        initialState: FamilyHubState.sample(),
        showIntro: true,
        updatePolicy: policy(UpdatePlatform.android),
      ));
      await emit(t, cfg(9));
      expect(screen, findsOneWidget);
      expect(find.text('Cần cập nhật app'), findsOneWidget);
      // Màn chào tự chạy hết giờ của nó, không để lại hẹn giờ dở.
      await t.pump(const Duration(seconds: 3));
    });
  });
}
