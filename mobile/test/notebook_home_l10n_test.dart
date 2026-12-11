import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/utils/money_format.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('số tiền rút gọn giữ cách viết cũ', () {
    expect(formatVndShort(1500000, vi), '1.5tr');
    expect(formatVndShort(-2300000, vi), '-2.3tr');
    expect(formatVndShort(25000, vi), '25k');
    expect(formatVndShort(500, vi), '500đ');
    expect(formatVndShort(1500000, en), '1.5M');
    expect(formatVndShort(25000, en), '25K');
  });

  test('thẻ nhóm của Sổ tay giữ câu tiếng Việt', () {
    expect(vi.notebookTxWithDebt(12, '3.5tr'), '12 giao dịch • Dư nợ 3.5tr');
    expect(vi.notebookUnpaidBills(2), '2 hoá đơn chưa trả');
    expect(vi.notebookMedsTaken(1, 3), 'Thuốc 1/3');
    expect(vi.notebookVaultDocCount(4), '4 giấy tờ két');
    expect(vi.notebookPersonalTitle, 'Sổ tay cá nhân');
    expect(vi.notebookModuleFinance, 'Thu chi');
  });

  test('thẻ nhóm của Sổ tay có bản tiếng Anh, đúng số ít số nhiều', () {
    expect(en.notebookTxWithDebt(1, 'X'), '1 transaction • X owed');
    expect(en.notebookTxWithDebt(3, 'X'), '3 transactions • X owed');
    expect(en.notebookVehicleCount(1), '1 vehicle');
    expect(en.notebookPinnedNotes(2), '2 pinned notes');
  });
}
