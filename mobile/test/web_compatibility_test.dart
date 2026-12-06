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
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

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

void main() {
  group('Kiểm tra tương thích Web (quét tĩnh & đơn vị)', () {
    test(
      'quét tĩnh toàn bộ mobile/lib: không còn dart:io, dart:ffi, HttpClient, '
      'Image.file, sqflite, path_provider, flutter_local_notifications, '
      'timezone hay Platform.is* ngoài các tệp *_io.dart',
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

          final lines = file.readAsLinesSync();
          for (var i = 0; i < lines.length; i++) {
            final line = lines[i];
            final trimmed = line.trimLeft();
            if (trimmed.startsWith('//')) continue;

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
      'PlatformFileShare ghi và dọn sạch tệp tạm trong finally cả khi thành công và khi ném lỗi',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('fh_share_test_');
        addTearDown(() {
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        });

        var sharedCount = 0;
        var beforeShareCalls = 0;
        await PlatformFileShare.shareGeneratedFiles(
          files: [
            PlatformShareFile(
              bytes: Uint8List.fromList(utf8.encode('a,b\n1,2\n')),
              fileName: 'bao_cao_test.csv',
              mimeType: 'text/csv',
            ),
            PlatformShareFile(
              bytes: Uint8List.fromList([1, 2, 3]),
              fileName: 'trang_2.jpg',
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
              expect(File(xfile.path).existsSync(), isTrue);
            }
          },
        );
        expect(beforeShareCalls, 1);
        expect(sharedCount, 2);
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

    test('Factory lưu trữ và chuông cục bộ hoạt động an toàn theo nền tảng', () async {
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
      'PlatformRuntime, SosService, LocationWeatherService, FirebaseBootstrap và ApiClient chạy an toàn',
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

        final fakeApiClient = _FakeHttpClient((req) async {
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
        final api = ApiClient(
          baseUrl: 'https://example.test',
          httpClient: fakeApiClient,
        );
        final health = await api.checkHealth();
        expect(health['status'], 'Khoẻ');
        final lunar = await api.calculateDeathAnniversary(
          lunarDay: 15,
          lunarMonth: 3,
          isLeap: false,
          targetSolarYear: 2026,
        );
        expect(lunar['solarDate'], '2026-05-01');
      },
    );
  });
}
