import 'dart:async';
import 'dart:typed_data';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_vault_sync_service.dart';
import 'package:family_hub/core/media/cloud_media_service.dart';
import 'package:family_hub/core/media/media_compress_service.dart';
import 'package:family_hub/core/media/media_local_cache.dart';
import 'package:family_hub/core/media/media_refs.dart';
import 'package:family_hub/core/media/media_upload_queue.dart';
import 'package:family_hub/core/media/memory_storage_backend.dart';
import 'package:family_hub/core/notifications/push_token_service.dart';
import 'package:family_hub/core/security/vault_crypto_service.dart';
import 'package:family_hub/core/security/vault_file_store.dart';
import 'package:family_hub/core/security/vault_key_storage.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/firestore_remote_store.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/widgets/sync_conflict_prompter.dart';
import 'package:family_hub/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

Uint8List _samplePng({int width = 64, int height = 64}) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(40, 120, 200));
  return Uint8List.fromList(img.encodePng(image));
}

Future<void> _settleMicrotasks() async {
  for (var i = 0; i < 25; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Future<T> _awaitWidgetFuture<T>(WidgetTester t, Future<T> future) async {
  var done = false;
  late T result;
  Object? error;
  StackTrace? trace;
  future.then((v) {
    result = v;
    done = true;
  }, onError: (Object e, StackTrace st) {
    error = e;
    trace = st;
    done = true;
  });
  for (var i = 0; i < 300 && !done; i++) {
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)));
    await t.pump(const Duration(milliseconds: 20));
  }
  if (!done) fail('Timed out awaiting future in widget test');
  if (error != null) Error.throwWithStackTrace(error!, trace ?? StackTrace.current);
  return result;
}

class _Clock {
  DateTime now = DateTime.utc(2026, 12, 16, 10, 0);
  DateTime call() => now;
}

class _DeleteLogPermissionRemote
    implements
        RemoteStore,
        DeltaRemoteStore,
        ServerReadableRemoteStore,
        TrackedRemoteStore {
  _DeleteLogPermissionRemote(this._inner);

  final MemoryRemoteStore _inner;
  final Set<String> throwPermissionOnGetDocIds = {};
  final Set<String> throwOfflineOnGetDocIds = {};
  final List<String> getDocServerCalls = [];

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) =>
      _inner.apply(ops, deviceId: deviceId);

  @override
  Future<TrackedWrite> applyTracked(
    List<RemoteOp> ops, {
    required String deviceId,
    required Duration timeout,
  }) =>
      _inner.applyTracked(ops, deviceId: deviceId, timeout: timeout);

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String collectionPath, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) =>
      _inner.fetchAll(collectionPath, serverOnly: serverOnly, filter: filter);

  @override
  Future<Map<String, Map<String, dynamic>>> fetchChangedSince(
    String collectionPath, {
    required String? since,
    QueryFilter? filter,
  }) =>
      _inner.fetchChangedSince(collectionPath, since: since, filter: filter);

  @override
  Future<Map<String, dynamic>?> getDoc(String collectionPath, String id) =>
      _inner.getDoc(collectionPath, id);

  @override
  Future<Map<String, dynamic>?> getDocServerOnly(String path, String id) {
    getDocServerCalls.add('$path/$id');
    if (throwOfflineOnGetDocIds.contains(id)) {
      return Future.error(const RemoteOfflineException());
    }
    if (throwPermissionOnGetDocIds.contains(id)) {
      return Future.error(const RemotePermissionException('denied'));
    }
    return _inner.getDocServerOnly(path, id);
  }

  @override
  Future<String?> latestChangeAt(String collectionPath) =>
      _inner.latestChangeAt(collectionPath);

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) =>
      _inner.watch(collectionPath, filter: filter);

  @override
  Stream<List<RemoteChange>> watchChangedSince(
    String collectionPath, {
    required String? since,
    QueryFilter? filter,
  }) =>
      _inner.watchChangedSince(collectionPath, since: since, filter: filter);
}

class _QueuedTimeoutRemote implements RemoteStore, DeltaRemoteStore {
  _QueuedTimeoutRemote(this._inner);

  final MemoryRemoteStore _inner;
  bool queueNextApply = false;
  void Function()? onQueued;

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) async {
    if (queueNextApply) {
      onQueued?.call();
      return;
    }
    await _inner.apply(ops, deviceId: deviceId);
  }

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String collectionPath, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) =>
      _inner.fetchAll(collectionPath, serverOnly: serverOnly, filter: filter);

  @override
  Future<Map<String, Map<String, dynamic>>> fetchChangedSince(
    String collectionPath, {
    required String? since,
    QueryFilter? filter,
  }) =>
      _inner.fetchChangedSince(collectionPath, since: since, filter: filter);

  @override
  Future<Map<String, dynamic>?> getDoc(String collectionPath, String id) =>
      _inner.getDoc(collectionPath, id);

  @override
  Future<String?> latestChangeAt(String collectionPath) =>
      _inner.latestChangeAt(collectionPath);

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) =>
      _inner.watch(collectionPath, filter: filter);

  @override
  Stream<List<RemoteChange>> watchChangedSince(
    String collectionPath, {
    required String? since,
    QueryFilter? filter,
  }) =>
      _inner.watchChangedSince(collectionPath, since: since, filter: filter);
}

class _UnconfirmedTrackedRemote
    implements RemoteStore, TrackedRemoteStore, ServerReadableRemoteStore {
  _UnconfirmedTrackedRemote(this._inner);

  final MemoryRemoteStore _inner;
  bool unconfirmedWrites = false;
  int applyTrackedCalls = 0;

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) =>
      _inner.apply(ops, deviceId: deviceId);

  @override
  Future<TrackedWrite> applyTracked(
    List<RemoteOp> ops, {
    required String deviceId,
    required Duration timeout,
  }) async {
    applyTrackedCalls++;
    if (unconfirmedWrites) {
      final ack = Completer<void>();
      ack.future.ignore();
      ack.completeError(const RemoteOfflineException());
      return TrackedWrite(confirmed: false, serverAck: ack.future);
    }
    return _inner.applyTracked(ops, deviceId: deviceId, timeout: timeout);
  }

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String collectionPath, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) =>
      _inner.fetchAll(collectionPath, serverOnly: serverOnly, filter: filter);

  @override
  Future<Map<String, dynamic>?> getDoc(String collectionPath, String id) =>
      _inner.getDoc(collectionPath, id);

  @override
  Future<Map<String, dynamic>?> getDocServerOnly(String path, String id) =>
      _inner.getDocServerOnly(path, id);

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) =>
      _inner.watch(collectionPath, filter: filter);
}

class _HungRemote implements RemoteStore {
  _HungRemote(this._inner);

  final MemoryRemoteStore _inner;
  bool hangApplies = false;
  final List<Completer<void>> _gates = [];

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) async {
    if (hangApplies) {
      final gate = Completer<void>();
      _gates.add(gate);
      await gate.future;
      return;
    }
    await _inner.apply(ops, deviceId: deviceId);
  }

  void releaseAll() {
    for (final g in _gates) {
      if (!g.isCompleted) g.complete();
    }
    _gates.clear();
  }

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String collectionPath, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) =>
      _inner.fetchAll(collectionPath, serverOnly: serverOnly, filter: filter);

  @override
  Future<Map<String, dynamic>?> getDoc(String collectionPath, String id) =>
      _inner.getDoc(collectionPath, id);

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) =>
      _inner.watch(collectionPath, filter: filter);
}

