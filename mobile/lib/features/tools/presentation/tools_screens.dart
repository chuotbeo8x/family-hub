import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/utils/lunar_calendar.dart';
import '../../../core/utils/tu_vi.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/utils/hub_clock.dart';
import '../../../core/utils/date_format.dart';

// Tiện ích on Today: a small grid of mini apps. Web ones open in an in-app
// browser tab (Custom Tab), the rest are built in.

IconData _iconFor(String id) => switch (id) {
      'karaoke' => Icons.mic_external_on_rounded,
      'split' => Icons.call_split_rounded,
      'wheel' => Icons.casino_outlined,
      'tuvi' => Icons.auto_awesome_rounded,
      _ => Icons.apps_rounded,
    };

Color _colorFor(String id) => switch (id) {
      'karaoke' => AppTheme.accentViolet,
      'split' => AppTheme.primaryEmerald,
      'wheel' => AppTheme.primaryAmber,
      'tuvi' => AppTheme.accentIndigo,
      _ => AppTheme.accentIndigo,
    };

Future<void> openMiniApp(BuildContext context, MiniApp app) async {
  if (app.isWeb) {
    final ok = await launchUrl(Uri.parse(app.url!), mode: LaunchMode.inAppBrowserView);
    if (!ok && context.mounted) {
      showHubSnackBar(context, context.l10n.toolsCannotOpen(app.titleIn(context.l10n)));
    }
    return;
  }
  final page = switch (app.id) {
    'split' => const SplitScreen(),
    'wheel' => const WheelScreen(),
    'tuvi' => const TuViScreen(),
    _ => null,
  };
  if (page != null) {
    await Navigator.of(context).push(HubPageRoute<void>(builder: (_) => page));
  }
}

/// The Today section: up to 4 tiles in one row.
class ToolsSection extends StatelessWidget {
  const ToolsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final apps = miniApps.take(4).toList();
    return Row(
      children: [
        for (var i = 0; i < apps.length; i++) ...[
          if (i > 0) const SizedBox(width: HubSpacing.xs),
          Expanded(child: _ToolTile(app: apps[i])),
        ],
      ],
    );
  }
}

class _ToolTile extends StatelessWidget {
  final MiniApp app;
  const _ToolTile({required this.app});

  @override
  Widget build(BuildContext context) {
    final color = _colorFor(app.id);
    return SoftSurfaceCard(
      padding: const EdgeInsets.symmetric(vertical: HubSpacing.sm, horizontal: HubSpacing.xxs),
      onTap: () => openMiniApp(context, app),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SoftIconBadge(icon: _iconFor(app.id), color: color, size: 40),
          const SizedBox(height: HubSpacing.xs),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(app.titleIn(context.l10n),
                maxLines: 1,
                style: TextStyle(
                    fontSize: HubFontSize.caption,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink(context))),
          ),
        ],
      ),
    );
  }
}

// =========================================================================
// CHIA TIỀN
// =========================================================================

class SplitScreen extends StatelessWidget {
  const SplitScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final list = state.splits;
    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(title: Text(context.l10n.toolsSplit)),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_rounded),
        label: Text(context.l10n.toolsNewSplit),
        onPressed: () => showSplitForm(context),
      ),
      body: list.isEmpty
          ? HubEmptyState(
              icon: Icons.call_split_rounded,
              title: context.l10n.toolsNoSplits,
              subtitle: context.l10n.toolsNoSplitsHint,
            )
          : ListView(
              physics: AppTheme.scrollPhysics,
              padding: hubPagePadding(context, top: 8, bottom: HubSpacing.fabSafe),
              children: [
                SectionHeader(title: context.l10n.toolsHistory),
                HubGap.xs,
                HubPaged<SplitRecord>(
                  items: list,
                  builder: (context, visible) => HubListGroup(children: [
                  for (final r in visible)
                    HubListRow(
                      icon: r.settled ? Icons.check_circle_rounded : Icons.call_split_rounded,
                      iconColor: r.settled ? HubColors.success(context).fg : AppTheme.primaryEmerald,
                      title: '${r.title} · ${state.maskedVnd(r.total)}',
                      subtitle: context.l10n.toolsDatePeople(formatDdMmYyyy(r.at), r.shares.length),
                      meta: r.settled
                          ? context.l10n.toolsSettled
                          : context.l10n.toolsPaidOfTotal(state.maskedVnd(r.advancedTotal), state.maskedVnd(r.total)),
                      onTap: () => openSplitDetail(context, r.id),
                      swipeId: 'split-${r.id}',
                      swipeLeft: hubSwipeDelete(
                        context,
                        state: state,
                        message: context.l10n.commonDeleted,
                        delete: () => state.removeSplit(r.id),
                      ),
                    ),
                  ]),
                ),
              ],
            ),
    );
  }
}

