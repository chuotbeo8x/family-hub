import 'settings_models.dart';

/// Authentication provider backing a user's session.
enum AuthProviderType {
  localGuest,
  phoneOtp,
  google,
  email,
  apple,
  seniorQr,
}

extension AuthProviderTypeX on AuthProviderType {
  String get label {
    switch (this) {
      case AuthProviderType.localGuest:
        return 'Chỉ trên máy này';
      case AuthProviderType.phoneOtp:
        return 'Số điện thoại';
      case AuthProviderType.google:
        return 'Tài khoản Google';
      case AuthProviderType.email:
        return 'Email';
      case AuthProviderType.apple:
        return 'Tài khoản Apple';
      case AuthProviderType.seniorQr:
        return 'Máy ông bà (ghép mã)';
    }
  }
}

/// 4 lifecycle states of a Person across Family Hub & Clan OS.
enum PersonLifecycleStatus {
  claimed,
  invited,
  managed,
  deceased,
}

extension PersonLifecycleStatusX on PersonLifecycleStatus {
  String get label {
    switch (this) {
      case PersonLifecycleStatus.claimed:
        return 'Đã liên kết';
      case PersonLifecycleStatus.invited:
        return 'Đang mời';
      case PersonLifecycleStatus.managed:
        return 'Quản lý hộ';
      case PersonLifecycleStatus.deceased:
        return 'Đã khuất';
    }
  }

  String get description {
    switch (this) {
      case PersonLifecycleStatus.claimed:
        return 'Đang dùng ứng dụng';
      case PersonLifecycleStatus.invited:
        return 'Đã gửi mã, chờ người thân nhận';
      case PersonLifecycleStatus.managed:
        return 'Gia đình ghi hộ (trẻ nhỏ, ông bà chưa dùng)';
      case PersonLifecycleStatus.deceased:
        return 'Người đã khuất';
    }
  }
}

enum PersonGender {
  male,
  female,
  other,
}

extension PersonGenderX on PersonGender {
  String get label {
    switch (this) {
      case PersonGender.male:
        return 'Nam';
      case PersonGender.female:
        return 'Nữ';
      case PersonGender.other:
        return 'Khác';
    }
  }
}

/// Normalizes Vietnamese phone numbers to local 10-digit form (e.g. `0987654321`)
/// for deterministic deduplication and auto-claim matching.
String normalizePhoneNumber(String raw) {
  final digits = raw.replaceAll(RegExp(r'[^0-9+]'), '');
  if (digits.isEmpty) return '';
  if (digits.startsWith('+84')) {
    return '0${digits.substring(3)}';
  }
  if (digits.startsWith('84') && digits.length >= 10) {
    return '0${digits.substring(2)}';
  }
  return digits.replaceAll('+', '');
}

/// Signed-in (or local offline) account entity, separated cleanly from PersonRecord.
class AuthAccount {
  final String id;
  final AuthProviderType provider;
  final String phone;
  final String email;
  final String displayName;
  final bool isVerified;
  final String? claimedPersonId;
  final bool onboardingCompleted;
  final bool isExploreMode;
  final String? lastLoginAtIso;

  /// Đã lấy ảnh Google làm ảnh đại diện một lần (không tự lấy lại nữa).
  final bool googlePhotoImported;

  /// Nhà trên server mà tài khoản này đang ở (null: chưa vào nhà nào).
  /// Chỉ lưu trên máy, không đồng bộ.
  final String? cloudUid;
  final String? cloudFamilyId;

  /// Người (PersonRecord id) của tài khoản trong nhà trên server.
  final String? cloudPersonId;

  /// 'admin' | 'member' | 'senior'.
  final String? cloudLevel;

  /// Họ trên server mà tài khoản này đang ở (null: chưa vào họ nào).
  /// Chỉ lưu trên máy, không đồng bộ.
  final String? cloudClanId;

  /// Người trên cây/hồ sơ của tài khoản trong họ trên server.
  final String? cloudClanPersonId;

  /// 'admin' | 'manager' | 'member' | 'viewer'.
  final String? cloudClanLevel;

