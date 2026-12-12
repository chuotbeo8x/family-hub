import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/app_locale.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

import 'hub_adaptive.dart';
import 'hub_kit.dart';
import 'hub_remote_image.dart';

// Newer shared pieces (HubButton, HubListRow, showHubSheet…) live in
// hub_kit.dart and hub_adaptive.dart; screens keep importing only hub_components.dart.
export 'hub_adaptive.dart';
export 'hub_kit.dart';

/// Restrained, tactile haptic cues for key interactions.
class HubHaptics {
  HubHaptics._();

  static void selection() {
    try {
      HapticFeedback.selectionClick();
    } catch (_) {}
  }

  static void light() {
    try {
      HapticFeedback.lightImpact();
    } catch (_) {}
  }

  static void medium() {
    try {
      HapticFeedback.mediumImpact();
    } catch (_) {}
  }
}

/// Smooth Material 3 fade + subtle directional slide transition route.
class HubPageRoute<T> extends PageRouteBuilder<T> {
  HubPageRoute({
    required WidgetBuilder builder,
    super.fullscreenDialog = false,
    super.settings,
  }) : super(
          transitionDuration: const Duration(milliseconds: 220),
          reverseTransitionDuration: const Duration(milliseconds: 180),
          pageBuilder: (context, animation, secondaryAnimation) =>
              builder(context),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            );
            final beginOffset = fullscreenDialog
                ? const Offset(0, 0.045)
                : const Offset(0.045, 0);
            return FadeTransition(
              opacity: Tween<double>(begin: 0.0, end: 1.0).animate(curved),
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: beginOffset,
                  end: Offset.zero,
                ).animate(curved),
                child: child,
              ),
            );
          },
        );
}

/// Đánh dấu một trang chi tiết đang nằm trong hộp giữa màn (máy tính),
/// để AppBar của nó dùng nút đóng (X) thay cho mũi tên quay lại.
class HubDetailDialogScope extends InheritedWidget {
  const HubDetailDialogScope({super.key, required super.child});

  static bool isIn(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HubDetailDialogScope>() !=
      null;

  @override
  bool updateShouldNotify(HubDetailDialogScope oldWidget) => false;
}

/// Nút đầu AppBar của trang chi tiết: X khi ở trong hộp, mặc định khi là
/// trang riêng.
Widget? hubDetailLeading(BuildContext context) =>
    HubDetailDialogScope.isIn(context) ? const CloseButton() : null;

/// Mở chi tiết một mục (thiết bị, xe, bài viết, kế hoạch...).
/// Máy tính (từ 840px): hộp lớn giữa màn, vẫn thấy thanh bên phía sau,
/// giống mọi hộp chi tiết khác. Màn hẹp hơn: trang riêng như cũ.
Future<T?> openHubItemDetail<T>(
  BuildContext context,
  WidgetBuilder builder, {
  double maxWidth = 760,
}) {
  if (context.hubUsesDialogOverlay) {
    final height = math.min(MediaQuery.sizeOf(context).height * 0.9, 960.0);
    return showHubAdaptiveSheet<T>(
      context: context,
      dialogMaxWidth: maxWidth,
      dialogMaxHeight: height,
      builder: (dialogCtx) => HubDetailDialogScope(
        child: SizedBox(
          height: height,
          // Lề trang tính theo bề rộng của hộp, không theo cả cửa sổ.
          child: LayoutBuilder(
            builder: (layoutCtx, constraints) => HubLayoutScope(
              availableWidth: constraints.maxWidth,
              child: MediaQuery(
                data: MediaQuery.of(layoutCtx).copyWith(
                  size: Size(constraints.maxWidth, height),
                ),
                child: Builder(builder: builder),
              ),
            ),
          ),
        ),
      ),
    );
  }
  return Navigator.of(context).push(HubPageRoute<T>(builder: builder));
}

/// Standardized floating SnackBar with optional icon and one action button:
/// "Hoàn tác" via [onUndo], or any other action (e.g. "Thử lại") via
/// [actionLabel] + [onAction].
void showHubSnackBar(
  BuildContext context,
  String message, {
  IconData? icon,
  Color? accentColor,
  String? undoLabel,
  VoidCallback? onUndo,
  String? actionLabel,
  VoidCallback? onAction,
  Duration duration = const Duration(seconds: 3),
}) {
  final action = onUndo ?? onAction;
  final label = onUndo != null ? (undoLabel ?? context.l10n.commonUndo) : actionLabel;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        // Messages with a button (Hoàn tác, Sửa chi tiết…) also go away by
        // themselves; a bit longer so there is time to tap.
        duration: action != null && duration == const Duration(seconds: 3)
            ? const Duration(seconds: 5)
            : duration,
        persist: false,
        margin: const EdgeInsets.fromLTRB(HubSpacing.md, 0, HubSpacing.md, HubSpacing.md),
        shape: RoundedRectangleBorder(borderRadius: HubRadius.smAll),
        content: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: accentColor ?? const Color(0xFF34D399)),
              const SizedBox(width: HubSpacing.xs),
            ],
            Expanded(
              child: Text(
                message,
                style: const TextStyle(fontSize: HubFontSize.small, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        action: action != null && label != null
            ? SnackBarAction(
                label: label,
                textColor: const Color(0xFF6EE7B7),
                onPressed: () {
                  HubHaptics.selection();
                  action();
                },
              )
            : null,
      ),
    );
}

/// Standardized bottom-sheet drag indicator.
class HubSheetHandle extends StatelessWidget {
  const HubSheetHandle({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 38,
        height: 4,
        decoration: BoxDecoration(
          color: AppTheme.isDark(context)
              ? AppTheme.inkSecondary
              : AppTheme.borderNeutral,
          borderRadius: HubRadius.pillAll,
        ),
      ),
    );
  }
}

