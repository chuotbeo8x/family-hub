// Thử tải nặng (kế hoạch kiểm thử nâng cao, mục 5): gia phả 500 người
// nhiều đời vợ, 1.000 khoản thu chi, 500 việc, 300 thông báo đã lưu.
//
// Hai loại kiểm:
// - kết quả của cách tính nhanh trùng từng phần tử với cách tính cũ;
// - thời gian: mức trần rộng (gấp nhiều lần thời gian đo trên máy cloud)
//   để chỉ bắt chỗ chậm hẳn đi, và so dữ liệu gấp 4 lần không được chậm
//   gần gấp 16 (dấu hiệu "mỗi người lại quét cả danh sách").
import 'dart:convert';

import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/l10n/app_locale.dart';
import 'package:family_hub/core/utils/date_format.dart';
import 'package:family_hub/core/utils/hub_clock.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:family_hub/features/genealogy/presentation/kinship_lookup_screen.dart';
import 'package:family_hub/features/genealogy/widgets/ego_network_graph_widget.dart';
import 'package:family_hub/features/genealogy/widgets/patrilineal_tree_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'scale_fixture.dart';

/// Thời gian tốt nhất (mili giây) của [reps] lần chạy, sau một lần chạy nóng.
double bestMs(void Function() f, {int reps = 3}) {
  f();
  var best = double.infinity;
  for (var i = 0; i < reps; i++) {
    final sw = Stopwatch()..start();
    f();
    final ms = sw.elapsedMicroseconds / 1000;
    if (ms < best) best = ms;
  }
  return best;
}

/// Dữ liệu gấp 4 lần thì thời gian không được tăng gần gấp 16.
void expectNotQuadratic(String what, double small, double big) {
  expect(big, lessThan(small * 8 + 30),
      reason: '$what: ${small.toStringAsFixed(1)}ms -> '
          '${big.toStringAsFixed(1)}ms khi dữ liệu gấp 4');
}

/// Cách xếp việc trước khi sửa (tính ngày tới ngay trong hàm so sánh).
Map<TaskGroup, List<HouseholdTask>> groupTasksReference(
    FamilyHubState s, Iterable<HouseholdTask> list, DateTime t0) {
  final out = {for (final g in TaskGroup.values) g: <HouseholdTask>[]};
  for (final t in list) {
    out[s.taskGroup(t, t0)]!.add(t);
  }
  DateTime key(HouseholdTask t) =>
      t.nextOccurrence(t0, parseDdMmYyyy(t.dueDate)) ?? DateTime(9999);
  int cmp(HouseholdTask a, HouseholdTask b) {
    final c = key(a).compareTo(key(b));
    return c != 0 ? c : (a.dueTime ?? '99').compareTo(b.dueTime ?? '99');
  }

  for (final g in out.values) {
    g.sort(cmp);
  }
  return out;
}

/// Thứ tự in gia phả theo cách cũ (gọi childrenOf / spousesOf từng người).
List<String> bookOrderReference(GenealogyState g) {
  final tree = g.treeMembersForSide('');
  final ids = {for (final m in tree) m.id};
  final roots = GenealogyState.sortSiblings(tree
      .where((m) => m.parentId == null || !ids.contains(m.parentId))
      .toList())
    ..sort((a, b) => a.generation.compareTo(b.generation));
  final out = <String>[];
  final seen = <String>{};
  void visit(ClanMember m) {
    if (!seen.add(m.id)) return;
    out.add(m.id);
    for (final sp in g.spousesOf(m.id)) {
      if (seen.add(sp.id)) out.add(sp.id);
    }
    for (final c in g.childrenOf(m.id)) {
      visit(c);
    }
  }

  for (final r in roots) {
    visit(r);
  }
  for (final m in g.members) {
    if (seen.add(m.id)) out.add(m.id);
  }
  return out;
}

int descendantsReference(String id, List<ClanMember> all) {
  var n = 0;
  final stack = [id];
  final seen = <String>{};
  while (stack.isNotEmpty) {
    final cur = stack.removeLast();
    if (!seen.add(cur)) continue;
    for (final m in all) {
      if (m.parentId == cur) {
        n++;
        stack.add(m.id);
      }
    }
  }
  return n;
}

String uncachedCall(FamilyHubState s, String from, String to) =>
    RelativeKinshipResolver.resolve(
      egoId: from,
      targetId: to,
      members: s.genealogy.members,
      edges: s.genealogy.edges,
      persons: {for (final p in s.allPersons) p.id: p},
      fallbackRelation: appL10n.kinshipFallbackRelative,
    );

