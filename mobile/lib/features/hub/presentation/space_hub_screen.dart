import 'package:flutter/material.dart';
import '../../../core/api/api_client.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../genealogy/presentation/genealogy_dual_view.dart';

/// Tab 4: Cá Nhân / Gia Đình / Dòng Họ — Real PDF Genealogy Book export + SQLite status.
class SpaceHubScreen extends StatefulWidget {
  const SpaceHubScreen({super.key});

  @override
  State<SpaceHubScreen> createState() => _SpaceHubScreenState();
}

class _SpaceHubScreenState extends State<SpaceHubScreen> {
  String? _serverHealthStatus;
  bool _checkingServer = false;
  bool _exportingPdf = false;

  Future<void> _testBackendHealth(FamilyHubState state) async {
    setState(() {
      _checkingServer = true;
      _serverHealthStatus = null;
    });
    try {
      final client = ApiClient(baseUrl: state.backendUrl);
      final res = await client.checkHealth();
      if (!mounted) return;
      setState(() {
        _serverHealthStatus =
            'Đã kết nối: ${res['service'] ?? 'family-hub-backend'} (${res['status']})';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _serverHealthStatus =
            'Chế độ Offline-First SQLite (Chưa nối server ${state.backendUrl})';
      });
    } finally {
      if (mounted) {
        setState(() => _checkingServer = false);
      }
    }
  }

