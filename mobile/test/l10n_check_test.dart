import 'dart:io';

import 'package:family_hub/core/l10n/app_locale.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../tool/check_l10n.dart';

void main() {
  test('các tệp ngôn ngữ có cùng bộ khoá và tham số với bản tiếng Việt', () {
    expect(checkArbFiles(Directory('lib/l10n')), isEmpty);
  });

  test('app lấy được chữ tiếng Việt khi không có BuildContext', () {
    expect(appL10n.commonClose, 'Đóng');
  });

  testWidgets('context.l10n dùng được cả khi MaterialApp thiếu tệp ngôn ngữ',
      (t) async {
    String? withDelegates;
    String? withoutDelegates;
    await t.pumpWidget(MaterialApp(
      locale: kAppLocale,
      supportedLocales: kAppSupportedLocales,
      localizationsDelegates: kAppLocalizationsDelegates,
      home: Builder(builder: (ctx) {
        withDelegates = ctx.l10n.commonClose;
        return const SizedBox();
      }),
    ));
    await t.pumpWidget(MaterialApp(
      home: Builder(builder: (ctx) {
        withoutDelegates = ctx.l10n.commonClose;
        return const SizedBox();
      }),
    ));
    expect(withDelegates, 'Đóng');
    expect(withoutDelegates, 'Đóng');
  });

  test('bắt câu tiếng Việt viết thẳng trong dòng code mới thêm', () {
    const diff = '''
diff --git a/lib/a.dart b/lib/a.dart
+++ b/lib/a.dart
@@ -10,0 +11,4 @@
+  label: 'Gửi ngay',
+  label: context.l10n.commonClose,
+  // Ghi chú tiếng Việt trong chú thích thì được.
+  name: 'Bà Hoa', // l10n-ignore
''';
    final problems = findHardcodedVietnamese(diff);
    expect(problems, hasLength(1));
    expect(problems.single, contains('lib/a.dart:11'));
    expect(problems.single, contains('Gửi ngay'));
  });

  test('bắt cả chữ tiếng Việt không dấu làm nhãn, không bắt tên trường', () {
    expect(looksVietnamese('Xong'), isTrue);
    expect(looksVietnamese(r'Th${item.date.month}'), isTrue);
    expect(looksVietnamese('Chi'), isTrue);
    expect(looksVietnamese('Gửi ngay'), isTrue);
    expect(looksVietnamese('task'), isFalse);
    expect(looksVietnamese('familyId'), isFalse);
    expect(looksVietnamese('Thursday'), isFalse);
    expect(looksVietnamese(r'w_${y}_$m'), isFalse);
  });

  test('tách đúng chữ trong dấu nháy, bỏ chú thích ngoài dấu nháy', () {
    expect(stringLiterals("f('a', \"b\") // 'c'"), ['a', 'b']);
    expect(stringLiterals("url('https://x.vn')"), ['https://x.vn']);
    expect(stringLiterals(r"t('it\'s')"), ["it's"]);
  });

  test('báo thiếu khoá và lệch tham số giữa hai tệp ngôn ngữ', () {
    final dir = Directory.systemTemp.createTempSync('arb');
    addTearDown(() => dir.deleteSync(recursive: true));
    File('${dir.path}/app_vi.arb').writeAsStringSync(
      '{"@@locale":"vi","a":"Có {n} việc","b":"Xong"}',
    );
    File('${dir.path}/app_en.arb').writeAsStringSync(
      '{"@@locale":"en","a":"{count} tasks","c":"Extra"}',
    );
    final problems = checkArbFiles(dir);
    expect(problems.any((p) => p.contains('thiếu khoá "b"')), isTrue);
    expect(problems.any((p) => p.contains('khoá "a" có tham số')), isTrue);
    expect(problems.any((p) => p.contains('khoá "c"')), isTrue);
  });

  test('chữ trong nhánh số nhiều không bị coi là tham số', () {
    final dir = Directory.systemTemp.createTempSync('arb');
    addTearDown(() => dir.deleteSync(recursive: true));
    File('${dir.path}/app_vi.arb').writeAsStringSync(
      '{"@@locale":"vi","a":"{count, plural, other{Nhắc trước {count} ngày}}"}',
    );
    File('${dir.path}/app_en.arb').writeAsStringSync(
      '{"@@locale":"en","a":"{count, plural, =1{Reminder {count} day before} '
      'other{Reminder {count} days before}}"}',
    );
    expect(checkArbFiles(dir), isEmpty);
  });
}
