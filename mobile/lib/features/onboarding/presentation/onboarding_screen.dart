import 'package:flutter/material.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import '../../../core/widgets/hub_select.dart';
import 'account_identity_sheets.dart';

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
  final _provinceCtrl = TextEditingController(text: 'Hà Nội');
  final _familyNameCtrl = TextEditingController();
  final _clanNameCtrl = TextEditingController();

  PersonGender _gender = PersonGender.male;
  final List<_QuickRelativeDraft> _relatives = [];

  @override
  void dispose() {
    _nameCtrl.dispose();
    _nickCtrl.dispose();
    _birthCtrl.dispose();
    _phoneCtrl.dispose();
    _provinceCtrl.dispose();
    _familyNameCtrl.dispose();
    _clanNameCtrl.dispose();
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

  void _finishCreateNew(FamilyHubState state) {
    final cleanName = _nameCtrl.text.trim();
    if (cleanName.isEmpty) {
      showHubSnackBar(
        context,
        'Vui lòng nhập họ và tên của bạn ở Bước 1.',
        icon: Icons.info_outline_rounded,
        accentColor: AppTheme.primaryAmber,
      );
      setState(() => _step = 1);
      return;
    }

    final familyName = _familyNameCtrl.text.trim().isNotEmpty
        ? _familyNameCtrl.text.trim()
        : 'Tổ ấm ${cleanName.split(' ').last}';

    state.completeOnboardingCreateNew(
      fullName: cleanName,
      nickname: _nickCtrl.text.trim(),
      gender: _gender,
      birthDate: _birthCtrl.text.trim(),
      phone: _phoneCtrl.text.trim(),
      province: _provinceCtrl.text.trim().isEmpty
          ? 'Hà Nội'
          : _provinceCtrl.text.trim(),
      familyName: familyName,
      clanName: _clanNameCtrl.text.trim(),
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

  Widget _buildWelcomeChooser(BuildContext context, FamilyHubState state) {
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
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: HubSpacing.sm, vertical: HubSpacing.xxs),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: HubRadius.pillAll,
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.family_restroom_rounded,
                          color: Colors.white, size: 15),
                      SizedBox(width: HubSpacing.xs),
                      Text(
                        'Family Hub • Nếp Nhà Việt',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: HubFontSize.caption,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: HubSpacing.sm),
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
          _OnboardingChoiceCard(
            icon: Icons.add_home_work_rounded,
            color: AppTheme.primaryEmerald,
            title: 'Tạo mới Gia đình của tôi',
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
            title: 'Tôi có Mã mời / Quét QR',
            subtitle:
                'Gia nhập Gia đình hoặc Dòng họ đã có và tự động liên kết hồ sơ của bạn.',
            onTap: () async {
              HubHaptics.selection();
              await showRedeemInviteSheet(context, state);
            },
          ),
          const SizedBox(height: HubSpacing.sm),
          _OnboardingChoiceCard(
            icon: Icons.elderly_rounded,
            color: AppTheme.primaryAmber,
            title: 'Thiết lập máy cho Ông/Bà',
            subtitle:
                'Ghép nối nhanh bằng mã QR không cần mật khẩu, vào thẳng Chế Độ Chữ Lớn.',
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
          subtitle: 'Dùng để nhận diện bạn trên Tổ ấm và Cây Gia Phả.',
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
                        hintText: 'VD: Nguyễn Văn Minh',
                        prefixIcon: Icon(Icons.person_rounded),
                      ),
                    ),
                    const SizedBox(height: HubSpacing.sm),
                    TextField(
                      controller: _nickCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Tên gọi ở nhà (tùy chọn)',
                        hintText: 'VD: Bố Bắp, Anh Minh...',
                        prefixIcon: Icon(Icons.tag_faces_rounded),
                      ),
                    ),
                    const SizedBox(height: HubSpacing.sm),
                    HubChoiceChips<PersonGender>(
                      label: 'Giới tính (để tự động tính xưng hô)',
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
                  title: 'Liên hệ & Quê quán (tùy chọn)',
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
                        hintText: 'VD: 0912345678',
                        prefixIcon: Icon(Icons.phone_outlined),
                      ),
                    ),
                    const SizedBox(height: HubSpacing.sm),
                    TextField(
                      controller: _provinceCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Tỉnh / Thành phố đang sinh sống',
                        prefixIcon: Icon(Icons.location_on_outlined),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.primaryEmeraldDark,
                    minimumSize: const Size(double.infinity, 52),
                  ),
                  icon: const Icon(Icons.arrow_forward_rounded),
                  label: const Text('Tiếp tục • Tạo Tổ Ấm'),
                  onPressed: () {
                    if (_nameCtrl.text.trim().isEmpty) {
                      showHubSnackBar(
                        context,
                        'Vui lòng nhập họ và tên của bạn.',
                        icon: Icons.info_outline_rounded,
                        accentColor: AppTheme.primaryAmber,
                      );
                      return;
                    }
                    if (_familyNameCtrl.text.trim().isEmpty) {
                      final lastName = _nameCtrl.text.trim().split(' ').last;
                      _familyNameCtrl.text = 'Tổ ấm $lastName';
                    }
                    if (_clanNameCtrl.text.trim().isEmpty) {
                      final surname = _nameCtrl.text.trim().split(' ').first;
                      _clanNameCtrl.text = 'Dòng họ $surname';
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
          subtitle: 'Bạn có thể thêm nhanh vài người thân hoặc bổ sung sau bất cứ lúc nào.',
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
                  title: 'Tên không gian của bạn',
                  children: [
                    TextField(
                      controller: _familyNameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Tên gia đình / tổ ấm',
                        hintText: 'VD: Tổ ấm Minh – Lan',
                        prefixIcon: Icon(Icons.home_rounded),
                      ),
                    ),
                    const SizedBox(height: HubSpacing.sm),
                    TextField(
                      controller: _clanNameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Tên Dòng Họ (tùy chọn)',
                        hintText: 'VD: Dòng họ Nguyễn Văn',
                        prefixIcon: Icon(Icons.account_tree_rounded),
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
                    backgroundColor: AppTheme.primaryEmeraldDark,
                    minimumSize: const Size(double.infinity, 54),
                  ),
                  icon: const Icon(Icons.check_circle_rounded),
                  label: const Text(
                    'Hoàn tất & Vào Tổ Ấm',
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
              labelText: 'Số điện thoại (tùy chọn)',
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
    required String subtitle,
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
                const SizedBox(height: HubSpacing.xxs),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    color: AppTheme.muted(context),
                  ),
                ),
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SoftIconBadge(icon: icon, color: color, size: 48),
          const SizedBox(width: HubSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: HubFontSize.body,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.ink(context),
                        ),
                      ),
                    ),
                    if (badge != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: HubSpacing.xs, vertical: HubSpacing.xxs),
                        decoration: BoxDecoration(
                          color: AppTheme.tintSurface(context, color),
                          borderRadius: HubRadius.pillAll,
                        ),
                        child: Text(
                          badge!,
                          style: TextStyle(
                            fontSize: HubFontSize.caption,
                            fontWeight: FontWeight.w700,
                            color: color,
                          ),
                        ),
                      ),
                  ],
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