/// Standardized empty state card with consistent icon, title, subtitle & CTA.
class HubEmptyState extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  const HubEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.color = AppTheme.primaryEmerald,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    // Given a whole screen (Scaffold body, Expanded), sit near the top at
    // content height instead of stretching into a tall empty card.
    return LayoutBuilder(builder: (context, c) {
      final card = _card(context);
      if (!c.hasBoundedHeight) return card;
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
            HubSpacing.md, HubSpacing.xl, HubSpacing.md, HubSpacing.md),
        child: SizedBox(width: double.infinity, child: card),
      );
    });
  }

  Widget _card(BuildContext context) {
    return SoftSurfaceCard(
      padding: const EdgeInsets.symmetric(
        horizontal: HubSpacing.md,
        vertical: HubSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SoftIconBadge(icon: icon, color: color, size: 52),
          HubGap.sm,
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: HubFontSize.body,
              fontWeight: FontWeight.w700,
              color: AppTheme.ink(context),
            ),
          ),
          HubGap.xxs,
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: HubFontSize.small,
              height: 1.45,
              color: AppTheme.muted(context),
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            HubGap.md,
            FilledButton.tonal(
              onPressed: () {
                HubHaptics.light();
                onAction!();
              },
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}

/// Shared 3-space filter bar (`[All] | Cá nhân | Gia đình | Dòng họ`) used across Today & Calendar.
class HubSpaceFilterBar extends StatelessWidget {
  final FamilyHubState state;
  final AppSpace? selectedSpace;
  final String allTooltip;
  final ValueChanged<AppSpace?> onChanged;

  const HubSpaceFilterBar({
    super.key,
    required this.state,
    required this.selectedSpace,
    required this.allTooltip,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final allSelected = selectedSpace == null;
    final dark = AppTheme.isDark(context);
    // The selected "all" tile follows the seasonal colour (Tết, Valentine…)
    // so it matches the rest of the screen; darkened so the white icon reads.
    final season = HubSeasonalTheme.of(context);
    final allColor = season.isActive
        // The vivid light-mode colour in both modes: the pastel dark-mode
        // variant turns muddy once darkened for the white icon.
        ? AppTheme.readableOnWhiteText(season.primaryFor(Brightness.light))
        : (dark ? AppTheme.primaryEmerald : AppTheme.inkPrimary);

    return Row(
      children: [
        Tooltip(
          message: allTooltip,
          child: Material(
            color: allSelected
                ? allColor
                : AppTheme.cardColor(context),
            borderRadius: HubRadius.smAll,
            child: InkWell(
              onTap: () {
                if (!allSelected) {
                  HubHaptics.selection();
                  onChanged(null);
                }
              },
              borderRadius: HubRadius.smAll,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOutCubic,
                width: 40,
                height: 36,
                decoration: BoxDecoration(
                  borderRadius: HubRadius.smAll,
                  border: Border.all(
                    color: allSelected
                        ? allColor
                        : AppTheme.border(context),
                  ),
                ),
                child: Icon(
                  Icons.apps_rounded,
                  size: 18,
                  color: allSelected ? Colors.white : AppTheme.muted(context),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: HubSpacing.xs),
        for (final sp in AppSpace.values) ...[
          Expanded(
            child: _SpaceFilterChip(
              label: sp.shortLabel,
              accent: state.spaceSettings(sp).accentColor,
              selected: selectedSpace == sp,
              onTap: () {
                HubHaptics.selection();
                onChanged(selectedSpace == sp ? null : sp);
              },
            ),
          ),
          if (sp != AppSpace.clan) const SizedBox(width: 6),
        ],
      ],
    );
  }
}

/// Wide-layout (>= 840) space filter: icon + label + `Tất cả` chip + 3 space
/// chips, wrapping inline. Shared by Today ('Lọc hôm nay:') & Calendar
/// ('Lọc lịch:'). `selectedSpace == null` means all spaces.
class HubWideSpaceFilterBar extends StatelessWidget {
  final FamilyHubState state;
  final AppSpace? selectedSpace;
  final String label;
  final String allTooltip;
  final ValueChanged<AppSpace?> onChanged;

  /// Khoảng cách và đệm chip gọn hơn để vừa một dòng ở cột hẹp (Lịch 1180).
  final bool dense;

  const HubWideSpaceFilterBar({
    super.key,
    required this.state,
    required this.selectedSpace,
    required this.label,
    required this.allTooltip,
    required this.onChanged,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    final season = HubSeasonalTheme.of(context);
    final allColor = season.isActive
        ? AppTheme.readableOnWhiteText(season.primaryFor(Brightness.light))
        : (dark ? AppTheme.primaryEmerald : AppTheme.inkPrimary);
    return Wrap(
      spacing: dense ? 6 : HubSpacing.xs,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.filter_list_rounded,
              size: 17,
              color: AppTheme.muted(context),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: HubFontSize.small,
                fontWeight: FontWeight.w600,
                color: AppTheme.muted(context),
              ),
            ),
          ],
        ),
        Tooltip(
          message: allTooltip,
          child: _WideSpaceFilterChip(
            label: context.l10n.commonAll,
            dense: dense,
            accent: allColor,
            selected: selectedSpace == null,
            onTap: () {
              if (selectedSpace != null) {
                HubHaptics.selection();
                onChanged(null);
              }
            },
          ),
        ),
        for (final sp in AppSpace.values)
          _WideSpaceFilterChip(
            label: sp.shortLabel,
            dense: dense,
            accent: state.spaceSettings(sp).accentColor,
            selected: selectedSpace == sp,
            onTap: () {
              HubHaptics.selection();
              onChanged(selectedSpace == sp ? null : sp);
            },
          ),
      ],
    );
  }
}

class _WideSpaceFilterChip extends StatelessWidget {
  final String label;
  final Color accent;
  final bool selected;
  final VoidCallback onTap;
  final bool dense;

  const _WideSpaceFilterChip({
    required this.label,
    required this.accent,
    required this.selected,
    required this.onTap,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    final textAccent = AppTheme.accentText(context, accent);
    return HubClickable(
      borderRadius: HubRadius.pillAll,
      onTap: onTap,
      child: AnimatedContainer(
        duration: HubMotion.of(context, HubMotion.fast),
        curve: HubMotion.curve,
        padding: EdgeInsets.symmetric(
          horizontal: dense ? 10 : HubSpacing.sm,
          vertical: 6,
        ),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.tintSurface(context, accent)
              : AppTheme.cardColor(context),
          borderRadius: HubRadius.pillAll,
          border: Border.all(
            color: selected ? Colors.transparent : AppTheme.border(context),
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: HubFontSize.caption,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            color: selected ? textAccent : AppTheme.inkSecondaryOf(context),
          ),
        ),
      ),
    );
  }
}

class _SpaceFilterChip extends StatelessWidget {
  final String label;
  final Color accent;
  final bool selected;
  final VoidCallback onTap;

  const _SpaceFilterChip({
    required this.label,
    required this.accent,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: HubRadius.smAll,
      child: InkWell(
        onTap: onTap,
        borderRadius: HubRadius.smAll,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          height: 36,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: selected ? accent : AppTheme.cardColor(context),
            borderRadius: HubRadius.smAll,
            border: Border.all(
              color: selected ? accent : AppTheme.border(context),
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : AppTheme.inkSecondaryOf(context),
            ),
          ),
        ),
      ),
    );
  }
}

