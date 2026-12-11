import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/cloud/invite_redeem_client.dart';
import 'package:family_hub/core/state/settings_models.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/features/settings/presentation/account_sync_section.dart';
import 'package:family_hub/features/settings/presentation/clan_cloud_section.dart';
import 'package:family_hub/features/settings/presentation/family_invite_section.dart';
import 'package:family_hub/features/settings/presentation/space_leave_page.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('tên cấp quyền tiếng Việt giữ đúng chữ cũ', () {
    const clan = AppSpace.clan;
    const family = AppSpace.family;
    expect(SpaceAccessLevel.admin.labelFor(clan, vi), 'Quản trị');
    expect(SpaceAccessLevel.manager.labelFor(clan, vi), 'Phụ trách chi');
    expect(SpaceAccessLevel.member.labelFor(clan, vi), 'Thành viên họ');
    expect(SpaceAccessLevel.viewer.labelFor(clan, vi), 'Chỉ xem');
    expect(SpaceAccessLevel.admin.labelFor(family, vi), 'Quản trị');
    expect(SpaceAccessLevel.manager.labelFor(family, vi), 'Đồng quản trị');
    expect(SpaceAccessLevel.member.labelFor(family, vi), 'Thành viên');
    expect(SpaceAccessLevel.viewer.labelFor(family, vi), 'Cần chăm sóc / Chỉ xem');

    expect(SpaceAccessLevel.manager.shortLabelFor(clan, vi), 'Biên tập');
    expect(SpaceAccessLevel.member.shortLabelFor(clan, vi), 'Thành viên');
    expect(SpaceAccessLevel.viewer.shortLabelFor(family, vi), 'Chăm sóc');

    expect(SpaceAccessLevel.member.descriptionFor(family, vi),
        'Xem lịch, nhận việc, viết ghi chú');
    expect(SpaceAccessLevel.viewer.descriptionFor(family, vi),
        'Xem lịch và nhắc thuốc');

    // Không truyền ngôn ngữ thì dùng tiếng Việt như trước.
    expect(SpaceAccessLevel.manager.labelFor(clan), 'Phụ trách chi');
    expect(SpaceAccessLevel.manager.labelFor(family, en), 'Co-admin');
  });

  test('chữ trạng thái đồng bộ', () {
    expect(syncStatusText(SyncStatus.offline, null, vi),
        'Chưa có mạng, sẽ gửi khi có mạng');
    expect(syncStatusText(SyncStatus.off, null, vi), 'Chưa lưu lên mạng');
    expect(syncStatusText(SyncStatus.synced, null, vi), 'Đã cập nhật');
    final at = DateTime(2026, 12, 11, 7, 5);
    expect(syncStatusText(SyncStatus.synced, at, vi), 'Đã cập nhật lúc 07:05');
  });

  test('câu báo khi vào dòng họ bằng mã', () {
    expect(clanJoinResultMessage(JoinResult.joined, vi), 'Đã vào dòng họ.');
    expect(clanJoinResultMessage(JoinResult.expired, vi),
        'Mã đã hết hạn. Xin người mời mã mới.');
    expect(clanJoinResultMessage(JoinResult.notFound),
        'Không có mã này. Kiểm tra lại.');
    expect(clanJoinResultMessage(JoinResult.joined, en), 'You joined the clan.');
  });

  test('hạn dùng mã mời và chữ rời nhà', () {
    expect(inviteExpiryText(DateTime(2026, 3, 4), vi), 'Hạn dùng đến 04/03/2026');
    expect(inviteExpiryText(DateTime(2026, 3, 4), en), 'Valid until 04/03/2026');
    expect(SpaceLeaveLink.labelFor(AppSpace.family, vi), 'Rời hoặc xoá nhà');
    expect(SpaceLeaveLink.labelFor(AppSpace.clan, vi), 'Rời hoặc xoá dòng họ');
  });
  test('tên không gian, bên họ và phạm vi nhắc giỗ', () {
    expect(AppSpace.family.shortLabel, 'Gia đình');
    expect(AppSpace.clan.labelIn(vi), 'Dòng họ');
    expect(AppSpace.personal.labelIn(en), 'Personal');

    expect(clanSideKeys, ['noi', 'ngoai', 'thongGia', 'khac']);
    expect(clanSideLabel('noi', vi), 'Bên Nội');
    expect(clanSideLabel('thongGia', vi), 'Nhà thông gia');
    expect(clanSideLabel('khac'), 'Khác');
    expect(clanSideLabel(null, vi), '');

    expect(anniversaryScopes, [1, 2, 3]);
    expect(anniversaryScopeLabel(1, vi), 'Nhánh trực hệ và Giỗ Tổ');
    expect(anniversaryScopeLabel(3, vi), 'Cả dòng họ');
  });

  test('số ngày, giờ, phút ở hai ngôn ngữ', () {
    expect(vi.commonDaysCount(3), '3 ngày');
    expect(en.commonDaysCount(1), '1 day');
    expect(en.commonDaysCount(7), '7 days');
    expect(vi.commonHoursCount(24), '24 giờ');
    expect(vi.commonMinutesCount(5), '5 phút');
    expect(en.commonMinutesCount(1), '1 minute');
    expect(vi.settingsEveryNDays(7), 'Mỗi 7 ngày');
    expect(vi.settingsDaysBeforeCount(1), 'Trước 1 ngày');
    expect(vi.settingsDayOfMonth('01'), 'Ngày 01');
    expect(vi.settingsMillionVnd('1.5'), '1.5 triệu đ');
  });
}
