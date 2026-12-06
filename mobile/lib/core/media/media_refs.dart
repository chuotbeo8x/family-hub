/// Chuẩn hoá tham chiếu ảnh giữa Cloud Storage (`storage:<path>`) và bộ nhớ đệm
/// cục bộ (`local_media:<mediaId>`).
///
/// Đường dẫn chuẩn trên Cloud Storage:
/// - Gia đình: `families/{fid}/media/{avatars|heritage|appliances|medical|education}/{recordId}/{fileId}.jpg`
/// - Dòng họ: `clans/{cid}/media/{genealogy|scholarship|heritage|fund}/{recordId}/{fileId}.jpg`
library;

const String storageRefPrefix = 'storage:';
const String localCacheRefPrefix = 'local_media:';

String _stripLeadingSlashes(String value) {
  var start = 0;
  while (start < value.length && value.codeUnitAt(start) == 0x2F) {
    start++;
  }
  return start == 0 ? value : value.substring(start);
}

/// Kiểm tra chuỗi có phải tham chiếu Cloud Storage dạng `storage:<path>` không.
bool isStorageRef(String? raw) {
  if (raw == null || !raw.startsWith(storageRefPrefix)) return false;
  return _stripLeadingSlashes(raw.substring(storageRefPrefix.length).trim())
      .isNotEmpty;
}

/// Đóng gói đường dẫn Cloud Storage thành chuỗi lưu trong Firestore (`storage:<path>`).
String toStorageRef(String storagePath) {
  final trimmed = storagePath.trim();
  final rawPath = trimmed.startsWith(storageRefPrefix)
      ? trimmed.substring(storageRefPrefix.length).trim()
      : trimmed;
  final clean = _stripLeadingSlashes(rawPath);
  if (clean.isEmpty) {
    throw ArgumentError.value(
      storagePath,
      'storagePath',
      'Đường dẫn Storage không được rỗng',
    );
  }
  return '$storageRefPrefix$clean';
}

/// Tách đường dẫn Cloud Storage từ tham chiếu dạng `storage:<path>`.
String extractStoragePath(String ref) {
  if (!isStorageRef(ref)) {
    throw ArgumentError.value(
      ref,
      'ref',
      'Không phải tham chiếu Storage hợp lệ',
    );
  }
  return _stripLeadingSlashes(ref.substring(storageRefPrefix.length).trim());
}

/// Kiểm tra chuỗi có phải tham chiếu ảnh chờ tải lên trong cache máy (`local_media:<mediaId>`) không.
bool isLocalCacheRef(String? raw) {
  if (raw == null || !raw.startsWith(localCacheRefPrefix)) return false;
  return raw.substring(localCacheRefPrefix.length).trim().isNotEmpty;
}

/// Tạo tham chiếu ảnh lưu tạm trong bộ nhớ đệm của máy (`local_media:<mediaId>`).
String toLocalCacheRef(String mediaId) {
  final trimmed = mediaId.trim();
  final rawId = trimmed.startsWith(localCacheRefPrefix)
      ? trimmed.substring(localCacheRefPrefix.length).trim()
      : trimmed;
  if (rawId.isEmpty) {
    throw ArgumentError.value(
      mediaId,
      'mediaId',
      'Mã media không được rỗng',
    );
  }
  return '$localCacheRefPrefix$rawId';
}

/// Tách `mediaId` từ tham chiếu dạng `local_media:<mediaId>`.
String extractLocalCacheId(String ref) {
  if (!isLocalCacheRef(ref)) {
    throw ArgumentError.value(
      ref,
      'ref',
      'Không phải tham chiếu local_media hợp lệ',
    );
  }
  return ref.substring(localCacheRefPrefix.length).trim();
}
