/// Nhà trên server: tạo nhà, mã mời, vào nhà, rời nhà, đăng xuất.
///
/// Dữ liệu trên server:
/// - `families/{fid}`: `{name, createdBy, createdAt}`
/// - `families/{fid}/members/{uid}`: `{personId, name, level, joinedAt}`;
///   người vào bằng mã mời có thêm `inviteCode` (luật Firestore kiểm mã qua
///   trường này)
/// - `invites/{code}`: `{familyId, createdBy, expiresAt, expiresAtMs,
///   maxUses, uses}`; `expiresAtMs` (mili giây) để luật Firestore so hạn
/// - `users/{uid}`: `{familyId}`: nhà của tài khoản, để vào lại sau khi
///   đăng xuất hoặc trên máy mới.
library;

import 'dart:math';

import 'package:flutter/foundation.dart';

import '../auth/auth_service.dart';
import '../state/app_state.dart';
import '../sync/cloud_member_info.dart';
import '../sync/remote_store.dart';
import '../sync/sync_engine.dart';
import 'invite_redeem_client.dart';
import 'space_membership_client.dart';

export 'invite_redeem_client.dart' show JoinResult;

/// Giới hạn cho mỗi bước cần mạng khi đăng xuất: quá thì bỏ qua.
const cloudSignOutStepLimit = Duration(seconds: 8);

class ActiveInviteCode {
  const ActiveInviteCode({
    required this.familyId,
    required this.code,
    required this.expiresAt,
    this.presetLevel = 'member',
    this.targetPersonId,
    this.targetName,
  });

  final String familyId;
  final String code;
  final DateTime expiresAt;
  final String presetLevel;
  final String? targetPersonId;
  final String? targetName;
}

/// Nhà của một tài khoản trên server: mã nhà, bản ghi thành viên và tên nhà.
class FamilyMembership {
  const FamilyMembership(
    this.familyId,
    this.member, {
    this.familyName = 'Gia đình',
  });
  final String familyId;
  final Map<String, dynamic> member;
  final String familyName;
}

/// Kết quả chi tiết khi vào nhà bằng mã mời.
class JoinOutcome {
  const JoinOutcome(
    this.result, {
    this.familyName = 'Gia đình',
    this.memberCount = 0,
  });
  final JoinResult result;
  final String familyName;
  final int memberCount;
}

/// Chữ dùng cho mã mời: bỏ 0 O 1 I cho khỏi nhầm.
const inviteCodeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const inviteCodeLength = 6;

const _idAlphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';

class CloudFamilyService {
  CloudFamilyService({
    required RemoteStore remote,
    required FamilyHubState state,
    required SyncEngine sync,
    InviteRedeemClient? inviteClient,
    SpaceMembershipClient? membershipClient,
    DateTime Function()? now,
    Random? random,
  })  : _remote = remote,
        _state = state,
        _sync = sync,
        _now = now ?? DateTime.now,
        _random = random ?? Random.secure(),
        _inviteClient = inviteClient ??
            MemoryInviteRedeemClient(
              remote: remote,
              now: now ?? DateTime.now,
              deviceId: sync.deviceId,
            ),
        _membershipClient = membershipClient ??
            MemorySpaceMembershipClient(
              remote: remote,
              deviceId: sync.deviceId,
            );

  final RemoteStore _remote;
  final FamilyHubState _state;
  final SyncEngine _sync;
  final InviteRedeemClient _inviteClient;
  final SpaceMembershipClient _membershipClient;
  final DateTime Function() _now;
  final Random _random;

  /// Đang tạo, vào, vào lại hoặc rời nhà.
  bool _busy = false;
  final ValueNotifier<ActiveInviteCode?> _activeInvite = ValueNotifier(null);

  ValueListenable<ActiveInviteCode?> get activeInviteListenable =>
      _activeInvite;

  ActiveInviteCode? get activeInvite {
    final inv = _activeInvite.value;
    final fid = _state.cloudFamilyId;
    if (inv == null ||
        fid == null ||
        inv.familyId != fid ||
        inv.expiresAt.isBefore(_now())) {
      return null;
    }
    return inv;
  }

  static const _families = 'families';
  static const _invites = 'invites';
  static const _users = 'users';
  static String _members(String fid) => 'families/$fid/members';

  String _nowIso() => _now().toUtc().toIso8601String();

