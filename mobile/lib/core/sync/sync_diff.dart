/// So hai bản JSON của FamilyHubState, ra danh sách thao tác gửi lên.
/// Thuần Dart, không phụ thuộc Firebase.
library;

import 'remote_store.dart';
import 'sync_routes.dart';

/// Tên bản ghi duy nhất của route singleDoc.
const _singleDocId = 'value';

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

/// Mã tài liệu Firestore hợp lệ: không rỗng, không có '/', không là '.' '..'.
bool _validId(String id) =>
    id.isNotEmpty && !id.contains('/') && id != '.' && id != '..';

Map<String, dynamic> _asMap(Object m) =>
    Map<String, dynamic>.from(m as Map);

/// Các thao tác cần gửi để đưa phạm vi [scope] từ [before] lên [after].
///
/// - Khoá thiếu ở [before] coi như rỗng (lần đầu gửi tất cả).
/// - Khoá thiếu ở [after] coi như không đổi (không xoá).
/// - Route chỉ ở máy và bản ghi thuộc phạm vi khác không bao giờ có op.
List<RemoteOp> diffForScope({
  required Map<String, dynamic> before,
  required Map<String, dynamic> after,
  required SyncScope scope,
  required String basePath,
}) {
  final ops = <RemoteOp>[];
  if (scope == SyncScope.localOnly) return ops;
  for (final route in syncRoutes.values) {
    if (route.defaultScope == SyncScope.localOnly) continue;
    if (!after.containsKey(route.jsonKey)) continue;
    final path = '$basePath/${route.collection}';
    switch (route.shape) {
      case RouteShape.list:
        _diffList(route, path, before[route.jsonKey], after[route.jsonKey],
            scope, ops);
      case RouteShape.mapOfDocs:
        _diffMap(route, path, before[route.jsonKey], after[route.jsonKey],
            scope, ops);
      case RouteShape.singleDoc:
        _diffSingle(route, path, before[route.jsonKey], after[route.jsonKey],
            scope, ops);
    }
  }
  return ops;
}

/// id -> bản ghi, bỏ bản ghi không hợp lệ.
Map<String, Map<String, dynamic>> _indexList(SyncRoute r, Object? raw) {
  final out = <String, Map<String, dynamic>>{};
  if (raw is! List) return out;
  for (final item in raw) {
    if (item is! Map) continue;
    final rec = _asMap(item);
    final id = rec[r.idField]?.toString() ?? '';
    if (!_validId(id)) continue;
    out[id] = rec;
  }
  return out;
}

void _diffList(SyncRoute r, String path, Object? before, Object? after,
    SyncScope scope, List<RemoteOp> ops) {
  if (after is! List) return;
  final b = _indexList(r, before);
  final a = _indexList(r, after);
  // Xoá: có trước (thuộc scope) mà không còn, hoặc đã đổi scope.
  for (final e in b.entries) {
    if (scopeOfItem(r, e.value) != scope) continue;
    final now = a[e.key];
    if (now == null || scopeOfItem(r, now) != scope) {
      ops.add(DeleteOp(path, e.key));
    }
  }
  for (final e in a.entries) {
    if (scopeOfItem(r, e.value) != scope) continue;
    final old = b[e.key];
    if (old == null || scopeOfItem(r, old) != scope) {
      ops.add(UpsertOp(path, e.key, e.value));
      continue;
    }
    if (_deepEq(old, e.value)) continue;
    final counters = r.counterFields;
    if (counters.isEmpty) {
      ops.add(UpsertOp(path, e.key, e.value));
      continue;
    }
    final others = {...e.value}..removeWhere((k, _) => counters.contains(k));
    final oldOthers = {...old}..removeWhere((k, _) => counters.contains(k));
    if (!_deepEq(oldOthers, others)) {
      ops.add(UpsertOp(path, e.key, others, merge: true));
    }
    for (final f in counters) {
      final nv = e.value[f];
      final ov = old[f] ?? 0;
      if (nv is num && ov is num && nv != ov) {
        ops.add(IncrementOp(path, e.key, f, nv - ov));
      }
    }
  }
}

Map<String, dynamic> _docData(Object? v) =>
    v is Map ? _asMap(v) : <String, dynamic>{'value': v};

void _diffMap(SyncRoute r, String path, Object? before, Object? after,
    SyncScope scope, List<RemoteOp> ops) {
  if (after is! Map) return;
  final b = before is Map ? _asMap(before) : <String, dynamic>{};
  final a = _asMap(after);
  SyncScope scopeOf(Object? v) =>
      v is Map ? scopeOfItem(r, _asMap(v)) : r.defaultScope;
  for (final e in b.entries) {
    if (!_validId(e.key) || scopeOf(e.value) != scope) continue;
    if (!a.containsKey(e.key) || scopeOf(a[e.key]) != scope) {
      ops.add(DeleteOp(path, e.key));
    }
  }
  for (final e in a.entries) {
    if (!_validId(e.key) || scopeOf(e.value) != scope) continue;
    if (b.containsKey(e.key) &&
        scopeOf(b[e.key]) == scope &&
        _deepEq(b[e.key], e.value)) {
      continue;
    }
    ops.add(UpsertOp(path, e.key, _docData(e.value)));
  }
}

void _diffSingle(SyncRoute r, String path, Object? before, Object? after,
    SyncScope scope, List<RemoteOp> ops) {
  if (r.defaultScope != scope) return;
  var b = before;
  var a = after;
  if (r.jsonKey == 'spaceSettings') {
    // Chỉ phần của gia đình; cá nhân và dòng họ không đi đường này.
    a = a is Map ? a['family'] : null;
    b = b is Map ? b['family'] : null;
    if (a == null) return;
  }
  if (_deepEq(a, b)) return;
  ops.add(UpsertOp(path, _singleDocId, {'value': a}));
}
