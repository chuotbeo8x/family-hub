import '../l10n/app_locale.dart';
import 'lunar_calendar.dart';

// Tử vi & xem ngày (for reference only): age, element, star and yearly
// limits from the lunar birth year and gender; good/bad days from the
// day's earthly branch and the lunar month. Pure formulas, offline.

const tvCan = ['Giáp', 'Ất', 'Bính', 'Đinh', 'Mậu', 'Kỷ', 'Canh', 'Tân', 'Nhâm', 'Quý']; // l10n-ignore: lunar calendar term
const tvChi = ['Tý', 'Sửu', 'Dần', 'Mão', 'Thìn', 'Tỵ', 'Ngọ', 'Mùi', 'Thân', 'Dậu', 'Tuất', 'Hợi']; // l10n-ignore: lunar calendar term
/// Zodiac animals in the app language (Vietnamese uses Mèo, not Thỏ).
List<String> get tvGiap => [
      appL10n.zodiacRat,
      appL10n.zodiacOx,
      appL10n.zodiacTiger,
      appL10n.zodiacCat,
      appL10n.zodiacDragon,
      appL10n.zodiacSnake,
      appL10n.zodiacHorse,
      appL10n.zodiacGoat,
      appL10n.zodiacMonkey,
      appL10n.zodiacRooster,
      appL10n.zodiacDog,
      appL10n.zodiacPig,
    ];

int chiOfYear(int y) => (y + 8) % 12;
int canOfYear(int y) => (y + 6) % 10;

/// Nạp âm of the 60-year cycle, two years each, from Giáp Tý.
const _napAm = [
  'Hải Trung Kim', 'Lư Trung Hỏa', 'Đại Lâm Mộc', 'Lộ Bàng Thổ', 'Kiếm Phong Kim', // l10n-ignore: lunar calendar term
  'Sơn Đầu Hỏa', 'Giản Hạ Thuỷ', 'Thành Đầu Thổ', 'Bạch Lạp Kim', 'Dương Liễu Mộc', // l10n-ignore: lunar calendar term
  'Tuyền Trung Thuỷ', 'Ốc Thượng Thổ', 'Tích Lịch Hỏa', 'Tùng Bách Mộc', 'Trường Lưu Thuỷ', // l10n-ignore: lunar calendar term
  'Sa Trung Kim', 'Sơn Hạ Hỏa', 'Bình Địa Mộc', 'Bích Thượng Thổ', 'Kim Bạch Kim', // l10n-ignore: lunar calendar term
  'Phú Đăng Hỏa', 'Thiên Hà Thuỷ', 'Đại Trạch Thổ', 'Thoa Xuyến Kim', 'Tang Đố Mộc', // l10n-ignore: lunar calendar term
  'Đại Khê Thuỷ', 'Sa Trung Thổ', 'Thiên Thượng Hỏa', 'Thạch Lựu Mộc', 'Đại Hải Thuỷ', // l10n-ignore: lunar calendar term
];

String napAm(int y) => _napAm[((y - 4) % 60 + 60) % 60 ~/ 2];

/// Kim, Mộc, Thuỷ, Hỏa or Thổ.
String elementOf(int y) => napAm(y).split(' ').last;

/// Tuổi mụ in lunar year [nowYear].
int tuoiMu(int birthYear, int nowYear) => nowYear - birthYear + 1;

const _starsMale = ['La Hầu', 'Thổ Tú', 'Thuỷ Diệu', 'Thái Bạch', 'Thái Dương', 'Vân Hán', 'Kế Đô', 'Thái Âm', 'Mộc Đức']; // l10n-ignore: lunar calendar term
const _starsFemale = ['Kế Đô', 'Vân Hán', 'Mộc Đức', 'Thái Âm', 'Thổ Tú', 'La Hầu', 'Thái Dương', 'Thái Bạch', 'Thuỷ Diệu']; // l10n-ignore: lunar calendar term

/// Level: 1 good, 0 mixed, -1 bad. Star names stay Vietnamese terms.
Map<String, ({int level, String note})> get starNotes => {
  'Thái Dương': (level: 1, note: appL10n.tuviStarThaiDuong), // l10n-ignore: lunar calendar term
  'Thái Âm': (level: 1, note: appL10n.tuviStarThaiAm), // l10n-ignore: lunar calendar term
  'Mộc Đức': (level: 1, note: appL10n.tuviStarMocDuc), // l10n-ignore: lunar calendar term
  'Thổ Tú': (level: 0, note: appL10n.tuviStarThoTu), // l10n-ignore: lunar calendar term
  'Thuỷ Diệu': (level: 0, note: appL10n.tuviStarThuyDieu), // l10n-ignore: lunar calendar term
  'Vân Hán': (level: 0, note: appL10n.tuviStarVanHan), // l10n-ignore: lunar calendar term
  'La Hầu': (level: -1, note: appL10n.tuviStarLaHau), // l10n-ignore: lunar calendar term
  'Kế Đô': (level: -1, note: appL10n.tuviStarKeDo), // l10n-ignore: lunar calendar term
  'Thái Bạch': (level: -1, note: appL10n.tuviStarThaiBach), // l10n-ignore: lunar calendar term
};

