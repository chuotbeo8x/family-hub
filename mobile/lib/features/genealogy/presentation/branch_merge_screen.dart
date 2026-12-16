import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/l10n/app_locale.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_select.dart';
import '../data/branch_merge.dart';

// DEC-004 screens: send my branch as a code, and graft a received branch
// through a shared anchor person with a 3-colour preview.

/// Admin of a side branch: pick the branch root and share the code.
Future<void> shareBranchForMerge(BuildContext context) async {
  final state = FamilyHubScope.of(context);
  if (!state.canEditWholeTree) return;
  final g = state.genealogy;
  if (g.members.isEmpty) return;
  final minGen =
      g.members.map((m) => m.generation).reduce((a, b) => a < b ? a : b);
  final root = await showHubSelectSheet<String>(
    context: context,
    title: context.l10n.genealogyMergeSendFrom,
    selectedValue: g.members.firstWhere((m) => m.generation == minGen).id,
    options: [
      for (final m in g.members.where((m) => m.side != 'SPOUSE'))
        HubSelectOption<String>(
          value: m.id,
          label: m.name,
          subtitle: context.l10n.commonGeneration(m.generation),
          icon: Icons.account_tree_outlined,
        ),
    ],
  );
  if (root?.value == null || !context.mounted) return;
  final code = exportBranch(
    g,
    root!.value!,
    senderId: state.actorPersonIdFor(AppSpace.clan),
    senderName: state.actingDisplayName,
    clanName: state.spaceTitleFor(AppSpace.clan),
    includePhone: (m) => m.shareContactWithClan && state.canSeeContactOf(m.id),
  );
  await NativeActionsService.shareTextContent(
    subject: context.l10n.genealogyMergeShareSubject,
    text: code,
  );
}

Future<void> openBranchMerge(BuildContext context) {
  if (!FamilyHubScope.of(context).canEditWholeTree) {
    return Future<void>.value();
  }
  return Navigator.of(context).push(
    HubPageRoute<void>(builder: (_) => const BranchMergeScreen()),
  );
}

class BranchMergeScreen extends StatefulWidget {
  const BranchMergeScreen({super.key});

  @override
  State<BranchMergeScreen> createState() => _BranchMergeScreenState();
}

class _BranchMergeScreenState extends State<BranchMergeScreen> {
  final _codeCtrl = TextEditingController();
  BranchPackage? _pkg;
  String? _anchorIn;
  String? _anchorMine;
  MergePlan? _plan;
  final Map<String, bool> _choices = {};
  String? _error;

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  void _readCode(FamilyHubState state) {
    final pkg = parseBranch(_codeCtrl.text);
    if (pkg == null) {
      setState(() => _error = context.l10n.genealogyMergeBadCode);
      return;
    }
    final suggestions = suggestAnchors(pkg, state.genealogy);
    setState(() {
      _error = null;
      _pkg = pkg;
      _anchorIn = suggestions.isEmpty ? pkg.rootId : suggestions.first.incoming.id;
      _anchorMine = suggestions.isEmpty ? null : suggestions.first.mine.id;
      _plan = null;
      _choices.clear();
    });
  }

