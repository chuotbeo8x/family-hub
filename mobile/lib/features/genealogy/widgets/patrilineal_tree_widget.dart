import 'package:flutter/material.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../data/genealogy_state.dart';
import 'spouse_palette.dart';

/// Dynamic Patrilineal Clan Tree with smooth Bezier connectors, spouse pills,
/// and highlight support for search/branch filtering.
class PatrilinealTreeWidget extends StatelessWidget {
  final List<ClanMember> members;
  final Set<String>? highlightedIds;
  final String? selectedMemberId;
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

  /// Wide screens (>= 840px): wider cards so names fit on one line, and a
  /// tooltip with the full name on hover. Phones keep the 192px cards.
  final bool wideCards;

  /// Clan side ('noi' | 'ngoai' | ...). When 'ngoai', tree nodes are MATERNAL + SELF.
  final String clanSide;

  /// Action widget shown below the empty-tree message when no tree nodes exist.
  final Widget? emptyAction;

  /// Wide card widths with headroom for real names (a four-word name like
  /// "Nguyễn Thị Phương Thảo" fits on one line at both text sizes, even
  /// with the selected border).
  static const double wideCardWidth = 244.0;
  static const double wideCardWidthLarge = 272.0;

  const PatrilinealTreeWidget({
    super.key,
    this.members = const [],
    this.highlightedIds,
    this.selectedMemberId,
    this.onSelectMember,
    this.largeText = false,
    this.marriagesOf,
    this.isAdopted,
    this.hideDivorced = false,
    this.collapsedIds = const {},
    this.onToggleCollapse,
    this.wideCards = false,
    this.clanSide = '',
    this.emptyAction,
  });

  /// Everyone below [id] in the tree.
  static int descendantCount(String id, List<ClanMember> all) =>
      _descendants(id, _childrenById(all));

  static Map<String, List<ClanMember>> _childrenById(List<ClanMember> all) {
    final out = <String, List<ClanMember>>{};
    for (final m in all) {
      final p = m.parentId;
      if (p != null) (out[p] ??= []).add(m);
    }
    return out;
  }

  static int _descendants(String id, Map<String, List<ClanMember>> kids) {
    var n = 0;
    final stack = [id];
    final seen = <String>{};
    while (stack.isNotEmpty) {
      final cur = stack.removeLast();
      if (!seen.add(cur)) continue;
      for (final m in kids[cur] ?? const <ClanMember>[]) {
        n++;
        stack.add(m.id);
      }
    }
    return n;
  }

