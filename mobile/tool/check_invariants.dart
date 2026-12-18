// Kiểm tra các bất biến hệ thống giữa app Flutter và máy chủ Firebase.
// Chạy trong thư mục mobile/ (hoặc truyền `--root <repo>`):
//
//   dart run tool/check_invariants.dart
//
// 8 bất biến được kiểm tự động trên CI:
// 1. Không gọi `DateTime.now()` trực tiếp trong `lib/core/state/**` và `lib/features/**`
//    (dùng `hubNow()`; ngoại lệ tường minh gắn `// invariant-ignore: ...`).
// 2. Đồng nhất `UsageLimits.defaults` (Dart), `DEFAULT_LIMITS` (Cloud Functions),
//    và `defaultLimits()` (Firestore Rules).
// 3. Mọi route Dòng họ (`_c`, `clanVirtualRoutes`, `_clanMultiSpaceKeys`) phải có
//    rule tương ứng trong `match /clans/{cid}` của `firebase/firestore.rules`.
// 4. Các khoá Két (`vaultPrivateKeys` + `vaultMeta`) luôn là `localOnly`, không rò
//    vào `_clanMultiSpaceKeys` / `_personalMultiSpaceKeys`, và bị chặn đọc/ghi dưới
//    `families/{fid}` và `clans/{cid}` trong Firestore Rules.
// 5. Mọi `type` thông báo đẩy do Cloud Functions tạo đều có `case` xử lý trong
//    `NotificationDeepLinkRouter.open`.
// 6. Không log thông tin nhạy cảm (`vaultPin`, `recoveryCode`, `passphrase`,
//    `fcmToken`, `customToken`, `dek`) bằng `print`/`debugPrint` trong `mobile/lib`.
// 7. `exportBackupJson` luôn xoá sạch bí mật/khoá cục bộ và cổng Két theo nền tảng.
// 8. Truy vấn đồng bộ của app có chỉ mục trong `firebase/firestore.indexes.json`:
//    route lọc theo người (`queryFilterFor` trong `sync_space.dart`) cần chỉ mục
//    ghép [trường lọc, `_at` tăng dần]; khai báo lại `_at` ở fieldOverrides phải
//    giữ chỉ mục tăng và giảm phạm vi collection.
import 'dart:convert';
import 'dart:io';

const _ignoreMarker = 'invariant-ignore';

Future<void> main(List<String> args) async {
  final root = resolveRepoRoot(args);
  final problems = checkAllInvariants(root);
  if (problems.isEmpty) {
    stdout.writeln('Kiểm tra bất biến hệ thống: ổn (8/8).');
    return;
  }
  stderr.writeln(
    'Kiểm tra bất biến hệ thống: phát hiện ${problems.length} vi phạm.',
  );
  for (final p in problems) {
    stderr.writeln('- $p');
  }
  exit(1);
}

Directory resolveRepoRoot([List<String> args = const []]) {
  final idx = args.indexOf('--root');
  if (idx >= 0 && idx + 1 < args.length) {
    return Directory(args[idx + 1]);
  }
  if (File('pubspec.yaml').existsSync() && Directory('../firebase').existsSync()) {
    return Directory('..');
  }
  return Directory.current;
}

