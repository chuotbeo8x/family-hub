import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/features/vault/presentation/vault_screen.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('loại giấy tờ đã lưu hiện đúng tên theo ngôn ngữ', () {
    expect(vaultDocTypeLabel('Sổ Đỏ', vi), 'Sổ Đỏ');
    expect(vaultDocTypeLabel('Sổ Đỏ', en), 'Land title');
    expect(vaultDocTypeLabel('CCCD', en), 'ID card');
    expect(vaultDocTypeLabel('Khác', en), 'Other');
    expect(vaultDocTypeLabel('Loại cũ lạ', en), 'Loại cũ lạ');
  });

  test('dòng dung lượng và số ảnh', () {
    expect(vi.vaultSizePages(3), '3 ảnh · đã khoá');
    expect(en.vaultSizePages(1), '1 photo · locked');
    expect(vi.vaultSizePagesWithSize(2, '512 KB'), '2 ảnh · 512 KB · đã khoá');
    expect(en.vaultSizePagesWithSize(2, '1.2 MB'), '2 photos · 1.2 MB · locked');
    expect(vi.vaultPhotosExistingAndNew(2, 1), 'Đang có 2 ảnh, thêm 1 ảnh mới.');
    expect(en.vaultPhotosNew(1), 'Adding 1 new photo.');
    expect(vi.vaultPhotosTitlePages(3), 'Ảnh giấy tờ (3 trang, vuốt ngang)');
  });

  test('câu có tham số', () {
    expect(vi.vaultDocsHeader(4), 'Giấy Tờ (4)');
    expect(en.vaultDocCount(1), '1 document');
    expect(vi.vaultDeleteDocMsg('CCCD bố'), 'Xoá "CCCD bố" và ảnh kèm theo.');
    expect(en.vaultGrantOnFor('Lan'), 'On for Lan');
    expect(vi.commonHoursCount(24), '24 giờ');
  });
}
