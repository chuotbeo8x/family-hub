import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/media/media_compress_service.dart';
import '../../../core/media/media_pick_helper.dart';
import '../../../core/platform/platform_capabilities.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_detail_sheet.dart';
import '../../../core/widgets/hub_remote_image.dart';
import '../../../core/utils/lunar_calendar.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import '../../../core/widgets/hub_lunar_date_picker.dart';
import '../../members/presentation/member_profile_screen.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/member_picker.dart';
import '../../../core/widgets/usage_limit_sheet.dart';
import '../data/genealogy_state.dart';
import '../widgets/ego_network_graph_widget.dart';
import 'branch_merge_screen.dart';
import 'kinship_lookup_screen.dart';
import 'person_account_link.dart';
import 'tomb_journey_screen.dart';
import 'genealogy_table_screens.dart';
import '../widgets/spouse_palette.dart';
import '../widgets/patrilineal_tree_widget.dart';
import '../../../core/utils/hub_clock.dart';

enum GenealogyViewMode {
  patrilineal, // Cây Phụ Hệ Dòng Họ
  egoCentric, // Mạng Lưới Họ Hàng 360°
}

class GenealogyDualView extends StatefulWidget {
  final GenealogyState? state;
  final bool largeText;

  const GenealogyDualView({
    super.key,
    this.state,
    this.largeText = false,
  });

  @override
  State<GenealogyDualView> createState() => _GenealogyDualViewState();
}

class _GenealogyDualViewState extends State<GenealogyDualView> {
  GenealogyViewMode _mode = GenealogyViewMode.patrilineal;
  String _searchQuery = '';
  String _selectedBranch = 'Tất cả';

  /// 'all' | 'alive' | 'dead' | 'gio' (giỗ this lunar month).
  String _lifeFilter = 'all';

