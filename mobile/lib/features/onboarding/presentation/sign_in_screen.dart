import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/cloud/cloud_family_service.dart';
import '../../../core/cloud/cloud_scope.dart';
import '../../../core/cloud/invite_redeem_client.dart';
import '../../../core/cloud/space_membership_client.dart';
import '../../../core/cloud/web_session_service.dart';
import '../../../core/sync/remote_store.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import 'web_qr_login.dart' show pushSignInScreen;

/// Câu báo cho từng kết quả vào nhà bằng mã.
String joinResultMessage(JoinResult result, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (result) {
    JoinResult.joined => t.joinResultJoined,
    JoinResult.notFound => t.joinResultNotFound,
    JoinResult.expired => t.joinResultExpired,
    JoinResult.used => t.joinResultUsed,
    JoinResult.alreadyMember => t.joinResultAlreadyMember,
  };
}

/// Câu báo khi làm việc với máy chủ bị lỗi.
String cloudErrorMessage(Object error, [AppLocalizations? l10n]) {
  if (error is InviteCallFailureException) return error.messageVi;
  if (error is MembershipCallFailureException) return error.messageVi;
  if (error is RemoteOfflineException) return authNetworkMessage;
  if (error is RemotePermissionException) {
    return (l10n ?? appL10n).commonNoPermission;
  }
  if (error is AuthFailure) return error.messageVi;
  return (l10n ?? appL10n).commonNotDoneTryLater;
}

/// Tên để ghi vào sổ: tên tài khoản, không có thì phần đầu của email.
String displayNameOf(AuthUser user) {
  final name = user.displayName?.trim() ?? '';
  if (name.isNotEmpty) return name;
  final email = user.email ?? '';
  final at = email.indexOf('@');
  return at > 0 ? email.substring(0, at) : email;
}

/// Kết quả đăng nhập: tài khoản và việc vừa đăng ký email đã nhập tên.
class SignInOutcome {
  const SignInOutcome(this.user, {this.registeredWithName = false});
  final AuthUser user;
  final bool registeredWithName;
}

/// Mở màn đăng nhập. Đã đăng nhập sẵn thì dùng luôn tài khoản đó.
/// Trả null khi người dùng quay lại mà chưa đăng nhập.
Future<SignInOutcome?> signInForCloudOutcome(
  BuildContext context,
  AuthService auth, {
  bool initialRegister = false,
}) {
  final current = auth.currentUser;
  if (current != null) return Future.value(SignInOutcome(current));
  return pushSignInScreen(context, auth, initialRegister: initialRegister);
}

/// Mở màn đăng nhập và trả tài khoản khi thành công.
Future<AuthUser?> signInForCloud(
  BuildContext context,
  AuthService auth,
) async =>
    (await signInForCloudOutcome(context, auth))?.user;

/// Màn "Vào nhà bằng mã mời". [onJoined] / [onJoinedDetails] chạy khi đã
/// vào được nhà (vào mới hoặc đã là thành viên). [replacesLocalData]: nói
/// trước rằng dữ liệu gia đình đang có trên máy sẽ được thay.
Future<void> openJoinWithCode(
  BuildContext context, {
  required CloudServices cloud,
  required AuthUser user,
  String? displayName,
  VoidCallback? onJoined,
  void Function(JoinOutcome outcome)? onJoinedDetails,
  bool replacesLocalData = false,
}) {
  final codeCtrl = TextEditingController();
  String? error;
  return openFullScreenForm(
    context: context,
    title: context.l10n.signInJoinTitle,
    saveLabel: context.l10n.accountEnterFamily,
    onSave: (pageCtx, setFormState) async {
      final code = codeCtrl.text.trim();
      if (code.isEmpty) {
        setFormState(() => error = pageCtx.l10n.clanEnterCode);
        return false;
      }
      try {
        final outcome = await cloud.family.joinWithCodeDetails(
          user,
          code,
          displayName: displayName,
        );
        if (!pageCtx.mounted) return false;
        if (outcome.result == JoinResult.joined ||
            outcome.result == JoinResult.alreadyMember) {
          onJoinedDetails?.call(outcome);
          onJoined?.call();
          return true;
        }
        setFormState(() => error = joinResultMessage(outcome.result, pageCtx.l10n));
      } catch (e) {
        if (pageCtx.mounted) {
          setFormState(() => error = cloudErrorMessage(e, pageCtx.l10n));
        }
      }
      return false;
    },
    builder: (pageCtx, setFormState) => [
      HubContentFrame(
        maxWidth: HubBreakpoints.maxFormWidth,
        child: HubFormSection(
          title: pageCtx.l10n.commonInviteCode,
          children: [
            Text(
              pageCtx.l10n.signInJoinHint,
              style: TextStyle(
                fontSize: HubFontSize.small,
                color: AppTheme.muted(pageCtx),
              ),
            ),
            if (replacesLocalData) ...[
              const SizedBox(height: HubSpacing.xs),
              Text(
                pageCtx.l10n.accountReplaceLocalData,
                style: TextStyle(
                  fontSize: HubFontSize.small,
                  color: AppTheme.muted(pageCtx),
                ),
              ),
            ],
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: codeCtrl,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              maxLength: inviteCodeLength,
              decoration: InputDecoration(
                labelText: pageCtx.l10n.commonInviteCode,
                prefixIcon: Icon(Icons.vpn_key_outlined),
                counterText: '',
              ),
              onChanged: (_) {
                if (error != null) setFormState(() => error = null);
              },
            ),
            if (error != null) ...[
              const SizedBox(height: HubSpacing.xs),
              _ErrorText(error!),
            ],
          ],
        ),
      ),
    ],
  );
}

