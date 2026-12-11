import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/admin/admin_app.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('tên gói giữ đúng chữ cũ và có bản tiếng Anh', () {
    expect(planKeys, ['free', 'plus']);
    expect(planLabel('free', vi), 'Miễn phí');
    expect(planLabel('plus', vi), 'Mở rộng');
    expect(planLabel('plus', en), 'Plus');
    expect(planLabel('gold', vi), 'gold');
  });

  test('ngày giờ trống thì báo chưa có', () {
    expect(formatAdminTime('', vi), 'Chưa có');
    expect(formatAdminTime('', en), 'None yet');
    expect(formatAdminTime('2026-12-08T10:05:00'), '08/12/2026 10:05');
  });

  test('bộ lọc tìm giữ thứ tự và chữ cũ', () {
    expect(searchTypeKeys,
        ['all', 'users', 'families', 'clans', 'disabled', 'noAdmin']);
    expect([for (final k in searchTypeKeys) searchTypeLabel(k, vi)], [
      'Tất cả',
      'Người',
      'Nhà',
      'Dòng họ',
      'Đang khoá',
      'Chưa có quản trị',
    ]);
    expect(searchTypeLabel('users', en), 'People');
  });

  test('tên chỗ trên vệt đường dẫn', () {
    expect(const OverviewPlace().labelIn(vi), 'Tổng quan');
    expect(const SearchPlace('').labelIn(vi), 'Tìm');
    expect(const SearchPlace('an').labelIn(vi), 'Tìm "an"');
    expect(const SearchPlace('', 'clans').labelIn(vi), 'Dòng họ');
    expect(const UserPlace('u1', '').labelIn(vi), 'Tài khoản');
    expect(const SpacePlace('families', 'f1', '').labelIn(vi), 'Nhà');
    expect(const SpacePlace('clans', 'c1', 'Họ Lê').labelIn(en), 'Họ Lê');
    expect(const LimitsPlace().labelIn(en), 'Free limits');
  });

  test('mỗi mục thanh bên có tên, nhóm theo thứ tự cũ', () {
    expect([for (final s in adminSections) s.root.labelIn(vi)], [
      'Tổng quan',
      'Tìm',
      'Đăng nhập',
      'Giới hạn miễn phí',
      'Phiên bản app',
      'Dữ liệu tìm kiếm',
      'Nhật ký',
    ]);
    expect(adminSectionGroupLabel(AdminSectionGroup.config, vi), 'Cấu hình');
    expect(adminSectionGroupLabel(AdminSectionGroup.system, vi), 'Hệ thống');
  });

  test('tên giới hạn đủ cho mọi khoá, nhà và họ dùng chung', () {
    expect(limitKeys['free'], limitKeys['plus']);
    for (final group in limitKeys.values) {
      for (final key in group) {
        expect(limitLabel(key, vi), isNot(key));
        expect(limitLabel(key, en), isNot(key));
      }
    }
    expect(limitLabel('vaultDocs', vi), 'Giấy tờ Két');
  });

  test('tên thao tác trong nhật ký', () {
    expect(AuditPage.actionText('disableUser', vi), 'Khoá tài khoản');
    expect(AuditPage.actionText('setSpacePlan', vi), 'Đổi gói nhà/họ');
    expect(AuditPage.actionText('setSpacePlan', en), 'Change family/clan plan');
    expect(AuditPage.actionText('somethingNew', vi), 'somethingNew');
  });

  test('câu báo ô số theo ngôn ngữ', () {
    expect(limitInputError('x', vi), 'Nhập số nguyên');
    expect(limitInputError('-2', en), 'The smallest is -1 (no limit)');
    expect(minBuildInputError('-1', vi), 'Nhỏ nhất là 0 (không buộc)');
    expect(minBuildInputError('3000000000', en), 'The number is too big');
  });
}
