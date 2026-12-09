import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/cloud/cloud_scope.dart';
import '../../../core/cloud/cloud_vault_sync_service.dart';
import '../../../core/media/storage_backend.dart';
import '../../../core/platform/platform_capabilities.dart';
import '../../../core/security/vault_crypto_v2.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/qr_scan_screen.dart';
import '../../onboarding/presentation/sign_in_screen.dart';

Widget _vaultRedWarningBox(BuildContext context, String message) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(HubSpacing.md),
    decoration: BoxDecoration(
      color: AppTheme.tintRose(context),
      borderRadius: HubRadius.smAll,
      border: Border.all(
        color: AppTheme.loveRose.withValues(alpha: 0.55),
        width: 1.2,
      ),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.warning_amber_rounded,
          color: AppTheme.accentText(context, AppTheme.loveRose),
          size: 20,
        ),
        const SizedBox(width: HubSpacing.xs),
        Expanded(
          child: Text(
            message,
            style: TextStyle(
              fontSize: HubFontSize.small,
              fontWeight: FontWeight.w600,
              height: 1.45,
              color: AppTheme.ink(context),
            ),
          ),
        ),
      ],
    ),
  );
}

String _friendlyVaultSyncError(Object error) {
  if (error is VaultCryptoException) {
    return error.message;
  }
  if (error is StorageNetworkException) {
    return 'Không có kết nối mạng. Vui lòng thử lại khi có mạng.';
  }
  return cloudErrorMessage(error);
}

void _showVaultSyncResultSnackBar(
  BuildContext context,
  CloudVaultSyncService vaultSync, {
  bool unlocked = false,
}) {
  if (!context.mounted) return;
  switch (vaultSync.status.value) {
    case VaultSyncStatus.synced:
      showHubSnackBar(
        context,
        unlocked
            ? 'Đã mở khoá và cập nhật Két giấy tờ.'
            : 'Đã cập nhật Két giấy tờ.',
      );
    case VaultSyncStatus.offline:
      showHubSnackBar(
        context,
        'Mất mạng, sẽ tự cập nhật khi có mạng lại.',
      );
    case VaultSyncStatus.error:
      final err = vaultSync.lastError;
      showHubSnackBar(
        context,
        err != null
            ? _friendlyVaultSyncError(err)
            : 'Chưa cập nhật được Két giấy tờ.',
      );
    case VaultSyncStatus.needsUnlock:
      showHubSnackBar(
        context,
        'Cần mở khoá Két trên tài khoản bằng Mật khẩu Két hoặc Mã dự phòng.',
      );
    case VaultSyncStatus.syncing:
    case VaultSyncStatus.off:
      break;
  }
}

/// Hiển thị sheet thiết lập Mật khẩu Két đồng bộ (>= 8 ký tự) và sau đó
/// trình bày Mã dự phòng 24 ký tự kèm QR code để người dùng lưu cất tủ.
Future<bool> showEnableVaultSyncSheet({
  required BuildContext context,
  required CloudVaultSyncService vaultSync,
  required String uid,
}) async {
  if (!PlatformCapabilities.canAccessVault) return false;
  final recoveryCode = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _EnableVaultSyncSheet(
      vaultSync: vaultSync,
      uid: uid,
    ),
  );

  if (recoveryCode == null || !context.mounted) return false;

  await showRecoveryCodeBackupSheet(
    context: context,
    recoveryCode: recoveryCode,
  );
  return true;
}

class _EnableVaultSyncSheet extends StatefulWidget {
  const _EnableVaultSyncSheet({
    required this.vaultSync,
    required this.uid,
  });

  final CloudVaultSyncService vaultSync;
  final String uid;

  @override
  State<_EnableVaultSyncSheet> createState() => _EnableVaultSyncSheetState();
}

class _EnableVaultSyncSheetState extends State<_EnableVaultSyncSheet> {
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  var _obscurePass = true;
  var _obscureConfirm = true;
  var _busy = false;
  String? _errorText;