List<String> checkAllInvariants(Directory repoRoot) {
  final root = repoRoot.path;
  final mobileLib = Directory('$root/mobile/lib');
  final limitsDart = File('$root/mobile/lib/core/cloud/usage_limits.dart');
  final limitsTs = File('$root/firebase/functions/src/limits.ts');
  final rulesFile = File('$root/firebase/firestore.rules');
  final syncRoutesFile = File('$root/mobile/lib/core/sync/sync_routes.dart');
  final deepLinkFile =
      File('$root/mobile/lib/core/notifications/notification_deep_link.dart');
  final appStateFile = File('$root/mobile/lib/core/state/app_state.dart');
  final functionsSrcDir = Directory('$root/firebase/functions/src');
  final syncSpaceFile = File('$root/mobile/lib/core/sync/sync_space.dart');
  final remoteStoreFile =
      File('$root/mobile/lib/core/sync/firestore_remote_store.dart');
  final indexesFile = File('$root/firebase/firestore.indexes.json');

  final missingFiles = <String>[
    for (final f in [
      limitsDart,
      limitsTs,
      rulesFile,
      syncRoutesFile,
      deepLinkFile,
      appStateFile,
      syncSpaceFile,
      remoteStoreFile,
      indexesFile,
    ])
      if (!f.existsSync()) 'Thiếu tệp kiểm tra bất biến: ${f.path}',
    if (!mobileLib.existsSync()) 'Thiếu thư mục: ${mobileLib.path}',
    if (!functionsSrcDir.existsSync()) 'Thiếu thư mục: ${functionsSrcDir.path}',
  ];
  if (missingFiles.isNotEmpty) return missingFiles;

  final fnSources = <String, String>{};
  for (final ent in functionsSrcDir.listSync(recursive: true)) {
    if (ent is File && ent.path.endsWith('.ts')) {
      fnSources[ent.path] = ent.readAsStringSync();
    }
  }

  return [
    ...checkNoRawDateTimeNow(mobileLib),
    ...checkUsageLimitsParity(
      limitsDart.readAsStringSync(),
      limitsTs.readAsStringSync(),
      rulesFile.readAsStringSync(),
    ),
    ...checkClanRoutesInFirestoreRules(
      syncRoutesFile.readAsStringSync(),
      rulesFile.readAsStringSync(),
    ),
    ...checkVaultIsolation(
      syncRoutesFile.readAsStringSync(),
      rulesFile.readAsStringSync(),
    ),
    ...checkPushTypesHandled(fnSources, deepLinkFile.readAsStringSync()),
    ...checkNoSecretLogging(mobileLib),
    ...checkBackupStripsSecrets(appStateFile.readAsStringSync()),
    ...checkSyncQueryIndexes(
      syncSpaceFile.readAsStringSync(),
      remoteStoreFile.readAsStringSync(),
      indexesFile.readAsStringSync(),
    ),
  ];
}

// ---------------------------------------------------------------------------
// 1. Không gọi DateTime.now() trực tiếp trong state/features
// ---------------------------------------------------------------------------

final RegExp _rawDateTimeNowRe = RegExp(r'\bDateTime\s*\.\s*now\s*\(');

List<String> checkNoRawDateTimeNow(Directory mobileLibDir) {
  final problems = <String>[];
  final roots = [
    Directory('${mobileLibDir.path}/core/state'),
    Directory('${mobileLibDir.path}/features'),
  ];
  for (final dir in roots) {
    if (!dir.existsSync()) continue;
    final files = dir
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final file in files) {
      final rawLines = const LineSplitter().convert(file.readAsStringSync());
      final stripped =
          _stripCommentsAndStrings(rawLines.join('\n')).split('\n');
      for (var i = 0; i < rawLines.length && i < stripped.length; i++) {
        if (rawLines[i].contains(_ignoreMarker)) continue;
        if (_rawDateTimeNowRe.hasMatch(stripped[i])) {
          final rel = _relativeUnder(file.path, mobileLibDir.path);
          problems.add(
            '$rel:${i + 1} gọi DateTime.now() trực tiếp; hãy dùng hubNow() '
            'hoặc gắn // $_ignoreMarker: <lý do>.',
          );
        }
      }
    }
  }
  return problems;
}

// ---------------------------------------------------------------------------
// 2. Đồng nhất UsageLimits mặc định (Dart / Functions TS / Firestore Rules)
// ---------------------------------------------------------------------------

