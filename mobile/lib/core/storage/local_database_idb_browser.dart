/// Trình điều khiển IndexedDB thật trên trình duyệt Web (`package:web`).
library;

import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'local_database_idb_driver.dart';

@JS('indexedDB')
external web.IDBFactory? get _browserIndexedDb;

const String _kvStoreName = 'app_kv_store';

bool _isConnectionDomErrorName(String? name) => switch (name) {
      'InvalidStateError' ||
      'NotFoundError' ||
      'TransactionInactiveError' ||
      'AbortError' ||
      'UnknownError' =>
        true,
      _ => false,
    };

class _BrowserIndexedDbSession implements IndexedDbSession {
  _BrowserIndexedDbSession(this._db);

  final web.IDBDatabase _db;
  bool _closed = false;

  @override
  bool get isClosed => _closed;

  void markClosed() {
    _closed = true;
  }

  @override
  void close() {
    _closed = true;
    try {
      _db.close();
    } catch (_) {}
  }

  Future<T> _runIdbRequest<T>(
    web.IDBRequest request,
    T Function(JSAny? res) mapper,
  ) {
    final completer = Completer<T>();
    request.onsuccess = ((web.Event _) {
      if (completer.isCompleted) return;
      try {
        completer.complete(mapper(request.result));
      } catch (e, st) {
        completer.completeError(
          IndexedDbOperationException(e.toString()),
          st,
        );
      }
    }).toJS;
    request.onerror = ((web.Event _) {
      if (completer.isCompleted) return;
      final err = request.error;
      final msg = err?.message ?? 'IndexedDB request failed';
      if (_isConnectionDomErrorName(err?.name)) {
        _closed = true;
        completer.completeError(IndexedDbConnectionException(msg));
      } else {
        completer.completeError(IndexedDbOperationException(msg));
      }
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
        final err = tx.error;
        final msg = err?.message ?? 'IndexedDB transaction failed';
        if (_isConnectionDomErrorName(err?.name)) {
          _closed = true;
          completer.completeError(IndexedDbConnectionException(msg));
        } else {
          completer.completeError(IndexedDbOperationException(msg));
        }
      }
    }).toJS;
    tx.onabort = ((web.Event _) {
      if (!completer.isCompleted) {
        final err = tx.error;
        final msg = err?.message ?? 'IndexedDB transaction aborted';
        if (err == null || _isConnectionDomErrorName(err.name)) {
          _closed = true;
          completer.completeError(IndexedDbConnectionException(msg));
        } else {
          completer.completeError(IndexedDbOperationException(msg));
        }
      }
    }).toJS;
    return completer.future;
  }

  @override
  Future<String?> get(String key) async {
    if (_closed) {
      throw const IndexedDbConnectionException('IndexedDB connection closed');
    }
    final web.IDBRequest req;
    try {
      final tx = _db.transaction(_kvStoreName.toJS, 'readonly');
      final store = tx.objectStore(_kvStoreName);
      req = store.get(key.toJS);
    } catch (e) {
      _closed = true;
      throw IndexedDbConnectionException('IndexedDB transaction error: $e');
    }
    return _runIdbRequest<String?>(req, (res) {
      if (res.isUndefinedOrNull) return null;
      if (res!.typeofEquals('string')) return (res as JSString).toDart;
      return null;
    });
  }

  @override
  Future<void> put(String key, String value) async {
    if (_closed) {
      throw const IndexedDbConnectionException('IndexedDB connection closed');
    }
    final web.IDBTransaction tx;
    try {
      tx = _db.transaction(_kvStoreName.toJS, 'readwrite');
      final store = tx.objectStore(_kvStoreName);
      store.put(value.toJS, key.toJS);
    } catch (e) {
      _closed = true;
      throw IndexedDbConnectionException('IndexedDB transaction error: $e');
    }
    await _awaitTransaction(tx);
  }

  @override
  Future<void> delete(String key) async {
    if (_closed) {
      throw const IndexedDbConnectionException('IndexedDB connection closed');
    }
    final web.IDBTransaction tx;
    try {
      tx = _db.transaction(_kvStoreName.toJS, 'readwrite');
      final store = tx.objectStore(_kvStoreName);
      store.delete(key.toJS);
    } catch (e) {
      _closed = true;
      throw IndexedDbConnectionException('IndexedDB transaction error: $e');
    }
    await _awaitTransaction(tx);
  }
}

class _BrowserIndexedDbDriver implements IndexedDbDriver {
  @override
  Future<IndexedDbSession?> open(
    String dbName, {
    required void Function() onConnectionLost,
  }) async {
    final factory = _browserIndexedDb;
    if (factory == null || factory.isUndefinedOrNull) {
      return null;
    }

    final completer = Completer<IndexedDbSession?>();
    Object? upgradeError;

    try {
      final request = factory.open(dbName, 1);

      request.onupgradeneeded = ((web.IDBVersionChangeEvent _) {
        try {
          final res = request.result;
          if (res.isUndefinedOrNull) {
            throw const IndexedDbConnectionException(
              'IndexedDB result null during upgrade',
            );
          }
          final db = res as web.IDBDatabase;
          if (!db.objectStoreNames.contains(_kvStoreName)) {
            db.createObjectStore(_kvStoreName);
          }
        } catch (e) {
          upgradeError = e;
          try {
            request.transaction?.abort();
          } catch (_) {}
        }
      }).toJS;

      request.onsuccess = ((web.Event _) {
        if (completer.isCompleted) {
          try {
            final res = request.result;
            if (!res.isUndefinedOrNull) {
              (res as web.IDBDatabase).close();
            }
          } catch (_) {}
          return;
        }
        try {
          final res = request.result;
          if (res.isUndefinedOrNull) {
            completer.completeError(
              const IndexedDbConnectionException(
                'IndexedDB open returned null database',
              ),
            );
            return;
          }
          final db = res as web.IDBDatabase;
          if (upgradeError != null || !db.objectStoreNames.contains(_kvStoreName)) {
            try {
              db.close();
            } catch (_) {}
            completer.completeError(
              IndexedDbConnectionException(
                'IndexedDB object store "$_kvStoreName" unavailable: '
                '${upgradeError ?? 'missing store'}',
              ),
            );
            return;
          }

          final session = _BrowserIndexedDbSession(db);
          db.onversionchange = ((web.Event _) {
            session.markClosed();
            try {
              db.close();
            } catch (_) {}
            onConnectionLost();
          }).toJS;
          db.onclose = ((web.Event _) {
            session.markClosed();
            onConnectionLost();
          }).toJS;
          completer.complete(session);
        } catch (e, st) {
          if (!completer.isCompleted) {
            completer.completeError(
              IndexedDbConnectionException(e.toString()),
              st,
            );
          }
        }
      }).toJS;

      request.onerror = ((web.Event _) {
        if (completer.isCompleted) return;
        final msg = upgradeError?.toString() ??
            request.error?.message ??
            'IndexedDB open failed';
        completer.completeError(IndexedDbConnectionException(msg));
      }).toJS;

      request.onblocked = ((web.Event _) {
        if (completer.isCompleted) return;
        completer.completeError(
          const IndexedDbConnectionException('IndexedDB open blocked'),
        );
      }).toJS;

      return await completer.future;
    } catch (e, st) {
      if (!completer.isCompleted) {
        completer.completeError(
          e is IndexedDbConnectionException
              ? e
              : IndexedDbConnectionException(e.toString()),
          st,
        );
      }
      return await completer.future;
    }
  }
}

IndexedDbDriver createBrowserIndexedDbDriverImpl() => _BrowserIndexedDbDriver();
