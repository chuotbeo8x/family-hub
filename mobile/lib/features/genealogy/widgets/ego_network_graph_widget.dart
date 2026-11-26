import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../data/genealogy_state.dart';

/// 360-degree Ego-Centric Kinship Constellation with real orbital CustomPainter rings
/// and curved spokes connecting Ego to Paternal, Maternal, Spouse, and Children.
class EgoNetworkGraphWidget extends StatelessWidget {
  final List<ClanMember> members;
  final void Function(ClanMember member)? onSelectMember;
  final bool largeText;

  const EgoNetworkGraphWidget({
    super.key,
    this.members = const [],
    this.onSelectMember,
    this.largeText = false,
  });

  @override
  Widget build(BuildContext context) {
    final ego = members.where((m) => m.side == 'SELF').firstOrNull;
    final spouse = members.where((m) => m.side == 'SPOUSE').firstOrNull;
    final paternal = members
        .where((m) => m.side == 'PATERNAL' && m.generation <= 3)
        .take(2)
        .toList();
    final maternal = members.where((m) => m.side == 'MATERNAL').take(2).toList();
    final children = ego != null
        ? members.where((m) => m.parentId == ego.id).take(2).toList()
        : <ClanMember>[];

    // Assemble satellite nodes around the center Ego node
    final satellites = <({ClanMember member, String badge, Color color, double angle})>[];
    if (spouse != null) {
      satellites.add((
        member: spouse,
        badge: 'Vợ / Chồng',
        color: AppTheme.loveRose,
        angle: 0, // right
      ));
    }
    for (var i = 0; i < paternal.length; i++) {
      satellites.add((
        member: paternal[i],
        badge: 'Bên Nội',
        color: const Color(0xFF0284C7),
        angle: -math.pi * 0.72 - i * 0.36, // top-left / left
      ));
    }
    for (var i = 0; i < maternal.length; i++) {
      satellites.add((
        member: maternal[i],
        badge: 'Bên Ngoại',
        color: const Color(0xFF9333EA),
        angle: -math.pi * 0.28 - i * 0.3, // top-right
      ));
    }
    for (var i = 0; i < children.length; i++) {
      satellites.add((
        member: children[i],
        badge: 'Con cái',
        color: AppTheme.primaryEmerald,
        angle: math.pi * 0.5 + (i - (children.length - 1) / 2) * 0.45, // bottom
      ));
    }

    final canvasSize = largeText ? 540.0 : 480.0;
    final center = Offset(canvasSize / 2, canvasSize / 2);
    final orbitRadius = largeText ? 176.0 : 156.0;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const StatusPill(
            label: 'MẠNG LƯỚI THÂN TỘC 360° (NỘI & NGOẠI)',
            backgroundColor: Color(0xFFFEF3C7),
            textColor: AppTheme.primaryAmberDark,
            fontSize: 11,
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: canvasSize,
            height: canvasSize,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Concentric orbital rings & spokes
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

                // Satellite nodes
                for (final sat in satellites)
                  Positioned(
                    left: center.dx + math.cos(sat.angle) * orbitRadius - 58,
                    top: center.dy + math.sin(sat.angle) * orbitRadius - 46,
                    child: _SatelliteChip(
                      member: sat.member,
                      badge: sat.badge,
                      color: sat.color,
                      largeText: largeText,
                      onTap: onSelectMember == null
                          ? null
                          : () => onSelectMember!(sat.member),
                    ),
                  ),

                // Center Ego node
                Positioned(
                  left: center.dx - 64,
                  top: center.dy - 64,
                  child: GestureDetector(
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
                          color: const Color(0xFFFDE68A),
                          width: 3,
                        ),
                        boxShadow: AppTheme.coloredShadow(AppTheme.primaryEmeraldDark),
                      ),
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text(
                            'TÔI (EGO)',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              color: Color(0xFFFDE68A),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            ego?.name ?? 'Chủ hộ',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: largeText ? 14 : 13,
                              fontWeight: FontWeight.w800,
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
  final VoidCallback? onTap;

  const _SatelliteChip({
    required this.member,
    required this.badge,
    required this.color,
    required this.largeText,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 116,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withValues(alpha: 0.35), width: 1.4),
          boxShadow: AppTheme.softShadow,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PersonMonogramAvatar(
              name: member.name,
              size: largeText ? 38 : 34,
              startColor: color,
              endColor: color.withValues(alpha: 0.78),
            ),
            const SizedBox(height: 6),
            Text(
              badge.toUpperCase(),
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
                color: color,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              member.name,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: largeText ? 12.5 : 11.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.inkPrimary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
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
      ..color = const Color(0xFFE5DFD3)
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
        ..color = colors[i].withValues(alpha: 0.35)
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
