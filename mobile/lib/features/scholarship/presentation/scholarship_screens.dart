import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../../core/media/media_pick_helper.dart';
import '../../../core/media/media_refs.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import '../../../core/widgets/hub_detail_sheet.dart';
import '../../../core/widgets/hub_remote_image.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/member_picker.dart';
import '../../settings/presentation/clan_roles.dart';

// Khuyến học (DEC-016): one round per school year with a deadline, an
// award day and the clan fund campaign that pays. Anyone sends an
// achievement (with the certificate photo); the board approves with the
// round's rate for that kind, or returns it with a reason and the sender
// fixes and resends. Handing a reward over writes the expense in the
// fund's ledger. The honour list of a round prints as a PDF.

int _digits(String s) => int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
String _vnd(FamilyHubState s, int v) => s.maskMoney('${formatVndDigits(v)} đ');

void _showPhoto(BuildContext context, String path) => showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        child: HubRemoteImage(
          pathOrRef: path,
          fit: BoxFit.contain,
          fallback: const Padding(
            padding: EdgeInsets.all(HubSpacing.lg),
            child: Text('Không mở được ảnh.'),
          ),
        ),
      ),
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
          GestureDetector(
            onTap: () => _showPhoto(ctx, photo),
            child: HubRemoteImage(
              pathOrRef: photo,
              height: 160,
              fit: BoxFit.cover,
              borderRadius: HubRadius.mdAll,
              fallback: const SizedBox(height: 40),
            ),
          ),
          TextButton(onPressed: () => onChanged(null), child: const Text('Bỏ ảnh')),
        ],
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text('Chụp'),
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
              label: const Text('Chọn ảnh'),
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
Widget _categoryChips(String value, ValueChanged<String> onChanged, {ScholarshipRound? round}) =>
    HubSelectField<String>(
      label: 'Thành tích',
      sheetTitle: 'Chọn thành tích',
      searchable: false,
      leadingIcon: Icons.workspace_premium_outlined,
      value: value,
      options: [
        for (final c in scholarshipCategories)
          HubSelectOption(
            value: c.id,
            label: c.label,
            subtitle: c.id == 'khac'
                ? 'Ban khuyến học quyết mức thưởng'
                : (round == null ? null : 'Thưởng ${formatVndDigits(round.rateFor(c.id))} đ'),
          ),
      ],
      onChanged: (x) {
        if (x != null) onChanged(x);
      },
    );

// ===========================================================================
// MAIN VIEW
// ===========================================================================

class ScholarshipView extends StatelessWidget {
  const ScholarshipView({super.key});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final board = state.canReviewScholarship;
    final round = state.openScholarshipRound;
    final pending = board ? state.pendingScholarships : const <ScholarshipSubmission>[];
    final mine = state.myScholarshipSubmissions.where((s) => s.status != 'approved').take(5).toList();
    final current = round == null ? const <ScholarshipAward>[] : state.awardsInRound(round.id);
    final past = state.scholarshipRounds.where((r) => r.id != round?.id).toList();

