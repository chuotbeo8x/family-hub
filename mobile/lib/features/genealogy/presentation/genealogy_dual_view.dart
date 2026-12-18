import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/l10n/app_locale.dart';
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
  String _selectedBranch = GenealogyState.allBranches;

  /// 'all' | 'alive' | 'dead' | 'gio' (giỗ this lunar month).
  String _lifeFilter = 'all';

  /// Folded branches; null until first shown (then the default).
  Set<String>? _collapsed;
  late final GenealogyState _fallbackState = GenealogyState();
  // Pan/zoom of the graph; the 360° view opens centred on the middle person.
  final TransformationController _viewer = TransformationController();
  Object? _centeredFor;
  String? _selectedMemberId;
  String? _egoFocusId;
  Size? _lastCanvasSize;
  final TextEditingController _searchCtrl = TextEditingController();

  String? _effectiveEgoId(GenealogyState state, FamilyHubState? appState) {
    if (appState != null &&
        appState.myClanPersonId.isNotEmpty &&
        state.findMember(appState.myClanPersonId) != null) {
      return appState.myClanPersonId;
    }
    return state.egoMemberId;
  }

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
    final appState = FamilyHubScope.maybeOf(context);
    if (appState != null && !appState.canEditTreePerson(member.id)) return;
    final marriages = state.marriagesOf(member.id);
    final picked = await showHubActionSheet<String>(
      context: context,
      title: context.l10n.genealogyMarriagesOf(member.name),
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
        HubSheetAction('add', context.l10n.genealogyAddSpouse, Icons.add_rounded),
      ],
    );
    if (picked == null || !mounted) return;
    String? otherId;
    if (picked == 'add') {
      final candidates = state.members
          .where((m) =>
              m.id != member.id &&
              !marriages.any((x) => x.person.id == m.id) &&
              (appState == null ||
                  appState.canEditWholeTree ||
                  appState.canEditTreePerson(m.id)))
          .toList();
      if (candidates.isEmpty) return;
      otherId = await showHubActionSheet<String>(
        context: context,
        title: context.l10n.genealogyChooseSpouse,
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
      title: context.l10n.genealogyMarriageStatus,
      actions: [
        for (final e in marriageStatusLabels.entries)
          HubSheetAction(e.key.isEmpty ? 'married' : e.key, e.value,
              Icons.circle_outlined),
        if (picked != 'add')
          HubSheetAction('remove', context.l10n.genealogyUnlink, Icons.delete_outline_rounded,
              danger: true),
      ],
    );
    if (status == null) return;
    if (appState != null &&
        (!appState.canEditTreePerson(member.id) ||
            (!appState.canEditWholeTree &&
                !appState.canEditTreePerson(otherId)))) {
      return;
    }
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
      title: context.l10n.commonGenealogy,
      actions: [
        HubSheetAction('stats', context.l10n.genealogyStatsTitle, Icons.insights_rounded),
        HubSheetAction('fold', context.l10n.genealogyExpandAll, Icons.unfold_more_rounded),
        HubSheetAction('kin', context.l10n.genealogyKinshipTitle, Icons.record_voice_over_outlined),
        HubSheetAction('tomb', context.l10n.genealogyTombTitle, Icons.local_florist_outlined),
        HubSheetAction('excel', context.l10n.genealogyExportExcel, Icons.table_view_outlined),
        HubSheetAction('history', context.l10n.genealogyEditHistory, Icons.history_rounded),
        if (canEdit) ...[
          HubSheetAction('import', context.l10n.genealogyImportTitle, Icons.upload_file_rounded),
          HubSheetAction('send', context.l10n.genealogySendBranch, Icons.ios_share_rounded),
          HubSheetAction('merge', context.l10n.genealogyMergeIntoTree, Icons.call_merge_rounded),
        ],
      ],
    );
    if (act == null || !mounted) return;
    switch (act) {
      case 'stats':
        _showStats(state);
      case 'excel':
        await exportGenealogyToExcel(context, state,
            clanSide: _clanSide(context));
      case 'history':
        showTreeHistory(context, state);
      case 'import':
        openGenealogyImport(context, state, clanSide: _clanSide(context));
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

  String _clanSide(BuildContext context) =>
      FamilyHubScope.maybeOf(context)?.spaceSettings(AppSpace.clan).clanSide ??
      '';

  void _showStats(GenealogyState state) {
    final l10n = context.l10n;
    final clanSide = _clanSide(context);
    final st = state.stats(clanSide: clanSide);
    final branches = st.byBranch.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    showHubDetailSheet(
      context,
      icon: Icons.insights_rounded,
      accent: AppTheme.primaryAmber,
      title: l10n.genealogyStatsTitle,
      subtitle: '${l10n.genealogyGenerationCount(st.generations)} · ${l10n.commonPeopleCount(st.total)}',
      lines: [
        HubDetailLine(Icons.people_alt_outlined, l10n.commonAlive, l10n.commonPeopleCount(st.alive)),
        HubDetailLine(Icons.local_fire_department_outlined, l10n.commonPassedAway, l10n.commonPeopleCount(st.dead)),
        HubDetailLine(Icons.man_rounded, l10n.genealogyDinh, l10n.genealogyDinhValue(st.dinh)),
        for (final b in branches)
          HubDetailLine(
              Icons.account_tree_outlined,
              b.key,
              '${l10n.commonPeopleCount(b.value)} · ${l10n.genealogyDinhCount(state.dinhCount(branch: b.key, clanSide: clanSide))}'),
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
        return !m.isAlive &&
            m.deathLunarDay != null &&
            m.deathLunarMonth == l.month &&
            (!l.leap || m.deathLunarLeap);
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
      title: context.l10n.genealogyEditInfo,
      saveLabel: context.l10n.commonSave,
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
              decoration: InputDecoration(labelText: context.l10n.commonPhoneNumber),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(context.l10n.genealogySharePhone),
              subtitle: Text(context.l10n.genealogySharePhoneOff),
              value: share,
              onChanged: (v) => setFormState(() => share = v),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: bioCtrl,
              minLines: 3,
              maxLines: 6,
              decoration: InputDecoration(
                labelText: context.l10n.genealogyBiography,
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
      title: context.l10n.genealogyChangeRequestTitle,
      saveLabel: context.l10n.genealogyChangeRequestSend,
      onSave: (pageCtx, setFormState) {
        if (kind != 'remove' && noteCtrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, pageCtx.l10n.genealogyChangeRequestNeedNote);
          return false;
        }
        final req = appState.requestTreeChange(
          personId: member.id,
          kind: kind,
          note: noteCtrl.text,
        );
        if (req == null) {
          showHubSnackBar(pageCtx, pageCtx.l10n.commonNoPermission);
          return false;
        }
        showHubSnackBar(context, context.l10n.genealogyChangeRequestSent,
            icon: Icons.check_rounded);
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: member.name,
          children: [
            HubChoiceChips<String>(
              label: context.l10n.genealogyChangeRequestWhat,
              value: kind,
              options: [
                HubSelectOption(value: 'structure', label: context.l10n.genealogyChangeStructure),
                HubSelectOption(value: 'remove', label: context.l10n.genealogyChangeRemove),
                HubSelectOption(value: 'other', label: context.l10n.commonOther),
              ],
              onChanged: (v) => setFormState(() => kind = v),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: noteCtrl,
              minLines: 3,
              maxLines: 6,
              decoration: InputDecoration(
                labelText: context.l10n.genealogyChangeContent,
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
                if (state.isAdopted(k.id)) context.l10n.genealogyAdoptedShort,
                if (!k.isAlive) context.l10n.commonDeceased,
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
        context.l10n.genealogyFamily,
        style: TextStyle(fontSize: HubFontSize.caption, fontWeight: FontWeight.w700, color: AppTheme.muted(ctx)),
      ),
      if (father != null) line(adopted ? context.l10n.genealogyAdoptiveFather : context.l10n.genealogyFather, father),
      if (mother != null) line(context.l10n.genealogyMother, mother),
      for (var k = 0; k < marriages.length; k++)
        line(
          spouseOrdinal(k, marriages.length, female: marriages[k].person.isFemale, l10n: context.l10n),
          marriages[k].person,
          dot: marriages.length > 1 ? spouseColors(ctx, k).onTint : null,
          note: [
            if (marriages[k].status.isNotEmpty) marriageStatusLabels[marriages[k].status] ?? '',
            if (groups.any((g) => g.spouse?.id == marriages[k].person.id))
              context.l10n.genealogyChildCount(groups.firstWhere((g) => g.spouse?.id == marriages[k].person.id).kids.length),
          ].where((x) => x.isNotEmpty).join(' · '),
        ),
      if (kidCount > 0) ...[
        const SizedBox(height: HubSpacing.xs),
        Text(
          context.l10n.genealogyChildrenHeading(kidCount),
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
                        ? (member.isFemale ? context.l10n.genealogyNoFatherCount(g.kids.length) : context.l10n.genealogyNoMotherCount(g.kids.length))
                        : (g.spouse!.isFemale ? context.l10n.genealogyWithWife(g.spouse!.name, g.kids.length) : context.l10n.genealogyWithHusband(g.spouse!.name, g.kids.length)),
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
    final computedSolar = member.computeSolarAnniversaryForYear(
      currentYear,
      custom: appState?.anniversaryCustom ?? AnniversaryCustom.standard,
    );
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
                context.l10n.genealogyMemberDetails,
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
                    context.l10n.commonGeneration(member.generation),
                    if (member.birthYear != null || member.deathYear != null)
                      member.isAlive
                          ? context.l10n.genealogyBornYear('${member.birthYear}')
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
            label: member.isAlive ? context.l10n.commonAlive : context.l10n.commonPassedAway,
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
                      if (member.tabooName.isNotEmpty) context.l10n.genealogyTabooName(member.tabooName),
                      if (member.courtesyName.isNotEmpty) context.l10n.genealogyCourtesyName(member.courtesyName),
                      if (member.birthPlace.isNotEmpty) context.l10n.genealogyBornIn(member.birthPlace),
                    ].join(' · '),
                    style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.muted(ctx)),
                  ),
                ],
                if (member.traditionalTitle.isNotEmpty) ...[
                  const SizedBox(height: HubSpacing.xs),
                  StatusPill(
                    label: clanTraditionalTitleLabel(member.traditionalTitle, ctx.l10n),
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
                if (!member.isAlive && member.deathLunarLabel != null) ...[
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
                                context.l10n.genealogyLunarAnniversaryLine(member.deathLunarLabel ?? ''),
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: HubFontSize.small,
                                  color: AppTheme.ink(ctx),
                                ),
                              ),
                              Text(
                                context.l10n.genealogySolarYearLine(currentYear, computedSolar ?? context.l10n.commonCalculating),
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
                                  Text(
                                    context.l10n.genealogyGraveHeading,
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
                                        : context.l10n.genealogyGraveLocationSaved,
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
                                label: _fitLabel(context.l10n.commonDirections),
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
                                label: _fitLabel(context.l10n.genealogyShareLocation),
                                onPressed: () async {
                                  final parts = [
                                    context.l10n.genealogyGraveShareTitle(member.name, member.relation),
                                    if (member.burialPlace.isNotEmpty)
                                      context.l10n.genealogyGraveSharePlace(member.burialPlace),
                                    if (member.burialNote.isNotEmpty)
                                      context.l10n.genealogyGraveShareNote(member.burialNote),
                                    if (member.burialMapsUrl.isNotEmpty)
                                      context.l10n.genealogyGraveShareMap(member.burialMapsUrl),
                                  ];
                                  await NativeActionsService.shareTextContent(
                                    text: parts.join('\n'),
                                    subject: context.l10n.genealogyGraveShareSubject(member.name),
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
                    context.l10n.genealogyPhoneCloseOnly,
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
                          label: _fitLabel(context.l10n.commonCall),
                          onPressed: () {
                            if (!embedded) onClose();
                            if (!PlatformCapabilities.canCallPhoneDirect) {
                              if (mounted) {
                                showHubSnackBar(
                                  context,
                                  PlatformCapabilities.directCallPhoneNotice(
                                    member.name,
                                    displayPhone,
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
        HubSheetAction('marriage', context.l10n.genealogyMarriage, Icons.favorite_border_rounded),
      if (canInvite)
        HubSheetAction('invite', context.l10n.genealogyInviteToApp, Icons.person_add_alt_1_rounded),
      if (appState != null && !canEdit)
        HubSheetAction('request', context.l10n.genealogySuggestFix, Icons.rate_review_outlined),
      if (canDelete)
        HubSheetAction('delete', context.l10n.genealogyRemoveFromTree, Icons.delete_outline_rounded,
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
            title: context.l10n.genealogyRemoveTitle,
            message: context.l10n.genealogyRemoveMessage(member.name),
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
      final clanSide = _clanSide(context);
      final kind = await showHubActionSheet<String>(
        context: ctx,
        title: context.l10n.genealogyAddNextTo(member.name),
        actions: [
          if (GenealogyState.isPrimaryTreeSide(member.side, clanSide) ||
              member.side == 'SPOUSE')
            HubSheetAction('child', context.l10n.genealogyAddChild, Icons.child_care_rounded),
          HubSheetAction('spouse', member.isFemale ? context.l10n.genealogyAddHusband : context.l10n.genealogyAddWife,
              Icons.favorite_border_rounded),
          if (member.parentId == null && member.side != 'SPOUSE')
            HubSheetAction('parent', context.l10n.genealogyAddFather, Icons.elderly_rounded),
        ],
      );
      if (kind == null) return;
      if (await _clanTreeFull()) return;
      close();
      _showQuickAdd(state, member, kind);
    }

    final quick = <Widget>[
      if (member.id != _effectiveEgoId(state, appState))
        _PersonQuickAction(
          icon: Icons.record_voice_over_outlined,
          label: context.l10n.genealogyKinshipShort,
          onTap: () {
            close();
            openKinshipLookup(context, otherId: member.id);
          },
        ),
      if (member.isAlive && appState != null)
        _PersonQuickAction(
          icon: Icons.person_outline_rounded,
          label: context.l10n.genealogyProfile,
          onTap: () {
            close();
            openMemberProfile(context, member.id);
          },
        ),
      _PersonQuickAction(
        icon: Icons.hub_rounded,
        label: context.l10n.genealogyCenter360,
        tooltip: context.l10n.genealogyCenter360Tip,
        onTap: () {
          setState(() {
            _egoFocusId = member.id;
            _mode = GenealogyViewMode.egoCentric;
            _centeredFor = null;
          });
          close();
        },
      ),
      if (more.isNotEmpty)
        _PersonQuickAction(
          icon: Icons.more_horiz_rounded,
          label: context.l10n.commonMore,
          tooltip: context.l10n.commonMoreActions,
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
                label: _fitLabel(context.l10n.genealogyAddPerson),
                onPressed: openAddPerson,
              ),
            ),
            const SizedBox(width: HubSpacing.xs),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: _fitLabel(context.l10n.commonEditProfile),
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
            label: _fitLabel(context.l10n.genealogyEditInfo),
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
    final clanSide = _clanSide(context);
    final nameCtrl = TextEditingController();
    final yearCtrl = TextEditingController();
    var gender = '';
    var alive = kind != 'parent';
    final wives = from.side == 'SPOUSE'
        ? const <ClanMember>[]
        : state.spousesOf(from.id);
    String? motherId = from.side == 'SPOUSE'
        ? (from.isFemale ? from.id : null)
        : (wives.length == 1 ? wives.first.id : null);
    final title = switch (kind) {
      'child' => context.l10n.genealogyAddChildOf(from.name),
      'spouse' => from.isFemale ? context.l10n.genealogyAddHusbandOf(from.name) : context.l10n.genealogyAddWifeOf(from.name),
      _ => context.l10n.genealogyAddFatherOf(from.name),
    };
    openFullScreenForm(
      context: context,
      title: title,
      saveLabel: context.l10n.commonAdd,
      accentColor: AppTheme.primaryAmber,
      onSave: (pageCtx, _) {
        if (nameCtrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, context.l10n.genealogyEnterFullName);
          return false;
        }
        final lines = nameCtrl.text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
        if (kind == 'child' && lines.length > 1) {
          final added = state.addChildrenFromLines(
            from,
            lines,
            motherId: motherId,
            defaultGender: gender,
            clanSide: clanSide,
          );
          showHubSnackBar(pageCtx, context.l10n.genealogyAddedChildren(added));
          return added > 0;
        }
        if (kind == 'child' && gender.isEmpty) {
          showHubSnackBar(pageCtx, context.l10n.genealogyPickSonOrDaughter);
          return false;
        }
        final year = int.tryParse(yearCtrl.text.trim());
        final r = switch (kind) {
          'child' => state.addChildOf(
              from,
              name: nameCtrl.text,
              gender: gender,
              motherId: motherId,
              birthYear: year,
              isAlive: alive,
              clanSide: clanSide,
            ),
          'spouse' => state.addSpouseOf(from, name: nameCtrl.text, birthYear: year, isAlive: alive),
          _ => state.addParentOf(from, name: nameCtrl.text, birthYear: year, isAlive: alive),
        };
        showHubSnackBar(pageCtx, r.valid ? context.l10n.genealogyAdded(nameCtrl.text.trim()) : context.l10n.genealogyAddFailed('${r.error}'));
        return r.valid;
      },
      builder: (pageCtx, setForm) => [
        HubFormSection(
          title: switch (kind) {
            'child' => '${context.l10n.commonGeneration(from.generation + 1)}${from.branch.isNotEmpty ? ' · ${from.branch}' : ''}',
            'spouse' => context.l10n.commonGeneration(from.generation),
            _ => context.l10n.commonGeneration(from.generation > 1 ? from.generation - 1 : 1),
          },
          children: [
            TextField(
              controller: nameCtrl,
              textCapitalization: TextCapitalization.words,
              minLines: 1,
              maxLines: kind == 'child' ? 8 : 1,
              decoration: InputDecoration(
                labelText: context.l10n.genealogyFullName,
                helperText: kind == 'child'
                    ? context.l10n.genealogyManyChildrenHint
                    : null,
                helperMaxLines: 3,
              ),
            ),
            if (kind == 'child') ...[
              const SizedBox(height: HubSpacing.sm),
              HubChoiceChips<String>(
                label: '',
                value: gender,
                options: [
                  HubSelectOption(value: 'male', label: context.l10n.genealogySon),
                  HubSelectOption(value: 'female', label: context.l10n.genealogyDaughter),
                ],
                onChanged: (v) => setForm(() => gender = v),
              ),
              if (wives.length > 1) ...[
                const SizedBox(height: HubSpacing.sm),
                HubSelectField<String>(
                  label: context.l10n.genealogyChildOfWife,
                  sheetTitle: context.l10n.genealogyChooseMother,
                  placeholder: context.l10n.commonUnknown,
                  value: motherId,
                  allowClear: true,
                  clearLabel: context.l10n.commonUnknown,
                  searchable: false,
                  options: [for (final w in wives) HubSelectOption(value: w.id, label: w.name)],
                  onChanged: (v) => setForm(() => motherId = v),
                ),
              ],
              const SizedBox(height: HubSpacing.xs),
              Text(
                context.l10n.genealogyBirthOrderNote(state.nextBirthOrder(from.id)),
                style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(pageCtx)),
              ),
            ],
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: yearCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: context.l10n.genealogyBirthYearIfKnown),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(context.l10n.commonAlive),
              value: alive,
              onChanged: (v) => setForm(() => alive = v),
            ),
            Text(
              context.l10n.genealogyAddMoreLater,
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
    final canEditTitle = appState?.canAssignRoles(AppSpace.clan) ?? true;
    final lockedBranch = (appState != null &&
            appState.isClanCloudBound &&
            !appState.canEditWholeTree)
        ? appState.authAccount.cloudClanBranchKey.trim()
        : '';
    final canEditBranch = lockedBranch.isEmpty;
    final targetMemberId = existing?.id ?? state.nextMemberId();
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    String relation = existing?.relation ?? RelationPresets.clan.first;
    final presetParent = parentId == null ? null : state.findMember(parentId);
    final branchCtrl = TextEditingController(
      text: lockedBranch.isNotEmpty
          ? lockedBranch
          : (existing?.branch ?? presetParent?.branch ?? ''),
    );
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

    final clanSide = _clanSide(context);
    final candidateParents = state
        .treeMembersForSide(clanSide)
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

    String selectedSide =
        existing?.side ?? GenealogyState.primarySideFor(clanSide);
    bool isAlive = existing?.isAlive ?? true;
    String? duplicateWarning;

    openFullScreenForm(
      context: context,
      title: existing == null
          ? context.l10n.genealogyAddMemberTitle
          : context.l10n.genealogyEditMemberTitle,
      saveLabel: context.l10n.genealogySaveProfile,
      accentColor: AppTheme.primaryAmber,
      onSave: (pageCtx, setFormState) {
        if (nameCtrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, context.l10n.genealogyEnterMemberName);
          return false;
        }
        if (gender.isEmpty) {
          showHubSnackBar(pageCtx, context.l10n.genealogyPickGender);
          return false;
        }
        final branchValue = !canEditBranch
            ? lockedBranch
            : (branchChoice == '__new__'
                ? branchCtrl.text.trim()
                : branchChoice);
        final order = int.tryParse(orderCtrl.text.trim());
        final deathYear = !isAlive ? int.tryParse(deathYearCtrl.text.trim()) : null;
        final effectiveParentId =
            GenealogyState.isPrimaryTreeSide(selectedSide, clanSide)
                ? selectedParentId
                : null;
        final mother = effectiveParentId == null ? null : motherId;
        final parent = effectiveParentId != null
            ? state.findMember(effectiveParentId)
            : null;
        final effectiveTitle =
            canEditTitle ? clanTitle : (existing?.traditionalTitle ?? '');
        final nextGen = parent != null
            ? parent.generation + 1
            : (existing?.generation ?? 1);
        final dDay = !isAlive ? deathPick?.lunar.day : null;
        final dMonth = !isAlive ? deathPick?.lunar.month : null;
        final isLeapMonth = !isAlive && (deathPick?.lunar.leap ?? false);
        final deathStr = (!isAlive && dDay != null && dMonth != null)
            ? '${dDay.toString().padLeft(2, '0')}/${dMonth.toString().padLeft(2, '0')}${isLeapMonth ? " nhuận" : ""} Âm' // l10n-ignore: saved value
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
                relation.trim().isNotEmpty ? relation.trim() : 'Thành viên', // l10n-ignore: saved value
            branch: branchValue.isNotEmpty ? branchValue : (parent?.branch ?? ''),
            generation: nextGen,
            gender: gender,
            motherId: mother,
            birthOrder: order ??
                (effectiveParentId == null
                    ? null
                    : state.nextBirthOrder(effectiveParentId)),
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
            traditionalTitle: effectiveTitle,
            deathAnniversaryLunar: deathStr,
            burialPlace: !isAlive ? burialPlaceCtrl.text.trim() : '',
            burialNote: !isAlive ? burialNoteCtrl.text.trim() : '',
            burialLat: finalBurialLat,
            burialLng: finalBurialLng,
            burialPhotoPath: !isAlive ? burialPhotoPath : null,
            phone: phoneCtrl.text.trim(),
            shareContactWithClan: shareContact,
            biography: bioCtrl.text.trim(),
            parentId: effectiveParentId,
            spouseId: selectedSpouseId,
            side: selectedSide,
          );
          result = state.addMember(newMember);
        } else {
          final updated = existing.copyWith(
            name: nameCtrl.text.trim(),
            relation:
                relation.trim().isNotEmpty ? relation.trim() : existing.relation,
            branch: !canEditBranch
                ? lockedBranch
                : (branchValue.isNotEmpty ? branchValue : existing.branch),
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
            traditionalTitle: effectiveTitle,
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
            parentId: effectiveParentId,
            clearParent: effectiveParentId == null,
            spouseId: selectedSpouseId,
            clearSpouse: selectedSpouseId == null,
            side: selectedSide,
          );
          result = state.updateMember(updated);
        }
        if (result.valid) {
          final id = targetMemberId;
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
                  ? context.l10n.genealogyProfileSaved(nameCtrl.text.trim())
                  : '${result.error}',
            ),
          ),
        );
        return result.valid;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: context.l10n.genealogyPersonalInfo,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: InputDecoration(labelText: context.l10n.genealogyFullName),
              onChanged: (_) {
                final yr = int.tryParse(birthYearCtrl.text.trim());
                final dups = state.findPotentialDuplicates(
                  name: nameCtrl.text,
                  branch: !canEditBranch
                      ? lockedBranch
                      : (branchChoice == '__new__'
                          ? branchCtrl.text
                          : branchChoice),
                  birthYear: yr,
                  excludeId: existing?.id,
                );
                setFormState(() {
                  duplicateWarning = dups.isNotEmpty
                      ? context.l10n.genealogyDuplicateWarning(dups.first.name, dups.first.branch)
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
              label: context.l10n.commonGender,
              value: gender,
              options: [
                HubSelectOption(value: 'male', label: context.l10n.commonMale),
                HubSelectOption(value: 'female', label: context.l10n.commonFemale),
              ],
              onChanged: (v) => setFormState(() => gender = v),
            ),
            const SizedBox(height: HubSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: tabooCtrl,
                    decoration: InputDecoration(labelText: context.l10n.genealogyTabooNameIfAny),
                  ),
                ),
                const SizedBox(width: HubSpacing.sm),
                Expanded(
                  child: TextField(
                    controller: courtesyCtrl,
                    decoration: InputDecoration(labelText: context.l10n.genealogyCourtesyNameField),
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
                    label: hubButtonLabel(portraitPath == null ? context.l10n.genealogyAddPortrait : context.l10n.genealogyChangePortrait),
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
                    tooltip: context.l10n.commonRemovePhoto,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => setFormState(() => portraitPath = null),
                  ),
              ],
            ),
            const SizedBox(height: HubSpacing.sm),
            HubRelationPicker(
              space: AppSpace.clan,
              initialValue: relation,
              labelText: context.l10n.genealogyClanRole,
              onChanged: (v) => relation = v,
            ),
            const SizedBox(height: HubSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: birthYearCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: context.l10n.genealogyBirthYear),
                  ),
                ),
                const SizedBox(width: HubSpacing.sm),
                Expanded(
                  child: HubDatePickerField(
                    label: context.l10n.genealogyBirthday,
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
              decoration: InputDecoration(labelText: context.l10n.commonPhoneNumber),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(context.l10n.genealogySharePhone),
              subtitle: Text(context.l10n.genealogySharePhoneOff),
              value: shareContact,
              onChanged: (v) => setFormState(() => shareContact = v),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: birthPlaceCtrl,
              decoration: InputDecoration(labelText: context.l10n.genealogyBirthPlaceIfKnown),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubProvincePicker(
              value: province,
              label: context.l10n.genealogyHometown,
              includeLegacyProvinces: true,
              allowCustomText: true,
              onChanged: (v) => setFormState(() => province = v),
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: context.l10n.genealogyTreeRelation,
          children: [
            HubSelectField<String>(
              label: context.l10n.genealogySide,
              sheetTitle: context.l10n.genealogyChooseSide,
              value: selectedSide,
              options: [
                HubSelectOption(
                  value: 'PATERNAL',
                  label: context.l10n.genealogySidePaternal,
                  icon: Icons.account_tree_rounded,
                  color: AppTheme.primaryAmberDark,
                ),
                HubSelectOption(
                  value: 'SELF',
                  label: context.l10n.genealogySideSelf,
                  icon: Icons.person_pin_circle_rounded,
                  color: AppTheme.primaryEmeraldDark,
                ),
                HubSelectOption(
                  value: 'MATERNAL',
                  label: context.l10n.genealogySideMaternal,
                  subtitle: context.l10n.genealogySideMaternalHint,
                  icon: Icons.diversity_3_rounded,
                  color: AppTheme.accentIndigo,
                ),
                HubSelectOption(
                  value: 'SPOUSE',
                  label: context.l10n.genealogySideSpouse,
                  icon: Icons.favorite_rounded,
                  color: AppTheme.loveRose,
                ),
              ],
              onChanged: (v) {
                if (v != null) setFormState(() => selectedSide = v);
              },
            ),
            if (GenealogyState.isPrimaryTreeSide(selectedSide, clanSide) &&
                candidateParents.isNotEmpty) ...[
              const SizedBox(height: HubSpacing.sm),
              HubSelectField<String>(
                label: context.l10n.genealogyChildOf,
                sheetTitle: context.l10n.genealogyChooseParent,
                placeholder: context.l10n.genealogyChooseFather,
                value: selectedParentId,
                allowClear: true,
                clearLabel: context.l10n.genealogyNoParentRoot,
                enableSearch: true,
                searchHint: context.l10n.genealogySearchNameOrGeneration,
                options: candidateParents
                    .map((m) => HubSelectOption<String>(
                          value: m.id,
                          label: m.name,
                          subtitle: '${m.relation} • ${context.l10n.commonGeneration(m.generation)} • ${m.branch}',
                          group: context.l10n.commonGeneration(m.generation),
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
                  label: context.l10n.genealogyChildOfWife,
                  sheetTitle: context.l10n.genealogyChooseMother,
                  placeholder: context.l10n.commonUnknown,
                  value: motherId,
                  allowClear: true,
                  clearLabel: context.l10n.commonUnknown,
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
                    labelText: context.l10n.genealogyBirthOrder,
                    helperText: existing == null
                        ? context.l10n.genealogyBirthOrderEmptyNew
                        : context.l10n.genealogyBirthOrderEmptyEdit,
                  ),
                ),
              ],
              if (selectedParentId != null)
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(context.l10n.genealogyAdopted),
                  value: adopted,
                  onChanged: (v) => setFormState(() => adopted = v),
                ),
            ],
            const SizedBox(height: HubSpacing.sm),
            HubSelectField<String>(
              label: context.l10n.genealogySpouseOptional,
              sheetTitle: context.l10n.genealogyChooseSpouseOnTree,
              placeholder: context.l10n.genealogyNotLinkedParen,
              value: selectedSpouseId,
              allowClear: true,
              clearLabel: context.l10n.genealogyNotLinked,
              enableSearch: true,
              searchHint: context.l10n.genealogySearchRelative,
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
              label: context.l10n.genealogyBranch,
              sheetTitle: context.l10n.genealogyChooseBranch,
              placeholder: context.l10n.genealogyFatherBranch,
              value: branchChoice.isEmpty ? null : branchChoice,
              enabled: canEditBranch,
              allowClear: canEditBranch,
              clearLabel: context.l10n.genealogyFatherBranch,
              searchable: false,
              options: [
                for (final b in state.availableBranches.where((b) => b != GenealogyState.allBranches)) HubSelectOption(value: b, label: b),
                HubSelectOption(value: '__new__', label: context.l10n.genealogyOtherBranch, icon: Icons.add_rounded),
              ],
              onChanged: (v) => setFormState(() => branchChoice = v ?? ''),
            ),
            if (canEditBranch && branchChoice == '__new__') ...[
              const SizedBox(height: HubSpacing.sm),
              TextField(
                controller: branchCtrl,
                decoration: InputDecoration(labelText: context.l10n.genealogyNewBranchName),
              ),
            ],
            if (canEditTitle) ...[
              const SizedBox(height: HubSpacing.sm),
              HubChoiceChips<String>(
                label: context.l10n.genealogyTraditionalTitle,
                value: clanTitle,
                options: [
                  HubSelectOption(value: '', label: context.l10n.commonNone),
                  for (final t in clanTraditionalTitles)
                    HubSelectOption(value: t, label: clanTraditionalTitleLabel(t, context.l10n)),
                ],
                onChanged: (v) => setFormState(() => clanTitle = v),
              ),
            ],
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: context.l10n.genealogyBioSection,
          children: [
            TextField(
              controller: bioCtrl,
              minLines: 4,
              maxLines: 8,
              decoration: InputDecoration(
                labelText: context.l10n.genealogyBiography,
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: HubSpacing.xs),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                context.l10n.commonAlive,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              value: isAlive,
              onChanged: (val) => setFormState(() => isAlive = val),
            ),
            if (!isAlive) ...[
              const SizedBox(height: HubSpacing.xs),
              HubLunarDateField(
                label: context.l10n.genealogyAnniversaryLunarField,
                value: deathPick,
                lunarDayMonthOnly: true,
                onChanged: (v) => setFormState(() => deathPick = v),
              ),
              const SizedBox(height: HubSpacing.sm),
              TextField(
                controller: deathYearCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: context.l10n.genealogyDeathYearIfKnown),
              ),
              const Divider(height: 22),
              Text(
                context.l10n.genealogyGraveSectionHeading,
                style: const TextStyle(
                  fontSize: HubFontSize.caption,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                  color: AppTheme.primaryEmeraldDark,
                ),
              ),
              const SizedBox(height: HubSpacing.xs),
              TextField(
                controller: burialPlaceCtrl,
                decoration: InputDecoration(
                  labelText: context.l10n.genealogyCemetery,
                ),
              ),
              const SizedBox(height: HubSpacing.sm),
              TextField(
                controller: burialNoteCtrl,
                minLines: 2,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: context.l10n.genealogyGraveDirections,
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: HubSpacing.sm),
              TextField(
                controller: burialCoordsCtrl,
                decoration: InputDecoration(
                  labelText: context.l10n.genealogyMapLocation,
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
                      label: hubButtonLabel(context.l10n.genealogyUseCurrentLocation),
                      onPressed: fetchingBurialGps
                          ? null
                          : () async {
                              setFormState(() => fetchingBurialGps = true);
                              final loc = await LocationWeatherService
                                  .getCurrentPositionSafe(
                                requestPermissionIfNeeded: true,
                                timeout: const Duration(seconds: 5),
                              );
                              if (!pageCtx.mounted) return;
                              setFormState(() {
                                fetchingBurialGps = false;
                                if (loc != null) {
                                  burialLat = loc.lat;
                                  burialLng = loc.lng;
                                  burialCoordsCtrl.text =
                                      '${loc.lat.toStringAsFixed(6)}, ${loc.lng.toStringAsFixed(6)}';
                                }
                              });
                              if (loc == null) {
                                showHubSnackBar(pageCtx, pageCtx.l10n.genealogyLocationFailed);
                              }
                            },
                    ),
                  ),
                  const SizedBox(width: HubSpacing.xs),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.photo_camera_outlined, size: 18),
                      label: Text(burialPhotoPath != null
                          ? context.l10n.genealogyChangeGravePhoto
                          : context.l10n.genealogyGravePhoto),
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
                        if (ref != null && pageCtx.mounted) {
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
                    Expanded(
                      child: Text(
                        context.l10n.genealogyGravePhotoAdded,
                        style: const TextStyle(
                          fontSize: HubFontSize.caption,
                          color: AppTheme.primaryEmeraldDark,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          setFormState(() => burialPhotoPath = null),
                      child: Text(context.l10n.commonRemovePhoto),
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
            _selectedBranch != GenealogyState.allBranches ||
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
        final appState = FamilyHubScope.maybeOf(context);
        final clanSide = _clanSide(context);
        final highlightIds = matched?.map((m) => m.id).toSet();
        _collapsed ??= state.defaultCollapsed(clanSide: clanSide);
        // Found people stay visible: their branches open.
        final shownCollapsed = {..._collapsed!};
        for (final m in matched ?? const <ClanMember>[]) {
          shownCollapsed.removeAll(state.ancestorsOf(m.id));
        }
        final currentBranch = state.availableBranches.contains(_selectedBranch)
            ? _selectedBranch
            : GenealogyState.allBranches;
        final selectedMember = _selectedMemberId == null
            ? null
            : state.findMember(_selectedMemberId!);
        final syncableAppState = (appState != null &&
                !appState.isExploreMode &&
                identical(appState.genealogy, state))
            ? appState
            : null;
        final missingCount =
            syncableAppState?.missingClanTreeMembersCount ?? 0;

        return LayoutBuilder(
          builder: (context, constraints) {
            final availableWidth = constraints.hasBoundedWidth
                ? constraints.maxWidth
                : HubLayoutScope.availableWidthOf(context);
            final isWide = availableWidth >= HubBreakpoints.expanded;
            final canEdit = appState?.canEditGenealogy ?? true;

            Widget? emptyTreeAction;
            if (canEdit) {
              if (missingCount > 0 && syncableAppState != null) {
                emptyTreeAction = Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FilledButton.icon(
                      icon: const Icon(Icons.sync_rounded, size: 18),
                      label: Text(
                        context.l10n.genealogySyncClanMembersAction(
                          missingCount,
                        ),
                      ),
                      onPressed: () async {
                        if (await _clanTreeFull()) return;
                        if (!context.mounted) return;
                        final added = syncableAppState
                            .syncMissingClanMembersToGenealogy();
                        setState(() => _collapsed = null);
                        if (added > 0) {
                          showHubSnackBar(
                            context,
                            context.l10n.genealogySyncedClanMembers(added),
                          );
                        }
                      },
                    ),
                    const SizedBox(height: HubSpacing.xs),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                      label: Text(context.l10n.genealogyAddMemberTitle),
                      onPressed: () async {
                        if (await _clanTreeFull()) return;
                        if (!context.mounted) return;
                        _showMemberEditorDialog(state);
                      },
                    ),
                  ],
                );
              } else {
                emptyTreeAction = FilledButton.icon(
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                  label: Text(context.l10n.genealogyAddMemberTitle),
                  onPressed: () async {
                    if (await _clanTreeFull()) return;
                    if (!context.mounted) return;
                    _showMemberEditorDialog(state);
                  },
                );
              }
            }

            final segmentedBar = HubSegmentedBar<GenealogyViewMode>(
              value: _mode,
              onChanged: (next) => setState(() => _mode = next),
              items: [
                (
                  value: GenealogyViewMode.patrilineal,
                  label: context.l10n.genealogyPatrilinealTree,
                  icon: Icons.account_tree_rounded,
                ),
                (
                  value: GenealogyViewMode.egoCentric,
                  label: context.l10n.genealogyNetwork360,
                  icon: Icons.hub_rounded,
                ),
              ],
            );

            final moreButton = IconButton.filledTonal(
              tooltip: context.l10n.commonMoreOptions,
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
                        hintText: context.l10n.commonSearchName,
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
                  title: context.l10n.genealogyFilterBranch,
                  selectedValue: currentBranch,
                  options: state.availableBranches
                      .map((b) => HubSelectOption<String>(
                            value: b,
                            label: b == GenealogyState.allBranches ? context.l10n.commonAll : b,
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
                        currentBranch == GenealogyState.allBranches ? context.l10n.commonAll : currentBranch,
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
              tooltip: context.l10n.genealogyFilterPeople,
              isSelected: _lifeFilter != 'all',
              icon: const Icon(Icons.filter_list_rounded),
              onPressed: () async {
                final picked = await showHubSelectSheet<String>(
                  context: context,
                  title: context.l10n.genealogyFilterPeople,
                  selectedValue: _lifeFilter,
                  searchable: false,
                  options: [
                    HubSelectOption(value: 'all', label: context.l10n.commonAll),
                    HubSelectOption(value: 'alive', label: context.l10n.commonAlive),
                    HubSelectOption(value: 'dead', label: context.l10n.commonPassedAway),
                    HubSelectOption(
                        value: 'gio', label: context.l10n.genealogyFilterAnniversaryThisMonth),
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
                                        clanSide: clanSide,
                                        emptyAction: emptyTreeAction,
                                        marriagesOf: state.marriagesLookup(),
                                        isAdopted: state.adoptedLookup(),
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
                                        egoMemberId: (_egoFocusId != null &&
                                                state.findMember(
                                                        _egoFocusId!) !=
                                                    null)
                                            ? _egoFocusId
                                            : _effectiveEgoId(state, appState),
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
                                    tooltip: context.l10n.commonZoomOut,
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.remove_rounded,
                                        size: 18),
                                    onPressed: () => _zoomBy(0.85),
                                  ),
                                  IconButton(
                                    tooltip: context.l10n.commonRecenter,
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(
                                        Icons.center_focus_strong_rounded,
                                        size: 18),
                                    onPressed: _resetCenter,
                                  ),
                                  IconButton(
                                    tooltip: context.l10n.commonZoomIn,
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
                                    context.l10n.genealogyTapPersonHint,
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
                                child: Text(context.l10n.genealogyNoMatch,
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
                                    context.l10n.genealogyNameGeneration(matched[i].name, matched[i].generation),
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
                                                    context.l10n.genealogyMemberDetails,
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
                                                  tooltip: context.l10n.commonClose,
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
