import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_locale.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'hub_components.dart';

// ===========================================================================
// BUTTON
// ===========================================================================

enum HubButtonKind {
  /// The one main action of a screen or card (filled, white text).
  primary,

  /// A supporting action (outlined).
  secondary,

  /// A light action next to others ("Để sau", "Xem tất cả").
  text,

  /// Deletes or cannot be undone (red, white text).
  danger,
}

enum HubButtonSize { sm, md, lg }

/// The app's button. One [HubButtonKind.primary] per screen at most.
/// If [onPressed] returns a Future, the button shows a spinner and ignores
/// taps until it finishes, so nothing is sent twice.
class HubButton extends StatefulWidget {
  final String label;
  final FutureOr<void> Function()? onPressed;
  final HubButtonKind kind;
  final HubButtonSize size;
  final IconData? icon;

  /// Stretch to the full width (bottom of forms and sheets).
  final bool expand;

  /// Show the spinner from outside (e.g. while a parent is saving).
  final bool loading;

  const HubButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = HubButtonKind.primary,
    this.size = HubButtonSize.md,
    this.icon,
    this.expand = false,
    this.loading = false,
  });

  @override
  State<HubButton> createState() => _HubButtonState();
}

class _HubButtonState extends State<HubButton> {
  bool _busy = false;

  bool get _loading => widget.loading || _busy;

  Future<void> _handle() async {
    if (_loading || widget.onPressed == null) return;
    final result = widget.onPressed!();
    if (result is! Future) return;
    setState(() => _busy = true);
    try {
      await result;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final height = switch (widget.size) {
      HubButtonSize.sm => 44.0,
      HubButtonSize.md => 48.0,
      HubButtonSize.lg => 56.0,
    };
    final textSize = widget.size == HubButtonSize.lg
        ? HubFontSize.body
        : HubFontSize.small;
    final minSize = Size(widget.expand ? double.infinity : 64, height);
    final padding = EdgeInsets.symmetric(
      horizontal: widget.size == HubButtonSize.sm ? HubSpacing.sm : HubSpacing.md,
    );
    final textStyle = TextStyle(fontFamily: AppTheme.fontFamily, fontSize: textSize, fontWeight: FontWeight.w700);
    final primary = Theme.of(context).colorScheme.primary;
    final enabled = widget.onPressed != null && !_loading;

    final spinnerColor = switch (widget.kind) {
      HubButtonKind.primary || HubButtonKind.danger => Colors.white,
      _ => AppTheme.accentText(context, primary),
    };
    final Widget labelWidget = _loading
        ? SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2, color: spinnerColor),
          )
        : Text(widget.label);
    final Widget? iconWidget =
        widget.icon == null || _loading ? null : Icon(widget.icon, size: 20);
    final onPressed = enabled ? _handle : null;

    Widget withIcon(
      Widget Function({Widget? icon, required Widget child}) build,
    ) =>
        build(icon: iconWidget, child: labelWidget);

    switch (widget.kind) {
      case HubButtonKind.primary:
      case HubButtonKind.danger:
        final bg = widget.kind == HubButtonKind.danger
            ? AppTheme.loveRoseDark
            : AppTheme.readableOnWhiteText(primary);
        final style = FilledButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: Colors.white,
          minimumSize: minSize,
          padding: padding,
          textStyle: textStyle,
        );
        return withIcon(({icon, required child}) => icon == null
            ? FilledButton(style: style, onPressed: onPressed, child: child)
            : FilledButton.icon(
                style: style, onPressed: onPressed, icon: icon, label: child));
      case HubButtonKind.secondary:
        final style = OutlinedButton.styleFrom(
          foregroundColor: AppTheme.accentText(context, primary),
          minimumSize: minSize,
          padding: padding,
          textStyle: textStyle,
        );
        return withIcon(({icon, required child}) => icon == null
            ? OutlinedButton(style: style, onPressed: onPressed, child: child)
            : OutlinedButton.icon(
                style: style, onPressed: onPressed, icon: icon, label: child));
      case HubButtonKind.text:
        final style = TextButton.styleFrom(
          foregroundColor: AppTheme.accentText(context, primary),
          minimumSize: Size(widget.expand ? double.infinity : 44, height),
          padding: padding,
          textStyle: textStyle,
        );
        return withIcon(({icon, required child}) => icon == null
            ? TextButton(style: style, onPressed: onPressed, child: child)
            : TextButton.icon(
                style: style, onPressed: onPressed, icon: icon, label: child));
    }
  }
}

