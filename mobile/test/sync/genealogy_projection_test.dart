import 'dart:convert';

import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/sync/genealogy_projection.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('genealogy_projection', () {
    test('mỗi người một bản ghi, không có childrenIds', () {
      final g = GenealogyState()
        ..addMember(const ClanMember(
          id: 'p1',
          name: 'Cụ Tổ',
          relation: 'Cụ Tổ',
          branch: 'Đại Tôn',
          generation: 1,
          side: 'PATERNAL',
          phone: '0901111222',
        ))
        ..addMember(const ClanMember(
          id: 'p2',
          name: 'Ông Hai',
          relation: 'Con',
          branch: 'Chi 2 (Thứ)',
          generation: 2,
          parentId: 'p1',
          side: 'PATERNAL',
          phone: '0903333444',
        ))
        ..addMember(const ClanMember(
          id: 'p3',
          name: 'Cháu Ba',
          relation: 'Cháu',
          branch: 'Chi 2 (Thứ)',
          generation: 3,
          parentId: 'p2',
          side: 'SELF',
        ));

      final projected = projectGenealogy(g.toJson(), clanSide: 'noi');
      final persons = (projected['clanPersons'] as List)
          .cast<Map<String, dynamic>>();
      final edges = (projected['clanEdges'] as List)
          .cast<Map<String, dynamic>>();

      expect(persons, hasLength(3));
      for (final p in persons) {
        expect(p.containsKey('childrenIds'), isFalse);
        expect(p.containsKey('branchKey'), isTrue);
      }
      final p2 = persons.firstWhere((p) => p['id'] == 'p2');
      expect(p2['branchKey'], 'chi 2');
      // DEC-006: vẫn giữ nguyên phone trong dữ liệu đồng bộ, UI kiểm soát ẩn/hiện.
      expect(p2['phone'], '0903333444');

      expect(edges, hasLength(2));
      for (final e in edges) {
        expect((e['id'] as String?)?.isNotEmpty, isTrue);
      }
    });

    test('phía ngoại ở lại máy khi họ nội, và ngược lại khi họ ngoại', () {
      final g = GenealogyState()
        ..addMember(const ClanMember(
          id: 'pat1',
          name: 'Ông Nội',
          relation: 'Ông nội',
          branch: 'Chi 1',
          generation: 1,
          side: 'PATERNAL',
        ))
        ..addMember(const ClanMember(
          id: 'self1',
          name: 'Tôi',
          relation: 'Tôi',
          branch: 'Chi 1',
          generation: 2,
          parentId: 'pat1',
          side: 'SELF',
        ))
        ..addMember(const ClanMember(
          id: 'sp1',
          name: 'Vợ',
          relation: 'Vợ',
          branch: 'Bên Ngoại',
          generation: 2,
          parentId: 'mat1',
          spouseId: 'self1',
          side: 'SPOUSE',
        ))
        ..addMember(const ClanMember(
          id: 'mat1',
          name: 'Mẹ Vợ',
          relation: 'Mẹ vợ',
          branch: 'Bên Ngoại',
          generation: 1,
          side: 'MATERNAL',
        ));

      expect(isClanSide('PATERNAL', ''), isTrue);
      expect(isClanSide('', 'noi'), isTrue);
      expect(isClanSide('', ''), isTrue);
      expect(isClanSide('  ', 'noi'), isTrue);
      expect(isClanSide('', 'ngoai'), isFalse);
      expect(isClanSide('MATERNAL', ''), isFalse);
      expect(isClanSide('SELF', 'noi'), isTrue);
      expect(isClanSide('SPOUSE', 'noi'), isTrue);
      expect(isClanSide('MATERNAL', 'ngoai'), isTrue);
      expect(isClanSide('PATERNAL', 'ngoai'), isFalse);

      for (final side in ['', 'noi']) {
        final noi = projectGenealogy(g.toJson(), clanSide: side);
        final noiIds = {
          for (final p in noi['clanPersons'] as List) (p as Map)['id'],
        };
        expect(noiIds, containsAll(['pat1', 'self1', 'sp1']));
        expect(noiIds, isNot(contains('mat1')));

        // Cạnh nối từ thành viên bị loại (mat1 -> sp1) không được lọt lên server.
        final noiEdgeIds = {
          for (final e in noi['clanEdges'] as List) (e as Map)['id'],
        };
        expect(noiEdgeIds, contains('PC_pat1_self1'));
        expect(noiEdgeIds, contains('SP_self1_sp1'));
        expect(noiEdgeIds, isNot(contains('PC_mat1_sp1')));
      }

      final ngoai = projectGenealogy(g.toJson(), clanSide: 'ngoai');
      final ngoaiIds = {
        for (final p in ngoai['clanPersons'] as List) (p as Map)['id'],
      };
      expect(ngoaiIds, containsAll(['mat1', 'self1', 'sp1']));
      expect(ngoaiIds, isNot(contains('pat1')));

      final ngoaiEdgeIds = {
        for (final e in ngoai['clanEdges'] as List) (e as Map)['id'],
      };
      expect(ngoaiEdgeIds, contains('PC_mat1_sp1'));
      expect(ngoaiEdgeIds, contains('SP_self1_sp1'));
      expect(ngoaiEdgeIds, isNot(contains('PC_pat1_self1')));
    });

    test('mã quan hệ vợ chồng không phụ thuộc chiều', () {
      expect(
        edgeDocId({'from': 'm5', 'to': 'm6', 'type': 'SPOUSE'}),
        edgeDocId({'from': 'm6', 'to': 'm5', 'type': 'SPOUSE'}),
      );
      expect(
        edgeDocId({'from': 'm6', 'to': 'm5', 'type': 'SPOUSE'}),
        'SP_m5_m6',
      );
      expect(
        edgeDocId({'from': 'm1', 'to': 'm2', 'type': 'PARENT_CHILD'}),
        'PC_m1_m2',
      );
      expect(
        edgeDocId({'from': 'm2', 'to': 'm1', 'type': 'PARENT_CHILD'}),
        'PC_m2_m1',
      );
      final unknown = edgeDocId({'from': 'a/1', 'to': 'b', 'type': 'OTHER'});
      expect(unknown.isNotEmpty, isTrue);
      expect(unknown.contains('/'), isFalse);
    });

    test('branchKeyOf chuẩn hoá giống _normBranch', () {
      expect(branchKeyOf('Chi 2 (Thứ)'), branchKeyOf('Chi 2'));
      expect(branchKeyOf('Chi 2 (Thứ)'), 'chi 2');
      expect(branchKeyOf('  Chi   12 (Trưởng) '), 'chi 12');
      expect(branchKeyOf('Đại Tôn'), 'đại tôn');
      expect(branchKeyOf(''), '');
    });

    test('ghép từ xa tính lại con và giữ thứ tự cũ khi rebuildChildren', () {
      final g = GenealogyState()
        ..addMember(const ClanMember(
          id: 'p',
          name: 'Cụ Cha',
          relation: 'Cha',
          branch: 'Chi 1',
          generation: 1,
          childrenIds: ['c2', 'c1', 'da_xoa'],
        ));

      Map<String, dynamic> childJson(String id, String name) => const ClanMember(
            id: 'tmp',
            name: 'tmp',
            relation: 'Con',
            branch: 'Chi 1',
            generation: 2,
          ).copyWith(name: name, parentId: 'p').toJson()
            ..['id'] = id
            ..remove('childrenIds');

      g.mergeRemote(
        persons: [
          childJson('c1', 'Con Một'),
          childJson('c2', 'Con Hai'),
          childJson('c3', 'Con Ba'),
        ],
      );

      expect(g.findMember('p')!.childrenIds, ['c2', 'c1', 'c3']);

      // Cập nhật lại chính bản ghi cha từ server (không có childrenIds) vẫn giữ thứ tự con.
      final pUpdated = g.findMember('p')!.copyWith(biography: 'Mới').toJson()
        ..remove('childrenIds');
      g.mergeRemote(persons: [pUpdated]);
      expect(g.findMember('p')!.biography, 'Mới');
      expect(g.findMember('p')!.childrenIds, ['c2', 'c1', 'c3']);

      // rebuildChildren độc lập bỏ con đã đổi cha và giữ thứ tự còn lại.
      g.updateMember(g.findMember('c2')!.copyWith(clearParent: true));
      g.rebuildChildren();
      expect(g.findMember('p')!.childrenIds, ['c1', 'c3']);
    });

    test('ghép từ xa giữ người tôi, phía ngoại và cạnh phía ngoại', () {
      final g = GenealogyState.sample(); // egoMemberId = 'm5', có m7 MATERNAL
      expect(g.egoMemberId, 'm5');

      g.mergeRemote(
        persons: [
          {
            'id': 'm1',
            'name': 'Nguyễn Khắc Khởi (Đã sửa)',
            'relation': 'Cụ Khởi Tổ',
            'branch': 'Đại Tôn',
            'generation': 1,
            'side': 'PATERNAL',
          },
          {
            'id': 'm9',
            'name': 'Nguyễn Văn Mới',
            'relation': 'Cháu',
            'branch': 'Chi 1',
            'generation': 4,
            'parentId': 'm4',
            'side': 'PATERNAL',
          },
        ],
        clanSide: 'noi',
      );

      expect(g.egoMemberId, 'm5');
      expect(g.findMember('m1')!.name, 'Nguyễn Khắc Khởi (Đã sửa)');
      expect(g.findMember('m7'), isNotNull);
      expect(g.findMember('m7')!.side, 'MATERNAL');
      expect(g.findMember('m9'), isNotNull);
      expect(g.findMember('m4')!.childrenIds, contains('m9'));
      expect(
        g.edges.any((e) => e.from == 'm7' && e.to == 'm6'),
        isTrue,
      );
    });

    test('xoá từ xa bỏ người, cạnh liên quan và liên kết trỏ tới người đó', () {
      final g = GenealogyState.sample();
      expect(g.findMember('m2'), isNotNull);
      expect(g.findMember('m4')!.parentId, 'm2');

      g.mergeRemote(removedPersons: {'m2'}, clanSide: 'noi');

      expect(g.findMember('m2'), isNull);
      expect(g.edges.any((e) => e.from == 'm2' || e.to == 'm2'), isFalse);
      expect(g.findMember('m4')!.parentId, isNull);
      expect(g.findMember('m1')!.childrenIds, isNot(contains('m2')));

      // Xoá cạnh trực tiếp bằng removedEdges.
      g.mergeRemote(removedEdges: {'SP_m5_m6'}, clanSide: 'noi');
      expect(
        g.edges.any((e) => e.type == 'SPOUSE' && e.links('m5', 'm6')),
        isFalse,
      );
      // Cạnh phía ngoại vẫn giữ nguyên.
      expect(
        g.edges.any((e) => e.from == 'm7' && e.to == 'm6'),
        isTrue,
      );

      // Khi parsedEdges vẫn chứa cạnh nối tới người trong removedPersons thì không thêm lại cạnh lơ lửng,
      // đồng thời clear motherId khi mẹ bị xoá từ xa hoặc trực tiếp bằng removeMember.
      final g2 = GenealogyState.sample();
      g2.addMember(const ClanMember(
        id: 'm_kid',
        name: 'Con Của Mai',
        relation: 'Con',
        branch: 'Chi 2 (Thứ)',
        generation: 4,
        parentId: 'm5',
        motherId: 'm6',
        side: 'PATERNAL',
      ));
      g2.mergeRemote(
        removedPersons: {'m6'},
        edges: [
          {'from': 'm5', 'to': 'm6', 'type': 'SPOUSE'},
          {'from': 'm7', 'to': 'm6', 'type': 'PARENT_CHILD'},
        ],
        clanSide: 'noi',
      );
      expect(g2.findMember('m6'), isNull);
      expect(g2.findMember('m_kid')!.motherId, isNull);
      expect(g2.findMember('m5')!.spouseId, isNull);
      expect(g2.edges.any((e) => e.from == 'm6' || e.to == 'm6'), isFalse);

      final g3 = GenealogyState.sample();
      g3.addMember(const ClanMember(
        id: 'm_kid2',
        name: 'Con Của Mai 2',
        relation: 'Con',
        branch: 'Chi 2 (Thứ)',
        generation: 4,
        parentId: 'm5',
        motherId: 'm6',
        side: 'PATERNAL',
      ));
      g3.removeMember('m6');
      expect(g3.findMember('m_kid2')!.motherId, isNull);
    });

    test('mergeRemote lỗi giữa chừng giữ nguyên toàn bộ cây cũ', () {
      final g = GenealogyState.sample();
      final beforeJson = jsonEncode(g.toJson());

      expect(
        () => g.mergeRemote(
          persons: [
            {
              'id': 'm99',
              'name': 'Người Hợp Lệ',
              'relation': 'Cháu',
              'branch': 'Chi 1',
              'generation': 4,
            },
          ],
          edges: [
            {'from': 'm1', 'to': 'm99'}, // thiếu 'type'
          ],
        ),
        throwsA(isA<Object>()),
      );
      expect(jsonEncode(g.toJson()), beforeJson);

      expect(
        () => g.mergeRemote(
          persons: [
            {
              'id': 'm99',
              'name': 'Người Hợp Lệ',
              'relation': 'Cháu',
              'branch': 'Chi 1',
              'generation': 4,
            },
          ],
          edits: [
            {'atIso': 123}, // hỏng kiểu
          ],
        ),
        throwsA(isA<Object>()),
      );
      expect(jsonEncode(g.toJson()), beforeJson);
    });

    test('applyRemoteJson lỗi giữa lô khôi phục trọn vẹn genealogy trước đó', () {
      final state = FamilyHubState.sample();
      state.updateUserProfile(
        state.userProfile.copyWith(fullName: 'Hùng Hồ Sơ', phone: '0999888777'),
      );
      final beforeGenealogy = jsonEncode(state.genealogy.toJson());
      final beforeProfile = jsonEncode(state.userProfile.toJson());

      expect(
        () => state.applyRemoteJson({
          'clanPersons': [
            {
              'id': 'm1',
              'name': 'Tên Bị Hỏng Lô',
              'relation': 'Cụ',
              'branch': 'Đại Tôn',
              'generation': 1,
            },
          ],
          'clanEdges': [
            {'from': 'm1', 'to': 'm2'}, // thiếu 'type'
          ],
        }),
        throwsA(isA<Object>()),
      );
      expect(jsonEncode(state.genealogy.toJson()), beforeGenealogy);

      // Lỗi ở một khoá đi kèm (tasks hỏng) sau khi clanPersons hợp lệ cũng phải rollback genealogy.
      expect(
        () => state.applyRemoteJson({
          'tasks': 'khong_phai_list',
          'clanPersons': [
            {
              'id': 'm1',
              'name': 'Tên Bị Hỏng Lô 2',
              'relation': 'Cụ',
              'branch': 'Đại Tôn',
              'generation': 1,
            },
          ],
        }),
        throwsA(isA<Object>()),
      );
      expect(jsonEncode(state.genealogy.toJson()), beforeGenealogy);
      expect(jsonEncode(state.userProfile.toJson()), beforeProfile);
    });

    test(
        'applyRemoteJson áp danh sách rỗng vẫn xoá phía họ nhưng giữ phía ngoại, ego, userProfile, _persons và không phát localChanges',
        () async {
      final state = FamilyHubState.sample();
      state.updateUserProfile(
        state.userProfile
            .copyWith(fullName: 'Nguyễn Hùng Riêng', phone: '0911000999'),
      );
      final beforeProfile = jsonEncode(state.userProfile.toJson());
      final beforePersons = jsonEncode([
        for (final p in state.allPersons) p.toJson(),
      ]);
      final beforeHistoryCount = state.genealogy.history.length;

      var localEmissions = 0;
      final sub = state.localChanges.listen((_) => localEmissions++);
      addTearDown(sub.cancel);

      // Áp clanPersons có m5 sửa tên, m_new mới và m6, đồng thời clanEdges bỏ PC_m1_m2.
      state.applyRemoteJson({
        'clanPersons': [
          {
            'id': 'm5',
            'name': 'Nguyễn Hùng Trên Cây',
            'relation': 'Tôi',
            'branch': 'Chi 2 (Thứ)',
            'generation': 3,
            'side': 'SELF',
          },
          {
            'id': 'm6',
            'name': 'Trần Thị Mai',
            'relation': 'Vợ',
            'branch': 'Bên Ngoại',
            'generation': 3,
            'parentId': 'm7',
            'spouseId': 'm5',
            'side': 'SPOUSE',
          },
          {
            'id': 'm_new_only',
            'name': 'Bác Họ Mới',
            'relation': 'Bác',
            'branch': 'Chi 1',
            'generation': 2,
            'side': 'PATERNAL',
          },
        ],
        'clanEdges': [
          {'from': 'm5', 'to': 'm6', 'type': 'SPOUSE'},
        ],
        'treeEdits': [
          {
            'atIso': '2026-12-04T10:00:00.000Z',
            'byName': 'Thư ký',
            'personId': 'm5',
            'personName': 'Nguyễn Hùng Trên Cây',
            'action': 'edit',
          },
        ],
      });

      await Future<void>.delayed(Duration.zero);
      expect(localEmissions, 0);
      expect(state.genealogy.egoMemberId, 'm5');
      // Không ghi đè hồ sơ cá nhân hay _persons.
      expect(jsonEncode(state.userProfile.toJson()), beforeProfile);
      expect(
        jsonEncode([for (final p in state.allPersons) p.toJson()]),
        beforePersons,
      );
      expect(state.personForId('m_new_only'), isNull);
      // Phía ngoại và cạnh phía ngoại vẫn còn.
      expect(state.genealogy.findMember('m7'), isNotNull);
      expect(
        state.genealogy.edges.any((e) => e.from == 'm7' && e.to == 'm6'),
        isTrue,
      );
      // Các thành viên phía nội không nằm trong clanPersons đã bị xoá.
      expect(state.genealogy.findMember('m1'), isNull);
      expect(state.genealogy.history, hasLength(beforeHistoryCount + 1));
      expect(
        state.genealogy.history.any((e) => e.byName == 'Thư ký'),
        isTrue,
      );

      // Danh sách rỗng vẫn có tác dụng (không bỏ qua như loadFromJson).
      state.applyRemoteJson(
          {'clanPersons': <dynamic>[], 'clanEdges': <dynamic>[]});
      expect(state.genealogy.findMember('m5'), isNull);
      expect(state.genealogy.findMember('m6'), isNull);
      expect(state.genealogy.findMember('m7'), isNotNull);
      expect(state.genealogy.egoMemberId, 'm5');
    });

    test('TreeEdit cũ có id ổn định', () {
      final legacy = {
        'atIso': '2026-05-01T08:30:00.000Z',
        'byName': 'Nguyễn Hùng',
        'personId': 'm4',
        'personName': 'Nguyễn Khắc Cường',
        'action': 'edit',
        'detail': 'tiểu sử',
      };
      final e1 = TreeEdit.fromJson(legacy);
      final e2 = TreeEdit.fromJson(legacy);

      expect(e1.id, isNotEmpty);
      expect(e1.id, e2.id);
      expect(e1.id.contains('/'), isFalse);
      expect(e1.toJson()['id'], e1.id);

      // projectGenealogy trên lịch sử cũ cũng sinh cùng id.
      final proj = projectGenealogy({'history': [legacy]}, clanSide: 'noi');
      final projectedEdit = (proj['treeEdits'] as List).single as Map;
      expect(projectedEdit['id'], e1.id);

      // Khác trường -> khác id.
      final e3 = TreeEdit.fromJson({...legacy, 'action': 'add'});
      expect(e3.id, isNot(e1.id));
    });

    test('họ ngoại: applyRemoteJson giữ PATERNAL trên máy và khử trùng cạnh SPOUSE đảo chiều', () {
      final state = FamilyHubState.sample();
      state.updateSpaceSettings(
        state.spaceSettings(AppSpace.clan).copyWith(clanSide: 'ngoai'),
      );

      // Server gửi họ ngoại (m5 SELF, m6 SPOUSE, m7 MATERNAL) + cạnh SPOUSE đảo chiều m6->m5 (divorced).
      state.applyRemoteJson({
        'clanPersons': [
          {
            'id': 'm5',
            'name': 'Nguyễn Hùng',
            'relation': 'Tôi (Chủ hộ)',
            'branch': 'Chi 2 (Thứ)',
            'generation': 3,
            'parentId': 'm3',
            'spouseId': 'm6',
            'side': 'SELF',
          },
          {
            'id': 'm6',
            'name': 'Trần Thị Mai',
            'relation': 'Vợ',
            'branch': 'Bên Ngoại',
            'generation': 3,
            'parentId': 'm7',
            'spouseId': 'm5',
            'side': 'SPOUSE',
          },
          {
            'id': 'm7',
            'name': 'Bà Lê Thị Lan (Sửa)',
            'relation': 'Mẹ Vợ',
            'branch': 'Bên Ngoại',
            'generation': 2,
            'side': 'MATERNAL',
          },
        ],
        'clanEdges': [
          {'from': 'm6', 'to': 'm5', 'type': 'SPOUSE', 'status': 'divorced'},
          {'from': 'm7', 'to': 'm6', 'type': 'PARENT_CHILD'},
        ],
      });

      expect(state.genealogy.findMember('m7')!.name, 'Bà Lê Thị Lan (Sửa)');
      // Thành viên PATERNAL vẫn ở lại máy khi đồng bộ họ ngoại.
      expect(state.genealogy.findMember('m1'), isNotNull);
      expect(state.genealogy.findMember('m4'), isNotNull);
      // Cạnh SPOUSE m5-m6 được cập nhật thay vì thêm trùng.
      final spouseEdges = state.genealogy.edges
          .where((e) => e.type == 'SPOUSE' && e.links('m5', 'm6'))
          .toList();
      expect(spouseEdges, hasLength(1));
      expect(spouseEdges.single.status, 'divorced');

      // Lô trộn spaceSettings hợp lệ + clanEdges hỏng phải rollback cả spaceSettings và genealogy.
      final beforeClanName = state.spaceSettings(AppSpace.clan).name;
      final beforeGen = jsonEncode(state.genealogy.toJson());
      expect(
        () => state.applyRemoteJson({
          'spaceSettings': {
            'clan': {
              ...state.spaceSettings(AppSpace.clan).toJson(),
              'name': 'Tên Họ Tạm Bị Hỏng',
            },
          },
          'clanPersons': [
            {
              'id': 'm7',
              'name': 'Không Được Lưu',
              'relation': 'Mẹ Vợ',
              'branch': 'Bên Ngoại',
              'generation': 2,
              'side': 'MATERNAL',
            },
          ],
          'clanEdges': [
            {'from': 'm7', 'to': 'm6'}, // thiếu type
          ],
        }),
        throwsA(isA<Object>()),
      );
      expect(state.spaceSettings(AppSpace.clan).name, beforeClanName);
      expect(jsonEncode(state.genealogy.toJson()), beforeGen);
    });
  });
}
