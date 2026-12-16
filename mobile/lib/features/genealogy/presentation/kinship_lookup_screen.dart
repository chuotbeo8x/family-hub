import 'package:flutter/material.dart';

import '../../../core/l10n/app_locale.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/kinship_resolver.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_select.dart';
import '../../members/presentation/member_profile_screen.dart';
import '../data/genealogy_state.dart';

// DEC-016: how two people in the family tree address each other, and how
// they are connected through their nearest common ancestor.

Future<void> openKinshipLookup(BuildContext context, {String? otherId}) {
  return Navigator.of(context).push(
    HubPageRoute<void>(builder: (_) => KinshipLookupScreen(initialOther: otherId)),
  );
}

/// Path from [a] up to the nearest common ancestor and down to [b];
/// null when they share no ancestor on the tree (in-laws).
({List<ClanMember> up, ClanMember ancestor, List<ClanMember> down})?
    commonAncestorPath(GenealogyState g, String a, String b) {
  final byId = {for (final m in g.members) m.id: m};
  if (!byId.containsKey(a) || !byId.containsKey(b)) return null;

  Map<String, List<String>> bfsAncestors(String start) {
    final paths = <String, List<String>>{
      start: [start],
    };
    final queue = <String>[start];
    for (var head = 0; head < queue.length; head++) {
      final cur = queue[head];
      final m = byId[cur];
      if (m == null) continue;
      final curPath = paths[cur]!;
      for (final nextId in [m.parentId, m.motherId]) {
        if (nextId == null ||
            nextId.isEmpty ||
            !byId.containsKey(nextId) ||
            paths.containsKey(nextId)) {
          continue;
        }
        paths[nextId] = [...curPath, nextId];
        queue.add(nextId);
      }
    }
    return paths;
  }

  final ca = bfsAncestors(a);
  final cb = bfsAncestors(b);
  String? bestAnc;
  var bestDist = 1 << 30;
  for (final entry in ca.entries) {
    final pb = cb[entry.key];
    if (pb == null) continue;
    final dist = (entry.value.length - 1) + (pb.length - 1);
    if (dist < bestDist) {
      bestDist = dist;
      bestAnc = entry.key;
    }
  }
  if (bestAnc == null) return null;
  final pa = ca[bestAnc]!;
  final pb = cb[bestAnc]!;
  return (
    up: [for (final id in pa.sublist(0, pa.length - 1)) byId[id]!],
    ancestor: byId[bestAnc]!,
    down: [for (final id in pb.sublist(0, pb.length - 1).reversed) byId[id]!],
  );
}

/// What [from] calls [to] ('Bác', 'Em họ'…).
String kinshipCall(FamilyHubState state, String from, String to) =>
    RelativeKinshipResolver.resolve(
      egoId: from,
      targetId: to,
      members: state.genealogy.members,
      edges: state.genealogy.edges,
      persons: {for (final p in state.allPersons) p.id: p},
      fallbackRelation: appL10n.kinshipFallbackRelative,
    );

class KinshipLookupScreen extends StatefulWidget {
  final String? initialOther;
  const KinshipLookupScreen({super.key, this.initialOther});

  @override
  State<KinshipLookupScreen> createState() => _KinshipLookupScreenState();
}

