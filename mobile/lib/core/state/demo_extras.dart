part of 'app_state.dart';

// Extra sample data so "Xem thử" shows every case: long lists (enough to
// page with "Xem thêm"), overdue / expiring / done states, all invitation
// kinds… Dates follow today so the cases stay true whenever the app runs.
// Every id starts with `demo_` so tests can tell it from the hand-written
// sample. A real (new) account clears all of this like the rest.

String _timeLabel(DateTime at, DateTime now) {
  final hm =
      '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(at.year, at.month, at.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Hôm nay, $hm';
  if (diff == 1) return 'Hôm qua, $hm';
  return '${formatDdMm(at)}, $hm';
}

extension _DemoExtras on FamilyHubState {
  void _addDemoExtras([DateTime? clock]) {
    final now = clock ?? hubNow();
    final today = DateTime(now.year, now.month, now.day);
    DateTime ago(int days, [int hour = 9, int minute = 0]) => today
        .subtract(Duration(days: days))
        .add(Duration(hours: hour, minutes: minute));
    DateTime ahead(int days, [int hour = 9]) =>
        today.add(Duration(days: days, hours: hour));

    _demoExpenses(today);
    _demoNotifications(now, ago);
    _demoMessages(now, ago);
    _demoTasks(today);
    _demoPlans(today);
    _demoInvitations(now, ago, ahead);
    _demoSplits(ago);
    _demoHealth(today, ago);
    _demoClan(today);
    _demoVault(today);
    _demoVehiclesLoans(today);
    _demoAppliances(today);
    _demoScholarship(ago);
    _demoEducation(today);
    _demoClanFund(ago);
    _demoShopping();
    _demoEvents(today);
  }

  // ---------------------------------------------------------------- Thu chi
  void _demoExpenses(DateTime today) {
    var n = 0;
    void add(String title, int amount, String category, DateTime date,
        {AppSpace space = AppSpace.family,
        bool income = false,
        String note = ''}) {
      _expenses.add(ExpenseRecord(
        id: 'demo_exp_${n++}',
        title: title,
        amount: amount,
        category: category,
        isShared: space == AppSpace.family,
        isIncome: income,
        date: formatDdMmYyyy(date),
        note: note,
        familyId: space == AppSpace.family ? 'fam-100' : null,
        spaceOwner: space,
        // Who paid: spread over the couple and grandma.
        paidBy: space == AppSpace.family
            ? (income ? 'Nguyễn Hùng' : const ['Trần Thị Mai', 'Nguyễn Hùng', 'Trần Thị Mai', 'Bà Nguyễn Thị Hoa'][n % 4])
            : '',
      ));
    }

    // This month: ~35 family records spread over the days so far.
    final days = today.day;
    DateTime d(int i) => DateTime(today.year, today.month, 1 + (i * 7) % days);
    const familySpend = [
      ('Đi chợ sáng', 185000, 'Sinh hoạt', ''),
      ('Mua gạo ST25 bao 10kg', 260000, 'Sinh hoạt', ''),
      (
        'Siêu thị cuối tuần',
        1240000,
        'Sinh hoạt',
        'Mua đồ khô, dầu ăn, nước mắm, giấy vệ sinh và đồ dùng cho cả tháng'
      ),
      ('Rau củ, hoa quả', 145000, 'Sinh hoạt', ''),
      ('Sữa và bỉm cho Bắp', 680000, 'Sinh hoạt', ''),
      ('Thịt cá cho cả tuần', 720000, 'Sinh hoạt', ''),
      ('Gas nấu ăn', 480000, 'Sinh hoạt', ''),
      ('Ăn tối ngoài cả nhà', 950000, 'Sinh hoạt', 'Nhà hàng gần hồ'),
      ('Bánh trái lễ Rằm', 220000, 'Sinh hoạt', ''),
      ('Đi chợ chiều', 165000, 'Sinh hoạt', ''),
      ('Nước uống bình 20L', 120000, 'Sinh hoạt', ''),
      ('Mua đồ ăn sáng', 90000, 'Sinh hoạt', ''),
      ('Siêu thị giữa tháng', 870000, 'Sinh hoạt', ''),
      ('Internet FPT', 250000, 'Hóa đơn', ''),
      ('Điện thoại trả sau', 299000, 'Hóa đơn', ''),
      ('Truyền hình cáp', 180000, 'Hóa đơn', ''),
      ('Phí quản lý chung cư', 1350000, 'Hóa đơn', ''),
      ('Tiền nước', 210000, 'Hóa đơn', ''),
      ('Tiền điện', 1180000, 'Hóa đơn', 'Tháng này bật điều hoà nhiều'),
      ('Khám răng cho An', 450000, 'Y tế', ''),
      ('Thuốc huyết áp cho bà', 380000, 'Y tế', ''),
      ('Vitamin cho Bắp', 260000, 'Y tế', ''),
      ('Học phí tiếng Anh của An', 2400000, 'Học tập', ''),
      ('Sách vở, bút màu', 175000, 'Học tập', ''),
      ('Áo khoác mùa đông cho Bắp', 390000, 'Mua sắm', ''),
      (
        'Nồi chiên không dầu',
        1690000,
        'Mua sắm',
        'Mua online, bảo hành 12 tháng'
      ),
      ('Trả góp laptop của An', 1250000, 'Trả nợ', ''),
      ('Mừng cưới em họ', 1000000, 'Hiếu hỉ', ''),
      ('Phúng viếng bác hàng xóm', 500000, 'Hiếu hỉ', ''),
      ('Sửa máy giặt', 350000, 'Chi khác', ''),
    ];
    for (var i = 0; i < familySpend.length; i++) {
      final e = familySpend[i];
      add(e.$1, e.$2, e.$3, d(i), note: e.$4);
    }
    add('Lương tháng của Hùng', 22000000, 'Lương',
        DateTime(today.year, today.month, 1),
        income: true);
    add('Lương tháng của Mai', 16000000, 'Lương',
        DateTime(today.year, today.month, 1),
        income: true);
    add('Thưởng dự án', 5000000, 'Thưởng', d(5), income: true);
    add('Đóng quỹ chung tháng này', 8000000, 'Quỹ chung',
        DateTime(today.year, today.month, 1),
        income: true);
    add('Bán đồ cũ', 600000, 'Thu khác', d(9), income: true);

    // Personal, this month.
    const personal = [
      ('Cà phê với đồng nghiệp', 75000, 'Cá nhân'),
      ('Cắt tóc', 120000, 'Cá nhân'),
      ('Vé xem phim', 180000, 'Cá nhân'),
      ('Đổ xăng xe SH', 95000, 'Chi khác'),
      ('Gửi xe tháng', 150000, 'Chi khác'),
      ('Sách đọc cuối tuần', 210000, 'Mua sắm'),
      ('Ăn trưa văn phòng', 55000, 'Cá nhân'),
      ('Ăn trưa văn phòng', 60000, 'Cá nhân'),
    ];
    for (var i = 0; i < personal.length; i++) {
      final e = personal[i];
      add(e.$1, e.$2, e.$3, d(i + 3), space: AppSpace.personal);
    }
    add('Tiền làm thêm cuối tuần', 2500000, 'Thu khác', d(4),
        space: AppSpace.personal, income: true);

    // Clan, this month.
    add('Bà con đóng góp theo đinh', 6500000, 'Đóng góp theo đinh/hộ', d(1),
        space: AppSpace.clan, income: true);
    add('Công đức của chi 2', 3000000, 'Công đức', d(2),
        space: AppSpace.clan, income: true);
    add('Mua hương hoa lễ Rằm', 650000, 'Lễ giỗ & cúng tế', d(3),
        space: AppSpace.clan);
    add('Thuê thợ sơn lại cổng từ đường', 4200000, 'Tu sửa từ đường', d(6),
        space: AppSpace.clan, note: 'Sơn chống thấm, làm trong 3 ngày');
    add('Trà nước họp họ', 380000, 'Họp họ', d(7), space: AppSpace.clan);

    // Last month and the two before: fewer records each.
    for (var back = 1; back <= 3; back++) {
      final m = DateTime(today.year, today.month - back, 1);
      final count = back == 1 ? 25 : 8;
      for (var i = 0; i < count; i++) {
        final e = familySpend[(i * 3 + back) % familySpend.length];
        add(e.$1, e.$2, e.$3, DateTime(m.year, m.month, 1 + (i * 5) % 27));
      }
      add('Lương tháng của Hùng', 22000000, 'Lương',
          DateTime(m.year, m.month, 1),
          income: true);
      add('Lương tháng của Mai', 16000000, 'Lương',
          DateTime(m.year, m.month, 1),
          income: true);
    }
    // Budgets: Sinh hoạt goes over, Hóa đơn gets close, Học tập well under.
    _categoryBudgets[AppSpace.family.name] = {
      ..._categoryBudgets[AppSpace.family.name] ?? const {},
      'Sinh hoạt': 6000000,
      'Hóa đơn': 5500000,
      'Học tập': 5000000,
    };
  }

