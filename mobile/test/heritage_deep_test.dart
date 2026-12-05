import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';

// Nếp nhà: người sửa gần nhất, quyền sửa ở Dòng họ, dịp lễ sắp tới.
void main() {
  test('edits record who changed the article; clan needs Ban lễ nghi', () {
    final s = FamilyHubState.sample();
    final a = s.heritageArticles.firstWhere((x) => x.spaceOwner == AppSpace.clan);
    s.setActingMember('cm1'); // clan admin
    s.updateHeritageArticle(a.copyWith(summary: 'Sửa tóm tắt'));
    final after = s.heritageArticles.firstWhere((x) => x.id == a.id);
    expect(after.editedBy, s.actingDisplayName);
    expect(HeritageArticle.fromJson(after.toJson()).editedBy, s.actingDisplayName);
    s.setActingMember('cm2'); // branch editor without rites duty
    s.updateHeritageArticle(after.copyWith(summary: 'Không được sửa'));
    expect(s.heritageArticles.firstWhere((x) => x.id == a.id).summary, 'Sửa tóm tắt');
  });

  test('clan occasions list giỗ with who looks after them', () {
    final s = FamilyHubState.sample();
    s.setActingMember('cm1');
    s.setClanDuty('cm2', ClanDuty.rites, true);
    final occ = s.clanOccasions(days: 400);
    expect(occ, isNotEmpty);
    expect(occ.first.keepers, contains('Tuấn'));
  });
}