    return ListView(
      padding: hubPagePadding(context, top: 12, bottom: 32),
      children: [
        ClanDutyHoldersLine(state: state, duty: ClanDuty.scholarship),
        HubGap.sm,
        if (round != null) _RoundCard(round: round) else _NoRoundCard(board: board),
        HubGap.md,
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size(double.infinity, 50)),
          icon: const Icon(Icons.workspace_premium_outlined),
          label: const Text('Nộp thành tích'),
          onPressed: () => showScholarshipSubmitForm(context),
        ),
        if (board) ...[
          HubGap.xs,
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 46)),
            icon: const Icon(Icons.edit_note_rounded),
            label: const Text('Ghi thẳng vào Bảng vàng'),
            onPressed: () => showAwardForm(context),
          ),
        ],
        if (pending.isNotEmpty) ...[
          HubGap.md,
          SectionHeader(title: 'Chờ ban khuyến học duyệt (${pending.length})'),
          HubGap.xs,
          HubListGroup(children: [for (final s in pending) ScholarshipReviewRow(submission: s)]),
        ],
        if (mine.isNotEmpty) ...[
          HubGap.md,
          const SectionHeader(title: 'Hồ sơ bạn đã nộp'),
          HubGap.xs,
          HubListGroup(children: [
            for (final s in mine)
              HubListRow(
                icon: s.status == 'rejected' ? Icons.info_outline_rounded : Icons.hourglass_top_rounded,
                iconColor: s.status == 'rejected' ? HubColors.danger(context).fg : HubColors.warning(context).fg,
                title: '${s.studentName} · ${s.title}',
                subtitle: s.status == 'rejected'
                    ? 'Trả lại${s.reviewNote.isEmpty ? '' : ': ${s.reviewNote}'}'
                    : 'Đang chờ duyệt',
                trailing: s.status == 'rejected'
                    ? HubRowAction(label: 'Sửa, nộp lại', onPressed: () => showScholarshipSubmitForm(context, resubmit: s))
                    : HubRowAction(
                        label: 'Rút lại',
                        outlined: true,
                        onPressed: () async {
                          final ok = await confirmDeleteDialog(
                            context,
                            title: 'Rút hồ sơ của ${s.studentName}?',
                            message: 'Ban khuyến học sẽ không thấy hồ sơ này nữa. Bạn nộp lại được khi còn hạn.',
                            confirmLabel: 'Rút lại',
                          );
                          if (ok) state.withdrawScholarship(s.id);
                        },
                      ),
              ),
          ]),
        ],
        HubGap.md,
        SectionHeader(title: round == null ? 'Bảng vàng' : 'Bảng vàng ${round.schoolYear} (${current.length})'),
        HubGap.xs,
        if (current.isEmpty)
          Text('Chưa có ai trong đợt này.', style: HubText.bodySmall(context))
        else
          _AwardList(awards: current),
        if (past.isNotEmpty || state.awardsWithoutRound.isNotEmpty) ...[
          HubGap.md,
          const SectionHeader(title: 'Các đợt trước'),
          HubGap.xs,
          HubListGroup(children: [
            for (final r in past)
              Builder(builder: (_) {
                final t = state.scholarshipTotals(r.id);
                return HubListRow(
                  icon: Icons.emoji_events_outlined,
                  iconColor: AppTheme.primaryAmber,
                  title: 'Đợt ${r.schoolYear}',
                  subtitle: '${t.count} người · đã trao ${_vnd(state, t.awarded)}',
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                      HubPageRoute<void>(builder: (_) => ScholarshipRoundScreen(roundId: r.id))),
                );
              }),
          ]),
        ],
      ],
    );
  }
}

class _NoRoundCard extends StatelessWidget {
  final bool board;
  const _NoRoundCard({required this.board});

  @override
  Widget build(BuildContext context) => SoftSurfaceCard(
        padding: const EdgeInsets.all(HubSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Chưa mở đợt khuyến học', style: HubText.title(context).copyWith(fontWeight: FontWeight.w700)),
            HubGap.xxs,
            Text(
              board
                  ? 'Mở đợt cho năm học này: đặt hạn nộp, ngày trao và mức thưởng.'
                  : 'Ban khuyến học chưa mở đợt năm nay. Bạn vẫn có thể nộp thành tích trước.',
              style: HubText.bodySmall(context),
            ),
            if (board) ...[
              HubGap.sm,
              FilledButton.tonal(onPressed: () => showRoundForm(context), child: const Text('Mở đợt mới')),
            ],
          ],
        ),
      );
}

