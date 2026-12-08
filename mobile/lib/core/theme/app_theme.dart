import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'seasonal_theme.dart';
export 'seasonal_theme.dart';

/// Corner radius scale on the 4pt grid.
class HubRadius {
  HubRadius._();
  static const double xs = 8; // Compact calendar cells, mini badges
  static const double sm = 12; // Buttons, inputs, icon tiles, segmented controls
  static const double md = 16; // Standard SoftSurfaceCard
  static const double lg = 24; // Hero banners, dialogs, bottom sheets
  static const double pill = 100; // Chips, StatusPills, AppBar capsules

  static final BorderRadius xsAll = BorderRadius.circular(xs);
  static final BorderRadius smAll = BorderRadius.circular(sm);
  static final BorderRadius mdAll = BorderRadius.circular(md);
  static final BorderRadius lgAll = BorderRadius.circular(lg);
  static final BorderRadius pillAll = BorderRadius.circular(pill);
}

/// Spacing scale on a 4pt grid. Use only these values for padding and gaps so
/// related items sit close together and separate groups read as separate.
class HubSpacing {
  HubSpacing._();

  /// Title to its subtitle, icon to its label.
  static const double xxs = 4;

  /// Between lines inside a card, between chips.
  static const double xs = 8;

  /// Between cards in a list, between blocks inside a card.
  static const double sm = 12;

  /// Screen edge, card padding, sheet padding.
  static const double md = 16;

  /// Between sections of a screen.
  static const double lg = 24;

  /// Before the main button at the end of a form.
  static const double xl = 32;

  /// Bottom padding for lists covered by a floating action button.
  static const double fabSafe = 88;

  /// Content width cap on wide screens (tablet, web) for lists and forms.
  static const double maxContentWidth = 720;
}

/// Material 3 window-size breakpoints and adaptive layout constants.
class HubBreakpoints {
  HubBreakpoints._();

  static const double medium = 600.0;
  static const double expanded = 840.0;
  static const double large = 1200.0;

  static const double maxFormWidth = 560.0;
  static const double maxWideContentWidth = 1160.0;

  static const double compactRailWidth = 96.0;
  static const double expandedSidebarWidth = 220.0;
  static const double largeSidebarWidth = 240.0;
}

/// Font sizes of the type scale. Use these names instead of numbers so the
/// whole app changes from one place. New code should prefer [HubText].
class HubFontSize {
  HubFontSize._();
  static const double caption = 12; // Small meta lines, badges
  static const double small = 14; // Secondary text, buttons, labels
  static const double body = 16; // Reading text, list titles
  static const double title = 18; // Card and dialog titles
  static const double heading = 20; // Screen headings
  static const double display = 24; // Big numbers, hero headings
}

/// Named text styles taken from the theme's text scale, so screens never set
/// a size or weight themselves. Add `.copyWith(color: …)` only for colour.
class HubText {
  HubText._();

  static TextTheme _t(BuildContext c) => Theme.of(c).textTheme;

  /// 24 bold — big numbers, hero headings.
  static TextStyle display(BuildContext c) => _t(c).headlineMedium!;

  /// 20 bold — screen headings.
  static TextStyle heading(BuildContext c) => _t(c).titleLarge!;

  /// 16 bold — card titles, list titles.
  static TextStyle title(BuildContext c) => _t(c).titleMedium!;

  /// 14 bold — small titles, section labels.
  static TextStyle subtitle(BuildContext c) => _t(c).titleSmall!;

  /// 16 regular — reading text.
  static TextStyle body(BuildContext c) => _t(c).bodyLarge!;

  /// 14 regular — secondary text.
  static TextStyle bodySmall(BuildContext c) => _t(c).bodyMedium!;

  /// 14 semi-bold — buttons, chips.
  static TextStyle label(BuildContext c) => _t(c).labelLarge!;

  /// 12 — meta lines ("Gia đình · 08:00"), in the muted colour.
  static TextStyle caption(BuildContext c) =>
      _t(c).bodySmall!.copyWith(color: AppTheme.muted(c));
}

