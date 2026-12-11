import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('nhãn gợi ý hỏi thăm giữ chữ cũ', () {
    expect(careTagLabel('Thời tiết', vi), 'Thời tiết');
    expect(careTagLabel('Ở xa', vi), 'Ở xa');
    expect(careTagLabel('Thời tiết', en), 'Weather');
    expect(careTagLabel('Nhãn lạ', en), 'Nhãn lạ');
  });

  test('lý do gợi ý hỏi thăm', () {
    expect(vi.careReasonCold('Hà Giang', 6), 'Ở Hà Giang hôm nay rét đậm 6°C');
    expect(vi.careReasonDaysSince(9), 'Đã 9 ngày chưa hỏi thăm');
    expect(vi.careReasonPendingMeds(2),
        'Còn 2 cữ thuốc hôm nay chưa đánh dấu uống');
    expect(en.careReasonBirthdayInDays(2, 'Lan'), 'Lan’s birthday is in 2 days');
  });
}
