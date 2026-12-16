import 'dart:async';
import 'dart:typed_data';

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/media/cloud_media_service.dart';
import 'package:family_hub/core/media/media_compress_service.dart';
import 'package:family_hub/core/media/media_local_cache.dart';
import 'package:family_hub/core/media/media_refs.dart';
import 'package:family_hub/core/media/media_upload_queue.dart';
import 'package:family_hub/core/media/memory_storage_backend.dart';
import 'package:family_hub/core/media/storage_backend.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/widgets/hub_remote_image.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:family_hub/main.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

Uint8List _makeSamplePng({int width = 120, int height = 80, int red = 220}) {
  final image = img.Image(width: width, height: height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      image.setPixelRgb(x, y, red, 120, 40);
    }
  }
  return Uint8List.fromList(img.encodePng(image));
}

class _CountingStorageBackend implements StorageBackend {
  _CountingStorageBackend(this.inner);

  final MemoryStorageBackend inner;
  StorageBackendException? nextGetError;

  @override
  Future<void> putBytes(
    String path,
    Uint8List bytes, {
    required String contentType,
  }) =>
      inner.putBytes(path, bytes, contentType: contentType);

  @override
  Future<Uint8List?> getBytes(
    String path, {
    int maxBytes = 15 * 1024 * 1024,
  }) async {
    final err = nextGetError;
    if (err != null) {
      nextGetError = null;
      throw err;
    }
    return inner.getBytes(path, maxBytes: maxBytes);
  }

  @override
  Future<void> delete(String path) => inner.delete(path);

  @override
  Future<void> copy(String fromPath, String toPath) =>
      inner.copy(fromPath, toPath);
}

class _SlowStorageBackend implements StorageBackend {
  _SlowStorageBackend(this.inner, {this.getGate});

  final MemoryStorageBackend inner;
  final Completer<void> gate = Completer<void>();
  final Completer<void>? getGate;
  Completer<void>? putStarted;
  Completer<void>? getStarted;

  @override
  Future<void> putBytes(
    String path,
    Uint8List bytes, {
    required String contentType,
  }) async {
    if (putStarted != null && !putStarted!.isCompleted) {
      putStarted!.complete();
    }
    await gate.future;
    await inner.putBytes(path, bytes, contentType: contentType);
  }

  @override
  Future<Uint8List?> getBytes(
    String path, {
    int maxBytes = 15 * 1024 * 1024,
  }) async {
    if (getStarted != null && !getStarted!.isCompleted) {
      getStarted!.complete();
    }
    if (getGate != null) {
      await getGate!.future;
    }
    return inner.getBytes(path, maxBytes: maxBytes);
  }

  @override
  Future<void> delete(String path) => inner.delete(path);

  @override
  Future<void> copy(String fromPath, String toPath) =>
      inner.copy(fromPath, toPath);
}

Future<void> _settle(WidgetTester t, {bool Function()? until}) async {
  for (var i = 0; i < 60 && !(until?.call() ?? false); i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 50));
  }
  await t.pumpAndSettle();
}

Future<T> _awaitFuture<T>(WidgetTester t, Future<T> future) async {
  var done = false;
  late T value;
  Object? error;
  future.then((v) {
    value = v;
    done = true;
  }, onError: (Object e) {
    error = e;
    done = true;
  });
  await _settle(t, until: () => done);
  if (!done) fail('Chờ quá lâu');
  if (error != null) throw error!;
  return value;
}

class _RulesTrackingRemote implements RemoteStore {
  _RulesTrackingRemote(
    this._inner, {
    required this.onUpsert,
  });

  final MemoryRemoteStore _inner;
  final void Function(UpsertOp op) onUpsert;

  bool get offline => _inner.offline;
  set offline(bool value) => _inner.offline = value;

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) async {
    await _inner.apply(ops, deviceId: deviceId);
    for (final op in ops) {
      if (op is UpsertOp) onUpsert(op);
    }
  }

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) =>
      _inner.watch(collectionPath, filter: filter);

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String collectionPath, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) =>
      _inner.fetchAll(
        collectionPath,
        serverOnly: serverOnly,
        filter: filter,
      );

  @override
  Future<Map<String, dynamic>?> getDoc(String collectionPath, String id) =>
      _inner.getDoc(collectionPath, id);
}

