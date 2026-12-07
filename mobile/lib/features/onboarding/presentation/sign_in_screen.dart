import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/cloud/cloud_family_service.dart';
import '../../../core/cloud/cloud_scope.dart';
import '../../../core/cloud/invite_redeem_client.dart';
import '../../../core/cloud/space_membership_client.dart';
import '../../../core/sync/remote_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';

/// Câu báo cho từng kết quả vào nhà bằng mã.
String joinResultMessage(JoinResult result) => switch (result) {
      JoinResult.joined => 'Đã vào nhà.',
      JoinResult.notFound => 'Không có mã này. Kiểm tra lại.',
      JoinResult.expired => 'Mã đã hết hạn. Xin người mời mã mới.',
      JoinResult.used => 'Mã đã dùng hết lượt.',
      JoinResult.alreadyMember => 'Bạn đã ở trong nhà này.',
    };

/// Nói trước rằng vào nhà trên server sẽ thay dữ liệu gia đình trên máy.
const replaceLocalDataMessage =
    'Dữ liệu gia đình đang có trên máy này sẽ được thay bằng dữ liệu của nhà bạn vào.';

/// Câu báo khi làm việc với máy chủ bị lỗi.
String cloudErrorMessage(Object error) {
  if (error is InviteCallFailureException) return error.messageVi;
  if (error is MembershipCallFailureException) return error.messageVi;
  if (error is RemoteOfflineException) return authNetworkMessage;
  if (error is RemotePermissionException) {
    return 'Bạn chưa có quyền thực hiện thao tác này.';
  }
  if (error is AuthFailure) return error.messageVi;
  return 'Chưa làm được. Thử lại sau.';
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
  return Navigator.of(context).push<SignInOutcome>(
    HubPageRoute<SignInOutcome>(
      builder: (_) =>
          SignInScreen(auth: auth, initialRegister: initialRegister),
    ),
  );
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
    title: 'Vào nhà bằng mã mời',
    saveLabel: 'Vào nhà',
    onSave: (pageCtx, setFormState) async {
      final code = codeCtrl.text.trim();
      if (code.isEmpty) {
        setFormState(() => error = 'Nhập mã mời.');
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
        setFormState(() => error = joinResultMessage(outcome.result));
      } catch (e) {
        if (pageCtx.mounted) {
          setFormState(() => error = cloudErrorMessage(e));
        }
      }
      return false;
    },
    builder: (pageCtx, setFormState) => [
      HubContentFrame(
        maxWidth: HubBreakpoints.maxFormWidth,
        child: HubFormSection(
          title: 'Mã mời',
          children: [
            Text(
              'Nhập mã 6 ký tự người nhà gửi cho bạn.',
              style: TextStyle(
                fontSize: HubFontSize.small,
                color: AppTheme.muted(pageCtx),
              ),
            ),
            if (replacesLocalData) ...[
              const SizedBox(height: HubSpacing.xs),
              Text(
                replaceLocalDataMessage,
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
        setState(() => _error = 'Có lỗi khi đăng nhập. Thử lại sau.');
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

  Future<void> _google() =>
      _run(() async => _done(await widget.auth.signInWithGoogle()));

  Future<void> _email() => _run(() async {
        final email = _emailCtrl.text.trim();
        final password = _passwordCtrl.text;
        if (_register) {
          final name = _nameCtrl.text.trim();
          if (name.isEmpty) throw const AuthFailure('Nhập tên của bạn.');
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
          throw const AuthFailure('Nhập email rồi bấm lại.');
        }
        await widget.auth.sendPasswordReset(email);
        if (mounted) showHubSnackBar(context, 'Đã gửi thư đặt lại mật khẩu.');
      });

  @override
  Widget build(BuildContext context) {
    final formChildren = <Widget>[
      Text(
        'Đăng nhập để cả nhà dùng chung một sổ, đổi máy không mất dữ liệu.',
        style: TextStyle(
          fontSize: HubFontSize.small,
          height: 1.4,
          color: AppTheme.muted(context),
        ),
      ),
      const SizedBox(height: HubSpacing.md),
      HubButton(
        label: 'Tiếp tục với Google',
        icon: Icons.account_circle_rounded,
        size: HubButtonSize.lg,
        expand: true,
        onPressed: _busy ? null : _google,
      ),
      const SizedBox(height: HubSpacing.lg),
      const SectionHeader(title: 'Dùng email'),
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
                decoration: const InputDecoration(
                  labelText: 'Tên của bạn',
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
              decoration: const InputDecoration(
                labelText: 'Mật khẩu',
                prefixIcon: Icon(Icons.lock_outline_rounded),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: HubSpacing.sm),
              _ErrorText(_error!),
            ],
            const SizedBox(height: HubSpacing.md),
            HubButton(
              label: _register ? 'Tạo tài khoản' : 'Đăng nhập',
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
                        _register ? 'Đã có tài khoản' : 'Tạo tài khoản'),
                  ),
                ),
                if (!_register)
                  Expanded(
                    child: TextButton(
                      onPressed: _busy ? null : _resetPassword,
                      child: hubButtonLabel('Quên mật khẩu'),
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
      appBar: AppBar(title: const Text('Tài khoản')),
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
