import 'dart:async';

import 'package:flutter/material.dart';
import 'emergency_card.dart';
import 'sos_screen.dart';
import '../../../core/platform/platform_capabilities.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/lunar_calendar.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/member_picker.dart';
import '../../events/presentation/invitation_screens.dart';
import '../../genealogy/presentation/genealogy_dual_view.dart';
import '../../../core/utils/hub_clock.dart';

/// Chế Độ Người Cao Tuổi — Real 115 & Speed-Dial calls, Emergency SMS, Love Inbox History, Contact CRUD.
class SeniorDashboardScreen extends StatefulWidget {
  const SeniorDashboardScreen({super.key});

  @override
  State<SeniorDashboardScreen> createState() => _SeniorDashboardScreenState();
}

class _SeniorDashboardScreenState extends State<SeniorDashboardScreen> {
  @override
  void initState() {
    super.initState();
    // Warm the location so SOS has coordinates the moment it is pressed
    // (no permission prompt here; that is asked at setup).
    unawaited(LocationWeatherService.getCurrentPositionSafe(
      requestPermissionIfNeeded: false,
    ));
  }

  late final FamilyHubState _fallbackState = FamilyHubState();

  FamilyHubState _resolveState(BuildContext context) {
    return FamilyHubScope.maybeOf(context) ?? _fallbackState;
  }

