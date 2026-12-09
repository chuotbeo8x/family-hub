import 'dart:convert';

import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/sync/sync_routes.dart';
import 'package:family_hub/core/sync/sync_space.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:flutter_test/flutter_test.dart';

const _clanId = 'C1';
const _familyId = 'F1';

class _RecordingRemote implements RemoteStore {
  _RecordingRemote(this._inner);

  final MemoryRemoteStore _inner;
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

class _ClanDevice {
  _ClanDevice(
    this.id,
    this.backend, {
    LocalKeyValueStore? store,
  }) : store = store ?? MemoryKeyValueStore();

  final String id;
  final MemoryBackend backend;
  final LocalKeyValueStore store;
  late FamilyHubState state;
  late _RecordingRemote remote;
  late SyncEngine engine;

  void createFresh({
    bool Function(String collection, Map<String, dynamic>? before,
            Map<String, dynamic>? after)?
        canWriteItem,
    bool Function()? blocksDirectSelfWrite,
    String Function()? selfPersonId,
    void Function(String name)? applyRemoteSelfName,
  }) {
    state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(
      fullName: 'Người $id',
      familyName: 'Nhà $id',
    );
    _wire(
      canWriteItem: canWriteItem,
      blocksDirectSelfWrite: blocksDirectSelfWrite,
      selfPersonId: selfPersonId,
      applyRemoteSelfName: applyRemoteSelfName,
    );
  }

  Future<void> reopen({
    bool Function(String collection, Map<String, dynamic>? before,
            Map<String, dynamic>? after)?
        canWriteItem,
    bool Function()? blocksDirectSelfWrite,
    String Function()? selfPersonId,
    void Function(String name)? applyRemoteSelfName,
  }) async {
    state = FamilyHubState(storage: store);
    await state.loadFromStorage();
    _wire(
      canWriteItem: canWriteItem,
      blocksDirectSelfWrite: blocksDirectSelfWrite,
      selfPersonId: selfPersonId,
      applyRemoteSelfName: applyRemoteSelfName,
    );
  }

  void _wire({
    bool Function(String collection, Map<String, dynamic>? before,
            Map<String, dynamic>? after)?
        canWriteItem,
    bool Function()? blocksDirectSelfWrite,
    String Function()? selfPersonId,
    void Function(String name)? applyRemoteSelfName,
  }) {
    remote = _RecordingRemote(MemoryRemoteStore.client(backend, id));
    engine = SyncEngine(
      state: state,
      remote: remote,
      local: store,
      deviceId: id,
      space: SyncSpaceConfig.clan(
        state,
        clanSide: () => state.spaceSettings(AppSpace.clan).clanSide,
        blocksDirectSelfWrite: blocksDirectSelfWrite,
        selfPersonId: selfPersonId,
        applyRemoteSelfName: applyRemoteSelfName,
      ),
      canWriteItem: canWriteItem,
    );
  }

