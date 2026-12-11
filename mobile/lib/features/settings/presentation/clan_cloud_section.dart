import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/widgets/usage_limit_sheet.dart';
import '../../../core/cloud/usage_limits.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/cloud/cloud_clan_service.dart';
import '../../../core/cloud/cloud_family_service.dart' show inviteCodeLength;
import '../../../core/cloud/cloud_scope.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/state/app_state.dart';
import '../../../core/sync/cloud_member_info.dart';
import '../../../core/sync/sync_engine.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_select.dart';
import '../../onboarding/presentation/account_identity_sheets.dart'
    show requestNotificationPermissionAfterCloudJoin;
import '../../onboarding/presentation/sign_in_screen.dart';
import 'account_sync_section.dart';
import 'family_invite_section.dart' show inviteExpiryText;
import 'space_leave_dialogs.dart';
import 'space_leave_page.dart';

/// Câu báo cho từng kết quả vào dòng họ bằng mã.
String clanJoinResultMessage(JoinResult result, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (result) {
    JoinResult.joined => t.clanJoined,
    JoinResult.notFound => t.clanCodeNotFound,
    JoinResult.expired => t.clanCodeExpired,
    JoinResult.used => t.clanCodeUsed,
    JoinResult.alreadyMember => t.clanAlreadyMember,
  };
}

/// Cài đặt → Không gian → Dòng họ: mục "Dòng họ trên máy chủ".
/// Mở trang "Rời hoặc xoá dòng họ" (L-001: giấu sâu ở cuối Không gian >
/// Dòng họ).
Future<void> openClanLeavePage(
  BuildContext context,
  CloudServices cloud,
  FamilyHubState state,
) {
  final clan = cloud.clan;
  if (clan == null) return Future.value();
  final rawName = state.spaceSettings(AppSpace.clan).name.trim();
  return Navigator.of(context).push<void>(
    HubPageRoute<void>(
      builder: (_) => SpaceLeavePage(
        space: AppSpace.clan,
        spaceName: rawName.isNotEmpty ? rawName : context.l10n.commonClan,
        members: cloud.clanSync?.membersListenable ??
            ValueNotifier<List<CloudMemberInfo>?>(null),
        myUid: state.authAccount.cloudUid,
        runFlow: (ctx, track) => runLeaveSpaceFlow(
          context: ctx,
          space: AppSpace.clan,
          state: state,
          fetchServerMembers: () => track(clan.fetchServerMembers),
          fetchServerSpaceName: ({bool requireOnline = false}) => track(
            () => clan.fetchServerSpaceName(requireOnline: requireOnline),
          ),
          onLeave: ({String? successorUid}) =>
              track(() => clan.leaveClan(successorUid: successorUid)),
          onDelete: ({required String confirmName}) =>
              track(() => clan.deleteClan(confirmName: confirmName)),
        ),
      ),
    ),
  );
}

class ClanCloudSection extends StatefulWidget {
  const ClanCloudSection({super.key});

  @override
  State<ClanCloudSection> createState() => _ClanCloudSectionState();
}

