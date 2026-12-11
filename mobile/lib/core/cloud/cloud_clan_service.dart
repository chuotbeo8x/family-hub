/// Dòng họ trên server: tạo họ, mã mời, vào họ, vào lại họ, rời họ, đăng xuất.
///
/// Dữ liệu trên server:
/// - `clans/{cid}`: `{name, createdBy, createdAt}`
/// - `clans/{cid}/members/{uid}`: `{personId, name, level, duties, branchKey,
///   joinedAt, inviteCode?}`
/// - `clanInvites/{code}`: `{clanId, createdBy, expiresAt, expiresAtMs,
///   maxUses, uses, presetLevel, targetPersonId?}`
/// - `users/{uid}`: `{familyId?, clanId?}` (ghi kiểu `merge: true` để cô lập
///   hoàn toàn với nhà).
library;

import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../features/genealogy/data/genealogy_state.dart';
import '../auth/auth_service.dart';
import '../state/app_state.dart';
import '../sync/cloud_member_info.dart';
import '../sync/genealogy_projection.dart';
import '../sync/remote_store.dart';
import '../sync/sync_engine.dart';
import 'cloud_family_service.dart' show cloudSignOutStepLimit, inviteCodeAlphabet, inviteCodeLength;
import 'invite_redeem_client.dart';
import 'space_membership_client.dart';
import '../l10n/app_locale.dart';

export 'invite_redeem_client.dart' show JoinResult;

class ActiveClanInvite {
  const ActiveClanInvite({
    required this.code,
    required this.expiresAt,
    required this.presetLevel,
  });

  final String code;
  final DateTime expiresAt;
  final String presetLevel;
}

const _idAlphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';

class CloudClanService {
  CloudClanService({
    required RemoteStore remote,
    required FamilyHubState state,
    required SyncEngine clanSync,
    InviteRedeemClient? inviteClient,
    SpaceMembershipClient? membershipClient,
    DateTime Function()? now,
    Random? random,
  })  : _remote = remote,
        _state = state,
        _clanSync = clanSync,
        _now = now ?? DateTime.now,
        _random = random ?? Random.secure(),
        _inviteClient = inviteClient ??
            MemoryInviteRedeemClient(
              remote: remote,
              now: now ?? DateTime.now,
              deviceId: clanSync.deviceId,
            ),
        _membershipClient = membershipClient ??
            MemorySpaceMembershipClient(
              remote: remote,
              deviceId: clanSync.deviceId,
            );

  final RemoteStore _remote;
  final FamilyHubState _state;
  final SyncEngine _clanSync;
  final InviteRedeemClient _inviteClient;
  final SpaceMembershipClient _membershipClient;
  final DateTime Function() _now;
  final Random _random;

  bool _busy = false;
  String? _activeInviteClanId;
  final ValueNotifier<ActiveClanInvite?> _activeInvite = ValueNotifier(null);

  ValueListenable<ActiveClanInvite?> get activeInviteListenable =>
      _activeInvite;

  ActiveClanInvite? get activeInvite {
    final inv = _activeInvite.value;
    final cid = _state.cloudClanId;
    if (inv == null ||
        cid == null ||
        _activeInviteClanId != cid ||
        inv.expiresAt.isBefore(_now())) {
      return null;
    }
    return inv;
  }