class _RoundCard extends StatelessWidget {
  final ScholarshipRound round;
  const _RoundCard({required this.round});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final t = state.scholarshipTotals(round.id);
    final waitingCount = state.pendingScholarships.where((s) => s.roundId == round.id).length;
    final campaign = round.fundCampaignId.isEmpty ? null : state.fundCampaignById(round.fundCampaignId);
    final balance = campaign == null ? null : state.fundTotals(campaign.id).balance;
    return SoftSurfaceCard(
      padding: const EdgeInsets.all(HubSpacing.md),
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
                    Text('Đợt khuyến học ${round.schoolYear}',
                        style: HubText.title(context).copyWith(fontWeight: FontWeight.w700)),
                    Text(
                      [
                        if (round.deadline.isNotEmpty) 'Hạn nộp ${round.deadline}',
                        if (round.awardDate.isNotEmpty) 'trao ngày ${round.awardDate}',
                      ].join(' · '),
                      style: HubText.bodySmall(context),
                    ),
                  ],
                ),
              ),
              if (state.canReviewScholarship)
                IconButton(
                  tooltip: 'Cài đặt đợt',
                  icon: const Icon(Icons.tune_rounded),
                  onPressed: () => showRoundForm(context, existing: round),
                ),
            ],
          ),
          HubGap.sm,
          Row(
            children: [
              _Stat(label: 'Đã duyệt', value: '${t.count} người'),
              _Stat(label: 'Chờ duyệt', value: '$waitingCount hồ sơ'),
            ],
          ),
          HubGap.xs,
          Row(
            children: [
              _Stat(label: 'Đã trao', value: _vnd(state, t.awarded)),
              _Stat(label: 'Chờ trao', value: _vnd(state, t.waiting)),
            ],
          ),
          if (campaign != null && balance != null) ...[
            HubGap.xs,
            Text(
              balance >= t.waiting
                  ? 'Quỹ "${campaign.title}" còn ${_vnd(state, balance)}, đủ để trao.'
                  : 'Quỹ "${campaign.title}" còn ${_vnd(state, balance)}, cần thêm ${_vnd(state, t.waiting - balance)}.',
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
              label: const Text('In danh sách vinh danh'),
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
  const _AwardList({required this.awards});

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
            subtitle: a.title,
            meta: [
              if (a.rewardAmount > 0) _vnd(state, a.rewardAmount),
              a.claimed ? 'Đã trao' : 'Chờ trao',
            ].join(' · '),
            trailing: state.canReviewScholarship && !a.claimed
                ? HubRowAction(
                    label: 'Đã trao',
                    onPressed: () => _markAwarded(context, state, a),
                  )
                : null,
            onTap: () => showAwardDetail(context, a),
          ),
      ]),
    );
  }
}

