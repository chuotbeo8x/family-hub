/// Kho dữ liệu từ xa thật: Cloud Firestore.
library;

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'remote_store.dart';

/// Chờ gửi lô tối đa chừng này. Quá hạn thì coi như đã gửi: Firestore
/// (có lưu tạm offline) đã giữ lô trên máy và sẽ tự gửi khi có mạng.
const defaultCommitTimeout = Duration(seconds: 8);

/// Đổi lỗi Firestore sang lỗi chung của RemoteStore.
Object mapFirestoreError(Object e) {
  if (e is FirebaseException) {
    switch (e.code) {
      case 'unavailable':
        return const RemoteOfflineException();
      case 'permission-denied':
        return RemotePermissionException(e.message);
    }
  }
  return e;
}

/// Chờ [commit] trong [timeout].
///
/// - Xong trong hạn: xong.
/// - Quá hạn: coi như thành công (lô đã nằm trong hàng đợi của Firestore)
///   và báo qua [onQueued]. Sau đó server nhận thì báo qua [onLateDone],
///   server từ chối thì báo qua [onLateError].
/// - Lỗi trong hạn: 'unavailable' thành [RemoteOfflineException],
///   'permission-denied' thành [RemotePermissionException], lỗi khác giữ nguyên.
Future<void> commitOrQueue(
  Future<void> commit, {
  Duration timeout = defaultCommitTimeout,
  void Function(Object error)? onLateError,
  void Function()? onQueued,
  void Function()? onLateDone,
}) async {
  var timedOut = false;
  final guarded = commit.then<void>((_) {
    if (timedOut) onLateDone?.call();
  }, onError: (Object e) {
    if (timedOut) {
      onLateError?.call(mapFirestoreError(e));
      return;
    }
    throw mapFirestoreError(e);
  });
  try {
    await guarded.timeout(timeout);
  } on TimeoutException {
    timedOut = true;
    onQueued?.call();
  }
}

/// Như [commitOrQueue] nhưng cho người gọi biết lô đã tới server hay còn
/// chờ trên máy: trong [timeout] thì [TrackedWrite.confirmed] true; quá hạn
/// thì false và [TrackedWrite.serverAck] xong khi server nhận sau đó.
Future<TrackedWrite> trackCommit(
  Future<void> commit, {
  required Duration timeout,
  void Function()? onQueued,
  void Function()? onLateDone,
  void Function(Object error)? onLateError,
}) async {
  final ack = commit.then<void>(
    (_) {},
    onError: (Object e) => throw mapFirestoreError(e),
  );
  try {
    await ack.timeout(timeout);
    return TrackedWrite(confirmed: true, serverAck: Future<void>.value());
  } on TimeoutException {
    onQueued?.call();
    ack.then<void>((_) => onLateDone?.call(), onError: (Object e) {
      onLateError?.call(e);
    });
    return TrackedWrite(confirmed: false, serverAck: ack);
  }
}

/// Đổi giá trị Firestore sang dạng JSON của app (bản sao sâu):
/// Timestamp thành chuỗi ISO-8601 UTC; số nguyên và số thực giữ nguyên kiểu.
dynamic _fromFirestore(dynamic v) {
  if (v is Timestamp) return v.toDate().toUtc().toIso8601String();
  if (v is Map) {
    return <String, dynamic>{
      for (final e in v.entries) e.key.toString(): _fromFirestore(e.value),
    };
  }
  if (v is List) return [for (final x in v) _fromFirestore(x)];
  return v;
}

Map<String, dynamic> _docData(Map<String, dynamic>? data) =>
    _fromFirestore(data ?? const <String, dynamic>{}) as Map<String, dynamic>;

