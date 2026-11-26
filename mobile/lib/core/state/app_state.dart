import 'package:flutter/material.dart';
import '../notifications/local_alarm_service.dart';
import '../utils/lunar_calendar.dart';
import '../../features/genealogy/data/genealogy_state.dart';

enum AppSpace {
  personal,
  family,
  clan,
}

enum OptionalModule {
  vehicles,
  education,
  loans,
  health,
  notes,
  mealPlan,
  scholarship,
  genealogyBook,
}

class ModuleMeta {
  final OptionalModule id;
  final String title;
  final String subtitle;
  final IconData icon;

  const ModuleMeta({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
  });
}

class LoveMessage {
  final String id;
  final String sender;
  final String recipient;
  final String message;
  final String timestampLabel;

  const LoveMessage({
    required this.id,
    required this.sender,
    required this.recipient,
    required this.message,
    required this.timestampLabel,
  });
}

class CareSuggestion {
  final String id;
  final String personName;
  final String phone;
  final String reason;
  final String suggestedMessage;
  final bool contacted;

  const CareSuggestion({
    required this.id,
    required this.personName,
    required this.phone,
    required this.reason,
    required this.suggestedMessage,
    this.contacted = false,
  });

  CareSuggestion copyWith({bool? contacted}) => CareSuggestion(
        id: id,
        personName: personName,
        phone: phone,
        reason: reason,
        suggestedMessage: suggestedMessage,
        contacted: contacted ?? this.contacted,
      );
}

class MedicineDose {
  final int alarmId;
  final String title;
  final String timeLabel;
  final String dosage;
  final String memberName;
  final bool taken;
  final String? takenAtLabel;

  const MedicineDose({
    required this.alarmId,
    required this.title,
    required this.timeLabel,
    required this.dosage,
    required this.memberName,
    this.taken = false,
    this.takenAtLabel,
  });

  MedicineDose copyWith({
    bool? taken,
    String? takenAtLabel,
    String? timeLabel,
  }) =>
      MedicineDose(
        alarmId: alarmId,
        title: title,
        timeLabel: timeLabel ?? this.timeLabel,
        dosage: dosage,
        memberName: memberName,
        taken: taken ?? this.taken,
        takenAtLabel: takenAtLabel,
      );
}

class ShoppingItem {
  final String id;
  final String name;
  final String? boughtBy;
  final bool bought;

  const ShoppingItem({
    required this.id,
    required this.name,
    this.boughtBy,
    this.bought = false,
  });

  ShoppingItem copyWith({bool? bought, String? boughtBy}) => ShoppingItem(
        id: id,
        name: name,
        boughtBy: boughtBy ?? this.boughtBy,
        bought: bought ?? this.bought,
      );
}

class ExpenseRecord {
  final String id;
  final String title;
  final int amount;
  final String category;
  final bool isShared;
  final bool isIncome;
  final String date;
  final String? familyId;

  const ExpenseRecord({
    required this.id,
    required this.title,
    required this.amount,
    required this.category,
    required this.isShared,
    this.isIncome = false,
    required this.date,
    this.familyId,
  });

  ExpenseRecord promoteToFamily(String targetFamilyId) => ExpenseRecord(
        id: id,
        title: title,
        amount: amount,
        category: category,
        isShared: true,
        isIncome: isIncome,
        date: date,
        familyId: targetFamilyId,
      );
}

class ParsedQuickExpense {
  final int amount;
  final String description;
  final bool isFamily;

  const ParsedQuickExpense({
    required this.amount,
    required this.description,
    required this.isFamily,
  });
}

class LoanRecord {
  final String id;
  final String title;
  final String lender;
  final int remainingAmount;
  final int monthlyPayment;
  final String dueDate;
  final bool paidThisMonth;

  const LoanRecord({
    required this.id,
    required this.title,
    required this.lender,
    required this.remainingAmount,
    required this.monthlyPayment,
    required this.dueDate,
    this.paidThisMonth = false,
  });

  LoanRecord copyWith({bool? paidThisMonth, int? remainingAmount}) => LoanRecord(
        id: id,
        title: title,
        lender: lender,
        remainingAmount: remainingAmount ?? this.remainingAmount,
        monthlyPayment: monthlyPayment,
        dueDate: dueDate,
        paidThisMonth: paidThisMonth ?? this.paidThisMonth,
      );
}

class VaultDocument {
  final String id;
  final String title;
  final String type;
  final String encryptedSize;
  final String updatedAt;
  final String spaceOwner; // 'FAMILY' | 'PERSONAL'

