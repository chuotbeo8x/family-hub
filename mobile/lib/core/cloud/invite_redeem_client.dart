import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';

import '../auth/auth_service.dart';
import '../l10n/app_locale.dart';
import '../sync/remote_store.dart';

enum JoinResult { joined, notFound, expired, used, alreadyMember }

enum SeniorInviteStatus { joined, notFound, expired, used, notSeniorInvite }

/// Lỗi khi gọi Cloud Function kiểm tra mã mời.
class InviteCallFailureException implements Exception {
  const InviteCallFailureException(
    this.messageVi, {
    this.code = 'unknown',
  });

  final String messageVi;
  final String code;

  @override
  String toString() => 'InviteCallFailureException($code: $messageVi)';
}

enum InvitePreviewStatus { ok, notFound, expired, used, senior, alreadyMember }

/// Thông tin xem trước mã mời gia đình (L-006). Chỉ có tên nhà, tên người tạo
/// mã và tên hồ sơ đã gắn; không bao giờ có danh sách người trong nhà.
class FamilyInvitePreview {
  const FamilyInvitePreview({
    required this.status,
    this.familyName,
    this.adminName,
    this.targetName,
  });

  final InvitePreviewStatus status;
  final String? familyName;
  final String? adminName;
  final String? targetName;
}

class FamilyInviteRedeemResponse {
  const FamilyInviteRedeemResponse({
    required this.result,
    this.familyId,
    this.familyName = 'Gia đình', // l10n-ignore: saved default name
    this.memberCount = 0,
    this.personId,
    this.level = 'member',
    this.memberName,
  });

  final JoinResult result;
  final String? familyId;
  final String familyName;
  final int memberCount;
  final String? personId;
  final String level;
  final String? memberName;
}

class ClanInviteRedeemResponse {
  const ClanInviteRedeemResponse({
    required this.result,
    this.clanId,
    this.clanName = 'Dòng họ', // l10n-ignore: saved default name
    this.personId,
    this.level = 'member',
    this.duties = const [],
    this.branchKey = '',
    this.memberName,
    this.targetPersonId,
  });

  final JoinResult result;
  final String? clanId;
  final String clanName;
  final String? personId;
  final String level;
  final List<String> duties;
  final String branchKey;
  final String? memberName;
  final String? targetPersonId;
}

class SeniorInviteRedeemResponse {
  const SeniorInviteRedeemResponse({
    required this.status,
    this.customToken,
    this.seniorUid,
    this.familyId,
    this.familyName = 'Gia đình', // l10n-ignore: saved default name
    this.personId,
    this.memberName,
  });

  final SeniorInviteStatus status;
  final String? customToken;
  final String? seniorUid;
  final String? familyId;
  final String familyName;
  final String? personId;
  final String? memberName;
}

abstract class InviteRedeemClient {
  Future<FamilyInviteRedeemResponse> redeemFamilyInvite({
    required AuthUser user,
    required String code,
    required String fallbackPersonId,
    required String displayName,
  });

  Future<ClanInviteRedeemResponse> redeemClanInvite({
    required AuthUser user,
    required String code,
    required String fallbackPersonId,
    required String displayName,
  });

  Future<SeniorInviteRedeemResponse> redeemSeniorInvite({
    required String code,
  });

  /// Xem trước mã mời gia đình, không ghi gì (L-006).
  Future<FamilyInvitePreview> previewFamilyInvite({
    required AuthUser user,
    required String code,
  });
}

typedef CallableInvoker = Future<Map<String, dynamic>> Function(
  String functionName,
  Map<String, dynamic> payload,
);

/// Gọi ba hàm Cloud Functions callable vùng `asia-southeast1` để đổi mã mời.
class CloudFunctionsInviteClient implements InviteRedeemClient {
  CloudFunctionsInviteClient({
    FirebaseFunctions? functions,
    CallableInvoker? caller,
    this.timeout = const Duration(seconds: 15),
  })  : _functions = functions,
        _caller = caller;

  final FirebaseFunctions? _functions;
  final CallableInvoker? _caller;
  final Duration timeout;

  static const _region = 'asia-southeast1';

