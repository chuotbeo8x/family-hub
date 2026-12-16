/// Giới hạn miễn phí phía app (DEC-034): đọc con số và số đã dùng trên máy
/// chủ, báo cho người dùng **trước** khi họ làm việc sẽ bị máy chủ chặn.
///
/// Máy chủ (luật Firestore, Storage, Cloud Function) mới là nơi chặn thật.
/// App chỉ báo trước cho dễ hiểu, nên khi không đọc được (mất mạng, máy chủ
/// cũ chưa cho đọc) thì **không chặn**, để máy chủ quyết.
///
/// Số ở `appConfig/limits` (thiếu số nào lấy [UsageLimits.defaults], phải
/// khớp `DEFAULT_LIMITS` trong `firebase/functions/src/limits.ts`). Số đã dùng
/// ở `spaceUsage/{kind}_{id}`, `userUsage/{uid}`. Gói ở `spacePlans/{kind}_{id}`.
library;

import '../l10n/app_locale.dart';
import '../sync/remote_store.dart';

/// Nhà (`families`) hoặc họ (`clans`), đúng tên collection trên máy chủ.
enum LimitSpace {
  family('families'),
  clan('clans');

  const LimitSpace(this.collection);
  final String collection;
}

/// Bộ con số giới hạn. Số âm (-1) là không giới hạn.
class UsageLimits {
  const UsageLimits(this.groups);

  /// `free` / `plus` / `account` → tên số → con số.
  final Map<String, Map<String, int>> groups;

  static const unlimited = -1;

  static const defaults = UsageLimits({
    'free': {
      'familyMembers': 8,
      'familyStorageMb': 500,
      'familyGenerations': 4,
      'clanMembers': 30,
      'clanPersons': 300,
      'clanStorageMb': 1024,
    },
    'plus': {
      'familyMembers': unlimited,
      'familyStorageMb': 10240,
      'familyGenerations': 5,
      'clanMembers': unlimited,
      'clanPersons': unlimited,
      'clanStorageMb': 51200,
    },
    'account': {
      'familiesCreated': 2,
      'clansCreated': 1,
      'vaultDocs': 10,
      'vaultStorageMb': 200,
    },
  });

  /// Ghép tài liệu cấu hình với số mặc định; số sai kiểu thì bỏ qua (như máy chủ).
  factory UsageLimits.fromConfig(Map<String, dynamic>? raw) {
    final out = <String, Map<String, int>>{};
    for (final g in defaults.groups.entries) {
      final src = raw?[g.key];
      out[g.key] = {
        for (final e in g.value.entries)
          e.key: (src is Map && src[e.key] is num && (src[e.key] as num).isFinite)
              ? (src[e.key] as num).toInt()
              : e.value,
      };
    }
    return UsageLimits(out);
  }

  int of(String group, String key) => groups[group]?[key] ?? unlimited;
}

/// Chạm giới hạn: câu báo cho người dùng.
class LimitHit {
  const LimitHit({required this.title, required this.message});
  final String title;
  final String message;

  @override
  String toString() => 'LimitHit($title)';
}

/// Câu chung cuối mỗi lời báo: chưa bán gói nên mời liên hệ (đặc tả mục 14).
String get limitContactHint => appL10n.limitContactHint;

/// Không đọc được số trên máy chủ: bỏ qua lời báo, để máy chủ quyết.
class _Unknown implements Exception {
  const _Unknown();
}

String _sizeLabel(int mb) {
  if (mb >= 1024 && mb % 1024 == 0) return '${mb ~/ 1024} GB';
  return '$mb MB';
}

int _intOf(Object? v) => (v is num && v.isFinite) ? v.toInt() : 0;

class UsageLimitsService {
  UsageLimitsService({
    required RemoteStore remote,
    required String? Function() uid,
    DateTime Function()? now,
  })  : _remote = remote,
        _uid = uid,
        _now = now ?? DateTime.now;

  final RemoteStore _remote;
  final String? Function() _uid;
  final DateTime Function() _now;

  /// Chỉ tin số đọc từ máy chủ: số trong bộ nhớ đệm có thể cũ, báo sai thì
  /// chặn oan, nên đọc từ đệm (mất mạng) coi như chưa biết.
  Future<Map<String, dynamic>?> _doc(String collection, String id) async {
    final remote = _remote;
    try {
      if (remote case final ServerReadableRemoteStore server) {
        return await server.getDocServerOnly(collection, id);
      }
      return await remote.getDoc(collection, id);
    } catch (_) {
      throw const _Unknown();
    }
  }

  Future<UsageLimits> _limits() async =>
      UsageLimits.fromConfig(await _doc('appConfig', 'limits'));

  /// Nhà/họ có gói đang còn hạn không.
  Future<bool> _isPlus(LimitSpace space, String id) async {
    final plan = await _doc('spacePlans', '${space.collection}_$id');
    if (plan == null || plan['plan'] != 'plus') return false;
    final until = _intOf(plan['untilMs']);
    return until == 0 || _now().millisecondsSinceEpoch < until;
  }

  Future<bool> _isSysAdmin(String uid) async =>
      (await _doc('sysAdmins', uid)) != null;

  Future<LimitHit?> _guard(Future<LimitHit?> Function() check) async {
    try {
      return await check();
    } on _Unknown {
      return null;
    }
  }

