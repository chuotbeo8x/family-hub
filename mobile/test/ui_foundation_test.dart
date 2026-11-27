import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/utils/money_format.dart';
import 'package:family_hub/core/widgets/hub_components.dart';

void main() {
  group('Money format (one format for the whole app)', () {
    test('uses dots as thousand separators', () {
      expect(formatVndDigits(21030000), '21.030.000');
      expect(formatVndDigits(1500000), '1.500.000');
      expect(formatVndDigits(999), '999');
      expect(formatVndDigits(0), '0');
    });

    test('keeps the minus sign and rounds decimals', () {
      expect(formatVndDigits(-2970000), '-2.970.000');
      expect(formatVndDigits(1234.6), '1.235');
    });

    test('adds the currency sign with a space', () {
      expect(formatVnd(21030000), '21.030.000 đ');
      expect(formatVnd(-500), '-500 đ');
    });
  });

  group('Monogram initials', () {
    test('takes first letters of the first and last word', () {
      expect(personInitials('Nguyễn Hùng'), 'NH');
      expect(personInitials('Trần Thị Mai'), 'TM');
    });

    test('ignores text in brackets and words that are not names', () {
      expect(personInitials('Con Trai (Hùng)'), 'CT');
      expect(personInitials('Nguyễn Khắc Cường (Chi 1)'), 'NC');
      expect(personInitials('Bé Bắp 2'), 'BB');
    });

    test('handles one word and empty names', () {
      expect(personInitials('mai'), 'M');
      expect(personInitials('   '), '?');
      expect(personInitials('(Chi 1)'), '?');
    });
  });

  group('Text scale', () {
    test('multiplies the phone setting by the in-app setting', () {
      final scaler = combinedTextScaler(const TextScaler.linear(1.2), 1.12);
      expect(scaler.scale(10), closeTo(13.44, 0.001));
    });

    test('never goes above the maximum scale', () {
      final scaler = combinedTextScaler(const TextScaler.linear(2.0), 1.12);
      expect(scaler.scale(10), closeTo(10 * kMaxTextScale, 0.001));
    });
  });

  group('Spacing scale', () {
    test('all spacing tokens sit on the 4pt grid', () {
      for (final v in [
        HubSpacing.xxs,
        HubSpacing.xs,
        HubSpacing.sm,
        HubSpacing.md,
        HubSpacing.lg,
        HubSpacing.xl,
        HubSpacing.fabSafe,
      ]) {
        expect(v % 4, 0, reason: '$v is not a multiple of 4');
      }
    });

    testWidgets('page padding is 16 on phones and centres content on tablets',
        (tester) async {
      late EdgeInsets phone;
      late EdgeInsets tablet;
      await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(size: Size(390, 844)),
        child: Builder(builder: (c) {
          phone = hubPagePadding(c, hasFab: true);
          return const SizedBox();
        }),
      ));
      await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(size: Size(1024, 768)),
        child: Builder(builder: (c) {
          tablet = hubPagePadding(c);
          return const SizedBox();
        }),
      ));
      expect(phone.left, HubSpacing.md);
      expect(phone.bottom, HubSpacing.fabSafe);
      expect(tablet.left, (1024 - HubSpacing.maxContentWidth) / 2);
    });
  });

  group('Buttons stay readable', () {
    double contrast(Color a, Color b) {
      final la = a.computeLuminance();
      final lb = b.computeLuminance();
      final hi = la > lb ? la : lb;
      final lo = la > lb ? lb : la;
      return (hi + 0.05) / (lo + 0.05);
    }

    test('filled and tonal buttons reach 4.5:1 in the light theme', () {
      final scheme = AppTheme.lightTheme.colorScheme;
      expect(contrast(scheme.primary, scheme.onPrimary),
          greaterThanOrEqualTo(4.5));
      expect(contrast(scheme.secondaryContainer, scheme.onSecondaryContainer),
          greaterThanOrEqualTo(4.5));
      // The theme must not force one background onto every FilledButton,
      // which is what made tonal buttons dark-on-dark.
      final forced = AppTheme.lightTheme.filledButtonTheme.style?.backgroundColor;
      expect(forced, isNull);
    });

    test('every colour pair in every theme reaches 4.5:1', () {
      const seasons = {
        'none': SeasonalThemeResolver.none,
        'tet': SeasonalThemeResolver.tet,
        'newYear': SeasonalThemeResolver.newYear,
        'christmas': SeasonalThemeResolver.christmas,
        'valentine': SeasonalThemeResolver.valentine,
        'womensDay': SeasonalThemeResolver.womensDay,
        'midAutumn': SeasonalThemeResolver.midAutumn,
        'vuLan': SeasonalThemeResolver.vuLan,
        'ancestralHeritage': SeasonalThemeResolver.ancestralHeritage,
      };
      final themes = <String, ThemeData>{
        for (final MapEntry(key: id, value: season) in seasons.entries) ...{
          'light/$id': AppTheme.lightThemeFor(season),
          'dark/$id': AppTheme.darkThemeFor(season),
          'senior/$id': AppTheme.seniorThemeFor(season),
        },
      };
      final failures = <String>[];
      for (final MapEntry(key: name, value: theme) in themes.entries) {
        final s = theme.colorScheme;
        final pairs = <String, (Color, Color)>{
          'primary': (s.primary, s.onPrimary),
          'primaryContainer': (s.primaryContainer, s.onPrimaryContainer),
          'secondary': (s.secondary, s.onSecondary),
          'secondaryContainer': (s.secondaryContainer, s.onSecondaryContainer),
          'tertiary': (s.tertiary, s.onTertiary),
          'tertiaryContainer': (s.tertiaryContainer, s.onTertiaryContainer),
          'error': (s.error, s.onError),
          'surface': (s.surface, s.onSurface),
        };
        for (final MapEntry(key: pair, value: (bg, fg)) in pairs.entries) {
          final c = contrast(bg, fg);
          if (c < 4.5) failures.add('$name $pair ${c.toStringAsFixed(2)}:1');
        }
      }
      expect(failures, isEmpty);
    });
  });

  group('Readable white-text buttons', () {
    test('bright accents are darkened until white text reaches 4.5:1', () {
      for (final c in [
        AppTheme.primaryEmerald,
        AppTheme.accentTeal,
        AppTheme.accentSky,
        AppTheme.primaryAmber,
        AppTheme.accentViolet,
      ]) {
        final bg = AppTheme.readableOnWhiteText(c);
        final ratio = 1.05 / (bg.computeLuminance() + 0.05);
        expect(ratio, greaterThanOrEqualTo(4.5), reason: '$c');
      }
    });

    test('colours that already pass are left unchanged', () {
      expect(AppTheme.readableOnWhiteText(AppTheme.primaryEmeraldDark),
          AppTheme.primaryEmeraldDark);
    });
  });

  group('Named tokens', () {
    double ratio(Color a, Color b) {
      final la = a.computeLuminance();
      final lb = b.computeLuminance();
      return ((la > lb ? la : lb) + 0.05) / ((la > lb ? lb : la) + 0.05);
    }

    for (final dark in [false, true]) {
      testWidgets(
          'semantic colour pairs reach 4.5:1 (${dark ? 'dark' : 'light'})',
          (tester) async {
        late BuildContext ctx;
        await tester.pumpWidget(MaterialApp(
          theme: dark ? AppTheme.darkThemeFor(SeasonalThemeResolver.none)
              : AppTheme.lightTheme,
          home: Builder(builder: (c) {
            ctx = c;
            return const SizedBox();
          }),
        ));
        final page = Theme.of(ctx).scaffoldBackgroundColor;
        final roles = {
          'primary': HubColors.primary(ctx),
          'success': HubColors.success(ctx),
          'warning': HubColors.warning(ctx),
          'danger': HubColors.danger(ctx),
          'info': HubColors.info(ctx),
          'neutral': HubColors.neutral(ctx),
          'accent indigo': HubColors.accent(ctx, AppTheme.royalIndigo),
          'accent amber': HubColors.accent(ctx, AppTheme.primaryAmber),
        };
        roles.forEach((name, r) {
          expect(ratio(r.onTint, r.tint), greaterThanOrEqualTo(4.5),
              reason: '$name onTint/tint');
          expect(ratio(r.fg, page), greaterThanOrEqualTo(4.5),
              reason: '$name fg/page');
        });
      });
    }

    test('radius, font sizes and motion sit on their scales', () {
      for (final r in [HubRadius.xs, HubRadius.sm, HubRadius.md, HubRadius.lg]) {
        expect(r % 4, 0);
      }
      expect([
        HubFontSize.caption,
        HubFontSize.small,
        HubFontSize.body,
        HubFontSize.title,
        HubFontSize.heading,
        HubFontSize.display,
      ], [12, 14, 16, 18, 20, 24]);
      for (final d in [HubMotion.fast, HubMotion.normal, HubMotion.slow]) {
        expect(d.inMilliseconds, inInclusiveRange(150, 250));
      }
    });

    testWidgets('motion turns off when the phone asks to reduce motion',
        (tester) async {
      late Duration d;
      await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Builder(builder: (c) {
          d = HubMotion.of(c);
          return const SizedBox();
        }),
      ));
      expect(d, Duration.zero);
    });
  });

  group('font', () {
    test('every theme uses Google Sans Flex, including buttons', () {
      for (final theme in [
        AppTheme.lightTheme,
        AppTheme.darkThemeFor(SeasonalThemeResolver.none),
        AppTheme.seniorTheme,
      ]) {
        expect(theme.textTheme.bodyLarge!.fontFamily, AppTheme.fontFamily);
        expect(theme.textTheme.titleMedium!.fontFamily, AppTheme.fontFamily);
        expect(
          theme.filledButtonTheme.style!.textStyle!
              .resolve(<WidgetState>{})!
              .fontFamily,
          AppTheme.fontFamily,
        );
      }
    });
  });
}
