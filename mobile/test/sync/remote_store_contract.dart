import 'package:family_hub/core/sync/remote_store.dart';
import 'package:flutter_test/flutter_test.dart';

/// Các kịch bản chung mà mọi bản RemoteStore phải đúng.
///
/// [makeClient] tạo một client (một "máy") nối vào cùng một server; người
/// gọi tự tạo server mới trong setUp của mình để mỗi test bắt đầu trống.
///
/// Những gì chỉ đúng với một bản (ví dụ mỗi lô là đúng một sự kiện, giả lập
/// mất mạng, lô lỗi không ghi gì) được test riêng ở file của bản đó.
void remoteStoreContract(
  String name,
  Future<RemoteStore> Function(String deviceId) makeClient,
) {
  group('RemoteStore ($name)', () {
    late RemoteStore a;
    late RemoteStore b;

    setUp(() async {
      a = await makeClient('A');
      b = await makeClient('B');
    });

    /// Gộp mọi sự kiện thành một danh sách thay đổi.
    List<RemoteChange> flat(List<List<RemoteChange>> events) =>
        [for (final e in events) ...e];

    Future<void> settle() => Future<void>.delayed(Duration.zero);

    test('upsert roi fetchAll thay ban ghi kem _by va _at', () async {
      await a.apply([
        const UpsertOp('f/1/pills', 'p1', {'name': 'Thuoc', 'pillsLeft': 10}),
      ], deviceId: 'A');
      final all = await a.fetchAll('f/1/pills');
      expect(all.keys, ['p1']);
      expect(all['p1']!['name'], 'Thuoc');
      expect(all['p1']!['pillsLeft'], 10);
      expect(all['p1']!['_by'], 'A');
      expect(all['p1']!['_at'], isA<String>());
      expect(DateTime.tryParse(all['p1']!['_at'] as String), isNotNull);
    });

    test('UpsertOp merge giu truong cu va gop truong moi', () async {
      await a.apply([
        const UpsertOp('c', 'x', {'name': 'A', 'pillsLeft': 10}),
      ], deviceId: 'A');
      await a.apply([
        const UpsertOp('c', 'x', {'name': 'B'}, merge: true),
        const UpsertOp('c', 'y', {'name': 'moi'}, merge: true),
      ], deviceId: 'A');
      final all = await a.fetchAll('c');
      expect(all['x']!['name'], 'B');
      expect(all['x']!['pillsLeft'], 10);
      expect(all['y']!['name'], 'moi');
    });

    test('UpsertOp khong merge thay ca ban ghi', () async {
      await a.apply([
        const UpsertOp('c', 'x', {'name': 'A', 'pillsLeft': 10}),
      ], deviceId: 'A');
      await a.apply([
        const UpsertOp('c', 'x', {'name': 'B'}),
      ], deviceId: 'A');
      final x = (await a.fetchAll('c'))['x']!;
      expect(x['name'], 'B');
      expect(x.containsKey('pillsLeft'), isFalse);
    });

    test('IncrementOp tru 2 tu 10 ra 8', () async {
      await a.apply([
        const UpsertOp('c', 'x', {'pillsLeft': 10}),
      ], deviceId: 'A');
      await a.apply([const IncrementOp('c', 'x', 'pillsLeft', -2)],
          deviceId: 'A');
      expect((await a.fetchAll('c'))['x']!['pillsLeft'], 8);
    });

    test('IncrementOp tren ban ghi hoac truong thieu coi nhu 0', () async {
      await a.apply([const IncrementOp('c', 'new', 'n', 3)], deviceId: 'A');
      expect((await a.fetchAll('c'))['new']!['n'], 3);
      await a.apply([
        const UpsertOp('c', 'y', {'k': 1}),
      ], deviceId: 'A');
      await a.apply([const IncrementOp('c', 'y', 'n', 5)], deviceId: 'A');
      final y = (await a.fetchAll('c'))['y']!;
      expect(y['n'], 5);
      expect(y['k'], 1);
      expect(y['_by'], 'A');
    });

    test('so nguyen giu la int, so thuc giu la double', () async {
      await a.apply([
        const UpsertOp('c', 'x', {'i': 3, 'd': 2.5}),
      ], deviceId: 'A');
      final x = (await a.fetchAll('c'))['x']!;
      expect(x['i'], isA<int>());
      expect(x['d'], isA<double>());
    });

    test('fetchAll serverOnly doc tu server, cung du lieu', () async {
      await a.apply([
        const UpsertOp('c', 'x', {'v': 1}),
      ], deviceId: 'A');
      final all = await b.fetchAll('c', serverOnly: true);
      expect(all['x']!['v'], 1);
      expect(all['x']!['_by'], 'A');
    });

    test('DeleteOp xoa ban ghi', () async {
      await a.apply([
        const UpsertOp('c', 'x', {'v': 1}),
      ], deviceId: 'A');
      await a.apply([const DeleteOp('c', 'x')], deviceId: 'A');
      expect(await a.fetchAll('c'), isEmpty);
    });

    test('hai client chung server thay du lieu cua nhau', () async {
      await a.apply([
        const UpsertOp('c', 'x', {'v': 1}),
      ], deviceId: 'A');
      expect((await b.fetchAll('c'))['x']!['v'], 1);
      expect((await b.fetchAll('c'))['x']!['_by'], 'A');
    });

    test('watch nhan thay doi tu may khac voi fromThisDevice false', () async {
      final events = <List<RemoteChange>>[];
      final sub = b.watch('c').listen(events.add);
      await settle();
      await a.apply([
        const UpsertOp('c', 'x', {'v': 1}),
        const UpsertOp('c', 'z', {'v': 2}),
        const UpsertOp('other', 'q', {'v': 3}),
      ], deviceId: 'A');
      await settle();
      final all = flat(events);
      expect(events.every((e) => e.isNotEmpty), isTrue);
      expect(all.map((c) => c.id).toSet(), {'x', 'z'});
      expect(all.every((c) => !c.fromThisDevice), isTrue);
      expect(all.every((c) => c.path == 'c'), isTrue);
      expect(all.firstWhere((c) => c.id == 'x').data!['v'], 1);
      await sub.cancel();
    });

    test('watch cua chinh may ghi co fromThisDevice true; xoa co data null',
        () async {
      final events = <List<RemoteChange>>[];
      final sub = a.watch('c').listen(events.add);
      await settle();
      await a.apply([
        const UpsertOp('c', 'x', {'v': 1}),
      ], deviceId: 'A');
      await settle();
      await a.apply([const DeleteOp('c', 'x')], deviceId: 'A');
      await settle();
      final all = flat(events);
      expect(all.first.fromThisDevice, isTrue);
      expect(all.first.data!['v'], 1);
      expect(all.last.id, 'x');
      expect(all.last.data, isNull);
      await sub.cancel();
    });

    test('du lieu tra ve la ban sao', () async {
      await a.apply([
        const UpsertOp('c', 'x', {'v': 1}),
      ], deviceId: 'A');
      (await a.fetchAll('c'))['x']!['v'] = 99;
      expect((await a.fetchAll('c'))['x']!['v'], 1);
    });

    test(
        'ban sao sau: sua list long nhau o dau vao, fetch, watch khong anh huong',
        () async {
      final input = <String, dynamic>{
        'tags': ['a'],
        'sub': {
          'ids': [1]
        },
      };
      final events = <List<RemoteChange>>[];
      final sub = b.watch('c').listen(events.add);
      await settle();
      await a.apply([UpsertOp('c', 'x', input)], deviceId: 'A');
      (input['tags'] as List).add('hack');
      ((input['sub'] as Map)['ids'] as List).add(2);
      final fetched = await a.fetchAll('c');
      (fetched['x']!['tags'] as List).add('hack2');
      await settle();
      (flat(events).single.data!['tags'] as List).add('hack3');
      final fresh = (await a.fetchAll('c'))['x']!;
      expect(fresh['tags'], ['a']);
      expect((fresh['sub'] as Map)['ids'], [1]);
      await sub.cancel();
    });

    test('getDoc: doc mot ban ghi (ban sao sau), thieu thi null', () async {
      await a.apply([
        const UpsertOp('invites', 'ABC234', {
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
    });
  });
}
