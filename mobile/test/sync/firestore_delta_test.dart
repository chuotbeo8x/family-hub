import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:family_hub/core/sync/firestore_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:flutter_test/flutter_test.dart';

/// Truy vấn phần đổi trên Firestore (dùng bản giả fake_cloud_firestore).
void main() {
  const path = 'families/F1/tasks';
  late FakeFirebaseFirestore db;
  late FirestoreRemoteStore store;

  setUp(() {
    db = FakeFirebaseFirestore();
    store = FirestoreRemoteStore(db, deviceId: 'A');
  });

  Future<void> put(String id, String title) async {
    await store.apply([UpsertOp(path, id, {'title': title})], deviceId: 'A');
    // Giờ server giả lấy theo đồng hồ máy: cách nhau cho khỏi trùng.
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }

  String maxAt(Map<String, Map<String, dynamic>> docs) => docs.values
      .map((d) => d['_at'] as String)
      .reduce((a, b) => a.compareTo(b) > 0 ? a : b);

  test('fetchChangedSince chỉ trả bản ghi đổi sau mốc', () async {
    await put('t1', 'Một');
    await put('t2', 'Hai');
    final all = await store.fetchChangedSince(path, since: null);
    expect(all.keys, unorderedEquals(['t1', 't2']));
    final mark = maxAt(all);

    expect(await store.fetchChangedSince(path, since: mark), isEmpty);

    await put('t1', 'Một (sửa)');
    await put('t3', 'Ba');
    final changed = await store.fetchChangedSince(path, since: mark);
    expect(changed.keys, unorderedEquals(['t1', 't3']));
    expect(changed['t1']!['title'], 'Một (sửa)');
  });

  test('latestChangeAt trả `_at` lớn nhất, trống thì null', () async {
    expect(await store.latestChangeAt(path), isNull);
    await put('t1', 'Một');
    await put('t2', 'Hai');
    final all = await store.fetchAll(path);
    expect(await store.latestChangeAt(path), maxAt(all));
  });

  test('watchChangedSince chỉ báo bản ghi đổi sau mốc', () async {
    await put('t1', 'Một');
    final mark = maxAt(await store.fetchAll(path));
    final got = <String>[];
    final sub = store
        .watchChangedSince(path, since: mark)
        .listen((changes) => got.addAll(changes.map((c) => c.id)));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(got, isEmpty);

    await put('t2', 'Hai');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(got, ['t2']);
    await sub.cancel();
  });
}
