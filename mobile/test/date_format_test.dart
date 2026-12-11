import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/utils/date_format.dart';
import 'package:family_hub/core/utils/money_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('date_format', () {
    test('ghi dd/mm/yyyy và dd/mm có số 0 đứng trước', () {
      final d = DateTime(2026, 3, 7, 21, 5);
      expect(formatDdMmYyyy(d), '07/03/2026');
      expect(formatDdMm(d), '07/03');
    });

    test('đọc ngày trong chuỗi, bỏ ngày tháng sai', () {
      expect(parseDdMmYyyy('7/3/2026'), DateTime(2026, 3, 7));
      expect(parseDdMmYyyy('Hạn 07/03/2026'), DateTime(2026, 3, 7));
      expect(parseDdMmYyyy('31/13/2026'), isNull);
      expect(parseDdMmYyyy(''), isNull);
      expect(parseDdMmYyyy(formatDdMmYyyy(DateTime(1999, 12, 31))),
          DateTime(1999, 12, 31));
    });

    test('cùng ngày bỏ qua giờ', () {
      expect(isSameDay(DateTime(2026, 1, 1, 0, 1), DateTime(2026, 1, 1, 23)),
          isTrue);
      expect(isSameDay(DateTime(2026, 1, 1), DateTime(2026, 1, 2)), isFalse);
    });

    test('năm sinh chỉ nhận bốn chữ số', () {
      expect(birthYearOf('05/12/1990'), 1990);
      expect(birthYearOf(' 1950 '), 1950);
      expect(birthYearOf('05/12/90'), isNull);
      expect(birthYearOf(''), isNull);
      expect(birthYearOf(null), isNull);
    });

    test('ngày ghi trên bản ghi mới dùng cùng dạng', () {
      expect(FamilyHubState.expenseDateStamp(DateTime(2026, 12, 1)),
          '01/12/2026');
    });

    test('đếm ngày tới sinh nhật chấp nhận khoảng trắng thừa', () {
      final now = DateTime(2026, 12, 4);
      expect(FamilyHubState.daysToBirthday(' 05/12/1990 ', now), 1);
      expect(FamilyHubState.daysToBirthday('29/02/2000', now), isNotNull);
    });

    test('giờ phút và hai chữ số', () {
      expect(formatHhMm(7, 5), '07:05');
      expect(formatHhMm(21, 45), '21:45');
      expect(twoDigits(3), '03');
      expect(twoDigits(12), '12');
    });

    test('ô nhập số chỉ lấy chữ số', () {
      expect(parseDigits('1.500.000 đ'), 1500000);
      expect(parseDigits('12 000 km'), 12000);
      expect(parseDigits(''), 0);
      expect(parseDigits('abc'), 0);
    });

    test('tiền che khi bật chế độ ẩn tiền', () {
      final s = FamilyHubState();
      expect(s.maskedVnd(21030000), formatVnd(21030000));
      s.togglePrivacyMode(true);
      expect(s.maskedVnd(21030000), s.maskMoney(formatVnd(21030000)));
      expect(s.maskedVnd(21030000), isNot(contains('21.030.000')));
    });
  });
}
