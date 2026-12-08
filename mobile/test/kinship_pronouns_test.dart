import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/state/identity_models.dart';
import 'package:flutter_test/flutter_test.dart';

// Xưng hô trong lời hỏi thăm: so nguyên từ đầu của quan hệ, không nhầm
// "con gái" thành "cô", "chồng" thành "ông", "bác" thành "bà".
void main() {
  String msg(String relation, String name, {PersonGender? me}) {
    final p = FamilyHubState.kinshipPronounsForTest(relation, name, selfGender: me);
    final self = p.selfPronoun[0].toUpperCase() + p.selfPronoun.substring(1);
    return '${p.targetCall} ơi, dạo này ${p.you} có khỏe không${p.a}? $self nhớ ${p.you} lắm.';
  }

  test('con gái: bố/mẹ gọi con, không thành "Cô"', () {
    expect(msg('Con gái', 'Nguyễn Vũ Khánh Vy', me: PersonGender.male),
        'Vy ơi, dạo này con có khỏe không? Bố nhớ con lắm.');
    expect(msg('Con trai út', 'Nguyễn Minh An', me: PersonGender.female),
        'An ơi, dạo này con có khỏe không? Mẹ nhớ con lắm.');
  });

  test('ông bà, cha mẹ, cô chú bác giữ đúng vai', () {
    expect(msg('Mẹ', 'Nguyễn Thị Hoa'),
        'Mẹ Hoa ơi, dạo này mẹ có khỏe không ạ? Con nhớ mẹ lắm.');
    expect(msg('Bà nội', 'Trần Thị Lành'),
        'Bà Lành ơi, dạo này bà có khỏe không ạ? Cháu nhớ bà lắm.');
    expect(msg('Bác', 'Nguyễn Văn Cả'),
        'Bác Cả ơi, dạo này bác có khỏe không ạ? Cháu nhớ bác lắm.');
    expect(msg('Cô', 'Nguyễn Thị Lan'),
        'Cô Lan ơi, dạo này cô có khỏe không ạ? Cháu nhớ cô lắm.');
  });

  test('vợ chồng, anh chị em', () {
    expect(msg('Chồng', 'Lê Văn Nam'),
        'Nam ơi, dạo này anh có khỏe không? Em nhớ anh lắm.');
    expect(msg('Vợ', 'Vũ Thị Thu Trang'),
        'Trang ơi, dạo này em có khỏe không? Anh nhớ em lắm.');
    expect(msg('Chị gái', 'Nguyễn Thị Mai'),
        'Chị Mai ơi, dạo này chị có khỏe không ạ? Em nhớ chị lắm.');
  });

  test('người lớn tuổi: con và chồng không bị tính là người lớn', () {
    expect(FamilyHubState.isElderRelationForTest('Con gái'), isFalse);
    expect(FamilyHubState.isElderRelationForTest('Chồng'), isFalse);
    expect(FamilyHubState.isElderRelationForTest('Bà ngoại'), isTrue);
    expect(FamilyHubState.isElderRelationForTest('Chú'), isTrue);
  });
}