/// Durations and curve for motion: short, ease-out, only to explain what
/// changed. Use [HubMotion.of] so "reduce motion" turns animations off.
class HubMotion {
  HubMotion._();
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration normal = Duration(milliseconds: 200);
  static const Duration slow = Duration(milliseconds: 250);
  static const Curve curve = Curves.easeOutCubic;

  /// [d], or zero when the phone asks to reduce motion.
  static Duration of(BuildContext context, [Duration d = normal]) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : d;
}

/// Elevation levels: flat (no shadow), card (soft), raised (sheets, FAB).
class HubElevation {
  HubElevation._();
  static const List<BoxShadow> flat = [];
  static List<BoxShadow> get card => AppTheme.softShadow;
  static List<BoxShadow> get raised => [
        BoxShadow(
          color: const Color(0xFF0F172A).withValues(alpha: 0.12),
          blurRadius: 24,
          offset: const Offset(0, 8),
        ),
      ];

  /// Dark mode uses borders instead of shadows.
  static List<BoxShadow> cardOf(BuildContext context) =>
      AppTheme.isDark(context) ? flat : card;
}

/// The colours of one meaning (success, warning…): [fg] for icons and text on
/// the page background, [tint] for pale backgrounds, [onTint] for text on
/// [tint]. All pairs keep 4.5:1 in light and dark mode.
class HubColorRole {
  final Color fg;
  final Color tint;
  final Color onTint;
  const HubColorRole({required this.fg, required this.tint, required this.onTint});
}

/// Semantic colours. Pick by meaning, never by hue, so the palette can change
/// in one place: `HubColors.success(context).onTint`.
class HubColors {
  HubColors._();

  static HubColorRole primary(BuildContext c) => HubColorRole(
        fg: AppTheme.accentText(c, Theme.of(c).colorScheme.primary),
        tint: AppTheme.tintEmerald(c),
        onTint: AppTheme.onTintEmerald(c),
      );

  static HubColorRole success(BuildContext c) => HubColorRole(
        fg: AppTheme.accentText(c, AppTheme.primaryEmeraldDark),
        tint: AppTheme.tintEmerald(c),
        onTint: AppTheme.onTintEmerald(c),
      );

  static HubColorRole warning(BuildContext c) => HubColorRole(
        fg: AppTheme.accentText(c, AppTheme.primaryAmberDark),
        tint: AppTheme.tintAmber(c),
        onTint: AppTheme.onTintAmber(c),
      );

  static HubColorRole danger(BuildContext c) => HubColorRole(
        fg: AppTheme.accentText(c, AppTheme.loveRoseDark),
        tint: AppTheme.tintRose(c),
        onTint: AppTheme.onTintRose(c),
      );

  static HubColorRole info(BuildContext c) => HubColorRole(
        fg: AppTheme.accentText(c, const Color(0xFF0369A1)),
        tint: AppTheme.tintSky(c),
        onTint: AppTheme.onTintSky(c),
      );

  /// Neutral: page text on subtle backgrounds (chips, meta pills). The tint
  /// is one step darker than the page so it stays visible on it.
  static HubColorRole neutral(BuildContext c) => HubColorRole(
        fg: AppTheme.inkSecondaryOf(c),
        tint: AppTheme.surfaceSecondary(c),
        onTint: AppTheme.inkSecondaryOf(c),
      );

  /// Role for any accent (module colour): pale tint + readable text.
  static HubColorRole accent(BuildContext c, Color accent) => HubColorRole(
        fg: AppTheme.accentText(c, accent),
        tint: AppTheme.tintSurface(c, accent),
        onTint: AppTheme.onAccentTint(c, accent),
      );
}

/// Largest overall text scale (system setting × in-app setting). Above this
/// fixed-height cards start to clip, and text this large is already very big.
const double kMaxTextScale = 1.6;

/// Combines the phone's own text size setting with the in-app "Cỡ chữ"
/// setting, so people who enlarged text on their phone keep it in the app.
TextScaler combinedTextScaler(TextScaler system, double appScale) =>
    _CombinedTextScaler(system, appScale);

class _CombinedTextScaler extends TextScaler {
  final TextScaler system;
  final double appScale;