  static const _clans = 'clans';
  static const _clanInvites = 'clanInvites';
  static const _users = 'users';
  static String _members(String cid) => 'clans/$cid/members';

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
    return user.email?.trim() ?? '';
  }

  String _resolveMyPersonId() {
    final existing = _state.myPersonId;
    if (existing.isNotEmpty) return existing;
    return 'p_self_${_now().microsecondsSinceEpoch}';
  }

  Future<T> _exclusive<T>(Future<T> Function() run) async {
    if (_busy) throw StateError('Đang xử lý một yêu cầu khác'); // l10n-ignore: developer message
    _busy = true;
    try {
      return await run();
    } finally {
      _busy = false;
    }
  }

  void _checkCanEnter() {
    if (_state.isExploreMode) {
      throw StateError('Đang dùng thử: không vào họ trên server'); // l10n-ignore: developer message
    }
  }

  void _clearActiveInvite() {
    _activeInviteClanId = null;
    _activeInvite.value = null;
  }

  Future<void> _startSync(String cid) async {
    try {
      await _clanSync.startSpace(cid);
    } catch (_) {}
  }

  Future<void> _flush() async {
    try {
      await _clanSync.flush();
    } catch (_) {}
  }

  Future<void> _flushStrict() async {
    await _clanSync.flush();
    if (_clanSync.spaceId != null &&
        _clanSync.status.value == SyncStatus.offline) {
      throw const RemoteOfflineException();
    }
    if (_clanSync.spaceId != null &&
        _clanSync.status.value == SyncStatus.error &&
        _clanSync.lastError is RemoteOfflineException) {
      throw _clanSync.lastError!;
    }
  }

  static String _levelOf(Object? raw) =>
      raw == 'admin' || raw == 'manager' || raw == 'viewer'
          ? raw as String
          : 'member';

  static List<String> _dutiesOf(Object? raw) => raw is List
      ? [for (final d in raw) if (d != null && '$d'.isNotEmpty) '$d']
      : const [];

  static String _branchKeyOf(Object? raw) => raw is String ? raw : '';

  String _personIdOf(Map<String, dynamic> member) {
    final p = member['personId'];
    return p is String && p.isNotEmpty ? p : _resolveMyPersonId();
  }

  Future<void> _enter(
    AuthUser user,
    String cid, {
    required String personId,
    required String level,
    List<String> duties = const [],
    String branchKey = '',
    String? memberName,
    Future<void> Function()? beforeStartSync,
  }) async {
    _clearActiveInvite();
    await _clanSync.stop();
    _state.clearClanData();
    _state.bindCloudClan(
      uid: user.uid,
      clanId: cid,
      personId: personId,
      level: FamilyHubState.clanAccessLevelOfCloud(level),
      duties: duties,
      branchKey: branchKey,
      memberName: memberName,
    );
    _state.syncFromFirebaseUser(user);
    _state.setCloudSessionExpired(false);
    if (beforeStartSync != null) {
      await beforeStartSync();
    }
    final media = _state.mediaService;
    if (media != null && !_state.isExploreMode) {
      await _state.promoteLocalMediaForBoundSpaces(media);
    }
    await _startSync(cid);
  }

  /// Tạo họ mới trên server với mình là quản trị viên số, rồi gửi cây phía họ
  /// và dữ liệu họ đang có lên. Trả mã họ (`c_` + 20 ký tự).
  Future<String> createClan(AuthUser user, {String? displayName}) =>
      _exclusive(() async {
        if (_state.isExploreMode) {
          throw StateError('Đang dùng thử: không tạo họ trên server'); // l10n-ignore: developer message
        }
        if (_state.isClanCloudBound) {
          throw StateError('Đã ở trong một họ'); // l10n-ignore: developer message
        }
        final cid = 'c_${_pick(_idAlphabet, 20)}';
        final at = _nowIso();
        final personId = _resolveMyPersonId();
        final name = _memberNameOf(user, overrideName: displayName);
        final rawBranch = _state.clanBranchOf(personId);
        final branchKey = branchKeyOf(rawBranch.isNotEmpty
            ? rawBranch
            : _state.spaceSettings(AppSpace.clan).clanBranch);
        final rawClanName = _state.spaceSettings(AppSpace.clan).name.trim();
        final clanName = rawClanName.isNotEmpty ? rawClanName : 'Dòng họ'; // l10n-ignore: saved default name
        await _remote.apply([
          UpsertOp(_clans, cid, {
            'name': clanName,
            'createdBy': user.uid,
            'createdAt': at,
          }),
          UpsertOp(_members(cid), user.uid, {
            'personId': personId,
            'name': name,
            'level': 'admin',
            'duties': const <String>[],
            'branchKey': branchKey,
            'joinedAt': at,
          }),
          UpsertOp(_users, user.uid, {'clanId': cid}, merge: true),
        ], deviceId: _clanSync.deviceId);
        _state.bindCloudClan(
          uid: user.uid,
          clanId: cid,
          personId: personId,
          level: SpaceAccessLevel.admin,
          duties: const [],
          branchKey: branchKey,
          memberName: name,
        );
        _state.syncFromFirebaseUser(user);
        _state.setCloudSessionExpired(false);
        final media = _state.mediaService;
        if (media != null && !_state.isExploreMode) {
          await _state.promoteLocalMediaForBoundSpaces(media);
        }
        await _startSync(cid);
        return cid;
      });

  /// Tạo mã mời vào họ đang ở. Chỉ `admin` hoặc `manager` mới tạo được.
  Future<String> createClanInvite({
    Duration ttl = const Duration(days: 14),
    int maxUses = 30,
    String presetLevel = 'member',
    String? targetPersonId,
  }) async {
    final cid = _state.cloudClanId;
    final uid = _state.authAccount.cloudUid;
    if (cid == null || uid == null) {
      throw StateError('Chưa ở trong họ nào'); // l10n-ignore: developer message
    }
    final level = _state.authAccount.cloudClanLevel;
    if (level != 'admin' && level != 'manager') {
      throw StateError(
        'Chỉ quản trị hoặc phụ trách chi mới tạo được mã mời', // l10n-ignore: developer message
      );
    }
    if (presetLevel != 'member' && presetLevel != 'viewer') {
      throw ArgumentError.value(
        presetLevel,
        'presetLevel',
        'Chỉ hỗ trợ member hoặc viewer', // l10n-ignore: developer message
      );
    }
    final expiresAt = _now().add(ttl).toUtc();
    final payload = <String, dynamic>{
      'clanId': cid,
      'createdBy': uid,
      'expiresAt': expiresAt.toIso8601String(),
      'expiresAtMs': expiresAt.millisecondsSinceEpoch,
      'maxUses': maxUses,
      'uses': 0,
      'presetLevel': presetLevel,
      if (targetPersonId != null && targetPersonId.isNotEmpty)
        'targetPersonId': targetPersonId,
    };
    String? code;
    for (var i = 0; i < 8 && code == null; i++) {
      final candidate = _pick(inviteCodeAlphabet, inviteCodeLength);
      try {
        await _remote.apply([
          UpsertOp(_clanInvites, candidate, payload),
        ], deviceId: _clanSync.deviceId);
        code = candidate;
      } on RemotePermissionException {
        if (i == 7) rethrow;
      }
    }
    if (code == null) throw StateError('Không tạo được mã mời'); // l10n-ignore: developer message
    _activeInviteClanId = cid;
    _activeInvite.value = ActiveClanInvite(
      code: code,
      expiresAt: _now().add(ttl),
      presetLevel: presetLevel,
    );
    return code;
  }

  /// Vào họ bằng mã mời. Giữ nguyên dữ liệu nhà và cá nhân trên máy.
  Future<JoinResult> joinClanWithCode(
    AuthUser user,
    String code, {
    String? displayName,
  }) =>
      _exclusive(() async {
        _checkCanEnter();
        final c = code.trim().toUpperCase();
        if (c.isEmpty || c.contains('/')) {
          return JoinResult.notFound;
        }
        final localSelfId = _resolveMyPersonId();
        final name = _memberNameOf(user, overrideName: displayName);
        final res = await _inviteClient.redeemClanInvite(
          user: user,
          code: c,
          fallbackPersonId: localSelfId,
          displayName: name,
        );
        if (res.result == JoinResult.notFound ||
            res.result == JoinResult.expired ||
            res.result == JoinResult.used) {
          return res.result;
        }
        final cid = res.clanId;
        if (cid == null || cid.isEmpty) {
          return JoinResult.notFound;
        }
        if (res.result == JoinResult.alreadyMember) {
          if (!_state.isClanCloudBound) {
            await _enter(
              user,
              cid,
              personId: (res.personId != null && res.personId!.isNotEmpty)
                  ? res.personId!
                  : localSelfId,
              level: _levelOf(res.level),
              duties: res.duties,
              branchKey: res.branchKey,
              memberName: res.memberName ?? name,
            );
            _state.ensureClanEgoIfEmpty();
            return JoinResult.alreadyMember;
          }
          if (_state.cloudClanId == cid) {
            return JoinResult.alreadyMember;
          }
          throw InviteCallFailureException(
            appL10n.inviteInOtherClan,
            code: 'failed-precondition',
          );
        }
        if (_state.isClanCloudBound) {
          throw InviteCallFailureException(
            appL10n.inviteInOtherClan,
            code: 'failed-precondition',
          );
        }

        final targetPersonId = res.targetPersonId;
        final personId = (res.personId != null && res.personId!.isNotEmpty)
            ? res.personId!
            : (targetPersonId ?? localSelfId);
        final presetLevel = res.level == 'viewer' ? 'viewer' : 'member';
        final memberName =
            (res.memberName != null && res.memberName!.trim().isNotEmpty)
                ? res.memberName!.trim()
                : name;

        Map<String, Map<String, dynamic>>? remotePersonDocs;
        await _enter(
          user,
          cid,
          personId: personId,
          level: presetLevel,
          duties: const [],
          branchKey: '',
          memberName: memberName,
          beforeStartSync: () async {
            try {
              remotePersonDocs =
                  await _remote.fetchAll('clans/$cid/clanPersons');
            } catch (_) {}
            final docs = remotePersonDocs;
            if (docs == null || docs.isEmpty) return;
            final preMatch = _findMatchedPersonId(
              candidates: _parseMembers(docs.values),
              targetPersonId: targetPersonId,
              fallbackName: memberName,
            );
            if (preMatch != null &&
                preMatch != localSelfId &&
                !docs.containsKey(localSelfId)) {
              _state.removeLocalSoloGenealogyMember(localSelfId);
            }
          },
        );
        _state.ensureClanEgoIfEmpty();

        final serverDocs = remotePersonDocs;
        final treeCandidates = serverDocs != null
            ? [
                for (final m in _state.genealogy.members)
                  if (serverDocs.containsKey(m.id)) m,
              ]
            : _state.genealogy.members;
        final matchedId = _findMatchedPersonId(
          candidates: treeCandidates,
          targetPersonId: targetPersonId,
          fallbackName: memberName,
        );
        if (matchedId != null) {
          _state.linkMyGenealogyMember(matchedId);
          if (targetPersonId == null &&
              matchedId != personId &&
              presetLevel != 'viewer') {
            final alreadyPending = _state.claimRequests.any((r) =>
                r.spaceType == AppSpace.clan &&
                r.status == ClaimRequestStatus.pending &&
                r.targetPersonId == matchedId &&
                r.requesterAccountId == user.uid);
            if (!alreadyPending) {
              final targetMember = _state.genealogy.findMember(matchedId);
              _state.submitClanClaimRequest(
                targetPersonId: matchedId,
                targetPersonName: targetMember?.name ?? '',
                requesterAccountId: user.uid,
                requesterName: memberName,
                requesterPhone: _state.userProfile.phone.trim(),
              );
              await _flush();
            }
          }
        }
        return JoinResult.joined;
      });

  static List<ClanMember> _parseMembers(
    Iterable<Map<String, dynamic>> docs,
  ) {
    final out = <ClanMember>[];
    for (final raw in docs) {
      try {
        out.add(ClanMember.fromJson(raw));
      } catch (_) {}
    }
    return out;
  }

  static int? _birthYearOf(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final lastPart = trimmed.split('/').last.trim();
    if (RegExp(r'^\d{4}$').hasMatch(lastPart)) {
      return int.tryParse(lastPart);
    }
    return null;
  }

  String? _findMatchedPersonId({
    required List<ClanMember> candidates,
    required String? targetPersonId,
    required String fallbackName,
  }) {
    if (targetPersonId != null && targetPersonId.isNotEmpty) {
      for (final m in candidates) {
        if (m.id == targetPersonId) return m.id;
      }
      return null;
    }
    final myPhone = normalizePhoneNumber(_state.userProfile.phone);
    if (myPhone.isNotEmpty) {
      for (final m in candidates) {
        if (m.isAlive && normalizePhoneNumber(m.phone) == myPhone) {
          return m.id;
        }
      }
    }
    final rawName = _state.userProfile.fullName.trim().isNotEmpty
        ? _state.userProfile.fullName
        : fallbackName;
    final myName = normalizeVietnamese(rawName);
    if (myName.isEmpty) return null;
    final myBirthYear = _birthYearOf(_state.userProfile.birthDate);
    if (myBirthYear != null) {
      for (final m in candidates) {
        if (!m.isAlive) continue;
        final mYear = m.birthYear ?? _birthYearOf(m.birthDate ?? '');
        if (mYear == myBirthYear && normalizeVietnamese(m.name) == myName) {
          return m.id;
        }
      }
    }
    for (final m in candidates) {
      if (!m.isAlive) continue;
      final mYear = m.birthYear ?? _birthYearOf(m.birthDate ?? '');
      if (normalizeVietnamese(m.name) == myName &&
          (myBirthYear == null || mYear == null)) {
        return m.id;
      }
    }
    return null;
  }

  /// Vào lại họ của tài khoản (đọc `users/{uid}.clanId`).
  Future<bool> resumeClan(AuthUser user) => _exclusive(() async {
        final pointer = await _remote.getDoc(_users, user.uid);
        final cid = pointer?['clanId'];
        if (cid is! String || cid.isEmpty) return false;
        final member = await _remote.getDoc(_members(cid), user.uid);
        if (member == null) return false;
        if (_state.isClanCloudBound) {
          if (_state.cloudClanId != cid) {
            throw StateError('Đang ở một họ khác: rời họ đó trước'); // l10n-ignore: developer message
          }
          return true;
        }
        _checkCanEnter();
        await _enter(
          user,
          cid,
          personId: _personIdOf(member),
          level: _levelOf(member['level']),
          duties: _dutiesOf(member['duties']),
          branchKey: _branchKeyOf(member['branchKey']),
          memberName: member['name'] as String?,
        );
        _state.ensureClanEgoIfEmpty();
        return true;
      });

  static const _validLevels = {'admin', 'manager', 'member', 'viewer'};
  static const _validDuties = {
    'treasurer',
    'scholarship',
    'secretary',
    'rites',
  };

  (String cid, String targetUid) _requireAdmin(String targetUid) {
    final cid = _state.cloudClanId;
    final myUid = _state.authAccount.cloudUid;
    if (cid == null || myUid == null) {
      throw StateError('Chưa ở trong họ nào'); // l10n-ignore: developer message
    }
    if (_state.authAccount.cloudClanLevel != 'admin') {
      throw StateError('Chỉ quản trị mới đổi được quyền thành viên'); // l10n-ignore: developer message
    }
    final cleanUid = targetUid.trim();
    if (cleanUid.isEmpty || cleanUid.contains('/')) {
      throw ArgumentError.value(targetUid, 'uid', 'Mã thành viên không hợp lệ'); // l10n-ignore: developer message
    }
    return (cid, cleanUid);
  }

  /// Giao hoặc gỡ nhiệm vụ trong họ cho thành viên [uid] (chỉ `admin`).
  Future<void> setMemberDuties(String uid, List<String> duties) async {
    final (cid, cleanUid) = _requireAdmin(uid);
    final clean = <String>[];
    for (final raw in duties) {
      if (!_validDuties.contains(raw)) {
        throw ArgumentError.value(duties, 'duties', 'Nhiệm vụ không hợp lệ'); // l10n-ignore: developer message
      }
      if (!clean.contains(raw)) clean.add(raw);
    }
    await _remote.apply([
      UpsertOp(_members(cid), cleanUid, {'duties': clean}, merge: true),
    ], deviceId: _clanSync.deviceId);
  }

  /// Cập nhật tên dòng họ trên tài liệu gốc `clans/{cid}.name`.
  Future<void> updateClanName(String name) async {
    final cid = _state.cloudClanId;
    final clean = name.trim();
    if (cid == null ||
        cid.isEmpty ||
        clean.isEmpty ||
        _state.isExploreMode ||
        _state.authAccount.cloudClanLevel != 'admin') {
      return;
    }
    try {
      await _remote.apply([
        UpsertOp(_clans, cid, {'name': clean}, merge: true),
      ], deviceId: _clanSync.deviceId);
    } catch (_) {}
  }

  /// Đổi cấp quyền trong họ cho thành viên [uid] (chỉ `admin`).
  Future<void> setMemberLevel(
    String uid,
    String level, {
    String branchKey = '',
  }) async {
    final (cid, cleanUid) = _requireAdmin(uid);
    if (!_validLevels.contains(level)) {
      throw ArgumentError.value(level, 'level', 'Cấp quyền không hợp lệ'); // l10n-ignore: developer message
    }
    await _remote.apply([
      UpsertOp(
        _members(cid),
        cleanUid,
        {
          'level': level,
          'branchKey': branchKeyOf(branchKey),
        },
        merge: true,
      ),
    ], deviceId: _clanSync.deviceId);
  }

  /// Đổi chi phụ trách của thành viên [uid] trong họ (chỉ `admin`).
  Future<void> setMemberBranch(String uid, String branchKey) async {
    final (cid, cleanUid) = _requireAdmin(uid);
    await _remote.apply([
      UpsertOp(
        _members(cid),
        cleanUid,
        {'branchKey': branchKeyOf(branchKey)},
        merge: true,
      ),
    ], deviceId: _clanSync.deviceId);
  }

  /// Gắn mã người trên cây (`personId`) cho thành viên [uid] khi duyệt nhận
  /// hồ sơ `ProfileClaimRequest` phạm vi họ (chỉ `admin`).
  ///
  /// Luật Firestore không cho ghi thẳng `personId` (Gói 3): đi qua hàm máy
  /// chủ `setClanMemberPersonId`, hàm này kiểm người có thật trên cây và
  /// chưa có tài khoản khác gắn vào. Gửi nốt thay đổi cây trước, để người
  /// vừa thêm trên máy đã có trên máy chủ.
  Future<void> setMemberPersonId(String uid, String personId) async {
    final (cid, cleanUid) = _requireAdmin(uid);
    final cleanPid = personId.trim();
    if (cleanPid.isEmpty || cleanPid.contains('/')) {
      throw ArgumentError.value(personId, 'personId', 'Mã người không hợp lệ'); // l10n-ignore: developer message
    }
    await _flush();
    await _membershipClient.setClanMemberPersonId(
      user: _currentAuthUser(_state.authAccount.cloudUid!),
      clanId: cid,
      uid: cleanUid,
      personId: cleanPid,
    );
  }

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
    final cid = _state.cloudClanId;
    if (cid == null) {
      throw StateError('Chưa ở trong họ nào'); // l10n-ignore: developer message
    }
    final docs = await _remote.fetchAll(_members(cid), serverOnly: true);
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

  /// Đọc tên họ trên server theo thứ tự ưu tiên giống Cloud Function
  /// (`spaceSettings/value` -> `clans/{cid}.name`). Khi [requireOnline] bật:
  /// đẩy nốt thay đổi chưa gửi (không nuốt lỗi mất mạng), đọc trực tiếp bản
  /// server và ném lỗi mạng nếu không tới được server.
  Future<String?> fetchServerSpaceName({bool requireOnline = false}) async {
    final cid = _state.cloudClanId;
    if (cid == null) return null;
    try {
      if (requireOnline) {
        await _flushStrict();
      }
      final settingsDocs = await _remote.fetchAll(
        'clans/$cid/spaceSettings',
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
      final Map<String, dynamic>? clanDoc;
      if (_remote case final ServerReadableRemoteStore readable
          when requireOnline) {
        clanDoc = await readable.getDocServerOnly(_clans, cid);
      } else {
        clanDoc = await _remote.getDoc(_clans, cid);
      }
      final clanName = clanDoc?['name'];
      if (clanName is String && clanName.trim().isNotEmpty) {
        return clanName.trim();
      }
    } catch (_) {
      if (requireOnline) rethrow;
    }
    return null;
  }

  /// Rời họ: giữ nguyên dữ liệu nhà, Cá nhân, Két và `users/{uid}.familyId`
  /// nếu còn gắn nhà. Truyền [successorUid] nếu là quản trị duy nhất cần trao quyền.
  Future<void> leaveClan({String? successorUid}) => _exclusive(() async {
        final cid = _state.cloudClanId;
        final uid = _state.authAccount.cloudUid;
        if (cid == null || uid == null) {
          throw StateError('Chưa ở trong họ nào'); // l10n-ignore: developer message
        }
        await _flush();
        await _membershipClient.leaveClan(
          user: _currentAuthUser(uid),
          clanId: cid,
          successorUid: successorUid,
        );
        await _clearLocal(cid);
      });

  /// Xoá vĩnh viễn họ trên server khi chỉ còn mình là quản trị và đã nhập
  /// đúng [confirmName], rồi dọn dữ liệu Dòng họ trên máy.
  Future<void> deleteClan({required String confirmName}) =>
      _exclusive(() async {
        final cid = _state.cloudClanId;
        final uid = _state.authAccount.cloudUid;
        if (cid == null || uid == null) {
          throw StateError('Chưa ở trong họ nào'); // l10n-ignore: developer message
        }
        await _membershipClient.deleteClan(
          user: _currentAuthUser(uid),
          clanId: cid,
          confirmName: confirmName,
        );
        await _clearLocal(cid);
      });

  /// Gửi nốt thay đổi chưa gửi của họ (lỗi thì bỏ qua), dừng bộ đồng bộ họ,
  /// quên shadow + memberName của họ, và xoá mã mời đang hiển thị.
  Future<void> signOutAndClearClan() async {
    _clearActiveInvite();
    await _flush().timeout(cloudSignOutStepLimit, onTimeout: () {});
    final cid = _state.cloudClanId;
    await _clanSync.stop();
    if (cid != null) await _clanSync.forgetShadow(cid);
  }

  Future<void> _clearLocal(String? cid) async {
    _clearActiveInvite();
    await _clanSync.stop();
    var clearedMedia = false;
    if (cid != null) {
      await _clanSync.forgetShadow(cid);
      if (cid.isNotEmpty) {
        final media = _state.mediaService;
        if (media != null) {
          await media.clearLocalCacheForSpace('clan', cid);
          clearedMedia = true;
        }
      }
    }
    _state.clearClanData(clearMediaCache: !clearedMedia);
    _state.unbindCloudClanIdentity();
    await _state.flushPersistence();
  }
}
