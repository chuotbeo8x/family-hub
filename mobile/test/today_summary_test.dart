// L-005: ngày lễ, tiết khí không bị gọi là "việc".
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/features/today/today_summary.dart';
import 'package:flutter_test/flutter_test.dart';

UnifiedCalendarItem _item(CalendarSourceType t) => UnifiedCalendarItem(
      id: '${t.name}_${DateTime.now().microsecond}',
      sourceId: 's',
      sourceType: t,
      space: AppSpace.family,
      date: DateTime(2026, 12, 9),
      title: 't',
      subtitle: '',
    );

void main() {
  test('chỉ có ngày lễ thì không báo việc nào', () {
    final items = [
      _item(CalendarSourceType.holiday),
      _item(CalendarSourceType.holiday),
    ];
    expect(emptyTodayMessage(items), 'Hôm nay trống lịch.');
    expect(items.where(isActionableCalendarItem), isEmpty);
  });

  test('gọi đúng tên theo loại, nói "7 ngày tới"', () {
    final items = [
      _item(CalendarSourceType.task),
      _item(CalendarSourceType.finance),
      _item(CalendarSourceType.event),
      _item(CalendarSourceType.anniversary),
      _item(CalendarSourceType.holiday),
    ];
    expect(emptyTodayMessage(items),
        'Hôm nay trống lịch. 7 ngày tới có 2 việc, 1 sự kiện, 1 ngày giỗ.');
  });

  test('không có gì', () {
    expect(emptyTodayMessage(const []), 'Hôm nay trống lịch.');
  });
}
