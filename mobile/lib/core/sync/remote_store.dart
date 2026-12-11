/// Giao diện kho dữ liệu từ xa cho đồng bộ. Không phụ thuộc Firebase.
sealed class RemoteOp {
  const RemoteOp(this.path, this.id);

  /// Đường dẫn bộ sưu tập, ví dụ `families/abc/pills`.
  final String path;

  /// Mã bản ghi trong bộ sưu tập.
  final String id;
}

/// Ghi đè (hoặc tạo) cả bản ghi. Với [merge] bật thì chỉ gộp các trường
/// cấp trên cùng vào bản ghi đang có (giữ nguyên các trường khác).
class UpsertOp extends RemoteOp {
  const UpsertOp(super.path, super.id, this.data, {this.merge = false});
  final Map<String, dynamic> data;
  final bool merge;
}

/// Xoá bản ghi.
class DeleteOp extends RemoteOp {
  const DeleteOp(super.path, super.id);
}

/// Cộng [delta] vào một trường số (thiếu thì coi là 0).
class IncrementOp extends RemoteOp {
  const IncrementOp(super.path, super.id, this.field, this.delta);
  final String field;
  final num delta;
}

/// Nem ra khi không gửi được vì mất mạng (ví dụ MemoryRemoteStore.offline).
class RemoteOfflineException implements Exception {
  const RemoteOfflineException();
  @override
  String toString() => 'RemoteOfflineException: không có kết nối'; // l10n-ignore: developer message
}

/// Nem ra khi server từ chối vì không đủ quyền (luật Firestore).
/// Gửi lại cũng không được, nên bộ đồng bộ không tự thử lại.
class RemotePermissionException implements Exception {
  const RemotePermissionException([this.message]);
  final String? message;
  @override
  String toString() =>
      'RemotePermissionException: không đủ quyền${message == null ? '' : ' ($message)'}'; // l10n-ignore: developer message
}

/// Một thay đổi nhận từ xa. [data] null nghĩa là bản ghi đã bị xoá.
class RemoteChange {
  const RemoteChange({
    required this.path,
    required this.id,
    required this.data,
    required this.fromThisDevice,
  });

  final String path;
  final String id;
  final Map<String, dynamic>? data;
  final bool fromThisDevice;
}

/// Bộ lọc truy vấn đơn giản cho một trường mảng trên collection.
class QueryFilter {
  const QueryFilter(this.field, {required Object this.arrayContains})
      : isEqualTo = null;

  /// Chỉ lấy bản ghi có [field] đúng bằng [isEqualTo].
  const QueryFilter.equals(this.field, Object this.isEqualTo)
      : arrayContains = null;

  final String field;
  final Object? arrayContains;
  final Object? isEqualTo;

  /// Bản ghi [doc] có khớp bộ lọc không (dùng cho kho nhớ và test).
  bool matches(Map<String, dynamic>? doc) {
    if (doc == null) return false;
    final value = doc[field];
    if (isEqualTo != null) return value == isEqualTo;
    return value is List && value.contains(arrayContains);
  }

  @override
  bool operator ==(Object other) =>
      other is QueryFilter &&
      other.field == field &&
      other.arrayContains == arrayContains &&
      other.isEqualTo == isEqualTo;

  @override
  int get hashCode => Object.hash(field, arrayContains, isEqualTo);
}

abstract class RemoteStore {
  /// Ghi gộp một lần (nguyên tử). Mỗi bản ghi được thêm `_by` và `_at`.
  Future<void> apply(List<RemoteOp> ops, {required String deviceId});

  /// Mỗi sự kiện là danh sách thay đổi của bộ sưu tập từ một lần apply.
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  });

  /// Đọc cả bộ sưu tập. [serverOnly]: chỉ nhận dữ liệu từ server (không
  /// lấy bộ nhớ đệm trên máy); không tới được server thì nem
  /// [RemoteOfflineException].
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String collectionPath, {
    bool serverOnly = false,
    QueryFilter? filter,
  });

  /// Đọc một bản ghi. Không có thì null. Dùng cho nơi không được liệt kê cả
  /// bộ sưu tập (ví dụ `invites`).
  Future<Map<String, dynamic>?> getDoc(String collectionPath, String id);
}

