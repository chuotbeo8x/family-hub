import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../data/genealogy_state.dart';

/// Dynamic Patrilineal Clan Tree (Cây Phụ Hệ Dòng Họ) rendering all generations recursively.
class PatrilinealTreeWidget extends StatelessWidget {
  final List<ClanMember> members;
  final void Function(ClanMember member)? onSelectMember;
  final bool largeText;

  const PatrilinealTreeWidget({
    super.key,
    this.members = const [],
    this.onSelectMember,
    this.largeText = false,
  });

  @override
  Widget build(BuildContext context) {
    final patrilineal = members
        .where((m) => m.side == 'PATERNAL' || m.side == 'SELF')
        .toList();

    if (patrilineal.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Icon(Icons.account_tree, size: 42, color: AppTheme.primaryEmerald),
              SizedBox(height: 12),
              Text(
                'Chưa có thành viên nào trong Cây Phụ Hệ',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      );
    }

    // Find roots (no parent in patrilineal list)
    final ids = patrilineal.map((m) => m.id).toSet();
    final roots = patrilineal
        .where((m) => m.parentId == null || !ids.contains(m.parentId))
        .toList();

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < roots.length; i++) ...[
            if (i > 0) const SizedBox(width: 32),
            _buildSubTree(roots[i], patrilineal, <String>{}),
          ],
        ],
      ),
    );
  }

  Widget _buildSubTree(
    ClanMember node,
    List<ClanMember> all,
    Set<String> visited,
  ) {
    if (!visited.add(node.id)) {
      return const SizedBox.shrink();
    }
    final children = all.where((m) => m.parentId == node.id).toList();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildNodeCard(node),
        if (children.isNotEmpty) ...[
          Container(width: 2, height: 22, color: const Color(0xFF94A3B8)),
          if (children.length > 1)
            Container(
              height: 2,
              width: (children.length * 184.0).clamp(160.0, 900.0),
              color: const Color(0xFFCBD5E1),
            ),
          const SizedBox(height: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const SizedBox(width: 20),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(width: 2, height: 14, color: const Color(0xFF94A3B8)),
                    _buildSubTree(children[i], all, Set<String>.from(visited)),
                  ],
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildNodeCard(ClanMember member) {
    final isRoot = member.generation == 1;
    final isSelf = member.side == 'SELF';

    Color bgColor = Colors.white;
    Color borderColor = const Color(0xFFCBD5E1);
    if (isRoot) {
      bgColor = AppTheme.primaryEmeraldDark;
      borderColor = const Color(0xFF064E3B);
    } else if (isSelf) {
      bgColor = const Color(0xFFECFDF5);
      borderColor = AppTheme.primaryEmerald;
    } else if (!member.isAlive) {
      bgColor = const Color(0xFFFFFBEB);
      borderColor = const Color(0xFFF59E0B);
    }

    return InkWell(
      onTap: onSelectMember == null ? null : () => onSelectMember!(member),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: largeText ? 210 : 176,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: borderColor,
            width: isRoot || isSelf ? 2 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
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
                  member.isAlive ? Icons.person : Icons.local_fire_department,
                  size: largeText ? 18 : 15,
                  color: isRoot
                      ? const Color(0xFFA7F3D0)
                      : (member.isAlive
                          ? AppTheme.primaryEmerald
                          : AppTheme.primaryAmber),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'Đời ${member.generation} • ${member.branch}',
                    style: TextStyle(
                      fontSize: largeText ? 12 : 10.5,
                      fontWeight: FontWeight.w700,
                      color: isRoot ? const Color(0xFFD1FAE5) : const Color(0xFF64748B),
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
                fontSize: largeText ? 16 : 14,
                fontWeight: FontWeight.bold,
                color: isRoot ? Colors.white : const Color(0xFF0F172A),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 3),
            Text(
              member.relation,
              style: TextStyle(
                fontSize: largeText ? 13.5 : 12,
                color: isRoot ? const Color(0xFFECFDF5) : const Color(0xFF475569),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (!member.isAlive && member.deathAnniversaryLunar != null) ...[
              const SizedBox(height: 4),
              Text(
                'Giỗ: ${member.deathAnniversaryLunar}',
                style: TextStyle(
                  fontSize: largeText ? 12 : 10.5,
                  fontWeight: FontWeight.w600,
                  color: isRoot ? const Color(0xFFFDE68A) : AppTheme.primaryAmberDark,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
