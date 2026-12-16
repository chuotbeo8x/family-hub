import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:image_picker/image_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/l10n/app_locale.dart';
import '../../../core/media/media_pick_helper.dart';
import '../../../core/media/media_refs.dart';
import '../../../core/services/platform_file_share.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/widgets/usage_limit_sheet.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import '../../../core/widgets/hub_detail_sheet.dart';
import '../../../core/widgets/hub_remote_image.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/member_picker.dart';
import '../../settings/presentation/clan_roles.dart';
import '../../../core/utils/hub_clock.dart';

// Khuyến học (DEC-016): one round per school year with a deadline, an
// award day and the clan fund campaign that pays. Anyone sends an
// achievement (with the certificate photo); the board approves with the
// round's rate for that kind, or returns it with a reason and the sender
// fixes and resends. Handing a reward over writes the expense in the
// fund's ledger. The honour list of a round prints as a PDF.

void _showPhoto(BuildContext context, String path) => showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        final maxHeight = MediaQuery.sizeOf(dialogCtx).height * 0.85;
        return HubEscShortcut(
          trapFocusScope: true,
          onEscape: () => Navigator.of(dialogCtx).maybePop(),
          child: Dialog(
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 720,
                maxHeight: maxHeight,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: EdgeInsets.only(
                        top: HubSpacing.xxs,
                        right: HubSpacing.xxs,
                      ),
                      child: CloseButton(),
                    ),
                  ),
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        HubSpacing.md,
                        0,
                        HubSpacing.md,
                        HubSpacing.md,
                      ),
                      child: HubRemoteImage(
                        pathOrRef: path,
                        fit: BoxFit.contain,
                        fallback: Padding(
                          padding: const EdgeInsets.all(HubSpacing.lg),
                          child: Text(context.l10n.commonCannotOpenImage),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

Widget _photoField(
  BuildContext ctx,
  FamilyHubState state,
  String recordId,
  String? photo,
  ValueChanged<String?> onChanged,
) =>
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (photo != null) ...[
          HubClickable(
            borderRadius: HubRadius.mdAll,
            onTap: () => _showPhoto(ctx, photo),
            child: HubRemoteImage(
              pathOrRef: photo,
              height: 160,
              fit: BoxFit.cover,
              borderRadius: HubRadius.mdAll,
              fallback: const SizedBox(height: 40),
            ),
          ),
          TextButton(onPressed: () => onChanged(null), child: Text(ctx.l10n.commonRemovePhoto)),
        ],
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text(ctx.l10n.commonTakePhoto),
              onPressed: () async {
                final ref = await MediaPickHelper.pickAndStageImage(
                  ctx,
                  state: state,
                  source: ImageSource.camera,
                  spaceScope: 'clan',
                  spaceId: state.cloudClanId,
                  category: 'scholarship',
                  recordId: recordId,
                  fieldName: 'photoPath',
                );
                if (ref != null) onChanged(ref);
              },
            ),
          ),
          HubGap.xs,
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.photo_library_outlined),
              label: Text(ctx.l10n.commonChoosePhoto),
              onPressed: () async {
                final ref = await MediaPickHelper.pickAndStageImage(
                  ctx,
                  state: state,
                  source: ImageSource.gallery,
                  spaceScope: 'clan',
                  spaceId: state.cloudClanId,
                  category: 'scholarship',
                  recordId: recordId,
                  fieldName: 'photoPath',
                );
                if (ref != null) onChanged(ref);
              },
            ),
          ),
        ]),
      ],
    );

/// The kind of achievement, picked from a bottom sheet (with the round's
/// reward shown under each kind when [round] is given).
Widget _categoryChips(BuildContext context, String value, ValueChanged<String> onChanged, {ScholarshipRound? round}) =>
    HubSelectField<String>(
      label: context.l10n.scholarAchievement,
      sheetTitle: context.l10n.scholarPickAchievement,
      searchable: false,
      leadingIcon: Icons.workspace_premium_outlined,
      value: value,
      options: [
        for (final c in scholarshipCategories)
          HubSelectOption(
            value: c.id,
            label: scholarshipCategoryLabel(c.id, context.l10n),
            subtitle: c.id == 'khac'
                ? context.l10n.scholarBoardDecides
                : (round == null ? null : context.l10n.scholarRewardOf(formatVnd(round.rateFor(c.id)))),
          ),
      ],
      onChanged: (x) {
        if (x != null) onChanged(x);
      },
    );

// ===========================================================================
// MAIN VIEW
// ===========================================================================

class ScholarshipView extends StatefulWidget {
  final bool embedded;
  const ScholarshipView({super.key, this.embedded = false});

  @override
  State<ScholarshipView> createState() => _ScholarshipViewState();
}

class _ScholarshipViewState extends State<ScholarshipView> {
  String? _selectedPastRoundId;
  String? _selectedSubmissionId;
  String? _selectedAwardId;

  List<Widget> _buildSubmittedList(
    BuildContext context,
    FamilyHubState state,
    List<ScholarshipSubmission> mine,
  ) =>
      [
        HubGap.md,
        SectionHeader(title: context.l10n.scholarYourSubmissions),
        HubGap.xs,
        HubListGroup(children: [
          for (final s in mine)
            HubListRow(
              icon: s.status == 'rejected'
                  ? Icons.info_outline_rounded
                  : Icons.hourglass_top_rounded,
              iconColor: s.status == 'rejected'
                  ? HubColors.danger(context).fg
                  : HubColors.warning(context).fg,
              title: '${s.studentName} · ${s.titleIn(context.l10n)}',
              subtitle: s.status == 'rejected'
                  ? (s.reviewNote.isEmpty
                      ? context.l10n.scholarReturned
                      : context.l10n.scholarReturnedWithNote(s.reviewNote))
                  : context.l10n.scholarPending,
              trailing: !state.canSubmitScholarship
                  ? null
                  : (s.status == 'rejected'
                      ? HubRowAction(
                          label: context.l10n.scholarEditResend,
                          onPressed: () =>
                              showScholarshipSubmitForm(context, resubmit: s),
                        )
                      : HubRowAction(
                          label: context.l10n.scholarWithdraw,
                          outlined: true,
                          onPressed: () async {
                            final ok = await confirmDeleteDialog(
                              context,
                              title: context.l10n.scholarWithdrawTitle(s.studentName),
                              message:
                                  context.l10n.scholarWithdrawMessage,
                              confirmLabel: context.l10n.scholarWithdraw,
                            );
                            if (!ok || !context.mounted) return;
                            state.withdrawScholarship(s.id);
                          },
                        )),
            ),
        ]),
      ];

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final board = state.canReviewScholarship;
    final round = state.openScholarshipRound;
    final pending =
        board ? state.pendingScholarships : const <ScholarshipSubmission>[];
    final mine = state.myScholarshipSubmissions
        .where((s) => s.status != 'approved')
        .toList();
    final current =
        round == null ? const <ScholarshipAward>[] : state.awardsInRound(round.id);
    final past = state.scholarshipRounds.where((r) => r.id != round?.id).toList();
    final loose = state.awardsWithoutRound;

    ScholarshipSubmission? selectedSubmission;
    if (_selectedSubmissionId != null) {
      for (final s in pending) {
        if (s.id == _selectedSubmissionId) {
          selectedSubmission = s;
          break;
        }
      }
    }
    ScholarshipRound? selectedPastRound;
    if (_selectedPastRoundId != null) {
      for (final r in past) {
        if (r.id == _selectedPastRoundId) {
          selectedPastRound = r;
          break;
        }
      }
    }
    final displayedAwards = selectedPastRound != null
        ? state.awardsInRound(selectedPastRound.id)
        : current;
    ScholarshipAward? selectedAward;
    if (selectedSubmission == null && _selectedAwardId != null) {
      for (final a in displayedAwards) {
        if (a.id == _selectedAwardId) {
          selectedAward = a;
          break;
        }
      }
      selectedAward ??= state.scholarshipAwards
          .where((a) => a.id == _selectedAwardId)
          .firstOrNull;
    }

