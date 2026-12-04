import 'package:flutter/material.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/cloud/cloud_scope.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import '../../../core/widgets/hub_select.dart';
import 'account_identity_sheets.dart';
import 'sign_in_screen.dart';

/// First-run Onboarding Wizard with 4 clear paths:
/// 1) Create new real Family/Clan workspace (zero sample data)
/// 2) Redeem Invite Code / QR
/// 3) Senior Companion QR Pairing (passwordless setup straight into Senior Mode)
/// 4) Explore Mode with sample data
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  // 0 = Welcome chooser, 1 = Step 1 Personal profile, 2 = Step 2 Family & quick relatives
  int _step = 0;

  final _nameCtrl = TextEditingController();
  final _nickCtrl = TextEditingController();
  final _birthCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _provinceCtrl = TextEditingController();
  final _familyNameCtrl = TextEditingController();

  PersonGender _gender = PersonGender.male;
  final List<_QuickRelativeDraft> _relatives = [];

  /// Tài khoản đã đăng nhập cho "Tạo sổ gia đình mới": xong bước 2 thì tạo
  /// nhà trên server bằng tài khoản này.
  AuthUser? _cloudUser;

  /// Dữ liệu trước khi xoá dữ liệu mẫu để đăng nhập; "Dùng thử" thì lấy
  /// lại y nguyên.
  String? _beforeClean;

  /// Đang đăng nhập hay vào nhà: bấm thêm lần nữa không mở thêm màn.
  bool _cloudBusy = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _nickCtrl.dispose();
    _birthCtrl.dispose();
    _phoneCtrl.dispose();
    _provinceCtrl.dispose();
    _familyNameCtrl.dispose();
    for (final r in _relatives) {
      r.dispose();
    }
    super.dispose();
  }

  void _addRelativeRow({String relation = 'Vợ', PersonGender gender = PersonGender.female}) {
    HubHaptics.selection();
    setState(() {
      _relatives.add(_QuickRelativeDraft(relation: relation, gender: gender));
    });
  }

  /// Đăng nhập, bỏ dữ liệu mẫu, rồi thử vào lại nhà của tài khoản.
  /// Trả tài khoản khi cần đi tiếp (chưa có nhà); null khi đã vào lại nhà,
  /// khi người dùng quay lại, hoặc khi có lỗi (đã báo).
  Future<AuthUser?> _signInAndResume(
      CloudServices cloud, FamilyHubState state) async {
    HubHaptics.selection();
    final user = await signInForCloud(context, cloud.auth);
    if (user == null || !mounted) return null;
    final snapshot = startCleanBookIfSample(state, cloud, user);
    if (snapshot != null) _beforeClean ??= snapshot;
    try {
      if (await cloud.family.resumeFamily(user)) {
        state.completeOnboardingCloud();
        return null;
      }
    } catch (e) {
      if (mounted) showHubSnackBar(context, cloudErrorMessage(e));
      return null;
    }
    return mounted ? user : null;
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

  Future<void> _startCloudCreate(CloudServices cloud, FamilyHubState state) =>
      _once(() async {
        final user = await _signInAndResume(cloud, state);
        if (user == null || !mounted) return;
        if (_nameCtrl.text.trim().isEmpty) {
          _nameCtrl.text = displayNameOf(user);
        }
        setState(() {
          _cloudUser = user;
          _step = 1;
        });
      });

  Future<void> _startCloudJoin(CloudServices cloud, FamilyHubState state) =>
      _once(() async {
        final user = await _signInAndResume(cloud, state);
        if (user == null || !mounted) return;
        await openJoinWithCode(
          context,
          cloud: cloud,
          user: user,
          onJoined: state.completeOnboardingCloud,
        );
      });

  Future<void> _explore(FamilyHubState state) async {
    HubHaptics.selection();
    if (state.isCloudBound) {
      showHubSnackBar(context, 'Đăng xuất trước khi dùng dữ liệu mẫu.');
      return;
    }
    final before = _beforeClean;
    if (before != null) {
      state.importBackupJson(before);
      _beforeClean = null;
    }
    state.completeOnboardingExploreMode();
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
    // Có tài khoản: sổ mới vẫn giữ Két và các mục Cá nhân của người dùng.
    final before = cloudUser != null ? state.toJson() : null;
    state.completeOnboardingCreateNew(
      fullName: cleanName,
      nickname: _nickCtrl.text.trim(),
      gender: _gender,
      birthDate: _birthCtrl.text.trim(),
      phone: _phoneCtrl.text.trim(),
      province: _provinceCtrl.text.trim(),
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
    if (before != null) state.keepPrivateDataFrom(before);
    HubHaptics.medium();
    // Màn chào đã đóng; báo lỗi qua Navigator của app.
    if (cloudUser != null && cloud != null) {
      try {
        await cloud.family.createFamily(cloudUser);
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
    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      body: SafeArea(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: switch (_step) {
            0 => _buildWelcomeChooser(context, state),
            1 => _buildStepOne(context),
            _ => _buildStepTwo(context, state),
          },
        ),
      ),
    );
  }

  List<Widget> _cloudChoices(CloudServices cloud, FamilyHubState state) => [
        _OnboardingChoiceCard(
          icon: Icons.add_home_work_rounded,
          color: AppTheme.primaryEmerald,
          title: 'Tạo sổ gia đình mới',
          subtitle: 'Đăng nhập, đặt tên gia đình và thêm người thân.',
          badge: 'Khuyên dùng',
          onTap: () => _startCloudCreate(cloud, state),
        ),
        const SizedBox(height: HubSpacing.sm),
        _OnboardingChoiceCard(
          icon: Icons.qr_code_scanner_rounded,
          color: AppTheme.accentIndigo,
          title: 'Vào nhà bằng mã mời',
          subtitle: 'Đăng nhập rồi nhập mã người nhà gửi cho bạn.',
          onTap: () => _startCloudJoin(cloud, state),
        ),
        const SizedBox(height: HubSpacing.sm),
        _OnboardingChoiceCard(
          icon: Icons.elderly_rounded,
          color: AppTheme.primaryAmber,
          title: 'Máy của ông bà',
          subtitle: 'Nhập mã là dùng được, chữ lớn dễ nhìn.',
          onTap: () async {
            HubHaptics.selection();
            await showRedeemInviteSheet(
              context,
              state,
              seniorModeOnly: true,
            );
          },
        ),
        const SizedBox(height: HubSpacing.md),
        Center(
          child: TextButton.icon(
            icon: const Icon(Icons.explore_outlined, size: 19),
            label: hubButtonLabel('Dùng thử, không cần tài khoản'),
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
            title: 'Tạo gia đình mới',
            subtitle:
                'Đặt tên gia đình và thêm người thân.',
            badge: 'Khuyên dùng',
            onTap: () {
              HubHaptics.selection();
              setState(() => _step = 1);
            },
          ),
          const SizedBox(height: HubSpacing.sm),
          _OnboardingChoiceCard(
            icon: Icons.qr_code_scanner_rounded,
            color: AppTheme.accentIndigo,
            title: 'Tôi có mã mời',
            subtitle:
                'Vào gia đình hoặc dòng họ người thân đã tạo.',
            onTap: () async {
              HubHaptics.selection();
              await showRedeemInviteSheet(context, state);
            },
          ),
          const SizedBox(height: HubSpacing.sm),
          _OnboardingChoiceCard(
            icon: Icons.elderly_rounded,
            color: AppTheme.primaryAmber,
            title: 'Máy của ông bà',
            subtitle:
                'Nhập mã là dùng được, chữ lớn dễ nhìn.',
            onTap: () async {
              HubHaptics.selection();
              await showRedeemInviteSheet(
                context,
                state,
                seniorModeOnly: true,
              );
            },
          ),
          const SizedBox(height: HubSpacing.md),
          Center(
            child: TextButton.icon(
              icon: const Icon(Icons.explore_outlined, size: 19),
              label: const Text(
                'Xem thử trước với dữ liệu mẫu',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              onPressed: () {
                HubHaptics.selection();
                state.completeOnboardingExploreMode();
              },
            ),
          ),
          ],
        ],
      ),
    );
  }

  Widget _buildStepOne(BuildContext context) {
    return Column(
      key: const ValueKey('onboarding_step1'),
      children: [
        _stepHeader(
          context,
          stepIndex: 1,
          title: 'Hồ sơ của bạn',
          onBack: () => setState(() => _step = 0),
        ),
        Expanded(
          child: SingleChildScrollView(
            physics: AppTheme.scrollPhysics,
            padding: const EdgeInsets.fromLTRB(20, HubSpacing.xs, 20, HubSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                HubFormSection(
                  title: 'Thông tin cơ bản',
                  children: [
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
                      lastDate: DateTime.now(),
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
                    TextField(
                      controller: _provinceCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Tỉnh, thành phố',
                        prefixIcon: Icon(Icons.location_on_outlined),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 52),
                  ),
                  icon: const Icon(Icons.arrow_forward_rounded),
                  label: const Text('Tiếp tục'),
                  onPressed: () {
                    if (_nameCtrl.text.trim().isEmpty) {
                      showHubSnackBar(
                        context,
                        'Nhập họ và tên.',
                        icon: Icons.info_outline_rounded,
                        accentColor: AppTheme.primaryAmber,
                      );
                      return;
                    }
                    HubHaptics.selection();
                    setState(() => _step = 2);
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStepTwo(BuildContext context, FamilyHubState state) {
    return Column(
      key: const ValueKey('onboarding_step2'),
      children: [
        _stepHeader(
          context,
          stepIndex: 2,
          title: 'Tổ ấm & người thân',
          subtitle: 'Thêm sau cũng được.',
          onBack: () => setState(() => _step = 1),
        ),
        Expanded(
          child: SingleChildScrollView(
            physics: AppTheme.scrollPhysics,
            padding: const EdgeInsets.fromLTRB(20, HubSpacing.xs, 20, 28),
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
                        ActionChip(
                          avatar: const Icon(Icons.favorite_rounded, size: 16),
                          label: Text(_gender == PersonGender.male
                              ? '+ Thêm Vợ'
                              : '+ Thêm Chồng'),
                          onPressed: () => _addRelativeRow(
                            relation:
                                _gender == PersonGender.male ? 'Vợ' : 'Chồng',
                            gender: _gender == PersonGender.male
                                ? PersonGender.female
                                : PersonGender.male,
                          ),
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.child_care_rounded, size: 16),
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
                  label: const Text(
                    'Hoàn tất',
                    style: TextStyle(fontSize: HubFontSize.body, fontWeight: FontWeight.w700),
                  ),
                  onPressed: () => _finishCreateNew(state),
                ),
              ],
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
                padding:
                    const EdgeInsets.symmetric(horizontal: HubSpacing.sm, vertical: HubSpacing.xxs),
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
              IconButton(tooltip: 'Bỏ người này', 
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
    required int stepIndex,
    required String title,
    String? subtitle,
    required VoidCallback onBack,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(HubSpacing.sm, HubSpacing.xs, 20, HubSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(tooltip: 'Quay lại', 
                onPressed: onBack,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              const SizedBox(width: HubSpacing.xxs),
              Expanded(
                child: Text(
                  'Bước $stepIndex / 2',
                  style: TextStyle(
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
                Text(
                  title,
                  style: TextStyle(
                    fontSize: HubFontSize.body,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink(context),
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
    );
  }
}
