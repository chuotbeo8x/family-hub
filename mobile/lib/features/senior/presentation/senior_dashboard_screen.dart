import 'package:flutter/material.dart';

class SeniorDashboardScreen extends StatefulWidget {
  const SeniorDashboardScreen({super.key});

  @override
  State<SeniorDashboardScreen> createState() => _SeniorDashboardScreenState();
}

class _SeniorDashboardScreenState extends State<SeniorDashboardScreen> {
  bool _morningMedicineTaken = false;
  bool _eveningMedicineTaken = false;

  void _triggerSos() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFFFEE2E2),
        title: Row(
          children: const [
            Icon(Icons.warning_amber_rounded, color: Color(0xFFDC2626), size: 36),
            SizedBox(width: 8),
            Text('Xác Nhận Gọi Cấp Cứu?', style: TextStyle(color: Color(0xFF991B1B), fontWeight: FontWeight.bold)),
          ],
        ),
        content: const Text(
          'Hệ thống sẽ ngay lập tức:\n1. Gọi điện thoại đến con cháu phụ trách.\n2. Gửi tin nhắn SMS khẩn cấp kèm vị trí GPS.\n3. Phát còi báo động trên máy.',
          style: TextStyle(fontSize: 16, color: Color(0xFF7F1D1D), height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Bấm Nhầm / Hủy', style: TextStyle(fontSize: 16)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
            onPressed: () {
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('ĐÃ PHÁT TÍN HIỆU CẤP CỨU VÀ TỌA ĐỘ GPS ĐẾN CON CHÁU!'),
                  backgroundColor: Color(0xFFDC2626),
                  duration: Duration(seconds: 4),
                ),
              );
            },
            child: const Text('GỌI CẤP CỨU NGAY', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        // 1. Thẻ Ngày Hôm Nay To Rõ
        Card(
          color: const Color(0xFFF0FDF4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0xFF16A34A), width: 2),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            children: const [
              Text('Hôm nay:', style: TextStyle(fontSize: 18, color: Color(0xFF166534))),
              SizedBox(height: 6),
              Text(
                'Thứ Năm, ngày 26/11/2026',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF14532D)),
              ),
              SizedBox(height: 4),
              Text(
                'Ngày 18 Tháng 10 Âm Lịch (Năm Bính Ngọ)',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Color(0xFFB78103)),
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        // 2. Thẻ Nhắc Thuốc Siêu To
        Card(
          color: _morningMedicineTaken ? const Color(0xFFDCFCE7) : const Color(0xFFFFFBEB),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: _morningMedicineTaken ? const Color(0xFF22C55E) : const Color(0xFFF59E0B),
              width: 2,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            children: [
              Row(
                children: [
                  Icon(
                    _morningMedicineTaken ? Icons.check_circle : Icons.medication,
                    size: 38,
                    color: _morningMedicineTaken ? const Color(0xFF16A34A) : const Color(0xFFD97706),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Thuốc Uống Sáng (08:00)',
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          _morningMedicineTaken ? 'Đã uống lúc 08:05' : '1 viên huyết áp (sau ăn sáng)',
                          style: TextStyle(
                            fontSize: 16,
                            color: _morningMedicineTaken ? const Color(0xFF15803D) : Colors.black87,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _morningMedicineTaken ? const Color(0xFF166534) : const Color(0xFF1B5E20),
                  ),
                  onPressed: () {
                    setState(() {
                      _morningMedicineTaken = !_morningMedicineTaken;
                    });
                  },
                  child: Text(
                    _morningMedicineTaken ? 'HỦY XÁC NHẬN (BẤM ĐỂ ĐỔI)' : 'BẤM VÀO ĐÂY: TÔI ĐÃ UỐNG THUỐC',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        // 3. Nút Báo Động Khẩn Cấp (SOS)
        Card(
          color: const Color(0xFFFEF2F2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0xFFEF4444), width: 2.5),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            children: [
              SizedBox(
                width: double.infinity,
                height: 64,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFDC2626),
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.emergency_share, size: 32),
                  label: const Text(
                    'BÁO ĐỘNG KHẨN CẤP (SOS)',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  onPressed: _triggerSos,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        // 4. Gọi Con Cháu Nhanh
        const Text('Gọi Con Cháu Nhanh 1-Chạm:', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _buildContactCard('Hải (Con Trai)', '0987654321', Icons.man),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildContactCard('Hương (Con Gái)', '0912345678', Icons.woman),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildContactCard(String name, String phone, IconData icon) {
    return Card(
      elevation: 2,
      child: InkWell(
        onTap: () {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Đang quay số gọi $name ($phone)...')),
          );
        },
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: const Color(0xFFDCFCE7),
                child: Icon(icon, color: const Color(0xFF166534), size: 28),
              ),
              const SizedBox(height: 8),
              Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 6),
              const Text('Bấm để gọi', style: TextStyle(color: Color(0xFF15803D), fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}