    return HubListDetail(
      expandedListWidth: 380,
      largeListWidth: 420,
      forceSinglePane: widget.embedded,
      onCloseDetail: (_selectedSubmissionId != null ||
              _selectedAwardId != null ||
              _selectedPastRoundId != null)
          ? () => setState(() {
                _selectedSubmissionId = null;
                _selectedAwardId = null;
                _selectedPastRoundId = null;
              })
          : null,
      listBuilder: (listCtx, isSplit) {
        if (!isSplit) {
          return ListView(
            padding: hubPagePadding(listCtx, top: 12, bottom: 32),
            children: [
              ClanModuleLockedBanner(moduleName: context.l10n.scholarModuleName),
              ClanDutyHoldersLine(state: state, duty: ClanDuty.scholarship),
              HubGap.sm,
              if (round != null)
                _RoundCard(round: round)
              else
                _NoRoundCard(board: board),
              HubGap.md,
              _SubmitArea(state: state),
              if (board) ...[
                HubGap.xs,
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 46)),
                  icon: const Icon(Icons.edit_note_rounded),
                  label: Text(context.l10n.scholarAddDirect),
                  onPressed: () => showAwardForm(listCtx),
                ),
              ],
              if (pending.isNotEmpty) ...[
                HubGap.md,
                SectionHeader(
                    title: context.l10n.scholarAwaitingBoard(pending.length)),
                HubGap.xs,
                HubListGroup(children: [
                  for (final s in pending) ScholarshipReviewRow(submission: s),
                ]),
              ],
              if (mine.isNotEmpty) ..._buildSubmittedList(listCtx, state, mine),
              HubGap.md,
              SectionHeader(
                  title: round == null
                      ? context.l10n.scholarHonourBoard
                      : context.l10n.scholarHonourBoardYear(round.schoolYear, current.length)),
              HubGap.xs,
              if (current.isEmpty)
                Text(context.l10n.scholarNoOneThisRound,
                    style: HubText.bodySmall(listCtx))
              else
                _AwardList(awards: current),
              if (past.isNotEmpty || loose.isNotEmpty) ...[
                HubGap.md,
                SectionHeader(title: context.l10n.scholarPastRounds),
                HubGap.xs,
                if (past.isNotEmpty)
                  HubListGroup(children: [
                    for (final r in past)
                      Builder(builder: (_) {
                        final t = state.scholarshipTotals(r.id);
                        return HubListRow(
                          icon: Icons.emoji_events_outlined,
                          iconColor: AppTheme.primaryAmber,
                          title: context.l10n.scholarRoundYear(r.schoolYear),
                          subtitle:
                              context.l10n.scholarAwardedLine(t.count, state.maskedVnd(t.awarded)),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => Navigator.of(listCtx).push(
                            HubPageRoute<void>(
                              builder: (_) => ScholarshipRoundScreen(roundId: r.id),
                            ),
                          ),
                        );
                      }),
                  ]),
                if (loose.isNotEmpty) ...[
                  if (past.isNotEmpty) HubGap.sm,
                  _AwardList(awards: loose),
                ],
              ],
            ],
          );
        }

        final backToCurrent = selectedPastRound != null
            ? () => setState(() {
                  _selectedPastRoundId = null;
                  _selectedAwardId = null;
                })
            : null;

        return ListView(
          padding: const EdgeInsets.fromLTRB(
            HubSpacing.md,
            12,
            HubSpacing.md,
            32,
          ),
          children: [
            ClanModuleLockedBanner(moduleName: context.l10n.scholarModuleName),
            ClanDutyHoldersLine(state: state, duty: ClanDuty.scholarship),
            HubGap.sm,
            if (round != null)
              _RoundCard(round: round, onTap: backToCurrent)
            else
              _NoRoundCard(board: board, onTap: backToCurrent),
            if (selectedPastRound != null) ...[
              HubGap.xs,
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.arrow_back_rounded, size: 16),
                  label: Text(context.l10n.scholarBackToCurrent),
                  onPressed: backToCurrent,
                ),
              ),
            ],
            HubGap.md,
            _SubmitArea(state: state),
            if (board) ...[
              HubGap.xs,
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 46)),
                icon: const Icon(Icons.edit_note_rounded),
                label: Text(context.l10n.scholarAddDirect),
                onPressed: () => showAwardForm(listCtx),
              ),
            ],
            if (pending.isNotEmpty) ...[
              HubGap.md,
              SectionHeader(
                  title: context.l10n.scholarAwaitingBoard(pending.length)),
              HubGap.xs,
              HubListGroup(children: [
                for (final s in pending)
                  ScholarshipReviewRow(
                    submission: s,
                    selected: selectedSubmission?.id == s.id,
                    onTap: () => setState(() {
                      _selectedSubmissionId = s.id;
                      _selectedAwardId = null;
                    }),
                  ),
              ]),
            ],
            if (mine.isNotEmpty) ..._buildSubmittedList(listCtx, state, mine),
            if (past.isNotEmpty) ...[
              HubGap.md,
              SectionHeader(title: context.l10n.scholarPastRounds),
              HubGap.xs,
              HubListGroup(children: [
                for (final r in past)
                  Builder(builder: (_) {
                    final t = state.scholarshipTotals(r.id);
                    final isSelected = selectedPastRound?.id == r.id;
                    return HubListRow(
                      icon: Icons.emoji_events_outlined,
                      iconColor: AppTheme.primaryAmber,
                      title: context.l10n.scholarRoundYear(r.schoolYear),
                      subtitle:
                          context.l10n.scholarAwardedLine(t.count, state.maskedVnd(t.awarded)),
                      highlight: isSelected
                          ? HubColors.accent(listCtx, AppTheme.primaryAmber)
                          : null,
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => setState(() {
                        _selectedPastRoundId = r.id;
                        _selectedSubmissionId = null;
                        _selectedAwardId = null;
                      }),
                    );
                  }),
              ]),
            ],
          ],
        );
      },
      detailPane: Builder(
        builder: (detailCtx) {
          final pastTotals = selectedPastRound == null
              ? null
              : state.scholarshipTotals(selectedPastRound.id);
          final initialReward = selectedSubmission == null
              ? 0
              : ((state.scholarshipRoundById(selectedSubmission.roundId) ??
                          round)
                      ?.rateFor(selectedSubmission.category) ??
                  0);
          return ListView(
            padding: hubPagePadding(detailCtx, top: 12, bottom: 32),
            children: [
              if (selectedSubmission != null) ...[
                _InlineSubmissionReviewCard(
                  submission: selectedSubmission,
                  initialReward: initialReward,
                  onClose: () => setState(() => _selectedSubmissionId = null),
                ),
                HubGap.md,
              ] else if (selectedAward != null) ...[
                _InlineAwardDetailCard(
                  award: selectedAward,
                  onClose: () => setState(() => _selectedAwardId = null),
                ),
                HubGap.md,
              ],
              if (selectedPastRound != null && pastTotals != null) ...[
                SoftSurfaceCard(
                  padding: const EdgeInsets.all(HubSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              context.l10n.scholarRoundYear(selectedPastRound.schoolYear),
                              style: HubText.heading(detailCtx),
                            ),
                          ),
                          TextButton.icon(
                            icon:
                                const Icon(Icons.arrow_back_rounded, size: 18),
                            label: Text(context.l10n.scholarToCurrent),
                            onPressed: () => setState(() {
                              _selectedPastRoundId = null;
                              _selectedAwardId = null;
                            }),
                          ),
                        ],
                      ),
                      HubGap.xxs,
                      Text(
                        [
                          context.l10n.scholarAwardedLine(pastTotals.count, state.maskedVnd(pastTotals.awarded)),
                          if (pastTotals.waiting > 0) context.l10n.scholarWaitingPart(state.maskedVnd(pastTotals.waiting)),
                        ].join(' · '),
                        style: HubText.bodySmall(detailCtx),
                      ),
                      HubGap.sm,
                      Wrap(
                        spacing: HubSpacing.xs,
                        runSpacing: HubSpacing.xs,
                        children: [
                          OutlinedButton.icon(
                            icon: const Icon(Icons.picture_as_pdf_outlined,
                                size: 18),
                            label: Text(context.l10n.scholarPrintHonourList),
                            onPressed: () => exportHonourListPdf(
                                detailCtx, selectedPastRound!),
                          ),
                          if (board)
                            OutlinedButton.icon(
                              icon: const Icon(Icons.tune_rounded, size: 18),
                              label: Text(context.l10n.scholarRoundSettings),
                              onPressed: () => showRoundForm(detailCtx,
                                  existing: selectedPastRound),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                HubGap.md,
                SectionHeader(
                  title:
                      context.l10n.scholarHonourBoardYear(selectedPastRound.schoolYear, displayedAwards.length),
                ),
                HubGap.xs,
                if (displayedAwards.isEmpty)
                  Text(context.l10n.scholarRoundEmpty,
                      style: HubText.bodySmall(detailCtx))
                else
                  _AwardList(
                    awards: displayedAwards,
                    selectedAwardId: selectedAward?.id,
                    onSelect: (a) => setState(() {
                      _selectedAwardId = a.id;
                      _selectedSubmissionId = null;
                    }),
                  ),
              ] else ...[
                SectionHeader(
                  title: round == null
                      ? context.l10n.scholarHonourBoard
                      : context.l10n.scholarHonourBoardYear(round.schoolYear, current.length),
                ),
                HubGap.xs,
                if (current.isEmpty)
                  Text(context.l10n.scholarNoOneThisRound,
                      style: HubText.bodySmall(detailCtx))
                else
                  _AwardList(
                    awards: current,
                    selectedAwardId: selectedAward?.id,
                    onSelect: (a) => setState(() {
                      _selectedAwardId = a.id;
                      _selectedSubmissionId = null;
                    }),
                  ),
                if (loose.isNotEmpty) ...[
                  HubGap.md,
                  SectionHeader(title: detailCtx.l10n.scholarPastRounds),
                  HubGap.xs,
                  _AwardList(
                    awards: loose,
                    selectedAwardId: selectedAward?.id,
                    onSelect: (a) => setState(() {
                      _selectedAwardId = a.id;
                      _selectedSubmissionId = null;
                    }),
                  ),
                ],
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Nút nộp thành tích, chỉ khi đợt đang mở và còn hạn. Hết hạn thì ghi rõ;
/// chưa mở đợt thì thẻ "Chưa mở đợt" ở trên đã nói, không hiện gì thêm.
class _SubmitArea extends StatelessWidget {
  final FamilyHubState state;
  const _SubmitArea({required this.state});

  @override
  Widget build(BuildContext context) {
    if (!state.canSubmitScholarship) return const SizedBox.shrink();
    final closed = state.scholarshipSubmitClosedReason();
    if (closed == null) {
      return FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size(double.infinity, 50)),
        icon: const Icon(Icons.workspace_premium_outlined),
        label: Text(context.l10n.scholarSubmit),
        onPressed: () => showScholarshipSubmitForm(context),
      );
    }
    if (state.openScholarshipRound == null) return const SizedBox.shrink();
    return Row(
      children: [
        Icon(Icons.event_busy_outlined, size: 18, color: AppTheme.muted(context)),
        const SizedBox(width: HubSpacing.xs),
        Expanded(
          child: Text(context.l10n.scholarClosedLine(closed), style: HubText.bodySmall(context)),
        ),
      ],
    );
  }
}

class _NoRoundCard extends StatelessWidget {
  final bool board;
  final VoidCallback? onTap;
  const _NoRoundCard({required this.board, this.onTap});

  @override
  Widget build(BuildContext context) => SoftSurfaceCard(
        padding: const EdgeInsets.all(HubSpacing.md),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l10n.scholarNoRound, style: HubText.title(context).copyWith(fontWeight: FontWeight.w700)),
            HubGap.xxs,
            Text(
              board
                  ? context.l10n.scholarNoRoundBoard
                  : context.l10n.scholarNoRoundMember,
              style: HubText.bodySmall(context),
            ),
            if (board) ...[
              HubGap.sm,
              FilledButton.tonal(onPressed: () => showRoundForm(context), child: Text(context.l10n.scholarOpenNewRound)),
            ],
          ],
        ),
      );
}

class _RoundCard extends StatelessWidget {
  final ScholarshipRound round;
  final VoidCallback? onTap;
  const _RoundCard({required this.round, this.onTap});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final t = state.scholarshipTotals(round.id);
    final waitingCount = (state.canReviewScholarship
            ? state.pendingScholarships
            : state.myScholarshipSubmissions.where((s) => s.status == 'pending'))
        .where((s) => s.roundId == round.id)
        .length;
    final campaign = round.fundCampaignId.isEmpty ? null : state.fundCampaignById(round.fundCampaignId);
    final balance = campaign == null ? null : state.fundTotals(campaign.id).balance;
    return SoftSurfaceCard(
      padding: const EdgeInsets.all(HubSpacing.md),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SoftIconBadge(icon: Icons.emoji_events_rounded, color: AppTheme.primaryAmber, size: 44),
              HubGap.sm,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.l10n.scholarRoundTitle(round.schoolYear),
                        style: HubText.title(context).copyWith(fontWeight: FontWeight.w700)),
                    Text(
                      [
                        if (round.deadline.isNotEmpty) context.l10n.scholarDeadlineOn(round.deadline),
                        if (round.awardDate.isNotEmpty) context.l10n.scholarAwardDayOn(round.awardDate),
                      ].join(' · '),
                      style: HubText.bodySmall(context),
                    ),
                  ],
                ),
              ),
              if (state.canReviewScholarship)
                IconButton(
                  tooltip: context.l10n.scholarRoundSettings,
                  icon: const Icon(Icons.tune_rounded),
                  onPressed: () => showRoundForm(context, existing: round),
                ),
            ],
          ),
          HubGap.sm,
          Row(
            children: [
              _Stat(label: context.l10n.scholarApproved, value: context.l10n.scholarPeopleCount(t.count)),
              // Người ngoài ban chỉ tải được hồ sơ mình nộp.
              _Stat(
                label: state.canReviewScholarship ? context.l10n.scholarAwaitingReview : context.l10n.scholarYourAwaiting,
                value: context.l10n.scholarSubmissionCount(waitingCount),
              ),
            ],
          ),
          HubGap.xs,
          Row(
            children: [
              _Stat(label: context.l10n.scholarHandedOver, value: state.maskedVnd(t.awarded)),
              _Stat(label: context.l10n.scholarToHandOver, value: state.maskedVnd(t.waiting)),
            ],
          ),
          if (campaign != null && balance != null) ...[
            HubGap.xs,
            Text(
              balance >= t.waiting
                  ? context.l10n.scholarFundEnough(campaign.title, state.maskedVnd(balance))
                  : context.l10n.scholarFundShort(
                      campaign.title, state.maskedVnd(balance), state.maskedVnd(t.waiting - balance)),
              style: HubText.caption(context).copyWith(
                color: balance >= t.waiting ? HubColors.success(context).fg : HubColors.danger(context).fg,
              ),
            ),
          ],
          HubGap.xs,
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
              label: Text(context.l10n.scholarPrintHonourList),
              onPressed: () => exportHonourListPdf(context, round),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  const _Stat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: HubText.caption(context)),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: HubText.title(context).copyWith(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      );
}