List<String> checkUsageLimitsParity(
  String dartSource,
  String tsSource,
  String rulesSource,
) {
  final dartMap = _parseNestedIntMap(
    dartSource,
    startMarker: 'static const defaults = UsageLimits(',
    unlimitedSymbol: 'unlimited',
  );
  final tsMap = _parseNestedIntMap(
    tsSource,
    startMarker: 'export const DEFAULT_LIMITS',
    unlimitedSymbol: 'UNLIMITED',
  );
  final rulesMap = _parseNestedIntMap(
    rulesSource,
    startMarker: 'function defaultLimits()',
    unlimitedSymbol: null,
  );

  final problems = <String>[];
  if (dartMap == null || dartMap.isEmpty) {
    problems.add('Không đọc được UsageLimits.defaults trong usage_limits.dart.');
  }
  if (tsMap == null || tsMap.isEmpty) {
    problems.add('Không đọc được DEFAULT_LIMITS trong limits.ts.');
  }
  if (rulesMap == null || rulesMap.isEmpty) {
    problems.add('Không đọc được defaultLimits() trong firestore.rules.');
  }
  if (problems.isNotEmpty) return problems;

  final sources = <String, Map<String, Map<String, int>>>{
    'usage_limits.dart': dartMap!,
    'limits.ts': tsMap!,
    'firestore.rules': rulesMap!,
  };
  final allGroups = <String>{
    for (final m in sources.values) ...m.keys,
  };
  for (final group in allGroups) {
    final allKeys = <String>{
      for (final m in sources.values)
        if (m[group] != null) ...m[group]!.keys,
    };
    for (final key in allKeys) {
      final baseline = sources['usage_limits.dart']?[group]?[key];
      for (final entry in sources.entries) {
        final v = entry.value[group]?[key];
        if (v == null) {
          problems.add('${entry.key} thiếu giới hạn $group.$key.');
        } else if (baseline != null && v != baseline) {
          problems.add(
            'Lệch giới hạn $group.$key: ${entry.key}=$v '
            'khác usage_limits.dart=$baseline.',
          );
        }
      }
    }
  }
  return problems;
}

Map<String, Map<String, int>>? _parseNestedIntMap(
  String src, {
  required String startMarker,
  required String? unlimitedSymbol,
}) {
  final markerPos = src.indexOf(startMarker);
  if (markerPos < 0) return null;
  var braceStart = src.indexOf('{', markerPos + startMarker.length);
  if (braceStart < 0) return null;
  if (startMarker.contains('defaultLimits()')) {
    final returnPos = src.indexOf('return', braceStart);
    if (returnPos < 0) return null;
    braceStart = src.indexOf('{', returnPos);
    if (braceStart < 0) return null;
  }
  final block = _extractBalancedBraces(src, braceStart);
  if (block == null) return null;

  final out = <String, Map<String, int>>{};
  final groupRe = RegExp(r"""['"]?([A-Za-z0-9_]+)['"]?\s*:\s*\{""");
  var searchFrom = 1;
  while (searchFrom < block.length) {
    final m = groupRe.firstMatch(block.substring(searchFrom));
    if (m == null) break;
    final absMatchStart = searchFrom + m.start;
    final innerOpen = searchFrom + m.end - 1;
    // Skip matches inside deeper blocks by tracking depth up to absMatchStart.
    if (_depthAt(block, absMatchStart) != 1) {
      searchFrom = innerOpen + 1;
      continue;
    }
    final inner = _extractBalancedBraces(block, innerOpen);
    if (inner == null) break;
    final groupName = m.group(1)!;
    final values = <String, int>{};
    final entryRe = RegExp(
      r"""['"]?([A-Za-z0-9_]+)['"]?\s*:\s*(-?\d+"""
      '${unlimitedSymbol != null ? '|$unlimitedSymbol' : ''}'
      r')',
    );
    for (final em in entryRe.allMatches(inner)) {
      final rawVal = em.group(2)!;
      final val = rawVal == unlimitedSymbol ? -1 : int.parse(rawVal);
      values[em.group(1)!] = val;
    }
    out[groupName] = values;
    searchFrom = innerOpen + inner.length;
  }
  return out;
}

int _depthAt(String src, int index) {
  var d = 0;
  for (var i = 0; i < index; i++) {
    final c = src.codeUnitAt(i);
    if (c == 0x7B) d++;
    if (c == 0x7D) d--;
  }
  return d;
}

// ---------------------------------------------------------------------------
// 3. Mọi route Dòng họ đều có rule trong match /clans/{cid}
// ---------------------------------------------------------------------------

