import 'package:family_hub/core/services/sos_service.dart';
import 'package:family_hub/features/senior/presentation/sos_auto_call_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(WidgetTester t) async {
  await t.pumpWidget(const MaterialApp(
    home: Scaffold(body: SosAutoCallTile()),
  ));
  await t.pumpAndSettle();
}

void main() {
  tearDown(() {
    SosService.debugPermissionOverride = null;
    SosService.debugRequestOverride = null;
    SosService.debugOpenSettingsCount = 0;
  });

  testWidgets('máy không gọi thẳng được: không hiện gì', (t) async {
    await _pump(t);
    expect(find.byKey(const ValueKey('sos_auto_call_tile')), findsNothing);
  });

  testWidgets('đã cho quyền: báo Đã bật, không có nút', (t) async {
    SosService.debugPermissionOverride = CallPermissionState.granted;
    await _pump(t);
    expect(find.text('Tự gọi khi bấm SOS: Đã bật'), findsOneWidget);
    expect(find.byType(OutlinedButton), findsNothing);
  });

  testWidgets('chưa cho quyền: bấm Bật thì hỏi và chuyển sang Đã bật',
      (t) async {
    SosService.debugPermissionOverride = CallPermissionState.denied;
    SosService.debugRequestOverride = () => CallPermissionState.granted;
    await _pump(t);
    expect(find.text('Tự gọi khi bấm SOS: Chưa bật'), findsOneWidget);
    await t.tap(find.text('Bật'));
    await t.pumpAndSettle();
    expect(find.text('Tự gọi khi bấm SOS: Đã bật'), findsOneWidget);
    expect(SosService.debugOpenSettingsCount, 0);
  });

  testWidgets('máy đã chặn hẳn: mở Cài đặt Android, nút đổi thành Mở cài đặt',
      (t) async {
    SosService.debugPermissionOverride = CallPermissionState.denied;
    SosService.debugRequestOverride = () => CallPermissionState.blocked;
    await _pump(t);
    await t.tap(find.text('Bật'));
    await t.pumpAndSettle();
    expect(SosService.debugOpenSettingsCount, 1);
    expect(find.text('Mở cài đặt'), findsOneWidget);
    await t.tap(find.text('Mở cài đặt'));
    await t.pumpAndSettle();
    expect(SosService.debugOpenSettingsCount, 2);
  });
}
