/// So hai bản JSON của FamilyHubState, ra danh sách thao tác gửi lên.
/// Thuần Dart, không phụ thuộc Firebase.
library;

import 'remote_store.dart';
import 'sync_merge.dart' show syncDeepEq;
import 'sync_routes.dart';

/// Tên bản ghi duy nhất của route singleDoc.
const _singleDocId = 'value';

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
  Iterable<SyncRoute>? routes,
}) {
  final ops = <RemoteOp>[];
  if (scope == SyncScope.localOnly) return ops;
  for (final route in routes ?? syncRoutes.values) {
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
    if (r.upsertOnly) break;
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
    if (syncDeepEq(old, e.value)) continue;
    final counters = r.counterFields;
    if (counters.isEmpty) {
      ops.add(UpsertOp(path, e.key, e.value));
      continue;
    }
    final others = {...e.value}..removeWhere((k, _) => counters.contains(k));
    final oldOthers = {...old}..removeWhere((k, _) => counters.contains(k));
    if (!syncDeepEq(oldOthers, others)) {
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
    if (r.upsertOnly) break;
    if (!_validId(e.key) || scopeOf(e.value) != scope) continue;
    if (!a.containsKey(e.key) || scopeOf(a[e.key]) != scope) {
      ops.add(DeleteOp(path, e.key));
    }
  }
  for (final e in a.entries) {
    if (!_validId(e.key) || scopeOf(e.value) != scope) continue;
    if (b.containsKey(e.key) &&
        scopeOf(b[e.key]) == scope &&
        syncDeepEq(b[e.key], e.value)) {
      continue;
    }
    ops.add(UpsertOp(path, e.key, _docData(e.value)));
  }
}

void _diffSingle(SyncRoute r, String path, Object? before, Object? after,
    SyncScope scope, List<RemoteOp> ops) {
  if (!r.spaceSubKey && r.defaultScope != scope) return;
  if (scope == SyncScope.localOnly) return;
  var b = before;
  var a = after;
  if (r.spaceSubKey) {
    // Chỉ phần của không gian đang đồng bộ; phần khác giữ trên máy.
    a = a is Map ? a[scope.name] : null;
    b = b is Map ? b[scope.name] : null;
    if (a == null) return;
  }
  if (syncDeepEq(a, b)) return;
  ops.add(UpsertOp(path, _singleDocId, {'value': a}));
}

/// Hoàn tác khi máy đang gắn nhà trên server: trộn ba bản cho từng bản ghi
/// của các route có thể thuộc Gia đình.
///
/// [before]: bản chụp ngay trước thao tác; [after]: ngay sau thao tác;
/// [current]: bây giờ (có thể đã có thay đổi từ máy khác). Bản ghi nào
/// bây giờ vẫn y như [after] thì trả về như [before] (kể cả thêm lại bản đã
/// xoá, bỏ bản thao tác vừa thêm); bản ghi đã đổi từ đó giữ như [current].
/// Các khoá khác lấy theo [before], như hoàn tác thường.
Map<String, dynamic> mergeUndo({
  required Map<String, dynamic> before,
  required Map<String, dynamic> after,
  required Map<String, dynamic> current,
}) {
  final out = <String, dynamic>{...current};
  final syncedKeys = <String>{};
  for (final r in syncRoutes.values) {
    if (r.defaultScope == SyncScope.localOnly) continue;
    final k = r.jsonKey;
    syncedKeys.add(k);
    if (!current.containsKey(k)) continue;
    switch (r.shape) {
      case RouteShape.list:
        out[k] = _mergeUndoList(r, before[k], after[k], current[k]);
      case RouteShape.mapOfDocs:
        out[k] = _mergeUndoMap(before[k], after[k], current[k]);
      case RouteShape.singleDoc:
        out[k] = r.spaceSubKey
            ? _mergeUndoMap(before[k], after[k], current[k])
            : (syncDeepEq(current[k], after[k]) ? before[k] : current[k]);
    }
  }
  const protectedKeys = {
    'appSettings',
    'emergencyGrant',
    'vaultAuditLogs',
    'authAccount',
    'activeSpace',
    'isSeniorMode',
    'actingMemberId',
    'directMessages',
  };
  final otherKeys = <String>{...before.keys, ...after.keys};
  for (final k in otherKeys) {
    if (syncedKeys.contains(k) || protectedKeys.contains(k)) continue;
    final bVal = before[k];
    final aVal = after[k];
    final cVal = current[k];
    if (!syncDeepEq(bVal, aVal) && syncDeepEq(cVal, aVal)) {
      if (before.containsKey(k)) {
        out[k] = bVal;
      } else {
        out.remove(k);
      }
    }
  }
  return out;
}

Object? _mergeUndoList(SyncRoute r, Object? b, Object? a, Object? c) {
  if (c is! List) return c;
  final bi = _indexList(r, b);
  final ai = _indexList(r, a);
  final out = <dynamic>[];
  final seen = <String>{};
  for (final item in c) {
    final id = item is Map ? item[r.idField]?.toString() ?? '' : '';
    if (!_validId(id)) {
      out.add(item);
      continue;
    }
    seen.add(id);
    if (!ai.containsKey(id) || !syncDeepEq(ai[id], item)) {
      out.add(item); // thêm hoặc sửa sau thao tác: giữ
    } else if (bi.containsKey(id)) {
      out.add(bi[id]); // chưa ai đụng: về như trước
    } // không có trước thao tác: thao tác vừa thêm, bỏ
  }
  // Bản thao tác đã xoá (có trước, không có sau, giờ cũng không có):
  // thêm lại ở chỗ cũ.
  final bList = b is List ? b : const [];
  for (var i = 0; i < bList.length; i++) {
    final item = bList[i];
    final id = item is Map ? item[r.idField]?.toString() ?? '' : '';
    if (!_validId(id) || ai.containsKey(id) || seen.contains(id)) continue;
    out.insert(i < out.length ? i : out.length, item);
  }
  return out;
}

Object? _mergeUndoMap(Object? b, Object? a, Object? c) {
  if (c is! Map) return c;
  final bm = b is Map ? _asMap(b) : <String, dynamic>{};
  final am = a is Map ? _asMap(a) : <String, dynamic>{};
  final out = <String, dynamic>{};
  for (final e in _asMap(c).entries) {
    if (!am.containsKey(e.key) || !syncDeepEq(am[e.key], e.value)) {
      out[e.key] = e.value;
    } else if (bm.containsKey(e.key)) {
      out[e.key] = bm[e.key];
    }
  }
  for (final e in bm.entries) {
    if (!am.containsKey(e.key) && !c.containsKey(e.key)) out[e.key] = e.value;
  }
  return out;
}
