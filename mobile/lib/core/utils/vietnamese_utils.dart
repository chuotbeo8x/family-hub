import 'dart:math' as math;

/// Removes Vietnamese diacritics and converts `đ/Đ` to `d` for accent-insensitive search.
String normalizeVietnamese(String input) {
  var s = input.toLowerCase().trim();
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
  return '•••••••• đ';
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

class VietnamProvince {
  final String name;
  final String region;
  final double lat;
  final double lng;

  const VietnamProvince({
    required this.name,
    required this.region,
    required this.lat,
    required this.lng,
  });
}

/// Offline catalog of Vietnam provinces/cities with representative coordinates
/// for CareEngine distance calculation and Open-Meteo weather lookup.
class VietnamLocationCatalog {
  static const List<VietnamProvince> provinces = [
    // Miền Bắc
    VietnamProvince(name: 'Hà Nội', region: 'Miền Bắc', lat: 21.0285, lng: 105.8542),
    VietnamProvince(name: 'Hải Phòng', region: 'Miền Bắc', lat: 20.8449, lng: 106.6881),
    VietnamProvince(name: 'Hải Dương', region: 'Miền Bắc', lat: 20.9373, lng: 106.3146),
    VietnamProvince(name: 'Quảng Ninh', region: 'Miền Bắc', lat: 20.9510, lng: 107.0748),
    VietnamProvince(name: 'Bắc Ninh', region: 'Miền Bắc', lat: 21.1861, lng: 106.0763),
    VietnamProvince(name: 'Bắc Giang', region: 'Miền Bắc', lat: 21.2731, lng: 106.1946),
    VietnamProvince(name: 'Hưng Yên', region: 'Miền Bắc', lat: 20.6464, lng: 106.0511),
    VietnamProvince(name: 'Thái Bình', region: 'Miền Bắc', lat: 20.4463, lng: 106.3366),
    VietnamProvince(name: 'Nam Định', region: 'Miền Bắc', lat: 20.4388, lng: 106.1621),
    VietnamProvince(name: 'Ninh Bình', region: 'Miền Bắc', lat: 20.2506, lng: 105.9745),
    VietnamProvince(name: 'Hà Nam', region: 'Miền Bắc', lat: 20.5411, lng: 105.9229),
    VietnamProvince(name: 'Vĩnh Phúc', region: 'Miền Bắc', lat: 21.3089, lng: 105.6049),
    VietnamProvince(name: 'Phú Thọ', region: 'Miền Bắc', lat: 21.3227, lng: 105.4020),
    VietnamProvince(name: 'Thái Nguyên', region: 'Miền Bắc', lat: 21.5672, lng: 105.8252),
    VietnamProvince(name: 'Hòa Bình', region: 'Miền Bắc', lat: 20.8133, lng: 105.3383),
    VietnamProvince(name: 'Lạng Sơn', region: 'Miền Bắc', lat: 21.8537, lng: 106.7615),
    VietnamProvince(name: 'Lào Cai', region: 'Miền Bắc', lat: 22.4856, lng: 103.9707),
    VietnamProvince(name: 'Sơn La', region: 'Miền Bắc', lat: 21.3256, lng: 103.9188),
    VietnamProvince(name: 'Điện Biên', region: 'Miền Bắc', lat: 21.3860, lng: 103.0230),
    VietnamProvince(name: 'Yên Bái', region: 'Miền Bắc', lat: 21.7168, lng: 104.8986),
    VietnamProvince(name: 'Tuyên Quang', region: 'Miền Bắc', lat: 21.8236, lng: 105.2142),
    VietnamProvince(name: 'Hà Giang', region: 'Miền Bắc', lat: 22.8233, lng: 104.9836),
    VietnamProvince(name: 'Cao Bằng', region: 'Miền Bắc', lat: 22.6657, lng: 106.2579),
    VietnamProvince(name: 'Bắc Kạn', region: 'Miền Bắc', lat: 22.1470, lng: 105.8348),
    VietnamProvince(name: 'Lai Châu', region: 'Miền Bắc', lat: 22.3964, lng: 103.4582),

    // Miền Trung & Tây Nguyên
    VietnamProvince(name: 'Thanh Hóa', region: 'Miền Trung', lat: 19.8067, lng: 105.7852),
    VietnamProvince(name: 'Nghệ An', region: 'Miền Trung', lat: 18.6796, lng: 105.6813),
    VietnamProvince(name: 'Hà Tĩnh', region: 'Miền Trung', lat: 18.3428, lng: 105.9057),
    VietnamProvince(name: 'Quảng Bình', region: 'Miền Trung', lat: 17.4689, lng: 106.6223),
    VietnamProvince(name: 'Quảng Trị', region: 'Miền Trung', lat: 16.8163, lng: 107.1003),
    VietnamProvince(name: 'Huế', region: 'Miền Trung', lat: 16.4637, lng: 107.5909),
    VietnamProvince(name: 'Đà Nẵng', region: 'Miền Trung', lat: 16.0544, lng: 108.2022),
    VietnamProvince(name: 'Quảng Nam', region: 'Miền Trung', lat: 15.5736, lng: 108.4740),
    VietnamProvince(name: 'Quảng Ngãi', region: 'Miền Trung', lat: 15.1214, lng: 108.8044),
    VietnamProvince(name: 'Bình Định', region: 'Miền Trung', lat: 13.7830, lng: 109.2197),
    VietnamProvince(name: 'Phú Yên', region: 'Miền Trung', lat: 13.0955, lng: 109.3209),
    VietnamProvince(name: 'Khánh Hòa', region: 'Miền Trung', lat: 12.2388, lng: 109.1967),
    VietnamProvince(name: 'Ninh Thuận', region: 'Miền Trung', lat: 11.5643, lng: 108.9886),
    VietnamProvince(name: 'Bình Thuận', region: 'Miền Trung', lat: 10.9289, lng: 108.1021),
    VietnamProvince(name: 'Kon Tum', region: 'Tây Nguyên', lat: 14.3497, lng: 108.0005),
    VietnamProvince(name: 'Gia Lai', region: 'Tây Nguyên', lat: 13.9833, lng: 108.0000),
    VietnamProvince(name: 'Đắk Lắk', region: 'Tây Nguyên', lat: 12.6667, lng: 108.0500),
    VietnamProvince(name: 'Đắk Nông', region: 'Tây Nguyên', lat: 12.0042, lng: 107.6907),
    VietnamProvince(name: 'Lâm Đồng', region: 'Tây Nguyên', lat: 11.9404, lng: 108.4583),

    // Miền Nam
    VietnamProvince(name: 'TP. Hồ Chí Minh', region: 'Miền Nam', lat: 10.8231, lng: 106.6297),
    VietnamProvince(name: 'Bình Dương', region: 'Miền Nam', lat: 10.9804, lng: 106.6519),
    VietnamProvince(name: 'Đồng Nai', region: 'Miền Nam', lat: 10.9465, lng: 106.8427),
    VietnamProvince(name: 'Bà Rịa - Vũng Tàu', region: 'Miền Nam', lat: 10.3460, lng: 107.0843),
    VietnamProvince(name: 'Tây Ninh', region: 'Miền Nam', lat: 11.3100, lng: 106.0983),
    VietnamProvince(name: 'Bình Phước', region: 'Miền Nam', lat: 11.5350, lng: 106.8832),
    VietnamProvince(name: 'Long An', region: 'Miền Nam', lat: 10.5360, lng: 106.4133),
    VietnamProvince(name: 'Tiền Giang', region: 'Miền Nam', lat: 10.3600, lng: 106.3600),
    VietnamProvince(name: 'Bến Tre', region: 'Miền Nam', lat: 10.2434, lng: 106.3756),
    VietnamProvince(name: 'Trà Vinh', region: 'Miền Nam', lat: 9.9347, lng: 106.3453),
    VietnamProvince(name: 'Vĩnh Long', region: 'Miền Nam', lat: 10.2537, lng: 105.9722),
    VietnamProvince(name: 'Đồng Tháp', region: 'Miền Nam', lat: 10.4563, lng: 105.6327),
    VietnamProvince(name: 'An Giang', region: 'Miền Nam', lat: 10.3864, lng: 105.4352),
    VietnamProvince(name: 'Kiên Giang', region: 'Miền Nam', lat: 10.0125, lng: 105.0809),
    VietnamProvince(name: 'Cần Thơ', region: 'Miền Nam', lat: 10.0452, lng: 105.7469),
    VietnamProvince(name: 'Hậu Giang', region: 'Miền Nam', lat: 9.7845, lng: 105.4701),
    VietnamProvince(name: 'Sóc Trăng', region: 'Miền Nam', lat: 9.6025, lng: 105.9739),
    VietnamProvince(name: 'Bạc Liêu', region: 'Miền Nam', lat: 9.2941, lng: 105.7278),
    VietnamProvince(name: 'Cà Mau', region: 'Miền Nam', lat: 9.1768, lng: 105.1524),
  ];

  static VietnamProvince? findByText(String text) {
    final norm = normalizeVietnamese(text);
    if (norm.isEmpty) return null;
    for (final p in provinces) {
      final pNorm = normalizeVietnamese(p.name);
      if (norm == pNorm || norm.contains(pNorm)) {
        return p;
      }
    }
    if (norm.contains('sai gon') || norm.contains('hcm')) {
      return provinces.firstWhere((p) => p.name == 'TP. Hồ Chí Minh');
    }
    if (norm.contains('nam sach')) {
      return provinces.firstWhere((p) => p.name == 'Hải Dương');
    }
    return null;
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