/// Adaptive Light/Dark segmented pill bar (replaces ad-hoc _FilterPill / _ModePill).
class HubSegmentedBar<T> extends StatelessWidget {
  final List<({T value, String label, IconData? icon})> items;
  final T value;
  final ValueChanged<T> onChanged;
  final Color? activeAccent;

  const HubSegmentedBar({
    super.key,
    required this.items,
    required this.value,
    required this.onChanged,
    this.activeAccent,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    return Container(
      padding: const EdgeInsets.all(HubSpacing.xxs),
      decoration: BoxDecoration(
        color: AppTheme.surfaceSecondary(context),
        borderRadius: HubRadius.smAll,
      ),
      child: Row(
        children: [
          for (final item in items)
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                decoration: BoxDecoration(
                  color: item.value == value
                      ? (activeAccent ?? AppTheme.cardColor(context))
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(11),
                  boxShadow: item.value == value && !dark
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.06),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: HubClickable(
                  borderRadius: BorderRadius.circular(11),
                  hoverColor: item.value == value && activeAccent != null
                      ? Colors.white.withValues(alpha: 0.12)
                      : null,
                  onTap: () {
                    if (item.value != value) {
                      HubHaptics.selection();
                      onChanged(item.value);
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: HubSpacing.xs,
                      horizontal: HubSpacing.xs,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (item.icon != null) ...[
                          Icon(
                            item.icon,
                            size: 16,
                            color: item.value == value
                                ? (activeAccent != null
                                    ? Colors.white
                                    : AppTheme.ink(context))
                                : AppTheme.muted(context),
                          ),
                          const SizedBox(width: HubSpacing.xxs),
                        ],
                        Flexible(
                          child: Text(
                            item.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: HubFontSize.small,
                              fontWeight: item.value == value
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              color: item.value == value
                                  ? (activeAccent != null
                                      ? Colors.white
                                      : AppTheme.ink(context))
                                  : AppTheme.muted(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Lightweight tactile press-scale feedback (0.985) without interfering with InkWell/scroll.
class _PressableScale extends StatefulWidget {
  final Widget child;
  const _PressableScale({required this.child});

  @override
  State<_PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<_PressableScale> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) {
        if (!_pressed) setState(() => _pressed = true);
      },
      onPointerUp: (_) {
        if (_pressed) setState(() => _pressed = false);
      },
      onPointerCancel: (_) {
        if (_pressed) setState(() => _pressed = false);
      },
      child: AnimatedScale(
        scale: _pressed ? 0.985 : 1.0,
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// Soft elevated porcelain card with diffused shadow, adaptive dark parity, and subtle tactile press.
class SoftSurfaceCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Gradient? gradient;
  final BorderRadius? borderRadius;
  final Border? border;
  final List<BoxShadow>? boxShadow;
  final VoidCallback? onTap;

  /// Tinted variant: pale [HubColorRole.tint] background with a matching
  /// border, e.g. `HubColors.danger(context)` for an emergency card.
  final HubColorRole? role;

  /// What a screen reader says for a tappable card ("Thu chi, dư 21 triệu").
  final String? semanticLabel;

  const SoftSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(HubSpacing.md),
    this.color,
    this.gradient,
    this.borderRadius,
    this.border,
    this.boxShadow,
    this.onTap,
    this.role,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    final radius = borderRadius ?? HubRadius.mdAll;
    final resolvedColor = role != null && color == null
        ? role!.tint
        : color == null
        ? AppTheme.cardColor(context)
        : (dark && (color == Colors.white || color == AppTheme.surfaceCard)
            ? AppTheme.darkCard
            : (dark &&
                    (color == AppTheme.warmIvoryBg ||
                        color == AppTheme.surfaceSubtle)
                ? AppTheme.darkSubtle
                : color));
    final content = Container(
      decoration: BoxDecoration(
        color: gradient == null ? resolvedColor : null,
        gradient: gradient,
        borderRadius: radius,
        border: border ??
            Border.all(
              color: role != null
                  ? role!.fg.withValues(alpha: 0.35)
                  : AppTheme.border(context),
              width: 1,
            ),
        boxShadow: boxShadow ?? HubElevation.cardOf(context),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: onTap != null
            ? InkWell(
                onTap: onTap,
                borderRadius: radius,
                child: Padding(padding: padding, child: child),
              )
            : Padding(padding: padding, child: child),
      ),
    );

    if (onTap == null) return content;
    final pressable = _PressableScale(child: content);
    return semanticLabel == null
        ? Semantics(container: true, button: true, child: pressable)
        : Semantics(
            button: true,
            label: semanticLabel,
            excludeSemantics: true,
            child: pressable,
          );
  }
}

/// Editorial section heading with optional action button.
class SectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? trailing;

  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontSize: HubFontSize.body,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
              color: AppTheme.ink(context),
            ),
          ),
        ),
        if (trailing != null)
          trailing!
        else if (actionLabel != null && onAction != null)
          // TextButton keeps the 44pt+ touch target the old text link lacked.
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              foregroundColor: AppTheme.onTintEmerald(context),
              padding: const EdgeInsets.symmetric(horizontal: HubSpacing.xs),
              textStyle: const TextStyle(fontFamily: AppTheme.fontFamily,
                fontSize: HubFontSize.small,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: Text(actionLabel!),
          ),
      ],
    );
  }
}

/// Fixed gap from the [HubSpacing] scale. Use instead of `SizedBox(height: HubSpacing.xs)`
/// so every screen shares the same rhythm. The box is square, so it works in
/// both rows and columns.
class HubGap extends StatelessWidget {
  final double size;

  const HubGap._(this.size);

  static const HubGap xxs = HubGap._(HubSpacing.xxs);
  static const HubGap xs = HubGap._(HubSpacing.xs);
  static const HubGap sm = HubGap._(HubSpacing.sm);
  static const HubGap md = HubGap._(HubSpacing.md);
  static const HubGap lg = HubGap._(HubSpacing.lg);
  static const HubGap xl = HubGap._(HubSpacing.xl);

  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size);
}

/// A titled block of a screen: [SectionHeader], a small gap, then [child].
/// Sections are separated by [HubSpacing.lg] when [spaceBefore] is true.
class HubSection extends StatelessWidget {
  final String title;
  final Widget child;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? trailing;
  final bool spaceBefore;

  const HubSection({
    super.key,
    required this.title,
    required this.child,
    this.actionLabel,
    this.onAction,
    this.trailing,
    this.spaceBefore = true,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (spaceBefore) HubGap.lg,
        SectionHeader(
          title: title,
          actionLabel: actionLabel,
          onAction: onAction,
          trailing: trailing,
        ),
        HubGap.xs,
        child,
      ],
    );
  }
}

/// Standard horizontal padding for a scrolling screen: 16 on phones; on wide
/// screens the content is capped at [HubSpacing.maxContentWidth] and centred.
EdgeInsets hubPagePadding(
  BuildContext context, {
  double top = HubSpacing.xs,
  bool hasFab = false,
  double? bottom,
  double maxWidth = HubSpacing.maxContentWidth,
  double? availableWidth,
}) {
  final width = availableWidth ??
      HubLayoutScope.maybeWidthOf(context) ??
      MediaQuery.sizeOf(context).width;
  final side = width > maxWidth + HubSpacing.md * 2
      ? (width - maxWidth) / 2
      : HubSpacing.md;
  return EdgeInsets.fromLTRB(
    side,
    top,
    side,
    bottom ?? (hasFab ? HubSpacing.fabSafe : HubSpacing.xl),
  );
}

/// Scrolling page body with the standard padding from [hubPagePadding].
class HubPage extends StatelessWidget {
  final List<Widget> children;
  final ScrollController? controller;
  final bool hasFab;
  final double top;
  final double maxWidth;

  const HubPage({
    super.key,
    required this.children,
    this.controller,
    this.hasFab = false,
    this.top = HubSpacing.xs,
    this.maxWidth = HubSpacing.maxContentWidth,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : HubLayoutScope.availableWidthOf(context);
        final listView = ListView(
          controller: controller,
          physics: AppTheme.scrollPhysics,
          padding: hubPagePadding(
            context,
            top: top,
            hasFab: hasFab,
            maxWidth: maxWidth,
            availableWidth: width,
          ),
          children: children,
        );
        return constraints.hasBoundedWidth
            ? listView
            : SizedBox(width: width, child: listView);
      },
    );
  }
}

/// Subtle tinted pill badge replacing clunky default Material Chips.
class StatusPill extends StatelessWidget {
  final String label;
  final Color backgroundColor;
  final Color textColor;
  final IconData? icon;
  final double fontSize;

