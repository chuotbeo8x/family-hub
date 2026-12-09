import 'package:family_hub/core/cloud/usage_limits.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:flutter_test/flutter_test.dart';

/// Giới hạn miễn phí phía app (DEC-034): chỉ báo khi biết chắc đã chạm,
/// không đọc được thì không chặn (máy chủ quyết).
void main() {
  late MemoryRemoteStore remote;
  late UsageLimitsService limits;
  final now = DateTime.utc(2026, 12, 9);

  Future<void> seed(String col, String id, Map<String, dynamic> data) =>
      remote.apply([UpsertOp(col, id, data)], deviceId: 'server');

  setUp(() {
    remote = MemoryRemoteStore.client(MemoryBackend(), 'app');
    limits = UsageLimitsService(remote: remote, uid: () => 'u1', now: () => now);
  });

  test('số mặc định khớp máy chủ; cấu hình ghi đè, số sai kiểu bỏ qua', () {
    final l = UsageLimits.fromConfig({
      'free': {'familyMembers': 12, 'clanPersons': 'nhiều'},
    });
    expect(l.of('free', 'familyMembers'), 12);
    expect(l.of('free', 'clanPersons'), 300);
    expect(l.of('account', 'familiesCreated'), 2);
    expect(l.of('plus', 'familyMembers'), UsageLimits.unlimited);
  });

  test('tạo nhà, họ: đủ số thì báo; quản trị hệ thống không giới hạn', () async {
    expect(await limits.checkCreateSpace(LimitSpace.family), isNull);
    await seed('userUsage', 'u1', {'familiesCreated': 1, 'clansCreated': 1});
    expect(await limits.checkCreateSpace(LimitSpace.family), isNull);
    final clan = await limits.checkCreateSpace(LimitSpace.clan);
    expect(clan?.title, 'Bạn đã tạo đủ 1 dòng họ');
    expect(clan?.message, contains(limitContactHint));

    await seed('userUsage', 'u1', {'familiesCreated': 2});
    expect((await limits.checkCreateSpace(LimitSpace.family))?.title,
        'Bạn đã tạo đủ 2 gia đình');
    await seed('appConfig', 'limits', {
      'account': {'familiesCreated': 3},
    });
    expect(await limits.checkCreateSpace(LimitSpace.family), isNull);

    await seed('appConfig', 'limits', {});
    await seed('sysAdmins', 'u1', {'note': 'chủ dự án'});
    expect(await limits.checkCreateSpace(LimitSpace.family), isNull);
  });

  test('mời người vào nhà: máy ông bà không tính; nhà có gói không giới hạn',
      () async {
    for (var i = 0; i < 7; i++) {
      await seed('families/F1/members', 'm$i', {'level': 'member'});
    }
    await seed('families/F1/members', 'ba', {'level': 'senior'});
    expect(await limits.checkInvite(LimitSpace.family, 'F1'), isNull);

    await seed('families/F1/members', 'm7', {'level': 'admin'});
    final hit = await limits.checkInvite(LimitSpace.family, 'F1');
    expect(hit?.title, 'Nhà đã đủ 8 người');

    await seed('spacePlans', 'families_F1', {'plan': 'plus', 'untilMs': 0});
    expect(await limits.checkInvite(LimitSpace.family, 'F1'), isNull);

    // Gói đã hết hạn thì về miễn phí.
    await seed('spacePlans', 'families_F1', {
      'plan': 'plus',
      'untilMs': now.millisecondsSinceEpoch - 1,
    });
    expect(await limits.checkInvite(LimitSpace.family, 'F1'), isNotNull);
  });

  test('gia phả của họ: 300 người', () async {
    await seed('spaceUsage', 'clans_C1', {'persons': 299});
    expect(await limits.checkClanPerson('C1'), isNull);
    await seed('spaceUsage', 'clans_C1', {'persons': 300});
    expect((await limits.checkClanPerson('C1'))?.title,
        'Gia phả đã đủ 300 người');
  });

  test('Két: số giấy tờ (nhà có gói thì không giới hạn) và dung lượng',
      () async {
    await seed('userUsage', 'u1', {'vaultDocs': 10});
    expect((await limits.checkVaultDoc())?.title, 'Két đã đủ 10 giấy tờ');
    await seed('spacePlans', 'families_F1', {'plan': 'plus', 'untilMs': 0});
    expect(await limits.checkVaultDoc(familyId: 'F1'), isNull);

    await seed('userUsage', 'u1', {
      'vaultDocs': 1,
      'vaultBytes': 200 * 1024 * 1024,
      'vaultLimitBytes': 200 * 1024 * 1024,
    });
    expect((await limits.checkVaultDoc(familyId: 'F1'))?.title,
        'Két đã dùng hết 200 MB');
  });

  test('ảnh của nhà, họ: theo trần máy chủ tính sẵn; -1 là không giới hạn',
      () async {
    const mb = 1024 * 1024;
    expect(await limits.checkStorage(LimitSpace.family, 'F1'), isNull);
    await seed('spaceUsage', 'families_F1',
        {'storageBytes': 499 * mb, 'storageLimitBytes': 500 * mb});
    expect(await limits.checkStorage(LimitSpace.family, 'F1'), isNull);
    await seed('spaceUsage', 'families_F1',
        {'storageBytes': 500 * mb, 'storageLimitBytes': 500 * mb});
    expect((await limits.checkStorage(LimitSpace.family, 'F1'))?.title,
        'Đã dùng hết 500 MB ảnh của nhà');
    await seed('spaceUsage', 'clans_C1',
        {'storageBytes': 2048 * mb, 'storageLimitBytes': 1024 * mb});
    expect((await limits.checkStorage(LimitSpace.clan, 'C1'))?.title,
        'Đã dùng hết 1 GB ảnh của họ');
    await seed('spaceUsage', 'clans_C1',
        {'storageBytes': 2048 * mb, 'storageLimitBytes': -1});
    expect(await limits.checkStorage(LimitSpace.clan, 'C1'), isNull);
  });

  test('Quỹ họ: biết họ có gói hay chưa; không đọc được thì chưa biết',
      () async {
    expect(await limits.isClanPaid('C1'), isFalse);
    await seed('spacePlans', 'clans_C1', {'plan': 'plus', 'untilMs': 0});
    expect(await limits.isClanPaid('C1'), isTrue);
    remote.offline = true;
    expect(await limits.isClanPaid('C1'), isNull);
  });

  test('mất mạng hoặc không đọc được: không chặn', () async {
    await seed('userUsage', 'u1', {'familiesCreated': 9, 'vaultDocs': 99});
    await seed('spaceUsage', 'clans_C1', {'persons': 999});
    remote.offline = true;
    expect(await limits.checkCreateSpace(LimitSpace.family), isNull);
    expect(await limits.checkVaultDoc(), isNull);
    expect(await limits.checkClanPerson('C1'), isNull);
    expect(await limits.checkInvite(LimitSpace.family, 'F1'), isNull);
  });

  test('chưa đăng nhập: không kiểm theo tài khoản', () async {
    final anon = UsageLimitsService(remote: remote, uid: () => null);
    await seed('userUsage', 'u1', {'familiesCreated': 9});
    expect(await anon.checkCreateSpace(LimitSpace.family), isNull);
    expect(await anon.checkVaultDoc(), isNull);
  });
}