  String _pick(String alphabet, int n) => String.fromCharCodes([
        for (var i = 0; i < n; i++)
          alphabet.codeUnitAt(_random.nextInt(alphabet.length)),
      ]);

  String _memberNameOf(AuthUser user, {String? overrideName}) {
    final override = overrideName?.trim() ?? '';
    if (override.isNotEmpty) return override;
    final profileName = _state.userProfile.fullName.trim();
    if (profileName.isNotEmpty) return profileName;
    final fbName = user.displayName?.trim() ?? '';
    if (fbName.isNotEmpty) return fbName;
    return user.email ?? '';
  }

  /// Người của chủ tài khoản trên máy (không phải người đang xem thử).
  String _resolveMyPersonId() {
    final existing = _state.myPersonId;
    if (existing.isNotEmpty) return existing;
    return 'p_self_${_now().microsecondsSinceEpoch}';
  }

  /// Mỗi lúc chỉ một việc tạo/vào/rời nhà; việc thứ hai ném [StateError].
  Future<T> _exclusive<T>(Future<T> Function() run) async {
    if (_busy) throw StateError('Đang xử lý một yêu cầu khác');
    _busy = true;
    try {
      return await run();
    } finally {
      _busy = false;
    }
  }

  /// Máy đang dùng thử: phải thoát dùng thử trước khi tạo nhà, vào nhà hay
  /// vào lại nhà trên server.
  bool get hasSampleData => _state.isExploreMode;

  /// Uid tài khoản cloud đang gắn trên máy (null nếu chưa đăng nhập/gắn).
  String? get currentUidOrNull => _state.authAccount.cloudUid;

  /// Bật đồng bộ. Lỗi thì máy vẫn gắn nhà; trạng thái đồng bộ báo lỗi để
  /// màn hình mời thử lại.
  Future<void> _startSync(String fid) async {
    try {
      await _sync.start(familyId: fid);
    } catch (_) {}
  }

  /// Bỏ dữ liệu Gia đình đang có trên máy, gắn tài khoản, nhận dữ liệu nhà.
  Future<void> _enter(
    AuthUser user,
    String fid, {
    required String personId,
    required String level,
    String? memberName,
  }) async {
    _activeInvite.value = null;
    await _sync.stop();
    _state.clearFamilyData();
    _state.bindCloudIdentity(
      uid: user.uid,
      personId: personId,
      level: FamilyHubState.accessLevelOfCloud(level),
      familyId: fid,
      cloudLevel: level,
      memberName: memberName,
    );
    _state.syncFromFirebaseUser(user);
    _state.setCloudSessionExpired(false);
    final media = _state.mediaService;
    if (media != null && !_state.isExploreMode) {
      await _state.promoteLocalMediaForBoundSpaces(media);
    }
    await _startSync(fid);
  }

  static String _levelOf(Object? raw) =>
      raw == 'admin' || raw == 'senior' ? raw as String : 'member';

  /// Tạo nhà mới với mình là quản trị, rồi gửi dữ liệu Gia đình đang có lên.
  /// Trả mã nhà.
  ///
  /// Ném [StateError] khi đang dùng thử, khi đã ở trong một nhà, hoặc khi
  /// đang xử lý việc khác.
  Future<String> createFamily(AuthUser user, {String? displayName}) =>
      _exclusive(() async {
        if (_state.isExploreMode) {
          throw StateError('Đang dùng thử: không tạo nhà trên server');
        }
        if (_state.isCloudBound) {
          throw StateError('Đã ở trong một nhà');
        }
        final fid = 'f_${_pick(_idAlphabet, 20)}';
        final at = _nowIso();
        final personId = _resolveMyPersonId();
        final name = _memberNameOf(user, overrideName: displayName);
        await _remote.apply([
          UpsertOp(_families, fid, {
            'name': _state.spaceSettings(AppSpace.family).name,
            'createdBy': user.uid,
            'createdAt': at,
          }),
          UpsertOp(_members(fid), user.uid, {
            'personId': personId,
            'name': name,
            'level': 'admin',
            'joinedAt': at,
          }),
          UpsertOp(_users, user.uid, {'familyId': fid}, merge: true),
        ], deviceId: _sync.deviceId);
        _state.bindCloudIdentity(
          uid: user.uid,
          personId: personId,
          level: SpaceAccessLevel.admin,
          familyId: fid,
          memberName: name,
        );
        _state.syncFromFirebaseUser(user);
        _state.setCloudSessionExpired(false);
        final media = _state.mediaService;
        if (media != null && !_state.isExploreMode) {
          await _state.promoteLocalMediaForBoundSpaces(media);
        }
        await _startSync(fid);
        return fid;
      });

