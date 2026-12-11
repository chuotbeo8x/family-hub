import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/security/pin_guard.dart';
import 'package:family_hub/core/security/vault_crypto_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/sync/sync_routes.dart';
import 'package:family_hub/core/utils/hub_clock.dart';

void main() {
  group('PinGuard', () {
    test('sai dưới 5 lần không khoá, lần 5 khoá 30 giây, sau đó gấp đôi tới 15 phút', () {
      expect(PinGuard.lockFor(0), Duration.zero);
      expect(PinGuard.lockFor(4), Duration.zero);
      expect(PinGuard.lockFor(5), const Duration(seconds: 30));
      expect(PinGuard.lockFor(6), const Duration(seconds: 60));
      expect(PinGuard.lockFor(7), const Duration(seconds: 120));
      expect(PinGuard.lockFor(9), const Duration(seconds: 480));
      expect(PinGuard.lockFor(10), const Duration(minutes: 15));
      expect(PinGuard.lockFor(99), const Duration(minutes: 15));
    });

    test('thời gian còn chờ: rỗng, đã qua, còn lại, đồng hồ bị chỉnh lùi', () {
      final now = DateTime.utc(2026, 12, 11, 8);
      expect(PinGuard.remaining('', now), Duration.zero);
      expect(PinGuard.remaining('không phải ngày', now), Duration.zero);
      expect(
        PinGuard.remaining(now.subtract(const Duration(seconds: 1)).toIso8601String(), now),
        Duration.zero,
      );
      expect(
        PinGuard.remaining(now.add(const Duration(seconds: 20)).toIso8601String(), now),
        const Duration(seconds: 20),
      );
      expect(
        PinGuard.remaining(now.add(const Duration(days: 3)).toIso8601String(), now),
        const Duration(minutes: 15),
      );
      expect(PinGuard.lockedUntilAfterFailure(4, now), isEmpty);
      expect(
        DateTime.parse(PinGuard.lockedUntilAfterFailure(5, now)),
        now.add(const Duration(seconds: 30)),
      );
    });
  });

  group('Băm PIN ứng dụng', () {
    final crypto = VaultCryptoService();

    test('PBKDF2 có muối ngẫu nhiên, mỗi lần đặt ra chuỗi khác nhau', () {
      final a = crypto.hashPin('2468');
      final b = crypto.hashPin('2468');
      expect(a, startsWith('pbkdf2:${VaultCryptoService.appPinPbkdf2Iterations}:'));
      expect(a.split(':'), hasLength(4));
      expect(a, isNot(b));
      expect(crypto.verifyPin('2468', a), isTrue);
      expect(crypto.verifyPin(' 2468 ', b), isTrue);
      expect(crypto.verifyPin('2469', a), isFalse);
      expect(crypto.verifyPin('', a), isFalse);
      expect(crypto.verifyPin('2468', 'pbkdf2:abc:xx:yy'), isFalse);
      expect(crypto.pinNeedsRehash(a), isFalse);
    });

    test('vẫn mở được PIN kiểu cũ (sha256 và chữ thô) và đánh dấu cần băm lại', () {
      final legacy =
          'sha256:${sha256.convert(utf8.encode('family-hub-app-pin-v9:1357'))}';
      expect(crypto.verifyPin('1357', legacy), isTrue);
      expect(crypto.verifyPin('1358', legacy), isFalse);
      expect(crypto.verifyPin('1234', '1234'), isTrue);
      expect(crypto.pinNeedsRehash(legacy), isTrue);
      expect(crypto.pinNeedsRehash('1234'), isTrue);
      expect(crypto.pinNeedsRehash(crypto.hashPin('1', iterations: 10)), isTrue);
      expect(crypto.pinNeedsRehash(''), isFalse);
    });
  });

  group('Khoá nhập PIN trong app', () {
    late DateTime now;
    setUp(() {
      now = DateTime.utc(2026, 12, 11, 8);
      hubNowOverride = () => now;
    });
    tearDown(() => hubNowOverride = null);

    test('sai 5 lần thì khoá 30 giây, PIN đúng cũng bị từ chối khi đang khoá', () {
      final state = FamilyHubState.sample();
      state.updateAppPin('2468');
      for (var i = 0; i < 4; i++) {
        expect(state.verifyAppPin('0000'), isFalse);
      }
      expect(state.appPinLockRemaining, Duration.zero);
      expect(state.verifyAppPin('0000'), isFalse);
      expect(state.appSettings.pinFailedCount, 5);
      expect(state.appPinLockRemaining, const Duration(seconds: 30));

      // Đang khoá: PIN đúng vẫn không qua, và không tính thêm lần sai.
      expect(state.verifyAppPin('2468'), isFalse);
      expect(state.verifyAppPin('0000'), isFalse);
      expect(state.appSettings.pinFailedCount, 5);

      now = now.add(const Duration(seconds: 31));
      expect(state.appPinLockRemaining, Duration.zero);
      expect(state.verifyAppPin('2468'), isTrue);
      expect(state.appSettings.pinFailedCount, 0);
      expect(state.appSettings.pinLockedUntil, isEmpty);
    });

    test('mỗi lần sai thêm sau khi hết khoá thì thời gian khoá gấp đôi', () {
      final state = FamilyHubState.sample();
      state.updateAppPin('2468');
      for (var i = 0; i < 5; i++) {
        state.verifyAppPin('0000');
      }
      now = now.add(const Duration(seconds: 31));
      expect(state.verifyAppPin('0000'), isFalse);
      expect(state.appPinLockRemaining, const Duration(seconds: 60));
    });

    test('đặt PIN mới thì xoá khoá', () {
      final state = FamilyHubState.sample();
      state.updateAppPin('2468');
      for (var i = 0; i < 5; i++) {
        state.verifyAppPin('0000');
      }
      expect(state.appPinLockRemaining, greaterThan(Duration.zero));
      state.updateAppPin('1357');
      expect(state.appPinLockRemaining, Duration.zero);
      expect(state.appSettings.pinFailedCount, 0);
      expect(state.verifyAppPin('1357'), isTrue);
    });

    test('ô trống không tính là một lần sai', () {
      final state = FamilyHubState.sample();
      state.updateAppPin('2468');
      expect(state.verifyAppPin('  '), isFalse);
      expect(state.appSettings.pinFailedCount, 0);
    });

    test('PIN kiểu cũ được băm lại bằng PBKDF2 sau lần nhập đúng', () {
      final state = FamilyHubState.sample();
      expect(state.appSettings.vaultPin, '1234');
      expect(state.verifyAppPin('1234'), isTrue);
      expect(state.appSettings.vaultPin, startsWith('pbkdf2:'));
      expect(state.verifyAppPin('1234'), isTrue);
    });
  });

  test('bộ đếm sai và mốc khoá được lưu lại khi mở lại app, và chỉ ở trên máy này', () {
    const settings = AppSettings(
      vaultPin: 'pbkdf2:1:AA==:AA==',
      vaultPinInitialized: true,
      pinFailedCount: 6,
      pinLockedUntil: '2026-12-11T08:01:00.000Z',
    );
    final restored = AppSettings.fromJson(
      jsonDecode(jsonEncode(settings.toJson())) as Map<String, dynamic>,
    );
    expect(restored.pinFailedCount, 6);
    expect(restored.pinLockedUntil, '2026-12-11T08:01:00.000Z');
    expect(AppSettings.fromJson(const {}).pinFailedCount, 0);
    expect(syncRoutes['appSettings']!.defaultScope, SyncScope.localOnly);
  });
}