  Future<void> _exportRealPdf(BuildContext context, FamilyHubState state) async {
    setState(() => _exportingPdf = true);
    try {
      final filePath = await NativeActionsService.generateAndShareGenealogyPdf(
        clanName: 'Đại Tộc Nguyễn Văn - Chi 2',
        members: state.genealogy.members,
        shareImmediately: true,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Đã xuất file PDF Sách Gia Phả tại: $filePath'),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Không thể xuất PDF: $e'),
        ),
      );
    } finally {
      if (mounted) setState(() => _exportingPdf = false);
    }
  }

  void _showGenealogyBookSummary(BuildContext context, FamilyHubState state) {
    final members = state.genealogy.members;
    final deceased = members.where((m) => !m.isAlive).toList();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sách Gia Phả In Ấn (PDF)'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'ĐẠI TỘC NGUYỄN VĂN — CHI 2',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
              const SizedBox(height: 6),
              Text('Tổng số hồ sơ phả đồ: ${members.length} thành viên'),
              Text('Số ngày giỗ đã số hóa: ${deceased.length} ngày giỗ Âm lịch'),
              const Divider(height: 20),
              ...members.map((m) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '• Đời ${m.generation} | ${m.name} (${m.relation} - ${m.branch})'
                      '${!m.isAlive && m.deathAnniversaryLunar != null ? " — Giỗ: ${m.deathAnniversaryLunar}" : ""}',
                      style: const TextStyle(fontSize: 13),
                    ),
                  )),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Đóng')),
          FilledButton.icon(
            icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
            label: const Text('Xuất & Chia Sẻ File PDF'),
            onPressed: _exportingPdf
                ? null
                : () {
                    Navigator.pop(ctx);
                    _exportRealPdf(context, state);
                  },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);

    switch (state.activeSpace) {
      case AppSpace.personal:
        return _buildPersonalHub(context, state);
      case AppSpace.family:
        return _buildFamilyHub(context, state);
      case AppSpace.clan:
        return _buildClanHub(context, state);
    }
  }

  Widget _buildPersonalHub(BuildContext context, FamilyHubState state) {
    final urlCtrl = TextEditingController(text: state.backendUrl);
    final personalCount = state.expenses.where((e) => !e.isShared).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        SoftSurfaceCard(
          padding: const EdgeInsets.all(22),
          child: Column(
            children: const [
              PersonMonogramAvatar(
                name: 'Nguyễn Hùng',
                size: 68,
                startColor: AppTheme.accentIndigo,
                endColor: AppTheme.royalIndigo,
              ),
              SizedBox(height: 12),
              Text(
                'Nguyễn Hùng',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'hung.nguyen@familyhub.vn • 0987.654.321',
                style: TextStyle(fontSize: 13, color: AppTheme.inkMuted),
              ),
              SizedBox(height: 12),
              StatusPill(
                label: 'Lưu trữ SQLite Offline-First Đang Bật',
                icon: Icons.storage_rounded,
                backgroundColor: Color(0xFFD1FAE5),
                textColor: AppTheme.primaryEmeraldDark,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SoftSurfaceCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              ListTile(
                leading: const SoftIconBadge(
                  icon: Icons.lock_person_rounded,
                  color: AppTheme.primaryEmerald,
                ),
                title: const Text(
                  'Khoản chi riêng tư chưa chia sẻ',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                ),
                subtitle: Text(
                  '$personalCount mục chỉ hiển thị trong Sổ Cá Nhân',
                  style: const TextStyle(fontSize: 12.5),
                ),
                trailing: const Icon(Icons.chevron_right_rounded,
                    color: AppTheme.inkMuted),
                onTap: () => state.setTabIndex(2),
              ),
              const Divider(
                height: 1,
                indent: 68,
                endIndent: 16,
                color: AppTheme.borderNeutral,
              ),
              ListTile(
                leading: const SoftIconBadge(
                  icon: Icons.accessibility_new_rounded,
                  color: AppTheme.primaryAmber,
                ),
                title: const Text(
                  'Chế Độ Người Cao Tuổi',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                ),
                subtitle: const Text(
                  'Cỡ chữ lớn, tương phản cao & nút SOS 115',
                  style: TextStyle(fontSize: 12.5),
                ),
                trailing: Switch(
                  value: state.isSeniorMode,
                  activeThumbColor: AppTheme.primaryEmerald,
                  onChanged: (v) => state.toggleSeniorMode(v),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SoftSurfaceCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Đồng Bộ Máy Chủ (Giai đoạn 2 — Google Cloud)',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: urlCtrl,
                decoration: const InputDecoration(
                  labelText: 'Backend Base URL',
                ),
                onSubmitted: (v) => state.setBackendUrl(v),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonalIcon(
                  icon: _checkingServer
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.cloud_sync_rounded),
                  label: const Text('Kiểm Tra Kết Nối /health'),
                  onPressed: _checkingServer
                      ? null
                      : () {
                          state.setBackendUrl(urlCtrl.text);
                          _testBackendHealth(state);
                        },
                ),
              ),
              if (_serverHealthStatus != null) ...[
                const SizedBox(height: 10),
                Text(
                  _serverHealthStatus!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppTheme.primaryEmeraldDark,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFamilyHub(BuildContext context, FamilyHubState state) {
    final familyRoster = [
      (name: 'Nguyễn Hùng', detail: 'Chồng • Chủ hộ', role: 'Quản trị'),
      (name: 'Trần Thị Mai', detail: 'Vợ • Quản trị Quỹ', role: 'Quỹ chung'),
      (name: 'Nguyễn Minh An', detail: 'Con trai • Lớp 7', role: 'Học tập'),
      (name: 'Bé Bắp', detail: '18 tháng tuổi', role: 'Tiêm chủng'),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        const SectionHeader(
          title: 'Tổ Ấm Nhỏ (Hùng & Mai)',
          trailing: StatusPill(
            label: '4 Thành viên',
            backgroundColor: Color(0xFFE0F2FE),
            textColor: Color(0xFF0369A1),
          ),
        ),
        const SizedBox(height: 12),
        SoftSurfaceCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              for (var i = 0; i < familyRoster.length; i++) ...[
                if (i > 0)
                  const Divider(
                    height: 1,
                    indent: 68,
                    endIndent: 16,
                    color: AppTheme.borderNeutral,
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      PersonMonogramAvatar(
                        name: familyRoster[i].name,
                        size: 42,
                        startColor: i.isEven
                            ? AppTheme.primaryEmerald
                            : AppTheme.accentSky,
                        endColor: i.isEven
                            ? AppTheme.primaryEmeraldDark
                            : AppTheme.royalIndigo,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              familyRoster[i].name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14.5,
                              ),
                            ),
                            Text(
                              familyRoster[i].detail,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppTheme.inkMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      StatusPill(
                        label: familyRoster[i].role,
                        backgroundColor: AppTheme.surfaceSubtle,
                        textColor: AppTheme.inkSecondary,
                        fontSize: 11,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),

        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              colors: [Color(0xFF92400E), Color(0xFFD97706)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: AppTheme.coloredShadow(AppTheme.primaryAmber),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: CustomPaint(
              painter: const HeritagePatternPainter(),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const StatusPill(
                      label: 'CÂY PHẢ HỆ DÒNG HỌ • DUAL-VIEW',
                      backgroundColor: Color(0x33FFFFFF),
                      textColor: Colors.white,
                      fontSize: 10.5,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Đại Tộc Nguyễn Văn (Chi 2)',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${state.genealogy.members.length} hồ sơ số hóa xuyên thế hệ. Dữ liệu tài chính & bệnh án Tổ Ấm được tách biệt hoàn toàn khỏi cấp Dòng họ.',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.white.withValues(alpha: 0.88),
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: AppTheme.primaryAmberDark,
                        ),
                        icon: const Icon(Icons.account_tree_rounded),
                        label: const Text('Mở Cây Phả Hệ & Mạng Lưới 360°'),
                        onPressed: () => state.setSpace(AppSpace.clan),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildClanHub(BuildContext context, FamilyHubState state) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
          child: SoftSurfaceCard(
            padding: const EdgeInsets.all(14),
            color: Colors.white,
            child: Row(
              children: [
                const SoftIconBadge(
                  icon: Icons.account_balance_rounded,
                  color: AppTheme.primaryAmberDark,
                  size: 44,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Đại Tộc Nguyễn Văn — Chi 2',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15.5,
                        ),
                      ),
                      Text(
                        'Trưởng họ: Bác Cả Nguyễn Khắc Cường • ${state.genealogy.members.length} hồ sơ',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.primaryAmberDark,
                        ),
                      ),
                    ],
                  ),
                ),
                if (state.isModuleEnabled(OptionalModule.genealogyBook))
                  IconButton.filledTonal(
                    icon: _exportingPdf
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.picture_as_pdf_rounded),
                    tooltip: 'Xuất Sách Gia Phả PDF',
                    onPressed: _exportingPdf
                        ? null
                        : () => _showGenealogyBookSummary(context, state),
                  ),
              ],
            ),
          ),
        ),
        const Expanded(
          child: GenealogyDualView(),
        ),
      ],
    );
  }
}
