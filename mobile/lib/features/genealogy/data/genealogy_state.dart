import 'package:flutter/material.dart';
import '../../../core/utils/lunar_calendar.dart';

class RelationEdge {
  final String from;
  final String to;
  final String type; // 'PARENT_CHILD' | 'SPOUSE'

  const RelationEdge({
    required this.from,
    required this.to,
    required this.type,
  });
}

class GraphValidationResult {
  final bool valid;
  final String? error;

  const GraphValidationResult({required this.valid, this.error});
}

class ClanMember {
  final String id;
  final String name;
  final String relation;
  final String branch;
  final int generation;
  final int? birthYear;
  final bool isAlive;
  final int? deathLunarDay;
  final int? deathLunarMonth;
  final bool deathLunarLeap;
  final String? deathAnniversaryLunar;
  final String? solarEquivalent;
  final String phone;
  final String? parentId;
  final String? spouseId;
  final String side; // 'PATERNAL' | 'MATERNAL' | 'SELF' | 'SPOUSE'
  final List<String> childrenIds;

  const ClanMember({
    required this.id,
    required this.name,
    required this.relation,
    required this.branch,
    required this.generation,
    this.birthYear,
    this.isAlive = true,
    this.deathLunarDay,
    this.deathLunarMonth,
    this.deathLunarLeap = false,
    this.deathAnniversaryLunar,
    this.solarEquivalent,
    this.phone = '',
    this.parentId,
    this.spouseId,
    this.side = 'PATERNAL',
    this.childrenIds = const [],
  });

  ClanMember copyWith({
    String? name,
    String? relation,
    String? branch,
    int? generation,
    int? birthYear,
    bool? isAlive,
    int? deathLunarDay,
    int? deathLunarMonth,
    bool? deathLunarLeap,
    String? deathAnniversaryLunar,
    String? solarEquivalent,
    String? phone,
    String? parentId,
    String? spouseId,
    String? side,
    List<String>? childrenIds,
  }) {
    return ClanMember(
      id: id,
      name: name ?? this.name,
      relation: relation ?? this.relation,
      branch: branch ?? this.branch,
      generation: generation ?? this.generation,
      birthYear: birthYear ?? this.birthYear,
      isAlive: isAlive ?? this.isAlive,
      deathLunarDay: deathLunarDay ?? this.deathLunarDay,
      deathLunarMonth: deathLunarMonth ?? this.deathLunarMonth,
      deathLunarLeap: deathLunarLeap ?? this.deathLunarLeap,
      deathAnniversaryLunar: deathAnniversaryLunar ?? this.deathAnniversaryLunar,
      solarEquivalent: solarEquivalent ?? this.solarEquivalent,
      phone: phone ?? this.phone,
      parentId: parentId ?? this.parentId,
      spouseId: spouseId ?? this.spouseId,
      side: side ?? this.side,
      childrenIds: childrenIds ?? this.childrenIds,
    );
  }

  /// Dynamically computes solar equivalent of lunar death anniversary for [year]
  /// using Ho Ngoc Duc's algorithm.
  String? computeSolarAnniversaryForYear(int year) {
    if (isAlive || deathLunarDay == null || deathLunarMonth == null) {
      return solarEquivalent;
    }
    final solar = VietnameseLunarCalendar.getDeathAnniversarySolar(
      deathLunarDay!,
      deathLunarMonth!,
      deathLunarLeap,
      year,
    );
    return solar.formatted;
  }
}