  // ----------------------------------------------------------- Thông báo
  void _demoNotifications(
      DateTime now, DateTime Function(int, [int, int]) ago) {
    const rows = [
      (
        AppSpace.family,
        NotificationPriority.p1Action,
        NotificationCategory.medicine,
        'Bà chưa uống thuốc huyết áp tối',
        'Liều 20:00 chưa được đánh dấu đã uống.'
      ),
      (
        AppSpace.family,
        NotificationPriority.p2Reminder,
        NotificationCategory.finance,
        'Hoá đơn Internet đến hạn',
        'Internet FPT 250.000 đ, hạn ngày 05.'
      ),
      (
        AppSpace.family,
        NotificationPriority.p2Reminder,
        NotificationCategory.task,
        'Việc hôm nay: đổ rác tái chế',
        'Giao cho Nguyễn Minh An.'
      ),
      (
        AppSpace.family,
        NotificationPriority.p3Social,
        NotificationCategory.message,
        'Mai nhắn trong nhóm gia đình',
        'Tối nay ai đón Bắp vậy?'
      ),
      (
        AppSpace.clan,
        NotificationPriority.p2Reminder,
        NotificationCategory.anniversary,
        'Sắp đến giỗ Cụ Khởi',
        'Còn 12 ngày, nhà bác Cường làm cỗ.'
      ),
      (
        AppSpace.family,
        NotificationPriority.p1Action,
        NotificationCategory.care,
        'Huyết áp của bà cao',
        '152/95 mmHg sáng nay. Gọi hỏi thăm.'
      ),
      (
        AppSpace.personal,
        NotificationPriority.p2Reminder,
        NotificationCategory.finance,
        'Kỳ trả góp đồng hồ sắp đến',
        'Còn 3 ngày.'
      ),
      (
        AppSpace.family,
        NotificationPriority.p2Reminder,
        NotificationCategory.security,
        'Hộ chiếu của Mai sắp hết hạn',
        'Hết hạn trong 25 ngày.'
      ),
      (
        AppSpace.clan,
        NotificationPriority.p1Action,
        NotificationCategory.approval,
        'Có người xin vào dòng họ',
        'Nguyễn Văn Bình nhận là con ông Thứ.'
      ),
      (
        AppSpace.family,
        NotificationPriority.p2Reminder,
        NotificationCategory.task,
        'Xe Mazda sắp đến lịch thay dầu',
        'Còn khoảng 300 km.'
      ),
      (
        AppSpace.family,
        NotificationPriority.p3Social,
        NotificationCategory.message,
        'An gửi ảnh trong nhóm gia đình',
        'Ảnh đi dã ngoại cùng lớp.'
      ),
      (
        AppSpace.clan,
        NotificationPriority.p3Social,
        NotificationCategory.message,
        'Bác Cường đăng thông báo mới',
        'Lịch tu sửa cổng từ đường.'
      ),
      (
        AppSpace.family,
        NotificationPriority.p2Reminder,
        NotificationCategory.care,
        'Bắp có lịch tiêm',
        'Mũi sởi nhắc lại, tuần sau.'
      ),
      (
        AppSpace.personal,
        NotificationPriority.p3Social,
        NotificationCategory.task,
        'Đã xong 5 việc tuần này',
        'Còn 2 việc chưa làm.'
      ),
      (
        AppSpace.family,
        NotificationPriority.p2Reminder,
        NotificationCategory.finance,
        'Chi Sinh hoạt đã vượt ngân sách',
        'Vượt khoảng 12% so với mức đặt.'
      ),
    ];
    var n = 0;
    // 45 notifications over the past ~3 weeks; the 30 older ones are read.
    for (var i = 0; i < 45; i++) {
      final r = rows[i % rows.length];
      final at = ago(i ~/ 2, 7 + (i * 5) % 14, (i * 13) % 60);
      _savedNotifications.add(HubNotification(
        id: 'demo_notif_${n++}',
        space: r.$1,
        priority: r.$2,
        category: r.$3,
        title: r.$4,
        body: r.$5,
        createdAtIso: at.toIso8601String(),
        timeLabel: _timeLabel(at, now),
        isRead: i >= 15,
        actionType: r.$3 == NotificationCategory.message
            ? NotificationActionType.openMessages
            : NotificationActionType.none,
        actionTargetId:
            r.$3 == NotificationCategory.message ? 'familyChat' : null,
        actionLabel:
            r.$3 == NotificationCategory.message ? 'Xem tin nhắn' : null,
      ));
    }
  }

  // ------------------------------------------------------------ Tin nhắn
  void _demoMessages(DateTime now, DateTime Function(int, [int, int]) ago) {
    const me = 'm5';
    const people = {
      'm6': 'Trần Thị Mai',
      'm8': 'Nguyễn Minh An',
      'p_hoa': 'Bà Nguyễn Thị Hoa',
      'm4': 'Nguyễn Khắc Cường',
      'p_tuan': 'Nguyễn Minh Tuấn',
      'm7': 'Bà Lê Thị Lan',
      'm3': 'Nguyễn Bá Thứ',
      'm2': 'Nguyễn Khắc Trưởng',
    };
    var n = 0;
    FamilyMessage msg({
      required MessageChannelType channel,
      required String from,
      required String text,
      required DateTime at,
      List<String> readBy = const [],
      List<String> participants = const [],
      String recipient = 'Cả nhà',
      String? threadRootId,
      bool pinned = false,
    }) {
      final m = FamilyMessage(
        id: 'demo_msg_${n++}',
        channel: channel,
        senderPersonId: from,
        senderName: from == me ? 'Nguyễn Hùng' : (people[from] ?? ''),
        recipientName: recipient,
        content: text,
        createdAtIso: at.toIso8601String(),
        timeLabel: _timeLabel(at, now),
        readByPersonIds: readBy.isEmpty ? [from] : readBy,
        participantIds: participants,
        threadRootId: threadRootId,
        isPinned: pinned,
      );
      _familyMessages.add(m);
      return m;
    }

    // Family chat: ~40 messages over two weeks, one with a reply thread.
    const lines = [
      ('m6', 'Tối nay nhà mình ăn cá kho nhé.'),
      ('m8', 'Con về muộn, mọi người cứ ăn trước ạ.'),
      (me, 'Anh mua thêm rau trên đường về.'),
      ('p_hoa', 'Mẹ hôm nay khoẻ, đo huyết áp bình thường.'),
      ('m6', 'Cuối tuần đưa Bắp đi tiêm, ai rảnh đi cùng em?'),
      (me, 'Anh đi được, sáng thứ bảy nhé.'),
      ('m8', 'Bố ơi mai con cần tiền đóng quỹ lớp 200 nghìn.'),
      ('m6', 'Nhớ đóng tiền điện trước ngày 15.'),
      ('p_hoa', 'Các con nhớ mặc ấm, trời trở lạnh rồi.'),
      (me, 'Tối nay anh về muộn, họp đến 8 giờ.'),
    ];
    FamilyMessage? root;
    for (var i = 0; i < 40; i++) {
      final l = lines[i % lines.length];
      final at = ago(14 - i ~/ 3, 7 + (i * 3) % 14, (i * 11) % 60);
      final m = msg(
        channel: MessageChannelType.familyChat,
        from: l.$1,
        text: l.$2,
        at: at,
        // The newest few are unread by me.
        readBy: i < 36 ? ['m5', 'm6', 'm8', 'p_hoa'] : [l.$1],
      );
      if (i == 20) root = m;
    }
    if (root != null) {
      for (final (who, text) in [
        ('m6', 'Mai em xin nghỉ được buổi sáng.'),
        ('m8', 'Con đi cùng được ạ.'),
        (me, 'Vậy cả nhà cùng đi, xong ăn trưa ngoài luôn.'),
      ]) {
        msg(
          channel: MessageChannelType.familyChat,
          from: who,
          text: text,
          at: DateTime.parse(root.createdAtIso)
              .add(const Duration(minutes: 20)),
          threadRootId: root.id,
          readBy: const ['m5', 'm6', 'm8'],
        );
      }
    }

    // Clan board: a pinned notice and a few posts.
    msg(
      channel: MessageChannelType.clanBroadcast,
      from: 'm4',
      text:
          'Kính báo: tu sửa cổng từ đường từ ngày 10, các chi cử người trông coi theo lịch.',
      at: ago(3, 8),
      recipient: 'Toàn thể dòng họ',
      pinned: true,
      readBy: const ['m4', 'p_tuan'],
    );
    for (var i = 0; i < 6; i++) {
      msg(
        channel: MessageChannelType.clanBroadcast,
        from: i.isEven ? 'p_tuan' : 'm3',
        text: i.isEven
            ? 'Chi 2 đã đóng đủ tiền giỗ tổ, nhờ thủ quỹ xác nhận giúp.'
            : 'Năm nay con cháu thi đỗ đại học nhớ báo để ghi sổ khuyến học.',
        at: ago(10 - i, 19),
        recipient: 'Toàn thể dòng họ',
        readBy: const ['m4', 'p_tuan', 'm3', 'm5'],
      );
    }

    // Direct chats with 8 people, a few messages each, some unread.
    var k = 0;
    for (final e in people.entries) {
      final p = [me, e.key];
      for (var j = 0; j < 4; j++) {
        final fromMe = j.isOdd;
        msg(
          channel: MessageChannelType.direct,
          from: fromMe ? me : e.key,
          text: fromMe
              ? 'Vâng, để con thu xếp rồi báo lại ạ.'
              : (j == 0
                  ? 'Cuối tuần này có về quê không?'
                  : 'Nhớ mang giúp ít quà cho các cháu nhé.'),
          at: ago(k + 3 - j, 18 + j),
          participants: p,
          recipient: fromMe ? e.value : 'Nguyễn Hùng',
          // Last message from two of them still unread.
          readBy: (k < 2 && j == 2) ? [e.key] : p,
        );
      }
      k++;
    }
  }

