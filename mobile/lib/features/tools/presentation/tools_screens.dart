import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_detail_sheet.dart';

// Tiện ích on Today: a small grid of mini apps. Web ones open in an in-app
// browser tab (Custom Tab), the rest are built in.

IconData _iconFor(String id) => switch (id) {
      'karaoke' => Icons.mic_external_on_rounded,
      'split' => Icons.call_split_rounded,
      'wheel' => Icons.casino_outlined,
      'countdown' => Icons.hourglass_bottom_rounded,
      _ => Icons.apps_rounded,
    };

Color _colorFor(String id) => switch (id) {
      'karaoke' => AppTheme.accentViolet,
      'split' => AppTheme.primaryEmerald,
      'wheel' => AppTheme.primaryAmber,
      'countdown' => AppTheme.accentSky,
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
    'countdown' => const CountdownScreen(),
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
              subtitle: 'Ăn uống, đi chơi chung: nhập tổng tiền, chọn người, app tính mỗi người bao nhiêu.',
            )
          : ListView(
              physics: AppTheme.scrollPhysics,
              padding: hubPagePadding(context, top: 8, bottom: HubSpacing.fabSafe),
              children: [
                const SectionHeader(title: 'Lịch sử'),
                HubGap.xs,
                HubListGroup(children: [
                  for (final r in list)
                    HubListRow(
                      icon: r.settled ? Icons.check_circle_rounded : Icons.call_split_rounded,
                      iconColor: r.settled ? HubColors.success(context).fg : AppTheme.primaryEmerald,
                      title: '${r.title} · ${state.maskMoney('${formatVndDigits(r.total)} đ')}',
                      subtitle: '${_dmy(r.at)} · ${r.shares.length} người',
                      meta: r.settled
                          ? 'Đã trả đủ'
                          : 'Còn ${state.maskMoney('${formatVndDigits(r.unpaid)} đ')} chưa trả',
                      onTap: () => Navigator.of(context).push(
                          HubPageRoute<void>(builder: (_) => SplitDetailScreen(splitId: r.id))),
                    ),
                ]),
              ],
            ),
    );
  }
}