class GenealogyState extends ChangeNotifier {
  final List<ClanMember> _members = [
    const ClanMember(
      id: 'm1',
      name: 'Nguyễn Khắc Khởi',
      relation: 'Cụ Khởi Tổ',
      branch: 'Đại Tôn',
      generation: 1,
      birthYear: 1905,
      isAlive: false,
      deathLunarDay: 3,
      deathLunarMonth: 3,
      deathAnniversaryLunar: '03/03 Âm',
      solarEquivalent: '19/04/2026',
      childrenIds: ['m2', 'm3'],
    ),
    const ClanMember(
      id: 'm2',
      name: 'Nguyễn Khắc Trưởng',
      relation: 'Cụ Trưởng Chi',
      branch: 'Chi 1 (Trưởng)',
      generation: 2,
      birthYear: 1932,
      isAlive: false,
      deathLunarDay: 15,
      deathLunarMonth: 5,
      deathAnniversaryLunar: '15/05 Âm',
      solarEquivalent: '29/06/2026',
      parentId: 'm1',
      childrenIds: ['m4'],
    ),
    const ClanMember(
      id: 'm3',
      name: 'Nguyễn Bá Thứ',
      relation: 'Cụ Thứ Chi',
      branch: 'Chi 2 (Thứ)',
      generation: 2,
      birthYear: 1936,
      isAlive: false,
      deathLunarDay: 20,
      deathLunarMonth: 10,
      deathAnniversaryLunar: '20/10 Âm',
      solarEquivalent: '28/11/2026',
      parentId: 'm1',
      childrenIds: ['m5'],
    ),
    const ClanMember(
      id: 'm4',
      name: 'Nguyễn Khắc Cường',
      relation: 'Bác Cả Trưởng Họ',
      branch: 'Chi 1 (Trưởng)',
      generation: 3,
      birthYear: 1962,
      isAlive: true,
      phone: '0912345678',
      parentId: 'm2',
      childrenIds: [],
    ),
    const ClanMember(
      id: 'm5',
      name: 'Nguyễn Hùng',
      relation: 'Tôi (Chủ hộ)',
      branch: 'Chi 2 (Thứ)',
      generation: 3,
      birthYear: 1988,
      isAlive: true,
      phone: '0987654321',
      parentId: 'm3',
      spouseId: 'm6',
      side: 'SELF',
      childrenIds: ['m8'],
    ),
    const ClanMember(
      id: 'm6',
      name: 'Trần Thị Mai',
      relation: 'Vợ (Quản trị Quỹ)',
      branch: 'Bên Ngoại',
      generation: 3,
      birthYear: 1990,
      isAlive: true,
      phone: '0909112233',
      spouseId: 'm5',
      side: 'SPOUSE',
      childrenIds: ['m8'],
    ),
    const ClanMember(
      id: 'm7',
      name: 'Bà Lê Thị Lan',
      relation: 'Mẹ Vợ (Bên Ngoại)',
      branch: 'Bên Ngoại',
      generation: 2,
      birthYear: 1963,
      isAlive: true,
      phone: '0918776655',
      side: 'MATERNAL',
      childrenIds: ['m6'],
    ),
    const ClanMember(
      id: 'm8',
      name: 'Nguyễn Minh An',
      relation: 'Con Trai (Lớp 7)',
      branch: 'Chi 2 (Thứ)',
      generation: 4,
      birthYear: 2013,
      isAlive: true,
      parentId: 'm5',
      childrenIds: [],
    ),
  ];

  final List<RelationEdge> _edges = [
    const RelationEdge(from: 'm1', to: 'm2', type: 'PARENT_CHILD'),
    const RelationEdge(from: 'm1', to: 'm3', type: 'PARENT_CHILD'),
    const RelationEdge(from: 'm2', to: 'm4', type: 'PARENT_CHILD'),
    const RelationEdge(from: 'm3', to: 'm5', type: 'PARENT_CHILD'),
    const RelationEdge(from: 'm5', to: 'm6', type: 'SPOUSE'),
    const RelationEdge(from: 'm7', to: 'm6', type: 'PARENT_CHILD'),
    const RelationEdge(from: 'm5', to: 'm8', type: 'PARENT_CHILD'),
  ];

  List<ClanMember> get members => List.unmodifiable(_members);
  List<RelationEdge> get edges => List.unmodifiable(_edges);

  List<ClanMember> get patrilinealMembers =>
      _members.where((m) => m.side == 'PATERNAL' || m.side == 'SELF').toList();