  @override
  Widget build(BuildContext context) {
    final primarySide =
        clanSide.trim().toLowerCase() == 'ngoai' ? 'MATERNAL' : 'PATERNAL';
    final patrilineal = members
        .where((m) => m.side == primarySide || m.side == 'SELF')
        .toList();

    if (patrilineal.isEmpty) {
      return SoftSurfaceCard(
        padding: const EdgeInsets.all(HubSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SoftIconBadge(
              icon: Icons.account_tree_rounded,
              color: AppTheme.primaryEmerald,
              size: 48,
            ),
            const SizedBox(height: HubSpacing.sm),
            Text(
              context.l10n.genealogyTreeEmpty,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (emptyAction != null) ...[
              const SizedBox(height: HubSpacing.md),
              emptyAction!,
            ],
          ],
        ),
      );
    }

    final ids = patrilineal.map((m) => m.id).toSet();
    final roots = patrilineal
        .where((m) => m.parentId == null || !ids.contains(m.parentId))
        .toList();
    // Look everything up once per build: scanning the whole list for each
    // card made a 500-person tree slow.
    final index = _TreeIndex(
      kids: _childrenById(patrilineal),
      byId: {for (final m in members.reversed) m.id: m},
      marriagesOf: marriagesOf,
    );

    return Padding(
      padding: const EdgeInsets.all(28),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < roots.length; i++) ...[
            if (i > 0) const SizedBox(width: 40),
            _buildSubTree(context, roots[i], index, <String>{}),
          ],
        ],
      ),
    );
  }

  Widget _buildSubTree(
    BuildContext context,
    ClanMember node,
    _TreeIndex index,
    Set<String> visited, {
    Color? motherColor,
  }) {
    if (!visited.add(node.id)) return const SizedBox.shrink();
    final children = GenealogyState.sortSiblings([...?index.kids[node.id]]);
    final cardWidth = wideCards
        ? (largeText ? wideCardWidthLarge : wideCardWidth)
        : (largeText ? 216.0 : 192.0);
    final folded = collapsedIds.contains(node.id);
    final lineColor = AppTheme.isDark(context) ? AppTheme.inkSecondary : AppTheme.darkInkMuted;
    // With two or more wives, each child is marked in its mother's colour.
    final wives = marriagesOf != null ? index.marriages(node.id) : const <({ClanMember person, String status})>[];
    final motherColors = <String?, Color>{
      if (wives.length > 1)
        for (var k = 0; k < wives.length; k++)
          wives[k].person.id: spouseColors(context, k).onTint,
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildNodeCard(context, node, index, cardWidth, motherColor: motherColor),
        if (children.isNotEmpty && onToggleCollapse != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Semantics(
              button: true,
              label: folded ? context.l10n.genealogyExpandBranchOf(node.name) : context.l10n.genealogyCollapseBranchOf(node.name),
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
                        folded ? context.l10n.commonPeopleCount(index.descendants(node.id)) : context.l10n.commonCollapse,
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
          // A stem down from the parent, then each child draws its own
          // piece of the bar above it, so the lines meet every child even
          // when the branches below are of different widths.
          CustomPaint(
            size: const Size(2, 16),
            painter: _LinkPainter(color: lineColor, first: true, last: true),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < children.length; i++)
                CustomPaint(
                  painter: _LinkPainter(
                    color: lineColor,
                    first: i == 0,
                    last: i == children.length - 1,
                    dotted: isAdopted?.call(children[i].id) ?? false,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 20, 10, 0),
                    child: _buildSubTree(
                      context,
                      children[i],
                      index,
                      Set<String>.from(visited),
                      motherColor: motherColors[children[i].motherId],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildNodeCard(BuildContext context, ClanMember member,
      _TreeIndex index, double cardWidth,
      {Color? motherColor}) {
    final isRoot = member.generation == 1;
    final isSelf = member.side == 'SELF';
    final spouse = member.spouseId == null ? null : index.byId[member.spouseId];
    final allMarriages = marriagesOf != null
        ? index.marriages(member.id)
        : [
            if (spouse != null) (person: spouse, status: ''),
          ];
    // Keep each spouse's place (and colour) even when divorces are hidden.
    final marriages = [
      for (var k = 0; k < allMarriages.length; k++)
        if (!(hideDivorced && allMarriages[k].status == 'divorced'))
          (person: allMarriages[k].person, status: allMarriages[k].status, index: k),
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
    final isSelected =
        selectedMemberId != null && selectedMemberId == member.id;
    return Opacity(
      opacity: isHighlighted ? 1.0 : 0.32,
      // Screen readers announce the person instead of reading every label
      // on the card separately.
      child: Semantics(
        button: onSelectMember != null,
        label: [
          member.name,
          context.l10n.commonGeneration(member.generation),
          if (!member.isAlive) context.l10n.commonDeceased,
          if (marriages.isNotEmpty)
            context.l10n.genealogySpousesOf(marriages.length,
                marriages.take(3).map((m) => m.person.name).join(', ')),
        ].join(', '),
        hint: onSelectMember == null ? null : context.l10n.commonOpenProfile,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: HubRadius.mdAll,
            boxShadow: isRoot
                ? AppTheme.coloredShadow(AppTheme.primaryDeepPine)
                : (dark ? const [] : AppTheme.softShadow),
          ),
          child: _maybeTooltip(member.name, HubClickable(
            borderRadius: HubRadius.mdAll,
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
                  color: isSelected
                      ? (isRoot
                          ? const Color(0xFFFDE68A)
                          : AppTheme.primaryEmerald)
                      : (isRoot
                          ? AppTheme.inkBody
                          : (isSelf
                              ? AppTheme.primaryEmerald
                              : (member.isAlive
                                  ? AppTheme.border(context)
                                  : const Color(0xFFF59E0B)))),
                  width: isSelected ? 2.4 : (isSelf ? 1.8 : 1.2),
                ),
              ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (motherColor != null)
                Container(
                  height: 4,
                  margin: const EdgeInsets.only(bottom: HubSpacing.xs),
                  decoration: BoxDecoration(
                    color: motherColor,
                    borderRadius: HubRadius.pillAll,
                  ),
                ),
              Row(
                children: [
                  PersonMonogramAvatar(
                    name: member.name,
                    avatarPath: member.portraitPath,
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
                          '${context.l10n.commonGeneration(member.generation).toUpperCase()} • ${member.branch.toUpperCase()}',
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
                  !member.isAlive && member.deathLunarLabel != null
                      ? '${member.relation} • ${context.l10n.commonAnniversaryShort(member.deathLunarLabel!)}'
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
                _maybeTooltip(mar.person.name, HubClickable(
                  borderRadius: HubRadius.xsAll,
                  onTap: onSelectMember == null
                      ? null
                      : () => onSelectMember!(mar.person),
                  child: _SpousePill(
                    name: mar.person.name,
                    status: mar.status,
                    label: allMarriages.length > 1
                        ? spouseOrdinal(mar.index, allMarriages.length, female: mar.person.isFemale, l10n: context.l10n)
                        : null,
                    colors: spouseColors(context, mar.index),
                    selected: selectedMemberId != null &&
                        selectedMemberId == mar.person.id,
                  ),
                )),
              ],
            ],
          ),
        ),
          )),
        ),
      ),
    );
  }

  /// Full name on hover, only on wide screens (the card already has its
  /// own semantics label).
  Widget _maybeTooltip(String name, Widget child) => wideCards
      ? Tooltip(message: name, excludeFromSemantics: true, child: child)
      : child;
}

/// One child's share of the connector: a piece of the horizontal bar
/// (to the left unless [first], to the right unless [last]) and a drop
/// down to the child, dotted for an adopted child. With [first] and [last]
/// both set it is just the vertical line (the parent's stem).
class _LinkPainter extends CustomPainter {
  final Color color;
  final bool first;
  final bool last;
  final bool dotted;

  const _LinkPainter({
    required this.color,
    required this.first,
    required this.last,
    this.dotted = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    final cx = size.width / 2;
    final drop = size.height < 20 ? size.height : 20.0;
    if (!(first && last)) {
      canvas.drawLine(Offset(first ? cx : 0, 0), Offset(last ? cx : size.width, 0), paint);
    }
    if (dotted) {
      for (var y = 0.0; y < drop; y += 6) {
        canvas.drawLine(Offset(cx, y), Offset(cx, (y + 2).clamp(0, drop)), paint);
      }
    } else {
      canvas.drawLine(Offset(cx, 0), Offset(cx, drop), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _LinkPainter old) =>
      old.color != color || old.first != first || old.last != last || old.dotted != dotted;
}

/// Spouse under a person: solid for the current marriage, muted for a
/// spouse who has died, dashed outline for a divorce (DEC-006).
class _SpousePill extends StatelessWidget {
  final String name;
  final String status;

  /// "Vợ cả", "Vợ hai"… when there is more than one spouse.
  final String? label;
  final ({Color tint, Color onTint}) colors;
  final bool selected;
  const _SpousePill({
    required this.name,
    required this.status,
    required this.colors,
    this.label,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    final divorced = status == 'divorced';
    final widowed = status == 'widowed';
    final fg = divorced || widowed ? AppTheme.muted(context) : colors.onTint;
    final pill = Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
          horizontal: HubSpacing.xs, vertical: HubSpacing.xxs),
      decoration: BoxDecoration(
        color: divorced
            ? Colors.transparent
            : (widowed ? AppTheme.subtleBg(context) : colors.tint),
        borderRadius: HubRadius.xsAll,
        border: selected
            ? Border.all(
                color: divorced || widowed
                    ? AppTheme.primaryEmerald
                    : colors.onTint,
                width: 1.8,
              )
            : null,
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
            color: fg,
          ),
          const SizedBox(width: HubSpacing.xxs),
          Flexible(
            child: Text(
              label == null ? name : '$label · $name',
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

/// What one build of the tree looks up, gathered once.
class _TreeIndex {
  final Map<String, List<ClanMember>> kids;
  final Map<String, ClanMember> byId;
  final List<({ClanMember person, String status})> Function(String id)?
      marriagesOf;
  final _marriages = <String, List<({ClanMember person, String status})>>{};

  _TreeIndex({required this.kids, required this.byId, this.marriagesOf});

  List<({ClanMember person, String status})> marriages(String id) =>
      _marriages[id] ??= marriagesOf?.call(id) ?? const [];

  int descendants(String id) => PatrilinealTreeWidget._descendants(id, kids);
}
