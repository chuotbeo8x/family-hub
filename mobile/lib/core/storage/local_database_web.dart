/// Kho lưu trữ khoá-giá trị bền vững trên Web bằng IndexedDB (`package:web`),
/// kèm dự phòng nhất quán trong RAM nếu trình duyệt chặn, lỗi ghi/xoá hoặc mất kết nối IndexedDB.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'local_database.dart';
import 'local_database_idb_driver.dart';
import 'local_database_idb_stub.dart'
    if (dart.library.js_interop) 'local_database_idb_browser.dart'
    as idb_platform;

/// Lưu JSON bền vững trong IndexedDB trên trình duyệt (không giới hạn 5 MB như
/// `localStorage`), hỗ trợ đồng thời nhiều DB (`family_hub_v1.db`, `family_hub_sync.db`).
class IndexedDbKeyValueStore implements LocalKeyValueStore {
  IndexedDbKeyValueStore({
    this.dbName = 'family_hub_v1.db',
    bool memoryFallbackOnly = false,
    @visibleForTesting IndexedDbDriver? driver,
  })  : _useMemoryFallback = memoryFallbackOnly,
        _driver = driver ?? idb_platform.createBrowserIndexedDbDriverImpl();

  final String dbName;
  final IndexedDbDriver _driver;

  final MemoryKeyValueStore _memoryFallback = MemoryKeyValueStore();
  final Set<String> _dirtyFallbackKeys = <String>{};
  final Set<String> _deletedFallbackKeys = <String>{};
  final Map<String, int> _keyRevisions = <String, int>{};
  final Map<String, Future<void>> _keyQueues = <String, Future<void>>{};

  bool _useMemoryFallback;
  IndexedDbSession? _db;
  Future<IndexedDbSession?>? _opening;
  bool _flushingFallback = false;

  @visibleForTesting
  bool get isMemoryFallbackActiveForTest => _useMemoryFallback;

  @visibleForTesting
  bool get hasOpenConnectionForTest => _db != null && !_db!.isClosed;

  @visibleForTesting
  Set<String> get dirtyFallbackKeysForTest =>
      Set<String>.unmodifiable(_dirtyFallbackKeys);

  @visibleForTesting
  Set<String> get deletedFallbackKeysForTest =>
      Set<String>.unmodifiable(_deletedFallbackKeys);

  @visibleForTesting
  int get pendingKeyQueueCountForTest => _keyQueues.length;

  int _nextRevision(String key) {
    final next = (_keyRevisions[key] ?? 0) + 1;
    _keyRevisions[key] = next;
    return next;
  }

  Future<void> _enqueueKeyOperation(
    String key,
    Future<void> Function() operation,
  ) {
    final prev = _keyQueues[key];
    final chain = prev == null
        ? Future<void>.value()
        : prev.catchError((Object _) {});
    late final Future<void> current;
    current = chain.then((_) => operation()).whenComplete(() {
      if (identical(_keyQueues[key], current)) {
        _keyQueues.remove(key);
      }
    });
    _keyQueues[key] = current;
    return current;
  }

  void _dropConnection([IndexedDbSession? session]) {
    final target = session ?? _db;
    if (target != null) {
      try {
        target.close();
      } catch (_) {}
      if (identical(_db, target)) {
        _db = null;
      }
    } else {
      _db = null;
    }
  }