  Future<Map<String, dynamic>> _call(
    String name,
    Map<String, dynamic> rawPayload,
  ) async {
    final payload = withAppLang(rawPayload);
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
    } on InviteCallFailureException {
      rethrow;
    } on TimeoutException {
      throw InviteCallFailureException(
        appL10n.cloudErrNotConnected,
        code: 'deadline-exceeded',
      );
    } on FirebaseFunctionsException catch (e) {
      throw _mapFunctionsException(e);
    } catch (e) {
      final raw = e.toString().toLowerCase();
      if (raw.contains('socketexception') ||
          raw.contains('failed host lookup') ||
          raw.contains('network') ||
          raw.contains('connection')) {
        throw InviteCallFailureException(
          appL10n.cloudErrNoNetwork,
          code: 'unavailable',
        );
      }
      throw InviteCallFailureException(
        appL10n.inviteCheckFailed,
        code: 'unknown',
      );
    }
  }

  static InviteCallFailureException _mapFunctionsException(
    FirebaseFunctionsException e,
  ) {
    switch (e.code) {
      case 'unimplemented':
      case 'not-found':
        return InviteCallFailureException(
          appL10n.inviteNotReady,
          code: e.code,
        );
      case 'unavailable':
      case 'deadline-exceeded':
        return InviteCallFailureException(
          appL10n.cloudErrNotConnected,
          code: e.code,
        );
      case 'unauthenticated':
        return InviteCallFailureException(
          appL10n.cloudErrSignInAgain,
          code: e.code,
        );
      case 'resource-exhausted':
        // Nhập sai mã quá nhiều lần: mã ghép máy ông bà (B-002) hoặc mã mời nhà/họ.
        return InviteCallFailureException(
          appL10n.seniorInviteTooManyTries,
          code: e.code,
        );
      case 'invalid-argument':
        return InviteCallFailureException(
          appL10n.inviteBadFormat,
          code: e.code,
        );
      case 'failed-precondition':
        final msg = e.message?.trim() ?? '';
        final usable = msg.isNotEmpty &&
            !msg.startsWith('[') &&
            msg != 'FAILED_PRECONDITION' &&
            msg.contains(' ');
        return InviteCallFailureException(
          usable
              ? msg
              : appL10n.inviteInOtherSpace,
          code: e.code,
        );
      default:
        return InviteCallFailureException(
          appL10n.inviteCheckFailed,
          code: e.code,
        );
    }
  }

  static Map<String, dynamic> _toMap(dynamic raw) {
    if (raw is Map) {
      return <String, dynamic>{
        for (final entry in raw.entries) entry.key.toString(): entry.value,
      };
    }
    throw InviteCallFailureException(
      appL10n.cloudErrTryLater,
      code: 'internal',
    );
  }

  static JoinResult _parseJoinResult(Object? raw) => switch (raw) {
        'joined' => JoinResult.joined,
        'expired' => JoinResult.expired,
        'used' => JoinResult.used,
        'alreadyMember' => JoinResult.alreadyMember,
        _ => JoinResult.notFound,
      };

  static SeniorInviteStatus _parseSeniorStatus(Object? raw) => switch (raw) {
        'joined' => SeniorInviteStatus.joined,
        'expired' => SeniorInviteStatus.expired,
        'used' => SeniorInviteStatus.used,
        'notSeniorInvite' => SeniorInviteStatus.notSeniorInvite,
        _ => SeniorInviteStatus.notFound,
      };

  static String? _nonEmptyString(Object? raw) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static InvitePreviewStatus _parsePreviewStatus(Object? raw) => switch (raw) {
        'ok' => InvitePreviewStatus.ok,
        'expired' => InvitePreviewStatus.expired,
        'used' => InvitePreviewStatus.used,
        'senior' => InvitePreviewStatus.senior,
        'alreadyMember' => InvitePreviewStatus.alreadyMember,
        _ => InvitePreviewStatus.notFound,
      };

  @override
  Future<FamilyInvitePreview> previewFamilyInvite({
    required AuthUser user,
    required String code,
  }) async {
    final data = await _call('previewFamilyInvite', {'code': code});
    return FamilyInvitePreview(
      status: _parsePreviewStatus(data['status']),
      familyName: _nonEmptyString(data['familyName']),
      adminName: _nonEmptyString(data['adminName']),
      targetName: _nonEmptyString(data['targetName']),
    );
  }

  @override
  Future<FamilyInviteRedeemResponse> redeemFamilyInvite({
    required AuthUser user,
    required String code,
    required String fallbackPersonId,
    required String displayName,
  }) async {
    final data = await _call('redeemFamilyInvite', {
      'code': code,
      'personId': fallbackPersonId,
      'displayName': displayName,
    });
    final countRaw = data['memberCount'];
    return FamilyInviteRedeemResponse(
      result: _parseJoinResult(data['status']),
      familyId: _nonEmptyString(data['familyId']),
      familyName: _nonEmptyString(data['familyName']) ?? 'Gia đình', // l10n-ignore: saved default name
      memberCount: countRaw is num ? countRaw.toInt() : 0,
      personId: _nonEmptyString(data['personId']),
      level: _nonEmptyString(data['level']) ?? 'member',
      memberName: _nonEmptyString(data['memberName']),
    );
  }

  @override
  Future<ClanInviteRedeemResponse> redeemClanInvite({
    required AuthUser user,
    required String code,
    required String fallbackPersonId,
    required String displayName,
  }) async {
    final data = await _call('redeemClanInvite', {
      'code': code,
      'personId': fallbackPersonId,
      'displayName': displayName,
    });
    final rawDuties = data['duties'];
    final duties = rawDuties is List
        ? [
            for (final d in rawDuties)
              if (d != null && '$d'.isNotEmpty) '$d',
          ]
        : const <String>[];
    return ClanInviteRedeemResponse(
      result: _parseJoinResult(data['status']),
      clanId: _nonEmptyString(data['clanId']),
      clanName: _nonEmptyString(data['clanName']) ?? 'Dòng họ', // l10n-ignore: saved default name
      personId: _nonEmptyString(data['personId']),
      level: _nonEmptyString(data['level']) ?? 'member',
      duties: duties,
      branchKey: data['branchKey'] is String ? data['branchKey'] as String : '',
      memberName: _nonEmptyString(data['memberName']),
      targetPersonId: _nonEmptyString(data['targetPersonId']),
    );
  }

  @override
  Future<SeniorInviteRedeemResponse> redeemSeniorInvite({
    required String code,
  }) async {
    final data = await _call('redeemSeniorInvite', {'code': code});
    return SeniorInviteRedeemResponse(
      status: _parseSeniorStatus(data['status']),
      customToken: _nonEmptyString(data['customToken']),
      seniorUid: _nonEmptyString(data['seniorUid']),
      familyId: _nonEmptyString(data['familyId']),
      familyName: _nonEmptyString(data['familyName']) ?? 'Gia đình', // l10n-ignore: saved default name
      personId: _nonEmptyString(data['personId']),
      memberName: _nonEmptyString(data['memberName']),
    );
  }
}

