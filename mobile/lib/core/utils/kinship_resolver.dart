import '../../features/genealogy/data/genealogy_state.dart';
import '../state/identity_models.dart';

/// Computes relative Vietnamese kinship label from [egoId]'s perspective to [targetId]
/// using the neutral family/clan graph (`PARENT_CHILD` and `SPOUSE` edges) + gender + birthYear.
class RelativeKinshipResolver {
  RelativeKinshipResolver._();

  static String resolve({
    required String? egoId,
    required String? targetId,
    required List<ClanMember> members,
    required List<RelationEdge> edges,
    Map<String, PersonRecord> persons = const {},
    String fallbackRelation = 'Thành viên',
  }) {
    if (egoId == null || targetId == null || egoId.isEmpty || targetId.isEmpty) {
      return fallbackRelation;
    }
    if (egoId == targetId) return 'Bản thân';

    final memberMap = {for (final m in members) m.id: m};
    final ego = memberMap[egoId];
    final target = memberMap[targetId];
    if (ego == null || target == null) return fallbackRelation;

    // Build adjacency helpers from both edges and member fields for resilience
    final parentsOf = <String, Set<String>>{};
    final childrenOf = <String, Set<String>>{};
    final spouseOf = <String, String>{};

    for (final e in edges) {
      if (e.type == 'PARENT_CHILD') {
        childrenOf.putIfAbsent(e.from, () => <String>{}).add(e.to);
        parentsOf.putIfAbsent(e.to, () => <String>{}).add(e.from);
      } else if (e.type == 'SPOUSE') {
        spouseOf[e.from] = e.to;
        spouseOf[e.to] = e.from;
      }
    }
    for (final m in members) {
      if (m.parentId != null && m.parentId!.isNotEmpty) {
        parentsOf.putIfAbsent(m.id, () => <String>{}).add(m.parentId!);
        childrenOf.putIfAbsent(m.parentId!, () => <String>{}).add(m.id);
      }
      if (m.spouseId != null && m.spouseId!.isNotEmpty) {
        spouseOf[m.id] = m.spouseId!;
        spouseOf[m.spouseId!] = m.id;
      }
      for (final cid in m.childrenIds) {
        childrenOf.putIfAbsent(m.id, () => <String>{}).add(cid);
        parentsOf.putIfAbsent(cid, () => <String>{}).add(m.id);
      }
    }

    // Co-parent inference: if A is spouse of B, children of A are also children of B
    final coParentChildren = <String, Set<String>>{};
    for (final entry in spouseOf.entries) {
      final a = entry.key;
      final b = entry.value;
      final combined = <String>{
        ...?childrenOf[a],
        ...?childrenOf[b],
      };
      coParentChildren[a] = combined;
      for (final child in combined) {
        parentsOf.putIfAbsent(child, () => <String>{}).add(a);
        parentsOf.putIfAbsent(child, () => <String>{}).add(b);
      }
    }
    for (final entry in coParentChildren.entries) {
      childrenOf[entry.key] = entry.value;
    }

    PersonGender genderOf(String id) {
      final p = persons[id];
      if (p != null && p.gender != PersonGender.other) return p.gender;
      final m = memberMap[id];
      if (m == null) return PersonGender.other;
      final text = '${m.name} ${m.relation}'.toLowerCase();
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

    final tGender = genderOf(targetId);
    final egoGender = genderOf(egoId);

    // 1. Direct spouse
    if (spouseOf[egoId] == targetId) {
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
    final egoSpouse = spouseOf[egoId];
    if (egoSpouse != null) {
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
      if (spouseOf[childId] == targetId) {
        if (tGender == PersonGender.female) return 'Con dâu';
        if (tGender == PersonGender.male) return 'Con rể';
        return 'Con dâu / rể';
      }
    }

    // 6. Siblings (share at least one parent)
    for (final pId in egoParents) {
      if ((childrenOf[pId] ?? const <String>{}).contains(targetId)) {
        final older = (target.birthYear != null && ego.birthYear != null)
            ? target.birthYear! < ego.birthYear!
            : target.generation < ego.generation;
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
          final olderThanParent =
              target.birthYear != null && parentObj?.birthYear != null
                  ? target.birthYear! < parentObj!.birthYear!
                  : false;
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
            final older = (target.birthYear != null && ego.birthYear != null)
                ? target.birthYear! < ego.birthYear!
                : false;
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
    return fallbackRelation;
  }
}
