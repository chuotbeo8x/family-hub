import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:family_hub/features/genealogy/data/genealogy_table.dart';
import 'package:family_hub/features/genealogy/presentation/genealogy_table_screens.dart';

// Gia phả: giới tính, mẹ, thứ tự anh em, thêm nhanh, đinh, thu gọn,
// nhập/xuất bảng, lịch sử sửa, thứ tự in sách.
void main() {
  test('old saves get a gender; stored gender wins over the guess', () {
    final m = ClanMember.fromJson({
      'id': 'x', 'name': 'Nguyễn Thị Lan', 'relation': 'Con gái', 'branch': '', 'generation': 3,
    });
    expect(m.gender, 'female');
    expect(ClanMember.guessGender('Nguyễn Khắc Tùng', 'Cha'), 'male');
    expect(ClanMember.guessGender('Lê Minh', 'Vợ'), 'female');
    final set = ClanMember.fromJson({...m.toJson(), 'gender': 'male'});
    expect(set.isMale, isTrue);
  });

  test('quick add: child gets father, generation, branch and next order', () {
    final g = GenealogyState.sample();
    final dad = g.findMember('m3')!;
    final before = g.childrenOf('m3').length;
    expect(g.addChildOf(dad, name: 'Nguyễn Văn Út', gender: 'male', birthYear: 1990).valid, isTrue);
    final kid = g.childrenOf('m3').last;
    expect(kid.name, 'Nguyễn Văn Út');
    expect(kid.generation, dad.generation + 1);
    expect(kid.branch, dad.branch);
    expect(kid.birthOrder, before + 1);
    expect(g.siblingLabel(kid), contains('út'));
  });

  test('two wives: each child keeps its mother; eldest first', () {
    final g = GenealogyState.sample();
    final dad = g.findMember('m3')!;
    g.addSpouseOf(dad, name: 'Bà Cả');
    g.addSpouseOf(dad, name: 'Bà Hai');
    final wives = g.spousesOf('m3').where((w) => w.name.startsWith('Bà')).toList();
    expect(wives.length, greaterThanOrEqualTo(2));
    g.addChildOf(dad, name: 'Con bà hai', gender: 'female', motherId: wives.last.id);
    final c = g.childrenOf('m3').firstWhere((x) => x.name == 'Con bà hai');
    expect(c.motherId, wives.last.id);
    final sorted = GenealogyState.sortSiblings([
      c.copyWith(birthOrder: 3),
      c.copyWith(birthOrder: 1, name: 'Anh cả'),
    ]);
    expect(sorted.first.name, 'Anh cả');
  });

  test('several children from lines', () {
    final g = GenealogyState.sample();
    final dad = g.findMember('m2')!;
    final n = g.addChildrenFromLines(dad, ['Nguyễn Văn Bình, 1975', 'Nguyễn Thị Hoa, nữ, 1978', 'Nguyễn Văn Cả, 1950, đã mất']);
    expect(n, 3);
    final kids = g.childrenOf('m2');
    expect(kids.firstWhere((k) => k.name == 'Nguyễn Thị Hoa').isFemale, isTrue);
    expect(kids.firstWhere((k) => k.name == 'Nguyễn Văn Bình').birthYear, 1975);
    expect(kids.firstWhere((k) => k.name == 'Nguyễn Văn Cả').isAlive, isFalse);
  });

  test('a father added above the root shifts everyone down a generation', () {
    final g = GenealogyState.sample();
    final root = g.findMember('m1')!;
    expect(g.addParentOf(root, name: 'Cụ Tổ').valid, isTrue);
    final top = g.members.firstWhere((m) => m.name == 'Cụ Tổ');
    expect(top.generation, 1);
    expect(g.findMember('m1')!.generation, 2);
    expect(g.findMember('m1')!.parentId, top.id);
  });

  test('đinh counts living men of the paternal tree', () {
    final g = GenealogyState.sample();
    final before = g.dinhCount();
    g.addChildOf(g.findMember('m3')!, name: 'Nguyễn Văn Mới', gender: 'male');
    g.addChildOf(g.findMember('m3')!, name: 'Nguyễn Thị Mới', gender: 'female');
    expect(g.dinhCount(), before + 1);
    final st = g.stats();
    expect(st.total, greaterThan(5));
    expect(st.alive + st.dead, st.total);
  });

  test('big sample clan: ~150 people, folded by default, book order by line', () {
    final s = FamilyHubState.sample(withDemoExtras: true);
    final g = s.genealogy;
    final paternal = g.members.where((m) => m.side == 'PATERNAL' || m.side == 'SELF').length;
    expect(paternal, greaterThan(120));
    expect(g.stats().generations, greaterThanOrEqualTo(7));
    expect(g.spousesOf('demo_g_chi3').length, 2);
    expect(g.isAdopted('demo_g_adopted'), isTrue);
    final folded = g.defaultCollapsed();
    expect(folded, isNotEmpty);
    expect(folded.intersection({...g.ancestorsOf(g.egoMemberId), g.egoMemberId}), isEmpty);
    final book = g.bookOrder();
    expect(book.first.id, 'm1');
    // In the paternal tree a father always comes before his children.
    final pos = {for (var i = 0; i < book.length; i++) book[i].id: i};
    for (final m in book.where((m) => m.side == 'PATERNAL' || m.side == 'SELF')) {
      if (m.parentId != null && pos.containsKey(m.parentId)) {
        expect(pos[m.parentId]! < pos[m.id]!, isTrue);
      }
    }
    expect(g.history, isEmpty); // sample data is not "edits"
  });

  test('export then import a table: same people, fathers linked', () {
    final g = GenealogyState();
    const table = 'Mã\tHọ và tên\tGiới tính\tĐời\tChi\tMã cha\tNăm sinh\tNăm mất\tGiỗ (âm, ngày/tháng)\n'
        '1\tNguyễn Văn Gốc\tNam\t1\tChi 9\t\t1900\t1970\t15/3\n'
        '3\tNguyễn Thị Con\tNữ\t\t\t1\t1932\t\t\n'
        '2\tNguyễn Văn Con\tNam\t\t\tNguyễn Văn Gốc\t1930\t\t\n'
        '4\tNguyễn Văn Lạc\tNam\t\t\tKhông Có Ai\t1960\t\t\n';
    final dry = importGenealogyTable(g, table, dryRun: true);
    expect(dry.added, 3);
    expect(dry.problems, hasLength(1));
    final r = importGenealogyTable(g, table);
    expect(r.added, 3);
    final root = g.members.firstWhere((m) => m.name == 'Nguyễn Văn Gốc');
    expect(root.isAlive, isFalse);
    expect(root.deathLunarDay, 15);
    expect(root.deathYear, 1970);
    final son = g.members.firstWhere((m) => m.name == 'Nguyễn Văn Con');
    expect(son.parentId, root.id);
    expect(son.generation, 2);
    expect(son.branch, 'Chi 9');
    expect(g.members.firstWhere((m) => m.name == 'Nguyễn Thị Con').isFemale, isTrue);
    // Importing again skips the people already there.
    expect(importGenealogyTable(g, table).skipped, 3);
    final csv = exportGenealogyCsv(g);
    expect(csv.startsWith('﻿'), isTrue);
    expect(csv, contains('Nguyễn Văn Gốc'));
    expect(csv.split('\r\n').first, contains('Họ và tên'));
  });

  test('edits are logged with who and what; saved and read back', () {
    final g = GenealogyState.sample()..actorName = () => 'Thư ký Hùng';
    final m = g.findMember('m4')!;
    g.updateMember(m.copyWith(phone: '0900000000', birthYear: 1971));
    final e = g.historyOf('m4').first;
    expect(e.byName, 'Thư ký Hùng');
    expect(e.detail, contains('số điện thoại'));
    expect(e.detail, contains('năm sinh'));
    g.addChildOf(m, name: 'Bé Mới', gender: 'male');
    expect(g.history.first.action, 'add');
    final back = GenealogyState()..loadFromJson(g.toJson());
    expect(back.history.length, g.history.length);
    expect(back.findMember('m4')!.birthYear, 1971);
  });

  test('repeated same edits on one day collapse into one history line', () {
    final g = GenealogyState.sample()..actorName = () => 'Chuột Béo';
    final m = g.findMember('m4')!;
    for (var i = 0; i < 4; i++) {
      g.updateMember(g.findMember('m4')!.copyWith(phone: '090000000$i'));
    }
    g.updateMember(g.findMember('m4')!.copyWith(birthYear: 1972));
    final groups = groupedPersonHistory(g, m.id);
    expect(groups.length, 2);
    expect(groups.first.count, 1); // newest: năm sinh
    expect(groups.last.count, 4); // 4 lần sửa số điện thoại gộp lại
    expect(g.historyOf(m.id).length, 5);
  });
}
