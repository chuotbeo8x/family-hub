/// Hàm nhỏ dùng chung cho các dịch vụ nhà, họ và SOS trên máy chủ, để mỗi
/// việc (tạo mã ngẫu nhiên, lấy tên mình, lấy người của mình) chỉ có một
/// cách làm.
library;

import 'dart:math';

import '../auth/auth_service.dart';
import '../state/app_state.dart';

/// Chuỗi [n] ký tự lấy ngẫu nhiên từ [alphabet].
String randomCode(Random random, String alphabet, int n) =>
    String.fromCharCodes([
      for (var i = 0; i < n; i++)
        alphabet.codeUnitAt(random.nextInt(alphabet.length)),
    ]);

/// Tên của mình trong danh sách thành viên: tên tự đặt, tên đầy đủ trong
/// hồ sơ, tên tài khoản, rồi email.
String accountMemberName(
  FamilyHubState state,
  AuthUser user, {
  String? overrideName,
}) {
  final override = overrideName?.trim() ?? '';
  if (override.isNotEmpty) return override;
  final profileName = state.userProfile.fullName.trim();
  if (profileName.isNotEmpty) return profileName;
  final fbName = user.displayName?.trim() ?? '';
  if (fbName.isNotEmpty) return fbName;
  return user.email?.trim() ?? '';
}

/// Người của chủ tài khoản trên máy (không phải người đang xem thử); chưa
/// có thì tạo mã mới theo giờ [now].
String ownPersonIdOrNew(FamilyHubState state, DateTime now) {
  final existing = state.myPersonId;
  if (existing.isNotEmpty) return existing;
  return 'p_self_${now.microsecondsSinceEpoch}';
}