  Future<void> _dial(String name, String phone) async {
    if (!PlatformCapabilities.canCallPhoneDirect) {
      showHubSnackBar(
        context,
        PlatformCapabilities.directCallPhoneNotice(name, phone),
        icon: Icons.call_rounded,
      );
      return;
    }
    final ok = await NativeActionsService.dialPhone(phone);
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            'Số điện thoại $name: $phone',
            style: const TextStyle(fontSize: HubFontSize.body),
          ),
        ),
      );
    }
  }

  /// Full-screen SOS with a 5-second countdown that calls family first
  /// (DEC-029), or Emergency Card on Web.
  Future<void> _triggerSos(FamilyHubState state) =>
      PlatformCapabilities.canCallPhoneDirect
          ? SosScreen.open(context)
          : openEmergencyCard(context);

  void _showLoveHistorySheet(BuildContext context, FamilyHubState state) {
    showHubAdaptiveSheet<void>(
      context: context,
      dialogMaxWidth: 520,
      sheetMaxWidth: HubBreakpoints.maxFormWidth,
      builder: (ctx) {
        final isDialog = ctx.hubUsesDialogOverlay;
        return SafeArea(
          top: !isDialog,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: isDialog
                  ? double.infinity
                  : MediaQuery.sizeOf(ctx).height * 0.85,
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                isDialog ? HubSpacing.md : HubSpacing.sm,
                isDialog ? HubSpacing.sm : 20,
                HubSpacing.lg,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!isDialog) ...[
                    const HubSheetHandle(),
                    const SizedBox(height: HubSpacing.md),
                    const Text(
                      'Hộp thư yêu thương từ con cháu',
                      style: TextStyle(
                        fontSize: HubFontSize.heading,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ] else
                    const Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Hộp thư yêu thương từ con cháu',
                            style: TextStyle(
                              fontSize: HubFontSize.heading,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        CloseButton(),
                      ],
                    ),
                  const SizedBox(height: HubSpacing.sm),
                  Flexible(
                    child: Padding(
                      padding: EdgeInsets.only(right: isDialog ? HubSpacing.xs : 0),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: state.loveMessages.length,
                        separatorBuilder: (_, __) => const SizedBox(height: HubSpacing.xs),
                        itemBuilder: (_, idx) {
                          final m = state.loveMessages[idx];
                          return SoftSurfaceCard(
                            padding: const EdgeInsets.all(HubSpacing.md),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${m.sender} • ${m.timestampLabel}',
                                  style: const TextStyle(
                                    fontSize: HubFontSize.body,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.loveRoseDark,
                                  ),
                                ),
                                const SizedBox(height: HubSpacing.xs),
                                Text(
                                  '"${m.message}"',
                                  style: const TextStyle(
                                    fontSize: HubFontSize.title,
                                    fontStyle: FontStyle.italic,
                                    height: 1.5,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _showContactEditorDialog(
    BuildContext context,
    FamilyHubState state, {
    SeniorContact? existing,
  }) {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    String relation = existing?.relation ?? 'Con trai';
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    List<String> pickedIds = HubMemberPicker.resolveInitialIds(
      state,
      AppSpace.family,
      legacyName: existing?.name,
    );

    openFullScreenForm(
      context: context,
      title: existing == null ? 'Thêm số gọi nhanh' : 'Sửa số gọi nhanh',
      saveLabel: 'Lưu',
      accentColor: AppTheme.primaryEmerald,
      deleteLabel: 'Xóa số liên hệ này',
      onDelete: existing == null
          ? null
          : () => state.removeSeniorContact(existing.id),
      onSave: (pageCtx, setFormState) {
        if (nameCtrl.text.trim().isEmpty || phoneCtrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, 'Nhập đầy đủ họ tên và số điện thoại.');
          return false;
        }
        final resolvedRel =
            relation.trim().isEmpty ? 'Người thân' : relation.trim();
        if (existing == null) {
          state.addSeniorContact(SeniorContact(
            id: 'sc_${hubNow().millisecondsSinceEpoch}',
            name: nameCtrl.text.trim(),
            relation: resolvedRel,
            phone: phoneCtrl.text.trim(),
          ));
        } else {
          state.updateSeniorContact(existing.copyWith(
            name: nameCtrl.text.trim(),
            relation: resolvedRel,
            phone: phoneCtrl.text.trim(),
          ));
        }
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Chọn người thân',
          children: [
            HubMemberPicker(
              state: state,
              space: AppSpace.family,
              label: 'Chọn người thân trong nhà / gia phả',
              allowClear: true,
              selectedIds: pickedIds,
              onSelected: (picked) {
                setFormState(() {
                  pickedIds = picked.map((c) => c.id).toList();
                  if (picked.isNotEmpty) {
                    final c = picked.first;
                    nameCtrl.text = c.name;
                    if (c.relation.isNotEmpty) {
                      relation = c.relation.split(' • ').first;
                    }
                    if (c.phone.isNotEmpty) {
                      phoneCtrl.text = c.phone;
                    }
                  }
                });
              },
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: 'Người thân',
          children: [
            TextField(
              controller: nameCtrl,
              style: const TextStyle(fontSize: HubFontSize.title, fontWeight: FontWeight.w600),
              decoration: const InputDecoration(labelText: 'Họ tên'),
            ),
            const SizedBox(height: HubSpacing.md),
            HubRelationPicker(
              space: AppSpace.family,
              initialValue: relation,
              labelText: 'Mối quan hệ',
              onChanged: (v) => relation = v,
            ),
            const SizedBox(height: HubSpacing.md),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              style: const TextStyle(fontSize: HubFontSize.title, fontWeight: FontWeight.w600),
              decoration: const InputDecoration(labelText: 'Số điện thoại'),
            ),
          ],
        ),
      ],
    );
  }

  void _openLargeGenealogyModal(BuildContext context, FamilyHubState state) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => Scaffold(
          appBar: AppBar(
            title: const Text(
              'Cây gia phả đại tộc (chữ lớn)',
              style: TextStyle(fontSize: HubFontSize.heading, fontWeight: FontWeight.w700),
            ),
          ),
          body: GenealogyDualView(state: state.genealogy, largeText: true),
        ),
      ),
    );
  }

  void _openScholarshipDialog(BuildContext context, FamilyHubState state) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Sổ vàng quỹ khuyến học',
          style: TextStyle(fontSize: HubFontSize.heading, fontWeight: FontWeight.w700),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: state.scholarshipAwards
                .map((a) => Padding(
                      padding: const EdgeInsets.only(bottom: HubSpacing.md),
                      child: Text(
                        '• ${a.studentName}\n${a.achievement} (${a.schoolYear})',
                        style: const TextStyle(fontSize: HubFontSize.title, height: 1.45),
                      ),
                    ))
                .toList(),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Đóng', style: TextStyle(fontSize: HubFontSize.title)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = _resolveState(context);

    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final now = hubNow();
        final todaySolar = SolarDate.fromDateTime(now);
        final todayLunar = VietnameseLunarCalendar.solarToLunar(todaySolar);
        final weekday = VietnameseLunarCalendar.getWeekdayVietnamese(now);
        final canChi = VietnameseLunarCalendar.getCanChiYear(todayLunar.year);
        final auspicious = VietnameseLunarCalendar.getAuspiciousHours(todaySolar);
        final nextAnniv = state.getNextAnniversary(now);
        final latestLove =
            state.loveMessages.isNotEmpty ? state.loveMessages.first : null;

        return ListView(
          padding: hubPagePadding(context, top: 8, bottom: 32),
          children: [
            // 1. DIGNIFIED CRIMSON SOS HERO BANNER
            Container(
              decoration: BoxDecoration(
                borderRadius: HubRadius.lgAll,
                gradient: const LinearGradient(
                  colors: [Color(0xFFB91C1C), Color(0xFFDC2626)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: AppTheme.coloredShadow(const Color(0xFFDC2626)),
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: HubRadius.lgAll,
                child: InkWell(
                  onTap: () => _triggerSos(state),
                  onLongPress: () => _triggerSos(state),
                  borderRadius: HubRadius.lgAll,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.emergency_share_rounded,
                            color: Colors.white,
                            size: 32,
                          ),
                        ),
                        const SizedBox(width: HubSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _oneLine(
                                'BÁO ĐỘNG KHẨN CẤP (SOS)',
                                const TextStyle(
                                  fontSize: HubFontSize.title,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: HubSpacing.xxs),
                              _oneLine(
                                PlatformCapabilities.canCallPhoneDirect
                                    ? 'Gọi 115 & gửi vị trí cho con cháu'
                                    : 'Mở Thẻ khẩn cấp & số người thân',
                                const TextStyle(
                                  fontSize: HubFontSize.small,
                                  color: Color(0xFFFEE2E2),
                                ),
                              ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: HubSpacing.md),

              // 2. LARGE TRADITIONAL LUNAR-SOLAR CALENDAR CARD
              SoftSurfaceCard(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'HÔM NAY',
                          style: TextStyle(
                            fontSize: HubFontSize.small,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                            color: AppTheme.primaryEmeraldDark,
                          ),
                        ),
                        const SizedBox(width: HubSpacing.xs),
                        // Long solar-term names must shrink, never overflow.
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: StatusPill(
                              label:
                                  'Năm $canChi • Tiết ${VietnameseLunarCalendar.getSolarTerm(todaySolar)}',
                              backgroundColor: const Color(0xFFFEF3C7),
                              textColor: AppTheme.primaryAmberDark,
                              fontSize: HubFontSize.caption,
                            ),
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: HubSpacing.xs),
                  Text(
                    '$weekday, ${todaySolar.formatted}',
                    style: const TextStyle(
                      fontSize: HubFontSize.display,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.inkPrimary,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xs),
                  _oneLine(
                    'Ngày ${todayLunar.day} tháng ${todayLunar.month}${todayLunar.leap ? " nhuận" : ""} âm lịch',
                    const TextStyle(
                      fontSize: HubFontSize.heading,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primaryAmberDark,
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xxs),
                  _oneLine(
                    'Giờ tốt Hoàng đạo: $auspicious',
                    const TextStyle(
                      fontSize: HubFontSize.body,
                      color: AppTheme.primaryEmeraldDark,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (nextAnniv != null) ...[
                    const SizedBox(height: HubSpacing.md),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(HubSpacing.md),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF8EB),
                        borderRadius: HubRadius.mdAll,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'VIỆC DÒNG HỌ SẮP TỚI',
                            style: TextStyle(
                              fontSize: HubFontSize.small,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.5,
                              color: AppTheme.primaryAmberDark,
                            ),
                          ),
                          const SizedBox(height: HubSpacing.xxs),
                          Text(
                            '${nextAnniv.daysUntil == 0 ? "Hôm nay" : "Còn ${nextAnniv.daysUntil} ngày"}: Giỗ ${nextAnniv.member.relation}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: HubFontSize.title,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.inkPrimary,
                            ),
                          ),
                          const SizedBox(height: HubSpacing.xxs),
                          Text(
                            '${nextAnniv.member.deathAnniversaryLunar} • Dương lịch: ${nextAnniv.solarDate.formatted}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: HubFontSize.body,
                              color: AppTheme.inkSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: HubSpacing.md),

            // Invitations: answer with one big tap.
            const _SeniorInvitations(),

            // 3. CRISP LOVE LETTER INBOX (Tap to view full history)
            if (latestLove != null)
              SoftSurfaceCard(
                padding: const EdgeInsets.all(20),
                color: Colors.white,
                onTap: () => _showLoveHistorySheet(context, state),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        PersonMonogramAvatar(
                          name: latestLove.sender,
                          size: 44,
                          startColor: const Color(0xFFF43F5E),
                          endColor: AppTheme.loveRoseDark,
                        ),
                        const SizedBox(width: HubSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _oneLine(
                                'Lời chúc từ ${latestLove.sender}',
                                const TextStyle(
                                  fontSize: HubFontSize.title,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.loveRoseDark,
                                ),
                              ),
                              Text(
                                '${latestLove.timestampLabel} • Xem ${state.loveMessages.length} thư',
                                style: const TextStyle(
                                  fontSize: HubFontSize.small,
                                  color: AppTheme.inkMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: HubSpacing.sm),
                    Container(
                      padding: const EdgeInsets.only(left: HubSpacing.md),
                      decoration: const BoxDecoration(
                        border: Border(
                          left: BorderSide(color: AppTheme.loveRose, width: 3.5),
                        ),
                      ),
                      child: Text(
                        '"${latestLove.message}"',
                        style: const TextStyle(
                          fontSize: HubFontSize.title,
                          fontStyle: FontStyle.italic,
                          color: AppTheme.inkPrimary,
                          height: 1.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: HubSpacing.md),
                    _oneLine(
                      'Trả lời nhanh cho con cháu',
                      TextStyle(
                        fontSize: HubFontSize.small,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.inkSecondary,
                      ),
                    ),
                    const SizedBox(height: HubSpacing.xs),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (reply, replyIcon) in const [
                          ('Đã đọc, cảm ơn con nhiều', Icons.favorite_rounded),
                          ('Đã uống thuốc đầy đủ rồi', Icons.medication_rounded),
                          ('Ông/Bà khỏe, con yên tâm nhé', Icons.sentiment_satisfied_rounded),
                          ('Lúc nào rảnh gọi cho Ông/Bà nhé', Icons.call_rounded),
                        ])
                          FilledButton.tonalIcon(
                            icon: Icon(replyIcon, size: 22),
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFFFFF1F2),
                              foregroundColor: AppTheme.loveRoseDark,
                              padding: const EdgeInsets.symmetric(
                                horizontal: HubSpacing.md,
                                vertical: HubSpacing.sm,
                              ),
                              textStyle: const TextStyle(fontFamily: AppTheme.fontFamily,
                                fontSize: HubFontSize.body,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            onPressed: () {
                              HubHaptics.medium();
                              state.sendSeniorQuickReply(reply);
                              showHubSnackBar(
                                context,
                                'Đã gửi phản hồi: "$reply"',
                                icon: Icons.favorite_rounded,
                                accentColor: AppTheme.loveRose,
                              );
                            },
                            label: hubButtonLabel(reply),
                          ),
                      ],
                    ),
                  ],
                ),
              ),

            const SizedBox(height: HubSpacing.md),

            // 3b. TODAY'S APPOINTMENTS, BIG AND PLAIN
            Builder(builder: (_) {
              final agenda = state.seniorAgendaToday();
              if (agenda.isEmpty) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(bottom: HubSpacing.md),
                child: SoftSurfaceCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Hôm nay có',
                        style: TextStyle(fontSize: HubFontSize.heading, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: HubSpacing.sm),
                      for (final a in agenda)
                        Padding(
                          padding: const EdgeInsets.only(bottom: HubSpacing.sm),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SoftIconBadge(icon: a.icon, color: AppTheme.primaryEmerald, size: 44),
                              const SizedBox(width: HubSpacing.sm),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      a.time.isEmpty ? a.title : '${a.time}  ${a.title}',
                                      style: const TextStyle(fontSize: HubFontSize.title, fontWeight: FontWeight.w700),
                                    ),
                                    if (a.detail.isNotEmpty)
                                      Text(a.detail,
                                          style: const TextStyle(fontSize: HubFontSize.body, color: AppTheme.inkSecondary)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              );
            }),

            // 4. BIG TACTILE MEDICINE REMINDER CARDS (forgotten first)
            ...(state.seniorDosesToday()
                  ..sort((a, b) {
                    final ma = state.missedDoses().any((d) => d.alarmId == a.alarmId) ? 0 : 1;
                    final mb = state.missedDoses().any((d) => d.alarmId == b.alarmId) ? 0 : 1;
                    return ma != mb ? ma - mb : a.minuteOfDay.compareTo(b.minuteOfDay);
                  }))
                .map((dose) {
              final missed = state.missedDoses().any((d) => d.alarmId == dose.alarmId);
              return Padding(
                  padding: const EdgeInsets.only(bottom: HubSpacing.md),
                  child: SoftSurfaceCard(
                    padding: const EdgeInsets.all(20),
                    border: missed ? Border.all(color: AppTheme.loveRose, width: 2) : null,
                    color: dose.taken ? const Color(0xFFF0FDF8) : Colors.white,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            SoftIconBadge(
                              icon: dose.taken
                                  ? Icons.check_circle_rounded
                                  : Icons.medication_rounded,
                              color: dose.taken
                                  ? AppTheme.primaryEmerald
                                  : AppTheme.primaryAmber,
                              size: 50,
                            ),
                            const SizedBox(width: HubSpacing.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    dose.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: HubFontSize.heading,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: HubSpacing.xxs),
                                  Text(
                                    dose.taken
                                        ? 'Đã uống lúc ${dose.takenAtLabel ?? ""}'
                                        : (missed
                                            ? 'Chưa uống, đã quá ${dose.timeLabel}'
                                            : '${dose.partOfDay} ${dose.timeLabel} · ${dose.mealTiming}'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: HubFontSize.body,
                                      fontWeight: missed ? FontWeight.w700 : FontWeight.w400,
                                      color: dose.taken
                                          ? AppTheme.primaryEmeraldDark
                                          : (missed ? AppTheme.loveRoseDark : AppTheme.inkSecondary),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: HubSpacing.md),
                        SizedBox(
                          width: double.infinity,
                          height: 58,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: dose.taken
                                  ? AppTheme.primaryEmeraldDark
                                  : AppTheme.primaryEmerald,
                              shape: RoundedRectangleBorder(
                                borderRadius: HubRadius.mdAll,
                              ),
                            ),
                            onPressed: () =>
                                state.toggleMedicineTaken(dose.alarmId),
                            icon: Icon(
                              dose.taken
                                  ? Icons.check_circle_rounded
                                  : Icons.check_rounded,
                              size: 26,
                            ),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                dose.taken
                                    ? 'ĐÃ BÁO CHO CON: ĐÃ UỐNG THUỐC'
                                    : 'XÁC NHẬN ĐÃ UỐNG THUỐC',
                                maxLines: 1,
                                softWrap: false,
                                style: const TextStyle(
                                  fontSize: HubFontSize.title,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
            }),

            const SizedBox(height: HubSpacing.xs),

            // 5. DÒNG HỌ & GỌI CON CHÁU NHANH 1-CHẠM (Editable contacts!)
            Row(
              children: [
                Expanded(
                  child: _oneLine(
                    'Dòng họ & gọi nhanh',
                    const TextStyle(
                      fontSize: HubFontSize.heading,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.inkPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: HubSpacing.xs),
                TextButton.icon(
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                  label: hubButtonLabel('Thêm số'),
                  onPressed: () => _showContactEditorDialog(context, state),
                ),
              ],
            ),
            const SizedBox(height: HubSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: _buildActionTile(
                    icon: Icons.account_tree_rounded,
                    color: AppTheme.primaryAmber,
                    title: 'Cây gia phả',
                    subtitle: '${state.genealogy.members.length} thành viên',
                    onTap: () => _openLargeGenealogyModal(context, state),
                  ),
                ),
                const SizedBox(width: HubSpacing.sm),
                Expanded(
                  child: _buildActionTile(
                    icon: Icons.emoji_events_rounded,
                    color: AppTheme.primaryEmerald,
                    title: 'Quỹ khuyến học',
                    subtitle: 'Sổ vàng con cháu',
                    onTap: () => _openScholarshipDialog(context, state),
                  ),
                ),
              ],
            ),
            const SizedBox(height: HubSpacing.sm),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              // Height follows the text size so names never get cut off when
              // text is enlarged; width is capped so tablets show more tiles
              // instead of stretching two huge ones.
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 260,
                crossAxisSpacing: HubSpacing.sm,
                mainAxisSpacing: HubSpacing.sm,
                mainAxisExtent:
                    120 + 90 * MediaQuery.textScalerOf(context).scale(16) / 16,
              ),
              itemCount: state.seniorContacts.length,
              itemBuilder: (ctx, idx) {
                final c = state.seniorContacts[idx];
                return _buildContactCard(
                  context,
                  state,
                  c,
                  idx.isEven ? AppTheme.primaryEmerald : const Color(0xFFF43F5E),
                  idx.isEven ? AppTheme.primaryEmeraldDark : AppTheme.loveRoseDark,
                );
              },
            ),
          ],
        );
      },
    );
  }

  Widget _buildActionTile({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return SoftSurfaceCard(
      padding: const EdgeInsets.all(HubSpacing.md),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SoftIconBadge(icon: icon, color: color, size: 46),
          const SizedBox(height: HubSpacing.sm),
          _oneLine(
            title,
            const TextStyle(fontSize: HubFontSize.title, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: HubSpacing.xxs),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: HubFontSize.small, color: AppTheme.inkMuted),
          ),
        ],
      ),
    );
  }

  Widget _buildContactCard(
    BuildContext context,
    FamilyHubState state,
    SeniorContact contact,
    Color start,
    Color end,
  ) {
    return SoftSurfaceCard(
      padding: const EdgeInsets.all(HubSpacing.md),
      onTap: () {
        state.noteSeniorCall(contact.id);
        _dial(contact.name, contact.phone);
      },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: -HubSpacing.sm,
            right: -HubSpacing.sm,
            child: IconButton(
              tooltip: 'Sửa ${contact.name}',
              icon: const Icon(Icons.edit_outlined,
                  size: 20, color: AppTheme.inkMuted),
              onPressed: () =>
                  _showContactEditorDialog(context, state, existing: contact),
            ),
          ),
          Center(
            child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PersonMonogramAvatar(
            name: contact.name,
            size: 52,
            startColor: start,
            endColor: end,
          ),
          const SizedBox(height: HubSpacing.xs),
          _oneLine(
            contact.name,
            const TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.body),
            center: true,
          ),
          if (contact.relation.isNotEmpty)
            Text(
              contact.relation,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: HubFontSize.small, color: AppTheme.inkSecondary),
            ),
          HubGap.xs,
          StatusPill(
            label: PlatformCapabilities.canCallPhoneDirect
                ? 'Bấm để gọi'
                : 'Xem số',
            icon: Icons.call_rounded,
            backgroundColor: const Color(0xFFD1FAE5),
            textColor: AppTheme.primaryEmeraldDark,
            fontSize: HubFontSize.small,
          ),
        ],
      ),
          ),
        ],
      ),
    );
  }
}

