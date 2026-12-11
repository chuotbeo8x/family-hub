import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../data/genealogy_state.dart';

/// 360-degree Ego-Centric Kinship Constellation dynamically centered around ANY chosen [egoMemberId].
class EgoNetworkGraphWidget extends StatelessWidget {
  final List<ClanMember> members;
  final String? egoMemberId;
  final String? selectedMemberId;
  final void Function(ClanMember member)? onSelectMember;
  final bool largeText;

  /// Wide screens (>= 840px): wider satellites so names fit on one line,
  /// a bigger orbit to keep them apart, and a full-name tooltip on hover.
  final bool wideCards;

  /// Satellite widths with headroom for real names ("Nguyễn Thị Phương Thảo"
  /// fits on one line at both text sizes, selected border included);
  /// phones keep 116px.
  static const double wideSatelliteWidth = 176.0;
  static const double wideSatelliteWidthLarge = 188.0;

  const EgoNetworkGraphWidget({
    super.key,
    this.members = const [],
    this.egoMemberId,
    this.selectedMemberId,
    this.onSelectMember,
    this.largeText = false,
    this.wideCards = false,
  });

  ClanMember? _findById(String? id) {
    if (id == null) return null;
    for (final m in members) {
      if (m.id == id) return m;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final ego = _findById(egoMemberId) ??
        members.where((m) => m.side == 'SELF').firstOrNull ??
        members.firstOrNull;

    final spouse = ego != null ? _findById(ego.spouseId) : null;
    final directParent = ego != null ? _findById(ego.parentId) : null;
    final inLawParent = spouse != null ? _findById(spouse.parentId) : null;

    final children = ego != null
        ? members
            .where((m) =>
                m.parentId == ego.id ||
                (spouse != null && m.parentId == spouse.id))
            .toList()
        : <ClanMember>[];

    final siblings = (ego != null && ego.parentId != null)
        ? members
            .where((m) => m.parentId == ego.parentId && m.id != ego.id)
            .toList()
        : <ClanMember>[];

    // Collect distinct satellite nodes dynamically around the chosen Ego
    final seen = <String>{if (ego != null) ego.id};
    final rawSatellites = <({ClanMember member, String badge, Color color})>[];

    void addSat(ClanMember? m, String badge, Color color) {
      if (m != null && seen.add(m.id)) {
        rawSatellites.add((member: m, badge: badge, color: color));
      }
    }

    final l10n = context.l10n;
    addSat(spouse, l10n.genealogyGroupSpouse, AppTheme.loveRose);
    addSat(directParent, l10n.genealogyGroupParents, AppTheme.accentSky);
    addSat(inLawParent, l10n.genealogyGroupInLaws, const Color(0xFF9333EA));
    for (final s in siblings) {
      addSat(s, l10n.genealogyGroupSiblings, AppTheme.primaryAmber);
    }
    for (final c in children) {
      addSat(c, l10n.genealogyGroupChildren, AppTheme.primaryEmerald);
    }
    // Include grandparent or maternal relatives if network is small
    if (directParent != null) {
      addSat(_findById(directParent.parentId), l10n.genealogyGroupGrandparents, AppTheme.royalIndigo);
    }

    final satellites =
        <({ClanMember member, String badge, Color color, double angle})>[];
    final count = rawSatellites.length;
    for (var i = 0; i < count; i++) {
      final angle = -math.pi / 2 + (2 * math.pi * i / count);
      satellites.add((
        member: rawSatellites[i].member,
        badge: rawSatellites[i].badge,
        color: rawSatellites[i].color,
        angle: angle,
      ));
    }

    // Wide: orbit grows with the satellite width so neighbours keep the
    // same gap, and the canvas keeps the same margin around the orbit.
    final satWidth = wideCards
        ? (largeText ? wideSatelliteWidthLarge : wideSatelliteWidth)
        : 116.0;
    // Phone (116px): orbit 158/176 and canvas 480/540 exactly as before.
    final orbitRadius = (largeText ? 176.0 : 158.0) * satWidth / 116;
    final canvasSize = 2 * (orbitRadius + satWidth / 2 + (largeText ? 36.0 : 24.0));
    final center = Offset(canvasSize / 2, canvasSize / 2);

    return Padding(
      padding: const EdgeInsets.all(HubSpacing.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: canvasSize,
            height: canvasSize,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _ConstellationPainter(
                      center: center,
                      orbitRadius: orbitRadius,
                      angles: satellites.map((s) => s.angle).toList(),
                      colors: satellites.map((s) => s.color).toList(),
                    ),
                  ),
                ),

                for (final sat in satellites)
                  Positioned(
                    left: center.dx + math.cos(sat.angle) * orbitRadius - satWidth / 2,
                    top: center.dy + math.sin(sat.angle) * orbitRadius - 46,
                    child: _SatelliteChip(
                      member: sat.member,
                      badge: sat.badge,
                      color: sat.color,
                      largeText: largeText,
                      width: satWidth,
                      tooltip: wideCards,
                      selected: selectedMemberId != null &&
                          selectedMemberId == sat.member.id,
                      onTap: onSelectMember == null
                          ? null
                          : () => onSelectMember!(sat.member),
                    ),
                  ),

                // Center Ego node
                Positioned(
                  left: center.dx - 64,
                  top: center.dy - 64,
                  child: Semantics(
                    button: ego != null && onSelectMember != null,
                    label: ego == null ? l10n.genealogyGraphCenter : l10n.genealogyGraphCenterOf(ego.name),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow:
                            AppTheme.coloredShadow(AppTheme.primaryEmeraldDark),
                      ),
                      child: HubClickable(
                        borderRadius: HubRadius.pillAll,
                        onTap: (ego != null && onSelectMember != null)
                            ? () => onSelectMember!(ego)
                            : null,
                        child: Container(
                          width: 128,
                          height: 128,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              colors: [
                                AppTheme.primaryEmerald,
                                AppTheme.primaryDeepPine,
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            border: Border.all(
                              color: (ego != null &&
                                      selectedMemberId != null &&
                                      selectedMemberId == ego.id)
                                  ? Colors.white
                                  : const Color(0xFFFDE68A),
                              width: (ego != null &&
                                      selectedMemberId != null &&
                                      selectedMemberId == ego.id)
                                  ? 4.2
                                  : 3,
                            ),
                          ),
                          padding: const EdgeInsets.all(HubSpacing.sm),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                l10n.genealogyGraphCenterBadge,
                                style: const TextStyle(
                                  fontSize: HubFontSize.caption,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.8,
                                  color: Color(0xFFFDE68A),
                                ),
                              ),
                              const SizedBox(height: HubSpacing.xxs),
                              Text(
                                ego?.name ?? l10n.commonYou,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: largeText ? 14 : 13,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SatelliteChip extends StatelessWidget {
  final ClanMember member;
  final String badge;
  final Color color;
  final bool largeText;
  final double width;
  final bool tooltip;
  final bool selected;
  final VoidCallback? onTap;

  const _SatelliteChip({
    required this.member,
    required this.badge,
    required this.color,
    required this.largeText,
    this.width = 116,
    this.tooltip = false,
    this.selected = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    final clickable = HubClickable(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        width: width,
        padding: const EdgeInsets.symmetric(horizontal: HubSpacing.sm, vertical: HubSpacing.sm),
        decoration: BoxDecoration(
          color: AppTheme.cardColor(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected
                ? color
                : color.withValues(alpha: dark ? 0.55 : 0.35),
            width: selected ? 2.4 : 1.4,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PersonMonogramAvatar(
              name: member.name,
              avatarPath: member.portraitPath,
              size: largeText ? 38 : 34,
              startColor: color,
              endColor: color.withValues(alpha: 0.78),
            ),
            const SizedBox(height: HubSpacing.xs),
            Text(
              badge.toUpperCase(),
              style: TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3,
                color: color,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: HubSpacing.xxs),
            Text(
              member.name,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: largeText ? 12.5 : 11.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.ink(context),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
    return Semantics(
      button: onTap != null,
      label: [
        member.name,
        badge,
        if (!member.isAlive) context.l10n.commonDeceased,
      ].join(', '),
      hint: onTap == null ? null : context.l10n.commonOpenProfile,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          boxShadow: dark ? const [] : AppTheme.softShadow,
        ),
        child: tooltip
            ? Tooltip(message: member.name, excludeFromSemantics: true, child: clickable)
            : clickable,
      ),
    );
  }
}

class _ConstellationPainter extends CustomPainter {
  final Offset center;
  final double orbitRadius;
  final List<double> angles;
  final List<Color> colors;

  const _ConstellationPainter({
    required this.center,
    required this.orbitRadius,
    required this.angles,
    required this.colors,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final ringPaint = Paint()
      ..color = AppTheme.borderNeutral
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    canvas.drawCircle(center, orbitRadius * 0.58, ringPaint);
    canvas.drawCircle(center, orbitRadius, ringPaint);

    for (var i = 0; i < angles.length; i++) {
      final target = Offset(
        center.dx + math.cos(angles[i]) * orbitRadius,
        center.dy + math.sin(angles[i]) * orbitRadius,
      );
      final spokePaint = Paint()
        ..color = colors[i].withValues(alpha: 0.38)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(center, target, spokePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _ConstellationPainter oldDelegate) =>
      oldDelegate.angles.length != angles.length;
}
