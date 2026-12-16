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

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../auth/auth_service.dart';
import '../state/app_state.dart';
import '../sync/cloud_member_info.dart';
import '../sync/remote_store.dart';
import '../sync/sync_engine.dart';
import 'cloud_helpers.dart';
import 'invite_redeem_client.dart';
import 'space_membership_client.dart';
import '../l10n/app_locale.dart';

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
    this.familyName = 'Gia đình', // l10n-ignore: saved default name
  });
  final String familyId;
  final Map<String, dynamic> member;
  final String familyName;
}

/// Kết quả chi tiết khi vào nhà bằng mã mời.
class JoinOutcome {
  const JoinOutcome(
    this.result, {
    this.familyName = 'Gia đình', // l10n-ignore: saved default name
    this.memberCount = 0,
  });
  final JoinResult result;
  final String familyName;
  final int memberCount;
}

/// Chữ dùng cho mã mời: bỏ 0 O 1 I cho khỏi nhầm.
const inviteCodeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const inviteCodeLength = 6;

/// Mã ghép máy ông bà sống tối đa 24 giờ và chỉ dùng một lần (B-002). Luật
/// Firestore và Cloud Function cũng giữ đúng hai giới hạn này.
const seniorInviteMaxTtl = Duration(hours: 24);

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

  /// Tăng mỗi khi bắt đầu một việc tạo/vào/rời nhà hay đăng xuất, để phần
  /// chạy nền của lần đổi nhà trước biết mà dừng.
  int _opGen = 0;
  final ValueNotifier<bool> _switching = ValueNotifier(false);
  final ValueNotifier<Object?> _switchError = ValueNotifier(null);
  Future<void> _switchTask = Future.value();

  /// True từ lúc màn hình đã sang nhà khác tới khi tải xong dữ liệu nhà đó
  /// với máy chủ. Màn hình hiện một thanh mảnh trong lúc này.
  ValueListenable<bool> get switchingListenable => _switching;

  /// Lỗi của phần chạy nền khi đổi nhà (vd. không còn là thành viên nhà vừa
  /// chọn, app đã quay về nhà trước). Màn hình báo rồi gọi [clearSwitchError].
  ValueListenable<Object?> get switchErrorListenable => _switchError;

  void clearSwitchError() => _switchError.value = null;

  /// Chờ phần chạy nền của lần đổi nhà gần nhất xong (dùng trong test).
  @visibleForTesting
  Future<void> settleSwitch() async {
    Future<void> last;
    do {
      last = _switchTask;
      await last;
    } while (!identical(last, _switchTask));
  }

  void _cancelBackgroundSwitch() {
    _opGen++;
    _switching.value = false;
  }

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

  /// Tên các nhà đã đọc từ máy chủ trong lần mở app này (mã nhà → tên).
  final Map<String, String> _familyNames = {};

  String _nowIso() => _now().toUtc().toIso8601String();

  String _pick(String alphabet, int n) => randomCode(_random, alphabet, n);

  String _memberNameOf(AuthUser user, {String? overrideName}) =>
      accountMemberName(_state, user, overrideName: overrideName);

  /// Người của chủ tài khoản trên máy (không phải người đang xem thử).
  String _resolveMyPersonId() => ownPersonIdOrNew(_state, _now());

  /// Mỗi lúc chỉ một việc tạo/vào/rời nhà; việc thứ hai ném [StateError].
  Future<T> _exclusive<T>(Future<T> Function() run) async {
    if (_busy) throw StateError('Đang xử lý một yêu cầu khác'); // l10n-ignore: developer message
    _busy = true;
    _cancelBackgroundSwitch();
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

  static List<String> _extractFamilyIds(Map<String, dynamic>? pointer) {
    final out = <String>[];
    void add(Object? raw) {
      if (raw is String && raw.trim().isNotEmpty && !out.contains(raw.trim())) {
        out.add(raw.trim());
      }
    }

    add(pointer?['familyId']);
    final list = pointer?['familyIds'];
    if (list is List) {
      for (final item in list) {
        add(item);
      }
    }
    return out;
  }

  /// Bỏ dữ liệu Gia đình đang có trên máy, gắn tài khoản, nhận dữ liệu nhà.
  Future<void> _enter(
    AuthUser user,
    String fid, {
    required String personId,
    required String level,
    String? memberName,
  }) async {
    await _enterLocal(
      user,
      fid,
      personId: personId,
      level: level,
      memberName: memberName,
    );
    await _afterEnter(user, fid);
  }

  /// Phần cần máy chủ sau khi đã vào nhà [fid] trên máy: đưa ảnh lên, đồng
  /// bộ, nạp lại danh sách các nhà.
  Future<void> _afterEnter(AuthUser user, String fid) async {
    final media = _state.mediaService;
    if (media != null && !_state.isExploreMode) {
      await _state.promoteLocalMediaForBoundSpaces(media);
    }
    await _startSync(fid);
    await _refreshKnownFamiliesSafe(user, activeFamilyId: fid);
  }

  /// Phần làm trên máy khi vào nhà [fid]: dừng đồng bộ nhà cũ, bỏ (hoặc cất)
  /// dữ liệu nhà cũ, trả bản cất của nhà [fid] nếu có, gắn tài khoản. Không
  /// gọi máy chủ, trừ khi đồng bộ cũ còn đang gửi dở.
  Future<void> _enterLocal(
    AuthUser user,
    String fid, {
    required String personId,
    required String level,
    String? memberName,
    bool keepLocalCopies = false,
    Map<String, dynamic>? savedCopy,
  }) async {
    _activeInvite.value = null;
    final prevFid = _state.cloudFamilyId;
    await _sync.stop();
    var keptPrev = false;
    if (prevFid != null && prevFid.isNotEmpty) {
      if (keepLocalCopies && prevFid != fid) {
        keptPrev = await _keepLocalCopy(prevFid);
      }
      if (!keptPrev) await _sync.forgetShadow(prevFid);
    }
    final saved = (keepLocalCopies && prevFid != fid)
        ? (savedCopy ?? await _sync.readLocalCopy(fid))
        : null;
    if (saved == null) await _sync.forgetShadow(fid);
    _state.clearFamilyData(clearMediaCache: !keptPrev);
    if (saved != null) {
      try {
        _state.restoreFamilyData(saved);
      } catch (_) {
        // Bản sao hỏng: bỏ đi, tải lại cả nhà như trước.
        _state.clearFamilyData(clearMediaCache: false);
        await _sync.forgetShadow(fid);
      }
    }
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
  }

  /// Cất dữ liệu Gia đình đang có của nhà [fid] (kèm shadow của nó) để quay
  /// lại thì hiện ngay và chỉ tải phần đổi. Không cất được thì trả false.
  Future<bool> _keepLocalCopy(String fid) async {
    try {
      final account = _state.authAccount;
      await _sync.saveLocalCopy(fid, {
        ..._state.exportFamilyData(),
        // Mình là ai trong nhà này, để quay lại thì vào ngay không cần hỏi
        // máy chủ trước (máy chủ vẫn được hỏi lại ở phần chạy nền).
        _copyMemberKey: {
          'personId': account.cloudPersonId ?? '',
          'level': account.cloudLevel ?? '',
        },
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  static const _copyMemberKey = 'member';

  /// Người và quyền của mình trong nhà, lấy từ bản cất trên máy.
  static ({String personId, String level})? _savedMemberOf(
    Map<String, dynamic>? copy,
  ) {
    final raw = copy?[_copyMemberKey];
    if (raw is! Map) return null;
    final personId = raw['personId'];
    final level = raw['level'];
    if (personId is! String || personId.isEmpty) return null;
    if (level is! String || level.isEmpty) return null;
    return (personId: personId, level: level);
  }

  Future<void> _refreshKnownFamiliesSafe(
    AuthUser user, {
    required String activeFamilyId,
  }) async {
    try {
      final list = await findAllFamilies(user);
      if (list.isEmpty) {
        _state.syncCloudFamilyInstances(
          [
            (
              familyId: activeFamilyId,
              familyName: _state.spaceSettings(AppSpace.family).name,
            ),
          ],
          activeFamilyId: activeFamilyId,
        );
        return;
      }
      _state.syncCloudFamilyInstances(
        [
          for (final m in list)
            (familyId: m.familyId, familyName: m.familyName),
        ],
        activeFamilyId: activeFamilyId,
      );
      // Nhà nào không còn trong danh sách (đã rời, bị mời ra): bỏ bản cất
      // của nhà đó trên máy, không đợi tới lúc đăng xuất.
      await _sync.forgetLocalCopiesExcept({
        activeFamilyId,
        for (final m in list) m.familyId,
      });
    } catch (_) {}
  }

  /// Sau khi đổi sang nhà [fid] đã có trong bộ chọn: chỉ đánh dấu nhà đang
  /// mở, không hỏi lại máy chủ cả danh sách (danh sách nhà không đổi khi
  /// đổi qua lại). Trả false khi [fid] chưa có trong bộ chọn.
  bool _markActiveKnownFamily(String fid) {
    final known = _state.spacesOfType(AppSpace.family);
    if (!known.any((s) => s.id == fid)) return false;
    // Chỉ dùng tên đã đọc từ máy chủ; thiếu tên nào thì đọc lại cả danh sách.
    if (known.any((s) => !_familyNames.containsKey(s.id))) return false;
    _state.syncCloudFamilyInstances(
      [
        for (final s in known) (familyId: s.id, familyName: _familyNames[s.id]!),
      ],
      activeFamilyId: fid,
    );
    return true;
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
          throw StateError('Đang dùng thử: không tạo nhà trên server'); // l10n-ignore: developer message
        }
        if (_state.isCloudBound) {
          throw StateError('Đã ở trong một nhà'); // l10n-ignore: developer message
        }
        return _createFirstFamilyUnlocked(user, displayName: displayName);
      });

  Future<String> _createFirstFamilyUnlocked(
    AuthUser user, {
    String? displayName,
  }) async {
    final fid = 'f_${_pick(_idAlphabet, 20)}';
    final at = _nowIso();
    final personId = _resolveMyPersonId();
    final name = _memberNameOf(user, overrideName: displayName);
    final familyName = _state.spaceSettings(AppSpace.family).name;
    await _remote.apply([
      UpsertOp(_families, fid, {
        'name': familyName,
        'createdBy': user.uid,
        'createdAt': at,
      }),
      UpsertOp(_members(fid), user.uid, {
        'personId': personId,
        'name': name,
        'level': 'admin',
        'joinedAt': at,
      }),
      UpsertOp(
        _users,
        user.uid,
        {
          'familyId': fid,
          'familyIds': [fid],
        },
        merge: true,
      ),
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
    _state.syncCloudFamilyInstances(
      [(familyId: fid, familyName: familyName)],
      activeFamilyId: fid,
    );
    return fid;
  }

  /// Tạo thêm một nhà mới trên máy chủ (hỗ trợ nhiều nhà theo DEC-034) và
  /// chuyển phiên đồng bộ sang nhà vừa tạo mà không ghi đè dữ liệu nhà cũ.
  Future<String> createAdditionalFamily(
    AuthUser user, {
    required String name,
    String subtitle = '',
    int? accentColorValue,
    String? displayName,
  }) =>
      _exclusive(() async {
        if (_state.isExploreMode) {
          throw StateError('Đang dùng thử: không tạo nhà trên server'); // l10n-ignore: developer message
        }
        if (_state.authAccount.cloudLevel == 'senior') {
          throw StateError('Máy của ông bà không có quyền tạo thêm nhà mới.'); // l10n-ignore: developer message
        }
        final cleanName = name.trim();
        if (cleanName.isEmpty) {
          throw ArgumentError('Tên nhà không được để trống'); // l10n-ignore: developer message
        }
        if (!_state.isCloudBound) {
          _state.prepareFreshFamilySpace(
            name: cleanName,
            subtitle: subtitle,
            accentColorValue: accentColorValue,
          );
          return _createFirstFamilyUnlocked(user, displayName: displayName);
        }

        await _flush();
        final pointer = await _remote.getDoc(_users, user.uid);
        final existingIds = _extractFamilyIds(pointer);
        final currentFid = _state.cloudFamilyId;
        if (currentFid != null &&
            currentFid.isNotEmpty &&
            !existingIds.contains(currentFid)) {
          existingIds.insert(0, currentFid);
        }

        final fid = 'f_${_pick(_idAlphabet, 20)}';
        final at = _nowIso();
        final personId = _resolveMyPersonId();
        final memberName = _memberNameOf(user, overrideName: displayName);
        final nextIds = <String>[...existingIds, fid];

        // Ghi lên Firestore trước: nếu chạm giới hạn DEC-034, luật Firestore
        // sẽ từ chối tại đây và dữ liệu nhà hiện tại trên máy vẫn nguyên vẹn.
        await _remote.apply([
          UpsertOp(_families, fid, {
            'name': cleanName,
            'createdBy': user.uid,
            'createdAt': at,
          }),
          UpsertOp(_members(fid), user.uid, {
            'personId': personId,
            'name': memberName,
            'level': 'admin',
            'joinedAt': at,
          }),
          UpsertOp(
            _users,
            user.uid,
            {
              'familyId': fid,
              'familyIds': nextIds,
            },
            merge: true,
          ),
        ], deviceId: _sync.deviceId);

        _activeInvite.value = null;
        await _sync.stop();
        var keptCurrent = false;
        if (currentFid != null && currentFid.isNotEmpty) {
          keptCurrent = await _keepLocalCopy(currentFid);
          if (!keptCurrent) await _sync.forgetShadow(currentFid);
        }
        _state.clearFamilyData(clearMediaCache: !keptCurrent);
        _state.prepareFreshFamilySpace(
          name: cleanName,
          subtitle: subtitle,
          accentColorValue: accentColorValue,
        );
        _state.bindCloudIdentity(
          uid: user.uid,
          personId: personId,
          level: SpaceAccessLevel.admin,
          familyId: fid,
          memberName: memberName,
        );
        _state.syncFromFirebaseUser(user);
        _state.setCloudSessionExpired(false);
        await _startSync(fid);
        await _refreshKnownFamiliesSafe(user, activeFamilyId: fid);
        return fid;
      });

  /// Chuyển sang một nhà khác mà tài khoản đang là thành viên trên máy chủ.
  ///
  /// Nhà đã có bản cất trên máy thì đổi màn ngay, không chờ máy chủ. Chưa có
  /// thì chỉ chờ một lần hỏi mình là ai trong nhà đó. Phần còn lại (hỏi lại
  /// quyền, ghi nhà đang mở, tải phần đổi, nạp danh sách nhà) chạy nền; lúc
  /// đó [switchingListenable] là true.
  Future<void> switchFamily(AuthUser user, String targetFamilyId) =>
      _exclusive(() async {
        _checkCanEnter();
        if (_state.cloudFamilyId == targetFamilyId) {
          _state.setSpace(AppSpace.family);
          return;
        }
        final prevFid = _state.cloudFamilyId;
        final saved = await _sync.readLocalCopy(targetFamilyId);
        final known = _savedMemberOf(saved);
        Map<String, dynamic>? member;
        if (known == null) {
          // Chưa có nhà này trên máy: phải biết mình là ai trong nhà trước.
          final reads = await Future.wait<Map<String, dynamic>?>([
            _remote.getDoc(_members(targetFamilyId), user.uid),
            _flush().then((_) => null),
          ]);
          member = reads[0];
          if (member == null) {
            await _sync.forgetShadow(targetFamilyId);
            throw StateError('Bạn không còn là thành viên của nhà này.'); // l10n-ignore: developer message
          }
        } else {
          // Gửi nốt phần còn chờ của nhà đang mở; không có gì thì không ra mạng.
          await _flush();
        }
        await _enterLocal(
          user,
          targetFamilyId,
          personId: member != null ? _personIdOf(member) : known!.personId,
          level: member != null ? _levelOf(member['level']) : known!.level,
          memberName: member?['name'] as String?,
          keepLocalCopies: true,
          savedCopy: saved,
        );
        _state.setSpace(AppSpace.family);
        final gen = _opGen;
        _switching.value = true;
        _switchTask = _finishSwitch(
          user,
          targetFamilyId,
          gen: gen,
          prevFid: prevFid,
          memberChecked: member != null,
        ).catchError((Object _) {});
        unawaited(_switchTask);
      });

  /// Phần chạy nền sau khi đã đổi màn sang nhà [fid]. Dừng ngay khi có việc
  /// tạo/vào/rời nhà khác bắt đầu ([_opGen] đổi).
  Future<void> _finishSwitch(
    AuthUser user,
    String fid, {
    required int gen,
    required String? prevFid,
    required bool memberChecked,
  }) async {
    bool live() => gen == _opGen && _state.cloudFamilyId == fid;
    try {
      Map<String, dynamic>? member;
      Map<String, dynamic>? pointer;
      var read = false;
      try {
        final reads = await Future.wait<Map<String, dynamic>?>([
          memberChecked
              ? Future<Map<String, dynamic>?>.value(null)
              : _remote.getDoc(_members(fid), user.uid),
          _remote.getDoc(_users, user.uid),
        ]);
        member = reads[0];
        pointer = reads[1];
        read = true;
      } catch (_) {
        // Mất mạng: vẫn dùng dữ liệu trên máy; đồng bộ tự thử lại sau.
      }
      if (!live()) return;
      if (read && !memberChecked) {
        if (member == null) {
          // Bị bỏ khỏi nhà này từ lần trước: quay về nhà vừa rời, bỏ bản cất.
          _switchError.value = StateError('Bạn không còn là thành viên của nhà này.'); // l10n-ignore: developer message
          if (prevFid != null && prevFid.isNotEmpty && prevFid != fid) {
            try {
              await switchFamily(user, prevFid);
            } catch (_) {}
          }
          if (_state.cloudFamilyId != fid) await _sync.forgetShadow(fid);
          return;
        }
        final personId = _personIdOf(member);
        final level = _levelOf(member['level']);
        final account = _state.authAccount;
        if (account.cloudPersonId != personId || account.cloudLevel != level) {
          // Quyền hoặc người gắn đã đổi từ lần trước: dùng bản trên máy chủ.
          _state.bindCloudIdentity(
            uid: user.uid,
            personId: personId,
            level: FamilyHubState.accessLevelOfCloud(level),
            familyId: fid,
            cloudLevel: level,
            memberName: member['name'] as String?,
          );
        }
      }
      if (read) {
        final existingIds = _extractFamilyIds(pointer);
        final pointerUnchanged =
            pointer?['familyId'] == fid && existingIds.contains(fid);
        if (!pointerUnchanged) {
          try {
            await _remote.apply([
              UpsertOp(
                _users,
                user.uid,
                {
                  'familyId': fid,
                  'familyIds': [
                    ...existingIds,
                    if (!existingIds.contains(fid)) fid,
                  ],
                },
                merge: true,
              ),
            ], deviceId: _sync.deviceId);
          } catch (_) {
            // Chỉ để lần mở app sau vào thẳng nhà này; lỗi thì thôi.
          }
        }
      }
      if (!live()) return;
      final media = _state.mediaService;
      if (media != null && !_state.isExploreMode) {
        try {
          await _state.promoteLocalMediaForBoundSpaces(media);
        } catch (_) {}
      }
      if (!live()) return;
      await _startSync(fid);
      if (!live()) return;
      if (!_markActiveKnownFamily(fid)) {
        await _refreshKnownFamiliesSafe(user, activeFamilyId: fid);
      }
    } finally {
      if (gen == _opGen) _switching.value = false;
    }
  }

  /// Tra toàn bộ danh sách các nhà của tài khoản trên máy chủ.
  Future<List<FamilyMembership>> findAllFamilies(AuthUser user) async {
    final pointer = await _remote.getDoc(_users, user.uid);
    final fids = _extractFamilyIds(pointer);
    // Hỏi mọi nhà cùng lúc; giữ đúng thứ tự trong danh sách của tài khoản.
    // Lần tra đầy đủ luôn đọc lại tên nhà (người khác có thể vừa đổi), rồi
    // nhớ lại để lúc đổi nhà khỏi phải tra lại cả danh sách.
    final found = await Future.wait([
      for (final fid in fids) _membershipOf(user, fid),
    ]);
    return [
      for (final m in found)
        if (m != null) m,
    ];
  }

  Future<FamilyMembership?> _membershipOf(AuthUser user, String fid) async {
    final results = await Future.wait<Map<String, dynamic>?>([
      _remote.getDoc(_members(fid), user.uid),
      _remote.getDoc(_families, fid).then<Map<String, dynamic>?>(
            (doc) => doc,
            onError: (Object _) => null,
          ),
    ]);
    final member = results[0];
    if (member == null) return null;
    var familyName = 'Gia đình'; // l10n-ignore: saved default name
    final rawName = results[1]?['name'];
    if (rawName is String && rawName.trim().isNotEmpty) {
      familyName = rawName.trim();
    }
    _familyNames[fid] = familyName;
    return FamilyMembership(fid, member, familyName: familyName);
  }

  /// Nạp lại danh sách các nhà đang tham gia vào bộ chọn Không gian.
  Future<void> refreshKnownFamilies(AuthUser user) async {
    final activeFid = _state.cloudFamilyId;
    if (activeFid == null || activeFid.isEmpty) return;
    await _refreshKnownFamiliesSafe(user, activeFamilyId: activeFid);
  }

  /// Cập nhật tên nhà trên tài liệu gốc `families/{fid}.name` để bộ chọn
  /// Không gian, xem trước mã mời và trang quản trị luôn khớp với tên mới.
  Future<void> updateFamilyName(String name) async {
    final fid = _state.cloudFamilyId;
    final clean = name.trim();
    if (fid == null ||
        fid.isEmpty ||
        clean.isEmpty ||
        _state.isExploreMode ||
        _state.authAccount.cloudLevel != 'admin') {
      return;
    }
    try {
      await _remote.apply([
        UpsertOp(_families, fid, {'name': clean}, merge: true),
      ], deviceId: _sync.deviceId);
      _familyNames[fid] = clean;
    } catch (_) {}
  }

  /// Đổi cấp quyền trong nhà cho thành viên [uid] (chỉ `admin`, không tự hạ
  /// quyền chính mình).
  Future<void> setMemberLevel(String uid, String level) async {
    final fid = _state.cloudFamilyId;
    final myUid = _state.authAccount.cloudUid;
    if (fid == null || fid.isEmpty || myUid == null || myUid.isEmpty) {
      throw StateError('Chưa ở trong nhà nào'); // l10n-ignore: developer message
    }
    if (_state.authAccount.cloudLevel != 'admin') {
      throw StateError('Chỉ quản trị mới đổi được quyền thành viên'); // l10n-ignore: developer message
    }
    final cleanUid = uid.trim();
    if (cleanUid.isEmpty || cleanUid.contains('/') || cleanUid == myUid) {
      throw ArgumentError.value(uid, 'uid', 'Mã thành viên không hợp lệ'); // l10n-ignore: developer message
    }
    if (level != 'admin' && level != 'member' && level != 'senior') {
      throw ArgumentError.value(level, 'level', 'Cấp quyền không hợp lệ'); // l10n-ignore: developer message
    }
    await _remote.apply([
      UpsertOp(_members(fid), cleanUid, {'level': level}, merge: true),
    ], deviceId: _sync.deviceId);
  }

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
      throw StateError('Chưa ở trong nhà nào'); // l10n-ignore: developer message
    }
    if (_state.authAccount.cloudLevel != 'admin') {
      throw StateError('Chỉ quản trị mới tạo được mã mời'); // l10n-ignore: developer message
    }
    if (presetLevel != 'member' && presetLevel != 'senior') {
      throw ArgumentError.value(
        presetLevel,
        'presetLevel',
        'Chỉ hỗ trợ member hoặc senior', // l10n-ignore: developer message
      );
    }
    final cleanTargetId = targetPersonId?.trim() ?? '';
    final cleanTargetName = targetName?.trim() ?? '';
    final isSenior = presetLevel == 'senior';
    final life =
        isSenior && ttl > seniorInviteMaxTtl ? seniorInviteMaxTtl : ttl;
    final expiresAt = _now().add(life).toUtc();
    final payload = <String, dynamic>{
      'familyId': fid,
      'createdBy': uid,
      'expiresAt': expiresAt.toIso8601String(),
      'expiresAtMs': expiresAt.millisecondsSinceEpoch,
      // Mã Thành viên gắn sẵn hồ sơ chỉ dành cho một người (L-006); mã ghép
      // máy ông bà luôn dùng một lần (B-002).
      'maxUses': isSenior || cleanTargetId.isNotEmpty ? 1 : maxUses,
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
    if (code == null) throw StateError('Không tạo được mã mời'); // l10n-ignore: developer message
    _activeInvite.value = ActiveInviteCode(
      familyId: fid,
      code: code,
      expiresAt: _now().add(life),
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
            throw InviteCallFailureException(
              appL10n.inviteInOtherFamily,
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
          throw InviteCallFailureException(
            appL10n.inviteInOtherFamily,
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
          throw InviteCallFailureException(
            appL10n.seniorPairOtherAccount,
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
            throw InviteCallFailureException(
              appL10n.seniorPairNotSeniorCode,
              code: 'failed-precondition',
            );
          case SeniorInviteStatus.joined:
            break;
        }
        final fid = res.familyId;
        final token = res.customToken;
        if (fid == null || fid.isEmpty || token == null || token.isEmpty) {
          throw InviteCallFailureException(
            appL10n.seniorPairFailed,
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
                : 'Ông Bà'; // l10n-ignore: saved default name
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
      throw StateError('Đang dùng thử: không vào nhà trên server'); // l10n-ignore: developer message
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
    final all = await findAllFamilies(user);
    return all.isEmpty ? null : all.first;
  }

  /// Vào nhà đã tra được bằng [findFamily]: dữ liệu Gia đình trên máy bị
  /// thay bằng dữ liệu của nhà.
  Future<void> enterFamily(AuthUser user, FamilyMembership found) =>
      _exclusive(() => _enterFound(user, found));

  Future<void> _enterFound(AuthUser user, FamilyMembership found) async {
    if (_state.isCloudBound) {
      if (_state.cloudFamilyId != found.familyId) {
        throw StateError('Đang ở một nhà khác: rời nhà đó trước'); // l10n-ignore: developer message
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
      throw StateError('Chưa ở trong nhà nào'); // l10n-ignore: developer message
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
          throw StateError('Chưa ở trong nhà nào'); // l10n-ignore: developer message
        }
        final authUser = _currentAuthUser(uid);
        await _flush();
        await _membershipClient.leaveFamily(
          user: authUser,
          familyId: fid,
          successorUid: successorUid,
        );
        await _clearLocal(fid);
        try {
          final remaining = await findFamily(authUser);
          if (remaining != null) {
            await _enterFound(authUser, remaining);
          }
        } catch (_) {}
      });

  /// Xoá vĩnh viễn nhà trên server khi chỉ còn mình là quản trị và đã nhập
  /// đúng [confirmName], rồi dọn dữ liệu Gia đình trên máy.
  Future<void> deleteFamily({required String confirmName}) =>
      _exclusive(() async {
        final fid = _state.cloudFamilyId;
        final uid = _state.authAccount.cloudUid;
        if (fid == null || uid == null) {
          throw StateError('Chưa ở trong nhà nào'); // l10n-ignore: developer message
        }
        final authUser = _currentAuthUser(uid);
        await _membershipClient.deleteFamily(
          user: authUser,
          familyId: fid,
          confirmName: confirmName,
        );
        await _clearLocal(fid);
        try {
          final remaining = await findFamily(authUser);
          if (remaining != null) {
            await _enterFound(authUser, remaining);
          }
        } catch (_) {}
      });

  /// Gửi nốt thay đổi chưa gửi (lỗi thì bỏ qua), dừng đồng bộ, quên shadow
  /// của nhà, rồi xoá sạch mọi dữ liệu tài khoản trên máy (nhà, hồ sơ, cây,
  /// Cá nhân, Két). Không xoá gì trên server. Việc đăng xuất Firebase do bên
  /// gọi làm (AuthService.signOut).
  Future<void> signOutAndClear() async {
    _cancelBackgroundSwitch();
    _activeInvite.value = null;
    // Gửi nốt thay đổi nếu kịp; mất mạng thì không giữ người dùng lại.
    await _flush().timeout(const Duration(seconds: 4), onTimeout: () {});
    final fid = _state.cloudFamilyId;
    await _sync.stop(maxInFlightWait: const Duration(seconds: 1));
    if (fid != null) await _sync.forgetShadow(fid);
    await _sync.forgetAllLocalCopies();
    _familyNames.clear();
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
    await _sync.forgetAllLocalCopies();
    _familyNames.clear();
    _state.clearFamilyData(clearMediaCache: !clearedMedia);
    _state.unbindCloudIdentity();
    await _state.flushPersistence();
  }
}
