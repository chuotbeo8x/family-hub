/// Cấu hình không gian đồng bộ (Gia đình hoặc Dòng họ) cho [SyncEngine].
/// Thuần Dart, không phụ thuộc Firebase.
library;

import '../state/app_state.dart';
import 'clan_permissions.dart';
import 'cloud_member_info.dart';
import 'genealogy_projection.dart';
import 'remote_store.dart';
import 'sync_routes.dart';

typedef ItemWriteCheck = bool Function(
  String collection,
  Map<String, dynamic>? before,
  Map<String, dynamic>? after,
);

typedef ShadowItemWriteCheck = ItemWriteCheck Function(
  Map<String, dynamic> shadow,
);

/// Collection ông bà (mức 'senior') được ghi. Giống firebase/firestore.rules.
const seniorWritableCollections = {
  'medTakes',
  'familyMessages',
  'directMessages',
  'eventRsvps',
};

/// Collection chỉ quản trị được ghi. Giống firebase/firestore.rules.
const adminOnlyCollections = {'spaceSettings', 'members'};

/// Mức [level] trên server có được ghi [collection] không. Chưa biết mức
/// (null) thì không chặn: server tự quyết.
bool cloudLevelCanWrite(String? level, String collection) {
  switch (level) {
    case null:
    case 'admin':
      return true;
    case 'senior':
      return seniorWritableCollections.contains(collection);
    default:
      return !adminOnlyCollections.contains(collection);
  }
}

final List<SyncRoute> _familyRealRoutes =
    List<SyncRoute>.unmodifiable(SyncRoutes.forScope(SyncScope.family));

final List<SyncRoute> _familyRoutes = List<SyncRoute>.unmodifiable([
  ..._familyRealRoutes,
  ...familyVirtualRoutes.values,
]);

final List<SyncRoute> _clanRealRoutes =
    List<SyncRoute>.unmodifiable(SyncRoutes.forScope(SyncScope.clan));

final List<SyncRoute> _clanRoutes = List<SyncRoute>.unmodifiable([
  ..._clanRealRoutes,
  ...clanVirtualRoutes.values,
]);

dynamic _deepCopy(dynamic v) {
  if (v is Map) {
    return <String, dynamic>{
      for (final e in v.entries) e.key.toString(): _deepCopy(e.value),
    };
  }
  if (v is List) return [for (final x in v) _deepCopy(x)];
  return v;
}

bool _validId(String id) =>
    id.isNotEmpty && !id.contains('/') && id != '.' && id != '..';

String? _idOf(SyncRoute r, Object? item) {
  if (item is! Map) return null;
  final id = item[r.idField]?.toString() ?? '';
  return _validId(id) ? id : null;
}

bool _inScope(SyncScope scope, SyncRoute r, Object? item) =>
    item is Map &&
    itemMatchesRouteScope(scope, r, Map<String, dynamic>.from(item));

bool _mapValueInScope(SyncScope scope, SyncRoute r, Object? v) => v is Map
    ? scopeOfItem(r, Map<String, dynamic>.from(v)) == scope
    : r.defaultScope == scope;

/// Mã người (effectivePersonId) của các thành viên Gia đình trong
/// `spaceSettings.family.members` của một bản JSON FamilyHubState.
Set<String> _familyPersonIds(Map<String, dynamic> json) {
  final spaces = json['spaceSettings'];
  final family = spaces is Map ? spaces['family'] : null;
  final members = family is Map ? family['members'] : null;
  final out = <String>{};
  if (members is! List) return out;
  for (final m in members) {
    if (m is! Map) continue;
    final pid = m['personId']?.toString() ?? '';
    final id = pid.isNotEmpty ? pid : (m['id']?.toString() ?? '');
    if (id.isNotEmpty) out.add(id);
  }
  return out;
}

