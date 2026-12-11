import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';

void main() {
  group('Chia tiền', () {
    test('10.500 đ chia 3 ra 3.500 mỗi người, không còn 4.500 / 3.000 / 3.000', () {
      expect(splitAmounts(10500, [1, 1, 1]), [3500, 3500, 3500]);
    });

    test('hoá đơn lớn chia theo bước 1.000 đ, chênh nhau tối đa một bước', () {
      final a = splitAmounts(350000, [1, 1, 1]);
      expect(a.reduce((x, y) => x + y), 350000);
      expect(a.every((v) => v % 1000 == 0), isTrue);
      expect(a.reduce((x, y) => x > y ? x : y) - a.reduce((x, y) => x < y ? x : y),
          lessThanOrEqualTo(1000));
    });

    test('tổng lẻ thì chia theo bước nhỏ hơn, cộng lại vẫn đúng tổng', () {
      final a = splitAmounts(100050, [1, 1, 1]);
      expect(a.reduce((x, y) => x + y), 100050);
      expect(a.reduce((x, y) => x > y ? x : y) - a.reduce((x, y) => x < y ? x : y),
          lessThanOrEqualTo(1));
      final b = splitAmounts(7, [1, 1, 1]);
      expect(b.reduce((x, y) => x + y), 7);
      expect(b.every((v) => v >= 2), isTrue);
    });

    test('người có phần 0 không phải trả và không nhận phần dư', () {
      expect(splitAmounts(300000, [1, 0, 1]), [150000, 0, 150000]);
      expect(splitAmounts(10000, [0, 1, 1, 1]).first, 0);
      expect(splitAmounts(10000, [0, 1, 1, 1]).reduce((x, y) => x + y), 10000);
    });
  });

  group('Trả góp có lãi', () {
    LoanRecord loan() => const LoanRecord(
          id: 'nha',
          title: 'Vay mua nhà',
          lender: 'Ngân hàng',
          originalAmount: 120000000,
          remainingAmount: 120000000,
          monthlyPayment: 10000000,
          dueDate: '',
          interestRate: 12,
          dueDay: 5,
        );

    test('một kỳ trả chỉ trừ phần gốc, phần lãi không trừ vào dư nợ', () {
      final s = FamilyHubState.sample();
      s.addLoan(loan());
      final now = DateTime(2026, 12, 5);
      s.toggleLoanPaid('nha', now: now);
      final after = s.loans.firstWhere((l) => l.id == 'nha');
      // Lãi tháng: 120 triệu × 12% / 12 = 1,2 triệu; gốc: 8,8 triệu.
      expect(after.remainingAmount, 120000000 - 8800000);
      expect(after.paidPrincipal, 8800000);
      final e = s.expenses.firstWhere((x) => x.id == 'loan_exp_nha_202612');
      expect(e.amount, 10000000);

      // Bấm lại để huỷ: dư nợ trở về đúng như trước.
      s.toggleLoanPaid('nha', now: now);
      final undone = s.loans.firstWhere((l) => l.id == 'nha');
      expect(undone.remainingAmount, 120000000);
      expect(undone.paidPrincipal, 0);
      expect(s.expenses.any((x) => x.id == 'loan_exp_nha_202612'), isFalse);
    });

    test('kỳ cuối chỉ trả lãi cộng phần gốc còn lại', () {
      final small = loan().copyWith(remainingAmount: 5000000);
      final split = small.splitPayment(10000000);
      expect(split.interest, 50000);
      expect(split.principal, 5000000);
    });

    test('trả ít hơn tiền lãi thì dư nợ không giảm', () {
      expect(loan().splitPayment(1000000), (interest: 1000000, principal: 0));
    });

    test('khoản vay không lãi trả bao nhiêu trừ bấy nhiêu, lưu và đọc lại được', () {
      final s = FamilyHubState.sample();
      s.addLoan(const LoanRecord(
          id: 'em', title: 'Vay em', lender: 'Lan', remainingAmount: 3000000,
          monthlyPayment: 1000000, dueDate: ''));
      final now = DateTime(2026, 12, 5);
      s.toggleLoanPaid('em', now: now);
      final l = s.loans.firstWhere((x) => x.id == 'em');
      expect(l.remainingAmount, 2000000);
      final back = LoanRecord.fromJson(l.toJson());
      expect(back.paidPrincipal, 1000000);
      s.toggleLoanPaid('em', now: now);
      expect(s.loans.firstWhere((x) => x.id == 'em').remainingAmount, 3000000);
    });
  });
}
