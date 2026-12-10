import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

import '../auth/auth_service.dart';
import '../l10n/app_locale.dart';
import '../media/memory_storage_backend.dart';
import '../media/storage_backend.dart';
import '../sync/memory_remote_store.dart';
import '../sync/remote_store.dart';
import '../sync/sync_routes.dart';
import '../utils/vietnamese_utils.dart';
import 'invite_redeem_client.dart';

export 'invite_redeem_client.dart' show CallableInvoker;

/// Lỗi khi gọi Cloud Function rời hoặc xoá gia đình / dòng họ.
class MembershipCallFailureException implements Exception {
  const MembershipCallFailureException(
    this.messageVi, {
    this.code = 'unknown',
  });

  final String messageVi;
  final String code;

  @override
  String toString() => 'MembershipCallFailureException($code: $messageVi)';
}

/// Giao diện gọi các thao tác rời hoặc xoá không gian (Gia đình / Dòng họ)
/// trên máy chủ.
abstract class SpaceMembershipClient {
  Future<void> leaveFamily({
    required AuthUser user,
    required String familyId,
    String? successorUid,
  });

  Future<void> deleteFamily({
    required AuthUser user,
    required String familyId,
    required String confirmName,
  });

  Future<void> leaveClan({
    required AuthUser user,
    required String clanId,
    String? successorUid,
  });

  Future<void> deleteClan({
    required AuthUser user,
    required String clanId,
    required String confirmName,
  });

  /// Xoá hẳn tài khoản đang đăng nhập: rời nhà và họ, xoá dữ liệu riêng và
  /// tài khoản đăng nhập. Là quản trị duy nhất thì máy chủ từ chối kèm lời
  /// nhắn (trao quyền hoặc xoá nhà, xoá họ trước).
  Future<void> deleteMyAccount({required AuthUser user});

  /// Quản trị họ gắn tài khoản [uid] với người [personId] trên cây của họ
  /// [clanId]. Máy chủ kiểm người gọi là quản trị, người có thật trên cây và
  /// chưa có tài khoản khác gắn vào. Luật Firestore không cho ghi thẳng
  /// `personId`, nên đây là đường duy nhất.
  Future<void> setClanMemberPersonId({
    required AuthUser user,
    required String clanId,
    required String uid,
    required String personId,
  });
}

/// Gọi 4 hàm Cloud Functions callable vùng `asia-southeast1` để rời/xoá nhà
/// và dòng họ.
class CloudFunctionsMembershipClient implements SpaceMembershipClient {
  CloudFunctionsMembershipClient({
    FirebaseFunctions? functions,
    @visibleForTesting CallableInvoker? caller,
    this.timeout = const Duration(seconds: 20),
  })  : _functions = functions,
        _caller = caller;

  final FirebaseFunctions? _functions;
  final CallableInvoker? _caller;
  final Duration timeout;

  static const _region = 'asia-southeast1';

  Future<Map<String, dynamic>> _call(
    String name,
    Map<String, dynamic> payload,
  ) async {
    try {
      if (_caller != null) {
        return await _caller(name, payload).timeout(timeout);
      }
      final fn = _functions ?? FirebaseFunctions.instanceFor(region: _region);
      final callable = fn.httpsCallable(
        name,
        options: HttpsCallableOptions(timeout: timeout),
      );
      final result = await callable.call<dynamic>(payload).timeout(timeout);
      return _toMap(result.data);
    } on MembershipCallFailureException {
      rethrow;
    } on TimeoutException {
      throw const MembershipCallFailureException(
        'Chưa kết nối được. Kiểm tra mạng rồi thử lại.',
        code: 'deadline-exceeded',
      );
    } on FirebaseFunctionsException catch (e) {
      throw _mapFunctionsException(e);
    } catch (e) {
      final raw = e.toString().toLowerCase();
      if (raw.contains('socketexception') ||
          raw.contains('failed host lookup') ||
          raw.contains('failed to fetch') ||
          raw.contains('network') ||
          raw.contains('connection')) {
        throw const MembershipCallFailureException(
          'Chưa có mạng. Kết nối rồi thử lại.',
          code: 'unavailable',
        );
      }
      throw const MembershipCallFailureException(
        'Có lỗi xảy ra. Bạn thử lại sau ít phút nhé.',
        code: 'unknown',
      );
    }
  }

