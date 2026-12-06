import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:family_hub/core/api/api_client.dart';
import 'package:family_hub/core/cloud/firebase_bootstrap.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/notifications/local_alarm_service_factory.dart';
import 'package:family_hub/core/notifications/noop_local_alarm_service.dart';
import 'package:family_hub/core/platform/platform_runtime.dart';
import 'package:family_hub/core/services/location_weather_service.dart';
import 'package:family_hub/core/services/platform_file_share.dart';
import 'package:family_hub/core/services/sos_service.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/storage/local_database_factory.dart';
import 'package:family_hub/core/storage/local_database_idb_driver.dart';
import 'package:family_hub/core/storage/local_database_web.dart';
import 'package:family_hub/core/widgets/qr_scan_screen.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_scanner/mobile_scanner.dart';

class _FakeHttpClient extends http.BaseClient {
  _FakeHttpClient(this._handler);

  final Future<http.Response> Function(http.BaseRequest request) _handler;
  bool closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final res = await _handler(request);
    return http.StreamedResponse(
      Stream<List<int>>.value(res.bodyBytes),
      res.statusCode,
      headers: res.headers,
      request: request,
    );
  }

  @override
  void close() {
    closed = true;
    super.close();
  }
}

class _FaultingIndexedDbSession implements IndexedDbSession {
  _FaultingIndexedDbSession(this._driver);

  final _FaultingIndexedDbDriver _driver;
  bool _closed = false;

  @override
  bool get isClosed => _closed;

  @override
  Future<String?> get(String key) async {
    if (_closed) {
      throw const IndexedDbConnectionException('Kết nối đã đóng');
    }
    if (_driver.failReadWithConnectionError) {
      _closed = true;
      throw const IndexedDbConnectionException('Giả lập mất kết nối khi đọc');
    }
    if (_driver.failReadWithError) {
      throw StateError('Giả lập lỗi đọc IndexedDB');
    }
    return _driver.persisted[key];
  }

  @override
  Future<void> put(String key, String value) async {
    if (_closed) {
      throw const IndexedDbConnectionException('Kết nối đã đóng');
    }
    if (_driver.failWriteWithConnectionError) {
      _closed = true;
      throw const IndexedDbConnectionException('Giả lập mất kết nối khi ghi');
    }
    if (_driver.failWriteError) {
      throw const IndexedDbOperationException('Giả lập lỗi ghi IndexedDB');
    }
    _driver.persisted[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    if (_closed) {
      throw const IndexedDbConnectionException('Kết nối đã đóng');
    }
    if (_driver.failDeleteWithConnectionError) {
      _closed = true;
      throw const IndexedDbConnectionException('Giả lập mất kết nối khi xoá');
    }
    if (_driver.failDeleteError) {
      throw const IndexedDbOperationException('Giả lập lỗi xoá IndexedDB');
    }
    _driver.persisted.remove(key);
  }

  @override
  void close() {
    _closed = true;
  }
}

class _FaultingIndexedDbDriver implements IndexedDbDriver {
  final Map<String, String> persisted = <String, String>{};

  bool returnNullOnOpen = false;
  bool failOpenError = false;
  bool failWriteError = false;
  bool failDeleteError = false;
  bool failReadWithError = false;
  bool failWriteWithConnectionError = false;
  bool failDeleteWithConnectionError = false;
  bool failReadWithConnectionError = false;
  int openAttempts = 0;

  _FaultingIndexedDbSession? activeSession;
  void Function()? _onConnectionLost;

  void simulateExternalClose() {
    activeSession?.close();
    _onConnectionLost?.call();
  }

