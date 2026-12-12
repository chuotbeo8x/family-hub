import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child) => MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(body: ListView(children: [child])),
    );

void main() {
  testWidgets('Vuốt sang trái chạy việc xoá, dòng trượt về chỗ cũ', (t) async {
    var deleted = 0;
    var read = 0;
    await t.pumpWidget(_host(HubListRow(
      title: 'Hoá đơn điện',
      icon: Icons.receipt,
      swipeId: 'a',
      swipeLeft: HubRowSwipe(label: 'Xoá', icon: Icons.delete, danger: true, onAction: () => deleted++),
      swipeRight: HubRowSwipe(label: 'Đã đọc', icon: Icons.done, onAction: () => read++),
    )));

    await t.drag(find.text('Hoá đơn điện'), const Offset(-500, 0));
    await t.pumpAndSettle();
    expect(deleted, 1);
    expect(read, 0);
    // Danh sách mới quyết định bỏ dòng; ở đây dòng vẫn còn.
    expect(find.text('Hoá đơn điện'), findsOneWidget);

    await t.drag(find.text('Hoá đơn điện'), const Offset(500, 0));
    await t.pumpAndSettle();
    expect(read, 1);
    expect(deleted, 1);
  });

  testWidgets('Vuốt ngắn không chạy việc gì', (t) async {
    var deleted = 0;
    await t.pumpWidget(_host(HubListRow(
      title: 'Ghi chú',
      icon: Icons.note,
      swipeId: 'b',
      swipeLeft: HubRowSwipe(label: 'Xoá', icon: Icons.delete, danger: true, onAction: () => deleted++),
    )));
    await t.drag(find.text('Ghi chú'), const Offset(-40, 0));
    await t.pumpAndSettle();
    expect(deleted, 0);
  });

  testWidgets('Nhấn giữ mở bảng thao tác có đủ các việc vuốt', (t) async {
    var deleted = 0;
    await t.pumpWidget(_host(HubListRow(
      title: 'Việc nhà',
      icon: Icons.task,
      swipeId: 'c',
      swipeLeft: HubRowSwipe(label: 'Xoá', icon: Icons.delete, danger: true, onAction: () => deleted++),
      swipeRight: HubRowSwipe(label: 'Xong', icon: Icons.done, onAction: () {}),
    )));
    await t.longPress(find.text('Việc nhà'));
    await t.pumpAndSettle();
    expect(find.text('Xong'), findsOneWidget);
    expect(find.text('Xoá'), findsOneWidget);
    await t.tap(find.text('Xoá'));
    await t.pumpAndSettle();
    expect(deleted, 1);
  });

  testWidgets('Chế độ Người cao tuổi không có vuốt', (t) async {
    final state = FamilyHubState(storage: MemoryKeyValueStore());
    state.toggleSeniorMode(true);
    addTearDown(state.dispose);
    var deleted = 0;
    await t.pumpWidget(FamilyHubScope(
      state: state,
      child: _host(HubListRow(
        title: 'Thuốc',
        icon: Icons.medication,
        swipeId: 'd',
        swipeLeft: HubRowSwipe(label: 'Xoá', icon: Icons.delete, danger: true, onAction: () => deleted++),
      )),
    ));
    expect(find.byType(Dismissible), findsNothing);
    await t.drag(find.text('Thuốc'), const Offset(-500, 0));
    await t.pumpAndSettle();
    expect(deleted, 0);
  });
}
