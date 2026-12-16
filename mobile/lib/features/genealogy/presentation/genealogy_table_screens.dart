import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/l10n/app_locale.dart';
import '../../../core/services/platform_file_share.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_detail_sheet.dart';
import '../data/genealogy_state.dart';
import '../data/genealogy_table.dart';
import '../../../core/utils/date_format.dart';

/// Shares or downloads the tree as a CSV file that Excel and Google Sheets open.
Future<void> exportGenealogyToExcel(BuildContext context, GenealogyState state,
    {String clanSide = ''}) async {
  final csv = exportGenealogyCsv(state, clanSide: clanSide);
  await PlatformFileShare.shareGeneratedFile(
    bytes: Uint8List.fromList(utf8.encode(csv)),
    fileName: 'gia_pha.csv',
    mimeType: 'text/csv',
    subject: context.l10n.genealogyExportSubject,
  );
}

/// Paste cells copied from Excel / Google Sheets (or CSV text) to add
/// many people at once.
void openGenealogyImport(
  BuildContext context,
  GenealogyState state, {
  String clanSide = '',
}) {
  if (!(FamilyHubScope.maybeOf(context)?.canEditWholeTree ?? true)) return;
  final ctrl = TextEditingController();
  GenealogyImportResult? preview;
  openFullScreenForm(
    context: context,
    title: context.l10n.genealogyImportTitle,
    saveLabel: context.l10n.genealogyImportSave,
    accentColor: AppTheme.primaryAmber,
    onSave: (pageCtx, _) {
      if (ctrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, context.l10n.genealogyImportPasteFirst);
        return false;
      }
      final r = importGenealogyTable(state, ctrl.text, clanSide: clanSide);
      showHubSnackBar(
        pageCtx,
        [
          context.l10n.genealogyImportAdded(r.added),
          if (r.skipped > 0) context.l10n.genealogyImportSkipped(r.skipped),
          if (r.problems.isNotEmpty) context.l10n.genealogyImportProblems(r.problems.length),
        ].join(' '),
      );
      return r.added > 0 || r.problems.isEmpty;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: context.l10n.genealogyImportHowTo,
        children: [
          Text(
            context.l10n.genealogyImportSteps,
            style: HubText.bodySmall(ctx),
          ),
          HubGap.sm,
          OutlinedButton.icon(
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: hubButtonLabel(context.l10n.genealogyImportCopyTemplate),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(
                text: '${genealogyTableColumns.join('\t')}\n'
                    '1\tNguyễn Văn A\tNam\t1\tChi 1\t\t\t\t1920\t1990\t15/3\t\t\n' // l10n-ignore: sample import format
                    '2\tNguyễn Văn B\tNam\t2\tChi 1\t1\t\t1\t1950\t\t\t\t\n', // l10n-ignore: sample import format
              ));
              if (ctx.mounted) showHubSnackBar(ctx, context.l10n.genealogyImportTemplateCopied);
            },
          ),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: context.l10n.genealogyImportPasteSection,
        children: [
          TextField(
            controller: ctrl,
            minLines: 6,
            maxLines: 14,
            style: const TextStyle(fontSize: HubFontSize.small),
            onChanged: (_) => setForm(() {
              preview = ctrl.text.trim().isEmpty ? null : importGenealogyTable(state, ctrl.text, dryRun: true);
            }),
            decoration: InputDecoration(labelText: context.l10n.genealogyImportPasteHere, alignLabelWithHint: true),
          ),
          if (preview != null) ...[
            HubGap.sm,
            Text(
              [
                context.l10n.genealogyImportWillAdd(preview!.added),
                if (preview!.skipped > 0) context.l10n.genealogyImportSkipped(preview!.skipped),
              ].join(' '),
              style: HubText.bodySmall(ctx).copyWith(fontWeight: FontWeight.w700),
            ),
            for (final pr in preview!.problems.take(5))
              Text(pr, style: HubText.caption(ctx).copyWith(color: HubColors.danger(ctx).fg)),
          ],
        ],
      ),
    ],
  );
}

String _when(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return '';
  return '${formatDdMmYyyy(d)} ${formatHhMm(d.hour, d.minute)}';
}