void _markAwarded(BuildContext context, FamilyHubState state, ScholarshipAward a) {
  final block = state.awardBlockReason(a);
  if (block != null) {
    showHubSnackBar(context, block, icon: Icons.info_outline_rounded);
    return;
  }
  if (!state.markScholarshipAwarded(a.id)) return;
  final r = state.roundOfAward(a);
  showHubSnackBar(
    context,
    r?.fundCampaignId.isNotEmpty == true && a.rewardAmount > 0
        ? 'Đã trao ${a.studentName}, ghi chi vào quỹ.'
        : 'Đã trao ${a.studentName}.',
    icon: Icons.emoji_events_rounded,
  );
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
        title: Text('Đợt ${r.schoolYear}'),
        actions: [
          IconButton(
            tooltip: 'In danh sách vinh danh',
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: () => exportHonourListPdf(context, r),
          ),
          if (state.canReviewScholarship)
            IconButton(
              tooltip: 'Cài đặt đợt',
              icon: const Icon(Icons.tune_rounded),
              onPressed: () => showRoundForm(context, existing: r),
            ),
        ],
      ),
      body: ListView(
        physics: AppTheme.scrollPhysics,
        padding: hubPagePadding(context, top: 8, bottom: HubSpacing.xl),
        children: [
          Text('${t.count} người · đã trao ${_vnd(state, t.awarded)}'
              '${t.waiting > 0 ? ' · chờ trao ${_vnd(state, t.waiting)}' : ''}',
              style: HubText.bodySmall(context)),
          HubGap.sm,
          if (awards.isEmpty)
            Text('Đợt này chưa có ai.', style: HubText.bodySmall(context))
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

void showAwardDetail(BuildContext context, ScholarshipAward a) {
  final state = FamilyHubScope.of(context);
  final board = state.canReviewScholarship;
  final round = state.roundOfAward(a);
  final photo = a.photoPath;
  void congratulate() {
    state.sendFamilyMessage(
      channel: MessageChannelType.clanBroadcast,
      content: 'Chúc mừng ${a.studentName} đạt ${a.title.isEmpty ? 'thành tích học tập' : a.title}'
          '${round == null ? '' : ', năm học ${round.schoolYear}'}. Cả họ tự hào về cháu!',
    );
    showHubSnackBar(context, 'Đã đăng lời chúc mừng lên bảng tin dòng họ.', icon: Icons.campaign_outlined);
  }

  showHubDetailSheet(
    context,
    icon: Icons.workspace_premium_rounded,
    accent: AppTheme.primaryAmber,
    title: a.studentName,
    subtitle: a.title,
    tags: [a.claimed ? 'Đã trao' : 'Chờ trao'],
    lines: [
      if (round != null) HubDetailLine(Icons.calendar_month_outlined, 'Đợt', round.schoolYear)
      else if (a.schoolYear.isNotEmpty) HubDetailLine(Icons.calendar_month_outlined, 'Năm học', a.schoolYear),
      if (a.rewardAmount > 0) HubDetailLine(Icons.payments_outlined, 'Phần thưởng', _vnd(state, a.rewardAmount)),
      if (photo != null) const HubDetailLine(Icons.image_outlined, 'Giấy khen', 'Có ảnh'),
    ],
    // Board: hand over first; once handed over, congratulate (undo is
    // the quieter choice). Others: the certificate, then congratulate.
    primaryLabel: board
        ? (a.claimed ? 'Chúc mừng trên bảng tin' : 'Đã trao')
        : (photo != null ? 'Xem giấy khen' : 'Chúc mừng trên bảng tin'),
    primaryIcon: board
        ? (a.claimed ? Icons.campaign_outlined : Icons.emoji_events_rounded)
        : (photo != null ? Icons.image_outlined : Icons.campaign_outlined),
    onPrimary: () {
      if (board && !a.claimed) {
        _markAwarded(context, state, a);
      } else if (!board && photo != null) {
        _showPhoto(context, photo);
      } else {
        congratulate();
      }
    },
    secondaryLabel: board
        ? (a.claimed ? 'Huỷ trao' : (photo != null ? 'Xem giấy khen' : 'Chúc mừng trên bảng tin'))
        : (photo != null ? 'Chúc mừng trên bảng tin' : null),
    secondaryIcon: board && a.claimed
        ? Icons.undo_rounded
        : (board && photo != null ? Icons.image_outlined : Icons.campaign_outlined),
    onSecondary: () {
      if (board && a.claimed) {
        state.undoScholarshipAwarded(a.id);
        showHubSnackBar(context, 'Đã huỷ trao, quỹ ghi bút toán điều chỉnh.', icon: Icons.undo_rounded);
      } else if (board && photo != null) {
        _showPhoto(context, photo);
      } else {
        congratulate();
      }
    },
    onEdit: board ? () => showAwardForm(context, existing: a) : null,
    deleteLabel: 'Xoá khỏi Bảng vàng',
    onDelete: board
        ? () => deleteWithUndo(context,
            state: state, message: 'Đã xoá khỏi Bảng vàng.', delete: () => state.removeScholarshipAward(a.id))
        : null,
  );
}

// ===========================================================================
// FORMS
// ===========================================================================

/// Send an achievement, or fix and resend a returned one.
Future<void> showScholarshipSubmitForm(BuildContext context,
    {ScholarshipSubmission? resubmit, String? personId, String? personName, String? photoPath}) {
  final state = FamilyHubScope.of(context);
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
    title: resubmit == null ? 'Nộp thành tích' : 'Sửa và nộp lại',
    saveLabel: 'Gửi ban khuyến học',
    onSave: (pageCtx, _) async {
      if (resubmit == null) {
        if (ids.isEmpty) {
          showHubSnackBar(pageCtx, 'Chọn người được khen.');
          return false;
        }
        if (category == 'khac' && detailCtrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, 'Ghi rõ thành tích.');
          return false;
        }
        final block = state.scholarshipBlockReason(
            studentName: name, personId: ids.first, category: category);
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
          showHubSnackBar(pageCtx, 'Đợt khuyến học này đã đóng, không nộp lại được.');
          return false;
        }
      } else {
        state.submitScholarship(
          id: submissionId,
          studentName: name,
          personId: ids.first,
          achievement: detailCtrl.text,
          category: category,
          photoPath: resolvedPhoto,
        );
      }
      showHubSnackBar(pageCtx, 'Đã gửi. Ban khuyến học duyệt xong sẽ báo bạn.', icon: Icons.check_rounded);
      return true;
    },
    builder: (ctx, setForm) => [
      if (resubmit != null && resubmit.reviewNote.isNotEmpty) ...[
        SoftSurfaceCard(
          role: HubColors.warning(ctx),
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Text('Ban khuyến học nhắn: ${resubmit.reviewNote}', style: HubText.bodySmall(ctx)),
        ),
        HubGap.md,
      ],
      HubFormSection(
        title: round == null ? 'Thành tích' : 'Đợt ${round.schoolYear}',
        children: [
          if (resubmit == null)
            HubMemberPicker(
              state: state,
              space: AppSpace.clan,
              label: 'Ai được khen',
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
          _categoryChips(category, (x) => setForm(() => category = x), round: round),
          HubGap.sm,
          TextField(
            controller: detailCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: category == 'khac' ? 'Thành tích' : 'Chi tiết (môn, trường…)',
            ),
          ),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: 'Ảnh giấy khen',
        children: [_photoField(ctx, state, submissionId, photo, (x) => setForm(() => photo = x))],
      ),
    ],
  );
}

