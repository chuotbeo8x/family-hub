import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:family_hub/core/media/media_compress_service.dart';
import 'package:family_hub/core/media/media_local_cache.dart';
import 'package:family_hub/core/media/media_local_cache_io.dart';
import 'package:family_hub/core/media/media_local_cache_web.dart';
import 'package:family_hub/core/media/media_refs.dart';
import 'package:family_hub/core/media/media_upload_queue.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// Tạo ảnh mẫu gần với ảnh chụp thật (chuyển sắc mượt kèm nhiễu cảm biến nhẹ
/// cố định seed) để đo tỷ lệ nén JPEG thực tế.
Uint8List _makePatternPng(int width, int height) {
  final image = img.Image(width: width, height: height);
  final rng = math.Random(42);
  for (var y = 0; y < height; y++) {
    final baseG = (y * 220) ~/ height + 16;
    for (var x = 0; x < width; x++) {
      final baseR = (x * 220) ~/ width + 16;
      final baseB = (((x + y) * 180) ~/ (width + height)) + 32;
      final noise = rng.nextInt(15) - 7;
      image.setPixelRgb(
        x,
        y,
        (baseR + noise).clamp(0, 255),
        (baseG + noise).clamp(0, 255),
        (baseB + noise).clamp(0, 255),
      );
    }
  }
  return Uint8List.fromList(img.encodePng(image, level: 1));
}

MediaUploadTask _sampleTask({
  required String mediaId,
  required String spaceScope,
  required String spaceId,
  String recordCollection = 'heritage',
  String recordId = 'rec_1',
  String fieldName = 'imagePaths',
  int attemptCount = 0,
}) {
  final root = spaceScope == 'clan' ? 'clans' : 'families';
  return MediaUploadTask(
    mediaId: mediaId,
    spaceScope: spaceScope,
    spaceId: spaceId,
    storagePath: '$root/$spaceId/media/$recordCollection/$recordId/$mediaId.jpg',
    recordCollection: recordCollection,
    recordId: recordId,
    fieldName: fieldName,
    attemptCount: attemptCount,
    createdAtIso: '2026-12-06T06:00:00.000Z',
  );
}

