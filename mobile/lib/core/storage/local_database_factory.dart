/// Bộ khởi tạo [LocalKeyValueStore] theo nền tảng (SQLite trên IO, IndexedDB trên Web).
library;

import 'local_database.dart';
import 'local_database_web.dart'
    if (dart.library.io) 'local_database_io.dart' as platform;

/// Tạo kho lưu trữ bền vững phù hợp nền tảng đang chạy.
LocalKeyValueStore createPlatformKeyValueStore({
  String dbName = 'family_hub_v1.db',
}) =>
    platform.createPlatformKeyValueStoreImpl(dbName: dbName);