  /// Danh sách nhiệm vụ trong họ ('treasurer', 'scholarship', 'secretary', 'rites').
  final List<String> cloudClanDuties;

  /// Khoá chi chuẩn hoá của biên tập viên chi (vd: 'chi 2').
  final String cloudClanBranchKey;

  const AuthAccount({
    this.id = 'acc_local_primary',
    this.provider = AuthProviderType.localGuest,
    this.phone = '',
    this.email = '',
    this.displayName = '',
    this.isVerified = false,
    this.claimedPersonId,
    this.onboardingCompleted = false,
    this.isExploreMode = false,
    this.lastLoginAtIso,
    this.googlePhotoImported = false,
    this.cloudUid,
    this.cloudFamilyId,
    this.cloudPersonId,
    this.cloudLevel,
    this.cloudClanId,
    this.cloudClanPersonId,
    this.cloudClanLevel,
    this.cloudClanDuties = const [],
    this.cloudClanBranchKey = '',
  });

  const AuthAccount.sample({
    this.id = 'acc_local_primary',
    this.provider = AuthProviderType.localGuest,
    this.phone = '0987.654.321',
    this.email = 'hung.nguyen@familyhub.vn',
    this.displayName = 'Nguyễn Hùng',
    this.isVerified = false,
    this.claimedPersonId = 'm5',
    this.onboardingCompleted = true,
    this.isExploreMode = false,
    this.lastLoginAtIso,
    this.googlePhotoImported = false,
    this.cloudUid,
    this.cloudFamilyId,
    this.cloudPersonId,
    this.cloudLevel,
    this.cloudClanId,
    this.cloudClanPersonId,
    this.cloudClanLevel,
    this.cloudClanDuties = const [],
    this.cloudClanBranchKey = '',
  });

  bool get isCloudAuthenticated =>
      (cloudUid != null && cloudUid!.isNotEmpty) ||
      provider == AuthProviderType.google ||
      provider == AuthProviderType.email ||
      provider == AuthProviderType.phoneOtp ||
      provider == AuthProviderType.apple;

  bool get isCloudSignedIn =>
      isCloudAuthenticated || provider == AuthProviderType.seniorQr;

  String get normalizedPhone => normalizePhoneNumber(phone);

