import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/utils/hub_clock.dart';

void main() {
  test('máy đặt giờ Việt Nam thì không cần ghi chú, múi giờ khác thì cần', () {
    expect(isOutsideVietnamTime(const Duration(hours: 7)), isFalse);
    expect(isOutsideVietnamTime(const Duration(hours: 1)), isTrue);
    expect(isOutsideVietnamTime(const Duration(hours: -8)), isTrue);
    expect(isOutsideVietnamTime(Duration.zero), isTrue);
  });
}