  /// Folded branches; null until first shown (then the default).
  Set<String>? _collapsed;
  late final GenealogyState _fallbackState = GenealogyState();
  // Pan/zoom of the graph; the 360° view opens centred on the middle person.
  final TransformationController _viewer = TransformationController();
  Object? _centeredFor;
  String? _selectedMemberId;
  Size? _lastCanvasSize;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    _viewer.dispose();
    super.dispose();
  }

  final GlobalKey _graphKey = GlobalKey();

  /// Opens each view centred horizontally (360°: also vertically) in the
  /// visible area, once per view/size, so the root or middle person is not
  /// cut off at the right edge.
  void _centerGraph(Size viewport) {
    final key = (_mode, viewport, widget.largeText);
    if (_centeredFor == key) return;
    _centeredFor = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final box = _graphKey.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return;
      final size = box.size;
      final dx = (viewport.width - size.width) / 2;
      final dy = _mode == GenealogyViewMode.egoCentric
          ? (viewport.height - size.height) / 2
          : 0.0;
      _viewer.value = Matrix4.translationValues(dx, dy, 0);
    });
  }

  void _zoomBy(double factor) {
    final currentScale = _viewer.value.getMaxScaleOnAxis();
    if (currentScale <= 0) return;
    final nextScale = (currentScale * factor).clamp(0.45, 2.8);
    final actualFactor = nextScale / currentScale;
    final focal = Offset(
      (_lastCanvasSize?.width ?? 400) / 2,
      (_lastCanvasSize?.height ?? 300) / 2,
    );
    _viewer.value = Matrix4.translationValues(focal.dx, focal.dy, 0) *
        Matrix4.diagonal3Values(actualFactor, actualFactor, 1) *
        Matrix4.translationValues(-focal.dx, -focal.dy, 0) *
        _viewer.value;
  }

  void _resetCenter() {
    setState(() => _centeredFor = null);
    if (_lastCanvasSize != null) {
      _centerGraph(_lastCanvasSize!);
    }
  }

  void _openMemberDetails(
    GenealogyState state,
    ClanMember member, {
    required bool isWide,
  }) {
    if (isWide) {
      setState(() => _selectedMemberId = member.id);
      return;
    }
    _showMemberDetailsModal(state, member);
  }

  GenealogyState _resolveState(BuildContext context) {
    if (widget.state != null) return widget.state!;
    return FamilyHubScope.maybeOf(context)?.genealogy ?? _fallbackState;
  }

  /// Marriages of one person (DEC-006): each with its status, add another,
  /// or unlink.
  Future<void> _showMarriagesSheet(
      GenealogyState state, ClanMember member) async {
    final marriages = state.marriagesOf(member.id);
    final picked = await showHubActionSheet<String>(
      context: context,
      title: 'Hôn nhân của ${member.name}',
      actions: [
        for (final m in marriages)
          HubSheetAction(
            'edit:${m.person.id}',
            '${m.person.name} · ${marriageStatusLabels[m.status]}',
            m.status.isEmpty
                ? Icons.favorite_rounded
                : (m.status == 'divorced'
                    ? Icons.link_off_rounded
                    : Icons.favorite_border_rounded),
          ),
        const HubSheetAction('add', 'Thêm vợ/chồng', Icons.add_rounded),
      ],
    );
    if (picked == null || !mounted) return;
    String? otherId;
    if (picked == 'add') {
      final candidates = state.members
          .where((m) =>
              m.id != member.id && !marriages.any((x) => x.person.id == m.id))
          .toList();
      otherId = await showHubActionSheet<String>(
        context: context,
        title: 'Chọn vợ/chồng',
        actions: [
          for (final c in candidates)
            HubSheetAction(c.id, c.name, Icons.person_outline_rounded),
        ],
      );
    } else {
      otherId = picked.substring(5);
    }
    if (otherId == null || !mounted) return;
    final status = await showHubActionSheet<String>(
      context: context,
      title: 'Tình trạng',
      actions: [
        for (final e in marriageStatusLabels.entries)
          HubSheetAction(e.key.isEmpty ? 'married' : e.key, e.value,
              Icons.circle_outlined),
        if (picked != 'add')
          const HubSheetAction('remove', 'Bỏ liên kết', Icons.delete_outline_rounded,
              danger: true),
      ],
    );
    if (status == null) return;
    if (status == 'remove') {
      state.removeMarriage(member.id, otherId);
    } else {
      state.setMarriage(member.id, otherId, status == 'married' ? '' : status);
    }
  }

  /// Tools on the tree: kinship lookup, tomb journey, branch merge.
  Future<void> _showTreeMenu(GenealogyState state) async {
    final canEdit = FamilyHubScope.maybeOf(context)?.canEditWholeTree ?? true;
    final act = await showHubActionSheet<String>(
      context: context,
      title: 'Gia phả',
      actions: [
        const HubSheetAction('stats', 'Thống kê dòng họ', Icons.insights_rounded),
        const HubSheetAction('fold', 'Mở hết các nhánh', Icons.unfold_more_rounded),
        const HubSheetAction('kin', 'Tra cứu xưng hô', Icons.record_voice_over_outlined),
        const HubSheetAction('tomb', 'Hành trình tảo mộ', Icons.local_florist_outlined),
        const HubSheetAction('excel', 'Xuất ra Excel', Icons.table_view_outlined),
        const HubSheetAction('history', 'Lịch sử sửa', Icons.history_rounded),
        if (canEdit) ...[
          const HubSheetAction('import', 'Nhập từ Excel', Icons.upload_file_rounded),
          const HubSheetAction('send', 'Gửi nhánh để ghép', Icons.ios_share_rounded),
          const HubSheetAction('merge', 'Ghép nhánh vào cây', Icons.call_merge_rounded),
        ],
      ],
    );
    if (act == null || !mounted) return;
    switch (act) {
      case 'stats':
        _showStats(state);
      case 'excel':
        await exportGenealogyToExcel(context, state);
      case 'history':
        showTreeHistory(context, state);
      case 'import':
        openGenealogyImport(context, state);
      case 'fold':
        setState(() => _collapsed = {});
      case 'kin':
        await openKinshipLookup(context);
      case 'tomb':
        await openTombJourney(context);
      case 'send':
        await shareBranchForMerge(context);
      case 'merge':
        await openBranchMerge(context);
    }
  }

  void _showStats(GenealogyState state) {
    final st = state.stats();
    final branches = st.byBranch.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    showHubDetailSheet(
      context,
      icon: Icons.insights_rounded,
      accent: AppTheme.primaryAmber,
      title: 'Thống kê dòng họ',
      subtitle: '${st.generations} đời · ${st.total} người',
      lines: [
        HubDetailLine(Icons.people_alt_outlined, 'Còn sống', '${st.alive} người'),
        HubDetailLine(Icons.local_fire_department_outlined, 'Đã khuất', '${st.dead} người'),
        HubDetailLine(Icons.man_rounded, 'Số đinh', '${st.dinh} (nam giới còn sống bên nội)'),
        for (final b in branches)
          HubDetailLine(Icons.account_tree_outlined, b.key, '${b.value} người · ${state.dinhCount(branch: b.key)} đinh'),
      ],
    );
  }

  bool _passesLifeFilter(ClanMember m) {
    switch (_lifeFilter) {
      case 'alive':
        return m.isAlive;
      case 'dead':
        return !m.isAlive;
      case 'gio':
        final l = VietnameseLunarCalendar.solarToLunar(SolarDate.fromDateTime(hubNow()));
        return !m.isAlive && m.deathLunarMonth == l.month;
      default:
        return true;
    }
  }

  /// Own details only: phone, who sees it, life story (DEC-006).
  void _showSelfEditForm(GenealogyState state, ClanMember member) {
    final phoneCtrl = TextEditingController(text: member.phone);
    final bioCtrl = TextEditingController(text: member.biography);
    bool share = member.shareContactWithClan;
    openFullScreenForm(
      context: context,
      title: 'Sửa thông tin',
      saveLabel: 'Lưu',
      onSave: (pageCtx, setFormState) {
        state.updateMember(member.copyWith(
          phone: phoneCtrl.text.trim(),
          biography: bioCtrl.text.trim(),
          shareContactWithClan: share,
        ));
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: member.name,
          children: [
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Số điện thoại'),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Cho cả họ thấy số điện thoại'),
              subtitle: const Text('Tắt thì chỉ người thân gần thấy'),
              value: share,
              onChanged: (v) => setFormState(() => share = v),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: bioCtrl,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'Tiểu sử',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Ask the admins to fix the tree (parent, generation, remove).
  void _showChangeRequestForm(FamilyHubState appState, ClanMember member) {
    String kind = 'structure';
    final noteCtrl = TextEditingController();
    openFullScreenForm(
      context: context,
      title: 'Đề nghị sửa gia phả',
      saveLabel: 'Gửi đề nghị',
      onSave: (pageCtx, setFormState) {
        if (kind != 'remove' && noteCtrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, 'Ghi rõ cần sửa gì.');
          return false;
        }
        appState.requestTreeChange(
          personId: member.id,
          kind: kind,
          note: noteCtrl.text,
        );
        showHubSnackBar(context, 'Đã gửi đề nghị cho quản trị.',
            icon: Icons.check_rounded);
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: member.name,
          children: [
            HubChoiceChips<String>(
              label: 'Cần sửa',
              value: kind,
              options: const [
                HubSelectOption(value: 'structure', label: 'Cha/mẹ, vai vế'),
                HubSelectOption(value: 'remove', label: 'Xoá người này'),
                HubSelectOption(value: 'other', label: 'Khác'),
              ],
              onChanged: (v) => setFormState(() => kind = v),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: noteCtrl,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'Nội dung',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// "Gia đình" in a person's details: father, mother, each spouse in
  /// order and colour (Vợ cả, Vợ hai…), and the children, grouped by
  /// mother when there is more than one. Every name opens that person.
  List<Widget> _familySection(
    BuildContext ctx,
    GenealogyState state,
    ClanMember member, {
    ValueChanged<ClanMember>? onSelectRelative,
  }) {
    final father = member.parentId != null ? state.findMember(member.parentId!) : null;
    final mother = member.motherId != null ? state.findMember(member.motherId!) : null;
    final marriages = state.marriagesOf(member.id);
    final groups = state.childrenBySpouse(member.id);
    final kidCount = groups.fold<int>(0, (n, g) => n + g.kids.length);
    if (father == null && mother == null && marriages.isEmpty && kidCount == 0) return const [];
    final adopted = state.isAdopted(member.id) && father != null;

    void open(ClanMember other) {
      if (onSelectRelative != null) {
        onSelectRelative(other);
        return;
      }
      Navigator.pop(ctx);
      _showMemberDetailsModal(state, other);
    }

    int spouseIndex(String id) => marriages.indexWhere((m) => m.person.id == id);

    Widget line(String label, ClanMember who, {Color? dot, String? note}) => InkWell(
          borderRadius: HubRadius.smAll,
          onTap: () => open(who),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: HubSpacing.xs),
            child: Row(
              children: [
                SizedBox(
                  width: 92,
                  child: Row(
                    children: [
                      if (dot != null) ...[
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: HubSpacing.xxs),
                      ],
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.muted(ctx)),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(
                        text: who.name,
                        style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.ink(ctx)),
                      ),
                      if (note != null && note.isNotEmpty)
                        TextSpan(
                          text: ' · $note',
                          style: TextStyle(color: AppTheme.muted(ctx), fontSize: HubFontSize.caption),
                        ),
                    ]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: HubFontSize.small),
                  ),
                ),
                Icon(Icons.chevron_right_rounded, size: 18, color: AppTheme.muted(ctx)),
              ],
            ),
          ),
        );

    Widget kidChip(ClanMember k, ({Color tint, Color onTint})? c) => InkWell(
          borderRadius: HubRadius.pillAll,
          onTap: () => open(k),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: HubSpacing.sm, vertical: 6),
            decoration: BoxDecoration(
              color: c?.tint ?? AppTheme.tintEmerald(ctx),
              borderRadius: HubRadius.pillAll,
            ),
            child: Text(
              [
                k.name,
                if (k.birthYear != null) '${k.birthYear}',
                if (state.isAdopted(k.id)) 'con nuôi',
                if (!k.isAlive) 'đã khuất',
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: HubFontSize.caption,
                fontWeight: FontWeight.w700,
                color: c?.onTint ?? AppTheme.onTintEmerald(ctx),
              ),
            ),
          ),
        );

    final byMother = groups.length > 1 || (groups.length == 1 && marriages.length > 1 && groups.first.spouse != null);
    return [
      Text(
        'Gia đình',
        style: TextStyle(fontSize: HubFontSize.caption, fontWeight: FontWeight.w700, color: AppTheme.muted(ctx)),
      ),
      if (father != null) line(adopted ? 'Cha nuôi' : 'Cha', father),
      if (mother != null) line('Mẹ', mother),
      for (var k = 0; k < marriages.length; k++)
        line(
          spouseOrdinal(k, marriages.length, female: marriages[k].person.isFemale),
          marriages[k].person,
          dot: marriages.length > 1 ? spouseColors(ctx, k).onTint : null,
          note: [
            if (marriages[k].status.isNotEmpty) marriageStatusLabels[marriages[k].status] ?? '',
            if (groups.any((g) => g.spouse?.id == marriages[k].person.id))
              '${groups.firstWhere((g) => g.spouse?.id == marriages[k].person.id).kids.length} con',
          ].where((x) => x.isNotEmpty).join(' · '),
        ),
      if (kidCount > 0) ...[
        const SizedBox(height: HubSpacing.xs),
        Text(
          'Con ($kidCount)',
          style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.muted(ctx)),
        ),
        const SizedBox(height: HubSpacing.xs),
        for (final g in groups) ...[
          if (byMother) ...[
            Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: g.spouse == null
                        ? AppTheme.muted(ctx)
                        : spouseColors(ctx, spouseIndex(g.spouse!.id).clamp(0, 99)).onTint,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: HubSpacing.xs),
                Expanded(
                  child: Text(
                    g.spouse == null
                        ? '${member.isFemale ? 'Chưa ghi cha' : 'Chưa ghi mẹ'} (${g.kids.length})'
                        : 'Với ${g.spouse!.isFemale ? 'bà' : 'ông'} ${g.spouse!.name} (${g.kids.length})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: HubFontSize.caption,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.inkSecondaryOf(ctx),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: HubSpacing.xxs),
          ],
          Wrap(
            spacing: HubSpacing.xs,
            runSpacing: HubSpacing.xs,
            children: [
              for (final k in g.kids)
                kidChip(
                  k,
                  byMother && g.spouse != null
                      ? spouseColors(ctx, spouseIndex(g.spouse!.id).clamp(0, 99))
                      : null,
                ),
            ],
          ),
          const SizedBox(height: HubSpacing.sm),
        ],
      ],
      const SizedBox(height: HubSpacing.xs),
    ];
  }

  void _showMemberDetailsModal(GenealogyState state, ClanMember member) {
    showHubAdaptiveSheet<void>(
      context: context,
      dialogMaxWidth: HubBreakpoints.maxFormWidth,
      builder: (ctx) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              HubSpacing.lg,
              HubSpacing.md,
              HubSpacing.lg,
              HubSpacing.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: _buildMemberDetailsBody(
                ctx,
                state,
                member,
                embedded: false,
                onClose: () => Navigator.pop(ctx),
                onSelectRelative: (other) {
                  Navigator.pop(ctx);
                  _showMemberDetailsModal(state, other);
                },
              ),
            ),
          ),
        );
      },
    );
  }

  List<Widget> _buildMemberDetailsBody(
    BuildContext ctx,
    GenealogyState state,
    ClanMember member, {
    required bool embedded,
    required VoidCallback onClose,
    required ValueChanged<ClanMember> onSelectRelative,
  }) {
    final appState = FamilyHubScope.maybeOf(context);
    final currentYear = hubNow().year;
    final computedSolar = member.computeSolarAnniversaryForYear(currentYear);
    final displayPhone = appState != null
        ? appState.maskPhone(member.phone)
        : member.phone;

    return [
      if (!embedded) ...[
        if (!ctx.hubUsesDialogOverlay) ...[
          const HubSheetHandle(),
          const SizedBox(height: HubSpacing.md),
        ] else ...[
          Row(
            children: [
              Text(
                'Chi tiết thành viên',
                style: TextStyle(
                  fontSize: HubFontSize.title,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.ink(ctx),
                ),
              ),
              const Spacer(),
              CloseButton(onPressed: onClose),
            ],
          ),
          const SizedBox(height: HubSpacing.xs),
        ],
      ],
      Row(
        children: [
          PersonMonogramAvatar(
            name: member.name,
            avatarPath: member.portraitPath,
            size: 56,
            startColor: member.isAlive
                ? AppTheme.primaryEmerald
                : AppTheme.primaryAmber,
            endColor: member.isAlive
                ? AppTheme.primaryEmeraldDark
                : AppTheme.primaryAmberDark,
          ),
          const SizedBox(width: HubSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  member.name,
                  style: const TextStyle(
                    fontSize: HubFontSize.heading,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: HubSpacing.xxs),
                Text(
                  [
                    member.relation,
                    if (state.siblingLabel(member).isNotEmpty)
                      state.siblingLabel(member),
                    if (member.branch.isNotEmpty) member.branch,
                    'Đời ${member.generation}',
                    if (member.birthYear != null || member.deathYear != null)
                      member.isAlive
                          ? 'Sinh ${member.birthYear}'
                          : '${member.birthYear ?? '?'} – ${member.deathYear ?? '?'}',
                    if (member.province.isNotEmpty) member.province,
                  ].join(' • '),
                  style: const TextStyle(
                    color: AppTheme.inkMuted,
                    fontSize: HubFontSize.small,
                  ),
                ),
              ],
            ),
          ),
          StatusPill(
            label: member.isAlive ? 'Còn sống' : 'Đã khuất',
            backgroundColor: member.isAlive
                ? HubColors.success(ctx).tint
                : HubColors.warning(ctx).tint,
            textColor: member.isAlive
                ? HubColors.success(ctx).onTint
                : HubColors.warning(ctx).onTint,
          ),
        ],
      ),
                if (member.tabooName.isNotEmpty || member.courtesyName.isNotEmpty || member.birthPlace.isNotEmpty) ...[
                  const SizedBox(height: HubSpacing.xs),
                  Text(
                    [
                      if (member.tabooName.isNotEmpty) 'Tên huý: ${member.tabooName}',
                      if (member.courtesyName.isNotEmpty) 'Tên tự, hiệu: ${member.courtesyName}',
                      if (member.birthPlace.isNotEmpty) 'Sinh tại ${member.birthPlace}',
                    ].join(' · '),
                    style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.muted(ctx)),
                  ),
                ],
                if (member.traditionalTitle.isNotEmpty) ...[
                  const SizedBox(height: HubSpacing.xs),
                  StatusPill(
                    label: member.traditionalTitle,
                    icon: Icons.workspace_premium_rounded,
                    backgroundColor: AppTheme.tintAmber(ctx),
                    textColor: AppTheme.onTintAmber(ctx),
                  ),
                ],
                const Divider(height: 26, color: AppTheme.borderNeutral),
                if (member.biography.isNotEmpty) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(HubSpacing.md),
                    decoration: BoxDecoration(
                      color: AppTheme.subtleBg(ctx),
                      borderRadius: HubRadius.smAll,
                    ),
                    child: Text(
                      member.biography,
                      style: const TextStyle(fontSize: HubFontSize.small, height: 1.5),
                    ),
                  ),
                  const SizedBox(height: HubSpacing.sm),
                ],
                ..._familySection(
                  ctx,
                  state,
                  member,
                  onSelectRelative: onSelectRelative,
                ),
                if (!member.isAlive && member.deathAnniversaryLunar != null) ...[
                  SoftSurfaceCard(
                    padding: const EdgeInsets.all(HubSpacing.md),
                    color: AppTheme.tintAmber(ctx),
                    boxShadow: const [],
                    child: Row(
                      children: [
                        const SoftIconBadge(
                          icon: Icons.local_fire_department_rounded,
                          color: AppTheme.primaryAmber,
                        ),
                        const SizedBox(width: HubSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Ngày giỗ Âm lịch: ${member.deathAnniversaryLunar}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: HubFontSize.small,
                                  color: AppTheme.ink(ctx),
                                ),
                              ),
                              Text(
                                'Dương lịch $currentYear: ${computedSolar ?? "Đang tính"}',
                                style: TextStyle(
                                  fontSize: HubFontSize.caption,
                                  color: AppTheme.onTintAmber(ctx),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: HubSpacing.sm),
                ],
                if (!member.isAlive && member.hasBurialInfo) ...[
                  SoftSurfaceCard(
                    padding: const EdgeInsets.all(HubSpacing.md),
                    color: AppTheme.tintEmerald(ctx),
                    border: Border.all(
                      color: AppTheme.primaryEmerald.withValues(alpha: 0.35),
                    ),
                    boxShadow: const [],
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SoftIconBadge(
                              icon: Icons.location_on_rounded,
                              color: AppTheme.primaryEmeraldDark,
                              size: 40,
                            ),
                            const SizedBox(width: HubSpacing.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'MỘ PHẦN & NƠI AN NGHỈ',
                                    style: TextStyle(
                                      fontSize: HubFontSize.caption,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.6,
                                      color: AppTheme.primaryEmeraldDark,
                                    ),
                                  ),
                                  const SizedBox(height: HubSpacing.xxs),
                                  Text(
                                    member.burialPlace.isNotEmpty
                                        ? member.burialPlace
                                        : 'Đã lưu vị trí mộ',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: HubFontSize.small,
                                      color: AppTheme.ink(ctx),
                                    ),
                                  ),
                                  if (member.burialNote.isNotEmpty) ...[
                                    const SizedBox(height: HubSpacing.xxs),
                                    Text(
                                      member.burialNote,
                                      style: TextStyle(
                                        fontSize: HubFontSize.caption,
                                        color: AppTheme.muted(ctx),
                                        height: 1.4,
                                      ),
                                    ),
                                  ],
                                  if (member.hasBurialCoords) ...[
                                    const SizedBox(height: HubSpacing.xxs),
                                    Text(
                                      'GPS: ${member.burialLat!.toStringAsFixed(5)}, ${member.burialLng!.toStringAsFixed(5)}',
                                      style: const TextStyle(
                                        fontSize: HubFontSize.caption,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.primaryEmeraldDark,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (member.burialPhotoPath != null &&
                            member.burialPhotoPath!.trim().isNotEmpty) ...[
                          const SizedBox(height: HubSpacing.xs),
                          HubRemoteImage(
                            pathOrRef: member.burialPhotoPath,
                            height: 150,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            borderRadius: HubRadius.smAll,
                            fallback: const SizedBox.shrink(),
                          ),
                        ],
                        const SizedBox(height: HubSpacing.sm),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 42),
                                ),
                                icon: const Icon(Icons.directions_rounded,
                                    size: 18),
                                label: _fitLabel('Chỉ đường'),
                                onPressed: () async {
                                  await NativeActionsService
                                      .openGoogleMapsNavigation(
                                    lat: member.burialLat,
                                    lng: member.burialLng,
                                    queryLabel: member.burialPlace,
                                  );
                                },
                              ),
                            ),
                            const SizedBox(width: HubSpacing.xs),
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 42),
                                ),
                                icon: const Icon(Icons.share_location_rounded,
                                    size: 18),
                                label: _fitLabel('Chia sẻ vị trí'),
                                onPressed: () async {
                                  final parts = [
                                    'Vị trí mộ phần: ${member.name} (${member.relation})',
                                    if (member.burialPlace.isNotEmpty)
                                      'Địa điểm: ${member.burialPlace}',
                                    if (member.burialNote.isNotEmpty)
                                      'Chỉ dẫn: ${member.burialNote}',
                                    if (member.burialMapsUrl.isNotEmpty)
                                      'Bản đồ Google Maps: ${member.burialMapsUrl}',
                                  ];
                                  await NativeActionsService.shareTextContent(
                                    text: parts.join('\n'),
                                    subject: 'Vị trí mộ phần ${member.name}',
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: HubSpacing.sm),
                ],
                if (member.isAlive &&
                    member.phone.isNotEmpty &&
                    !(appState?.canSeeContactOf(member.id) ?? true)) ...[
                  Text(
                    'Số điện thoại chỉ người thân gần thấy.',
                    style: TextStyle(
                        fontSize: HubFontSize.caption,
                        color: AppTheme.muted(ctx)),
                  ),
                  const SizedBox(height: HubSpacing.sm),
                ],
                if (member.isAlive &&
                    member.phone.isNotEmpty &&
                    (appState?.canSeeContactOf(member.id) ?? true)) ...[
                  SoftSurfaceCard(
                    padding: const EdgeInsets.all(HubSpacing.md),
                    color: AppTheme.subtleBg(ctx),
                    boxShadow: const [],
                    child: Row(
                      children: [
                        const SoftIconBadge(
                          icon: Icons.phone_rounded,
                          color: AppTheme.primaryEmerald,
                        ),
                        const SizedBox(width: HubSpacing.sm),
                        Expanded(
                          child: Text(
                            displayPhone,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: HubFontSize.body,
                            ),
                          ),
                        ),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(48, 42),
                          ),
                          icon: const Icon(Icons.call_rounded, size: 17),
                          label: _fitLabel('Gọi'),
                          onPressed: () {
                            if (!embedded) onClose();
                            if (!PlatformCapabilities.canCallPhoneDirect) {
                              if (mounted) {
                                showHubSnackBar(
                                  context,
                                  PlatformCapabilities.directCallPhoneNotice(
                                    member.name,
                                    member.phone,
                                  ),
                                  icon: Icons.call_rounded,
                                );
                              }
                              return;
                            }
                            NativeActionsService.dialPhone(member.phone);
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: HubSpacing.sm),
                ],
                if (state.historyOf(member.id).isNotEmpty) ...[
                  PersonHistoryRow(
                    state: state,
                    personId: member.id,
                    personName: member.name,
                  ),
                  const SizedBox(height: HubSpacing.xs),
                ],
                // Thao tác xếp theo mức cần: hàng nút nhỏ để xem, một hàng
                // nút chính để sửa, còn lại gom vào "Thêm" (mở sheet).
                ..._memberActions(
                  ctx,
                  state,
                  appState,
                  member,
                  embedded: embedded,
                  onClose: onClose,
                ),
    ];
  }

  List<Widget> _memberActions(
    BuildContext ctx,
    GenealogyState state,
    FamilyHubState? appState,
    ClanMember member, {
    required bool embedded,
    required VoidCallback onClose,
  }) {
    void close() {
      if (!embedded) onClose();
    }

    final canEdit = appState?.canEditTreePerson(member.id) ?? true;
    final canSelfEdit =
        !canEdit && (appState?.canSelfEditTreePerson(member.id) ?? false);
    final canDelete = canEdit &&
        member.generation > 1 &&
        member.side != 'SELF' &&
        (appState?.canEditWholeTree ?? true);
    final canInvite =
        appState != null && canInvitePersonToClan(appState, member);
    final more = <HubSheetAction<String>>[
      if (canEdit)
        const HubSheetAction('marriage', 'Hôn nhân', Icons.favorite_border_rounded),
      if (canInvite)
        const HubSheetAction('invite', 'Mời vào app', Icons.person_add_alt_1_rounded),
      if (appState != null && !canEdit)
        const HubSheetAction('request', 'Đề nghị sửa', Icons.rate_review_outlined),
      if (canDelete)
        const HubSheetAction('delete', 'Xoá khỏi gia phả', Icons.delete_outline_rounded,
            danger: true),
    ];

    Future<void> openMore() async {
      final act = await showHubActionSheet<String>(
        context: ctx,
        title: member.name,
        actions: more,
      );
      if (act == null) return;
      switch (act) {
        case 'marriage':
          close();
          _showMarriagesSheet(state, member);
        case 'invite':
          final c = embedded ? context : ctx;
          if (c.mounted) await invitePersonToClan(c, member);
        case 'request':
          close();
          _showChangeRequestForm(appState!, member);
        case 'delete':
          if (!ctx.mounted) return;
          final ok = await confirmDeleteDialog(
            ctx,
            title: 'Xoá hồ sơ thành viên?',
            message: 'Xoá "${member.name}" khỏi gia phả? Không hoàn tác được.',
          );
          if (!ok) return;
          state.removeMember(member.id);
          if (embedded) {
            if (mounted) onClose();
          } else {
            if (ctx.mounted) onClose();
          }
      }
    }

    Future<void> openAddPerson() async {
      final kind = await showHubActionSheet<String>(
        context: ctx,
        title: 'Thêm người cạnh ${member.name}',
        actions: [
          if (member.side != 'MATERNAL')
            const HubSheetAction('child', 'Thêm con', Icons.child_care_rounded),
          HubSheetAction('spouse', member.isFemale ? 'Thêm chồng' : 'Thêm vợ',
              Icons.favorite_border_rounded),
          if (member.parentId == null && member.side != 'SPOUSE')
            const HubSheetAction('parent', 'Thêm cha', Icons.elderly_rounded),
        ],
      );
      if (kind == null) return;
      if (await _clanTreeFull()) return;
      close();
      _showQuickAdd(state, member, kind);
    }

    final quick = <Widget>[
      if (member.id != state.egoMemberId)
        _PersonQuickAction(
          icon: Icons.record_voice_over_outlined,
          label: 'Xưng hô',
          onTap: () {
            close();
            openKinshipLookup(context, otherId: member.id);
          },
        ),
      if (member.isAlive && appState != null)
        _PersonQuickAction(
          icon: Icons.person_outline_rounded,
          label: 'Hồ sơ',
          onTap: () {
            close();
            openMemberProfile(context, member.id);
          },
        ),
      _PersonQuickAction(
        icon: Icons.hub_rounded,
        label: 'Tâm 360°',
        tooltip: 'Đặt làm tâm Mạng lưới 360°',
        onTap: () {
          state.setEgoMember(member.id);
          setState(() => _mode = GenealogyViewMode.egoCentric);
          close();
        },
      ),
      if (more.isNotEmpty)
        _PersonQuickAction(
          icon: Icons.more_horiz_rounded,
          label: 'Thêm',
          tooltip: 'Thao tác khác',
          onTap: openMore,
        ),
    ];

    return [
      const SizedBox(height: HubSpacing.xs),
      Row(
        children: [
          for (var i = 0; i < quick.length; i++) ...[
            if (i > 0) const SizedBox(width: HubSpacing.xs),
            Expanded(child: quick[i]),
          ],
        ],
      ),
      if (canEdit) ...[
        const SizedBox(height: HubSpacing.sm),
        Row(
          children: [
            Expanded(
              child: FilledButton.tonalIcon(
                icon: const Icon(Icons.person_add_alt_rounded, size: 18),
                label: _fitLabel('Thêm người'),
                onPressed: openAddPerson,
              ),
            ),
            const SizedBox(width: HubSpacing.xs),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: _fitLabel('Sửa hồ sơ'),
                onPressed: () {
                  close();
                  _showMemberEditorDialog(state, existing: member);
                },
              ),
            ),
          ],
        ),
      ] else if (canSelfEdit) ...[
        const SizedBox(height: HubSpacing.sm),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: _fitLabel('Sửa thông tin'),
            onPressed: () {
              close();
              _showSelfEditForm(state, member);
            },
          ),
        ),
      ],
    ];
  }

  /// Họ đã lên máy chủ và gia phả đã đủ số người: báo, không mở form thêm.
  Future<bool> _clanTreeFull() async {
    final cid = FamilyHubScope.maybeOf(context)?.cloudClanId;
    if (cid == null) return false;
    final full =
        await stopIfOverLimit(context, (l) => l.checkClanPerson(cid));
    return full || !mounted;
  }

  /// Quick add next to a person: a child (father, generation and branch
  /// set), a wife/husband, or a father above.
  void _showQuickAdd(GenealogyState state, ClanMember from, String kind) {
    final nameCtrl = TextEditingController();
    final yearCtrl = TextEditingController();
    var gender = '';
    var alive = kind != 'parent';
    final wives = state.spousesOf(from.id);
    String? motherId = wives.length == 1 ? wives.first.id : null;
    final title = switch (kind) {
      'child' => 'Thêm con của ${from.name}',
      'spouse' => from.isFemale ? 'Thêm chồng của ${from.name}' : 'Thêm vợ của ${from.name}',
      _ => 'Thêm cha của ${from.name}',
    };
    openFullScreenForm(
      context: context,
      title: title,
      saveLabel: 'Thêm',
      accentColor: AppTheme.primaryAmber,
      onSave: (pageCtx, _) {
        if (nameCtrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, 'Nhập họ và tên.');
          return false;
        }
        final lines = nameCtrl.text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
        if (kind == 'child' && lines.length > 1) {
          final added = state.addChildrenFromLines(from, lines, motherId: motherId, defaultGender: gender);
          showHubSnackBar(pageCtx, 'Đã thêm $added người con.');
          return added > 0;
        }
        if (kind == 'child' && gender.isEmpty) {
          showHubSnackBar(pageCtx, 'Chọn con trai hay con gái.');
          return false;
        }
        final year = int.tryParse(yearCtrl.text.trim());
        final r = switch (kind) {
          'child' => state.addChildOf(from,
              name: nameCtrl.text, gender: gender, motherId: motherId, birthYear: year, isAlive: alive),
          'spouse' => state.addSpouseOf(from, name: nameCtrl.text, birthYear: year, isAlive: alive),
          _ => state.addParentOf(from, name: nameCtrl.text, birthYear: year, isAlive: alive),
        };
        showHubSnackBar(pageCtx, r.valid ? 'Đã thêm ${nameCtrl.text.trim()}.' : 'Chưa thêm được: ${r.error}');
        return r.valid;
      },
      builder: (pageCtx, setForm) => [
        HubFormSection(
          title: switch (kind) {
            'child' => 'Đời ${from.generation + 1}${from.branch.isNotEmpty ? ' · ${from.branch}' : ''}',
            'spouse' => 'Đời ${from.generation}',
            _ => 'Đời ${from.generation > 1 ? from.generation - 1 : 1}',
          },
          children: [
            TextField(
              controller: nameCtrl,
              textCapitalization: TextCapitalization.words,
              minLines: 1,
              maxLines: kind == 'child' ? 8 : 1,
              decoration: InputDecoration(
                labelText: 'Họ và tên',
                helperText: kind == 'child'
                    ? 'Nhiều con: mỗi dòng một người, ví dụ "Nguyễn Văn Bình, 1975" hoặc "Nguyễn Thị Hoa, nữ, 1978".'
                    : null,
                helperMaxLines: 3,
              ),
            ),
            if (kind == 'child') ...[
              const SizedBox(height: HubSpacing.sm),
              HubChoiceChips<String>(
                label: '',
                value: gender,
                options: const [
                  HubSelectOption(value: 'male', label: 'Con trai'),
                  HubSelectOption(value: 'female', label: 'Con gái'),
                ],
                onChanged: (v) => setForm(() => gender = v),
              ),
              if (wives.length > 1) ...[
                const SizedBox(height: HubSpacing.sm),
                HubSelectField<String>(
                  label: 'Con của bà / vợ',
                  sheetTitle: 'Chọn mẹ',
                  placeholder: 'Chưa rõ',
                  value: motherId,
                  allowClear: true,
                  clearLabel: 'Chưa rõ',
                  searchable: false,
                  options: [for (final w in wives) HubSelectOption(value: w.id, label: w.name)],
                  onChanged: (v) => setForm(() => motherId = v),
                ),
              ],
              const SizedBox(height: HubSpacing.xs),
              Text(
                'Xếp là con thứ ${state.nextBirthOrder(from.id)}. Đổi thứ tự trong "Sửa hồ sơ".',
                style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(pageCtx)),
              ),
            ],
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: yearCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Năm sinh (nếu biết)'),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Còn sống'),
              value: alive,
              onChanged: (v) => setForm(() => alive = v),
            ),
            Text(
              'Thêm ngày giỗ, mộ phần, tiểu sử sau trong "Sửa hồ sơ".',
              style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(pageCtx)),
            ),
          ],
        ),
      ],
    );
  }

  void _showMemberEditorDialog(
    GenealogyState state, {
    ClanMember? existing,
    String? parentId,
  }) {
    final appState = FamilyHubScope.maybeOf(context);
    final targetMemberId = existing?.id ?? state.nextMemberId();
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    String relation = existing?.relation ?? RelationPresets.clan.first;
    final presetParent = parentId == null ? null : state.findMember(parentId);
    final branchCtrl = TextEditingController(text: existing?.branch ?? presetParent?.branch ?? '');
    // Branch picked from the list; '__new__' shows the text box.
    String branchChoice = branchCtrl.text.isEmpty
        ? ''
        : (state.availableBranches.contains(branchCtrl.text) ? branchCtrl.text : '__new__');
    String gender = existing?.effectiveGender ?? '';
    String? motherId = existing?.motherId;
    final orderCtrl = TextEditingController(text: existing?.birthOrder?.toString() ?? '');
    final tabooCtrl = TextEditingController(text: existing?.tabooName ?? '');
    final courtesyCtrl = TextEditingController(text: existing?.courtesyName ?? '');
    final deathYearCtrl = TextEditingController(text: existing?.deathYear?.toString() ?? '');
    final birthPlaceCtrl = TextEditingController(text: existing?.birthPlace ?? '');
    String? portraitPath = existing?.portraitPath;
    String clanTitle = existing?.traditionalTitle ?? '';
    bool shareContact = existing?.shareContactWithClan ?? false;
    final birthYearCtrl = TextEditingController(
      text: existing?.birthYear != null ? '${existing!.birthYear}' : '',
    );
    final birthDateCtrl = TextEditingController(text: existing?.birthDate ?? '');
    String province = existing?.province ?? '';
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final bioCtrl = TextEditingController(text: existing?.biography ?? '');
    // Giỗ is chosen on the lunar calendar; nothing pre-filled.
    HubDatePick? deathPick = existing?.deathLunarDay != null &&
            existing?.deathLunarMonth != null
        ? HubDatePick.fromLunar(LunarDate(
            day: existing!.deathLunarDay!,
            month: existing.deathLunarMonth!,
            year: VietnameseLunarCalendar.solarToLunar(
                    SolarDate.fromDateTime(hubNow()))
                .year,
            leap: existing.deathLunarLeap,
          ))
        : null;
    final burialPlaceCtrl =
        TextEditingController(text: existing?.burialPlace ?? '');
    final burialNoteCtrl =
        TextEditingController(text: existing?.burialNote ?? '');
    final burialCoordsCtrl = TextEditingController(
      text: (existing?.hasBurialCoords ?? false)
          ? '${existing!.burialLat!.toStringAsFixed(6)}, ${existing.burialLng!.toStringAsFixed(6)}'
          : '',
    );
    double? burialLat = existing?.burialLat;
    double? burialLng = existing?.burialLng;
    String? burialPhotoPath = existing?.burialPhotoPath;
    bool fetchingBurialGps = false;

    final candidateParents = state.patrilinealMembers
        .where((m) => existing == null || m.id != existing.id)
        .toList();
    bool adopted = existing != null && state.isAdopted(existing.id);
    String? selectedParentId = existing != null
        ? (candidateParents.any((m) => m.id == existing.parentId)
            ? existing.parentId
            : null)
        : (candidateParents.any((m) => m.id == parentId) ? parentId : null);

    final candidateSpouses = state.members
        .where((m) => existing == null || m.id != existing.id)
        .toList();
    String? selectedSpouseId = existing != null &&
            candidateSpouses.any((m) => m.id == existing.spouseId)
        ? existing.spouseId
        : null;

    String selectedSide = existing?.side ?? 'PATERNAL';
    bool isAlive = existing?.isAlive ?? true;
    String? duplicateWarning;

    openFullScreenForm(
      context: context,
      title: existing == null
          ? 'Thêm thành viên gia phả'
          : 'Sửa hồ sơ trên gia phả',
      saveLabel: 'Lưu hồ sơ',
      accentColor: AppTheme.primaryAmber,
      onSave: (pageCtx, setFormState) {
        if (nameCtrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, 'Nhập họ và tên thành viên.');
          return false;
        }
        if (gender.isEmpty) {
          showHubSnackBar(pageCtx, 'Chọn Nam hay Nữ.');
          return false;
        }
        final branchValue = branchChoice == '__new__' ? branchCtrl.text.trim() : branchChoice;
        final order = int.tryParse(orderCtrl.text.trim());
        final deathYear = !isAlive ? int.tryParse(deathYearCtrl.text.trim()) : null;
        final mother = selectedParentId == null ? null : motherId;
        final parent = selectedParentId != null
            ? state.findMember(selectedParentId!)
            : null;
        final nextGen = parent != null
            ? parent.generation + 1
            : (existing?.generation ?? 1);
        final dDay = !isAlive ? deathPick?.lunar.day : null;
        final dMonth = !isAlive ? deathPick?.lunar.month : null;
        final isLeapMonth = !isAlive && (deathPick?.lunar.leap ?? false);
        final deathStr = (!isAlive && dDay != null && dMonth != null)
            ? '${dDay.toString().padLeft(2, '0')}/${dMonth.toString().padLeft(2, '0')}${isLeapMonth ? " nhuận" : ""} Âm'
            : null;

        final parsedCoords = !isAlive
            ? parseGoogleMapsCoords(burialCoordsCtrl.text)
            : null;
        final finalBurialLat = !isAlive ? (parsedCoords?.lat ?? burialLat) : null;
        final finalBurialLng = !isAlive ? (parsedCoords?.lng ?? burialLng) : null;

        late final GraphValidationResult result;
        if (existing == null) {
          final newMember = ClanMember(
            id: targetMemberId,
            name: nameCtrl.text.trim(),
            relation:
                relation.trim().isNotEmpty ? relation.trim() : 'Thành viên',
            branch: branchValue.isNotEmpty ? branchValue : (parent?.branch ?? ''),
            generation: nextGen,
            gender: gender,
            motherId: mother,
            birthOrder: order ?? (selectedParentId == null ? null : state.nextBirthOrder(selectedParentId!)),
            tabooName: tabooCtrl.text.trim(),
            courtesyName: courtesyCtrl.text.trim(),
            deathYear: deathYear,
            birthPlace: birthPlaceCtrl.text.trim(),
            portraitPath: portraitPath,
            birthYear: int.tryParse(birthYearCtrl.text.trim()),
            birthDate: birthDateCtrl.text.trim().isEmpty
                ? null
                : birthDateCtrl.text.trim(),
            province: province,
            isAlive: isAlive,
            deathLunarDay: dDay,
            deathLunarMonth: dMonth,
            deathLunarLeap: isLeapMonth,
            traditionalTitle: clanTitle,
            deathAnniversaryLunar: deathStr,
            burialPlace: !isAlive ? burialPlaceCtrl.text.trim() : '',
            burialNote: !isAlive ? burialNoteCtrl.text.trim() : '',
            burialLat: finalBurialLat,
            burialLng: finalBurialLng,
            burialPhotoPath: !isAlive ? burialPhotoPath : null,
            phone: phoneCtrl.text.trim(),
            shareContactWithClan: shareContact,
            biography: bioCtrl.text.trim(),
            parentId: (selectedSide == 'PATERNAL' || selectedSide == 'SELF')
                ? selectedParentId
                : null,
            spouseId: selectedSpouseId,
            side: selectedSide,
          );
          result = state.addMember(newMember);
        } else {
          final updated = existing.copyWith(
            name: nameCtrl.text.trim(),
            relation:
                relation.trim().isNotEmpty ? relation.trim() : existing.relation,
            branch: branchValue.isNotEmpty ? branchValue : existing.branch,
            generation: nextGen,
            gender: gender,
            motherId: mother,
            clearMother: mother == null,
            birthOrder: order,
            clearBirthOrder: order == null,
            tabooName: tabooCtrl.text.trim(),
            courtesyName: courtesyCtrl.text.trim(),
            deathYear: deathYear,
            clearDeathYear: deathYear == null,
            birthPlace: birthPlaceCtrl.text.trim(),
            portraitPath: portraitPath,
            clearPortrait: portraitPath == null,
            birthYear: int.tryParse(birthYearCtrl.text.trim()),
            clearBirthYear: birthYearCtrl.text.trim().isEmpty,
            birthDate: birthDateCtrl.text.trim().isEmpty
                ? null
                : birthDateCtrl.text.trim(),
            clearBirthDate: birthDateCtrl.text.trim().isEmpty,
            province: province,
            isAlive: isAlive,
            deathLunarDay: dDay,
            deathLunarMonth: dMonth,
            deathLunarLeap: isLeapMonth,
            traditionalTitle: clanTitle,
            deathAnniversaryLunar: deathStr,
            clearDeathInfo: isAlive,
            burialPlace: !isAlive ? burialPlaceCtrl.text.trim() : '',
            burialNote: !isAlive ? burialNoteCtrl.text.trim() : '',
            burialLat: finalBurialLat,
            burialLng: finalBurialLng,
            clearBurialCoords: isAlive || finalBurialLat == null,
            burialPhotoPath: !isAlive ? burialPhotoPath : null,
            clearBurialPhoto: isAlive || burialPhotoPath == null,
            phone: phoneCtrl.text.trim(),
            shareContactWithClan: shareContact,
            biography: bioCtrl.text.trim(),
            parentId: selectedParentId,
            clearParent: selectedParentId == null,
            spouseId: selectedSpouseId,
            clearSpouse: selectedSpouseId == null,
            side: selectedSide,
          );
          result = state.updateMember(updated);
        }
        if (result.valid) {
          final id = existing?.id ??
              state.members.lastWhere((m) => m.name == nameCtrl.text.trim()).id;
          if (state.findMember(id)?.parentId != null &&
              state.isAdopted(id) != adopted) {
            state.setAdopted(id, adopted);
          }
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: result.valid
                ? AppTheme.primaryEmeraldDark
                : AppTheme.loveRose,
            content: Text(
              result.valid
                  ? 'Đã lưu hồ sơ ${nameCtrl.text.trim()}.'
                  : '${result.error}',
            ),
          ),
        );
        return result.valid;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Thông tin cá nhân',
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Họ và tên'),
              onChanged: (_) {
                final yr = int.tryParse(birthYearCtrl.text.trim());
                final dups = state.findPotentialDuplicates(
                  name: nameCtrl.text,
                  branch: branchCtrl.text,
                  birthYear: yr,
                  excludeId: existing?.id,
                );
                setFormState(() {
                  duplicateWarning = dups.isNotEmpty
                      ? 'Đã có ${dups.first.name} (${dups.first.branch}). Kiểm tra trước khi thêm.'
                      : null;
                });
              },
            ),
            if (duplicateWarning != null) ...[
              const SizedBox(height: HubSpacing.xs),
              Container(
                padding: const EdgeInsets.all(HubSpacing.sm),
                decoration: BoxDecoration(
                  color: HubColors.warning(context).tint,
                  borderRadius: HubRadius.smAll,
                ),
                child: Text(
                  duplicateWarning!,
                  style: const TextStyle(
                    fontSize: HubFontSize.caption,
                    color: AppTheme.primaryAmberDark,
                  ),
                ),
              ),
            ],
            const SizedBox(height: HubSpacing.sm),
            HubChoiceChips<String>(
              label: 'Giới tính',
              value: gender,
              options: const [
                HubSelectOption(value: 'male', label: 'Nam'),
                HubSelectOption(value: 'female', label: 'Nữ'),
              ],
              onChanged: (v) => setFormState(() => gender = v),
            ),
            const SizedBox(height: HubSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: tabooCtrl,
                    decoration: const InputDecoration(labelText: 'Tên huý (nếu có)'),
                  ),
                ),
                const SizedBox(width: HubSpacing.sm),
                Expanded(
                  child: TextField(
                    controller: courtesyCtrl,
                    decoration: const InputDecoration(labelText: 'Tên tự, hiệu'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: HubSpacing.sm),
            Row(
              children: [
                if (portraitPath != null && portraitPath!.trim().isNotEmpty) ...[
                  HubRemoteImage(
                    pathOrRef: portraitPath,
                    width: 56,
                    height: 56,
                    fit: BoxFit.cover,
                    borderRadius: HubRadius.smAll,
                  ),
                  const SizedBox(width: HubSpacing.sm),
                ],
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.portrait_rounded, size: 18),
                    label: hubButtonLabel(portraitPath == null ? 'Thêm ảnh chân dung' : 'Đổi ảnh chân dung'),
                    onPressed: () async {
                      final ref = await MediaPickHelper.pickAndStageImage(
                        pageCtx,
                        state: appState,
                        source: ImageSource.gallery,
                        spaceScope: 'clan',
                        spaceId: appState?.cloudClanId,
                        category: 'genealogy',
                        recordId: targetMemberId,
                        fieldName: 'portraitPath',
                        maxLongEdge: MediaCompressService.avatarMaxLongEdge,
                      );
                      if (ref != null) setFormState(() => portraitPath = ref);
                    },
                  ),
                ),
                if (portraitPath != null)
                  IconButton(
                    tooltip: 'Bỏ ảnh',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => setFormState(() => portraitPath = null),
                  ),
              ],
            ),
            const SizedBox(height: HubSpacing.sm),
            HubRelationPicker(
              space: AppSpace.clan,
              initialValue: relation,
              labelText: 'Vai vế trong họ',
              onChanged: (v) => relation = v,
            ),
            const SizedBox(height: HubSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: birthYearCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Năm sinh'),
                  ),
                ),
                const SizedBox(width: HubSpacing.sm),
                Expanded(
                  child: HubDatePickerField(
                    label: 'Sinh nhật',
                    value: birthDateCtrl.text,
                    dayMonthOnly: true,
                    allowClear: true,
                    onChanged: (v) => setFormState(() => birthDateCtrl.text = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Số điện thoại'),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Cho cả họ thấy số điện thoại'),
              subtitle: const Text('Tắt thì chỉ người thân gần thấy'),
              value: shareContact,
              onChanged: (v) => setFormState(() => shareContact = v),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: birthPlaceCtrl,
              decoration: const InputDecoration(labelText: 'Nơi sinh (nếu biết)'),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubProvincePicker(
              value: province,
              label: 'Quê quán, nơi ở',
              includeLegacyProvinces: true,
              allowCustomText: true,
              onChanged: (v) => setFormState(() => province = v),
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: 'Quan hệ gia phả',
          children: [
            HubSelectField<String>(
              label: 'Bên nội / bên ngoại',
              sheetTitle: 'Chọn bên nội hay bên ngoại',
              value: selectedSide,
              options: const [
                HubSelectOption(
                  value: 'PATERNAL',
                  label: 'Bên nội (cây phụ hệ)',
                  icon: Icons.account_tree_rounded,
                  color: AppTheme.primaryAmberDark,
                ),
                HubSelectOption(
                  value: 'SELF',
                  label: 'Bản thân',
                  icon: Icons.person_pin_circle_rounded,
                  color: AppTheme.primaryEmeraldDark,
                ),
                HubSelectOption(
                  value: 'MATERNAL',
                  label: 'Bên ngoại (họ hàng mở rộng)',
                  subtitle: 'Kết nối qua Mạng lưới 360°',
                  icon: Icons.diversity_3_rounded,
                  color: AppTheme.accentIndigo,
                ),
                HubSelectOption(
                  value: 'SPOUSE',
                  label: 'Dâu / rể (vợ / chồng)',
                  icon: Icons.favorite_rounded,
                  color: AppTheme.loveRose,
                ),
              ],
              onChanged: (v) {
                if (v != null) setFormState(() => selectedSide = v);
              },
            ),
            if ((selectedSide == 'PATERNAL' || selectedSide == 'SELF') &&
                candidateParents.isNotEmpty) ...[
              const SizedBox(height: HubSpacing.sm),
              HubSelectField<String>(
                label: 'Con của',
                sheetTitle: 'Chọn Cha / Mẹ trên Gia phả',
                placeholder: 'Chọn cha',
                value: selectedParentId,
                allowClear: true,
                clearLabel: 'Không có (người đứng đầu)',
                enableSearch: true,
                searchHint: 'Tìm tên hoặc đời...',
                options: candidateParents
                    .map((m) => HubSelectOption<String>(
                          value: m.id,
                          label: m.name,
                          subtitle: '${m.relation} • Đời ${m.generation} • ${m.branch}',
                          group: 'Đời ${m.generation}',
                          icon: Icons.person_outline_rounded,
                        ))
                    .toList(),
                onChanged: (v) => setFormState(() {
                  selectedParentId = v;
                  motherId = null;
                  final p = v == null ? null : state.findMember(v);
                  if (p != null && branchChoice.isEmpty) {
                    branchChoice = p.branch.isNotEmpty && state.availableBranches.contains(p.branch) ? p.branch : '';
                  }
                }),
              ),
              if (selectedParentId != null && state.spousesOf(selectedParentId!).length > 1) ...[
                const SizedBox(height: HubSpacing.sm),
                HubSelectField<String>(
                  label: 'Con của bà / vợ',
                  sheetTitle: 'Chọn mẹ',
                  placeholder: 'Chưa rõ',
                  value: motherId,
                  allowClear: true,
                  clearLabel: 'Chưa rõ',
                  searchable: false,
                  options: [
                    for (final w in state.spousesOf(selectedParentId!))
                      HubSelectOption(value: w.id, label: w.name, icon: Icons.woman_rounded),
                  ],
                  onChanged: (v) => setFormState(() => motherId = v),
                ),
              ],
              if (selectedParentId != null) ...[
                const SizedBox(height: HubSpacing.sm),
                TextField(
                  controller: orderCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Con thứ mấy (1 là con trưởng)',
                    helperText: existing == null
                        ? 'Để trống thì xếp sau các con đã có.'
                        : 'Để trống thì xếp theo năm sinh.',
                  ),
                ),
              ],
              if (selectedParentId != null)
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Con nuôi'),
                  value: adopted,
                  onChanged: (v) => setFormState(() => adopted = v),
                ),
            ],
            const SizedBox(height: HubSpacing.sm),
            HubSelectField<String>(
              label: 'Vợ / Chồng (tuỳ chọn)',
              sheetTitle: 'Chọn Vợ / Chồng trên Gia phả',
              placeholder: '(Chưa liên kết)',
              value: selectedSpouseId,
              allowClear: true,
              clearLabel: 'Chưa liên kết',
              enableSearch: true,
              searchHint: 'Tìm tên người thân...',
              options: candidateSpouses
                  .map((m) => HubSelectOption<String>(
                        value: m.id,
                        label: m.name,
                        subtitle: '${m.relation} • ${m.branch}',
                        icon: Icons.favorite_border_rounded,
                      ))
                  .toList(),
              onChanged: (v) => setFormState(() => selectedSpouseId = v),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubSelectField<String>(
              label: 'Chi',
              sheetTitle: 'Chọn chi',
              placeholder: 'Theo chi của cha',
              value: branchChoice.isEmpty ? null : branchChoice,
              allowClear: true,
              clearLabel: 'Theo chi của cha',
              searchable: false,
              options: [
                for (final b in state.availableBranches.where((b) => b != 'Tất cả')) HubSelectOption(value: b, label: b),
                const HubSelectOption(value: '__new__', label: 'Chi khác (nhập tên)', icon: Icons.add_rounded),
              ],
              onChanged: (v) => setFormState(() => branchChoice = v ?? ''),
            ),
            if (branchChoice == '__new__') ...[
              const SizedBox(height: HubSpacing.sm),
              TextField(
                controller: branchCtrl,
                decoration: const InputDecoration(labelText: 'Tên chi mới, ví dụ "Chi 4"'),
              ),
            ],
            const SizedBox(height: HubSpacing.sm),
            HubChoiceChips<String>(
              label: 'Chức danh trong họ',
              value: clanTitle,
              options: [
                const HubSelectOption(value: '', label: 'Không có'),
                for (final t in clanTraditionalTitles)
                  HubSelectOption(value: t, label: t),
              ],
              onChanged: (v) => setFormState(() => clanTitle = v),
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: 'Tiểu sử, Ngày giỗ & Mộ phần',
          children: [
            TextField(
              controller: bioCtrl,
              minLines: 4,
              maxLines: 8,
              decoration: const InputDecoration(
                labelText: 'Tiểu sử',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: HubSpacing.xs),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Còn sống',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              value: isAlive,
              onChanged: (val) => setFormState(() => isAlive = val),
            ),
            if (!isAlive) ...[
              const SizedBox(height: HubSpacing.xs),
              HubLunarDateField(
                label: 'Ngày giỗ (âm lịch)',
                value: deathPick,
                lunarDayMonthOnly: true,
                onChanged: (v) => setFormState(() => deathPick = v),
              ),
              const SizedBox(height: HubSpacing.sm),
              TextField(
                controller: deathYearCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Năm mất (nếu biết)'),
              ),
              const Divider(height: 22),
              const Text(
                'MỘ PHẦN',
                style: TextStyle(
                  fontSize: HubFontSize.caption,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                  color: AppTheme.primaryEmeraldDark,
                ),
              ),
              const SizedBox(height: HubSpacing.xs),
              TextField(
                controller: burialPlaceCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nghĩa trang / Khu vực an táng',
                ),
              ),
              const SizedBox(height: HubSpacing.sm),
              TextField(
                controller: burialNoteCtrl,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Chỉ dẫn tìm mộ',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: HubSpacing.sm),
              TextField(
                controller: burialCoordsCtrl,
                decoration: const InputDecoration(
                  labelText: 'Vị trí trên bản đồ',
                ),
                onChanged: (v) {
                  final parsed = parseGoogleMapsCoords(v);
                  if (parsed != null) {
                    burialLat = parsed.lat;
                    burialLng = parsed.lng;
                  }
                },
              ),
              const SizedBox(height: HubSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      icon: fetchingBurialGps
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.my_location_rounded, size: 18),
                      label: hubButtonLabel('Lấy vị trí hiện tại'),
                      onPressed: fetchingBurialGps
                          ? null
                          : () async {
                              setFormState(() => fetchingBurialGps = true);
                              final loc = await LocationWeatherService
                                  .getCurrentPositionSafe(
                                requestPermissionIfNeeded: true,
                                timeout: const Duration(seconds: 5),
                              );
                              setFormState(() {
                                fetchingBurialGps = false;
                                if (loc != null) {
                                  burialLat = loc.lat;
                                  burialLng = loc.lng;
                                  burialCoordsCtrl.text =
                                      '${loc.lat.toStringAsFixed(6)}, ${loc.lng.toStringAsFixed(6)}';
                                }
                              });
                              if (loc == null && pageCtx.mounted) {
                                showHubSnackBar(pageCtx, 'Chưa lấy được vị trí. Dán đường dẫn Google Maps vào ô trên.');
                              }
                            },
                    ),
                  ),
                  const SizedBox(width: HubSpacing.xs),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.photo_camera_outlined, size: 18),
                      label: Text(burialPhotoPath != null
                          ? 'Đổi ảnh mộ'
                          : 'Ảnh bia mộ'),
                      onPressed: () async {
                        final ref = await MediaPickHelper.pickAndStageImage(
                          pageCtx,
                          state: appState,
                          source: ImageSource.gallery,
                          spaceScope: 'clan',
                          spaceId: appState?.cloudClanId,
                          category: 'genealogy',
                          recordId: targetMemberId,
                          fieldName: 'burialPhotoPath',
                          maxLongEdge: MediaCompressService.defaultMaxLongEdge,
                        );
                        if (ref != null) {
                          setFormState(() => burialPhotoPath = ref);
                        }
                      },
                    ),
                  ),
                ],
              ),
              if (burialPhotoPath != null) ...[
                const SizedBox(height: HubSpacing.xs),
                Row(
                  children: [
                    const Icon(Icons.check_circle_rounded,
                        size: 16, color: AppTheme.primaryEmeraldDark),
                    const SizedBox(width: HubSpacing.xs),
                    const Expanded(
                      child: Text(
                        'Đã thêm ảnh mộ',
                        style: TextStyle(
                          fontSize: HubFontSize.caption,
                          color: AppTheme.primaryEmeraldDark,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          setFormState(() => burialPhotoPath = null),
                      child: const Text('Bỏ ảnh'),
                    ),
                  ],
                ),
              ],
            ],
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = _resolveState(context);

    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final hasFilter = _searchQuery.trim().isNotEmpty ||
            _selectedBranch != 'Tất cả' ||
            _lifeFilter != 'all';
        final matched = hasFilter
            ? state
                .searchMembers(
                  query: _searchQuery,
                  branch: _selectedBranch,
                )
                .where(_passesLifeFilter)
                .toList()
            : null;
        final highlightIds = matched?.map((m) => m.id).toSet();
        _collapsed ??= state.defaultCollapsed();
        // Found people stay visible: their branches open.
        final shownCollapsed = {..._collapsed!};
        for (final m in matched ?? const <ClanMember>[]) {
          shownCollapsed.removeAll(state.ancestorsOf(m.id));
        }
        final currentBranch = state.availableBranches.contains(_selectedBranch)
            ? _selectedBranch
            : 'Tất cả';
        final selectedMember = _selectedMemberId == null
            ? null
            : state.findMember(_selectedMemberId!);

        return LayoutBuilder(
          builder: (context, constraints) {
            final availableWidth = constraints.hasBoundedWidth
                ? constraints.maxWidth
                : HubLayoutScope.availableWidthOf(context);
            final isWide = availableWidth >= HubBreakpoints.expanded;
            final canEdit =
                FamilyHubScope.maybeOf(context)?.canEditGenealogy ?? true;

            final segmentedBar = HubSegmentedBar<GenealogyViewMode>(
              value: _mode,
              onChanged: (next) => setState(() => _mode = next),
              items: const [
                (
                  value: GenealogyViewMode.patrilineal,
                  label: 'Cây phụ hệ',
                  icon: Icons.account_tree_rounded,
                ),
                (
                  value: GenealogyViewMode.egoCentric,
                  label: 'Mạng lưới 360°',
                  icon: Icons.hub_rounded,
                ),
              ],
            );

            final moreButton = IconButton.filledTonal(
              tooltip: 'Thêm lựa chọn',
              icon: const Icon(Icons.more_horiz_rounded),
              onPressed: () => _showTreeMenu(state),
            );

            final addButton = Material(
              color: AppTheme.primaryEmerald,
              borderRadius: HubRadius.smAll,
              child: InkWell(
                onTap: () async {
                  HubHaptics.light();
                  if (await _clanTreeFull()) return;
                  _showMemberEditorDialog(state);
                },
                borderRadius: HubRadius.smAll,
                child: const SizedBox(
                  width: 46,
                  height: 46,
                  child: Icon(
                    Icons.person_add_alt_1_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
            );

            final searchBox = Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: HubSpacing.sm),
              decoration: BoxDecoration(
                color: AppTheme.cardColor(context),
                borderRadius: HubRadius.smAll,
                border: Border.all(color: AppTheme.border(context)),
              ),
              child: Row(
                children: [
                  Icon(Icons.search_rounded,
                      size: 18, color: AppTheme.muted(context)),
                  const SizedBox(width: HubSpacing.xs),
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (v) => setState(() => _searchQuery = v),
                      onSubmitted: (_) {
                        if (matched != null && matched.isNotEmpty) {
                          _openMemberDetails(
                            state,
                            matched.first,
                            isWide: isWide,
                          );
                        }
                      },
                      decoration: InputDecoration(
                        filled: false,
                        border: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                        hintText: 'Tìm tên',
                        hintStyle: TextStyle(
                          fontFamily: AppTheme.fontFamily,
                          fontSize: HubFontSize.small,
                          color: AppTheme.muted(context),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );

            final branchDropdown = InkWell(
              borderRadius: HubRadius.smAll,
              onTap: () async {
                final picked = await showHubSelectSheet<String>(
                  context: context,
                  title: 'Lọc theo Chi / Cành họ',
                  selectedValue: currentBranch,
                  options: state.availableBranches
                      .map((b) => HubSelectOption<String>(
                            value: b,
                            label: b,
                            icon: Icons.account_tree_outlined,
                          ))
                      .toList(),
                );
                if (picked != null && picked.value != null) {
                  setState(() => _selectedBranch = picked.value!);
                }
              },
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: HubSpacing.sm),
                decoration: BoxDecoration(
                  color: AppTheme.cardColor(context),
                  borderRadius: HubRadius.smAll,
                  border: Border.all(color: AppTheme.border(context)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 160),
                      child: Text(
                        currentBranch,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: HubFontSize.caption,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.ink(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: HubSpacing.xxs),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: AppTheme.muted(context),
                    ),
                  ],
                ),
              ),
            );

            final filterButton = IconButton.filledTonal(
              tooltip: 'Lọc người',
              isSelected: _lifeFilter != 'all',
              icon: const Icon(Icons.filter_list_rounded),
              onPressed: () async {
                final picked = await showHubSelectSheet<String>(
                  context: context,
                  title: 'Lọc người',
                  selectedValue: _lifeFilter,
                  searchable: false,
                  options: const [
                    HubSelectOption(value: 'all', label: 'Tất cả'),
                    HubSelectOption(value: 'alive', label: 'Còn sống'),
                    HubSelectOption(value: 'dead', label: 'Đã khuất'),
                    HubSelectOption(
                        value: 'gio', label: 'Có giỗ trong tháng âm này'),
                  ],
                );
                if (picked?.value != null) {
                  setState(() => _lifeFilter = picked!.value!);
                }
              },
            );

            final List<Widget> toolbarRows;
            if (!isWide) {
              toolbarRows = [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    HubSpacing.md,
                    HubSpacing.xs,
                    HubSpacing.md,
                    HubSpacing.xs,
                  ),
                  child: Row(
                    children: [
                      Expanded(child: segmentedBar),
                      const SizedBox(width: HubSpacing.xs),
                      moreButton,
                      if (canEdit) ...[
                        const SizedBox(width: HubSpacing.xs),
                        addButton,
                      ],
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    HubSpacing.md,
                    0,
                    HubSpacing.md,
                    HubSpacing.xs,
                  ),
                  child: Row(
                    children: [
                      Expanded(child: searchBox),
                      const SizedBox(width: HubSpacing.xs),
                      branchDropdown,
                      const SizedBox(width: HubSpacing.xs),
                      filterButton,
                    ],
                  ),
                ),
              ];
            } else if (availableWidth >= 1060) {
              toolbarRows = [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    HubSpacing.md,
                    HubSpacing.xs,
                    HubSpacing.md,
                    HubSpacing.xs,
                  ),
                  child: Row(
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 320),
                        child: segmentedBar,
                      ),
                      const SizedBox(width: HubSpacing.sm),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 280),
                        child: searchBox,
                      ),
                      const SizedBox(width: HubSpacing.xs),
                      branchDropdown,
                      const SizedBox(width: HubSpacing.xs),
                      filterButton,
                      const Spacer(),
                      moreButton,
                      if (canEdit) ...[
                        const SizedBox(width: HubSpacing.xs),
                        addButton,
                      ],
                    ],
                  ),
                ),
              ];
            } else {
              toolbarRows = [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    HubSpacing.md,
                    HubSpacing.xs,
                    HubSpacing.md,
                    HubSpacing.xs,
                  ),
                  child: Row(
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 360),
                        child: segmentedBar,
                      ),
                      const Spacer(),
                      moreButton,
                      if (canEdit) ...[
                        const SizedBox(width: HubSpacing.xs),
                        addButton,
                      ],
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    HubSpacing.md,
                    0,
                    HubSpacing.md,
                    HubSpacing.xs,
                  ),
                  child: Row(
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 320),
                        child: searchBox,
                      ),
                      const SizedBox(width: HubSpacing.xs),
                      branchDropdown,
                      const SizedBox(width: HubSpacing.xs),
                      filterButton,
                    ],
                  ),
                ),
              ];
            }

            final canvasWidget = Padding(
              padding: const EdgeInsets.fromLTRB(
                HubSpacing.md,
                0,
                HubSpacing.md,
                HubSpacing.md,
              ),
              child: SoftSurfaceCard(
                padding: EdgeInsets.zero,
                color: AppTheme.subtleBg(context),
                child: Stack(
                  children: [
                    ClipRRect(
                      borderRadius: HubRadius.mdAll,
                      child: RepaintBoundary(
                        child: LayoutBuilder(
                          builder: (context, box) {
                            _lastCanvasSize = box.biggest;
                            _centerGraph(box.biggest);
                            return InteractiveViewer(
                              transformationController: _viewer,
                              boundaryMargin: const EdgeInsets.all(160),
                              minScale: 0.45,
                              maxScale: 2.8,
                              constrained: false,
                              child: KeyedSubtree(
                                key: _graphKey,
                                child: _mode == GenealogyViewMode.patrilineal
                                    ? PatrilinealTreeWidget(
                                        members: state.members,
                                        marriagesOf: state.marriagesOf,
                                        isAdopted: state.isAdopted,
                                        hideDivorced:
                                            FamilyHubScope.maybeOf(context)
                                                    ?.spaceSettings(
                                                        AppSpace.clan)
                                                    .hideFormerSpouses ??
                                                false,
                                        highlightedIds: highlightIds,
                                        selectedMemberId: isWide
                                            ? selectedMember?.id
                                            : null,
                                        collapsedIds: shownCollapsed,
                                        onToggleCollapse: (id) => setState(() {
                                          if (!_collapsed!.remove(id)) {
                                            _collapsed!.add(id);
                                          }
                                        }),
                                        largeText: widget.largeText,
                                        wideCards: isWide,
                                        onSelectMember: (m) =>
                                            _openMemberDetails(
                                          state,
                                          m,
                                          isWide: isWide,
                                        ),
                                      )
                                    : EgoNetworkGraphWidget(
                                        members: state.members,
                                        egoMemberId: state.egoMemberId,
                                        selectedMemberId: isWide
                                            ? selectedMember?.id
                                            : null,
                                        largeText: widget.largeText,
                                        wideCards: isWide,
                                        onSelectMember: (m) =>
                                            _openMemberDetails(
                                          state,
                                          m,
                                          isWide: isWide,
                                        ),
                                      ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    Positioned(
                      right: 12,
                      bottom: 12,
                      child: isWide
                          ? SoftSurfaceCard(
                              padding: const EdgeInsets.symmetric(
                                horizontal: HubSpacing.xxs,
                                vertical: 2,
                              ),
                              borderRadius: HubRadius.pillAll,
                              color: AppTheme.cardColor(context)
                                  .withValues(alpha: 0.92),
                              boxShadow: AppTheme.isDark(context)
                                  ? const []
                                  : AppTheme.softShadow,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'Thu nhỏ',
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.remove_rounded,
                                        size: 18),
                                    onPressed: () => _zoomBy(0.85),
                                  ),
                                  IconButton(
                                    tooltip: 'Đặt giữa',
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(
                                        Icons.center_focus_strong_rounded,
                                        size: 18),
                                    onPressed: _resetCenter,
                                  ),
                                  IconButton(
                                    tooltip: 'Phóng to',
                                    visualDensity: VisualDensity.compact,
                                    icon:
                                        const Icon(Icons.add_rounded, size: 18),
                                    onPressed: () => _zoomBy(1.2),
                                  ),
                                ],
                              ),
                            )
                          : Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: HubSpacing.sm,
                                vertical: HubSpacing.xxs,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.cardColor(context)
                                    .withValues(alpha: 0.92),
                                borderRadius: HubRadius.pillAll,
                                border:
                                    Border.all(color: AppTheme.border(context)),
                                boxShadow: AppTheme.isDark(context)
                                    ? const []
                                    : AppTheme.softShadow,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.pinch_rounded,
                                      size: 14, color: AppTheme.muted(context)),
                                  const SizedBox(width: HubSpacing.xxs),
                                  Text(
                                    'Chạm vào người để xem',
                                    style: TextStyle(
                                      fontSize: HubFontSize.caption,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.muted(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            );

            return HubEscShortcut(
              enabled: isWide && selectedMember != null,
              trapFocusScope: false,
              onEscape: () => setState(() => _selectedMemberId = null),
              child: Column(
                children: [
                  ...toolbarRows,
                  if (matched != null)
                    SizedBox(
                      height: 40,
                      child: matched.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: HubSpacing.md),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Text('Không có ai khớp.',
                                    style: TextStyle(
                                        fontSize: HubFontSize.small,
                                        color: AppTheme.muted(context))),
                              ),
                            )
                          : ListView.separated(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.fromLTRB(
                                  HubSpacing.md, 0, HubSpacing.md, HubSpacing.xs),
                              itemCount: matched.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(width: HubSpacing.xs),
                              itemBuilder: (_, i) => HubRowAction(
                                label:
                                    '${matched[i].name} · đời ${matched[i].generation}',
                                outlined: true,
                                onPressed: () => _openMemberDetails(
                                  state,
                                  matched[i],
                                  isWide: isWide,
                                ),
                              ),
                            ),
                    ),
                  Expanded(
                    child: isWide && selectedMember != null
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: canvasWidget),
                              const VerticalDivider(width: 1, thickness: 1),
                              HubEscShortcut(
                                enabled: true,
                                trapFocusScope: true,
                                onEscape: () =>
                                    setState(() => _selectedMemberId = null),
                                child: SizedBox(
                                  width: availableWidth >= HubBreakpoints.large
                                      ? 380.0
                                      : 360.0,
                                  child: Material(
                                    color: AppTheme.cardColor(context),
                                    child: Builder(
                                      builder: (panelCtx) => Column(
                                        children: [
                                          Padding(
                                            padding: const EdgeInsets.fromLTRB(
                                              HubSpacing.md,
                                              HubSpacing.sm,
                                              HubSpacing.xs,
                                              HubSpacing.sm,
                                            ),
                                            child: Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    'Chi tiết thành viên',
                                                    style: TextStyle(
                                                      fontSize:
                                                          HubFontSize.title,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: AppTheme.ink(
                                                          panelCtx),
                                                    ),
                                                  ),
                                                ),
                                                IconButton(
                                                  icon: const Icon(
                                                      Icons.close_rounded),
                                                  tooltip: 'Đóng',
                                                  onPressed: () => setState(() =>
                                                      _selectedMemberId = null),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const Divider(height: 1),
                                          Expanded(
                                            child: SingleChildScrollView(
                                              padding: const EdgeInsets.all(
                                                  HubSpacing.md),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children:
                                                    _buildMemberDetailsBody(
                                                  panelCtx,
                                                  state,
                                                  selectedMember,
                                                  embedded: true,
                                                  onClose: () => setState(() =>
                                                      _selectedMemberId = null),
                                                  onSelectRelative: (other) =>
                                                      setState(() =>
                                                          _selectedMemberId =
                                                              other.id),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : canvasWidget,
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

/// Button label kept on one line: with large text it shrinks to fit the
/// button instead of wrapping (senior mode asks for no wrapped labels).
Widget _fitLabel(String text) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(text, maxLines: 1, softWrap: false),
    );


/// Nút nhỏ dạng biểu tượng trên chữ, cho các thao tác xem nhanh ở chi tiết
/// một người (không chiếm cả hàng như nút thường).
class _PersonQuickAction extends StatelessWidget {
  const _PersonQuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.tooltip,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final child = Material(
      color: AppTheme.subtleBg(context),
      borderRadius: HubRadius.smAll,
      child: InkWell(
        borderRadius: HubRadius.smAll,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: HubSpacing.xxs, vertical: HubSpacing.xs),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 20, color: AppTheme.primaryEmeraldDark),
                const SizedBox(height: HubSpacing.xxs),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: HubFontSize.caption,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.ink(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Semantics(
      button: true,
      label: tooltip ?? label,
      excludeSemantics: true,
      child: tooltip == null ? child : Tooltip(message: tooltip!, child: child),
    );
  }
}
