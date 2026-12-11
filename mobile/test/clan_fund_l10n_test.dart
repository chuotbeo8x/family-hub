import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/clan_fund_models.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('chữ Quỹ họ đếm số đúng ở cả hai ngôn ngữ', () {
    expect(vi.clanFundContributorsCount(5), '5 người đã đóng góp');
    expect(en.clanFundContributorsCount(1), '1 person has contributed');
    expect(en.clanFundContributorsCount(5), '5 people have contributed');

    expect(vi.clanFundHouseholdCount(3), '3 hộ');
    expect(en.clanFundHouseholdCount(1), '1 household');
    expect(en.clanFundHouseholdCount(3), '3 households');

    expect(vi.clanFundStillPending(2), 'Còn 2 khoản chờ xác nhận');
    expect(en.clanFundStillPending(1), '1 entry still waiting for confirmation');
  });

  test('câu có tham số giữ đúng chữ cũ', () {
    expect(vi.clanFundPerUnitLine('Theo hộ', '100.000 đ', 'hộ'), 'Theo hộ: 100.000 đ mỗi hộ');
    expect(vi.clanFundPaidFor(vi.genealogyDinhCount(4)), 'đã đóng cho 4 đinh');
    expect(vi.clanFundCarried('1.000 đ', 'Giỗ Tổ'), 'Đã chuyển 1.000 đ sang đợt Giỗ Tổ.');
    expect(en.clanFundOverspendMessage('0 đ', '5 đ'), contains('0 đ left'));
  });

  test('tên cách đóng trên màn khớp tên trong báo cáo PDF', () {
    expect(fundModeLabels.keys, ['household', 'dinh', 'free']);
    expect(vi.clanFundModeHousehold, fundModeLabels['household']);
    expect(vi.clanFundModeDinh, fundModeLabels['dinh']);
    expect(vi.clanFundModeFree, fundModeLabels['free']);
    expect(en.clanFundModeDinh, 'Per male heir');
  });
}
