import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';

// Sức khoẻ: "đã uống" theo từng ngày, quên uống, nhật ký, đợt thuốc,
// một thuốc nhiều giờ, kho thuốc trừ theo lần uống, nhắc tiêm, tái
// khám, lịch tiêm trẻ em, quyền người cần chăm sóc.
String dmy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

void main() {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);

  test('a dose ticked today is due again tomorrow', () async {
    final s = FamilyHubState.sample();
    await s.toggleMedicineTaken(101);
    final d = s.medicineDoses.firstWhere((x) => x.alarmId == 101);
    expect(d.takenOnDay(today), isTrue);
    expect(d.takenOnDay(today.add(const Duration(days: 1))), isFalse);
    final tomorrow = DateTime(today.year, today.month, today.day + 1, 7);
    expect(s.computeInboxNotifications(referenceTime: tomorrow).any((n) => n.id == 'live_med_101'), isTrue);
  });

  test('an hour past the time and not ticked: forgotten, family told', () {
    final s = FamilyHubState.sample();
    final at = DateTime(today.year, today.month, today.day, 9, 30); // dose 101 at 08:00
    expect(s.missedDoses(now: at).map((d) => d.alarmId), contains(101));
    expect(s.missedDoses(now: DateTime(today.year, today.month, today.day, 8, 30)).map((d) => d.alarmId),
        isNot(contains(101)));
    final n = s.computeInboxNotifications(referenceTime: at).firstWhere((x) => x.id == 'live_med_101');
    expect(n.title, contains('chưa uống'));
  });

  test('ticking logs who and when; unticking removes it', () async {
    final s = FamilyHubState.sample();
    await s.toggleMedicineTaken(101);
    final key = s.medicineDoses.firstWhere((x) => x.alarmId == 101).groupKey;
    expect(s.medLogFor(key).single.byName, s.actingDisplayName);
    await s.toggleMedicineTaken(101);
    expect(s.medLogFor(key), isEmpty);
  });

  test('one medicine, two times; a finished course stops', () async {
    final alarms = MockLocalAlarmService();
    final s = FamilyHubState.sample(alarmService: alarms);
    final gid = await s.saveMedicine(
      title: 'Kháng sinh',
      times: ['07:00', '19:00'],
      dosage: '',
      memberName: 'Bé Bắp',
      memberIds: const ['fm4'],
      spaceOwner: AppSpace.family,
      endDate: dmy(today.add(const Duration(days: 2))),
      pillsPerDose: 0.5,
    );
    final group = s.medicineDoses.where((d) => d.groupKey == gid).toList();
    expect(group.map((d) => d.timeLabel), ['07:00', '19:00']);
    expect(s.medPerDay(gid), 1.0);
    expect(s.dosesOn(today.add(const Duration(days: 3))).where((d) => d.groupKey == gid), isEmpty);
    // Down to one time: the other dose and its alarm go.
    final dropped = group.last.alarmId;
    await s.saveMedicine(
        groupKey: gid, title: 'Kháng sinh', times: ['07:00'], dosage: '', memberName: 'Bé Bắp');
    expect(s.medicineDoses.where((d) => d.groupKey == gid), hasLength(1));
    expect((await alarms.getActiveAlarms()).any((a) => a.id == dropped), isFalse);
  });

  test('ticked pills come off the count at once', () async {
    final s = FamilyHubState.sample();
    final gid = await s.saveMedicine(
        title: 'Canxi', times: ['08:00', '20:00'], dosage: '', memberName: 'Nguyễn Hùng', pillsPerDose: 2);
    final first = s.medicineDoses.firstWhere((d) => d.groupKey == gid);
    s.setMedicineStock(first.alarmId, 40, 0);
    expect(s.medicineStockForGroup(gid)!.perDay, 4);
    expect(s.medPillsNow(gid), 40);
    await s.toggleMedicineTaken(first.alarmId);
    expect(s.medPillsNow(gid), 38);
    expect(s.medDaysLeft(gid), 9);
  });

  test('shots 3 days ahead and follow-up visits are reminded and on the calendar', () {
    final s = FamilyHubState.sample();
    s.addVaccine(VaccineShot(
        id: 'vx', memberName: 'Bé Bắp', name: 'Sởi', scheduledDate: dmy(today.add(const Duration(days: 2)))));
    s.saveMedicalVisit(MedicalVisit(
        id: 'mvx', personId: 'fm5', personName: 'Bà Hoa', date: dmy(today), nextVisit: dmy(today.add(const Duration(days: 3)))));
    final ids = s.upcomingHealth(now: now).map((u) => u.id);
    expect(ids, containsAll(['vac_vx', 'revisit_mvx']));
    expect(s.computeInboxNotifications().any((n) => n.id == 'live_health_revisit_mvx'), isTrue);
    expect(s.unifiedEventsForDate(today.add(const Duration(days: 3))).any((i) => i.id == 'u_revisit_mvx'), isTrue);
    final task = s.addRevisitTask(s.medicalVisits.firstWhere((v) => v.id == 'mvx'))!;
    expect(task.dueDate, dmy(today.add(const Duration(days: 3))));
    expect(task.title, contains('Bà Hoa'));
  });

  test('visit cost goes to Thu chi once', () {
    final s = FamilyHubState.sample();
    final before = s.expenses.length;
    final v = MedicalVisit(id: 'mvc', personName: 'An', date: dmy(today), cost: 350000);
    s.saveMedicalVisit(v, toFinance: true);
    s.saveMedicalVisit(v, toFinance: true); // same cost: not again
    expect(s.expenses.length, before + 1);
    expect(s.expenses.first.category, 'Y tế');
  });

  test('childhood shots dated from the birth day; past ones marked given', () {
    final s = FamilyHubState.sample();
    final n = s.addVaccineSeries(
      memberName: 'Bé Na',
      memberIds: const ['x_na'],
      birth: DateTime(2026, 1, 31),
      now: DateTime(2026, 6, 1),
    );
    expect(n, childVaccineSchedule.length);
    final mine = s.vaccines.where((v) => v.memberName == 'Bé Na').toList();
    final m1 = mine.firstWhere((v) => v.name == '6 trong 1 – mũi 1');
    expect(m1.scheduledDate, '31/03/2026');
    expect(m1.completed, isTrue);
    expect(mine.firstWhere((v) => v.name == 'Sởi').completed, isFalse); // 31/10/2026
    expect(mine.firstWhere((v) => v.name == '6 trong 1 – mũi 2').scheduledDate, '30/04/2026');
    expect(s.addVaccineSeries(memberName: 'Bé Na', memberIds: const ['x_na'], birth: DateTime(2026, 1, 31)), 0);
  });

  test('the person cared for ticks only their own doses', () async {
    final s = FamilyHubState.sample();
    final hoa = s.spaceSettings(AppSpace.family).members.firstWhere((m) => m.id == 'fm5');
    s.updateSpaceMember(AppSpace.family, hoa.copyWith(accessLevel: SpaceAccessLevel.viewer));
    s.setActingMember('fm5');
    final own = s.medicineDoses.firstWhere((d) => d.alarmId == 102); // Bà Nội, fm5
    final other = s.medicineDoses.firstWhere((d) => d.alarmId == 101);
    expect(s.canEditHealth(AppSpace.family), isFalse);
    expect(s.canMarkDose(own), isTrue);
    expect(s.canMarkDose(other), isFalse);
    await s.toggleMedicineTaken(101);
    expect(s.medicineDoses.firstWhere((d) => d.alarmId == 101).taken, isFalse);
  });

  test('old saves: a bare "taken" flag no longer sticks; new fields kept', () async {
    final old = MedicineDose.fromJson({
      'alarmId': 5, 'title': 'X', 'timeLabel': '08:00', 'dosage': '', 'memberName': 'A', 'taken': true,
    });
    expect(old.taken, isFalse);
    final s = FamilyHubState.sample();
    final gid = await s.saveMedicine(
        title: 'Y', times: ['06:00', '18:00'], dosage: '', memberName: 'A', endDate: '31/12/2026', pillsPerDose: 2);
    await s.toggleMedicineTaken(s.medicineDoses.firstWhere((d) => d.groupKey == gid).alarmId);
    final back = FamilyHubState()..importBackupJson(s.exportBackupJson());
    final g = back.medicineDoses.where((d) => d.groupKey == gid).toList();
    expect(g, hasLength(2));
    expect(g.first.endDate, '31/12/2026');
    expect(g.first.pillsPerDose, 2);
    expect(g.first.taken, isTrue);
    expect(back.medLogFor(gid), hasLength(1));
  });
}
