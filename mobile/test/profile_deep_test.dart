import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';

// Hồ sơ thành viên: tuổi đúng theo ngày sinh, ngày sinh nhật kế tiếp.
void main() {
  final now = DateTime(2026, 12, 4);
  test('age counts the birthday', () {
    expect(FamilyHubState.ageOn('20/12/1990', null, now), 35); // not yet this year
    expect(FamilyHubState.ageOn('04/12/1990', null, now), 36); // today
    expect(FamilyHubState.ageOn(null, 1990, now), 36); // year only
    expect(FamilyHubState.ageOn('01/01/2030', null, now), isNull);
  });

  test('days to the next birthday, 29/02 and 31st', () {
    expect(FamilyHubState.daysToBirthday('04/12', now), 0);
    expect(FamilyHubState.daysToBirthday('05/12/1990', now), 1);
    expect(FamilyHubState.daysToBirthday('03/12/1990', now), 364);
    // 2027 has no 29/02: kept on 28/02.
    expect(FamilyHubState.daysToBirthday('29/02/2000', now),
        DateTime(2027, 2, 28).difference(now).inDays);
    expect(FamilyHubState.daysToBirthday('31/13', now), isNull);
  });
}
