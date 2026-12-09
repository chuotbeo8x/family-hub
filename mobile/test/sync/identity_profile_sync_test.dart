import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_family_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/cloud/invite_redeem_client.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/cloud_member_info.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/widgets/hub_select.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:family_hub/features/hub/presentation/space_hub_screen.dart';
import 'package:family_hub/features/members/presentation/member_profile_screen.dart';
import 'package:family_hub/features/settings/presentation/settings_screen.dart';
import 'package:family_hub/features/today/presentation/today_screen.dart';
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
    required this.user,
    FakeAuthService? auth,
  }) : auth = auth ?? FakeAuthService();

  final String id;
  final MemoryBackend backend;
  final _Clock clock;
  final AuthUser user;
  final FakeAuthService auth;
  final store = MemoryKeyValueStore();
  late FamilyHubState state;
  late MemoryRemoteStore remote;
  late SyncEngine engine;
  late CloudFamilyService cloud;

  void initEmpty() {
    state = FamilyHubState(storage: store);
    _wire();
  }

  void createFresh({
    required String fullName,
    String nickname = '',
    PersonGender? gender,
    String birthDate = '',
    String phone = '',
    String province = '',
    String familyName = 'Nhà Thử',
  }) {
    state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(
      fullName: fullName,
      nickname: nickname,
      gender: gender,
      birthDate: birthDate,
      phone: phone,
      province: province,
      familyName: familyName,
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
    engine =
        SyncEngine(state: state, remote: remote, local: store, deviceId: id);
    cloud = CloudFamilyService(
      remote: remote,
      state: state,
      sync: engine,
      inviteClient: MemoryInviteRedeemClient(
        remote: remote,
        now: clock.call,
        deviceId: id,
      ),
      now: clock.call,
    );
  }

  CloudServices get services =>
      CloudServices(auth: auth, family: cloud, sync: engine);
}

