/// Bộ đồng bộ dữ liệu không gian (Gia đình hoặc Dòng họ): gửi thay đổi trên
/// máy, nhận thay đổi từ máy khác, trộn, và nhớ bản đã gửi (shadow) để biết
/// phần nào chưa gửi.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../media/media_refs.dart';
import '../state/app_state.dart';
import '../storage/local_database.dart';
import 'cloud_member_info.dart';
import 'remote_store.dart';
import 'sync_diff.dart';
import 'sync_merge.dart';
import 'sync_routes.dart';
import 'sync_space.dart';

export 'sync_merge.dart' show SyncConflict, SyncConflictKind;
export 'sync_space.dart'
    show
        ItemWriteCheck,
        ShadowItemWriteCheck,
        adminOnlyCollections,
        cloudLevelCanWrite,
        seniorWritableCollections;

enum SyncStatus { off, syncing, synced, offline, error }

/// Số thao tác tối đa trong một lần gửi (Firestore cho tối đa 500).
const maxOpsPerBatch = 400;

/// Gom các lần đổi liên tiếp trong khoảng này rồi mới gửi.
const _debounce = Duration(milliseconds: 800);

/// Route singleDoc được xét quyền theo từng khoá (xem `_writableOnly`).
const _fieldCheckedSingleDocs = {'spaceSettings'};

/// Tên bản ghi duy nhất của route singleDoc (giống sync_diff.dart).
const _singleDocId = 'value';

dynamic _deepCopy(dynamic v) => syncDeepCopy(v);

bool _deepEq(dynamic a, dynamic b) => syncDeepEq(a, b);

bool _validId(String id) =>
    id.isNotEmpty && !id.contains('/') && id != '.' && id != '..';

/// Bỏ các trường server tự thêm.
Map<String, dynamic> _strip(Map<String, dynamic> data) =>
    (_deepCopy(data) as Map<String, dynamic>)
      ..remove('_by')
      ..remove('_at');

/// Ngược với cách sync_diff bọc giá trị không phải Map thành {'value': v}.
dynamic _unwrap(Map<String, dynamic> data) =>
    data.length == 1 && data.containsKey('value') ? data['value'] : data;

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

/// Bản ghi server có thuộc phạm vi [scope] không (phòng thủ: server chỉ nên có
/// dữ liệu thuộc không gian này).
bool _remoteInScope(
  SyncScope scope,
  SyncRoute r,
  Map<String, dynamic> data,
) {
  switch (r.shape) {
    case RouteShape.list:
      return _inScope(scope, r, data);
    case RouteShape.mapOfDocs:
      return _mapValueInScope(scope, r, _unwrap(data));
    case RouteShape.singleDoc:
      return true;
  }
}

