import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('câu đi chợ, vay, sức khoẻ giữ chữ cũ', () {
    expect(vi.kitchenShopExpenseTitleMore('Rau, Thịt, Cá', 2),
        'Đi chợ: Rau, Thịt, Cá và 2 món khác');
    expect(vi.loanPayNote(12, 2026, 'Ngân hàng'),
        'Đóng kỳ tháng 12/2026 cho Ngân hàng');
    expect(vi.healthVaccineReminder('Cúm', 'Bé An', vi.healthDueInDays(3)),
        'Tiêm Cúm cho Bé An (còn 3 ngày)');
    expect(vi.serviceDueKmOrDate('300', '20/12/2026'),
        'Còn 300 km hoặc tới 20/12/2026');
    expect(vi.urgentOverdueDaysWho(4, 'An'), 'Quá hạn 4 ngày · An');
    expect(vi.studyFeeOverdue('Học phí'), 'Quá hạn đóng: Học phí');
  });

  test('bản tiếng Anh', () {
    expect(en.financeCsvIncome, 'Income');
    expect(en.deadlineInDays(5, '20/12/2026'), '5 days left (20/12/2026)');
    expect(en.urgentDocExpired('Passport'), 'Passport has expired');
  });
}
