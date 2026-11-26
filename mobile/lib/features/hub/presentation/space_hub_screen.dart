import 'package:flutter/material.dart';
import '../../../core/api/api_client.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../genealogy/presentation/genealogy_dual_view.dart';

/// Tab 4: Cá Nhân / Gia Đình / Dòng Họ (Hub Hồ Sơ & Phả Hệ) — Spec Section 4.4
/// Adapts dynamically to the active Space selected in the top context switcher.
class SpaceHubScreen extends StatefulWidget {
  const SpaceHubScreen({super.key});

  @override
  State<SpaceHubScreen> createState() => _SpaceHubScreenState();
}

class _SpaceHubScreenState extends State<SpaceHubScreen> {
  String? _serverHealthStatus;
  bool _checkingServer = false;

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
            'Kết nối thành công: ${res['service'] ?? 'family-hub-backend'} (${res['status']})';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _serverHealthStatus =
            'Đang chạy chế độ Offline-First (Chưa kết nối tới ${state.backendUrl})';
      });
    } finally {
      if (mounted) {
        setState(() => _checkingServer = false);
      }
    }
  }

  void _showGenealogyBookSummary(BuildContext context, FamilyHubState state) {
    final members = state.genealogy.members;
    final deceased = members.where((m) => !m.isAlive).toList();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bản Xem Trước Sách Gia Phả In Ấn'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'ĐẠI TỘC NGUYỄN VĂN — CHI 2',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              const SizedBox(height: 6),
              Text('Tổng số hồ sơ trong phả đồ: ${members.length} thành viên'),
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
            icon: const Icon(Icons.picture_as_pdf, size: 18),
            label: const Text('Xuất Bản Gia Phả'),
            onPressed: () {
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Đã tổng hợp hồ sơ Sách Gia Phả sẵn sàng in ấn!'),
                ),
              );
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
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: const [
                CircleAvatar(
                  radius: 34,
                  backgroundColor: AppTheme.primaryEmerald,
                  child: Text(
                    'H',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
                SizedBox(height: 10),
                Text(
                  'Nguyễn Hùng',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 4),
                Text(
                  'hung.nguyen@familyhub.vn • 0987.654.321',
                  style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                ),
                SizedBox(height: 8),
                Chip(
                  label: Text('Không Gian Cá Nhân Riêng Tư (RLS Isolated)'),
                  backgroundColor: Color(0xFFD1FAE5),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.lock_person, color: AppTheme.primaryEmerald),
                title: const Text('Khoản chi riêng tư chưa chia sẻ'),
                subtitle: Text('$personalCount mục chỉ hiển thị trong Sổ Cá Nhân'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => state.setTabIndex(2),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.accessibility_new, color: AppTheme.primaryAmber),
                title: const Text('Chế Độ Người Cao Tuổi (Cỡ chữ lớn & SOS)'),
                subtitle: const Text('Chuyển sang giao diện dễ nhìn cho Ông/Bà'),
                trailing: Switch(
                  value: state.isSeniorMode,
                  onChanged: (v) => state.toggleSeniorMode(v),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Kết Nối Máy Chủ Đồng Bộ (Google Cloud / Local API)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: urlCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Backend Base URL',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onSubmitted: (v) => state.setBackendUrl(v),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        icon: _checkingServer
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.cloud_sync),
                        label: const Text('Kiểm Tra Kết Nối /health'),
                        onPressed: _checkingServer
                            ? null
                            : () {
                                state.setBackendUrl(urlCtrl.text);
                                _testBackendHealth(state);
                              },
                      ),
                    ),
                  ],
                ),
                if (_serverHealthStatus != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _serverHealthStatus!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.primaryEmeraldDark,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFamilyHub(BuildContext context, FamilyHubState state) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Tổ Ấm Nhỏ (Hùng & Mai)',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                    ),
                    Chip(
                      label: Text('4 Thành Viên', style: TextStyle(fontSize: 11.5)),
                      backgroundColor: Color(0xFFE0F2FE),
                    ),
                  ],
                ),
                SizedBox(height: 12),
                _MemberRow(
                  name: 'Nguyễn Hùng (Chồng - Chủ hộ)',
                  role: 'Quản trị Gia đình',
                ),
                _MemberRow(
                  name: 'Trần Thị Mai (Vợ)',
                  role: 'Quản trị Quỹ chung',
                ),
                _MemberRow(
                  name: 'Nguyễn Minh An (Con trai - Lớp 7)',
                  role: 'Thành viên',
                ),
                _MemberRow(
                  name: 'Bé Bắp (18 tháng tuổi)',
                  role: 'Hồ sơ Tiêm chủng',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFFFFBEB), Color(0xFFFEF3C7)],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFF59E0B)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'CÂY PHẢ HỆ DÒNG HỌ (DUAL-VIEW)',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryAmberDark,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Thuộc Đại Tộc Nguyễn Văn (Chi 2)',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                'Hiện có ${state.genealogy.members.length} hồ sơ kết nối xuyên thế hệ. Dữ liệu tài chính & bệnh án của Tổ Ấm được tách biệt hoàn toàn khỏi cấp Dòng họ.',
                style: const TextStyle(fontSize: 13, color: Color(0xFF78350F)),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.primaryAmber,
                  ),
                  icon: const Icon(Icons.account_tree),
                  label: const Text('Mở Cây Phả Hệ Đại Tộc & Mạng Lưới 360°'),
                  onPressed: () => state.setSpace(AppSpace.clan),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildClanHub(BuildContext context, FamilyHubState state) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: Card(
            color: const Color(0xFFFFFBEB),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: Color(0xFFFCD34D)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  const Icon(
                    Icons.account_balance,
                    color: AppTheme.primaryAmberDark,
                    size: 30,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Đại Tộc Nguyễn Văn — Chi 2',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          'Trưởng họ: Bác Cả Nguyễn Khắc Cường • ${state.genealogy.members.length} hồ sơ số hóa',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF78350F),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (state.isModuleEnabled(OptionalModule.genealogyBook))
                    IconButton.filledTonal(
                      icon: const Icon(Icons.menu_book),
                      tooltip: 'Xuất Sách Gia Phả In Ấn',
                      onPressed: () => _showGenealogyBookSummary(context, state),
                    ),
                ],
              ),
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

class _MemberRow extends StatelessWidget {
  final String name;
  final String role;

  const _MemberRow({required this.name, required this.role});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              name,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
            ),
          ),
          Text(
            role,
            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }
}
