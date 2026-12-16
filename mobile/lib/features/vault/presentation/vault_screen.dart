import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import '../../../core/cloud/cloud_scope.dart';
import '../../../core/platform/platform_capabilities.dart';
import '../../../core/services/platform_file_share.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_select.dart';
import '../../care/presentation/care_screens.dart';
import '../../../core/widgets/member_picker.dart';
import '../../../core/widgets/usage_limit_sheet.dart';
import '../../../core/l10n/app_locale.dart';
import 'vault_sync_sheets.dart';
import '../../../core/utils/hub_clock.dart';
import '../../../core/utils/date_format.dart';

typedef VaultTempShareCallback = PlatformShareFilesOverride;

typedef VaultTempDirectoryResolver = PlatformTempDirectoryResolver;

typedef VaultPickImageCallback = Future<XFile?> Function(ImageSource source);

/// Ghi tạm ảnh Két đã giải mã qua [PlatformFileShare] để chia sẻ (Mobile) hoặc
/// tải xuống (Web) và luôn dọn sạch tệp `giay_to_*.jpg` trong `finally`.
Future<void> shareVaultPagesWithTempCleanup({
  required String docId,
  required String title,
  required List<Uint8List> pages,
  required VoidCallback onBeforeShare,
  VaultTempShareCallback? shareFiles,
  VaultTempDirectoryResolver? tempDirectoryResolver,
}) async {
  final stamp = hubNow().microsecondsSinceEpoch;
  final payload = <PlatformShareFile>[
    for (var i = 0; i < pages.length; i++)
      PlatformShareFile(
        bytes: pages[i],
        fileName: 'giay_to_${docId}_${stamp}_$i.jpg',
        mimeType: 'image/jpeg',
      ),
  ];
  await PlatformFileShare.shareGeneratedFiles(
    files: payload,
    subject: title,
    onBeforeShare: onBeforeShare,
    shareFilesOverride: shareFiles,
    tempDirectoryResolver: tempDirectoryResolver,
  );
}

class VaultScreen extends StatefulWidget {
  final VaultTempShareCallback? shareTempFiles;
  final VaultTempDirectoryResolver? tempDirectoryResolver;
  final VaultPickImageCallback? pickImageOverride;
  final bool embedded;

  const VaultScreen({
    super.key,
    this.shareTempFiles,
    this.tempDirectoryResolver,
    this.pickImageOverride,
    this.embedded = false,
  });