  @override
  void dispose() {
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final p1 = _passCtrl.text;
    final p2 = _confirmCtrl.text;
    if (!VaultCryptoV2.isValidPassphrase(p1)) {
      setState(() {
        _errorText =
            'Mật khẩu Két cần tối thiểu ${VaultCryptoV2.minPassphraseLength} ký tự.';
      });
      return;
    }
    if (p1 != p2) {
      setState(() {
        _errorText = 'Hai lần nhập mật khẩu Két chưa khớp.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _errorText = null;
    });
    try {
      final code = await widget.vaultSync.enableSync(
        uid: widget.uid,
        vaultPassphrase: p1,
      );
      if (mounted) {
        Navigator.of(context).pop(code);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _errorText = _friendlyVaultSyncError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          HubSpacing.lg,
          HubSpacing.md,
          HubSpacing.lg,
          HubSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HubSheetHandle(),
            const SizedBox(height: HubSpacing.md),
            Text(
              'Thiết lập Mật khẩu Két',
              style: HubText.heading(context),
            ),
            const SizedBox(height: HubSpacing.xs),
            Text(
              'Mật khẩu Két độc lập với mật khẩu Google và tài khoản đăng nhập. Khoá mã hoá không bao giờ rời khỏi thiết bị.',
              style: TextStyle(
                fontSize: HubFontSize.small,
                color: AppTheme.muted(context),
                height: 1.45,
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            _vaultRedWarningBox(
              context,
              'Quên mật khẩu Két và làm mất Mã dự phòng thì không ai lấy lại được Két.',
            ),
            const SizedBox(height: HubSpacing.md),
            TextField(
              controller: _passCtrl,
              obscureText: _obscurePass,
              enabled: !_busy,
              decoration: InputDecoration(
                labelText: 'Mật khẩu Két (tối thiểu 8 ký tự)',
                suffixIcon: IconButton(
                  tooltip: _obscurePass ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                  icon: Icon(
                    _obscurePass
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () =>
                      setState(() => _obscurePass = !_obscurePass),
                ),
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: _confirmCtrl,
              obscureText: _obscureConfirm,
              enabled: !_busy,
              decoration: InputDecoration(
                labelText: 'Nhập lại mật khẩu Két',
                suffixIcon: IconButton(
                  tooltip: _obscureConfirm ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                  icon: Icon(
                    _obscureConfirm
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () => setState(
                    () => _obscureConfirm = !_obscureConfirm,
                  ),
                ),
              ),
              onSubmitted: (_) => _submit(),
            ),
            if (_errorText != null) ...[
              const SizedBox(height: HubSpacing.sm),
              Text(
                _errorText!,
                style: TextStyle(
                  fontSize: HubFontSize.small,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.accentText(context, AppTheme.loveRose),
                ),
              ),
            ],
            const SizedBox(height: HubSpacing.md),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
              ),
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : hubButtonLabel('Tạo khoá và lưu lên tài khoản'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bảng hiển thị Mã dự phòng 24 ký tự kèm QR code và nút sao chép sau khi bật đồng bộ Két.
Future<void> showRecoveryCodeBackupSheet({
  required BuildContext context,
  required String recoveryCode,
}) async {
  var savedConfirmed = false;
  String? warnText;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: false,
    enableDrag: false,
    builder: (sheetCtx) => StatefulBuilder(
      builder: (ctx, setSheetState) => PopScope(
        canPop: savedConfirmed,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && !savedConfirmed) {
            setSheetState(() {
              warnText =
                  'Hãy xác nhận bạn đã lưu Mã dự phòng trước khi đóng.';
            });
          }
        },
        child: SafeArea(
          child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            HubSpacing.lg,
            HubSpacing.md,
            HubSpacing.lg,
            HubSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const HubSheetHandle(),
              const SizedBox(height: HubSpacing.md),
              Text(
                'Mã dự phòng 24 ký tự',
                style: HubText.heading(ctx),
              ),
              const SizedBox(height: HubSpacing.xs),
              _vaultRedWarningBox(
                ctx,
                'Hãy chép giấy hoặc chụp mã QR cất vào nơi an toàn. Quên mật khẩu Két và làm mất Mã dự phòng thì không ai lấy lại được Két.',
              ),
              const SizedBox(height: HubSpacing.md),
              Center(
                child: Container(
                  padding: const EdgeInsets.all(HubSpacing.md),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: HubRadius.mdAll,
                    border: Border.all(
                      color: AppTheme.primaryEmerald.withValues(alpha: 0.3),
                      width: 1.5,
                    ),
                  ),
                  child: QrImageView(
                    data: vaultRecoveryQrPayload(recoveryCode),
                    size: 168,
                    padding: EdgeInsets.zero,
                    backgroundColor: Colors.white,
                    eyeStyle: const QrEyeStyle(
                      eyeShape: QrEyeShape.square,
                      color: AppTheme.primaryDeepPine,
                    ),
                    dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square,
                      color: AppTheme.primaryDeepPine,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: HubSpacing.md),
              Container(
                padding: const EdgeInsets.all(HubSpacing.md),
                decoration: BoxDecoration(
                  color: AppTheme.subtleBg(ctx),
                  borderRadius: HubRadius.smAll,
                ),
                child: SelectableText(
                  recoveryCode,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: HubFontSize.body,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                    color: AppTheme.ink(ctx),
                  ),
                ),
              ),
              const SizedBox(height: HubSpacing.sm),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 48),
                ),
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: hubButtonLabel('Sao chép mã'),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: recoveryCode));
                  if (ctx.mounted) {
                    showHubSnackBar(ctx, 'Đã sao chép Mã dự phòng.');
                  }
                },
              ),
              const SizedBox(height: HubSpacing.xs),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: savedConfirmed,
                title: const Text(
                  'Tôi đã lưu Mã dự phòng ở nơi an toàn',
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onChanged: (v) => setSheetState(() {
                  savedConfirmed = v == true;
                  if (savedConfirmed) warnText = null;
                }),
              ),
              if (warnText != null) ...[
                Text(
                  warnText!,
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.accentText(ctx, AppTheme.loveRose),
                  ),
                ),
                const SizedBox(height: HubSpacing.xs),
              ],
              const SizedBox(height: HubSpacing.xs),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(double.infinity, 48),
                ),
                onPressed: () {
                  if (!savedConfirmed) {
                    setSheetState(() {
                      warnText = 'Hãy xác nhận bạn đã lưu Mã dự phòng trước khi đóng.';
                    });
                    return;
                  }
                  Navigator.of(ctx).pop();
                },
                child: hubButtonLabel('Hoàn tất'),
              ),
            ],
          ),
        ),
      ),
    ),
    ),
  );
}

