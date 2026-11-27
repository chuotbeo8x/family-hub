import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../data/genealogy_state.dart';

/// Dynamic Patrilineal Clan Tree with smooth Bezier connectors, spouse pills,
/// and highlight support for search/branch filtering.
class PatrilinealTreeWidget extends StatelessWidget {
  final List<ClanMember> members;
  final Set<String>? highlightedIds;
  final void Function(ClanMember member)? onSelectMember;
  final bool largeText;

  const PatrilinealTreeWidget({
    super.key,
    this.members = const [],
    this.highlightedIds,
    this.onSelectMember,
    this.largeText = false,
  });

  @override
  Widget build(BuildContext context) {
    final patrilineal = members
        .where((m) => m.side == 'PATERNAL' || m.side == 'SELF')
        .toList();

    if (patrilineal.isEmpty) {
      return SoftSurfaceCard(
        padding: const EdgeInsets.all(HubSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            SoftIconBadge(
              icon: Icons.account_tree_rounded,
              color: AppTheme.primaryEmerald,
              size: 48,
            ),
            SizedBox(height: HubSpacing.sm),
            Text(
              'Chưa có thành viên nào trong Cây Phụ Hệ',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      );
    }

    final ids = patrilineal.map((m) => m.id).toSet();
    final roots = patrilineal
        .where((m) => m.parentId == null || !ids.contains(m.parentId))
        .toList();

    return Padding(
      padding: const EdgeInsets.all(28),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < roots.length; i++) ...[
            if (i > 0) const SizedBox(width: 40),
            _buildSubTree(context, roots[i], patrilineal, <String>{}),
          ],
        ],
      ),
    );
  }

  ClanMember? _findSpouse(ClanMember member) {
    if (member.spouseId == null) return null;
    for (final m in members) {
      if (m.id == member.spouseId) return m;
    }
    return null;
  }

  Widget _buildSubTree(
    BuildContext context,
    ClanMember node,
    List<ClanMember> all,
    Set<String> visited,
  ) {
    if (!visited.add(node.id)) return const SizedBox.shrink();
    final children = all.where((m) => m.parentId == node.id).toList();
    final cardWidth = largeText ? 216.0 : 192.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildNodeCard(context, node, cardWidth),
        if (children.isNotEmpty) ...[
          SizedBox(
            height: 36,
            width: children.length == 1
                ? 40
                : (children.length * (cardWidth + 20) - 20),
            child: CustomPaint(
              painter: _TreeBranchPainter(
                childCount: children.length,
                color: AppTheme.isDark(context)
                    ? AppTheme.inkSecondary
                    : AppTheme.darkInkMuted,
              ),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const SizedBox(width: 20),
                _buildSubTree(context, children[i], all, Set<String>.from(visited)),
              ],
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildNodeCard(BuildContext context, ClanMember member, double cardWidth) {
    final isRoot = member.generation == 1;
    final isSelf = member.side == 'SELF';
    final spouse = _findSpouse(member);
    final isHighlighted =
        highlightedIds == null || highlightedIds!.contains(member.id);

    Color avatarStart;
    Color avatarEnd;
    if (isRoot) {
      avatarStart = const Color(0xFFF59E0B);
      avatarEnd = AppTheme.primaryAmberDark;
    } else if (isSelf) {
      avatarStart = AppTheme.primaryEmerald;
      avatarEnd = AppTheme.primaryEmeraldDark;
    } else if (!member.isAlive) {
      avatarStart = AppTheme.primaryAmber;
      avatarEnd = const Color(0xFF92400E);
    } else {
      avatarStart = const Color(0xFF0EA5E9);
      avatarEnd = const Color(0xFF0369A1);
    }

    final dark = AppTheme.isDark(context);
    return Opacity(
      opacity: isHighlighted ? 1.0 : 0.32,
      // Screen readers announce the person instead of reading every label
      // on the card separately.
      child: Semantics(
        button: onSelectMember != null,
        label: '${member.name}${member.isAlive ? '' : ', đã mất'}',
        child: GestureDetector(
        onTap: onSelectMember == null ? null : () => onSelectMember!(member),
        child: Container(
          width: cardWidth,
          padding: const EdgeInsets.all(HubSpacing.md),
          decoration: BoxDecoration(
            gradient: isRoot
                ? const LinearGradient(
                    colors: [AppTheme.primaryDeepPine, Color(0xFF1E3A5F)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            color: isRoot
                ? null
                : (isSelf
                    ? AppTheme.tintEmerald(context)
                    : AppTheme.cardColor(context)),
            borderRadius: HubRadius.mdAll,
            border: Border.all(
              color: isRoot
                  ? AppTheme.inkBody
                  : (isSelf
                      ? AppTheme.primaryEmerald
                      : (member.isAlive
                          ? AppTheme.border(context)
                          : const Color(0xFFF59E0B))),
              width: isSelf ? 1.8 : 1.2,
            ),
            boxShadow: isRoot
                ? AppTheme.coloredShadow(AppTheme.primaryDeepPine)
                : (dark ? const [] : AppTheme.softShadow),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  PersonMonogramAvatar(
                    name: member.name,
                    size: largeText ? 44 : 38,
                    startColor: avatarStart,
                    endColor: avatarEnd,
                    badgeIcon: member.isAlive
                        ? null
                        : Icons.local_fire_department_rounded,
                  ),
                  const SizedBox(width: HubSpacing.xs),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ĐỜI ${member.generation} • ${member.branch.toUpperCase()}',
                          style: TextStyle(
                            fontSize: largeText ? 10.5 : 9.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                            color: isRoot
                                ? const Color(0xFFA7F3D0)
                                : AppTheme.muted(context),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: HubSpacing.xxs),
                        Text(
                          member.name,
                          style: TextStyle(
                            fontSize: largeText ? 15.5 : 13.5,
                            fontWeight: FontWeight.w700,
                            color: isRoot ? Colors.white : AppTheme.ink(context),
                            letterSpacing: -0.2,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: HubSpacing.xs),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: HubSpacing.sm, vertical: HubSpacing.xxs),
                decoration: BoxDecoration(
                  color: isRoot
                      ? Colors.white.withValues(alpha: 0.12)
                      : (member.isAlive
                          ? AppTheme.subtleBg(context)
                          : AppTheme.tintAmber(context)),
                  borderRadius: HubRadius.xsAll,
                ),
                child: Text(
                  !member.isAlive && member.deathAnniversaryLunar != null
                      ? '${member.relation} • Giỗ ${member.deathAnniversaryLunar}'
                      : member.relation,
                  style: TextStyle(
                    fontSize: largeText ? 12.5 : 11,
                    fontWeight: FontWeight.w600,
                    color: isRoot
                        ? const Color(0xFFFDE68A)
                        : (member.isAlive
                            ? AppTheme.inkSecondaryOf(context)
                            : AppTheme.onTintAmber(context)),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                ),
              ),
              if (spouse != null) ...[
                const SizedBox(height: HubSpacing.xs),
                GestureDetector(
                  onTap: onSelectMember == null
                      ? null
                      : () => onSelectMember!(spouse),
                  child: Container(
                    width: double.infinity,
                    padding:
                        const EdgeInsets.symmetric(horizontal: HubSpacing.xs, vertical: HubSpacing.xxs),
                    decoration: BoxDecoration(
                      color: AppTheme.tintRose(context),
                      borderRadius: HubRadius.xsAll,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.favorite_rounded,
                            size: 12, color: AppTheme.loveRose),
                        const SizedBox(width: HubSpacing.xxs),
                        Flexible(
                          child: Text(
                            spouse.name,
                            style: TextStyle(
                              fontSize: HubFontSize.caption,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.onTintRose(context),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      ),
    );
  }
}

class _TreeBranchPainter extends CustomPainter {
  final int childCount;
  final Color color;

  const _TreeBranchPainter({
    required this.childCount,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    final topCenter = Offset(size.width / 2, 0);
    if (childCount == 1) {
      canvas.drawLine(topCenter, Offset(size.width / 2, size.height), paint);
      return;
    }

    final slotWidth = size.width / childCount;
    for (var i = 0; i < childCount; i++) {
      final childX = slotWidth * i + slotWidth / 2;
      final path = Path()
        ..moveTo(topCenter.dx, topCenter.dy)
        ..cubicTo(
          topCenter.dx,
          size.height * 0.55,
          childX,
          size.height * 0.45,
          childX,
          size.height,
        );
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _TreeBranchPainter oldDelegate) =>
      oldDelegate.childCount != childCount || oldDelegate.color != color;
}
