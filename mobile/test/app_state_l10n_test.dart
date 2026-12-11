import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('danh sách tính năng giữ chữ cũ', () {
    final loans = FamilyHubState.optionalModulesMeta
        .firstWhere((m) => m.id == OptionalModule.loans);
    expect(loans.title, 'Vay & trả góp');
    expect(loans.groupTitle, 'Tài chính');
    final tasks = FamilyHubState.optionalModulesMeta
        .firstWhere((m) => m.id == OptionalModule.tasks);
    expect(FamilyHubState.moduleWording(tasks, AppSpace.clan).title, 'Việc họ');
  });

  test('câu khi vào không gian bằng mã mời', () {
    expect(vi.inviteRedeemJoinedOwn('Họ Nguyễn'),
        'Đã vào Họ Nguyễn bằng hồ sơ của bạn.');
    expect(en.inviteRedeemJoinedOwn('Nguyen clan'),
        'Joined Nguyen clan with your profile.');
    expect(vi.notifTimeToday('08:05'), 'Hôm nay, 08:05');
    expect(vi.notifTaskAssigned('Mai', 'Hùng'), 'Mai giao việc cho Hùng');
    expect(vi.branchMergeSummary('Chi 2', 3, 1), 'Ghép nhánh Chi 2: thêm 3, gộp 1');
  });

  test('tên dịp khấn khi sự kiện đã xoá', () {
    final s = FamilyHubState.sample();
    expect(s.occasionLabel('event:khong_co'), 'Sự kiện đã xoá');
    expect(s.occasionLabel('anniv:khong_co'), 'Giỗ (người đã xoá)');
  });
}
