import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/features/genealogy/data/branch_merge.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:family_hub/features/genealogy/presentation/kinship_lookup_screen.dart';
import 'package:family_hub/features/genealogy/presentation/tomb_journey_screen.dart';

ClanMember p(String id, String name, int gen, {String? parent, int? year, String phone = ''}) =>
    ClanMember(
      id: id,
      name: name,
      relation: '',
      branch: '',
      generation: gen,
      isAlive: true,
      parentId: parent,
      birthYear: year,
      phone: phone,
      side: 'PATERNAL',
    );

/// A branch sent from another tree, anchored on Nguyễn Bá Thứ (m3).
BranchPackage samplePackage() => BranchPackage(
      rootId: 'x1',
      senderId: 'x3',
      senderName: 'Nguyễn Văn Mới',
      clanName: 'Chi Thứ',
      members: [
        p('x1', 'Nguyễn Bá Thứ', 2),
        p('x2', 'Nguyen Hung', 3, parent: 'x1', phone: '0999999999'),
        p('x3', 'Nguyễn Văn Mới', 3, parent: 'x1'),
        p('x4', 'Nguyễn Khắc Cường', 3, parent: 'x1'),
        p('x5', 'Nguyễn Thị Cháu', 4, parent: 'x3'),
        p('x9', 'Người Ngoài', 1),
      ],
    );

void main() {
  group('Kinship lookup', () {
    test('both directions and the nearest common ancestor', () {
      final s = FamilyHubState.sample();
      expect(kinshipCall(s, 'm5', 'm4'), 'Anh họ');
      expect(kinshipCall(s, 'm4', 'm5'), 'Em họ');
      expect(kinshipCall(s, 'm5', 'm6'), 'Vợ');
      final path = commonAncestorPath(s.genealogy, 'm5', 'm4')!;
      expect(path.ancestor.id, 'm1');
      expect(path.up.map((m) => m.id), ['m5', 'm3']);
      expect(path.down.map((m) => m.id), ['m2', 'm4']);
      // In-laws share no ancestor on the tree.
      expect(commonAncestorPath(s.genealogy, 'm5', 'm7'), isNull);
    });
  });

  group('Tomb journey', () {
    test('graves grouped by cemetery, route through every point', () {
      final s = FamilyHubState.sample();
      final groups = tombGroups(s.genealogy.members);
      expect(groups.length, 2);
      final dongSon = groups.entries
          .firstWhere((e) => e.key.contains('Đông Sơn'))
          .value
          .map((m) => m.id);
      expect(dongSon, containsAll(['m2', 'm3']));
      final url = tombRouteUrl(groups.values.expand((e) => e).toList())!;
      expect(url, contains('destination='));
      expect(Uri.decodeComponent(url).split('|').length, 3 - 1);
    });

    test('grave condition is saved', () {
      final s = FamilyHubState.sample();
      final m1 = s.genealogy.findMember('m1')!;
      s.genealogy.updateMember(
          m1.copyWith(graveStatus: 'needsRepair', graveStatusNote: 'Nứt bia'));
      final back = GenealogyState()..loadFromJson(s.genealogy.toJson());
      expect(back.findMember('m1')!.graveStatus, 'needsRepair');
      expect(back.findMember('m1')!.graveStatusNote, 'Nứt bia');
    });
  });

  group('Branch merge', () {
    test('code round trip', () {
      final s = FamilyHubState.sample();
      final code = exportBranch(s.genealogy, 'm3',
          senderId: 'm5', senderName: 'Hùng', clanName: 'Họ Nguyễn');
      final pkg = parseBranch(code)!;
      expect(pkg.rootId, 'm3');
      expect(pkg.members.map((m) => m.id), containsAll(['m3', 'm5', 'm8', 'm6']));
      expect(parseBranch('không phải mã'), isNull);
    });

    test('preview: green, yellow, red and skipped', () {
      final s = FamilyHubState.sample();
      final pkg = samplePackage();
      final anchors = suggestAnchors(pkg, s.genealogy);
      expect(anchors.first.incoming.id, 'x1');
      expect(anchors.first.mine.id, 'm3');
      final plan = planMerge(pkg, 'x1', s.genealogy, 'm3');
      expect(plan.count(MergeKind.merge), 2); // anchor + Hùng
      expect(plan.count(MergeKind.add), 2); // Mới + Cháu
      expect(plan.count(MergeKind.conflict), 1); // Cường under another father
      expect(plan.skipped, 1);
    });

    test('merge needs every conflict answered, then can be undone', () {
      final s = FamilyHubState.sample();
      final before = s.genealogy.members.length;
      final plan = planMerge(samplePackage(), 'x1', s.genealogy, 'm3');
      expect(s.applyBranchMerge(plan, {}), isNull);
      expect(s.genealogy.members.length, before);

      final summary = s.applyBranchMerge(plan, {'x4': false})!;
      expect(summary, contains('thêm 3'));
      expect(s.genealogy.members.length, before + 3);
      // Differences go to the story, nothing lost.
      expect(s.genealogy.findMember('m5')!.biography,
          contains('Theo nhánh ghép'));
      // The sender is now a branch editor of the clan.
      final sender = s.spaceSettings(AppSpace.clan).members.firstWhere(
          (m) => s.genealogy.findMember(m.effectivePersonId)?.name ==
              'Nguyễn Văn Mới');
      expect(sender.accessLevel, SpaceAccessLevel.manager);

      final merge = s.recentMerges.single;
      expect(s.undoBranchMerge(merge.id), isTrue);
      expect(s.genealogy.members.length, before);
      expect(s.recentMerges, isEmpty);
    });
  });
}