Future<void> openSplitDetail(BuildContext context, String id) => Navigator.of(context)
    .push(HubPageRoute<void>(builder: (_) => SplitDetailScreen(splitId: id)));

class SplitDetailScreen extends StatelessWidget {
  final String splitId;
  const SplitDetailScreen({super.key, required this.splitId});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final r = state.splits.where((x) => x.id == splitId).firstOrNull;
    if (r == null) return Scaffold(appBar: AppBar());
    final transfers = r.transfers;
    final danger = HubColors.danger(context);
    final ok = HubColors.success(context);
    return PopScope(
      onPopInvokedWithResult: (_, result) =>
          FocusManager.instance.primaryFocus?.unfocus(),
      child: Scaffold(
        backgroundColor: AppTheme.canvasColor(context),
        appBar: AppBar(title: Text(r.title)),
        body: ListView(
          physics: AppTheme.scrollPhysics,
          padding: hubPagePadding(context, top: 8, bottom: HubSpacing.xl),
          children: [
            SoftSurfaceCard(
              padding: const EdgeInsets.all(HubSpacing.md),
              onTap: () => _editTotal(context, state, r),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(state.maskedVnd(r.total), style: HubText.display(context)),
                        Text(
                          r.missing > 0
                              ? context.l10n.toolsSummaryLineMissing(
                                  formatDdMmYyyy(r.at), state.maskedVnd(r.advancedTotal), state.maskedVnd(r.missing))
                              : context.l10n.toolsSummaryLine(formatDdMmYyyy(r.at), state.maskedVnd(r.advancedTotal)),
                          style: HubText.caption(context),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.edit_outlined, size: 18, color: AppTheme.muted(context)),
                ],
              ),
            ),
            HubGap.md,
            SectionHeader(title: context.l10n.toolsEachPerson),
            HubGap.xxs,
            Text(context.l10n.toolsAdvancedHint, style: HubText.caption(context)),
            HubGap.xs,
            for (var i = 0; i < r.shares.length; i++) ...[
              SoftSurfaceCard(
                padding: const EdgeInsets.fromLTRB(HubSpacing.md, HubSpacing.sm, HubSpacing.sm, HubSpacing.sm),
                child: Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () => _editWeight(context, state, r, i),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              r.shares[i].weight == 1
                                  ? r.shares[i].name
                                  : context.l10n.toolsNameShares(r.shares[i].name, _w(r.shares[i].weight)),
                              style: HubText.title(context).copyWith(fontWeight: FontWeight.w700),
                            ),
                            Text(context.l10n.toolsMustPay(state.maskedVnd(r.shares[i].amount)), style: HubText.caption(context)),
                            Builder(builder: (_) {
                              final b = r.shares[i].balance;
                              if (b == 0) {
                                return Text(r.shares[i].advanced > 0 ? context.l10n.toolsSettled : '',
                                    style: HubText.caption(context).copyWith(color: ok.fg));
                              }
                              return Text(
                                b > 0 ? context.l10n.toolsGetsBack(state.maskedVnd(b)) : context.l10n.toolsPayMore(state.maskedVnd(-b)),
                                style: HubText.bodySmall(context).copyWith(
                                    fontWeight: FontWeight.w700, color: b > 0 ? ok.fg : danger.fg),
                              );
                            }),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 130,
                      child: _AdvancedField(
                        key: ValueKey('${r.id}_$i'),
                        initial: r.shares[i].advanced,
                        onDone: (v) => state.setSplitAdvanced(r.id, i, v),
                      ),
                    ),
                  ],
                ),
              ),
              HubGap.xs,
            ],
            HubGap.sm,
            SectionHeader(title: context.l10n.toolsTransfers),
            HubGap.xs,
            if (r.advancedTotal == 0)
              Text(context.l10n.toolsEnterAdvanced, style: HubText.bodySmall(context))
            else if (r.overpaid > 0)
              Text(
                  context.l10n.toolsOverpaid(state.maskedVnd(r.overpaid)),
                  style: HubText.bodySmall(context).copyWith(color: HubColors.danger(context).fg))
            else if (transfers.isEmpty)
              Text(r.missing > 0 ? context.l10n.toolsNoTransfersYet : context.l10n.toolsAllSettled,
                  style: HubText.bodySmall(context))
            else
              HubListGroup(children: [
                for (final t in transfers)
                  HubListRow(
                    icon: Icons.east_rounded,
                    iconColor: AppTheme.primaryEmerald,
                    title: context.l10n.toolsTransferLine(t.from, t.to),
                    trailing: Text(state.maskedVnd(t.amount),
                        style: HubText.title(context).copyWith(fontWeight: FontWeight.w700)),
                  ),
              ]),
            if (r.missing > 0 && r.advancedTotal > 0) ...[
              HubGap.xs,
              Text(context.l10n.toolsMissingHint(state.maskedVnd(r.missing)),
                  style: HubText.caption(context)),
            ],
            HubGap.lg,
            OutlinedButton.icon(
              style: hubDangerOutlinedStyle(context).copyWith(
                  minimumSize: const WidgetStatePropertyAll(Size(double.infinity, 48))),
              icon: const Icon(Icons.delete_outline_rounded),
              label: Text(context.l10n.commonRemoveFromHistory),
              onPressed: () {
                Navigator.pop(context);
                deleteWithUndo(context,
                    state: state, message: context.l10n.commonDeleted, delete: () => state.removeSplit(r.id));
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editTotal(BuildContext context, FamilyHubState state, SplitRecord r) async {
    final ctrl = TextEditingController(text: '${r.total}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.l10n.toolsTotal),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(suffixText: vndSign),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.l10n.commonCancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.l10n.commonSave)),
        ],
      ),
    );
    if (ok == true) state.setSplitTotal(r.id, parseMoney(ctrl.text));
  }

  Future<void> _editWeight(BuildContext context, FamilyHubState state, SplitRecord r, int i) {
    var w = r.shares[i].weight;
    return showHubAdaptiveSheet<void>(
      context: context,
      dialogMaxWidth: 420,
      sheetMaxWidth: HubBreakpoints.maxFormWidth,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final isDialog = ctx.hubUsesDialogOverlay;
          return SafeArea(
            top: !isDialog,
            child: Padding(
              padding: const EdgeInsets.all(HubSpacing.md),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!isDialog) ...[
                    const HubSheetHandle(),
                    HubGap.sm,
                    Text(ctx.l10n.toolsHowManyShares(r.shares[i].name), style: HubText.heading(ctx)),
                  ] else
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            ctx.l10n.toolsHowManyShares(r.shares[i].name),
                            style: HubText.heading(ctx),
                          ),
                        ),
                        const CloseButton(),
                      ],
                    ),
                  Text(ctx.l10n.toolsSharesExample, style: HubText.caption(ctx)),
                  HubGap.md,
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton.outlined(
                        tooltip: ctx.l10n.toolsHalfLess,
                        onPressed: w > 0.5 ? () => setSheet(() => w -= 0.5) : null,
                        icon: const Icon(Icons.remove_rounded),
                      ),
                      SizedBox(
                        width: 90,
                        child: Text(ctx.l10n.toolsShares(_w(w)), textAlign: TextAlign.center, style: HubText.heading(ctx)),
                      ),
                      IconButton.outlined(
                        tooltip: ctx.l10n.toolsHalfMore,
                        onPressed: () => setSheet(() => w += 0.5),
                        icon: const Icon(Icons.add_rounded),
                      ),
                    ],
                  ),
                  HubGap.md,
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size(double.infinity, 48)),
                    onPressed: () {
                      state.setSplitWeight(r.id, i, w);
                      Navigator.pop(ctx);
                    },
                    child: Text(ctx.l10n.commonSave),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// "Đã ứng" box: saves when the field loses focus or on Done.
