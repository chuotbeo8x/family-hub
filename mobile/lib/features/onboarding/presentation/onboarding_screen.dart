import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/widgets/usage_limit_sheet.dart';
import '../../../core/cloud/usage_limits.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/cloud/cloud_family_service.dart';
import '../../../core/cloud/cloud_scope.dart';
import '../../../core/cloud/invite_redeem_client.dart';
import '../../../core/state/app_state.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/member_picker.dart' show HubRelationPicker;
import '../../settings/presentation/family_invite_section.dart';
import 'account_identity_sheets.dart';
import 'sign_in_screen.dart';
import 'web_qr_login.dart';

/// Các bước của luồng bắt đầu (`docs/features/bat-dau-onboarding.md`).
enum OnboardingStep {
  welcome,
  choose,
  aboutYou,
  houseName,
  inviteFamily,
  enterCode,
  previewInvite,
}

/// "Bạn là ai" dùng cho tạo nhà mới (Bước 1/2) hay dùng một mình.
enum _AboutYouPurpose { create, solo }

/// Màn bắt đầu:
/// - Màn chào: Bắt đầu, Máy của ông bà, Dùng thử.
/// - Đăng nhập; tài khoản đã có nhà/họ thì vào thẳng.
/// - Chưa có nhà: hỏi một lần "Bạn muốn làm gì?" (tạo nhà, có mã, một mình).
/// - Kết thúc vào app và gọi thẳng hộp xin quyền thông báo của hệ điều hành (không hỏi quyền khác).
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  OnboardingStep _step = OnboardingStep.welcome;
  _AboutYouPurpose _purpose = _AboutYouPurpose.create;

  final _nameCtrl = TextEditingController();
  final _familyNameCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();

  PersonGender? _gender;
  String? _nameError;
  String? _codeError;

  /// Tài khoản đã đăng nhập ở bước "Bắt đầu".
  AuthUser? _cloudUser;

  /// Kết quả xem trước mã đang mở.
  FamilyInvitePreview? _preview;

  /// Câu báo hiện ra khi màn bắt đầu đóng (vd. "Đã vào nhà X").
  String? _doneMessage;

  /// Đang đăng nhập, tạo nhà hay vào nhà: bấm thêm lần nữa không làm gì.
  bool _cloudBusy = false;
  bool _busySpinner = false;
  bool _confirmingBack = false;

  /// Bản web: công tắc "chỉ đăng nhập bằng QR" (null: đang đọc).
  bool? _webQrOnly;

  @override
  void initState() {
    super.initState();
    if (isWebBuild) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final v = await webQrLoginOnly(CloudScope.maybeOf(context));
        if (mounted) setState(() => _webQrOnly = v);
      });
    }
    // App bị tắt giữa chừng sau khi đã tạo/vào nhà (đang ở bước Mời hoặc xin
    // quyền): mở lại thì vào thẳng nhà, không bắt làm lại.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = FamilyHubScope.of(context);
      if (state.needsOnboarding && state.isAnyCloudBound) {
        state.completeOnboardingCloud();
      }
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _familyNameCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  void _go(OnboardingStep step) {
    if (!mounted) return;
    setState(() => _step = step);
  }

  void _resetDraftState() {
    _cloudUser = null;
    _purpose = _AboutYouPurpose.create;
    _gender = null;
    _nameError = null;
    _codeError = null;
    _preview = null;
    _doneMessage = null;
    _nameCtrl.clear();
    _familyNameCtrl.clear();
    _codeCtrl.clear();
  }

  /// Mỗi lúc chỉ một việc với máy chủ.
  /// Chặn bấm hai lần. [spinner] = false khi việc chạy là một hộp hay
  /// sheet mở lên (không cần vòng xoay trên nút phía sau).
  Future<void> _once(Future<void> Function() run, {bool spinner = true}) async {
    if (_cloudBusy) return;
    setState(() {
      _cloudBusy = true;
      _busySpinner = spinner;
    });
    try {
      await run();
    } finally {
      _cloudBusy = false;
      _busySpinner = false;
      if (mounted) setState(() {});
    }
  }

  String get _accountName {
    final user = _cloudUser;
    return user == null ? '' : displayNameOf(user).trim();
  }

  // ---------------------------------------------------------------------------
  // Đăng nhập và vào thẳng nhà đã có.

  Future<void> _startCloudSignIn(CloudServices cloud, FamilyHubState state) =>
      _once(() async {
        HubHaptics.selection();
        final outcome = await signInForCloudOutcome(context, cloud.auth);
        if (outcome == null || !mounted) return;
        await _continueAfterSignIn(cloud, state, outcome);
      });

  /// Web đăng nhập xong bằng QR: đi tiếp như "Bắt đầu".
  Future<void> _afterWebQr(
          CloudServices cloud, FamilyHubState state, AuthUser user) =>
      _once(() => _continueAfterSignIn(cloud, state, SignInOutcome(user)));

  /// Đã đăng nhập: có nhà thì vào lại nhà, có họ thì vào lại họ, chưa có gì
  /// thì sang bước chọn.
  Future<void> _continueAfterSignIn(
    CloudServices cloud,
    FamilyHubState state,
    SignInOutcome outcome,
  ) async {
    final navigator = Navigator.of(context);
    final FamilyMembership? found;
    try {
      found = await cloud.family.findFamily(outcome.user);
    } catch (e) {
      if (mounted) showHubSnackBar(context, cloudErrorMessage(e));
      return;
    }
    if (!mounted) return;

    if (found != null) {
      try {
        await cloud.family.enterFamily(outcome.user, found);
      } catch (e) {
        if (mounted) showHubSnackBar(context, cloudErrorMessage(e));
        return;
      }
      var clanResumeFailed = false;
      try {
        await cloud.clan?.resumeClan(outcome.user);
      } catch (_) {
        clanResumeFailed = true;
      }
      if (!mounted) return;
      state.completeOnboardingCloud();
      // Máy mới của người đã có nhà: đăng ký nhận thông báo như cũ.
      unawaited(requestNotificationPermissionAfterCloudJoin(cloud, state));
      if (navigator.mounted) {
        showHubSnackBar(
          navigator.context,
          clanResumeFailed
              ? navigator.context.l10n.onboardingClanResumeFailed
              : navigator.context.l10n.onboardingFamilyBack(found.familyName),
        );
      }
      return;
    }

    final bool hasClan;
    try {
      hasClan = await cloud.clan?.resumeClan(outcome.user) ?? false;
    } catch (e) {
      if (mounted) showHubSnackBar(context, cloudErrorMessage(e));
      return;
    }
    if (!mounted) return;
    if (hasClan) {
      state.completeOnboardingCloud();
      unawaited(requestNotificationPermissionAfterCloudJoin(cloud, state));
      if (navigator.mounted) {
        final clanName = state.spaceSettings(AppSpace.clan).name.trim();
        showHubSnackBar(
          navigator.context,
          clanName.isNotEmpty
              ? navigator.context.l10n.onboardingClanBackNamed(clanName)
              : navigator.context.l10n.onboardingClanBack,
        );
      }
      return;
    }

    setState(() {
      _cloudUser = outcome.user;
      _step = OnboardingStep.choose;
    });
  }

  Future<void> _startCloudSenior(CloudServices cloud, FamilyHubState state) =>
      _once(() async {
        HubHaptics.selection();
        await showRedeemInviteSheet(
          context,
          state,
          seniorModeOnly: true,
        );
      }, spinner: false);

  Future<void> _explore(FamilyHubState state) async {
    HubHaptics.selection();
    if (state.isAnyCloudBound) {
      showHubSnackBar(context, context.l10n.onboardingSignOutForDemo);
      return;
    }
    await state.enterExploreMode();
  }

  /// Từ "Bạn muốn làm gì?" quay về màn chào: hỏi rồi đăng xuất.
  Future<void> _handleBackToWelcome() async {
    if (_confirmingBack) return;
    final cloud = CloudScope.maybeOf(context);
    if (_cloudUser != null && cloud != null) {
      _confirmingBack = true;
      try {
        final ok = await showHubDialog(
          context: context,
          title: context.l10n.onboardingExitTitle,
          message: context.l10n.onboardingExitMessage,
          confirmLabel: context.l10n.onboardingExitConfirm,
        );
        if (!ok || !mounted) return;
        try {
          await cloud.auth.signOut();
        } catch (_) {}
        if (!mounted) return;
      } finally {
        _confirmingBack = false;
      }
    }
    setState(() {
      _resetDraftState();
      _step = OnboardingStep.welcome;
    });
  }

  Future<void> _signOutToWelcome() async {
    final cloud = CloudScope.maybeOf(context);
    try {
      await cloud?.auth.signOut();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _resetDraftState();
      _step = OnboardingStep.welcome;
    });
  }

  // ---------------------------------------------------------------------------
  // Tạo nhà mới và dùng một mình.

  void _openAboutYou(_AboutYouPurpose purpose) {
    HubHaptics.selection();
    setState(() {
      _purpose = purpose;
      _nameError = null;
      if (_nameCtrl.text.trim().isEmpty) _nameCtrl.text = _accountName;
      _step = OnboardingStep.aboutYou;
    });
  }

  void _chooseSolo() {
    // Tài khoản đã có tên thì không hỏi thêm gì.
    if (_accountName.isNotEmpty) {
      _nameCtrl.text = _accountName;
      _finishSolo(FamilyHubScope.of(context));
      return;
    }
    _openAboutYou(_AboutYouPurpose.solo);
  }

  void _submitAboutYou(FamilyHubState state) {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = context.l10n.genealogyEnterFullName);
      return;
    }
    setState(() => _nameError = null);
    HubHaptics.selection();
    if (_purpose == _AboutYouPurpose.solo) {
      _finishSolo(state);
    } else {
      _go(OnboardingStep.houseName);
    }
  }

  String _shortName(String fullName) {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    return parts.isEmpty ? '' : parts.last;
  }

  String get _suggestedHouseName {
    final short = _shortName(_nameCtrl.text);
    return short.isEmpty
        ? context.l10n.onboardingMyHome
        : context.l10n.onboardingHomeNamed(short);
  }

  Future<void> _finishSolo(FamilyHubState state) => _once(() async {
        final name = _nameCtrl.text.trim();
        state.completeOnboardingCreateNew(
          fullName: name,
          gender: _gender,
          familyName: _suggestedHouseName,
          finishOnboarding: false,
        );
        HubHaptics.medium();
        await _goPermissionsOrFinish(state);
      });

  Future<void> _createHouse(FamilyHubState state) => _once(() async {
        final name = _nameCtrl.text.trim();
        if (name.isEmpty) {
          _go(OnboardingStep.aboutYou);
          return;
        }
        final houseName = _familyNameCtrl.text.trim().isNotEmpty
            ? _familyNameCtrl.text.trim()
            : _suggestedHouseName;
        final cloud = CloudScope.maybeOf(context);
        final user = _cloudUser;
        state.completeOnboardingCreateNew(
          fullName: name,
          gender: _gender,
          familyName: houseName,
          finishOnboarding: false,
        );
        HubHaptics.medium();
        if (cloud == null || user == null) {
          // Không có máy chủ: không mời được ai, sang xin quyền.
          await _goPermissionsOrFinish(state);
          return;
        }
        if (await stopIfOverLimit(
            context, (l) => l.checkCreateSpace(LimitSpace.family))) {
          return;
        }
        if (!mounted) return;
        try {
          await cloud.family.createFamily(user, displayName: name);
        } catch (e) {
          if (mounted) {
            showHubSnackBar(
              context,
              context.l10n.onboardingCreateHomeFailed(cloudErrorMessage(e, context.l10n)),
            );
          }
          return;
        }
        if (!mounted) return;
        // Ảnh Google làm ảnh đại diện (L-003), không chặn luồng.
        state.syncFromFirebaseUser(user);
        if (state.canUseAccountPhoto &&
            !(state.userProfile.avatarPath?.isNotEmpty ?? false)) {
          unawaited(
            state
                .importAccountPhoto(media: cloud.media)
                .then<void>((_) {}, onError: (Object _) {}),
          );
        }
        _doneMessage = context.l10n.onboardingHomeCreated(houseName);
        _go(OnboardingStep.inviteFamily);
      });

  Future<void> _addPersonWithoutApp(FamilyHubState state) async {
    final nameCtrl = TextEditingController();
    String relation = RelationPresets.forSpace(AppSpace.family).first;
    String? added;
    await openFullScreenForm(
      context: context,
      title: context.l10n.onboardingAddPersonTitle,
      saveLabel: context.l10n.commonAdd,
      onSave: (pageCtx, setFormState) {
        final name = nameCtrl.text.trim();
        if (name.isEmpty) {
          showHubSnackBar(pageCtx, pageCtx.l10n.genealogyEnterFullName);
          return false;
        }
        final addedOk = state.addSpaceMember(
          AppSpace.family,
          SpaceMember(
            id: state.newUniqueId(
              'sm',
              state.spaceSettings(AppSpace.family).members.map((m) => m.id),
            ),
            name: name,
            relation: relation.trim().isEmpty ? 'Thành viên' : relation.trim(), // l10n-ignore: saved value
            role: SpaceAccessLevel.member.shortLabelFor(AppSpace.family),
          ),
        );
        if (!addedOk) {
          showHubSnackBar(pageCtx, pageCtx.l10n.commonNoPermission);
          return false;
        }
        added = name;
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: pageCtx.l10n.onboardingAddPersonHint,
          children: [
            TextField(
              controller: nameCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: pageCtx.l10n.genealogyFullName),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubRelationPicker(
              space: AppSpace.family,
              initialValue: relation,
              onChanged: (v) => relation = v,
            ),
          ],
        ),
      ],
    );
    // nameCtrl không dispose ngay: trang form còn đang đóng (hiệu ứng).
    if (added != null && mounted) {
      showHubSnackBar(context, context.l10n.onboardingPersonAdded(added!));
    }
  }

  // ---------------------------------------------------------------------------
  // Vào nhà bằng mã.

  void _openEnterCode() {
    HubHaptics.selection();
    setState(() {
      _codeError = null;
      _preview = null;
      _step = OnboardingStep.enterCode;
    });
  }

  String? _previewError(InvitePreviewStatus status) => switch (status) {
        InvitePreviewStatus.ok || InvitePreviewStatus.alreadyMember => null,
        InvitePreviewStatus.notFound => joinResultMessage(JoinResult.notFound, context.l10n),
        InvitePreviewStatus.expired => joinResultMessage(JoinResult.expired, context.l10n),
        InvitePreviewStatus.used => joinResultMessage(JoinResult.used, context.l10n),
        InvitePreviewStatus.senior =>
          context.l10n.onboardingSeniorCode,
      };

  Future<void> _checkCode(FamilyHubState state) => _once(() async {
        final cloud = CloudScope.maybeOf(context);
        final user = _cloudUser;
        if (cloud == null || user == null) return;
        final code = _codeCtrl.text.trim().toUpperCase();
        if (code.isEmpty) {
          setState(() => _codeError = context.l10n.clanEnterCode);
          return;
        }
        final FamilyInvitePreview preview;
        try {
          preview = await cloud.family.previewInvite(user, code);
        } catch (e) {
          if (mounted) setState(() => _codeError = cloudErrorMessage(e));
          return;
        }
        if (!mounted) return;
        if (preview.status == InvitePreviewStatus.alreadyMember) {
          // Đã ở nhà này (vd. vào từ máy khác): vào luôn, không hỏi gì.
          await _doJoin(state);
          return;
        }
        final error = _previewError(preview.status);
        if (error != null) {
          setState(() => _codeError = error);
          return;
        }
        HubHaptics.selection();
        setState(() {
          _codeError = null;
          _preview = preview;
          _step = OnboardingStep.previewInvite;
        });
      });

  Future<void> _join(FamilyHubState state) => _once(() => _doJoin(state));

  Future<void> _doJoin(FamilyHubState state) async {
    final cloud = CloudScope.maybeOf(context);
    final user = _cloudUser;
    if (cloud == null || user == null) return;
    final code = _codeCtrl.text.trim().toUpperCase();
    final JoinOutcome outcome;
    try {
      outcome = await cloud.family.joinWithCodeDetails(
        user,
        code,
        displayName: displayNameOf(user),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _codeError = cloudErrorMessage(e);
        _step = OnboardingStep.enterCode;
      });
      return;
    }
    if (!mounted) return;
    if (outcome.result != JoinResult.joined &&
        outcome.result != JoinResult.alreadyMember) {
      setState(() {
        _codeError = joinResultMessage(outcome.result, context.l10n);
        _step = OnboardingStep.enterCode;
      });
      return;
    }
    HubHaptics.medium();
    _doneMessage = outcome.result == JoinResult.alreadyMember
        ? context.l10n.onboardingFamilyBack(outcome.familyName)
        : context.l10n.onboardingJoinedFamily(outcome.familyName, outcome.memberCount);
    await _goPermissionsOrFinish(state);
  }

  // ---------------------------------------------------------------------------
  // Xin quyền thông báo (hộp hệ điều hành) và đóng màn bắt đầu.

  Future<void> _goPermissionsOrFinish(FamilyHubState state) async {
    unawaited(requestNotificationPermissionAfterCloudJoin(
      CloudScope.maybeOf(context),
      state,
    ));
    _finishOnboarding(state);
  }

  void _finishOnboarding(FamilyHubState state) {
    final navigator = Navigator.of(context);
    final message = _doneMessage;
    state.completeOnboardingCloud();
    if (message != null && navigator.mounted) {
      showHubSnackBar(navigator.context, message);
    }
  }

  // ---------------------------------------------------------------------------
  // Giao diện.

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    return PopScope(
      canPop: _step == OnboardingStep.welcome,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        switch (_step) {
          case OnboardingStep.choose:
            unawaited(_handleBackToWelcome());
          case OnboardingStep.aboutYou:
            _go(_cloudUser != null
                ? OnboardingStep.choose
                : OnboardingStep.welcome);
          case OnboardingStep.houseName:
            _go(OnboardingStep.aboutYou);
          case OnboardingStep.enterCode:
            _go(OnboardingStep.choose);
          case OnboardingStep.previewInvite:
            _go(OnboardingStep.enterCode);
          // Đã tạo/vào nhà: không quay lại được.
          case OnboardingStep.inviteFamily:
          case OnboardingStep.welcome:
            break;
        }
      },
      child: Scaffold(
        backgroundColor: AppTheme.canvasColor(context),
        body: SafeArea(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: switch (_step) {
              OnboardingStep.welcome => _buildWelcome(context, state),
              OnboardingStep.choose => _buildChoose(context, state),
              OnboardingStep.aboutYou => _buildAboutYou(context, state),
              OnboardingStep.houseName => _buildHouseName(context, state),
              OnboardingStep.inviteFamily => _buildInvite(context, state),
              OnboardingStep.enterCode => _buildEnterCode(context, state),
              OnboardingStep.previewInvite => _buildPreview(context, state),
            },
          ),
        ),
      ),
    );
  }

  /// Một bước: tiêu đề ở trên, nội dung cuộn, khung tối đa 560px ở giữa.
  Widget _page({
    required Key key,
    Widget? header,
    required List<Widget> children,
  }) {
    if (context.hubUsesSplitView) {
      return LayoutBuilder(
        key: key,
        builder: (context, box) => SingleChildScrollView(
          physics: AppTheme.scrollPhysics,
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: math.max(0.0, box.maxHeight - 48),
            ),
            child: Center(
              child: HubContentFrame(
                maxWidth: HubBreakpoints.maxFormWidth,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (header != null) ...[
                      header,
                      const SizedBox(height: HubSpacing.sm),
                    ],
                    ...children,
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    final body = SingleChildScrollView(
      physics: AppTheme.scrollPhysics,
      padding:
          EdgeInsets.fromLTRB(20, header == null ? 20 : HubSpacing.sm, 20, 28),
      child: HubContentFrame(
        maxWidth: HubBreakpoints.maxFormWidth,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
    if (header == null) return KeyedSubtree(key: key, child: body);
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [header, Expanded(child: body)],
    );
  }

  Widget _primaryButton(String label, VoidCallback? onPressed,
          {IconData icon = Icons.arrow_forward_rounded}) =>
      FilledButton.icon(
        style: FilledButton.styleFrom(
          minimumSize: const Size(double.infinity, 54),
        ),
        icon: _cloudBusy && _busySpinner
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(icon),
        label: hubButtonLabel(label),
        onPressed: _cloudBusy ? null : onPressed,
      );

  Widget _mutedText(BuildContext context, String text) => Text(
        text,
        style: TextStyle(
          fontSize: HubFontSize.small,
          color: AppTheme.muted(context),
          height: 1.4,
        ),
      );

  Widget _buildWelcome(BuildContext context, FamilyHubState state) {
    final cloud = CloudScope.maybeOf(context);
    if (isWebBuild && cloud != null && cloud.webLogin != null) {
      if (_webQrOnly == null) {
        return const Center(
          key: ValueKey('onboarding_welcome_loading'),
          child: CircularProgressIndicator(),
        );
      }
      if (_webQrOnly == true) {
        return WebQrLoginPage(
          key: const ValueKey('onboarding_welcome'),
          client: cloud.webLogin!,
          auth: cloud.auth,
          onSignedIn: (user) => _afterWebQr(cloud, state, user),
        );
      }
    }
    return _page(
      key: const ValueKey('onboarding_welcome'),
      children: [
        Container(
          padding: const EdgeInsets.all(HubSpacing.lg),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF065F46), AppTheme.primaryEmerald],
            ),
            borderRadius: HubRadius.lgAll,
            boxShadow: AppTheme.coloredShadow(AppTheme.primaryEmerald),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                label: context.l10n.onboardingAppLabel,
                child: ExcludeSemantics(
                  child: Row(
                    children: [
                      Image.asset('assets/brand/giaky_mark_white.png',
                          height: 30),
                      const SizedBox(width: HubSpacing.xs),
                      Image.asset('assets/brand/giaky_wordmark_white.png',
                          height: 26),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: HubSpacing.md),
              Text(
                context.l10n.onboardingHeadline,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: HubSpacing.xs),
              Text(
                context.l10n.onboardingIntro,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.9),
                  fontSize: HubFontSize.small,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: HubSpacing.lg),
        ..._welcomeActions(cloud, state),
      ],
    );
  }

  List<Widget> _welcomeActions(CloudServices? cloud, FamilyHubState state) {
    final webQr = isWebBuild ? cloud?.webLogin : null;
    return [
      _primaryButton(
        context.l10n.commonStart,
        cloud != null
            ? () => _startCloudSignIn(cloud, state)
            : () => _openAboutYou(_AboutYouPurpose.solo),
      ),
      if (cloud != null) ...[
        const SizedBox(height: HubSpacing.sm),
        _OnboardingChoiceCard(
          icon: Icons.elderly_rounded,
          color: AppTheme.primaryEmerald,
          title: context.l10n.inviteSeniorDevice,
          subtitle: context.l10n.onboardingSeniorHint,
          onTap: () => _startCloudSenior(cloud, state),
        ),
        if (webQr != null) ...[
          const SizedBox(height: HubSpacing.sm),
          _OnboardingChoiceCard(
            icon: Icons.qr_code_2_rounded,
            color: AppTheme.primaryEmerald,
            title: context.l10n.commonSignInWithPhone,
            subtitle: context.l10n.onboardingPhoneLoginHint,
            onTap: () => _once(() async {
              final outcome = await Navigator.of(context).push<SignInOutcome>(
                HubPageRoute<SignInOutcome>(
                  builder: (_) =>
                      WebQrLoginScreen(client: webQr, auth: cloud.auth),
                ),
              );
              if (outcome == null || !mounted) return;
              await _continueAfterSignIn(cloud, state, outcome);
            }, spinner: false),
          ),
        ],
      ],
      const SizedBox(height: HubSpacing.md),
      Center(
        child: TextButton.icon(
          icon: const Icon(Icons.explore_outlined, size: 19),
          label: hubButtonLabel(context.l10n.onboardingTryDemo),
          onPressed: () => _explore(state),
        ),
      ),
    ];
  }

  Widget _buildChoose(BuildContext context, FamilyHubState state) {
    final name = _accountName;
    return _page(
      key: const ValueKey('onboarding_choose_flow'),
      header: _stepHeader(
        context,
        title: name.isEmpty
              ? context.l10n.onboardingHello
              : context.l10n.onboardingHelloName(name),
        subtitle: context.l10n.onboardingNoFamilyYet,
        onBack: _handleBackToWelcome,
      ),
      children: [
        _OnboardingChoiceCard(
          icon: Icons.add_home_work_rounded,
          color: AppTheme.primaryEmerald,
          title: context.l10n.onboardingCreateHome,
          subtitle: context.l10n.onboardingCreateHomeHint,
          onTap: () => _openAboutYou(_AboutYouPurpose.create),
        ),
        const SizedBox(height: HubSpacing.sm),
        _OnboardingChoiceCard(
          icon: Icons.vpn_key_rounded,
          color: AppTheme.primaryEmerald,
          title: context.l10n.onboardingHaveCode,
          subtitle: context.l10n.onboardingHaveCodeHint,
          onTap: _openEnterCode,
        ),
        const SizedBox(height: HubSpacing.sm),
        _OnboardingChoiceCard(
          icon: Icons.person_rounded,
          color: AppTheme.primaryEmerald,
          title: context.l10n.onboardingSolo,
          subtitle: context.l10n.onboardingSoloHint,
          onTap: () {
            HubHaptics.selection();
            _chooseSolo();
          },
        ),
        const SizedBox(height: HubSpacing.md),
        Center(
          child: TextButton(
            onPressed: _signOutToWelcome,
            child: hubButtonLabel(context.l10n.accountSignOut),
          ),
        ),
      ],
    );
  }

  Widget _buildAboutYou(BuildContext context, FamilyHubState state) {
    final creating = _purpose == _AboutYouPurpose.create;
    return _page(
      key: const ValueKey('onboarding_step1'),
      header: _stepHeader(
        context,
        stepLabel: creating ? context.l10n.onboardingStep(1, 2) : null,
        title: context.l10n.onboardingWhoAreYou,
        onBack: () => _go(_cloudUser != null
            ? OnboardingStep.choose
            : OnboardingStep.welcome),
      ),
      children: [
        TextField(
          controller: _nameCtrl,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          onChanged: (_) {
            if (_nameError != null) setState(() => _nameError = null);
          },
          onSubmitted: (_) => _submitAboutYou(state),
          decoration: InputDecoration(
            labelText: context.l10n.genealogyFullName,
            prefixIcon: const Icon(Icons.person_rounded),
            errorText: _nameError,
          ),
        ),
        const SizedBox(height: HubSpacing.sm),
        HubChoiceChips<PersonGender>(
          label: context.l10n.commonGender,
          value: _gender,
          options: [
            HubSelectOption(
              value: PersonGender.male,
              label: context.l10n.commonMale,
              icon: Icons.male_rounded,
            ),
            HubSelectOption(
              value: PersonGender.female,
              label: context.l10n.commonFemale,
              icon: Icons.female_rounded,
            ),
          ],
          onChanged: (v) => setState(() => _gender = v),
        ),
        const SizedBox(height: HubSpacing.sm),
        _mutedText(context, context.l10n.onboardingProfileLater),
        const SizedBox(height: HubSpacing.lg),
        _primaryButton(context.l10n.commonContinue, () => _submitAboutYou(state)),
      ],
    );
  }

  Widget _buildHouseName(BuildContext context, FamilyHubState state) {
    return _page(
      key: const ValueKey('onboarding_step2'),
      header: _stepHeader(
        context,
        stepLabel: context.l10n.onboardingStep(2, 2),
        title: context.l10n.onboardingYourHome,
        onBack: () => _go(OnboardingStep.aboutYou),
      ),
      children: [
        TextField(
          controller: _familyNameCtrl,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _createHouse(state),
          decoration: InputDecoration(
            labelText: context.l10n.onboardingHomeName,
            hintText: _suggestedHouseName,
            prefixIcon: const Icon(Icons.home_rounded),
          ),
        ),
        const SizedBox(height: HubSpacing.sm),
        _mutedText(context,
            context.l10n.onboardingDefaultNameHint(_suggestedHouseName)),
        const SizedBox(height: HubSpacing.lg),
        _primaryButton(context.l10n.onboardingCreateHomeButton, () => _createHouse(state),
            icon: Icons.check_circle_rounded),
      ],
    );
  }

  Widget _buildInvite(BuildContext context, FamilyHubState state) {
    return _page(
      key: const ValueKey('onboarding_invite'),
      header: _stepHeader(
        context,
        title: context.l10n.onboardingInviteTitle,
        subtitle: context.l10n.onboardingInviteHint,
      ),
      children: [
        const FamilyInviteSection(embedded: true),
        const SizedBox(height: HubSpacing.sm),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.person_add_alt_rounded, size: 19),
            label: hubButtonLabel(context.l10n.onboardingAddPersonTitle),
            onPressed: () => _addPersonWithoutApp(state),
          ),
        ),
        _mutedText(
          context,
          context.l10n.onboardingInviteTargetHint,
        ),
        const SizedBox(height: HubSpacing.lg),
        _primaryButton(
          context.l10n.onboardingDoneEnter,
          () => _goPermissionsOrFinish(state),
          icon: Icons.home_rounded,
        ),
      ],
    );
  }

  Widget _buildEnterCode(BuildContext context, FamilyHubState state) {
    return _page(
      key: const ValueKey('onboarding_enter_code'),
      header: _stepHeader(
        context,
        title: context.l10n.onboardingEnterCodeTitle,
        subtitle: context.l10n.onboardingEnterCodeHint,
        onBack: () => _go(OnboardingStep.choose),
      ),
      children: [
        TextField(
          key: const ValueKey('onboarding_code_field'),
          controller: _codeCtrl,
          autofocus: true,
          autocorrect: false,
          enableSuggestions: false,
          textAlign: TextAlign.center,
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.go,
          maxLength: inviteCodeLength,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
            _UpperCaseFormatter(),
          ],
          style: TextStyle(
            fontSize: HubFontSize.display + 6,
            fontWeight: FontWeight.w800,
            letterSpacing: 8,
            color: AppTheme.ink(context),
          ),
          onChanged: (_) {
            if (_codeError != null) setState(() => _codeError = null);
          },
          onSubmitted: (_) => _checkCode(state),
          decoration: InputDecoration(
            labelText: context.l10n.commonInviteCode,
            counterText: '',
            errorText: _codeError,
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: HubSpacing.lg),
        _primaryButton(context.l10n.commonContinue, () => _checkCode(state)),
      ],
    );
  }

  Widget _buildPreview(BuildContext context, FamilyHubState state) {
    final p = _preview;
    final lines = <Widget>[
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          p?.familyName ?? context.l10n.commonFamily,
          maxLines: 1,
          style: TextStyle(
            fontSize: HubFontSize.display,
            fontWeight: FontWeight.w800,
            color: AppTheme.ink(context),
          ),
        ),
      ),
      if (p?.adminName != null) ...[
        const SizedBox(height: HubSpacing.xs),
        _infoLine(
            context, Icons.verified_user_rounded, context.l10n.onboardingAdminLine(p!.adminName!)),
      ],
      if (p?.targetName != null) ...[
        const SizedBox(height: HubSpacing.xs),
        _infoLine(
            context, Icons.person_rounded, context.l10n.onboardingCodeFor(p!.targetName!)),
      ],
    ];
    return _page(
      key: const ValueKey('onboarding_preview'),
      header: _stepHeader(
        context,
        title: context.l10n.onboardingAboutToJoin,
        onBack: () => _go(OnboardingStep.enterCode),
      ),
      children: [
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: lines,
          ),
        ),
        const SizedBox(height: HubSpacing.lg),
        _primaryButton(context.l10n.accountEnterFamily, () => _join(state), icon: Icons.home_rounded),
        const SizedBox(height: HubSpacing.sm),
        Center(
          child: TextButton(
            onPressed: () {
              _codeCtrl.clear();
              _openEnterCode();
            },
            child: hubButtonLabel(context.l10n.onboardingWrongHome),
          ),
        ),
      ],
    );
  }

  Widget _infoLine(BuildContext context, IconData icon, String text) => Row(
        children: [
          Icon(icon, size: 18, color: AppTheme.muted(context)),
          const SizedBox(width: HubSpacing.xs),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: HubFontSize.body,
                color: AppTheme.ink(context),
              ),
            ),
          ),
        ],
      );

  Widget _stepHeader(
    BuildContext context, {
    String? stepLabel,
    required String title,
    String? subtitle,
    VoidCallback? onBack,
  }) {
    return HubContentFrame(
      maxWidth: HubBreakpoints.maxFormWidth,
      child: Padding(
        padding: EdgeInsets.fromLTRB(HubSpacing.sm,
            onBack == null ? HubSpacing.lg : HubSpacing.xs, 20, HubSpacing.xs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (onBack != null || stepLabel != null)
              Row(
                children: [
                  if (onBack != null)
                    IconButton(
                      tooltip: context.l10n.commonBack,
                      onPressed: onBack,
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                  const SizedBox(width: HubSpacing.xxs),
                  if (stepLabel != null)
                    Expanded(
                      child: Text(
                        stepLabel,
                        maxLines: 1,
                        softWrap: false,
                        style: const TextStyle(
                          fontSize: HubFontSize.small,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primaryEmerald,
                        ),
                      ),
                    ),
                ],
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: HubSpacing.xs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      title,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: HubFontSize.display,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ink(context),
                      ),
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: HubSpacing.xxs),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: HubFontSize.small,
                        color: AppTheme.muted(context),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UpperCaseFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) =>
      newValue.copyWith(text: newValue.text.toUpperCase());
}

class _OnboardingChoiceCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _OnboardingChoiceCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SoftSurfaceCard(
      onTap: onTap,
      padding: EdgeInsets.zero,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Padding(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SoftIconBadge(icon: icon, color: color, size: 48),
              const SizedBox(width: HubSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        title,
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(
                          fontSize: HubFontSize.body,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.ink(context),
                        ),
                      ),
                    ),
                    const SizedBox(height: HubSpacing.xxs),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: HubFontSize.small,
                        height: 1.4,
                        color: AppTheme.muted(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: HubSpacing.xs),
              Icon(
                Icons.chevron_right_rounded,
                color: AppTheme.muted(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
