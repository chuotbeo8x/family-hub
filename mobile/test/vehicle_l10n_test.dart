import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/care_models.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('loại xe hiện theo ngôn ngữ, mặc định tiếng Việt', () {
    expect(vehicleKindOf('car').label, 'Ô tô xăng, dầu');
    expect(vehicleKindOf('ebike').labelIn(en), 'E-bike');
    for (final k in vehicleKinds) {
      expect(k.labelIn(vi), isNot(k.id));
      expect(k.labelIn(en), isNot(k.id));
    }
  });

  test('việc bảo dưỡng lưu bằng chữ Việt, hiện theo ngôn ngữ', () {
    final saved = {
      for (final k in vehicleKinds) ...k.services.keys,
      ...vehicleOtherLogKinds,
    };
    for (final s in saved) {
      expect(vehicleServiceLabel(s, vi), s);
      expect(vehicleServiceLabel(s, en), isNot(s));
    }
    expect(vehicleServiceLabel('Thay dầu', en), 'Oil change');
    expect(vehicleServiceLabel('Rửa xe', en), 'Rửa xe');
  });

  test('câu có tham số ở cả hai ngôn ngữ', () {
    expect(vi.commonDaysOverdue(3), 'Quá 3 ngày');
    expect(en.commonDaysOverdue(1), '1 day overdue');
    expect(vi.vehicleNextAtKmOrDate('12.000', '01/06/2027'), 'Mốc 12.000 km hoặc 01/06/2027');
    expect(vi.vehicleNextAutoOrMonths('7.000', 6), 'Để trống: tự đặt 7.000 km hoặc sau 6 tháng');
    expect(en.vehicleNextInMonths(1), 'Next one: in 1 month.');
    expect(vi.vehicleRentPaidForMonth('900.000 đ', 'VF 5', '6/2027'), '900.000 đ cho VF 5, tháng 6/2027.');
    expect(vi.vehicleToCategory(vehicleExpenseCategory), 'Vào mục "Xe cộ"');
  });
}