class SplitDetailScreen extends StatelessWidget {
  final String splitId;
  const SplitDetailScreen({super.key, required this.splitId});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final r = state.splits.where((x) => x.id == splitId).firstOrNull;
    if (r == null) return Scaffold(appBar: AppBar());
    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(title: Text(r.title)),
      body: ListView(
        physics: AppTheme.scrollPhysics,
        padding: hubPagePadding(context, top: 8, bottom: HubSpacing.xl),
        children: [
          SoftSurfaceCard(
            padding: const EdgeInsets.all(HubSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(state.maskMoney('${formatVndDigits(r.total)} đ'), style: HubText.display(context)),
                Text(
                  [_dmy(r.at), if (r.payer.isNotEmpty) '${r.payer} trả trước'].join(' · '),
                  style: HubText.caption(context),
                ),
              ],
            ),
          ),
          HubGap.md,
          const SectionHeader(title: 'Mỗi người'),
          HubGap.xs,
          HubListGroup(children: [
            for (var i = 0; i < r.shares.length; i++)
              HubListRow(
                leading: Checkbox(
                  value: r.shares[i].paid,
                  onChanged: (_) => state.toggleSplitPaid(r.id, i),
                ),
                title: r.shares[i].name,
                subtitle: r.shares[i].weight == 1 ? null : '${_w(r.shares[i].weight)} phần',
                trailing: Text(
                  state.maskMoney('${formatVndDigits(r.shares[i].amount)} đ'),
                  style: HubText.title(context).copyWith(
                    fontWeight: FontWeight.w700,
                    decoration: r.shares[i].paid ? TextDecoration.lineThrough : null,
                  ),
                ),
                onTap: () => state.toggleSplitPaid(r.id, i),
              ),
          ]),
          HubGap.xs,
          Text('Đánh dấu ô khi người đó đã trả.', style: HubText.caption(context)),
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
}

String _w(double w) => w == w.roundToDouble() ? '${w.toInt()}' : w.toStringAsFixed(1);

Future<void> showSplitForm(BuildContext context) {
  final state = FamilyHubScope.of(context);
  final titleCtrl = TextEditingController();
  final totalCtrl = TextEditingController();
  final addCtrl = TextEditingController();
  final family = [
    for (final m in state.spaceSettings(AppSpace.family).members) m.name,
  ];
  // Name → weight (0 = not in this split).
  final weights = <String, double>{for (final n in family) n: 1};
  var byShare = false;
  var payer = '';
  return openFullScreenForm(
    context: context,
    title: 'Chia khoản mới',
    saveLabel: 'Lưu vào lịch sử',
    onSave: (pageCtx, _) {
      final total = _digits(totalCtrl.text);
      final people = [
        for (final e in weights.entries)
          if (e.value > 0) (name: e.key, weight: byShare ? e.value : 1.0),
      ];
      if (total <= 0 || people.isEmpty) {
        showHubSnackBar(pageCtx, 'Nhập tổng tiền và chọn ít nhất một người.');
        return false;
      }
      state.addSplit(title: titleCtrl.text, total: total, people: people, payer: payer);
      return true;
    },
    builder: (ctx, setForm) {
      final total = _digits(totalCtrl.text);
      final chosen = [for (final e in weights.entries) if (e.value > 0) e];
      final amounts = splitAmounts(total, [for (final e in chosen) byShare ? e.value : 1.0]);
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
          ],
        ),
        HubGap.md,
        HubFormSection(
          title: 'Ai cùng chia',
          children: [
            HubSegmentedBar<bool>(
              value: byShare,
              onChanged: (v) => setForm(() => byShare = v),
              items: const [
                (value: false, label: 'Chia đều', icon: null),
                (value: true, label: 'Theo phần', icon: null),
              ],
            ),
            if (byShare)
              Padding(
                padding: const EdgeInsets.only(top: HubSpacing.xs),
                child: Text('Ví dụ người lớn 1 phần, trẻ con nửa phần.', style: HubText.caption(ctx)),
              ),
            HubGap.xs,
            for (final name in weights.keys.toList())
              Row(
                children: [
                  Checkbox(
                    value: weights[name]! > 0,
                    onChanged: (v) => setForm(() => weights[name] = v == true ? 1 : 0),
                  ),
                  Expanded(child: Text(name)),
                  if (byShare && weights[name]! > 0) ...[
                    IconButton(
                      tooltip: 'Bớt nửa phần',
                      onPressed: weights[name]! > 0.5
                          ? () => setForm(() => weights[name] = weights[name]! - 0.5)
                          : null,
                      icon: const Icon(Icons.remove_circle_outline_rounded),
                    ),
                    Text(_w(weights[name]!), style: const TextStyle(fontWeight: FontWeight.w700)),
                    IconButton(
                      tooltip: 'Thêm nửa phần',
                      onPressed: () => setForm(() => weights[name] = weights[name]! + 0.5),
                      icon: const Icon(Icons.add_circle_outline_rounded),
                    ),
                  ],
                  if (total > 0 && weights[name]! > 0)
                    Text(
                      formatVndDigits(amounts[chosen.indexWhere((e) => e.key == name)]),
                      style: HubText.bodySmall(ctx).copyWith(fontWeight: FontWeight.w700),
                    ),
                ],
              ),
            TextField(
              controller: addCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: 'Thêm người khác',
                suffixIcon: IconButton(
                  tooltip: 'Thêm',
                  icon: const Icon(Icons.person_add_alt_rounded),
                  onPressed: () => setForm(() {
                    final n = addCtrl.text.trim();
                    if (n.isNotEmpty) weights[n] = 1;
                    addCtrl.clear();
                  }),
                ),
              ),
            ),
          ],
        ),
        HubGap.md,
        HubFormSection(
          title: 'Ai trả trước (không bắt buộc)',
          children: [
            Wrap(
              spacing: HubSpacing.xs,
              runSpacing: HubSpacing.xs,
              children: [
                for (final e in chosen)
                  ChoiceChip(
                    label: Text(e.key),
                    selected: payer == e.key,
                    onSelected: (on) => setForm(() => payer = on ? e.key : ''),
                  ),
              ],
            ),
            HubGap.xxs,
            Text('Người trả trước được đánh dấu đã trả phần của mình.', style: HubText.caption(ctx)),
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
  late final AnimationController _spin =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));
  final _rnd = math.Random();
  double _from = 0;
  double _to = 0;
  String? _result;
  List<String> _options = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_options.isEmpty) {
      final saved = FamilyHubScope.of(context).wheelOptions;
      _options = saved.isNotEmpty ? saved : const ['Phở', 'Bún chả', 'Cơm nhà', 'Lẩu'];
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  double get _angle => _from + (_to - _from) * Curves.easeOutCubic.transform(_spin.value);

  void _go() {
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

  void _usePreset(List<String> opts) {
    if (opts.length < 2) return;
    setState(() {
      _options = opts.take(12).toList();
      _result = null;
    });
    FamilyHubScope.of(context).setWheelOptions(_options);
  }

  Future<void> _edit() async {
    final ctrl = TextEditingController(text: _options.join('\n'));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Các lựa chọn'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          minLines: 4,
          maxLines: 10,
          decoration: const InputDecoration(labelText: 'Mỗi dòng một lựa chọn'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Lưu')),
        ],
      ),
    );
    if (ok == true) {
      _usePreset([for (final l in ctrl.text.split('\n')) if (l.trim().isNotEmpty) l.trim()]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final dishes = state.dishes.map((d) => d.name).toList();
    final people = state.spaceSettings(AppSpace.family).members.map((m) => m.name).toList();
    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(
        title: const Text('Vòng quay'),
        actions: [
          IconButton(tooltip: 'Sửa lựa chọn', icon: const Icon(Icons.edit_outlined), onPressed: _edit),
        ],
      ),
      body: ListView(
        physics: AppTheme.scrollPhysics,
        padding: hubPagePadding(context, top: 8, bottom: HubSpacing.xl),
        children: [
          Wrap(
            spacing: HubSpacing.xs,
            runSpacing: HubSpacing.xs,
            children: [
              if (dishes.length >= 2)
                ActionChip(
                  avatar: const Icon(Icons.restaurant_rounded, size: 18),
                  label: const Text('Hôm nay ăn gì'),
                  onPressed: () => _usePreset((dishes..shuffle()).take(8).toList()),
                ),
              if (people.length >= 2)
                ActionChip(
                  avatar: const Icon(Icons.people_outline_rounded, size: 18),
                  label: const Text('Ai làm việc nhà'),
                  onPressed: () => _usePreset(people),
                ),
              ActionChip(
                avatar: const Icon(Icons.edit_note_rounded, size: 18),
                label: const Text('Tự nhập'),
                onPressed: _edit,
              ),
            ],
          ),
          HubGap.md,
          AspectRatio(
            aspectRatio: 1,
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: GestureDetector(
                    onTap: _go,
                    child: AnimatedBuilder(
                      animation: _spin,
                      builder: (ctx, _) => CustomPaint(
                        size: Size.infinite,
                        painter: _WheelPainter(
                          options: _options,
                          angle: _angle,
                          textColor: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
                Icon(Icons.arrow_drop_down_rounded, size: 48, color: AppTheme.ink(context)),
              ],
            ),
          ),
          HubGap.md,
          Center(
            child: Text(
              _result == null ? 'Chạm vòng quay hoặc bấm Quay' : 'Kết quả: $_result',
              style: _result == null ? HubText.bodySmall(context) : HubText.display(context),
              textAlign: TextAlign.center,
            ),
          ),
          HubGap.md,
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(double.infinity, 52)),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Quay'),
            onPressed: _options.length < 2 ? null : _go,
          ),
        ],
      ),
    );
  }
}