  void _preview(FamilyHubState state) {
    if (_pkg == null || _anchorIn == null || _anchorMine == null) return;
    setState(() {
      _plan = planMerge(_pkg!, _anchorIn!, state.genealogy, _anchorMine!);
      _choices.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final g = state.genealogy;
    final plan = _plan;
    final unanswered = plan == null
        ? 0
        : plan.items
            .where((i) =>
                i.kind == MergeKind.conflict &&
                !_choices.containsKey(i.incoming.id))
            .length;

    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(title: Text(context.l10n.genealogyMergeTitle)),
      body: ListView(
        physics: AppTheme.scrollPhysics,
        padding: const EdgeInsets.fromLTRB(
            HubSpacing.md, HubSpacing.xs, HubSpacing.md, HubSpacing.xl),
        children: [
          // 1. Code
          HubFormSection(
            title: context.l10n.genealogyMergeStep1,
            children: [
              TextField(
                controller: _codeCtrl,
                minLines: 2,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: context.l10n.genealogyMergeCode,
                  errorText: _error,
                  suffixIcon: IconButton(
                    tooltip: context.l10n.commonPaste,
                    icon: const Icon(Icons.content_paste_rounded),
                    onPressed: () async {
                      final data = await Clipboard.getData('text/plain');
                      if (data?.text != null) _codeCtrl.text = data!.text!;
                    },
                  ),
                ),
              ),
              HubGap.xs,
              OutlinedButton(
                onPressed: () => _readCode(state),
                child: Text(context.l10n.genealogyMergeReadCode),
              ),
            ],
          ),
          if (_pkg != null) ...[
            HubGap.md,
            // 2. Anchor
            HubFormSection(
              title: context.l10n.genealogyMergeStep2,
              children: [
                Text(
                  context.l10n.genealogyMergeBranchOf(_pkg!.senderName, _pkg!.members.length),
                  style: HubText.bodySmall(context),
                ),
                HubGap.sm,
                HubSelectField<String>(
                  label: context.l10n.genealogyMergeInIncoming,
                  value: _anchorIn,
                  enableSearch: true,
                  options: [
                    for (final m in _pkg!.members)
                      HubSelectOption(
                          value: m.id,
                          label: m.name,
                          subtitle: context.l10n.commonGeneration(m.generation)),
                  ],
                  onChanged: (v) => setState(() {
                    _anchorIn = v;
                    _plan = null;
                  }),
                ),
                HubGap.sm,
                HubSelectField<String>(
                  label: context.l10n.genealogyMergeIsMine,
                  value: _anchorMine,
                  enableSearch: true,
                  options: [
                    for (final m in g.members)
                      HubSelectOption(
                          value: m.id,
                          label: m.name,
                          subtitle: '${context.l10n.commonGeneration(m.generation)} · ${m.branch}'),
                  ],
                  onChanged: (v) => setState(() {
                    _anchorMine = v;
                    _plan = null;
                  }),
                ),
                HubGap.xs,
                FilledButton(
                  onPressed: _anchorIn != null && _anchorMine != null
                      ? () => _preview(state)
                      : null,
                  child: Text(context.l10n.commonPreview),
                ),
              ],
            ),
          ],
          if (plan != null) ...[
            HubGap.md,
            Text(context.l10n.genealogyMergeStep3, style: HubText.heading(context)),
            HubGap.xs,
            Wrap(
              spacing: HubSpacing.xs,
              runSpacing: HubSpacing.xs,
              children: [
                _CountPill(
                    label: context.l10n.genealogyMergeAddCount(plan.count(MergeKind.add)),
                    role: HubColors.success(context)),
                _CountPill(
                    label: context.l10n.genealogyMergeMergeCount(plan.count(MergeKind.merge)),
                    role: HubColors.warning(context)),
                _CountPill(
                    label: context.l10n.genealogyMergeConflictCount(plan.count(MergeKind.conflict)),
                    role: HubColors.danger(context)),
                if (plan.skipped > 0)
                  Text(context.l10n.genealogyMergeSkipped(plan.skipped),
                      style: HubText.caption(context)),
              ],
            ),
            HubGap.sm,
            for (final item in plan.items) ...[
              _MergeItemCard(
                item: item,
                choice: _choices[item.incoming.id],
                onChoose: (same) =>
                    setState(() => _choices[item.incoming.id] = same),
              ),
              HubGap.xs,
            ],
            HubGap.sm,
            FilledButton.icon(
              style: FilledButton.styleFrom(
                  minimumSize: const Size(double.infinity, 50)),
              icon: const Icon(Icons.call_merge_rounded),
              label: Text(unanswered > 0
                  ? context.l10n.genealogyMergeUnanswered(unanswered)
                  : context.l10n.genealogyMergeStep4),
              onPressed: unanswered > 0
                  ? null
                  : () {
                      final summary = state.applyBranchMerge(plan, _choices);
                      if (summary == null) return;
                      showHubSnackBar(context,
                          context.l10n.genealogyMergeDone(summary),
                          icon: Icons.check_rounded);
                      Navigator.pop(context);
                    },
            ),
          ],
        ],
      ),
    );
  }
}