class _AdvancedField extends StatefulWidget {
  final int initial;
  final ValueChanged<int> onDone;
  const _AdvancedField({super.key, required this.initial, required this.onDone});

  @override
  State<_AdvancedField> createState() => _AdvancedFieldState();
}

class _AdvancedFieldState extends State<_AdvancedField> {
  late final _ctrl =
      TextEditingController(text: widget.initial == 0 ? '' : '${widget.initial}');
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _save();
    });
  }

  @override
  void didUpdateWidget(covariant _AdvancedField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initial != widget.initial && !_focus.hasFocus) {
      final next = widget.initial == 0 ? '' : '${widget.initial}';
      if (_ctrl.text != next) {
        _ctrl.value = TextEditingValue(
          text: next,
          selection: TextSelection.collapsed(offset: next.length),
        );
      }
    }
  }

  void _save() {
    final v = parseMoney(_ctrl.text);
    if (v != widget.initial) widget.onDone(v);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _ctrl,
        focusNode: _focus,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.end,
        onSubmitted: (_) => _save(),
        onTapOutside: (_) => _focus.unfocus(),
        decoration: InputDecoration(labelText: context.l10n.toolsAdvanced, isDense: true, suffixText: vndSign),
      );
}

String _w(double w) =>
    w == w.roundToDouble() ? '${w.toInt()}' : w.toStringAsFixed(1).replaceAll('.', ',');