/// Cửu diệu star for a person of tuổi mụ [age].
String starOf(int age, {required bool male}) =>
    (male ? _starsMale : _starsFemale)[((age - 1) % 9 + 9) % 9];

/// Years of Tam tai for someone born in year [birthYear]: the three
/// branches after the group's "dead" one.
List<String> tamTaiBranches(int birthYear) {
  const groups = {
    // Thân Tý Thìn → Dần Mão Thìn …
    8: [2, 3, 4], 0: [2, 3, 4], 4: [2, 3, 4],
    2: [8, 9, 10], 6: [8, 9, 10], 10: [8, 9, 10],
    5: [11, 0, 1], 9: [11, 0, 1], 1: [11, 0, 1],
    11: [5, 6, 7], 3: [5, 6, 7], 7: [5, 6, 7],
  };
  return [for (final c in groups[chiOfYear(birthYear)]!) tvChi[c]];
}

bool isTamTai(int birthYear, int year) =>
    tamTaiBranches(birthYear).contains(tvChi[chiOfYear(year)]);

/// Kim lâu (for weddings): tuổi mụ ÷ 9 leaves 1, 3, 6 or 8.
String? kimLau(int age) => switch (age % 9) {
      1 => appL10n.tuviKimLauThan,
      3 => appL10n.tuviKimLauThe,
      6 => appL10n.tuviKimLauTu,
      8 => appL10n.tuviKimLauLucSuc,
      _ => null,
    };

/// Label of a star level from [starNotes].
String starLevelLabel(int level, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return level > 0 ? t.tuviLevelGood : (level < 0 ? t.tuviLevelBad : t.tuviLevelMid);
}

const _hoangOc = ['Nhất Cát', 'Nhì Nghi', 'Tam Địa Sát', 'Tứ Tấn Tài', 'Ngũ Thọ Tử', 'Lục Hoang Ốc']; // l10n-ignore: lunar calendar term

/// Hoang ốc (for building a house): each ten starts one step on, the
/// units count on from there.
({String name, bool good}) hoangOc(int age) {
  final tens = age ~/ 10;
  final units = age % 10;
  final i = (((tens - 1) + units) % 6 + 6) % 6;
  final name = _hoangOc[i];
  return (name: name, good: i == 0 || i == 1 || i == 3);
}

const _sinh = {'Kim': 'Thuỷ', 'Thuỷ': 'Mộc', 'Mộc': 'Hỏa', 'Hỏa': 'Thổ', 'Thổ': 'Kim'}; // l10n-ignore: lunar calendar term
const _khac = {'Kim': 'Mộc', 'Mộc': 'Thổ', 'Thổ': 'Thuỷ', 'Thuỷ': 'Hỏa', 'Hỏa': 'Kim'}; // l10n-ignore: lunar calendar term

/// Two people's ages side by side: branches (tam hợp, lục hợp, lục xung)
/// and elements (sinh, khắc). Score from −2 to +2.
({int score, List<String> notes}) hopTuoi(int yearA, int yearB) {
  final a = chiOfYear(yearA), b = chiOfYear(yearB);
  final notes = <String>[];
  var score = 0;
  if (a % 4 == b % 4 && a != b) {
    notes.add(appL10n.tuviTamHop(tvChi[a], tvChi[b]));
    score += 1;
  }
  const lucHop = {0: 1, 1: 0, 2: 11, 11: 2, 3: 10, 10: 3, 4: 9, 9: 4, 5: 8, 8: 5, 6: 7, 7: 6};
  if (lucHop[a] == b) {
    notes.add(appL10n.tuviLucHop(tvChi[a], tvChi[b]));
    score += 1;
  }
  if ((a - b).abs() == 6) {
    notes.add(appL10n.tuviLucXung(tvChi[a], tvChi[b]));
    score -= 1;
  }
  final ea = elementOf(yearA), eb = elementOf(yearB);
  if (_sinh[ea] == eb || _sinh[eb] == ea) {
    notes.add(appL10n.tuviElementsSupport(ea, eb));
    score += 1;
  } else if (_khac[ea] == eb || _khac[eb] == ea) {
    notes.add(appL10n.tuviElementsClash(ea, eb));
    score -= 1;
  } else {
    notes.add(appL10n.tuviElementsSame(ea));
  }
  if (notes.length == 1) notes.insert(0, appL10n.tuviNeutral);
  return (score: score.clamp(-2, 2), notes: notes);
}