  AuthAccount copyWith({
    String? id,
    AuthProviderType? provider,
    String? phone,
    String? email,
    String? displayName,
    bool? isVerified,
    String? claimedPersonId,
    bool clearClaimedPerson = false,
    bool? onboardingCompleted,
    bool? isExploreMode,
    String? lastLoginAtIso,
    bool? googlePhotoImported,
    String? cloudUid,
    String? cloudFamilyId,
    String? cloudPersonId,
    String? cloudLevel,
    String? cloudClanId,
    String? cloudClanPersonId,
    String? cloudClanLevel,
    List<String>? cloudClanDuties,
    String? cloudClanBranchKey,
    bool clearCloud = false,
    bool clearFamilyCloud = false,
    bool clearClanCloud = false,
  }) {
    final clearFam = clearCloud || clearFamilyCloud;
    final clearClan = clearCloud || clearClanCloud;
    final nextFamilyId =
        clearFam ? null : (cloudFamilyId ?? this.cloudFamilyId);
    final nextClanId = clearClan ? null : (cloudClanId ?? this.cloudClanId);
    final nextUid = clearCloud
        ? null
        : ((clearFamilyCloud && nextClanId == null) ||
                (clearClanCloud && nextFamilyId == null)
            ? null
            : (cloudUid ?? this.cloudUid));
    return AuthAccount(
      id: id ?? this.id,
      provider: provider ?? this.provider,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      displayName: displayName ?? this.displayName,
      isVerified: isVerified ?? this.isVerified,
      claimedPersonId: clearClaimedPerson
          ? null
          : (claimedPersonId ?? this.claimedPersonId),
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      isExploreMode: isExploreMode ?? this.isExploreMode,
      lastLoginAtIso: lastLoginAtIso ?? this.lastLoginAtIso,
      googlePhotoImported: googlePhotoImported ?? this.googlePhotoImported,
      cloudUid: nextUid,
      cloudFamilyId: nextFamilyId,
      cloudPersonId: clearFam ? null : (cloudPersonId ?? this.cloudPersonId),
      cloudLevel: clearFam ? null : (cloudLevel ?? this.cloudLevel),
      cloudClanId: nextClanId,
      cloudClanPersonId:
          clearClan ? null : (cloudClanPersonId ?? this.cloudClanPersonId),
      cloudClanLevel:
          clearClan ? null : (cloudClanLevel ?? this.cloudClanLevel),
      cloudClanDuties: clearClan
          ? const []
          : (cloudClanDuties != null
              ? List<String>.unmodifiable(cloudClanDuties)
              : this.cloudClanDuties),
      cloudClanBranchKey:
          clearClan ? '' : (cloudClanBranchKey ?? this.cloudClanBranchKey),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'provider': provider.name,
        'phone': phone,
        'email': email,
        'displayName': displayName,
        'isVerified': isVerified,
        'claimedPersonId': claimedPersonId,
        'onboardingCompleted': onboardingCompleted,
        'isExploreMode': isExploreMode,
        'lastLoginAtIso': lastLoginAtIso,
        'googlePhotoImported': googlePhotoImported,
        'cloudUid': cloudUid,
        'cloudFamilyId': cloudFamilyId,
        'cloudPersonId': cloudPersonId,
        'cloudLevel': cloudLevel,
        'cloudClanId': cloudClanId,
        'cloudClanPersonId': cloudClanPersonId,
        'cloudClanLevel': cloudClanLevel,
        'cloudClanDuties': cloudClanDuties,
        'cloudClanBranchKey': cloudClanBranchKey,
      };

  factory AuthAccount.fromJson(Map<String, dynamic> json) => AuthAccount(
        id: json['id'] as String? ?? 'acc_local_primary',
        provider: AuthProviderType.values.firstWhere(
          (e) => e.name == json['provider'],
          orElse: () => AuthProviderType.localGuest,
        ),
        phone: json['phone'] as String? ?? '',
        email: json['email'] as String? ?? '',
        displayName: json['displayName'] as String? ?? '',
        isVerified: json['isVerified'] as bool? ?? false,
        claimedPersonId: json['claimedPersonId'] as String?,
        onboardingCompleted: json['onboardingCompleted'] as bool? ?? true,
        isExploreMode: json['isExploreMode'] as bool? ?? false,
        lastLoginAtIso: json['lastLoginAtIso'] as String?,
        googlePhotoImported: json['googlePhotoImported'] as bool? ?? false,
        cloudUid: json['cloudUid'] as String?,
        cloudFamilyId: json['cloudFamilyId'] as String?,
        cloudPersonId: json['cloudPersonId'] as String?,
        cloudLevel: json['cloudLevel'] as String?,
        cloudClanId: json['cloudClanId'] as String?,
        cloudClanPersonId: json['cloudClanPersonId'] as String?,
        cloudClanLevel: json['cloudClanLevel'] as String?,
        cloudClanDuties: json['cloudClanDuties'] is List
            ? List<String>.unmodifiable(
                (json['cloudClanDuties'] as List).map((e) => e.toString()),
              )
            : const [],
        cloudClanBranchKey: json['cloudClanBranchKey'] as String? ?? '',
      );
}

/// Single Source of Truth representing one real human across Personal, Family, Clan & Genealogy.
class PersonRecord {
  final String id;
  final String fullName;
  final String nickname;
  final PersonGender gender;
  final String? birthDate;
  final int? birthYear;
  final String phone;
  final String province;
  final String bloodType;
  final bool isAlive;
  final PersonLifecycleStatus lifecycleStatus;
  final String? claimedByAccountId;
  final String? avatarPath;

  const PersonRecord({
    required this.id,
    required this.fullName,
    this.nickname = '',
    this.gender = PersonGender.other,
    this.birthDate,
    this.birthYear,
    this.phone = '',
    this.province = '',
    this.bloodType = '',
    this.isAlive = true,
    this.lifecycleStatus = PersonLifecycleStatus.managed,
    this.claimedByAccountId,
    this.avatarPath,
  });

