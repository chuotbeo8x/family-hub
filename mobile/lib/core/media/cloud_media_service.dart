/// Dịch vụ chuẩn bị, tải lên có hàng đợi và giải mã ảnh dùng chung Mobile/Web.
///
/// Tuyệt đối không nhập `dart:io`.
library;

import 'dart:collection';
import 'dart:math';
import 'dart:typed_data';

import 'media_compress_service.dart';
import 'media_local_cache.dart';
import 'media_refs.dart';
import 'media_upload_queue.dart';
import 'storage_backend.dart';

const String _idAlphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';

/// Điều phối nén ảnh, lưu bộ nhớ đệm, xếp hàng tải lên khi mất mạng và đọc ảnh từ Cloud Storage.
class CloudMediaService {
  static const int defaultMaxUnauthorizedAttempts = 5;
  static const int defaultMaxUploadAttempts = 12;
  static const Duration defaultMaxTaskAge = Duration(days: 30);

  CloudMediaService({
    required StorageBackend storage,
    required MediaLocalCache cache,
    required MediaUploadQueue queue,
    MediaCompressService? compress,
    DateTime Function()? now,
    Random? random,
    this.maxMemoryEntries = 64,
    this.maxMemoryBytes = 32 * 1024 * 1024,
    this.maxUnauthorizedAttempts = defaultMaxUnauthorizedAttempts,
    this.maxUploadAttempts = defaultMaxUploadAttempts,
    this.maxTaskAge = defaultMaxTaskAge,
  })  : _storage = storage,
        _cache = cache,
        _queue = queue,
        _compress = compress ?? const MediaCompressService(),
        _now = now ?? DateTime.now,
        _random = random ?? Random.secure();

  final StorageBackend _storage;
  final MediaLocalCache _cache;
  final MediaUploadQueue _queue;
  final MediaCompressService _compress;
  final DateTime Function() _now;
  final Random _random;
  final int maxMemoryEntries;
  final int maxMemoryBytes;
  final int maxUnauthorizedAttempts;
  final int maxUploadAttempts;
  final Duration maxTaskAge;

  final LinkedHashMap<String, Uint8List> _memoryCache =
      LinkedHashMap<String, Uint8List>();
  int _memoryBytes = 0;
  int _seq = 0;
  int _epoch = 0;

  Future<int>? _inFlightFlush;
  final Set<String> _uploadingMediaIds = <String>{};
  final Map<String, Future<Uint8List?>> _inFlightDownloads =
      <String, Future<Uint8List?>>{};

  StorageBackend get storage => _storage;
  MediaLocalCache get cache => _cache;
  MediaUploadQueue get queue => _queue;

  static String _rootForScope(String spaceScope) {
    switch (spaceScope) {
      case 'family':
        return 'families';
      case 'clan':
        return 'clans';
      default:
        throw ArgumentError.value(
          spaceScope,
          'spaceScope',
          'spaceScope phải là family hoặc clan', // l10n-ignore: developer message
        );
    }
  }

  static String _validateSegment(String raw, String name) {
    final clean = raw.trim();
    if (clean.isEmpty ||
        clean == '.' ||
        clean == '..' ||
        clean.contains('/') ||
        clean.contains('\\')) {
      throw ArgumentError.value(raw, name, '$name không hợp lệ'); // l10n-ignore: developer message
    }
    return clean;
  }

  String _nextMediaId() {
    _seq++;
    final suffix = String.fromCharCodes([
      for (var i = 0; i < 6; i++)
        _idAlphabet.codeUnitAt(_random.nextInt(_idAlphabet.length)),
    ]);
    return 'm_${_now().microsecondsSinceEpoch}_${_seq}_$suffix';
  }

  String _buildTargetPath({
    required String spaceScope,
    required String spaceId,
    required String category,
    required String recordId,
    required String fileId,
  }) {
    final root = _rootForScope(spaceScope);
    final cleanSpaceId = _validateSegment(spaceId, 'spaceId');
    final cleanCategory = _validateSegment(category, 'category');
    final cleanRecordId = _validateSegment(recordId, 'recordId');
    final cleanFileId = _validateSegment(fileId, 'fileId');
    return '$root/$cleanSpaceId/media/$cleanCategory/$cleanRecordId/$cleanFileId.jpg';
  }

  String? _cacheKeyForRef(String? ref) {
    if (ref == null) return null;
    final trimmed = ref.trim();
    if (trimmed.isEmpty) return null;
    if (isStorageRef(trimmed)) return extractStoragePath(trimmed);
    if (isLocalCacheRef(trimmed)) return extractLocalCacheId(trimmed);
    return null;
  }

