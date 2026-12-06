import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/cloud/cloud_clan_service.dart';
import '../../../core/cloud/cloud_family_service.dart' show inviteCodeLength;
import '../../../core/cloud/cloud_scope.dart';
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
import 'space_leave_dialogs.dart';

/// Câu báo cho từng kết quả vào dòng họ bằng mã.
String clanJoinResultMessage(JoinResult result) => switch (result) {
      JoinResult.joined => 'Đã vào dòng họ.',
      JoinResult.notFound => 'Không có mã này. Kiểm tra lại.',
      JoinResult.expired => 'Mã đã hết hạn. Xin người mời mã mới.',
      JoinResult.used => 'Mã đã dùng hết lượt.',
      JoinResult.alreadyMember => 'Bạn đã ở trong họ này.',
    };

String _two(int n) => n.toString().padLeft(2, '0');

String _expiryText(DateTime d) =>
    'Hạn dùng đến ${_two(d.day)}/${_two(d.month)}/${d.year}';

/// Cài đặt → Không gian → Dòng họ: mục "Dòng họ trên máy chủ".
class ClanCloudSection extends StatefulWidget {
  const ClanCloudSection({super.key});

  @override
  State<ClanCloudSection> createState() => _ClanCloudSectionState();
}

class _ClanCloudSectionState extends State<ClanCloudSection> {
  CloudServices? _cloud;
  Stream<AuthUser?>? _userChanges;
  bool _busy = false;
  bool _leaveBusy = false;
  int _leaveRemotePending = 0;
  String _invitePresetLevel = 'member';

  bool get _leaveWaiting => _leaveRemotePending > 0;

