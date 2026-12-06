import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/cloud/cloud_family_service.dart';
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
import 'space_leave_dialogs.dart';

const signOutWarning =
    'Mọi dữ liệu của tài khoản trên máy này sẽ bị xoá, gồm sổ gia đình, '
    'hồ sơ, cây gia phả, mục Cá nhân và Két giấy tờ. Dữ liệu gia đình '
    'vẫn còn trên máy chủ.\n\nNên sao lưu Két giấy tờ trước khi đăng xuất.';

String _two(int n) => n.toString().padLeft(2, '0');

/// Chữ cho trạng thái đồng bộ.
String syncStatusText(SyncStatus status, DateTime? lastSyncedAt) {
  switch (status) {
    case SyncStatus.synced:
      final t = lastSyncedAt?.toLocal();
      return t == null
          ? 'Đã đồng bộ'
          : 'Đã đồng bộ lúc ${_two(t.hour)}:${_two(t.minute)}';
    case SyncStatus.offline:
      return 'Chưa có mạng, sẽ gửi khi có mạng';
    case SyncStatus.syncing:
      return 'Đang đồng bộ';
    case SyncStatus.error:
      return 'Đồng bộ lỗi, thử lại';
    case SyncStatus.off:
      return 'Chưa bật đồng bộ';
  }
}

enum _Connect { create, join }

/// Mở lại màn đăng nhập khi phiên Firebase hết hạn; chặn nếu đăng nhập nhầm
/// sang tài khoản khác với tài khoản đang gắn nhà.
Future<void> reSignInExpiredSession(
  BuildContext context,
  CloudServices cloud,
  FamilyHubState state,
) async {
  final current = cloud.auth.currentUser;
  if (current != null && current.uid != state.authAccount.cloudUid) {
    await cloud.auth.signOut().catchError((Object _) {});
  }
  if (!context.mounted) return;
  final outcome = await Navigator.of(context).push<SignInOutcome>(
    HubPageRoute<SignInOutcome>(builder: (_) => SignInScreen(auth: cloud.auth)),
  );
  final user = outcome?.user;
  if (user == null || !context.mounted) return;
  final expectedUid = state.authAccount.cloudUid;
  if (expectedUid != null &&
      expectedUid.isNotEmpty &&
      user.uid != expectedUid) {
    try {
      await cloud.auth.signOut();
    } catch (_) {}
    if (context.mounted) {
      showHubSnackBar(
        context,
        'Hãy đăng nhập đúng tài khoản trước đó hoặc đăng xuất trước.',
      );
    }
    return;
  }
  state.syncFromFirebaseUser(user);
  state.setCloudSessionExpired(false);
  final fid = state.cloudFamilyId;
  if (fid != null && cloud.sync.status.value == SyncStatus.off) {
    try {
      await cloud.sync.startSpace(fid);
    } catch (_) {}
  }
  final cid = state.cloudClanId;
  final clanSync = cloud.clanSync;
  if (cid != null &&
      clanSync != null &&
      clanSync.status.value == SyncStatus.off) {
    try {
      await clanSync.startSpace(cid);
    } catch (_) {}
  }
}

/// Hỏi xác nhận và thoát chế độ Dùng thử về sổ thật (nếu có) hoặc màn chào.
Future<void> exitExploreFromUi(
  BuildContext context,
  FamilyHubState state,
) async {
  final ok = await showHubDialog(
    context: context,
    title: 'Thoát dùng thử?',
    message: 'Quay về sổ của bạn hoặc màn chào.',
    confirmLabel: 'Thoát dùng thử',
  );
  if (!ok || !context.mounted) return;
  final navigator = Navigator.of(context);
  await state.exitExploreMode();
  if (navigator.canPop()) {
    navigator.popUntil((r) => r.isFirst);
  }
}

/// Cài đặt, mục "Tài khoản & đồng bộ". Chỉ hiện khi app có máy chủ.
class AccountSyncSection extends StatefulWidget {
  const AccountSyncSection({super.key});

  @override
  State<AccountSyncSection> createState() => _AccountSyncSectionState();
}

class _AccountSyncSectionState extends State<AccountSyncSection> {
  CloudServices? _cloud;
  Stream<AuthUser?>? _userChanges;
  String _invitePresetLevel = 'member';
  String? _seniorTargetPersonId;
  bool _inviteBusy = false;
  bool _leaveBusy = false;
  int _leaveRemotePending = 0;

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

