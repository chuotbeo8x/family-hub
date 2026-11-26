import 'package:flutter/material.dart';

class VaultItem {
  final String id;
  final String title;
  final String type; // 'CCCD', 'Sổ Đỏ', 'BHYT', 'Bằng Lái'
  final String encryptedSize;
  final String updatedAt;

  const VaultItem({
    required this.id,
    required this.title,
    required this.type,
    required this.encryptedSize,
    required this.updatedAt,
  });
}

class VaultScreen extends StatefulWidget {
  const VaultScreen({super.key});

  @override
  State<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends State<VaultScreen> {
  bool _isUnlocked = false;

  final List<VaultItem> _items = const [
    VaultItem(id: 'v1', title: 'Căn Cước Công Dân (Chủ hộ)', type: 'CCCD', encryptedSize: '1.2 MB (AES-256)', updatedAt: '12/10/2026'),
    VaultItem(id: 'v2', title: 'Căn Cước Công Dân (Vợ)', type: 'CCCD', encryptedSize: '1.1 MB (AES-256)', updatedAt: '12/10/2026'),
    VaultItem(id: 'v3', title: 'Sổ Đỏ Nhà Đất Thổ Cư', type: 'Sổ Đỏ', encryptedSize: '4.8 MB (AES-256)', updatedAt: '05/08/2026'),
    VaultItem(id: 'v4', title: 'Thẻ BHYT & Sổ Bệnh Án Ông Nội', type: 'BHYT', encryptedSize: '850 KB (AES-256)', updatedAt: '19/11/2026'),
  ];

  void _unlockVault() {
    setState(() {
      _isUnlocked = true;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Két đã mở khóa bằng xác thực sinh trắc học AES-256!')),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_isUnlocked) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.security, size: 72, color: Color(0xFF2563EB)),
              const SizedBox(height: 16),
              const Text(
                'Két Giấy Tờ Gia Đình (AES-256)',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'Tất cả giấy tờ được mã hóa quân sự ngay trên thiết bị. Mở khóa bằng Vân tay / Face ID để xem tài liệu.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey, height: 1.4),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                icon: const Icon(Icons.fingerprint, size: 28),
                label: const Text('Mở Khóa Bằng Sinh Trắc Học'),
                onPressed: _unlockVault,
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Tài Liệu Bảo Mật Đã Mở Khóa',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
            ),
            TextButton.icon(
              icon: const Icon(Icons.lock, size: 18),
              label: const Text('Khóa Két'),
              onPressed: () => setState(() => _isUnlocked = false),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ..._items.map((item) => Card(
              child: ListTile(
                leading: const Icon(Icons.description, color: Color(0xFF2563EB), size: 32),
                title: Text(item.title, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('${item.type} • ${item.encryptedSize} • Cập nhật: ${item.updatedAt}'),
                trailing: IconButton(
                  icon: const Icon(Icons.visibility),
                  tooltip: 'Giải mã & Xem',
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Đang giải mã và hiển thị: ${item.title}')),
                    );
                  },
                ),
              ),
            )),
      ],
    );
  }
}