Widget treeApp(Widget child) => MaterialApp(
      theme: AppTheme.lightTheme,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Scaffold(
        body: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SingleChildScrollView(child: child),
        ),
      ),
    );

void main() {
  tearDown(() => hubNowOverride = null);

  group('Dữ liệu lớn: kết quả không đổi', () {
    late FamilyHubState s;
    setUp(() => s = buildScaleState());

    test('đủ dữ liệu sau khi nạp, lưu rồi mở lại vẫn nguyên', () {
      expect(s.genealogy.members.length, 500);
      expect(s.tasks.length, 500);
      expect(s.expenses.length, 1000);
      final raw = jsonEncode(s.toJson());
      final again = FamilyHubState(
        storage: MemoryKeyValueStore(),
        alarmService: MockLocalAlarmService(),
      );
      expect(again.importBackupJson(raw), isTrue);
      expect(again.tasks.length, 500);
      expect(again.expenses.length, 1000);
      expect(jsonEncode(again.genealogy.toJson()),
          jsonEncode(s.genealogy.toJson()));
    });

    test('xếp việc nhanh cho ra đúng thứ tự như cách cũ', () {
      // Nhiều mốc giờ trong ngày và vài ngày khác để phủ việc theo giờ,
      // theo thứ, theo ngày âm.
      for (final t0 in [
        scaleNow,
        DateTime(2026, 12, 18, 23, 59),
        DateTime(2027, 1, 1, 0, 1),
        DateTime(2027, 2, 16, 12),
      ]) {
        final fast = s.groupTasks(s.tasks, t0);
        final ref = groupTasksReference(s, s.tasks, t0);
        for (final g in TaskGroup.values) {
          expect([for (final t in fast[g]!) t.id], [for (final t in ref[g]!) t.id],
              reason: '$g lúc $t0');
        }
      }
    });

    test('thứ tự in gia phả như cách cũ', () {
      expect([for (final m in s.genealogy.bookOrder()) m.id],
          bookOrderReference(s.genealogy));
    });

    test('tra đời vợ và con nuôi một lượt cho ra như tra từng người', () {
      final g = s.genealogy;
      final edges = g.edges;
      final child = g.members.firstWhere((m) => m.parentId != null);
      g.setAdopted(child.id, true);
      expect(g.edges.length, edges.length);
      final marriages = g.marriagesLookup();
      final adopted = g.adoptedLookup();
      for (final m in g.members) {
        expect(
            [for (final x in marriages(m.id)) '${x.person.id}/${x.status}'],
            [for (final x in g.marriagesOf(m.id)) '${x.person.id}/${x.status}'],
            reason: m.id);
        expect(adopted(m.id), g.isAdopted(m.id), reason: m.id);
      }
    });

    test('số người dưới một nhánh như cách đếm cũ', () {
      final all = s.genealogy.members;
      for (final m in all.take(80)) {
        expect(PatrilinealTreeWidget.descendantCount(m.id, all),
            descendantsReference(m.id, all));
      }
    });

    test('xưng hô dùng bảng họ hàng giữ sẵn, đổi cây thì tính lại', () {
      final g = s.genealogy;
      final ego = g.egoMemberId;
      for (final m in g.members) {
        expect(kinshipCall(s, ego, m.id), uncachedCall(s, ego, m.id),
            reason: m.id);
      }
      // Bố của "bản thân" bỏ khỏi cây: lời gọi bố phải đổi theo ngay.
      final father = g.findMember(ego)!.parentId!;
      final before = kinshipCall(s, ego, father);
      final j = g.toJson();
      j['members'] = [
        for (final m in (j['members'] as List).cast<Map<String, dynamic>>())
          if (m['id'] == ego) ({...m}..remove('parentId')) else m,
      ];
      j['edges'] = [
        for (final e in (j['edges'] as List).cast<Map<String, dynamic>>())
          if (!(e['type'] == 'PARENT_CHILD' && e['to'] == ego)) e,
      ];
      g.loadFromJson(j);
      final after = kinshipCall(s, ego, father);
      expect(after, uncachedCall(s, ego, father));
      expect(after, isNot(before));
      expect(s.relativeRelationFor(father), isNotEmpty);
    });

    test('tìm người theo mã luôn đúng qua thêm, xoá, gộp, nạp lại', () {
      final g = s.genealogy;
      ClanMember? slow(String id) {
        for (final m in g.members) {
          if (m.id == id) return m;
        }
        return null;
      }

      void same() {
        for (final m in g.members) {
          expect(identical(g.findMember(m.id), slow(m.id)), isTrue,
              reason: m.id);
        }
        expect(g.findMember('khong_co'), isNull);
      }

      same();
      final leaf = g.members.lastWhere((m) => m.side == 'PATERNAL');
      g.removeMember(leaf.id);
      expect(g.findMember(leaf.id), isNull);
      same();
      final r = g.addMember(ClanMember(
        id: 'new_1',
        name: 'Nguyễn Văn Mới',
        relation: 'Con trai',
        branch: 'Chi 1',
        generation: 2,
        gender: 'male',
        parentId: 'sm_0',
      ));
      expect(r.valid, isTrue);
      expect(g.findMember('new_1')?.name, 'Nguyễn Văn Mới');
      same();
      final snap = g.takeSnapshot();
      g.mergeRemote(
        persons: [
          {...g.findMember('sm_3')!.toJson(), 'name': 'Đã đổi tên'},
          {
            ...g.findMember('sm_4')!.toJson(),
            'id': 'remote_1',
            'name': 'Người từ máy khác',
          },
        ],
        edges: const [],
      );
      expect(g.findMember('sm_3')?.name, 'Đã đổi tên');
      expect(g.findMember('remote_1')?.name, 'Người từ máy khác');
      same();
      g.restoreSnapshot(snap);
      expect(g.findMember('remote_1'), isNull);
      same();
    });
  });

  group('Dữ liệu lớn: thời gian', () {
    test('các việc hay làm vẫn nhanh với 500 người, 500 việc', () {
      final s = buildScaleState();
      final raw = jsonEncode(s.toJson());
      final budgets = <String, (double, double)>{
        'lưu ra JSON': (bestMs(() => jsonEncode(s.toJson())), 500),
        'đọc JSON': (bestMs(() => jsonDecode(raw)), 500),
        'hộp thông báo':
            (bestMs(() => s.computeInboxNotifications(referenceTime: scaleNow)), 500),
        'xếp 500 việc': (bestMs(() => s.groupTasks(s.tasks, scaleNow)), 150),
        'thứ tự in gia phả': (bestMs(() => s.genealogy.bookOrder()), 200),
        'thống kê họ': (bestMs(() => s.genealogy.stats()), 200),
        'nhánh gập sẵn': (bestMs(() => s.genealogy.defaultCollapsed()), 200),
        'giỗ sắp tới':
            (bestMs(() => s.upcomingAnniversaries(scaleNow, withinDays: 30)), 300),
      };
      for (final e in budgets.entries) {
        expect(e.value.$1, lessThan(e.value.$2),
            reason: '${e.key}: ${e.value.$1.toStringAsFixed(1)}ms');
      }
    });

    test('gia phả gấp 4 không chậm theo bình phương', () {
      final small = buildScaleState(people: 500, expenses: 10, tasks: 500, notifications: 10);
      final big = buildScaleState(people: 2000, expenses: 10, tasks: 2000, notifications: 10);
      Map<String, double> measure(FamilyHubState s) {
        final g = s.genealogy;
        return {
          'xưng hô cả danh sách': bestMs(() {
            for (final m in g.members) {
              s.relativeRelationFor(m.id);
            }
          }),
          'đời vợ cả cây': bestMs(() {
            final lookup = g.marriagesLookup();
            for (final m in g.members) {
              lookup(m.id);
            }
          }),
          'thứ tự in gia phả': bestMs(() => g.bookOrder()),
          'xếp việc': bestMs(() => s.groupTasks(s.tasks, scaleNow)),
          'tìm người theo mã': bestMs(() {
            for (final m in g.members) {
              g.findMember(m.id);
            }
          }),
        };
      }

      final a = measure(small);
      hubNowOverride = () => scaleNow;
      final b = measure(big);
      for (final k in a.keys) {
        expectNotQuadratic(k, a[k]!, b[k]!);
      }
    });
  });

  group('Dữ liệu hỏng không làm treo app', () {
    // Cha của A là C, của B là A, của C là B (vòng); D là cha của chính
    // mình; E trỏ tới người không có; vợ chồng với chính mình.
    FamilyHubState cyclic() {
      final s = buildScaleState(people: 40, expenses: 1, tasks: 1, notifications: 1);
      final g = s.genealogy;
      ClanMember p(String id, String? parent, {int gen = 3}) => ClanMember(
            id: id,
            name: 'Người $id',
            relation: 'Con trai',
            branch: 'Chi 1',
            generation: gen,
            gender: 'male',
            parentId: parent,
            isAlive: false,
            deathLunarDay: 5,
            deathLunarMonth: 12,
            childrenIds: id == 'cy_a' ? const ['cy_c'] : const [],
          );
      final j = g.toJson();
      j['members'] = [
        ...(j['members'] as List),
        p('cy_a', 'cy_c').toJson(),
        p('cy_b', 'cy_a').toJson(),
        p('cy_c', 'cy_b').toJson(),
        p('cy_d', 'cy_d').toJson(),
        p('cy_e', 'khong_co').toJson(),
        p('cy_f', 'cy_e', gen: 1).copyWith(spouseId: 'cy_f').toJson(),
      ];
      j['edges'] = [
        ...(j['edges'] as List),
        const RelationEdge(from: 'cy_a', to: 'cy_b', type: 'PARENT_CHILD').toJson(),
        const RelationEdge(from: 'cy_b', to: 'cy_a', type: 'PARENT_CHILD').toJson(),
        const RelationEdge(from: 'cy_f', to: 'cy_f', type: 'SPOUSE').toJson(),
        const RelationEdge(from: 'cy_d', to: 'khong_co', type: 'SPOUSE').toJson(),
      ];
      g.loadFromJson(j);
      return s;
    }

    test('các phép tính trên cây vẫn xong', () {
      final s = cyclic();
      final g = s.genealogy;
      for (final id in ['cy_a', 'cy_b', 'cy_c', 'cy_d', 'cy_e', 'cy_f']) {
        expect(g.ancestorsOf(id).length, lessThan(g.members.length));
        expect(PatrilinealTreeWidget.descendantCount(id, g.members),
            lessThanOrEqualTo(g.members.length));
        g.marriagesOf(id);
        g.childrenBySpouse(id);
        g.siblingLabel(g.findMember(id)!);
      }
      expect(g.bookOrder().length, g.members.length);
      g.defaultCollapsed(openUpTo: 5);
      g.stats();
      for (final m in g.members) {
        s.relativeRelationFor(m.id);
        kinshipCall(s, 'cy_a', m.id);
      }
      s.upcomingAnniversaries(scaleNow, withinDays: 400);
      s.computeInboxNotifications(referenceTime: scaleNow);
      expect(jsonDecode(jsonEncode(s.toJson())), isA<Map>());
    }, timeout: const Timeout(Duration(seconds: 60)));

    testWidgets('cây gia phả vẫn vẽ được', (tester) async {
      final s = cyclic();
      final g = s.genealogy;
      await tester.pumpWidget(treeApp(PatrilinealTreeWidget(
        members: g.members,
        marriagesOf: g.marriagesLookup(),
        isAdopted: g.adoptedLookup(),
        collapsedIds: const {},
        onToggleCollapse: (_) {},
      )));
      expect(tester.takeException(), isNull);
      expect(find.text('Người cy_e'), findsOneWidget);
    });
  });

  testWidgets('cây 500 người vẽ được, gập và mở được', (tester) async {
    final s = buildScaleState(expenses: 1, tasks: 1, notifications: 1);
    final g = s.genealogy;
    final collapsed = <String>{'sm_0'};
    Widget tree(Set<String> c) => treeApp(PatrilinealTreeWidget(
          members: g.members,
          marriagesOf: g.marriagesLookup(),
          isAdopted: g.adoptedLookup(),
          collapsedIds: c,
          onToggleCollapse: (_) {},
        ));
    await tester.pumpWidget(tree(collapsed));
    expect(tester.takeException(), isNull);
    // Gập ở gốc: chỉ còn ông tổ, nút gập ghi đủ số người bên dưới.
    final below = PatrilinealTreeWidget.descendantCount('sm_0', g.treeMembersForSide(''));
    expect(find.textContaining('$below'), findsWidgets);
    final sw = Stopwatch()..start();
    await tester.pumpWidget(tree(const {}));
    expect(tester.takeException(), isNull);
    // Mức trần rộng: trên máy cloud mất khoảng 2 giây.
    expect(sw.elapsedMilliseconds, lessThan(20000));
  }, timeout: const Timeout(Duration(minutes: 2)));

  testWidgets('sơ đồ quanh một người vẫn vẽ nhanh trong họ 2.000 người',
      (tester) async {
    final s = buildScaleState(people: 2000, expenses: 1, tasks: 1, notifications: 1);
    final g = s.genealogy;
    // Chọn người có nhiều con nhất để sơ đồ đông nhất.
    final kids = g.childrenByParentId();
    final busy = kids.entries.reduce((a, b) => a.value.length >= b.value.length ? a : b).key;
    for (final ego in [g.egoMemberId, busy, 'sm_0']) {
      final sw = Stopwatch()..start();
      await tester.pumpWidget(treeApp(
          EgoNetworkGraphWidget(members: g.members, egoMemberId: ego)));
      expect(tester.takeException(), isNull);
      expect(sw.elapsedMilliseconds, lessThan(5000), reason: ego);
    }
  });
}
