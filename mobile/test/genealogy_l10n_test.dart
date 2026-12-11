import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:family_hub/features/genealogy/presentation/tomb_journey_screen.dart';
import 'package:family_hub/l10n/app_localizations.dart';

ClanMember grave(String id, {String place = ''}) => ClanMember(
      id: id,
      name: id,
      relation: '',
      branch: '',
      generation: 1,
      isAlive: false,
      burialPlace: place,
      burialNote: 'Gốc đa',
      side: 'PATERNAL',
    );

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('chữ Gia phả đếm số đúng ở cả hai ngôn ngữ', () {
    expect(vi.commonPeopleCount(3), '3 người');
    expect(en.commonPeopleCount(1), '1 person');
    expect(en.commonPeopleCount(4), '4 people');

    expect(vi.genealogyChildCount(2), '2 con');
    expect(en.genealogyChildCount(1), '1 child');
    expect(en.genealogyChildCount(2), '2 children');

    expect(vi.genealogyAddedChildren(3), 'Đã thêm 3 người con.');
    expect(en.genealogyAddedChildren(1), 'Added 1 child.');

    expect(vi.genealogyImportAdded(5), 'Đã thêm 5 người.');
    expect(en.genealogyImportAdded(1), 'Added 1 person.');

    expect(vi.commonGeneration(4), 'Đời 4');
    expect(vi.commonDeceased, 'đã khuất');
  });

  test('mộ chưa ghi nơi an nghỉ đứng cuối, theo ngôn ngữ của máy', () {
    final members = [grave('a'), grave('b', place: 'Nghĩa trang Đông Sơn')];

    final viGroups = tombGroups(members, vi);
    expect(viGroups.keys.toList(), ['Nghĩa trang Đông Sơn', 'Chưa ghi nơi an nghỉ']);

    final enGroups = tombGroups(members, en);
    expect(enGroups.keys.toList(), ['Nghĩa trang Đông Sơn', 'Resting place not recorded']);
  });

  test('mục "tất cả các chi" không trùng tên chi nào và lọc ra mọi người', () {
    final g = GenealogyState.sample();
    expect(g.availableBranches.first, GenealogyState.allBranches);
    expect(g.availableBranches.where((b) => b == GenealogyState.allBranches).length, 1);
    expect(g.searchMembers().length, g.members.length);
    expect(
      g.searchMembers(branch: GenealogyState.allBranches).length,
      g.members.length,
    );
  });
}
