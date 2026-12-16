import 'package:flutter/material.dart';

import '../l10n/app_locale.dart';
import '../theme/app_theme.dart';
import 'hub_components.dart';

/// One labelled line of a detail sheet. [onTap] makes it a link
/// (e.g. a person's name opens their profile).
class HubDetailLine {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;

  const HubDetailLine(this.icon, this.label, this.value, {this.onTap});
}

/// The one way to look at an item before changing it: header, facts,
/// an optional main action, then Sửa and Xoá at the bottom.
///
/// [onEdit] and [onDelete] run after the sheet closes, with the caller's
/// context. Leave them null when the viewer may not change the item.
Future<void> showHubDetailSheet(
  BuildContext context, {
  required IconData icon,
  required Color accent,
  required String title,
  String? subtitle,
  List<String> tags = const [],
  List<HubDetailLine> lines = const [],
  String? note,
  String? primaryLabel,
  IconData? primaryIcon,
  VoidCallback? onPrimary,
  String? secondaryLabel,
  IconData? secondaryIcon,
  VoidCallback? onSecondary,
  VoidCallback? onEdit,
  VoidCallback? onDelete,
  String? deleteLabel,
}) {
  return showHubAdaptiveSheet<void>(
    context: context,
    dialogMaxWidth: 520,
    sheetMaxWidth: HubBreakpoints.maxFormWidth,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => HubDetailSheetContent(
      icon: icon,
      accent: accent,
      title: title,
      subtitle: subtitle,
      tags: tags,
      lines: lines,
      note: note,
      primaryLabel: primaryLabel,
      primaryIcon: primaryIcon,
      onPrimary: onPrimary,
      secondaryLabel: secondaryLabel,
      secondaryIcon: secondaryIcon,
      onSecondary: onSecondary,
      onEdit: onEdit,
      onDelete: onDelete,
      deleteLabel: deleteLabel,
    ),
  );
}

class HubDetailSheetContent extends StatelessWidget {
  final IconData icon;
  final Color accent;
  final String title;
  final String? subtitle;
  final List<String> tags;
  final List<HubDetailLine> lines;
  final String? note;
  final String? primaryLabel;
  final IconData? primaryIcon;
  final VoidCallback? onPrimary;
  final String? secondaryLabel;
  final IconData? secondaryIcon;
  final VoidCallback? onSecondary;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final String? deleteLabel;

  const HubDetailSheetContent({
    super.key,
    required this.icon,
    required this.accent,
    required this.title,
    this.subtitle,
    this.tags = const [],
    this.lines = const [],
    this.note,
    this.primaryLabel,
    this.primaryIcon,
    this.onPrimary,
    this.secondaryLabel,
    this.secondaryIcon,
    this.onSecondary,
    this.onEdit,
    this.onDelete,
    this.deleteLabel,
  });

  @override
  Widget build(BuildContext sheetCtx) {
    final isDialog = sheetCtx.hubUsesDialogOverlay;
    final muted = AppTheme.muted(sheetCtx);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(sheetCtx).height * 0.9,
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          HubSpacing.md,
          isDialog ? HubSpacing.md : HubSpacing.sm,
          HubSpacing.md,
          HubSpacing.lg,
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!isDialog) ...[
                const HubSheetHandle(),
                HubGap.md,
              ],
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SoftIconBadge(icon: icon, color: accent, size: 44),
                  HubGap.sm,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: HubText.heading(sheetCtx)),
                        if (subtitle != null && subtitle!.isNotEmpty) ...[
                          HubGap.xxs,
                          Text(
                            subtitle!,
                            style: HubText.bodySmall(sheetCtx)
                                .copyWith(color: muted),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (isDialog)
                    CloseButton(onPressed: () => Navigator.of(sheetCtx).pop()),
                ],
              ),
              if (tags.isNotEmpty) ...[
                HubGap.sm,
                Wrap(
                  spacing: HubSpacing.xs,
                  runSpacing: HubSpacing.xs,
                  children: [
                    for (final t in tags)
                      StatusPill(
                        label: t,
                        backgroundColor:
                            AppTheme.tintSurface(sheetCtx, accent),
                        textColor: AppTheme.accentText(sheetCtx, accent),
                      ),
                  ],
                ),
              ],
              if (lines.isNotEmpty) ...[
                HubGap.sm,
                for (final l in lines) _DetailLineRow(line: l),
              ],
              if (note != null && note!.trim().isNotEmpty) ...[
                HubGap.sm,
                Container(
                  padding: const EdgeInsets.all(HubSpacing.sm),
                  decoration: BoxDecoration(
                    color: AppTheme.subtleBg(sheetCtx),
                    borderRadius: HubRadius.smAll,
                  ),
                  child: Text(
                    note!.trim(),
                    style: HubText.bodySmall(sheetCtx)
                        .copyWith(color: AppTheme.ink(sheetCtx), height: 1.45),
                  ),
                ),
              ],
              if (primaryLabel != null && onPrimary != null) ...[
                HubGap.md,
                HubButton(
                  label: primaryLabel!,
                  icon: primaryIcon,
                  expand: true,
                  size: HubButtonSize.lg,
                  onPressed: () {
                    HubHaptics.light();
                    Navigator.pop(sheetCtx);
                    onPrimary!();
                  },
                ),
              ],
              if (secondaryLabel != null && onSecondary != null) ...[
                HubGap.sm,
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 48)),
                  icon: Icon(secondaryIcon ?? Icons.arrow_forward_rounded, size: 18),
                  label: hubButtonLabel(secondaryLabel!),
                  onPressed: () {
                    Navigator.pop(sheetCtx);
                    onSecondary!();
                  },
                ),
              ],
              if (onEdit != null || onDelete != null) ...[
                HubGap.sm,
                Row(
                  children: [
                    if (onEdit != null)
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: hubButtonLabel(sheetCtx.l10n.commonEdit),
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            onEdit!();
                          },
                        ),
                      ),
                    if (onEdit != null && onDelete != null) HubGap.xs,
                    if (onDelete != null)
                      Expanded(
                        child: OutlinedButton.icon(
                          style: hubDangerOutlinedStyle(sheetCtx),
                          icon: const Icon(Icons.delete_outline_rounded,
                              size: 18),
                          label: hubButtonLabel(deleteLabel ?? sheetCtx.l10n.commonDelete),
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            onDelete!();
                          },
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailLineRow extends StatelessWidget {
  final HubDetailLine line;
  const _DetailLineRow({required this.line});

  @override
  Widget build(BuildContext context) {
    final link = line.onTap != null;
    final primary = Theme.of(context).colorScheme.primary;
    return InkWell(
      onTap: line.onTap,
      borderRadius: HubRadius.xsAll,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: HubSpacing.xs),
        child: Row(
          children: [
            Icon(line.icon, size: 20, color: AppTheme.muted(context)),
            HubGap.sm,
            SizedBox(
              width: 96,
              child: Text(line.label, style: HubText.caption(context)),
            ),
            Expanded(
              child: Text(
                line.value,
                style: HubText.bodySmall(context).copyWith(
                  fontWeight: FontWeight.w600,
                  color: link
                      ? AppTheme.accentText(context, primary)
                      : AppTheme.ink(context),
                ),
              ),
            ),
            if (link)
              Icon(Icons.chevron_right_rounded,
                  size: 18, color: AppTheme.muted(context)),
          ],
        ),
      ),
    );
  }
}