Future<void> _settle() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Future<void> _pumpSettle(WidgetTester t) async {
  for (var i = 0; i < 40; i++) {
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
  late MemoryBackend backend;
  late _Clock clock;

  setUp(() {
    clock = _Clock();
    backend = MemoryBackend(clock: clock.call);
  });

  test(
      'tạo nhà với tên hồ sơ khác tên Google thì members/{uid}.name dùng tên hồ sơ (cả createFamily và joinWithCode)',
      () async {
    final a = _Device(
      'A',
      backend,
      clock,
      user: const AuthUser(
        uid: 'uid_google_a',
        email: 'a@gmail.com',
        displayName: 'Google Display A',
        providers: ['google.com'],
      ),
    )..createFresh(fullName: 'Nguyễn Hồ Sơ A', familyName: 'Nhà A');

    final b = _Device(
      'B',
      backend,
      clock,
      user: const AuthUser(
        uid: 'uid_google_b',
        email: 'b@gmail.com',
        displayName: 'Google Display B',
        providers: ['google.com'],
      ),
    )..createFresh(fullName: 'Trần Hồ Sơ B', familyName: 'Nhà B');

    addTearDown(() async {
      await a.engine.stop();
      await b.engine.stop();
    });

    final fid = await a.cloud.createFamily(a.user);
    await a.engine.flush();
    await _settle();

    final docA = await a.remote.getDoc('families/$fid/members', a.user.uid);
    expect(docA, isNotNull);
    expect(docA!['name'], 'Nguyễn Hồ Sơ A');

    final code = await a.cloud.createInviteCode();
    final joined = await b.cloud.joinWithCode(b.user, code);
    expect(joined, JoinResult.joined);
    await _settle();

    final docB = await b.remote.getDoc('families/$fid/members', b.user.uid);
    expect(docB, isNotNull);
    expect(docB!['name'], 'Trần Hồ Sơ B');
    expect(b.state.userProfile.fullName, 'Trần Hồ Sơ B');
  });

  test(
      'sửa hồ sơ (tên, tên gọi, giới tính, ngày sinh, SĐT, tỉnh) cập nhật đồng thời PersonRecord, SpaceMember, cây gia phả và members/{uid}.name trên server (quản trị, thành viên thường, và chỉ sửa mỗi tên)',
      () async {
    final admin = _Device(
      'A',
      backend,
      clock,
      user: const AuthUser(
        uid: 'uid_admin',
        email: 'admin@gmail.com',
        displayName: 'Admin Google',
        providers: ['google.com'],
      ),
    )..createFresh(
        fullName: 'Nguyễn Văn Quản',
        nickname: 'Quản',
        gender: PersonGender.male,
        birthDate: '01/01/1980',
        phone: '0901111111',
        province: 'Hà Nội',
      );

    final member = _Device(
      'B',
      backend,
      clock,
      user: const AuthUser(
        uid: 'uid_member',
        email: 'member@gmail.com',
        displayName: 'Member Google',
        providers: ['google.com'],
      ),
    )..createFresh(
        fullName: 'Lê Thị Thành',
        nickname: 'Thành',
        gender: PersonGender.female,
        birthDate: '02/02/1992',
        phone: '0902222222',
        province: 'Hải Phòng',
      );

    final senior = _Device(
      'S',
      backend,
      clock,
      user: const AuthUser(
        uid: 'uid_senior',
        email: 'senior@gmail.com',
        displayName: 'Senior Google',
        providers: ['google.com'],
      ),
    )..createFresh(fullName: 'Bà Nội Cũ');

    addTearDown(() async {
      await admin.engine.stop();
      await member.engine.stop();
      await senior.engine.stop();
    });

    final fid = await admin.cloud.createFamily(admin.user);
    await admin.engine.flush();
    await _settle();

    final code = await admin.cloud.createInviteCode();
    await member.cloud.joinWithCode(member.user, code);
    await senior.cloud.joinWithCode(senior.user, code);
    await admin.remote.apply([
      UpsertOp('families/$fid/members', senior.user.uid, {'level': 'senior'},
          merge: true),
    ], deviceId: 'server');
    await _settle();

    // 1. Quản trị sửa toàn bộ hồ sơ
    final adminPid = admin.state.myPersonId;
    admin.state.updateUserProfile(admin.state.userProfile.copyWith(
      fullName: 'Nguyễn Văn Trị Mới',
      nickname: 'Anh Trị',
      gender: PersonGender.male,
      birthDate: '15/09/1982',
      phone: '0988999000',
      province: 'Đà Nẵng',
    ));
    await admin.engine.flush();
    await _settle();

    final adminPerson = admin.state.personForId(adminPid)!;
    expect(adminPerson.fullName, 'Nguyễn Văn Trị Mới');
    expect(adminPerson.nickname, 'Anh Trị');
    expect(adminPerson.gender, PersonGender.male);
    expect(adminPerson.birthDate, '15/09/1982');
    expect(adminPerson.birthYear, 1982);
    expect(adminPerson.phone, '0988999000');
    expect(adminPerson.province, 'Đà Nẵng');

    final adminSpaceMember = admin.state
        .spaceSettings(AppSpace.family)
        .members
        .firstWhere((m) => m.effectivePersonId == adminPid);
    expect(adminSpaceMember.name, 'Nguyễn Văn Trị Mới');
    expect(adminSpaceMember.phone, '0988999000');
    expect(adminSpaceMember.province, 'Đà Nẵng');
    expect(adminSpaceMember.birthDate, '15/09/1982');

    final adminTreeNode = admin.state.genealogy.findMember(adminPid)!;
    expect(adminTreeNode.name, 'Nguyễn Văn Trị Mới');
    expect(adminTreeNode.gender, 'male');
    expect(adminTreeNode.phone, '0988999000');
    expect(adminTreeNode.province, 'Đà Nẵng');
    expect(adminTreeNode.birthDate, '15/09/1982');
    expect(adminTreeNode.birthYear, 1982);

    final serverAdminMember =
        await admin.remote.getDoc('families/$fid/members', admin.user.uid);
    expect(serverAdminMember!['name'], 'Nguyễn Văn Trị Mới');

    // Quản trị chỉ sửa mỗi tên mà không đổi bản ghi family nào khác
    admin.state.updateUserProfile(
      admin.state.userProfile.copyWith(fullName: 'Nguyễn Trị Tên Hai'),
    );
    await admin.engine.flush();
    await _settle();
    final serverAdminMember2 =
        await admin.remote.getDoc('families/$fid/members', admin.user.uid);
    expect(serverAdminMember2!['name'], 'Nguyễn Trị Tên Hai');

    // 2. Thành viên thường sửa hồ sơ -> cập nhật PersonRecord, SpaceMember,
    //    cây gia phả (nếu có), và đẩy lên members/{uid}.name + persons; máy quản trị thấy ngay.
    final memberPid = member.state.myPersonId;
    member.state.genealogy.addMember(ClanMember(
      id: memberPid,
      name: 'Lê Thị Thành',
      relation: 'Vợ',
      branch: 'Chi chính',
      generation: 2,
      isAlive: true,
    ));
    member.state.updateUserProfile(member.state.userProfile.copyWith(
      fullName: 'Lê Thị Viên Mới',
      nickname: 'Cô Viên',
      gender: PersonGender.female,
      birthDate: '20/11/1993',
      phone: '0977666555',
      province: 'Cần Thơ',
    ));
    await member.engine.flush();
    await _settle();

    final memberPerson = member.state.personForId(memberPid)!;
    expect(memberPerson.fullName, 'Lê Thị Viên Mới');
    expect(memberPerson.nickname, 'Cô Viên');
    expect(memberPerson.gender, PersonGender.female);
    expect(memberPerson.birthDate, '20/11/1993');
    expect(memberPerson.birthYear, 1993);
    expect(memberPerson.phone, '0977666555');
    expect(memberPerson.province, 'Cần Thơ');

    final memberTree = member.state.genealogy.findMember(memberPid)!;
    expect(memberTree.name, 'Lê Thị Viên Mới');
    expect(memberTree.gender, 'female');
    expect(memberTree.phone, '0977666555');
    expect(memberTree.province, 'Cần Thơ');
    expect(memberTree.birthDate, '20/11/1993');
    expect(memberTree.birthYear, 1993);

    final serverMemberDoc =
        await member.remote.getDoc('families/$fid/members', member.user.uid);
    expect(serverMemberDoc!['name'], 'Lê Thị Viên Mới');

    // Máy quản trị nhận tên mới + thông tin mới ngay
    final adminSeesMember = admin.state
        .spaceSettings(AppSpace.family)
        .members
        .firstWhere((m) => m.effectivePersonId == memberPid);
    expect(adminSeesMember.name, 'Lê Thị Viên Mới');
    expect(adminSeesMember.phone, '0977666555');
    expect(adminSeesMember.province, 'Cần Thơ');

    // 3. Ông bà (senior - không ghi được persons hay spaceSettings, ops.isEmpty)
    //    chỉ sửa tên vẫn đẩy members/{uid}.name lên server.
    senior.state.bindCloudIdentity(
      uid: senior.user.uid,
      personId: senior.state.myPersonId,
      level: SpaceAccessLevel.viewer,
      familyId: fid,
      cloudLevel: 'senior',
    );
    senior.state.updateUserProfile(
      senior.state.userProfile.copyWith(fullName: 'Bà Nội Tên Mới'),
    );
    await senior.engine.flush();
    await _settle();
    final serverSeniorDoc =
        await senior.remote.getDoc('families/$fid/members', senior.user.uid);
    expect(serverSeniorDoc!['name'], 'Bà Nội Tên Mới');
  });

  test(
      'đăng nhập máy thứ hai cùng tài khoản thì myPersonId, claimedPersonId, linkedGenealogyMemberId và fm_self khớp cloudPersonId và hồ sơ tự nạp đúng người đó từ server',
      () async {
    final phone1 = _Device(
      'P1',
      backend,
      clock,
      user: const AuthUser(
        uid: 'uid_same',
        email: 'same@gmail.com',
        displayName: 'Google Same',
        providers: ['google.com'],
      ),
    )..createFresh(
        fullName: 'Phạm Văn Nhất',
        nickname: 'Anh Nhất',
        gender: PersonGender.male,
        birthDate: '10/10/1985',
        phone: '0912345678',
        province: 'Huế',
        familyName: 'Nhà Nhất',
      );

    final phone2Empty = _Device(
      'P2',
      backend,
      clock,
      user: const AuthUser(
        uid: 'uid_same',
        email: 'same@gmail.com',
        displayName: 'Google Same',
        providers: ['google.com'],
      ),
    )..initEmpty();

    final phone3WithLocalBook = _Device(
      'P3',
      backend,
      clock,
      user: const AuthUser(
        uid: 'uid_same',
        email: 'same@gmail.com',
        displayName: 'Google Same',
        providers: ['google.com'],
      ),
    )..createFresh(fullName: 'Tên Nháp Máy 3', familyName: 'Nhà Nháp');

    addTearDown(() async {
      await phone1.engine.stop();
      await phone2Empty.engine.stop();
      await phone3WithLocalBook.engine.stop();
    });

    await phone1.cloud.createFamily(phone1.user);
    await phone1.engine.flush();
    await _settle();

    final cloudPid = phone1.state.myPersonId;
    expect(cloudPid, isNotEmpty);

    // Máy 2 trắng tinh đăng nhập cùng tài khoản
    expect(await phone2Empty.cloud.resumeFamily(phone2Empty.user), isTrue);
    await _settle();

    expect(phone2Empty.state.myPersonId, cloudPid);
    expect(phone2Empty.state.authAccount.cloudPersonId, cloudPid);
    expect(phone2Empty.state.authAccount.claimedPersonId, cloudPid);
    expect(phone2Empty.state.userProfile.linkedGenealogyMemberId, cloudPid);
    expect(phone2Empty.state.userProfile.fullName, 'Phạm Văn Nhất');
    expect(phone2Empty.state.userProfile.nickname, 'Anh Nhất');
    expect(phone2Empty.state.userProfile.gender, PersonGender.male);
    expect(phone2Empty.state.userProfile.birthDate, '10/10/1985');
    expect(phone2Empty.state.userProfile.phone, '0912345678');
    expect(phone2Empty.state.userProfile.province, 'Huế');
    expect(phone2Empty.state.currentUserProvince, 'Huế');

    // Máy 3 có sẵn fm_self cũ đăng nhập cùng tài khoản -> fm_self khớp cloudPersonId
    expect(await phone3WithLocalBook.cloud.resumeFamily(phone3WithLocalBook.user),
        isTrue);
    await _settle();

    expect(phone3WithLocalBook.state.myPersonId, cloudPid);
    expect(phone3WithLocalBook.state.authAccount.claimedPersonId, cloudPid);
    expect(phone3WithLocalBook.state.userProfile.linkedGenealogyMemberId,
        cloudPid);
    final fmSelf = phone3WithLocalBook.state
        .spaceSettings(AppSpace.family)
        .members
        .where((m) => m.id == 'fm_self')
        .firstOrNull;
    if (fmSelf != null) {
      expect(fmSelf.effectivePersonId, cloudPid);
    }
    expect(phone3WithLocalBook.state.userProfile.fullName, 'Phạm Văn Nhất');
    expect(phone3WithLocalBook.state.userProfile.province, 'Huế');
  });

  test(
      'linkMyGenealogyMember chỉ nối id sang người khác, không chép tên/SĐT/ngày sinh/tỉnh của tôi sang người đó, và người cũ bỏ đánh dấu claimed',
      () async {
    final s = FamilyHubState.sample();
    // Tôi ban đầu là m5 (Nguyễn Hùng)
    expect(s.myPersonId, 'm5');
    expect(s.personForId('m5')!.lifecycleStatus, PersonLifecycleStatus.claimed);
    expect(s.personForId('m4')!.lifecycleStatus, PersonLifecycleStatus.managed);

    final m4Before = s.personForId('m4')!;
    final m4TreeBefore = s.genealogy.findMember('m4')!;
    final profileBefore = s.userProfile;

    s.linkMyGenealogyMember('m4');

    expect(s.userProfile.linkedGenealogyMemberId, 'm4');
    expect(s.authAccount.claimedPersonId, 'm4');
    expect(s.myPersonId, 'm4');
    expect(s.genealogy.egoMemberId, 'm4');

    // Người cũ (m5) bỏ đánh dấu claimed và clear claimedByAccountId
    final m5After = s.personForId('m5')!;
    expect(m5After.lifecycleStatus, PersonLifecycleStatus.managed);
    expect(m5After.claimedByAccountId, isNull);
    expect(m5After.fullName, 'Nguyễn Hùng');

    // Người mới (m4) giữ nguyên toàn bộ thông tin cá nhân của họ
    final m4After = s.personForId('m4')!;
    expect(m4After.lifecycleStatus, PersonLifecycleStatus.claimed);
    expect(m4After.claimedByAccountId, s.authAccount.id);
    expect(m4After.fullName, m4Before.fullName);
    expect(m4After.phone, m4Before.phone);
    expect(m4After.birthDate, m4Before.birthDate);
    expect(m4After.birthYear, m4Before.birthYear);
    expect(m4After.province, m4Before.province);
    expect(m4After.fullName, isNot(profileBefore.fullName));

    final m4TreeAfter = s.genealogy.findMember('m4')!;
    expect(m4TreeAfter.name, m4TreeBefore.name);
    expect(m4TreeAfter.phone, m4TreeBefore.phone);
    expect(m4TreeAfter.province, m4TreeBefore.province);
  });

  test(
      '_rebuildPersonRegistry không ghi đè người "tôi" và không tự điền "Hà Nội"; currentUserProvince trả "" khi chưa có tỉnh',
      () async {
    final store = MemoryKeyValueStore();
    final s = FamilyHubState(storage: store);
    s.completeOnboardingCreateNew(
      fullName: 'Trần Không Tỉnh',
      familyName: 'Nhà Trống',
    );

    expect(s.userProfile.province, '');
    expect(s.userProfile.gender, isNull);
    expect(s.currentUserProvince, '');
    expect(s.personForId(s.myPersonId)?.province, '');

    // Đổi trực tiếp PersonRecord rồi lưu / mở lại: _rebuildPersonRegistry không được ghi đè
    final pid = s.myPersonId;
    s.syncPersonFields(
      personId: pid,
      fullName: 'Tên Trong Registry',
      province: '',
      allowEmptyProvince: true,
    );
    await s.flushPersistence();

    final reopened = FamilyHubState(storage: store);
    await reopened.loadFromStorage();
    expect(reopened.currentUserProvince, '');
    expect(reopened.personForId(pid)?.province, '');
    expect(reopened.personForId(pid)?.fullName, 'Tên Trong Registry');

    // Khi có tree nhưng person chưa có trong _persons -> vẫn không điền 'Hà Nội'
    final s2 = FamilyHubState();
    s2.completeOnboardingCreateNew(fullName: 'Lê A', familyName: 'Nhà A');
    expect(s2.currentUserProvince, '');
    s2.genealogy.addMember(const ClanMember(
      id: 'p_other',
      name: 'Bác Hai',
      relation: 'Bác',
      branch: 'Chi 1',
      generation: 1,
    ));
    expect(s2.currentUserProvince, '');
    expect(s2.personForId(s2.myPersonId)?.province, '');
  });

  testWidgets(
      'người không phải quản trị mở MemberProfileScreen của mình thấy nút Sửa, sửa tên/SĐT/tỉnh được (cập nhật sang userProfile + persons + members/{uid}.name) nhưng không đổi được quyền hay xoá mình',
      (t) async {
    final admin = _Device(
      'A',
      backend,
      clock,
      user: const AuthUser(
        uid: 'uid_admin',
        email: 'admin@gmail.com',
        displayName: 'Admin',
        providers: ['google.com'],
      ),
    )..createFresh(fullName: 'Quản Trị', familyName: 'Nhà Chung');

    final member = _Device(
      'B',
      backend,
      clock,
      user: const AuthUser(
        uid: 'uid_member',
        email: 'member@gmail.com',
        displayName: 'Member',
        providers: ['google.com'],
      ),
    )..createFresh(fullName: 'Thành Viên A', familyName: 'Nhà B');

    addTearDown(() async {
      await _awaitFuture(t, admin.engine.stop());
      await _awaitFuture(t, member.engine.stop());
    });

    final fid = await _awaitFuture(t, admin.cloud.createFamily(admin.user));
    await _awaitFuture(t, admin.engine.flush());
    final code = await _awaitFuture(t, admin.cloud.createInviteCode());
    await _awaitFuture(t, member.cloud.joinWithCode(member.user, code));
    await _pumpSettle(t);

    expect(member.state.canManageMembers(AppSpace.family), isFalse);
    final myPid = member.state.myPersonId;

    await t.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));

    await t.pumpWidget(
      CloudScope(
        services: member.services,
        child: FamilyHubScope(
          state: member.state,
          child: MaterialApp(
            home: MemberProfileScreen(personId: myPid),
          ),
        ),
      ),
    );
    await _pumpSettle(t);

    // Thành viên thường thấy nút Sửa cho chính mình
    expect(find.text('Hồ sơ của bạn'), findsOneWidget);
    expect(find.text('Sửa'), findsOneWidget);

    await t.tap(find.text('Sửa'));
    await _pumpSettle(t);

    // Không xoá mình và không đổi được quyền
    expect(find.text('Xoá thành viên này'), findsNothing);
    expect(find.text('Chỉ quản trị viên được đổi cấp quyền và giao nhiệm vụ.'),
        findsOneWidget);

    final levelField = t.widget<HubSelectField<SpaceAccessLevel>>(
      find.byType(HubSelectField<SpaceAccessLevel>),
    );
    expect(levelField.enabled, isFalse);

    // Thử chạm vào Cấp quyền: sheet không mở
    await t.tap(find.text('Cấp quyền trong không gian'));
    await _pumpSettle(t);
    expect(find.text('Chọn cấp quyền (Gia đình)'), findsNothing);

    // Sửa họ tên và SĐT
    await t.enterText(
      find.widgetWithText(TextField, 'Họ và tên'),
      'Thành Viên Tự Sửa',
    );
    await t.enterText(
      find.widgetWithText(TextField, 'Số điện thoại (tuỳ chọn)'),
      '0933444555',
    );

    // Chọn tỉnh
    await t.ensureVisible(find.text('Chọn tỉnh, thành phố'));
    await _pumpSettle(t);
    await t.tap(find.text('Chọn tỉnh, thành phố'));
    await _pumpSettle(t);
    await t.enterText(find.widgetWithText(TextField, 'Tìm'), 'Đà Nẵng');
    await _pumpSettle(t);
    await t.tap(find.text('Đà Nẵng').last);
    await _pumpSettle(t);

    await t.tap(find.text('Lưu'));
    await _pumpSettle(t);

    // Sau khi lưu, quay lại MemberProfileScreen thấy tên & tỉnh mới ngay
    expect(find.text('Thành Viên Tự Sửa'), findsWidgets);
    expect(find.text('Đà Nẵng'), findsOneWidget);

    await _awaitFuture(t, member.engine.flush());
    await _pumpSettle(t);

    expect(member.state.userProfile.fullName, 'Thành Viên Tự Sửa');
    expect(member.state.userProfile.phone, '0933444555');
    expect(member.state.userProfile.province, 'Đà Nẵng');

    final p = member.state.personForId(myPid)!;
    expect(p.fullName, 'Thành Viên Tự Sửa');
    expect(p.phone, '0933444555');
    expect(p.province, 'Đà Nẵng');

    final serverMember = await _awaitFuture(
      t,
      member.remote.getDoc('families/$fid/members', member.user.uid),
    );
    expect(serverMember!['name'], 'Thành Viên Tự Sửa');
    expect(serverMember['level'], 'member');

    // Gọi trực tiếp updateSpaceMember để nâng quyền vẫn bị chặn
    final mySpaceMember = member.state
        .spaceSettings(AppSpace.family)
        .members
        .firstWhere((m) => m.effectivePersonId == myPid);
    expect(
      member.state.updateSpaceMember(
        AppSpace.family,
        mySpaceMember.copyWith(accessLevel: SpaceAccessLevel.admin),
      ),
      isFalse,
    );
  });

  testWidgets(
      'TodayScreen khi chưa có tỉnh và chưa bật vị trí thì không tự hiện "Hà Nội"',
      (t) async {
    final s = FamilyHubState()
      ..completeOnboardingCreateNew(
        fullName: 'Trần Không Tỉnh',
        familyName: 'Nhà Trống',
      );
    await t.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));

    await t.pumpWidget(
      FamilyHubScope(
        state: s,
        child: const MaterialApp(
          home: Scaffold(body: TodayScreen()),
        ),
      ),
    );
    await _pumpSettle(t);

    expect(s.currentWeatherPlace, '');
    expect(find.textContaining('Hà Nội'), findsNothing);
    expect(find.textContaining('Chào buổi'), findsOneWidget);
  });

  testWidgets(
      'Cài đặt -> Cá nhân: Sửa hồ sơ có Giới tính + Tỉnh + Email readOnly khi đã đăng nhập Firebase; Tôi trên cây gia phả gọi linkMyGenealogyMember và hiện chú thích khi cây rỗng',
      (t) async {
    final fakeAuth = FakeAuthService();
    final user = await fakeAuth.registerWithEmail(
      'linh@example.com',
      'secret123',
      displayName: 'Linh Firebase',
    );
    final d = _Device(
      'L',
      backend,
      clock,
      user: user,
      auth: fakeAuth,
    )..createFresh(
        fullName: 'Trần Thùy Linh',
        familyName: 'Nhà Linh',
      );
    d.state.syncFromFirebaseUser(user);
    // Xoá cây để kiểm trạng thái cây trống trước
    d.state.genealogy.loadFromJson(const {
      'egoMemberId': '',
      'members': <Map<String, dynamic>>[],
      'edges': <Map<String, dynamic>>[],
    });

    await t.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));

    await t.pumpWidget(
      CloudScope(
        services: d.services,
        child: FamilyHubScope(
          state: d.state,
          child: const MaterialApp(
            home: SettingsScreen(initialTab: 1),
          ),
        ),
      ),
    );
    await _pumpSettle(t);

    // Cây gia phả rỗng -> hiện chú thích nhẹ thay vì dropdown rỗng
    expect(find.text('Chưa có thành viên trên cây gia phả.'), findsOneWidget);
    expect(find.text('Tôi trên cây gia phả'), findsNothing);

    // Thêm 2 thành viên vào cây -> hiện picker "Tôi trên cây gia phả"
    d.state.genealogy.addMember(const ClanMember(
      id: 'g_1',
      name: 'Cụ Nguyễn',
      relation: 'Cụ',
      branch: 'Chi chính',
      generation: 1,
      phone: '0900111222',
    ));
    d.state.genealogy.addMember(const ClanMember(
      id: 'g_2',
      name: 'Nguyễn Linh',
      relation: 'Cháu',
      branch: 'Chi chính',
      generation: 2,
      phone: '0900333444',
    ));
    await _pumpSettle(t);

    expect(find.text('Tôi trên cây gia phả'), findsOneWidget);
    await t.tap(find.text('Chạm để chọn...'));
    await _pumpSettle(t);
    await t.tap(find.text('Nguyễn Linh').last);
    await _pumpSettle(t);

    expect(d.state.userProfile.linkedGenealogyMemberId, 'g_2');
    // linkMyGenealogyMember không ghi đè tên/SĐT của người trên cây bằng hồ sơ của tôi
    expect(d.state.genealogy.findMember('g_2')?.name, 'Nguyễn Linh');
    expect(d.state.genealogy.findMember('g_2')?.phone, '0900333444');

    // Mở Sửa hồ sơ
    await t.tap(find.byTooltip('Sửa hồ sơ'));
    await _pumpSettle(t);

    final emailField = t.widget<TextField>(
      find.widgetWithText(TextField, 'Email'),
    );
    expect(emailField.enabled, isFalse);
    expect(emailField.readOnly, isTrue);

    await t.tap(find.text('Nữ'));
    await _pumpSettle(t);
    await t.tap(find.text('Chọn tỉnh, thành phố'));
    await _pumpSettle(t);
    await t.enterText(find.widgetWithText(TextField, 'Tìm'), 'Huế');
    await _pumpSettle(t);
    await t.tap(find.text('Huế').last);
    await _pumpSettle(t);

    await t.tap(find.text('Lưu hồ sơ'));
    await _pumpSettle(t);

    expect(d.state.userProfile.gender, PersonGender.female);
    expect(d.state.userProfile.province, 'Huế');
    expect(d.state.userProfile.email, 'linh@example.com');
    expect(d.state.personForId(d.state.myPersonId)?.gender, PersonGender.female);
    expect(d.state.personForId(d.state.myPersonId)?.province, 'Huế');

    // Mở MemberProfileScreen thấy dòng Giới tính ("Nữ") và Nơi ở ("Huế")
    await t.pumpWidget(
      CloudScope(
        services: d.services,
        child: FamilyHubScope(
          state: d.state,
          child: MaterialApp(
            home: MemberProfileScreen(personId: d.state.myPersonId),
          ),
        ),
      ),
    );
    await _pumpSettle(t);
    expect(find.text('Nữ'), findsOneWidget);
    expect(find.text('Giới tính'), findsOneWidget);
    expect(find.text('Huế'), findsOneWidget);

    await _awaitFuture(t, d.engine.stop());
  });

  test(
      'T3-M4 (i): senior đổi tên đẩy lên members/{uid}.name -> máy thứ hai hoặc mở lại máy cũ giữ tên mới dù persons trên server còn tên cũ',
      () async {
    final admin = _Device(
      'A',
      backend,
      clock,
      user: const AuthUser(
        uid: 'uid_admin_s',
        email: 'admin@gmail.com',
        displayName: 'Admin',
        providers: ['google.com'],
      ),
    )..createFresh(fullName: 'Quản Trị', familyName: 'Nhà Chung');

    const seniorUser = AuthUser(
      uid: 'uid_senior_s',
      email: 'senior@gmail.com',
      displayName: 'Bà Google',
      providers: ['google.com'],
    );
    final senior1 = _Device('S1', backend, clock, user: seniorUser)
      ..createFresh(fullName: 'Bà Nội Cũ');
    final senior2Fresh = _Device('S2', backend, clock, user: seniorUser)
      ..initEmpty();
    final senior3Synced = _Device('S3', backend, clock, user: seniorUser)
      ..initEmpty();

    addTearDown(() async {
      await admin.engine.stop();
      await senior1.engine.stop();
      await senior2Fresh.engine.stop();
      await senior3Synced.engine.stop();
    });

    final fid = await admin.cloud.createFamily(admin.user);
    await admin.engine.flush();
    final code = await admin.cloud.createInviteCode();
    await senior1.cloud.joinWithCode(seniorUser, code);
    await senior1.engine.flush();
    await _settle();

    // Tạm dừng admin để server persons vẫn giữ 'Bà Nội Cũ'
    await admin.engine.stop();
    await admin.remote.apply([
      UpsertOp('families/$fid/members', seniorUser.uid, {'level': 'senior'},
          merge: true),
    ], deviceId: 'server');

    // Máy 3 đã từng đồng bộ lúc tên còn là 'Bà Nội Cũ'
    await senior3Synced.cloud.resumeFamily(seniorUser);
    await _settle();
    expect(senior3Synced.state.userProfile.fullName, 'Bà Nội Cũ');
    await senior3Synced.engine.stop();
    await senior3Synced.state.flushPersistence();

    // Máy 1 thành senior, đổi tên -> đẩy members/{uid}.name = 'Bà Nội Tên Mới'
    senior1.state.bindCloudIdentity(
      uid: seniorUser.uid,
      personId: senior1.state.myPersonId,
      level: SpaceAccessLevel.viewer,
      familyId: fid,
      cloudLevel: 'senior',
    );
    senior1.state.updateUserProfile(
      senior1.state.userProfile.copyWith(fullName: 'Bà Nội Tên Mới'),
    );
    await senior1.engine.flush();
    await _settle();

    final serverMember =
        await senior1.remote.getDoc('families/$fid/members', seniorUser.uid);
    expect(serverMember!['name'], 'Bà Nội Tên Mới');
    final seniorPid = senior1.state.myPersonId;

    // 1. Máy 1 đóng và mở lại -> không bị persons cũ ghi đè, không đẩy lại tên cũ
    await senior1.engine.stop();
    await senior1.state.flushPersistence();
    await senior1.reopen();
    await senior1.engine.start(familyId: fid);
    await _settle();

    expect(senior1.state.userProfile.fullName, 'Bà Nội Tên Mới');
    expect(senior1.state.authAccount.displayName, 'Bà Nội Tên Mới');
    expect(senior1.state.personForId(seniorPid)?.fullName, 'Bà Nội Tên Mới');
    expect(
      senior1.state
          .spaceSettings(AppSpace.family)
          .members
          .firstWhere((m) => m.effectivePersonId == seniorPid)
          .name,
      'Bà Nội Tên Mới',
    );

    // 2. Máy 2 trắng tinh đăng nhập cùng tài khoản senior -> giữ tên mới từ members/{uid}.name
    expect(await senior2Fresh.cloud.resumeFamily(seniorUser), isTrue);
    await _settle();

    expect(senior2Fresh.state.userProfile.fullName, 'Bà Nội Tên Mới');
    expect(senior2Fresh.state.authAccount.displayName, 'Bà Nội Tên Mới');
    expect(
        senior2Fresh.state.personForId(seniorPid)?.fullName, 'Bà Nội Tên Mới');
    expect(
      senior2Fresh.state
          .spaceSettings(AppSpace.family)
          .members
          .firstWhere((m) => m.effectivePersonId == seniorPid)
          .name,
      'Bà Nội Tên Mới',
    );
    final serverMemberAfter2 =
        await senior2Fresh.remote.getDoc('families/$fid/members', seniorUser.uid);
    expect(serverMemberAfter2!['name'], 'Bà Nội Tên Mới');

    // 3. Máy 3 đã từng đồng bộ từ trước -> mở lại cũng nhận tên mới từ members/{uid}.name
    await senior3Synced.reopen();
    await senior3Synced.engine.start(familyId: fid);
    await _settle();

    expect(senior3Synced.state.userProfile.fullName, 'Bà Nội Tên Mới');
    expect(senior3Synced.state.authAccount.displayName, 'Bà Nội Tên Mới');
    expect(senior3Synced.state.personForId(seniorPid)?.fullName,
        'Bà Nội Tên Mới');
    expect(
      senior3Synced.state
          .spaceSettings(AppSpace.family)
          .members
          .firstWhere((m) => m.effectivePersonId == seniorPid)
          .name,
      'Bà Nội Tên Mới',
    );
    final serverMemberAfter3 = await senior3Synced.remote
        .getDoc('families/$fid/members', seniorUser.uid);
    expect(serverMemberAfter3!['name'], 'Bà Nội Tên Mới');
  });

  test(
      'T3-M4 (ii): senior đổi tên lúc mất mạng rồi mở lại app khi có mạng -> giữ tên mới và đẩy lên members/{uid}.name',
      () async {
    final admin = _Device(
      'A',
      backend,
      clock,
      user: const AuthUser(
        uid: 'uid_admin_off',
        email: 'admin@gmail.com',
        displayName: 'Admin',
        providers: ['google.com'],
      ),
    )..createFresh(fullName: 'Quản Trị', familyName: 'Nhà Chung');

    const seniorUser = AuthUser(
      uid: 'uid_senior_off',
      email: 'senior@gmail.com',
      displayName: 'Bà Google',
      providers: ['google.com'],
    );
    final senior = _Device('S_OFF', backend, clock, user: seniorUser)
      ..createFresh(fullName: 'Bà Nội Cũ');

    addTearDown(() async {
      await admin.engine.stop();
      await senior.engine.stop();
    });

    final fid = await admin.cloud.createFamily(admin.user);
    await admin.engine.flush();
    final code = await admin.cloud.createInviteCode();
    await senior.cloud.joinWithCode(seniorUser, code);
    await senior.engine.flush();
    await _settle();

    await admin.engine.stop();
    await admin.remote.apply([
      UpsertOp('families/$fid/members', seniorUser.uid, {'level': 'senior'},
          merge: true),
    ], deviceId: 'server');
    senior.state.bindCloudIdentity(
      uid: seniorUser.uid,
      personId: senior.state.myPersonId,
      level: SpaceAccessLevel.viewer,
      familyId: fid,
      cloudLevel: 'senior',
    );
    await senior.engine.stop();
    await senior.engine.start(familyId: fid);
    await _settle();

    // Mất mạng, đóng đồng bộ rồi sửa tên trên máy senior
    await senior.engine.stop();
    senior.state.updateUserProfile(
      senior.state.userProfile.copyWith(fullName: 'Bà Đổi Tên Offline'),
    );
    await senior.state.flushPersistence();

    // Khởi động lại app khi có mạng
    final seniorPid = senior.state.myPersonId;
    await senior.reopen();
    await senior.engine.start(familyId: fid);
    await senior.engine.flush();
    await _settle();

    expect(senior.state.userProfile.fullName, 'Bà Đổi Tên Offline');
    expect(senior.state.authAccount.displayName, 'Bà Đổi Tên Offline');
    expect(senior.state.personForId(seniorPid)?.fullName, 'Bà Đổi Tên Offline');
    expect(
      senior.state
          .spaceSettings(AppSpace.family)
          .members
          .firstWhere((m) => m.effectivePersonId == seniorPid)
          .name,
      'Bà Đổi Tên Offline',
    );
    final serverMember =
        await senior.remote.getDoc('families/$fid/members', seniorUser.uid);
    expect(serverMember!['name'], 'Bà Đổi Tên Offline');
  });

  test(
      'T3-M4 (iii): admin nhận applyCloudMembers của senior thì cập nhật _persons[pid].fullName và đồng bộ persons lên server không lặp vô hạn',
      () async {
    final admin = _Device(
      'A',
      backend,
      clock,
      user: const AuthUser(
        uid: 'uid_admin_m',
        email: 'admin@gmail.com',
        displayName: 'Admin',
        providers: ['google.com'],
      ),
    )..createFresh(fullName: 'Quản Trị', familyName: 'Nhà Chung');

    const seniorUser = AuthUser(
      uid: 'uid_senior_m',
      email: 'senior@gmail.com',
      displayName: 'Bà Google',
      providers: ['google.com'],
    );
    final senior = _Device('S_M', backend, clock, user: seniorUser)
      ..createFresh(fullName: 'Bà Nội Cũ');

    addTearDown(() async {
      await admin.engine.stop();
      await senior.engine.stop();
    });

    final fid = await admin.cloud.createFamily(admin.user);
    await admin.engine.flush();
    final code = await admin.cloud.createInviteCode();
    await senior.cloud.joinWithCode(seniorUser, code);
    await _settle();
    final seniorPid = senior.state.myPersonId;

    await admin.remote.apply([
      UpsertOp('families/$fid/members', seniorUser.uid, {'level': 'senior'},
          merge: true),
    ], deviceId: 'server');
    await _settle();

    // Senior đổi tên -> server members/{uid}.name cập nhật
    senior.state.bindCloudIdentity(
      uid: seniorUser.uid,
      personId: seniorPid,
      level: SpaceAccessLevel.viewer,
      familyId: fid,
      cloudLevel: 'senior',
    );
    senior.state.updateUserProfile(
      senior.state.userProfile.copyWith(fullName: 'Bà Nội Đã Đồng Bộ'),
    );
    await senior.engine.flush();
    await _settle();

    // Admin nhận cập nhật qua _onMembers -> applyCloudMembers -> cập nhật PersonRecord và đẩy persons
    await admin.engine.flush();
    await _settle();

    expect(admin.state.personForId(seniorPid)?.fullName, 'Bà Nội Đã Đồng Bộ');
    final serverPerson =
        await admin.remote.getDoc('families/$fid/persons', seniorPid);
    expect(serverPerson, isNotNull);
    expect(serverPerson!['fullName'], 'Bà Nội Đã Đồng Bộ');

    // Gọi lại applyCloudMembers lần nữa với cùng danh sách: không lặp / không notify thừa
    var notifyCount = 0;
    admin.state.addListener(() => notifyCount++);
    admin.state.applyCloudMembers([
      CloudMemberInfo(
        uid: admin.user.uid,
        personId: admin.state.myPersonId,
        name: admin.state.userProfile.fullName,
        level: 'admin',
      ),
      CloudMemberInfo(
        uid: seniorUser.uid,
        personId: seniorPid,
        name: 'Bà Nội Đã Đồng Bộ',
        level: 'senior',
      ),
    ]);
    expect(notifyCount, 0);
  });

  test(
      'T3-M2: updateUserProfile giữ nguyên PersonRecord.gender khi userProfile.gender == null',
      () {
    final s = FamilyHubState();
    addTearDown(s.dispose);
    s.completeOnboardingCreateNew(
      fullName: 'Trần Thị Hoa',
      familyName: 'Nhà Hoa',
    );
    final pid = s.myPersonId;
    s.syncPersonFields(personId: pid, gender: PersonGender.female);
    expect(s.userProfile.gender, isNull);
    expect(s.personForId(pid)?.gender, PersonGender.female);

    // Bật công tắc riêng tư (không truyền gender mới)
    s.updateUserProfile(
      s.userProfile.copyWith(sharePhoneWithClan: true),
    );

    expect(s.personForId(pid)?.gender, PersonGender.female);
  });

  testWidgets(
      'T3-M5: thành viên Dòng họ không phải quản trị tự sửa mình không đổi được "Chức danh trong họ"',
      (t) async {
    final s = FamilyHubState.sample();
    addTearDown(s.dispose);
    // cm2 là thành viên Dòng họ không phải quản trị (Quản trị là cm1 / cm3)
    s.setActingMember('cm2');
    expect(s.canAssignRoles(AppSpace.clan), isFalse);
    final cm2 = s.spaceSettings(AppSpace.clan).members.firstWhere((m) => m.id == 'cm2');
    expect(s.traditionalTitleOf(cm2.effectivePersonId), isEmpty);

    // Gọi trực tiếp setTraditionalTitle bị chặn
    s.setTraditionalTitle(cm2.effectivePersonId, 'Trưởng họ');
    expect(s.traditionalTitleOf(cm2.effectivePersonId), isEmpty);

    await t.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      FamilyHubScope(
        state: s,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => FilledButton(
                onPressed: () => showSpaceMemberEditor(
                  ctx,
                  s,
                  AppSpace.clan,
                  existing: cm2,
                ),
                child: const Text('Mở form'),
              ),
            ),
          ),
        ),
      ),
    );
    await _pumpSettle(t);
    await t.tap(find.text('Mở form'));
    await _pumpSettle(t);

    final titleChips = t.widget<HubChoiceChips<String>>(
      find.byWidgetPredicate(
        (w) => w is HubChoiceChips<String> && w.label == 'Chức danh trong họ',
      ),
    );
    expect(titleChips.onChanged, isNull);

    // Thử chạm vào 'Trưởng họ' rồi Lưu -> không thể tự phong Trưởng họ
    await t.ensureVisible(find.text('Trưởng họ'));
    await _pumpSettle(t);
    await t.tap(find.text('Trưởng họ'));
    await _pumpSettle(t);
    await t.tap(find.text('Lưu'));
    await _pumpSettle(t);

    expect(s.traditionalTitleOf(cm2.effectivePersonId), isEmpty);
    expect(s.traditionalTitleOf('m4'), 'Trưởng họ');
  });

  testWidgets(
      'T3-M3: Settings Tab 2, SpaceHub Family tab và showSpaceMemberEditor ưu tiên đọc từ PersonRecord khi spaceSettings còn dữ liệu cũ',
      (t) async {
    final s = FamilyHubState();
    addTearDown(s.dispose);
    s.completeOnboardingCreateNew(
      fullName: 'Quản Trị',
      familyName: 'Nhà Chung',
    );
    s.addSpaceMember(
      AppSpace.family,
      const SpaceMember(
        id: 'mem_stale',
        personId: 'p_stale',
        name: 'Tên Cũ Trong Space',
        relation: 'Em',
        role: 'Thành viên',
        phone: '0900000001',
        province: 'Hà Nội',
        birthDate: '01/01/1990',
      ),
    );
    // Cập nhật trực tiếp PersonRecord qua JSON rồi mô phỏng spaceSettings còn bản cũ từ server
    s.applyRemoteJson({
      'persons': [
        for (final p in s.toJson()['persons'] as List)
          if (p['id'] == 'p_stale')
            {
              ...Map<String, dynamic>.from(p as Map),
              'fullName': 'Tên Mới Trong PersonRecord',
              'phone': '0988777666',
              'province': 'Đà Nẵng',
              'birthDate': '15/08/1992',
            }
          else
            p,
      ],
    });
    final famJson = Map<String, dynamic>.from(
        (s.toJson()['spaceSettings'] as Map)['family'] as Map);
    famJson['members'] = [
      for (final m in famJson['members'] as List)
        if (m['id'] == 'mem_stale')
          {
            ...Map<String, dynamic>.from(m as Map),
            'name': 'Tên Cũ Trong Space',
            'phone': '0900000001',
            'province': 'Hà Nội',
            'birthDate': '01/01/1990',
          }
        else
          m,
    ];
    s.applyRemoteJson({
      'spaceSettings': {
        ...Map<String, dynamic>.from(s.toJson()['spaceSettings'] as Map),
        'family': famJson,
      },
    });

    await t.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));

    // 1. SpaceHub Family tab
    s.setSpace(AppSpace.family);
    await t.pumpWidget(
      FamilyHubScope(
        state: s,
        child: const MaterialApp(
          home: Scaffold(body: SpaceHubScreen()),
        ),
      ),
    );
    await _pumpSettle(t);
    expect(find.text('Tên Mới Trong PersonRecord'), findsOneWidget);
    expect(find.text('Tên Cũ Trong Space'), findsNothing);

    // 2. Settings Tab 2
    await t.pumpWidget(
      FamilyHubScope(
        state: s,
        child: const MaterialApp(
          home: SettingsScreen(initialTab: 2, initialSpace: AppSpace.family),
        ),
      ),
    );
    await _pumpSettle(t);
    expect(find.text('Tên Mới Trong PersonRecord'), findsOneWidget);
    expect(find.text('Tên Cũ Trong Space'), findsNothing);
    expect(find.textContaining('0988777666'), findsOneWidget);

    // 3. showSpaceMemberEditor lấy giá trị khởi tạo từ PersonRecord
    final staleMem = s
        .spaceSettings(AppSpace.family)
        .members
        .firstWhere((m) => m.id == 'mem_stale');
    await t.pumpWidget(
      FamilyHubScope(
        state: s,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => FilledButton(
                onPressed: () => showSpaceMemberEditor(
                  ctx,
                  s,
                  AppSpace.family,
                  existing: staleMem,
                ),
                child: const Text('Sửa thành viên'),
              ),
            ),
          ),
        ),
      ),
    );
    await _pumpSettle(t);
    await t.tap(find.text('Sửa thành viên'));
    await _pumpSettle(t);

    expect(
      t.widget<TextField>(find.widgetWithText(TextField, 'Họ và tên')).controller!.text,
      'Tên Mới Trong PersonRecord',
    );
    expect(
      t.widget<TextField>(find.widgetWithText(TextField, 'Số điện thoại (tuỳ chọn)')).controller!.text,
      '0988777666',
    );
    expect(find.text('15/08/1992'), findsOneWidget);
    expect(find.text('Đà Nẵng'), findsOneWidget);
  });
}