/// Giả lập logic kiểm tra mã mời phía server trên [RemoteStore] cho test.
class MemoryInviteRedeemClient implements InviteRedeemClient {
  MemoryInviteRedeemClient({
    required RemoteStore remote,
    DateTime Function()? now,
    String deviceId = 'memory_callable',
  })  : _remote = remote,
        _now = now ?? DateTime.now,
        _deviceId = deviceId;

  final RemoteStore _remote;
  final DateTime Function() _now;
  final String _deviceId;
  int _seniorCounter = 0;

  static String _normalizeCode(String code) => code.trim().toUpperCase();

  static bool _isValidId(String? id) =>
      id != null &&
      id.isNotEmpty &&
      !id.contains('/') &&
      id != '.' &&
      id != '..';

  DateTime? _parseExpiry(Map<String, dynamic> invite) {
    final rawMs = invite['expiresAtMs'];
    if (rawMs is num) {
      return DateTime.fromMillisecondsSinceEpoch(rawMs.toInt(), isUtc: true);
    }
    final rawIso = invite['expiresAt'];
    if (rawIso is String) return DateTime.tryParse(rawIso);
    return null;
  }

  Future<({String name, int memberCount})> _readFamilySummary(
    String fid,
  ) async {
    var name = 'Gia đình'; // l10n-ignore: saved default name
    var memberCount = 0;
    try {
      final fam = await _remote.getDoc('families', fid);
      final rawName = fam?['name'];
      if (rawName is String && rawName.trim().isNotEmpty) {
        name = rawName.trim();
      }
    } catch (_) {}
    try {
      final members = await _remote.fetchAll('families/$fid/members');
      memberCount = members.length;
    } catch (_) {}
    return (name: name, memberCount: memberCount);
  }

  Future<String> _readClanName(String cid) async {
    try {
      final clan = await _remote.getDoc('clans', cid);
      final rawName = clan?['name'];
      if (rawName is String && rawName.trim().isNotEmpty) {
        return rawName.trim();
      }
    } catch (_) {}
    return 'Dòng họ'; // l10n-ignore: saved default name
  }

