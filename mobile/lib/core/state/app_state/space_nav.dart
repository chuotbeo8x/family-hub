part of '../app_state.dart';

/// Chọn không gian đang xem và điều hướng giữa các tab.
extension FamilyHubSpaceNav on FamilyHubState {
  AppSpace get activeSpace => _activeSpace == AppSpace.clan && !_clanEnabled
      ? AppSpace.family
      : _activeSpace;
  bool get isSeniorMode => _isSeniorMode;
  int get currentTabIndex => _currentTabIndex;
  String get backendUrl => _backendUrl;

  String spaceTitleFor(AppSpace space) {
    final cfg = spaceSettings(space);
    if (space == AppSpace.personal && cfg.name == 'Sổ Cá Nhân') {
      return appL10n.spacePersonalTitleFor(_userProfile.fullName);
    }
    if (space == AppSpace.clan && cfg.clanBranch.isNotEmpty) {
      return '${cfg.name} (${cfg.clanBranch})';
    }
    return cfg.name;
  }

  String get spaceTitle => spaceTitleFor(activeSpace);

  String get spaceHubNavLabel {
    switch (activeSpace) {
      case AppSpace.personal:
        return appL10n.commonPersonal;
      case AppSpace.family:
        return appL10n.commonFamily;
      case AppSpace.clan:
        return appL10n.commonClan;
    }
  }

  void setSpace(AppSpace space) {
    if (space == AppSpace.clan && !_clanEnabled) return;
    _activeSpace = space;
    _commit();
  }

  void toggleSeniorMode([bool? value]) {
    _isSeniorMode = value ?? !_isSeniorMode;
    _commit();
  }
}
