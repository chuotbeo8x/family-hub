/// Bộ đồng bộ dữ liệu Gia đình: gửi thay đổi trên máy, nhận thay đổi từ
/// máy khác, trộn, và nhớ bản đã gửi (shadow) để biết phần nào chưa gửi.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../state/app_state.dart';
import '../storage/local_database.dart';
import 'remote_store.dart';
import 'sync_diff.dart';
import 'sync_routes.dart';

enum SyncStatus { off, syncing, synced, offline, error }

/// Gom các lần đổi liên tiếp trong khoảng này rồi mới gửi.
const _debounce = Duration(milliseconds: 800);

/// Tên bản ghi duy nhất của route singleDoc (giống sync_diff.dart).
const _singleDocId = 'value';

const _family = SyncScope.family;

/// Các route có thể thuộc Gia đình. Route chỉ ở máy không bao giờ chạm tới.
final List<SyncRoute> _routes = [
  for (final r in syncRoutes.values)
    if (r.defaultScope == SyncScope.family) r,
];

dynamic _deepCopy(dynamic v) {
  if (v is Map) {
    return <String, dynamic>{
      for (final e in v.entries) e.key.toString(): _deepCopy(e.value),
    };
  }
  if (v is List) return [for (final x in v) _deepCopy(x)];
  return v;
}

