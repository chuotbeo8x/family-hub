// Kiểm chữ đa ngôn ngữ của app. Chạy trong thư mục mobile/:
//
//   dart run tool/check_l10n.dart                 # chỉ kiểm các tệp .arb
//   dart run tool/check_l10n.dart --base origin/main
//
// 1. Mọi tệp lib/l10n/app_*.arb phải có đúng cùng bộ khoá và cùng tham số
//    ({ten}) với bản gốc tiếng Việt app_vi.arb.
// 2. Có --base: các dòng code mới thêm vào mobile/lib so với nhánh gốc không
//    được có câu tiếng Việt viết thẳng trong dấu nháy. Chữ cũ chưa chuyển thì
//    không bị bắt. Dòng nào cố ý giữ (ví dụ dữ liệu mẫu, tên riêng) thì thêm
//    chú thích `// l10n-ignore` ở cuối dòng.
//
// Có lỗi thì in ra và thoát với mã 1 để CI báo đỏ.
import 'dart:convert';
import 'dart:io';

const _arbDir = 'lib/l10n';
const _templateArb = 'app_vi.arb';
const _ignoreMarker = 'l10n-ignore';

/// Chữ cái chỉ tiếng Việt mới có (kèm dấu), đủ để nhận ra câu tiếng Việt.
final _vietnameseLetter = RegExp(
  '[àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡ'
  'ùúụủũưừứựửữỳýỵỷỹđ]',
  caseSensitive: false,
);

/// Chữ tiếng Việt không dấu hay làm nhãn nút, nhãn ô (viết hoa chữ đầu).
/// Không có dấu nên [_vietnameseLetter] không bắt được, ví dụ 'Xong', 'Thu',
/// 'Chi', 'Th${thang}'. Chỉ bắt khi cả chuỗi (bỏ phần `${...}`) đúng một chữ
/// trong danh sách, để không nhầm với tên trường, mã dữ liệu.
const _plainVietnameseWords = {
  'Xong', 'Thu', 'Chi', 'Huy', 'Luu', 'Sua', 'Xoa', 'Them', 'Gui', 'Ghim',
  'Dong', 'Th', 'Ngay', 'Thang', 'Tuan', 'Tim', 'Chon', 'Nhac', 'Mo',
};

/// Chuỗi là chữ tiếng Việt viết thẳng: có chữ cái kèm dấu, hoặc cả chuỗi là
/// một chữ không dấu trong [_plainVietnameseWords].
bool looksVietnamese(String literal) {
  if (_vietnameseLetter.hasMatch(literal)) return true;
  final bare = literal
      .replaceAll(RegExp(r'\$\{[^}]*\}'), '')
      .replaceAll(RegExp(r'\$\w+'), '')
      .trim();
  return _plainVietnameseWords.contains(bare);
}

/// Tên tham số: `{ten}` hoặc đầu câu số nhiều `{ten, plural, ...}`. Chữ trong
/// nhánh số nhiều như `=1{Reminder {count} day}` không bị nhầm là tham số.
final _placeholder = RegExp(r'\{(\w+)\s*[,}]');

Future<void> main(List<String> args) async {
  final problems = <String>[];
  problems.addAll(checkArbFiles(Directory(_arbDir)));

  final baseIndex = args.indexOf('--base');
  if (baseIndex >= 0 && baseIndex + 1 < args.length) {
    final base = args[baseIndex + 1];
    final diff = await _gitDiff(base);
    problems.addAll(findHardcodedVietnamese(diff));
  }

  if (problems.isEmpty) {
    stdout.writeln('Chữ đa ngôn ngữ: ổn.');
    return;
  }
  stderr.writeln('Chữ đa ngôn ngữ: có ${problems.length} chỗ cần sửa.');
  for (final p in problems) {
    stderr.writeln('- $p');
  }
  exit(1);
}

