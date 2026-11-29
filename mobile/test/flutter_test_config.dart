import 'dart:async';

import 'package:family_hub/core/state/app_state.dart';

/// Tests check the small hand-written sample; demo_extras_test.dart turns
/// the large extra sample back on for itself.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  FamilyHubState.withDemoExtras = false;
  await testMain();
}