/// Who changed the tree, newest first.
void showTreeHistory(BuildContext context, GenealogyState state) {
  final list = state.history.take(60).toList();
  showHubDetailSheet(
    context,
    icon: Icons.history_rounded,
    accent: AppTheme.primaryAmber,
    title: context.l10n.genealogyTreeHistoryTitle,
    subtitle: list.isEmpty ? context.l10n.genealogyNoChanges : context.l10n.genealogyChangeCount(state.history.length),
    lines: [
      for (final e in list)
        HubDetailLine(
          e.action == 'remove'
              ? Icons.person_remove_outlined
              : (e.action == 'add' ? Icons.person_add_alt_outlined : Icons.edit_outlined),
          '${e.actionLabel} ${e.personName}',
          [
            if (e.byName.isNotEmpty) e.byName,
            _when(e.atIso),
            if (e.detail.isNotEmpty) e.detail,
          ].join(' · '),
        ),
    ],
  );
}

/// Lịch sử một người, gộp các lần sửa giống nhau (cùng việc, cùng người
/// sửa, cùng ngày) thành một dòng "· N lần". Mới nhất trước.
List<({TreeEdit last, int count})> groupedPersonHistory(
  GenealogyState state,
  String personId,
) {
  final out = <({TreeEdit last, int count})>[];
  String key(TreeEdit e) =>
      '${e.action}|${e.actionLabel}|${e.detail}|${e.byName}|${e.atIso.length >= 10 ? e.atIso.substring(0, 10) : e.atIso}';
  for (final e in state.historyOf(personId)) {
    if (out.isNotEmpty && key(out.last.last) == key(e)) {
      out[out.length - 1] = (last: out.last.last, count: out.last.count + 1);
    } else {
      out.add((last: e, count: 1));
    }
  }
  return out;
}

String _editLabel(TreeEdit e) =>
    '${e.actionLabel}${e.detail.isNotEmpty ? ' ${e.detail}' : ''}';

/// Toàn bộ lịch sử sửa của một người (mở từ dòng "Sửa lần cuối").
void showPersonHistory(
  BuildContext context,
  GenealogyState state,
  String personId,
  String personName,
) {
  final groups = groupedPersonHistory(state, personId);
  final total = state.historyOf(personId).length;
  showHubDetailSheet(
    context,
    icon: Icons.history_rounded,
    accent: AppTheme.primaryAmber,
    title: context.l10n.genealogyPersonHistoryTitle,
    subtitle: '$personName · ${context.l10n.genealogyChangeCount(total)}',
    lines: [
      for (final g in groups)
        HubDetailLine(
          g.last.action == 'remove'
              ? Icons.person_remove_outlined
              : (g.last.action == 'add'
                  ? Icons.person_add_alt_outlined
                  : Icons.edit_outlined),
          '${_editLabel(g.last)}${g.count > 1 ? ' · ${context.l10n.genealogyTimes(g.count)}' : ''}',
          [
            if (g.last.byName.isNotEmpty) g.last.byName,
            _when(g.last.atIso),
          ].join(' · '),
        ),
    ],
  );
}

/// Một dòng gọn trong chi tiết người: lần sửa cuối, bấm để xem hết.
class PersonHistoryRow extends StatelessWidget {
  const PersonHistoryRow({
    super.key,
    required this.state,
    required this.personId,
    required this.personName,
  });

  final GenealogyState state;
  final String personId;
  final String personName;

  @override
  Widget build(BuildContext context) {
    final all = state.historyOf(personId);
    if (all.isEmpty) return const SizedBox.shrink();
    final last = all.first;
    final muted = AppTheme.muted(context);
    return HubClickable(
      borderRadius: HubRadius.smAll,
      onTap: () => showPersonHistory(context, state, personId, personName),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: HubSpacing.xs),
        child: Row(
          children: [
            Icon(Icons.history_rounded, size: 18, color: muted),
            const SizedBox(width: HubSpacing.xs),
            Expanded(
              child: Text(
                '${context.l10n.genealogyLastEdited(_when(last.atIso))}'
                '${last.byName.isNotEmpty ? ' · ${last.byName}' : ''}',
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: HubFontSize.caption, color: muted),
              ),
            ),
            const SizedBox(width: HubSpacing.xs),
            Text(
              context.l10n.genealogyHistoryCount(all.length),
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: HubFontSize.caption,
                fontWeight: FontWeight.w700,
                color: AppTheme.accentText(context, AppTheme.primaryEmerald),
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: muted),
          ],
        ),
      ),
    );
  }
}