/// Senior mode keeps short labels on one line: shrinks the text slightly to
/// fit instead of wrapping onto a second line.
Widget _oneLine(String text, TextStyle style, {bool center = false}) {
  return FittedBox(
    fit: BoxFit.scaleDown,
    alignment: center ? Alignment.center : Alignment.centerLeft,
    child: Text(text, maxLines: 1, softWrap: false, style: style),
  );
}

/// Pending invitations as big cards with two one-tap answers; answered
/// upcoming ones as a short line with "Đổi".
class _SeniorInvitations extends StatelessWidget {
  const _SeniorInvitations();

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final pending = state.pendingInvitationsForMe();
    final now = hubNow();
    final today = DateTime(now.year, now.month, now.day);
    final answered = state.invitationsForMe().where((i) {
      final me = state.actorPersonIdFor(i.space);
      final d = i.eventDate;
      return i.inviteeIds.contains(me) &&
          i.hostPersonId != me &&
          state.myRsvpForEvent(i.id, space: i.space) != null &&
          d != null &&
          !DateTime(d.year, d.month, d.day).isBefore(today);
    }).toList();
    if (pending.isEmpty && answered.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final inv in pending) ...[
          _PendingCard(invitation: inv),
          const SizedBox(height: HubSpacing.md),
        ],
        for (final inv in answered) ...[
          SoftSurfaceCard(
            padding: const EdgeInsets.fromLTRB(
                HubSpacing.md, HubSpacing.sm, HubSpacing.xs, HubSpacing.sm),
            onTap: () => openInvitation(context, inv.id),
            child: Row(
              children: [
                Icon(Icons.event_available_rounded,
                    size: 30, color: invitationAccent(inv.space)),
                const SizedBox(width: HubSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        inv.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: HubText.title(context)
                            .copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        'Đã báo: ${state.myRsvpForEvent(inv.id, space: inv.space)!.status.label}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: HubText.body(context)
                            .copyWith(color: AppTheme.muted(context)),
                      ),
                    ],
                  ),
                ),
                if (state.canAnswerInvitation(inv))
                  TextButton(
                    onPressed: () => openInvitation(context, inv.id),
                    child: hubButtonLabel('Đổi'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: HubSpacing.md),
        ],
      ],
    );
  }
}

