import 'package:flutter/material.dart';
import '../../../core/utils/lunar_calendar.dart';
import '../../../core/utils/vietnamese_utils.dart';

class RelationEdge {
  final String from;
  final String to;
  final String type; // 'PARENT_CHILD' | 'SPOUSE'

  /// SPOUSE only (DEC-006): '' = married (đang chung sống),
  /// 'divorced' (đã ly hôn), 'widowed' (vợ/chồng đã mất).
  final String status;

  /// PARENT_CHILD only: adopted child (con nuôi), drawn with a dotted line.
  final bool adopted;

  const RelationEdge({
    required this.from,
    required this.to,
    required this.type,
    this.status = '',
    this.adopted = false,
  });

  bool links(String a, String b) =>
      (from == a && to == b) || (from == b && to == a);

  RelationEdge copyWith({String? status, bool? adopted}) => RelationEdge(
        from: from,
        to: to,
        type: type,
        status: status ?? this.status,
        adopted: adopted ?? this.adopted,
      );

  Map<String, dynamic> toJson() => {
        'from': from,
        'to': to,
        'type': type,
        if (status.isNotEmpty) 'status': status,
        if (adopted) 'adopted': true,
      };

  factory RelationEdge.fromJson(Map<String, dynamic> json) => RelationEdge(
        from: json['from'] as String,
        to: json['to'] as String,
        type: json['type'] as String,
        status: json['status'] as String? ?? '',
        adopted: json['adopted'] as bool? ?? false,
      );
}

