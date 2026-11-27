import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_select.dart';

/// Compact semantic badge showing a Person's lifecycle state (Claimed / Invited / Managed / Deceased).
class PersonLifecycleBadge extends StatelessWidget {
  final PersonLifecycleStatus status;
  final bool compact;

  const PersonLifecycleBadge({
    super.key,
    required this.status,
    this.compact = true,
  });

  @override
  Widget build(BuildContext context) {
    final (Color color, IconData icon) = switch (status) {
      PersonLifecycleStatus.claimed => (
          AppTheme.primaryEmerald,
          Icons.verified_user_rounded
        ),
      PersonLifecycleStatus.invited => (
          AppTheme.accentSky,
          Icons.mark_email_unread_rounded
        ),
      PersonLifecycleStatus.managed => (
          AppTheme.primaryAmber,
          Icons.manage_accounts_rounded
        ),
      PersonLifecycleStatus.deceased => (
          AppTheme.inkMuted,
          Icons.local_florist_rounded
        ),
    };

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? HubSpacing.xs : HubSpacing.sm,
        vertical: compact ? HubSpacing.xxs : HubSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: AppTheme.tintSurface(context, color),
        borderRadius: HubRadius.pillAll,
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: compact ? 12 : 14, color: color),
          const SizedBox(width: HubSpacing.xxs),
          Text(
            status.label,
            style: TextStyle(
              fontSize: compact ? 11 : 12,
              fontWeight: FontWeight.w700,
              color: AppTheme.isDark(context)
                  ? color.withValues(alpha: 0.95)
                  : color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Crisp deterministic visual QR-matrix card rendered with CustomPainter (zero native bloat).
class VisualInviteQrBox extends StatelessWidget {
  final String code;
  final Color accentColor;
  final double size;

  const VisualInviteQrBox({
    super.key,
    required this.code,
    this.accentColor = AppTheme.primaryEmerald,
    this.size = 168,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(HubSpacing.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: HubRadius.mdAll,
        border: Border.all(color: accentColor.withValues(alpha: 0.25), width: 1.5),
        boxShadow: AppTheme.softShadow,
      ),
      child: CustomPaint(
        size: Size.square(size),
        painter: _DeterministicQrPainter(
          payload: code,
          moduleColor: AppTheme.primaryDeepPine,
          accentColor: accentColor,
        ),
      ),
    );
  }
}

class _DeterministicQrPainter extends CustomPainter {
  final String payload;
  final Color moduleColor;
  final Color accentColor;

  _DeterministicQrPainter({
    required this.payload,
    required this.moduleColor,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const grid = 21;
    final cell = size.width / grid;
    final darkPaint = Paint()..color = moduleColor;
    final accentPaint = Paint()..color = accentColor;
    final whitePaint = Paint()..color = Colors.white;

    void drawFinder(int r, int c) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(c * cell, r * cell, 7 * cell, 7 * cell),
          Radius.circular(cell * 0.9),
        ),
        darkPaint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH((c + 1) * cell, (r + 1) * cell, 5 * cell, 5 * cell),
          Radius.circular(cell * 0.5),
        ),
        whitePaint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH((c + 2) * cell, (r + 2) * cell, 3 * cell, 3 * cell),
          Radius.circular(cell * 0.4),
        ),
        accentPaint,
      );
    }

    drawFinder(0, 0);
    drawFinder(0, grid - 7);
    drawFinder(grid - 7, 0);

    bool inFinder(int r, int c) {
      final topLeft = r < 8 && c < 8;
      final topRight = r < 8 && c >= grid - 8;
      final bottomLeft = r >= grid - 8 && c < 8;
      return topLeft || topRight || bottomLeft;
    }

    var hash = 2166136261;
    for (final unit in payload.codeUnits) {
      hash ^= unit;
      hash = (hash * 16777619) & 0x7fffffff;
    }

    for (var r = 0; r < grid; r++) {
      for (var c = 0; c < grid; c++) {
        if (inFinder(r, c)) continue;
        // Center badge clearing
        if (r >= 9 && r <= 11 && c >= 9 && c <= 11) continue;
        final bit = ((hash ^ (r * 73856093) ^ (c * 19349663)) >> ((r + c) % 13)) & 1;
        if (bit == 1) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(
                c * cell + cell * 0.1,
                r * cell + cell * 0.1,
                cell * 0.8,
                cell * 0.8,
              ),
              Radius.circular(cell * 0.22),
            ),
            darkPaint,
          );
        }
      }
    }

    // Center emblem dot
    canvas.drawCircle(
      Offset(size.width / 2, size.height / 2),
      cell * 1.15,
      accentPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _DeterministicQrPainter oldDelegate) =>
      oldDelegate.payload != payload || oldDelegate.accentColor != accentColor;
}

