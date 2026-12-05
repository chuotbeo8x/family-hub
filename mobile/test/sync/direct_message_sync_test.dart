import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/firestore_remote_store.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/sync/sync_routes.dart';
import 'package:family_hub/core/sync/sync_space.dart';
import 'package:flutter_test/flutter_test.dart';

const _family = 'F1';
const _clan = 'C1';

class _TrackingRemote implements RemoteStore {
  _TrackingRemote(this._inner);

  final RemoteStore _inner;
  final List<String> fetchedPaths = [];
  final List<String> watchedPaths = [];
  final List<List<RemoteOp>> appliedBatches = [];
  bool failDirectUpsert = false;
  bool failFamilyMessageDelete = false;

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) async {
    if (failDirectUpsert &&
        ops.any((op) => op is UpsertOp && op.path.endsWith('/directMessages'))) {
      throw StateError('lỗi ghi directMessages');
    }
    if (failFamilyMessageDelete &&
        ops.any((op) => op is DeleteOp && op.path.endsWith('/familyMessages'))) {
      throw StateError('lỗi xoá familyMessages cũ');
    }
    await _inner.apply(ops, deviceId: deviceId);
    appliedBatches.add(ops);
  }

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) {
    watchedPaths.add(collectionPath);
    return _inner.watch(collectionPath, filter: filter);
  }

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String collectionPath, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) {
    fetchedPaths.add(collectionPath);
    return _inner.fetchAll(
      collectionPath,
      serverOnly: serverOnly,
      filter: filter,
    );
  }

  @override
  Future<Map<String, dynamic>?> getDoc(String collectionPath, String id) =>
      _inner.getDoc(collectionPath, id);
}

class _DmDevice {
  _DmDevice(
    this.id,
    this.backend, {
    required this.personId,
    required this.fullName,
    String cloudLevel = 'member',
    SpaceAccessLevel accessLevel = SpaceAccessLevel.member,
    bool bindFamily = true,
    LocalKeyValueStore? store,
  })  : _cloudLevel = cloudLevel,
        _accessLevel = accessLevel,
        _bindFamily = bindFamily,
        store = store ?? MemoryKeyValueStore();

  final String id;
  final MemoryBackend backend;
  final String personId;
  final String fullName;
  final String _cloudLevel;
  final SpaceAccessLevel _accessLevel;
  final bool _bindFamily;
  final LocalKeyValueStore store;

  late FamilyHubState state;
  late _TrackingRemote familyRemote;
  late SyncEngine familyEngine;
  _TrackingRemote? clanRemote;
  SyncEngine? clanEngine;

  void initFresh() {
    state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(
      fullName: fullName,
      familyName: 'Nhà Thử',
      quickRelatives: const [],
    );
    if (_bindFamily) {
      state.bindCloudIdentity(
        uid: 'uid_$id',
        personId: personId,
        level: _accessLevel,
        familyId: _family,
        cloudLevel: _cloudLevel,
        memberName: fullName,
      );
    }
    _wireFamily();
  }

  Future<void> reopen() async {
    state = FamilyHubState(storage: store);
    await state.loadFromStorage();
    _wireFamily();
  }

  void _wireFamily() {
    familyRemote = _TrackingRemote(MemoryRemoteStore.client(backend, id));
    familyEngine = SyncEngine(
      state: state,
      remote: familyRemote,
      local: store,
      deviceId: id,
    );
  }

  void wireClan({
    required String clanPersonId,
    SpaceAccessLevel clanLevel = SpaceAccessLevel.admin,
  }) {
    state.bindCloudClan(
      uid: 'uid_$id',
      clanId: _clan,
      personId: clanPersonId,
      level: clanLevel,
      memberName: fullName,
    );
    clanRemote = _TrackingRemote(MemoryRemoteStore.client(backend, id));
    clanEngine = SyncEngine(
      state: state,
      remote: clanRemote!,
      local: store,
      deviceId: id,
      space: SyncSpaceConfig.clan(
        state,
        clanSide: () => state.spaceSettings(AppSpace.clan).clanSide,
      ),
    );
  }

