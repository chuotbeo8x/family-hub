import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:family_hub/features/genealogy/data/genealogy_table.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('nhãn gia phả giữ chữ cũ', () {
    expect(marriageStatusLabels['divorced'], 'Đã ly hôn');
    expect(graveStatusLabels['needsRepair'], 'Cần tu sửa');
    expect(vi.genealogyChildNth(2), 'Con thứ 2');
    expect(en.genealogyEldestDaughter, 'Eldest daughter');
  });

  test('câu báo khi dán bảng gia phả', () {
    final r = importGenealogyTable(GenealogyState(), 'chỉ một dòng');
    expect(r.problems.single, 'Cần một dòng tiêu đề và ít nhất một người.');
    expect(vi.genealogyImportFatherNotFound(3, 'Ông A'),
        'Dòng 3: không tìm thấy cha "Ông A".');
    expect(vi.genealogyMergeNote('năm sinh 1950'),
        'Theo nhánh ghép: năm sinh 1950.');
  });

  test('bảng mẫu giữ tên cột tiếng Việt để nhập lại được', () {
    expect(genealogyTableColumns.first, 'Mã');
    expect(genealogyTableColumns, contains('Họ và tên'));
  });
}