// ---------------------------------------------------------------- days

const _gods = ['Thanh Long', 'Minh Đường', 'Thiên Hình', 'Chu Tước', 'Kim Quỹ', 'Thiên Đức', // l10n-ignore: lunar calendar term
  'Bạch Hổ', 'Ngọc Đường', 'Thiên Lao', 'Huyền Vũ', 'Tư Mệnh', 'Câu Trần']; // l10n-ignore: lunar calendar term
const _goodGods = {'Thanh Long', 'Minh Đường', 'Kim Quỹ', 'Thiên Đức', 'Ngọc Đường', 'Tư Mệnh'}; // l10n-ignore: lunar calendar term

const _truc = ['Kiến', 'Trừ', 'Mãn', 'Bình', 'Định', 'Chấp', 'Phá', 'Nguy', 'Thành', 'Thu', 'Khai', 'Bế']; // l10n-ignore: lunar calendar term
Map<String, ({bool good, String note})> get trucNotes => {
  'Kiến': (good: true, note: appL10n.tuviTruc01), // l10n-ignore: lunar calendar term
  'Trừ': (good: true, note: appL10n.tuviTruc02), // l10n-ignore: lunar calendar term
  'Mãn': (good: true, note: appL10n.tuviTruc03), // l10n-ignore: lunar calendar term
  'Bình': (good: true, note: appL10n.tuviTruc04), // l10n-ignore: lunar calendar term
  'Định': (good: true, note: appL10n.tuviTruc05), // l10n-ignore: lunar calendar term
  'Chấp': (good: true, note: appL10n.tuviTruc06), // l10n-ignore: lunar calendar term
  'Phá': (good: false, note: appL10n.tuviTruc07), // l10n-ignore: lunar calendar term
  'Nguy': (good: false, note: appL10n.tuviTruc08), // l10n-ignore: lunar calendar term
  'Thành': (good: true, note: appL10n.tuviTruc09), // l10n-ignore: lunar calendar term
  'Thu': (good: true, note: appL10n.tuviTruc10), // l10n-ignore: lunar calendar term
  'Khai': (good: true, note: appL10n.tuviTruc11), // l10n-ignore: lunar calendar term
  'Bế': (good: false, note: appL10n.tuviTruc12), // l10n-ignore: lunar calendar term
};

/// Chi of a solar day.
int chiOfDay(DateTime d) =>
    (VietnameseLunarCalendar.jdFromDate(d.day, d.month, d.year) + 1) % 12;
int canOfDay(DateTime d) =>
    (VietnameseLunarCalendar.jdFromDate(d.day, d.month, d.year) + 9) % 10;

typedef DayReading = ({
  String canChi,
  String god,
  bool hoangDao,
  String truc,
  bool trucGood,
  String trucNote,
  String hours,
  LunarDate lunar,
});

/// Hoàng đạo / hắc đạo (12 thần), trực and good hours of a day.
DayReading readDay(DateTime d) {
  final solar = SolarDate(day: d.day, month: d.month, year: d.year);
  final lunar = VietnameseLunarCalendar.solarToLunar(solar);
  final chi = chiOfDay(d);
  // Thanh Long starts on Tý in months 1 and 7, two branches on each month.
  final start = ((lunar.month - 1) % 6) * 2;
  final god = _gods[((chi - start) % 12 + 12) % 12];
  // Month 1 is Dần (2): Kiến falls on the month's own branch.
  final monthChi = (lunar.month + 1) % 12;
  final truc = _truc[((chi - monthChi) % 12 + 12) % 12];
  return (
    canChi: '${tvCan[canOfDay(d)]} ${tvChi[chi]}',
    god: god,
    hoangDao: _goodGods.contains(god),
    truc: truc,
    trucGood: trucNotes[truc]!.good,
    trucNote: trucNotes[truc]!.note,
    hours: VietnameseLunarCalendar.getAuspiciousHours(solar),
    lunar: lunar,
  );
}

/// The day clashes (lục xung) with someone born in [birthYear].
bool dayClashes(DateTime d, int birthYear) =>
    (chiOfDay(d) - chiOfYear(birthYear)).abs() == 6;
