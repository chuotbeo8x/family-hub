// Dữ liệu lớn cho bộ thử tải nặng (kế hoạch kiểm thử nâng cao, mục 5):
// gia phả nhiều đời có nhiều đời vợ, khoản thu chi, việc, thông báo đã lưu.
import 'dart:convert';
import 'dart:math';

import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/utils/hub_clock.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';

/// Ngày cố định để thời gian đo không phụ thuộc hôm nay.
final scaleNow = DateTime(2026, 12, 18, 9, 30);

String _dmy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// Gia phả [people] người theo dòng nội (chồng và con), mỗi người đàn ông
/// có vợ (một số có hai đời vợ, đời trước ly hôn hoặc đã mất), chia
/// [generations] đời. Tổ tiên đã mất có ngày giỗ âm lịch.
({List<ClanMember> members, List<RelationEdge> edges}) buildBigClan({
  int people = 500,
  int generations = 10,
  int seed = 7,
}) {
  final rnd = Random(seed);
  final members = <ClanMember>[];
  final edges = <RelationEdge>[];
  var n = 0;
  String nextId() => 'sm_${n++}';

  // Đàn ông của đời trước, để gắn con.
  var fathers = <ClanMember>[];
  final root = ClanMember(
    id: nextId(),
    name: 'Nguyễn Văn Tổ',
    relation: 'Thuỷ tổ',
    branch: 'Chi 1',
    generation: 1,
    gender: 'male',
    birthYear: 1700,
    isAlive: false,
    deathLunarDay: 12,
    deathLunarMonth: 3,
  );
  members.add(root);
  fathers = [root];

  void addWife(ClanMember husband, {String status = ''}) {
    final w = ClanMember(
      id: nextId(),
      name: 'Trần Thị Vợ ${members.length}',
      relation: 'Vợ',
      branch: husband.branch,
      generation: husband.generation,
      gender: 'female',
      side: 'SPOUSE',
      spouseId: status.isEmpty ? husband.id : null,
      birthYear: husband.birthYear == null ? null : husband.birthYear! + 2,
      isAlive: husband.isAlive && status != 'widowed',
      deathLunarDay: husband.isAlive ? null : 1 + rnd.nextInt(29),
      deathLunarMonth: husband.isAlive ? null : 1 + rnd.nextInt(12),
    );
    members.add(w);
    edges.add(RelationEdge(
        from: husband.id, to: w.id, type: 'SPOUSE', status: status));
  }

  addWife(root);
  final perGen = (people / generations).ceil();
  for (var g = 2; g <= generations && members.length < people; g++) {
    final nextFathers = <ClanMember>[];
    var made = 0;
    var fi = 0;
    while (made < perGen && members.length < people && fathers.isNotEmpty) {
      final father = fathers[fi % fathers.length];
      fi++;
      final kids = 1 + rnd.nextInt(3);
      for (var k = 0; k < kids && members.length < people; k++) {
        final isMale = rnd.nextInt(3) != 0;
        final year = 1700 + (g - 1) * 30 + rnd.nextInt(10);
        final alive = year > 1940;
        final c = ClanMember(
          id: nextId(),
          name: isMale ? 'Nguyễn Văn Đời$g Số$n' : 'Nguyễn Thị Đời$g Số$n',
          relation: isMale ? 'Con trai' : 'Con gái',
          branch: 'Chi ${1 + (fi % 4)}',
          generation: g,
          gender: isMale ? 'male' : 'female',
          parentId: father.id,
          birthYear: year,
          birthOrder: k + 1,
          isAlive: alive,
          deathLunarDay: alive ? null : 1 + rnd.nextInt(29),
          deathLunarMonth: alive ? null : 1 + rnd.nextInt(12),
          phone: alive ? '09${(10000000 + n).toString()}' : '',
        );
        members.add(c);
        edges.add(
            RelationEdge(from: father.id, to: c.id, type: 'PARENT_CHILD'));
        made++;
        if (isMale) {
          nextFathers.add(c);
          if (members.length < people) {
            // Một phần năm có đời vợ trước (ly hôn hoặc đã mất).
            if (rnd.nextInt(5) == 0 && members.length < people - 1) {
              addWife(c, status: rnd.nextBool() ? 'divorced' : 'widowed');
            }
            addWife(c);
          }
        }
      }
    }
    if (nextFathers.isEmpty) break;
    fathers = nextFathers;
  }
  // Người cuối dòng làm "bản thân".
  final last = members.lastWhere((m) => m.side == 'PATERNAL' && m.isMale);
  final selfIdx = members.indexOf(last);
  members[selfIdx] = last.copyWith(side: 'SELF');
  return (members: members, edges: edges);
}

