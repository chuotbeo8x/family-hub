import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/care_models.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('tên loại thành tích theo ngôn ngữ, mặc định tiếng Việt', () {
    expect(scholarshipCategories.map((c) => c.id), contains('thu_khoa'));
    expect(scholarshipCategoryLabel('hsg_tinh'), 'Học sinh giỏi cấp tỉnh');
    expect(scholarshipCategoryLabel('dai_hoc', en), 'Passed into university');
    expect(scholarshipCategoryLabel('khac', vi), 'Khác');
    expect(scholarshipCategoryLabel('khong_co'), '');
    for (final c in scholarshipCategories) {
      expect(scholarshipCategoryLabel(c.id, en), isNotEmpty);
    }
  });

  test('tên hồ sơ ghép loại và chi tiết, loại Khác chỉ giữ chi tiết', () {
    const s = ScholarshipSubmission(
      id: 's1',
      studentName: 'An',
      achievement: 'Toán',
      schoolYear: '2025–2026',
      submittedBy: 'Bố',
      submittedAtIso: '2026-01-01',
      category: 'hsg_qg',
    );
    expect(s.title, 'Học sinh giỏi quốc gia · Toán');
    expect(s.titleIn(en), '${en.scholarCatNational} · Toán');
    const other = ScholarshipSubmission(
      id: 's2',
      studentName: 'Bình',
      achievement: 'Giải vẽ',
      schoolYear: '2025–2026',
      submittedBy: 'Mẹ',
      submittedAtIso: '2026-01-01',
      category: 'khac',
    );
    expect(other.titleIn(en), 'Giải vẽ');
  });

  test('câu đếm người và tổng thưởng ở cả hai ngôn ngữ', () {
    expect(vi.scholarAwardedLine(3, '600.000 đ'), '3 người · đã trao 600.000 đ');
    expect(en.scholarAwardedLine(1, '200,000 đ'), '1 person · 200,000 đ handed over');
    expect(en.scholarPeopleCount(2), '2 people');
    expect(en.scholarSubmissionCount(1), '1 submission');
    expect(vi.scholarPdfTotal(4, '1.000.000 đ'), 'Tổng 4 cháu · tổng thưởng 1.000.000 đ');
    expect(
      vi.scholarCongratsPost('An', 'Học sinh giỏi cấp tỉnh', vi.scholarCongratsYear('2025–2026')),
      'Chúc mừng An đạt Học sinh giỏi cấp tỉnh, năm học 2025–2026. Cả họ tự hào về cháu!',
    );
  });
}