class ScholarshipReviewRow extends StatelessWidget {
  final ScholarshipSubmission submission;
  const ScholarshipReviewRow({super.key, required this.submission});

  @override
  Widget build(BuildContext context) {
    final s = submission;
    return HubListRow(
      icon: Icons.workspace_premium_outlined,
      iconColor: AppTheme.primaryAmber,
      title: '${s.studentName} · ${s.title}',
      subtitle: '${s.schoolYear} · ${s.submittedBy} gửi',
      meta: s.photoPath == null ? 'Chưa có ảnh giấy khen' : 'Có ảnh giấy khen',
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => showScholarshipReview(context, s),
    );
  }
}

Future<void> showScholarshipReview(BuildContext context, ScholarshipSubmission s) {
  final state = FamilyHubScope.of(context);
  final round = state.scholarshipRoundById(s.roundId) ?? state.openScholarshipRound;
  final rate = round?.rateFor(s.category) ?? 0;
  final rewardCtrl = TextEditingController(text: rate > 0 ? '$rate' : '');
  final noteCtrl = TextEditingController();
  return openFullScreenForm(
    context: context,
    title: 'Duyệt khuyến học',
    saveLabel: 'Duyệt, lên Bảng vàng',
    extraBottomActions: (pageCtx, _) => [
      OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: HubColors.danger(pageCtx).fg,
          side: BorderSide(color: HubColors.danger(pageCtx).fg),
          minimumSize: const Size(double.infinity, 48),
        ),
        onPressed: () {
          if (noteCtrl.text.trim().isEmpty) {
            showHubSnackBar(pageCtx, 'Ghi lý do để người nộp sửa lại.');
            return;
          }
          state.reviewScholarship(s.id, approve: false, note: noteCtrl.text);
          Navigator.pop(pageCtx);
        },
        child: const Text('Trả lại để sửa'),
      ),
    ],
    onSave: (pageCtx, _) {
      state.reviewScholarship(s.id, approve: true, reward: _digits(rewardCtrl.text), note: noteCtrl.text);
      showHubSnackBar(pageCtx, '${s.studentName} đã lên Bảng vàng.', icon: Icons.emoji_events_rounded);
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: s.studentName,
        children: [
          Text(s.title, style: HubText.title(ctx).copyWith(fontWeight: FontWeight.w700)),
          Text('${s.schoolYear} · ${s.submittedBy} gửi', style: HubText.caption(ctx)),
          if (s.photoPath != null) ...[
            HubGap.sm,
            GestureDetector(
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
              labelText: 'Phần thưởng',
              suffixText: 'đ',
              helperText: rate > 0 ? 'Theo mức của đợt cho "${scholarshipCategoryLabel(s.category)}"' : null,
            ),
          ),
          HubGap.sm,
          TextField(
            controller: noteCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Lời nhắn, hoặc lý do trả lại'),
          ),
        ],
      ),
    ],
  );
}

