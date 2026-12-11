import 'dart:math' as math;
import 'package:flutter/foundation.dart' show ValueListenable, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import '../l10n/app_locale.dart';
import '../utils/lunar_calendar.dart';

/// Seasonal / Festive theme identifiers supported offline via Solar & Lunar calendar.
enum SeasonalThemeId {
  none,
  tet,
  newYear,
  christmas,
  valentine,
  womensDay,
  midAutumn,
  vuLan,
  ancestralHeritage,
  birthday,
}

enum SeasonalAmbientMotif {
  none,
  blossoms, // Tết Nguyên Đán (hoa mai / đào)
  fireworks, // Năm Mới Dương Lịch
  snowflakes, // Giáng Sinh (Noel)
  hearts, // Valentine 14/2
  petals, // 8/3 & 20/10
  lanterns, // Tết Trung Thu
  lotus, // Lễ Vu Lan
  heritage, // Giỗ Tổ Hùng Vương / Thanh Minh
  confetti, // Sinh nhật cá nhân
}

/// Material 3 ThemeExtension carrying subtle global seasonal accents,
/// soft canvas tints, Hero gradients, and ambient motif metadata.
/// Words of a seasonal theme in the app language.
({String label, String badge, String greeting}) seasonalThemeText(
    SeasonalThemeId id,
    [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (id) {
      SeasonalThemeId.none => (
          label: t.seasonNoneLabel,
          badge: '',
          greeting: '',
        ),
      SeasonalThemeId.tet => (
          label: t.seasonTetLabel,
          badge: t.seasonTetBadge,
          greeting: t.seasonTetGreeting,
        ),
      SeasonalThemeId.newYear => (
          label: t.seasonNewYearLabel,
          badge: t.seasonNewYearBadge,
          greeting: t.seasonNewYearGreeting,
        ),
      SeasonalThemeId.christmas => (
          label: t.seasonChristmasLabel,
          badge: t.seasonChristmasBadge,
          greeting: t.seasonChristmasGreeting,
        ),
      SeasonalThemeId.valentine => (
          label: t.seasonValentineLabel,
          badge: t.seasonValentineBadge,
          greeting: t.seasonValentineGreeting,
        ),
      SeasonalThemeId.womensDay => (
          label: t.seasonWomensDayLabel,
          badge: t.seasonWomensDayBadge,
          greeting: t.seasonWomensDayGreeting,
        ),
      SeasonalThemeId.midAutumn => (
          label: t.seasonMidAutumnLabel,
          badge: t.seasonMidAutumnBadge,
          greeting: t.seasonMidAutumnGreeting,
        ),
      SeasonalThemeId.vuLan => (
          label: t.seasonVuLanLabel,
          badge: t.seasonVuLanBadge,
          greeting: t.seasonVuLanGreeting,
        ),
      SeasonalThemeId.ancestralHeritage => (
          label: t.seasonAncestralHeritageLabel,
          badge: t.seasonAncestralHeritageBadge,
          greeting: t.seasonAncestralHeritageGreeting,
        ),
      SeasonalThemeId.birthday => (
          label: t.seasonBirthdayLabel,
          badge: t.seasonBirthdayBadge,
          greeting: t.seasonBirthdayGreeting,
        ),
  };
}

@immutable
class HubSeasonalTheme extends ThemeExtension<HubSeasonalTheme> {
  final SeasonalThemeId id;
  final IconData icon;
  final Color primaryLight;
  final Color primaryDark;
  final Color secondaryAccent;
  final Color lightCanvasTint;
  final Color darkCanvasTint;
  final List<Color> heroGradient;
  final SeasonalAmbientMotif motif;

  const HubSeasonalTheme({
    required this.id,
    required this.icon,
    required this.primaryLight,
    required this.primaryDark,
    required this.secondaryAccent,
    required this.lightCanvasTint,
    required this.darkCanvasTint,
    required this.heroGradient,
    required this.motif,
  });

  bool get isActive => id != SeasonalThemeId.none;

  String get label => seasonalThemeText(id).label;
  String get shortBadge => seasonalThemeText(id).badge;
  String get greeting => seasonalThemeText(id).greeting;
  String labelIn(AppLocalizations l10n) => seasonalThemeText(id, l10n).label;
  String greetingIn(AppLocalizations l10n) =>
      seasonalThemeText(id, l10n).greeting;

  Color primaryFor(Brightness brightness) =>
      brightness == Brightness.dark ? primaryDark : primaryLight;

  static HubSeasonalTheme of(BuildContext context) {
    return Theme.of(context).extension<HubSeasonalTheme>() ??
        SeasonalThemeResolver.none;
  }

  @override
  HubSeasonalTheme copyWith({
    SeasonalThemeId? id,
    IconData? icon,
    Color? primaryLight,
    Color? primaryDark,
    Color? secondaryAccent,
    Color? lightCanvasTint,
    Color? darkCanvasTint,
    List<Color>? heroGradient,
    SeasonalAmbientMotif? motif,
  }) {
    return HubSeasonalTheme(
      id: id ?? this.id,
      icon: icon ?? this.icon,
      primaryLight: primaryLight ?? this.primaryLight,
      primaryDark: primaryDark ?? this.primaryDark,
      secondaryAccent: secondaryAccent ?? this.secondaryAccent,
      lightCanvasTint: lightCanvasTint ?? this.lightCanvasTint,
      darkCanvasTint: darkCanvasTint ?? this.darkCanvasTint,
      heroGradient: heroGradient ?? this.heroGradient,
      motif: motif ?? this.motif,
    );
  }

  @override
  HubSeasonalTheme lerp(ThemeExtension<HubSeasonalTheme>? other, double t) {
    if (other is! HubSeasonalTheme) return this;
    return HubSeasonalTheme(
      id: t < 0.5 ? id : other.id,
      icon: t < 0.5 ? icon : other.icon,
      primaryLight: Color.lerp(primaryLight, other.primaryLight, t) ?? primaryLight,
      primaryDark: Color.lerp(primaryDark, other.primaryDark, t) ?? primaryDark,
      secondaryAccent:
          Color.lerp(secondaryAccent, other.secondaryAccent, t) ?? secondaryAccent,
      lightCanvasTint:
          Color.lerp(lightCanvasTint, other.lightCanvasTint, t) ?? lightCanvasTint,
      darkCanvasTint:
          Color.lerp(darkCanvasTint, other.darkCanvasTint, t) ?? darkCanvasTint,
      heroGradient: t < 0.5 ? heroGradient : other.heroGradient,
      motif: t < 0.5 ? motif : other.motif,
    );
  }
}

/// Offline Seasonal Theme catalog and priority-ordered date resolver
/// using Ho Ngoc Duc Vietnamese Lunar Calendar + Solar dates.
class SeasonalThemeResolver {
  SeasonalThemeResolver._();

  static const HubSeasonalTheme none = HubSeasonalTheme(
    id: SeasonalThemeId.none,
    icon: Icons.palette_outlined,
    primaryLight: Color(0xFF059669),
    primaryDark: Color(0xFF10B981),
    secondaryAccent: Color(0xFF4F46E5),
    lightCanvasTint: Color(0xFFF1F5F9),
    darkCanvasTint: Color(0xFF0B1220),
    heroGradient: [Color(0xFF064E3B), Color(0xFF047857), Color(0xFF0284C7)],
    motif: SeasonalAmbientMotif.none,
  );

  static const HubSeasonalTheme tet = HubSeasonalTheme(
    id: SeasonalThemeId.tet,
    icon: Icons.local_florist_rounded,
    primaryLight: Color(0xFFB91C1C),
    primaryDark: Color(0xFFF87171),
    secondaryAccent: Color(0xFFD97706),
    lightCanvasTint: Color(0xFFFDF8F2),
    darkCanvasTint: Color(0xFF160E12),
    heroGradient: [Color(0xFF7F1D1D), Color(0xFFB91C1C), Color(0xFFD97706)],
    motif: SeasonalAmbientMotif.blossoms,
  );

  static const HubSeasonalTheme newYear = HubSeasonalTheme(
    id: SeasonalThemeId.newYear,
    icon: Icons.celebration_rounded,
    primaryLight: Color(0xFF1D4ED8),
    primaryDark: Color(0xFF60A5FA),
    secondaryAccent: Color(0xFFF59E0B),
    lightCanvasTint: Color(0xFFF3F6FC),
    darkCanvasTint: Color(0xFF0B1325),
    heroGradient: [Color(0xFF0F172A), Color(0xFF1E3A8A), Color(0xFFB45309)],
    motif: SeasonalAmbientMotif.fireworks,
  );

  static const HubSeasonalTheme christmas = HubSeasonalTheme(
    id: SeasonalThemeId.christmas,
    icon: Icons.ac_unit_rounded,
    primaryLight: Color(0xFF0F766E),
    primaryDark: Color(0xFF2DD4BF),
    secondaryAccent: Color(0xFFDC2626),
    lightCanvasTint: Color(0xFFF2F8F6),
    darkCanvasTint: Color(0xFF0A161A),
    heroGradient: [Color(0xFF064E3B), Color(0xFF0F766E), Color(0xFF991B1B)],
    motif: SeasonalAmbientMotif.snowflakes,
  );

  static const HubSeasonalTheme valentine = HubSeasonalTheme(
    id: SeasonalThemeId.valentine,
    icon: Icons.favorite_rounded,
    primaryLight: Color(0xFFE11D48),
    primaryDark: Color(0xFFFB7185),
    secondaryAccent: Color(0xFFEC4899),
    lightCanvasTint: Color(0xFFFDF5F7),
    darkCanvasTint: Color(0xFF170E16),
    heroGradient: [Color(0xFF881337), Color(0xFFBE123C), Color(0xFFEC4899)],
    motif: SeasonalAmbientMotif.hearts,
  );

  static const HubSeasonalTheme womensDay = HubSeasonalTheme(
    id: SeasonalThemeId.womensDay,
    icon: Icons.spa_rounded,
    primaryLight: Color(0xFFDB2777),
    primaryDark: Color(0xFFF472B6),
    secondaryAccent: Color(0xFF9333EA),
    lightCanvasTint: Color(0xFFFDF6FA),
    darkCanvasTint: Color(0xFF160F1C),
    heroGradient: [Color(0xFF701A75), Color(0xFFBE185D), Color(0xFF9333EA)],
    motif: SeasonalAmbientMotif.petals,
  );

  static const HubSeasonalTheme midAutumn = HubSeasonalTheme(
    id: SeasonalThemeId.midAutumn,
    icon: Icons.brightness_3_rounded,
    primaryLight: Color(0xFF3730A3),
    primaryDark: Color(0xFF818CF8),
    secondaryAccent: Color(0xFFF59E0B),
    lightCanvasTint: Color(0xFFF5F4FB),
    darkCanvasTint: Color(0xFF0E1024),
    heroGradient: [Color(0xFF1E1B4B), Color(0xFF3730A3), Color(0xFFD97706)],
    motif: SeasonalAmbientMotif.lanterns,
  );

  static const HubSeasonalTheme vuLan = HubSeasonalTheme(
    id: SeasonalThemeId.vuLan,
    icon: Icons.volunteer_activism_rounded,
    primaryLight: Color(0xFFBE185D),
    primaryDark: Color(0xFFF472B6),
    secondaryAccent: Color(0xFFD97706),
    lightCanvasTint: Color(0xFFFDF6F8),
    darkCanvasTint: Color(0xFF170F16),
    heroGradient: [Color(0xFF4C0519), Color(0xFF9D174D), Color(0xFFB45309)],
    motif: SeasonalAmbientMotif.lotus,
  );

  static const HubSeasonalTheme ancestralHeritage = HubSeasonalTheme(
    id: SeasonalThemeId.ancestralHeritage,
    icon: Icons.temple_buddhist_rounded,
    primaryLight: Color(0xFFB45309),
    primaryDark: Color(0xFFFBBF24),
    secondaryAccent: Color(0xFF92400E),
    lightCanvasTint: Color(0xFFFDF9F1),
    darkCanvasTint: Color(0xFF16120B),
    heroGradient: [Color(0xFF451A03), Color(0xFF92400E), Color(0xFFB45309)],
    motif: SeasonalAmbientMotif.heritage,
  );

  static const HubSeasonalTheme birthday = HubSeasonalTheme(
    id: SeasonalThemeId.birthday,
    icon: Icons.cake_rounded,
    primaryLight: Color(0xFF059669),
    primaryDark: Color(0xFF34D399),
    secondaryAccent: Color(0xFFF59E0B),
    lightCanvasTint: Color(0xFFF2FBF7),
    darkCanvasTint: Color(0xFF0A1816),
    heroGradient: [Color(0xFF065F46), Color(0xFF0D9488), Color(0xFFD97706)],
    motif: SeasonalAmbientMotif.confetti,
  );

  static const List<HubSeasonalTheme> allThemes = [
    none,
    tet,
    newYear,
    christmas,
    valentine,
    womensDay,
    midAutumn,
    vuLan,
    ancestralHeritage,
    birthday,
  ];

  static HubSeasonalTheme byId(SeasonalThemeId id) {
    return switch (id) {
      SeasonalThemeId.none => none,
      SeasonalThemeId.tet => tet,
      SeasonalThemeId.newYear => newYear,
      SeasonalThemeId.christmas => christmas,
      SeasonalThemeId.valentine => valentine,
      SeasonalThemeId.womensDay => womensDay,
      SeasonalThemeId.midAutumn => midAutumn,
      SeasonalThemeId.vuLan => vuLan,
      SeasonalThemeId.ancestralHeritage => ancestralHeritage,
      SeasonalThemeId.birthday => birthday,
    };
  }

  static HubSeasonalTheme byKey(String key) {
    final id = SeasonalThemeId.values.firstWhere(
      (e) => e.name == key,
      orElse: () => SeasonalThemeId.none,
    );
    return byId(id);
  }

  /// Priority order when dates overlap (e.g., 14/2 landing during Tet):
  /// Tet > Vu Lan / Mid-Autumn / Ancestral > Christmas / New Year >
  /// Valentine / Women's Day > Personal Birthday > Default.
  static SeasonalThemeId detectForDate(
    DateTime date, {
    String? userBirthDate,
  }) {
    final solar = SolarDate(day: date.day, month: date.month, year: date.year);
    final lunar = VietnameseLunarCalendar.solarToLunar(solar);
    final solarTerm = VietnameseLunarCalendar.getSolarTerm(solar);

    // 1. Tết Nguyên Đán: 23 tháng Chạp -> Mùng 5 Tết ÂL
    if ((lunar.month == 12 && lunar.day >= 23) ||
        (lunar.month == 1 && !lunar.leap && lunar.day <= 5)) {
      return SeasonalThemeId.tet;
    }

    // 2. Lễ Vu Lan (13–15/7 ÂL)
    if (lunar.month == 7 && !lunar.leap && lunar.day >= 13 && lunar.day <= 15) {
      return SeasonalThemeId.vuLan;
    }

    // 3. Tết Trung Thu (10–15/8 ÂL)
    if (lunar.month == 8 && !lunar.leap && lunar.day >= 10 && lunar.day <= 15) {
      return SeasonalThemeId.midAutumn;
    }

    // 4. Giỗ Tổ Hùng Vương (10/3 ÂL) hoặc Tiết Thanh Minh (chính tiết 4–5/4 DL)
    if ((lunar.month == 3 && !lunar.leap && lunar.day == 10) ||
        (solarTerm == 'Thanh Minh' && date.month == 4 && date.day <= 6)) {
      return SeasonalThemeId.ancestralHeritage;
    }

    // 5. Giáng Sinh (20–26/12 DL)
    if (date.month == 12 && date.day >= 20 && date.day <= 26) {
      return SeasonalThemeId.christmas;
    }

    // 6. Năm Mới Dương Lịch (30/12 – 02/01 DL)
    if ((date.month == 12 && date.day >= 30) ||
        (date.month == 1 && date.day <= 2)) {
      return SeasonalThemeId.newYear;
    }

    // 7. Valentine (13–15/02 DL)
    if (date.month == 2 && date.day >= 13 && date.day <= 15) {
      return SeasonalThemeId.valentine;
    }

    // 8. Ngày Phụ Nữ 8/3 & 20/10
    if ((date.month == 3 && (date.day == 7 || date.day == 8)) ||
        (date.month == 10 && (date.day == 19 || date.day == 20))) {
      return SeasonalThemeId.womensDay;
    }

    // 9. Sinh nhật cá nhân (dd/MM hoặc dd/MM/yyyy)
    if (_matchesDayMonth(userBirthDate, date)) {
      return SeasonalThemeId.birthday;
    }

    return SeasonalThemeId.none;
  }

  static HubSeasonalTheme resolve({
    required DateTime date,
    String? userBirthDate,
    bool autoEnabled = true,
    String overrideKey = 'auto',
  }) {
    if (overrideKey != 'auto') {
      return byKey(overrideKey);
    }
    if (!autoEnabled) return none;
    return byId(detectForDate(date, userBirthDate: userBirthDate));
  }

  static bool _matchesDayMonth(String? raw, DateTime date) {
    if (raw == null || raw.trim().isEmpty) return false;
    final m = RegExp(r'^(\d{1,2})/(\d{1,2})').firstMatch(raw.trim());
    if (m == null) return false;
    final d = int.tryParse(m.group(1)!);
    final mo = int.tryParse(m.group(2)!);
    return d == date.day && mo == date.month;
  }
}

// ---------------------------------------------------------------------------
// Ambient motion maths (shared by the painter and tests).
//
// Time is continuous seconds since the layer started — never a 0→1 loop — so
// particles never jump back together. Every particle has its own speed, sway
// and spin derived from a stable hash of its index.
// ---------------------------------------------------------------------------

/// Stable pseudo-random 0..1 for particle [i] and channel [k].
@visibleForTesting
double ambientHash(int i, [int k = 0]) {
  final v = math.sin(i * 12.9898 + k * 78.233) * 43758.5453;
  return v - v.floorToDouble();
}

/// Seconds a falling/rising particle needs to cross the card: 6–10 s, bigger
/// (nearer) particles faster, small (far) ones slower — a sense of depth.
@visibleForTesting
double ambientCrossSeconds(int i) => 10.0 - 4.0 * ambientHash(i, 1);

/// 0..1 position along the fall for particle [i] at time [t] (seconds).
@visibleForTesting
double ambientFallPhase(int i, double t) =>
    (t / ambientCrossSeconds(i) + ambientHash(i, 2)) % 1.0;

/// Fade in over the first 10 % and out over the last 10 % of the path.
@visibleForTesting
double ambientEdgeFade(double phase) {
  const edge = 0.1;
  if (phase < edge) return phase / edge;
  if (phase > 1 - edge) return (1 - phase) / edge;
  return 1;
}

/// Lightweight ambient seasonal animation drawn behind the hero text.
/// Paints a still frame with "reduce motion" and in tests.
class SeasonalAmbientLayer extends StatefulWidget {
  final HubSeasonalTheme theme;

  const SeasonalAmbientLayer({
    super.key,
    required this.theme,
  });

  /// Lets screenshot tests render motion (frames chosen with [debugTime]).
  static bool debugAnimateInTests = false;

  /// When set, the layer paints this exact time (seconds) — for captures.
  static double? debugTime;

  @override
  State<SeasonalAmbientLayer> createState() => _SeasonalAmbientLayerState();
}

class _SeasonalAmbientLayerState extends State<SeasonalAmbientLayer>
    with SingleTickerProviderStateMixin {
  Ticker? _ticker;
  // Repaints the painter directly: no widget rebuild per frame.
  final ValueNotifier<double> _time = ValueNotifier<double>(2.0);
  double _base = 2.0;

  bool get _isTestBinding =>
      !SeasonalAmbientLayer.debugAnimateInTests &&
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant SeasonalAmbientLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.theme.motif != widget.theme.motif) _sync();
  }

  void _sync() {
    final still = widget.theme.motif == SeasonalAmbientMotif.none ||
        _isTestBinding ||
        MediaQuery.disableAnimationsOf(context) ||
        SeasonalAmbientLayer.debugTime != null;
    if (still) {
      if (_ticker?.isActive ?? false) {
        _base = _time.value;
        _ticker!.stop();
      }
      if (SeasonalAmbientLayer.debugTime != null) {
        _time.value = SeasonalAmbientLayer.debugTime!;
      }
      return;
    }
    _ticker ??= createTicker((elapsed) {
      _time.value = _base + elapsed.inMicroseconds / 1e6;
    });
    if (!_ticker!.isActive) {
      _base = _time.value;
      _ticker!.start();
    }
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.theme.motif == SeasonalAmbientMotif.none) {
      return const SizedBox.shrink();
    }
    if (SeasonalAmbientLayer.debugTime != null) {
      _time.value = SeasonalAmbientLayer.debugTime!;
    }
    // Own layer: each frame repaints only the particles, not the card's
    // gradient, pattern, shadow and text.
    return RepaintBoundary(
      child: IgnorePointer(
        child: CustomPaint(
          painter: _SeasonalAmbientPainter(
            motif: widget.theme.motif,
            time: _time,
          ),
        ),
      ),
    );
  }
}

