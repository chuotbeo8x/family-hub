import 'package:flutter/material.dart';
import '../data/genealogy_state.dart';

enum GenealogyViewMode {
  patrilineal, // Cây Phụ Hệ Dòng Họ
  egoCentric,  // Mạng Lưới Họ Hàng 360°
}

class GenealogyDualView extends StatefulWidget {
  const GenealogyDualView({super.key});

  @override
  State<GenealogyDualView> createState() => _GenealogyDualViewState();
}

class _GenealogyDualViewState extends State<GenealogyDualView> {
  GenealogyViewMode _mode = GenealogyViewMode.patrilineal;
  final GenealogyState _state = GenealogyState();

  void _showMemberDetails(ClanMember member) {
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
                  Text(
                    member.name,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  Chip(
                    label: Text(
                      member.isAlive ? 'Còn sống' : 'Đã khuất',
                      style: TextStyle(
                        color: member.isAlive ? const Color(0xFF166534) : const Color(0xFF991B1B),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    backgroundColor: member.isAlive ? const Color(0xFFDCFCE7) : const Color(0xFFFEE2E2),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '${member.relation} • ${member.branch} • Đời thứ ${member.generation}',
                style: const TextStyle(color: Colors.grey, fontSize: 15),
              ),
              const Divider(height: 32),
              if (!member.isAlive && member.deathAnniversaryLunar != null) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.candle, color: Color(0xFFB78103)),
                  title: Text('Ngày giỗ: ${member.deathAnniversaryLunar}'),
                  subtitle: Text('Quy đổi Dương lịch năm nay: ${member.solarEquivalent ?? "Đang tính"}'),
                ),
              ],
              if (member.isAlive && member.phone.isNotEmpty) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.phone, color: Color(0xFF10B981)),
                  title: Text('Số điện thoại: ${member.phone}'),
                  trailing: FilledButton.tonal(
                    onPressed: () {},
                    child: const Text('Gọi điện'),
                  ),
                ),
              ],
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }

  void _showAddMemberDialog() {
    final nameCtrl = TextEditingController();
    final relationCtrl = TextEditingController();
    final branchCtrl = TextEditingController(text: 'Chi 2');
    bool isAlive = true;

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
                      decoration: const InputDecoration(labelText: 'Họ và tên'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: relationCtrl,
                      decoration: const InputDecoration(labelText: 'Vai vế (ví dụ: Con trai thứ 2, Cháu gái)'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: branchCtrl,
                      decoration: const InputDecoration(labelText: 'Chi họ'),
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      title: const Text('Còn sống'),
                      value: isAlive,
                      onChanged: (val) => setDlgState(() => isAlive = val),
                    ),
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
                    if (nameCtrl.text.isNotEmpty) {
                      setState(() {
                        _state.addMember(ClanMember(
                          id: 'm_${DateTime.now().millisecondsSinceEpoch}',
                          name: nameCtrl.text.trim(),
                          relation: relationCtrl.text.trim().isNotEmpty ? relationCtrl.text.trim() : 'Thành viên',
                          branch: branchCtrl.text.trim(),
                          generation: 4,
                          isAlive: isAlive,
                        ));
                      });
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Đã thêm ${nameCtrl.text} vào phả hệ!')),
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
    return Column(
      children: [
        // Mode Selector and Action Bar
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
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
                onPressed: _showAddMemberDialog,
              ),
            ],
          ),
        ),

        // Interactive Zoomable / Pannable Tree Area
        Expanded(
          child: InteractiveViewer(
            boundaryMargin: const EdgeInsets.all(100),
            minScale: 0.4,
            maxScale: 3.0,
            child: Center(
              child: _mode == GenealogyViewMode.patrilineal
                  ? _buildDynamicPatrilinealTree()
                  : _buildDynamicEgoCentricNetwork(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDynamicPatrilinealTree() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Đời 1
            _buildTreeNode(_state.members[0]),
            const SizedBox(height: 24),
            Container(width: 2, height: 24, color: Colors.grey.shade400),
            const SizedBox(height: 8),

            // Đời 2 (Chi 1 & Chi 2)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Column(
                  children: [
                    _buildTreeNode(_state.members[1]),
                    const SizedBox(height: 16),
                    Container(width: 2, height: 20, color: Colors.grey.shade400),
                    const SizedBox(height: 8),
                    _buildTreeNode(_state.members[3]),
                  ],
                ),
                const SizedBox(width: 48),
                Column(
                  children: [
                    _buildTreeNode(_state.members[2]),
                    const SizedBox(height: 16),
                    Container(width: 2, height: 20, color: Colors.grey.shade400),
                    const SizedBox(height: 8),
                    _buildTreeNode(_state.members[4]),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTreeNode(ClanMember member) {
    final isRoot = member.generation == 1;
    return InkWell(
      onTap: () => _showMemberDetails(member),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 170,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isRoot ? const Color(0xFF1B5E20) : (member.isAlive ? Colors.white : const Color(0xFFFFFBEB)),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isRoot ? const Color(0xFF0F3D12) : const Color(0xFFCBD5E1),
            width: isRoot ? 2 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 6,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  member.isAlive ? Icons.person : Icons.candle,
                  size: 16,
                  color: isRoot ? Colors.white70 : const Color(0xFFB78103),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    member.branch,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: isRoot ? Colors.white70 : Colors.grey.shade600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              member.name,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: isRoot ? Colors.white : const Color(0xFF1E293B),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              member.relation,
              style: TextStyle(
                fontSize: 12,
                color: isRoot ? Colors.white70 : Colors.grey.shade700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDynamicEgoCentricNetwork() {
    return Padding(
      padding: const EdgeInsets.all(32.0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Mạng Lưới Thân Tộc 360° (Nội Tộc & Ngoại Tộc)',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
          ),
          const SizedBox(height: 28),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 20,
            runSpacing: 20,
            children: [
              _buildEgoCircle('Bên Nội (Bố)', const Color(0xFFE0F2FE), Icons.groups),
              _buildEgoCircle('Tôi (Ego)', const Color(0xFFFEF08A), Icons.person, isMe: true),
              _buildEgoCircle('Vợ / Chồng', const Color(0xFFFCE7F3), Icons.favorite),
              _buildEgoCircle('Bên Ngoại (Mẹ Vợ)', const Color(0xFFF3E8FF), Icons.home),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEgoCircle(String label, Color color, IconData icon, {bool isMe = false}) {
    return Container(
      width: 100,
      height: 100,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(
          color: isMe ? const Color(0xFFCA8A04) : Colors.black12,
          width: isMe ? 3 : 1,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: isMe ? const Color(0xFF854D0E) : Colors.black87, size: 28),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              fontWeight: isMe ? FontWeight.bold : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