List<String> checkClanRoutesInFirestoreRules(
  String syncRoutesSource,
  String firestoreRulesSource,
) {
  final problems = <String>[];
  final clanRoutes = _parseClanRouteKeys(syncRoutesSource);
  if (clanRoutes.isEmpty) {
    return ['Không phân tích được danh sách route Dòng họ từ sync_routes.dart.'];
  }
  final clansBlock = _extractClansRulesBlock(firestoreRulesSource);
  if (clansBlock == null) {
    return ['Không tìm thấy khối match /clans/{cid} trong firestore.rules.'];
  }
  final ruleCols = <String>{
    for (final m in RegExp(r'match\s+/([A-Za-z0-9_]+)/\{').allMatches(clansBlock))
      m.group(1)!,
  };
  for (final col in clanRoutes) {
    if (!ruleCols.contains(col)) {
      problems.add(
        'Route dòng họ "$col" trong sync_routes.dart chưa có '
        'match /$col/{...} trong match /clans/{cid} của firestore.rules.',
      );
    }
  }
  return problems;
}

Set<String> _parseClanRouteKeys(String src) {
  final out = <String>{};
  for (final m in RegExp(
    r"""SyncRoute\(\s*['"]([A-Za-z0-9_]+)['"]\s*,\s*_c\b""",
  ).allMatches(src)) {
    out.add(m.group(1)!);
  }
  out.addAll(_parseStringSet(src, '_clanMultiSpaceKeys'));
  return out;
}

String? _extractClansRulesBlock(String rules) {
  final m = RegExp(r'match\s+/clans/\{cid\}\s*\{').firstMatch(rules);
  if (m == null) return null;
  return _extractBalancedBraces(rules, m.end - 1);
}

// ---------------------------------------------------------------------------
// 4. Cách ly tuyệt đối Két bảo mật
// ---------------------------------------------------------------------------

List<String> checkVaultIsolation(
  String syncRoutesSource,
  String firestoreRulesSource,
) {
  final problems = <String>[];
  final vaultKeys = _parseStringSet(syncRoutesSource, 'vaultPrivateKeys');
  if (!vaultKeys.containsAll({'vaultDocs', 'vaultAuditLogs', 'emergencyGrant'})) {
    problems.add(
      'vaultPrivateKeys trong sync_routes.dart phải chứa đủ '
      'vaultDocs, vaultAuditLogs, emergencyGrant.',
    );
    return problems;
  }

  final clanMulti = _parseStringSet(syncRoutesSource, '_clanMultiSpaceKeys');
  final personalMulti =
      _parseStringSet(syncRoutesSource, '_personalMultiSpaceKeys');

  for (final key in vaultKeys) {
    final hasLocalRoute = RegExp(
      r"""['"]""" +
          RegExp.escape(key) +
          r"""['"]\s*:\s*SyncRoute\(\s*['"]""" +
          RegExp.escape(key) +
          r"""['"]\s*,\s*_l\b""",
    ).hasMatch(syncRoutesSource);
    if (!hasLocalRoute) {
      problems.add('Khoá Két "$key" phải được gán SyncScope.localOnly (_l).');
    }
    if (clanMulti.contains(key)) {
      problems.add('Khoá Két "$key" không được phép xuất hiện trong _clanMultiSpaceKeys.');
    }
    if (personalMulti.contains(key)) {
      problems.add(
        'Khoá Két "$key" không được phép xuất hiện trong _personalMultiSpaceKeys.',
      );
    }
  }

  // Kiểm tra deny-list đọc/ghi ở match /families/{fid} -> match /{coll}/{docId}.
  final famCatchAllMatch =
      RegExp(r'match\s+/\{coll\}/\{docId\}\s*\{').firstMatch(firestoreRulesSource);
  if (famCatchAllMatch == null) {
    problems.add('Không thấy match /{coll}/{docId} trong firestore.rules.');
    return problems;
  }
  final famBlock =
      _extractBalancedBraces(firestoreRulesSource, famCatchAllMatch.end - 1);
  if (famBlock == null) {
    problems.add('Không đọc được khối match /{coll}/{docId} trong firestore.rules.');
    return problems;
  }
  final readMatch =
      RegExp(r'allow\s+read\s*:[\s\S]*?;').firstMatch(famBlock)?.group(0) ?? '';
  final writeMatch =
      RegExp(r'allow\s+write\s*:[\s\S]*?;').firstMatch(famBlock)?.group(0) ?? '';
  final mustDeny = {...vaultKeys, 'vaultMeta'};
  for (final key in mustDeny) {
    if (!readMatch.contains("'$key'") && !readMatch.contains('"$key"')) {
      problems.add(
        'firestore.rules families/{fid} allow read phải chặn collection Két "$key".',
      );
    }
    if (!writeMatch.contains("'$key'") && !writeMatch.contains('"$key"')) {
      problems.add(
        'firestore.rules families/{fid} allow write phải chặn collection Két "$key".',
      );
    }
  }

  final clansBlock = _extractClansRulesBlock(firestoreRulesSource);
  if (clansBlock != null) {
    for (final key in mustDeny) {
      if (RegExp(r'match\s+/' + RegExp.escape(key) + r'\s*/').hasMatch(clansBlock)) {
        problems.add(
          'firestore.rules clans/{cid} tuyệt đối không được khai báo rule cho "$key".',
        );
      }
    }
  }
  return problems;
}

