import 'package:flutter/material.dart';
import '../l10n/app_locale.dart';
import '../platform/platform_capabilities.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'app_pin_lock_message.dart';
import 'hub_components.dart';
import 'hub_select.dart';

/// Standardized relation picker (Grouped searchable HubSelectField + automatic custom field for "Khác").
class HubRelationPicker extends StatefulWidget {
  final AppSpace space;
  final String initialValue;
  /// Null uses the default relation label.
  final String? labelText;
  final ValueChanged<String> onChanged;

  const HubRelationPicker({
    super.key,
    required this.space,
    required this.initialValue,
    this.labelText,
    required this.onChanged,
  });

  @override
  State<HubRelationPicker> createState() => _HubRelationPickerState();
}

class _HubRelationPickerState extends State<HubRelationPicker> {
  late List<String> _presets;
  late String _selectedPreset;
  late TextEditingController _customCtrl;

  @override
  void initState() {
    super.initState();
    _initValues();
  }

  void _initValues() {
    _presets = RelationPresets.forSpace(widget.space);
    final trimmed = widget.initialValue.trim();
    if (trimmed.isEmpty) {
      _selectedPreset = _presets.first;
      _customCtrl = TextEditingController();
    } else if (_presets.contains(trimmed) && trimmed != 'Khác') { // l10n-ignore: saved value
      _selectedPreset = trimmed;
      _customCtrl = TextEditingController();
    } else {
      _selectedPreset = 'Khác'; // l10n-ignore: saved value
      _customCtrl = TextEditingController(text: trimmed == 'Khác' ? '' : trimmed); // l10n-ignore: saved value
    }
  }

  @override
  void didUpdateWidget(covariant HubRelationPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.space != widget.space) {
      _presets = RelationPresets.forSpace(widget.space);
      if (!_presets.contains(_selectedPreset)) {
        _selectedPreset = 'Khác'; // l10n-ignore: saved value
      }
    }
  }

  @override
  void dispose() {
    _customCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final options = _presets
        .map((p) => HubSelectOption<String>(
              value: p,
              label: p,
              group: RelationPresets.groupFor(p, context.l10n),
              icon: p == 'Khác' // l10n-ignore: saved value
                  ? Icons.edit_note_rounded
                  : Icons.diversity_3_rounded,
              color: p == 'Khác' // l10n-ignore: saved value
                  ? AppTheme.accentViolet
                  : AppTheme.primaryEmerald,
            ))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HubSelectField<String>(
          label: widget.labelText ?? context.l10n.relationPickerLabel,
          value: _selectedPreset,
          options: options,
          leadingIcon: Icons.diversity_3_rounded,
          searchable: true,
          onChanged: (val) {
            if (val == null) return;
            setState(() => _selectedPreset = val);
            if (val == 'Khác') { // l10n-ignore: saved value
              widget.onChanged(_customCtrl.text.trim());
            } else {
              widget.onChanged(val);
            }
          },
        ),
        if (_selectedPreset == 'Khác') ...[ // l10n-ignore: saved value
          const SizedBox(height: HubSpacing.sm),
          TextField(
            controller: _customCtrl,
            decoration: InputDecoration(
              labelText: context.l10n.relationCustomLabel,
            ),
            onChanged: (text) => widget.onChanged(text.trim()),
          ),
        ],
      ],
    );
  }
}

/// Standardized member selector replacing freehand name inputs across the app.
/// Supports single-select & multi-select, grouped candidates, accent-insensitive Vietnamese search,
/// and inline "+ Thêm thành viên mới".
class HubMemberPicker extends StatelessWidget {
  final FamilyHubState state;
  final AppSpace space;
  final String label;
  final String? helperText;
  final bool multiSelect;
  final bool includeClanRelatives;
  final bool includeDeceased;
  final bool allowClear;
  final List<String> selectedIds;
  final String? fallbackSelectedText;
  final ValueChanged<List<MemberCandidate>> onSelected;

  const HubMemberPicker({
    super.key,
    required this.state,
    required this.space,
    required this.label,
    this.helperText,
    this.multiSelect = false,
    this.includeClanRelatives = true,
    this.includeDeceased = false,
    this.allowClear = false,
    required this.selectedIds,
    this.fallbackSelectedText,
    required this.onSelected,
  });