  static Map<String, dynamic> _toMap(dynamic raw) {
    if (raw == null) return const <String, dynamic>{};
    if (raw is Map) {
      return <String, dynamic>{
        for (final entry in raw.entries) entry.key.toString(): entry.value,
      };
    }
    throw const MembershipCallFailureException(
      'Có lỗi xảy ra. Bạn thử lại sau ít phút nhé.',
      code: 'internal',
    );
  }

  static MembershipCallFailureException _mapFunctionsException(
    FirebaseFunctionsException e,
  ) {
    switch (e.code) {
      case 'unimplemented':
      case 'not-found':
        return MembershipCallFailureException(
          'Tính năng rời hoặc xoá nhóm chưa sẵn sàng. Bạn thử lại sau nhé.',
          code: e.code,
        );
      case 'unavailable':
      case 'deadline-exceeded':
        return MembershipCallFailureException(
          'Chưa kết nối được. Kiểm tra mạng rồi thử lại.',
          code: e.code,
        );
      case 'unauthenticated':
        return MembershipCallFailureException(
          'Bạn cần đăng nhập lại rồi thử lại.',
          code: e.code,
        );
      case 'permission-denied':
        return MembershipCallFailureException(
          'Bạn chưa có quyền thực hiện thao tác này.',
          code: e.code,
        );
      case 'invalid-argument':
        final msg = e.message?.trim() ?? '';
        final usable = msg.isNotEmpty &&
            !msg.startsWith('[') &&
            msg != 'INVALID_ARGUMENT' &&
            msg.toLowerCase() != 'invalid argument' &&
            msg.contains(' ');
        return MembershipCallFailureException(
          usable ? msg : 'Thông tin chưa hợp lệ. Kiểm tra lại.',
          code: e.code,
        );
      case 'failed-precondition':
        final msg = e.message?.trim() ?? '';
        final usable = msg.isNotEmpty &&
            !msg.startsWith('[') &&
            msg != 'FAILED_PRECONDITION' &&
            msg.toLowerCase() != 'failed precondition' &&
            msg.contains(' ');
        return MembershipCallFailureException(
          usable ? msg : 'Hãy chọn người quản trị thay bạn trước khi rời.',
          code: e.code,
        );
      default:
        return MembershipCallFailureException(
          'Có lỗi xảy ra. Bạn thử lại sau ít phút nhé.',
          code: e.code,
        );
    }
  }

  @override
  Future<void> leaveFamily({
    required AuthUser user,
    required String familyId,
    String? successorUid,
  }) async {
    final cleanSuccessor = successorUid?.trim() ?? '';
    await _call('leaveFamily', {
      'familyId': familyId,
      if (cleanSuccessor.isNotEmpty) 'successorUid': cleanSuccessor,
    });
  }

  @override
  Future<void> deleteFamily({
    required AuthUser user,
    required String familyId,
    required String confirmName,
  }) async {
    await _call('deleteFamily', {
      'familyId': familyId,
      'confirmName': confirmName,
    });
  }

  @override
  Future<void> deleteMyAccount({required AuthUser user}) async {
    await _call('deleteMyAccount', const <String, dynamic>{});
  }

  @override
  Future<void> leaveClan({
    required AuthUser user,
    required String clanId,
    String? successorUid,
  }) async {
    final cleanSuccessor = successorUid?.trim() ?? '';
    await _call('leaveClan', {
      'clanId': clanId,
      if (cleanSuccessor.isNotEmpty) 'successorUid': cleanSuccessor,
    });
  }

  @override
  Future<void> deleteClan({
    required AuthUser user,
    required String clanId,
    required String confirmName,
  }) async {
    await _call('deleteClan', {
      'clanId': clanId,
      'confirmName': confirmName,
    });
  }

  @override
  Future<void> setClanMemberPersonId({
    required AuthUser user,
    required String clanId,
    required String uid,
    required String personId,
  }) async {
    await _call('setClanMemberPersonId', {
      'clanId': clanId,
      'uid': uid,
      'personId': personId,
    });
  }
}

class _SpaceMeta {
  const _SpaceMeta({
    required this.rootCollection,
    required this.invitesCollection,
    required this.pointerField,
    required this.otherPointerField,
    required this.defaultName,
    required this.invalidIdMessage,
    required this.soleMemberLeaveMessage,
    required this.onlyAdminDeleteMessage,
    required this.otherMembersDeleteMessage,
    required this.confirmNameMismatchMessage,
    required this.invalidSuccessorMemberMessage,
    required this.noOtherMemberForSuccessorMessage,
  });

