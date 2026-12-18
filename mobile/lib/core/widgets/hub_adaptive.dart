import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

/// 4 muc kich thuoc cua so theo chuan Material 3.
enum HubWindowClass {
  compact,
  medium,
  expanded,
  large,
}

/// Phan loai cua so theo chieu rong [width] (px).
HubWindowClass hubWindowClassOf(double width) {
  if (width >= HubBreakpoints.large) return HubWindowClass.large;
  if (width >= HubBreakpoints.expanded) return HubWindowClass.expanded;
  if (width >= HubBreakpoints.medium) return HubWindowClass.medium;
  return HubWindowClass.compact;
}

/// Tien ich doc kich thuoc cua so cap vo app tu [BuildContext].
extension HubWindowContext on BuildContext {
  HubWindowClass get hubWindowClass =>
      hubWindowClassOf(MediaQuery.sizeOf(this).width);

  bool get isCompactWindow => hubWindowClass == HubWindowClass.compact;

  bool get isMediumOrWider =>
      MediaQuery.sizeOf(this).width >= HubBreakpoints.medium;

  bool get hubUsesSplitView =>
      MediaQuery.sizeOf(this).width >= HubBreakpoints.expanded;

  bool get hubUsesDialogOverlay =>
      MediaQuery.sizeOf(this).width >= HubBreakpoints.expanded;

  bool get isLargeWindow => hubWindowClass == HubWindowClass.large;
}

/// Pham vi cung cap be rong thuc te cua vung noi dung sau khi da tru thanh dieu huong doc.
class HubLayoutScope extends InheritedWidget {
  final double availableWidth;

  const HubLayoutScope({
    super.key,
    required this.availableWidth,
    required super.child,
  });

  static double? maybeWidthOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<HubLayoutScope>()
        ?.availableWidth;
  }

  static double availableWidthOf(BuildContext context) {
    return maybeWidthOf(context) ?? MediaQuery.sizeOf(context).width;
  }

  @override
  bool updateShouldNotify(covariant HubLayoutScope oldWidget) =>
      oldWidget.availableWidth != availableWidth;
}

/// Khung bo cuc thich ung 4 muc cho vo app (chi nhan slot khung va boc [HubLayoutScope]).
class HubAdaptiveScaffold extends StatelessWidget {
  final PreferredSizeWidget? appBar;
  final Widget body;
  final Widget? bottomNavigationBar;
  final Widget? compactRail;
  final Widget? expandedSidebar;
  final Widget? floatingActionButton;
  final Color? backgroundColor;
  final bool showAppBarOnExpanded;

  const HubAdaptiveScaffold({
    super.key,
    this.appBar,
    required this.body,
    this.bottomNavigationBar,
    this.compactRail,
    this.expandedSidebar,
    this.floatingActionButton,
    this.backgroundColor,
    this.showAppBarOnExpanded = false,
  });

  Widget _buildScopedBody(double fallbackWidth) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width =
            constraints.hasBoundedWidth ? constraints.maxWidth : fallbackWidth;
        return HubLayoutScope(
          availableWidth: width,
          child: body,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final windowClass = hubWindowClassOf(width);

        switch (windowClass) {
          case HubWindowClass.compact:
            return Scaffold(
              backgroundColor: backgroundColor,
              appBar: appBar,
              body: _buildScopedBody(width),
              bottomNavigationBar: bottomNavigationBar,
              floatingActionButton: floatingActionButton,
            );
          case HubWindowClass.medium:
            final scoped = _buildScopedBody(width);
            return Scaffold(
              backgroundColor: backgroundColor,
              appBar: appBar,
              body: compactRail != null
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        compactRail!,
                        Expanded(child: scoped),
                      ],
                    )
                  : scoped,
              floatingActionButton: floatingActionButton,
            );
          case HubWindowClass.expanded:
          case HubWindowClass.large:
            final scoped = _buildScopedBody(width);
            return Scaffold(
              backgroundColor: backgroundColor,
              appBar: showAppBarOnExpanded ? appBar : null,
              body: expandedSidebar != null
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        expandedSidebar!,
                        Expanded(child: scoped),
                      ],
                    )
                  : scoped,
              floatingActionButton: floatingActionButton,
            );
        }
      },
    );
  }
}

/// Khung can giua noi dung dua tren be rong thuc te cua vung chua qua [LayoutBuilder].
class HubContentFrame extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;
  final AlignmentGeometry alignment;

  const HubContentFrame({
    super.key,
    required this.child,
    this.maxWidth = HubSpacing.maxContentWidth,
    this.padding,
    this.alignment = Alignment.topCenter,
  });

  @override
  Widget build(BuildContext context) {
    final framed = LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : HubLayoutScope.availableWidthOf(context);
        final targetWidth = math.min(available, maxWidth);
        return Align(
          alignment: alignment,
          child: SizedBox(
            width: targetWidth,
            child: child,
          ),
        );
      },
    );
    if (padding == null) return framed;
    return Padding(
      padding: padding!,
      child: framed,
    );
  }
}

