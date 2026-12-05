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
import '../sync/remote_store.dart';
import '../sync/sync_engine.dart';

typedef ActiveInviteCode = ({String familyId, String code, DateTime expiresAt});

enum JoinResult { joined, notFound, expired, used, alreadyMember }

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
    DateTime Function()? now,
    Random? random,
  })  : _remote = remote,
        _state = state,
        _sync = sync,
        _now = now ?? DateTime.now,
        _random = random ?? Random.secure();

  final RemoteStore _remote;
  final FamilyHubState _state;
  final SyncEngine _sync;
  final DateTime Function() _now;
  final Random _random;

  /// Đang tạo, vào, vào lại hoặc rời nhà.
  bool _busy = false;
  final ValueNotifier<ActiveInviteCode?> _activeInvite = ValueNotifier(null);

  ValueListenable<ActiveInviteCode?> get activeInviteListenable => _activeInvite;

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
        await _startSync(fid);
        return fid;
      });

  /// Tạo mã mời vào nhà đang ở. Chỉ quản trị của nhà mới tạo được.
  Future<String> createInviteCode({
    Duration ttl = const Duration(days: 7),
    int maxUses = 10,
  }) async {
    final fid = _state.cloudFamilyId;
    final uid = _state.authAccount.cloudUid;
    if (fid == null || uid == null) {
      throw StateError('Chưa ở trong nhà nào');
    }
    if (_state.authAccount.cloudLevel != 'admin') {
      throw StateError('Chỉ quản trị mới tạo được mã mời');
    }
    String? code;
    for (var i = 0; i < 20 && code == null; i++) {
      final c = _pick(inviteCodeAlphabet, inviteCodeLength);
      if (await _remote.getDoc(_invites, c) == null) code = c;
    }
    if (code == null) throw StateError('Không tạo được mã mời');
    final expiresAt = _now().add(ttl).toUtc();
    await _remote.apply([
      UpsertOp(_invites, code, {
        'familyId': fid,
        'createdBy': uid,
        'expiresAt': expiresAt.toIso8601String(),
        'expiresAtMs': expiresAt.millisecondsSinceEpoch,
        'maxUses': maxUses,
        'uses': 0,
      }),
    ], deviceId: _sync.deviceId);
    _activeInvite.value = (
      familyId: fid,
      code: code,
      expiresAt: _now().add(ttl),
    );
    return code;
  }

  /// Vào nhà bằng mã mời. Khi vào được: dữ liệu Gia đình đang có trên máy
  /// bị bỏ (không gửi lên), rồi nhận dữ liệu của nhà. Đã là thành viên mà
  /// máy chưa gắn nhà (máy mới, cài lại) thì vào lại nhà đó và trả
  /// [JoinResult.alreadyMember].
  ///
  /// Mất mạng thì ném [RemoteOfflineException] và máy giữ nguyên.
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
        final c = code.trim().toUpperCase();
        if (c.isEmpty || c.contains('/')) {
          return const JoinOutcome(JoinResult.notFound);
        }
        final invite = await _remote.getDoc(_invites, c);
        final fid = invite?['familyId'];
        if (invite == null || fid is! String || fid.isEmpty) {
          return const JoinOutcome(JoinResult.notFound);
        }
        final member = await _remote.getDoc(_members(fid), user.uid);
        if (member != null) {
          if (!_state.isCloudBound) {
            _checkCanEnter();
            await _enter(
              user,
              fid,
              personId: _personIdOf(member),
              level: _levelOf(member['level']),
              memberName: member['name'] as String?,
            );
          }
          final summary = await _readFamilySummary(fid);
          return JoinOutcome(
            JoinResult.alreadyMember,
            familyName: summary.name,
            memberCount: summary.memberCount,
          );
        }
        final expiresAt = DateTime.tryParse('${invite['expiresAt']}');
        if (expiresAt == null || expiresAt.isBefore(_now())) {
          return const JoinOutcome(JoinResult.expired);
        }
        final uses = invite['uses'];
        final maxUses = invite['maxUses'];
        if (uses is! num || maxUses is! num || uses >= maxUses) {
          return const JoinOutcome(JoinResult.used);
        }
        _checkCanEnter();
        if (_state.isCloudBound) {
          throw StateError('Đang ở một nhà khác: rời nhà đó trước');
        }
        final personId = _resolveMyPersonId();
        final name = _memberNameOf(user, overrideName: displayName);
        await _remote.apply([
          IncrementOp(_invites, c, 'uses', 1),
          UpsertOp(_members(fid), user.uid, {
            'personId': personId,
            'name': name,
            'level': 'member',
            'joinedAt': _nowIso(),
            'inviteCode': c,
          }),
          UpsertOp(_users, user.uid, {'familyId': fid}, merge: true),
        ], deviceId: _sync.deviceId);
        await _enter(
          user,
          fid,
          personId: personId,
          level: 'member',
          memberName: name,
        );
        final summary = await _readFamilySummary(fid);
        return JoinOutcome(
          JoinResult.joined,
          familyName: summary.name,
          memberCount: summary.memberCount,
        );
      });

  Future<({String name, int memberCount})> _readFamilySummary(String fid) async {
    var name = 'Gia đình';
    var memberCount = _state.spaceSettings(AppSpace.family).members.length;
    try {
      final fam = await _remote.getDoc(_families, fid);
      final rawName = fam?['name'];
      if (rawName is String && rawName.trim().isNotEmpty) {
        name = rawName.trim();
      }
    } catch (_) {}
    try {
      final members = await _remote.fetchAll(_members(fid));
      if (members.isNotEmpty) {
        memberCount = members.length;
      }
    } catch (_) {}
    return (name: name, memberCount: memberCount);
  }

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

  /// Rời nhà: gửi nốt thay đổi chưa gửi, bỏ mình khỏi nhà trên server, rồi
  /// dọn dữ liệu Gia đình trên máy (giữ lại Cá nhân, Két, hồ sơ và phiên
  /// Firebase).
  ///
  /// Mất mạng: với Firestore (có lưu tạm offline) lệnh rời nhà được xếp
  /// hàng, quá 8 giây thì coi như đã gửi và máy vẫn được dọn; Firestore tự
  /// gửi khi có mạng. Chỉ khi kho nem [RemoteOfflineException] ngay (ví dụ
  /// MemoryRemoteStore.offline) thì lỗi được ném ra và máy giữ nguyên.
  Future<void> leaveFamily() => _exclusive(() async {
        final fid = _state.cloudFamilyId;
        final uid = _state.authAccount.cloudUid;
        if (fid == null || uid == null) {
          throw StateError('Chưa ở trong nhà nào');
        }
        await _flush();
        var keepUserDoc = _state.isClanCloudBound;
        if (!keepUserDoc) {
          final userDoc = await _remote.getDoc(_users, uid);
          final cid = userDoc?['clanId'];
          keepUserDoc = cid is String && cid.isNotEmpty;
        }
        await _remote.apply([
          DeleteOp(_members(fid), uid),
          if (keepUserDoc)
            UpsertOp(_users, uid, const {'familyId': null}, merge: true)
          else
            DeleteOp(_users, uid),
        ], deviceId: _sync.deviceId);
        await _clearLocal(fid);
      });

  /// Gửi nốt thay đổi chưa gửi (lỗi thì bỏ qua), dừng đồng bộ, quên shadow
  /// của nhà, rồi xoá sạch mọi dữ liệu tài khoản trên máy (nhà, hồ sơ, cây,
  /// Cá nhân, Két). Không xoá gì trên server. Việc đăng xuất Firebase do bên
  /// gọi làm (AuthService.signOut).
  Future<void> signOutAndClear() async {
    _activeInvite.value = null;
    await _flush();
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

  Future<void> _clearLocal(String? fid) async {
    _activeInvite.value = null;
    await _sync.stop();
    if (fid != null) await _sync.forgetShadow(fid);
    _state.clearFamilyData();
    _state.unbindCloudIdentity();
    await _state.flushPersistence();
  }
}
