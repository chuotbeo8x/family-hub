import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../l10n/app_locale.dart';
import '../security/vault_crypto_v2.dart';
import '../theme/app_theme.dart';
import 'hub_components.dart';

/// What an invite QR carries: a link with the code, so any phone camera
/// also shows something meaningful.
String inviteQrPayload(String code) => 'giaky://join?code=$code';

/// Reads an invite code out of a scanned QR (the link above, or a bare
/// code typed into another QR maker). Null when it holds no code.
String? inviteCodeFromQr(String raw) {
  final t = raw.trim();
  if (t.isEmpty) return null;
  if (t.contains('://')) {
    final uri = Uri.tryParse(t);
    if (uri == null ||
        uri.scheme.toLowerCase() != 'giaky' ||
        uri.host.toLowerCase() != 'join') {
      return null;
    }
    final code = uri.queryParameters['code']?.trim() ?? '';
    if (!RegExp(r'^[A-Za-z0-9-]{4,16}$').hasMatch(code)) return null;
    return code.toUpperCase();
  }
  if (RegExp(r'^(?:[A-Za-z]{2}-?[A-Za-z0-9]{4,8}|[A-Za-z0-9]{6})$')
      .hasMatch(t)) {
    return t.toUpperCase();
  }
  return null;
}

/// Nội dung QR chứa Mã dự phòng 24 ký tự của Két.
String vaultRecoveryQrPayload(String code) =>
    'giaky://vault-recovery?code=${VaultCryptoV2.formatRecoveryCode(code)}';

/// Tách và kiểm tra Mã dự phòng 24 ký tự từ chuỗi QR hoặc văn bản người dùng dán vào.
String? parseVaultRecoveryCode(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  String candidate;
  if (trimmed.contains('://')) {
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        uri.scheme.toLowerCase() != 'giaky' ||
        uri.host.toLowerCase() != 'vault-recovery') {
      return null;
    }
    candidate = uri.queryParameters['code'] ?? '';
  } else {
    candidate = trimmed;
  }
  if (!VaultCryptoV2.isValidRecoveryCode(candidate)) return null;
  return VaultCryptoV2.formatRecoveryCode(candidate);
}

/// Full-screen camera that returns the invite code it finds.
Future<String?> scanInviteQr(BuildContext context) => Navigator.of(context)
    .push<String>(HubPageRoute<String>(builder: (_) => const QrScanScreen()));

/// Quét mã QR chứa Mã dự phòng 24 ký tự của Két bảo mật.
Future<String?> scanVaultRecoveryQr(BuildContext context) =>
    Navigator.of(context).push<String>(
      HubPageRoute<String>(
        builder: (ctx) => QrScanScreen(
          title: ctx.l10n.qrScanVaultTitle,
          promptText: ctx.l10n.qrScanVaultPrompt,
          invalidMessage: ctx.l10n.qrScanVaultInvalid,
          parser: parseVaultRecoveryCode,
        ),
      ),
    );

class QrScanScreen extends StatefulWidget {
  const QrScanScreen({
    super.key,
    this.title,
    this.promptText,
    this.invalidMessage,
    this.parser = inviteCodeFromQr,
    @visibleForTesting this.controller,
  });

  /// Null uses the invite-code wording.
  final String? title;
  final String? promptText;
  final String? invalidMessage;
  final String? Function(String raw) parser;
  final MobileScannerController? controller;

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  late final MobileScannerController _controller;
  late final bool _ownsController;
  bool _done = false;
  String? _wrong;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ??
        MobileScannerController(
          detectionSpeed: DetectionSpeed.noDuplicates,
          formats: const [BarcodeFormat.qrCode],
        );
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done || !mounted) return;
    var hasAnyRaw = false;
    for (final b in capture.barcodes) {
      final raw = b.rawValue;
      if (raw == null) continue;
      hasAnyRaw = true;
      final code = widget.parser(raw);
      if (code != null) {
        _done = true;
        Navigator.of(context).pop(code);
        return;
      }
    }
    final nextWrong =
        widget.invalidMessage ?? context.l10n.qrScanInviteInvalid;
    if (hasAnyRaw && _wrong != nextWrong) {
      setState(() => _wrong = nextWrong);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.title ?? context.l10n.qrScanInviteTitle),
        actions: [
          IconButton(
            tooltip: context.l10n.qrTorch,
            icon: const Icon(Icons.flashlight_on_rounded),
            onPressed: () async {
              try {
                await _controller.toggleTorch();
              } catch (_) {
                if (mounted) {
                  showHubSnackBar(
                    context,
                    context.l10n.qrTorchUnsupported,
                  );
                }
              }
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (ctx, error) => Center(
              child: Padding(
                padding: const EdgeInsets.all(HubSpacing.lg),
                child: Text(
                  error.errorCode == MobileScannerErrorCode.permissionDenied
                      ? (kIsWeb
                          ? ctx.l10n.qrCameraDeniedWeb
                          : ctx.l10n.qrCameraDenied)
                      : (error.errorCode == MobileScannerErrorCode.unsupported
                          ? ctx.l10n.qrCameraUnsupported
                          : ctx.l10n.qrCameraFailed),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: HubFontSize.body),
                ),
              ),
            ),
          ),
          Center(
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 3),
                borderRadius: HubRadius.lgAll,
              ),
            ),
          ),
          Positioned(
            left: HubSpacing.lg,
            right: HubSpacing.lg,
            bottom: HubSpacing.xl,
            child: Text(
              _wrong ?? widget.promptText ?? context.l10n.qrScanInvitePrompt,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _wrong == null ? Colors.white : const Color(0xFFFCA5A5),
                fontSize: HubFontSize.body,
                fontWeight: FontWeight.w600,
                shadows: const [Shadow(blurRadius: 6)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
