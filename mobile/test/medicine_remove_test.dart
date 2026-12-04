import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';

void main() {
  test('xoá thuốc nhiều giờ: mọi liều biến mất ngay, trước lần await đầu', () async {
    final s = FamilyHubState();
    final gid = await s.saveMedicine(
      title: 'Thuốc ba lần',
      times: const ['07:00', '12:00', '19:00'],
      dosage: '1 viên',
      memberName: 'Bố',
    );
    expect(s.medicineDoses.where((d) => d.groupKey == gid).length, 3);
    final pending = s.removeMedicine(gid); // chưa await
    expect(s.medicineDoses.where((d) => d.groupKey == gid), isEmpty);
    await pending;
    expect(s.medicineDoses.where((d) => d.groupKey == gid), isEmpty);
  });
}