  Future<void> _flushPendingFallback(IndexedDbSession db) async {
    if (_flushingFallback || _useMemoryFallback || db.isClosed) return;
    if (_dirtyFallbackKeys.isEmpty && _deletedFallbackKeys.isEmpty) return;
    _flushingFallback = true;
    try {
      for (final key in List<String>.from(_dirtyFallbackKeys)) {
        if (db.isClosed || !identical(_db, db)) break;
        if (_keyQueues.containsKey(key) || _deletedFallbackKeys.contains(key)) {
          continue;
        }
        final rev = _keyRevisions[key] ?? 0;
        final val = await _memoryFallback.readJson(key);
        if (val == null) {
          if ((_keyRevisions[key] ?? 0) == rev) {
            _dirtyFallbackKeys.remove(key);
          }
          continue;
        }
        if ((_keyRevisions[key] ?? 0) != rev) {
          continue;
        }
        try {
          await db.put(key, jsonEncode(val));
          if ((_keyRevisions[key] ?? 0) == rev) {
            _dirtyFallbackKeys.remove(key);
          }
        } on IndexedDbConnectionException {
          _dropConnection(db);
          break;
        } on IndexedDbOperationException {
          if (db.isClosed) {
            _dropConnection(db);
            break;
          }
        } catch (_) {
          if (db.isClosed) {
            _dropConnection(db);
            break;
          }
        }
      }

      for (final key in List<String>.from(_deletedFallbackKeys)) {
        if (db.isClosed || !identical(_db, db)) break;
        if (_keyQueues.containsKey(key) || _dirtyFallbackKeys.contains(key)) {
          continue;
        }
        final rev = _keyRevisions[key] ?? 0;
        try {
          await db.delete(key);
          if ((_keyRevisions[key] ?? 0) == rev) {
            _deletedFallbackKeys.remove(key);
          }
        } on IndexedDbConnectionException {
          _dropConnection(db);
          break;
        } on IndexedDbOperationException {
          if (db.isClosed) {
            _dropConnection(db);
            break;
          }
        } catch (_) {
          if (db.isClosed) {
            _dropConnection(db);
            break;
          }
        }
      }
    } finally {
      _flushingFallback = false;
    }
  }

