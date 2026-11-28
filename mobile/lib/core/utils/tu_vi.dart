import 'lunar_calendar.dart';

// Tử vi & xem ngày (for reference only): age, element, star and yearly
// limits from the lunar birth year and gender; good/bad days from the
// day's earthly branch and the lunar month. Pure formulas, offline.

const tvCan = ['Giáp', 'Ất', 'Bính', 'Đinh', 'Mậu', 'Kỷ', 'Canh', 'Tân', 'Nhâm', 'Quý'];
const tvChi = ['Tý', 'Sửu', 'Dần', 'Mão', 'Thìn', 'Tỵ', 'Ngọ', 'Mùi', 'Thân', 'Dậu', 'Tuất', 'Hợi'];
const tvGiap = ['Chuột', 'Trâu', 'Hổ', 'Mèo', 'Rồng', 'Rắn', 'Ngựa', 'Dê', 'Khỉ', 'Gà', 'Chó', 'Lợn'];

int chiOfYear(int y) => (y + 8) % 12;
int canOfYear(int y) => (y + 6) % 10;

/// Nạp âm of the 60-year cycle, two years each, from Giáp Tý.
const _napAm = [
  'Hải Trung Kim', 'Lư Trung Hỏa', 'Đại Lâm Mộc', 'Lộ Bàng Thổ', 'Kiếm Phong Kim',
  'Sơn Đầu Hỏa', 'Giản Hạ Thủy', 'Thành Đầu Thổ', 'Bạch Lạp Kim', 'Dương Liễu Mộc',
  'Tuyền Trung Thủy', 'Ốc Thượng Thổ', 'Tích Lịch Hỏa', 'Tùng Bách Mộc', 'Trường Lưu Thủy',
  'Sa Trung Kim', 'Sơn Hạ Hỏa', 'Bình Địa Mộc', 'Bích Thượng Thổ', 'Kim Bạch Kim',
  'Phú Đăng Hỏa', 'Thiên Hà Thủy', 'Đại Trạch Thổ', 'Thoa Xuyến Kim', 'Tang Đố Mộc',
  'Đại Khê Thủy', 'Sa Trung Thổ', 'Thiên Thượng Hỏa', 'Thạch Lựu Mộc', 'Đại Hải Thủy',
];

String napAm(int y) => _napAm[((y - 4) % 60 + 60) % 60 ~/ 2];

/// Kim, Mộc, Thủy, Hỏa or Thổ.
String elementOf(int y) => napAm(y).split(' ').last;

/// Tuổi mụ in lunar year [nowYear].
int tuoiMu(int birthYear, int nowYear) => nowYear - birthYear + 1;

const _starsMale = ['La Hầu', 'Thổ Tú', 'Thủy Diệu', 'Thái Bạch', 'Thái Dương', 'Vân Hán', 'Kế Đô', 'Thái Âm', 'Mộc Đức'];
const _starsFemale = ['Kế Đô', 'Vân Hán', 'Mộc Đức', 'Thái Âm', 'Thổ Tú', 'La Hầu', 'Thái Dương', 'Thái Bạch', 'Thủy Diệu'];

const starNotes = <String, ({String level, String note})>{
  'Thái Dương': (level: 'Tốt', note: 'Sao tốt, công việc hanh thông, nhất là với nam.'),
  'Thái Âm': (level: 'Tốt', note: 'Sao tốt, có lộc, nhất là với nữ.'),
  'Mộc Đức': (level: 'Tốt', note: 'Sao tốt, gia đạo êm ấm, hợp cưới hỏi.'),
  'Thổ Tú': (level: 'Trung', note: 'Hơi xấu: hay gặp chuyện thị phi, đi xa nên cẩn thận.'),
  'Thủy Diệu': (level: 'Trung', note: 'Tốt xấu lẫn lộn: có tài lộc, cẩn thận sông nước, lời ăn tiếng nói.'),
  'Vân Hán': (level: 'Trung', note: 'Hơi xấu: dễ nóng nảy, chú ý sức khoẻ, kiện tụng.'),
  'La Hầu': (level: 'Xấu', note: 'Sao xấu, nhất là với nam: cẩn thận tai tiếng, sức khoẻ.'),
  'Kế Đô': (level: 'Xấu', note: 'Sao xấu, nhất là với nữ: dễ hao tài, buồn phiền.'),
  'Thái Bạch': (level: 'Xấu', note: 'Sao xấu: dễ hao tán tiền bạc, nên chi tiêu chặt chẽ.'),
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
      1 => 'Kim lâu Thân (hại bản thân)',
      3 => 'Kim lâu Thê (hại vợ)',
      6 => 'Kim lâu Tử (hại con)',
      8 => 'Kim lâu Lục súc (hại vật nuôi, làm ăn)',
      _ => null,
    };

