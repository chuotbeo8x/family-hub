import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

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

/// Standardized floating SnackBar with optional icon and 1-tap Undo action.
void showHubSnackBar(
  BuildContext context,
  String message, {
  IconData? icon,
  Color? accentColor,
  String? undoLabel,
  VoidCallback? onUndo,
  Duration duration = const Duration(seconds: 3),
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: duration,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        shape: RoundedRectangleBorder(borderRadius: HubRadius.smAll),
        content: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: accentColor ?? const Color(0xFF34D399)),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Text(
                message,
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        action: onUndo != null
            ? SnackBarAction(
                label: undoLabel ?? 'Hoàn tác',
                textColor: const Color(0xFF6EE7B7),
                onPressed: () {
                  HubHaptics.selection();
                  onUndo();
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
              ? const Color(0xFF475569)
              : const Color(0xFFCBD5E1),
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
    return SoftSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SoftIconBadge(icon: icon, color: color, size: 52),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.ink(context),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              height: 1.45,
              color: AppTheme.muted(context),
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 14),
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

    return Row(
      children: [
        Tooltip(
          message: allTooltip,
          child: Material(
            color: allSelected
                ? (dark ? AppTheme.primaryEmerald : AppTheme.inkPrimary)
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
                        ? (dark ? AppTheme.primaryEmerald : AppTheme.inkPrimary)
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
        const SizedBox(width: 8),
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
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppTheme.surfaceSecondary(context),
        borderRadius: HubRadius.smAll,
      ),
      child: Row(
        children: [
          for (final item in items)
            Expanded(
              child: GestureDetector(
                onTap: () {
                  if (item.value != value) {
                    HubHaptics.selection();
                    onChanged(item.value);
                  }
                },
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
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
                        const SizedBox(width: 5),
                      ],
                      Flexible(
                        child: Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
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

  const SoftSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.gradient,
    this.borderRadius,
    this.border,
    this.boxShadow,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    final radius = borderRadius ?? HubRadius.mdAll;
    final resolvedColor = color == null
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
              color: AppTheme.border(context),
              width: 1,
            ),
        boxShadow: boxShadow ?? (dark ? const [] : AppTheme.softShadow),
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

    return onTap != null ? _PressableScale(child: content) : content;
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
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
              color: AppTheme.ink(context),
            ),
          ),
        ),
        if (trailing != null)
          trailing!
        else if (actionLabel != null && onAction != null)
          GestureDetector(
            onTap: onAction,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Text(
                actionLabel!,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.onTintEmerald(context),
                ),
              ),
            ),
          ),
      ],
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
    this.fontSize = 11.5,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(100),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: fontSize + 2, color: textColor),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
              color: textColor,
              letterSpacing: -0.1,
            ),
          ),
        ],
      ),
    );
  }
}

/// Circular gradient monogram avatar for people & family members.
class PersonMonogramAvatar extends StatelessWidget {
  final String name;
  final double size;
  final Color startColor;
  final Color endColor;
  final Color? ringColor;
  final IconData? badgeIcon;

  const PersonMonogramAvatar({
    super.key,
    required this.name,
    this.size = 44,
    this.startColor = AppTheme.primaryEmerald,
    this.endColor = AppTheme.primaryEmeraldDark,
    this.ringColor,
    this.badgeIcon,
  });

  String get _initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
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
          child: Text(
            _initials,
            style: TextStyle(
              color: Colors.white,
              fontSize: size * 0.36,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
            ),
          ),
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
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              title!,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppTheme.muted(context),
              ),
            ),
          ),
        ],
        SoftSurfaceCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ],
    );
  }
}

/// Opens a full-screen, keyboard-friendly Material 3 form page instead of a cramped AlertDialog.
/// [onSave] returns true to close the form page, or false to keep it open on validation error.
Future<void> openFullScreenForm({
  required BuildContext context,
  required String title,
  String saveLabel = 'Lưu',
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
}) {
  return Navigator.of(context).push(
    HubPageRoute<void>(
      fullscreenDialog: true,
      builder: (routeCtx) => _FullScreenFormScaffold(
        title: title,
        saveLabel: saveLabel,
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

  const _FullScreenFormScaffold({
    required this.title,
    required this.saveLabel,
    this.accentColor,
    this.deleteLabel,
    this.onDelete,
    this.extraBottomActions,
    required this.onSave,
    required this.builder,
  });

  @override
  State<_FullScreenFormScaffold> createState() =>
      _FullScreenFormScaffoldState();
}

class _FullScreenFormScaffoldState extends State<_FullScreenFormScaffold> {
  bool _saving = false;

  Future<void> _handleSave() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final shouldClose = await widget.onSave(context, setState);
      if (shouldClose && mounted) {
        HubHaptics.light();
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.accentColor ?? AppTheme.primaryEmerald;
    final extras = widget.extraBottomActions?.call(context, setState) ?? const [];

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.title,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: color,
                foregroundColor: Colors.white,
                minimumSize: const Size(76, 38),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: HubRadius.pillAll,
                ),
              ),
              onPressed: _saving ? null : _handleSave,
              child: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(widget.saveLabel),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: AppTheme.scrollPhysics,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...widget.builder(context, setState),
              const SizedBox(height: 22),
              if (extras.isNotEmpty) ...[
                ...extras,
                const SizedBox(height: 10),
              ],
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: color,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 52),
                ),
                onPressed: _saving ? null : _handleSave,
                child: Text(widget.saveLabel),
              ),
              if (widget.onDelete != null) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.loveRoseDark,
                    side: BorderSide(
                      color: AppTheme.loveRose.withValues(alpha: 0.45),
                    ),
                    minimumSize: const Size(double.infinity, 48),
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 19),
                  label: Text(widget.deleteLabel ?? 'Xóa mục này'),
                  onPressed: () async {
                    final confirmed = await confirmDeleteDialog(
                      context,
                      title: widget.deleteLabel ?? 'Xác nhận xóa',
                      message:
                          'Mục này sẽ bị xóa khỏi danh sách và không thể hoàn tác. Bạn chắc chắn muốn xóa?',
                    );
                    if (!confirmed) return;
                    await widget.onDelete!();
                    if (context.mounted) Navigator.of(context).pop();
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows a mandatory confirmation dialog before any destructive delete action.
Future<bool> confirmDeleteDialog(
  BuildContext context, {
  required String title,
  String? message,
  String confirmLabel = 'Xóa',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(
        message ??
            'Hành động này sẽ xóa vĩnh viễn mục đã chọn. Bạn có chắc chắn muốn tiếp tục?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Hủy'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppTheme.loveRose),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result == true;
}