// ===========================================================================
// LIST
// ===========================================================================

/// One card holding a list of [HubListRow]s separated by thin lines — the
/// pattern used by "Lịch hôm nay" and the notification sections.
class HubListGroup extends StatelessWidget {
  final List<Widget> children;

  /// Left indent of the separators (aligns with text after a 36px icon).
  final double dividerIndent;

  const HubListGroup({
    super.key,
    required this.children,
    this.dividerIndent = 64,
  });

  @override
  Widget build(BuildContext context) {
    return SoftSurfaceCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: dividerIndent,
                color: AppTheme.divider(context),
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// A compact list line: icon · title (bold + dot when [unread]) · one
/// subtitle line · meta line · trailing widget (one button and/or ⋮).
/// Right padding so whatever ends the row sits [HubSpacing.md] from the
/// card edge, like the icon on the left: icon buttons and text buttons
/// already carry inner padding, everything else (chevron, text, pill,
/// switch, small action) gets the full margin.
double _trailingInset(Widget? trailing) {
  Widget? last = trailing;
  while (last is Row || last is Padding) {
    if (last is Padding) {
      last = last.child;
      continue;
    }
    final kids = (last as Row).children.where((w) => w is! SizedBox).toList();
    last = kids.isEmpty ? null : kids.last;
  }
  if (last == null) return HubSpacing.xxs;
  if (last is IconButton) return HubSpacing.xxs;
  if (last is TextButton) return HubSpacing.xs;
  return HubSpacing.md;
}

class HubListRow extends StatelessWidget {
  final IconData? icon;
  final Color? iconColor;

  /// Custom leading widget (avatar…) instead of [icon].
  final Widget? leading;
  final String title;
  final String? subtitle;
  final String? meta;
  final bool unread;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Child line inside an opened group: no icon, text aligned with parent.
  final bool nested;

  /// Background for rows that must stand out (emergencies only).
  final HubColorRole? highlight;
  final int titleMaxLines;

  /// Vuốt sang trái (từ phải qua): xoá hoặc ẩn. Việc xoá phải tự có Hoàn
  /// tác, thường gọi [deleteWithUndo].
  final HubRowSwipe? swipeLeft;

  /// Vuốt sang phải (từ trái qua): việc chính của mục (đã đọc, đã xong…).
  final HubRowSwipe? swipeRight;

  /// Nhấn giữ. Mặc định mở bảng thao tác gồm hai việc vuốt ở trên.
  final VoidCallback? onLongPress;

  /// Khoá riêng của mục, cần khi có vuốt (thường là id).
  final String? swipeId;

  const HubListRow({
    super.key,
    required this.title,
    this.icon,
    this.iconColor,
    this.leading,
    this.subtitle,
    this.meta,
    this.unread = false,
    this.trailing,
    this.onTap,
    this.nested = false,
    this.highlight,
    this.titleMaxLines = 2,
    this.swipeLeft,
    this.swipeRight,
    this.onLongPress,
    this.swipeId,
  }) : assert(
          (swipeLeft == null && swipeRight == null) || swipeId != null,
          'swipeId is required when a swipe action is set',
        );

  @override
  Widget build(BuildContext context) {
    final row = _buildRow(context);
    if (swipeLeft == null && swipeRight == null) return row;
    return HubSwipeRow(
      swipeId: swipeId!,
      swipeLeft: swipeLeft,
      swipeRight: swipeRight,
      // Nhấn giữ: dòng có việc riêng thì dùng việc đó, không thì mở bảng
      // gồm các việc vuốt.
      menuTitle: onLongPress == null ? title : null,
      child: row,
    );
  }

  Widget _buildRow(BuildContext context) {
    final lead = leading ??
        (icon == null
            ? null
            : SoftIconBadge(
                icon: icon!,
                color: iconColor ?? Theme.of(context).colorScheme.primary,
                size: 36,
              ));
    // Tappable rows read as buttons; unread ones say so.
    return Semantics(
      container: true,
      button: onTap != null,
      hint: unread ? context.l10n.inboxUnread : null,
      child: Material(
      color: highlight?.tint ?? Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            nested ? 64 : HubSpacing.md,
            HubSpacing.sm,
            // Icon buttons (⋮, call) carry their own touch padding; a text
            // button needs the same margin as the left edge.
            _trailingInset(trailing),
            HubSpacing.sm,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!nested && lead != null) ...[lead, HubGap.sm],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (unread) ...[
                          Padding(
                            padding: const EdgeInsets.only(top: 7),
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: AppTheme.loveRose,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                          HubGap.xs,
                        ],
                        Expanded(
                          child: Text(
                            title,
                            maxLines: titleMaxLines,
                            overflow: TextOverflow.ellipsis,
                            style: HubText.title(context).copyWith(
                              fontWeight:
                                  unread ? FontWeight.w700 : FontWeight.w500,
                              color: highlight?.onTint ?? AppTheme.ink(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      HubGap.xxs,
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: HubText.bodySmall(context).copyWith(
                          color: AppTheme.inkSecondaryOf(context),
                        ),
                      ),
                    ],
                    if (meta != null && meta!.isNotEmpty) ...[
                      HubGap.xxs,
                      Text(meta!, style: HubText.caption(context)),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[HubGap.xs, trailing!],
            ],
          ),
        ),
      ),
      ),
    );
  }
}

/// Một việc khi vuốt một dòng trong danh sách ([HubListRow]).
class HubRowSwipe {
  final String label;
  final IconData icon;

