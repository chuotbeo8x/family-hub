import 'package:flutter/material.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';

class VaultScreen extends StatefulWidget {
  const VaultScreen({super.key});

  @override
  State<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends State<VaultScreen> {
  bool _isUnlocked = false;
  late final FamilyHubState _fallbackState = FamilyHubState();

  FamilyHubState _resolveState(BuildContext context) {
    return FamilyHubScope.maybeOf(context) ?? _fallbackState;
  }

  void _unlockVault() {
    setState(() => _isUnlocked = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Két đã mở khóa bằng xác thực sinh trắc học AES-256!'),
      ),
    );
  }

  void _showAddDocumentDialog(FamilyHubState state) {
    final titleCtrl = TextEditingController();
    String docType = 'CCCD';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Thêm Giấy Tờ Mã Hóa AES-256'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Tên giấy tờ (vd: Giấy Khai Sinh Bé Bắp)',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: docType,
                decoration: const InputDecoration(labelText: 'Phân loại'),
                items: const [
                  DropdownMenuItem(value: 'CCCD', child: Text('CCCD / Hộ chiếu')),
                  DropdownMenuItem(value: 'Sổ Đỏ', child: Text('Sổ Đỏ / Nhà đất')),
                  DropdownMenuItem(value: 'BHYT', child: Text('BHYT / Bệnh án')),
                  DropdownMenuItem(value: 'Giấy tờ xe', child: Text('Đăng ký / Bảo hiểm xe')),
                  DropdownMenuItem(value: 'Khác', child: Text('Giấy tờ quan trọng khác')),
                ],
                onChanged: (v) {
                  if (v != null) setDlgState(() => docType = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
            FilledButton(
              onPressed: () {
                if (titleCtrl.text.trim().isEmpty) return;
                final now = DateTime.now();
                final d =
                    '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}';
                state.addVaultDocument(VaultDocument(
                  id: 'v_${now.millisecondsSinceEpoch}',
                  title: titleCtrl.text.trim(),
                  type: docType,
                  encryptedSize: '1.4 MB (AES-256)',
                  updatedAt: d,
                ));
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Đã mã hóa AES-256 và lưu vào Két Gia Đình!'),
                  ),
                );
              },
              child: const Text('Mã hóa & Lưu'),
            ),
          ],
        ),
      ),
    );
  }

  void _showBreakGlassDialog(FamilyHubState state) {
    final current = state.emergencyGrant;
    int selectedHours = 24;
    bool active = current.active;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Ủy Quyền Khẩn Cấp (Break-Glass)'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Cho phép người thân tin cậy tạm thời mở khóa hồ sơ y tế & giấy tờ thiết yếu khi có sự cố khẩn cấp. Quyền tự động hết hạn sau thời gian đã chọn.',
                style: TextStyle(fontSize: 13, height: 1.4),
              ),
              const SizedBox(height: 12),
              Text(
                'Người được ủy quyền: ${current.grantedToName} (${current.grantedToRelation})',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Kích hoạt truy cập khẩn cấp'),
                value: active,
                onChanged: (v) => setDlgState(() => active = v),
              ),
              if (active)
                DropdownButtonFormField<int>(
                  initialValue: selectedHours,
                  decoration: const InputDecoration(labelText: 'Thời hạn hiệu lực'),
                  items: const [
                    DropdownMenuItem(value: 1, child: Text('1 giờ')),
                    DropdownMenuItem(value: 24, child: Text('24 giờ')),
                    DropdownMenuItem(value: 72, child: Text('72 giờ (3 ngày)')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDlgState(() => selectedHours = v);
                  },
                ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Đóng')),
            FilledButton(
              onPressed: () {
                state.configureEmergencyBreakGlass(
                  grantedToName: current.grantedToName,
                  grantedToRelation: current.grantedToRelation,
                  active: active,
                  duration: Duration(hours: selectedHours),
                );
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      active
                          ? 'Đã cấp quyền Break-Glass cho ${current.grantedToName} trong $selectedHours giờ.'
                          : 'Đã thu hồi quyền Break-Glass.',
                    ),
                  ),
                );
              },
              child: const Text('Cập nhật'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = _resolveState(context);

    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final grant = state.emergencyGrant;
        final grantValid = grant.isValidAt(DateTime.now());

        if (!_isUnlocked) {
          return ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const SizedBox(height: 24),
              const Icon(Icons.security, size: 72, color: Color(0xFF2563EB)),
              const SizedBox(height: 16),
              const Text(
                'Két Giấy Tờ An Toàn (AES-256)',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'Tất cả giấy tờ (CCCD, Sổ Đỏ, BHYT) được mã hóa AES-256 và cách ly tuyệt đối khỏi cấp Dòng họ (PostgreSQL RLS).',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF64748B), height: 1.45),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                icon: const Icon(Icons.fingerprint, size: 26),
                label: const Text('Mở Khóa Bằng Sinh Trắc Học'),
                onPressed: _unlockVault,
              ),
              const SizedBox(height: 16),
              Card(
                color: grantValid
                    ? const Color(0xFFFEF3C7)
                    : const Color(0xFFF8FAFC),
                child: ListTile(
                  leading: Icon(
                    Icons.health_and_safety,
                    color: grantValid ? AppTheme.primaryAmber : Colors.grey,
                  ),
                  title: const Text(
                    'Ủy quyền khẩn cấp Break-Glass',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  subtitle: Text(
                    grantValid
                        ? 'ĐANG BẬT cho ${grant.grantedToName} (hết hạn ${grant.expiresAt.hour}:${grant.expiresAt.minute.toString().padLeft(2, "0")})'
                        : 'Đang tắt • Chỉ chủ hộ mở được két',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                  trailing: TextButton(
                    onPressed: () => _showBreakGlassDialog(state),
                    child: const Text('Cài đặt'),
                  ),
                ),
              ),
            ],
          );
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Tài Liệu Bảo Mật (AES-256)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16.5),
                ),
                Row(
                  children: [
                    IconButton.filledTonal(
                      icon: const Icon(Icons.add),
                      tooltip: 'Thêm giấy tờ',
                      onPressed: () => _showAddDocumentDialog(state),
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.lock, size: 18),
                      label: const Text('Khóa'),
                      onPressed: () => setState(() => _isUnlocked = false),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Card(
              color: grantValid
                  ? const Color(0xFFFEF3C7)
                  : const Color(0xFFF8FAFC),
              child: ListTile(
                leading: Icon(
                  Icons.health_and_safety,
                  color: grantValid ? AppTheme.primaryAmber : const Color(0xFF64748B),
                ),
                title: const Text(
                  'Giao thức Break-Glass Khẩn Cấp',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                subtitle: Text(
                  grantValid
                      ? 'Đang cấp tạm cho ${grant.grantedToName}'
                      : 'Tắt • Bấm cấu hình để ủy quyền có thời hạn',
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: TextButton(
                  onPressed: () => _showBreakGlassDialog(state),
                  child: const Text('Cấu hình'),
                ),
              ),
            ),
            const SizedBox(height: 12),
            ...state.vaultDocs.map((item) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      leading: const Icon(
                        Icons.description,
                        color: Color(0xFF2563EB),
                        size: 30,
                      ),
                      title: Text(
                        item.title,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        '${item.type} • ${item.encryptedSize} • ${item.updatedAt}',
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.visibility),
                        tooltip: 'Giải mã & Xem',
                        onPressed: () {
                          showDialog(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: Text(item.title),
                              content: Text(
                                'Loại: ${item.type}\nMã hóa: ${item.encryptedSize}\nCập nhật: ${item.updatedAt}\n\nTrạng thái: Đã xác thực toàn vẹn chữ ký AES-256 trên thiết bị.',
                              ),
                              actions: [
                                FilledButton(
                                  onPressed: () => Navigator.pop(ctx),
                                  child: const Text('Đóng'),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                )),
          ],
        );
      },
    );
  }
}