  // ---------------------------------------------------------------- Việc
  void _demoTasks(DateTime today) {
    var n = 0;
    void add(String title, String who, List<String> ids, DateTime due,
        {String rec = 'Một lần',
        List<int> lunar = const [],
        bool done = false,
        AppSpace space = AppSpace.family,
        String category = 'Việc nhà',
        String note = '',
        String? time,
        int? remind,
        List<TaskDone> history = const [],
        bool noDue = false,
        String byName = ''}) {
      _tasks.add(HouseholdTask(
        id: 'demo_task_${n++}',
        title: title,
        assignee: who,
        assigneeIds: ids,
        dueDate: noDue ? '' : formatDdMmYyyy(due),
        dueTime: time,
        remindBefore: remind,
        history: history,
        createdByName: byName,
        recurrence: rec,
        lunarDays: lunar,
        completed: done,
        lastCompletedAt: done ? today.toIso8601String() : null,
        spaceOwner: space,
        category: category,
        note: note,
      ));
    }

    DateTime d(int days) => today.add(Duration(days: days));
    const hung = ('Nguyễn Hùng', ['fm1']);
    const mai = ('Trần Thị Mai', ['fm2']);
    const an = ('Nguyễn Minh An', ['fm3']);
    // Overdue.
    add('Nộp hồ sơ bảo hiểm cho bà', hung.$1, hung.$2, d(-5),
        note: 'Mang theo CCCD và sổ BHYT');
    add('Gọi thợ sửa vòi nước bếp', mai.$1, mai.$2, d(-3));
    add('Trả sách thư viện', an.$1, an.$2, d(-2));
    add('Đóng tiền học thêm', hung.$1, hung.$2, d(-1), category: 'Học tập');
    // Today.
    add('Đổ rác tái chế', an.$1, an.$2, today, rec: 'Hằng tuần');
    add('Tưới cây ban công', mai.$1, mai.$2, today, rec: 'Hằng ngày');
    add('Đón Bắp ở nhà trẻ', hung.$1, hung.$2, today, rec: 'Hằng ngày');
    add('Cho bà uống thuốc tối', mai.$1, mai.$2, today,
        rec: 'Hằng ngày', category: 'Sức khoẻ');
    // Upcoming.
    for (var i = 0; i < 8; i++) {
      final who = [hung, mai, an][i % 3];
      add(
        [
          'Mua quà sinh nhật cho Bắp',
          'Đặt bàn ăn tối cuối tuần',
          'Thay bóng đèn hành lang',
          'Vệ sinh điều hoà',
          'Đi siêu thị lớn',
          'Lau kính cửa sổ',
          'Xếp lại tủ quần áo mùa đông',
          'Kiểm tra bình cứu hoả',
        ][i],
        who.$1,
        who.$2,
        d(2 + i * 3),
      );
    }
    // Done.
    for (var i = 0; i < 6; i++) {
      final who = [mai, an, hung][i % 3];
      add(
        [
          'Giặt chăn ga',
          'Dọn tủ lạnh',
          'Mua thuốc cho bà',
          'Họp phụ huynh',
          'Đóng tiền nước',
          'Rửa xe',
        ][i],
        who.$1,
        who.$2,
        d(-i - 1),
        done: true,
      );
    }
    // No due date, timed with reminders, who-did-it history, end of month.
    add('Sửa bản lề tủ bếp', hung.$1, hung.$2, today, noDue: true, category: 'Sửa chữa');
    add('Dán lại giấy dán tường phòng khách', 'Chưa giao', const [], today, noDue: true, category: 'Sửa chữa');
    add('Mua thêm kệ giày', mai.$1, mai.$2, today, noDue: true, category: 'Mua sắm');
    TaskDone td(String id, String name, int daysAgo, int h) => TaskDone(
        byId: id, byName: name, atIso: today.subtract(Duration(days: daysAgo)).add(Duration(hours: h)).toIso8601String());
    add('Đổ rác', 'Nguyễn Minh An, Nguyễn Hùng', const ['fm3', 'fm1'], today,
        rec: 'Hằng ngày', time: '19:00', remind: 15,
        history: [td('fm3', 'Nguyễn Minh An', 1, 19), td('fm1', 'Nguyễn Hùng', 2, 20), td('fm3', 'Nguyễn Minh An', 3, 19)]);
    add('Đưa bà đi tái khám', hung.$1, hung.$2, d(3), time: '08:00', remind: 60,
        category: 'Việc nhà', byName: 'Trần Thị Mai', note: 'Mang sổ khám và đơn thuốc cũ');
    add('Đóng tiền điện', mai.$1, mai.$2, DateTime(today.year, 1, 31),
        rec: 'Hằng tháng', time: '09:00', remind: 0);
    // Lunar repeating.
    add('Thắp hương mùng 1 và Rằm', mai.$1, mai.$2, today,
        rec: 'Theo ngày âm', lunar: const [1, 15]);
    // Personal.
    add('Gia hạn bảo hiểm xe SH', hung.$1, hung.$2, d(1),
        space: AppSpace.personal);
    add('Đi khám sức khoẻ định kỳ', hung.$1, hung.$2, d(9),
        space: AppSpace.personal, category: 'Sức khoẻ');
    add('Đọc xong cuốn sách tháng này', hung.$1, hung.$2, d(-4),
        space: AppSpace.personal);
    // Clan.
    add('Liên hệ thợ sơn cổng từ đường', 'Nguyễn Khắc Cường', const ['cm1'],
        d(2),
        space: AppSpace.clan);
    add('Tổng hợp danh sách khuyến học', 'Nguyễn Minh Tuấn', const ['cm2'],
        d(-2),
        space: AppSpace.clan);
    add('Gửi thư mời giỗ tổ các chi', 'Nguyễn Hùng', const ['cm3'], d(6),
        space: AppSpace.clan);
    add('Dọn cỏ khu mộ tổ', 'Nguyễn Minh Tuấn', const ['cm2'], d(-8),
        space: AppSpace.clan, done: true);
  }

  // ------------------------------------------------------------ Kế hoạch
  void _demoPlans(DateTime today) {
    PlanStep s(String id, String t, {bool done = false, int? due}) => PlanStep(
        id: id,
        title: t,
        done: done,
        assignee: 'Nguyễn Hùng',
        assigneeId: 'fm1',
        dueDate: due == null ? '' : formatDdMmYyyy(today.add(Duration(days: due))));
    _plans.addAll([
      FamilyPlan(
        id: 'demo_plan_0',
        title: 'Sơn lại phòng ngủ của An',
        startDate: formatDdMmYyyy(today.add(const Duration(days: 20))),
        endDate: formatDdMmYyyy(today.add(const Duration(days: 23))),
        leader: 'Nguyễn Hùng',
        leaderId: 'fm1',
        budgetVnd: 4500000,
        steps: [
          s('demo_ps_0', 'Chọn màu sơn cùng An'),
          s('demo_ps_1', 'Mua sơn và dụng cụ'),
          s('demo_ps_2', 'Dọn đồ ra phòng khách'),
        ],
      ),
      FamilyPlan(
        id: 'demo_plan_1',
        title: 'Chuẩn bị Tết cho cả nhà',
        startDate: formatDdMmYyyy(today.subtract(const Duration(days: 3))),
        endDate: formatDdMmYyyy(today.add(const Duration(days: 40))),
        leader: 'Trần Thị Mai',
        leaderId: 'fm2',
        budgetVnd: 15000000,
        spentVnd: 3200000,
        steps: [
          s('demo_ps_3', 'Lên danh sách quà biếu', done: true, due: -5),
          s('demo_ps_4', 'Đặt bánh chưng', done: true, due: -2),
          s('demo_ps_5', 'Dọn dẹp nhà cửa', due: -1),
          s('demo_ps_6', 'Mua hoa đào', due: 0),
          s('demo_ps_7', 'Sắm quần áo mới cho các con', due: 12),
        ],
      ),
      FamilyPlan(
        id: 'demo_plan_2',
        title: 'Mừng thọ bà 80 tuổi',
        startDate: formatDdMmYyyy(today.subtract(const Duration(days: 40))),
        endDate: formatDdMmYyyy(today.subtract(const Duration(days: 30))),
        leader: 'Nguyễn Hùng',
        leaderId: 'fm1',
        budgetVnd: 12000000,
        spentVnd: 11400000,
        steps: [
          s('demo_ps_8', 'Đặt nhà hàng', done: true),
          s('demo_ps_9', 'Mời họ hàng', done: true),
          s('demo_ps_10', 'In ảnh chân dung tặng bà', done: true),
        ],
      ),
      FamilyPlan(
        id: 'demo_plan_3',
        title: 'Học bơi hè cho An',
        startDate: formatDdMmYyyy(today.subtract(const Duration(days: 120))),
        endDate: formatDdMmYyyy(today.subtract(const Duration(days: 90))),
        leader: 'Trần Thị Mai',
        leaderId: 'fm2',
        closed: true,
        steps: [
          s('demo_ps_11', 'Tìm bể bơi gần nhà', done: true),
          s('demo_ps_12', 'Đăng ký khoá 20 buổi'),
        ],
      ),
      FamilyPlan(
        id: 'demo_plan_4',
        title: 'Tu sửa cổng từ đường',
        startDate: formatDdMmYyyy(today.subtract(const Duration(days: 10))),
        endDate: formatDdMmYyyy(today.add(const Duration(days: 25))),
        leader: 'Nguyễn Khắc Cường',
        leaderId: 'cm1',
        budgetVnd: 60000000,
        spentVnd: 18000000,
        spaceOwner: AppSpace.clan,
        steps: [
          PlanStep(id: 'demo_ps_13', title: 'Xin ý kiến các chi', done: true, assignee: 'Nguyễn Khắc Cường', assigneeId: 'cm1', dueDate: formatDdMmYyyy(today.subtract(const Duration(days: 8)))),
          PlanStep(id: 'demo_ps_14', title: 'Lấy báo giá 3 thợ', assignee: 'Nguyễn Minh Tuấn', assigneeId: 'cm2', dueDate: formatDdMmYyyy(today.subtract(const Duration(days: 2)))),
          PlanStep(id: 'demo_ps_15', title: 'Chốt thợ và đặt cọc', assignee: 'Nguyễn Hùng', assigneeId: 'cm3', dueDate: formatDdMmYyyy(today.add(const Duration(days: 4)))),
          PlanStep(id: 'demo_ps_16', title: 'Làm lễ động thổ', dueDate: formatDdMmYyyy(today.add(const Duration(days: 10)))),
        ],
      ),
    ]);
  }

