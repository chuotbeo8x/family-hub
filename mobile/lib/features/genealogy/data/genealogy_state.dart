import 'dart:math';

import 'package:flutter/material.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/sync/genealogy_projection.dart';
import '../../../core/utils/lunar_calendar.dart';
import '../../../core/utils/vietnamese_utils.dart';
import '../../../core/utils/hub_clock.dart';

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
Map<String, String> get marriageStatusLabels => {
      '': appL10n.genealogyMarriageLiving,
      'divorced': appL10n.genealogyMarriageDivorced,
      'widowed': appL10n.genealogyMarriageWidowed,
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

  /// 'male' | 'female' | '' (not set: guessed from name and relation).
  final String gender;

  /// The mother (a wife of the father) when the father had several.
  final String? motherId;

  /// 1 = eldest among the father's children; null = by birth year.
  final int? birthOrder;

  /// Traditional names: tên huý (taboo name), tên tự / thụy hiệu.
  final String tabooName;
  final String courtesyName;
  final int? deathYear;
  final String birthPlace;
  final String? portraitPath;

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
    this.gender = '',
    this.motherId,
    this.birthOrder,
    this.tabooName = '',
    this.courtesyName = '',
    this.deathYear,
    this.birthPlace = '',
    this.portraitPath,
  });

  /// Guess from Vietnamese names and kinship words.
  static String guessGender(String name, String relation) {
    final n = ' ${name.toLowerCase()} ';
    final r = ' ${relation.toLowerCase()} ';
    const female = [' bà ', ' mẹ ', ' vợ', ' con gái', ' chị', ' em gái', ' cô ', ' dì', ' thím', ' mợ', ' bác gái', ' cháu gái', ' dâu'];
    const male = [' ông ', ' bố', ' cha ', ' chồng', ' con trai', ' anh', ' em trai', ' chú', ' bác ', ' cậu', ' cụ khởi tổ', ' trưởng', ' rể', ' cháu trai'];
    for (final w in female) {
      if (r.contains(w)) return 'female';
    }
    for (final w in male) {
      if (r.contains(w)) return 'male';
    }
    if (n.contains(' thị ')) return 'female';
    if (n.contains(' văn ') || n.contains(' khắc ') || n.contains(' bá ') || n.contains(' đức ')) return 'male';
    return '';
  }

  /// Stored gender, else guessed.
  /// Ngày giỗ âm lịch để hiện, theo ngôn ngữ app (vd "05/03 Âm",
  /// "05/03 (lunar)"). Dựng từ ngày, tháng đã lưu; bản ghi cũ chỉ có chữ
  /// đã lưu thì dùng chữ đó.
  String? get deathLunarLabel {
    final d = deathLunarDay, m = deathLunarMonth;
    if (d == null || m == null) return deathAnniversaryLunar;
    final date =
        '${d.toString().padLeft(2, '0')}/${m.toString().padLeft(2, '0')}';
    return deathLunarLeap
        ? appL10n.lunarAnniversaryDateLeap(date)
        : appL10n.lunarAnniversaryDate(date);
  }

  String get effectiveGender => gender.isNotEmpty ? gender : guessGender(name, relation);
  bool get isMale => effectiveGender == 'male';
  bool get isFemale => effectiveGender == 'female';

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
        if (gender.isNotEmpty) 'gender': gender,
        if (motherId != null) 'motherId': motherId,
        if (birthOrder != null) 'birthOrder': birthOrder,
        if (tabooName.isNotEmpty) 'tabooName': tabooName,
        if (courtesyName.isNotEmpty) 'courtesyName': courtesyName,
        if (deathYear != null) 'deathYear': deathYear,
        if (birthPlace.isNotEmpty) 'birthPlace': birthPlace,
        if (portraitPath != null) 'portraitPath': portraitPath,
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
        // Older saves have no gender: guessed once on load.
        gender: json['gender'] as String? ??
            guessGender(json['name'] as String, json['relation'] as String? ?? ''),
        motherId: json['motherId'] as String?,
        birthOrder: (json['birthOrder'] as num?)?.toInt(),
        tabooName: json['tabooName'] as String? ?? '',
        courtesyName: json['courtesyName'] as String? ?? '',
        deathYear: (json['deathYear'] as num?)?.toInt(),
        birthPlace: json['birthPlace'] as String? ?? '',
        portraitPath: json['portraitPath'] as String?,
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
    String? gender,
    String? motherId,
    bool clearMother = false,
    int? birthOrder,
    bool clearBirthOrder = false,
    String? tabooName,
    String? courtesyName,
    int? deathYear,
    bool clearDeathYear = false,
    String? birthPlace,
    String? portraitPath,
    bool clearPortrait = false,
  }) {
    return ClanMember(
      gender: gender ?? this.gender,
      motherId: clearMother ? null : (motherId ?? this.motherId),
      birthOrder: clearBirthOrder ? null : (birthOrder ?? this.birthOrder),
      tabooName: tabooName ?? this.tabooName,
      courtesyName: courtesyName ?? this.courtesyName,
      deathYear: (clearDeathInfo || clearDeathYear) ? null : (deathYear ?? this.deathYear),
      birthPlace: birthPlace ?? this.birthPlace,
      portraitPath: clearPortrait ? null : (portraitPath ?? this.portraitPath),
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

  /// Ngày dương của các ngày cúng giỗ trong năm dương [year], theo nếp giỗ
  /// [custom] của họ (có năm hai lần, cách nhau bằng dấu phẩy). Không lần
  /// nào thì null.
  String? computeSolarAnniversaryForYear(
    int year, {
    AnniversaryCustom custom = AnniversaryCustom.standard,
  }) {
    if (isAlive || deathLunarDay == null || deathLunarMonth == null) {
      return solarEquivalent;
    }
    final dates = VietnameseLunarCalendar.anniversariesInSolarYear(
      deathLunarDay!,
      deathLunarMonth!,
      deathLunarLeap,
      year,
      custom: custom,
    );
    if (dates.isEmpty) return null;
    return dates.map((d) => d.formatted).join(', ');
  }
}

/// One change to the tree: who, when, what.
class TreeEdit {
  final String id;
  final String atIso;
  final String byName;
  final String personId;
  final String personName;

  /// 'add' | 'edit' | 'remove'
  final String action;
  final String detail;

  TreeEdit({
    String? id,
    required this.atIso,
    required this.byName,
    required this.personId,
    required this.personName,
    required this.action,
    this.detail = '',
  }) : id = (id != null && id.isNotEmpty)
            ? id
            : stableTreeEditId(
                atIso: atIso,
                personId: personId,
                action: action,
              );

  String get actionLabel => switch (action) {
        'add' => appL10n.commonAdd,
        'remove' => appL10n.commonDelete,
        _ => appL10n.commonEdit,
      };

  Map<String, dynamic> toJson() => {
        'id': id,
        'atIso': atIso,
        'byName': byName,
        'personId': personId,
        'personName': personName,
        'action': action,
        if (detail.isNotEmpty) 'detail': detail,
      };

  factory TreeEdit.fromJson(Map<String, dynamic> j) {
    final rawId = j['id'];
    if (rawId != null && rawId is! String) {
      throw const FormatException('TreeEdit id must be String');
    }
    final atIso = j['atIso'] as String? ?? '';
    final byName = j['byName'] as String? ?? '';
    final personId = j['personId'] as String? ?? '';
    final personName = j['personName'] as String? ?? '';
    final action = j['action'] as String? ?? 'edit';
    final detail = j['detail'] as String? ?? '';
    return TreeEdit(
      id: rawId is String && rawId.isNotEmpty ? rawId : null,
      atIso: atIso,
      byName: byName,
      personId: personId,
      personName: personName,
      action: action,
      detail: detail,
    );
  }
}

/// What changed between two versions of a person, in words.
String describeMemberChange(ClanMember a, ClanMember b) {
  final t = appL10n;
  final out = <String>[];
  void f(String label, Object? x, Object? y) {
    if (x != y) out.add(label);
  }
  f(t.genealogyChangeName, a.name, b.name);
  f(t.genealogyChangeRelation, a.relation, b.relation);
  f(t.genealogyChangeBranch, a.branch, b.branch);
  f(t.genealogyChangeGeneration, a.generation, b.generation);
  f(t.genealogyChangeFather, a.parentId, b.parentId);
  f(t.genealogyChangeMother, a.motherId, b.motherId);
  f(t.genealogyChangeBirthOrder, a.birthOrder, b.birthOrder);
  f(t.genealogyChangeGender, a.effectiveGender, b.effectiveGender);
  f(t.genealogyChangeBirthYear, a.birthYear, b.birthYear);
  f(t.genealogyChangeBirthDate, a.birthDate, b.birthDate);
  f(t.genealogyChangeAlive, a.isAlive, b.isAlive);
  f(t.genealogyChangeAnniversary, a.deathAnniversaryLunar, b.deathAnniversaryLunar);
  f(t.genealogyChangeDeathYear, a.deathYear, b.deathYear);
  f(t.genealogyChangeTabooName, a.tabooName, b.tabooName);
  f(t.genealogyChangeCourtesyName, a.courtesyName, b.courtesyName);
  f(t.genealogyChangePhone, a.phone, b.phone);
  f(t.genealogyChangeBiography, a.biography, b.biography);
  f(t.genealogyChangeGrave, '${a.burialPlace}|${a.burialNote}|${a.burialLat}', '${b.burialPlace}|${b.burialNote}|${b.burialLat}');
  f(t.genealogyChangeTitle, a.traditionalTitle, b.traditionalTitle);
  f(t.genealogyChangeSpouse, a.spouseId, b.spouseId);
  f(t.genealogyChangePhoto, a.portraitPath, b.portraitPath);
  return out.join(', ');
}

class GenealogyState extends ChangeNotifier {
  static final Random _editRandom = Random.secure();

  static String _nextEditId() {
    final us = hubNow().microsecondsSinceEpoch;
    final suffix =
        _editRandom.nextInt(0x1000000).toRadixString(36).padLeft(5, '0');
    return 'te_${us}_$suffix';
  }

  String _nextMemberId() {
    while (true) {
      final us = hubNow().microsecondsSinceEpoch;
      final suffix =
          _editRandom.nextInt(0x1000000).toRadixString(36).padLeft(5, '0');
      final id = 'm_${us}_$suffix';
      if (findMember(id) == null) return id;
    }
  }

  String nextMemberId() => _nextMemberId();

  /// Name of whoever is using the app, for the edit history.
  String Function()? actorName;

  final List<TreeEdit> _history = [];
  List<TreeEdit> get history => List.unmodifiable(_history.reversed);

  /// Changes to one person, newest first.
  List<TreeEdit> historyOf(String personId) =>
      history.where((e) => e.personId == personId).toList();

  void _log(String action, ClanMember m, [String detail = '']) {
    _history.add(TreeEdit(
      id: _nextEditId(),
      atIso: hubNow().toIso8601String(),
      byName: actorName?.call() ?? '',
      personId: m.id,
      personName: m.name,
      action: action,
      detail: detail,
    ));
    if (_history.length > 500) _history.removeRange(0, _history.length - 500);
  }

  GenealogyState();

  GenealogyState.sample() : _egoMemberId = 'm5' {
    _members.addAll(_sampleMembers);
    _edges.addAll(_sampleEdges);
  }

  void clearHistory() {
    if (_history.isEmpty) return;
    _history.clear();
    notifyListeners();
  }

  String _egoMemberId = '';

  final List<ClanMember> _members = [];

  final List<RelationEdge> _edges = [];

  static const List<ClanMember> _sampleMembers = [
    ClanMember(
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
    ClanMember(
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
    ClanMember(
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
    ClanMember(
      id: 'm4',
      name: 'Nguyễn Khắc Cường',
      relation: 'Bác Cả Trưởng Họ',
      traditionalTitle: kClanHeadTitle,
      branch: 'Chi 1 (Trưởng)',
      generation: 3,
      birthYear: 1962,
      isAlive: true,
      phone: '0912345678',
      province: 'Hải Phòng',
      biography:
          'Trưởng Ban Trị Sự Đại Tộc Nguyễn Văn, phụ trách tổ chức giỗ họ.',
      parentId: 'm2',
      childrenIds: [],
    ),
    ClanMember(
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
      biography: 'Kỹ sư công nghệ, quản trị số hoá gia phả Chi 2.',
      parentId: 'm3',
      spouseId: 'm6',
      side: 'SELF',
      childrenIds: ['m8'],
    ),
    ClanMember(
      id: 'm6',
      name: 'Trần Thị Mai',
      relation: 'Vợ (Quản trị Quỹ)',
      branch: 'Bên Ngoại',
      generation: 3,
      birthYear: 1990,
      isAlive: true,
      phone: '0988222333',
      biography: 'Quản trị quỹ sinh hoạt và chăm lo sức khoẻ gia đình.',
      parentId: 'm7',
      spouseId: 'm5',
      side: 'SPOUSE',
      childrenIds: ['m8'],
    ),
    ClanMember(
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
    ClanMember(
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

  static const List<RelationEdge> _sampleEdges = [
    RelationEdge(from: 'm1', to: 'm2', type: 'PARENT_CHILD'),
    RelationEdge(from: 'm1', to: 'm3', type: 'PARENT_CHILD'),
    RelationEdge(from: 'm2', to: 'm4', type: 'PARENT_CHILD'),
    RelationEdge(from: 'm3', to: 'm5', type: 'PARENT_CHILD'),
    RelationEdge(from: 'm5', to: 'm6', type: 'SPOUSE'),
    RelationEdge(from: 'm7', to: 'm6', type: 'PARENT_CHILD'),
    RelationEdge(from: 'm5', to: 'm8', type: 'PARENT_CHILD'),
  ];

  List<ClanMember> get members => List.unmodifiable(_members);
  List<RelationEdge> get edges => List.unmodifiable(_edges);
  String get egoMemberId => _egoMemberId;

  ClanMember? get egoMember => findMember(_egoMemberId) ?? _members.firstOrNull;

  static String primarySideFor([String clanSide = '']) =>
      clanSide.trim().toLowerCase() == 'ngoai' ? 'MATERNAL' : 'PATERNAL';

  static bool isPrimaryTreeSide(String memberSide, [String clanSide = '']) =>
      memberSide == primarySideFor(clanSide) || memberSide == 'SELF';

  List<ClanMember> treeMembersForSide([String clanSide = '']) =>
      _members.where((m) => isPrimaryTreeSide(m.side, clanSide)).toList();

  List<ClanMember> get patrilinealMembers => treeMembersForSide();

  /// The "all branches" entry of [availableBranches] and the default of
  /// [searchMembers]. Empty, so it can never clash with a real branch name;
  /// the screen shows it as "All" in the device language.
  static const allBranches = '';

  List<String> get availableBranches {
    final set = <String>{allBranches};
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
    if (member.spouseId != null && member.spouseId == member.id) {
      return const GraphValidationResult(
        valid: false,
        error: 'CYCLIC_RELATIONSHIP_ERROR',
      );
    }
    if (member.parentId != null && member.parentId!.isNotEmpty) {
      final edge = RelationEdge(
        from: member.parentId!,
        to: member.id,
        type: 'PARENT_CHILD',
      );
      final check = validateNoCycle(edge);
      if (!check.valid) return check;
      if (!_edges.any((e) =>
          e.type == 'PARENT_CHILD' &&
          e.from == edge.from &&
          e.to == edge.to)) {
        _edges.add(edge);
      }

      final pIdx = _members.indexWhere((m) => m.id == member.parentId);
      if (pIdx != -1) {
        final parent = _members[pIdx];
        if (!parent.childrenIds.contains(member.id)) {
          _members[pIdx] = parent.copyWith(
            childrenIds: [...parent.childrenIds, member.id],
          );
        }
      }
    }
    if (member.spouseId != null && member.spouseId!.isNotEmpty) {
      if (!_edges.any((e) =>
          e.type == 'SPOUSE' && e.links(member.spouseId!, member.id))) {
        _edges.add(RelationEdge(
          from: member.spouseId!,
          to: member.id,
          type: 'SPOUSE',
        ));
      }
      final sIdx = _members.indexWhere((m) => m.id == member.spouseId);
      if (sIdx != -1) {
        _members[sIdx] = _members[sIdx].copyWith(spouseId: member.id);
      }
    }
    _members.add(member);
    _log('add', member);
    notifyListeners();
    return const GraphValidationResult(valid: true);
  }

  GraphValidationResult updateMember(ClanMember updated) {
    if (updated.spouseId != null && updated.spouseId == updated.id) {
      return const GraphValidationResult(
        valid: false,
        error: 'CYCLIC_RELATIONSHIP_ERROR',
      );
    }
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
      // Remove only the previous parent edge (preserve mother edge if any).
      _edges.removeWhere(
        (e) =>
            e.type == 'PARENT_CHILD' &&
            e.to == updated.id &&
            (old.parentId == null || e.from == old.parentId),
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
        if (!_edges.any((e) =>
            e.type == 'PARENT_CHILD' &&
            e.from == updated.parentId &&
            e.to == updated.id)) {
          _edges.add(RelationEdge(
            from: updated.parentId!,
            to: updated.id,
            type: 'PARENT_CHILD',
          ));
        }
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
        if (oldS != -1 && _members[oldS].spouseId == updated.id) {
          _members[oldS] = _members[oldS].copyWith(clearSpouse: true);
        }
      }
      if (updated.spouseId != null && updated.spouseId!.isNotEmpty) {
        if (!_edges.any((e) =>
            e.type == 'SPOUSE' &&
            e.status.isEmpty &&
            e.links(updated.id, updated.spouseId!))) {
          _edges.add(RelationEdge(
            from: updated.id,
            to: updated.spouseId!,
            type: 'SPOUSE',
          ));
        }
        final newS = _members.indexWhere((m) => m.id == updated.spouseId);
        if (newS != -1) {
          _members[newS] = _members[newS].copyWith(spouseId: updated.id);
        }
      }
    }

    _members[idx] = updated;
    final what = describeMemberChange(old, updated);
    if (what.isNotEmpty) _log('edit', updated, what);
    notifyListeners();
    return const GraphValidationResult(valid: true);
  }

  GraphValidationResult linkParentChild(String parentId, String childId) {
    final edge =
        RelationEdge(from: parentId, to: childId, type: 'PARENT_CHILD');
    final check = validateNoCycle(edge);
    if (!check.valid) return check;
    if (!_edges.any(
        (e) => e.type == 'PARENT_CHILD' && e.from == parentId && e.to == childId)) {
      _edges.add(edge);
    }
    final pIdx = _members.indexWhere((m) => m.id == parentId);
    if (pIdx != -1 && !_members[pIdx].childrenIds.contains(childId)) {
      _members[pIdx] = _members[pIdx].copyWith(
        childrenIds: [..._members[pIdx].childrenIds, childId],
      );
    }
    final cIdx = _members.indexWhere((m) => m.id == childId);
    if (cIdx != -1 &&
        (_members[cIdx].parentId == null || _members[cIdx].parentId!.isEmpty)) {
      _members[cIdx] = _members[cIdx].copyWith(parentId: parentId);
    }
    notifyListeners();
    return const GraphValidationResult(valid: true);
  }

  void removeMember(String id) {
    final gone = findMember(id);
    if (gone != null) _log('remove', gone);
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
      if (m.motherId == id) {
        m = m.copyWith(clearMother: true);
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
  List<({ClanMember person, String status})> marriagesOf(String id) =>
      marriagesVia(id, _edges);

  /// [marriagesOf] reading only [edges]: pass the slice of [spouseEdgesById]
  /// for this person when walking the whole tree, to skip scanning every
  /// edge for every person.
  List<({ClanMember person, String status})> marriagesVia(
      String id, Iterable<RelationEdge> edges) {
    final out = <({ClanMember person, String status})>[];
    final seen = <String>{};
    final me = findMember(id);
    for (final e in edges) {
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
    // Current marriages first, otherwise in the order they were added
    // (vợ cả before vợ hai); List.sort is not stable, so split instead.
    return [
      ...out.where((m) => m.status.isEmpty),
      ...out.where((m) => m.status.isNotEmpty),
    ];
  }

  /// Marriage edges by person, in the stored order. Build once per walk over
  /// the tree and hand each slice to [marriagesVia].
  Map<String, List<RelationEdge>> spouseEdgesById() {
    final out = <String, List<RelationEdge>>{};
    for (final e in _edges) {
      if (e.type != 'SPOUSE') continue;
      (out[e.from] ??= []).add(e);
      if (e.to != e.from) (out[e.to] ??= []).add(e);
    }
    return out;
  }

  /// [marriagesOf] for a whole-tree view: reads the edges once, then each
  /// lookup only sees that person's own marriages.
  List<({ClanMember person, String status})> Function(String id)
      marriagesLookup() {
    final byId = spouseEdgesById();
    return (id) => marriagesVia(id, byId[id] ?? const []);
  }

  /// Children by father id, in the stored order (not yet sorted). Build once
  /// per walk instead of calling [childrenOf] for every person.
  Map<String, List<ClanMember>> childrenByParentId() {
    final out = <String, List<ClanMember>>{};
    for (final m in _members) {
      final p = m.parentId;
      if (p != null) (out[p] ??= []).add(m);
    }
    return out;
  }

  /// Children of [id] with each spouse, in the order of [marriagesOf];
  /// the last group (spouse null) holds children whose other parent is
  /// not recorded. A woman's children are found through `motherId` too.
  List<({ClanMember? spouse, List<ClanMember> kids})> childrenBySpouse(String id) {
    final me = findMember(id);
    if (me == null) return const [];
    final kids = sortSiblings([
      for (final m in _members)
        if (m.parentId == id || m.motherId == id) m,
    ]);
    final spouses = spousesOf(id);
    final groups = <({ClanMember? spouse, List<ClanMember> kids})>[];
    final placed = <String>{};
    for (final sp in spouses) {
      final mine = [
        for (final k in kids)
          if (k.motherId == sp.id || k.parentId == sp.id) k,
      ];
      placed.addAll(mine.map((k) => k.id));
      if (mine.isNotEmpty) groups.add((spouse: sp, kids: mine));
    }
    final rest = [for (final k in kids) if (!placed.contains(k.id)) k];
    if (rest.isNotEmpty) groups.add((spouse: null, kids: rest));
    return groups;
  }

  /// Adds or changes the marriage between [a] and [b]. Married becomes the
  /// current spouse of both; divorced / widowed keeps the record only.
  void setMarriage(String a, String b, String status) {
    if (a == b || findMember(a) == null || findMember(b) == null) return;
    final normalizedStatus = status == 'married' ? '' : status;
    final idx = _edges.indexWhere((e) => e.type == 'SPOUSE' && e.links(a, b));
    if (idx == -1) {
      _edges.add(RelationEdge(from: a, to: b, type: 'SPOUSE', status: normalizedStatus));
    } else {
      _edges[idx] = _edges[idx].copyWith(status: normalizedStatus);
    }
    void setSpouse(String who, String? spouse) {
      final i = _members.indexWhere((m) => m.id == who);
      if (i == -1) return;
      _members[i] = spouse == null
          ? _members[i].copyWith(clearSpouse: true)
          : _members[i].copyWith(spouseId: spouse);
    }

    if (normalizedStatus.isEmpty) {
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

  /// [isAdopted] for a whole-tree view: one pass over the edges.
  bool Function(String childId) adoptedLookup() {
    final adopted = {
      for (final e in _edges)
        if (e.type == 'PARENT_CHILD' && e.adopted) e.to,
    };
    return adopted.contains;
  }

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

  /// Where each id sits in [_members]. Built on first lookup, dropped on
  /// every change, and checked on every hit, so a stale entry only costs a
  /// rebuild, never a wrong answer.
  Map<String, int>? _idIndex;

  ClanMember? findMember(String id) {
    final hit = _idIndex?[id];
    if (hit != null && hit < _members.length && _members[hit].id == id) {
      return _members[hit];
    }
    final index = <String, int>{};
    for (var i = 0; i < _members.length; i++) {
      index.putIfAbsent(_members[i].id, () => i);
    }
    _idIndex = index;
    final i = index[id];
    return i == null ? null : _members[i];
  }

  /// Goes up by one on every change, so callers can keep work that only
  /// depends on the tree (kinship graph, book order) until it moves.
  int _revision = 0;
  int get revision => _revision;

  @override
  void notifyListeners() {
    _revision++;
    _idIndex = null;
    super.notifyListeners();
  }

  /// Children eldest first: by the stored order, then birth year.
  List<ClanMember> childrenOf(String parentId) =>
      sortSiblings(_members.where((m) => m.parentId == parentId).toList());

  /// Eldest first: by the stored order when both have one, else by birth
  /// year (unknown last), then by order.
  static List<ClanMember> sortSiblings(List<ClanMember> list) {
    return list
      ..sort((a, b) {
        if (a.birthOrder != null && b.birthOrder != null) {
          final c = a.birthOrder!.compareTo(b.birthOrder!);
          if (c != 0) return c;
        }
        final y = (a.birthYear ?? 9999).compareTo(b.birthYear ?? 9999);
        if (y != 0) return y;
        return (a.birthOrder ?? 1000).compareTo(b.birthOrder ?? 1000);
      });
  }

  /// Wives / husbands of a person (every marriage).
  List<ClanMember> spousesOf(String id) => [for (final m in marriagesOf(id)) m.person];

  /// "Con thứ 2" of the father, counting by the sorted order.
  int siblingRank(ClanMember m) {
    if (m.parentId == null) return 0;
    final sibs = childrenOf(m.parentId!);
    return sibs.indexWhere((x) => x.id == m.id) + 1;
  }

  /// "Con trưởng", "Con thứ 2", "Con út".
  String siblingLabel(ClanMember m) {
    if (m.parentId == null) return '';
    final sibs = childrenOf(m.parentId!);
    if (sibs.length < 2) return '';
    final r = siblingRank(m);
    final t = appL10n;
    if (r == 1) {
      return m.isFemale ? t.genealogyEldestDaughter : t.genealogyEldestSon;
    }
    if (r == sibs.length) {
      return m.isFemale ? t.genealogyYoungestDaughter : t.genealogyYoungestSon;
    }
    return t.genealogyChildNth(r);
  }

  /// Next free order among a father's children.
  int nextBirthOrder(String parentId) {
    final sibs = _members.where((m) => m.parentId == parentId);
    var maxOrder = 0;
    for (final x in sibs) {
      final o = x.birthOrder ?? 0;
      if (o > maxOrder) maxOrder = o;
    }
    return (maxOrder > 0 ? maxOrder : sibs.length) + 1;
  }

  /// A new child of [parent]: generation, branch and order follow.
  GraphValidationResult addChildOf(
    ClanMember parent, {
    required String name,
    required String gender,
    String? motherId,
    int? birthYear,
    bool isAlive = true,
    String? id,
    String clanSide = '',
  }) {
    var effectiveParent = parent;
    var resolvedMotherId = motherId;
    if (parent.side == 'SPOUSE') {
      ClanMember? fallbackSpouse;
      ClanMember? sideMatch;
      for (final m in marriagesOf(parent.id)) {
        if (m.person.side == 'SPOUSE') continue;
        fallbackSpouse ??= m.person;
        if (isPrimaryTreeSide(m.person.side, clanSide)) {
          sideMatch = m.person;
          break;
        }
      }
      if (sideMatch == null && fallbackSpouse == null) {
        for (final m in _members) {
          if (m.spouseId == parent.id && m.side != 'SPOUSE') {
            fallbackSpouse = m;
            break;
          }
        }
      }
      if (sideMatch != null) {
        effectiveParent = sideMatch;
      } else if (fallbackSpouse != null) {
        effectiveParent = fallbackSpouse;
      }
      resolvedMotherId ??= parent.isFemale ? parent.id : null;
    }
    final resolvedSide =
        effectiveParent.side == 'SELF' || effectiveParent.side == 'SPOUSE'
            ? primarySideFor(clanSide)
            : effectiveParent.side;
    return addMember(ClanMember(
      id: id ?? _nextMemberId(),
      name: name.trim(),
      relation: gender == 'female' ? 'Con gái' : 'Con trai',
      branch: effectiveParent.branch,
      generation: effectiveParent.generation + 1,
      birthYear: birthYear,
      isAlive: isAlive,
      parentId: effectiveParent.id,
      motherId: resolvedMotherId,
      gender: gender,
      birthOrder: nextBirthOrder(effectiveParent.id),
      side: resolvedSide,
    ));
  }

  /// A wife / husband married into the family.
  GraphValidationResult addSpouseOf(ClanMember person, {required String name, int? birthYear, bool isAlive = true}) {
    final id = _nextMemberId();
    final r = addMember(ClanMember(
      id: id,
      name: name.trim(),
      relation: person.isFemale ? 'Chồng' : 'Vợ',
      branch: person.branch,
      generation: person.generation,
      birthYear: birthYear,
      isAlive: isAlive,
      gender: person.isFemale ? 'male' : 'female',
      side: 'SPOUSE',
    ));
    if (r.valid) setMarriage(person.id, id, '');
    return r;
  }

  /// A father above [child] (who had none).
  GraphValidationResult addParentOf(ClanMember child, {required String name, int? birthYear, bool isAlive = false}) {
    if (child.parentId != null) {
      return const GraphValidationResult(valid: false, error: 'HAS_PARENT');
    }
    final id = _nextMemberId();
    final r = addMember(ClanMember(
      id: id,
      name: name.trim(),
      relation: 'Cha',
      branch: child.branch,
      generation: child.generation > 1 ? child.generation - 1 : 1,
      birthYear: birthYear,
      isAlive: isAlive,
      gender: 'male',
      side: child.side,
    ));
    if (!r.valid) return r;
    if (child.generation <= 1) {
      // Everyone moves one generation down under the new root.
      for (var i = 0; i < _members.length; i++) {
        if (_members[i].id != id) _members[i] = _members[i].copyWith(generation: _members[i].generation + 1);
      }
    }
    return updateMember(findMember(child.id)!.copyWith(parentId: id));
  }

  /// Ancestors of [id], father first.
  List<String> ancestorsOf(String id) {
    final out = <String>[];
    var cur = findMember(id)?.parentId;
    while (cur != null && !out.contains(cur)) {
      out.add(cur);
      cur = findMember(cur)?.parentId;
    }
    return out;
  }

  /// Big trees open folded: the top generations and my own line stay open,
  /// other branches from my father's generation down start closed.
  Set<String> defaultCollapsed({int openUpTo = 40, String clanSide = ''}) {
    final tree = treeMembersForSide(clanSide);
    if (tree.length <= openUpTo) return {};
    final ego = findMember(_egoMemberId);
    final egoGen = ego?.generation ?? 3;
    final keep = {...ancestorsOf(_egoMemberId), _egoMemberId};
    final hasKids = {for (final m in tree) if (m.parentId != null) m.parentId!};
    return {
      for (final m in tree)
        if (hasKids.contains(m.id) && !keep.contains(m.id) && m.generation >= egoGen - 1) m.id,
    };
  }

  /// Several children at once, one per line: "Tên, 1975, nữ" (year and
  /// gender optional, in any order; "đã mất" marks the dead).
  int addChildrenFromLines(
    ClanMember parent,
    List<String> lines, {
    String? motherId,
    String defaultGender = '',
    String clanSide = '',
  }) {
    var n = 0;
    for (final line in lines) {
      final parts = line.split(RegExp(r'[,;]')).map((x) => x.trim()).where((x) => x.isNotEmpty).toList();
      if (parts.isEmpty) continue;
      var name = parts.first;
      int? year;
      var g = '';
      var alive = true;
      for (final p in parts.skip(1)) {
        final low = p.toLowerCase();
        final y = int.tryParse(p);
        if (y != null && y > 1000 && y < 2200) {
          year = y;
        } else if (low == 'nữ' || low == 'gái' || low == 'con gái') {
          g = 'female';
        } else if (low == 'nam' || low == 'trai' || low == 'con trai') {
          g = 'male';
        } else if (low.contains('mất') || low.contains('khuất')) {
          alive = false;
        }
      }
      if (g.isEmpty) g = defaultGender.isNotEmpty ? defaultGender : ClanMember.guessGender(name, '');
      if (g.isEmpty) g = 'male';
      final r = addChildOf(parent,
          name: name, gender: g, motherId: motherId, birthYear: year, isAlive: alive,
          id: _nextMemberId(), clanSide: clanSide);
      if (r.valid) n++;
    }
    return n;
  }

  /// Order of a printed gia phả: each person, their wives / husbands, then
  /// their children eldest first, generation by generation down each line.
  /// Anyone left over (bên ngoại…) comes last.
  List<ClanMember> bookOrder([String clanSide = '']) {
    final tree = treeMembersForSide(clanSide);
    final ids = {for (final m in tree) m.id};
    final roots = sortSiblings(tree.where((m) => m.parentId == null || !ids.contains(m.parentId)).toList())
      ..sort((a, b) => a.generation.compareTo(b.generation));
    final out = <ClanMember>[];
    final seen = <String>{};
    // Looked up once for the whole walk, so a big tree stays fast.
    final spouseEdges = spouseEdgesById();
    final kids = childrenByParentId();
    void visit(ClanMember m) {
      if (!seen.add(m.id)) return;
      out.add(m);
      for (final sp in marriagesVia(m.id, spouseEdges[m.id] ?? const [])) {
        if (seen.add(sp.person.id)) out.add(sp.person);
      }
      for (final c in sortSiblings([...?kids[m.id]])) {
        visit(c);
      }
    }
    for (final r in roots) {
      visit(r);
    }
    for (final m in _members) {
      if (seen.add(m.id)) out.add(m);
    }
    return out;
  }

  /// Sample or merged people added without edit-history entries.
  void addMembersQuiet(Iterable<ClanMember> list, {Iterable<RelationEdge> edges = const []}) {
    for (final m in list) {
      if (findMember(m.id) == null) _members.add(m);
    }
    _edges.addAll(edges);
    notifyListeners();
  }

  /// Đinh: living men of the patrilineal tree (optionally of one branch).
  int dinhCount({String? branch, String clanSide = ''}) => _members
      .where((m) =>
          isPrimaryTreeSide(m.side, clanSide) &&
          m.isAlive &&
          m.isMale &&
          (branch == null || m.branch == branch))
      .length;

  /// Head counts for the clan overview.
  ({int total, int alive, int dead, int dinh, int generations, Map<String, int> byBranch}) stats({
    String clanSide = '',
  }) {
    final primary = treeMembersForSide(clanSide);
    final primaryIds = {for (final m in primary) m.id};
    final tree = _members.where((m) {
      if (isPrimaryTreeSide(m.side, clanSide)) return true;
      if (m.side != 'SPOUSE') return false;
      if (primarySideFor(clanSide) == 'PATERNAL') return true;
      return (m.spouseId != null && primaryIds.contains(m.spouseId)) ||
          marriagesOf(m.id).any((x) => primaryIds.contains(x.person.id));
    }).toList();
    final byBranch = <String, int>{};
    var maxGen = 0;
    for (final m in tree) {
      if (m.branch.isNotEmpty) byBranch[m.branch] = (byBranch[m.branch] ?? 0) + 1;
      if (m.generation > maxGen) maxGen = m.generation;
    }
    final alive = tree.where((m) => m.isAlive).length;
    return (
      total: tree.length,
      alive: alive,
      dead: tree.length - alive,
      dinh: dinhCount(clanSide: clanSide),
      generations: maxGen,
      byBranch: byBranch,
    );
  }

  List<ClanMember> searchMembers({String query = '', String branch = allBranches}) {
    return _members.where((m) {
      final branchOk = branch == allBranches || m.branch == branch;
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
        if (_history.isNotEmpty) 'history': _history.map((e) => e.toJson()).toList(),
      };

  void loadFromJson(Map<String, dynamic> json) {
    _history.clear();
    final rawHistory = json['history'] as List<dynamic>?;
    if (rawHistory != null) {
      _history.addAll(rawHistory.map(
          (e) => TreeEdit.fromJson(Map<String, dynamic>.from(e as Map))));
    }
    final rawMembers = json['members'] as List<dynamic>?;
    final rawEdges = json['edges'] as List<dynamic>?;
    if (rawMembers != null) {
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

  ({
    String egoMemberId,
    List<ClanMember> members,
    List<RelationEdge> edges,
    List<TreeEdit> history,
  }) takeSnapshot() => (
        egoMemberId: _egoMemberId,
        members: List<ClanMember>.from(_members),
        edges: List<RelationEdge>.from(_edges),
        history: List<TreeEdit>.from(_history),
      );

  void restoreSnapshot(
    ({
      String egoMemberId,
      List<ClanMember> members,
      List<RelationEdge> edges,
      List<TreeEdit> history,
    }) snap,
  ) {
    _egoMemberId = snap.egoMemberId;
    _members
      ..clear()
      ..addAll(snap.members);
    _edges
      ..clear()
      ..addAll(snap.edges);
    _history
      ..clear()
      ..addAll(snap.history);
    notifyListeners();
  }

  /// Tính lại `childrenIds` của mọi người từ `parentId`.
  /// Giữ thứ tự cũ của các con vẫn còn thuộc cha đó, con mới thêm vào cuối.
  void rebuildChildren() {
    _rebuildChildren();
    notifyListeners();
  }

  void _rebuildChildren() {
    final actualKids = <String, List<String>>{};
    for (final m in _members) {
      final pid = m.parentId;
      if (pid != null && pid.isNotEmpty && pid != m.id) {
        actualKids.putIfAbsent(pid, () => []).add(m.id);
      }
    }
    for (var i = 0; i < _members.length; i++) {
      final m = _members[i];
      final actual = actualKids[m.id] ?? const <String>[];
      final actualSet = actual.toSet();
      final next = <String>[];
      final seen = <String>{};
      for (final oldCid in m.childrenIds) {
        if (actualSet.contains(oldCid) && seen.add(oldCid)) {
          next.add(oldCid);
        }
      }
      for (final cid in actual) {
        if (seen.add(cid)) {
          next.add(cid);
        }
      }
      var same = next.length == m.childrenIds.length;
      if (same) {
        for (var j = 0; j < next.length; j++) {
          if (next[j] != m.childrenIds[j]) {
            same = false;
            break;
          }
        }
      }
      if (!same) {
        _members[i] = m.copyWith(childrenIds: next);
      }
    }
  }

  static ClanMember _parseRemoteMember(Map<String, dynamic> raw) {
    final m = ClanMember.fromJson(raw);
    if (m.id.isEmpty) {
      throw const FormatException('ClanMember id cannot be empty');
    }
    return m;
  }

  static RelationEdge _parseRemoteEdge(Map<String, dynamic> raw) {
    final e = RelationEdge.fromJson(raw);
    if (e.from.isEmpty || e.to.isEmpty || e.type.isEmpty) {
      throw const FormatException('RelationEdge requires from, to, type');
    }
    return e;
  }

  static TreeEdit _parseRemoteEdit(Map<String, dynamic> raw) {
    final e = TreeEdit.fromJson(raw);
    final rawId = raw['id'] as String?;
    if ((rawId == null || rawId.isEmpty) &&
        e.atIso.isEmpty &&
        e.personId.isEmpty) {
      throw const FormatException('TreeEdit cannot be empty');
    }
    return e;
  }

  /// Trộn dữ liệu nhận từ server vào cây trên máy một cách nguyên tử:
  /// - Kiểm tra và parse toàn bộ [persons], [edges], [edits] trước khi sửa
  ///   bất kỳ danh sách nào; nếu một bản ghi hỏng thì cây cũ giữ nguyên.
  /// - Không bao giờ đổi [egoMemberId] ("Tôi trên cây gia phả").
  /// - Giữ nguyên các thành viên và cạnh nối của phía không thuộc dòng họ
  ///   (`!isClanSide(m.side, clanSide)`).
  /// - Tính lại `childrenIds` ở cuối bằng [rebuildChildren].
  void mergeRemote({
    List<Map<String, dynamic>>? persons,
    List<Map<String, dynamic>>? edges,
    List<Map<String, dynamic>>? edits,
    Set<String> removedPersons = const {},
    Set<String> removedEdges = const {},
    String clanSide = '',
  }) {
    final parsedPersons = persons == null
        ? null
        : <ClanMember>[
            for (final raw in persons) _parseRemoteMember(raw),
          ];
    final parsedEdges = edges == null
        ? null
        : <RelationEdge>[
            for (final raw in edges) _parseRemoteEdge(raw),
          ];
    final parsedEdits = edits == null
        ? null
        : <TreeEdit>[
            for (final raw in edits) _parseRemoteEdit(raw),
          ];

    final protectedLocalIds = <String>{
      for (final m in _members)
        if (!isClanSide(m.side, clanSide)) m.id,
    };

    final effectiveRemovedPersons =
        removedPersons.difference(protectedLocalIds);
    if (effectiveRemovedPersons.isNotEmpty) {
      _members.removeWhere((m) => effectiveRemovedPersons.contains(m.id));
      _edges.removeWhere(
        (e) =>
            effectiveRemovedPersons.contains(e.from) ||
            effectiveRemovedPersons.contains(e.to),
      );
    }

    if (parsedPersons != null) {
      // One map up front instead of a scan per incoming person.
      final at = <String, int>{};
      for (var i = 0; i < _members.length; i++) {
        at.putIfAbsent(_members[i].id, () => i);
      }
      for (final incoming in parsedPersons) {
        if (protectedLocalIds.contains(incoming.id)) continue;
        final idx = at[incoming.id] ?? -1;
        if (idx == -1) {
          at[incoming.id] = _members.length;
          _members.add(incoming);
        } else {
          final existing = _members[idx];
          final keptChildren = incoming.childrenIds.isNotEmpty
              ? incoming.childrenIds
              : existing.childrenIds;
          _members[idx] = incoming.copyWith(childrenIds: keptChildren);
        }
      }
    }

    if (effectiveRemovedPersons.isNotEmpty) {
      for (var i = 0; i < _members.length; i++) {
        var m = _members[i];
        var changed = false;
        if (m.parentId != null &&
            effectiveRemovedPersons.contains(m.parentId)) {
          m = m.copyWith(clearParent: true);
          changed = true;
        }
        if (m.motherId != null &&
            effectiveRemovedPersons.contains(m.motherId)) {
          m = m.copyWith(clearMother: true);
          changed = true;
        }
        if (m.spouseId != null &&
            effectiveRemovedPersons.contains(m.spouseId)) {
          m = m.copyWith(clearSpouse: true);
          changed = true;
        }
        if (changed) _members[i] = m;
      }
    }

    if (removedEdges.isNotEmpty) {
      _edges.removeWhere((e) {
        if (protectedLocalIds.contains(e.from) ||
            protectedLocalIds.contains(e.to)) {
          return false;
        }
        return removedEdges.contains(edgeDocId(e.toJson()));
      });
    }

    if (parsedEdges != null) {
      final edgeIndexById = <String, int>{
        for (var i = 0; i < _edges.length; i++)
          edgeDocId(_edges[i].toJson()): i,
      };
      for (final incoming in parsedEdges) {
        if (protectedLocalIds.contains(incoming.from) ||
            protectedLocalIds.contains(incoming.to)) {
          continue;
        }
        if (effectiveRemovedPersons.contains(incoming.from) ||
            effectiveRemovedPersons.contains(incoming.to)) {
          continue;
        }
        final docId = edgeDocId(incoming.toJson());
        final idx = edgeIndexById[docId];
        if (idx == null) {
          edgeIndexById[docId] = _edges.length;
          _edges.add(incoming);
        } else {
          _edges[idx] = incoming;
        }
      }
    }

    if (parsedPersons != null) {
      final memberIds = {for (final m in _members) m.id};
      _edges.removeWhere((e) {
        if (protectedLocalIds.contains(e.from) &&
            protectedLocalIds.contains(e.to)) {
          return false;
        }
        return !memberIds.contains(e.from) || !memberIds.contains(e.to);
      });
    }

    if (parsedEdits != null && parsedEdits.isNotEmpty) {
      final byId = <String, TreeEdit>{};
      final order = <String, int>{};
      var seq = 0;
      for (final e in _history) {
        byId[e.id] = e;
        order[e.id] = seq++;
      }
      for (final e in parsedEdits) {
        order.putIfAbsent(e.id, () => seq++);
        byId[e.id] = e;
      }
      final merged = byId.values.toList()
        ..sort((a, b) {
          final c = a.atIso.compareTo(b.atIso);
          if (c != 0) return c;
          return (order[a.id] ?? 0).compareTo(order[b.id] ?? 0);
        });
      if (merged.length > 500) {
        merged.removeRange(0, merged.length - 500);
      }
      _history
        ..clear()
        ..addAll(merged);
    }

    _rebuildChildren();
    notifyListeners();
  }
}

/// Traditional clan titles (DEC-002), separate from app roles.
/// Giá trị lưu của chức danh "Trưởng họ".
const kClanHeadTitle = 'Trưởng họ'; // l10n-ignore: saved value

const clanTraditionalTitles = [kClanHeadTitle, 'Trưởng chi', 'Hội đồng gia tộc']; // l10n-ignore: saved value

/// Chữ hiện của chức danh trong họ theo ngôn ngữ app; chức danh tự gõ thì giữ nguyên.
String clanTraditionalTitleLabel(String title, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (title) {
    kClanHeadTitle => t.clanTitleHead,
    'Trưởng chi' => t.clanTitleBranchHead, // l10n-ignore: saved value
    'Hội đồng gia tộc' => t.clanTitleCouncil, // l10n-ignore: saved value
    _ => title,
  };
}

/// Labels for [ClanMember.graveStatus] (DEC-016).
Map<String, String> get graveStatusLabels => {
      'good': appL10n.genealogyGraveGood,
      'needsRepair': appL10n.genealogyGraveNeedsRepair,
      'repaired': appL10n.genealogyGraveRepaired,
    };
