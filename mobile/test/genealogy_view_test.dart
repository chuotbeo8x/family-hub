import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/features/genealogy/presentation/genealogy_dual_view.dart';
import 'package:family_hub/features/genealogy/widgets/patrilineal_tree_widget.dart';
import 'package:family_hub/features/genealogy/widgets/ego_network_graph_widget.dart';

void main() {
  testWidgets('GenealogyDualView toggles between Patrilineal and Ego-Centric views',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: GenealogyDualView(),
        ),
      ),
    );

    // Initial state: PatrilinealTreeWidget is rendered
    expect(find.byType(PatrilinealTreeWidget), findsOneWidget);
    expect(find.byType(EgoNetworkGraphWidget), findsNothing);

    // Tap on 'Mạng Lưới 360°' segment
    await tester.tap(find.text('Mạng Lưới 360°'));
    await tester.pumpAndSettle();

    // Now EgoNetworkGraphWidget is rendered
    expect(find.byType(EgoNetworkGraphWidget), findsOneWidget);
    expect(find.byType(PatrilinealTreeWidget), findsNothing);
  });
}
