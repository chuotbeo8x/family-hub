import 'package:flutter/material.dart';
import '../l10n/app_locale.dart';
import 'identity_models.dart';
import '../utils/anniversary_custom.dart';

export '../utils/anniversary_custom.dart';

enum AppSpace {
  personal,
  family,
  clan,
}

/// Reads a stored space name (any case); unknown or missing → [fallback].
AppSpace parseAppSpace(dynamic raw, AppSpace fallback) {
  if (raw is String) {
    final lower = raw.toLowerCase();
    for (final s in AppSpace.values) {
      if (s.name == lower) return s;
    }
  }
  return fallback;
}

extension AppSpaceX on AppSpace {
  /// Space name in the default language, for stored data and code with no
  /// `context`. Screens use [labelIn] with `context.l10n`.
  String get shortLabel => labelIn();

  String labelIn([AppLocalizations? l10n]) {
    final t = l10n ?? appL10n;
    return switch (this) {
      AppSpace.personal => t.commonPersonal,
      AppSpace.family => t.commonFamily,
      AppSpace.clan => t.commonClan,
    };
  }

  IconData get icon {
    switch (this) {
      case AppSpace.personal:
        return Icons.person_rounded;
      case AppSpace.family:
        return Icons.home_rounded;
      case AppSpace.clan:
        return Icons.account_tree_rounded;
    }
  }

  Color get defaultColor {
    switch (this) {
      case AppSpace.personal:
        return const Color(0xFF059669);
      case AppSpace.family:
        return const Color(0xFF0284C7);
      case AppSpace.clan:
        return const Color(0xFFD97706);
    }
  }
}

enum OptionalModule {
  tasks,
  plans,
  heritage,
  vehicles,
  education,
  loans,
  health,
  notes,
  mealPlan,
  scholarship,
  genealogyBook,
  shopping,
  appliances,
}

/// Which modules belong in which space. A module outside its space is
/// neither listed in settings nor shown in the notebook (its data stays).
const moduleSpaces = <OptionalModule, Set<AppSpace>>{
  OptionalModule.tasks: {AppSpace.personal, AppSpace.family, AppSpace.clan},
  OptionalModule.plans: {AppSpace.personal, AppSpace.family, AppSpace.clan},
  OptionalModule.loans: {AppSpace.personal, AppSpace.family},
  OptionalModule.health: {AppSpace.personal, AppSpace.family},
  OptionalModule.vehicles: {AppSpace.personal, AppSpace.family},
  OptionalModule.notes: {AppSpace.personal, AppSpace.family},
  OptionalModule.mealPlan: {AppSpace.family},
  OptionalModule.shopping: {AppSpace.family},
  OptionalModule.education: {AppSpace.family},
  OptionalModule.appliances: {AppSpace.family},
  OptionalModule.heritage: {AppSpace.family, AppSpace.clan},
  OptionalModule.scholarship: {AppSpace.clan},
  OptionalModule.genealogyBook: {AppSpace.clan},
};

bool moduleAvailableIn(OptionalModule m, AppSpace space) =>
    moduleSpaces[m]?.contains(space) ?? false;

class ModuleMeta {
  final OptionalModule id;
  final String title;
  final String subtitle;
  final IconData icon;
  final String groupTitle;

  const ModuleMeta({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.groupTitle = 'Khác', // l10n-ignore: changes with app_state
  });
}

enum AppThemePreference {
  light,
  dark,
  system,
}

/// Tier 1: Application / Device-local Settings.
class AppSettings {
  final AppThemePreference themePreference;
  final double textScale; // 0.92 (compact), 1.0 (normal), 1.12 (large)
  final bool launchInSeniorMode;
  final AppSpace? defaultStartupSpace; // null = remember last used
  final bool notifyMedicine;
  final bool notifyAnniversary;
  final bool notifyBillsAndVehicles;
  final bool notifyCareCircle;
  final bool notifyMessages;
  final bool notifyTasks;
  final bool notifyInvitations;
  final bool notifyMemberJoined;
  final bool showDmPreviewOnLockScreen;
  final bool quietHoursEnabled;
  final String quietStart;
  final String quietEnd;
  final bool dailyDigestEnabled;
  final String dailyDigestTime;
  final bool biometricVaultEnabled;
  final String vaultPin;
  final bool vaultPinInitialized;

  /// Số lần nhập sai PIN ứng dụng liên tiếp (chỉ lưu trên máy này).
  final int pinFailedCount;

  /// Thời điểm hết khoá nhập PIN (ISO 8601), rỗng khi không khoá.
  final String pinLockedUntil;
  final int autoLockMinutes; // 0 = immediate, 1, 5
  final bool privacyModeEnabled;
  final bool showPrivacyButtonOnAppBar;
  final bool autoSeasonalTheme;
  final String seasonalThemeOverride; // 'auto' | SeasonalThemeId.name
  /// Device location for weather and distances: 'ask' (not asked yet),
  /// 'on', 'off'. Asked once on the Today screen (DEC-028).
  final String locationConsent;

  /// Đã qua màn xin quyền của luồng bắt đầu (L-006): Hôm nay không hỏi vị
  /// trí nữa. Thuộc về máy, giữ lại khi đăng xuất.
  final bool permissionPrimerSeen;

  /// SOS button in the top bar in normal mode (opt-in).
  final bool showSosButton;

  /// What the emergency card shows to whoever helps (private: opt-out).
  final bool cardShowMedical;
  final bool cardShowMedicines;
  final bool cardShowAddress;

  const AppSettings({
    this.themePreference = AppThemePreference.light,
    this.textScale = 1.0,
    this.launchInSeniorMode = false,
    this.defaultStartupSpace,
    this.notifyMedicine = true,
    this.notifyAnniversary = true,
    this.notifyBillsAndVehicles = true,
    this.notifyCareCircle = true,
    this.notifyMessages = true,
    this.notifyTasks = true,
    this.notifyInvitations = true,
    this.notifyMemberJoined = true,
    this.showDmPreviewOnLockScreen = false,
    this.quietHoursEnabled = true,
    this.quietStart = '22:00',
    this.quietEnd = '06:30',
    this.dailyDigestEnabled = true,
    this.dailyDigestTime = '07:30',
    this.biometricVaultEnabled = true,
    this.vaultPin = '',
    this.vaultPinInitialized = false,
    this.pinFailedCount = 0,
    this.pinLockedUntil = '',
    this.autoLockMinutes = 5,
    this.privacyModeEnabled = false,
    this.showPrivacyButtonOnAppBar = true,
    this.autoSeasonalTheme = true,
    this.seasonalThemeOverride = 'auto',
    this.locationConsent = 'ask',
    this.permissionPrimerSeen = false,
    this.showSosButton = false,
    this.cardShowMedical = true,
    this.cardShowMedicines = true,
    this.cardShowAddress = true,
  });

  const AppSettings.sample({
    this.themePreference = AppThemePreference.light,
    this.textScale = 1.0,
    this.launchInSeniorMode = false,
    this.defaultStartupSpace,
    this.notifyMedicine = true,
    this.notifyAnniversary = true,
    this.notifyBillsAndVehicles = true,
    this.notifyCareCircle = true,
    this.notifyMessages = true,
    this.notifyTasks = true,
    this.notifyInvitations = true,
    this.notifyMemberJoined = true,
    this.showDmPreviewOnLockScreen = false,
    this.quietHoursEnabled = true,
    this.quietStart = '22:00',
    this.quietEnd = '06:30',
    this.dailyDigestEnabled = true,
    this.dailyDigestTime = '07:30',
    this.biometricVaultEnabled = true,
    this.vaultPin = '1234',
    this.vaultPinInitialized = true,
    this.pinFailedCount = 0,
    this.pinLockedUntil = '',
    this.autoLockMinutes = 5,
    this.privacyModeEnabled = false,
    this.showPrivacyButtonOnAppBar = true,
    this.autoSeasonalTheme = true,
    this.seasonalThemeOverride = 'auto',
    this.locationConsent = 'ask',
    this.permissionPrimerSeen = false,
    this.showSosButton = false,
    this.cardShowMedical = true,
    this.cardShowMedicines = true,
    this.cardShowAddress = true,
  });