class _AwardList extends StatelessWidget {
  final List<ScholarshipAward> awards;
  final String? selectedAwardId;
  final ValueChanged<ScholarshipAward>? onSelect;
  const _AwardList({
    required this.awards,
    this.selectedAwardId,
    this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    return HubPaged<ScholarshipAward>(
      items: awards,
      builder: (context, visible) => HubListGroup(children: [
        for (final a in visible)
          HubListRow(
            icon: a.claimed ? Icons.emoji_events_rounded : Icons.workspace_premium_outlined,
            iconColor: a.claimed ? AppTheme.primaryAmber : AppTheme.muted(context),
            title: a.studentName,
            subtitle: a.titleIn(context.l10n),
            meta: [
              if (a.rewardAmount > 0) state.maskedVnd(a.rewardAmount),
              a.claimed ? context.l10n.scholarHandedOver : context.l10n.scholarToHandOver,
            ].join(' · '),
            highlight: selectedAwardId == a.id
                ? HubColors.accent(context, AppTheme.primaryAmber)
                : null,
            trailing: state.canReviewScholarship && !a.claimed
                ? HubRowAction(
                    label: context.l10n.scholarHandedOver,
                    onPressed: () => _markAwarded(context, state, a),
                  )
                : null,
            onTap: onSelect != null
                ? () => onSelect!(a)
                : () => showAwardDetail(context, a),
          ),
      ]),
    );
  }
}

Future<void> _markAwarded(
  BuildContext context,
  FamilyHubState state,
  ScholarshipAward a,
) async {
  if (await stopIfClanModuleLocked(context, context.l10n.scholarModuleName) ||
      !context.mounted) {
    return;
  }
  final block = state.awardBlockReason(a);
  if (block != null) {
    showHubSnackBar(context, block, icon: Icons.info_outline_rounded);
    return;
  }
  if (!state.markScholarshipAwarded(a.id)) return;
  final updated = state.scholarshipAwards.where((x) => x.id == a.id).firstOrNull;
  showHubSnackBar(
    context,
    updated?.fundEntryId.isNotEmpty == true
        ? context.l10n.scholarHandedOverToFund(a.studentName)
        : context.l10n.scholarHandedOverTo(a.studentName),
    icon: Icons.emoji_events_rounded,
  );
}

Future<void> _undoAwarded(
  BuildContext context,
  FamilyHubState state,
  ScholarshipAward a,
) async {
  if (await stopIfClanModuleLocked(context, context.l10n.scholarModuleName) ||
      !context.mounted) {
    return;
  }
  if (!state.undoScholarshipAwarded(a.id)) return;
  showHubSnackBar(
    context,
    context.l10n.scholarUndoneHandOver,
    icon: Icons.undo_rounded,
  );
}

Future<void> _deleteAward(
  BuildContext context,
  FamilyHubState state,
  ScholarshipAward a, {
  VoidCallback? onDeleted,
}) async {
  if (await stopIfClanModuleLocked(context, context.l10n.scholarModuleName) ||
      !context.mounted) {
    return;
  }
  if (a.claimed && a.fundEntryId.isNotEmpty) {
    final ok = await confirmDeleteDialog(
      context,
      title: context.l10n.scholarRemoveFromBoard,
      message: context.l10n.scholarAwardDelete(a.studentName),
      confirmLabel: context.l10n.commonDelete,
    );
    if (!ok || !context.mounted) return;
    if (!state.removeScholarshipAward(a.id)) return;
    showHubSnackBar(context, context.l10n.scholarRemovedFromBoard);
    onDeleted?.call();
    return;
  }
  deleteWithUndo(
    context,
    state: state,
    message: context.l10n.scholarRemovedFromBoard,
    delete: () => state.removeScholarshipAward(a.id),
  );
  onDeleted?.call();
}

class ScholarshipRoundScreen extends StatelessWidget {
  final String roundId;
  const ScholarshipRoundScreen({super.key, required this.roundId});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final r = state.scholarshipRoundById(roundId);
    if (r == null) return Scaffold(appBar: AppBar());
    final awards = state.awardsInRound(r.id);
    final t = state.scholarshipTotals(r.id);
    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(
        title: Text(context.l10n.scholarRoundYear(r.schoolYear)),
        actions: [
          IconButton(
            tooltip: context.l10n.scholarPrintHonourList,
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: () => exportHonourListPdf(context, r),
          ),
          if (state.canReviewScholarship)
            IconButton(
              tooltip: context.l10n.scholarRoundSettings,
              icon: const Icon(Icons.tune_rounded),
              onPressed: () => showRoundForm(context, existing: r),
            ),
        ],
      ),
      body: ListView(
        physics: AppTheme.scrollPhysics,
        padding: hubPagePadding(context, top: 8, bottom: HubSpacing.xl),
        children: [
          Text(
              [
                context.l10n.scholarAwardedLine(t.count, state.maskedVnd(t.awarded)),
                if (t.waiting > 0) context.l10n.scholarWaitingPart(state.maskedVnd(t.waiting)),
              ].join(' · '),
              style: HubText.bodySmall(context)),
          HubGap.sm,
          if (awards.isEmpty)
            Text(context.l10n.scholarRoundEmpty, style: HubText.bodySmall(context))
          else
            _AwardList(awards: awards),
        ],
      ),
    );
  }
}