Map<String, dynamic> _docData(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{'value': v};

/// Giá trị singleDoc (với route [SyncRoute.spaceSubKey]: phần [scope.name]).
Object? _singleValue(SyncScope scope, SyncRoute r, Object? v) {
  if (!r.spaceSubKey) return v;
  return v is Map ? v[scope.name] : null;
}

/// Bản ghi mới với ô đếm: giữ phần chưa gửi trên máy.
/// newLocal = remote + (local - shadow).
Map<String, dynamic> _withCounters(
  SyncRoute r, {
  required Map<String, dynamic> base,
  required Map<String, dynamic> local,
  required Map<String, dynamic>? shadow,
  required Map<String, dynamic> remote,
}) {
  final out = <String, dynamic>{...base};
  for (final f in r.counterFields) {
    final rv = remote[f];
    final lv = local[f];
    final sv = shadow?[f] ?? rv;
    if (rv is num && lv is num && sv is num) {
      final n = rv + (lv - sv);
      out[f] = (rv is int && lv is int && sv is int) ? n.toInt() : n;
    }
  }
  return out;
}

/// `_at` lớn nhất trong các bản ghi (null nếu không có).
String? _maxAt(Iterable<Map<String, dynamic>> docs) {
  String? out;
  for (final d in docs) {
    final at = d['_at'];
    if (at is String && (out == null || at.compareTo(out) > 0)) out = at;
  }
  return out;
}

/// Dựng lại bản ghi trên server của route [r] từ shadow đã lưu (shadow luôn
/// theo server), theo dạng `fetchAll` trả về.
Map<String, Map<String, dynamic>> _remoteFromShadow(SyncRoute r, Object? sv) {
  final out = <String, Map<String, dynamic>>{};
  switch (r.shape) {
    case RouteShape.list:
      if (sv is! List) return out;
      for (final item in sv) {
        final id = _idOf(r, item);
        if (id != null) out[id] = _deepCopy(item) as Map<String, dynamic>;
      }
    case RouteShape.mapOfDocs:
      if (sv is! Map) return out;
      for (final e in sv.entries) {
        final k = e.key.toString();
        if (_validId(k)) out[k] = _docData(_deepCopy(e.value));
      }
    case RouteShape.singleDoc:
      if (sv == null) return out;
      if (r.spaceSubKey) {
        // Shadow là {scope: giá trị}; không có khoá thì bản ghi chưa có.
        if (sv is! Map || sv.isEmpty) return out;
        out[_singleDocId] = _docData(_deepCopy(sv.values.first));
      } else {
        out[_singleDocId] = _docData(_deepCopy(sv));
      }
  }
  return out;
}

/// Mốc tải phần đổi của một không gian, lưu kèm shadow trên máy.
class _SyncMarks {
  _SyncMarks({
    required this.routes,
    required this.sigs,
    required this.deletes,
    required this.fullAt,
    required this.pulledAt,
  });

  /// Tải hết định kỳ để chữa nếu shadow lệch server.
  static const fullEvery = Duration(days: 7);

  /// Sổ xoá được dọn sau 60 ngày; lâu hơn mức này chưa tải thì tải hết.
  static const maxGap = Duration(days: 30);

  /// route -> `_at` lớn nhất đã thấy (null: route trống lúc tải).
  final Map<String, String?> routes;

  /// route -> chữ ký bộ lọc lúc tải.
  final Map<String, String> sigs;

  /// `_at` lớn nhất đã thấy trong sổ xoá.
  String? deletes;

  /// Lần tải hết gần nhất (giờ máy).
  final DateTime fullAt;

  /// Lần tải gần nhất (giờ máy).
  final DateTime pulledAt;

  bool usableAt(DateTime now) =>
      now.difference(fullAt) < fullEvery &&
      now.difference(pulledAt) < maxGap &&
      !now.isBefore(pulledAt);

  Map<String, dynamic> toJson() => {
        'v': 1,
        'routes': Map<String, String?>.of(routes),
        'sigs': Map<String, String>.of(sigs),
        'deletes': deletes,
        'fullAt': fullAt.toUtc().toIso8601String(),
        'pulledAt': pulledAt.toUtc().toIso8601String(),
      };

  static _SyncMarks? fromJson(Map<String, dynamic>? j) {
    if (j == null || j['v'] != 1) return null;
    final routes = j['routes'];
    final sigs = j['sigs'];
    final fullAt = DateTime.tryParse('${j['fullAt']}');
    final pulledAt = DateTime.tryParse('${j['pulledAt']}');
    if (routes is! Map || sigs is! Map || fullAt == null || pulledAt == null) {
      return null;
    }
    final deletes = j['deletes'];
    return _SyncMarks(
      routes: {
        for (final e in routes.entries)
          e.key.toString(): e.value is String ? e.value as String : null,
      },
      sigs: {for (final e in sigs.entries) e.key.toString(): '${e.value}'},
      deletes: deletes is String ? deletes : null,
      fullAt: fullAt,
      pulledAt: pulledAt,
    );
  }
}

class _PendingQueuedBatch {
  const _PendingQueuedBatch({
    required this.routeKeys,
    required this.opKeys,
    required this.editAt,
    required this.baseline,
  });

  const _PendingQueuedBatch.empty()
      : routeKeys = const {},
        opKeys = const [],
        editAt = const {},
        baseline = const {};

  final Set<String> routeKeys;
  final List<String> opKeys;
  final Map<String, DateTime> editAt;
  final Map<String, Object?> baseline;
}

class SyncEngine {
  /// [space]: cấu hình không gian (mặc định là Gia đình).
  /// [canWrite]: collection nào máy này được gửi lên. Mặc định theo cấu hình
  /// của [space]. Thay đổi ở collection không được ghi chỉ nằm trên máy.
  /// [canWriteItem]: kiểm tra quyền ghi từng bản ghi (mục danh sách hoặc
  /// mapOfDocs). Bản ghi không có quyền chỉ nằm lại trên máy.
  SyncEngine({
    required FamilyHubState state,
    required RemoteStore remote,
    required LocalKeyValueStore local,
    required String deviceId,
    SyncSpaceConfig? space,
    bool Function(String collection)? canWrite,
    ItemWriteCheck? canWriteItem,
    Duration pullRetryInterval = const Duration(seconds: 30),
    Duration watchRetryBase = const Duration(seconds: 1),
    DateTime Function()? clock,
  })  : _state = state,
        _clock = clock ?? DateTime.now,
        _space = space ?? SyncSpaceConfig.family(state),
        _pullRetryInterval = pullRetryInterval,
        _watchRetryBase = watchRetryBase,
        _remote = remote,
        _local = local,
        _deviceId = deviceId,
        _canWrite = canWrite,
        _canWriteItem = canWriteItem;

  final SyncSpaceConfig _space;
  final DateTime Function() _clock;
  final bool Function(String collection)? _canWrite;
  final ItemWriteCheck? _canWriteItem;

  late final Map<String, SyncRoute> _routeByKey = {
    for (final r in _space.routes) r.jsonKey: r,
  };

  SyncRoute? _routeFor(String key) => _routeByKey[key];

  /// Tải về lỗi vì mất mạng thì thử lại sau mỗi khoảng này.
  final Duration _pullRetryInterval;

  /// watch lỗi thì nghe lại sau khoảng này, gấp đôi mỗi lần, tối đa 60 giây.
  final Duration _watchRetryBase;

  bool _writable(String collection) =>
      _canWrite?.call(collection) ?? _space.canWriteCollection(collection);

  bool get _blocksDirectSelfWrite =>
      _space.blocksDirectSelfWrite() ||
      (_canWrite != null && !_canWrite(_space.selfDocKey));

  QueryFilter? _filterFor(SyncRoute r) => _space.queryFilterFor?.call(r);

  bool _isSkippedRoute(SyncRoute r) =>
      (r.requiresFilter && _filterFor(r) == null) ||
      (_space.skipRoute?.call(r) ?? false);

  /// Bộ lọc đang dùng của từng route (theo jsonKey); '#skip' là bỏ qua.
  final Map<String, Object?> _routeFilterSig = {};

  Object? _filterSig(SyncRoute r) =>
      _isSkippedRoute(r) ? '#skip' : _filterFor(r);

  /// Vai trò hay nhiệm vụ đổi có thể đổi bộ lọc (ví dụ vào hoặc rời ban
  /// khuyến học): nghe lại route đó và tải lại để bỏ hoặc lấy thêm bản ghi.
  void _refreshRouteFilters() {
    if (_spaceId == null || _routeFilterSig.isEmpty) return;
    var changed = false;
    for (final r in _space.routes) {
      final sig = _filterSig(r);
      if (_routeFilterSig[r.jsonKey] == sig) continue;
      _routeFilterSig[r.jsonKey] = sig;
      changed = true;
      if (_isSkippedRoute(r)) {
        _watchRetry.remove(r)?.cancel();
        _watchBackoff.remove(r);
        unawaited(_watchSubs.remove(r)?.cancel());
      } else if (_delta != null) {
        // Lần tải lại ngay sau đây sẽ nghe lại route này với mốc mới.
        continue;
      } else {
        try {
          _listen(r);
        } catch (e) {
          _onWatchError(r, _gen, e);
        }
      }
    }
    if (changed && _pulled) {
      _pulled = false;
      unawaited(_push().catchError((Object _) {}));
    }
  }

  Map<String, dynamic> _workingJson() {
    final raw = _state.toJson();
    final projected = _space.project(raw);
    return <String, dynamic>{
      ...raw,
      for (final e in projected.entries)
        if (!raw.containsKey(e.key) ||
            clanVirtualRoutes.containsKey(e.key) ||
            familyVirtualRoutes.containsKey(e.key) ||
            e.key == 'familyMessages')
          e.key: e.value,
    };
  }

  final FamilyHubState _state;
  final RemoteStore _remote;
  final LocalKeyValueStore _local;
  final String _deviceId;

  /// Mã máy dùng khi ghi lên server.
  String get deviceId => _deviceId;

  final ValueNotifier<SyncStatus> _status = ValueNotifier(SyncStatus.off);
  ValueListenable<SyncStatus> get status => _status;

  final ValueNotifier<int> _pushCompletedSeq = ValueNotifier(0);
  ValueListenable<int> get pushCompletedSeq => _pushCompletedSeq;

  final ValueNotifier<Object?> _lastError = ValueNotifier(null);
  ValueListenable<Object?> get lastErrorListenable => _lastError;
  Object? get lastError => _lastError.value;
  bool get isPermissionDenied => _lastError.value is RemotePermissionException;

  DateTime? _lastSyncedAt;
  DateTime? get lastSyncedAt => _lastSyncedAt;

  String? _spaceId;
  String? get spaceId => _spaceId;

  /// Những gì bộ đồng bộ tin là server đang có (thuộc không gian đang chạy),
  /// cùng dạng với bản đã chiếu của không gian đó.
  Map<String, dynamic> _shadow = {};

  /// Giờ máy này sửa một bản ghi mà chưa gửi được, theo `đường dẫn|mã`.
  /// Dùng để biết bản server mới hay lần sửa trên máy, cái nào sau.
  final Map<String, DateTime> _editAt = {};

  /// Bản ghi trên máy ngay sau khi nhận bản server, theo `đường dẫn|mã`.
  /// App có thể chuẩn hoá dữ liệu khi đọc (ví dụ năm học "2026-2027" thành
  /// "2026–2027"), nên bản trên máy khác shadow dù người dùng chưa sửa gì.
  /// So với bản này mới biết máy có thật sự sửa hay không.
  final Map<String, Object?> _baseline = {};

  /// Lần dữ liệu trên máy đổi gần nhất.
  DateTime? _lastLocalChangeAt;

  /// Mục bị xoá ở máy khác lúc máy này đang sửa dở: giữ trên máy, chưa gửi,
  /// chờ người dùng chọn. Khoá là `route|mã`.
  final Set<String> _heldDeletes = {};

  /// Mục máy này đã xoá và gửi đi (`routeKey|id` -> giờ gửi). Mục quay lại
  /// từ máy khác thì hỏi người dùng (xem [SyncConflictKind.returnedAfterDelete]).
  /// Lưu trên máy cùng các câu hỏi chưa trả lời ([_questionsKey]).
  final Map<String, DateTime> _recentDeletes = {};
  static const _recentDeleteKeep = Duration(days: 30);
  static const _recentDeleteMax = 500;

  /// Dòng sổ xoá đã nhận mà chưa áp được (mất mạng hay lỗi khi hỏi server).
  /// Thử lại ở lần gửi sau; còn dòng chờ thì không dời mốc sổ xoá, kẻo dòng
  /// sau dời mốc qua mặt dòng này và máy giữ mãi mục đã bị xoá. Khoá là
  /// `collection|mã`.
  final Map<String, RemoteChange> _pendingDeleteLog = {};

  final ValueNotifier<List<SyncConflict>> _conflicts = ValueNotifier(const []);

  /// Các báo về mục bị sửa hay xoá ở máy khác, chờ người dùng xem.
  ValueListenable<List<SyncConflict>> get conflicts => _conflicts;

  /// Đã tải và trộn dữ liệu server lần đầu chưa.
  bool _pulled = false;

  /// Shadow đã lưu của không gian này được nạp lúc [startSpace]: đó là bản
  /// server máy đã biết, nên khi chưa tải được (mất mạng) vẫn so với nó để gửi
  /// đúng phần sửa trên máy. Máy mới (chưa có shadow) thì chờ tải đầu.
  bool _shadowFromDisk = false;

  /// Khoá là [SyncRoute], hoặc [_membersWatch] cho danh sách thành viên.
  final Map<Object, StreamSubscription<void>> _watchSubs = {};

  /// watch đã chết, đang chờ nghe lại.
  final Map<Object, Timer> _watchRetry = {};
  final Map<Object, Duration> _watchBackoff = {};

  /// Khoá watch của `{rootCollection}/{spaceId}/members` (chỉ đọc, không qua diff).
  static const _membersWatch = 'members';

  /// Khoá watch của sổ xoá (xem [syncDeletesCollection]).
  static const _deletesWatch = syncDeletesCollection;

  /// Mốc tải phần đổi đã lưu của không gian đang mở (null: chưa có, phải
  /// tải hết).
  _SyncMarks? _marks;

  DeltaRemoteStore? get _delta {
    final r = _remote;
    return r is DeltaRemoteStore ? r as DeltaRemoteStore : null;
  }

  String get _marksKey => 'sync_marks_$_spaceId';
  String get _questionsKey => 'sync_questions_$_spaceId';

  /// Chữ ký bộ lọc của route để biết mốc đã lưu còn dùng được không.
  String _sigString(SyncRoute r) {
    final f = _filterSig(r);
    if (f is QueryFilter) {
      return '${f.field}|${f.isEqualTo}|${f.arrayContains}';
    }
    return '${f ?? ''}';
  }

  /// Route [r] có mốc dùng được (đã tải với đúng bộ lọc này).
  bool _hasMark(SyncRoute r) {
    final m = _marks;
    return m != null &&
        m.routes.containsKey(r.jsonKey) &&
        m.sigs[r.jsonKey] == _sigString(r);
  }

  /// Người trong nhà trên server theo uid. null: chưa tải được lần nào.
  Map<String, CloudMemberInfo>? _members;
  final ValueNotifier<List<CloudMemberInfo>?> _membersNotifier =
      ValueNotifier(null);
  ValueListenable<List<CloudMemberInfo>?> get membersListenable =>
      _membersNotifier;
  List<CloudMemberInfo>? get cloudMembers => _membersNotifier.value;
  bool _membersFetching = false;
  bool _membersDirty = false;
  String? _syncedMemberName;
  String? _syncedMemberAvatar;
  bool _hasSyncedMemberAvatar = false;

  /// Hẹn tải lại khi lần tải trước lỗi vì mất mạng.
  Timer? _pullRetryTimer;
  bool _retryQueued = false;
  StreamSubscription<void>? _localSub;
  Timer? _debounceTimer;

  /// Chuỗi các lần gửi: mỗi lúc chỉ một lần gửi đang chạy.
  Future<void> _pushChain = Future.value();

  /// > 0: đang khởi động hoặc đang gửi; thay đổi từ server phải chờ.
  int _hold = 0;

  /// Tăng mỗi lần start/stop, để start đang chạy dở biết mình đã bị huỷ.
  int _gen = 0;
  final List<(SyncRoute, List<RemoteChange>)> _held = [];

  String get _base => '${_space.rootCollection}/$_spaceId';
  String get _shadowKey => 'sync_shadow_$_spaceId';
  String get _memberNameKey => 'sync_member_name_$_spaceId';

  static String? _personNameIn(
    Object? list,
    String personId, {
    String field = 'fullName',
  }) {
    if (list is! List) return null;
    for (final item in list) {
      if (item is Map && item['id']?.toString() == personId) {
        final n = item[field]?.toString().trim() ?? '';
        return n.isEmpty ? null : n;
      }
    }
    return null;
  }

  bool get _hasPendingLocalSelfName {
    if (!_blocksDirectSelfWrite) return false;
    final localName = _state.userProfile.fullName.trim();
    if (localName.isEmpty) return false;
    final baseline = _syncedMemberName;
    return baseline != null && localName != baseline;
  }

  bool get _canWriteSelfMemberAvatar => _space.scope == SyncScope.family
      ? _state.authAccount.cloudLevel != 'senior'
      : _state.authAccount.cloudClanLevel != 'viewer';

  String? _localSpaceAvatar() {
    final spaceId = _spaceId;
    if (spaceId == null || spaceId.isEmpty) return null;
    if (_space.scope == SyncScope.family) {
      if (_state.authAccount.cloudLevel == 'senior') return null;
      final pid = _space.selfPersonId();
      final person = pid.isNotEmpty ? _state.personForId(pid) : null;
      final raw =
          person != null ? person.avatarPath : _state.userProfile.avatarPath;
      if (raw == null || raw.trim().isEmpty) return null;
      final trimmed = raw.trim();
      if (isStorageRef(trimmed) &&
          extractStoragePath(trimmed)
              .startsWith('families/$spaceId/media/avatars/')) {
        return trimmed;
      }
      return null;
    }
    if (_state.authAccount.cloudClanLevel == 'viewer') return null;
    final clanPid = _space.selfPersonId();
    if (clanPid.isEmpty) return null;
    final raw = _state.genealogy.findMember(clanPid)?.portraitPath;
    if (raw == null || raw.trim().isEmpty) return null;
    final trimmed = raw.trim();
    if (isStorageRef(trimmed) &&
        extractStoragePath(trimmed)
            .startsWith('clans/$spaceId/media/genealogy/')) {
      return trimmed;
    }
    return null;
  }

  bool get _hasPendingLocalSelfAvatar {
    if (!_canWriteSelfMemberAvatar || !_hasSyncedMemberAvatar) return false;
    return _localSpaceAvatar() != _syncedMemberAvatar;
  }

  /// Tải hết, trộn, gửi phần còn thiếu, rồi nghe thay đổi cho nhà [familyId].
  Future<void> start({required String familyId}) => startSpace(familyId);

  /// Tải hết, trộn, gửi phần còn thiếu, rồi nghe thay đổi cho không gian [spaceId].
  ///
  /// Không chạy ở chế độ dùng thử: dữ liệu mẫu không bao giờ lên server.
  Future<void> startSpace(String spaceId) async {
    if (_state.isExploreMode) {
      throw StateError('Không đồng bộ ở chế độ dùng thử'); // l10n-ignore: developer message
    }
    if (_spaceId != null) await stop();
    final gen = ++_gen;
    _spaceId = spaceId;
    _lastError.value = null;
    _status.value = SyncStatus.syncing;
    _hold++;
    try {
      await _loadSavedShadow(gen);
      await _loadMarks(gen);
      await _loadQuestions(gen);
      _routeFilterSig.clear();
      for (final r in _space.routes) {
        _routeFilterSig[r.jsonKey] = _filterSig(r);
        if (_isSkippedRoute(r)) continue;
        // Tải được phần đổi: nghe sau khi tải xong (với mốc mới), vì lần
        // nghe đầu tiên tính lượt đọc cho mọi bản ghi khớp.
        if (_delta != null) continue;
        _listen(r);
      }
      if (_space.watchMembers) {
        _listen(_membersWatch);
      }
      await _pull();
    } catch (e) {
      if (gen == _gen) {
        _lastError.value = e;
        _status.value = SyncStatus.error;
      }
      rethrow;
    } finally {
      if (gen == _gen) _release();
    }
    // stop() (hoặc start khác) chen vào lúc đang tải: dừng ở đây.
    if (gen != _gen || _spaceId != spaceId) return;
    if (_pulled) _pruneQuestions();
    await _runProvinceMigrationIfNeeded(gen, spaceId);
    if (gen != _gen || _spaceId != spaceId) return;
    _localSub = _state.localChanges.listen((_) {
      _lastLocalChangeAt = DateTime.now();
      _schedulePush();
    });
    await _push();
  }

  Future<void> _runProvinceMigrationIfNeeded(int gen, String spaceId) async {
    if (!_pulled || _state.isExploreMode) return;
    final migKey = 'migration_provinces34_sync_${_space.scope.name}_$spaceId';
    var done = false;
    try {
      done = (await _local.readJson(migKey))?['done'] == true;
    } catch (_) {}
    if (gen != _gen || _spaceId != spaceId || done) return;
    final changed = _state.migrateLegacyProvinces(notify: false);
    if (changed) {
      _state.notifyAfterSilentMigration();
    }
    try {
      await _local.writeJson(migKey, {'done': true});
    } catch (_) {}
  }

  Future<void> stop({Duration? maxInFlightWait}) async {
    _gen++;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    await _localSub?.cancel();
    _localSub = null;
    _pullRetryTimer?.cancel();
    _pullRetryTimer = null;
    for (final t in _watchRetry.values) {
      t.cancel();
    }
    _watchRetry.clear();
    _watchBackoff.clear();
    final subs = [..._watchSubs.values];
    _watchSubs.clear();
    for (final s in subs) {
      await s.cancel();
    }
    if (maxInFlightWait != null) {
      await _pushChain.timeout(maxInFlightWait, onTimeout: () {});
      await _saveChain.timeout(maxInFlightWait, onTimeout: () {});
      _pushChain = Future.value();
      _saveChain = Future.value();
    } else {
      await _pushChain;
      await _saveChain;
    }
    _held.clear();
    _hold = 0;
    _spaceId = null;
    _editAt.clear();
    _baseline.clear();
    _lastLocalChangeAt = null;
    _heldDeletes.clear();
    _recentDeletes.clear();
    _pendingDeleteLog.clear();
    _conflicts.value = const [];
    // Lần gửi cuối có thể đã hẹn thêm một lần gửi.
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _pulled = false;
    _shadow = {};
    _shadowFromDisk = false;
    _marks = null;
    _members = null;
    _membersNotifier.value = null;
    _routeFilterSig.clear();
    _membersFetching = false;
    _membersDirty = false;
    _syncedMemberName = null;
    _syncedMemberAvatar = null;
    _hasSyncedMemberAvatar = false;
    _queued = 0;
    _pendingBatches.clear();
    _confirmedShadowBase = null;
    _hadLateError = false;
    _lastError.value = null;
    _status.value = SyncStatus.off;
  }

  /// Nghe thay đổi của route [r]. Lỗi thì nghe lại sau (xem
  /// [_onWatchError]). Nem nếu watch nem ngay (start báo lỗi).
  void _listen(Object r) {
    if (r is SyncRoute && _isSkippedRoute(r)) return;
    final gen = _gen;
    _watchRetry.remove(r)?.cancel();
    unawaited(_watchSubs.remove(r)?.cancel());
    final collection = r is SyncRoute ? r.collection : '$r';
    final filter = r is SyncRoute ? _filterFor(r) : null;
    final delta = _delta;
    final Stream<List<RemoteChange>> stream;
    if (delta != null && r is SyncRoute && _hasMark(r)) {
      stream = delta.watchChangedSince(
        '$_base/$collection',
        since: _marks!.routes[r.jsonKey],
        filter: filter,
      );
    } else if (delta != null && r == _deletesWatch && _marks != null) {
      stream = delta.watchChangedSince(
        '$_base/$collection',
        since: _marks!.deletes,
      );
    } else {
      stream = _remote.watch('$_base/$collection', filter: filter);
    }
    _watchSubs[r] = stream.listen(
      (changes) {
        final recovered = _watchBackoff.remove(r) != null;
        if (recovered) _onWatchRecovered();
        if (r is SyncRoute) {
          _onRemote(r, changes);
        } else if (r == _deletesWatch) {
          _onDeleteLog(changes);
        } else {
          _onMembers(changes);
        }
      },
      onError: (Object e) => _onWatchError(r, gen, e),
      cancelOnError: true,
    );
  }

  /// watch lỗi: bỏ lượt nghe đó, chờ (1 s, 2 s, 4 s, ... tối đa 60 s) rồi
  /// nghe lại, chừng nào bộ đồng bộ còn chạy.
  void _onWatchError(Object r, int gen, [Object? error]) {
    if (gen != _gen || _spaceId == null) return;
    _lastError.value = error;
    _status.value = SyncStatus.error;
    _watchSubs.remove(r); // cancelOnError: đã tự huỷ
    if (r == _membersWatch) {
      _members = null;
      _membersNotifier.value = null;
    }
    final delay = _watchBackoff[r] ?? _watchRetryBase;
    final next = delay * 2;
    const cap = Duration(seconds: 60);
    _watchBackoff[r] = next > cap ? cap : next;
    _watchRetry[r]?.cancel();
    _watchRetry[r] = Timer(delay, () {
      _watchRetry.remove(r);
      if (gen != _gen || _spaceId == null) return;
      try {
        _listen(r);
        if (r == _membersWatch && _pulled) {
          unawaited(_fetchMembers(gen));
        }
      } catch (e) {
        _onWatchError(r, gen, e);
      }
    });
  }

  /// Một watch đã lỗi nay nhận lại được. Khi mọi watch đều đã nghe lại mà
  /// trạng thái còn báo lỗi: gửi lại một lượt để trạng thái theo đúng thực
  /// tế (không còn gì thì thành "đã đồng bộ"; gửi lỗi thì vẫn báo lỗi).
  void _onWatchRecovered() {
    if (_spaceId == null || _status.value != SyncStatus.error) return;
    if (_watchRetry.isNotEmpty || _watchBackoff.isNotEmpty) return;
    _lastError.value = null;
    _status.value = SyncStatus.syncing;
    unawaited(_push().catchError((Object _) {}));
  }

  /// Sau một lần tải về thành công: nghe lại ngay các watch đã chết.
  void _reattachDeadWatches() {
    if (_watchRetry.isEmpty) return;
    if (_status.value == SyncStatus.error) {
      _lastError.value = null;
      _status.value = SyncStatus.syncing;
    }
    for (final r in [..._watchRetry.keys]) {
      try {
        _listen(r);
      } catch (err) {
        _onWatchError(r, _gen, err);
      }
    }
  }

  /// Nạp shadow đã lưu của không gian đang mở (xem [_shadowFromDisk]). Lỗi
  /// đọc thì coi như chưa có.
  Future<void> _loadSavedShadow(int gen) async {
    Map<String, dynamic>? saved;
    Map<String, dynamic>? savedMember;
    try {
      saved = await _local.readJson(_shadowKey);
    } catch (_) {}
    try {
      savedMember = await _local.readJson(_memberNameKey);
    } catch (_) {}
    if (gen != _gen) return;
    if (saved != null) {
      if (vaultPrivateKeys.any(saved.containsKey) ||
          (_space.scope == SyncScope.family &&
              saved['familyMessages'] is List)) {
        saved = Map<String, dynamic>.from(saved);
        for (final k in vaultPrivateKeys) {
          saved.remove(k);
        }
        if (_space.scope == SyncScope.family &&
            saved['familyMessages'] is List) {
          saved['familyMessages'] = [
            for (final item in saved['familyMessages'] as List)
              if (item is! Map || item['channel'] != 'direct') item,
          ];
        }
      }
      _shadow = saved;
      _shadowFromDisk = true;
    }
    final name = savedMember?['name'];
    if (name is String && name.trim().isNotEmpty) {
      _syncedMemberName = name.trim();
    }
    if (savedMember != null && savedMember.containsKey('avatarPath')) {
      final rawAv = savedMember['avatarPath'];
      _syncedMemberAvatar =
          rawAv is String && rawAv.trim().isNotEmpty ? rawAv.trim() : null;
      _hasSyncedMemberAvatar = true;
    }
  }

  /// Tải lại (rồi gửi phần chưa gửi) sau khi lần tải trước không tới được
  /// server. Mỗi lúc chỉ một lần.
  void _retryPull() {
    if (_spaceId == null || _pulled || _retryQueued) return;
    _retryQueued = true;
    _push().catchError((Object _) {}).whenComplete(() => _retryQueued = false);
  }

  void _schedulePullRetry() {
    _pullRetryTimer ??= Timer.periodic(_pullRetryInterval, (t) {
      if (_spaceId == null || _pulled) {
        t.cancel();
        if (identical(_pullRetryTimer, t)) _pullRetryTimer = null;
        return;
      }
      _retryPull();
    });
  }

  /// Xoá shadow đã lưu của không gian [spaceId] (khi rời hoặc đăng xuất).
  /// Gọi sau [stop].
  Future<void> forgetShadow(String spaceId) async {
    await _local.deleteKey('sync_shadow_$spaceId');
    await _local.deleteKey('sync_member_name_$spaceId');
    await _local.deleteKey('sync_marks_$spaceId');
    await _local.deleteKey('sync_questions_$spaceId');
    await _local.deleteKey('$_localCopyPrefix$spaceId');
    final ids = await _localCopyIds();
    if (ids.remove(spaceId)) await _writeLocalCopyIds(ids);
  }

  // ---- Bản sao dữ liệu của không gian đang không mở ----
  //
  // Đổi sang nhà khác thì dữ liệu nhà đang mở được cất vào đây, cùng shadow
  // và mốc tải phần đổi của nhà đó (không xoá). Quay lại thì trả dữ liệu về,
  // nạp shadow như thường và chỉ tải phần đổi. [forgetShadow] xoá luôn bản
  // sao, nên bản sao không bao giờ còn khi shadow đã mất.

  static const _localCopyPrefix = 'sync_local_copy_';
  static const _localCopyIdsKey = 'sync_local_copy_ids';

  Future<List<String>> _localCopyIds() async {
    try {
      final raw = (await _local.readJson(_localCopyIdsKey))?['ids'];
      if (raw is List) return [for (final x in raw) if (x is String) x];
    } catch (_) {}
    return <String>[];
  }

  Future<void> _writeLocalCopyIds(List<String> ids) async {
    if (ids.isEmpty) {
      await _local.deleteKey(_localCopyIdsKey);
    } else {
      await _local.writeJson(_localCopyIdsKey, {'ids': ids});
    }
  }

  /// Cất [data] của không gian [spaceId] (đang không mở) để lần sau mở lại.
  Future<void> saveLocalCopy(String spaceId, Map<String, dynamic> data) async {
    await _local.writeJson('$_localCopyPrefix$spaceId', data);
    final ids = await _localCopyIds();
    if (!ids.contains(spaceId)) {
      ids.add(spaceId);
      await _writeLocalCopyIds(ids);
    }
  }

  /// Bản sao đã cất của [spaceId], chỉ khi shadow của nó vẫn còn trên máy.
  Future<Map<String, dynamic>?> readLocalCopy(String spaceId) async {
    try {
      final shadow = await _local.readJson('sync_shadow_$spaceId');
      if (shadow == null) return null;
      return await _local.readJson('$_localCopyPrefix$spaceId');
    } catch (_) {
      return null;
    }
  }

  /// Xoá mọi bản sao đã cất cùng shadow của chúng (đăng xuất, dọn máy).
  /// Xoá bản cất của mọi không gian không có trong [keep] (đã rời hoặc bị
  /// mời ra), cùng shadow của chúng.
  Future<void> forgetLocalCopiesExcept(Set<String> keep) async {
    for (final id in await _localCopyIds()) {
      if (!keep.contains(id)) await forgetShadow(id);
    }
  }

  Future<void> forgetAllLocalCopies() async {
    for (final id in await _localCopyIds()) {
      await forgetShadow(id);
    }
    await _local.deleteKey(_localCopyIdsKey);
  }

  /// Nạp mốc tải phần đổi. Chỉ dùng khi có shadow đã lưu (mốc đi kèm shadow).
  Future<void> _loadMarks(int gen) async {
    _SyncMarks? marks;
    if (_delta != null && _shadowFromDisk) {
      try {
        marks = _SyncMarks.fromJson(await _local.readJson(_marksKey));
      } catch (_) {}
    }
    if (gen != _gen) return;
    _marks = marks;
  }

  /// Sổ xoá báo bản ghi đã bị xoá: áp như thay đổi xoá của route đó.
  void _onDeleteLog(List<RemoteChange> changes) {
    unawaited(_applyDeleteLog(changes, _gen));
  }

  bool _shadowHasDoc(SyncRoute r, String docId) {
    final sv = _shadow[r.jsonKey];
    switch (r.shape) {
      case RouteShape.list:
        return sv is List && sv.any((item) => _idOf(r, item) == docId);
      case RouteShape.mapOfDocs:
        return sv is Map && sv.containsKey(docId);
      case RouteShape.singleDoc:
        return docId == _singleDocId && sv != null;
    }
  }

  /// Áp các dòng sổ xoá. Bản ghi có thể đã được tạo lại cùng mã sau lần xoá
  /// (lượt nghe của route tới trước sổ xoá): hỏi server trước, bản đang có
  /// mới hơn dòng sổ thì bỏ qua dòng đó.
  Future<void> _applyDeleteLog(List<RemoteChange> incoming, int gen) async {
    // Dòng chờ từ lần trước đi cùng lượt này (dòng mới cùng mã thay dòng cũ).
    final byKey = <String, RemoteChange>{..._pendingDeleteLog};
    for (final c in incoming) {
      final data = c.data;
      if (data == null) continue;
      byKey['${data['coll']}|${data['docId']}'] = c;
    }
    final changes = byKey.values.toList();
    final entries = <(SyncRoute, String, String?, bool)>[];
    for (final c in changes) {
      final data = c.data;
      if (data == null) continue;
      final coll = data['coll'];
      final docId = data['docId'];
      if (coll is! String || docId is! String) continue;
      final r = _routeByCollection[coll];
      if (r == null || _isSkippedRoute(r)) continue;
      final at = data['_at'];
      entries.add((r, docId, at is String ? at : null, c.fromThisDevice));
    }
    final byRoute = <SyncRoute, List<RemoteChange>>{};
    var allResolved = true;
    final unresolved = <String>{};
    for (final (r, docId, at, mine) in entries) {
      // Đã giữ lại chờ người dùng chọn: dòng xoá này đã được xử lý.
      if (_heldDeletes.contains('${r.jsonKey}|$docId')) continue;
      final isFiltered = r.requiresFilter || _filterFor(r) != null;
      if (isFiltered && _pulled && !_shadowHasDoc(r, docId)) {
        continue;
      }
      final path = '$_base/${r.collection}';
      final remote = _remote;
      Map<String, dynamic>? doc;
      try {
        doc = remote is ServerReadableRemoteStore
            ? await (remote as ServerReadableRemoteStore)
                .getDocServerOnly(path, docId)
            : await remote.getDoc(path, docId);
      } on RemotePermissionException {
        if (gen != _gen || _spaceId == null) return;
        if (isFiltered) {
          byRoute.putIfAbsent(r, () => []).add(RemoteChange(
                path: path,
                id: docId,
                data: null,
                fromThisDevice: mine,
              ));
        } else {
          allResolved = false;
        }
        continue;
      } on RemoteOfflineException {
        if (gen != _gen || _spaceId == null) return;
        allResolved = false;
        // Dòng này và mọi dòng sau nó chờ lần thử lại.
        var after = false;
        for (final (r2, id2, _, _) in entries) {
          if (r2 == r && id2 == docId) after = true;
          if (after) unresolved.add('${r2.collection}|$id2');
        }
        break;
      } catch (_) {
        if (gen != _gen || _spaceId == null) return;
        allResolved = false;
        unresolved.add('${r.collection}|$docId');
        continue;
      }
      if (gen != _gen || _spaceId == null) return;
      final docAt = doc?['_at'];
      if (doc != null &&
          (at == null || (docAt is String && docAt.compareTo(at) > 0))) {
        continue; // đã tạo lại sau lần xoá
      }
      byRoute.putIfAbsent(r, () => []).add(RemoteChange(
            path: path,
            id: docId,
            data: null,
            fromThisDevice: mine,
          ));
    }
    if (gen != _gen || _spaceId == null) return;
    _pendingDeleteLog
      ..clear()
      ..addAll({
        for (final k in unresolved)
          if (byKey[k] case final c?) k: c,
      });
    // Chỉ dời mốc sổ xoá khi các lệnh xoá được áp ngay (không phải chờ hay
    // bị bỏ để tải lại).
    final appliesNow = _hold == 0 && _pulled;
    if (byRoute.isNotEmpty) {
      byRoute.forEach(_onRemote);
    }
    final m = _marks;
    final at = _maxAt([
      for (final c in changes)
        if (c.data != null) c.data!,
    ]);
    if (allResolved &&
        appliesNow &&
        m != null &&
        at != null &&
        (m.deletes == null || at.compareTo(m.deletes!) > 0)) {
      m.deletes = at;
      _saveAll();
    }
  }

  late final Map<String, SyncRoute> _routeByCollection = {
    for (final r in _space.routes) r.collection: r,
  };

  /// Ghi sổ xoá cho các lệnh xoá vừa gửi. Không được thì thôi: máy khác sẽ
  /// thấy khi tải hết lần tới (tối đa [_SyncMarks.fullEvery]).
  Future<void> _logDeletes(List<RemoteOp> sent) async {
    if (_delta == null || _spaceId == null) return;
    final prefix = '$_base/';
    final ops = <RemoteOp>[
      for (final op in sent)
        if (op is DeleteOp && op.path.startsWith(prefix))
          UpsertOp(
            '$_base/$syncDeletesCollection',
            syncDeleteLogId(op.path.substring(prefix.length), op.id),
            {'coll': op.path.substring(prefix.length), 'docId': op.id},
          ),
    ];
    if (ops.isEmpty) return;
    try {
      for (var i = 0; i < ops.length; i += maxOpsPerBatch) {
        final end =
            i + maxOpsPerBatch < ops.length ? i + maxOpsPerBatch : ops.length;
        await _remote.apply(ops.sublist(i, end), deviceId: _deviceId);
      }
    } catch (_) {}
  }

  /// Số lô đã coi là gửi (quá hạn chờ, đang nằm trong hàng đợi trên máy)
  /// mà server chưa xác nhận.
  int _queued = 0;
  final List<_PendingQueuedBatch> _pendingBatches = [];
  Map<String, dynamic>? _confirmedShadowBase;
  bool _hadLateError = false;

  /// Một lô quá hạn chờ: đã xếp hàng trên máy, sẽ tự gửi khi có mạng. Trạng
  /// thái báo đang chờ mạng thay vì "đã đồng bộ".
  void reportQueued() {
    if (_spaceId == null) return;
    _queued++;
    _lastError.value = null;
    _status.value = SyncStatus.offline;
  }

  /// Một lô đã xếp hàng nay server đã nhận.
  void reportLateDone() {
    if (_spaceId == null || _queued == 0) return;
    _queued--;
    if (_pendingBatches.isNotEmpty) {
      final done = _pendingBatches.removeAt(0);
      final stillPendingOpKeys = <String>{
        for (final b in _pendingBatches) ...b.opKeys,
      };
      for (final k in done.opKeys) {
        if (!stillPendingOpKeys.contains(k)) {
          _editAt.remove(k);
          _baseline.remove(k);
        }
      }
    }
    if (_queued == 0) {
      if (_hadLateError) {
        _marks = null;
        _hadLateError = false;
      }
      _pendingBatches.clear();
      _confirmedShadowBase = null;
      _saveAll();
      if (_pulled) {
        if (_status.value == SyncStatus.offline) {
          _lastSyncedAt = DateTime.now();
          _lastError.value = null;
          _status.value = SyncStatus.synced;
        }
        _pushCompletedSeq.value++;
      } else if (_status.value == SyncStatus.offline) {
        _retryPull();
      }
    }
  }

  /// Server từ chối một lô đã coi là gửi (ví dụ lỗi đến muộn sau khi quá
  /// hạn chờ). Không thử lại; lần đổi sau trên máy sẽ gửi lại.
  void reportLateError(Object error) {
    if (_spaceId == null) return;
    if (_queued > 0) _queued--;
    _hadLateError = true;
    final base = _confirmedShadowBase;
    if (base != null) {
      final keysToRestore = _pendingBatches.isNotEmpty
          ? <String>{
              for (final b in _pendingBatches) ...b.routeKeys,
            }
          : <String>{...base.keys, ..._shadow.keys};
      for (final k in keysToRestore) {
        if (base.containsKey(k)) {
          _shadow[k] = _deepCopy(base[k]);
        } else {
          _shadow.remove(k);
        }
      }
      for (final b in _pendingBatches) {
        for (final e in b.editAt.entries) {
          _editAt.putIfAbsent(e.key, () => e.value);
        }
        for (final e in b.baseline.entries) {
          _baseline.putIfAbsent(e.key, () => _deepCopy(e.value));
        }
      }
    }
    if (_pendingBatches.isNotEmpty) {
      _pendingBatches.removeAt(0);
    }
    _marks = null;
    if (_queued == 0) {
      _pendingBatches.clear();
      _confirmedShadowBase = null;
      _hadLateError = false;
    }
    _saveAll();
    _lastError.value = error;
    _status.value = SyncStatus.error;
  }

  /// Đã gửi xong hoặc không còn gì để gửi: "đã đồng bộ", trừ khi còn lô
  /// đang chờ mạng.
  void _markSent({bool pushed = false}) {
    _lastError.value = null;
    if (_queued > 0) {
      _status.value = SyncStatus.offline;
      return;
    }
    _lastSyncedAt = DateTime.now();
    _status.value = SyncStatus.synced;
    if (pushed) {
      _pushCompletedSeq.value++;
    }
  }

  /// Gửi ngay (bỏ thời gian chờ gom).
  Future<void> flush() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    return _push();
  }

  void _schedulePush() {
    if (_spaceId == null) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(_debounce, () {
      _debounceTimer = null;
      unawaited(_push());
    });
  }

  Future<void> _push() {
    final next = _pushChain.then((_) => _pushNow());
    _pushChain = next.catchError((Object _) {});
    return next;
  }

  Future<void> _pushNow() async {
    final pushGen = _gen;
    final pushSpaceId = _spaceId;
    if (pushSpaceId == null) return;
    // Dữ liệu mẫu (dùng thử) không bao giờ gửi lên.
    if (_state.isExploreMode) return;
    if (!_pulled) {
      _hold++;
      try {
        await _pull();
      } finally {
        if (pushGen == _gen) _release();
      }
      if (_spaceId != pushSpaceId || pushGen != _gen) return;
      if (_pulled) {
        await _runProvinceMigrationIfNeeded(pushGen, pushSpaceId);
        if (pushGen != _gen || _spaceId != pushSpaceId) return;
      }
      if (!_pulled &&
          (!_shadowFromDisk || _status.value != SyncStatus.offline)) {
        return;
      }
    }
    if (_pulled && _pendingDeleteLog.isNotEmpty) {
      await _applyDeleteLog(const [], pushGen);
      if (pushGen != _gen || _spaceId != pushSpaceId) return;
    }
    final after = _writableOnly(_space.project(_state.toJson()));
    _dropHeldDeletes(after);
    if (!_pulled) {
      // Chưa tải được: chỉ gửi các route có trong shadow đã lưu (máy đã
      // biết bản server); route chưa biết chờ lần tải đầu.
      after.removeWhere((k, _) => !_shadow.containsKey(k));
    }
    final before = _deepCopy(_shadow) as Map<String, dynamic>;
    final ops = diffForScope(
      before: _shadow,
      after: after,
      scope: _space.scope,
      basePath: _base,
      routes: _space.routes,
    );
    final stamp = _lastLocalChangeAt ?? DateTime.now();
    for (final op in ops) {
      _editAt['${op.path}|${op.id}'] = stamp;
    }
    final uid = _pulled ? _state.authAccount.cloudUid : null;
    final myServer = uid == null ? null : _members?[uid];
    final localName = _state.userProfile.fullName.trim();
    final needsMemberNamePush = _pulled &&
        _spaceId != null &&
        uid != null &&
        myServer != null &&
        localName.isNotEmpty &&
        localName != myServer.name;
    final canWriteAvatar = _canWriteSelfMemberAvatar;
    final localAvatar = canWriteAvatar ? _localSpaceAvatar() : null;
    final needsMemberAvatarPush = _pulled &&
        _spaceId != null &&
        uid != null &&
        myServer != null &&
        canWriteAvatar &&
        (localAvatar != null
            ? localAvatar != myServer.avatarPath
            : (myServer.hasAvatarPath && myServer.avatarPath != null));
    if (ops.isEmpty && !needsMemberNamePush && !needsMemberAvatarPush) {
      // Chưa tải được từ server: vẫn là chờ mạng, chưa "đã đồng bộ".
      if (!_pulled) return;
      if (_watchRetry.isEmpty && _watchBackoff.isEmpty) {
        _lastError.value = null;
        if (_status.value == SyncStatus.syncing ||
            _status.value == SyncStatus.offline ||
            _status.value == SyncStatus.error) {
          _status.value = _queued > 0 ? SyncStatus.offline : SyncStatus.synced;
        }
      } else if (_status.value == SyncStatus.syncing ||
          _status.value == SyncStatus.offline) {
        _status.value = _queued > 0 ? SyncStatus.offline : SyncStatus.synced;
      }
      return;
    }
    _hold++;
    var sentSome = false;
    var pushedAny = false;
    try {
      // Gửi từng lô (Firestore nhận tối đa 500 thao tác một lô). Lô nào xong
      // thì shadow của các route đã gửi hết đi theo ngay, nên khi một lô sau
      // lỗi, lần gửi lại không gửi lặp các route đó (IncrementOp không bị
      // cộng hai lần). Một route quá lớn bị chia nhiều lô thì chỉ đi theo
      // khi lô cuối của nó xong: nếu lỗi giữa chừng, các lô đầu của route đó
      // được gửi lại (ghi đè y hệt; chỉ ô đếm của route đó có thể bị cộng
      // lặp, mà route có ô đếm thì không bao giờ lớn tới vậy).
      for (final (chunk, doneKeys) in _chunks(ops)) {
        final queuedBefore = _queued;
        final preChunkShadow =
            _queued == 0 ? _deepCopy(_shadow) as Map<String, dynamic> : null;
        final chunkOpKeys = <String>[
          for (final op in chunk) '${op.path}|${op.id}',
        ];
        final chunkEditAt = <String, DateTime>{
          for (final k in chunkOpKeys)
            if (_editAt[k] case final dt?) k: dt,
        };
        final chunkBaseline = <String, Object?>{
          for (final k in chunkOpKeys)
            if (_baseline.containsKey(k)) k: _deepCopy(_baseline[k]),
        };
        await _remote.apply(chunk, deviceId: _deviceId);
        if (pushGen != _gen || _spaceId != pushSpaceId) return;
        _noteSentOps(chunk);
        final chunkQueued = _queued > queuedBefore;
        if (chunkQueued) {
          _confirmedShadowBase ??=
              preChunkShadow ?? (_deepCopy(_shadow) as Map<String, dynamic>);
          final touchedKeys = <String>{...doneKeys};
          final prefix = '$_base/';
          for (final op in chunk) {
            if (op.path.startsWith(prefix)) {
              final coll = op.path.substring(prefix.length);
              if (_routeByCollection[coll] case final r?) {
                touchedKeys.add(r.jsonKey);
              }
            }
          }
          _pendingBatches.add(_PendingQueuedBatch(
            routeKeys: touchedKeys,
            opKeys: chunkOpKeys,
            editAt: chunkEditAt,
            baseline: chunkBaseline,
          ));
        } else {
          for (final k in chunkOpKeys) {
            _editAt.remove(k);
            _baseline.remove(k);
          }
        }
        sentSome = true;
        pushedAny = true;
        final queuedBeforeLog = _queued;
        await _logDeletes(chunk);
        if (pushGen != _gen || _spaceId != pushSpaceId) return;
        if (_queued > queuedBeforeLog) {
          for (var q = queuedBeforeLog; q < _queued; q++) {
            _pendingBatches.add(const _PendingQueuedBatch.empty());
          }
        }
        for (final key in doneKeys) {
          if (after.containsKey(key)) {
            _shadow[key] = _sentShadow(key, _shadow[key], after[key]);
            if (!chunkQueued &&
                _confirmedShadowBase != null &&
                !_pendingBatches.any((b) => b.routeKeys.contains(key))) {
              _confirmedShadowBase![key] = _deepCopy(_shadow[key]);
            }
          }
        }
      }
      // Còn một khe rất nhỏ: app bị tắt sau khi server đã nhận mà trước khi
      // shadow kịp lưu thì lần mở sau gửi lại cùng thao tác; IncrementOp khi
      // đó bị cộng hai lần. Chấp nhận ở giai đoạn này.
      if (ops.isNotEmpty) {
        final queuedKeys = <String>{
          for (final b in _pendingBatches) ...b.routeKeys,
        };
        for (final e in after.entries) {
          _shadow[e.key] = _sentShadow(e.key, before[e.key], e.value);
          if (_confirmedShadowBase != null && !queuedKeys.contains(e.key)) {
            _confirmedShadowBase![e.key] = _deepCopy(_shadow[e.key]);
          }
        }
      }
      if (needsMemberNamePush || needsMemberAvatarPush) {
        final memberPatch = <String, dynamic>{
          if (needsMemberNamePush) 'name': localName,
          if (needsMemberAvatarPush) 'avatarPath': localAvatar,
        };
        final queuedBeforeMember = _queued;
        await _remote.apply([
          UpsertOp(
            '$_base/$_membersWatch',
            uid,
            memberPatch,
            merge: true,
          ),
        ], deviceId: _deviceId);
        if (pushGen != _gen || _spaceId != pushSpaceId) return;
        if (_queued > queuedBeforeMember) {
          for (var q = queuedBeforeMember; q < _queued; q++) {
            _pendingBatches.add(const _PendingQueuedBatch.empty());
          }
        }
        pushedAny = true;
        if (needsMemberNamePush) _syncedMemberName = localName;
        if (needsMemberAvatarPush) {
          _syncedMemberAvatar = localAvatar;
          _hasSyncedMemberAvatar = true;
        }
        final membersMap = _members;
        if (membersMap != null) {
          membersMap[uid] = CloudMemberInfo(
            uid: myServer.uid,
            personId: myServer.personId,
            name: needsMemberNamePush ? localName : myServer.name,
            level: myServer.level,
            duties: myServer.duties,
            branchKey: myServer.branchKey,
            avatarPath:
                needsMemberAvatarPush ? localAvatar : myServer.avatarPath,
            hasAvatarPath:
                needsMemberAvatarPush ? true : myServer.hasAvatarPath,
          );
        }
        _applyMembers();
      }
      sentSome = false;
      await _persistThenSaveShadow();
      if (pushGen != _gen || _spaceId != pushSpaceId) return;
      if (_pulled) {
        _markSent(pushed: pushedAny);
      } else {
        // Đã gửi (hoặc xếp hàng) mà chưa tải được: vẫn báo chờ mạng.
        _lastError.value = null;
        _status.value = SyncStatus.offline;
      }
    } on RemoteOfflineException {
      if (pushGen != _gen || _spaceId != pushSpaceId) return;
      _lastError.value = null;
      _status.value = SyncStatus.offline;
    } on RemotePermissionException catch (e) {
      // Gửi lại cũng bị từ chối: không thử lại, chờ lần đổi sau trên máy.
      //
      // Biết trước: Firestore trả bản ghi bị từ chối về bản trên server, và
      // bộ đồng bộ nhận đó như thay đổi từ máy khác, nên sửa đổi trên máy
      // của bản ghi đó bị ghi đè (mất). Thường xảy ra khi quyền vừa bị hạ
      // mà máy chưa biết: app chưa theo dõi bản ghi thành viên của mình để
      // cập nhật quyền (bộ lọc [_writable] dùng mức đã lưu trên máy).
      if (pushGen != _gen || _spaceId != pushSpaceId) return;
      _lastError.value = e;
      _status.value = SyncStatus.error;
    } catch (e) {
      if (pushGen != _gen || _spaceId != pushSpaceId) return;
      _lastError.value = e;
      _status.value = SyncStatus.error;
    } finally {
      if (sentSome && pushGen == _gen && _spaceId == pushSpaceId) {
        await _persistThenSaveShadow();
      }
      if (pushGen == _gen) _release();
    }
  }

  /// Shadow của khoá [key] sau khi gửi xong [sent]. Route chỉ thêm và sửa
  /// ([SyncRoute.upsertOnly]) không gửi lệnh xoá, nên bản ghi đã có trong
  /// [old] mà không còn trong [sent] vẫn nằm trên server: giữ lại trong
  /// shadow, để lần tải sau thấy "có trên server, đã bỏ trên máy" và không
  /// thêm lại.
  Object? _sentShadow(String key, Object? old, Object? sent) {
    final r = _routeFor(key);
    if (r == null || !r.upsertOnly) return _deepCopy(sent);
    switch (r.shape) {
      case RouteShape.list:
        if (sent is! List) return _deepCopy(sent);
        final ids = {for (final x in sent) _idOf(r, x)};
        return [
          ..._deepCopy(sent) as List,
          if (old is List)
            for (final x in old)
              if (_idOf(r, x) != null && !ids.contains(_idOf(r, x)))
                _deepCopy(x),
        ];
      case RouteShape.mapOfDocs:
        if (sent is! Map) return _deepCopy(sent);
        return <String, dynamic>{
          if (old is Map)
            for (final e in old.entries)
              if (!sent.containsKey(e.key))
                e.key.toString(): _deepCopy(e.value),
          ...(_deepCopy(sent) as Map<String, dynamic>),
        };
      case RouteShape.singleDoc:
        return _deepCopy(sent);
    }
  }

  /// Chia [ops] thành các lô tối đa [maxOpsPerBatch] thao tác, không tách
  /// một route ra nhiều lô trừ khi riêng route đó đã quá lớn. Mỗi lô kèm
  /// các khoá JSON (route) có thao tác cuối cùng nằm trong lô đó.
  List<(List<RemoteOp>, List<String>)> _chunks(List<RemoteOp> ops) {
    final groups = <(String, List<RemoteOp>)>[];
    for (final op in ops) {
      final key = op.path.split('/').last;
      if (groups.isEmpty || groups.last.$1 != key) groups.add((key, []));
      groups.last.$2.add(op);
    }
    final out = <(List<RemoteOp>, List<String>)>[];
    var cur = <RemoteOp>[];
    var done = <String>[];
    void close() {
      if (cur.isEmpty) return;
      out.add((cur, done));
      cur = [];
      done = [];
    }

    for (final (key, group) in groups) {
      if (cur.length + group.length > maxOpsPerBatch) close();
      var rest = group;
      while (rest.length > maxOpsPerBatch) {
        out.add((rest.sublist(0, maxOpsPerBatch), const []));
        rest = rest.sublist(maxOpsPerBatch);
      }
      cur.addAll(rest);
      done.add(key);
    }
    close();
    return out;
  }

  /// Bỏ phần máy này không được ghi: khoá hay bản ghi đó giữ đúng như shadow
  /// (bản server), nên không sinh thao tác và thay đổi chỉ nằm trên máy.
  Map<String, dynamic> _writableOnly(Map<String, dynamic> after) {
    final check = _canWriteItem ??
        _space.canWriteItemWithShadow?.call(_shadow) ??
        _space.canWriteItem;
    for (final r in _space.routes) {
      if (_isSkippedRoute(r) || !_writable(r.collection)) {
        if (_shadow.containsKey(r.jsonKey)) {
          after[r.jsonKey] = _deepCopy(_shadow[r.jsonKey]);
        } else {
          after.remove(r.jsonKey);
        }
        continue;
      }
      if (check == null) continue;
      switch (r.shape) {
        case RouteShape.list:
          final afterList = after[r.jsonKey];
          if (afterList is! List) continue;
          final shadowList = _shadow[r.jsonKey];
          final shadowById = <String, Map<String, dynamic>>{
            if (shadowList is List)
              for (final item in shadowList)
                if (_idOf(r, item) case final id?)
                  if (_inScope(_space.scope, r, item))
                    id: Map<String, dynamic>.from(item as Map),
          };
          final kept = <dynamic>[];
          final seen = <String>{};
          for (final item in afterList) {
            final id = _idOf(r, item);
            if (id == null) {
              kept.add(item);
              continue;
            }
            seen.add(id);
            final afterMap = Map<String, dynamic>.from(item as Map);
            final beforeMap = shadowById[id];
            if (beforeMap != null && _deepEq(beforeMap, afterMap)) {
              kept.add(item);
              continue;
            }
            if (check(r.collection, beforeMap, afterMap)) {
              kept.add(item);
            } else if (beforeMap != null) {
              kept.add(_deepCopy(beforeMap));
            }
          }
          if (!r.upsertOnly) {
            for (final e in shadowById.entries) {
              if (seen.contains(e.key)) continue;
              if (!check(r.collection, e.value, null)) {
                kept.add(_deepCopy(e.value));
              }
            }
          }
          after[r.jsonKey] = kept;
        case RouteShape.mapOfDocs:
          final afterMap = after[r.jsonKey];
          if (afterMap is! Map) continue;
          final shadowRaw = _shadow[r.jsonKey];
          final shadowMap = shadowRaw is Map
              ? Map<String, dynamic>.from(shadowRaw)
              : const <String, dynamic>{};
          final kept = <String, dynamic>{};
          final seen = <String>{};
          for (final e in afterMap.entries) {
            final k = e.key.toString();
            if (!_validId(k)) continue;
            seen.add(k);
            final hasShadow = shadowMap.containsKey(k) &&
                _mapValueInScope(_space.scope, r, shadowMap[k]);
            final shadowVal = hasShadow ? shadowMap[k] : null;
            if (hasShadow && _deepEq(shadowVal, e.value)) {
              kept[k] = e.value;
              continue;
            }
            final beforeDoc = hasShadow ? _docData(shadowVal) : null;
            final afterDoc = _docData(e.value);
            if (check(r.collection, beforeDoc, afterDoc)) {
              kept[k] = e.value;
            } else if (hasShadow) {
              kept[k] = _deepCopy(shadowVal);
            }
          }
          if (!r.upsertOnly) {
            for (final e in shadowMap.entries) {
              final k = e.key.toString();
              if (seen.contains(k) ||
                  !_validId(k) ||
                  !_mapValueInScope(_space.scope, r, e.value)) {
                continue;
              }
              if (!check(r.collection, _docData(e.value), null)) {
                kept[k] = _deepCopy(e.value);
              }
            }
          }
          after[r.jsonKey] = kept;
        case RouteShape.singleDoc:
          // Cài đặt không gian xét theo từng khoá như luật Firestore: Ban lễ
          // nghi chỉ được đổi nếp giỗ của họ (DEC-036). Đổi khoá khác thì
          // cả bản giữ như bản server, thay đổi chỉ nằm trên máy.
          if (!_fieldCheckedSingleDocs.contains(r.collection)) continue;
          final shadowVal = _shadow[r.jsonKey];
          final beforeRaw = _singleValue(_space.scope, r, shadowVal);
          final afterRaw = _singleValue(_space.scope, r, after[r.jsonKey]);
          if (afterRaw == null || _deepEq(beforeRaw, afterRaw)) continue;
          if (check(r.collection, beforeRaw == null ? null : _docData(beforeRaw),
              _docData(afterRaw))) {
            continue;
          }
          if (_shadow.containsKey(r.jsonKey)) {
            after[r.jsonKey] = _deepCopy(shadowVal);
          } else {
            after.remove(r.jsonKey);
          }
      }
    }
    return after;
  }

  Future<void> _saveShadow() async {
    final id = _spaceId;
    if (id == null) return;
    // Chụp mốc cùng lúc với shadow: mốc không bao giờ được mới hơn shadow
    // đã lưu (lỡ tắt app giữa hai lần ghi).
    final marks = _marks?.toJson();
    final shadowToSave =
        _deepCopy(_confirmedShadowBase ?? _shadow) as Map<String, dynamic>;
    try {
      await _local.writeJson('sync_shadow_$id', shadowToSave);
    } catch (_) {}
    if (marks != null) {
      try {
        await _local.writeJson('sync_marks_$id', marks);
      } catch (_) {}
    } else {
      try {
        await _local.deleteKey('sync_marks_$id');
      } catch (_) {}
    }
    final memberName = _syncedMemberName;
    if ((memberName != null && memberName.isNotEmpty) ||
        _hasSyncedMemberAvatar) {
      try {
        await _local.writeJson('sync_member_name_$id', {
          if (memberName != null && memberName.isNotEmpty) 'name': memberName,
          if (_hasSyncedMemberAvatar) 'avatarPath': _syncedMemberAvatar,
        });
      } catch (_) {}
    }
  }

  /// Lưu dữ liệu trên máy TRƯỚC, rồi mới lưu shadow. Nếu shadow được lưu
  /// trước mà app bị tắt ngay sau đó, lần mở sau sẽ coi dữ liệu cũ trên
  /// máy là "sửa chưa gửi" và ghi đè thay đổi của máy khác.
  Future<void> _persistThenSaveShadow() async {
    try {
      await _state.flushPersistence();
    } catch (_) {}
    await _saveShadow();
  }

  Future<void> _saveChain = Future.value();

  /// Lưu nối đuôi nhau (không chờ), dùng khi nhận thay đổi từ server.
  void _saveAll() {
    _saveChain = _saveChain.then((_) => _persistThenSaveShadow());
  }

  // ---------------------------------------------------------------- Tải về

  /// Tải hết dữ liệu không gian từ server rồi trộn với dữ liệu trên máy.
  Future<void> _pull() async {
    final gen = _gen;
    _pulled = false;
    if (_queued > 0) {
      if (gen == _gen && _spaceId != null) {
        _status.value = SyncStatus.offline;
        _schedulePullRetry();
      }
      return;
    }
    Map<String, dynamic>? saved;
    final remoteAll = <String, Map<String, Map<String, dynamic>>>{};
    final remoteAtAll = <String, Map<String, Object?>>{};
    final legacyDms = <String, Map<String, dynamic>>{};
    final myFamilyPid = _space.selfPersonId();
    final delta = _delta;
    final now = _clock();
    // Mốc mới, chỉ lưu khi đọc được sổ xoá (luật đã cho phép).
    _SyncMarks? newMarks;
    try {
      saved = await _local.readJson(_shadowKey);
      final old = saved == null ? null : _marks;
      final canDelta = old != null && old.usableAt(now);
      // Sổ xoá đọc trước các route: lệnh xoá sau lúc này sẽ có `_at` mới hơn
      // mốc, lần sau vẫn thấy.
      Map<String, Map<String, dynamic>> deletions = const {};
      String? deletesMark;
      var logOk = false;
      if (delta != null) {
        try {
          if (canDelta) {
            deletions = await delta.fetchChangedSince(
              '$_base/$syncDeletesCollection',
              since: old.deletes,
            );
            deletesMark = _maxAt(deletions.values) ?? old.deletes;
          } else {
            deletesMark = await delta.latestChangeAt(
              '$_base/$syncDeletesCollection',
            );
          }
          logOk = true;
        } on RemotePermissionException {
          // Luật mới chưa deploy: tải hết như trước, không lưu mốc.
        }
      }
      final routeMarks = <String, String?>{};
      final sigs = <String, String>{};
      for (final r in _space.routes) {
        if (_isSkippedRoute(r)) continue;
        final path = '$_base/${r.collection}';
        final useDelta = logOk && canDelta && _hasMark(r);
        Map<String, Map<String, dynamic>> docs;
        Map<String, Map<String, dynamic>>? changed;
        if (useDelta) {
          final since = old.routes[r.jsonKey];
          changed = await delta!.fetchChangedSince(
            path,
            since: since,
            filter: _filterFor(r),
          );
          // Dòng xoá cũ hơn mốc của route mà bản ghi không đổi từ mốc đó: bản
          // trong shadow có thể là bản tạo lại sau lần xoá (mốc sổ xoá đi sau
          // mốc route, ví dụ dòng xoá tới lúc mất mạng chưa áp được). Shadow
          // không ghi giờ từng bản ghi nên không biết: tải hết route này.
          final routeChanged = changed;
          final unsure = since != null &&
              deletions.values.any((d) =>
                  d['coll'] == r.collection &&
                  d['docId'] is String &&
                  !routeChanged.containsKey(d['docId']) &&
                  '${d['_at']}'.compareTo(since) <= 0);
          if (unsure) changed = null;
        }
        if (changed != null) {
          final since = old!.routes[r.jsonKey];
          docs = _remoteFromShadow(r, saved![r.jsonKey]);
          for (final d in deletions.values) {
            if (d['coll'] != r.collection) continue;
            final id = d['docId'];
            if (id is! String) continue;
            final c = changed[id];
            // Tạo lại sau khi xoá: bản mới thắng.
            if (c != null && '${c['_at']}'.compareTo('${d['_at']}') > 0) {
              continue;
            }
            docs.remove(id);
          }
          docs.addAll(changed);
          routeMarks[r.jsonKey] = _maxAt(changed.values) ?? since;
        } else {
          // Không tin bộ nhớ đệm: bản thiếu sẽ bị coi là đã xoá ở nơi khác.
          docs = await _remote.fetchAll(
            path,
            serverOnly: true,
            filter: _filterFor(r),
          );
          routeMarks[r.jsonKey] = _maxAt(docs.values);
        }
        sigs[r.jsonKey] = _sigString(r);
        if (_space.scope == SyncScope.family && r.jsonKey == 'familyMessages') {
          for (final e in docs.entries) {
            final data = _strip(e.value);
            if (_canMigrateLegacyDm(data, myFamilyPid)) {
              legacyDms[e.key] = data;
            }
          }
        }
        final routeRemote = <String, Map<String, dynamic>>{};
        final routeAt = <String, Object?>{};
        for (final e in docs.entries) {
          final stripped = _strip(e.value);
          if (_remoteInScope(_space.scope, r, stripped)) {
            routeRemote[e.key] = stripped;
            routeAt[e.key] = e.value['_at'];
          }
        }
        remoteAll[r.jsonKey] = routeRemote;
        remoteAtAll[r.jsonKey] = routeAt;
      }
      if (logOk) {
        newMarks = _SyncMarks(
          routes: routeMarks,
          sigs: sigs,
          deletes: deletesMark,
          fullAt: canDelta ? old.fullAt : now,
          pulledAt: now,
        );
      }
      if (_space.scope == SyncScope.family && legacyDms.isNotEmpty) {
        final dmRoute = _routeFor('directMessages');
        if (dmRoute != null && !_isSkippedRoute(dmRoute)) {
          final existingDms = remoteAll.putIfAbsent(
            'directMessages',
            () => <String, Map<String, dynamic>>{},
          );
          await _migrateLegacyDirectMessages(
            legacyDms,
            existingDms: existingDms,
            gen: gen,
          );
        }
      }
    } on RemoteOfflineException {
      if (gen == _gen && _spaceId != null) {
        _lastError.value = null;
        _status.value = SyncStatus.offline;
        _schedulePullRetry();
      }
      return;
    } catch (e) {
      _lastError.value = e;
      _status.value = SyncStatus.error;
      return;
    }
    if (gen != _gen || _spaceId == null) return;

    final uid = _state.authAccount.cloudUid;
    CloudMemberInfo? serverSelfMember;
    if (_blocksDirectSelfWrite && uid != null && uid.isNotEmpty) {
      try {
        final doc = await _remote.getDoc('$_base/$_membersWatch', uid);
        if (doc != null) {
          serverSelfMember = CloudMemberInfo.fromDoc(uid, _strip(doc));
        }
      } catch (_) {}
      if (gen != _gen || _spaceId == null) return;
    }

    final hasShadow = saved != null;
    final prev = saved ?? const <String, dynamic>{};
    final local = _workingJson();
    final partial = <String, dynamic>{};
    final shadow = <String, dynamic>{};

    final serverMemberName = serverSelfMember?.name.trim();
    final spaceSelfPid = _space.selfPersonId();
    final myPid = spaceSelfPid.isNotEmpty
        ? spaceSelfPid
        : (serverSelfMember?.personId ?? '');
    String? preferredSelfName;
    if (_blocksDirectSelfWrite &&
        uid != null &&
        uid.isNotEmpty &&
        myPid.isNotEmpty) {
      final localProfileName = _state.userProfile.fullName.trim();
      final localPersonName = _personNameIn(
        local[_space.selfDocKey],
        myPid,
        field: _space.selfNameField,
      );
      final shadowPersonName = _personNameIn(
        prev[_space.selfDocKey],
        myPid,
        field: _space.selfNameField,
      );
      final effectiveLocalName = localProfileName.isNotEmpty
          ? localProfileName
          : (localPersonName ?? '');
      final baselineName = _syncedMemberName ?? shadowPersonName;
      final hasOfflineRename = hasShadow &&
          effectiveLocalName.isNotEmpty &&
          (baselineName != null
              ? effectiveLocalName != baselineName
              : (serverMemberName != null &&
                  serverMemberName.isNotEmpty &&
                  effectiveLocalName != serverMemberName));
      if (hasOfflineRename &&
          (serverMemberName == null ||
              serverMemberName.isEmpty ||
              effectiveLocalName != serverMemberName)) {
        preferredSelfName = effectiveLocalName;
      } else if (serverMemberName != null && serverMemberName.isNotEmpty) {
        preferredSelfName = serverMemberName;
      }
    }

    final settledByRoute = <String, Set<String>>{};
    final unsettledByRoute = <String, Set<String>>{};
    final deletedRemotePersonIds = <String>{};

    // Lần đầu trên máy này: server thắng với bản ghi có ở cả hai.
    // Mở lại app: bản ghi chưa sửa trên máy (bằng shadow) lấy theo server;
    // bản ghi đã sửa mà chưa gửi trộn 3 chiều theo trường, hoặc giữ lại hỏi
    // người dùng nếu máy khác đã xoá trên server.
    Object? resolve(
      SyncRoute r,
      Object? l,
      Object? s,
      Object? rem, {
      required bool hasRemote,
      String? docId,
      Object? remoteAt,
    }) {
      if (!hasShadow) return hasRemote ? rem : l;
      if (_deepEq(l, s)) {
        if (hasRemote && docId != null) {
          _releaseHeldDelete(r.jsonKey, docId);
          settledByRoute.putIfAbsent(r.jsonKey, () => <String>{}).add(docId);
        }
        return hasRemote ? rem : null;
      }
      // Máy này không được gửi collection này (ví dụ cài đặt nhà khi không
      // phải quản trị): phần sửa trên máy không bao giờ lên server, nên
      // server thắng; giữ bản trên máy thì sẽ mãi lệch với server.
      if (!_writable(r.collection)) {
        if (hasRemote && docId != null) {
          settledByRoute.putIfAbsent(r.jsonKey, () => <String>{}).add(docId);
        }
        return hasRemote ? rem : l;
      }
      if (!hasRemote) {
        if (l != null && s != null && docId != null && !r.upsertOnly) {
          _holdDelete(r, docId, l);
        }
        return l;
      }
      if (docId != null) {
        _releaseHeldDelete(r.jsonKey, docId);
      }
      if (l == null) return null;
      if (s == null || rem == null) return l;

      Object? base = l;
      if (docId != null && !_deepEq(rem, s)) {
        final m = syncMergeEdited(
          local: l,
          shadow: _baseFor(r, docId, s),
          remote: rem,
          remoteNewer: syncRemoteIsNewer(
            remoteAt,
            _editAt['$_base/${r.collection}|$docId'],
          ),
          skipFields: r.counterFields.toSet(),
        );
        if (m.localLost) {
          _addConflict(SyncConflict(
            kind: SyncConflictKind.editedElsewhere,
            routeKey: r.jsonKey,
            id: docId,
            label: syncItemLabel(rem),
          ));
        }
        base = m.value;
      }
      final resolved = r.counterFields.isNotEmpty &&
              base is Map<String, dynamic> &&
              l is Map<String, dynamic> &&
              s is Map<String, dynamic> &&
              rem is Map<String, dynamic>
          ? _withCounters(r, base: base, local: l, shadow: s, remote: rem)
          : base;
      if (docId != null) {
        if (_deepEq(resolved, rem)) {
          settledByRoute.putIfAbsent(r.jsonKey, () => <String>{}).add(docId);
        } else {
          unsettledByRoute.putIfAbsent(r.jsonKey, () => <String>{}).add(docId);
        }
      }
      return resolved;
    }

    bool onlyLocalRelationBacklink(
      Object? localItem,
      Map<String, dynamic>? shadowItem,
      Map<String, Map<String, dynamic>> shadowById,
      Map<String, Map<String, dynamic>> remote,
    ) {
      if (localItem is! Map || shadowItem == null) return false;
      bool isLocalOnlyTarget(String? id) =>
          id != null &&
          id.isNotEmpty &&
          !shadowById.containsKey(id) &&
          !remote.containsKey(id);

      final restored = Map<String, dynamic>.from(localItem);
      var reverted = false;

      for (final field in const ['spouseId', 'parentId', 'motherId']) {
        final val = localItem[field]?.toString();
        if (val != shadowItem[field]?.toString() && isLocalOnlyTarget(val)) {
          if (shadowItem.containsKey(field)) {
            restored[field] = shadowItem[field];
          } else {
            restored.remove(field);
          }
          reverted = true;
        }
      }

      final localChildren = localItem['childrenIds'];
      final shadowChildren = shadowItem['childrenIds'];
      if (localChildren is List) {
        final shadowSet = <String>{
          if (shadowChildren is List)
            for (final c in shadowChildren) c.toString(),
        };
        final cleaned = <dynamic>[];
        var childrenChanged = false;
        for (final c in localChildren) {
          final cid = c.toString();
          if (!shadowSet.contains(cid) && isLocalOnlyTarget(cid)) {
            childrenChanged = true;
            continue;
          }
          cleaned.add(c);
        }
        if (childrenChanged) {
          if (!shadowItem.containsKey('childrenIds') && cleaned.isEmpty) {
            restored.remove('childrenIds');
          } else {
            restored['childrenIds'] = cleaned;
          }
          reverted = true;
        }
      }

      return reverted && _deepEq(restored, shadowItem);
    }

    for (final r in _space.routes) {
      if (_isSkippedRoute(r)) {
        if (prev.containsKey(r.jsonKey)) {
          shadow[r.jsonKey] = _deepCopy(prev[r.jsonKey]);
        }
        continue;
      }
      final remote = remoteAll[r.jsonKey] ?? const {};
      final remoteAt = remoteAtAll[r.jsonKey] ?? const {};
      final lv = _deepCopy(local[r.jsonKey]);
      final sv = prev[r.jsonKey];
      switch (r.shape) {
        case RouteShape.list:
          final shadowById = <String, Map<String, dynamic>>{
            if (sv is List)
              for (final item in sv)
                if (_idOf(r, item) != null)
                  _idOf(r, item)!: Map<String, dynamic>.from(item as Map),
          };
          final out = <dynamic>[];
          final seen = <String>{};
          for (final item in lv is List ? lv : const []) {
            final id = _idOf(r, item);
            if (id == null) {
              out.add(item);
              continue;
            }
            seen.add(id);
            if (!_inScope(_space.scope, r, item)) {
              out.add(item);
              continue;
            }
            if (r.jsonKey == 'clanEdges' &&
                hasShadow &&
                !remote.containsKey(id) &&
                !shadowById.containsKey(id) &&
                deletedRemotePersonIds.isNotEmpty &&
                item is Map &&
                (deletedRemotePersonIds.contains(item['from']?.toString()) ||
                    deletedRemotePersonIds.contains(item['to']?.toString()))) {
              continue;
            }
            final deletedWithOnlyRelationBacklink = r.jsonKey == 'clanPersons' &&
                hasShadow &&
                !remote.containsKey(id) &&
                shadowById.containsKey(id) &&
                onlyLocalRelationBacklink(
                    item, shadowById[id], shadowById, remote);
            final v = deletedWithOnlyRelationBacklink
                ? null
                : resolve(
                    r,
                    item,
                    shadowById[id],
                    remote[id],
                    hasRemote: remote.containsKey(id),
                    docId: id,
                    remoteAt: remoteAt[id],
                  );
            // Chỉ thêm và sửa: bản đã bị xoá ở nơi khác vẫn giữ trên máy.
            if (v != null) {
              out.add(v);
            } else if (r.upsertOnly) {
              out.add(item);
            }
          }
          final fresh = [
            for (final e in remote.entries)
              if (!seen.contains(e.key) &&
                  (!hasShadow || !shadowById.containsKey(e.key)))
                e.value,
          ];
          if (hasShadow) {
            for (final e in remote.entries) {
              if (!seen.contains(e.key) && !shadowById.containsKey(e.key)) {
                _noticeReturned(r, e.key, e.value);
              }
            }
          }
          out.insertAll(0, fresh);
          if (r.jsonKey == 'clanPersons' && hasShadow) {
            final outIds = <String>{
              for (final item in out)
                if (_idOf(r, item) case final id?) id,
            };
            for (final id in shadowById.keys) {
              if (!remote.containsKey(id) && !outIds.contains(id)) {
                deletedRemotePersonIds.add(id);
              }
            }
            if (deletedRemotePersonIds.isNotEmpty) {
              for (var i = 0; i < out.length; i++) {
                final entry = out[i];
                if (entry is! Map) continue;
                final eid = _idOf(r, entry);
                if (eid != null && remote.containsKey(eid)) continue;
                final copy = Map<String, dynamic>.from(entry);
                var dirty = false;
                for (final f in const ['spouseId', 'parentId', 'motherId']) {
                  final v = copy[f]?.toString();
                  if (v != null && deletedRemotePersonIds.contains(v)) {
                    copy.remove(f);
                    dirty = true;
                  }
                }
                final ch = copy['childrenIds'];
                if (ch is List &&
                    ch.any(
                        (c) => deletedRemotePersonIds.contains(c.toString()))) {
                  copy['childrenIds'] = [
                    for (final c in ch)
                      if (!deletedRemotePersonIds.contains(c.toString())) c,
                  ];
                  dirty = true;
                }
                if (dirty) out[i] = copy;
              }
            }
          }
          if (r.jsonKey == _space.selfDocKey &&
              preferredSelfName != null &&
              myPid.isNotEmpty) {
            for (var i = 0; i < out.length; i++) {
              final entry = out[i];
              if (entry is Map && entry['id']?.toString() == myPid) {
                if (entry[_space.selfNameField]?.toString().trim() !=
                    preferredSelfName) {
                  out[i] = {
                    ...Map<String, dynamic>.from(entry),
                    _space.selfNameField: preferredSelfName,
                  };
                }
                break;
              }
            }
          }
          if (!_deepEq(out, lv)) partial[r.jsonKey] = out;
          shadow[r.jsonKey] = [for (final d in remote.values) _deepCopy(d)];
        case RouteShape.mapOfDocs:
          final lm = lv is Map ? Map<String, dynamic>.from(lv) : null;
          if (lm == null) break;
          final sm = sv is Map ? sv : const {};
          final out = <String, dynamic>{};
          for (final e in lm.entries) {
            if (!_validId(e.key) ||
                !_mapValueInScope(_space.scope, r, e.value)) {
              out[e.key] = e.value;
              continue;
            }
            final has = remote.containsKey(e.key);
            final v = resolve(
              r,
              e.value,
              sm[e.key],
              has ? _unwrap(remote[e.key]!) : null,
              hasRemote: has,
              docId: e.key,
              remoteAt: remoteAt[e.key],
            );
            if (v != null) {
              out[e.key] = v;
            } else if (r.upsertOnly) {
              out[e.key] = e.value;
            }
          }
          for (final e in remote.entries) {
            if (lm.containsKey(e.key)) continue;
            if (hasShadow && sm.containsKey(e.key)) continue;
            out[e.key] = _unwrap(e.value);
            if (hasShadow) _noticeReturned(r, e.key, out[e.key]);
          }
          if (!_deepEq(out, lm)) partial[r.jsonKey] = out;
          shadow[r.jsonKey] = <String, dynamic>{
            for (final e in remote.entries) e.key: _unwrap(e.value),
          };
        case RouteShape.singleDoc:
          final doc = remote[_singleDocId];
          if (doc == null) break;
          final rem = _unwrap(doc);
          final l = _singleValue(_space.scope, r, lv);
          final s = _singleValue(_space.scope, r, sv);
          final v = resolve(
            r,
            l,
            s,
            rem,
            hasRemote: true,
            docId: _singleDocId,
            remoteAt: remoteAt[_singleDocId],
          );
          if (r.spaceSubKey) {
            final subKey = _space.scope.name;
            shadow[r.jsonKey] = {subKey: _deepCopy(rem)};
            if (v != null && !_deepEq(v, l)) {
              partial[r.jsonKey] = {
                if (lv is Map) ...Map<String, dynamic>.from(lv),
                subKey: v,
              };
            }
          } else {
            shadow[r.jsonKey] = _deepCopy(rem);
            if (v != null && !_deepEq(v, l)) partial[r.jsonKey] = v;
          }
      }
    }

    if (partial.isNotEmpty) {
      final preserveLocalSelfAvatar =
          _space.scope == SyncScope.family && _hasPendingLocalSelfAvatar;
      try {
        _state.applyRemoteJson(
          partial,
          scope: _space.scope,
          preserveLocalSelfAvatar: preserveLocalSelfAvatar,
        );
      } catch (_) {
        _applyPulledOneByOne(
          partial,
          local,
          shadow,
          preserveLocalSelfAvatar: preserveLocalSelfAvatar,
        );
      }
    }
    for (final e in settledByRoute.entries) {
      if (_routeFor(e.key) case final r?) {
        _recordBaseline(r, e.value);
      }
    }
    for (final e in unsettledByRoute.entries) {
      if (_routeFor(e.key) case final r?) {
        for (final id in e.value) {
          _baseline.remove('$_base/${r.collection}|$id');
        }
      }
    }
    if (preferredSelfName != null) {
      _space.applyRemoteSelfName(preferredSelfName);
    }
    if (serverMemberName != null && serverMemberName.isNotEmpty) {
      _syncedMemberName = serverMemberName;
    }
    _shadow = shadow;
    await _persistThenSaveShadow();
    // stop() có thể chen vào lúc đang lưu: khi đó không được đánh dấu là
    // đã tải, kẻo lần start sau (tải lỗi) so với shadow rỗng và gửi hết.
    if (gen != _gen || _spaceId == null) return;
    // Mốc lưu sau shadow: lỡ tắt app giữa chừng thì mốc cũ (sớm hơn) vẫn an
    // toàn, chỉ tải lại nhiều hơn chút.
    if (newMarks != null) {
      try {
        await _local.writeJson(_marksKey, newMarks.toJson());
      } catch (_) {}
      if (gen != _gen || _spaceId == null) return;
    } else if (_marks != null) {
      try {
        await _local.deleteKey(_marksKey);
      } catch (_) {}
      if (gen != _gen || _spaceId == null) return;
    }
    _marks = newMarks;
    if (delta != null) {
      // Nghe lại với mốc mới: lần nghe đầu chỉ tính các bản ghi đã đổi.
      for (final r in _space.routes) {
        if (_isSkippedRoute(r)) continue;
        _listen(r);
      }
      if (newMarks != null) {
        _listen(_deletesWatch);
      } else {
        _watchRetry.remove(_deletesWatch)?.cancel();
        _watchBackoff.remove(_deletesWatch);
        unawaited(_watchSubs.remove(_deletesWatch)?.cancel());
      }
    }
    _pulled = true;
    _lastSyncedAt = DateTime.now();
    _pullRetryTimer?.cancel();
    _pullRetryTimer = null;
    _reattachDeadWatches();
    await _fetchMembers(gen);
  }

  // ------------------------------------------------ Người trong nhà

  /// Tải danh sách người trong nhà rồi đưa vào danh sách thành viên. Lỗi
  /// thì bỏ qua (giữ danh sách đang có; watch sẽ báo khi có thay đổi).
  Future<void> _fetchMembers(int gen) async {
    if (!_space.watchMembers || gen != _gen || _spaceId == null) return;
    if (_membersFetching) {
      _membersDirty = true;
      return;
    }
    _membersFetching = true;
    _membersDirty = false;
    final Map<String, Map<String, dynamic>> docs;
    try {
      docs = await _remote.fetchAll('$_base/$_membersWatch', serverOnly: true);
    } catch (_) {
      return;
    } finally {
      if (gen == _gen) _membersFetching = false;
    }
    if (gen != _gen || _spaceId == null) return;
    _members = {
      for (final e in docs.entries)
        if (CloudMemberInfo.fromDoc(e.key, _strip(e.value)) case final m?)
          e.key: m,
    };
    final uid = _state.authAccount.cloudUid;
    final sn = uid == null ? null : _members?[uid]?.name.trim();
    if (_syncedMemberName == null &&
        sn != null &&
        sn.isNotEmpty &&
        sn == _state.userProfile.fullName.trim()) {
      _syncedMemberName = sn;
      _saveAll();
    }
    final selfServer = uid == null ? null : _members?[uid];
    if (!_hasSyncedMemberAvatar &&
        selfServer != null &&
        selfServer.hasAvatarPath &&
        selfServer.avatarPath == _localSpaceAvatar()) {
      _syncedMemberAvatar = selfServer.avatarPath;
      _hasSyncedMemberAvatar = true;
      _saveAll();
    }
    _applyMembers();
    if (_membersDirty) {
      _membersDirty = false;
      unawaited(_fetchMembers(gen));
    }
  }

  void _onMembers(List<RemoteChange> changes) {
    if (_spaceId == null) return;
    if (_membersFetching) {
      _membersDirty = true;
      return;
    }
    final members = _members;
    if (members == null) {
      // Chưa có danh sách (lần tải trước lỗi): tải lại cả danh sách. Chưa
      // tải dữ liệu không gian xong thì lần tải đó sẽ lấy.
      if (_pulled) unawaited(_fetchMembers(_gen));
      return;
    }
    for (final c in changes) {
      final m = c.data == null
          ? null
          : CloudMemberInfo.fromDoc(c.id, _strip(c.data!));
      if (m == null) {
        members.remove(c.id);
      } else {
        members[c.id] = m;
      }
    }
    _applyMembers();
  }

  void _applyMembers() {
    _applyMembersToSpace();
    _refreshRouteFilters();
  }

  void _applyMembersToSpace() {
    final members = _members;
    if (members == null || _spaceId == null || !_pulled) return;
    _membersNotifier.value = List.unmodifiable(members.values);
    final uid = _state.authAccount.cloudUid;
    var listToApply = members.values.toList();
    if (uid != null && uid.isNotEmpty) {
      final serverSelf = members[uid];
      if (serverSelf != null && serverSelf.hasAvatarPath) {
        final needsApply = _space.scope == SyncScope.family
            ? serverSelf.avatarPath != _state.userProfile.avatarPath
            : (serverSelf.avatarPath !=
                    _state.genealogy
                        .findMember(_space.selfPersonId())
                        ?.portraitPath ||
                (!_state.isCloudBound &&
                    serverSelf.avatarPath != _state.userProfile.avatarPath));
        if (!_hasPendingLocalSelfAvatar && needsApply) {
          _syncedMemberAvatar = serverSelf.avatarPath;
          _hasSyncedMemberAvatar = true;
          try {
            _space.applyRemoteSelfAvatar?.call(serverSelf.avatarPath);
          } catch (_) {}
          _saveAll();
        }
      }
      if (_hasPendingLocalSelfAvatar && serverSelf != null) {
        final localAvatar = _localSpaceAvatar();
        listToApply = [
          for (final m in listToApply)
            m.uid == uid
                ? CloudMemberInfo(
                    uid: m.uid,
                    personId: m.personId,
                    name: m.name,
                    level: m.level,
                    duties: m.duties,
                    branchKey: m.branchKey,
                    avatarPath: localAvatar,
                    hasAvatarPath: true,
                  )
                : m,
        ];
      }
      if (_blocksDirectSelfWrite && serverSelf != null) {
        final localName = _state.userProfile.fullName.trim();
        if (_hasPendingLocalSelfName) {
          listToApply = [
            for (final m in listToApply)
              m.uid == uid
                  ? CloudMemberInfo(
                      uid: m.uid,
                      personId: m.personId,
                      name: localName,
                      level: m.level,
                      duties: m.duties,
                      branchKey: m.branchKey,
                      avatarPath: m.avatarPath,
                      hasAvatarPath: m.hasAvatarPath,
                    )
                  : m,
          ];
          try {
            _space.applyMembers(listToApply);
          } catch (_) {}
          return;
        } else if (serverSelf.name.trim().isNotEmpty &&
            serverSelf.name.trim() != localName) {
          _syncedMemberName = serverSelf.name.trim();
          try {
            _space.applyRemoteSelfName(serverSelf.name.trim());
          } catch (_) {}
          _saveAll();
        }
      }
    }
    try {
      _space.applyMembers(listToApply);
    } catch (_) {}
  }

  /// Có dữ liệu server không đọc được: áp từng khoá, với danh sách thì
  /// từng bản ghi. Bản hỏng giữ bản trên máy (nếu có) và bị bỏ khỏi
  /// [shadow], nên không sinh lệnh xoá; bản trên máy sẽ được gửi đè lên.
  void _applyPulledOneByOne(
    Map<String, dynamic> partial,
    Map<String, dynamic> local,
    Map<String, dynamic> shadow, {
    bool preserveLocalSelfAvatar = false,
  }) {
    for (final e in partial.entries) {
      final r = _routeFor(e.key);
      if (r == null) continue;
      try {
        _state.applyRemoteJson(
          {e.key: e.value},
          scope: _space.scope,
          preserveLocalSelfAvatar: preserveLocalSelfAvatar,
        );
        continue;
      } catch (_) {}
      if (r.shape != RouteShape.list) {
        final proj = _space.project({e.key: local[e.key]});
        if (proj.containsKey(e.key)) {
          shadow[e.key] = proj[e.key];
        } else {
          shadow.remove(e.key);
        }
        continue;
      }
      final localList = local[e.key] is List ? local[e.key] as List : const [];
      final preserveExistingInProbe =
          e.key == 'clanPersons' || e.key == 'clanEdges';
      final good = <dynamic>[];
      final bad = <String>{};
      for (final rec in e.value as List) {
        final recId = _idOf(r, rec);
        final probeList = preserveExistingInProbe
            ? [
                for (final x in localList)
                  if (_idOf(r, x) == null || _idOf(r, x) != recId) x,
                rec,
              ]
            : [...good, rec];
        try {
          _state.applyRemoteJson(
            {e.key: probeList},
            scope: _space.scope,
            preserveLocalSelfAvatar: preserveLocalSelfAvatar,
          );
          good.add(rec);
          continue;
        } catch (_) {}
        if (recId == null) continue;
        bad.add(recId);
        final mine = localList.where((x) => _idOf(r, x) == recId).firstOrNull;
        if (mine != null) good.add(_deepCopy(mine));
      }
      try {
        _state.applyRemoteJson(
          {e.key: good},
          scope: _space.scope,
          preserveLocalSelfAvatar: preserveLocalSelfAvatar,
        );
      } catch (_) {}
      final sl = shadow[e.key];
      if (sl is List) {
        shadow[e.key] = [
          for (final x in sl)
            if (!bad.contains(_idOf(r, x))) x,
        ];
      }
    }
  }

  // ------------------------------------------------------- Nhận thay đổi

  void _onRemote(SyncRoute r, List<RemoteChange> changes) {
    if (_spaceId == null || _isSkippedRoute(r)) return;
    if (_hold == 0 && !_pulled) {
      // Chưa tải được từ server: chưa trộn gì (shadow chưa đúng). Có sự kiện
      // nghĩa là có thể đã có mạng: tải lại; lần tải sẽ lấy đủ mọi thứ.
      _retryPull();
      return;
    }
    if (_hold > 0) {
      _held.add((r, changes));
      return;
    }
    _applyRemote(r, changes);
  }

  void _release() {
    if (_hold > 0) _hold--;
    if (_hold > 0) return;
    if (!_pulled && _held.isNotEmpty) {
      // Tải về chưa được: bỏ các thay đổi đang chờ, lần tải sau lấy đủ.
      _held.clear();
      _retryPull();
      return;
    }
    while (_held.isNotEmpty && _hold == 0 && _spaceId != null) {
      final (r, changes) = _held.removeAt(0);
      _applyRemote(r, changes);
    }
  }

  /// Áp một lô thay đổi. Lô có bản ghi hỏng (máy đọc lỗi) thì áp từng
  /// thay đổi một và bỏ qua riêng bản hỏng: dữ liệu trên máy và shadow của
  /// bản đó giữ nguyên, nên không sinh lệnh xoá gửi ngược.
  void _applyRemote(SyncRoute r, List<RemoteChange> all) {
    // Bản server giống hệt shadow (ví dụ lần nghe đầu gửi lại bản ghi vừa
    // tải): không có gì mới, bỏ qua để không đè phần đang sửa trên máy.
    final changes = [
      for (final c in all)
        if (!_sameAsShadow(r, c)) c,
    ];
    if (changes.isEmpty) {
      _advanceMark(r, all);
      return;
    }
    try {
      if (_applyBatch(r, changes)) {
        _advanceMark(r, all);
      } else if (changes.length > 1) {
        // Áp được từng phần: không dời mốc, lần tải sau lấy lại cả lô.
        for (final c in changes) {
          _applyBatch(r, [c]);
        }
      }
    } catch (e) {
      _lastError.value = e;
      _status.value = SyncStatus.error;
    }
    // Cài đặt từ máy khác thay cả danh sách thành viên: đưa lại thành viên
    // trên server vào (máy không phải quản trị không gửi lên).
    if (r.jsonKey == 'spaceSettings') _applyMembers();
  }

  /// Đã áp xong các thay đổi nhận qua lượt nghe: dời mốc của route để lần
  /// mở app sau khỏi tải lại chúng. Mốc lưu cùng shadow.
  void _advanceMark(SyncRoute r, List<RemoteChange> applied) {
    final m = _marks;
    if (m == null || !_hasMark(r)) return;
    final at = _maxAt([
      for (final c in applied)
        if (c.data != null) c.data!,
    ]);
    final cur = m.routes[r.jsonKey];
    if (at != null && (cur == null || at.compareTo(cur) > 0)) {
      m.routes[r.jsonKey] = at;
    }
  }

  bool _sameAsShadow(SyncRoute r, RemoteChange c) {
    final data = c.data;
    if (data == null) return false;
    final sv = _shadow[r.jsonKey];
    final rem = _strip(data);
    switch (r.shape) {
      case RouteShape.list:
        if (sv is! List) return false;
        for (final item in sv) {
          if (_idOf(r, item) == c.id) return _deepEq(item, rem);
        }
        return false;
      case RouteShape.mapOfDocs:
        return sv is Map &&
            sv.containsKey(c.id) &&
            _deepEq(sv[c.id], _unwrap(rem));
      case RouteShape.singleDoc:
        if (!_shadow.containsKey(r.jsonKey)) return false;
        if (r.spaceSubKey &&
            (sv is! Map || !sv.containsKey(_space.scope.name))) {
          return false;
        }
        return _deepEq(_singleValue(_space.scope, r, sv), _unwrap(rem));
    }
  }

  /// false: dữ liệu nhận về không đọc được; không đổi gì.
  bool _applyBatch(SyncRoute r, List<RemoteChange> changes) {
    final key = r.jsonKey;
    final json = _workingJson();
    var localChanged = false;
    var pendingLeft = false;
    Object? newLocal;
    Object? newShadow = _shadow[key];
    // Mã bản ghi mà sau lô này máy khớp đúng bản server (không còn phần sửa
    // chờ gửi): ghi lại bản trên máy làm mốc so.
    final settled = <String>{};
    // Mã bản ghi còn phần sửa chờ gửi: bỏ mốc cũ, so lại với shadow.
    final unsettled = <String>{};

    switch (r.shape) {
      case RouteShape.list:
        final list = [...(_deepCopy(json[key]) as List? ?? const [])];
        final sList = [...(_shadow[key] as List? ?? const [])];
        int indexIn(List l, String id) =>
            l.indexWhere((x) => _idOf(r, x) == id);
        // Bản ghi mới chèn lên đầu, giữ thứ tự giữa chúng trong cùng một lô.
        var insertAt = 0;
        for (final c in changes) {
          final rem = c.data == null ? null : _strip(c.data!);
          // Server chỉ nên có dữ liệu thuộc không gian này; bản khác thì bỏ qua.
          if (rem != null && !_inScope(_space.scope, r, rem)) continue;
          final si = indexIn(sList, c.id);
          final s =
              si == -1 ? null : Map<String, dynamic>.from(sList[si] as Map);
          final li = indexIn(list, c.id);
          final l =
              li == -1 ? null : Map<String, dynamic>.from(list[li] as Map);

          // Shadow luôn theo server.
          if (rem == null) {
            if (si != -1) sList.removeAt(si);
          } else if (si == -1) {
            sList.add(rem);
          } else {
            sList[si] = rem;
          }

          if (l != null && !_inScope(_space.scope, r, l)) {
            continue; // phạm vi khác: để yên
          }
          // "Của máy này" mà máy lẫn shadow đều không có (ví dụ cài lại app
          // hay vào lại không gian với cùng mã máy): coi như bản ghi mới từ
          // nơi khác, không phải lệnh xoá đang chờ gửi.
          final foreignAdd = l == null && s == null && rem != null;
          // Chỉ thêm và sửa: bản đã bỏ trên máy (shadow có, máy không có)
          // thì sửa từ nơi khác cũng không thêm lại.
          if (r.upsertOnly && l == null && s != null) continue;
          if (c.fromThisDevice && !foreignAdd) {
            // Bản vọng lại của chính máy này: chỉ ô đếm cần tính lại.
            if (r.counterFields.isEmpty || rem == null || l == null) {
              if (!_deepEq(l, rem)) pendingLeft = true;
              if (key == 'clanEdges' && rem == null && s != null && l == null) {
                localChanged = true;
              }
              continue;
            }
            final n =
                _withCounters(r, base: l, local: l, shadow: s, remote: rem);
            if (!_deepEq(n, l)) {
              list[li] = n;
              localChanged = true;
            }
            continue;
          }
          if (rem == null) {
            if (li != -1 && !r.upsertOnly) {
              if (_hasUnsentEdit(r, c.id, l, s)) {
                // Máy khác xoá lúc máy này đang sửa dở: giữ lại và hỏi.
                _holdDelete(r, c.id, l);
                continue;
              }
              list.removeAt(li);
              settled.add(c.id);
              localChanged = true;
            } else if (key == 'clanEdges' && s != null && !r.upsertOnly) {
              localChanged = true;
            }
            continue;
          }
          _releaseHeldDelete(key, c.id);
          final Map<String, dynamic> n;
          if (l != null && s != null) {
            final base = _mergeEdited(r, c, local: l, shadow: s, remote: rem)
                as Map<String, dynamic>;
            n = r.counterFields.isNotEmpty
                ? _withCounters(r, base: base, local: l, shadow: s, remote: rem)
                : base;
          } else {
            n = rem;
          }
          if (!_deepEq(n, rem)) {
            pendingLeft = true;
            unsettled.add(c.id);
          } else {
            settled.add(c.id);
          }
          if (li == -1) {
            _noticeReturned(r, c.id, n);
            list.insert(insertAt++, n);
          } else {
            list[li] = n;
          }
          localChanged = true;
        }
        newShadow = sList;
        newLocal = list;
      case RouteShape.mapOfDocs:
        final map =
            Map<String, dynamic>.from(_deepCopy(json[key]) as Map? ?? const {});
        final sMap =
            Map<String, dynamic>.from(_shadow[key] as Map? ?? const {});
        final oldS = Map<String, dynamic>.from(sMap);
        for (final c in changes) {
          final rem = c.data == null ? null : _unwrap(_strip(c.data!));
          if (c.data != null && !_mapValueInScope(_space.scope, r, rem)) {
            continue;
          }
          final foreignAdd = c.data != null &&
              !map.containsKey(c.id) &&
              !sMap.containsKey(c.id);
          if (c.data == null) {
            sMap.remove(c.id);
          } else {
            sMap[c.id] = rem;
          }
          if (map.containsKey(c.id) &&
              !_mapValueInScope(_space.scope, r, map[c.id])) {
            continue;
          }
          if (c.fromThisDevice && !foreignAdd) {
            if (!_deepEq(map[c.id], rem)) pendingLeft = true;
            continue;
          }
          if (c.data == null) {
            if (r.upsertOnly || !map.containsKey(c.id)) continue;
            if (_hasUnsentEdit(r, c.id, map[c.id], oldS[c.id],
                hasShadow: oldS.containsKey(c.id))) {
              _holdDelete(r, c.id, map[c.id]);
              continue;
            }
            map.remove(c.id);
            settled.add(c.id);
            localChanged = true;
          } else {
            _releaseHeldDelete(key, c.id);
            if (!map.containsKey(c.id)) _noticeReturned(r, c.id, rem);
            final n = map.containsKey(c.id) && oldS.containsKey(c.id)
                ? _mergeEdited(r, c,
                    local: map[c.id], shadow: oldS[c.id], remote: rem)
                : _deepCopy(rem);
            if (!_deepEq(n, rem)) {
              pendingLeft = true;
              unsettled.add(c.id);
            } else {
              settled.add(c.id);
            }
            map[c.id] = n;
            localChanged = true;
          }
        }
        newShadow = sMap;
        newLocal = map;
      case RouteShape.singleDoc:
        final subKey = _space.scope.name;
        final oldSv = _shadow[key];
        final hadShadow = r.spaceSubKey
            ? (oldSv is Map && oldSv.containsKey(subKey))
            : _shadow.containsKey(key);
        final oldS = _singleValue(_space.scope, r, oldSv);
        for (final c in changes) {
          if (c.id != _singleDocId || c.data == null) continue;
          final rem = _unwrap(_strip(c.data!));
          newShadow = r.spaceSubKey ? {subKey: _deepCopy(rem)} : _deepCopy(rem);
          final l = _singleValue(_space.scope, r, json[key]);
          if (c.fromThisDevice) {
            if (!_deepEq(l, rem)) pendingLeft = true;
            continue;
          }
          final v = hadShadow
              ? _mergeEdited(r, c, local: l, shadow: oldS, remote: rem)
              : _deepCopy(rem);
          if (!_deepEq(v, rem)) {
            pendingLeft = true;
            unsettled.add(_singleDocId);
          } else {
            settled.add(_singleDocId);
          }
          newLocal = r.spaceSubKey
              ? {
                  if (json[key] is Map)
                    ...Map<String, dynamic>.from(json[key] as Map),
                  subKey: v,
                }
              : v;
          localChanged = true;
        }
    }

    final preserveLocalSelfAvatar =
        _space.scope == SyncScope.family && _hasPendingLocalSelfAvatar;
    if (localChanged && newLocal != null) {
      try {
        _state.applyRemoteJson(
          {key: newLocal},
          scope: _space.scope,
          preserveLocalSelfAvatar: preserveLocalSelfAvatar,
        );
      } catch (_) {
        return false; // shadow chưa đổi
      }
      _recordBaseline(r, settled);
      for (final id in unsettled) {
        _baseline.remove('$_base/${r.collection}|$id');
      }
    }
    if (newShadow == null) {
      _shadow.remove(key);
    } else {
      _shadow[key] = newShadow;
    }
    if (localChanged &&
        !pendingLeft &&
        _hasGenealogyCascadePush(key, json, newLocal)) {
      pendingLeft = true;
    }
    if (localChanged &&
        !pendingLeft &&
        !preserveLocalSelfAvatar &&
        key == 'persons' &&
        _space.scope == SyncScope.family &&
        _canWriteSelfMemberAvatar) {
      final uid = _state.authAccount.cloudUid;
      final myServer = uid == null ? null : _members?[uid];
      final localAvatar = _localSpaceAvatar();
      if (myServer != null &&
          (localAvatar != null
              ? localAvatar != myServer.avatarPath
              : (myServer.hasAvatarPath && myServer.avatarPath != null))) {
        pendingLeft = true;
      }
    }
    _saveAll();
    _lastSyncedAt = DateTime.now();
    // Sau khi trộn mà máy vẫn khác server (ví dụ hai máy sửa cùng lúc),
    // gửi lại để hai bên khớp nhau.
    if (pendingLeft) _schedulePush();
    return true;
  }

  // ------------------------------------------------ Hai máy cùng sửa (Gói 7)

  /// Máy này có phần sửa chưa gửi trên bản ghi: khác bản server lần trước.
  /// Collection máy này không được gửi thì phần sửa không bao giờ lên server,
  /// nên không tính.
  bool _hasUnsentEdit(
    SyncRoute r,
    String id,
    Object? local,
    Object? shadow, {
    bool? hasShadow,
  }) {
    if (local == null || !(hasShadow ?? shadow != null)) return false;
    if (!_writable(r.collection)) return false;
    return !_deepEq(local, _baseFor(r, id, shadow));
  }

  /// Mốc để biết máy đã sửa gì: bản trên máy lúc vừa nhận server nếu có,
  /// không thì shadow.
  Object? _baseFor(SyncRoute r, String id, Object? shadow) {
    final k = '$_base/${r.collection}|$id';
    return _baseline.containsKey(k) ? _baseline[k] : shadow;
  }

  /// Ghi bản trên máy (đã qua app chuẩn hoá) của các bản ghi vừa khớp server.
  void _recordBaseline(SyncRoute r, Set<String> ids) {
    if (ids.isEmpty) return;
    final now = _workingJson()[r.jsonKey];
    for (final id in ids) {
      final k = '$_base/${r.collection}|$id';
      Object? v;
      switch (r.shape) {
        case RouteShape.list:
          if (now is List) {
            for (final item in now) {
              if (_idOf(r, item) == id) {
                v = _deepCopy(item);
                break;
              }
            }
          }
        case RouteShape.mapOfDocs:
          v = now is Map ? _deepCopy(now[id]) : null;
        case RouteShape.singleDoc:
          v = _deepCopy(_singleValue(_space.scope, r, now));
      }
      if (v == null) {
        _baseline.remove(k);
      } else {
        _baseline[k] = v;
      }
    }
  }

  /// Trộn bản server mới [remote] với phần máy này sửa mà chưa gửi. Máy khác
  /// sửa sau thì báo cho người dùng.
  Object? _mergeEdited(
    SyncRoute r,
    RemoteChange c, {
    required Object? local,
    required Object? shadow,
    required Object? remote,
  }) {
    if (!_writable(r.collection)) return _deepCopy(remote);
    final m = syncMergeEdited(
      local: local,
      shadow: _baseFor(r, c.id, shadow),
      remote: remote,
      remoteNewer: syncRemoteIsNewer(
        c.data?['_at'],
        _editAt['$_base/${r.collection}|${c.id}'],
      ),
      skipFields: r.counterFields.toSet(),
    );
    if (m.localLost) {
      _addConflict(SyncConflict(
        kind: SyncConflictKind.editedElsewhere,
        routeKey: r.jsonKey,
        id: c.id,
        label: syncItemLabel(remote),
      ));
    }
    return m.value;
  }

  void _holdDelete(SyncRoute r, String id, Object? local) {
    _heldDeletes.add('${r.jsonKey}|$id');
    _addConflict(SyncConflict(
      kind: SyncConflictKind.deletedElsewhere,
      routeKey: r.jsonKey,
      id: id,
      label: syncItemLabel(local),
    ));
    _saveQuestions();
  }

  /// Bản ghi đang giữ lại vừa có lại trên server (ví dụ người khác tạo lại):
  /// không cần hỏi nữa.
  void _releaseHeldDelete(String key, String id) {
    if (!_heldDeletes.remove('$key|$id')) return;
    _removeConflict(key, id, SyncConflictKind.deletedElsewhere);
    _saveQuestions();
  }

  // ---- Mục đã xoá quay lại, và lưu các câu hỏi chưa trả lời ----

  /// Ghi lại các lệnh xoá máy này vừa gửi (kể cả gửi lúc mất mạng, chờ
  /// mạng): mục đó quay lại thì hỏi. Gửi lại chính mục đó thì thôi.
  void _noteSentOps(List<RemoteOp> chunk) {
    final prefix = '$_base/';
    var changed = false;
    final now = DateTime.now();
    for (final op in chunk) {
      if (op is! DeleteOp && op is! UpsertOp) continue;
      if (!op.path.startsWith(prefix)) continue;
      final r = _routeByCollection[op.path.substring(prefix.length)];
      if (r == null || r.upsertOnly) continue;
      final k = '${r.jsonKey}|${op.id}';
      if (op is DeleteOp) {
        _recentDeletes[k] = now;
        changed = true;
      } else if (_recentDeletes.remove(k) != null) {
        changed = true;
      }
    }
    if (changed) _saveQuestions();
  }

  /// Mục máy này đã xoá vừa có lại từ máy khác: hỏi xoá lần nữa hay giữ.
  void _noticeReturned(SyncRoute r, String id, Object? item) {
    if (_recentDeletes.remove('${r.jsonKey}|$id') == null) return;
    _addConflict(SyncConflict(
      kind: SyncConflictKind.returnedAfterDelete,
      routeKey: r.jsonKey,
      id: id,
      label: syncItemLabel(item),
    ));
    _saveQuestions();
  }

  /// Lưu các câu hỏi chưa trả lời và các lệnh xoá gần đây, để tắt mở lại app
  /// vẫn còn.
  void _saveQuestions() {
    final spaceId = _spaceId;
    if (spaceId == null) return;
    final now = DateTime.now();
    _recentDeletes.removeWhere(
      (_, t) => now.difference(t) > _recentDeleteKeep || t.isAfter(now),
    );
    if (_recentDeletes.length > _recentDeleteMax) {
      final newest = _recentDeletes.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      _recentDeletes
        ..clear()
        ..addEntries(newest.take(_recentDeleteMax));
    }
    final held = <String, String>{};
    final returned = <String, String>{};
    for (final c in _conflicts.value) {
      final k = '${c.routeKey}|${c.id}';
      if (c.kind == SyncConflictKind.deletedElsewhere &&
          _heldDeletes.contains(k)) {
        held[k] = c.label;
      } else if (c.kind == SyncConflictKind.returnedAfterDelete) {
        returned[k] = c.label;
      }
    }
    final key = 'sync_questions_$spaceId';
    final data = <String, dynamic>{
      'v': 1,
      'deletes': {
        for (final e in _recentDeletes.entries)
          e.key: e.value.toUtc().toIso8601String(),
      },
      'held': held,
      'returned': returned,
    };
    final empty = _recentDeletes.isEmpty && held.isEmpty && returned.isEmpty;
    _saveChain = _saveChain.then((_) async {
      try {
        if (empty) {
          await _local.deleteKey(key);
        } else {
          await _local.writeJson(key, data);
        }
      } catch (_) {}
    });
  }

  Future<void> _loadQuestions(int gen) async {
    Map<String, dynamic>? j;
    try {
      j = await _local.readJson(_questionsKey);
    } catch (_) {}
    if (gen != _gen || j == null || j['v'] != 1) return;
    (String, String)? split(String k) {
      final sep = k.lastIndexOf('|');
      if (sep <= 0 || sep == k.length - 1) return null;
      final key = k.substring(0, sep);
      if (_routeFor(key) == null) return null;
      return (key, k.substring(sep + 1));
    }

    final deletes = j['deletes'];
    if (deletes is Map) {
      for (final e in deletes.entries) {
        final t = DateTime.tryParse('${e.value}');
        if (t != null && split('${e.key}') != null) {
          _recentDeletes['${e.key}'] = t;
        }
      }
    }
    for (final (field, kind) in const [
      ('held', SyncConflictKind.deletedElsewhere),
      ('returned', SyncConflictKind.returnedAfterDelete),
    ]) {
      final m = j[field];
      if (m is! Map) continue;
      for (final e in m.entries) {
        final parts = split('${e.key}');
        if (parts == null) continue;
        if (kind == SyncConflictKind.deletedElsewhere) {
          _heldDeletes.add('${e.key}');
        }
        _addConflict(SyncConflict(
          kind: kind,
          routeKey: parts.$1,
          id: parts.$2,
          label: e.value is String ? e.value as String : '',
        ));
      }
    }
  }

  /// Sau lần tải đầu: bỏ câu hỏi về mục không còn trên máy.
  void _pruneQuestions() {
    if (_conflicts.value.isEmpty) return;
    final json = _workingJson();
    var changed = false;
    for (final c in [..._conflicts.value]) {
      if (c.kind == SyncConflictKind.editedElsewhere) continue;
      if (_hasLocalItem(json, c.routeKey, c.id)) continue;
      _heldDeletes.remove('${c.routeKey}|${c.id}');
      _removeConflict(c.routeKey, c.id, c.kind);
      changed = true;
    }
    if (changed) _saveQuestions();
  }

  bool _hasLocalItem(Map<String, dynamic> json, String key, String id) {
    final r = _routeFor(key);
    final cur = json[key];
    if (r == null) return false;
    if (cur is List) return cur.any((x) => _idOf(r, x) == id);
    if (cur is Map) return cur.containsKey(id);
    return false;
  }

  void _addConflict(SyncConflict c) {
    final list = [
      for (final x in _conflicts.value)
        if (x != c) x,
      c,
    ];
    _conflicts.value = List.unmodifiable(list);
  }

  void _removeConflict(String key, String id, SyncConflictKind kind) {
    final list = [
      for (final x in _conflicts.value)
        if (!(x.routeKey == key && x.id == id && x.kind == kind)) x,
    ];
    if (list.length != _conflicts.value.length) {
      _conflicts.value = List.unmodifiable(list);
    }
  }

  /// Bỏ các bản ghi đang giữ lại khỏi dữ liệu sắp gửi: chưa gửi cho tới khi
  /// người dùng chọn.
  void _dropHeldDeletes(Map<String, dynamic> after) {
    if (_heldDeletes.isEmpty) return;
    for (final h in _heldDeletes) {
      final sep = h.lastIndexOf('|');
      final key = h.substring(0, sep);
      final id = h.substring(sep + 1);
      final r = _routeFor(key);
      final v = after[key];
      if (r == null || v == null) continue;
      if (v is List) {
        after[key] = [
          for (final x in v)
            if (_idOf(r, x) != id) x,
        ];
      } else if (v is Map) {
        after[key] = {
          for (final e in v.entries)
            if (e.key.toString() != id) e.key.toString(): e.value,
        };
      }
    }
  }

  /// Người dùng đã xem báo "vừa được người khác sửa", hoặc chọn giữ lại mục
  /// đã xoá vừa quay lại.
  void dismissConflict(SyncConflict c) {
    _removeConflict(c.routeKey, c.id, c.kind);
    if (c.kind == SyncConflictKind.returnedAfterDelete) _saveQuestions();
  }

  /// Mục bị xoá ở máy khác: giữ lại, tạo lại cho cả nhà.
  void keepDeleted(SyncConflict c) {
    _heldDeletes.remove('${c.routeKey}|${c.id}');
    _removeConflict(c.routeKey, c.id, SyncConflictKind.deletedElsewhere);
    _saveQuestions();
    _schedulePush();
  }

  /// Mục bị xoá ở máy khác: xoá theo trên máy này.
  void dropDeleted(SyncConflict c) {
    _heldDeletes.remove('${c.routeKey}|${c.id}');
    _removeConflict(c.routeKey, c.id, SyncConflictKind.deletedElsewhere);
    _saveQuestions();
    _removeLocalItem(c.routeKey, c.id);
  }

  /// Mục máy này đã xoá vừa quay lại: xoá lần nữa cho cả nhà.
  void deleteReturned(SyncConflict c) {
    _removeConflict(c.routeKey, c.id, SyncConflictKind.returnedAfterDelete);
    _saveQuestions();
    if (_removeLocalItem(c.routeKey, c.id)) _schedulePush();
  }

  /// Bỏ bản ghi [id] khỏi dữ liệu trên máy (không qua lệnh sửa của người
  /// dùng). Trả về true nếu có bỏ.
  bool _removeLocalItem(String routeKey, String id) {
    final r = _routeFor(routeKey);
    if (r == null || _spaceId == null) return false;
    final cur = _workingJson()[routeKey];
    Object? next;
    if (cur is List) {
      next = [
        for (final x in cur)
          if (_idOf(r, x) != id) _deepCopy(x),
      ];
    } else if (cur is Map) {
      next = <String, dynamic>{
        for (final e in cur.entries)
          if (e.key.toString() != id) e.key.toString(): _deepCopy(e.value),
      };
    }
    if (next == null || _deepEq(next, cur)) return false;
    try {
      _state.applyRemoteJson(
        {routeKey: next},
        scope: _space.scope,
        preserveLocalSelfAvatar:
            _space.scope == SyncScope.family && _hasPendingLocalSelfAvatar,
      );
    } catch (_) {
      return false;
    }
    _saveAll();
    return true;
  }

  /// Khi xoá một người trong `clanPersons`, `mergeRemote` có thể tự gỡ
  /// `parentId`/`motherId`/`spouseId` của thành viên khác hoặc bỏ cạnh liên quan
  /// làm bản chiếu trên máy lệch khỏi `_shadow`: khi đó cần hẹn gửi lại.
  bool _hasGenealogyCascadePush(
    String key,
    Map<String, dynamic> beforeWorking,
    Object? appliedLocal,
  ) {
    if (key != 'clanPersons') return false;
    final r = _routeFor('clanPersons');
    if (r == null || appliedLocal is! List) return false;
    final beforeList = beforeWorking['clanPersons'];
    if (beforeList is! List) return false;
    final nextIds = <String>{
      for (final item in appliedLocal)
        if (_idOf(r, item) case final id?) id,
    };
    final hadRemoval = beforeList.any((item) {
      if (!_inScope(_space.scope, r, item)) return false;
      final id = _idOf(r, item);
      return id != null && !nextIds.contains(id);
    });
    if (!hadRemoval) return false;
    final cascadeRoutes = [
      for (final route in _space.routes)
        if (route.jsonKey == 'clanPersons' || route.jsonKey == 'clanEdges')
          route,
    ];
    if (cascadeRoutes.isEmpty) return false;
    final after = _writableOnly(_space.project(_state.toJson()));
    final ops = diffForScope(
      before: _shadow,
      after: after,
      scope: _space.scope,
      basePath: _base,
      routes: cascadeRoutes,
    );
    return ops.isNotEmpty;
  }

  static bool _canMigrateLegacyDm(Map<String, dynamic> doc, String myPid) {
    if (myPid.isEmpty) return false;
    if (doc['channel'] != 'direct') return false;
    if (doc['senderPersonId']?.toString() != myPid) return false;
    final rawParticipants = doc['participantIds'];
    if (rawParticipants is! List) return false;
    final participants = <String>[
      for (final p in rawParticipants)
        if (p != null && p.toString().isNotEmpty) p.toString(),
    ];
    return participants.length == 2 &&
        participants.toSet().length == 2 &&
        participants.contains(myPid);
  }

  Future<void> _migrateLegacyDirectMessages(
    Map<String, Map<String, dynamic>> legacyDms, {
    required Map<String, Map<String, dynamic>> existingDms,
    required int gen,
  }) async {
    final toUpsert = <MapEntry<String, Map<String, dynamic>>>[];
    final toDeleteIds = <String>[];
    for (final e in legacyDms.entries) {
      if (existingDms.containsKey(e.key)) {
        toDeleteIds.add(e.key);
      } else {
        toUpsert.add(e);
      }
    }
    for (var i = 0; i < toUpsert.length; i += maxOpsPerBatch) {
      if (gen != _gen || _spaceId == null) return;
      final end = (i + maxOpsPerBatch < toUpsert.length)
          ? i + maxOpsPerBatch
          : toUpsert.length;
      final chunk = toUpsert.sublist(i, end);
      await _remote.apply([
        for (final e in chunk)
          UpsertOp(
            '$_base/directMessages',
            e.key,
            _deepCopy(e.value) as Map<String, dynamic>,
          ),
      ], deviceId: _deviceId);
      for (final e in chunk) {
        existingDms[e.key] = _deepCopy(e.value) as Map<String, dynamic>;
        toDeleteIds.add(e.key);
      }
    }
    if (toDeleteIds.isEmpty) return;
    for (var i = 0; i < toDeleteIds.length; i += maxOpsPerBatch) {
      if (gen != _gen || _spaceId == null) return;
      final end = (i + maxOpsPerBatch < toDeleteIds.length)
          ? i + maxOpsPerBatch
          : toDeleteIds.length;
      final chunk = toDeleteIds.sublist(i, end);
      try {
        await _remote.apply([
          for (final id in chunk) DeleteOp('$_base/familyMessages', id),
        ], deviceId: _deviceId);
      } on RemoteOfflineException {
        rethrow;
      } catch (_) {
        // Lỗi xoá bản cũ giữa chừng: bản mới đã an toàn ở directMessages,
        // lần mở app sau sẽ tiếp tục dọn bản cũ còn lại.
      }
    }
  }
}