  /// Validates that adding [newEdge] does not introduce a cycle in PARENT_CHILD graph.
  GraphValidationResult validateNoCycle(RelationEdge newEdge) {
    if (newEdge.from == newEdge.to) {
      return const GraphValidationResult(
        valid: false,
        error: 'CYCLIC_RELATIONSHIP_ERROR',
      );
    }
    if (newEdge.type != 'PARENT_CHILD') {
      return const GraphValidationResult(valid: true);
    }

    // Build adjacency list of existing PARENT_CHILD edges + newEdge
    final adj = <String, List<String>>{};
    for (final e in [..._edges, newEdge]) {
      if (e.type == 'PARENT_CHILD') {
        adj.putIfAbsent(e.from, () => []).add(e.to);
      }
    }

    // Check if newEdge.from is reachable from newEdge.to
    final visited = <String>{};
    final stack = <String>[newEdge.to];
    while (stack.isNotEmpty) {
      final current = stack.removeLast();
      if (current == newEdge.from) {
        return const GraphValidationResult(
          valid: false,
          error: 'CYCLIC_RELATIONSHIP_ERROR',
        );
      }
      if (visited.add(current)) {
        for (final next in adj[current] ?? const <String>[]) {
          stack.add(next);
        }
      }
    }

    return const GraphValidationResult(valid: true);
  }

  /// Duplicate Shadow Profile Detection (Review Focus #4):
  /// Finds existing profiles matching normalized name + branch (and optionally birthYear).
  List<ClanMember> findPotentialDuplicates({
    required String name,
    required String branch,
    int? birthYear,
  }) {
    final normalized = name.trim().toLowerCase();
    final normBranch = branch.trim().toLowerCase();
    return _members.where((m) {
      final sameName = m.name.trim().toLowerCase() == normalized;
      final sameBranch = m.branch.trim().toLowerCase() == normBranch;
      final sameYear =
          birthYear == null || m.birthYear == null || m.birthYear == birthYear;
      return sameName && sameBranch && sameYear;
    }).toList();
  }

  /// Adds a member and links to [member.parentId] if provided (with cycle validation).
  GraphValidationResult addMember(ClanMember member) {
    if (member.parentId != null && member.parentId!.isNotEmpty) {
      final edge = RelationEdge(
        from: member.parentId!,
        to: member.id,
        type: 'PARENT_CHILD',
      );
      final check = validateNoCycle(edge);
      if (!check.valid) return check;
      _edges.add(edge);

      final pIdx = _members.indexWhere((m) => m.id == member.parentId);
      if (pIdx != -1) {
        final parent = _members[pIdx];
        _members[pIdx] = parent.copyWith(
          childrenIds: [...parent.childrenIds, member.id],
        );
      }
    }
    _members.add(member);
    notifyListeners();
    return const GraphValidationResult(valid: true);
  }

  GraphValidationResult linkParentChild(String parentId, String childId) {
    final edge = RelationEdge(from: parentId, to: childId, type: 'PARENT_CHILD');
    final check = validateNoCycle(edge);
    if (!check.valid) return check;
    _edges.add(edge);
    final pIdx = _members.indexWhere((m) => m.id == parentId);
    if (pIdx != -1 && !_members[pIdx].childrenIds.contains(childId)) {
      _members[pIdx] = _members[pIdx].copyWith(
        childrenIds: [..._members[pIdx].childrenIds, childId],
      );
    }
    notifyListeners();
    return const GraphValidationResult(valid: true);
  }

  void removeMember(String id) {
    _members.removeWhere((m) => m.id == id);
    _edges.removeWhere((e) => e.from == id || e.to == id);
    for (var i = 0; i < _members.length; i++) {
      if (_members[i].childrenIds.contains(id)) {
        _members[i] = _members[i].copyWith(
          childrenIds: _members[i].childrenIds.where((c) => c != id).toList(),
        );
      }
    }
    notifyListeners();
  }

  ClanMember? findMember(String id) {
    for (final m in _members) {
      if (m.id == id) return m;
    }
    return null;
  }

  List<ClanMember> childrenOf(String parentId) {
    return _members.where((m) => m.parentId == parentId).toList();
  }
}
