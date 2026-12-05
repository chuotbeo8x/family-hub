import 'package:family_hub/core/cloud/firebase_bootstrap.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/main.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('init returns false in test environment and isReady stays false',
      () async {
    expect(await FirebaseBootstrap.init(), isFalse);
    expect(FirebaseBootstrap.isReady, isFalse);
  });

  testWidgets('app still builds Today screen without Firebase', (t) async {
    await FirebaseBootstrap.init();
    expect(FirebaseBootstrap.isReady, isFalse);
    await t.pumpWidget(FamilyHubApp(initialState: FamilyHubState.sample()));
    await t.pumpAndSettle();
    final vertical = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );
    await t.scrollUntilVisible(
      find.textContaining('Việc hôm nay'),
      250,
      scrollable: vertical.first,
    );
    expect(find.textContaining('Việc hôm nay'), findsWidgets);
  });
}
