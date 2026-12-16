import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';

void main() {
  group('DEC-013 medicine stock', () {
    test('days left count down from the count, low at 5 days', () {
      final st = MedicineStock(
          alarmId: 1, pillsLeft: 20, perDay: 2, countedAtIso: DateTime(2026, 11, 20).toIso8601String());
      expect(st.daysLeft(DateTime(2026, 11, 20)), 10);
      expect(st.daysLeft(DateTime(2026, 11, 25)), 5);
      expect(st.pillsNow(DateTime(2026, 11, 25)), 10);
      expect(st.daysLeft(DateTime(2026, 12, 10)), 0);
    });

    test('seed: Amlodipine counted on 1/11 with 30 pills runs out', () {
      final s = FamilyHubState.sample();
      final low = s.lowMedicines(DateTime(2026, 11, 28));
      expect(low.map((l) => l.dose.alarmId), contains(101));
      expect(low.first.daysLeft, 3);
      final notes = s.computeInboxNotifications(referenceTime: DateTime(2026, 11, 28));
      expect(notes.any((n) => n.id == 'live_stock_101'), isTrue);
      s.setMedicineStock(101, 60, 1, at: DateTime(2026, 11, 28));
      expect(s.lowMedicines(DateTime(2026, 11, 28)).map((l) => l.dose.alarmId), isNot(contains(101)));
    });
  });

  group('DEC-013 vitals', () {
    test('thresholds', () {
      VitalReading r(String k, double v, [double? v2]) =>
          VitalReading(id: 'x', personName: 'Bà', kind: k, value: v, value2: v2, atIso: '');
      expect(vitalWarning(r('bp', 130, 85)), isNull);
      expect(vitalWarning(r('bp', 145, 85)), 'Huyết áp cao');
      expect(vitalWarning(r('bp', 120, 92)), 'Huyết áp cao');
      expect(vitalWarning(r('bp', 85, 55)), 'Huyết áp thấp');
      expect(vitalWarning(r('sugar', 7.2)), 'Đường huyết cao');
      expect(vitalWarning(r('sugar', 3.5)), 'Đường huyết thấp');
      expect(vitalWarning(r('weight', 55), previous: r('weight', 51.5)), 'Tăng cân nhanh');
      expect(vitalWarning(r('weight', 52), previous: r('weight', 51.5)), isNull);
    });

    test('an out-of-range reading tells the family', () {
      final s = FamilyHubState.sample();
      List<FamilyMessage> msgs() => s.messagesForChannel(MessageChannelType.familyChat);
      final before = msgs().length;
      s.addVital(personId: 'fm5', personName: 'Bà Hoa', kind: 'sugar', value: 8.4);
      expect(msgs().length, before + 1);
      expect(msgs().any((m) => m.content.contains('Đường huyết cao')), isTrue);
      s.addVital(personId: 'fm5', personName: 'Bà Hoa', kind: 'sugar', value: 5.5);
      expect(msgs().length, before + 1);
      expect(s.vitalAlerts(DateTime(2026, 11, 28)).any((a) => a.warning == 'Huyết áp cao'), isTrue);
    });
  });

  group('DEC-013 meals and classes', () {
    test('allergy tags flag dishes through their ingredients', () {
      final s = FamilyHubState.sample();
      final c = s.dietConflictsForDishes(['Sườn xào chua ngọt', 'Canh bí xanh tôm']);
      expect(c.single, contains('Dị ứng tôm'));
      // Tôm rim thịt: the name and the ingredient both say tôm.
      expect(s.dietConflictsForDishes(['Tôm rim thịt']), isNotEmpty);
      expect(s.dietConflictsForDishes(['Gà rang gừng']), isEmpty);
    });

    test('extra classes repeat on their weekdays and show in the calendar', () {
      final s = FamilyHubState.sample();
      final tue = DateTime(2026, 12, 1); // Thứ 3
      expect(tue.weekday, 2);
      expect(s.classesOn(tue).map((c) => c.subject), contains('Tiếng Anh'));
      expect(s.classesOn(DateTime(2026, 12, 2)), isEmpty);
      final items = s.unifiedEventsForDate(tue);
      expect(items.any((i) => i.id.startsWith('u_class_cls_1')), isTrue);
    });
  });

  group('DEC-014 papers, vehicles, appliances', () {
    test('papers within 90 days are reminded and sit on the calendar', () {
      final s = FamilyHubState.sample();
      final now = DateTime(2026, 11, 28);
      final list = s.expiringDocs(now);
      expect(list.map((e) => e.doc.id), containsAll(['v6', 'v1']));
      expect(list.first.doc.id, 'v6');
      expect(list.first.daysLeft, 22);
      // 30 days before the passport expires, and the day itself.
      expect(s.unifiedEventsForDate(DateTime(2026, 11, 20)).any((i) => i.id == 'u_docexp_v6_30'), isTrue);
      expect(s.unifiedEventsForDate(DateTime(2026, 12, 20)).any((i) => i.id == 'u_docexp_v6_0'), isTrue);
      final back =
          FamilyHubState()..importBackupJson(s.exportBackupJson(includeSensitive: true));
      expect(back.vaultDocs.firstWhere((d) => d.id == 'v6').expiryDate, '20/12/2026');
    });

    test('maintenance by km: next mark, reminder, ODO follows', () {
      final s = FamilyHubState.sample();
      // Mazda at 34.200 km, oil due at 34.500.
      final due = s.servicesDue;
      expect(due.any((d) => d.vehicle.id == 'veh_1' && d.kmLeft == 300), isTrue);
      final log = s.addMaintenance(vehicleId: 'veh_1', kind: 'Thay dầu', km: 34600)!;
      // A car: next oil change 5.000 km or 6 months later.
      expect(log.nextKm, 39600);
      expect(log.nextDate, isNotEmpty);
      expect(s.vehicles.firstWhere((v) => v.id == 'veh_1').odometerKm, 34600);
      expect(s.servicesDue.any((d) => d.vehicle.id == 'veh_1'), isFalse);
    });

    test('appliances are saved', () {
      final s = FamilyHubState.sample();
      s.saveAppliance(const HomeAppliance(id: 'ap_x', name: 'Tủ lạnh', repairerPhone: '0900000000'));
      final back = FamilyHubState()..importBackupJson(s.exportBackupJson());
      expect(back.appliances.any((a) => a.id == 'ap_x' && a.repairerPhone == '0900000000'), isTrue);
    });
  });

  group('DEC-016 golden board', () {
    test('a certificate waits, then goes on the board when approved', () {
      final s = FamilyHubState.sample();
      final awards = s.scholarshipsForSpace(AppSpace.clan).length;
      final sub = s.submitScholarship(
          studentName: 'Bé Bắp', achievement: 'Bé ngoan', schoolYear: '2026-2027')!;
      expect(s.pendingScholarships.any((x) => x.id == sub.id), isTrue);
      expect(s.reviewScholarship(sub.id, approve: true, reward: 500000), s.canReviewScholarship);
      if (s.canReviewScholarship) {
        expect(s.pendingScholarships.any((x) => x.id == sub.id), isFalse);
        expect(s.scholarshipsForSpace(AppSpace.clan).length, awards + 1);
        expect(s.scholarshipsForSpace(AppSpace.clan).first.rewardAmount, 500000);
        // Cannot review twice.
        expect(s.reviewScholarship(sub.id, approve: true), isFalse);
      }
    });

    test('rejected keeps the reason and adds nothing', () {
      final s = FamilyHubState.sample();
      final awards = s.scholarshipsForSpace(AppSpace.clan).length;
      s.reviewScholarship('ss_1', approve: false, note: 'Thiếu ảnh');
      if (s.canReviewScholarship) {
        final sub = s.scholarshipSubmissions.firstWhere((x) => x.id == 'ss_1');
        expect(sub.status, 'rejected');
        expect(sub.reviewNote, 'Thiếu ảnh');
      }
      expect(s.scholarshipsForSpace(AppSpace.clan).length, awards);
    });
  });
}