  final String rootCollection;
  final String invitesCollection;
  final String pointerField;
  final String otherPointerField;
  final String defaultName;
  final String invalidIdMessage;
  final String soleMemberLeaveMessage;
  final String onlyAdminDeleteMessage;
  final String otherMembersDeleteMessage;
  final String confirmNameMismatchMessage;
  final String invalidSuccessorMemberMessage;
  final String noOtherMemberForSuccessorMessage;
}

const _familyMeta = _SpaceMeta(
  rootCollection: 'families',
  invitesCollection: 'invites',
  pointerField: 'familyId',
  otherPointerField: 'clanId',
  defaultName: 'Gia đình',
  invalidIdMessage: 'Mã mời không hợp lệ.',
  soleMemberLeaveMessage:
      'Chỉ còn mình bạn trong nhà. Hãy dùng chức năng Xoá nhà.',
  onlyAdminDeleteMessage: 'Chỉ quản trị mới được xoá nhà.',
  otherMembersDeleteMessage:
      'Nhà vẫn còn thành viên khác. Hãy trao quyền quản trị rồi rời nhà.',
  confirmNameMismatchMessage: 'Tên nhà xác nhận chưa khớp.',
  invalidSuccessorMemberMessage:
      'Người được chọn không phải là thành viên trong nhà.',
  noOtherMemberForSuccessorMessage:
      'Nhà không còn thành viên nào khác để trao quyền.',
);

const _clanMeta = _SpaceMeta(
  rootCollection: 'clans',
  invitesCollection: 'clanInvites',
  pointerField: 'clanId',
  otherPointerField: 'familyId',
  defaultName: 'Dòng họ',
  invalidIdMessage: 'Mã dòng họ không hợp lệ.',
  soleMemberLeaveMessage:
      'Chỉ còn mình bạn trong họ. Hãy dùng chức năng Xoá họ.',
  onlyAdminDeleteMessage: 'Chỉ quản trị mới được xoá họ.',
  otherMembersDeleteMessage:
      'Họ vẫn còn thành viên khác. Hãy trao quyền quản trị rồi rời họ.',
  confirmNameMismatchMessage: 'Tên dòng họ xác nhận chưa khớp.',
  invalidSuccessorMemberMessage:
      'Người được chọn không phải là thành viên trong họ.',
  noOtherMemberForSuccessorMessage:
      'Họ không còn thành viên nào khác để trao quyền.',
);

/// Giả lập toàn bộ luật rời / trao quyền / xoá không gian của `membership.ts`
/// trên [RemoteStore] và [MemoryStorageBackend] cho kiểm thử tự động.
class MemorySpaceMembershipClient implements SpaceMembershipClient {
  MemorySpaceMembershipClient({
    required RemoteStore remote,
    MemoryStorageBackend? storageBackend,
    MemoryBackend? backend,
    String deviceId = 'memory_callable',
  })  : _remote = remote,
        _storageBackend = storageBackend,
        _backend = backend ?? (remote is MemoryRemoteStore ? remote.backend : null),
        _deviceId = deviceId;

  final RemoteStore _remote;
  final MemoryStorageBackend? _storageBackend;
  final MemoryBackend? _backend;
  final String _deviceId;

  static bool _isValidDocId(String id) =>
      id.isNotEmpty &&
      !id.contains('/') &&
      !id.contains('\\') &&
      id != '.' &&
      id != '..';

  static String _normalizeName(String raw) =>
      normalizeVietnameseNfc(raw).trim().toLowerCase();

  static String _extractSettingsName(Map<String, dynamic>? data) {
    if (data == null) return '';
    final direct = data['name'];
    if (direct is String && direct.trim().isNotEmpty) return direct.trim();
    final value = data['value'];
    if (value is Map) {
      final nested = value['name'];
      if (nested is String && nested.trim().isNotEmpty) return nested.trim();
    }
    return '';
  }