/// Sheet mở khoá Két đồng bộ trên máy mới (chọn Mật khẩu Két hoặc Dùng Mã dự phòng 24 ký tự).
Future<bool> showUnlockRemoteVaultSheet({
  required BuildContext context,
  required CloudVaultSyncService vaultSync,
  required String uid,
}) async {
  if (!PlatformCapabilities.canAccessVault) return false;
  final actionAfter = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _UnlockRemoteVaultSheet(
      vaultSync: vaultSync,
      uid: uid,
    ),
  );

  if (actionAfter == 'reset_with_recovery' && context.mounted) {
    final resetOk = await showResetVaultPassphraseSheet(
      context: context,
      vaultSync: vaultSync,
      uid: uid,
    );
    if (resetOk) {
      await vaultSync.pullAll(uid: uid);
      if (context.mounted && vaultSync.status.value != VaultSyncStatus.synced) {
        _showVaultSyncResultSnackBar(context, vaultSync);
      }
    }
    return resetOk;
  }

  final unlocked = actionAfter == 'unlocked';
  if (unlocked && context.mounted) {
    _showVaultSyncResultSnackBar(context, vaultSync, unlocked: true);
  }
  return unlocked;
}

class _UnlockRemoteVaultSheet extends StatefulWidget {
  const _UnlockRemoteVaultSheet({
    required this.vaultSync,
    required this.uid,
  });

  final CloudVaultSyncService vaultSync;
  final String uid;

  @override
  State<_UnlockRemoteVaultSheet> createState() =>
      _UnlockRemoteVaultSheetState();
}

class _UnlockRemoteVaultSheetState extends State<_UnlockRemoteVaultSheet> {
  final _passCtrl = TextEditingController();
  final _recCtrl = TextEditingController();
  var _useRecovery = false;
  var _obscurePass = true;
  var _busy = false;
  String? _errorText;

