import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/cloud/sos_alert_service.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/widgets/hub_components.dart';

/// Báo SOS đã tới máy chủ chừng này mà chưa ai bấm "Tôi đang xử lý" thì máy
/// người gửi gợi ý gọi người kế tiếp.
const sosNoAckSuggestAfter = Duration(minutes: 3);

const _red = Color(0xFFB91C1C);
const _darkRed = Color(0xFF7F1D1D);
const _calm = Color(0xFF047857);

/// "Đã nhận: Lan 15:32".
String sosAckLine(AppLocalizations l10n, SosAck ack) {
  final name = ack.name.isNotEmpty ? ack.name : l10n.sosIncomingDefaultSender;
  final at = ack.at?.toLocal();
  final time = at == null ? '' : formatHhMm(at.hour, at.minute);
  return l10n.sosAckListItem(name, time).trim();
}

/// Trạng thái ở máy người gửi: chờ, một người, hay nhiều người đang xử lý.
String sosSenderAckStatus(AppLocalizations l10n, List<SosAck> acks) {
  if (acks.isEmpty) return l10n.sosAckWaiting;
  final first = acks.first.name.isNotEmpty
      ? acks.first.name
      : l10n.sosIncomingDefaultSender;
  if (acks.length == 1) return l10n.sosAckOne(first);
  return l10n.sosAckMany(acks.length - 1, first);
}

/// Phần "Tôi đang xử lý" trên màn báo SOS của người nhận: nút nhận và danh
/// sách ai đã nhận.
class SosAckPanel extends StatefulWidget {
  const SosAckPanel({
    super.key,
    required this.alert,
    required this.service,
  });

  final IncomingSosAlert alert;
  final SosAlertService service;

  @override
  State<SosAckPanel> createState() => _SosAckPanelState();
}

class _SosAckPanelState extends State<SosAckPanel> {
  StreamSubscription<List<SosAck>>? _sub;
  List<SosAck> _acks = const [];
  bool _sending = false;
  bool _sentOk = false;

