part of '../app_state.dart';

/// Mã PIN của app và tự khoá sau một lúc không dùng.
extension FamilyHubAppLock on FamilyHubState {
  bool get isSecuritySessionUnlocked {
    if (_appSettings.autoLockMinutes <= 0) return false;
    final until = _securityUnlockedUntil;
    if (until == null) return false;
    return hubNow().isBefore(until);
  }

  bool get needsInitialPinSetup =>
      !_appSettings.vaultPinInitialized || _appSettings.vaultPin.isEmpty;

  /// Thời gian còn phải chờ trước khi được nhập PIN ứng dụng lại.
  Duration get appPinLockRemaining =>
      PinGuard.remaining(_appSettings.pinLockedUntil, hubNow());

  /// Kiểm tra PIN ứng dụng. Khi đang khoá do nhập sai nhiều lần thì luôn trả
  /// `false` và không tính thêm lần sai. Sai thì tăng bộ đếm (lưu trên máy
  /// này, giữ qua lần mở lại app); đúng thì xoá bộ đếm và băm lại PIN kiểu cũ.
  bool verifyAppPin(String input) {
    if (appPinLockRemaining > Duration.zero) return false;
    final stored = _appSettings.vaultPin;
    if (cryptoService.verifyPin(input, stored)) {
      final rehash = cryptoService.pinNeedsRehash(stored);
      if (rehash ||
          _appSettings.pinFailedCount != 0 ||
          _appSettings.pinLockedUntil.isNotEmpty) {
        _appSettings = _appSettings.copyWith(
          vaultPin: rehash ? cryptoService.hashPin(input) : stored,
          pinFailedCount: 0,
          pinLockedUntil: '',
        );
        _commit();
      }
      return true;
    }
    if (input.trim().isEmpty || stored.isEmpty) return false;
    final failed = _appSettings.pinFailedCount + 1;
    _appSettings = _appSettings.copyWith(
      pinFailedCount: failed,
      pinLockedUntil: PinGuard.lockedUntilAfterFailure(failed, hubNow()),
    );
    _commit();
    unawaited(flushPersistence());
    return false;
  }

  bool updateAppPin(String newRawPin) {
    final clean = newRawPin.trim();
    if (!RegExp(r'^\d{4,6}$').hasMatch(clean)) return false;
    final hashed = cryptoService.hashPin(clean);
    _appSettings = _appSettings.copyWith(
      vaultPin: hashed,
      vaultPinInitialized: true,
      pinFailedCount: 0,
      pinLockedUntil: '',
    );
    _commit();
    unawaited(flushPersistence());
    return true;
  }

  void setBackendUrl(String url) {
    _backendUrl = url.trim();
    _commit();
  }
}