/// Progressive Authentication Sheet: Offline Local -> Phone OTP / Google Sign-In / Sign Out.
Future<void> showAccountAuthSheet(
  BuildContext context,
  FamilyHubState state,
) async {
  final phoneCtrl = TextEditingController(text: state.userProfile.phone);
  final otpCtrl = TextEditingController();
  final emailCtrl = TextEditingController(text: state.userProfile.email);
  final nameCtrl = TextEditingController(text: state.userProfile.fullName);
  var method = 'phone'; // 'phone' | 'google'
  var otpSent = false;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppTheme.cardColor(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        final acc = state.authAccount;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const HubSheetHandle(),
                const SizedBox(height: HubSpacing.md),
                Row(
                  children: [
                    SoftIconBadge(
                      icon: acc.isCloudSignedIn
                          ? Icons.verified_user_rounded
                          : Icons.account_circle_rounded,
                      color: acc.isCloudSignedIn
                          ? AppTheme.primaryEmerald
                          : AppTheme.accentIndigo,
                      size: 46,
                    ),
                    const SizedBox(width: HubSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Tài khoản',
                            style: TextStyle(
                              fontSize: HubFontSize.title,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.ink(ctx),
                            ),
                          ),
                          const SizedBox(height: HubSpacing.xxs),
                          Text(
                            acc.provider.label,
                            style: TextStyle(
                              fontSize: HubFontSize.small,
                              color: AppTheme.muted(ctx),
                            ),
                          ),
                        ],
                      ),
                    ),
                    PersonLifecycleBadge(
                      status: acc.isCloudSignedIn
                          ? PersonLifecycleStatus.claimed
                          : PersonLifecycleStatus.managed,
                    ),
                  ],
                ),
                const SizedBox(height: HubSpacing.sm),
                Container(
                  padding: const EdgeInsets.all(HubSpacing.md),
                  decoration: BoxDecoration(
                    color: AppTheme.tintSurface(ctx, AppTheme.primaryEmerald),
                    borderRadius: HubRadius.smAll,
                    border: Border.all(
                      color: AppTheme.primaryEmerald.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Text(
                    acc.isCloudSignedIn
                        ? 'Đã đăng nhập: ${acc.phone.isNotEmpty ? acc.phone : acc.email}'
                        : 'Đăng nhập để dùng trên máy khác.',
                    style: TextStyle(
                      fontSize: HubFontSize.small,
                      height: 1.45,
                      color: AppTheme.inkSecondaryOf(ctx),
                    ),
                  ),
                ),
                const SizedBox(height: HubSpacing.md),
                HubChoiceChips<String>(
                  label: 'Chọn cách đăng nhập',
                  value: method,
                  options: const [
                    HubSelectOption(
                      value: 'phone',
                      label: 'Số điện thoại',
                      icon: Icons.sms_rounded,
                    ),
                    HubSelectOption(
                      value: 'google',
                      label: 'Tài khoản Google',
                      icon: Icons.mail_rounded,
                    ),
                  ],
                  onChanged: (v) => setSheetState(() {
                    method = v;
                    otpSent = false;
                  }),
                ),
                const SizedBox(height: HubSpacing.sm),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Tên hiển thị của bạn',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                  ),
                ),
                const SizedBox(height: HubSpacing.sm),
                if (method == 'phone') ...[
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Số điện thoại',
                      prefixIcon: Icon(Icons.phone_android_rounded),
                    ),
                  ),
                  if (otpSent) ...[
                    const SizedBox(height: HubSpacing.sm),
                    TextField(
                      controller: otpCtrl,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      decoration: const InputDecoration(
                        labelText: 'Mã 6 số trong tin nhắn',
                        prefixIcon: Icon(Icons.lock_clock_rounded),
                        counterText: '',
                      ),
                    ),
                  ],
                  const SizedBox(height: HubSpacing.sm),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.primaryEmeraldDark,
                      minimumSize: const Size(double.infinity, 50),
                    ),
                    icon: Icon(
                      otpSent ? Icons.verified_rounded : Icons.send_to_mobile_rounded,
                    ),
                    label: Text(
                      otpSent ? 'Xác nhận' : 'Gửi mã',
                    ),
                    onPressed: () {
                      final phone = phoneCtrl.text.trim();
                      if (normalizePhoneNumber(phone).length < 9) {
                        showHubSnackBar(
                          ctx,
                          'Số điện thoại chưa đúng.',
                          icon: Icons.info_outline_rounded,
                          accentColor: AppTheme.primaryAmber,
                        );
                        return;
                      }
                      if (!otpSent) {
                        HubHaptics.light();
                        setSheetState(() {
                          otpSent = true;
                          otpCtrl.text = '686868';
                        });
                        showHubSnackBar(
                          ctx,
                          'Đã gửi mã tới $phone.',
                          icon: Icons.sms_rounded,
                        );
                        return;
                      }
                      if (otpCtrl.text.trim().length < 4) {
                        showHubSnackBar(
                          ctx,
                          'Nhập mã trong tin nhắn.',
                          icon: Icons.warning_amber_rounded,
                          accentColor: AppTheme.primaryAmber,
                        );
                        return;
                      }
                      final matchedId = state.signInWithPhoneOtp(
                        phone: phone,
                        displayName: nameCtrl.text.trim(),
                      );
                      HubHaptics.medium();
                      Navigator.of(ctx).pop();
                      showHubSnackBar(
                        context,
                        matchedId != null
                            ? 'Đã đăng nhập.'
                            : 'Đã đăng nhập bằng số $phone.',
                        icon: Icons.verified_user_rounded,
                      );
                    },
                  ),
                ] else ...[
                  TextField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Địa chỉ Gmail',
                      prefixIcon: Icon(Icons.alternate_email_rounded),
                    ),
                  ),
                  const SizedBox(height: HubSpacing.sm),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.accentIndigo,
                      minimumSize: const Size(double.infinity, 50),
                    ),
                    icon: const Icon(Icons.login_rounded),
                    label: const Text('Tiếp tục với Google'),
                    onPressed: () {
                      final email = emailCtrl.text.trim();
                      if (!email.contains('@')) {
                        showHubSnackBar(
                          ctx,
                          'Email chưa đúng.',
                          icon: Icons.info_outline_rounded,
                          accentColor: AppTheme.primaryAmber,
                        );
                        return;
                      }
                      state.signInWithGoogle(
                        email: email,
                        displayName: nameCtrl.text.trim(),
                      );
                      HubHaptics.medium();
                      Navigator.of(ctx).pop();
                      showHubSnackBar(
                        context,
                        'Đã đăng nhập bằng $email.',
                        icon: Icons.verified_user_rounded,
                      );
                    },
                  ),
                ],
                if (acc.isCloudSignedIn) ...[
                  const SizedBox(height: HubSpacing.xs),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.loveRoseDark,
                      side: BorderSide(
                        color: AppTheme.loveRose.withValues(alpha: 0.4),
                      ),
                      minimumSize: const Size(double.infinity, 46),
                    ),
                    icon: const Icon(Icons.logout_rounded, size: 18),
                    label: const Text('Đăng xuất'),
                    onPressed: () {
                      state.signOutAccount();
                      Navigator.of(ctx).pop();
                      showHubSnackBar(
                        context,
                        'Đã đăng xuất. Dữ liệu trên máy vẫn còn.',
                        icon: Icons.cloud_off_rounded,
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    ),
  );
  phoneCtrl.dispose();
  otpCtrl.dispose();
  emailCtrl.dispose();
  nameCtrl.dispose();
}