  const VaultDocument({
    required this.id,
    required this.title,
    required this.type,
    required this.encryptedSize,
    required this.updatedAt,
    this.spaceOwner = 'FAMILY',
  });
}

class EmergencyBreakGlassGrant {
  final String grantedToName;
  final String grantedToRelation;
  final bool active;
  final DateTime expiresAt;

  const EmergencyBreakGlassGrant({
    required this.grantedToName,
    required this.grantedToRelation,
    required this.active,
    required this.expiresAt,
  });

  bool isValidAt(DateTime now) => active && expiresAt.isAfter(now);
}

class VehicleRecord {
  final String id;
  final String name;
  final String plate;
  final String driver;
  final int odometerKm;
  final String inspectionDue;
  final String insuranceDue;
  final bool inspectionBooked;

  const VehicleRecord({
    required this.id,
    required this.name,
    required this.plate,
    required this.driver,
    required this.odometerKm,
    required this.inspectionDue,
    required this.insuranceDue,
    this.inspectionBooked = false,
  });

  VehicleRecord copyWith({bool? inspectionBooked}) => VehicleRecord(
        id: id,
        name: name,
        plate: plate,
        driver: driver,
        odometerKm: odometerKm,
        inspectionDue: inspectionDue,
        insuranceDue: insuranceDue,
        inspectionBooked: inspectionBooked ?? this.inspectionBooked,
      );
}

class VaccineShot {
  final String id;
  final String name;
  final String scheduledDate;
  final bool completed;

  const VaccineShot({
    required this.id,
    required this.name,
    required this.scheduledDate,
    this.completed = false,
  });

  VaccineShot copyWith({bool? completed}) => VaccineShot(
        id: id,
        name: name,
        scheduledDate: scheduledDate,
        completed: completed ?? this.completed,
      );
}

class SharedNote {
  final String id;
  final String title;
  final String content;
  final String updatedBy;

  const SharedNote({
    required this.id,
    required this.title,
    required this.content,
    required this.updatedBy,
  });
}

class CustomCalendarEvent {
  final String id;
  final String title;
  final SolarDate solarDate;
  final String lunarLabel;
  final bool isClanAnniversary;
  final String branch;

  const CustomCalendarEvent({
    required this.id,
    required this.title,
    required this.solarDate,
    required this.lunarLabel,
    this.isClanAnniversary = false,
    this.branch = 'Gia Đình',
  });
}

class ScholarshipAward {
  final String id;
  final String studentName;
  final String achievement;
  final String schoolYear;
  final int rewardAmount;
  final bool claimed;

  const ScholarshipAward({
    required this.id,
    required this.studentName,
    required this.achievement,
    required this.schoolYear,
    required this.rewardAmount,
    this.claimed = true,
  });
}

/// Central synchronized application state for Family Hub & Clan OS.
class FamilyHubState extends ChangeNotifier {
  final LocalAlarmService alarmService;
  final GenealogyState genealogy;

  FamilyHubState({
    LocalAlarmService? alarmService,
    GenealogyState? genealogy,
  })  : alarmService = alarmService ?? MockLocalAlarmService(),
        genealogy = genealogy ?? GenealogyState() {
    this.genealogy.addListener(notifyListeners);
    _scheduleInitialAlarms();
  }

  @override
  void dispose() {
    genealogy.removeListener(notifyListeners);
    super.dispose();
  }

  AppSpace _activeSpace = AppSpace.family;
  bool _isSeniorMode = false;
  int _currentTabIndex = 0;
  String _backendUrl = 'http://10.0.2.2:3000';

  AppSpace get activeSpace => _activeSpace;
  bool get isSeniorMode => _isSeniorMode;
  int get currentTabIndex => _currentTabIndex;
  String get backendUrl => _backendUrl;

  String get spaceTitle {
    switch (_activeSpace) {
      case AppSpace.personal:
        return 'Sổ Cá Nhân (Nguyễn Hùng)';
      case AppSpace.family:
        return 'Tổ Ấm Nhỏ (Hùng & Mai)';
      case AppSpace.clan:
        return 'Đại Tộc Nguyễn Văn (Chi 2)';
    }
  }

  String get spaceHubNavLabel {
    switch (_activeSpace) {
      case AppSpace.personal:
        return 'Cá Nhân';
      case AppSpace.family:
        return 'Gia Đình';
      case AppSpace.clan:
        return 'Dòng Họ';
    }
  }

  void setSpace(AppSpace space) {
    _activeSpace = space;
    notifyListeners();
  }

  void setTabIndex(int index) {
    _currentTabIndex = index;
    notifyListeners();
  }

