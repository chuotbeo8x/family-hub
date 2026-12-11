import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/utils/date_format.dart';

// Hôm nay: khung "Cần làm ngay" gom việc trễ, hoá đơn trễ, giấy tờ hết hạn.
void main() {
  test('late things are gathered; done ones drop out', () {
    final s = FamilyHubState();
    final now = DateTime.now();
    final past = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 4));
    s.addTask(HouseholdTask(
        id: 'u_t', title: 'Nộp hồ sơ', assignee: '', dueDate: formatDdMmYyyy(past)));
    s.addVaultDocument(VaultDocument(
        id: 'u_d', title: 'Bảo hiểm xe', type: 'Bảo hiểm', encryptedSize: '', updatedAt: '',
        expiryDate: formatDdMmYyyy(past)));
    var u = s.urgentNow();
    expect(u.any((x) => x.kind == 'task' && x.id == 'u_t'), isTrue);
    expect(u.any((x) => x.kind == 'doc' && x.id == 'u_d'), isTrue);
    s.toggleTaskCompleted('u_t');
    u = s.urgentNow();
    expect(u.any((x) => x.id == 'u_t'), isFalse);
    expect(s.urgentNow(space: AppSpace.clan).any((x) => x.id == 'u_t'), isFalse);
  });
}
