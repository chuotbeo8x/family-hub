import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'remote_store_contract.dart';

void main() {
  late MemoryBackend backend;
  late MemoryRemoteStore a;
  late MemoryRemoteStore b;

  setUp(() {
    backend = MemoryBackend();
    a = MemoryRemoteStore.client(backend, 'A');
    b = MemoryRemoteStore.client(backend, 'B');
  });

  test('moi lan apply la dung mot su kien, giu thu tu trong lo', () async {
    final events = <List<RemoteChange>>[];
    final sub = b.watch('c').listen(events.add);
    await a.apply([
      UpsertOp('c', 'x', {'v': 1}),
      UpsertOp('c', 'z', {'v': 2}),
      UpsertOp('other', 'q', {'v': 3}),
    ], deviceId: 'A');
    await Future<void>.delayed(Duration.zero);
    expect(events.length, 1);
    expect(events.single.map((c) => c.id), ['x', 'z']);
    expect(events.single.every((c) => !c.fromThisDevice), isTrue);
    expect(events.single.first.data!['v'], 1);
    await sub.cancel();
  });

  test('offline: apply nem RemoteOfflineException va khong ghi gi', () async {
    a.offline = true;
    final events = <List<RemoteChange>>[];
    final sub = b.watch('c').listen(events.add);
    await expectLater(
      a.apply([
        UpsertOp('c', 'x', {'v': 1}),
      ], deviceId: 'A'),
      throwsA(isA<RemoteOfflineException>()),
    );
    await Future<void>.delayed(Duration.zero);
    expect(await b.fetchAll('c'), isEmpty);
    expect(events, isEmpty);
    expect(backend.opsApplied, 0);
    await sub.cancel();
  });

  test('opsApplied dem so thao tac da nhan', () async {
    await a.apply([
      UpsertOp('c', 'x', {'v': 1}),
      DeleteOp('c', 'x'),
    ], deviceId: 'A');
    await b.apply([IncrementOp('c', 'y', 'n', 1)], deviceId: 'B');
    expect(backend.opsApplied, 3);
  });

  test('apply nguyen tu: op loi thi khong ghi op truoc do', () async {
    await a.apply([
      UpsertOp('c', 'x', {'s': 'chu'}),
    ], deviceId: 'A');
    await expectLater(
      a.apply([
        UpsertOp('c', 'n', {'v': 1}),
        IncrementOp('c', 'x', 's', 1),
      ], deviceId: 'A'),
      throwsArgumentError,
    );
    expect((await a.fetchAll('c')).keys, ['x']);
    expect(backend.opsApplied, 1);
  });

  test('fetchAll mat mang thi nem (ca serverOnly lan thuong)', () async {
    b.offline = true;
    expect(() => b.fetchAll('c'), throwsA(isA<RemoteOfflineException>()));
    expect(() => b.fetchAll('c', serverOnly: true),
        throwsA(isA<RemoteOfflineException>()));
  });

  test('getDoc mat mang thi nem', () async {
    b.offline = true;
    expect(() => b.getDoc('invites', 'ABC234'),
        throwsA(isA<RemoteOfflineException>()));
  });

  group('hop dong chung', () {
    late MemoryBackend shared;
    setUp(() => shared = MemoryBackend());
    remoteStoreContract(
      'MemoryRemoteStore',
      (deviceId) async => MemoryRemoteStore.client(shared, deviceId),
    );
  });
}