  void toggleSeniorMode([bool? value]) {
    _isSeniorMode = value ?? !_isSeniorMode;
    notifyListeners();
  }

  void setBackendUrl(String url) {
    _backendUrl = url.trim();
    notifyListeners();
  }

  // ==================== OPTIONAL MODULES ====================
  static const List<ModuleMeta> optionalModulesMeta = [
    ModuleMeta(
      id: OptionalModule.vehicles,
      title: 'Phương Tiện Xe Cộ',
      subtitle: 'Hạn đăng kiểm, bảo hiểm, thay dầu',
      icon: Icons.directions_car,
    ),
    ModuleMeta(
      id: OptionalModule.education,
      title: 'Học Tập & Giáo Dục',
      subtitle: 'Lịch thi, kết nối Quỹ Khuyến Học dòng họ',
      icon: Icons.school,
    ),
    ModuleMeta(
      id: OptionalModule.loans,
      title: 'Quản Lý Khoản Vay & Nợ',
      subtitle: 'Theo dõi dư nợ giảm dần, hạn trả góp',
      icon: Icons.credit_card,
    ),
    ModuleMeta(
      id: OptionalModule.health,
      title: 'Sổ Tiêm Chủng & Tủ Thuốc',
      subtitle: 'Theo dõi tiêm chủng bé (0-5T) & tủ thuốc',
      icon: Icons.medical_services,
    ),
    ModuleMeta(
      id: OptionalModule.notes,
      title: 'Ghi Chú Dùng Chung',
      subtitle: 'Mật khẩu Wifi, mã khóa cửa, dặn dò chung',
      icon: Icons.sticky_note_2,
    ),
    ModuleMeta(
      id: OptionalModule.mealPlan,
      title: 'Kế Hoạch Thực Đơn Tuần',
      subtitle: 'Bữa tối hôm nay & danh sách đi chợ đồng bộ',
      icon: Icons.restaurant_menu,
    ),
    ModuleMeta(
      id: OptionalModule.scholarship,
      title: 'Quỹ Khuyến Học & Sổ Vàng',
      subtitle: 'Khen thưởng học sinh giỏi trong dòng họ',
      icon: Icons.emoji_events,
    ),
    ModuleMeta(
      id: OptionalModule.genealogyBook,
      title: 'Xuất Bản Sách Gia Phả In Ấn',
      subtitle: 'Tổng hợp phả đồ & gia sử theo chi họ',
      icon: Icons.menu_book,
    ),
  ];

  final Map<OptionalModule, bool> _enabledModules = {
    OptionalModule.vehicles: true,
    OptionalModule.education: true,
    OptionalModule.loans: true,
    OptionalModule.health: true,
    OptionalModule.notes: true,
    OptionalModule.mealPlan: true,
    OptionalModule.scholarship: true,
    OptionalModule.genealogyBook: true,
  };

  bool isModuleEnabled(OptionalModule module) => _enabledModules[module] ?? false;

  void toggleModule(OptionalModule module, bool enabled) {
    _enabledModules[module] = enabled;
    notifyListeners();
  }

  // ==================== NHỊP CẦU YÊU THƯƠNG (CORE) ====================
  final List<CareSuggestion> _careSuggestions = [
    const CareSuggestion(
      id: 'care_1',
      personName: 'Mẹ Hoa (ở quê Nam Sách)',
      phone: '0913222444',
      reason:
          'Hôm nay ở quê trời rét đậm 13°C và đã 6 ngày bạn chưa gọi điện hỏi thăm Mẹ Hoa.',
      suggestedMessage:
          'Mẹ ơi quê rét đậm, mẹ nhớ giữ ấm cổ và bật bình nóng lạnh tắm sớm nhé ạ. Tối con xong việc con gọi mẹ nha!',
    ),
    const CareSuggestion(
      id: 'care_2',
      personName: 'Bác Cả Nguyễn Khắc Cường',
      phone: '0912345678',
      reason:
          'Thứ Bảy sắp tới có lễ Giỗ Cụ Thứ Chi 2. Hãy gọi hỏi thăm sức khỏe Bác và bàn chuyện mâm cỗ họ.',
      suggestedMessage:
          'Cháu chào Bác Cả ạ, cuối tuần giỗ Cụ cháu xin phép qua sớm phụ gia đình chuẩn bị ạ!',
    ),
  ];

  final List<LoveMessage> _loveMessages = [
    const LoveMessage(
      id: 'lm_1',
      sender: 'Con Trai (Hùng)',
      recipient: 'Mẹ Hoa',
      message:
          'Mẹ ơi quê rét đậm, mẹ nhớ giữ ấm cổ và ăn cơm đúng giờ nhé ạ. Tối con xong việc con gọi mẹ nha!',
      timestampLabel: 'Hôm nay, 08:30',
    ),
  ];