Map<String, dynamic> _projectRoutes(
  SyncScope scope,
  List<SyncRoute> routes,
  Map<String, dynamic> json, {
  Set<String> Function(Map<String, dynamic>)? personFilter,
}) {
  final out = <String, dynamic>{};
  Set<String>? onlyPersons;
  for (final r in routes) {
    if (!json.containsKey(r.jsonKey)) continue;
    final v = json[r.jsonKey];
    switch (r.shape) {
      case RouteShape.list:
        if (v is! List) continue;
        final onlyIds = (r.jsonKey == 'persons' && personFilter != null)
            ? (onlyPersons ??= personFilter(json))
            : null;
        out[r.jsonKey] = [
          for (final item in v)
            if (_idOf(r, item) case final id?)
              if (_inScope(scope, r, item) &&
                  (onlyIds == null || onlyIds.contains(id)))
                _deepCopy(item),
        ];
      case RouteShape.mapOfDocs:
        if (v is! Map) continue;
        out[r.jsonKey] = <String, dynamic>{
          for (final e in v.entries)
            if (_validId(e.key.toString()) &&
                _mapValueInScope(scope, r, e.value))
              e.key.toString(): _deepCopy(e.value),
        };
      case RouteShape.singleDoc:
        if (r.spaceSubKey) {
          final subKey = scope.name;
          if (v is Map && v[subKey] != null) {
            out[r.jsonKey] = {subKey: _deepCopy(v[subKey])};
          }
        } else {
          out[r.jsonKey] = _deepCopy(v);
        }
    }
  }
  return out;
}

/// Phần Gia đình của một bản JSON FamilyHubState (bản sao sâu).
///
/// `persons`: chỉ người trong danh sách thành viên Gia đình. Người chỉ thuộc
/// dòng họ (có thể có số điện thoại) không bao giờ lên server.
/// Tách `directMessages` (channel == 'direct') khỏi `familyMessages`
/// (`channel != 'direct'`).
Map<String, dynamic> _projectFamily(Map<String, dynamic> json) {
  final out = _projectRoutes(
    SyncScope.family,
    _familyRealRoutes,
    json,
    personFilter: _familyPersonIds,
  );
  final dmRoute = familyVirtualRoutes['directMessages']!;
  final rawMsgs = json['familyMessages'];
  if (rawMsgs is List) {
    out['directMessages'] = [
      for (final item in rawMsgs)
        if (_idOf(dmRoute, item) != null)
          if (_inScope(SyncScope.family, dmRoute, item)) _deepCopy(item),
    ];
  }
  return out;
}

/// Phần Dòng họ của một bản JSON FamilyHubState (bản sao sâu), kèm 3 khoá ảo
/// `clanPersons`, `clanEdges`, `treeEdits` chiếu từ `genealogy`.
Map<String, dynamic> _projectClan(
  Map<String, dynamic> json,
  String clanSide,
) {
  final out = _projectRoutes(SyncScope.clan, _clanRealRoutes, json);
  final rawGen = json['genealogy'];
  if (rawGen is Map) {
    final projected = projectGenealogy(
      Map<String, dynamic>.from(rawGen),
      clanSide: clanSide,
    );
    for (final entry in clanVirtualRoutes.entries) {
      final list = projected[entry.key];
      if (list is List) {
        out[entry.key] = [
          for (final item in list)
            if (_idOf(entry.value, item) != null) _deepCopy(item),
        ];
      }
    }
  }
  return out;
}

class SyncSpaceConfig {
  const SyncSpaceConfig({
    required this.scope,
    required this.rootCollection,
    required this.routes,
    required this.project,
    required this.canWriteCollection,
    this.canWriteItem,
    this.canWriteItemWithShadow,
    this.queryFilterFor,
    this.skipRoute,
    required this.blocksDirectSelfWrite,
    required this.selfPersonId,
    required this.selfDocKey,
    required this.selfNameField,
    required this.applyRemoteSelfName,
    this.applyRemoteSelfAvatar,
    required this.applyMembers,
    this.watchMembers = true,
  });

