part of '../app_state.dart';

class VaultDocument {
  final String id;
  final String title;
  final String type;
  final String encryptedSize;
  final String updatedAt;
  final String spaceOwner; // 'FAMILY' | 'PERSONAL'
  final String note;
  final String? encryptedFilePath;
  final String? ivBase64;

  /// dd/mm/yyyy when the paper expires (DEC-014), '' when it does not.
  final String expiryDate;

  /// Whose paper it is ("Giấy tờ của bà").
  final String ownerName;

  /// Number of the paper (CCCD, sổ BHYT…), shown hidden, copied on tap.
  final String docNumber;

  /// More pages after the first photo (back side, other pages), each
  /// encrypted with its own IV.
  final List<String> pagePaths;
  final List<String> pageIvs;
  final String updatedAtIso;

  const VaultDocument({
    required this.id,
    required this.title,
    required this.type,
    required this.encryptedSize,
    required this.updatedAt,
    this.spaceOwner = 'FAMILY',
    this.note = '',
    this.encryptedFilePath,
    this.ivBase64,
    this.expiryDate = '',
    this.ownerName = '',
    this.docNumber = '',
    this.pagePaths = const [],
    this.pageIvs = const [],
    this.updatedAtIso = '',
  });

  int get pageCount => (hasEncryptedAttachment ? 1 : 0) + pagePaths.length;

  /// "0012••••3456": the number with the middle hidden.
  String get maskedNumber {
    final n = docNumber.replaceAll(' ', '');
    if (n.length <= 6) return '••••';
    return '${n.substring(0, 4)}${'•' * (n.length - 8).clamp(2, 8)}${n.substring(n.length - 4)}';
  }

  bool get hasEncryptedAttachment =>
      encryptedFilePath != null &&
      encryptedFilePath!.isNotEmpty &&
      ivBase64 != null &&
      ivBase64!.isNotEmpty;

  VaultDocument copyWith({
    String? title,
    String? type,
    String? encryptedSize,
    String? updatedAt,
    String? spaceOwner,
    String? note,
    String? encryptedFilePath,
    String? ivBase64,
    String? expiryDate,
    String? ownerName,
    String? docNumber,
    List<String>? pagePaths,
    List<String>? pageIvs,
    String? updatedAtIso,
    bool clearPhotos = false,
  }) =>
      VaultDocument(
        ownerName: ownerName ?? this.ownerName,
        docNumber: docNumber ?? this.docNumber,
        pagePaths: clearPhotos ? const [] : (pagePaths ?? this.pagePaths),
        pageIvs: clearPhotos ? const [] : (pageIvs ?? this.pageIvs),
        id: id,
        title: title ?? this.title,
        type: type ?? this.type,
        encryptedSize: encryptedSize ?? this.encryptedSize,
        updatedAt: updatedAt ?? this.updatedAt,
        spaceOwner: spaceOwner ?? this.spaceOwner,
        note: note ?? this.note,
        encryptedFilePath:
            clearPhotos ? null : (encryptedFilePath ?? this.encryptedFilePath),
        ivBase64: clearPhotos ? null : (ivBase64 ?? this.ivBase64),
        expiryDate: expiryDate ?? this.expiryDate,
        updatedAtIso: updatedAtIso ?? this.updatedAtIso,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'type': type,
        'expiryDate': expiryDate,
        'encryptedSize': encryptedSize,
        'updatedAt': updatedAt,
        'spaceOwner': spaceOwner,
        'note': note,
        'encryptedFilePath': encryptedFilePath,
        'ivBase64': ivBase64,
        if (ownerName.isNotEmpty) 'ownerName': ownerName,
        if (docNumber.isNotEmpty) 'docNumber': docNumber,
        if (pagePaths.isNotEmpty) 'pagePaths': pagePaths,
        if (pageIvs.isNotEmpty) 'pageIvs': pageIvs,
        if (updatedAtIso.isNotEmpty) 'updatedAtIso': updatedAtIso,
      };

  factory VaultDocument.fromJson(Map<String, dynamic> j) => VaultDocument(
        id: j['id'] as String,
        title: j['title'] as String,
        type: j['type'] as String,
        encryptedSize: j['encryptedSize'] as String,
        updatedAt: j['updatedAt'] as String,
        spaceOwner: j['spaceOwner'] as String? ?? 'FAMILY',
        note: j['note'] as String? ?? '',
        encryptedFilePath: j['encryptedFilePath'] as String?,
        ivBase64: j['ivBase64'] as String?,
        expiryDate: j['expiryDate'] as String? ?? '',
        ownerName: j['ownerName'] as String? ?? '',
        docNumber: j['docNumber'] as String? ?? '',
        pagePaths: (j['pagePaths'] as List<dynamic>? ?? const [])
            .map((e) => '$e')
            .toList(),
        pageIvs: (j['pageIvs'] as List<dynamic>? ?? const [])
            .map((e) => '$e')
            .toList(),
        updatedAtIso: j['updatedAtIso'] as String? ?? '',
      );
}

class VaultAuditEntry {
  final String timestamp;
  final String action;

  const VaultAuditEntry({required this.timestamp, required this.action});

  Map<String, dynamic> toJson() => {'timestamp': timestamp, 'action': action};

  factory VaultAuditEntry.fromJson(Map<String, dynamic> j) => VaultAuditEntry(
        timestamp: j['timestamp'] as String,
        action: j['action'] as String,
      );
}

class EmergencyBreakGlassGrant {
  final String grantedToPersonId;
  final String grantedToName;
  final String grantedToRelation;
  final bool active;
  final DateTime expiresAt;

  const EmergencyBreakGlassGrant({
    this.grantedToPersonId = '',
    required this.grantedToName,
    required this.grantedToRelation,
    required this.active,
    required this.expiresAt,
  });

  bool isValidAt(DateTime now) => active && expiresAt.isAfter(now);

  Map<String, dynamic> toJson() => {
        if (grantedToPersonId.isNotEmpty)
          'grantedToPersonId': grantedToPersonId,
        'grantedToName': grantedToName,
        'grantedToRelation': grantedToRelation,
        'active': active,
        'expiresAt': expiresAt.toIso8601String(),
      };

  factory EmergencyBreakGlassGrant.fromJson(Map<String, dynamic> j) =>
      EmergencyBreakGlassGrant(
        grantedToPersonId: j['grantedToPersonId'] as String? ?? '',
        grantedToName: j['grantedToName'] as String,
        grantedToRelation: j['grantedToRelation'] as String,
        active: j['active'] as bool? ?? false,
        expiresAt:
            DateTime.tryParse(j['expiresAt'] as String? ?? '') ?? hubNow(),
      );
}