  /// Tạo mã mời vào nhà đang ở. Chỉ quản trị của nhà mới tạo được.
  Future<String> createInviteCode({
    Duration ttl = const Duration(days: 7),
    int maxUses = 10,
    String presetLevel = 'member',
    String? targetPersonId,
    String? targetName,
  }) async {
    final fid = _state.cloudFamilyId;
    final uid = _state.authAccount.cloudUid;
    if (fid == null || uid == null) {
      throw StateError('Chưa ở trong nhà nào');
    }
    if (_state.authAccount.cloudLevel != 'admin') {
      throw StateError('Chỉ quản trị mới tạo được mã mời');
    }
    if (presetLevel != 'member' && presetLevel != 'senior') {
      throw ArgumentError.value(
        presetLevel,
        'presetLevel',
        'Chỉ hỗ trợ member hoặc senior',
      );
    }
    final cleanTargetId = targetPersonId?.trim() ?? '';
    final cleanTargetName = targetName?.trim() ?? '';
    final expiresAt = _now().add(ttl).toUtc();
    final payload = <String, dynamic>{
      'familyId': fid,
      'createdBy': uid,
      'expiresAt': expiresAt.toIso8601String(),
      'expiresAtMs': expiresAt.millisecondsSinceEpoch,
      // Mã Thành viên gắn sẵn hồ sơ chỉ dành cho một người (L-006).
      'maxUses':
          presetLevel == 'member' && cleanTargetId.isNotEmpty ? 1 : maxUses,
      'uses': 0,
      'presetLevel': presetLevel,
      if (cleanTargetId.isNotEmpty) 'targetPersonId': cleanTargetId,
      if (cleanTargetName.isNotEmpty) 'targetName': cleanTargetName,
    };
    String? code;
    for (var i = 0; i < 8 && code == null; i++) {
      final candidate = _pick(inviteCodeAlphabet, inviteCodeLength);
      try {
        await _remote.apply([
          UpsertOp(_invites, candidate, payload),
        ], deviceId: _sync.deviceId);
        code = candidate;
      } on RemotePermissionException {
        if (i == 7) rethrow;
      }
    }
    if (code == null) throw StateError('Không tạo được mã mời');
    _activeInvite.value = ActiveInviteCode(
      familyId: fid,
      code: code,
      expiresAt: _now().add(ttl),
      presetLevel: presetLevel,
      targetPersonId: cleanTargetId.isEmpty ? null : cleanTargetId,
      targetName: cleanTargetName.isEmpty ? null : cleanTargetName,
    );
    return code;
  }

  /// Vào nhà bằng mã mời. Khi vào được: dữ liệu Gia đình đang có trên máy
  /// bị bỏ (không gửi lên), rồi nhận dữ liệu của nhà. Đã là thành viên mà
  /// máy chưa gắn nhà (máy mới, cài lại) thì vào lại nhà đó và trả
  /// [JoinResult.alreadyMember].
  ///
  /// Mất mạng thì ném [RemoteOfflineException] và máy giữ nguyên.
  /// Xem trước mã mời gia đình trước khi vào (L-006). Không ghi gì.
  Future<FamilyInvitePreview> previewInvite(AuthUser user, String code) async {
    final c = code.trim().toUpperCase();
    if (c.isEmpty || c.contains('/')) {
      return const FamilyInvitePreview(status: InvitePreviewStatus.notFound);
    }
    return _inviteClient.previewFamilyInvite(user: user, code: c);
  }

  Future<JoinResult> joinWithCode(
    AuthUser user,
    String code, {
    String? displayName,
  }) async =>
      (await joinWithCodeDetails(user, code, displayName: displayName)).result;

