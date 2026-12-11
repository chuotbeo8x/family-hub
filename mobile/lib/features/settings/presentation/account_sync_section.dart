import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/widgets/usage_limit_sheet.dart';
import '../../../core/cloud/usage_limits.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/cloud/cloud_family_service.dart';
import '../../../core/cloud/cloud_scope.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/state/app_state.dart';
import '../../../core/sync/sync_engine.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../onboarding/presentation/account_identity_sheets.dart'
    show requestNotificationPermissionAfterCloudJoin;
import '../../onboarding/presentation/sign_in_screen.dart';
import '../../onboarding/presentation/web_qr_login.dart';
import 'space_leave_dialogs.dart';
import 'space_leave_page.dart';
import 'web_devices_screen.dart';
import '../../../core/utils/date_format.dart';

/// The sign-out message in the app language (tests look for it).
String get signOutWarning => appL10n.accountSignOutWarning;

/// Mở trang "Rời hoặc xoá nhà" (L-001: giấu sâu, chỉ mở từ Không gian >
/// Gia đình).
Future<void> openFamilyLeavePage(
  BuildContext context,
  CloudServices cloud,
  FamilyHubState state,
) {
  final rawName = state.spaceSettings(AppSpace.family).name.trim();
  return Navigator.of(context).push<void>(
    HubPageRoute<void>(
      builder: (_) => SpaceLeavePage(
        space: AppSpace.family,
        spaceName: rawName.isNotEmpty ? rawName : context.l10n.spaceYourFamily,
        members: cloud.sync.membersListenable,
        myUid: state.authAccount.cloudUid,
        runFlow: (ctx, track) => runLeaveSpaceFlow(
          context: ctx,
          space: AppSpace.family,
          state: state,
          fetchServerMembers: () => track(cloud.family.fetchServerMembers),
          fetchServerSpaceName: ({bool requireOnline = false}) => track(
            () =>
                cloud.family.fetchServerSpaceName(requireOnline: requireOnline),
          ),
          onLeave: ({String? successorUid}) => track(
            () => cloud.family.leaveFamily(successorUid: successorUid),
          ),
          onDelete: ({required String confirmName}) => track(
            () => cloud.family.deleteFamily(confirmName: confirmName),
          ),
        ),
      ),
    ),
  );
}

