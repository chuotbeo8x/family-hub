import 'dart:math' as math;

import '../l10n/app_locale.dart';
import 'money_format.dart';

/// Removes Vietnamese diacritics and converts `đ/Đ` to `d` for accent-insensitive search.
String normalizeVietnamese(String input) {
  var s = normalizeVietnameseNfc(input).toLowerCase().trim();
  if (s.isEmpty) return '';
  const groups = <String, String>{
    'a': 'àáạảãâầấậẩẫăằắặẳẵ',
    'e': 'èéẹẻẽêềếệểễ',
    'i': 'ìíịỉĩ',
    'o': 'òóọỏõôồốộổỗơờớợởỡ',
    'u': 'ùúụủũưừứựửữ',
    'y': 'ỳýỵỷỹ',
    'd': 'đ',
  };
  for (final entry in groups.entries) {
    for (var i = 0; i < entry.value.length; i++) {
      s = s.replaceAll(entry.value[i], entry.key);
    }
  }
  return s.replaceAll(RegExp(r'\s+'), ' ');
}

const _vnToneMarks = <String>[
  '\u0300', // huyền
  '\u0301', // sắc
  '\u0309', // hỏi
  '\u0303', // ngã
  '\u0323', // nặng
];

// [không dấu, huyền, sắc, hỏi, ngã, nặng]
const _vnVowelGroups = <String>[
  'aàáảãạ',
  'ăằắẳẵặ',
  'âầấẩẫậ',
  'eèéẻẽẹ',
  'êềếểễệ',
  'iìíỉĩị',
  'oòóỏõọ',
  'ôồốổỗộ',
  'ơờớởỡợ',
  'uùúủũụ',
  'ưừứửữự',
  'yỳýỷỹỵ',
  'AÀÁẢÃẠ',
  'ĂẰẮẲẴẶ',
  'ÂẦẤẨẪẬ',
  'EÈÉẺẼẸ',
  'ÊỀẾỂỄỆ',
  'IÌÍỈĨỊ',
  'OÒÓỎÕỌ',
  'ÔỒỐỔỖỘ',
  'ƠỜỚỞỠỢ',
  'UÙÚỦŨỤ',
  'ƯỪỨỬỮỰ',
  'YỲÝỶỸỴ',
];

Map<String, String> _buildVnComposePairs() {
  final pairs = <String, String>{};
  for (final group in _vnVowelGroups) {
    final base = group[0];
    for (var t = 0; t < _vnToneMarks.length; t++) {
      pairs['$base${_vnToneMarks[t]}'] = group[t + 1];
    }
  }
  const modifierLinks = <(int baseIdx, String mark, int targetIdx)>[
    (0, '\u0306', 1), // a -> ă
    (0, '\u0302', 2), // a -> â
    (3, '\u0302', 4), // e -> ê
    (6, '\u0302', 7), // o -> ô
    (6, '\u031B', 8), // o -> ơ
    (9, '\u031B', 10), // u -> ư
  ];
  for (final caseOffset in const [0, 12]) {
    for (final (baseIdx, mark, targetIdx) in modifierLinks) {
      final src = _vnVowelGroups[caseOffset + baseIdx];
      final dst = _vnVowelGroups[caseOffset + targetIdx];
      for (var i = 0; i < src.length; i++) {
        pairs['${src[i]}$mark'] = dst[i];
      }
    }
  }
  return pairs;
}

final Map<String, String> _vnComposePairs = _buildVnComposePairs();

/// Chuẩn hoá các tổ hợp nguyên âm + dấu tiếng Việt tách rời (NFD) về dạng
/// dựng sẵn (NFC) mà không xoá dấu (ví dụ `'a\u0300'` -> `'à'`,
/// `'o\u031B\u0301'` -> `'ớ'`, `'a\u0323\u0302'` -> `'ậ'`).
String normalizeVietnameseNfc(String input) {
  if (input.isEmpty) return input;
  final out = StringBuffer();
  String? pending;
  for (final rune in input.runes) {
    final ch = String.fromCharCode(rune);
    if (pending != null) {
      final combined = _vnComposePairs['$pending$ch'];
      if (combined != null) {
        pending = combined;
        continue;
      }
      out.write(pending);
    }
    pending = ch;
  }
  if (pending != null) {
    out.write(pending);
  }
  return out.toString();
}