  /// Vào nhà bằng mã mời và trả kèm tên nhà cùng số thành viên trên server.
  Future<JoinOutcome> joinWithCodeDetails(
    AuthUser user,
    String code, {
    String? displayName,
  }) =>
      _exclusive(() async {
        _checkCanEnter();
        final c = code.trim().toUpperCase();
        if (c.isEmpty || c.contains('/')) {
          return const JoinOutcome(JoinResult.notFound);
        }
        final fallbackPersonId = _resolveMyPersonId();
        final name = _memberNameOf(user, overrideName: displayName);
        final res = await _inviteClient.redeemFamilyInvite(
          user: user,
          code: c,
          fallbackPersonId: fallbackPersonId,
          displayName: name,
        );
        if (res.result == JoinResult.notFound ||
            res.result == JoinResult.expired ||
            res.result == JoinResult.used) {
          return JoinOutcome(res.result);
        }
        final fid = res.familyId;
        if (fid == null || fid.isEmpty) {
          return const JoinOutcome(JoinResult.notFound);
        }
        if (res.result == JoinResult.alreadyMember) {
          if (!_state.isCloudBound) {
            _checkCanEnter();
            await _enter(
              user,
              fid,
              personId: (res.personId != null && res.personId!.isNotEmpty)
                  ? res.personId!
                  : fallbackPersonId,
              level: _levelOf(res.level),
              memberName: res.memberName ?? name,
            );
          } else if (_state.cloudFamilyId != fid) {
            throw const InviteCallFailureException(
              'Tài khoản đang ở một gia đình khác. Hãy rời nhà đó trước.',
              code: 'failed-precondition',
            );
          }
          return JoinOutcome(
            JoinResult.alreadyMember,
            familyName: res.familyName,
            memberCount: res.memberCount,
          );
        }
        _checkCanEnter();
        if (_state.isCloudBound) {
          throw const InviteCallFailureException(
            'Tài khoản đang ở một gia đình khác. Hãy rời nhà đó trước.',
            code: 'failed-precondition',
          );
        }
        final personId = (res.personId != null && res.personId!.isNotEmpty)
            ? res.personId!
            : fallbackPersonId;
        final memberName =
            (res.memberName != null && res.memberName!.trim().isNotEmpty)
                ? res.memberName!.trim()
                : name;
        await _enter(
          user,
          fid,
          personId: personId,
          level: _levelOf(res.level),
          memberName: memberName,
        );
        return JoinOutcome(
          JoinResult.joined,
          familyName: res.familyName,
          memberCount: res.memberCount,
        );
      });

  /// Ghép "Máy của ông bà" bằng mã mời cấp `senior` (không cần mật khẩu):
  /// kiểm tra mã qua Cloud Function -> nhận Custom Token -> đăng nhập ->
  /// bật Chế độ Người cao tuổi, hoàn tất màn chào và đồng bộ dữ liệu nhà.
  Future<JoinOutcome> joinAsSeniorWithCode(
    AuthService auth,
    String code,
  ) =>
      _exclusive(() async {
        _checkCanEnter();
        if (_state.isAnyCloudBound) {
          throw const InviteCallFailureException(
            'Máy đang gắn tài khoản khác. Hãy đăng xuất trước khi ghép máy Ông/Bà.',
            code: 'failed-precondition',
          );
        }
        final c = code.trim().toUpperCase();
        if (c.isEmpty || c.contains('/')) {
          return const JoinOutcome(JoinResult.notFound);
        }
        final res = await _inviteClient.redeemSeniorInvite(code: c);
        switch (res.status) {
          case SeniorInviteStatus.notFound:
            return const JoinOutcome(JoinResult.notFound);
          case SeniorInviteStatus.expired:
            return const JoinOutcome(JoinResult.expired);
          case SeniorInviteStatus.used:
            return const JoinOutcome(JoinResult.used);
          case SeniorInviteStatus.notSeniorInvite:
            throw const InviteCallFailureException(
              'Mã này không phải mã ghép máy Ông/Bà. Bấm Bắt đầu rồi chọn Tôi có mã mời.',
              code: 'failed-precondition',
            );
          case SeniorInviteStatus.joined:
            break;
        }
        final fid = res.familyId;
        final token = res.customToken;
        if (fid == null || fid.isEmpty || token == null || token.isEmpty) {
          throw const InviteCallFailureException(
            'Máy chủ trả về dữ liệu ghép máy không hợp lệ. Thử lại sau.',
            code: 'internal',
          );
        }
        final user = await auth.signInWithCustomToken(token);
        final personId = (res.personId != null && res.personId!.isNotEmpty)
            ? res.personId!
            : 'p_senior_${_now().microsecondsSinceEpoch}';
        final memberName =
            (res.memberName != null && res.memberName!.trim().isNotEmpty)
                ? res.memberName!.trim()
                : 'Ông Bà';
        _activeInvite.value = null;
        await _sync.stop();
        _state.clearFamilyData();
        _state.enterSeniorFromCloudInvite(
          uid: user.uid,
          personId: personId,
          familyId: fid,
          memberName: memberName,
        );
        _state.syncFromFirebaseUser(user);
        _state.setCloudSessionExpired(false);
        await _startSync(fid);
        return JoinOutcome(
          JoinResult.joined,
          familyName: res.familyName,
        );
      });