  /// Helper to resolve initial selected IDs from a legacy name string when editing old records.
  static List<String> resolveInitialIds(
    FamilyHubState state,
    AppSpace space, {
    List<String> existingIds = const [],
    String? legacyName,
    bool includeClanRelatives = true,
    bool includeDeceased = false,
  }) {
    if (existingIds.isNotEmpty) return List<String>.from(existingIds);
    final raw = legacyName?.trim() ?? '';
    if (raw.isEmpty) return const [];
    final candidates = state.memberCandidatesForSpace(
      space,
      includeClanRelatives: includeClanRelatives,
      includeDeceased: includeDeceased,
    );
    final normRaw = normalizeVietnamese(raw);
    final matched = <String>[];
    for (final c in candidates) {
      final cname = normalizeVietnamese(c.name);
      if (normRaw == cname || normRaw.contains(cname)) {
        matched.add(c.id);
      }
    }
    return matched;
  }

  Future<void> _openSheet(BuildContext context) async {
    final result = await showHubAdaptiveSheet<List<MemberCandidate>>(
      context: context,
      dialogMaxWidth: 520,
      sheetMaxWidth: HubBreakpoints.maxFormWidth,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.cardColor(context),
      builder: (sheetCtx) => _MemberPickerSheet(
        state: state,
        space: space,
        title: label,
        multiSelect: multiSelect,
        includeClanRelatives: includeClanRelatives,
        includeDeceased: includeDeceased,
        allowClear: allowClear,
        initialSelectedIds: selectedIds,
      ),
    );
    if (result != null) {
      onSelected(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final candidates = state.memberCandidatesForSpace(
      space,
      includeClanRelatives: includeClanRelatives,
      includeDeceased: includeDeceased,
    );
    final byId = {for (final c in candidates) c.id: c};
    final selectedCandidates = selectedIds
        .map((id) => byId[id])
        .whereType<MemberCandidate>()
        .toList();

    final hasSelection = selectedCandidates.isNotEmpty ||
        (fallbackSelectedText != null &&
            fallbackSelectedText!.trim().isNotEmpty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: HubFontSize.caption,
            fontWeight: FontWeight.w700,
            color: AppTheme.muted(context),
          ),
        ),
        const SizedBox(height: HubSpacing.xs),
        InkWell(
          onTap: () => _openSheet(context),
          borderRadius: HubRadius.smAll,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: HubSpacing.md, vertical: HubSpacing.sm),
            decoration: BoxDecoration(
              color: AppTheme.isDark(context)
                  ? AppTheme.primaryDeepPine
                  : AppTheme.warmIvoryBg,
              borderRadius: HubRadius.smAll,
              border: Border.all(
                color: hasSelection
                    ? AppTheme.primaryEmerald.withValues(alpha: 0.45)
                    : (AppTheme.isDark(context)
                        ? AppTheme.inkBody
                        : AppTheme.borderNeutral),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: selectedCandidates.isNotEmpty
                      ? Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: selectedCandidates
                              .map((c) => Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: HubSpacing.sm, vertical: HubSpacing.xxs),
                                    decoration: BoxDecoration(
                                      color: AppTheme.primaryEmerald
                                          .withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(100),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          c.isDeceased
                                              ? Icons.auto_stories_rounded
                                              : (c.accessLevel?.icon ??
                                                  Icons.person_rounded),
                                          size: 14,
                                          color: AppTheme.primaryEmeraldDark,
                                        ),
                                        const SizedBox(width: HubSpacing.xxs),
                                        Flexible(
                                          child: Text(
                                            c.name,
                                            style: const TextStyle(
                                              fontSize: HubFontSize.small,
                                              fontWeight: FontWeight.w700,
                                              color: AppTheme.primaryEmeraldDark,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ))
                              .toList(),
                        )
                      : (fallbackSelectedText != null &&
                              fallbackSelectedText!.trim().isNotEmpty)
                          ? Text(
                              fallbackSelectedText!,
                              style: TextStyle(
                                fontSize: HubFontSize.small,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.ink(context),
                              ),
                            )
                          : Text(
                              context.l10n.memberPickChoose,
                              style: TextStyle(
                                fontSize: HubFontSize.small,
                                color: AppTheme.muted(context),
                              ),
                            ),
                ),
                const SizedBox(width: HubSpacing.xs),
                const Icon(
                  Icons.people_alt_rounded,
                  size: 20,
                  color: AppTheme.primaryEmeraldDark,
                ),
              ],
            ),
          ),
        ),
        if (helperText != null) ...[
          const SizedBox(height: HubSpacing.xxs),
          Text(
            helperText!,
            style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(context)),
          ),
        ],
      ],
    );
  }
}