/// The board writes straight onto the golden board, or edits an entry.
Future<void> showAwardForm(BuildContext context, {ScholarshipAward? existing}) {
  final state = FamilyHubScope.of(context);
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
    title: existing == null ? 'Ghi vào Bảng vàng' : 'Sửa trên Bảng vàng',
    onSave: (pageCtx, _) async {
      if (name.trim().isEmpty) {
        showHubSnackBar(pageCtx, 'Chọn người được khen.');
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
      final award = (existing ??
              ScholarshipAward(
                id: awardId,
                studentName: name,
                achievement: '',
                schoolYear: round?.schoolYear ?? schoolYearOf(DateTime.now()),
                rewardAmount: 0,
                claimed: false,
                roundId: round?.id ?? '',
              ))
          .copyWith(
        studentName: ids.isEmpty ? name : state.resolveMemberName(ids.first, name),
        memberIds: ids,
        achievement: detailCtrl.text.trim(),
        category: category,
        rewardAmount: _digits(rewardCtrl.text),
        photoPath: resolvedPhoto,
        clearPhoto: resolvedPhoto == null,
      );
      if (existing == null) {
        state.addScholarshipAward(award);
      } else {
        state.updateScholarshipAward(award);
      }
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: round == null ? 'Thành tích' : 'Đợt ${round.schoolYear}',
        children: [
          HubMemberPicker(
            state: state,
            space: AppSpace.clan,
            label: 'Ai được khen',
            selectedIds: ids,
            fallbackSelectedText: name,
            onSelected: (picked) => setForm(() {
              ids = picked.map((c) => c.id).toList();
              name = picked.isEmpty ? '' : picked.first.name;
            }),
          ),
          HubGap.sm,
          _categoryChips(category, (x) => setForm(() {
                category = x;
                final r = round?.rateFor(x) ?? 0;
                if (existing == null) rewardCtrl.text = r > 0 ? '$r' : '';
              }), round: round),
          HubGap.sm,
          TextField(
            controller: detailCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Chi tiết (môn, trường…)'),
          ),
          HubGap.sm,
          TextField(
            controller: rewardCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Phần thưởng', suffixText: 'đ'),
          ),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: 'Ảnh giấy khen',
        children: [_photoField(ctx, state, awardId, photo, (x) => setForm(() => photo = x))],
      ),
    ],
  );
}

