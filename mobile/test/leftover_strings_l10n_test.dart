import 'package:family_hub/core/l10n/app_locale.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/utils/lunar_calendar.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:flutter_test/flutter_test.dart';

/// Chữ còn sót (rà lại 11/12/2026, lỗi 10): những chữ app ghép trong code
/// nay đi theo ngôn ngữ đang chọn.
void main() {
  CustomCalendarEvent lunarEvent({bool leap = false}) => CustomCalendarEvent(
        id: 'e1',
        title: 'Giỗ',
        solarDate: const SolarDate(day: 1, month: 5, year: 2026),
        lunarLabel: '',
        lunarDay: 10,
        lunarMonth: 3,
        lunarLeap: leap,
        repeatYearlyLunar: true,
      );

  MedicineDose dose({String time = '07:30', List<int> days = const []}) =>
      MedicineDose(
        alarmId: 1,
        title: 'Thuốc',
        timeLabel: time,
        dosage: '1 viên',
        memberName: 'Bà',
        repeatDays: days,
      );

  const day = SolarDate(day: 1, month: 5, year: 2026);

  group('Tiếng Việt giữ nguyên', () {
    test('nhãn ngày âm, chức danh, giờ uống, ngày lặp, tên chia tiền', () {
      expect(lunarEvent().lunarLabelOn(day), '10/3 âm lịch');
      expect(lunarEvent(leap: true).lunarLabelOn(day), '10/3 nhuận âm lịch');
      expect(clanTraditionalTitleLabel(kClanHeadTitle), 'Trưởng họ');
      expect(dose().partOfDay, 'Sáng');
      expect(dose(time: '20:00').partOfDay, 'Tối');
      expect(dose(days: const [3, 1]).repeatLabel, 'T2, T4');
      expect(dose().repeatLabel, 'Hằng ngày');
      final s = FamilyHubState.sample();
      expect(s.addSplit(title: ' ', total: 100000, names: ['A', 'B'])!.title,
          'Chia tiền');
    });
  });

  group('Tiếng Anh', () {
    setUp(() => appLanguage.value = AppLanguage.en);
    tearDown(() => appLanguage.value = AppLanguage.vi);

    test('nhãn ngày âm theo ngôn ngữ', () {
      expect(lunarEvent().lunarLabelOn(day), '10/3 (lunar)');
      expect(lunarEvent(leap: true).lunarLabelOn(day),
          '10/3 (lunar, leap month)');
    });

    test('chức danh trong họ hiện tiếng Anh, giá trị lưu vẫn tiếng Việt', () {
      expect(clanTraditionalTitleLabel(kClanHeadTitle), 'Clan head');
      expect(clanTraditionalTitleLabel('Trưởng chi'), 'Branch head');
      expect(clanTraditionalTitleLabel('Hội đồng gia tộc'), 'Clan council');
      expect(clanTraditionalTitleLabel('Chức tự đặt'), 'Chức tự đặt');
      expect(clanTraditionalTitles.first, 'Trưởng họ');
    });

    test('giờ uống thuốc và ngày lặp', () {
      expect(dose().partOfDay, 'Morning');
      expect(dose(time: '12:00').partOfDay, 'Noon');
      expect(dose(time: '15:00').partOfDay, 'Afternoon');
      expect(dose(time: '20:00').partOfDay, 'Evening');
      expect(dose().repeatLabel, 'Daily');
      expect(dose(days: const [3, 1]).repeatLabel, 'Mon, Wed');
    });

    test('tên chia tiền mặc định', () {
      final s = FamilyHubState.sample();
      expect(s.addSplit(title: '', total: 100000, names: ['A', 'B'])!.title,
          'Split the bill');
    });
  });
}