/// Labels for a marriage status (DEC-006).
const marriageStatusLabels = <String, String>{
  '': 'Đang chung sống',
  'divorced': 'Đã ly hôn',
  'widowed': 'Vợ/chồng đã mất',
};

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
  final String? birthDate; // optional dd/mm or dd/mm/yyyy
  final bool isAlive;
  final int? deathLunarDay;
  final int? deathLunarMonth;
  final bool deathLunarLeap;
  final String? deathAnniversaryLunar;
  final String? solarEquivalent;
  final String phone;
  final String province; // Tỉnh/Thành sinh sống (cho CareEngine)
  final String biography;
  final String burialPlace; // Nơi an nghỉ / Nghĩa trang (khi đã khuất)
  final String burialNote; // Mốc nhận diện chi tiết: khu, hàng, gần cây...
  final double? burialLat;
  final double? burialLng;
  final String? burialPhotoPath;

  /// Traditional title in the clan (DEC-002): 'Trưởng họ', 'Trưởng chi',
  /// 'Hội đồng gia tộc' or ''. An honour of the real person, unrelated to
  /// who administers the app.
  final String traditionalTitle;

  /// The person (or an admin for an elder without the app) lets the whole
  /// clan see the phone number; otherwise only close family (DEC-006).
  final bool shareContactWithClan;

  /// Grave condition for the tomb-sweeping list (DEC-016):
  /// '' | 'good' | 'needsRepair' | 'repaired', with a short note.
  final String graveStatus;
  final String graveStatusNote;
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
    this.birthDate,
    this.isAlive = true,
    this.deathLunarDay,
    this.deathLunarMonth,
    this.deathLunarLeap = false,
    this.deathAnniversaryLunar,
    this.solarEquivalent,
    this.phone = '',
    this.province = '',
    this.biography = '',
    this.burialPlace = '',
    this.burialNote = '',
    this.burialLat,
    this.burialLng,
    this.burialPhotoPath,
    this.traditionalTitle = '',
    this.shareContactWithClan = false,
    this.graveStatus = '',
    this.graveStatusNote = '',
    this.parentId,
    this.spouseId,
    this.side = 'PATERNAL',
    this.childrenIds = const [],
  });

  bool get hasBurialCoords => burialLat != null && burialLng != null;

  bool get hasBurialInfo =>
      burialPlace.trim().isNotEmpty ||
      burialNote.trim().isNotEmpty ||
      hasBurialCoords ||
      (burialPhotoPath != null && burialPhotoPath!.isNotEmpty);

  String get burialMapsUrl => hasBurialCoords
      ? 'https://www.google.com/maps/search/?api=1&query=${burialLat!.toStringAsFixed(6)},${burialLng!.toStringAsFixed(6)}'
      : (burialPlace.trim().isNotEmpty
          ? 'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(burialPlace.trim())}'
          : '');

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'relation': relation,
        'branch': branch,
        'generation': generation,
        'birthYear': birthYear,
        'birthDate': birthDate,
        'isAlive': isAlive,
        'deathLunarDay': deathLunarDay,
        'deathLunarMonth': deathLunarMonth,
        'deathLunarLeap': deathLunarLeap,
        'deathAnniversaryLunar': deathAnniversaryLunar,
        'solarEquivalent': solarEquivalent,
        'phone': phone,
        'province': province,
        'biography': biography,
        'burialPlace': burialPlace,
        'burialNote': burialNote,
        'burialLat': burialLat,
        'burialLng': burialLng,
        'burialPhotoPath': burialPhotoPath,
        if (traditionalTitle.isNotEmpty) 'traditionalTitle': traditionalTitle,
        if (shareContactWithClan) 'shareContactWithClan': true,
        if (graveStatus.isNotEmpty) 'graveStatus': graveStatus,
        if (graveStatusNote.isNotEmpty) 'graveStatusNote': graveStatusNote,
        'parentId': parentId,
        'spouseId': spouseId,
        'side': side,
        'childrenIds': childrenIds,
      };

  factory ClanMember.fromJson(Map<String, dynamic> json) => ClanMember(
        id: json['id'] as String,
        name: json['name'] as String,
        relation: json['relation'] as String,
        branch: json['branch'] as String,
        generation: (json['generation'] as num).toInt(),
        birthYear: (json['birthYear'] as num?)?.toInt(),
        birthDate: json['birthDate'] as String?,
        isAlive: json['isAlive'] as bool? ?? true,
        deathLunarDay: (json['deathLunarDay'] as num?)?.toInt(),
        deathLunarMonth: (json['deathLunarMonth'] as num?)?.toInt(),
        deathLunarLeap: json['deathLunarLeap'] as bool? ?? false,
        deathAnniversaryLunar: json['deathAnniversaryLunar'] as String?,
        solarEquivalent: json['solarEquivalent'] as String?,
        phone: json['phone'] as String? ?? '',
        province: json['province'] as String? ?? '',
        biography: json['biography'] as String? ?? '',
        burialPlace: json['burialPlace'] as String? ?? '',
        burialNote: json['burialNote'] as String? ?? '',
        burialLat: (json['burialLat'] as num?)?.toDouble(),
        burialLng: (json['burialLng'] as num?)?.toDouble(),
        burialPhotoPath: json['burialPhotoPath'] as String?,
        traditionalTitle: json['traditionalTitle'] as String? ?? '',
        shareContactWithClan: json['shareContactWithClan'] as bool? ?? false,
        graveStatus: json['graveStatus'] as String? ?? '',
        graveStatusNote: json['graveStatusNote'] as String? ?? '',
        parentId: json['parentId'] as String?,
        spouseId: json['spouseId'] as String?,
        side: json['side'] as String? ?? 'PATERNAL',
        childrenIds: (json['childrenIds'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
      );

  /// Same person data under a new id (used when grafting a branch).
  ClanMember cloneWithId(String newId) =>
      ClanMember.fromJson({...toJson(), 'id': newId});

  ClanMember copyWith({
    String? name,
    String? relation,
    String? branch,
    int? generation,
    int? birthYear,
    bool clearBirthYear = false,
    String? birthDate,
    bool clearBirthDate = false,
    bool? isAlive,
    int? deathLunarDay,
    int? deathLunarMonth,
    bool? deathLunarLeap,
    String? deathAnniversaryLunar,
    bool clearDeathInfo = false,
    String? solarEquivalent,
    String? phone,
    String? province,
    String? biography,
    String? burialPlace,
    String? burialNote,
    double? burialLat,
    double? burialLng,
    bool clearBurialCoords = false,
    String? burialPhotoPath,
    bool clearBurialPhoto = false,
    String? traditionalTitle,
    bool? shareContactWithClan,
    String? graveStatus,
    String? graveStatusNote,
    String? parentId,
    bool clearParent = false,
    String? spouseId,
    bool clearSpouse = false,
    String? side,
    List<String>? childrenIds,
  }) {
    return ClanMember(
      id: id,
      name: name ?? this.name,
      relation: relation ?? this.relation,
      branch: branch ?? this.branch,
      generation: generation ?? this.generation,
      birthYear: clearBirthYear ? null : (birthYear ?? this.birthYear),
      birthDate: clearBirthDate ? null : (birthDate ?? this.birthDate),
      isAlive: isAlive ?? this.isAlive,
      deathLunarDay:
          clearDeathInfo ? null : (deathLunarDay ?? this.deathLunarDay),
      deathLunarMonth:
          clearDeathInfo ? null : (deathLunarMonth ?? this.deathLunarMonth),
      deathLunarLeap:
          clearDeathInfo ? false : (deathLunarLeap ?? this.deathLunarLeap),
      deathAnniversaryLunar: clearDeathInfo
          ? null
          : (deathAnniversaryLunar ?? this.deathAnniversaryLunar),
      solarEquivalent:
          clearDeathInfo ? null : (solarEquivalent ?? this.solarEquivalent),
      phone: phone ?? this.phone,
      province: province ?? this.province,
      biography: biography ?? this.biography,
      burialPlace: clearDeathInfo ? '' : (burialPlace ?? this.burialPlace),
      burialNote: clearDeathInfo ? '' : (burialNote ?? this.burialNote),
      burialLat: (clearDeathInfo || clearBurialCoords)
          ? null
          : (burialLat ?? this.burialLat),
      burialLng: (clearDeathInfo || clearBurialCoords)
          ? null
          : (burialLng ?? this.burialLng),
      burialPhotoPath: (clearDeathInfo || clearBurialPhoto)
          ? null
          : (burialPhotoPath ?? this.burialPhotoPath),
      traditionalTitle: traditionalTitle ?? this.traditionalTitle,
      shareContactWithClan: shareContactWithClan ?? this.shareContactWithClan,
      graveStatus: graveStatus ?? this.graveStatus,
      graveStatusNote: graveStatusNote ?? this.graveStatusNote,
      parentId: clearParent ? null : (parentId ?? this.parentId),
      spouseId: clearSpouse ? null : (spouseId ?? this.spouseId),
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
  String _egoMemberId = 'm5';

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
      province: 'Hải Dương',
      biography:
          'Người lập nghiệp và xây dựng Nhà thờ Đại Tôn tại quê Nam Sách.',
      burialPlace: 'Khu Lăng Mộ Đại Tộc Nguyễn, Xã Nam Sách, Hải Dương',
      burialNote: 'Khu trung tâm Đồi Cọ, hàng đầu tiên đối diện cổng tam quan.',
      burialLat: 20.992400,
      burialLng: 106.338200,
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
      province: 'Hải Dương',
      biography:
          'Trưởng chi đời thứ II, từng tham gia công tác giáo dục địa phương.',
      burialPlace: 'Nghĩa trang Nhân dân Xã Đông Sơn, Hải Dương',
      burialNote: 'Khu A, hàng 2 bên phải từ cổng chính vào khoảng 30m.',
      burialLat: 20.988100,
      burialLng: 106.341500,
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
      province: 'Hải Dương',
      biography: 'Thứ chi đời thứ II, có công khôi phục sổ gia phả năm 1998.',
      burialPlace: 'Nghĩa trang Nhân dân Xã Đông Sơn, Hải Dương',
      burialNote: 'Khu B, hàng 3 bên trái, ngay gần cây bàng lớn.',
      burialLat: 20.987650,
      burialLng: 106.340920,
      parentId: 'm1',
      childrenIds: ['m5'],
    ),
    const ClanMember(
      id: 'm4',
      name: 'Nguyễn Khắc Cường',
      relation: 'Bác Cả Trưởng Họ',
      traditionalTitle: 'Trưởng họ',
      branch: 'Chi 1 (Trưởng)',
      generation: 3,
      birthYear: 1962,
      isAlive: true,
      phone: '0912345678',
      province: 'Hải Dương',
      biography:
          'Trưởng Ban Trị Sự Đại Tộc Nguyễn Văn, phụ trách tổ chức giỗ họ.',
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
      birthDate: '15/08',
      isAlive: true,
      phone: '0987654321',
      province: 'Hà Nội',
      biography: 'Kỹ sư công nghệ, quản trị số hóa gia phả Chi 2.',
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
      phone: '0988222333',
      biography: 'Quản trị quỹ sinh hoạt và chăm lo sức khỏe gia đình.',
      parentId: 'm7',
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
      biography: 'Hiện sinh sống tại quê ngoại Hải Dương.',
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
      biography: 'Học sinh giỏi môn Toán, nhận thưởng Quỹ Khuyến Học dòng họ.',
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
  String get egoMemberId => _egoMemberId;

  ClanMember? get egoMember => findMember(_egoMemberId) ?? _members.firstOrNull;

  List<ClanMember> get patrilinealMembers =>
      _members.where((m) => m.side == 'PATERNAL' || m.side == 'SELF').toList();

  List<String> get availableBranches {
    final set = <String>{'Tất cả'};
    for (final m in _members) {
      if (m.branch.trim().isNotEmpty) set.add(m.branch.trim());
    }
    return set.toList();
  }

  void setEgoMember(String memberId) {
    if (findMember(memberId) == null) return;
    _egoMemberId = memberId;
    notifyListeners();
  }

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

    final adj = <String, List<String>>{};
    for (final e in [..._edges, newEdge]) {
      if (e.type == 'PARENT_CHILD') {
        adj.putIfAbsent(e.from, () => []).add(e.to);
      }
    }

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

  /// Duplicate Shadow Profile Detection (Review Focus #4).
  List<ClanMember> findPotentialDuplicates({
    required String name,
    required String branch,
    int? birthYear,
    String? excludeId,
  }) {
    final normalized = name.trim().toLowerCase();
    final normBranch = branch.trim().toLowerCase();
    if (normalized.isEmpty) return const [];
    return _members.where((m) {
      if (excludeId != null && m.id == excludeId) return false;
      final sameName = m.name.trim().toLowerCase() == normalized;
      final sameBranch = m.branch.trim().toLowerCase() == normBranch;
      final sameYear =
          birthYear == null || m.birthYear == null || m.birthYear == birthYear;
      return sameName && sameBranch && sameYear;
    }).toList();
  }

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
    if (member.spouseId != null && member.spouseId!.isNotEmpty) {
      _edges.add(RelationEdge(
        from: member.spouseId!,
        to: member.id,
        type: 'SPOUSE',
      ));
      final sIdx = _members.indexWhere((m) => m.id == member.spouseId);
      if (sIdx != -1) {
        _members[sIdx] = _members[sIdx].copyWith(spouseId: member.id);
      }
    }
    _members.add(member);
    notifyListeners();
    return const GraphValidationResult(valid: true);
  }

  GraphValidationResult updateMember(ClanMember updated) {
    final idx = _members.indexWhere((m) => m.id == updated.id);
    if (idx == -1) {
      return const GraphValidationResult(valid: false, error: 'MEMBER_NOT_FOUND');
    }
    final old = _members[idx];

    // If parent changed, validate cycle first
    if (old.parentId != updated.parentId) {
      if (updated.parentId != null && updated.parentId!.isNotEmpty) {
        final check = validateNoCycle(RelationEdge(
          from: updated.parentId!,
          to: updated.id,
          type: 'PARENT_CHILD',
        ));
        if (!check.valid) return check;
      }
      // Remove old parent edge
      _edges.removeWhere(
        (e) => e.type == 'PARENT_CHILD' && e.to == updated.id,
      );
      if (old.parentId != null) {
        final oldPIdx = _members.indexWhere((m) => m.id == old.parentId);
        if (oldPIdx != -1) {
          _members[oldPIdx] = _members[oldPIdx].copyWith(
            childrenIds: _members[oldPIdx]
                .childrenIds
                .where((c) => c != updated.id)
                .toList(),
          );
        }
      }
      if (updated.parentId != null && updated.parentId!.isNotEmpty) {
        _edges.add(RelationEdge(
          from: updated.parentId!,
          to: updated.id,
          type: 'PARENT_CHILD',
        ));
        final newPIdx = _members.indexWhere((m) => m.id == updated.parentId);
        if (newPIdx != -1 &&
            !_members[newPIdx].childrenIds.contains(updated.id)) {
          _members[newPIdx] = _members[newPIdx].copyWith(
            childrenIds: [..._members[newPIdx].childrenIds, updated.id],
          );
        }
      }
    }

    // Update spouse link if changed
    if (old.spouseId != updated.spouseId) {
      // Only the link to the previous current spouse changes; earlier
      // marriages (divorced / widowed) stay on record (DEC-006).
      if (old.spouseId != null) {
        _edges.removeWhere((e) =>
            e.type == 'SPOUSE' &&
            e.status.isEmpty &&
            e.links(updated.id, old.spouseId!));
      }
      if (old.spouseId != null) {
        final oldS = _members.indexWhere((m) => m.id == old.spouseId);
        if (oldS != -1) {
          _members[oldS] = _members[oldS].copyWith(clearSpouse: true);
        }
      }
      if (updated.spouseId != null && updated.spouseId!.isNotEmpty) {
        _edges.add(RelationEdge(
          from: updated.id,
          to: updated.spouseId!,
          type: 'SPOUSE',
        ));
        final newS = _members.indexWhere((m) => m.id == updated.spouseId);
        if (newS != -1) {
          _members[newS] = _members[newS].copyWith(spouseId: updated.id);
        }
      }
    }

    _members[idx] = updated;
    notifyListeners();
    return const GraphValidationResult(valid: true);
  }

  GraphValidationResult linkParentChild(String parentId, String childId) {
    final edge =
        RelationEdge(from: parentId, to: childId, type: 'PARENT_CHILD');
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
      var m = _members[i];
      if (m.childrenIds.contains(id)) {
        m = m.copyWith(
          childrenIds: m.childrenIds.where((c) => c != id).toList(),
        );
      }
      if (m.parentId == id) {
        m = m.copyWith(clearParent: true);
      }
      if (m.spouseId == id) {
        m = m.copyWith(clearSpouse: true);
      }
      _members[i] = m;
    }
    if (_egoMemberId == id && _members.isNotEmpty) {
      _egoMemberId = _members.first.id;
    }
    notifyListeners();
  }

  /// Every marriage of [id], current one first (DEC-006).
  List<({ClanMember person, String status})> marriagesOf(String id) {
    final out = <({ClanMember person, String status})>[];
    final seen = <String>{};
    final me = findMember(id);
    for (final e in _edges) {
      if (e.type != 'SPOUSE' || (e.from != id && e.to != id)) continue;
      final otherId = e.from == id ? e.to : e.from;
      final other = findMember(otherId);
      if (other == null || !seen.add(otherId)) continue;
      out.add((person: other, status: e.status));
    }
    if (me?.spouseId != null && !seen.contains(me!.spouseId)) {
      final other = findMember(me.spouseId!);
      if (other != null) out.add((person: other, status: ''));
    }
    out.sort((a, b) => a.status.isEmpty == b.status.isEmpty
        ? 0
        : (a.status.isEmpty ? -1 : 1));
    return out;
  }

  /// Adds or changes the marriage between [a] and [b]. Married becomes the
  /// current spouse of both; divorced / widowed keeps the record only.
  void setMarriage(String a, String b, String status) {
    if (a == b || findMember(a) == null || findMember(b) == null) return;
    final idx = _edges.indexWhere((e) => e.type == 'SPOUSE' && e.links(a, b));
    if (idx == -1) {
      _edges.add(RelationEdge(from: a, to: b, type: 'SPOUSE', status: status));
    } else {
      _edges[idx] = _edges[idx].copyWith(status: status);
    }
    void setSpouse(String who, String? spouse) {
      final i = _members.indexWhere((m) => m.id == who);
      if (i == -1) return;
      _members[i] = spouse == null
          ? _members[i].copyWith(clearSpouse: true)
          : _members[i].copyWith(spouseId: spouse);
    }

    if (status.isEmpty) {
      setSpouse(a, b);
      setSpouse(b, a);
    } else {
      if (findMember(a)?.spouseId == b) setSpouse(a, null);
      if (findMember(b)?.spouseId == a) setSpouse(b, null);
    }
    notifyListeners();
  }

  void removeMarriage(String a, String b) {
    _edges.removeWhere((e) => e.type == 'SPOUSE' && e.links(a, b));
    for (final pair in [(a, b), (b, a)]) {
      final i = _members.indexWhere((m) => m.id == pair.$1);
      if (i != -1 && _members[i].spouseId == pair.$2) {
        _members[i] = _members[i].copyWith(clearSpouse: true);
      }
    }
    notifyListeners();
  }

  /// Whether [childId] is an adopted child of their parent (con nuôi).
  bool isAdopted(String childId) => _edges.any(
      (e) => e.type == 'PARENT_CHILD' && e.to == childId && e.adopted);

  void setAdopted(String childId, bool adopted) {
    final m = findMember(childId);
    if (m?.parentId == null) return;
    final idx = _edges.indexWhere((e) =>
        e.type == 'PARENT_CHILD' && e.to == childId && e.from == m!.parentId);
    if (idx == -1) {
      _edges.add(RelationEdge(
          from: m!.parentId!, to: childId, type: 'PARENT_CHILD', adopted: adopted));
    } else {
      _edges[idx] = _edges[idx].copyWith(adopted: adopted);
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

  List<ClanMember> searchMembers({String query = '', String branch = 'Tất cả'}) {
    return _members.where((m) {
      final branchOk = branch == 'Tất cả' || m.branch == branch;
      final queryOk = query.trim().isEmpty ||
          matchesVietnameseQuery(
            '${m.name} ${m.relation} ${m.branch} ${m.burialPlace}',
            query,
          );
      return branchOk && queryOk;
    }).toList();
  }

  Map<String, dynamic> toJson() => {
        'egoMemberId': _egoMemberId,
        'members': _members.map((m) => m.toJson()).toList(),
        'edges': _edges.map((e) => e.toJson()).toList(),
      };

  void loadFromJson(Map<String, dynamic> json) {
    final rawMembers = json['members'] as List<dynamic>?;
    final rawEdges = json['edges'] as List<dynamic>?;
    if (rawMembers != null && rawMembers.isNotEmpty) {
      _members
        ..clear()
        ..addAll(rawMembers
            .map((e) => ClanMember.fromJson(e as Map<String, dynamic>)));
    }
    if (rawEdges != null) {
      _edges
        ..clear()
        ..addAll(rawEdges
            .map((e) => RelationEdge.fromJson(e as Map<String, dynamic>)));
    }
    if (json['egoMemberId'] is String) {
      _egoMemberId = json['egoMemberId'] as String;
    }
    notifyListeners();
  }
}

/// Traditional clan titles (DEC-002), separate from app roles.
const clanTraditionalTitles = ['Trưởng họ', 'Trưởng chi', 'Hội đồng gia tộc'];

/// Labels for [ClanMember.graveStatus] (DEC-016).
const graveStatusLabels = <String, String>{
  'good': 'Mộ tốt',
  'needsRepair': 'Cần tu sửa',
  'repaired': 'Đã tu sửa',
};
