import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';

void main() {
  test('each space lists only modules that fit it', () {
    List<OptionalModule> ids(AppSpace s) =>
        FamilyHubState.modulesFor(s).map((m) => m.id).toList();
    expect(ids(AppSpace.personal), isNot(contains(OptionalModule.scholarship)));
    expect(ids(AppSpace.personal), isNot(contains(OptionalModule.mealPlan)));
    expect(ids(AppSpace.clan), isNot(contains(OptionalModule.health)));
    expect(ids(AppSpace.clan), containsAll([OptionalModule.scholarship, OptionalModule.genealogyBook]));
    expect(ids(AppSpace.family), containsAll([OptionalModule.shopping, OptionalModule.appliances]));
    expect(ids(AppSpace.family), isNot(contains(OptionalModule.scholarship)));
    // Every module has a home and a settings entry.
    for (final m in OptionalModule.values) {
      expect(moduleSpaces[m], isNotEmpty);
      expect(FamilyHubState.optionalModulesMeta.any((x) => x.id == m), isTrue);
    }
  });

  test('a module switched on outside its space stays hidden', () {
    final s = FamilyHubState();
    s.toggleModule(OptionalModule.scholarship, true, AppSpace.personal);
    expect(s.isModuleEnabled(OptionalModule.scholarship, AppSpace.personal), isFalse);
    expect(s.isModuleEnabled(OptionalModule.shopping, AppSpace.family), isTrue);
    s.toggleModule(OptionalModule.shopping, false, AppSpace.family);
    expect(s.isModuleEnabled(OptionalModule.shopping, AppSpace.family), isFalse);
  });
}
