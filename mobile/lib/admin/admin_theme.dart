/// Theme riêng của trang quản trị: kiểu bảng điều khiển công việc,
/// không dùng theme của app gia đình.
///
/// Thanh bên tối, nội dung nền xám nhạt, khung trắng viền rõ.
/// Chữ Google Sans Flex như app. Nút chính màu mực.
library;

import 'package:flutter/material.dart';

import '../core/l10n/app_locale.dart';

abstract final class AdminColors {
  static const canvas = Color(0xFFF2F4F7);
  static const surface = Color(0xFFFFFFFF);
  static const border = Color(0xFFD0D5DD);
  static const rowHover = Color(0xFFEAECF0);
  static const selected = Color(0x26FFFFFF);
  static const ink = Color(0xFF101828);
  static const muted = Color(0xFF475467);
  static const link = Color(0xFF1D4ED8);
  static const sidebar = Color(0xFF1D2939);
  static const sidebarText = Color(0xFFD0D5DD);

  static const okFg = Color(0xFF1E6B45);
  static const okBg = Color(0xFFE5F3EB);
  static const warnFg = Color(0xFF8A5A00);
  static const warnBg = Color(0xFFFCF1D8);
  static const dangerFg = Color(0xFFB42318);
  static const dangerBg = Color(0xFFFDECEA);
  static const neutralBg = Color(0xFFEEF0F3);
}

const adminSans = 'GoogleSansFlex';

/// Chữ máy (mã tài khoản, mã nhà): số đều cột, màu nhạt.
const adminMonoStyle = TextStyle(
  fontSize: 13,
  color: AdminColors.muted,
  fontFeatures: [FontFeature.tabularFigures()],
);

ThemeData buildAdminTheme() {
  const scheme = ColorScheme.light(
    primary: AdminColors.ink,
    onPrimary: Colors.white,
    secondary: AdminColors.link,
    surface: AdminColors.surface,
    onSurface: AdminColors.ink,
    error: AdminColors.dangerFg,
    outline: AdminColors.border,
    outlineVariant: AdminColors.border,
  );
  const radius = BorderRadius.all(Radius.circular(6));
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: adminSans,
    scaffoldBackgroundColor: AdminColors.canvas,
    splashFactory: NoSplash.splashFactory,
    visualDensity: VisualDensity.compact,
  );
  final text = base.textTheme.apply(
    bodyColor: AdminColors.ink,
    displayColor: AdminColors.ink,
  );
  return base.copyWith(
    textTheme: text.copyWith(
      headlineSmall: text.headlineSmall
          ?.copyWith(fontSize: 24, fontWeight: FontWeight.w700, height: 1.25),
      titleMedium:
          text.titleMedium?.copyWith(fontSize: 15, fontWeight: FontWeight.w600),
      titleSmall:
          text.titleSmall?.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
      bodyMedium: text.bodyMedium?.copyWith(fontSize: 14, height: 1.4),
      bodySmall: text.bodySmall
          ?.copyWith(fontSize: 12.5, color: AdminColors.muted, height: 1.4),
      labelLarge: text.labelLarge
          ?.copyWith(fontSize: 13.5, fontWeight: FontWeight.w500),
    ),
    dividerTheme: const DividerThemeData(
        color: AdminColors.border, thickness: 1, space: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AdminColors.ink,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        shape: const RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AdminColors.ink,
        backgroundColor: AdminColors.surface,
        minimumSize: const Size(0, 34),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        side: const BorderSide(color: AdminColors.border),
        shape: const RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AdminColors.ink,
        minimumSize: const Size(0, 34),
        shape: const RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: AdminColors.surface,
      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      hintStyle: TextStyle(color: AdminColors.muted, fontSize: 14),
      border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: AdminColors.border)),
      enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: AdminColors.border)),
      focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: AdminColors.ink, width: 1.5)),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: AdminColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(10))),
      titleTextStyle: TextStyle(
          fontFamily: adminSans,
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: AdminColors.ink),
    ),
    popupMenuTheme: const PopupMenuThemeData(
      color: AdminColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: AdminColors.border),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AdminColors.ink,
      width: 420,
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected)
              ? AdminColors.ink
              : AdminColors.neutralBg),
      thumbColor: WidgetStateProperty.all(Colors.white),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected)
              ? AdminColors.ink
              : AdminColors.border),
    ),
    tooltipTheme: const TooltipThemeData(
      decoration: BoxDecoration(
          color: AdminColors.ink,
          borderRadius: BorderRadius.all(Radius.circular(4))),
      textStyle:
          TextStyle(fontFamily: adminSans, fontSize: 12, color: Colors.white),
    ),
    progressIndicatorTheme:
        const ProgressIndicatorThemeData(color: AdminColors.ink),
    datePickerTheme: const DatePickerThemeData(
      backgroundColor: AdminColors.surface,
      surfaceTintColor: Colors.transparent,
    ),
  );
}

/// Biểu tượng app Gia Ký.
class AdminLogo extends StatelessWidget {
  const AdminLogo({super.key, this.size = 32});
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.22),
        child: Image.asset(
          'assets/brand/giaky_app_icon.png',
          width: size,
          height: size,
          filterQuality: FilterQuality.medium,
        ),
      );
}