  Uint8List? _getMemory(String key) {
    final existing = _memoryCache.remove(key);
    if (existing == null) return null;
    _memoryCache[key] = existing;
    return existing;
  }

  void _putMemory(String key, Uint8List bytes) {
    if (maxMemoryEntries <= 0 || maxMemoryBytes <= 0) return;
    final copy = Uint8List.fromList(bytes);
    final prev = _memoryCache.remove(key);
    if (prev != null) {
      _memoryBytes -= prev.length;
    }
    _memoryCache[key] = copy;
    _memoryBytes += copy.length;
    while (_memoryCache.length > 1 &&
        (_memoryCache.length > maxMemoryEntries ||
            _memoryBytes > maxMemoryBytes)) {
      final oldestKey = _memoryCache.keys.first;
      if (oldestKey == key) break;
      final removed = _memoryCache.remove(oldestKey);
      if (removed != null) {
        _memoryBytes -= removed.length;
      }
    }
  }

  void _removeMemoryByPrefix(String prefix) {
    if (prefix.isEmpty) {
      _memoryCache.clear();
      _memoryBytes = 0;
      return;
    }
    final keys = [
      for (final key in _memoryCache.keys)
        if (key.startsWith(prefix)) key,
    ];
    for (final key in keys) {
      final removed = _memoryCache.remove(key);
      if (removed != null) {
        _memoryBytes -= removed.length;
      }
    }
  }

  /// Đọc đồng bộ từ cache RAM (nếu đã nạp trước đó) để `HubRemoteImage` không bị nháy màn hình.
  Uint8List? peekMemoryCache(String? ref) {
    final key = _cacheKeyForRef(ref);
    if (key == null) return null;
    return _getMemory(key);
  }

  /// Nén ảnh và đưa vào đường dẫn chuẩn:
  /// - Khi đã gắn [spaceId] và không ở [isExploreMode]: ấn định `'storage:<targetPath>'`,
  ///   lưu bản nén vào [MediaLocalCache], xếp hàng [MediaUploadQueue], thử tải lên ngay
  ///   và **luôn trả về `'storage:<targetPath>'`** kể cả khi mất mạng.
  /// - Khi chưa gắn cloud hoặc đang [isExploreMode]: lưu cache theo `mediaId`, trả `'local_media:<mediaId>'`,
  ///   và khi [isExploreMode] tuyệt đối không xếp hàng hay tải lên [StorageBackend].
  Future<String> stageImage({
    required Uint8List rawBytes,
    required String spaceScope,
    String? spaceId,
    required String category,
    required String recordId,
    required String fieldName,
    int maxLongEdge = MediaCompressService.defaultMaxLongEdge,
    bool isExploreMode = false,
  }) async {
    final opEpoch = _epoch;
    _rootForScope(spaceScope);
    final cleanCategory = _validateSegment(category, 'category');
    final cleanRecordId = _validateSegment(recordId, 'recordId');
    final cleanField = fieldName.trim();
    if (cleanField.isEmpty) {
      throw ArgumentError.value(fieldName, 'fieldName', 'fieldName không được rỗng'); // l10n-ignore: developer message
    }
    final cleanSpaceId = spaceId?.trim();
    if (cleanSpaceId != null && cleanSpaceId.isNotEmpty) {
      _validateSegment(cleanSpaceId, 'spaceId');
    }

    final compressed = await _compress.compress(
      rawBytes,
      maxLongEdge: maxLongEdge,
    );
    final bytes = compressed.bytes;
    final mediaId = _nextMediaId();

    if (isExploreMode || cleanSpaceId == null || cleanSpaceId.isEmpty) {
      if (opEpoch != _epoch) return toLocalCacheRef(mediaId);
      await _cache.writeBytes(mediaId, bytes);
      if (opEpoch != _epoch) {
        await _cache.deleteBytes(mediaId);
        return toLocalCacheRef(mediaId);
      }
      _putMemory(mediaId, bytes);
      return toLocalCacheRef(mediaId);
    }

    final targetPath = _buildTargetPath(
      spaceScope: spaceScope,
      spaceId: cleanSpaceId,
      category: cleanCategory,
      recordId: cleanRecordId,
      fileId: mediaId,
    );
    final storageRef = toStorageRef(targetPath);
    if (opEpoch != _epoch) return storageRef;

    await _cache.writeBytes(targetPath, bytes);
    if (opEpoch != _epoch) {
      await _cache.deleteBytes(targetPath);
      return storageRef;
    }
    _putMemory(targetPath, bytes);

    final task = MediaUploadTask(
      mediaId: mediaId,
      spaceScope: spaceScope,
      spaceId: cleanSpaceId,
      storagePath: targetPath,
      recordCollection: cleanCategory,
      recordId: cleanRecordId,
      fieldName: cleanField,
      createdAtIso: _now().toUtc().toIso8601String(),
    );
    await _queue.enqueue(task);
    if (opEpoch != _epoch) {
      await _queue.markCompleted(task.mediaId);
      await _cache.deleteBytes(targetPath);
      return storageRef;
    }
    await _uploadSingleTask(task, preloadedBytes: bytes);
    return storageRef;
  }