  const StatusPill({
    super.key,
    required this.label,
    required this.backgroundColor,
    required this.textColor,
    this.icon,
    this.fontSize = HubFontSize.caption,
  });

  /// Pill coloured by meaning: `StatusPill.role(label: 'Đã trả',
  /// role: HubColors.success(context))`.
  StatusPill.role({
    Key? key,
    required String label,
    required HubColorRole role,
    IconData? icon,
    double fontSize = HubFontSize.caption,
  }) : this(
          key: key,
          label: label,
          backgroundColor: role.tint,
          textColor: role.onTint,
          icon: icon,
          fontSize: fontSize,
        );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: HubSpacing.sm, vertical: HubSpacing.xxs),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(100),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: fontSize + 2, color: textColor),
            const SizedBox(width: HubSpacing.xxs),
          ],
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: fontSize,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                  letterSpacing: -0.1,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Circular gradient monogram avatar for people & family members.
/// Two-letter monogram for an avatar: first letters of the first and last
/// word of a name. Text in brackets ("Con Trai (Hùng)", "(Chi 1)") and words
/// that do not start with a letter are skipped, so labels never show "C(" or
/// "N1". Returns "?" when nothing usable is left.
String personInitials(String name) {
  final words = name
      .replaceAll(RegExp(r'\(.*?\)'), ' ')
      .trim()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty && RegExp(r'^\p{L}', unicode: true).hasMatch(w))
      .toList();
  if (words.isEmpty) return '?';
  final first = words.first.characters.first;
  if (words.length == 1) return first.toUpperCase();
  return '$first${words.last.characters.first}'.toUpperCase();
}