  void _checkCanEnter() {
    if (_state.isExploreMode) {
      throw StateError('Đang dùng thử: không vào nhà trên server');
    }
  }

  String _personIdOf(Map<String, dynamic> member) {
    final p = member['personId'];
    return p is String && p.isNotEmpty ? p : _resolveMyPersonId();
  }

  /// Máy đang có bản ghi Gia đình (vào một nhà trên server sẽ thay hết).
  bool get hasLocalFamilyData => _state.hasFamilyRecords;

  /// Tra nhà của tài khoản trên server, không đổi gì trên máy. null: tài
  /// khoản chưa ở nhà nào.
  Future<FamilyMembership?> findFamily(AuthUser user) async {
    final pointer = await _remote.getDoc(_users, user.uid);
    final fid = pointer?['familyId'];
    if (fid is! String || fid.isEmpty) return null;
    final member = await _remote.getDoc(_members(fid), user.uid);
    if (member == null) return null;
    var familyName = 'Gia đình';
    try {
      final fam = await _remote.getDoc(_families, fid);
      final rawName = fam?['name'];
      if (rawName is String && rawName.trim().isNotEmpty) {
        familyName = rawName.trim();
      }
    } catch (_) {}
    return FamilyMembership(fid, member, familyName: familyName);
  }

  /// Vào nhà đã tra được bằng [findFamily]: dữ liệu Gia đình trên máy bị
  /// thay bằng dữ liệu của nhà.
  Future<void> enterFamily(AuthUser user, FamilyMembership found) =>
      _exclusive(() => _enterFound(user, found));

  Future<void> _enterFound(AuthUser user, FamilyMembership found) async {
    if (_state.isCloudBound) {
      if (_state.cloudFamilyId != found.familyId) {
        throw StateError('Đang ở một nhà khác: rời nhà đó trước');
      }
      return;
    }
    _checkCanEnter();
    await _enter(
      user,
      found.familyId,
      personId: _personIdOf(found.member),
      level: _levelOf(found.member['level']),
      memberName: found.member['name'] as String?,
    );
  }

  /// Vào lại nhà của tài khoản (sau khi đăng xuất, hoặc trên máy mới).
  /// false: tài khoản chưa ở nhà nào.
  Future<bool> resumeFamily(AuthUser user) => _exclusive(() async {
        final found = await findFamily(user);
        if (found == null) return false;
        await _enterFound(user, found);
        return true;
      });

  AuthUser _currentAuthUser(String uid) => AuthUser(
        uid: uid,
        email:
            _state.authAccount.email.isEmpty ? null : _state.authAccount.email,
        displayName: _state.authAccount.displayName.isEmpty
            ? null
            : _state.authAccount.displayName,
      );

  /// Đọc danh sách thành viên tươi từ server (không qua bộ nhớ đệm).
  Future<List<CloudMemberInfo>> fetchServerMembers() async {
    final fid = _state.cloudFamilyId;
    if (fid == null) {
      throw StateError('Chưa ở trong nhà nào');
    }
    final docs = await _remote.fetchAll(_members(fid), serverOnly: true);
    final result = <CloudMemberInfo>[];
    for (final e in docs.entries) {
      final data = Map<String, dynamic>.from(e.value)
        ..remove('_by')
        ..remove('_at');
      final info = CloudMemberInfo.fromDoc(e.key, data);
      if (info != null) result.add(info);
    }
    return result;
  }

