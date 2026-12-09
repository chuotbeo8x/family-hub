/// Trình chọn ảnh đa nền tảng (Mobile + Web, không dùng `dart:io`) đi qua
/// [CloudMediaService.stageImage] để nén chuẩn và xếp hàng đồng bộ Storage.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';

import '../cloud/cloud_scope.dart';
import '../cloud/usage_limits.dart';
import '../state/app_state.dart';
import 'cloud_media_service.dart';
import 'media_compress_service.dart';
import '../widgets/usage_limit_sheet.dart';

typedef MediaBytesPicker = Future<List<Uint8List>> Function({
  required ImageSource source,
  required bool multi,
});

class MediaPickHelper {
  MediaPickHelper._();

  static final ImagePicker _picker = ImagePicker();

  @visibleForTesting
  static MediaBytesPicker? testPickerOverride;

  static CloudMediaService resolveMedia(
    BuildContext context, [
    FamilyHubState? state,
  ]) {
    final fromScope = CloudScope.maybeOf(context)?.media ??
        state?.ensureMediaService() ??
        FamilyHubScope.maybeOf(context)?.ensureMediaService();
    if (fromScope != null) return fromScope;
    return FamilyHubState().ensureMediaService();
  }

  static Future<Uint8List?> pickSingleBytes(ImageSource source) async {
    final override = testPickerOverride;
    if (override != null) {
      final list = await override(source: source, multi: false);
      return list.isEmpty ? null : list.first;
    }
    try {
      final xf = await _picker.pickImage(source: source);
      if (xf == null) return null;
      return await xf.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  static Future<List<Uint8List>> pickMultiBytes({int maxCount = 10}) async {
    final override = testPickerOverride;
    if (override != null) {
      final list = await override(source: ImageSource.gallery, multi: true);
      return list.take(maxCount).toList();
    }
    try {
      final files = await _picker.pickMultiImage();
      final out = <Uint8List>[];
      for (final f in files.take(maxCount)) {
        out.add(await f.readAsBytes());
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  /// Ảnh sẽ lên máy chủ mà nhà/họ đã dùng hết dung lượng: báo trước khi
  /// chọn ảnh (máy chủ sẽ xoá ảnh vượt trần).
  static Future<bool> _storageFull(
    BuildContext context,
    FamilyHubState? state,
    String spaceScope,
    String? spaceId,
  ) async {
    final id = spaceId?.trim() ?? '';
    if (id.isEmpty || (state?.isExploreMode ?? false)) return false;
    final space = spaceScope == 'clan' ? LimitSpace.clan : LimitSpace.family;
    return stopIfOverLimit(context, (l) => l.checkStorage(space, id));
  }

  static Future<String?> pickAndStageImage(
    BuildContext context, {
    FamilyHubState? state,
    required ImageSource source,
    required String spaceScope,
    String? spaceId,
    required String category,
    required String recordId,
    required String fieldName,
    int maxLongEdge = MediaCompressService.defaultMaxLongEdge,
  }) async {
    if (await _storageFull(context, state, spaceScope, spaceId)) return null;
    if (!context.mounted) return null;
    final media = resolveMedia(context, state);
    final rawBytes = await pickSingleBytes(source);
    if (rawBytes == null || rawBytes.isEmpty) return null;
    return _stage(
      media,
      state: state,
      rawBytes: rawBytes,
      spaceScope: spaceScope,
      spaceId: spaceId,
      category: category,
      recordId: recordId,
      fieldName: fieldName,
      maxLongEdge: maxLongEdge,
    );
  }

  /// Nén và lưu ảnh đã có sẵn bytes (ví dụ ảnh tài khoản Google).
  static Future<String?> stageBytes(
    BuildContext context, {
    FamilyHubState? state,
    required Uint8List rawBytes,
    required String spaceScope,
    String? spaceId,
    required String category,
    required String recordId,
    required String fieldName,
    int maxLongEdge = MediaCompressService.defaultMaxLongEdge,
  }) async {
    if (rawBytes.isEmpty) return null;
    if (await _storageFull(context, state, spaceScope, spaceId)) return null;
    if (!context.mounted) return null;
    return _stage(
      resolveMedia(context, state),
      state: state,
      rawBytes: rawBytes,
      spaceScope: spaceScope,
      spaceId: spaceId,
      category: category,
      recordId: recordId,
      fieldName: fieldName,
      maxLongEdge: maxLongEdge,
    );
  }

  static Future<String?> _stage(
    CloudMediaService media, {
    FamilyHubState? state,
    required Uint8List rawBytes,
    required String spaceScope,
    String? spaceId,
    required String category,
    required String recordId,
    required String fieldName,
    required int maxLongEdge,
  }) {
    return media.stageImage(
      rawBytes: rawBytes,
      spaceScope: spaceScope,
      spaceId: spaceId,
      category: category,
      recordId: recordId,
      fieldName: fieldName,
      maxLongEdge: maxLongEdge,
      isExploreMode: state?.isExploreMode ?? false,
    );
  }

  static Future<List<String>> pickAndStageMultiImages(
    BuildContext context, {
    FamilyHubState? state,
    required String spaceScope,
    String? spaceId,
    required String category,
    required String recordId,
    required String fieldName,
    int maxCount = 10,
    int maxLongEdge = MediaCompressService.defaultMaxLongEdge,
  }) async {
    if (await _storageFull(context, state, spaceScope, spaceId)) {
      return const [];
    }
    if (!context.mounted) return const [];
    final media = resolveMedia(context, state);
    final rawList = await pickMultiBytes(maxCount: maxCount);
    if (rawList.isEmpty) return const [];
    final refs = <String>[];
    for (final rawBytes in rawList) {
      if (rawBytes.isEmpty) continue;
      final ref = await media.stageImage(
        rawBytes: rawBytes,
        spaceScope: spaceScope,
        spaceId: spaceId,
        category: category,
        recordId: recordId,
        fieldName: fieldName,
        maxLongEdge: maxLongEdge,
        isExploreMode: state?.isExploreMode ?? false,
      );
      refs.add(ref);
    }
    return refs;
  }
}
