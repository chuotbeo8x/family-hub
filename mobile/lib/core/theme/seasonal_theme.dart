import 'dart:math' as math;
import 'package:flutter/material.dart';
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
@immutable
class HubSeasonalTheme extends ThemeExtension<HubSeasonalTheme> {
  final SeasonalThemeId id;
  final String label;
  final String shortBadge;
  final String greeting;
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
    required this.label,
    required this.shortBadge,
    required this.greeting,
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

  Color primaryFor(Brightness brightness) =>
      brightness == Brightness.dark ? primaryDark : primaryLight;

  static HubSeasonalTheme of(BuildContext context) {
    return Theme.of(context).extension<HubSeasonalTheme>() ??
        SeasonalThemeResolver.none;
  }

  @override
  HubSeasonalTheme copyWith({
    SeasonalThemeId? id,
    String? label,
    String? shortBadge,
    String? greeting,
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
      label: label ?? this.label,
      shortBadge: shortBadge ?? this.shortBadge,
      greeting: greeting ?? this.greeting,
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
      label: t < 0.5 ? label : other.label,
      shortBadge: t < 0.5 ? shortBadge : other.shortBadge,
      greeting: t < 0.5 ? greeting : other.greeting,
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
    label: 'Mặc định (Thanh lịch)',
    shortBadge: '',
    greeting: '',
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
    label: 'Tết Nguyên Đán',
    shortBadge: 'Tết Cổ Truyền',
    greeting: 'Chúc Mừng Năm Mới • An Khang Thịnh Vượng',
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
    label: 'Năm Mới Dương Lịch',
    shortBadge: 'Năm Mới',
    greeting: 'Chào Năm Mới • Vạn Sự Bình An & Khởi Sắc',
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
    label: 'Giáng Sinh (Noel)',
    shortBadge: 'Giáng Sinh',
    greeting: 'Giáng Sinh An Lành • Ấm Áp Bên Gia Đình',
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
    label: 'Lễ Tình Nhân (14/2)',
    shortBadge: 'Valentine 14/2',
    greeting: 'Chúc Một Ngày 14/2 Ngọt Ngào & Gắn Kết Yêu Thương',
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
    label: 'Ngày Phụ Nữ (8/3 & 20/10)',
    shortBadge: 'Tôn Vinh Phái Đẹp',
    greeting: 'Chúc Bà, Mẹ & Những Người Phụ Nữ Thân Yêu Luôn Rạng Rỡ',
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
    label: 'Tết Trung Thu (15/8 ÂL)',
    shortBadge: 'Trung Thu',
    greeting: 'Tết Đoàn Viên • Trăng Tròn Sum Vầy Bên Gia Đình',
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
    label: 'Lễ Vu Lan (15/7 ÂL)',
    shortBadge: 'Mùa Vu Lan',
    greeting: 'Mùa Hiếu Hạnh • Tri Ân Công Ơn Sinh Thành Cha Mẹ',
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
    label: 'Giỗ Tổ & Thanh Minh',
    shortBadge: 'Hướng Về Cội Nguồn',
    greeting: 'Uống Nước Nhớ Nguồn • Thành Kính Tưởng Nhớ Tổ Tiên',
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
    label: 'Sinh Nhật Cá Nhân',
    shortBadge: 'Chúc Mừng Sinh Nhật',
    greeting: 'Chúc Mừng Sinh Nhật! Chúc Một Tuổi Mới Thật Nhiều Niềm Vui',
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

/// Lightweight 60fps ambient seasonal vector animation overlay clipped inside Hero cards.
/// Automatically renders a clean static frame when Reduce Motion is enabled or in test bindings.
class SeasonalAmbientLayer extends StatefulWidget {
  final HubSeasonalTheme theme;

  const SeasonalAmbientLayer({
    super.key,
    required this.theme,
  });

  @override
  State<SeasonalAmbientLayer> createState() => _SeasonalAmbientLayerState();
}

class _SeasonalAmbientLayerState extends State<SeasonalAmbientLayer>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  bool get _isTestBinding =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void initState() {
    super.initState();
    _syncController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // With "reduce motion" on, build() paints a still frame; also stop the
    // ticker so it does not keep running (and using battery) in the background.
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller?.stop();
    } else {
      _syncController();
    }
  }

  @override
  void didUpdateWidget(covariant SeasonalAmbientLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.theme.motif != widget.theme.motif) {
      _syncController();
    }
  }