  /// Chuyển hoặc sao chép một tham chiếu ảnh hiện có sang không gian/mục/bản ghi đích.
  Future<String> copyOrReuploadRef(
    String currentRef, {
    required String targetSpaceScope,
    required String targetSpaceId,
    required String targetCategory,
    required String targetRecordId,
    String fieldName = 'photo',
    bool isExploreMode = false,
  }) async {
    final opEpoch = _epoch;
    final trimmed = currentRef.trim();
    if (trimmed.isEmpty) return currentRef;
    _rootForScope(targetSpaceScope);
    final cleanCategory = _validateSegment(targetCategory, 'targetCategory');
    final cleanRecordId = _validateSegment(targetRecordId, 'targetRecordId');
    final cleanField = fieldName.trim().isEmpty ? 'photo' : fieldName.trim();
    final cleanTargetSpaceId = targetSpaceId.trim();

    if (isExploreMode || cleanTargetSpaceId.isEmpty) {
      if (isLocalCacheRef(trimmed)) return trimmed;
      if (isStorageRef(trimmed)) {
        final existingBytes = await resolveBytes(trimmed);
        if (opEpoch != _epoch) return currentRef;
        if (existingBytes != null && existingBytes.isNotEmpty) {
          final mediaId = _nextMediaId();
          await _cache.writeBytes(mediaId, existingBytes);
          if (opEpoch != _epoch) {
            await _cache.deleteBytes(mediaId);
            return currentRef;
          }
          _putMemory(mediaId, existingBytes);
          return toLocalCacheRef(mediaId);
        }
      }
      return currentRef;
    }

    _validateSegment(cleanTargetSpaceId, 'targetSpaceId');
    final newFileId = _nextMediaId();
    final targetPath = _buildTargetPath(
      spaceScope: targetSpaceScope,
      spaceId: cleanTargetSpaceId,
      category: cleanCategory,
      recordId: cleanRecordId,
      fileId: newFileId,
    );
    final targetRef = toStorageRef(targetPath);

    Future<String> enqueueReupload(Uint8List bytes) async {
      if (opEpoch != _epoch) return currentRef;
      await _cache.writeBytes(targetPath, bytes);
      if (opEpoch != _epoch) {
        await _cache.deleteBytes(targetPath);
        return currentRef;
      }
      _putMemory(targetPath, bytes);
      final task = MediaUploadTask(
        mediaId: newFileId,
        spaceScope: targetSpaceScope,
        spaceId: cleanTargetSpaceId,
        storagePath: targetPath,
        recordCollection: cleanCategory,
        recordId: cleanRecordId,
        fieldName: cleanField,
        createdAtIso: _now().toUtc().toIso8601String(),
      );
      await _queue.enqueue(task);
      if (opEpoch != _epoch) {
        await _queue.markCompleted(task.mediaId);
        await _cache.deleteBytes(targetPath);
        return currentRef;
      }
      await _uploadSingleTask(task, preloadedBytes: bytes);
      return targetRef;
    }

    if (isLocalCacheRef(trimmed)) {
      final mediaId = extractLocalCacheId(trimmed);
      final bytes = _getMemory(mediaId) ?? await _cache.readBytes(mediaId);
      if (opEpoch != _epoch || bytes == null || bytes.isEmpty) {
        return currentRef;
      }
      return enqueueReupload(bytes);
    }

    if (isStorageRef(trimmed)) {
      final sourcePath = extractStoragePath(trimmed);
      final cachedBytes =
          _getMemory(sourcePath) ?? await _cache.readBytes(sourcePath);
      if (opEpoch != _epoch) return currentRef;
      try {
        await _storage.copy(sourcePath, targetPath);
        if (opEpoch == _epoch &&
            cachedBytes != null &&
            cachedBytes.isNotEmpty) {
          await _cache.writeBytes(targetPath, cachedBytes);
          if (opEpoch != _epoch) {
            await _cache.deleteBytes(targetPath);
          } else {
            _putMemory(targetPath, cachedBytes);
          }
        }
        return opEpoch == _epoch ? targetRef : currentRef;
      } on StorageBackendException {
        if (opEpoch != _epoch) return currentRef;
        final fallbackBytes = (cachedBytes != null && cachedBytes.isNotEmpty)
            ? cachedBytes
            : await resolveBytes(trimmed);
        if (opEpoch != _epoch) return currentRef;
        if (fallbackBytes != null && fallbackBytes.isNotEmpty) {
          return enqueueReupload(fallbackBytes);
        }
        return currentRef;
      } catch (_) {
        return currentRef;
      }
    }

    return currentRef;
  }