class _ClanCloudSectionState extends State<ClanCloudSection> {
  CloudServices? _cloud;
  Stream<AuthUser?>? _userChanges;
  bool _busy = false;
  String _invitePresetLevel = 'member';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final cloud = CloudScope.maybeOf(context);
    if (!identical(cloud, _cloud)) {
      _cloud = cloud;
      _userChanges = cloud?.auth.userChanges;
    }
  }

  void _snack(String message) {
    if (mounted) showHubSnackBar(context, message);
  }

  /// [_snack] with a line from the language file, read after any await.
  void _snackL(String Function(AppLocalizations l10n) text) {
    if (mounted) showHubSnackBar(context, text(context.l10n));
  }

  Future<void> _signIn(CloudServices cloud, FamilyHubState state) async {
    if (_busy) return;
    HubHaptics.selection();
    final user = await signInForCloud(context, cloud.auth);
    if (user == null || !mounted) return;
    state.syncFromFirebaseUser(user);
    state.setCloudSessionExpired(false);
    if (!state.hasClan && cloud.clan != null) {
      setState(() => _busy = true);
      try {
        final resumed = await cloud.clan!.resumeClan(user);
        if (resumed && mounted) {
          unawaited(requestNotificationPermissionAfterCloudJoin(cloud, state));
          _snackL((l) => l.clanBackIn);
        }
      } catch (_) {
        // Bỏ qua nếu mất mạng; người dùng vẫn đã đăng nhập.
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    }
  }

  Future<void> _createClan(
    CloudServices cloud,
    FamilyHubState state,
    AuthUser user,
  ) async {
    if (_busy || cloud.clan == null) return;
    HubHaptics.selection();
    setState(() => _busy = true);
    try {
      if (await stopIfOverLimit(
          context, (l) => l.checkCreateSpace(LimitSpace.clan))) {
        return;
      }
      await cloud.clan!.createClan(user);
      if (mounted) {
        unawaited(requestNotificationPermissionAfterCloudJoin(cloud, state));
        _snackL((l) => l.clanCreatedOnline);
      }
    } catch (e) {
      _snack(cloudErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openJoinClanForm(
    CloudServices cloud,
    FamilyHubState state,
    AuthUser user,
  ) async {
    if (_busy || cloud.clan == null) return;
    final codeCtrl = TextEditingController();
    String? error;
    await openFullScreenForm(
      context: context,
      title: context.l10n.clanJoinWithCode,
      saveLabel: context.l10n.clanJoin,
      onSave: (pageCtx, setFormState) async {
        final code = codeCtrl.text.trim();
        if (code.isEmpty) {
          setFormState(() => error = pageCtx.l10n.clanEnterCode);
          return false;
        }
        try {
          final result = await cloud.clan!.joinClanWithCode(user, code);
          if (!pageCtx.mounted) return false;
          if (result == JoinResult.joined ||
              (result == JoinResult.alreadyMember && state.isClanCloudBound)) {
            if (mounted) {
              unawaited(
                requestNotificationPermissionAfterCloudJoin(cloud, state),
              );
              _snackL((l) => clanJoinResultMessage(result, l));
            }
            return true;
          }
          setFormState(() => error = clanJoinResultMessage(result, pageCtx.l10n));
        } catch (e) {
          if (pageCtx.mounted) {
            setFormState(() => error = cloudErrorMessage(e));
          }
        }
        return false;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: pageCtx.l10n.clanInviteCode,
          children: [
            Text(
              pageCtx.l10n.clanEnterCodeHint,
              style: TextStyle(
                fontSize: HubFontSize.small,
                color: AppTheme.muted(pageCtx),
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: codeCtrl,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              maxLength: inviteCodeLength,
              decoration: InputDecoration(
                labelText: pageCtx.l10n.commonInviteCode,
                prefixIcon: const Icon(Icons.vpn_key_outlined),
                counterText: '',
              ),
              onChanged: (_) {
                if (error != null) setFormState(() => error = null);
              },
            ),
            if (error != null) ...[
              const SizedBox(height: HubSpacing.xs),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    size: 18,
                    color: AppTheme.accentText(pageCtx, AppTheme.loveRose),
                  ),
                  const SizedBox(width: HubSpacing.xs),
                  Expanded(
                    child: Text(
                      error!,
                      style: TextStyle(
                        fontSize: HubFontSize.small,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.accentText(pageCtx, AppTheme.loveRose),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ],
    );
  }

  Future<void> _retry(CloudServices cloud, FamilyHubState state) async {
    final cid = state.cloudClanId;
    final clanSync = cloud.clanSync;
    if (cid == null || clanSync == null) return;
    try {
      await clanSync.startSpace(cid);
    } catch (_) {}
  }

  Future<void> _createInvite(CloudServices cloud) async {
    if (_busy || cloud.clan == null) return;
    setState(() => _busy = true);
    try {
      final cid = FamilyHubScope.of(context).cloudClanId;
      if (cid != null &&
          await stopIfOverLimit(
              context, (l) => l.checkInvite(LimitSpace.clan, cid))) {
        return;
      }
      await cloud.clan!.createClanInvite(presetLevel: _invitePresetLevel);
    } catch (e) {
      _snack(cloudErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyInvite(ActiveClanInvite invite) async {
    final copied = context.l10n.inviteCopiedCode(invite.code);
    await Clipboard.setData(ClipboardData(text: invite.code));
    HubHaptics.selection();
    _snack(copied);
  }

  Future<void> _shareInvite(ActiveClanInvite invite) async {
    await SharePlus.instance.share(
      ShareParams(
        text: context.l10n.clanShareText(
            invite.code, inviteExpiryText(invite.expiresAt, context.l10n)),
        subject: context.l10n.genealogyInviteShareSubject,
      ),
    );
  }

  Widget _oneLine(String text, TextStyle style) => Text(
        text,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: style,
      );

  @override
  Widget build(BuildContext context) {
    final cloud = _cloud;
    if (cloud == null || cloud.clan == null) {
      return const SizedBox.shrink();
    }
    final state = FamilyHubScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: context.l10n.clanOnlineTitle),
        const SizedBox(height: HubSpacing.xs),
        StreamBuilder<AuthUser?>(
          stream: _userChanges,
          builder: (context, _) {
            final user = cloud.auth.currentUser;
            return SoftSurfaceCard(
              padding: const EdgeInsets.all(HubSpacing.md),
              child: _buildBody(context, cloud, state, user),
            );
          },
        ),
      ],
    );
  }

  Widget _buildBody(
    BuildContext context,
    CloudServices cloud,
    FamilyHubState state,
    AuthUser? user,
  ) {
    if (state.isExploreMode) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const SoftIconBadge(
                icon: Icons.explore_outlined,
                color: AppTheme.primaryAmber,
                size: 40,
              ),
              const SizedBox(width: HubSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.clanInTrial,
                      style: TextStyle(
                        fontSize: HubFontSize.body,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ink(context),
                      ),
                    ),
                    const SizedBox(height: HubSpacing.xxs),
                    Text(
                      context.l10n.clanExitTrialHint,
                      style: TextStyle(
                        fontSize: HubFontSize.caption,
                        color: AppTheme.muted(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: HubSpacing.sm),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 48),
            ),
            icon: const Icon(Icons.explore_off_rounded, size: 18),
            label: hubButtonLabel(context.l10n.accountExitTrial),
            onPressed: () => exitExploreFromUi(context, state),
          ),
        ],
      );
    }

    if (state.isClanCloudBound) {
      return _connected(context, cloud, state, user);
    }

    if (state.cloudSessionExpired || (state.isAnyCloudBound && user == null)) {
      return _expiredBanner(context, cloud, state);
    }

    if (user == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.l10n.clanSignInHint,
            style: TextStyle(
              fontSize: HubFontSize.small,
              color: AppTheme.muted(context),
            ),
          ),
          const SizedBox(height: HubSpacing.sm),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, 48),
            ),
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.login_rounded, size: 18),
            label: hubButtonLabel(context.l10n.clanSignInButton),
            onPressed: _busy ? null : () => _signIn(cloud, state),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.hasClan) ...[
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, 48),
            ),
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.cloud_upload_rounded, size: 18),
            label: hubButtonLabel(context.l10n.clanCreateOnline),
            onPressed: _busy ? null : () => _createClan(cloud, state, user),
          ),
          const SizedBox(height: HubSpacing.xs),
        ],
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(double.infinity, 48),
          ),
          icon: const Icon(Icons.vpn_key_outlined, size: 18),
          label: hubButtonLabel(context.l10n.clanJoinWithCode),
          onPressed: _busy ? null : () => _openJoinClanForm(cloud, state, user),
        ),
      ],
    );
  }

  Widget _expiredBanner(
    BuildContext context,
    CloudServices cloud,
    FamilyHubState state,
  ) {
    return Container(
      padding: const EdgeInsets.all(HubSpacing.sm),
      decoration: BoxDecoration(
        color: AppTheme.tintAmber(context),
        borderRadius: HubRadius.smAll,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.lock_clock_rounded,
                size: 18,
                color: AppTheme.onTintAmber(context),
              ),
              const SizedBox(width: HubSpacing.xs),
              Expanded(
                child: Text(
                  context.l10n.accountSessionExpired,
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.onTintAmber(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: HubSpacing.xs),
          FilledButton.icon(
            icon: const Icon(Icons.login_rounded, size: 18),
            label: hubButtonLabel(context.l10n.accountSignInAgain),
            onPressed: () => reSignInExpiredSession(context, cloud, state),
          ),
        ],
      ),
    );
  }

  Widget _connected(
    BuildContext context,
    CloudServices cloud,
    FamilyHubState state,
    AuthUser? user,
  ) {
    final expired = state.cloudSessionExpired || user == null;
    final rawName = state.spaceSettings(AppSpace.clan).name.trim();
    final clanName = rawName.isNotEmpty ? rawName : context.l10n.commonClan;
    final level = state.currentAccessLevel(AppSpace.clan);
    final levelLabel = level.labelFor(AppSpace.clan);
    final duties = [
      for (final d in ClanDuty.values)
        if (state.authAccount.cloudClanDuties.contains(d.name)) d.label,
    ];
    final canCreateInvite = !expired &&
        (level == SpaceAccessLevel.admin || level == SpaceAccessLevel.manager);
    final clanSync = cloud.clanSync;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            SoftIconBadge(
              icon: expired
                  ? Icons.lock_clock_rounded
                  : Icons.account_tree_rounded,
              color: expired ? AppTheme.primaryAmber : AppTheme.primaryEmerald,
              size: 42,
            ),
            const SizedBox(width: HubSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _oneLine(
                    clanName,
                    TextStyle(
                      fontSize: HubFontSize.body,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.ink(context),
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xxs),
                  _oneLine(
                    levelLabel,
                    TextStyle(
                      fontSize: HubFontSize.caption,
                      color: AppTheme.muted(context),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (duties.isNotEmpty) ...[
          const SizedBox(height: HubSpacing.xs),
          Text(
            context.l10n.clanMyDuties(duties.join(', ')),
            style: TextStyle(
              fontSize: HubFontSize.small,
              color: AppTheme.inkSecondaryOf(context),
            ),
          ),
        ],
        if (expired) ...[
          const SizedBox(height: HubSpacing.sm),
          _expiredBanner(context, cloud, state),
        ],
        if (clanSync != null) ...[
          const SizedBox(height: HubSpacing.sm),
          AnimatedBuilder(
            animation: Listenable.merge([
              clanSync.status,
              clanSync.lastErrorListenable,
            ]),
            builder: (context, _) {
              final status = clanSync.status.value;
              final permissionError =
                  status == SyncStatus.error && clanSync.isPermissionDenied;
              final problem = status == SyncStatus.error ||
                  status == SyncStatus.off ||
                  status == SyncStatus.offline;
              final color = switch (status) {
                SyncStatus.synced => AppTheme.primaryEmerald,
                SyncStatus.error => AppTheme.loveRose,
                _ => AppTheme.primaryAmber,
              };
              final icon = switch (status) {
                SyncStatus.synced => Icons.cloud_done_rounded,
                SyncStatus.offline => Icons.cloud_off_rounded,
                SyncStatus.syncing => Icons.cloud_sync_rounded,
                _ => Icons.error_outline_rounded,
              };
              final statusText = permissionError
                  ? context.l10n.clanNoEditRight
                  : syncStatusText(status, clanSync.lastSyncedAt, context.l10n);
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 20,
                    color: AppTheme.accentText(context, color),
                  ),
                  const SizedBox(width: HubSpacing.xs),
                  Expanded(
                    child: permissionError
                        ? Text(
                            statusText,
                            style: TextStyle(
                              fontSize: HubFontSize.small,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.accentText(
                                context,
                                AppTheme.loveRose,
                              ),
                            ),
                          )
                        : _oneLine(
                            statusText,
                            TextStyle(
                              fontSize: HubFontSize.small,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.ink(context),
                            ),
                          ),
                  ),
                  if (problem && !expired)
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.accentText(
                          context,
                          Theme.of(context).colorScheme.primary,
                        ),
                        minimumSize: const Size(44, 44),
                        padding: const EdgeInsets.symmetric(
                          horizontal: HubSpacing.sm,
                        ),
                      ),
                      onPressed: _busy ? null : () => _retry(cloud, state),
                      child: hubButtonLabel(context.l10n.commonRetry),
                    ),
                ],
              );
            },
          ),
        ],
        if (canCreateInvite) ...[
          const SizedBox(height: HubSpacing.sm),
          HubChoiceChips<String>(
            label: context.l10n.clanInviteLevel,
            value: _invitePresetLevel,
            options: [
              HubSelectOption(value: 'member', label: context.l10n.roleClanMember),
              HubSelectOption(value: 'viewer', label: context.l10n.roleViewer),
            ],
            onChanged: (v) => setState(() => _invitePresetLevel = v),
          ),
          const SizedBox(height: HubSpacing.sm),
          FilledButton.tonalIcon(
            style: FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, 48),
            ),
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.person_add_alt_1_rounded, size: 18),
            label: hubButtonLabel(context.l10n.clanCreateInvite),
            onPressed: _busy ? null : () => _createInvite(cloud),
          ),
          ValueListenableBuilder<ActiveClanInvite?>(
            valueListenable: cloud.clan!.activeInviteListenable,
            builder: (context, _, __) {
              final active = cloud.clan!.activeInvite;
              if (active == null) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: HubSpacing.sm),
                child: _inviteBox(context, active),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _inviteBox(BuildContext context, ActiveClanInvite invite) {
    final levelText =
        invite.presetLevel == 'viewer' ? context.l10n.roleViewer : context.l10n.roleClanMember;
    return Container(
      padding: const EdgeInsets.all(HubSpacing.sm),
      decoration: BoxDecoration(
        color: AppTheme.tintSurface(context, AppTheme.primaryEmerald),
        borderRadius: HubRadius.smAll,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    invite.code,
                    key: const ValueKey('clan_invite_code'),
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: HubFontSize.display,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 4,
                      color: AppTheme.ink(context),
                    ),
                  ),
                ),
                const SizedBox(height: HubSpacing.xxs),
                _oneLine(
                  '$levelText · ${inviteExpiryText(invite.expiresAt, context.l10n)}',
                  TextStyle(
                    fontSize: HubFontSize.caption,
                    color: AppTheme.muted(context),
                  ),
                ),
              ],
            ),
          ),
          IconButton.filledTonal(
            tooltip: context.l10n.commonCopyCode,
            icon: const Icon(Icons.copy_rounded, size: 20),
            onPressed: () => _copyInvite(invite),
          ),
          const SizedBox(width: HubSpacing.xxs),
          IconButton.filledTonal(
            tooltip: context.l10n.inviteShareCode,
            icon: const Icon(Icons.share_rounded, size: 20),
            onPressed: () => _shareInvite(invite),
          ),
        ],
      ),
    );
  }
}