class PersonMonogramAvatar extends StatelessWidget {
  final String name;
  final String? avatarPath;
  final double size;
  final Color startColor;
  final Color endColor;
  final Color? ringColor;
  final IconData? badgeIcon;

  const PersonMonogramAvatar({
    super.key,
    required this.name,
    this.avatarPath,
    this.size = 44,
    this.startColor = AppTheme.primaryEmerald,
    this.endColor = AppTheme.primaryEmeraldDark,
    this.ringColor,
    this.badgeIcon,
  });

  String get _initials => personInitials(name);

  @override
  Widget build(BuildContext context) {
    final trimmedAvatar = avatarPath?.trim();
    final hasAvatar = trimmedAvatar != null && trimmedAvatar.isNotEmpty;
    final monogram = Text(
      _initials,
      style: TextStyle(
        color: Colors.white,
        fontSize: size * 0.36,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
      ),
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: [startColor, endColor],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: ringColor != null
                ? Border.all(color: ringColor!, width: 2)
                : null,
            boxShadow: [
              BoxShadow(
                color: endColor.withValues(alpha: 0.22),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: hasAvatar
              ? ClipOval(
                  child: SizedBox(
                    width: size,
                    height: size,
                    child: HubRemoteImage(
                      pathOrRef: trimmedAvatar,
                      width: size,
                      height: size,
                      fit: BoxFit.cover,
                      placeholder: Center(child: monogram),
                      fallback: Center(child: monogram),
                    ),
                  ),
                )
              : monogram,
        ),
        if (badgeIcon != null)
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              width: size * 0.38,
              height: size * 0.38,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 4,
                  ),
                ],
              ),
              child: Icon(badgeIcon, size: size * 0.24, color: AppTheme.primaryAmber),
            ),
          ),
      ],
    );
  }
}

/// Decorative subtle geometric background motif for Hero Banner cards (lunar arcs & rings).
class HeritagePatternPainter extends CustomPainter {
  final Color color;
  const HeritagePatternPainter({this.color = const Color(0x18FFFFFF)});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final center = Offset(size.width * 0.88, size.height * 0.24);
    for (final r in [36.0, 62.0, 92.0, 128.0]) {
      canvas.drawCircle(center, r, paint);
    }

    // Subtle lotus arc
    final arcPaint = Paint()
      ..color = color.withValues(alpha: color.a * 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    final rect = Rect.fromCircle(
      center: Offset(size.width * 0.12, size.height * 1.1),
      radius: 90,
    );
    canvas.drawArc(rect, -math.pi, math.pi, false, arcPaint);
  }

  @override
  bool shouldRepaint(covariant HeritagePatternPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Subtle soft icon tile used inside grouped list rows.
class SoftIconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color? backgroundColor;
  final double size;

  const SoftIconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.backgroundColor,
    this.size = 42,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor ?? color.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Icon(icon, color: color, size: size * 0.52),
    );
  }
}

/// Groups related form inputs inside a spacious full-screen form page.
class HubFormSection extends StatelessWidget {
  final String? title;
  final List<Widget> children;

  const HubFormSection({
    super.key,
    this.title,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null) ...[
          Padding(
            padding: const EdgeInsets.only(left: HubSpacing.xxs, bottom: HubSpacing.xs),
            child: Text(
              title!,
              style: TextStyle(
                fontSize: HubFontSize.small,
                fontWeight: FontWeight.w700,
                color: AppTheme.muted(context),
              ),
            ),
          ),
        ],
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ],
    );
  }
}

/// Bố cục trình soạn thảo trên màn rộng: [main] là cột viết (được cao hết
/// màn, có thể chứa `Expanded`), [side] là cột thông tin bên phải (cuộn).
typedef HubFormWideLayout = ({List<Widget> main, List<Widget> side});

/// Opens a full-screen, keyboard-friendly Material 3 form page instead of a cramped AlertDialog.
/// [onSave] returns true to close the form page, or false to keep it open on validation error.
/// [wideBuilder]: từ 840px, mở trang soạn thảo toàn màn hai cột thay cho hộp
/// thoại (dùng cho bài viết dài). Màn hẹp vẫn dùng [builder].
Future<void> openFullScreenForm({
  required BuildContext context,
  required String title,
  String? saveLabel,
  Color? accentColor,
  String? deleteLabel,
  FutureOr<void> Function()? onDelete,
  List<Widget> Function(BuildContext pageContext, StateSetter setFormState)?
      extraBottomActions,
  required FutureOr<bool> Function(
          BuildContext pageContext, StateSetter setFormState)
      onSave,
  required List<Widget> Function(
          BuildContext pageContext, StateSetter setFormState)
      builder,
  HubFormWideLayout Function(BuildContext pageContext, StateSetter setFormState)?
      wideBuilder,
}) {
  final width = MediaQuery.sizeOf(context).width;
  if (width >= HubBreakpoints.expanded && wideBuilder != null) {
    return Navigator.of(context).push(
      HubPageRoute<void>(
        fullscreenDialog: true,
        builder: (routeCtx) => _FullScreenFormScaffold(
          title: title,
          saveLabel: saveLabel ?? context.l10n.commonSave,
          accentColor: accentColor,
          deleteLabel: deleteLabel,
          onDelete: onDelete,
          extraBottomActions: extraBottomActions,
          onSave: onSave,
          builder: builder,
          wideBuilder: wideBuilder,
        ),
      ),
    );
  }
  if (width >= HubBreakpoints.expanded) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => Dialog(
        backgroundColor: AppTheme.canvasColor(dialogCtx),
        surfaceTintColor: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        insetPadding: const EdgeInsets.symmetric(
          horizontal: HubSpacing.lg,
          vertical: HubSpacing.lg,
        ),
        shape: RoundedRectangleBorder(borderRadius: HubRadius.lgAll),
        constraints: BoxConstraints(
          minWidth: 360,
          maxWidth: HubBreakpoints.maxFormWidth,
          maxHeight: math.min(
            MediaQuery.sizeOf(dialogCtx).height * 0.88,
            760.0,
          ),
        ),
        child: _FullScreenFormScaffold(
          title: title,
          saveLabel: saveLabel ?? context.l10n.commonSave,
          accentColor: accentColor,
          deleteLabel: deleteLabel,
          onDelete: onDelete,
          extraBottomActions: extraBottomActions,
          onSave: onSave,
          builder: builder,
          asDialog: true,
        ),
      ),
    );
  }
  return Navigator.of(context).push(
    HubPageRoute<void>(
      fullscreenDialog: true,
      builder: (routeCtx) => _FullScreenFormScaffold(
        title: title,
        saveLabel: saveLabel ?? context.l10n.commonSave,
        accentColor: accentColor,
        deleteLabel: deleteLabel,
        onDelete: onDelete,
        extraBottomActions: extraBottomActions,
        onSave: onSave,
        builder: builder,
      ),
    ),
  );
}