/// Returns true if [haystack] matches [query] ignoring Vietnamese accents and case.
bool matchesVietnameseQuery(String haystack, String query) {
  final q = normalizeVietnamese(query);
  if (q.isEmpty) return true;
  return normalizeVietnamese(haystack).contains(q);
}

/// Masks money text when Privacy Mode is enabled.
String maskMoneyText(String formattedMoney, bool privacyEnabled) {
  if (!privacyEnabled) return formattedMoney;
  return '•••••••• $vndSign';
}

/// Masks a phone number while keeping prefix and last 2 digits when Privacy Mode is enabled.
String maskPhoneText(String phone, bool privacyEnabled) {
  if (!privacyEnabled || phone.trim().isEmpty) return phone;
  final digits = phone.replaceAll(RegExp(r'[^0-9+]'), '');
  if (digits.length <= 4) return '••••';
  return '${digits.substring(0, 4)} ••• ${digits.substring(digits.length - 2)}';
}

/// Extracts `(lat, lng)` from a Google Maps URL or raw coordinate pair (`20.9123, 105.6789`).
({double lat, double lng})? parseGoogleMapsCoords(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;

  // Patterns: @20.9123,105.6789 | q=20.9123,105.6789 | destination=20.9123,105.6789 | 20.9123, 105.6789
  final patterns = [
    RegExp(r'@(-?\d+\.\d+),(-?\d+\.\d+)'),
    RegExp(r'[?&](?:q|query|destination|ll)=(-?\d+\.\d+)[,%2C+\s]+(-?\d+\.\d+)'),
    RegExp(r'(-?\d+\.\d+)\s*,\s*(-?\d+\.\d+)'),
  ];
  for (final re in patterns) {
    final m = re.firstMatch(text);
    if (m != null) {
      final lat = double.tryParse(m.group(1)!);
      final lng = double.tryParse(m.group(2)!);
      if (lat != null &&
          lng != null &&
          lat >= -90 &&
          lat <= 90 &&
          lng >= -180 &&
          lng <= 180) {
        return (lat: lat, lng: lng);
      }
    }
  }
  return null;
}

/// Region name in the app language. [region] is the saved catalog value
/// ("Miền Bắc", "Miền Trung", "Miền Nam", "Tây Nguyên").
String regionLabel(String region, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (region) {
    'Miền Bắc' => t.regionNorth, // l10n-ignore: catalog value
    'Miền Trung' => t.regionCentral, // l10n-ignore: catalog value
    'Miền Nam' => t.regionSouth, // l10n-ignore: catalog value
    'Tây Nguyên' => t.regionHighlands, // l10n-ignore: catalog value
    _ => region,
  };
}

class VietnamProvince {
  final String name;
  final String region;
  final double lat;
  final double lng;
  final List<String> formerProvinces;

  const VietnamProvince({
    required this.name,
    required this.region,
    required this.lat,
    required this.lng,
    this.formerProvinces = const [],
  });
}