enum AdminTone { ok, warn, danger, neutral }

/// Nhãn trạng thái nhỏ: Hoạt động, Đang khoá, Mở rộng...
class AdminBadge extends StatelessWidget {
  const AdminBadge(this.label, {super.key, this.tone = AdminTone.neutral});
  final String label;
  final AdminTone tone;

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = switch (tone) {
      AdminTone.ok => (AdminColors.okFg, AdminColors.okBg),
      AdminTone.warn => (AdminColors.warnFg, AdminColors.warnBg),
      AdminTone.danger => (AdminColors.dangerFg, AdminColors.dangerBg),
      AdminTone.neutral => (AdminColors.muted, AdminColors.neutralBg),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(label,
          maxLines: 1,
          style:
              TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: fg)),
    );
  }
}

/// Khung trắng viền mảnh, có tiêu đề và nút ở góc phải.
class AdminPanel extends StatelessWidget {
  const AdminPanel({
    super.key,
    this.title,
    this.trailing,
    required this.child,
    this.padded = false,
  });
  final String? title;
  final Widget? trailing;
  final Widget child;

  /// true: nội dung có lề trong. false: bảng sát viền.
  final bool padded;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: AdminColors.surface,
          border: Border.all(color: AdminColors.border),
          borderRadius: BorderRadius.circular(8),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title != null) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                  child: Row(children: [
                    Expanded(
                      child: Text(title!,
                          style: Theme.of(context).textTheme.titleSmall),
                    ),
                    if (trailing != null) trailing!,
                  ]),
                ),
                const Divider(),
              ],
              if (padded)
                Padding(padding: const EdgeInsets.all(16), child: child)
              else
                child,
            ],
          ),
        ),
      );
}

/// Một cột của [AdminTable].
class AdminColumn {
  const AdminColumn(this.label, {this.flex = 1, this.minWidth = 0});
  final String label;
  final int flex;

  /// Màn hẹp hơn mức này thì ẩn cột.
  final double minWidth;
}

/// Bảng dày: tiêu đề cột, các dòng có hover, bấm cả dòng.
class AdminTable extends StatelessWidget {
  const AdminTable({
    super.key,
    required this.columns,
    required this.rows,
    this.onTap,
    this.trailing,
    this.empty,
    this.footer,
  });
  final List<AdminColumn> columns;
  final List<List<Widget>> rows;
  final void Function(int index)? onTap;

  /// Ô cuối mỗi dòng (ví dụ nút ⋮).
  final Widget? Function(int index)? trailing;

  /// Câu khi bảng trống; null thì "Không có gì.".
  final String? empty;

  /// Dòng ghi chú nhỏ dưới bảng.
  final String? footer;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final show = [
          for (var i = 0; i < columns.length; i++)
            if (i == 0 || c.maxWidth >= columns[i].minWidth) i,
        ];
        Widget line(List<Widget> cells, {Widget? end}) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(children: [
                for (final i in show)
                  Expanded(
                    flex: columns[i].flex,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: cells[i],
                      ),
                    ),
                  ),
                if (trailing != null) SizedBox(width: 36, child: end),
              ]),
            );
        if (rows.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Text(empty ?? context.l10n.adminTableEmpty,
                style: Theme.of(context).textTheme.bodySmall),
          );
        }
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                color: AdminColors.canvas,
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: line([
                  for (final col in columns)
                    Text(col.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AdminColors.muted)),
                ]),
              ),
              for (var r = 0; r < rows.length; r++) ...[
                const Divider(),
                _HoverRow(
                  onTap: onTap == null ? null : () => onTap!(r),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: line(rows[r], end: trailing?.call(r)),
                  ),
                ),
              ],
              if (footer != null) ...[
                const Divider(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Text(footer!,
                      style: Theme.of(context).textTheme.bodySmall),
                ),
              ],
            ]);
      });
}

class _HoverRow extends StatefulWidget {
  const _HoverRow({required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  State<_HoverRow> createState() => _HoverRowState();
}

class _HoverRowState extends State<_HoverRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    if (widget.onTap == null) return widget.child;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: ColoredBox(
          color: _hover ? AdminColors.rowHover : Colors.transparent,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Chữ bấm được để sang trang khác (người, nhà, họ).
class AdminLink extends StatefulWidget {
  const AdminLink(this.label, {super.key, required this.onTap, this.style});
  final String label;
  final VoidCallback onTap;
  final TextStyle? style;

  @override
  State<AdminLink> createState() => _AdminLinkState();
}

class _AdminLinkState extends State<AdminLink> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Text(
            widget.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: (widget.style ?? const TextStyle()).copyWith(
              color: AdminColors.link,
              fontWeight: FontWeight.w500,
              decoration:
                  _hover ? TextDecoration.underline : TextDecoration.none,
              decorationColor: AdminColors.link,
            ),
          ),
        ),
      );
}

/// Dòng "nhãn: giá trị" trong khung thông tin.
class AdminField extends StatelessWidget {
  const AdminField(this.label, this.value, {super.key});
  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 150,
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
          Expanded(child: value),
        ]),
      );
}