// ===========================================================================
// DETAIL
// ===========================================================================

void _congratulateAward(
  BuildContext context,
  FamilyHubState state,
  ScholarshipAward a,
) {
  final round = state.roundOfAward(a);
  final msg = state.sendFamilyMessage(
    channel: MessageChannelType.clanBroadcast,
    content: context.l10n.scholarCongratsPost(
      a.studentName,
      a.titleIn(context.l10n).isEmpty
          ? context.l10n.scholarCongratsDefault
          : a.titleIn(context.l10n),
      round == null ? '' : context.l10n.scholarCongratsYear(round.schoolYear),
    ),
  );
  if (msg == null) return;
  showHubSnackBar(
    context,
    context.l10n.scholarCongratsPosted,
    icon: Icons.campaign_outlined,
  );
}

class _InlineSubmissionReviewCard extends StatefulWidget {
  final ScholarshipSubmission submission;
  final int initialReward;
  final VoidCallback onClose;

  const _InlineSubmissionReviewCard({
    required this.submission,
    required this.initialReward,
    required this.onClose,
  });

  @override
  State<_InlineSubmissionReviewCard> createState() =>
      _InlineSubmissionReviewCardState();
}

class _InlineSubmissionReviewCardState
    extends State<_InlineSubmissionReviewCard> {
  late final TextEditingController _rewardCtrl;
  late final TextEditingController _noteCtrl;

  @override
  void initState() {
    super.initState();
    _rewardCtrl = TextEditingController(
      text: widget.initialReward > 0 ? '${widget.initialReward}' : '',
    );
    _noteCtrl = TextEditingController();
  }

  @override
  void didUpdateWidget(covariant _InlineSubmissionReviewCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.submission.id != oldWidget.submission.id) {
      _rewardCtrl.text =
          widget.initialReward > 0 ? '${widget.initialReward}' : '';
      _noteCtrl.text = '';
    }
  }

  @override
  void dispose() {
    _rewardCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final s = widget.submission;
    return SoftSurfaceCard(
      padding: const EdgeInsets.all(HubSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const SoftIconBadge(
                icon: Icons.workspace_premium_outlined,
                color: AppTheme.primaryAmber,
                size: 40,
              ),
              HubGap.sm,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.l10n.scholarReviewTitle, style: HubText.caption(context)),
                    Text(s.studentName, style: HubText.heading(context)),
                  ],
                ),
              ),
              IconButton(
                tooltip: context.l10n.commonClose,
                icon: const Icon(Icons.close_rounded),
                onPressed: widget.onClose,
              ),
            ],
          ),
          HubGap.sm,
          Text(s.titleIn(context.l10n),
              style:
                  HubText.title(context).copyWith(fontWeight: FontWeight.w700)),
          Text(
              context.l10n.scholarSentBy(
                s.schoolYear,
                state.personDisplayName(
                  s.submittedById,
                  fallback: s.submittedBy,
                ),
              ),
              style: HubText.caption(context)),
          if (s.photoPath != null) ...[
            HubGap.sm,
            HubClickable(
              borderRadius: HubRadius.mdAll,
              onTap: () => _showPhoto(context, s.photoPath!),
              child: HubRemoteImage(
                pathOrRef: s.photoPath,
                height: 180,
                fit: BoxFit.cover,
                borderRadius: HubRadius.mdAll,
                fallback: const SizedBox(height: 40),
              ),
            ),
          ],
          HubGap.sm,
          TextField(
            controller: _rewardCtrl,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: context.l10n.scholarReward,
              suffixText: vndSign,
              helperText: widget.initialReward > 0
                  ? context.l10n.scholarRateFor(scholarshipCategoryLabel(s.category, context.l10n))
                  : null,
            ),
          ),
          HubGap.sm,
          TextField(
            controller: _noteCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: context.l10n.scholarNoteOrReason,
            ),
          ),
          HubGap.md,
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: HubColors.danger(context).fg,
                    side: BorderSide(color: HubColors.danger(context).fg),
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: () async {
                    if (_noteCtrl.text.trim().isEmpty) {
                      showHubSnackBar(
                          context, context.l10n.scholarNeedReason);
                      return;
                    }
                    if (await stopIfClanModuleLocked(
                            context, context.l10n.scholarModuleName) ||
                        !mounted) {
                      return;
                    }
                    if (!state.reviewScholarship(
                      s.id,
                      approve: false,
                      note: _noteCtrl.text,
                    )) {
                      return;
                    }
                    widget.onClose();
                  },
                  child: hubButtonLabel(context.l10n.scholarReturnToFix),
                ),
              ),
              HubGap.xs,
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: () async {
                    if (await stopIfClanModuleLocked(
                            context, context.l10n.scholarModuleName) ||
                        !mounted) {
                      return;
                    }
                    if (!state.reviewScholarship(
                      s.id,
                      approve: true,
                      reward: parseMoney(_rewardCtrl.text),
                      note: _noteCtrl.text,
                    )) {
                      return;
                    }
                    showHubSnackBar(
                      context,
                      context.l10n.scholarOnBoard(s.studentName),
                      icon: Icons.emoji_events_rounded,
                    );
                    widget.onClose();
                  },
                  child: hubButtonLabel(context.l10n.scholarApproveToBoard),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InlineAwardDetailCard extends StatelessWidget {
  final ScholarshipAward award;
  final VoidCallback onClose;

  const _InlineAwardDetailCard({
    required this.award,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final board = state.canReviewScholarship;
    final a = award;
    final round = state.roundOfAward(a);
    final photo = a.photoPath;

    return SoftSurfaceCard(
      padding: const EdgeInsets.all(HubSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SoftIconBadge(
                icon: Icons.workspace_premium_rounded,
                color: AppTheme.primaryAmber,
                size: 44,
              ),
              HubGap.sm,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a.studentName, style: HubText.heading(context)),
                    if (a.titleIn(context.l10n).isNotEmpty) ...[
                      HubGap.xxs,
                      Text(
                        a.titleIn(context.l10n),
                        style: HubText.bodySmall(context)
                            .copyWith(color: AppTheme.muted(context)),
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                tooltip: context.l10n.commonClose,
                icon: const Icon(Icons.close_rounded),
                onPressed: onClose,
              ),
            ],
          ),
          HubGap.sm,
          Align(
            alignment: Alignment.centerLeft,
            child: StatusPill(
              label: a.claimed ? context.l10n.scholarHandedOver : context.l10n.scholarToHandOver,
              backgroundColor:
                  AppTheme.tintSurface(context, AppTheme.primaryAmber),
              textColor: AppTheme.accentText(context, AppTheme.primaryAmber),
            ),
          ),
          HubGap.sm,
          if (round != null)
            Text(context.l10n.scholarRoundLine(round.schoolYear), style: HubText.bodySmall(context))
          else if (a.schoolYear.isNotEmpty)
            Text(context.l10n.scholarSchoolYearLine(a.schoolYear), style: HubText.bodySmall(context)),
          if (a.rewardAmount > 0) ...[
            HubGap.xxs,
            Text(context.l10n.scholarRewardLine(state.maskedVnd(a.rewardAmount)),
                style: HubText.bodySmall(context)),
          ],
          HubGap.md,
          Wrap(
            spacing: HubSpacing.xs,
            runSpacing: HubSpacing.xs,
            children: [
              if (board && !a.claimed)
                FilledButton.icon(
                  icon: const Icon(Icons.emoji_events_rounded, size: 18),
                  label: Text(context.l10n.scholarHandedOver),
                  onPressed: () => _markAwarded(context, state, a),
                ),
              if (board && a.claimed)
                OutlinedButton.icon(
                  icon: const Icon(Icons.undo_rounded, size: 18),
                  label: Text(context.l10n.scholarUndoHandOver),
                  onPressed: () => _undoAwarded(context, state, a),
                ),
              if (photo != null)
                OutlinedButton.icon(
                  icon: const Icon(Icons.image_outlined, size: 18),
                  label: Text(context.l10n.scholarViewCertificate),
                  onPressed: () => _showPhoto(context, photo),
                ),
              if (state.canPostToChannel(MessageChannelType.clanBroadcast))
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.campaign_outlined, size: 18),
                  label: Text(context.l10n.scholarCongratulate),
                  onPressed: () => _congratulateAward(context, state, a),
                ),
            ],
          ),
          if (board) ...[
            HubGap.sm,
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: hubButtonLabel(context.l10n.commonEdit),
                    onPressed: () => showAwardForm(context, existing: a),
                  ),
                ),
                HubGap.xs,
                Expanded(
                  child: OutlinedButton.icon(
                    style: hubDangerOutlinedStyle(context),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: hubButtonLabel(context.l10n.scholarRemoveFromBoard),
                    onPressed: () =>
                        _deleteAward(context, state, a, onDeleted: onClose),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

void showAwardDetail(BuildContext context, ScholarshipAward a) {
  final state = FamilyHubScope.of(context);
  final board = state.canReviewScholarship;
  final canBroadcast = state.canPostToChannel(MessageChannelType.clanBroadcast);
  final round = state.roundOfAward(a);
  final photo = a.photoPath;

  String? primaryLabel;
  IconData? primaryIcon;
  VoidCallback? onPrimary;
  String? secondaryLabel;
  IconData? secondaryIcon;
  VoidCallback? onSecondary;

  if (board && !a.claimed) {
    primaryLabel = context.l10n.scholarHandedOver;
    primaryIcon = Icons.emoji_events_rounded;
    onPrimary = () => _markAwarded(context, state, a);
    if (photo != null) {
      secondaryLabel = context.l10n.scholarViewCertificate;
      secondaryIcon = Icons.image_outlined;
      onSecondary = () => _showPhoto(context, photo);
    } else if (canBroadcast) {
      secondaryLabel = context.l10n.scholarCongratulate;
      secondaryIcon = Icons.campaign_outlined;
      onSecondary = () => _congratulateAward(context, state, a);
    }
  } else if (board && a.claimed) {
    if (canBroadcast) {
      primaryLabel = context.l10n.scholarCongratulate;
      primaryIcon = Icons.campaign_outlined;
      onPrimary = () => _congratulateAward(context, state, a);
      secondaryLabel = context.l10n.scholarUndoHandOver;
      secondaryIcon = Icons.undo_rounded;
      onSecondary = () => _undoAwarded(context, state, a);
    } else {
      primaryLabel = context.l10n.scholarUndoHandOver;
      primaryIcon = Icons.undo_rounded;
      onPrimary = () => _undoAwarded(context, state, a);
      if (photo != null) {
        secondaryLabel = context.l10n.scholarViewCertificate;
        secondaryIcon = Icons.image_outlined;
        onSecondary = () => _showPhoto(context, photo);
      }
    }
  } else {
    if (photo != null) {
      primaryLabel = context.l10n.scholarViewCertificate;
      primaryIcon = Icons.image_outlined;
      onPrimary = () => _showPhoto(context, photo);
      if (canBroadcast) {
        secondaryLabel = context.l10n.scholarCongratulate;
        secondaryIcon = Icons.campaign_outlined;
        onSecondary = () => _congratulateAward(context, state, a);
      }
    } else if (canBroadcast) {
      primaryLabel = context.l10n.scholarCongratulate;
      primaryIcon = Icons.campaign_outlined;
      onPrimary = () => _congratulateAward(context, state, a);
    }
  }

  showHubDetailSheet(
    context,
    icon: Icons.workspace_premium_rounded,
    accent: AppTheme.primaryAmber,
    title: a.studentName,
    subtitle: a.titleIn(context.l10n),
    tags: [a.claimed ? context.l10n.scholarHandedOver : context.l10n.scholarToHandOver],
    lines: [
      if (round != null) HubDetailLine(Icons.calendar_month_outlined, context.l10n.scholarRound, round.schoolYear)
      else if (a.schoolYear.isNotEmpty) HubDetailLine(Icons.calendar_month_outlined, context.l10n.commonSchoolYear, a.schoolYear),
      if (a.rewardAmount > 0) HubDetailLine(Icons.payments_outlined, context.l10n.scholarReward, state.maskedVnd(a.rewardAmount)),
      if (photo != null) HubDetailLine(Icons.image_outlined, context.l10n.scholarCertificate, context.l10n.commonHasPhoto),
    ],
    primaryLabel: primaryLabel,
    primaryIcon: primaryIcon,
    onPrimary: onPrimary,
    secondaryLabel: secondaryLabel,
    secondaryIcon: secondaryIcon,
    onSecondary: onSecondary,
    onEdit: board ? () => showAwardForm(context, existing: a) : null,
    deleteLabel: context.l10n.scholarRemoveFromBoard,
    onDelete: board ? () => _deleteAward(context, state, a) : null,
  );
}

// ===========================================================================
// FORMS
// ===========================================================================

/// Send an achievement, or fix and resend a returned one.
Future<void> showScholarshipSubmitForm(BuildContext context,
    {ScholarshipSubmission? resubmit, String? personId, String? personName, String? photoPath}) async {
  if (await stopIfClanModuleLocked(context, context.l10n.scholarModuleName) ||
      !context.mounted) {
    return;
  }
  final state = FamilyHubScope.of(context);
  if (!state.canSubmitScholarship) return;
  if (resubmit == null) {
    final closed = state.scholarshipSubmitClosedReason();
    if (closed != null) {
      showHubSnackBar(context, closed);
      return Future.value();
    }
  }
  final submissionId = resubmit?.id ?? state.nextScholarshipSubmissionId();
  final round = state.openScholarshipRound;
  var ids = <String>[
    if (resubmit != null && resubmit.personId.isNotEmpty) resubmit.personId,
    if (resubmit == null && personId != null) personId,
  ];
  var name = resubmit?.studentName ?? personName ?? '';
  var category = resubmit?.category.isNotEmpty == true ? resubmit!.category : 'hsg_truong';
  String? photo = resubmit?.photoPath ?? photoPath;
  final detailCtrl = TextEditingController(text: resubmit?.achievement ?? '');
  return openFullScreenForm(
    context: context,
    title: resubmit == null ? context.l10n.scholarSubmit : context.l10n.scholarEditAndResend,
    saveLabel: context.l10n.scholarSendToBoard,
    onSave: (pageCtx, _) async {
      if (category == 'khac' && detailCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.scholarDescribeAchievement);
        return false;
      }
      var canonicalPid = '';
      if (resubmit == null) {
        if (ids.isEmpty) {
          showHubSnackBar(pageCtx, pageCtx.l10n.scholarPickPerson);
          return false;
        }
        canonicalPid = state.canonicalPersonIdOf(ids.first, space: AppSpace.clan);
        final block = state.scholarshipBlockReason(
            studentName: name, personId: canonicalPid, category: category);
        if (block != null) {
          showHubSnackBar(pageCtx, block);
          return false;
        }
      }
      var resolvedPhoto = photo;
      if (resolvedPhoto != null &&
          resolvedPhoto.trim().isNotEmpty &&
          state.isClanCloudBound &&
          state.cloudClanId != null &&
          !state.isExploreMode) {
        final cid = state.cloudClanId!;
        final expectedPrefix = 'clans/$cid/media/scholarship/$submissionId/';
        if (!isStorageRef(resolvedPhoto) ||
            !extractStoragePath(resolvedPhoto).startsWith(expectedPrefix)) {
          try {
            resolvedPhoto = await MediaPickHelper.resolveMedia(pageCtx, state)
                .copyOrReuploadRef(
              resolvedPhoto,
              targetSpaceScope: 'clan',
              targetSpaceId: cid,
              targetCategory: 'scholarship',
              targetRecordId: submissionId,
              fieldName: 'photoPath',
              isExploreMode: state.isExploreMode,
            );
          } catch (_) {}
        }
      }
      if (!pageCtx.mounted) return false;
      if (resubmit != null) {
        if (!state.resubmitScholarship(resubmit.id,
            achievement: detailCtrl.text, category: category, photoPath: resolvedPhoto)) {
          final r = state.scholarshipRoundById(resubmit.roundId);
          final due = r == null ? null : parseDdMmYyyy(r.deadline);
          final closedOrExpired = r == null ||
              r.closed ||
              (due != null && dateOnly(hubNow()).isAfter(due));
          showHubSnackBar(
            pageCtx,
            closedOrExpired
                ? pageCtx.l10n.scholarRoundClosedResend
                : pageCtx.l10n.scholarAlreadySubmitted(resubmit.studentName),
          );
          return false;
        }
      } else {
        final created = state.submitScholarship(
          id: submissionId,
          studentName: name,
          personId: canonicalPid,
          achievement: detailCtrl.text,
          category: category,
          photoPath: resolvedPhoto,
        );
        if (created == null) {
          final block = state.scholarshipBlockReason(
              studentName: name, personId: canonicalPid, category: category);
          if (block != null) showHubSnackBar(pageCtx, block);
          return false;
        }
      }
      showHubSnackBar(pageCtx, pageCtx.l10n.scholarSent, icon: Icons.check_rounded);
      return true;
    },
    builder: (ctx, setForm) => [
      if (resubmit != null && resubmit.reviewNote.isNotEmpty) ...[
        SoftSurfaceCard(
          role: HubColors.warning(ctx),
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Text(ctx.l10n.scholarBoardSays(resubmit.reviewNote), style: HubText.bodySmall(ctx)),
        ),
        HubGap.md,
      ],
      HubFormSection(
        title: round == null ? ctx.l10n.scholarAchievement : ctx.l10n.scholarRoundYear(round.schoolYear),
        children: [
          if (resubmit == null)
            HubMemberPicker(
              state: state,
              space: AppSpace.clan,
              label: ctx.l10n.scholarWhoHonoured,
              selectedIds: ids,
              fallbackSelectedText: name,
              onSelected: (picked) => setForm(() {
                ids = picked.map((c) => c.id).toList();
                name = picked.isEmpty ? '' : picked.first.name;
              }),
            )
          else
            Text(resubmit.studentName, style: HubText.title(ctx).copyWith(fontWeight: FontWeight.w700)),
          HubGap.sm,
          _categoryChips(ctx, category, (x) => setForm(() => category = x), round: round),
          HubGap.sm,
          TextField(
            controller: detailCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: category == 'khac' ? ctx.l10n.scholarAchievement : ctx.l10n.scholarDetailLabel,
            ),
          ),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: ctx.l10n.scholarCertificatePhoto,
        children: [_photoField(ctx, state, submissionId, photo, (x) => setForm(() => photo = x))],
      ),
    ],
  );
}

class ScholarshipReviewRow extends StatelessWidget {
  final ScholarshipSubmission submission;
  final VoidCallback? onTap;
  final bool selected;

  const ScholarshipReviewRow({
    super.key,
    required this.submission,
    this.onTap,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final s = submission;
    return HubListRow(
      icon: Icons.workspace_premium_outlined,
      iconColor: AppTheme.primaryAmber,
      title: '${s.studentName} · ${s.titleIn(context.l10n)}',
      subtitle: context.l10n.scholarSentBy(
          s.schoolYear,
          state.personDisplayName(s.submittedById, fallback: s.submittedBy)),
      meta: s.photoPath == null ? context.l10n.scholarNoCertificate : context.l10n.scholarHasCertificate,
      highlight:
          selected ? HubColors.accent(context, AppTheme.primaryAmber) : null,
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap ?? () => showScholarshipReview(context, s),
    );
  }
}

Future<void> showScholarshipReview(BuildContext context, ScholarshipSubmission s) async {
  if (await stopIfClanModuleLocked(context, context.l10n.scholarModuleName) ||
      !context.mounted) {
    return;
  }
  final state = FamilyHubScope.of(context);
  if (!state.canReviewScholarship) return;
  final round = state.scholarshipRoundById(s.roundId) ?? state.openScholarshipRound;
  final rate = round?.rateFor(s.category) ?? 0;
  final rewardCtrl = TextEditingController(text: rate > 0 ? '$rate' : '');
  final noteCtrl = TextEditingController();
  return openFullScreenForm(
    context: context,
    title: context.l10n.scholarReviewTitle,
    saveLabel: context.l10n.scholarApproveToBoard,
    extraBottomActions: (pageCtx, _) => [
      OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: HubColors.danger(pageCtx).fg,
          side: BorderSide(color: HubColors.danger(pageCtx).fg),
          minimumSize: const Size(double.infinity, 48),
        ),
        onPressed: () {
          if (noteCtrl.text.trim().isEmpty) {
            showHubSnackBar(pageCtx, context.l10n.scholarNeedReason);
            return;
          }
          if (!state.reviewScholarship(s.id, approve: false, note: noteCtrl.text)) {
            return;
          }
          Navigator.pop(pageCtx);
        },
        child: Text(context.l10n.scholarReturnToFix),
      ),
    ],
    onSave: (pageCtx, _) {
      if (!state.reviewScholarship(s.id, approve: true, reward: parseMoney(rewardCtrl.text), note: noteCtrl.text)) {
        return false;
      }
      showHubSnackBar(pageCtx, context.l10n.scholarOnBoard(s.studentName), icon: Icons.emoji_events_rounded);
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: s.studentName,
        children: [
          Text(s.titleIn(context.l10n), style: HubText.title(ctx).copyWith(fontWeight: FontWeight.w700)),
          Text(
              context.l10n.scholarSentBy(
                  s.schoolYear,
                  state.personDisplayName(s.submittedById, fallback: s.submittedBy)),
              style: HubText.caption(ctx)),
          if (s.photoPath != null) ...[
            HubGap.sm,
            HubClickable(
              borderRadius: HubRadius.mdAll,
              onTap: () => _showPhoto(ctx, s.photoPath!),
              child: HubRemoteImage(
                pathOrRef: s.photoPath,
                height: 180,
                fit: BoxFit.cover,
                borderRadius: HubRadius.mdAll,
                fallback: const SizedBox(height: 40),
              ),
            ),
          ],
          HubGap.sm,
          TextField(
            controller: rewardCtrl,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: context.l10n.scholarReward,
              suffixText: vndSign,
              helperText: rate > 0 ? context.l10n.scholarRateFor(scholarshipCategoryLabel(s.category, context.l10n)) : null,
            ),
          ),
          HubGap.sm,
          TextField(
            controller: noteCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: ctx.l10n.scholarNoteOrReason),
          ),
        ],
      ),
    ],
  );
}

