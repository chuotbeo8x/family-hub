import 'package:flutter/material.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'hub_components.dart';

/// Standardized relation picker (Preset dropdown + automatic custom field for "Khác").
class HubRelationPicker extends StatefulWidget {
  final AppSpace space;
  final String initialValue;
  final String labelText;
  final ValueChanged<String> onChanged;

  const HubRelationPicker({
    super.key,
    required this.space,
    required this.initialValue,
    this.labelText = 'Mối quan hệ *',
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
    } else if (_presets.contains(trimmed) && trimmed != 'Khác') {
      _selectedPreset = trimmed;
      _customCtrl = TextEditingController();
    } else {
      _selectedPreset = 'Khác';
      _customCtrl = TextEditingController(text: trimmed == 'Khác' ? '' : trimmed);
    }
  }

  @override
  void didUpdateWidget(covariant HubRelationPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.space != widget.space) {
      _presets = RelationPresets.forSpace(widget.space);
      if (!_presets.contains(_selectedPreset)) {
        _selectedPreset = 'Khác';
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          initialValue: _selectedPreset,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: widget.labelText,
            prefixIcon: const Icon(Icons.diversity_3_rounded, size: 20),
          ),
          items: _presets
              .map((p) => DropdownMenuItem<String>(
                    value: p,
                    child: Text(p),
                  ))
              .toList(),
          onChanged: (val) {
            if (val == null) return;
            setState(() => _selectedPreset = val);
            if (val == 'Khác') {
              widget.onChanged(_customCtrl.text.trim());
            } else {
              widget.onChanged(val);
            }
          },
        ),
        if (_selectedPreset == 'Khác') ...[
          const SizedBox(height: 12),
          TextField(
            controller: _customCtrl,
            decoration: const InputDecoration(
              labelText: 'Nhập cách gọi / mối quan hệ riêng',
              hintText: 'VD: Chú ruột, Dì Út, Bác dâu...',
            ),
            onChanged: (text) => widget.onChanged(text.trim()),
          ),
        ],
      ],
    );
  }
}

