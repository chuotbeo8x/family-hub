import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/widgets/usage_limit_sheet.dart';
import '../../../core/cloud/usage_limits.dart';
import '../../../core/cloud/cloud_family_service.dart';
import '../../../core/cloud/cloud_scope.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_select.dart';
import '../../onboarding/presentation/sign_in_screen.dart'
    show cloudErrorMessage;

String _two(int n) => n.toString().padLeft(2, '0');

/// Không gian > Gia đình: mời người vào nhà (chỉ quản trị, khi nhà đã lên
/// máy chủ và phiên còn hạn). Tách khỏi thẻ tài khoản (L-001).
class FamilyInviteSection extends StatefulWidget {
  const FamilyInviteSection({super.key, this.embedded = false});

  /// Nằm trong màn khác đã có tiêu đề riêng (bước Mời của luồng bắt đầu):
  /// bỏ tiêu đề "Mời người vào nhà" và khoảng trống cuối.
  final bool embedded;

  @override
  State<FamilyInviteSection> createState() => _FamilyInviteSectionState();
}

class _FamilyInviteSectionState extends State<FamilyInviteSection> {
  String _invitePresetLevel = 'member';
  String? _targetPersonId;
  bool _inviteBusy = false;

  Widget _oneLine(String text, TextStyle style) => Text(
        text,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: style,
      );

  void _snack(String message) {
    if (mounted) showHubSnackBar(context, message);
  }

  /// Hồ sơ có thể gắn sẵn vào mã. Mã Thành viên bỏ người đã có tài khoản
  /// nối vào, để không ai vào trùng hồ sơ của người khác (L-006).
  List<HubSelectOption<String>> _targetCandidateOptions(
    FamilyHubState state, {
    required bool forMember,
  }) {
    final myPid = state.myPersonId;
    final members = state.spaceSettings(AppSpace.family).members;
    final options = <HubSelectOption<String>>[];
    final seen = <String>{};
    for (final m in members) {
      final pid = m.effectivePersonId;
      if (pid.isEmpty || pid == myPid || !seen.add(pid)) continue;
      final person = state.personForId(pid);
      if (person != null && !person.isAlive) continue;
      if (forMember &&
          person != null &&
          person.lifecycleStatus == PersonLifecycleStatus.claimed) {
        continue;
      }
      final displayName = (person != null && person.fullName.trim().isNotEmpty)
          ? person.fullName.trim()
          : m.name.trim();
      if (displayName.isEmpty) continue;
      final rel = state.relativeRelationFor(pid, fallback: m.relation).trim();
      options.add(
        HubSelectOption<String>(
          value: pid,
          label: displayName,
          subtitle: rel.isNotEmpty ? rel : null,
          icon: Icons.person_rounded,
        ),
      );
    }
    return options;
  }

  Future<void> _createInvite(CloudServices cloud, FamilyHubState state) async {
    if (_inviteBusy) return;
    setState(() => _inviteBusy = true);
    try {
      final isSenior = _invitePresetLevel == 'senior';
      final options = _targetCandidateOptions(state, forMember: !isSenior);
      final validTargetId = options.any((o) => o.value == _targetPersonId)
          ? _targetPersonId
          : null;
      String? targetName;
      if (validTargetId != null) {
        for (final o in options) {
          if (o.value == validTargetId) {
            targetName = o.label;
            break;
          }
        }
      }
      // Máy ông bà không tính vào số người của nhà.
      final fid = state.cloudFamilyId;
      if (!isSenior &&
          fid != null &&
          await stopIfOverLimit(
              context, (l) => l.checkInvite(LimitSpace.family, fid))) {
        return;
      }
      if (isSenior) {
        await cloud.family.createInviteCode(
          ttl: const Duration(minutes: 30),
          maxUses: 1,
          presetLevel: 'senior',
          targetPersonId: validTargetId,
          targetName: targetName,
        );
      } else {
        await cloud.family.createInviteCode(
          ttl: const Duration(days: 7),
          presetLevel: 'member',
          targetPersonId: validTargetId,
          targetName: targetName,
        );
      }
    } catch (e) {
      _snack(cloudErrorMessage(e));
    } finally {
      if (mounted) setState(() => _inviteBusy = false);
    }
  }

  String _expiryText(DateTime d) {
    return 'Hạn dùng đến ${_two(d.day)}/${_two(d.month)}/${d.year}';
  }

  Future<void> _copyInvite(ActiveInviteCode invite) async {
    await Clipboard.setData(ClipboardData(text: invite.code));
    HubHaptics.selection();
    _snack('Đã sao chép mã ${invite.code}');
  }

  Future<void> _shareInvite(ActiveInviteCode invite) async {
    final text = invite.presetLevel == 'senior'
        ? 'Mã ghép máy Gia Ký${invite.targetName != null ? ' cho ${invite.targetName}' : ''}: ${invite.code}. Mở Gia Ký, chọn "Máy của ông bà" rồi nhập mã (dùng trong 30 phút).'
        : 'Mã vào nhà trên Gia Ký${invite.targetName != null ? ' cho ${invite.targetName}' : ''}: ${invite.code}. Mở Gia Ký, bấm "Bắt đầu", chọn "Tôi có mã mời". ${_expiryText(invite.expiresAt)}.';
    await SharePlus.instance.share(ShareParams(
      text: text,
      subject: invite.presetLevel == 'senior'
          ? 'Mã ghép máy Ông/Bà'
          : 'Mã mời vào nhà',
    ));
  }