  Future<T> _trackLeaveRemote<T>(Future<T> Function() action) async {
    if (mounted) {
      setState(() => _leaveRemotePending++);
    }
    try {
      return await action();
    } finally {
      if (mounted) {
        setState(() => _leaveRemotePending--);
      }
    }
  }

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
          _snack('Đã vào lại dòng họ.');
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
      await cloud.clan!.createClan(user);
      if (mounted) {
        unawaited(requestNotificationPermissionAfterCloudJoin(cloud, state));
        _snack('Đã lập dòng họ trên máy chủ.');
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
      title: 'Vào họ bằng mã mời',
      saveLabel: 'Vào họ',
      onSave: (pageCtx, setFormState) async {
        final code = codeCtrl.text.trim();
        if (code.isEmpty) {
          setFormState(() => error = 'Nhập mã mời.');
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
              _snack(
                result == JoinResult.alreadyMember
                    ? 'Bạn đã ở trong họ này.'
                    : 'Đã vào dòng họ.',
              );
            }
            return true;
          }
          setFormState(() => error = clanJoinResultMessage(result));
        } catch (e) {
          if (pageCtx.mounted) {
            setFormState(() => error = cloudErrorMessage(e));
          }
        }
        return false;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Mã mời dòng họ',
          children: [
            Text(
              'Nhập mã 6 ký tự người trong họ gửi cho bạn.',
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
              decoration: const InputDecoration(
                labelText: 'Mã mời',
                prefixIcon: Icon(Icons.vpn_key_outlined),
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
      await cloud.clan!.createClanInvite(presetLevel: _invitePresetLevel);
    } catch (e) {
      _snack(cloudErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyInvite(ActiveClanInvite invite) async {
    await Clipboard.setData(ClipboardData(text: invite.code));
    HubHaptics.selection();
    _snack('Đã sao chép mã ${invite.code}');
  }

  Future<void> _shareInvite(ActiveClanInvite invite) async {
    await SharePlus.instance.share(
      ShareParams(
        text:
            'Mã vào dòng họ trên Gia Ký: ${invite.code}. ${_expiryText(invite.expiresAt)}.',
        subject: 'Mã mời vào dòng họ',
      ),
    );
  }

  Future<void> _leaveClan(CloudServices cloud, FamilyHubState state) async {
    final clan = cloud.clan;
    if (_leaveBusy || clan == null) return;
    setState(() => _leaveBusy = true);
    try {
      await runLeaveSpaceFlow(
        context: context,
        space: AppSpace.clan,
        state: state,
        fetchServerMembers: () => _trackLeaveRemote(clan.fetchServerMembers),
        fetchServerSpaceName: ({bool requireOnline = false}) =>
            _trackLeaveRemote(
          () => clan.fetchServerSpaceName(requireOnline: requireOnline),
        ),
        onLeave: ({String? successorUid}) => _trackLeaveRemote(
          () => clan.leaveClan(successorUid: successorUid),
        ),
        onDelete: ({required String confirmName}) => _trackLeaveRemote(
          () => clan.deleteClan(confirmName: confirmName),
        ),
      );
    } finally {
      if (mounted) setState(() => _leaveBusy = false);
    }
  }

  Future<void> _deleteClan(CloudServices cloud, FamilyHubState state) async {
    final clan = cloud.clan;
    if (_leaveBusy || clan == null) return;
    setState(() => _leaveBusy = true);
    try {
      await runDeleteSpaceFlow(
        context: context,
        space: AppSpace.clan,
        state: state,
        fetchServerMembers: () => _trackLeaveRemote(clan.fetchServerMembers),
        fetchServerSpaceName: ({bool requireOnline = false}) =>
            _trackLeaveRemote(
          () => clan.fetchServerSpaceName(requireOnline: requireOnline),
        ),
        onLeave: ({String? successorUid}) => _trackLeaveRemote(
          () => clan.leaveClan(successorUid: successorUid),
        ),
        onDelete: ({required String confirmName}) => _trackLeaveRemote(
          () => clan.deleteClan(confirmName: confirmName),
        ),
      );
    } finally {
      if (mounted) setState(() => _leaveBusy = false);
    }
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
        const SectionHeader(title: 'Dòng họ trên máy chủ'),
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
                      'Đang ở bản Dùng thử.',
                      style: TextStyle(
                        fontSize: HubFontSize.body,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ink(context),
                      ),
                    ),
                    const SizedBox(height: HubSpacing.xxs),
                    Text(
                      'Thoát dùng thử để lập hoặc vào dòng họ trên máy chủ.',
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
            label: hubButtonLabel('Thoát dùng thử'),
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
            'Đăng nhập để lập hoặc vào dòng họ trên máy chủ.',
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
            label: hubButtonLabel('Đăng nhập để đồng bộ dòng họ'),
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
            label: hubButtonLabel('Lập dòng họ trên máy chủ'),
            onPressed: _busy ? null : () => _createClan(cloud, state, user),
          ),
          const SizedBox(height: HubSpacing.xs),
        ],
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(double.infinity, 48),
          ),
          icon: const Icon(Icons.vpn_key_outlined, size: 18),
          label: hubButtonLabel('Vào họ bằng mã mời'),
          onPressed:
              _busy ? null : () => _openJoinClanForm(cloud, state, user),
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
                  'Phiên đăng nhập đã hết, đăng nhập lại',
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
            label: hubButtonLabel('Đăng nhập lại'),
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
    final clanName = rawName.isNotEmpty ? rawName : 'Dòng họ';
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
            'Nhiệm vụ: ${duties.join(', ')}',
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
                  ? 'Bạn chưa có quyền sửa mục này. Thay đổi chỉ nằm trên máy.'
                  : syncStatusText(status, clanSync.lastSyncedAt);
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
                      child: hubButtonLabel('Thử lại'),
                    ),
                ],
              );
            },
          ),
        ],
        if (canCreateInvite) ...[
          const SizedBox(height: HubSpacing.sm),
          HubChoiceChips<String>(
            label: 'Cấp khi vào bằng mã',
            value: _invitePresetLevel,
            options: const [
              HubSelectOption(value: 'member', label: 'Thành viên họ'),
              HubSelectOption(value: 'viewer', label: 'Chỉ xem'),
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
            label: hubButtonLabel('Tạo mã mời họ'),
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
        if (!expired) ...[
          const SizedBox(height: HubSpacing.sm),
          if (clanSync != null)
            ValueListenableBuilder<List<CloudMemberInfo>?>(
              valueListenable: clanSync.membersListenable,
              builder: (context, members, _) {
                final soloAdmin = isSoloAdminMemberList(
                  members,
                  uid: state.authAccount.cloudUid,
                );
                return OutlinedButton.icon(
                  style: hubDangerOutlinedStyle(context).copyWith(
                    minimumSize: const WidgetStatePropertyAll(
                      Size(double.infinity, 48),
                    ),
                  ),
                  icon: _leaveWaiting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          soloAdmin
                              ? Icons.delete_forever_rounded
                              : Icons.exit_to_app_rounded,
                          size: 18,
                        ),
                  label: hubButtonLabel(soloAdmin ? 'Xoá họ' : 'Rời dòng họ'),
                  onPressed: _leaveBusy
                      ? null
                      : () => soloAdmin
                          ? _deleteClan(cloud, state)
                          : _leaveClan(cloud, state),
                );
              },
            )
          else
            OutlinedButton.icon(
              style: hubDangerOutlinedStyle(context).copyWith(
                minimumSize: const WidgetStatePropertyAll(
                  Size(double.infinity, 48),
                ),
              ),
              icon: _leaveWaiting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.exit_to_app_rounded, size: 18),
              label: hubButtonLabel('Rời dòng họ'),
              onPressed: _leaveBusy ? null : () => _leaveClan(cloud, state),
            ),
        ],
      ],
    );
  }

  Widget _inviteBox(BuildContext context, ActiveClanInvite invite) {
    final levelText =
        invite.presetLevel == 'viewer' ? 'Chỉ xem' : 'Thành viên họ';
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
                  '$levelText · ${_expiryText(invite.expiresAt)}',
                  TextStyle(
                    fontSize: HubFontSize.caption,
                    color: AppTheme.muted(context),
                  ),
                ),
              ],
            ),
          ),
          IconButton.filledTonal(
            tooltip: 'Sao chép mã',
            icon: const Icon(Icons.copy_rounded, size: 20),
            onPressed: () => _copyInvite(invite),
          ),
          const SizedBox(width: HubSpacing.xxs),
          IconButton.filledTonal(
            tooltip: 'Chia sẻ mã',
            icon: const Icon(Icons.share_rounded, size: 20),
            onPressed: () => _shareInvite(invite),
          ),
        ],
      ),
    );
  }
}
