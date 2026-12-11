import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/care_models.dart';
import 'package:family_hub/features/care/presentation/care_screens.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('tên loại chỉ số theo ngôn ngữ, mặc định tiếng Việt', () {
    expect(vitalKinds, ['bp', 'sugar', 'weight']);
    expect(vitalKindLabel('bp'), 'Huyết áp');
    expect(vitalKindLabel('sugar', en), 'Blood sugar');
    expect(vitalKindLabel('weight', vi), 'Cân nặng');
    expect(vitalKindLabel('other'), 'other');
  });

  test('số viên: số nguyên đếm số nhiều, số lẻ giữ nguyên', () {
    expect(pillCountText(2), '2 viên');
    expect(pillCountText(1, en), '1 pill');
    expect(pillCountText(3, en), '3 pills');
    expect(pillCountText(1.5, en), '1.5 pills');
  });

  test('câu đếm ngày và mũi tiêm ở cả hai ngôn ngữ', () {
    expect(vi.careStockEnough(10, 5), 'Đủ dùng 10 ngày. Còn 5 ngày thì app nhắc mua thêm.');
    expect(en.careStockLow(1), 'Only enough for 1 day. Time to buy more.');
    expect(en.commonDaysLeft(1), '1 day left');
    expect(vi.careExpiredDaysAgo(3), 'Đã hết hạn 3 ngày');
    expect(en.healthStockLine(4, en.carePillCount(12)), '12 pills, enough for 4 days');
    expect(vi.healthStockLineLow(2, vi.carePillCount(4)), '4 viên, đủ 2 ngày, cần mua thêm');
    expect(en.healthShotsAdded(1), 'Added 1 shot.');
    expect(vi.healthTodayMedsCount(1, 3), 'Thuốc hôm nay (1/3)');
  });
}