  // ---------------------------------------------------------------- actions

  Future<void> _connect(CloudServices cloud, FamilyHubState state) async {
    HubHaptics.selection();
    if (state.isExploreMode) {
      await exitExploreFromUi(context, state);
      return;
    }
    final user = await signInForCloud(context, cloud.auth);
    if (user == null || !mounted) return;
    // Tra trước, vào sau: máy đang có dữ liệu gia đình thì hỏi trước khi
    // thay bằng dữ liệu của nhà trên server.
    final FamilyMembership? found;
    try {
      found = await cloud.family.findFamily(user);
    } catch (e) {
      _snack(cloudErrorMessage(e));
      return;
    }
    if (!mounted) return;
    if (found != null) {
      if (cloud.family.hasLocalFamilyData) {
        final ok = await showHubDialog(
          context: context,
          title: 'Thay dữ liệu trên máy?',
          message: replaceLocalDataMessage,
          confirmLabel: 'Vào nhà',
          danger: true,
        );
        if (!ok) {
          // Không vào nhà: đăng xuất tài khoản, dữ liệu trên máy giữ nguyên.
          try {
            await cloud.auth.signOut();
          } catch (_) {}
          return;
        }
      }
      try {
        await cloud.family.enterFamily(user, found);
        if (!mounted) return;
        unawaited(requestNotificationPermissionAfterCloudJoin(cloud, state));
        _snack('Đã vào lại nhà của bạn.');
      } catch (e) {
        _snack(cloudErrorMessage(e));
      }
      return;
    }
    final choice = await showHubSheet<_Connect>(
      context: context,
      title: 'Đồng bộ sổ này',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HubButton(
            label: 'Đưa sổ này lên máy chủ',
            icon: Icons.cloud_upload_rounded,
            expand: true,
            size: HubButtonSize.lg,
            onPressed: () => Navigator.of(ctx).pop(_Connect.create),
          ),
          const SizedBox(height: HubSpacing.xs),
          HubButton(
            label: 'Vào nhà bằng mã mời',
            icon: Icons.vpn_key_outlined,
            kind: HubButtonKind.secondary,
            expand: true,
            onPressed: () => Navigator.of(ctx).pop(_Connect.join),
          ),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case _Connect.create:
        try {
          await cloud.family.createFamily(user);
          if (!mounted) return;
          unawaited(requestNotificationPermissionAfterCloudJoin(cloud, state));
          _snack('Đã đưa sổ lên máy chủ.');
        } catch (e) {
          _snack(cloudErrorMessage(e));
        }
      case _Connect.join:
        await openJoinWithCode(
          context,
          cloud: cloud,
          user: user,
          replacesLocalData: true,
          onJoined: () {
            if (mounted) {
              unawaited(
                requestNotificationPermissionAfterCloudJoin(cloud, state),
              );
            }
            _snack('Đã vào nhà.');
          },
        );
    }
  }

  Future<void> _retry(CloudServices cloud, FamilyHubState state) async {
    final fid = state.cloudFamilyId;
    if (fid == null) return;
    try {
      await cloud.sync.start(familyId: fid);
    } catch (_) {
      // Trạng thái đã báo lỗi; người dùng thử lại được.
    }
  }

  Future<void> _linkGoogle(CloudServices cloud) async {
    try {
      await cloud.auth.linkGoogle();
      _snack('Đã liên kết Google.');
    } on AuthCancelled {
      return;
    } catch (e) {
      _snack(cloudErrorMessage(e));
    }
    if (mounted) setState(() {});
  }

  List<HubSelectOption<String>> _seniorCandidateOptions(FamilyHubState state) {
    final myPid = state.myPersonId;
    final members = state.spaceSettings(AppSpace.family).members;
    final options = <HubSelectOption<String>>[];
    final seen = <String>{};
    for (final m in members) {
      final pid = m.effectivePersonId;
      if (pid.isEmpty || pid == myPid || !seen.add(pid)) continue;
      final person = state.personForId(pid);
      if (person != null && !person.isAlive) continue;
      final displayName =
          (person != null && person.fullName.trim().isNotEmpty)
              ? person.fullName.trim()
              : m.name.trim();
      if (displayName.isEmpty) continue;
      final rel = state.relativeRelationFor(pid, fallback: m.relation).trim();
      options.add(
        HubSelectOption<String>(
          value: pid,
          label: displayName,
          subtitle: rel.isNotEmpty ? rel : null,
          icon: Icons.person_rounded,
        ),
      );
    }
    return options;
  }

