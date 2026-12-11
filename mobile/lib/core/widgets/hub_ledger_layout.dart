// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_locale.dart';
import '../theme/app_theme.dart';
import 'hub_adaptive.dart';

/// Khung sổ sách trên máy tính (từ 840px): thanh trên cùng, cột giữa là danh sách
/// và khung phải cố định (tổng quan hoặc chi tiết). Dùng cho Thu chi và Vay nợ.
///
/// Không dùng [VerticalDivider] để không lẫn với khung chia 2 cột của Sổ tay.
class HubLedgerLayout extends StatelessWidget {
  final Widget topBar;
  final Widget center;
  final Widget? panel;
  final double availableWidth;

  const HubLedgerLayout({
    super.key,
    required this.topBar,
    required this.center,
    required this.availableWidth,
    this.panel,
  });

  static const panelKey = ValueKey('hub-ledger-panel');

  /// Khung phải chỉ hiện khi cột giữa còn đủ rộng (ít nhất ~340px).
  static bool showsPanel(double width) => width >= 700;

  /// 360px, hoặc 320px khi vùng chứa hẹp hơn 1000px.
  static double panelWidthFor(double width) => width < 1000 ? 320 : 360;

  @override
  Widget build(BuildContext context) {
    final divider = AppTheme.divider(context);
    final panelWidth = panelWidthFor(availableWidth);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: divider)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              HubSpacing.lg,
              HubSpacing.sm,
              HubSpacing.lg,
              HubSpacing.sm,
            ),
            child: topBar,
          ),
        ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: HubLayoutScope(
                  availableWidth: panel == null
                      ? availableWidth
                      : availableWidth - panelWidth,
                  child: center,
                ),
              ),
              if (panel != null)
                Container(
                  key: panelKey,
                  width: panelWidth,
                  decoration: BoxDecoration(
                    border: Border(left: BorderSide(color: divider)),
                  ),
                  child: HubLayoutScope(
                    availableWidth: panelWidth,
                    child: panel!,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Số tóm tắt trên thanh trên cùng (nhãn nhỏ + số tiền đậm).
class HubLedgerStat extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;

  const HubLedgerStat({
    super.key,
    required this.label,
    required this.value,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          softWrap: false,
          style: TextStyle(
            fontSize: HubFontSize.caption,
            color: AppTheme.muted(context),
          ),
        ),
        Text(
          value,
          maxLines: 1,
          softWrap: false,
          style: TextStyle(
            fontSize: HubFontSize.body,
            fontWeight: FontWeight.w800,
            color: color ?? AppTheme.ink(context),
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

/// Đầu khung phải khi đang xem chi tiết: tiêu đề + nút X (Đóng).
class HubLedgerPanelHeader extends StatelessWidget {
  final String title;
  final VoidCallback onClose;

  const HubLedgerPanelHeader({
    super.key,
    required this.title,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        HubSpacing.md,
        HubSpacing.xs,
        HubSpacing.xs,
        0,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: HubText.title(context),
            ),
          ),
          IconButton(
            tooltip: context.l10n.commonClose,
            icon: const Icon(Icons.close_rounded),
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}
