import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/utils/lunar_calendar.dart';
import '../../../core/utils/tu_vi.dart';
import '../../../core/utils/hub_clock.dart';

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
      showHubSnackBar(context, 'Không mở được ${app.title}. Kiểm tra mạng rồi thử lại.');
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
            child: Text(app.title,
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

int _digits(String s) => int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

String _dmy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

// =========================================================================
// CHIA TIỀN
// =========================================================================

String _vnd(FamilyHubState state, int v) => state.maskMoney('${formatVndDigits(v)} đ');

class SplitScreen extends StatelessWidget {
  const SplitScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final list = state.splits;
    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(title: const Text('Chia tiền')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_rounded),
        label: const Text('Chia khoản mới'),
        onPressed: () => showSplitForm(context),
      ),
      body: list.isEmpty
          ? const HubEmptyState(
              icon: Icons.call_split_rounded,
              title: 'Chưa chia khoản nào',
              subtitle: 'Nhập tổng tiền và những ai cùng chia, sau đó ghi ai đã ứng bao nhiêu.',
            )
          : ListView(
              physics: AppTheme.scrollPhysics,
              padding: hubPagePadding(context, top: 8, bottom: HubSpacing.fabSafe),
              children: [
                const SectionHeader(title: 'Lịch sử'),
                HubGap.xs,
                HubPaged<SplitRecord>(
                  items: list,
                  builder: (context, visible) => HubListGroup(children: [
                  for (final r in visible)
                    HubListRow(
                      icon: r.settled ? Icons.check_circle_rounded : Icons.call_split_rounded,
                      iconColor: r.settled ? HubColors.success(context).fg : AppTheme.primaryEmerald,
                      title: '${r.title} · ${_vnd(state, r.total)}',
                      subtitle: '${_dmy(r.at)} · ${r.shares.length} người',
                      meta: r.settled
                          ? 'Đã đủ'
                          : 'Đã ứng ${_vnd(state, r.advancedTotal)} / ${_vnd(state, r.total)}',
                      onTap: () => openSplitDetail(context, r.id),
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
    return Scaffold(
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
                      Text(_vnd(state, r.total), style: HubText.display(context)),
                      Text(
                        '${_dmy(r.at)} · đã ứng ${_vnd(state, r.advancedTotal)}'
                        '${r.missing > 0 ? ' · còn thiếu ${_vnd(state, r.missing)}' : ''}',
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
          const SectionHeader(title: 'Mỗi người'),
          HubGap.xxs,
          Text('Ai đã bỏ tiền ra trước thì điền vào ô Đã ứng.', style: HubText.caption(context)),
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
                                : '${r.shares[i].name} · ${_w(r.shares[i].weight)} phần',
                            style: HubText.title(context).copyWith(fontWeight: FontWeight.w700),
                          ),
                          Text('Phải đóng ${_vnd(state, r.shares[i].amount)}', style: HubText.caption(context)),
                          Builder(builder: (_) {
                            final b = r.shares[i].balance;
                            if (b == 0) {
                              return Text(r.shares[i].advanced > 0 ? 'Đã đủ' : '',
                                  style: HubText.caption(context).copyWith(color: ok.fg));
                            }
                            return Text(
                              b > 0 ? 'Nhận lại ${_vnd(state, b)}' : 'Đóng thêm ${_vnd(state, -b)}',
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
          const SectionHeader(title: 'Chuyển tiền'),
          HubGap.xs,
          if (r.advancedTotal == 0)
            Text('Nhập cột Đã ứng để biết ai chuyển cho ai.', style: HubText.bodySmall(context))
          else if (r.overpaid > 0)
            Text(
                'Cột Đã ứng cộng lại nhiều hơn tổng ${_vnd(state, r.overpaid)}. '
                'Kiểm tra lại số đã ứng hoặc sửa tổng tiền.',
                style: HubText.bodySmall(context).copyWith(color: HubColors.danger(context).fg))
          else if (transfers.isEmpty)
            Text(r.missing > 0 ? 'Chưa ai phải chuyển cho ai.' : 'Đã đủ, không ai phải chuyển thêm.',
                style: HubText.bodySmall(context))
          else
            HubListGroup(children: [
              for (final t in transfers)
                HubListRow(
                  icon: Icons.east_rounded,
                  iconColor: AppTheme.primaryEmerald,
                  title: '${t.from} chuyển cho ${t.to}',
                  trailing: Text(_vnd(state, t.amount),
                      style: HubText.title(context).copyWith(fontWeight: FontWeight.w700)),
                ),
            ]),
          if (r.missing > 0 && r.advancedTotal > 0) ...[
            HubGap.xs,
            Text('Còn thiếu ${_vnd(state, r.missing)} chưa ai ứng: ai trả thì điền vào cột Đã ứng.',
                style: HubText.caption(context)),
          ],
          HubGap.lg,
          OutlinedButton.icon(
            style: hubDangerOutlinedStyle(context).copyWith(
                minimumSize: const WidgetStatePropertyAll(Size(double.infinity, 48))),
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('Xoá khỏi lịch sử'),
            onPressed: () {
              Navigator.pop(context);
              deleteWithUndo(context,
                  state: state, message: 'Đã xoá.', delete: () => state.removeSplit(r.id));
            },
          ),
        ],
      ),
    );
  }

  Future<void> _editTotal(BuildContext context, FamilyHubState state, SplitRecord r) async {
    final ctrl = TextEditingController(text: '${r.total}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tổng tiền'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(suffixText: 'đ'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Lưu')),
        ],
      ),
    );
    if (ok == true) state.setSplitTotal(r.id, _digits(ctrl.text));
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
                    Text('${r.shares[i].name} đóng mấy phần', style: HubText.heading(ctx)),
                  ] else
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${r.shares[i].name} đóng mấy phần',
                            style: HubText.heading(ctx),
                          ),
                        ),
                        const CloseButton(),
                      ],
                    ),
                  Text('Ví dụ người lớn 1 phần, trẻ con nửa phần.', style: HubText.caption(ctx)),
                  HubGap.md,
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton.outlined(
                        tooltip: 'Bớt nửa phần',
                        onPressed: w > 0.5 ? () => setSheet(() => w -= 0.5) : null,
                        icon: const Icon(Icons.remove_rounded),
                      ),
                      SizedBox(
                        width: 90,
                        child: Text('${_w(w)} phần', textAlign: TextAlign.center, style: HubText.heading(ctx)),
                      ),
                      IconButton.outlined(
                        tooltip: 'Thêm nửa phần',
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
                    child: const Text('Lưu'),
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

  void _save() {
    final v = _digits(_ctrl.text);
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
        decoration: const InputDecoration(labelText: 'Đã ứng', isDense: true, suffixText: 'đ'),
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
    title: 'Chia khoản mới',
    saveLabel: 'Tạo',
    onSave: (pageCtx, _) {
      final total = _digits(totalCtrl.text);
      final names = parseNames(namesCtrl.text);
      if (total <= 0 || names.isEmpty) {
        showHubSnackBar(pageCtx, 'Nhập tổng tiền và tên những người cùng chia.');
        return false;
      }
      final r = state.addSplit(title: titleCtrl.text, total: total, names: names);
      Navigator.pop(pageCtx);
      openSplitDetail(context, r.id);
      return false;
    },
    builder: (ctx, setForm) {
      final total = _digits(totalCtrl.text);
      final names = parseNames(namesCtrl.text);
      return [
        HubFormSection(
          title: 'Khoản chi',
          children: [
            TextField(
              controller: titleCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Chi cho gì (ăn lẩu, đi chơi…)'),
            ),
            HubGap.sm,
            TextField(
              controller: totalCtrl,
              keyboardType: TextInputType.number,
              onChanged: (_) => setForm(() {}),
              decoration: const InputDecoration(labelText: 'Tổng tiền', suffixText: 'đ'),
            ),
            HubGap.sm,
            TextField(
              controller: namesCtrl,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => setForm(() {}),
              decoration: const InputDecoration(labelText: 'Những ai, cách nhau bằng dấu phẩy'),
            ),
            if (names.isNotEmpty) ...[
              HubGap.xs,
              Text(
                total > 0
                    ? '${names.length} người · mỗi người khoảng ${formatVndDigits((total / names.length / 1000).round() * 1000)} đ'
                    : '${names.length} người: ${names.join(', ')}',
                style: HubText.caption(ctx),
              ),
            ],
            HubGap.xs,
            Text('Tạo xong sẽ ghi ai đã ứng bao nhiêu, và đổi số phần nếu có người đóng ít hơn.',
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
    if (_fields.length >= _maxOptions) return;
    setState(() => _fields.add(TextEditingController()));
  }

  void _removeField(int i) {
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
      if (mounted) setState(() => _result = _options[pick]);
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
                ? 'Nhập ít nhất 2 lựa chọn'
                : (_result == null ? 'Chạm vòng quay hoặc bấm Quay' : 'Kết quả: $_result'),
            style: _result == null ? HubText.bodySmall(context) : HubText.display(context),
            textAlign: TextAlign.center,
          ),
        ),
        HubGap.md,
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size(double.infinity, 52)),
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Quay'),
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
                    'Các lựa chọn',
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
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.next,
                        onChanged: (_) => _sync(),
                        onSubmitted: (_) {
                          if (i == _fields.length - 1) _addField();
                        },
                        decoration: InputDecoration(
                          hintText: 'Lựa chọn ${i + 1}',
                          isDense: true,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Bỏ lựa chọn này',
                      icon: const Icon(Icons.close_rounded, size: 20),
                      color: AppTheme.muted(context),
                      onPressed: () => _removeField(i),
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
                  label: const Text('Thêm lựa chọn'),
                  onPressed: _fields.length >= _maxOptions ? null : _addField,
                ),
                if (dishes.length >= 2)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.restaurant_rounded, size: 18),
                    label: const Text('Hôm nay ăn gì'),
                    onPressed: () {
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
      appBar: AppBar(title: const Text('Vòng quay')),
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
        int.tryParse((m.birthDate ?? '').split('/').last) ??
        int.tryParse((p?.birthDate ?? '').split('/').last);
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
  DateTime _day = hubNow();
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
      appBar: AppBar(title: const Text('Tử vi & xem ngày')),
      body: ListView(
        physics: AppTheme.scrollPhysics,
        padding: hubPagePadding(context, top: 8, bottom: HubSpacing.xl),
        children: [
          HubSegmentedBar<int>(
            value: _tab,
            onChanged: (v) => setState(() => _tab = v),
            items: const [
              (value: 0, label: 'Năm nay', icon: null),
              (value: 1, label: 'Hợp tuổi', icon: null),
              (value: 2, label: 'Xem ngày', icon: null),
            ],
          ),
          HubGap.md,
          ...switch (_tab) {
            0 => _yearTab(context, people),
            1 => _matchTab(context, people),
            _ => _dayTab(context, people),
          },
          HubGap.md,
          Text('Chỉ để tham khảo theo cách tính dân gian.',
              textAlign: TextAlign.center, style: HubText.caption(context)),
        ],
      ),
    );
  }

  Widget _addPersonButton(BuildContext context) => OutlinedButton.icon(
        icon: const Icon(Icons.person_add_alt_rounded),
        label: const Text('Xem tuổi người khác'),
        onPressed: () => _addPerson(context),
      );

  List<Widget> _yearTab(BuildContext context, List<TuViPerson> people) {
    final ly = _lunarYear;
    return [
      Text('Năm ${VietnameseLunarCalendar.getCanChiYear(ly)} ($ly)', style: HubText.heading(context)),
      HubGap.sm,
      if (people.isEmpty)
        Text('Chưa có năm sinh của ai. Thêm năm sinh trong hồ sơ thành viên, hoặc xem tuổi người khác.',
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
    final starRole = sn.level == 'Tốt' ? good : (sn.level == 'Xấu' ? bad : mid);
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
            '${VietnameseLunarCalendar.getCanChiYear(p.year)} (${p.year}) · tuổi ${tvGiap[chiOfYear(p.year)]} · ${p.male ? 'nam' : 'nữ'}, $age tuổi âm',
            style: HubText.caption(context),
          ),
          HubGap.xs,
          line('Mệnh', napAm(p.year)),
          line('Sao chiếu', '$star (${sn.level.toLowerCase()}). ${sn.note}', role: starRole),
          line('Tam tai', tamTai ? 'Năm nay phạm Tam tai, nên cẩn trọng.' : 'Không phạm',
              role: tamTai ? bad : null),
          // Weddings and building only make sense for grown-ups.
          if (age >= 18) ...[
            line('Kim lâu', kl == null ? 'Không phạm, hợp cưới hỏi' : '$kl, chưa nên cưới hỏi',
                role: kl == null ? null : bad),
            line('Làm nhà', ho.good ? '${ho.name}: hợp làm nhà' : '${ho.name}: chưa nên làm nhà',
                role: ho.good ? null : bad),
          ],
        ],
      ),
    );
  }

  List<Widget> _matchTab(BuildContext context, List<TuViPerson> people) {
    if (people.length < 2) {
      return [
        Text('Cần ít nhất 2 người có năm sinh.', style: HubText.bodySmall(context)),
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
      Text('Người thứ nhất', style: HubText.caption(context)),
      HubGap.xxs,
      picker(a, (i) => _a = i),
      HubGap.sm,
      Text('Người thứ hai', style: HubText.caption(context)),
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
              r.score > 0 ? 'Hợp tuổi' : (r.score < 0 ? 'Không hợp lắm' : 'Bình thường'),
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
            tooltip: 'Ngày trước',
            icon: const Icon(Icons.chevron_left_rounded),
            onPressed: () => setState(() => _day = _day.subtract(const Duration(days: 1))),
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
                if (p != null) setState(() => _day = p);
              },
              child: Column(
                children: [
                  Text(
                      '${VietnameseLunarCalendar.getWeekdayVietnamese(_day)}, ${_dmy(_day)}',
                      style: HubText.heading(context)),
                  Text('${d.lunar.day}/${d.lunar.month}${d.lunar.leap ? ' nhuận' : ''} âm lịch · ngày ${d.canChi}',
                      style: HubText.caption(context)),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: 'Ngày sau',
            icon: const Icon(Icons.chevron_right_rounded),
            onPressed: () => setState(() => _day = _day.add(const Duration(days: 1))),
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
            Text(d.hoangDao ? 'Ngày hoàng đạo (${d.god})' : 'Ngày hắc đạo (${d.god})',
                style: HubText.heading(context).copyWith(color: (d.hoangDao ? good : bad).onTint)),
            HubGap.xs,
            Text('Trực ${d.truc}: ${d.trucNote}',
                style: HubText.bodySmall(context).copyWith(color: (d.hoangDao ? good : bad).onTint)),
          ],
        ),
      ),
      HubGap.sm,
      HubListGroup(children: [
        HubListRow(
          icon: Icons.schedule_rounded,
          iconColor: AppTheme.primaryAmber,
          title: 'Giờ hoàng đạo',
          subtitle: d.hours,
        ),
        if (people.isNotEmpty)
          HubListRow(
            icon: clash.isEmpty ? Icons.check_circle_outline_rounded : Icons.warning_amber_rounded,
            iconColor: clash.isEmpty ? good.fg : bad.fg,
            title: clash.isEmpty ? 'Không xung tuổi ai trong nhà' : 'Xung tuổi: ${clash.join(', ')}',
            subtitle: clash.isEmpty ? null : 'Người xung tuổi nên tránh việc lớn trong ngày này.',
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
      title: 'Xem tuổi người khác',
      saveLabel: 'Xem',
      onSave: (pageCtx, _) {
        final y = int.tryParse(yearCtrl.text.trim());
        if (y == null || y < 1900 || y > hubNow().year) {
          showHubSnackBar(pageCtx, 'Nhập năm sinh âm lịch, ví dụ 1990.');
          return false;
        }
        setState(() => _extra.add((
              name: nameCtrl.text.trim().isEmpty ? 'Năm $y' : nameCtrl.text.trim(),
              year: y,
              male: male,
            )));
        return true;
      },
      builder: (ctx, setForm) => [
        HubFormSection(
          title: 'Người cần xem',
          children: [
            TextField(
              controller: nameCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Tên (không bắt buộc)'),
            ),
            HubGap.sm,
            TextField(
              controller: yearCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Năm sinh âm lịch'),
            ),
            HubGap.sm,
            HubSegmentedBar<bool>(
              value: male,
              onChanged: (v) => setForm(() => male = v),
              items: const [
                (value: true, label: 'Nam', icon: null),
                (value: false, label: 'Nữ', icon: null),
              ],
            ),
            HubGap.xs,
            Text('Chỉ xem trong lúc này, không lưu lại.', style: HubText.caption(ctx)),
          ],
        ),
      ],
    );
  }
}
