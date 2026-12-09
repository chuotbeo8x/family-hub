// Đăng xuất khi mạng chập chờn: máy chủ không trả lời (không phải báo lỗi
// ngay như chế độ máy bay). Mỗi bước cần mạng chỉ được chờ tối đa
// [cloudSignOutStepLimit]; hết giờ thì bỏ qua và vẫn phải xoá sạch dữ liệu
// tài khoản trên máy. Trường hợp mạng báo lỗi ngay đã có ở
// push_token_service_test.dart và offline_start_test.dart.
import 'dart:async';

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_family_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/notifications/push_token_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/firestore_remote_store.dart'
    show commitOrQueue, defaultCommitTimeout;
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/main.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mạng "có mà như không": khi [hang] bật, lệnh ghi treo tới khi [release]
/// nhưng, giống FirestoreRemoteStore, quá [defaultCommitTimeout] thì coi như
/// đã xếp hàng trên máy; lệnh đọc quá [_readGiveUp] thì báo mất mạng (Firestore
/// tự chuyển sang đọc bộ nhớ đệm).
class _HangingRemote implements RemoteStore {
  _HangingRemote(this._inner);

  final MemoryRemoteStore _inner;
  bool hang = false;
  Completer<void> _gate = Completer<void>();
  int hungCalls = 0;

  /// Mạng có lại: lệnh mới chạy ngay, lệnh đang treo chạy nốt.
  void release() {
    hang = false;
    if (!_gate.isCompleted) _gate.complete();
  }

  /// Tách cổng hiện tại ra (lệnh đang treo vẫn chờ nó), lệnh sau dùng cổng mới.
  Completer<void> detachGate() {
    final old = _gate;
    _gate = Completer<void>();
    return old;
  }

  static const _readGiveUp = Duration(seconds: 10);

  Future<void> _maybeHangRead() async {
    if (!hang) return;
    hungCalls++;
    await _gate.future.timeout(_readGiveUp,
        onTimeout: () => throw const RemoteOfflineException());
  }

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) async {
    if (!hang) return _inner.apply(ops, deviceId: deviceId);
    hungCalls++;
    final gate = _gate.future;
    await commitOrQueue(
      gate.then((_) => _inner.apply(ops, deviceId: deviceId)),
      timeout: defaultCommitTimeout,
    );
  }

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String collectionPath, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) async {
    await _maybeHangRead();
    return _inner.fetchAll(collectionPath,
        serverOnly: serverOnly, filter: filter);
  }

  @override
  Future<Map<String, dynamic>?> getDoc(String collectionPath, String id) async {
    await _maybeHangRead();
    return _inner.getDoc(collectionPath, id);
  }

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) =>
      _inner.watch(collectionPath, filter: filter);
}

class _Device {
  _Device(this.backend);

  final MemoryBackend backend;
  final appStore = MemoryKeyValueStore();
  final syncStore = MemoryKeyValueStore();
  final auth = FakeAuthService();
  final pushAdapter = MemoryPushMessagingAdapter(
    initialToken: 'fcm_tok',
    initialPermission: false,
    grantOnRequest: true,
  );
  late final FamilyHubState state = FamilyHubState(storage: appStore);
  final remotes = <_HangingRemote>[];
  late CloudServices cloud;

  Future<void> build() async {
    cloud = await buildCloudServicesWith(
      state: state,
      appStore: appStore,
      syncStore: syncStore,
      auth: auth,
      remoteFactory: (id) {
        final r = _HangingRemote(MemoryRemoteStore.client(backend, id));
        remotes.add(r);
        return r;
      },
      pushAdapter: pushAdapter,
    );
  }

  set hang(bool v) {
    for (final r in remotes) {
      r.hang = v;
    }
  }

  void release() {
    for (final r in remotes) {
      r.release();
    }
  }

  int get hungCalls => remotes.fold(0, (s, r) => s + r.hungCalls);

  Future<void> dispose() async {
    release();
    await cloud.push?.dispose();
    await cloud.clanSync?.stop();
    await cloud.sync.stop();
    await pushAdapter.dispose();
    state.dispose();
  }
}

HouseholdTask _task(String id) =>
    HouseholdTask(id: id, title: 'Việc $id', assignee: '', dueDate: '');

/// Một nhịp: cho việc thật (nếu có) chạy, rồi tua thời gian giả [step].
Future<void> _tick(WidgetTester t, Duration step) async {
  await t.runAsync(() => Future<void>.delayed(Duration.zero));
  await t.pump(step);
}

/// Chờ [body] xong, tua thời gian giả từng chút. Mọi hẹn giờ đều tạo trong
/// vùng thời gian giả để đo được "bao lâu".
Future<T> _await<T>(WidgetTester t, Future<T> Function() body) async {
  var done = false;
  late T value;
  Object? error;
  body().then((v) {
    value = v;
    done = true;
  }, onError: (Object e) {
    error = e;
    done = true;
  });
  for (var i = 0; i < 200 && !done; i++) {
    await _tick(t, const Duration(milliseconds: 50));
  }
  if (!done) fail('Chờ quá lâu');
  if (error != null) throw error!;
  return value;
}

