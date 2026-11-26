import 'package:flutter/material.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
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
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      member.name,
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Chip(
                    label: Text(
                      member.isAlive ? 'Còn sống' : 'Đã khuất',
                      style: TextStyle(
                        color: member.isAlive
                            ? const Color(0xFF065F46)
                            : const Color(0xFF991B1B),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    backgroundColor: member.isAlive
                        ? const Color(0xFFD1FAE5)
                        : const Color(0xFFFEE2E2),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${member.relation} • ${member.branch} • Đời thứ ${member.generation}'
                '${member.birthYear != null ? " • Sinh năm ${member.birthYear}" : ""}',
                style: const TextStyle(color: Color(0xFF64748B), fontSize: 14),
              ),
              const Divider(height: 28),
              if (!member.isAlive && member.deathAnniversaryLunar != null)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.local_fire_department,
                    color: AppTheme.primaryAmber,
                  ),
                  title: Text(
                    'Ngày giỗ Âm lịch: ${member.deathAnniversaryLunar}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    'Quy đổi Dương lịch năm $currentYear (Hồ Ngọc Đức): ${computedSolar ?? "Chưa xác định"}',
                  ),
                ),
              if (member.isAlive && member.phone.isNotEmpty)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.phone, color: AppTheme.primaryEmerald),
                  title: Text('Điện thoại: ${member.phone}'),
                  trailing: FilledButton.tonalIcon(
                    icon: const Icon(Icons.call, size: 18),
                    label: const Text('Gọi'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Đang gọi ${member.name} (${member.phone})...'),
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 12),
              if (member.generation > 1 && member.side != 'SELF')
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                    label: const Text(
                      'Xóa khỏi cây',
                      style: TextStyle(color: Colors.redAccent),
                    ),
                    onPressed: () {
                      state.removeMember(member.id);
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Đã xóa ${member.name} khỏi phả hệ.')),
                      );
                    },
                  ),
                ),
            ],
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
              title: const Text('Thêm Thành Viên Vào Phả Hệ'),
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
                              ? 'Phát hiện hồ sơ có thể trùng: ${dups.first.name} (${dups.first.branch}). Đề xuất gửi Ban Trị Sự gộp (merge) thay vì tạo mới.'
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
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFF59E0B)),
                        ),
                        child: Text(
                          duplicateWarning!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF92400E),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    TextField(
                      controller: relationCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Vai vế (vd: Con trai, Cháu gái, Bác)',
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: selectedSide,
                      decoration: const InputDecoration(labelText: 'Thuộc nhánh họ hàng'),
                      items: const [
                        DropdownMenuItem(value: 'PATERNAL', child: Text('Bên Nội (Cây Phụ Hệ)')),
                        DropdownMenuItem(value: 'MATERNAL', child: Text('Bên Ngoại (Mạng lưới 360°)')),
                        DropdownMenuItem(value: 'SPOUSE', child: Text('Dâu / Rể (Vợ / Chồng)')),
                      ],
                      onChanged: (v) {
                        if (v != null) setDlgState(() => selectedSide = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    if (selectedSide == 'PATERNAL' && state.patrilinealMembers.isNotEmpty)
                      DropdownButtonFormField<String>(
                        initialValue: selectedParentId,
                        decoration: const InputDecoration(labelText: 'Con của (Cha / Ông)'),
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
                    const SizedBox(height: 8),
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
                              decoration: const InputDecoration(labelText: 'Ngày giỗ Âm'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: lunarMonthCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(labelText: 'Tháng giỗ Âm'),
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
                    final parent = selectedSide == 'PATERNAL' && selectedParentId != null
                        ? state.findMember(selectedParentId!)
                        : null;
                    final nextGen = parent != null ? parent.generation + 1 : 3;
                    final dDay = !isAlive ? int.tryParse(lunarDayCtrl.text.trim()) : null;
                    final dMonth = !isAlive ? int.tryParse(lunarMonthCtrl.text.trim()) : null;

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
                    if (!result.valid) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          backgroundColor: Colors.redAccent,
                          content: Text('Lỗi quan hệ đồ thị: ${result.error}'),
                        ),
                      );
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Đã thêm ${newMember.name} vào phả hệ (Đời $nextGen)!',
                          ),
                        ),
                      );
                    }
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
            // Mode Selector and Action Bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
              child: Row(
                children: [
                  Expanded(
                    child: SegmentedButton<GenealogyViewMode>(
                      segments: const [
                        ButtonSegment<GenealogyViewMode>(
                          value: GenealogyViewMode.patrilineal,
                          label: Text('Cây Phụ Hệ'),
                          icon: Icon(Icons.account_tree),
                        ),
                        ButtonSegment<GenealogyViewMode>(
                          value: GenealogyViewMode.egoCentric,
                          label: Text('Mạng Lưới 360°'),
                          icon: Icon(Icons.hub),
                        ),
                      ],
                      selected: {_mode},
                      onSelectionChanged: (newSelection) {
                        setState(() => _mode = newSelection.first);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    icon: const Icon(Icons.person_add),
                    tooltip: 'Thêm người vào cây phả hệ',
                    onPressed: () => _showAddMemberDialog(state),
                  ),
                ],
              ),
            ),

            // Interactive Zoomable / Pannable Tree Area
            Expanded(
              child: Container(
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.borderNeutral),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: InteractiveViewer(
                    boundaryMargin: const EdgeInsets.all(140),
                    minScale: 0.45,
                    maxScale: 2.8,
                    constrained: false,
                    child: _mode == GenealogyViewMode.patrilineal
                        ? PatrilinealTreeWidget(
                            members: state.members,
                            largeText: widget.largeText,
                            onSelectMember: (m) => _showMemberDetails(state, m),
                          )
                        : EgoNetworkGraphWidget(
                            members: state.members,
                            largeText: widget.largeText,
                            onSelectMember: (m) => _showMemberDetails(state, m),
                          ),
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
