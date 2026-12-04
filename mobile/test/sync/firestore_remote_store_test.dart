import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:family_hub/core/sync/firestore_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'remote_store_contract.dart';

void main() {
  group('hop dong chung', () {
    late FakeFirebaseFirestore db;
    setUp(() => db = FakeFirebaseFirestore());
    remoteStoreContract(
      'FirestoreRemoteStore',
      (deviceId) async => FirestoreRemoteStore(db, deviceId: deviceId),
    );
  });

  group('FirestoreRemoteStore', () {
    late FakeFirebaseFirestore db;
    late FirestoreRemoteStore a;

    setUp(() {
      db = FakeFirebaseFirestore();
      a = FirestoreRemoteStore(db, deviceId: 'A');
    });

    test('ghi _at bang gio server (Timestamp tren Firestore)', () async {
      await a.apply([
        const UpsertOp('c', 'x', {'v': 1}),
      ], deviceId: 'A');
      final raw = (await db.collection('c').doc('x').get()).data()!;
      expect(raw['_at'], isA<Timestamp>());
      expect(raw['_by'], 'A');
    });

    test('IncrementOp chi dung truong do, _by va _at', () async {
      await a.apply([const IncrementOp('invites', 'K', 'uses', 1)],
          deviceId: 'A');
      final raw = (await db.collection('invites').doc('K').get()).data()!;
      expect(raw.keys.toSet(), {'uses', '_by', '_at'});
      expect(raw['uses'], 1);
    });

    test('Timestamp long nhau doi thanh chuoi ISO UTC khi doc ra', () async {
      final t = DateTime.utc(2026, 12, 4, 7, 30);
      await db.collection('c').doc('x').set({
        'when': Timestamp.fromDate(t),
        'sub': {
          'list': [
            Timestamp.fromDate(t),
            {'deep': Timestamp.fromDate(t)},
          ],
        },
      });
      final x = (await a.fetchAll('c'))['x']!;
      final iso = t.toIso8601String();
      expect(x['when'], iso);
      expect(((x['sub'] as Map)['list'] as List)[0], iso);
      expect((((x['sub'] as Map)['list'] as List)[1] as Map)['deep'], iso);
      expect((await a.getDoc('c', 'x'))!['when'], iso);
    });

    test('ban ghi bi may khac xoa: fromThisDevice false du may nay ghi truoc',
        () async {
      final b = FirestoreRemoteStore(db, deviceId: 'B');
      await a.apply([
        const UpsertOp('c', 'x', {'v': 1}),
      ], deviceId: 'A');
      final events = <List<RemoteChange>>[];
      final sub = a.watch('c').listen(events.add);
      await Future<void>.delayed(Duration.zero);
      events.clear();
      await b.apply([const DeleteOp('c', 'x')], deviceId: 'B');
      await Future<void>.delayed(Duration.zero);
      final all = [for (final e in events) ...e];
      expect(all.single.data, isNull);
      expect(all.single.fromThisDevice, isFalse);
      await sub.cancel();
    });

    test('cai dat: bat luu tam offline, bo nho dem 100 MB', () {
      expect(FirestoreRemoteStore.settings.persistenceEnabled, isTrue);
      expect(FirestoreRemoteStore.settings.cacheSizeBytes, 100 * 1024 * 1024);
    });
  });

  group('commitOrQueue', () {
    test('gui xong trong han: xong binh thuong', () async {
      await commitOrQueue(Future<void>.value(),
          timeout: const Duration(seconds: 1));
    });

    test('qua han: coi nhu da gui (da xep hang), loi muon bao qua onLateError',
        () async {
      final c = Completer<void>();
      final late = <Object>[];
      await commitOrQueue(c.future,
          timeout: const Duration(milliseconds: 10), onLateError: late.add);
      expect(late, isEmpty);
      c.completeError(
          FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
      await Future<void>.delayed(Duration.zero);
      expect(late.single, isA<RemotePermissionException>());
    });

    test('qua han roi gui thanh cong: khong bao loi', () async {
      final c = Completer<void>();
      final late = <Object>[];
      await commitOrQueue(c.future,
          timeout: const Duration(milliseconds: 10), onLateError: late.add);
      c.complete();
      await Future<void>.delayed(Duration.zero);
      expect(late, isEmpty);
    });

    test('qua han: bao onQueued; gui duoc sau do: bao onLateDone', () async {
      final c = Completer<void>();
      var queued = 0;
      var done = 0;
      await commitOrQueue(c.future,
          timeout: const Duration(milliseconds: 10),
          onQueued: () => queued++,
          onLateDone: () => done++);
      expect(queued, 1);
      expect(done, 0);
      c.complete();
      await Future<void>.delayed(Duration.zero);
      expect(done, 1);
    });

    test('xong trong han: khong bao onQueued hay onLateDone', () async {
      var calls = 0;
      await commitOrQueue(Future<void>.value(),
          timeout: const Duration(seconds: 1),
          onQueued: () => calls++,
          onLateDone: () => calls++);
      await Future<void>.delayed(Duration.zero);
      expect(calls, 0);
    });

    test('unavailable thanh RemoteOfflineException', () async {
      await expectLater(
        commitOrQueue(
            Future<void>.error(FirebaseException(
                plugin: 'cloud_firestore', code: 'unavailable')),
            timeout: const Duration(seconds: 1)),
        throwsA(isA<RemoteOfflineException>()),
      );
    });

    test('permission-denied thanh RemotePermissionException', () async {
      await expectLater(
        commitOrQueue(
            Future<void>.error(FirebaseException(
                plugin: 'cloud_firestore', code: 'permission-denied')),
            timeout: const Duration(seconds: 1)),
        throwsA(isA<RemotePermissionException>()),
      );
    });

    test('loi khac giu nguyen', () async {
      await expectLater(
        commitOrQueue(
            Future<void>.error(FirebaseException(
                plugin: 'cloud_firestore', code: 'invalid-argument')),
            timeout: const Duration(seconds: 1)),
        throwsA(isA<FirebaseException>()),
      );
    });
  });
}
