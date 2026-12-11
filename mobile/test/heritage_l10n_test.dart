import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/extra_module_models.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('chuyên mục Nếp nhà đã lưu hiện đúng chữ', () {
    expect(kHeritageCategories, ['Văn cúng', 'Gia phong', 'Kinh nghiệm', 'Ký ức']);
    expect([for (final c in kHeritageCategories) heritageCategoryLabel(c, vi)],
        kHeritageCategories);
    expect(heritageCategoryLabel('Văn cúng', en), 'Prayers');
    expect(heritageCategoryLabel('Gia phong', en), 'Family rules');
  });

  test('chuyên mục lạ hiện nguyên văn', () {
    expect(heritageCategoryLabel('Chuyện cũ', en), 'Chuyện cũ');
  });

  test('câu Nếp nhà giữ nghĩa cũ và có bản tiếng Anh', () {
    expect(vi.heritagePhotoCount(3, 12), '3/12 ảnh. Ảnh đầu hiện trước.');
    expect(vi.heritagePhotos(2), '2 ảnh');
    expect(en.heritagePhotos(1), '1 photo');
    expect(en.heritagePhotos(4), '4 photos');
    expect(vi.heritageUpdatedBy('10/12/2026', 'Lan'), 'Cập nhật 10/12/2026 bởi Lan');
    expect(vi.heritagePhotoPager(1, 3), 'Ảnh 1/3 · vuốt ngang để xem tiếp');
    expect(vi.commonAnniversaryShort('Ông Nam'), 'Giỗ Ông Nam');
  });
}