  List<CareSuggestion> get careSuggestions => List.unmodifiable(_careSuggestions);
  List<LoveMessage> get loveMessages => List.unmodifiable(_loveMessages);

  void markCareContacted(String id) {
    final idx = _careSuggestions.indexWhere((c) => c.id == id);
    if (idx != -1) {
      _careSuggestions[idx] = _careSuggestions[idx].copyWith(contacted: true);
      notifyListeners();
    }
  }

  void sendLoveMessage({
    required String sender,
    required String recipient,
    required String message,
    String? suggestionId,
  }) {
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    _loveMessages.insert(
      0,
      LoveMessage(
        id: 'lm_${now.millisecondsSinceEpoch}',
        sender: sender,
        recipient: recipient,
        message: message.trim(),
        timestampLabel: 'Hôm nay, $hh:$mm',
      ),
    );
    if (suggestionId != null) {
      markCareContacted(suggestionId);
    } else {
      notifyListeners();
    }
  }

  // ==================== MEDICINE & LOCAL ALARMS ====================
  final List<MedicineDose> _medicineDoses = [
    const MedicineDose(
      alarmId: 101,
      title: 'Thuốc Uống Sáng',
      timeLabel: '08:00',
      dosage: '1 viên Amlodipine 5mg (Huyết áp) - Sau ăn sáng',
      memberName: 'Bố Dũng / Ông Nội',
    ),
    const MedicineDose(
      alarmId: 102,
      title: 'Thuốc Uống Tối',
      timeLabel: '20:00',
      dosage: '1 viên Canxi & Vitamin D3 - Sau ăn tối',
      memberName: 'Mẹ Hoa / Bà Nội',
    ),
  ];

  List<MedicineDose> get medicineDoses => List.unmodifiable(_medicineDoses);

  Future<void> _scheduleInitialAlarms() async {
    final now = DateTime.now();
    for (final dose in _medicineDoses) {
      if (!dose.taken) {
        final parts = dose.timeLabel.split(':');
        final h = int.tryParse(parts[0]) ?? 8;
        final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
        await alarmService.scheduleMedicineReminder(
          id: dose.alarmId,
          title: dose.title,
          body: dose.dosage,
          time: DateTime(now.year, now.month, now.day, h, m),
        );
      }
    }
  }

  Future<void> toggleMedicineTaken(int alarmId) async {
    final idx = _medicineDoses.indexWhere((d) => d.alarmId == alarmId);
    if (idx == -1) return;
    final current = _medicineDoses[idx];
    final nextTaken = !current.taken;
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');

    _medicineDoses[idx] = current.copyWith(
      taken: nextTaken,
      takenAtLabel: nextTaken ? '$hh:$mm' : null,
    );

    if (nextTaken) {
      await alarmService.cancelReminder(alarmId);
    } else {
      final parts = current.timeLabel.split(':');
      final h = int.tryParse(parts[0]) ?? 8;
      final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
      await alarmService.scheduleMedicineReminder(
        id: alarmId,
        title: current.title,
        body: current.dosage,
        time: DateTime(now.year, now.month, now.day, h, m),
      );
    }
    notifyListeners();
  }

  // ==================== MEAL PLAN & SHOPPING LIST ====================
  String _tonightDinner = 'Thịt bò xào ớt chuông + Canh cua mồng tơi';
  String _dinnerPlanner = 'Mẹ Mai lên thực đơn';

  final Map<String, String> _weeklyMeals = {
    'Thứ 2': 'Cá kho tộ + Rau muống luộc + Canh chua',
    'Thứ 3': 'Gà rang gừng + Đậu phụ sốt cà chua',
    'Thứ 4': 'Sườn xào chua ngọt + Canh bí xanh tôm',
    'Thứ 5': 'Thịt bò xào ớt chuông + Canh cua mồng tơi',
    'Thứ 6': 'Tôm rim thịt + Cải chip xào nấm',
    'Thứ 7': 'Lẩu gà lá é sum vầy cuối tuần',
    'Chủ Nhật': 'Mâm cỗ Giỗ Cụ tại Nhà thờ Họ',
  };

  final List<ShoppingItem> _shoppingList = [
    const ShoppingItem(
      id: 'sh_1',
      name: '1 vỉ trứng gà ta',
      boughtBy: 'Bố Hùng đã mua',
      bought: true,
    ),
    const ShoppingItem(
      id: 'sh_2',
      name: 'Rau mồng tơi & cua đồng xay',
      bought: false,
    ),
    const ShoppingItem(
      id: 'sh_3',
      name: '300g thịt bò thăn & ớt chuông',
      bought: false,
    ),
  ];

