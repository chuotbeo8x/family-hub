import 'package:flutter/material.dart';

class PatrilinealTreeWidget extends StatelessWidget {
  const PatrilinealTreeWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildNode('Cụ Khởi Tổ (Đời 1)', isRoot: true),
            const SizedBox(height: 16),
            const Icon(Icons.arrow_downward, color: Colors.grey),
            const SizedBox(height: 16),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildNode('Chi 1: Cụ Trưởng'),
                const SizedBox(width: 24),
                _buildNode('Chi 2: Cụ Thứ'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNode(String title, {bool isRoot = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isRoot ? const Color(0xFF1B5E20) : const Color(0xFFE8F5E9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isRoot ? const Color(0xFF0F3D12) : const Color(0xFF81C784),
        ),
      ),
      child: Text(
        title,
        style: TextStyle(
          color: isRoot ? Colors.white : const Color(0xFF1B5E20),
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
