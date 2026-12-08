import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Tải ảnh từ một đường dẫn (ảnh tài khoản Google). Lỗi mạng trả về null.
class RemoteImageFetcher {
  RemoteImageFetcher._();

  /// Thay cho mạng thật khi chạy test.
  static Future<Uint8List?> Function(String url)? testOverride;

  /// Ảnh Google mặc định rất nhỏ (s96); xin bản 512px để ảnh rõ.
  static String largerGooglePhoto(String url) =>
      url.replaceFirst(RegExp(r'=s\d+(-c)?$'), '=s512-c');

  static Future<Uint8List?> fetch(String url) async {
    final override = testOverride;
    if (override != null) return override(url);
    try {
      final res = await http
          .get(Uri.parse(largerGooglePhoto(url)))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200 || res.bodyBytes.isEmpty) return null;
      final type = res.headers['content-type'] ?? '';
      if (type.isNotEmpty && !type.startsWith('image/')) return null;
      return res.bodyBytes;
    } catch (_) {
      return null;
    }
  }
}
