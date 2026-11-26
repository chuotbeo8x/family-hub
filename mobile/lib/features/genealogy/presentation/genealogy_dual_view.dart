import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/member_picker.dart';
import '../data/genealogy_state.dart';
import '../widgets/ego_network_graph_widget.dart';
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

  GenealogyState _resolveState(BuildContext context) {
    if (widget.state != null) return widget.state!;
    return FamilyHubScope.maybeOf(context)?.genealogy ?? _fallbackState;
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
            padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(100),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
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
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            member.name,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${member.relation} • ${member.branch} • Đời ${member.generation}'
                            '${member.birthYear != null ? " • Sinh ${member.birthYear}" : ""}'
                            '${member.province.isNotEmpty ? " • ${member.province}" : ""}',
                            style: const TextStyle(
                              color: AppTheme.inkMuted,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    StatusPill(
                      label: member.isAlive ? 'Còn sống' : 'Đã khuất',
                      backgroundColor: member.isAlive
                          ? const Color(0xFFD1FAE5)
                          : const Color(0xFFFEF3C7),
                      textColor: member.isAlive
                          ? AppTheme.primaryEmeraldDark
                          : AppTheme.primaryAmberDark,
                    ),
                  ],
                ),
                const Divider(height: 26, color: AppTheme.borderNeutral),
                if (member.biography.isNotEmpty) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppTheme.subtleBg(ctx),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      member.biography,
                      style: const TextStyle(fontSize: 13.5, height: 1.5),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (parent != null || spouse != null || children.isNotEmpty) ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (parent != null)
                        StatusPill(
                          label: 'Con của: ${parent.name}',
                          backgroundColor: const Color(0xFFE0F2FE),
                          textColor: const Color(0xFF0369A1),
                        ),
                      if (spouse != null)
                        StatusPill(
                          label: 'Vợ/Chồng: ${spouse.name}',
                          backgroundColor: const Color(0xFFFFE4E6),
                          textColor: AppTheme.loveRoseDark,
                        ),
                      if (children.isNotEmpty)
                        StatusPill(
                          label: 'Con: ${children.map((c) => c.name).join(", ")}',
                          backgroundColor: const Color(0xFFD1FAE5),
                          textColor: AppTheme.primaryEmeraldDark,
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                if (!member.isAlive && member.deathAnniversaryLunar != null) ...[
                  SoftSurfaceCard(
                    padding: const EdgeInsets.all(14),
                    color: const Color(0xFFFFFBEB),
                    boxShadow: const [],
                    child: Row(
                      children: [
                        const SoftIconBadge(
                          icon: Icons.local_fire_department_rounded,
                          color: AppTheme.primaryAmber,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Ngày giỗ Âm lịch: ${member.deathAnniversaryLunar}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                  color: AppTheme.inkPrimary,
                                ),
                              ),
                              Text(
                                'Dương lịch $currentYear: ${computedSolar ?? "Đang tính"}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppTheme.primaryAmberDark,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (!member.isAlive && member.hasBurialInfo) ...[
                  SoftSurfaceCard(
                    padding: const EdgeInsets.all(14),
                    color: AppTheme.isDark(ctx)
                        ? const Color(0xFF0F2924)
                        : const Color(0xFFF0FDF8),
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
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'MỘ PHẦN & NƠI AN NGHỈ',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.6,
                                      color: AppTheme.primaryEmeraldDark,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    member.burialPlace.isNotEmpty
                                        ? member.burialPlace
                                        : 'Đã lưu tọa độ GPS mộ phần',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14.5,
                                      color: AppTheme.ink(ctx),
                                    ),
                                  ),
                                  if (member.burialNote.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      member.burialNote,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: AppTheme.muted(ctx),
                                        height: 1.4,
                                      ),
                                    ),
                                  ],
                                  if (member.hasBurialCoords) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      'GPS: ${member.burialLat!.toStringAsFixed(5)}, ${member.burialLng!.toStringAsFixed(5)}',
                                      style: const TextStyle(
                                        fontSize: 11.5,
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
                          const SizedBox(height: 10),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.file(
                              File(member.burialPhotoPath!),
                              height: 150,
                              width: double.infinity,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppTheme.primaryEmerald,
                                  minimumSize: const Size(0, 42),
                                ),
                                icon: const Icon(Icons.directions_rounded,
                                    size: 18),
                                label: const Text('Chỉ đường'),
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
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 42),
                                ),
                                icon: const Icon(Icons.share_location_rounded,
                                    size: 18),
                                label: const Text('Chia sẻ vị trí'),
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
                  const SizedBox(height: 12),
                ],
                if (member.isAlive && member.phone.isNotEmpty) ...[
                  SoftSurfaceCard(
                    padding: const EdgeInsets.all(14),
                    color: AppTheme.subtleBg(ctx),
                    boxShadow: const [],
                    child: Row(
                      children: [
                        const SoftIconBadge(
                          icon: Icons.phone_rounded,
                          color: AppTheme.primaryEmerald,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            displayPhone,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(48, 42),
                          ),
                          icon: const Icon(Icons.call_rounded, size: 17),
                          label: const Text('Gọi'),
                          onPressed: () {
                            Navigator.pop(ctx);
                            NativeActionsService.dialPhone(member.phone);
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    icon: const Icon(Icons.hub_rounded, size: 18),
                    label: const Text('Đặt làm tâm Mạng Lưới 360° (Ego)'),
                    onPressed: () {
                      state.setEgoMember(member.id);
                      setState(() => _mode = GenealogyViewMode.egoCentric);
                      Navigator.pop(ctx);
                    },
                  ),
                ),
                if (FamilyHubScope.maybeOf(context)?.canEditGenealogy ??
                    true) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: const Text('Sửa hồ sơ'),
                          onPressed: () {
                            Navigator.pop(ctx);
                            _showMemberEditorDialog(state, existing: member);
                          },
                        ),
                      ),
                      if (member.generation > 1 && member.side != 'SELF') ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppTheme.loveRose,
                            ),
                            icon: const Icon(Icons.delete_outline_rounded,
                                size: 18),
                            label: const Text('Xóa'),
                            onPressed: () async {
                              final ok = await confirmDeleteDialog(
                                ctx,
                                title: 'Xóa hồ sơ thành viên?',
                                message:
                                    'Xóa "${member.name}" khỏi Cây Gia Phả? Hành động này không thể hoàn tác.',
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
    final branchCtrl =
        TextEditingController(text: existing?.branch ?? 'Chi 2 (Thứ)');
    final birthYearCtrl = TextEditingController(
      text: existing?.birthYear != null ? '${existing!.birthYear}' : '',
    );
    final birthDateCtrl = TextEditingController(text: existing?.birthDate ?? '');
    String province = existing?.province ?? '';
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final bioCtrl = TextEditingController(text: existing?.biography ?? '');
    final lunarDayCtrl = TextEditingController(
      text: existing?.deathLunarDay != null ? '${existing!.deathLunarDay}' : '15',
    );
    final lunarMonthCtrl = TextEditingController(
      text: existing?.deathLunarMonth != null
          ? '${existing!.deathLunarMonth}'
          : '8',
    );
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
    bool isLeapMonth = existing?.deathLunarLeap ?? false;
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
          ScaffoldMessenger.of(pageCtx).showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Vui lòng nhập họ và tên thành viên.'),
            ),
          );
          return false;
        }
        final parent = selectedParentId != null
            ? state.findMember(selectedParentId!)
            : null;
        final nextGen = parent != null
            ? parent.generation + 1
            : (existing?.generation ?? 1);
        final dDay = !isAlive ? int.tryParse(lunarDayCtrl.text.trim()) : null;
        final dMonth =
            !isAlive ? int.tryParse(lunarMonthCtrl.text.trim()) : null;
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
                : 'Chi 2 (Thứ)',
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
            deathAnniversaryLunar: deathStr,
            burialPlace: !isAlive ? burialPlaceCtrl.text.trim() : '',
            burialNote: !isAlive ? burialNoteCtrl.text.trim() : '',
            burialLat: finalBurialLat,
            burialLng: finalBurialLng,
            burialPhotoPath: !isAlive ? burialPhotoPath : null,
            phone: phoneCtrl.text.trim(),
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
            biography: bioCtrl.text.trim(),
            parentId: selectedParentId,
            clearParent: selectedParentId == null,
            spouseId: selectedSpouseId,
            clearSpouse: selectedSpouseId == null,
            side: selectedSide,
          );
          result = state.updateMember(updated);
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: result.valid
                ? AppTheme.primaryEmeraldDark
                : AppTheme.loveRose,
            content: Text(
              result.valid
                  ? 'Đã lưu hồ sơ ${nameCtrl.text.trim()}!'
                  : 'Lỗi quan hệ phả hệ: ${result.error}',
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
              decoration: const InputDecoration(labelText: 'Họ và tên *'),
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
                      ? 'Phát hiện hồ sơ có thể trùng: ${dups.first.name} (${dups.first.branch}). Đề xuất kiểm tra trước khi tạo mới.'
                      : null;
                });
              },
            ),
            if (duplicateWarning != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  duplicateWarning!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppTheme.primaryAmberDark,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            HubRelationPicker(
              space: AppSpace.clan,
              initialValue: relation,
              labelText: 'Vai vế trong họ *',
              onChanged: (v) => relation = v,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: birthYearCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Năm sinh'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: birthDateCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Sinh nhật (dd/mm)',
                      hintText: 'VD: 15/08',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Số điện thoại'),
            ),
            const SizedBox(height: 14),
            HubProvincePicker(
              value: province,
              label: 'Tỉnh / Thành phố đang sống hoặc quê quán',
              onChanged: (v) => setFormState(() => province = v),
            ),
          ],
        ),
        const SizedBox(height: 16),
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
                  label: 'Bên Nội (Cây Phụ Hệ)',
                  subtitle: 'Hiển thị trực tiếp trên sơ đồ chính của dòng họ',
                  icon: Icons.account_tree_rounded,
                  color: AppTheme.primaryAmberDark,
                ),
                HubSelectOption(
                  value: 'SELF',
                  label: 'Bản thân (Chủ hộ)',
                  subtitle: 'Điểm gốc mặc định của Mạng lưới 360°',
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
                  label: 'Dâu / Rể (Vợ / Chồng)',
                  subtitle: 'Liên kết hôn phối với thành viên trong họ',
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
              const SizedBox(height: 14),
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
            ],
            const SizedBox(height: 14),
            HubSelectField<String>(
              label: 'Vợ / Chồng (tùy chọn)',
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
            const SizedBox(height: 14),
            TextField(
              controller: branchCtrl,
              decoration: const InputDecoration(labelText: 'Chi / Cành họ'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        HubFormSection(
          title: 'Tiểu sử, Ngày giỗ & Mộ phần',
          children: [
            TextField(
              controller: bioCtrl,
              minLines: 4,
              maxLines: 8,
              decoration: const InputDecoration(
                labelText: 'Tiểu sử / Công đức / Ghi chú gia sử',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 8),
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
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: lunarDayCtrl,
                      keyboardType: TextInputType.number,
                      decoration:
                          const InputDecoration(labelText: 'Ngày giỗ Âm'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: lunarMonthCtrl,
                      keyboardType: TextInputType.number,
                      decoration:
                          const InputDecoration(labelText: 'Tháng giỗ Âm'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Tháng nhuận Âm lịch'),
                value: isLeapMonth,
                onChanged: (v) =>
                    setFormState(() => isLeapMonth = v ?? false),
              ),
              const Divider(height: 22),
              const Text(
                'MỘ PHẦN & CHỈ ĐƯỜNG TẢO MỘ',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                  color: AppTheme.primaryEmeraldDark,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: burialPlaceCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nghĩa trang / Khu vực an táng',
                  hintText: 'VD: Nghĩa trang nhân dân thôn Đông, Hải Dương',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: burialNoteCtrl,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Chỉ dẫn chi tiết vị trí mộ (hàng, lô, vật mốc...)',
                  hintText: 'VD: Khu A, hàng 3 từ cổng vào, bên cạnh cây đa',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: burialCoordsCtrl,
                decoration: const InputDecoration(
                  labelText: 'Tọa độ GPS hoặc dán link Google Maps',
                  hintText: 'VD: 20.9373, 106.3146 hoặc link maps.google.com',
                ),
                onChanged: (v) {
                  final parsed = parseGoogleMapsCoords(v);
                  if (parsed != null) {
                    burialLat = parsed.lat;
                    burialLng = parsed.lng;
                  }
                },
              ),
              const SizedBox(height: 10),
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
                      label: const Text('Lấy GPS hiện tại'),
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
                                ScaffoldMessenger.of(pageCtx).showSnackBar(
                                  const SnackBar(
                                    behavior: SnackBarBehavior.floating,
                                    content: Text(
                                      'Không lấy được GPS lúc này. Bạn có thể dán link Google Maps hoặc tọa độ trực tiếp.',
                                    ),
                                  ),
                                );
                              }
                            },
                    ),
                  ),
                  const SizedBox(width: 8),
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
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Icon(Icons.check_circle_rounded,
                        size: 16, color: AppTheme.primaryEmeraldDark),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text(
                        'Đã đính kèm ảnh nhận diện mộ phần',
                        style: TextStyle(
                          fontSize: 12.5,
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
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceSubtle,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          _ModePill(
                            label: 'Cây Phụ Hệ',
                            icon: Icons.account_tree_rounded,
                            active: _mode == GenealogyViewMode.patrilineal,
                            onTap: () => setState(
                              () => _mode = GenealogyViewMode.patrilineal,
                            ),
                          ),
                          _ModePill(
                            label: 'Mạng Lưới 360°',
                            icon: Icons.hub_rounded,
                            active: _mode == GenealogyViewMode.egoCentric,
                            onTap: () => setState(
                              () => _mode = GenealogyViewMode.egoCentric,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (FamilyHubScope.maybeOf(context)?.canEditGenealogy ??
                      true) ...[
                    const SizedBox(width: 10),
                    Material(
                      color: AppTheme.inkPrimary,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        onTap: () => _showMemberEditorDialog(state),
                        borderRadius: BorderRadius.circular(14),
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
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 40,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: AppTheme.cardColor(context),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: const Color(0xFF0F172A).withValues(alpha: 0.08),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.search_rounded,
                              size: 18, color: AppTheme.inkMuted),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              onChanged: (v) => setState(() => _searchQuery = v),
                              decoration: const InputDecoration(
                                filled: false,
                                border: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                isDense: true,
                                contentPadding: EdgeInsets.zero,
                                hintText: 'Tìm tên, vai vế (không dấu OK)...',
                                hintStyle: TextStyle(
                                  fontSize: 13,
                                  color: AppTheme.inkMuted,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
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
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: AppTheme.cardColor(context),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: const Color(0xFF0F172A).withValues(alpha: 0.08),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            currentBranch,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.ink(context),
                            ),
                          ),
                          const SizedBox(width: 4),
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
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: SoftSurfaceCard(
                  padding: EdgeInsets.zero,
                  color: const Color(0xFFF8FAFC),
                  child: Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: InteractiveViewer(
                          boundaryMargin: const EdgeInsets.all(160),
                          minScale: 0.45,
                          maxScale: 2.8,
                          constrained: false,
                          child: _mode == GenealogyViewMode.patrilineal
                              ? PatrilinealTreeWidget(
                                  members: state.members,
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
                      ),
                      Positioned(
                        right: 12,
                        bottom: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(100),
                            boxShadow: AppTheme.softShadow,
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.pinch_rounded,
                                  size: 14, color: AppTheme.inkMuted),
                              SizedBox(width: 4),
                              Text(
                                'Vuốt / Chụm • Chạm thẻ xem chi tiết',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.inkMuted,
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

class _ModePill extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  const _ModePill({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
            boxShadow: active ? AppTheme.softShadow : const [],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: active ? AppTheme.inkPrimary : AppTheme.inkMuted,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                    color: active ? AppTheme.inkPrimary : AppTheme.inkMuted,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