Future<void> showSplitForm(BuildContext context) {
  final state = FamilyHubScope.of(context);
  final titleCtrl = TextEditingController();
  final totalCtrl = TextEditingController();
  final namesCtrl = TextEditingController();
  return openFullScreenForm(
    context: context,
    title: context.l10n.toolsNewSplit,
    saveLabel: context.l10n.commonCreate,
    onSave: (pageCtx, _) {
      final total = parseMoney(totalCtrl.text);
      final names = parseNames(namesCtrl.text);
      if (total <= 0 || names.isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.toolsNeedTotalAndNames);
        return false;
      }
      final r = state.addSplit(title: titleCtrl.text, total: total, names: names);
      if (r == null) {
        showHubSnackBar(pageCtx, pageCtx.l10n.toolsNeedTotalAndNames);
        return false;
      }
      Navigator.pop(pageCtx);
      openSplitDetail(context, r.id);
      return false;
    },
    builder: (ctx, setForm) {
      final total = parseMoney(totalCtrl.text);
      final names = parseNames(namesCtrl.text);
      return [
        HubFormSection(
          title: ctx.l10n.toolsExpense,
          children: [
            TextField(
              controller: titleCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: ctx.l10n.toolsSplitFor),
            ),
            HubGap.sm,
            TextField(
              controller: totalCtrl,
              keyboardType: TextInputType.number,
              onChanged: (_) => setForm(() {}),
              decoration: InputDecoration(labelText: ctx.l10n.toolsTotal, suffixText: vndSign),
            ),
            HubGap.sm,
            TextField(
              controller: namesCtrl,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => setForm(() {}),
              decoration: InputDecoration(labelText: ctx.l10n.toolsWho),
            ),
            if (names.isNotEmpty) ...[
              HubGap.xs,
              Text(
                total > 0
                    ? ctx.l10n.toolsPerPerson(
                        names.length,
                        formatVnd(splitAmounts(total, List.filled(names.length, 1.0)).first),
                      )
                    : ctx.l10n.toolsPeopleList(names.length, names.join(', ')),
                style: HubText.caption(ctx),
              ),
            ],
            HubGap.xs,
            Text(ctx.l10n.toolsSplitHint,
                style: HubText.caption(ctx)),
          ],
        ),
      ];
    },
  );
}

// =========================================================================
// VÒNG QUAY
// =========================================================================

class WheelScreen extends StatefulWidget {
  const WheelScreen({super.key});

  @override
  State<WheelScreen> createState() => _WheelScreenState();
}