// ---------------------------------------------------------------------------
// 5. Đồng bộ push payload type (Functions -> NotificationDeepLinkRouter.open)
// ---------------------------------------------------------------------------

final RegExp _pushPayloadTypeRe = RegExp(
  r"""type:\s*['"]([A-Za-z0-9_]+)['"]\s*,\s*\n\s*space\b""",
  multiLine: true,
);

List<String> checkPushTypesHandled(
  Map<String, String> functionSourcesByPath,
  String deepLinkRouterSource,
) {
  final problems = <String>[];
  final emitted = <String, Set<String>>{};
  for (final entry in functionSourcesByPath.entries) {
    final cleaned = _stripCommentsOnly(entry.value);
    for (final m in _pushPayloadTypeRe.allMatches(cleaned)) {
      final type = m.group(1)!;
      emitted.putIfAbsent(type, () => <String>{}).add(entry.key);
    }
  }
  if (emitted.isEmpty) {
    return ['Không tìm thấy push type nào trong firebase/functions/src/*.ts.'];
  }
  final handled = <String>{
    for (final m
        in RegExp(r"""case\s+['"]([A-Za-z0-9_]+)['"]\s*:""").allMatches(
      _stripCommentsOnly(deepLinkRouterSource),
    ))
      m.group(1)!,
  };
  for (final entry in emitted.entries) {
    if (!handled.contains(entry.key)) {
      final files = entry.value.toList()..sort();
      problems.add(
        'Loại thông báo đẩy "${entry.key}" (${files.join(', ')}) '
        'chưa có case xử lý trong NotificationDeepLinkRouter.open.',
      );
    }
  }
  return problems;
}

// ---------------------------------------------------------------------------
// 6. Không log thông tin nhạy cảm trong mobile/lib
// ---------------------------------------------------------------------------

final RegExp _logCallRe = RegExp(r'\b(?:debugPrint|print)\s*\(');
final RegExp _secretIdentRe = RegExp(
  r'\b(?:vaultPin|recoveryCode|passphrase|fcmToken|customToken|dek)\b',
);

List<String> checkNoSecretLogging(Directory mobileLibDir) {
  final problems = <String>[];
  if (!mobileLibDir.existsSync()) return problems;
  final files = mobileLibDir
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final file in files) {
    final rawLines = const LineSplitter().convert(file.readAsStringSync());
    final noComments = _stripCommentsOnly(rawLines.join('\n')).split('\n');
    for (var i = 0; i < rawLines.length && i < noComments.length; i++) {
      if (rawLines[i].contains(_ignoreMarker)) continue;
      final line = noComments[i];
      if (_logCallRe.hasMatch(line) && _secretIdentRe.hasMatch(line)) {
        final rel = _relativeUnder(file.path, mobileLibDir.path);
        problems.add(
          '$rel:${i + 1} có thể làm lộ khoá/bí mật trong print/debugPrint '
          '(nếu an toàn có chủ đích, gắn // $_ignoreMarker: <lý do>).',
        );
      }
    }
  }
  return problems;
}

