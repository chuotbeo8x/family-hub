import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/utils/date_format.dart';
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
  });
}