  /// Đỏ: xoá, ẩn.
  final bool danger;
  final VoidCallback onAction;

  const HubRowSwipe({
    required this.label,
    required this.icon,
    required this.onAction,
    this.danger = false,
  });
}

/// Bọc một dòng để vuốt được. Vuốt đủ xa thì chạy việc rồi dòng trượt về;
/// nếu việc làm mục biến mất (xoá, ẩn), danh sách tự vẽ lại không còn dòng
/// đó. Không bỏ dòng ở đây vì danh sách mới là nơi biết mục còn hay không.
class HubSwipeRow extends StatelessWidget {
  final String swipeId;
  final HubRowSwipe? swipeLeft;
  final HubRowSwipe? swipeRight;

  /// Có thì nhấn giữ dòng mở bảng thao tác (tiêu đề này) gồm các việc vuốt.
  final String? menuTitle;
  final Widget child;

  const HubSwipeRow({
    super.key,
    required this.swipeId,
    required this.child,
    this.swipeLeft,
    this.swipeRight,
    this.menuTitle,
  });

  List<HubRowSwipe> get _swipes => [
        if (swipeRight != null) swipeRight!,
        if (swipeLeft != null) swipeLeft!,
      ];

  Future<void> _showMenu(BuildContext context) async {
    final swipes = _swipes;
    final choice = await showHubActionSheet<int>(
      context: context,
      title: menuTitle,
      actions: [
        for (var i = 0; i < swipes.length; i++)
          HubSheetAction(i, swipes[i].label, swipes[i].icon, danger: swipes[i].danger),
      ],
    );
    if (choice == null || !context.mounted) return;
    swipes[choice].onAction();
  }