// ---------------------------------------------------------------------------
// 7. exportBackupJson xoá sạch bí mật và khoá gắn cloud
// ---------------------------------------------------------------------------

List<String> checkBackupStripsSecrets(String appStateSource) {
  final problems = <String>[];
  final fnPos = appStateSource.indexOf('exportBackupJson(');
  if (fnPos < 0) {
    return ['Không tìm thấy exportBackupJson trong app_state.dart.'];
  }
  final parenClose = appStateSource.indexOf(')', fnPos);
  final open = parenClose >= 0 ? appStateSource.indexOf('{', parenClose) : -1;
  final body = open >= 0 ? _extractBalancedBraces(appStateSource, open) : null;
  if (body == null) {
    return ['Không đọc được thân hàm exportBackupJson trong app_state.dart.'];
  }
  const requiredStrippedKeys = [
    'vaultPin',
    'vaultPinInitialized',
    'pinFailedCount',
    'pinLockedUntil',
    'cloudUid',
    'cloudFamilyId',
    'cloudClanId',
    'emergencyGrant',
    'vaultAuditLogs',
  ];
  for (final key in requiredStrippedKeys) {
    if (!body.contains("'$key'") && !body.contains('"$key"')) {
      problems.add('exportBackupJson thiếu bước xoá khoá nhạy cảm "$key".');
    }
  }
  if (!body.contains('PlatformCapabilities.canAccessVault')) {
    problems.add(
      'exportBackupJson thiếu kiểm tra PlatformCapabilities.canAccessVault cho vaultDocs.',
    );
  }
  return problems;
}

// ---------------------------------------------------------------------------
// 8. Truy vấn đồng bộ của app ↔ firestore.indexes.json
// ---------------------------------------------------------------------------

/// Một route lọc theo người: tải `collection` với điều kiện trên `field`.
class SyncQueryFilter {
  const SyncQueryFilter(this.collection, this.field, {required this.contains});
  final String collection;
  final String field;

  /// `arrayContains` (true) hay `isEqualTo` (false).
  final bool contains;
}

/// Đọc các cặp (route, trường lọc) trong mọi `queryFilterFor:` của sync_space.dart.
List<SyncQueryFilter> parseSyncQueryFilters(String syncSpaceSource) {
  final out = <SyncQueryFilter>[];
  for (final m in RegExp(r'queryFilterFor:\s*\([^)]*\)\s*\{')
      .allMatches(syncSpaceSource)) {
    final body = _extractBalancedBraces(syncSpaceSource, m.end - 1);
    if (body == null) continue;
    final route = RegExp(r"""jsonKey\s*!=\s*['"]([A-Za-z0-9_]+)['"]""")
        .firstMatch(body)
        ?.group(1);
    final filter = RegExp(
      r"""QueryFilter(\.equals)?\(\s*['"]([A-Za-z0-9_.]+)['"]""",
    ).firstMatch(body);
    if (route == null || filter == null) continue;
    out.add(SyncQueryFilter(
      route,
      filter.group(2)!,
      contains: filter.group(1) == null,
    ));
  }
  return out;
}

