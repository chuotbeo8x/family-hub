import 'package:flutter/material.dart';

class EgoNetworkGraphWidget extends StatelessWidget {
  const EgoNetworkGraphWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Góc Nhìn Cá Nhân 360° (Nội & Ngoại)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildCircleNode('Bố/Mẹ Đẻ', const Color(0xFFE0F2FE)),
                const SizedBox(width: 16),
                _buildCircleNode('Tôi (Ego)', const Color(0xFFFEF08A), isMe: true),
                const SizedBox(width: 16),
                _buildCircleNode('Vợ/Chồng', const Color(0xFFFCE7F3)),
                const SizedBox(width: 16),
                _buildCircleNode('Bố/Mẹ Vợ', const Color(0xFFF3E8FF)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCircleNode(String name, Color bg, {bool isMe = false}) {
    return Container(
      width: 80,
      height: 80,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: Border.all(
          color: isMe ? const Color(0xFFCA8A04) : Colors.black12,
          width: isMe ? 2.5 : 1,
        ),
      ),
      child: Text(
        name,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 12,
          fontWeight: isMe ? FontWeight.bold : FontWeight.w500,
        ),
      ),
    );
  }
}
