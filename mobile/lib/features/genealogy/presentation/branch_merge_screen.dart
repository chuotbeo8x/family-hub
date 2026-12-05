import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
  final g = state.genealogy;
  if (g.members.isEmpty) return;
  final minGen =
      g.members.map((m) => m.generation).reduce((a, b) => a < b ? a : b);
  final root = await showHubSelectSheet<String>(
    context: context,
    title: 'Gửi nhánh từ người nào',
    selectedValue: g.members.firstWhere((m) => m.generation == minGen).id,
    options: [
      for (final m in g.members.where((m) => m.side != 'SPOUSE'))
        HubSelectOption<String>(
          value: m.id,
          label: m.name,
          subtitle: 'Đời ${m.generation}',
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
  );
  await NativeActionsService.shareTextContent(
    subject: 'Mã ghép nhánh gia phả',
    text: code,
  );
}

Future<void> openBranchMerge(BuildContext context) {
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
      setState(() => _error = 'Mã không đúng. Dán nguyên đoạn mã nhận được.');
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
      appBar: AppBar(title: const Text('Ghép nhánh')),
      body: ListView(
        physics: AppTheme.scrollPhysics,
        padding: const EdgeInsets.fromLTRB(
            HubSpacing.md, HubSpacing.xs, HubSpacing.md, HubSpacing.xl),
        children: [
          // 1. Code
          HubFormSection(
            title: '1. Dán mã nhánh',
            children: [
              TextField(
                controller: _codeCtrl,
                minLines: 2,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: 'Mã ghép nhánh',
                  errorText: _error,
                  suffixIcon: IconButton(
                    tooltip: 'Dán',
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
                child: const Text('Đọc mã'),
              ),
            ],
          ),
          if (_pkg != null) ...[
            HubGap.md,
            // 2. Anchor
            HubFormSection(
              title: '2. Người neo chung',
              children: [
                Text(
                  'Nhánh của ${_pkg!.senderName}: ${_pkg!.members.length} người.',
                  style: HubText.bodySmall(context),
                ),
                HubGap.sm,
                HubSelectField<String>(
                  label: 'Trong nhánh gửi tới',
                  value: _anchorIn,
                  enableSearch: true,
                  options: [
                    for (final m in _pkg!.members)
                      HubSelectOption(
                          value: m.id,
                          label: m.name,
                          subtitle: 'Đời ${m.generation}'),
                  ],
                  onChanged: (v) => setState(() {
                    _anchorIn = v;
                    _plan = null;
                  }),
                ),
                HubGap.sm,
                HubSelectField<String>(
                  label: 'Là người này trên cây của mình',
                  value: _anchorMine,
                  enableSearch: true,
                  options: [
                    for (final m in g.members)
                      HubSelectOption(
                          value: m.id,
                          label: m.name,
                          subtitle: 'Đời ${m.generation} · ${m.branch}'),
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
                  child: const Text('Xem trước'),
                ),
              ],
            ),
          ],
          if (plan != null) ...[
            HubGap.md,
            Text('3. Xem trước', style: HubText.heading(context)),
            HubGap.xs,
            Wrap(
              spacing: HubSpacing.xs,
              runSpacing: HubSpacing.xs,
              children: [
                _CountPill(
                    label: 'Thêm mới ${plan.count(MergeKind.add)}',
                    role: HubColors.success(context)),
                _CountPill(
                    label: 'Gộp ${plan.count(MergeKind.merge)}',
                    role: HubColors.warning(context)),
                _CountPill(
                    label: 'Cần chọn ${plan.count(MergeKind.conflict)}',
                    role: HubColors.danger(context)),
                if (plan.skipped > 0)
                  Text('Bỏ qua ${plan.skipped} người ngoài nhánh',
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
                  ? 'Còn $unanswered mục cần chọn'
                  : '4. Ghép vào cây'),
              onPressed: unanswered > 0
                  ? null
                  : () {
                      final summary = state.applyBranchMerge(plan, _choices);
                      if (summary == null) return;
                      showHubSnackBar(context,
                          '$summary. Hoàn tác trong 30 ngày ở Cài đặt dòng họ.',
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
      MergeKind.add => 'Thêm mới',
      MergeKind.merge => 'Gộp với ${item.match?.name ?? ''}',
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
            '${inc.name} · Đời ${inc.generation}'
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
                for (final (same, text) in const [
                  (true, 'Cùng người, gộp'),
                  (false, 'Khác người, thêm mới'),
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
      title: 'Lần ghép gần đây',
      child: HubListGroup(
        children: [
          for (final m in merges)
            HubListRow(
              icon: Icons.call_merge_rounded,
              title: m.summary,
              subtitle:
                  '${m.at.day}/${m.at.month}/${m.at.year} · hoàn tác được tới ${m.at.add(const Duration(days: 30)).day}/${m.at.add(const Duration(days: 30)).month}',
              trailing: TextButton(
                onPressed: () async {
                  final ok = await showHubDialog(
                    context: context,
                    title: 'Hoàn tác lần ghép này?',
                    message:
                        'Cây trở về như trước khi ghép. Mọi sửa đổi trên cây sau lần ghép này cũng mất.',
                    confirmLabel: 'Hoàn tác',
                    cancelLabel: 'Giữ lại',
                    danger: true,
                  );
                  if (ok) state.undoBranchMerge(m.id);
                },
                child: const Text('Hoàn tác'),
              ),
            ),
        ],
      ),
    );
  }
}