  ThemeMode get flutterThemeMode {
    switch (themePreference) {
      case AppThemePreference.light:
        return ThemeMode.light;
      case AppThemePreference.dark:
        return ThemeMode.dark;
      case AppThemePreference.system:
        return ThemeMode.system;
    }
  }

  AppSettings copyWith({
    AppThemePreference? themePreference,
    double? textScale,
    bool? launchInSeniorMode,
    AppSpace? defaultStartupSpace,
    bool clearStartupSpace = false,
    bool? notifyMedicine,
    bool? notifyAnniversary,
    bool? notifyBillsAndVehicles,
    bool? notifyCareCircle,
    bool? notifyMessages,
    bool? notifyTasks,
    bool? notifyInvitations,
    bool? notifyMemberJoined,
    bool? showDmPreviewOnLockScreen,
    bool? quietHoursEnabled,
    String? quietStart,
    String? quietEnd,
    bool? dailyDigestEnabled,
    String? dailyDigestTime,
    bool? biometricVaultEnabled,
    String? vaultPin,
    bool? vaultPinInitialized,
    int? pinFailedCount,
    String? pinLockedUntil,
    int? autoLockMinutes,
    bool? privacyModeEnabled,
    bool? showPrivacyButtonOnAppBar,
    bool? autoSeasonalTheme,
    String? seasonalThemeOverride,
    String? locationConsent,
    bool? permissionPrimerSeen,
    bool? showSosButton,
    bool? cardShowMedical,
    bool? cardShowMedicines,
    bool? cardShowAddress,
  }) {
    return AppSettings(
      themePreference: themePreference ?? this.themePreference,
      textScale: textScale ?? this.textScale,
      launchInSeniorMode: launchInSeniorMode ?? this.launchInSeniorMode,
      defaultStartupSpace: clearStartupSpace
          ? null
          : (defaultStartupSpace ?? this.defaultStartupSpace),
      notifyMedicine: notifyMedicine ?? this.notifyMedicine,
      notifyAnniversary: notifyAnniversary ?? this.notifyAnniversary,
      notifyBillsAndVehicles:
          notifyBillsAndVehicles ?? this.notifyBillsAndVehicles,
      notifyCareCircle: notifyCareCircle ?? this.notifyCareCircle,
      notifyMessages: notifyMessages ?? this.notifyMessages,
      notifyTasks: notifyTasks ?? this.notifyTasks,
      notifyInvitations: notifyInvitations ?? this.notifyInvitations,
      notifyMemberJoined: notifyMemberJoined ?? this.notifyMemberJoined,
      showDmPreviewOnLockScreen:
          showDmPreviewOnLockScreen ?? this.showDmPreviewOnLockScreen,
      quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
      quietStart: quietStart ?? this.quietStart,
      quietEnd: quietEnd ?? this.quietEnd,
      dailyDigestEnabled: dailyDigestEnabled ?? this.dailyDigestEnabled,
      dailyDigestTime: dailyDigestTime ?? this.dailyDigestTime,
      biometricVaultEnabled:
          biometricVaultEnabled ?? this.biometricVaultEnabled,
      vaultPin: vaultPin ?? this.vaultPin,
      vaultPinInitialized: vaultPinInitialized ?? this.vaultPinInitialized,
      pinFailedCount: pinFailedCount ?? this.pinFailedCount,
      pinLockedUntil: pinLockedUntil ?? this.pinLockedUntil,
      autoLockMinutes: autoLockMinutes ?? this.autoLockMinutes,
      privacyModeEnabled: privacyModeEnabled ?? this.privacyModeEnabled,
      showPrivacyButtonOnAppBar:
          showPrivacyButtonOnAppBar ?? this.showPrivacyButtonOnAppBar,
      autoSeasonalTheme: autoSeasonalTheme ?? this.autoSeasonalTheme,
      seasonalThemeOverride:
          seasonalThemeOverride ?? this.seasonalThemeOverride,
      locationConsent: locationConsent ?? this.locationConsent,
      permissionPrimerSeen: permissionPrimerSeen ?? this.permissionPrimerSeen,
      showSosButton: showSosButton ?? this.showSosButton,
      cardShowMedical: cardShowMedical ?? this.cardShowMedical,
      cardShowMedicines: cardShowMedicines ?? this.cardShowMedicines,
      cardShowAddress: cardShowAddress ?? this.cardShowAddress,
    );
  }

  Map<String, dynamic> toJson() => {
        'themePreference': themePreference.name,
        'textScale': textScale,
        'launchInSeniorMode': launchInSeniorMode,
        'defaultStartupSpace': defaultStartupSpace?.name,
        'notifyMedicine': notifyMedicine,
        'notifyAnniversary': notifyAnniversary,
        'notifyBillsAndVehicles': notifyBillsAndVehicles,
        'notifyCareCircle': notifyCareCircle,
        'notifyMessages': notifyMessages,
        'notifyTasks': notifyTasks,
        'notifyInvitations': notifyInvitations,
        'notifyMemberJoined': notifyMemberJoined,
        'showDmPreviewOnLockScreen': showDmPreviewOnLockScreen,
        'quietHoursEnabled': quietHoursEnabled,
        'quietStart': quietStart,
        'quietEnd': quietEnd,
        'dailyDigestEnabled': dailyDigestEnabled,
        'dailyDigestTime': dailyDigestTime,
        'biometricVaultEnabled': biometricVaultEnabled,
        'vaultPin': vaultPin,
        'vaultPinInitialized': vaultPinInitialized,
        'pinFailedCount': pinFailedCount,
        'pinLockedUntil': pinLockedUntil,
        'autoLockMinutes': autoLockMinutes,
        'privacyModeEnabled': privacyModeEnabled,
        'showPrivacyButtonOnAppBar': showPrivacyButtonOnAppBar,
        'autoSeasonalTheme': autoSeasonalTheme,
        'seasonalThemeOverride': seasonalThemeOverride,
        'locationConsent': locationConsent,
        'permissionPrimerSeen': permissionPrimerSeen,
        'showSosButton': showSosButton,
        'cardShowMedical': cardShowMedical,
        'cardShowMedicines': cardShowMedicines,
        'cardShowAddress': cardShowAddress,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final pin = json['vaultPin'] as String? ?? '';
    return AppSettings(
      themePreference: AppThemePreference.values.firstWhere(
        (e) => e.name == json['themePreference'],
        orElse: () => AppThemePreference.light,
      ),
      textScale: (json['textScale'] as num?)?.toDouble() ?? 1.0,
      launchInSeniorMode: json['launchInSeniorMode'] as bool? ?? false,
      defaultStartupSpace: json['defaultStartupSpace'] != null
          ? AppSpace.values.firstWhere(
              (s) => s.name == json['defaultStartupSpace'],
              orElse: () => AppSpace.family,
            )
          : null,
      notifyMedicine: json['notifyMedicine'] as bool? ?? true,
      notifyAnniversary: json['notifyAnniversary'] as bool? ?? true,
      notifyBillsAndVehicles: json['notifyBillsAndVehicles'] as bool? ?? true,
      notifyCareCircle: json['notifyCareCircle'] as bool? ?? true,
      notifyMessages: json['notifyMessages'] is bool
          ? json['notifyMessages'] as bool
          : true,
      notifyTasks:
          json['notifyTasks'] is bool ? json['notifyTasks'] as bool : true,
      notifyInvitations: json['notifyInvitations'] is bool
          ? json['notifyInvitations'] as bool
          : true,
      notifyMemberJoined: json['notifyMemberJoined'] is bool
          ? json['notifyMemberJoined'] as bool
          : true,
      showDmPreviewOnLockScreen: json['showDmPreviewOnLockScreen'] is bool
          ? json['showDmPreviewOnLockScreen'] as bool
          : false,
      quietHoursEnabled: json['quietHoursEnabled'] as bool? ?? true,
      quietStart: json['quietStart'] as String? ?? '22:00',
      quietEnd: json['quietEnd'] as String? ?? '06:30',
      dailyDigestEnabled: json['dailyDigestEnabled'] as bool? ?? true,
      dailyDigestTime: json['dailyDigestTime'] as String? ?? '07:30',
      biometricVaultEnabled: json['biometricVaultEnabled'] as bool? ?? true,
      vaultPin: pin,
      vaultPinInitialized:
          json['vaultPinInitialized'] as bool? ?? pin.isNotEmpty,
      pinFailedCount: (json['pinFailedCount'] as num?)?.toInt() ?? 0,
      pinLockedUntil: json['pinLockedUntil'] as String? ?? '',
      autoLockMinutes: (json['autoLockMinutes'] as num?)?.toInt() ?? 5,
      privacyModeEnabled: json['privacyModeEnabled'] as bool? ?? false,
      showPrivacyButtonOnAppBar:
          json['showPrivacyButtonOnAppBar'] as bool? ?? true,
      autoSeasonalTheme: json['autoSeasonalTheme'] as bool? ?? true,
      seasonalThemeOverride: json['seasonalThemeOverride'] as String? ?? 'auto',
      locationConsent: json['locationConsent'] as String? ?? 'ask',
      permissionPrimerSeen: json['permissionPrimerSeen'] == true,
      showSosButton: json['showSosButton'] as bool? ?? false,
      cardShowMedical: json['cardShowMedical'] as bool? ?? true,
      cardShowMedicines: json['cardShowMedicines'] as bool? ?? true,
      cardShowAddress: json['cardShowAddress'] as bool? ?? true,
    );
  }
}

