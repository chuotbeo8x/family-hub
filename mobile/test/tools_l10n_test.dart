import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/tools_models.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('tên tiện ích hiện theo ngôn ngữ, mặc định tiếng Việt', () {
    expect(miniApps.map((a) => a.title), ['Karaoke', 'Chia tiền', 'Vòng quay', 'Tử vi']);
    expect(miniApps[1].titleIn(en), 'Split the bill');
    for (final a in miniApps) {
      expect(a.titleIn(en), isNot(a.id));
    }
  });

  test('câu có tham số ở cả hai ngôn ngữ', () {
    expect(vi.toolsDatePeople('01/12/2026', 3), '01/12/2026 · 3 người');
    expect(en.toolsDatePeople('01/12/2026', 1), '01/12/2026 · 1 person');
    expect(vi.toolsPerPerson(3, '200.000 đ'), '3 người · mỗi người khoảng 200.000 đ');
    expect(en.toolsPerPerson(2, '200.000 đ'), '2 people · about 200.000 đ each');
    expect(vi.toolsSummaryLineMissing('01/12/2026', '100.000 đ', '50.000 đ'),
        '01/12/2026 · đã ứng 100.000 đ · còn thiếu 50.000 đ');
    expect(vi.toolsNameShares('An', '0,5'), 'An · 0,5 phần');
    expect(vi.toolsOptionN(2), 'Lựa chọn 2');
    expect(vi.toolsPersonLine('Canh Ngọ', '1990', 'Ngựa', vi.toolsMaleLower, '37'),
        'Canh Ngọ (1990) · tuổi Ngựa · nam, 37 tuổi âm');
    expect(vi.commonWeekdayDate('Thứ 2', '01/12/2026'), 'Thứ 2, 01/12/2026');
  });
}