  // ------------------------------------------------------------- Lời mời
  void _demoInvitations(DateTime now, DateTime Function(int, [int, int]) ago,
      DateTime Function(int, [int]) ahead) {
    var r = 0;
    void rsvp(String invId, String title, AppSpace space, String pid,
        String name, RsvpStatus st,
        {int adults = 1, int kids = 0, String note = ''}) {
      _eventRsvps.add(EventRsvp(
        id: 'demo_rsvp_${r++}',
        eventId: invId,
        eventTitle: title,
        space: space,
        personId: pid,
        personName: name,
        status: st,
        adultsCount: adults,
        childrenCount: kids,
        note: note,
        updatedAtIso: ago(1).toIso8601String(),
      ));
    }

    EventInvitation inv(String id, String title, DateTime at, AppSpace space,
        {required InvitationKind kind,
        String host = 'm5',
        String hostName = 'Nguyễn Hùng',
        required List<String> invitees,
        DateTime? deadline,
        bool locked = false,
        bool cancelled = false,
        String note = ''}) {
      final i = EventInvitation(
        id: id,
        eventKey: id,
        title: title,
        eventDateIso: at.toIso8601String(),
        dateLabel: FamilyHubState.invitationDateLabel(at),
        space: space,
        hostPersonId: host,
        hostName: hostName,
        inviteeIds: invitees,
        deadlineIso: deadline?.toIso8601String(),
        kind: kind,
        locked: locked,
        cancelled: cancelled,
        note: note,
        createdAtIso: ago(5).toIso8601String(),
      );
      _invitations.add(i);
      return i;
    }

    // I host a meal, numbers locked.
    final a = inv(
        'demo_inv_0', 'Đầy tháng cháu Na', ahead(6, 11), AppSpace.family,
        kind: InvitationKind.meal,
        invitees: const ['m6', 'm8', 'p_hoa', 'p_tuan', 'm4'],
        deadline: ahead(3, 0),
        locked: true,
        note: 'Nhà hàng Sen, tầng 2.');
    rsvp(a.id, a.title, a.space, 'm6', 'Trần Thị Mai', RsvpStatus.going,
        adults: 2, kids: 1);
    rsvp(
        a.id, a.title, a.space, 'p_hoa', 'Bà Nguyễn Thị Hoa', RsvpStatus.going);
    rsvp(a.id, a.title, a.space, 'p_tuan', 'Nguyễn Minh Tuấn', RsvpStatus.going,
        adults: 3, kids: 2);
    rsvp(a.id, a.title, a.space, 'm4', 'Nguyễn Khắc Cường', RsvpStatus.declined,
        note: 'Bận việc, gửi quà sau');
    rsvp(a.id, a.title, a.space, 'm8', 'Nguyễn Minh An', RsvpStatus.maybe,
        note: 'Còn đợi lịch thi');

    // Clan meeting, I'm invited and have not answered.
    final b = inv('demo_inv_1', 'Họp họ cuối năm', ahead(10, 19), AppSpace.clan,
        kind: InvitationKind.meeting,
        host: 'm4',
        hostName: 'Nguyễn Khắc Cường',
        invitees: const ['m5', 'p_tuan', 'm3'],
        deadline: ahead(7, 0),
        note: 'Bàn kế hoạch tu sửa và quỹ khuyến học.');
    rsvp(b.id, b.title, b.space, 'p_tuan', 'Nguyễn Minh Tuấn', RsvpStatus.going,
        adults: 1);

    // Trip, reply-by date already passed.
    final c = inv(
        'demo_inv_2', 'Đi Ba Vì cuối tuần', ahead(2, 7), AppSpace.family,
        kind: InvitationKind.other,
        invitees: const ['m6', 'm8'],
        deadline: ago(1, 0));
    rsvp(c.id, c.title, c.space, 'm6', 'Trần Thị Mai', RsvpStatus.going,
        adults: 1, kids: 1);

    // Cancelled gathering.
    inv('demo_inv_3', 'Liên hoan tất niên', ahead(15, 18), AppSpace.family,
        kind: InvitationKind.meal,
        invitees: const ['m6', 'm8', 'p_hoa'],
        cancelled: true);

    // Tomb visit, I'm invited and said maybe.
    final e = inv('demo_inv_4', 'Tảo mộ cuối năm', ahead(20, 6), AppSpace.clan,
        kind: InvitationKind.meeting,
        host: 'p_tuan',
        hostName: 'Nguyễn Minh Tuấn',
        invitees: const ['m5', 'm4', 'm3']);
    rsvp(e.id, e.title, e.space, 'm5', 'Nguyễn Hùng', RsvpStatus.maybe);
  }

  // ------------------------------------------------------------ Chia tiền
  void _demoSplits(DateTime Function(int, [int, int]) ago) {
    const groups = [
      ['Hùng', 'Mai', 'An'],
      ['Hùng', 'Tuấn', 'Cường', 'Bình'],
      ['Mai', 'Lan', 'Hoa', 'Thu', 'Hà'],
      ['Hùng', 'Nam'],
    ];
    const titles = [
      'Ăn lẩu cuối tuần',
      'Karaoke sinh nhật',
      'Đi Tam Đảo',
      'Tiền phòng homestay',
      'Cà phê nhóm bạn',
      'Quà cưới bạn chung',
      'Đi chợ chung',
      'Taxi sân bay',
    ];
    for (var i = 0; i < 25; i++) {
      final names = groups[i % groups.length];
      final total = 300000 + (i * 137000) % 2400000;
      final weights = [
        for (var j = 0; j < names.length; j++)
          (i % 5 == 0 && j == names.length - 1) ? 0.5 : 1.0
      ];
      final amounts = splitAmounts(total, weights);
      // Case by i: settled, one paid all, partly paid, nothing paid yet.
      final advanced = switch (i % 4) {
        0 => amounts,
        1 => [total, for (var j = 1; j < names.length; j++) 0],
        2 => [total ~/ 2, for (var j = 1; j < names.length; j++) 0],
        _ => List.filled(names.length, 0),
      };
      _splits.add(SplitRecord(
        id: 'demo_split_$i',
        title: titles[i % titles.length],
        total: total,
        atIso: ago(i * 3, 20).toIso8601String(),
        shares: [
          for (var j = 0; j < names.length; j++)
            SplitShare(
                name: names[j],
                weight: weights[j],
                amount: amounts[j],
                advanced: advanced[j]),
        ],
      ));
    }
  }

