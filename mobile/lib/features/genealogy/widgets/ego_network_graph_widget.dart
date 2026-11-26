import 'package:flutter/material.dart';
import '../data/genealogy_state.dart';

/// 360-degree Ego-Centric Kinship Network (Mạng Lưới Họ Hàng 360° - Nội Tộc & Ngoại Tộc).
class EgoNetworkGraphWidget extends StatelessWidget {
  final List<ClanMember> members;
  final void Function(ClanMember member)? onSelectMember;
  final bool largeText;

  const EgoNetworkGraphWidget({
    super.key,
    this.members = const [],
    this.onSelectMember,
    this.largeText = false,
  });

  @override
  Widget build(BuildContext context) {
    final ego = members.where((m) => m.side == 'SELF').firstOrNull;
    final spouse = members.where((m) => m.side == 'SPOUSE').firstOrNull;
    final paternal = members
        .where((m) => m.side == 'PATERNAL' && m.generation <= 3)
        .take(3)
        .toList();
    final maternal = members.where((m) => m.side == 'MATERNAL').toList();
    final children = ego != null
        ? members.where((m) => m.parentId == ego.id).toList()
        : <ClanMember>[];

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Góc Nhìn Cá Nhân 360° (Nội Tộc & Ngoại Tộc)',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: largeText ? 18 : 16,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Chạm vào từng vòng tròn để xem hồ sơ, liên hệ hoặc ngày giỗ',
            style: TextStyle(
              fontSize: largeText ? 14 : 12,
              color: const Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 24),

          // Row 1: Bên Nội & Bên Ngoại (Parent / Ancestor Ring)
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 16,
            runSpacing: 16,
            children: [
              ...paternal.map((m) => _buildOrbitNode(
                    member: m,
                    badge: 'Bên Nội',
                    bg: const Color(0xFFE0F2FE),
                    border: const Color(0xFF0284C7),
                    icon: Icons.groups,
                  )),
              ...maternal.map((m) => _buildOrbitNode(
                    member: m,
                    badge: 'Bên Ngoại',
                    bg: const Color(0xFFF3E8FF),
                    border: const Color(0xFF9333EA),
                    icon: Icons.home,
                  )),
            ],
          ),

          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Icon(Icons.south, color: Color(0xFF94A3B8), size: 22),
          ),

          // Row 2: Ego (Center) + Spouse
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 16,
            children: [
              if (ego != null)
                _buildOrbitNode(
                  member: ego,
                  badge: 'Tôi (Ego)',
                  bg: const Color(0xFFFEF08A),
                  border: const Color(0xFFCA8A04),
                  icon: Icons.person,
                  isEgo: true,
                )
              else
                _buildPlaceholderCircle('Tôi (Ego)', const Color(0xFFFEF08A), true),
              const Icon(Icons.favorite, color: Color(0xFFE11D48), size: 24),
              if (spouse != null)
                _buildOrbitNode(
                  member: spouse,
                  badge: 'Vợ / Chồng',
                  bg: const Color(0xFFFCE7F3),
                  border: const Color(0xFFDB2777),
                  icon: Icons.favorite_border,
                )
              else
                _buildPlaceholderCircle('Vợ / Chồng', const Color(0xFFFCE7F3), false),
            ],
          ),

          if (children.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Icon(Icons.south, color: Color(0xFF94A3B8), size: 22),
            ),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 16,
              runSpacing: 16,
              children: children
                  .map((c) => _buildOrbitNode(
                        member: c,
                        badge: 'Con cái',
                        bg: const Color(0xFFD1FAE5),
                        border: const Color(0xFF059669),
                        icon: Icons.child_care,
                      ))
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildOrbitNode({
    required ClanMember member,
    required String badge,
    required Color bg,
    required Color border,
    required IconData icon,
    bool isEgo = false,
  }) {
    final size = isEgo ? (largeText ? 132.0 : 118.0) : (largeText ? 120.0 : 106.0);
    return InkWell(
      onTap: onSelectMember == null ? null : () => onSelectMember!(member),
      customBorder: const CircleBorder(),
      child: Container(
        width: size,
        height: size,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: bg,
          shape: BoxShape.circle,
          border: Border.all(color: border, width: isEgo ? 3 : 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: largeText ? 22 : 18, color: border),
            const SizedBox(height: 3),
            Text(
              badge,
              style: TextStyle(
                fontSize: largeText ? 11 : 9.5,
                fontWeight: FontWeight.w700,
                color: border,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              member.name,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: largeText ? 12.5 : 11,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF0F172A),
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlaceholderCircle(String label, Color bg, bool isEgo) {
    return Container(
      width: 96,
      height: 96,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: Border.all(
          color: isEgo ? const Color(0xFFCA8A04) : Colors.black12,
          width: isEgo ? 2.5 : 1,
        ),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
      ),
    );
  }
}