  String get tonightDinner => _tonightDinner;
  String get dinnerPlanner => _dinnerPlanner;
  Map<String, String> get weeklyMeals => Map.unmodifiable(_weeklyMeals);
  List<ShoppingItem> get shoppingList => List.unmodifiable(_shoppingList);

  void toggleShoppingItem(String id) {
    final idx = _shoppingList.indexWhere((s) => s.id == id);
    if (idx != -1) {
      final item = _shoppingList[idx];
      _shoppingList[idx] = item.copyWith(
        bought: !item.bought,
        boughtBy: !item.bought ? 'Đã mua' : null,
      );
      notifyListeners();
    }
  }

  void addShoppingItem(String name) {
    if (name.trim().isEmpty) return;
    _shoppingList.add(ShoppingItem(
      id: 'sh_${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim(),
    ));
    notifyListeners();
  }

  void updateTonightDinner(String menu, {String? planner}) {
    if (menu.trim().isEmpty) return;
    _tonightDinner = menu.trim();
    if (planner != null) _dinnerPlanner = planner;
    notifyListeners();
  }

  // ==================== FINANCES & QUICK-LOG PARSER ====================
  final List<ExpenseRecord> _expenses = [
    const ExpenseRecord(
      id: 'inc_1',
      title: 'Đóng góp Quỹ sinh hoạt tháng 11 (Hùng & Mai)',
      amount: 24000000,
      category: 'Ngân sách',
      isShared: true,
      isIncome: true,
      date: '01/11',
      familyId: 'fam-100',
    ),
    const ExpenseRecord(
      id: 'exp_1',
      title: 'Đi chợ & Bỉm sữa Bé Bắp',
      amount: 520000,
      category: 'Sinh hoạt',
      isShared: true,
      date: 'Hôm nay',
      familyId: 'fam-100',
    ),
    const ExpenseRecord(
      id: 'exp_2',
      title: 'Tiền điện & Nước tháng 11',
      amount: 1450000,
      category: 'Hóa đơn',
      isShared: true,
      date: 'Hôm qua',
      familyId: 'fam-100',
    ),
    const ExpenseRecord(
      id: 'exp_3',
      title: 'Cafe sáng gặp bạn bè',
      amount: 45000,
      category: 'Cá nhân',
      isShared: false,
      date: '24/11',
    ),
    const ExpenseRecord(
      id: 'exp_4',
      title: 'Đóng Quỹ Khuyến Học Đại Tộc',
      amount: 1000000,
      category: 'Dòng họ',
      isShared: true,
      date: '20/11',
      familyId: 'fam-100',
    ),
  ];

  List<ExpenseRecord> get expenses => List.unmodifiable(_expenses);

  int get sharedIncomeTotal => _expenses
      .where((e) => e.isShared && e.isIncome)
      .fold(0, (sum, e) => sum + e.amount);

  int get sharedExpenseTotal => _expenses
      .where((e) => e.isShared && !e.isIncome)
      .fold(0, (sum, e) => sum + e.amount);

  int get sharedBalance => sharedIncomeTotal - sharedExpenseTotal;

  void addExpense(ExpenseRecord record) {
    _expenses.insert(0, record);
    notifyListeners();
  }

  /// Promotes a single personal expense to the shared family budget without
  /// exposing any other personal records (Review Focus #3).
  bool promoteExpenseToFamily(String expenseId, {String targetFamilyId = 'fam-100'}) {
    final idx = _expenses.indexWhere((e) => e.id == expenseId);
    if (idx == -1 || _expenses[idx].isShared) return false;
    _expenses[idx] = _expenses[idx].promoteToFamily(targetFamilyId);
    notifyListeners();
    return true;
  }

