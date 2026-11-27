import 'package:flutter/material.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/lunar_calendar.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/member_picker.dart';
import '../../calendar/presentation/calendar_item_detail_sheet.dart';
import '../../notebook/presentation/heritage_module_view.dart';

/// Tab 1: Hôm Nay — Xem tổng hợp tất cả không gian trong ngày (có bộ lọc nhanh).
class TodayScreen extends StatefulWidget {
  final ScrollController? scrollController;
  const TodayScreen({super.key, this.scrollController});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  AppSpace? _spaceFilter; // null = Tất cả không gian cho ngày hôm nay
  bool _onlyMyTasks = false;
  bool _refreshingCare = false;
  final PageController _carePageCtrl = PageController(viewportFraction: 0.96);
  int _carePageIdx = 0;
  final GlobalKey _todayScheduleKey = GlobalKey();

  @override
  void dispose() {
    _carePageCtrl.dispose();
    super.dispose();
  }

  Future<void> _dial(BuildContext context, String name, String phone) async {
    HubHaptics.light();
    final launched = await NativeActionsService.dialPhone(phone);
    if (!context.mounted) return;
    if (!launched) {
      showHubSnackBar(
        context,
        'Số điện thoại $name: $phone',
        icon: Icons.call_rounded,
      );
    }
  }

  Future<void> _refreshCareSignals(
    BuildContext context,
    FamilyHubState state, {
    bool showFeedback = true,
  }) async {
    if (_refreshingCare) return;
    setState(() => _refreshingCare = true);
    await state.refreshLocationAndWeather(requestPermissionIfNeeded: true);
    if (!mounted) return;
    setState(() => _refreshingCare = false);
    if (!context.mounted || !showFeedback) return;
    showHubSnackBar(
      context,
      'Đã cập nhật vị trí & thời tiết cho Nhịp Cầu Yêu Thương.',
      icon: Icons.my_location_rounded,
      duration: const Duration(seconds: 2),
    );
  }

  Color _careTagColor(String tag) {
    switch (tag) {
      case 'Thời tiết':
        return AppTheme.accentSky;
      case 'Giỗ chạp':
        return AppTheme.primaryAmberDark;
      case 'Ngày lễ':
        return AppTheme.loveRose;
      case 'Sinh nhật':
        return const Color(0xFF9333EA);
      case 'Sức khỏe':
        return AppTheme.primaryEmeraldDark;
      case 'Ở xa':
        return AppTheme.accentIndigo;
      default:
        return AppTheme.loveRoseDark;
    }
  }

