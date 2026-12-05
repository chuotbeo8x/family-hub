/// Bộ đồng bộ dữ liệu Gia đình: gửi thay đổi trên máy, nhận thay đổi từ
/// máy khác, trộn, và nhớ bản đã gửi (shadow) để biết phần nào chưa gửi.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../state/app_state.dart';
import '../storage/local_database.dart';
import 'cloud_member_info.dart';
import 'remote_store.dart';
import 'sync_diff.dart';
import 'sync_routes.dart';

enum SyncStatus { off, syncing, synced, offline, error }

/// Số thao tác tối đa trong một lần gửi (Firestore cho tối đa 500).
const maxOpsPerBatch = 400;

/// Gom các lần đổi liên tiếp trong khoảng này rồi mới gửi.
const _debounce = Duration(milliseconds: 800);

/// Tên bản ghi duy nhất của route singleDoc (giống sync_diff.dart).
const _singleDocId = 'value';

const _family = SyncScope.family;

/// Các route có thể thuộc Gia đình. Route chỉ ở máy không bao giờ chạm tới.
/// Khoá đã rút khỏi nhà ([retiredFromFamily]) không còn trong danh sách nên
/// không được chiếu, tải, nghe hay so: shadow cũ của chúng rơi đi lúc nạp mà
/// không sinh lệnh xoá, và thay đổi từ máy cũ ở `families/` bị bỏ qua.
final List<SyncRoute> _routes = [
  for (final r in syncRoutes.values)
    if (r.defaultScope == SyncScope.family &&
        !retiredFromFamily.contains(r.jsonKey))
      r,
];

dynamic _deepCopy(dynamic v) {
  if (v is Map) {
    return <String, dynamic>{
      for (final e in v.entries) e.key.toString(): _deepCopy(e.value),
    };
  }
  if (v is List) return [for (final x in v) _deepCopy(x)];
  return v;
}

