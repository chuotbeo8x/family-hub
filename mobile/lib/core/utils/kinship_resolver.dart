import '../../features/genealogy/data/genealogy_state.dart';
import '../state/identity_models.dart';

/// Computes relative Vietnamese kinship label from [egoId]'s perspective to [targetId]
/// using the neutral family/clan graph (`PARENT_CHILD` and `SPOUSE` edges) + gender + birthYear.
class RelativeKinshipResolver {
  RelativeKinshipResolver._();

  static String resolve({
    required String? egoId,
    required String? targetId,
    // Not needed when [graph] is given: it already holds them.
    List<ClanMember> members = const [],
    List<RelationEdge> edges = const [],
    Map<String, PersonRecord> persons = const {},
    String fallbackRelation = 'Thành viên',
    KinshipGraph? graph,
  }) {
    if (egoId == null || targetId == null || egoId.isEmpty || targetId.isEmpty) {
      return fallbackRelation;
    }
    if (egoId == targetId) return 'Bản thân';

    final g = graph ?? KinshipGraph.build(members: members, edges: edges);
    final memberMap = g.memberMap;
    final ego = memberMap[egoId];
    final target = memberMap[targetId];
    if (ego == null || target == null) return fallbackRelation;
    final parentsOf = g.parentsOf;
    final childrenOf = g.childrenOf;
    final activeSpousesOf = g.activeSpousesOf;

    PersonGender genderOf(String id) {
      final p = persons[id];
      if (p != null && p.gender != PersonGender.other) return p.gender;
      final m = memberMap[id];
      if (m == null) return PersonGender.other;
      if (m.gender == 'male') return PersonGender.male;
      if (m.gender == 'female') return PersonGender.female;
      final text = ' ${m.name} ${m.relation} '.toLowerCase();
      if (text.contains('bố vợ') || // l10n-ignore: relation token
          text.contains('cha vợ') || // l10n-ignore: relation token
          text.contains('bố chồng') || // l10n-ignore: relation token
          text.contains('cha chồng') || // l10n-ignore: relation token
          text.contains('anh vợ') || // l10n-ignore: relation token
          text.contains('anh chồng') || // l10n-ignore: relation token
          text.contains('em rể') || // l10n-ignore: relation token
          text.contains('con rể') || // l10n-ignore: relation token
          text.contains('chú rể') || // l10n-ignore: relation token
          text.contains('ông ngoại') || // l10n-ignore: relation token
          text.contains('ông nội')) { // l10n-ignore: relation token
        return PersonGender.male;
      }
      if (text.contains('mẹ vợ') || // l10n-ignore: relation token
          text.contains('mẹ chồng') || // l10n-ignore: relation token
          text.contains('chị vợ') || // l10n-ignore: relation token
          text.contains('chị dâu') || // l10n-ignore: relation token
          text.contains('em dâu') || // l10n-ignore: relation token
          text.contains('con dâu') || // l10n-ignore: relation token
          text.contains('cô dâu') || // l10n-ignore: relation token
          text.contains('bà ngoại') || // l10n-ignore: relation token
          text.contains('bà nội')) { // l10n-ignore: relation token
        return PersonGender.female;
      }
      if (text.contains('thị ') ||
          text.contains('bà ') ||
          text.contains('mẹ') ||
          text.contains('vợ') ||
          text.contains('cô ') ||
          text.contains('dì') ||
          text.contains('con gái') ||
          text.contains('chị') ||
          text.contains('con dâu')) {
        return PersonGender.female;
      }
      if (text.contains('ông ') ||
          text.contains('bố') ||
          text.contains('chồng') ||
          text.contains('bác cả') ||
          text.contains('chú') ||
          text.contains('con trai') ||
          text.contains('anh ') ||
          text.contains('văn ') ||
          text.contains('khắc ') ||
          text.contains('bá ')) {
        return PersonGender.male;
      }
      return PersonGender.other;
    }

    bool isOlderThan(ClanMember a, ClanMember b, {bool fallbackGen = false}) {
      if (a.birthYear != null &&
          b.birthYear != null &&
          a.birthYear != b.birthYear) {
        return a.birthYear! < b.birthYear!;
      }
      if (a.birthOrder != null &&
          b.birthOrder != null &&
          a.birthOrder != b.birthOrder) {
        return a.birthOrder! < b.birthOrder!;
      }
      return fallbackGen ? a.generation < b.generation : false;
    }

    final tGender = genderOf(targetId);
    final egoGender = genderOf(egoId);
    final egoSpouses = activeSpousesOf[egoId] ?? const <String>[];

    // 1. Direct spouse
    if (egoSpouses.contains(targetId)) {
      if (tGender == PersonGender.female) return 'Vợ';
      if (tGender == PersonGender.male) return 'Chồng';
      return 'Vợ / Chồng';
    }

    // 2. Direct parent
    final egoParents = parentsOf[egoId] ?? const <String>{};
    if (egoParents.contains(targetId)) {
      if (tGender == PersonGender.female) return 'Mẹ';
      if (tGender == PersonGender.male) return 'Bố';
      return 'Bố / Mẹ';
    }

    // 3. Direct child
    final egoChildren = childrenOf[egoId] ?? const <String>{};
    if (egoChildren.contains(targetId)) {
      if (tGender == PersonGender.female) return 'Con gái';
      if (tGender == PersonGender.male) return 'Con trai';
      return 'Con';
    }

    // 4. Parents-in-law (parents of ego's spouse)
    for (final egoSpouse in egoSpouses) {
      final spouseParents = parentsOf[egoSpouse] ?? const <String>{};
      if (spouseParents.contains(targetId)) {
        final suffix = egoGender == PersonGender.female ? 'chồng' : 'vợ';
        if (tGender == PersonGender.female) return 'Mẹ $suffix';
        if (tGender == PersonGender.male) return 'Bố $suffix';
        return 'Bố/Mẹ $suffix';
      }
    }

    // 5. Child-in-law (spouse of ego's child)
    for (final childId in egoChildren) {
      if ((activeSpousesOf[childId] ?? const <String>[]).contains(targetId)) {
        if (tGender == PersonGender.female) return 'Con dâu';
        if (tGender == PersonGender.male) return 'Con rể';
        return 'Con dâu / rể';
      }
    }

    // 6. Siblings (share at least one parent)
    for (final pId in egoParents) {
      if ((childrenOf[pId] ?? const <String>{}).contains(targetId)) {
        final older = isOlderThan(target, ego, fallbackGen: true);
        if (older) {
          return tGender == PersonGender.female ? 'Chị gái' : 'Anh trai';
        }
        return tGender == PersonGender.female ? 'Em gái' : 'Em trai';
      }
    }

    // 7. Grandparents & Great-grandparents
    for (final pId in egoParents) {
      final pGender = genderOf(pId);
      final sideLabel = pGender == PersonGender.female ? 'ngoại' : 'nội';
      final gpSet = parentsOf[pId] ?? const <String>{};
      if (gpSet.contains(targetId)) {
        if (tGender == PersonGender.female) return 'Bà $sideLabel';
        if (tGender == PersonGender.male) return 'Ông $sideLabel';
        return 'Ông/Bà $sideLabel';
      }
      for (final gpId in gpSet) {
        if ((parentsOf[gpId] ?? const <String>{}).contains(targetId)) {
          return tGender == PersonGender.female
              ? 'Cụ bà ($sideLabel)'
              : 'Cụ ông ($sideLabel)';
        }
        // Uncle / Aunt (sibling of parent)
        if ((childrenOf[gpId] ?? const <String>{}).contains(targetId) &&
            targetId != pId) {
          final parentObj = memberMap[pId];
          final olderThanParent = parentObj != null &&
              isOlderThan(target, parentObj);
          if (sideLabel == 'nội') {
            if (olderThanParent) return 'Bác';
            return tGender == PersonGender.female ? 'Cô' : 'Chú';
          } else {
            return tGender == PersonGender.female ? 'Dì' : 'Cậu';
          }
        }
        // Cousin (child of parent's sibling)
        for (final auntUncle in (childrenOf[gpId] ?? const <String>{})) {
          if (auntUncle == pId) continue;
          if ((childrenOf[auntUncle] ?? const <String>{}).contains(targetId)) {
            final older = isOlderThan(target, ego);
            if (older) {
              return tGender == PersonGender.female ? 'Chị họ' : 'Anh họ';
            }
            return 'Em họ';
          }
        }
      }
    }

    // 8. Grandchildren
    for (final cId in egoChildren) {
      if ((childrenOf[cId] ?? const <String>{}).contains(targetId)) {
        final cGender = genderOf(cId);
        return cGender == PersonGender.female ? 'Cháu ngoại' : 'Cháu nội';
      }
    }

    // 9. Generation difference fallback for distant clan members
    final genDiff = ego.generation - target.generation;
    if (genDiff >= 2) {
      return 'Tiền nhân (Đời ${target.generation})';
    }
    if (genDiff == 1) {
      return tGender == PersonGender.female ? 'Bác / Cô' : 'Bác / Chú';
    }
    if (genDiff == -1) {
      return 'Cháu (Đời ${target.generation})';
    }
    if (genDiff <= -2) {
      return genDiff == -2
          ? 'Cháu (Đời ${target.generation})' // l10n-ignore: kinship label
          : 'Chắt (Đời ${target.generation})'; // l10n-ignore: kinship label
    }
    return fallbackRelation;
  }
}