List<String> checkSyncQueryIndexes(
  String syncSpaceSource,
  String remoteStoreSource,
  String indexesJson,
) {
  final problems = <String>[];
  final timeField =
      RegExp(r"""\.where\(\s*['"]([A-Za-z0-9_]+)['"]\s*,\s*isGreaterThan:""")
          .firstMatch(remoteStoreSource)
          ?.group(1);
  if (timeField == null) {
    return [
      'Không tìm thấy truy vấn "đổi từ lúc" (.where(..., isGreaterThan:)) '
          'trong firestore_remote_store.dart để kiểm chỉ mục.',
    ];
  }
  final filters = parseSyncQueryFilters(syncSpaceSource);
  final usesFilter =
      RegExp(r'\bQueryFilter(\.equals)?\(').allMatches(syncSpaceSource).length;
  if (filters.length != usesFilter) {
    problems.add(
      'sync_space.dart có $usesFilter chỗ tạo QueryFilter nhưng chỉ đọc được '
      '${filters.length} cặp route/trường trong queryFilterFor: cần sửa '
      'checkSyncQueryIndexes cho cách viết mới.',
    );
  }

  final Map<String, dynamic> config;
  try {
    config = jsonDecode(indexesJson) as Map<String, dynamic>;
  } on FormatException catch (e) {
    return ['firestore.indexes.json không đọc được: ${e.message}'];
  }
  final indexes =
      (config['indexes'] as List? ?? const []).cast<Map<String, dynamic>>();
  final overrides = (config['fieldOverrides'] as List? ?? const [])
      .cast<Map<String, dynamic>>();

  for (final f in filters) {
    final ok = indexes.any((ix) {
      if (ix['collectionGroup'] != f.collection ||
          ix['queryScope'] != 'COLLECTION') {
        return false;
      }
      final fields = (ix['fields'] as List)
          .cast<Map<String, dynamic>>()
          .where((x) => x['fieldPath'] != '__name__')
          .toList();
      return fields.length == 2 &&
          fields[0]['fieldPath'] == f.field &&
          (f.contains
              ? fields[0]['arrayConfig'] == 'CONTAINS'
              : fields[0]['order'] != null) &&
          fields[1]['fieldPath'] == timeField &&
          fields[1]['order'] == 'ASCENDING';
    });
    if (!ok) {
      final kind = f.contains ? 'CONTAINS' : 'ASCENDING';
      problems.add(
        'Route "${f.collection}" lọc theo ${f.field} khi đồng bộ nhưng '
        'firestore.indexes.json chưa có chỉ mục ghép '
        '[${f.field} $kind, $timeField ASCENDING] phạm vi COLLECTION.',
      );
    }
  }

  // Đồng bộ đọc "đổi từ lúc" (tăng) và "đổi gần nhất" (giảm) trên trường thời
  // gian của mọi collection; khai báo lại trường này thì phải giữ cả hai.
  for (final o in overrides.where((o) => o['fieldPath'] == timeField)) {
    final kept =
        (o['indexes'] as List? ?? const []).cast<Map<String, dynamic>>();
    for (final dir in const ['ASCENDING', 'DESCENDING']) {
      final has =
          kept.any((i) => i['queryScope'] == 'COLLECTION' && i['order'] == dir);
      if (!has) {
        problems.add(
          'fieldOverrides khai báo lại ${o['collectionGroup']}.$timeField nhưng '
          'bỏ chỉ mục $dir phạm vi COLLECTION mà đồng bộ cần.',
        );
      }
    }
  }
  return problems;
}

// ---------------------------------------------------------------------------
// Helpers tách khối / làm sạch chú thích
// ---------------------------------------------------------------------------

Set<String> _parseStringSet(String src, String name) {
  final re = RegExp(
    RegExp.escape(name) + r'\s*=\s*(?:<[^>]+>)?\s*\{([^}]*)\}',
    multiLine: true,
  );
  final m = re.firstMatch(src);
  if (m == null) return const {};
  return {
    for (final sm in RegExp(r"""['"]([A-Za-z0-9_]+)['"]""").allMatches(m.group(1)!))
      sm.group(1)!,
  };
}

String? _extractBalancedBraces(String src, int openIndex) {
  if (openIndex < 0 || openIndex >= src.length || src[openIndex] != '{') {
    return null;
  }
  var depth = 0;
  String? quote;
  var lineComment = false;
  var blockComment = 0;
  for (var i = openIndex; i < src.length; i++) {
    final c = src[i];
    final next = i + 1 < src.length ? src[i + 1] : '';
    if (lineComment) {
      if (c == '\n') lineComment = false;
      continue;
    }
    if (blockComment > 0) {
      if (c == '/' && next == '*') {
        blockComment++;
        i++;
      } else if (c == '*' && next == '/') {
        blockComment--;
        i++;
      }
      continue;
    }
    if (quote != null) {
      if (c == r'\' && i + 1 < src.length) {
        i++;
        continue;
      }
      if (c == quote) quote = null;
      continue;
    }
    if (c == '/' && next == '/') {
      lineComment = true;
      i++;
      continue;
    }
    if (c == '/' && next == '*') {
      blockComment = 1;
      i++;
      continue;
    }
    if (c == '"' || c == "'") {
      quote = c;
      continue;
    }
    if (c == '{') {
      depth++;
    } else if (c == '}') {
      depth--;
      if (depth == 0) {
        return src.substring(openIndex, i + 1);
      }
    }
  }
  return null;
}