/// Offline catalog of Vietnam's 34 provinces/cities after Resolution 202/2025/QH15
/// with administrative center coordinates per Resolution 60-NQ/TW for CareEngine
/// distance calculation and Open-Meteo weather lookup.
class VietnamLocationCatalog {
  static const List<VietnamProvince> provinces = [
    // Miền Bắc (15)
    VietnamProvince(name: 'Hà Nội', region: 'Miền Bắc', lat: 21.0285, lng: 105.8542),
    VietnamProvince(
      name: 'Hải Phòng',
      region: 'Miền Bắc',
      lat: 20.8449,
      lng: 106.6881,
      formerProvinces: ['Hải Dương'],
    ),
    VietnamProvince(name: 'Quảng Ninh', region: 'Miền Bắc', lat: 20.9510, lng: 107.0748),
    VietnamProvince(
      name: 'Bắc Ninh',
      region: 'Miền Bắc',
      lat: 21.2731,
      lng: 106.1946,
      formerProvinces: ['Bắc Giang'],
    ),
    VietnamProvince(
      name: 'Hưng Yên',
      region: 'Miền Bắc',
      lat: 20.6464,
      lng: 106.0511,
      formerProvinces: ['Thái Bình'],
    ),
    VietnamProvince(
      name: 'Ninh Bình',
      region: 'Miền Bắc',
      lat: 20.2506,
      lng: 105.9745,
      formerProvinces: ['Hà Nam', 'Nam Định'],
    ),
    VietnamProvince(
      name: 'Phú Thọ',
      region: 'Miền Bắc',
      lat: 21.3227,
      lng: 105.4020,
      formerProvinces: ['Vĩnh Phúc', 'Hoà Bình'],
    ),
    VietnamProvince(
      name: 'Thái Nguyên',
      region: 'Miền Bắc',
      lat: 21.5672,
      lng: 105.8252,
      formerProvinces: ['Bắc Kạn'],
    ),
    VietnamProvince(name: 'Lạng Sơn', region: 'Miền Bắc', lat: 21.8537, lng: 106.7615),
    VietnamProvince(
      name: 'Lào Cai',
      region: 'Miền Bắc',
      lat: 21.7168,
      lng: 104.8986,
      formerProvinces: ['Yên Bái'],
    ),
    VietnamProvince(
      name: 'Tuyên Quang',
      region: 'Miền Bắc',
      lat: 21.8236,
      lng: 105.2142,
      formerProvinces: ['Hà Giang'],
    ),
    VietnamProvince(name: 'Cao Bằng', region: 'Miền Bắc', lat: 22.6657, lng: 106.2579),
    VietnamProvince(name: 'Sơn La', region: 'Miền Bắc', lat: 21.3256, lng: 103.9188),
    VietnamProvince(name: 'Điện Biên', region: 'Miền Bắc', lat: 21.3860, lng: 103.0230),
    VietnamProvince(name: 'Lai Châu', region: 'Miền Bắc', lat: 22.3964, lng: 103.4582),

    // Miền Trung (8)
    VietnamProvince(name: 'Thanh Hoá', region: 'Miền Trung', lat: 19.8067, lng: 105.7852),
    VietnamProvince(name: 'Nghệ An', region: 'Miền Trung', lat: 18.6796, lng: 105.6813),
    VietnamProvince(name: 'Hà Tĩnh', region: 'Miền Trung', lat: 18.3428, lng: 105.9057),
    VietnamProvince(
      name: 'Quảng Trị',
      region: 'Miền Trung',
      lat: 17.4689,
      lng: 106.6223,
      formerProvinces: ['Quảng Bình'],
    ),
    VietnamProvince(
      name: 'Huế',
      region: 'Miền Trung',
      lat: 16.4637,
      lng: 107.5909,
      formerProvinces: ['Thừa Thiên Huế'],
    ),
    VietnamProvince(
      name: 'Đà Nẵng',
      region: 'Miền Trung',
      lat: 16.0544,
      lng: 108.2022,
      formerProvinces: ['Quảng Nam'],
    ),
    VietnamProvince(
      name: 'Quảng Ngãi',
      region: 'Miền Trung',
      lat: 15.1214,
      lng: 108.8044,
      formerProvinces: ['Kon Tum'],
    ),
    VietnamProvince(
      name: 'Khánh Hoà',
      region: 'Miền Trung',
      lat: 12.2388,
      lng: 109.1967,
      formerProvinces: ['Ninh Thuận'],
    ),

    // Tây Nguyên (3)
    VietnamProvince(
      name: 'Gia Lai',
      region: 'Tây Nguyên',
      lat: 13.7830,
      lng: 109.2197,
      formerProvinces: ['Bình Định'],
    ),
    VietnamProvince(
      name: 'Đắk Lắk',
      region: 'Tây Nguyên',
      lat: 12.6667,
      lng: 108.0500,
      formerProvinces: ['Phú Yên'],
    ),
    VietnamProvince(
      name: 'Lâm Đồng',
      region: 'Tây Nguyên',
      lat: 11.9404,
      lng: 108.4583,
      formerProvinces: ['Đắk Nông', 'Bình Thuận'],
    ),

    // Miền Nam (8)
    VietnamProvince(
      name: 'TP. Hồ Chí Minh',
      region: 'Miền Nam',
      lat: 10.8231,
      lng: 106.6297,
      formerProvinces: ['Bình Dương', 'Bà Rịa - Vũng Tàu'],
    ),
    VietnamProvince(
      name: 'Đồng Nai',
      region: 'Miền Nam',
      lat: 10.9465,
      lng: 106.8427,
      formerProvinces: ['Bình Phước'],
    ),
    VietnamProvince(
      name: 'Tây Ninh',
      region: 'Miền Nam',
      lat: 10.5360,
      lng: 106.4133,
      formerProvinces: ['Long An'],
    ),
    VietnamProvince(
      name: 'Đồng Tháp',
      region: 'Miền Nam',
      lat: 10.3600,
      lng: 106.3600,
      formerProvinces: ['Tiền Giang'],
    ),
    VietnamProvince(
      name: 'Vĩnh Long',
      region: 'Miền Nam',
      lat: 10.2537,
      lng: 105.9722,
      formerProvinces: ['Bến Tre', 'Trà Vinh'],
    ),
    VietnamProvince(
      name: 'Cần Thơ',
      region: 'Miền Nam',
      lat: 10.0452,
      lng: 105.7469,
      formerProvinces: ['Sóc Trăng', 'Hậu Giang'],
    ),
    VietnamProvince(
      name: 'An Giang',
      region: 'Miền Nam',
      lat: 10.0125,
      lng: 105.0809,
      formerProvinces: ['Kiên Giang'],
    ),
    VietnamProvince(
      name: 'Cà Mau',
      region: 'Miền Nam',
      lat: 9.1768,
      lng: 105.1524,
      formerProvinces: ['Bạc Liêu'],
    ),
  ];

