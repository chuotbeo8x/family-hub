import 'package:flutter/material.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/lunar_calendar.dart';
import '../../../core/widgets/hub_components.dart';

/// Opens the dedicated PDF export screen allowing users to choose between
/// exporting the Genealogy Book (Sách Gia Phả) or the Annual Anniversary Calendar (Lịch Giỗ Chạp).
void openClanPdfExportPage(BuildContext context, FamilyHubState state) {
  HubHaptics.selection();
  Navigator.of(context).push(
    HubPageRoute<void>(
      builder: (_) => ClanPdfExportPage(state: state),
    ),
  );
}

enum _ClanPdfKind { genealogyBook, anniversaryCalendar }

class ClanPdfExportPage extends StatefulWidget {
  final FamilyHubState state;
  const ClanPdfExportPage({super.key, required this.state});

  @override
  State<ClanPdfExportPage> createState() => _ClanPdfExportPageState();
}

class _ClanPdfExportPageState extends State<ClanPdfExportPage> {
  _ClanPdfKind _selectedKind = _ClanPdfKind.genealogyBook;
  int _selectedYear = DateTime.now().year;
  bool _includeHeritageAppendix = true;
  bool _exporting = false;

  Future<void> _exportNow() async {
    final state = widget.state;
    final clanCfg = state.spaceSettings(AppSpace.clan);
    final clanName = state.spaceTitleFor(AppSpace.clan);
    setState(() => _exporting = true);
    try {
      late final String filePath;
      if (_selectedKind == _ClanPdfKind.genealogyBook) {
        final appendix = _includeHeritageAppendix
            ? state
                .heritageArticlesForSpace(AppSpace.clan)
                .where((a) =>
                    a.category == 'Gia phong' || a.category == 'Ký ức')
                .map((a) => (
                      title: a.title,
                      author: a.author,
                      content: a.content,
                    ))
                .toList()
            : const <({String title, String author, String content})>[];
        filePath = await NativeActionsService.generateAndShareGenealogyPdf(
          clanName: clanName,
          members: state.genealogy.members,
          preface: clanCfg.genealogyBookPreface,
          clanHeadName: clanCfg.clanHeadName,
          hometown: clanCfg.clanHometown,
          heritageAppendix: appendix,
          shareImmediately: true,
        );
      } else {
        filePath =
            await NativeActionsService.generateAndShareAnniversaryCalendarPdf(
          clanName: clanName,
          members: state.genealogy.members,
          year: _selectedYear,
          clanHeadName: clanCfg.clanHeadName,
          hometown: clanCfg.clanHometown,
          shareImmediately: true,
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Đã xuất file PDF thành công: $filePath'),
        ),
      );
    } catch (e, stack) {
      // Keep the technical detail for debugging; people only need to know
      // it did not work and how to try again.
      debugPrint('PDF export failed: $e\n$stack');
      if (!mounted) return;
      showHubSnackBar(
        context,
        'Chưa xuất được file PDF. Bạn thử lại nhé.',
        icon: Icons.error_outline_rounded,
        accentColor: const Color(0xFFFDA4AF),
        actionLabel: 'Thử lại',
        onAction: _exportNow,
        duration: const Duration(seconds: 6),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final clanCfg = state.spaceSettings(AppSpace.clan);
    final members = state.genealogy.members;
    final deceased = members
        .where((m) =>
            !m.isAlive &&
            m.deathLunarDay != null &&
            m.deathLunarMonth != null)
        .toList();

    final anniversaryPreview = deceased.map((m) {
      final solar = VietnameseLunarCalendar.getDeathAnniversarySolar(
        m.deathLunarDay!,
        m.deathLunarMonth!,
        m.deathLunarLeap,
        _selectedYear,
      );
      return (
        member: m,
        solar: solar,
        weekday: VietnameseLunarCalendar.getWeekdayVietnamese(solar.toDateTime()),
      );
    }).toList()
      ..sort((a, b) => a.solar.toDateTime().compareTo(b.solar.toDateTime()));

    final currentYear = DateTime.now().year;
    final yearOptions = [currentYear, currentYear + 1, currentYear + 2];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Xuất PDF Dòng Họ'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 36),
          children: [
            const SectionHeader(title: 'Chọn loại tài liệu cần xuất'),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _exportOptionCard(
                    selected: _selectedKind == _ClanPdfKind.genealogyBook,
                    icon: Icons.menu_book_rounded,
                    color: AppTheme.primaryEmeraldDark,
                    title: 'Sách Gia Phả',
                    subtitle: '${members.length} hồ sơ các đời & lời tựa',
                    onTap: () => setState(
                        () => _selectedKind = _ClanPdfKind.genealogyBook),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _exportOptionCard(
                    selected: _selectedKind == _ClanPdfKind.anniversaryCalendar,
                    icon: Icons.event_note_rounded,
                    color: AppTheme.primaryAmberDark,
                    title: 'Lịch Giỗ Chạp',
                    subtitle: '${deceased.length} ngày giỗ Âm → Dương',
                    onTap: () => setState(
                        () => _selectedKind = _ClanPdfKind.anniversaryCalendar),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            if (_selectedKind == _ClanPdfKind.genealogyBook) ...[
              HubFormSection(
                title: 'Nội dung Sách Gia Phả',
                children: [
                  Text(
                    state.spaceTitleFor(AppSpace.clan),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Trưởng họ: ${clanCfg.clanHeadName}\nQuê quán: ${clanCfg.clanHometown}',
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.45,
                      color: AppTheme.muted(context),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Đính kèm phụ lục Nếp Nhà (Gia phong & Ký ức)',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    value: _includeHeritageAppendix,
                    onChanged: (v) =>
                        setState(() => _includeHeritageAppendix = v),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              HubFormSection(
                title: 'Xem trước danh sách phả đồ (${members.length} người)',
                children: [
                  for (var i = 0; i < members.length; i++) ...[
                    if (i > 0) const Divider(height: 16),
                    Text(
                      members[i].name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Đời ${members[i].generation} • ${members[i].relation} • ${members[i].branch}'
                      '${!members[i].isAlive && members[i].deathAnniversaryLunar != null ? " • Giỗ ${members[i].deathAnniversaryLunar}" : ""}',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppTheme.muted(context),
                      ),
                    ),
                  ],
                ],
              ),
            ] else ...[
              HubFormSection(
                title: 'Chọn năm quy đổi Dương lịch',
                children: [
                  Wrap(
                    spacing: 8,
                    children: yearOptions
                        .map((y) => ChoiceChip(
                              label: Text('Năm $y'),
                              selected: _selectedYear == y,
                              onSelected: (_) =>
                                  setState(() => _selectedYear = y),
                            ))
                        .toList(),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Bảng Lịch Giỗ Chạp năm $_selectedYear được sắp xếp sẵn theo thứ tự thời gian Dương lịch, thuận tiện in treo tại Nhà thờ Tổ hoặc gửi con cháu.',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.45,
                      color: AppTheme.muted(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              HubFormSection(
                title:
                    'Xem trước Lịch Giỗ năm $_selectedYear (${anniversaryPreview.length} ngày)',
                children: anniversaryPreview.isEmpty
                    ? [
                        Text(
                          'Chưa có thành viên nào có ngày giỗ Âm lịch trong Gia phả.',
                          style: TextStyle(color: AppTheme.muted(context)),
                        ),
                      ]
                    : [
                        for (var i = 0; i < anniversaryPreview.length; i++) ...[
                          if (i > 0) const Divider(height: 18),
                          Text(
                            'Giỗ ${anniversaryPreview[i].member.relation} — ${anniversaryPreview[i].member.name}',
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Âm lịch: ${anniversaryPreview[i].member.deathAnniversaryLunar ?? "-"}  •  Dương lịch: ${anniversaryPreview[i].weekday}, ${anniversaryPreview[i].solar.formatted}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.primaryAmberDark,
                            ),
                          ),
                          Text(
                            '${anniversaryPreview[i].member.branch} • Đời ${anniversaryPreview[i].member.generation}',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.muted(context),
                            ),
                          ),
                        ],
                      ],
              ),
            ],
            const SizedBox(height: 20),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: _selectedKind == _ClanPdfKind.genealogyBook
                    ? AppTheme.primaryEmeraldDark
                    : AppTheme.primaryAmberDark,
                minimumSize: const Size(double.infinity, 54),
              ),
              icon: _exporting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.picture_as_pdf_rounded),
              label: Text(
                _selectedKind == _ClanPdfKind.genealogyBook
                    ? 'Xuất & Chia sẻ Sách Gia Phả (PDF)'
                    : 'Xuất & Chia sẻ Lịch Giỗ Năm $_selectedYear (PDF)',
              ),
              onPressed: _exporting ? null : _exportNow,
            ),
          ],
        ),
      ),
    );
  }

  Widget _exportOptionCard({
    required bool selected,
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.12)
              : AppTheme.cardColor(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? color : AppTheme.borderNeutral,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SoftIconBadge(icon: icon, color: color, size: 40),
            const SizedBox(height: 10),
            Text(
              title,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: selected ? color : AppTheme.ink(context),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                color: AppTheme.muted(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