const _hoangOc = ['Nhất Cát', 'Nhì Nghi', 'Tam Địa Sát', 'Tứ Tấn Tài', 'Ngũ Thọ Tử', 'Lục Hoang Ốc'];

/// Hoang ốc (for building a house): each ten starts one step on, the
/// units count on from there.
({String name, bool good}) hoangOc(int age) {
  final tens = age ~/ 10;
  final units = age % 10;
  final i = (((tens - 1) + units) % 6 + 6) % 6;
  final name = _hoangOc[i];
  return (name: name, good: i == 0 || i == 1 || i == 3);
}

const _sinh = {'Kim': 'Thủy', 'Thủy': 'Mộc', 'Mộc': 'Hỏa', 'Hỏa': 'Thổ', 'Thổ': 'Kim'};
const _khac = {'Kim': 'Mộc', 'Mộc': 'Thổ', 'Thổ': 'Thủy', 'Thủy': 'Hỏa', 'Hỏa': 'Kim'};

/// Two people's ages side by side: branches (tam hợp, lục hợp, lục xung)
/// and elements (sinh, khắc). Score from −2 to +2.
({int score, List<String> notes}) hopTuoi(int yearA, int yearB) {
  final a = chiOfYear(yearA), b = chiOfYear(yearB);
  final notes = <String>[];
  var score = 0;
  if (a % 4 == b % 4 && a != b) {
    notes.add('Tam hợp (${tvChi[a]} – ${tvChi[b]}): rất hợp.');
    score += 1;
  }
  const lucHop = {0: 1, 1: 0, 2: 11, 11: 2, 3: 10, 10: 3, 4: 9, 9: 4, 5: 8, 8: 5, 6: 7, 7: 6};
  if (lucHop[a] == b) {
    notes.add('Lục hợp (${tvChi[a]} – ${tvChi[b]}): hợp.');
    score += 1;
  }
  if ((a - b).abs() == 6) {
    notes.add('Lục xung (${tvChi[a]} – ${tvChi[b]}): xung khắc, nên nhường nhịn.');
    score -= 1;
  }
  final ea = elementOf(yearA), eb = elementOf(yearB);
  if (_sinh[ea] == eb || _sinh[eb] == ea) {
    notes.add('Mệnh tương sinh ($ea – $eb): tốt.');
    score += 1;
  } else if (_khac[ea] == eb || _khac[eb] == ea) {
    notes.add('Mệnh tương khắc ($ea – $eb): không hợp.');
    score -= 1;
  } else {
    notes.add('Mệnh cùng hành ($ea): bình hoà.');
  }
  if (notes.length == 1) notes.insert(0, 'Hai tuổi không hợp cũng không xung.');
  return (score: score.clamp(-2, 2), notes: notes);
}

// ---------------------------------------------------------------- days

const _gods = ['Thanh Long', 'Minh Đường', 'Thiên Hình', 'Chu Tước', 'Kim Quỹ', 'Thiên Đức',
  'Bạch Hổ', 'Ngọc Đường', 'Thiên Lao', 'Huyền Vũ', 'Tư Mệnh', 'Câu Trần'];
const _goodGods = {'Thanh Long', 'Minh Đường', 'Kim Quỹ', 'Thiên Đức', 'Ngọc Đường', 'Tư Mệnh'};

const _truc = ['Kiến', 'Trừ', 'Mãn', 'Bình', 'Định', 'Chấp', 'Phá', 'Nguy', 'Thành', 'Thu', 'Khai', 'Bế'];
const trucNotes = <String, ({bool good, String note})>{
  'Kiến': (good: true, note: 'Tốt xuất hành, gặp gỡ; kiêng động thổ.'),
  'Trừ': (good: true, note: 'Tốt chữa bệnh, dọn dẹp, bỏ cái cũ.'),
  'Mãn': (good: true, note: 'Tốt cầu tài, cúng lễ; kiêng kiện tụng.'),
  'Bình': (good: true, note: 'Bình thường, hợp sửa sang nhà cửa.'),
  'Định': (good: true, note: 'Tốt cưới hỏi, ký kết, giao dịch.'),
  'Chấp': (good: true, note: 'Tốt xây dựng, trồng cây; kiêng xuất tiền.'),
  'Phá': (good: false, note: 'Xấu: chỉ hợp phá dỡ, chữa bệnh.'),
  'Nguy': (good: false, note: 'Xấu: kiêng việc lớn, đi xa.'),
  'Thành': (good: true, note: 'Rất tốt: khai trương, cưới hỏi, nhập trạch.'),
  'Thu': (good: true, note: 'Tốt thu nợ, nhập kho; kiêng khởi công.'),
  'Khai': (good: true, note: 'Tốt khai trương, nhập học, khởi sự.'),
  'Bế': (good: false, note: 'Xấu: kiêng khởi sự, nên nghỉ ngơi.'),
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