  Future<void> _createInvite(CloudServices cloud, FamilyHubState state) async {
    if (_inviteBusy) return;
    setState(() => _inviteBusy = true);
    try {
      if (_invitePresetLevel == 'senior') {
        final options = _seniorCandidateOptions(state);
        final validTargetId =
            options.any((o) => o.value == _seniorTargetPersonId)
                ? _seniorTargetPersonId
                : null;
        String? targetName;
        if (validTargetId != null) {
          for (final o in options) {
            if (o.value == validTargetId) {
              targetName = o.label;
              break;
            }
          }
        }
        await cloud.family.createInviteCode(
          ttl: const Duration(minutes: 30),
          maxUses: 1,
          presetLevel: 'senior',
          targetPersonId: validTargetId,
          targetName: targetName,
        );
      } else {
        await cloud.family.createInviteCode(
          ttl: const Duration(days: 7),
          presetLevel: 'member',
        );
      }
    } catch (e) {
      _snack(cloudErrorMessage(e));
    } finally {
      if (mounted) setState(() => _inviteBusy = false);
    }
  }

  String _expiryText(DateTime d) {
    return 'Hạn dùng đến ${_two(d.day)}/${_two(d.month)}/${d.year}';
  }

  Future<void> _copyInvite(ActiveInviteCode invite) async {
    await Clipboard.setData(ClipboardData(text: invite.code));
    HubHaptics.selection();
    _snack('Đã sao chép mã ${invite.code}');
  }

  Future<void> _shareInvite(ActiveInviteCode invite) async {
    final text = invite.presetLevel == 'senior'
        ? 'Mã ghép máy Gia Ký${invite.targetName != null ? ' cho ${invite.targetName}' : ''}: ${invite.code}. Mở Gia Ký, chọn "Máy của ông bà" rồi nhập mã (dùng trong 30 phút).'
        : 'Mã vào nhà trên Gia Ký: ${invite.code}. ${_expiryText(invite.expiresAt)}.';
    await SharePlus.instance.share(ShareParams(
      text: text,
      subject: invite.presetLevel == 'senior'
          ? 'Mã ghép máy Ông/Bà'
          : 'Mã mời vào nhà',
    ));
  }

  Future<void> _leaveFamily(CloudServices cloud, FamilyHubState state) async {
    if (_leaveBusy) return;
    setState(() => _leaveBusy = true);
    try {
      await runLeaveSpaceFlow(
        context: context,
        space: AppSpace.family,
        state: state,
        fetchServerMembers: () =>
            _trackLeaveRemote(cloud.family.fetchServerMembers),
        fetchServerSpaceName: ({bool requireOnline = false}) =>
            _trackLeaveRemote(
          () => cloud.family.fetchServerSpaceName(requireOnline: requireOnline),
        ),
        onLeave: ({String? successorUid}) => _trackLeaveRemote(
          () => cloud.family.leaveFamily(successorUid: successorUid),
        ),
        onDelete: ({required String confirmName}) => _trackLeaveRemote(
          () => cloud.family.deleteFamily(confirmName: confirmName),
        ),
      );
    } finally {
      if (mounted) setState(() => _leaveBusy = false);
    }
  }

  Future<void> _deleteFamily(CloudServices cloud, FamilyHubState state) async {
    if (_leaveBusy) return;
    setState(() => _leaveBusy = true);
    try {
      await runDeleteSpaceFlow(
        context: context,
        space: AppSpace.family,
        state: state,
        fetchServerMembers: () =>
            _trackLeaveRemote(cloud.family.fetchServerMembers),
        fetchServerSpaceName: ({bool requireOnline = false}) =>
            _trackLeaveRemote(
          () => cloud.family.fetchServerSpaceName(requireOnline: requireOnline),
        ),
        onLeave: ({String? successorUid}) => _trackLeaveRemote(
          () => cloud.family.leaveFamily(successorUid: successorUid),
        ),
        onDelete: ({required String confirmName}) => _trackLeaveRemote(
          () => cloud.family.deleteFamily(confirmName: confirmName),
        ),
      );
    } finally {
      if (mounted) setState(() => _leaveBusy = false);
    }
  }

