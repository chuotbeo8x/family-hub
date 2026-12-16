import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../scholarship/presentation/scholarship_screens.dart';

import '../../../core/l10n/app_locale.dart';
import '../../../core/media/media_compress_service.dart';
import '../../../core/media/media_pick_helper.dart';
import '../../../core/platform/platform_capabilities.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/avatar_source_sheet.dart';
import '../../../core/widgets/hub_components.dart';
import '../../inbox/presentation/conversation_screens.dart';
import '../../notebook/presentation/item_detail_sheets.dart';
import '../../settings/presentation/settings_screen.dart';
import '../../../core/utils/hub_clock.dart';
import '../../genealogy/data/genealogy_state.dart' show clanTraditionalTitleLabel;

/// Opens the profile of a person (space member, family-tree person…).
Future<void> openMemberProfile(BuildContext context, String personId) {
  return Navigator.of(context).push(
    HubPageRoute<void>(builder: (_) => MemberProfileScreen(personId: personId)),
  );
}

bool _isSelfPerson(FamilyHubState state, String pid) =>
    pid == state.currentActorPersonId ||
    (state.myPersonId.isNotEmpty && pid == state.myPersonId) ||
    (state.myClanPersonId.isNotEmpty && pid == state.myClanPersonId);

String _canonicalPersonId(FamilyHubState state, String rawId) {
  final stripped = rawId.startsWith('gen_') ? rawId.substring(4) : rawId;
  for (final space in const [AppSpace.family, AppSpace.clan]) {
    for (final m in state.spaceSettings(space).members) {
      if (m.id == stripped || m.id == rawId) {
        return m.effectivePersonId;
      }
    }
  }
  return stripped;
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
    final pid = _canonicalPersonId(state, personId);
    final isSelf = _isSelfPerson(state, pid);
    final canEscPop = context.hubUsesSplitView && Navigator.of(context).canPop();
    return HubEscShortcut(
      enabled: canEscPop,
      trapFocusScope: canEscPop,
      onEscape: () => Navigator.of(context).maybePop(),
      child: Scaffold(
        backgroundColor: AppTheme.canvasColor(context),
        appBar: AppBar(
          title: Text(
            isSelf
                ? context.l10n.memberProfileSelfTitle
                : context.l10n.genealogyProfile,
          ),
        ),
        body: MemberProfileBody(personId: pid, embedded: false),
      ),
    );
  }
}

class MemberProfileBody extends StatelessWidget {
  final String personId;
  final bool embedded;
  final ScrollController? scrollController;

  const MemberProfileBody({
    super.key,
    required this.personId,
    this.embedded = false,
    this.scrollController,
  });

  Future<void> _pickAvatar(
    BuildContext context,
    FamilyHubState state, {
    required String personId,
    required AppSpace? memberSpace,
    required SpaceMember? member,
    required bool isSelf,
    required bool hasAvatar,
  }) async {
    final choice = await pickAvatarSource(
      context,
      hasAvatar: hasAvatar,
      canUseAccountPhoto: isSelf && state.canUseAccountPhoto,
    );
    if (choice == null || !context.mounted) return;
    if (choice == AvatarSourceChoice.remove) {
      _removeAvatar(
        state,
        personId: personId,
        memberSpace: memberSpace,
        member: member,
        isSelf: isSelf,
      );
      return;
    }
    if (choice == AvatarSourceChoice.accountPhoto) {
      final ref = await state.importAccountPhoto(
        media: MediaPickHelper.resolveMedia(context, state),
      );
      if (ref == null && context.mounted) {
        showHubSnackBar(context, context.l10n.commonGooglePhotoFailed);
      }
      return;
    }
    final src = choice == AvatarSourceChoice.camera
        ? ImageSource.camera
        : ImageSource.gallery;

    if (isSelf) {
      final bytes = await MediaPickHelper.pickSingleBytes(src);
      if (bytes == null || bytes.isEmpty || !context.mounted) return;
      await state.updateMyAvatarFromBytes(
        bytes,
        media: MediaPickHelper.resolveMedia(context, state),
      );
      return;
    }
    final isClanTarget = memberSpace == AppSpace.clan;
    final ref = await MediaPickHelper.pickAndStageImage(
      context,
      state: state,
      source: src,
      spaceScope: isClanTarget ? 'clan' : 'family',
      spaceId: isClanTarget ? state.cloudClanId : state.cloudFamilyId,
      category: isClanTarget ? 'genealogy' : 'avatars',
      recordId: personId,
      fieldName: isClanTarget ? 'portraitPath' : 'avatarPath',
      maxLongEdge: MediaCompressService.avatarMaxLongEdge,
    );
    if (ref == null || !context.mounted) return;
    if (member != null && memberSpace != null) {
      state.updateSpaceMember(memberSpace, member.copyWith(avatarPath: ref));
    } else {
      state.syncPersonFields(
        personId: personId,
        avatarPath: ref,
        syncGenealogy: !state.isClanCloudBound,
      );
    }
  }