  static const List<({String oldName, String newName})> historicalProvinces = [
    (oldName: 'Hải Dương', newName: 'Hải Phòng'),
    (oldName: 'Bắc Giang', newName: 'Bắc Ninh'),
    (oldName: 'Thái Bình', newName: 'Hưng Yên'),
    (oldName: 'Hà Nam', newName: 'Ninh Bình'),
    (oldName: 'Nam Định', newName: 'Ninh Bình'),
    (oldName: 'Vĩnh Phúc', newName: 'Phú Thọ'),
    (oldName: 'Hoà Bình', newName: 'Phú Thọ'),
    (oldName: 'Bắc Kạn', newName: 'Thái Nguyên'),
    (oldName: 'Yên Bái', newName: 'Lào Cai'),
    (oldName: 'Hà Giang', newName: 'Tuyên Quang'),
    (oldName: 'Quảng Bình', newName: 'Quảng Trị'),
    (oldName: 'Thừa Thiên Huế', newName: 'Huế'),
    (oldName: 'Quảng Nam', newName: 'Đà Nẵng'),
    (oldName: 'Kon Tum', newName: 'Quảng Ngãi'),
    (oldName: 'Ninh Thuận', newName: 'Khánh Hoà'),
    (oldName: 'Bình Định', newName: 'Gia Lai'),
    (oldName: 'Phú Yên', newName: 'Đắk Lắk'),
    (oldName: 'Đắk Nông', newName: 'Lâm Đồng'),
    (oldName: 'Bình Thuận', newName: 'Lâm Đồng'),
    (oldName: 'Bình Dương', newName: 'TP. Hồ Chí Minh'),
    (oldName: 'Bà Rịa - Vũng Tàu', newName: 'TP. Hồ Chí Minh'),
    (oldName: 'Bình Phước', newName: 'Đồng Nai'),
    (oldName: 'Long An', newName: 'Tây Ninh'),
    (oldName: 'Tiền Giang', newName: 'Đồng Tháp'),
    (oldName: 'Bến Tre', newName: 'Vĩnh Long'),
    (oldName: 'Trà Vinh', newName: 'Vĩnh Long'),
    (oldName: 'Sóc Trăng', newName: 'Cần Thơ'),
    (oldName: 'Hậu Giang', newName: 'Cần Thơ'),
    (oldName: 'Kiên Giang', newName: 'An Giang'),
    (oldName: 'Bạc Liêu', newName: 'Cà Mau'),
  ];

