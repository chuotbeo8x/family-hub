import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/check_invariants.dart';

void main() {
  group('Wave 13 CI Invariants', () {
    test('repository passes all 8 invariant checks cleanly', () {
      final problems = checkAllInvariants(Directory('..'));
      expect(problems, isEmpty);
    });

    test('1. checkNoRawDateTimeNow catches unannotated DateTime.now and skips ignores/comments/strings', () {
      final tmp = Directory.systemTemp.createTempSync('inv_now_');
      addTearDown(() => tmp.deleteSync(recursive: true));

      final stateDir = Directory('${tmp.path}/core/state')..createSync(recursive: true);
      final featDir = Directory('${tmp.path}/features/demo')..createSync(recursive: true);

      File('${stateDir.path}/sample.dart').writeAsStringSync('''
String bad() => DateTime.now().toIso8601String();
String okAnnotated() => DateTime.now().toIso8601String(); // invariant-ignore: ok
String okComment() => ''; // DateTime.now() in comment
String okString() => 'DateTime.now()';
''');
      File('${featDir.path}/view.dart').writeAsStringSync('''
/* block DateTime.now() comment */
DateTime alsoBad() => DateTime . now();
''');

      final hits = checkNoRawDateTimeNow(tmp);
      expect(hits, hasLength(2));
      expect(hits[0], contains('core/state/sample.dart:1'));
      expect(hits[1], contains('features/demo/view.dart:2'));
    });

    test('2. checkUsageLimitsParity catches drifted values and missing keys', () {
      final dartSrc = File('lib/core/cloud/usage_limits.dart').readAsStringSync();
      final tsSrc = File('../firebase/functions/src/limits.ts').readAsStringSync();
      final rulesSrc = File('../firebase/firestore.rules').readAsStringSync();

      expect(checkUsageLimitsParity(dartSrc, tsSrc, rulesSrc), isEmpty);

      final driftedTs = tsSrc.replaceFirst('familyMembers: 8,', 'familyMembers: 9,');
      final driftProblems = checkUsageLimitsParity(dartSrc, driftedTs, rulesSrc);
      expect(driftProblems, isNotEmpty);
      expect(driftProblems.join('\n'), contains('free.familyMembers'));

      final missingKeyRules = rulesSrc.replaceFirst("'vaultDocs': 10,", '');
      final missingProblems = checkUsageLimitsParity(dartSrc, tsSrc, missingKeyRules);
      expect(missingProblems.join('\n'), contains('account.vaultDocs'));
    });

    test('3. checkClanRoutesInFirestoreRules catches missing clan collection rule', () {
      final routesSrc = File('lib/core/sync/sync_routes.dart').readAsStringSync();
      final rulesSrc = File('../firebase/firestore.rules').readAsStringSync();

      expect(checkClanRoutesInFirestoreRules(routesSrc, rulesSrc), isEmpty);

      final brokenRules = rulesSrc.replaceFirst(
        'match /scholarshipAwards/{id}',
        'match /otherUnused/{id}',
      );
      final problems = checkClanRoutesInFirestoreRules(routesSrc, brokenRules);
      expect(problems, hasLength(1));
      expect(problems.first, contains('scholarshipAwards'));
    });

    test('4. checkVaultIsolation catches route leak and Firestore rule allowlist gaps', () {
      final routesSrc = File('lib/core/sync/sync_routes.dart').readAsStringSync();
      final rulesSrc = File('../firebase/firestore.rules').readAsStringSync();

      expect(checkVaultIsolation(routesSrc, rulesSrc), isEmpty);

      final leakedClanRoute = routesSrc.replaceFirst(
        "static const Set<String> _clanMultiSpaceKeys = {",
        "static const Set<String> _clanMultiSpaceKeys = {\n    'vaultDocs',",
      );
      expect(
        checkVaultIsolation(leakedClanRoute, rulesSrc).join('\n'),
        contains('_clanMultiSpaceKeys'),
      );

      final droppedFamilyDeny = rulesSrc.replaceAll("'vaultDocs',", '');
      final ruleProblems = checkVaultIsolation(routesSrc, droppedFamilyDeny);
      expect(ruleProblems.join('\n'), contains('vaultDocs'));
    });

    test('5. checkPushTypesHandled catches unhandled push types and ignores marker docs', () {
      final routerSrc = File(
        'lib/core/notifications/notification_deep_link.dart',
      ).readAsStringSync();

      final valid = checkPushTypesHandled({
        'events.ts': '''
data: {
  type: 'task',
  space: 'family',
  targetId: 't1',
}
''',
        'sos.ts': '''
tx.set(markerRef, {
  type: 'sosAck',
  targetId: 'a1',
});
''',
      }, routerSrc);
      expect(valid, isEmpty);

      final orphan = checkPushTypesHandled({
        'events.ts': '''
data: {
  type: 'orphan_alert',
  space: 'family',
  targetId: 'x1',
}
''',
      }, routerSrc);
      expect(orphan, hasLength(1));
      expect(orphan.first, contains('orphan_alert'));
    });

    test('6. checkNoSecretLogging catches secret interpolation or print and respects ignores', () {
      final tmp = Directory.systemTemp.createTempSync('inv_log_');
      addTearDown(() => tmp.deleteSync(recursive: true));

      File('${tmp.path}/leak.dart').writeAsStringSync('''
void f(String vaultPin, String recoveryCode, String dek) {
  debugPrint('pin=\$vaultPin');
  print(recoveryCode);
  debugPrint('ok=\$dek'); // invariant-ignore: masked test output
  // print(vaultPin);
}
''');
      final hits = checkNoSecretLogging(tmp);
      expect(hits, hasLength(2));
      expect(hits[0], contains('leak.dart:2'));
      expect(hits[1], contains('leak.dart:3'));
    });

    test('7. checkBackupStripsSecrets catches missing secret scrub in exportBackupJson', () {
      final appStateSrc = File('lib/core/state/app_state.dart').readAsStringSync();
      expect(checkBackupStripsSecrets(appStateSrc), isEmpty);

      final broken = appStateSrc.replaceFirst("'cloudUid',", '');
      final problems = checkBackupStripsSecrets(broken);
      expect(problems, hasLength(1));
      expect(problems.first, contains('cloudUid'));
    });

    test('8. checkSyncQueryIndexes catches a filtered sync route without its composite index', () {
      final syncSpace = File('lib/core/sync/sync_space.dart').readAsStringSync();
      final remoteStore = File('lib/core/sync/firestore_remote_store.dart').readAsStringSync();
      final indexes = File('../firebase/firestore.indexes.json').readAsStringSync();
      expect(checkSyncQueryIndexes(syncSpace, remoteStore, indexes), isEmpty);

      final filters = parseSyncQueryFilters(syncSpace);
      expect(
        filters.map((f) => '${f.collection}.${f.field}.${f.contains}'),
        containsAll(['directMessages.participantIds.true', 'scholarshipSubmissions.submittedById.false']),
      );

      // Bỏ chỉ mục ghép của tin nhắn riêng: phải báo thiếu.
      final config = jsonDecode(indexes) as Map<String, dynamic>;
      (config['indexes'] as List).removeWhere((ix) => (ix as Map)['collectionGroup'] == 'directMessages');
      final missing = checkSyncQueryIndexes(syncSpace, remoteStore, jsonEncode(config));
      expect(missing, hasLength(1));
      expect(missing.first, contains('directMessages'));
      expect(missing.first, contains('participantIds CONTAINS'));

      // Khai báo lại _at mà bỏ chiều giảm: phải báo.
      final config2 = jsonDecode(indexes) as Map<String, dynamic>;
      final syncDeletesAt = (config2['fieldOverrides'] as List)
          .cast<Map<String, dynamic>>()
          .firstWhere((o) => o['collectionGroup'] == 'syncDeletes' && o['fieldPath'] == '_at');
      (syncDeletesAt['indexes'] as List).removeWhere((i) => (i as Map)['order'] == 'DESCENDING');
      final dropped = checkSyncQueryIndexes(syncSpace, remoteStore, jsonEncode(config2));
      expect(dropped, hasLength(1));
      expect(dropped.first, contains('DESCENDING'));

      // Cách viết QueryFilter mới mà bộ kiểm không đọc được: phải báo, không im lặng bỏ qua.
      final unreadable = '$syncSpace\nfinal extra = QueryFilter.equals(\'x\', 1);\n';
      expect(
        checkSyncQueryIndexes(unreadable, remoteStore, indexes).single,
        contains('cần sửa checkSyncQueryIndexes'),
      );
    });
  });
}