class _GatedStorageBackend extends MemoryStorageBackend {
  Completer<void>? copyGate;
  Completer<void>? copyStarted;
  Completer<void>? getGate;
  Completer<void>? getStarted;
  Completer<void>? putGate;
  Completer<void>? putStarted;
  final List<String> startedPutPaths = [];

  @override
  Future<void> putBytes(
    String path,
    Uint8List bytes, {
    required String contentType,
  }) async {
    startedPutPaths.add(path);
    putStarted?.complete();
    putStarted = null;
    if (putGate != null) {
      await putGate!.future;
    }
    await super.putBytes(path, bytes, contentType: contentType);
  }

  @override
  Future<void> copy(String fromPath, String toPath) async {
    copyStarted?.complete();
    copyStarted = null;
    if (copyGate != null) {
      await copyGate!.future;
    }
    await super.copy(fromPath, toPath);
  }

  @override
  Future<Uint8List?> getBytes(
    String path, {
    int maxBytes = 15 * 1024 * 1024,
  }) async {
    getStarted?.complete();
    getStarted = null;
    if (getGate != null) {
      await getGate!.future;
    }
    return super.getBytes(path, maxBytes: maxBytes);
  }
}

class _SlowCompressService extends MediaCompressService {
  Completer<void>? compressStarted;
  Completer<void>? compressGate;

  @override
  Future<CompressedImage> compress(
    Uint8List rawBytes, {
    int maxLongEdge = MediaCompressService.defaultMaxLongEdge,
    int quality = MediaCompressService.defaultQuality,
  }) async {
    compressStarted?.complete();
    compressStarted = null;
    if (compressGate != null) {
      await compressGate!.future;
    }
    return super.compress(rawBytes, maxLongEdge: maxLongEdge, quality: quality);
  }
}