  @override
  void dispose() {
    _passCtrl.dispose();
    _recCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (!_useRecovery && _passCtrl.text.isEmpty) {
      setState(() => _errorText = 'Vui lòng nhập Mật khẩu Két.');
      return;
    }
    if (_useRecovery && _recCtrl.text.trim().isEmpty) {
      setState(
        () => _errorText = 'Vui lòng nhập hoặc quét Mã dự phòng 24 ký tự.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _errorText = null;
    });
    try {
      final ok = await widget.vaultSync.unlockOnSecondDevice(
        uid: widget.uid,
        vaultPassphrase: _useRecovery ? null : _passCtrl.text,
        recoveryCode: _useRecovery ? _recCtrl.text : null,
      );
      if (mounted) {
        Navigator.of(context).pop(ok ? 'unlocked' : null);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _errorText = _friendlyVaultSyncError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          HubSpacing.lg,
          HubSpacing.md,
          HubSpacing.lg,
          HubSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HubSheetHandle(),
            const SizedBox(height: HubSpacing.md),
            Text(
              'Mở khoá Két trên máy này',
              style: HubText.heading(context),
            ),
            const SizedBox(height: HubSpacing.xs),
            Text(
              'Nhập Mật khẩu Két bạn đã đặt trước đây hoặc dùng Mã dự phòng 24 ký tự để giải mã Két về máy.',
              style: TextStyle(
                fontSize: HubFontSize.small,
                color: AppTheme.muted(context),
                height: 1.45,
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubChoiceChips<bool>(
              label: 'Cách mở khoá',
              value: _useRecovery,
              options: const [
                HubSelectOption(
                  value: false,
                  label: 'Mật khẩu Két',
                  icon: Icons.password_rounded,
                ),
                HubSelectOption(
                  value: true,
                  label: 'Dùng Mã dự phòng 24 ký tự',
                  icon: Icons.qr_code_2_rounded,
                ),
              ],
              onChanged: (v) {
                if (_busy) return;
                setState(() {
                  _useRecovery = v;
                  _errorText = null;
                });
              },
            ),
            const SizedBox(height: HubSpacing.md),
            if (!_useRecovery) ...[
              TextField(
                controller: _passCtrl,
                obscureText: _obscurePass,
                enabled: !_busy,
                decoration: InputDecoration(
                  labelText: 'Nhập Mật khẩu Két',
                  suffixIcon: IconButton(
                    tooltip: _obscurePass ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                    icon: Icon(
                      _obscurePass
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () =>
                        setState(() => _obscurePass = !_obscurePass),
                  ),
                ),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: HubSpacing.xs),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: _busy
                      ? null
                      : () => Navigator.of(context).pop('reset_with_recovery'),
                  child: hubButtonLabel(
                    'Quên mật khẩu Két? Đặt lại bằng Mã dự phòng',
                  ),
                ),
              ),
            ] else ...[
              TextField(
                controller: _recCtrl,
                enabled: !_busy,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Nhập Mã dự phòng 24 ký tự',
                  hintText: 'XXXX-XXXX-XXXX-XXXX-XXXX-XXXX',
                ),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: HubSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 46),
                      ),
                      icon: const Icon(Icons.content_paste_rounded, size: 18),
                      label: hubButtonLabel('Dán mã'),
                      onPressed: _busy
                          ? null
                          : () async {
                              final data =
                                  await Clipboard.getData('text/plain');
                              final text = data?.text ?? '';
                              if (text.trim().isNotEmpty && mounted) {
                                final parsed =
                                    parseVaultRecoveryCode(text) ?? text.trim();
                                setState(() {
                                  _recCtrl.text = parsed;
                                  _errorText = null;
                                });
                              }
                            },
                    ),
                  ),
                  const SizedBox(width: HubSpacing.xs),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 46),
                      ),
                      icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                      label: hubButtonLabel('Quét mã QR'),
                      onPressed: _busy
                          ? null
                          : () async {
                              final scanned =
                                  await scanVaultRecoveryQr(context);
                              if (scanned != null && mounted) {
                                setState(() {
                                  _recCtrl.text = scanned;
                                  _errorText = null;
                                });
                              }
                            },
                    ),
                  ),
                ],
              ),
            ],
            if (_errorText != null) ...[
              const SizedBox(height: HubSpacing.sm),
              Text(
                _errorText!,
                style: TextStyle(
                  fontSize: HubFontSize.small,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.accentText(context, AppTheme.loveRose),
                ),
              ),
            ],
            const SizedBox(height: HubSpacing.md),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
              ),
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : hubButtonLabel('Mở khoá và tải Két'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Sheet đổi mật khẩu Két đồng bộ.
Future<bool> showChangeVaultPassphraseSheet({
  required BuildContext context,
  required CloudVaultSyncService vaultSync,
  required String uid,
}) async {
  if (!PlatformCapabilities.canAccessVault) return false;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ChangeVaultPassphraseSheet(
      vaultSync: vaultSync,
      uid: uid,
    ),
  );

  if (ok == true && context.mounted) {
    showHubSnackBar(context, 'Đã đổi mật khẩu Két.');
  }
  return ok == true;
}

class _ChangeVaultPassphraseSheet extends StatefulWidget {
  const _ChangeVaultPassphraseSheet({
    required this.vaultSync,
    required this.uid,
  });

  final CloudVaultSyncService vaultSync;
  final String uid;