class _CountPill extends StatelessWidget {
  final String label;
  final HubColorRole role;
  const _CountPill({required this.label, required this.role});

  @override
  Widget build(BuildContext context) => StatusPill(
        label: label,
        backgroundColor: role.tint,
        textColor: role.onTint,
      );
}

class _MergeItemCard extends StatelessWidget {
  final MergeItem item;
  final bool? choice;
  final ValueChanged<bool> onChoose;

  const _MergeItemCard({
    required this.item,
    required this.choice,
    required this.onChoose,
  });

  @override
  Widget build(BuildContext context) {
    final role = switch (item.kind) {
      MergeKind.add => HubColors.success(context),
      MergeKind.merge => HubColors.warning(context),
      MergeKind.conflict => HubColors.danger(context),
    };
    final inc = item.incoming;
    final label = switch (item.kind) {
      MergeKind.add => context.l10n.genealogyMergeAdd,
      MergeKind.merge => context.l10n.genealogyMergeWith(item.match?.name ?? ''),
      MergeKind.conflict => item.reason,
    };
    return SoftSurfaceCard(
      padding: const EdgeInsets.all(HubSpacing.sm),
      role: role,
      boxShadow: const [],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${inc.name} · ${context.l10n.commonGeneration(inc.generation)}'
            '${inc.birthYear == null ? '' : ' · ${inc.birthYear}'}',
            style: HubText.title(context)
                .copyWith(fontWeight: FontWeight.w700, color: role.onTint),
          ),
          Text(label,
              style: HubText.bodySmall(context).copyWith(color: role.onTint)),
          if (item.kind == MergeKind.conflict) ...[
            HubGap.xs,
            Row(
              children: [
                for (final (same, text) in [
                  (true, context.l10n.genealogyMergeSamePerson),
                  (false, context.l10n.genealogyMergeDifferentPerson),
                ]) ...[
                  if (!same) HubGap.xs,
                  Expanded(
                    child: choice == same
                        ? FilledButton(
                            onPressed: () => onChoose(same),
                            child: hubButtonLabel(text),
                          )
                        : OutlinedButton(
                            onPressed: () => onChoose(same),
                            child: hubButtonLabel(text),
                          ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// "Lần ghép gần đây" with Hoàn tác (clan settings).
class RecentMergesSection extends StatelessWidget {
  const RecentMergesSection({super.key});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final merges = state.recentMerges;
    if (merges.isEmpty) return const SizedBox.shrink();
    return HubSection(
      title: context.l10n.genealogyMergeRecent,
      child: HubListGroup(
        children: [
          for (final m in merges)
            HubListRow(
              icon: Icons.call_merge_rounded,
              title: m.summary,
              subtitle:
                  '${m.at.day}/${m.at.month}/${m.at.year} · ${context.l10n.genealogyMergeUndoUntil('${m.at.add(const Duration(days: 30)).day}/${m.at.add(const Duration(days: 30)).month}')}',
              trailing: TextButton(
                onPressed: () async {
                  final ok = await showHubDialog(
                    context: context,
                    title: context.l10n.genealogyMergeUndoTitle,
                    message:
                        context.l10n.genealogyMergeUndoMessage,
                    confirmLabel: context.l10n.commonUndo,
                    cancelLabel: context.l10n.commonKeep,
                    danger: true,
                  );
                  if (ok) state.undoBranchMerge(m.id);
                },
                child: Text(context.l10n.commonUndo),
              ),
            ),
        ],
      ),
    );
  }
}