  String get normalizedPhone => normalizePhoneNumber(phone);

  bool get canBeInvited =>
      isAlive && lifecycleStatus != PersonLifecycleStatus.claimed;

  PersonRecord copyWith({
    String? fullName,
    String? nickname,
    PersonGender? gender,
    String? birthDate,
    bool clearBirthDate = false,
    int? birthYear,
    bool clearBirthYear = false,
    String? phone,
    String? province,
    String? bloodType,
    bool? isAlive,
    PersonLifecycleStatus? lifecycleStatus,
    String? claimedByAccountId,
    bool clearClaimedAccount = false,
    String? avatarPath,
    bool clearAvatar = false,
  }) {
    final nextAlive = isAlive ?? this.isAlive;
    final nextStatus = !nextAlive
        ? PersonLifecycleStatus.deceased
        : (lifecycleStatus ?? this.lifecycleStatus);
    return PersonRecord(
      id: id,
      fullName: fullName ?? this.fullName,
      nickname: nickname ?? this.nickname,
      gender: gender ?? this.gender,
      birthDate: clearBirthDate ? null : (birthDate ?? this.birthDate),
      birthYear: clearBirthYear ? null : (birthYear ?? this.birthYear),
      phone: phone ?? this.phone,
      province: province ?? this.province,
      bloodType: bloodType ?? this.bloodType,
      isAlive: nextAlive,
      lifecycleStatus: nextStatus,
      claimedByAccountId: clearClaimedAccount
          ? null
          : (claimedByAccountId ?? this.claimedByAccountId),
      avatarPath: clearAvatar ? null : (avatarPath ?? this.avatarPath),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'fullName': fullName,
        'nickname': nickname,
        'gender': gender.name,
        'birthDate': birthDate,
        'birthYear': birthYear,
        'phone': phone,
        'province': province,
        'bloodType': bloodType,
        'isAlive': isAlive,
        'lifecycleStatus': lifecycleStatus.name,
        'claimedByAccountId': claimedByAccountId,
        if (avatarPath != null) 'avatarPath': avatarPath,
      };

  factory PersonRecord.fromJson(Map<String, dynamic> json) => PersonRecord(
        id: json['id'] as String,
        fullName: json['fullName'] as String? ?? '',
        nickname: json['nickname'] as String? ?? '',
        gender: PersonGender.values.firstWhere(
          (g) => g.name == json['gender'],
          orElse: () => PersonGender.other,
        ),
        birthDate: json['birthDate'] as String?,
        birthYear: (json['birthYear'] as num?)?.toInt(),
        phone: json['phone'] as String? ?? '',
        province: json['province'] as String? ?? '',
        bloodType: json['bloodType'] as String? ?? '',
        isAlive: json['isAlive'] as bool? ?? true,
        lifecycleStatus: PersonLifecycleStatus.values.firstWhere(
          (s) => s.name == json['lifecycleStatus'],
          orElse: () => PersonLifecycleStatus.managed,
        ),
        claimedByAccountId: json['claimedByAccountId'] as String?,
        avatarPath: json['avatarPath'] as String?,
      );
}

/// Invite code / QR payload supporting Direct 1-1 claim, Group invite, and Senior Companion QR.
class SpaceInvite {
  final String id;
  final String spaceInstanceId;
  final AppSpace spaceType;
  final String spaceName;
  final String code;
  final String? targetPersonId;
  final String? targetPersonName;
  final SpaceAccessLevel presetAccessLevel;
  final bool isSeniorPairing;
  final String createdByName;
  final String createdAtIso;
  final String expiresAtIso;
  final int maxUses;
  final int usedCount;
  final bool revoked;