  @override
  State<_ChangeVaultPassphraseSheet> createState() =>
      _ChangeVaultPassphraseSheetState();
}

class _ChangeVaultPassphraseSheetState
    extends State<_ChangeVaultPassphraseSheet> {
  final _oldCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  var _obscureOld = true;
  var _obscureNew = true;
  var _busy = false;
  String? _errorText;

  @override
  void dispose() {
    _oldCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_oldCtrl.text.isEmpty) {
      setState(
        () => _errorText = 'Vui lòng nhập Mật khẩu Két hiện tại.',
      );
      return;
    }
    if (!VaultCryptoV2.isValidPassphrase(_newCtrl.text)) {
      setState(
        () => _errorText =
            'Mật khẩu Két mới cần tối thiểu ${VaultCryptoV2.minPassphraseLength} ký tự.',
      );
      return;
    }
    if (_newCtrl.text != _confirmCtrl.text) {
      setState(
        () => _errorText = 'Hai lần nhập mật khẩu mới chưa khớp.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _errorText = null;
    });
    try {
      await widget.vaultSync.changePassphrase(
        uid: widget.uid,
        currentPassphraseOrRecovery: _oldCtrl.text,
        newPassphrase: _newCtrl.text,
      );
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _errorText = _friendlyVaultSyncError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          HubSpacing.lg,
          HubSpacing.md,
          HubSpacing.lg,
          HubSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HubSheetHandle(),
            const SizedBox(height: HubSpacing.md),
            Text(
              'Đổi mật khẩu Két',
              style: HubText.heading(context),
            ),
            const SizedBox(height: HubSpacing.xs),
            Text(
              'Chỉ bọc lại khoá bảo vệ bằng mật khẩu mới; Mã dự phòng 24 ký tự vẫn giữ nguyên giá trị.',
              style: TextStyle(
                fontSize: HubFontSize.small,
                color: AppTheme.muted(context),
                height: 1.45,
              ),
            ),
            const SizedBox(height: HubSpacing.md),
            TextField(
              controller: _oldCtrl,
              obscureText: _obscureOld,
              enabled: !_busy,
              decoration: InputDecoration(
                labelText: 'Mật khẩu Két hiện tại',
                suffixIcon: IconButton(
                  tooltip: _obscureOld ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                  icon: Icon(
                    _obscureOld
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () =>
                      setState(() => _obscureOld = !_obscureOld),
                ),
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: _newCtrl,
              obscureText: _obscureNew,
              enabled: !_busy,
              decoration: InputDecoration(
                labelText: 'Mật khẩu Két mới (tối thiểu 8 ký tự)',
                suffixIcon: IconButton(
                  tooltip: _obscureNew ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                  icon: Icon(
                    _obscureNew
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () =>
                      setState(() => _obscureNew = !_obscureNew),
                ),
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: _confirmCtrl,
              obscureText: _obscureNew,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: 'Nhập lại mật khẩu Két mới',
              ),
              onSubmitted: (_) => _submit(),
            ),
            if (_errorText != null) ...[
              const SizedBox(height: HubSpacing.sm),
              Text(
                _errorText!,
                style: TextStyle(
                  fontSize: HubFontSize.small,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.accentText(context, AppTheme.loveRose),
                ),
              ),
            ],
            const SizedBox(height: HubSpacing.md),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
              ),
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : hubButtonLabel('Lưu mật khẩu mới'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Sheet đặt lại mật khẩu Két bằng Mã dự phòng 24 ký tự.
Future<bool> showResetVaultPassphraseSheet({
  required BuildContext context,
  required CloudVaultSyncService vaultSync,
  required String uid,
}) async {
  if (!PlatformCapabilities.canAccessVault) return false;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ResetVaultPassphraseSheet(
      vaultSync: vaultSync,
      uid: uid,
    ),
  );

  if (ok == true && context.mounted) {
    showHubSnackBar(context, 'Đã đặt lại mật khẩu Két.');
  }
  return ok == true;
}

class _ResetVaultPassphraseSheet extends StatefulWidget {
  const _ResetVaultPassphraseSheet({
    required this.vaultSync,
    required this.uid,
  });

  final CloudVaultSyncService vaultSync;
  final String uid;

  @override
  State<_ResetVaultPassphraseSheet> createState() =>
      _ResetVaultPassphraseSheetState();
}

class _ResetVaultPassphraseSheetState
    extends State<_ResetVaultPassphraseSheet> {
  final _recCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  var _obscureNew = true;
  var _busy = false;
  String? _errorText;

  @override
  void dispose() {
    _recCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_recCtrl.text.trim().isEmpty) {
      setState(
        () => _errorText = 'Vui lòng nhập Mã dự phòng 24 ký tự.',
      );
      return;
    }
    if (!VaultCryptoV2.isValidPassphrase(_newCtrl.text)) {
      setState(
        () => _errorText =
            'Mật khẩu Két mới cần tối thiểu ${VaultCryptoV2.minPassphraseLength} ký tự.',
      );
      return;
    }
    if (_newCtrl.text != _confirmCtrl.text) {
      setState(
        () => _errorText = 'Hai lần nhập mật khẩu mới chưa khớp.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _errorText = null;
    });
    try {
      await widget.vaultSync.resetPassphraseWithRecoveryCode(
        uid: widget.uid,
        recoveryCode: _recCtrl.text,
        newPassphrase: _newCtrl.text,
      );
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _errorText = _friendlyVaultSyncError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          HubSpacing.lg,
          HubSpacing.md,
          HubSpacing.lg,
          HubSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HubSheetHandle(),
            const SizedBox(height: HubSpacing.md),
            Text(
              'Đặt lại mật khẩu bằng Mã dự phòng',
              style: HubText.heading(context),
            ),
            const SizedBox(height: HubSpacing.xs),
            Text(
              'Dùng Mã dự phòng 24 ký tự đã nhận khi lưu Két lên tài khoản để đặt mật khẩu Két mới.',
              style: TextStyle(
                fontSize: HubFontSize.small,
                color: AppTheme.muted(context),
                height: 1.45,
              ),
            ),
            const SizedBox(height: HubSpacing.md),
            TextField(
              controller: _recCtrl,
              enabled: !_busy,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Nhập Mã dự phòng 24 ký tự',
                hintText: 'XXXX-XXXX-XXXX-XXXX-XXXX-XXXX',
              ),
            ),
            const SizedBox(height: HubSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 46),
                    ),
                    icon: const Icon(Icons.content_paste_rounded, size: 18),
                    label: hubButtonLabel('Dán mã'),
                    onPressed: _busy
                        ? null
                        : () async {
                            final data = await Clipboard.getData('text/plain');
                            final text = data?.text ?? '';
                            if (text.trim().isNotEmpty && mounted) {
                              final parsed =
                                  parseVaultRecoveryCode(text) ?? text.trim();
                              setState(() {
                                _recCtrl.text = parsed;
                                _errorText = null;
                              });
                            }
                          },
                  ),
                ),
                const SizedBox(width: HubSpacing.xs),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 46),
                    ),
                    icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                    label: hubButtonLabel('Quét mã QR'),
                    onPressed: _busy
                        ? null
                        : () async {
                            final scanned = await scanVaultRecoveryQr(context);
                            if (scanned != null && mounted) {
                              setState(() {
                                _recCtrl.text = scanned;
                                _errorText = null;
                              });
                            }
                          },
                  ),
                ),
              ],
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: _newCtrl,
              obscureText: _obscureNew,
              enabled: !_busy,
              decoration: InputDecoration(
                labelText: 'Mật khẩu Két mới (tối thiểu 8 ký tự)',
                suffixIcon: IconButton(
                  tooltip: _obscureNew ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                  icon: Icon(
                    _obscureNew
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () =>
                      setState(() => _obscureNew = !_obscureNew),
                ),
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: _confirmCtrl,
              obscureText: _obscureNew,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: 'Nhập lại mật khẩu Két mới',
              ),
              onSubmitted: (_) => _submit(),
            ),
            if (_errorText != null) ...[
              const SizedBox(height: HubSpacing.sm),
              Text(
                _errorText!,
                style: TextStyle(
                  fontSize: HubFontSize.small,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.accentText(context, AppTheme.loveRose),
                ),
              ),
            ],
            const SizedBox(height: HubSpacing.md),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
              ),
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : hubButtonLabel('Đặt lại mật khẩu Két'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Thẻ hiển thị trạng thái & thao tác Đồng bộ Két E2EE theo tài khoản trong `VaultScreen`.
class VaultCloudSyncCard extends StatefulWidget {
  const VaultCloudSyncCard({
    super.key,
    required this.state,
    required this.showEnablePrompt,
  });

  final FamilyHubState state;
  final bool showEnablePrompt;

  @override
  State<VaultCloudSyncCard> createState() => _VaultCloudSyncCardState();
}

class _VaultCloudSyncCardState extends State<VaultCloudSyncCard> {
  String? _checkedUid;
  bool _checking = false;
  bool _checkingRemote = false;

  Future<void> _ensureChecked(
    CloudVaultSyncService vaultSync,
    String uid,
  ) async {
    if (_checking || _checkedUid == uid) return;
    _checkedUid = uid;
    _checking = true;
    try {
      await vaultSync.refreshAndSyncOnLaunch(uid: uid);
    } catch (_) {
    } finally {
      _checking = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _openSyncActionsMenu(
    BuildContext context,
    CloudVaultSyncService vaultSync,
    String uid,
  ) async {
    final action = await showHubActionSheet<String>(
      context: context,
      title: 'Lưu Két lên tài khoản',
      actions: const [
        HubSheetAction(
          'sync',
          'Cập nhật ngay',
          Icons.sync_rounded,
        ),
        HubSheetAction(
          'change_pass',
          'Đổi mật khẩu Két',
          Icons.password_rounded,
        ),
        HubSheetAction(
          'reset_pass',
          'Đặt lại mật khẩu bằng Mã dự phòng',
          Icons.vpn_key_outlined,
        ),
      ],
    );
    if (!context.mounted || action == null) return;
    switch (action) {
      case 'sync':
        try {
          await vaultSync.pullAll(uid: uid);
          if (context.mounted) {
            _showVaultSyncResultSnackBar(context, vaultSync);
          }
        } catch (e) {
          if (context.mounted) {
            showHubSnackBar(context, _friendlyVaultSyncError(e));
          }
        }
      case 'change_pass':
        await showChangeVaultPassphraseSheet(
          context: context,
          vaultSync: vaultSync,
          uid: uid,
        );
      case 'reset_pass':
        await showResetVaultPassphraseSheet(
          context: context,
          vaultSync: vaultSync,
          uid: uid,
        );
    }
  }

  String _syncSubtitle(VaultSyncStatus status, DateTime? lastSynced) {
    switch (status) {
      case VaultSyncStatus.synced:
        if (lastSynced == null) return 'Khoá chỉ lưu trên thiết bị của bạn.';
        final t = lastSynced.toLocal();
        final hh = t.hour.toString().padLeft(2, '0');
        final mm = t.minute.toString().padLeft(2, '0');
        return 'Đã cập nhật lúc $hh:$mm · Chỉ tài khoản của bạn đọc được.';
      case VaultSyncStatus.syncing:
        return 'Đang cập nhật giấy tờ đã mã hoá...';
      case VaultSyncStatus.offline:
        return 'Đang mất mạng, thay đổi Két sẽ tự gửi khi có mạng.';
      case VaultSyncStatus.error:
        return 'Chưa cập nhật được, bấm menu để thử lại.';
      case VaultSyncStatus.needsUnlock:
        return 'Cần mở khoá bằng Mật khẩu Két hoặc Mã dự phòng.';
      case VaultSyncStatus.off:
        return 'Chưa lưu Két lên tài khoản.';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!PlatformCapabilities.canAccessVault) {
      return const SizedBox.shrink();
    }
    final cloud = CloudScope.maybeOf(context);
    final vaultSync = cloud?.vaultSync;
    if (cloud == null ||
        vaultSync == null ||
        widget.state.isExploreMode ||
        widget.state.isPreviewingOtherMember ||
        widget.state.isSeniorAccount) {
      return const SizedBox.shrink();
    }

    final uid = (cloud.auth.currentUser?.uid ?? '').trim();
    if (uid.isEmpty || widget.state.cloudSessionExpired) {
      if (!widget.showEnablePrompt) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: HubSpacing.sm),
        child: SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Row(
            children: [
              const SoftIconBadge(
                icon: Icons.cloud_off_rounded,
                color: AppTheme.inkMuted,
              ),
              const SizedBox(width: HubSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Lưu Két riêng theo tài khoản',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: HubFontSize.small,
                        color: AppTheme.ink(context),
                      ),
                    ),
                    const SizedBox(height: HubSpacing.xxs),
                    Text(
                      'Đăng nhập tài khoản ở Cài đặt để sao lưu Két mã hoá sang máy mới.',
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
        ),
      );
    }

    if (_checkedUid != uid &&
        !vaultSync.isSyncEnabled &&
        vaultSync.remoteVaultExists == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_ensureChecked(vaultSync, uid));
        }
      });
    }

    return ValueListenableBuilder<VaultSyncStatus>(
      valueListenable: vaultSync.status,
      builder: (context, syncStatus, _) {
        final needsUnlock = syncStatus == VaultSyncStatus.needsUnlock ||
            (vaultSync.remoteVaultExists == true && !vaultSync.hasUnlockedDek);

        if (needsUnlock) {
          return Padding(
            padding: const EdgeInsets.only(bottom: HubSpacing.sm),
            child: SoftSurfaceCard(
              padding: const EdgeInsets.all(HubSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const SoftIconBadge(
                        icon: Icons.cloud_download_rounded,
                        color: AppTheme.primaryAmber,
                      ),
                      const SizedBox(width: HubSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Tài khoản đã có Két',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: HubFontSize.small,
                                color: AppTheme.ink(context),
                              ),
                            ),
                            const SizedBox(height: HubSpacing.xxs),
                            Text(
                              'Nhập Mật khẩu Két hoặc Mã dự phòng 24 ký tự để mở Két trên máy này.',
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
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(double.infinity, 48),
                    ),
                    icon: const Icon(Icons.vpn_key_rounded, size: 18),
                    label: hubButtonLabel('Mở khoá Két trên tài khoản'),
                    onPressed: () => showUnlockRemoteVaultSheet(
                      context: context,
                      vaultSync: vaultSync,
                      uid: uid,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        if (vaultSync.isSyncEnabled && vaultSync.hasUnlockedDek) {
          if (!widget.showEnablePrompt) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(bottom: HubSpacing.sm),
            child: SoftSurfaceCard(
              padding: const EdgeInsets.fromLTRB(
                HubSpacing.md,
                HubSpacing.sm,
                HubSpacing.xs,
                HubSpacing.sm,
              ),
              child: Row(
                children: [
                  SoftIconBadge(
                    icon: syncStatus == VaultSyncStatus.offline
                        ? Icons.cloud_off_rounded
                        : Icons.enhanced_encryption_rounded,
                    color: syncStatus == VaultSyncStatus.error
                        ? AppTheme.loveRose
                        : AppTheme.primaryEmerald,
                  ),
                  const SizedBox(width: HubSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Két đang lưu trên tài khoản, mã hoá đầu cuối',
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: HubFontSize.small,
                            color: AppTheme.ink(context),
                          ),
                        ),
                        const SizedBox(height: HubSpacing.xxs),
                        Text(
                          _syncSubtitle(syncStatus, vaultSync.lastSyncedAt),
                          style: TextStyle(
                            fontSize: HubFontSize.caption,
                            color: AppTheme.muted(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tuỳ chọn lưu Két',
                    icon: Icon(
                      Icons.more_vert_rounded,
                      color: AppTheme.muted(context),
                    ),
                    onPressed: () =>
                        _openSyncActionsMenu(context, vaultSync, uid),
                  ),
                ],
              ),
            ),
          );
        }

        if (!widget.showEnablePrompt) return const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.only(bottom: HubSpacing.sm),
          child: SoftSurfaceCard(
            padding: const EdgeInsets.all(HubSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const SoftIconBadge(
                      icon: Icons.cloud_upload_outlined,
                      color: AppTheme.primaryEmerald,
                    ),
                    const SizedBox(width: HubSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Lưu Két riêng theo tài khoản',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: HubFontSize.small,
                              color: AppTheme.ink(context),
                            ),
                          ),
                          const SizedBox(height: HubSpacing.xxs),
                          Text(
                            'Mã hoá đầu-cuối bằng Mật khẩu Két riêng trước khi lưu lên tài khoản.',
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
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                  ),
                  icon: const Icon(Icons.shield_outlined, size: 18),
                  label: hubButtonLabel('Lưu Két lên tài khoản'),
                  onPressed: () async {
                    if (_checkingRemote) return;
                    _checkingRemote = true;
                    final bool hasRemote;
                    try {
                      hasRemote = await vaultSync.hasRemoteVault(uid);
                    } catch (_) {
                      if (context.mounted) {
                        showHubSnackBar(
                          context,
                          'Cần có mạng để kiểm tra Két trên tài khoản trước khi bật.',
                        );
                      }
                      return;
                    } finally {
                      _checkingRemote = false;
                    }
                    if (!context.mounted) return;
                    if (hasRemote) {
                      await showUnlockRemoteVaultSheet(
                        context: context,
                        vaultSync: vaultSync,
                        uid: uid,
                      );
                    } else {
                      await showEnableVaultSyncSheet(
                        context: context,
                        vaultSync: vaultSync,
                        uid: uid,
                      );
                    }
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
