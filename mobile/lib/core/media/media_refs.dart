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

String _normalizeStoragePath(String value) {
  var current = value.trim();
  while (true) {
    final afterSlashes = _stripLeadingSlashes(current);
    if (afterSlashes.length != current.length) {
      current = afterSlashes.trimLeft();
      continue;
    }
    if (current.startsWith(storageRefPrefix)) {
      current = current.substring(storageRefPrefix.length).trimLeft();
      continue;
    }
    return current;
  }
}

String _normalizeLocalCacheId(String value) {
  var current = value.trim();
  while (current.startsWith(localCacheRefPrefix)) {
    current = current.substring(localCacheRefPrefix.length).trimLeft();
  }
  return current;
}

/// Kiểm tra chuỗi có phải tham chiếu Cloud Storage dạng `storage:<path>` không.
bool isStorageRef(String? raw) {
  if (raw == null || !raw.startsWith(storageRefPrefix)) return false;
  return _normalizeStoragePath(raw.substring(storageRefPrefix.length))
      .isNotEmpty;
}

/// Đóng gói đường dẫn Cloud Storage thành chuỗi lưu trong Firestore (`storage:<path>`).
String toStorageRef(String storagePath) {
  final clean = _normalizeStoragePath(storagePath);
  if (clean.isEmpty) {
    throw ArgumentError.value(
      storagePath,
      'storagePath',
      'Đường dẫn Storage không được rỗng', // l10n-ignore: developer message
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
      'Không phải tham chiếu Storage hợp lệ', // l10n-ignore: developer message
    );
  }
  return _normalizeStoragePath(ref.substring(storageRefPrefix.length));
}

/// Kiểm tra chuỗi có phải tham chiếu ảnh chờ tải lên trong cache máy (`local_media:<mediaId>`) không.
bool isLocalCacheRef(String? raw) {
  if (raw == null || !raw.startsWith(localCacheRefPrefix)) return false;
  return _normalizeLocalCacheId(raw.substring(localCacheRefPrefix.length))
      .isNotEmpty;
}

/// Tạo tham chiếu ảnh lưu tạm trong bộ nhớ đệm của máy (`local_media:<mediaId>`).
String toLocalCacheRef(String mediaId) {
  final clean = _normalizeLocalCacheId(mediaId);
  if (clean.isEmpty) {
    throw ArgumentError.value(
      mediaId,
      'mediaId',
      'Mã media không được rỗng', // l10n-ignore: developer message
    );
  }
  return '$localCacheRefPrefix$clean';
}

/// Tách `mediaId` từ tham chiếu dạng `local_media:<mediaId>`.
String extractLocalCacheId(String ref) {
  if (!isLocalCacheRef(ref)) {
    throw ArgumentError.value(
      ref,
      'ref',
      'Không phải tham chiếu local_media hợp lệ', // l10n-ignore: developer message
    );
  }
  return _normalizeLocalCacheId(ref.substring(localCacheRefPrefix.length));
}
