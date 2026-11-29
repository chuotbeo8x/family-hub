import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/utils/lunar_calendar.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import '../../../core/widgets/hub_lunar_date_picker.dart';
import '../../members/presentation/member_profile_screen.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/member_picker.dart';
import '../data/genealogy_state.dart';
import '../widgets/ego_network_graph_widget.dart';
import 'branch_merge_screen.dart';
import 'kinship_lookup_screen.dart';
import 'tomb_journey_screen.dart';
import '../widgets/patrilineal_tree_widget.dart';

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
  late final GenealogyState _fallbackState = GenealogyState();
  final ImagePicker _picker = ImagePicker();
  // Pan/zoom of the graph; the 360° view opens centred on the middle person.
  final TransformationController _viewer = TransformationController();
  Object? _centeredFor;

  @override
  void dispose() {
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
    final canEdit = FamilyHubScope.maybeOf(context)?.canEditGenealogy ?? true;
    final act = await showHubActionSheet<String>(
      context: context,
      title: 'Gia phả',
      actions: [
        const HubSheetAction('kin', 'Tra cứu xưng hô', Icons.record_voice_over_outlined),
        const HubSheetAction('tomb', 'Hành trình tảo mộ', Icons.local_florist_outlined),
        if (canEdit) ...[
          const HubSheetAction('send', 'Gửi nhánh để ghép', Icons.ios_share_rounded),
          const HubSheetAction('merge', 'Ghép nhánh vào cây', Icons.call_merge_rounded),
        ],
      ],
    );
    if (act == null || !mounted) return;
    switch (act) {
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
              subtitle: const Text('Tắt thì chỉ người nhà gần thấy'),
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

  void _showMemberDetails(GenealogyState state, ClanMember member) {
    final appState = FamilyHubScope.maybeOf(context);
    final currentYear = DateTime.now().year;
    final computedSolar = member.computeSolarAnniversaryForYear(currentYear);
    final parent = member.parentId != null ? state.findMember(member.parentId!) : null;
    final spouse = member.spouseId != null ? state.findMember(member.spouseId!) : null;
    final children = state.childrenOf(member.id);
    final displayPhone = appState != null
        ? appState.maskPhone(member.phone)
        : member.phone;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(HubSpacing.lg, HubSpacing.md, HubSpacing.lg, HubSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const HubSheetHandle(),
                const SizedBox(height: HubSpacing.md),
                Row(
                  children: [
                    PersonMonogramAvatar(
                      name: member.name,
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
                            '${member.relation} • ${member.branch} • Đời ${member.generation}'
                            '${member.birthYear != null ? " • Sinh ${member.birthYear}" : ""}'
                            '${member.province.isNotEmpty ? " • ${member.province}" : ""}',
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
                          ? HubColors.success(context).tint
                          : HubColors.warning(context).tint,
                      textColor: member.isAlive
                          ? HubColors.success(context).onTint
                          : HubColors.warning(context).onTint,
                    ),
                  ],
                ),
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
                if (parent != null ||
                    spouse != null ||
                    children.isNotEmpty ||
                    state.marriagesOf(member.id).isNotEmpty) ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (parent != null)
                        StatusPill(
                          label: 'Con của: ${parent.name}',
                          backgroundColor: AppTheme.tintSky(ctx),
                          textColor: AppTheme.onTintSky(ctx),
                        ),
                      for (final mar in state.marriagesOf(member.id))
                        StatusPill(
                          label: mar.status.isEmpty
                              ? 'Vợ/Chồng: ${mar.person.name}'
                              : '${mar.person.name} (${marriageStatusLabels[mar.status]})',
                          backgroundColor: mar.status.isEmpty
                              ? AppTheme.tintRose(ctx)
                              : AppTheme.subtleBg(ctx),
                          textColor: mar.status.isEmpty
                              ? AppTheme.onTintRose(ctx)
                              : AppTheme.muted(ctx),
                        ),
                      if (state.isAdopted(member.id) && parent != null)
                        StatusPill(
                          label: 'Con nuôi',
                          backgroundColor: AppTheme.subtleBg(ctx),
                          textColor: AppTheme.inkSecondaryOf(ctx),
                        ),
                      if (children.isNotEmpty)
                        StatusPill(
                          label: 'Con: ${children.map((c) => c.name).join(", ")}',
                          backgroundColor: AppTheme.tintEmerald(ctx),
                          textColor: AppTheme.onTintEmerald(ctx),
                        ),
                    ],
                  ),
                  const SizedBox(height: HubSpacing.sm),
                ],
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
                            member.burialPhotoPath!.isNotEmpty &&
                            File(member.burialPhotoPath!).existsSync()) ...[
                          const SizedBox(height: HubSpacing.xs),
                          ClipRRect(
                            borderRadius: HubRadius.smAll,
                            child: Image.file(
                              File(member.burialPhotoPath!),
                              height: 150,
                              width: double.infinity,
                              fit: BoxFit.cover,
                            ),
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
                    'Số điện thoại chỉ người nhà gần thấy.',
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
                            Navigator.pop(ctx);
                            NativeActionsService.dialPhone(member.phone);
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: HubSpacing.sm),
                ],
                if (member.id != state.egoMemberId) ...[
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.record_voice_over_outlined, size: 18),
                      label: _fitLabel('Xưng hô với tôi'),
                      onPressed: () {
                        Navigator.pop(ctx);
                        openKinshipLookup(context, otherId: member.id);
                      },
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xs),
                ],
                if (appState?.canEditGenealogy ?? true) ...[
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.favorite_border_rounded, size: 18),
                      label: _fitLabel('Hôn nhân'),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _showMarriagesSheet(state, member);
                      },
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xs),
                ],
                if (member.isAlive && appState != null) ...[
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.person_outline_rounded, size: 18),
                      label: _fitLabel('Xem hồ sơ'),
                      onPressed: () {
                        Navigator.pop(ctx);
                        openMemberProfile(context, member.id);
                      },
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xs),
                ],
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    icon: const Icon(Icons.hub_rounded, size: 18),
                    label: _fitLabel('Đặt làm tâm Mạng lưới 360°'),
                    onPressed: () {
                      state.setEgoMember(member.id);
                      setState(() => _mode = GenealogyViewMode.egoCentric);
                      Navigator.pop(ctx);
                    },
                  ),
                ),
                // Not an admin: edit my own (and young children's) details,
                // or ask the admins for a structure change (DEC-006).
                if (appState != null && !appState.canEditGenealogy) ...[
                  const SizedBox(height: HubSpacing.xs),
                  Row(
                    children: [
                      if (appState.canSelfEditTreePerson(member.id)) ...[
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            label: _fitLabel('Sửa thông tin'),
                            onPressed: () {
                              Navigator.pop(ctx);
                              _showSelfEditForm(state, member);
                            },
                          ),
                        ),
                        const SizedBox(width: HubSpacing.xs),
                      ],
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.rate_review_outlined, size: 18),
                          label: _fitLabel('Đề nghị sửa'),
                          onPressed: () {
                            Navigator.pop(ctx);
                            _showChangeRequestForm(appState, member);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
                if (FamilyHubScope.maybeOf(context)?.canEditGenealogy ??
                    true) ...[
                  const SizedBox(height: HubSpacing.xs),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: _fitLabel('Sửa hồ sơ'),
                          onPressed: () {
                            Navigator.pop(ctx);
                            _showMemberEditorDialog(state, existing: member);
                          },
                        ),
                      ),
                      if (member.generation > 1 && member.side != 'SELF') ...[
                        const SizedBox(width: HubSpacing.xs),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: hubDangerOutlinedStyle(ctx),
                            icon: const Icon(Icons.delete_outline_rounded,
                                size: 18),
                            label: _fitLabel('Xóa'),
                            onPressed: () async {
                              final ok = await confirmDeleteDialog(
                                ctx,
                                title: 'Xóa hồ sơ thành viên?',
                                message:
                                    'Xoá "${member.name}" khỏi gia phả? Không hoàn tác được.',
                              );
                              if (!ok) return;
                              state.removeMember(member.id);
                              if (ctx.mounted) Navigator.pop(ctx);
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  void _showMemberEditorDialog(
    GenealogyState state, {
    ClanMember? existing,
  }) {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    String relation = existing?.relation ?? RelationPresets.clan.first;
    final branchCtrl = TextEditingController(text: existing?.branch ?? '');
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
                    SolarDate.fromDateTime(DateTime.now()))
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
        : (candidateParents.isNotEmpty ? candidateParents.last.id : null);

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
          : 'Chỉnh sửa hồ sơ phả hệ',
      saveLabel: 'Lưu hồ sơ',
      accentColor: AppTheme.primaryAmber,
      onSave: (pageCtx, setFormState) {
        if (nameCtrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, 'Nhập họ và tên thành viên.');
          return false;
        }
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
            id: 'm_${DateTime.now().millisecondsSinceEpoch}',
            name: nameCtrl.text.trim(),
            relation:
                relation.trim().isNotEmpty ? relation.trim() : 'Thành viên',
            branch: branchCtrl.text.trim().isNotEmpty
                ? branchCtrl.text.trim()
                : (parent?.branch ?? ''),
            generation: nextGen,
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
            branch: branchCtrl.text.trim().isNotEmpty
                ? branchCtrl.text.trim()
                : existing.branch,
            generation: nextGen,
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
              subtitle: const Text('Tắt thì chỉ người nhà gần thấy'),
              value: shareContact,
              onChanged: (v) => setFormState(() => shareContact = v),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubProvincePicker(
              value: province,
              label: 'Quê quán, nơi ở',
              onChanged: (v) => setFormState(() => province = v),
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: 'Quan hệ gia phả',
          children: [
            HubSelectField<String>(
              label: 'Nhánh họ hàng',
              sheetTitle: 'Chọn nhánh họ hàng',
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
                  label: 'Bản thân (Chủ hộ)',
                  icon: Icons.person_pin_circle_rounded,
                  color: AppTheme.primaryEmeraldDark,
                ),
                HubSelectOption(
                  value: 'MATERNAL',
                  label: 'Bên Ngoại (Họ hàng mở rộng)',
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
                placeholder: '(Không chọn / Đời Khởi Tổ)',
                value: selectedParentId,
                allowClear: true,
                clearLabel: 'Không chọn (Đời Khởi Tổ)',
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
                onChanged: (v) => setFormState(() => selectedParentId = v),
              ),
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
            TextField(
              controller: branchCtrl,
              decoration: const InputDecoration(labelText: 'Chi / Cành họ'),
            ),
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
                        try {
                          final xf = await _picker.pickImage(
                            source: ImageSource.gallery,
                            imageQuality: 85,
                          );
                          if (xf != null) {
                            setFormState(() => burialPhotoPath = xf.path);
                          }
                        } catch (_) {}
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
                      child: const Text('Gỡ ảnh'),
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
        final hasFilter =
            _searchQuery.trim().isNotEmpty || _selectedBranch != 'Tất cả';
        final matched = hasFilter
            ? state.searchMembers(
                query: _searchQuery,
                branch: _selectedBranch,
              )
            : null;
        final highlightIds = matched?.map((m) => m.id).toSet();
        final currentBranch = state.availableBranches.contains(_selectedBranch)
            ? _selectedBranch
            : 'Tất cả';

        return Column(
          children: [
            // Mode Switcher + Add Member
            Padding(
              padding: const EdgeInsets.fromLTRB(HubSpacing.md, HubSpacing.xs, HubSpacing.md, HubSpacing.xs),
              child: Row(
                children: [
                  Expanded(
                    child: HubSegmentedBar<GenealogyViewMode>(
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
                    ),
                  ),
                  const SizedBox(width: HubSpacing.xs),
                  IconButton.filledTonal(
                    tooltip: 'Thêm lựa chọn',
                    icon: const Icon(Icons.more_horiz_rounded),
                    onPressed: () => _showTreeMenu(state),
                  ),
                  if (FamilyHubScope.maybeOf(context)?.canEditGenealogy ??
                      true) ...[
                    const SizedBox(width: HubSpacing.xs),
                    Material(
                      color: AppTheme.primaryEmerald,
                      borderRadius: HubRadius.smAll,
                      child: InkWell(
                        onTap: () {
                          HubHaptics.light();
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
                    ),
                  ],
                ],
              ),
            ),

            // Search + Branch filter bar (custom HubSelect sheet)
            Padding(
              padding: const EdgeInsets.fromLTRB(HubSpacing.md, 0, HubSpacing.md, HubSpacing.xs),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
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
                              onChanged: (v) => setState(() => _searchQuery = v),
                              decoration: InputDecoration(
                                filled: false,
                                border: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                isDense: true,
                                contentPadding: EdgeInsets.zero,
                                hintText: 'Tìm tên',
                                hintStyle: TextStyle(fontFamily: AppTheme.fontFamily,
                                  fontSize: HubFontSize.small,
                                  color: AppTheme.muted(context),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: HubSpacing.xs),
                  InkWell(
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
                          Text(
                            currentBranch,
                            style: TextStyle(
                              fontSize: HubFontSize.caption,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.ink(context),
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
                  ),
                ],
              ),
            ),

            // Interactive Zoomable / Pannable Crisp Canvas
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(HubSpacing.md, 0, HubSpacing.md, HubSpacing.md),
                child: SoftSurfaceCard(
                  padding: EdgeInsets.zero,
                  color: AppTheme.subtleBg(context),
                  child: Stack(
                    children: [
                      ClipRRect(
                        borderRadius: HubRadius.mdAll,
                        child: RepaintBoundary(
                          child: LayoutBuilder(builder: (context, box) {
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
                                    hideDivorced: FamilyHubScope.maybeOf(context)
                                            ?.spaceSettings(AppSpace.clan)
                                            .hideFormerSpouses ??
                                        false,
                                    highlightedIds: highlightIds,
                                    largeText: widget.largeText,
                                    onSelectMember: (m) =>
                                        _showMemberDetails(state, m),
                                  )
                                : EgoNetworkGraphWidget(
                                    members: state.members,
                                    egoMemberId: state.egoMemberId,
                                    largeText: widget.largeText,
                                    onSelectMember: (m) =>
                                        _showMemberDetails(state, m),
                                  ),
                            ),
                          );
                          }),
                        ),
                      ),
                      Positioned(
                        right: 12,
                        bottom: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: HubSpacing.sm,
                            vertical: HubSpacing.xxs,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.cardColor(context)
                                .withValues(alpha: 0.92),
                            borderRadius: HubRadius.pillAll,
                            border: Border.all(color: AppTheme.border(context)),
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
              ),
            ),
          ],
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