class _KinshipLookupScreenState extends State<KinshipLookupScreen> {
  String? _a;
  late String? _b = widget.initialOther;

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final g = state.genealogy;
    _a ??= (state.myClanPersonId.isNotEmpty &&
            g.findMember(state.myClanPersonId) != null)
        ? state.myClanPersonId
        : g.egoMember?.id;
    final options = [
      for (final m in g.members)
        HubSelectOption<String>(
          value: m.id,
          label: m.name,
          subtitle: '${context.l10n.commonGeneration(m.generation)}${m.branch.isEmpty ? '' : ' · ${m.branch}'}',
          group: context.l10n.commonGeneration(m.generation),
          icon: Icons.person_outline_rounded,
        ),
    ];
    final a = _a == null ? null : g.findMember(_a!);
    final b = _b == null ? null : g.findMember(_b!);
    final ready = a != null && b != null && a.id != b.id;
    final path = ready ? commonAncestorPath(g, a.id, b.id) : null;
    final primary = Theme.of(context).colorScheme.primary;

    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(title: Text(context.l10n.genealogyKinshipTitle)),
      body: ListView(
        physics: AppTheme.scrollPhysics,
        padding: const EdgeInsets.fromLTRB(
            HubSpacing.md, HubSpacing.xs, HubSpacing.md, HubSpacing.xl),
        children: [
          HubSelectField<String>(
            label: context.l10n.genealogyKinshipFirst,
            sheetTitle: context.l10n.genealogyKinshipChooseFirst,
            value: _a,
            options: options,
            enableSearch: true,
            searchHint: context.l10n.commonSearchName,
            onChanged: (v) => setState(() => _a = v),
          ),
          HubGap.sm,
          HubSelectField<String>(
            label: context.l10n.genealogyKinshipSecond,
            sheetTitle: context.l10n.genealogyKinshipChooseSecond,
            value: _b,
            options: options,
            enableSearch: true,
            searchHint: context.l10n.commonSearchName,
            onChanged: (v) => setState(() => _b = v),
          ),
          HubGap.md,
          if (!ready)
            Text(
              context.l10n.genealogyKinshipPickTwo,
              style: HubText.bodySmall(context)
                  .copyWith(color: AppTheme.muted(context)),
            )
          else ...[
            for (final (from, to) in [(a, b), (b, a)]) ...[
              SoftSurfaceCard(
                padding: const EdgeInsets.all(HubSpacing.md),
                color: AppTheme.tintSurface(context, primary),
                boxShadow: const [],
                child: Text.rich(
                  TextSpan(
                    style: HubText.title(context),
                    children: [
                      TextSpan(text: context.l10n.genealogyKinshipCalls(from.name, to.name)),
                      TextSpan(
                        text: kinshipCall(state, from.id, to.id).toLowerCase(),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppTheme.accentText(context, primary),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              HubGap.xs,
            ],
            HubGap.sm,
            Text(context.l10n.genealogyKinshipPath, style: HubText.heading(context)),
            HubGap.xs,
            if (path == null)
              Text(
                context.l10n.genealogyKinshipNoBlood,
                style: HubText.bodySmall(context)
                    .copyWith(color: AppTheme.muted(context)),
              )
            else
              _PathView(path: path),
          ],
        ],
      ),
    );
  }
}

class _PathView extends StatelessWidget {
  final ({List<ClanMember> up, ClanMember ancestor, List<ClanMember> down})
      path;
  const _PathView({required this.path});

  @override
  Widget build(BuildContext context) {
    final steps = [...path.up, path.ancestor, ...path.down];
    return SoftSurfaceCard(
      padding: const EdgeInsets.all(HubSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < steps.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.only(left: 17),
                child: Icon(
                  i <= path.up.length
                      ? Icons.arrow_upward_rounded
                      : Icons.arrow_downward_rounded,
                  size: 16,
                  color: AppTheme.muted(context),
                ),
              ),
            InkWell(
              borderRadius: HubRadius.smAll,
              onTap: () => openMemberProfile(context, steps[i].id),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: HubSpacing.xxs),
                child: Row(
                  children: [
                    PersonMonogramAvatar(
                      name: steps[i].name,
                      size: 36,
                      ringColor: steps[i].id == path.ancestor.id
                          ? AppTheme.primaryAmber
                          : null,
                    ),
                    HubGap.sm,
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(steps[i].name,
                              style: HubText.title(context)
                                  .copyWith(fontWeight: FontWeight.w600)),
                          Text(
                            steps[i].id == path.ancestor.id
                                ? context.l10n.genealogyKinshipNearestAncestor(steps[i].generation)
                                : context.l10n.commonGeneration(steps[i].generation),
                            style: HubText.caption(context),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