class _WheelPainter extends CustomPainter {
  final List<String> options;
  final double angle;
  final Color textColor;
  _WheelPainter({required this.options, required this.angle, required this.textColor});

  static const _colors = [
    Color(0xFF059669),
    Color(0xFFD97706),
    Color(0xFF0284C7),
    Color(0xFFE11D48),
    Color(0xFF7C3AED),
    Color(0xFF0D9488),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final n = options.length;
    if (n == 0) return;
    final r = math.min(size.width, size.height) / 2;
    final c = Offset(size.width / 2, size.height / 2);
    final seg = 2 * math.pi / n;
    final paint = Paint();
    for (var i = 0; i < n; i++) {
      // Segment i starts at the top (−π/2) and goes clockwise.
      final start = -math.pi / 2 + angle + i * seg;
      paint.color = _colors[i % _colors.length];
      // Last slice must not share a colour with the first one.
      if (i == n - 1 && n > 1 && i % _colors.length == 0) paint.color = _colors[1];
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
              color: textColor, fontSize: n > 8 ? 12 : 15, fontWeight: FontWeight.w700),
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
// ĐẾM NGƯỢC
// =========================================================================

class CountdownScreen extends StatelessWidget {
  const CountdownScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final now = DateTime.now();
    final list = state.countdowns(now);
    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(title: const Text('Đếm ngược')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_rounded),
        label: const Text('Thêm mốc'),
        onPressed: () => _add(context, state),
      ),
      body: ListView(
        physics: AppTheme.scrollPhysics,
        padding: hubPagePadding(context, top: 8, bottom: HubSpacing.fabSafe),
        children: [
          for (final c in list) ...[
            SoftSurfaceCard(
              padding: const EdgeInsets.all(HubSpacing.md),
              onTap: c.id.startsWith('auto_')
                  ? null
                  : () => showHubDetailSheet(
                        context,
                        icon: Icons.hourglass_bottom_rounded,
                        accent: AppTheme.accentSky,
                        title: c.title,
                        subtitle: _dmy(c.day),
                        deleteLabel: 'Xoá mốc',
                        onDelete: () => deleteWithUndo(context,
                            state: state, message: 'Đã xoá mốc.', delete: () => state.removeCountdown(c.id)),
                      ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.title, style: HubText.title(context).copyWith(fontWeight: FontWeight.w700)),
                        Text(_dmy(c.day), style: HubText.caption(context)),
                      ],
                    ),
                  ),
                  Builder(builder: (_) {
                    final d = c.daysLeft(now);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(d <= 0 ? (d == 0 ? 'Hôm nay' : 'Đã qua') : '$d',
                            style: HubText.display(context).copyWith(color: AppTheme.accentSky)),
                        if (d > 0) Text('ngày nữa', style: HubText.caption(context)),
                      ],
                    );
                  }),
                ],
              ),
            ),
            HubGap.sm,
          ],
          if (list.isEmpty)
            const HubEmptyState(
              icon: Icons.hourglass_empty_rounded,
              title: 'Chưa có mốc nào',
              subtitle: 'Thêm ngày cưới, ngày con thi, chuyến đi… để đếm ngược.',
            ),
        ],
      ),
    );
  }

  Future<void> _add(BuildContext context, FamilyHubState state) async {
    final ctrl = TextEditingController();
    DateTime? day;
    await openFullScreenForm(
      context: context,
      title: 'Thêm mốc',
      onSave: (pageCtx, _) {
        if (ctrl.text.trim().isEmpty || day == null) {
          showHubSnackBar(pageCtx, 'Nhập tên mốc và chọn ngày.');
          return false;
        }
        state.addCountdown(ctrl.text, day!);
        return true;
      },
      builder: (ctx, setForm) => [
        HubFormSection(
          title: 'Mốc',
          children: [
            TextField(
              controller: ctrl,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Tên mốc'),
            ),
            HubGap.sm,
            OutlinedButton.icon(
              icon: const Icon(Icons.event_outlined),
              label: Text(day == null ? 'Chọn ngày' : 'Ngày ${_dmy(day!)}'),
              onPressed: () async {
                final now = DateTime.now();
                final d = await showDatePicker(
                  context: ctx,
                  firstDate: DateTime(now.year, now.month, now.day),
                  lastDate: DateTime(now.year + 20),
                  initialDate: day ?? now.add(const Duration(days: 30)),
                );
                if (d != null) setForm(() => day = d);
              },
            ),
          ],
        ),
      ],
    );
  }
}
