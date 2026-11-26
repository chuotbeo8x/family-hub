import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/member_picker.dart';

class VaultScreen extends StatefulWidget {
  const VaultScreen({super.key});

  @override
  State<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends State<VaultScreen> {
  bool _isUnlocked = false;
  late final FamilyHubState _fallbackState = FamilyHubState();
  final ImagePicker _picker = ImagePicker();

  FamilyHubState _resolveState(BuildContext context) {
    return FamilyHubScope.maybeOf(context) ?? _fallbackState;
  }

  Future<void> _unlockVault(FamilyHubState state) async {
    if (!state.appSettings.biometricVaultEnabled) {
      _showFallbackPinDialog(state);
      return;
    }
    final res = await state.cryptoService.authenticateBiometric();
    if (!mounted) return;
    if (res.authenticated) {
      setState(() => _isUnlocked = true);
      state.logVaultAudit('Mở khóa két bằng sinh trắc học thiết bị');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Đã mở khóa Két Giấy Tờ!'),
        ),
      );
      return;
    }

    if (!res.supported) {
      _showFallbackPinDialog(state);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Xác thực chưa khớp hoặc đã hủy.'),
        ),
      );
    }
  }

  void _showFallbackPinDialog(FamilyHubState state) {
    final pinCtrl = TextEditingController();
    final expectedPin = state.appSettings.vaultPin;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mở Khóa Két Giấy Tờ'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Nhập mã PIN bảo mật để mở Két Giấy Tờ (có thể đổi PIN trong phần Cài đặt):',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: pinCtrl,
              obscureText: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Mã PIN'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
            onPressed: () {
              if (pinCtrl.text.trim() == expectedPin) {
                Navigator.pop(ctx);
                setState(() => _isUnlocked = true);
                state.logVaultAudit('Mở khóa két bằng mã PIN');
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    behavior: SnackBarBehavior.floating,
                    content: Text('Mã PIN chưa chính xác.'),
                  ),
                );
              }
            },
            child: const Text('Mở Khóa'),
          ),
        ],
      ),
    );
  }

  Future<void> _showDocumentEditorDialog(
    FamilyHubState state, {
    VaultDocument? existing,
  }) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final noteCtrl = TextEditingController(text: existing?.note ?? '');
    String docType = existing?.type ?? 'CCCD';
    String spaceOwner =
        existing?.spaceOwner ?? spaceToOwnerCode(state.activeSpace);
    String? pickedImagePath;

    await openFullScreenForm(
      context: context,
      title: existing == null ? 'Thêm giấy tờ mới' : 'Chỉnh sửa giấy tờ',
      saveLabel: 'Lưu bảo mật',
      accentColor: AppTheme.accentIndigo,
      deleteLabel: 'Xóa vĩnh viễn giấy tờ này',
      onDelete: existing == null
          ? null
          : () => state.removeVaultDocument(existing.id),
      onSave: (pageCtx, setFormState) async {
        if (titleCtrl.text.trim().isEmpty) {
          ScaffoldMessenger.of(pageCtx).showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Vui lòng nhập tên giấy tờ.'),
            ),
          );
          return false;
        }
        final now = DateTime.now();
        final d =
            '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}';
        final docId = existing?.id ?? 'v_${now.millisecondsSinceEpoch}';

        String? encPath = existing?.encryptedFilePath;
        String? ivBase64 = existing?.ivBase64;
        String sizeLabel =
            existing?.encryptedSize ?? 'Ghi chú • Đã khóa bảo mật';

        if (pickedImagePath != null) {
          final encRes = await state.cryptoService
              .encryptAndStoreFile(pickedImagePath!, docId);
          encPath = encRes.encryptedFilePath;
          ivBase64 = encRes.ivBase64;
          final kb = (encRes.plainSizeBytes / 1024).round();
          sizeLabel = kb >= 1024
              ? '${(kb / 1024).toStringAsFixed(1)} MB • Đã khóa bảo mật'
              : '$kb KB • Đã khóa bảo mật';
        }

        if (existing == null) {
          state.addVaultDocument(VaultDocument(
            id: docId,
            title: titleCtrl.text.trim(),
            type: docType,
            encryptedSize: sizeLabel,
            updatedAt: d,
            spaceOwner: spaceOwner,
            note: noteCtrl.text.trim(),
            encryptedFilePath: encPath,
            ivBase64: ivBase64,
          ));
        } else {
          state.updateVaultDocument(existing.copyWith(
            title: titleCtrl.text.trim(),
            type: docType,
            encryptedSize: sizeLabel,
            updatedAt: d,
            spaceOwner: spaceOwner,
            note: noteCtrl.text.trim(),
            encryptedFilePath: encPath,
            ivBase64: ivBase64,
          ));
        }
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Thông tin giấy tờ',
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(
                labelText: 'Tên giấy tờ *',
              ),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: docType,
              decoration: const InputDecoration(labelText: 'Phân loại'),
              items: const [
                DropdownMenuItem(value: 'CCCD', child: Text('CCCD / Hộ chiếu')),
                DropdownMenuItem(value: 'Sổ Đỏ', child: Text('Sổ Đỏ / Nhà đất')),
                DropdownMenuItem(value: 'BHYT', child: Text('BHYT / Bệnh án')),
                DropdownMenuItem(
                    value: 'Giấy tờ xe', child: Text('Đăng ký / Bảo hiểm xe')),
                DropdownMenuItem(
                    value: 'Tư Liệu Họ', child: Text('Tư liệu Dòng họ')),
                DropdownMenuItem(value: 'Khác', child: Text('Giấy tờ quan trọng')),
              ],
              onChanged: (v) {
                if (v != null) setFormState(() => docType = v);
              },
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: spaceOwner,
              decoration: const InputDecoration(labelText: 'Không gian lưu trữ'),
              items: const [
                DropdownMenuItem(
                    value: 'PERSONAL', child: Text('Cá nhân (Riêng tư)')),
                DropdownMenuItem(
                    value: 'FAMILY', child: Text('Gia đình (Vợ & Chồng)')),
                DropdownMenuItem(
                    value: 'CLAN', child: Text('Dòng họ (Tư liệu chung)')),
              ],
              onChanged: (v) {
                if (v != null) setFormState(() => spaceOwner = v);
              },
            ),
          ],
        ),
        const SizedBox(height: 16),
        HubFormSection(
          title: 'Ghi chú & Vị trí lưu bản gốc',
          children: [
            TextField(
              controller: noteCtrl,
              minLines: 4,
              maxLines: 8,
              decoration: const InputDecoration(
                labelText: 'Số giấy tờ, ngày cấp, nơi cất bản gốc...',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        HubFormSection(
          title: 'Bản chụp / Ảnh giấy tờ đính kèm',
          children: [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: const Text('Chọn từ máy'),
                    onPressed: () async {
                      try {
                        final xfile = await _picker.pickImage(
                          source: ImageSource.gallery,
                          imageQuality: 85,
                        );
                        if (xfile != null) {
                          setFormState(() => pickedImagePath = xfile.path);
                        }
                      } catch (_) {}
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    icon: const Icon(Icons.camera_alt_outlined, size: 18),
                    label: const Text('Chụp ảnh'),
                    onPressed: () async {
                      try {
                        final xfile = await _picker.pickImage(
                          source: ImageSource.camera,
                          imageQuality: 85,
                        );
                        if (xfile != null) {
                          setFormState(() => pickedImagePath = xfile.path);
                        }
                      } catch (_) {}
                    },
                  ),
                ),
              ],
            ),
            if (pickedImagePath != null) ...[
              const SizedBox(height: 12),
              const StatusPill(
                label: 'Đã chọn ảnh đính kèm — sẽ khóa bảo mật khi lưu ✓',
                backgroundColor: Color(0xFFD1FAE5),
                textColor: AppTheme.primaryEmeraldDark,
                fontSize: 12,
              ),
            ],
          ],
        ),
      ],
    );
  }

  Future<void> _showDocumentDetailSheet(
    FamilyHubState state,
    VaultDocument item,
  ) async {
    state.logVaultAudit('Giải mã xem tài liệu: ${item.title}');
    Uint8List? decryptedBytes;
    if (item.hasEncryptedAttachment) {
      decryptedBytes = await state.cryptoService.decryptStoredFile(
        item.encryptedFilePath!,
        item.ivBase64!,
      );
    }
    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(100),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  SoftIconBadge(
                    icon: Icons.description_rounded,
                    color: _docColor(item.type),
                    size: 46,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          style: const TextStyle(
                            fontSize: 17.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${item.type} • ${item.encryptedSize} • ${item.updatedAt}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              StatusPill(
                label: item.spaceOwner == 'PERSONAL'
                    ? 'Két Cá Nhân Riêng Tư'
                    : (item.spaceOwner == 'CLAN'
                        ? 'Tư Liệu Dòng Họ'
                        : 'Két Chung Gia Đình'),
                backgroundColor: const Color(0xFFD1FAE5),
                textColor: AppTheme.primaryEmeraldDark,
              ),
              if (item.note.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.subtleBg(context),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    item.note,
                    style: const TextStyle(fontSize: 14, height: 1.5),
                  ),
                ),
              ],
              if (decryptedBytes != null) ...[
                const SizedBox(height: 14),
                const Text(
                  'Bản chụp giấy tờ đính kèm:',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primaryEmeraldDark,
                  ),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.memory(
                    decryptedBytes,
                    height: 220,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Sửa / Đính kèm ảnh'),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _showDocumentEditorDialog(state, existing: item);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.loveRose,
                      ),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Xóa vĩnh viễn'),
                      onPressed: () async {
                        final ok = await confirmDeleteDialog(
                          ctx,
                          title: 'Xóa vĩnh viễn giấy tờ?',
                          message:
                              'Giấy tờ "${item.title}" và ảnh đính kèm (nếu có) sẽ bị xóa khỏi Két bảo mật.',
                          confirmLabel: 'Xóa vĩnh viễn',
                        );
                        if (!ok) return;
                        await state.removeVaultDocument(item.id);
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAuditLogSheet(FamilyHubState state) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Nhật Ký Truy Cập Két',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: state.vaultAuditLogs.length,
                  separatorBuilder: (_, __) =>
                      const Divider(height: 14, color: AppTheme.borderNeutral),
                  itemBuilder: (_, idx) {
                    final log = state.vaultAuditLogs[idx];
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        StatusPill(
                          label: log.timestamp,
                          backgroundColor: AppTheme.surfaceSubtle,
                          textColor: AppTheme.inkSecondary,
                          fontSize: 10.5,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            log.action,
                            style: const TextStyle(fontSize: 13.5),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showBreakGlassDialog(FamilyHubState state) {
    final current = state.emergencyGrant;
    List<String> delegateIds = HubMemberPicker.resolveInitialIds(
      state,
      AppSpace.family,
      legacyName: current.grantedToName,
    );
    String delegateName = current.grantedToName;
    String delegateRelation = current.grantedToRelation;
    int selectedHours = 24;
    bool active = current.active;

    openFullScreenForm(
      context: context,
      title: 'Ủy quyền khẩn cấp',
      saveLabel: 'Cập nhật',
      accentColor: AppTheme.loveRose,
      onSave: (pageCtx, setFormState) {
        state.configureEmergencyBreakGlass(
          grantedToName: delegateName.trim().isNotEmpty
              ? delegateName.trim()
              : current.grantedToName,
          grantedToRelation: delegateRelation.trim().isNotEmpty
              ? delegateRelation.trim()
              : current.grantedToRelation,
          active: active,
          duration: Duration(hours: selectedHours),
        );
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Người thân được tin cậy',
          children: [
            Text(
              'Cho phép người thân tin cậy tạm thời mở khóa hồ sơ y tế & giấy tờ thiết yếu khi khẩn cấp. Quyền tự động hết hạn theo thời gian bạn chọn.',
              style: TextStyle(
                fontSize: 13.5,
                height: 1.45,
                color: AppTheme.muted(pageCtx),
              ),
            ),
            const SizedBox(height: 14),
            HubMemberPicker(
              state: state,
              space: AppSpace.family,
              label: 'Người thân được ủy quyền',
              helperText:
                  'Chọn đúng thành viên để tự động liên kết mối quan hệ.',
              selectedIds: delegateIds,
              fallbackSelectedText: delegateName,
              onSelected: (picked) {
                setFormState(() {
                  delegateIds = picked.map((c) => c.id).toList();
                  if (picked.isNotEmpty) {
                    delegateName = picked.first.name;
                    delegateRelation =
                        picked.first.relation.split(' • ').first;
                  }
                });
              },
            ),
            const SizedBox(height: 14),
            HubRelationPicker(
              space: AppSpace.family,
              initialValue: delegateRelation,
              labelText: 'Mối quan hệ',
              onChanged: (v) => delegateRelation = v,
            ),
          ],
        ),
        const SizedBox(height: 16),
        HubFormSection(
          title: 'Trạng thái & Thời hạn hiệu lực',
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Kích hoạt truy cập khẩn cấp',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              value: active,
              onChanged: (v) => setFormState(() => active = v),
            ),
            if (active) ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                initialValue: selectedHours,
                decoration:
                    const InputDecoration(labelText: 'Thời hạn hiệu lực'),
                items: const [
                  DropdownMenuItem(value: 1, child: Text('1 giờ')),
                  DropdownMenuItem(value: 24, child: Text('24 giờ')),
                  DropdownMenuItem(value: 72, child: Text('72 giờ (3 ngày)')),
                ],
                onChanged: (v) {
                  if (v != null) setFormState(() => selectedHours = v);
                },
              ),
            ],
          ],
        ),
      ],
    );
  }

  Color _docColor(String type) {
    switch (type) {
      case 'CCCD':
        return const Color(0xFF2563EB);
      case 'Sổ Đỏ':
        return AppTheme.loveRose;
      case 'BHYT':
        return AppTheme.primaryEmerald;
      default:
        return AppTheme.primaryAmber;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = _resolveState(context);

    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final grant = state.emergencyGrant;
        final grantValid = grant.isValidAt(DateTime.now());
        final docs = state.visibleVaultDocs;
        final canAccessVault = state.canAccessSharedVault();

        if (!_isUnlocked || !canAccessVault) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              // DARK OBSIDIAN VAULT HERO CARD
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  boxShadow: AppTheme.coloredShadow(const Color(0xFF0F172A)),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(26),
                  child: CustomPaint(
                    painter: const HeritagePatternPainter(
                      color: Color(0x1410B981),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 30,
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 84,
                            height: 84,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppTheme.primaryEmerald
                                  .withValues(alpha: 0.16),
                              border: Border.all(
                                color: AppTheme.primaryEmerald
                                    .withValues(alpha: 0.5),
                                width: 1.5,
                              ),
                            ),
                            child: Icon(
                              canAccessVault
                                  ? Icons.shield_rounded
                                  : Icons.lock_person_rounded,
                              size: 42,
                              color: canAccessVault
                                  ? const Color(0xFF34D399)
                                  : AppTheme.primaryAmber,
                            ),
                          ),
                          const SizedBox(height: 18),
                          StatusPill(
                            label: canAccessVault
                                ? 'KHÓA BẢO MẬT RIÊNG TƯ'
                                : 'GIỚI HẠN QUYỀN TRUY CẬP',
                            backgroundColor: canAccessVault
                                ? const Color(0x2210B981)
                                : const Color(0x22F59E0B),
                            textColor: canAccessVault
                                ? const Color(0xFF6EE7B7)
                                : const Color(0xFFFCD34D),
                            fontSize: 10.5,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            state.activeSpace == AppSpace.clan
                                ? 'Tư Liệu Dòng Họ'
                                : (state.activeSpace == AppSpace.personal
                                    ? 'Két Giấy Tờ Cá Nhân'
                                    : 'Két Giấy Tờ Gia Đình'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            canAccessVault
                                ? '${docs.length} giấy tờ quan trọng được bảo vệ an toàn trong không gian ${state.spaceHubNavLabel}.'
                                : 'Bạn đang ở cấp "${state.currentAccessLevel().labelFor(state.activeSpace)}". Két Giấy Tờ chỉ dành cho Quản trị viên hoặc khi được bật ủy quyền khẩn cấp.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13.5,
                              color: Colors.white.withValues(alpha: 0.72),
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 24),
                          SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: AppTheme.primaryEmerald,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              icon: const Icon(Icons.fingerprint_rounded,
                                  size: 26),
                              label: Text(canAccessVault
                                  ? 'Mở Khóa Két Giấy Tờ'
                                  : 'Cần quyền Quản trị để mở'),
                              onPressed: canAccessVault
                                  ? () => _unlockVault(state)
                                  : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 14),

              SoftSurfaceCard(
                padding: const EdgeInsets.all(14),
                onTap: () => _showBreakGlassDialog(state),
                child: Row(
                  children: [
                    SoftIconBadge(
                      icon: Icons.health_and_safety_rounded,
                      color: grantValid ? AppTheme.primaryAmber : AppTheme.inkMuted,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Ủy quyền khẩn cấp cho người thân',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                              color: AppTheme.ink(context),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            grantValid
                                ? 'Đang bật cho ${grant.grantedToName}'
                                : 'Đang tắt • Chỉ mình bạn mở được két',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.muted(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const StatusPill(
                      label: 'Cài đặt',
                      backgroundColor: AppTheme.surfaceSubtle,
                      textColor: AppTheme.inkPrimary,
                    ),
                  ],
                ),
              ),
            ],
          );
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Giấy Tờ (${docs.length})',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                    letterSpacing: -0.3,
                  ),
                ),
                Row(
                  children: [
                    IconButton.filledTonal(
                      icon: const Icon(Icons.history_rounded, size: 20),
                      tooltip: 'Lịch sử mở két',
                      onPressed: () => _showAuditLogSheet(state),
                    ),
                    const SizedBox(width: 4),
                    IconButton.filledTonal(
                      icon: const Icon(Icons.add_rounded),
                      tooltip: 'Thêm giấy tờ & chụp ảnh',
                      onPressed: () => _showDocumentEditorDialog(state),
                    ),
                    const SizedBox(width: 4),
                    FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(48, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      icon: const Icon(Icons.lock_rounded, size: 16),
                      label: const Text('Khóa'),
                      onPressed: () {
                        state.logVaultAudit('Khóa két giấy tờ');
                        setState(() => _isUnlocked = false);
                      },
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            SoftSurfaceCard(
              padding: const EdgeInsets.all(14),
              onTap: () => _showBreakGlassDialog(state),
              child: Row(
                children: [
                  SoftIconBadge(
                    icon: Icons.health_and_safety_rounded,
                    color: grantValid ? AppTheme.primaryAmber : AppTheme.inkMuted,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Ủy quyền khẩn cấp cho người thân',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          grantValid
                              ? 'Đang cấp tạm cho ${grant.grantedToName}'
                              : 'Tắt • Nhấn để thiết lập quyền mở khẩn cấp',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: AppTheme.inkMuted),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (docs.isEmpty)
              const SoftSurfaceCard(
                padding: EdgeInsets.all(20),
                child: Center(
                  child: Text(
                    'Chưa có giấy tờ nào trong không gian này. Bấm + để thêm mới.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppTheme.inkMuted),
                  ),
                ),
              )
            else
              SoftSurfaceCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    for (var i = 0; i < docs.length; i++) ...[
                      if (i > 0)
                        const Divider(
                          height: 1,
                          indent: 68,
                          endIndent: 16,
                          color: AppTheme.borderNeutral,
                        ),
                      _VaultDocRow(
                        item: docs[i],
                        color: _docColor(docs[i].type),
                        onOpen: () => _showDocumentDetailSheet(state, docs[i]),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _VaultDocRow extends StatelessWidget {
  final VaultDocument item;
  final Color color;
  final VoidCallback onOpen;

  const _VaultDocRow({
    required this.item,
    required this.color,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            SoftIconBadge(
              icon: item.hasEncryptedAttachment
                  ? Icons.image_rounded
                  : Icons.description_rounded,
              color: color,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                      color: AppTheme.inkPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${item.type} • ${item.encryptedSize} • ${item.updatedAt}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded,
                color: AppTheme.inkMuted, size: 20),
          ],
        ),
      ),
    );
  }
}
