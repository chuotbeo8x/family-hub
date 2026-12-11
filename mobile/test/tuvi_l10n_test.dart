import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/utils/tu_vi.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  test('chữ tử vi giữ nghĩa cũ', () {
    expect(tvGiap[3], 'Mèo');
    expect(starNotes['La Hầu']!.level, -1);
    expect(starNotes['Thái Dương']!.note, 'Sao tốt, công việc hanh thông, nhất là với nam.');
    expect(starLevelLabel(1), 'Tốt');
    expect(starLevelLabel(0, en), 'Mixed');
    expect(trucNotes['Bế']!.note, 'Xấu: kiêng khởi sự, nên nghỉ ngơi.');
    expect(kimLau(12), 'Kim lâu Thê (hại vợ)');
  });

  test('ghi chú hợp tuổi giữ chữ cũ', () {
    final r = hopTuoi(1988, 1984);
    expect(r.notes, contains('Tam hợp (Thìn – Tý): rất hợp.'));
    expect(en.tuviElementsSame('Kim'), 'Same element (Kim): neutral.');
  });
}
