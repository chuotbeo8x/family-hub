/// Đăng nhập bản web bằng cách quét QR từ app trên điện thoại.
///
/// - Web: [WebQrLoginPanel] hiện QR, tự hỏi máy chủ vài giây một lần, được
///   đồng ý thì đăng nhập bằng vé máy chủ trả về.
/// - App: [approveWebLoginFromPhone] mở máy ảnh quét QR rồi hỏi lại trước
///   khi cho máy tính vào.
///
/// Công tắc `appConfig/web.qrLoginOnly` quyết định web có còn cách đăng
/// nhập khác hay không (xem [WebLoginClient.qrLoginOnly]).
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/cloud/cloud_scope.dart';
import '../../../core/cloud/web_login_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/qr_scan_screen.dart';
import 'sign_in_screen.dart' show SignInOutcome, SignInScreen;

/// Test đặt để giả làm bản web (null: theo nền tảng thật).
@visibleForTesting
bool? debugIsWebBuild;

bool get isWebBuild => debugIsWebBuild ?? kIsWeb;

/// Bản web đang bật "chỉ đăng nhập bằng QR" không. App điện thoại luôn false.
Future<bool> webQrLoginOnly(CloudServices? cloud) async {
  if (!isWebBuild) return false;
  final client = cloud?.webLogin;
  if (client == null) return false;
  return client.qrLoginOnly();
}

/// Mở màn đăng nhập đúng kiểu: web bật QR thì màn QR, còn lại màn thường.
Future<SignInOutcome?> pushSignInScreen(
  BuildContext context,
  AuthService auth, {
  bool initialRegister = false,
}) async {
  final cloud = CloudScope.maybeOf(context);
  final qrOnly = await webQrLoginOnly(cloud);
  if (!context.mounted) return null;
  final client = cloud?.webLogin;
  return Navigator.of(context).push<SignInOutcome>(
    HubPageRoute<SignInOutcome>(
      builder: (_) => qrOnly && client != null
          ? WebQrLoginScreen(client: client, auth: auth)
          : SignInScreen(auth: auth, initialRegister: initialRegister),
    ),
  );
}

/// Màn riêng chỉ có QR (dùng khi đăng nhập lại từ Cài đặt trên web).
class WebQrLoginScreen extends StatelessWidget {
  const WebQrLoginScreen({super.key, required this.client, required this.auth});

  final WebLoginClient client;
  final AuthService auth;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Đăng nhập')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: HubContentFrame(
            maxWidth: HubBreakpoints.maxFormWidth,
            child: WebQrLoginPanel(
              client: client,
              auth: auth,
              onSignedIn: (user) =>
                  Navigator.of(context).pop(SignInOutcome(user)),
            ),
          ),
        ),
      ),
    );
  }
}

/// Khung QR: tự tạo mã, tự đổi mã khi hết hạn, đăng nhập khi app đồng ý.
class WebQrLoginPanel extends StatefulWidget {
  const WebQrLoginPanel({
    super.key,
    required this.client,
    required this.auth,
    required this.onSignedIn,
    this.pollEvery = const Duration(seconds: 2),
    this.maxAutoRenew = 5,
  });

  final WebLoginClient client;
  final AuthService auth;
  final void Function(AuthUser user) onSignedIn;
  final Duration pollEvery;

  /// Tự đổi mã tối đa bấy nhiêu lần, sau đó chờ người bấm "Tạo mã mới"
  /// (tab bỏ quên không gọi máy chủ mãi).
  final int maxAutoRenew;

  @override
  State<WebQrLoginPanel> createState() => _WebQrLoginPanelState();
}

