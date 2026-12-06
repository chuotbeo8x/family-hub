/// Bản stub thuần Dart cho môi trường không chạy trên trình duyệt JS/Wasm
/// (ví dụ kiểm thử đơn vị trên Dart VM).
library;

import 'local_database_idb_driver.dart';

class _StubIndexedDbDriver implements IndexedDbDriver {
  const _StubIndexedDbDriver();

  @override
  Future<IndexedDbSession?> open(
    String dbName, {
    required void Function() onConnectionLost,
  }) async =>
      null;
}

IndexedDbDriver createBrowserIndexedDbDriverImpl() =>
    const _StubIndexedDbDriver();
