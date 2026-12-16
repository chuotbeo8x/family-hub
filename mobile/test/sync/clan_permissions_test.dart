import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_clan_service.dart';
import 'package:family_hub/core/cloud/cloud_family_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/clan_permissions.dart';
import 'package:family_hub/core/sync/cloud_member_info.dart';
import 'package:family_hub/core/sync/genealogy_projection.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/sync/sync_space.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:family_hub/features/genealogy/presentation/person_account_link.dart';
import 'package:family_hub/features/inbox/presentation/inbox_hub_screen.dart';
import 'package:family_hub/features/onboarding/presentation/account_identity_sheets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Clock {
  DateTime now = DateTime.utc(2026, 12, 5, 8);
  DateTime call() => now;
}

class _Device {
  _Device(
    this.id,
    this.backend,
    this.clock, {
    String? uid,
    FakeAuthService? auth,
  })  : user = AuthUser(uid: uid ?? 'uid_$id', displayName: 'Người $id'),
        auth = auth ?? FakeAuthService();

  final String id;
  final MemoryBackend backend;
  final _Clock clock;
  final AuthUser user;
  final FakeAuthService auth;
  final store = MemoryKeyValueStore();
  late FamilyHubState state;
  late MemoryRemoteStore remote;
  late SyncEngine familySync;
  late SyncEngine clanSync;
  late CloudFamilyService familyCloud;
  late CloudClanService clanCloud;

  void createFresh({
    String? fullName,
    String phone = '',
    String birthDate = '',
    String province = '',
  }) {
    state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(
      fullName: fullName ?? 'Người $id',
      phone: phone,
      birthDate: birthDate,
      province: province,
      familyName: 'Nhà $id',
    );
    _wire();
  }

  Future<void> reopen() async {
    state = FamilyHubState(storage: store);
    await state.loadFromStorage(enableFirstRunOnboarding: true);
    _wire();
  }

  void _wire() {
    remote = MemoryRemoteStore.client(backend, id);
    familySync = SyncEngine(
      state: state,
      remote: remote,
      local: store,
      deviceId: id,
    );
    clanSync = SyncEngine(
      state: state,
      remote: remote,
      local: store,
      deviceId: id,
      space: SyncSpaceConfig.clan(
        state,
        clanSide: () => state.spaceSettings(AppSpace.clan).clanSide,
      ),
    );
    familyCloud = CloudFamilyService(
      remote: remote,
      state: state,
      sync: familySync,
      now: clock.call,
    );
    clanCloud = CloudClanService(
      remote: remote,
      state: state,
      clanSync: clanSync,
      now: clock.call,
    );
  }

  CloudServices get services => CloudServices(
        auth: auth,
        family: familyCloud,
        sync: familySync,
        clan: clanCloud,
        clanSync: clanSync,
      );

  Future<void> dispose() async {
    await clanSync.stop();
    await familySync.stop();
    state.dispose();
  }
}

Future<void> _settle() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Future<void> _pumpSettle(WidgetTester t) async {
  for (var i = 0; i < 30; i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 50));
  }
  await t.pumpAndSettle();
}

Future<T> _awaitFuture<T>(WidgetTester t, Future<T> future) async {
  var done = false;
  late T value;
  Object? error;
  future.then((v) {
    value = v;
    done = true;
  }, onError: (Object e) {
    error = e;
    done = true;
  });
  for (var i = 0; i < 60 && !done; i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 50));
  }
  if (!done) fail('Chờ quá lâu');
  if (error != null) throw error!;
  return value;
}

