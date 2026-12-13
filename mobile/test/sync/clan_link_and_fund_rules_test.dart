import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/space_membership_client.dart';
import 'package:family_hub/core/l10n/app_locale.dart';
import 'package:family_hub/core/sync/clan_permissions.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:flutter_test/flutter_test.dart';

// Gói 3: mã hồ sơ thành viên họ chỉ đổi qua hàm máy chủ, và thành viên
// thường chỉ báo được khoản đóng góp của chính mình.
void main() {
  group('clanCanWriteItem: thành viên báo khoản đóng góp (L2)', () {
    const member = ClanRole(
      uid: 'u_m',
      level: 'member',
      duties: {},
      branchKey: '',
      personId: 'p_m',
    );
    const treasurer = ClanRole(
      uid: 'u_t',
      level: 'member',
      duties: {'treasurer'},
      branchKey: '',
      personId: 'p_t',
    );
    Map<String, dynamic> entry([Map<String, dynamic> patch = const {}]) => {
          'id': 'fe1',
          'campaignId': 'camp',
          'kind': 'in',
          'personName': 'Tên',
          'personId': 'p_m',
          'amount': 200000,
          'confirmed': false,
          'confirmedBy': '',
          'voidOf': null,
          ...patch,
        };

    test('khoản của chính mình thì được', () {
      expect(clanCanWriteItem(member, 'fundEntries', null, entry()), isTrue);
    });

    test('ghi hộ người khác, số tiền sai, kèm huỷ hoặc xác nhận thì bị chặn', () {
      for (final patch in <Map<String, dynamic>>[
        {'personId': 'p_other'},
        {'personId': null},
        {'amount': 0},
        {'amount': -1000},
        {'amount': 1000.5},
        {'voidOf': 'fe0'},
        {'confirmedBy': 'Thủ quỹ'},
        {'confirmed': true},
      ]) {
        expect(
          clanCanWriteItem(member, 'fundEntries', null, entry(patch)),
          isFalse,
          reason: '$patch',
        );
      }
    });

    test('thủ quỹ vẫn ghi hộ người khác', () {
      expect(
        clanCanWriteItem(
          treasurer,
          'fundEntries',
          null,
          entry({'personId': 'p_other', 'confirmed': true}),
        ),
        isTrue,
      );
    });
  });

  group('setClanMemberPersonId (N3)', () {
    late MemoryRemoteStore remote;
    late MemorySpaceMembershipClient client;
    const admin = AuthUser(uid: 'u_admin');

    setUp(() async {
      remote = MemoryRemoteStore.client(MemoryBackend(), 'seed');
      client = MemorySpaceMembershipClient(remote: remote, deviceId: 'callable');
      await remote.apply([
        UpsertOp('clans/C1/members', 'u_admin',
            {'level': 'admin', 'personId': 'p_admin'}),
        UpsertOp('clans/C1/members', 'u_b',
            {'level': 'member', 'personId': 'p_b_stray'}),
        UpsertOp('clans/C1/members', 'u_c',
            {'level': 'member', 'personId': 'p_c'}),
        UpsertOp('clans/C1/clanPersons', 'p_real', {'id': 'p_real'}),
        UpsertOp('clans/C1/clanPersons', 'p_c', {'id': 'p_c'}),
      ], deviceId: 'seed');
    });

    Future<String> codeOf(Future<void> call) async {
      try {
        await call;
      } on MembershipCallFailureException catch (e) {
        return e.code;
      }
      return 'ok';
    }

    Future<Object?> personOf(String uid) async =>
        (await remote.getDoc('clans/C1/members', uid))?['personId'];

    test('quản trị gắn được người có thật trên cây', () async {
      await client.setClanMemberPersonId(
        user: admin,
        clanId: 'C1',
        uid: 'u_b',
        personId: 'p_real',
      );
      expect(await personOf('u_b'), 'p_real');
    });

    test('không phải quản trị thì bị chặn', () async {
      expect(
        await codeOf(client.setClanMemberPersonId(
          user: const AuthUser(uid: 'u_c'),
          clanId: 'C1',
          uid: 'u_c',
          personId: 'p_real',
        )),
        'permission-denied',
      );
      expect(await personOf('u_c'), 'p_c');
    });

    test('người chưa có trên cây hoặc đã có tài khoản khác thì bị chặn', () async {
      expect(
        await codeOf(client.setClanMemberPersonId(
          user: admin,
          clanId: 'C1',
          uid: 'u_b',
          personId: 'p_nobody',
        )),
        'failed-precondition',
      );
      for (final uid in ['u_b', 'u_admin']) {
        try {
          await client.setClanMemberPersonId(
            user: admin,
            clanId: 'C1',
            uid: uid,
            personId: 'p_c',
          );
          fail('phải bị chặn');
        } on MembershipCallFailureException catch (e) {
          expect(e.code, 'failed-precondition');
          expect(e.messageVi, appL10n.clanLinkPersonTaken);
        }
      }
      expect(await personOf('u_b'), 'p_b_stray');
      expect(await personOf('u_admin'), 'p_admin');
    });

    test('tài khoản đã rời họ hoặc mã sai thì bị chặn', () async {
      expect(
        await codeOf(client.setClanMemberPersonId(
          user: admin,
          clanId: 'C1',
          uid: 'u_gone',
          personId: 'p_real',
        )),
        'failed-precondition',
      );
      expect(
        await codeOf(client.setClanMemberPersonId(
          user: admin,
          clanId: 'C1',
          uid: 'u_b',
          personId: 'a/b',
        )),
        'invalid-argument',
      );
    });

    test('bản gọi máy chủ gửi đúng tên hàm và dữ liệu', () async {
      final calls = <(String, Map<String, dynamic>)>[];
      final cloud = CloudFunctionsMembershipClient(
        caller: (name, payload) async {
          calls.add((name, payload));
          return {'status': 'linked'};
        },
      );
      await cloud.setClanMemberPersonId(
        user: admin,
        clanId: 'C1',
        uid: 'u_b',
        personId: 'p_real',
      );
      expect(calls.single.$1, 'setClanMemberPersonId');
      expect(calls.single.$2, {'clanId': 'C1', 'uid': 'u_b', 'personId': 'p_real', 'lang': 'vi'});
    });
  });
}
