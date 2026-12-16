import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/l10n/app_locale.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_select.dart';
import '../data/genealogy_state.dart';

// DEC-016: one list of every grave to visit, grouped by cemetery, with
// directions to each, an in-order route and the grave's condition.

Future<void> openTombJourney(BuildContext context) {
  return Navigator.of(context).push(
    HubPageRoute<void>(builder: (_) => const TombJourneyScreen()),
  );
}

/// Graves grouped by cemetery ("Chưa ghi nơi an nghỉ" last).
Map<String, List<ClanMember>> tombGroups(Iterable<ClanMember> members,
    [AppLocalizations? l10n]) {
  final noPlace = (l10n ?? appL10n).genealogyNoBurialPlace;
  final out = <String, List<ClanMember>>{};
  for (final m in members) {
    if (m.isAlive || !m.hasBurialInfo) continue;
    final place = m.burialPlace.trim().isEmpty
        ? noPlace
        : m.burialPlace.trim();
    out.putIfAbsent(place, () => []).add(m);
  }
  final keys = out.keys.toList()
    ..sort((a, b) {
      if (a == noPlace) return 1;
      if (b == noPlace) return -1;
      return a.compareTo(b);
    });
  return {for (final k in keys) k: out[k]!..sort((a, b) => a.generation.compareTo(b.generation))};
}

/// Google Maps route through every grave with coordinates, nearest next.
String? tombRouteUrl(List<ClanMember> graves) {
  final pts = graves.where((g) => g.hasBurialCoords).toList();
  if (pts.isEmpty) return null;
  final ordered = <ClanMember>[pts.removeAt(0)];
  double dist(ClanMember a, ClanMember b) {
    final dx = a.burialLat! - b.burialLat!;
    final dy = (a.burialLng! - b.burialLng!) * math.cos(a.burialLat! * math.pi / 180);
    return dx * dx + dy * dy;
  }

  while (pts.isNotEmpty) {
    pts.sort((x, y) => dist(ordered.last, x).compareTo(dist(ordered.last, y)));
    ordered.add(pts.removeAt(0));
  }
  String p(ClanMember g) =>
      '${g.burialLat!.toStringAsFixed(6)},${g.burialLng!.toStringAsFixed(6)}';
  final dest = p(ordered.last);
  final way = ordered.sublist(0, ordered.length - 1).map(p).join('|');
  return 'https://www.google.com/maps/dir/?api=1&destination=$dest'
      '${way.isEmpty ? '' : '&waypoints=${Uri.encodeComponent(way)}'}';
}

class TombJourneyScreen extends StatefulWidget {
  const TombJourneyScreen({super.key});

  @override
  State<TombJourneyScreen> createState() => _TombJourneyScreenState();
}

