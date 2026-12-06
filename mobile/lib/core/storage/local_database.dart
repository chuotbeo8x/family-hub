import 'dart:convert';

/// Storage abstraction allowing real SQLite persistence on Android/iOS,
/// IndexedDB persistence on Web, and instant in-memory execution inside tests.
abstract class LocalKeyValueStore {
  Future<Map<String, dynamic>?> readJson(String key);
  Future<void> writeJson(String key, Map<String, dynamic> data);
  Future<void> deleteKey(String key);
}

class MemoryKeyValueStore implements LocalKeyValueStore {
  final Map<String, String> _store = {};

  @override
  Future<Map<String, dynamic>?> readJson(String key) async {
    final raw = _store[key];
    if (raw == null) return null;
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  @override
  Future<void> writeJson(String key, Map<String, dynamic> data) async {
    _store[key] = jsonEncode(data);
  }

  @override
  Future<void> deleteKey(String key) async {
    _store.remove(key);
  }
}
