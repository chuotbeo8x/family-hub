import 'package:family_hub/core/utils/lunar_calendar.dart';
import 'package:family_hub/features/today/presentation/today_screen.dart';
import 'package:flutter_test/flutter_test.dart';

VietnameseCalendarMarker _m(CulturalMarkerKind kind) =>
    VietnameseCalendarMarker(id: 'x', title: 'x', subtitle: 'x', kind: kind);

void main() {
  bool festive(List<VietnameseCalendarMarker> m, int hour,
          {bool anniv = false}) =>
      heroIsFestive(markers: m, isAnniversaryToday: anniv, hour: hour);

  test('ngày thường: không màu lễ', () {
    expect(festive(const [], 7), isFalse);
  });

  test('mọi ngày đặc biệt: màu lễ chỉ trước 10 giờ sáng', () {
    for (final k in CulturalMarkerKind.values) {
      expect(festive([_m(k)], 0), isTrue, reason: '$k 0h');
      expect(festive([_m(k)], 9), isTrue, reason: '$k 9h');
      expect(festive([_m(k)], 10), isFalse, reason: '$k 10h');
      expect(festive([_m(k)], 20), isFalse, reason: '$k 20h');
    }
  });

  test('ngày giỗ trong nhà: cũng chỉ buổi sáng', () {
    expect(festive(const [], 8, anniv: true), isTrue);
    expect(festive(const [], 15, anniv: true), isFalse);
  });
}