class _TombJourneyScreenState extends State<TombJourneyScreen> {
  /// Graves visited on this trip (not saved; a new trip starts empty).
  final Set<String> _visited = {};

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final groups = tombGroups(state.genealogy.members, context.l10n);
    final all = groups.values.expand((e) => e).toList();
    final route = tombRouteUrl(all);
    final accent = AppTheme.primaryAmber;

    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(title: Text(context.l10n.genealogyTombTitle)),
      body: all.isEmpty
          ? HubEmptyState(
              icon: Icons.place_outlined,
              title: context.l10n.genealogyTombEmpty,
              subtitle: context.l10n.genealogyTombEmptyHint,
            )
          : ListView(
              physics: AppTheme.scrollPhysics,
              padding: const EdgeInsets.fromLTRB(
                  HubSpacing.md, HubSpacing.xs, HubSpacing.md, HubSpacing.xl),
              children: [
                SoftSurfaceCard(
                  padding: const EdgeInsets.all(HubSpacing.md),
                  color: AppTheme.tintSurface(context, accent),
                  boxShadow: const [],
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.l10n.genealogyTombVisited(_visited.length, all.length),
                              style: HubText.heading(context),
                            ),
                            Text(
                              context.l10n.genealogyTombSummary(groups.length, all.where((g) => g.hasBurialCoords).length),
                              style: HubText.caption(context),
                            ),
                          ],
                        ),
                      ),
                      if (route != null)
                        FilledButton.icon(
                          icon: const Icon(Icons.route_rounded, size: 18),
                          label: Text(context.l10n.genealogyTombRoute),
                          onPressed: () => launchUrl(Uri.parse(route),
                              mode: LaunchMode.externalApplication),
                        ),
                    ],
                  ),
                ),
                for (final entry in groups.entries)
                  HubSection(
                    title: entry.key,
                    child: HubListGroup(
                      children: [
                        for (final g in entry.value)
                          _GraveRow(
                            grave: g,
                            visited: _visited.contains(g.id),
                            onToggleVisited: () => setState(() {
                              _visited.contains(g.id)
                                  ? _visited.remove(g.id)
                                  : _visited.add(g.id);
                            }),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class _GraveRow extends StatelessWidget {
  final ClanMember grave;
  final bool visited;
  final VoidCallback onToggleVisited;

  const _GraveRow({
    required this.grave,
    required this.visited,
    required this.onToggleVisited,
  });

  @override
  Widget build(BuildContext context) {
    final g = grave;
    final status = graveStatusLabels[g.graveStatus];
    return HubListRow(
      icon: visited ? Icons.check_circle_rounded : Icons.local_florist_outlined,
      iconColor: visited ? HubColors.success(context).fg : AppTheme.primaryAmber,
      title: '${g.relation.isEmpty ? '' : '${g.relation} · '}${g.name}',
      subtitle: [
        if (g.deathLunarLabel != null) context.l10n.commonAnniversaryShort(g.deathLunarLabel!),
        if (g.burialNote.isNotEmpty) g.burialNote,
      ].join(' · '),
      meta: [
        if (status != null) status,
        if (g.graveStatusNote.isNotEmpty) g.graveStatusNote,
      ].join(' · '),
      onTap: () => _showGraveSheet(context, g),
      trailing: IconButton(
        tooltip: context.l10n.commonDirections,
        icon: const Icon(Icons.directions_rounded),
        onPressed: () => NativeActionsService.openGoogleMapsNavigation(
          lat: g.burialLat,
          lng: g.burialLng,
          queryLabel: g.burialPlace.isEmpty ? null : g.burialPlace,
        ),
      ),
    );
  }

  void _showGraveSheet(BuildContext context, ClanMember g) {
    final state = FamilyHubScope.of(context);
    final canEditGrave = state.canEditTreePerson(g.id);
    String status = g.graveStatus;
    final noteCtrl = TextEditingController(text: g.graveStatusNote);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(HubSpacing.md, HubSpacing.sm,
              HubSpacing.md, MediaQuery.viewInsetsOf(ctx).bottom + HubSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const HubSheetHandle(),
              HubGap.sm,
              Text(g.name, style: HubText.heading(ctx)),
              if (g.burialPlace.isNotEmpty)
                Text(g.burialPlace, style: HubText.caption(ctx)),
              HubGap.sm,
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(context.l10n.genealogyTombVisitedNow),
                value: visited,
                onChanged: (_) {
                  onToggleVisited();
                  Navigator.pop(ctx);
                },
              ),
              if (canEditGrave) ...[
                HubChoiceChips<String>(
                  label: context.l10n.genealogyGraveStatus,
                  value: status,
                  options: [
                    for (final e in graveStatusLabels.entries)
                      HubSelectOption(value: e.key, label: e.value),
                  ],
                  onChanged: (v) => setSheet(() => status = v),
                ),
                HubGap.sm,
                TextField(
                  controller: noteCtrl,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(labelText: context.l10n.genealogyGraveRepairNote),
                ),
                HubGap.md,
                FilledButton(
                  style: FilledButton.styleFrom(
                      minimumSize: const Size(double.infinity, 48)),
                  onPressed: () {
                    state.genealogy.updateMember(g.copyWith(
                      graveStatus: status,
                      graveStatusNote: noteCtrl.text.trim(),
                    ));
                    Navigator.pop(ctx);
                  },
                  child: Text(context.l10n.commonSave),
                ),
              ] else ...[
                if (graveStatusLabels[g.graveStatus] != null) ...[
                  Text(
                    context.l10n.genealogyGraveStatus,
                    style: HubText.caption(ctx),
                  ),
                  const SizedBox(height: HubSpacing.xxs),
                  Text(
                    graveStatusLabels[g.graveStatus]!,
                    style: HubText.bodySmall(ctx),
                  ),
                ],
                if (g.graveStatusNote.isNotEmpty) ...[
                  HubGap.sm,
                  Text(
                    context.l10n.genealogyGraveRepairNote,
                    style: HubText.caption(ctx),
                  ),
                  const SizedBox(height: HubSpacing.xxs),
                  Text(
                    g.graveStatusNote,
                    style: HubText.bodySmall(ctx),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