  const SpaceInvite({
    required this.id,
    required this.spaceInstanceId,
    required this.spaceType,
    required this.spaceName,
    required this.code,
    this.targetPersonId,
    this.targetPersonName,
    this.presetAccessLevel = SpaceAccessLevel.member,
    this.isSeniorPairing = false,
    required this.createdByName,
    required this.createdAtIso,
    required this.expiresAtIso,
    this.maxUses = 1,
    this.usedCount = 0,
    this.revoked = false,
  });

  bool get isDirectInvite =>
      targetPersonId != null && targetPersonId!.isNotEmpty;

  bool isValidAt(DateTime now) {
    if (revoked) return false;
    if (usedCount >= maxUses) return false;
    final exp = DateTime.tryParse(expiresAtIso);
    if (exp != null && now.isAfter(exp)) return false;
    return true;
  }

  String get deepLink => 'familyhub://invite?code=$code';

  String get shareMessage {
    if (isSeniorPairing) {
      return 'Mã ghép máy cho ${targetPersonName ?? "ông bà"} vào $spaceName trên Gia Ký: $code. Mở Gia Ký, chọn "Máy của ông bà" rồi nhập mã.';
    }
    if (isDirectInvite) {
      return '$createdByName mời $targetPersonName tham gia "$spaceName" trên Gia Ký. Tải app và nhập mã mời: $code ($deepLink)';
    }
    return '$createdByName mời bạn tham gia "$spaceName" trên Gia Ký. Mở app và nhập mã mời: $code ($deepLink)';
  }

  SpaceInvite copyWith({
    int? usedCount,
    bool? revoked,
  }) {
    return SpaceInvite(
      id: id,
      spaceInstanceId: spaceInstanceId,
      spaceType: spaceType,
      spaceName: spaceName,
      code: code,
      targetPersonId: targetPersonId,
      targetPersonName: targetPersonName,
      presetAccessLevel: presetAccessLevel,
      isSeniorPairing: isSeniorPairing,
      createdByName: createdByName,
      createdAtIso: createdAtIso,
      expiresAtIso: expiresAtIso,
      maxUses: maxUses,
      usedCount: usedCount ?? this.usedCount,
      revoked: revoked ?? this.revoked,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'spaceInstanceId': spaceInstanceId,
        'spaceType': spaceType.name,
        'spaceName': spaceName,
        'code': code,
        'targetPersonId': targetPersonId,
        'targetPersonName': targetPersonName,
        'presetAccessLevel': presetAccessLevel.name,
        'isSeniorPairing': isSeniorPairing,
        'createdByName': createdByName,
        'createdAtIso': createdAtIso,
        'expiresAtIso': expiresAtIso,
        'maxUses': maxUses,
        'usedCount': usedCount,
        'revoked': revoked,
      };

  factory SpaceInvite.fromJson(Map<String, dynamic> json) => SpaceInvite(
        id: json['id'] as String,
        spaceInstanceId: json['spaceInstanceId'] as String? ?? 'family_default',
        spaceType: AppSpace.values.firstWhere(
          (s) => s.name == json['spaceType'],
          orElse: () => AppSpace.family,
        ),
        spaceName: json['spaceName'] as String? ?? '',
        code: json['code'] as String? ?? '',
        targetPersonId: json['targetPersonId'] as String?,
        targetPersonName: json['targetPersonName'] as String?,
        presetAccessLevel: SpaceAccessLevel.values.firstWhere(
          (a) => a.name == json['presetAccessLevel'],
          orElse: () => SpaceAccessLevel.member,
        ),
        isSeniorPairing: json['isSeniorPairing'] as bool? ?? false,
        createdByName: json['createdByName'] as String? ?? '',
        createdAtIso: json['createdAtIso'] as String? ?? '',
        expiresAtIso: json['expiresAtIso'] as String? ?? '',
        maxUses: (json['maxUses'] as num?)?.toInt() ?? 1,
        usedCount: (json['usedCount'] as num?)?.toInt() ?? 0,
        revoked: json['revoked'] as bool? ?? false,
      );
}

enum ClaimRequestStatus {
  pending,
  approved,
  rejected,
}

/// Pending request when a user joins via a group invite and requests to claim an existing shadow profile.
class ProfileClaimRequest {
  final String id;
  final String spaceInstanceId;
  final AppSpace spaceType;
  final String targetPersonId;
  final String targetPersonName;
  final String requesterName;
  final String requesterPhone;
  final String requesterAccountId;
  final String matchReason;
  final ClaimRequestStatus status;
  final String createdAtIso;