  Future<IndexedDbSession?> _openDb() async {
    if (_useMemoryFallback) return null;
    if (_db != null && !_db!.isClosed) return _db;
    if (_db != null && _db!.isClosed) {
      _db = null;
    }
    if (_opening != null) return _opening;

    final completer = Completer<IndexedDbSession?>();
    _opening = completer.future;

    try {
      IndexedDbSession? openedSession;
      openedSession = await _driver.open(
        dbName,
        onConnectionLost: () {
          if (openedSession != null && identical(_db, openedSession)) {
            _db = null;
          }
        },
      );
      if (openedSession == null) {
        _useMemoryFallback = true;
        _db = null;
        if (!completer.isCompleted) {
          completer.complete(null);
        }
        return null;
      }
      _db = openedSession;
      if (identical(_opening, completer.future)) {
        _opening = null;
      }
      if (!completer.isCompleted) {
        completer.complete(openedSession);
      }
      await _flushPendingFallback(openedSession);
      return identical(_db, openedSession) ? openedSession : null;
    } catch (_) {
      _dropConnection();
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

  Future<Map<String, dynamic>?> _readFromMemoryFallback(String key) async {
    if (_deletedFallbackKeys.contains(key)) {
      return null;
    }
    return _memoryFallback.readJson(key);
  }

  Future<Map<String, dynamic>?> _decodeAndCacheRead(
    String key,
    String? raw,
    int tokenBeforeRead,
  ) async {
    if (_deletedFallbackKeys.contains(key)) {
      return null;
    }
    if (_dirtyFallbackKeys.contains(key)) {
      return await _memoryFallback.readJson(key);
    }
    if ((_keyRevisions[key] ?? 0) != tokenBeforeRead) {
      return await _memoryFallback.readJson(key);
    }
    if (raw == null) {
      if ((_keyRevisions[key] ?? 0) == tokenBeforeRead) {
        await _memoryFallback.deleteKey(key);
        if (_deletedFallbackKeys.contains(key)) {
          return null;
        }
        if ((_keyRevisions[key] ?? 0) != tokenBeforeRead) {
          return await _memoryFallback.readJson(key);
        }
      }
      return null;
    }
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    if (_deletedFallbackKeys.contains(key)) {
      return null;
    }
    if (_dirtyFallbackKeys.contains(key)) {
      return await _memoryFallback.readJson(key);
    }
    if ((_keyRevisions[key] ?? 0) != tokenBeforeRead) {
      return await _memoryFallback.readJson(key);
    }
    await _memoryFallback.writeJson(key, decoded);
    if (_deletedFallbackKeys.contains(key)) {
      return null;
    }
    if ((_keyRevisions[key] ?? 0) != tokenBeforeRead) {
      return await _memoryFallback.readJson(key);
    }
    return decoded;
  }

  @override
  Future<Map<String, dynamic>?> readJson(String key) async {
    final tokenBeforeRead = _keyRevisions[key] ?? 0;
    if (_deletedFallbackKeys.contains(key)) {
      return null;
    }
    if (_dirtyFallbackKeys.contains(key)) {
      return _memoryFallback.readJson(key);
    }
    if (_useMemoryFallback) {
      return _memoryFallback.readJson(key);
    }

    final db = await _openDb();
    if (_deletedFallbackKeys.contains(key)) {
      return null;
    }
    if (_dirtyFallbackKeys.contains(key)) {
      return await _memoryFallback.readJson(key);
    }
    if ((_keyRevisions[key] ?? 0) != tokenBeforeRead) {
      return await _memoryFallback.readJson(key);
    }
    if (db == null) {
      return _memoryFallback.readJson(key);
    }

    try {
      final raw = await db.get(key);
      return await _decodeAndCacheRead(key, raw, tokenBeforeRead);
    } on IndexedDbConnectionException {
      _dropConnection(db);
      if (_deletedFallbackKeys.contains(key)) {
        return null;
      }
      if (_dirtyFallbackKeys.contains(key) ||
          (_keyRevisions[key] ?? 0) != tokenBeforeRead) {
        return _readFromMemoryFallback(key);
      }
      final retryDb = await _openDb();
      if (_deletedFallbackKeys.contains(key)) {
        return null;
      }
      if (_dirtyFallbackKeys.contains(key) ||
          (_keyRevisions[key] ?? 0) != tokenBeforeRead ||
          retryDb == null) {
        return _readFromMemoryFallback(key);
      }
      try {
        final raw = await retryDb.get(key);
        return await _decodeAndCacheRead(key, raw, tokenBeforeRead);
      } on IndexedDbConnectionException {
        _dropConnection(retryDb);
        return _readFromMemoryFallback(key);
      } on IndexedDbOperationException {
        if (retryDb.isClosed) {
          _dropConnection(retryDb);
        }
        return _readFromMemoryFallback(key);
      } on FormatException {
        return _readFromMemoryFallback(key);
      } catch (_) {
        _dropConnection(retryDb);
        return _readFromMemoryFallback(key);
      }
    } on IndexedDbOperationException {
      if (db.isClosed) {
        _dropConnection(db);
      }
      return _readFromMemoryFallback(key);
    } on FormatException {
      return _readFromMemoryFallback(key);
    } catch (_) {
      _dropConnection(db);
      return _readFromMemoryFallback(key);
    }
  }

  @override
  Future<void> writeJson(String key, Map<String, dynamic> data) {
    final encoded = jsonEncode(data);
    final token = _nextRevision(key);
    final memoryWrite = _memoryFallback.writeJson(key, data);
    _deletedFallbackKeys.remove(key);
    if (_useMemoryFallback) {
      _dirtyFallbackKeys.remove(key);
      return memoryWrite;
    }
    _dirtyFallbackKeys.add(key);

    return _enqueueKeyOperation(key, () async {
      await memoryWrite;
      if ((_keyRevisions[key] ?? 0) != token) {
        return;
      }
      final db = await _openDb();
      if ((_keyRevisions[key] ?? 0) != token) {
        return;
      }
      if (db == null) {
        if (_useMemoryFallback && _keyRevisions[key] == token) {
          _dirtyFallbackKeys.remove(key);
        }
        return;
      }
      try {
        await db.put(key, encoded);
        if (_keyRevisions[key] == token) {
          _dirtyFallbackKeys.remove(key);
        }
      } on IndexedDbConnectionException {
        _dropConnection(db);
        if ((_keyRevisions[key] ?? 0) != token) {
          return;
        }
        final retryDb = await _openDb();
        if ((_keyRevisions[key] ?? 0) != token) {
          return;
        }
        if (retryDb == null) {
          if (_useMemoryFallback && _keyRevisions[key] == token) {
            _dirtyFallbackKeys.remove(key);
          }
          return;
        }
        try {
          await retryDb.put(key, encoded);
          if (_keyRevisions[key] == token) {
            _dirtyFallbackKeys.remove(key);
          }
        } on IndexedDbConnectionException {
          _dropConnection(retryDb);
        } on IndexedDbOperationException {
          if (retryDb.isClosed) {
            _dropConnection(retryDb);
          }
        } catch (_) {
          if (retryDb.isClosed) {
            _dropConnection(retryDb);
          }
        }
      } on IndexedDbOperationException {
        if (db.isClosed) {
          _dropConnection(db);
        }
        // Giữ key trong _dirtyFallbackKeys để readJson không đọc nhầm bản cũ/null từ IndexedDB.
      } catch (_) {
        if (db.isClosed) {
          _dropConnection(db);
        }
        // Giữ key trong _dirtyFallbackKeys để readJson không đọc nhầm bản cũ/null từ IndexedDB.
      }
    });
  }

  @override
  Future<void> deleteKey(String key) {
    final token = _nextRevision(key);
    final memoryDelete = _memoryFallback.deleteKey(key);
    _dirtyFallbackKeys.remove(key);
    if (_useMemoryFallback) {
      _deletedFallbackKeys.remove(key);
      return memoryDelete;
    }
    _deletedFallbackKeys.add(key);

    return _enqueueKeyOperation(key, () async {
      await memoryDelete;
      if ((_keyRevisions[key] ?? 0) != token) {
        return;
      }
      final db = await _openDb();
      if ((_keyRevisions[key] ?? 0) != token) {
        return;
      }
      if (db == null) {
        if (_useMemoryFallback && _keyRevisions[key] == token) {
          _deletedFallbackKeys.remove(key);
        }
        return;
      }
      try {
        await db.delete(key);
        if (_keyRevisions[key] == token) {
          _deletedFallbackKeys.remove(key);
        }
      } on IndexedDbConnectionException {
        _dropConnection(db);
        if ((_keyRevisions[key] ?? 0) != token) {
          return;
        }
        final retryDb = await _openDb();
        if ((_keyRevisions[key] ?? 0) != token) {
          return;
        }
        if (retryDb == null) {
          if (_useMemoryFallback && _keyRevisions[key] == token) {
            _deletedFallbackKeys.remove(key);
          }
          return;
        }
        try {
          await retryDb.delete(key);
          if (_keyRevisions[key] == token) {
            _deletedFallbackKeys.remove(key);
          }
        } on IndexedDbConnectionException {
          _dropConnection(retryDb);
        } on IndexedDbOperationException {
          if (retryDb.isClosed) {
            _dropConnection(retryDb);
          }
        } catch (_) {
          if (retryDb.isClosed) {
            _dropConnection(retryDb);
          }
        }
      } on IndexedDbOperationException {
        if (db.isClosed) {
          _dropConnection(db);
        }
        // Giữ key trong _deletedFallbackKeys để readJson không làm sống lại dữ liệu cũ.
      } catch (_) {
        if (db.isClosed) {
          _dropConnection(db);
        }
        // Giữ key trong _deletedFallbackKeys để readJson không làm sống lại dữ liệu cũ.
      }
    });
  }
}

/// Hàm khởi tạo kho lưu trữ trên nền tảng Web cho conditional import.
LocalKeyValueStore createPlatformKeyValueStoreImpl({
  String dbName = 'family_hub_v1.db',
}) =>
    IndexedDbKeyValueStore(dbName: dbName);
