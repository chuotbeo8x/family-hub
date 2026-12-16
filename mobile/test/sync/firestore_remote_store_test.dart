import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/firestore_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/sync/sync_space.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:flutter_test/flutter_test.dart';

import 'remote_store_contract.dart';

class _FakeSettingsFirestore extends Fake implements FirebaseFirestore {
  _FakeSettingsFirestore({
    this.firstError,
    this.throwAlways = false,
  });

  Object? firstError;
  final bool throwAlways;
  final List<Settings> assigned = <Settings>[];

  @override
  set settings(Settings value) {
    if (throwAlways && firstError != null) {
      throw firstError!;
    }
    if (firstError != null) {
      final err = firstError!;
      firstError = null;
      throw err;
    }
    assigned.add(value);
  }
}

class _OfflineTransactionFirestore extends Fake implements FirebaseFirestore {
  _OfflineTransactionFirestore(this._inner);

  final FakeFirebaseFirestore _inner;

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) =>
      _inner.collection(collectionPath);

  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> transactionHandler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) {
    return Future<T>.error(
      FirebaseException(
        plugin: 'cloud_firestore',
        code: 'unavailable',
        message: 'Failed to get document because the client is offline.',
      ),
    );
  }
}

class _RecordingFirestore implements RemoteStore {
  _RecordingFirestore(this._inner);

  final FirestoreRemoteStore _inner;
  final List<List<RemoteOp>> batches = [];

  List<RemoteOp> get allOps => [for (final b in batches) ...b];

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) async {
    await _inner.apply(ops, deviceId: deviceId);
    batches.add(ops);
  }

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) =>
      _inner.watch(collectionPath, filter: filter);

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String collectionPath, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) =>
      _inner.fetchAll(
        collectionPath,
        serverOnly: serverOnly,
        filter: filter,
      );

  @override
  Future<Map<String, dynamic>?> getDoc(String collectionPath, String id) =>
      _inner.getDoc(collectionPath, id);
}

class _FirestoreClanDevice {
  _FirestoreClanDevice(this.id, this.db, {required String fullName}) {
    state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(
      fullName: fullName,
      familyName: 'Nhà $id',
    );
    remote = _RecordingFirestore(FirestoreRemoteStore(db, deviceId: id));
    engine = SyncEngine(
      state: state,
      remote: remote,
      local: store,
      deviceId: id,
      space: SyncSpaceConfig.clan(
        state,
        clanSide: () => state.spaceSettings(AppSpace.clan).clanSide,
      ),
    );
  }

  final String id;
  final FakeFirebaseFirestore db;
  final MemoryKeyValueStore store = MemoryKeyValueStore();
  late final FamilyHubState state;
  late final _RecordingFirestore remote;
  late final SyncEngine engine;

  Future<void> start([String cid = 'C1']) => engine.startSpace(cid);

  Future<void> close() async {
    await engine.stop();
    await state.flushPersistence();
    state.dispose();
  }
}