/// One person called / texted by SOS, in order (DEC-029).
class SosContact {
  final String name;
  final String phone;
  const SosContact({required this.name, required this.phone});

  Map<String, dynamic> toJson() => {'name': name, 'phone': phone};
  factory SosContact.fromJson(Map<String, dynamic> j) => SosContact(
        name: j['name'] as String? ?? '',
        phone: j['phone'] as String? ?? '',
      );
}

/// Tier 2: Personal Profile, Privacy & Emergency Settings.
class UserProfileSettings {
  final String fullName;
  final String nickname;
  final PersonGender? gender;
  final String phone;
  final String email;
  final String birthDate;
  final String province;
  final String bloodType;
  final String medicalNotes;
  final String linkedGenealogyMemberId;
  final bool defaultExpenseShared;
  final bool sharePhoneWithClan;
  final bool shareBirthYearWithClan;
  final String emergencyContactName;
  final String emergencyContactPhone;
  final String breakGlassDelegateName;
  final int breakGlassWaitHours;

  /// SOS (DEC-029): up to 3 people, called in this order; the SOS text goes
  /// to all of them. Empty = fall back to the emergency contact above.
  final List<SosContact> sosContacts;

  /// Who the SOS countdown calls: 'family' (first person, default) or '115'.
  final String sosCallFirst;

  /// Home address shown in big type on the SOS screen to read to 115.
  final String homeAddress;
  final String? avatarPath;

  const UserProfileSettings({
    this.fullName = '',
    this.nickname = '',
    this.gender,
    this.phone = '',
    this.email = '',
    this.birthDate = '',
    this.province = '',
    this.bloodType = '',
    this.medicalNotes = '',
    this.linkedGenealogyMemberId = '',
    this.defaultExpenseShared = false,
    this.sharePhoneWithClan = true,
    this.shareBirthYearWithClan = true,
    this.emergencyContactName = '',
    this.emergencyContactPhone = '',
    this.breakGlassDelegateName = '',
    this.breakGlassWaitHours = 48,
    this.sosContacts = const [],
    this.sosCallFirst = 'family',
    this.homeAddress = '',
    this.avatarPath,
  });

  const UserProfileSettings.sample({
    this.fullName = 'Nguyễn Hùng', // l10n-ignore: sample data
    this.nickname = 'Anh Hùng', // l10n-ignore: sample data
    this.gender = PersonGender.male,
    this.phone = '0987.654.321',
    this.email = 'hung.nguyen@familyhub.vn',
    this.birthDate = '15/08/1988',
    this.province = 'Hà Nội', // l10n-ignore: sample data
    this.bloodType = 'O+',
    this.medicalNotes = 'Không có tiền sử dị ứng thuốc', // l10n-ignore: sample data
    this.linkedGenealogyMemberId = 'm5',
    this.defaultExpenseShared = false,
    this.sharePhoneWithClan = true,
    this.shareBirthYearWithClan = true,
    this.emergencyContactName = 'Trần Thị Mai (Vợ)', // l10n-ignore: sample data
    this.emergencyContactPhone = '0988.222.333',
    this.breakGlassDelegateName = 'Trần Thị Mai (Vợ)', // l10n-ignore: sample data
    this.breakGlassWaitHours = 48,
    this.sosContacts = const [],
    this.sosCallFirst = 'family',
    this.homeAddress = '',
    this.avatarPath,
  });

  UserProfileSettings copyWith({
    String? fullName,
    String? nickname,
    PersonGender? gender,
    bool clearGender = false,
    String? phone,
    String? email,
    String? birthDate,
    String? province,
    String? bloodType,
    String? medicalNotes,
    String? linkedGenealogyMemberId,
    bool? defaultExpenseShared,
    bool? sharePhoneWithClan,
    bool? shareBirthYearWithClan,
    String? emergencyContactName,
    String? emergencyContactPhone,
    String? breakGlassDelegateName,
    int? breakGlassWaitHours,
    List<SosContact>? sosContacts,
    String? sosCallFirst,
    String? homeAddress,
    String? avatarPath,
    bool clearAvatar = false,
  }) {
    return UserProfileSettings(
      fullName: fullName ?? this.fullName,
      nickname: nickname ?? this.nickname,
      gender: clearGender ? null : (gender ?? this.gender),
      phone: phone ?? this.phone,
      email: email ?? this.email,
      birthDate: birthDate ?? this.birthDate,
      province: province ?? this.province,
      bloodType: bloodType ?? this.bloodType,
      medicalNotes: medicalNotes ?? this.medicalNotes,
      linkedGenealogyMemberId:
          linkedGenealogyMemberId ?? this.linkedGenealogyMemberId,
      defaultExpenseShared: defaultExpenseShared ?? this.defaultExpenseShared,
      sharePhoneWithClan: sharePhoneWithClan ?? this.sharePhoneWithClan,
      shareBirthYearWithClan:
          shareBirthYearWithClan ?? this.shareBirthYearWithClan,
      emergencyContactName: emergencyContactName ?? this.emergencyContactName,
      emergencyContactPhone:
          emergencyContactPhone ?? this.emergencyContactPhone,
      breakGlassDelegateName:
          breakGlassDelegateName ?? this.breakGlassDelegateName,
      breakGlassWaitHours: breakGlassWaitHours ?? this.breakGlassWaitHours,
      sosContacts: sosContacts ?? this.sosContacts,
      sosCallFirst: sosCallFirst ?? this.sosCallFirst,
      homeAddress: homeAddress ?? this.homeAddress,
      avatarPath: clearAvatar ? null : (avatarPath ?? this.avatarPath),
    );
  }

  Map<String, dynamic> toJson() => {
        'fullName': fullName,
        'nickname': nickname,
        if (gender != null) 'gender': gender!.name,
        'phone': phone,
        'email': email,
        'birthDate': birthDate,
        'province': province,
        'bloodType': bloodType,
        'medicalNotes': medicalNotes,
        'linkedGenealogyMemberId': linkedGenealogyMemberId,
        'defaultExpenseShared': defaultExpenseShared,
        'sharePhoneWithClan': sharePhoneWithClan,
        'shareBirthYearWithClan': shareBirthYearWithClan,
        'emergencyContactName': emergencyContactName,
        'emergencyContactPhone': emergencyContactPhone,
        'breakGlassDelegateName': breakGlassDelegateName,
        'breakGlassWaitHours': breakGlassWaitHours,
        'sosContacts': sosContacts.map((c) => c.toJson()).toList(),
        'sosCallFirst': sosCallFirst,
        'homeAddress': homeAddress,
        if (avatarPath != null) 'avatarPath': avatarPath,
      };

