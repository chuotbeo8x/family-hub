import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

extension TapBack on WidgetTester {
  /// Bấm nút quay lại trên thanh tiêu đề. Thay cho `pageBack()`: hàm đó tìm
  /// theo chữ tiếng Anh "Back", còn app đã hiện chữ hệ thống bằng tiếng Việt.
  Future<void> tapBack() => tap(find.byType(BackButton));
}