class _WheelScreenState extends State<WheelScreen> with SingleTickerProviderStateMixin {
  static const _maxOptions = 16;
  late final AnimationController _spin =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));
  final _rnd = math.Random();
  // Mỗi lựa chọn một ô riêng (dễ thấy, dễ sửa hơn một ô gõ dấu phẩy).
  final List<TextEditingController> _fields = [];
  double _from = 0;
  double _to = 0;
  String? _result;
  List<String> _options = const [];
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _options = FamilyHubScope.of(context).wheelOptions;
      _resetFields(_options);
    }
  }

  void _resetFields(List<String> values) {
    for (final c in _fields) {
      c.dispose();
    }
    _fields
      ..clear()
      ..addAll(values.map((v) => TextEditingController(text: v)));
    // Luôn có ít nhất 2 ô trống để gõ, không điền sẵn.
    while (_fields.length < 2) {
      _fields.add(TextEditingController());
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    for (final c in _fields) {
      c.dispose();
    }
    super.dispose();
  }

  double get _angle => _from + (_to - _from) * Curves.easeOutCubic.transform(_spin.value);

  void _sync() {
    if (_spin.isAnimating) return;
    setState(() {
      _options = _fields
          .map((c) => c.text.trim())
          .where((t) => t.isNotEmpty)
          .take(_maxOptions)
          .toList();
      _result = null;
    });
    FamilyHubScope.of(context).setWheelOptions(_options);
  }

  void _addField() {
    if (_spin.isAnimating || _fields.length >= _maxOptions) return;
    setState(() => _fields.add(TextEditingController()));
  }

  void _removeField(int i) {
    if (_spin.isAnimating) return;
    final c = _fields.removeAt(i);
    c.dispose();
    if (_fields.length < 2) _fields.add(TextEditingController());
    _sync();
  }

  void _go() {
    FocusScope.of(context).unfocus();
    if (_options.length < 2 || _spin.isAnimating) return;
    final n = _options.length;
    final pick = _rnd.nextInt(n);
    final winner = _options[pick];
    final seg = 2 * math.pi / n;
    // Pointer is at the top: land the middle of [pick] under it.
    final target = -(pick + 0.5) * seg;
    final base = _angle % (2 * math.pi);
    _from = base;
    _to = target - 2 * math.pi * 6;
    while (_to > base - 2 * math.pi * 5) {
      _to -= 2 * math.pi;
    }
    setState(() => _result = null);
    HubHaptics.light();
    _spin.forward(from: 0).then((_) {
      if (mounted) setState(() => _result = winner);
      HubHaptics.medium();
    });
  }

  Widget _wheel(BuildContext context, bool ready) {
    return AspectRatio(
      aspectRatio: 1,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: HubClickable(
              borderRadius: HubRadius.pillAll,
              onTap: _go,
              child: AnimatedBuilder(
                animation: _spin,
                builder: (ctx, _) => CustomPaint(
                  size: Size.infinite,
                  painter: _WheelPainter(
                    options: ready ? _options : const [],
                    angle: _angle,
                    textColor: Colors.white,
                    empty: AppTheme.surfaceSecondary(context),
                  ),
                ),
              ),
            ),
          ),
          Icon(Icons.arrow_drop_down_rounded, size: 48, color: AppTheme.ink(context)),
        ],
      ),
    );
  }

  Widget _resultAndButton(BuildContext context, bool ready) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Text(
            !ready
                ? context.l10n.toolsNeedTwoOptions
                : (_result == null ? context.l10n.toolsTapToSpin : context.l10n.toolsResult(_result!)),
            style: _result == null ? HubText.bodySmall(context) : HubText.display(context),
            textAlign: TextAlign.center,
          ),
        ),
        HubGap.md,
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size(double.infinity, 52)),
          icon: const Icon(Icons.refresh_rounded),
          label: Text(context.l10n.toolsSpin),
          onPressed: ready ? _go : null,
        ),
      ],
    );
  }

  Widget _optionsCard(BuildContext context, List<String> dishes) {
    // Chấm màu của ô thứ i khớp với màu lát thứ i trên vòng quay (chỉ tính
    // các ô đã có chữ).
    var filled = 0;
    final n = _options.length;
    return SoftSurfaceCard(
      padding: const EdgeInsets.fromLTRB(HubSpacing.md, HubSpacing.sm, HubSpacing.xs, HubSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: HubSpacing.sm),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.toolsOptions,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: HubText.title(context).copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                Text('${_options.length}/$_maxOptions', style: HubText.caption(context)),
              ],
            ),
          ),
          HubGap.xs,
          for (var i = 0; i < _fields.length; i++)
            Builder(builder: (_) {
              final hasText = _fields[i].text.trim().isNotEmpty;
              final colorIndex = hasText ? filled++ : -1;
              final dot = colorIndex < 0 || colorIndex >= n
                  ? AppTheme.divider(context)
                  : _WheelPainter.colorAt(colorIndex, n);
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: HubSpacing.xxs),
                child: Row(
                  children: [
                    Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: HubSpacing.sm),
                    Expanded(
                      child: TextField(
                        key: ValueKey('wheel_option_$i'),
                        controller: _fields[i],
                        enabled: !_spin.isAnimating,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.next,
                        onChanged: (_) => _sync(),
                        onSubmitted: (_) {
                          if (i == _fields.length - 1) _addField();
                        },
                        decoration: InputDecoration(
                          hintText: context.l10n.toolsOptionN(i + 1),
                          isDense: true,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: context.l10n.toolsRemoveOption,
                      icon: const Icon(Icons.close_rounded, size: 20),
                      color: AppTheme.muted(context),
                      onPressed: _spin.isAnimating ? null : () => _removeField(i),
                    ),
                  ],
                ),
              );
            }),
          HubGap.xs,
          Padding(
            padding: const EdgeInsets.only(right: HubSpacing.sm),
            child: Wrap(
              spacing: HubSpacing.xs,
              runSpacing: HubSpacing.xs,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.add_rounded, size: 20),
                  label: Text(context.l10n.toolsAddOption),
                  onPressed: (_spin.isAnimating || _fields.length >= _maxOptions) ? null : _addField,
                ),
                if (dishes.length >= 2)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.restaurant_rounded, size: 18),
                    label: Text(context.l10n.toolsWhatToEat),
                    onPressed: _spin.isAnimating
                        ? null
                        : () {
                            final pick = ([...dishes]..shuffle()).take(8).toList();
                            setState(() => _resetFields(pick));
                            _sync();
                          },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final dishes = state.dishes.map((d) => d.name).toList();
    final ready = _options.length >= 2;
    final wide = context.hubUsesSplitView;
    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(title: Text(context.l10n.toolsWheel)),
      body: wide
          // Màn rộng: vòng quay bên trái, danh sách lựa chọn bên phải.
          ? Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        physics: AppTheme.scrollPhysics,
                        padding: const EdgeInsets.fromLTRB(
                            HubSpacing.lg, HubSpacing.sm, HubSpacing.lg, HubSpacing.xl),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 520),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _wheel(context, ready),
                                HubGap.md,
                                _resultAndButton(context, ready),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 400,
                      child: SingleChildScrollView(
                        physics: AppTheme.scrollPhysics,
                        padding: const EdgeInsets.fromLTRB(
                            0, HubSpacing.sm, HubSpacing.lg, HubSpacing.xl),
                        child: _optionsCard(context, dishes),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              physics: AppTheme.scrollPhysics,
              padding: hubPagePadding(context, top: 8, bottom: HubSpacing.xl),
              children: [
                _wheel(context, ready),
                HubGap.md,
                _resultAndButton(context, ready),
                HubGap.lg,
                _optionsCard(context, dishes),
              ],
            ),
    );
  }
}

