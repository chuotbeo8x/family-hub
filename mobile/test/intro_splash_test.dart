import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/widgets/intro_splash.dart';
import 'package:family_hub/main.dart';

void main() {
  testWidgets('opening screen plays once, then gets out of the way', (t) async {
    await t.pumpWidget(FamilyHubApp(initialState: FamilyHubState.sample(), showIntro: true));
    expect(find.byType(IntroSplash), findsOneWidget);
    await t.pump(const Duration(milliseconds: 2300));
    await t.pump();
    expect(find.byType(IntroSplash), findsNothing);
  });

  testWidgets('no opening screen unless asked', (t) async {
    await t.pumpWidget(FamilyHubApp(initialState: FamilyHubState.sample()));
    expect(find.byType(IntroSplash), findsNothing);
  });
}
