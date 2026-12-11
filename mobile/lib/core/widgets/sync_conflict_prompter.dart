/// Báo cho người dùng khi máy khác sửa hay xoá mục họ đang sửa (Gói 7).
///
/// - Máy khác sửa sau cùng một chỗ: hiện một dòng báo ngắn.
/// - Máy khác xoá mục đang sửa dở: hỏi Giữ lại hay Xoá theo. Mục vẫn còn
///   trên máy và chưa gửi cho tới khi người dùng chọn.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_locale.dart';
import '../sync/sync_engine.dart';
import 'hub_components.dart';
import 'hub_kit.dart';

class SyncConflictPrompter {
  SyncConflictPrompter({
    required GlobalKey<NavigatorState> navigatorKey,
    required List<SyncEngine> engines,
  })  : _navKey = navigatorKey,
        _engines = engines;

  final GlobalKey<NavigatorState> _navKey;
  final List<SyncEngine> _engines;
  final Map<SyncEngine, VoidCallback> _listeners = {};
  bool _asking = false;
  bool _scheduled = false;

  void attach() {
    for (final e in _engines) {
      void l() => _schedule();
      _listeners[e] = l;
      e.conflicts.addListener(l);
    }
    _schedule();
  }

  void detach() {
    for (final e in _listeners.entries) {
      e.key.conflicts.removeListener(e.value);
    }
    _listeners.clear();
  }

  /// Xử lý sau khi bộ đồng bộ báo xong (không đổi danh sách giữa lúc báo).
  void _schedule() {
    if (_scheduled) return;
    _scheduled = true;
    scheduleMicrotask(() {
      _scheduled = false;
      _handle();
    });
  }

  BuildContext? get _context =>
      _navKey.currentState?.overlay?.context ?? _navKey.currentContext;

  void _handle() {
    if (_listeners.isEmpty) return;
    final ctx = _context;
    if (ctx == null) return;
    for (final e in _engines) {
      for (final c in e.conflicts.value) {
        if (c.kind != SyncConflictKind.editedElsewhere) continue;
        final l10n = ctx.l10n;
        showHubSnackBar(
          ctx,
          c.label.isEmpty
              ? l10n.syncEditedElsewhereNoName
              : l10n.syncEditedElsewhere(c.label),
          icon: Icons.sync_problem_rounded,
          duration: const Duration(seconds: 5),
        );
        e.dismissConflict(c);
      }
    }
    if (_asking) return;
    for (final e in _engines) {
      for (final c in e.conflicts.value) {
        if (c.kind == SyncConflictKind.deletedElsewhere) {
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
    try {
      final l10n = ctx.l10n;
      final keep = await showDialog<bool>(
        context: ctx,
        barrierDismissible: false,
        builder: (dCtx) => AlertDialog(
          title: Text(l10n.syncDeletedElsewhereTitle),
          content: Text(
            c.label.isEmpty
                ? l10n.syncDeletedElsewhereMessageNoName
                : l10n.syncDeletedElsewhereMessage(c.label),
          ),
          actions: [
            HubButton(
              label: l10n.syncDeleteToo,
              kind: HubButtonKind.text,
              onPressed: () => Navigator.of(dCtx).pop(false),
            ),
            HubButton(
              label: l10n.syncKeepItem,
              onPressed: () => Navigator.of(dCtx).pop(true),
            ),
          ],
        ),
      );
      // Mục đã có lại trên server (người khác tạo lại) thì không cần làm gì.
      if (!engine.conflicts.value.contains(c)) return;
      if (keep == false) {
        engine.dropDeleted(c);
      } else {
        engine.keepDeleted(c);
      }
    } finally {
      _asking = false;
      _schedule();
    }
  }
}