  /// Đọc tên nhà trên server theo thứ tự ưu tiên giống Cloud Function
  /// (`spaceSettings/value` -> `families/{fid}.name`). Khi [requireOnline] bật:
  /// đẩy nốt thay đổi chưa gửi (không nuốt lỗi mất mạng), đọc trực tiếp bản
  /// server và ném lỗi mạng nếu không tới được server.
  Future<String?> fetchServerSpaceName({bool requireOnline = false}) async {
    final fid = _state.cloudFamilyId;
    if (fid == null) return null;
    try {
      if (requireOnline) {
        await _flushStrict();
      }
      final settingsDocs = await _remote.fetchAll(
        'families/$fid/spaceSettings',
        serverOnly: requireOnline,
      );
      final settingsDoc = settingsDocs['value'];
      if (settingsDoc != null) {
        final direct = settingsDoc['name'];
        if (direct is String && direct.trim().isNotEmpty) {
          return direct.trim();
        }
        final wrapped = settingsDoc['value'];
        if (wrapped is Map) {
          final nested = wrapped['name'];
          if (nested is String && nested.trim().isNotEmpty) {
            return nested.trim();
          }
        }
      }
      final Map<String, dynamic>? famDoc;
      if (_remote case final ServerReadableRemoteStore readable
          when requireOnline) {
        famDoc = await readable.getDocServerOnly(_families, fid);
      } else {
        famDoc = await _remote.getDoc(_families, fid);
      }
      final famName = famDoc?['name'];
      if (famName is String && famName.trim().isNotEmpty) {
        return famName.trim();
      }
    } catch (_) {
      if (requireOnline) rethrow;
    }
    return null;
  }

  /// Rời nhà: gửi nốt thay đổi chưa gửi, bỏ mình khỏi nhà trên server (kèm
  /// trao quyền quản lý cho [successorUid] nếu cần), rồi dọn dữ liệu Gia đình
  /// trên máy (giữ lại Cá nhân, Két, Dòng họ, hồ sơ và phiên Firebase).
  Future<void> leaveFamily({String? successorUid}) => _exclusive(() async {
        final fid = _state.cloudFamilyId;
        final uid = _state.authAccount.cloudUid;
        if (fid == null || uid == null) {
          throw StateError('Chưa ở trong nhà nào');
        }
        await _flush();
        await _membershipClient.leaveFamily(
          user: _currentAuthUser(uid),
          familyId: fid,
          successorUid: successorUid,
        );
        await _clearLocal(fid);
      });

  /// Xoá vĩnh viễn nhà trên server khi chỉ còn mình là quản trị và đã nhập
  /// đúng [confirmName], rồi dọn dữ liệu Gia đình trên máy.
  Future<void> deleteFamily({required String confirmName}) =>
      _exclusive(() async {
        final fid = _state.cloudFamilyId;
        final uid = _state.authAccount.cloudUid;
        if (fid == null || uid == null) {
          throw StateError('Chưa ở trong nhà nào');
        }
        await _membershipClient.deleteFamily(
          user: _currentAuthUser(uid),
          familyId: fid,
          confirmName: confirmName,
        );
        await _clearLocal(fid);
      });

  /// Gửi nốt thay đổi chưa gửi (lỗi thì bỏ qua), dừng đồng bộ, quên shadow
  /// của nhà, rồi xoá sạch mọi dữ liệu tài khoản trên máy (nhà, hồ sơ, cây,
  /// Cá nhân, Két). Không xoá gì trên server. Việc đăng xuất Firebase do bên
  /// gọi làm (AuthService.signOut).
  Future<void> signOutAndClear() async {
    _activeInvite.value = null;
    // Gửi nốt thay đổi nếu kịp; mất mạng thì không giữ người dùng lại.
    await _flush().timeout(cloudSignOutStepLimit, onTimeout: () {});
    final fid = _state.cloudFamilyId;
    await _sync.stop();
    if (fid != null) await _sync.forgetShadow(fid);
    await _state.clearAllAccountData();
  }

  Future<void> _flush() async {
    try {
      await _sync.flush();
    } catch (_) {}
  }

  Future<void> _flushStrict() async {
    await _sync.flush();
    if (_sync.spaceId != null && _sync.status.value == SyncStatus.offline) {
      throw const RemoteOfflineException();
    }
    if (_sync.spaceId != null &&
        _sync.status.value == SyncStatus.error &&
        _sync.lastError is RemoteOfflineException) {
      throw _sync.lastError!;
    }
  }

  Future<void> _clearLocal(String? fid) async {
    _activeInvite.value = null;
    await _sync.stop();
    var clearedMedia = false;
    if (fid != null) {
      await _sync.forgetShadow(fid);
      if (fid.isNotEmpty) {
        final media = _state.mediaService;
        if (media != null) {
          await media.clearLocalCacheForSpace('family', fid);
          clearedMedia = true;
        }
      }
    }
    _state.clearFamilyData(clearMediaCache: !clearedMedia);
    _state.unbindCloudIdentity();
    await _state.flushPersistence();
  }
}
