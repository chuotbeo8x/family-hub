import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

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
  final fromLink = RegExp(r'[?&]code=([A-Za-z0-9-]+)').firstMatch(t);
  if (fromLink != null) return fromLink.group(1)!.toUpperCase();
  if (RegExp(r'^[A-Za-z]{2}-?[A-Za-z0-9]{4,8}$').hasMatch(t)) return t.toUpperCase();
  return null;
}

/// Nội dung QR chứa Mã dự phòng 24 ký tự của Két.
String vaultRecoveryQrPayload(String code) =>
    'giaky://vault-recovery?code=${VaultCryptoV2.formatRecoveryCode(code)}';

/// Tách và kiểm tra Mã dự phòng 24 ký tự từ chuỗi QR hoặc văn bản người dùng dán vào.
String? parseVaultRecoveryCode(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final fromLink = RegExp(r'[?&]code=([A-Za-z0-9\-_\s]+)').firstMatch(trimmed);
  final candidate = fromLink != null ? fromLink.group(1)! : trimmed;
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
        builder: (_) => const QrScanScreen(
          title: 'Quét mã dự phòng Két',
          promptText: 'Đưa mã QR dự phòng 24 ký tự vào khung.',
          invalidMessage: 'Mã QR này không phải Mã dự phòng Két hợp lệ.',
          parser: parseVaultRecoveryCode,
        ),
      ),
    );

class QrScanScreen extends StatefulWidget {
  const QrScanScreen({
    super.key,
    this.title = 'Quét mã mời',
    this.promptText = 'Đưa mã QR người thân gửi vào khung.',
    this.invalidMessage = 'Mã QR này không phải mã mời Gia Ký.',
    this.parser = inviteCodeFromQr,
    @visibleForTesting this.controller,
  });

  final String title;
  final String promptText;
  final String invalidMessage;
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
    if (_done) return;
    for (final b in capture.barcodes) {
      final raw = b.rawValue;
      if (raw == null) continue;
      final code = widget.parser(raw);
      if (code != null) {
        _done = true;
        Navigator.of(context).pop(code);
        return;
      }
      setState(() => _wrong = widget.invalidMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.title),
        actions: [
          IconButton(
            tooltip: 'Bật đèn',
            icon: const Icon(Icons.flashlight_on_rounded),
            onPressed: () async {
              try {
                await _controller.toggleTorch();
              } catch (_) {
                if (mounted) {
                  showHubSnackBar(
                    context,
                    'Thiết bị này không hỗ trợ bật đèn.',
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
                          ? 'Gia Ký cần quyền máy ảnh trên trình duyệt để quét mã. Cho phép quyền máy ảnh trong thanh địa chỉ rồi tải lại, hoặc quay lại nhập mã bằng tay.'
                          : 'Gia Ký cần quyền máy ảnh để quét mã. Mở Cài đặt điện thoại để cho phép, hoặc quay lại nhập mã bằng tay.')
                      : (error.errorCode == MobileScannerErrorCode.unsupported
                          ? 'Trình duyệt hoặc thiết bị này không hỗ trợ quét máy ảnh. Quay lại nhập mã bằng tay nhé.'
                          : 'Không mở được máy ảnh. Quay lại nhập mã bằng tay nhé.'),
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
              _wrong ?? widget.promptText,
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