void main() {
  group('CloudMediaService', () {
    test(
      'stageImage khi đã gắn cloud và mất mạng lưu cache theo storage:... ref và trả storage:... ref ngay, khi có mạng flushQueue đẩy lên StorageBackend',
      () async {
        final store = MemoryKeyValueStore();
        final cache = MemoryMediaLocalCache();
        final queue = MediaUploadQueue(store: store);
        final storage = MemoryStorageBackend()..offline = true;
        final service = CloudMediaService(
          storage: storage,
          cache: cache,
          queue: queue,
        );

        final rawPng = _makeSamplePng(width: 2400, height: 1200);
        final ref = await service.stageImage(
          rawBytes: rawPng,
          spaceScope: 'family',
          spaceId: 'fam_1',
          category: 'heritage',
          recordId: 'her_1',
          fieldName: 'imagePaths',
        );

        expect(isStorageRef(ref), isTrue);
        final storagePath = extractStoragePath(ref);
        expect(
          storagePath,
          startsWith('families/fam_1/media/heritage/her_1/'),
        );
        expect(storagePath, endsWith('.jpg'));

        // Đã lưu bản nén vào cache local theo khoá storagePath để xem offline ngay.
        final cached = await cache.readBytes(storagePath);
        expect(cached, isNotNull);
        expect(cached!, isNotEmpty);
        final decoded = img.decodeJpg(cached);
        expect(decoded, isNotNull);
        expect(decoded!.width, 1600);
        expect(decoded.height, 800);

        // Chưa lên server vì mất mạng, vẫn nằm trong hàng đợi.
        expect(storage.contains(storagePath), isFalse);
        final pendingOffline = await queue.pending();
        expect(pendingOffline, hasLength(1));
        expect(pendingOffline.single.storagePath, storagePath);
        expect(await service.resolveBytes(ref), cached);

        // Có mạng lại -> flushQueue đẩy lên StorageBackend và dọn hàng đợi.
        storage.offline = false;
        final uploadedCallbacks = <String>[];
        final uploaded = await service.flushQueue(
          onItemUploaded: (_, storageRef) => uploadedCallbacks.add(storageRef),
        );
        expect(uploaded, 1);
        expect(uploadedCallbacks, [ref]);
        expect(await queue.pending(), isEmpty);
        expect(storage.contains(storagePath), isTrue);
        expect(storage.contentTypeOf(storagePath), 'image/jpeg');
        expect(await storage.getBytes(storagePath), cached);
      },
    );

    test(
      'stageImage khi chưa gắn cloud (spaceId == null) trả local_media ref; chế độ Dùng thử isExploreMode không bao giờ xếp hàng hay tải lên StorageBackend',
      () async {
        final store = MemoryKeyValueStore();
        final cache = MemoryMediaLocalCache();
        final queue = MediaUploadQueue(store: store);
        final storage = MemoryStorageBackend();
        final service = CloudMediaService(
          storage: storage,
          cache: cache,
          queue: queue,
        );

        final rawPng = _makeSamplePng(width: 400, height: 300);

        // 1. Chưa gắn cloud (spaceId == null)
        final localRef = await service.stageImage(
          rawBytes: rawPng,
          spaceScope: 'family',
          spaceId: null,
          category: 'appliances',
          recordId: 'app_1',
          fieldName: 'photos',
        );
        expect(isLocalCacheRef(localRef), isTrue);
        expect(await queue.pending(), isEmpty);
        expect(storage.putCalls, 0);
        final localId = extractLocalCacheId(localRef);
        expect(await cache.readBytes(localId), isNotNull);
        expect(await service.resolveBytes(localRef), isNotNull);

        // 2. Chế độ Dùng thử (isExploreMode == true), kể cả khi truyền spaceId
        final exploreRef = await service.stageImage(
          rawBytes: rawPng,
          spaceScope: 'clan',
          spaceId: 'clan_demo',
          category: 'genealogy',
          recordId: 'm_demo',
          fieldName: 'portraitPath',
          isExploreMode: true,
        );
        expect(isLocalCacheRef(exploreRef), isTrue);
        expect(await queue.pending(), isEmpty);
        expect(storage.putCalls, 0);
        expect(storage.paths, isEmpty);
        expect(await service.resolveBytes(exploreRef), isNotNull);

        // copyOrReuploadRef ở chế độ Dùng thử cũng tuyệt đối không xếp hàng/upload.
        final exploreCopied = await service.copyOrReuploadRef(
          localRef,
          targetSpaceScope: 'family',
          targetSpaceId: 'fam_demo',
          targetCategory: 'heritage',
          targetRecordId: 'her_demo',
          isExploreMode: true,
        );
        expect(isLocalCacheRef(exploreCopied), isTrue);
        expect(await queue.pending(), isEmpty);
        expect(storage.putCalls, 0);
      },
    );

    testWidgets(
      'flushQueue giữ lại task genealogy khi gặp unauthorized và đẩy thành công sau khi clanSync chuyển sang SyncStatus.synced',
      (t) async {
        final backend = MemoryBackend();
        final appStore = MemoryKeyValueStore();
        final syncStore = MemoryKeyValueStore();
        final cache = MemoryMediaLocalCache();
        final auth = FakeAuthService();
        final state = FamilyHubState(storage: appStore);
        state.completeOnboardingCreateNew(
          fullName: 'Nguyễn An',
          familyName: 'Nhà An',
        );
        state.createClan(name: 'Họ Nguyễn');

        final user = await _awaitFuture(t, auth.signInWithGoogle());
        final remotes = <_RulesTrackingRemote>[];
        var clanPersonExistsOnServer = false;

        final storage = MemoryStorageBackend(
          shouldRejectUnauthorized: (path, op) =>
              op == 'put' &&
              path.contains('/media/genealogy/gp_new/') &&
              !clanPersonExistsOnServer,
        );

        final cloud = await _awaitFuture(
          t,
          buildCloudServicesWith(
            state: state,
            appStore: appStore,
            syncStore: syncStore,
            auth: auth,
            storageBackend: storage,
            mediaCache: cache,
            remoteFactory: (deviceId) {
              final wrapper = _RulesTrackingRemote(
                MemoryRemoteStore.client(backend, deviceId),
                onUpsert: (op) {
                  if (op.path.endsWith('/clanPersons') && op.id == 'gp_new') {
                    clanPersonExistsOnServer = true;
                  }
                },
              );
              remotes.add(wrapper);
              return wrapper;
            },
          ),
        );

        final cid = await _awaitFuture(t, cloud.clan!.createClan(user));
        final media = cloud.media!;
        final rawPng = _makeSamplePng(width: 600, height: 600);

        // Khởi động FamilyHubApp trước, khi mất mạng thêm gp_new và chụp ảnh chân dung -> chưa lên server nên gặp unauthorized.
        await t.binding.setSurfaceSize(const Size(800, 1600));
        addTearDown(() => t.binding.setSurfaceSize(null));
        await t.pumpWidget(
          FamilyHubApp(initialState: state, cloud: cloud),
        );
        await _settle(
          t,
          until: () => cloud.clanSync!.status.value == SyncStatus.synced,
        );

        for (final r in remotes) {
          r.offline = true;
        }
        state.genealogy.addMember(
          ClanMember(
            id: 'gp_new',
            name: 'Nguyễn Minh',
            relation: 'Con trai',
            branch: 'Chi 1',
            generation: 4,
            parentId: state.myPersonId,
          ),
        );
        await _awaitFuture(t, cloud.clanSync!.flush());
        expect(clanPersonExistsOnServer, isFalse);
        expect(
          cloud.clanSync!.status.value,
          anyOf(SyncStatus.offline, SyncStatus.error),
        );

        final portraitRef = await _awaitFuture(
          t,
          media.stageImage(
            rawBytes: rawPng,
            spaceScope: 'clan',
            spaceId: cid,
            category: 'genealogy',
            recordId: 'gp_new',
            fieldName: 'portraitPath',
            maxLongEdge: MediaCompressService.avatarMaxLongEdge,
          ),
        );
        expect(isStorageRef(portraitRef), isTrue);
        final storagePath = extractStoragePath(portraitRef);

        // Storage từ chối vì clanPersons/gp_new chưa tồn tại trên Firestore -> giữ nguyên task và tăng attemptCount.
        final firstFlush = await _awaitFuture(t, media.flushQueue());
        expect(firstFlush, 0);
        final pendingAfterUnauthorized = await _awaitFuture(
          t,
          media.queue.pending(),
        );
        expect(pendingAfterUnauthorized, hasLength(1));
        expect(
          pendingAfterUnauthorized.single.attemptCount,
          greaterThanOrEqualTo(2),
        );
        expect(storage.contains(storagePath), isFalse);

        // Có mạng lại -> clanSync đẩy gp_new lên Firestore và chuyển sang SyncStatus.synced
        // -> listener trong FamilyHubApp tự gọi media.flushQueue() đẩy bù ảnh thành công.
        for (final r in remotes) {
          r.offline = false;
        }
        await _awaitFuture(t, cloud.clanSync!.flush());
        await _settle(
          t,
          until: () =>
              clanPersonExistsOnServer &&
              cloud.clanSync!.status.value == SyncStatus.synced &&
              storage.contains(storagePath),
        );

        expect(clanPersonExistsOnServer, isTrue);
        expect(storage.contains(storagePath), isTrue);
        expect(await _awaitFuture(t, media.queue.pending()), isEmpty);

        // Gỡ FamilyHubApp -> dispose() gỡ listener và dừng sync cleanly.
        await t.pumpWidget(const SizedBox.shrink());
        await _settle(t);
        expect(cloud.clanSync!.status.value, SyncStatus.off);

        // Sau dispose, thêm task mới và đổi status không được gọi flushQueue nữa.
        storage.offline = true;
        await _awaitFuture(
          t,
          media.stageImage(
            rawBytes: rawPng,
            spaceScope: 'clan',
            spaceId: cid,
            category: 'genealogy',
            recordId: 'gp_after_dispose',
            fieldName: 'portraitPath',
          ),
        );
        storage.offline = false;
        final putsAfterStage = storage.putCalls;
        await _awaitFuture(t, cloud.clanSync!.startSpace(cid));
        await _settle(
          t,
          until: () => cloud.clanSync!.status.value == SyncStatus.synced,
        );
        expect(storage.putCalls, putsAfterStage);
        await _awaitFuture(t, cloud.clanSync!.stop());
        await _awaitFuture(t, cloud.sync.stop());
        await _awaitFuture(t, state.flushPersistence());
        state.dispose();
      },
    );

    testWidgets(
      'HubRemoteImage hiển thị ảnh từ MemoryStorageBackend hoặc cache offline khi truyền storage:... ref và hiện fallback khi null/lỗi',
      (t) async {
        final store = MemoryKeyValueStore();
        final cache = MemoryMediaLocalCache();
        final queue = MediaUploadQueue(store: store);
        final innerStorage = MemoryStorageBackend();
        final storage = _CountingStorageBackend(innerStorage);
        final service = CloudMediaService(
          storage: storage,
          cache: cache,
          queue: queue,
        );

        final compressed = await _awaitFuture(
          t,
          const MediaCompressService().compress(_makeSamplePng(width: 80, height: 80)),
        );
        const remotePath = 'families/f1/media/heritage/h1/photo_1.jpg';
        await innerStorage.putBytes(
          remotePath,
          compressed.bytes,
          contentType: 'image/jpeg',
        );

        const offlinePath = 'families/f1/media/heritage/h2/offline_only.jpg';
        await cache.writeBytes(offlinePath, compressed.bytes);

        // 1. Null / rỗng -> hiện fallback
        await t.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: HubRemoteImage(
              pathOrRef: null,
              media: service,
              fallback: const Text('NO_IMAGE'),
            ),
          ),
        );
        expect(find.text('NO_IMAGE'), findsOneWidget);
        expect(find.byType(Image), findsNothing);

        // 2. Tham chiếu bị lỗi not-found -> hiện fallback an toàn
        storage.nextGetError = const StorageNotFoundException('missing');
        await t.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: HubRemoteImage(
              pathOrRef: 'storage:families/f1/media/heritage/missing/x.jpg',
              media: service,
              fallback: const Text('ERR_IMAGE'),
            ),
          ),
        );
        await _settle(t);
        expect(find.text('ERR_IMAGE'), findsOneWidget);
        expect(find.byType(Image), findsNothing);

        // 3. Tham chiếu có trên MemoryStorageBackend (lấy qua CloudScope) -> tải về, cache và hiển thị Image
        final appStore = MemoryKeyValueStore();
        final syncStore = MemoryKeyValueStore();
        final state = FamilyHubState(storage: appStore);
        addTearDown(state.dispose);
        final backend = MemoryBackend();
        final cloud = await _awaitFuture(
          t,
          buildCloudServicesWith(
            state: state,
            appStore: appStore,
            syncStore: syncStore,
            auth: FakeAuthService(),
            media: service,
            remoteFactory: (id) => MemoryRemoteStore.client(backend, id),
          ),
        );

        await t.pumpWidget(
          CloudScope(
            services: cloud,
            child: const Directionality(
              textDirection: TextDirection.ltr,
              child: HubRemoteImage(
                pathOrRef: 'storage:$remotePath',
                width: 64,
                height: 64,
                fallback: Text('FALLBACK_REMOTE'),
              ),
            ),
          ),
        );
        await _settle(t);
        expect(find.byType(Image), findsOneWidget);
        expect(find.text('FALLBACK_REMOTE'), findsNothing);
        expect(await _awaitFuture(t, cache.readBytes(remotePath)), compressed.bytes);

        // 4. Lần render tiếp theo đọc đồng bộ từ memory cache, không nháy fallback và không gọi StorageBackend thêm
        final getsBefore = innerStorage.getCalls;
        await t.pumpWidget(
          CloudScope(
            services: cloud,
            child: const Directionality(
              textDirection: TextDirection.ltr,
              child: HubRemoteImage(
                key: ValueKey('sync_hit'),
                pathOrRef: 'storage:$remotePath',
                fallback: Text('SHOULD_NOT_FLASH'),
              ),
            ),
          ),
        );
        // Ngay ở frame đầu tiên đã có Image, không hiện fallback.
        expect(find.byType(Image), findsOneWidget);
        expect(find.text('SHOULD_NOT_FLASH'), findsNothing);
        expect(innerStorage.getCalls, getsBefore);

        // 5. Cache offline (chưa từng tải từ Storage) vẫn hiển thị bình thường kể cả khi mất mạng
        innerStorage.offline = true;
        await t.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: HubRemoteImage(
              pathOrRef: 'storage:$offlinePath',
              media: service,
              fallback: const Text('FALLBACK_OFFLINE'),
            ),
          ),
        );
        await _settle(t);
        expect(find.byType(Image), findsOneWidget);
        expect(find.text('FALLBACK_OFFLINE'), findsNothing);
      },
    );

    test(
      'ScholarshipAward.copyWith(clearPhoto: true), resubmitScholarship(photoPath: null) xoá sạch ảnh cũ và replaceMediaRef cập nhật đúng ref',
      () async {
        final store = MemoryKeyValueStore();
        final state = FamilyHubState(storage: store);
        addTearDown(state.dispose);
        state.completeOnboardingCreateNew(
          fullName: 'Nguyễn An',
          familyName: 'Nhà An',
        );
        state.createClan(name: 'Họ Nguyễn');

        // 1. ScholarshipAward.copyWith(clearPhoto: true)
        const award = ScholarshipAward(
          id: 'aw_1',
          studentName: 'Nguyễn Minh',
          achievement: 'Giải Nhất Toán',
          schoolYear: '2025–2026',
          rewardAmount: 500000,
          photoPath: 'storage:clans/c1/media/scholarship/aw_1/a.jpg',
        );
        final keptAward = award.copyWith(rewardAmount: 600000);
        expect(
          keptAward.photoPath,
          'storage:clans/c1/media/scholarship/aw_1/a.jpg',
        );
        final clearedAward = award.copyWith(clearPhoto: true);
        expect(clearedAward.photoPath, isNull);

        // 2. resubmitScholarship(photoPath: null) xoá sạch ảnh cũ
        state.openScholarshipRoundForTest();
        final sub = state.submitScholarship(
          studentName: 'Nguyễn Minh',
          achievement: 'Học sinh giỏi',
          category: 'hsg_tinh',
          photoPath: 'local_media:old_sub_photo',
        );
        expect(sub, isNotNull);
        expect(sub!.photoPath, 'local_media:old_sub_photo');
        expect(
          state.reviewScholarship(sub.id, approve: false, note: 'Chụp lại ảnh'),
          isTrue,
        );
        expect(
          state.resubmitScholarship(
            sub.id,
            achievement: 'Học sinh giỏi (đã sửa)',
            category: 'hsg_tinh',
            photoPath: null,
          ),
          isTrue,
        );
        final resubmitted =
            state.scholarshipSubmissions.firstWhere((x) => x.id == sub.id);
        expect(resubmitted.status, 'pending');
        expect(resubmitted.photoPath, isNull);

        // 3. replaceMediaRef cập nhật qua toàn bộ các model chứa ảnh + notifyListeners + persist
        const oldRef = 'local_media:m_local_1';
        const newRef = 'storage:families/f1/media/shared/rec/m_local_1.jpg';
        const untouchedRef = 'local_media:m_other';

        final egoId = state.myPersonId;
        final me = state.genealogy.findMember(egoId)!;
        state.genealogy.updateMember(
          me.copyWith(
            portraitPath: oldRef,
            burialPhotoPath: oldRef,
          ),
        );
        state.addHeritageArticle(
          const HeritageArticle(
            id: 'her_1',
            title: 'Gia phong',
            category: 'Gia phong',
            author: 'An',
            summary: 'Tóm tắt',
            content: 'Nội dung',
            updatedAt: '06/12/2026',
            imagePath: oldRef,
            imagePaths: [oldRef, untouchedRef],
            spaceOwner: AppSpace.family,
          ),
        );
        state.saveAppliance(
          const HomeAppliance(
            id: 'app_1',
            name: 'Điều hoà',
            photos: [oldRef, untouchedRef],
          ),
        );
        state.saveMedicalVisit(
          const MedicalVisit(
            id: 'mv_1',
            personId: 'p_1',
            personName: 'An',
            date: '06/12/2026',
            prescriptionPhoto: oldRef,
          ),
        );
        state.saveTermResult(
          const TermResult(
            id: 'tr_1',
            personId: 'p_1',
            schoolYear: '2025–2026',
            term: 'Học kỳ I',
            photoPath: oldRef,
          ),
        );
        final sub2 = state.submitScholarship(
          studentName: 'Bé Bắp',
          achievement: 'Vở sạch chữ đẹp',
          category: 'khac',
          photoPath: oldRef,
        )!;
        state.addScholarshipAward(
          const ScholarshipAward(
            id: 'aw_replace',
            studentName: 'Bé Bắp',
            achievement: 'Vở sạch chữ đẹp',
            schoolYear: '2025–2026',
            rewardAmount: 200000,
            photoPath: oldRef,
          ),
        );
        state.createFundCampaign(
          title: 'Quỹ họ',
          goal: 1000000,
        );
        final campaignId = state.fundCampaigns.first.id;
        final fundEntry = state.recordFundExpense(
          campaignId: campaignId,
          title: 'In bằng khen',
          amount: 100000,
          receiptPath: oldRef,
        )!;

        var notifyCount = 0;
        var localChangeCount = 0;
        state.addListener(() => notifyCount++);
        final localSub = state.localChanges.listen((_) => localChangeCount++);
        addTearDown(localSub.cancel);

        final changed = state.replaceMediaRef(oldRef, newRef);
        expect(changed, isTrue);
        expect(notifyCount, 1);
        await Future<void>.delayed(Duration.zero);
        expect(localChangeCount, 1);

        final updatedMember = state.genealogy.findMember(egoId)!;
        expect(updatedMember.portraitPath, newRef);
        expect(updatedMember.burialPhotoPath, newRef);

        final updatedHeritage =
            state.heritageArticles.firstWhere((a) => a.id == 'her_1');
        expect(updatedHeritage.imagePath, newRef);
        expect(updatedHeritage.imagePaths, [newRef, untouchedRef]);

        final updatedAppliance = state.applianceById('app_1')!;
        expect(updatedAppliance.photos, [newRef, untouchedRef]);

        final updatedVisit =
            state.medicalVisits.firstWhere((v) => v.id == 'mv_1');
        expect(updatedVisit.prescriptionPhoto, newRef);

        final updatedTerm = state.termResultsFor('p_1').single;
        expect(updatedTerm.photoPath, newRef);

        final updatedSub =
            state.scholarshipSubmissions.firstWhere((s) => s.id == sub2.id);
        expect(updatedSub.photoPath, newRef);

        final updatedAward =
            state.scholarshipAwards.firstWhere((a) => a.id == 'aw_replace');
        expect(updatedAward.photoPath, newRef);

        final updatedEntry = state.fundEntryById(fundEntry.id)!;
        expect(updatedEntry.receiptPath, newRef);

        // Xác nhận đã lưu xuống storage.
        final saved = await store.readJson(FamilyHubState.storageKey);
        expect(saved, isNotNull);

        // Gọi lại với ref không tồn tại -> không đổi gì, không notifyListeners.
        final notifyBefore = notifyCount;
        expect(state.replaceMediaRef('local_media:missing', newRef), isFalse);
        expect(notifyCount, notifyBefore);
      },
    );

    test(
      'flushQueue chống chạy chồng đồng thời, resolveBytes đọc cache/tải/bắt lỗi, copyOrReuploadRef và clearLocalCacheForSpace hoạt động đúng',
      () async {
        final store = MemoryKeyValueStore();
        final cache = MemoryMediaLocalCache();
        final queue = MediaUploadQueue(store: store);
        final innerStorage = MemoryStorageBackend();
        final slowStorage = _SlowStorageBackend(innerStorage);
        final slowService = CloudMediaService(
          storage: slowStorage,
          cache: cache,
          queue: queue,
          now: () => DateTime.utc(2026, 12, 6, 9),
        );

        final rawPng = _makeSamplePng(width: 200, height: 150);
        // Xếp hàng 1 task thủ công để kiểm tra chạy chồng flushQueue()
        const queuedPath = 'families/f1/media/heritage/r1/m_sync.jpg';
        final compressed =
            await const MediaCompressService().compress(rawPng);
        await cache.writeBytes(queuedPath, compressed.bytes);
        await queue.enqueue(
          const MediaUploadTask(
            mediaId: 'm_sync',
            spaceScope: 'family',
            spaceId: 'f1',
            storagePath: queuedPath,
            recordCollection: 'heritage',
            recordId: 'r1',
            fieldName: 'imagePaths',
            createdAtIso: '2026-12-06T07:00:00.000Z',
          ),
        );

        final f1 = slowService.flushQueue();
        final f2 = slowService.flushQueue();
        slowStorage.gate.complete();
        final results = await Future.wait([f1, f2]);

        expect(results, [1, 1]);
        expect(innerStorage.putCalls, 1);
        expect(await queue.pending(), isEmpty);

        // copyOrReuploadRef từ local_media sang storage
        final fastService = CloudMediaService(
          storage: innerStorage,
          cache: cache,
          queue: queue,
        );
        final localRef = await fastService.stageImage(
          rawBytes: rawPng,
          spaceScope: 'family',
          spaceId: null,
          category: 'medical',
          recordId: 'mv_1',
          fieldName: 'prescriptionPhoto',
        );
        final promotedRef = await fastService.copyOrReuploadRef(
          localRef,
          targetSpaceScope: 'family',
          targetSpaceId: 'f1',
          targetCategory: 'medical',
          targetRecordId: 'mv_1',
          fieldName: 'prescriptionPhoto',
        );
        expect(isStorageRef(promotedRef), isTrue);
        expect(
          extractStoragePath(promotedRef),
          startsWith('families/f1/media/medical/mv_1/'),
        );
        expect(innerStorage.contains(extractStoragePath(promotedRef)), isTrue);

        // copyOrReuploadRef từ storage sang record/space mới (vd submission -> award)
        final copiedAwardRef = await fastService.copyOrReuploadRef(
          promotedRef,
          targetSpaceScope: 'clan',
          targetSpaceId: 'c1',
          targetCategory: 'scholarship',
          targetRecordId: 'aw_1',
        );
        expect(isStorageRef(copiedAwardRef), isTrue);
        expect(
          extractStoragePath(copiedAwardRef),
          startsWith('clans/c1/media/scholarship/aw_1/'),
        );
        expect(
          innerStorage.contains(extractStoragePath(copiedAwardRef)),
          isTrue,
        );

        // resolveBytes trả null an toàn với null/rỗng/not-found/offline
        expect(await fastService.resolveBytes(null), isNull);
        expect(await fastService.resolveBytes('   '), isNull);
        expect(await fastService.resolveBytes('/tmp/plain_path.jpg'), isNull);

        innerStorage.offline = true;
        expect(
          await fastService.resolveBytes(
            'storage:families/f1/media/heritage/uncached/a.jpg',
          ),
          isNull,
        );
        innerStorage.offline = false;

        // clearLocalCacheForSpace chỉ xoá của scope được chỉ định
        innerStorage.offline = true;
        final fam2Ref = await fastService.stageImage(
          rawBytes: rawPng,
          spaceScope: 'family',
          spaceId: 'f2',
          category: 'heritage',
          recordId: 'h2',
          fieldName: 'imagePath',
        );
        final fam1QueuedRef = await fastService.stageImage(
          rawBytes: rawPng,
          spaceScope: 'family',
          spaceId: 'f1',
          category: 'heritage',
          recordId: 'h1',
          fieldName: 'imagePath',
        );
        await fastService.clearLocalCacheForSpace('family', 'f1');

        expect(
          await cache.readBytes(extractStoragePath(fam1QueuedRef)),
          isNull,
        );
        expect(fastService.peekMemoryCache(fam1QueuedRef), isNull);
        expect(await queue.pendingForScope('family', 'f1'), isEmpty);

        expect(await cache.readBytes(extractStoragePath(fam2Ref)), isNotNull);
        expect(fastService.peekMemoryCache(fam2Ref), isNotNull);
        expect(await queue.pendingForScope('family', 'f2'), hasLength(1));
      },
    );

    test(
      '[T3] clearLocalCacheForSpace và clearAll tăng _epoch để upload/download đang bay không ghi ngược bytes vào cache cục bộ',
      () async {
        // 1. Upload đang bay khi clearLocalCacheForSpace chạy:
        //    giả lập trường hợp trước lúc putBytes kết thúc cache đĩa đã trống (hoặc bị dọn),
        //    sau khi clearLocalCacheForSpace xong mới hoàn tất _storage.putBytes -> KHÔNG được ghi lại cache.
        final store = MemoryKeyValueStore();
        final cache = MemoryMediaLocalCache();
        final queue = MediaUploadQueue(store: store);
        final innerStorage = MemoryStorageBackend();
        final slowStorage = _SlowStorageBackend(
          innerStorage,
          getGate: Completer<void>(),
        );
        slowStorage.putStarted = Completer<void>();
        final service = CloudMediaService(
          storage: slowStorage,
          cache: cache,
          queue: queue,
          now: () => DateTime.utc(2026, 12, 6, 9),
        );

        final rawPng = _makeSamplePng(width: 100, height: 80);
        final compressed = await const MediaCompressService().compress(rawPng);
        const uploadPath = 'families/f_race/media/heritage/h1/m_upload.jpg';
        await cache.writeBytes(uploadPath, compressed.bytes);
        await queue.enqueue(
          const MediaUploadTask(
            mediaId: 'm_upload',
            spaceScope: 'family',
            spaceId: 'f_race',
            storagePath: uploadPath,
            recordCollection: 'heritage',
            recordId: 'h1',
            fieldName: 'imagePaths',
            createdAtIso: '2026-12-06T08:00:00.000Z',
          ),
        );

        final flushFuture = service.flushQueue();
        await slowStorage.putStarted!.future;
        await service.clearLocalCacheForSpace('family', 'f_race');
        slowStorage.gate.complete();
        await flushFuture;

        expect(await cache.readBytes(uploadPath), isNull);
        expect(service.peekMemoryCache(toStorageRef(uploadPath)), isNull);
        expect(await queue.pending(), isEmpty);

        // 2. Download đang bay khi clearAll() chạy -> hoàn tất getBytes không ghi ngược vào cache đĩa/RAM.
        const downloadPath = 'families/f_dl/media/heritage/h2/m_dl.jpg';
        await innerStorage.putBytes(
          downloadPath,
          compressed.bytes,
          contentType: 'image/jpeg',
        );
        slowStorage.getStarted = Completer<void>();
        final downloadFuture = service.resolveBytes(toStorageRef(downloadPath));
        await slowStorage.getStarted!.future;
        await service.clearAll();
        slowStorage.getGate!.complete();
        await downloadFuture;

        expect(await cache.readBytes(downloadPath), isNull);
        expect(service.peekMemoryCache(toStorageRef(downloadPath)), isNull);

        // 3. Download đang bay khi clearLocalCacheForSpace() chạy đúng không gian đó -> không ghi ngược cache.
        final getGate2 = Completer<void>();
        final slowStorage2 = _SlowStorageBackend(
          innerStorage,
          getGate: getGate2,
        )..getStarted = Completer<void>();
        final service2 = CloudMediaService(
          storage: slowStorage2,
          cache: cache,
          queue: queue,
        );
        const spaceDownloadPath = 'clans/c_race/media/heritage/h3/m_dl2.jpg';
        await innerStorage.putBytes(
          spaceDownloadPath,
          compressed.bytes,
          contentType: 'image/jpeg',
        );

        final downloadFuture2 =
            service2.resolveBytes(toStorageRef(spaceDownloadPath));
        await slowStorage2.getStarted!.future;
        await service2.clearLocalCacheForSpace('clan', 'c_race');
        getGate2.complete();
        await downloadFuture2;

        expect(await cache.readBytes(spaceDownloadPath), isNull);
        expect(service2.peekMemoryCache(toStorageRef(spaceDownloadPath)), isNull);
      },
    );
  });
}