  Widget _background(BuildContext context, HubRowSwipe action, {required bool alignEnd}) {
    final role = action.danger ? HubColors.danger(context) : HubColors.accent(context, Theme.of(context).colorScheme.primary);
    return Container(
      color: role.tint,
      padding: const EdgeInsets.symmetric(horizontal: HubSpacing.lg),
      alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(action.icon, color: role.onTint, size: 22),
          HubGap.xs,
          Text(
            action.label,
            style: HubText.label(context).copyWith(color: role.onTint, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Chế độ Người cao tuổi không vuốt, không nhấn giữ, để tránh xoá nhầm.
    final senior = FamilyHubScope.maybeOf(context)?.isSeniorMode ?? false;
    if (senior || _swipes.isEmpty) return child;
    final DismissDirection direction;
    if (swipeLeft != null && swipeRight != null) {
      direction = DismissDirection.horizontal;
    } else if (swipeLeft != null) {
      direction = DismissDirection.endToStart;
    } else {
      direction = DismissDirection.startToEnd;
    }
    const placeholder = SizedBox.shrink();
    return Dismissible(
      key: ValueKey('hub-swipe-$swipeId'),
      direction: direction,
      dismissThresholds: const {
        DismissDirection.endToStart: 0.35,
        DismissDirection.startToEnd: 0.35,
      },
      background: swipeRight != null
          ? _background(context, swipeRight!, alignEnd: false)
          : placeholder,
      secondaryBackground: swipeLeft != null
          ? _background(context, swipeLeft!, alignEnd: true)
          : placeholder,
      confirmDismiss: (dir) async {
        final action = dir == DismissDirection.endToStart ? swipeLeft : swipeRight;
        if (action == null) return false;
        HubHaptics.light();
        action.onAction();
        return false;
      },
      child: menuTitle == null
          ? child
          : GestureDetector(
              behavior: HitTestBehavior.translucent,
              onLongPress: () => _showMenu(context),
              child: child,
            ),
    );
  }
}

// ===========================================================================
// SHEET & DIALOG
// ===========================================================================

/// Bottom sheet with handle, title and scrollable body; an optional main
/// button stays pinned at the bottom (above the keyboard).
Future<T?> showHubSheet<T>({
  required BuildContext context,
  required String title,
  required WidgetBuilder builder,
  String? primaryLabel,
  FutureOr<void> Function(BuildContext sheetContext)? onPrimary,
}) {
  return showHubAdaptiveSheet<T>(
    context: context,
    dialogMaxWidth: HubBreakpoints.maxFormWidth,
    sheetMaxWidth: HubBreakpoints.maxFormWidth,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetCtx) {
      final isDialog = sheetCtx.hubUsesDialogOverlay;
      final content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!isDialog) ...[
            HubGap.sm,
            const HubSheetHandle(),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                HubSpacing.md,
                HubSpacing.md,
                HubSpacing.md,
                HubSpacing.xs,
              ),
              child: Text(title, style: HubText.heading(sheetCtx)),
            ),
          ] else
            Padding(
              padding: const EdgeInsets.fromLTRB(
                HubSpacing.md,
                HubSpacing.sm,
                HubSpacing.xs,
                HubSpacing.xs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(title, style: HubText.heading(sheetCtx)),
                  ),
                  CloseButton(onPressed: () => Navigator.of(sheetCtx).pop()),
                ],
              ),
            ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                HubSpacing.md,
                0,
                HubSpacing.md,
                HubSpacing.md,
              ),
              child: builder(sheetCtx),
            ),
          ),
          if (primaryLabel != null && onPrimary != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                HubSpacing.md,
                0,
                HubSpacing.md,
                HubSpacing.md,
              ),
              child: HubButton(
                label: primaryLabel,
                expand: true,
                size: HubButtonSize.lg,
                onPressed: () => onPrimary(sheetCtx),
              ),
            ),
        ],
      );
      if (isDialog) return content;
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(sheetCtx).bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetCtx).height * 0.9,
          ),
          child: content,
        ),
      );
    },
  );
}

/// Simple question dialog. Returns true when [confirmLabel] is tapped.
/// [danger] colours the confirm button red; name it after what it does.
Future<bool> showHubDialog({
  required BuildContext context,
  required String title,
  String? message,
  required String confirmLabel,
  String? cancelLabel,
  bool danger = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        HubButton(
          label: cancelLabel ?? ctx.l10n.commonCancel,
          kind: HubButtonKind.text,
          onPressed: () => Navigator.of(ctx).pop(false),
        ),
        HubButton(
          label: confirmLabel,
          kind: danger ? HubButtonKind.danger : HubButtonKind.primary,
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
      ],
    ),
  );
  return result == true;
}

