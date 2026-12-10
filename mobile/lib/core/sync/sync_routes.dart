/// Bảng định tuyến: khoá JSON của FamilyHubState đồng bộ đi đâu.
/// Thuần Dart, không phụ thuộc Firebase.
library;

/// Phạm vi đồng bộ của một dữ liệu.
enum SyncScope { family, clan, personal, localOnly }

/// Cách một khoá được lưu trên Firestore.
enum RouteShape { list, mapOfDocs, singleDoc }

class SyncRoute {
  const SyncRoute(
    this.jsonKey,
    this.defaultScope,
    this.shape, {
    this.idField = 'id',
    this.counterFields = const [],
    this.spaceField = 'spaceOwner',
    this.spaceSubKey = false,
    this.upsertOnly = false,
    this.requiresFilter = false,
  });

  final String jsonKey;
  final SyncScope defaultScope;
  final RouteShape shape;
  final String idField;
  final List<String> counterFields;

  /// Trường đánh dấu không gian của bản ghi. 'channel' là trường đặc biệt:
  /// chỉ clanBroadcast thuộc dòng họ.
  final String spaceField;

  /// Giá trị trên máy là Map theo không gian (personal / family / clan):
  /// chỉ khoá con của không gian đang đồng bộ (`'family'` hoặc `'clan'`)
  /// được gửi và nhận; phần khác giữ trên máy.
  final bool spaceSubKey;

  /// Chỉ thêm và sửa: không gửi lệnh xoá, nhận lệnh xoá từ xa thì bỏ qua.
  final bool upsertOnly;

  /// Bắt buộc có [QueryFilter] khi tải/nghe (ví dụ `directMessages`).
  final bool requiresFilter;

  /// Tên collection Firestore: dùng chính khoá JSON.
  String get collection => jsonKey;
}

const _f = SyncScope.family;
const _l = SyncScope.localOnly;
const _c = SyncScope.clan;
const _p = SyncScope.personal;

/// Dữ liệu dòng họ từng bị gửi nhầm vào nhà (phần 1). Engine nhà bỏ qua các
/// khoá này: không gửi, không nhận, không xoá gì trên máy hay server.
const retiredFromFamily = {
  'fundAccount',
  'fundCampaigns',
  'fundEntries',
  'scholarshipRounds',
  'scholarshipSubmissions',
  'scholarshipAwards',
};

/// Các khoá Két bảo mật không bao giờ đồng bộ lên `families/` hay `clans/`.
const vaultPrivateKeys = {
  'vaultDocs',
  'vaultAuditLogs',
  'emergencyGrant',
};

/// Các khoá ảo ngoài `FamilyHubState.toJson()`, được chiếu từ `genealogy`
/// khi đồng bộ Dòng họ.
const clanVirtualRoutes = <String, SyncRoute>{
  'clanPersons': SyncRoute('clanPersons', _c, RouteShape.list),
  'clanEdges': SyncRoute('clanEdges', _c, RouteShape.list),
  'treeEdits': SyncRoute('treeEdits', _c, RouteShape.list, upsertOnly: true),
};

/// Các khoá ảo ngoài `FamilyHubState.toJson()`, được chiếu từ `familyMessages`
/// khi đồng bộ Gia đình.
const familyVirtualRoutes = <String, SyncRoute>{
  'directMessages': SyncRoute(
    'directMessages',
    _f,
    RouteShape.list,
    spaceField: 'channel',
    requiresFilter: true,
  ),
};