  Future<void> _signOut(CloudServices cloud, FamilyHubState state) async {
    final ok = await showHubDialog(
      context: context,
      title: 'Đăng xuất?',
      message: signOutWarning,
      confirmLabel: 'Đăng xuất',
      danger: true,
    );
    if (!ok || !mounted) return;
    final navigator = Navigator.of(context);
    try {
      await cloud.signOutAndClear();
    } catch (e) {
      _snack(cloudErrorMessage(e));
      return;
    }
    // Máy đã dọn xong: về màn chào dù đăng xuất Firebase có lỗi.
    Object? authError;
    try {
      await cloud.auth.signOut();
    } catch (e) {
      authError = e;
    }
    navigator.popUntil((r) => r.isFirst);
    if (authError != null && navigator.mounted) {
      showHubSnackBar(navigator.context, cloudErrorMessage(authError));
    }
  }

  // ------------------------------------------------------------------- view

  @override
  Widget build(BuildContext context) {
    final cloud = _cloud;
    if (cloud == null) return const SizedBox.shrink();
    final state = FamilyHubScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(title: 'Tài khoản & đồng bộ'),
        const SizedBox(height: HubSpacing.xs),
        StreamBuilder<AuthUser?>(
          stream: _userChanges,
          builder: (context, _) {
            final user = cloud.auth.currentUser;
            return SoftSurfaceCard(
              padding: const EdgeInsets.all(HubSpacing.md),
              child: state.isCloudBound
                  ? _connected(context, cloud, state, user)
                  : state.isClanCloudBound
                      ? _clanOnly(context, cloud, state, user)
                      : _notConnected(context, cloud, state, user),
            );
          },
        ),
      ],
    );
  }

  Widget _oneLine(String text, TextStyle style) => Text(
        text,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: style,
      );

  Widget _accountRow(BuildContext context,
      {required IconData icon,
      required Color color,
      required String title,
      String? subtitle,
      Widget? trailing}) {
    return Row(
      children: [
        SoftIconBadge(icon: icon, color: color, size: 42),
        const SizedBox(width: HubSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _oneLine(
                title,
                TextStyle(
                  fontSize: HubFontSize.body,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.ink(context),
                ),
              ),
              if (subtitle != null && subtitle.isNotEmpty) ...[
                const SizedBox(height: HubSpacing.xxs),
                _oneLine(
                  subtitle,
                  TextStyle(
                    fontSize: HubFontSize.caption,
                    color: AppTheme.muted(context),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) trailing,
      ],
    );
  }

  Widget _notConnected(BuildContext context, CloudServices cloud,
      FamilyHubState state, AuthUser? user) {
    final row = InkWell(
      borderRadius: HubRadius.smAll,
      onTap: () => _connect(cloud, state),
      child: _accountRow(
        context,
        icon: Icons.cloud_off_rounded,
        color: AppTheme.accentIndigo,
        title: user == null ? 'Đăng nhập để đồng bộ' : 'Đồng bộ sổ này',
        subtitle:
            user?.email ?? 'Cả nhà dùng chung sổ, đổi máy không mất dữ liệu.',
        trailing:
            Icon(Icons.chevron_right_rounded, color: AppTheme.muted(context)),
      ),
    );
    if (user == null) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row,
        const SizedBox(height: HubSpacing.sm),
        OutlinedButton.icon(
          style: hubDangerOutlinedStyle(context).copyWith(
            minimumSize:
                const WidgetStatePropertyAll(Size(double.infinity, 48)),
          ),
          icon: const Icon(Icons.logout_rounded, size: 18),
          label: hubButtonLabel('Đăng xuất'),
          onPressed: () => _signOut(cloud, state),
        ),
      ],
    );
  }

  ({String title, String subtitle}) _accountIdentity(
    FamilyHubState state,
    AuthUser? user,
  ) {
    final fbName = user?.displayName?.trim() ?? '';
    final profileName = state.userProfile.fullName.trim();
    final name = profileName.isNotEmpty
        ? profileName
        : (fbName.isNotEmpty
            ? fbName
            : state.authAccount.displayName.trim());
    final fbEmail = user?.email?.trim() ?? '';
    final email =
        fbEmail.isNotEmpty ? fbEmail : state.authAccount.email.trim();
    return (
      title: name.isNotEmpty ? name : (email.isNotEmpty ? email : 'Tài khoản'),
      subtitle: name.isNotEmpty ? email : '',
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

  Widget _signOutButton(
    BuildContext context,
    CloudServices cloud,
    FamilyHubState state,
  ) {
    return OutlinedButton.icon(
      style: hubDangerOutlinedStyle(context).copyWith(
        minimumSize: const WidgetStatePropertyAll(Size(double.infinity, 48)),
      ),
      icon: const Icon(Icons.logout_rounded, size: 18),
      label: hubButtonLabel('Đăng xuất'),
      onPressed: () => _signOut(cloud, state),
    );
  }

  Widget _clanOnly(
    BuildContext context,
    CloudServices cloud,
    FamilyHubState state,
    AuthUser? user,
  ) {
    final expired = state.cloudSessionExpired || user == null;
    final id = _accountIdentity(state, user);
    final rawClanName = state.spaceSettings(AppSpace.clan).name.trim();
    final clanName = rawClanName.isNotEmpty ? rawClanName : 'Dòng họ';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _accountRow(
          context,
          icon: expired
              ? Icons.lock_clock_rounded
              : Icons.verified_user_rounded,
          color: expired ? AppTheme.primaryAmber : AppTheme.primaryEmerald,
          title: id.title,
          subtitle: id.subtitle,
        ),
        if (expired) ...[
          const SizedBox(height: HubSpacing.sm),
          _expiredBanner(context, cloud, state),
        ] else ...[
          const SizedBox(height: HubSpacing.sm),
          Row(
            children: [
              Icon(
                Icons.account_tree_rounded,
                size: 20,
                color: AppTheme.accentText(context, AppTheme.primaryEmerald),
              ),
              const SizedBox(width: HubSpacing.xs),
              Expanded(
                child: _oneLine(
                  'Đang gắn dòng họ: $clanName',
                  TextStyle(
                    fontSize: HubFontSize.small,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.ink(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: HubSpacing.sm),
          FilledButton.tonalIcon(
            style: FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, 48),
            ),
            icon: const Icon(Icons.home_outlined, size: 18),
            label: hubButtonLabel('Đồng bộ sổ gia đình'),
            onPressed: () => _connect(cloud, state),
          ),
        ],
        const SizedBox(height: HubSpacing.sm),
        _signOutButton(context, cloud, state),
      ],
    );
  }

  Widget _connected(BuildContext context, CloudServices cloud,
      FamilyHubState state, AuthUser? user) {
    final expired = state.cloudSessionExpired || user == null;
    final id = _accountIdentity(state, user);
    final usesGoogle = user?.providers.contains('google.com') ?? false;
    final isAdmin = state.authAccount.cloudLevel == 'admin';
    final isSenior = state.authAccount.cloudLevel == 'senior';
    final seniorOptions =
        (!expired && isAdmin) ? _seniorCandidateOptions(state) : const <HubSelectOption<String>>[];
    final validSeniorTargetId =
        seniorOptions.any((o) => o.value == _seniorTargetPersonId)
            ? _seniorTargetPersonId
            : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _accountRow(
          context,
          icon: expired
              ? Icons.lock_clock_rounded
              : Icons.verified_user_rounded,
          color: expired ? AppTheme.primaryAmber : AppTheme.primaryEmerald,
          title: id.title,
          subtitle: id.subtitle,
        ),
        if (expired) ...[
          const SizedBox(height: HubSpacing.sm),
          _expiredBanner(context, cloud, state),
        ],
        const SizedBox(height: HubSpacing.sm),
        ValueListenableBuilder<SyncStatus>(
          valueListenable: cloud.sync.status,
          builder: (context, status, _) {
            final problem =
                status == SyncStatus.error || status == SyncStatus.off;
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
            return Row(
              children: [
                Icon(icon,
                    size: 20, color: AppTheme.accentText(context, color)),
                const SizedBox(width: HubSpacing.xs),
                Expanded(
                  child: _oneLine(
                    syncStatusText(status, cloud.sync.lastSyncedAt),
                    TextStyle(
                      fontSize: HubFontSize.small,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.ink(context),
                    ),
                  ),
                ),
                if (problem && !expired)
                  HubButton(
                    label: 'Thử lại',
                    kind: HubButtonKind.text,
                    size: HubButtonSize.sm,
                    onPressed: () => _retry(cloud, state),
                  ),
              ],
            );
          },
        ),
        if (!expired && !usesGoogle && !isSenior) ...[
          const SizedBox(height: HubSpacing.sm),
          HubButton(
            label: 'Liên kết Google',
            icon: Icons.link_rounded,
            kind: HubButtonKind.secondary,
            expand: true,
            onPressed: () => _linkGoogle(cloud),
          ),
        ],
        if (!expired && isAdmin) ...[
          const SizedBox(height: HubSpacing.sm),
          HubChoiceChips<String>(
            label: 'Loại mã mời',
            value: _invitePresetLevel,
            options: const [
              HubSelectOption(
                value: 'member',
                label: 'Thành viên',
                icon: Icons.group_add_rounded,
              ),
              HubSelectOption(
                value: 'senior',
                label: 'Máy của ông bà',
                icon: Icons.elderly_rounded,
              ),
            ],
            onChanged: (v) => setState(() => _invitePresetLevel = v),
          ),
          if (_invitePresetLevel == 'senior' && seniorOptions.isNotEmpty) ...[
            const SizedBox(height: HubSpacing.sm),
            HubSelectField<String>(
              label: 'Hồ sơ ông bà (tuỳ chọn)',
              placeholder: 'Tự tạo hồ sơ mới khi ghép',
              value: validSeniorTargetId,
              allowClear: true,
              clearLabel: 'Không gắn sẵn hồ sơ',
              leadingIcon: Icons.elderly_rounded,
              options: seniorOptions,
              onChanged: (v) => setState(() => _seniorTargetPersonId = v),
            ),
          ],
          const SizedBox(height: HubSpacing.sm),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.accentText(
                context,
                Theme.of(context).colorScheme.primary,
              ),
              minimumSize: const Size(double.infinity, 48),
            ),
            icon: _inviteBusy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.person_add_alt_1_rounded, size: 18),
            label: hubButtonLabel('Tạo mã mời'),
            onPressed: _inviteBusy ? null : () => _createInvite(cloud, state),
          ),
          ValueListenableBuilder<ActiveInviteCode?>(
            valueListenable: cloud.family.activeInviteListenable,
            builder: (context, _, __) {
              final active = cloud.family.activeInvite;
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
          ValueListenableBuilder<List<CloudMemberInfo>?>(
            valueListenable: cloud.sync.membersListenable,
            builder: (context, members, _) {
              final soloAdmin = isSoloAdminMemberList(
                members,
                uid: state.authAccount.cloudUid,
              );
              return OutlinedButton.icon(
                style: hubDangerOutlinedStyle(context).copyWith(
                  minimumSize:
                      const WidgetStatePropertyAll(Size(double.infinity, 48)),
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
                label: hubButtonLabel(soloAdmin ? 'Xoá nhà' : 'Rời nhà'),
                onPressed: _leaveBusy
                    ? null
                    : () => soloAdmin
                        ? _deleteFamily(cloud, state)
                        : _leaveFamily(cloud, state),
              );
            },
          ),
        ],
        const SizedBox(height: HubSpacing.sm),
        OutlinedButton.icon(
          style: hubDangerOutlinedStyle(context).copyWith(
            minimumSize:
                const WidgetStatePropertyAll(Size(double.infinity, 48)),
          ),
          icon: const Icon(Icons.logout_rounded, size: 18),
          label: hubButtonLabel('Đăng xuất'),
          onPressed: () => _signOut(cloud, state),
        ),
      ],
    );
  }

  Widget _inviteBox(BuildContext context, ActiveInviteCode invite) {
    final isSenior = invite.presetLevel == 'senior';
    final meta = isSenior
        ? 'Máy của ông bà${invite.targetName != null ? ' · ${invite.targetName}' : ''} · Dùng trong 30 phút'
        : _expiryText(invite.expiresAt);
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
                    key: const ValueKey('invite_code'),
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
                  meta,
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
