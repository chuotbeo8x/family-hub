/// Dịch vụ nén ảnh thuần Dart (dùng chung cho Android, iOS và Web).
library;

import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Kết quả ảnh đã nén sang JPEG kèm kích thước thực tế sau khi co giãn.
class CompressedImage {
  const CompressedImage({
    required this.bytes,
    required this.width,
    required this.height,
  });

  final Uint8List bytes;
  final int width;
  final int height;
}

/// Nén ảnh bất kỳ (JPEG/PNG/WebP/...) về chuẩn JPEG với cạnh dài tối đa
/// [defaultMaxLongEdge] (mặc định 1600px, ảnh đại diện 512px) và chất lượng ~80%.
class MediaCompressService {
  const MediaCompressService();

  static const int defaultMaxLongEdge = 1600;
  static const int avatarMaxLongEdge = 512;
  static const int defaultQuality = 80;

  /// Giải mã, xoay đúng chiều EXIF, thu nhỏ nếu cạnh dài vượt [maxLongEdge]
  /// và xuất byte JPEG chất lượng [quality].
  Future<CompressedImage> compress(
    Uint8List rawBytes, {
    int maxLongEdge = defaultMaxLongEdge,
    int quality = defaultQuality,
  }) async {
    return compressSync(
      rawBytes,
      maxLongEdge: maxLongEdge,
      quality: quality,
    );
  }

  /// Phiên bản đồng bộ của [compress], tiện dùng khi chạy trong Isolate riêng.
  CompressedImage compressSync(
    Uint8List rawBytes, {
    int maxLongEdge = defaultMaxLongEdge,
    int quality = defaultQuality,
  }) {
    if (maxLongEdge <= 0) {
      throw ArgumentError.value(
        maxLongEdge,
        'maxLongEdge',
        'Cạnh dài tối đa phải lớn hơn 0', // l10n-ignore: developer message
      );
    }
    if (quality < 1 || quality > 100) {
      throw ArgumentError.value(
        quality,
        'quality',
        'Chất lượng nén phải trong khoảng 1..100', // l10n-ignore: developer message
      );
    }
    if (rawBytes.isEmpty) {
      throw const FormatException('Dữ liệu ảnh trống'); // l10n-ignore: developer message
    }

    final img.Image? decoded;
    try {
      decoded = img.decodeImage(rawBytes, frame: 0);
    } on img.ImageException {
      throw const FormatException('Không đọc được dữ liệu ảnh'); // l10n-ignore: developer message
    } catch (_) {
      throw const FormatException('Không đọc được dữ liệu ảnh'); // l10n-ignore: developer message
    }
    if (decoded == null || decoded.width <= 0 || decoded.height <= 0) {
      throw const FormatException('Không đọc được dữ liệu ảnh'); // l10n-ignore: developer message
    }

    final oriented = img.bakeOrientation(decoded);
    final width = oriented.width;
    final height = oriented.height;
    final longEdge = width >= height ? width : height;

    final img.Image output;
    if (longEdge > maxLongEdge) {
      final int targetWidth;
      final int targetHeight;
      if (width >= height) {
        targetWidth = maxLongEdge;
        targetHeight = (height * maxLongEdge / width)
            .round()
            .clamp(1, maxLongEdge);
      } else {
        targetHeight = maxLongEdge;
        targetWidth = (width * maxLongEdge / height)
            .round()
            .clamp(1, maxLongEdge);
      }
      output = img.copyResize(
        oriented,
        width: targetWidth,
        height: targetHeight,
        interpolation: img.Interpolation.average,
      );
    } else {
      output = oriented;
    }

    final encoded = img.encodeJpg(output, quality: quality);
    return CompressedImage(
      bytes: encoded,
      width: output.width,
      height: output.height,
    );
  }
}
