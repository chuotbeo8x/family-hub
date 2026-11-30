import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';

// Két giấy tờ: của ai, số giấy tờ che bớt, nhiều trang ảnh.
void main() {
  test('owner, number and pages are kept; number is masked', () {
    const d = VaultDocument(
      id: 'v1', title: 'CCCD Mai', type: 'CCCD', encryptedSize: '', updatedAt: '',
      ownerName: 'Trần Thị Mai', docNumber: '001190012345',
      encryptedFilePath: '/a.enc', ivBase64: 'iv0',
      pagePaths: ['/b.enc'], pageIvs: ['iv1'],
    );
    expect(d.pageCount, 2);
    expect(d.maskedNumber.startsWith('0011'), isTrue);
    expect(d.maskedNumber.endsWith('2345'), isTrue);
    expect(d.maskedNumber.contains('•'), isTrue);
    final back = VaultDocument.fromJson(d.toJson());
    expect(back.ownerName, 'Trần Thị Mai');
    expect(back.pagePaths, ['/b.enc']);
    expect(back.pageIvs, ['iv1']);
    final cleared = d.copyWith(clearPhotos: true);
    expect(cleared.pageCount, 0);
  });
}
