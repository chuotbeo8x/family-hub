import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:flutter_test/flutter_test.dart';

/// Gói nhắc việc (rà lại 11/12/2026): lỗi 3, 5, 7.
void main() {
  group('Lỗi 3: Hộp thư hiện mọi giỗ sắp tới', () {
    FamilyHubState withTwoGio() {
      final s = FamilyHubState.sample();
      s.updateSpaceSettings(
          s.spaceSettings(AppSpace.clan).copyWith(anniversaryScope: 3));
      s.genealogy.addMembersQuiet([
        // 25/10 âm 2026 = 03/12/2026; 27/10 âm 2026 = 05/12/2026.
        const ClanMember(
          id: 'gioA',
          name: 'Cụ Giỗ A',
          relation: 'Cụ',
          branch: 'Trưởng',
          generation: 1,
          isAlive: false,
          deathLunarDay: 25,
          deathLunarMonth: 10,
        ),
        const ClanMember(
          id: 'gioB',
          name: 'Cụ Giỗ B',
          relation: 'Cụ',
          branch: 'Trưởng',
          generation: 1,
          isAlive: false,
          deathLunarDay: 27,
          deathLunarMonth: 10,
        ),
      ]);
      return s;
    }

    test('hai giỗ cùng tuần đều có trong danh sách sắp tới, gần trước', () {
      final s = withTwoGio();
      final now = DateTime(2026, 11, 28);
      final list = s.upcomingAnniversaries(now, withinDays: 14);
      final ids = [for (final a in list) a.member.id];
      expect(ids, containsAll(['gioA', 'gioB']));
      expect(ids.indexOf('gioA'), lessThan(ids.indexOf('gioB')));
      for (var i = 1; i < list.length; i++) {
        expect(list[i].daysUntil, greaterThanOrEqualTo(list[i - 1].daysUntil));
      }
      // Giỗ gần nhất vẫn là phần tử đầu.
      expect(list.first.daysUntil, s.getNextAnniversary(now)!.daysUntil);
      // Ngoài khoảng thì không lấy.
      expect(
          s
              .upcomingAnniversaries(now, withinDays: 5)
              .map((a) => a.member.id),
          isNot(contains('gioB')));
    });

    test('Hộp thư có thông báo cho cả hai giỗ', () {
      final s = withTwoGio();
      final inbox =
          s.computeInboxNotifications(referenceTime: DateTime(2026, 11, 28, 8));
      final anniv = [
        for (final n in inbox)
          if (n.id.startsWith('live_anniv_')) n.id,
      ];
      expect(anniv.any((id) => id.contains('gioA')), isTrue);
      expect(anniv.any((id) => id.contains('gioB')), isTrue);
    });
  });

  group('Lỗi 5: nhắc uống thuốc theo đúng lịch', () {
    // Thứ 2, 07/12/2026, 10:00.
    final now = DateTime(2026, 12, 7, 10);
    MedicineDose dose({
      List<int> repeatDays = const [],
      String startDate = '',
      String endDate = '',
      String time = '08:00',
    }) =>
        MedicineDose(
          alarmId: 4242,
          title: 'Thuốc',
          timeLabel: time,
          dosage: '1 viên',
          memberName: 'Bà',
          repeatDays: repeatDays,
          startDate: startDate,
          endDate: endDate,
        );

    test('không ngày kết thúc, không chọn thứ: nhắc mỗi ngày từ mai', () {
      final plan = planMedicineAlarms(dose(), now);
      expect(plan, hasLength(1));
      expect(plan.single.id, 4242);
      expect(plan.single.repeat, MedicineAlarmRepeat.daily);
      expect(plan.single.first, DateTime(2026, 12, 8, 8));
    });

    test('chỉ thứ 2, 4, 6: ba nhắc lặp theo tuần đúng thứ', () {
      final plan = planMedicineAlarms(dose(repeatDays: const [5, 1, 3]), now);
      expect(plan.map((p) => p.repeat).toSet(), {MedicineAlarmRepeat.weekly});
      expect(plan.map((p) => p.first.weekday), [1, 3, 5]);
      // Thứ 2 hôm nay đã qua 8:00 nên lần đầu là thứ 2 tuần sau.
      expect(plan.first.first, DateTime(2026, 12, 14, 8));
      expect(plan[1].first, DateTime(2026, 12, 9, 8));
      expect(plan.map((p) => p.id).toSet(), hasLength(3));
      expect(plan.any((p) => p.id == 4242), isFalse);
      for (final p in plan) {
        expect(medicineAlarmIds(4242), contains(p.id));
      }
    });

    test('chưa tới ngày bắt đầu: lần đầu là ngày bắt đầu', () {
      final plan = planMedicineAlarms(dose(startDate: '20/12/2026'), now);
      expect(plan.single.first, DateTime(2026, 12, 20, 8));
    });

    test('có ngày kết thúc: nhắc từng ngày tới hết đợt rồi thôi', () {
      final plan = planMedicineAlarms(
          dose(endDate: '10/12/2026', time: '20:00'), now);
      expect(plan.map((p) => p.first), [
        DateTime(2026, 12, 7, 20),
        DateTime(2026, 12, 8, 20),
        DateTime(2026, 12, 9, 20),
        DateTime(2026, 12, 10, 20),
      ]);
      expect(plan.map((p) => p.repeat).toSet(), {MedicineAlarmRepeat.once});
    });

    test('đợt có chọn thứ chỉ nhắc đúng thứ trong đợt', () {
      final plan = planMedicineAlarms(
          dose(repeatDays: const [2, 4], endDate: '20/12/2026'), now);
      expect(plan.map((p) => p.first.weekday).toSet(), {2, 4});
      expect(plan, hasLength(4)); // 08, 10, 15, 17/12
    });

    test('hết đợt thì không nhắc', () {
      expect(planMedicineAlarms(dose(endDate: '01/12/2026'), now), isEmpty);
    });

    test('đợt dài chỉ đặt trước một số ngày', () {
      final plan = planMedicineAlarms(dose(endDate: '31/12/2027'), now);
      expect(plan, hasLength(medicineCourseAlarmDays));
      expect(plan.map((p) => p.id).toSet(), hasLength(medicineCourseAlarmDays));
    });

    test('mã nhắc phụ không trùng khoảng của việc, sự kiện, Két', () {
      for (final id in [1000, 4242, 599999999]) {
        final ids = medicineAlarmIds(id);
        expect(ids.toSet(), hasLength(ids.length));
        for (final x in ids.skip(1)) {
          expect(x, greaterThanOrEqualTo(1500000000));
          expect(x, lessThan(2147483647));
        }
      }
    });

    test('đổi từ theo thứ sang hằng ngày thì nhắc theo thứ bị huỷ', () async {
      final alarms = MockLocalAlarmService();
      final s = FamilyHubState.sample(alarmService: alarms);
      await s.addMedicineDose(
        title: 'Vitamin',
        timeLabel: '07:30',
        dosage: '1 viên',
        memberName: 'Bà Nội',
        repeatDays: const [1, 3, 5],
      );
      final added = s.medicineDoses.last;
      final ids = medicineAlarmIds(added.alarmId).toSet();
      Future<List<int>> active() async => [
            for (final a in await alarms.getActiveAlarms())
              if (ids.contains(a.id)) a.id,
          ];
      expect(await active(), hasLength(3));
      await s.updateMedicineDose(added.copyWith(repeatDays: const []));
      expect(await active(), [added.alarmId]);
      await s.removeMedicineDose(added.alarmId);
      expect(await active(), isEmpty);
    });
  });
}