const syncRoutes = <String, SyncRoute>{
  'activeSpace': SyncRoute('activeSpace', _l, RouteShape.singleDoc),
  'isSeniorMode': SyncRoute('isSeniorMode', _l, RouteShape.singleDoc),
  'backendUrl': SyncRoute('backendUrl', _l, RouteShape.singleDoc),
  'authAccount': SyncRoute('authAccount', _l, RouteShape.singleDoc),
  'appSettings': SyncRoute('appSettings', _l, RouteShape.singleDoc),
  'actingMemberId': SyncRoute('actingMemberId', _l, RouteShape.singleDoc),
  'vaultDocs': SyncRoute('vaultDocs', _l, RouteShape.singleDoc),
  'vaultAuditLogs': SyncRoute('vaultAuditLogs', _l, RouteShape.singleDoc),
  'emergencyGrant': SyncRoute('emergencyGrant', _l, RouteShape.singleDoc),
  'sosLog': SyncRoute('sosLog', _l, RouteShape.singleDoc),
  'splits': SyncRoute('splits', _p, RouteShape.singleDoc),
  'wheelOptions': SyncRoute('wheelOptions', _p, RouteShape.singleDoc),
  'readNotificationIds':
      SyncRoute('readNotificationIds', _p, RouteShape.singleDoc),
  'archivedNotificationIds':
      SyncRoute('archivedNotificationIds', _p, RouteShape.singleDoc),
  'snoozedNotificationUntilIso':
      SyncRoute('snoozedNotificationUntilIso', _p, RouteShape.singleDoc),
  'savedNotifications':
      SyncRoute('savedNotifications', _p, RouteShape.singleDoc),
  'activeSpaceInstanceIds':
      SyncRoute('activeSpaceInstanceIds', _l, RouteShape.singleDoc),
  'spaceInstances': SyncRoute('spaceInstances', _l, RouteShape.singleDoc),
  'clanEnabled': SyncRoute('clanEnabled', _l, RouteShape.singleDoc),
  'genealogy': SyncRoute('genealogy', _l, RouteShape.singleDoc),
  'treeChanges': SyncRoute('treeChanges', _c, RouteShape.list),
  'mergeSnapshots': SyncRoute('mergeSnapshots', _l, RouteShape.singleDoc),
  'userProfile': SyncRoute('userProfile', _p, RouteShape.singleDoc),
  'careMutedPersonIds':
      SyncRoute('careMutedPersonIds', _p, RouteShape.singleDoc),
  'categoryBudgets': SyncRoute('categoryBudgets', _f, RouteShape.singleDoc,
      spaceSubKey: true),
  'menu': SyncRoute('menu', _f, RouteShape.mapOfDocs),
  'dietTags': SyncRoute('dietTags', _f, RouteShape.mapOfDocs),
  'careLastContactedIso':
      SyncRoute('careLastContactedIso', _f, RouteShape.mapOfDocs),
  'careSnoozedUntilIso':
      SyncRoute('careSnoozedUntilIso', _f, RouteShape.mapOfDocs),
  'mealSlots': SyncRoute('mealSlots', _f, RouteShape.singleDoc),
  'fundAccount': SyncRoute('fundAccount', _c, RouteShape.singleDoc),
  'spaceSettings': SyncRoute('spaceSettings', _f, RouteShape.singleDoc,
      spaceSubKey: true),
  'medicineStocks': SyncRoute('medicineStocks', _f, RouteShape.list,
      idField: 'alarmId', counterFields: ['pillsLeft']),
  // Chỉ người trong danh sách thành viên Gia đình được gửi (lọc ở
  // _projectFamily của engine); người chỉ thuộc dòng họ ở lại máy.
  'persons': SyncRoute('persons', _f, RouteShape.list, upsertOnly: true),
  'spaceInvites': SyncRoute('spaceInvites', _f, RouteShape.list, spaceField: 'spaceType'),
  'claimRequests': SyncRoute('claimRequests', _f, RouteShape.list, spaceField: 'spaceType'),
  'familyMessages': SyncRoute('familyMessages', _f, RouteShape.list, spaceField: 'channel'),
  'eventRsvps': SyncRoute('eventRsvps', _f, RouteShape.list, spaceField: 'space'),
  'eventInvitations': SyncRoute('eventInvitations', _f, RouteShape.list, spaceField: 'space'),
  'loveMessages': SyncRoute('loveMessages', _f, RouteShape.list),
  'medicineDoses':
      SyncRoute('medicineDoses', _f, RouteShape.list, idField: 'alarmId'),
  'dishes': SyncRoute('dishes', _f, RouteShape.list),
  'shoppingList': SyncRoute('shoppingList', _f, RouteShape.list),
  'expenses': SyncRoute('expenses', _f, RouteShape.list),
  'recurringBills': SyncRoute('recurringBills', _f, RouteShape.list),
  'loans': SyncRoute('loans', _f, RouteShape.list),
  'fundCampaigns': SyncRoute('fundCampaigns', _c, RouteShape.list),
  'fundEntries': SyncRoute('fundEntries', _c, RouteShape.list, upsertOnly: true),
  'medicalVisits': SyncRoute('medicalVisits', _f, RouteShape.list),
  'medTakes': SyncRoute('medTakes', _f, RouteShape.list),
  'vitals': SyncRoute('vitals', _f, RouteShape.list),
  'classSchedules': SyncRoute('classSchedules', _f, RouteShape.list),
  'studentProfiles':
      SyncRoute('studentProfiles', _f, RouteShape.list, idField: 'personId'),
  'termResults': SyncRoute('termResults', _f, RouteShape.list),
  'schoolFees': SyncRoute('schoolFees', _f, RouteShape.list),
  'maintenanceLogs': SyncRoute('maintenanceLogs', _f, RouteShape.list),
  'appliances': SyncRoute('appliances', _f, RouteShape.list),
  'applianceRepairs': SyncRoute('applianceRepairs', _f, RouteShape.list),
  'scholarshipSubmissions':
      SyncRoute('scholarshipSubmissions', _c, RouteShape.list),
  'scholarshipRounds': SyncRoute('scholarshipRounds', _c, RouteShape.list),
  'vaccines': SyncRoute('vaccines', _f, RouteShape.list),
  'vehicles': SyncRoute('vehicles', _f, RouteShape.list),
  'sharedNotes': SyncRoute('sharedNotes', _f, RouteShape.list),
  'examSchedules': SyncRoute('examSchedules', _f, RouteShape.list),
  'scholarshipAwards': SyncRoute('scholarshipAwards', _c, RouteShape.list),
  'seniorContacts': SyncRoute('seniorContacts', _f, RouteShape.list),
  'customEvents': SyncRoute('customEvents', _f, RouteShape.list),
  'tasks': SyncRoute('tasks', _f, RouteShape.list),
  'plans': SyncRoute('plans', _f, RouteShape.list),
  'heritageArticles': SyncRoute('heritageArticles', _f, RouteShape.list),
};