/// Chữ cho trạng thái đồng bộ.
String syncStatusText(SyncStatus status, DateTime? lastSyncedAt,
    [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  switch (status) {
    case SyncStatus.synced:
      final at = lastSyncedAt?.toLocal();
      return at == null
          ? t.syncUpdated
          : t.syncUpdatedAt(formatHhMm(at.hour, at.minute));
    case SyncStatus.offline:
      return t.syncOffline;
    case SyncStatus.syncing:
      return t.syncSyncing;
    case SyncStatus.error:
      return t.syncError;
    case SyncStatus.off:
      return t.syncOff;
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
  final outcome = await pushSignInScreen(context, cloud.auth);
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
        context.l10n.accountWrongAccount,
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
    title: context.l10n.accountExitTrialTitle,
    message: context.l10n.accountExitTrialMessage,
    confirmLabel: context.l10n.accountExitTrial,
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

  /// Đang dọn máy để đăng xuất: nút quay vòng, không bấm lại được.
  bool _signingOut = false;
  Stream<AuthUser?>? _userChanges;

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
          title: context.l10n.accountReplaceLocalTitle,
          message: context.l10n.accountReplaceLocalData,
          confirmLabel: context.l10n.accountEnterFamily,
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
        _snackL((l) => l.accountBackInFamily);
      } catch (e) {
        _snack(cloudErrorMessage(e));
      }
      return;
    }
    final choice = await showHubSheet<_Connect>(
      context: context,
      title: context.l10n.accountShareWithFamily,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HubButton(
            label: ctx.l10n.accountUploadBook,
            icon: Icons.cloud_upload_rounded,
            expand: true,
            size: HubButtonSize.lg,
            onPressed: () => Navigator.of(ctx).pop(_Connect.create),
          ),
          const SizedBox(height: HubSpacing.xs),
          HubButton(
            label: ctx.l10n.accountJoinWithCode,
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
        if (await stopIfOverLimit(
            context, (l) => l.checkCreateSpace(LimitSpace.family))) {
          return;
        }
        try {
          await cloud.family.createFamily(user);
          if (!mounted) return;
          unawaited(requestNotificationPermissionAfterCloudJoin(cloud, state));
          _snackL((l) => l.accountBookUploaded);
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
            _snackL((l) => l.accountJoinedFamily);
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
      _snackL((l) => l.accountGoogleLinked);
    } on AuthCancelled {
      return;
    } catch (e) {
      _snack(cloudErrorMessage(e));
    }
    if (mounted) setState(() {});
  }

  /// Thêm mật khẩu cho tài khoản Google: vào được bằng email + mật khẩu,
  /// vẫn là cùng tài khoản, cùng nhà, cùng họ.
  Future<void> _setPassword(CloudServices cloud, AuthUser user) async {
    final pass = TextEditingController();
    final again = TextEditingController();
    String? error;
    var done = false;
    await openFullScreenForm(
      context: context,
      title: context.l10n.accountSetPassword,
      saveLabel: context.l10n.accountSetPassword,
      onSave: (pageCtx, setFormState) async {
        if (pass.text.length < 6) {
          setFormState(() => error = pageCtx.l10n.accountPasswordTooShort);
          return false;
        }
        if (pass.text != again.text) {
          setFormState(() => error = pageCtx.l10n.accountPasswordMismatch);
          return false;
        }
        try {
          await cloud.auth.setPassword(pass.text);
          done = true;
          return true;
        } on AuthCancelled {
          return false;
        } catch (e) {
          setFormState(() => error = cloudErrorMessage(e));
          return false;
        }
      },
      builder: (pageCtx, setFormState) => [
        HubContentFrame(
          maxWidth: HubBreakpoints.maxFormWidth,
          child: HubFormSection(
            title: pageCtx.l10n.accountNewPassword,
            children: [
              Text(
                pageCtx.l10n.accountSetPasswordNote('${user.email}'),
                style: TextStyle(
                  fontSize: HubFontSize.small,
                  color: AppTheme.muted(pageCtx),
                  height: 1.4,
                ),
              ),
              const SizedBox(height: HubSpacing.sm),
              TextField(
                controller: pass,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: pageCtx.l10n.accountPassword,
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                ),
                onChanged: (_) {
                  if (error != null) setFormState(() => error = null);
                },
              ),
              const SizedBox(height: HubSpacing.sm),
              TextField(
                controller: again,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: pageCtx.l10n.accountPasswordAgain,
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                ),
                onChanged: (_) {
                  if (error != null) setFormState(() => error = null);
                },
              ),
              if (error != null) ...[
                const SizedBox(height: HubSpacing.xs),
                Text(
                  error!,
                  style: TextStyle(
                    color: Theme.of(pageCtx).colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
    if (done) {
      _snackL((l) => l.accountPasswordSet);
      if (mounted) setState(() {});
    }
  }

  Future<void> _signOut(CloudServices cloud, FamilyHubState state) async {
    final ok = await showHubDialog(
      context: context,
      title: context.l10n.accountSignOutTitle,
      message: context.l10n.accountSignOutWarning,
      confirmLabel: context.l10n.accountSignOut,
    );
    if (!ok || !mounted || _signingOut) return;
    await _signOutNow(cloud);
  }

  /// Đăng xuất không hỏi lại (đã hỏi ở nơi gọi).
  Future<void> _signOutNow(CloudServices cloud) async {
    if (!mounted || _signingOut) return;
    final navigator = Navigator.of(context);
    setState(() => _signingOut = true);
    try {
      await cloud.signOutAndClear();
    } catch (e) {
      if (mounted) setState(() => _signingOut = false);
      _snack(cloudErrorMessage(e));
      return;
    }
    // Máy đã dọn xong: về màn chào ngay, không chờ đăng xuất Firebase
    // (có máy đăng xuất Google bị treo, người dùng sẽ kẹt ở Cài đặt).
    navigator.popUntil((r) => r.isFirst);
    try {
      await cloud.auth.signOut();
    } catch (e) {
      if (navigator.mounted) {
        showHubSnackBar(navigator.context, cloudErrorMessage(e));
      }
    }
  }

  Future<void> _deleteAccount(CloudServices cloud, FamilyHubState state) async {
    final user = cloud.auth.currentUser;
    final client = cloud.membershipClient;
    if (user == null || client == null) {
      _snack(context.l10n.accountNeedSignInToDelete);
      return;
    }
    final ok = await showHubDialog(
      context: context,
      title: context.l10n.accountDeleteTitle,
      message: context.l10n.accountDeleteMessage,
      confirmLabel: context.l10n.accountDelete,
      danger: true,
    );
    if (!ok || !mounted) return;
    final navigator = Navigator.of(context);
    final deletedText = context.l10n.accountDeleted;
    try {
      await client.deleteMyAccount(user: user);
    } catch (e) {
      _snack(cloudErrorMessage(e));
      return;
    }
    // Tài khoản đã xoá trên máy chủ: dọn máy rồi về màn chào.
    try {
      await cloud.signOutAndClear();
    } catch (_) {}
    navigator.popUntil((r) => r.isFirst);
    if (navigator.mounted) {
      showHubSnackBar(navigator.context, deletedText);
    }
    try {
      await cloud.auth.signOut();
    } catch (_) {}
  }

  /// Hàng cuối khối tài khoản: nút Đăng xuất, và "⋮" mở bảng có chính
  /// sách riêng tư và Xoá tài khoản (ít dùng, nên không để nút riêng).
  Widget _accountActions(CloudServices cloud, FamilyHubState state) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 44),
            ),
            icon: _signingOut
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.logout_rounded, size: 18),
            label: hubButtonLabel(context.l10n.accountSignOut),
            onPressed: _signingOut ? null : () => _signOut(cloud, state),
          ),
        ),
        const SizedBox(width: HubSpacing.xs),
        IconButton.outlined(
          tooltip: context.l10n.commonMore,
          constraints: const BoxConstraints.tightFor(width: 44, height: 44),
          icon: const Icon(Icons.more_vert_rounded, size: 20),
          onPressed: () => _openAccountMenu(cloud, state),
        ),
      ],
    );
  }

  Future<void> _openAccountMenu(
      CloudServices cloud, FamilyHubState state) async {
    final user = cloud.auth.currentUser;
    final canSetPassword = user != null &&
        (user.email ?? '').isNotEmpty &&
        !user.providers.contains('password') &&
        state.authAccount.cloudLevel != 'senior';
    final choice = await showHubActionSheet<String>(
      context: context,
      title: context.l10n.accountTitle,
      actions: [
        if (canSetPassword)
          HubSheetAction('setPassword', context.l10n.accountSetPassword,
              Icons.password_rounded),
        if (!isWebBuild && cloud.webLogin != null)
          HubSheetAction('webLogin', context.l10n.accountWebLogin,
              Icons.qr_code_scanner_rounded),
        if (user != null && cloud.webSessions != null)
          HubSheetAction('webDevices', context.l10n.webSessionsTitle,
              Icons.computer_rounded),
        HubSheetAction(
            'privacy', context.l10n.accountPrivacy, Icons.privacy_tip_outlined),
        HubSheetAction(
            'delete', context.l10n.accountDelete, Icons.person_remove_outlined,
            danger: true),
      ],
    );
    if (!mounted) return;
    switch (choice) {
      case 'setPassword':
        await _setPassword(cloud, user!);
      case 'webLogin':
        await approveWebLoginFromPhone(context, cloud.webLogin!);
      case 'webDevices':
        await Navigator.of(context).push<void>(
          HubPageRoute<void>(
            builder: (_) => WebDevicesScreen(
              cloud: cloud,
              uid: user!.uid,
              isWeb: isWebBuild,
              onSignedOutHere: () => _signOutNow(cloud),
            ),
          ),
        );
      case 'privacy':
        await launchUrl(
          Uri.parse('https://gia-ky.web.app/chinh-sach'),
          mode: LaunchMode.externalApplication,
        );
      case 'delete':
        await _deleteAccount(cloud, state);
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
        SectionHeader(title: context.l10n.accountTitle),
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
        title: user == null ? context.l10n.accountSignIn : context.l10n.accountNoFamily,
        subtitle: user == null
            ? context.l10n.accountSignInHint
            : (user.email ?? context.l10n.accountNoFamilyHint),
        trailing:
            Icon(Icons.chevron_right_rounded, color: AppTheme.muted(context)),
      ),
    );
    if (user == null) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row,
        const SizedBox(height: HubSpacing.md),
        _accountActions(cloud, state),
      ],
    );
  }

  ({String title, String subtitle}) _accountIdentity(
    BuildContext context,
    FamilyHubState state,
    AuthUser? user,
  ) {
    final fbName = user?.displayName?.trim() ?? '';
    final profileName = state.userProfile.fullName.trim();
    final name = profileName.isNotEmpty
        ? profileName
        : (fbName.isNotEmpty ? fbName : state.authAccount.displayName.trim());
    final fbEmail = user?.email?.trim() ?? '';
    final email = fbEmail.isNotEmpty ? fbEmail : state.authAccount.email.trim();
    return (
      title: name.isNotEmpty ? name : (email.isNotEmpty ? email : context.l10n.accountTitle),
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

  Widget _clanOnly(
    BuildContext context,
    CloudServices cloud,
    FamilyHubState state,
    AuthUser? user,
  ) {
    final expired = state.cloudSessionExpired || user == null;
    final id = _accountIdentity(context, state, user);
    final rawClanName = state.spaceSettings(AppSpace.clan).name.trim();
    final clanName = rawClanName.isNotEmpty ? rawClanName : context.l10n.commonClan;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _accountRow(
          context,
          icon:
              expired ? Icons.lock_clock_rounded : Icons.verified_user_rounded,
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
                  context.l10n.accountLinkedClan(clanName),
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
            label: hubButtonLabel(context.l10n.accountEnterHomeFamily),
            onPressed: () => _connect(cloud, state),
          ),
        ],
        const SizedBox(height: HubSpacing.md),
        _accountActions(cloud, state),
      ],
    );
  }

  Widget _connected(BuildContext context, CloudServices cloud,
      FamilyHubState state, AuthUser? user) {
    final expired = state.cloudSessionExpired || user == null;
    final id = _accountIdentity(context, state, user);
    final usesGoogle = user?.providers.contains('google.com') ?? false;
    final isSenior = state.authAccount.cloudLevel == 'senior';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _accountRow(
          context,
          icon:
              expired ? Icons.lock_clock_rounded : Icons.verified_user_rounded,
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
                    syncStatusText(status, cloud.sync.lastSyncedAt, context.l10n),
                    TextStyle(
                      fontSize: HubFontSize.small,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.ink(context),
                    ),
                  ),
                ),
                if (problem && !expired)
                  HubButton(
                    label: context.l10n.commonRetry,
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
            label: context.l10n.accountLinkGoogle,
            icon: Icons.link_rounded,
            kind: HubButtonKind.secondary,
            expand: true,
            onPressed: () => _linkGoogle(cloud),
          ),
        ],
        const SizedBox(height: HubSpacing.md),
        _accountActions(cloud, state),
      ],
    );
  }
}
