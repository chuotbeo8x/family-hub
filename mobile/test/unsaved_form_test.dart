import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/widgets/hub_components.dart';

void main() {
  Future<void> open(WidgetTester t) async {
    await t.pumpWidget(FamilyHubScope(
      state: FamilyHubState(),
      child: MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () {
                  final ctrl = TextEditingController(text: 'Cũ');
                  var pick = 1;
                  openFullScreenForm(
                    context: ctx,
                    title: 'Sửa thử',
                    onSave: (_, __) => true,
                    builder: (_, setForm) => [
                      TextField(controller: ctrl),
                      TextButton(onPressed: () => setForm(() => pick++), child: Text('Chọn $pick')),
                    ],
                  );
                },
                child: const Text('Mở'),
              ),
            ),
          ),
        ),
      ),
    ));
    await t.tap(find.text('Mở'));
    await t.pumpAndSettle();
  }

  testWidgets('untouched form closes without asking', (t) async {
    await open(t);
    await t.tap(find.byType(CloseButton));
    await t.pumpAndSettle();
    expect(find.text('Bỏ thay đổi?'), findsNothing);
    expect(find.text('Mở'), findsOneWidget);
  });

  testWidgets('typed text asks before leaving; Ở lại keeps the form', (t) async {
    await open(t);
    await t.enterText(find.byType(TextField), 'Mới');
    await t.tap(find.byType(CloseButton));
    await t.pumpAndSettle();
    expect(find.text('Bỏ thay đổi?'), findsOneWidget);
    await t.tap(find.text('Ở lại'));
    await t.pumpAndSettle();
    expect(find.text('Sửa thử'), findsOneWidget);
    await t.tap(find.byType(CloseButton));
    await t.pumpAndSettle();
    await t.tap(find.text('Bỏ thay đổi'));
    await t.pumpAndSettle();
    expect(find.text('Mở'), findsOneWidget);
  });

  testWidgets('a choice made on the form also asks; saving does not', (t) async {
    await open(t);
    await t.tap(find.text('Chọn 1'));
    await t.pump();
    await t.tap(find.byType(CloseButton));
    await t.pumpAndSettle();
    expect(find.text('Bỏ thay đổi?'), findsOneWidget);
    await t.tap(find.text('Ở lại'));
    await t.pumpAndSettle();
    await t.tap(find.text('Lưu'));
    await t.pumpAndSettle();
    expect(find.text('Bỏ thay đổi?'), findsNothing);
    expect(find.text('Mở'), findsOneWidget);
  });
}
