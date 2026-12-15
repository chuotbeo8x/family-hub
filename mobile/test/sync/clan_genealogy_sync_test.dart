import 'dart:async';
import 'dart:convert';

import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/sync/sync_space.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:flutter_test/flutter_test.dart';

const _clanId = 'C1';

class _RecordingRemote implements RemoteStore {
  _RecordingRemote(this._inner);

  final MemoryRemoteStore _inner;
  final List<List<RemoteOp>> batches = [];

  bool get offline => _inner.offline;
  set offline(bool v) => _inner.offline = v;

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

class _GenealogyDevice {
  _GenealogyDevice(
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
    required String fullName,
    String phone = '',
    String province = '',
  }) {
    state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(
      fullName: fullName,
      phone: phone,
      province: province,
      familyName: 'Nhà $id',
    );
    _wire();
  }

  Future<void> reopen() async {
    state = FamilyHubState(storage: store);
    await state.loadFromStorage();
    _wire();
  }

  void _wire() {
    remote = _RecordingRemote(MemoryRemoteStore.client(backend, id));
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

  Future<void> start([String cid = _clanId]) => engine.startSpace(cid);

  Future<void> close() async {
    await engine.stop();
    await state.flushPersistence();
    state.dispose();
  }
}

Future<void> _settle() async {
  for (var i = 0; i < 25; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

ClanMember _member(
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
  String biography = '',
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
      biography: biography,
    );

void main() {
  late MemoryBackend backend;
  late _GenealogyDevice a;
  late _GenealogyDevice b;

  setUp(() async {
    backend = MemoryBackend();
    a = _GenealogyDevice('A', backend)
      ..createFresh(fullName: 'Thư ký A', phone: '0901111111', province: 'Hà Nội');
    b = _GenealogyDevice('B', backend)
      ..createFresh(fullName: 'Thư ký B', phone: '0902222222', province: 'Nam Định');
    await a.start();
    await b.start();
    await _settle();
  });

  tearDown(() async {
    await a.close();
    await b.close();
  });

  void seedSharedTree() {
    a.state.genealogy.addMember(_member(
      'p_root',
      'Cụ Khởi Tổ',
      relation: 'Cụ tổ',
      branch: 'Đại Tôn',
      generation: 1,
      birthYear: 1900,
    ));
    a.state.genealogy.addMember(_member(
      'p_x',
      'Ông X',
      relation: 'Con trưởng',
      branch: 'Chi 1',
      generation: 2,
      birthYear: 1930,
      parentId: 'p_root',
    ));
    a.state.genealogy.addMember(_member(
      'p_y',
      'Ông Y',
      relation: 'Con thứ',
      branch: 'Chi 2',
      generation: 2,
      birthYear: 1935,
      parentId: 'p_root',
    ));
  }

  test('sửa hai người khác nhau', () async {
    seedSharedTree();
    await a.engine.flush();
    await _settle();

    expect(b.state.genealogy.findMember('p_x'), isNotNull);
    expect(b.state.genealogy.findMember('p_y'), isNotNull);

    a.state.genealogy.updateMember(
      a.state.genealogy.findMember('p_x')!.copyWith(
            biography: 'Người lập nhà thờ Chi 1.',
          ),
    );
    b.state.genealogy.updateMember(
      b.state.genealogy.findMember('p_y')!.copyWith(
            birthYear: 1938,
          ),
    );

    await Future.wait([a.engine.flush(), b.engine.flush()]);
    await _settle();
    await Future.wait([a.engine.flush(), b.engine.flush()]);
    await _settle();

    for (final dev in [a, b]) {
      expect(
        dev.state.genealogy.findMember('p_x')!.biography,
        'Người lập nhà thờ Chi 1.',
        reason: dev.id,
      );
      expect(
        dev.state.genealogy.findMember('p_y')!.birthYear,
        1938,
        reason: dev.id,
      );
    }
  });

  test('cùng thêm con cho một cụ (khi mất mạng rồi có mạng)', () async {
    seedSharedTree();
    await a.engine.flush();
    await _settle();
    expect(b.state.genealogy.findMember('p_root'), isNotNull);

    a.remote.offline = true;
    b.remote.offline = true;

    final pOnA = a.state.genealogy.findMember('p_root')!;
    final pOnB = b.state.genealogy.findMember('p_root')!;
    // Thêm con trực tiếp bằng addChildOf không truyền id sẵn: không được trùng id.
    expect(
      a.state.genealogy
          .addChildOf(pOnA, name: 'Con A Offline', gender: 'male')
          .valid,
      isTrue,
    );
    expect(
      b.state.genealogy
          .addChildOf(pOnB, name: 'Con B Offline', gender: 'female')
          .valid,
      isTrue,
    );
    // Đồng thời kiểm thêm cặp id c1/c2 tường minh.
    expect(
      a.state.genealogy
          .addChildOf(pOnA, id: 'c1', name: 'Cụ Con 1', gender: 'male')
          .valid,
      isTrue,
    );
    expect(
      b.state.genealogy
          .addChildOf(pOnB, id: 'c2', name: 'Cụ Con 2', gender: 'female')
          .valid,
      isTrue,
    );

    final autoChildA =
        a.state.genealogy.members.singleWhere((m) => m.name == 'Con A Offline');
    final autoChildB =
        b.state.genealogy.members.singleWhere((m) => m.name == 'Con B Offline');
    expect(autoChildA.id, isNot(autoChildB.id));

    await a.engine.flush();
    await b.engine.flush();
    expect(a.engine.status.value, SyncStatus.offline);
    expect(b.engine.status.value, SyncStatus.offline);

    a.remote.offline = false;
    b.remote.offline = false;
    await a.engine.flush();
    await _settle();
    await b.engine.flush();
    await _settle();

    for (final dev in [a, b]) {
      final root = dev.state.genealogy.findMember('p_root')!;
      expect(
        root.childrenIds,
        containsAll(['p_x', 'p_y', 'c1', 'c2', autoChildA.id, autoChildB.id]),
        reason: dev.id,
      );
      expect(
        dev.state.genealogy.edges
            .any((e) => e.from == 'p_root' && e.to == 'c1'),
        isTrue,
        reason: dev.id,
      );
      expect(
        dev.state.genealogy.edges
            .any((e) => e.from == 'p_root' && e.to == 'c2'),
        isTrue,
        reason: dev.id,
      );
    }

    // Kiểm tra thêm trường hợp mở lại app sau khi thêm con offline (_pull rồi _push).
    await a.engine.stop();
    await b.engine.stop();
    a.state.genealogy.addChildOf(
      a.state.genealogy.findMember('p_x')!,
      id: 'c_reopen_a',
      name: 'Cháu A',
      gender: 'male',
    );
    b.state.genealogy.addChildOf(
      b.state.genealogy.findMember('p_x')!,
      id: 'c_reopen_b',
      name: 'Cháu B',
      gender: 'female',
    );
    await a.state.flushPersistence();
    await b.state.flushPersistence();

    await a.reopen();
    await b.reopen();
    await a.start();
    await _settle();
    await b.start();
    await _settle();

    expect(
      a.state.genealogy.findMember('p_x')!.childrenIds,
      containsAll(['c_reopen_a', 'c_reopen_b']),
    );
    expect(
      b.state.genealogy.findMember('p_x')!.childrenIds,
      containsAll(['c_reopen_a', 'c_reopen_b']),
    );
  });

  test('cùng sửa một người: hai máy giống nhau và chỉ một bản ghi', () async {
    seedSharedTree();
    await a.engine.flush();
    await _settle();

    a.state.genealogy.updateMember(
      a.state.genealogy.findMember('p_x')!.copyWith(name: 'Ông X (Tên A)'),
    );
    b.state.genealogy.updateMember(
      b.state.genealogy.findMember('p_x')!.copyWith(name: 'Ông X (Tên B)'),
    );

    await Future.wait([a.engine.flush(), b.engine.flush()]);
    await _settle();
    await Future.wait([a.engine.flush(), b.engine.flush()]);
    await _settle();

    expect(a.state.genealogy.members.where((m) => m.id == 'p_x'), hasLength(1));
    expect(b.state.genealogy.members.where((m) => m.id == 'p_x'), hasLength(1));
    expect(
      a.state.genealogy.findMember('p_x')!.name,
      b.state.genealogy.findMember('p_x')!.name,
    );
    final serverPersons = await a.remote.fetchAll('clans/$_clanId/clanPersons');
    expect(serverPersons.keys.where((id) => id == 'p_x'), hasLength(1));
  });

  test('xoá người: bỏ người, cạnh liên quan và clear parentId/spouseId giống một máy',
      () async {
    seedSharedTree();
    a.state.genealogy.addMember(_member(
      'p_sp',
      'Bà X',
      relation: 'Vợ',
      branch: 'Chi 1',
      generation: 2,
      spouseId: 'p_x',
      side: 'SPOUSE',
      gender: 'female',
    ));
    a.state.genealogy.addMember(_member(
      'p_child',
      'Cháu Con X',
      relation: 'Con',
      branch: 'Chi 1',
      generation: 3,
      parentId: 'p_x',
    ));
    await a.engine.flush();
    await _settle();

    expect(b.state.genealogy.findMember('p_x'), isNotNull);
    expect(b.state.genealogy.findMember('p_child')!.parentId, 'p_x');
    expect(b.state.genealogy.findMember('p_sp')!.spouseId, 'p_x');

    // So sánh với kết quả xoá trực tiếp trên một máy riêng.
    final single = GenealogyState();
    single.loadFromJson(a.state.genealogy.toJson());
    single.removeMember('p_x');

    a.state.genealogy.removeMember('p_x');
    await a.engine.flush();
    await _settle();

    expect(b.state.genealogy.findMember('p_x'), isNull);
    expect(
      b.state.genealogy.edges.any((e) => e.from == 'p_x' || e.to == 'p_x'),
      isFalse,
    );
    expect(b.state.genealogy.findMember('p_child')!.parentId, isNull);
    expect(
      b.state.genealogy.findMember('p_child')!.parentId,
      single.findMember('p_child')!.parentId,
    );
    expect(b.state.genealogy.findMember('p_sp')!.spouseId, isNull);
    expect(
      b.state.genealogy.findMember('p_root')!.childrenIds,
      isNot(contains('p_x')),
    );
    expect(
      await a.remote.getDoc('clans/$_clanId/clanPersons', 'p_x'),
      isNull,
    );

    // Trường hợp xoá song song khi máy kia vừa sửa tên con của người bị xoá.
    a.state.genealogy.addMember(_member(
      'p_del',
      'Người Sẽ Xoá',
      parentId: 'p_root',
    ));
    a.state.genealogy.addMember(_member(
      'p_kid',
      'Con Người Sẽ Xoá',
      parentId: 'p_del',
    ));
    await a.engine.flush();
    await _settle();
    expect(b.state.genealogy.findMember('p_kid')!.parentId, 'p_del');

    a.remote.offline = true;
    b.remote.offline = true;
    a.state.genealogy.removeMember('p_del');
    b.state.genealogy.updateMember(
      b.state.genealogy.findMember('p_kid')!.copyWith(name: 'Con (Đã đổi tên)'),
    );
    a.remote.offline = false;
    await a.engine.flush();
    b.remote.offline = false;
    await _settle();
    await b.engine.flush();
    await _settle();

    expect(a.state.genealogy.findMember('p_del'), isNull);
    expect(b.state.genealogy.findMember('p_del'), isNull);
    expect(a.state.genealogy.findMember('p_kid')!.parentId, isNull);
    expect(b.state.genealogy.findMember('p_kid')!.parentId, isNull);

    // Trường hợp B thêm con mới dưới p_del2 lúc offline trong khi A xoá p_del2,
    // và B đẩy trước A: B vẫn tự xoá parentId trỏ tới người đã mất và đẩy lại cho A khớp.
    a.state.genealogy.addMember(_member(
      'p_del2',
      'Người Sẽ Xoá 2',
      parentId: 'p_root',
    ));
    await a.engine.flush();
    await _settle();

    a.remote.offline = true;
    b.remote.offline = true;
    a.state.genealogy.removeMember('p_del2');
    b.state.genealogy.addChildOf(
      b.state.genealogy.findMember('p_del2')!,
      id: 'p_kid_b',
      name: 'Con Thêm Trên B',
      gender: 'male',
    );
    b.remote.offline = false;
    await b.engine.flush();
    a.remote.offline = false;
    await _settle();
    await a.engine.flush();
    await _settle();
    // Chờ vượt qua debounce 800 ms để B tự đẩy lại p_kid_b (parentId: null)
    // sau khi xử lý cascade xoá p_del2 từ A mà không cần flush thủ công.
    await Future<void>.delayed(const Duration(milliseconds: 950));
    await _settle();

    expect(a.state.genealogy.findMember('p_del2'), isNull);
    expect(b.state.genealogy.findMember('p_del2'), isNull);
    expect(
      await a.remote.getDoc('clans/$_clanId/clanPersons', 'p_del2'),
      isNull,
    );
    expect(b.state.genealogy.findMember('p_kid_b')!.parentId, isNull);
    expect(a.state.genealogy.findMember('p_kid_b')!.parentId, isNull);
    expect(
      (await a.remote.getDoc('clans/$_clanId/clanPersons', 'p_kid_b'))![
          'parentId'],
      isNull,
    );
    expect(
      a.state.genealogy.edges
          .any((e) => e.from == 'p_del2' || e.to == 'p_del2'),
      isFalse,
    );
    expect(
      b.state.genealogy.edges
          .any((e) => e.from == 'p_del2' || e.to == 'p_del2'),
      isFalse,
    );
    final serverEdges = await a.remote.fetchAll('clans/$_clanId/clanEdges');
    expect(
      serverEdges.values
          .any((e) => e['from'] == 'p_del2' || e['to'] == 'p_del2'),
      isFalse,
    );
  });

  test(
      'xoá người khi máy kia tắt app: mở lại (_pull rồi _push) không giữ cạnh lơ lửng của người đã xoá',
      () async {
    seedSharedTree();
    a.state.genealogy.addMember(_member(
      'p_del2',
      'Người Sẽ Xoá 2',
      parentId: 'p_root',
    ));
    await a.engine.flush();
    await _settle();
    expect(b.state.genealogy.findMember('p_del2'), isNotNull);

    // B tắt app (không còn watch), ở offline thêm con p_kid_b và vợ/chồng cho p_del2 rồi lưu máy.
    await b.engine.stop();
    b.state.genealogy.addChildOf(
      b.state.genealogy.findMember('p_del2')!,
      id: 'p_kid_b',
      name: 'Con Thêm Lúc Tắt',
      gender: 'male',
    );
    b.state.genealogy.addSpouseOf(
      b.state.genealogy.findMember('p_del2')!,
      name: 'Vợ Thêm Lúc Tắt',
    );
    expect(
      b.state.genealogy.edges.any(
        (e) =>
            e.type == 'PARENT_CHILD' &&
            e.from == 'p_del2' &&
            e.to == 'p_kid_b',
      ),
      isTrue,
    );
    expect(
      b.state.genealogy.edges
          .any((e) => e.type == 'SPOUSE' && (e.from == 'p_del2' || e.to == 'p_del2')),
      isTrue,
    );
    await b.state.flushPersistence();
    b.state.dispose();

    // Trong lúc B tắt app, A xoá p_del2 và đẩy lên server.
    a.state.genealogy.removeMember('p_del2');
    await a.engine.flush();
    await _settle();

    // B mở lại app từ dữ liệu lưu trên máy: startSpace chạy _pull() rồi _push().
    await b.reopen();
    await b.start();
    await _settle();

    expect(a.state.genealogy.findMember('p_del2'), isNull);
    expect(b.state.genealogy.findMember('p_del2'), isNull);
    expect(
      await a.remote.getDoc('clans/$_clanId/clanPersons', 'p_del2'),
      isNull,
    );
    expect(b.state.genealogy.findMember('p_kid_b')!.parentId, isNull);
    expect(a.state.genealogy.findMember('p_kid_b')!.parentId, isNull);
    expect(
      (await a.remote.getDoc('clans/$_clanId/clanPersons', 'p_kid_b'))![
          'parentId'],
      isNull,
    );
    expect(
      b.state.genealogy.edges
          .any((e) => e.from == 'p_del2' || e.to == 'p_del2'),
      isFalse,
    );
    expect(
      a.state.genealogy.edges
          .any((e) => e.from == 'p_del2' || e.to == 'p_del2'),
      isFalse,
    );
    final serverEdges = await a.remote.fetchAll('clans/$_clanId/clanEdges');
    expect(
      serverEdges.values
          .any((e) => e['from'] == 'p_del2' || e['to'] == 'p_del2'),
      isFalse,
    );
    expect(
      serverEdges.keys.any((id) => id.contains('p_del2')),
      isFalse,
    );
    final spouseOnB = b.state.genealogy.members
        .singleWhere((m) => m.name == 'Vợ Thêm Lúc Tắt');
    final spouseOnA = a.state.genealogy.findMember(spouseOnB.id);
    expect(spouseOnA, isNotNull);
    expect(spouseOnB.spouseId, isNull);
    expect(spouseOnA!.spouseId, isNull);

    final opsAfter = backend.opsApplied;
    await a.engine.flush();
    await b.engine.flush();
    await _settle();
    expect(backend.opsApplied, opsAfter);
  });

  test('người tôi không đổi và không ghi đè hồ sơ cá nhân', () async {
    a.state.genealogy.addMember(_member(
      'mA',
      'Nguyễn Văn A',
      relation: 'Anh',
      side: 'PATERNAL',
    ));
    a.state.genealogy.addMember(_member(
      'mB',
      'Nguyễn Văn B',
      relation: 'Em',
      side: 'PATERNAL',
    ));
    await a.engine.flush();
    await _settle();

    b.state.linkMyGenealogyMember('mB');
    b.state.updateUserProfile(
      b.state.userProfile.copyWith(
        fullName: 'Hồ Sơ Riêng B',
        phone: '0988777666',
        province: 'Hải Phòng',
      ),
    );
    await b.engine.flush();
    await _settle();

    expect(b.state.genealogy.egoMemberId, 'mB');
    expect(b.state.userProfile.linkedGenealogyMemberId, 'mB');

    // A chọn ego là mA và sửa nhiều người trên cây (kể cả sửa bản ghi mB trên cây).
    a.state.linkMyGenealogyMember('mA');
    a.state.genealogy.updateMember(
      a.state.genealogy.findMember('mA')!.copyWith(biography: 'Tiểu sử A'),
    );
    a.state.genealogy.updateMember(
      a.state.genealogy.findMember('mB')!.copyWith(
            name: 'Tên Trên Cây Đổi',
            phone: '0900000999',
            province: 'Cà Mau',
          ),
    );
    a.state.genealogy.addMember(_member('mC', 'Chú C', branch: 'Chi 1'));
    await a.engine.flush();
    await _settle();

    expect(b.state.genealogy.findMember('mC'), isNotNull);
    expect(b.state.genealogy.egoMemberId, 'mB');
    expect(b.state.userProfile.linkedGenealogyMemberId, 'mB');
    expect(b.state.userProfile.fullName, 'Hồ Sơ Riêng B');
    expect(b.state.userProfile.phone, '0988777666');
    expect(b.state.userProfile.province, 'Hải Phòng');

    // Mở lại máy B (_pull) cũng giữ nguyên egoMemberId và hồ sơ.
    await b.state.flushPersistence();
    await b.engine.stop();
    await b.reopen();
    await b.start();
    await _settle();

    expect(b.state.genealogy.egoMemberId, 'mB');
    expect(b.state.userProfile.linkedGenealogyMemberId, 'mB');
    expect(b.state.userProfile.fullName, 'Hồ Sơ Riêng B');
    expect(b.state.userProfile.phone, '0988777666');
    expect(b.state.userProfile.province, 'Hải Phòng');
  });

  test('phía ngoại không lên server', () async {
    seedSharedTree();
    a.state.genealogy.addMember(_member(
      'p_mat_root',
      'Ông Ngoại',
      relation: 'Ông ngoại',
      branch: 'Bên Ngoại',
      generation: 1,
      side: 'MATERNAL',
    ));
    a.state.genealogy.addMember(_member(
      'p_mat_child',
      'Mẹ Vợ',
      relation: 'Mẹ vợ',
      branch: 'Bên Ngoại',
      generation: 2,
      parentId: 'p_mat_root',
      side: 'MATERNAL',
      gender: 'female',
    ));
    await a.engine.flush();
    await _settle();

    final serverPersons = await a.remote.fetchAll('clans/$_clanId/clanPersons');
    final serverEdges = await a.remote.fetchAll('clans/$_clanId/clanEdges');
    final serverEdits = await a.remote.fetchAll('clans/$_clanId/treeEdits');

    expect(serverPersons.keys, isNot(contains('p_mat_root')));
    expect(serverPersons.keys, isNot(contains('p_mat_child')));
    expect(
      serverEdges.values.any(
        (e) =>
            e['from'] == 'p_mat_root' ||
            e['to'] == 'p_mat_root' ||
            e['from'] == 'p_mat_child' ||
            e['to'] == 'p_mat_child',
      ),
      isFalse,
    );
    expect(
      serverEdits.values.any(
        (e) =>
            e['personId'] == 'p_mat_root' || e['personId'] == 'p_mat_child',
      ),
      isFalse,
    );

    expect(b.state.genealogy.findMember('p_mat_root'), isNull);
    expect(b.state.genealogy.findMember('p_mat_child'), isNull);
    expect(a.state.genealogy.findMember('p_mat_root'), isNotNull);
    expect(a.state.genealogy.findMember('p_mat_child'), isNotNull);
  });

  test('lịch sử sửa đi theo và treeEdits chỉ thêm, máy giữ tối đa 500 bản',
      () async {
    seedSharedTree();
    await a.engine.flush();
    await _settle();

    a.state.genealogy.updateMember(
      a.state.genealogy.findMember('p_x')!.copyWith(
            name: 'Ông X Đã Đổi',
            biography: 'Sửa từ A',
          ),
    );
    await a.engine.flush();
    await _settle();

    final histOnB = b.state.genealogy.historyOf('p_x');
    expect(histOnB, isNotEmpty);
    expect(histOnB.any((e) => e.byName == 'Thư ký A' && e.action == 'edit'),
        isTrue);
    expect(
      histOnB.any((e) =>
          e.detail.contains('tên') && e.detail.contains('tiểu sử')),
      isTrue,
    );

    // Đẩy > 500 bản ghi sửa trên máy A: máy giữ tối đa 500 bản mới nhất,
    // server không cắt bớt và không nhận DeleteOp nào trên treeEdits.
    final pY = a.state.genealogy.findMember('p_y')!;
    for (var i = 0; i < 505; i++) {
      a.state.genealogy.updateMember(
        a.state.genealogy.findMember('p_y')!.copyWith(
              biography: 'Sửa lần $i',
            ),
      );
      if (i % 100 == 99) {
        await a.engine.flush();
        await _settle();
      }
    }
    await a.engine.flush();
    await _settle();
    expect(pY.id, 'p_y');

    expect(a.state.genealogy.history.length, 500);
    expect(b.state.genealogy.history.length, 500);

    final serverEdits = await a.remote.fetchAll('clans/$_clanId/treeEdits');
    expect(serverEdits.length, greaterThan(500));

    final deleteTreeEditOps = [
      ...a.remote.allOps,
      ...b.remote.allOps,
    ].whereType<DeleteOp>().where((op) => op.path.endsWith('/treeEdits'));
    expect(deleteTreeEditOps, isEmpty);
  });

  test('dữ liệu dùng thử không phát localChanges và không lên server',
      () async {
    final opsBefore = backend.opsApplied;

    final explore = FamilyHubState.sample(isExploreMode: true);
    addTearDown(explore.dispose);
    var exploreEmissions = 0;
    final sub1 = explore.localChanges.listen((_) => exploreEmissions++);
    addTearDown(sub1.cancel);

    final m1 = explore.genealogy.findMember('m1')!;
    explore.genealogy.updateMember(m1.copyWith(biography: 'Sửa thử mẫu'));
    explore.genealogy.addChildOf(m1, name: 'Con mẫu', gender: 'male');
    explore.genealogy.removeMember('m8');
    await _settle();

    expect(exploreEmissions, 0);

    final exploreEngine = SyncEngine(
      state: explore,
      remote: MemoryRemoteStore.client(backend, 'EXP'),
      local: MemoryKeyValueStore(),
      deviceId: 'EXP',
      space: SyncSpaceConfig.clan(
        explore,
        clanSide: () => explore.spaceSettings(AppSpace.clan).clanSide,
      ),
    );
    addTearDown(exploreEngine.stop);
    expect(() => exploreEngine.startSpace(_clanId), throwsStateError);
    expect(backend.opsApplied, opsBefore);

    // State thật chuyển sang chế độ Dùng thử cũng không phát localChanges khi sửa cây
    // và không ghi gì lên server dù engine đang giữ tham chiếu.
    var aEmissions = 0;
    final sub2 = a.state.localChanges.listen((_) => aEmissions++);
    addTearDown(sub2.cancel);
    await a.state.enterExploreMode();
    final sampleM4 = a.state.genealogy.findMember('m4')!;
    a.state.genealogy.updateMember(sampleM4.copyWith(biography: 'Đổi thử'));
    await a.engine.flush();
    await _settle();

    expect(aEmissions, 0);
    expect(backend.opsApplied, opsBefore);
    expect(await a.remote.getDoc('clans/$_clanId/clanPersons', 'm1'), isNull);
  });

  test(
      'sửa gia phả phát localChanges (tự đồng bộ) và nhận từ xa không phát ngược hay lặp vòng',
      () async {
    var aLocalEvents = 0;
    var bLocalEvents = 0;
    final subA = a.state.localChanges.listen((_) => aLocalEvents++);
    final subB = b.state.localChanges.listen((_) => bLocalEvents++);
    addTearDown(subA.cancel);
    addTearDown(subB.cancel);

    final idleOps = backend.opsApplied;

    // Sửa trực tiếp trên genealogy của A (không gọi a.engine.flush() thủ công!):
    // _onGenealogyChanged phải phát localChanges để SyncEngine tự đẩy sau debounce.
    a.state.genealogy.addMember(_member('p_auto', 'Cụ Tự Động'));
    await _settle();
    expect(aLocalEvents, greaterThan(0));

    // Chờ vượt qua debounce 800 ms của SyncEngine để xác nhận luồng tự đồng bộ chạy thật.
    await Future<void>.delayed(const Duration(milliseconds: 950));
    await _settle();

    expect(b.state.genealogy.findMember('p_auto'), isNotNull);
    expect(bLocalEvents, 0);

    final afterSyncOps = backend.opsApplied;
    expect(afterSyncOps, greaterThan(idleOps));

    // B flush lại không gửi thao tác nào; B cũng không phát localChanges.
    await b.engine.flush();
    await _settle();
    expect(bLocalEvents, 0);
    expect(backend.opsApplied, afterSyncOps);

    // A sửa tiếp qua updateMember và removeMember đều phát localChanges.
    final prevAEvents = aLocalEvents;
    a.state.genealogy.updateMember(
      a.state.genealogy.findMember('p_auto')!.copyWith(name: 'Cụ Tự Động Mới'),
    );
    await _settle();
    expect(aLocalEvents, greaterThan(prevAEvents));

    final prevAEvents2 = aLocalEvents;
    a.state.genealogy.removeMember('p_auto');
    await _settle();
    expect(aLocalEvents, greaterThan(prevAEvents2));

    await a.engine.flush();
    await _settle();
    expect(b.state.genealogy.findMember('p_auto'), isNull);
    expect(bLocalEvents, 0);
  });

  test('bản ghi hỏng trong clanPersons hoặc clanEdges không làm hỏng cây hiện tại',
      () async {
    seedSharedTree();
    await a.engine.flush();
    await _settle();

    final bBeforeJson = jsonEncode(b.state.genealogy.toJson());
    var bLocalEvents = 0;
    final subB = b.state.localChanges.listen((_) => bLocalEvents++);
    addTearDown(subB.cancel);

    // Gửi trực tiếp một cạnh hỏng (thiếu type) qua live watch: cây trên B giữ nguyên.
    final rogue = MemoryRemoteStore.client(backend, 'ROGUE');
    await rogue.apply([
      const UpsertOp('clans/$_clanId/clanEdges', 'bad_edge', {
        'from': 'p_root',
        'to': 'p_x',
      }),
    ], deviceId: 'ROGUE');
    await _settle();

    expect(jsonEncode(b.state.genealogy.toJson()), bBeforeJson);
    expect(bLocalEvents, 0);

    // Gửi lô trộn một người tốt và một người hỏng qua live watch:
    // người tốt được nhận, người hỏng bị bỏ qua, cây & cạnh cũ vẫn nguyên vẹn.
    await rogue.apply([
      const UpsertOp('clans/$_clanId/clanPersons', 'p_good_live', {
        'id': 'p_good_live',
        'name': 'Chú Tốt',
        'relation': 'Chú',
        'branch': 'Chi 1',
        'generation': 2,
        'parentId': 'p_root',
        'side': 'PATERNAL',
      }),
      const UpsertOp('clans/$_clanId/clanPersons', 'p_bad_live', {
        'id': 'p_bad_live',
        'name': 'Người Hỏng',
        'relation': 'Chú',
        'branch': 'Chi 1',
        'generation': 'sai_kieu',
        'side': 'PATERNAL',
      }),
    ], deviceId: 'ROGUE');
    await _settle();

    expect(b.state.genealogy.findMember('p_good_live'), isNotNull);
    expect(b.state.genealogy.findMember('p_bad_live'), isNull);
    expect(b.state.genealogy.findMember('p_root')!.childrenIds,
        containsAll(['p_x', 'p_y', 'p_good_live']));
    expect(bLocalEvents, 0);

    // B flush không gửi DeleteOp xoá bản ghi server và không lỗi.
    await b.engine.flush();
    await _settle();
    expect(b.remote.allOps.whereType<DeleteOp>(), isEmpty);
    expect(
      await b.remote.getDoc('clans/$_clanId/clanPersons', 'p_bad_live'),
      isNotNull,
    );
  });

  test(
      'T2-M3: applyRemoteJson rollback khôi phục genealogy trước khi dựng lại registry người',
      () {
    final s = FamilyHubState()
      ..completeOnboardingCreateNew(
        fullName: 'Người kiểm tra',
        familyName: 'Nhà test',
      );
    addTearDown(s.dispose);
    s.genealogy.addMember(_member('p_root', 'Cụ Tổ', branch: 'Đại Tôn', generation: 1));
    final personsBefore = [
      for (final p in s.allPersons) p.toJson(),
    ];

    expect(
      () => s.applyRemoteJson({
        'persons': personsBefore,
        'genealogy': {
          ...s.genealogy.toJson(),
          'members': [
            ...s.genealogy.toJson()['members'] as List,
            {
              'id': 'p_rogue_rollback',
              'name': 'Người Lọt Lỗi',
              'relation': 'Con',
              'branch': 'Chi 1',
              'generation': 2,
              'side': 'PATERNAL',
            },
          ],
        },
        'clanEdges': 'KHONG_PHAI_DANH_SACH',
      }),
      throwsFormatException,
    );

    expect(s.genealogy.findMember('p_rogue_rollback'), isNull);
    expect(s.personForId('p_rogue_rollback'), isNull);
    expect(s.allPersons.map((p) => p.id).toSet(),
        personsBefore.map((p) => p['id'] as String).toSet());
  });

  test(
      'M-07: mở lại app sau khi thêm cha (addParentOf) và con theo mẹ (motherId) cho người đã bị xoá ở máy khác không làm sống lại người đã xoá',
      () async {
    seedSharedTree();
    a.state.genealogy.addMember(_member(
      'p_mom',
      'Bà Mẹ Sẽ Xoá',
      branch: 'Chi 1',
      generation: 2,
      gender: 'female',
      parentId: 'p_root',
    ));
    await a.engine.flush();
    await _settle();
    expect(b.state.genealogy.findMember('p_mom'), isNotNull);

    await b.engine.stop();
    b.state.genealogy.addParentOf(
      b.state.genealogy.findMember('p_x')!,
      name: 'Cụ Cha Thêm Offline',
      birthYear: 1920,
    );
    b.state.genealogy.addChildOf(
      b.state.genealogy.findMember('p_root')!,
      id: 'p_child_mom',
      name: 'Con Gắn Mẹ Bị Xoá',
      gender: 'male',
      motherId: 'p_mom',
    );
    await b.state.flushPersistence();
    b.state.dispose();

    // A xoá p_x và p_mom trên server trong lúc B tắt app.
    a.state.genealogy.removeMember('p_x');
    a.state.genealogy.removeMember('p_mom');
    await a.engine.flush();
    await _settle();

    await b.reopen();
    await b.start();
    await _settle();

    expect(b.state.genealogy.findMember('p_x'), isNull);
    expect(b.state.genealogy.findMember('p_mom'), isNull);
    expect(
      await a.remote.getDoc('clans/$_clanId/clanPersons', 'p_x'),
      isNull,
    );
    expect(
      await a.remote.getDoc('clans/$_clanId/clanPersons', 'p_mom'),
      isNull,
    );
    final childOnB = b.state.genealogy.findMember('p_child_mom')!;
    expect(childOnB.motherId, isNull);
    final serverEdges = await a.remote.fetchAll('clans/$_clanId/clanEdges');
    expect(
      serverEdges.values.any((e) =>
          e['from'] == 'p_x' ||
          e['to'] == 'p_x' ||
          e['from'] == 'p_mom' ||
          e['to'] == 'p_mom'),
      isFalse,
    );
  });
}