/// The board writes straight onto the golden board, or edits an entry.
Future<void> showAwardForm(BuildContext context, {ScholarshipAward? existing}) async {
  if (await stopIfClanModuleLocked(context, context.l10n.scholarModuleName) ||
      !context.mounted) {
    return;
  }
  final state = FamilyHubScope.of(context);
  if (!state.canReviewScholarship) return;
  final lockReward = existing != null &&
      existing.claimed &&
      existing.fundEntryId.isNotEmpty;
  final awardId = existing?.id ??
      state.newUniqueId(
        'aw',
        state.scholarshipAwards.map((a) => a.id),
      );
  final round = existing == null ? state.openScholarshipRound : state.roundOfAward(existing);
  var ids = <String>[...?existing?.memberIds];
  var name = existing?.studentName ?? '';
  var category = existing?.category.isNotEmpty == true ? existing!.category : 'hsg_truong';
  String? photo = existing?.photoPath;
  final detailCtrl = TextEditingController(text: existing?.achievement ?? '');
  final rewardCtrl = TextEditingController(
      text: existing != null
          ? (existing.rewardAmount > 0 ? '${existing.rewardAmount}' : '')
          : ((round?.rateFor(category) ?? 0) > 0 ? '${round!.rateFor(category)}' : ''));
  return openFullScreenForm(
    context: context,
    title: existing == null ? context.l10n.scholarAddToBoard : context.l10n.scholarEditOnBoard,
    onSave: (pageCtx, _) async {
      if (name.trim().isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.scholarPickPerson);
        return false;
      }
      var resolvedPhoto = photo;
      if (resolvedPhoto != null &&
          resolvedPhoto.trim().isNotEmpty &&
          state.isClanCloudBound &&
          state.cloudClanId != null &&
          !state.isExploreMode) {
        final cid = state.cloudClanId!;
        final expectedPrefix = 'clans/$cid/media/scholarship/$awardId/';
        if (!isStorageRef(resolvedPhoto) ||
            !extractStoragePath(resolvedPhoto).startsWith(expectedPrefix)) {
          try {
            resolvedPhoto = await MediaPickHelper.resolveMedia(pageCtx, state)
                .copyOrReuploadRef(
              resolvedPhoto,
              targetSpaceScope: 'clan',
              targetSpaceId: cid,
              targetCategory: 'scholarship',
              targetRecordId: awardId,
              fieldName: 'photoPath',
              isExploreMode: state.isExploreMode,
            );
          } catch (_) {}
        }
      }
      if (!pageCtx.mounted) return false;
      final canonicalIds = [
        for (final raw in ids)
          state.canonicalPersonIdOf(raw, space: AppSpace.clan),
      ].where((x) => x.isNotEmpty).toSet().toList();
      final award = (existing ??
              ScholarshipAward(
                id: awardId,
                studentName: name,
                achievement: '',
                schoolYear: round?.schoolYear ?? schoolYearOf(hubNow()),
                rewardAmount: 0,
                claimed: false,
                roundId: round?.id ?? '',
              ))
          .copyWith(
        studentName: ids.isEmpty ? name : state.resolveMemberName(ids.first, name),
        memberIds: canonicalIds,
        achievement: detailCtrl.text.trim(),
        category: category,
        rewardAmount:
            lockReward ? existing.rewardAmount : parseMoney(rewardCtrl.text),
        photoPath: resolvedPhoto,
        clearPhoto: resolvedPhoto == null,
      );
      return existing == null
          ? state.addScholarshipAward(award)
          : state.updateScholarshipAward(award);
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: round == null ? ctx.l10n.scholarAchievement : ctx.l10n.scholarRoundYear(round.schoolYear),
        children: [
          HubMemberPicker(
            state: state,
            space: AppSpace.clan,
            label: ctx.l10n.scholarWhoHonoured,
            selectedIds: ids,
            fallbackSelectedText: name,
            onSelected: (picked) => setForm(() {
              ids = picked.map((c) => c.id).toList();
              name = picked.isEmpty ? '' : picked.first.name;
            }),
          ),
          HubGap.sm,
          _categoryChips(ctx, category, (x) => setForm(() {
                category = x;
                final r = round?.rateFor(x) ?? 0;
                if (existing == null) rewardCtrl.text = r > 0 ? '$r' : '';
              }), round: round),
          HubGap.sm,
          TextField(
            controller: detailCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: ctx.l10n.scholarDetailLabel),
          ),
          HubGap.sm,
          TextField(
            controller: rewardCtrl,
            enabled: !lockReward,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: ctx.l10n.scholarReward,
              suffixText: vndSign,
              helperText: lockReward ? ctx.l10n.scholarUndoHandOver : null,
            ),
          ),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: ctx.l10n.scholarCertificatePhoto,
        children: [_photoField(ctx, state, awardId, photo, (x) => setForm(() => photo = x))],
      ),
    ],
  );
}