  // ------------------------------------------------------------- Sức khoẻ
  void _demoHealth(DateTime today, DateTime Function(int, [int, int]) ago) {
    const places = [
      'BV Bạch Mai',
      'Phòng khám gia đình',
      'BV Nhi Trung ương',
      'Nha khoa Paris',
      'BV Mắt Hà Nội'
    ];
    const people = [
      ('fm5', 'Bà Nguyễn Thị Hoa', 'Tăng huyết áp, ổn định'),
      ('fm4', 'Bé Bắp', 'Viêm họng nhẹ'),
      ('fm3', 'Nguyễn Minh An', 'Sâu răng, đã trám'),
      ('fm1', 'Nguyễn Hùng', 'Khám sức khoẻ định kỳ, bình thường'),
      ('fm2', 'Trần Thị Mai', 'Cận thị tăng 0,25 độ'),
    ];
    for (var i = 0; i < 25; i++) {
      final p = people[i % people.length];
      _medicalVisits.add(MedicalVisit(
        id: 'demo_mv_$i',
        personId: p.$1,
        personName: p.$2,
        date: formatDdMmYyyy(today.subtract(Duration(days: 9 + i * 11))),
        place: places[i % places.length],
        diagnosis: p.$3,
        note:
            i.isEven ? 'Uống thuốc đủ liều, tái khám nếu còn triệu chứng.' : '',
        nextVisit: i == 0 ? formatDdMmYyyy(today.add(const Duration(days: 4))) : '',
      ));
    }
    // A month of blood pressure for bà, a few high readings.
    for (var i = 0; i < 30; i++) {
      final high = i % 9 == 0;
      _vitals.add(VitalReading(
        id: 'demo_vt_$i',
        personId: 'fm5',
        personName: 'Bà Nguyễn Thị Hoa',
        kind: 'bp',
        value: high ? 152 : 122 + (i * 7) % 14,
        value2: high ? 95 : 76 + (i * 5) % 10,
        atIso: ago(i, 7).toIso8601String(),
      ));
    }
    for (var i = 0; i < 10; i++) {
      _vitals.add(VitalReading(
        id: 'demo_vts_$i',
        personId: 'fm5',
        personName: 'Bà Nguyễn Thị Hoa',
        kind: 'sugar',
        value: i == 3 ? 8.2 : 5.4 + (i % 4) * 0.3,
        atIso: ago(i * 3, 6, 30).toIso8601String(),
      ));
    }
    // Medicines: twice a day with a 7-day log (one missed), a short
    // course ending soon, a count running low.
    String key(DateTime d) => MedicineDose.dayKey(d);
    _medicineDoses.addAll([
      for (final (i, t) in [(0, '07:00'), (1, '19:00')])
        MedicineDose(
          alarmId: 9100 + i,
          title: 'Metformin 500mg',
          timeLabel: t,
          dosage: 'Tiểu đường',
          memberName: 'Bà Nguyễn Thị Hoa',
          memberIds: const ['fm5'],
          groupId: 'demo_mg_metformin',
          mealTiming: 'Sau ăn',
          pillsPerDose: 1,
          takenOn: i == 0 ? key(today) : '',
          takenAtLabel: i == 0 ? '07:10' : null,
          takenBy: i == 0 ? 'Bà Nguyễn Thị Hoa' : '',
        ),
      MedicineDose(
        alarmId: 9102,
        title: 'Amoxicillin 250mg',
        timeLabel: '12:00',
        dosage: 'Kháng sinh, uống hết đợt',
        memberName: 'Bé Bắp',
        memberIds: const ['fm4'],
        groupId: 'demo_mg_amox',
        mealTiming: 'Sau ăn',
        startDate: formatDdMmYyyy(today.subtract(const Duration(days: 4))),
        endDate: formatDdMmYyyy(today.add(const Duration(days: 2))),
      ),
    ]);
    for (var i = 1; i <= 7; i++) {
      final d = today.subtract(Duration(days: i));
      for (final (id, h) in [(9100, 7), (9101, 19)]) {
        if (i == 1 && id == 9101) continue; // forgot yesterday evening
        _medTakes.add(MedTake(
          alarmId: id,
          groupKey: 'demo_mg_metformin',
          day: key(d),
          atIso: DateTime(d.year, d.month, d.day, h, 12).toIso8601String(),
          byName: i.isEven ? 'Trần Thị Mai' : 'Bà Nguyễn Thị Hoa',
        ));
      }
    }
    _medTakes.add(MedTake(
      alarmId: 9100,
      groupKey: 'demo_mg_metformin',
      day: key(today),
      atIso: DateTime(today.year, today.month, today.day, 7, 10).toIso8601String(),
      byName: 'Bà Nguyễn Thị Hoa',
    ));
    _medicineStocks.add(MedicineStock(
      alarmId: 9100,
      pillsLeft: 24,
      perDay: 2,
      countedAtIso: today.subtract(const Duration(days: 7)).toIso8601String(),
    ));

    // Vaccines: done, coming up, overdue.
    _vaccines.addAll([
      VaccineShot(
          id: 'demo_vx_0',
          memberName: 'Bé Bắp',
          name: 'Sởi, quai bị, rubella (nhắc lại)',
          scheduledDate: formatDdMmYyyy(today.add(const Duration(days: 6))),
          memberIds: const ['fm4']),
      VaccineShot(
          id: 'demo_vx_1',
          memberName: 'Bé Bắp',
          name: 'Viêm não Nhật Bản mũi 3',
          scheduledDate: formatDdMmYyyy(today.subtract(const Duration(days: 10))),
          memberIds: const ['fm4']),
      VaccineShot(
          id: 'demo_vx_2',
          memberName: 'Bà Nguyễn Thị Hoa',
          name: 'Cúm mùa',
          scheduledDate: formatDdMmYyyy(today.subtract(const Duration(days: 30))),
          completed: true,
          memberIds: const ['fm5']),
      VaccineShot(
          id: 'demo_vx_3',
          memberName: 'Nguyễn Minh An',
          name: 'HPV mũi 2',
          scheduledDate: formatDdMmYyyy(today.add(const Duration(days: 45))),
          memberIds: const ['fm3']),
    ]);
  }

  // ---------------------------------------------------------------- Két
  void _demoVault(DateTime today) {
    String exp(int days) => formatDdMmYyyy(today.add(Duration(days: days)));
    final rows = <(String, String, String, String)>[
      ('Bằng lái xe B2 (Hùng)', 'Bằng lái', 'PERSONAL', exp(-20)),
      ('Bảo hiểm xe Mazda', 'Bảo hiểm', 'FAMILY', exp(12)),
      ('Đăng kiểm xe Mazda', 'Giấy tờ xe', 'FAMILY', exp(26)),
      ('Hợp đồng thuê kho', 'Hợp đồng thuê nhà', 'FAMILY', exp(-3)),
      ('BHYT Bé Bắp', 'BHYT', 'FAMILY', exp(200)),
      ('BHYT Nguyễn Minh An', 'BHYT', 'FAMILY', exp(5)),
      ('Hộ chiếu Nguyễn Hùng', 'Hộ chiếu', 'PERSONAL', exp(900)),
      ('Hộ chiếu Nguyễn Minh An', 'Hộ chiếu', 'FAMILY', exp(-60)),
      ('Bảo hiểm nhân thọ của Mai', 'Bảo hiểm', 'FAMILY', exp(1500)),
      ('Giấy khai sinh Bé Bắp', 'Khác', 'FAMILY', ''),
      ('Giấy khai sinh Nguyễn Minh An', 'Khác', 'FAMILY', ''),
      ('Sổ hộ khẩu cũ', 'Khác', 'FAMILY', ''),
      ('Giấy đăng ký kết hôn', 'Khác', 'FAMILY', ''),
      ('Bằng tốt nghiệp đại học (Hùng)', 'Khác', 'PERSONAL', ''),
      ('Hợp đồng lao động', 'Khác', 'PERSONAL', exp(300)),
      ('Bằng lái xe A1 (Mai)', 'Bằng lái', 'FAMILY', ''),
      ('Bảo hành tủ lạnh', 'Khác', 'FAMILY', exp(18)),
      ('Gia phả cổ chữ Hán', 'Gia phả cổ', 'CLAN', ''),
      ('Sổ đất từ đường', 'Đất từ đường', 'CLAN', ''),
      ('Biên bản họp họ năm ngoái', 'Biên bản họp họ', 'CLAN', ''),
      ('Ảnh lễ khánh thành từ đường', 'Ảnh tư liệu', 'CLAN', ''),
      ('Sắc phong thời Nguyễn (bản sao)', 'Sắc phong', 'CLAN', ''),
      ('Hợp đồng thuê thợ tu sửa', 'Khác', 'CLAN', exp(40)),
    ];
    for (var i = 0; i < rows.length; i++) {
      final r = rows[i];
      _vaultDocs.add(VaultDocument(
        id: 'demo_vd_$i',
        title: r.$1,
        type: r.$2,
        encryptedSize: '${400 + i * 37} KB · đã khoá',
        updatedAt: formatDdMmYyyy(today.subtract(Duration(days: 5 + i * 9))),
        spaceOwner: r.$3,
        expiryDate: r.$4,
        // Whose paper, from the title.
        ownerName: r.$3 == 'CLAN'
            ? ''
            : (r.$1.contains('Bắp')
                ? 'Bé Bắp'
                : (r.$1.contains('An')
                    ? 'Nguyễn Minh An'
                    : (r.$1.contains('Mai') ? 'Trần Thị Mai' : (r.$1.contains('Hùng') ? 'Nguyễn Hùng' : '')))),
        docNumber: r.$2 == 'Hộ chiếu'
            ? 'C${(1234567 + i * 1111).toString()}'
            : (r.$2 == 'BHYT' ? 'GD4010${(123456789 + i).toString()}' : ''),
      ));
    }
  }