bool _deepEq(dynamic a, dynamic b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (!b.containsKey(e.key) || !_deepEq(e.value, b[e.key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_deepEq(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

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

bool _inScope(SyncRoute r, Object? item) =>
    item is Map && scopeOfItem(r, Map<String, dynamic>.from(item)) == _family;

bool _mapValueInScope(SyncRoute r, Object? v) => v is Map
    ? scopeOfItem(r, Map<String, dynamic>.from(v)) == _family
    : r.defaultScope == _family;

/// Bản ghi server có thuộc Gia đình không (phòng thủ: server chỉ nên có
/// dữ liệu Gia đình).
bool _remoteInScope(SyncRoute r, Map<String, dynamic> data) {
  switch (r.shape) {
    case RouteShape.list:
      return _inScope(r, data);
    case RouteShape.mapOfDocs:
      return _mapValueInScope(r, _unwrap(data));
    case RouteShape.singleDoc:
      return true;
  }
}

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

/// Phần Gia đình của một bản JSON FamilyHubState (bản sao sâu).
///
/// `persons`: chỉ người trong danh sách thành viên Gia đình. Người chỉ thuộc
/// dòng họ (có thể có số điện thoại) không bao giờ lên server.
Map<String, dynamic> _projectFamily(Map<String, dynamic> json) {
  final out = <String, dynamic>{};
  Set<String>? familyPersons;
  for (final r in _routes) {
    if (!json.containsKey(r.jsonKey)) continue;
    final v = json[r.jsonKey];
    switch (r.shape) {
      case RouteShape.list:
        if (v is! List) continue;
        final onlyIds = r.jsonKey == 'persons'
            ? (familyPersons ??= _familyPersonIds(json))
            : null;
        out[r.jsonKey] = [
          for (final item in v)
            if (_idOf(r, item) case final id?)
              if (_inScope(r, item) &&
                  (onlyIds == null || onlyIds.contains(id)))
                _deepCopy(item),
        ];
      case RouteShape.mapOfDocs:
        if (v is! Map) continue;
        out[r.jsonKey] = <String, dynamic>{
          for (final e in v.entries)
            if (_validId(e.key.toString()) && _mapValueInScope(r, e.value))
              e.key.toString(): _deepCopy(e.value),
        };
      case RouteShape.singleDoc:
        if (r.familySubKey) {
          if (v is Map && v['family'] != null) {
            out[r.jsonKey] = {'family': _deepCopy(v['family'])};
          }
        } else {
          out[r.jsonKey] = _deepCopy(v);
        }
    }
  }
  return out;
}

/// Giá trị singleDoc (với route [SyncRoute.familySubKey]: phần 'family').
Object? _singleValue(SyncRoute r, Object? v) {
  if (!r.familySubKey) return v;
  return v is Map ? v['family'] : null;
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

/// Collection ông bà (mức 'senior') được ghi. Giống firebase/firestore.rules.
const seniorWritableCollections = {'medTakes', 'familyMessages', 'eventRsvps'};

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

class SyncEngine {
  /// [canWrite]: collection nào máy này được gửi lên. Mặc định theo mức
  /// trên server của người dùng máy (đọc lúc gửi). Thay đổi ở collection
  /// không được ghi chỉ nằm trên máy, không gửi.
  SyncEngine({
    required FamilyHubState state,
    required RemoteStore remote,
    required LocalKeyValueStore local,
    required String deviceId,
    bool Function(String collection)? canWrite,
    Duration pullRetryInterval = const Duration(seconds: 30),
    Duration watchRetryBase = const Duration(seconds: 1),
  })  : _state = state,
        _pullRetryInterval = pullRetryInterval,
        _watchRetryBase = watchRetryBase,
        _remote = remote,
        _local = local,
        _deviceId = deviceId,
        _canWrite = canWrite;

  final bool Function(String collection)? _canWrite;

  /// Tải về lỗi vì mất mạng thì thử lại sau mỗi khoảng này.
  final Duration _pullRetryInterval;

  /// watch lỗi thì nghe lại sau khoảng này, gấp đôi mỗi lần, tối đa 60 giây.
  final Duration _watchRetryBase;

  bool _writable(String collection) =>
      _canWrite?.call(collection) ??
      cloudLevelCanWrite(_state.authAccount.cloudLevel, collection);

  final FamilyHubState _state;
  final RemoteStore _remote;
  final LocalKeyValueStore _local;
  final String _deviceId;

  /// Mã máy dùng khi ghi lên server.
  String get deviceId => _deviceId;

  final ValueNotifier<SyncStatus> _status = ValueNotifier(SyncStatus.off);
  ValueListenable<SyncStatus> get status => _status;

  DateTime? _lastSyncedAt;
  DateTime? get lastSyncedAt => _lastSyncedAt;

  String? _familyId;

  /// Những gì bộ đồng bộ tin là server đang có (phần Gia đình), cùng dạng
  /// với FamilyHubState.toJson().
  Map<String, dynamic> _shadow = {};

  /// Đã tải và trộn dữ liệu server lần đầu chưa.
  bool _pulled = false;

  /// Shadow đã lưu của nhà này được nạp lúc [start]: đó là bản server máy
  /// đã biết, nên khi chưa tải được (mất mạng) vẫn so với nó để gửi đúng
  /// phần sửa trên máy. Máy mới (chưa có shadow) thì chờ tải đầu.
  bool _shadowFromDisk = false;

  /// Khoá là [SyncRoute], hoặc [_membersWatch] cho danh sách người trong
  /// nhà.
  final Map<Object, StreamSubscription<void>> _watchSubs = {};

  /// watch đã chết, đang chờ nghe lại.
  final Map<Object, Timer> _watchRetry = {};
  final Map<Object, Duration> _watchBackoff = {};

  /// Khoá watch của `families/{fid}/members` (chỉ đọc, không qua diff).
  static const _membersWatch = 'members';

  /// Người trong nhà trên server theo uid. null: chưa tải được lần nào.
  Map<String, CloudMemberInfo>? _members;
  bool _membersFetching = false;
  bool _membersDirty = false;
  String? _syncedMemberName;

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

  String get _base => 'families/$_familyId';
  String get _shadowKey => 'sync_shadow_$_familyId';
  String get _memberNameKey => 'sync_member_name_$_familyId';

  static String? _personNameIn(Object? list, String personId) {
    if (list is! List) return null;
    for (final item in list) {
      if (item is Map && item['id']?.toString() == personId) {
        final n = item['fullName']?.toString().trim() ?? '';
        return n.isEmpty ? null : n;
      }
    }
    return null;
  }

  bool get _hasPendingLocalSeniorName {
    if (_writable('persons')) return false;
    final localName = _state.userProfile.fullName.trim();
    if (localName.isEmpty) return false;
    final baseline = _syncedMemberName;
    return baseline != null && localName != baseline;
  }

  /// Tải hết, trộn, gửi phần còn thiếu, rồi nghe thay đổi.
  ///
  /// Không chạy ở chế độ dùng thử: dữ liệu mẫu không bao giờ lên server.
  Future<void> start({required String familyId}) async {
    if (_state.isExploreMode) {
      throw StateError('Không đồng bộ ở chế độ dùng thử');
    }
    if (_familyId != null) await stop();
    final gen = ++_gen;
    _familyId = familyId;
    _status.value = SyncStatus.syncing;
    _hold++;
    try {
      await _loadSavedShadow(gen);
      for (final r in _routes) {
        _listen(r);
      }
      _listen(_membersWatch);
      await _pull();
    } catch (_) {
      if (gen == _gen) _status.value = SyncStatus.error;
      rethrow;
    } finally {
      if (gen == _gen) _release();
    }
    // stop() (hoặc start khác) chen vào lúc đang tải: dừng ở đây.
    if (gen != _gen || _familyId != familyId) return;
    _localSub = _state.localChanges.listen((_) => _schedulePush());
    await _push();
  }

  Future<void> stop() async {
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
    await _pushChain;
    await _saveChain;
    _held.clear();
    _hold = 0;
    _familyId = null;
    // Lần gửi cuối có thể đã hẹn thêm một lần gửi.
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _pulled = false;
    _shadow = {};
    _shadowFromDisk = false;
    _members = null;
    _membersFetching = false;
    _membersDirty = false;
    _syncedMemberName = null;
    _queued = 0;
    _status.value = SyncStatus.off;
  }

  /// Nghe thay đổi của route [r]. Lỗi thì nghe lại sau (xem
  /// [_onWatchError]). Nem nếu watch nem ngay (start báo lỗi).
  void _listen(Object r) {
    final gen = _gen;
    _watchRetry.remove(r)?.cancel();
    unawaited(_watchSubs.remove(r)?.cancel());
    final collection = r is SyncRoute ? r.collection : '$r';
    _watchSubs[r] = _remote.watch('$_base/$collection').listen(
          (changes) {
            final recovered = _watchBackoff.remove(r) != null;
            if (recovered) _onWatchRecovered();
            if (r is SyncRoute) {
              _onRemote(r, changes);
            } else {
              _onMembers(changes);
            }
          },
          onError: (Object _) => _onWatchError(r, gen),
          cancelOnError: true,
        );
  }

  /// watch lỗi: bỏ lượt nghe đó, chờ (1 s, 2 s, 4 s, ... tối đa 60 s) rồi
  /// nghe lại, chừng nào bộ đồng bộ còn chạy.
  void _onWatchError(Object r, int gen) {
    if (gen != _gen || _familyId == null) return;
    _status.value = SyncStatus.error;
    _watchSubs.remove(r); // cancelOnError: đã tự huỷ
    if (r == _membersWatch) {
      _members = null;
    }
    final delay = _watchBackoff[r] ?? _watchRetryBase;
    final next = delay * 2;
    const cap = Duration(seconds: 60);
    _watchBackoff[r] = next > cap ? cap : next;
    _watchRetry[r]?.cancel();
    _watchRetry[r] = Timer(delay, () {
      _watchRetry.remove(r);
      if (gen != _gen || _familyId == null) return;
      try {
        _listen(r);
        if (r == _membersWatch && _pulled) {
          unawaited(_fetchMembers(gen));
        }
      } catch (_) {
        _onWatchError(r, gen);
      }
    });
  }

  /// Một watch đã lỗi nay nhận lại được. Khi mọi watch đều đã nghe lại mà
  /// trạng thái còn báo lỗi: gửi lại một lượt để trạng thái theo đúng thực
  /// tế (không còn gì thì thành "đã đồng bộ"; gửi lỗi thì vẫn báo lỗi).
  void _onWatchRecovered() {
    if (_familyId == null || _status.value != SyncStatus.error) return;
    if (_watchRetry.isNotEmpty || _watchBackoff.isNotEmpty) return;
    _status.value = SyncStatus.syncing;
    unawaited(_push().catchError((Object _) {}));
  }

  /// Sau một lần tải về thành công: nghe lại ngay các watch đã chết.
  void _reattachDeadWatches() {
    if (_watchRetry.isEmpty) return;
    if (_status.value == SyncStatus.error) _status.value = SyncStatus.syncing;
    for (final r in [..._watchRetry.keys]) {
      try {
        _listen(r);
      } catch (_) {
        _onWatchError(r, _gen);
      }
    }
  }

  /// Nạp shadow đã lưu của nhà đang mở (xem [_shadowFromDisk]). Lỗi đọc
  /// thì coi như chưa có.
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
      _shadow = saved;
      _shadowFromDisk = true;
    }
    final name = savedMember?['name'];
    if (name is String && name.trim().isNotEmpty) {
      _syncedMemberName = name.trim();
    }
  }

  /// Tải lại (rồi gửi phần chưa gửi) sau khi lần tải trước không tới được
  /// server. Mỗi lúc chỉ một lần.
  void _retryPull() {
    if (_familyId == null || _pulled || _retryQueued) return;
    _retryQueued = true;
    _push().catchError((Object _) {}).whenComplete(() => _retryQueued = false);
  }

  void _schedulePullRetry() {
    _pullRetryTimer ??= Timer.periodic(_pullRetryInterval, (t) {
      if (_familyId == null || _pulled) {
        t.cancel();
        if (identical(_pullRetryTimer, t)) _pullRetryTimer = null;
        return;
      }
      _retryPull();
    });
  }

  /// Xoá shadow đã lưu của nhà [familyId] (khi rời nhà hoặc đăng xuất).
  /// Gọi sau [stop].
  Future<void> forgetShadow(String familyId) async {
    await _local.deleteKey('sync_shadow_$familyId');
    await _local.deleteKey('sync_member_name_$familyId');
  }

  /// Số lô đã coi là gửi (quá hạn chờ, đang nằm trong hàng đợi trên máy)
  /// mà server chưa xác nhận.
  int _queued = 0;

  /// Một lô quá hạn chờ: đã xếp hàng trên máy, sẽ tự gửi khi có mạng. Trạng
  /// thái báo đang chờ mạng thay vì "đã đồng bộ".
  void reportQueued() {
    if (_familyId == null) return;
    _queued++;
    _status.value = SyncStatus.offline;
  }

  /// Một lô đã xếp hàng nay server đã nhận.
  void reportLateDone() {
    if (_familyId == null || _queued == 0) return;
    _queued--;
    if (_queued == 0) {
      if (_pulled) {
        if (_status.value == SyncStatus.offline) {
          _lastSyncedAt = DateTime.now();
          _status.value = SyncStatus.synced;
        }
      } else if (_status.value == SyncStatus.offline) {
        _retryPull();
      }
    }
  }

  /// Server từ chối một lô đã coi là gửi (ví dụ lỗi đến muộn sau khi quá
  /// hạn chờ). Không thử lại; lần đổi sau trên máy sẽ gửi lại.
  void reportLateError(Object error) {
    if (_familyId == null) return;
    if (_queued > 0) _queued--;
    _status.value = SyncStatus.error;
  }

  /// Đã gửi xong hoặc không còn gì để gửi: "đã đồng bộ", trừ khi còn lô
  /// đang chờ mạng.
  void _markSent() {
    if (_queued > 0) {
      _status.value = SyncStatus.offline;
      return;
    }
    _lastSyncedAt = DateTime.now();
    _status.value = SyncStatus.synced;
  }

  /// Gửi ngay (bỏ thời gian chờ gom).
  Future<void> flush() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    return _push();
  }

  void _schedulePush() {
    if (_familyId == null) return;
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
    if (_familyId == null) return;
    // Dữ liệu mẫu (dùng thử) không bao giờ gửi lên.
    if (_state.isExploreMode) return;
    if (!_pulled) {
      _hold++;
      try {
        await _pull();
      } finally {
        _release();
      }
      if (_familyId == null) return;
      if (!_pulled && (!_shadowFromDisk || _status.value != SyncStatus.offline)) {
        return;
      }
    }
    final after = _writableOnly(_projectFamily(_state.toJson()));
    if (!_pulled) {
      // Chưa tải được: chỉ gửi các route có trong shadow đã lưu (máy đã
      // biết bản server); route chưa biết chờ lần tải đầu.
      after.removeWhere((k, _) => !_shadow.containsKey(k));
    }
    final before = _deepCopy(_shadow) as Map<String, dynamic>;
    final ops = diffForScope(
      before: _shadow,
      after: after,
      scope: _family,
      basePath: _base,
    );
    final uid = _pulled ? _state.authAccount.cloudUid : null;
    final myServer = uid == null ? null : _members?[uid];
    final localName = _state.userProfile.fullName.trim();
    final needsMemberNamePush = _pulled &&
        _familyId != null &&
        uid != null &&
        myServer != null &&
        localName.isNotEmpty &&
        localName != myServer.name;
    if (ops.isEmpty && !needsMemberNamePush) {
      // Chưa tải được từ server: vẫn là chờ mạng, chưa "đã đồng bộ".
      if (!_pulled) return;
      if (_status.value == SyncStatus.syncing ||
          _status.value == SyncStatus.offline) {
        _status.value =
            _queued > 0 ? SyncStatus.offline : SyncStatus.synced;
      }
      return;
    }
    _hold++;
    var sentSome = false;
    try {
      // Gửi từng lô (Firestore nhận tối đa 500 thao tác một lô). Lô nào xong
      // thì shadow của các route đã gửi hết đi theo ngay, nên khi một lô sau
      // lỗi, lần gửi lại không gửi lặp các route đó (IncrementOp không bị
      // cộng hai lần). Một route quá lớn bị chia nhiều lô thì chỉ đi theo
      // khi lô cuối của nó xong: nếu lỗi giữa chừng, các lô đầu của route đó
      // được gửi lại (ghi đè y hệt; chỉ ô đếm của route đó có thể bị cộng
      // lặp, mà route có ô đếm thì không bao giờ lớn tới vậy).
      for (final (chunk, doneKeys) in _chunks(ops)) {
        await _remote.apply(chunk, deviceId: _deviceId);
        sentSome = true;
        for (final key in doneKeys) {
          if (after.containsKey(key)) {
            _shadow[key] = _sentShadow(key, _shadow[key], after[key]);
          }
        }
      }
      // Còn một khe rất nhỏ: app bị tắt sau khi server đã nhận mà trước khi
      // shadow kịp lưu thì lần mở sau gửi lại cùng thao tác; IncrementOp khi
      // đó bị cộng hai lần. Chấp nhận ở giai đoạn này.
      if (ops.isNotEmpty) {
        _shadow = {
          for (final e in after.entries)
            e.key: _sentShadow(e.key, before[e.key], e.value),
        };
      }
      if (needsMemberNamePush) {
        await _remote.apply([
          UpsertOp(
            '$_base/$_membersWatch',
            uid,
            {'name': localName},
            merge: true,
          ),
        ], deviceId: _deviceId);
        _syncedMemberName = localName;
        final membersMap = _members;
        if (membersMap != null) {
          membersMap[uid] = CloudMemberInfo(
            uid: myServer.uid,
            personId: myServer.personId,
            name: localName,
            level: myServer.level,
          );
        }
        _applyMembers();
      }
      sentSome = false;
      await _persistThenSaveShadow();
      if (_pulled) {
        _markSent();
      } else {
        // Đã gửi (hoặc xếp hàng) mà chưa tải được: vẫn báo chờ mạng.
        _status.value = SyncStatus.offline;
      }
    } on RemoteOfflineException {
      _status.value = SyncStatus.offline;
    } on RemotePermissionException {
      // Gửi lại cũng bị từ chối: không thử lại, chờ lần đổi sau trên máy.
      //
      // Biết trước: Firestore trả bản ghi bị từ chối về bản trên server, và
      // bộ đồng bộ nhận đó như thay đổi từ máy khác, nên sửa đổi trên máy
      // của bản ghi đó bị ghi đè (mất). Thường xảy ra khi quyền vừa bị hạ
      // mà máy chưa biết: app chưa theo dõi bản ghi thành viên của mình để
      // cập nhật quyền (bộ lọc [_writable] dùng mức đã lưu trên máy).
      _status.value = SyncStatus.error;
    } catch (_) {
      _status.value = SyncStatus.error;
    } finally {
      if (sentSome) await _persistThenSaveShadow();
      _release();
    }
  }

  /// Shadow của khoá [key] sau khi gửi xong [sent]. Route chỉ thêm và sửa
  /// ([SyncRoute.upsertOnly]) không gửi lệnh xoá, nên bản ghi đã có trong
  /// [old] mà không còn trong [sent] vẫn nằm trên server: giữ lại trong
  /// shadow, để lần tải sau thấy "có trên server, đã bỏ trên máy" và không
  /// thêm lại.
  Object? _sentShadow(String key, Object? old, Object? sent) {
    final r = syncRoutes[key];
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
              if (!sent.containsKey(e.key)) e.key.toString(): _deepCopy(e.value),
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

  /// Bỏ phần máy này không được ghi: khoá đó giữ đúng như shadow (bản
  /// server), nên không sinh thao tác và thay đổi chỉ nằm trên máy.
  Map<String, dynamic> _writableOnly(Map<String, dynamic> after) {
    for (final r in _routes) {
      if (_writable(r.collection)) continue;
      if (_shadow.containsKey(r.jsonKey)) {
        after[r.jsonKey] = _deepCopy(_shadow[r.jsonKey]);
      } else {
        after.remove(r.jsonKey);
      }
    }
    return after;
  }

  Future<void> _saveShadow() async {
    final id = _familyId;
    if (id == null) return;
    try {
      await _local.writeJson('sync_shadow_$id', _shadow);
    } catch (_) {}
    final memberName = _syncedMemberName;
    if (memberName != null && memberName.isNotEmpty) {
      try {
        await _local.writeJson('sync_member_name_$id', {'name': memberName});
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

  /// Tải hết dữ liệu Gia đình từ server rồi trộn với dữ liệu trên máy.
  Future<void> _pull() async {
    final gen = _gen;
    _pulled = false;
    if (_queued > 0) {
      if (gen == _gen && _familyId != null) {
        _status.value = SyncStatus.offline;
        _schedulePullRetry();
      }
      return;
    }
    Map<String, dynamic>? saved;
    final remoteAll = <String, Map<String, Map<String, dynamic>>>{};
    try {
      saved = await _local.readJson(_shadowKey);
      for (final r in _routes) {
        // Không tin bộ nhớ đệm: bản thiếu sẽ bị coi là đã xoá ở nơi khác.
        final docs = await _remote.fetchAll('$_base/${r.collection}',
            serverOnly: true);
        remoteAll[r.jsonKey] = {
          for (final e in docs.entries)
            if (_remoteInScope(r, _strip(e.value))) e.key: _strip(e.value),
        };
      }
    } on RemoteOfflineException {
      if (gen == _gen && _familyId != null) {
        _status.value = SyncStatus.offline;
        _schedulePullRetry();
      }
      return;
    } catch (_) {
      _status.value = SyncStatus.error;
      return;
    }
    if (gen != _gen || _familyId == null) return;

    final uid = _state.authAccount.cloudUid;
    CloudMemberInfo? serverSelfMember;
    if (!_writable('persons') && uid != null && uid.isNotEmpty) {
      try {
        final doc = await _remote.getDoc('$_base/$_membersWatch', uid);
        if (doc != null) {
          serverSelfMember = CloudMemberInfo.fromDoc(uid, _strip(doc));
        }
      } catch (_) {}
      if (gen != _gen || _familyId == null) return;
    }

    final hasShadow = saved != null;
    final prev = saved ?? const <String, dynamic>{};
    final local = _state.toJson();
    final partial = <String, dynamic>{};
    final shadow = <String, dynamic>{};

    final serverMemberName = serverSelfMember?.name.trim();
    final myPid = _state.myPersonId.isNotEmpty
        ? _state.myPersonId
        : (serverSelfMember?.personId ?? '');
    String? preferredSeniorName;
    if (!_writable('persons') &&
        uid != null &&
        uid.isNotEmpty &&
        myPid.isNotEmpty) {
      final localProfileName = _state.userProfile.fullName.trim();
      final localPersonName = _personNameIn(local['persons'], myPid);
      final shadowPersonName = _personNameIn(prev['persons'], myPid);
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
        preferredSeniorName = effectiveLocalName;
      } else if (serverMemberName != null && serverMemberName.isNotEmpty) {
        preferredSeniorName = serverMemberName;
      }
    }

    // Lần đầu trên máy này: server thắng với bản ghi có ở cả hai.
    // Mở lại app: bản ghi chưa sửa trên máy (bằng shadow) lấy theo server,
    // bản ghi đã sửa mà chưa gửi giữ của máy.
    Object? resolve(SyncRoute r, Object? l, Object? s, Object? rem,
        {required bool hasRemote}) {
      if (!hasShadow) return hasRemote ? rem : l;
      if (_deepEq(l, s)) return hasRemote ? rem : null;
      // Máy này không được gửi collection này (ví dụ cài đặt nhà khi không
      // phải quản trị): phần sửa trên máy không bao giờ lên server, nên
      // server thắng; giữ bản trên máy thì sẽ mãi lệch với server.
      if (!_writable(r.collection)) return hasRemote ? rem : l;
      if (hasRemote &&
          r.counterFields.isNotEmpty &&
          l is Map<String, dynamic> &&
          s is Map<String, dynamic> &&
          rem is Map<String, dynamic>) {
        return _withCounters(r, base: l, local: l, shadow: s, remote: rem);
      }
      return l;
    }

    for (final r in _routes) {
      final remote = remoteAll[r.jsonKey] ?? const {};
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
            if (!_inScope(r, item)) {
              out.add(item);
              continue;
            }
            final v = resolve(r, item, shadowById[id], remote[id],
                hasRemote: remote.containsKey(id));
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
          out.insertAll(0, fresh);
          if (r.jsonKey == 'persons' &&
              preferredSeniorName != null &&
              myPid.isNotEmpty) {
            for (var i = 0; i < out.length; i++) {
              final entry = out[i];
              if (entry is Map && entry['id']?.toString() == myPid) {
                if (entry['fullName']?.toString().trim() != preferredSeniorName) {
                  out[i] = {
                    ...Map<String, dynamic>.from(entry),
                    'fullName': preferredSeniorName,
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
            if (!_validId(e.key) || !_mapValueInScope(r, e.value)) {
              out[e.key] = e.value;
              continue;
            }
            final has = remote.containsKey(e.key);
            final v = resolve(
                r, e.value, sm[e.key], has ? _unwrap(remote[e.key]!) : null,
                hasRemote: has);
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
          }
          if (!_deepEq(out, lm)) partial[r.jsonKey] = out;
          shadow[r.jsonKey] = <String, dynamic>{
            for (final e in remote.entries) e.key: _unwrap(e.value),
          };
        case RouteShape.singleDoc:
          final doc = remote[_singleDocId];
          if (doc == null) break;
          final rem = _unwrap(doc);
          final l = _singleValue(r, lv);
          final s = _singleValue(r, sv);
          final v = resolve(r, l, s, rem, hasRemote: true);
          if (r.familySubKey) {
            shadow[r.jsonKey] = {'family': _deepCopy(rem)};
            if (v != null && !_deepEq(v, l)) {
              partial[r.jsonKey] = {
                if (lv is Map) ...Map<String, dynamic>.from(lv),
                'family': v,
              };
            }
          } else {
            shadow[r.jsonKey] = _deepCopy(rem);
            if (v != null && !_deepEq(v, l)) partial[r.jsonKey] = v;
          }
      }
    }

    if (partial.isNotEmpty) {
      try {
        _state.applyRemoteJson(partial);
      } catch (_) {
        _applyPulledOneByOne(partial, local, shadow);
      }
    }
    if (preferredSeniorName != null) {
      _state.applyRemoteMemberSelfName(preferredSeniorName);
    }
    if (serverMemberName != null && serverMemberName.isNotEmpty) {
      _syncedMemberName = serverMemberName;
    }
    _shadow = shadow;
    await _persistThenSaveShadow();
    // stop() có thể chen vào lúc đang lưu: khi đó không được đánh dấu là
    // đã tải, kẻo lần start sau (tải lỗi) so với shadow rỗng và gửi hết.
    if (gen != _gen || _familyId == null) return;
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
    if (gen != _gen || _familyId == null) return;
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
    if (gen != _gen || _familyId == null) return;
    _members = {
      for (final e in docs.entries)
        if (CloudMemberInfo.fromDoc(e.key, _strip(e.value)) case final m?)
          e.key: m,
    };
    _applyMembers();
    if (_membersDirty) {
      _membersDirty = false;
      unawaited(_fetchMembers(gen));
    }
  }

  void _onMembers(List<RemoteChange> changes) {
    if (_familyId == null) return;
    if (_membersFetching) {
      _membersDirty = true;
      return;
    }
    final members = _members;
    if (members == null) {
      // Chưa có danh sách (lần tải trước lỗi): tải lại cả danh sách. Chưa
      // tải dữ liệu nhà xong thì lần tải đó sẽ lấy.
      if (_pulled) unawaited(_fetchMembers(_gen));
      return;
    }
    for (final c in changes) {
      final m =
          c.data == null ? null : CloudMemberInfo.fromDoc(c.id, _strip(c.data!));
      if (m == null) {
        members.remove(c.id);
      } else {
        members[c.id] = m;
      }
    }
    _applyMembers();
  }

  void _applyMembers() {
    final members = _members;
    if (members == null || _familyId == null || !_pulled) return;
    final uid = _state.authAccount.cloudUid;
    if (!_writable('persons') && uid != null && uid.isNotEmpty) {
      final serverSelf = members[uid];
      final localName = _state.userProfile.fullName.trim();
      if (serverSelf != null) {
        if (_hasPendingLocalSeniorName) {
          final adjusted = [
            for (final m in members.values)
              m.uid == uid
                  ? CloudMemberInfo(
                      uid: m.uid,
                      personId: m.personId,
                      name: localName,
                      level: m.level,
                    )
                  : m,
          ];
          try {
            _state.applyCloudMembers(adjusted);
          } catch (_) {}
          return;
        } else if (serverSelf.name.trim().isNotEmpty &&
            serverSelf.name.trim() != localName) {
          _syncedMemberName = serverSelf.name.trim();
          try {
            _state.applyRemoteMemberSelfName(serverSelf.name.trim());
          } catch (_) {}
          _saveAll();
        }
      }
    }
    try {
      _state.applyCloudMembers(members.values.toList());
    } catch (_) {}
  }

  /// Có dữ liệu server không đọc được: áp từng khoá, với danh sách thì
  /// từng bản ghi. Bản hỏng giữ bản trên máy (nếu có) và bị bỏ khỏi
  /// [shadow], nên không sinh lệnh xoá; bản trên máy sẽ được gửi đè lên.
  void _applyPulledOneByOne(
    Map<String, dynamic> partial,
    Map<String, dynamic> local,
    Map<String, dynamic> shadow,
  ) {
    for (final e in partial.entries) {
      final r = syncRoutes[e.key]!;
      try {
        _state.applyRemoteJson({e.key: e.value});
        continue;
      } catch (_) {}
      if (r.shape != RouteShape.list) {
        final proj = _projectFamily({e.key: local[e.key]});
        if (proj.containsKey(e.key)) {
          shadow[e.key] = proj[e.key];
        } else {
          shadow.remove(e.key);
        }
        continue;
      }
      final localList = local[e.key] is List ? local[e.key] as List : const [];
      final good = <dynamic>[];
      final bad = <String>{};
      for (final rec in e.value as List) {
        try {
          _state.applyRemoteJson({
            e.key: [...good, rec]
          });
          good.add(rec);
          continue;
        } catch (_) {}
        final id = _idOf(r, rec);
        if (id == null) continue;
        bad.add(id);
        final mine = localList.where((x) => _idOf(r, x) == id).firstOrNull;
        if (mine != null) good.add(_deepCopy(mine));
      }
      try {
        _state.applyRemoteJson({e.key: good});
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
    if (_familyId == null) return;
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
    while (_held.isNotEmpty && _hold == 0 && _familyId != null) {
      final (r, changes) = _held.removeAt(0);
      _applyRemote(r, changes);
    }
  }

  /// Áp một lô thay đổi. Lô có bản ghi hỏng (máy đọc lỗi) thì áp từng
  /// thay đổi một và bỏ qua riêng bản hỏng: dữ liệu trên máy và shadow của
  /// bản đó giữ nguyên, nên không sinh lệnh xoá gửi ngược.
  void _applyRemote(SyncRoute r, List<RemoteChange> changes) {
    try {
      if (!_applyBatch(r, changes) && changes.length > 1) {
        for (final c in changes) {
          _applyBatch(r, [c]);
        }
      }
    } catch (_) {
      _status.value = SyncStatus.error;
    }
    // Cài đặt nhà từ máy khác thay cả danh sách thành viên: đưa lại người
    // trong nhà trên server vào (máy không phải quản trị không gửi lên).
    if (r.jsonKey == 'spaceSettings') _applyMembers();
  }

  /// false: dữ liệu nhận về không đọc được; không đổi gì.
  bool _applyBatch(SyncRoute r, List<RemoteChange> changes) {
    final key = r.jsonKey;
    final json = _state.toJson();
    var localChanged = false;
    var pendingLeft = false;
    Object? newLocal;
    Object? newShadow = _shadow[key];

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
          // Server chỉ nên có dữ liệu Gia đình; bản khác thì bỏ qua.
          if (rem != null && !_inScope(r, rem)) continue;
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

          if (l != null && !_inScope(r, l)) continue; // phạm vi khác: để yên
          // "Của máy này" mà máy lẫn shadow đều không có (ví dụ cài lại app
          // hay vào lại nhà với cùng mã máy): coi như bản ghi mới từ nơi
          // khác, không phải lệnh xoá đang chờ gửi.
          final foreignAdd = l == null && s == null && rem != null;
          // Chỉ thêm và sửa: bản đã bỏ trên máy (shadow có, máy không có)
          // thì sửa từ nơi khác cũng không thêm lại.
          if (r.upsertOnly && l == null && s != null) continue;
          if (c.fromThisDevice && !foreignAdd) {
            // Bản vọng lại của chính máy này: chỉ ô đếm cần tính lại.
            if (r.counterFields.isEmpty || rem == null || l == null) {
              if (!_deepEq(l, rem)) pendingLeft = true;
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
              list.removeAt(li);
              localChanged = true;
            }
            continue;
          }
          final n = (r.counterFields.isNotEmpty && l != null && s != null)
              ? _withCounters(r, base: rem, local: l, shadow: s, remote: rem)
              : rem;
          if (li == -1) {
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
        for (final c in changes) {
          final rem = c.data == null ? null : _unwrap(_strip(c.data!));
          if (c.data != null && !_mapValueInScope(r, rem)) continue;
          final foreignAdd = c.data != null &&
              !map.containsKey(c.id) &&
              !sMap.containsKey(c.id);
          if (c.data == null) {
            sMap.remove(c.id);
          } else {
            sMap[c.id] = rem;
          }
          if (map.containsKey(c.id) && !_mapValueInScope(r, map[c.id])) {
            continue;
          }
          if (c.fromThisDevice && !foreignAdd) {
            if (!_deepEq(map[c.id], rem)) pendingLeft = true;
            continue;
          }
          if (c.data == null) {
            if (!r.upsertOnly && map.remove(c.id) != null) localChanged = true;
          } else {
            map[c.id] = _deepCopy(rem);
            localChanged = true;
          }
        }
        newShadow = sMap;
        newLocal = map;
      case RouteShape.singleDoc:
        for (final c in changes) {
          if (c.id != _singleDocId || c.data == null) continue;
          final rem = _unwrap(_strip(c.data!));
          newShadow = r.familySubKey
              ? {'family': _deepCopy(rem)}
              : _deepCopy(rem);
          final l = _singleValue(r, json[key]);
          if (c.fromThisDevice) {
            if (!_deepEq(l, rem)) pendingLeft = true;
            continue;
          }
          newLocal = r.familySubKey
              ? {
                  if (json[key] is Map)
                    ...Map<String, dynamic>.from(json[key] as Map),
                  'family': _deepCopy(rem),
                }
              : _deepCopy(rem);
          localChanged = true;
        }
    }

    if (localChanged && newLocal != null) {
      try {
        _state.applyRemoteJson({key: newLocal});
      } catch (_) {
        return false; // shadow chưa đổi
      }
    }
    if (newShadow == null) {
      _shadow.remove(key);
    } else {
      _shadow[key] = newShadow;
    }
    _saveAll();
    _lastSyncedAt = DateTime.now();
    // Sau khi trộn mà máy vẫn khác server (ví dụ hai máy sửa cùng lúc),
    // gửi lại để hai bên khớp nhau.
    if (pendingLeft) _schedulePush();
    return true;
  }
}
