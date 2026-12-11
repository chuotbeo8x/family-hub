/// Hàng đợi tải ảnh lên Cloud Storage khi mất mạng, lưu bền vững trong
/// `LocalKeyValueStore` riêng của thiết bị (`syncStore`, không sao lưu chéo máy).
library;

import 'dart:async';

import '../storage/local_database.dart';

/// Một tác vụ tải ảnh đang chờ đưa lên Cloud Storage.
class MediaUploadTask {
  const MediaUploadTask({
    required this.mediaId,
    required this.spaceScope,
    required this.spaceId,
    required this.storagePath,
    required this.recordCollection,
    required this.recordId,
    required this.fieldName,
    this.attemptCount = 0,
    required this.createdAtIso,
  });

  final String mediaId;
  final String spaceScope;
  final String spaceId;
  final String storagePath;
  final String recordCollection;
  final String recordId;
  final String fieldName;
  final int attemptCount;
  final String createdAtIso;

  MediaUploadTask copyWith({
    String? mediaId,
    String? spaceScope,
    String? spaceId,
    String? storagePath,
    String? recordCollection,
    String? recordId,
    String? fieldName,
    int? attemptCount,
    String? createdAtIso,
  }) =>
      MediaUploadTask(
        mediaId: mediaId ?? this.mediaId,
        spaceScope: spaceScope ?? this.spaceScope,
        spaceId: spaceId ?? this.spaceId,
        storagePath: storagePath ?? this.storagePath,
        recordCollection: recordCollection ?? this.recordCollection,
        recordId: recordId ?? this.recordId,
        fieldName: fieldName ?? this.fieldName,
        attemptCount: attemptCount ?? this.attemptCount,
        createdAtIso: createdAtIso ?? this.createdAtIso,
      );

  Map<String, dynamic> toJson() => {
        'mediaId': mediaId,
        'spaceScope': spaceScope,
        'spaceId': spaceId,
        'storagePath': storagePath,
        'recordCollection': recordCollection,
        'recordId': recordId,
        'fieldName': fieldName,
        'attemptCount': attemptCount,
        'createdAtIso': createdAtIso,
      };