  Future<void> start([String cid = _clanId]) => engine.startSpace(cid);
}

Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

HouseholdTask _task(
  String id,
  String title, {
  AppSpace spaceOwner = AppSpace.clan,
}) =>
    HouseholdTask(
      id: id,
      title: title,
      assignee: '',
      dueDate: '',
      spaceOwner: spaceOwner,
    );

Future<Map<String, dynamic>> _dumpSpaceDocs(
  RemoteStore remote,
  String root,
  String spaceId,
) async {
  final collections = <String>{
    for (final r in syncRoutes.values) r.collection,
    for (final r in clanVirtualRoutes.values) r.collection,
    'members',
  };
  final out = <String, dynamic>{};
  for (final coll in collections) {
    final docs = await remote.fetchAll('$root/$spaceId/$coll');
    if (docs.isNotEmpty) out[coll] = docs;
  }
  return out;
}

void main() {
  late MemoryBackend backend;
  late _ClanDevice a;
  late _ClanDevice b;

  setUp(() async {
    backend = MemoryBackend();
    a = _ClanDevice('A', backend)..createFresh();
    b = _ClanDevice('B', backend)..createFresh();
    await a.start();
    await b.start();
    await _settle();
  });

  tearDown(() async {
    await a.engine.stop();
    await b.engine.stop();
  });

  test('việc của họ sang máy kia', () async {
    expect(a.engine.spaceId, _clanId);
    expect(b.engine.spaceId, _clanId);

    a.state.addTask(_task('t_clan_1', 'Quét dọn nhà thờ họ'));
    await a.engine.flush();
    await _settle();

    final bTask = b.state.tasks.where((t) => t.id == 't_clan_1').firstOrNull;
    expect(bTask, isNotNull);
    expect(bTask!.title, 'Quét dọn nhà thờ họ');
    expect(bTask.spaceOwner, AppSpace.clan);

    final serverClanTasks = await a.remote.fetchAll('clans/$_clanId/tasks');
    expect(serverClanTasks.keys, contains('t_clan_1'));
    expect(serverClanTasks['t_clan_1']!['title'], 'Quét dọn nhà thờ họ');

    // Không có bất kỳ thao tác hay document nào dưới families/.
    expect(
      a.remote.allOps.where((op) => op.path.startsWith('families/')),
      isEmpty,
    );
    expect(await _dumpSpaceDocs(a.remote, 'families', _clanId), isEmpty);
    expect(await _dumpSpaceDocs(a.remote, 'families', _familyId), isEmpty);
  });

  test('dữ liệu nhà không vào họ', () async {
    a.state.addShoppingText('Nước mắm Phú Quốc');
    a.state.addTask(
      _task('t_fam_only', 'Việc riêng gia đình', spaceOwner: AppSpace.family),
    );
    a.state.addTask(
      _task('t_pers_only', 'Việc riêng cá nhân', spaceOwner: AppSpace.personal),
    );
    await a.engine.flush();
    await _settle();

    final dump = jsonEncode(await _dumpSpaceDocs(a.remote, 'clans', _clanId));
    expect(dump, isNot(contains('Nước mắm Phú Quốc')));
    expect(dump, isNot(contains('Việc riêng gia đình')));
    expect(dump, isNot(contains('Việc riêng cá nhân')));
    expect(b.state.shoppingList, isEmpty);
    expect(b.state.tasks, isEmpty);
  });

  test('chạy song song với engine nhà', () async {
    await a.engine.stop();
    await a.store.writeJson('sync_shadow_$_clanId', <String, dynamic>{});
    await a.store.deleteKey('sync_shadow_$_clanId');

    final famRemote = _RecordingRemote(MemoryRemoteStore.client(backend, 'A'));
    final famEngine = SyncEngine(
      state: a.state,
      remote: famRemote,
      local: a.store,
      deviceId: 'A',
    );
    addTearDown(famEngine.stop);

    await famEngine.start(familyId: _familyId);
    await a.start(_clanId);
    await _settle();

    expect(famEngine.spaceId, _familyId);
    expect(a.engine.spaceId, _clanId);

    a.state.addTask(
      _task('t_fam', 'Lau bàn ăn', spaceOwner: AppSpace.family),
    );
    a.state.addTask(
      _task('t_clan', 'Chuẩn bị lễ giỗ', spaceOwner: AppSpace.clan),
    );
    await famEngine.flush();
    await a.engine.flush();
    await _settle();

    final famTasks = await famRemote.fetchAll('families/$_familyId/tasks');
    final clanTasks = await a.remote.fetchAll('clans/$_clanId/tasks');
    expect(famTasks.keys, contains('t_fam'));
    expect(famTasks.keys, isNot(contains('t_clan')));
    expect(clanTasks.keys, contains('t_clan'));
    expect(clanTasks.keys, isNot(contains('t_fam')));

    final shadowFam = await a.store.readJson('sync_shadow_$_familyId');
    final shadowClan = await a.store.readJson('sync_shadow_$_clanId');
    expect(shadowFam, isNotNull);
    expect(shadowClan, isNotNull);
    expect(jsonEncode(shadowFam!['tasks']), contains('t_fam'));
    expect(jsonEncode(shadowFam['tasks']), isNot(contains('t_clan')));
    expect(jsonEncode(shadowClan!['tasks']), contains('t_clan'));
    expect(jsonEncode(shadowClan['tasks']), isNot(contains('t_fam')));

    // forgetShadow chỉ xoá đúng shadow và memberName của không gian đó.
    await a.store.writeJson('sync_member_name_$_familyId', {'name': 'Tên Nhà'});
    await a.store.writeJson('sync_member_name_$_clanId', {'name': 'Tên Họ'});
    await a.engine.stop();
    await a.engine.forgetShadow(_clanId);
    expect(await a.store.readJson('sync_shadow_$_clanId'), isNull);
    expect(await a.store.readJson('sync_member_name_$_clanId'), isNull);
    expect(await a.store.readJson('sync_shadow_$_familyId'), isNotNull);
    expect(await a.store.readJson('sync_member_name_$_familyId'), isNotNull);
    expect(a.engine.spaceId, isNull);
  });

  test('bản ghi không có quyền nằm lại trên máy', () async {
    await a.engine.stop();
    var blockT2 = true;
    var blockSharedEdit = false;
    final guarded = _ClanDevice('A', backend, store: a.store)
      ..createFresh(
        canWriteItem: (collection, before, after) {
          if (collection == 'tasks') {
            final id = (after ?? before)?['id']?.toString();
            if (blockT2 && id == 't2') return false;
            if (blockSharedEdit && id == 't1') return false;
          }
          return true;
        },
      );
    addTearDown(guarded.engine.stop);
    await guarded.start();
    await _settle();

    guarded.state.addTask(_task('t1', 'Việc được phép'));
    guarded.state.addTask(_task('t2', 'Việc bị chặn'));
    await guarded.engine.flush();
    await _settle();

    expect(guarded.engine.status.value, SyncStatus.synced);
    final serverTasks = await guarded.remote.fetchAll('clans/$_clanId/tasks');
    expect(serverTasks.keys, contains('t1'));
    expect(serverTasks.keys, isNot(contains('t2')));
    expect(guarded.state.tasks.map((t) => t.id), containsAll(['t1', 't2']));

    // Flush lại không sinh op và không lỗi.
    final opsAfterCreate = backend.opsApplied;
    await guarded.engine.flush();
    await _settle();
    expect(backend.opsApplied, opsAfterCreate);
    expect(guarded.engine.status.value, SyncStatus.synced);

    // Chặn sửa và xoá bản ghi đã có trên server (t1): lấy lại từ shadow,
    // không gửi UpsertOp hay DeleteOp.
    blockSharedEdit = true;
    guarded.state.updateTask(
      guarded.state.tasks
          .singleWhere((t) => t.id == 't1')
          .copyWith(title: 'Sửa trái phép'),
    );
    await guarded.engine.flush();
    await _settle();
    expect(backend.opsApplied, opsAfterCreate);
    expect(guarded.engine.status.value, SyncStatus.synced);
    expect(
      (await guarded.remote.getDoc('clans/$_clanId/tasks', 't1'))!['title'],
      'Việc được phép',
    );
    expect(
      guarded.state.tasks.singleWhere((t) => t.id == 't1').title,
      'Sửa trái phép',
    );

    guarded.state.removeTask('t1');
    await guarded.engine.flush();
    await _settle();
    expect(backend.opsApplied, opsAfterCreate);
    expect(guarded.engine.status.value, SyncStatus.synced);
    expect(
      await guarded.remote.getDoc('clans/$_clanId/tasks', 't1'),
      isNotNull,
    );
    expect(guarded.state.tasks.map((t) => t.id), isNot(contains('t1')));
  });

  test('canWriteItem hoạt động trên mapOfDocs (tạo và xoá bị chặn)', () async {
    final store = MemoryKeyValueStore();
    final state = FamilyHubState(storage: store)
      ..completeOnboardingCreateNew(fullName: 'Người M', familyName: 'Nhà M');
    final remote = MemoryRemoteStore.client(backend, 'M');
    var blockDay6 = true;
    var blockDeleteDay5 = false;
    final eng = SyncEngine(
      state: state,
      remote: remote,
      local: store,
      deviceId: 'M',
      canWriteItem: (collection, before, after) {
        if (collection == 'menu') {
          if (blockDay6 &&
              before == null &&
              (after?['toi'] as List?)?.contains('Món chặn') == true) {
            return false;
          }
          if (blockDeleteDay5 &&
              after == null &&
              (before?['toi'] as List?)?.contains('Món cho phép') == true) {
            return false;
          }
        }
        return true;
      },
    );
    addTearDown(eng.stop);
    await eng.startSpace('F_MAP');
    await _settle();

    state.setDishes(DateTime(2026, 12, 5), 'toi', ['Món cho phép']);
    state.setDishes(DateTime(2026, 12, 6), 'toi', ['Món chặn']);
    await eng.flush();
    await _settle();

    expect(eng.status.value, SyncStatus.synced);
    final menuDocs = await remote.fetchAll('families/F_MAP/menu');
    expect(menuDocs.keys, contains('2026-12-05'));
    expect(menuDocs.keys, isNot(contains('2026-12-06')));

    // Chặn xoá ngày 2026-12-05 trên server khi xoá trên máy.
    blockDeleteDay5 = true;
    state.setDishes(DateTime(2026, 12, 5), 'toi', []);
    final opsBefore = backend.opsApplied;
    await eng.flush();
    await _settle();
    expect(backend.opsApplied, opsBefore);
    expect(eng.status.value, SyncStatus.synced);
    expect(
      await remote.getDoc('families/F_MAP/menu', '2026-12-05'),
      isNotNull,
    );
  });

  test('không lặp vòng', () async {
    final idle = backend.opsApplied;
    await a.engine.flush();
    await b.engine.flush();
    expect(backend.opsApplied, idle);

    a.state.addTask(_task('t_loop', 'Họp họ đầu năm'));
    await a.engine.flush();
    await _settle();

    final afterA = backend.opsApplied;
    expect(afterA, greaterThan(idle));
    expect(b.state.tasks.map((t) => t.id), contains('t_loop'));

    await b.engine.flush();
    await _settle();
    expect(backend.opsApplied, afterA);

    await a.engine.flush();
    await _settle();
    expect(backend.opsApplied, afterA);
  });

  test('chặn lúc dùng thử', () async {
    await a.state.enterExploreMode();
    final ops = backend.opsApplied;
    a.state.addTask(_task('t_demo', 'Việc mẫu'));
    await a.engine.flush();
    await _settle();
    expect(backend.opsApplied, ops);
    expect(b.state.tasks.map((t) => t.id), isNot(contains('t_demo')));

    await a.engine.stop();
    expect(() => a.engine.startSpace(_clanId), throwsStateError);
    expect(backend.opsApplied, ops);

    // State mới vào dùng thử trực tiếp cũng bị chặn startSpace.
    final exploreDevice = _ClanDevice('E', backend)..createFresh();
    await exploreDevice.state.enterExploreMode();
    expect(() => exploreDevice.engine.startSpace(_clanId), throwsStateError);
    await exploreDevice.engine.stop();
  });

  test(
      'spaceSubKey cho họ: spaceSettings.clan và categoryBudgets.clan sang máy kia, giữ nguyên phần nhà và cá nhân',
      () async {
    b.state.setCategoryBudget('Sách', 150000, space: AppSpace.personal);
    b.state.setCategoryBudget('Điện', 800000, space: AppSpace.family);
    await b.engine.flush();
    await _settle();

    a.state.updateSpaceSettings(
      a.state.spaceSettings(AppSpace.clan).copyWith(name: 'Họ Trần Đông A'),
    );
    a.state.setCategoryBudget('Cà phê', 200000, space: AppSpace.personal);
    a.state.setCategoryBudget('Ăn uống', 3000000, space: AppSpace.family);
    a.state.setCategoryBudget('Giỗ tổ', 5000000, space: AppSpace.clan);
    await a.engine.flush();
    await _settle();

    expect(b.state.spaceSettings(AppSpace.clan).name, 'Họ Trần Đông A');
    expect(b.state.categoryBudgetsFor(AppSpace.clan)['Giỗ tổ'], 5000000);
    expect(
      b.state.categoryBudgetsFor(AppSpace.personal)['Sách'],
      150000,
    );
    expect(b.state.categoryBudgetsFor(AppSpace.family)['Điện'], 800000);
    expect(
      b.state.categoryBudgetsFor(AppSpace.personal).containsKey('Cà phê'),
      isFalse,
    );
    expect(
      b.state.categoryBudgetsFor(AppSpace.family).containsKey('Ăn uống'),
      isFalse,
    );

    final settingsDoc =
        await a.remote.getDoc('clans/$_clanId/spaceSettings', 'value');
    final budgetsDoc =
        await a.remote.getDoc('clans/$_clanId/categoryBudgets', 'value');
    expect(settingsDoc, isNotNull);
    expect(budgetsDoc, isNotNull);
    expect(jsonEncode(budgetsDoc), isNot(contains('Cà phê')));
    expect(jsonEncode(budgetsDoc), isNot(contains('Ăn uống')));
    expect((budgetsDoc!['value'] as Map)['Giỗ tổ'], 5000000);
  });

  test(
      'đồng bộ tên thành viên qua SyncSpaceConfig.clan (blocksDirectSelfWrite, clanPersons.name)',
      () async {
    await a.engine.stop();
    await b.engine.stop();

    final store = MemoryKeyValueStore();
    final d = _ClanDevice('S', backend, store: store);
    var blocked = true;
    String? appliedSelfName;
    d.createFresh(
      blocksDirectSelfWrite: () => blocked,
      selfPersonId: () => d.state.myPersonId,
      applyRemoteSelfName: (name) {
        appliedSelfName = name;
        d.state.applyRemoteMemberSelfName(name);
      },
    );
    final pid = d.state.myPersonId;
    d.state.bindCloudIdentity(
      uid: 'uid_clan_s',
      personId: pid,
      level: SpaceAccessLevel.member,
      familyId: 'F_DUMMY',
    );
    await d.remote.apply([
      UpsertOp('clans/C_SELF/members', 'uid_clan_s', {
        'personId': pid,
        'name': 'Tên Ban Đầu',
        'level': 'member',
      }),
      UpsertOp('clans/C_SELF/clanPersons', pid, {
        'id': pid,
        'name': 'Tên Ban Đầu',
        'relation': 'Tôi',
        'branch': 'Chi 1',
        'generation': 2,
        'side': 'SELF',
      }),
    ], deviceId: 'server');

    await d.start('C_SELF');
    await _settle();

    d.state.updateUserProfile(
      d.state.userProfile.copyWith(fullName: 'Tên Họ Tự Đổi'),
    );
    await d.engine.flush();
    await _settle();

    final memberDoc =
        await d.remote.getDoc('clans/C_SELF/members', 'uid_clan_s');
    expect(memberDoc!['name'], 'Tên Họ Tự Đổi');
    expect(await store.readJson('sync_member_name_C_SELF'),
        {'name': 'Tên Họ Tự Đổi'});

    // Đổi tên offline rồi mở lại dù clanPersons trên server còn tên cũ.
    await d.engine.stop();
    d.state.updateUserProfile(
      d.state.userProfile.copyWith(fullName: 'Tên Họ Offline'),
    );
    await d.state.flushPersistence();

    await d.reopen(
      blocksDirectSelfWrite: () => blocked,
      selfPersonId: () => d.state.myPersonId,
      applyRemoteSelfName: (name) {
        appliedSelfName = name;
        d.state.applyRemoteMemberSelfName(name);
      },
    );
    await d.start('C_SELF');
    await d.engine.flush();
    await _settle();

    expect(appliedSelfName, 'Tên Họ Offline');
    expect(d.state.userProfile.fullName, 'Tên Họ Offline');
    expect(d.state.genealogy.findMember(pid)?.name, 'Tên Họ Offline');
    final memberDoc2 =
        await d.remote.getDoc('clans/C_SELF/members', 'uid_clan_s');
    expect(memberDoc2!['name'], 'Tên Họ Offline');
    await d.engine.stop();
  });

  test(
      'gia phả ảo (clanPersons, clanEdges, treeEdits) qua engine họ và bản ghi hỏng giữ nguyên cây & cạnh',
      () async {
    a.state.genealogy.addMember(const ClanMember(
      id: 'p_root',
      name: 'Cụ Tổ',
      relation: 'Cụ Tổ',
      branch: 'Đại Tôn',
      generation: 1,
      side: 'PATERNAL',
    ));
    a.state.genealogy.addMember(const ClanMember(
      id: 'p_child',
      name: 'Ông Hai',
      relation: 'Con',
      branch: 'Chi 1',
      generation: 2,
      parentId: 'p_root',
      side: 'PATERNAL',
    ));
    a.state.genealogy.addMember(const ClanMember(
      id: 'p_mat',
      name: 'Bà Ngoại Riêng',
      relation: 'Bà ngoại',
      branch: 'Bên Ngoại',
      generation: 1,
      side: 'MATERNAL',
    ));
    await a.engine.flush();
    await _settle();

    expect(b.state.genealogy.findMember('p_root'), isNotNull);
    expect(b.state.genealogy.findMember('p_child'), isNotNull);
    expect(
      b.state.genealogy.findMember('p_root')!.childrenIds,
      contains('p_child'),
    );
    expect(
      b.state.genealogy.edges
          .any((e) => e.from == 'p_root' && e.to == 'p_child'),
      isTrue,
    );
    // Phía ngoại không lên server và không sang máy B.
    expect(b.state.genealogy.findMember('p_mat'), isNull);
    expect(
      await a.remote.getDoc('clans/$_clanId/clanPersons', 'p_mat'),
      isNull,
    );

    // Server có thêm bản ghi clanPersons hỏng cùng bản ghi tốt khi máy C mở mới.
    final serverClient = MemoryRemoteStore.client(backend, 'C_BAD');
    await serverClient.apply([
      const UpsertOp('clans/$_clanId/clanPersons', 'p_good', {
        'id': 'p_good',
        'name': 'Chú Ba',
        'relation': 'Chú',
        'branch': 'Chi 1',
        'generation': 2,
        'side': 'PATERNAL',
      }),
      const UpsertOp('clans/$_clanId/clanPersons', 'p_bad', {
        'id': 'p_bad',
        'name': 'Hỏng',
        'relation': 'Chú',
        'branch': 'Chi 1',
        'generation': 'khong_phai_so',
        'side': 'PATERNAL',
      }),
    ], deviceId: 'C_BAD');
    await _settle();

    // B nhận bản ghi tốt, bỏ qua bản ghi hỏng, giữ nguyên cạnh sẵn có.
    expect(b.state.genealogy.findMember('p_good'), isNotNull);
    expect(b.state.genealogy.findMember('p_bad'), isNull);
    expect(
      b.state.genealogy.edges
          .any((e) => e.from == 'p_root' && e.to == 'p_child'),
      isTrue,
    );

    // Máy D mới tải lúc server đang có bản hỏng cũng giữ nguyên cạnh và không gửi DeleteOp.
    final d = _ClanDevice('D', backend)..createFresh();
    d.state.genealogy.addMember(const ClanMember(
      id: 'd_mat',
      name: 'Ngoại của D',
      relation: 'Ngoại',
      branch: 'Bên Ngoại',
      generation: 1,
      side: 'MATERNAL',
    ));
    await d.start();
    await _settle();
    expect(d.state.genealogy.findMember('p_root'), isNotNull);
    expect(d.state.genealogy.findMember('p_child'), isNotNull);
    expect(d.state.genealogy.findMember('p_good'), isNotNull);
    expect(d.state.genealogy.findMember('p_bad'), isNull);
    expect(d.state.genealogy.findMember('d_mat'), isNotNull);
    expect(
      d.state.genealogy.edges
          .any((e) => e.from == 'p_root' && e.to == 'p_child'),
      isTrue,
    );
    await d.engine.flush();
    await _settle();
    expect(d.remote.allOps.whereType<DeleteOp>(), isEmpty);
    expect(
      await d.remote.getDoc('clans/$_clanId/clanPersons', 'p_bad'),
      isNotNull,
    );
    await d.engine.stop();
  });

  group('T10-M3: giữ lỗi watch khi reattach và xoá lỗi khi hết op cần gửi', () {
    test('_reattachDeadWatches truyền đúng lỗi cho _onWatchError', () async {
      final store = MemoryKeyValueStore();
      final state = FamilyHubState(storage: store)
        ..completeOnboardingCreateNew(
          fullName: 'Người R',
          familyName: 'Nhà R',
        );
      addTearDown(state.dispose);
      final remote = _ReattachErrorRemote(
        MemoryRemoteStore.client(backend, 'R'),
        targetPath: 'clans/C_REATTACH/tasks',
      )..failFetch = false;
      final engine = SyncEngine(
        state: state,
        remote: remote,
        local: store,
        deviceId: 'R',
        space: SyncSpaceConfig.clan(
          state,
          clanSide: () => state.spaceSettings(AppSpace.clan).clanSide,
        ),
        pullRetryInterval: const Duration(hours: 1),
        watchRetryBase: const Duration(hours: 1),
      );
      addTearDown(engine.stop);

      // Đồng bộ lần đầu để dữ liệu nền đã có trên server và shadow.
      await engine.startSpace('C_REATTACH');
      await _settle();
      expect(engine.status.value, SyncStatus.synced);
      await engine.stop();

      // Mở lại lúc mất mạng: watch tasks phát lỗi -> vào _watchRetry; fetchAll tasks ném lỗi offline -> _pulled = false.
      remote.resetForOfflineRestart();
      await engine.startSpace('C_REATTACH');
      await _settle();
      expect(engine.status.value, SyncStatus.offline);

      // Khi tải lại thành công, _reattachDeadWatches gọi _listen(tasks) và bị ném RemotePermissionException đồng bộ.
      remote.failFetch = false;
      remote.throwOnReattach = const RemotePermissionException('watch bị chặn');
      await engine.flush();
      await _settle();

      expect(engine.status.value, SyncStatus.error);
      expect(engine.lastError, isA<RemotePermissionException>());
      expect(engine.isPermissionDenied, isTrue);
    });

    test('hoàn tác hết pending op xoá _lastError quyền từ lần push trước',
        () async {
      final store = MemoryKeyValueStore();
      final state = FamilyHubState(storage: store)
        ..completeOnboardingCreateNew(
          fullName: 'Người P',
          familyName: 'Nhà P',
        );
      addTearDown(state.dispose);
      final remote = _ReattachErrorRemote(
        MemoryRemoteStore.client(backend, 'P'),
        targetPath: 'clans/C_PUSH_CLEAR/tasks',
      )..failFetch = false;
      final engine = SyncEngine(
        state: state,
        remote: remote,
        local: store,
        deviceId: 'P',
        space: SyncSpaceConfig.clan(
          state,
          clanSide: () => state.spaceSettings(AppSpace.clan).clanSide,
        ),
      );
      addTearDown(engine.stop);

      await engine.startSpace('C_PUSH_CLEAR');
      await _settle();
      expect(engine.status.value, SyncStatus.synced);

      // Tạo op bị server từ chối quyền.
      remote.failNextApply = const RemotePermissionException('từ chối ghi');
      state.addTask(_task('t_denied', 'Việc không có quyền'));
      await engine.flush();
      await _settle();

      expect(engine.status.value, SyncStatus.error);
      expect(engine.isPermissionDenied, isTrue);
      expect(engine.lastError, isA<RemotePermissionException>());

      // Hoàn tác trên máy -> ops.isEmpty && !needsMemberNamePush -> xoá lỗi.
      state.removeTask('t_denied');
      await engine.flush();
      await _settle();

      expect(engine.lastError, isNull);
      expect(engine.isPermissionDenied, isFalse);
      expect(engine.status.value, SyncStatus.synced);
    });
  });
}

class _ReattachErrorRemote implements RemoteStore {
  _ReattachErrorRemote(this._inner, {required this.targetPath});
  final MemoryRemoteStore _inner;
  final String targetPath;
  bool failFetch = true;
  int _watchCount = 0;
  Object? throwOnReattach;
  Object? failNextApply;

  void resetForOfflineRestart() {
    failFetch = true;
    _watchCount = 0;
    throwOnReattach = null;
  }

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) {
    final err = failNextApply;
    if (err != null) {
      failNextApply = null;
      return Future.error(err);
    }
    return _inner.apply(ops, deviceId: deviceId);
  }

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) {
    if (collectionPath == targetPath) {
      _watchCount++;
      if (_watchCount == 1 && failFetch) {
        return Stream.error(StateError('watch đầu lỗi'));
      }
      if (_watchCount >= 2 && throwOnReattach != null) {
        throw throwOnReattach!;
      }
    }
    return _inner.watch(collectionPath, filter: filter);
  }

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String collectionPath, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) {
    if (collectionPath == targetPath && failFetch) {
      return Future.error(const RemoteOfflineException());
    }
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