  const ProfileClaimRequest({
    required this.id,
    required this.spaceInstanceId,
    required this.spaceType,
    required this.targetPersonId,
    required this.targetPersonName,
    required this.requesterName,
    this.requesterPhone = '',
    required this.requesterAccountId,
    required this.matchReason,
    this.status = ClaimRequestStatus.pending,
    required this.createdAtIso,
  });

  ProfileClaimRequest copyWith({ClaimRequestStatus? status}) =>
      ProfileClaimRequest(
        id: id,
        spaceInstanceId: spaceInstanceId,
        spaceType: spaceType,
        targetPersonId: targetPersonId,
        targetPersonName: targetPersonName,
        requesterName: requesterName,
        requesterPhone: requesterPhone,
        requesterAccountId: requesterAccountId,
        matchReason: matchReason,
        status: status ?? this.status,
        createdAtIso: createdAtIso,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'spaceInstanceId': spaceInstanceId,
        'spaceType': spaceType.name,
        'targetPersonId': targetPersonId,
        'targetPersonName': targetPersonName,
        'requesterName': requesterName,
        'requesterPhone': requesterPhone,
        'requesterAccountId': requesterAccountId,
        'matchReason': matchReason,
        'status': status.name,
        'createdAtIso': createdAtIso,
      };

  factory ProfileClaimRequest.fromJson(Map<String, dynamic> json) =>
      ProfileClaimRequest(
        id: json['id'] as String,
        spaceInstanceId: json['spaceInstanceId'] as String? ?? 'clan_default',
        spaceType: AppSpace.values.firstWhere(
          (s) => s.name == json['spaceType'],
          orElse: () => AppSpace.clan,
        ),
        targetPersonId: json['targetPersonId'] as String,
        targetPersonName: json['targetPersonName'] as String? ?? '',
        requesterName: json['requesterName'] as String? ?? '',
        requesterPhone: json['requesterPhone'] as String? ?? '',
        requesterAccountId: json['requesterAccountId'] as String? ?? '',
        matchReason: json['matchReason'] as String? ?? '',
        status: ClaimRequestStatus.values.firstWhere(
          (s) => s.name == json['status'],
          orElse: () => ClaimRequestStatus.pending,
        ),
        createdAtIso: json['createdAtIso'] as String? ?? '',
      );
}

/// Supports 1-N Multi-Family and Multi-Clan instances under the 3-tier UI taxonomy.
class SpaceInstance {
  final String id;
  final AppSpace type;
  final SpaceSettings settings;

  const SpaceInstance({
    required this.id,
    required this.type,
    required this.settings,
  });

  SpaceInstance copyWith({SpaceSettings? settings}) => SpaceInstance(
        id: id,
        type: type,
        settings: settings ?? this.settings,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'settings': settings.toJson(),
      };

  factory SpaceInstance.fromJson(
    Map<String, dynamic> json,
    Map<AppSpace, SpaceSettings> fallbacks,
  ) {
    final type = AppSpace.values.firstWhere(
      (s) => s.name == json['type'],
      orElse: () => AppSpace.family,
    );
    return SpaceInstance(
      id: json['id'] as String,
      type: type,
      settings: SpaceSettings.fromJson(
        Map<String, dynamic>.from(json['settings'] as Map),
        fallbacks[type]!,
      ),
    );
  }
}

/// Result returned when redeeming an invite code or QR payload.
class InviteRedemptionResult {
  final bool success;
  final bool pendingApproval;
  final bool enteredSeniorMode;
  final String message;
  final String? linkedPersonId;
  final String? claimRequestId;

  const InviteRedemptionResult({
    required this.success,
    this.pendingApproval = false,
    this.enteredSeniorMode = false,
    required this.message,
    this.linkedPersonId,
    this.claimRequestId,
  });
}