  factory UserProfileSettings.fromJson(Map<String, dynamic> json) =>
      UserProfileSettings(
        fullName: json['fullName'] as String? ?? '',
        nickname: json['nickname'] as String? ?? '',
        gender: PersonGender.values
            .where((g) => g.name == json['gender'])
            .firstOrNull,
        phone: json['phone'] as String? ?? '',
        email: json['email'] as String? ?? '',
        birthDate: json['birthDate'] as String? ?? '',
        province: json['province'] as String? ?? '',
        bloodType: json['bloodType'] as String? ?? '',
        medicalNotes: json['medicalNotes'] as String? ?? '',
        linkedGenealogyMemberId:
            json['linkedGenealogyMemberId'] as String? ?? '',
        defaultExpenseShared: json['defaultExpenseShared'] as bool? ?? false,
        sharePhoneWithClan: json['sharePhoneWithClan'] as bool? ?? true,
        shareBirthYearWithClan: json['shareBirthYearWithClan'] as bool? ?? true,
        emergencyContactName: json['emergencyContactName'] as String? ?? '',
        emergencyContactPhone: json['emergencyContactPhone'] as String? ?? '',
        breakGlassDelegateName: json['breakGlassDelegateName'] as String? ?? '',
        breakGlassWaitHours:
            (json['breakGlassWaitHours'] as num?)?.toInt() ?? 48,
        sosContacts: (json['sosContacts'] as List?)
                ?.whereType<Map<String, dynamic>>()
                .map(SosContact.fromJson)
                .toList() ??
            const [],
        sosCallFirst: json['sosCallFirst'] as String? ?? 'family',
        homeAddress: json['homeAddress'] as String? ?? '',
        avatarPath: json['avatarPath'] as String?,
      );
}

/// Cấp quyền quản trị thành viên theo từng Không gian.
/// - Gia đình (3 cấp hiển thị): Quản trị (admin), Thành viên (member), Cần chăm sóc / Chỉ xem (viewer).
/// - Dòng họ (4 cấp): Quản trị viên số (admin), Biên tập viên chi (manager), Thành viên họ (member), Chỉ xem (viewer).
enum SpaceAccessLevel {
  admin,
  manager,
  member,
  viewer,
}

extension SpaceAccessLevelX on SpaceAccessLevel {
  /// App roles only (DEC-002). Traditional titles such as "Trưởng họ"
  /// live on the family-tree person (`ClanMember.traditionalTitle`).
  String labelFor(AppSpace space, [AppLocalizations? l10n]) {
    final t = l10n ?? appL10n;
    final clan = space == AppSpace.clan;
    return switch (this) {
      SpaceAccessLevel.admin => t.roleAdmin,
      SpaceAccessLevel.manager => clan ? t.roleClanManager : t.roleFamilyManager,
      SpaceAccessLevel.member => clan ? t.roleClanMember : t.roleMember,
      SpaceAccessLevel.viewer => clan ? t.roleViewer : t.roleFamilyViewer,
    };
  }

  String shortLabelFor(AppSpace space, [AppLocalizations? l10n]) {
    final t = l10n ?? appL10n;
    final clan = space == AppSpace.clan;
    return switch (this) {
      SpaceAccessLevel.admin => t.roleAdmin,
      SpaceAccessLevel.manager => clan ? t.roleClanManagerShort : t.roleFamilyManager,
      SpaceAccessLevel.member => t.roleMember,
      SpaceAccessLevel.viewer => clan ? t.roleViewer : t.roleFamilyViewerShort,
    };
  }

  Color get color {
    switch (this) {
      case SpaceAccessLevel.admin:
        return const Color(0xFFD97706);
      case SpaceAccessLevel.manager:
        return const Color(0xFF4F46E5);
      case SpaceAccessLevel.member:
        return const Color(0xFF059669);
      case SpaceAccessLevel.viewer:
        return const Color(0xFF64748B);
    }
  }

  IconData get icon {
    switch (this) {
      case SpaceAccessLevel.admin:
        return Icons.workspace_premium_rounded;
      case SpaceAccessLevel.manager:
        return Icons.admin_panel_settings_rounded;
      case SpaceAccessLevel.member:
        return Icons.person_rounded;
      case SpaceAccessLevel.viewer:
        return Icons.visibility_rounded;
    }
  }

  String descriptionFor(AppSpace space, [AppLocalizations? l10n]) {
    final t = l10n ?? appL10n;
    final clan = space == AppSpace.clan;
    return switch (this) {
      SpaceAccessLevel.admin => clan ? t.roleClanAdminDesc : t.roleFamilyAdminDesc,
      SpaceAccessLevel.manager => clan ? t.roleClanManagerDesc : t.roleFamilyManagerDesc,
      SpaceAccessLevel.member => clan ? t.roleClanMemberDesc : t.roleFamilyMemberDesc,
      SpaceAccessLevel.viewer => clan ? t.roleViewer : t.roleFamilyViewerDesc,
    };
  }

  static List<SpaceAccessLevel> optionsFor(AppSpace space) {
    if (space == AppSpace.clan) {
      return const [
        SpaceAccessLevel.admin,
        SpaceAccessLevel.manager,
        SpaceAccessLevel.member,
        SpaceAccessLevel.viewer,
      ];
    }
    return const [
      SpaceAccessLevel.admin,
      SpaceAccessLevel.member,
      SpaceAccessLevel.viewer,
    ];
  }
}

/// Bộ mối quan hệ chuẩn hóa (chọn 1 chạm + mục "Khác" khi cần gọi riêng).
class RelationPresets {
  static const List<String> family = [
    'Chồng', // l10n-ignore: saved value
    'Vợ', // l10n-ignore: saved value
    'Con trai',
    'Con gái', // l10n-ignore: saved value
    'Con dâu', // l10n-ignore: saved value
    'Con rể', // l10n-ignore: saved value
    'Bố', // l10n-ignore: saved value
    'Mẹ', // l10n-ignore: saved value
    'Ông nội', // l10n-ignore: saved value
    'Bà nội', // l10n-ignore: saved value
    'Ông ngoại', // l10n-ignore: saved value
    'Bà ngoại', // l10n-ignore: saved value
    'Anh trai',
    'Chị gái', // l10n-ignore: saved value
    'Em trai',
    'Em gái', // l10n-ignore: saved value
    'Cháu', // l10n-ignore: saved value
    'Khác', // l10n-ignore: saved value
  ];

  static const List<String> clan = [
    'Cụ Khởi Tổ', // l10n-ignore: saved value
    'Cụ Ông', // l10n-ignore: saved value
    'Cụ Bà', // l10n-ignore: saved value
    'Ông Nội', // l10n-ignore: saved value
    'Bà Nội', // l10n-ignore: saved value
    'Ông Ngoại', // l10n-ignore: saved value
    'Bà Ngoại', // l10n-ignore: saved value
    'Bác Cả', // l10n-ignore: saved value
    'Bác', // l10n-ignore: saved value
    'Chú', // l10n-ignore: saved value
    'Cô', // l10n-ignore: saved value
    'Bố', // l10n-ignore: saved value
    'Mẹ', // l10n-ignore: saved value
    'Anh họ', // l10n-ignore: saved value
    'Chị họ', // l10n-ignore: saved value
    'Em họ', // l10n-ignore: saved value
    'Con trưởng', // l10n-ignore: saved value
    'Con thứ', // l10n-ignore: saved value
    'Con trai',
    'Con gái', // l10n-ignore: saved value
    'Con dâu', // l10n-ignore: saved value
    'Con rể', // l10n-ignore: saved value
    'Cháu nội', // l10n-ignore: saved value
    'Cháu ngoại', // l10n-ignore: saved value
    'Khác', // l10n-ignore: saved value
  ];

  static List<String> forSpace(AppSpace space) =>
      space == AppSpace.clan ? clan : family;