/// Đăng nhập: Google là cách chính, email là cách phụ.
/// Đóng lại và trả [SignInOutcome] khi đăng nhập được.
class SignInScreen extends StatefulWidget {
  const SignInScreen({
    super.key,
    required this.auth,
    this.initialRegister = false,
  });

  final AuthService auth;
  final bool initialRegister;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  /// Đang tạo tài khoản mới (cần thêm ô tên).
  late bool _register = widget.initialRegister;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on AuthCancelled {
      // Người dùng tự đóng hộp chọn tài khoản: không báo gì.
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.messageVi);
    } catch (_) {
      if (mounted) {
        setState(() => _error = context.l10n.signInError);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _done(AuthUser user, {bool registeredWithName = false}) {
    if (mounted) {
      Navigator.of(context)
          .pop(SignInOutcome(user, registeredWithName: registeredWithName));
    }
  }

  /// Bản web: ghi đúng cách đăng nhập vào dòng "máy đăng nhập web".
  void _markWebSignIn(WebSessionMethod method) =>
      CloudScope.maybeOf(context)?.webSessions?.markNextSignInMethod(method);

  Future<void> _google() => _run(() async {
        _markWebSignIn(WebSessionMethod.google);
        _done(await widget.auth.signInWithGoogle());
      });

  Future<void> _email() => _run(() async {
        _markWebSignIn(WebSessionMethod.email);
        final email = _emailCtrl.text.trim();
        final password = _passwordCtrl.text;
        if (_register) {
          final name = _nameCtrl.text.trim();
          if (name.isEmpty) throw AuthFailure(context.l10n.signInNeedName);
          _done(
            await widget.auth
                .registerWithEmail(email, password, displayName: name),
            registeredWithName: true,
          );
        } else {
          _done(await widget.auth.signInWithEmail(email, password));
        }
      });

  Future<void> _resetPassword() => _run(() async {
        final email = _emailCtrl.text.trim();
        if (email.isEmpty) {
          throw AuthFailure(context.l10n.signInNeedEmail);
        }
        await widget.auth.sendPasswordReset(email);
        if (mounted) showHubSnackBar(context, context.l10n.signInResetSent);
      });

  @override
  Widget build(BuildContext context) {
    final formChildren = <Widget>[
      Text(
        context.l10n.signInIntro,
        style: TextStyle(
          fontSize: HubFontSize.small,
          height: 1.4,
          color: AppTheme.muted(context),
        ),
      ),
      const SizedBox(height: HubSpacing.md),
      HubButton(
        label: context.l10n.signInGoogle,
        icon: Icons.account_circle_rounded,
        size: HubButtonSize.lg,
        expand: true,
        onPressed: _busy ? null : _google,
      ),
      const SizedBox(height: HubSpacing.lg),
      SectionHeader(title: context.l10n.signInUseEmail),
      const SizedBox(height: HubSpacing.xs),
      SoftSurfaceCard(
        padding: const EdgeInsets.all(HubSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_register) ...[
              TextField(
                controller: _nameCtrl,
                enabled: !_busy,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: context.l10n.signInYourName,
                  prefixIcon: Icon(Icons.person_rounded),
                ),
              ),
              const SizedBox(height: HubSpacing.sm),
            ],
            TextField(
              controller: _emailCtrl,
              enabled: !_busy,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Email',
                prefixIcon: Icon(Icons.mail_outline_rounded),
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: _passwordCtrl,
              enabled: !_busy,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _email(),
              decoration: InputDecoration(
                labelText: context.l10n.accountPassword,
                prefixIcon: Icon(Icons.lock_outline_rounded),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: HubSpacing.sm),
              _ErrorText(_error!),
            ],
            const SizedBox(height: HubSpacing.md),
            HubButton(
              label: _register ? context.l10n.signInCreateAccount : context.l10n.accountSignIn,
              kind: HubButtonKind.secondary,
              expand: true,
              onPressed: _busy ? null : _email,
            ),
            const SizedBox(height: HubSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                              _register = !_register;
                              _error = null;
                            }),
                    child: hubButtonLabel(
                        _register ? context.l10n.signInHaveAccount : context.l10n.signInCreateAccount),
                  ),
                ),
                if (!_register)
                  Expanded(
                    child: TextButton(
                      onPressed: _busy ? null : _resetPassword,
                      child: hubButtonLabel(context.l10n.signInForgotPassword),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    ];

    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(title: Text(context.l10n.accountTitle)),
      body: context.hubUsesSplitView
          ? SafeArea(
              top: false,
              child: LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  physics: AppTheme.scrollPhysics,
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: math.max(0.0, box.maxHeight - 48),
                    ),
                    child: Center(
                      child: HubContentFrame(
                        maxWidth: HubBreakpoints.maxFormWidth,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: formChildren,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            )
          : ListView(
              physics: AppTheme.scrollPhysics,
              padding: hubPagePadding(
                context,
                top: HubSpacing.sm,
                bottom: 32,
                maxWidth: HubBreakpoints.maxFormWidth,
              ),
              children: formChildren,
            ),
    );
  }
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.message);
  final String message;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.error_outline_rounded,
            size: 18, color: AppTheme.accentText(context, AppTheme.loveRose)),
        const SizedBox(width: HubSpacing.xs),
        Expanded(
          child: Text(
            message,
            style: TextStyle(
              fontSize: HubFontSize.small,
              fontWeight: FontWeight.w600,
              color: AppTheme.accentText(context, AppTheme.loveRose),
            ),
          ),
        ),
      ],
    );
  }
}