bool _deepEq(dynamic a, dynamic b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (!b.containsKey(e.key) || !_deepEq(e.value, b[e.key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_deepEq(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

bool _validId(String id) =>
    id.isNotEmpty && !id.contains('/') && id != '.' && id != '..';

/// Bỏ các trường server tự thêm.
Map<String, dynamic> _strip(Map<String, dynamic> data) =>
    (_deepCopy(data) as Map<String, dynamic>)
      ..remove('_by')
      ..remove('_at');

/// Ngược với cách sync_diff bọc giá trị không phải Map thành {'value': v}.
dynamic _unwrap(Map<String, dynamic> data) =>
    data.length == 1 && data.containsKey('value') ? data['value'] : data;

String? _idOf(SyncRoute r, Object? item) {
  if (item is! Map) return null;
  final id = item[r.idField]?.toString() ?? '';
  return _validId(id) ? id : null;
}

bool _inScope(SyncRoute r, Object? item) =>
    item is Map && scopeOfItem(r, Map<String, dynamic>.from(item)) == _family;

bool _mapValueInScope(SyncRoute r, Object? v) => v is Map
    ? scopeOfItem(r, Map<String, dynamic>.from(v)) == _family
    : r.defaultScope == _family;

/// Phần Gia đình của một bản JSON FamilyHubState (bản sao sâu).
Map<String, dynamic> _projectFamily(Map<String, dynamic> json) {
  final out = <String, dynamic>{};
  for (final r in _routes) {
    if (!json.containsKey(r.jsonKey)) continue;
    final v = json[r.jsonKey];
    switch (r.shape) {
      case RouteShape.list:
        if (v is! List) continue;
        out[r.jsonKey] = [
          for (final item in v)
            if (_idOf(r, item) != null && _inScope(r, item)) _deepCopy(item),
        ];
      case RouteShape.mapOfDocs:
        if (v is! Map) continue;
        out[r.jsonKey] = <String, dynamic>{
          for (final e in v.entries)
            if (_validId(e.key.toString()) && _mapValueInScope(r, e.value))
              e.key.toString(): _deepCopy(e.value),
        };
      case RouteShape.singleDoc:
        if (r.jsonKey == 'spaceSettings') {
          if (v is Map && v['family'] != null) {
            out[r.jsonKey] = {'family': _deepCopy(v['family'])};
          }
        } else {
          out[r.jsonKey] = _deepCopy(v);
        }
    }
  }
  return out;
}

/// Giá trị singleDoc (với spaceSettings: phần 'family').
Object? _singleValue(SyncRoute r, Object? v) {
  if (r.jsonKey != 'spaceSettings') return v;
  return v is Map ? v['family'] : null;
}

/// Bản ghi mới với ô đếm: giữ phần chưa gửi trên máy.
/// newLocal = remote + (local - shadow).
Map<String, dynamic> _withCounters(
  SyncRoute r, {
  required Map<String, dynamic> base,
  required Map<String, dynamic> local,
  required Map<String, dynamic>? shadow,
  required Map<String, dynamic> remote,
}) {
  final out = <String, dynamic>{...base};
  for (final f in r.counterFields) {
    final rv = remote[f];
    final lv = local[f];
    final sv = shadow?[f] ?? rv;
    if (rv is num && lv is num && sv is num) {
      final n = rv + (lv - sv);
      out[f] = (rv is int && lv is int && sv is int) ? n.toInt() : n;
    }
  }
  return out;
}

class SyncEngine {
  SyncEngine({
    required FamilyHubState state,
    required RemoteStore remote,
    required LocalKeyValueStore local,
    required String deviceId,
  })  : _state = state,
        _remote = remote,
        _local = local,
        _deviceId = deviceId;

  final FamilyHubState _state;
  final RemoteStore _remote;
  final LocalKeyValueStore _local;
  final String _deviceId;

  final ValueNotifier<SyncStatus> _status = ValueNotifier(SyncStatus.off);
  ValueListenable<SyncStatus> get status => _status;

  DateTime? _lastSyncedAt;
  DateTime? get lastSyncedAt => _lastSyncedAt;

  String? _familyId;

  /// Những gì bộ đồng bộ tin là server đang có (phần Gia đình), cùng dạng
  /// với FamilyHubState.toJson().
  Map<String, dynamic> _shadow = {};

  /// Đã tải và trộn dữ liệu server lần đầu chưa.
  bool _pulled = false;

  final List<StreamSubscription<void>> _watchSubs = [];
  StreamSubscription<void>? _localSub;
  Timer? _debounceTimer;

  /// Chuỗi các lần gửi: mỗi lúc chỉ một lần gửi đang chạy.
  Future<void> _pushChain = Future.value();

  /// > 0: đang khởi động hoặc đang gửi; thay đổi từ server phải chờ.
  int _hold = 0;
  final List<(SyncRoute, List<RemoteChange>)> _held = [];

  String get _base => 'families/$_familyId';
  String get _shadowKey => 'sync_shadow_$_familyId';

  /// Tải hết, trộn, gửi phần còn thiếu, rồi nghe thay đổi.
  Future<void> start({required String familyId}) async {
    if (_familyId != null) await stop();
    _familyId = familyId;
    _status.value = SyncStatus.syncing;
    _hold++;
    try {
      for (final r in _routes) {
        _watchSubs.add(_remote.watch('$_base/${r.collection}').listen(
              (changes) => _onRemote(r, changes),
              onError: (_) => _status.value = SyncStatus.error,
            ));
      }
      await _pull();
    } finally {
      _release();
    }
    _localSub = _state.localChanges.listen((_) => _schedulePush());
    await _push();
  }

  Future<void> stop() async {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    await _localSub?.cancel();
    _localSub = null;
    for (final s in _watchSubs) {
      await s.cancel();
    }
    _watchSubs.clear();
    await _pushChain;
    _held.clear();
    _hold = 0;
    _familyId = null;
    // Lần gửi cuối có thể đã hẹn thêm một lần gửi.
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _pulled = false;
    _shadow = {};
    _status.value = SyncStatus.off;
  }

  /// Gửi ngay (bỏ thời gian chờ gom).
  Future<void> flush() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    return _push();
  }

  void _schedulePush() {
    if (_familyId == null) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(_debounce, () {
      _debounceTimer = null;
      unawaited(_push());
    });
  }

  Future<void> _push() {
    final next = _pushChain.then((_) => _pushNow());
    _pushChain = next.catchError((Object _) {});
    return next;
  }

  Future<void> _pushNow() async {
    if (_familyId == null) return;
    if (!_pulled) {
      _hold++;
      try {
        await _pull();
      } finally {
        _release();
      }
      if (!_pulled) return;
    }
    final after = _projectFamily(_state.toJson());
    final ops = diffForScope(
      before: _shadow,
      after: after,
      scope: _family,
      basePath: _base,
    );
    if (ops.isEmpty) {
      if (_status.value == SyncStatus.syncing) {
        _status.value = SyncStatus.synced;
      }
      return;
    }
    _hold++;
    try {
      await _remote.apply(ops, deviceId: _deviceId);
      _shadow = after;
      await _saveShadow();
      _lastSyncedAt = DateTime.now();
      _status.value = SyncStatus.synced;
    } on RemoteOfflineException {
      _status.value = SyncStatus.offline;
    } catch (_) {
      _status.value = SyncStatus.error;
    } finally {
      _release();
    }
  }

  Future<void> _saveShadow() async {
    final id = _familyId;
    if (id == null) return;
    try {
      await _local.writeJson('sync_shadow_$id', _shadow);
    } catch (_) {}
  }

  // ---------------------------------------------------------------- Tải về

  /// Tải hết dữ liệu Gia đình từ server rồi trộn với dữ liệu trên máy.
  Future<void> _pull() async {
    Map<String, dynamic>? saved;
    final remoteAll = <String, Map<String, Map<String, dynamic>>>{};
    try {
      saved = await _local.readJson(_shadowKey);
      for (final r in _routes) {
        final docs = await _remote.fetchAll('$_base/${r.collection}');
        remoteAll[r.jsonKey] = {
          for (final e in docs.entries) e.key: _strip(e.value),
        };
      }
    } on RemoteOfflineException {
      _status.value = SyncStatus.offline;
      return;
    } catch (_) {
      _status.value = SyncStatus.error;
      return;
    }
    if (_familyId == null) return;

    final hasShadow = saved != null;
    final prev = saved ?? const <String, dynamic>{};
    final local = _state.toJson();
    final partial = <String, dynamic>{};
    final shadow = <String, dynamic>{};

    // Lần đầu trên máy này: server thắng với bản ghi có ở cả hai.
    // Mở lại app: bản ghi chưa sửa trên máy (bằng shadow) lấy theo server,
    // bản ghi đã sửa mà chưa gửi giữ của máy.
    Object? resolve(SyncRoute r, Object? l, Object? s, Object? rem,
        {required bool hasRemote}) {
      if (!hasShadow) return hasRemote ? rem : l;
      if (_deepEq(l, s)) return hasRemote ? rem : null;
      if (hasRemote &&
          r.counterFields.isNotEmpty &&
          l is Map<String, dynamic> &&
          s is Map<String, dynamic> &&
          rem is Map<String, dynamic>) {
        return _withCounters(r, base: l, local: l, shadow: s, remote: rem);
      }
      return l;
    }

    for (final r in _routes) {
      final remote = remoteAll[r.jsonKey] ?? const {};
      final lv = _deepCopy(local[r.jsonKey]);
      final sv = prev[r.jsonKey];
      switch (r.shape) {
        case RouteShape.list:
          final shadowById = <String, Map<String, dynamic>>{
            if (sv is List)
              for (final item in sv)
                if (_idOf(r, item) != null)
                  _idOf(r, item)!: Map<String, dynamic>.from(item as Map),
          };
          final out = <dynamic>[];
          final seen = <String>{};
          for (final item in lv is List ? lv : const []) {
            final id = _idOf(r, item);
            if (id == null) {
              out.add(item);
              continue;
            }
            seen.add(id);
            if (!_inScope(r, item)) {
              out.add(item);
              continue;
            }
            final v = resolve(r, item, shadowById[id], remote[id],
                hasRemote: remote.containsKey(id));
            if (v != null) out.add(v);
          }
          final fresh = [
            for (final e in remote.entries)
              if (!seen.contains(e.key) &&
                  (!hasShadow || !shadowById.containsKey(e.key)))
                e.value,
          ];
          out.insertAll(0, fresh);
          if (!_deepEq(out, lv)) partial[r.jsonKey] = out;
          shadow[r.jsonKey] = [for (final d in remote.values) _deepCopy(d)];
        case RouteShape.mapOfDocs:
          final lm = lv is Map ? Map<String, dynamic>.from(lv) : null;
          if (lm == null) break;
          final sm = sv is Map ? sv : const {};
          final out = <String, dynamic>{};
          for (final e in lm.entries) {
            if (!_validId(e.key) || !_mapValueInScope(r, e.value)) {
              out[e.key] = e.value;
              continue;
            }
            final has = remote.containsKey(e.key);
            final v = resolve(
                r, e.value, sm[e.key], has ? _unwrap(remote[e.key]!) : null,
                hasRemote: has);
            if (v != null) out[e.key] = v;
          }
          for (final e in remote.entries) {
            if (lm.containsKey(e.key)) continue;
            if (hasShadow && sm.containsKey(e.key)) continue;
            out[e.key] = _unwrap(e.value);
          }
          if (!_deepEq(out, lm)) partial[r.jsonKey] = out;
          shadow[r.jsonKey] = <String, dynamic>{
            for (final e in remote.entries) e.key: _unwrap(e.value),
          };
        case RouteShape.singleDoc:
          final doc = remote[_singleDocId];
          if (doc == null) break;
          final rem = _unwrap(doc);
          final l = _singleValue(r, lv);
          final s = _singleValue(r, sv);
          final v = resolve(r, l, s, rem, hasRemote: true);
          if (r.jsonKey == 'spaceSettings') {
            shadow[r.jsonKey] = {'family': _deepCopy(rem)};
            if (v != null && !_deepEq(v, l)) {
              partial[r.jsonKey] = {
                if (lv is Map) ...Map<String, dynamic>.from(lv),
                'family': v,
              };
            }
          } else {
            shadow[r.jsonKey] = _deepCopy(rem);
            if (v != null && !_deepEq(v, l)) partial[r.jsonKey] = v;
          }
      }
    }

    _shadow = shadow;
    if (partial.isNotEmpty) _state.applyRemoteJson(partial);
    await _saveShadow();
    _pulled = true;
    _lastSyncedAt = DateTime.now();
  }

  // ------------------------------------------------------- Nhận thay đổi

  void _onRemote(SyncRoute r, List<RemoteChange> changes) {
    if (_familyId == null) return;
    if (_hold > 0) {
      _held.add((r, changes));
      return;
    }
    _applyRemote(r, changes);
  }

  void _release() {
    _hold--;
    if (_hold > 0) return;
    while (_held.isNotEmpty && _hold == 0 && _familyId != null) {
      final (r, changes) = _held.removeAt(0);
      _applyRemote(r, changes);
    }
  }

  void _applyRemote(SyncRoute r, List<RemoteChange> changes) {
    final key = r.jsonKey;
    final json = _state.toJson();
    var localChanged = false;
    var pendingLeft = false;
    Object? newLocal;

    switch (r.shape) {
      case RouteShape.list:
        final list = [...(_deepCopy(json[key]) as List? ?? const [])];
        final sList = [...(_shadow[key] as List? ?? const [])];
        int indexIn(List l, String id) =>
            l.indexWhere((x) => _idOf(r, x) == id);
        // Bản ghi mới chèn lên đầu, giữ thứ tự giữa chúng trong cùng một lô.
        var insertAt = 0;
        for (final c in changes) {
          final rem = c.data == null ? null : _strip(c.data!);
          final si = indexIn(sList, c.id);
          final s =
              si == -1 ? null : Map<String, dynamic>.from(sList[si] as Map);
          final li = indexIn(list, c.id);
          final l =
              li == -1 ? null : Map<String, dynamic>.from(list[li] as Map);

          // Shadow luôn theo server.
          if (rem == null) {
            if (si != -1) sList.removeAt(si);
          } else if (si == -1) {
            sList.add(rem);
          } else {
            sList[si] = rem;
          }

          if (l != null && !_inScope(r, l)) continue; // phạm vi khác: để yên
          if (c.fromThisDevice) {
            // Bản vọng lại của chính máy này: chỉ ô đếm cần tính lại.
            if (r.counterFields.isEmpty || rem == null || l == null) {
              if (!_deepEq(l, rem)) pendingLeft = true;
              continue;
            }
            final n =
                _withCounters(r, base: l, local: l, shadow: s, remote: rem);
            if (!_deepEq(n, l)) {
              list[li] = n;
              localChanged = true;
            }
            continue;
          }
          if (rem == null) {
            if (li != -1) {
              list.removeAt(li);
              localChanged = true;
            }
            continue;
          }
          final n = (r.counterFields.isNotEmpty && l != null && s != null)
              ? _withCounters(r, base: rem, local: l, shadow: s, remote: rem)
              : rem;
          if (li == -1) {
            list.insert(insertAt++, n);
          } else {
            list[li] = n;
          }
          localChanged = true;
        }
        _shadow[key] = sList;
        newLocal = list;
      case RouteShape.mapOfDocs:
        final map =
            Map<String, dynamic>.from(_deepCopy(json[key]) as Map? ?? const {});
        final sMap =
            Map<String, dynamic>.from(_shadow[key] as Map? ?? const {});
        for (final c in changes) {
          final rem = c.data == null ? null : _unwrap(_strip(c.data!));
          if (c.data == null) {
            sMap.remove(c.id);
          } else {
            sMap[c.id] = rem;
          }
          if (map.containsKey(c.id) && !_mapValueInScope(r, map[c.id])) {
            continue;
          }
          if (c.fromThisDevice) {
            if (!_deepEq(map[c.id], rem)) pendingLeft = true;
            continue;
          }
          if (c.data == null) {
            if (map.remove(c.id) != null) localChanged = true;
          } else {
            map[c.id] = _deepCopy(rem);
            localChanged = true;
          }
        }
        _shadow[key] = sMap;
        newLocal = map;
      case RouteShape.singleDoc:
        for (final c in changes) {
          if (c.id != _singleDocId || c.data == null) continue;
          final rem = _unwrap(_strip(c.data!));
          _shadow[key] = key == 'spaceSettings'
              ? {'family': _deepCopy(rem)}
              : _deepCopy(rem);
          final l = _singleValue(r, json[key]);
          if (c.fromThisDevice) {
            if (!_deepEq(l, rem)) pendingLeft = true;
            continue;
          }
          newLocal = key == 'spaceSettings'
              ? {
                  if (json[key] is Map)
                    ...Map<String, dynamic>.from(json[key] as Map),
                  'family': _deepCopy(rem),
                }
              : _deepCopy(rem);
          localChanged = true;
        }
    }

    if (localChanged && newLocal != null) {
      _state.applyRemoteJson({key: newLocal});
    }
    unawaited(_saveShadow());
    _lastSyncedAt = DateTime.now();
    // Sau khi trộn mà máy vẫn khác server (ví dụ hai máy sửa cùng lúc),
    // gửi lại để hai bên khớp nhau.
    if (pendingLeft) _schedulePush();
  }
}