  Future<void> startFamily() => familyEngine.start(familyId: _family);

  Future<void> startClan() => clanEngine!.startSpace(_clan);

  Future<void> close() async {
    await familyEngine.stop();
    await clanEngine?.stop();
    await state.flushPersistence();
    state.dispose();
  }
}

Future<void> _settle() async {
  for (var i = 0; i < 25; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

FamilyMessage _dm({
  required String id,
  required String senderPersonId,
  required List<String> participantIds,
  required String content,
  List<String>? readByPersonIds,
}) =>
    FamilyMessage(
      id: id,
      channel: MessageChannelType.direct,
      senderPersonId: senderPersonId,
      senderName: senderPersonId,
      recipientName: 'Riêng',
      content: content,
      createdAtIso: '2026-12-05T10:00:00.000Z',
      timeLabel: 'Hôm nay, 10:00',
      readByPersonIds: readByPersonIds ?? [senderPersonId],
      participantIds: participantIds,
    );

void main() {
  test('1. Gửi và nhận tin nhắn riêng qua SyncEngine: tách khoá directMessages, chỉ 2 người nhận được',
      () async {
    final backend = MemoryBackend();
    final a = _DmDevice('A', backend,
        personId: 'p_A',
        fullName: 'Anh A',
        cloudLevel: 'admin',
        accessLevel: SpaceAccessLevel.admin)
      ..initFresh();
    final b = _DmDevice('B', backend, personId: 'p_B', fullName: 'Chị B')
      ..initFresh();
    final c = _DmDevice('C', backend, personId: 'p_C', fullName: 'Em C')
      ..initFresh();

    await a.startFamily();
    await b.startFamily();
    await c.startFamily();
    await _settle();

    final famMsg = a.state.sendFamilyMessage(
      channel: MessageChannelType.familyChat,
      content: 'Tối nay cả nhà ăn phở',
    )!;
    final dmMsg = a.state.sendFamilyMessage(
      channel: MessageChannelType.direct,
      directPeerId: 'p_B',
      recipientName: 'Chị B',
      content: 'Nhắn riêng cho B',
    )!;

    await a.familyEngine.flush();
    await _settle();

    final serverFamilyMsgs =
        await a.familyRemote.fetchAll('families/$_family/familyMessages');
    final serverDirectMsgs =
        await a.familyRemote.fetchAll('families/$_family/directMessages');
    expect(serverFamilyMsgs.keys, contains(famMsg.id));
    expect(serverFamilyMsgs.keys, isNot(contains(dmMsg.id)));
    expect(serverDirectMsgs.keys, contains(dmMsg.id));

    // B nhận cả tin nhóm và tin riêng; C chỉ nhận tin nhóm.
    expect(
      b.state.messagesForChannel(MessageChannelType.familyChat).any((m) => m.id == famMsg.id),
      isTrue,
    );
    expect(
      b.state.messagesForChannel(MessageChannelType.direct).any((m) => m.id == dmMsg.id),
      isTrue,
    );
    expect(
      c.state.messagesForChannel(MessageChannelType.familyChat).any((m) => m.id == famMsg.id),
      isTrue,
    );
    expect(
      c.state.messagesForChannel(MessageChannelType.direct).any((m) => m.id == dmMsg.id),
      isFalse,
    );

    // Xoá tin riêng từ A -> B cũng mất tin riêng nhưng tin nhóm vẫn còn.
    expect(a.state.deleteFamilyMessage(dmMsg.id), isTrue);
    await a.familyEngine.flush();
    await _settle();

    expect(
      b.state.messagesForChannel(MessageChannelType.direct).any((m) => m.id == dmMsg.id),
      isFalse,
    );
    expect(
      b.state.messagesForChannel(MessageChannelType.familyChat).any((m) => m.id == famMsg.id),
      isTrue,
    );

    await a.close();
    await b.close();
    await c.close();
  });

  test('2. Chuyển DM cũ từ familyMessages sang directMessages (chỉ người gửi tự chuyển và xoá bản cũ)',
      () async {
    final backend = MemoryBackend();
    final seed = MemoryRemoteStore.client(backend, 'LEGACY');
    final dmA = _dm(
      id: 'dm_old_a',
      senderPersonId: 'p_A',
      participantIds: const ['p_A', 'p_B'],
      content: 'DM cũ do A gửi',
    );
    final dmB = _dm(
      id: 'dm_old_b',
      senderPersonId: 'p_B',
      participantIds: const ['p_A', 'p_B'],
      content: 'DM cũ do B gửi',
    );
    const fam = FamilyMessage(
      id: 'fam_keep',
      channel: MessageChannelType.familyChat,
      senderPersonId: 'p_A',
      senderName: 'Anh A',
      content: 'Tin nhóm cũ giữ nguyên',
      createdAtIso: '2026-12-05T09:00:00.000Z',
      timeLabel: 'Hôm nay, 09:00',
    );
    await seed.apply([
      UpsertOp('families/$_family/familyMessages', dmA.id, dmA.toJson()),
      UpsertOp('families/$_family/familyMessages', dmB.id, dmB.toJson()),
      UpsertOp('families/$_family/familyMessages', fam.id, fam.toJson()),
    ], deviceId: 'LEGACY');

    final a = _DmDevice('A', backend, personId: 'p_A', fullName: 'Anh A')
      ..initFresh();
    // Giả lập A đã có sẵn dm_old_b từ phiên bản app cũ trên máy trước khi B mở app mới.
    a.state.applyRemoteJson({
      'familyMessages': [dmA.toJson(), dmB.toJson(), fam.toJson()],
    });
    await a.startFamily();
    await _settle();

    // A đã chuyển dm_old_a sang directMessages và xoá bản cũ ở familyMessages,
    // nhưng không đụng tới dm_old_b (của B) và không xoá mất dm_old_b trên máy A.
    final famAfterA =
        await a.familyRemote.fetchAll('families/$_family/familyMessages');
    final dmAfterA =
        await a.familyRemote.fetchAll('families/$_family/directMessages');
    expect(famAfterA.keys, unorderedEquals(['fam_keep', 'dm_old_b']));
    expect(dmAfterA.keys, ['dm_old_a']);
    expect(dmAfterA['dm_old_a']!['_by'], 'A');
    expect(dmAfterA['dm_old_a']!['_at'], isA<String>());
    expect(a.familyEngine.isPermissionDenied, isFalse);

    expect(
      a.state.messagesForChannel(MessageChannelType.familyChat).map((m) => m.id),
      ['fam_keep'],
    );
    expect(
      a.state.messagesForChannel(MessageChannelType.direct).map((m) => m.id),
      unorderedEquals(['dm_old_a', 'dm_old_b']),
    );

    // Khi B mở app: B chuyển nốt dm_old_b sang directMessages và xoá ở familyMessages.
    final b = _DmDevice('B', backend, personId: 'p_B', fullName: 'Chị B')
      ..initFresh();
    await b.startFamily();
    await _settle();

    final famAfterB =
        await b.familyRemote.fetchAll('families/$_family/familyMessages');
    final dmAfterB =
        await b.familyRemote.fetchAll('families/$_family/directMessages');
    expect(famAfterB.keys, ['fam_keep']);
    expect(dmAfterB.keys, unorderedEquals(['dm_old_a', 'dm_old_b']));
    expect(
      b.state.messagesForChannel(MessageChannelType.direct).map((m) => m.id),
      unorderedEquals(['dm_old_a', 'dm_old_b']),
    );
    expect(
      b.state.messagesForChannel(MessageChannelType.familyChat).map((m) => m.id),
      ['fam_keep'],
    );

    // Chạy realtime: nếu máy cũ lỡ ghi channel == 'direct' vào familyMessages,
    // luồng watch realtime của familyMessages cũng lọc bỏ khỏi app_state.
    await seed.apply([
      UpsertOp(
        'families/$_family/familyMessages',
        'dm_late_leak',
        _dm(
          id: 'dm_late_leak',
          senderPersonId: 'p_B',
          participantIds: const ['p_A', 'p_B'],
          content: 'Lọt realtime',
        ).toJson(),
      ),
    ], deviceId: 'LEGACY');
    await _settle();

    expect(
      a.state.messagesForChannel(MessageChannelType.familyChat).any((m) => m.id == 'dm_late_leak'),
      isFalse,
    );

    await a.close();
    await b.close();
  });

  test('3. Lỗi ghi hoặc xoá giữa chừng khi chuyển DM cũ: không xoá nhầm và lần mở sau dọn tiếp không mất tin',
      () async {
    final backend = MemoryBackend();
    final storeA = MemoryKeyValueStore();
    final seed = MemoryRemoteStore.client(backend, 'LEGACY');
    final dmOld = _dm(
      id: 'dm_mig_retry',
      senderPersonId: 'p_A',
      participantIds: const ['p_A', 'p_B'],
      content: 'Tin riêng cần chuyển an toàn',
    );
    await seed.apply([
      UpsertOp('families/$_family/familyMessages', dmOld.id, dmOld.toJson()),
    ], deviceId: 'LEGACY');

    // Pha 1: lỗi ngay bước ghi sang directMessages -> tuyệt đối không được xoá bản cũ.
    final a1 = _DmDevice('A', backend,
        personId: 'p_A', fullName: 'Anh A', store: storeA)
      ..initFresh();
    a1.familyRemote.failDirectUpsert = true;
    await a1.startFamily();
    await _settle();

    expect(
      (await seed.fetchAll('families/$_family/familyMessages')).keys,
      contains('dm_mig_retry'),
    );
    expect(
      await seed.fetchAll('families/$_family/directMessages'),
      isEmpty,
    );
    await a1.close();

    // Pha 2: ghi sang directMessages thành công, nhưng lỗi bước xoá familyMessages cũ.
    final a2 = _DmDevice('A', backend,
        personId: 'p_A', fullName: 'Anh A', store: storeA);
    await a2.reopen();
    a2.familyRemote.failFamilyMessageDelete = true;
    await a2.startFamily();
    await _settle();

    // Bản mới đã có ở directMessages; bản cũ vẫn còn ở familyMessages chờ dọn.
    expect(
      (await seed.fetchAll('families/$_family/directMessages')).keys,
      contains('dm_mig_retry'),
    );
    expect(
      (await seed.fetchAll('families/$_family/familyMessages')).keys,
      contains('dm_mig_retry'),
    );

    // Giả lập máy B đã mở đọc tin trong directMessages trước khi máy A dọn xong bản cũ.
    final bRemote = MemoryRemoteStore.client(backend, 'B');
    await bRemote.apply([
      UpsertOp('families/$_family/directMessages', dmOld.id, {
        ...dmOld.toJson(),
        'readByPersonIds': ['p_A', 'p_B'],
      }),
    ], deviceId: 'B');
    await a2.close();

    // Pha 3: mở lại app bình thường -> dọn nốt bản cũ ở familyMessages và KHÔNG ghi đè mất readByPersonIds của B.
    final a3 = _DmDevice('A', backend,
        personId: 'p_A', fullName: 'Anh A', store: storeA);
    await a3.reopen();
    await a3.startFamily();
    await _settle();

    expect(
      await seed.fetchAll('families/$_family/familyMessages'),
      isEmpty,
    );
    final serverDm =
        await seed.getDoc('families/$_family/directMessages', 'dm_mig_retry');
    expect(serverDm, isNotNull);
    expect(serverDm!['readByPersonIds'], ['p_A', 'p_B']);
    expect(
      a3.state.messageById('dm_mig_retry')?.readByPersonIds,
      ['p_A', 'p_B'],
    );

    await a3.close();
  });

  test('4. Không ghi đè giữa SyncScope.family và SyncScope.clan (kể cả clanBroadcast)',
      () async {
    final backend = MemoryBackend();
    final a = _DmDevice(
      'A',
      backend,
      personId: 'pF_A',
      fullName: 'Anh A',
      cloudLevel: 'admin',
      accessLevel: SpaceAccessLevel.admin,
    )
      ..initFresh()
      ..wireClan(clanPersonId: 'pC_A');
    final b = _DmDevice(
      'B',
      backend,
      personId: 'pF_B',
      fullName: 'Chị B',
    )
      ..initFresh()
      ..wireClan(
        clanPersonId: 'pC_B',
        clanLevel: SpaceAccessLevel.member,
      );

    await a.startFamily();
    await a.startClan();
    await b.startFamily();
    await b.startClan();
    await _settle();

    final famMsg = a.state.sendFamilyMessage(
      channel: MessageChannelType.familyChat,
      content: 'Tin gia đình',
    )!;
    final seniorMsg = a.state.sendFamilyMessage(
      channel: MessageChannelType.seniorMailbox,
      content: 'Thư gửi ông bà',
    )!;
    final clanMsg = a.state.sendFamilyMessage(
      channel: MessageChannelType.clanBroadcast,
      content: 'Thông báo họ',
    )!;
    final dmMsg = a.state.sendFamilyMessage(
      channel: MessageChannelType.direct,
      directPeerId: 'pF_B',
      recipientName: 'Chị B',
      content: 'Nhắn riêng B',
    )!;

    await a.familyEngine.flush();
    await a.clanEngine!.flush();
    await _settle();

    // Kiểm tra tách collection rõ ràng trên server.
    final famCol = await a.familyRemote.fetchAll('families/$_family/familyMessages');
    final dmCol = await a.familyRemote.fetchAll('families/$_family/directMessages');
    final clanCol = await a.clanRemote!.fetchAll('clans/$_clan/familyMessages');
    expect(famCol.keys, unorderedEquals([famMsg.id, seniorMsg.id]));
    expect(dmCol.keys, [dmMsg.id]);
    expect(clanCol.keys, [clanMsg.id]);

    // Máy B nhận đủ cả 4 tin qua 2 engine độc lập mà không ghi đè lẫn nhau.
    expect(
      b.state.messagesForChannel(MessageChannelType.familyChat).map((m) => m.id),
      [famMsg.id],
    );
    expect(
      b.state.messagesForChannel(MessageChannelType.seniorMailbox).map((m) => m.id),
      [seniorMsg.id],
    );
    expect(
      b.state.messagesForChannel(MessageChannelType.clanBroadcast).map((m) => m.id),
      [clanMsg.id],
    );
    expect(
      b.state.messagesForChannel(MessageChannelType.direct).map((m) => m.id),
      [dmMsg.id],
    );

    // Xoá tin gia đình ở familyEngine -> clanBroadcast và direct trên B vẫn nguyên.
    expect(a.state.deleteFamilyMessage(famMsg.id), isTrue);
    await a.familyEngine.flush();
    await _settle();
    expect(
      b.state.messagesForChannel(MessageChannelType.familyChat),
      isEmpty,
    );
    expect(
      b.state.messagesForChannel(MessageChannelType.clanBroadcast).map((m) => m.id),
      [clanMsg.id],
    );
    expect(
      b.state.messagesForChannel(MessageChannelType.direct).map((m) => m.id),
      [dmMsg.id],
    );

    // Cập nhật directMessages trực tiếp qua applyRemoteJson -> không mất family/clan.
    b.state.applyRemoteJson({'directMessages': const []}, scope: SyncScope.family);
    expect(
      b.state.messagesForChannel(MessageChannelType.direct),
      isEmpty,
    );
    expect(
      b.state.messagesForChannel(MessageChannelType.seniorMailbox).map((m) => m.id),
      [seniorMsg.id],
    );
    expect(
      b.state.messagesForChannel(MessageChannelType.clanBroadcast).map((m) => m.id),
      [clanMsg.id],
    );

    // Xoá clanBroadcast ở clanEngine -> seniorMailbox vẫn còn.
    expect(a.state.deleteFamilyMessage(clanMsg.id), isTrue);
    await a.clanEngine!.flush();
    await _settle();
    expect(
      b.state.messagesForChannel(MessageChannelType.clanBroadcast),
      isEmpty,
    );
    expect(
      b.state.messagesForChannel(MessageChannelType.seniorMailbox).map((m) => m.id),
      [seniorMsg.id],
    );

    // applyRemoteJson với scope == null khi familyMessages không có direct: giữ nguyên direct.
    b.state.applyRemoteJson({
      'directMessages': [dmMsg.toJson()],
    });
    b.state.applyRemoteJson({
      'familyMessages': const [],
    });
    expect(
      b.state.messagesForChannel(MessageChannelType.direct).map((m) => m.id),
      [dmMsg.id],
    );
    expect(
      b.state.messagesForChannel(MessageChannelType.seniorMailbox),
      isEmpty,
    );

    // Rollback khi lô chứa directMessages gặp trường hỏng ở khoá khác.
    expect(
      () => b.state.applyRemoteJson({
        'directMessages': const [],
        'tasks': 'KHONG_PHAI_DANH_SACH',
      }, scope: SyncScope.family),
      throwsA(anything),
    );
    expect(
      b.state.messagesForChannel(MessageChannelType.direct).map((m) => m.id),
      [dmMsg.id],
    );

    await a.close();
    await b.close();
  });

  test('5. FirestoreRemoteStore lọc arrayContains & SyncEngine bỏ qua route requiresFilter khi myPersonId rỗng',
      () async {
    final db = FakeFirebaseFirestore();
    final storeA = FirestoreRemoteStore(db, deviceId: 'A');
    final storeB = FirestoreRemoteStore(db, deviceId: 'B');

    await storeA.apply([
      UpsertOp(
        'families/$_family/directMessages',
        'dm_ab',
        _dm(
          id: 'dm_ab',
          senderPersonId: 'p_A',
          participantIds: const ['p_A', 'p_B'],
          content: 'A với B',
        ).toJson(),
      ),
      UpsertOp(
        'families/$_family/directMessages',
        'dm_bc',
        _dm(
          id: 'dm_bc',
          senderPersonId: 'p_B',
          participantIds: const ['p_B', 'p_C'],
          content: 'B với C',
        ).toJson(),
      ),
    ], deviceId: 'A');

    // fetchAll với QueryFilter chỉ trả bản ghi chứa p_A.
    final filteredForA = await storeA.fetchAll(
      'families/$_family/directMessages',
      filter: const QueryFilter('participantIds', arrayContains: 'p_A'),
    );
    expect(filteredForA.keys, ['dm_ab']);

    // watch với QueryFilter chỉ nhận thay đổi của p_A.
    final events = <List<RemoteChange>>[];
    final sub = storeA
        .watch(
          'families/$_family/directMessages',
          filter: const QueryFilter('participantIds', arrayContains: 'p_A'),
        )
        .listen(events.add);
    await _settle();
    events.clear();

    await storeB.apply([
      UpsertOp(
        'families/$_family/directMessages',
        'dm_bc_2',
        _dm(
          id: 'dm_bc_2',
          senderPersonId: 'p_B',
          participantIds: const ['p_B', 'p_C'],
          content: 'Không dành cho A',
        ).toJson(),
      ),
    ], deviceId: 'B');
    await _settle();
    expect(events, isEmpty);

    await storeB.apply([
      UpsertOp(
        'families/$_family/directMessages',
        'dm_ab_2',
        _dm(
          id: 'dm_ab_2',
          senderPersonId: 'p_B',
          participantIds: const ['p_A', 'p_B'],
          content: 'B gửi A qua Firestore',
        ).toJson(),
      ),
    ], deviceId: 'B');
    await _settle();
    final receivedIds = [for (final batch in events) for (final c in batch) c.id];
    expect(receivedIds, ['dm_ab_2']);
    await sub.cancel();

    // Khi myPersonId rỗng: route requiresFilter không được fetch/watch/push,
    // các route thường vẫn đồng bộ bình thường và tin riêng đang có trên máy không bị xoá.
    final localStore = MemoryKeyValueStore();
    final emptyState = FamilyHubState(storage: localStore);
    // Đảm bảo myPersonId rỗng.
    expect(emptyState.myPersonId, isEmpty);
    final localDm = _dm(
      id: 'dm_local_keep',
      senderPersonId: 'p_X',
      participantIds: const ['p_X', 'p_Y'],
      content: 'Tin riêng sẵn trên máy',
    );
    emptyState.applyRemoteJson({'directMessages': [localDm.toJson()]});
    emptyState.addTask(const HouseholdTask(
      id: 't_normal',
      title: 'Việc thường vẫn chạy',
      assignee: '',
      dueDate: '',
    ));

    final tracking = _TrackingRemote(storeA);
    final engine = SyncEngine(
      state: emptyState,
      remote: tracking,
      local: localStore,
      deviceId: 'EMPTY',
    );
    await engine.start(familyId: _family);
    await engine.flush();
    await _settle();

    expect(
      tracking.fetchedPaths,
      isNot(contains('families/$_family/directMessages')),
    );
    expect(
      tracking.watchedPaths,
      isNot(contains('families/$_family/directMessages')),
    );
    expect(
      tracking.fetchedPaths,
      contains('families/$_family/familyMessages'),
    );
    expect(
      tracking.watchedPaths,
      contains('families/$_family/tasks'),
    );
    final sentPaths = [
      for (final b in tracking.appliedBatches)
        for (final op in b) op.path,
    ];
    expect(sentPaths, isNot(contains('families/$_family/directMessages')));
    expect(sentPaths, contains('families/$_family/tasks'));
    expect(emptyState.messageById('dm_local_keep'), isNotNull);

    await engine.stop();
    emptyState.dispose();
  });

  test('6. Ông bà (senior) gọi markConversationRead và trả lời DM qua SyncEngine không lỗi quyền',
      () async {
    expect(seniorWritableCollections, contains('directMessages'));

    final backend = MemoryBackend();
    final a = _DmDevice(
      'A',
      backend,
      personId: 'p_A',
      fullName: 'Con A',
      cloudLevel: 'admin',
      accessLevel: SpaceAccessLevel.admin,
    )..initFresh();
    final senior = _DmDevice(
      'S',
      backend,
      personId: 'p_S',
      fullName: 'Ông Nội',
      cloudLevel: 'senior',
      accessLevel: SpaceAccessLevel.member,
    )..initFresh();

    await a.startFamily();
    await senior.startFamily();
    await _settle();

    final msg = a.state.sendFamilyMessage(
      channel: MessageChannelType.direct,
      directPeerId: 'p_S',
      recipientName: 'Ông Nội',
      content: 'Ông uống thuốc chưa ạ?',
    )!;
    await a.familyEngine.flush();
    await _settle();

    expect(senior.state.unreadMessagesCount(MessageChannelType.direct), 1);

    final dmKey = senior.state.directKeyWith('p_A');
    senior.state.markConversationRead(dmKey);
    final reply = senior.state.sendToConversation(
      dmKey,
      content: 'Ông uống rồi cháu nhé',
    )!;

    await senior.familyEngine.flush();
    await _settle();

    expect(senior.familyEngine.status.value, SyncStatus.synced);
    expect(senior.familyEngine.isPermissionDenied, isFalse);

    final msgOnA = a.state.messageById(msg.id)!;
    expect(msgOnA.readByPersonIds, contains('p_S'));
    expect(a.state.messageById(reply.id)?.content, 'Ông uống rồi cháu nhé');

    final serverDms =
        await a.familyRemote.fetchAll('families/$_family/directMessages');
    expect(serverDms.keys, unorderedEquals([msg.id, reply.id]));
    expect(serverDms[msg.id]!['readByPersonIds'], contains('p_S'));

    await a.close();
    await senior.close();
  });
}