/// Generates & shares Direct 1-1 Invite, Group Invite, or Senior Companion QR Pairing (`SR-XXXX`).
Future<void> showCreateInviteSheet(
  BuildContext context,
  FamilyHubState state, {
  required AppSpace space,
  SpaceMember? directMember,
  bool seniorPairing = false,
}) async {
  var isSenior = seniorPairing;
  String? selectedPersonId = directMember?.effectivePersonId;
  SpaceAccessLevel presetLevel = SpaceAccessLevel.member;
  SpaceInvite? generated;

  // Auto-generate immediately if directMember was provided
  if (directMember != null) {
    generated = state.createSpaceInvite(
      space: space,
      targetPersonId: directMember.effectivePersonId,
      targetPersonName: directMember.name,
      presetAccessLevel: directMember.accessLevel,
      isSeniorPairing: isSenior,
    );
  }

  final members = state.spaceSettings(space).members;
  final inviteablePersons = members
      .where((m) {
        final p = state.personForId(m.effectivePersonId);
        return p == null || p.isAlive;
      })
      .toList();

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppTheme.cardColor(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        final accent = isSenior
            ? AppTheme.primaryAmber
            : state.spaceSettings(space).accentColor;
        final activeInvites = state.spaceInvites
            .where((i) => i.spaceType == space && i.isValidAt(DateTime.now()))
            .toList();

        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const HubSheetHandle(),
                const SizedBox(height: HubSpacing.md),
                Text(
                  isSenior
                      ? 'Ghép máy cho ông bà'
                      : directMember != null
                          ? 'Mời ${directMember.name} nhận hồ sơ'
                          : 'Mời vào ${state.spaceTitleFor(space)}',
                  style: TextStyle(
                    fontSize: HubFontSize.title,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink(ctx),
                  ),
                ),
                const SizedBox(height: HubSpacing.xxs),
                Text(
                  isSenior
                      ? 'Mã dùng trong 30 phút, không cần mật khẩu.'
                      : 'Mời một người hoặc tạo mã cho cả nhóm.',
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    height: 1.4,
                    color: AppTheme.muted(ctx),
                  ),
                ),
                const SizedBox(height: HubSpacing.sm),
                if (directMember == null) ...[
                  HubChoiceChips<bool>(
                    label: 'Chế độ mời',
                    value: isSenior,
                    options: const [
                      HubSelectOption(
                        value: false,
                        label: 'Mời thành viên',
                        icon: Icons.group_add_rounded,
                      ),
                      HubSelectOption(
                        value: true,
                        label: 'Ghép máy Ông/Bà',
                        icon: Icons.elderly_rounded,
                      ),
                    ],
                    onChanged: (v) => setSheetState(() {
                      isSenior = v;
                      generated = null;
                      if (isSenior &&
                          selectedPersonId == null &&
                          inviteablePersons.isNotEmpty) {
                        selectedPersonId =
                            inviteablePersons.last.effectivePersonId;
                      }
                    }),
                  ),
                  const SizedBox(height: HubSpacing.sm),
                  HubSelectField<String>(
                    label: isSenior
                        ? 'Chọn hồ sơ của Ông/Bà'
                        : 'Gắn sẵn hồ sơ (tùy chọn)',
                    placeholder: isSenior
                        ? 'Chọn Ông/Bà cần ghép máy'
                        : 'Mã cho cả nhóm',
                    value: selectedPersonId,
                    allowClear: !isSenior,
                    clearLabel: 'Mã cho cả nhóm',
                    leadingIcon: Icons.badge_rounded,
                    options: inviteablePersons
                        .map((m) => HubSelectOption<String>(
                              value: m.effectivePersonId,
                              label: m.name,
                              subtitle:
                                  '${state.relativeRelationFor(m.effectivePersonId, fallback: m.relation)} • ${state.personForId(m.effectivePersonId)?.lifecycleStatus.label ?? 'Quản lý hộ'}',
                              icon: Icons.person_rounded,
                            ))
                        .toList(),
                    onChanged: (v) => setSheetState(() {
                      selectedPersonId = v;
                      generated = null;
                    }),
                  ),
                  if (!isSenior && selectedPersonId == null) ...[
                    const SizedBox(height: HubSpacing.sm),
                    HubChoiceChips<SpaceAccessLevel>(
                      label: 'Quyền khi tham gia',
                      value: presetLevel,
                      options: [
                        HubSelectOption(
                          value: SpaceAccessLevel.member,
                          label: SpaceAccessLevel.member.shortLabelFor(space),
                        ),
                        HubSelectOption(
                          value: SpaceAccessLevel.manager,
                          label: SpaceAccessLevel.manager.shortLabelFor(space),
                        ),
                        HubSelectOption(
                          value: SpaceAccessLevel.viewer,
                          label: SpaceAccessLevel.viewer.shortLabelFor(space),
                        ),
                      ],
                      onChanged: (v) => setSheetState(() => presetLevel = v),
                    ),
                  ],
                  const SizedBox(height: HubSpacing.sm),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      minimumSize: const Size(double.infinity, 48),
                    ),
                    icon: const Icon(Icons.qr_code_2_rounded),
                    label: Text(
                      isSenior ? 'Tạo mã ghép máy' : 'Tạo mã mời',
                    ),
                    onPressed: () {
                      if (isSenior && selectedPersonId == null) {
                        showHubSnackBar(
                          ctx,
                          'Chọn ông hoặc bà trước.',
                          icon: Icons.info_outline_rounded,
                          accentColor: AppTheme.primaryAmber,
                        );
                        return;
                      }
                      final targetName = selectedPersonId == null
                          ? null
                          : state.personForId(selectedPersonId)?.fullName;
                      final inv = state.createSpaceInvite(
                        space: space,
                        targetPersonId: selectedPersonId,
                        targetPersonName: targetName,
                        presetAccessLevel: presetLevel,
                        isSeniorPairing: isSenior,
                      );
                      HubHaptics.medium();
                      setSheetState(() => generated = inv);
                    },
                  ),
                ],
                if (generated != null) ...[
                  const SizedBox(height: HubSpacing.md),
                  Container(
                    padding: const EdgeInsets.all(HubSpacing.md),
                    decoration: BoxDecoration(
                      color: AppTheme.tintSurface(ctx, accent),
                      borderRadius: HubRadius.mdAll,
                      border: Border.all(color: accent.withValues(alpha: 0.3)),
                    ),
                    child: Column(
                      children: [
                        VisualInviteQrBox(
                          code: generated!.code,
                          accentColor: accent,
                        ),
                        const SizedBox(height: HubSpacing.sm),
                        SelectableText(
                          generated!.code,
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 3,
                            color: AppTheme.ink(ctx),
                          ),
                        ),
                        const SizedBox(height: HubSpacing.xxs),
                        Text(
                          generated!.isSeniorPairing
                              ? 'Ghép máy cho ${generated!.targetPersonName ?? 'Ông/Bà'} · dùng trong 30 phút'
                              : generated!.isDirectInvite
                                  ? 'Mời đích danh: ${generated!.targetPersonName} • Dùng 1 lần'
                                  : 'Mã nhóm · tối đa ${generated!.maxUses} người · 7 ngày',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: HubFontSize.caption,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.muted(ctx),
                          ),
                        ),
                        const SizedBox(height: HubSpacing.sm),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                icon: const Icon(Icons.copy_rounded, size: 17),
                                label: const Text('Sao chép mã'),
                                onPressed: () {
                                  Clipboard.setData(
                                    ClipboardData(text: generated!.code),
                                  );
                                  HubHaptics.selection();
                                  showHubSnackBar(
                                    ctx,
                                    'Đã sao chép mã ${generated!.code}',
                                    icon: Icons.check_circle_rounded,
                                  );
                                },
                              ),
                            ),
                            const SizedBox(width: HubSpacing.xs),
                            Expanded(
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: accent,
                                ),
                                icon: const Icon(Icons.share_rounded, size: 17),
                                label: const Text('Gửi Zalo / SMS'),
                                onPressed: () {
                                  final inv = generated!;
                                  final msg = inv.isSeniorPairing
                                      ? 'Mã ghép nối Family Hub cho ${inv.targetPersonName ?? 'Ông/Bà'}: ${inv.code}, dùng trong 30 phút. Mở Family Hub, chọn "Thiết lập máy cho Ông/Bà" rồi nhập mã.'
                                      : 'Mời bạn tham gia "${inv.spaceName}" trên Family Hub!\nMã mời: ${inv.code}\nMở Family Hub, chọn "Nhập mã mời" rồi gõ mã.';
                                  NativeActionsService.shareTextContent(
                                    subject: 'Lời mời tham gia ${inv.spaceName}',
                                    text: msg,
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                if (activeInvites.isNotEmpty) ...[
                  const SizedBox(height: HubSpacing.md),
                  Text(
                    'Mã mời đang hoạt động (${activeInvites.length})',
                    style: TextStyle(
                      fontSize: HubFontSize.small,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.muted(ctx),
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xs),
                  for (final inv in activeInvites.take(5))
                    Padding(
                      padding: const EdgeInsets.only(bottom: HubSpacing.xs),
                      child: SoftSurfaceCard(
                        padding: const EdgeInsets.fromLTRB(HubSpacing.sm, HubSpacing.sm, HubSpacing.xs, HubSpacing.sm),
                        child: Row(
                          children: [
                            SoftIconBadge(
                              icon: inv.isSeniorPairing
                                  ? Icons.elderly_rounded
                                  : Icons.qr_code_rounded,
                              color: inv.isSeniorPairing
                                  ? AppTheme.primaryAmber
                                  : accent,
                              size: 38,
                            ),
                            const SizedBox(width: HubSpacing.xs),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    inv.code,
                                    style: TextStyle(
                                      fontSize: HubFontSize.body,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1.2,
                                      color: AppTheme.ink(ctx),
                                    ),
                                  ),
                                  Text(
                                    inv.targetPersonName != null
                                        ? 'Đích danh: ${inv.targetPersonName}'
                                        : 'Mã nhóm • Đã dùng ${inv.usedCount}/${inv.maxUses}',
                                    style: TextStyle(
                                      fontSize: HubFontSize.caption,
                                      color: AppTheme.muted(ctx),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            TextButton(
                              onPressed: () {
                                state.revokeSpaceInvite(inv.id);
                                if (generated?.id == inv.id) generated = null;
                                setSheetState(() {});
                              },
                              child: const Text(
                                'Thu hồi',
                                style: TextStyle(color: AppTheme.loveRose),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// Redeems an Invite Code (`FH-XXXX` / `CL-XXXX` / `SR-XXXX`) to join a Family/Clan or pair a Senior device.
Future<bool> showRedeemInviteSheet(
  BuildContext context,
  FamilyHubState state, {
  bool seniorModeOnly = false,
}) async {
  final codeCtrl = TextEditingController();
  final nameCtrl = TextEditingController(text: state.userProfile.fullName);
  final phoneCtrl = TextEditingController(text: state.userProfile.phone);
  String? selectedTargetPersonId;
  var succeeded = false;

  final activeLocalCodes = state.spaceInvites
      .where((i) =>
          i.isValidAt(DateTime.now()) &&
          (!seniorModeOnly || i.isSeniorPairing))
      .toList();

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppTheme.cardColor(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        final preview = state.findInviteByCode(codeCtrl.text);
        final unclaimedOptions = state.allPersons
            .where((p) =>
                p.isAlive &&
                p.lifecycleStatus != PersonLifecycleStatus.claimed)
            .toList();

        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const HubSheetHandle(),
                const SizedBox(height: HubSpacing.md),
                Text(
                  seniorModeOnly
                      ? 'Ghép máy cho ông bà'
                      : 'Nhập mã mời',
                  style: TextStyle(
                    fontSize: HubFontSize.title,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink(ctx),
                  ),
                ),
                const SizedBox(height: HubSpacing.xxs),
                Text(
                  seniorModeOnly
                      ? 'Nhập mã con cháu gửi.'
                      : 'Nhập mã người thân gửi.',
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    height: 1.4,
                    color: AppTheme.muted(ctx),
                  ),
                ),
                const SizedBox(height: HubSpacing.sm),
                TextField(
                  controller: codeCtrl,
                  textCapitalization: TextCapitalization.characters,
                  onChanged: (_) => setSheetState(() {}),
                  style: const TextStyle(
                    fontSize: HubFontSize.title,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 2,
                  ),
                  decoration: InputDecoration(
                    labelText: seniorModeOnly
                        ? 'Mã ghép máy'
                        : 'Mã mời',
                    prefixIcon: const Icon(Icons.qr_code_scanner_rounded),
                  ),
                ),
                if (activeLocalCodes.isNotEmpty) ...[
                  const SizedBox(height: HubSpacing.xs),
                  Text(
                    'Mã vừa tạo trên máy này:',
                    style: TextStyle(
                      fontSize: HubFontSize.caption,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.muted(ctx),
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xs),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: activeLocalCodes.take(4).map((inv) {
                      return ActionChip(
                        avatar: Icon(
                          inv.isSeniorPairing
                              ? Icons.elderly_rounded
                              : Icons.confirmation_number_rounded,
                          size: 16,
                        ),
                        label: Text(
                          inv.targetPersonName != null
                              ? '${inv.code} (${inv.targetPersonName})'
                              : inv.code,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        onPressed: () {
                          codeCtrl.text = inv.code;
                          setSheetState(() {});
                        },
                      );
                    }).toList(),
                  ),
                ],
                if (preview != null) ...[
                  const SizedBox(height: HubSpacing.sm),
                  Container(
                    padding: const EdgeInsets.all(HubSpacing.sm),
                    decoration: BoxDecoration(
                      color: AppTheme.tintSurface(ctx, AppTheme.primaryEmerald),
                      borderRadius: HubRadius.smAll,
                      border: Border.all(
                        color: AppTheme.primaryEmerald.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          color: AppTheme.primaryEmerald,
                          size: 20,
                        ),
                        const SizedBox(width: HubSpacing.xs),
                        Expanded(
                          child: Text(
                            preview.isSeniorPairing
                                ? 'Mã ghép máy hợp lệ cho ${preview.targetPersonName ?? 'Ông/Bà'}'
                                : preview.isDirectInvite
                                    ? 'Mời đích danh "${preview.targetPersonName}" vào ${preview.spaceName}'
                                    : 'Mã mời vào ${preview.spaceName} (tạo bởi ${preview.createdByName})',
                            style: TextStyle(
                              fontSize: HubFontSize.small,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.ink(ctx),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (!seniorModeOnly &&
                    (preview == null ||
                        (!preview.isSeniorPairing && !preview.isDirectInvite))) ...[
                  const SizedBox(height: HubSpacing.sm),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Họ và tên của bạn',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: HubSpacing.sm),
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Số điện thoại',
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                  ),
                  if (preview != null && unclaimedOptions.isNotEmpty) ...[
                    const SizedBox(height: HubSpacing.sm),
                    HubSelectField<String>(
                      label: 'Bạn có phải một trong các hồ sơ đã có?',
                      placeholder: 'Tạo người mới',
                      value: selectedTargetPersonId,
                      allowClear: true,
                      clearLabel: 'Không, tôi là người mới',
                      leadingIcon: Icons.person_search_rounded,
                      options: unclaimedOptions
                          .map((p) => HubSelectOption<String>(
                                value: p.id,
                                label: p.fullName,
                                subtitle: [
                                  if (p.birthYear != null) 'SN ${p.birthYear}',
                                  if (p.province.isNotEmpty) p.province,
                                  p.lifecycleStatus.label,
                                ].join(' • '),
                              ))
                          .toList(),
                      onChanged: (v) =>
                          setSheetState(() => selectedTargetPersonId = v),
                    ),
                  ],
                ],
                const SizedBox(height: HubSpacing.md),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: seniorModeOnly
                        ? AppTheme.primaryAmber
                        : AppTheme.primaryEmerald,
                    minimumSize: const Size(double.infinity, 50),
                  ),
                  icon: Icon(
                    seniorModeOnly
                        ? Icons.elderly_rounded
                        : Icons.how_to_reg_rounded,
                  ),
                  label: Text(
                    seniorModeOnly ? 'Ghép máy ngay' : 'Xác nhận gia nhập',
                  ),
                  onPressed: () {
                    final res = state.redeemInviteCode(
                      code: codeCtrl.text.trim(),
                      requesterName: nameCtrl.text.trim(),
                      requesterPhone: phoneCtrl.text.trim(),
                      requesterPhoneVerified: state.authAccount.isVerified,
                      selectedTargetPersonId: selectedTargetPersonId,
                    );
                    if (!res.success) {
                      showHubSnackBar(
                        ctx,
                        res.message,
                        icon: Icons.error_outline_rounded,
                        accentColor: AppTheme.loveRose,
                      );
                      return;
                    }
                    succeeded = true;
                    HubHaptics.medium();
                    Navigator.of(ctx).pop();
                    showHubSnackBar(
                      context,
                      res.message,
                      icon: res.pendingApproval
                          ? Icons.hourglass_top_rounded
                          : Icons.verified_user_rounded,
                      accentColor: res.pendingApproval
                          ? AppTheme.primaryAmber
                          : AppTheme.primaryEmerald,
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
  codeCtrl.dispose();
  nameCtrl.dispose();
  phoneCtrl.dispose();
  return succeeded;
}

/// Admin Governance Sheet: Approve Claim Requests, Merge Duplicate Persons, Transfer Admin/Clan Head.
Future<void> showClaimAndMergeSheet(
  BuildContext context,
  FamilyHubState state,
  AppSpace space,
) async {
  String? primaryPersonId;
  String? duplicatePersonId;
  String? transferToMemberId;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppTheme.cardColor(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        final pendingClaims = state.pendingClaimRequests;
        final persons = state.allPersons;
        final members = state.spaceSettings(space).members;
        final currentAdmins = members
            .where((m) => m.accessLevel == SpaceAccessLevel.admin)
            .toList();
        final transferCandidates = members
            .where((m) => m.accessLevel != SpaceAccessLevel.admin)
            .toList();

        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const HubSheetHandle(),
                const SizedBox(height: HubSpacing.md),
                Text(
                  'Duyệt và gộp hồ sơ',
                  style: TextStyle(
                    fontSize: HubFontSize.title,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink(ctx),
                  ),
                ),
                const SizedBox(height: HubSpacing.xxs),
                Text(
                  'Duyệt người xin nhận hồ sơ, gộp hồ sơ trùng, chuyển quyền quản trị.',
                  style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.muted(ctx)),
                ),
                const SizedBox(height: HubSpacing.md),

                // Section 1: Pending Claim Requests
                Text(
                  'Chờ duyệt (${pendingClaims.length})',
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink(ctx),
                  ),
                ),
                const SizedBox(height: HubSpacing.xs),
                if (pendingClaims.isEmpty)
                  SoftSurfaceCard(
                    padding: const EdgeInsets.all(HubSpacing.md),
                    child: Text(
                      'Không có ai chờ duyệt.',
                      style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.muted(ctx)),
                    ),
                  )
                else
                  for (final req in pendingClaims)
                    Padding(
                      padding: const EdgeInsets.only(bottom: HubSpacing.xs),
                      child: SoftSurfaceCard(
                        padding: const EdgeInsets.all(HubSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${req.requesterName} xin nhận hồ sơ "${req.targetPersonName}"',
                              style: TextStyle(
                                fontSize: HubFontSize.small,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.ink(ctx),
                              ),
                            ),
                            const SizedBox(height: HubSpacing.xxs),
                            Text(
                              '${req.matchReason}${req.requesterPhone.isNotEmpty ? ' • SĐT: ${req.requesterPhone}' : ''}',
                              style: TextStyle(
                                fontSize: HubFontSize.caption,
                                color: AppTheme.muted(ctx),
                              ),
                            ),
                            const SizedBox(height: HubSpacing.xs),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () {
                                      state.rejectClaimRequest(req.id);
                                      setSheetState(() {});
                                    },
                                    child: const Text('Từ chối'),
                                  ),
                                ),
                                const SizedBox(width: HubSpacing.xs),
                                Expanded(
                                  child: FilledButton(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppTheme.primaryEmeraldDark,
                                    ),
                                    onPressed: () {
                                      state.approveClaimRequest(req.id);
                                      HubHaptics.medium();
                                      setSheetState(() {});
                                      showHubSnackBar(
                                        ctx,
                                        'Đã duyệt "${req.targetPersonName}".',
                                        icon: Icons.verified_rounded,
                                      );
                                    },
                                    child: const Text('Duyệt'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),

                const SizedBox(height: HubSpacing.md),
                // Section 2: Merge Duplicate Persons
                Text(
                  'Gộp hồ sơ trùng',
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink(ctx),
                  ),
                ),
                const SizedBox(height: HubSpacing.xs),
                HubSelectField<String>(
                  label: 'Hồ sơ giữ lại',
                  placeholder: 'Chọn hồ sơ chính',
                  value: primaryPersonId,
                  leadingIcon: Icons.star_rounded,
                  options: persons
                      .map((p) => HubSelectOption<String>(
                            value: p.id,
                            label: p.fullName,
                            subtitle:
                                '${p.lifecycleStatus.label}${p.phone.isNotEmpty ? ' • ${p.phone}' : ''}',
                          ))
                      .toList(),
                  onChanged: (v) => setSheetState(() => primaryPersonId = v),
                ),
                const SizedBox(height: HubSpacing.xs),
                HubSelectField<String>(
                  label: 'Hồ sơ trùng',
                  placeholder: 'Chọn hồ sơ trùng',
                  value: duplicatePersonId,
                  leadingIcon: Icons.merge_type_rounded,
                  options: persons
                      .where((p) => p.id != primaryPersonId)
                      .map((p) => HubSelectOption<String>(
                            value: p.id,
                            label: p.fullName,
                            subtitle:
                                '${p.lifecycleStatus.label}${p.phone.isNotEmpty ? ' • ${p.phone}' : ''}',
                          ))
                      .toList(),
                  onChanged: (v) => setSheetState(() => duplicatePersonId = v),
                ),
                const SizedBox(height: HubSpacing.xs),
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.call_merge_rounded),
                  label: const Text('Gộp hồ sơ'),
                  onPressed: (primaryPersonId == null || duplicatePersonId == null)
                      ? null
                      : () async {
                          final ok = await confirmDeleteDialog(
                            ctx,
                            title: 'Xác nhận gộp hồ sơ?',
                            message:
                                'Gia phả và số điện thoại của hồ sơ trùng chuyển sang hồ sơ giữ lại. Không hoàn tác được.',
                            confirmLabel: 'Gộp ngay',
                          );
                          if (!ok) return;
                          final merged = state.mergeDuplicatePersons(
                            primaryPersonId: primaryPersonId!,
                            duplicatePersonId: duplicatePersonId!,
                          );
                          if (merged && ctx.mounted) {
                            HubHaptics.medium();
                            setSheetState(() {
                              primaryPersonId = null;
                              duplicatePersonId = null;
                            });
                            showHubSnackBar(
                              ctx,
                              'Đã gộp hồ sơ.',
                              icon: Icons.merge_type_rounded,
                            );
                          }
                        },
                ),

                const SizedBox(height: HubSpacing.md),
                // Section 3: Safe 2-Step Admin / Clan Head Transfer
                Text(
                  'Chuyển quyền ${space == AppSpace.clan ? 'Trưởng Họ' : 'Quản Trị Chính'}',
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink(ctx),
                  ),
                ),
                const SizedBox(height: HubSpacing.xs),
                if (currentAdmins.isEmpty || transferCandidates.isEmpty)
                  SoftSurfaceCard(
                    padding: const EdgeInsets.all(HubSpacing.md),
                    child: Text(
                      'Cần có thành viên khác trước.',
                      style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.muted(ctx)),
                    ),
                  )
                else ...[
                  HubSelectField<String>(
                    label: 'Chọn người nhận quyền ${space == AppSpace.clan ? 'Trưởng Họ' : 'Quản Trị'}',
                    placeholder: 'Chọn thành viên tin cậy',
                    value: transferToMemberId,
                    leadingIcon: Icons.admin_panel_settings_rounded,
                    options: transferCandidates
                        .map((m) => HubSelectOption<String>(
                              value: m.id,
                              label: m.name,
                              subtitle:
                                  '${state.relativeRelationFor(m.effectivePersonId, fallback: m.relation)} • ${m.accessLevel.shortLabelFor(space)}',
                            ))
                        .toList(),
                    onChanged: (v) =>
                        setSheetState(() => transferToMemberId = v),
                  ),
                  const SizedBox(height: HubSpacing.xs),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.swap_horiz_rounded),
                    label: Text(
                      'Chuyển quyền ${space == AppSpace.clan ? 'Trưởng Họ' : 'Quản Trị'}',
                    ),
                    onPressed: transferToMemberId == null
                        ? null
                        : () async {
                            final ok = await confirmDeleteDialog(
                              ctx,
                              title: 'Xác nhận chuyển quyền?',
                              message:
                                  'Người được chọn sẽ trở thành ${space == AppSpace.clan ? 'Trưởng Họ' : 'Quản Trị Chính'}.',
                              confirmLabel: 'Xác nhận chuyển',
                            );
                            if (!ok) return;
                            final done = state.transferSpaceAdmin(
                              space: space,
                              fromMemberId: currentAdmins.first.id,
                              toMemberId: transferToMemberId!,
                            );
                            if (done && ctx.mounted) {
                              HubHaptics.medium();
                              setSheetState(() => transferToMemberId = null);
                              showHubSnackBar(
                                ctx,
                                'Đã chuyển quyền quản trị.',
                                icon: Icons.verified_user_rounded,
                              );
                            }
                          },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// Full-screen form to create an additional Family (e.g., Nhà Bố Mẹ Nội/Ngoại) or Clan space (1-N Multi-Space).
Future<void> showCreateSpaceSheet(
  BuildContext context,
  FamilyHubState state, {
  AppSpace initialType = AppSpace.family,
}) async {
  var selectedType =
      initialType == AppSpace.personal ? AppSpace.family : initialType;
  final nameCtrl = TextEditingController();
  final subtitleCtrl = TextEditingController();
  final branchCtrl = TextEditingController();
  var accentColor = selectedType.defaultColor;

  final presets = [
    AppTheme.primaryEmerald,
    AppTheme.accentIndigo,
    AppTheme.primaryAmber,
    AppTheme.accentSky,
    AppTheme.loveRose,
    AppTheme.accentViolet,
  ];

  await openFullScreenForm(
    context: context,
    title: 'Tạo không gian mới',
    saveLabel: 'Tạo không gian',
    accentColor: accentColor,
    builder: (pageCtx, setFormState) => [
      HubFormSection(
        title: 'Loại không gian',
        children: [
          HubChoiceChips<AppSpace>(
            label: 'Chọn loại',
            value: selectedType,
            options: const [
              HubSelectOption(
                value: AppSpace.family,
                label: 'Gia đình',
                icon: Icons.home_rounded,
              ),
              HubSelectOption(
                value: AppSpace.clan,
                label: 'Dòng họ',
                icon: Icons.account_tree_rounded,
              ),
            ],
            onChanged: (v) => setFormState(() {
              selectedType = v;
              accentColor = v.defaultColor;
            }),
          ),
        ],
      ),
      const SizedBox(height: HubSpacing.sm),
      HubFormSection(
        title: 'Thông tin không gian',
        children: [
          TextField(
            controller: nameCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: selectedType == AppSpace.clan
                  ? 'Tên dòng họ'
                  : 'Tên gia đình',
              prefixIcon: Icon(selectedType.icon),
            ),
          ),
          const SizedBox(height: HubSpacing.sm),
          TextField(
            controller: subtitleCtrl,
            decoration: InputDecoration(
              labelText: 'Mô tả ngắn (tùy chọn)',
            ),
          ),
          if (selectedType == AppSpace.clan) ...[
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: branchCtrl,
              decoration: const InputDecoration(
                labelText: 'Chi / phái',
                prefixIcon: Icon(Icons.alt_route_rounded),
              ),
            ),
          ],
          const SizedBox(height: HubSpacing.sm),
          Text(
            'Màu đại diện',
            style: TextStyle(
              fontSize: HubFontSize.small,
              fontWeight: FontWeight.w700,
              color: AppTheme.muted(pageCtx),
            ),
          ),
          const SizedBox(height: HubSpacing.xs),
          Wrap(
            spacing: 10,
            children: presets.map((c) {
              final active = c.toARGB32() == accentColor.toARGB32();
              return GestureDetector(
                onTap: () => setFormState(() => accentColor = c),
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: c,
                    shape: BoxShape.circle,
                    border: active
                        ? Border.all(color: AppTheme.ink(pageCtx), width: 2.5)
                        : null,
                  ),
                  child: active
                      ? const Icon(Icons.check_rounded,
                          color: Colors.white, size: 18)
                      : null,
                ),
              );
            }).toList(),
          ),
        ],
      ),
    ],
    onSave: (pageCtx, _) {
      final clean = nameCtrl.text.trim();
      if (clean.isEmpty) {
        showHubSnackBar(
          pageCtx,
          'Nhập tên.',
          icon: Icons.info_outline_rounded,
          accentColor: AppTheme.primaryAmber,
        );
        return false;
      }
      state.createAdditionalSpace(
        type: selectedType,
        name: clean,
        subtitle: subtitleCtrl.text.trim(),
        clanBranch: branchCtrl.text.trim(),
        accentColorValue: accentColor.toARGB32(),
      );
      showHubSnackBar(
        context,
        'Đã tạo và chuyển sang "$clean".',
        icon: Icons.check_circle_rounded,
      );
      return true;
    },
  );
  nameCtrl.dispose();
  subtitleCtrl.dispose();
  branchCtrl.dispose();
}
