import 'package:flutter/material.dart';
import '../../scholarship/presentation/scholarship_screens.dart';

import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../inbox/presentation/conversation_screens.dart';
import '../../notebook/presentation/item_detail_sheets.dart';
import '../../settings/presentation/settings_screen.dart';

/// Opens the profile of a person (space member, family-tree person…).
Future<void> openMemberProfile(BuildContext context, String personId) {
  return Navigator.of(context).push(
    HubPageRoute<void>(builder: (_) => MemberProfileScreen(personId: personId)),
  );
}

/// One person in one place: who they are, how to reach them, and what is
/// going on for them (medicine, vaccines, tasks, study). Everyone in the
/// space can look; only admins see "Sửa".
class MemberProfileScreen extends StatelessWidget {
  final String personId;
  const MemberProfileScreen({super.key, required this.personId});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final pid = personId;

    // Where this person is a member, family first.
    final memberships = <(AppSpace, SpaceMember)>[
      for (final space in const [AppSpace.family, AppSpace.clan])
        for (final m in state.spaceSettings(space).members)
          if (m.effectivePersonId == pid || m.id == pid) (space, m),
    ];
    final member = memberships.isEmpty ? null : memberships.first.$2;
    final memberSpace = memberships.isEmpty ? null : memberships.first.$1;
    final person = state.personForId(pid);
    final treeMember = state.genealogy.findMember(pid);

    final name = state.personDisplayName(pid);
    final relation = state.relativeRelationFor(
      pid,
      fallback: member?.relation ?? treeMember?.relation ?? 'Thành viên',
    );
    final isSelf = pid == state.currentActorPersonId;
    // Phone only for close family or when shared with the clan (DEC-006).
    final phone = state.canSeeContactOf(pid)
        ? [member?.phone, person?.phone, treeMember?.phone].firstWhere(
            (p) => p != null && p.trim().isNotEmpty,
            orElse: () => '')!
        : '';
    final province = [member?.province, person?.province, treeMember?.province]
        .firstWhere((p) => p != null && p.trim().isNotEmpty, orElse: () => '')!;
    final birthDate =
        member?.birthDate ?? person?.birthDate ?? treeMember?.birthDate;
    final birthYear = person?.birthYear ?? treeMember?.birthYear ??
        _yearOf(birthDate);
    final age = birthYear == null ? null : DateTime.now().year - birthYear;
    final isAlive = person?.isAlive ?? treeMember?.isAlive ?? true;
    final canEdit = member != null &&
        memberSpace != null &&
        state.canManageMembers(memberSpace);
    final accent = Theme.of(context).colorScheme.primary;