  void _showSendLoveMessageDialog(
    BuildContext context,
    FamilyHubState state,
    CareSuggestion suggestion,
  ) {
    final msgCtrl = TextEditingController(text: suggestion.suggestedMessage);
    final displayPhone = state.maskPhone(suggestion.phone);
    openFullScreenForm(
      context: context,
      title: 'Gửi lời yêu thương',
      saveLabel: 'Gửi hộp thư',
      accentColor: AppTheme.loveRose,
      extraBottomActions: (pageCtx, setFormState) => [
        if (suggestion.phone.isNotEmpty)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 48),
            ),
            icon: const Icon(Icons.sms_outlined, size: 18),
            label: Text('Gửi tin nhắn SMS tới $displayPhone'),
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
          showHubSnackBar(
            pageCtx,
            'Vui lòng nhập lời hỏi thăm.',
            icon: Icons.info_outline_rounded,
            accentColor: const Color(0xFFFBBF24),
          );
          return false;
        }
        state.sendLoveMessage(
          sender: state.userProfile.fullName,
          recipient: suggestion.personName,
          message: msgCtrl.text,
          suggestionId: suggestion.id,
        );
        showHubSnackBar(
          context,
          'Đã gửi lời chúc vào Hộp thư của ${suggestion.personName}.',
          icon: Icons.favorite_rounded,
          accentColor: const Color(0xFFF43F5E),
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
                const SizedBox(width: HubSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        suggestion.personName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: HubFontSize.body,
                        ),
                      ),
                      const SizedBox(height: HubSpacing.xxs),
                      Text(
                        displayPhone.isNotEmpty
                            ? displayPhone
                            : suggestion.relation,
                        style: TextStyle(
                          fontSize: HubFontSize.small,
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
        const SizedBox(height: HubSpacing.md),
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
        builder: (ctx, _) {
          final suggestions = state.careSuggestions;
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.82,
            maxChildSize: 0.94,
            builder: (ctx, scrollCtrl) => ListView(
              controller: scrollCtrl,
              physics: AppTheme.scrollPhysics,
              padding: const EdgeInsets.fromLTRB(20, HubSpacing.md, 20, 28),
              children: [
                const HubSheetHandle(),
                const SizedBox(height: HubSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Nhịp cầu yêu thương',
                            style: TextStyle(
                              fontSize: HubFontSize.heading,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.ink(ctx),
                            ),
                          ),
                          const SizedBox(height: HubSpacing.xxs),
                          Text(
                            'Tự động gợi ý theo chu kỳ hỏi thăm, khoảng cách, thời tiết, ngày lễ, sinh nhật, lịch giỗ và sức khỏe.',
                            style: TextStyle(
                              fontSize: HubFontSize.caption,
                              color: AppTheme.muted(ctx),
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton.filledTonal(
                      tooltip: 'Cập nhật GPS & thời tiết',
                      icon: _refreshingCare
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.my_location_rounded, size: 19),
                      onPressed: () => _refreshCareSignals(ctx, state),
                    ),
                  ],
                ),
                const SizedBox(height: HubSpacing.xs),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: HubSpacing.xs),
                    ),
                    icon: const Icon(Icons.restore_rounded, size: 16),
                    label: const Text('Hiện lại tất cả người đã ẩn / tạm hoãn'),
                    onPressed: () {
                      HubHaptics.light();
                      state.unmuteAllCarePeople();
                      showHubSnackBar(
                        ctx,
                        'Đã khôi phục toàn bộ gợi ý hỏi thăm.',
                        icon: Icons.restore_rounded,
                      );
                    },
                  ),
                ),
                const SizedBox(height: HubSpacing.xs),
                if (suggestions.isEmpty)
                  SoftSurfaceCard(
                    padding: const EdgeInsets.all(HubSpacing.md),
                    child: Text(
                      'Mọi người thân trong danh sách đều mới được hỏi thăm gần đây hoặc đang tạm ẩn. Bạn có thể bấm "Hiện lại tất cả" ở trên.',
                      style: TextStyle(
                        fontSize: HubFontSize.small,
                        color: AppTheme.muted(ctx),
                        height: 1.45,
                      ),
                    ),
                  )
                else
                  ...suggestions.map((c) {
                    final tagColor = _careTagColor(c.contextTag);
                    final displayPhone = state.maskPhone(c.phone);
                    final distStr = (c.distanceKm != null && c.distanceKm! >= 30)
                        ? ' • ~${c.distanceKm!.round()} km'
                        : '';
                    return Padding(
                      padding: const EdgeInsets.only(bottom: HubSpacing.sm),
                      child: SoftSurfaceCard(
                        padding: const EdgeInsets.all(HubSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                PersonMonogramAvatar(
                                  name: c.personName,
                                  size: 42,
                                  startColor: const Color(0xFFF43F5E),
                                  endColor: AppTheme.loveRoseDark,
                                ),
                                const SizedBox(width: HubSpacing.sm),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        c.personName,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: HubFontSize.body,
                                          color: AppTheme.ink(ctx),
                                        ),
                                      ),
                                      const SizedBox(height: HubSpacing.xxs),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        children: [
                                          StatusPill(
                                            label: c.contextTag,
                                            backgroundColor:
                                                tagColor.withValues(alpha: 0.12),
                                            textColor: tagColor,
                                            fontSize: HubFontSize.caption,
                                          ),
                                          if (c.province.isNotEmpty)
                                            StatusPill(
                                              label: '${c.province}$distStr',
                                              backgroundColor:
                                                  AppTheme.subtleBg(ctx),
                                              textColor: AppTheme.muted(ctx),
                                              fontSize: HubFontSize.caption,
                                            ),
                                          if (c.contacted)
                                            StatusPill(
                                              label: 'Đã liên hệ',
                                              backgroundColor:
                                                  HubColors.success(context).tint,
                                              textColor:
                                                  HubColors.success(context).onTint,
                                              fontSize: HubFontSize.caption,
                                            ),
                                        ],
                                      ),
                                      if (displayPhone.isNotEmpty ||
                                          c.lastContactedAt != null) ...[
                                        const SizedBox(height: HubSpacing.xxs),
                                        Text(
                                          '${displayPhone.isNotEmpty ? displayPhone : c.relation}${c.lastContactedAt != null ? " • ${c.lastContactedAt}" : ""}',
                                          style: TextStyle(
                                            fontSize: HubFontSize.caption,
                                            color: AppTheme.muted(ctx),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: HubSpacing.xs),
                            Text(
                              c.reason,
                              style: TextStyle(
                                fontSize: HubFontSize.small,
                                color: AppTheme.ink(ctx),
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: HubSpacing.xs),
                            Row(
                              children: [
                                if (c.phone.isNotEmpty) ...[
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      icon: const Icon(Icons.call_rounded,
                                          size: 16),
                                      label: const Text('Gọi'),
                                      onPressed: () {
                                        state.markCareContacted(c.personId);
                                        _dial(context, c.personName, c.phone);
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: HubSpacing.xs),
                                ],
                                Expanded(
                                  child: FilledButton.tonalIcon(
                                    icon: const Icon(Icons.mail_outline_rounded,
                                        size: 16),
                                    label: const Text('Gửi lời nhắn'),
                                    onPressed: () =>
                                        _showSendLoveMessageDialog(ctx, state, c),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: HubSpacing.xs),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                ActionChip(
                                  avatar: const Icon(Icons.check_rounded,
                                      size: 15,
                                      color: AppTheme.primaryEmerald),
                                  label: const Text('Đã thăm/gọi',
                                      style: TextStyle(fontSize: HubFontSize.caption)),
                                  onPressed: () {
                                    HubHaptics.light();
                                    state.markCareContacted(c.personId);
                                  },
                                ),
                                ActionChip(
                                  avatar: const Icon(Icons.snooze_rounded,
                                      size: 15),
                                  label: const Text('Nhắc sau 3 ngày',
                                      style: TextStyle(fontSize: HubFontSize.caption)),
                                  onPressed: () {
                                    HubHaptics.selection();
                                    state.snoozeCarePerson(c.personId);
                                    showHubSnackBar(
                                      context,
                                      'Đã tạm hoãn nhắc ${c.personName} trong 3 ngày.',
                                      icon: Icons.snooze_rounded,
                                      onUndo: () =>
                                          state.unsnoozeCarePerson(c.personId),
                                    );
                                  },
                                ),
                                ActionChip(
                                  avatar: const Icon(
                                      Icons.visibility_off_outlined,
                                      size: 15),
                                  label: const Text('Ẩn người này',
                                      style: TextStyle(fontSize: HubFontSize.caption)),
                                  onPressed: () {
                                    HubHaptics.selection();
                                    state.muteCarePerson(c.personId);
                                    showHubSnackBar(
                                      context,
                                      'Đã ẩn ${c.personName} khỏi Nhịp Cầu Yêu Thương.',
                                      icon: Icons.visibility_off_outlined,
                                      onUndo: () =>
                                          state.unmuteCarePerson(c.personId),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                const SizedBox(height: HubSpacing.md),
                const Text(
                  'Lịch sử lời chúc đã gửi',
                  style: TextStyle(fontSize: HubFontSize.body, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: HubSpacing.xs),
                ...state.loveMessages.map((m) => Padding(
                      padding: const EdgeInsets.only(bottom: HubSpacing.xs),
                      child: SoftSurfaceCard(
                        padding: const EdgeInsets.all(HubSpacing.md),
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
                                      fontSize: HubFontSize.caption,
                                      color: AppTheme.loveRoseDark,
                                    ),
                                  ),
                                  const SizedBox(height: HubSpacing.xxs),
                                  Text(
                                    '"${m.message}"',
                                    style: const TextStyle(
                                      fontSize: HubFontSize.small,
                                      fontStyle: FontStyle.italic,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(tooltip: 'Xoá lời chúc', 
                              icon: const Icon(Icons.close_rounded,
                                  size: 18, color: AppTheme.inkMuted),
                              onPressed: () async {
                                deleteWithUndo(
                                  ctx,
                                  state: state,
                                  message: 'Đã xoá lời chúc.',
                                  delete: () => state.deleteLoveMessage(m.id),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    )),
              ],
            ),
          );
        },
      ),
    );
  }

  void _showMedicineDetailSheet(
    BuildContext context,
    FamilyHubState state,
    MedicineDose dose,
  ) {
    final titleCtrl = TextEditingController(text: dose.title);
    String timeLabel = dose.timeLabel;
    String mealTiming = dose.mealTiming;
    bool alarmEnabled = dose.alarmEnabled;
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
          showHubSnackBar(
            pageCtx,
            'Vui lòng nhập tên cữ thuốc.',
            icon: Icons.info_outline_rounded,
            accentColor: AppTheme.primaryAmber,
          );
          return false;
        }
        final resolvedMember = memberIds.isNotEmpty
            ? state.resolveMemberName(memberIds.first, memberName)
            : memberName.trim();
        await state.updateMedicineDose(dose.copyWith(
          title: titleCtrl.text.trim(),
          timeLabel: timeLabel,
          mealTiming: mealTiming,
          alarmEnabled: alarmEnabled,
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
              decoration: const InputDecoration(labelText: 'Tên cữ thuốc'),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubTimePickerField(
              label: 'Giờ nhắc uống thuốc',
              value: timeLabel,
              onChanged: (v) => setFormState(() => timeLabel = v),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubChoiceChips<String>(
              label: 'Thời điểm uống',
              value: mealTiming,
              options: const [
                HubSelectOption(value: 'Trước ăn', label: 'Trước ăn'),
                HubSelectOption(value: 'Sau ăn', label: 'Sau ăn'),
                HubSelectOption(value: 'Trước khi ngủ', label: 'Trước ngủ'),
                HubSelectOption(value: 'Bất kỳ', label: 'Bất kỳ'),
              ],
              onChanged: (v) => setFormState(() => mealTiming = v),
            ),
            const SizedBox(height: HubSpacing.xs),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Bật chuông nhắc tự động',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
              ),
              value: alarmEnabled,
              activeTrackColor: AppTheme.primaryEmerald,
              onChanged: (v) => setFormState(() => alarmEnabled = v),
            ),
            const SizedBox(height: HubSpacing.xs),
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
            const SizedBox(height: HubSpacing.sm),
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

  void _showTodayMedicinesSheet(
    BuildContext context,
    FamilyHubState state,
    List<MedicineDose> doses,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.cardColor(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => AnimatedBuilder(
        animation: state,
        builder: (ctx, _) {
          final liveDoses = _spaceFilter == null
              ? state.medicineDoses
              : state.medicinesForSpace(_spaceFilter);
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, HubSpacing.sm, 20, HubSpacing.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const HubSheetHandle(),
                  const SizedBox(height: HubSpacing.sm),
                  Row(
                    children: [
                      const SoftIconBadge(
                        icon: Icons.medication_rounded,
                        color: AppTheme.primaryEmerald,
                        size: 42,
                      ),
                      const SizedBox(width: HubSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Lịch uống thuốc hôm nay',
                              style: TextStyle(
                                fontSize: HubFontSize.title,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.ink(ctx),
                              ),
                            ),
                            Text(
                              'Chạm để đánh dấu đã uống hoặc bật/tắt chuông báo',
                              style: TextStyle(
                                fontSize: HubFontSize.caption,
                                color: AppTheme.muted(ctx),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: HubSpacing.sm),
                  if (liveDoses.isEmpty)
                    SoftSurfaceCard(
                      padding: const EdgeInsets.all(HubSpacing.md),
                      child: Text(
                        'Chưa có cữ thuốc nào. Mở Y tế & thuốc trong Sổ tay để thêm lịch uống thuốc.',
                        style: TextStyle(color: AppTheme.muted(ctx)),
                      ),
                    )
                  else
                    for (final d in liveDoses) ...[
                      SoftSurfaceCard(
                        padding: const EdgeInsets.fromLTRB(HubSpacing.sm, HubSpacing.sm, HubSpacing.xs, HubSpacing.sm),
                        onTap: () {
                          Navigator.pop(ctx);
                          _showMedicineDetailSheet(context, state, d);
                        },
                        child: Row(
                          children: [
                            Checkbox(
                              activeColor: AppTheme.primaryEmerald,
                              value: d.taken,
                              onChanged: (_) {
                                HubHaptics.light();
                                state.toggleMedicineTaken(d.alarmId);
                              },
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${d.title} (${d.memberName})',
                                    style: TextStyle(
                                      fontSize: HubFontSize.small,
                                      fontWeight: FontWeight.w700,
                                      decoration: d.taken
                                          ? TextDecoration.lineThrough
                                          : null,
                                      color: AppTheme.ink(ctx),
                                    ),
                                  ),
                                  const SizedBox(height: HubSpacing.xxs),
                                  Text(
                                    '${d.scheduleSummary} • ${d.dosage}',
                                    style: TextStyle(
                                      fontSize: HubFontSize.caption,
                                      color: AppTheme.muted(ctx),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: d.alarmEnabled
                                  ? 'Tạm tắt chuông'
                                  : 'Bật chuông nhắc',
                              icon: Icon(
                                d.alarmEnabled
                                    ? Icons.notifications_active_rounded
                                    : Icons.notifications_off_outlined,
                                size: 20,
                                color: d.alarmEnabled
                                    ? AppTheme.primaryEmerald
                                    : AppTheme.muted(ctx),
                              ),
                              onPressed: () {
                                HubHaptics.selection();
                                state.toggleMedicineAlarmEnabled(d.alarmId);
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: HubSpacing.xs),
                    ],
                  const SizedBox(height: HubSpacing.xs),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.medical_services_outlined, size: 18),
                    label: const Text('Mở Tủ Thuốc & Tiêm Chủng trong Sổ Tay'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      state.setTabIndex(2);
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showTodayTaskDetailSheet(
    BuildContext context,
    FamilyHubState state,
    HouseholdTask task,
  ) {
    final now = DateTime.now();
    final doneNow = task.isCompletedAt(now);
    final assigneeLabel =
        state.resolveMemberNames(task.assigneeIds, task.assignee);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.cardColor(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, HubSpacing.md, 20, HubSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const HubSheetHandle(),
              const SizedBox(height: HubSpacing.sm),
              Wrap(
                spacing: 6,
                children: [
                  StatusPill(
                    label: task.spaceOwner.shortLabel,
                    backgroundColor: state
                        .spaceSettings(task.spaceOwner)
                        .accentColor
                        .withValues(alpha: 0.14),
                    textColor: state.spaceSettings(task.spaceOwner).accentColor,
                  ),
                  StatusPill(
                    label: task.scheduleSummary,
                    backgroundColor: AppTheme.subtleBg(ctx),
                    textColor: AppTheme.muted(ctx),
                  ),
                ],
              ),
              const SizedBox(height: HubSpacing.xs),
              Text(
                task.title,
                style: TextStyle(
                  fontSize: HubFontSize.title,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.ink(ctx),
                ),
              ),
              const SizedBox(height: HubSpacing.xs),
              Text(
                'Người phụ trách: $assigneeLabel',
                style: TextStyle(
                  fontSize: HubFontSize.small,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.inkSecondaryOf(ctx),
                ),
              ),
              if (task.note.isNotEmpty) ...[
                const SizedBox(height: HubSpacing.xs),
                Text(
                  task.note,
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    height: 1.45,
                    color: AppTheme.muted(ctx),
                  ),
                ),
              ],
              const SizedBox(height: HubSpacing.md),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.accentTealDark,
                    minimumSize: const Size(double.infinity, 48),
                  ),
                  icon: Icon(doneNow
                      ? Icons.undo_rounded
                      : Icons.check_circle_rounded),
                  label: Text(
                      doneNow ? 'Đánh dấu chưa xong' : 'Đánh dấu hoàn thành'),
                  onPressed: () {
                    HubHaptics.light();
                    state.toggleTaskCompleted(task.id);
                    Navigator.pop(ctx);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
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
          showHubSnackBar(pageCtx, 'Vui lòng nhập tên món cần mua.');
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
          showHubSnackBar(pageCtx, 'Vui lòng nhập món ăn tối nay.');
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

  Widget _buildUnifiedRow(
    BuildContext context,
    FamilyHubState state,
    UnifiedCalendarItem item, {
    bool showDate = false,
  }) {
    final spColor = state.spaceSettings(item.space).accentColor;
    final typeColor = item.sourceType.color;
    return InkWell(
      onTap: () {
        HubHaptics.selection();
        showUnifiedCalendarItemDetailSheet(
          context,
          state,
          item,
          onJumpToDateOnCalendar: () => state.openCalendarWithIntent(
            focusDate: item.date,
            spaceFilter: _spaceFilter,
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: HubSpacing.md, vertical: HubSpacing.sm),
        child: Row(
          children: [
            SoftIconBadge(
              icon: item.sourceType.icon,
              color: typeColor,
              size: 38,
            ),
            const SizedBox(width: HubSpacing.sm),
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
                        fontSize: HubFontSize.caption,
                      ),
                      const SizedBox(width: HubSpacing.xs),
                      if (showDate)
                        Text(
                          '${item.date.day}/${item.date.month}',
                          style: TextStyle(
                            fontSize: HubFontSize.caption,
                            fontWeight: FontWeight.w700,
                            color: typeColor,
                          ),
                        )
                      else
                        Text(
                          item.sourceType.label,
                          style: TextStyle(
                            fontSize: HubFontSize.caption,
                            fontWeight: FontWeight.w700,
                            color: typeColor,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: HubSpacing.xxs),
                  Text(
                    item.title,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: HubFontSize.body,
                      height: 1.3,
                      color: AppTheme.ink(context),
                      decoration:
                          item.isCompleted ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  if (item.subtitle.isNotEmpty) ...[
                    const SizedBox(height: HubSpacing.xxs),
                    Text(
                      item.amountVnd != null
                          ? state.maskMoney(item.subtitle)
                          : item.subtitle,
                      style: TextStyle(
                        fontSize: HubFontSize.caption,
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
    final solarTerm = VietnameseLunarCalendar.getSolarTerm(todaySolar);
    final culturalMarkers = VietnameseLunarCalendar.getCulturalMarkersForDate(now);
    final primaryMarker =
        culturalMarkers.isNotEmpty ? culturalMarkers.first : null;
    final matchingHeritage = primaryMarker?.heritageKeyword != null
        ? state.findHeritageArticleForKeyword(primaryMarker!.heritageKeyword!)
        : null;

    final filteredCare = _spaceFilter == null
        ? state.careSuggestions
        : state.careForSpace(_spaceFilter);
    final filteredMeds = _spaceFilter == null
        ? state.medicineDoses
        : state.medicinesForSpace(_spaceFilter);
    final todaySchedule = state.todayUnifiedItems(spaceFilter: _spaceFilter);
    final rawTodayTasks = state.todayTasks(spaceFilter: _spaceFilter);
    final myTasksList = rawTodayTasks
        .where((t) => state.isTaskAssignedToActingMember(t))
        .toList();
    final todayTasksList = _onlyMyTasks ? myTasksList : rawTodayTasks;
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

    final careCards = filteredCare.take(5).toList();
    if (_carePageIdx >= careCards.length && careCards.isNotEmpty) {
      _carePageIdx = 0;
    }

    // Dynamic Hero Theme (Event / Weather / Time of Day)
    final userWeather = state.currentUserWeather;
    final isAnnivToday = nextAnniversary != null && nextAnniversary.daysUntil == 0;
    final isFestive = primaryMarker != null || isAnnivToday;
    final isSevereWeather = userWeather != null && userWeather.isSevere;
    final season = state.activeSeasonalTheme;
    final List<Color> heroGradient = season.isActive
        ? season.heroGradient
        : (isFestive
            ? const [Color(0xFF7C2D12), AppTheme.primaryAmberDark, Color(0xFF9F1239)]
            : (isSevereWeather
                ? const [AppTheme.primaryDeepPine, Color(0xFF1E3A5F), AppTheme.inkBody]
                : (now.hour >= 5 && now.hour < 12
                    ? const [Color(0xFF064E3B), AppTheme.primaryEmeraldDark, AppTheme.accentSky]
                    : (now.hour >= 12 && now.hour < 18
                        ? const [AppTheme.primaryDeepPine, AppTheme.royalIndigo, AppTheme.accentSky]
                        : const [AppTheme.primaryDeepPine, AppTheme.inkPrimary, Color(0xFF0F5E59)]))));
    final timeGreeting = now.hour < 11
        ? 'Chào buổi sáng'
        : (now.hour < 14
            ? 'Chào buổi trưa'
            : (now.hour < 18 ? 'Chào buổi chiều' : 'Chào buổi tối'));
    final IconData weatherIcon = userWeather == null
        ? Icons.wb_sunny_outlined
        : (userWeather.weatherCode >= 95
            ? Icons.thunderstorm_rounded
            : (userWeather.isHeavyRainOrStorm
                ? Icons.water_drop_rounded
                : (userWeather.isExtremeCold
                    ? Icons.ac_unit_rounded
                    : Icons.wb_sunny_rounded)));

    return RefreshIndicator(
      color: season.isActive
          ? season.primaryFor(Theme.of(context).brightness)
          : AppTheme.primaryEmerald,
      onRefresh: () async {
        HubHaptics.light();
        await _refreshCareSignals(context, state, showFeedback: false);
      },
      child: ListView(
        controller: widget.scrollController,
        physics: AppTheme.scrollPhysics,
        padding: hubPagePadding(context, top: HubSpacing.xxs),
        children: [
          // 0. ALL-SPACES QUICK FILTER ([All icon] | Cá nhân | Gia đình | Dòng họ)
          HubSpaceFilterBar(
            state: state,
            selectedSpace: _spaceFilter,
            allTooltip: 'Tất cả hôm nay',
            onChanged: (sp) => setState(() => _spaceFilter = sp),
          ),
          const SizedBox(height: HubSpacing.sm),

          // 1. DYNAMIC LIVING HERO BANNER — OPTION A LAYOUT + SEASONAL AMBIENT LAYER
          RepaintBoundary(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              decoration: BoxDecoration(
                borderRadius: HubRadius.lgAll,
                gradient: LinearGradient(
                  colors: heroGradient,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: AppTheme.coloredShadow(heroGradient.first),
              ),
              child: ClipRRect(
                borderRadius: HubRadius.lgAll,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: const HeritagePatternPainter(),
                      ),
                    ),
                    if (season.isActive)
                      Positioned.fill(
                        child: SeasonalAmbientLayer(theme: season),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Row 1: Weather Pill (left) <-> Pending Tasks Pill (right)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: GestureDetector(
                                  onTap: () => _refreshCareSignals(context, state),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.16),
                                      borderRadius: HubRadius.pillAll,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          weatherIcon,
                                          size: 14,
                                          color: const Color(0xFFFDE68A),
                                        ),
                                        const SizedBox(width: 5),
                                        Flexible(
                                          child: Text(
                                            userWeather != null
                                                ? '${userWeather.tempC.round()}°C • ${state.currentUserProvince}'
                                                : state.currentUserProvince,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.white,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: () {
                                  final targetCtx =
                                      _todayScheduleKey.currentContext;
                                  if (targetCtx != null) {
                                    Scrollable.ensureVisible(
                                      targetCtx,
                                      duration:
                                          const Duration(milliseconds: 300),
                                      curve: Curves.easeOutCubic,
                                    );
                                  }
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFBBF24),
                                    borderRadius: HubRadius.pillAll,
                                  ),
                                  child: Text(
                                    '$pendingCount việc hôm nay',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF451A03),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),

                          // Row 2: Personal Greeting (dedicated full line)
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '$timeGreeting, ${state.userProfile.nickname}',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white.withValues(alpha: 0.90),
                                  ),
                                ),
                              ),
                              if (season.isActive)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.16),
                                    borderRadius: HubRadius.pillAll,
                                    border: Border.all(
                                      color: const Color(0xFFFDE68A)
                                          .withValues(alpha: 0.45),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        season.icon,
                                        size: 12,
                                        color: const Color(0xFFFDE68A),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        season.shortBadge,
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFFFEF08A),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),

                          // Row 3: Solar Date (Full-width focal point)
                          Text(
                            '$weekday, ${todaySolar.formatted}',
                            style: const TextStyle(
                              fontSize: 23,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.5,
                              height: 1.2,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 5),

                          // Row 4: Lunar Date right beneath Solar Date (Full-width, NO ellipsis truncation!)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 2),
                                child: Icon(
                                  Icons.nights_stay_rounded,
                                  size: 14,
                                  color: Color(0xFFFDE68A),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '${todayLunar.day}/${todayLunar.month}${todayLunar.leap ? " nhuận" : ""} ÂL • Năm $canChi • Tiết $solarTerm',
                                  softWrap: true,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    height: 1.35,
                                    color: Color(0xFFFDE68A),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Divider(
                            height: 1,
                            color: Colors.white.withValues(alpha: 0.14),
                          ),
                          const SizedBox(height: 10),

                          // Row 5: Auspicious Hours (dedicated full line, no truncation)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Icon(
                                  Icons.auto_awesome_rounded,
                                  size: 14,
                                  color: Colors.white.withValues(alpha: 0.82),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Giờ Hoàng đạo: $auspicious',
                                  softWrap: true,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    height: 1.35,
                                    color: Colors.white.withValues(alpha: 0.90),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),

                          // Row 6: Dynamic Contextual Banner (Cultural Event > Seasonal Greeting > Severe Weather)
                          if (primaryMarker != null) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 9),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.15),
                                borderRadius: HubRadius.smAll,
                                border: Border.all(
                                  color: const Color(0xFFFDE68A)
                                      .withValues(alpha: 0.45),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.celebration_rounded,
                                      size: 17, color: Color(0xFFFDE68A)),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          primaryMarker.title,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.white,
                                          ),
                                        ),
                                        if (primaryMarker.subtitle.isNotEmpty)
                                          Text(
                                            primaryMarker.subtitle,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              color: Colors.white
                                                  .withValues(alpha: 0.85),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  if (matchingHeritage != null)
                                    TextButton(
                                      style: TextButton.styleFrom(
                                        foregroundColor:
                                            const Color(0xFFFDE68A),
                                        visualDensity: VisualDensity.compact,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8),
                                      ),
                                      onPressed: () =>
                                          HeritageModuleView.openArticleReader(
                                        context,
                                        state,
                                        matchingHeritage,
                                      ),
                                      child: const Text(
                                        'Văn khấn',
                                        style: TextStyle(
                                            fontWeight: FontWeight.w700),
                                      ),
                                    )
                                  else if (primaryMarker.isTombSweepingOccasion)
                                    TextButton(
                                      style: TextButton.styleFrom(
                                        foregroundColor:
                                            const Color(0xFFFDE68A),
                                        visualDensity: VisualDensity.compact,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8),
                                      ),
                                      onPressed: () {
                                        state.setSpace(AppSpace.clan);
                                        state.setTabIndex(3);
                                      },
                                      child: const Text(
                                        'Mộ phần',
                                        style: TextStyle(
                                            fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ] else if (season.isActive &&
                              season.greeting.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.14),
                                borderRadius: HubRadius.smAll,
                                border: Border.all(
                                  color: const Color(0xFFFDE68A)
                                      .withValues(alpha: 0.35),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(season.icon,
                                      size: 16, color: const Color(0xFFFDE68A)),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      season.greeting,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ] else if (isSevereWeather) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.13),
                                borderRadius: HubRadius.smAll,
                              ),
                              child: Row(
                                children: [
                                  Icon(weatherIcon,
                                      size: 16, color: const Color(0xFFFDE68A)),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Thời tiết ${state.currentUserProvince} đang ${userWeather.conditionLabel} — nhớ giữ ấm & nhắc Ông Bà cẩn thận khi ra ngoài.',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

        HubGap.lg,

        // 2. NHỊP CẦU YÊU THƯƠNG
        SectionHeader(
          title: 'Nhịp cầu yêu thương',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Gợi ý khác',
                icon: _refreshingCare
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(Icons.refresh_rounded,
                        size: 20, color: AppTheme.muted(context)),
                onPressed: () => _refreshCareSignals(context, state),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.onTintEmerald(context),
                  padding: const EdgeInsets.symmetric(horizontal: HubSpacing.xs),
                  textStyle: const TextStyle(fontFamily: AppTheme.fontFamily,
                    fontSize: HubFontSize.small,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onPressed: () => _showCareManagerSheet(context, state),
                child: Text('Xem tất cả (${filteredCare.length})'),
              ),
            ],
          ),
        ),
        HubGap.xs,
        if (careCards.isEmpty)
          SoftSurfaceCard(
            padding: const EdgeInsets.all(HubSpacing.md),
            onTap: () => _showCareManagerSheet(context, state),
            child: Row(
              children: [
                const SoftIconBadge(
                  icon: Icons.favorite_rounded,
                  color: AppTheme.loveRose,
                  size: 40,
                ),
                const SizedBox(width: HubSpacing.sm),
                Expanded(
                  child: Text(
                    'Mọi người thân đều mới được hỏi thăm gần đây. Chạm để xem lịch sử lời chúc.',
                    style: TextStyle(
                      fontSize: HubFontSize.small,
                      color: AppTheme.muted(context),
                    ),
                  ),
                ),
              ],
            ),
          )
        else ...[
          SizedBox(
            height: 248,
            child: PageView.builder(
              controller: _carePageCtrl,
              itemCount: careCards.length,
              onPageChanged: (idx) => setState(() => _carePageIdx = idx),
              itemBuilder: (ctx, idx) {
                final c = careCards[idx];
                final tagColor = _careTagColor(c.contextTag);
                return Padding(
                  padding: const EdgeInsets.only(right: HubSpacing.sm, bottom: HubSpacing.xxs),
                  child: SoftSurfaceCard(
                    padding: const EdgeInsets.all(HubSpacing.md),
                    onTap: () => _showCareManagerSheet(context, state),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            PersonMonogramAvatar(
                              name: c.personName,
                              size: 44,
                              startColor: const Color(0xFFF43F5E),
                              endColor: AppTheme.loveRoseDark,
                              badgeIcon: Icons.favorite_rounded,
                            ),
                            const SizedBox(width: HubSpacing.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    c.personName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: HubFontSize.body,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.ink(context),
                                    ),
                                  ),
                                  HubGap.xxs,
                                  Text(
                                    [
                                      c.contextTag,
                                      if (c.distanceKm != null &&
                                          c.distanceKm! >= 30)
                                        'cách ${c.distanceKm!.round()} km',
                                      if (c.contacted) 'đã gọi',
                                    ].join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: HubFontSize.small,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.accentText(context, tagColor),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            PopupMenuButton<int>(
                              tooltip: 'Thêm lựa chọn',
                              icon: Icon(Icons.more_vert_rounded,
                                  color: AppTheme.muted(context)),
                              onSelected: (v) {
                                if (v == 0) {
                                  HubHaptics.light();
                                  state.markCareContacted(c.personId);
                                  return;
                                }
                                HubHaptics.selection();
                                state.snoozeCarePerson(c.personId);
                                showHubSnackBar(
                                  context,
                                  'Sẽ nhắc lại ${c.personName} sau 3 ngày.',
                                  icon: Icons.snooze_rounded,
                                  onUndo: () =>
                                      state.unsnoozeCarePerson(c.personId),
                                );
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                    value: 0, child: Text('Đã thăm hoặc gọi')),
                                PopupMenuItem(
                                    value: 1, child: Text('Nhắc lại sau 3 ngày')),
                              ],
                            ),
                          ],
                        ),
                        HubGap.xs,
                        Expanded(
                          child: Text(
                            c.reason,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: HubFontSize.small,
                              color: AppTheme.muted(context),
                              height: 1.4,
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            if (c.phone.isNotEmpty) ...[
                              Expanded(
                                child: FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppTheme.loveRose,
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size(44, 48),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: HubRadius.smAll,
                                    ),
                                  ),
                                  icon: const Icon(Icons.call_rounded, size: 17),
                                  label: const Text('Gọi'),
                                  onPressed: () {
                                    state.markCareContacted(c.personId);
                                    _dial(context, c.personName, c.phone);
                                  },
                                ),
                              ),
                              const SizedBox(width: HubSpacing.xs),
                            ],
                            Expanded(
                              child: FilledButton.tonalIcon(
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(44, 42),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: HubRadius.smAll,
                                  ),
                                ),
                                icon: const Icon(Icons.mail_outline_rounded,
                                    size: 17),
                                label: const Text('Nhắn tin'),
                                onPressed: () =>
                                    _showSendLoveMessageDialog(context, state, c),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          if (careCards.length > 1) ...[
            const SizedBox(height: HubSpacing.xs),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(careCards.length, (i) {
                final active = i == _carePageIdx;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  margin: const EdgeInsets.symmetric(horizontal: HubSpacing.xxs),
                  width: active ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: active
                        ? AppTheme.loveRose
                        : AppTheme.muted(context).withValues(alpha: 0.3),
                    borderRadius: HubRadius.pillAll,
                  ),
                );
              }),
            ),
          ],
        ],

        const SizedBox(height: HubSpacing.md),

        // 3. QUICK GLANCE 2-UP TILES (Direct Deep-Link into Today Medicines & Anniversary Detail!)
        Row(
          children: [
            Expanded(
              child: SoftSurfaceCard(
                padding: const EdgeInsets.all(HubSpacing.md),
                onTap: () {
                  HubHaptics.selection();
                  _showTodayMedicinesSheet(context, state, filteredMeds);
                },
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
                          style: TextStyle(
                            fontSize: HubFontSize.title,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.onTintEmerald(context),
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: HubSpacing.sm),
                    Text(
                      'Uống thuốc hôm nay',
                      style: TextStyle(
                        fontSize: HubFontSize.small,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ink(context),
                      ),
                    ),
                    const SizedBox(height: HubSpacing.xs),
                    ClipRRect(
                      borderRadius: HubRadius.pillAll,
                      child: LinearProgressIndicator(
                        value: totalMeds == 0 ? 0 : takenMeds / totalMeds,
                        minHeight: 6,
                        backgroundColor: AppTheme.surfaceSecondary(context),
                        valueColor: const AlwaysStoppedAnimation(
                          AppTheme.primaryEmerald,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: HubSpacing.sm),
            Expanded(
              child: SoftSurfaceCard(
                padding: const EdgeInsets.all(HubSpacing.md),
                onTap: () {
                  HubHaptics.selection();
                  if (nextAnniversary == null) {
                    state.openCalendarWithIntent(spaceFilter: AppSpace.clan);
                    return;
                  }
                  final dt = nextAnniversary.solarDate.toDateTime();
                  final annivItem = UnifiedCalendarItem(
                    id: 'u_anniv_${nextAnniversary.member.id}_${dt.year}',
                    sourceId: nextAnniversary.member.id,
                    sourceType: CalendarSourceType.anniversary,
                    space: AppSpace.clan,
                    date: dt,
                    title:
                        'Giỗ ${nextAnniversary.member.relation} (${nextAnniversary.member.name})',
                    subtitle: nextAnniversary.member.biography.isNotEmpty
                        ? nextAnniversary.member.biography
                        : '${nextAnniversary.member.branch} • Lễ giỗ tại Nhà thờ Họ',
                    lunarLabel:
                        '${nextAnniversary.member.deathAnniversaryLunar} • Còn ${nextAnniversary.daysUntil} ngày',
                    heritageKeyword: 'Giỗ',
                    burialMemberId: nextAnniversary.member.id,
                  );
                  showUnifiedCalendarItemDetailSheet(
                    context,
                    state,
                    annivItem,
                    onJumpToDateOnCalendar: () => state.openCalendarWithIntent(
                      focusDate: dt,
                      spaceFilter: AppSpace.clan,
                    ),
                  );
                },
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
                            backgroundColor: AppTheme.tintAmber(context),
                            textColor: AppTheme.onTintAmber(context),
                            fontSize: HubFontSize.caption,
                          ),
                      ],
                    ),
                    const SizedBox(height: HubSpacing.sm),
                    Text(
                      nextAnniversary != null
                          ? 'Giỗ ${nextAnniversary.member.relation}'
                          : 'Lịch giỗ họ',
                      style: TextStyle(
                        fontSize: HubFontSize.small,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ink(context),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: HubSpacing.xxs),
                    Text(
                      nextAnniversary != null
                          ? '${nextAnniversary.member.deathAnniversaryLunar} • ${nextAnniversary.solarDate.formatted}'
                          : 'Xem lịch tuần',
                      style: TextStyle(
                        fontSize: HubFontSize.caption,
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
        const SizedBox(height: HubSpacing.lg),
        KeyedSubtree(
          key: _todayScheduleKey,
          child: SectionHeader(
            title: 'Lịch hôm nay (${todaySchedule.length})',
            actionLabel: 'Xem lịch',
            onAction: () => state.openCalendarWithIntent(
              focusDate: now,
              spaceFilter: _spaceFilter,
            ),
          ),
        ),
        const SizedBox(height: HubSpacing.xs),
        if (todaySchedule.isEmpty)
          SoftSurfaceCard(
            padding: const EdgeInsets.all(HubSpacing.md),
            child: Row(
              children: [
                const SoftIconBadge(
                  icon: Icons.check_circle_outline_rounded,
                  color: AppTheme.primaryEmerald,
                  size: 38,
                ),
                const SizedBox(width: HubSpacing.sm),
                Expanded(
                  child: Text(
                    upcomingSchedule.isNotEmpty
                        ? 'Hôm nay trống lịch. Tuần này còn ${upcomingSchedule.length} việc.'
                        : 'Hôm nay chưa có sự kiện hay hóa đơn đến hạn.',
                    style: TextStyle(
                      fontSize: HubFontSize.small,
                      color: AppTheme.muted(context),
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          SoftSurfaceCard(
            padding: const EdgeInsets.symmetric(vertical: HubSpacing.xxs),
            child: Column(
              children: [
                for (var i = 0; i < todaySchedule.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      indent: 64,
                      endIndent: 16,
                      color: AppTheme.divider(context),
                    ),
                  _buildUnifiedRow(context, state, todaySchedule[i]),
                ],
              ],
            ),
          ),

        // 4B. VIỆC CẦN LÀM HÔM NAY (Rõ ràng Tất cả vs Của tôi + tách chạm Checkbox / Xem chi tiết)
        if (rawTodayTasks.isNotEmpty) ...[
          const SizedBox(height: HubSpacing.lg),
          SectionHeader(
            title:
                'Việc hôm nay (${todayTasksList.where((t) => !t.isCompletedAt(now)).length})',
          ),
          const SizedBox(height: HubSpacing.xs),
          Row(
            children: [
              ChoiceChip(
                visualDensity: VisualDensity.compact,
                label: Text('Tất cả (${rawTodayTasks.length})'),
                selected: !_onlyMyTasks,
                onSelected: (_) {
                  HubHaptics.selection();
                  setState(() => _onlyMyTasks = false);
                },
              ),
              const SizedBox(width: HubSpacing.xs),
              ChoiceChip(
                visualDensity: VisualDensity.compact,
                avatar: Icon(
                  Icons.person_pin_rounded,
                  size: 15,
                  color: _onlyMyTasks ? Colors.white : AppTheme.accentTeal,
                ),
                label: Text('Của tôi (${myTasksList.length})'),
                selected: _onlyMyTasks,
                onSelected: (_) {
                  HubHaptics.selection();
                  setState(() => _onlyMyTasks = true);
                },
              ),
            ],
          ),
          if (_onlyMyTasks) ...[
            const SizedBox(height: HubSpacing.xxs),
            Text(
              'Đang lọc công việc giao cho ${state.actingDisplayName}',
              style: TextStyle(
                fontSize: HubFontSize.caption,
                fontWeight: FontWeight.w600,
                color: AppTheme.muted(context),
              ),
            ),
          ],
          const SizedBox(height: HubSpacing.xs),
          if (todayTasksList.isEmpty)
            SoftSurfaceCard(
              padding: const EdgeInsets.all(HubSpacing.md),
              child: Text(
                'Hôm nay không có công việc nào được giao riêng cho ${state.actingDisplayName}.',
                style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.muted(context)),
              ),
            )
          else
            SoftSurfaceCard(
              padding: const EdgeInsets.symmetric(vertical: HubSpacing.xxs),
              child: Column(
                children: [
                  for (var i = 0; i < todayTasksList.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        indent: 56,
                        endIndent: 16,
                        color: AppTheme.divider(context),
                      ),
                    Builder(builder: (_) {
                      final task = todayTasksList[i];
                      final doneNow = task.isCompletedAt(now);
                      final spColor =
                          state.spaceSettings(task.spaceOwner).accentColor;
                      final assigneeLabel = state.resolveMemberNames(
                        task.assigneeIds,
                        task.assignee,
                      );
                      return InkWell(
                        onTap: () {
                          HubHaptics.selection();
                          _showTodayTaskDetailSheet(context, state, task);
                        },
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(HubSpacing.xs, HubSpacing.sm, HubSpacing.md, HubSpacing.sm),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Checkbox(
                                visualDensity: VisualDensity.compact,
                                activeColor: AppTheme.accentTeal,
                                value: doneNow,
                                onChanged: (_) {
                                  HubHaptics.light();
                                  state.toggleTaskCompleted(task.id);
                                },
                              ),
                              const SizedBox(width: HubSpacing.xxs),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      task.title,
                                      style: TextStyle(
                                        fontSize: HubFontSize.body,
                                        fontWeight: FontWeight.w700,
                                        height: 1.3,
                                        decoration: doneNow
                                            ? TextDecoration.lineThrough
                                            : null,
                                        color: doneNow
                                            ? AppTheme.muted(context)
                                            : AppTheme.ink(context),
                                      ),
                                    ),
                                    const SizedBox(height: HubSpacing.xxs),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        StatusPill(
                                          label: task.spaceOwner.shortLabel,
                                          backgroundColor:
                                              spColor.withValues(alpha: 0.14),
                                          textColor: spColor,
                                          fontSize: HubFontSize.caption,
                                        ),
                                        Text(
                                          '$assigneeLabel • ${task.scheduleSummary}',
                                          style: TextStyle(
                                            fontSize: HubFontSize.caption,
                                            color: AppTheme.muted(context),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.chevron_right_rounded,
                                  size: 18, color: AppTheme.muted(context)),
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
          const SizedBox(height: HubSpacing.lg),
          SectionHeader(
            title: '7 ngày tới (${upcomingSchedule.length})',
            actionLabel: 'Xem tất cả',
            onAction: () => state.openCalendarWithIntent(
              scrollToWeekSummary: true,
              spaceFilter: _spaceFilter,
            ),
          ),
          const SizedBox(height: HubSpacing.xs),
          SoftSurfaceCard(
            padding: const EdgeInsets.symmetric(vertical: HubSpacing.xxs),
            child: Column(
              children: [
                for (var i = 0;
                    i < upcomingSchedule.take(4).length;
                    i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      indent: 64,
                      endIndent: 16,
                      color: AppTheme.divider(context),
                    ),
                  _buildUnifiedRow(context, state, upcomingSchedule[i],
                      showDate: true),
                ],
              ],
            ),
          ),
        ],

        // 5. CỮ THUỐC HÔM NAY (All spaces or filtered)
        if (filteredMeds.isNotEmpty) ...[
          const SizedBox(height: HubSpacing.lg),
          SectionHeader(
            title: 'Nhắc uống thuốc hôm nay',
            trailing: StatusPill(
              label: '$takenMeds/$totalMeds đã uống',
              backgroundColor: AppTheme.tintEmerald(context),
              textColor: AppTheme.onTintEmerald(context),
              fontSize: HubFontSize.caption,
            ),
          ),
          const SizedBox(height: HubSpacing.xs),
          SoftSurfaceCard(
            padding: const EdgeInsets.symmetric(vertical: HubSpacing.xxs),
            child: Column(
              children: [
                for (var i = 0; i < filteredMeds.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      indent: 68,
                      endIndent: 16,
                      color: AppTheme.divider(context),
                    ),
                  _MedicineRow(
                    dose: filteredMeds[i],
                    onTapDetail: () =>
                        _showMedicineDetailSheet(context, state, filteredMeds[i]),
                    onToggle: () {
                      HubHaptics.light();
                      state.toggleMedicineTaken(filteredMeds[i].alarmId);
                    },
                  ),
                ],
              ],
            ),
          ),
        ],

        // 6. TONIGHT'S DINNER & SHARED SHOPPING LIST (visible in All or Family)
        if ((_spaceFilter == null || _spaceFilter == AppSpace.family) &&
            state.isModuleEnabled(OptionalModule.mealPlan, AppSpace.family)) ...[
          const SizedBox(height: HubSpacing.lg),
          SectionHeader(
            title: 'Bếp nhà & đi chợ',
            actionLabel: 'Đổi thực đơn',
            onAction: () => _showEditDinnerDialog(context, state),
          ),
          const SizedBox(height: HubSpacing.xs),
          SoftSurfaceCard(
            padding: const EdgeInsets.all(HubSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(HubSpacing.md),
                  decoration: BoxDecoration(
                    color: AppTheme.tintEmerald(context),
                    borderRadius: HubRadius.smAll,
                  ),
                  child: Row(
                    children: [
                      SoftIconBadge(
                        icon: Icons.restaurant_menu_rounded,
                        color: AppTheme.primaryEmerald,
                        backgroundColor: AppTheme.cardColor(context),
                        size: 40,
                      ),
                      const SizedBox(width: HubSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              state.dinnerPlanner.toUpperCase(),
                              style: TextStyle(
                                fontSize: HubFontSize.caption,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.6,
                                color: AppTheme.onTintEmerald(context),
                              ),
                            ),
                            const SizedBox(height: HubSpacing.xxs),
                            Text(
                              state.tonightDinner,
                              style: TextStyle(
                                fontSize: HubFontSize.body,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.ink(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: HubSpacing.sm),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Đi chợ cùng nhau (${state.shoppingList.where((s) => s.bought).length}/${state.shoppingList.length})',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: HubFontSize.small,
                        color: AppTheme.inkSecondaryOf(context),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => _showAddShoppingDialog(context, state),
                      child: StatusPill(
                        label: 'Thêm món',
                        icon: Icons.add_rounded,
                        backgroundColor: AppTheme.surfaceSecondary(context),
                        textColor: AppTheme.ink(context),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: HubSpacing.xs),
                ...state.shoppingList.map((item) => InkWell(
                      onTap: () {
                        HubHaptics.light();
                        state.toggleShoppingItem(item.id);
                      },
                      borderRadius: HubRadius.xsAll,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: HubSpacing.xs),
                        child: Row(
                          children: [
                            AnimatedContainer(
                              duration: HubMotion.normal,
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
                                      : AppTheme.border(context),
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
                            const SizedBox(width: HubSpacing.sm),
                            Expanded(
                              child: Text(
                                item.bought && item.boughtBy != null
                                    ? '${item.name} • ${item.boughtBy}'
                                    : item.name,
                                style: TextStyle(
                                  fontSize: HubFontSize.small,
                                  fontWeight: item.bought
                                      ? FontWeight.w400
                                      : FontWeight.w600,
                                  decoration: item.bought
                                      ? TextDecoration.lineThrough
                                      : null,
                                  color: item.bought
                                      ? AppTheme.muted(context)
                                      : AppTheme.ink(context),
                                ),
                              ),
                            ),
                            IconButton(tooltip: 'Xoá món cần mua', 
                              visualDensity: VisualDensity.compact,
                              icon: Icon(Icons.close_rounded,
                                  size: 17, color: AppTheme.muted(context)),
                              onPressed: () async {
                                deleteWithUndo(
                                  context,
                                  state: state,
                                  message: 'Đã xoá món cần mua.',
                                  delete: () => state.removeShoppingItem(item.id),
                                );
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
      ),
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
        padding: const EdgeInsets.all(HubSpacing.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SoftIconBadge(
              icon: dose.taken
                  ? Icons.check_circle_rounded
                  : Icons.medication_rounded,
              color: dose.taken ? AppTheme.primaryEmerald : AppTheme.loveRose,
            ),
            const SizedBox(width: HubSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Full-width medicine title, never truncated
                  Text(
                    '${dose.title} • ${dose.timeLabel}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: HubFontSize.body,
                      height: 1.3,
                      color: AppTheme.ink(context),
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xs),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          dose.taken
                              ? 'Đã uống lúc ${dose.takenAtLabel ?? ""} • Đã tắt chuông'
                              : '${dose.memberName} • ${dose.dosage}',
                          style: TextStyle(
                            fontSize: HubFontSize.caption,
                            color: dose.taken
                                ? AppTheme.onTintEmerald(context)
                                : AppTheme.muted(context),
                          ),
                        ),
                      ),
                      const SizedBox(width: HubSpacing.xs),
                      GestureDetector(
                        onTap: onToggle,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          padding: const EdgeInsets.symmetric(
                              horizontal: HubSpacing.sm, vertical: HubSpacing.xs),
                          decoration: BoxDecoration(
                            color: dose.taken
                                ? AppTheme.tintEmerald(context)
                                : AppTheme.loveRose,
                            borderRadius: HubRadius.pillAll,
                          ),
                          child: Text(
                            dose.taken ? 'Xong' : 'Đã uống',
                            style: TextStyle(
                              fontSize: HubFontSize.caption,
                              fontWeight: FontWeight.w700,
                              color: dose.taken
                                  ? AppTheme.onTintEmerald(context)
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