  static String groupFor(String relation, [AppLocalizations? l10n]) {
    final t = l10n ?? appL10n;
    final lower = relation.toLowerCase();
    if (lower == 'khác') return t.relationGroupCustom; // l10n-ignore: saved value
    if (lower.contains('cụ') || // l10n-ignore: matched against saved text
        lower.contains('ông') || // l10n-ignore: matched against saved text
        lower.contains('bà') || // l10n-ignore: matched against saved text
        lower == 'bố' || // l10n-ignore: matched against saved text
        lower == 'mẹ') { // l10n-ignore: matched against saved text
      return t.relationGroupElders;
    }
    if (lower == 'chồng' || // l10n-ignore: matched against saved text
        lower == 'vợ' || // l10n-ignore: matched against saved text
        lower.contains('con') ||
        lower.contains('cháu')) { // l10n-ignore: matched against saved text
      return t.relationGroupSpouseKids;
    }
    return t.relationGroupSiblings;
  }
}

/// A clan duty: gives one area of rights on top of the access level.
/// Admins hold every duty; a duty nobody holds falls back to the admins.
enum ClanDuty { treasurer, scholarship, secretary, rites }

extension ClanDutyX on ClanDuty {
  String get label => labelIn();

  String labelIn([AppLocalizations? l10n]) {
    final t = l10n ?? appL10n;
    return switch (this) {
      ClanDuty.treasurer => t.clanDutyTreasurer,
      ClanDuty.scholarship => t.clanDutyScholarship,
      ClanDuty.secretary => t.clanDutySecretary,
      ClanDuty.rites => t.clanDutyRites,
    };
  }

  String get rights => rightsIn();

  String rightsIn([AppLocalizations? l10n]) {
    final t = l10n ?? appL10n;
    return switch (this) {
      ClanDuty.treasurer => t.clanDutyTreasurerRights,
      ClanDuty.scholarship => t.clanDutyScholarshipRights,
      ClanDuty.secretary => t.clanDutySecretaryRights,
      ClanDuty.rites => t.clanDutyRitesRights,
    };
  }

  IconData get icon => switch (this) {
        ClanDuty.treasurer => Icons.account_balance_wallet_outlined,
        ClanDuty.scholarship => Icons.emoji_events_outlined,
        ClanDuty.secretary => Icons.account_tree_outlined,
        ClanDuty.rites => Icons.auto_stories_outlined,
      };

  /// Older saves wrote duties in the free "Việc phụ trách" text.
  static List<String> fromRoleText(String role) {
    final t = role.toLowerCase();
    return [
      if (t.contains('quỹ')) ClanDuty.treasurer.name, // l10n-ignore: matched against saved text
      if (t.contains('khuyến học')) ClanDuty.scholarship.name, // l10n-ignore: matched against saved text
      if (t.contains('gia phả') || t.contains('thư ký')) // l10n-ignore: matched against saved text
        ClanDuty.secretary.name,
      if (t.contains('lễ nghi') || t.contains('văn khấn')) ClanDuty.rites.name, // l10n-ignore: matched against saved text
    ];
  }
}

class SpaceMember {
  final String id;
  final String? personId; // Links to unified PersonRecord & ClanMember ID
  final String name;
  final String relation;
  final String note;
  final String role;
  final SpaceAccessLevel accessLevel;
  final String phone;
  final String province;
  final String? birthDate;

  /// [ClanDuty] names (clan only).
  final List<String> duties;
  final String branchKey;
  final String? avatarPath;

  const SpaceMember({
    required this.id,
    this.personId,
    required this.name,
    required this.relation,
    this.note = '',
    required this.role,
    this.accessLevel = SpaceAccessLevel.member,
    this.phone = '',
    this.province = '',
    this.birthDate,
    this.duties = const [],
    this.branchKey = '',
    this.avatarPath,
  });

  bool hasDuty(ClanDuty d) => duties.contains(d.name);

  List<ClanDuty> get dutyList => [
        for (final d in ClanDuty.values)
          if (hasDuty(d)) d
      ];

  String get effectivePersonId =>
      (personId != null && personId!.isNotEmpty) ? personId! : id;

  String get relationSummary =>
      note.trim().isEmpty ? relation : '$relation • $note';

  SpaceMember copyWith({
    String? personId,
    String? name,
    String? relation,
    String? note,
    String? role,
    SpaceAccessLevel? accessLevel,
    String? phone,
    String? province,
    String? birthDate,
    bool clearBirthDate = false,
    List<String>? duties,
    String? branchKey,
    String? avatarPath,
    bool clearAvatar = false,
  }) {
    return SpaceMember(
      id: id,
      personId: personId ?? this.personId,
      name: name ?? this.name,
      relation: relation ?? this.relation,
      note: note ?? this.note,
      role: role ?? this.role,
      accessLevel: accessLevel ?? this.accessLevel,
      phone: phone ?? this.phone,
      province: province ?? this.province,
      birthDate: clearBirthDate ? null : (birthDate ?? this.birthDate),
      duties: duties ?? this.duties,
      branchKey: branchKey ?? this.branchKey,
      avatarPath: clearAvatar ? null : (avatarPath ?? this.avatarPath),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'personId': personId,
        'name': name,
        'relation': relation,
        'note': note,
        'role': role,
        'accessLevel': accessLevel.name,
        'phone': phone,
        'province': province,
        'birthDate': birthDate,
        'duties': duties,
        'branchKey': branchKey,
        if (avatarPath != null) 'avatarPath': avatarPath,
      };

  static SpaceAccessLevel _inferLevel(String? rawLevel, String roleText) {
    if (rawLevel != null) {
      for (final v in SpaceAccessLevel.values) {
        if (v.name == rawLevel) return v;
      }
    }
    final lower = roleText.toLowerCase();
    if (lower.contains('quản trị') || lower.contains('trưởng họ')) { // l10n-ignore: matched against saved text
      return SpaceAccessLevel.admin;
    }
    if (lower.contains('thủ quỹ') || // l10n-ignore: matched against saved text
        lower.contains('thư ký') || // l10n-ignore: matched against saved text
        lower.contains('quỹ chung')) { // l10n-ignore: matched against saved text
      return SpaceAccessLevel.manager;
    }
    if (lower.contains('tiêm chủng') || lower.contains('chỉ xem')) { // l10n-ignore: matched against saved text
      return SpaceAccessLevel.viewer;
    }
    return SpaceAccessLevel.member;
  }

  factory SpaceMember.fromJson(Map<String, dynamic> json) {
    final roleText = json['role'] as String? ?? 'Thành viên'; // l10n-ignore: saved default name
    return SpaceMember(
      id: json['id'] as String,
      personId: json['personId'] as String?,
      name: json['name'] as String,
      relation: json['relation'] as String? ?? '',
      note: json['note'] as String? ?? '',
      role: roleText,
      accessLevel: _inferLevel(json['accessLevel'] as String?, roleText),
      phone: json['phone'] as String? ?? '',
      province: json['province'] as String? ?? '',
      birthDate: json['birthDate'] as String?,
      duties: json['duties'] is List
          ? [for (final d in json['duties'] as List) d.toString()]
          : ClanDutyX.fromRoleText(roleText),
      branchKey: json['branchKey'] as String? ?? '',
      avatarPath: json['avatarPath'] as String?,
    );
  }
}

/// Tier 3: Per-Space Settings (independent configuration for Personal, Family, Clan).
class SpaceSettings {
  final AppSpace space;
  final String name;
  final String subtitle;
  final int accentColorValue;
  final Map<OptionalModule, bool> enabledModules;
  final double monthlyBudget;
  final int billingCutoffDay;
  final int careCycleDays;
  final String clanBranch;

  /// Which side of the family this clan is for the user (DEC-005):
  /// 'noi' | 'ngoai' | 'thongGia' | 'khac' | '' (not set).
  final String clanSide;
  final String clanHeadName;
  final String clanHometown;
  final String genealogyBookPreface;
  final int anniversaryRemindDaysBefore;