/// Open or edit a round: school year, dates, the fund that pays, rates.
Future<void> showRoundForm(BuildContext context, {ScholarshipRound? existing}) async {
  if (await stopIfClanModuleLocked(context, context.l10n.scholarModuleName) ||
      !context.mounted) {
    return;
  }
  final state = FamilyHubScope.of(context);
  if (!state.canReviewScholarship) return;
  final thisYear = schoolYearOf(hubNow());
  final startY = int.parse(thisYear.substring(0, 4));
  final years = [for (var y = startY; y >= startY - 2; y--) '$y–${y + 1}'];
  var year = existing == null
      ? thisYear
      : normalizeSchoolYear(existing.schoolYear);
  if (!years.contains(year)) years.add(year);
  var deadline = existing?.deadline ?? '';
  var awardDate = existing?.awardDate ?? '';
  var fund = existing?.fundCampaignId ?? '';
  var closed = existing?.closed ?? false;
  final campaigns = state.fundCampaigns;
  final rateCtrls = {
    for (final c in scholarshipCategories)
      if (c.id != 'khac')
        c.id: TextEditingController(text: '${existing?.rateFor(c.id) ?? c.reward}'),
  };
  return openFullScreenForm(
    context: context,
    title: existing == null ? context.l10n.scholarOpenRound : context.l10n.scholarRoundSettings,
    onSave: (pageCtx, _) {
      return state.saveScholarshipRound(ScholarshipRound(
        id: existing?.id ??
            state.newUniqueId(
              'sr',
              state.scholarshipRounds.map((r) => r.id),
            ),
        schoolYear: year,
        deadline: deadline,
        awardDate: awardDate,
        fundCampaignId: fund,
        closed: closed,
        rates: {for (final e in rateCtrls.entries) e.key: parseMoney(e.value.text)},
      ));
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: ctx.l10n.scholarRound,
        children: [
          HubChoiceChips<String>(
            label: ctx.l10n.commonSchoolYear,
            value: year,
            options: [for (final y in years) HubSelectOption(value: y, label: y)],
            onChanged: (x) => setForm(() => year = x),
          ),
          HubGap.sm,
          HubDatePickerField(
            label: ctx.l10n.scholarDeadline,
            value: deadline,
            allowClear: true,
            onChanged: (x) => setForm(() => deadline = x),
          ),
          HubGap.sm,
          HubDatePickerField(
            label: ctx.l10n.scholarAwardDay,
            value: awardDate,
            allowClear: true,
            onChanged: (x) => setForm(() => awardDate = x),
          ),
          HubGap.sm,
          DropdownButtonFormField<String>(
            initialValue: campaigns.any((c) => c.id == fund) ? fund : '',
            decoration: InputDecoration(labelText: ctx.l10n.scholarPayFromFund),
            items: [
              DropdownMenuItem(value: '', child: Text(ctx.l10n.scholarNoFund)),
              for (final c in campaigns) DropdownMenuItem(value: c.id, child: Text(c.title)),
            ],
            onChanged: (x) => setForm(() => fund = x ?? ''),
          ),
          if (existing != null)
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: closed,
              onChanged: (x) => setForm(() => closed = x),
              title: Text(ctx.l10n.scholarRoundEnded),
            ),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: ctx.l10n.scholarRates,
        children: [
          for (final c in scholarshipCategories)
            if (c.id != 'khac') ...[
              TextField(
                controller: rateCtrls[c.id],
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: scholarshipCategoryLabel(c.id, ctx.l10n), suffixText: vndSign),
              ),
              HubGap.xs,
            ],
          Text(ctx.l10n.scholarOtherHint, style: HubText.caption(ctx)),
        ],
      ),
    ],
  );
}