class _PendingCard extends StatelessWidget {
  final EventInvitation invitation;
  const _PendingCard({required this.invitation});

  void _answer(BuildContext context, RsvpStatus status) {
    final state = FamilyHubScope.of(context);
    state.submitEventRsvp(
      eventId: invitation.id,
      eventTitle: invitation.title,
      space: invitation.space,
      status: status,
      adultsCount: 1,
      childrenCount: 0,
    );
    HubHaptics.medium();
    showHubSnackBar(context, 'Đã báo con cháu.',
        icon: Icons.check_circle_rounded);
  }

  @override
  Widget build(BuildContext context) {
    final inv = invitation;
    final accent = invitationAccent(inv.space);
    return SoftSurfaceCard(
      padding: const EdgeInsets.all(20),
      border: Border.all(color: accent.withValues(alpha: 0.6), width: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.celebration_rounded, size: 30, color: accent),
              const SizedBox(width: HubSpacing.xs),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'MỜI ĐI DỰ',
                    style: HubText.title(context).copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppTheme.accentText(context, accent),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: HubSpacing.sm),
          Text(
            inv.title,
            style: HubText.heading(context)
                .copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: HubSpacing.xxs),
          Text(
            inv.dateLabel,
            style: HubText.body(context).copyWith(
              fontWeight: FontWeight.w600,
              color: AppTheme.accentText(context, accent),
            ),
          ),
          Text(
            'Người mời: ${inv.hostName}',
            style: HubText.body(context)
                .copyWith(color: AppTheme.muted(context)),
          ),
          const SizedBox(height: HubSpacing.md),
          SizedBox(
            height: 64,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primaryEmerald,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.check_circle_rounded, size: 28),
              label: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'CÓ, TÔI ĐI',
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                      fontSize: HubFontSize.title, fontWeight: FontWeight.w800),
                ),
              ),
              onPressed: () => _answer(context, RsvpStatus.going),
            ),
          ),
          const SizedBox(height: HubSpacing.xs),
          SizedBox(
            height: 64,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.cancel_outlined, size: 28),
              label: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'KHÔNG ĐI ĐƯỢC',
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                      fontSize: HubFontSize.title, fontWeight: FontWeight.w800),
                ),
              ),
              onPressed: () => _answer(context, RsvpStatus.declined),
            ),
          ),
          const SizedBox(height: HubSpacing.xxs),
          TextButton(
            onPressed: () => showRsvpSheet(context, inv,
                initial: RsvpStatus.going),
            child: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Đi cùng nhiều người? Bấm để ghi số',
                  maxLines: 1, softWrap: false),
            ),
          ),
        ],
      ),
    );
  }
}