    final meds = state.medicinesForPerson(pid);
    final vaccines = state.vaccinesForPerson(pid)
      ..sort((a, b) => (a.completed ? 1 : 0).compareTo(b.completed ? 1 : 0));
    final tasks = state.openTasksForPerson(pid);
    final exams = state.examsForPerson(pid);
    final awards = state.scholarshipsForPerson(pid);
    final nextBirthday = _daysToBirthday(birthDate);

    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(title: Text(isSelf ? 'Hồ sơ của bạn' : 'Hồ sơ')),
      body: ListView(
        physics: AppTheme.scrollPhysics,
        padding: const EdgeInsets.fromLTRB(
            HubSpacing.md, HubSpacing.xs, HubSpacing.md, HubSpacing.xl),
        children: [
          // ---- Header ----
          SoftSurfaceCard(
            padding: const EdgeInsets.all(HubSpacing.md),
            child: Column(
              children: [
                PersonMonogramAvatar(
                  name: name,
                  size: 72,
                  startColor: accent,
                  endColor: accent.withValues(alpha: 0.72),
                ),
                HubGap.sm,
                Text(
                  name,
                  textAlign: TextAlign.center,
                  style: HubText.heading(context),
                ),
                HubGap.xxs,
                Text(
                  [
                    if (!isSelf) relation,
                    if (age != null && isAlive) '$age tuổi',
                    if (!isAlive) 'Đã mất',
                  ].join(' · '),
                  textAlign: TextAlign.center,
                  style: HubText.bodySmall(context)
                      .copyWith(color: AppTheme.muted(context)),
                ),
                if (memberships.isNotEmpty ||
                    (treeMember?.traditionalTitle ?? '').isNotEmpty) ...[
                  HubGap.xs,
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: HubSpacing.xs,
                    runSpacing: HubSpacing.xs,
                    children: [
                      if ((treeMember?.traditionalTitle ?? '').isNotEmpty)
                        StatusPill(
                          label: treeMember!.traditionalTitle,
                          icon: Icons.workspace_premium_rounded,
                          backgroundColor: AppTheme.tintAmber(context),
                          textColor: AppTheme.onTintAmber(context),
                        ),
                      for (final (space, m) in memberships)
                        StatusPill(
                          label:
                              '${space.shortLabel}: ${m.accessLevel.shortLabelFor(space)}',
                          backgroundColor:
                              AppTheme.tintSurface(context, m.accessLevel.color),
                          textColor:
                              AppTheme.accentText(context, m.accessLevel.color),
                        ),
                      for (final (space, m) in memberships)
                        if (space == AppSpace.clan)
                          for (final d in m.dutyList)
                            StatusPill(
                              label: d.label,
                              icon: d.icon,
                              backgroundColor: AppTheme.tintSurface(context, AppTheme.primaryEmerald),
                              textColor: AppTheme.accentText(context, AppTheme.primaryEmerald),
                            ),
                    ],
                  ),
                ],
                if (isAlive && (phone.isNotEmpty || !isSelf || canEdit)) ...[
                  HubGap.md,
                  Row(
                    children: [
                      if (phone.isNotEmpty && !isSelf)
                        _ProfileAction(
                          icon: Icons.call_rounded,
                          label: 'Gọi',
                          onTap: () => NativeActionsService.dialPhone(phone),
                        ),
                      if (!isSelf)
                        _ProfileAction(
                          icon: Icons.chat_bubble_outline_rounded,
                          label: 'Nhắn',
                          onTap: () => openDirectConversation(context, pid),
                        ),
                      if (canEdit)
                        _ProfileAction(
                          icon: Icons.edit_outlined,
                          label: 'Sửa',
                          onTap: () => showSpaceMemberEditor(
                            context,
                            state,
                            memberSpace,
                            existing: member,
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          // ---- Contact ----
          if (phone.isNotEmpty || province.isNotEmpty || birthDate != null)
            HubSection(
              title: 'Thông tin',
              child: HubListGroup(
                children: [
                  if (phone.isNotEmpty)
                    HubListRow(
                      icon: Icons.phone_outlined,
                      title: state.maskPhone(phone),
                      subtitle: 'Điện thoại',
                      onTap: isSelf
                          ? null
                          : () => NativeActionsService.dialPhone(phone),
                    ),
                  if (birthDate != null && birthDate.isNotEmpty)
                    HubListRow(
                      icon: Icons.cake_outlined,
                      title: birthDate,
                      subtitle: nextBirthday == null
                          ? 'Ngày sinh'
                          : (nextBirthday == 0
                              ? 'Sinh nhật hôm nay'
                              : 'Sinh nhật sau $nextBirthday ngày nữa'),
                    ),
                  if (province.isNotEmpty)
                    HubListRow(
                      icon: Icons.place_outlined,
                      title: province,
                      subtitle: 'Nơi ở',
                    ),
                  if (treeMember != null)
                    HubListRow(
                      icon: Icons.account_tree_outlined,
                      title: 'Đời thứ ${treeMember.generation}'
                          '${treeMember.branch.isNotEmpty ? ' · ${treeMember.branch}' : ''}',
                      subtitle: 'Gia phả',
                    ),
                ],
              ),
            ),

          // ---- Health ----
          if (meds.isNotEmpty || vaccines.isNotEmpty)
            HubSection(
              title: 'Sức khoẻ',
              child: HubListGroup(
                children: [
                  for (final d in meds)
                    HubListRow(
                      icon: Icons.medication_rounded,
                      iconColor: AppTheme.loveRose,
                      title: d.title,
                      subtitle: d.scheduleSummary,
                      trailing: d.taken ? const _DoneMark() : null,
                      onTap: () => showMedicineDetail(context, state, d),
                    ),
                  for (final v in vaccines)
                    HubListRow(
                      icon: Icons.vaccines_rounded,
                      iconColor: AppTheme.primaryEmerald,
                      title: v.name,
                      subtitle: v.completed
                          ? 'Đã tiêm · ${v.scheduledDate}'
                          : 'Dự kiến ${v.scheduledDate}',
                      trailing: v.completed ? const _DoneMark() : null,
                      onTap: () => showVaccineDetail(context, state, v),
                    ),
                ],
              ),
            ),

          // ---- Tasks ----
          if (tasks.isNotEmpty)
            HubSection(
              title: 'Việc đang làm',
              child: HubListGroup(
                children: [
                  for (final t in tasks)
                    HubListRow(
                      icon: Icons.task_alt_rounded,
                      iconColor: AppTheme.accentTeal,
                      title: t.title,
                      subtitle: t.scheduleSummary,
                      onTap: () => showTaskDetail(context, state, t),
                    ),
                ],
              ),
            ),

          // ---- Study ----
          if (exams.isNotEmpty || awards.isNotEmpty)
            HubSection(
              title: 'Học tập',
              child: HubListGroup(
                children: [
                  for (final e in exams)
                    HubListRow(
                      icon: Icons.school_rounded,
                      iconColor: AppTheme.accentIndigo,
                      title: e.title,
                      subtitle: e.examDate,
                      onTap: () => showExamDetail(context, state, e),
                    ),
                  for (final a in awards)
                    HubListRow(
                      icon: Icons.workspace_premium_rounded,
                      iconColor: AppTheme.primaryAmber,
                      title: a.achievement,
                      subtitle: a.schoolYear,
                      onTap: () => showAwardDetail(context, a),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static int? _yearOf(String? ddmmyyyy) {
    if (ddmmyyyy == null) return null;
    final parts = ddmmyyyy.split('/');
    if (parts.length != 3) return null;
    return int.tryParse(parts[2]);
  }

  /// Days until the next birthday from "dd/mm" or "dd/mm/yyyy".
  static int? _daysToBirthday(String? date) {
    if (date == null) return null;
    final parts = date.split('/');
    if (parts.length < 2) return null;
    final d = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (d == null || m == null || m < 1 || m > 12 || d < 1 || d > 31) {
      return null;
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    var next = DateTime(now.year, m, d);
    if (next.isBefore(today)) next = DateTime(now.year + 1, m, d);
    return next.difference(today).inDays;
  }
}

class _ProfileAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ProfileAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: HubSpacing.xxs),
        child: Material(
          color: AppTheme.tintSurface(context, primary),
          borderRadius: HubRadius.mdAll,
          child: InkWell(
            borderRadius: HubRadius.mdAll,
            onTap: () {
              HubHaptics.selection();
              onTap();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: HubSpacing.sm),
              child: Column(
                children: [
                  Icon(icon, color: AppTheme.accentText(context, primary)),
                  HubGap.xxs,
                  Text(
                    label,
                    maxLines: 1,
                    style: HubText.label(context).copyWith(
                      color: AppTheme.accentText(context, primary),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DoneMark extends StatelessWidget {
  const _DoneMark();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: HubSpacing.sm, top: 2),
      child: Icon(Icons.check_circle_rounded,
          size: 20, color: HubColors.success(context).fg),
    );
  }
}