  /// Đẩy toàn bộ hàng đợi ảnh đang chờ lên [StorageBackend].
  ///
  /// Chống chạy chồng nhiều [flushQueue] đồng thời; nếu gặp lỗi `unauthorized`
  /// (ví dụ `clanPersons/{recordId}` chưa đồng bộ xong), tăng `attemptCount` và
  /// giữ lại mục đó trong hàng đợi để thử lại ở lượt sau trong giới hạn cho phép.
  Future<int> flushQueue({
    void Function(MediaUploadTask task, String storageRef)? onItemUploaded,
  }) {
    final existing = _inFlightFlush;
    if (existing != null) return existing;
    final future = _runFlushQueue(onItemUploaded: onItemUploaded);
    _inFlightFlush = future;
    return future.whenComplete(() {
      if (identical(_inFlightFlush, future)) {
        _inFlightFlush = null;
      }
    });
  }

  Future<int> _runFlushQueue({
    void Function(MediaUploadTask task, String storageRef)? onItemUploaded,
  }) async {
    final flushEpoch = _epoch;
    final nowUtc = _now().toUtc();
    final tasks = await _queue.pending();
    if (tasks.isEmpty || flushEpoch != _epoch) return 0;
    var uploaded = 0;
    for (final task in tasks) {
      if (flushEpoch != _epoch) break;
      final createdAt = DateTime.tryParse(task.createdAtIso)?.toUtc();
      final isExpired =
          createdAt != null && nowUtc.difference(createdAt) > maxTaskAge;
      if (isExpired || task.attemptCount >= maxUploadAttempts) {
        await _queue.markCompleted(task.mediaId);
        continue;
      }
      if (_uploadingMediaIds.contains(task.mediaId)) continue;
      final ok = await _uploadSingleTask(
        task,
        onItemUploaded: onItemUploaded,
      );
      if (ok) uploaded++;
    }
    return uploaded;
  }

  Future<bool> _uploadSingleTask(
    MediaUploadTask task, {
    Uint8List? preloadedBytes,
    void Function(MediaUploadTask task, String storageRef)? onItemUploaded,
  }) async {
    if (!_uploadingMediaIds.add(task.mediaId)) return false;
    final opEpoch = _epoch;
    try {
      final bytes = preloadedBytes ??
          _getMemory(task.storagePath) ??
          await _cache.readBytes(task.storagePath) ??
          _getMemory(task.mediaId) ??
          await _cache.readBytes(task.mediaId);
      if (opEpoch != _epoch) {
        return false;
      }
      if (bytes == null || bytes.isEmpty) {
        await _queue.markCompleted(task.mediaId);
        return false;
      }

      await _storage.putBytes(
        task.storagePath,
        bytes,
        contentType: 'image/jpeg',
      );
      if (opEpoch != _epoch) {
        await _queue.markCompleted(task.mediaId);
        return true;
      }
      final diskBytes = await _cache.readBytes(task.storagePath);
      if (opEpoch != _epoch) {
        await _queue.markCompleted(task.mediaId);
        return true;
      }
      if (diskBytes == null) {
        await _cache.writeBytes(task.storagePath, bytes);
        if (opEpoch != _epoch) {
          await _cache.deleteBytes(task.storagePath);
          await _queue.markCompleted(task.mediaId);
          return true;
        }
      }
      _putMemory(task.storagePath, bytes);
      await _queue.markCompleted(task.mediaId);
      onItemUploaded?.call(task, toStorageRef(task.storagePath));
      return true;
    } on StorageUnauthorizedException {
      if (opEpoch != _epoch) return false;
      final updated = await _queue.incrementAttempt(task.mediaId);
      if (opEpoch == _epoch &&
          updated != null &&
          updated.attemptCount >= maxUnauthorizedAttempts) {
        await _queue.markCompleted(task.mediaId);
      }
      return false;
    } on StorageNetworkException {
      return false;
    } on StorageBackendException {
      if (opEpoch != _epoch) return false;
      final updated = await _queue.incrementAttempt(task.mediaId);
      if (opEpoch == _epoch &&
          updated != null &&
          updated.attemptCount >= maxUploadAttempts) {
        await _queue.markCompleted(task.mediaId);
      }
      return false;
    } catch (_) {
      if (opEpoch != _epoch) return false;
      final updated = await _queue.incrementAttempt(task.mediaId);
      if (opEpoch == _epoch &&
          updated != null &&
          updated.attemptCount >= maxUploadAttempts) {
        await _queue.markCompleted(task.mediaId);
      }
      return false;
    } finally {
      _uploadingMediaIds.remove(task.mediaId);
    }
  }