class _FullScreenFormScaffold extends StatefulWidget {
  final String title;
  final String saveLabel;
  final Color? accentColor;
  final String? deleteLabel;
  final FutureOr<void> Function()? onDelete;
  final List<Widget> Function(BuildContext pageContext, StateSetter setFormState)?
      extraBottomActions;
  final FutureOr<bool> Function(
          BuildContext pageContext, StateSetter setFormState)
      onSave;
  final List<Widget> Function(
          BuildContext pageContext, StateSetter setFormState)
      builder;
  final HubFormWideLayout Function(
          BuildContext pageContext, StateSetter setFormState)?
      wideBuilder;
  final bool asDialog;

  const _FullScreenFormScaffold({
    required this.title,
    required this.saveLabel,
    this.accentColor,
    this.deleteLabel,
    this.onDelete,
    this.extraBottomActions,
    required this.onSave,
    required this.builder,
    this.wideBuilder,
    this.asDialog = false,
  });

  @override
  State<_FullScreenFormScaffold> createState() =>
      _FullScreenFormScaffoldState();
}

class _FullScreenFormScaffoldState extends State<_FullScreenFormScaffold> {
  bool _saving = false;
  bool _confirmingLeave = false;

  // Unsaved-changes check: a choice made through the form's setState
  // (chips, dates, pickers) or any text field differing from when the
  // form opened.
  final _bodyKey = GlobalKey();
  bool _ready = false;
  bool _touched = false;
  List<String> _initialTexts = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _initialTexts = _texts();
      _ready = true;
    });
  }

  void _formSetState(VoidCallback fn) {
    setState(fn);
    if (_ready) _touched = true;
  }

  List<String> _texts() {
    final out = <String>[];
    void visit(Element e) {
      final w = e.widget;
      if (w is EditableText) out.add(w.controller.text);
      e.visitChildren(visit);
    }

    final root = _bodyKey.currentContext;
    if (root is Element) root.visitChildren(visit);
    return out;
  }

  bool get _hasChanges {
    if (!_ready) return false;
    if (_touched) return true;
    final now = _texts();
    if (now.length != _initialTexts.length) return true;
    for (var i = 0; i < now.length; i++) {
      if (now[i] != _initialTexts[i]) return true;
    }
    return false;
  }

  Future<void> _confirmLeave() async {
    if (_confirmingLeave) return;
    if (!_hasChanges) {
      Navigator.of(context).pop();
      return;
    }
    _confirmingLeave = true;
    try {
      final leave = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(ctx.l10n.commonDiscardChangesTitle),
          content: Text(ctx.l10n.commonDiscardChangesBody),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.l10n.commonDiscardChanges)),
            FilledButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.l10n.commonStay)),
          ],
        ),
      );
      if (leave == true && mounted) Navigator.of(context).pop();
    } finally {
      _confirmingLeave = false;
    }
  }

  Future<void> _handleSave() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final shouldClose = await widget.onSave(context, _formSetState);
      if (shouldClose && mounted) {
        HubHaptics.light();
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _deleteButton(BuildContext context) => OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppTheme.loveRoseDark,
          side: BorderSide(
            color: AppTheme.loveRose.withValues(alpha: 0.45),
          ),
          minimumSize: const Size(double.infinity, 48),
        ),
        icon: const Icon(Icons.delete_outline_rounded, size: 20),
        label: Text(widget.deleteLabel ?? context.l10n.commonDeleteThisItem),
        onPressed: () {
          final navigator = Navigator.of(context);
          deleteWithUndo(
            context,
            state: FamilyHubScope.of(context),
            message: context.l10n.commonDeleted,
            delete: () => widget.onDelete!(),
          );
          navigator.pop();
        },
      );

  /// Trang soạn thảo hai cột cho màn rộng: viết bên trái (cao hết màn),
  /// thông tin bên phải; nút Lưu luôn ở góc trên.
  Widget _buildWide(BuildContext context, List<Widget> extras) {
    final layout = widget.wideBuilder!(context, _formSetState);
    final color = AppTheme.readableOnWhiteText(
      Theme.of(context).colorScheme.primary,
    );
    final width = MediaQuery.sizeOf(context).width;
    final sideWidth = width >= HubBreakpoints.large ? 380.0 : 320.0;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: HubEscShortcut(
        enabled: true,
        onEscape: _confirmLeave,
        child: Scaffold(
          appBar: AppBar(
            leading: CloseButton(onPressed: _confirmLeave),
            title: Text(widget.title),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: HubSpacing.md),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: color,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(120, 44),
                  ),
                  onPressed: _saving ? null : _handleSave,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_rounded, size: 20),
                  label: Text(widget.saveLabel),
                ),
              ),
            ],
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1360),
              child: Row(
                key: _bodyKey,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        HubSpacing.lg,
                        HubSpacing.sm,
                        HubSpacing.lg,
                        HubSpacing.lg,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: layout.main,
                      ),
                    ),
                  ),
                  VerticalDivider(width: 1, color: AppTheme.divider(context)),
                  SizedBox(
                    width: sideWidth,
                    child: SingleChildScrollView(
                      physics: AppTheme.scrollPhysics,
                      padding: const EdgeInsets.fromLTRB(
                        HubSpacing.md,
                        HubSpacing.sm,
                        HubSpacing.md,
                        HubSpacing.lg,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ...layout.side,
                          if (extras.isNotEmpty) ...[
                            HubGap.lg,
                            ...extras,
                          ],
                          if (widget.onDelete != null) ...[
                            HubGap.xl,
                            _deleteButton(context),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // The save button is the screen's primary action: same theme colour on
    // every form (follows seasons), not the module's accent.
    final color = AppTheme.readableOnWhiteText(
      Theme.of(context).colorScheme.primary,
    );
    final extras = widget.extraBottomActions?.call(context, _formSetState) ?? const [];
    if (widget.wideBuilder != null) return _buildWide(context, extras);
    final isMedium = !widget.asDialog &&
        MediaQuery.sizeOf(context).width >= HubBreakpoints.medium;

    final bodyColumn = Column(
      key: _bodyKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...widget.builder(context, _formSetState),
        if (extras.isNotEmpty) ...[
          HubGap.lg,
          ...extras,
        ],
        if (widget.onDelete != null) ...[
          HubGap.xl,
          _deleteButton(context),
        ],
      ],
    );

    final saveButton = FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        minimumSize: const Size(double.infinity, 52),
      ),
      onPressed: _saving ? null : _handleSave,
      child: _saving
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : Text(widget.saveLabel),
    );

    final saveBar = DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        border: Border(
          top: BorderSide(color: AppTheme.divider(context)),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          HubSpacing.md,
          HubSpacing.sm,
          HubSpacing.md,
          HubSpacing.sm,
        ),
        child: isMedium
            ? HubContentFrame(
                maxWidth: HubBreakpoints.maxFormWidth,
                child: saveButton,
              )
            : saveButton,
      ),
    );

    final scrollBody = SingleChildScrollView(
      physics: AppTheme.scrollPhysics,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(
        HubSpacing.md,
        HubSpacing.sm,
        HubSpacing.md,
        HubSpacing.lg,
      ),
      child: isMedium
          ? HubContentFrame(
              maxWidth: HubBreakpoints.maxFormWidth,
              child: bodyColumn,
            )
          : bodyColumn,
    );

    if (widget.asDialog) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _confirmLeave();
        },
        child: HubEscShortcut(
          enabled: true,
          trapFocusScope: true,
          onEscape: _confirmLeave,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  HubSpacing.md,
                  HubSpacing.xs,
                  HubSpacing.xs,
                  HubSpacing.xs,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.title,
                        style: HubText.title(context).copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    CloseButton(onPressed: _confirmLeave),
                  ],
                ),
              ),
              Divider(height: 1, color: AppTheme.divider(context)),
              Flexible(child: scrollBody),
              saveBar,
            ],
          ),
        ),
      );
    }

    // One save button, pinned under the form: always reachable without
    // scrolling and lifted above the keyboard because it sits in the body
    // (which the Scaffold resizes), not in the app bar.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: scrollBody),
              saveBar,
            ],
          ),
        ),
      ),
    );
  }
}