/// Bo cuc Danh sach - Chi tiet tu dong chia 2 khung khi vung chua dat [splitBreakpoint].
class HubListDetail extends StatelessWidget {
  final Widget Function(BuildContext context, bool isSplit) listBuilder;
  final Widget? detailPane;
  final Widget? emptyDetail;
  final double splitBreakpoint;
  final double expandedListWidth;
  final double largeListWidth;
  final bool forceSinglePane;
  final VoidCallback? onCloseDetail;

  const HubListDetail({
    super.key,
    required this.listBuilder,
    this.detailPane,
    this.emptyDetail,
    this.splitBreakpoint = HubBreakpoints.expanded,
    this.expandedListWidth = 340,
    this.largeListWidth = 380,
    this.forceSinglePane = false,
    this.onCloseDetail,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : HubLayoutScope.availableWidthOf(context);
        final isSplit = !forceSinglePane && availableWidth >= splitBreakpoint;

        late final Widget content;
        if (!isSplit) {
          content = HubLayoutScope(
            availableWidth: availableWidth,
            child: Builder(
              builder: (innerCtx) => listBuilder(innerCtx, false),
            ),
          );
        } else {
          final rawListWidth = availableWidth >= HubBreakpoints.large
              ? largeListWidth
              : expandedListWidth;
          final listWidth = math.min(
            rawListWidth,
            math.max(0.0, availableWidth - 1.0),
          );
          final detailWidth = math.max(0.0, availableWidth - listWidth - 1.0);
          final rightPane =
              detailPane ?? emptyDetail ?? const SizedBox.shrink();

          content = Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: listWidth,
                child: HubLayoutScope(
                  availableWidth: listWidth,
                  child: Builder(
                    builder: (innerCtx) => listBuilder(innerCtx, true),
                  ),
                ),
              ),
              const VerticalDivider(width: 1, thickness: 1),
              Expanded(
                child: HubLayoutScope(
                  availableWidth: detailWidth,
                  child: rightPane,
                ),
              ),
            ],
          );
        }

        final bounded = constraints.hasBoundedWidth
            ? content
            : SizedBox(width: availableWidth, child: content);

        return HubEscShortcut(
          enabled: isSplit && onCloseDetail != null,
          onEscape: onCloseDetail,
          child: bounded,
        );
      },
    );
  }
}

/// Mo bottom sheet o man nho/vua (`< 840px`) va Dialog bo goc o man rong (`>= 840px`).
Future<T?> showHubAdaptiveSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double dialogMaxWidth = HubBreakpoints.maxFormWidth,
  double? dialogMaxHeight,
  double sheetMaxWidth = HubBreakpoints.maxFormWidth,
  bool isScrollControlled = true,
  bool useSafeArea = true,
  bool useRootNavigator = false,
  bool barrierDismissible = true,
  Color? backgroundColor,
  ShapeBorder? shape,
  Clip? clipBehavior,
}) {
  final width = MediaQuery.sizeOf(context).width;
  if (width >= HubBreakpoints.expanded) {
    return showDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      useRootNavigator: useRootNavigator,
      useSafeArea: useSafeArea,
      builder: (dialogCtx) {
        final screenHeight = MediaQuery.sizeOf(dialogCtx).height;
        final resolvedMaxHeight =
            dialogMaxHeight ?? math.min(screenHeight * 0.88, 760.0);
        Widget dialog = Dialog(
          backgroundColor: backgroundColor ?? AppTheme.cardColor(dialogCtx),
          surfaceTintColor: Colors.transparent,
          clipBehavior: clipBehavior ?? Clip.antiAlias,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: HubSpacing.lg,
            vertical: HubSpacing.lg,
          ),
          shape: shape ??
              RoundedRectangleBorder(
                borderRadius: HubRadius.lgAll,
              ),
          constraints: BoxConstraints(
            minWidth: math.min(280.0, dialogMaxWidth),
            maxWidth: dialogMaxWidth,
            maxHeight: resolvedMaxHeight,
          ),
          child: builder(dialogCtx),
        );
        if (barrierDismissible) {
          dialog = HubEscShortcut(
            trapFocusScope: true,
            onEscape: () => Navigator.of(dialogCtx).maybePop(),
            child: dialog,
          );
        }
        return dialog;
      },
    );
  }

  final isMedium = width >= HubBreakpoints.medium;
  final effectiveMediumMaxWidth = math.min(
    math.min(dialogMaxWidth, sheetMaxWidth),
    HubBreakpoints.maxFormWidth,
  );
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useSafeArea: useSafeArea,
    useRootNavigator: useRootNavigator,
    isDismissible: barrierDismissible,
    enableDrag: barrierDismissible,
    backgroundColor: backgroundColor ?? AppTheme.cardColor(context),
    clipBehavior: clipBehavior ?? Clip.antiAlias,
    shape: shape ??
        const RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(HubRadius.lg)),
        ),
    constraints:
        isMedium ? BoxConstraints(maxWidth: effectiveMediumMaxWidth) : null,
    builder: builder,
  );
}