  void _syncController() {
    if (widget.theme.motif == SeasonalAmbientMotif.none || _isTestBinding) {
      _controller?.stop();
      return;
    }
    _controller ??= AnimationController(
      vsync: this,
      duration: const Duration(seconds: 14),
    );
    if (!_controller!.isAnimating) {
      _controller!.repeat();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.theme.motif == SeasonalAmbientMotif.none) {
      return const SizedBox.shrink();
    }
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion || _controller == null || _isTestBinding) {
      return IgnorePointer(
        child: CustomPaint(
          painter: _SeasonalAmbientPainter(
            motif: widget.theme.motif,
            progress: 0.35,
          ),
        ),
      );
    }
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller!,
        builder: (_, __) => CustomPaint(
          painter: _SeasonalAmbientPainter(
            motif: widget.theme.motif,
            progress: _controller!.value,
          ),
        ),
      ),
    );
  }
}

class _SeasonalAmbientPainter extends CustomPainter {
  final SeasonalAmbientMotif motif;
  final double progress;

  const _SeasonalAmbientPainter({
    required this.motif,
    required this.progress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    switch (motif) {
      case SeasonalAmbientMotif.none:
        return;
      case SeasonalAmbientMotif.blossoms:
        _paintBlossoms(canvas, size);
      case SeasonalAmbientMotif.snowflakes:
        _paintSnowflakes(canvas, size);
      case SeasonalAmbientMotif.fireworks:
        _paintFireworks(canvas, size);
      case SeasonalAmbientMotif.hearts:
        _paintHearts(canvas, size);
      case SeasonalAmbientMotif.petals:
        _paintPetals(canvas, size);
      case SeasonalAmbientMotif.lanterns:
        _paintLanterns(canvas, size);
      case SeasonalAmbientMotif.lotus:
        _paintLotus(canvas, size);
      case SeasonalAmbientMotif.heritage:
        _paintHeritage(canvas, size);
      case SeasonalAmbientMotif.confetti:
        _paintConfetti(canvas, size);
    }
  }

  void _paintBlossoms(Canvas canvas, Size size) {
    final goldPaint = Paint()..color = const Color(0xFFFDE68A).withValues(alpha: 0.24);
    final pinkPaint = Paint()..color = const Color(0xFFFCA5A5).withValues(alpha: 0.22);
    const count = 11;
    for (var i = 0; i < count; i++) {
      final seed = i * 1.37;
      final y = ((progress * (0.65 + (i % 3) * 0.2) + (i / count)) % 1.15 - 0.08) *
          size.height;
      final x = ((i * 0.13 + 0.08) % 0.94) * size.width +
          math.sin(progress * math.pi * 2 + seed) * 10;
      final r = 3.2 + (i % 3) * 1.4;
      final paint = i.isEven ? goldPaint : pinkPaint;
      // 5-petal blossom
      for (var p = 0; p < 5; p++) {
        final angle = p * (2 * math.pi / 5) + progress * 1.5 + seed;
        final px = x + math.cos(angle) * r;
        final py = y + math.sin(angle) * r;
        canvas.drawCircle(Offset(px, py), r * 0.62, paint);
      }
      canvas.drawCircle(
        Offset(x, y),
        r * 0.35,
        Paint()..color = const Color(0xFFFEF08A).withValues(alpha: 0.35),
      );
    }
  }

  void _paintSnowflakes(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.26)
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round;
    const count = 14;
    for (var i = 0; i < count; i++) {
      final seed = i * 1.71;
      final y = ((progress * (0.55 + (i % 4) * 0.16) + i / count) % 1.12 - 0.06) *
          size.height;
      final x = ((i * 0.17 + 0.05) % 0.95) * size.width +
          math.sin(progress * math.pi * 2 + seed) * 12;
      final r = 2.6 + (i % 3) * 1.6;
      if (i % 2 == 0) {
        for (var k = 0; k < 3; k++) {
          final a = k * (math.pi / 3) + progress * 0.8;
          canvas.drawLine(
            Offset(x - math.cos(a) * r, y - math.sin(a) * r),
            Offset(x + math.cos(a) * r, y + math.sin(a) * r),
            paint,
          );
        }
      } else {
        canvas.drawCircle(
          Offset(x, y),
          r * 0.55,
          Paint()..color = Colors.white.withValues(alpha: 0.20),
        );
      }
    }
  }

