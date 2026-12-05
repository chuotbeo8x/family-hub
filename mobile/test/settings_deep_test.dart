import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';

// Cài đặt: khôi phục sao lưu không làm mất dữ liệu khi tệp sai hay hỏng;
// tạo mới thì không còn dữ liệu mẫu.
void main() {
  test('a wrong or broken backup leaves the data as it was', () {
    final s = FamilyHubState.sample();
    final n = s.expenses.length;
    final notes = s.sharedNotes.length;
    expect(s.importBackupJson('không phải json'), isFalse);
    expect(s.importBackupJson('{"foo": 1}'), isFalse); // not a Family Hub backup
    // Valid start, broken item later: expenses parse first, then a bad note.
    final j = s.toJson();
    j['expenses'] = <dynamic>[];
    j['sharedNotes'] = [
      {'id': 'x'} // missing required fields -> throws
    ];
    expect(s.importBackupJson(jsonEncode(j)), isFalse);
    expect(s.expenses.length, n);
    expect(s.sharedNotes.length, notes);
    // A good backup still works.
    expect(s.importBackupJson(s.exportBackupJson()), isTrue);
  });

  test('starting fresh leaves no sample data', () {
    final s = FamilyHubState();
    s.completeOnboardingCreateNew(fullName: 'Nguyễn Văn A', familyName: 'Nhà A');
    expect(s.expenses, isEmpty);
    expect(s.sharedNotes, isEmpty);
    expect(s.vehicles, isEmpty);
    expect(s.appliances, isEmpty);
    expect(s.splits, isEmpty);
    expect(s.shoppingList, isEmpty);
  });
}
