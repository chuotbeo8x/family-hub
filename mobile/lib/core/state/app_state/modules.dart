part of '../app_state.dart';

/// Bật tắt tính năng theo từng không gian, chia hai tầng nhóm.
extension FamilyHubModules on FamilyHubState {
  bool isModuleEnabled(OptionalModule module, [AppSpace? space]) {
    final target = space ?? _activeSpace;
    return moduleAvailableIn(module, target) &&
        spaceSettings(target).isModuleEnabled(module);
  }

  void toggleModule(OptionalModule module, bool enabled, [AppSpace? space]) {
    final target = space ?? _activeSpace;
    final current = spaceSettings(target);
    final nextMap = Map<OptionalModule, bool>.from(current.enabledModules)
      ..[module] = enabled;
    _spaceSettings[target] = current.copyWith(enabledModules: nextMap);
    _commit();
  }
}
