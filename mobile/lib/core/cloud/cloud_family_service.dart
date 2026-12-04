/// Nhà trên server: tạo nhà, mã mời, vào nhà, rời nhà, đăng xuất.
///
/// Dữ liệu trên server:
/// - `families/{fid}`: `{name, createdBy, createdAt}`
/// - `families/{fid}/members/{uid}`: `{personId, name, level, joinedAt}`
/// - `invites/{code}`: `{familyId, createdBy, expiresAt, maxUses, uses}`
library;

import 'dart:math';

import '../auth/auth_service.dart';
import '../state/app_state.dart';
import '../sync/remote_store.dart';
import '../sync/sync_engine.dart';

enum JoinResult { joined, notFound, expired, used, alreadyMember }

/// Chữ dùng cho mã mời: bỏ 0 O 1 I cho khỏi nhầm.
const inviteCodeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const inviteCodeLength = 6;

const _idAlphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';

/// Khoản chi có trong dữ liệu mẫu: còn nó là còn dữ liệu mẫu.
const _demoExpenseId = 'exp_1';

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

  static const _families = 'families';
  static const _invites = 'invites';
  static String _members(String fid) => 'families/$fid/members';

  String _nowIso() => _now().toUtc().toIso8601String();

  String _pick(String alphabet, int n) => String.fromCharCodes([
        for (var i = 0; i < n; i++)
          alphabet.codeUnitAt(_random.nextInt(alphabet.length)),
      ]);

  static String _nameOf(AuthUser user) {
    final name = user.displayName?.trim() ?? '';
    return name.isNotEmpty ? name : (user.email ?? '');
  }

  /// Tạo nhà mới với mình là quản trị, rồi gửi dữ liệu Gia đình đang có lên.
  /// Trả mã nhà.
  ///
  /// Ném [StateError] khi đang dùng thử, khi dữ liệu vẫn là dữ liệu mẫu,
  /// hoặc khi đã ở trong một nhà.
  Future<String> createFamily(AuthUser user) async {
    if (_state.isExploreMode) {
      throw StateError('Đang dùng thử: không tạo nhà trên server');
    }
    if (_state.expenses.any((e) => e.id == _demoExpenseId)) {
      throw StateError('Còn dữ liệu mẫu: bắt đầu sổ mới trước');
    }
    if (_state.isCloudBound) {
      throw StateError('Đã ở trong một nhà');
    }
    final fid = 'f_${_pick(_idAlphabet, 20)}';
    final at = _nowIso();
    final personId = _state.currentActorPersonId;
    await _remote.apply([
      UpsertOp(_families, fid, {
        'name': _state.spaceSettings(AppSpace.family).name,
        'createdBy': user.uid,
        'createdAt': at,
      }),
      UpsertOp(_members(fid), user.uid, {
        'personId': personId,
        'name': _nameOf(user),
        'level': 'admin',
        'joinedAt': at,
      }),
    ], deviceId: _sync.deviceId);
    _state.bindCloudIdentity(
      uid: user.uid,
      personId: personId,
      level: SpaceAccessLevel.admin,
      familyId: fid,
    );
    await _sync.start(familyId: fid);
    return fid;
  }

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
    await _remote.apply([
      UpsertOp(_invites, code, {
        'familyId': fid,
        'createdBy': uid,
        'expiresAt': _now().add(ttl).toUtc().toIso8601String(),
        'maxUses': maxUses,
        'uses': 0,
      }),
    ], deviceId: _sync.deviceId);
    return code;
  }

  /// Vào nhà bằng mã mời. Khi vào được: dữ liệu Gia đình đang có trên máy
  /// bị bỏ (không gửi lên), rồi nhận dữ liệu của nhà.
  ///
  /// Mất mạng thì ném [RemoteOfflineException] và máy giữ nguyên.
  Future<JoinResult> joinWithCode(AuthUser user, String code) async {
    final c = code.trim().toUpperCase();
    if (c.isEmpty || c.contains('/')) return JoinResult.notFound;
    final invite = await _remote.getDoc(_invites, c);
    final fid = invite?['familyId'];
    if (invite == null || fid is! String || fid.isEmpty) {
      return JoinResult.notFound;
    }
    if (await _remote.getDoc(_members(fid), user.uid) != null) {
      return JoinResult.alreadyMember;
    }
    final expiresAt = DateTime.tryParse('${invite['expiresAt']}');
    if (expiresAt == null || expiresAt.isBefore(_now())) {
      return JoinResult.expired;
    }
    final uses = invite['uses'];
    final maxUses = invite['maxUses'];
    if (uses is! num || maxUses is! num || uses >= maxUses) {
      return JoinResult.used;
    }
    if (_state.isExploreMode) {
      throw StateError('Đang dùng thử: không vào nhà trên server');
    }
    if (_state.isCloudBound) {
      throw StateError('Đang ở một nhà khác: rời nhà đó trước');
    }
    final personId = _state.currentActorPersonId;
    await _remote.apply([
      IncrementOp(_invites, c, 'uses', 1),
      UpsertOp(_members(fid), user.uid, {
        'personId': personId,
        'name': _nameOf(user),
        'level': 'member',
        'joinedAt': _nowIso(),
      }),
    ], deviceId: _sync.deviceId);
    await _sync.stop();
    _state.clearFamilyData();
    _state.bindCloudIdentity(
      uid: user.uid,
      personId: personId,
      level: SpaceAccessLevel.member,
      familyId: fid,
    );
    await _sync.start(familyId: fid);
    return JoinResult.joined;
  }

  /// Rời nhà: bỏ mình khỏi danh sách thành viên trên server, rồi dọn máy
  /// như [signOutAndClear]. Mất mạng thì ném lỗi và máy giữ nguyên.
  Future<void> leaveFamily() async {
    final fid = _state.cloudFamilyId;
    final uid = _state.authAccount.cloudUid;
    if (fid == null || uid == null) {
      throw StateError('Chưa ở trong nhà nào');
    }
    await _remote
        .apply([DeleteOp(_members(fid), uid)], deviceId: _sync.deviceId);
    await signOutAndClear();
  }

  /// Dừng đồng bộ, xoá dữ liệu Gia đình trên máy (Cá nhân và Két giữ
  /// nguyên), quên shadow của nhà, bỏ gắn tài khoản. Không xoá gì trên
  /// server. Việc đăng xuất Firebase do bên gọi làm (AuthService.signOut).
  Future<void> signOutAndClear() async {
    final fid = _state.cloudFamilyId;
    await _sync.stop();
    _state.clearFamilyData();
    if (fid != null) await _sync.forgetShadow(fid);
    _state.unbindCloudIdentity();
    await _state.flushPersistence();
  }
}