  @override
  void initState() {
    super.initState();
    _sub = widget.service
        .watchAcks(widget.alert.familyId, widget.alert.id)
        .listen((acks) {
      if (mounted) setState(() => _acks = acks);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  bool get _iAcked {
    if (_sentOk) return true;
    final me = widget.service.myUid;
    return me.isNotEmpty && _acks.any((a) => a.uid == me);
  }

  Future<void> _acknowledge() async {
    if (_sending) return;
    final l10n = context.l10n;
    setState(() => _sending = true);
    final outcome = await widget.service.acknowledge(widget.alert);
    if (!mounted) return;
    switch (outcome?.status) {
      case SosSendStatus.sent:
        setState(() {
          _sending = false;
          _sentOk = true;
        });
      case SosSendStatus.queued:
        // Chưa tới máy chủ: giữ "Đang gửi…", không báo đã nhận.
        final ok = await outcome!.delivered!;
        if (!mounted) return;
        setState(() {
          _sending = false;
          _sentOk = ok;
        });
        if (!ok) showHubSnackBar(context, l10n.sosAckFailed);
      case SosSendStatus.failed:
      case null:
        setState(() => _sending = false);
        showHubSnackBar(context, l10n.sosAckFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final service = widget.service;
    final isSender = widget.alert.senderUid.trim() == service.myUid &&
        service.myUid.isNotEmpty;
    final tooOld = service.isTooOldToAck(widget.alert);
    final canAck = service.canAcknowledge(widget.alert);

    final children = <Widget>[];
    if (_iAcked) {
      children.add(_button(
        icon: Icons.check_circle_rounded,
        label: l10n.sosAckDoneButton,
        onPressed: null,
      ));
    } else if (tooOld && !isSender) {
      children.add(_note(l10n.sosAckTooOld));
    } else if (canAck) {
      children.add(_button(
        icon: Icons.volunteer_activism_rounded,
        label: _sending ? l10n.sosAckSendingButton : l10n.sosAckButton,
        onPressed: _sending ? null : () => unawaited(_acknowledge()),
      ));
    }
    if (_acks.isNotEmpty) {
      children.add(const SizedBox(height: HubSpacing.xs));
      for (final ack in _acks) {
        children.add(_note(sosAckLine(l10n, ack)));
      }
    }
    if (children.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: HubSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  Widget _button({
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      height: 64,
      child: FilledButton(
        key: const ValueKey('sos-ack-button'),
        style: FilledButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: _calm,
          disabledBackgroundColor: Colors.white,
          disabledForegroundColor: _calm,
          shape: RoundedRectangleBorder(borderRadius: HubRadius.lgAll),
          textStyle: const TextStyle(
            fontFamily: AppTheme.fontFamily,
            fontSize: HubFontSize.title,
            fontWeight: FontWeight.w800,
          ),
        ),
        onPressed: onPressed,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 26),
            const SizedBox(width: HubSpacing.xs),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, maxLines: 1, softWrap: false),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _note(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: HubSpacing.xxs),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: HubFontSize.body,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          height: 1.35,
        ),
      ),
    );
  }
}

/// Dòng "ai đang xử lý" ở máy người gửi SOS, kèm gợi ý gọi người kế tiếp khi
/// [sosNoAckSuggestAfter] trôi qua mà chưa ai nhận. Chỉ dựng khi báo đã tới
/// máy chủ; đóng màn thì thôi đếm.
class SosSenderAckCard extends StatefulWidget {
  const SosSenderAckCard({
    super.key,
    required this.service,
    required this.alert,
    required this.nextCallName,
    required this.onCallNext,
    this.isNext115 = false,
  });

  final SosAlertService service;
  final IncomingSosAlert alert;
  final String nextCallName;
  final bool isNext115;

  /// Null khi máy không gọi điện được (bản web): chỉ hiện câu gợi ý.
  final VoidCallback? onCallNext;

  @override
  State<SosSenderAckCard> createState() => _SosSenderAckCardState();
}

class _SosSenderAckCardState extends State<SosSenderAckCard> {
  StreamSubscription<List<SosAck>>? _sub;
  Timer? _timer;
  List<SosAck> _acks = const [];
  bool _waitedLong = false;

  @override
  void initState() {
    super.initState();
    _sub = widget.service
        .watchAcks(widget.alert.familyId, widget.alert.id)
        .listen((acks) {
      if (mounted) setState(() => _acks = acks);
    });
    _timer = Timer(sosNoAckSuggestAfter, () {
      if (mounted) setState(() => _waitedLong = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final hasAck = _acks.isNotEmpty;
    final suggest = _waitedLong && !hasAck;
    return Padding(
      padding: const EdgeInsets.only(bottom: HubSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            sosSenderAckStatus(l10n, _acks),
            key: const ValueKey('sos-sender-ack-status'),
            style: TextStyle(
              fontSize: hasAck ? 22 : 17,
              fontWeight: FontWeight.w800,
              color: hasAck ? _calm : _darkRed,
              height: 1.3,
            ),
          ),
          if (suggest) ...[
            const SizedBox(height: HubSpacing.sm),
            Container(
              key: const ValueKey('sos-no-ack-suggest'),
              padding: const EdgeInsets.all(HubSpacing.md),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: HubRadius.lgAll,
                border: Border.all(color: _red, width: 2),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.sosNoAckPrompt(widget.nextCallName),
                    style: const TextStyle(
                      fontSize: HubFontSize.title,
                      fontWeight: FontWeight.w800,
                      color: _darkRed,
                      height: 1.3,
                    ),
                  ),
                  if (widget.onCallNext != null) ...[
                    const SizedBox(height: HubSpacing.sm),
                    SizedBox(
                      height: 64,
                      child: FilledButton.icon(
                        key: const ValueKey('sos-call-next'),
                        style: FilledButton.styleFrom(
                          backgroundColor: _red,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: HubRadius.lgAll,
                          ),
                          textStyle: const TextStyle(
                            fontFamily: AppTheme.fontFamily,
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        onPressed: widget.onCallNext,
                        icon: const Icon(Icons.call_rounded, size: 28),
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            widget.isNext115
                                ? l10n.sosCall115
                                : l10n.commonCallPerson(widget.nextCallName),
                            maxLines: 1,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
