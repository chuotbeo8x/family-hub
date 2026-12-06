/// Kho lưu trữ khoá-giá trị bền vững trên Web bằng IndexedDB (`package:web`),
/// kèm dự phòng an toàn trong RAM nếu trình duyệt chặn hoặc không hỗ trợ IndexedDB.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'local_database.dart';

@JS('indexedDB')
external web.IDBFactory? get _browserIndexedDb;

/// Lưu JSON bền vững trong IndexedDB trên trình duyệt (không giới hạn 5 MB như
/// `localStorage`), hỗ trợ đồng thời nhiều DB (`family_hub_v1.db`, `family_hub_sync.db`).
class IndexedDbKeyValueStore implements LocalKeyValueStore {
  IndexedDbKeyValueStore({
    this.dbName = 'family_hub_v1.db',
    bool memoryFallbackOnly = false,
  }) : _useMemoryFallback = memoryFallbackOnly;

  final String dbName;
  static const String _storeName = 'app_kv_store';

  final MemoryKeyValueStore _memoryFallback = MemoryKeyValueStore();
  bool _useMemoryFallback;
  web.IDBDatabase? _db;
  Future<web.IDBDatabase?>? _opening;

  Future<web.IDBDatabase?> _openDb() async {
    if (_useMemoryFallback) return null;
    if (_db != null) return _db;
    if (_opening != null) return _opening;

    final completer = Completer<web.IDBDatabase?>();
    _opening = completer.future;

    try {
      final factory = _browserIndexedDb;
      if (factory == null || factory.isUndefinedOrNull) {
        _useMemoryFallback = true;
        completer.complete(null);
        return await completer.future;
      }

      final request = factory.open(dbName, 1);

      request.onupgradeneeded = ((web.IDBVersionChangeEvent _) {
        try {
          final res = request.result;
          if (!res.isUndefinedOrNull) {
            final db = res as web.IDBDatabase;
            if (!db.objectStoreNames.contains(_storeName)) {
              db.createObjectStore(_storeName);
            }
          }
        } catch (_) {}
      }).toJS;

      request.onsuccess = ((web.Event _) {
        if (completer.isCompleted) return;
        try {
          final res = request.result;
          if (res.isUndefinedOrNull) {
            _useMemoryFallback = true;
            completer.complete(null);
            return;
          }
          final db = res as web.IDBDatabase;
          db.onversionchange = ((web.Event _) {
            try {
              db.close();
            } catch (_) {}
            if (identical(_db, db)) {
              _db = null;
            }
          }).toJS;
          db.onclose = ((web.Event _) {
            if (identical(_db, db)) {
              _db = null;
            }
          }).toJS;
          _db = db;
          completer.complete(db);
        } catch (_) {
          _useMemoryFallback = true;
          completer.complete(null);
        }
      }).toJS;

      request.onerror = ((web.Event _) {
        if (completer.isCompleted) return;
        _useMemoryFallback = true;
        completer.complete(null);
      }).toJS;

      request.onblocked = ((web.Event _) {
        if (completer.isCompleted) return;
        _useMemoryFallback = true;
        completer.complete(null);
      }).toJS;
      return await completer.future;
    } catch (_) {
      _useMemoryFallback = true;
      if (!completer.isCompleted) {
        completer.complete(null);
      }
      return null;
    } finally {
      if (identical(_opening, completer.future)) {
        _opening = null;
      }
    }
  }

  Future<T> _runIdbRequest<T>(web.IDBRequest request, T Function(JSAny? res) mapper) {
    final completer = Completer<T>();
    request.onsuccess = ((web.Event _) {
      if (completer.isCompleted) return;
      try {
        completer.complete(mapper(request.result));
      } catch (e, st) {
        completer.completeError(e, st);
      }
    }).toJS;
    request.onerror = ((web.Event _) {
      if (completer.isCompleted) return;
      completer.completeError(
        StateError(request.error?.message ?? 'IndexedDB request failed'),
      );
    }).toJS;
    return completer.future;
  }

  Future<void> _awaitTransaction(web.IDBTransaction tx) {
    final completer = Completer<void>();
    tx.oncomplete = ((web.Event _) {
      if (!completer.isCompleted) completer.complete();
    }).toJS;
    tx.onerror = ((web.Event _) {
      if (!completer.isCompleted) {
        completer.completeError(
          StateError(tx.error?.message ?? 'IndexedDB transaction failed'),
        );
      }
    }).toJS;
    tx.onabort = ((web.Event _) {
      if (!completer.isCompleted) {
        completer.completeError(
          StateError(tx.error?.message ?? 'IndexedDB transaction aborted'),
        );
      }
    }).toJS;
    return completer.future;
  }

  @override
  Future<Map<String, dynamic>?> readJson(String key) async {
    final db = await _openDb();
    if (db == null) {
      return _memoryFallback.readJson(key);
    }
    try {
      final tx = db.transaction(_storeName.toJS, 'readonly');
      final store = tx.objectStore(_storeName);
      final req = store.get(key.toJS);
      final raw = await _runIdbRequest<String?>(req, (res) {
        if (res.isUndefinedOrNull) return null;
        if (res!.typeofEquals('string')) return (res as JSString).toDart;
        return null;
      });
      if (raw == null) {
        return null;
      }
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return _memoryFallback.readJson(key);
    }
  }

  @override
  Future<void> writeJson(String key, Map<String, dynamic> data) async {
    await _memoryFallback.writeJson(key, data);
    final db = await _openDb();
    if (db == null) return;
    try {
      final encoded = jsonEncode(data);
      final tx = db.transaction(_storeName.toJS, 'readwrite');
      final store = tx.objectStore(_storeName);
      store.put(encoded.toJS, key.toJS);
      await _awaitTransaction(tx);
    } catch (_) {
      // Đã có bản sao an toàn trong _memoryFallback nếu trình duyệt chặn ghi.
    }
  }

  @override
  Future<void> deleteKey(String key) async {
    await _memoryFallback.deleteKey(key);
    final db = await _openDb();
    if (db == null) return;
    try {
      final tx = db.transaction(_storeName.toJS, 'readwrite');
      final store = tx.objectStore(_storeName);
      store.delete(key.toJS);
      await _awaitTransaction(tx);
    } catch (_) {}
  }
}

/// Hàm khởi tạo kho lưu trữ trên nền tảng Web cho conditional import.
LocalKeyValueStore createPlatformKeyValueStoreImpl({
  String dbName = 'family_hub_v1.db',
}) =>
    IndexedDbKeyValueStore(dbName: dbName);