/// Standardized member selector replacing freehand name inputs across the app.
/// Supports single-select & multi-select, grouped candidates, and inline "+ Thêm thành viên mới".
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
    final lowerRaw = raw.toLowerCase();
    final matched = <String>[];
    for (final c in candidates) {
      final cname = c.name.toLowerCase();
      if (lowerRaw == cname || lowerRaw.contains(cname)) {
        matched.add(c.id);
      }
    }
    return matched;
  }

  Future<void> _openSheet(BuildContext context) async {
    final result = await showModalBottomSheet<List<MemberCandidate>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.cardColor(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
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
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: AppTheme.muted(context),
          ),
        ),
        const SizedBox(height: 6),
        InkWell(
          onTap: () => _openSheet(context),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppTheme.isDark(context)
                  ? const Color(0xFF0F172A)
                  : AppTheme.warmIvoryBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: hasSelection
                    ? AppTheme.primaryEmerald.withValues(alpha: 0.45)
                    : (AppTheme.isDark(context)
                    ? const Color(0xFF334155)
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
                                        horizontal: 10, vertical: 5),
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
                                        const SizedBox(width: 5),
                                        Flexible(
                                          child: Text(
                                            c.name,
                                            style: const TextStyle(
                                              fontSize: 13,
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
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.ink(context),
                              ),
                            )
                          : Text(
                              multiSelect
                                  ? 'Chạm để chọn một hoặc nhiều thành viên...'
                                  : 'Chạm để chọn thành viên...',
                              style: TextStyle(
                                fontSize: 14,
                                color: AppTheme.muted(context),
                              ),
                            ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.people_alt_rounded,
                  size: 20,
                  color: AppTheme.primaryEmeraldDark,
                ),
              ],
            ),
          ),
        ),
        if (helperText != null) ...[
          const SizedBox(height: 4),
          Text(
            helperText!,
            style: TextStyle(fontSize: 11.5, color: AppTheme.muted(context)),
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
    final nameCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    String relation = RelationPresets.forSpace(targetSpace).first;
    SpaceAccessLevel accessLevel = SpaceAccessLevel.member;
    SpaceMember? created;

    await openFullScreenForm(
      context: context,
      title: 'Thêm thành viên mới',
      saveLabel: 'Thêm & chọn',
      accentColor: targetSpace.defaultColor,
      onSave: (pageCtx, setFormState) {
        if (nameCtrl.text.trim().isEmpty) {
          ScaffoldMessenger.of(pageCtx).showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Vui lòng nhập họ và tên thành viên.'),
            ),
          );
          return false;
        }
        final resolvedRelation =
            relation.trim().isEmpty ? 'Thành viên' : relation.trim();
        final newMember = SpaceMember(
          id: 'sm_${DateTime.now().millisecondsSinceEpoch}',
          name: nameCtrl.text.trim(),
          relation: resolvedRelation,
          note: noteCtrl.text.trim(),
          role: accessLevel.shortLabelFor(targetSpace),
          accessLevel: accessLevel,
          phone: phoneCtrl.text.trim(),
        );
        widget.state.addSpaceMember(targetSpace, newMember);
        created = newMember;
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Thông tin thành viên (${targetSpace.shortLabel})',
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Họ và tên *'),
            ),
            const SizedBox(height: 14),
            HubRelationPicker(
              space: targetSpace,
              initialValue: relation,
              onChanged: (v) => relation = v,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(
                labelText: 'Tên thân mật / Ghi chú ngắn (tùy chọn)',
                hintText: 'VD: Bé Bắp, Chi 2...',
              ),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<SpaceAccessLevel>(
              initialValue: accessLevel,
              decoration: const InputDecoration(labelText: 'Cấp quyền'),
              items: SpaceAccessLevelX.optionsFor(targetSpace)
                  .map((lvl) => DropdownMenuItem(
                        value: lvl,
                        child: Text(lvl.labelFor(targetSpace)),
                      ))
                  .toList(),
              onChanged: (v) {
                if (v != null) setFormState(() => accessLevel = v);
              },
            ),
            const SizedBox(height: 14),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Số điện thoại (tùy chọn)',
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
        phone: created!.phone,
        groupLabel: targetSpace == AppSpace.clan
            ? 'Ban quản trị & Thành viên họ'
            : 'Thành viên trong nhà',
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
        : all.where((c) {
            final q = _query.trim().toLowerCase();
            return c.name.toLowerCase().contains(q) ||
                c.relation.toLowerCase().contains(q);
          }).toList();

    // Preserve group ordering
    final groups = <String, List<MemberCandidate>>{};
    for (final c in filtered) {
      groups.putIfAbsent(c.groupLabel, () => []).add(c);
    }

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.94,
      expand: false,
      builder: (ctx, scrollCtrl) => Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppTheme.muted(context).withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (widget.allowClear && _selectedIds.isNotEmpty)
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(<MemberCandidate>[]),
                    child: const Text('Bỏ chọn'),
                  ),
                if (widget.multiSelect)
                  FilledButton(
                    onPressed: () {
                      final chosen = all
                          .where((c) => _selectedIds.contains(c.id))
                          .toList();
                      Navigator.of(context).pop(chosen);
                    },
                    child: Text('Xong (${_selectedIds.length})'),
                  ),
              ],
            ),
          ),
          if (all.length > 5)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: TextField(
                decoration: InputDecoration(
                  hintText: 'Tìm theo tên hoặc mối quan hệ...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
          Expanded(
            child: ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              children: [
                for (final entry in groups.entries) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
                    child: Text(
                      entry.key,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.muted(context),
                      ),
                    ),
                  ),
                  for (final c in entry.value)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _buildCandidateTile(context, c),
                    ),
                ],
                if (groups.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: Text(
                        'Không tìm thấy thành viên phù hợp.',
                        style: TextStyle(color: AppTheme.muted(context)),
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _addQuickMember,
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                  label: const Text('Thêm thành viên mới'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                  ),
                ),
              ],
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

    return SoftSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: Border.all(
        color: isSelected
            ? AppTheme.primaryEmerald
            : (AppTheme.isDark(context)
                    ? const Color(0xFF334155)
                    : AppTheme.borderNeutral),
        width: isSelected ? 1.6 : 1,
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
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  c.phone.isNotEmpty
                      ? '${c.relation} • ${c.phone}'
                      : c.relation,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppTheme.muted(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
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

/// Verifies biometric or security PIN before opening sensitive notes or protected records.
/// Reuses the exact same PIN & biometric toggle configured in Settings -> Bảo mật.
Future<bool> verifySensitiveAccess(
  BuildContext context,
  FamilyHubState state, {
  String title = 'Xác thực nội dung nhạy cảm',
  String subtitle =
      'Nhập mã PIN bảo mật để xem nội dung này (cùng mã PIN với Két Giấy Tờ):',
}) async {
  if (state.appSettings.biometricVaultEnabled) {
    final res = await state.cryptoService.authenticateBiometric();
    if (!context.mounted) return false;
    if (res.authenticated) {
      return true;
    }
    if (res.supported) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Xác thực sinh trắc học chưa khớp hoặc đã hủy.'),
        ),
      );
      return false;
    }
  }

  if (!context.mounted) return false;
  final pinCtrl = TextEditingController();
  final expectedPin = state.appSettings.vaultPin;
  String? errorText;

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (dialogCtx, setDialogState) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.lock_rounded, color: AppTheme.accentIndigo, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(subtitle, style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 12),
            TextField(
              controller: pinCtrl,
              obscureText: true,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Mã PIN bảo mật',
                errorText: errorText,
              ),
              onSubmitted: (_) {
                if (pinCtrl.text.trim() == expectedPin) {
                  Navigator.of(ctx).pop(true);
                } else {
                  setDialogState(() => errorText = 'Mã PIN chưa chính xác.');
                }
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () {
              if (pinCtrl.text.trim() == expectedPin) {
                Navigator.of(ctx).pop(true);
              } else {
                setDialogState(() => errorText = 'Mã PIN chưa chính xác.');
              }
            },
            child: const Text('Xác nhận'),
          ),
        ],
      ),
    ),
  );
  return ok == true;
}