  RemoteOp? _cleanUserPointerOp({
    required Map<String, dynamic>? userDoc,
    required String uid,
    required String spaceId,
    required _SpaceMeta meta,
  }) {
    if (userDoc == null) return null;
    final current = (userDoc[meta.pointerField] as String? ?? '').trim();
    if (current != spaceId) return null;
    final other = (userDoc[meta.otherPointerField] as String? ?? '').trim();
    if (other.isNotEmpty) {
      return UpsertOp('users', uid, {meta.pointerField: null}, merge: true);
    }
    return DeleteOp('users', uid);
  }

  Future<void> _leaveSpace({
    required AuthUser user,
    required String spaceId,
    required _SpaceMeta meta,
    String? successorUid,
  }) async {
    final uid = user.uid.trim();
    if (uid.isEmpty) {
      throw const MembershipCallFailureException(
        'Cần đăng nhập trước khi thực hiện thao tác này.',
        code: 'unauthenticated',
      );
    }
    final cleanSpaceId = spaceId.trim();
    if (!_isValidDocId(cleanSpaceId)) {
      throw MembershipCallFailureException(
        meta.invalidIdMessage,
        code: 'failed-precondition',
      );
    }
    final cleanSuccessor = successorUid?.trim() ?? '';
    final hasSuccessor = cleanSuccessor.isNotEmpty;

    final userDoc = await _remote.getDoc('users', uid);
    final spaceDoc = await _remote.getDoc(meta.rootCollection, cleanSpaceId);
    final membersPath = '${meta.rootCollection}/$cleanSpaceId/members';
    final members = await _remote.fetchAll(membersPath, serverOnly: true);

    final callerDoc = members[uid];
    if (callerDoc == null) {
      final userOp = _cleanUserPointerOp(
        userDoc: userDoc,
        uid: uid,
        spaceId: cleanSpaceId,
        meta: meta,
      );
      if (userOp != null) {
        await _remote.apply([userOp], deviceId: _deviceId);
      }
      return;
    }

    if (spaceDoc == null) {
      final ops = <RemoteOp>[
        DeleteOp(membersPath, uid),
        if (_cleanUserPointerOp(
              userDoc: userDoc,
              uid: uid,
              spaceId: cleanSpaceId,
              meta: meta,
            )
            case final userOp?)
          userOp,
      ];
      await _remote.apply(ops, deviceId: _deviceId);
      return;
    }

    final callerLevel = (callerDoc['level'] as String? ?? '').trim();
    final otherEntries = [
      for (final e in members.entries)
        if (e.key != uid) e,
    ];
    final otherAdmins = [
      for (final e in otherEntries)
        if ((e.value['level'] as String? ?? '').trim() == 'admin') e,
    ];

    if (callerLevel != 'admin' && hasSuccessor) {
      throw const MembershipCallFailureException(
        'Chỉ quản trị mới được trao quyền quản trị.',
        code: 'permission-denied',
      );
    }

    if (callerLevel == 'admin' && otherEntries.isEmpty) {
      if (hasSuccessor) {
        throw MembershipCallFailureException(
          meta.noOtherMemberForSuccessorMessage,
          code: 'invalid-argument',
        );
      }
      throw MembershipCallFailureException(
        meta.soleMemberLeaveMessage,
        code: 'failed-precondition',
      );
    }

    final ops = <RemoteOp>[];

    if (callerLevel == 'admin' && otherAdmins.isEmpty) {
      if (!hasSuccessor) {
        throw const MembershipCallFailureException(
          'Hãy chọn người quản trị thay bạn trước khi rời.',
          code: 'failed-precondition',
        );
      }
      if (!_isValidDocId(cleanSuccessor) || cleanSuccessor == uid) {
        throw const MembershipCallFailureException(
          'Người được chọn không hợp lệ.',
          code: 'invalid-argument',
        );
      }
      if (!members.containsKey(cleanSuccessor)) {
        throw MembershipCallFailureException(
          meta.invalidSuccessorMemberMessage,
          code: 'failed-precondition',
        );
      }
      ops.add(
        UpsertOp(
          membersPath,
          cleanSuccessor,
          const {'level': 'admin'},
          merge: true,
        ),
      );
    } else if (callerLevel == 'admin' &&
        otherAdmins.isNotEmpty &&
        hasSuccessor) {
      if (!_isValidDocId(cleanSuccessor) ||
          cleanSuccessor == uid ||
          !members.containsKey(cleanSuccessor)) {
        throw const MembershipCallFailureException(
          'Người được chọn quản trị thay không tồn tại trong nhóm.',
          code: 'invalid-argument',
        );
      }
      ops.add(
        UpsertOp(
          membersPath,
          cleanSuccessor,
          const {'level': 'admin'},
          merge: true,
        ),
      );
    }

    ops.add(DeleteOp(membersPath, uid));
    final userOp = _cleanUserPointerOp(
      userDoc: userDoc,
      uid: uid,
      spaceId: cleanSpaceId,
      meta: meta,
    );
    if (userOp != null) ops.add(userOp);
    await _remote.apply(ops, deviceId: _deviceId);
  }