/// Vung bam ho tro con tro chuot ban tay, hover muot va tro nang ban phim.
/// Trang thai tinh khong hover giu trong suot hoan toan de khong xe dich pixel dien thoai.
class HubClickable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final BorderRadius? borderRadius;
  final Color? hoverColor;
  final String? semanticLabel;
  final MouseCursor? cursor;

  const HubClickable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.borderRadius,
    this.hoverColor,
    this.semanticLabel,
    this.cursor,
  });

  @override
  State<HubClickable> createState() => _HubClickableState();
}

class _HubClickableState extends State<HubClickable> {
  bool _hovered = false;

  bool get _enabled => widget.onTap != null || widget.onLongPress != null;

  @override
  void didUpdateWidget(covariant HubClickable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_enabled && _hovered) {
      _hovered = false;
    }
  }

  void _setHovered(bool value) {
    if (_hovered == value) return;
    setState(() => _hovered = value);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = _enabled;
    final radius = widget.borderRadius;
    final resolvedHoverColor =
        widget.hoverColor ?? AppTheme.ink(context).withValues(alpha: 0.05);

    return Semantics(
      container: true,
      button: enabled,
      enabled: enabled,
      label: widget.semanticLabel,
      excludeSemantics: widget.semanticLabel != null,
      child: MouseRegion(
        cursor: enabled
            ? (widget.cursor ?? SystemMouseCursors.click)
            : MouseCursor.defer,
        onEnter: enabled ? (_) => _setHovered(true) : null,
        onExit: enabled ? (_) => _setHovered(false) : null,
        child: Material(
          type: MaterialType.transparency,
          borderRadius: radius,
          child: InkWell(
            onTap: widget.onTap,
            onLongPress: widget.onLongPress,
            borderRadius: radius,
            mouseCursor: MouseCursor.defer,
            hoverColor: Colors.transparent,
            focusColor: resolvedHoverColor,
            child: AnimatedContainer(
              duration: HubMotion.of(context, HubMotion.fast),
              curve: HubMotion.curve,
              foregroundDecoration: BoxDecoration(
                borderRadius: radius,
                color: enabled && _hovered
                    ? resolvedHoverColor
                    : Colors.transparent,
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Boc bat phim Escape nhat quan cho cac bang phu va hop thoai.
class HubEscShortcut extends StatelessWidget {
  final VoidCallback? onEscape;
  final Widget child;
  final bool enabled;
  final bool autofocus;
  final bool trapFocusScope;

  const HubEscShortcut({
    super.key,
    this.onEscape,
    required this.child,
    this.enabled = true,
    this.autofocus = true,
    this.trapFocusScope = false,
  });

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (!enabled || onEscape == null) return KeyEventResult.ignored;
    if (event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    final hardware = HardwareKeyboard.instance;
    if (hardware.isControlPressed ||
        hardware.isAltPressed ||
        hardware.isMetaPressed ||
        hardware.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      final focusContext = FocusManager.instance.primaryFocus?.context;
      if (focusContext != null) {
        EditableTextState? editableState;
        if (focusContext is StatefulElement &&
            focusContext.state is EditableTextState) {
          editableState = focusContext.state as EditableTextState;
        } else {
          editableState =
              focusContext.findAncestorStateOfType<EditableTextState>();
        }
        if (editableState != null) {
          final composing = editableState.currentTextEditingValue.composing;
          if (composing.isValid && !composing.isCollapsed) {
            // Nhuong Esc cho IME nen tang va chan DismissIntent cua ModalRoute dong Dialog nham.
            return KeyEventResult.skipRemainingHandlers;
          }
        }
      }
    }
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    onEscape!.call();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final scopedChild = trapFocusScope
        ? FocusScope(
            autofocus: autofocus,
            child: child,
          )
        : child;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onKeyEvent: _handleKeyEvent,
      child: scopedChild,
    );
  }
}

/// Lưới thẻ có chiều cao theo nội dung: các thẻ cùng hàng cao bằng thẻ cao
/// nhất, nên chữ to hay màn hẹp không làm tràn thẻ. Số cột tính như
/// [SliverGridDelegateWithMaxCrossAxisExtent]. [minItemHeight] giữ thẻ không
/// thấp hơn cỡ thiết kế khi nội dung ít.
class HubEqualHeightGrid extends StatelessWidget {
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double maxCrossAxisExtent;
  final double spacing;
  final double minItemHeight;

  const HubEqualHeightGrid({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    required this.maxCrossAxisExtent,
    this.spacing = HubSpacing.sm,
    this.minItemHeight = 0,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = math.max(
          1,
          (constraints.maxWidth / (maxCrossAxisExtent + spacing)).ceil(),
        );
        final rows = <Widget>[];
        for (var start = 0; start < itemCount; start += columns) {
          if (rows.isNotEmpty) rows.add(SizedBox(height: spacing));
          rows.add(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var col = 0; col < columns; col++) ...[
                    if (col > 0) SizedBox(width: spacing),
                    Expanded(
                      child: start + col < itemCount
                          ? ConstrainedBox(
                              constraints:
                                  BoxConstraints(minHeight: minItemHeight),
                              child: itemBuilder(context, start + col),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        );
      },
    );
  }
}
