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
import '../../../core/cloud/web_session_service.dart';
import '../../../core/l10n/app_locale.dart';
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

/// Màn riêng chỉ có QR (dùng khi đăng nhập lại từ Cài đặt hoặc bấm "Đăng nhập
/// bằng điện thoại" trên web).
class WebQrLoginScreen extends StatelessWidget {
  const WebQrLoginScreen({super.key, required this.client, required this.auth});

  final WebLoginClient client;
  final AuthService auth;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      body: WebQrLoginPage(
        client: client,
        auth: auth,
        onSignedIn: (user) => Navigator.of(context).pop(SignInOutcome(user)),
        onBack: Navigator.of(context).canPop()
            ? () => Navigator.of(context).pop()
            : null,
      ),
    );
  }
}

/// Trang đăng nhập QR chuyên biệt cho bản Web (layout 2 cột trên máy tính,
/// gọn gàng trên màn hình nhỏ, tách biệt khỏi màn chào của app điện thoại).
/// Chiều cao dải màu trên cùng của trang đăng nhập QR.
const double webQrBandHeight = 220;

class WebQrLoginPage extends StatelessWidget {
  const WebQrLoginPage({
    super.key,
    required this.client,
    required this.auth,
    required this.onSignedIn,
    this.onBack,
  });

  final WebLoginClient client;
  final AuthService auth;
  final void Function(AuthUser user) onSignedIn;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = Theme.of(context).colorScheme.surface;
    final border = AppTheme.border(context);
    final muted = AppTheme.muted(context);