  /// Giải mã byte ảnh từ tham chiếu `storage:...` hoặc `local_media:...`.
  ///
  /// Đọc từ bộ nhớ đệm trên máy trước (kể cả ảnh vừa chụp lúc mất mạng),
  /// nếu chưa có mới tải từ [StorageBackend] rồi lưu cache. Trả `null` an toàn
  /// khi null/rỗng/lỗi mạng/not-found.
  Future<Uint8List?> resolveBytes(String? ref) async {
    if (ref == null) return null;
    final trimmed = ref.trim();
    if (trimmed.isEmpty) return null;

    if (isLocalCacheRef(trimmed)) {
      final mediaId = extractLocalCacheId(trimmed);
      final inMemory = _getMemory(mediaId);
      if (inMemory != null) return inMemory;
      try {
        final cached = await _cache.readBytes(mediaId);
        if (cached != null && cached.isNotEmpty) {
          _putMemory(mediaId, cached);
          return cached;
        }
      } catch (_) {}
      return null;
    }

    if (!isStorageRef(trimmed)) {
      return null;
    }

    final storagePath = extractStoragePath(trimmed);
    final inMemory = _getMemory(storagePath);
    if (inMemory != null) return inMemory;

    final readEpoch = _epoch;
    try {
      final cached = await _cache.readBytes(storagePath);
      if (cached != null && cached.isNotEmpty) {
        if (readEpoch != _epoch) return null;
        _putMemory(storagePath, cached);
        return cached;
      }
    } catch (_) {}

    final existingDownload = _inFlightDownloads[storagePath];
    if (existingDownload != null) {
      return existingDownload;
    }

    final downloadFuture = _downloadAndCache(storagePath);
    _inFlightDownloads[storagePath] = downloadFuture;
    return downloadFuture.whenComplete(() {
      if (identical(_inFlightDownloads[storagePath], downloadFuture)) {
        _inFlightDownloads.remove(storagePath);
      }
    });
  }

  Future<Uint8List?> _downloadAndCache(String storagePath) async {
    final opEpoch = _epoch;
    try {
      final bytes = await _storage.getBytes(storagePath);
      if (bytes == null || bytes.isEmpty) return null;
      if (opEpoch != _epoch) return null;
      await _cache.writeBytes(storagePath, bytes);
      if (opEpoch != _epoch) {
        await _cache.deleteBytes(storagePath);
        return null;
      }
      _putMemory(storagePath, bytes);
      return bytes;
    } on StorageBackendException {
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Xoá toàn bộ cache và hàng đợi ảnh của một không gian (`family` / `clan`) khi rời không gian đó.
  Future<void> clearLocalCacheForSpace(
    String spaceScope,
    String spaceId,
  ) async {
    final root = _rootForScope(spaceScope);
    final cleanSpaceId = spaceId.trim();
    if (cleanSpaceId.isEmpty) return;
    _validateSegment(cleanSpaceId, 'spaceId');
    _epoch++;
    final prefix = '$root/$cleanSpaceId/';
    _inFlightDownloads.removeWhere((key, _) => key.startsWith(prefix));
    final removedTasks = await _queue.clearForScope(spaceScope, cleanSpaceId);
    await _cache.clearByPrefix(prefix);
    _removeMemoryByPrefix(prefix);
    for (final task in removedTasks) {
      final removedMem = _memoryCache.remove(task.mediaId);
      if (removedMem != null) {
        _memoryBytes -= removedMem.length;
      }
      await _cache.deleteBytes(task.mediaId);
    }
  }

  /// Dọn sạch toàn bộ cache và hàng đợi ảnh khi đăng xuất tài khoản.
  Future<void> clearAll() async {
    _epoch++;
    _inFlightDownloads.clear();
    _memoryCache.clear();
    _memoryBytes = 0;
    await _queue.clearAll();
    await _cache.clearAll();
  }
}