  @override
  Future<IndexedDbSession?> open(
    String dbName, {
    required void Function() onConnectionLost,
  }) async {
    openAttempts++;
    if (returnNullOnOpen) return null;
    if (failOpenError) {
      throw const IndexedDbConnectionException(
        'Giả lập lỗi onupgradeneeded / mở IndexedDB',
      );
    }
    _onConnectionLost = onConnectionLost;
    final session = _FaultingIndexedDbSession(this);
    activeSession = session;
    return session;
  }
}

class _FakeMobileScannerController extends Fake
    implements MobileScannerController {
  _FakeMobileScannerController({
    MobileScannerState? initialState,
    this.throwOnToggleTorch = false,
  }) : _notifier = ValueNotifier<MobileScannerState>(
          initialState ?? const MobileScannerState.uninitialized(),
        );

  final ValueNotifier<MobileScannerState> _notifier;
  final bool throwOnToggleTorch;
  int toggleTorchCalls = 0;

  @override
  MobileScannerState get value => _notifier.value;

  @override
  void addListener(VoidCallback listener) => _notifier.addListener(listener);

  @override
  void removeListener(VoidCallback listener) =>
      _notifier.removeListener(listener);

  @override
  bool get autoStart => false;

  @override
  Stream<BarcodeCapture> get barcodes => const Stream<BarcodeCapture>.empty();

  @override
  void attach() {}

  @override
  Future<void> start({
    CameraFacing? cameraDirection,
    CameraLensType? cameraLensType,
  }) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> toggleTorch() async {
    toggleTorchCalls++;
    if (throwOnToggleTorch) {
      throw const MobileScannerException(
        errorCode: MobileScannerErrorCode.genericError,
      );
    }
  }

  @override
  Future<void> dispose() async {
    _notifier.dispose();
  }
}

bool _isIdentChar(int codeUnit) =>
    (codeUnit >= 0x30 && codeUnit <= 0x39) || // 0-9
    (codeUnit >= 0x41 && codeUnit <= 0x5A) || // A-Z
    (codeUnit >= 0x61 && codeUnit <= 0x7A) || // a-z
    codeUnit == 0x5F || // _
    codeUnit == 0x24; // $

/// Loại bỏ comment dòng (`//`, `///`) và comment khối lồng nhau (`/* ... */`)
/// trong mã nguồn Dart, nhưng giữ nguyên nội dung bên trong string literal
/// (`'...'`, `"..."`, `'''...'''`, `"""..."""`, kèm tiền tố raw `r`) và giữ
/// nguyên xuống dòng `\n` để số dòng báo lỗi không bị lệch.
String _stripDartCommentsPreservingStringsAndLines(String source) {
  final out = StringBuffer();
  var i = 0;
  final len = source.length;

  while (i < len) {
    final c = source.codeUnitAt(i);

    // Kiểm tra string literal (bao gồm raw string r'...', r"...", r'''...''', r"""...""")
    final isRawPrefix = (c == 0x72 || c == 0x52) && // 'r' or 'R'
        i + 1 < len &&
        (source.codeUnitAt(i + 1) == 0x27 || source.codeUnitAt(i + 1) == 0x22) &&
        (i == 0 || !_isIdentChar(source.codeUnitAt(i - 1)));

    if (isRawPrefix || c == 0x27 || c == 0x22) {
      var isRaw = false;
      if (isRawPrefix) {
        isRaw = true;
        out.writeCharCode(c);
        i++;
      }
      final quote = source.codeUnitAt(i);
      final isTriple = i + 2 < len &&
          source.codeUnitAt(i + 1) == quote &&
          source.codeUnitAt(i + 2) == quote;

      if (isTriple) {
        out
          ..writeCharCode(quote)
          ..writeCharCode(quote)
          ..writeCharCode(quote);
        i += 3;
        while (i < len) {
          final ch = source.codeUnitAt(i);
          if (!isRaw && ch == 0x5C && i + 1 < len) {
            out
              ..writeCharCode(ch)
              ..writeCharCode(source.codeUnitAt(i + 1));
            i += 2;
            continue;
          }
          if (ch == quote &&
              i + 2 < len &&
              source.codeUnitAt(i + 1) == quote &&
              source.codeUnitAt(i + 2) == quote) {
            out
              ..writeCharCode(quote)
              ..writeCharCode(quote)
              ..writeCharCode(quote);
            i += 3;
            break;
          }
          out.writeCharCode(ch);
          i++;
        }
      } else {
        out.writeCharCode(quote);
        i++;
        while (i < len) {
          final ch = source.codeUnitAt(i);
          if (!isRaw && ch == 0x5C && i + 1 < len) {
            out
              ..writeCharCode(ch)
              ..writeCharCode(source.codeUnitAt(i + 1));
            i += 2;
            continue;
          }
          out.writeCharCode(ch);
          i++;
          if (ch == quote || ch == 0x0A) {
            break;
          }
        }
      }
      continue;
    }

    // Comment dòng `//` (và `///`)
    if (c == 0x2F && i + 1 < len && source.codeUnitAt(i + 1) == 0x2F) {
      i += 2;
      while (i < len && source.codeUnitAt(i) != 0x0A) {
        i++;
      }
      continue;
    }

    // Comment khối lồng nhau `/* ... */`
    if (c == 0x2F && i + 1 < len && source.codeUnitAt(i + 1) == 0x2A) {
      i += 2;
      var depth = 1;
      out.write(' ');
      while (i < len && depth > 0) {
        final ch = source.codeUnitAt(i);
        if (ch == 0x2F && i + 1 < len && source.codeUnitAt(i + 1) == 0x2A) {
          depth++;
          i += 2;
          continue;
        }
        if (ch == 0x2A && i + 1 < len && source.codeUnitAt(i + 1) == 0x2F) {
          depth--;
          i += 2;
          continue;
        }
        if (ch == 0x0A) {
          out.writeCharCode(0x0A);
        }
        i++;
      }
      continue;
    }

    out.writeCharCode(c);
    i++;
  }

  return out.toString();
}

void main() {
  group('Kiểm tra tương thích Web (quét tĩnh & đơn vị)', () {
    test(
      'quét tĩnh toàn bộ mobile/lib: không còn dart:io, dart:ffi, dart:html, '
      'HttpClient, Image.file, sqflite, path_provider, flutter_secure_storage, '
      'flutter_local_notifications, timezone hay Platform.is* ngoài *_io.dart',
      () {
        final libDir = Directory('lib');
        expect(libDir.existsSync(), isTrue,
            reason: 'Phải chạy test từ thư mục mobile/');

        const requiredConvertedFiles = <String>[
          'lib/core/storage/local_database.dart',
          'lib/core/notifications/local_alarm_service.dart',
          'lib/core/api/api_client.dart',
          'lib/core/services/location_weather_service.dart',
          'lib/core/services/sos_service.dart',
          'lib/core/services/native_actions_service.dart',
          'lib/core/cloud/firebase_bootstrap.dart',
          'lib/features/today/presentation/today_screen.dart',
          'lib/features/vault/presentation/vault_screen.dart',
          'lib/features/scholarship/presentation/scholarship_screens.dart',
          'lib/features/genealogy/presentation/genealogy_table_screens.dart',
          'lib/features/finances/presentation/finances_screen.dart',
        ];
        for (final rel in requiredConvertedFiles) {
          expect(File(rel).existsSync(), isTrue, reason: 'Thiếu $rel');
        }

        final forbiddenPatterns = <({String label, RegExp regex})>[
          (label: 'dart:io', regex: RegExp(r'''['"]dart:io['"]''')),
          (label: 'dart:ffi', regex: RegExp(r'''['"]dart:ffi['"]''')),
          (label: 'dart:html', regex: RegExp(r'''['"]dart:html['"]''')),
          (label: 'Platform.is*', regex: RegExp(r'\bPlatform\.is[A-Za-z]+')),
          (
            label: 'Platform.environment',
            regex: RegExp(r'\bPlatform\.environment\b')
          ),
          (label: 'HttpClient', regex: RegExp(r'\bHttpClient\b')),
          (label: 'package:sqflite', regex: RegExp(r'package:sqflite\b')),
          (
            label: 'package:path_provider',
            regex: RegExp(r'package:path_provider\b')
          ),
          (
            label: 'package:flutter_secure_storage',
            regex: RegExp(r'''package:flutter_secure_storage\b''')
          ),
          (
            label: 'package:flutter_local_notifications',
            regex: RegExp(r'package:flutter_local_notifications\b')
          ),
          (label: 'package:timezone', regex: RegExp(r'package:timezone\b')),
          (label: 'Image.file', regex: RegExp(r'\bImage\.file\s*\(')),
        ];

        final violations = <String>[];
        final dartFiles = libDir
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'));

        for (final file in dartFiles) {
          final normalizedPath = file.path.replaceAll('\\', '/');
          if (normalizedPath.endsWith('_io.dart')) continue;

          final stripped =
              _stripDartCommentsPreservingStringsAndLines(file.readAsStringSync());
          final lines = stripped.split('\n');
          for (var i = 0; i < lines.length; i++) {
            final line = lines[i];
            if (line.trim().isEmpty) continue;

            for (final rule in forbiddenPatterns) {
              if (rule.regex.hasMatch(line)) {
                violations.add('$normalizedPath:${i + 1} [${rule.label}] -> $line');
              }
            }
          }
        }

        expect(
          violations,
          isEmpty,
          reason: 'Phát hiện phụ thuộc native ngoài *_io.dart:\n${violations.join('\n')}',
        );
      },
    );

    test(
      'bộ lọc comment khi quét tĩnh bỏ comment // và /* ... */ nhưng giữ nguyên chuỗi URL / đường dẫn',
      () {
        const sample = '''
/// Không dùng 'dart:io' hay package:flutter_secure_storage ở đây
/*
  import 'dart:io';
  /* comment lồng nhau package:sqflite */
*/
const url = 'https://api.open-meteo.com/v1/forecast';
const fakeBlock = "/* giữ nguyên trong chuỗi */";
const rawStr = r'C:\\path\\to\\file // không phải comment';
/* comment trước */ import 'dart:io'; // comment sau
''';
        final stripped = _stripDartCommentsPreservingStringsAndLines(sample);
        expect(stripped, isNot(contains('package:flutter_secure_storage')));
        expect(stripped, isNot(contains('package:sqflite')));
        expect(stripped, contains("'https://api.open-meteo.com/v1/forecast'"));
        expect(stripped, contains('"/* giữ nguyên trong chuỗi */"'));
        expect(stripped, contains("r'C:\\path\\to\\file // không phải comment'"));
        expect(RegExp(r'''['"]dart:io['"]''').hasMatch(stripped), isTrue);
      },
    );

    test('NoopLocalAlarmService thực hiện đủ mọi hàm LocalAlarmService không lỗi',
        () async {
      final LocalAlarmService service = NoopLocalAlarmService();
      await service.initialize(onNotificationTap: (_) {});
      expect(await service.hasNotificationPermission(), isFalse);
      expect(await service.requestNotificationPermission(), isFalse);
      await service.scheduleMedicineReminder(
        id: 1,
        title: 'Uống thuốc',
        body: '1 viên sau ăn',
        time: DateTime(2026, 12, 6, 8, 0),
      );
      await service.scheduleOneShotReminder(
        id: 2,
        title: 'Hạn đăng kiểm',
        body: 'Còn 7 ngày',
        time: DateTime.now().add(const Duration(days: 1)),
        isEmergency: true,
        payload: '{"type":"vehicle"}',
      );
      await service.showInstantNotification(
        id: 3,
        title: 'Tin mới',
        body: 'Nội dung',
        isEmergency: true,
        isMessage: true,
        payload: '{"type":"dm"}',
      );
      await service.cancelReminder(1);
      await service.cancelAll();
      expect(await service.getActiveAlarms(), isEmpty);
      expect(await service.initialNotificationPayload(), isNull);
    });

    test(
      'PlatformFileShare chuẩn hoá khử ../../, giữ năm học 2025/2026 -> 2025_2026, '
      'chống ghi đè khi trùng tên và dọn sạch tệp tạm trong finally',
      () async {
        expect(
          PlatformFileShare.sanitizeFileName('../../etc/passwd', 0),
          'etc_passwd',
        );
        expect(
          PlatformFileShare.sanitizeFileName(r'..\..\secret.txt', 0),
          'secret.txt',
        );
        expect(
          PlatformFileShare.sanitizeFileName(
            'vinh_danh_khuyen_hoc_2025/2026.pdf',
            0,
          ),
          'vinh_danh_khuyen_hoc_2025_2026.pdf',
        );
        expect(
          PlatformFileShare.sanitizeFileName('2025/2026', 0),
          '2025_2026',
        );
        expect(
          PlatformFileShare.sanitizeFileName('../..', 2),
          'tep_chia_se_2',
        );
        expect(
          PlatformFileShare.resolveSafeFileNames([
            PlatformShareFile(
              bytes: Uint8List(0),
              fileName: '../doc.jpg',
              mimeType: 'image/jpeg',
            ),
            PlatformShareFile(
              bytes: Uint8List(0),
              fileName: 'doc.jpg',
              mimeType: 'image/jpeg',
            ),
            PlatformShareFile(
              bytes: Uint8List(0),
              fileName: 'doc_1.jpg',
              mimeType: 'image/jpeg',
            ),
            PlatformShareFile(
              bytes: Uint8List(0),
              fileName: 'doc.jpg',
              mimeType: 'image/jpeg',
            ),
          ]),
          const ['doc.jpg', 'doc_1.jpg', 'doc_1_1.jpg', 'doc_2.jpg'],
        );

        final tempDir = Directory.systemTemp.createTempSync('fh_share_test_');
        addTearDown(() {
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        });

        var sharedCount = 0;
        var beforeShareCalls = 0;
        final capturedNames = <String>[];
        final capturedPayloads = <List<int>>[];
        await PlatformFileShare.shareGeneratedFiles(
          files: [
            PlatformShareFile(
              bytes: Uint8List.fromList(utf8.encode('a,b\n1,2\n')),
              fileName: 'vinh_danh_2025/2026.csv',
              mimeType: 'text/csv',
            ),
            PlatformShareFile(
              bytes: Uint8List.fromList([1, 2, 3]),
              fileName: '../../escape_doc.jpg',
              mimeType: 'image/jpeg',
            ),
            PlatformShareFile(
              bytes: Uint8List.fromList([4, 5, 6]),
              fileName: 'escape_doc.jpg',
              mimeType: 'image/jpeg',
            ),
          ],
          subject: 'Xuất thử nghiệm',
          text: 'Dữ liệu thử nghiệm',
          tempDirectoryResolver: () async => tempDir,
          onBeforeShare: () => beforeShareCalls++,
          shareFilesOverride: (files, {String? subject}) async {
            sharedCount = files.length;
            expect(subject, 'Xuất thử nghiệm');
            for (final xfile in files) {
              final f = File(xfile.path);
              expect(f.existsSync(), isTrue);
              expect(
                f.parent.absolute.path,
                equals(tempDir.absolute.path),
              );
              capturedNames.add(f.uri.pathSegments.last);
              capturedPayloads.add(f.readAsBytesSync());
            }
          },
        );
        expect(beforeShareCalls, 1);
        expect(sharedCount, 3);
        expect(
          capturedNames,
          const [
            'vinh_danh_2025_2026.csv',
            'escape_doc.jpg',
            'escape_doc_1.jpg',
          ],
        );
        expect(capturedPayloads[1], equals(const [1, 2, 3]));
        expect(capturedPayloads[2], equals(const [4, 5, 6]));
        expect(tempDir.listSync(), isEmpty);

        await expectLater(
          () => PlatformFileShare.shareGeneratedFile(
            bytes: Uint8List.fromList([9, 8, 7]),
            fileName: 'loi_thu.pdf',
            mimeType: 'application/pdf',
            tempDirectoryResolver: () async => tempDir,
            shareFilesOverride: (files, {String? subject}) async {
              expect(File(files.single.path).existsSync(), isTrue);
              throw StateError('Lỗi chia sẻ giả lập');
            },
          ),
          throwsA(isA<StateError>()),
        );
        expect(tempDir.listSync(), isEmpty);
      },
    );

    test(
      'IndexedDbKeyValueStore hỗ trợ memoryFallbackOnly: true và giữ nhất quán '
      'khi lỗi ghi, lỗi xoá và lỗi kết nối IDB',
      () async {
        // 1. memoryFallbackOnly: true hoạt động thuần RAM không chạm IDB
        final failIfTouchedDriver = _FaultingIndexedDbDriver()
          ..failOpenError = true;
        final ramOnly = IndexedDbKeyValueStore(
          dbName: 'ram_only.db',
          memoryFallbackOnly: true,
          driver: failIfTouchedDriver,
        );
        await ramOnly.writeJson('k_ram', {'ok': true, 'count': 7});
        expect(await ramOnly.readJson('k_ram'), {'ok': true, 'count': 7});
        await ramOnly.deleteKey('k_ram');
        expect(await ramOnly.readJson('k_ram'), isNull);
        expect(failIfTouchedDriver.openAttempts, 0);

        // 2. Lỗi ghi IDB: không đọc nhầm bản cũ (stale) hoặc null từ IDB
        final writeDriver = _FaultingIndexedDbDriver();
        final writeStore = IndexedDbKeyValueStore(
          dbName: 'write_err.db',
          driver: writeDriver,
        );
        await writeStore.writeJson('k_stale', {'ver': 1});
        expect(writeStore.dirtyFallbackKeysForTest, isEmpty);

        writeDriver.failWriteError = true;
        await writeStore.writeJson('k_stale', {'ver': 2});
        await writeStore.writeJson('k_new', {'ver': 1});
        expect(
          writeStore.dirtyFallbackKeysForTest,
          containsAll(['k_stale', 'k_new']),
        );
        expect(await writeStore.readJson('k_stale'), {'ver': 2});
        expect(await writeStore.readJson('k_new'), {'ver': 1});

        // Khi IDB ghi được trở lại -> xoá cờ dirty và đồng bộ bản mới lên IDB
        writeDriver.failWriteError = false;
        await writeStore.writeJson('k_stale', {'ver': 3});
        expect(writeStore.dirtyFallbackKeysForTest, isNot(contains('k_stale')));
        expect(jsonDecode(writeDriver.persisted['k_stale']!), {'ver': 3});
        expect(await writeStore.readJson('k_stale'), {'ver': 3});

        // 3. Lỗi xoá IDB: không làm sống lại dữ liệu cũ trong IDB
        final deleteDriver = _FaultingIndexedDbDriver();
        final deleteStore = IndexedDbKeyValueStore(
          dbName: 'delete_err.db',
          driver: deleteDriver,
        );
        await deleteStore.writeJson('k_del', {'keep': 'old'});
        expect(deleteDriver.persisted.containsKey('k_del'), isTrue);

        deleteDriver.failDeleteError = true;
        await deleteStore.deleteKey('k_del');
        expect(deleteStore.deletedFallbackKeysForTest, contains('k_del'));
        expect(deleteStore.dirtyFallbackKeysForTest, isNot(contains('k_del')));
        expect(await deleteStore.readJson('k_del'), isNull);

        // Ghi đè lại khoá đã xoá lỗi -> xoá khỏi _deletedFallbackKeys
        await deleteStore.writeJson('k_del', {'keep': 'reborn'});
        expect(deleteStore.deletedFallbackKeysForTest, isNot(contains('k_del')));
        expect(await deleteStore.readJson('k_del'), {'keep': 'reborn'});

        // Xoá lỗi lần nữa rồi khôi phục -> xoá sạch hẳn trên IDB
        deleteDriver.failDeleteError = true;
        await deleteStore.deleteKey('k_del');
        expect(await deleteStore.readJson('k_del'), isNull);
        deleteDriver.failDeleteError = false;
        await deleteStore.deleteKey('k_del');
        expect(deleteStore.deletedFallbackKeysForTest, isEmpty);
        expect(deleteDriver.persisted.containsKey('k_del'), isFalse);
        expect(await deleteStore.readJson('k_del'), isNull);

        // 4. Lỗi mở / onupgradeneeded / đứt kết nối transaction -> đặt _db = null và fallback sạch
        final connDriver = _FaultingIndexedDbDriver();
        final connStore = IndexedDbKeyValueStore(
          dbName: 'conn_err.db',
          driver: connDriver,
        );
        // Khoá có sẵn từ phiên trước trong IDB
        connDriver.persisted['k_pre'] = jsonEncode({'v': 99});
        expect(await connStore.readJson('k_pre'), {'v': 99});

        await connStore.writeJson('k_before', {'v': 1});
        expect(connStore.hasOpenConnectionForTest, isTrue);

        // Giả lập đứt kết nối lúc đọc -> đặt _db = null và đọc từ RAM fallback
        connDriver.failReadWithConnectionError = true;
        expect(await connStore.readJson('k_before'), {'v': 1});
        expect(await connStore.readJson('k_pre'), {'v': 99});
        expect(connStore.hasOpenConnectionForTest, isFalse);

        // Giả lập đứt kết nối lúc ghi và lúc xoá -> đặt _db = null, giữ dirty/deleted fallback
        connDriver.failReadWithConnectionError = false;
        connDriver.failWriteWithConnectionError = true;
        await connStore.writeJson('k_conn_write', {'v': 5});
        expect(connStore.hasOpenConnectionForTest, isFalse);
        expect(
          connStore.dirtyFallbackKeysForTest,
          contains('k_conn_write'),
        );
        expect(await connStore.readJson('k_conn_write'), {'v': 5});

        connDriver.failWriteWithConnectionError = false;
        connDriver.failDeleteWithConnectionError = true;
        await connStore.deleteKey('k_pre');
        expect(connStore.hasOpenConnectionForTest, isFalse);
        expect(connStore.deletedFallbackKeysForTest, contains('k_pre'));
        expect(await connStore.readJson('k_pre'), isNull);

        // Khi mở DB tiếp theo cũng lỗi (giả lập onupgradeneeded lỗi) -> _db vẫn null,
        // mọi ghi/xoá vẫn nhất quán qua RAM fallback
        connDriver.failDeleteWithConnectionError = false;
        connDriver.failOpenError = true;
        await connStore.writeJson('k_offline', {'v': 2});
        await connStore.deleteKey('k_before');
        expect(connStore.hasOpenConnectionForTest, isFalse);
        expect(await connStore.readJson('k_offline'), {'v': 2});
        expect(await connStore.readJson('k_before'), isNull);

        // Khi IDB kết nối lại được -> _dirtyFallbackKeys & _deletedFallbackKeys vẫn chặn stale/revive
        connDriver.failOpenError = false;
        expect(await connStore.readJson('k_offline'), {'v': 2});
        expect(await connStore.readJson('k_conn_write'), {'v': 5});
        expect(await connStore.readJson('k_before'), isNull);
        expect(await connStore.readJson('k_pre'), isNull);
      },
    );

    test('Factory lưu trữ và chuông cục bộ hoạt động an toàn theo nền tảng',
        () async {
      final kv = MemoryKeyValueStore();
      await kv.writeJson('family_hub_state_v1', {'ok': true, 'count': 3});
      expect(await kv.readJson('family_hub_state_v1'), {'ok': true, 'count': 3});
      await kv.deleteKey('family_hub_state_v1');
      expect(await kv.readJson('family_hub_state_v1'), isNull);

      final store = createPlatformKeyValueStore(dbName: 'family_hub_test.db');
      expect(store, isA<LocalKeyValueStore>());

      final alarm = createPlatformAlarmService();
      expect(alarm, isA<LocalAlarmService>());
    });

    test(
      'ApiClient đóng client tự tạo, giữ nguyên client truyền vào và ném ClientException khi status != 2xx',
      () async {
        // 1. Không đóng client do caller truyền vào
        final externalClient = _FakeHttpClient((req) async {
          if (req.url.path == '/health') {
            return http.Response.bytes(
              utf8.encode(jsonEncode({'status': 'Khoẻ'})),
              200,
              headers: const {'content-type': 'application/json; charset=utf-8'},
            );
          }
          return http.Response.bytes(
            utf8.encode(jsonEncode({'solarDate': '2026-05-01'})),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        });
        final apiWithExternal = ApiClient(
          baseUrl: 'https://example.test',
          httpClient: externalClient,
        );
        final health = await apiWithExternal.checkHealth();
        expect(health['status'], 'Khoẻ');
        final lunar = await apiWithExternal.calculateDeathAnniversary(
          lunarDay: 15,
          lunarMonth: 3,
          isLeap: false,
          targetSolarYear: 2026,
        );
        expect(lunar['solarDate'], '2026-05-01');
        apiWithExternal.close();
        expect(externalClient.closed, isFalse);

        // 2. Tự đóng client do ApiClient tự tạo
        late _FakeHttpClient ownedClient;
        final apiOwned = http.runWithClient(
          () => ApiClient(baseUrl: 'https://example.test'),
          () => ownedClient = _FakeHttpClient(
            (_) async => http.Response('{"status":"OK"}', 200),
          ),
        );
        expect(ownedClient.closed, isFalse);
        apiOwned.close();
        expect(ownedClient.closed, isTrue);

        // Client mặc định thật sau khi close() không cho gửi tiếp
        final realApi = ApiClient(baseUrl: 'http://127.0.0.1:1');
        realApi.close();
        await expectLater(
          realApi.checkHealth,
          throwsA(
            isA<http.ClientException>().having(
              (e) => e.message,
              'message',
              contains('closed'),
            ),
          ),
        );

        // 3. Status != 2xx ném ClientException ở cả checkHealth và calculateDeathAnniversary
        final errClient = _FakeHttpClient((req) async {
          if (req.url.path == '/health') {
            return http.Response('Server error', 503);
          }
          return http.Response('Bad request', 400);
        });
        final apiErr = ApiClient(
          baseUrl: 'https://example.test',
          httpClient: errClient,
        );
        await expectLater(
          apiErr.checkHealth,
          throwsA(
            isA<http.ClientException>().having(
              (e) => e.message,
              'message',
              'HTTP 503',
            ),
          ),
        );
        await expectLater(
          () => apiErr.calculateDeathAnniversary(
            lunarDay: 1,
            lunarMonth: 1,
            isLeap: false,
            targetSolarYear: 2026,
          ),
          throwsA(
            isA<http.ClientException>().having(
              (e) => e.message,
              'message',
              'HTTP 400',
            ),
          ),
        );
      },
    );

    test(
      'PlatformRuntime, SosService, LocationWeatherService và FirebaseBootstrap chạy an toàn',
      () async {
        expect(isAndroidNative, isFalse);
        expect(isIosNative, isFalse);
        expect(isMobileNative, isFalse);

        expect(await FirebaseBootstrap.init(), isFalse);
        expect(await SosService.hasCallPermission(), isFalse);
        expect(await SosService.requestCallPermission(), isFalse);
        expect(await SosService.batteryLevel(), isNull);

        LocationWeatherService.clearTestOverrides();
        expect(await LocationWeatherService.getCurrentPositionSafe(), isNull);
        expect(
          await LocationWeatherService.fetchWeatherForCoords(21.0285, 105.8542),
          isNull,
        );

        final fakeWeatherClient = _FakeHttpClient((req) async {
          expect(req.url.host, 'api.open-meteo.com');
          return http.Response.bytes(
            utf8.encode(jsonEncode({
              'current': {'temperature_2m': 27.4, 'weather_code': 2},
            })),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        });
        final snap = await LocationWeatherService.fetchWeatherForCoords(
          21.0285,
          105.8542,
          httpClient: fakeWeatherClient,
        );
        expect(snap, isNotNull);
        expect(snap!.tempC, closeTo(27.4, 0.01));
        expect(snap.weatherCode, 2);
        expect(fakeWeatherClient.closed, isFalse);
      },
    );

    testWidgets(
      'QrScanScreen khi toggleTorch ném lỗi hiện SnackBar tiếng Việt không emoji',
      (WidgetTester tester) async {
        final fakeController = _FakeMobileScannerController(
          throwOnToggleTorch: true,
        );
        addTearDown(fakeController.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: QrScanScreen(controller: fakeController),
          ),
        );
        await tester.pump();

        await tester.tap(find.byTooltip('Bật đèn'));
        await tester.pump();

        expect(fakeController.toggleTorchCalls, 1);
        expect(find.text('Thiết bị này không hỗ trợ bật đèn.'), findsOneWidget);
        expect(find.byType(SnackBar), findsOneWidget);
      },
    );
  });
}