  /// Mirrors backend `parseTelegramQuickLog` so users can quick-log Vietnamese
  /// shorthand expenses directly inside the app (e.g. "mua sua cho con 250k quy chung").
  static ParsedQuickExpense? parseQuickExpense(String messageText) {
    final trimmed = messageText.trim();
    if (trimmed.isEmpty) return null;

    final amountRegex = RegExp(
      r'(\d+(?:[.,]\d+)?)\s*(k|nghìn|nghin|tr|triệu|trieu|đ|d|vnd)?\b',
      caseSensitive: false,
    );
    final match = amountRegex.firstMatch(trimmed);
    if (match == null) return null;

    final rawNum = double.tryParse(match.group(1)!.replaceAll(',', '.'));
    if (rawNum == null || rawNum <= 0) return null;

    final unit = (match.group(2) ?? '').toLowerCase();
    int amount;
    if (unit == 'k' || unit == 'nghìn' || unit == 'nghin') {
      amount = (rawNum * 1000).round();
    } else if (unit == 'tr' || unit == 'triệu' || unit == 'trieu') {
      amount = (rawNum * 1000000).round();
    } else {
      amount = rawNum.round();
    }

    final familyRegex = RegExp(
      r'\b(quy chung|quỹ chung|gia dinh|gia đình|chung)\b',
      caseSensitive: false,
    );
    final isFamily = familyRegex.hasMatch(trimmed);

    var description = trimmed
        .replaceFirst(match.group(0)!, '')
        .replaceAll(familyRegex, '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (description.isEmpty) {
      description = 'Chi tiêu nhanh';
    }

    return ParsedQuickExpense(
      amount: amount,
      description: description,
      isFamily: isFamily,
    );
  }

  // ==================== LOANS (OPTIONAL) ====================
  final List<LoanRecord> _loans = [
    const LoanRecord(
      id: 'loan_1',
      title: 'Khoản vay mua Căn hộ A12',
      lender: 'Vietcombank',
      remainingAmount: 640000000,
      monthlyPayment: 8500000,
      dueDate: '05/12/2026',
    ),
    const LoanRecord(
      id: 'loan_2',
      title: 'Trả góp Laptop học tập Cháu Minh',
      lender: '0% Qua thẻ tín dụng',
      remainingAmount: 9600000,
      monthlyPayment: 1600000,
      dueDate: '15/12/2026',
    ),
  ];

  List<LoanRecord> get loans => List.unmodifiable(_loans);

  void toggleLoanPaid(String id) {
    final idx = _loans.indexWhere((l) => l.id == id);
    if (idx != -1) {
      final current = _loans[idx];
      final nextPaid = !current.paidThisMonth;
      _loans[idx] = current.copyWith(
        paidThisMonth: nextPaid,
        remainingAmount: nextPaid
            ? (current.remainingAmount - current.monthlyPayment).clamp(0, 1 << 60)
            : current.remainingAmount + current.monthlyPayment,
      );
      notifyListeners();
    }
  }

  // ==================== VAULT AES-256 & BREAK-GLASS (CORE) ====================
  final List<VaultDocument> _vaultDocs = [
    const VaultDocument(
      id: 'v1',
      title: 'Căn Cước Công Dân (Chủ hộ - Nguyễn Hùng)',
      type: 'CCCD',
      encryptedSize: '1.2 MB (AES-256)',
      updatedAt: '12/10/2026',
    ),
    const VaultDocument(
      id: 'v2',
      title: 'Căn Cước Công Dân (Trần Thị Mai)',
      type: 'CCCD',
      encryptedSize: '1.1 MB (AES-256)',
      updatedAt: '12/10/2026',
    ),
    const VaultDocument(
      id: 'v3',
      title: 'Sổ Đỏ Nhà Đất Thổ Cư Căn hộ A12',
      type: 'Sổ Đỏ',
      encryptedSize: '4.8 MB (AES-256)',
      updatedAt: '05/08/2026',
    ),
    const VaultDocument(
      id: 'v4',
      title: 'Thẻ BHYT & Sổ Bệnh Án Ông Nội',
      type: 'BHYT',
      encryptedSize: '850 KB (AES-256)',
      updatedAt: '19/11/2026',
    ),
  ];

  EmergencyBreakGlassGrant _emergencyGrant = EmergencyBreakGlassGrant(
    grantedToName: 'Trần Thị Mai',
    grantedToRelation: 'Vợ (Quản trị Quỹ)',
    active: false,
    expiresAt: DateTime.now().add(const Duration(hours: 24)),
  );

  List<VaultDocument> get vaultDocs => List.unmodifiable(_vaultDocs);
  EmergencyBreakGlassGrant get emergencyGrant => _emergencyGrant;

  void addVaultDocument(VaultDocument doc) {
    _vaultDocs.insert(0, doc);
    notifyListeners();
  }

  void configureEmergencyBreakGlass({
    required String grantedToName,
    required String grantedToRelation,
    required bool active,
    required Duration duration,
  }) {
    _emergencyGrant = EmergencyBreakGlassGrant(
      grantedToName: grantedToName,
      grantedToRelation: grantedToRelation,
      active: active,
      expiresAt: DateTime.now().add(duration),
    );
    notifyListeners();
  }

