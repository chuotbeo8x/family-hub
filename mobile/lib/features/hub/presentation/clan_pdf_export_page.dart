import 'package:flutter/material.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/lunar_calendar.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/utils/hub_clock.dart';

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
  int _selectedYear = hubNow().year;
  bool _includeHeritageAppendix = true;
  bool _exporting = false;

  Future<void> _exportNow() async {
    final state = widget.state;
    final clanCfg = state.spaceSettings(AppSpace.clan);
    final clanName = state.spaceTitleFor(AppSpace.clan);
    setState(() => _exporting = true);
    try {
      if (_selectedKind == _ClanPdfKind.genealogyBook) {
        final appendix = _includeHeritageAppendix
            ? state
                .heritageArticlesForSpace(AppSpace.clan)
                .where((a) =>
                    a.category == 'Gia phong' || a.category == 'Ký ức') // l10n-ignore: saved value
                .map((a) => (
                      title: a.title,
                      author: a.author,
                      content: a.content,
                    ))
                .toList()
            : const <({String title, String author, String content})>[];
        await NativeActionsService.generateAndShareGenealogyPdf(
          clanName: clanName,
          members: state.genealogy.bookOrder(clanCfg.clanSide),
          preface: clanCfg.genealogyBookPreface,
          clanHeadName: state.clanHeadDisplayName,
          hometown: clanCfg.clanHometown,
          heritageAppendix: appendix,
          anniversaryCustom: state.anniversaryCustom,
          shareImmediately: true,
        );
      } else {
        await NativeActionsService.generateAndShareAnniversaryCalendarPdf(
          clanName: clanName,
          members: state.genealogy.bookOrder(clanCfg.clanSide),
          year: _selectedYear,
          clanHeadName: state.clanHeadDisplayName,
          hometown: clanCfg.clanHometown,
          anniversaryCustom: state.anniversaryCustom,
          shareImmediately: true,
        );
      }
      if (!mounted) return;
      showHubSnackBar(context, context.l10n.clanPdfSaved);
    } catch (e, stack) {
      // Keep the technical detail for debugging; people only need to know
      // it did not work and how to try again.
      debugPrint('PDF export failed: $e\n$stack');
      if (!mounted) return;
      showHubSnackBar(
        context,
        context.l10n.clanPdfFailed,
        icon: Icons.error_outline_rounded,
        accentColor: const Color(0xFFFDA4AF),
        actionLabel: context.l10n.commonRetry,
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
    final members = state.genealogy.bookOrder(clanCfg.clanSide);
    final deceased = members
        .where((m) =>
            !m.isAlive &&
            m.deathLunarDay != null &&
            m.deathLunarMonth != null)
        .toList();

    final anniversaryPreview = deceased.expand((m) {
      return VietnameseLunarCalendar.anniversariesInSolarYear(
        m.deathLunarDay!,
        m.deathLunarMonth!,
        m.deathLunarLeap,
        _selectedYear,
        custom: state.anniversaryCustom,
      ).map((solar) => (
            member: m,
            solar: solar,
            weekday: weekdayName(solar.toDateTime().weekday, context.l10n),
          ));
    }).toList()
      ..sort((a, b) => a.solar.toDateTime().compareTo(b.solar.toDateTime()));

    final currentYear = hubNow().year;
    final yearOptions = [currentYear, currentYear + 1, currentYear + 2];
    final l10n = context.l10n;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.clanPdfTitle),
      ),
      body: SafeArea(
        child: ListView(
          padding: hubPagePadding(context, top: 12, bottom: 36),
          children: [
            SectionHeader(title: l10n.clanPdfChooseKind),
            const SizedBox(height: HubSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: _exportOptionCard(
                    selected: _selectedKind == _ClanPdfKind.genealogyBook,
                    icon: Icons.menu_book_rounded,
                    color: AppTheme.primaryEmeraldDark,
                    title: l10n.clanPdfBook,
                    subtitle: l10n.clanPdfBookHint(members.length),
                    onTap: () => setState(
                        () => _selectedKind = _ClanPdfKind.genealogyBook),
                  ),
                ),
                const SizedBox(width: HubSpacing.xs),
                Expanded(
                  child: _exportOptionCard(
                    selected: _selectedKind == _ClanPdfKind.anniversaryCalendar,
                    icon: Icons.event_note_rounded,
                    color: AppTheme.primaryAmberDark,
                    title: l10n.clanPdfCalendar,
                    subtitle: l10n.clanPdfCalendarHint(deceased.length),
                    onTap: () => setState(
                        () => _selectedKind = _ClanPdfKind.anniversaryCalendar),
                  ),
                ),
              ],
            ),
            const SizedBox(height: HubSpacing.md),
            if (_selectedKind == _ClanPdfKind.genealogyBook) ...[
              HubFormSection(
                title: l10n.clanPdfBookContents,
                children: [
                  Text(
                    state.spaceTitleFor(AppSpace.clan),
                    style: const TextStyle(
                      fontSize: HubFontSize.title,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xxs),
                  Text(
                    [
                      if (state.clanHeadDisplayName.isNotEmpty)
                        l10n.commonClanHeadLine(state.clanHeadDisplayName),
                      l10n.clanPdfHometown(clanCfg.clanHometown),
                    ].join('\n'),
                    style: TextStyle(
                      fontSize: HubFontSize.small,
                      height: 1.45,
                      color: AppTheme.muted(context),
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xs),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      l10n.clanPdfIncludeHeritage,
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    value: _includeHeritageAppendix,
                    onChanged: (v) =>
                        setState(() => _includeHeritageAppendix = v),
                  ),
                ],
              ),
              const SizedBox(height: HubSpacing.md),
              HubFormSection(
                title: l10n.clanPdfPreviewPeople(members.length),
                children: [
                  for (var i = 0; i < members.length; i++) ...[
                    if (i > 0) const Divider(height: 16),
                    Text(
                      members[i].name,
                      style: const TextStyle(
                        fontSize: HubFontSize.body,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: HubSpacing.xxs),
                    Text(
                      '${l10n.commonGeneration(members[i].generation)} • ${members[i].relation} • ${members[i].branch}'
                      '${!members[i].isAlive && members[i].deathAnniversaryLunar != null ? ' • ${l10n.commonAnniversaryShort(members[i].deathAnniversaryLunar!)}' : ''}',
                      style: TextStyle(
                        fontSize: HubFontSize.small,
                        color: AppTheme.muted(context),
                      ),
                    ),
                  ],
                ],
              ),
            ] else ...[
              HubFormSection(
                title: l10n.clanPdfChooseYear,
                children: [
                  Wrap(
                    spacing: 8,
                    children: yearOptions
                        .map((y) => ChoiceChip(
                              label: Text(l10n.commonYearN(y)),
                              selected: _selectedYear == y,
                              onSelected: (_) =>
                                  setState(() => _selectedYear = y),
                            ))
                        .toList(),
                  ),
                  const SizedBox(height: HubSpacing.xs),
                  Text(
                    l10n.clanPdfSortedBySolar(_selectedYear),
                    style: TextStyle(
                      fontSize: HubFontSize.small,
                      height: 1.45,
                      color: AppTheme.muted(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: HubSpacing.md),
              HubFormSection(
                title: l10n.clanPdfPreviewDays(anniversaryPreview.length),
                children: anniversaryPreview.isEmpty
                    ? [
                        Text(
                          l10n.clanPdfNoAnniversaries,
                          style: TextStyle(color: AppTheme.muted(context)),
                        ),
                      ]
                    : [
                        for (var i = 0; i < anniversaryPreview.length; i++) ...[
                          if (i > 0) const Divider(height: 18),
                          Text(
                            l10n.clanPdfAnniversaryTitle(
                              anniversaryPreview[i].member.relation,
                              anniversaryPreview[i].member.name,
                            ),
                            style: const TextStyle(
                              fontSize: HubFontSize.body,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: HubSpacing.xxs),
                          Text(
                            l10n.clanPdfLunarSolarLine(
                              anniversaryPreview[i].member.deathAnniversaryLunar ?? '-',
                              anniversaryPreview[i].weekday,
                              anniversaryPreview[i].solar.formatted,
                            ),
                            style: const TextStyle(
                              fontSize: HubFontSize.small,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.primaryAmberDark,
                            ),
                          ),
                          Text(
                            '${anniversaryPreview[i].member.branch} • ${l10n.commonGeneration(anniversaryPreview[i].member.generation)}',
                            style: TextStyle(
                              fontSize: HubFontSize.caption,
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
                    ? l10n.clanPdfShareBook
                    : l10n.clanPdfShareCalendar(_selectedYear),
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
    return HubClickable(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(HubSpacing.md),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.12)
              : AppTheme.cardColor(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? Colors.transparent : AppTheme.border(context),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SoftIconBadge(icon: icon, color: color, size: 40),
            const SizedBox(height: HubSpacing.xs),
            Text(
              title,
              style: TextStyle(
                fontSize: HubFontSize.body,
                fontWeight: FontWeight.w700,
                color: selected ? color : AppTheme.ink(context),
              ),
            ),
            const SizedBox(height: HubSpacing.xxs),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: HubFontSize.caption,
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
