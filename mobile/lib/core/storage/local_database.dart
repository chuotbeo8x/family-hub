import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Storage abstraction allowing real SQLite persistence on Android/iOS
/// and instant in-memory execution inside unit/widget tests.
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

/// Real SQLite persistent database (`family_hub_v1.db` by default) using sqflite.
class SqliteKeyValueStore implements LocalKeyValueStore {
  SqliteKeyValueStore({this.dbName = 'family_hub_v1.db'});

  final String dbName;
  static const String _tableName = 'app_kv_store';

  Database? _db;

  Future<Database> _getDb() async {
    if (_db != null && _db!.isOpen) return _db!;
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, dbName);
    _db = await openDatabase(
      fullPath,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $_tableName (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL,
            updated_at INTEGER NOT NULL
          )
        ''');
      },
    );
    return _db!;
  }

  @override
  Future<Map<String, dynamic>?> readJson(String key) async {
    final db = await _getDb();
    final rows = await db.query(
      _tableName,
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final raw = rows.first['value'] as String;
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  @override
  Future<void> writeJson(String key, Map<String, dynamic> data) async {
    final db = await _getDb();
    await db.insert(
      _tableName,
      {
        'key': key,
        'value': jsonEncode(data),
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> deleteKey(String key) async {
    final db = await _getDb();
    await db.delete(_tableName, where: 'key = ?', whereArgs: [key]);
  }
}