Future<void> _settleFirestore() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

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
      expect(FirestoreRemoteStore.webSettings.persistenceEnabled, isTrue);
      expect(FirestoreRemoteStore.webMemoryFallbackSettings.persistenceEnabled,
          isFalse);
    });

    test(
        'configureSettings roi ve persistenceEnabled: false tren Web khi gap failed-precondition, unimplemented hoac loi khac',
        () {
      // 1. Mobile (isWeb: false) gan settings thuong
      final mobileDb = _FakeSettingsFirestore();
      FirestoreRemoteStore.configureSettings(mobileDb, isWeb: false);
      expect(mobileDb.assigned, [FirestoreRemoteStore.settings]);

      // 2. Web binh thuong gan webSettings
      final okWebDb = _FakeSettingsFirestore();
      FirestoreRemoteStore.configureSettings(okWebDb, isWeb: true);
      expect(okWebDb.assigned, [FirestoreRemoteStore.webSettings]);

      // 3. Web gap failed-precondition (nhieu tab / IndexedDB bi chan) -> roi ve RAM
      final failedPreconditionDb = _FakeSettingsFirestore(
        firstError: FirebaseException(
          plugin: 'cloud_firestore',
          code: 'failed-precondition',
        ),
      );
      FirestoreRemoteStore.configureSettings(failedPreconditionDb, isWeb: true);
      expect(failedPreconditionDb.assigned, hasLength(1));
      expect(
        failedPreconditionDb.assigned.single.persistenceEnabled,
        isFalse,
      );

      // 4. Web gap unimplemented -> roi ve persistenceEnabled: false
      final unimplementedDb = _FakeSettingsFirestore(
        firstError: FirebaseException(
          plugin: 'cloud_firestore',
          code: 'unimplemented',
        ),
      );
      FirestoreRemoteStore.configureSettings(unimplementedDb, isWeb: true);
      expect(unimplementedDb.assigned, hasLength(1));
      expect(unimplementedDb.assigned.single.persistenceEnabled, isFalse);

      // 5. Web gap ngoai le khac (StateError) -> roi ve persistenceEnabled: false
      final genericErrDb = _FakeSettingsFirestore(
        firstError: StateError('IndexedDB khong kha dung'),
      );
      FirestoreRemoteStore.configureSettings(genericErrDb, isWeb: true);
      expect(genericErrDb.assigned, hasLength(1));
      expect(genericErrDb.assigned.single.persistenceEnabled, isFalse);

      // 6. Neu ca fallback cung nem loi thi van khong vang crash app
      final alwaysThrowDb = _FakeSettingsFirestore(
        firstError: FirebaseException(
          plugin: 'cloud_firestore',
          code: 'failed-precondition',
        ),
        throwAlways: true,
      );
      expect(
        () => FirestoreRemoteStore.configureSettings(alwaysThrowDb, isWeb: true),
        returnsNormally,
      );
      expect(alwaysThrowDb.assigned, isEmpty);

      // 7. Mobile (isWeb: false) loi khong roi sang webMemoryFallbackSettings
      final mobileErrDb = _FakeSettingsFirestore(
        firstError: FirebaseException(
          plugin: 'cloud_firestore',
          code: 'failed-precondition',
        ),
      );
      FirestoreRemoteStore.configureSettings(mobileErrDb, isWeb: false);
      expect(mobileErrDb.assigned, isEmpty);
    });

    test(
        'StrictOnlineRemoteStore.applySingleCreateStrictOnline tạo mới qua transaction, từ chối khi đã tồn tại và báo RemoteOfflineException khi mất mạng',
        () async {
      expect(a, isA<StrictOnlineRemoteStore>());
      final strict = a as StrictOnlineRemoteStore;

      // 1. Khi chưa tồn tại -> tạo thành công kèm _by, _at.
      await strict.applySingleCreateStrictOnline(
        collectionPath: 'users/u1/vaultMeta',
        docId: 'keyBundle',
        data: {'version': 2, 'saltBase64': 'abc'},
        deviceId: 'A',
      );
      await Future<void>.delayed(Duration.zero);

      final created =
          (await db.collection('users/u1/vaultMeta').doc('keyBundle').get())
              .data();
      expect(created, isNotNull);
      expect(created!['version'], 2);
      expect(created['saltBase64'], 'abc');
      expect(created['_by'], 'A');
      expect(created['_at'], isA<Timestamp>());

      // 2. Khi đã tồn tại -> ném RemotePermissionException và KHÔNG ghi đè.
      final b = FirestoreRemoteStore(db, deviceId: 'B');
      await expectLater(
        () => b.applySingleCreateStrictOnline(
          collectionPath: 'users/u1/vaultMeta',
          docId: 'keyBundle',
          data: {'version': 2, 'saltBase64': 'ghi_de'},
          deviceId: 'B',
        ),
        throwsA(isA<RemotePermissionException>()),
      );
      final afterCollision =
          (await db.collection('users/u1/vaultMeta').doc('keyBundle').get())
              .data();
      expect(afterCollision!['saltBase64'], 'abc');
      expect(afterCollision['_by'], 'A');

      // 3. Khi transaction báo mất mạng (unavailable) -> ném RemoteOfflineException và không ghi gì.
      final offlineDb = _OfflineTransactionFirestore(db);
      final offlineStore = FirestoreRemoteStore(offlineDb, deviceId: 'C');
      await expectLater(
        () => offlineStore.applySingleCreateStrictOnline(
          collectionPath: 'users/u2/vaultMeta',
          docId: 'keyBundle',
          data: {'version': 2, 'saltBase64': 'offline_write'},
          deviceId: 'C',
        ),
        throwsA(isA<RemoteOfflineException>()),
      );
      final offlineSnap =
          await db.collection('users/u2/vaultMeta').doc('keyBundle').get();
      expect(offlineSnap.exists, isFalse);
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

  group('trackCommit (ghi co theo doi, dung cho bao khan SOS)', () {
    test('server nhan trong han: confirmed true', () async {
      final w = await trackCommit(Future<void>.value(),
          timeout: const Duration(seconds: 1));
      expect(w.confirmed, isTrue);
      await w.serverAck;
    });

    test('qua han: confirmed false, serverAck xong khi server nhan sau do',
        () async {
      final c = Completer<void>();
      var queued = 0;
      var lateDone = 0;
      final w = await trackCommit(c.future,
          timeout: const Duration(milliseconds: 10),
          onQueued: () => queued++,
          onLateDone: () => lateDone++);
      expect(w.confirmed, isFalse);
      expect(queued, 1);
      var acked = false;
      unawaited(w.serverAck.then((_) => acked = true));
      await Future<void>.delayed(Duration.zero);
      expect(acked, isFalse);
      c.complete();
      await Future<void>.delayed(Duration.zero);
      expect(acked, isTrue);
      expect(lateDone, 1);
    });

    test('qua han roi server tu choi: serverAck bao loi chung', () async {
      final c = Completer<void>();
      final late = <Object>[];
      final w = await trackCommit(c.future,
          timeout: const Duration(milliseconds: 10), onLateError: late.add);
      c.completeError(FirebaseException(
          plugin: 'cloud_firestore', code: 'permission-denied'));
      await expectLater(
          w.serverAck, throwsA(isA<RemotePermissionException>()));
      expect(late.single, isA<RemotePermissionException>());
    });

    test('loi trong han: nem loi chung', () async {
      await expectLater(
        trackCommit(
            Future<void>.error(FirebaseException(
                plugin: 'cloud_firestore', code: 'permission-denied')),
            timeout: const Duration(seconds: 1)),
        throwsA(isA<RemotePermissionException>()),
      );
    });
  });

  group('Dong bo Quy ho qua FirestoreRemoteStore (Task 4)', () {
    late FakeFirebaseFirestore db;
    late _FirestoreClanDevice a;
    late _FirestoreClanDevice b;

    setUp(() async {
      db = FakeFirebaseFirestore();
      a = _FirestoreClanDevice('A', db, fullName: 'Thủ quỹ A');
      b = _FirestoreClanDevice('B', db, fullName: 'Thủ quỹ B');
      await a.start();
      await b.start();
      await _settleFirestore();
    });

    tearDown(() async {
      await a.close();
      await b.close();
    });

    test(
        'dong bo 2 may, xac nhan khoan cho, upsertOnly va bao ve confirmed/amount',
        () async {
      final c = a.state.createFundCampaign(title: 'Giỗ tổ 2027')!;
      await a.engine.flush();
      await _settleFirestore();
      expect(b.state.fundCampaignById(c.id), isNotNull);

      final eA = a.state.recordFundContribution(
        campaignId: c.id,
        personName: 'Bác Cả',
        personId: 'p_ca',
        amount: 300000,
      )!;
      final eB = b.state.recordFundContribution(
        campaignId: c.id,
        personName: 'Cô Lan',
        personId: 'p_lan',
        amount: 500000,
        note: 'Tôi đã chuyển khoản',
        byTransfer: true,
      )!;
      expect(eA.confirmed, isTrue);
      expect(eB.confirmed, isFalse);

      await a.engine.flush();
      await b.engine.flush();
      await _settleFirestore();

      expect(a.state.fundEntriesFor(c.id), hasLength(2));
      expect(b.state.fundEntriesFor(c.id), hasLength(2));
      expect(a.state.fundTotals(c.id).collected, 300000);
      expect(a.state.fundTotals(c.id).pending, 500000);
      expect(b.state.fundTotals(c.id).collected, 300000);
      expect(b.state.fundTotals(c.id).pending, 500000);

      // Xác nhận khoản chờ từ máy A -> máy B nhận confirmed == true & confirmedBy.
      expect(a.state.confirmFundEntry(eB.id), isTrue);
      await a.engine.flush();
      await _settleFirestore();

      final confirmedOnB = b.state.fundEntryById(eB.id)!;
      expect(confirmedOnB.confirmed, isTrue);
      expect(confirmedOnB.confirmedBy, 'Thủ quỹ A');
      expect(b.state.fundTotals(c.id).collected, 800000);
      expect(b.state.fundTotals(c.id).pending, 0);

      // Ghi thẳng lên Firestore nhằm đổi amount và lật confirmed: true -> false:
      // cả 2 máy phải giữ nguyên amount gốc và confirmed == true.
      final rogue = FirestoreRemoteStore(db, deviceId: 'ROGUE');
      await rogue.apply([
        UpsertOp('clans/C1/fundEntries', eB.id, {
          ...eB.toJson(),
          'amount': 9999999,
          'personName': 'Kẻ gian',
          'confirmed': false,
          'confirmedBy': '',
        }),
      ], deviceId: 'ROGUE');
      await _settleFirestore();

      for (final dev in [a, b]) {
        final onDev = dev.state.fundEntryById(eB.id)!;
        expect(onDev.amount, 500000, reason: dev.id);
        expect(onDev.personName, 'Cô Lan', reason: dev.id);
        expect(onDev.confirmed, isTrue, reason: dev.id);
        expect(onDev.confirmedBy, 'Thủ quỹ A', reason: dev.id);
        expect(dev.state.fundTotals(c.id).collected, 800000, reason: dev.id);
      }

      // upsertOnly: xoá thẳng trên Firestore không làm mất bút toán trên máy;
      // hai máy không bao giờ gửi DeleteOp trên fundEntries.
      await rogue.apply([
        DeleteOp('clans/C1/fundEntries', eA.id),
      ], deviceId: 'ROGUE');
      await _settleFirestore();

      expect(a.state.fundEntryById(eA.id), isNotNull);
      expect(b.state.fundEntryById(eA.id), isNotNull);
      final deleteOps = [
        ...a.remote.allOps,
        ...b.remote.allOps,
      ].whereType<DeleteOp>().where((op) => op.path.endsWith('/fundEntries'));
      expect(deleteOps, isEmpty);
    });
  });

  group('Dong bo Gia pha 2 may qua FirestoreRemoteStore (Task 5)', () {
    late FakeFirebaseFirestore db;
    late _FirestoreClanDevice a;
    late _FirestoreClanDevice b;

    ClanMember member(
      String id,
      String name, {
      String relation = 'Thành viên',
      String branch = 'Chi 1',
      int generation = 2,
      int? birthYear,
      String? parentId,
      String? spouseId,
      String side = 'PATERNAL',
      String gender = 'male',
    }) =>
        ClanMember(
          id: id,
          name: name,
          relation: relation,
          branch: branch,
          generation: generation,
          birthYear: birthYear,
          parentId: parentId,
          spouseId: spouseId,
          side: side,
          gender: gender,
        );

    setUp(() async {
      db = FakeFirebaseFirestore();
      a = _FirestoreClanDevice('A', db, fullName: 'Thư ký A');
      b = _FirestoreClanDevice('B', db, fullName: 'Thư ký B');
      await a.start();
      await b.start();
      await _settleFirestore();
    });

    tearDown(() async {
      await a.close();
      await b.close();
    });

    test(
        'dong bo clanPersons/clanEdges, giu nhanh ngoai o may va cascade xoa nguoi',
        () async {
      a.state.genealogy.addMember(member(
        'p_root',
        'Cụ Khởi Tổ',
        relation: 'Cụ tổ',
        branch: 'Đại Tôn',
        generation: 1,
        birthYear: 1900,
      ));
      a.state.genealogy.addMember(member(
        'p_x',
        'Ông X',
        relation: 'Con trưởng',
        branch: 'Chi 1',
        generation: 2,
        birthYear: 1930,
        parentId: 'p_root',
      ));
      a.state.genealogy.addMember(member(
        'p_sp',
        'Bà X',
        relation: 'Vợ',
        branch: 'Chi 1',
        generation: 2,
        spouseId: 'p_x',
        side: 'SPOUSE',
        gender: 'female',
      ));
      a.state.genealogy.addMember(member(
        'p_child',
        'Cháu Con X',
        relation: 'Con',
        branch: 'Chi 1',
        generation: 3,
        parentId: 'p_x',
      ));
      // Thành viên bên ngoại trên A -> không được gửi lên Firestore.
      a.state.genealogy.addMember(member(
        'p_mat_a',
        'Ông Ngoại A',
        relation: 'Ông ngoại',
        branch: 'Bên Ngoại',
        generation: 1,
        side: 'MATERNAL',
      ));

      await a.engine.flush();
      await _settleFirestore();

      // Kiểm tra Firestore thật (FakeFirebaseFirestore): có clanPersons/clanEdges,
      // không có childrenIds trên clanPersons, có branchKey, và không có p_mat_a.
      final fsPersons = await db.collection('clans/C1/clanPersons').get();
      final personDocs = {for (final d in fsPersons.docs) d.id: d.data()};
      expect(
        personDocs.keys,
        containsAll(['p_root', 'p_x', 'p_sp', 'p_child']),
      );
      expect(personDocs.keys, isNot(contains('p_mat_a')));
      expect(personDocs['p_root']!.containsKey('childrenIds'), isFalse);
      expect(personDocs['p_x']!['branchKey'], 'chi 1');

      final fsEdges = await db.collection('clans/C1/clanEdges').get();
      final edgeIds = fsEdges.docs.map((d) => d.id).toSet();
      expect(
        edgeIds,
        containsAll(['PC_p_root_p_x', 'PC_p_x_p_child', 'SP_p_sp_p_x']),
      );

      expect(b.state.genealogy.findMember('p_x'), isNotNull);
      expect(b.state.genealogy.findMember('p_mat_a'), isNull);
      expect(b.state.genealogy.findMember('p_root')!.childrenIds, ['p_x']);

      // Hai máy cùng thêm con cho p_root và giữ nhánh ngoại riêng mỗi máy.
      b.state.genealogy.addMember(member(
        'p_mat_b',
        'Bà Ngoại B',
        relation: 'Bà ngoại',
        branch: 'Bên Ngoại',
        generation: 1,
        side: 'MATERNAL',
        gender: 'female',
      ));
      a.state.genealogy.addChildOf(
        a.state.genealogy.findMember('p_root')!,
        id: 'c1',
        name: 'Con 1',
        gender: 'male',
      );
      b.state.genealogy.addChildOf(
        b.state.genealogy.findMember('p_root')!,
        id: 'c2',
        name: 'Con 2',
        gender: 'female',
      );
      await Future.wait([a.engine.flush(), b.engine.flush()]);
      await _settleFirestore();
      await Future.wait([a.engine.flush(), b.engine.flush()]);
      await _settleFirestore();

      expect(
        a.state.genealogy.findMember('p_root')!.childrenIds,
        containsAll(['p_x', 'c1', 'c2']),
      );
      expect(
        b.state.genealogy.findMember('p_root')!.childrenIds,
        containsAll(['p_x', 'c1', 'c2']),
      );
      expect(a.state.genealogy.findMember('p_mat_a'), isNotNull);
      expect(a.state.genealogy.findMember('p_mat_b'), isNull);
      expect(b.state.genealogy.findMember('p_mat_b'), isNotNull);
      expect(b.state.genealogy.findMember('p_mat_a'), isNull);

      // Cascade xoá người: A xoá p_x -> Firestore xoá doc/cạnh, B bỏ p_x và gỡ liên kết.
      a.state.genealogy.removeMember('p_x');
      await a.engine.flush();
      await _settleFirestore();

      expect(b.state.genealogy.findMember('p_x'), isNull);
      expect(b.state.genealogy.findMember('p_child')!.parentId, isNull);
      expect(b.state.genealogy.findMember('p_sp')!.spouseId, isNull);
      expect(
        b.state.genealogy.findMember('p_root')!.childrenIds,
        isNot(contains('p_x')),
      );
      expect(
        b.state.genealogy.edges.any((e) => e.from == 'p_x' || e.to == 'p_x'),
        isFalse,
      );
      expect(
        (await db.collection('clans/C1/clanPersons').doc('p_x').get()).exists,
        isFalse,
      );
      final fsEdgesAfter = await db.collection('clans/C1/clanEdges').get();
      expect(
        fsEdgesAfter.docs
            .any((d) => d.data()['from'] == 'p_x' || d.data()['to'] == 'p_x'),
        isFalse,
      );
    });
  });
}