  static const Map<String, String> legacyProvinceMap = {
    'Hải Dương': 'Hải Phòng',
    'Bắc Giang': 'Bắc Ninh',
    'Thái Bình': 'Hưng Yên',
    'Hà Nam': 'Ninh Bình',
    'Nam Định': 'Ninh Bình',
    'Vĩnh Phúc': 'Phú Thọ',
    'Hoà Bình': 'Phú Thọ',
    'Hòa Bình': 'Phú Thọ',
    'Bắc Kạn': 'Thái Nguyên',
    'Yên Bái': 'Lào Cai',
    'Hà Giang': 'Tuyên Quang',
    'Quảng Bình': 'Quảng Trị',
    'Thừa Thiên Huế': 'Huế',
    'Thừa Thiên - Huế': 'Huế',
    'Quảng Nam': 'Đà Nẵng',
    'Kon Tum': 'Quảng Ngãi',
    'Ninh Thuận': 'Khánh Hoà',
    'Bình Định': 'Gia Lai',
    'Phú Yên': 'Đắk Lắk',
    'Đắk Nông': 'Lâm Đồng',
    'Bình Thuận': 'Lâm Đồng',
    'Bình Dương': 'TP. Hồ Chí Minh',
    'Bà Rịa - Vũng Tàu': 'TP. Hồ Chí Minh',
    'Bà Rịa – Vũng Tàu': 'TP. Hồ Chí Minh',
    'Bà Rịa Vũng Tàu': 'TP. Hồ Chí Minh',
    'Bình Phước': 'Đồng Nai',
    'Long An': 'Tây Ninh',
    'Tiền Giang': 'Đồng Tháp',
    'Bến Tre': 'Vĩnh Long',
    'Trà Vinh': 'Vĩnh Long',
    'Sóc Trăng': 'Cần Thơ',
    'Hậu Giang': 'Cần Thơ',
    'Kiên Giang': 'An Giang',
    'Bạc Liêu': 'Cà Mau',
    'Thanh Hóa': 'Thanh Hoá',
    'Khánh Hòa': 'Khánh Hoà',
    'TP HCM': 'TP. Hồ Chí Minh',
    'TP.HCM': 'TP. Hồ Chí Minh',
    'TPHCM': 'TP. Hồ Chí Minh',
    'Hồ Chí Minh': 'TP. Hồ Chí Minh',
    'Sài Gòn': 'TP. Hồ Chí Minh',
  };

  static String _normGeo(String input) => normalizeVietnamese(input)
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();

  static String normalizeGeo(String input) => _normGeo(input);

  static final Map<String, VietnamProvince> _provinceByName = {
    for (final p in provinces) p.name: p,
  };

  static final Map<String, String> _normalizedCurrentMap = {
    for (final p in provinces) _normGeo(p.name): p.name,
  };

  static final Map<String, String> _normalizedLegacyMap = {
    for (final e in legacyProvinceMap.entries) _normGeo(e.key): e.value,
  };

