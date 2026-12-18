// Thử nới từng quyền trong app (kế hoạch kiểm thử nâng cao, mục 6): mỗi lần
// đổi một hàm kiểm quyền trong `lib/core/state/app_state/governance.dart`
// thành "luôn được", chạy lại các test về quyền, rồi trả tệp về như cũ.
// Test phải đỏ với mọi bản nới; bản nào vẫn xanh là chỗ chưa có test giữ.
//
// Chạy trong mobile/ (khoảng nửa giờ, không chạy cùng việc khác trên cùng
// thư mục vì tệp nguồn bị sửa tạm):
//
//   dart run tool/mutate_governance.dart            # mọi hàm
//   dart run tool/mutate_governance.dart canEditVault   # một hàm
import 'dart:io';

const _file = 'lib/core/state/app_state/governance.dart';

/// Hàm kiểm quyền được nới.
const _checks = [
  'canManageSpace',
  'canAssignRoles',
  '_isClanAdmin',
  'hasClanDuty',
  'canEditTreePerson',
  'canReviewTreeChange',
  'canReviewClaim',
  'canManageMembers',
  'canEditFinance',
  'canManageVaultBreakGlass',
  '_isValidEmergencyGrantForActor',
  'canAccessSharedVault',
  'canEditVault',
  'canEditAssets',
  'canEditStudy',
  'canEditKitchen',
  'canEditSharedNotes',
  'canEditGenealogy',
  'canEditWholeTree',
  'canSelfEditTreePerson',
  'canEditHeritage',
  'canDeleteRecords',
  'canDeleteHeritage',
];

/// Đổi thân hàm [name] trong [src] thành `=> true;`.
String mutate(String src, String name) {
  final sig = RegExp(r'bool\s+(get\s+)?' + RegExp.escape(name) + r'\s*(\([^)]*\))?\s*(=>|\{)');
  final m = sig.firstMatch(src);
  if (m == null) throw StateError('không thấy hàm $name');
  final arrow = m.group(3) == '=>';
  var depth = arrow ? 0 : 1;
  var i = m.end;
  for (; i < src.length; i++) {
    final c = src[i];
    if (c == '(' || c == '[' || c == '{') depth++;
    if (c == ')' || c == ']' || c == '}') {
      depth--;
      if (!arrow && depth == 0) break;
    }
    if (arrow && c == ';' && depth == 0) break;
  }
  final head = src.substring(m.start, m.end - m.group(3)!.length);
  return '${src.substring(0, m.start)}$head=> true;${src.substring(i + 1)}';
}

/// Tệp test có nhắc tới bất kỳ hàm kiểm quyền nào.
List<String> permissionTests() {
  final names = _checks.where((n) => !n.startsWith('_')).toList();
  final re = RegExp(r'\b(' + names.join('|') + r')\b');
  return [
    for (final f in Directory('test').listSync(recursive: true))
      if (f is File && f.path.endsWith('_test.dart') && re.hasMatch(f.readAsStringSync())) f.path,
  ]..sort();
}

Future<void> main(List<String> args) async {
  final original = File(_file).readAsStringSync();
  final which = args.isEmpty ? _checks : _checks.where(args.contains).toList();
  final tests = permissionTests();
  stdout.writeln('${which.length} hàm, ${tests.length} tệp test về quyền.');
  final survived = <String>[];
  try {
    for (final name in which) {
      File(_file).writeAsStringSync(mutate(original, name));
      final sw = Stopwatch()..start();
      final r = await Process.run('flutter', ['test', ...tests]);
      final out = '${r.stdout}\n${r.stderr}';
      final broken = out.contains('Compilation failed') || out.contains('Error: ');
      final status = r.exitCode == 0 ? 'SÓT' : (broken && !out.contains('Expected:') ? 'lỗi dịch' : 'bị bắt');
      if (status != 'bị bắt') survived.add('$name ($status)');
      stdout.writeln('${status.padRight(8)} ${sw.elapsed.inSeconds}s  $name');
    }
  } finally {
    File(_file).writeAsStringSync(original);
  }
  stdout.writeln(survived.isEmpty
      ? '\nMọi bản nới đều bị test bắt.'
      : '\nSót: ${survived.join(', ')}');
  exit(survived.isEmpty ? 0 : 1);
}