  @override
  Future<FamilyInvitePreview> previewFamilyInvite({
    required AuthUser user,
    required String code,
  }) async {
    final c = _normalizeCode(code);
    if (!_isValidId(c)) {
      return const FamilyInvitePreview(status: InvitePreviewStatus.notFound);
    }
    final invite = await _remote.getDoc('invites', c);
    final fid = invite?['familyId'];
    if (invite == null || fid is! String || !_isValidId(fid)) {
      return const FamilyInvitePreview(status: InvitePreviewStatus.notFound);
    }
    final fam = await _remote.getDoc('families', fid);
    if (fam == null) {
      return const FamilyInvitePreview(status: InvitePreviewStatus.notFound);
    }
    final rawName = fam['name'];
    final familyName = rawName is String && rawName.trim().isNotEmpty
        ? rawName.trim()
        : 'Gia đình'; // l10n-ignore: saved default name
    if (await _remote.getDoc('families/$fid/members', user.uid) != null) {
      return FamilyInvitePreview(
        status: InvitePreviewStatus.alreadyMember,
        familyName: familyName,
      );
    }
    if (invite['presetLevel'] == 'senior') {
      return const FamilyInvitePreview(status: InvitePreviewStatus.senior);
    }
    final expiresAt = _parseExpiry(invite);
    if (expiresAt == null || !expiresAt.isAfter(_now())) {
      return const FamilyInvitePreview(status: InvitePreviewStatus.expired);
    }
    final uses = invite['uses'];
    final maxUses = invite['maxUses'];
    if (uses is! num || maxUses is! num || uses >= maxUses) {
      return const FamilyInvitePreview(status: InvitePreviewStatus.used);
    }
    String? adminName;
    final createdBy = invite['createdBy'];
    if (createdBy is String && _isValidId(createdBy)) {
      final admin = await _remote.getDoc('families/$fid/members', createdBy);
      final n = admin?['name'];
      if (n is String && n.trim().isNotEmpty) adminName = n.trim();
    }
    final t = invite['targetName'];
    return FamilyInvitePreview(
      status: InvitePreviewStatus.ok,
      familyName: familyName,
      adminName: adminName,
      targetName: t is String && t.trim().isNotEmpty ? t.trim() : null,
    );
  }

  @override
  Future<FamilyInviteRedeemResponse> redeemFamilyInvite({
    required AuthUser user,
    required String code,
    required String fallbackPersonId,
    required String displayName,
  }) async {
    final c = _normalizeCode(code);
    if (!_isValidId(c)) {
      return const FamilyInviteRedeemResponse(result: JoinResult.notFound);
    }
    final invite = await _remote.getDoc('invites', c);
    final fid = invite?['familyId'];
    if (invite == null || fid is! String || !_isValidId(fid)) {
      return const FamilyInviteRedeemResponse(result: JoinResult.notFound);
    }

    final userDoc = await _remote.getDoc('users', user.uid);
    final existingFid = userDoc?['familyId'];
    if (existingFid is String &&
        _isValidId(existingFid) &&
        existingFid != fid) {
      final otherMember =
          await _remote.getDoc('families/$existingFid/members', user.uid);
      if (otherMember != null) {
        throw InviteCallFailureException(
          appL10n.inviteInOtherFamily,
          code: 'failed-precondition',
        );
      }
    }

    final member = await _remote.getDoc('families/$fid/members', user.uid);
    if (member != null) {
      final summary = await _readFamilySummary(fid);
      final existingPerson = member['personId'];
      final rawLevel = member['level'];
      return FamilyInviteRedeemResponse(
        result: JoinResult.alreadyMember,
        familyId: fid,
        familyName: summary.name,
        memberCount: summary.memberCount,
        personId: existingPerson is String && existingPerson.isNotEmpty
            ? existingPerson
            : fallbackPersonId,
        level: rawLevel == 'admin' || rawLevel == 'senior'
            ? rawLevel as String
            : 'member',
        memberName: member['name'] as String?,
      );
    }

    if (invite['presetLevel'] == 'senior') {
      throw InviteCallFailureException(
        appL10n.onboardingSeniorCode,
        code: 'failed-precondition',
      );
    }

    final expiresAt = _parseExpiry(invite);
    if (expiresAt == null || !expiresAt.isAfter(_now())) {
      return const FamilyInviteRedeemResponse(result: JoinResult.expired);
    }
    final uses = invite['uses'];
    final maxUses = invite['maxUses'];
    if (uses is! num || maxUses is! num || uses >= maxUses) {
      return const FamilyInviteRedeemResponse(result: JoinResult.used);
    }

    final rawTarget = invite['targetPersonId'];
    var resolvedPersonId = rawTarget is String && _isValidId(rawTarget)
        ? rawTarget
        : fallbackPersonId;
    if (resolvedPersonId != fallbackPersonId) {
      // Hồ sơ gắn sẵn đã có tài khoản khác nối vào: tạo người mới (L-006).
      final members = await _remote.fetchAll('families/$fid/members');
      final taken = members.entries.any(
        (m) => m.key != user.uid && m.value['personId'] == resolvedPersonId,
      );
      if (taken) resolvedPersonId = fallbackPersonId;
    }
    final cleanName = displayName.trim().isNotEmpty
        ? displayName.trim()
        : (user.displayName?.trim().isNotEmpty == true
            ? user.displayName!.trim()
            : (user.email ?? 'Thành viên')); // l10n-ignore: saved member name

    await _remote.apply([
      IncrementOp('invites', c, 'uses', 1),
      UpsertOp('families/$fid/members', user.uid, {
        'personId': resolvedPersonId,
        'name': cleanName,
        'level': 'member',
        'joinedAt': _now().toUtc().toIso8601String(),
        'inviteCode': c,
      }),
      UpsertOp('users', user.uid, {'familyId': fid}, merge: true),
    ], deviceId: _deviceId);

    final summary = await _readFamilySummary(fid);
    return FamilyInviteRedeemResponse(
      result: JoinResult.joined,
      familyId: fid,
      familyName: summary.name,
      memberCount: summary.memberCount,
      personId: resolvedPersonId,
      level: 'member',
      memberName: cleanName,
    );
  }