  @override
  State<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends State<VaultScreen> {
  late final FamilyHubState _fallbackState = FamilyHubState();
  final ImagePicker _picker = ImagePicker();
  int _editFileSeq = 0;
  String? _selectedDocId;
  int _decryptGen = 0;
  String? _loadedDocKey;
  List<Uint8List> _decryptedPages = <Uint8List>[];
  bool _decryptLoading = false;
  bool _decryptFailed = false;
  bool _visitUnlocked = false;
  int _visitUnlockedEpoch = -1;
  AppSpace? _visitUnlockedSpace;

  bool _isVaultUnlocked(FamilyHubState state) =>
      state.isSecuritySessionUnlocked ||
      (state.appSettings.autoLockMinutes == 0 &&
          _visitUnlocked &&
          _visitUnlockedEpoch == state.securityLockEpoch &&
          _visitUnlockedSpace == state.activeSpace);

  FamilyHubState _resolveState(BuildContext context) {
    return FamilyHubScope.maybeOf(context) ?? _fallbackState;
  }

  @override
  void dispose() {
    _decryptGen++;
    _wipeDecryptedBuffers();
    super.dispose();
  }

  String _docContentKey(VaultDocument doc) =>
      '${doc.id}|${doc.encryptedFilePath ?? ''}|${doc.ivBase64 ?? ''}|${doc.pagePaths.join(',')}|${doc.pageIvs.join(',')}';

  void _wipePages(List<Uint8List> pages) {
    for (final b in pages) {
      b.fillRange(0, b.length, 0);
    }
  }

  void _wipeDecryptedBuffers() {
    _wipePages(_decryptedPages);
    _decryptedPages = <Uint8List>[];
    _loadedDocKey = null;
    _decryptLoading = false;
    _decryptFailed = false;
  }

  Future<({List<Uint8List> pages, bool decryptFailed})> _decryptDocumentPages(
    FamilyHubState state,
    VaultDocument item,
  ) async {
    final pages = <Uint8List>[];
    var decryptFailed = false;
    if (item.hasEncryptedAttachment) {
      try {
        final b = await state.cryptoService.decryptStoredFile(
          item.encryptedFilePath!,
          item.ivBase64!,
          docId: item.id,
        );
        if (b != null) pages.add(b);
      } catch (_) {
        decryptFailed = true;
      }
    }
    for (var i = 0; i < item.pagePaths.length && i < item.pageIvs.length; i++) {
      try {
        final b = await state.cryptoService.decryptStoredFile(
          item.pagePaths[i],
          item.pageIvs[i],
          docId: item.id,
        );
        if (b != null) pages.add(b);
      } catch (_) {
        decryptFailed = true;
      }
    }
    return (pages: pages, decryptFailed: decryptFailed);
  }

  Future<void> _performSplitDecrypt(
    FamilyHubState state,
    VaultDocument doc,
    String key,
    int gen,
  ) async {
    final result = await _decryptDocumentPages(state, doc);
    if (!mounted || gen != _decryptGen || _loadedDocKey != key) {
      _wipePages(result.pages);
      return;
    }
    setState(() {
      _wipePages(_decryptedPages);
      _decryptedPages = result.pages;
      _decryptLoading = false;
      _decryptFailed = result.decryptFailed;
    });
  }

  void _prepareSplitDoc(
    FamilyHubState state,
    VaultDocument? doc, {
    bool immediate = false,
  }) {
    if (doc == null) {
      if (_loadedDocKey != null || _decryptedPages.isNotEmpty || _decryptLoading) {
        _decryptGen++;
        _wipeDecryptedBuffers();
      }
      return;
    }
    final targetKey = _docContentKey(doc);
    if (targetKey == _loadedDocKey) return;
    _decryptGen++;
    _wipeDecryptedBuffers();
    _loadedDocKey = targetKey;
    final hasPages = doc.hasEncryptedAttachment || doc.pagePaths.isNotEmpty;
    if (!hasPages) return;
    _decryptLoading = true;
    final gen = _decryptGen;
    if (immediate) {
      _performSplitDecrypt(state, doc, targetKey, gen);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || gen != _decryptGen || _loadedDocKey != targetKey) {
          return;
        }
        _performSplitDecrypt(state, doc, targetKey, gen);
      });
    }
  }

  void _selectSplitDoc(FamilyHubState state, VaultDocument doc) {
    final targetKey = _docContentKey(doc);
    if (_selectedDocId == doc.id && _loadedDocKey == targetKey) return;
    state.logVaultAudit(appL10n.vaultAuditOpen(doc.title));
    setState(() {
      _selectedDocId = doc.id;
      _prepareSplitDoc(state, doc, immediate: true);
    });
  }

  Future<void> _unlockVault(FamilyHubState state) async {
    if (!PlatformCapabilities.canAccessVault) return;
    final ok = await verifySensitiveAccess(
      context,
      state,
      title: context.l10n.vaultUnlockTitle,
    );
    if (!mounted || !ok) return;
    setState(() {
      _visitUnlocked = true;
      _visitUnlockedEpoch = state.securityLockEpoch;
      _visitUnlockedSpace = state.activeSpace;
    });
    state.logVaultAudit(appL10n.vaultAuditUnlock);
    showHubSnackBar(context, context.l10n.vaultUnlocked);
  }

  Future<void> _showDocumentEditorDialog(
    FamilyHubState state, {
    VaultDocument? existing,
  }) async {
    if (!PlatformCapabilities.canAccessVault) return;
    final targetSpace = existing == null
        ? state.activeSpace
        : ownerCodeToSpace(existing.spaceOwner);
    if (!state.canEditVault(targetSpace)) return;
    // Két đang lưu lên máy chủ: đủ số giấy tờ hoặc hết dung lượng thì báo trước.
    if (existing == null &&
        (CloudScope.maybeOf(context)?.vaultSync?.isSyncEnabled ?? false)) {
      final fid = state.cloudFamilyId;
      if (await stopIfOverLimit(
              context, (l) => l.checkVaultDoc(familyId: fid)) ||
          !mounted) {
        return;
      }
    }
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final noteCtrl = TextEditingController(text: existing?.note ?? '');
    String spaceOwner =
        existing?.spaceOwner ?? spaceToOwnerCode(state.activeSpace);
    // Clan papers stay in the clan; family and personal papers move only
    // between those two.
    final isClan = spaceOwner == 'CLAN';
    String? docType = existing?.type;
    final pickedImages = <XFile>[];
    var clearPhotos = false;
    final numberCtrl = TextEditingController(text: existing?.docNumber ?? '');
    List<String> ownerIds = const [];
    String ownerName = existing?.ownerName ?? '';
    DateTime? expiry = existing == null
        ? null
        : parseDdMmYyyy(existing.expiryDate);
    String expiryText() => expiry == null
        ? ''
        : formatDdMmYyyy(expiry!);

    await openFullScreenForm(
      context: context,
      title: existing == null
          ? context.l10n.vaultAddDocTitle
          : context.l10n.vaultEditDocTitle,
      saveLabel: context.l10n.vaultSaveSecure,
      accentColor: AppTheme.accentIndigo,
      deleteLabel: context.l10n.vaultDeleteDocForeverButton,
      onDelete: existing == null
          ? null
          : () => state.removeVaultDocument(existing.id),
      onSave: (pageCtx, setFormState) async {
        if (titleCtrl.text.trim().isEmpty || docType == null) {
          showHubSnackBar(pageCtx, pageCtx.l10n.vaultNeedNameAndType);
          return false;
        }
        final now = hubNow();
        final d =
            formatDdMmYyyy(now);
        final docId = existing?.id ?? 'v_${now.millisecondsSinceEpoch}';

        String? encPath = clearPhotos ? null : existing?.encryptedFilePath;
        String? ivBase64 = clearPhotos ? null : existing?.ivBase64;
        final pagePaths = [if (!clearPhotos) ...?existing?.pagePaths];
        final pageIvs = [if (!clearPhotos) ...?existing?.pageIvs];
        final oldPathsToDelete = <String>[
          if (clearPhotos && existing != null) ...[
            if (existing.encryptedFilePath != null &&
                existing.encryptedFilePath!.isNotEmpty)
              existing.encryptedFilePath!,
            ...existing.pagePaths.where((p) => p.isNotEmpty),
          ],
        ];
        final newlyCreatedPaths = <String>[];
        var totalKb = 0;
        if (pickedImages.isNotEmpty) {
          try {
            for (var i = 0; i < pickedImages.length; i++) {
              // First photo is the cover; the rest are extra pages.
              // When editing an existing document, always allocate a fresh fileId
              // so encrypting new pages never overwrites old files before save finishes.
              final fileId = (encPath == null && existing == null)
                  ? docId
                  : '${docId}_p${now.microsecondsSinceEpoch}_${_editFileSeq++}_$i';
              final plainBytes = await pickedImages[i].readAsBytes();
              final encRes = await state.cryptoService.encryptBytesAndStore(
                plainBytes,
                fileId,
                docId: docId,
                autoProvisionDek: true,
              );
              newlyCreatedPaths.add(encRes.encryptedFilePath);
              totalKb += (encRes.plainSizeBytes / 1024).round();
              if (encPath == null) {
                encPath = encRes.encryptedFilePath;
                ivBase64 = encRes.ivBase64;
              } else {
                pagePaths.add(encRes.encryptedFilePath);
                pageIvs.add(encRes.ivBase64);
              }
            }
          } catch (_) {
            for (final createdPath in newlyCreatedPaths) {
              try {
                await state.cryptoService.deleteStoredFile(createdPath);
              } catch (_) {}
            }
            if (pageCtx.mounted) {
              showHubSnackBar(
                pageCtx,
                pageCtx.l10n.vaultPhotoEncryptFailed,
              );
            }
            return false;
          }
        }
        final pages = (encPath == null ? 0 : 1) + pagePaths.length;
        // Saved as shown text, in the language in use when saving.
        final t = pageCtx.l10n;
        final sizeText = totalKb >= 1024
            ? '${(totalKb / 1024).toStringAsFixed(1)} MB'
            : '$totalKb KB';
        String sizeLabel = pages == 0
            ? t.vaultSizeNoPhotos
            : (pickedImages.isEmpty && !clearPhotos
                ? (existing?.encryptedSize ?? t.vaultSizePages(pages))
                : (totalKb > 0
                    ? t.vaultSizePagesWithSize(pages, sizeText)
                    : t.vaultSizePages(pages)));

        if (existing == null) {
          state.addVaultDocument(VaultDocument(
            id: docId,
            title: titleCtrl.text.trim(),
            type: docType!,
            encryptedSize: sizeLabel,
            updatedAt: d,
            spaceOwner: spaceOwner,
            note: noteCtrl.text.trim(),
            encryptedFilePath: encPath,
            ivBase64: ivBase64,
            expiryDate: expiryText(),
            ownerName: ownerName,
            docNumber: numberCtrl.text.trim(),
            pagePaths: pagePaths,
            pageIvs: pageIvs,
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
            expiryDate: expiryText(),
            ownerName: ownerName,
            docNumber: numberCtrl.text.trim(),
            pagePaths: pagePaths,
            pageIvs: pageIvs,
            clearPhotos: encPath == null,
          ));
        }
        for (final oldPath in oldPathsToDelete) {
          if (oldPath == encPath || pagePaths.contains(oldPath)) continue;
          try {
            await state.cryptoService.deleteStoredFile(oldPath);
          } catch (_) {}
        }
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: pageCtx.l10n.vaultDocInfo,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: InputDecoration(
                labelText: pageCtx.l10n.vaultDocName,
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubSelectField<String>(
              label: pageCtx.l10n.vaultDocType,
              sheetTitle: pageCtx.l10n.vaultPickDocType,
              placeholder: pageCtx.l10n.vaultPickType,
              value: docType,
              options: isClan
                  ? [
                      HubSelectOption(
                        value: 'Sắc phong', // l10n-ignore: saved value
                        label: pageCtx.l10n.vaultTypeSacPhong,
                        icon: Icons.workspace_premium_outlined,
                        color: AppTheme.primaryAmber,
                      ),
                      HubSelectOption(
                        value: 'Gia phả cổ', // l10n-ignore: saved value
                        label: pageCtx.l10n.vaultTypeOldGenealogy,
                        icon: Icons.menu_book_outlined,
                        color: AppTheme.primaryAmberDark,
                      ),
                      HubSelectOption(
                        value: 'Đất từ đường', // l10n-ignore: saved value
                        label: pageCtx.l10n.vaultOptAncestralLand,
                        icon: Icons.home_work_outlined,
                        color: AppTheme.loveRose,
                      ),
                      HubSelectOption(
                        value: 'Biên bản họp họ', // l10n-ignore: saved value
                        label: pageCtx.l10n.vaultTypeClanMinutes,
                        icon: Icons.groups_outlined,
                        color: AppTheme.accentIndigo,
                      ),
                      HubSelectOption(
                        value: 'Ảnh tư liệu', // l10n-ignore: saved value
                        label: pageCtx.l10n.vaultTypeArchivePhotos,
                        icon: Icons.photo_library_outlined,
                        color: AppTheme.primaryEmerald,
                      ),
                      HubSelectOption(
                        value: 'Khác', // l10n-ignore: saved value
                        label: pageCtx.l10n.vaultOptOtherRecords,
                        icon: Icons.description_outlined,
                        color: AppTheme.inkMuted,
                      ),
                    ]
                  : [
                HubSelectOption(
                  value: 'CCCD',
                  label: pageCtx.l10n.vaultOptIdCard,
                  subtitle: pageCtx.l10n.vaultOptIdCardHint,
                  icon: Icons.badge_outlined,
                  color: const Color(0xFF2563EB),
                ),
                HubSelectOption(
                  value: 'Hộ chiếu', // l10n-ignore: saved value
                  label: pageCtx.l10n.vaultTypePassport,
                  icon: Icons.flight_takeoff_rounded,
                  color: const Color(0xFF2563EB),
                ),
                HubSelectOption(
                  value: 'Bằng lái', // l10n-ignore: saved value
                  label: pageCtx.l10n.vaultOptLicense,
                  icon: Icons.badge_outlined,
                  color: AppTheme.primaryAmber,
                ),
                HubSelectOption(
                  value: 'Bảo hiểm', // l10n-ignore: saved value
                  label: pageCtx.l10n.vaultOptInsurance,
                  icon: Icons.health_and_safety_outlined,
                  color: AppTheme.primaryEmerald,
                ),
                HubSelectOption(
                  value: 'Hợp đồng thuê nhà', // l10n-ignore: saved value
                  label: pageCtx.l10n.vaultTypeLease,
                  icon: Icons.key_outlined,
                  color: AppTheme.loveRose,
                ),
                HubSelectOption(
                  value: 'Sổ Đỏ', // l10n-ignore: saved value
                  label: pageCtx.l10n.vaultOptLandTitle,
                  subtitle: pageCtx.l10n.vaultOptLandTitleHint,
                  icon: Icons.home_work_outlined,
                  color: AppTheme.loveRose,
                ),
                HubSelectOption(
                  value: 'BHYT',
                  label: pageCtx.l10n.vaultOptHealth,
                  subtitle: pageCtx.l10n.vaultOptHealthHint,
                  icon: Icons.medical_information_outlined,
                  color: AppTheme.primaryEmerald,
                ),
                HubSelectOption(
                  value: 'Giấy tờ xe', // l10n-ignore: saved value
                  label: pageCtx.l10n.vaultOptVehicle,
                  subtitle: pageCtx.l10n.vaultOptVehicleHint,
                  icon: Icons.directions_car_outlined,
                  color: AppTheme.primaryAmber,
                ),
                HubSelectOption(
                  value: 'Khác', // l10n-ignore: saved value
                  label: pageCtx.l10n.vaultOptImportant,
                  icon: Icons.description_outlined,
                  color: AppTheme.inkMuted,
                ),
                    ],
              onChanged: (v) {
                if (v != null) setFormState(() => docType = v);
              },
            ),
            const SizedBox(height: HubSpacing.sm),
            if (!isClan) ...[
              HubMemberPicker(
                state: state,
                space: AppSpace.family,
                label: pageCtx.l10n.vaultWhoseDoc,
                includeClanRelatives: false,
                allowClear: true,
                selectedIds: ownerIds,
                fallbackSelectedText: ownerName,
                onSelected: (picked) => setFormState(() {
                  ownerIds = picked.map((c) => c.id).toList();
                  ownerName = picked.isEmpty ? '' : picked.first.name;
                }),
              ),
              const SizedBox(height: HubSpacing.sm),
              TextField(
                controller: numberCtrl,
                decoration: InputDecoration(
                  labelText: pageCtx.l10n.vaultDocNumberOptional,
                  helperText: pageCtx.l10n.vaultDocNumberHelper,
                ),
              ),
              const SizedBox(height: HubSpacing.sm),
            ],
            HubDatePickerField(
              label: pageCtx.l10n.vaultExpiryDate,
              placeholder: pageCtx.l10n.vaultNoExpiry,
              value: expiryText(),
              allowClear: true,
              firstDate: DateTime(hubNow().year - 5),
              lastDate: DateTime(hubNow().year + 30),
              onChanged: (v) => setFormState(() => expiry = parseDdMmYyyy(v)),
            ),
            if (expiry != null)
              Padding(
                padding: const EdgeInsets.only(top: HubSpacing.xxs),
                child: Text(pageCtx.l10n.vaultExpiryReminder,
                    style: HubText.caption(pageCtx)),
              ),
            const SizedBox(height: HubSpacing.sm),
            if (!isClan && state.canEditVault(AppSpace.family))
            HubChoiceChips<String>(
              label: pageCtx.l10n.vaultStorageSpace,
              value: spaceOwner,
              options: [
                HubSelectOption(
                  value: 'PERSONAL',
                  label: pageCtx.l10n.commonPersonal,
                  icon: Icons.person_rounded,
                  color: AppTheme.accentIndigo,
                ),
                HubSelectOption(
                  value: 'FAMILY',
                  label: pageCtx.l10n.commonFamily,
                  icon: Icons.home_rounded,
                  color: AppTheme.primaryEmerald,
                ),
              ],
              onChanged: (v) => setFormState(() => spaceOwner = v),
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: pageCtx.l10n.vaultNoteSection,
          children: [
            TextField(
              controller: noteCtrl,
              minLines: 4,
              maxLines: 8,
              decoration: InputDecoration(
                labelText: pageCtx.l10n.vaultNoteHint,
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: pageCtx.l10n.vaultPhotosSection,
          children: [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: hubButtonLabel(pageCtx.l10n.vaultPickFromDevice),
                    onPressed: () async {
                      try {
                        final xfile = await (widget.pickImageOverride
                                ?.call(ImageSource.gallery) ??
                            _picker.pickImage(
                              source: ImageSource.gallery,
                              imageQuality: 85,
                            ));
                        if (xfile != null) {
                          setFormState(() => pickedImages.add(xfile));
                        }
                      } catch (_) {}
                    },
                  ),
                ),
                const SizedBox(width: HubSpacing.xs),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    icon: const Icon(Icons.camera_alt_outlined, size: 18),
                    label: hubButtonLabel(pageCtx.l10n.vaultTakePhoto),
                    onPressed: () async {
                      try {
                        final xfile = await (widget.pickImageOverride
                                ?.call(ImageSource.camera) ??
                            _picker.pickImage(
                              source: ImageSource.camera,
                              imageQuality: 85,
                            ));
                        if (xfile != null) {
                          setFormState(() => pickedImages.add(xfile));
                        }
                      } catch (_) {}
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: HubSpacing.xs),
            Builder(builder: (_) {
              final l10n = pageCtx.l10n;
              final had = existing != null && !clearPhotos
                  ? existing.pageCount
                  : 0;
              final added = pickedImages.length;
              final String status;
              if (clearPhotos) {
                status = added > 0
                    ? l10n.vaultPhotosClearAndNew(added)
                    : l10n.vaultPhotosClear;
              } else if (had > 0 && added > 0) {
                status = l10n.vaultPhotosExistingAndNew(had, added);
              } else if (had > 0) {
                status = l10n.vaultPhotosExisting(had);
              } else if (added > 0) {
                status = l10n.vaultPhotosNew(added);
              } else {
                status = l10n.vaultPhotosHint;
              }
              return Text(status, style: HubText.caption(pageCtx));
            }),
            if (existing != null && existing.pageCount > 0 && !clearPhotos)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setFormState(() => clearPhotos = true),
                  child: Text(pageCtx.l10n.vaultRetakePhotos),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _showDocumentDetailSheet(
    FamilyHubState state,
    VaultDocument item,
  ) async {
    if (!PlatformCapabilities.canAccessVault) return;
    state.logVaultAudit(appL10n.vaultAuditOpen(item.title));
    final result = await _decryptDocumentPages(state, item);
    final pages = result.pages;
    if (!mounted) {
      _wipePages(pages);
      return;
    }
    if (result.decryptFailed) {
      showHubSnackBar(context, context.l10n.vaultDecryptSomeFailed);
    }

    final openLockEpoch = state.securityLockEpoch;
    final openedWithVisit = !state.isSecuritySessionUnlocked &&
        state.appSettings.autoLockMinutes == 0 &&
        _visitUnlocked &&
        _visitUnlockedEpoch == openLockEpoch;
    var poppedForLock = false;
    showHubAdaptiveSheet<void>(
      context: context,
      builder: (ctx) => AnimatedBuilder(
        animation: state,
        builder: (ctx, _) {
          final canAccess = state.canAccessSharedVault(
            ownerCodeToSpace(item.spaceOwner),
          );
          final unlocked = state.securityLockEpoch == openLockEpoch &&
              (state.isSecuritySessionUnlocked ||
                  (openedWithVisit &&
                      state.appSettings.autoLockMinutes == 0 &&
                      _visitUnlocked &&
                      _visitUnlockedEpoch == openLockEpoch));
          if (!unlocked || !canAccess) {
            if (!poppedForLock) {
              poppedForLock = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (ctx.mounted) Navigator.of(ctx).maybePop();
              });
            }
            return const SizedBox.shrink();
          }
          final isDialog = ctx.hubUsesDialogOverlay;
          return SafeArea(
          top: !isDialog,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              HubSpacing.lg,
              HubSpacing.md,
              HubSpacing.lg,
              HubSpacing.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!isDialog) ...[
                  const HubSheetHandle(),
                  const SizedBox(height: HubSpacing.md),
                ],
                Row(
                  children: [
                    SoftIconBadge(
                      icon: Icons.description_rounded,
                      color: _docColor(item.type),
                      size: 46,
                    ),
                    const SizedBox(width: HubSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            style: const TextStyle(
                              fontSize: HubFontSize.title,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: HubSpacing.xxs),
                          Text(
                            [
                              vaultDocTypeLabel(item.type, ctx.l10n),
                              if (item.ownerName.isNotEmpty) item.ownerName,
                              if (item.expiryDate.isNotEmpty)
                                ctx.l10n.vaultExpiresShort(item.expiryDate),
                              item.encryptedSize,
                            ].join(' • '),
                            style: const TextStyle(
                              fontSize: HubFontSize.caption,
                              color: AppTheme.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isDialog)
                      IconButton(
                        tooltip: ctx.l10n.commonClose,
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                  ],
                ),
                const SizedBox(height: HubSpacing.sm),
                StatusPill(
                  label: item.spaceOwner == 'PERSONAL'
                      ? ctx.l10n.vaultSpacePersonal
                      : (item.spaceOwner == 'CLAN'
                          ? ctx.l10n.vaultSpaceClan
                          : ctx.l10n.vaultSpaceFamily),
                  backgroundColor: HubColors.success(ctx).tint,
                  textColor: HubColors.success(ctx).onTint,
                ),
                if (item.note.isNotEmpty) ...[
                  const SizedBox(height: HubSpacing.sm),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(HubSpacing.md),
                    decoration: BoxDecoration(
                      color: AppTheme.subtleBg(ctx),
                      borderRadius: HubRadius.smAll,
                    ),
                    child: Text(
                      item.note,
                      style: const TextStyle(fontSize: HubFontSize.small, height: 1.5),
                    ),
                  ),
                ],
                if (item.ownerName.isNotEmpty ||
                    item.docNumber.isNotEmpty ||
                    item.expiryDate.isNotEmpty) ...[
                  const SizedBox(height: HubSpacing.sm),
                  if (item.ownerName.isNotEmpty)
                    Text(
                      context.l10n.vaultOwnerLine(item.ownerName),
                      style: const TextStyle(fontSize: HubFontSize.small),
                    ),
                  if (item.expiryDate.isNotEmpty)
                    Text(
                      context.l10n.vaultExpiryLine(item.expiryDate),
                      style: const TextStyle(fontSize: HubFontSize.small),
                    ),
                  if (item.docNumber.isNotEmpty)
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            context.l10n.vaultNumberLine(item.maskedNumber),
                            style: const TextStyle(
                              fontSize: HubFontSize.small,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          label: Text(context.l10n.vaultCopyNumber),
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(text: item.docNumber),
                            );
                            state.logVaultAudit(appL10n.vaultAuditCopyNumber(item.title));
                            if (ctx.mounted) {
                              showHubSnackBar(ctx, ctx.l10n.vaultNumberCopied);
                            }
                          },
                        ),
                      ],
                    ),
                ],
                if (pages.isNotEmpty) ...[
                  const SizedBox(height: HubSpacing.sm),
                  Text(
                    pages.length == 1
                        ? ctx.l10n.vaultPhotoTitle
                        : ctx.l10n.vaultPhotosTitlePages(pages.length),
                    style: const TextStyle(
                      fontSize: HubFontSize.caption,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primaryEmeraldDark,
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xs),
                  SizedBox(
                    height: 220,
                    child: PageView(
                      children: [
                        for (final b in pages)
                          Padding(
                            padding: const EdgeInsets.only(right: HubSpacing.xs),
                            child: ClipRRect(
                              borderRadius: HubRadius.smAll,
                              child: Image.memory(b, fit: BoxFit.contain),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xs),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.ios_share_rounded, size: 18),
                      label: hubButtonLabel(context.l10n.vaultSharePhotos),
                      onPressed: () async {
                        final ok = await confirmDeleteDialog(
                          ctx,
                          title: ctx.l10n.vaultSharePhotosQ,
                          message: ctx.l10n.vaultShareWarning,
                          confirmLabel: ctx.l10n.commonSend,
                        );
                        if (!ok) return;
                        final sharePages = [
                          for (final p in pages) Uint8List.fromList(p),
                        ];
                        try {
                          await shareVaultPagesWithTempCleanup(
                            docId: item.id,
                            title: item.title,
                            pages: sharePages,
                            onBeforeShare: () =>
                                state.logVaultAudit(appL10n.vaultAuditSendPhoto(item.title)),
                            shareFiles: widget.shareTempFiles,
                            tempDirectoryResolver: widget.tempDirectoryResolver,
                          );
                        } finally {
                          _wipePages(sharePages);
                        }
                      },
                    ),
                  ),
                ],
                if (state.canEditVault(ownerCodeToSpace(item.spaceOwner))) ...[
                  const SizedBox(height: HubSpacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: hubButtonLabel(ctx.l10n.vaultEditAttach),
                          onPressed: () {
                            Navigator.pop(ctx);
                            _showDocumentEditorDialog(state, existing: item);
                          },
                        ),
                      ),
                      const SizedBox(width: HubSpacing.xs),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: hubDangerOutlinedStyle(ctx),
                          icon: const Icon(Icons.delete_outline_rounded, size: 18),
                          label: hubButtonLabel(ctx.l10n.vaultDeleteForever),
                          onPressed: () async {
                            final ok = await confirmDeleteDialog(
                              ctx,
                              title: ctx.l10n.vaultDeleteDocQ,
                              message: ctx.l10n.vaultDeleteDocMsg(item.title),
                              confirmLabel: ctx.l10n.vaultDeleteForever,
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
              ],
            ),
          ),
        );
        },
      ),
    ).whenComplete(() => _wipePages(pages));
  }

  void _showAuditLogSheet(FamilyHubState state) {
    showHubAdaptiveSheet<void>(
      context: context,
      builder: (ctx) {
        final isDialog = ctx.hubUsesDialogOverlay;
        return SafeArea(
          top: !isDialog,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              20,
              HubSpacing.md,
              20,
              HubSpacing.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!isDialog) ...[
                  const HubSheetHandle(),
                  const SizedBox(height: HubSpacing.md),
                ],
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        ctx.l10n.vaultAuditTitle,
                        style: const TextStyle(
                          fontSize: HubFontSize.title,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (isDialog)
                      IconButton(
                        tooltip: ctx.l10n.commonClose,
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                  ],
                ),
                const SizedBox(height: HubSpacing.sm),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: state.vaultAuditLogs.length,
                    separatorBuilder: (_, __) =>
                        Divider(height: 14, color: AppTheme.divider(ctx)),
                    itemBuilder: (logCtx, idx) {
                      final log = state.vaultAuditLogs[idx];
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          StatusPill(
                            label: log.timestamp,
                            backgroundColor: AppTheme.surfaceSecondary(logCtx),
                            textColor: AppTheme.inkSecondaryOf(logCtx),
                            fontSize: HubFontSize.caption,
                          ),
                          const SizedBox(width: HubSpacing.xs),
                          Expanded(
                            child: Text(
                              log.action,
                              style: TextStyle(
                                fontSize: HubFontSize.small,
                                color: AppTheme.ink(logCtx),
                              ),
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
        );
      },
    );
  }

  Future<void> _showBreakGlassDialog(FamilyHubState state) async {
    if (!PlatformCapabilities.canAccessVault) return;
    if (!state.canManageVaultBreakGlass(AppSpace.family)) {
      showHubSnackBar(context, context.l10n.vaultBreakGlassAdminOnly);
      return;
    }
    if (!state.isSecuritySessionUnlocked) {
      final ok = await verifySensitiveAccess(
        context,
        state,
        title: context.l10n.vaultBreakGlassConfirm,
        forcePrompt: true,
      );
      if (!mounted || !ok) return;
    }

    final current = state.emergencyGrant;
    List<String> delegateIds = HubMemberPicker.resolveInitialIds(
      state,
      AppSpace.family,
      legacyName: current.grantedToName,
    );
    String delegatePersonId = current.grantedToPersonId;
    String delegateName = current.grantedToName;
    String delegateRelation = current.grantedToRelation;
    int selectedHours = 24;
    bool active = current.active;

    String resolveDelegatePersonId(String candidateId) {
      if (candidateId.startsWith('gen_')) return candidateId.substring(4);
      final m = state.spaceSettings(AppSpace.family)
          .members
          .where((m) => m.id == candidateId)
          .firstOrNull;
      return m?.effectivePersonId ?? candidateId;
    }

    if (delegatePersonId.isEmpty && delegateIds.isNotEmpty) {
      delegatePersonId = resolveDelegatePersonId(delegateIds.first);
    }

    await openFullScreenForm(
      context: context,
      title: context.l10n.vaultBreakGlassTitle,
      saveLabel: context.l10n.commonUpdate,
      accentColor: AppTheme.loveRose,
      onSave: (pageCtx, setFormState) {
        final ok = state.configureEmergencyBreakGlass(
          grantedToPersonId: delegatePersonId,
          grantedToName: delegateName.trim().isNotEmpty
              ? delegateName.trim()
              : current.grantedToName,
          grantedToRelation: delegateRelation.trim().isNotEmpty
              ? delegateRelation.trim()
              : current.grantedToRelation,
          active: active,
          duration: Duration(hours: selectedHours),
        );
        if (!ok) {
          showHubSnackBar(pageCtx, pageCtx.l10n.vaultBreakGlassAdminOnly);
        }
        return ok;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: pageCtx.l10n.vaultTrustedRelative,
          children: [
            Text(
              pageCtx.l10n.vaultBreakGlassDesc,
              style: TextStyle(
                fontSize: HubFontSize.small,
                height: 1.45,
                color: AppTheme.muted(pageCtx),
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubMemberPicker(
              state: state,
              space: AppSpace.family,
              label: pageCtx.l10n.vaultDelegate,
              selectedIds: delegateIds,
              fallbackSelectedText: delegateName,
              onSelected: (picked) {
                setFormState(() {
                  delegateIds = picked.map((c) => c.id).toList();
                  if (picked.isNotEmpty) {
                    delegatePersonId = resolveDelegatePersonId(picked.first.id);
                    delegateName = picked.first.name;
                    delegateRelation =
                        picked.first.relation.split(' • ').first;
                  }
                });
              },
            ),
            const SizedBox(height: HubSpacing.sm),
            HubRelationPicker(
              space: AppSpace.family,
              initialValue: delegateRelation,
              labelText: pageCtx.l10n.commonRelationship,
              onChanged: (v) => delegateRelation = v,
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: pageCtx.l10n.vaultDuration,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                pageCtx.l10n.vaultActivateEmergency,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              value: active,
              onChanged: (v) => setFormState(() => active = v),
            ),
            if (active) ...[
              const SizedBox(height: HubSpacing.xs),
              HubChoiceChips<int>(
                label: pageCtx.l10n.vaultValidFor,
                value: selectedHours,
                options: [
                  HubSelectOption(
                    value: 1,
                    label: pageCtx.l10n.commonHoursCount(1),
                  ),
                  HubSelectOption(
                    value: 24,
                    label: pageCtx.l10n.commonHoursCount(24),
                  ),
                  HubSelectOption(
                    value: 72,
                    label: pageCtx.l10n.vault72Hours,
                  ),
                ],
                onChanged: (v) => setFormState(() => selectedHours = v),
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
      case 'Sổ Đỏ': // l10n-ignore: saved value
        return AppTheme.loveRose;
      case 'BHYT':
        return AppTheme.primaryEmerald;
      default:
        return AppTheme.primaryAmber;
    }
  }

  Widget _buildSplitDetailCard(
    BuildContext context,
    FamilyHubState state,
    VaultDocument item,
  ) {
    final t = context.l10n;
    final spaceLabel = item.spaceOwner == 'PERSONAL'
        ? t.vaultSpacePersonal
        : (item.spaceOwner == 'CLAN' ? t.vaultSpaceClan : t.vaultSpaceFamily);
    final hasAnyEncryptedPhoto =
        item.hasEncryptedAttachment || item.pagePaths.isNotEmpty;

    return SoftSurfaceCard(
      padding: const EdgeInsets.all(HubSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SoftIconBadge(
                icon: Icons.description_rounded,
                color: _docColor(item.type),
                size: 46,
              ),
              const SizedBox(width: HubSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: const TextStyle(
                        fontSize: HubFontSize.title,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: HubSpacing.xxs),
                    Text(
                      [
                        vaultDocTypeLabel(item.type, context.l10n),
                        if (item.ownerName.isNotEmpty) item.ownerName,
                        if (item.expiryDate.isNotEmpty)
                          context.l10n.vaultExpiresShort(item.expiryDate),
                        item.encryptedSize,
                      ].join(' • '),
                      style: const TextStyle(
                        fontSize: HubFontSize.caption,
                        color: AppTheme.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: HubSpacing.sm),
          StatusPill(
            label: spaceLabel,
            backgroundColor: HubColors.success(context).tint,
            textColor: HubColors.success(context).onTint,
          ),
          if (item.note.isNotEmpty) ...[
            const SizedBox(height: HubSpacing.sm),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(HubSpacing.md),
              decoration: BoxDecoration(
                color: AppTheme.subtleBg(context),
                borderRadius: HubRadius.smAll,
              ),
              child: Text(
                item.note,
                style: const TextStyle(fontSize: HubFontSize.small, height: 1.5),
              ),
            ),
          ],
          if (item.ownerName.isNotEmpty ||
              item.docNumber.isNotEmpty ||
              item.expiryDate.isNotEmpty) ...[
            const SizedBox(height: HubSpacing.sm),
            if (item.ownerName.isNotEmpty)
              Text(
                context.l10n.vaultOwnerLine(item.ownerName),
                style: const TextStyle(fontSize: HubFontSize.small),
              ),
            if (item.expiryDate.isNotEmpty)
              Text(
                context.l10n.vaultExpiryLine(item.expiryDate),
                style: const TextStyle(fontSize: HubFontSize.small),
              ),
            if (item.docNumber.isNotEmpty)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.l10n.vaultNumberLine(item.maskedNumber),
                      style: const TextStyle(
                        fontSize: HubFontSize.small,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: Text(context.l10n.vaultCopyNumber),
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: item.docNumber),
                      );
                      state.logVaultAudit(appL10n.vaultAuditCopyNumber(item.title));
                      if (mounted) {
                        showHubSnackBar(
                          this.context,
                          this.context.l10n.vaultNumberCopied,
                        );
                      }
                    },
                  ),
                ],
              ),
          ],
          if (hasAnyEncryptedPhoto) ...[
            const SizedBox(height: HubSpacing.md),
            if (_decryptLoading)
              Container(
                height: 360,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: AppTheme.subtleBg(context),
                  borderRadius: HubRadius.smAll,
                ),
                child: const Center(child: CircularProgressIndicator()),
              )
            else ...[
              if (_decryptedPages.isNotEmpty) ...[
                Text(
                  _decryptedPages.length == 1
                      ? t.vaultPhotoTitle
                      : t.vaultPhotosTitlePages(_decryptedPages.length),
                  style: const TextStyle(
                    fontSize: HubFontSize.caption,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primaryEmeraldDark,
                  ),
                ),
                const SizedBox(height: HubSpacing.xs),
                SizedBox(
                  height: 360,
                  child: PageView(
                    key: ValueKey('pages_$_loadedDocKey'),
                    children: [
                      for (final b in _decryptedPages)
                        Padding(
                          padding: const EdgeInsets.only(right: HubSpacing.xs),
                          child: ClipRRect(
                            borderRadius: HubRadius.smAll,
                            child: Image.memory(b, fit: BoxFit.contain),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: HubSpacing.xs),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.ios_share_rounded, size: 18),
                    label: hubButtonLabel(context.l10n.vaultSharePhotos),
                    onPressed: () async {
                      final genAtTap = _decryptGen;
                      final ok = await confirmDeleteDialog(
                        context,
                        title: t.vaultSharePhotosQ,
                        message: t.vaultShareWarning,
                        confirmLabel: t.commonSend,
                      );
                      if (!ok ||
                          !mounted ||
                          genAtTap != _decryptGen ||
                          _decryptedPages.isEmpty) {
                        return;
                      }
                      final pagesSnapshot = [
                        for (final b in _decryptedPages) Uint8List.fromList(b),
                      ];
                      try {
                        await shareVaultPagesWithTempCleanup(
                          docId: item.id,
                          title: item.title,
                          pages: pagesSnapshot,
                          onBeforeShare: () =>
                              state.logVaultAudit(appL10n.vaultAuditSendPhoto(item.title)),
                          shareFiles: widget.shareTempFiles,
                          tempDirectoryResolver: widget.tempDirectoryResolver,
                        );
                      } finally {
                        _wipePages(pagesSnapshot);
                      }
                    },
                  ),
                ),
              ],
              if (_decryptFailed) ...[
                const SizedBox(height: HubSpacing.xs),
                Text(
                  t.vaultDecryptSomeFailed,
                  style: TextStyle(
                    fontSize: HubFontSize.caption,
                    color: HubColors.danger(context).fg,
                  ),
                ),
              ],
            ],
          ],
          if (state.canEditVault(ownerCodeToSpace(item.spaceOwner))) ...[
            const SizedBox(height: HubSpacing.md),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: hubButtonLabel(t.commonEdit),
                    onPressed: () =>
                        _showDocumentEditorDialog(state, existing: item),
                  ),
                ),
                const SizedBox(width: HubSpacing.xs),
                Expanded(
                  child: OutlinedButton.icon(
                    style: hubDangerOutlinedStyle(context),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: hubButtonLabel(t.commonDelete),
                    onPressed: () async {
                      final ok = await confirmDeleteDialog(
                        context,
                        title: t.vaultDeleteDocQ,
                        message: t.vaultDeleteDocMsg(item.title),
                        confirmLabel: t.vaultDeleteForever,
                      );
                      if (!ok || !mounted) return;
                      _decryptGen++;
                      _wipeDecryptedBuffers();
                      await state.removeVaultDocument(item.id);
                    },
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildUnlockedListChildren(
    BuildContext context,
    FamilyHubState state, {
    required List<VaultDocument> docs,
    required bool isFamilyVault,
    required bool grantValid,
    required EmergencyBreakGlassGrant grant,
    required bool canManageBreakGlass,
    required bool canEditVault,
    required bool isSplit,
    VaultDocument? selectedDoc,
  }) =>
      [
        const ExpiringDocsSection(),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // Expanded: máy hẹp hoặc chữ to thì tiêu đề rút gọn, nút giữ nguyên.
            Expanded(
              child: Text(
                context.l10n.vaultDocsHeader(docs.length),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: HubFontSize.title,
                  letterSpacing: -0.3,
                  color: AppTheme.ink(context),
                ),
              ),
            ),
            Row(
              children: [
                IconButton.filledTonal(
                  icon: const Icon(Icons.history_rounded, size: 20),
                  tooltip: context.l10n.vaultAccessHistory,
                  onPressed: () => _showAuditLogSheet(state),
                ),
                if (canEditVault) ...[
                  const SizedBox(width: HubSpacing.xxs),
                  IconButton.filledTonal(
                    icon: const Icon(Icons.add_rounded),
                    tooltip: context.l10n.vaultAddDocAndPhoto,
                    onPressed: () => _showDocumentEditorDialog(state),
                  ),
                ],
                const SizedBox(width: HubSpacing.xxs),
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 40),
                    padding: const EdgeInsets.symmetric(horizontal: HubSpacing.sm),
                  ),
                  icon: const Icon(Icons.lock_rounded, size: 16),
                  label: Text(context.l10n.commonLock),
                  onPressed: () {
                    HubHaptics.light();
                    _decryptGen++;
                    _wipeDecryptedBuffers();
                    state.logVaultAudit(appL10n.vaultAuditLock);
                    state.lockSecurityNow();
                  },
                ),
              ],
            ),
          ],
        ),
        if (isFamilyVault) ...[
          const SizedBox(height: HubSpacing.sm),
          SoftSurfaceCard(
            padding: const EdgeInsets.all(HubSpacing.md),
            onTap: canManageBreakGlass
                ? () => _showBreakGlassDialog(state)
                : null,
            child: Row(
              children: [
                SoftIconBadge(
                  icon: Icons.health_and_safety_rounded,
                  color: grantValid
                      ? AppTheme.primaryAmber
                      : AppTheme.muted(context),
                ),
                const SizedBox(width: HubSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.l10n.vaultEmergencyAccess,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: HubFontSize.small,
                          color: AppTheme.ink(context),
                        ),
                      ),
                      Text(
                        grantValid
                            ? context.l10n.vaultGrantedTemp(grant.grantedToName)
                            : (canManageBreakGlass
                                ? context.l10n.vaultOff
                                : context.l10n.vaultAdminOnlySetup),
                        style: TextStyle(
                          fontSize: HubFontSize.caption,
                          color: AppTheme.muted(context),
                        ),
                      ),
                    ],
                  ),
                ),
                if (canManageBreakGlass)
                  Icon(
                    Icons.chevron_right_rounded,
                    color: AppTheme.muted(context),
                  )
                else
                  StatusPill(
                    label: grantValid
                        ? context.l10n.vaultOn
                        : context.l10n.roleAdmin,
                    backgroundColor: AppTheme.surfaceSecondary(context),
                    textColor: AppTheme.ink(context),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: HubSpacing.sm),
        VaultCloudSyncCard(
          state: state,
          showEnablePrompt: true,
        ),
        if (docs.isEmpty)
          SoftSurfaceCard(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: Text(
                context.l10n.vaultNoDocs,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.muted(context)),
              ),
            ),
          )
        else
          HubPaged<VaultDocument>(
            items: docs,
            builder: (context, visibleDocs) => SoftSurfaceCard(
              padding: const EdgeInsets.symmetric(vertical: HubSpacing.xxs),
              child: Column(
                children: [
                  for (var i = 0; i < visibleDocs.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        indent: 68,
                        endIndent: 16,
                        color: AppTheme.divider(context),
                      ),
                    _VaultDocRow(
                      item: visibleDocs[i],
                      color: _docColor(visibleDocs[i].type),
                      isSelected: isSplit && selectedDoc?.id == visibleDocs[i].id,
                      onOpen: isSplit
                          ? () => _selectSplitDoc(state, visibleDocs[i])
                          : () =>
                              _showDocumentDetailSheet(state, visibleDocs[i]),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ];

  @override
  Widget build(BuildContext context) {
    final state = _resolveState(context);

    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final availableWidth = constraints.hasBoundedWidth
                ? constraints.maxWidth
                : HubLayoutScope.availableWidthOf(context);

            if (!PlatformCapabilities.canAccessVault) {
              if (_decryptedPages.isNotEmpty ||
                  _loadedDocKey != null ||
                  _decryptLoading) {
                _decryptGen++;
                _wipeDecryptedBuffers();
              }
              return ListView(
                physics: AppTheme.scrollPhysics,
                padding: hubPagePadding(
                  context,
                  top: 12,
                  bottom: 28,
                  availableWidth: availableWidth,
                ),
                children: [
                  SoftSurfaceCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: HubSpacing.lg,
                      vertical: HubSpacing.xl,
                    ),
                    child: Column(
                      children: [
                        const SoftIconBadge(
                          icon: Icons.shield_outlined,
                          color: AppTheme.royalIndigo,
                          size: 64,
                        ),
                        const SizedBox(height: HubSpacing.md),
                        StatusPill(
                          label: context.l10n.vaultPhoneOnly,
                          backgroundColor: const Color(0x1E4F46E5),
                          textColor: AppTheme.royalIndigo,
                          fontSize: HubFontSize.caption,
                        ),
                        const SizedBox(height: HubSpacing.sm),
                        Text(
                          state.activeSpace == AppSpace.clan
                              ? context.l10n.vaultSpaceClan
                              : context.l10n.vaultSafeTitle,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: HubFontSize.heading,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.ink(context),
                          ),
                        ),
                        const SizedBox(height: HubSpacing.xs),
                        Text(
                          PlatformCapabilities.vaultWebOnlyMessage,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: HubFontSize.body,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.ink(context),
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: HubSpacing.xs),
                        Text(
                          PlatformCapabilities.vaultWebOnlyDetail,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: HubFontSize.small,
                            color: AppTheme.muted(context),
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            }

            final grant = state.emergencyGrant;
            final grantValid = grant.isValidAt(hubNow());
            final docs = state.visibleVaultDocs;
            final isFamilyVault = state.activeSpace == AppSpace.family;
            final canAccessVault = state.canAccessSharedVault();
            final canManageBreakGlass =
                state.canManageVaultBreakGlass(AppSpace.family);
            final canEditVault = state.canEditVault();

            if (!_isVaultUnlocked(state) || !canAccessVault) {
              if (_decryptedPages.isNotEmpty ||
                  _loadedDocKey != null ||
                  _decryptLoading) {
                _decryptGen++;
                _wipeDecryptedBuffers();
              }
              return ListView(
                physics: AppTheme.scrollPhysics,
                padding: hubPagePadding(
                  context,
                  top: 12,
                  bottom: 28,
                  availableWidth: availableWidth,
                ),
                children: [
                  // DARK OBSIDIAN VAULT HERO CARD
                  RepaintBoundary(
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: HubRadius.lgAll,
                        gradient: const LinearGradient(
                          colors: [AppTheme.primaryDeepPine, AppTheme.inkPrimary],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        boxShadow:
                            AppTheme.coloredShadow(AppTheme.primaryDeepPine),
                      ),
                      child: ClipRRect(
                        borderRadius: HubRadius.lgAll,
                        child: CustomPaint(
                          painter: const HeritagePatternPainter(
                            color: Color(0x1410B981),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: HubSpacing.lg,
                              vertical: HubSpacing.xl,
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
                                const SizedBox(height: HubSpacing.md),
                                StatusPill(
                                  label: canAccessVault
                                      ? context.l10n.vaultPrivateLock
                                      : context.l10n.vaultLimitedAccess,
                                  backgroundColor: canAccessVault
                                      ? const Color(0x2210B981)
                                      : const Color(0x22F59E0B),
                                  textColor: canAccessVault
                                      ? const Color(0xFF6EE7B7)
                                      : const Color(0xFFFCD34D),
                                  fontSize: HubFontSize.caption,
                                ),
                                const SizedBox(height: HubSpacing.sm),
                                Text(
                                  state.activeSpace == AppSpace.clan
                                      ? context.l10n.vaultSpaceClan
                                      : (state.activeSpace == AppSpace.personal
                                          ? context.l10n.vaultSafePersonal
                                          : context.l10n.vaultSafeFamily),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: HubFontSize.display,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                    letterSpacing: -0.4,
                                  ),
                                ),
                                const SizedBox(height: HubSpacing.xs),
                                Text(
                                  canAccessVault
                                      ? context.l10n.vaultDocCount(docs.length)
                                      : context.l10n.vaultAdminOnlyOpen,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: HubFontSize.small,
                                    color: Colors.white.withValues(alpha: 0.72),
                                    height: 1.5,
                                  ),
                                ),
                                const SizedBox(height: HubSpacing.lg),
                                SizedBox(
                                  width: double.infinity,
                                  height: 52,
                                  child: FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      shape: RoundedRectangleBorder(
                                        borderRadius: HubRadius.smAll,
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.fingerprint_rounded,
                                      size: 26,
                                    ),
                                    label: hubButtonLabel(
                                      canAccessVault
                                          ? context.l10n.vaultOpen
                                          : context.l10n.vaultNeedAdminToOpen,
                                    ),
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
                  ),
                  if (isFamilyVault) ...[
                    const SizedBox(height: HubSpacing.sm),
                    SoftSurfaceCard(
                      padding: const EdgeInsets.all(HubSpacing.md),
                      onTap: () => _showBreakGlassDialog(state),
                      child: Row(
                        children: [
                          SoftIconBadge(
                            icon: Icons.health_and_safety_rounded,
                            color: grantValid
                                ? AppTheme.primaryAmber
                                : AppTheme.inkMuted,
                          ),
                          const SizedBox(width: HubSpacing.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  context.l10n.vaultEmergencyAccess,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: HubFontSize.small,
                                    color: AppTheme.ink(context),
                                  ),
                                ),
                                const SizedBox(height: HubSpacing.xxs),
                                Text(
                                  grantValid
                                      ? context.l10n
                                          .vaultGrantOnFor(grant.grantedToName)
                                      : (canManageBreakGlass
                                          ? context.l10n.vaultEnterPinToChange
                                          : context.l10n.vaultAdminOnlySetup),
                                  style: TextStyle(
                                    fontSize: HubFontSize.caption,
                                    color: AppTheme.muted(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          StatusPill(
                            label: canManageBreakGlass
                                ? context.l10n.vaultNeedPin
                                : context.l10n.roleAdmin,
                            backgroundColor: AppTheme.surfaceSecondary(context),
                            textColor: AppTheme.ink(context),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (canAccessVault) ...[
                    const SizedBox(height: HubSpacing.sm),
                    VaultCloudSyncCard(
                      state: state,
                      showEnablePrompt: false,
                    ),
                  ],
                ],
              );
            }

            final isSplit =
                !widget.embedded && availableWidth >= HubBreakpoints.expanded;
            if (!isSplit) {
              if (_decryptedPages.isNotEmpty ||
                  _loadedDocKey != null ||
                  _decryptLoading) {
                _decryptGen++;
                _wipeDecryptedBuffers();
              }
              return ListView(
                physics: AppTheme.scrollPhysics,
                padding: hubPagePadding(
                  context,
                  top: 12,
                  bottom: 28,
                  availableWidth: availableWidth,
                ),
                children: _buildUnlockedListChildren(
                  context,
                  state,
                  docs: docs,
                  isFamilyVault: isFamilyVault,
                  grantValid: grantValid,
                  grant: grant,
                  canManageBreakGlass: canManageBreakGlass,
                  canEditVault: canEditVault,
                  isSplit: false,
                ),
              );
            }

            final selectedDoc =
                docs.where((d) => d.id == _selectedDocId).firstOrNull ??
                    docs.firstOrNull;
            _prepareSplitDoc(state, selectedDoc);

            return HubListDetail(
              expandedListWidth: 340,
              largeListWidth: 380,
              listBuilder: (listCtx, split) => ListView(
                physics: AppTheme.scrollPhysics,
                padding: hubPagePadding(
                  listCtx,
                  top: 12,
                  bottom: 28,
                  availableWidth: HubLayoutScope.availableWidthOf(listCtx),
                ),
                children: _buildUnlockedListChildren(
                  listCtx,
                  state,
                  docs: docs,
                  isFamilyVault: isFamilyVault,
                  grantValid: grantValid,
                  grant: grant,
                  canManageBreakGlass: canManageBreakGlass,
                  canEditVault: canEditVault,
                  isSplit: split,
                  selectedDoc: selectedDoc,
                ),
              ),
              detailPane: Builder(
                builder: (detailCtx) {
                  if (selectedDoc == null) {
                    return HubEmptyState(
                      icon: Icons.description_outlined,
                      color: AppTheme.accentIndigo,
                      title: detailCtx.l10n.vaultPickOrAdd,
                      subtitle: detailCtx.l10n.vaultEmptyDesc,
                      actionLabel:
                          canEditVault ? detailCtx.l10n.vaultAddDoc : null,
                      onAction: canEditVault
                          ? () => _showDocumentEditorDialog(state)
                          : null,
                    );
                  }
                  return ListView(
                    physics: AppTheme.scrollPhysics,
                    padding: hubPagePadding(
                      detailCtx,
                      top: 12,
                      bottom: 28,
                      availableWidth:
                          HubLayoutScope.availableWidthOf(detailCtx),
                    ),
                    children: [
                      _buildSplitDetailCard(detailCtx, state, selectedDoc),
                    ],
                  );
                },
              ),
            );
          },
        );
      },
    );
  }
}

class _VaultDocRow extends StatelessWidget {
  final VaultDocument item;
  final Color color;
  final VoidCallback onOpen;
  final bool isSelected;

  const _VaultDocRow({
    required this.item,
    required this.color,
    required this.onOpen,
    this.isSelected = false,
  });

  @override
  Widget build(BuildContext context) {
    final row = InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.all(HubSpacing.md),
        child: Row(
          children: [
            SoftIconBadge(
              icon: item.hasEncryptedAttachment
                  ? Icons.image_rounded
                  : Icons.description_rounded,
              color: color,
            ),
            const SizedBox(width: HubSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: HubFontSize.small,
                      color: AppTheme.ink(context),
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xxs),
                  Text(
                    [
                      vaultDocTypeLabel(item.type, context.l10n),
                      if (item.ownerName.isNotEmpty) item.ownerName,
                      if (item.expiryDate.isNotEmpty)
                        context.l10n.vaultExpiresShort(item.expiryDate),
                      item.encryptedSize,
                    ].join(' • '),
                    style: TextStyle(
                      fontSize: HubFontSize.caption,
                      color: AppTheme.muted(context),
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded,
                color: AppTheme.muted(context), size: 20),
          ],
        ),
      ),
    );
    if (!isSelected) return row;
    return Material(
      color: AppTheme.tintSurface(context, color),
      child: row,
    );
  }
}

/// Name of a document type to show. Types are saved as Vietnamese text, so
/// the saved value stays as it is and only the shown name is translated.
/// Unknown values (typed by older versions) are shown as they are.
String vaultDocTypeLabel(String type, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  switch (type) {
    case 'Sắc phong': // l10n-ignore: saved value
      return t.vaultTypeSacPhong;
    case 'Gia phả cổ': // l10n-ignore: saved value
      return t.vaultTypeOldGenealogy;
    case 'Đất từ đường': // l10n-ignore: saved value
      return t.vaultTypeAncestralLand;
    case 'Biên bản họp họ': // l10n-ignore: saved value
      return t.vaultTypeClanMinutes;
    case 'Ảnh tư liệu': // l10n-ignore: saved value
      return t.vaultTypeArchivePhotos;
    case 'CCCD':
      return t.vaultTypeIdCard;
    case 'Hộ chiếu': // l10n-ignore: saved value
      return t.vaultTypePassport;
    case 'Bằng lái': // l10n-ignore: saved value
      return t.vaultTypeLicense;
    case 'Bảo hiểm': // l10n-ignore: saved value
      return t.vaultTypeInsurance;
    case 'Hợp đồng thuê nhà': // l10n-ignore: saved value
      return t.vaultTypeLease;
    case 'Sổ Đỏ': // l10n-ignore: saved value
      return t.vaultTypeLandTitle;
    case 'BHYT':
      return t.vaultTypeHealthInsurance;
    case 'Giấy tờ xe': // l10n-ignore: saved value
      return t.vaultTypeVehiclePapers;
    case 'Khác': // l10n-ignore: saved value
      return t.commonOther;
    default:
      return type;
  }
}