// ===========================================================================
// PDF
// ===========================================================================

/// The honour list of a round, by branch then by kind, to read out and
/// print on award day.
Future<void> exportHonourListPdf(BuildContext context, ScholarshipRound round) async {
  final state = FamilyHubScope.of(context);
  final awards = state.awardsInRound(round.id);
  if (awards.isEmpty) {
    showHubSnackBar(context, context.l10n.scholarNoOneOnBoard);
    return;
  }
  final l10n = context.l10n;
  final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/google_sans_flex/GoogleSansFlex-Regular.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/google_sans_flex/GoogleSansFlex-Bold.ttf'));
  String branchOf(ScholarshipAward a) {
    for (final id in a.memberIds) {
      final pid = state.canonicalPersonIdOf(id, space: AppSpace.clan);
      final b = state.clanBranchOf(pid);
      if (b.isNotEmpty) return b;
    }
    return l10n.scholarUnknownBranch;
  }

  final byBranch = <String, List<ScholarshipAward>>{};
  for (final a in awards) {
    byBranch.putIfAbsent(branchOf(a), () => []).add(a);
  }
  final order = {for (var i = 0; i < scholarshipCategories.length; i++) scholarshipCategories[i].id: i};
  final t = state.scholarshipTotals(round.id);
  final clan = state.spaceTitleFor(AppSpace.clan);
  final doc = pw.Document(title: l10n.scholarPdfTitle(round.schoolYear), author: l10n.appName);
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(36),
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
    build: (ctx) => [
      pw.Text(clan.toUpperCase(), style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700)),
      pw.SizedBox(height: 4),
      pw.Text(l10n.scholarPdfHeading, style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
      pw.Text('${l10n.scholarPdfYear(round.schoolYear)}${round.awardDate.isEmpty ? '' : ' · ${l10n.scholarAwardDayOn(round.awardDate)}'}',
          style: const pw.TextStyle(fontSize: 11)),
      pw.SizedBox(height: 14),
      for (final e in byBranch.entries) ...[
        pw.Text(e.key, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
        pw.TableHelper.fromTextArray(
          headerStyle: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
          cellStyle: const pw.TextStyle(fontSize: 10),
          headers: [l10n.commonFullName, l10n.scholarAchievement, l10n.scholarReward],
          columnWidths: {0: const pw.FlexColumnWidth(3), 1: const pw.FlexColumnWidth(5), 2: const pw.FlexColumnWidth(2)},
          data: [
            for (final a in ([...e.value]..sort((x, y) => (order[x.category] ?? 99).compareTo(order[y.category] ?? 99))))
              [a.studentName, a.titleIn(l10n), a.rewardAmount > 0 ? formatVnd(a.rewardAmount) : ''],
          ],
        ),
        pw.SizedBox(height: 12),
      ],
      pw.Text(l10n.scholarPdfTotal(t.count, formatVnd(t.awarded + t.waiting)),
          style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
    ],
  ));
  final bytes = await doc.save();
  await PlatformFileShare.shareGeneratedFile(
    bytes: bytes,
    fileName:
        'vinh_danh_khuyen_hoc_${round.schoolYear.replaceAll('–', '_')}.pdf',
    mimeType: 'application/pdf',
    subject: l10n.scholarPdfTitle(round.schoolYear),
  );
}