/// Gọi đăng xuất trong thời gian giả, tua từng bước nhỏ; trả thời gian đã
/// chờ. Bước phải nhỏ: việc chạy bằng thời gian thật (mã hoá Két...) cần vài
/// nhịp, mỗi nhịp lại tua thêm một bước, máy CI chậm thì nhịp nhiều hơn.
Future<Duration> _signOutTimed(WidgetTester t, CloudServices cloud,
    {Duration max = const Duration(seconds: 120)}) async {
  var done = false;
  Object? error;
  cloud.signOutAndClear().then((_) => done = true, onError: (Object e) {
    error = e;
    done = true;
  });
  const step = Duration(milliseconds: 50);
  var waited = Duration.zero;
  await _tick(t, Duration.zero);
  while (!done && waited < max) {
    await _tick(t, step);
    waited += step;
  }
  if (!done) fail('Đăng xuất chưa xong sau ${max.inSeconds} giây.');
  if (error != null) throw error!;
  return waited;
}

/// Nhà + họ trên server, đã đăng ký máy nhận thông báo, có việc chưa gửi.
Future<_Device> _signedInWithPendingWork(WidgetTester t) async {
  final d = _Device(MemoryBackend());
  await _await(t, () async {
    await d.build();
    final u = await d.auth.signInWithGoogle();
    d.state.completeOnboardingCreateNew(
      fullName: 'Phạm Lan',
      familyName: 'Nhà Lan',
    );
    await d.cloud.family.createFamily(u);
    d.state.createClan(name: 'Họ Phạm');
    await d.cloud.clan!.createClan(u);
    await d.cloud.push!.requestPermissionAndRegister(
      uid: u.uid,
      settings: d.state.appSettings,
    );
  });
  expect(d.state.isCloudBound, isTrue);
  expect(d.state.isClanCloudBound, isTrue);
  d.hang = true;
  d.state.addTask(_task('t_pending'));
  return d;
}

void main() {
  testWidgets(
      'máy chủ không trả lời: đăng xuất vẫn xong trong giới hạn và xoá sạch máy',
      (t) async {
    final d = await _signedInWithPendingWork(t);
    final waited = await _signOutTimed(t, d.cloud);

    // Có ít nhất một bước thật sự phải chờ mạng (gỡ máy nhận thông báo,
    // gửi nốt thay đổi), nên phép thử này đúng là kiểm đường "hết giờ".
    expect(d.hungCalls, greaterThan(0));
    // Các bước cần mạng chạy lần lượt: gỡ máy nhận thông báo, dòng họ, nhà.
    // Mỗi bước tối đa cloudSignOutStepLimit; không được treo mãi.
    expect(waited, lessThanOrEqualTo(cloudSignOutStepLimit * 4),
        reason: 'đã chờ ${waited.inMilliseconds} ms');
    expect(d.state.needsOnboarding, isTrue);
    expect(d.state.isAnyCloudBound, isFalse);
    expect(d.state.tasks.map((x) => x.id), isNot(contains('t_pending')));
    expect(await _await(t, () => d.appStore.readJson(FamilyHubState.storageKey)),
        isNull);

    await _await(t, d.dispose);
  });

  testWidgets(
      'mạng trả lời muộn sau khi đã đăng xuất: không làm sống lại dữ liệu cũ',
      (t) async {
    final d = await _signedInWithPendingWork(t);
    await _signOutTimed(t, d.cloud);
    expect(d.state.needsOnboarding, isTrue);

    // Mạng có lại: các lệnh đang treo chạy nốt.
    d.release();
    for (var i = 0; i < 30; i++) {
      await _tick(t, const Duration(seconds: 1));
    }

    expect(d.state.needsOnboarding, isTrue);
    expect(d.state.isAnyCloudBound, isFalse);
    expect(d.state.tasks, isEmpty);
    expect(await _await(t, () => d.appStore.readJson(FamilyHubState.storageKey)),
        isNull);

    await _await(t, d.dispose);
  });

  testWidgets(
      'lệnh treo của nhà cũ chạy nốt sau khi người khác tạo nhà mới: không lọt sang nhà mới',
      (t) async {
    final d = await _signedInWithPendingWork(t);
    final oldFid = d.state.cloudFamilyId!;
    await _signOutTimed(t, d.cloud);

    // Mạng trả lời lại cho lệnh mới, nhưng lệnh cũ vẫn đang treo.
    final oldGates = [for (final r in d.remotes) r.detachGate()];
    d.hang = false;

    late String newFid;
    await _await(t, () async {
      final u2 = await d.auth.signInWithGoogle();
      d.state.completeOnboardingCreateNew(
        fullName: 'Trần Minh',
        familyName: 'Nhà Minh',
      );
      await d.cloud.family.createFamily(u2);
      newFid = d.state.cloudFamilyId!;
    });
    expect(newFid, isNot(oldFid));

    // Giờ lệnh cũ mới chạy nốt.
    for (final g in oldGates) {
      if (!g.isCompleted) g.complete();
    }
    for (var i = 0; i < 30; i++) {
      await _tick(t, const Duration(seconds: 1));
    }
    await _await(t, () => d.cloud.sync.flush());

    final check = MemoryRemoteStore.client(d.backend, 'check');
    final newTasks =
        await _await(t, () => check.fetchAll('families/$newFid/tasks'));
    expect(newTasks.keys, isNot(contains('t_pending')));
    expect(d.state.tasks.map((x) => x.id), isNot(contains('t_pending')));

    await _await(t, d.dispose);
  });
}