  /// Which giỗ of this clan to remind (DEC-005): 1 = direct line + the
  /// clan founder, 2 = my whole branch, 3 = the whole clan.
  final int anniversaryScope;

  /// Nếp giỗ của họ (DEC-036): [AnniversaryLeapRule] và [AnniversaryObserve]
  /// theo tên, lưu cùng chỗ với [anniversaryRemindDaysBefore].
  final String anniversaryLeapRule;
  final String anniversaryObserve;

  /// Hide divorced spouses on the clan tree (still listed in profiles).
  final bool hideFormerSpouses;
  final bool requireApprovalForGenealogy;
  final List<SpaceMember> members;

  const SpaceSettings({
    required this.space,
    required this.name,
    required this.subtitle,
    required this.accentColorValue,
    required this.enabledModules,
    this.monthlyBudget = 0,
    this.billingCutoffDay = 1,
    this.careCycleDays = 5,
    this.clanBranch = '',
    this.clanSide = '',
    this.clanHeadName = '',
    this.clanHometown = '',
    this.genealogyBookPreface = '',
    this.anniversaryRemindDaysBefore = 3,
    this.anniversaryScope = 1,
    this.anniversaryLeapRule = 'regular',
    this.anniversaryObserve = 'exact',
    this.hideFormerSpouses = false,
    this.requireApprovalForGenealogy = false,
    this.members = const [],
  });

  Color get accentColor => Color(accentColorValue);

  bool isModuleEnabled(OptionalModule module) =>
      enabledModules[module] ?? false;

  AnniversaryCustom get anniversaryCustom =>
      AnniversaryCustom.parse(anniversaryLeapRule, anniversaryObserve);

  SpaceSettings copyWith({
    String? name,
    String? subtitle,
    int? accentColorValue,
    Map<OptionalModule, bool>? enabledModules,
    double? monthlyBudget,
    int? billingCutoffDay,
    int? careCycleDays,
    String? clanBranch,
    String? clanSide,
    String? clanHeadName,
    String? clanHometown,
    String? genealogyBookPreface,
    int? anniversaryRemindDaysBefore,
    int? anniversaryScope,
    String? anniversaryLeapRule,
    String? anniversaryObserve,
    bool? hideFormerSpouses,
    bool? requireApprovalForGenealogy,
    List<SpaceMember>? members,
  }) {
    return SpaceSettings(
      space: space,
      name: name ?? this.name,
      subtitle: subtitle ?? this.subtitle,
      accentColorValue: accentColorValue ?? this.accentColorValue,
      enabledModules: enabledModules ?? Map.from(this.enabledModules),
      monthlyBudget: monthlyBudget ?? this.monthlyBudget,
      billingCutoffDay: billingCutoffDay ?? this.billingCutoffDay,
      careCycleDays: careCycleDays ?? this.careCycleDays,
      clanBranch: clanBranch ?? this.clanBranch,
      clanSide: clanSide ?? this.clanSide,
      clanHeadName: clanHeadName ?? this.clanHeadName,
      clanHometown: clanHometown ?? this.clanHometown,
      genealogyBookPreface: genealogyBookPreface ?? this.genealogyBookPreface,
      anniversaryRemindDaysBefore:
          anniversaryRemindDaysBefore ?? this.anniversaryRemindDaysBefore,
      anniversaryScope: anniversaryScope ?? this.anniversaryScope,
      anniversaryLeapRule: anniversaryLeapRule ?? this.anniversaryLeapRule,
      anniversaryObserve: anniversaryObserve ?? this.anniversaryObserve,
      hideFormerSpouses: hideFormerSpouses ?? this.hideFormerSpouses,
      requireApprovalForGenealogy:
          requireApprovalForGenealogy ?? this.requireApprovalForGenealogy,
      members: members ?? List.from(this.members),
    );
  }

  Map<String, dynamic> toJson() => {
        'space': space.name,
        'name': name,
        'subtitle': subtitle,
        'accentColorValue': accentColorValue,
        'enabledModules': {
          for (final entry in enabledModules.entries)
            entry.key.name: entry.value,
        },
        'monthlyBudget': monthlyBudget,
        'billingCutoffDay': billingCutoffDay,
        'careCycleDays': careCycleDays,
        'clanBranch': clanBranch,
        'clanSide': clanSide,
        'clanHeadName': clanHeadName,
        'clanHometown': clanHometown,
        'genealogyBookPreface': genealogyBookPreface,
        'anniversaryRemindDaysBefore': anniversaryRemindDaysBefore,
        'anniversaryScope': anniversaryScope,
        'anniversaryLeapRule': anniversaryLeapRule,
        'anniversaryObserve': anniversaryObserve,
        'hideFormerSpouses': hideFormerSpouses,
        'requireApprovalForGenealogy': requireApprovalForGenealogy,
        'members': members.map((m) => m.toJson()).toList(),
      };

