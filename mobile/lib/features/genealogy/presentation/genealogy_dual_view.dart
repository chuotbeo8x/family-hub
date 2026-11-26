import 'package:flutter/material.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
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
  late final GenealogyState _fallbackState = GenealogyState();

  GenealogyState _resolveState(BuildContext context) {
    if (widget.state != null) return widget.state!;
    return FamilyHubScope.maybeOf(context)?.genealogy ?? _fallbackState;
  }

  void _showMemberDetails(GenealogyState state, ClanMember member) {
    final currentYear = DateTime.now().year;
    final computedSolar = member.computeSolarAnniversaryForYear(currentYear);

    showModalBottomSheet(
      context: context,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD6D3CD),
                      borderRadius: BorderRadius.circular(100),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    PersonMonogramAvatar(
                      name: member.name,
                      size: 54,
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
                            '${member.relation} • ${member.branch} • Đời ${member.generation}',
                            style: const TextStyle(
                              color: AppTheme.inkMuted,
                              fontSize: 13.5,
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
                const Divider(height: 28, color: AppTheme.borderNeutral),
                if (!member.isAlive && member.deathAnniversaryLunar != null)
                  SoftSurfaceCard(
                    padding: const EdgeInsets.all(14),
                    color: const Color(0xFFFFFCF4),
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
                                ),
                              ),
                              Text(
                                'Dương lịch $currentYear (Hồ Ngọc Đức): ${computedSolar ?? "Đang tính"}',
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
                if (member.isAlive && member.phone.isNotEmpty)
                  SoftSurfaceCard(
                    padding: const EdgeInsets.all(14),
                    color: AppTheme.warmIvoryBg,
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
                            member.phone,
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
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                behavior: SnackBarBehavior.floating,
                                content: Text(
                                  'Đang gọi ${member.name} (${member.phone})...',
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                if (member.generation > 1 && member.side != 'SELF')
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      icon: const Icon(Icons.delete_outline_rounded,
                          color: AppTheme.loveRose),
                      label: const Text(
                        'Xóa khỏi phả hệ',
                        style: TextStyle(color: AppTheme.loveRose),
                      ),
                      onPressed: () {
                        state.removeMember(member.id);
                        Navigator.pop(ctx);
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showAddMemberDialog(GenealogyState state) {
    final nameCtrl = TextEditingController();
    final relationCtrl = TextEditingController();
    final branchCtrl = TextEditingController(text: 'Chi 2 (Thứ)');
    final birthYearCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final lunarDayCtrl = TextEditingController(text: '15');
    final lunarMonthCtrl = TextEditingController(text: '8');
    String? selectedParentId = state.patrilinealMembers.isNotEmpty
        ? state.patrilinealMembers.last.id
        : null;
    String selectedSide = 'PATERNAL';
    bool isAlive = true;
    bool isLeapMonth = false;
    String? duplicateWarning;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDlgState) {
            return AlertDialog(
              title: const Text('Thêm Thành Viên Phả Hệ'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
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
                        );
                        setDlgState(() {
                          duplicateWarning = dups.isNotEmpty
                              ? 'Phát hiện hồ sơ có thể trùng: ${dups.first.name} (${dups.first.branch}). Đề xuất gửi Ban Trị Sự gộp (merge).'
                              : null;
                        });
                      },
                    ),
                    if (duplicateWarning != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          duplicateWarning!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.primaryAmberDark,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    TextField(
                      controller: relationCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Vai vế (vd: Con trai, Cháu gái)',
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: selectedSide,
                      decoration: const InputDecoration(labelText: 'Nhánh họ hàng'),
                      items: const [
                        DropdownMenuItem(
                            value: 'PATERNAL', child: Text('Bên Nội (Cây Phụ Hệ)')),
                        DropdownMenuItem(
                            value: 'MATERNAL',
                            child: Text('Bên Ngoại (Mạng lưới 360°)')),
                        DropdownMenuItem(
                            value: 'SPOUSE', child: Text('Dâu / Rể (Vợ / Chồng)')),
                      ],
                      onChanged: (v) {
                        if (v != null) setDlgState(() => selectedSide = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    if (selectedSide == 'PATERNAL' &&
                        state.patrilinealMembers.isNotEmpty)
                      DropdownButtonFormField<String>(
                        initialValue: selectedParentId,
                        decoration: const InputDecoration(labelText: 'Con của'),
                        items: state.patrilinealMembers
                            .map((m) => DropdownMenuItem(
                                  value: m.id,
                                  child: Text('${m.name} (Đời ${m.generation})'),
                                ))
                            .toList(),
                        onChanged: (v) => setDlgState(() => selectedParentId = v),
                      ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: branchCtrl,
                      decoration: const InputDecoration(labelText: 'Chi họ'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: birthYearCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Năm sinh'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: phoneCtrl,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(labelText: 'Số ĐT'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Còn sống'),
                      value: isAlive,
                      onChanged: (val) => setDlgState(() => isAlive = val),
                    ),
                    if (!isAlive) ...[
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
                          const SizedBox(width: 10),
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
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Tháng nhuận Âm lịch'),
                        value: isLeapMonth,
                        onChanged: (v) => setDlgState(() => isLeapMonth = v ?? false),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Hủy'),
                ),
                FilledButton(
                  onPressed: () {
                    if (nameCtrl.text.trim().isEmpty) return;
                    final parent =
                        selectedSide == 'PATERNAL' && selectedParentId != null
                            ? state.findMember(selectedParentId!)
                            : null;
                    final nextGen = parent != null ? parent.generation + 1 : 3;
                    final dDay =
                        !isAlive ? int.tryParse(lunarDayCtrl.text.trim()) : null;
                    final dMonth =
                        !isAlive ? int.tryParse(lunarMonthCtrl.text.trim()) : null;

                    final newMember = ClanMember(
                      id: 'm_${DateTime.now().millisecondsSinceEpoch}',
                      name: nameCtrl.text.trim(),
                      relation: relationCtrl.text.trim().isNotEmpty
                          ? relationCtrl.text.trim()
                          : 'Thành viên',
                      branch: branchCtrl.text.trim().isNotEmpty
                          ? branchCtrl.text.trim()
                          : 'Chi 2 (Thứ)',
                      generation: nextGen,
                      birthYear: int.tryParse(birthYearCtrl.text.trim()),
                      isAlive: isAlive,
                      deathLunarDay: dDay,
                      deathLunarMonth: dMonth,
                      deathLunarLeap: isLeapMonth,
                      deathAnniversaryLunar: (dDay != null && dMonth != null)
                          ? '${dDay.toString().padLeft(2, '0')}/${dMonth.toString().padLeft(2, '0')}${isLeapMonth ? " nhuận" : ""} Âm'
                          : null,
                      phone: phoneCtrl.text.trim(),
                      parentId: selectedSide == 'PATERNAL' ? selectedParentId : null,
                      side: selectedSide,
                    );

                    final result = state.addMember(newMember);
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        behavior: SnackBarBehavior.floating,
                        backgroundColor:
                            result.valid ? AppTheme.primaryEmeraldDark : AppTheme.loveRose,
                        content: Text(
                          result.valid
                              ? 'Đã thêm ${newMember.name} vào phả hệ (Đời $nextGen)!'
                              : 'Lỗi quan hệ: ${result.error}',
                        ),
                      ),
                    );
                  },
                  child: const Text('Lưu'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = _resolveState(context);

    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        return Column(
          children: [
            // Sleek Pill Switcher + Add Member button
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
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
                  const SizedBox(width: 10),
                  Material(
                    color: AppTheme.primaryEmeraldDark,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      onTap: () => _showAddMemberDialog(state),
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
              ),
            ),

            // Interactive Zoomable / Pannable Heritage Canvas
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: SoftSurfaceCard(
                  padding: EdgeInsets.zero,
                  color: const Color(0xFFFCFBF8),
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
                                  largeText: widget.largeText,
                                  onSelectMember: (m) =>
                                      _showMemberDetails(state, m),
                                )
                              : EgoNetworkGraphWidget(
                                  members: state.members,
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
                                'Vuốt / Chụm phóng to',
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
                color: active ? AppTheme.primaryEmeraldDark : AppTheme.inkMuted,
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
