import 'dart:async';

import 'package:flutter/material.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/cloud/cloud_family_service.dart';
import '../../../core/cloud/cloud_scope.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import '../../../core/widgets/hub_select.dart';
import 'account_identity_sheets.dart';
import 'sign_in_screen.dart';
import '../../../core/utils/hub_clock.dart';

enum _OnboardingFlow { create, join }

/// Màn chào lần đầu:
/// - Có Firebase: Đăng nhập / Tạo gia đình mới / Vào nhà bằng mã mời / Dùng thử.
/// - Không có Firebase: Dùng một mình trên máy này / Dùng thử.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  // 0 = Màn chào, 1 = Hồ sơ của bạn, 2 = Tổ ấm & người thân,
  // 3 = Chọn "Tạo gia đình mới" hay "Vào nhà bằng mã" (sau khi Đăng nhập chưa có nhà).
  int _step = 0;
  _OnboardingFlow _flow = _OnboardingFlow.create;

  final _nameCtrl = TextEditingController();
  final _nickCtrl = TextEditingController();
  final _birthCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _familyNameCtrl = TextEditingController();

  PersonGender? _gender;
  String _province = '';
  bool _skipNameField = false;
  bool _registeredWithName = false;
  final List<_QuickRelativeDraft> _relatives = [];

  /// Tài khoản đã đăng nhập trên Firebase ở màn chào.
  AuthUser? _cloudUser;

  /// Đang đăng nhập hay vào nhà: bấm thêm lần nữa không mở thêm màn.
  bool _cloudBusy = false;
  bool _confirmingBack = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _nickCtrl.dispose();
    _birthCtrl.dispose();
    _phoneCtrl.dispose();
    _familyNameCtrl.dispose();
    for (final r in _relatives) {
      r.dispose();
    }
    super.dispose();
  }

  void _resetDraftState() {
    _cloudUser = null;
    _registeredWithName = false;
    _skipNameField = false;
    _flow = _OnboardingFlow.create;
    _gender = null;
    _province = '';
    _nameCtrl.clear();
    _nickCtrl.clear();
    _birthCtrl.clear();
    _phoneCtrl.clear();
    _familyNameCtrl.clear();
    for (final r in _relatives) {
      r.dispose();
    }
    _relatives.clear();
  }

  void _addRelativeRow({
    String relation = 'Vợ',
    PersonGender gender = PersonGender.female,
  }) {
    HubHaptics.selection();
    setState(() {
      _relatives.add(_QuickRelativeDraft(relation: relation, gender: gender));
    });
  }

  /// Mỗi lúc chỉ một việc đăng nhập/vào nhà.
  Future<void> _once(Future<void> Function() run) async {
    if (_cloudBusy) return;
    _cloudBusy = true;
    try {
      await run();
    } finally {
      _cloudBusy = false;
    }
  }

  void _enterProfileStep(SignInOutcome outcome, _OnboardingFlow flow) {
    final fbName = outcome.user.displayName?.trim() ?? '';
    _nameCtrl.text = fbName;
    _skipNameField = outcome.registeredWithName && fbName.isNotEmpty;
    _gender = null;
    _province = '';
    _flow = flow;
    _cloudUser = outcome.user;
    _registeredWithName = outcome.registeredWithName;
    _step = 1;
  }

  Future<void> _signInFlow(
    CloudServices cloud,
    FamilyHubState state, {
    _OnboardingFlow? targetFlow,
  }) =>
      _once(() async {
        HubHaptics.selection();
        final navigator = Navigator.of(context);
        final outcome = await signInForCloudOutcome(context, cloud.auth);
        if (outcome == null || !mounted) return;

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

        if (targetFlow == null) {
          setState(() {
            _cloudUser = outcome.user;
            _registeredWithName = outcome.registeredWithName;
            _step = 3;
          });
          return;
        }

        setState(() {
          _enterProfileStep(outcome, targetFlow);
        });
      });

  Future<void> _startCloudSignIn(CloudServices cloud, FamilyHubState state) =>
      _signInFlow(cloud, state);

  Future<void> _startCloudCreate(CloudServices cloud, FamilyHubState state) =>
      _signInFlow(cloud, state, targetFlow: _OnboardingFlow.create);

  Future<void> _startCloudJoin(CloudServices cloud, FamilyHubState state) =>
      _signInFlow(cloud, state, targetFlow: _OnboardingFlow.join);

  Future<void> _startCloudSenior(CloudServices cloud, FamilyHubState state) =>
      _once(() async {
        HubHaptics.selection();
        await showRedeemInviteSheet(
          context,
          state,
          seniorModeOnly: true,
        );
      });

  Future<void> _explore(FamilyHubState state) async {
    HubHaptics.selection();
    if (state.isAnyCloudBound) {
      showHubSnackBar(context, 'Đăng xuất trước khi dùng dữ liệu mẫu.');
      return;
    }
    await state.enterExploreMode();
  }

  Future<void> _handleBackToWelcome() async {
    if (_confirmingBack) return;
    final cloud = CloudScope.maybeOf(context);
    if (_cloudUser != null && cloud != null) {
      _confirmingBack = true;
      try {
        final ok = await showHubDialog(
          context: context,
          title: 'Thoát và đăng xuất?',
          message: 'Thông tin vừa nhập sẽ không được lưu.',
          confirmLabel: 'Thoát và đăng xuất',
          danger: true,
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
      _step = 0;
    });
  }

  Future<void> _submitProfileStep(FamilyHubState state) async {
    final cleanName = _nameCtrl.text.trim();
    if (cleanName.isEmpty) {
      showHubSnackBar(
        context,
        'Nhập họ và tên.',
        icon: Icons.info_outline_rounded,
        accentColor: AppTheme.primaryAmber,
      );
      return;
    }
    if (_flow == _OnboardingFlow.create) {
      HubHaptics.selection();
      setState(() => _step = 2);
      return;
    }
    await _once(() async {
      final cloud = CloudScope.maybeOf(context);
      final cloudUser = _cloudUser;
      if (cloud == null || cloudUser == null) return;
      HubHaptics.selection();
      final navigator = Navigator.of(context);
      final cleanNick = _nickCtrl.text.trim();
      final selectedGender = _gender;
      final cleanBirth = _birthCtrl.text.trim();
      final cleanPhone = _phoneCtrl.text.trim();
      final selectedProvince = _province;
      await openJoinWithCode(
        context,
        cloud: cloud,
        user: cloudUser,
        displayName: cleanName,
        onJoinedDetails: (outcome) {
          if (outcome.result == JoinResult.joined) {
            state.updateUserProfile(
              state.userProfile.copyWith(
                fullName: cleanName,
                nickname: cleanNick,
                gender: selectedGender,
                clearGender: selectedGender == null,
                birthDate: cleanBirth,
                phone: cleanPhone,
                province: selectedProvince,
              ),
            );
          }
          state.completeOnboardingCloud();
          unawaited(requestNotificationPermissionAfterCloudJoin(cloud, state));
          if (navigator.mounted) {
            final msg = outcome.result == JoinResult.alreadyMember
                ? 'Đã vào lại nhà ${outcome.familyName}'
                : 'Đã vào nhà ${outcome.familyName} (${outcome.memberCount} thành viên)';
            showHubSnackBar(navigator.context, msg);
          }
        },
      );
    });
  }

  Future<void> _finishCreateNew(FamilyHubState state) async {
    final cleanName = _nameCtrl.text.trim();
    if (cleanName.isEmpty) {
      showHubSnackBar(
        context,
        'Nhập họ và tên ở bước 1.',
        icon: Icons.info_outline_rounded,
        accentColor: AppTheme.primaryAmber,
      );
      setState(() => _step = 1);
      return;
    }

    final familyName = _familyNameCtrl.text.trim().isNotEmpty
        ? _familyNameCtrl.text.trim()
        : 'Tổ ấm ${cleanName.split(' ').last}';

    final cloudUser = _cloudUser;
    final cloud = CloudScope.maybeOf(context);
    final navigator = Navigator.of(context);
    state.completeOnboardingCreateNew(
      fullName: cleanName,
      nickname: _nickCtrl.text.trim(),
      gender: _gender,
      birthDate: _birthCtrl.text.trim(),
      phone: _phoneCtrl.text.trim(),
      province: _province,
      familyName: familyName,
      quickRelatives: _relatives
          .where((r) => r.nameCtrl.text.trim().isNotEmpty)
          .map((r) => (
                name: r.nameCtrl.text.trim(),
                relation: r.relation,
                gender: r.gender,
                phone: r.phoneCtrl.text.trim(),
              ))
          .toList(),
    );
    HubHaptics.medium();
    // Màn chào đã đóng; báo lỗi qua Navigator của app.
    if (cloudUser != null && cloud != null) {
      try {
        await cloud.family.createFamily(cloudUser, displayName: cleanName);
        unawaited(requestNotificationPermissionAfterCloudJoin(cloud, state));
      } catch (e) {
        if (navigator.mounted) {
          showHubSnackBar(
            navigator.context,
            'Chưa đưa được sổ lên máy chủ. Vào Cài đặt để thử lại.',
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_step == 2) {
          setState(() => _step = 1);
        } else if (_step == 1 || _step == 3) {
          unawaited(_handleBackToWelcome());
        }
      },
      child: Scaffold(
        backgroundColor: AppTheme.canvasColor(context),
        body: SafeArea(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: switch (_step) {
              0 => _buildWelcomeChooser(context, state),
              1 => _buildStepOne(context, state),
              2 => _buildStepTwo(context, state),
              _ => _buildChooseCloudFlow(context),
            },
          ),
        ),
      ),
    );
  }

  List<Widget> _cloudChoices(CloudServices cloud, FamilyHubState state) => [
        _OnboardingChoiceCard(
          icon: Icons.login_rounded,
          color: AppTheme.primaryEmerald,
          title: 'Đăng nhập',
          subtitle: 'Đã có tài khoản hoặc muốn vào lại sổ gia đình.',
          onTap: () => _startCloudSignIn(cloud, state),
        ),
        const SizedBox(height: HubSpacing.sm),
        _OnboardingChoiceCard(
          icon: Icons.add_home_work_rounded,
          color: AppTheme.primaryEmerald,
          title: 'Tạo gia đình mới',
          subtitle: 'Đăng nhập, đặt tên gia đình và thêm người thân.',
          badge: 'Khuyên dùng',
          onTap: () => _startCloudCreate(cloud, state),
        ),
        const SizedBox(height: HubSpacing.sm),
        _OnboardingChoiceCard(
          icon: Icons.qr_code_scanner_rounded,
          color: AppTheme.primaryEmerald,
          title: 'Vào nhà bằng mã mời',
          subtitle: 'Đăng nhập rồi nhập mã người nhà gửi cho bạn.',
          onTap: () => _startCloudJoin(cloud, state),
        ),
        const SizedBox(height: HubSpacing.sm),
        _OnboardingChoiceCard(
          icon: Icons.elderly_rounded,
          color: AppTheme.primaryEmerald,
          title: 'Máy của ông bà',
          subtitle: 'Chữ to, dễ bấm. Quét hoặc nhập mã con cháu gửi, không cần mật khẩu.',
          onTap: () => _startCloudSenior(cloud, state),
        ),
        const SizedBox(height: HubSpacing.md),
        Center(
          child: TextButton.icon(
            icon: const Icon(Icons.explore_outlined, size: 19),
            label: hubButtonLabel('Dùng thử'),
            onPressed: () => _explore(state),
          ),
        ),
      ];

  Widget _buildWelcomeChooser(BuildContext context, FamilyHubState state) {
    final cloud = CloudScope.maybeOf(context);
    return SingleChildScrollView(
      key: const ValueKey('onboarding_welcome'),
      physics: AppTheme.scrollPhysics,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      child: HubContentFrame(
        maxWidth: HubBreakpoints.maxFormWidth,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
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
                // Brand (white on the green card): Gia Ký · Giữ nếp nhà · Nối dòng họ.
                Semantics(
                  label: 'Gia Ký, giữ nếp nhà, nối dòng họ',
                  child: ExcludeSemantics(
                    child: Row(
                      children: [
                        Image.asset('assets/brand/giaky_mark_white.png',
                            height: 30),
                        const SizedBox(width: HubSpacing.xs),
                        // Wordmark stays a bit lower than the mark.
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
          Text(
            'Bạn muốn bắt đầu theo cách nào?',
            style: TextStyle(
              fontSize: HubFontSize.body,
              fontWeight: FontWeight.w700,
              color: AppTheme.ink(context),
            ),
          ),
          const SizedBox(height: HubSpacing.sm),
          if (cloud != null)
            ..._cloudChoices(cloud, state)
          else ...[
            _OnboardingChoiceCard(
              icon: Icons.add_home_work_rounded,
              color: AppTheme.primaryEmerald,
              title: 'Dùng một mình trên máy này',
              subtitle: 'Lưu dữ liệu ngay trên máy này, không cần tài khoản.',
              badge: 'Khuyên dùng',
              onTap: () {
                HubHaptics.selection();
                setState(() {
                  _cloudUser = null;
                  _registeredWithName = false;
                  _flow = _OnboardingFlow.create;
                  _skipNameField = false;
                  _gender = null;
                  _province = '';
                  _step = 1;
                });
              },
            ),
            const SizedBox(height: HubSpacing.md),
            Center(
              child: TextButton.icon(
                icon: const Icon(Icons.explore_outlined, size: 19),
                label: hubButtonLabel('Dùng thử'),
                onPressed: () => _explore(state),
              ),
            ),
          ],
        ],
        ),
      ),
    );
  }

  Widget _buildChooseCloudFlow(BuildContext context) {
    final user = _cloudUser;
    return Column(
      key: const ValueKey('onboarding_choose_flow'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _stepHeader(
          context,
          title: 'Chọn cách bắt đầu',
          subtitle: 'Tài khoản này chưa tham gia gia đình nào.',
          onBack: _handleBackToWelcome,
        ),
        Expanded(
          child: SingleChildScrollView(
            physics: AppTheme.scrollPhysics,
            padding: const EdgeInsets.fromLTRB(20, HubSpacing.sm, 20, 28),
            child: HubContentFrame(
              maxWidth: HubBreakpoints.maxFormWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                _OnboardingChoiceCard(
                  icon: Icons.add_home_work_rounded,
                  color: AppTheme.primaryEmerald,
                  title: 'Tạo gia đình mới',
                  subtitle: 'Đặt tên gia đình và thêm người thân.',
                  onTap: () {
                    if (user == null) return;
                    HubHaptics.selection();
                    setState(() {
                      _enterProfileStep(
                        SignInOutcome(
                          user,
                          registeredWithName: _registeredWithName,
                        ),
                        _OnboardingFlow.create,
                      );
                    });
                  },
                ),
                const SizedBox(height: HubSpacing.sm),
                _OnboardingChoiceCard(
                  icon: Icons.qr_code_scanner_rounded,
                  color: AppTheme.primaryEmerald,
                  title: 'Vào nhà bằng mã',
                  subtitle: 'Nhập mã 6 ký tự người nhà gửi cho bạn.',
                  onTap: () {
                    if (user == null) return;
                    HubHaptics.selection();
                    setState(() {
                      _enterProfileStep(
                        SignInOutcome(
                          user,
                          registeredWithName: _registeredWithName,
                        ),
                        _OnboardingFlow.join,
                      );
                    });
                  },
                ),
              ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStepOne(BuildContext context, FamilyHubState state) {
    return Column(
      key: const ValueKey('onboarding_step1'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _stepHeader(
          context,
          stepLabel: _flow == _OnboardingFlow.create ? 'Bước 1 / 2' : null,
          title: 'Hồ sơ của bạn',
          onBack: _handleBackToWelcome,
        ),
        Expanded(
          child: SingleChildScrollView(
            physics: AppTheme.scrollPhysics,
            padding:
                const EdgeInsets.fromLTRB(20, HubSpacing.xs, 20, HubSpacing.lg),
            child: HubContentFrame(
              maxWidth: HubBreakpoints.maxFormWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                HubFormSection(
                  title: 'Thông tin cơ bản',
                  children: [
                    if (_skipNameField)
                      Row(
                        children: [
                          const Icon(
                            Icons.person_rounded,
                            size: 20,
                            color: AppTheme.primaryEmerald,
                          ),
                          const SizedBox(width: HubSpacing.xs),
                          Expanded(
                            child: Text(
                              _nameCtrl.text.trim(),
                              style: TextStyle(
                                fontSize: HubFontSize.body,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.ink(context),
                              ),
                            ),
                          ),
                        ],
                      )
                    else
                      TextField(
                        controller: _nameCtrl,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Họ và tên',
                          prefixIcon: Icon(Icons.person_rounded),
                        ),
                      ),
                    const SizedBox(height: HubSpacing.sm),
                    TextField(
                      controller: _nickCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Tên gọi ở nhà (tuỳ chọn)',
                        prefixIcon: Icon(Icons.tag_faces_rounded),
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
                  ],
                ),
                const SizedBox(height: HubSpacing.sm),
                HubFormSection(
                  title: 'Liên hệ & Quê quán (tuỳ chọn)',
                  children: [
                    HubDatePickerField(
                      label: 'Ngày sinh',
                      value: _birthCtrl.text,
                      firstDate: DateTime(1920),
                      lastDate: hubNow(),
                      allowClear: true,
                      showQuickChips: false,
                      onChanged: (v) => setState(() => _birthCtrl.text = v),
                    ),
                    const SizedBox(height: HubSpacing.sm),
                    TextField(
                      controller: _phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Số điện thoại',
                        prefixIcon: Icon(Icons.phone_outlined),
                      ),
                    ),
                    const SizedBox(height: HubSpacing.sm),
                    HubProvincePicker(
                      label: 'Tỉnh, thành phố',
                      value: _province,
                      onChanged: (v) => setState(() => _province = v),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 52),
                  ),
                  icon: const Icon(Icons.arrow_forward_rounded),
                  label: hubButtonLabel('Tiếp tục'),
                  onPressed: () => _submitProfileStep(state),
                ),
              ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStepTwo(BuildContext context, FamilyHubState state) {
    return Column(
      key: const ValueKey('onboarding_step2'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _stepHeader(
          context,
          stepLabel: 'Bước 2 / 2',
          title: 'Tổ ấm & người thân',
          subtitle: 'Thêm sau cũng được.',
          onBack: () => setState(() => _step = 1),
        ),
        Expanded(
          child: SingleChildScrollView(
            physics: AppTheme.scrollPhysics,
            padding: const EdgeInsets.fromLTRB(20, HubSpacing.xs, 20, 28),
            child: HubContentFrame(
              maxWidth: HubBreakpoints.maxFormWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                HubFormSection(
                  title: 'Tên gia đình',
                  children: [
                    TextField(
                      controller: _familyNameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Tên gia đình / tổ ấm',
                        prefixIcon: Icon(Icons.home_rounded),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: HubSpacing.sm),
                HubFormSection(
                  title: 'Thêm nhanh người thân (${_relatives.length})',
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (_gender == null || _gender == PersonGender.male)
                          ActionChip(
                            avatar:
                                const Icon(Icons.favorite_rounded, size: 16),
                            label: const Text('+ Thêm Vợ'),
                            onPressed: () => _addRelativeRow(
                              relation: 'Vợ',
                              gender: PersonGender.female,
                            ),
                          ),
                        if (_gender == null || _gender == PersonGender.female)
                          ActionChip(
                            avatar:
                                const Icon(Icons.favorite_rounded, size: 16),
                            label: const Text('+ Thêm Chồng'),
                            onPressed: () => _addRelativeRow(
                              relation: 'Chồng',
                              gender: PersonGender.male,
                            ),
                          ),
                        ActionChip(
                          avatar:
                              const Icon(Icons.child_care_rounded, size: 16),
                          label: const Text('+ Thêm con'),
                          onPressed: () => _addRelativeRow(
                            relation: 'Con',
                            gender: PersonGender.male,
                          ),
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.elderly_rounded, size: 16),
                          label: const Text('+ Thêm bố'),
                          onPressed: () => _addRelativeRow(
                            relation: 'Bố',
                            gender: PersonGender.male,
                          ),
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.elderly_woman_rounded,
                              size: 16),
                          label: const Text('+ Thêm mẹ'),
                          onPressed: () => _addRelativeRow(
                            relation: 'Mẹ',
                            gender: PersonGender.female,
                          ),
                        ),
                      ],
                    ),
                    if (_relatives.isNotEmpty) ...[
                      const SizedBox(height: HubSpacing.sm),
                      for (var i = 0; i < _relatives.length; i++) ...[
                        _buildRelativeRow(context, i),
                        if (i < _relatives.length - 1)
                          const SizedBox(height: HubSpacing.sm),
                      ],
                    ],
                  ],
                ),
                const SizedBox(height: HubSpacing.lg),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 54),
                  ),
                  icon: const Icon(Icons.check_circle_rounded),
                  label: hubButtonLabel('Hoàn tất'),
                  onPressed: () => _finishCreateNew(state),
                ),
              ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRelativeRow(BuildContext context, int index) {
    final draft = _relatives[index];
    return Container(
      padding: const EdgeInsets.all(HubSpacing.sm),
      decoration: BoxDecoration(
        color: AppTheme.subtleBg(context),
        borderRadius: HubRadius.smAll,
        border: Border.all(color: AppTheme.border(context)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: HubSpacing.sm, vertical: HubSpacing.xxs),
                decoration: BoxDecoration(
                  color: AppTheme.tintSurface(context, AppTheme.primaryEmerald),
                  borderRadius: HubRadius.pillAll,
                ),
                child: Text(
                  draft.relation,
                  style: const TextStyle(
                    fontSize: HubFontSize.caption,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primaryEmerald,
                  ),
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Bỏ người này',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () {
                  setState(() {
                    final removed = _relatives.removeAt(index);
                    removed.dispose();
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: HubSpacing.xs),
          TextField(
            controller: draft.nameCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: 'Họ và tên ${draft.relation}',
              isDense: true,
            ),
          ),
          const SizedBox(height: HubSpacing.xs),
          TextField(
            controller: draft.phoneCtrl,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Số điện thoại (tuỳ chọn)',
              isDense: true,
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepHeader(
    BuildContext context, {
    String? stepLabel,
    required String title,
    String? subtitle,
    required VoidCallback onBack,
  }) {
    return HubContentFrame(
      maxWidth: HubBreakpoints.maxFormWidth,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
            HubSpacing.sm, HubSpacing.xs, 20, HubSpacing.xs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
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
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: HubFontSize.display,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.ink(context),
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

class _QuickRelativeDraft {
  final String relation;
  final PersonGender gender;
  final TextEditingController nameCtrl = TextEditingController();
  final TextEditingController phoneCtrl = TextEditingController();

  _QuickRelativeDraft({required this.relation, required this.gender});

  void dispose() {
    nameCtrl.dispose();
    phoneCtrl.dispose();
  }
}

class _OnboardingChoiceCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final String? badge;
  final VoidCallback onTap;

  const _OnboardingChoiceCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    this.badge,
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
                    // Badge sits above the title so the title keeps one line.
                    if (badge != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: HubSpacing.xs, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppTheme.tintSurface(context, color),
                          borderRadius: HubRadius.pillAll,
                        ),
                        child: Text(
                          badge!,
                          style: TextStyle(
                            fontSize: HubFontSize.caption,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.accentText(context, color),
                          ),
                        ),
                      ),
                      const SizedBox(height: HubSpacing.xxs),
                    ],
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
