import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/l10n/app_locale.dart';
import 'package:family_hub/core/state/kitchen_models.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('bữa ăn hiện theo ngôn ngữ, mặc định tiếng Việt', () {
    expect(mealSlotKeys, ['sang', 'trua', 'toi']);
    expect(mealSlotLabel('sang'), 'Bữa sáng');
    expect(mealSlotLabel('toi', short: true, l10n: vi), 'Tối');
    expect(mealSlotLabel('trua', l10n: en), 'Lunch');
    for (final s in mealSlotKeys) {
      expect(mealSlotLabel(s, l10n: en), isNot(s));
      expect(mealSlotLabel(s, short: true, l10n: en), isNot(s));
    }
  });

  test('thứ trong tuần', () {
    expect(weekdayName(DateTime.monday, vi), 'Thứ 2');
    expect(weekdayName(DateTime.sunday, vi), 'Chủ nhật');
    expect(weekdayName(DateTime.sunday, en), 'Sunday');
  });

  test('nhóm đi chợ lưu bằng chữ Việt, hiện theo ngôn ngữ', () {
    for (final g in [...shoppingCategories.keys, shoppingOtherCategory]) {
      expect(shoppingCategoryLabel(g, vi), g);
      expect(shoppingCategoryLabel(g, en), isNot(g));
    }
    expect(shoppingCategoryLabel('Đồ cho mèo', en), 'Đồ cho mèo');
    expect(shoppingCategoryFor('cà chua 1kg'), 'Rau củ quả');
  });

  test('câu có tham số ở cả hai ngôn ngữ', () {
    expect(vi.kitchenCopiedDays(3), 'Đã chép 3 ngày từ tuần trước.');
    expect(en.kitchenCopiedDays(1), 'Copied 1 day from last week.');
    expect(vi.kitchenTodayPrefix(vi.commonWeekdayDate('Thứ 2', '3/12/2026')), 'Hôm nay · Thứ 2, 3/12/2026');
    expect(vi.kitchenToBuyCount(2, 5), 'Cần mua (2/5)');
    expect(vi.kitchenGroupTitle('Rau củ quả', 4), 'Rau củ quả (4)');
    expect(vi.commonWeekRange('1/12', '7/12'), 'Tuần 1/12 – 7/12');
  });
}