class _WheelPainter extends CustomPainter {
  final List<String> options;
  final double angle;
  final Color textColor;
  final Color empty;
  _WheelPainter({required this.options, required this.angle, required this.textColor, required this.empty});

  static const _colors = [
    Color(0xFF059669),
    Color(0xFFD97706),
    Color(0xFF0284C7),
    Color(0xFFE11D48),
    Color(0xFF7C3AED),
    Color(0xFF0D9488),
  ];

  /// Màu lát thứ [i] khi vòng có [n] lát (giống hệt lúc vẽ).
  static Color colorAt(int i, int n) {
    if (i == n - 1 && n > 1 && i % _colors.length == 0) return _colors[1];
    return _colors[i % _colors.length];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.min(size.width, size.height) / 2;
    final c = Offset(size.width / 2, size.height / 2);
    final n = options.length;
    if (n == 0) {
      canvas.drawCircle(c, r, Paint()..color = empty);
      canvas.drawCircle(c, r * 0.12, Paint()..color = Colors.white);
      return;
    }
    final seg = 2 * math.pi / n;
    final paint = Paint();
    for (var i = 0; i < n; i++) {
      // Segment i starts at the top (−π/2) and goes clockwise.
      final start = -math.pi / 2 + angle + i * seg;
      // Last slice must not share a colour with the first one.
      paint.color = colorAt(i, n);
      canvas.drawArc(Rect.fromCircle(center: c, radius: r), start, seg, true, paint);
      final mid = start + seg / 2;
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(mid);
      final tp = TextPainter(
        text: TextSpan(
          text: options[i],
          style: TextStyle(
              fontFamily: AppTheme.fontFamily,
              color: textColor,
              fontSize: n > 8 ? 12 : 15,
              fontWeight: FontWeight.w700),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: r * 0.7);
      tp.paint(canvas, Offset(r * 0.25, -tp.height / 2));
      canvas.restore();
    }
    canvas.drawCircle(c, r * 0.12, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _WheelPainter old) =>
      old.angle != angle || old.options != options;
}

// =========================================================================
// TỬ VI & XEM NGÀY (tham khảo)
// =========================================================================

/// Someone to read: name, lunar birth year, gender.
typedef TuViPerson = ({String name, int year, bool male});

List<TuViPerson> tuViPeople(FamilyHubState state) {
  final out = <TuViPerson>[];
  for (final m in state.spaceSettings(AppSpace.family).members) {
    final p = state.personForId(m.effectivePersonId);
    final y = p?.birthYear ??
        birthYearOf(m.birthDate) ??
        birthYearOf(p?.birthDate);
    if (y == null || y < 1900) continue;
    out.add((name: m.name, year: y, male: p?.gender != PersonGender.female));
  }
  return out;
}

class TuViScreen extends StatefulWidget {
  const TuViScreen({super.key});

  @override
  State<TuViScreen> createState() => _TuViScreenState();
}

class _TuViScreenState extends State<TuViScreen> {
  int _tab = 0;
  DateTime _day = dateOnly(hubNow());
  final List<TuViPerson> _extra = [];
  int? _a;
  int? _b;

  int get _lunarYear =>
      VietnameseLunarCalendar.solarToLunar(SolarDate.fromDateTime(hubNow())).year;

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final people = [...tuViPeople(state), ..._extra];
    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(title: Text(context.l10n.toolsTuViTitle)),
      body: ListView(
        physics: AppTheme.scrollPhysics,
        padding: hubPagePadding(context, top: 8, bottom: HubSpacing.xl),
        children: [
          HubSegmentedBar<int>(
            value: _tab,
            onChanged: (v) => setState(() => _tab = v),
            items: [
              (value: 0, label: context.l10n.toolsThisYear, icon: null),
              (value: 1, label: context.l10n.toolsMatch, icon: null),
              (value: 2, label: context.l10n.toolsDayCheck, icon: null),
            ],
          ),
          HubGap.md,
          ...switch (_tab) {
            0 => _yearTab(context, people),
            1 => _matchTab(context, people),
            _ => _dayTab(context, people),
          },
          HubGap.md,
          Text(context.l10n.toolsFolkNote,
              textAlign: TextAlign.center, style: HubText.caption(context)),
        ],
      ),
    );
  }

  Widget _addPersonButton(BuildContext context) => OutlinedButton.icon(
        icon: const Icon(Icons.person_add_alt_rounded),
        label: Text(context.l10n.toolsOtherPerson),
        onPressed: () => _addPerson(context),
      );

