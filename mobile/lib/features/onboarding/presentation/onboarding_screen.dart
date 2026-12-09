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
import '../../../core/platform/platform_runtime.dart' as platform;
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/member_picker.dart' show HubRelationPicker;
import '../../settings/presentation/family_invite_section.dart';
import 'account_identity_sheets.dart';
import 'permission_primer_screen.dart';
import 'sign_in_screen.dart';
import 'web_qr_login.dart';

/// Các bước của luồng bắt đầu (L-006, `docs/features/bat-dau-onboarding.md`).
enum OnboardingStep {
  welcome,
  choose,
  aboutYou,
  houseName,
  inviteFamily,
  enterCode,
  previewInvite,
  permissions,
}

/// "Bạn là ai" dùng cho tạo nhà mới (Bước 1/2) hay dùng một mình.
enum _AboutYouPurpose { create, solo }

/// Màn bắt đầu:
/// - Màn chào: Bắt đầu, Máy của ông bà, Dùng thử.
/// - Đăng nhập; tài khoản đã có nhà/họ thì vào thẳng.
/// - Chưa có nhà: hỏi một lần "Bạn muốn làm gì?" (tạo nhà, có mã, một mình).
/// - Kết thúc bằng một màn xin quyền (chỉ trên điện thoại).
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  /// Test thay thao tác xin quyền thật.
  @visibleForTesting
  static PermissionPrimerActions Function(
    CloudServices? cloud,
    FamilyHubState state,
  )? debugPermissionActions;

  /// Test giả lập điện thoại (mặc định: máy thật có phải Android/iOS).
  @visibleForTesting
  static bool? debugIsMobileNative;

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

  bool get _isMobile =>
      OnboardingScreen.debugIsMobileNative ?? platform.isMobileNative;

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
              ? 'Đã vào gia đình, nhưng chưa tải được dòng họ lúc này.'
              : 'Đã vào lại nhà ${found.familyName}',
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
              ? 'Đã vào lại dòng họ $clanName'
              : 'Đã vào lại dòng họ',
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
      showHubSnackBar(context, 'Đăng xuất trước khi dùng dữ liệu mẫu.');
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
          title: 'Thoát và đăng xuất?',
          message: 'Bạn sẽ về màn chào. Đăng nhập lại lúc nào cũng được.',
          confirmLabel: 'Thoát và đăng xuất',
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
      setState(() => _nameError = 'Nhập họ và tên.');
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
    return short.isEmpty ? 'Nhà của tôi' : 'Nhà $short';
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
              'Chưa tạo được nhà trên mạng. ${cloudErrorMessage(e)}',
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
        _doneMessage = 'Đã tạo nhà $houseName';
        _go(OnboardingStep.inviteFamily);
      });

  Future<void> _addPersonWithoutApp(FamilyHubState state) async {
    final nameCtrl = TextEditingController();
    String relation = RelationPresets.forSpace(AppSpace.family).first;
    String? added;
    await openFullScreenForm(
      context: context,
      title: 'Thêm người chưa dùng app',
      saveLabel: 'Thêm',
      onSave: (pageCtx, setFormState) {
        final name = nameCtrl.text.trim();
        if (name.isEmpty) {
          showHubSnackBar(pageCtx, 'Nhập họ và tên.');
          return false;
        }
        state.addSpaceMember(
          AppSpace.family,
          SpaceMember(
            id: 'sm_${DateTime.now().millisecondsSinceEpoch}',
            name: name,
            relation: relation.trim().isEmpty ? 'Thành viên' : relation.trim(),
            role: SpaceAccessLevel.member.shortLabelFor(AppSpace.family),
          ),
        );
        added = name;
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Con nhỏ, ông bà hay người chưa có điện thoại',
          children: [
            TextField(
              controller: nameCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Họ và tên'),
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
      showHubSnackBar(context, 'Đã thêm $added vào nhà.');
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
        InvitePreviewStatus.notFound => joinResultMessage(JoinResult.notFound),
        InvitePreviewStatus.expired => joinResultMessage(JoinResult.expired),
        InvitePreviewStatus.used => joinResultMessage(JoinResult.used),
        InvitePreviewStatus.senior =>
          'Mã này dùng để ghép máy Ông/Bà, hãy chọn mục Máy của ông bà.',
      };

  Future<void> _checkCode(FamilyHubState state) => _once(() async {
        final cloud = CloudScope.maybeOf(context);
        final user = _cloudUser;
        if (cloud == null || user == null) return;
        final code = _codeCtrl.text.trim().toUpperCase();
        if (code.isEmpty) {
          setState(() => _codeError = 'Nhập mã mời.');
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
        _codeError = joinResultMessage(outcome.result);
        _step = OnboardingStep.enterCode;
      });
      return;
    }
    HubHaptics.medium();
    _doneMessage = outcome.result == JoinResult.alreadyMember
        ? 'Đã vào lại nhà ${outcome.familyName}'
        : 'Đã vào nhà ${outcome.familyName} (${outcome.memberCount} thành viên)';
    await _goPermissionsOrFinish(state);
  }

  // ---------------------------------------------------------------------------
  // Xin quyền và đóng màn bắt đầu.

  PermissionPrimerActions _permissionActions(FamilyHubState state) {
    final cloud = CloudScope.maybeOf(context);
    final factory = OnboardingScreen.debugPermissionActions;
    return factory != null
        ? factory(cloud, state)
        : PermissionPrimerActions.real(cloud, state);
  }

  Future<void> _goPermissionsOrFinish(FamilyHubState state) async {
    var show = false;
    try {
      show = await shouldShowPermissionPrimer(
        _permissionActions(state),
        isMobileNative: _isMobile,
      );
    } catch (_) {
      show = false;
    }
    if (!mounted) return;
    if (show) {
      _go(OnboardingStep.permissions);
    } else {
      // Không hiện màn xin quyền (web, máy tính, hoặc máy đã cho đủ quyền):
      // vẫn đăng ký nhận thông báo đẩy như trước.
      unawaited(requestNotificationPermissionAfterCloudJoin(
          CloudScope.maybeOf(context), state));
      _finishOnboarding(state);
    }
  }

  /// Sau màn xin quyền: nếu thông báo đã được cho (lúc này hoặc từ trước)
  /// thì đăng ký nhận thông báo đẩy. Không hỏi thêm hộp nào.
  void _finishAfterPrimer(FamilyHubState state) {
    final cloud = CloudScope.maybeOf(context);
    final actions = _permissionActions(state);
    unawaited(() async {
      bool granted;
      try {
        granted = await actions.hasNotification();
      } catch (_) {
        granted = false;
      }
      if (granted) {
        await requestNotificationPermissionAfterCloudJoin(cloud, state);
      }
    }());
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
          case OnboardingStep.permissions:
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
              OnboardingStep.permissions => _buildPermissions(context, state),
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
                label: 'Gia Ký, giữ nếp nhà, nối dòng họ',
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
              const Text(
                'Gìn giữ nếp nhà,\nkết nối nhiều thế hệ',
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
                'Ghi lại việc nhà, ngày giỗ, gia phả. Cả nhà cùng xem, ông bà cũng dùng được.',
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
        if (isWebBuild && cloud != null && _webQrOnly == null)
          const Center(child: CircularProgressIndicator())
        else if (isWebBuild &&
            cloud != null &&
            cloud.webLogin != null &&
            _webQrOnly == true)
          WebQrLoginPanel(
            client: cloud.webLogin!,
            auth: cloud.auth,
            onSignedIn: (user) => _afterWebQr(cloud, state, user),
          )
        else
          ..._welcomeActions(cloud, state),
      ],
    );
  }

  List<Widget> _welcomeActions(CloudServices? cloud, FamilyHubState state) {
    final webQr = isWebBuild ? cloud?.webLogin : null;
    return [
      _primaryButton(
        'Bắt đầu',
        cloud != null
            ? () => _startCloudSignIn(cloud, state)
            : () => _openAboutYou(_AboutYouPurpose.solo),
      ),
      if (cloud != null) ...[
        const SizedBox(height: HubSpacing.sm),
        _OnboardingChoiceCard(
          icon: Icons.elderly_rounded,
          color: AppTheme.primaryEmerald,
          title: 'Máy của ông bà',
          subtitle: 'Nhập mã con cháu gửi. Chữ to, dễ bấm. Không cần mật khẩu.',
          onTap: () => _startCloudSenior(cloud, state),
        ),
        if (webQr != null) ...[
          const SizedBox(height: HubSpacing.sm),
          _OnboardingChoiceCard(
            icon: Icons.qr_code_2_rounded,
            color: AppTheme.primaryEmerald,
            title: 'Đăng nhập bằng điện thoại',
            subtitle: 'Quét mã QR bằng app Gia Ký, không cần mật khẩu.',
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
          label: hubButtonLabel('Dùng thử với dữ liệu mẫu'),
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
        title: name.isEmpty ? 'Xin chào' : 'Xin chào, $name',
        subtitle: 'Tài khoản này chưa ở nhà nào.',
        onBack: _handleBackToWelcome,
      ),
      children: [
        _OnboardingChoiceCard(
          icon: Icons.add_home_work_rounded,
          color: AppTheme.primaryEmerald,
          title: 'Tạo nhà mới',
          subtitle: 'Bạn làm quản trị, mời cả nhà.',
          onTap: () => _openAboutYou(_AboutYouPurpose.create),
        ),
        const SizedBox(height: HubSpacing.sm),
        _OnboardingChoiceCard(
          icon: Icons.vpn_key_rounded,
          color: AppTheme.primaryEmerald,
          title: 'Tôi có mã mời',
          subtitle: 'Người thân gửi mã 6 ký tự.',
          onTap: _openEnterCode,
        ),
        const SizedBox(height: HubSpacing.sm),
        _OnboardingChoiceCard(
          icon: Icons.person_rounded,
          color: AppTheme.primaryEmerald,
          title: 'Dùng một mình trước',
          subtitle: 'Mời người thân sau cũng được.',
          onTap: () {
            HubHaptics.selection();
            _chooseSolo();
          },
        ),
        const SizedBox(height: HubSpacing.md),
        Center(
          child: TextButton(
            onPressed: _signOutToWelcome,
            child: hubButtonLabel('Đăng xuất'),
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
        stepLabel: creating ? 'Bước 1/2' : null,
        title: 'Bạn là ai',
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
            labelText: 'Họ và tên',
            prefixIcon: const Icon(Icons.person_rounded),
            errorText: _nameError,
          ),
        ),
        const SizedBox(height: HubSpacing.sm),
        HubChoiceChips<PersonGender>(
          label: 'Giới tính',
          value: _gender,
          options: const [
            HubSelectOption(
              value: PersonGender.male,
              label: 'Nam',
              icon: Icons.male_rounded,
            ),
            HubSelectOption(
              value: PersonGender.female,
              label: 'Nữ',
              icon: Icons.female_rounded,
            ),
          ],
          onChanged: (v) => setState(() => _gender = v),
        ),
        const SizedBox(height: HubSpacing.sm),
        _mutedText(context, 'Ngày sinh, quê quán: thêm sau trong Hồ sơ.'),
        const SizedBox(height: HubSpacing.lg),
        _primaryButton('Tiếp tục', () => _submitAboutYou(state)),
      ],
    );
  }

  Widget _buildHouseName(BuildContext context, FamilyHubState state) {
    return _page(
      key: const ValueKey('onboarding_step2'),
      header: _stepHeader(
        context,
        stepLabel: 'Bước 2/2',
        title: 'Nhà của bạn',
        onBack: () => _go(OnboardingStep.aboutYou),
      ),
      children: [
        TextField(
          controller: _familyNameCtrl,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _createHouse(state),
          decoration: InputDecoration(
            labelText: 'Tên nhà',
            hintText: _suggestedHouseName,
            prefixIcon: const Icon(Icons.home_rounded),
          ),
        ),
        const SizedBox(height: HubSpacing.sm),
        _mutedText(context,
            'Để trống thì dùng "$_suggestedHouseName". Đổi tên sau cũng được.'),
        const SizedBox(height: HubSpacing.lg),
        _primaryButton('Tạo nhà', () => _createHouse(state),
            icon: Icons.check_circle_rounded),
      ],
    );
  }

  Widget _buildInvite(BuildContext context, FamilyHubState state) {
    return _page(
      key: const ValueKey('onboarding_invite'),
      header: _stepHeader(
        context,
        title: 'Mời người thân',
        subtitle: 'Gửi mã cho người thân để họ vào cùng nhà.',
      ),
      children: [
        const FamilyInviteSection(embedded: true),
        const SizedBox(height: HubSpacing.sm),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.person_add_alt_rounded, size: 19),
            label: hubButtonLabel('Thêm người chưa dùng app'),
            onPressed: () => _addPersonWithoutApp(state),
          ),
        ),
        _mutedText(
          context,
          'Thêm con nhỏ, ông bà trước rồi chọn ở ô "Gắn với hồ sơ" để mã đó dành riêng cho họ.',
        ),
        const SizedBox(height: HubSpacing.lg),
        _primaryButton(
          'Xong, vào nhà',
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
        title: 'Nhập mã mời',
        subtitle: 'Người thân gửi cho bạn mã 6 ký tự.',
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
            labelText: 'Mã mời',
            counterText: '',
            errorText: _codeError,
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: HubSpacing.lg),
        _primaryButton('Tiếp tục', () => _checkCode(state)),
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
          p?.familyName ?? 'Gia đình',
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
            context, Icons.verified_user_rounded, 'Quản trị: ${p!.adminName}'),
      ],
      if (p?.targetName != null) ...[
        const SizedBox(height: HubSpacing.xs),
        _infoLine(
            context, Icons.person_rounded, 'Mã này dành cho: ${p!.targetName}'),
      ],
    ];
    return _page(
      key: const ValueKey('onboarding_preview'),
      header: _stepHeader(
        context,
        title: 'Bạn sắp vào',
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
        _primaryButton('Vào nhà', () => _join(state), icon: Icons.home_rounded),
        const SizedBox(height: HubSpacing.sm),
        Center(
          child: TextButton(
            onPressed: () {
              _codeCtrl.clear();
              _openEnterCode();
            },
            child: hubButtonLabel('Không phải nhà này? Nhập mã khác'),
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

  Widget _buildPermissions(BuildContext context, FamilyHubState state) {
    return HubContentFrame(
      key: const ValueKey('onboarding_permissions'),
      maxWidth: HubBreakpoints.maxFormWidth,
      child: PermissionPrimerScreen(
        actions: _permissionActions(state),
        onDone: () => _finishAfterPrimer(state),
      ),
    );
  }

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
                      tooltip: 'Quay lại',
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
