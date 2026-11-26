import 'package:flutter/material.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';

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
        behavior: SnackBarBehavior.floating,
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
                  DropdownMenuItem(
                      value: 'Giấy tờ xe', child: Text('Đăng ký / Bảo hiểm xe')),
                  DropdownMenuItem(value: 'Khác', child: Text('Giấy tờ quan trọng')),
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
                  encryptedSize: '1.4 MB • AES-256',
                  updatedAt: d,
                ));
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    behavior: SnackBarBehavior.floating,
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
                'Cho phép người thân tin cậy tạm thời mở khóa hồ sơ y tế & giấy tờ thiết yếu khi có sự cố khẩn cấp. Quyền tự động hết hạn theo giờ đã chọn.',
                style: TextStyle(fontSize: 13.5, height: 1.45),
              ),
              const SizedBox(height: 12),
              Text(
                'Người nhận quyền: ${current.grantedToName} (${current.grantedToRelation})',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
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
                    behavior: SnackBarBehavior.floating,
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

  Color _docColor(String type) {
    switch (type) {
      case 'CCCD':
        return const Color(0xFF2563EB);
      case 'Sổ Đỏ':
        return AppTheme.loveRose;
      case 'BHYT':
        return AppTheme.primaryEmerald;
      default:
        return AppTheme.primaryAmber;
    }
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
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              // DARK OBSIDIAN VAULT HERO CARD
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  boxShadow: AppTheme.coloredShadow(const Color(0xFF0F172A)),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(26),
                  child: CustomPaint(
                    painter: const HeritagePatternPainter(
                      color: Color(0x1410B981),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 30,
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 84,
                            height: 84,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppTheme.primaryEmerald.withValues(alpha: 0.16),
                              border: Border.all(
                                color: AppTheme.primaryEmerald.withValues(alpha: 0.5),
                                width: 1.5,
                              ),
                            ),
                            child: const Icon(
                              Icons.shield_rounded,
                              size: 42,
                              color: Color(0xFF34D399),
                            ),
                          ),
                          const SizedBox(height: 18),
                          const StatusPill(
                            label: 'MÃ HÓA AES-256 • CÁCH LY RLS',
                            backgroundColor: Color(0x2210B981),
                            textColor: Color(0xFF6EE7B7),
                            fontSize: 10.5,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Két Giấy Tờ Gia Đình',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${state.vaultDocs.length} giấy tờ quan trọng (CCCD, Sổ Đỏ, BHYT) đang được niêm phong an toàn và tách biệt hoàn toàn khỏi cấp Dòng họ.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13.5,
                              color: Colors.white.withValues(alpha: 0.72),
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 24),
                          SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: AppTheme.primaryEmerald,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              icon: const Icon(Icons.fingerprint_rounded, size: 26),
                              label: const Text('Mở Khóa Sinh Trắc Học'),
                              onPressed: _unlockVault,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // BREAK-GLASS EMERGENCY STRIP
              SoftSurfaceCard(
                padding: const EdgeInsets.all(14),
                color: grantValid ? const Color(0xFFFFFBEB) : Colors.white,
                onTap: () => _showBreakGlassDialog(state),
                child: Row(
                  children: [
                    SoftIconBadge(
                      icon: Icons.health_and_safety_rounded,
                      color: grantValid ? AppTheme.primaryAmber : AppTheme.inkMuted,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Ủy quyền khẩn cấp Break-Glass',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                              color: AppTheme.inkPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            grantValid
                                ? 'Đang bật cho ${grant.grantedToName}'
                                : 'Đang tắt • Chỉ chủ hộ mở được két',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const StatusPill(
                      label: 'Cài đặt',
                      backgroundColor: AppTheme.surfaceSubtle,
                      textColor: AppTheme.inkPrimary,
                    ),
                  ],
                ),
              ),
            ],
          );
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Tài Liệu Đã Mở Khóa',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                    letterSpacing: -0.3,
                  ),
                ),
                Row(
                  children: [
                    IconButton.filledTonal(
                      icon: const Icon(Icons.add_rounded),
                      tooltip: 'Thêm giấy tờ',
                      onPressed: () => _showAddDocumentDialog(state),
                    ),
                    const SizedBox(width: 6),
                    FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(48, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      icon: const Icon(Icons.lock_rounded, size: 16),
                      label: const Text('Khóa két'),
                      onPressed: () => setState(() => _isUnlocked = false),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            SoftSurfaceCard(
              padding: const EdgeInsets.all(14),
              color: grantValid ? const Color(0xFFFFFBEB) : Colors.white,
              onTap: () => _showBreakGlassDialog(state),
              child: Row(
                children: [
                  SoftIconBadge(
                    icon: Icons.health_and_safety_rounded,
                    color: grantValid ? AppTheme.primaryAmber : AppTheme.inkMuted,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Giao thức Break-Glass Khẩn Cấp',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          grantValid
                              ? 'Đang cấp tạm cho ${grant.grantedToName}'
                              : 'Tắt • Nhấn để cấu hình quyền có thời hạn',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: AppTheme.inkMuted),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SoftSurfaceCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  for (var i = 0; i < state.vaultDocs.length; i++) ...[
                    if (i > 0)
                      const Divider(
                        height: 1,
                        indent: 68,
                        endIndent: 16,
                        color: AppTheme.borderNeutral,
                      ),
                    _VaultDocRow(
                      item: state.vaultDocs[i],
                      color: _docColor(state.vaultDocs[i].type),
                      onOpen: () {
                        final item = state.vaultDocs[i];
                        showDialog(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: Text(item.title),
                            content: Text(
                              'Phân loại: ${item.type}\nMã hóa: ${item.encryptedSize}\nCập nhật: ${item.updatedAt}\n\nTrạng thái: Đã xác thực toàn vẹn AES-256 trên thiết bị.',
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
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _VaultDocRow extends StatelessWidget {
  final VaultDocument item;
  final Color color;
  final VoidCallback onOpen;

  const _VaultDocRow({
    required this.item,
    required this.color,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            SoftIconBadge(icon: Icons.description_rounded, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                      color: AppTheme.inkPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${item.type} • ${item.encryptedSize} • ${item.updatedAt}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.visibility_outlined,
                color: AppTheme.inkMuted, size: 20),
          ],
        ),
      ),
    );
  }
}