  @override
  Future<ClanInviteRedeemResponse> redeemClanInvite({
    required AuthUser user,
    required String code,
    required String fallbackPersonId,
    required String displayName,
  }) async {
    final c = _normalizeCode(code);
    if (!_isValidId(c)) {
      return const ClanInviteRedeemResponse(result: JoinResult.notFound);
    }
    final invite = await _remote.getDoc('clanInvites', c);
    final cid = invite?['clanId'];
    if (invite == null || cid is! String || !_isValidId(cid)) {
      return const ClanInviteRedeemResponse(result: JoinResult.notFound);
    }

    final userDoc = await _remote.getDoc('users', user.uid);
    final existingCid = userDoc?['clanId'];
    if (existingCid is String &&
        _isValidId(existingCid) &&
        existingCid != cid) {
      final otherMember =
          await _remote.getDoc('clans/$existingCid/members', user.uid);
      if (otherMember != null) {
        throw InviteCallFailureException(
          appL10n.inviteInOtherClan,
          code: 'failed-precondition',
        );
      }
    }

    final clanName = await _readClanName(cid);
    final member = await _remote.getDoc('clans/$cid/members', user.uid);
    if (member != null) {
      final rawLevel = member['level'];
      final rawDuties = member['duties'];
      final existingPid = member['personId'];
      return ClanInviteRedeemResponse(
        result: JoinResult.alreadyMember,
        clanId: cid,
        clanName: clanName,
        personId: existingPid is String && existingPid.isNotEmpty
            ? existingPid
            : fallbackPersonId,
        level:
            rawLevel == 'admin' || rawLevel == 'manager' || rawLevel == 'viewer'
                ? rawLevel as String
                : 'member',
        duties: rawDuties is List
            ? [
                for (final d in rawDuties)
                  if (d != null && '$d'.isNotEmpty) '$d',
              ]
            : const [],
        branchKey:
            member['branchKey'] is String ? member['branchKey'] as String : '',
        memberName: member['name'] as String?,
      );
    }

    final expiresAt = _parseExpiry(invite);
    if (expiresAt == null || !expiresAt.isAfter(_now())) {
      return const ClanInviteRedeemResponse(result: JoinResult.expired);
    }
    final uses = invite['uses'];
    final maxUses = invite['maxUses'];
    if (uses is! num || maxUses is! num || uses >= maxUses) {
      return const ClanInviteRedeemResponse(result: JoinResult.used);
    }

    final rawPreset = invite['presetLevel'];
    if (rawPreset != null && rawPreset != 'member' && rawPreset != 'viewer') {
      throw InviteCallFailureException(
        appL10n.inviteClanInvalid,
        code: 'failed-precondition',
      );
    }
    final presetLevel = rawPreset == 'viewer' ? 'viewer' : 'member';
    final rawTarget = invite['targetPersonId'];
    final targetPersonId =
        rawTarget is String && _isValidId(rawTarget) ? rawTarget : null;
    final resolvedPersonId = targetPersonId ?? fallbackPersonId;
    final cleanName = displayName.trim().isNotEmpty
        ? displayName.trim()
        : (user.displayName?.trim().isNotEmpty == true
            ? user.displayName!.trim()
            : (user.email ?? 'Thành viên')); // l10n-ignore: saved member name

    await _remote.apply([
      IncrementOp('clanInvites', c, 'uses', 1),
      UpsertOp('clans/$cid/members', user.uid, {
        'personId': resolvedPersonId,
        'name': cleanName,
        'level': presetLevel,
        'duties': const <String>[],
        'branchKey': '',
        'joinedAt': _now().toUtc().toIso8601String(),
        'inviteCode': c,
      }),
      UpsertOp('users', user.uid, {'clanId': cid}, merge: true),
    ], deviceId: _deviceId);

    return ClanInviteRedeemResponse(
      result: JoinResult.joined,
      clanId: cid,
      clanName: clanName,
      personId: resolvedPersonId,
      level: presetLevel,
      duties: const [],
      branchKey: '',
      memberName: cleanName,
      targetPersonId: targetPersonId,
    );
  }