void main() {
  test(
      '1. Chuyển nhiều nhà (F1 -> F2 -> F1) giữ nguyên dietTags, careLastContactedIso và careSnoozedUntilIso',
      () async {
    final backend = MemoryBackend();
    final appStore = MemoryKeyValueStore();
    final syncStore = MemoryKeyValueStore();
    final auth = FakeAuthService(
      fakeGoogleEmail: 'w10@example.com',
      fakeGoogleName: 'Nguyễn Minh',
    );
    final state = FamilyHubState(storage: appStore);
    final cloud = await buildCloudServicesWith(
      state: state,
      appStore: appStore,
      syncStore: syncStore,
      auth: auth,
      remoteFactory: (id) => MemoryRemoteStore.client(backend, id),
    );
    addTearDown(() async {
      await cloud.personalSync?.stop();
      await cloud.clanSync?.stop();
      await cloud.sync.stop();
      state.dispose();
    });

    final user = await auth.signInWithGoogle();
    state.completeOnboardingCreateNew(
      fullName: 'Nguyễn Minh',
      familyName: 'Nhà 1',
    );
    final fid1 = await cloud.family.createFamily(user);
    final myPid = state.myPersonId;
    expect(myPid, isNotEmpty);

    state.setDietTags(myPid, ['Ăn chay', 'Ít đường']);
    state.markCareContacted(myPid);
    state.snoozeCarePerson(myPid, days: 4);
    await cloud.sync.flush();
    await _settleMicrotasks();

    final exported = state.exportFamilyData();
    final routes = exported['routes'] as Map<String, dynamic>;
    expect((routes['dietTags'] as Map)[myPid], ['Ăn chay', 'Ít đường']);
    expect((routes['careLastContactedIso'] as Map)[myPid], isA<String>());
    expect((routes['careSnoozedUntilIso'] as Map)[myPid], isA<String>());

    final fid2 = await cloud.family.createAdditionalFamily(user, name: 'Nhà 2');
    expect(fid2, isNot(fid1));
    expect(state.dietTags[myPid], isNull);

    await cloud.family.switchFamily(user, fid1);
    await cloud.sync.flush();
    await _settleMicrotasks();

    expect(state.dietTags[myPid], ['Ăn chay', 'Ít đường']);
    final jsonAfterSwitch = state.toJson();
    expect(
      (jsonAfterSwitch['careLastContactedIso'] as Map)[myPid],
      isA<String>().having((s) => s.isNotEmpty, 'non-empty', isTrue),
    );
    expect(
      (jsonAfterSwitch['careSnoozedUntilIso'] as Map)[myPid],
      isA<String>().having((s) => s.isNotEmpty, 'non-empty', isTrue),
    );

    final checker = MemoryRemoteStore.client(backend, 'chk');
    final remoteDiet = await checker.fetchAll('families/$fid1/dietTags');
    final remoteContacted =
        await checker.fetchAll('families/$fid1/careLastContactedIso');
    final remoteSnoozed =
        await checker.fetchAll('families/$fid1/careSnoozedUntilIso');
    expect(remoteDiet[myPid]?['value'], ['Ăn chay', 'Ít đường']);
    expect(remoteContacted[myPid]?['value'], isA<String>());
    expect(remoteSnoozed[myPid]?['value'], isA<String>());
  });

  test(
      '2. _applyDeleteLog cô lập RemotePermissionException trên filtered route, xử lý mục khác và dời mốc; Offline không dời mốc',
      () async {
    final clock = _Clock();
    final backend = MemoryBackend(clock: clock.call);
    const fid = 'F1';
    final storeA = MemoryKeyValueStore();
    final stateA = FamilyHubState(storage: storeA)
      ..completeOnboardingCreateNew(fullName: 'A', familyName: 'Nhà')
      ..bindCloudIdentity(
        uid: 'uA',
        personId: 'pA',
        level: SpaceAccessLevel.admin,
        familyId: fid,
        cloudLevel: 'admin',
      );
    final engineA = SyncEngine(
      state: stateA,
      remote: MemoryRemoteStore.client(backend, 'A'),
      local: storeA,
      deviceId: 'A',
      clock: clock.call,
    );
    await engineA.start(familyId: fid);
    await _settleMicrotasks();

    stateA.addTask(const HouseholdTask(
      id: 't_del',
      title: 'Việc cần xoá',
      assignee: 'A',
      dueDate: '',
    ));
    stateA.addTask(const HouseholdTask(
      id: 't_off',
      title: 'Việc test offline',
      assignee: 'A',
      dueDate: '',
    ));
    await engineA.flush();

    final writerC = MemoryRemoteStore.client(backend, 'C');
    await writerC.apply([
      const UpsertOp('families/$fid/directMessages', 'dm_mine', {
        'id': 'dm_mine',
        'channel': 'direct',
        'senderPersonId': 'pB',
        'senderName': 'B',
        'participantIds': ['pB', 'pA'],
        'body': 'Chào A',
        'time': '10:00',
      }),
      const UpsertOp('families/$fid/directMessages', 'dm_off', {
        'id': 'dm_off',
        'channel': 'direct',
        'senderPersonId': 'pB',
        'senderName': 'B',
        'participantIds': ['pB', 'pA'],
        'body': 'Chờ offline',
        'time': '10:00',
      }),
      const UpsertOp('families/$fid/directMessages', 'dm_other', {
        'id': 'dm_other',
        'channel': 'direct',
        'senderPersonId': 'pC',
        'senderName': 'C',
        'participantIds': ['pC', 'pA'],
        'body': 'Tin người khác',
        'time': '10:01',
      }),
    ], deviceId: 'C');
    await _settleMicrotasks();

    // Thiết lập máy B: có dm_mine và t_del trong shadow, KHÔNG có dm_other.
    final storeB = MemoryKeyValueStore();
    final stateB = FamilyHubState(storage: storeB)
      ..completeOnboardingCreateNew(fullName: 'B', familyName: 'Nhà')
      ..bindCloudIdentity(
        uid: 'uB',
        personId: 'pB',
        level: SpaceAccessLevel.member,
        familyId: fid,
        cloudLevel: 'member',
      );
    final innerB = MemoryRemoteStore.client(backend, 'B');
    final remoteB = _DeleteLogPermissionRemote(innerB);
    final engineB = SyncEngine(
      state: stateB,
      remote: remoteB,
      local: storeB,
      deviceId: 'B',
      clock: clock.call,
    );
    addTearDown(() async {
      await engineA.stop();
      await engineB.stop();
      stateA.dispose();
      stateB.dispose();
    });

    await engineB.start(familyId: fid);
    await _settleMicrotasks();
    // Mở lại để bật _marks và lắng nghe watchChangedSince cho syncDeletes.
    await engineB.stop();
    clock.now = clock.now.add(const Duration(minutes: 2));
    await engineB.start(familyId: fid);
    await _settleMicrotasks();

    expect(
      stateB.messagesForChannel(MessageChannelType.direct).any((m) => m.id == 'dm_mine'),
      isTrue,
    );
    expect(
      stateB.messagesForChannel(MessageChannelType.direct).any((m) => m.id == 'dm_other'),
      isFalse,
    );
    expect(stateB.tasks.any((t) => t.id == 't_del'), isTrue);

    remoteB.getDocServerCalls.clear();
    remoteB.throwPermissionOnGetDocIds.add('dm_mine');

    clock.now = clock.now.add(const Duration(minutes: 1));
    await writerC.apply([
      const UpsertOp('families/$fid/syncDeletes', 'directMessages~dm_other', {
        'coll': 'directMessages',
        'docId': 'dm_other',
      }),
      const UpsertOp('families/$fid/syncDeletes', 'directMessages~dm_mine', {
        'coll': 'directMessages',
        'docId': 'dm_mine',
      }),
      const DeleteOp('families/$fid/tasks', 't_del'),
      const UpsertOp('families/$fid/syncDeletes', 'tasks~t_del', {
        'coll': 'tasks',
        'docId': 't_del',
      }),
    ], deviceId: 'C');
    await _settleMicrotasks();

    // Không hỏi getDocServerOnly cho dm_other không nằm trong shadow; dm_mine và t_del đều xoá sạch.
    expect(
      remoteB.getDocServerCalls,
      isNot(contains('families/$fid/directMessages/dm_other')),
    );
    expect(
      stateB
          .messagesForChannel(MessageChannelType.direct)
          .any((m) => m.id == 'dm_mine'),
      isFalse,
    );
    expect(stateB.tasks.any((t) => t.id == 't_del'), isFalse);
    final marksAfterOk = await storeB.readJson('sync_marks_$fid');
    expect(marksAfterOk?['deletes'], isNotNull);
    final prevDeletesMark = marksAfterOk!['deletes'] as String;

    // Lỗi offline giữa lô: mục kiểm được vẫn áp, mốc deletes KHÔNG dời thêm.
    remoteB.throwOfflineOnGetDocIds.add('dm_off');
    clock.now = clock.now.add(const Duration(minutes: 1));
    await writerC.apply([
      const DeleteOp('families/$fid/tasks', 't_off'),
      const UpsertOp('families/$fid/syncDeletes', 'tasks~t_off', {
        'coll': 'tasks',
        'docId': 't_off',
      }),
      const UpsertOp('families/$fid/syncDeletes', 'directMessages~dm_off', {
        'coll': 'directMessages',
        'docId': 'dm_off',
      }),
    ], deviceId: 'C');
    await _settleMicrotasks();

    expect(stateB.tasks.any((t) => t.id == 't_off'), isFalse);
    expect(
      stateB.messagesForChannel(MessageChannelType.direct).any((m) => m.id == 'dm_off'),
      isTrue,
    );
    final marksAfterOffline = await storeB.readJson('sync_marks_$fid');
    expect(marksAfterOffline?['deletes'], prevDeletesMark);
  });

  test(
      '3. reportLateError khôi phục shadow về bản đã xác nhận, xoá sync_marks và giữ nguyên dữ liệu sửa offline qua full pull',
      () async {
    final clock = _Clock();
    final backend = MemoryBackend(clock: clock.call);
    const fid = 'F1';
    final store = MemoryKeyValueStore();
    var state = FamilyHubState(storage: store)
      ..completeOnboardingCreateNew(fullName: 'An', familyName: 'Nhà An');
    final inner = MemoryRemoteStore.client(backend, 'A');
    var remote = _QueuedTimeoutRemote(inner);
    var engine = SyncEngine(
      state: state,
      remote: remote,
      local: store,
      deviceId: 'A',
      clock: clock.call,
    );
    remote.onQueued = engine.reportQueued;

    await engine.start(familyId: fid);
    await _settleMicrotasks();
    state.addTask(const HouseholdTask(
      id: 't1',
      title: 'Bản gốc',
      assignee: 'An',
      dueDate: '',
    ));
    await engine.flush();
    await _settleMicrotasks();
    expect(await store.readJson('sync_marks_$fid'), isNotNull);

    // Chỉnh t1 và thêm t_new khi offline timeout (queued) -> shadow đĩa giữ bản gốc.
    remote.queueNextApply = true;
    state.updateTask(const HouseholdTask(
      id: 't1',
      title: 'Bản đã sửa chờ mạng',
      assignee: 'An',
      dueDate: '',
    ));
    state.addTask(const HouseholdTask(
      id: 't_new',
      title: 'Việc mới chờ mạng',
      assignee: 'An',
      dueDate: '',
    ));
    await engine.flush();
    await _settleMicrotasks();

    expect(engine.status.value, SyncStatus.offline);
    final persistedShadow = await store.readJson('sync_shadow_$fid');
    final shadowTasks = persistedShadow?['tasks'] as List<dynamic>;
    expect(
      shadowTasks.any((t) => (t as Map)['id'] == 't_new'),
      isFalse,
    );
    expect(
      shadowTasks.singleWhere((t) => (t as Map)['id'] == 't1')['title'],
      'Bản gốc',
    );

    // Server từ chối lô đã xếp hàng -> rollback shadow + xoá sync_marks.
    engine.reportLateError(const RemotePermissionException('denied'));
    await _settleMicrotasks();

    expect(engine.status.value, SyncStatus.error);
    expect(await store.readJson('sync_marks_$fid'), isNull);

    await engine.stop();
    state.dispose();

    // Mở lại app với full pull: dữ liệu sửa/thêm trên máy vẫn còn nguyên và đẩy lại thành công.
    clock.now = clock.now.add(const Duration(minutes: 5));
    state = FamilyHubState(storage: store);
    await state.loadFromStorage();
    remote = _QueuedTimeoutRemote(MemoryRemoteStore.client(backend, 'A'));
    engine = SyncEngine(
      state: state,
      remote: remote,
      local: store,
      deviceId: 'A',
      clock: clock.call,
    );
    await engine.start(familyId: fid);
    await _settleMicrotasks();

    addTearDown(() async {
      await engine.stop();
      state.dispose();
    });

    expect(
      state.tasks.singleWhere((t) => t.id == 't1').title,
      'Bản đã sửa chờ mạng',
    );
    expect(state.tasks.any((t) => t.id == 't_new'), isTrue);
    final serverTasks = await inner.fetchAll('families/$fid/tasks');
    expect(serverTasks.keys, containsAll(['t1', 't_new']));
    expect(serverTasks['t1']?['title'], 'Bản đã sửa chờ mạng');
  });

  test(
      '4. buildCloudServicesWith cấp RemoteStore riêng cho các dịch vụ phụ nên không ảnh hưởng SyncEngine nhà/họ',
      () async {
    final appStore = MemoryKeyValueStore();
    final syncStore = MemoryKeyValueStore();
    final auth = FakeAuthService();
    final state = FamilyHubState(storage: appStore);
    final fakeFirestore = FakeFirebaseFirestore();
    final createdRemotes = <FirestoreRemoteStore>[];

    final cloud = await buildCloudServicesWith(
      state: state,
      appStore: appStore,
      syncStore: syncStore,
      auth: auth,
      pushAdapter: MemoryPushMessagingAdapter(),
      remoteFactory: (deviceId) {
        final store = FirestoreRemoteStore(fakeFirestore, deviceId: deviceId);
        createdRemotes.add(store);
        return store;
      },
    );
    addTearDown(() async {
      await cloud.push?.dispose();
      await cloud.personalSync?.stop();
      await cloud.clanSync?.stop();
      await cloud.sync.stop();
      state.dispose();
    });

    // 3 engine + familyService + clanService + vault + aux + webSession = 8 instances riêng.
    expect(createdRemotes.toSet(), hasLength(8));
    final hooked = createdRemotes.where((r) => r.onLateError != null).toList();
    expect(hooked, hasLength(3));
    expect(createdRemotes.where((r) => r.onQueued != null), hasLength(3));
    expect(createdRemotes.where((r) => r.onLateDone != null), hasLength(3));

    // Giả lập toàn bộ các store không gắn engine nhận onLateError/onQueued (đều null -> không ảnh hưởng SyncEngine).
    await cloud.sync.start(familyId: 'F_ISO');
    expect(cloud.sync.status.value, SyncStatus.synced);
    for (final unhooked in createdRemotes.where((r) => r.onLateError == null)) {
      unhooked.onQueued?.call();
      unhooked.onLateError?.call(const RemotePermissionException('vault err'));
    }
    expect(cloud.sync.status.value, SyncStatus.synced);
    expect(cloud.sync.lastError, isNull);
  });

  test(
      '5. CloudVaultSyncService dùng TrackedRemoteStore xác nhận online cho push/delete/changePassphrase/resetPassphrase',
      () async {
    final backend = MemoryBackend();
    final storage = MemoryStorageBackend();
    final inner = MemoryRemoteStore.client(backend, 'dev_V');
    final trackedRemote = _UnconfirmedTrackedRemote(inner);
    final appStore = MemoryKeyValueStore();
    final syncStore = MemoryKeyValueStore();
    final crypto = VaultCryptoService(
      keyStorage: MemoryVaultKeyStorage(),
      fileStore: MemoryVaultFileStore(),
    );
    final state = FamilyHubState(storage: appStore, cryptoService: crypto)
      ..completeOnboardingCreateNew(fullName: 'An', familyName: 'Nhà An');
    final vaultSync = CloudVaultSyncService(
      remote: trackedRemote,
      storage: storage,
      state: state,
      local: syncStore,
      deviceId: 'dev_V',
      pbkdf2Iterations: 1000,
    );
    addTearDown(() async {
      await vaultSync.stop();
      state.dispose();
    });

    final recCode = await vaultSync.enableSync(
      uid: 'uid_v5',
      vaultPassphrase: 'MatKhauAnToan1!',
    );
    final enc = await crypto.encryptBytesAndStore(
      _samplePng(width: 24, height: 24),
      'v5',
      docId: 'd_v5',
    );
    final doc = VaultDocument(
      id: 'd_v5',
      title: 'Hộ chiếu',
      type: 'CCCD',
      encryptedSize: '1 ảnh',
      updatedAt: '16/12/2026',
      encryptedFilePath: enc.encryptedFilePath,
      ivBase64: enc.ivBase64,
    );
    state.addVaultDocument(doc);
    await _settleMicrotasks();
    expect(vaultSync.status.value, VaultSyncStatus.synced);
    expect(storage.paths.where((p) => p.contains('/d_v5/')), hasLength(1));

    // Khi Firestore timeout -> confirmed=false -> phải ghi pendingPushIds & offline.
    trackedRemote.unconfirmedWrites = true;
    state.updateVaultDocument(doc.copyWith(title: 'Sửa timeout'));
    await _settleMicrotasks();
    expect(vaultSync.status.value, VaultSyncStatus.offline);

    // Có mạng lại -> flushPending trước khi thử delete timeout.
    trackedRemote.unconfirmedWrites = false;
    await vaultSync.flushPending(uid: 'uid_v5');
    expect(vaultSync.status.value, VaultSyncStatus.synced);

    // Xoá khi applyTracked unconfirmed -> giữ nguyên Storage blob, không coi là tombstoneWritten!
    trackedRemote.unconfirmedWrites = true;
    await state.removeVaultDocument('d_v5');
    await _settleMicrotasks();
    expect(vaultSync.status.value, VaultSyncStatus.offline);
    expect(storage.paths.where((p) => p.contains('/d_v5/')), hasLength(1));

    // changePassphrase & resetPassphraseWithRecoveryCode timeout -> ném RemoteOfflineException & đặt status offline.
    await expectLater(
      () => vaultSync.changePassphrase(
        uid: 'uid_v5',
        currentPassphraseOrRecovery: 'MatKhauAnToan1!',
        newPassphrase: 'MatKhauMoi2!',
      ),
      throwsA(isA<RemoteOfflineException>()),
    );
    expect(vaultSync.status.value, VaultSyncStatus.offline);

    await expectLater(
      () => vaultSync.resetPassphraseWithRecoveryCode(
        uid: 'uid_v5',
        recoveryCode: recCode,
        newPassphrase: 'MatKhauMoi3!',
      ),
      throwsA(isA<RemoteOfflineException>()),
    );
    expect(vaultSync.status.value, VaultSyncStatus.offline);

    trackedRemote.unconfirmedWrites = false;
    await vaultSync.flushPending(uid: 'uid_v5');
    expect(storage.paths.where((p) => p.contains('/d_v5/')), isEmpty);
  });

  test(
      '6. CloudVaultSyncService cô lập doc lỗi giải mã trong pullAll & watch; changePassphrase/resetPassphrase khởi động pull & watch',
      () async {
    final backend = MemoryBackend();
    final storage = MemoryStorageBackend();
    const uid = 'uid_v6';

    final storeA = MemoryKeyValueStore();
    final syncStoreA = MemoryKeyValueStore();
    final stateA = FamilyHubState(
      storage: storeA,
      cryptoService: VaultCryptoService(
        keyStorage: MemoryVaultKeyStorage(),
        fileStore: MemoryVaultFileStore(),
      ),
    )..completeOnboardingCreateNew(fullName: 'A', familyName: 'Nhà');
    final vaultA = CloudVaultSyncService(
      remote: MemoryRemoteStore.client(backend, 'A'),
      storage: storage,
      state: stateA,
      local: syncStoreA,
      deviceId: 'A',
      pbkdf2Iterations: 1000,
    );
    final rec = await vaultA.enableSync(
      uid: uid,
      vaultPassphrase: 'PassWordVault6!',
    );
    stateA.addVaultDocument(const VaultDocument(
      id: 'd_ok',
      title: 'Hợp lệ',
      type: 'CCCD',
      encryptedSize: '0 ảnh',
      updatedAt: '16/12/2026',
    ));
    await _settleMicrotasks();

    // Ghi 1 bản bị hỏng mã hoá trực tiếp trên server.
    final rogue = MemoryRemoteStore.client(backend, 'ROGUE');
    await rogue.apply([
      UpsertOp(CloudVaultSyncService.vaultDocsCollection(uid), 'd_bad', {
        'id': 'd_bad',
        'version': 2,
        'updatedAtIso': '2026-12-16T10:05:00.000Z',
        'deleted': false,
        'envelopeIvBase64': 'AAAAAAAAAAAAAAAA',
        'envelopeCipherBase64': 'AAAA',
        'envelopeTagBase64': 'AAAAAAAAAAAAAAAAAAAAAA==',
      }),
    ], deviceId: 'ROGUE');

    final storeB = MemoryKeyValueStore();
    final syncStoreB = MemoryKeyValueStore();
    final stateB = FamilyHubState(
      storage: storeB,
      cryptoService: VaultCryptoService(
        keyStorage: MemoryVaultKeyStorage(),
        fileStore: MemoryVaultFileStore(),
      ),
    )..completeOnboardingCreateNew(fullName: 'B', familyName: 'Nhà B');
    final vaultB = CloudVaultSyncService(
      remote: MemoryRemoteStore.client(backend, 'B'),
      storage: storage,
      state: stateB,
      local: syncStoreB,
      deviceId: 'B',
      pbkdf2Iterations: 1000,
    );
    addTearDown(() async {
      await vaultA.stop();
      await vaultB.stop();
      stateA.dispose();
      stateB.dispose();
    });

    // Bắt đầu từ needsUnlock -> đổi mật khẩu bằng mã dự phòng -> phải tự kéo d_ok và bật watch dù d_bad lỗi.
    await vaultB.refreshAndSyncOnLaunch(uid: uid);
    expect(vaultB.status.value, VaultSyncStatus.needsUnlock);

    await vaultB.changePassphrase(
      uid: uid,
      currentPassphraseOrRecovery: rec,
      newPassphrase: 'NewPassVault6!',
    );
    expect(stateB.vaultDocs.any((d) => d.id == 'd_ok'), isTrue);
    expect(vaultB.status.value, VaultSyncStatus.error); // vì có d_bad

    // Watch vẫn hoạt động và đồng bộ được giấy tờ mới từ máy A, kể cả cùng lô với 1 bản hỏng khác.
    stateA.addVaultDocument(const VaultDocument(
      id: 'd_watch_ok',
      title: 'Qua watch',
      type: 'Khác',
      encryptedSize: '0 ảnh',
      updatedAt: '16/12/2026',
    ));
    await rogue.apply([
      UpsertOp(CloudVaultSyncService.vaultDocsCollection(uid), 'd_bad_2', {
        'id': 'd_bad_2',
        'version': 2,
        'updatedAtIso': '2026-12-16T10:06:00.000Z',
        'deleted': false,
        'envelopeIvBase64': 'AAAAAAAAAAAAAAAA',
        'envelopeCipherBase64': 'BBBB',
        'envelopeTagBase64': 'AAAAAAAAAAAAAAAAAAAAAA==',
      }),
    ], deviceId: 'ROGUE');
    await _settleMicrotasks();
    expect(stateB.vaultDocs.any((d) => d.id == 'd_watch_ok'), isTrue);

    // Khi d_bad và d_bad_2 được dọn -> resetPassphraseWithRecoveryCode trên máy sạch B2 đạt synced.
    await rogue.apply([
      DeleteOp(CloudVaultSyncService.vaultDocsCollection(uid), 'd_bad'),
      DeleteOp(CloudVaultSyncService.vaultDocsCollection(uid), 'd_bad_2'),
    ], deviceId: 'ROGUE');
    final storeB2 = MemoryKeyValueStore();
    final stateB2 = FamilyHubState(
      storage: storeB2,
      cryptoService: VaultCryptoService(
        keyStorage: MemoryVaultKeyStorage(),
        fileStore: MemoryVaultFileStore(),
      ),
    )..completeOnboardingCreateNew(fullName: 'B2', familyName: 'Nhà B2');
    final vaultB2 = CloudVaultSyncService(
      remote: MemoryRemoteStore.client(backend, 'B2'),
      storage: storage,
      state: stateB2,
      local: MemoryKeyValueStore(),
      deviceId: 'B2',
      pbkdf2Iterations: 1000,
    );
    addTearDown(() async {
      await vaultB2.stop();
      stateB2.dispose();
    });
    await vaultB2.resetPassphraseWithRecoveryCode(
      uid: uid,
      recoveryCode: rec,
      newPassphrase: 'ResetPassVault6!',
    );
    expect(vaultB2.status.value, VaultSyncStatus.synced);
    expect(stateB2.vaultDocs.map((d) => d.id), containsAll(['d_ok', 'd_watch_ok']));
  });

  testWidgets(
      '7. promoteLocalMediaForBoundSpaces bỏ qua người chỉ thuộc dòng họ và không ghi lệch khi đổi không gian giữa chừng; _flushMediaIfReady kiểm tra đúng spaceId',
      (t) async {
    final appStore = MemoryKeyValueStore();
    final syncStore = MemoryKeyValueStore();
    final storage = _GatedStorageBackend();
    final cache = MemoryMediaLocalCache();
    final queue = MediaUploadQueue(store: syncStore);
    final media = CloudMediaService(
      storage: storage,
      cache: cache,
      queue: queue,
    );
    final state = FamilyHubState(storage: appStore);
    addTearDown(state.dispose);

    state.completeOnboardingCreateNew(fullName: 'An', familyName: 'Nhà 1');
    final clanOnlyBytes = _samplePng(width: 24, height: 24);
    final compressed = await const MediaCompressService().compress(clanOnlyBytes);
    await cache.writeBytes('clan_only_m', compressed.bytes);

    // Đưa một người CHỈ thuộc dòng họ vào _persons (giống sync người dòng họ) nhưng không thuộc thành viên Gia đình.
    state.syncPersonFields(
      personId: 'p_clan_only',
      fullName: 'Bác Ba',
      avatarPath: 'local_media:clan_only_m',
      syncGenealogy: false,
    );

    state.bindCloudIdentity(
      uid: 'u1',
      personId: state.myPersonId,
      level: SpaceAccessLevel.admin,
      familyId: 'FAM_1',
      cloudLevel: 'admin',
    );
    await _awaitWidgetFuture(t, state.promoteLocalMediaForBoundSpaces(media));
    // Ảnh của người chỉ thuộc dòng họ tuyệt đối không được tải lên families/FAM_1.
    expect(
      storage.paths.where((p) => p.contains('/p_clan_only/')),
      isEmpty,
    );
    expect(
      state.personForId('p_clan_only')?.avatarPath,
      'local_media:clan_only_m',
    );

    // (a) unbindCloudIdentity() giữa chừng khi đang promoteLocalMediaForBoundSpaces không ghi lệch families/FAM_1.
    await _awaitWidgetFuture(t, cache.writeBytes('fam_race_1', compressed.bytes));
    await _awaitWidgetFuture(t, cache.writeBytes('fam_race_2', compressed.bytes));
    state.addHeritageArticle(const HeritageArticle(
      id: 'her_race_1',
      title: 'Gia phong 1',
      category: 'Gia phong',
      author: 'An',
      summary: 'S',
      content: 'C',
      updatedAt: '16/12/2026',
      imagePath: 'local_media:fam_race_1',
      spaceOwner: AppSpace.family,
    ));
    state.addHeritageArticle(const HeritageArticle(
      id: 'her_race_2',
      title: 'Gia phong 2',
      category: 'Gia phong',
      author: 'An',
      summary: 'S',
      content: 'C',
      updatedAt: '16/12/2026',
      imagePath: 'local_media:fam_race_2',
      spaceOwner: AppSpace.family,
    ));
    storage.startedPutPaths.clear();
    final putStarted = Completer<void>();
    final putGate = Completer<void>();
    storage.putStarted = putStarted;
    storage.putGate = putGate;
    final promoteFuture = state.promoteLocalMediaForBoundSpaces(media);
    await _awaitWidgetFuture(t, putStarted.future);
    state.unbindCloudIdentity();
    putGate.complete();
    storage.putGate = null;
    await _awaitWidgetFuture(t, promoteFuture);
    expect(
      state.heritageArticles.firstWhere((a) => a.id == 'her_race_1').imagePath,
      'local_media:fam_race_1',
    );
    expect(
      state.heritageArticles.firstWhere((a) => a.id == 'her_race_2').imagePath,
      'local_media:fam_race_2',
    );
    expect(storage.startedPutPaths, hasLength(1));
    final skippedId =
        storage.startedPutPaths.single.contains('/her_race_2/')
            ? 'her_race_1'
            : 'her_race_2';
    expect(
      storage.paths.where((p) => p.contains('/$skippedId/')),
      isEmpty,
    );

    // (b) clearClanData() + unbindCloudClanIdentity() giữa chừng reviewScholarship (_copyScholarshipPhotoToAward) không ghi đè ảnh giải thưởng họ cũ.
    state.mediaService = media;
    state.bindCloudClan(
      uid: 'u1',
      clanId: 'CLAN_1',
      personId: state.myPersonId,
      level: SpaceAccessLevel.admin,
      duties: [ClanDuty.scholarship.name],
      memberName: 'An',
    );
    state.openScholarshipRoundForTest();
    final subPhotoRef = await _awaitWidgetFuture(
      t,
      media.stageImage(
        rawBytes: clanOnlyBytes,
        spaceScope: 'clan',
        spaceId: 'CLAN_1',
        category: 'scholarship_sub',
        recordId: 'sub_race',
        fieldName: 'photoPath',
      ),
    );
    final sub = state.submitScholarship(
      studentName: 'An',
      personId: state.myPersonId,
      achievement: 'Học sinh giỏi',
      photoPath: subPhotoRef,
    );
    expect(sub, isNotNull);
    final copyStarted = Completer<void>();
    final copyGate = Completer<void>();
    storage.copyStarted = copyStarted;
    storage.copyGate = copyGate;
    expect(
      state.reviewScholarship(sub!.id, approve: true, reward: 500000),
      isTrue,
    );
    await _awaitWidgetFuture(t, copyStarted.future);
    state.clearClanData();
    state.unbindCloudClanIdentity();
    copyGate.complete();
    storage.copyGate = null;
    for (var i = 0; i < 4; i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)));
      await t.pump(const Duration(milliseconds: 20));
    }
    expect(state.scholarshipAwards, isEmpty);
    expect(state.isClanCloudBound, isFalse);

    // _flushMediaIfReady phải bỏ qua task của spaceId cũ sau khi đổi sang FAM_2.
    final backend = MemoryBackend();
    final auth = FakeAuthService();
    final user = await _awaitWidgetFuture(t, auth.signInWithGoogle());
    final stateApp = FamilyHubState(storage: MemoryKeyValueStore());
    final cloud = await _awaitWidgetFuture(
      t,
      buildCloudServicesWith(
        state: stateApp,
        appStore: MemoryKeyValueStore(),
        syncStore: MemoryKeyValueStore(),
        auth: auth,
        storageBackend: storage,
        mediaCache: cache,
        remoteFactory: (id) => MemoryRemoteStore.client(backend, id),
      ),
    );
    addTearDown(() async {
      await _awaitWidgetFuture(t, cloud.sync.stop());
      stateApp.dispose();
    });

    stateApp.completeOnboardingCreateNew(fullName: 'An', familyName: 'Nhà A');
    final fam1 = await _awaitWidgetFuture(t, cloud.family.createFamily(user));
    final fam2 = await _awaitWidgetFuture(
      t,
      cloud.family.createAdditionalFamily(user, name: 'Nhà B'),
    );
    expect(stateApp.cloudFamilyId, fam2);

    const artId = 'her_shared';
    stateApp.addHeritageArticle(const HeritageArticle(
      id: artId,
      title: 'Gia phả',
      category: 'Gia phong',
      author: 'An',
      summary: 'S',
      content: 'C',
      updatedAt: '16/12/2026',
      imagePath: 'local_media:old_task_id',
      spaceOwner: AppSpace.family,
    ));

    // Xếp hàng 1 task mồ côi của fam1 (không còn là active space!).
    await _awaitWidgetFuture(
      t,
      cache.writeBytes(
        'families/$fam1/media/heritage/$artId/old_task_id.jpg',
        compressed.bytes,
      ),
    );
    await _awaitWidgetFuture(
      t,
      cloud.media!.queue.enqueue(MediaUploadTask(
        mediaId: 'old_task_id',
        spaceScope: 'family',
        spaceId: fam1,
        storagePath: 'families/$fam1/media/heritage/$artId/old_task_id.jpg',
        recordCollection: 'heritage',
        recordId: artId,
        fieldName: 'imagePath',
        createdAtIso: DateTime.now().toUtc().toIso8601String(),
      )),
    );

    await t.pumpWidget(FamilyHubApp(initialState: stateApp, cloud: cloud));
    for (var i = 0; i < 6; i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await t.pump(const Duration(milliseconds: 20));
    }
    // Task của fam1 upload xong lúc đang ở fam2 -> tuyệt đối KHÔNG ghi đè ảnh fam2!
    expect(
      stateApp.heritageArticles.firstWhere((a) => a.id == artId).imagePath,
      'local_media:old_task_id',
    );
    await t.pumpWidget(const SizedBox.shrink());
  });

  test(
      '8. CloudMediaService: clearAll/clearLocalCacheForSpace giữa stageImage/copyOrReuploadRef không ghi ngược cache/queue; giới hạn retry unauthorized và tuổi task',
      () async {
    final store = MemoryKeyValueStore();
    final cache = MemoryMediaLocalCache();
    final queue = MediaUploadQueue(store: store);
    final storage = _GatedStorageBackend();
    final compress = _SlowCompressService();
    final clock = _Clock();
    final service = CloudMediaService(
      storage: storage,
      cache: cache,
      queue: queue,
      compress: compress,
      now: clock.call,
      maxUnauthorizedAttempts: 2,
      maxUploadAttempts: 3,
      maxTaskAge: const Duration(days: 7),
    );

    // 1. clearAll() ngay trong lúc stageImage đang nén ảnh -> không ghi cache hay xếp hàng.
    final compressStarted = Completer<void>();
    final compressGate = Completer<void>();
    compress.compressStarted = compressStarted;
    compress.compressGate = compressGate;
    final stageFuture = service.stageImage(
      rawBytes: _samplePng(width: 24, height: 24),
      spaceScope: 'family',
      spaceId: 'F_CLEAR',
      category: 'heritage',
      recordId: 'r1',
      fieldName: 'imagePath',
    );
    await compressStarted.future;
    await service.clearAll();
    compressGate.complete();
    compress.compressGate = null;
    final ref = await stageFuture;
    expect(await queue.pending(), isEmpty);
    expect(await cache.readBytes(extractStoragePath(ref)), isNull);

    // 2. clearLocalCacheForSpace giữa copyOrReuploadRef -> không enqueue/ghi cache; copy ném StorageUnauthorizedException -> fallback resolveBytes + reupload.
    storage.offline = false;
    final uploaded = await service.stageImage(
      rawBytes: _samplePng(width: 24, height: 24),
      spaceScope: 'family',
      spaceId: 'F_SRC',
      category: 'heritage',
      recordId: 'r_src',
      fieldName: 'imagePath',
    );
    await cache.clearByPrefix('families/F_SRC/');
    await service.clearLocalCacheForSpace('family', 'F_SRC');

    final badCopyStorage = _GatedStorageBackend();
    await badCopyStorage.putBytes(
      extractStoragePath(uploaded),
      _samplePng(width: 24, height: 24),
      contentType: 'image/jpeg',
    );
    final svc2 = CloudMediaService(
      storage: badCopyStorage,
      cache: cache,
      queue: queue,
      now: clock.call,
      maxUnauthorizedAttempts: 2,
      maxUploadAttempts: 3,
      maxTaskAge: const Duration(days: 7),
    );
    await svc2.clearLocalCacheForSpace('family', 'F_DST');
    final copyStarted = Completer<void>();
    final copyGate = Completer<void>();
    badCopyStorage.copyStarted = copyStarted;
    badCopyStorage.copyGate = copyGate;
    final copyFuture = svc2.copyOrReuploadRef(
      uploaded,
      targetSpaceScope: 'family',
      targetSpaceId: 'F_DST',
      targetCategory: 'heritage',
      targetRecordId: 'r_dst',
    );
    await copyStarted.future;
    await svc2.clearLocalCacheForSpace('family', 'F_DST');
    copyGate.complete();
    badCopyStorage.copyGate = null;
    final copyResult = await copyFuture;
    expect(copyResult, uploaded);
    expect(await queue.pendingForScope('family', 'F_DST'), isEmpty);

    // Khi copy() ném StorageUnauthorizedException -> copyOrReuploadRef đi nhánh fallback resolveBytes và re-upload sang đích mới.
    final unauthCopyStorage = MemoryStorageBackend(
      shouldRejectUnauthorized: (_, op) => op == 'copy',
    );
    await unauthCopyStorage.putBytes(
      extractStoragePath(uploaded),
      _samplePng(width: 24, height: 24),
      contentType: 'image/jpeg',
    );
    final svcFallback = CloudMediaService(
      storage: unauthCopyStorage,
      cache: MemoryMediaLocalCache(),
      queue: MediaUploadQueue(store: MemoryKeyValueStore()),
      now: clock.call,
    );
    final fallbackRef = await svcFallback.copyOrReuploadRef(
      uploaded,
      targetSpaceScope: 'family',
      targetSpaceId: 'F_FALLBACK',
      targetCategory: 'heritage',
      targetRecordId: 'r_fb',
    );
    expect(fallbackRef, isNot(uploaded));
    expect(
      extractStoragePath(fallbackRef),
      startsWith('families/F_FALLBACK/media/heritage/r_fb/'),
    );
    expect(unauthCopyStorage.contains(extractStoragePath(fallbackRef)), isTrue);

    // 3. StorageUnauthorizedException bỏ task sau maxUnauthorizedAttempts (2).
    final unauthStorage = MemoryStorageBackend(
      shouldRejectUnauthorized: (path, op) =>
          op == 'put' && path.contains('/unauth_rec/'),
    );
    final svcRetry = CloudMediaService(
      storage: unauthStorage,
      cache: cache,
      queue: queue,
      now: clock.call,
      maxUnauthorizedAttempts: 2,
      maxUploadAttempts: 4,
      maxTaskAge: const Duration(days: 7),
    );
    final unauthRef = await svcRetry.stageImage(
      rawBytes: _samplePng(width: 24, height: 24),
      spaceScope: 'family',
      spaceId: 'F_RETRY',
      category: 'heritage',
      recordId: 'unauth_rec',
      fieldName: 'imagePath',
    );
    expect(unauthRef, isNotEmpty);
    expect(await queue.pending(), hasLength(1)); // lần 1 trong stageImage
    await svcRetry.flushQueue(); // lần 2 -> chạm maxUnauthorizedAttempts -> gỡ khỏi queue
    expect(await queue.pending(), isEmpty);

    // 4. StorageNetworkException giữ lại task qua nhiều lượt, chỉ gỡ khi quá tuổi maxTaskAge.
    final netStorage = MemoryStorageBackend()..offline = true;
    final svcNet = CloudMediaService(
      storage: netStorage,
      cache: cache,
      queue: queue,
      now: clock.call,
      maxUnauthorizedAttempts: 2,
      maxUploadAttempts: 3,
      maxTaskAge: const Duration(days: 7),
    );
    await svcNet.stageImage(
      rawBytes: _samplePng(width: 24, height: 24),
      spaceScope: 'family',
      spaceId: 'F_NET',
      category: 'heritage',
      recordId: 'net_rec',
      fieldName: 'imagePath',
    );
    for (var i = 0; i < 4; i++) {
      await svcNet.flushQueue();
    }
    expect(await queue.pending(), hasLength(1));

    clock.now = clock.now.add(const Duration(days: 8));
    await svcNet.flushQueue();
    expect(await queue.pending(), isEmpty);
  });

  testWidgets(
      '9. signOutAndClear khi mạng treo luôn dừng cả 3 engine, xoá shadow/DEK; _verifyCloudSession dừng cả personalSync',
      (t) async {
    final backend = MemoryBackend();
    final appStore = MemoryKeyValueStore();
    final syncStore = MemoryKeyValueStore();
    final storage = MemoryStorageBackend();
    final auth = FakeAuthService();
    final keyStorage = MemoryVaultKeyStorage();
    final crypto = VaultCryptoService(
      keyStorage: keyStorage,
      fileStore: MemoryVaultFileStore(),
    );
    final state = FamilyHubState(storage: appStore, cryptoService: crypto);
    final hungRemotes = <_HungRemote>[];

    final cloud = await _awaitWidgetFuture(
      t,
      buildCloudServicesWith(
        state: state,
        appStore: appStore,
        syncStore: syncStore,
        auth: auth,
        storageBackend: storage,
        remoteFactory: (id) {
          final r = _HungRemote(MemoryRemoteStore.client(backend, id));
          hungRemotes.add(r);
          return r;
        },
        vaultPbkdf2Iterations: 1000,
      ),
    );

    final u = await _awaitWidgetFuture(t, auth.signInWithGoogle());
    state.completeOnboardingCreateNew(fullName: 'An', familyName: 'Nhà An');
    final fid = await _awaitWidgetFuture(t, cloud.family.createFamily(u));
    state.createClan(name: 'Họ Nguyễn');
    final cid = await _awaitWidgetFuture(t, cloud.clan!.createClan(u));
    await _awaitWidgetFuture(
      t,
      cloud.vaultSync!.enableSync(uid: u.uid, vaultPassphrase: 'MatKhauSignOut1!'),
    );
    await _awaitWidgetFuture(
      t,
      cloud.personalSync!.startSpace('${u.uid}/personal/v1'),
    );

    for (final r in hungRemotes) {
      r.hangApplies = true;
    }
    state.addTask(const HouseholdTask(
      id: 't_hung',
      title: 'Treo',
      assignee: 'An',
      dueDate: '',
    ));

    var signOutDone = false;
    unawaited(cloud.signOutAndClear().whenComplete(() => signOutDone = true));
    for (var i = 0; i < 160 && !signOutDone; i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(signOutDone, isTrue);
    expect(cloud.sync.status.value, SyncStatus.off);
    expect(cloud.clanSync!.status.value, SyncStatus.off);
    expect(cloud.personalSync!.status.value, SyncStatus.off);
    expect(cloud.vaultSync!.status.value, VaultSyncStatus.off);
    expect(await _awaitWidgetFuture(t, keyStorage.readDek()), isNull);
    expect(
      await _awaitWidgetFuture(t, syncStore.readJson('sync_shadow_$fid')),
      isNull,
    );
    expect(
      await _awaitWidgetFuture(t, syncStore.readJson('sync_shadow_$cid')),
      isNull,
    );
    expect(
      await _awaitWidgetFuture(
          t, syncStore.readJson('sync_shadow_${u.uid}/personal/v1')),
      isNull,
    );

    for (final r in hungRemotes) {
      r.releaseAll();
    }
    state.dispose();

    // _verifyCloudSession trả false phải dừng cả personalSync.
    final appStore2 = MemoryKeyValueStore();
    final syncStore2 = MemoryKeyValueStore();
    final auth2 = FakeAuthService();
    final state2 = FamilyHubState(storage: appStore2);
    final cloud2 = await _awaitWidgetFuture(
      t,
      buildCloudServicesWith(
        state: state2,
        appStore: appStore2,
        syncStore: syncStore2,
        auth: auth2,
        remoteFactory: (id) => MemoryRemoteStore.client(backend, id),
      ),
    );
    final u2 = await _awaitWidgetFuture(t, auth2.signInWithGoogle());
    state2.completeOnboardingCreateNew(fullName: 'Bình', familyName: 'Nhà Bình');
    await _awaitWidgetFuture(t, cloud2.family.createFamily(u2));
    await _awaitWidgetFuture(
      t,
      cloud2.personalSync!.startSpace('${u2.uid}/personal/v1'),
    );
    expect(cloud2.personalSync!.status.value, isNot(SyncStatus.off));

    await _awaitWidgetFuture(t, cloud2.sync.stop());
    auth2.sessionExpired = true;

    await t.pumpWidget(FamilyHubApp(initialState: state2, cloud: cloud2));
    for (var i = 0; i < 20; i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await t.pump(const Duration(milliseconds: 20));
    }
    expect(cloud2.personalSync!.status.value, SyncStatus.off);
    expect(state2.cloudSessionExpired, isTrue);

    await t.pumpWidget(const SizedBox.shrink());
    await _awaitWidgetFuture(t, cloud2.sync.stop());
    await _awaitWidgetFuture(t, cloud2.clanSync!.stop());
    await _awaitWidgetFuture(t, cloud2.personalSync!.stop());
    state2.dispose();
  });

  testWidgets(
      '10. SyncConflictPrompter: thử lại pre-frame, gộp 1 SnackBar khi nhiều mục bị sửa, bọc PopScope(canPop: false) và không tự keepDeleted khi huỷ/detach',
      (t) async {
    final backend = MemoryBackend();
    final storeA = MemoryKeyValueStore();
    final stateA = FamilyHubState(storage: storeA)
      ..completeOnboardingCreateNew(fullName: 'A', familyName: 'Nhà');
    final engineA = SyncEngine(
      state: stateA,
      remote: MemoryRemoteStore.client(backend, 'A'),
      local: storeA,
      deviceId: 'A',
    );
    final storeB = MemoryKeyValueStore();
    final stateB = FamilyHubState(storage: storeB)
      ..completeOnboardingCreateNew(fullName: 'B', familyName: 'Nhà');
    final remoteB = MemoryRemoteStore.client(backend, 'B');
    final engineB = SyncEngine(
      state: stateB,
      remote: remoteB,
      local: storeB,
      deviceId: 'B',
    );
    addTearDown(() async {
      await _awaitWidgetFuture(t, engineA.stop());
      await _awaitWidgetFuture(t, engineB.stop());
      stateA.dispose();
      stateB.dispose();
    });

    await _awaitWidgetFuture(t, engineA.start(familyId: 'F1'));
    await _awaitWidgetFuture(t, engineB.start(familyId: 'F1'));
    await _awaitWidgetFuture(t, _settleMicrotasks());

    stateA.addExpense(const ExpenseRecord(
      id: 'e1',
      title: 'Điện',
      amount: 100,
      category: 'Khác',
      isShared: true,
      date: '16/12/2026',
    ));
    stateA.addExpense(const ExpenseRecord(
      id: 'e2',
      title: 'Nước',
      amount: 200,
      category: 'Khác',
      isShared: true,
      date: '16/12/2026',
    ));
    stateA.addExpense(const ExpenseRecord(
      id: 'e3',
      title: 'Internet',
      amount: 300,
      category: 'Khác',
      isShared: true,
      date: '16/12/2026',
    ));
    await _awaitWidgetFuture(t, engineA.flush());
    await _awaitWidgetFuture(t, _settleMicrotasks());

    // Tạo 2 xung đột editedElsewhere trên B trước khi gắn Navigator.
    remoteB.offline = true;
    stateB.updateExpense(stateB.expenses
        .firstWhere((e) => e.id == 'e1')
        .copyWith(amount: 111));
    stateB.updateExpense(stateB.expenses
        .firstWhere((e) => e.id == 'e2')
        .copyWith(amount: 222));
    await _awaitWidgetFuture(t, engineB.flush());
    await _awaitWidgetFuture(
        t, Future<void>.delayed(const Duration(milliseconds: 5)));

    stateA.updateExpense(stateA.expenses
        .firstWhere((e) => e.id == 'e1')
        .copyWith(amount: 199));
    stateA.updateExpense(stateA.expenses
        .firstWhere((e) => e.id == 'e2')
        .copyWith(amount: 299));
    await _awaitWidgetFuture(t, engineA.flush());
    await _awaitWidgetFuture(t, _settleMicrotasks());

    remoteB.offline = false;
    await _awaitWidgetFuture(t, engineB.flush());
    await _awaitWidgetFuture(t, _settleMicrotasks());
    expect(
      engineB.conflicts.value
          .where((c) => c.kind == SyncConflictKind.editedElsewhere),
      hasLength(2),
    );

    final navKey = GlobalKey<NavigatorState>();
    final prompter = SyncConflictPrompter(
      navigatorKey: navKey,
      engines: [engineB],
    )..attach();
    addTearDown(prompter.detach);

    // Frame đầu chưa mount Navigator (_context == null) -> phải tự thử lại ở frame kế tiếp sau khi mount!
    await t.pump();
    await t.pumpWidget(MaterialApp(
      navigatorKey: navKey,
      home: const Scaffold(body: Text('HOME')),
    ));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));

    expect(find.byType(SnackBar), findsOneWidget);
    expect(
      find.textContaining('2 mục vừa được người khác sửa'),
      findsOneWidget,
    );
    expect(engineB.conflicts.value, isEmpty);

    // Giờ tạo xung đột deletedElsewhere trên e3: A xoá e3 lúc B đang sửa dở.
    remoteB.offline = true;
    stateB.updateExpense(stateB.expenses
        .firstWhere((e) => e.id == 'e3')
        .copyWith(note: 'Sửa dở'));
    await _awaitWidgetFuture(t, engineB.flush());
    stateA.removeExpense('e3');
    await _awaitWidgetFuture(t, engineA.flush());
    await _awaitWidgetFuture(t, _settleMicrotasks());

    remoteB.offline = false;
    await _awaitWidgetFuture(t, engineB.flush());
    await _awaitWidgetFuture(t, _settleMicrotasks());
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));

    expect(find.byType(AlertDialog), findsOneWidget);
    final popScope = t.widget<PopScope<dynamic>>(find.ancestor(
      of: find.byType(AlertDialog),
      matching: find.byType(PopScope<dynamic>),
    ));
    expect(popScope.canPop, isFalse);

    // Đóng dialog bằng null (không nhấn nút nào) -> KHÔNG được gọi keepDeleted.
    navKey.currentState!.pop(null);
    await t.pump();
    await _awaitWidgetFuture(t, engineB.flush());
    await _awaitWidgetFuture(t, _settleMicrotasks());

    expect(stateA.expenses.any((e) => e.id == 'e3'), isFalse);
    expect(engineB.conflicts.value, hasLength(1));
  });
}