  List<Widget> _yearTab(BuildContext context, List<TuViPerson> people) {
    final ly = _lunarYear;
    return [
      Text(context.l10n.toolsYearCanChi(VietnameseLunarCalendar.getCanChiYear(ly), '$ly'), style: HubText.heading(context)),
      HubGap.sm,
      if (people.isEmpty)
        Text(context.l10n.toolsNoBirthYears,
            style: HubText.bodySmall(context)),
      for (final p in people) ...[
        _personCard(context, p, ly),
        HubGap.sm,
      ],
      _addPersonButton(context),
    ];
  }

  Widget _personCard(BuildContext context, TuViPerson p, int ly) {
    final age = tuoiMu(p.year, ly);
    final star = starOf(age, male: p.male);
    final sn = starNotes[star]!;
    final kl = kimLau(age);
    final ho = hoangOc(age);
    final tamTai = isTamTai(p.year, ly);
    final good = HubColors.success(context), bad = HubColors.danger(context), mid = HubColors.warning(context);
    final starRole = sn.level > 0 ? good : (sn.level < 0 ? bad : mid);
    final t = context.l10n;
    Widget line(String label, String value, {HubColorRole? role}) => Padding(
          padding: const EdgeInsets.only(top: HubSpacing.xxs),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 96, child: Text(label, style: HubText.caption(context))),
              Expanded(
                child: Text(value,
                    style: HubText.bodySmall(context).copyWith(
                        fontWeight: FontWeight.w600, color: role?.fg)),
              ),
            ],
          ),
        );
    return SoftSurfaceCard(
      padding: const EdgeInsets.all(HubSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(p.name, style: HubText.title(context).copyWith(fontWeight: FontWeight.w700)),
          Text(
            t.toolsPersonLine(VietnameseLunarCalendar.getCanChiYear(p.year), '${p.year}', tvGiap[chiOfYear(p.year)],
                p.male ? t.toolsMaleLower : t.toolsFemaleLower, '$age'),
            style: HubText.caption(context),
          ),
          HubGap.xs,
          line(t.toolsElement, napAm(p.year)),
          line(t.toolsStar, '$star (${starLevelLabel(sn.level, t).toLowerCase()}). ${sn.note}', role: starRole),
          line(t.toolsTamTai, tamTai ? t.toolsTamTaiYes : t.toolsNotAffected,
              role: tamTai ? bad : null),
          // Weddings and building only make sense for grown-ups.
          if (age >= 18) ...[
            line(t.toolsKimLau, kl == null ? t.toolsKimLauOk : t.toolsKimLauBad(kl),
                role: kl == null ? null : bad),
            line(t.toolsBuildHouse, ho.good ? t.toolsBuildOk(ho.name) : t.toolsBuildBad(ho.name),
                role: ho.good ? null : bad),
          ],
        ],
      ),
    );
  }

  List<Widget> _matchTab(BuildContext context, List<TuViPerson> people) {
    if (people.length < 2) {
      return [
        Text(context.l10n.toolsNeedTwoPeople, style: HubText.bodySmall(context)),
        HubGap.sm,
        _addPersonButton(context),
      ];
    }
    final a = (_a ?? 0).clamp(0, people.length - 1);
    final b = (_b ?? 1).clamp(0, people.length - 1);
    Widget picker(int value, ValueChanged<int> onPick) => Wrap(
          spacing: HubSpacing.xs,
          runSpacing: HubSpacing.xs,
          children: [
            for (var i = 0; i < people.length; i++)
              ChoiceChip(
                label: Text('${people[i].name} (${people[i].year})'),
                selected: value == i,
                onSelected: (_) => setState(() => onPick(i)),
              ),
          ],
        );
    final r = hopTuoi(people[a].year, people[b].year);
    final role = r.score > 0
        ? HubColors.success(context)
        : (r.score < 0 ? HubColors.danger(context) : HubColors.warning(context));
    return [
      Text(context.l10n.toolsFirstPerson, style: HubText.caption(context)),
      HubGap.xxs,
      picker(a, (i) => _a = i),
      HubGap.sm,
      Text(context.l10n.toolsSecondPerson, style: HubText.caption(context)),
      HubGap.xxs,
      picker(b, (i) => _b = i),
      HubGap.md,
      SoftSurfaceCard(
        role: role,
        boxShadow: const [],
        padding: const EdgeInsets.all(HubSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              r.score > 0
                  ? context.l10n.toolsCompatible
                  : (r.score < 0 ? context.l10n.toolsNotVeryCompatible : context.l10n.toolsNeutral),
              style: HubText.heading(context).copyWith(color: role.onTint),
            ),
            HubGap.xs,
            for (final n in r.notes)
              Padding(
                padding: const EdgeInsets.only(top: HubSpacing.xxs),
                child: Text('• $n', style: HubText.bodySmall(context).copyWith(color: role.onTint)),
              ),
          ],
        ),
      ),
      HubGap.sm,
      _addPersonButton(context),
    ];
  }

  List<Widget> _dayTab(BuildContext context, List<TuViPerson> people) {
    final d = readDay(_day);
    final clash = [for (final p in people) if (dayClashes(_day, p.year)) p.name];
    final good = HubColors.success(context), bad = HubColors.danger(context);
    return [
      Row(
        children: [
          IconButton(
            tooltip: context.l10n.toolsPrevDay,
            icon: const Icon(Icons.chevron_left_rounded),
            onPressed: () => setState(
              () => _day = DateTime(_day.year, _day.month, _day.day - 1),
            ),
          ),
          Expanded(
            child: InkWell(
              onTap: () async {
                final p = await showDatePicker(
                  context: context,
                  firstDate: DateTime(1950),
                  lastDate: DateTime(2100),
                  initialDate: _day,
                );
                if (p != null) setState(() => _day = dateOnly(p));
              },
              child: Column(
                children: [
                  Text(
                      context.l10n.commonWeekdayDate(weekdayName(_day.weekday, context.l10n), formatDdMmYyyy(_day)),
                      style: HubText.heading(context)),
                  Text(
                      d.lunar.leap
                          ? context.l10n.toolsLunarLeapLine('${d.lunar.day}/${d.lunar.month}', d.canChi)
                          : context.l10n.toolsLunarLine('${d.lunar.day}/${d.lunar.month}', d.canChi),
                      style: HubText.caption(context)),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: context.l10n.toolsNextDay,
            icon: const Icon(Icons.chevron_right_rounded),
            onPressed: () => setState(
              () => _day = DateTime(_day.year, _day.month, _day.day + 1),
            ),
          ),
        ],
      ),
      HubGap.sm,
      SoftSurfaceCard(
        role: d.hoangDao ? good : bad,
        boxShadow: const [],
        padding: const EdgeInsets.all(HubSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(d.hoangDao ? context.l10n.toolsGoodDay(d.god) : context.l10n.toolsBadDay(d.god),
                style: HubText.heading(context).copyWith(color: (d.hoangDao ? good : bad).onTint)),
            HubGap.xs,
            Text(context.l10n.toolsTrucLine(d.truc, d.trucNote),
                style: HubText.bodySmall(context).copyWith(color: (d.hoangDao ? good : bad).onTint)),
          ],
        ),
      ),
      HubGap.sm,
      HubListGroup(children: [
        HubListRow(
          icon: Icons.schedule_rounded,
          iconColor: AppTheme.primaryAmber,
          title: context.l10n.toolsGoodHours,
          subtitle: d.hours,
        ),
        if (people.isNotEmpty)
          HubListRow(
            icon: clash.isEmpty ? Icons.check_circle_outline_rounded : Icons.warning_amber_rounded,
            iconColor: clash.isEmpty ? good.fg : bad.fg,
            title: clash.isEmpty ? context.l10n.toolsNoClash : context.l10n.toolsClash(clash.join(', ')),
            subtitle: clash.isEmpty ? null : context.l10n.toolsClashHint,
          ),
      ]),
    ];
  }

  Future<void> _addPerson(BuildContext context) async {
    final nameCtrl = TextEditingController();
    final yearCtrl = TextEditingController();
    var male = true;
    await openFullScreenForm(
      context: context,
      title: context.l10n.toolsOtherPerson,
      saveLabel: context.l10n.commonView,
      onSave: (pageCtx, _) {
        final y = int.tryParse(yearCtrl.text.trim());
        if (y == null || y < 1900 || y > _lunarYear) {
          showHubSnackBar(pageCtx, pageCtx.l10n.toolsNeedLunarYear);
          return false;
        }
        setState(() => _extra.add((
              name: nameCtrl.text.trim().isEmpty ? pageCtx.l10n.commonYearN(y) : nameCtrl.text.trim(),
              year: y,
              male: male,
            )));
        return true;
      },
      builder: (ctx, setForm) => [
        HubFormSection(
          title: ctx.l10n.toolsPersonToCheck,
          children: [
            TextField(
              controller: nameCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: ctx.l10n.toolsNameOptional),
            ),
            HubGap.sm,
            TextField(
              controller: yearCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: ctx.l10n.toolsLunarBirthYear),
            ),
            HubGap.sm,
            HubSegmentedBar<bool>(
              value: male,
              onChanged: (v) => setForm(() => male = v),
              items: [
                (value: true, label: ctx.l10n.commonMale, icon: null),
                (value: false, label: ctx.l10n.commonFemale, icon: null),
              ],
            ),
            HubGap.xs,
            Text(ctx.l10n.toolsViewOnly, style: HubText.caption(ctx)),
          ],
        ),
      ],
    );
  }
}
