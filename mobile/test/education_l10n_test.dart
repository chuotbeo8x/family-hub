import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/l10n/app_locale.dart';
import 'package:family_hub/core/state/care_models.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('tên ngắn của thứ, mặc định tiếng Việt', () {
    expect([for (var d = 1; d <= 7; d++) weekdayShortName(d)], ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN']);
    expect(weekdayShortName(DateTime.sunday, en), 'Sun');
    expect(weekdayShortName(0), '');
  });

  test('ngày học thêm xếp theo thứ tự trong tuần', () {
    const c = ClassSchedule(id: 'c1', personName: 'An', subject: 'Bơi', weekdays: [7, 2, 4]);
    expect(c.daysLabel, 'T3, T5, CN');
    expect(c.daysLabelIn(en), 'Tue, Thu, Sun');
  });

  test('học kỳ và xếp loại lưu bằng chữ Việt, hiện theo ngôn ngữ', () {
    expect(termNames.map(termNameLabel), termNames);
    expect(termNameLabel('Học kỳ II', en), 'Term 2');
    expect(termNameLabel('Kỳ hè', en), 'Kỳ hè');
    expect(termShortLabel('Cả năm'), 'CN');
    expect(termShortLabel('Học kỳ I', en), 'T1');
    expect(termRatings.map(termRatingLabel), termRatings);
    expect(termRatingLabel('Khá', en), 'Fairly good');
    expect(termRatingLabel('Giỏi'), 'Giỏi');
  });

  test('câu có tham số ở cả hai ngôn ngữ', () {
    expect(vi.eduClassWhen('T3, T5', '18:00'), 'T3, T5 lúc 18:00');
    expect(en.eduChildOnBoard('An', 2), 'An on the clan honour board (2)');
    expect(vi.eduResultExists('Học kỳ I', '2025–2026'), 'Đã có kết quả Học kỳ I năm 2025–2026. Mở kết quả đó để sửa.');
    expect(en.commonDaysLeft(1), '1 day left');
  });
}