String _relativeUnder(String full, String base) {
  final normFull = full.replaceAll('\\', '/');
  final normBase = base.replaceAll('\\', '/');
  if (normFull.startsWith('$normBase/')) {
    return normFull.substring(normBase.length + 1);
  }
  return normFull;
}

/// Bỏ chú thích `//` và `/* ... */` (giữ nguyên số dòng).
String _stripCommentsOnly(String source) {
  final out = StringBuffer();
  String? quote;
  var blockDepth = 0;
  var lineComment = false;
  for (var i = 0; i < source.length; i++) {
    final c = source[i];
    final next = i + 1 < source.length ? source[i + 1] : '';
    if (lineComment) {
      if (c == '\n') {
        lineComment = false;
        out.write('\n');
      }
      continue;
    }
    if (blockDepth > 0) {
      if (c == '\n') out.write('\n');
      if (c == '/' && next == '*') {
        blockDepth++;
        i++;
      } else if (c == '*' && next == '/') {
        blockDepth--;
        i++;
      }
      continue;
    }
    if (quote != null) {
      out.write(c);
      if (c == r'\' && i + 1 < source.length) {
        out.write(source[i + 1]);
        i++;
        continue;
      }
      if (c == quote) {
        quote = null;
      }
      continue;
    }
    if (c == '/' && next == '/') {
      lineComment = true;
      i++;
      continue;
    }
    if (c == '/' && next == '*') {
      blockDepth = 1;
      i++;
      continue;
    }
    if (c == '"' || c == "'") {
      quote = c;
      out.write(c);
      continue;
    }
    out.write(c);
  }
  return out.toString();
}

/// Bỏ cả chú thích và nội dung trong dấu nháy, giữ nguyên xuống dòng `\n`.
String _stripCommentsAndStrings(String source) {
  final out = StringBuffer();
  String? quote;
  var triple = false;
  var blockDepth = 0;
  var lineComment = false;
  for (var i = 0; i < source.length; i++) {
    final c = source[i];
    final next = i + 1 < source.length ? source[i + 1] : '';
    if (lineComment) {
      if (c == '\n') {
        lineComment = false;
        out.write('\n');
      }
      continue;
    }
    if (blockDepth > 0) {
      if (c == '\n') out.write('\n');
      if (c == '/' && next == '*') {
        blockDepth++;
        i++;
      } else if (c == '*' && next == '/') {
        blockDepth--;
        i++;
      }
      continue;
    }
    if (quote != null) {
      if (c == '\n') out.write('\n');
      if (triple) {
        if (i + 2 < source.length &&
            c == quote &&
            source[i + 1] == quote &&
            source[i + 2] == quote) {
          quote = null;
          triple = false;
          i += 2;
        }
        continue;
      }
      if (c == r'\' && i + 1 < source.length) {
        if (source[i + 1] == '\n') out.write('\n');
        i++;
        continue;
      }
      if (c == quote) {
        quote = null;
      }
      continue;
    }
    if (c == '/' && next == '/') {
      lineComment = true;
      i++;
      continue;
    }
    if (c == '/' && next == '*') {
      blockDepth = 1;
      i++;
      continue;
    }
    if (c == '"' || c == "'") {
      quote = c;
      triple = i + 2 < source.length &&
          source[i + 1] == c &&
          source[i + 2] == c;
      if (triple) i += 2;
      continue;
    }
    out.write(c);
  }
  return out.toString();
}
