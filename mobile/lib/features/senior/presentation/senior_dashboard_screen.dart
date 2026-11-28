import 'package:flutter/material.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/lunar_calendar.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/member_picker.dart';
import '../../genealogy/presentation/genealogy_dual_view.dart';

/// Chế Độ Người Cao Tuổi — Real 115 & Speed-Dial calls, Emergency SMS, Love Inbox History, Contact CRUD.
class SeniorDashboardScreen extends StatefulWidget {
  const SeniorDashboardScreen({super.key});

  @override
  State<SeniorDashboardScreen> createState() => _SeniorDashboardScreenState();
}

class _SeniorDashboardScreenState extends State<SeniorDashboardScreen> {
  late final FamilyHubState _fallbackState = FamilyHubState();

  FamilyHubState _resolveState(BuildContext context) {
    return FamilyHubScope.maybeOf(context) ?? _fallbackState;
  }

  Future<void> _dial(String name, String phone) async {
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

  Future<void> _triggerSos(FamilyHubState state) async {
    final sosName = state.userProfile.emergencyContactName.isNotEmpty
        ? state.userProfile.emergencyContactName
        : (state.seniorContacts.isNotEmpty
            ? state.seniorContacts.first.name
            : '');
    final sosPhone = state.userProfile.emergencyContactPhone.isNotEmpty
        ? state.userProfile.emergencyContactPhone
        : (state.seniorContacts.isNotEmpty
            ? state.seniorContacts.first.phone
            : '');
    DeviceLocationResult? resolvedLoc;
    bool fetchingLoc = true;

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          if (fetchingLoc) {
            fetchingLoc = false;
            LocationWeatherService.getCurrentPositionSafe(
              requestPermissionIfNeeded: true,
              timeout: const Duration(seconds: 3),
            ).then((loc) {
              if (ctx.mounted) {
                setDialogState(() => resolvedLoc = loc);
              }
            });
          }
          final locText = resolvedLoc != null
              ? 'Đã có vị trí, sẽ gửi kèm tin nhắn.'
              : 'Đang tìm vị trí để gửi kèm tin nhắn…';

          // Actions stacked full-width, most urgent first, so a shaking hand
          // cannot miss and the order reads top to bottom.
          return AlertDialog(
            backgroundColor: const Color(0xFFFFF5F5),
            title: const Row(
              children: [
                Icon(Icons.warning_amber_rounded,
                    color: Color(0xFFDC2626), size: 32),
                SizedBox(width: HubSpacing.xs),
                Expanded(
                  child: Text(
                    'Báo động khẩn cấp',
                    style: TextStyle(
                      color: Color(0xFF991B1B),
                      fontWeight: FontWeight.w700,
                      fontSize: HubFontSize.display,
                    ),
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Gọi cấp cứu, hoặc nhắn con cháu kèm vị trí của bạn.',
                  style: TextStyle(
                      fontSize: HubFontSize.title, color: Color(0xFF7F1D1D), height: 1.5),
                ),
                HubGap.md,
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFB91C1C),
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 60),
                    textStyle: const TextStyle(fontFamily: AppTheme.fontFamily,
                        fontSize: HubFontSize.heading, fontWeight: FontWeight.w700),
                  ),
                  icon: const Icon(Icons.phone_in_talk_rounded, size: 26),
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await _dial('Cấp cứu 115', '115');
                  },
                  label: const Text('Gọi 115'),
                ),
                if (sosPhone.isNotEmpty) ...[
                  HubGap.sm,
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF991B1B),
                      minimumSize: const Size(double.infinity, 56),
                      side: const BorderSide(
                          color: Color(0xFFDC2626), width: 1.5),
                      textStyle: const TextStyle(fontFamily: AppTheme.fontFamily,
                          fontSize: HubFontSize.title, fontWeight: FontWeight.w700),
                    ),
                    icon: const Icon(Icons.sms_rounded),
                    // One line: drop the "(Vợ)" note and shrink to fit.
                    label: _oneLine(
                      'Nhắn ${sosName.split(' (').first}',
                      const TextStyle(
                          fontSize: HubFontSize.title, fontWeight: FontWeight.w700),
                    ),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      final loc = resolvedLoc ??
                          await LocationWeatherService.getCurrentPositionSafe(
                            requestPermissionIfNeeded: true,
                            timeout: const Duration(seconds: 3),
                          );
                      final locLine = loc != null
                          ? '\nVị trí hiện tại (Google Maps): ${loc.googleMapsUrl}'
                          : '';
                      await NativeActionsService.sendSms(
                        sosPhone,
                        'KHẨN CẤP (SOS) từ Family Hub: Bố/Mẹ đang cần giúp đỡ ngay lập tức! Hãy gọi lại hoặc về nhà ngay!$locLine',
                      );
                    },
                  ),
                  HubGap.xs,
                  Row(
                    children: [
                      Icon(
                        resolvedLoc != null
                            ? Icons.my_location_rounded
                            : Icons.location_searching_rounded,
                        size: 18,
                        color: resolvedLoc != null
                            ? AppTheme.primaryEmeraldDark
                            : const Color(0xFF991B1B),
                      ),
                      HubGap.xs,
                      Expanded(
                        child: Text(
                          locText,
                          style: const TextStyle(
                            fontSize: HubFontSize.small,
                            color: AppTheme.inkBody,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                HubGap.sm,
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(double.infinity, 52),
                    textStyle: const TextStyle(fontFamily: AppTheme.fontFamily, fontSize: HubFontSize.title),
                  ),
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Đóng, tôi bấm nhầm'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _showLoveHistorySheet(BuildContext context, FamilyHubState state) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, HubSpacing.md, 20, HubSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Hộp thư yêu thương từ con cháu',
                style: TextStyle(fontSize: HubFontSize.heading, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: HubSpacing.sm),
              Flexible(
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
            ],
          ),
        ),
      ),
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
            id: 'sc_${DateTime.now().millisecondsSinceEpoch}',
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
        final now = DateTime.now();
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
                                const Text(
                                  'Gọi 115 & gửi vị trí cho con cháu',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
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
                        StatusPill(
                          label:
                              'Năm $canChi • Tiết ${VietnameseLunarCalendar.getSolarTerm(todaySolar)}',
                          backgroundColor: const Color(0xFFFEF3C7),
                          textColor: AppTheme.primaryAmberDark,
                          fontSize: HubFontSize.caption,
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
                            label: Text(reply),
                          ),
                      ],
                    ),
                  ],
                ),
              ),

            const SizedBox(height: HubSpacing.md),

            // 4. BIG TACTILE MEDICINE REMINDER CARDS
            ...state.medicineDoses.map((dose) => Padding(
                  padding: const EdgeInsets.only(bottom: HubSpacing.md),
                  child: SoftSurfaceCard(
                    padding: const EdgeInsets.all(20),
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
                                        : '${dose.timeLabel} · ${dose.dosage}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: HubFontSize.body,
                                      color: dose.taken
                                          ? AppTheme.primaryEmeraldDark
                                          : AppTheme.inkSecondary,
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
                            label: Text(
                              dose.taken
                                  ? 'ĐÃ BÁO CHO CON: ĐÃ UỐNG THUỐC'
                                  : 'XÁC NHẬN ĐÃ UỐNG THUỐC',
                              style: const TextStyle(
                                fontSize: HubFontSize.title,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )),

            const SizedBox(height: HubSpacing.xs),

            // 5. DÒNG HỌ & GỌI CON CHÁU NHANH 1-CHẠM (Editable contacts!)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Dòng họ & gọi nhanh',
                  style: TextStyle(
                    fontSize: HubFontSize.heading,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.inkPrimary,
                  ),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                  label: const Text('Thêm số'),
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
      onTap: () => _dial(contact.name, contact.phone),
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
          const StatusPill(
            label: 'Bấm để gọi',
            icon: Icons.call_rounded,
            backgroundColor: Color(0xFFD1FAE5),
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