  // ==================== HEALTH / VACCINATION (OPTIONAL) ====================
  final List<VaccineShot> _vaccines = [
    const VaccineShot(
      id: 'vac_1',
      name: '6 trong 1 (Mũi nhắc lại 18 tháng)',
      scheduledDate: '12/09/2026',
      completed: true,
    ),
    const VaccineShot(
      id: 'vac_2',
      name: 'Viêm não Nhật Bản (Mũi 2)',
      scheduledDate: '20/10/2026',
      completed: true,
    ),
    const VaccineShot(
      id: 'vac_3',
      name: 'Sởi - Quai bị - Rubella (MMR II)',
      scheduledDate: '10/12/2026',
      completed: false,
    ),
  ];

  List<VaccineShot> get vaccines => List.unmodifiable(_vaccines);

  void toggleVaccine(String id) {
    final idx = _vaccines.indexWhere((v) => v.id == id);
    if (idx != -1) {
      _vaccines[idx] = _vaccines[idx].copyWith(completed: !_vaccines[idx].completed);
      notifyListeners();
    }
  }

  // ==================== VEHICLES (OPTIONAL) ====================
  final List<VehicleRecord> _vehicles = [
    const VehicleRecord(
      id: 'veh_1',
      name: 'Mazda 3 Luxury',
      plate: '30G-882.91',
      driver: 'Bố Hùng',
      odometerKm: 34200,
      inspectionDue: '16/12/2026',
      insuranceDue: '01/03/2027',
    ),
    const VehicleRecord(
      id: 'veh_2',
      name: 'Honda Lead 125',
      plate: '29D2-514.20',
      driver: 'Mẹ Mai',
      odometerKm: 18900,
      inspectionDue: 'Không bắt buộc',
      insuranceDue: '15/05/2027',
    ),
  ];

  List<VehicleRecord> get vehicles => List.unmodifiable(_vehicles);

  void toggleInspectionBooked(String id) {
    final idx = _vehicles.indexWhere((v) => v.id == id);
    if (idx != -1) {
      _vehicles[idx] = _vehicles[idx].copyWith(
        inspectionBooked: !_vehicles[idx].inspectionBooked,
      );
      notifyListeners();
    }
  }

  // ==================== SHARED NOTES (OPTIONAL) ====================
  final List<SharedNote> _sharedNotes = [
    const SharedNote(
      id: 'note_1',
      title: 'Mật Khẩu Wifi & Khóa Cửa Thông Minh',
      content: '• Wifi phòng khách: ToAmHungMai_5G / Pass: HungMai2026@\n• Mã cửa từ (Khách khẩn cấp): *#889922#',
      updatedBy: 'Nguyễn Hùng',
    ),
    const SharedNote(
      id: 'note_2',
      title: 'Số điện thoại Thợ Sửa Điện Nước & Bác Sĩ Nhi',
      content: '• Anh Toàn (Điện nước chung cư): 0988.112.334\n• BS. Minh (Phòng khám Nhi gần nhà): 0912.667.889',
      updatedBy: 'Trần Thị Mai',
    ),
  ];

  List<SharedNote> get sharedNotes => List.unmodifiable(_sharedNotes);

  void addSharedNote(String title, String content) {
    if (title.trim().isEmpty || content.trim().isEmpty) return;
    _sharedNotes.insert(
      0,
      SharedNote(
        id: 'note_${DateTime.now().millisecondsSinceEpoch}',
        title: title.trim(),
        content: content.trim(),
        updatedBy: 'Nguyễn Hùng',
      ),
    );
    notifyListeners();
  }

  // ==================== EDUCATION & SCHOLARSHIP FUND (OPTIONAL) ====================
  final List<ScholarshipAward> _scholarshipAwards = [
    const ScholarshipAward(
      id: 'sch_1',
      studentName: 'Nguyễn Minh An (Cháu Minh - Lớp 7)',
      achievement: 'Học Sinh Giỏi Cấp Quận môn Toán',
      schoolYear: '2025 - 2026',
      rewardAmount: 500000,
      claimed: true,
    ),
    const ScholarshipAward(
      id: 'sch_2',
      studentName: 'Nguyễn Khắc Bảo (Chi 1 - Lớp 12)',
      achievement: 'Đỗ Đại học Bách Khoa Hà Nội',
      schoolYear: '2025 - 2026',
      rewardAmount: 2000000,
      claimed: true,
    ),
  ];

  List<ScholarshipAward> get scholarshipAwards =>
      List.unmodifiable(_scholarshipAwards);

