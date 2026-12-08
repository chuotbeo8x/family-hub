import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Nhịp cầu yêu thương: quan hệ của người có tài khoản', () {
    test('thành viên đồng bộ về (quan hệ rỗng) lấy quan hệ từ cây gia phả',
        () {
      final s = FamilyHubState.sample(
        storage: MemoryKeyValueStore(),
        alarmService: MockLocalAlarmService(),
      );
      addTearDown(s.dispose);
      // Bà Lan (m7) có tài khoản trong nhà: máy chủ không gửi quan hệ, tỉnh.
      s.addSpaceMember(
        AppSpace.family,
        const SpaceMember(
          id: 'cm_lan',
          personId: 'm7',
          name: 'Bà Lê Thị Lan',
          relation: '',
          role: 'Thành viên',
        ),
      );

      final now = DateTime(2026, 12, 8, 8);
      final lan = s
          .computeCareSuggestions(now)
          .where((c) => c.personName == 'Bà Lê Thị Lan')
          .toList();
      expect(lan, hasLength(1), reason: 'không bị lặp, vẫn được gợi ý');
      expect(lan.single.relation, 'Mẹ vợ');
      expect(lan.single.spaceOwner, AppSpace.family);
    });

    test('không gợi ý chính mình dù có tài khoản trong nhà', () {
      final s = FamilyHubState.sample(
        storage: MemoryKeyValueStore(),
        alarmService: MockLocalAlarmService(),
      );
      addTearDown(s.dispose);
      final names = s
          .computeCareSuggestions(DateTime(2026, 12, 8, 8))
          .map((c) => c.personName);
      expect(names, isNot(contains('Nguyễn Hùng')));
    });
  });
}