/// Who is whose parent, child and current spouse, worked out once from the
/// tree. It only depends on people and edges, so a list that asks for many
/// relations can build it once and pass it to every
/// [RelativeKinshipResolver.resolve] call instead of `members` and `edges`.
class KinshipGraph {
  final Map<String, ClanMember> memberMap;
  final Map<String, Set<String>> parentsOf;
  final Map<String, Set<String>> childrenOf;
  final Map<String, List<String>> activeSpousesOf;

  KinshipGraph._(this.memberMap, this.parentsOf, this.childrenOf, this.activeSpousesOf);

  factory KinshipGraph.build({
    required List<ClanMember> members,
    required List<RelationEdge> edges,
  }) {
    final memberMap = {for (final m in members) m.id: m};
    // Build adjacency helpers from both edges and member fields for resilience
    final parentsOf = <String, Set<String>>{};
    final childrenOf = <String, Set<String>>{};
    final activeSpousesOf = <String, List<String>>{};
    final divorcedPairs = <String>{};

    String pairKey(String a, String b) =>
        a.compareTo(b) <= 0 ? '$a|$b' : '$b|$a';

    void addActiveSpouse(String a, String b) {
      if (a.isEmpty || b.isEmpty || a == b) return;
      if (divorcedPairs.contains(pairKey(a, b))) return;
      final listA = activeSpousesOf.putIfAbsent(a, () => <String>[]);
      if (!listA.contains(b)) listA.add(b);
      final listB = activeSpousesOf.putIfAbsent(b, () => <String>[]);
      if (!listB.contains(a)) listB.add(a);
    }

    for (final e in edges) {
      if (e.type == 'PARENT_CHILD') {
        childrenOf.putIfAbsent(e.from, () => <String>{}).add(e.to);
        parentsOf.putIfAbsent(e.to, () => <String>{}).add(e.from);
      } else if (e.type == 'SPOUSE') {
        if (e.status == 'divorced') {
          divorcedPairs.add(pairKey(e.from, e.to));
        } else if (e.status.isEmpty) {
          addActiveSpouse(e.from, e.to);
        }
      }
    }
    for (final m in members) {
      if (m.parentId != null && m.parentId!.isNotEmpty) {
        parentsOf.putIfAbsent(m.id, () => <String>{}).add(m.parentId!);
        childrenOf.putIfAbsent(m.parentId!, () => <String>{}).add(m.id);
      }
      if (m.motherId != null && m.motherId!.isNotEmpty) {
        parentsOf.putIfAbsent(m.id, () => <String>{}).add(m.motherId!);
        childrenOf.putIfAbsent(m.motherId!, () => <String>{}).add(m.id);
      }
      if (m.spouseId != null && m.spouseId!.isNotEmpty) {
        addActiveSpouse(m.id, m.spouseId!);
      }
      for (final cid in m.childrenIds) {
        childrenOf.putIfAbsent(m.id, () => <String>{}).add(cid);
        parentsOf.putIfAbsent(cid, () => <String>{}).add(m.id);
      }
    }

    // Co-parent inference: only when a person has a single active spouse and
    // the child doesn't already record both parents (e.g. explicit motherId).
    final coParentAdds = <String, Set<String>>{};
    for (final entry in activeSpousesOf.entries) {
      final a = entry.key;
      if (entry.value.length != 1) continue;
      final b = entry.value.single;
      for (final childId in childrenOf[a] ?? const <String>{}) {
        final knownParents = parentsOf[childId] ?? const <String>{};
        if (knownParents.length <= 1) {
          coParentAdds.putIfAbsent(b, () => <String>{}).add(childId);
        }
      }
    }
    for (final entry in coParentAdds.entries) {
      final coParent = entry.key;
      childrenOf.putIfAbsent(coParent, () => <String>{}).addAll(entry.value);
      for (final childId in entry.value) {
        parentsOf.putIfAbsent(childId, () => <String>{}).add(coParent);
      }
    }

    return KinshipGraph._(memberMap, parentsOf, childrenOf, activeSpousesOf);
  }
}