  void _removeAvatar(
    FamilyHubState state, {
    required String personId,
    required AppSpace? memberSpace,
    required SpaceMember? member,
    required bool isSelf,
  }) {
    if (isSelf) {
      state.clearMyAvatar();
      return;
    }
    if (member != null && memberSpace != null) {
      state.updateSpaceMember(
        memberSpace,
        member.copyWith(clearAvatar: true),
      );
    } else {
      state.syncPersonFields(
        personId: personId,
        clearAvatar: true,
        syncGenealogy: !state.isClanCloudBound,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final l10n = context.l10n;
    final pid = _canonicalPersonId(state, personId);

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
      fallback: member?.relation ?? treeMember?.relation ?? context.l10n.roleMember,
    );
    final isSelf = _isSelfPerson(state, pid);
    final avatarPath = isSelf
        ? (state.userProfile.avatarPath ??
            person?.avatarPath ??
            member?.avatarPath ??
            treeMember?.portraitPath)
        : (memberSpace == AppSpace.clan
            ? (treeMember?.portraitPath ?? member?.avatarPath)
            : (person?.avatarPath ??
                member?.avatarPath ??
                treeMember?.portraitPath));
    final hasAvatar = avatarPath != null && avatarPath.trim().isNotEmpty;
    // Phone only for close family or when shared with the clan (DEC-006).
    final phone = state.canSeeContactOf(pid)
        ? [person?.phone, member?.phone, treeMember?.phone].firstWhere(
            (p) => p != null && p.trim().isNotEmpty,
            orElse: () => '')!
        : '';
    final province = [person?.province, member?.province, treeMember?.province]
        .firstWhere((p) => p != null && p.trim().isNotEmpty, orElse: () => '')!;
    final birthDate = [person?.birthDate, member?.birthDate, treeMember?.birthDate]
        .firstWhere((d) => d != null && d.trim().isNotEmpty, orElse: () => null);
    final birthYear = person?.birthYear ?? treeMember?.birthYear;
    final genderLabel = switch (person?.gender) {
      PersonGender.male => l10n.commonMale,
      PersonGender.female => l10n.commonFemale,
      _ => switch (treeMember?.effectiveGender) {
          'male' => l10n.commonMale,
          'female' => l10n.commonFemale,
          _ => '',
        },
    };
    final age = FamilyHubState.ageOn(birthDate, birthYear, hubNow());
    final isAlive = person?.isAlive ?? treeMember?.isAlive ?? true;
    final canSelfEditMember = isSelf &&
        !state.isSeniorAccount &&
        !(memberSpace == AppSpace.clan &&
            state.currentAccessLevel(AppSpace.clan) == SpaceAccessLevel.viewer);
    final canEdit = member != null &&
        memberSpace != null &&
        (state.canManageMembers(memberSpace) || canSelfEditMember);
    final canEditAvatar = isAlive &&
        !state.isSeniorAccount &&
        (isSelf
            ? state.canEditMyAvatar
            : (canEdit &&
                !(memberSpace == AppSpace.clan &&
                    state.isClanCloudBound &&
                    !state.canEditTreePerson(pid) &&
                    !state.canSelfEditTreePerson(pid))));
    final accent = Theme.of(context).colorScheme.primary;

    final meds = state.medicinesForPerson(pid);
    final vaccines = state.vaccinesForPerson(pid)
      ..sort((a, b) => (a.completed ? 1 : 0).compareTo(b.completed ? 1 : 0));
    final tasks = state.openTasksForPerson(pid);
    final exams = state.examsForPerson(pid);
    final awards = state.scholarshipsForPerson(pid);
    final nextBirthday = isAlive ? FamilyHubState.daysToBirthday(birthDate, hubNow()) : null;

    void callMember() {
      if (!PlatformCapabilities.canCallPhoneDirect) {
        showHubSnackBar(
          context,
          PlatformCapabilities.directCallPhoneNotice(
              name, state.maskPhone(phone)),
          icon: Icons.call_rounded,
        );
        return;
      }
      NativeActionsService.dialPhone(phone);
    }

    return ListView(
      controller: scrollController,
      physics: AppTheme.scrollPhysics,
      padding: hubPagePadding(
        context,
        top: embedded ? 8 : HubSpacing.xs,
        bottom: HubSpacing.xl,
        maxWidth: 760,
      ),
      children: [
          // ---- Header ----
          SoftSurfaceCard(
            padding: const EdgeInsets.all(HubSpacing.md),
            child: Column(
              children: [
                EditableAvatar(
                  name: name,
                  avatarPath: avatarPath,
                  size: 72,
                  startColor: accent,
                  endColor: accent.withValues(alpha: 0.72),
                  onTap: canEditAvatar
                      ? () => _pickAvatar(
                            context,
                            state,
                            personId: pid,
                            memberSpace: memberSpace,
                            member: member,
                            isSelf: isSelf,
                            hasAvatar: hasAvatar,
                          )
                      : null,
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
                    if (age != null && isAlive) l10n.memberProfileAge(age),
                    if (!isAlive) l10n.commonPassedAway,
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
                          label: clanTraditionalTitleLabel(
                              treeMember!.traditionalTitle, context.l10n),
                          icon: Icons.workspace_premium_rounded,
                          backgroundColor: AppTheme.tintAmber(context),
                          textColor: AppTheme.onTintAmber(context),
                        ),
                      for (final (space, m) in memberships)
                        StatusPill(
                          label:
                              '${space.labelIn(l10n)}: ${m.accessLevel.shortLabelFor(space, l10n)}',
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
                  Builder(builder: (_) {
                    final actionCount = (phone.isNotEmpty && !isSelf ? 1 : 0) +
                        (!isSelf ? 1 : 0) +
                        (canEdit ? 1 : 0);
                    return ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: math.min(420.0, actionCount * 180.0),
                      ),
                      child: Row(
                        children: [
                          if (phone.isNotEmpty && !isSelf)
                            _ProfileAction(
                              icon: Icons.call_rounded,
                              label: l10n.commonCall,
                              onTap: callMember,
                            ),
                          if (!isSelf)
                            _ProfileAction(
                              icon: Icons.chat_bubble_outline_rounded,
                              label: l10n.memberProfileMessage,
                              onTap: () => openDirectConversation(context, pid),
                            ),
                          if (canEdit)
                            _ProfileAction(
                              icon: Icons.edit_outlined,
                              label: l10n.commonEdit,
                              onTap: () => showSpaceMemberEditor(
                                context,
                                state,
                                memberSpace,
                                existing: member,
                              ),
                            ),
                        ],
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),

          // ---- Contact ----
          if (phone.isNotEmpty ||
              province.isNotEmpty ||
              birthDate != null ||
              genderLabel.isNotEmpty)
            HubSection(
              title: l10n.memberProfileInfo,
              child: HubListGroup(
                children: [
                  if (genderLabel.isNotEmpty)
                    HubListRow(
                      icon: Icons.person_outline_rounded,
                      title: genderLabel,
                      subtitle: l10n.commonGender,
                    ),
                  if (phone.isNotEmpty)
                    HubListRow(
                      icon: Icons.phone_outlined,
                      title: state.maskPhone(phone),
                      subtitle: l10n.memberProfilePhone,
                      onTap: isSelf ? null : callMember,
                    ),
                  if (birthDate != null && birthDate.isNotEmpty)
                    HubListRow(
                      icon: Icons.cake_outlined,
                      title: birthDate,
                      subtitle: nextBirthday == null
                          ? l10n.commonBirthDate
                          : (nextBirthday == 0
                              ? l10n.memberProfileBirthdayToday
                              : l10n.memberProfileBirthdayIn(nextBirthday)),
                    ),
                  if (province.isNotEmpty)
                    HubListRow(
                      icon: Icons.place_outlined,
                      title: province,
                      subtitle: l10n.memberProfileLivesIn,
                    ),
                  if (treeMember != null)
                    HubListRow(
                      icon: Icons.account_tree_outlined,
                      title: l10n.memberProfileGenerationNumber(
                            treeMember.generation,
                          ) +
                          (treeMember.branch.isNotEmpty
                              ? ' · ${treeMember.branch}'
                              : ''),
                      subtitle: l10n.commonGenealogy,
                    ),
                ],
              ),
            ),

          // ---- Health ----
          if (meds.isNotEmpty || vaccines.isNotEmpty)
            HubSection(
              title: l10n.memberProfileHealth,
              child: HubListGroup(
                children: [
                  for (final d in meds)
                    HubListRow(
                      icon: Icons.medication_rounded,
                      iconColor: AppTheme.loveRose,
                      title: d.title,
                      subtitle: d.scheduleSummary,
                      trailing: state.isDoseTakenOn(d) ? const _DoneMark() : null,
                      onTap: () => showMedicineDetail(context, state, d),
                    ),
                  for (final v in vaccines)
                    HubListRow(
                      icon: Icons.vaccines_rounded,
                      iconColor: AppTheme.primaryEmerald,
                      title: v.name,
                      subtitle: v.completed
                          ? l10n.commonVaccinatedOn(v.scheduledDate)
                          : l10n.memberProfileVaccinePlanned(v.scheduledDate),
                      trailing: v.completed ? const _DoneMark() : null,
                      onTap: () => showVaccineDetail(context, state, v),
                    ),
                ],
              ),
            ),

          // ---- Tasks ----
          if (tasks.isNotEmpty)
            HubSection(
              title: l10n.memberProfileTasks,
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
              title: l10n.memberProfileStudy,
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
    );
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
