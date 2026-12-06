/// Widget hiển thị ảnh hỗ trợ cả Cloud Storage (`storage:...`) và cache máy (`local_media:...`),
/// dùng chung cho Mobile và Web (tuyệt đối không dùng `dart:io File`).
library;

import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../cloud/cloud_scope.dart';
import '../media/cloud_media_service.dart';
import '../state/app_state.dart';

class HubRemoteImage extends StatelessWidget {
  const HubRemoteImage({
    super.key,
    required this.pathOrRef,
    this.media,
    this.fit = BoxFit.cover,
    this.fallback,
    this.placeholder,
    this.width,
    this.height,
    this.borderRadius,
  });

  final String? pathOrRef;
  final CloudMediaService? media;
  final BoxFit fit;
  final Widget? fallback;
  final Widget? placeholder;
  final double? width;
  final double? height;
  final BorderRadiusGeometry? borderRadius;

  Widget _fallbackWidget() => fallback ?? SizedBox(width: width, height: height);

  Widget _buildImage(Uint8List bytes) {
    final image = Image.memory(
      bytes,
      width: width,
      height: height,
      fit: fit,
      gaplessPlayback: true,
      errorBuilder: (_, __, ___) => _fallbackWidget(),
    );
    if (borderRadius != null) {
      return ClipRRect(
        borderRadius: borderRadius!,
        child: image,
      );
    }
    return image;
  }

  @override
  Widget build(BuildContext context) {
    final ref = pathOrRef?.trim();
    if (ref == null || ref.isEmpty) {
      return _fallbackWidget();
    }
    final resolvedMedia = media ??
        CloudScope.maybeOf(context)?.media ??
        FamilyHubScope.maybeOf(context)?.activeMediaService;
    if (resolvedMedia == null) {
      return _fallbackWidget();
    }

    final syncBytes = resolvedMedia.peekMemoryCache(ref);
    if (syncBytes != null && syncBytes.isNotEmpty) {
      return _buildImage(syncBytes);
    }

    return FutureBuilder<Uint8List?>(
      future: resolvedMedia.resolveBytes(ref),
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (bytes != null && bytes.isNotEmpty) {
          return _buildImage(bytes);
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return placeholder ?? _fallbackWidget();
        }
        return _fallbackWidget();
      },
    );
  }
}