/// Deletes at once and shows "Đã xoá · Hoàn tác" instead of asking "Bạn có
/// chắc không?" first. [delete] runs immediately; tapping Hoàn tác restores a
/// snapshot taken just before it. Use [confirmDeleteDialog] only for deletes
/// that cannot be restored.
void deleteWithUndo(
  BuildContext context, {
  required FamilyHubState state,
  required String message,
  required VoidCallback delete,
}) {
  final snapshot = state.takeUndoSnapshot();
  HubHaptics.light();
  delete();
  // Chụp cả bản ngay sau khi xoá: khi đang đồng bộ, hoàn tác chỉ trả lại
  // phần xoá này, không xoá thay đổi của máy khác.
  final after = state.takeUndoSnapshot();
  showHubSnackBar(
    context,
    message,
    icon: Icons.delete_outline_rounded,
    accentColor: const Color(0xFFFDA4AF),
    duration: const Duration(seconds: 5),
    onUndo: () => state.restoreUndoSnapshot(snapshot, after: after),
  );
}

/// Việc "Xoá" khi vuốt sang trái một dòng: xoá ngay, có Hoàn tác
/// ([deleteWithUndo]). Dùng chung cho mọi danh sách có vuốt.
HubRowSwipe hubSwipeDelete(
  BuildContext context, {
  required FamilyHubState state,
  required String message,
  required VoidCallback delete,
  String? label,
}) =>
    HubRowSwipe(
      label: label ?? context.l10n.commonDelete,
      icon: Icons.delete_outline_rounded,
      danger: true,
      onAction: () => deleteWithUndo(context, state: state, message: message, delete: delete),
    );

/// Asks before a delete that cannot be undone. Say what will be lost in
/// [message]; the red button names the action ("Xoá vĩnh viễn" by default).
/// Prefer deleting at once with an "Hoàn tác" SnackBar ([showHubSnackBar]
/// with onUndo) when the item can be restored.
Future<bool> confirmDeleteDialog(
  BuildContext context, {
  required String title,
  String? message,
  String? confirmLabel,
}) =>
    showHubDialog(
      context: context,
      title: title,
      message: message ?? context.l10n.commonDeleteForeverBody,
      confirmLabel: confirmLabel ?? context.l10n.vaultDeleteForever,
      cancelLabel: context.l10n.commonKeep,
      danger: true,
    );

/// Secondary "delete" button used in detail sheets: red text, light red
/// outline. Filled red is kept for the final confirm dialog only.
ButtonStyle hubDangerOutlinedStyle(BuildContext context) =>
    OutlinedButton.styleFrom(
      foregroundColor: AppTheme.accentText(context, AppTheme.loveRose),
      side: BorderSide(color: AppTheme.loveRose.withValues(alpha: 0.45)),
    );