/// Open or edit a round: school year, dates, the fund that pays, rates.
Future<void> showRoundForm(BuildContext context, {ScholarshipRound? existing}) {
  final state = FamilyHubScope.of(context);
  final thisYear = schoolYearOf(DateTime.now());
  final startY = int.parse(thisYear.substring(0, 4));
  final years = [for (var y = startY; y >= startY - 2; y--) '$y–${y + 1}'];
  var year = existing?.schoolYear ?? thisYear;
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
    title: existing == null ? 'Mở đợt khuyến học' : 'Cài đặt đợt',
    onSave: (pageCtx, _) {
      state.saveScholarshipRound(ScholarshipRound(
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
        rates: {for (final e in rateCtrls.entries) e.key: _digits(e.value.text)},
      ));
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: 'Đợt',
        children: [
          HubChoiceChips<String>(
            label: 'Năm học',
            value: year,
            options: [for (final y in years) HubSelectOption(value: y, label: y)],
            onChanged: (x) => setForm(() => year = x),
          ),
          HubGap.sm,
          HubDatePickerField(
            label: 'Hạn nộp',
            value: deadline,
            allowClear: true,
            onChanged: (x) => setForm(() => deadline = x),
          ),
          HubGap.sm,
          HubDatePickerField(
            label: 'Ngày trao thưởng',
            value: awardDate,
            allowClear: true,
            onChanged: (x) => setForm(() => awardDate = x),
          ),
          HubGap.sm,
          DropdownButtonFormField<String>(
            initialValue: campaigns.any((c) => c.id == fund) ? fund : '',
            decoration: const InputDecoration(labelText: 'Chi từ quỹ'),
            items: [
              const DropdownMenuItem(value: '', child: Text('Không gắn quỹ')),
              for (final c in campaigns) DropdownMenuItem(value: c.id, child: Text(c.title)),
            ],
            onChanged: (x) => setForm(() => fund = x ?? ''),
          ),
          if (existing != null)
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: closed,
              onChanged: (x) => setForm(() => closed = x),
              title: const Text('Đã kết thúc đợt'),
            ),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: 'Mức thưởng',
        children: [
          for (final c in scholarshipCategories)
            if (c.id != 'khac') ...[
              TextField(
                controller: rateCtrls[c.id],
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: c.label, suffixText: 'đ'),
              ),
              HubGap.xs,
            ],
          Text('"Khác": ban khuyến học quyết khi duyệt.', style: HubText.caption(ctx)),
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
    showHubSnackBar(context, 'Đợt này chưa có ai trên Bảng vàng.');
    return;
  }
  final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/google_sans_flex/GoogleSansFlex-Regular.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/google_sans_flex/GoogleSansFlex-Bold.ttf'));
  String branchOf(ScholarshipAward a) {
    for (final id in a.memberIds) {
      final m = state.genealogy.findMember(id);
      if (m != null && m.branch.trim().isNotEmpty) return m.branch.trim();
    }
    return 'Chưa rõ chi';
  }

  final byBranch = <String, List<ScholarshipAward>>{};
  for (final a in awards) {
    byBranch.putIfAbsent(branchOf(a), () => []).add(a);
  }
  final order = {for (var i = 0; i < scholarshipCategories.length; i++) scholarshipCategories[i].id: i};
  final t = state.scholarshipTotals(round.id);
  final clan = state.spaceTitleFor(AppSpace.clan);
  final doc = pw.Document(title: 'Vinh danh khuyến học ${round.schoolYear}', author: 'Gia Ký');
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(36),
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
    build: (ctx) => [
      pw.Text(clan.toUpperCase(), style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700)),
      pw.SizedBox(height: 4),
      pw.Text('DANH SÁCH VINH DANH KHUYẾN HỌC', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
      pw.Text('Năm học ${round.schoolYear}${round.awardDate.isEmpty ? '' : ' · trao ngày ${round.awardDate}'}',
          style: const pw.TextStyle(fontSize: 11)),
      pw.SizedBox(height: 14),
      for (final e in byBranch.entries) ...[
        pw.Text(e.key, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
        pw.TableHelper.fromTextArray(
          headerStyle: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
          cellStyle: const pw.TextStyle(fontSize: 10),
          headers: ['Họ tên', 'Thành tích', 'Phần thưởng'],
          columnWidths: {0: const pw.FlexColumnWidth(3), 1: const pw.FlexColumnWidth(5), 2: const pw.FlexColumnWidth(2)},
          data: [
            for (final a in ([...e.value]..sort((x, y) => (order[x.category] ?? 99).compareTo(order[y.category] ?? 99))))
              [a.studentName, a.title, a.rewardAmount > 0 ? '${formatVndDigits(a.rewardAmount)} đ' : ''],
          ],
        ),
        pw.SizedBox(height: 12),
      ],
      pw.Text('Tổng ${t.count} cháu · tổng thưởng ${formatVndDigits(t.awarded + t.waiting)} đ',
          style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
    ],
  ));
  final bytes = await doc.save();
  final dir = await getApplicationDocumentsDirectory();
  final path = p.join(dir.path, 'vinh_danh_khuyen_hoc_${round.schoolYear.replaceAll('–', '_')}.pdf');
  await File(path).writeAsBytes(bytes, flush: true);
  await SharePlus.instance.share(ShareParams(
    files: [XFile(path)],
    subject: 'Vinh danh khuyến học ${round.schoolYear}',
  ));
}
