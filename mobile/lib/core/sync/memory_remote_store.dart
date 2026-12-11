import 'dart:async';

import 'remote_store.dart';

export 'remote_store.dart' show RemoteOfflineException;

dynamic _deepCopy(dynamic v) {
  if (v is Map) {
    return <String, dynamic>{
      for (final e in v.entries) e.key as String: _deepCopy(e.value),
    };
  }
  if (v is List) return [for (final x in v) _deepCopy(x)];
  if (v is Set) return {for (final x in v) _deepCopy(x)};
  return v;
}

/// "Máy chủ" giả trong bộ nhớ, dùng chung cho nhiều client.
class MemoryBackend {
  MemoryBackend({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final Map<String, Map<String, Map<String, dynamic>>> _docs = {};
  final Map<String, StreamController<List<_Event>>> _controllers = {};

  DateTime? _lastAt;

  /// Tổng số thao tác (op) đã nhận và ghi thành công.
  int opsApplied = 0;

  StreamController<List<_Event>> _controller(String path) =>
      _controllers.putIfAbsent(
        path,
        () => StreamController<List<_Event>>.broadcast(),
      );

  /// Nhiều op trên cùng một id trong một lô gộp thành một RemoteChange.
  void _apply(List<RemoteOp> ops, String deviceId) {
    // Như server thật: mỗi lần ghi sau có `_at` lớn hơn lần trước.
    var t = _clock().toUtc();
    final last = _lastAt;
    if (last != null && !t.isAfter(last)) {
      t = last.add(const Duration(microseconds: 1));
    }
    _lastAt = t;
    final at = t.toIso8601String();
    // Bước 1: tính bản ghi mới trên bản nháp (lỗi thì chưa ghi gì).
    final staged = <String, Map<String, Map<String, dynamic>?>>{};
    Map<String, dynamic>? current(String path, String id) {
      final s = staged[path];
      if (s != null && s.containsKey(id)) return s[id];
      return _docs[path]?[id];
    }

    for (final op in ops) {
      final coll = staged.putIfAbsent(op.path, () => {});
      switch (op) {
        case UpsertOp():
          coll[op.id] = {
            if (op.merge)
              ...?_deepCopy(current(op.path, op.id)) as Map<String, dynamic>?,
            ..._deepCopy(op.data) as Map<String, dynamic>,
            '_by': deviceId,
            '_at': at
          };
        case DeleteOp():
          coll[op.id] = null;
        case IncrementOp():
          final doc = <String, dynamic>{
            ...?_deepCopy(current(op.path, op.id)) as Map<String, dynamic>?,
          };
          final old = doc[op.field] ?? 0;
          if (old is! num) {
            throw ArgumentError(
              'Trường ${op.field} không phải số: $old', // l10n-ignore: developer message
            );
          }
          doc[op.field] = old + op.delta;
          doc['_by'] = deviceId;
          doc['_at'] = at;
          coll[op.id] = doc;
      }
    }
    // Bước 2: ghi và phát một danh sách thay đổi cho mỗi bộ sưu tập.
    opsApplied += ops.length;
    staged.forEach((path, changes) {
      final coll = _docs.putIfAbsent(path, () => {});
      final emitted = <_Event>[];
      changes.forEach((id, doc) {
        final prev = coll[id];
        if (doc == null) {
          coll.remove(id);
        } else {
          coll[id] = doc;
        }
        emitted.add(_Event(path, id, doc, prev, deviceId));
      });
      final c = _controllers[path];
      if (c != null && c.hasListener) {
        c.add(emitted);
      }
    });
  }

  /// Xoá mọi collection và document con có đường dẫn bắt đầu bằng [prefix]
  /// (ví dụ `'families/$fid/'` hoặc `'clans/$cid/'`), đồng thời phát sự kiện
  /// xoá tới các watch đang lắng nghe.
  void deleteCollectionPrefix(String prefix, {String deviceId = 'server'}) {
    final normalizedPrefix = prefix.endsWith('/') ? prefix : '$prefix/';
    final matchingPaths = [
      for (final path in _docs.keys)
        if (path.startsWith(normalizedPrefix)) path,
    ];
    if (matchingPaths.isEmpty) return;
    final ops = <RemoteOp>[];
    for (final path in matchingPaths) {
      final coll = _docs[path];
      if (coll == null) continue;
      for (final id in coll.keys.toList()) {
        ops.add(DeleteOp(path, id));
      }
    }
    if (ops.isNotEmpty) {
      _apply(ops, deviceId);
    }
    for (final path in matchingPaths) {
      final coll = _docs[path];
      if (coll != null && coll.isEmpty) {
        _docs.remove(path);
      }
    }
  }
}

// Sự kiện nội bộ: kèm máy ghi (kể cả khi xoá, lúc đó data == null).
class _Event {
  _Event(this.path, this.id, this.data, this.oldData, this.by);
  final String path;
  final String id;
  final Map<String, dynamic>? data;
  final Map<String, dynamic>? oldData;
  final String by;
}

class _QueuedWrite {
  _QueuedWrite(this.ops, this.deviceId, this.ack);
  final List<RemoteOp> ops;
  final String deviceId;
  final Completer<void> ack;
}

bool _matchesFilter(Map<String, dynamic>? doc, QueryFilter? filter) {
  if (filter == null) return true;
  return filter.matches(doc);
}

class MemoryRemoteStore
    implements
        RemoteStore,
        StrictOnlineRemoteStore,
        ServerReadableRemoteStore,
        DeltaRemoteStore,
        TrackedRemoteStore {
  MemoryRemoteStore.client(this._backend, this._deviceId);

  final MemoryBackend _backend;
  final String _deviceId;

  MemoryBackend get backend => _backend;

  bool _offline = false;
  final List<_QueuedWrite> _queued = [];

  /// Bật để giả lập mất mạng: apply, fetchAll, getDoc nem
  /// [RemoteOfflineException]; [applyTracked] xếp lô vào hàng đợi như
  /// Firestore. Tắt thì gửi các lô đang chờ theo thứ tự.
  bool get offline => _offline;
  set offline(bool value) {
    _offline = value;
    if (value) return;
    final pending = List<_QueuedWrite>.of(_queued);
    _queued.clear();
    for (final w in pending) {
      _backend._apply(w.ops, w.deviceId);
      w.ack.complete();
    }
  }

  /// Số lô [applyTracked] đang chờ mạng.
  int get queuedWriteCount => _queued.length;

  /// Giả lập server từ chối mọi lô đang chờ (ví dụ luật không cho ghi).
  void rejectQueued(Object error) {
    final pending = List<_QueuedWrite>.of(_queued);
    _queued.clear();
    for (final w in pending) {
      w.ack.completeError(error);
    }
  }

  @override
  Future<TrackedWrite> applyTracked(
    List<RemoteOp> ops, {
    required String deviceId,
    required Duration timeout,
  }) async {
    if (!_offline) {
      _backend._apply(ops, deviceId);
      return TrackedWrite(confirmed: true, serverAck: Future<void>.value());
    }
    final ack = Completer<void>();
    _queued.add(_QueuedWrite(List<RemoteOp>.of(ops), deviceId, ack));
    return TrackedWrite(confirmed: false, serverAck: ack.future);
  }

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) async {
    if (offline) throw const RemoteOfflineException();
    _backend._apply(ops, deviceId);
  }

  @override
  Future<void> applySingleCreateStrictOnline({
    required String collectionPath,
    required String docId,
    required Map<String, dynamic> data,
    required String deviceId,
  }) async {
    if (offline) throw const RemoteOfflineException();
    final existing = _backend._docs[collectionPath]?[docId];
    if (existing != null) {
      throw const RemotePermissionException(
        'Mục này đã có rồi.', // l10n-ignore: developer message
      );
    }
    _backend._apply([UpsertOp(collectionPath, docId, data)], deviceId);
  }

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) {
    return _backend._controller(collectionPath).stream.map((list) {
      final out = <RemoteChange>[];
      for (final c in list) {
        if (filter == null) {
          out.add(RemoteChange(
            path: c.path,
            id: c.id,
            data: _deepCopy(c.data) as Map<String, dynamic>?,
            fromThisDevice: c.by == _deviceId,
          ));
          continue;
        }
        if (_matchesFilter(c.data, filter)) {
          out.add(RemoteChange(
            path: c.path,
            id: c.id,
            data: _deepCopy(c.data) as Map<String, dynamic>?,
            fromThisDevice: c.by == _deviceId,
          ));
        } else if (_matchesFilter(c.oldData, filter)) {
          out.add(RemoteChange(
            path: c.path,
            id: c.id,
            data: null,
            fromThisDevice: c.by == _deviceId,
          ));
        }
      }
      return out;
    }).where((changes) => changes.isNotEmpty);
  }

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String collectionPath, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) async {
    // Bộ nhớ không có bộ nhớ đệm: mất mạng thì luôn nem.
    if (offline) throw const RemoteOfflineException();
    fullFetches++;
    final coll = _backend._docs[collectionPath] ?? const {};
    final out = {
      for (final e in coll.entries)
        if (_matchesFilter(e.value, filter))
          e.key: _deepCopy(e.value) as Map<String, dynamic>,
    };
    docsRead += out.length;
    return out;
  }

  /// Số lần đọc cả collection / đọc phần đổi (để test đo lượt đọc).
  int fullFetches = 0;
  int deltaFetches = 0;

  /// Tổng số bản ghi đã trả về qua [fetchAll] và [fetchChangedSince].
  int docsRead = 0;

  static bool _changedSince(Map<String, dynamic>? doc, String? since) {
    if (since == null) return true;
    final at = doc?['_at'];
    return at is String && at.compareTo(since) > 0;
  }

  @override
  Future<Map<String, Map<String, dynamic>>> fetchChangedSince(
    String collectionPath, {
    required String? since,
    QueryFilter? filter,
  }) async {
    if (offline) throw const RemoteOfflineException();
    deltaFetches++;
    final coll = _backend._docs[collectionPath] ?? const {};
    final out = {
      for (final e in coll.entries)
        if (_matchesFilter(e.value, filter) && _changedSince(e.value, since))
          e.key: _deepCopy(e.value) as Map<String, dynamic>,
    };
    docsRead += out.length;
    return out;
  }

  @override
  Future<String?> latestChangeAt(String collectionPath) async {
    if (offline) throw const RemoteOfflineException();
    deltaFetches++;
    final coll = _backend._docs[collectionPath] ?? const {};
    String? out;
    for (final d in coll.values) {
      final at = d['_at'];
      if (at is String && (out == null || at.compareTo(out) > 0)) out = at;
    }
    if (out != null) docsRead++;
    return out;
  }

  @override
  Stream<List<RemoteChange>> watchChangedSince(
    String collectionPath, {
    required String? since,
    QueryFilter? filter,
  }) {
    // Như Firestore: chỉ bản ghi nằm trong kết quả (khớp bộ lọc và đã đổi từ
    // mốc [since]) mới được báo; bản rời kết quả báo là xoá.
    bool inResult(Map<String, dynamic>? doc) =>
        doc != null && _matchesFilter(doc, filter) && _changedSince(doc, since);
    // Như Firestore: lần nghe đầu nhận ngay các bản ghi đang khớp.
    List<RemoteChange> initial() => [
          for (final e in (_backend._docs[collectionPath] ?? const {}).entries)
            if (inResult(e.value))
              RemoteChange(
                path: collectionPath,
                id: e.key,
                data: _deepCopy(e.value) as Map<String, dynamic>,
                fromThisDevice: e.value['_by'] == _deviceId,
              ),
        ];
    final events = _backend._controller(collectionPath).stream.map((list) {
      final out = <RemoteChange>[];
      for (final c in list) {
        final nowIn = inResult(c.data);
        if (!nowIn && !inResult(c.oldData)) continue;
        out.add(RemoteChange(
          path: c.path,
          id: c.id,
          data: nowIn ? _deepCopy(c.data) as Map<String, dynamic>? : null,
          fromThisDevice: c.by == _deviceId,
        ));
      }
      return out;
    });
    return Stream<List<RemoteChange>>.multi((c) {
      final first = initial();
      if (first.isNotEmpty) c.add(first);
      final sub = events.listen(c.add, onError: c.addError, onDone: c.close);
      c.onCancel = sub.cancel;
    }).where((changes) => changes.isNotEmpty);
  }

  @override
  Future<Map<String, dynamic>?> getDoc(String collectionPath, String id) async {
    if (offline) throw const RemoteOfflineException();
    final doc = _backend._docs[collectionPath]?[id];
    return doc == null ? null : _deepCopy(doc) as Map<String, dynamic>;
  }

  @override
  Future<Map<String, dynamic>?> getDocServerOnly(
    String path,
    String id,
  ) async {
    if (offline) throw const RemoteOfflineException();
    final doc = _backend._docs[path]?[id];
    return doc == null ? null : _deepCopy(doc) as Map<String, dynamic>;
  }
}