class _MemberPickerSheet extends StatefulWidget {
  final FamilyHubState state;
  final AppSpace space;
  final String title;
  final bool multiSelect;
  final bool includeClanRelatives;
  final bool includeDeceased;
  final bool allowClear;
  final List<String> initialSelectedIds;

  const _MemberPickerSheet({
    required this.state,
    required this.space,
    required this.title,
    required this.multiSelect,
    required this.includeClanRelatives,
    required this.includeDeceased,
    required this.allowClear,
    required this.initialSelectedIds,
  });

  @override
  State<_MemberPickerSheet> createState() => _MemberPickerSheetState();
}

class _MemberPickerSheetState extends State<_MemberPickerSheet> {
  late Set<String> _selectedIds;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _selectedIds = Set<String>.from(widget.initialSelectedIds);
  }

  List<MemberCandidate> _candidates() => widget.state.memberCandidatesForSpace(
        widget.space,
        includeClanRelatives: widget.includeClanRelatives,
        includeDeceased: widget.includeDeceased,
      );

  Future<void> _addQuickMember() async {
    final targetSpace =
        widget.space == AppSpace.clan ? AppSpace.clan : AppSpace.family;
    if (!widget.state.canManageMembers(targetSpace)) return;
    final canAssign = widget.state.canAssignRoles(targetSpace);
    final nameCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    String relation = RelationPresets.forSpace(targetSpace).first;
    String province = '';
    SpaceAccessLevel accessLevel = SpaceAccessLevel.member;
    SpaceMember? created;

    await openFullScreenForm(
      context: context,
      title: context.l10n.memberPickAddNew,
      saveLabel: context.l10n.memberPickAddAndChoose,
      accentColor: targetSpace.defaultColor,
      onSave: (pageCtx, setFormState) {
        if (nameCtrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, pageCtx.l10n.genealogyEnterMemberName);
          return false;
        }
        final resolvedLevel =
            canAssign ? accessLevel : SpaceAccessLevel.member;
        final resolvedRelation =
            relation.trim().isEmpty ? 'Thành viên' : relation.trim(); // l10n-ignore: saved value
        final newMember = SpaceMember(
          id: widget.state.newUniqueId(
            'sm',
            widget.state.spaceSettings(targetSpace).members.map((m) => m.id),
          ),
          name: nameCtrl.text.trim(),
          relation: resolvedRelation,
          note: noteCtrl.text.trim(),
          role: resolvedLevel.shortLabelFor(targetSpace),
          accessLevel: resolvedLevel,
          phone: phoneCtrl.text.trim(),
          province: province,
        );
        if (!widget.state.addSpaceMember(targetSpace, newMember)) {
          showHubSnackBar(pageCtx, pageCtx.l10n.commonNoPermission);
          return false;
        }
        created = newMember;
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: pageCtx.l10n.settingsMemberInfoTitle(targetSpace.shortLabel),
          children: [
            TextField(
              controller: nameCtrl,
              decoration: InputDecoration(labelText: pageCtx.l10n.genealogyFullName),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubRelationPicker(
              space: targetSpace,
              initialValue: relation,
              onChanged: (v) => relation = v,
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: noteCtrl,
              decoration: InputDecoration(
                labelText: pageCtx.l10n.settingsHomeNameOptional,
              ),
            ),
            if (canAssign) ...[
              const SizedBox(height: HubSpacing.sm),
              HubSelectField<SpaceAccessLevel>(
                label: pageCtx.l10n.settingsAccessLevels,
                value: accessLevel,
                options: SpaceAccessLevelX.optionsFor(targetSpace)
                    .map((lvl) => HubSelectOption<SpaceAccessLevel>(
                          value: lvl,
                          label: lvl.labelFor(targetSpace),
                          subtitle: lvl.descriptionFor(targetSpace),
                          icon: lvl.icon,
                          color: lvl.color,
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setFormState(() => accessLevel = v);
                },
              ),
            ],
            const SizedBox(height: HubSpacing.sm),
            HubProvincePicker(
              value: province,
              onChanged: (v) => setFormState(() => province = v),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: pageCtx.l10n.settingsPhoneOptional,
              ),
            ),
          ],
        ),
      ],
    );

    if (created != null && mounted) {
      final candidate = MemberCandidate(
        id: created!.id,
        name: created!.name,
        relation: created!.relationSummary,
        phone: widget.state.canSeeContactOf(created!.effectivePersonId)
            ? created!.phone
            : '',
        groupLabel: targetSpace == AppSpace.clan
            ? 'Ban quản trị & Thành viên họ' // l10n-ignore: group key shared with app_state
            : 'Thành viên trong nhà', // l10n-ignore: group key shared with app_state
        accessLevel: created!.accessLevel,
      );
      if (!widget.multiSelect) {
        Navigator.of(context).pop([candidate]);
      } else {
        setState(() => _selectedIds.add(created!.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = _candidates();
    final filtered = _query.trim().isEmpty
        ? all
        : all
            .where((c) => matchesVietnameseQuery(
                '${c.name} ${c.relation} ${widget.state.maskPhone(c.phone)}',
                _query))
            .toList();

    final groups = <String, List<MemberCandidate>>{};
    for (final c in filtered) {
      groups.putIfAbsent(c.groupLabel, () => []).add(c);
    }

    final isDialog = context.hubUsesDialogOverlay;
    final targetSpace =
        widget.space == AppSpace.clan ? AppSpace.clan : AppSpace.family;
    final canAddQuickMember = widget.state.canManageMembers(targetSpace);

    Widget buildHeader() => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            isDialog ? HubSpacing.sm : HubSpacing.md,
            isDialog ? HubSpacing.xs : HubSpacing.md,
            HubSpacing.sm,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: HubFontSize.title,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (widget.allowClear && _selectedIds.isNotEmpty)
                TextButton(
                  onPressed: () =>
                      Navigator.of(context).pop(<MemberCandidate>[]),
                  child: Text(context.l10n.selectClear),
                ),
              if (widget.multiSelect)
                FilledButton(
                  onPressed: () {
                    final chosen = all
                        .where((c) => _selectedIds.contains(c.id))
                        .toList();
                    Navigator.of(context).pop(chosen);
                  },
                  child: Text(context.l10n.memberPickDone(_selectedIds.length)),
                ),
              if (isDialog) ...[
                const SizedBox(width: HubSpacing.xxs),
                CloseButton(onPressed: () => Navigator.of(context).pop()),
              ],
            ],
          ),
        );

    final searchField = all.length > 4
        ? Padding(
            padding: const EdgeInsets.fromLTRB(
                HubSpacing.md, 0, HubSpacing.md, HubSpacing.sm),
            child: TextField(
              decoration: InputDecoration(
                hintText: context.l10n.commonSearchName,
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: HubSpacing.sm, vertical: HubSpacing.sm),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          )
        : null;

    final listChildren = <Widget>[
      for (final entry in groups.entries) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(
              HubSpacing.xxs, HubSpacing.sm, HubSpacing.xxs, HubSpacing.xs),
          child: Text(
            entry.key,
            style: TextStyle(
              fontSize: HubFontSize.caption,
              fontWeight: FontWeight.w700,
              color: AppTheme.muted(context),
            ),
          ),
        ),
        for (final c in entry.value)
          Padding(
            padding: const EdgeInsets.only(bottom: HubSpacing.xs),
            child: _buildCandidateTile(context, c),
          ),
      ],
      if (groups.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 28),
          child: Center(
            child: Text(
              context.l10n.selectNotFound,
              style: TextStyle(color: AppTheme.muted(context)),
            ),
          ),
        ),
      if (canAddQuickMember) ...[
        const SizedBox(height: HubSpacing.xs),
        OutlinedButton.icon(
          onPressed: _addQuickMember,
          icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
          label: Text(context.l10n.memberPickAddNew),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(double.infinity, 48),
          ),
        ),
      ],
    ];

    if (isDialog) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          buildHeader(),
          if (searchField != null) searchField,
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(
                  HubSpacing.md, HubSpacing.xxs, HubSpacing.md, HubSpacing.md),
              children: listChildren,
            ),
          ),
        ],
      );
    }

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.94,
      expand: false,
      builder: (ctx, scrollCtrl) => Column(
        children: [
          const SizedBox(height: HubSpacing.xs),
          const HubSheetHandle(),
          buildHeader(),
          if (searchField != null) searchField,
          Expanded(
            child: ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.fromLTRB(
                  HubSpacing.md, HubSpacing.xxs, HubSpacing.md, HubSpacing.md),
              children: listChildren,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCandidateTile(BuildContext context, MemberCandidate c) {
    final isSelected = _selectedIds.contains(c.id);
    final accent = c.accessLevel?.color ??
        (c.isDeceased ? AppTheme.primaryAmber : AppTheme.primaryEmerald);
    final phoneShown = widget.state.maskPhone(c.phone);

    return SoftSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: HubSpacing.sm, vertical: HubSpacing.sm),
      color: isSelected
          ? AppTheme.tintSurface(context, AppTheme.primaryEmerald)
          : null,
      border: Border.all(
        color: isSelected
            ? Colors.transparent
            : (AppTheme.isDark(context)
                ? AppTheme.inkBody
                : AppTheme.borderNeutral),
      ),
      onTap: () {
        if (widget.multiSelect) {
          setState(() {
            if (isSelected) {
              _selectedIds.remove(c.id);
            } else {
              _selectedIds.add(c.id);
            }
          });
        } else {
          Navigator.of(context).pop([c]);
        }
      },
      child: Row(
        children: [
          PersonMonogramAvatar(
            name: c.name,
            size: 40,
            startColor: accent,
            endColor: accent.withValues(alpha: 0.8),
            badgeIcon: c.accessLevel == SpaceAccessLevel.admin
                ? Icons.workspace_premium_rounded
                : (c.isDeceased ? Icons.auto_stories_rounded : null),
          ),
          const SizedBox(width: HubSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: HubFontSize.body,
                  ),
                ),
                const SizedBox(height: HubSpacing.xxs),
                Text(
                  phoneShown.isNotEmpty
                      ? '${c.relation} • $phoneShown'
                      : c.relation,
                  style: TextStyle(
                    fontSize: HubFontSize.caption,
                    color: AppTheme.muted(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: HubSpacing.xs),
          if (widget.multiSelect)
            Icon(
              isSelected
                  ? Icons.check_box_rounded
                  : Icons.check_box_outline_blank_rounded,
              color: isSelected
                  ? AppTheme.primaryEmerald
                  : AppTheme.muted(context),
            )
          else if (isSelected)
            const Icon(
              Icons.check_circle_rounded,
              color: AppTheme.primaryEmerald,
            ),
        ],
      ),
    );
  }
}

/// Method A unified authentication for Vault & Sensitive Notes:
/// - Reuses active session if within `autoLockMinutes` (unless [forcePrompt] is true).
/// - Strict `biometricOnly: true` for enrolled Fingerprint/FaceID (NEVER calls Android screen-lock PIN!).
/// - Falls back seamlessly to the Family Hub app-specific PIN (hashed via SHA-256),
///   or guides first-time App PIN setup if not initialized yet.
Future<bool> verifySensitiveAccess(
  BuildContext context,
  FamilyHubState state, {
  String? title,
  String? subtitle,
  bool forcePrompt = false,
}) async {
  final t = context.l10n;
  final shownTitle = title ?? t.pinOpenPrivate;
  final shownSubtitle = subtitle ?? t.pinEnterAppPin;
  if (!forcePrompt && state.isSecuritySessionUnlocked) {
    return true;
  }

  // First-time App PIN setup if user hasn't created one yet
  if (state.needsInitialPinSetup) {
    final created = await _showCreateAppPinDialog(context, state);
    if (created) {
      state.markSecurityUnlocked();
    }
    return created;
  }

  // Step 1: Try strict biometric-only (Fingerprint / FaceID) if enabled & enrolled
  bool biometricAvailable = false;
  if (PlatformCapabilities.canUseBiometrics &&
      state.appSettings.biometricVaultEnabled) {
    final res = await state.cryptoService.authenticateBiometric(
      reason: t.pinBiometricReason(shownTitle),
    );
    if (!context.mounted) return false;
    if (res.authenticated) {
      state.markSecurityUnlocked();
      return true;
    }
    biometricAvailable = res.supported;
  }

  if (!context.mounted) return false;
  // Step 2: Show App-specific PIN dialog (always distinct from Android OS PIN!)
  final pinCtrl = TextEditingController();
  String? errorText;

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (dialogCtx, setDialogState) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.lock_rounded,
                color: AppTheme.accentIndigo, size: 22),
            const SizedBox(width: HubSpacing.xs),
            Expanded(
              child: Text(
                shownTitle,
                style:
                    const TextStyle(fontSize: HubFontSize.title, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(shownSubtitle, style: const TextStyle(fontSize: HubFontSize.small)),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: pinCtrl,
              obscureText: true,
              autofocus: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: InputDecoration(
                labelText: t.pinAppPinField,
                counterText: '',
                errorText: errorText,
              ),
              onSubmitted: (_) {
                final lockMsg = appPinLockMessage(ctx, state);
                if (lockMsg != null) {
                  setDialogState(() => errorText = lockMsg);
                  return;
                }
                if (state.verifyAppPin(pinCtrl.text)) {
                  Navigator.of(ctx).pop(true);
                } else {
                  setDialogState(
                      () => errorText = t.pinWrong);
                  final nowLocked = appPinLockMessage(ctx, state);
                  if (nowLocked != null) {
                    setDialogState(() => errorText = nowLocked);
                  }
                }
              },
            ),
            if (biometricAvailable) ...[
              const SizedBox(height: HubSpacing.xs),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.fingerprint_rounded, size: 18),
                  label: Text(t.pinRetryBiometric),
                  onPressed: () async {
                    final bio = await state.cryptoService.authenticateBiometric(
                      reason: t.pinBiometricReason(shownTitle),
                    );
                    if (bio.authenticated && ctx.mounted) {
                      Navigator.of(ctx).pop(true);
                    }
                  },
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(ctx.l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () {
              final lockMsg = appPinLockMessage(ctx, state);
              if (lockMsg != null) {
                setDialogState(() => errorText = lockMsg);
                return;
              }
              if (state.verifyAppPin(pinCtrl.text)) {
                Navigator.of(ctx).pop(true);
              } else {
                setDialogState(
                    () => errorText = t.pinWrong);
                final nowLocked = appPinLockMessage(ctx, state);
                if (nowLocked != null) {
                  setDialogState(() => errorText = nowLocked);
                }
              }
            },
            child: Text(t.commonConfirm),
          ),
        ],
      ),
    ),
  );
  if (ok == true) {
    state.markSecurityUnlocked();
    return true;
  }
  return false;
}

