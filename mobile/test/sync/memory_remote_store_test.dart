import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late MemoryBackend backend;
  late MemoryRemoteStore a;
  late MemoryRemoteStore b;

  setUp(() {
    backend = MemoryBackend();
    a = MemoryRemoteStore.client(backend, 'A');
    b = MemoryRemoteStore.client(backend, 'B');
  });

  test('upsert roi fetchAll thay ban ghi kem _by va _at', () async {
    await a.apply([
      UpsertOp('f/1/pills', 'p1', {'name': 'Thuoc', 'pillsLeft': 10}),
    ], deviceId: 'A');
    final all = await a.fetchAll('f/1/pills');
    expect(all.keys, ['p1']);
    expect(all['p1']!['name'], 'Thuoc');
    expect(all['p1']!['_by'], 'A');
    expect(all['p1']!['_at'], isA<String>());
  });

  test('UpsertOp merge giu truong cu va gop truong moi', () async {
    await a.apply([
      UpsertOp('c', 'x', {'name': 'A', 'pillsLeft': 10}),
    ], deviceId: 'A');
    await a.apply([
      UpsertOp('c', 'x', {'name': 'B'}, merge: true),
      UpsertOp('c', 'y', {'name': 'moi'}, merge: true),
    ], deviceId: 'A');
    final all = await a.fetchAll('c');
    expect(all['x']!['name'], 'B');
    expect(all['x']!['pillsLeft'], 10);
    expect(all['y']!['name'], 'moi');
  });

  test('IncrementOp tru 2 tu 10 ra 8', () async {
    await a.apply([
      UpsertOp('c', 'x', {'pillsLeft': 10}),
    ], deviceId: 'A');
    await a.apply([IncrementOp('c', 'x', 'pillsLeft', -2)], deviceId: 'A');
    expect((await a.fetchAll('c'))['x']!['pillsLeft'], 8);
  });

  test('IncrementOp tren ban ghi hoac truong thieu coi nhu 0', () async {
    await a.apply([IncrementOp('c', 'new', 'n', 3)], deviceId: 'A');
    expect((await a.fetchAll('c'))['new']!['n'], 3);
    await a.apply([
      UpsertOp('c', 'y', {'k': 1}),
    ], deviceId: 'A');
    await a.apply([IncrementOp('c', 'y', 'n', 5)], deviceId: 'A');
    expect((await a.fetchAll('c'))['y']!['n'], 5);
  });

  test('DeleteOp xoa ban ghi', () async {
    await a.apply([
      UpsertOp('c', 'x', {'v': 1}),
    ], deviceId: 'A');
    await a.apply([DeleteOp('c', 'x')], deviceId: 'A');
    expect(await a.fetchAll('c'), isEmpty);
  });

  test('hai client chung backend thay du lieu cua nhau', () async {
    await a.apply([
      UpsertOp('c', 'x', {'v': 1}),
    ], deviceId: 'A');
    expect((await b.fetchAll('c'))['x']!['v'], 1);
  });

  test('watch nhan thay doi tu may khac voi fromThisDevice false', () async {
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

  test('watch cua chinh may ghi co fromThisDevice true; xoa co data null',
      () async {
    final events = <List<RemoteChange>>[];
    final sub = a.watch('c').listen(events.add);
    await a.apply([
      UpsertOp('c', 'x', {'v': 1}),
    ], deviceId: 'A');
    await a.apply([DeleteOp('c', 'x')], deviceId: 'A');
    await Future<void>.delayed(Duration.zero);
    expect(events[0].single.fromThisDevice, isTrue);
    expect(events[1].single.data, isNull);
    await sub.cancel();
  });

  test('du lieu tra ve la ban sao', () async {
    await a.apply([
      UpsertOp('c', 'x', {'v': 1}),
    ], deviceId: 'A');
    (await a.fetchAll('c'))['x']!['v'] = 99;
    expect((await a.fetchAll('c'))['x']!['v'], 1);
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

  test(
      'ban sao sau: sua list long nhau o dau vao, fetch, watch khong anh huong',
      () async {
    final input = {
      'tags': ['a'],
      'sub': {
        'ids': [1]
      },
    };
    final events = <List<RemoteChange>>[];
    final sub = b.watch('c').listen(events.add);
    await a.apply([UpsertOp('c', 'x', input)], deviceId: 'A');
    (input['tags'] as List).add('hack');
    ((input['sub'] as Map)['ids'] as List).add(2);
    final fetched = await a.fetchAll('c');
    (fetched['x']!['tags'] as List).add('hack2');
    await Future<void>.delayed(Duration.zero);
    (events.single.single.data!['tags'] as List).add('hack3');
    final fresh = (await a.fetchAll('c'))['x']!;
    expect(fresh['tags'], ['a']);
    expect((fresh['sub'] as Map)['ids'], [1]);
    await sub.cancel();
  });

  test('getDoc: doc mot ban ghi (ban sao sau), thieu thi null, mat mang thi nem',
      () async {
    await a.apply([
      UpsertOp('invites', 'ABC234', {
        'familyId': 'f1',
        'tags': ['x'],
      }),
    ], deviceId: 'A');
    final doc = await b.getDoc('invites', 'ABC234');
    expect(doc!['familyId'], 'f1');
    expect(doc['_by'], 'A');
    expect(doc['_at'], isA<String>());
    (doc['tags'] as List).add('hack');
    expect((await b.getDoc('invites', 'ABC234'))!['tags'], ['x']);
    expect(await b.getDoc('invites', 'KHONGCO'), isNull);
    expect(await b.getDoc('chua_co_bo_suu_tap', 'x'), isNull);
    b.offline = true;
    expect(() => b.getDoc('invites', 'ABC234'),
        throwsA(isA<RemoteOfflineException>()));
  });
}
