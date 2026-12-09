import 'package:family_hub/admin/admin_api.dart';
import 'package:family_hub/admin/admin_app.dart';
import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Trang quản trị chưa đăng nhập không gọi máy chủ; lệnh nào tới là lạ.
class _NoCallAdminApi implements AdminApi {
  @override
  Future<Map<String, dynamic>> run(String action,
          [Map<String, dynamic> a = const {}]) async =>
      throw AdminFailure('Không mong gọi $action');
}

/// Chữ do Flutter tự vẽ phải là tiếng Việt, không còn tiếng Anh.
void _expectVietnamese(WidgetTester t) {
  final ctx = t.element(find.byType(Scaffold).first);
  expect(Localizations.localeOf(ctx), const Locale('vi'));
  final m = MaterialLocalizations.of(ctx);
  expect(m.copyButtonLabel, isNot('Copy'));
  expect(m.pasteButtonLabel, isNot('Paste'));
  expect(m.cancelButtonLabel, isNot('Cancel'));
  expect(m.backButtonTooltip, isNot('Back'));
}

void main() {
  testWidgets('app chính: chữ hệ thống là tiếng Việt', (t) async {
    await t.pumpWidget(FamilyHubApp(initialState: FamilyHubState.sample()));
    await t.pump();
    _expectVietnamese(t);
  });

  testWidgets('trang quản trị: chữ hệ thống là tiếng Việt', (t) async {
    await t.pumpWidget(AdminApp(auth: FakeAuthService(), api: _NoCallAdminApi()));
    await t.pump();
    _expectVietnamese(t);
  });

  testWidgets('bộ chọn ngày hiện nút tiếng Việt', (t) async {
    await t.pumpWidget(FamilyHubApp(initialState: FamilyHubState.sample()));
    await t.pump();
    final ctx = t.element(find.byType(Scaffold).first);
    showDatePicker(
      context: ctx,
      firstDate: DateTime(2026),
      lastDate: DateTime(2027),
      initialDate: DateTime(2026, 12, 9),
    );
    await t.pumpAndSettle();
    expect(find.text('Cancel'), findsNothing);
    expect(find.text(MaterialLocalizations.of(ctx).cancelButtonLabel),
        findsOneWidget);
  });
}
