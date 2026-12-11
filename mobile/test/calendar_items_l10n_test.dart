import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('mục lịch giữ chữ cũ', () {
    expect(vi.calItemBillDue('Tiền điện'), 'Hạn thanh toán: Tiền điện');
    expect(vi.calItemBillMonthlyOn(5), 'Định kỳ ngày 5 hàng tháng');
    expect(vi.calItemInstallment('Xe máy'), 'Kỳ trả góp: Xe máy');
    expect(vi.calItemInspection('Vios', '30A-123'), 'Hạn đăng kiểm: Vios (30A-123)');
    expect(vi.calItemPlanLeader('Bố', 2, 5), 'Phụ trách: Bố • 2/5 bước xong');
    expect(vi.calItemDocExpiresIn(7, 'Hộ chiếu'), 'Còn 7 ngày: Hộ chiếu hết hạn');
    expect(vi.calItemDocSub('Giấy tờ', '01/02/2027'), 'Giấy tờ • hạn 01/02/2027');
    expect(vi.calAnnivClanSub('Chi 2'), 'Chi 2 • Lễ giỗ tại nhà thờ họ');
    expect(vi.calLunarDateLabel(vi.lunarShortLeap('12/3')), '12/3 nhuận Âm lịch');
    expect(vi.calAnnivLunarAtHall('12/3'), '12/3 Âm lịch • nhà thờ họ');
  });

  test('bản tiếng Anh', () {
    expect(en.calItemDocExpiresIn(1, 'Passport'), '1 day left: Passport expires');
    expect(en.calItemDocExpiresIn(3, 'Passport'), '3 days left: Passport expires');
    expect(en.calItemRoadFee('Vios', '30A-123'), 'Road fee due: Vios (30A-123)');
  });
}
