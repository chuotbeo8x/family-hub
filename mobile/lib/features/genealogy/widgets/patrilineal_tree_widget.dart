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

  /// Every marriage of a person (DEC-006); null = only `spouseId`.
  final List<({ClanMember person, String status})> Function(String id)?
      marriagesOf;

  /// Adopted children get a dotted line (DEC-006).
  final bool Function(String childId)? isAdopted;

  /// Hide divorced spouses in this compact view (still in the profile).
  final bool hideDivorced;

  /// People whose descendants are folded away (big clans).
  final Set<String> collapsedIds;
  final void Function(String id)? onToggleCollapse;

  const PatrilinealTreeWidget({
    super.key,
    this.members = const [],
    this.highlightedIds,
    this.onSelectMember,
    this.largeText = false,
    this.marriagesOf,
    this.isAdopted,
    this.hideDivorced = false,
    this.collapsedIds = const {},
    this.onToggleCollapse,
  });

  /// Everyone below [id] in the tree.
  static int descendantCount(String id, List<ClanMember> all) {
    var n = 0;
    final stack = [id];
    final seen = <String>{};
    while (stack.isNotEmpty) {
      final cur = stack.removeLast();
      if (!seen.add(cur)) continue;
      for (final m in all) {
        if (m.parentId == cur) {
          n++;
          stack.add(m.id);
        }
      }
    }
    return n;
  }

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
              'Chưa có ai trong cây gia phả',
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
    final children = GenealogyState.sortSiblings(all.where((m) => m.parentId == node.id).toList());
    final cardWidth = largeText ? 216.0 : 192.0;
    final folded = collapsedIds.contains(node.id);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildNodeCard(context, node, cardWidth),
        if (children.isNotEmpty && onToggleCollapse != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Semantics(
              button: true,
              label: folded ? 'Mở nhánh của ${node.name}' : 'Thu gọn nhánh của ${node.name}',
              child: InkWell(
                borderRadius: HubRadius.pillAll,
                onTap: () => onToggleCollapse!(node.id),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.cardColor(context),
                    borderRadius: HubRadius.pillAll,
                    border: Border.all(color: AppTheme.border(context)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(folded ? Icons.expand_more_rounded : Icons.expand_less_rounded,
                          size: 16, color: AppTheme.muted(context)),
                      const SizedBox(width: 2),
                      Text(
                        folded ? '${descendantCount(node.id, all)} người' : 'Thu gọn',
                        style: TextStyle(
                          fontSize: HubFontSize.caption,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.muted(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (children.isNotEmpty && !folded) ...[
          SizedBox(
            height: 36,
            width: children.length == 1
                ? 40
                : (children.length * (cardWidth + 20) - 20),
            child: CustomPaint(
              painter: _TreeBranchPainter(
                childCount: children.length,
                adopted: [
                  for (final c in children) isAdopted?.call(c.id) ?? false,
                ],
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
    final marriages = marriagesOf != null
        ? marriagesOf!(member.id)
            .where((m) => !(hideDivorced && m.status == 'divorced'))
            .toList()
        : [
            if (spouse != null) (person: spouse, status: ''),
          ];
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
        label: [
          member.name,
          'đời thứ ${member.generation}',
          if (!member.isAlive) 'đã mất',
          if (marriages.isNotEmpty)
            '${marriages.length == 1 ? 'vợ hoặc chồng' : 'các đời vợ chồng'}: '
                '${marriages.take(3).map((m) => m.person.name).join(', ')}',
        ].join(', '),
        hint: onSelectMember == null ? null : 'Mở hồ sơ',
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
              for (final mar in marriages.take(3)) ...[
                const SizedBox(height: HubSpacing.xs),
                GestureDetector(
                  onTap: onSelectMember == null
                      ? null
                      : () => onSelectMember!(mar.person),
                  child: _SpousePill(name: mar.person.name, status: mar.status),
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
  final List<bool> adopted;

  const _TreeBranchPainter({
    required this.childCount,
    required this.color,
    this.adopted = const [],
  });

  /// Draws [path] dotted (adopted child).
  void _drawDotted(Canvas canvas, Path path, Paint paint) {
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        final seg = metric.extractPath(d, (d + 2).clamp(0, metric.length));
        canvas.drawPath(seg, paint);
        d += 6;
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    final topCenter = Offset(size.width / 2, 0);
    bool isAdopted(int i) => i < adopted.length && adopted[i];
    if (childCount == 1) {
      final line = Path()
        ..moveTo(topCenter.dx, 0)
        ..lineTo(size.width / 2, size.height);
      isAdopted(0)
          ? _drawDotted(canvas, line, paint)
          : canvas.drawPath(line, paint);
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
      isAdopted(i)
          ? _drawDotted(canvas, path, paint)
          : canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _TreeBranchPainter oldDelegate) =>
      oldDelegate.childCount != childCount ||
      oldDelegate.color != color ||
      oldDelegate.adopted.toString() != adopted.toString();
}


/// Spouse under a person: solid for the current marriage, muted for a
/// spouse who has died, dashed outline for a divorce (DEC-006).
class _SpousePill extends StatelessWidget {
  final String name;
  final String status;
  const _SpousePill({required this.name, required this.status});

  @override
  Widget build(BuildContext context) {
    final divorced = status == 'divorced';
    final widowed = status == 'widowed';
    final fg = divorced || widowed
        ? AppTheme.muted(context)
        : AppTheme.onTintRose(context);
    final pill = Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
          horizontal: HubSpacing.xs, vertical: HubSpacing.xxs),
      decoration: BoxDecoration(
        color: divorced
            ? Colors.transparent
            : (widowed ? AppTheme.subtleBg(context) : AppTheme.tintRose(context)),
        borderRadius: HubRadius.xsAll,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            divorced
                ? Icons.link_off_rounded
                : (widowed
                    ? Icons.favorite_border_rounded
                    : Icons.favorite_rounded),
            size: 12,
            color: divorced || widowed ? fg : AppTheme.loveRose,
          ),
          const SizedBox(width: HubSpacing.xxs),
          Flexible(
            child: Text(
              name,
              style: TextStyle(
                fontSize: HubFontSize.caption,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
    if (!divorced) return pill;
    return CustomPaint(
      foregroundPainter: _DashedBorderPainter(color: AppTheme.muted(context)),
      child: pill,
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  final Color color;
  const _DashedBorderPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
          Offset.zero & size, const Radius.circular(6)));
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + 4), paint);
        d += 7;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter old) => old.color != color;
}
