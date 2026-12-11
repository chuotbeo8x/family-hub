import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/l10n/app_localizations.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/features/finances/presentation/finances_screen.dart';
import 'package:family_hub/features/genealogy/widgets/spouse_palette.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('danh mục thu chi: tên lưu giữ nguyên, mô tả theo ngôn ngữ', () {
    final viOpts = financeCategoryOptions(AppSpace.family, income: false, l10n: vi);
    final enOpts = financeCategoryOptions(AppSpace.family, income: false, l10n: en);
    expect(viOpts.map((o) => o.value), enOpts.map((o) => o.value));
    expect(viOpts.first.value, 'Sinh hoạt');
    expect(viOpts.first.subtitle, 'Chợ, ăn uống, mua sắm hằng ngày');
    expect(enOpts.first.subtitle, 'Groceries, meals, everyday shopping');
  });

  test('cách gọi vợ chồng giữ nghĩa cũ', () {
    expect(spouseOrdinal(0, 1, female: false, l10n: vi), 'Chồng');
    expect(spouseOrdinal(1, 2, female: false, l10n: vi), 'Chồng thứ 2');
    expect(spouseOrdinal(0, 1, female: true, l10n: vi), 'Vợ');
    expect(spouseOrdinal(1, 3, female: true, l10n: vi), 'Vợ hai');
    expect(spouseOrdinal(4, 5, female: true, l10n: vi), 'Vợ thứ 5');
    expect(spouseOrdinal(0, 2, female: true, l10n: en), 'First wife');
  });

  test('ghi chú tạo sẵn giữ nghĩa cũ', () {
    expect(vi.careNoteFromVisit('03/12/2026'), 'Theo đơn khám 03/12/2026');
    expect(vi.clanFundNoteQrTransfer, 'Chuyển khoản qua mã QR');
    expect(vi.personClaimReason('Nguyễn Văn A'),
        'Tự chọn là "Nguyễn Văn A" trên cây gia phả — chờ quản trị duyệt');
    expect(vi.kinshipFallbackRelative, 'Họ hàng');
  });
}
