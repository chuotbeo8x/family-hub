import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/widgets/hub_select.dart';
import 'package:family_hub/features/notebook/presentation/item_detail_sheets.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('giờ uống thuốc đã lưu hiện đúng chữ theo ngôn ngữ', () {
    expect(kMealTimings, ['Trước ăn', 'Sau ăn', 'Trước ngủ', 'Bất kỳ']);
    expect(mealTimingLabel('Sau ăn', vi), 'Sau ăn');
    expect(mealTimingLabel('Sau ăn', en), 'After meals');
    expect(mealTimingLabel('Trước khi ngủ', en), 'Before bed');
    expect(mealTimingLabel('Bất kỳ', vi), 'Lúc nào cũng được');
    expect(mealTimingLabel('Giá trị lạ', en), 'Giá trị lạ');
  });

  test('kiểu lặp của việc nhà giữ giá trị đã lưu, chỉ đổi chữ hiển thị', () {
    expect(kTaskRecurrences.first, 'Một lần');
    for (final r in kTaskRecurrences) {
      expect(taskRecurrenceLabel(r, vi), r);
    }
    expect(taskRecurrenceLabel('Theo ngày âm', en), 'On lunar days');
    expect(taskRecurrenceLabel('Hằng tuần', vi), 'Theo thứ');
    expect(taskRecurrenceLabel('Kiểu cũ', en), 'Kiểu cũ');
  });

  test('thứ trong tuần và thời gian nhắc', () {
    final days = weekdayShortOptions(vi);
    expect(days.map((d) => d.value), [1, 2, 3, 4, 5, 6, 7]);
    expect(days.first.label, 'T2');
    expect(days.last.label, 'CN');
    expect(HouseholdTask.weekdayShortLabel(DateTime.sunday), 'CN');
    expect(remindLabel(15, vi), '15 phút');
    expect(remindLabel(60, en), '1 hour');
    expect(remindLabel(2880, vi), '2 ngày');
    expect(vi.commonRemindBeforeDuration(remindLabel(60, vi)), 'Trước 1 giờ');
  });

  test('câu có tham số của Sổ tay', () {
    expect(vi.notebookDueOnAt('05/12', '08:00'), 'Hạn 05/12 lúc 08:00');
    expect(en.notebookOverdueOn('05/12'), 'Overdue 05/12');
    expect(vi.notebookStepsDone(2, 5), 'Xong 2/5 việc');
    expect(en.notebookStepsLate(1), '1 task overdue');
    expect(vi.notebookTemplateSteps(6), '6 việc, có sẵn hạn từng việc');
    expect(vi.notebookSpentOfBudget('1.000 đ', '5.000 đ'), 'Đã chi 1.000 đ / dự trù 5.000 đ');
    expect(vi.notebookOnlyMine('Lan', 3), 'Chỉ việc của Lan (3)');
    expect(en.notebookDeleteTaskMsg('Đổ rác'), 'Remove "Đổ rác" from the task list.');
    expect(vi.notebookLunarDay(14), 'Ngày 14');
  });
}