  // ==================== CALENDAR EVENTS (DYNAMIC + CUSTOM) ====================
  final List<CustomCalendarEvent> _customEvents = [
    const CustomCalendarEvent(
      id: 'ev_1',
      title: 'Họp trù bị Ban Trị Sự Dòng Họ',
      solarDate: SolarDate(day: 26, month: 11, year: 2026),
      lunarLabel: '17/10 Âm lịch • 19:30',
      isClanAnniversary: false,
      branch: 'Đại Tôn',
    ),
    const CustomCalendarEvent(
      id: 'ev_2',
      title: 'Tiêm Sởi - Quai bị - Rubella (Bé Bắp)',
      solarDate: SolarDate(day: 10, month: 12, year: 2026),
      lunarLabel: '02/11 Âm lịch • 09:00',
      isClanAnniversary: false,
      branch: 'Y Tế',
    ),
    const CustomCalendarEvent(
      id: 'ev_3',
      title: 'Hạn Đăng Kiểm Mazda 3 (30G-882.91)',
      solarDate: SolarDate(day: 16, month: 12, year: 2026),
      lunarLabel: '08/11 Âm lịch',
      isClanAnniversary: false,
      branch: 'Xe Cộ',
    ),
  ];

  void addCustomEvent(CustomCalendarEvent event) {
    _customEvents.add(event);
    notifyListeners();
  }

  /// Combines custom events with dynamically calculated lunar death anniversaries
  /// from [GenealogyState] using Ho Ngoc Duc's algorithm for [year] & [month].
  List<CustomCalendarEvent> eventsForDate(SolarDate date) {
    final results = <CustomCalendarEvent>[];
    for (final ev in _customEvents) {
      if (ev.solarDate == date) results.add(ev);
    }

    // Check lunar death anniversaries from GenealogyState
    final lunar = VietnameseLunarCalendar.solarToLunar(date);
    for (final m in genealogy.members) {
      if (!m.isAlive && m.deathLunarDay != null && m.deathLunarMonth != null) {
        final solarForLunarYear = VietnameseLunarCalendar.getDeathAnniversarySolar(
          m.deathLunarDay!,
          m.deathLunarMonth!,
          m.deathLunarLeap,
          lunar.year,
        );
        if (solarForLunarYear == date) {
          results.add(CustomCalendarEvent(
            id: 'anniv_${m.id}_${date.year}',
            title: 'Giỗ ${m.relation} (${m.name})',
            solarDate: date,
            lunarLabel:
                '${m.deathLunarDay}/${m.deathLunarMonth}${m.deathLunarLeap ? " nhuận" : ""} Âm lịch • Nhà thờ Họ',
            isClanAnniversary: true,
            branch: m.branch,
          ));
        }
      }
    }

    if (VietnameseLunarCalendar.isFullOrNewMoon(lunar)) {
      results.add(CustomCalendarEvent(
        id: 'moon_${date.year}_${date.month}_${date.day}',
        title: lunar.day == 15
            ? 'Ngày Rằm Tháng ${lunar.month} Âm Lịch'
            : 'Mùng 1 Tháng ${lunar.month} Âm Lịch',
        solarDate: date,
        lunarLabel: lunar.fullLabel,
        isClanAnniversary: false,
        branch: 'Âm Lịch',
      ));
    }

    return results;
  }

  /// Finds the nearest upcoming clan death anniversary from [referenceDate].
  ({ClanMember member, SolarDate solarDate, int daysUntil})? getNextAnniversary(
    DateTime referenceDate,
  ) {
    final today = DateTime(referenceDate.year, referenceDate.month, referenceDate.day);
    ({ClanMember member, SolarDate solarDate, int daysUntil})? best;

    for (final m in genealogy.members) {
      if (!m.isAlive && m.deathLunarDay != null && m.deathLunarMonth != null) {
        final upcoming = VietnameseLunarCalendar.getUpcomingAnniversarySolar(
          m.deathLunarDay!,
          m.deathLunarMonth!,
          m.deathLunarLeap,
          today,
        );
        final diff = upcoming.toDateTime().difference(today).inDays;
        if (best == null || diff < best.daysUntil) {
          best = (member: m, solarDate: upcoming, daysUntil: diff);
        }
      }
    }
    return best;
  }
}

/// InheritedNotifier to provide [FamilyHubState] cleanly without third-party dependencies.
class FamilyHubScope extends InheritedNotifier<FamilyHubState> {
  const FamilyHubScope({
    super.key,
    required FamilyHubState state,
    required super.child,
  }) : super(notifier: state);

  static FamilyHubState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<FamilyHubScope>();
    assert(scope != null, 'No FamilyHubScope found in context');
    return scope!.notifier!;
  }

  static FamilyHubState? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<FamilyHubScope>()?.notifier;
  }
}
