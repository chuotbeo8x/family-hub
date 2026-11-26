import 'dart:convert';
import 'dart:io';

/// API Client communicating with the Family Hub Backend Server
class ApiClient {
  final String baseUrl;
  final HttpClient _httpClient;

  ApiClient({this.baseUrl = 'http://10.0.2.2:3000', HttpClient? httpClient})
      : _httpClient = httpClient ?? HttpClient();

  Future<Map<String, dynamic>> checkHealth() async {
    final request = await _httpClient.getUrl(Uri.parse('$baseUrl/health'));
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    return jsonDecode(body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> calculateDeathAnniversary({
    required int lunarDay,
    required int lunarMonth,
    required bool isLeap,
    required int targetSolarYear,
  }) async {
    final request = await _httpClient.postUrl(Uri.parse('$baseUrl/api/calendar/death-anniversary'));
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode({
      'lunarDay': lunarDay,
      'lunarMonth': lunarMonth,
      'isLeap': isLeap,
      'targetSolarYear': targetSolarYear,
    }));
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    return jsonDecode(body) as Map<String, dynamic>;
  }
}