  factory SpaceSettings.fromJson(
    Map<String, dynamic> json,
    SpaceSettings fallback,
  ) {
    final parsedModules =
        Map<OptionalModule, bool>.from(fallback.enabledModules);
    if (json['enabledModules'] is Map) {
      final raw = json['enabledModules'] as Map;
      for (final m in OptionalModule.values) {
        if (raw.containsKey(m.name)) {
          parsedModules[m] = raw[m.name] == true;
        }
      }
    }
    final parsedMembers = json['members'] is List
        ? (json['members'] as List)
            .map((e) =>
                SpaceMember.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList()
        : fallback.members;

    return SpaceSettings(
      space: fallback.space,
      name: json['name'] as String? ?? fallback.name,
      subtitle: json['subtitle'] as String? ?? fallback.subtitle,
      accentColorValue: (json['accentColorValue'] as num?)?.toInt() ??
          fallback.accentColorValue,
      enabledModules: parsedModules,
      monthlyBudget:
          (json['monthlyBudget'] as num?)?.toDouble() ?? fallback.monthlyBudget,
      billingCutoffDay: (json['billingCutoffDay'] as num?)?.toInt() ??
          fallback.billingCutoffDay,
      careCycleDays:
          (json['careCycleDays'] as num?)?.toInt() ?? fallback.careCycleDays,
      clanBranch: json['clanBranch'] as String? ?? fallback.clanBranch,
      clanSide: json['clanSide'] as String? ?? fallback.clanSide,
      clanHeadName: json['clanHeadName'] as String? ?? fallback.clanHeadName,
      clanHometown: json['clanHometown'] as String? ?? fallback.clanHometown,
      genealogyBookPreface: json['genealogyBookPreface'] as String? ??
          fallback.genealogyBookPreface,
      anniversaryRemindDaysBefore:
          (json['anniversaryRemindDaysBefore'] as num?)?.toInt() ??
              fallback.anniversaryRemindDaysBefore,
      anniversaryScope: (json['anniversaryScope'] as num?)?.toInt() ??
          fallback.anniversaryScope,
      anniversaryLeapRule: json['anniversaryLeapRule'] as String? ??
          fallback.anniversaryLeapRule,
      anniversaryObserve: json['anniversaryObserve'] as String? ??
          fallback.anniversaryObserve,
      hideFormerSpouses:
          json['hideFormerSpouses'] as bool? ?? fallback.hideFormerSpouses,
      requireApprovalForGenealogy:
          json['requireApprovalForGenealogy'] as bool? ??
              fallback.requireApprovalForGenealogy,
      members: parsedMembers,
    );
  }

  static Map<AppSpace, SpaceSettings> createDefaults() => {
        AppSpace.personal: const SpaceSettings(
          space: AppSpace.personal,
          name: 'Sổ Cá Nhân', // l10n-ignore: saved default name
          subtitle: 'Thu chi riêng, sức khoẻ, giấy tờ cá nhân', // l10n-ignore: saved default name
          accentColorValue: 0xFF059669,
          monthlyBudget: 0,
          billingCutoffDay: 1,
          careCycleDays: 5,
          enabledModules: {
            OptionalModule.tasks: true,
            OptionalModule.plans: true,
            OptionalModule.heritage: false,
            OptionalModule.vehicles: true,
            OptionalModule.education: false,
            OptionalModule.loans: true,
            OptionalModule.health: true,
            OptionalModule.notes: true,
            OptionalModule.mealPlan: false,
            OptionalModule.scholarship: false,
            OptionalModule.genealogyBook: false,
          },
          members: [],
        ),
        AppSpace.family: const SpaceSettings(
          space: AppSpace.family,
          name: 'Gia đình', // l10n-ignore: saved default name
          subtitle: 'Hỏi thăm người thân, quỹ chung, việc nhà & giấy tờ', // l10n-ignore: saved default name
          accentColorValue: 0xFF0284C7,
          monthlyBudget: 0,
          billingCutoffDay: 1,
          careCycleDays: 5,
          enabledModules: {
            OptionalModule.tasks: true,
            OptionalModule.plans: true,
            OptionalModule.heritage: true,
            OptionalModule.vehicles: true,
            OptionalModule.education: true,
            OptionalModule.loans: true,
            OptionalModule.health: true,
            OptionalModule.notes: true,
            OptionalModule.mealPlan: true,
            OptionalModule.scholarship: false,
            OptionalModule.genealogyBook: false,
            OptionalModule.shopping: true,
            OptionalModule.appliances: true,
          },
          members: [],
        ),
        AppSpace.clan: const SpaceSettings(
          space: AppSpace.clan,
          name: '',
          subtitle: 'Gia phả, Nếp nhà, lịch giỗ họ & Quỹ Khuyến Học', // l10n-ignore: saved default name
          accentColorValue: 0xFFD97706,
          monthlyBudget: 0,
          billingCutoffDay: 1,
          careCycleDays: 14,
          clanBranch: '',
          clanSide: '',
          clanHeadName: '',
          clanHometown: '',
          genealogyBookPreface: '',
          anniversaryRemindDaysBefore: 3,
          requireApprovalForGenealogy: false,
          enabledModules: {
            OptionalModule.tasks: true,
            OptionalModule.plans: true,
            OptionalModule.heritage: true,
            OptionalModule.vehicles: false,
            OptionalModule.education: false,
            OptionalModule.loans: false,
            OptionalModule.health: false,
            OptionalModule.notes: false,
            OptionalModule.mealPlan: false,
            OptionalModule.scholarship: true,
            OptionalModule.genealogyBook: true,
          },
          members: [],
        ),
      };

  static Map<AppSpace, SpaceSettings> createSampleDefaults() => {
        AppSpace.personal: const SpaceSettings(
          space: AppSpace.personal,
          name: 'Sổ Cá Nhân', // l10n-ignore: sample data
          subtitle: 'Thu chi riêng, sức khoẻ, giấy tờ cá nhân', // l10n-ignore: sample data
          accentColorValue: 0xFF059669,
          monthlyBudget: 8000000,
          billingCutoffDay: 1,
          careCycleDays: 5,
          enabledModules: {
            OptionalModule.tasks: true,
            OptionalModule.plans: true,
            OptionalModule.heritage: false,
            OptionalModule.vehicles: true,
            OptionalModule.education: false,
            OptionalModule.loans: true,
            OptionalModule.health: true,
            OptionalModule.notes: true,
            OptionalModule.mealPlan: false,
            OptionalModule.scholarship: false,
            OptionalModule.genealogyBook: false,
          },
          members: [],
        ),
        AppSpace.family: const SpaceSettings(
          space: AppSpace.family,
          name: 'Tổ Ấm Nhỏ (Hùng & Mai)', // l10n-ignore: sample data
          subtitle: 'Hỏi thăm người thân, quỹ chung, việc nhà & giấy tờ', // l10n-ignore: sample data
          accentColorValue: 0xFF0284C7,
          monthlyBudget: 25000000,
          billingCutoffDay: 1,
          careCycleDays: 5,
          enabledModules: {
            OptionalModule.tasks: true,
            OptionalModule.plans: true,
            OptionalModule.heritage: true,
            OptionalModule.vehicles: true,
            OptionalModule.education: true,
            OptionalModule.loans: true,
            OptionalModule.health: true,
            OptionalModule.notes: true,
            OptionalModule.mealPlan: true,
            OptionalModule.scholarship: false,
            OptionalModule.genealogyBook: false,
            OptionalModule.shopping: true,
            OptionalModule.appliances: true,
          },
          members: [
            SpaceMember(
              id: 'fm1',
              personId: 'm5',
              name: 'Nguyễn Hùng', // l10n-ignore: sample data
              relation: 'Chồng', // l10n-ignore: sample data
              note: 'Chủ hộ', // l10n-ignore: sample data
              role: 'Quản trị', // l10n-ignore: sample data
              accessLevel: SpaceAccessLevel.admin,
              phone: '0987.654.321',
              province: 'Hà Nội', // l10n-ignore: sample data
              birthDate: '15/08',
            ),
            SpaceMember(
              id: 'fm2',
              personId: 'm6',
              name: 'Trần Thị Mai', // l10n-ignore: sample data
              relation: 'Vợ', // l10n-ignore: sample data
              note: 'Quản trị Quỹ chung', // l10n-ignore: sample data
              role: 'Quản trị', // l10n-ignore: sample data
              accessLevel: SpaceAccessLevel.admin,
              phone: '0988.222.333',
              province: 'Hà Nội', // l10n-ignore: sample data
              birthDate: '20/05',
            ),
            SpaceMember(
              id: 'fm3',
              personId: 'm8',
              name: 'Nguyễn Minh An', // l10n-ignore: sample data
              relation: 'Con trai',
              note: 'Lớp 7', // l10n-ignore: sample data
              role: 'Thành viên', // l10n-ignore: sample data
              accessLevel: SpaceAccessLevel.member,
              phone: '',
              province: 'Hà Nội', // l10n-ignore: sample data
            ),
            SpaceMember(
              id: 'fm4',
              personId: 'p_bap',
              name: 'Bé Bắp', // l10n-ignore: sample data
              relation: 'Con trai',
              note: '18 tháng tuổi', // l10n-ignore: sample data
              role: 'Cần chăm sóc', // l10n-ignore: sample data
              accessLevel: SpaceAccessLevel.viewer,
              phone: '',
              province: 'Hà Nội', // l10n-ignore: sample data
            ),
            SpaceMember(
              id: 'fm5',
              personId: 'p_hoa',
              name: 'Bà Nguyễn Thị Hoa', // l10n-ignore: sample data
              relation: 'Mẹ', // l10n-ignore: sample data
              note: 'Quê Nam Sách', // l10n-ignore: sample data
              role: 'Cần chăm sóc', // l10n-ignore: sample data
              accessLevel: SpaceAccessLevel.viewer,
              phone: '0913.222.444',
              province: 'Hải Phòng', // l10n-ignore: sample data
              birthDate: '12/03',
            ),
          ],
        ),
        AppSpace.clan: const SpaceSettings(
          space: AppSpace.clan,
          name: 'Đại Tộc Nguyễn Văn', // l10n-ignore: sample data
          subtitle: 'Gia phả, Nếp nhà, lịch giỗ họ & Quỹ Khuyến Học', // l10n-ignore: sample data
          accentColorValue: 0xFFD97706,
          monthlyBudget: 30000000,
          billingCutoffDay: 1,
          careCycleDays: 14,
          clanBranch: 'Chi 2',
          clanSide: 'noi',
          clanHeadName: 'Bác Cả Nguyễn Khắc Cường', // l10n-ignore: sample data
          clanHometown: 'Xã Đông Sơn, Hà Nội', // l10n-ignore: sample data
          genealogyBookPreface:
              'Cây có cội, nước có nguồn. Cuốn gia phả ghi lại công đức tổ tiên để con cháu đời sau biết cội rễ và gắn kết yêu thương.', // l10n-ignore: sample data
          anniversaryRemindDaysBefore: 3,
          requireApprovalForGenealogy: false,
          enabledModules: {
            OptionalModule.tasks: true,
            OptionalModule.plans: true,
            OptionalModule.heritage: true,
            OptionalModule.vehicles: false,
            OptionalModule.education: false,
            OptionalModule.loans: false,
            OptionalModule.health: false,
            OptionalModule.notes: false,
            OptionalModule.mealPlan: false,
            OptionalModule.scholarship: true,
            OptionalModule.genealogyBook: true,
          },
          members: [
            SpaceMember(
              id: 'cm1',
              personId: 'm4',
              name: 'Nguyễn Khắc Cường', // l10n-ignore: sample data
              relation: 'Bác Cả', // l10n-ignore: sample data
              note: 'Chi 1',
              role: 'Quản trị', // l10n-ignore: sample data
              accessLevel: SpaceAccessLevel.admin,
              phone: '0912.345.678',
              province: 'Hải Phòng', // l10n-ignore: sample data
            ),
            SpaceMember(
              id: 'cm2',
              personId: 'p_tuan',
              name: 'Nguyễn Minh Tuấn', // l10n-ignore: sample data
              relation: 'Bố', // l10n-ignore: sample data
              note: 'Chi 2',
              role: 'Biên tập chi 2', // l10n-ignore: sample data
              accessLevel: SpaceAccessLevel.manager,
              duties: ['treasurer', 'scholarship'],
              phone: '0989.111.222',
              province: 'Hải Phòng', // l10n-ignore: sample data
            ),
            SpaceMember(
              id: 'cm3',
              personId: 'm5',
              name: 'Nguyễn Hùng', // l10n-ignore: sample data
              relation: 'Con trưởng', // l10n-ignore: sample data
              note: 'Chi 2',
              role: 'Quản trị', // l10n-ignore: sample data
              accessLevel: SpaceAccessLevel.admin,
              duties: ['secretary'],
              phone: '0987.654.321',
              province: 'Hà Nội', // l10n-ignore: sample data
            ),
            SpaceMember(
              id: 'cm4',
              personId: 'm8',
              name: 'Nguyễn Minh An', // l10n-ignore: sample data
              relation: 'Cháu', // l10n-ignore: sample data
              note: 'Chi 2',
              role: 'Thành viên', // l10n-ignore: sample data
              accessLevel: SpaceAccessLevel.member,
              phone: '',
              province: 'Hà Nội', // l10n-ignore: sample data
            ),
          ],
        ),
      };
}

/// Unified member representation for HubMemberPicker across Personal, Family, and Clan spaces.
class MemberCandidate {
  final String id;
  final String name;
  final String relation;
  final String phone;
  final String groupLabel;
  final SpaceAccessLevel? accessLevel;
  final bool isDeceased;

