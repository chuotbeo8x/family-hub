// Golden (screenshot) tests for the design system gallery. They catch
// unintended visual changes to tokens and shared components.
//
// Update after an intended change:
//   flutter test test/design_gallery_golden_test.dart --update-goldens
// Goldens are generated on Linux; text renders with the test font, so
// compare layout, colours and spacing rather than letter shapes.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/features/dev/presentation/design_gallery_screen.dart';

Future<void> pumpGallery(WidgetTester tester, {required bool dark}) async {
  tester.view.physicalSize = const Size(390, 2400) * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.lightTheme,
    darkTheme: AppTheme.darkThemeFor(SeasonalThemeResolver.none),
    themeMode: dark ? ThemeMode.dark : ThemeMode.light,
    home: const Scaffold(body: DesignGalleryBody()),
  ));
  // The loading button spins forever, so wait a fixed time instead of
  // waiting for everything to settle.
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('design gallery — light', (tester) async {
    await pumpGallery(tester, dark: false);
    await expectLater(
      find.byType(DesignGalleryBody),
      matchesGoldenFile('goldens/design_gallery_light.png'),
    );
  });

  testWidgets('design gallery — dark', (tester) async {
    await pumpGallery(tester, dark: true);
    await expectLater(
      find.byType(DesignGalleryBody),
      matchesGoldenFile('goldens/design_gallery_dark.png'),
    );
  });

  testWidgets('design gallery has no overflow with large text',
      (tester) async {
    tester.view.physicalSize = const Size(390, 3200) * 2;
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: const Scaffold(body: DesignGalleryBody()),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
  });
}
