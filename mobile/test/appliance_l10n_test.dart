import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('câu có tham số ở cả hai ngôn ngữ', () {
    expect(vi.applianceCareEvery('Vệ sinh', 6), 'Vệ sinh mỗi 6 tháng');
    expect(en.applianceCareEvery('Cleaning', 1), 'Cleaning every month');
    expect(en.applianceCareEvery('Cleaning', 3), 'Cleaning every 3 months');
    expect(vi.applianceEveryMonths(3), '3 tháng');
    expect(en.applianceEveryMonths(6), '6 months');
    expect(vi.applianceWarrantyUntil('01/06/2027'), 'Bảo hành tới 01/06/2027');
    expect(vi.appliancePhotos(2), 'Phiếu bảo hành, hoá đơn (2)');
    expect(vi.commonDueSoonCount(3), 'Sắp đến hạn (3)');
  });
}
