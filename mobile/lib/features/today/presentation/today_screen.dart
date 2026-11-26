import 'package:flutter/material.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/lunar_calendar.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/member_picker.dart';

/// Tab 1: Hôm Nay — Xem tổng hợp tất cả không gian trong ngày (có bộ lọc nhanh).
class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  AppSpace? _spaceFilter; // null = Tất cả không gian cho ngày hôm nay
  bool _onlyMyTasks = false;

  Future<void> _dial(BuildContext context, String name, String phone) async {
    final launched = await NativeActionsService.dialPhone(phone);
    if (!context.mounted) return;
    if (!launched) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Số điện thoại $name: $phone'),
        ),
      );
    }
  }

  void _showSendLoveMessageDialog(
    BuildContext context,
    FamilyHubState state,
    CareSuggestion suggestion,
  ) {
    final msgCtrl = TextEditingController(text: suggestion.suggestedMessage);
    openFullScreenForm(
      context: context,
      title: 'Gửi lời yêu thương',
      saveLabel: 'Gửi Hộp Thư',
      accentColor: AppTheme.loveRose,
      extraBottomActions: (pageCtx, setFormState) => [
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(double.infinity, 48),
          ),
          icon: const Icon(Icons.sms_outlined, size: 18),
          label: Text('Gửi tin nhắn SMS tới ${suggestion.phone}'),
          onPressed: () async {
            if (msgCtrl.text.trim().isEmpty) return;
            state.sendLoveMessage(
              sender: state.userProfile.fullName,
              recipient: suggestion.personName,
              message: msgCtrl.text,
              suggestionId: suggestion.id,
            );
            Navigator.of(pageCtx).pop();
            await NativeActionsService.sendSms(suggestion.phone, msgCtrl.text);
          },
        ),
      ],
      onSave: (pageCtx, setFormState) {
        if (msgCtrl.text.trim().isEmpty) {
          ScaffoldMessenger.of(pageCtx).showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Vui lòng nhập lời hỏi thăm.'),
            ),
          );
          return false;
        }
        state.sendLoveMessage(
          sender: state.userProfile.fullName,
          recipient: suggestion.personName,
          message: msgCtrl.text,
          suggestionId: suggestion.id,
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'Đã gửi lời chúc vào Hộp thư của ${suggestion.personName}!',
            ),
          ),
        );
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Người nhận',
          children: [
            Row(
              children: [
                PersonMonogramAvatar(
                  name: suggestion.personName,
                  size: 44,
                  startColor: const Color(0xFFF43F5E),
                  endColor: AppTheme.loveRoseDark,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        suggestion.personName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        suggestion.phone,
                        style: TextStyle(
                          fontSize: 13,
                          color: AppTheme.muted(pageCtx),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        HubFormSection(
          title: 'Nội dung lời hỏi thăm',
          children: [
            TextField(
              controller: msgCtrl,
              minLines: 6,
              maxLines: 12,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Nhập lời hỏi thăm ân cần...',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _showCareManagerSheet(BuildContext context, FamilyHubState state) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => AnimatedBuilder(
        animation: state,
        builder: (ctx, _) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.78,
          maxChildSize: 0.92,
          builder: (ctx, scrollCtrl) => ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(100),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Vòng Tròn Yêu Thương',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.loveRose,
                      minimumSize: const Size(48, 40),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Thêm người'),
                    onPressed: () => _showCareEditorDialog(ctx, state),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ...state.careSuggestions.map((c) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SoftSurfaceCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              PersonMonogramAvatar(
                                name: c.personName,
                                size: 42,
                                startColor: const Color(0xFFF43F5E),
                                endColor: AppTheme.loveRoseDark,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      c.personName,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                      ),
                                    ),
                                    Text(
                                      '${c.phone}${c.lastContactedAt != null ? " • Liên hệ: ${c.lastContactedAt}" : ""}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppTheme.inkMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.edit_outlined, size: 20),
                                onPressed: () =>
                                    _showCareEditorDialog(ctx, state, existing: c),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded,
                                    size: 20, color: AppTheme.loveRose),
                                onPressed: () async {
                                  final ok = await confirmDeleteDialog(
                                    ctx,
                                    title: 'Xóa khỏi Vòng Tròn Yêu Thương?',
                                    message:
                                        'Xóa "${c.personName}" khỏi danh sách nhắc hỏi thăm?',
                                  );
                                  if (ok) state.removeCareSuggestion(c.id);
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            c.reason,
                            style: const TextStyle(
                              fontSize: 13.5,
                              color: AppTheme.inkSecondary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  icon: const Icon(Icons.call_rounded, size: 16),
                                  label: const Text('Gọi'),
                                  onPressed: () {
                                    state.markCareContacted(c.id);
                                    _dial(context, c.personName, c.phone);
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: FilledButton.tonalIcon(
                                  icon: const Icon(Icons.mail_outline_rounded,
                                      size: 16),
                                  label: const Text('Gửi lời chúc'),
                                  onPressed: () =>
                                      _showSendLoveMessageDialog(ctx, state, c),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  )),
              const SizedBox(height: 16),
              const Text(
                'Lịch Sử Lời Chúc Đã Gửi',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              ...state.loveMessages.map((m) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: SoftSurfaceCard(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Tới ${m.recipient} • ${m.timestampLabel}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                    color: AppTheme.loveRoseDark,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '"${m.message}"',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded,
                                size: 18, color: AppTheme.inkMuted),
                            onPressed: () async {
                              final ok = await confirmDeleteDialog(
                                ctx,
                                title: 'Xóa lời chúc này?',
                                message:
                                    'Xóa lời chúc đã gửi tới "${m.recipient}" khỏi lịch sử?',
                              );
                              if (ok) state.deleteLoveMessage(m.id);
                            },
                          ),
                        ],
                      ),
                    ),
                  )),
            ],
          ),
        ),
      ),
    );
  }

  void _showCareEditorDialog(
    BuildContext context,
    FamilyHubState state, {
    CareSuggestion? existing,
  }) {
    final nameCtrl = TextEditingController(text: existing?.personName ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final reasonCtrl = TextEditingController(
      text: existing?.reason ?? 'Nhắc gọi điện hỏi thăm sức khỏe định kỳ mỗi tuần.',
    );
    final msgCtrl = TextEditingController(
      text: existing?.suggestedMessage ??
          'Con chào bố/mẹ ạ, hôm nay sức khỏe bố mẹ thế nào ạ?',
    );

    openFullScreenForm(
      context: context,
      title: existing == null ? 'Thêm người cần quan tâm' : 'Sửa gợi ý quan tâm',
      saveLabel: 'Lưu',
      accentColor: AppTheme.loveRose,
      deleteLabel: 'Xóa người này',
      onDelete: existing == null
          ? null
          : () => state.removeCareSuggestion(existing.id),
      onSave: (pageCtx, setFormState) {
        if (nameCtrl.text.trim().isEmpty) {
          ScaffoldMessenger.of(pageCtx).showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Vui lòng nhập tên người thân.'),
            ),
          );
          return false;
        }
        if (existing == null) {
          state.addCareSuggestion(CareSuggestion(
            id: 'care_${DateTime.now().millisecondsSinceEpoch}',
            personName: nameCtrl.text.trim(),
            phone: phoneCtrl.text.trim(),
            reason: reasonCtrl.text.trim(),
            suggestedMessage: msgCtrl.text.trim(),
          ));
        } else {
          state.updateCareSuggestion(existing.copyWith(
            personName: nameCtrl.text.trim(),
            phone: phoneCtrl.text.trim(),
            reason: reasonCtrl.text.trim(),
            suggestedMessage: msgCtrl.text.trim(),
          ));
        }
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Thông tin người thân',
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Tên người thân *'),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Số điện thoại'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        HubFormSection(
          title: 'Gợi ý nhắc & Lời chúc mẫu',
          children: [
            TextField(
              controller: reasonCtrl,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Lý do / chu kỳ nhắc',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: msgCtrl,
              minLines: 4,
              maxLines: 8,
              decoration: const InputDecoration(
                labelText: 'Mẫu lời chúc gợi ý',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _showMedicineDetailSheet(
    BuildContext context,
    FamilyHubState state,
    MedicineDose dose,
  ) {
    final titleCtrl = TextEditingController(text: dose.title);
    final timeCtrl = TextEditingController(text: dose.timeLabel);
    final dosageCtrl = TextEditingController(text: dose.dosage);
    List<String> memberIds = HubMemberPicker.resolveInitialIds(
      state,
      dose.spaceOwner,
      legacyName: dose.memberName,
    );
    String memberName = dose.memberName;

    openFullScreenForm(
      context: context,
      title: 'Chi tiết lịch uống thuốc',
      saveLabel: 'Cập nhật',
      accentColor: AppTheme.primaryEmerald,
      deleteLabel: 'Xóa lịch thuốc này',
      onDelete: () => state.removeMedicineDose(dose.alarmId),
      onSave: (pageCtx, setFormState) async {
        if (titleCtrl.text.trim().isEmpty) {
          ScaffoldMessenger.of(pageCtx).showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Vui lòng nhập tên cữ thuốc.'),
            ),
          );
          return false;
        }
        final resolvedMember = memberIds.isNotEmpty
            ? state.resolveMemberName(memberIds.first, memberName)
            : memberName.trim();
        await state.updateMedicineDose(dose.copyWith(
          title: titleCtrl.text.trim(),
          timeLabel: timeCtrl.text.trim(),
          dosage: dosageCtrl.text.trim(),
          memberName: resolvedMember,
        ));
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Thông tin cữ thuốc & Chuông báo',
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'Tên cữ thuốc *'),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: timeCtrl,
              decoration:
                  const InputDecoration(labelText: 'Giờ nhắc (HH:mm)'),
            ),
            const SizedBox(height: 14),
            HubMemberPicker(
              state: state,
              space: dose.spaceOwner,
              label: 'Người uống thuốc',
              selectedIds: memberIds,
              fallbackSelectedText: memberName,
              onSelected: (picked) {
                setFormState(() {
                  memberIds = picked.map((c) => c.id).toList();
                  memberName = picked.isEmpty ? '' : picked.first.name;
                });
              },
            ),
            const SizedBox(height: 14),
            TextField(
              controller: dosageCtrl,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'Liều lượng & Ghi chú cách uống',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _showAddShoppingDialog(BuildContext context, FamilyHubState state) {
    final ctrl = TextEditingController();
    openFullScreenForm(
      context: context,
      title: 'Thêm món cần mua',
      saveLabel: 'Thêm',
      accentColor: AppTheme.primaryEmerald,
      onSave: (pageCtx, setFormState) {
        if (ctrl.text.trim().isEmpty) {
          ScaffoldMessenger.of(pageCtx).showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Vui lòng nhập tên món cần mua.'),
            ),
          );
          return false;
        }
        state.addShoppingItem(ctrl.text);
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Món đồ cần mua',
          children: [
            TextField(
              controller: ctrl,
              autofocus: true,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: 'Ví dụ: 500g sườn non, 1 bó hành lá, sữa tươi...',
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _showEditDinnerDialog(BuildContext context, FamilyHubState state) {
    final ctrl = TextEditingController(text: state.tonightDinner);
    openFullScreenForm(
      context: context,
      title: 'Thực đơn bữa tối nay',
      saveLabel: 'Lưu',
      accentColor: AppTheme.primaryAmber,
      onSave: (pageCtx, setFormState) {
        if (ctrl.text.trim().isEmpty) {
          ScaffoldMessenger.of(pageCtx).showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Vui lòng nhập món ăn tối nay.'),
            ),
          );
          return false;
        }
        state.updateTonightDinner(ctrl.text, planner: 'Vừa cập nhật');
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Các món ăn dự kiến',
          children: [
            TextField(
              controller: ctrl,
              autofocus: true,
              minLines: 4,
              maxLines: 8,
              decoration: const InputDecoration(
                hintText: 'Nhập thực đơn tối nay (VD: Canh chua cá, thịt kho tàu, rau luộc)...',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _spaceChip(
    FamilyHubState state,
    AppSpace? space,
    String label,
    IconData icon,
    Color color, {
    bool iconOnly = false,
  }) {
    final selected = _spaceFilter == space;
    final chip = GestureDetector(
      onTap: () => setState(() => _spaceFilter = space),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: EdgeInsets.symmetric(horizontal: iconOnly ? 11 : 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? color : AppTheme.cardColor(context),
          borderRadius: BorderRadius.circular(100),
          border: Border.all(
            color: selected
                ? color
                : AppTheme.borderNeutral.withValues(alpha: 0.7),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                size: iconOnly ? 17 : 15,
                color: selected ? Colors.white : color),
            if (!iconOnly) ...[
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : AppTheme.ink(context),
                ),
              ),
            ],
          ],
        ),
      ),
    );
    return iconOnly ? Tooltip(message: label, child: chip) : chip;
  }

  Widget _buildUnifiedRow(
    BuildContext context,
    FamilyHubState state,
    UnifiedCalendarItem item, {
    bool showDate = false,
  }) {
    final spColor = state.spaceSettings(item.space).accentColor;
    final typeColor = item.sourceType.color;
    return InkWell(
      onTap: () => state.setTabIndex(1),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            SoftIconBadge(
              icon: item.sourceType.icon,
              color: typeColor,
              size: 38,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      StatusPill(
                        label: item.space.shortLabel,
                        backgroundColor: spColor.withValues(alpha: 0.12),
                        textColor: spColor,
                        fontSize: 10,
                      ),
                      const SizedBox(width: 6),
                      if (showDate)
                        Text(
                          '${item.date.day}/${item.date.month}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: typeColor,
                          ),
                        )
                      else
                        Text(
                          item.sourceType.label,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: typeColor,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    item.title,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      height: 1.3,
                      color: AppTheme.ink(context),
                      decoration:
                          item.isCompleted ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  if (item.subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      item.subtitle,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.muted(context),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded,
                size: 18, color: AppTheme.inkMuted),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final now = DateTime.now();
    final todaySolar = SolarDate.fromDateTime(now);
    final todayLunar = VietnameseLunarCalendar.solarToLunar(todaySolar);
    final weekday = VietnameseLunarCalendar.getWeekdayVietnamese(now);
    final canChi = VietnameseLunarCalendar.getCanChiYear(todayLunar.year);
    final auspicious = VietnameseLunarCalendar.getAuspiciousHours(todaySolar);

    final filteredCare = _spaceFilter == null
        ? state.careSuggestions
        : state.careForSpace(_spaceFilter);
    final filteredMeds = _spaceFilter == null
        ? state.medicineDoses
        : state.medicinesForSpace(_spaceFilter);
    final todaySchedule = state.todayUnifiedItems(spaceFilter: _spaceFilter);
    final rawTodayTasks = state.todayTasks(spaceFilter: _spaceFilter);
    final todayTasksList = _onlyMyTasks
        ? rawTodayTasks
            .where((t) => state.isTaskAssignedToActingMember(t))
            .toList()
        : rawTodayTasks;
    final upcomingSchedule =
        state.upcomingUnifiedItems(days: 7, spaceFilter: _spaceFilter);

    final nextAnniversary = (_spaceFilter == null || _spaceFilter == AppSpace.clan)
        ? state.getNextAnniversary(now)
        : null;
    final totalMeds = filteredMeds.length;
    final takenMeds = filteredMeds.where((d) => d.taken).length;
    final pendingCare = filteredCare.where((c) => !c.contacted).length;
    final pendingCount =
        (totalMeds - takenMeds) + pendingCare + todaySchedule.length;

    final primaryCare = filteredCare.isNotEmpty ? filteredCare.first : null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
      children: [
        // 0. ALL-SPACES QUICK FILTER ([All icon] | Cá nhân | Gia đình | Dòng họ)
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _spaceChip(
                state,
                null,
                'Tất cả hôm nay',
                Icons.apps_rounded,
                AppTheme.primaryDeepPine,
                iconOnly: true,
              ),
              const SizedBox(width: 8),
              ...AppSpace.values.map((sp) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _spaceChip(
                      state,
                      sp,
                      sp.shortLabel,
                      sp.icon,
                      state.spaceSettings(sp).accentColor,
                    ),
                  )),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 1. HERO BANNER (Deep Midnight Slate -> Royal Indigo)
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              colors: [
                Color(0xFF0F172A),
                Color(0xFF1E3A5F),
                Color(0xFF0F5E59),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: AppTheme.coloredShadow(const Color(0xFF0F172A)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: CustomPaint(
              painter: const HeritagePatternPainter(),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(100),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.nights_stay_rounded,
                                size: 13,
                                color: Color(0xFFFDE68A),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                '${todayLunar.day}/${todayLunar.month}${todayLunar.leap ? " nhuận" : ""} ÂL • $canChi',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFBBF24),
                            borderRadius: BorderRadius.circular(100),
                          ),
                          child: Text(
                            '$pendingCount việc hôm nay',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF451A03),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      '$weekday, ${todaySolar.formatted}',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          Icons.auto_awesome_rounded,
                          size: 14,
                          color: Colors.white.withValues(alpha: 0.78),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Chào ${state.userProfile.nickname} • Giờ Hoàng đạo: $auspicious',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Colors.white.withValues(alpha: 0.85),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        const SizedBox(height: 16),

        // 2. NHỊP CẦU YÊU THƯƠNG
        SoftSurfaceCard(
          padding: const EdgeInsets.all(18),
          onTap: () => _showCareManagerSheet(context, state),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  PersonMonogramAvatar(
                    name: primaryCare?.personName ?? 'Yêu Thương',
                    size: 46,
                    startColor: const Color(0xFFF43F5E),
                    endColor: AppTheme.loveRoseDark,
                    badgeIcon: Icons.favorite_rounded,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text(
                              'NHỊP CẦU YÊU THƯƠNG',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.7,
                                color: AppTheme.loveRose,
                              ),
                            ),
                            if (primaryCare != null) ...[
                              const SizedBox(width: 6),
                              StatusPill(
                                label: primaryCare.spaceOwner.shortLabel,
                                backgroundColor: state
                                    .spaceSettings(primaryCare.spaceOwner)
                                    .accentColor
                                    .withValues(alpha: 0.12),
                                textColor: state
                                    .spaceSettings(primaryCare.spaceOwner)
                                    .accentColor,
                                fontSize: 10,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          primaryCare?.personName ?? 'Chưa có gợi ý hỏi thăm',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.ink(context),
                            letterSpacing: -0.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  StatusPill(
                    label: primaryCare == null
                        ? 'Thêm'
                        : (primaryCare.contacted ? 'Đã gọi ✓' : 'Chi tiết'),
                    backgroundColor: (primaryCare?.contacted ?? false)
                        ? const Color(0xFFD1FAE5)
                        : const Color(0xFFFFE4E6),
                    textColor: (primaryCare?.contacted ?? false)
                        ? AppTheme.primaryEmeraldDark
                        : AppTheme.loveRoseDark,
                  ),
                ],
              ),
              if (primaryCare != null) ...[
                const SizedBox(height: 12),
                Text(
                  primaryCare.reason,
                  style: TextStyle(
                    fontSize: 14.5,
                    color: AppTheme.muted(context),
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.loveRose,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(48, 46),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.call_rounded, size: 18),
                        label: const Text('Gọi Ngay'),
                        onPressed: () {
                          state.markCareContacted(primaryCare.id);
                          _dial(context, primaryCare.personName, primaryCare.phone);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.isDark(context)
                              ? const Color(0xFF334155)
                              : const Color(0xFFF1F5F9),
                          foregroundColor: AppTheme.ink(context),
                          minimumSize: const Size(48, 46),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.mail_outline_rounded, size: 18),
                        label: const Text('Gửi Lời Chúc'),
                        onPressed: () =>
                            _showSendLoveMessageDialog(context, state, primaryCare),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 16),

        // 3. QUICK GLANCE 2-UP TILES
        Row(
          children: [
            Expanded(
              child: SoftSurfaceCard(
                padding: const EdgeInsets.all(15),
                onTap: () => state.setTabIndex(2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const SoftIconBadge(
                          icon: Icons.medication_rounded,
                          color: AppTheme.primaryEmerald,
                          size: 36,
                        ),
                        Text(
                          '$takenMeds/$totalMeds',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.primaryEmeraldDark,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Uống thuốc hôm nay',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ink(context),
                      ),
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(100),
                      child: LinearProgressIndicator(
                        value: totalMeds == 0 ? 0 : takenMeds / totalMeds,
                        minHeight: 6,
                        backgroundColor: AppTheme.surfaceSubtle,
                        valueColor: const AlwaysStoppedAnimation(
                          AppTheme.primaryEmerald,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SoftSurfaceCard(
                padding: const EdgeInsets.all(15),
                onTap: () => state.setTabIndex(1),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const SoftIconBadge(
                          icon: Icons.local_fire_department_rounded,
                          color: AppTheme.primaryAmber,
                          size: 36,
                        ),
                        if (nextAnniversary != null)
                          StatusPill(
                            label: nextAnniversary.daysUntil == 0
                                ? 'Hôm nay'
                                : 'Còn ${nextAnniversary.daysUntil} ngày',
                            backgroundColor: const Color(0xFFFEF3C7),
                            textColor: AppTheme.primaryAmberDark,
                            fontSize: 11,
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      nextAnniversary != null
                          ? 'Giỗ ${nextAnniversary.member.relation}'
                          : 'Lịch giỗ họ',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ink(context),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      nextAnniversary != null
                          ? '${nextAnniversary.member.deathAnniversaryLunar} • ${nextAnniversary.solarDate.formatted}'
                          : 'Xem lịch tuần',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.muted(context),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),

        // 4. LỊCH & VIỆC HÔM NAY TỪ TẤT CẢ KHÔNG GIAN
        const SizedBox(height: 22),
        SectionHeader(
          title: 'Lịch & Hạn Hôm Nay (${todaySchedule.length})',
          actionLabel: 'Mở Lịch tuần',
          onAction: () => state.setTabIndex(1),
        ),
        const SizedBox(height: 10),
        if (todaySchedule.isEmpty)
          SoftSurfaceCard(
            padding: const EdgeInsets.all(15),
            child: Row(
              children: [
                const SoftIconBadge(
                  icon: Icons.check_circle_outline_rounded,
                  color: AppTheme.primaryEmerald,
                  size: 38,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    upcomingSchedule.isNotEmpty
                        ? 'Hôm nay thong thả! Có ${upcomingSchedule.length} mốc lịch trong 7 ngày tới.'
                        : 'Hôm nay chưa có sự kiện hay hóa đơn đến hạn.',
                    style: TextStyle(
                      fontSize: 13.5,
                      color: AppTheme.muted(context),
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          SoftSurfaceCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                for (var i = 0; i < todaySchedule.length; i++) ...[
                  if (i > 0)
                    const Divider(height: 1, indent: 64, endIndent: 16),
                  _buildUnifiedRow(context, state, todaySchedule[i]),
                ],
              ],
            ),
          ),

        // 4B. VIỆC CẦN LÀM HÔM NAY (Tất cả không gian + Lọc nhanh "Việc của tôi")
        if (rawTodayTasks.isNotEmpty) ...[
          const SizedBox(height: 20),
          SectionHeader(
            title:
                'Việc Cần Làm Hôm Nay (${todayTasksList.where((t) => !t.completed).length})',
            trailing: GestureDetector(
              onTap: () => setState(() => _onlyMyTasks = !_onlyMyTasks),
              child: StatusPill(
                label: _onlyMyTasks ? 'Việc của tôi ✓' : 'Việc của tôi',
                icon: Icons.person_pin_rounded,
                backgroundColor: _onlyMyTasks
                    ? AppTheme.accentTeal
                    : AppTheme.subtleBg(context),
                textColor: _onlyMyTasks ? Colors.white : AppTheme.muted(context),
                fontSize: 11.5,
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (todayTasksList.isEmpty)
            SoftSurfaceCard(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Hôm nay không có công việc nào được giao riêng cho ${state.actingDisplayName}.',
                style: TextStyle(fontSize: 13.5, color: AppTheme.muted(context)),
              ),
            )
          else
            SoftSurfaceCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  for (var i = 0; i < todayTasksList.length; i++) ...[
                    if (i > 0)
                      const Divider(height: 1, indent: 56, endIndent: 16),
                    Builder(builder: (_) {
                      final task = todayTasksList[i];
                      final spColor =
                          state.spaceSettings(task.spaceOwner).accentColor;
                      final assigneeLabel = state.resolveMemberNames(
                        task.assigneeIds,
                        task.assignee,
                      );
                      return InkWell(
                        onTap: () => state.toggleTaskCompleted(task.id),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(8, 10, 14, 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Checkbox(
                                visualDensity: VisualDensity.compact,
                                activeColor: AppTheme.accentTeal,
                                value: task.completed,
                                onChanged: (_) =>
                                    state.toggleTaskCompleted(task.id),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      task.title,
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                        height: 1.3,
                                        decoration: task.completed
                                            ? TextDecoration.lineThrough
                                            : null,
                                        color: task.completed
                                            ? AppTheme.muted(context)
                                            : AppTheme.ink(context),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        StatusPill(
                                          label: task.spaceOwner.shortLabel,
                                          backgroundColor:
                                              spColor.withValues(alpha: 0.12),
                                          textColor: spColor,
                                          fontSize: 10.5,
                                        ),
                                        Text(
                                          '$assigneeLabel • ${task.recurrence}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: AppTheme.muted(context),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
        ],

        if (upcomingSchedule.isNotEmpty) ...[
          const SizedBox(height: 18),
          SectionHeader(
            title: 'Sắp Tới Trong 7 Ngày (${upcomingSchedule.length})',
            actionLabel: 'Xem tất cả',
            onAction: () => state.setTabIndex(1),
          ),
          const SizedBox(height: 10),
          SoftSurfaceCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                for (var i = 0;
                    i < upcomingSchedule.take(4).length;
                    i++) ...[
                  if (i > 0)
                    const Divider(height: 1, indent: 64, endIndent: 16),
                  _buildUnifiedRow(context, state, upcomingSchedule[i],
                      showDate: true),
                ],
              ],
            ),
          ),
        ],

        // 5. CỮ THUỐC HÔM NAY (All spaces or filtered)
        if (filteredMeds.isNotEmpty) ...[
          const SizedBox(height: 22),
          SectionHeader(
            title: 'Nhắc Uống Thuốc Hôm Nay',
            trailing: StatusPill(
              label: '$takenMeds/$totalMeds đã uống',
              backgroundColor: const Color(0xFFD1FAE5),
              textColor: AppTheme.primaryEmeraldDark,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 10),
          SoftSurfaceCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                for (var i = 0; i < filteredMeds.length; i++) ...[
                  if (i > 0)
                    const Divider(
                      height: 1,
                      indent: 68,
                      endIndent: 16,
                      color: AppTheme.borderNeutral,
                    ),
                  _MedicineRow(
                    dose: filteredMeds[i],
                    onTapDetail: () =>
                        _showMedicineDetailSheet(context, state, filteredMeds[i]),
                    onToggle: () =>
                        state.toggleMedicineTaken(filteredMeds[i].alarmId),
                  ),
                ],
              ],
            ),
          ),
        ],

        // 6. TONIGHT'S DINNER & SHARED SHOPPING LIST (visible in All or Family)
        if ((_spaceFilter == null || _spaceFilter == AppSpace.family) &&
            state.isModuleEnabled(OptionalModule.mealPlan, AppSpace.family)) ...[
          const SizedBox(height: 22),
          SectionHeader(
            title: 'Bếp Nhà & Đi Chợ',
            actionLabel: 'Đổi thực đơn',
            onAction: () => _showEditDinnerDialog(context, state),
          ),
          const SizedBox(height: 10),
          SoftSurfaceCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF8),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      const SoftIconBadge(
                        icon: Icons.restaurant_menu_rounded,
                        color: AppTheme.primaryEmerald,
                        backgroundColor: Colors.white,
                        size: 40,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              state.dinnerPlanner.toUpperCase(),
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                                color: AppTheme.primaryEmeraldDark,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              state.tonightDinner,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.inkPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Đi chợ cùng nhau (${state.shoppingList.where((s) => s.bought).length}/${state.shoppingList.length})',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: AppTheme.inkSecondary,
                      ),
                    ),
                    GestureDetector(
                      onTap: () => _showAddShoppingDialog(context, state),
                      child: const StatusPill(
                        label: 'Thêm món',
                        icon: Icons.add_rounded,
                        backgroundColor: AppTheme.surfaceSubtle,
                        textColor: AppTheme.inkPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ...state.shoppingList.map((item) => InkWell(
                      onTap: () => state.toggleShoppingItem(item.id),
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: item.bought
                                    ? AppTheme.primaryEmerald
                                    : Colors.transparent,
                                border: Border.all(
                                  color: item.bought
                                      ? AppTheme.primaryEmerald
                                      : const Color(0xFFCBD5E1),
                                  width: 1.8,
                                ),
                              ),
                              child: item.bought
                                  ? const Icon(
                                      Icons.check_rounded,
                                      size: 14,
                                      color: Colors.white,
                                    )
                                  : null,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                item.bought && item.boughtBy != null
                                    ? '${item.name} • ${item.boughtBy}'
                                    : item.name,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: item.bought
                                      ? FontWeight.w400
                                      : FontWeight.w600,
                                  decoration: item.bought
                                      ? TextDecoration.lineThrough
                                      : null,
                                  color: item.bought
                                      ? AppTheme.inkMuted
                                      : AppTheme.inkPrimary,
                                ),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.close_rounded,
                                  size: 17, color: AppTheme.inkMuted),
                              onPressed: () async {
                                final ok = await confirmDeleteDialog(
                                  context,
                                  title: 'Xóa món cần mua?',
                                  message:
                                      'Xóa "${item.name}" khỏi danh sách đi chợ?',
                                );
                                if (ok) state.removeShoppingItem(item.id);
                              },
                            ),
                          ],
                        ),
                      ),
                    )),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _MedicineRow extends StatelessWidget {
  final MedicineDose dose;
  final VoidCallback onTapDetail;
  final VoidCallback onToggle;

  const _MedicineRow({
    required this.dose,
    required this.onTapDetail,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTapDetail,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SoftIconBadge(
              icon: dose.taken
                  ? Icons.check_circle_rounded
                  : Icons.medication_rounded,
              color: dose.taken ? AppTheme.primaryEmerald : AppTheme.loveRose,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Full-width medicine title, never truncated
                  Text(
                    '${dose.title} • ${dose.timeLabel}',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      height: 1.3,
                      color: AppTheme.ink(context),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          dose.taken
                              ? 'Đã uống lúc ${dose.takenAtLabel ?? ""} • Đã tắt chuông'
                              : '${dose.memberName} • ${dose.dosage}',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: dose.taken
                                ? AppTheme.primaryEmeraldDark
                                : AppTheme.muted(context),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      GestureDetector(
                        onTap: onToggle,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                            color: dose.taken
                                ? const Color(0xFFD1FAE5)
                                : AppTheme.loveRose,
                            borderRadius: BorderRadius.circular(100),
                          ),
                          child: Text(
                            dose.taken ? '✓ Xong' : 'Đã uống',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: dose.taken
                                  ? AppTheme.primaryEmeraldDark
                                  : Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