    return KeyedSubtree(
      key: const ValueKey('web_qr_login_page'),
      child: Stack(
        children: [
          // Dải màu thương hiệu phía trên (kiểu trang đăng nhập Web hiện đại).
          // Nội dung xếp từ trên xuống, nên logo trắng luôn nằm trên dải này
          // và thẻ luôn đè lên mép dưới của dải, dù màn hình cao bao nhiêu.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: webQrBandHeight,
            child: Container(
              key: const ValueKey('web_qr_band'),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF065F46), AppTheme.primaryEmerald],
                ),
              ),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 720;
                return SingleChildScrollView(
                  physics: AppTheme.scrollPhysics,
                  padding: EdgeInsets.symmetric(
                    horizontal: wide ? 32 : 16,
                    vertical: wide ? 28 : 16,
                  ),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 880),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Thanh thương hiệu phía trên thẻ.
                          Padding(
                            key: const ValueKey('web_qr_brand'),
                            padding: const EdgeInsets.only(
                              left: 4,
                              right: 4,
                              bottom: HubSpacing.md,
                            ),
                            child: Row(
                              children: [
                                Semantics(
                                  label: context.l10n.webQrAppLabel,
                                  child: ExcludeSemantics(
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Image.asset(
                                          'assets/brand/giaky_mark_white.png',
                                          height: 30,
                                        ),
                                        const SizedBox(width: HubSpacing.xs),
                                        Image.asset(
                                          'assets/brand/giaky_wordmark_white.png',
                                          height: 25,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: HubSpacing.sm),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        Colors.white.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: Colors.white
                                          .withValues(alpha: 0.28),
                                    ),
                                  ),
                                  child: Text(
                                    context.l10n.webQrDesktop,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                if (onBack != null)
                                  TextButton.icon(
                                    style: TextButton.styleFrom(
                                      foregroundColor: Colors.white,
                                    ),
                                    icon: const Icon(
                                      Icons.arrow_back_rounded,
                                      size: 18,
                                    ),
                                    label: Text(context.l10n.commonBack),
                                    onPressed: onBack,
                                  ),
                              ],
                            ),
                          ),

                          // Thẻ đăng nhập QR trung tâm.
                          Container(
                            key: const ValueKey('web_qr_card'),
                            padding: EdgeInsets.all(wide ? 40 : 22),
                            decoration: BoxDecoration(
                              color: surface,
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(color: border),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(
                                    alpha: isDark ? 0.35 : 0.08,
                                  ),
                                  blurRadius: 32,
                                  offset: const Offset(0, 12),
                                ),
                              ],
                            ),
                            child: wide
                                ? Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Expanded(
                                        flex: 6,
                                        child: _WebQrGuideColumn(
                                          muted: muted,
                                          wide: true,
                                        ),
                                      ),
                                      Container(
                                        width: 1,
                                        height: 300,
                                        margin: const EdgeInsets.symmetric(
                                          horizontal: 32,
                                        ),
                                        color: border,
                                      ),
                                      SizedBox(
                                        width: 280,
                                        child: WebQrLoginPanel(
                                          client: client,
                                          auth: auth,
                                          onSignedIn: onSignedIn,
                                          showGuide: false,
                                        ),
                                      ),
                                    ],
                                  )
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Text(
                                        context.l10n.commonSignInWithPhone,
                                        textAlign: TextAlign.center,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                            ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        context.l10n.webQrScanHint,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: HubFontSize.small,
                                          color: muted,
                                          height: 1.4,
                                        ),
                                      ),
                                      const SizedBox(height: HubSpacing.lg),
                                      WebQrLoginPanel(
                                        client: client,
                                        auth: auth,
                                        onSignedIn: onSignedIn,
                                        showGuide: false,
                                      ),
                                      const SizedBox(height: HubSpacing.lg),
                                      Divider(color: border, height: 1),
                                      const SizedBox(height: HubSpacing.md),
                                      _WebQrGuideColumn(
                                        muted: muted,
                                        wide: false,
                                      ),
                                    ],
                                  ),
                          ),

                          // Chú thích chân trang gọn nhẹ.
                          Padding(
                            padding: const EdgeInsets.only(top: HubSpacing.md),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.lock_outline_rounded,
                                  size: 15,
                                  color: muted,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    context.l10n.webQrSecure,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: HubFontSize.small,
                                      color: muted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _WebQrGuideColumn extends StatelessWidget {
  const _WebQrGuideColumn({required this.muted, required this.wide});

  final Color muted;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (wide) ...[
          Text(
            context.l10n.commonSignInWithPhone,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
          ),
          const SizedBox(height: HubSpacing.xs),
          Text(
            context.l10n.webQrTagline,
            style: TextStyle(
              fontSize: HubFontSize.body,
              color: muted,
              height: 1.45,
            ),
          ),
          const SizedBox(height: HubSpacing.lg),
        ],
        _Step(n: 1, text: context.l10n.webQrStep1),
        _Step(n: 2, text: context.l10n.webQrStep2),
        _Step(n: 3, text: context.l10n.webQrStep3),
        const SizedBox(height: HubSpacing.sm),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: HubSpacing.sm,
            vertical: HubSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: AppTheme.primaryEmerald.withValues(alpha: 0.07),
            borderRadius: HubRadius.mdAll,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: AppTheme.primaryEmerald,
                ),
              ),
              const SizedBox(width: HubSpacing.xs),
              Expanded(
                child: Text(
                  context.l10n.webQrRefreshNote,
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    color: muted,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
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
    this.showGuide = true,
  });

  final WebLoginClient client;
  final AuthService auth;
  final void Function(AuthUser user) onSignedIn;
  final Duration pollEvery;

  /// Tự đổi mã tối đa bấy nhiêu lần, sau đó chờ người bấm "Tạo mã mới"
  /// (tab bỏ quên không gọi máy chủ mãi).
  final int maxAutoRenew;

  /// Hiện tiêu đề và 3 bước hướng dẫn bên dưới (false khi nhúng vào [WebQrLoginPage]).
  final bool showGuide;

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
  int _sessionGen = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_newSession());
  }

  @override
  void dispose() {
    _sessionGen++;
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _newSession({bool byUser = false}) async {
    final gen = ++_sessionGen;
    _timer?.cancel();
    if (byUser) _renewed = 0;
    setState(() {
      _error = null;
      _stopped = false;
      _session = null;
    });
    try {
      final s = await widget.client.start();
      if (!mounted || gen != _sessionGen) return;
      setState(() => _session = s);
      _timer = Timer.periodic(widget.pollEvery, (_) => _poll());
    } on WebLoginFailure catch (e) {
      if (mounted && gen == _sessionGen) setState(() => _error = e.messageVi);
    } catch (_) {
      if (mounted && gen == _sessionGen) {
        setState(() => _error = context.l10n.webQrCreateFailed);
      }
    }
  }

  Future<void> _poll() async {
    final s = _session;
    final gen = _sessionGen;
    if (s == null || _busy || _signingIn) return;
    _busy = true;
    try {
      final claim = await widget.client.claim(s);
      if (!mounted || gen != _sessionGen) return;
      switch (claim.status) {
        case WebLoginStatus.pending:
          if (DateTime.now().isAfter(s.expiresAt)) await _expired(gen); // invariant-ignore: server-issued QR expiry uses wall clock
        case WebLoginStatus.approved:
          final token = claim.token;
          if (token == null) {
            await _expired(gen);
            return;
          }
          _timer?.cancel();
          setState(() => _signingIn = true);
          CloudScope.maybeOf(context)
              ?.webSessions
              ?.markNextSignInMethod(WebSessionMethod.qr);
          try {
            final user = await widget.auth.signInWithCustomToken(token);
            if (mounted && gen == _sessionGen) widget.onSignedIn(user);
          } on AuthFailure catch (e) {
            if (mounted && gen == _sessionGen) {
              setState(() {
                _signingIn = false;
                _error = e.messageVi;
                _stopped = true;
              });
            }
          } catch (_) {
            if (mounted && gen == _sessionGen) {
              setState(() {
                _signingIn = false;
                _error = context.l10n.signInError;
                _stopped = true;
              });
            }
          }
        case WebLoginStatus.expired:
        case WebLoginStatus.notFound:
          await _expired(gen);
      }
    } catch (_) {
      // Mất mạng một nhịp: lần hỏi sau thử lại.
    } finally {
      _busy = false;
    }
  }

  Future<void> _expired(int gen) async {
    if (!mounted || gen != _sessionGen) return;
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
    String? statusText;
    if (_signingIn) {
      qrArea = _QrBox(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const CircularProgressIndicator(),
          const SizedBox(height: HubSpacing.sm),
          Text(context.l10n.webQrSigningIn),
        ]),
      );
    } else if (_error != null || _stopped) {
      qrArea = _QrBox(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.qr_code_2_rounded, size: 56, color: muted),
          const SizedBox(height: HubSpacing.xs),
          Text(
            _error ?? context.l10n.webQrExpired,
            textAlign: TextAlign.center,
            style: TextStyle(color: muted),
          ),
          const SizedBox(height: HubSpacing.sm),
          FilledButton.icon(
            icon: const Icon(Icons.refresh_rounded),
            label: hubButtonLabel(context.l10n.webQrNewCode),
            onPressed: () => _newSession(byUser: true),
          ),
        ]),
      );
    } else if (s == null) {
      qrArea = const _QrBox(child: CircularProgressIndicator());
      statusText = context.l10n.webQrCreating;
    } else {
      qrArea = _QrBox(
        child: Semantics(
          label: context.l10n.webQrCodeLabel,
          child: QrImageView(
            key: const ValueKey('web_login_qr'),
            data: webLoginQrPayload(s.id),
            size: 216,
            backgroundColor: Colors.white,
          ),
        ),
      );
      statusText = context.l10n.webQrWaiting;
    }

    if (!widget.showGuide) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(child: qrArea),
          if (statusText != null) ...[
            const SizedBox(height: HubSpacing.sm),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (s != null)
                  Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: const BoxDecoration(
                      color: AppTheme.primaryEmerald,
                      shape: BoxShape.circle,
                    ),
                  ),
                Flexible(
                  child: Text(
                    statusText,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: HubFontSize.small,
                      color: muted,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.l10n.commonSignInWithPhone,
          style: Theme.of(context)
              .textTheme
              .titleLarge
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: HubSpacing.md),
        Center(child: qrArea),
        const SizedBox(height: HubSpacing.md),
        _Step(n: 1, text: context.l10n.webQrStep1),
        _Step(n: 2, text: context.l10n.webQrStep2),
        _Step(n: 3, text: context.l10n.webQrStep3Short),
        const SizedBox(height: HubSpacing.xs),
        Text(
          context.l10n.webQrRefreshNoteShort,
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
        width: 252,
        height: 252,
        padding: const EdgeInsets.all(HubSpacing.sm),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: HubRadius.lgAll,
          border: Border.all(
            color: AppTheme.primaryEmerald.withValues(alpha: 0.25),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: AppTheme.primaryEmerald.withValues(alpha: 0.08),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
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
      builder: (_) => QrScanScreen(
        title: context.l10n.accountWebLogin,
        promptText: context.l10n.webQrScanPrompt,
        invalidMessage: context.l10n.webQrInvalid,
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
            ? context.l10n.webQrPhoneExpired
            : context.l10n.webQrPhoneUnusable,
      );
      return;
    }
    final device = peek.device.isEmpty ? context.l10n.webQrComputer : peek.device;
    final ok = await showHubDialog(
      context: context,
      title: context.l10n.webQrApproveTitle(device),
      message:
          context.l10n.webQrApproveMessage,
      confirmLabel: context.l10n.commonAgree,
    );
    if (!ok || !context.mounted) return;
    final status = await client.approve(id);
    if (!context.mounted) return;
    showHubSnackBar(
      context,
      status == WebLoginStatus.approved
          ? context.l10n.webQrApproved
          : context.l10n.webQrPhoneUnusable,
    );
  } on WebLoginFailure catch (e) {
    if (context.mounted) showHubSnackBar(context, e.messageVi);
  } catch (_) {
    if (context.mounted) showHubSnackBar(context, context.l10n.cloudErrNoNetwork);
  }
}