class FirestoreRemoteStore
    implements
        RemoteStore,
        StrictOnlineRemoteStore,
        ServerReadableRemoteStore,
        DeltaRemoteStore,
        TrackedRemoteStore {
  FirestoreRemoteStore(
    this._db, {
    required String deviceId,
    this.commitTimeout = defaultCommitTimeout,
    this.onLateError,
    this.onQueued,
    this.onLateDone,
  }) : _deviceId = deviceId;

  /// Cài đặt Firestore lúc mở app: lưu tạm offline, bộ nhớ đệm 100 MB.
  /// Phải gán trước mọi lần dùng Firestore khác.
  static const Settings settings = Settings(
    persistenceEnabled: true,
    cacheSizeBytes: 100 * 1024 * 1024,
  );

  /// Cài đặt Firestore cho bản Web: hỗ trợ mở nhiều tab đồng thời qua
  /// [WebPersistentMultipleTabManager].
  static const Settings webSettings = Settings(
    persistenceEnabled: true,
    cacheSizeBytes: 100 * 1024 * 1024,
    webPersistentTabManager: WebPersistentMultipleTabManager(),
  );

  static const Settings webMemoryFallbackSettings = Settings(
    persistenceEnabled: false,
  );

  /// Cấu hình [FirebaseFirestore] an toàn cho cả Mobile và Web; trên Web nếu
  /// nhiều tab hoặc trình duyệt chặn IndexedDB (`failed-precondition`), rơi về
  /// bộ nhớ RAM để app không bị lỗi khi khởi động.
  static void configureSettings(
    FirebaseFirestore db, {
    bool isWeb = kIsWeb,
  }) {
    try {
      db.settings = isWeb ? webSettings : settings;
    } on FirebaseException catch (e) {
      if (isWeb &&
          (e.code == 'failed-precondition' || e.code == 'unimplemented')) {
        try {
          db.settings = webMemoryFallbackSettings;
        } catch (_) {}
      }
    } catch (_) {
      if (isWeb) {
        try {
          db.settings = webMemoryFallbackSettings;
        } catch (_) {}
      }
    }
  }

  final FirebaseFirestore _db;
  final String _deviceId;
  final Duration commitTimeout;

  /// Lô đã coi là gửi (quá hạn chờ) nhưng sau đó server từ chối.
  void Function(Object error)? onLateError;

  /// Lô quá hạn chờ: đã xếp hàng trên máy, chưa tới server.
  void Function()? onQueued;

  /// Lô đã xếp hàng nay server đã nhận.
  void Function()? onLateDone;

  CollectionReference<Map<String, dynamic>> _coll(String path) =>
      _db.collection(path);

  Query<Map<String, dynamic>> _query(String path, QueryFilter? filter) {
    final coll = _coll(path);
    if (filter == null) return coll;
    if (filter.isEqualTo != null) {
      return coll.where(filter.field, isEqualTo: filter.isEqualTo);
    }
    return coll.where(filter.field, arrayContains: filter.arrayContains);
  }

  WriteBatch _batchOf(List<RemoteOp> ops, String deviceId) {
    final batch = _db.batch();
    for (final op in ops) {
      final ref = _coll(op.path).doc(op.id);
      switch (op) {
        case UpsertOp():
          batch.set(
            ref,
            {
              ...op.data,
              '_by': deviceId,
              '_at': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: op.merge),
          );
        case DeleteOp():
          batch.delete(ref);
        case IncrementOp():
          batch.set(
            ref,
            {
              op.field: FieldValue.increment(op.delta),
              '_by': deviceId,
              '_at': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: true),
          );
      }
    }
    return batch;
  }

  Future<void> _startCommit(List<RemoteOp> ops, String deviceId) {
    try {
      return _batchOf(ops, deviceId).commit();
    } catch (e) {
      throw mapFirestoreError(e);
    }
  }

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) async {
    if (ops.isEmpty) return;
    final commit = _startCommit(ops, deviceId);
    await commitOrQueue(
      commit,
      timeout: commitTimeout,
      onLateError: (e) => onLateError?.call(e),
      onQueued: () => onQueued?.call(),
      onLateDone: () => onLateDone?.call(),
    );
  }

  @override
  Future<TrackedWrite> applyTracked(
    List<RemoteOp> ops, {
    required String deviceId,
    required Duration timeout,
  }) async =>
      trackCommit(
        ops.isEmpty ? Future<void>.value() : _startCommit(ops, deviceId),
        timeout: timeout,
        onQueued: () => onQueued?.call(),
        onLateDone: () => onLateDone?.call(),
        onLateError: (e) => onLateError?.call(e),
      );

  @override
  Future<void> applySingleCreateStrictOnline({
    required String collectionPath,
    required String docId,
    required Map<String, dynamic> data,
    required String deviceId,
  }) async {
    final ref = _coll(collectionPath).doc(docId);
    try {
      await _db.runTransaction((tx) async {
        final snap = await tx.get(ref);
        if (snap.metadata.isFromCache) {
          throw const RemoteOfflineException();
        }
        if (snap.exists) {
          throw const RemotePermissionException(
            'Mục này đã có rồi.', // l10n-ignore: developer message
          );
        }
        tx.set(ref, {
          ...data,
          '_by': deviceId,
          '_at': FieldValue.serverTimestamp(),
        });
      });
    } catch (e) {
      throw mapFirestoreError(e);
    }
  }

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) =>
      _watchQuery(collectionPath, _query(collectionPath, filter));

  Stream<List<RemoteChange>> _watchQuery(
    String collectionPath,
    Query<Map<String, dynamic>> query,
  ) {
    return query
        .snapshots(includeMetadataChanges: false)
        .handleError((Object e) => throw mapFirestoreError(e))
        .map((snap) => _changesOf(collectionPath, snap))
        .where((changes) => changes.isNotEmpty);
  }

  List<RemoteChange> _changesOf(
    String collectionPath,
    QuerySnapshot<Map<String, dynamic>> snap,
  ) =>
      [
        for (final c in snap.docChanges)
          if (c.type == DocumentChangeType.removed)
            // Bản ghi bị xoá: `_by` cũ không nói ai xoá, nên không coi
            // là của máy này (kẻo bộ đồng bộ gửi lại bản đã bị xoá).
            RemoteChange(
              path: collectionPath,
              id: c.doc.id,
              data: null,
              fromThisDevice: false,
            )
          else
            _change(collectionPath, c.doc.id, c.doc.data()),
      ];

  RemoteChange _change(String path, String id, Map<String, dynamic>? raw) {
    final data = _docData(raw);
    return RemoteChange(
      path: path,
      id: id,
      data: data,
      fromThisDevice: data['_by'] == _deviceId,
    );
  }

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String collectionPath, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) async {
    try {
      final snap = await _query(collectionPath, filter).get(
        serverOnly ? const GetOptions(source: Source.server) : null,
      );
      // Phòng thủ: đòi server mà nhận bản từ bộ nhớ đệm thì coi như mất mạng.
      if (serverOnly && snap.metadata.isFromCache) {
        throw const RemoteOfflineException();
      }
      return {for (final d in snap.docs) d.id: _docData(d.data())};
    } catch (e) {
      throw mapFirestoreError(e);
    }
  }

  Query<Map<String, dynamic>> _sinceQuery(
    String path,
    QueryFilter? filter,
    String? since,
  ) {
    final q = _query(path, filter);
    if (since == null) return q;
    final at = DateTime.tryParse(since);
    if (at == null) return q;
    return q.where('_at', isGreaterThan: Timestamp.fromDate(at));
  }

  @override
  Future<Map<String, Map<String, dynamic>>> fetchChangedSince(
    String collectionPath, {
    required String? since,
    QueryFilter? filter,
  }) async {
    Future<Map<String, Map<String, dynamic>>> run(
      Query<Map<String, dynamic>> q,
    ) async {
      final snap = await q.get(const GetOptions(source: Source.server));
      if (snap.metadata.isFromCache) throw const RemoteOfflineException();
      return {for (final d in snap.docs) d.id: _docData(d.data())};
    }

    try {
      try {
        return await run(_sinceQuery(collectionPath, filter, since));
      } on FirebaseException catch (e) {
        // Chưa deploy chỉ mục (bộ lọc + `_at`): đọc như cũ, vẫn đúng.
        if (e.code != 'failed-precondition' || since == null) rethrow;
        return await run(_query(collectionPath, filter));
      }
    } catch (e) {
      throw mapFirestoreError(e);
    }
  }

  @override
  Future<String?> latestChangeAt(String collectionPath) async {
    try {
      final snap = await _coll(collectionPath)
          .orderBy('_at', descending: true)
          .limit(1)
          .get(const GetOptions(source: Source.server));
      if (snap.metadata.isFromCache) throw const RemoteOfflineException();
      if (snap.docs.isEmpty) return null;
      final at = _docData(snap.docs.first.data())['_at'];
      return at is String ? at : null;
    } catch (e) {
      throw mapFirestoreError(e);
    }
  }

  @override
  Stream<List<RemoteChange>> watchChangedSince(
    String collectionPath, {
    required String? since,
    QueryFilter? filter,
  }) {
    if (since == null) return watch(collectionPath, filter: filter);
    // Chưa deploy chỉ mục (bộ lọc + `_at`): chuyển sang nghe như cũ.
    return Stream<List<RemoteChange>>.multi((c) {
      StreamSubscription<List<RemoteChange>>? sub;
      void listenTo(Query<Map<String, dynamic>> q,
          {required bool canFallBack}) {
        sub = q
            .snapshots(includeMetadataChanges: false)
            .map((snap) => _changesOf(collectionPath, snap))
            .where((changes) => changes.isNotEmpty)
            .listen(
          c.add,
          onError: (Object e) {
            if (canFallBack &&
                e is FirebaseException &&
                e.code == 'failed-precondition') {
              listenTo(_query(collectionPath, filter), canFallBack: false);
              return;
            }
            c.addError(mapFirestoreError(e));
          },
          onDone: c.close,
        );
      }

      listenTo(
        _sinceQuery(collectionPath, filter, since),
        canFallBack: filter != null,
      );
      c.onCancel = () => sub?.cancel();
    });
  }

  @override
  Future<Map<String, dynamic>?> getDoc(String collectionPath, String id) async {
    try {
      final snap = await _coll(collectionPath).doc(id).get();
      if (!snap.exists) return null;
      return _docData(snap.data());
    } catch (e) {
      throw mapFirestoreError(e);
    }
  }

  @override
  Future<Map<String, dynamic>?> getDocServerOnly(
    String path,
    String id,
  ) async {
    try {
      final snap = await _coll(path)
          .doc(id)
          .get(const GetOptions(source: Source.server));
      if (snap.metadata.isFromCache) {
        throw const RemoteOfflineException();
      }
      if (!snap.exists) return null;
      return _docData(snap.data());
    } catch (e) {
      throw mapFirestoreError(e);
    }
  }
}
