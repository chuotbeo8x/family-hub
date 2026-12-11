import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import '../l10n/app_locale.dart';
import '../platform/platform_runtime.dart';

/// Weather snapshot fetched from Open-Meteo (free, no API key required) with local TTL cache.
class WeatherSnapshot {
  final double tempC;
  final int weatherCode;
  final DateTime fetchedAt;

  const WeatherSnapshot({
    required this.tempC,
    required this.weatherCode,
    required this.fetchedAt,
  });

  bool get isExtremeCold => tempC <= 15.0;
  bool get isExtremeHeat => tempC >= 37.0;

  /// WMO weather codes >= 63 represent moderate/heavy rain, freezing rain, showers, or thunderstorms.
  bool get isHeavyRainOrStorm =>
      (weatherCode >= 63 && weatherCode <= 67) ||
      (weatherCode >= 81 && weatherCode <= 82) ||
      weatherCode >= 95;

  bool get isSevere => isExtremeCold || isExtremeHeat || isHeavyRainOrStorm;

  String get conditionLabel => conditionLabelFor();

  String conditionLabelFor([AppLocalizations? l10n]) {
    final t = l10n ?? appL10n;
    if (weatherCode >= 95) return t.weatherStorm;
    if (isHeavyRainOrStorm) return t.weatherHeavyRain;
    if (isExtremeCold) return t.weatherSevereCold(tempC.round());
    if (isExtremeHeat) return t.weatherHeatwave(tempC.round());
    return '${tempC.round()}°C';
  }
}

class DeviceLocationResult {
  final double lat;
  final double lng;
  final bool isCachedLastKnown;

  /// Horizontal accuracy in metres, when known (shown in the SOS message).
  final double? accuracyM;

  const DeviceLocationResult({
    required this.lat,
    required this.lng,
    this.isCachedLastKnown = false,
    this.accuracyM,
  });

  String get googleMapsUrl =>
      'https://maps.google.com/?q=${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}';
}

/// Kết quả xin quyền vị trí trực tiếp từ hệ điều hành.
enum LocationPermissionOutcome {
  granted,
  denied,
  deniedForever,
  serviceDisabled,
  unsupported,
}

/// Real device GPS service (geolocator) + Open-Meteo weather fetcher with 4-hour in-memory cache.
/// Safely no-ops on non-mobile test environments without hanging or throwing.
class LocationWeatherService {
  static final Map<String, WeatherSnapshot> _weatherCache = {};
  static DeviceLocationResult? _lastMemoryLocation;

  /// Test hook: thay kết quả xin quyền vị trí của hệ điều hành trong widget/unit test.
  static Future<LocationPermissionOutcome> Function()?
      debugRequestPermissionOverride;

  static DeviceLocationResult? get lastKnownMemoryLocation =>
      _lastMemoryLocation;

  /// Máy đã cho phép vị trí chưa (không hỏi gì thêm).
  static Future<bool> hasLocationPermission() async {
    if (!isMobileNative) return false;
    try {
      final p = await Geolocator.checkPermission();
      return p == LocationPermission.always ||
          p == LocationPermission.whileInUse;
    } catch (_) {
      return false;
    }
  }

  /// Xin quyền vị trí trực tiếp bằng hộp thoại của hệ điều hành (không dựng popup app).
  /// Luôn hỏi OS trước khi kiểm tra trạng thái GPS bật/tắt để hộp thoại OS không bị bỏ qua.
  static Future<LocationPermissionOutcome> requestLocationPermission() async {
    final override = debugRequestPermissionOverride;
    if (override != null) return override();
    if (!isMobileNative) {
      return _lastMemoryLocation != null
          ? LocationPermissionOutcome.granted
          : LocationPermissionOutcome.unsupported;
    }
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        return LocationPermissionOutcome.deniedForever;
      }
      if (permission != LocationPermission.always &&
          permission != LocationPermission.whileInUse) {
        return LocationPermissionOutcome.denied;
      }
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return LocationPermissionOutcome.serviceDisabled;
      }
      return LocationPermissionOutcome.granted;
    } catch (_) {
      return LocationPermissionOutcome.denied;
    }
  }

  /// Requests permission if needed and gets current GPS position with a short timeout,
  /// falling back to OS last-known position so SOS & forms never freeze.
  static Future<DeviceLocationResult?> getCurrentPositionSafe({
    Duration timeout = const Duration(seconds: 4),
    bool requestPermissionIfNeeded = true,
  }) async {
    if (!isMobileNative) {
      return _lastMemoryLocation;
    }
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return _lastMemoryLocation;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied &&
          requestPermissionIfNeeded) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return _lastMemoryLocation;
      }

      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: timeout,
          ),
        );
        final res = DeviceLocationResult(
            lat: pos.latitude, lng: pos.longitude, accuracyM: pos.accuracy);
        _lastMemoryLocation = res;
        return res;
      } catch (_) {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null) {
          final res = DeviceLocationResult(
            lat: last.latitude,
            lng: last.longitude,
            isCachedLastKnown: true,
            accuracyM: last.accuracy,
          );
          _lastMemoryLocation = res;
          return res;
        }
        return _lastMemoryLocation;
      }
    } catch (_) {
      return _lastMemoryLocation;
    }
  }

  /// Fetches real current weather at `(lat, lng)` via Open-Meteo (cached for 4 hours).
  static Future<WeatherSnapshot?> fetchWeatherForCoords(
    double lat,
    double lng, {
    http.Client? httpClient,
  }) async {
    final key = '${lat.toStringAsFixed(2)},${lng.toStringAsFixed(2)}';
    final cached = _weatherCache[key];
    if (cached != null &&
        DateTime.now().difference(cached.fetchedAt).inHours < 4) {
      return cached;
    }
    if (!isMobileNative && !kIsWeb && httpClient == null) {
      return cached;
    }

    final ownsClient = httpClient == null;
    final client = httpClient ?? http.Client();
    try {
      final uri = Uri.parse(
        'https://api.open-meteo.com/v1/forecast'
        '?latitude=${lat.toStringAsFixed(4)}'
        '&longitude=${lng.toStringAsFixed(4)}'
        '&current=temperature_2m,weather_code'
        '&timezone=Asia%2FBangkok',
      );
      final resp = await client.get(uri).timeout(const Duration(seconds: 4));
      if (resp.statusCode != 200) return cached;
      final decoded =
          jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
      final current = decoded['current'] as Map<String, dynamic>?;
      if (current == null) return cached;
      final temp = (current['temperature_2m'] as num?)?.toDouble();
      final code = (current['weather_code'] as num?)?.toInt() ?? 0;
      if (temp == null) return cached;
      final snap = WeatherSnapshot(
        tempC: temp,
        weatherCode: code,
        fetchedAt: DateTime.now(),
      );
      _weatherCache[key] = snap;
      return snap;
    } catch (_) {
      return cached;
    } finally {
      if (ownsClient) {
        client.close();
      }
    }
  }

  /// Injects a weather snapshot for deterministic unit testing of CareEngine.
  static void seedWeatherForTest(double lat, double lng, WeatherSnapshot snap) {
    final key = '${lat.toStringAsFixed(2)},${lng.toStringAsFixed(2)}';
    _weatherCache[key] = snap;
  }

  static void seedLocationForTest(double lat, double lng) {
    _lastMemoryLocation = DeviceLocationResult(lat: lat, lng: lng);
  }

  static void clearTestOverrides() {
    _weatherCache.clear();
    _lastMemoryLocation = null;
    debugRequestPermissionOverride = null;
  }
}
