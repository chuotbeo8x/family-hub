part of '../app_state.dart';

/// Chế độ ẩn tiền và số điện thoại.
extension FamilyHubPrivacy on FamilyHubState {
  // ==================== PRIVACY MODE (HIDE MONEY & PHONE) ====================
  bool get isPrivacyMode => _appSettings.privacyModeEnabled;

  void togglePrivacyMode([bool? value]) {
    final next = value ?? !_appSettings.privacyModeEnabled;
    _appSettings = _appSettings.copyWith(privacyModeEnabled: next);
    _commit();
  }

  String maskMoney(String formatted) => maskMoneyText(formatted, isPrivacyMode);

  /// Số tiền đã định dạng ("21.030.000 đ"), che đi khi bật chế độ ẩn tiền.
  String maskedVnd(num amount) => maskMoney(formatVnd(amount));

  String maskPhone(String phone) => maskPhoneText(phone, isPrivacyMode);
}