  Future<void> _deleteSpace({
    required AuthUser user,
    required String spaceId,
    required String confirmName,
    required _SpaceMeta meta,
  }) async {
    final uid = user.uid.trim();
    if (uid.isEmpty) {
      throw const MembershipCallFailureException(
        'Cần đăng nhập trước khi thực hiện thao tác này.',
        code: 'unauthenticated',
      );
    }
    final cleanSpaceId = spaceId.trim();
    if (!_isValidDocId(cleanSpaceId)) {
      throw MembershipCallFailureException(
        meta.invalidIdMessage,
        code: 'failed-precondition',
      );
    }

    final userDoc = await _remote.getDoc('users', uid);
    final spaceDoc = await _remote.getDoc(meta.rootCollection, cleanSpaceId);
    final settingsDoc = await _remote.getDoc(
      '${meta.rootCollection}/$cleanSpaceId/spaceSettings',
      'value',
    );
    final membersPath = '${meta.rootCollection}/$cleanSpaceId/members';
    final members = await _remote.fetchAll(membersPath, serverOnly: true);
    final invites = await _remote.fetchAll(
      meta.invitesCollection,
      serverOnly: true,
    );

    if (spaceDoc == null) {
      final userOp = _cleanUserPointerOp(
        userDoc: userDoc,
        uid: uid,
        spaceId: cleanSpaceId,
        meta: meta,
      );
      if (userOp != null) {
        await _remote.apply([userOp], deviceId: _deviceId);
      }
      return;
    }

    final callerDoc = members[uid];
    final callerLevel = (callerDoc?['level'] as String? ?? '').trim();
    if (callerDoc == null || callerLevel != 'admin') {
      throw MembershipCallFailureException(
        meta.onlyAdminDeleteMessage,
        code: 'permission-denied',
      );
    }

    if (members.length != 1) {
      throw MembershipCallFailureException(
        meta.otherMembersDeleteMessage,
        code: 'failed-precondition',
      );
    }

    final settingsName = _extractSettingsName(settingsDoc);
    final spaceDocName = (spaceDoc['name'] as String? ?? '').trim();
    final expectedName = settingsName.isNotEmpty
        ? settingsName
        : (spaceDocName.isNotEmpty ? spaceDocName : meta.defaultName);

    if (_normalizeName(confirmName) != _normalizeName(expectedName)) {
      throw MembershipCallFailureException(
        meta.confirmNameMismatchMessage,
        code: 'invalid-argument',
      );
    }

    final ops = <RemoteOp>[
      DeleteOp(meta.rootCollection, cleanSpaceId),
      for (final inv in invites.entries)
        if ((inv.value[meta.pointerField] as String? ?? '').trim() ==
            cleanSpaceId)
          DeleteOp(meta.invitesCollection, inv.key),
      if (_cleanUserPointerOp(
            userDoc: userDoc,
            uid: uid,
            spaceId: cleanSpaceId,
            meta: meta,
          )
          case final userOp?)
        userOp,
    ];
    await _remote.apply(ops, deviceId: _deviceId);

    final prefix = '${meta.rootCollection}/$cleanSpaceId/';
    if (_backend != null) {
      _backend.deleteCollectionPrefix(prefix, deviceId: _deviceId);
    } else {
      await _deleteKnownSubcollections(cleanSpaceId, meta);
    }

    await _deleteStoragePrefix(prefix);
  }

  Future<void> _deleteKnownSubcollections(
    String spaceId,
    _SpaceMeta meta,
  ) async {
    final collections = <String>{
      'members',
      'spaceSettings',
      'sosAlerts',
      'sentReminders',
      for (final r in syncRoutes.values) r.collection,
      if (meta.rootCollection == 'families')
        for (final r in familyVirtualRoutes.values) r.collection,
      if (meta.rootCollection == 'clans')
        for (final r in clanVirtualRoutes.values) r.collection,
    };
    final ops = <RemoteOp>[];
    for (final coll in collections) {
      final path = '${meta.rootCollection}/$spaceId/$coll';
      try {
        final docs = await _remote.fetchAll(path, serverOnly: true);
        for (final id in docs.keys) {
          ops.add(DeleteOp(path, id));
        }
      } catch (_) {}
    }
    if (ops.isNotEmpty) {
      await _remote.apply(ops, deviceId: _deviceId);
    }
  }