/// Button label that stays on one line: shrinks slightly instead of
/// wrapping when two buttons share a row or text is large.
Widget hubButtonLabel(String text) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(text, maxLines: 1, softWrap: false),
    );

/// One line in a member list (Gia đình tab, Settings → Thành viên).
/// Name · relation · one status line in plain text (no pills, so nothing
/// wraps), and fixed-width action slots on the right so icons line up in a
/// column whether or not a row has a phone number or can be invited.
class HubMemberRow extends StatelessWidget {
  final String name;
  final String? avatarPath;
  final String relation;
  final String accessLabel;
  final Color accessColor;
  final List<String> extraStatus;
  final bool isAdmin;

  /// Right-hand actions; `null` keeps an empty slot so columns stay aligned.
  final List<Widget?> actions;
  final VoidCallback? onTap;

  const HubMemberRow({
    super.key,
    required this.name,
    this.avatarPath,
    required this.relation,
    required this.accessLabel,
    required this.accessColor,
    this.extraStatus = const [],
    this.isAdmin = false,
    this.actions = const [],
    this.onTap,
  });

  static const double slotWidth = 44;

  @override
  Widget build(BuildContext context) {
    final muted = AppTheme.muted(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
            HubSpacing.md, HubSpacing.sm, HubSpacing.xs, HubSpacing.sm),
        child: Row(
          children: [
            PersonMonogramAvatar(
              name: name,
              avatarPath: avatarPath,
              size: 44,
              startColor: accessColor,
              endColor: accessColor.withValues(alpha: 0.78),
              badgeIcon: isAdmin ? Icons.workspace_premium_rounded : null,
            ),
            const SizedBox(width: HubSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: HubText.title(context),
                  ),
                  if (relation.isNotEmpty)
                    Text(
                      relation,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: HubText.caption(context),
                    ),
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(
                        text: accessLabel,
                        style: TextStyle(
                          color: AppTheme.accentText(context, accessColor),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      for (final s in extraStatus)
                        TextSpan(text: ' · $s', style: TextStyle(color: muted)),
                    ]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: HubFontSize.caption),
                  ),
                ],
              ),
            ),
            for (final a in actions)
              SizedBox(width: slotWidth, child: Center(child: a)),
          ],
        ),
      ),
    );
  }
}

/// "Hôm nay" / "Ngày mai" / "Còn 5 ngày" — never "Còn 0 ngày".
String daysLeftLabel(int days, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (days) {
    <= 0 => t.commonToday,
    1 => t.commonTomorrow,
    _ => t.commonDaysLeft(days),
  };
}

/// How many rows a long list shows at first and adds per "Xem thêm".
const kHubPageSize = 20;

/// "Xem thêm (còn N)" under a long list.
class HubLoadMore extends StatelessWidget {
  final int remaining;
  final VoidCallback onPressed;
  const HubLoadMore({super.key, required this.remaining, required this.onPressed});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: HubSpacing.xs),
        child: Center(
          child: OutlinedButton.icon(
            icon: const Icon(Icons.expand_more_rounded, size: 18),
            label: Text(context.l10n.commonLoadMoreRemaining(remaining)),
            onPressed: () {
              HubHaptics.selection();
              onPressed();
            },
          ),
        ),
      );
}

/// Shows the first [kHubPageSize] of [items] through [builder], then a
/// "Xem thêm" button that adds another page. Back to one page when
/// [resetKey] changes (another filter or search).
class HubPaged<T> extends StatefulWidget {
  final List<T> items;
  final Widget Function(BuildContext context, List<T> visible) builder;
  final Object? resetKey;
  final int pageSize;
  const HubPaged({
    super.key,
    required this.items,
    required this.builder,
    this.resetKey,
    this.pageSize = kHubPageSize,
  });

  @override
  State<HubPaged<T>> createState() => _HubPagedState<T>();
}

class _HubPagedState<T> extends State<HubPaged<T>> {
  late int _count = widget.pageSize;

  @override
  void didUpdateWidget(covariant HubPaged<T> old) {
    super.didUpdateWidget(old);
    if (old.resetKey != widget.resetKey) _count = widget.pageSize;
  }

  @override
  Widget build(BuildContext context) {
    final visible = widget.items.take(_count).toList();
    final remaining = widget.items.length - visible.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        widget.builder(context, visible),
        if (remaining > 0)
          HubLoadMore(
            remaining: remaining,
            onPressed: () => setState(() => _count += widget.pageSize),
          ),
      ],
    );
  }
}

/// Small action at the end of a row or under a card ("Xác nhận", "Duyệt",
/// "Đã trả"): 34pt tall, tight padding, so it does not outweigh the row.
/// [outlined] for the secondary choice ("Từ chối").
class HubRowAction extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool outlined;
  final Color? background;
  final Color? foreground;
  const HubRowAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.outlined = false,
    this.background,
    this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    const size = Size(0, 34);
    const pad = EdgeInsets.symmetric(horizontal: HubSpacing.sm);
    const text = TextStyle(
        fontFamily: AppTheme.fontFamily, fontSize: HubFontSize.small, fontWeight: FontWeight.w700);
    if (outlined) {
      return OutlinedButton(
        style: OutlinedButton.styleFrom(
          minimumSize: size,
          padding: pad,
          visualDensity: VisualDensity.compact,
          textStyle: text,
          foregroundColor: foreground,
        ),
        onPressed: onPressed,
        child: Text(label),
      );
    }
    return FilledButton.tonal(
      style: FilledButton.styleFrom(
        minimumSize: size,
        padding: pad,
        visualDensity: VisualDensity.compact,
        textStyle: text,
        backgroundColor: background,
        foregroundColor: foreground,
      ),
      onPressed: onPressed,
      child: Text(label),
    );
  }
}