/// So các tệp .arb với bản gốc: thiếu khoá, thừa khoá, lệch tham số.
List<String> checkArbFiles(Directory dir) {
  final problems = <String>[];
  final templateFile = File('${dir.path}/$_templateArb');
  if (!templateFile.existsSync()) {
    return ['Không thấy tệp gốc ${templateFile.path}.'];
  }
  final template = _messages(templateFile);
  final others = dir
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.arb') && !f.path.endsWith(_templateArb));
  for (final file in others) {
    final name = file.uri.pathSegments.last;
    final messages = _messages(file);
    for (final key in template.keys) {
      final text = messages[key];
      if (text == null) {
        problems.add('$name thiếu khoá "$key".');
        continue;
      }
      final want = _placeholders(template[key]!);
      final got = _placeholders(text);
      if (want.length != got.length || !want.containsAll(got)) {
        problems.add(
          '$name khoá "$key" có tham số $got, bản gốc có $want.',
        );
      }
    }
    for (final key in messages.keys) {
      if (!template.containsKey(key)) {
        problems.add('$name có khoá "$key" mà $_templateArb không có.');
      }
    }
  }
  return problems;
}

Map<String, String> _messages(File file) {
  final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  return {
    for (final e in json.entries)
      if (!e.key.startsWith('@') && e.value is String) e.key: e.value as String,
  };
}

Set<String> _placeholders(String text) =>
    {for (final m in _placeholder.allMatches(text)) m.group(1)!};

Future<String> _gitDiff(String base) async {
  final mergeBase = await Process.run('git', ['merge-base', base, 'HEAD']);
  if (mergeBase.exitCode != 0) {
    stderr.writeln('Không tìm được điểm chung với $base: ${mergeBase.stderr}');
    exit(2);
  }
  final from = (mergeBase.stdout as String).trim();
  final diff = await Process.run('git', [
    'diff',
    '--unified=0',
    '--no-color',
    from,
    '--',
    'lib/',
    ':(exclude)lib/l10n/',
  ]);
  if (diff.exitCode != 0) {
    stderr.writeln('Không đọc được thay đổi: ${diff.stderr}');
    exit(2);
  }
  return diff.stdout as String;
}

/// Tìm câu tiếng Việt viết thẳng trong các dòng mới thêm của [unifiedDiff]
/// (định dạng `git diff --unified=0`). Chỉ xét tệp .dart.
List<String> findHardcodedVietnamese(String unifiedDiff) {
  final problems = <String>[];
  String? file;
  var lineNo = 0;
  for (final line in const LineSplitter().convert(unifiedDiff)) {
    if (line.startsWith('+++ ')) {
      final path = line.substring(4);
      file = path == '/dev/null' ? null : path.replaceFirst('b/', '');
      continue;
    }
    if (line.startsWith('@@')) {
      final m = RegExp(r'\+(\d+)').firstMatch(line);
      lineNo = m == null ? 0 : int.parse(m.group(1)!);
      continue;
    }
    if (!line.startsWith('+') || line.startsWith('+++')) continue;
    final current = lineNo++;
    if (file == null || !file.endsWith('.dart')) continue;
    final code = line.substring(1);
    if (code.contains(_ignoreMarker)) continue;
    for (final literal in stringLiterals(code)) {
      if (looksVietnamese(literal)) {
        problems.add(
          '$file:$current có chữ viết thẳng "$literal". '
          'Đưa vào lib/l10n/app_vi.arb và app_en.arb.',
        );
      }
    }
  }
  return problems;
}

/// Các đoạn chữ trong dấu nháy của một dòng code Dart, bỏ phần chú thích
/// `//` nằm ngoài dấu nháy. Đủ dùng cho từng dòng; chuỗi nhiều dòng `'''`
/// chỉ xét phần nằm trên dòng đó.
List<String> stringLiterals(String code) {
  final out = <String>[];
  String? quote;
  final buf = StringBuffer();
  for (var i = 0; i < code.length; i++) {
    final c = code[i];
    if (quote == null) {
      if (c == '/' && i + 1 < code.length && code[i + 1] == '/') break;
      if (c == '"' || c == "'") {
        quote = c;
        buf.clear();
      }
      continue;
    }
    if (c == r'\' && i + 1 < code.length) {
      buf.write(code[i + 1]);
      i++;
      continue;
    }
    if (c == quote) {
      out.add(buf.toString());
      quote = null;
      continue;
    }
    buf.write(c);
  }
  if (quote != null && buf.isNotEmpty) out.add(buf.toString());
  return out;
}