  final SyncScope scope;
  final String rootCollection;
  final List<SyncRoute> routes;
  final Map<String, dynamic> Function(Map<String, dynamic> stateJson) project;
  final bool Function(String collection) canWriteCollection;
  final ItemWriteCheck? canWriteItem;
  final ShadowItemWriteCheck? canWriteItemWithShadow;
  final QueryFilter? Function(SyncRoute route)? queryFilterFor;
  final bool watchMembers;

  /// Route không được nghe hay tải (ví dụ chưa gắn hồ sơ nên chưa lọc được).
  final bool Function(SyncRoute route)? skipRoute;
  final bool Function() blocksDirectSelfWrite;
  final String Function() selfPersonId;
  final String selfDocKey;
  final String selfNameField;
  final void Function(String name) applyRemoteSelfName;
  final void Function(String? avatarPath)? applyRemoteSelfAvatar;
  final void Function(List<CloudMemberInfo> members) applyMembers;

  static bool _stringListEq(Object? a, Object? b) {
    if (a is! List || b is! List || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i]?.toString() != b[i]?.toString()) return false;
    }
    return true;
  }

  static ItemWriteCheck _familyItemWriteCheck(FamilyHubState state) =>
      (collection, before, after) {
        if (collection == 'familyMessages' &&
            before != null &&
            after == null &&
            state.authAccount.cloudLevel == 'senior') {
          return false;
        }
        if (collection != 'directMessages') return true;
        final pid = state.myPersonId;
        if (pid.isEmpty) return false;
        bool hasMe(Map<String, dynamic> doc) {
          final p = doc['participantIds'];
          return p is List && p.any((e) => e?.toString() == pid);
        }

        if (before == null && after != null) {
          return after['channel'] == 'direct' &&
              after['senderPersonId']?.toString() == pid &&
              hasMe(after);
        }
        if (before != null && after != null) {
          return after['channel'] == 'direct' &&
              hasMe(before) &&
              after['senderPersonId']?.toString() ==
                  before['senderPersonId']?.toString() &&
              _stringListEq(after['participantIds'], before['participantIds']);
        }
        if (before != null && after == null) {
          final level = state.authAccount.cloudLevel;
          return level == null ||
              level == 'admin' ||
              before['senderPersonId']?.toString() == pid;
        }
        return false;
      };

  static SyncSpaceConfig family(FamilyHubState state) => SyncSpaceConfig(
        scope: SyncScope.family,
        rootCollection: 'families',
        routes: _familyRoutes,
        project: _projectFamily,
        canWriteCollection: (collection) =>
            cloudLevelCanWrite(state.authAccount.cloudLevel, collection),
        canWriteItem: _familyItemWriteCheck(state),
        queryFilterFor: (route) {
          if (route.jsonKey != 'directMessages') return null;
          final pid = state.myPersonId;
          if (pid.isEmpty) return null;
          return QueryFilter('participantIds', arrayContains: pid);
        },
        blocksDirectSelfWrite: () =>
            !cloudLevelCanWrite(state.authAccount.cloudLevel, 'persons'),
        selfPersonId: () => state.myPersonId,
        selfDocKey: 'persons',
        selfNameField: 'fullName',
        applyRemoteSelfName: state.applyRemoteMemberSelfName,
        applyRemoteSelfAvatar: state.applyRemoteMemberSelfAvatar,
        applyMembers: state.applyCloudMembers,
      );

  static bool _clanBlocksDirectSelfWrite(FamilyHubState state) {
    if (!state.isClanCloudBound || state.authAccount.cloudClanLevel == null) {
      return false;
    }
    return !state.canEditTreePerson(state.myClanPersonId);
  }

  static String _clanBranchOfPerson(
    FamilyHubState state,
    Map<String, dynamic> shadow,
    String pid,
  ) {
    final local = branchKeyOf(state.clanBranchOf(pid));
    if (local.isNotEmpty) return local;
    final persons = shadow['clanPersons'];
    if (persons is List) {
      for (final item in persons) {
        if (item is Map && item['id']?.toString() == pid) {
          final key = branchKeyOf(item['branchKey']?.toString() ?? '');
          if (key.isNotEmpty) return key;
          final branch = branchKeyOf(item['branch']?.toString() ?? '');
          if (branch.isNotEmpty) return branch;
        }
      }
    }
    return '';
  }

  static ItemWriteCheck _clanItemWriteCheck(
    FamilyHubState state, {
    Map<String, dynamic> shadow = const {},
  }) =>
      (collection, before, after) => (!state.isClanCloudBound ||
              state.authAccount.cloudClanLevel == null)
          ? true
          : clanCanWriteItem(
              state.clanRole,
              collection,
              before,
              after,
              branchOfPerson: (pid) =>
                  _clanBranchOfPerson(state, shadow, pid),
            );

  static SyncSpaceConfig clan(
    FamilyHubState state, {
    required String Function() clanSide,
    bool Function(String collection)? canWriteCollection,
    ItemWriteCheck? canWriteItem,
    bool Function()? blocksDirectSelfWrite,
    String Function()? selfPersonId,
    void Function(String name)? applyRemoteSelfName,
    void Function(List<CloudMemberInfo> members)? applyMembers,
  }) =>
      SyncSpaceConfig(
        scope: SyncScope.clan,
        rootCollection: 'clans',
        routes: _clanRoutes,
        project: (json) => _projectClan(json, clanSide()),
        canWriteCollection: canWriteCollection ??
            (collection) => (!state.isClanCloudBound ||
                    state.authAccount.cloudClanLevel == null)
                ? true
                : clanLevelCanWrite(state.clanRole, collection),
        canWriteItem: canWriteItem ?? _clanItemWriteCheck(state),
        canWriteItemWithShadow: canWriteItem != null
            ? null
            : (shadow) => _clanItemWriteCheck(state, shadow: shadow),
        // Hồ sơ khuyến học: ban (và quản trị) đọc hết; người khác chỉ
        // đọc hồ sơ mình nộp. Chưa gắn hồ sơ thì không tải.
        queryFilterFor: (route) {
          if (route.jsonKey != 'scholarshipSubmissions') return null;
          if (state.canReviewScholarship) return null;
          final pid = state.myClanPersonId;
          if (pid.isEmpty) return null;
          return QueryFilter.equals('submittedById', pid);
        },
        skipRoute: (route) =>
            route.jsonKey == 'scholarshipSubmissions' &&
            !state.canReviewScholarship &&
            state.myClanPersonId.isEmpty,
        blocksDirectSelfWrite:
            blocksDirectSelfWrite ?? () => _clanBlocksDirectSelfWrite(state),
        selfPersonId: selfPersonId ?? () => state.myClanPersonId,
        selfDocKey: 'clanPersons',
        selfNameField: 'name',
        applyRemoteSelfName: applyRemoteSelfName ??
            (name) => state.applyRemoteMemberSelfName(name, space: AppSpace.clan),
        applyRemoteSelfAvatar: (avatarPath) =>
            state.applyRemoteMemberSelfAvatar(avatarPath, space: AppSpace.clan),
        applyMembers: applyMembers ?? state.applyCloudClanMembers,
      );

  /// Cấu hình đồng bộ Sổ Cá Nhân riêng theo tài khoản (`users/{uid}/personal/v1`).
  /// Chỉ chính chủ `uid` đọc/ghi, tách biệt hoàn toàn với Gia đình và Dòng họ.
  factory SyncSpaceConfig.personal(FamilyHubState state) {
    final personalRoutes = SyncRoutes.forScope(SyncScope.personal);
    return SyncSpaceConfig(
      scope: SyncScope.personal,
      rootCollection: 'users',
      routes: personalRoutes,
      project: (json) => _projectRoutes(SyncScope.personal, personalRoutes, json),
      canWriteCollection: (_) => true,
      blocksDirectSelfWrite: () => false,
      selfPersonId: () => state.myPersonId,
      selfDocKey: '',
      selfNameField: 'name',
      applyRemoteSelfName: (_) {},
      applyMembers: (_) {},
      watchMembers: false,
    );
  }
}
