/// Trộn một bản ghi khi máy này và máy khác cùng sửa (Gói 7).
///
/// Máy giữ "bản server lần trước" (shadow). Ô nào trên máy khác shadow là ô
/// máy này đã sửa mà chưa gửi. Khi nhận bản mới từ server:
/// - lấy bản server làm gốc;
/// - đặt lại các ô máy này đã sửa lên trên;
/// - ô bị sửa ở cả hai nơi với giá trị khác nhau: bản sửa sau thắng. Máy này
///   không biết giờ sửa thì coi máy này là sau (nó chưa kịp gửi).
///
/// Ô là một khoá cấp trên cùng của bản ghi; ô danh sách coi như một ô, không
/// trộn từng phần tử bên trong.
library;

/// Sao chép sâu Map/List (Map nào cũng thành `Map<String, dynamic>`).
dynamic syncDeepCopy(dynamic v) {
  if (v is Map) {
    return <String, dynamic>{
      for (final e in v.entries) e.key.toString(): syncDeepCopy(e.value),
    };
  }
  if (v is List) return [for (final x in v) syncDeepCopy(x)];
  return v;
}

/// So sánh sâu Map/List/giá trị.
bool syncDeepEq(dynamic a, dynamic b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (!b.containsKey(e.key) || !syncDeepEq(e.value, b[e.key])) {
        return false;
      }
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!syncDeepEq(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

/// Bản server [remoteAt] (chuỗi ISO, trường `_at`) có được ghi sau lần sửa
/// trên máy này [localEditAt] không. Thiếu một trong hai thì false: máy này
/// được coi là sửa sau.
bool syncRemoteIsNewer(Object? remoteAt, DateTime? localEditAt) {
  if (localEditAt == null || remoteAt is! String) return false;
  final at = DateTime.tryParse(remoteAt);
  if (at == null) return false;
  return at.isAfter(localEditAt);
}

/// Kết quả trộn một bản ghi.
class SyncFieldMerge {
  const SyncFieldMerge(
    this.value, {
    required this.localLost,
    required this.localKept,
  });

  /// Bản ghi sau khi trộn.
  final Object? value;

  /// Có ô máy này sửa bị bản máy khác thay (máy khác sửa sau).
  final bool localLost;

  /// Có ô máy này sửa được giữ (bản trộn khác bản server, cần gửi lên).
  final bool localKept;
}

/// Trộn [local] (trên máy), [shadow] (bản server lần trước) và [remote] (bản
/// server mới). [remoteNewer]: bản server mới được ghi sau lần sửa trên máy.
/// Các ô trong [skipFields] luôn lấy theo server (ví dụ ô đếm, tính riêng).
SyncFieldMerge syncMergeEdited({
  required Object? local,
  required Object? shadow,
  required Object? remote,
  required bool remoteNewer,
  Set<String> skipFields = const {},
}) {
  if (syncDeepEq(local, shadow)) {
    return SyncFieldMerge(syncDeepCopy(remote),
        localLost: false, localKept: false);
  }
  if (local is Map && shadow is Map && remote is Map) {
    final out = syncDeepCopy(remote) as Map<String, dynamic>;
    var lost = false;
    var kept = false;
    final keys = <String>{
      for (final k in local.keys) k.toString(),
      for (final k in shadow.keys) k.toString(),
    }..removeAll(skipFields);
    for (final k in keys) {
      final hasL = local.containsKey(k);
      final hasS = shadow.containsKey(k);
      final lv = local[k];
      final sv = shadow[k];
      final localChanged = hasL != hasS || !syncDeepEq(lv, sv);
      if (!localChanged) continue;
      final hasR = remote.containsKey(k);
      final rv = remote[k];
      if (hasR == hasL && syncDeepEq(rv, lv)) continue; // hai bên đã giống
      final remoteChanged = hasR != hasS || !syncDeepEq(rv, sv);
      if (remoteChanged && remoteNewer) {
        lost = true;
        continue;
      }
      if (hasL) {
        out[k] = syncDeepCopy(lv);
      } else {
        out.remove(k);
      }
      kept = true;
    }
    return SyncFieldMerge(out, localLost: lost, localKept: kept);
  }
  // Giá trị không phải bản ghi: cả giá trị là một ô.
  if (syncDeepEq(remote, local)) {
    return SyncFieldMerge(syncDeepCopy(remote),
        localLost: false, localKept: false);
  }
  final remoteChanged = !syncDeepEq(remote, shadow);
  if (remoteChanged && remoteNewer) {
    return SyncFieldMerge(syncDeepCopy(remote),
        localLost: true, localKept: false);
  }
  return SyncFieldMerge(syncDeepCopy(local), localLost: false, localKept: true);
}

/// Loại báo cho người dùng sau khi trộn.
enum SyncConflictKind {
  /// Máy khác sửa sau, một số chỗ máy này sửa đã đổi theo bản mới.
  editedElsewhere,

  /// Máy khác xoá mục máy này đang sửa dở. Mục được giữ trên máy, chưa gửi,
  /// chờ người dùng chọn giữ lại hay xoá theo.
  deletedElsewhere,

  /// Máy này đã xoá mục, rồi một lần sửa từ máy khác tới server sau nên mục
  /// có lại cho cả nhà. Hỏi người dùng xoá lần nữa hay giữ lại.
  returnedAfterDelete,
}

/// Một báo về mục bị sửa hay xoá ở máy khác.
class SyncConflict {
  const SyncConflict({
    required this.kind,
    required this.routeKey,
    required this.id,
    required this.label,
  });

  final SyncConflictKind kind;

  /// Khoá dữ liệu của route (ví dụ `expenses`).
  final String routeKey;

  /// Mã bản ghi.
  final String id;

  /// Tên dễ đọc của mục (có thể rỗng).
  final String label;

  @override
  bool operator ==(Object other) =>
      other is SyncConflict &&
      other.kind == kind &&
      other.routeKey == routeKey &&
      other.id == id;

  @override
  int get hashCode => Object.hash(kind, routeKey, id);
}

/// Các trường thường chứa tên của một mục, theo thứ tự ưu tiên.
const _labelFields = [
  'title',
  'name',
  'fullName',
  'label',
  'content',
  'text',
  'note',
];

/// Tên dễ đọc của một mục để báo cho người dùng (rỗng nếu không đoán được).
String syncItemLabel(Object? item) {
  if (item is! Map) return '';
  for (final f in _labelFields) {
    final v = item[f];
    if (v is String && v.trim().isNotEmpty) {
      final t = v.trim();
      return t.length > 40 ? '${t.substring(0, 40)}…' : t;
    }
  }
  return '';
}