/// "You reached a limit" sheet for the plans (gói Gia đình / Dòng họ):
/// says what is full, what the plan gives, one main button and "Để sau".
/// Nobody loses access; this only invites.
Future<void> showHubUpgradeSheet({
  required BuildContext context,
  required String title,
  required String message,
  required String actionLabel,
  required VoidCallback onAction,
  List<String> benefits = const [],
}) {
  return showHubSheet<void>(
    context: context,
    title: title,
    builder: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(message, style: HubText.body(ctx)),
        for (final b in benefits) ...[
          HubGap.xs,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.check_rounded,
                  size: 20, color: HubColors.success(ctx).fg),
              HubGap.xs,
              Expanded(child: Text(b, style: HubText.bodySmall(ctx))),
            ],
          ),
        ],
        HubGap.md,
        HubButton(
          label: actionLabel,
          expand: true,
          size: HubButtonSize.lg,
          onPressed: () {
            Navigator.of(ctx).pop();
            onAction();
          },
        ),
        HubGap.xs,
        HubButton(
          label: ctx.l10n.commonLater,
          kind: HubButtonKind.text,
          expand: true,
          onPressed: () => Navigator.of(ctx).pop(),
        ),
      ],
    ),
  );
}

// ===========================================================================
// INPUT
// ===========================================================================

/// Text field with the label always shown at the top edge, "(tuỳ chọn)" for
/// optional fields, the right keyboard, and the error under the field —
/// checked when the person leaves the field.
class HubTextField extends StatelessWidget {
  final TextEditingController? controller;
  final String label;
  final String? hint;
  final bool optional;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final String? Function(String? value)? validator;
  final ValueChanged<String>? onChanged;
  final int maxLines;
  final IconData? icon;

  const HubTextField({
    super.key,
    required this.label,
    this.controller,
    this.hint,
    this.optional = false,
    this.keyboardType,
    this.textInputAction,
    this.validator,
    this.onChanged,
    this.maxLines = 1,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      maxLines: maxLines,
      onChanged: onChanged,
      validator: validator,
      autovalidateMode: AutovalidateMode.onUnfocus,
      style: HubText.body(context),
      decoration: InputDecoration(
        labelText: optional ? context.l10n.commonOptionalLabel(label) : label,
        hintText: hint,
        prefixIcon: icon == null ? null : Icon(icon, size: 20),
        errorMaxLines: 2,
      ),
    );
  }
}

// ===========================================================================
// LOADING & CONNECTION
// ===========================================================================

/// Grey placeholder shaped like the content that is loading. No spinner
/// over the whole screen.
class HubSkeleton extends StatelessWidget {
  final double width;
  final double height;
  final BorderRadius? radius;

  const HubSkeleton({
    super.key,
    this.width = double.infinity,
    this.height = 16,
    this.radius,
  });

  /// A list of [count] row-shaped placeholders inside a [HubListGroup].
  static Widget list({int count = 3}) => _HubSkeletonList(count: count);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: context.l10n.adminLoading,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: AppTheme.surfaceSecondary(context),
          borderRadius: radius ?? HubRadius.xsAll,
        ),
      ),
    );
  }
}

class _HubSkeletonList extends StatelessWidget {
  final int count;
  const _HubSkeletonList({required this.count});