  // ------------------------------------------------------ Xe & vay mượn
  void _demoVehiclesLoans(DateTime today) {
    int odo(String id) => _vehicles
        .firstWhere((v) => v.id == id, orElse: () => _vehicles.first)
        .odometerKm;
    _maintenanceLogs.addAll([
      // Brake pads coming up soon on the Lead.
      MaintenanceLog(
          id: 'demo_mt_0',
          vehicleId: 'veh_2',
          kind: 'Thay má phanh',
          km: odo('veh_2') - 19700,
          nextKm: odo('veh_2') + 300,
          date: formatDdMmYyyy(today.subtract(const Duration(days: 400))),
          cost: 250000),
      // The SH is past its service.
      MaintenanceLog(
          id: 'demo_mt_1',
          vehicleId: 'veh_3',
          kind: 'Bảo dưỡng định kỳ',
          km: odo('veh_3') - 5400,
          nextKm: odo('veh_3') - 400,
          date: formatDdMmYyyy(today.subtract(const Duration(days: 180))),
          cost: 450000,
          note: 'Head Honda Giải Phóng'),
      MaintenanceLog(
          id: 'demo_mt_2',
          vehicleId: 'veh_1',
          kind: 'Thay lọc gió',
          km: odo('veh_1') - 2000,
          nextKm: odo('veh_1') + 8000,
          date: formatDdMmYyyy(today.subtract(const Duration(days: 60))),
          cost: 380000),
    ]);
    // Electric: a car with its own battery, a scooter on battery rent.
    _vehicles.addAll([
      VehicleRecord(
        id: 'demo_veh_ecar',
        name: 'VinFast VF 5',
        plate: '30L-456.78',
        driver: 'Trần Thị Mai',
        driverId: 'fm2',
        kind: 'ecar',
        odometerKm: 11800,
        inspectionDue: formatDdMmYyyy(today.add(const Duration(days: 21))),
        roadFeeDue: formatDdMmYyyy(today.add(const Duration(days: 21))),
        insuranceDue: formatDdMmYyyy(today.add(const Duration(days: 150))),
        batteryWarrantyUntil: formatDdMmYyyy(today.add(const Duration(days: 365 * 7))),
        batteryWarrantyKm: 160000,
        batteryHealth: 96,
        batteryCheckedDate: formatDdMmYyyy(today.subtract(const Duration(days: 40))),
      ),
      VehicleRecord(
        id: 'demo_veh_emoto',
        name: 'VinFast Evo',
        plate: '29MĐ1-208.15',
        driver: 'Nguyễn Minh An',
        driverId: 'fm3',
        kind: 'emoto',
        odometerKm: 5200,
        inspectionDue: '',
        insuranceDue: formatDdMmYyyy(today.add(const Duration(days: 9))),
        batteryRent: 350000,
        batteryRentDay: (today.day + 3 > 28 ? 28 : today.day + 3),
        batteryHealth: 74,
        batteryCheckedDate: formatDdMmYyyy(today.subtract(const Duration(days: 10))),
      ),
    ]);
    _maintenanceLogs.addAll([
      MaintenanceLog(id: 'demo_mt_3', vehicleId: 'demo_veh_ecar', kind: 'Kiểm tra pin và hệ thống điện', km: 0, nextKm: 12000, nextDate: formatDdMmYyyy(today.add(const Duration(days: 10))), date: formatDdMmYyyy(today.subtract(const Duration(days: 355))), cost: 0, note: 'Xưởng dịch vụ VinFast'),
      MaintenanceLog(id: 'demo_mt_4', vehicleId: 'demo_veh_ecar', kind: 'Sạc điện', km: 11500, date: formatDdMmYyyy(today.subtract(const Duration(days: 6))), cost: 210000, note: 'Trạm sạc gần nhà'),
      MaintenanceLog(id: 'demo_mt_5', vehicleId: 'demo_veh_ecar', kind: 'Sạc điện', km: 11200, date: formatDdMmYyyy(today.subtract(const Duration(days: 15))), cost: 185000),
      MaintenanceLog(id: 'demo_mt_6', vehicleId: 'demo_veh_emoto', kind: 'Thuê pin', km: 4900, date: formatDdMmYyyy(today.subtract(const Duration(days: 27))), cost: 350000, note: 'Tháng trước'),
      MaintenanceLog(id: 'demo_mt_7', vehicleId: 'demo_veh_emoto', kind: 'Bảo dưỡng định kỳ', km: 500, nextKm: 5500, nextDate: formatDdMmYyyy(today.add(const Duration(days: 20))), date: formatDdMmYyyy(today.subtract(const Duration(days: 160))), cost: 150000),
      MaintenanceLog(id: 'demo_mt_8', vehicleId: 'veh_1', kind: 'Sửa chữa', km: 33000, date: formatDdMmYyyy(today.subtract(const Duration(days: 75))), cost: 2400000, note: 'Thay ắc quy'),
    ]);
    _loans.addAll([
      LoanRecord(
        id: 'demo_loan_0',
        title: 'Vay anh Tuấn sửa nhà',
        lender: 'Nguyễn Minh Tuấn',
        originalAmount: 30000000,
        remainingAmount: 12000000,
        monthlyPayment: 3000000,
        dueDate: formatDdMmYyyy(today.subtract(const Duration(days: 4))),
        dueDay: 5,
        note: 'Không lãi, trả dần hằng tháng.',
      ),
      LoanRecord(
        id: 'demo_loan_2',
        title: 'Vay mua nhà',
        lender: 'Vietcombank',
        originalAmount: 900000000,
        remainingAmount: 612000000,
        monthlyPayment: 11500000,
        interestRate: 8.5,
        dueDay: today.day <= 28 ? today.day + 2 : 1,
        dueDate: '',
        note: 'Vay 15 năm, lãi thả nổi sau năm thứ 2.',
      ),
      LoanRecord(
        id: 'demo_loan_3',
        title: 'Cho em Lan mượn mở quán',
        lender: 'Trần Thị Lan',
        originalAmount: 50000000,
        remainingAmount: 35000000,
        monthlyPayment: 5000000,
        dueDay: 10,
        direction: 'lend',
        dueDate: '',
        note: 'Không tính lãi, trả dần mỗi tháng.',
      ),
      LoanRecord(
        id: 'demo_loan_4',
        title: 'Cho bạn Dũng mượn',
        lender: 'Phạm Văn Dũng',
        originalAmount: 5000000,
        remainingAmount: 5000000,
        monthlyPayment: 0,
        direction: 'lend',
        dueDate: '',
        spaceOwner: AppSpace.personal,
        note: 'Hẹn trả sau Tết.',
      ),
      LoanRecord(
        id: 'demo_loan_1',
        title: 'Trả góp xe máy cho An',
        lender: 'FE Credit',
        originalAmount: 24000000,
        remainingAmount: 0,
        monthlyPayment: 2000000,
        dueDate: formatDdMmYyyy(today.subtract(const Duration(days: 30))),
        paidThisMonth: true,
        note: 'Đã trả xong.',
      ),
    ]);
  }

  // ------------------------------------------------------------ Gia dụng
  void _demoAppliances(DateTime today) {
    String d(int days) => formatDdMmYyyy(today.add(Duration(days: days)));
    _appliances.addAll([
      HomeAppliance(id: 'demo_ap_0', name: 'Máy lọc nước', brand: 'Karofi 10 lõi', boughtDate: d(-400), warrantyUntil: d(-35), careEveryMonths: 6, careTask: 'Thay lõi lọc số 1, 2, 3', lastCareDate: d(-190), repairerName: 'Anh Sơn Karofi', repairerPhone: '0904111222'),
      HomeAppliance(id: 'demo_ap_1', name: 'Điều hoà phòng ngủ', brand: 'Panasonic 9000BTU', boughtDate: d(-700), warrantyUntil: d(15), careEveryMonths: 6, careTask: 'Vệ sinh điều hoà', lastCareDate: d(-170), repairerName: 'Anh Tuấn điện lạnh', repairerPhone: '0912345678'),
      HomeAppliance(id: 'demo_ap_2', name: 'Tủ lạnh', brand: 'Samsung Inverter 380L', boughtDate: d(-300), warrantyUntil: d(430)),
      HomeAppliance(id: 'demo_ap_3', name: 'Bình nóng lạnh', brand: 'Ariston 30L', boughtDate: d(-1100), warrantyUntil: d(-370), careEveryMonths: 12, careTask: 'Xả cặn, thay thanh magie', lastCareDate: d(-300)),
      HomeAppliance(id: 'demo_ap_4', name: 'Robot hút bụi', brand: 'Ecovacs T20', boughtDate: d(-90), warrantyUntil: d(275), careEveryMonths: 3, careTask: 'Thay chổi và màng lọc', lastCareDate: d(-60)),
      HomeAppliance(id: 'demo_ap_5', name: 'Tivi phòng khách', brand: 'Sony 55 inch', boughtDate: d(-500), warrantyUntil: d(230)),
    ]);
    _applianceRepairs.addAll([
      ApplianceRepair(id: 'demo_rp_0', applianceId: 'demo_ap_0', date: d(-190), issue: 'Thay lõi lọc số 1, 2, 3', repairer: 'Anh Sơn Karofi', cost: 450000, isCare: true),
      ApplianceRepair(id: 'demo_rp_1', applianceId: 'demo_ap_0', date: d(-120), issue: 'Rò nước ở van', repairer: 'Anh Sơn Karofi', cost: 150000),
      ApplianceRepair(id: 'demo_rp_2', applianceId: 'demo_ap_1', date: d(-170), issue: 'Vệ sinh điều hoà', repairer: 'Anh Tuấn điện lạnh', cost: 200000, isCare: true),
      ApplianceRepair(id: 'demo_rp_3', applianceId: 'demo_ap_1', date: d(-340), issue: 'Nạp ga', repairer: 'Anh Tuấn điện lạnh', cost: 350000),
      ApplianceRepair(id: 'demo_rp_4', applianceId: 'demo_ap_3', date: d(-300), issue: 'Xả cặn, thay thanh magie', repairer: 'Thợ điện nước', cost: 250000, isCare: true),
      ApplianceRepair(id: 'demo_rp_5', applianceId: 'ap_2', date: d(-45), issue: 'Không vắt được', repairer: 'Chú Bình sửa máy giặt', cost: 600000, note: 'Thay dây curoa'),
      ApplianceRepair(id: 'demo_rp_6', applianceId: 'ap_2', date: d(-260), issue: 'Kêu to khi vắt', repairer: 'Chú Bình sửa máy giặt', cost: 300000),
    ]);
  }

