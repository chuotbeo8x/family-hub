import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/theme/seasonal_theme.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  test('chữ giao diện theo mùa giữ nghĩa cũ', () {
    const tet = SeasonalThemeResolver.tet;
    expect(tet.label, 'Tết Nguyên Đán');
    expect(tet.shortBadge, 'Tết Cổ Truyền');
    expect(tet.greeting, 'Chúc Mừng Năm Mới • An Khang Thịnh Vượng');
  });

  test('chữ giao diện theo mùa có bản tiếng Anh', () {
    const tet = SeasonalThemeResolver.tet;
    expect(tet.labelIn(en), 'Lunar New Year');
    expect(tet.greetingIn(en), 'Happy New Year • Peace and Prosperity');
  });

  test('mọi giao diện theo mùa đều có tên', () {
    for (final id in SeasonalThemeId.values) {
      expect(seasonalThemeText(id).label, isNotEmpty);
      expect(seasonalThemeText(id, en).label, isNotEmpty);
    }
  });
}