  Future<void> _deleteStoragePrefix(String prefix) async {
    final storage = _storageBackend;
    if (storage == null) return;
    final cleanPrefix = normalizeStorageObjectPath(prefix);
    final normalized = cleanPrefix.endsWith('/') ? cleanPrefix : '$cleanPrefix/';
    final targets = [
      for (final path in storage.paths)
        if (path.startsWith(normalized)) path,
    ];
    for (final path in targets) {
      try {
        await storage.delete(path);
      } on StorageNotFoundException {
        // Bỏ qua tệp không còn trên Storage.
      }
    }
  }

  @override
  Future<void> leaveFamily({
    required AuthUser user,
    required String familyId,
    String? successorUid,
  }) =>
      _leaveSpace(
        user: user,
        spaceId: familyId,
        meta: _familyMeta,
        successorUid: successorUid,
      );

  @override
  Future<void> deleteFamily({
    required AuthUser user,
    required String familyId,
    required String confirmName,
  }) =>
      _deleteSpace(
        user: user,
        spaceId: familyId,
        confirmName: confirmName,
        meta: _familyMeta,
      );

  @override
  Future<void> leaveClan({
    required AuthUser user,
    required String clanId,
    String? successorUid,
  }) =>
      _leaveSpace(
        user: user,
        spaceId: clanId,
        meta: _clanMeta,
        successorUid: successorUid,
      );

  @override
  Future<void> deleteClan({
    required AuthUser user,
    required String clanId,
    required String confirmName,
  }) =>
      _deleteSpace(
        user: user,
        spaceId: clanId,
        confirmName: confirmName,
        meta: _clanMeta,
      );

  /// Giả lập `setClanMemberPersonId` của `clan_members.ts`.
  @override
  Future<void> setClanMemberPersonId({
    required AuthUser user,
    required String clanId,
    required String uid,
    required String personId,
  }) async {
    final l10n = appL10n;
    final callerUid = user.uid.trim();
    if (callerUid.isEmpty) {
      throw MembershipCallFailureException(
        l10n.clanLinkSignInFirst,
        code: 'unauthenticated',
      );
    }
    final cid = clanId.trim();
    final targetUid = uid.trim();
    final pid = personId.trim();
    if (!_isValidDocId(cid) ||
        !_isValidDocId(targetUid) ||
        !_isValidDocId(pid)) {
      throw MembershipCallFailureException(
        l10n.clanLinkBadInput,
        code: 'invalid-argument',
      );
    }
    final membersPath = 'clans/$cid/members';
    final members = await _remote.fetchAll(membersPath, serverOnly: true);
    if (members[callerUid]?['level'] != 'admin') {
      throw MembershipCallFailureException(
        l10n.clanLinkAdminOnly,
        code: 'permission-denied',
      );
    }
    final target = members[targetUid];
    if (target == null) {
      throw MembershipCallFailureException(
        l10n.clanLinkMemberMissing,
        code: 'failed-precondition',
      );
    }
    final person = await _remote.getDoc('clans/$cid/clanPersons', pid);
    if (person == null) {
      throw MembershipCallFailureException(
        l10n.clanLinkPersonMissing,
        code: 'failed-precondition',
      );
    }
    final taken = members.entries
        .any((m) => m.key != targetUid && m.value['personId'] == pid);
    if (taken) {
      throw MembershipCallFailureException(
        l10n.clanLinkPersonTaken,
        code: 'failed-precondition',
      );
    }
    if (target['personId'] == pid) return;
    await _remote.apply([
      UpsertOp(membersPath, targetUid, {'personId': pid}, merge: true),
    ], deviceId: _deviceId);
  }

  @override
  Future<void> deleteMyAccount({required AuthUser user}) async {
    throw const MembershipCallFailureException(
      'Xoá tài khoản cần đăng nhập và có mạng.',
      code: 'failed-precondition',
    );
  }
}