Future<bool> _showCreateAppPinDialog(
  BuildContext context,
  FamilyHubState state,
) async {
  final pinCtrl = TextEditingController();
  final confirmCtrl = TextEditingController();
  String? errorText;

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (dialogCtx, setDialogState) => AlertDialog(
        title: Text(
          ctx.l10n.pinCreateTitle,
          style: const TextStyle(fontSize: HubFontSize.title, fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              ctx.l10n.pinCreateBody,
              style: const TextStyle(fontSize: HubFontSize.small),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: pinCtrl,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: InputDecoration(
                labelText: ctx.l10n.pinNewField,
                counterText: '',
              ),
            ),
            const SizedBox(height: HubSpacing.xs),
            TextField(
              controller: confirmCtrl,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: InputDecoration(
                labelText: ctx.l10n.pinRepeatField,
                counterText: '',
                errorText: errorText,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(ctx.l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () {
              final p1 = pinCtrl.text.trim();
              final p2 = confirmCtrl.text.trim();
              if (!RegExp(r'^\d{4,6}$').hasMatch(p1)) {
                setDialogState(
                    () => errorText = ctx.l10n.pinLengthError);
                return;
              }
              if (p1 != p2) {
                setDialogState(() => errorText = ctx.l10n.pinMismatch);
                return;
              }
              state.updateAppPin(p1);
              Navigator.of(ctx).pop(true);
            },
            child: Text(ctx.l10n.pinSave),
          ),
        ],
      ),
    ),
  );
  return ok == true;
}