class _SeasonalAmbientPainter extends CustomPainter {
  final SeasonalAmbientMotif motif;
  final ValueListenable<double> time;

  _SeasonalAmbientPainter({required this.motif, required this.time})
      : super(repaint: time);

  // Reused every frame: no allocations while animating.
  final Paint _fill = Paint();
  final Paint _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final Path _path = Path();

  static const _tau = 2 * math.pi;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final t = time.value;
    switch (motif) {
      case SeasonalAmbientMotif.none:
        return;
      case SeasonalAmbientMotif.blossoms:
        _paintBlossoms(canvas, size, t);
      case SeasonalAmbientMotif.snowflakes:
        _paintSnowflakes(canvas, size, t);
      case SeasonalAmbientMotif.fireworks:
        _paintFireworks(canvas, size, t);
      case SeasonalAmbientMotif.hearts:
        _paintHearts(canvas, size, t);
      case SeasonalAmbientMotif.petals:
        _paintPetals(canvas, size, t);
      case SeasonalAmbientMotif.lanterns:
        _paintLanterns(canvas, size, t);
      case SeasonalAmbientMotif.lotus:
        _paintLotus(canvas, size, t);
      case SeasonalAmbientMotif.heritage:
        _paintHeritage(canvas, size, t);
      case SeasonalAmbientMotif.confetti:
        _paintConfetti(canvas, size, t);
    }
  }

  /// Shared falling particle placement: returns (x, y, alpha 0..1).
  (double, double, double) _fall(int i, int count, double t, Size size,
      {bool rising = false}) {
    final phase = ambientFallPhase(i, t);
    final along = rising ? 1 - phase : phase;
    final y = (along * 1.16 - 0.08) * size.height;
    final swayPeriod = 3.0 + ambientHash(i, 3);
    final swayAmp = 8.0 + 4.0 * ambientHash(i, 4);
    final x = ((i + 0.5) / count + (ambientHash(i, 5) - 0.5) * 0.08) *
            size.width +
        math.sin(_tau * t / swayPeriod + i) * swayAmp;
    return (x, y, ambientEdgeFade(phase));
  }

  /// One spin every 6–8 s.
  double _spin(int i, double t) =>
      _tau * t / (6.0 + 2.0 * ambientHash(i, 6)) + i;

  void _paintBlossoms(Canvas canvas, Size size, double t) {
    const count = 11;
    for (var i = 0; i < count; i++) {
      final (x, y, a) = _fall(i, count, t, size);
      final r = 3.2 + (i % 3) * 1.4;
      _fill.color = (i.isEven ? const Color(0xFFFDE68A) : const Color(0xFFFCA5A5))
          .withValues(alpha: 0.24 * a);
      final spin = _spin(i, t);
      for (var p = 0; p < 5; p++) {
        final angle = p * (_tau / 5) + spin;
        canvas.drawCircle(
            Offset(x + math.cos(angle) * r, y + math.sin(angle) * r),
            r * 0.62,
            _fill);
      }
      _fill.color = const Color(0xFFFEF08A).withValues(alpha: 0.35 * a);
      canvas.drawCircle(Offset(x, y), r * 0.35, _fill);
    }
  }

  void _paintSnowflakes(Canvas canvas, Size size, double t) {
    const count = 14;
    _stroke.strokeWidth = 1.1;
    for (var i = 0; i < count; i++) {
      final (x, y, a) = _fall(i, count, t, size);
      final r = 2.6 + (i % 3) * 1.6;
      if (i.isEven) {
        _stroke.color = Colors.white.withValues(alpha: 0.26 * a);
        final spin = _spin(i, t) * 0.5;
        for (var k = 0; k < 3; k++) {
          final ang = k * (math.pi / 3) + spin;
          canvas.drawLine(
            Offset(x - math.cos(ang) * r, y - math.sin(ang) * r),
            Offset(x + math.cos(ang) * r, y + math.sin(ang) * r),
            _stroke,
          );
        }
      } else {
        _fill.color = Colors.white.withValues(alpha: 0.20 * a);
        canvas.drawCircle(Offset(x, y), r * 0.55, _fill);
      }
    }
  }

  void _paintFireworks(Canvas canvas, Size size, double t) {
    final centers = [
      Offset(size.width * 0.82, size.height * 0.28),
      Offset(size.width * 0.64, size.height * 0.68),
      Offset(size.width * 0.22, size.height * 0.36),
    ];
    _stroke.strokeWidth = 1.3;
    for (var c = 0; c < centers.length; c++) {
      // One burst every 2.4 s, staggered; eased so it opens fast, then drifts.
      final p = ((t + c * 0.8) / 2.4) % 1.0;
      final eased = 1 - math.pow(1 - p, 3).toDouble();
      final radius = 10 + eased * 26;
      final alpha = (1.0 - p) * 0.3;
      _stroke.color = (c.isEven ? const Color(0xFFFDE68A) : const Color(0xFF93C5FD))
          .withValues(alpha: alpha);
      for (var k = 0; k < 10; k++) {
        final ang = k * (_tau / 10);
        final inner = radius * 0.45;
        canvas.drawLine(
          Offset(centers[c].dx + math.cos(ang) * inner,
              centers[c].dy + math.sin(ang) * inner),
          Offset(centers[c].dx + math.cos(ang) * radius,
              centers[c].dy + math.sin(ang) * radius),
          _stroke,
        );
      }
    }
  }

  void _paintHearts(Canvas canvas, Size size, double t) {
    const count = 9;
    _stroke.strokeWidth = 1.2;
    for (var i = 0; i < count; i++) {
      final (x, y, a) = _fall(i, count, t, size, rising: true);
      final s = 5.5 + (i % 3) * 2.2;
      _stroke.color = const Color(0xFFFBCFE8).withValues(alpha: 0.26 * a);
      _path
        ..reset()
        ..moveTo(x, y + s * 0.35)
        ..cubicTo(x - s, y - s * 0.4, x - s * 0.5, y - s, x, y - s * 0.3)
        ..cubicTo(x + s * 0.5, y - s, x + s, y - s * 0.4, x, y + s * 0.35);
      canvas.drawPath(_path, _stroke);
    }
  }

  void _paintPetals(Canvas canvas, Size size, double t) {
    const count = 12;
    for (var i = 0; i < count; i++) {
      final (x, y, a) = _fall(i, count, t, size);
      _fill.color = (i.isEven ? const Color(0xFFFBCFE8) : const Color(0xFFDDD6FE))
          .withValues(alpha: 0.22 * a);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(_spin(i, t));
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 9, height: 4.5),
        _fill,
      );
      canvas.restore();
    }
  }

  void _paintLanterns(Canvas canvas, Size size, double t) {
    // Full moon with a slow glow pulse.
    final moonCenter = Offset(size.width * 0.86, size.height * 0.26);
    final pulse = 0.5 + 0.5 * math.sin(_tau * t / 5);
    _fill.color = const Color(0xFFFDE68A).withValues(alpha: 0.10 + 0.04 * pulse);
    canvas.drawCircle(moonCenter, 36, _fill);
    _fill.color = const Color(0xFFFEF08A).withValues(alpha: 0.22);
    canvas.drawCircle(moonCenter, 21, _fill);
    // Lanterns bob gently (4 s), each on its own beat.
    for (var i = 0; i < 8; i++) {
      final x = ((i * 0.14 + 0.08) % 0.88) * size.width;
      final y = (0.18 + (i % 4) * 0.21) * size.height +
          math.sin(_tau * t / 4 + i * 0.9) * 5;
      _fill.color = const Color(0xFFFBBF24).withValues(alpha: 0.20);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, y), width: 7, height: 10),
          const Radius.circular(4),
        ),
        _fill,
      );
    }
  }

  /// Vu Lan: red and white rose petals drifting down slowly (red for those
  /// whose mother is living, white in remembrance), a faint lotus below.
  void _paintLotus(Canvas canvas, Size size, double t) {
    const count = 12;
    for (var i = 0; i < count; i++) {
      // Half speed of other falling motifs: calm, not festive.
      final (x, y, a) = _fall(i, count, t * 0.6, size);
      final red = i % 3 != 0;
      _fill.color = (red ? const Color(0xFFF43F5E) : Colors.white)
          .withValues(alpha: (red ? 0.26 : 0.30) * a);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(_spin(i, t) * 0.6);
      // A petal: rounded teardrop.
      _path
        ..reset()
        ..moveTo(0, -5)
        ..cubicTo(5, -4, 5, 3, 0, 5)
        ..cubicTo(-5, 3, -5, -4, 0, -5);
      canvas.drawPath(_path, _fill);
      canvas.restore();
    }
    final center = Offset(size.width * 0.86, size.height * 0.86);
    final sway = math.sin(_tau * t / 6) * 0.03;
    _fill.color = const Color(0xFFFBCFE8).withValues(alpha: 0.10);
    for (var k = -2; k <= 2; k++) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(k * 0.42 + sway);
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(0, -16), width: 14, height: 32),
        _fill,
      );
      canvas.restore();
    }
  }

  /// Giỗ Tổ & Thanh minh: three thin incense smoke wisps rising and
  /// curling, with a slowly turning bronze-drum ring behind.
  void _paintHeritage(Canvas canvas, Size size, double t) {
    final drum = Offset(size.width * 0.86, size.height * 0.30);
    _stroke
      ..strokeWidth = 1.0
      ..color = const Color(0xFFFDE68A).withValues(alpha: 0.12);
    for (var r = 22.0; r <= 66.0; r += 22) {
      canvas.drawCircle(drum, r, _stroke);
    }
    // Sun rays of the drum, turning once a minute.
    final turn = _tau * t / 60;
    for (var k = 0; k < 14; k++) {
      final ang = turn + k * (_tau / 14);
      canvas.drawLine(
        Offset(drum.dx + math.cos(ang) * 8, drum.dy + math.sin(ang) * 8),
        Offset(drum.dx + math.cos(ang) * 18, drum.dy + math.sin(ang) * 18),
        _stroke,
      );
    }
    // Ba nén hương cắm hơi xòe nhẹ từ mép dưới lên, nén giữa nhỉnh hơn một chút.
    final centerX = size.width * 0.78;
    final baseY = size.height * 1.02;
    for (var w = 0; w < 3; w++) {
      final offset = w - 1;
      final baseX = centerX + offset * 5.0;
      final tipX = centerX + offset * 14.0;
      final tipY = size.height * (w == 1 ? 0.70 : 0.74);

      // Chân tăm đỏ (phần dưới cùng).
      final stemSplitX = baseX + (tipX - baseX) * 0.28;
      final stemSplitY = baseY + (tipY - baseY) * 0.28;
      _stroke
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFFCA5A5).withValues(alpha: 0.34);
      canvas.drawLine(
        Offset(baseX, baseY),
        Offset(stemSplitX, stemSplitY),
        _stroke,
      );

      // Thân cây hương màu trầm ấm.
      _stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFFDE68A).withValues(alpha: 0.30);
      canvas.drawLine(
        Offset(stemSplitX, stemSplitY),
        Offset(tipX, tipY),
        _stroke,
      );

      // Làn khói mảnh uốn lượn bắt đầu đúng từ đầu đốm lửa.
      final smokeHeight = tipY * 0.85;
      _path.reset();
      const steps = 24;
      for (var k = 0; k <= steps; k++) {
        final f = k / steps;
        final y = tipY - f * smokeHeight;
        final x = tipX +
            math.sin(_tau * (f * 1.4 - t / (5 + w)) + w) * (f * 14);
        k == 0 ? _path.moveTo(x, y) : _path.lineTo(x, y);
      }
      _stroke
        ..strokeWidth = 1.5
        ..color = const Color(0xFFFFFBEB).withValues(alpha: 0.12 + 0.03 * w);
      canvas.drawPath(_path, _stroke);

      // Đốm than hồng + quầng sáng ấm nhẹ ở đầu hương.
      final glow = 0.5 + 0.5 * math.sin(_tau * t / 2 + w);
      _fill.color =
          const Color(0xFFFB923C).withValues(alpha: 0.14 + 0.12 * glow);
      canvas.drawCircle(Offset(tipX, tipY), 4.2, _fill);
      _fill.color =
          const Color(0xFFF97316).withValues(alpha: 0.45 + 0.30 * glow);
      canvas.drawCircle(Offset(tipX, tipY), 1.9, _fill);
    }
  }

  /// Birthday: balloons floating up on strings, confetti falling.
  void _paintConfetti(Canvas canvas, Size size, double t) {
    const colors = [
      Color(0xFFFDE68A),
      Color(0xFF6EE7B7),
      Color(0xFFFDA4AF),
      Color(0xFF93C5FD),
    ];
    const balloons = 5;
    _stroke.strokeWidth = 0.9;
    for (var i = 0; i < balloons; i++) {
      final (x, y, a) = _fall(i, balloons, t * 0.7, size, rising: true);
      final c = colors[(i + 2) % colors.length];
      _fill.color = c.withValues(alpha: 0.30 * a);
      canvas.drawOval(
          Rect.fromCenter(center: Offset(x, y), width: 13, height: 16), _fill);
      _fill.color = Colors.white.withValues(alpha: 0.30 * a);
      canvas.drawCircle(Offset(x - 3, y - 4), 1.8, _fill);
      _stroke.color = Colors.white.withValues(alpha: 0.20 * a);
      _path
        ..reset()
        ..moveTo(x, y + 8)
        ..quadraticBezierTo(x + 4, y + 16, x, y + 24);
      canvas.drawPath(_path, _stroke);
    }
    const count = 12;
    for (var i = 0; i < count; i++) {
      final (x, y, a) = _fall(i + balloons, count, t, size);
      _fill.color = colors[i % colors.length].withValues(alpha: 0.28 * a);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(_spin(i, t) * 2.5);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: 7, height: 3.2),
          const Radius.circular(1.5),
        ),
        _fill,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _SeasonalAmbientPainter oldDelegate) =>
      oldDelegate.motif != motif || oldDelegate.time != time;
}
