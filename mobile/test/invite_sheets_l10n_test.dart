import 'package:family_hub/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('câu mời và ghép máy giữ nguyên tiếng Việt', () {
    expect(vi.inviteGroupLine(10), 'Mã nhóm · tối đa 10 người · 7 ngày');
    expect(vi.inviteDirectOnceNamed('Lan'), 'Mời đích danh: Lan · Dùng 1 lần');
    expect(vi.inviteDirectOnce, 'Mời đích danh · Dùng 1 lần');
    expect(vi.inviteGroupUsed(2, 5), 'Mã nhóm • Đã dùng 2/5');
    expect(vi.inviteShareText('Nhà Lê', 'ABC123'),
        'Mời bạn vào "Nhà Lê" trên Gia Ký!\nMã mời: ABC123\nMở Gia Ký, chọn "Nhập mã mời" rồi quét mã QR hoặc gõ mã.');
    expect(vi.invitePreviewGroup('Nhà Lê', 'Hùng'), 'Mã mời vào Nhà Lê (tạo bởi Hùng)');
  });

  test('chuyển quyền và tạo không gian có câu riêng cho dòng họ', () {
    expect(vi.transferTitleClan, 'Chuyển quyền trưởng họ');
    expect(vi.transferTitleFamily, 'Chuyển quyền quản trị chính');
    expect(vi.transferConfirmFamily, 'Người được chọn sẽ trở thành quản trị chính.');
    expect(vi.spaceCreatedSwitched('Nhà Lê'), 'Đã tạo và chuyển sang "Nhà Lê".');
    expect(en.spaceClanCreatedSwitched('Le'), 'Started and switched to "Le".');
  });
}