  const _CombinedTextScaler(this.system, this.appScale);

  @override
  double scale(double fontSize) => math.min(
        system.scale(fontSize) * appScale,
        fontSize * kMaxTextScale,
      );

  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => scale(14) / 14;

  @override
  bool operator ==(Object other) =>
      other is _CombinedTextScaler &&
      other.system == system &&
      other.appScale == appScale;

  @override
  int get hashCode => Object.hash(system, appScale);
}

/// High-Contrast Modern Material Design 3 Design System for Family Hub & Clan OS.
/// Cool crisp canvas (#F1F5F9) + Pure white elevated surfaces (#FFFFFF) + rich
/// multi-accent semantic palette (Emerald, Royal Indigo, Sky Blue, Rose, Heritage Gold),
/// with full Midnight Slate Dark Mode parity.
class AppTheme {
  /// App-wide typeface: Google Sans Flex (SIL OFL 1.1), bundled in
  /// assets/fonts/google_sans_flex with Latin + Vietnamese glyphs only.
  /// Change the font here and in pubspec.yaml.
  static const String fontFamily = 'GoogleSansFlex';

  static const Color primaryEmerald = Color(0xFF059669);

  /// Dải màu thương hiệu như màn mở app: hồng đậm, san hô, vàng; chéo từ
  /// trên trái xuống dưới phải. Dùng tô logo.
  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFE8365D), Color(0xFFFF6F61), Color(0xFFF5B700)],
  );
  static const Color primaryEmeraldDark = Color(0xFF047857);
  static const Color primaryDeepPine = Color(0xFF0F172A); // Deep Midnight Slate
  static const Color royalIndigo = Color(0xFF1E3A8A);
  static const Color accentIndigo = Color(0xFF4F46E5);
  static const Color accentSky = Color(0xFF0284C7);
  static const Color accentViolet = Color(0xFF7C3AED);
  static const Color accentTeal = Color(0xFF0D9488);
  // Darker teal for white button text (5.5:1); accentTeal alone is only 3.7:1.
  static const Color accentTealDark = Color(0xFF0F766E);
  static const Color primaryAmber = Color(0xFFD97706);
  static const Color primaryAmberDark = Color(0xFFB45309);
  static const Color loveRose = Color(0xFFE11D48);
  static const Color loveRoseDark = Color(0xFFBE123C);

  // Light neutral palette
  static const Color warmIvoryBg = Color(0xFFF1F5F9);
  static const Color surfaceCard = Color(0xFFFFFFFF);
  static const Color surfaceSubtle = Color(0xFFE2E8F0);
  static const Color borderNeutral = Color(0xFFCBD5E1);

  // Text inks: one step lighter than near-black so screens feel calmer.
  // Every ink keeps WCAG AA (4.5:1) on white, the canvas (#F1F5F9), the senior
  // canvas (#EEF2F6) and the subtle surface (#E2E8F0).
  static const Color inkPrimary = Color(0xFF1E293B); // titles & headings, 13.4:1 on canvas
  static const Color inkBody = Color(0xFF334155); // main reading text, 9.5:1 on canvas
  static const Color inkSecondary = Color(0xFF475569); // supporting text, 6.9:1 on canvas
  static const Color inkMuted = Color(0xFF586579); // captions & hints, 5.4:1 on canvas

  // Dark neutral palette
  static const Color darkCanvas = Color(0xFF0B1220);
  static const Color darkCard = Color(0xFF172033);
  static const Color darkSubtle = Color(0xFF1E293B);
  static const Color darkBorder = Color(0xFF334155);
  static const Color darkInkPrimary = Color(0xFFF8FAFC);
  static const Color darkInkSecondary = Color(0xFFCBD5E1);
  static const Color darkInkMuted = Color(0xFF94A3B8);

  // Backwards-compatible alias
  static const Color primaryGreen = primaryEmerald;

  static const ScrollPhysics scrollPhysics = AlwaysScrollableScrollPhysics(
    parent: BouncingScrollPhysics(),
  );

  static List<BoxShadow> get softShadow => [
        BoxShadow(
          color: const Color(0xFF0F172A).withValues(alpha: 0.06),
          blurRadius: 16,
          offset: const Offset(0, 5),
        ),
        BoxShadow(
          color: const Color(0xFF0F172A).withValues(alpha: 0.03),
          blurRadius: 3,
          offset: const Offset(0, 1),
        ),
      ];

  static List<BoxShadow> coloredShadow(Color color) => [
        BoxShadow(
          color: color.withValues(alpha: 0.26),
          blurRadius: 20,
          offset: const Offset(0, 8),
        ),
      ];

  // ==================== ADAPTIVE THEME HELPERS ====================
  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color canvasColor(BuildContext context) {
    final themeBg = Theme.of(context).scaffoldBackgroundColor;
    return themeBg;
  }

  static Color cardColor(BuildContext context) =>
      isDark(context) ? darkCard : surfaceCard;

  static Color subtleBg(BuildContext context) =>
      isDark(context) ? darkSubtle : warmIvoryBg;

  static Color surfaceSecondary(BuildContext context) =>
      isDark(context) ? const Color(0xFF243146) : surfaceSubtle;

  static Color border(BuildContext context) => isDark(context)
      ? darkBorder
      : const Color(0xFF0F172A).withValues(alpha: 0.08);

  static Color divider(BuildContext context) =>
      isDark(context) ? darkBorder : const Color(0xFFE2E8F0);

  static Color ink(BuildContext context) =>
      isDark(context) ? darkInkPrimary : inkPrimary;

  static Color inkSecondaryOf(BuildContext context) =>
      isDark(context) ? darkInkSecondary : inkSecondary;

  static Color muted(BuildContext context) =>
      isDark(context) ? darkInkMuted : inkMuted;

  /// Adaptive tinted card/banner surface that stays legible & refined in both Light and Dark mode.
  static Color tintSurface(BuildContext context, Color accent) =>
      isDark(context)
          ? Color.alphaBlend(accent.withValues(alpha: 0.16), darkCard)
          : Color.alphaBlend(accent.withValues(alpha: 0.09), Colors.white);

  static Color tintEmerald(BuildContext context) =>
      isDark(context) ? const Color(0xFF0F2924) : const Color(0xFFF0FDF8);

  static Color tintAmber(BuildContext context) =>
      isDark(context) ? const Color(0xFF2B2113) : const Color(0xFFFFFBEB);

  static Color tintRose(BuildContext context) =>
      isDark(context) ? const Color(0xFF2E141E) : const Color(0xFFFFF1F2);

  static Color tintIndigo(BuildContext context) =>
      isDark(context) ? const Color(0xFF1A1F38) : const Color(0xFFEEF2FF);

  static Color tintSky(BuildContext context) =>
      isDark(context) ? const Color(0xFF0F2438) : const Color(0xFFE0F2FE);

  static Color onTintEmerald(BuildContext context) =>
      isDark(context) ? const Color(0xFF6EE7B7) : primaryEmeraldDark;

  static Color onTintAmber(BuildContext context) =>
      isDark(context) ? const Color(0xFFFCD34D) : primaryAmberDark;

  static Color onTintRose(BuildContext context) =>
      isDark(context) ? const Color(0xFFFDA4AF) : loveRoseDark;

  static Color onTintIndigo(BuildContext context) =>
      isDark(context) ? const Color(0xFFA5B4FC) : accentIndigo;

  static Color onTintSky(BuildContext context) =>
      isDark(context) ? const Color(0xFF7DD3FC) : const Color(0xFF0369A1);

  /// Text colour on a pale tint of the same accent (pill, tonal button).
  /// The raw accent on its own tint is often under 3:1 (e.g. amber), so it
  /// is darkened in light mode and lifted in dark mode.
  static Color onAccentTint(BuildContext context, Color accent) =>
      isDark(context)
          ? accentText(context, accent)
          : Color.lerp(accent, Colors.black, 0.4)!;

  /// Background for a button with white text. Bright accents such as
  /// primaryEmerald (3.8:1 with white) are darkened step by step until white
  /// text reaches 4.5:1, so callers can pass any module colour safely.
  // Selection rule for chips and segmented buttons: unselected = thin light
  // border on the card colour; selected = light tint + coloured text, no
  // border. One look for every "selected" state (heavy outlines read as noise).
  static Color _selectedTint(Color accent, {required bool dark}) =>
      Color.alphaBlend(accent.withValues(alpha: dark ? 0.24 : 0.14),
          dark ? darkCard : surfaceCard);

  static Color _selectedText(Color accent, {required bool dark}) => dark
      ? Color.lerp(accent, Colors.white, 0.35)!
      : darkenToRead(accent, _selectedTint(accent, dark: false));

  static ChipThemeData _selectionChips(Color accent, {required bool dark}) {
    final border = dark ? darkBorder : const Color(0xFFE2E8F0);
    final text = _selectedText(accent, dark: dark);
    final idle = dark ? darkInkMuted : inkSecondary;
    return ChipThemeData(
      backgroundColor: dark ? darkCard : surfaceCard,
      selectedColor: _selectedTint(accent, dark: dark),
      showCheckmark: false,
      side: WidgetStateBorderSide.resolveWith((states) =>
          states.contains(WidgetState.selected)
              ? BorderSide.none
              : BorderSide(color: border)),
      shape: const StadiumBorder(),
      labelStyle: TextStyle(
        fontFamily: fontFamily,
        fontWeight: FontWeight.w600,
        color: WidgetStateColor.resolveWith((states) =>
            states.contains(WidgetState.selected) ? text : idle),
      ),
      iconTheme: IconThemeData(color: text, size: 16),
    );
  }

  static SegmentedButtonThemeData _selectionSegments(Color accent,
      {required bool dark}) {
    final border = dark ? darkBorder : const Color(0xFFE2E8F0);
    final text = _selectedText(accent, dark: dark);
    return SegmentedButtonThemeData(
      style: ButtonStyle(
        side: WidgetStatePropertyAll(BorderSide(color: border)),
        backgroundColor: WidgetStateColor.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? _selectedTint(accent, dark: dark)
                : Colors.transparent),
        foregroundColor: WidgetStateColor.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? text
                : (dark ? darkInkMuted : inkSecondary)),
      ),
    );
  }

  static double _contrastOf(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
  }

  /// White or near-black, whichever reads better on [background]. Used for
  /// the theme's "on" colours so seasonal colours never give dark-on-dark.
  static Color bestTextOn(Color background) {
    const ink = Color(0xFF0F172A);
    return _contrastOf(background, Colors.white) >=
            _contrastOf(background, ink)
        ? Colors.white
        : ink;
  }

  /// [color] darkened until it reaches 4.5:1 on the light [background].
  static Color darkenToRead(Color color, Color background) {
    var c = color;
    for (var t = 0.1; _contrastOf(c, background) < 4.5 && t <= 1.0; t += 0.1) {
      c = Color.lerp(color, Colors.black, t)!;
    }
    return c;
  }

  static Color readableOnWhiteText(Color background) {
    double contrastWithWhite(Color c) => 1.05 / (c.computeLuminance() + 0.05);
    var color = background;
    for (var i = 0; i < 10 && contrastWithWhite(color) < 4.5; i++) {
      color = Color.lerp(color, Colors.black, 0.12)!;
    }
    return color;
  }

  /// Use when an accent colour is used for TEXT or a thin icon. Deep accents
  /// (royalIndigo, primaryEmeraldDark…) read well on white but drop to
  /// 1.6–3.4:1 on dark cards, so in dark mode they are lifted toward white.
  /// Bright accents (amber, sky, teal) are only ~3:1 on the light page, so in
  /// light mode they are darkened until they reach 4.5:1 on the page.
  static Color accentText(BuildContext context, Color accent) {
    if (isDark(context)) return Color.lerp(accent, Colors.white, 0.55)!;
    final page = Theme.of(context).scaffoldBackgroundColor.computeLuminance();
    double contrast(Color c) {
      final l = c.computeLuminance();
      return (page + 0.05) / (l + 0.05);
    }

    var color = accent;
    for (var i = 0; i < 10 && contrast(color) < 4.5; i++) {
      color = Color.lerp(color, Colors.black, 0.12)!;
    }
    return color;
  }

  /// Dynamic Android status bar & navigation bar overlay matching Light/Dark/Senior mode.
  static SystemUiOverlayStyle systemOverlayStyle(BuildContext context) {
    final dark = isDark(context);
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      statusBarBrightness: dark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: cardColor(context),
      systemNavigationBarIconBrightness:
          dark ? Brightness.light : Brightness.dark,
    );
  }

  static const PageTransitionsTheme _smoothTransitions = PageTransitionsTheme(
    builders: {
      TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
      TargetPlatform.iOS: FadeUpwardsPageTransitionsBuilder(),
      TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
      TargetPlatform.macOS: FadeUpwardsPageTransitionsBuilder(),
      TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
    },
  );

  static ThemeData get lightTheme => lightThemeFor(SeasonalThemeResolver.none);

  static ThemeData lightThemeFor(HubSeasonalTheme season) {
    final primary = season.isActive ? season.primaryLight : primaryEmerald;
    final secondary = season.isActive ? season.secondaryAccent : accentIndigo;
    final canvas = season.isActive ? season.lightCanvasTint : warmIvoryBg;
    final colorScheme = ColorScheme.fromSeed(
      seedColor: primary,
      // White text on primaryEmerald is only 3.8:1, so the scheme's primary
      // (used by FilledButton) is the darker emerald (5.5:1). Seasonal
      // primaries are already dark. Setting it here instead of forcing a
      // FilledButton background keeps FilledButton.tonal readable.
      primary: season.isActive ? primary : primaryEmeraldDark,
      onPrimary: bestTextOn(season.isActive ? primary : primaryEmeraldDark),
      secondary: secondary,
      onSecondary: bestTextOn(secondary),
      tertiary: loveRose,
      surface: surfaceCard,
      brightness: Brightness.light,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      chipTheme: _selectionChips(colorScheme.primary, dark: false),
      segmentedButtonTheme: _selectionSegments(colorScheme.primary, dark: false),
      colorScheme: colorScheme,
      scaffoldBackgroundColor: canvas,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      dividerColor: const Color(0xFFE2E8F0),
      pageTransitionsTheme: _smoothTransitions,
      extensions: <ThemeExtension<dynamic>>[season],
      // Type scale: 12 · 14 · 16 (body, minimum for reading text) · 20 · 24.
      // Screens should use these styles instead of their own fontSize.
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          fontFamily: fontFamily,
          fontSize: 24,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
          color: inkPrimary,
        ),
        titleLarge: TextStyle(
          fontFamily: fontFamily,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: inkPrimary,
        ),
        titleMedium: TextStyle(
          fontFamily: fontFamily,
          fontSize: 16,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          color: inkPrimary,
        ),
        titleSmall: TextStyle(
          fontFamily: fontFamily,
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: inkPrimary,
        ),
        bodyLarge: TextStyle(
          fontFamily: fontFamily,
          fontSize: 16,
          color: inkBody,
          height: 1.5,
        ),
        bodyMedium: TextStyle(
          fontFamily: fontFamily,
          fontSize: 14,
          color: inkSecondary,
          height: 1.45,
        ),
        bodySmall: TextStyle(
          fontFamily: fontFamily,
          fontSize: 12,
          color: inkMuted,
          height: 1.4,
        ),
        labelLarge: TextStyle(
          fontFamily: fontFamily,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        labelMedium: TextStyle(
          fontFamily: fontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        labelSmall: TextStyle(
          fontFamily: fontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: canvas,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: const TextStyle(
          fontFamily: fontFamily,
          color: inkPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: surfaceCard,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(HubRadius.md),
        ),
      ),
      // One colour for every floating "add" button (it is the screen's main
      // action); module colours stay on icons and accents only.
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colorScheme.primary,
        foregroundColor: colorScheme.onPrimary,
        extendedTextStyle: const TextStyle(
          fontFamily: fontFamily,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(HubRadius.sm),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          side: const BorderSide(color: borderNeutral, width: 1.2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(HubRadius.sm),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        // Label always sits at the top edge of the field, so it is never
        // replaced by the hint text and stays visible while typing.
        floatingLabelBehavior: FloatingLabelBehavior.always,
        filled: true,
        fillColor: warmIvoryBg,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(HubRadius.sm),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(HubRadius.sm),
          borderSide: BorderSide(color: primary, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surfaceCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(HubRadius.lg),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surfaceCard,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(HubRadius.lg)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: inkPrimary,
        contentTextStyle: const TextStyle(
          fontFamily: fontFamily,
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        actionTextColor: const Color(0xFF6EE7B7),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(HubRadius.sm),
        ),
      ),
    );
  }

  /// Crisp high-contrast Senior Mode Theme: clean pearl-slate canvas + stark white cards + deep ink.
  static ThemeData get seniorTheme => seniorThemeFor(SeasonalThemeResolver.none);

  static ThemeData seniorThemeFor(HubSeasonalTheme season) {
    final primary = season.isActive ? season.primaryLight : primaryEmeraldDark;
    final primaryContainer =
        Color.alphaBlend(primary.withValues(alpha: 0.10), Colors.white);
    return ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      chipTheme: _selectionChips(primary, dark: false),
      segmentedButtonTheme: _selectionSegments(primary, dark: false),
      // Every colour role needs its "on" colour set explicitly: ColorScheme.light
      // otherwise reuses the strong colour as the container and black as the
      // text, which made tonal buttons black-on-indigo.
      colorScheme: ColorScheme.light(
        primary: primary,
        onPrimary: bestTextOn(primary),
        primaryContainer: primaryContainer,
        onPrimaryContainer: darkenToRead(primary, primaryContainer),
        secondary: royalIndigo,
        onSecondary: Colors.white,
        secondaryContainer: const Color(0xFFE0E7FF),
        onSecondaryContainer: royalIndigo,
        tertiary: const Color(0xFFDC2626),
        onTertiary: Colors.white,
        tertiaryContainer: const Color(0xFFFEE2E2),
        onTertiaryContainer: const Color(0xFF991B1B),
        surface: Colors.white,
        onSurface: inkPrimary,
      ),
      scaffoldBackgroundColor: const Color(0xFFEEF2F6),
      materialTapTargetSize: MaterialTapTargetSize.padded,
      pageTransitionsTheme: _smoothTransitions,
      extensions: <ThemeExtension<dynamic>>[season],
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          fontFamily: fontFamily,
          fontSize: 26,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
          color: inkPrimary,
        ),
        titleLarge: TextStyle(
          fontFamily: fontFamily,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: inkPrimary,
        ),
        titleMedium: TextStyle(
          fontFamily: fontFamily,
          fontSize: 19,
          fontWeight: FontWeight.w700,
          color: inkPrimary,
        ),
        bodyLarge: TextStyle(
          fontFamily: fontFamily,
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: inkPrimary,
          height: 1.5,
        ),
        bodyMedium: TextStyle(
          fontFamily: fontFamily,
          fontSize: 16.5,
          fontWeight: FontWeight.w500,
          color: inkBody,
          height: 1.5,
        ),
        labelLarge: TextStyle(
          fontFamily: fontFamily,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFFEEF2F6),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: inkPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(HubRadius.md),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(54, 54),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(HubRadius.sm),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(54, 54),
          side: const BorderSide(color: borderNeutral, width: 1.4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(HubRadius.sm),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        // Label always sits at the top edge of the field, so it is never
        // replaced by the hint text and stays visible while typing.
        floatingLabelBehavior: FloatingLabelBehavior.always,
        filled: true,
        fillColor: const Color(0xFFEEF2F6),
        labelStyle: const TextStyle(
          fontFamily: fontFamily,
          color: inkBody,
          fontWeight: FontWeight.w600,
        ),
        floatingLabelStyle: const TextStyle(
          fontFamily: fontFamily,
          fontSize: 12,
          color: inkPrimary,
          fontWeight: FontWeight.w600,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(HubRadius.sm),
          borderSide: const BorderSide(color: borderNeutral, width: 1.2),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(HubRadius.sm),
          borderSide: const BorderSide(color: borderNeutral, width: 1.2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(HubRadius.sm),
          borderSide: BorderSide(color: primary, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: inkPrimary,
        contentTextStyle: const TextStyle(
          fontFamily: fontFamily,
          color: Colors.white,
          fontSize: 15.5,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(HubRadius.sm),
        ),
      ),
    );
  }

  /// High-Contrast Midnight Slate Dark Theme matching lightTheme typography structure.
  static ThemeData get darkTheme => darkThemeFor(SeasonalThemeResolver.none);

  static ThemeData darkThemeFor(HubSeasonalTheme season) {
    final primary =
        season.isActive ? season.primaryDark : const Color(0xFF10B981);
    final secondary =
        season.isActive ? season.secondaryAccent : const Color(0xFF818CF8);
    final canvas = season.isActive ? season.darkCanvasTint : darkCanvas;
    final colorScheme = ColorScheme.fromSeed(
      seedColor: primary,
      primary: primary,
      onPrimary: bestTextOn(primary),
      secondary: secondary,
      onSecondary: bestTextOn(secondary),
      tertiary: const Color(0xFFFB7185),
      surface: darkCard,
      brightness: Brightness.dark,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      chipTheme: _selectionChips(colorScheme.primary, dark: true),
      segmentedButtonTheme: _selectionSegments(colorScheme.primary, dark: true),
      colorScheme: colorScheme,
      scaffoldBackgroundColor: canvas,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      dividerColor: darkBorder,
      pageTransitionsTheme: _smoothTransitions,
      extensions: <ThemeExtension<dynamic>>[season],
      // Type scale: 12 · 14 · 16 (body, minimum for reading text) · 20 · 24.
      // Screens should use these styles instead of their own fontSize.
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          fontFamily: fontFamily,
          fontSize: 24,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
          color: darkInkPrimary,
        ),
        titleLarge: TextStyle(
          fontFamily: fontFamily,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: darkInkPrimary,
        ),
        titleMedium: TextStyle(
          fontFamily: fontFamily,
          fontSize: 16,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          color: darkInkPrimary,
        ),
        titleSmall: TextStyle(
          fontFamily: fontFamily,
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: darkInkPrimary,
        ),
        bodyLarge: TextStyle(
          fontFamily: fontFamily,
          fontSize: 16,
          color: darkInkPrimary,
          height: 1.5,
        ),
        bodyMedium: TextStyle(
          fontFamily: fontFamily,
          fontSize: 14,
          color: darkInkSecondary,
          height: 1.45,
        ),
        bodySmall: TextStyle(
          fontFamily: fontFamily,
          fontSize: 12,
          color: darkInkMuted,
          height: 1.4,
        ),
        labelLarge: TextStyle(
          fontFamily: fontFamily,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        labelMedium: TextStyle(
          fontFamily: fontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        labelSmall: TextStyle(
          fontFamily: fontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: canvas,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: const TextStyle(
          fontFamily: fontFamily,
          color: darkInkPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: darkCard,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(HubRadius.md),
        ),
      ),
      // One colour for every floating "add" button (it is the screen's main
      // action); module colours stay on icons and accents only.
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colorScheme.primary,
        foregroundColor: colorScheme.onPrimary,
        extendedTextStyle: const TextStyle(
          fontFamily: fontFamily,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(HubRadius.sm),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          side: const BorderSide(color: darkBorder, width: 1.2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(HubRadius.sm),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        // Label always sits at the top edge of the field, so it is never
        // replaced by the hint text and stays visible while typing.
        floatingLabelBehavior: FloatingLabelBehavior.always,
        filled: true,
        fillColor: darkSubtle,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(HubRadius.sm),
          borderSide: const BorderSide(color: darkBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(HubRadius.sm),
          borderSide: BorderSide(color: primary, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: darkCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(HubRadius.lg),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: darkCard,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(HubRadius.lg)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF243146),
        contentTextStyle: const TextStyle(
          fontFamily: fontFamily,
          color: darkInkPrimary,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        actionTextColor: const Color(0xFF34D399),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(HubRadius.sm),
        ),
      ),
    );
  }
}
