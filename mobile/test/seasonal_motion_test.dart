// Seasonal hero animation: continuous motion (no jump every loop), 6–10 s
// crossing time, soft edges, still frame with reduce motion.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/theme/seasonal_theme.dart';

void main() {
  test('particles never jump between frames, including old loop points', () {
    const frame = 1 / 60;
    for (var i = 0; i < 14; i++) {
      for (final t in [0.0, 13.99, 14.0, 27.99, 28.0, 100.0]) {
        final a = ambientFallPhase(i, t);
        final b = ambientFallPhase(i, t + frame);
        var d = (b - a).abs();
        // Wrapping from the bottom back to the top is allowed (invisible: the
        // particle is fully faded at both ends).
        if (d > 0.5) {
          d = 1 - d;
          expect(ambientEdgeFade(a) + ambientEdgeFade(b), lessThan(0.05));
        }
        expect(d, lessThan(0.004), reason: 'particle $i at t=$t');
      }
    }
  });

  test('crossing the card takes 6–10 seconds', () {
    for (var i = 0; i < 20; i++) {
      final s = ambientCrossSeconds(i);
      expect(s, inInclusiveRange(6.0, 10.0));
    }
  });

  test('particles fade in and out at the edges', () {
    expect(ambientEdgeFade(0), 0);
    expect(ambientEdgeFade(0.05), closeTo(0.5, 1e-9));
    expect(ambientEdgeFade(0.5), 1);
    expect(ambientEdgeFade(1), 0);
  });

  testWidgets('reduce motion paints a still frame (no ticking)', (t) async {
    await t.pumpWidget(const MediaQuery(
      data: MediaQueryData(disableAnimations: true),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          width: 300,
          height: 200,
          child: SeasonalAmbientLayer(theme: SeasonalThemeResolver.valentine),
        ),
      ),
    ));
    expect(t.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('animates when allowed (frames keep coming)', (t) async {
    SeasonalAmbientLayer.debugAnimateInTests = true;
    addTearDown(() => SeasonalAmbientLayer.debugAnimateInTests = false);
    await t.pumpWidget(const Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox(
        width: 300,
        height: 200,
        child: SeasonalAmbientLayer(theme: SeasonalThemeResolver.valentine),
      ),
    ));
    await t.pump(const Duration(milliseconds: 16));
    expect(t.binding.hasScheduledFrame, isTrue);
    await t.pumpWidget(const SizedBox());
  });
}
