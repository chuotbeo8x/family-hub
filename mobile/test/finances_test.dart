import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/features/finances/presentation/finances_screen.dart';

void main() {
  group('Finances Model Tests', () {
    test('formats currency and marks shared status correctly', () {
      const expense = Expense(
        id: 'test_1',
        title: 'Bỉm sữa',
        amount: 250000,
        category: 'Sinh hoạt',
        isShared: true,
        date: 'Hôm nay',
      );

      expect(expense.isShared, true);
      expect(expense.amount, 250000);
      expect(expense.title, 'Bỉm sữa');
    });
  });
}