  void _paintFireworks(Canvas canvas, Size size) {
    final centers = [
      Offset(size.width * 0.82, size.height * 0.28),
      Offset(size.width * 0.64, size.height * 0.68),
      Offset(size.width * 0.22, size.height * 0.36),
    ];
    for (var c = 0; c < centers.length; c++) {
      final phase = (progress * 1.5 + c * 0.33) % 1.0;
      final radius = 10 + phase * 26;
      final alpha = (1.0 - phase).clamp(0.0, 1.0) * 0.28;
      final paint = Paint()
        ..color = (c.isEven ? const Color(0xFFFDE68A) : const Color(0xFF93C5FD))
            .withValues(alpha: alpha)
        ..strokeWidth = 1.3
        ..strokeCap = StrokeCap.round;
      for (var k = 0; k < 10; k++) {
        final a = k * (2 * math.pi / 10);
        final inner = radius * 0.45;
        canvas.drawLine(
          Offset(centers[c].dx + math.cos(a) * inner,
              centers[c].dy + math.sin(a) * inner),
          Offset(centers[c].dx + math.cos(a) * radius,
              centers[c].dy + math.sin(a) * radius),
          paint,
        );
      }
    }
  }

  void _paintHearts(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFFBCFE8).withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    const count = 9;
    for (var i = 0; i < count; i++) {
      final y = ((1.0 - (progress * 0.6 + i / count) % 1.1) * size.height);
      final x = ((i * 0.19 + 0.1) % 0.9) * size.width +
          math.sin(progress * math.pi * 2 + i) * 8;
      final s = 5.5 + (i % 3) * 2.2;
      final path = Path()
        ..moveTo(x, y + s * 0.35)
        ..cubicTo(x - s, y - s * 0.4, x - s * 0.5, y - s, x, y - s * 0.3)
        ..cubicTo(x + s * 0.5, y - s, x + s, y - s * 0.4, x, y + s * 0.35);
      canvas.drawPath(path, paint);
    }
  }

  void _paintPetals(Canvas canvas, Size size) {
    final p1 = Paint()..color = const Color(0xFFFBCFE8).withValues(alpha: 0.22);
    final p2 = Paint()..color = const Color(0xFFDDD6FE).withValues(alpha: 0.20);
    const count = 12;
    for (var i = 0; i < count; i++) {
      final y = ((progress * 0.65 + i / count) % 1.15 - 0.08) * size.height;
      final x = ((i * 0.15 + progress * 0.2) % 1.05 - 0.02) * size.width;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(progress * math.pi + i);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 9, height: 4.5),
        i.isEven ? p1 : p2,
      );
      canvas.restore();
    }
  }

  void _paintLanterns(Canvas canvas, Size size) {
    // Full moon glow on top right
    final moonCenter = Offset(size.width * 0.86, size.height * 0.26);
    canvas.drawCircle(
      moonCenter,
      36,
      Paint()..color = const Color(0xFFFDE68A).withValues(alpha: 0.12),
    );
    canvas.drawCircle(
      moonCenter,
      21,
      Paint()..color = const Color(0xFFFEF08A).withValues(alpha: 0.22),
    );
    // Gentle floating stars/lantern dots
    for (var i = 0; i < 8; i++) {
      final x = ((i * 0.14 + 0.08) % 0.88) * size.width;
      final y = ((0.18 + (i % 4) * 0.21) +
              math.sin(progress * math.pi * 2 + i) * 0.03) *
          size.height;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, y), width: 7, height: 10),
          const Radius.circular(4),
        ),
        Paint()..color = const Color(0xFFFBBF24).withValues(alpha: 0.20),
      );
    }
  }

  void _paintLotus(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.84, size.height * 0.78);
    final paint = Paint()
      ..color = const Color(0xFFFBCFE8).withValues(alpha: 0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (var k = -3; k <= 3; k++) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(k * 0.32 + math.sin(progress * math.pi * 2) * 0.03);
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(0, -20), width: 16, height: 40),
        paint,
      );
      canvas.restore();
    }
  }

  void _paintHeritage(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.85, size.height * 0.32);
    final stroke = Paint()
      ..color = const Color(0xFFFDE68A).withValues(alpha: 0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    for (var r = 24.0; r <= 78.0; r += 18) {
      canvas.drawCircle(center, r, stroke);
    }
  }

  void _paintConfetti(Canvas canvas, Size size) {
    const colors = [
      Color(0xFFFDE68A),
      Color(0xFF6EE7B7),
      Color(0xFFFDA4AF),
      Color(0xFF93C5FD),
    ];
    const count = 14;
    for (var i = 0; i < count; i++) {
      final y = ((progress * 0.7 + i / count) % 1.12 - 0.06) * size.height;
      final x = ((i * 0.13 + 0.06) % 0.94) * size.width +
          math.sin(progress * math.pi * 2 + i) * 8;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(progress * math.pi * 2 + i * 0.7);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: 7, height: 3.2),
          const Radius.circular(1.5),
        ),
        Paint()..color = colors[i % colors.length].withValues(alpha: 0.28),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _SeasonalAmbientPainter oldDelegate) =>
      oldDelegate.motif != motif || oldDelegate.progress != progress;
}
