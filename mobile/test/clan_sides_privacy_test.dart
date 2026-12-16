import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';

/// Ids of giỗ shown in the calendar over a whole lunar year.
Set<String> giOverYear(FamilyHubState s) => s
    .unifiedEventsInRange(DateTime(2026, 1, 1), DateTime(2026, 12, 31),
        typeFilter: CalendarSourceType.anniversary)
    .where((i) => i.id.startsWith('u_anniv_'))
    .map((i) => i.sourceId)
    .toSet();

void main() {
  group('DEC-005 sides and giỗ scope', () {
    test('scope 1 shows fewer giỗ than the whole clan', () {
      final s = FamilyHubState.sample();
      final scoped = giOverYear(s);
      s.updateSpaceSettings(
          s.spaceSettings(AppSpace.clan).copyWith(anniversaryScope: 3));
      final all = giOverYear(s);
      expect(all.containsAll(scoped), isTrue);
      expect(all.length, greaterThanOrEqualTo(scoped.length));
      // The founder (Giỗ Tổ) is always reminded.
      final minGen = s.genealogy.members
          .map((m) => m.generation)
          .reduce((a, b) => a < b ? a : b);
      final founder =
          s.genealogy.members.firstWhere((m) => m.generation == minGen);
      expect(s.isAnniversaryInScope(founder), isTrue);
    });

    test('a giỗ carries its family side', () {
      final s = FamilyHubState.sample();
      s.updateSpaceSettings(
          s.spaceSettings(AppSpace.clan).copyWith(anniversaryScope: 3));
      final items = s
          .unifiedEventsInRange(DateTime(2026, 1, 1), DateTime(2026, 12, 31),
              typeFilter: CalendarSourceType.anniversary)
          .where((i) => i.id.startsWith('u_anniv_'));
      expect(items, isNotEmpty);
      for (final i in items) {
        expect(['noi', 'ngoai', 'thongGia'], contains(i.familySide));
      }
      final maternal = ClanMember(
        id: 'x',
        name: 'Ông ngoại',
        relation: 'Ông ngoại',
        branch: '',
        generation: 1,
        isAlive: false,
        side: 'MATERNAL',
      );
      expect(s.familySideOf(maternal), 'ngoai');
    });
  });

  group('DEC-006 privacy rings', () {
    test('close family and my own family see the phone; others do not', () {
      final s = FamilyHubState.sample();
      expect(s.canSeeContactOf('m6'), isTrue); // wife, my family
      // A distant clan member: not under my grandparents, not my family.
      const far = ClanMember(
        id: 'far1',
        name: 'Nguyễn Văn Xa',
        relation: 'Họ hàng xa',
        branch: 'Chi 5',
        generation: 3,
        isAlive: true,
        phone: '0900000001',
        side: 'PATERNAL',
      );
      s.genealogy.addMember(far);
      expect(s.closeFamilyIds().contains('far1'), isFalse);
      expect(s.canSeeContactOf('far1'), isFalse);
      s.genealogy.updateMember(far.copyWith(shareContactWithClan: true));
      expect(s.canSeeContactOf('far1'), isTrue);
    });
  });

  group('DEC-006 marriages and adoption', () {
    test('a divorce keeps the record; the new marriage is current', () {
      final g = GenealogyState.sample();
      final a = g.members.firstWhere((m) => m.isAlive).id;
      final others =
          g.members.where((m) => m.id != a).map((m) => m.id).toList();
      g.setMarriage(a, others[0], '');
      g.setMarriage(a, others[0], 'divorced');
      g.setMarriage(a, others[1], '');
      final list = g.marriagesOf(a);
      expect(list.first.person.id, others[1]);
      expect(list.first.status, '');
      expect(
          list.any((m) => m.person.id == others[0] && m.status == 'divorced'),
          isTrue);
      expect(g.findMember(a)!.spouseId, others[1]);
    });

    test('adopted child is remembered through save and load', () {
      final g = GenealogyState.sample();
      final child = g.members.firstWhere((m) => m.parentId != null).id;
      g.setAdopted(child, true);
      final back = GenealogyState()..loadFromJson(g.toJson());
      expect(back.isAdopted(child), isTrue);
    });
  });

  group('DEC-006 self edit and change requests', () {
    test('I can edit myself; structure changes wait for admins', () async {
      final storage = MemoryKeyValueStore();
      final s = FamilyHubState.sample(storage: storage);
      expect(s.canSelfEditTreePerson(s.currentActorPersonId), isTrue);
      final target =
          s.genealogy.members.firstWhere((m) => m.generation > 1).id;
      final req = s.requestTreeChange(personId: target, kind: 'remove')!;
      expect(s.pendingTreeChanges.map((r) => r.id), contains(req.id));
      s.resolveTreeChange(req.id, approve: true);
      expect(s.genealogy.findMember(target), isNull);
      expect(s.pendingTreeChanges, isEmpty);
    });
  });
}
