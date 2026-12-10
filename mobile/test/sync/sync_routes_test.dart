import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/sync/sync_routes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final json = FamilyHubState.sample().toJson();

  test('khong sot khoa: moi khoa cua toJson deu co trong syncRoutes', () {
    final missing = json.keys.where((k) => !syncRoutes.containsKey(k)).toList();
    expect(missing, isEmpty);
  });

  test('syncRoutes khong co khoa thua va jsonKey khop khoa', () {
    for (final e in syncRoutes.entries) {
      expect(e.value.jsonKey, e.key);
      expect(json.containsKey(e.key), isTrue,
          reason: '${e.key} khong co trong toJson');
    }
  });

  test('moi ban ghi mau cua route list gia dinh co idField khong rong', () {
    final bad = <String>{};
    for (final r in syncRoutes.values) {
      if (r.shape != RouteShape.list || r.defaultScope != SyncScope.family) {
        continue;
      }
      final v = json[r.jsonKey];
      expect(v, isA<List>(), reason: r.jsonKey);
      for (final rec in v as List) {
        expect(rec, isA<Map>(), reason: r.jsonKey);
        final id = (rec as Map)[r.idField];
        if ((id?.toString() ?? '').isEmpty)
          bad.add('${r.jsonKey}.${r.idField}');
      }
    }
    expect(bad, isEmpty);
  });

  test('scopeOfItem theo spaceOwner', () {
    final r = syncRoutes['shoppingList']!;
    expect(scopeOfItem(r, {'spaceOwner': 'PERSONAL'}), SyncScope.personal);
    expect(scopeOfItem(r, {'spaceOwner': 'personal'}), SyncScope.personal);
    expect(scopeOfItem(r, {'spaceOwner': 'family'}), SyncScope.family);
    expect(scopeOfItem(r, {'spaceOwner': 'FAMILY'}), SyncScope.family);
    expect(scopeOfItem(r, {'spaceOwner': 'clan'}), SyncScope.clan);
    expect(scopeOfItem(r, {'spaceOwner': 'CLAN'}), SyncScope.clan);
    expect(scopeOfItem(r, {'id': 'x'}), SyncScope.family);
    expect(scopeOfItem(r, {'spaceOwner': 'la'}), SyncScope.family);
  });

  test('vaultDocs, vaultAuditLogs, emergencyGrant, sosLog la localOnly bat ke noi dung', () {
    for (final k in ['vaultDocs', 'vaultAuditLogs', 'emergencyGrant', 'sosLog']) {
      final r = syncRoutes[k]!;
      expect(r.defaultScope, SyncScope.localOnly);
      expect(scopeOfItem(r, {'spaceOwner': 'family'}), SyncScope.localOnly);
      expect(scopeOfItem(r, {'spaceOwner': 'clan'}), SyncScope.localOnly);
    }
  });

  test('medicineStocks dung alarmId va pillsLeft', () {
    final r = syncRoutes['medicineStocks']!;
    expect(r.idField, 'alarmId');
    expect(r.counterFields, ['pillsLeft']);
  });

  test('hinh dang mapOfDocs va singleDoc theo brief', () {
    for (final k in [
      'menu',
      'dietTags',
      'careLastContactedIso',
      'careSnoozedUntilIso'
    ]) {
      expect(syncRoutes[k]!.shape, RouteShape.mapOfDocs, reason: k);
    }
    for (final k in ['mealSlots', 'fundAccount', 'spaceSettings']) {
      expect(syncRoutes[k]!.shape, RouteShape.singleDoc, reason: k);
    }
  });

  test('spaceField rieng: space, spaceType, channel', () {
    expect(scopeOfItem(syncRoutes['eventRsvps']!, {'space': 'clan'}), SyncScope.clan);
    expect(scopeOfItem(syncRoutes['spaceInvites']!, {'spaceType': 'personal'}),
        SyncScope.localOnly);
    final m = syncRoutes['familyMessages']!;
    expect(scopeOfItem(m, {'channel': 'clanBroadcast'}), SyncScope.clan);
    expect(scopeOfItem(m, {'channel': 'direct'}), SyncScope.family);
    expect(scopeOfItem(m, {'channel': 'family'}), SyncScope.family);
  });

  test('persons thuoc gia dinh, chi them va sua', () {
    final r = syncRoutes['persons']!;
    expect(r.defaultScope, SyncScope.family);
    expect(r.upsertOnly, isTrue);
  });

  test('spaceSettings va categoryBudgets chi gui khoa con theo khong gian', () {
    expect(syncRoutes['spaceSettings']!.spaceSubKey, isTrue);
    expect(syncRoutes['categoryBudgets']!.spaceSubKey, isTrue);
    expect(syncRoutes['categoryBudgets']!.defaultScope, SyncScope.family);
  });

  test('guard: khoa danh dau khong gian trong ban ghi mau khop spaceField', () {
    const markers = ['spaceOwner', 'space', 'spaceType'];
    final bad = <String>{};
    for (final r in syncRoutes.values) {
      if (r.shape != RouteShape.list || r.defaultScope != SyncScope.family) continue;
      for (final rec in json[r.jsonKey] as List) {
        for (final m in markers) {
          if ((rec as Map).containsKey(m) && m != r.spaceField) {
            bad.add('${r.jsonKey} co $m nhung spaceField=${r.spaceField}');
          }
        }
      }
    }
    expect(bad, isEmpty);
  });

  group('dinh tuyen Dong ho', () {
    test('ban ghi spaceOwner clan thuoc pham vi clan', () {
      expect(
        scopeOfItem(syncRoutes['tasks']!, {'spaceOwner': 'clan'}),
        SyncScope.clan,
      );
      expect(
        scopeOfItem(syncRoutes['tasks']!, {'spaceOwner': 'CLAN'}),
        SyncScope.clan,
      );
    });

    test('fundEntries upsertOnly, treeChanges va scholarshipAwards thuoc clan', () {
      final fe = syncRoutes['fundEntries']!;
      expect(fe.defaultScope, SyncScope.clan);
      expect(fe.shape, RouteShape.list);
      expect(fe.upsertOnly, isTrue);

      final tc = syncRoutes['treeChanges']!;
      expect(tc.defaultScope, SyncScope.clan);
      expect(tc.shape, RouteShape.list);

      final sa = syncRoutes['scholarshipAwards']!;
      expect(sa.defaultScope, SyncScope.clan);
      expect(sa.shape, RouteShape.list);
      expect(retiredFromFamily, contains('scholarshipAwards'));
    });

    test('forScope(clan) chua route ho va multi-space, khong chua route chi cua nha hay o may', () {
      final keys = {for (final r in SyncRoutes.forScope(SyncScope.clan)) r.jsonKey};
      expect(
        keys,
        containsAll([
          'fundEntries',
          'fundAccount',
          'fundCampaigns',
          'scholarshipRounds',
          'scholarshipSubmissions',
          'scholarshipAwards',
          'treeChanges',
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
        ]),
      );
      for (final excluded in [
        'vaultDocs',
        'medTakes',
        'shoppingList',
        'persons',
        'menu',
        'dishes',
        'mealSlots',
        'dietTags',
        'medicineDoses',
        'medicineStocks',
        'medicalVisits',
        'vitals',
        'vaccines',
        'vehicles',
        'maintenanceLogs',
        'appliances',
        'applianceRepairs',
        'classSchedules',
        'studentProfiles',
        'termResults',
        'schoolFees',
        'examSchedules',
        'loans',
        'recurringBills',
        'loveMessages',
        'careLastContactedIso',
        'careSnoozedUntilIso',
        'seniorContacts',
        'genealogy',
        'mergeSnapshots',
        'clanEnabled',
      ]) {
        expect(keys, isNot(contains(excluded)), reason: excluded);
      }
      expect(keys, hasLength(20));
    });

    test('forScope(family) loai retiredFromFamily, forScope(localOnly) rong', () {
      final famKeys = {for (final r in SyncRoutes.forScope(SyncScope.family)) r.jsonKey};
      for (final retired in retiredFromFamily) {
        expect(famKeys, isNot(contains(retired)), reason: retired);
      }
      expect(famKeys, isNot(contains('treeChanges')));
      expect(famKeys, containsAll(['persons', 'shoppingList', 'tasks', 'spaceSettings']));
      expect(SyncRoutes.forScope(SyncScope.localOnly), isEmpty);
    });

    test('clanVirtualRoutes co clanPersons, clanEdges, treeEdits (upsertOnly)', () {
      expect(clanVirtualRoutes.keys,
          unorderedEquals(['clanPersons', 'clanEdges', 'treeEdits']));
      for (final e in clanVirtualRoutes.entries) {
        expect(e.value.jsonKey, e.key);
        expect(e.value.defaultScope, SyncScope.clan);
        expect(e.value.shape, RouteShape.list);
        expect(e.value.idField, 'id');
      }
      expect(clanVirtualRoutes['clanPersons']!.upsertOnly, isFalse);
      expect(clanVirtualRoutes['clanEdges']!.upsertOnly, isFalse);
      expect(clanVirtualRoutes['treeEdits']!.upsertOnly, isTrue);
    });

    test('forScope(personal) chua ho so ca nhan, tien ich ca nhan va route multi-space, khong chua localOnly/vault', () {
      final keys = {
        for (final r in SyncRoutes.forScope(SyncScope.personal)) r.jsonKey
      };
      expect(
        keys,
        containsAll([
          'userProfile',
          'splits',
          'wheelOptions',
          'savedNotifications',
          'readNotificationIds',
          'archivedNotificationIds',
          'snoozedNotificationUntilIso',
          'careMutedPersonIds',
          'tasks',
          'plans',
          'expenses',
          'medicineDoses',
          'examSchedules',
          'spaceSettings',
          'categoryBudgets',
        ]),
      );
      for (final excluded in [
        'vaultDocs',
        'vaultAuditLogs',
        'emergencyGrant',
        'sosLog',
        'isSeniorMode',
        'appSettings',
        'activeSpace',
        'authAccount',
        'fundAccount',
        'treeChanges',
      ]) {
        expect(keys, isNot(contains(excluded)), reason: excluded);
      }
    });
  });
}
