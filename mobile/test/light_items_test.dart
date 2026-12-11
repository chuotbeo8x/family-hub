import 'dart:math';

import 'package:family_hub/core/cloud/cloud_helpers.dart';
import 'package:family_hub/core/security/vault_crypto_service.dart';
import 'package:family_hub/core/utils/date_format.dart';
import 'package:flutter_test/flutter_test.dart';

/// Các mục nhẹ sau đợt rà 9 mục (11/12/2026): lỗi 13 và 20.
void main() {
  group('Lỗi 13: đếm ngày theo ngày, không theo giờ', () {
    test('cùng ngày, khác giờ vẫn là 0 ngày', () {
      expect(daysBetween(DateTime(2026, 3, 8, 23, 59), DateTime(2026, 3, 8)), 0);
    });

    test('đếm đúng qua cuối tháng, cuối năm và ngày nhuận', () {
      expect(daysBetween(DateTime(2026, 12, 30, 20), DateTime(2027, 1, 2, 1)), 3);
      expect(daysBetween(DateTime(2028, 2, 28), DateTime(2028, 3, 1)), 2);
      expect(daysBetween(DateTime(2026, 5, 10), DateTime(2026, 5, 7)), -3);
    });

    test('quanh ngày đổi giờ mùa hè vẫn đủ ngày', () {
      // Ở nơi có đổi giờ, 9/3 0:00 tới 10/3 0:00 chỉ dài 23 tiếng.
      expect(daysBetween(DateTime(2026, 3, 8), DateTime(2026, 3, 9)), 1);
      expect(daysBetween(DateTime(2026, 3, 1), DateTime(2026, 3, 31)), 30);
      expect(daysBetween(DateTime(2026, 10, 25), DateTime(2026, 11, 2)), 8);
    });
  });

  group('Lỗi 20: một cách làm cho mỗi việc', () {
    test('so byte của Két', () {
      expect(vaultBytesEqual([1, 2, 3], [1, 2, 3]), isTrue);
      expect(vaultBytesEqual([1, 2, 3], [1, 2, 4]), isFalse);
      expect(vaultBytesEqual([1, 2], [1, 2, 3]), isFalse);
      expect(vaultBytesEqual(<int>[], <int>[]), isTrue);
    });

    test('mã ngẫu nhiên chỉ dùng chữ trong bảng chữ', () {
      final code = randomCode(Random(7), 'ABC', 12);
      expect(code.length, 12);
      expect(code.split('').every('ABC'.contains), isTrue);
    });
  });
}
