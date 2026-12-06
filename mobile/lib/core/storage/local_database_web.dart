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

  bool _useMemoryFallback;
  IndexedDbSession? _db;
  Future<IndexedDbSession?>? _opening;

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

  int _nextRevision(String key) {
    final next = (_keyRevisions[key] ?? 0) + 1;
    _keyRevisions[key] = next;
    return next;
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
      if (!completer.isCompleted) {
        completer.complete(openedSession);
      }
      return openedSession;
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

  @override
  Future<Map<String, dynamic>?> readJson(String key) async {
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
    if (db == null) {
      return _memoryFallback.readJson(key);
    }

    final tokenBeforeRead = _keyRevisions[key] ?? 0;
    try {
      final raw = await db.get(key);
      if (_deletedFallbackKeys.contains(key)) {
        return null;
      }
      if (_dirtyFallbackKeys.contains(key)) {
        return await _memoryFallback.readJson(key);
      }
      if (raw == null) {
        if ((_keyRevisions[key] ?? 0) == tokenBeforeRead) {
          await _memoryFallback.deleteKey(key);
        }
        return null;
      }
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      if ((_keyRevisions[key] ?? 0) == tokenBeforeRead) {
        await _memoryFallback.writeJson(key, decoded);
      }
      return decoded;
    } on IndexedDbConnectionException {
      _dropConnection(db);
      return _memoryFallback.readJson(key);
    } on FormatException {
      return _memoryFallback.readJson(key);
    } catch (_) {
      _dropConnection(db);
      return _memoryFallback.readJson(key);
    }
  }

  @override
  Future<void> writeJson(String key, Map<String, dynamic> data) async {
    final token = _nextRevision(key);
    await _memoryFallback.writeJson(key, data);
    _deletedFallbackKeys.remove(key);
    if (_useMemoryFallback) {
      _dirtyFallbackKeys.remove(key);
      return;
    }
    _dirtyFallbackKeys.add(key);

    final db = await _openDb();
    if (db == null) {
      return;
    }
    try {
      final encoded = jsonEncode(data);
      await db.put(key, encoded);
      if (_keyRevisions[key] == token) {
        _dirtyFallbackKeys.remove(key);
      }
    } on IndexedDbConnectionException {
      _dropConnection(db);
    } catch (_) {
      if (db.isClosed) {
        _dropConnection(db);
      }
      // Giữ key trong _dirtyFallbackKeys để readJson không đọc nhầm bản cũ/null từ IndexedDB.
    }
  }

  @override
  Future<void> deleteKey(String key) async {
    final token = _nextRevision(key);
    await _memoryFallback.deleteKey(key);
    _dirtyFallbackKeys.remove(key);
    if (_useMemoryFallback) {
      _deletedFallbackKeys.remove(key);
      return;
    }
    _deletedFallbackKeys.add(key);

    final db = await _openDb();
    if (db == null) {
      return;
    }
    try {
      await db.delete(key);
      if (_keyRevisions[key] == token) {
        _deletedFallbackKeys.remove(key);
      }
    } on IndexedDbConnectionException {
      _dropConnection(db);
    } catch (_) {
      if (db.isClosed) {
        _dropConnection(db);
      }
      // Giữ key trong _deletedFallbackKeys để readJson không làm sống lại dữ liệu cũ.
    }
  }
}

/// Hàm khởi tạo kho lưu trữ trên nền tảng Web cho conditional import.
LocalKeyValueStore createPlatformKeyValueStoreImpl({
  String dbName = 'family_hub_v1.db',
}) =>
    IndexedDbKeyValueStore(dbName: dbName);