/// Nhóm helper lấy danh sách route cho từng phạm vi đồng bộ.
abstract final class SyncRoutes {
  /// Các route nhiều không gian có thể mang bản ghi thuộc Dòng họ.
  static const Set<String> _clanMultiSpaceKeys = {
    'tasks',
    'plans',
    'expenses',
    'sharedNotes',
    'customEvents',
    'heritageArticles',
    'spaceInvites',
    'claimRequests',
    'familyMessages',
    'eventRsvps',
    'eventInvitations',
    'spaceSettings',
    'categoryBudgets',
  };

  /// Các route nhiều không gian có thể mang bản ghi thuộc Sổ Cá Nhân (`users/{uid}/personal/v1`).
  static const Set<String> _personalMultiSpaceKeys = {
    'tasks',
    'plans',
    'expenses',
    'recurringBills',
    'loans',
    'sharedNotes',
    'customEvents',
    'heritageArticles',
    'medicalVisits',
    'medicineDoses',
    'vitals',
    'vaccines',
    'examSchedules',
    'vehicles',
    'appliances',
    'applianceRepairs',
    'maintenanceLogs',
    'shoppingList',
    'spaceSettings',
    'categoryBudgets',
  };

  static List<SyncRoute> forScope(SyncScope s) {
    switch (s) {
      case SyncScope.family:
        return [
          for (final r in syncRoutes.values)
            if (r.defaultScope == SyncScope.family &&
                !retiredFromFamily.contains(r.jsonKey))
              r,
        ];
      case SyncScope.clan:
        return [
          for (final r in syncRoutes.values)
            if (r.defaultScope == SyncScope.clan ||
                _clanMultiSpaceKeys.contains(r.jsonKey))
              r,
        ];
      case SyncScope.personal:
        return [
          for (final r in syncRoutes.values)
            if (r.defaultScope == SyncScope.personal ||
                _personalMultiSpaceKeys.contains(r.jsonKey))
              r,
        ];
      case SyncScope.localOnly:
        return const [];
    }
  }
}

/// Phạm vi thực tế của một bản ghi, đọc từ `spaceOwner`
/// (AppSpace.name: personal / family / clan; chấp nhận cả chữ hoa).
/// Route chỉ ở máy luôn trả localOnly. Thiếu trường thì theo defaultScope.
SyncScope scopeOfItem(SyncRoute r, Map<String, dynamic> item) {
  if (r.defaultScope == SyncScope.localOnly) return SyncScope.localOnly;
  final raw = item[r.spaceField];
  if (r.spaceField == 'channel') {
    if (r.jsonKey == 'directMessages') {
      return raw == 'direct' ? SyncScope.family : SyncScope.localOnly;
    }
    // MessageChannelType.clanBroadcast.name
    return raw == 'clanBroadcast' ? SyncScope.clan : SyncScope.family;
  }
  if (raw is String) {
    switch (raw.toLowerCase()) {
      case 'family':
        return SyncScope.family;
      case 'clan':
        return SyncScope.clan;
      case 'personal':
        return SyncRoutes._personalMultiSpaceKeys.contains(r.jsonKey)
            ? SyncScope.personal
            : SyncScope.localOnly;
    }
  }
  return r.defaultScope;
}

/// Bản ghi [item] có thuộc đường chiếu [r] trong phạm vi [scope] không.
/// Tách hai đường: `directMessages` chỉ nhận `channel == 'direct'`;
/// `familyMessages` trong `SyncScope.family` chỉ chiếu `channel != 'direct'`.
bool itemMatchesRouteScope(
  SyncScope scope,
  SyncRoute r,
  Map<String, dynamic> item,
) {
  if (scopeOfItem(r, item) != scope) return false;
  if (r.jsonKey == 'familyMessages' && scope == SyncScope.family) {
    return item['channel'] != 'direct';
  }
  if (r.jsonKey == 'directMessages') {
    return scope == SyncScope.family && item['channel'] == 'direct';
  }
  return true;
}