void main() {
  group('media_refs', () {
    test('nhận diện và chuyển đổi đúng tham chiếu Storage và local_media', () {
      const storagePath = 'families/f1/media/avatars/p1/avatar_1.jpg';
      final ref = toStorageRef(storagePath);

      expect(ref, 'storage:$storagePath');
      expect(toStorageRef(ref), ref);
      expect(toStorageRef('/$storagePath'), ref);
      expect(isStorageRef(ref), isTrue);
      expect(extractStoragePath(ref), storagePath);

      expect(isStorageRef(null), isFalse);
      expect(isStorageRef(''), isFalse);
      expect(isStorageRef('storage:'), isFalse);
      expect(isStorageRef('storage:   '), isFalse);
      expect(isStorageRef('/data/user/0/photo.jpg'), isFalse);
      expect(isStorageRef('local_media:m_1'), isFalse);
      expect(() => extractStoragePath('not_storage'), throwsArgumentError);
      expect(() => toStorageRef('   '), throwsArgumentError);

      final localRef = toLocalCacheRef('m_123');
      expect(localRef, 'local_media:m_123');
      expect(toLocalCacheRef(localRef), localRef);
      expect(isLocalCacheRef(localRef), isTrue);
      expect(extractLocalCacheId(localRef), 'm_123');

      expect(isLocalCacheRef(null), isFalse);
      expect(isLocalCacheRef(''), isFalse);
      expect(isLocalCacheRef('local_media:'), isFalse);
      expect(isLocalCacheRef('local_media:  '), isFalse);
      expect(isLocalCacheRef(ref), isFalse);
      expect(() => extractLocalCacheId('plain.jpg'), throwsArgumentError);
      expect(() => toLocalCacheRef(''), throwsArgumentError);
    });
  });

  group('MediaCompressService', () {
    const service = MediaCompressService();

    test(
      'nén ảnh 3000x2000 về cạnh dài tối đa 1600px, giữ đúng tỷ lệ, chất lượng ~80% và kích thước byte giảm mạnh',
      () async {
        final rawPng = _makePatternPng(3000, 2000);
        final compressed = await service.compress(rawPng);

        expect(compressed.width, 1600);
        expect(compressed.height, 1067);
        expect(compressed.bytes.length, lessThan(rawPng.length ~/ 3));

        // Xác nhận kết quả là JPEG hợp lệ có đúng kích thước đã báo cáo.
        final decoded = img.decodeJpg(compressed.bytes);
        expect(decoded, isNotNull);
        expect(decoded!.width, 1600);
        expect(decoded.height, 1067);

        // Kiểm tra chất lượng ~80% nhỏ hơn rõ rệt so với nén 98% cùng kích thước.
        final highQuality = await service.compress(rawPng, quality: 98);
        expect(compressed.bytes.length, lessThan(highQuality.bytes.length));
      },
    );

    test(
      'ảnh nhỏ hơn 1600px giữ nguyên kích thước; avatar nén về tối đa 512px',
      () async {
        final smallPng = _makePatternPng(800, 600);
        final kept = await service.compress(smallPng);
        expect(kept.width, 800);
        expect(kept.height, 600);
        final decodedKept = img.decodeJpg(kept.bytes);
        expect(decodedKept, isNotNull);
        expect(decodedKept!.width, 800);
        expect(decodedKept.height, 600);

        // Ảnh dọc cũng giảm theo cạnh dài nhất.
        final portraitPng = _makePatternPng(600, 1200);
        final avatarPortrait = await service.compress(
          portraitPng,
          maxLongEdge: 512,
        );
        expect(avatarPortrait.height, 512);
        expect(avatarPortrait.width, 256);

        // Ảnh ngang làm avatar giảm cạnh dài về 512px.
        final landscapePng = _makePatternPng(1000, 750);
        final avatarLandscape = await service.compress(
          landscapePng,
          maxLongEdge: 512,
        );
        expect(avatarLandscape.width, 512);
        expect(avatarLandscape.height, 384);

        // Byte lỗi hoặc rỗng phải ném FormatException rõ ràng.
        await expectLater(
          service.compress(Uint8List(0)),
          throwsA(isA<FormatException>()),
        );
        await expectLater(
          service.compress(Uint8List.fromList([0, 1, 2, 3, 4, 5])),
          throwsA(isA<FormatException>()),
        );
      },
    );
  });

  group('MediaUploadQueue', () {
    test(
      'MediaUploadQueue lưu bền vững qua khởi động lại store và xoá sạch theo scope khi rời nhà/rời họ',
      () async {
        final store = MemoryKeyValueStore();
        final queue1 = MediaUploadQueue(store: store);

        final fam1TaskA = _sampleTask(
          mediaId: 'm_f1_a',
          spaceScope: 'family',
          spaceId: 'f1',
          recordCollection: 'avatars',
          recordId: 'p1',
          fieldName: 'avatarPath',
        );
        final fam1TaskB = _sampleTask(
          mediaId: 'm_f1_b',
          spaceScope: 'family',
          spaceId: 'f1',
        );
        final fam2Task = _sampleTask(
          mediaId: 'm_f2_a',
          spaceScope: 'family',
          spaceId: 'f2',
        );
        final clanTask = _sampleTask(
          mediaId: 'm_c1_a',
          spaceScope: 'clan',
          spaceId: 'c1',
          recordCollection: 'genealogy',
          recordId: 'gp_1',
          fieldName: 'avatarPath',
        );

        await queue1.enqueue(fam1TaskA);
        await queue1.enqueue(fam1TaskA); // Trùng mediaId không tạo bản sao.
        await queue1.enqueue(fam1TaskB);
        await queue1.enqueue(fam2Task);
        await queue1.enqueue(clanTask);
        await queue1.incrementAttempt('m_f1_a');
        await queue1.markCompleted('m_f1_b');

        // Khởi tạo lại queue trên cùng store như sau khi mở lại ứng dụng.
        final queue2 = MediaUploadQueue(store: store);
        final restored = await queue2.pending();
        expect(restored.map((t) => t.mediaId).toList(), [
          'm_f1_a',
          'm_f2_a',
          'm_c1_a',
        ]);
        expect(restored.first.attemptCount, 1);
        expect(restored.first.storagePath, fam1TaskA.storagePath);
        expect(restored.first.fieldName, 'avatarPath');
        expect(
          (await queue2.pendingForScope('clan', 'c1'))
              .map((t) => t.mediaId)
              .toList(),
          ['m_c1_a'],
        );

        // Rời nhà f1: chỉ xoá tác vụ của family/f1, giữ nguyên family/f2 và clan/c1.
        final removedFamily = await queue2.clearForScope('family', 'f1');
        expect(removedFamily.map((t) => t.mediaId).toList(), ['m_f1_a']);

        final queue3 = MediaUploadQueue(store: store);
        final afterLeaveFamily = await queue3.pending();
        expect(afterLeaveFamily.map((t) => t.mediaId).toList(), [
          'm_f2_a',
          'm_c1_a',
        ]);

        // Rời họ c1: chỉ xoá tác vụ của clan/c1.
        final removedClan = await queue3.clearForScope('clan', 'c1');
        expect(removedClan.map((t) => t.mediaId).toList(), ['m_c1_a']);
        expect(
          (await queue3.pending()).map((t) => t.mediaId).toList(),
          ['m_f2_a'],
        );

        await queue3.clearAll();
        expect(await queue3.pending(), isEmpty);
      },
    );
  });

  group('MediaLocalCache', () {
    Future<void> verifyCacheContract(MediaLocalCache cache) async {
      final bytesA = Uint8List.fromList([10, 20, 30, 40]);
      final bytesB = Uint8List.fromList([50, 60, 70]);
      final bytesOtherFamily = Uint8List.fromList([80, 90]);
      final bytesClan = Uint8List.fromList([100, 110, 120]);

      const keyMediaId = 'm_001';
      const keyFam1 = 'families/f1/media/heritage/r1/a.jpg';
      const keyFam10 = 'families/f10/media/heritage/r1/b.jpg';
      const keyClan = 'clans/c1/media/fund/r2/c.jpg';

      await cache.writeBytes(keyMediaId, bytesA);
      await cache.writeBytes(keyFam1, bytesB);
      await cache.writeBytes(keyFam10, bytesOtherFamily);
      await cache.writeBytes(keyClan, bytesClan);

      expect(await cache.readBytes(keyMediaId), bytesA);
      expect(await cache.readBytes(keyFam1), bytesB);
      expect(await cache.readBytes('missing_key'), isNull);

      await cache.deleteBytes(keyMediaId);
      expect(await cache.readBytes(keyMediaId), isNull);

      await cache.clearByPrefix('families/f1/');
      expect(await cache.readBytes(keyFam1), isNull);
      expect(await cache.readBytes(keyFam10), bytesOtherFamily);
      expect(await cache.readBytes(keyClan), bytesClan);

      await cache.clearAll();
      expect(await cache.readBytes(keyFam10), isNull);
      expect(await cache.readBytes(keyClan), isNull);
    }

    test(
      'MediaLocalCache lưu, đọc và xoá được byte ảnh theo mediaId qua Memory/IO',
      () async {
        // 1. MemoryMediaLocalCache
        await verifyCacheContract(MemoryMediaLocalCache());

        // 2. WebMediaLocalCache
        await verifyCacheContract(WebMediaLocalCache());

        // 3. IoMediaLocalCache & createPlatformMediaLocalCache
        final parentDir = await Directory.systemTemp.createTemp(
          'family_hub_media_cache_test_',
        );
        addTearDown(() async {
          if (await parentDir.exists()) {
            await parentDir.delete(recursive: true);
          }
        });

        final cacheDir = Directory('${parentDir.path}/cache_box');
        final ioCache = IoMediaLocalCache(directoryPath: cacheDir.path);
        await verifyCacheContract(ioCache);

        // Chặn path traversal: khoá chứa '../' không bao giờ ghi ra ngoài thư mục cache.
        const dangerousKey = '../../escape_outside.jpg';
        final secretBytes = Uint8List.fromList([7, 8, 9]);
        await ioCache.writeBytes(dangerousKey, secretBytes);
        expect(await ioCache.readBytes(dangerousKey), secretBytes);
        expect(
          await File('${parentDir.path}/escape_outside.jpg').exists(),
          isFalse,
        );
        final filesInCache = await cacheDir.list().toList();
        expect(filesInCache.length, 1);

        // Kiểm tra factory nền tảng trả về IoMediaLocalCache trên VM/IO.
        final platformDir = Directory('${parentDir.path}/platform_box');
        final platformCache = createPlatformMediaLocalCache(
          directoryPath: platformDir.path,
        );
        expect(platformCache, isA<IoMediaLocalCache>());
        await verifyCacheContract(platformCache);
      },
    );

    test('WebMediaLocalCache đẩy mục cũ nhất theo LRU khi vượt giới hạn', () async {
      final cache = WebMediaLocalCache(maxEntries: 2, maxBytes: 100);
      await cache.writeBytes('k1', Uint8List.fromList([1, 2, 3]));
      await cache.writeBytes('k2', Uint8List.fromList([4, 5, 6]));
      // Đọc k1 để đánh dấu mới dùng gần đây hơn k2.
      expect(await cache.readBytes('k1'), Uint8List.fromList([1, 2, 3]));
      await cache.writeBytes('k3', Uint8List.fromList([7, 8, 9]));

      expect(await cache.readBytes('k2'), isNull);
      expect(await cache.readBytes('k1'), Uint8List.fromList([1, 2, 3]));
      expect(await cache.readBytes('k3'), Uint8List.fromList([7, 8, 9]));
    });
  });
}