  @override
  Widget build(BuildContext context) {
    final cloud = CloudScope.maybeOf(context);
    final state = FamilyHubScope.of(context);
    final expired = state.cloudSessionExpired ||
        cloud == null ||
        cloud.auth.currentUser == null;
    final isAdmin = state.authAccount.cloudLevel == 'admin';
    if (cloud == null || !state.isCloudBound || expired || !isAdmin) {
      return const SizedBox.shrink();
    }
    final isSenior = _invitePresetLevel == 'senior';
    final targetOptions = _targetCandidateOptions(state, forMember: !isSenior);
    final validTargetId = targetOptions.any((o) => o.value == _targetPersonId)
        ? _targetPersonId
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.embedded) ...[
          const SectionHeader(title: 'Mời người vào nhà'),
          const SizedBox(height: HubSpacing.xs),
        ],
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HubChoiceChips<String>(
                label: 'Loại mã mời',
                value: _invitePresetLevel,
                options: const [
                  HubSelectOption(
                    value: 'member',
                    label: 'Thành viên',
                    icon: Icons.group_add_rounded,
                  ),
                  HubSelectOption(
                    value: 'senior',
                    label: 'Máy của ông bà',
                    icon: Icons.elderly_rounded,
                  ),
                ],
                onChanged: (v) => setState(() {
                  _invitePresetLevel = v;
                  _targetPersonId = null;
                }),
              ),
              if (targetOptions.isNotEmpty) ...[
                const SizedBox(height: HubSpacing.sm),
                HubSelectField<String>(
                  label: isSenior
                      ? 'Hồ sơ ông bà (tuỳ chọn)'
                      : 'Gắn với hồ sơ (tuỳ chọn)',
                  placeholder: isSenior
                      ? 'Tự tạo hồ sơ mới khi ghép'
                      : 'Người vào tự có hồ sơ mới',
                  value: validTargetId,
                  allowClear: true,
                  clearLabel: 'Không gắn sẵn hồ sơ',
                  leadingIcon:
                      isSenior ? Icons.elderly_rounded : Icons.person_rounded,
                  options: targetOptions,
                  onChanged: (v) => setState(() => _targetPersonId = v),
                ),
              ],
              const SizedBox(height: HubSpacing.sm),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.accentText(
                    context,
                    Theme.of(context).colorScheme.primary,
                  ),
                  minimumSize: const Size(double.infinity, 48),
                ),
                icon: _inviteBusy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.person_add_alt_1_rounded, size: 18),
                label: hubButtonLabel('Tạo mã mời'),
                onPressed:
                    _inviteBusy ? null : () => _createInvite(cloud, state),
              ),
              ValueListenableBuilder<ActiveInviteCode?>(
                valueListenable: cloud.family.activeInviteListenable,
                builder: (context, _, __) {
                  final active = cloud.family.activeInvite;
                  if (active == null) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: HubSpacing.sm),
                    child: _inviteBox(context, active),
                  );
                },
              ),
            ],
          ),
        ),
        if (!widget.embedded) const SizedBox(height: HubSpacing.md),
      ],
    );
  }

  Widget _inviteBox(BuildContext context, ActiveInviteCode invite) {
    final isSenior = invite.presetLevel == 'senior';
    final meta = isSenior
        ? 'Máy của ông bà${invite.targetName != null ? ' · ${invite.targetName}' : ''} · Dùng trong 30 phút'
        : '${invite.targetName != null ? 'Cho ${invite.targetName} · ' : ''}${_expiryText(invite.expiresAt)}';
    return Container(
      padding: const EdgeInsets.all(HubSpacing.sm),
      decoration: BoxDecoration(
        color: AppTheme.tintSurface(context, AppTheme.primaryEmerald),
        borderRadius: HubRadius.smAll,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    invite.code,
                    key: const ValueKey('invite_code'),
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: HubFontSize.display,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 4,
                      color: AppTheme.ink(context),
                    ),
                  ),
                ),
                const SizedBox(height: HubSpacing.xxs),
                _oneLine(
                  meta,
                  TextStyle(
                    fontSize: HubFontSize.caption,
                    color: AppTheme.muted(context),
                  ),
                ),
              ],
            ),
          ),
          IconButton.filledTonal(
            tooltip: 'Sao chép mã',
            icon: const Icon(Icons.copy_rounded, size: 20),
            onPressed: () => _copyInvite(invite),
          ),
          const SizedBox(width: HubSpacing.xxs),
          IconButton.filledTonal(
            tooltip: 'Chia sẻ mã',
            icon: const Icon(Icons.share_rounded, size: 20),
            onPressed: () => _shareInvite(invite),
          ),
        ],
      ),
    );
  }
}