  @override
  Future<SeniorInviteRedeemResponse> redeemSeniorInvite({
    required String code,
  }) async {
    final c = _normalizeCode(code);
    if (!_isValidId(c)) {
      return const SeniorInviteRedeemResponse(
          status: SeniorInviteStatus.notFound);
    }
    final invite = await _remote.getDoc('invites', c);
    final fid = invite?['familyId'];
    if (invite == null || fid is! String || !_isValidId(fid)) {
      return const SeniorInviteRedeemResponse(
          status: SeniorInviteStatus.notFound);
    }
    if (invite['presetLevel'] != 'senior') {
      return const SeniorInviteRedeemResponse(
        status: SeniorInviteStatus.notSeniorInvite,
      );
    }
    final expiresAt = _parseExpiry(invite);
    // Giống máy chủ (B-002): mã còn hạn hơn 24 giờ coi là hết hạn, và mã chỉ
    // dùng một lần.
    if (expiresAt == null ||
        !expiresAt.isAfter(_now()) ||
        expiresAt.difference(_now()) > const Duration(hours: 24)) {
      return const SeniorInviteRedeemResponse(
          status: SeniorInviteStatus.expired);
    }
    final uses = invite['uses'];
    final maxUses = invite['maxUses'];
    if (uses is! num || maxUses is! num || uses != 0 || maxUses <= 0) {
      return const SeniorInviteRedeemResponse(status: SeniorInviteStatus.used);
    }

    final rawTarget = invite['targetPersonId'];
    final hasTarget = rawTarget is String && _isValidId(rawTarget);
    final suffix = '${_now().microsecondsSinceEpoch}_${++_seniorCounter}';
    final personId = hasTarget ? rawTarget : 'p_senior_$suffix';
    final seniorUid =
        hasTarget ? 'senior_${fid}_$personId' : 'senior_${fid}_$suffix';
    final rawTargetName = invite['targetName'];
    final memberName =
        rawTargetName is String && rawTargetName.trim().isNotEmpty
            ? rawTargetName.trim()
            : 'Ông Bà'; // l10n-ignore: saved member name
    final summary = await _readFamilySummary(fid);

    await _remote.apply([
      IncrementOp('invites', c, 'uses', 1),
      UpsertOp('families/$fid/members', seniorUid, {
        'personId': personId,
        'name': memberName,
        'level': 'senior',
        'joinedAt': _now().toUtc().toIso8601String(),
        'inviteCode': c,
      }),
      UpsertOp('users', seniorUid, {'familyId': fid}, merge: true),
    ], deviceId: _deviceId);

    return SeniorInviteRedeemResponse(
      status: SeniorInviteStatus.joined,
      customToken: 'mem_senior_token_$seniorUid',
      seniorUid: seniorUid,
      familyId: fid,
      familyName: summary.name,
      personId: personId,
      memberName: memberName,
    );
  }
}
