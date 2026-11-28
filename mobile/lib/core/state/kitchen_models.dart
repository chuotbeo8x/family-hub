import '../utils/vietnamese_utils.dart';

// Bếp nhà: dishes the family cooks (with their ingredients), a menu by real
// date and meal, and a shopping list with quantity and group.

/// A dish the family cooks, with what to buy for it.
class KitchenDish {
  final String id;
  final String name;
  final List<String> ingredients;

  const KitchenDish({
    required this.id,
    required this.name,
    this.ingredients = const [],
  });

  KitchenDish copyWith({String? name, List<String>? ingredients}) => KitchenDish(
        id: id,
        name: name ?? this.name,
        ingredients: ingredients ?? this.ingredients,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'ingredients': ingredients,
      };

  factory KitchenDish.fromJson(Map<String, dynamic> j) => KitchenDish(
        id: j['id'] as String,
        name: j['name'] as String? ?? '',
        ingredients: [
          for (final i in (j['ingredients'] as List? ?? const [])) i.toString()
        ],
      );
}

/// Meals of a day, in order.
const mealSlotLabels = <String, String>{
  'sang': 'Bữa sáng',
  'trua': 'Bữa trưa',
  'toi': 'Bữa tối',
};

/// yyyy-mm-dd key of a day in the menu.
String menuDayKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Monday of the week [d] is in.
DateTime weekStartOf(DateTime d) {
  final day = DateTime(d.year, d.month, d.day);
  return day.subtract(Duration(days: day.weekday - 1));
}

const weekdayNames = {
  1: 'Thứ 2',
  2: 'Thứ 3',
  3: 'Thứ 4',
  4: 'Thứ 5',
  5: 'Thứ 6',
  6: 'Thứ 7',
  7: 'Chủ nhật',
};

/// Groups on the shopping list, in shop order, with words that place an
/// item in them.
const shoppingCategories = <String, List<String>>{
  'Rau củ quả': [
    'rau', 'cải', 'cà chua', 'cà rốt', 'cà tím', 'bí', 'bầu', 'mướp', 'su',
    'hành', 'tỏi', 'gừng', 'sả', 'ớt', 'chanh', 'khoai', 'dứa', 'chuối',
    'táo', 'cam', 'nấm', 'giá', 'mồng tơi', 'muống', 'ngót', 'dưa', 'đậu que',
    'lá', 'me', 'dọc mùng', 'ngô', 'quả', 'trái cây',
  ],
  'Thịt cá trứng': [
    'thịt', 'bò', 'lợn', 'heo', 'gà', 'vịt', 'cá', 'tôm', 'cua', 'mực',
    'sườn', 'trứng', 'giò', 'chả', 'nghêu', 'ngao', 'ốc', 'xương',
  ],
  'Sữa & đồ uống': ['sữa', 'bia', 'nước ngọt', 'nước suối', 'nước khoáng', 'trà', 'cà phê', 'sữa chua'],
  'Đồ khô & gia vị': [
    'gạo', 'mì', 'bún', 'miến', 'phở', 'dầu', 'mắm', 'muối', 'đường', 'hạt nêm',
    'bột', 'tiêu', 'xì dầu', 'tương', 'đậu phụ', 'đậu', 'nước màu', 'nước mắm', 'bánh',
  ],
  'Đồ dùng nhà': [
    'giấy', 'bỉm', 'xà phòng', 'nước rửa', 'bột giặt', 'kem đánh răng',
    'dầu gội', 'túi', 'pin',
  ],
};

const shoppingOtherCategory = 'Khác';

/// The group an item goes in, from its name.
String shoppingCategoryFor(String name) {
  // Whole words with accents: "cá" must not match "cà chua", "bò" not "bột".
  final n = ' ${name.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')} ';
  for (final e in shoppingCategories.entries) {
    for (final w in e.value) {
      if (n.contains(' $w ')) return e.key;
    }
  }
  return shoppingOtherCategory;
}

const _units =
    r'kg|g|gr|gam|lạng|l|lít|ml|bó|quả|trái|hộp|gói|vỉ|chai|lon|túi|cái|con|miếng|cân|củ|nải|bịch|thùng|cây|chục';

/// Reads "cà chua 1kg, 300g thịt bò, hành" into names and quantities.
List<({String name, String quantity})> parseShoppingInput(String raw) {
  final out = <({String name, String quantity})>[];
  for (final part in raw.split(RegExp(r'[,;\n]'))) {
    final t = part.trim();
    if (t.isEmpty) continue;
    final lead = RegExp('^(\\d+(?:[.,]\\d+)?\\s*(?:$_units)?)\\s+(.+)\$',
            caseSensitive: false)
        .firstMatch(t);
    final trail = RegExp('^(.+?)\\s+(\\d+(?:[.,]\\d+)?\\s*(?:$_units)?)\$',
            caseSensitive: false)
        .firstMatch(t);
    if (lead != null) {
      out.add((name: lead.group(2)!.trim(), quantity: lead.group(1)!.trim()));
    } else if (trail != null) {
      out.add((name: trail.group(1)!.trim(), quantity: trail.group(2)!.trim()));
    } else {
      out.add((name: t, quantity: ''));
    }
  }
  return out;
}

/// Same item name, ignoring accents and case.
bool sameShoppingName(String a, String b) =>
    normalizeVietnamese(a).trim().toLowerCase() ==
    normalizeVietnamese(b).trim().toLowerCase();