  @override
  Widget build(BuildContext context) {
    return HubListGroup(
      children: [
        for (var i = 0; i < count; i++)
          Padding(
            padding: const EdgeInsets.all(HubSpacing.md),
            child: Row(
              children: [
                HubSkeleton(
                    width: 36, height: 36, radius: HubRadius.smAll),
                HubGap.sm,
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      HubSkeleton(width: 180),
                      SizedBox(height: HubSpacing.xs),
                      HubSkeleton(width: 120, height: 12),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Slim bar shown while offline (and data stays usable). [pendingCount]
/// adds how many changes are waiting to be sent; [onRetry] shows "Gửi lại".
class HubOfflineBar extends StatelessWidget {
  final int pendingCount;
  final VoidCallback? onRetry;

  const HubOfflineBar({super.key, this.pendingCount = 0, this.onRetry});

  @override
  Widget build(BuildContext context) {
    final role = HubColors.neutral(context);
    final text = pendingCount > 0
        ? context.l10n.offlinePendingChanges(pendingCount)
        : context.l10n.offlineWillUpdate;
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        color: role.tint,
        padding: const EdgeInsets.symmetric(
          horizontal: HubSpacing.md,
          vertical: HubSpacing.xs,
        ),
        child: Row(
          children: [
            Icon(Icons.cloud_off_rounded, size: 20, color: role.onTint),
            HubGap.xs,
            Expanded(
              child: Text(
                text,
                style: HubText.bodySmall(context).copyWith(color: role.onTint),
              ),
            ),
            if (onRetry != null)
              HubButton(
                label: context.l10n.commonSendAgain,
                kind: HubButtonKind.text,
                size: HubButtonSize.sm,
                onPressed: onRetry,
              ),
          ],
        ),
      ),
    );
  }
}

// ===========================================================================
// NAMES — one "Hub" prefix for every shared component. The older names stay
// valid; prefer these in new code.
// ===========================================================================

typedef HubCard = SoftSurfaceCard;
typedef HubPill = StatusPill;
typedef HubAvatar = PersonMonogramAvatar;
typedef HubIconBadge = SoftIconBadge;

/// One choice in [showHubActionSheet].
class HubSheetAction<T> {
  final T value;
  final String label;
  final IconData icon;
  final bool danger;
  const HubSheetAction(this.value, this.label, this.icon, {this.danger = false});
}

/// The "⋮ / …" menu: a bottom sheet with large rows (easier to reach and
/// read than a small drop-down). Returns the chosen value, or null.
Future<T?> showHubActionSheet<T>({
  required BuildContext context,
  String? title,
  required List<HubSheetAction<T>> actions,
}) {
  Widget buildTile(BuildContext sheetCtx, HubSheetAction<T> a) => ListTile(
        minTileHeight: 52,
        leading: Icon(
          a.icon,
          color: a.danger
              ? AppTheme.accentText(sheetCtx, AppTheme.loveRose)
              : AppTheme.muted(sheetCtx),
        ),
        title: Text(
          a.label,
          style: TextStyle(
            fontSize: HubFontSize.body,
            fontWeight: FontWeight.w600,
            color: a.danger
                ? AppTheme.accentText(sheetCtx, AppTheme.loveRose)
                : AppTheme.ink(sheetCtx),
          ),
        ),
        onTap: () => Navigator.of(sheetCtx).pop(a.value),
      );

  return showHubAdaptiveSheet<T>(
    context: context,
    dialogMaxWidth: 420,
    sheetMaxWidth: HubBreakpoints.maxFormWidth,
    useSafeArea: true,
    builder: (sheetCtx) {
      final isDialog = sheetCtx.hubUsesDialogOverlay;
      if (isDialog) {
        return Padding(
          padding: const EdgeInsets.only(bottom: HubSpacing.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  HubSpacing.md,
                  HubSpacing.sm,
                  HubSpacing.xs,
                  HubSpacing.xs,
                ),
                child: Row(
                  children: [
                    if (title != null)
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: HubText.title(sheetCtx),
                        ),
                      )
                    else
                      const Spacer(),
                    CloseButton(onPressed: () => Navigator.of(sheetCtx).pop()),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final a in actions) buildTile(sheetCtx, a),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      }

      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.only(bottom: HubSpacing.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HubGap.sm,
              const HubSheetHandle(),
              if (title != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                      HubSpacing.md, HubSpacing.md, HubSpacing.md, HubSpacing.xs),
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: HubText.title(sheetCtx),
                  ),
                )
              else
                HubGap.xs,
              for (final a in actions) buildTile(sheetCtx, a),
            ],
          ),
        ),
      );
    },
  );
}
