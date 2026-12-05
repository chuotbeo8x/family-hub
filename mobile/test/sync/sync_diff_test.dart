import 'dart:convert';

import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_diff.dart';
import 'package:family_hub/core/sync/sync_routes.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> clone(Map<String, dynamic> m) =>
    jsonDecode(jsonEncode(m)) as Map<String, dynamic>;

List<RemoteOp> diff(Map<String, dynamic> b, Map<String, dynamic> a,
        [SyncScope s = SyncScope.family]) =>
    diffForScope(before: b, after: a, scope: s, basePath: 'families/F1');

void main() {
  late FamilyHubState state;
  late Map<String, dynamic> before;

  setUp(() {
    state = FamilyHubState.sample();
    before = clone(state.toJson());
  });

  test('khong doi gi thi rong', () {
    expect(diff(before, clone(before)), isEmpty);
  });

  test('them mon di cho ra UpsertOp dung path', () {
    state.addShoppingItem('Hanh la');
    final ops = diff(before, clone(state.toJson()));
    expect(ops, hasLength(1));
    final op = ops.single as UpsertOp;
    expect(op.path, 'families/F1/shoppingList');
    expect(op.data['name'], 'Hanh la');
    expect(op.merge, isFalse);
  });

  test('doi ten viec ra mot UpsertOp', () {
    final after = clone(before);
    (after['tasks'] as List).first['title'] = 'Ten moi';
    final ops = diff(before, after);
    expect(ops, hasLength(1));
    final op = ops.single as UpsertOp;
    expect(op.path, 'families/F1/tasks');
    expect(op.id, 'task_1');
    expect(op.data['title'], 'Ten moi');
  });

  test('xoa khoan chi ra DeleteOp', () {
    final id = state.expenses.first.id;
    state.removeExpense(id);
    final ops = diff(before, clone(state.toJson()));
    expect(ops, hasLength(1));
    final op = ops.single as DeleteOp;
    expect(op.path, 'families/F1/expenses');
    expect(op.id, id);
  });

  test('ghi chu doi sang PERSONAL ra DeleteOp, khong lo du lieu ca nhan', () {
    final after = clone(before);
    final note = (after['sharedNotes'] as List).first as Map<String, dynamic>;
    note['spaceOwner'] = 'PERSONAL';
    note['title'] = 'BI_MAT_CA_NHAN';
    final ops = diff(before, after);
    expect(ops, hasLength(1));
    expect(ops.single, isA<DeleteOp>());
    expect(ops.single.path, 'families/F1/sharedNotes');
    for (final op in ops) {
      if (op is UpsertOp) {
        expect(jsonEncode(op.data), isNot(contains('BI_MAT_CA_NHAN')));
      }
    }
    // Va ngay ca khi them moi mot ghi chu ca nhan.
    final after2 = clone(before);
    (after2['sharedNotes'] as List).add({
      ...note,
      'id': 'n_new',
    });
    expect(diff(before, after2), isEmpty);
  });

  test('o dem: pillsLeft 20 xuong 19 ra dung mot IncrementOp', () {
    final b = clone(before);
    final a = clone(before);
    (b['medicineStocks'] as List).first['pillsLeft'] = 20;
    (a['medicineStocks'] as List).first['pillsLeft'] = 19;
    final ops = diff(b, a);
    expect(ops, hasLength(1));
    final op = ops.single as IncrementOp;
    expect(op.path, 'families/F1/medicineStocks');
    expect(op.field, 'pillsLeft');
    expect(op.delta, -1);
  });

  test('o dem + truong khac: Upsert merge khong kem o dem, kem Increment', () {
    final b = clone(before);
    final a = clone(before);
    (b['medicineStocks'] as List).first['pillsLeft'] = 20;
    (a['medicineStocks'] as List).first['pillsLeft'] = 15;
    (a['medicineStocks'] as List).first['perDay'] = 2.0;
    final ops = diff(b, a);
    expect(ops, hasLength(2));
    final up = ops[0] as UpsertOp;
    expect(up.merge, isTrue);
    expect(up.data.containsKey('pillsLeft'), isFalse);
    expect(up.data['perDay'], 2.0);
    expect((ops[1] as IncrementOp).delta, -5);
  });

  test('ban ghi moi co o dem: Upsert day du kem o dem, khong merge', () {
    final a = clone(before);
    (a['medicineStocks'] as List).add(
        {'alarmId': 999, 'pillsLeft': 7, 'perDay': 1.0, 'countedAtIso': 'x'});
    final ops = diff(before, a);
    expect(ops, hasLength(1));
    final up = ops.single as UpsertOp;
    expect(up.id, '999');
    expect(up.data['pillsLeft'], 7);
    expect(up.merge, isFalse);
  });

  test('menu: them mon cho ngay 2026-12-05 ra UpsertOp id ngay', () {
    state.setDishes(DateTime(2026, 12, 5), 'toi', ['Canh chua']);
    final ops = diff(before, clone(state.toJson()));
    expect(ops, hasLength(greaterThanOrEqualTo(1)));
    final menu = ops.where((o) => o.path == 'families/F1/menu').single
        as UpsertOp;
    expect(menu.id, '2026-12-05');
    expect(menu.data['toi'], ['Canh chua']);
  });

  test('menu: xoa ngay ra DeleteOp', () {
    final a = clone(before);
    final key = (a['menu'] as Map).keys.first as String;
    (a['menu'] as Map).remove(key);
    final ops = diff(before, a);
    expect(ops.single, isA<DeleteOp>());
    expect(ops.single.id, key);
  });

  test('mapOfDocs gia tri khong phai map duoc boc {value: v}', () {
    final b = clone(before);
    final a = clone(before);
    (a['careLastContactedIso'] as Map)['p9'] = '2026-12-01';
    final ops = diff(b, a);
    final op = ops.single as UpsertOp;
    expect(op.path, 'families/F1/careLastContactedIso');
    expect(op.id, 'p9');
    expect(op.data, {'value': '2026-12-01'});
  });

  test('singleDoc: boc value, chi phat khi doi', () {
    final a = clone(before);
    a['mealSlots'] = ['sang', 'toi'];
    final ops = diff(before, a);
    final op = ops.single as UpsertOp;
    expect(op.path, 'families/F1/mealSlots');
    expect(op.id, 'value');
    expect(op.data['value'], ['sang', 'toi']);

    // fundAccount đã chuyển sang phạm vi clan.
    final aFund = clone(before);
    (aFund['fundAccount'] as Map)['bankBin'] = '970415';
    expect(diff(before, aFund), isEmpty);
    final clanOps = diffForScope(
      before: before,
      after: aFund,
      scope: SyncScope.clan,
      basePath: 'clans/C1',
    );
    expect(clanOps.single.path, 'clans/C1/fundAccount');
  });

  test('spaceSettings: chi lay phan family', () {
    final a = clone(before);
    ((a['spaceSettings'] as Map)['personal'] as Map)['x'] = 'bimat';
    expect(diff(before, a), isEmpty);
    ((a['spaceSettings'] as Map)['family'] as Map)['x'] = 'ok';
    final ops = diff(before, a);
    final op = ops.single as UpsertOp;
    expect(op.path, 'families/F1/spaceSettings');
    expect(jsonEncode(op.data), isNot(contains('bimat')));
    expect((op.data['value'] as Map)['x'], 'ok');
  });

  test('categoryBudgets: chi lay phan family', () {
    final a = clone(before);
    a['categoryBudgets'] = {
      ...(a['categoryBudgets'] as Map),
      'personal': {'BiMat': 1},
    };
    expect(diff(before, a), isEmpty);
    (a['categoryBudgets'] as Map)['family'] = {'An uong': 5};
    final op = diff(before, a).single as UpsertOp;
    expect(op.path, 'families/F1/categoryBudgets');
    expect(jsonEncode(op.data), isNot(contains('BiMat')));
    expect((op.data['value'] as Map)['An uong'], 5);
  });

  test('persons: chi them va sua, khong xoa', () {
    final a = clone(before);
    final b = clone(before);
    b['persons'] = [
      {'id': 'p1', 'fullName': 'X'}
    ];
    a['persons'] = <dynamic>[];
    expect(diff(b, a).whereType<DeleteOp>(), isEmpty);
  });

  test('khoa thieu o after la khong doi; thieu o before la rong', () {
    final a = clone(before)..remove('shoppingList');
    expect(diff(before, a), isEmpty);
    final first = diff({}, clone(before));
    expect(first, isNotEmpty);
    expect(first.any((o) => o.path == 'families/F1/shoppingList'), isTrue);
  });

  test('chi route o may khong bao gio phat ra, ke ca khi doi', () {
    final a = clone(before);
    a['isSeniorMode'] = true;
    a['userProfile'] = {'fullName': 'BI_MAT'};
    a['vaultDocs'] = ['BI_MAT'];
    expect(diff(before, a), isEmpty);
    expect(diff(before, a, SyncScope.localOnly), isEmpty);
  });

  test('dong ho: lan dau gui khong lo chuoi ca nhan', () {
    final all = diff({}, clone(before));
    for (final op in all) {
      if (op is UpsertOp) {
        expect(jsonEncode(op.data), isNot(contains('"spaceOwner":"personal"')));
      }
    }
  });

  test('id chua / hoac . .. bi bo qua, khong nem loi', () {
    final a = clone(before);
    (a['shoppingList'] as List)
      ..add({'id': 'a/b', 'name': 'x'})
      ..add({'id': '.', 'name': 'x'})
      ..add({'id': '..', 'name': 'x'})
      ..add({'id': '', 'name': 'x'})
      ..add({'name': 'khong id'});
    (a['menu'] as Map)['x/y'] = {'toi': ['a']};
    expect(diff(before, a), isEmpty);
  });

  test('id mau that deu hop le', () {
    final bad = <String>[];
    for (final r in syncRoutes.values) {
      final v = before[r.jsonKey];
      if (r.defaultScope == SyncScope.localOnly) continue;
      Iterable<String> ids = const [];
      if (r.shape == RouteShape.list && v is List) {
        ids = v.map((e) => (e as Map)[r.idField].toString());
      } else if (r.shape == RouteShape.mapOfDocs && v is Map) {
        ids = v.keys.cast<String>();
      }
      for (final id in ids) {
        if (id.isEmpty || id.contains('/') || id == '.' || id == '..') {
          bad.add('${r.jsonKey}:$id');
        }
      }
    }
    expect(bad, isEmpty);
  });

  test('thu tu on dinh theo route roi theo ban ghi', () {
    final a = clone(before);
    (a['tasks'] as List).first['title'] = 'T';
    (a['shoppingList'] as List)
      ..add({'id': 's1', 'name': 'a'})
      ..add({'id': 's2', 'name': 'b'});
    final p = diff(before, a).map((o) => '${o.path}#${o.id}').toList();
    final p2 = diff(before, a).map((o) => '${o.path}#${o.id}').toList();
    expect(p, p2);
    final ts = p.indexWhere((e) => e.contains('shoppingList'));
    final tk = p.indexWhere((e) => e.contains('/tasks'));
    expect(ts, lessThan(tk));
    expect(p.where((e) => e.contains('shoppingList')).toList(),
        ['families/F1/shoppingList#s1', 'families/F1/shoppingList#s2']);
  });

  test('scope clan: ban ghi spaceOwner clan di theo clan, khong theo family', () {
    final a = clone(before);
    (a['sharedNotes'] as List).add({
      ...((a['sharedNotes'] as List).first as Map<String, dynamic>),
      'id': 'n_clan',
      'spaceOwner': 'CLAN',
    });
    expect(diff(before, a), isEmpty);
    final ops = diff(before, a, SyncScope.clan);
    expect(ops.single.id, 'n_clan');
    expect(diffForScope(
            before: before,
            after: a,
            scope: SyncScope.clan,
            basePath: 'clans/C1')
        .single
        .path, 'clans/C1/sharedNotes');
  });

  test('mergeUndo: route spaceSubKey hoan tac rieng tung khong gian', () {
    final b = clone(before);
    b['categoryBudgets'] = {
      'personal': {'Ca phe': 100000},
      'family': {'An uong': 3000000},
      'clan': {'Gio to': 2000000},
    };
    final a = clone(b);
    a['categoryBudgets'] = {
      'personal': {'Ca phe': 250000},
      'family': {'An uong': 3000000},
      'clan': {'Gio to': 2000000},
    };
    // Máy khác sửa ngân sách gia đình và dòng họ trong lúc đó.
    final c = clone(a);
    c['categoryBudgets'] = {
      'personal': {'Ca phe': 250000},
      'family': {'An uong': 5000000},
      'clan': {'Gio to': 4000000},
    };

    final merged = mergeUndo(before: b, after: a, current: c);
    final budgets = merged['categoryBudgets'] as Map<String, dynamic>;
    expect(budgets['personal'], {'Ca phe': 100000});
    expect(budgets['family'], {'An uong': 5000000});
    expect(budgets['clan'], {'Gio to': 4000000});
  });

  test('spaceSubKey pham vi clan: spaceSettings va categoryBudgets chi phat khoa con clan, localOnly tra rong', () {
    final a = clone(before);
    (a['spaceSettings'] as Map)['personal'] = {'secret': 'BIMAT_CANHAN'};
    (a['spaceSettings'] as Map)['family'] = {'secret': 'BIMAT_NHARIENG'};
    (a['spaceSettings'] as Map)['clan'] = {'name': 'Họ Nguyễn', 'clanSide': 'noi'};
    a['categoryBudgets'] = {
      ...(a['categoryBudgets'] as Map),
      'personal': {'Ca phe': 999},
      'family': {'An uong': 888},
      'clan': {'Le hoi': 5000000},
    };

    // Thay đổi trên clan không rò sang family, và không phát khi localOnly.
    expect(
      diffForScope(
        before: before,
        after: a,
        scope: SyncScope.localOnly,
        basePath: 'local',
      ),
      isEmpty,
    );

    final clanOps = diffForScope(
      before: before,
      after: a,
      scope: SyncScope.clan,
      basePath: 'clans/C1',
    );
    final settingsOp = clanOps
        .where((o) => o.path == 'clans/C1/spaceSettings')
        .single as UpsertOp;
    final budgetsOp = clanOps
        .where((o) => o.path == 'clans/C1/categoryBudgets')
        .single as UpsertOp;

    expect(settingsOp.id, 'value');
    expect(settingsOp.data['value'], {'name': 'Họ Nguyễn', 'clanSide': 'noi'});
    expect(jsonEncode(settingsOp.data), isNot(contains('BIMAT_CANHAN')));
    expect(jsonEncode(settingsOp.data), isNot(contains('BIMAT_NHARIENG')));

    expect(budgetsOp.id, 'value');
    expect(budgetsOp.data['value'], {'Le hoi': 5000000});
    expect(jsonEncode(budgetsOp.data), isNot(contains('Ca phe')));
    expect(jsonEncode(budgetsOp.data), isNot(contains('An uong')));
  });

  test('diffForScope nhan routes tuy chon cho clanVirtualRoutes va fundEntries upsertOnly', () {
    final b = {
      'clanPersons': [
        {'id': 'p1', 'name': 'Cụ A'},
      ],
      'treeEdits': [
        {'id': 'e1', 'action': 'add'},
      ],
      'fundEntries': [
        {'id': 'f1', 'amount': 100000},
      ],
    };
    final a = {
      'clanPersons': <dynamic>[],
      'treeEdits': <dynamic>[],
      'fundEntries': <dynamic>[],
    };

    final ops = diffForScope(
      before: b,
      after: a,
      scope: SyncScope.clan,
      basePath: 'clans/C1',
      routes: [
        ...SyncRoutes.forScope(SyncScope.clan),
        ...clanVirtualRoutes.values,
      ],
    );
    expect(ops, hasLength(1));
    final del = ops.single as DeleteOp;
    expect(del.path, 'clans/C1/clanPersons');
    expect(del.id, 'p1');
  });
}
