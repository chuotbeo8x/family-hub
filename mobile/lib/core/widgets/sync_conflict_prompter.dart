/// Báo cho người dùng khi máy khác sửa hay xoá mục họ đang sửa (Gói 7).
///
/// - Máy khác sửa sau cùng một chỗ: hiện một dòng báo ngắn.
/// - Máy khác xoá mục đang sửa dở: hỏi Giữ lại hay Xoá theo. Mục vẫn còn
///   trên máy và chưa gửi cho tới khi người dùng chọn.
/// - Mục máy này đã xoá có lại do người khác cũng sửa: hỏi Xoá lần nữa hay
///   Giữ lại.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_locale.dart';
import '../sync/sync_engine.dart';
import 'hub_components.dart';

class SyncConflictPrompter {
  SyncConflictPrompter({
    required GlobalKey<NavigatorState> navigatorKey,
    required List<SyncEngine> engines,
  })  : _navKey = navigatorKey,
        _engines = engines;

  static const int _maxContextRetries = 5;

  final GlobalKey<NavigatorState> _navKey;
  final List<SyncEngine> _engines;
  final Map<SyncEngine, VoidCallback> _listeners = {};
  bool _asking = false;
  bool _scheduled = false;
  int _attachGen = 0;
  int _contextRetries = 0;

  void attach() {
    detach();
    _contextRetries = 0;
    for (final e in _engines) {
      void l() {
        _contextRetries = 0;
        _schedule();
      }
      _listeners[e] = l;
      e.conflicts.addListener(l);
    }
    _schedule();
  }

  void detach() {
    _attachGen++;
    _scheduled = false;
    _contextRetries = 0;
    for (final e in _listeners.entries) {
      e.key.conflicts.removeListener(e.value);
    }
    _listeners.clear();
  }

  /// Xử lý sau khung hình hiện tại (tránh gọi UI khi cây chưa gắn hoặc đang dựng).
  void _schedule() {
    if (_scheduled || _listeners.isEmpty) return;
    _scheduled = true;
    final gen = _attachGen;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      _scheduled = false;
      if (gen != _attachGen || _listeners.isEmpty) return;
      _handle();
    });
    binding.ensureVisualUpdate();
  }

  BuildContext? get _context =>
      _navKey.currentState?.overlay?.context ?? _navKey.currentContext;

  void _handle() {
    if (_listeners.isEmpty) return;
    final ctx = _context;
    if (ctx == null || !ctx.mounted) {
      final hasPending = _engines.any((e) => e.conflicts.value.isNotEmpty);
      if (hasPending && _contextRetries < _maxContextRetries) {
        _contextRetries++;
        _schedule();
      }
      return;
    }
    _contextRetries = 0;
    final edited = <(SyncEngine, SyncConflict)>[
      for (final e in _engines)
        for (final c in e.conflicts.value)
          if (c.kind == SyncConflictKind.editedElsewhere) (e, c),
    ];
    if (edited.isNotEmpty) {
      final l10n = ctx.l10n;
      final message = edited.length == 1
          ? (edited.first.$2.label.isEmpty
              ? l10n.syncEditedElsewhereNoName
              : l10n.syncEditedElsewhere(edited.first.$2.label))
          : l10n.syncEditedElsewhereMany(edited.length);
      showHubSnackBar(
        ctx,
        message,
        icon: Icons.sync_problem_rounded,
        duration: const Duration(seconds: 5),
      );
      for (final (e, c) in edited) {
        e.dismissConflict(c);
      }
    }
    if (_asking) return;
    for (final e in _engines) {
      for (final c in e.conflicts.value) {
        if (c.kind == SyncConflictKind.deletedElsewhere ||
            c.kind == SyncConflictKind.returnedAfterDelete) {
          unawaited(_askDeleted(ctx, e, c));
          return;
        }
      }
    }
  }

  Future<void> _askDeleted(
    BuildContext ctx,
    SyncEngine engine,
    SyncConflict c,
  ) async {
    _asking = true;
    final gen = _attachGen;
    try {
      final l10n = ctx.l10n;
      final returned = c.kind == SyncConflictKind.returnedAfterDelete;
      final keep = await showDialog<bool>(
        context: ctx,
        barrierDismissible: false,
        builder: (dCtx) => PopScope(
          canPop: false,
          child: AlertDialog(
            title: Text(
              returned
                  ? l10n.syncReturnedAfterDeleteTitle
                  : l10n.syncDeletedElsewhereTitle,
            ),
            content: Text(
              returned
                  ? (c.label.isEmpty
                      ? l10n.syncReturnedAfterDeleteMessageNoName
                      : l10n.syncReturnedAfterDeleteMessage(c.label))
                  : (c.label.isEmpty
                      ? l10n.syncDeletedElsewhereMessageNoName
                      : l10n.syncDeletedElsewhereMessage(c.label)),
            ),
            actions: [
              HubButton(
                label: returned ? l10n.syncDeleteAgain : l10n.syncDeleteToo,
                kind: HubButtonKind.text,
                onPressed: () => Navigator.of(dCtx).pop(false),
              ),
              HubButton(
                label: l10n.syncKeepItem,
                onPressed: () => Navigator.of(dCtx).pop(true),
              ),
            ],
          ),
        ),
      );
      // Mục đã có lại trên server, người dùng đóng/rời hoặc prompter đã tháo: giữ nguyên chờ lựa chọn rõ ràng.
      if (gen != _attachGen ||
          _listeners.isEmpty ||
          keep == null ||
          !engine.conflicts.value.contains(c)) {
        return;
      }
      if (returned) {
        if (keep) {
          engine.dismissConflict(c);
        } else {
          engine.deleteReturned(c);
        }
      } else if (keep) {
        engine.keepDeleted(c);
      } else {
        engine.dropDeleted(c);
      }
    } finally {
      _asking = false;
      if (gen == _attachGen && _listeners.isNotEmpty) {
        _schedule();
      }
    }
  }
}
