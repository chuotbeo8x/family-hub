import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/l10n/app_locale.dart';
import 'package:family_hub/core/utils/lunar_calendar.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  test('ngày âm giữ nghĩa cũ', () {
    const d = LunarDate(day: 19, month: 10, year: 2026);
    expect(d.shortLabel, '19/10');
    expect(d.fullLabel, '19/10 âm lịch, năm Bính Ngọ');
    const leap = LunarDate(day: 3, month: 4, year: 2026, leap: true);
    expect(leap.shortLabel, '3/4 nhuận');
    expect(leap.fullLabel, '3/4 nhuận âm lịch, năm Bính Ngọ');
    expect(d.fullLabelIn(en), '19/10 lunar, year of Bính Ngọ');
  });

  test('ngày lễ trên Lịch giữ chữ cũ', () {
    final markers = VietnameseLunarCalendar.getCulturalMarkersForDate(DateTime(2026, 9, 2));
    final national = markers.firstWhere((m) => m.id == 'sol_2_9');
    expect(national.title, 'Ngày Quốc khánh Việt Nam (2/9)');
    expect(national.subtitle, 'Kỷ niệm Quốc khánh nước CHXHCN Việt Nam');
  });

  test('tên thứ dùng chung một chỗ', () {
    expect(weekdayName(DateTime(2026, 12, 14).weekday), 'Thứ 2');
    expect(weekdayName(DateTime(2026, 12, 13).weekday), 'Chủ nhật');
  });
}
