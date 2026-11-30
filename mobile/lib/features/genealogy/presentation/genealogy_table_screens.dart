import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_detail_sheet.dart';
import '../data/genealogy_state.dart';
import '../data/genealogy_table.dart';

/// Shares the tree as a CSV file that Excel and Google Sheets open.
Future<void> exportGenealogyToExcel(BuildContext context, GenealogyState state) async {
  final csv = exportGenealogyCsv(state);
  final dir = await getApplicationDocumentsDirectory();
  final path = p.join(dir.path, 'gia_pha.csv');
  await File(path).writeAsBytes(utf8.encode(csv), flush: true);
  await SharePlus.instance.share(ShareParams(
    files: [XFile(path, mimeType: 'text/csv')],
    subject: 'Gia phả (mở bằng Excel)',
  ));
}

/// Paste cells copied from Excel / Google Sheets (or CSV text) to add
/// many people at once.
void openGenealogyImport(BuildContext context, GenealogyState state) {
  final ctrl = TextEditingController();
  GenealogyImportResult? preview;
  openFullScreenForm(
    context: context,
    title: 'Nhập từ Excel',
    saveLabel: 'Thêm vào cây',
    accentColor: AppTheme.primaryAmber,
    onSave: (pageCtx, _) {
      if (ctrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, 'Dán bảng vào ô trước.');
        return false;
      }
      final r = importGenealogyTable(state, ctrl.text);
      showHubSnackBar(
        pageCtx,
        'Đã thêm ${r.added} người${r.skipped > 0 ? ', bỏ qua ${r.skipped} người đã có' : ''}'
        '${r.problems.isNotEmpty ? '. ${r.problems.length} dòng chưa thêm được.' : '.'}',
      );
      return r.added > 0 || r.problems.isEmpty;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: 'Cách làm',
        children: [
          Text(
            '1. Bấm "Chép mẫu" rồi dán vào Excel hoặc Google Sheets để có đủ cột.\n'
            '2. Điền mỗi người một dòng. "Mã" là số tự đặt (1, 2, 3…); "Mã cha" ghi mã hoặc họ tên người cha.\n'
            '3. Chọn cả bảng (cả dòng tiêu đề), chép, rồi dán vào ô dưới.',
            style: HubText.bodySmall(ctx),
          ),
          HubGap.sm,
          OutlinedButton.icon(
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: hubButtonLabel('Chép mẫu'),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(
                text: '${genealogyTableColumns.join('\t')}\n'
                    '1\tNguyễn Văn A\tNam\t1\tChi 1\t\t\t\t1920\t1990\t15/3\t\t\n'
                    '2\tNguyễn Văn B\tNam\t2\tChi 1\t1\t\t1\t1950\t\t\t\t\n',
              ));
              if (ctx.mounted) showHubSnackBar(ctx, 'Đã chép mẫu, dán vào Excel.');
            },
          ),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: 'Dán bảng',
        children: [
          TextField(
            controller: ctrl,
            minLines: 6,
            maxLines: 14,
            style: const TextStyle(fontSize: HubFontSize.small),
            onChanged: (_) => setForm(() {
              preview = ctrl.text.trim().isEmpty ? null : importGenealogyTable(state, ctrl.text, dryRun: true);
            }),
            decoration: const InputDecoration(labelText: 'Dán ở đây', alignLabelWithHint: true),
          ),
          if (preview != null) ...[
            HubGap.sm,
            Text(
              'Sẽ thêm ${preview!.added} người'
              '${preview!.skipped > 0 ? ', bỏ qua ${preview!.skipped} người đã có' : ''}.',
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
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
}

/// Who changed the tree, newest first.
void showTreeHistory(BuildContext context, GenealogyState state) {
  final list = state.history.take(60).toList();
  showHubDetailSheet(
    context,
    icon: Icons.history_rounded,
    accent: AppTheme.primaryAmber,
    title: 'Lịch sử sửa gia phả',
    subtitle: list.isEmpty ? 'Chưa có thay đổi nào.' : '${state.history.length} thay đổi',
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

/// The last changes to one person, as lines for a detail view.
List<String> personHistoryLines(GenealogyState state, String personId) => [
      for (final e in state.historyOf(personId).take(5))
        '${e.actionLabel}${e.detail.isNotEmpty ? ' ${e.detail}' : ''} · ${e.byName.isNotEmpty ? '${e.byName} · ' : ''}${_when(e.atIso)}',
    ];