List<Map<String, dynamic>> buildExpenses(int count) => [
      for (var i = 0; i < count; i++)
        ExpenseRecord(
          id: 'sx_$i',
          title: 'Khoản $i',
          amount: 10000 + (i * 7919) % 900000,
          category: const ['Ăn uống', 'Điện nước', 'Học phí', 'Đi lại'][i % 4],
          isShared: i % 3 != 0,
          isIncome: i % 9 == 0,
          date: _dmy(scaleNow.subtract(Duration(days: i % 720))),
        ).toJson(),
    ];

List<Map<String, dynamic>> buildTasks(int count) {
  const kinds = ['Một lần', 'Hằng ngày', 'Theo thứ', 'Hằng tuần', 'Hằng tháng', 'Theo giờ', 'Theo ngày âm'];
  return [
    for (var i = 0; i < count; i++)
      HouseholdTask(
        id: 'st_$i',
        title: 'Việc $i',
        assignee: '',
        dueDate: i % 11 == 0
            ? ''
            : _dmy(scaleNow.add(Duration(days: (i % 120) - 60))),
        dueTime: i % 2 == 0 ? '${(7 + i % 12).toString().padLeft(2, '0')}:00' : null,
        recurrence: i % 11 == 0 ? 'Một lần' : kinds[i % kinds.length],
        repeatWeekdays: i % kinds.length == 2 ? const [1, 3, 5] : const [],
        repeatIntervalHours: i % kinds.length == 5 ? 3 : null,
        completed: i % 7 == 0,
        spaceOwner: i % 4 == 0 ? AppSpace.personal : AppSpace.family,
      ).toJson(),
  ];
}

List<Map<String, dynamic>> buildSavedNotifications(int count) => [
      for (var i = 0; i < count; i++)
        HubNotification(
          id: 'sn_$i',
          space: i % 2 == 0 ? AppSpace.family : AppSpace.clan,
          priority: NotificationPriority.p2Reminder,
          category: NotificationCategory.values[i % NotificationCategory.values.length],
          title: 'Thông báo $i',
          body: 'Nội dung $i',
          createdAtIso:
              scaleNow.subtract(Duration(hours: i * 5)).toIso8601String(),
          timeLabel: '',
          isRead: i % 3 == 0,
        ).toJson(),
    ];

/// Một máy đã qua lần đầu, có nhà và họ, rồi nạp dữ liệu lớn.
FamilyHubState buildScaleState({
  int people = 500,
  int expenses = 1000,
  int tasks = 500,
  int notifications = 300,
}) {
  hubNowOverride = () => scaleNow;
  final s = FamilyHubState(
    storage: MemoryKeyValueStore(),
    alarmService: MockLocalAlarmService(),
  );
  s.completeOnboardingCreateNew(fullName: 'Nguyễn An', familyName: 'Nhà An');
  s.createClan(name: 'Họ Nguyễn');
  final clan = buildBigClan(people: people);
  final j = jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>;
  final selfId = clan.members.firstWhere((m) => m.side == 'SELF').id;
  j['genealogy'] = {
    'egoMemberId': selfId,
    'members': [for (final m in clan.members) m.toJson()],
    'edges': [for (final e in clan.edges) e.toJson()],
  };
  j['expenses'] = buildExpenses(expenses);
  j['tasks'] = buildTasks(tasks);
  j['savedNotifications'] = buildSavedNotifications(notifications);
  final ok = s.importBackupJson(jsonEncode(j));
  if (!ok) throw StateError('scale fixture did not import');
  return s;
}