  factory MediaUploadTask.fromJson(Map<String, dynamic> json) {
    final rawAttempt = json['attemptCount'];
    final parsedAttempt = rawAttempt is int
        ? rawAttempt
        : (rawAttempt is num ? rawAttempt.toInt() : 0);
    return MediaUploadTask(
      mediaId: json['mediaId']?.toString() ?? '',
      spaceScope: json['spaceScope']?.toString() ?? '',
      spaceId: json['spaceId']?.toString() ?? '',
      storagePath: json['storagePath']?.toString() ?? '',
      recordCollection: json['recordCollection']?.toString() ?? '',
      recordId: json['recordId']?.toString() ?? '',
      fieldName: json['fieldName']?.toString() ?? '',
      attemptCount: parsedAttempt < 0 ? 0 : parsedAttempt,
      createdAtIso: json['createdAtIso']?.toString() ?? '',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MediaUploadTask &&
          other.mediaId == mediaId &&
          other.spaceScope == spaceScope &&
          other.spaceId == spaceId &&
          other.storagePath == storagePath &&
          other.recordCollection == recordCollection &&
          other.recordId == recordId &&
          other.fieldName == fieldName &&
          other.attemptCount == attemptCount &&
          other.createdAtIso == createdAtIso;

  @override
  int get hashCode => Object.hash(
        mediaId,
        spaceScope,
        spaceId,
        storagePath,
        recordCollection,
        recordId,
        fieldName,
        attemptCount,
        createdAtIso,
      );

  @override
  String toString() =>
      'MediaUploadTask(mediaId: $mediaId, scope: $spaceScope/$spaceId, '
      'storagePath: $storagePath, attemptCount: $attemptCount)';
}

/// Hàng đợi tải ảnh bền vững, đọc/ghi qua [LocalKeyValueStore] của `syncStore`.
class MediaUploadQueue {
  MediaUploadQueue({
    required LocalKeyValueStore store,
    String storageKey = defaultStorageKey,
  })  : _store = store,
        _storageKey = storageKey;

  static const String defaultStorageKey = 'media_upload_queue_v1';

  final LocalKeyValueStore _store;
  final String _storageKey;
  Future<void> _tail = Future<void>.value();

  Future<T> _synchronized<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  Future<List<MediaUploadTask>> _readAllUnlocked() async {
    final data = await _store.readJson(_storageKey);
    final rawList = data?['tasks'];
    if (rawList is! List) return <MediaUploadTask>[];
    final tasks = <MediaUploadTask>[];
    for (final item in rawList) {
      if (item is! Map) continue;
      final task = MediaUploadTask.fromJson(Map<String, dynamic>.from(item));
      if (task.mediaId.trim().isEmpty || task.storagePath.trim().isEmpty) {
        continue;
      }
      tasks.add(task);
    }
    return tasks;
  }

  Future<void> _writeAllUnlocked(List<MediaUploadTask> tasks) async {
    if (tasks.isEmpty) {
      await _store.deleteKey(_storageKey);
      return;
    }
    await _store.writeJson(_storageKey, {
      'tasks': [for (final task in tasks) task.toJson()],
    });
  }

  /// Thêm tác vụ mới vào hàng đợi (nếu trùng `mediaId` thì cập nhật tại chỗ).
  Future<void> enqueue(MediaUploadTask task) async {
    if (task.mediaId.trim().isEmpty || task.storagePath.trim().isEmpty) {
      throw ArgumentError('MediaUploadTask cần có mediaId và storagePath'); // l10n-ignore: developer message
    }
    await _synchronized(() async {
      final tasks = await _readAllUnlocked();
      final index = tasks.indexWhere((t) => t.mediaId == task.mediaId);
      if (index >= 0) {
        tasks[index] = task;
      } else {
        tasks.add(task);
      }
      await _writeAllUnlocked(tasks);
    });
  }

  /// Danh sách tất cả tác vụ đang chờ tải lên theo đúng thứ tự thêm vào.
  Future<List<MediaUploadTask>> pending() => _synchronized(() async {
        final tasks = await _readAllUnlocked();
        return List<MediaUploadTask>.unmodifiable(tasks);
      });

  /// Lọc danh sách tác vụ đang chờ theo không gian (`family` / `clan`) và mã không gian.
  Future<List<MediaUploadTask>> pendingForScope(
    String spaceScope,
    String spaceId,
  ) =>
      _synchronized(() async {
        final tasks = await _readAllUnlocked();
        return List<MediaUploadTask>.unmodifiable([
          for (final task in tasks)
            if (task.spaceScope == spaceScope && task.spaceId == spaceId) task,
        ]);
      });

  /// Đánh dấu tác vụ đã tải xong và xoá khỏi hàng đợi.
  Future<void> markCompleted(String mediaId) => _synchronized(() async {
        final tasks = await _readAllUnlocked();
        final next = [
          for (final task in tasks)
            if (task.mediaId != mediaId) task,
        ];
        if (next.length == tasks.length) return;
        await _writeAllUnlocked(next);
      });

  /// Tăng số lần thử tải thất bại của một tác vụ và trả về bản ghi đã cập nhật.
  Future<MediaUploadTask?> incrementAttempt(String mediaId) =>
      _synchronized(() async {
        final tasks = await _readAllUnlocked();
        final index = tasks.indexWhere((t) => t.mediaId == mediaId);
        if (index < 0) return null;
        final updated = tasks[index].copyWith(
          attemptCount: tasks[index].attemptCount + 1,
        );
        tasks[index] = updated;
        await _writeAllUnlocked(tasks);
        return updated;
      });

  /// Xoá toàn bộ tác vụ thuộc một không gian (khi rời nhà hoặc rời dòng họ).
  /// Trả về danh sách tác vụ đã xoá để bên gọi dọn thêm byte cache tương ứng.
  Future<List<MediaUploadTask>> clearForScope(
    String spaceScope,
    String spaceId,
  ) =>
      _synchronized(() async {
        final tasks = await _readAllUnlocked();
        final removed = <MediaUploadTask>[];
        final kept = <MediaUploadTask>[];
        for (final task in tasks) {
          if (task.spaceScope == spaceScope && task.spaceId == spaceId) {
            removed.add(task);
          } else {
            kept.add(task);
          }
        }
        if (removed.isNotEmpty) {
          await _writeAllUnlocked(kept);
        }
        return List<MediaUploadTask>.unmodifiable(removed);
      });

  /// Xoá sạch toàn bộ hàng đợi tải ảnh.
  Future<void> clearAll() => _synchronized(() async {
        await _store.deleteKey(_storageKey);
      });
}