  // ------------------------------------------------------------ Khuyến học
  void _demoScholarship(DateTime Function(int, [int, int]) ago) {
    const r = 'sr_2025';
    const y = '2025–2026';
    final awards = [
      ('Nguyễn Thị Thu', 'hsg_tinh', 'môn Hoá học', 500000, true),
      ('Nguyễn Văn Nam', 'dai_hoc', 'Đại học Y Hà Nội', 1000000, true),
      ('Nguyễn Minh Khôi', 'hsg_huyen', 'môn Tiếng Anh', 300000, false),
      ('Nguyễn Ngọc Lan', 'hsg_truong', 'lớp 5A', 200000, false),
      ('Nguyễn Đức Huy', 'thu_khoa', 'thủ khoa khối A00 tỉnh Hải Phòng', 2000000, false),
      ('Nguyễn Bảo Châu', 'hsg_qg', 'môn Toán, giải Ba', 1000000, false),
    ];
    for (var i = 0; i < awards.length; i++) {
      final w = awards[i];
      _scholarshipAwards.add(ScholarshipAward(
        id: 'demo_aw_$i',
        studentName: w.$1,
        category: w.$2,
        achievement: w.$3,
        schoolYear: y,
        rewardAmount: w.$4,
        claimed: w.$5,
        roundId: r,
      ));
    }
    final subs = [
      ('Nguyễn Hoàng Anh', 'p_tuan', 'Nguyễn Minh Tuấn', 'hsg_huyen', 'môn Vật lý', 'pending', ''),
      ('Nguyễn Thảo My', 'm3', 'Nguyễn Bá Thứ', 'hsg_truong', 'lớp 3B', 'pending', ''),
      ('Nguyễn Gia Bảo', 'm4', 'Nguyễn Khắc Cường', 'dai_hoc', 'Đại học Kinh tế Quốc dân', 'pending', ''),
      ('Bé Bắp', 'm5', 'Nguyễn Hùng', 'khac', 'Bé ngoan mầm non', 'rejected', 'Mầm non chưa nằm trong quy chế, để năm sau nhé.'),
    ];
    for (var i = 0; i < subs.length; i++) {
      final x = subs[i];
      _scholarshipSubmissions.add(ScholarshipSubmission(
        id: 'demo_ss_$i',
        studentName: x.$1,
        submittedById: x.$2,
        submittedBy: x.$3,
        category: x.$4,
        achievement: x.$5,
        status: x.$6,
        reviewNote: x.$7,
        schoolYear: y,
        roundId: r,
        submittedAtIso: ago(2 + i, 20).toIso8601String(),
      ));
    }
  }

  // ------------------------------------------------------------- Học tập
  void _demoEducation(DateTime today) {
    String d(int days) => formatDdMmYyyy(today.add(Duration(days: days)));
    _studentProfiles.add(const StudentProfile(
      personId: 'fm4',
      school: 'Mầm non Hoa Sen',
      className: 'Lớp Chồi 2',
      teacherName: 'Cô Lê Minh Thư',
      teacherPhone: '0912888999',
    ));
    _termResults.addAll(const [
      TermResult(id: 'demo_tr_0', personId: 'fm3', schoolYear: '2023–2024', term: 'Cả năm', average: 7.6, rating: 'Khá'),
      TermResult(id: 'demo_tr_1', personId: 'fm3', schoolYear: '2024–2025', term: 'Học kỳ I', average: 7.9, rating: 'Khá'),
      TermResult(id: 'demo_tr_2', personId: 'fm3', schoolYear: '2024–2025', term: 'Cả năm', average: 8.2, rating: 'Tốt'),
    ]);
    const past = [
      ('Kiểm tra giữa kỳ I', 'Toán', -20, '9,0'),
      ('Kiểm tra giữa kỳ I', 'Ngữ văn', -19, '7,5'),
      ('Kiểm tra giữa kỳ I', 'Tiếng Anh', -18, ''),
      ('Thi thử Olympic Toán', 'Toán', -45, 'Giải Nhì cấp trường'),
    ];
    for (var i = 0; i < past.length; i++) {
      final e = past[i];
      _examSchedules.add(ExamSchedule(
        id: 'demo_ex_$i',
        studentName: 'Nguyễn Minh An',
        memberIds: const ['fm3'],
        title: e.$1,
        subject: e.$2,
        examDate: d(e.$3),
        time: '07:30',
        result: e.$4,
      ));
    }
    _examSchedules.add(ExamSchedule(
      id: 'demo_ex_next',
      studentName: 'Nguyễn Minh An',
      memberIds: const ['fm3'],
      title: 'Kiểm tra 15 phút',
      subject: 'Vật lý',
      examDate: d(2),
      time: '09:00',
    ));
    _schoolFees.addAll([
      SchoolFee(id: 'demo_sf_0', personId: 'fm4', title: 'Học phí mầm non', amount: 3500000, dueDate: d(3), repeat: 'monthly'),
      SchoolFee(id: 'demo_sf_1', personId: 'fm3', title: 'Quỹ lớp học kỳ I', amount: 300000, dueDate: d(-2)),
      SchoolFee(id: 'demo_sf_2', personId: 'fm3', title: 'Bảo hiểm y tế học sinh', amount: 884000, dueDate: d(-30), paid: true),
      SchoolFee(id: 'demo_sf_3', personId: 'fm3', title: 'Tiền ăn bán trú', amount: 1200000, dueDate: d(20), repeat: 'term'),
    ]);
    _classSchedules.add(const ClassSchedule(
      id: 'demo_cls_0',
      personId: 'fm4',
      personName: 'Bé Bắp',
      subject: 'Vẽ',
      weekdays: [6],
      time: '09:00',
      place: 'Nhà văn hoá phường',
      driver: 'Trần Thị Mai',
      driverId: 'fm2',
      monthlyFee: 600000,
    ));
    SolarDate sd(DateTime x) => SolarDate(day: x.day, month: x.month, year: x.year);
    for (final (title, days, note) in [
      ('Họp phụ huynh cuối học kỳ I', 6, '19:00 tại lớp 7A3, mang sổ liên lạc'),
      ('Nộp đơn đăng ký bán trú học kỳ II', 1, 'Nộp cho cô chủ nhiệm'),
      ('Nghỉ học, trường tổ chức thi', 12, ''),
    ]) {
      final x = today.add(Duration(days: days));
      final l = VietnameseLunarCalendar.solarToLunar(sd(x));
      _customEvents.add(CustomCalendarEvent(
        id: 'demo_school_$days',
        title: title,
        solarDate: sd(x),
        lunarLabel: '${l.day}/${l.month}',
        branch: schoolEventBranch,
        note: note,
        spaceOwner: AppSpace.family,
      ));
    }
  }

  // ------------------------------------------------------------- Quỹ họ
  void _demoClanFund(DateTime Function(int, [int, int]) ago) {
    _fundCampaigns.add(const FundCampaign(
      id: 'demo_fund_0',
      title: 'Tu sửa cổng từ đường',
      goal: 15000000,
      deadline: '',
      mode: 'free',
      closed: true,
      createdAt: '2026-08-01T08:00:00.000',
    ));
    const names = [
      'Nguyễn Khắc Cường',
      'Nguyễn Minh Tuấn',
      'Nguyễn Bá Thứ',
      'Nguyễn Hùng',
      'Nguyễn Văn Bình',
      'Nguyễn Thị Thu',
      'Nguyễn Văn Nam',
      'Nguyễn Khắc Trưởng',
    ];
    for (var i = 0; i < 30; i++) {
      final spend = i % 7 == 6;
      _fundEntries.add(FundEntry(
        id: 'demo_fe_$i',
        campaignId: i < 12
            ? 'demo_fund_0'
            : (i.isEven ? 'fund_gioto' : 'fund_khuyenhoc'),
        kind: spend ? 'out' : 'in',
        personName: spend ? 'Thủ quỹ' : names[i % names.length],
        amount: spend ? 800000 + i * 50000 : 500000 * (1 + i % 4),
        units: (!spend && i >= 12 && i.isEven) ? 1 + i % 4 : 0,
        note: spend ? 'Mua vật liệu, có hoá đơn' : '',
        atIso: ago(2 + i * 3, 19).toIso8601String(),
        confirmed: i % 5 != 0,
        confirmedBy: i % 5 != 0 ? 'Thủ quỹ' : '',
      ));
    }
  }

  // -------------------------------------------------------------- Đi chợ
  void _demoShopping() {
    const items = [
      ('Thịt ba chỉ', '500g'),
      ('Cá chép', '1 con'),
      ('Tôm sú', '300g'),
      ('Đậu phụ', '4 bìa'),
      ('Cà chua', '1kg'),
      ('Hành lá', '1 bó'),
      ('Bắp cải', '1 cái'),
      ('Chuối', '1 nải'),
      ('Táo Mỹ', '1kg'),
      ('Sữa tươi', '2 hộp lớn'),
      ('Sữa chua', '1 lốc'),
      ('Nước mắm', '1 chai'),
      ('Dầu ăn', '1 chai'),
      ('Gạo nếp', '2kg'),
      ('Mì tôm', '1 thùng'),
      ('Nước rửa bát', '1 can'),
      ('Bột giặt', '1 túi'),
      ('Giấy vệ sinh', '1 lốc'),
      ('Bia', '1 thùng'),
      ('Bánh quy', '2 hộp'),
    ];
    for (var i = 0; i < items.length; i++) {
      final it = items[i];
      _shoppingList.add(ShoppingItem(
        id: 'demo_sh_$i',
        name: it.$1,
        quantity: it.$2,
        category: shoppingCategoryFor(it.$1),
        bought: i % 4 == 0,
        boughtBy: i % 4 == 0 ? 'Nguyễn Hùng' : null,
        addedBy: i.isEven ? 'Trần Thị Mai' : 'Nguyễn Hùng',
      ));
    }
  }