  const MemberCandidate({
    required this.id,
    required this.name,
    required this.relation,
    this.phone = '',
    required this.groupLabel,
    this.accessLevel,
    this.isDeceased = false,
  });
}

enum CalendarSourceType {
  anniversary,
  holiday,
  event,
  task,
  plan,
  finance,
  health,
  education,
  vehicle,
}

extension CalendarSourceTypeX on CalendarSourceType {
  String get label => labelIn();

  String labelIn([AppLocalizations? l10n]) {
    final t = l10n ?? appL10n;
    return switch (this) {
      CalendarSourceType.anniversary => t.calendarSourceAnniversary,
      CalendarSourceType.holiday => t.calendarSourceHoliday,
      CalendarSourceType.event => t.calendarSourceEvent,
      CalendarSourceType.task => t.calendarSourceTask,
      CalendarSourceType.plan => t.calendarSourcePlan,
      CalendarSourceType.finance => t.calendarSourceFinance,
      CalendarSourceType.health => t.calendarSourceHealth,
      CalendarSourceType.education => t.calendarSourceEducation,
      CalendarSourceType.vehicle => t.calendarSourceVehicle,
    };
  }

  IconData get icon {
    switch (this) {
      case CalendarSourceType.anniversary:
        return Icons.local_fire_department_rounded;
      case CalendarSourceType.holiday:
        return Icons.auto_awesome_rounded;
      case CalendarSourceType.event:
        return Icons.event_rounded;
      case CalendarSourceType.task:
        return Icons.task_alt_rounded;
      case CalendarSourceType.plan:
        return Icons.flag_rounded;
      case CalendarSourceType.finance:
        return Icons.receipt_long_rounded;
      case CalendarSourceType.health:
        return Icons.vaccines_rounded;
      case CalendarSourceType.education:
        return Icons.school_rounded;
      case CalendarSourceType.vehicle:
        return Icons.directions_car_rounded;
    }
  }

  Color get color {
    switch (this) {
      case CalendarSourceType.anniversary:
        return const Color(0xFFD97706);
      case CalendarSourceType.holiday:
        return const Color(0xFFDC2626);
      case CalendarSourceType.event:
        return const Color(0xFF4F46E5);
      case CalendarSourceType.task:
        return const Color(0xFF0D9488);
      case CalendarSourceType.plan:
        return const Color(0xFF9333EA);
      case CalendarSourceType.finance:
        return const Color(0xFF059669);
      case CalendarSourceType.health:
        return const Color(0xFFE11D48);
      case CalendarSourceType.education:
        return const Color(0xFF7C3AED);
      case CalendarSourceType.vehicle:
        return const Color(0xFF0284C7);
    }
  }
}

/// Aggregated calendar entry computed from domain models across all spaces.
class UnifiedCalendarItem {
  final String id;
  final String sourceId;
  final CalendarSourceType sourceType;
  final AppSpace space;
  final DateTime date;
  final String title;
  final String subtitle;
  final String? lunarLabel;
  final bool isCompleted;
  final double? amountVnd;
  final String? heritageKeyword;
  final bool isTombSweepingOccasion;
  final String? burialMemberId;

  /// 'noi' | 'ngoai' | 'thongGia' for a giỗ (DEC-005).
  final String? familySide;

  /// Holidays and solar terms: belong to no space, shown in every view,
  /// with no space label.
  final bool isCommon;

  const UnifiedCalendarItem({
    required this.id,
    required this.sourceId,
    required this.sourceType,
    required this.space,
    required this.date,
    required this.title,
    required this.subtitle,
    this.lunarLabel,
    this.isCompleted = false,
    this.amountVnd,
    this.heritageKeyword,
    this.isTombSweepingOccasion = false,
    this.burialMemberId,
    this.familySide,
    this.isCommon = false,
  });
}

/// Values of [SpaceSettings.clanSide] (DEC-005), in display order.
const clanSideKeys = <String>['noi', 'ngoai', 'thongGia', 'khac'];

/// Name of a [SpaceSettings.clanSide] value; empty for an unknown value.
String clanSideLabel(String? side, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (side) {
    'noi' => t.commonPaternalSide,
    'ngoai' => t.commonMaternalSide,
    'thongGia' => t.commonInLawFamily,
    'khac' => t.commonOther,
    _ => '',
  };
}

/// Values of [SpaceSettings.anniversaryScope] (DEC-005), in display order.
const anniversaryScopes = <int>[1, 2, 3];

/// Name of a [SpaceSettings.anniversaryScope] value.
String anniversaryScopeLabel(int scope, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (scope) {
    1 => t.settingsScopeDirectLine,
    2 => t.settingsScopeMyBranch,
    _ => t.settingsScopeWholeClan,
  };
}

/// Tên lựa chọn "người mất tháng nhuận giỗ vào" (DEC-036).
String anniversaryLeapRuleLabel(AnniversaryLeapRule rule,
    [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (rule) {
    AnniversaryLeapRule.regular => t.settingsAnnivLeapRegular,
    AnniversaryLeapRule.leap => t.settingsAnnivLeapLeap,
  };
}

/// Tên lựa chọn "nhà cúng giỗ vào" (DEC-036).
String anniversaryObserveLabel(AnniversaryObserve observe,
    [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (observe) {
    AnniversaryObserve.exact => t.settingsAnnivObserveExact,
    AnniversaryObserve.dayBefore => t.settingsAnnivObserveDayBefore,
    AnniversaryObserve.both => t.settingsAnnivObserveBoth,
  };
}
