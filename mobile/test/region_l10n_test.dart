import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/utils/vietnamese_utils.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  test('tên miền trong ô chọn tỉnh theo ngôn ngữ', () {
    final regions =
        VietnamLocationCatalog.provinces.map((p) => p.region).toSet();
    for (final r in regions) {
      expect(regionLabel(r), r);
      expect(regionLabel(r, en), isNot(r));
    }
    expect(regionLabel('Tây Nguyên', en), 'Central Highlands');
  });

  test('che số tiền vẫn ghi đơn vị đồng', () {
    expect(maskMoneyText('1.000 đ', true), '•••••••• đ');
    expect(maskMoneyText('1.000 đ', false), '1.000 đ');
  });
}
