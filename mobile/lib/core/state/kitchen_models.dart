import '../l10n/app_locale.dart';
import '../utils/vietnamese_utils.dart';
import '../utils/date_format.dart';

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
const mealSlotKeys = ['sang', 'trua', 'toi'];

/// "Bữa sáng"; with [short], "Sáng".
String mealSlotLabel(String slot, {bool short = false, AppLocalizations? l10n}) {
  final t = l10n ?? appL10n;
  return switch (slot) {
    'sang' => short ? t.kitchenMealBreakfastShort : t.kitchenMealBreakfast,
    'trua' => short ? t.kitchenMealLunchShort : t.kitchenMealLunch,
    'toi' => short ? t.kitchenMealDinnerShort : t.kitchenMealDinner,
    _ => slot,
  };
}

/// yyyy-mm-dd key of a day in the menu.
String menuDayKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Monday of the week [d] is in.
DateTime weekStartOf(DateTime d) {
  final day = dateOnly(d);
  return DateTime(day.year, day.month, day.day - (day.weekday - 1));
}

/// Groups on the shopping list, in shop order, with words that place an
/// item in them.
const shoppingCategories = <String, List<String>>{
  'Rau củ quả': [ // l10n-ignore: saved tags matched against dish names
    'rau', 'cải', 'cà chua', 'cà rốt', 'cà tím', 'bí', 'bầu', 'mướp', 'su', // l10n-ignore: saved tags matched against dish names
    'hành', 'tỏi', 'gừng', 'sả', 'ớt', 'chanh', 'khoai', 'dứa', 'chuối', // l10n-ignore: saved tags matched against dish names
    'táo', 'cam', 'nấm', 'giá', 'mồng tơi', 'muống', 'ngót', 'dưa', 'đậu que', // l10n-ignore: saved tags matched against dish names
    'lá', 'me', 'dọc mùng', 'ngô', 'quả', 'trái cây', // l10n-ignore: saved tags matched against dish names
  ],
  'Thịt cá trứng': [ // l10n-ignore: saved tags matched against dish names
    'thịt', 'bò', 'lợn', 'heo', 'gà', 'vịt', 'cá', 'tôm', 'cua', 'mực', // l10n-ignore: saved tags matched against dish names
    'sườn', 'trứng', 'giò', 'chả', 'nghêu', 'ngao', 'ốc', 'xương', // l10n-ignore: saved tags matched against dish names
  ],
  'Sữa & đồ uống': ['sữa', 'bia', 'nước ngọt', 'nước suối', 'nước khoáng', 'trà', 'cà phê', 'sữa chua'], // l10n-ignore: saved tags matched against dish names
  'Đồ khô & gia vị': [ // l10n-ignore: saved tags matched against dish names
    'gạo', 'mì', 'bún', 'miến', 'phở', 'dầu', 'mắm', 'muối', 'đường', 'hạt nêm', // l10n-ignore: saved tags matched against dish names
    'bột', 'tiêu', 'xì dầu', 'tương', 'đậu phụ', 'đậu', 'nước màu', 'nước mắm', 'bánh', // l10n-ignore: saved tags matched against dish names
  ],
  'Đồ dùng nhà': [ // l10n-ignore: saved tags matched against dish names
    'giấy', 'bỉm', 'xà phòng', 'nước rửa', 'bột giặt', 'kem đánh răng', // l10n-ignore: saved tags matched against dish names
    'dầu gội', 'túi', 'pin', // l10n-ignore: saved tags matched against dish names
  ],
};

const shoppingOtherCategory = 'Khác'; // l10n-ignore: saved value

/// The name of a shopping group to show. Groups are saved in Vietnamese
/// ([shoppingCategories]); a name not known here is shown as saved.
String shoppingCategoryLabel(String group, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (group) {
    'Rau củ quả' => t.kitchenGroupProduce, // l10n-ignore: saved value
    'Thịt cá trứng' => t.kitchenGroupMeatFish, // l10n-ignore: saved value
    'Sữa & đồ uống' => t.kitchenGroupDrinks, // l10n-ignore: saved value
    'Đồ khô & gia vị' => t.kitchenGroupDryGoods, // l10n-ignore: saved value
    'Đồ dùng nhà' => t.kitchenGroupHousehold, // l10n-ignore: saved value
    shoppingOtherCategory => t.commonOther,
    _ => group,
  };
}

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
    r'kg|g|gr|gam|lạng|l|lít|ml|bó|quả|trái|hộp|gói|vỉ|chai|lon|túi|cái|con|miếng|cân|củ|nải|bịch|thùng|cây|chục'; // l10n-ignore: typed input

/// Reads "cà chua 1kg, 300g thịt bò, hành" into names and quantities.
List<({String name, String quantity})> parseShoppingInput(String raw) {
  final out = <({String name, String quantity})>[];
  for (final part in raw.split(RegExp(r'(?<![0-9]),|,(?![0-9])|[;\n]'))) {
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