  static final List<({String pattern, String target, RegExp regex})>
      _allGeoPatterns = (() {
    final byPattern = <String, ({String target, bool isPrimary})>{};
    void add(String raw, String target, {required bool isPrimary}) {
      final norm = _normGeo(raw);
      if (norm.isEmpty) return;
      final existing = byPattern[norm];
      if (existing == null || (!existing.isPrimary && isPrimary)) {
        byPattern[norm] = (target: target, isPrimary: isPrimary);
      }
    }

    for (final p in provinces) {
      add(p.name, p.name, isPrimary: true);
    }
    const aliases = <({String pattern, String target})>[
      (pattern: 'ho chi minh', target: 'TP. Hồ Chí Minh'),
      (pattern: 'tp hcm', target: 'TP. Hồ Chí Minh'),
      (pattern: 'tphcm', target: 'TP. Hồ Chí Minh'),
      (pattern: 'sai gon', target: 'TP. Hồ Chí Minh'),
      (pattern: 'nam sach', target: 'Hải Phòng'),
    ];
    for (final a in aliases) {
      add(a.pattern, a.target, isPrimary: true);
    }
    for (final e in legacyProvinceMap.entries) {
      add(e.key, e.value, isPrimary: false);
    }

    final list = [
      for (final e in byPattern.entries)
        (
          pattern: e.key,
          target: e.value.target,
          isPrimary: e.value.isPrimary,
          regex: RegExp('(?:^| )${RegExp.escape(e.key)}(?:\$| )'),
        ),
    ];
    list.sort((a, b) {
      final lenCmp = b.pattern.length.compareTo(a.pattern.length);
      if (lenCmp != 0) return lenCmp;
      if (a.isPrimary != b.isPrimary) return a.isPrimary ? -1 : 1;
      return a.pattern.compareTo(b.pattern);
    });
    return [
      for (final item in list)
        (pattern: item.pattern, target: item.target, regex: item.regex),
    ];
  })();

  static String? resolveCurrentProvinceName(String raw) {
    final norm = _normGeo(raw);
    if (norm.isEmpty) return null;
    return _normalizedCurrentMap[norm] ?? _normalizedLegacyMap[norm];
  }

  static String migrateProvinceName(String raw) =>
      resolveCurrentProvinceName(raw) ?? raw.trim();

  static String? matchedFormerProvince(VietnamProvince p, String query) {
    final normQ = _normGeo(query);
    if (normQ.isEmpty ||
        matchesVietnameseQuery(p.name, query) ||
        _normGeo(p.name).contains(normQ)) {
      return null;
    }
    for (final former in p.formerProvinces) {
      if (matchesVietnameseQuery(former, query) ||
          _normGeo(former).contains(normQ)) {
        return former;
      }
    }
    return null;
  }

  static VietnamProvince? _matchGeoPatterns(String normText) {
    if (normText.isEmpty) return null;
    for (final entry in _allGeoPatterns) {
      if (entry.regex.hasMatch(normText)) {
        return _provinceByName[entry.target];
      }
    }
    return null;
  }

  static VietnamProvince? findByText(String text) {
    final norm = _normGeo(text);
    if (norm.isEmpty) return null;

    final exact = resolveCurrentProvinceName(text);
    if (exact != null) return _provinceByName[exact];

    if (text.contains(',')) {
      for (final rawPart in text.split(',').reversed) {
        final part = rawPart.trim();
        if (part.isEmpty) continue;
        final partExact = resolveCurrentProvinceName(part);
        if (partExact != null) return _provinceByName[partExact];
        final partMatch = _matchGeoPatterns(_normGeo(part));
        if (partMatch != null) return partMatch;
      }
    }

    return _matchGeoPatterns(norm);
  }

  /// Great-circle distance in kilometers between two WGS-84 coordinates.
  static double haversineKm(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const r = 6371.0;
    final dLat = (lat2 - lat1) * math.pi / 180.0;
    final dLng = (lng2 - lng1) * math.pi / 180.0;
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1 * math.pi / 180.0) *
            math.cos(lat2 * math.pi / 180.0) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return r * c;
  }
}