  // ---------------------------------------------------------------- Lịch
  void _demoEvents(DateTime today) {
    SolarDate sd(DateTime d) =>
        SolarDate(day: d.day, month: d.month, year: d.year);
    String lunarOf(DateTime d) {
      final l = VietnameseLunarCalendar.solarToLunar(sd(d));
      return '${l.day}/${l.month}';
    }

    var n = 0;
    void add(String title, int inDays, AppSpace space,
        {String note = '', bool clan = false}) {
      final d = today.add(Duration(days: inDays));
      _customEvents.add(CustomCalendarEvent(
        id: 'demo_ev_${n++}',
        title: title,
        solarDate: sd(d),
        lunarLabel: lunarOf(d),
        isClanAnniversary: clan,
        branch: space == AppSpace.clan ? 'Dòng họ' : 'Gia Đình',
        note: note,
        spaceOwner: space,
      ));
    }

    // Events with time, place, people, reminders; yearly birthday;
    // a three-day trip.
    {
      final d = today.add(const Duration(days: 2));
      _customEvents.add(CustomCalendarEvent(
        id: 'demo_ev_kham',
        title: 'Đưa bà đi khám mắt',
        solarDate: sd(d),
        lunarLabel: lunarOf(d),
        spaceOwner: AppSpace.family,
        startTime: '08:30',
        endTime: '10:00',
        place: 'Bệnh viện Mắt Hà Nội, 85 Bà Triệu',
        remindBefore: 1440,
        attendeeIds: const ['fm1', 'fm5'],
        attendeeNames: const ['Nguyễn Hùng', 'Bà Nguyễn Thị Hoa'],
      ));
      final b = DateTime(today.year - 10, today.month, today.day).add(const Duration(days: 12));
      _customEvents.add(CustomCalendarEvent(
        id: 'demo_ev_sn_an',
        title: 'Sinh nhật An',
        solarDate: sd(b),
        lunarLabel: lunarOf(b),
        spaceOwner: AppSpace.family,
        repeatYearlySolar: true,
        remindBefore: 4320,
      ));
      final t0 = today.add(const Duration(days: 20));
      _customEvents.add(CustomCalendarEvent(
        id: 'demo_ev_dulich',
        title: 'Cả nhà đi Hạ Long',
        solarDate: sd(t0),
        lunarLabel: lunarOf(t0),
        endDate: sd(t0.add(const Duration(days: 2))),
        spaceOwner: AppSpace.family,
        place: 'Bãi Cháy, Hạ Long',
        attendeeNames: const ['Cả nhà'],
      ));
    }
    add('Họp phụ huynh lớp An', 3, AppSpace.family, note: '19:00 tại trường');
    add('Sinh nhật Mai', 8, AppSpace.family);
    add('Du lịch Đà Nẵng (ngày 1)', 30, AppSpace.family, note: 'Bay sáng sớm');
    add('Du lịch Đà Nẵng (ngày 2)', 31, AppSpace.family);
    add('Du lịch Đà Nẵng (ngày 3)', 32, AppSpace.family, note: 'Bay về tối');
    add('Hạn nộp báo cáo quý', 5, AppSpace.personal);
    add('Gặp bạn cũ', -2, AppSpace.personal);
    add('Họp ban trị sự', 12, AppSpace.clan, note: 'Nhà bác Cường');
    // A yearly lunar giỗ in the clan.
    final g = today.add(const Duration(days: 18));
    final gl = VietnameseLunarCalendar.solarToLunar(sd(g));
    _customEvents.add(CustomCalendarEvent(
      id: 'demo_ev_${n++}',
      title: 'Giỗ cụ bà Nguyễn Thị Lựu',
      solarDate: sd(g),
      lunarLabel: '${gl.day}/${gl.month}',
      isClanAnniversary: true,
      branch: 'Dòng họ',
      spaceOwner: AppSpace.clan,
      lunarDay: gl.day,
      lunarMonth: gl.month,
      repeatYearlyLunar: true,
    ));
  }

  // ------------------------------------------------------------ Gia phả
  /// A big clan: about 150 people over 7 generations in 3 branches, a
  /// grandfather with two wives, daughters married out, an adopted son,
  /// the dead with death years and giỗ.
  void _demoClan(DateTime today) {
    final g = genealogy;
    final members = <ClanMember>[];
    final edges = <RelationEdge>[];
    var n = 0;
    const given = [
      'Bình', 'Cường', 'Dũng', 'Đạt', 'Hải', 'Hiếu', 'Hoà', 'Khang', 'Khôi', 'Lâm',
      'Long', 'Minh', 'Nam', 'Nghĩa', 'Phong', 'Phúc', 'Quân', 'Quý', 'Sơn', 'Tâm',
      'Thắng', 'Thịnh', 'Toàn', 'Trung', 'Tú', 'Vinh', 'Việt', 'Vũ',
    ];
    const girls = ['Lan', 'Hồng', 'Mai', 'Hạnh', 'Thảo', 'Hương', 'Ngọc', 'Yến', 'Trang', 'Linh'];
    const middle = {2: 'Khắc', 3: 'Văn', 4: 'Đức', 5: 'Minh', 6: 'Quang', 7: 'Gia'};
    const wivesFamily = ['Trần', 'Lê', 'Phạm', 'Vũ', 'Đỗ', 'Hoàng', 'Bùi'];
    String name(int gen, bool girl) {
      n++;
      return girl
          ? 'Nguyễn Thị ${girls[n % girls.length]}'
          : 'Nguyễn ${middle[gen] ?? 'Văn'} ${given[n % given.length]}';
    }
    final nowYear = today.year;

    ClanMember person(String id, String nm, int gen, String branch, String? parent,
        {required bool girl, int order = 1, String? mother}) {
      final birth = 1890 + (gen - 1) * 27 + (n * 7) % 9;
      final dead = (gen <= 4 || (gen == 5 && n.isEven)) && birth < nowYear - 45;
      final deathYear = dead ? ((birth + 62 + n % 20) < nowYear ? birth + 62 + n % 20 : nowYear - 1) : null;
      return ClanMember(
        id: id,
        name: nm,
        relation: girl ? (gen >= 6 ? 'Con gái' : 'Con gái (đã lấy chồng)') : 'Con trai',
        branch: branch,
        generation: gen,
        birthYear: birth,
        isAlive: !dead,
        deathYear: deathYear,
        deathLunarDay: dead ? 1 + n % 28 : null,
        deathLunarMonth: dead ? 1 + n % 12 : null,
        deathAnniversaryLunar: dead
            ? '${(1 + n % 28).toString().padLeft(2, '0')}/${(1 + n % 12).toString().padLeft(2, '0')} Âm'
            : null,
        parentId: parent,
        motherId: mother,
        gender: girl ? 'female' : 'male',
        birthOrder: order,
        tabooName: gen <= 3 && !girl ? 'Huý ${given[(n + 3) % given.length]}' : '',
        side: 'PATERNAL',
      );
    }

    void wife(ClanMember husband, int k) {
      final id = '${husband.id}_w$k';
      members.add(ClanMember(
        id: id,
        name: '${wivesFamily[(n + k) % wivesFamily.length]} Thị ${girls[(n + k + 3) % girls.length]}',
        relation: 'Vợ',
        branch: husband.branch,
        generation: husband.generation,
        isAlive: husband.isAlive,
        gender: 'female',
        side: 'SPOUSE',
        spouseId: husband.id,
      ));
      edges.add(RelationEdge(from: husband.id, to: id, type: 'SPOUSE'));
    }

    // Children per person by generation: 2 sons and a daughter at the top,
    // fewer further down.
    const sons = {3: 2, 4: 2, 5: 2, 6: 1, 7: 1};
    void grow(ClanMember father, {List<String> wives = const []}) {
      final gen = father.generation + 1;
      final count = sons[gen] ?? 0;
      if (count == 0) return;
      for (var i = 0; i < count + 1; i++) {
        final girl = i == count; // the last child a daughter
        final id = 'demo_g_${father.id}_$i';
        final kid = person(id, name(gen, girl), gen, father.branch, father.id,
            girl: girl, order: i + 1, mother: wives.isEmpty ? null : wives[i % wives.length]);
        members.add(kid);
        if (!girl) {
          if (gen <= 6) wife(kid, 0);
          grow(kid, wives: ['${kid.id}_w0']);
        }
      }
    }

    // Chi 3: ông Thành with two wives, children of each.
    final root = g.findMember('m1');
    if (root == null) return;
    final thanh = person('demo_g_chi3', 'Nguyễn Khắc Thành', 2, 'Chi 3 (Út)', 'm1', girl: false, order: 3);
    members.add(thanh);
    wife(thanh, 0);
    wife(thanh, 1);
    grow(thanh, wives: ['demo_g_chi3_w0', 'demo_g_chi3_w1']);
    // More descendants on Chi 1 and Chi 2 (beside the people already there).
    for (final fid in ['m2', 'm3']) {
      final f = g.findMember(fid);
      if (f != null) grow(f);
    }
    // An adopted son in Chi 3.
    final adoptedId = 'demo_g_adopted';
    members.add(person(adoptedId, 'Nguyễn Văn Nghĩa', 3, 'Chi 3 (Út)', 'demo_g_chi3', girl: false, order: 4));
    edges.add(RelationEdge(from: 'demo_g_chi3', to: adoptedId, type: 'PARENT_CHILD', adopted: true));
    // Children lists of fathers.
    final kidsOf = <String, List<String>>{};
    for (final m in members) {
      if (m.parentId != null) {
        kidsOf.putIfAbsent(m.parentId!, () => []).add(m.id);
        if (m.id != adoptedId) {
          edges.add(RelationEdge(from: m.parentId!, to: m.id, type: 'PARENT_CHILD'));
        }
      }
    }
    g.addMembersQuiet([
      for (final m in members)
        m.copyWith(childrenIds: [...m.childrenIds, ...?kidsOf[m.id]]),
    ], edges: edges);
  }
}