class _WebQrLoginPanelState extends State<WebQrLoginPanel> {
  WebLoginSession? _session;
  Timer? _timer;
  bool _busy = false;
  bool _signingIn = false;
  bool _stopped = false;
  int _renewed = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_newSession());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _newSession({bool byUser = false}) async {
    _timer?.cancel();
    if (byUser) _renewed = 0;
    setState(() {
      _error = null;
      _stopped = false;
      _session = null;
    });
    try {
      final s = await widget.client.start();
      if (!mounted) return;
      setState(() => _session = s);
      _timer = Timer.periodic(widget.pollEvery, (_) => _poll());
    } on WebLoginFailure catch (e) {
      if (mounted) setState(() => _error = e.messageVi);
    } catch (_) {
      if (mounted) setState(() => _error = 'Chưa tạo được mã. Thử lại.');
    }
  }

  Future<void> _poll() async {
    final s = _session;
    if (s == null || _busy || _signingIn) return;
    _busy = true;
    try {
      final claim = await widget.client.claim(s);
      if (!mounted) return;
      switch (claim.status) {
        case WebLoginStatus.pending:
          if (DateTime.now().isAfter(s.expiresAt)) await _expired();
        case WebLoginStatus.approved:
          final token = claim.token;
          if (token == null) {
            await _expired();
            return;
          }
          _timer?.cancel();
          setState(() => _signingIn = true);
          try {
            final user = await widget.auth.signInWithCustomToken(token);
            if (mounted) widget.onSignedIn(user);
          } on AuthFailure catch (e) {
            if (mounted) {
              setState(() {
                _signingIn = false;
                _error = e.messageVi;
                _stopped = true;
              });
            }
          }
        case WebLoginStatus.expired:
        case WebLoginStatus.notFound:
          await _expired();
      }
    } catch (_) {
      // Mất mạng một nhịp: lần hỏi sau thử lại.
    } finally {
      _busy = false;
    }
  }

  Future<void> _expired() async {
    _timer?.cancel();
    if (_renewed < widget.maxAutoRenew) {
      _renewed++;
      await _newSession();
    } else if (mounted) {
      setState(() => _stopped = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = AppTheme.muted(context);
    final s = _session;
    Widget qrArea;
    if (_signingIn) {
      qrArea = const _QrBox(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          CircularProgressIndicator(),
          SizedBox(height: HubSpacing.sm),
          Text('Đang đăng nhập...'),
        ]),
      );
    } else if (_error != null || _stopped) {
      qrArea = _QrBox(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.qr_code_2_rounded, size: 56, color: muted),
          const SizedBox(height: HubSpacing.xs),
          Text(
            _error ?? 'Mã đã hết hạn.',
            textAlign: TextAlign.center,
            style: TextStyle(color: muted),
          ),
          const SizedBox(height: HubSpacing.sm),
          FilledButton.icon(
            icon: const Icon(Icons.refresh_rounded),
            label: hubButtonLabel('Tạo mã mới'),
            onPressed: () => _newSession(byUser: true),
          ),
        ]),
      );
    } else if (s == null) {
      qrArea = const _QrBox(child: CircularProgressIndicator());
    } else {
      qrArea = _QrBox(
        child: Semantics(
          label: 'Mã QR đăng nhập',
          child: QrImageView(
            key: const ValueKey('web_login_qr'),
            data: webLoginQrPayload(s.id),
            size: 216,
            backgroundColor: Colors.white,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Đăng nhập bằng điện thoại',
          style: Theme.of(context)
              .textTheme
              .titleLarge
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: HubSpacing.md),
        Center(child: qrArea),
        const SizedBox(height: HubSpacing.md),
        const _Step(n: 1, text: 'Mở app Gia Ký trên điện thoại.'),
        const _Step(n: 2, text: 'Vào Cài đặt, bấm nút ⋮ ở mục Tài khoản.'),
        const _Step(n: 3, text: 'Chọn Đăng nhập máy tính, rồi quét mã này.'),
        const SizedBox(height: HubSpacing.xs),
        Text(
          'Mã tự đổi sau 2 phút. Chưa có tài khoản thì cài app trên điện thoại trước.',
          style: TextStyle(fontSize: HubFontSize.small, color: muted),
        ),
      ],
    );
  }
}

class _QrBox extends StatelessWidget {
  const _QrBox({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        width: 248,
        height: 248,
        padding: const EdgeInsets.all(HubSpacing.sm),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: HubRadius.lgAll,
          border: Border.all(color: AppTheme.border(context)),
        ),
        child: child,
      );
}

class _Step extends StatelessWidget {
  const _Step({required this.n, required this.text});
  final int n;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: HubSpacing.xs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 12,
              backgroundColor: AppTheme.primaryEmerald,
              child: Text(
                '$n',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: HubSpacing.sm),
            Expanded(child: Text(text)),
          ],
        ),
      );
}

/// Trên điện thoại: quét QR trên máy tính, hỏi lại, rồi cho máy tính vào.
Future<void> approveWebLoginFromPhone(
  BuildContext context,
  WebLoginClient client,
) async {
  final id = await Navigator.of(context).push<String>(
    HubPageRoute<String>(
      builder: (_) => const QrScanScreen(
        title: 'Đăng nhập máy tính',
        promptText: 'Đưa mã QR trên màn hình máy tính vào khung.',
        invalidMessage: 'Mã này không phải mã đăng nhập Gia Ký trên máy tính.',
        parser: webLoginIdFromQr,
      ),
    ),
  );
  if (id == null || !context.mounted) return;
  await approveWebLoginId(context, client, id);
}

/// Phần sau khi đã có số hiệu phiên (tách riêng để test không cần máy ảnh).
Future<void> approveWebLoginId(
  BuildContext context,
  WebLoginClient client,
  String id,
) async {
  try {
    final peek = await client.peek(id);
    if (!context.mounted) return;
    if (peek.status != WebLoginStatus.pending) {
      showHubSnackBar(
        context,
        peek.status == WebLoginStatus.expired
            ? 'Mã đã hết hạn. Tải lại trang trên máy tính rồi quét lại.'
            : 'Mã không còn dùng được. Tải lại trang trên máy tính rồi quét lại.',
      );
      return;
    }
    final device = peek.device.isEmpty ? 'máy tính' : peek.device;
    final ok = await showHubDialog(
      context: context,
      title: 'Đăng nhập trên $device?',
      message:
          'Máy đó sẽ vào được tài khoản của bạn. Chỉ đồng ý khi bạn đang ngồi trước máy đó.',
      confirmLabel: 'Đồng ý',
    );
    if (!ok || !context.mounted) return;
    final status = await client.approve(id);
    if (!context.mounted) return;
    showHubSnackBar(
      context,
      status == WebLoginStatus.approved
          ? 'Đã cho máy tính đăng nhập.'
          : 'Mã không còn dùng được. Tải lại trang trên máy tính rồi quét lại.',
    );
  } on WebLoginFailure catch (e) {
    if (context.mounted) showHubSnackBar(context, e.messageVi);
  }
}
