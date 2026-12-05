import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:family_hub/features/genealogy/widgets/spouse_palette.dart';

// Gia phả: người có hai vợ — thứ tự vợ cố định, con chia theo mẹ.
void main() {
  test('two wives keep their order; children are grouped by mother', () {
    final g = FamilyHubState.sample().genealogy;
    final root = g.members.firstWhere((m) => m.parentId == null && m.side == 'PATERNAL');
    ClanMember add(String id, String name, {String? parent, String? mother, String side = 'PATERNAL', int gen = 2, String gender = 'male', int? year}) {
      final m = ClanMember(id: id, name: name, relation: '', branch: root.branch, generation: gen,
          isAlive: true, parentId: parent, motherId: mother, side: side, gender: gender, birthYear: year);
      expect(g.addMember(m).valid, isTrue);
      return m;
    }
    final ong = add('ong', 'Nguyễn Văn Ông', parent: root.id);
    final ca = add('ca', 'Trần Thị Cả', side: 'SPOUSE', gender: 'female');
    final hai = add('hai', 'Lê Thị Hai', side: 'SPOUSE', gender: 'female');
    g.setMarriage(ong.id, ca.id, 'married');
    g.setMarriage(ong.id, hai.id, 'married');
    final a = add('ka', 'Nguyễn Văn A', parent: ong.id, mother: ca.id, gen: 3, year: 1950);
    final b = add('kb', 'Nguyễn Văn B', parent: ong.id, mother: hai.id, gen: 3, year: 1955);
    final c = add('kc', 'Nguyễn Thị C', parent: ong.id, mother: ca.id, gen: 3, gender: 'female', year: 1952);

    final wives = g.marriagesOf(ong.id).map((m) => m.person.id).toList();
    expect(wives, [ca.id, hai.id]);
    final groups = g.childrenBySpouse(ong.id);
    expect(groups.map((x) => x.spouse?.id), [ca.id, hai.id]);
    expect(groups.first.kids.map((k) => k.id), [a.id, c.id]);
    expect(groups.last.kids.map((k) => k.id), [b.id]);
    // From the wife's side, her children are found through motherId.
    expect(g.childrenBySpouse(hai.id).expand((x) => x.kids).map((k) => k.id), [b.id]);
  });

  test('spouse labels', () {
    expect(spouseOrdinal(0, 1, female: true), 'Vợ');
    expect(spouseOrdinal(0, 2, female: true), 'Vợ cả');
    expect(spouseOrdinal(1, 2, female: true), 'Vợ hai');
    expect(spouseOrdinal(1, 2, female: false), 'Chồng thứ 2');
  });
}