/// Giao diện tuỳ chọn cho kho từ xa hỗ trợ tạo duy nhất một bản ghi trực tuyến
/// nghiêm ngặt qua transaction (không bao giờ xếp vào hàng đợi offline cục bộ).
abstract interface class StrictOnlineRemoteStore {
  Future<void> applySingleCreateStrictOnline({
    required String collectionPath,
    required String docId,
    required Map<String, dynamic> data,
    required String deviceId,
  });
}

/// Kết quả một lần ghi có theo dõi ([TrackedRemoteStore.applyTracked]).
class TrackedWrite {
  const TrackedWrite({required this.confirmed, required this.serverAck});

  /// true: server đã nhận lô trong thời gian chờ.
  /// false: lô đang nằm trong hàng đợi trên máy (mất mạng hoặc mạng chậm),
  /// sẽ tự gửi khi có mạng.
  final bool confirmed;

  /// Xong khi server nhận lô; báo lỗi (đã đổi sang lỗi chung của
  /// [RemoteStore]) khi server từ chối. Khi [confirmed] là true thì đã xong.
  final Future<void> serverAck;
}

/// Giao diện tuỳ chọn: ghi một lô và cho biết server đã nhận thật hay lô còn
/// nằm chờ trên máy. Dùng cho việc mà người dùng cần biết chắc đã gửi tới
/// nơi, ví dụ báo khẩn SOS. [RemoteStore.apply] coi lô quá hạn chờ là đã gửi
/// nên không dùng được cho việc này.
abstract interface class TrackedRemoteStore {
  /// Lỗi trong [timeout] (ví dụ bị từ chối quyền) thì ném lỗi chung của
  /// [RemoteStore]. Quá [timeout] thì trả [TrackedWrite.confirmed] false.
  Future<TrackedWrite> applyTracked(
    List<RemoteOp> ops, {
    required String deviceId,
    required Duration timeout,
  });
}

/// Giao diện tuỳ chọn cho kho từ xa hỗ trợ đọc trực tiếp một bản ghi từ
/// server (không đọc bộ nhớ đệm cục bộ); mất mạng thì ném
/// [RemoteOfflineException].
abstract interface class ServerReadableRemoteStore {
  Future<Map<String, dynamic>?> getDocServerOnly(String path, String id);
}

/// Tên collection sổ xoá trong mỗi nhà/họ: `{root}/{id}/syncDeletes`.
///
/// Mỗi lần xoá một bản ghi đồng bộ, máy xoá ghi thêm một dòng
/// `{coll}~{docId}` (trường `coll`, `docId`, `_by`, `_at`). Máy khác chỉ tải
/// phần đã đổi nên không thấy bản ghi biến mất; sổ này báo cho họ.
const syncDeletesCollection = 'syncDeletes';

/// Mã dòng sổ xoá của bản ghi [docId] trong collection [coll].
String syncDeleteLogId(String coll, String docId) => '$coll~$docId';

/// Giao diện tuỳ chọn: chỉ đọc hoặc nghe các bản ghi đã đổi từ mốc [since]
/// (theo trường `_at` do server gắn, dạng ISO-8601 UTC như [RemoteStore]
/// trả về). [since] null thì như đọc/nghe cả collection.
///
/// Mỗi bản ghi trả về tính một lượt đọc, nên tải phần đổi rẻ hơn nhiều so
/// với tải hết. Chỉ lấy bản ghi có `_at` lớn hơn hẳn mốc: mốc là `_at` lớn
/// nhất đã thấy (có thể bị làm tròn xuống), mà mọi lần ghi sau lần đọc đó
/// đều có `_at` lớn hơn, nên không bỏ sót.
abstract interface class DeltaRemoteStore {
  /// Luôn đọc từ server; không tới được server thì nem
  /// [RemoteOfflineException].
  Future<Map<String, Map<String, dynamic>>> fetchChangedSince(
    String collectionPath, {
    required String? since,
    QueryFilter? filter,
  });

  Stream<List<RemoteChange>> watchChangedSince(
    String collectionPath, {
    required String? since,
    QueryFilter? filter,
  });

  /// `_at` lớn nhất trong collection (một lượt đọc), null nếu trống. Đọc
  /// từ server.
  Future<String?> latestChangeAt(String collectionPath);
}