void main() {
  const adminRole = ClanRole(
    uid: 'uid_admin',
    level: 'admin',
    duties: {},
    branchKey: 'chi 1',
    personId: 'p_admin',
  );
  const managerChi2 = ClanRole(
    uid: 'uid_mgr2',
    level: 'manager',
    duties: {},
    branchKey: 'chi 2',
    personId: 'p_mgr2',
  );
  const secretaryRole = ClanRole(
    uid: 'uid_sec',
    level: 'member',
    duties: {'secretary'},
    branchKey: 'chi 1',
    personId: 'p_sec',
  );
  const treasurerRole = ClanRole(
    uid: 'uid_tres',
    level: 'member',
    duties: {'treasurer'},
    branchKey: 'chi 1',
    personId: 'p_tres',
  );
  const scholarshipRole = ClanRole(
    uid: 'uid_sch',
    level: 'member',
    duties: {'scholarship'},
    branchKey: 'chi 1',
    personId: 'p_sch',
  );
  const ritesRole = ClanRole(
    uid: 'uid_rites',
    level: 'member',
    duties: {'rites'},
    branchKey: 'chi 1',
    personId: 'p_rites',
  );
  const memberRole = ClanRole(
    uid: 'uid_mem',
    level: 'member',
    duties: {},
    branchKey: 'chi 2',
    personId: 'p_mem',
  );
  const viewerRole = ClanRole(
    uid: 'uid_view',
    level: 'viewer',
    duties: {},
    branchKey: 'chi 2',
    personId: 'p_view',
  );

  group('clanLevelCanWrite & clanCanWriteItem', () {
    test('biên tập chi chỉ sửa người chi mình', () {
      final pChi2Before = {
        'id': 'p_x',
        'name': 'Nguyễn X',
        'branch': 'Chi 2 (Thứ)',
        'branchKey': 'chi 2',
        'parentId': 'p_root',
      };
      final pChi2After = {
        ...pChi2Before,
        'name': 'Nguyễn X Mới',
      };
      final pChi3Before = {
        'id': 'p_y',
        'name': 'Nguyễn Y',
        'branch': 'Chi 3',
        'branchKey': 'chi 3',
      };
      final pChi3After = {
        ...pChi3Before,
        'name': 'Nguyễn Y Mới',
      };
      final moveChi3ToChi2 = {
        ...pChi3Before,
        'branch': 'Chi 2',
        'branchKey': 'chi 2',
      };
      final moveChi2ToChi3 = {
        ...pChi2Before,
        'branch': 'Chi 3',
        'branchKey': 'chi 3',
      };

      expect(clanLevelCanWrite(managerChi2, 'clanPersons'), isTrue);
      expect(
        clanCanWriteItem(managerChi2, 'clanPersons', pChi2Before, pChi2After),
        isTrue,
      );
      expect(
        clanCanWriteItem(managerChi2, 'clanPersons', null, pChi2Before),
        isTrue,
      );
      expect(
        clanCanWriteItem(managerChi2, 'clanPersons', pChi2Before, null),
        isTrue,
      );
      expect(
        clanCanWriteItem(managerChi2, 'clanPersons', pChi3Before, pChi3After),
        isFalse,
      );
      expect(
        clanCanWriteItem(
            managerChi2, 'clanPersons', pChi3Before, moveChi3ToChi2),
        isFalse,
      );
      expect(
        clanCanWriteItem(
            managerChi2, 'clanPersons', pChi2Before, moveChi2ToChi3),
        isFalse,
      );

      // Thư ký sửa được mọi chi.
      expect(
        clanCanWriteItem(secretaryRole, 'clanPersons', pChi3Before, pChi3After),
        isTrue,
      );
      expect(
        clanCanWriteItem(
            secretaryRole, 'clanPersons', pChi3Before, moveChi3ToChi2),
        isTrue,
      );
    });

    test('biên tập chi trên clanEdges, treeChanges, claimRequests', () {
      String branchOf(String pid) => switch (pid) {
            'p_c2_a' || 'p_c2_b' => 'chi 2',
            'p_c3_a' || 'p_c3_b' => 'chi 3',
            _ => '',
          };

      final edgeChi2 = {'id': 'PC_p_c2_a_p_c2_b', 'from': 'p_c2_a', 'to': 'p_c2_b', 'type': 'PARENT_CHILD'};
      final edgeChi3 = {'id': 'PC_p_c3_a_p_c3_b', 'from': 'p_c3_a', 'to': 'p_c3_b', 'type': 'PARENT_CHILD'};
      final edgeMoveToChi3 = {'id': 'PC_p_c2_a_p_c2_b', 'from': 'p_c3_a', 'to': 'p_c2_b', 'type': 'PARENT_CHILD'};

      expect(
        clanCanWriteItem(managerChi2, 'clanEdges', null, edgeChi2,
            branchOfPerson: branchOf),
        isTrue,
      );
      expect(
        clanCanWriteItem(managerChi2, 'clanEdges', edgeChi2, edgeChi2,
            branchOfPerson: branchOf),
        isTrue,
      );
      expect(
        clanCanWriteItem(managerChi2, 'clanEdges', null, edgeChi3,
            branchOfPerson: branchOf),
        isFalse,
      );
      expect(
        clanCanWriteItem(managerChi2, 'clanEdges', edgeChi2, edgeMoveToChi3,
            branchOfPerson: branchOf),
        isFalse,
      );
      expect(
        clanCanWriteItem(secretaryRole, 'clanEdges', null, edgeChi3,
            branchOfPerson: branchOf),
        isTrue,
      );
      expect(
        clanCanWriteItem(memberRole, 'clanEdges', null, edgeChi2,
            branchOfPerson: branchOf),
        isFalse,
      );

      // treeChanges
      final tcChi2Pending = {
        'id': 'tcr_1',
        'personId': 'p_c2_a',
        'requesterId': 'p_mem',
        'kind': 'structure',
        'note': 'Sửa cha/mẹ',
        'status': 'pending',
      };
      final tcChi2Approved = {...tcChi2Pending, 'status': 'approved'};
      final tcChi2Rejected = {...tcChi2Pending, 'status': 'rejected'};
      final tcChi3Pending = {
        'id': 'tcr_2',
        'personId': 'p_c3_a',
        'requesterId': 'p_mem',
        'kind': 'remove',
        'note': 'Trùng',
        'status': 'pending',
      };
      final tcChi3Approved = {...tcChi3Pending, 'status': 'approved'};
      final tcChi3Rejected = {...tcChi3Pending, 'status': 'rejected'};

      expect(
        clanCanWriteItem(memberRole, 'treeChanges', null, tcChi2Pending,
            branchOfPerson: branchOf),
        isTrue,
      );
      expect(
        clanCanWriteItem(
          memberRole,
          'treeChanges',
          null,
          {...tcChi2Pending, 'requesterId': 'p_other'},
          branchOfPerson: branchOf,
        ),
        isFalse,
      );
      expect(
        clanCanWriteItem(memberRole, 'treeChanges', null, tcChi2Approved,
            branchOfPerson: branchOf),
        isFalse,
      );
      expect(
        clanCanWriteItem(memberRole, 'treeChanges', tcChi2Pending, tcChi2Approved,
            branchOfPerson: branchOf),
        isFalse,
      );
      expect(
        clanCanWriteItem(viewerRole, 'treeChanges', null, {
          ...tcChi2Pending,
          'requesterId': 'p_view',
        }),
        isFalse,
      );
      expect(
        clanCanWriteItem(
            managerChi2, 'treeChanges', tcChi2Pending, tcChi2Approved,
            branchOfPerson: branchOf),
        isTrue,
      );
      expect(
        clanCanWriteItem(
            managerChi2, 'treeChanges', tcChi2Pending, tcChi2Rejected,
            branchOfPerson: branchOf),
        isTrue,
      );
      expect(
        clanCanWriteItem(
            managerChi2, 'treeChanges', tcChi3Pending, tcChi3Approved,
            branchOfPerson: branchOf),
        isFalse,
      );
      expect(
        clanCanWriteItem(
            secretaryRole, 'treeChanges', tcChi3Pending, tcChi3Approved,
            branchOfPerson: branchOf),
        isTrue,
      );
      expect(
        clanCanWriteItem(
            secretaryRole, 'treeChanges', tcChi3Pending, tcChi3Rejected,
            branchOfPerson: branchOf),
        isTrue,
      );
      // manager/secretary chỉ được đổi status từ pending -> approved/rejected, không sửa trường khác hay bản đã xử lý.
      for (final role in [managerChi2, secretaryRole]) {
        final pending = role == managerChi2 ? tcChi2Pending : tcChi3Pending;
        final approved = role == managerChi2 ? tcChi2Approved : tcChi3Approved;
        final rejected = role == managerChi2 ? tcChi2Rejected : tcChi3Rejected;
        expect(
          clanCanWriteItem(role, 'treeChanges', pending, {
            ...approved,
            'kind': 'other',
          }, branchOfPerson: branchOf),
          isFalse,
        );
        expect(
          clanCanWriteItem(role, 'treeChanges', pending, {
            ...approved,
            'requesterId': 'p_spoof',
          }, branchOfPerson: branchOf),
          isFalse,
        );
        expect(
          clanCanWriteItem(role, 'treeChanges', pending, {
            ...approved,
            'note': 'Ghi chú giả',
          }, branchOfPerson: branchOf),
          isFalse,
        );
        expect(
          clanCanWriteItem(role, 'treeChanges', approved, rejected,
              branchOfPerson: branchOf),
          isFalse,
        );
        expect(
          clanCanWriteItem(role, 'treeChanges', approved, approved,
              branchOfPerson: branchOf),
          isFalse,
        );
      }
      // admin vẫn sửa được mọi trường của treeChanges.
      expect(
        clanCanWriteItem(adminRole, 'treeChanges', tcChi3Pending, {
          ...tcChi3Approved,
          'note': 'Admin chỉnh lại',
        }),
        isTrue,
      );

      // claimRequests
      final claimChi2Pending = {
        'id': 'claim_1',
        'spaceType': 'clan',
        'targetPersonId': 'p_c2_a',
        'requesterAccountId': 'uid_mem',
        'matchReason': 'Khớp SĐT',
        'status': 'pending',
      };
      final claimChi2Approved = {...claimChi2Pending, 'status': 'approved'};
      final claimChi2Rejected = {...claimChi2Pending, 'status': 'rejected'};
      final claimChi3Pending = {
        'id': 'claim_2',
        'spaceType': 'clan',
        'targetPersonId': 'p_c3_a',
        'requesterAccountId': 'uid_mem',
        'matchReason': 'Khớp SĐT',
        'status': 'pending',
      };
      final claimChi3Approved = {...claimChi3Pending, 'status': 'approved'};
      final claimChi3Rejected = {...claimChi3Pending, 'status': 'rejected'};

      expect(
        clanCanWriteItem(memberRole, 'claimRequests', null, claimChi2Pending,
            branchOfPerson: branchOf),
        isTrue,
      );
      expect(
        clanCanWriteItem(
          memberRole,
          'claimRequests',
          null,
          {...claimChi2Pending, 'requesterAccountId': 'uid_fake'},
          branchOfPerson: branchOf,
        ),
        isFalse,
      );
      expect(
        clanCanWriteItem(memberRole, 'claimRequests', null, claimChi2Approved,
            branchOfPerson: branchOf),
        isFalse,
      );
      expect(
        clanCanWriteItem(viewerRole, 'claimRequests', null, {
          ...claimChi2Pending,
          'requesterAccountId': 'uid_view',
        }),
        isFalse,
      );
      // Chỉ admin mới được duyệt/từ chối claimRequests (manager & secretary bị chặn).
      expect(
        clanCanWriteItem(
            managerChi2, 'claimRequests', claimChi2Pending, claimChi2Approved,
            branchOfPerson: branchOf),
        isFalse,
      );
      expect(
        clanCanWriteItem(
            managerChi2, 'claimRequests', claimChi2Pending, claimChi2Rejected,
            branchOfPerson: branchOf),
        isFalse,
      );
      expect(
        clanCanWriteItem(
            managerChi2, 'claimRequests', claimChi3Pending, claimChi3Approved,
            branchOfPerson: branchOf),
        isFalse,
      );
      expect(
        clanCanWriteItem(
            secretaryRole, 'claimRequests', claimChi3Pending, claimChi3Approved,
            branchOfPerson: branchOf),
        isFalse,
      );
      expect(
        clanCanWriteItem(
            secretaryRole, 'claimRequests', claimChi3Pending, claimChi3Rejected,
            branchOfPerson: branchOf),
        isFalse,
      );
      for (final role in [managerChi2, secretaryRole]) {
        final pending =
            role == managerChi2 ? claimChi2Pending : claimChi3Pending;
        final approved =
            role == managerChi2 ? claimChi2Approved : claimChi3Approved;
        final rejected =
            role == managerChi2 ? claimChi2Rejected : claimChi3Rejected;
        expect(
          clanCanWriteItem(role, 'claimRequests', pending, {
            ...approved,
            'spaceType': 'family',
          }, branchOfPerson: branchOf),
          isFalse,
        );
        expect(
          clanCanWriteItem(role, 'claimRequests', pending, {
            ...approved,
            'note': 'Thêm note',
          }, branchOfPerson: branchOf),
          isFalse,
        );
        expect(
          clanCanWriteItem(role, 'claimRequests', pending, {
            ...approved,
            'matchReason': 'Lý do giả',
          }, branchOfPerson: branchOf),
          isFalse,
        );
        expect(
          clanCanWriteItem(role, 'claimRequests', approved, rejected,
              branchOfPerson: branchOf),
          isFalse,
        );
        expect(
          clanCanWriteItem(role, 'claimRequests', approved, approved,
              branchOfPerson: branchOf),
          isFalse,
        );
      }
      // admin vẫn sửa được mọi trường của claimRequests.
      expect(
        clanCanWriteItem(adminRole, 'claimRequests', claimChi3Pending, {
          ...claimChi3Approved,
          'matchReason': 'Admin xác minh tay',
        }),
        isTrue,
      );

      // Wave 9: traditionalTitle chỉ admin được đặt/đổi; motherId sửa được con nhỏ chưa mất/chưa claim;
      // clanEdges kiểm tra cả 2 đầu và không cho đổi to khi sửa.
      const pChi2NoTitle = {
        'id': 'p_c2_nt',
        'name': 'Không chức danh',
        'branchKey': 'chi 2',
      };
      const pChi2WithTitle = {
        ...pChi2NoTitle,
        'traditionalTitle': 'Trưởng chi',
      };
      expect(
        clanCanWriteItem(secretaryRole, 'clanPersons', null, pChi2WithTitle),
        isFalse,
      );
      expect(
        clanCanWriteItem(managerChi2, 'clanPersons', null, pChi2WithTitle),
        isFalse,
      );
      expect(
        clanCanWriteItem(adminRole, 'clanPersons', null, pChi2WithTitle),
        isTrue,
      );
      expect(
        clanCanWriteItem(
            secretaryRole, 'clanPersons', pChi2NoTitle, pChi2WithTitle),
        isFalse,
      );
      expect(
        clanCanWriteItem(secretaryRole, 'clanPersons', pChi2WithTitle, {
          ...pChi2WithTitle,
          'name': 'Giữ nguyên chức danh',
        }),
        isTrue,
      );
      expect(
        clanCanWriteItem(managerChi2, 'clanPersons', pChi2NoTitle, {
          ...pChi2NoTitle,
          'traditionalTitle': null,
          'name': 'Rỗng <-> null',
        }),
        isTrue,
      );

      final motherChild = {
        'id': 'p_mkid',
        'name': 'Bé Theo Mẹ',
        'branchKey': 'chi 2',
        'motherId': 'p_mem',
        'isAlive': true,
        'birthYear': 2020,
      };
      expect(
        clanCanWriteItem(memberRole, 'clanPersons', motherChild, {
          ...motherChild,
          'phone': '0911000222',
        }),
        isTrue,
      );
      for (final blockedChild in [
        {...motherChild, 'isAlive': false},
        {...motherChild, 'birthYear': 2000},
        {...motherChild, 'lifecycleStatus': 'claimed'},
        {...motherChild, 'claimedByAccountId': 'uid_child'},
      ]) {
        expect(
          clanCanWriteItem(memberRole, 'clanPersons', blockedChild, {
            ...blockedChild,
            'phone': '0911000222',
          }),
          isFalse,
        );
      }

      final crossBranchEdge = {
        'id': 'PC_p_c2_a_p_c3_a',
        'from': 'p_c2_a',
        'to': 'p_c3_a',
        'type': 'PARENT_CHILD',
      };
      expect(
        clanCanWriteItem(managerChi2, 'clanEdges', null, crossBranchEdge,
            branchOfPerson: branchOf),
        isFalse,
      );
      expect(
        clanCanWriteItem(managerChi2, 'clanEdges', edgeChi2, {
          ...edgeChi2,
          'to': 'p_c2_new',
        }, branchOfPerson: branchOf),
        isFalse,
      );
    });

    test('chính chủ chỉ sửa ô nhỏ, viewer hoàn toàn chỉ đọc', () {
      final selfBefore = {
        'id': 'p_mem',
        'name': 'Nguyễn Thành Viên',
        'branch': 'Chi 2',
        'branchKey': 'chi 2',
        'parentId': 'p_bo',
        'phone': '0901111222',
        'biography': 'Cũ',
      };
      final childBefore = {
        'id': 'p_child',
        'name': 'Bé Con',
        'branch': 'Chi 2',
        'branchKey': 'chi 2',
        'parentId': 'p_mem',
        'phone': '',
      };
      final otherBefore = {
        'id': 'p_other',
        'name': 'Người Khác',
        'branch': 'Chi 2',
        'branchKey': 'chi 2',
        'parentId': 'p_bo',
        'phone': '0909999999',
      };

      expect(
        clanCanWriteItem(memberRole, 'clanPersons', selfBefore, {
          ...selfBefore,
          'phone': '0988777666',
          'biography': 'Tiểu sử mới',
          'portraitPath': '/tmp/me.jpg',
          'shareContactWithClan': true,
        }),
        isTrue,
      );
      expect(
        clanCanWriteItem(memberRole, 'clanPersons', childBefore, {
          ...childBefore,
          'phone': '0911222333',
        }),
        isTrue,
      );
      expect(
        clanCanWriteItem(memberRole, 'clanPersons', selfBefore, {
          ...selfBefore,
          'name': 'Tự Đổi Tên',
        }),
        isFalse,
      );
      expect(
        clanCanWriteItem(memberRole, 'clanPersons', selfBefore, {
          ...selfBefore,
          'parentId': 'p_khac',
        }),
        isFalse,
      );
      expect(
        clanCanWriteItem(memberRole, 'clanPersons', selfBefore, {
          ...selfBefore,
          'traditionalTitle': 'Trưởng họ',
        }),
        isFalse,
      );
      expect(
        clanCanWriteItem(memberRole, 'clanPersons', otherBefore, {
          ...otherBefore,
          'phone': '0900000000',
        }),
        isFalse,
      );
      expect(
        clanCanWriteItem(memberRole, 'clanPersons', null, selfBefore),
        isFalse,
      );
      expect(
        clanCanWriteItem(memberRole, 'clanPersons', selfBefore, null),
        isFalse,
      );

      // Viewer hoàn toàn chỉ đọc trên clanPersons (kể cả chính mình).
      final viewerDoc = {
        'id': 'p_view',
        'name': 'Người Chỉ Xem',
        'phone': '0901234567',
      };
      expect(clanLevelCanWrite(viewerRole, 'clanPersons'), isFalse);
      expect(
        clanCanWriteItem(viewerRole, 'clanPersons', viewerDoc, {
          ...viewerDoc,
          'phone': '0999999999',
        }),
        isFalse,
      );

      // FamilyHubState.canSelfEditTreePerson dùng actorPersonIdFor(clan) và chặn viewer.
      final s = FamilyHubState()
        ..completeOnboardingCreateNew(fullName: 'Xem', familyName: 'Nhà');
      addTearDown(s.dispose);
      s.bindCloudIdentity(
        uid: 'u1',
        personId: 'pF',
        level: SpaceAccessLevel.admin,
        familyId: 'f1',
      );
      s.bindCloudClan(
        uid: 'u1',
        clanId: 'c1',
        personId: 'pC',
        level: SpaceAccessLevel.viewer,
      );
      expect(s.canSelfEditTreePerson('pC'), isFalse);
      expect(s.canSelfEditTreePerson('pF'), isFalse);
    });

    test(
        'thành viên nộp lại hồ sơ khuyến học bị trả lại và quyền các collection khác',
        () {
      final subPending = {
        'id': 'ss_1',
        'roundId': 'sr_1',
        'personId': 'p_kid',
        'studentName': 'Cháu An',
        'schoolYear': '2026-2027',
        'submittedById': 'p_mem',
        'achievement': 'HSG',
        'category': 'hsg_tinh',
        'status': 'pending',
        'reviewNote': '',
        'submittedAtIso': '2026-12-01T00:00:00Z',
      };
      final subRejected = {
        ...subPending,
        'status': 'rejected',
        'reviewNote': 'Thiếu ảnh',
      };
      final subResubmitted = {
        ...subRejected,
        'achievement': 'HSG Nhất tỉnh',
        'photoPath': '/tmp/cert.jpg',
        'status': 'pending',
        'reviewNote': '',
        'submittedAtIso': '2026-12-05T00:00:00Z',
      };

      expect(
        clanCanWriteItem(
            memberRole, 'scholarshipSubmissions', null, subPending),
        isTrue,
      );
      expect(
        clanCanWriteItem(
            memberRole, 'scholarshipSubmissions', subPending, null),
        isTrue,
      );
      expect(
        clanCanWriteItem(
            memberRole, 'scholarshipSubmissions', subRejected, subResubmitted),
        isTrue,
      );
      expect(
        clanCanWriteItem(memberRole, 'scholarshipSubmissions', subRejected, {
          ...subResubmitted,
          'status': 'approved',
        }),
        isFalse,
      );
      expect(
        clanCanWriteItem(memberRole, 'scholarshipSubmissions', subRejected, {
          ...subResubmitted,
          'roundId': 'sr_khac',
        }),
        isFalse,
      );
      expect(
        clanCanWriteItem(
          memberRole,
          'scholarshipSubmissions',
          {...subRejected, 'submittedById': 'p_other'},
          {...subResubmitted, 'submittedById': 'p_other'},
        ),
        isFalse,
      );
      expect(
        clanCanWriteItem(scholarshipRole, 'scholarshipSubmissions', null, {
          ...subPending,
          'submittedById': 'p_other',
        }),
        isTrue,
      );
      expect(
        clanCanWriteItem(scholarshipRole, 'scholarshipSubmissions', subPending, {
          ...subPending,
          'status': 'approved',
        }),
        isTrue,
      );
      expect(
        clanCanWriteItem(
            scholarshipRole, 'scholarshipSubmissions', subPending, null),
        isTrue,
      );
      expect(
        clanCanWriteItem(
            viewerRole, 'scholarshipSubmissions', null, subPending),
        isFalse,
      );

      // Nhiệm vụ ban khuyến học, lễ nghi, quản lý chung, RSVP, spaceSettings, treeEdits
      expect(clanLevelCanWrite(scholarshipRole, 'scholarshipRounds'), isTrue);
      expect(clanLevelCanWrite(scholarshipRole, 'scholarshipAwards'), isTrue);
      expect(clanLevelCanWrite(memberRole, 'scholarshipRounds'), isFalse);
      expect(clanLevelCanWrite(ritesRole, 'heritageArticles'), isTrue);
      expect(clanLevelCanWrite(ritesRole, 'customEvents'), isTrue);
      expect(clanLevelCanWrite(memberRole, 'heritageArticles'), isFalse);

      for (final c in [
        'tasks',
        'plans',
        'sharedNotes',
        'eventInvitations',
        'familyMessages',
        'spaceInvites',
      ]) {
        expect(clanLevelCanWrite(adminRole, c), isTrue, reason: c);
        expect(clanLevelCanWrite(managerChi2, c), isTrue, reason: c);
        expect(clanLevelCanWrite(memberRole, c), isFalse, reason: c);
        expect(clanLevelCanWrite(viewerRole, c), isFalse, reason: c);
      }

      expect(
        clanCanWriteItem(
            memberRole, 'eventRsvps', null, {'id': 'r1', 'personId': 'p_mem'}),
        isTrue,
      );
      expect(
        clanCanWriteItem(memberRole, 'eventRsvps', null,
            {'id': 'r2', 'personId': 'p_other'}),
        isFalse,
      );
      expect(clanLevelCanWrite(viewerRole, 'eventRsvps'), isFalse);

      expect(clanLevelCanWrite(adminRole, 'spaceSettings'), isTrue);
      expect(clanLevelCanWrite(managerChi2, 'spaceSettings'), isFalse);
      expect(clanLevelCanWrite(memberRole, 'spaceSettings'), isFalse);

      expect(
        clanCanWriteItem(memberRole, 'treeEdits', null, {'id': 'te_1'}),
        isTrue,
      );
      expect(
        clanCanWriteItem(
            memberRole, 'treeEdits', {'id': 'te_1'}, {'id': 'te_1'}),
        isFalse,
      );
      expect(
        clanCanWriteItem(memberRole, 'treeEdits', {'id': 'te_1'}, null),
        isFalse,
      );
      expect(
        clanCanWriteItem(viewerRole, 'treeEdits', null, {'id': 'te_1'}),
        isFalse,
      );
      expect(
        clanCanWriteItem(adminRole, 'treeEdits', null, {'id': 'te_1'}),
        isTrue,
      );
      expect(
        clanCanWriteItem(
            adminRole, 'treeEdits', {'id': 'te_1'}, {'id': 'te_1', 'action': 'edit'}),
        isFalse,
      );
      expect(
        clanCanWriteItem(adminRole, 'treeEdits', {'id': 'te_1'}, null),
        isFalse,
      );
    });

    test('Ban lễ nghi chỉ đổi được nếp giỗ trong cài đặt họ (DEC-036)', () {
      final before = {
        'name': 'Họ Nguyễn',
        'anniversaryRemindDaysBefore': 3,
        'anniversaryLeapRule': 'regular',
        'anniversaryObserve': 'exact',
        '_by': 'uid_admin',
        '_at': '2026-12-01T00:00:00Z',
      };
      final nep = {
        ...before,
        'anniversaryLeapRule': 'leap',
        'anniversaryObserve': 'both',
        '_by': 'uid_rites',
      };
      final other = {...before, 'anniversaryRemindDaysBefore': 7};
      final both = {...nep, 'name': 'Họ khác'};

      expect(clanLevelCanWrite(ritesRole, 'spaceSettings'), isTrue);
      expect(clanCanWriteItem(ritesRole, 'spaceSettings', before, nep), isTrue);
      expect(
          clanCanWriteItem(ritesRole, 'spaceSettings', before, other), isFalse);
      expect(
          clanCanWriteItem(ritesRole, 'spaceSettings', before, both), isFalse);
      expect(clanCanWriteItem(ritesRole, 'spaceSettings', null, nep), isFalse);
      expect(clanCanWriteItem(ritesRole, 'spaceSettings', before, null),
          isFalse);
      expect(clanCanWriteItem(memberRole, 'spaceSettings', before, nep),
          isFalse);
      expect(clanCanWriteItem(viewerRole, 'spaceSettings', before, nep),
          isFalse);
      expect(clanCanWriteItem(adminRole, 'spaceSettings', before, both),
          isTrue);
    });

    test('thành viên chỉ tạo khoản chờ và thủ quỹ được ghi fundAccount (S0-M1)',
        () {
      // S0-M1: fundAccount nằm trong nhóm quyền của treasurer (và admin).
      for (final c in [
        'fundAccount',
        'fundCampaigns',
        'expenses',
        'categoryBudgets',
      ]) {
        expect(clanLevelCanWrite(adminRole, c), isTrue, reason: c);
        expect(clanLevelCanWrite(treasurerRole, c), isTrue, reason: c);
        expect(clanLevelCanWrite(managerChi2, c), isFalse, reason: c);
        expect(clanLevelCanWrite(memberRole, c), isFalse, reason: c);
        expect(clanLevelCanWrite(viewerRole, c), isFalse, reason: c);
      }

      final pendingIn = {
        'id': 'fe_1',
        'campaignId': 'fund_1',
        'kind': 'in',
        'personId': 'p_mem',
        'amount': 300000,
        'confirmed': false,
        'confirmedBy': '',
      };
      final confirmedIn = {
        ...pendingIn,
        'confirmed': true,
        'confirmedBy': 'Thủ quỹ',
      };
      final outEntry = {
        'id': 'fe_2',
        'campaignId': 'fund_1',
        'kind': 'out',
        'amount': 200000,
      };

      expect(clanCanWriteItem(memberRole, 'fundEntries', null, pendingIn),
          isTrue);
      expect(
        clanCanWriteItem(
          memberRole,
          'fundEntries',
          null,
          {...pendingIn}..remove('confirmed'),
        ),
        isFalse,
      );
      expect(clanCanWriteItem(memberRole, 'fundEntries', null, confirmedIn),
          isFalse);
      expect(
          clanCanWriteItem(memberRole, 'fundEntries', null, outEntry), isFalse);
      expect(clanCanWriteItem(viewerRole, 'fundEntries', null, pendingIn),
          isFalse);

      expect(clanCanWriteItem(scholarshipRole, 'fundEntries', null, outEntry),
          isTrue);
      expect(
        clanCanWriteItem(scholarshipRole, 'fundEntries', null, {
          'id': 'fe_void_sch',
          'campaignId': 'fund_1',
          'kind': 'void',
          'amount': 200000,
          'voidOf': 'fe_2',
        }),
        isTrue,
      );
      expect(
        clanCanWriteItem(scholarshipRole, 'fundEntries', null, {
          'id': 'fe_void_empty',
          'campaignId': 'fund_1',
          'kind': 'void',
          'amount': 200000,
          'voidOf': '',
        }),
        isFalse,
      );
      expect(
          clanCanWriteItem(scholarshipRole, 'fundEntries', null, confirmedIn),
          isFalse);

      expect(clanCanWriteItem(treasurerRole, 'fundEntries', null, confirmedIn),
          isTrue);
      expect(
          clanCanWriteItem(treasurerRole, 'fundEntries', null, outEntry), isTrue);
      expect(
        clanCanWriteItem(treasurerRole, 'fundEntries', pendingIn, confirmedIn),
        isTrue,
      );
      expect(
        clanCanWriteItem(adminRole, 'fundEntries', pendingIn, confirmedIn),
        isTrue,
      );

      // Không ai được sửa amount, đổi trường khác khi xác nhận, lật confirmed true->false hay xoá (kể cả admin).
      expect(
        clanCanWriteItem(adminRole, 'fundEntries', pendingIn, {
          ...confirmedIn,
          'amount': 999999,
        }),
        isFalse,
      );
      expect(
        clanCanWriteItem(adminRole, 'fundEntries', confirmedIn, pendingIn),
        isFalse,
      );
      expect(
        clanCanWriteItem(adminRole, 'fundEntries', pendingIn, null),
        isFalse,
      );
      expect(
        clanCanWriteItem(treasurerRole, 'fundEntries', confirmedIn, null),
        isFalse,
      );
    });

    test('SyncSpaceConfig.clan dùng shadow clanPersons khi người đã bị xoá trên cây',
        () {
      final s = FamilyHubState()
        ..completeOnboardingCreateNew(fullName: 'Biên tập', familyName: 'Nhà');
      addTearDown(s.dispose);
      s.bindCloudClan(
        uid: 'u_mgr',
        clanId: 'c1',
        personId: 'p_mgr',
        level: SpaceAccessLevel.manager,
        branchKey: 'chi 2',
      );
      final cfg = SyncSpaceConfig.clan(
        s,
        clanSide: () => s.spaceSettings(AppSpace.clan).clanSide,
      );
      expect(cfg.canWriteItemWithShadow, isNotNull);

      final check = cfg.canWriteItemWithShadow!({
        'clanPersons': [
          {'id': 'p_shadow_key', 'branchKey': 'chi 2'},
          {'id': 'p_shadow_branch', 'branch': 'Chi 2 (Thứ)'},
          {'id': 'p_kid', 'branchKey': 'chi 2'},
          {'id': 'p_shadow_chi3', 'branch': 'Chi 3'},
        ],
      });
      final tcKeyPending = {
        'id': 'tcr_k',
        'personId': 'p_shadow_key',
        'requesterId': 'p_other',
        'status': 'pending',
      };
      final tcBranchPending = {
        'id': 'tcr_b',
        'personId': 'p_shadow_branch',
        'requesterId': 'p_other',
        'status': 'pending',
      };
      final tcChi3Pending = {
        'id': 'tcr_3',
        'personId': 'p_shadow_chi3',
        'requesterId': 'p_other',
        'status': 'pending',
      };
      expect(
        check('treeChanges', tcKeyPending, {...tcKeyPending, 'status': 'approved'}),
        isTrue,
      );
      expect(
        check('treeChanges', tcBranchPending,
            {...tcBranchPending, 'status': 'approved'}),
        isTrue,
      );
      expect(
        check('treeChanges', tcChi3Pending,
            {...tcChi3Pending, 'status': 'approved'}),
        isFalse,
      );
      expect(
        check('clanEdges', {
          'id': 'PC_p_shadow_branch_p_kid',
          'from': 'p_shadow_branch',
          'to': 'p_kid',
          'type': 'PARENT_CHILD',
        }, null),
        isTrue,
      );
      expect(
        check('clanEdges', null, {
          'id': 'PC_p_shadow_branch_p_shadow_chi3',
          'from': 'p_shadow_branch',
          'to': 'p_shadow_chi3',
          'type': 'PARENT_CHILD',
        }),
        isFalse,
      );
    });
  });

  group('Đồng bộ quyền, nhiệm vụ và tên thành viên họ', () {
    late MemoryBackend backend;
    late _Clock clock;
    late _Device a;
    late _Device b;

    setUp(() {
      clock = _Clock();
      backend = MemoryBackend(clock: clock.call);
      a = _Device('A', backend, clock)..createFresh(fullName: 'Quản Trị A');
      b = _Device('B', backend, clock)..createFresh(fullName: 'Thành Viên B');
    });

    tearDown(() async {
      await a.dispose();
      await b.dispose();
    });

    test('nhiệm vụ từ server và chỉ admin gọi được setMember* trên CloudClanService',
        () async {
      // Máy chủ chỉ gắn tài khoản với người có thật trên cây (Gói 3).
      a.state.genealogy.addMember(const ClanMember(
        id: 'p_trimmed_b',
        name: 'Người Gắn Sau',
        relation: 'Cháu',
        branch: 'Chi 2',
        generation: 3,
        side: 'PATERNAL',
      ));
      final cid = await a.clanCloud.createClan(a.user);
      final code = await a.clanCloud.createClanInvite();
      await b.clanCloud.joinClanWithCode(b.user, code);
      await _settle();

      // Thành viên thường không đổi được quyền/nhiệm vụ của ai trên server.
      await expectLater(
        b.clanCloud.setMemberDuties('uid_B', ['treasurer']),
        throwsStateError,
      );
      await expectLater(
        b.clanCloud.setMemberLevel('uid_B', 'admin'),
        throwsStateError,
      );
      await expectLater(
        b.clanCloud.setMemberBranch('uid_B', 'chi 2'),
        throwsStateError,
      );
      await expectLater(
        b.clanCloud.setMemberPersonId('uid_B', 'p_fake'),
        throwsStateError,
      );

      expect(b.state.hasClanDuty(ClanDuty.treasurer), isFalse);
      expect(b.state.canManageFund, isFalse);

      // Admin A giao nhiệm vụ Thủ quỹ cho B.
      await a.clanCloud.setMemberDuties('uid_B', ['treasurer']);
      await _settle();

      expect(b.state.hasClanDuty(ClanDuty.treasurer), isTrue);
      expect(b.state.canManageFund, isTrue);
      expect(b.state.clanRole.duties, contains('treasurer'));

      // Admin gán branch cho B và kiểm tra CloudMemberInfo giữ duties/branchKey (T3-M1).
      await a.clanCloud.setMemberBranch('  uid_B  ', 'Chi 2 (Thứ)');
      await a.clanCloud.setMemberDuties('  uid_B  ', ['treasurer']);
      await a.clanCloud.setMemberLevel('  uid_B  ', 'member', branchKey: 'Chi 2 (Thứ)');
      await a.clanCloud.setMemberPersonId('  uid_B  ', '  p_trimmed_b  ');
      await _settle();
      expect(b.state.myClanBranch, 'chi 2');
      expect(b.state.myClanPersonId, 'p_trimmed_b');

      final rawMember = await a.remote.getDoc('clans/$cid/members', 'uid_B');
      final parsed = CloudMemberInfo.fromDoc('uid_B', rawMember!);
      expect(parsed, isNotNull);
      expect(parsed!.duties, ['treasurer']);
      expect(parsed.branchKey, 'chi 2');
      expect(parsed.level, 'member');
      expect(parsed.personId, 'p_trimmed_b');
    });

    test('hạ cấp thì sửa không có quyền nằm lại trên máy (không error)',
        () async {
      a.state.genealogy.addMember(const ClanMember(
        id: 'p_chi2_target',
        name: 'Ông Hai Chi 2',
        relation: 'Ông',
        branch: 'Chi 2',
        generation: 2,
        side: 'PATERNAL',
      ));
      final cid = await a.clanCloud.createClan(a.user);
      final code = await a.clanCloud.createClanInvite();
      await b.clanCloud.joinClanWithCode(b.user, code);
      await a.clanCloud.setMemberLevel('uid_B', 'manager', branchKey: 'Chi 2');
      await _settle();

      expect(b.state.currentAccessLevel(AppSpace.clan), SpaceAccessLevel.manager);
      expect(b.state.myClanBranch, 'chi 2');
      expect(b.state.canEditTreePerson('p_chi2_target'), isTrue);

      // B bị hạ cấp xuống member.
      await a.clanCloud.setMemberLevel('uid_B', 'member');
      await _settle();
      expect(b.state.currentAccessLevel(AppSpace.clan), SpaceAccessLevel.member);
      expect(b.state.clanRole.level, 'member');

      // B sửa người trên cây.
      final target = b.state.genealogy.findMember('p_chi2_target')!;
      b.state.genealogy.updateMember(target.copyWith(name: 'Tên Bị Chặn'));
      await b.clanSync.flush();
      await _settle();

      expect(b.clanSync.status.value, SyncStatus.synced);
      final serverDoc =
          await a.remote.getDoc('clans/$cid/clanPersons', 'p_chi2_target');
      expect(serverDoc!['name'], 'Ông Hai Chi 2');
      expect(
        b.state.genealogy.findMember('p_chi2_target')!.name,
        'Tên Bị Chặn',
      );
    });

    test(
        'thành viên mới hiện trong danh sách họ và không sửa cấp/nhiệm vụ cm_* cục bộ',
        () async {
      await a.clanCloud.createClan(a.user);
      final code = await a.clanCloud.createClanInvite();
      await b.clanCloud.joinClanWithCode(b.user, code);
      await _settle();

      final bMember = a.state
          .spaceSettings(AppSpace.clan)
          .members
          .where((m) => m.id == 'cm_uid_B')
          .firstOrNull;
      expect(bMember, isNotNull);
      expect(bMember!.accessLevel, SpaceAccessLevel.member);
      expect(bMember.role, 'Thành viên họ');

      // Không sửa được cấp/nhiệm vụ/personId của cm_* trực tiếp trên máy khi đã gắn họ.
      expect(
        a.state.setClanDuty('cm_uid_B', ClanDuty.treasurer, true),
        isFalse,
      );
      expect(
        a.state.updateSpaceMember(
          AppSpace.clan,
          bMember.copyWith(accessLevel: SpaceAccessLevel.manager),
        ),
        isFalse,
      );

      // Đủ 4 cấp trên server -> hiển thị đúng trong danh sách họ.
      await a.clanCloud.setMemberLevel('uid_B', 'viewer');
      await _settle();
      expect(
        a.state
            .spaceSettings(AppSpace.clan)
            .members
            .firstWhere((m) => m.id == 'cm_uid_B')
            .accessLevel,
        SpaceAccessLevel.viewer,
      );
      await a.clanCloud.setMemberLevel('uid_B', 'manager', branchKey: 'Chi 2');
      await _settle();
      expect(
        a.state
            .spaceSettings(AppSpace.clan)
            .members
            .firstWhere((m) => m.id == 'cm_uid_B')
            .accessLevel,
        SpaceAccessLevel.manager,
      );
    });

    test(
        'thành viên và viewer tự đổi tên (kể cả myClanPersonId != myPersonId, online & offline) không lặp vòng',
        () async {
      a.state.createClan(name: 'Họ Trần');
      a.state.genealogy.addMember(const ClanMember(
        id: 'pC_viewer',
        name: 'Bác Ba Họ',
        relation: 'Bác',
        branch: 'Chi 2',
        generation: 2,
        side: 'PATERNAL',
      ));
      final cid = await a.clanCloud.createClan(a.user);
      final viewerCode = await a.clanCloud.createClanInvite(
        presetLevel: 'viewer',
        targetPersonId: 'pC_viewer',
      );
      await a.clanSync.flush();

      // B có sẵn nhà riêng (myPersonId != pC_viewer)
      await b.familyCloud.createFamily(b.user);
      final famPid = b.state.myPersonId;
      await b.clanCloud.joinClanWithCode(b.user, viewerCode);
      await _settle();

      expect(b.state.myPersonId, famPid);
      expect(b.state.myClanPersonId, 'pC_viewer');
      expect(b.state.myPersonId, isNot(b.state.myClanPersonId));

      // 1. Viewer B đổi tên online -> members/{uid_B}.name cập nhật, A đẩy lên clanPersons/pC_viewer, không lặp.
      b.state.updateUserProfile(
        b.state.userProfile.copyWith(fullName: 'Bác Ba Online'),
      );
      await b.clanSync.flush();
      await _settle();
      await a.clanSync.flush();
      await _settle();

      final memberDoc = await a.remote.getDoc('clans/$cid/members', 'uid_B');
      expect(memberDoc!['name'], 'Bác Ba Online');
      final treeDoc =
          await a.remote.getDoc('clans/$cid/clanPersons', 'pC_viewer');
      expect(treeDoc!['name'], 'Bác Ba Online');
      expect(a.state.genealogy.findMember('pC_viewer')!.name, 'Bác Ba Online');

      // Không lặp vô hạn.
      final opsAfterSync = backend.opsApplied;
      await b.clanSync.flush();
      await a.clanSync.flush();
      await _settle();
      expect(backend.opsApplied, opsAfterSync);

      // 2. B đổi tên lúc mất mạng, đóng app, mở lại -> giữ tên mới và đẩy lên server.
      await b.clanSync.stop();
      b.state.updateUserProfile(
        b.state.userProfile.copyWith(fullName: 'Bác Ba Offline'),
      );
      await b.state.flushPersistence();

      await b.reopen();
      await b.clanSync.startSpace(cid);
      await b.clanSync.flush();
      await _settle();
      await a.clanSync.flush();
      await _settle();

      expect(b.state.userProfile.fullName, 'Bác Ba Offline');
      expect(b.state.genealogy.findMember('pC_viewer')?.name, 'Bác Ba Offline');
      final memberDoc2 = await a.remote.getDoc('clans/$cid/members', 'uid_B');
      expect(memberDoc2!['name'], 'Bác Ba Offline');
      final treeDoc2 =
          await a.remote.getDoc('clans/$cid/clanPersons', 'pC_viewer');
      expect(treeDoc2!['name'], 'Bác Ba Offline');

      // 3. applyRemoteMemberSelfName(..., space: AppSpace.clan) không phát localChanges.
      var emitted = 0;
      final sub = b.state.localChanges.listen((_) => emitted++);
      b.state.applyRemoteMemberSelfName('Bác Ba Từ Xa', space: AppSpace.clan);
      expect(emitted, 0);
      expect(b.state.userProfile.fullName, 'Bác Ba Từ Xa');
      expect(b.state.personForId(famPid)?.fullName, 'Bác Ba Từ Xa');
      expect(b.state.personForId('pC_viewer')?.fullName, 'Bác Ba Từ Xa');
      expect(b.state.genealogy.findMember('pC_viewer')?.name, 'Bác Ba Từ Xa');
      await sub.cancel();
    });

    test(
        'SyncSpaceConfig.clan mặc định nối quyền, giữ duties/branchKey khi đổi tên (T3-M1) và thư ký/biên tập chi nhận tên mới',
        () async {
      // Dùng SyncSpaceConfig.clan trực tiếp KHÔNG truyền canWriteItem ở SyncEngine.
      final devA = _Device('DA', backend, clock)..createFresh(fullName: 'A');
      final devM = _Device('DM', backend, clock)..createFresh(fullName: 'Biên Tập');
      final devB = _Device('DB', backend, clock)..createFresh(fullName: 'Thành Viên');
      addTearDown(() async {
        await devA.dispose();
        await devM.dispose();
        await devB.dispose();
      });

      devA.clanSync = SyncEngine(
        state: devA.state,
        remote: devA.remote,
        local: devA.store,
        deviceId: 'DA',
        space: SyncSpaceConfig.clan(
          devA.state,
          clanSide: () => devA.state.spaceSettings(AppSpace.clan).clanSide,
        ),
      );
      devA.clanCloud = CloudClanService(
        remote: devA.remote,
        state: devA.state,
        clanSync: devA.clanSync,
        now: clock.call,
      );

      devM.clanSync = SyncEngine(
        state: devM.state,
        remote: devM.remote,
        local: devM.store,
        deviceId: 'DM',
        space: SyncSpaceConfig.clan(
          devM.state,
          clanSide: () => devM.state.spaceSettings(AppSpace.clan).clanSide,
        ),
      );
      devM.clanCloud = CloudClanService(
        remote: devM.remote,
        state: devM.state,
        clanSync: devM.clanSync,
        now: clock.call,
      );

      devB.clanSync = SyncEngine(
        state: devB.state,
        remote: devB.remote,
        local: devB.store,
        deviceId: 'DB',
        space: SyncSpaceConfig.clan(
          devB.state,
          clanSide: () => devB.state.spaceSettings(AppSpace.clan).clanSide,
        ),
      );
      devB.clanCloud = CloudClanService(
        remote: devB.remote,
        state: devB.state,
        clanSync: devB.clanSync,
        now: clock.call,
      );

      devA.state.createClan(name: 'Họ Vũ');
      devA.state.genealogy.addMember(const ClanMember(
        id: 'p_b_chi2',
        name: 'Cháu Chi 2',
        relation: 'Cháu',
        branch: 'Chi 2',
        generation: 3,
        side: 'PATERNAL',
      ));
      devA.state.genealogy.addMember(const ClanMember(
        id: 'p_chi3_other',
        name: 'Chú Chi 3',
        relation: 'Chú',
        branch: 'Chi 3',
        generation: 2,
        side: 'PATERNAL',
      ));
      final cid = await devA.clanCloud.createClan(devA.user);
      final code = await devA.clanCloud.createClanInvite();
      await devA.clanSync.flush();

      await devM.clanCloud.joinClanWithCode(devM.user, code);
      await devA.clanCloud.setMemberLevel('uid_DM', 'manager', branchKey: 'Chi 2');
      await devA.clanCloud.setMemberDuties('uid_DM', ['treasurer']);

      final targetCode = await devA.clanCloud.createClanInvite(
        presetLevel: 'member',
        targetPersonId: 'p_b_chi2',
      );
      await devB.clanCloud.joinClanWithCode(devB.user, targetCode);
      await devA.clanCloud.setMemberDuties('uid_DB', ['rites']);
      await _settle();

      // Biên tập chi 2 không sửa được người chi 3 qua default SyncSpaceConfig.clan.
      final chi3 = devM.state.genealogy.findMember('p_chi3_other')!;
      devM.state.genealogy.updateMember(chi3.copyWith(name: 'Sửa Trái Chi'));
      await devM.clanSync.flush();
      await _settle();
      expect(
        (await devA.remote.getDoc('clans/$cid/clanPersons', 'p_chi3_other'))!['name'],
        'Chú Chi 3',
      );

      // Tắt A để chỉ biên tập chi 2 (DM) nhận tên mới của B (DB) cùng chi 2.
      await devA.clanSync.stop();
      devB.state.updateUserProfile(
        devB.state.userProfile.copyWith(fullName: 'Cháu Chi 2 Tên Mới'),
      );
      await devB.clanSync.flush();
      await _settle();
      await devM.clanSync.flush();
      await _settle();

      // T3-M1: DB tự đổi tên không làm rơi duties/branchKey trên B và server.
      expect(devB.state.hasClanDuty(ClanDuty.rites), isTrue);
      expect(devB.state.clanRole.duties, contains('rites'));
      expect(
        (await devB.remote.getDoc('clans/$cid/members', 'uid_DB'))!['duties'],
        ['rites'],
      );
      // Biên tập cùng chi (DM) cập nhật clanPersons/p_b_chi2 lên server mà không lặp.
      expect(
        (await devM.remote.getDoc('clans/$cid/clanPersons', 'p_b_chi2'))!['name'],
        'Cháu Chi 2 Tên Mới',
      );
      final opsBefore = backend.opsApplied;
      await devM.clanSync.flush();
      await devB.clanSync.flush();
      await _settle();
      expect(backend.opsApplied, opsBefore);
    });

    test(
        'biên tập chi (không phải thư ký) duyệt đề nghị xoá người cùng chi có cạnh đi ra đồng bộ xoá sang server và admin',
        () async {
      a.state.genealogy.addMember(const ClanMember(
        id: 'p_chi2_dup',
        name: 'Chú Trùng Chi 2',
        relation: 'Chú',
        branch: 'Chi 2',
        generation: 2,
        side: 'PATERNAL',
      ));
      a.state.genealogy.addMember(const ClanMember(
        id: 'p_chi2_child',
        name: 'Em Con Chi 2',
        relation: 'Em',
        branch: 'Chi 2',
        generation: 3,
        parentId: 'p_chi2_dup',
        side: 'PATERNAL',
      ));
      a.state.genealogy.addMember(const ClanMember(
        id: 'p_chi2_spouse',
        name: 'Thím Chi 2',
        relation: 'Thím',
        branch: 'Chi 2',
        generation: 2,
        spouseId: 'p_chi2_dup',
        side: 'SPOUSE',
      ));
      final cid = await a.clanCloud.createClan(a.user);
      final code = await a.clanCloud.createClanInvite();
      await b.clanCloud.joinClanWithCode(b.user, code);
      await a.clanCloud.setMemberLevel('uid_B', 'manager', branchKey: 'Chi 2');
      await _settle();

      expect(b.state.currentAccessLevel(AppSpace.clan), SpaceAccessLevel.manager);
      expect(b.state.hasClanDuty(ClanDuty.secretary), isFalse);
      expect(
        b.state.genealogy.edges.any((e) => e.from == 'p_chi2_dup'),
        isTrue,
      );

      final outgoingIds = [
        for (final e in b.state.genealogy.edges)
          if (e.from == 'p_chi2_dup') edgeDocId(e.toJson()),
      ];
      expect(outgoingIds, isNotEmpty);

      // Admin tạo đề nghị xoá người thuộc chi 2.
      final req = a.state.requestTreeChange(
        personId: 'p_chi2_dup',
        kind: 'remove',
        note: 'Trùng hồ sơ chi 2',
      )!;
      await a.clanSync.flush();
      await _settle();

      expect(
        b.state.pendingTreeChanges.any((r) => r.id == req.id),
        isTrue,
      );

      // Manager chi 2 duyệt đề nghị xoá và flush().
      b.state.resolveTreeChange(req.id, approve: true);
      await b.clanSync.flush();
      await _settle();

      expect(b.clanSync.status.value, SyncStatus.synced);

      final serverReq =
          await a.remote.getDoc('clans/$cid/treeChanges', req.id);
      expect(serverReq, isNotNull);
      expect(serverReq!['status'], 'approved');

      final serverDeletedPerson =
          await a.remote.getDoc('clans/$cid/clanPersons', 'p_chi2_dup');
      expect(serverDeletedPerson, isNull);

      final serverEdges = await a.remote.fetchAll('clans/$cid/clanEdges');
      for (final edgeId in outgoingIds) {
        expect(serverEdges.containsKey(edgeId), isFalse, reason: edgeId);
      }

      // Admin nhận thay đổi: người bị xoá và đề nghị đã duyệt.
      expect(a.state.genealogy.findMember('p_chi2_dup'), isNull);
      expect(
        a.state.genealogy.edges.any(
          (e) => e.from == 'p_chi2_dup' || e.to == 'p_chi2_dup',
        ),
        isFalse,
      );
      expect(a.state.pendingTreeChanges.any((r) => r.id == req.id), isFalse);
      final adminTreeChanges =
          a.state.toJson()['treeChanges'] as List<dynamic>;
      expect(
        adminTreeChanges.firstWhere((r) => (r as Map)['id'] == req.id)['status'],
        'approved',
      );

      // Flush lại không sinh op thừa hay kẹt.
      final opsAfter = backend.opsApplied;
      await b.clanSync.flush();
      await a.clanSync.flush();
      await _settle();
      expect(b.clanSync.status.value, SyncStatus.synced);
      expect(a.clanSync.status.value, SyncStatus.synced);
      expect(backend.opsApplied, opsAfter);
    });
  });

  testWidgets(
      'admin duyệt claim họ gọi setMemberPersonId, manager chỉ duyệt cục bộ & claimRequests',
      (t) async {
    final clock = _Clock();
    final backend = MemoryBackend(clock: clock.call);
    final a = _Device('A', backend, clock)..createFresh(fullName: 'Quản Trị A');
    final b = _Device('B', backend, clock)..createFresh(
      fullName: 'Phạm Đích',
      phone: '0905123456',
    );
    final mgr = _Device('MGR', backend, clock, uid: 'uid_MGR')
      ..createFresh(fullName: 'Biên Tập Chi 2');
    addTearDown(() async {
      await _awaitFuture(t, a.dispose());
      await _awaitFuture(t, b.dispose());
      await _awaitFuture(t, mgr.dispose());
    });

    a.state.createClan(name: 'Họ Phạm');
    a.state.genealogy.addMember(const ClanMember(
      id: 'p_claim_target',
      name: 'Phạm Văn Đích',
      relation: 'Cháu',
      branch: 'Chi 2',
      generation: 3,
      phone: '0905123456',
      side: 'PATERNAL',
    ));
    // Mỗi hồ sơ chỉ gắn được cho một tài khoản, nên người thứ hai nhận hồ sơ khác.
    a.state.genealogy.addMember(const ClanMember(
      id: 'p_claim_target_2',
      name: 'Phạm Văn Hai',
      relation: 'Cháu',
      branch: 'Chi 2',
      generation: 3,
      side: 'PATERNAL',
    ));
    final cid = await _awaitFuture(t, a.clanCloud.createClan(a.user));
    final code = await _awaitFuture(t, a.clanCloud.createClanInvite());

    await _awaitFuture(t, b.clanCloud.joinClanWithCode(b.user, code));
    await _awaitFuture(t, mgr.clanCloud.joinClanWithCode(mgr.user, code));
    await _awaitFuture(
      t,
      a.clanCloud.setMemberLevel('uid_MGR', 'manager', branchKey: 'Chi 2'),
    );
    await _pumpSettle(t);

    final claim = a.state.claimRequests
        .firstWhere((c) => c.spaceType == AppSpace.clan);
    expect(claim.status, ClaimRequestStatus.pending);
    expect(claim.requesterAccountId, 'uid_B');
    expect(claim.targetPersonId, 'p_claim_target');

    await t.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));

    // 1. Manager (không phải admin) khi họ đã gắn server không có quyền duyệt claim
    //    (chỉ admin mới đổi được personId qua setMemberPersonId).
    await t.pumpWidget(
      CloudScope(
        services: mgr.services,
        child: FamilyHubScope(
          state: mgr.state,
          child: const MaterialApp(
            key: ValueKey('step1'),
            home: InboxHubScreen(initialTab: 2),
          ),
        ),
      ),
    );
    await _pumpSettle(t);

    expect(find.text('Duyệt'), findsNothing);
    expect(mgr.state.canReviewClaim(claim), isFalse);
    mgr.state.approveClaimRequest(claim.id);
    await _pumpSettle(t);
    await _awaitFuture(t, mgr.clanSync.flush());
    await _pumpSettle(t);

    expect(
      mgr.state.claimRequests.firstWhere((c) => c.id == claim.id).status,
      ClaimRequestStatus.pending,
    );
    final memberBeforeAdmin = await _awaitFuture(
      t,
      a.remote.getDoc('clans/$cid/members', 'uid_B'),
    );
    expect(memberBeforeAdmin!['personId'], isNot('p_claim_target'));

    // 2. Admin duyệt qua showClaimAndMergeSheet -> gọi setMemberPersonId.
    await t.pumpWidget(
      CloudScope(
        services: a.services,
        child: FamilyHubScope(
          state: a.state,
          child: MaterialApp(
            key: const ValueKey('step2'),
            home: Scaffold(
              body: Builder(
                builder: (ctx) => FilledButton(
                  onPressed: () => showClaimAndMergeSheet(
                    ctx,
                    a.state,
                    AppSpace.clan,
                  ),
                  child: const Text('Mở duyệt'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await _pumpSettle(t);
    await t.tap(find.text('Mở duyệt'));
    await _pumpSettle(t);
    await t.tap(find.text('Duyệt'));
    await _pumpSettle(t);

    expect(
      a.state.claimRequests.firstWhere((c) => c.id == claim.id).status,
      ClaimRequestStatus.approved,
    );
    final memberAfterAdmin = await _awaitFuture(
      t,
      a.remote.getDoc('clans/$cid/members', 'uid_B'),
    );
    expect(memberAfterAdmin!['personId'], 'p_claim_target');
    expect(b.state.myClanPersonId, 'p_claim_target');

    // 3. Admin duyệt qua nút hành động trên Thông báo (InboxHubScreen tab 0).
    final claim3 = a.state.submitClanClaimRequest(
      targetPersonId: 'p_claim_target_2',
      targetPersonName: 'Phạm Văn Hai',
      requesterAccountId: 'uid_MGR',
      requesterName: 'Biên Tập Chi 2',
    );
    await t.pumpWidget(
      CloudScope(
        services: a.services,
        child: FamilyHubScope(
          state: a.state,
          child: const MaterialApp(
            key: ValueKey('step3'),
            home: InboxHubScreen(initialTab: 0),
          ),
        ),
      ),
    );
    await _pumpSettle(t);
    expect(find.text('Duyệt'), findsOneWidget);
    await t.tap(find.text('Duyệt'));
    await _pumpSettle(t);

    expect(
      a.state.claimRequests.firstWhere((c) => c.id == claim3.id).status,
      ClaimRequestStatus.approved,
    );
    final mgrAfterAdmin = await _awaitFuture(
      t,
      a.remote.getDoc('clans/$cid/members', 'uid_MGR'),
    );
    expect(mgrAfterAdmin!['personId'], 'p_claim_target_2');
  });

  group('Khuyến học: hồ sơ chỉ người nộp và ban đọc', () {
    late MemoryBackend backend;
    late _Clock clock;
    late _Device a;
    late _Device b;

    setUp(() {
      clock = _Clock();
      backend = MemoryBackend(clock: clock.call);
      a = _Device('A', backend, clock)..createFresh(fullName: 'Quản Trị A');
      b = _Device('B', backend, clock)..createFresh(fullName: 'Thành Viên B');
    });

    tearDown(() async {
      await a.dispose();
      await b.dispose();
    });

    Map<String, dynamic> sub(String id, String by) => {
          'id': id,
          'roundId': 'sr_1',
          'personId': 'p_child_$by',
          'studentName': 'Cháu $by',
          'schoolYear': '2026-2027',
          'submittedById': by,
          'achievement': 'HSG',
          'category': 'hsg_tinh',
          'status': 'pending',
          'reviewNote': '',
          'submittedAtIso': '2026-12-05T08:00:00.000Z',
        };

    test('thành viên chỉ tải hồ sơ mình nộp; vào ban thấy hết, rời ban thì ẩn lại',
        () async {
      final cid = await a.clanCloud.createClan(a.user);
      final code = await a.clanCloud.createClanInvite();
      await b.clanCloud.joinClanWithCode(b.user, code);
      await _settle();
      final bPid = b.state.myClanPersonId;
      expect(bPid, isNotEmpty);

      await a.remote.apply([
        UpsertOp('clans/$cid/scholarshipSubmissions', 'ss_b', sub('ss_b', bPid)),
        UpsertOp('clans/$cid/scholarshipSubmissions', 'ss_x',
            sub('ss_x', 'p_someone_else')),
      ], deviceId: 'A');
      await _settle();

      Set<String> ids(_Device d) =>
          {for (final x in d.state.scholarshipSubmissions) x.id};

      expect(ids(a), containsAll(['ss_b', 'ss_x']));
      expect(ids(b), contains('ss_b'));
      expect(ids(b), isNot(contains('ss_x')));

      // Vào ban khuyến học: tải thêm hồ sơ người khác.
      await a.clanCloud.setMemberDuties('uid_B', ['scholarship']);
      await _settle();
      expect(b.state.canReviewScholarship, isTrue);
      expect(ids(b), containsAll(['ss_b', 'ss_x']));

      // Rời ban: hồ sơ người khác bị bỏ khỏi máy, server vẫn còn.
      await a.clanCloud.setMemberDuties('uid_B', []);
      await _settle();
      expect(b.state.canReviewScholarship, isFalse);
      expect(ids(b), contains('ss_b'));
      expect(ids(b), isNot(contains('ss_x')));
      expect(
        await a.remote.getDoc('clans/$cid/scholarshipSubmissions', 'ss_x'),
        isNotNull,
      );
    });
  });

  group('Ghép người trên cây với tài khoản thật', () {
    late MemoryBackend backend;
    late _Clock clock;
    late _Device a;
    late _Device b;

    setUp(() {
      clock = _Clock();
      backend = MemoryBackend(clock: clock.call);
      a = _Device('A', backend, clock)..createFresh(fullName: 'Quản Trị A');
      b = _Device('B', backend, clock)..createFresh(fullName: 'Bé Vy');
    });

    tearDown(() async {
      await a.dispose();
      await b.dispose();
    });

    test('mã mời gắn sẵn người trên cây: vào là nối thẳng, không đoán theo tên',
        () async {
      a.state.genealogy.addMember(const ClanMember(
        id: 'p_vy',
        name: 'Nguyễn Thị Vy',
        relation: 'Cháu',
        branch: 'Chi 1',
        generation: 3,
        side: 'PATERNAL',
      ));
      final cid = await a.clanCloud.createClan(a.user);
      await _settle();
      final vy = a.state.genealogy.findMember('p_vy')!;
      expect(canInvitePersonToClan(a.state, vy), isTrue);

      final code = await a.clanCloud.createClanInvite(
        maxUses: 1,
        targetPersonId: 'p_vy',
      );
      await b.clanCloud.joinClanWithCode(b.user, code);
      await _settle();

      expect(b.state.myClanPersonId, 'p_vy');
      expect(
        (await a.remote.getDoc('clans/$cid/members', 'uid_B'))!['personId'],
        'p_vy',
      );
      expect(clanAccountForPerson(a.state, 'p_vy')?.id, 'cm_uid_B');
      // Đã có tài khoản thì không mời nữa.
      expect(canInvitePersonToClan(a.state, vy), isFalse);
      // Thành viên thường không mời được.
      expect(canInvitePersonToClan(b.state, vy), isFalse);
    });

    test('tự chọn mình trên cây thì gửi yêu cầu; quản trị duyệt thì đổi và dọn người lẻ',
        () async {
      a.state.genealogy.addMember(const ClanMember(
        id: 'p_real',
        name: 'Nguyễn Thị Vy',
        relation: 'Cháu',
        branch: 'Chi 1',
        generation: 3,
        side: 'PATERNAL',
      ));
      final cid = await a.clanCloud.createClan(a.user);
      final code = await a.clanCloud.createClanInvite();
      await b.clanCloud.joinClanWithCode(b.user, code);
      await _settle();

      final oldPid = b.state.myClanPersonId;
      expect(oldPid, isNot('p_real'));

      // Người của tài khoản khác: không xin được.
      expect(submitSelfClaim(b.state, a.state.myClanPersonId),
          SelfClaimOutcome.taken);
      expect(submitSelfClaim(b.state, oldPid), SelfClaimOutcome.same);

      // Chọn đúng mình: chỉ gửi yêu cầu, máy chủ chưa đổi.
      expect(submitSelfClaim(b.state, 'p_real'), SelfClaimOutcome.sent);
      await b.clanSync.flush();
      await _settle();
      expect(b.state.myClanPersonId, oldPid);
      final req = a.state.claimRequests.firstWhere((c) =>
          c.targetPersonId == 'p_real' &&
          c.status == ClaimRequestStatus.pending);
      expect(req.requesterAccountId, 'uid_B');

      // Quản trị duyệt: gắn tài khoản và xoá hồ sơ lẻ cũ.
      // Hồ sơ tự tạo lúc vào họ chỉ nằm trên máy B (thành viên không tạo
      // được người trên cây ở máy chủ) và đứng lẻ.
      expect(isStrayTreePerson(b.state.genealogy, oldPid), isTrue);
      expect(await a.remote.getDoc('clans/$cid/clanPersons', oldPid), isNull);
      a.state.approveClaimRequest(req.id);
      final before = clanPersonIdOfAccount(a.state, 'uid_B');
      expect(before, oldPid);
      await a.clanCloud.setMemberPersonId('uid_B', 'p_real');
      dropStrayOldPerson(a.state, before, 'p_real');
      await a.clanSync.flush();
      await _settle();

      expect(b.state.myClanPersonId, 'p_real');
      // B không còn thấy mình hai lần trên cây.
      expect(b.state.genealogy.findMember(oldPid), isNull);
      expect(b.state.genealogy.findMember('p_real'), isNotNull);
      expect(b.state.genealogy.egoMemberId, 'p_real');
      expect(await a.remote.getDoc('clans/$cid/clanPersons', 'p_real'),
          isNotNull);
    });

    test('người có cha mẹ hay con thì không coi là người lẻ', () async {
      final tree = a.state.genealogy;
      tree.addMember(const ClanMember(
        id: 'p_dad',
        name: 'Bố',
        relation: 'Bố',
        branch: 'Chi 1',
        generation: 2,
        side: 'PATERNAL',
      ));
      tree.addMember(const ClanMember(
        id: 'p_kid',
        name: 'Con',
        relation: 'Con',
        branch: 'Chi 1',
        generation: 3,
        side: 'PATERNAL',
        parentId: 'p_dad',
      ));
      tree.addMember(const ClanMember(
        id: 'p_alone',
        name: 'Người lẻ',
        relation: 'Thành viên',
        branch: '',
        generation: 3,
        side: 'PATERNAL',
      ));
      expect(isStrayTreePerson(tree, 'p_dad'), isFalse);
      expect(isStrayTreePerson(tree, 'p_kid'), isFalse);
      expect(isStrayTreePerson(tree, 'p_alone'), isTrue);
      expect(isStrayTreePerson(tree, 'p_missing'), isFalse);
    });
  });
}
