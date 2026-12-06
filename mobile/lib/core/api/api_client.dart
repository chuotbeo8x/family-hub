import 'dart:convert';
import 'package:http/http.dart' as http;

/// API Client communicating with the Family Hub Backend Server
class ApiClient {
  final String baseUrl;
  final http.Client _httpClient;
  final bool _ownsClient;

  ApiClient({this.baseUrl = 'http://10.0.2.2:3000', http.Client? httpClient})
      : _httpClient = httpClient ?? http.Client(),
        _ownsClient = httpClient == null;

  /// Đóng HTTP client do [ApiClient] tự tạo (giữ nguyên nếu client được truyền từ ngoài).
  void close() {
    if (_ownsClient) {
      _httpClient.close();
    }
  }

  Future<Map<String, dynamic>> checkHealth() async {
    final response = await _httpClient
        .get(Uri.parse('$baseUrl/health'))
        .timeout(const Duration(seconds: 6));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw http.ClientException(
        'HTTP ${response.statusCode}',
        Uri.parse('$baseUrl/health'),
      );
    }
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> calculateDeathAnniversary({
    required int lunarDay,
    required int lunarMonth,
    required bool isLeap,
    required int targetSolarYear,
  }) async {
    final uri = Uri.parse('$baseUrl/api/calendar/death-anniversary');
    final response = await _httpClient
        .post(
          uri,
          headers: const {'Content-Type': 'application/json; charset=utf-8'},
          body: jsonEncode({
            'lunarDay': lunarDay,
            'lunarMonth': lunarMonth,
            'isLeap': isLeap,
            'targetSolarYear': targetSolarYear,
          }),
        )
        .timeout(const Duration(seconds: 6));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw http.ClientException('HTTP ${response.statusCode}', uri);
    }
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }
}