  /// Họ có gói Dòng họ không (Quỹ họ, Khuyến học chỉ ghi được khi có).
  /// Null khi không đọc được.
  Future<bool?> isClanPaid(String cid) async {
    try {
      return await _isPlus(LimitSpace.clan, cid);
    } on _Unknown {
      return null;
    }
  }

  /// Tạo thêm một nhà / một họ: mỗi tài khoản có số tối đa.
  Future<LimitHit?> checkCreateSpace(LimitSpace space) => _guard(() async {
        final uid = _uid();
        if (uid == null || uid.isEmpty) return null;
        if (await _isSysAdmin(uid)) return null;
        final key =
            space == LimitSpace.family ? 'familiesCreated' : 'clansCreated';
        final limit = (await _limits()).of('account', key);
        final used = _intOf((await _doc('userUsage', uid))?[key]);
        if (limit < 0 || used < limit) return null;
        final t = appL10n;
        final family = space == LimitSpace.family;
        return LimitHit(
          title: family ? t.limitFamiliesTitle(limit) : t.limitClansTitle(limit),
          message: '${family ? t.limitFamiliesBody(limit) : t.limitClansBody(limit)} '
              '$limitContactHint',
        );
      });

  /// Mời thêm người vào nhà/họ. Máy ông bà (chế độ người cao tuổi) không tính.
  Future<LimitHit?> checkInvite(LimitSpace space, String id) =>
      _guard(() async {
        final key =
            space == LimitSpace.family ? 'familyMembers' : 'clanMembers';
        final tier = await _isPlus(space, id) ? 'plus' : 'free';
        final limit = (await _limits()).of(tier, key);
        if (limit < 0) return null;
        final Map<String, Map<String, dynamic>> members;
        try {
          members = await _remote.fetchAll('${space.collection}/$id/members',
              serverOnly: true);
        } catch (_) {
          throw const _Unknown();
        }
        final used = members.values.where((m) => m['level'] != 'senior').length;
        if (used < limit) return null;
        return space == LimitSpace.family
            ? LimitHit(
                title: appL10n.limitFamilyMembersTitle(limit),
                message: '${appL10n.limitFamilyMembersBody} $limitContactHint',
              )
            : LimitHit(
                title: appL10n.limitClanMembersTitle(limit),
                message: '${appL10n.limitClanMembersBody} $limitContactHint',
              );
      });

  /// Thêm người vào gia phả của họ (đã lên máy chủ).
  Future<LimitHit?> checkClanPerson(String cid) => _guard(() async {
        final tier = await _isPlus(LimitSpace.clan, cid) ? 'plus' : 'free';
        final limit = (await _limits()).of(tier, 'clanPersons');
        if (limit < 0) return null;
        final used =
            _intOf((await _doc('spaceUsage', 'clans_$cid'))?['persons']);
        if (used < limit) return null;
        return LimitHit(
          title: appL10n.limitTreeTitle(limit),
          message: '${appL10n.limitTreeBody} $limitContactHint',
        );
      });

  /// Thêm giấy tờ vào Két (đang lưu lên máy chủ). Nhà đang ở có gói Gia
  /// đình thì không giới hạn số giấy tờ; dung lượng vẫn có trần.
  Future<LimitHit?> checkVaultDoc({String? familyId}) => _guard(() async {
        final uid = _uid();
        if (uid == null || uid.isEmpty) return null;
        final usage = await _doc('userUsage', uid);
        final bytesLimit = _intOf(usage?['vaultLimitBytes']);
        final bytesUsed = _intOf(usage?['vaultBytes']);
        if (bytesLimit > 0 && bytesUsed >= bytesLimit) {
          final mbFromLimit = (bytesLimit / (1024 * 1024)).ceil();
          final displayMb = mbFromLimit > 0 ? mbFromLimit : 1;
          return LimitHit(
            title: appL10n.limitVaultSizeTitle(_sizeLabel(displayMb)),
            message: '${appL10n.limitVaultSizeBody} $limitContactHint',
          );
        }
        if (await _isSysAdmin(uid)) return null;
        final fid = familyId ?? '';
        if (fid.isNotEmpty && await _isPlus(LimitSpace.family, fid)) {
          return null;
        }
        final limit = (await _limits()).of('account', 'vaultDocs');
        final used = _intOf(usage?['vaultDocs']);
        if (limit < 0 || used < limit) return null;
        return LimitHit(
          title: appL10n.limitVaultDocsTitle(limit),
          message: '${appL10n.limitVaultDocsBody} $limitContactHint',
        );
      });

  /// Thêm ảnh vào nhà/họ: dung lượng ảnh có trần theo gói.
  Future<LimitHit?> checkStorage(LimitSpace space, String id) =>
      _guard(() async {
        final usage = await _doc('spaceUsage', '${space.collection}_$id');
        // Trần do máy chủ tính sẵn theo gói; chưa có thì chưa biết, không chặn.
        final limit = _intOf(usage?['storageLimitBytes']);
        final used = _intOf(usage?['storageBytes']);
        if (limit <= 0 || used < limit) return null;
        final mb = (limit / (1024 * 1024)).round();
        final size = _sizeLabel(mb);
        return LimitHit(
          title: space == LimitSpace.family
              ? appL10n.limitFamilyPhotosTitle(size)
              : appL10n.limitClanPhotosTitle(size),
          message: '${appL10n.limitPhotosBody} $limitContactHint',
        );
      });
}
