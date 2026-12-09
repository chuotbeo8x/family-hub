import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/widgets/usage_limit_sheet.dart';
import '../../../core/cloud/usage_limits.dart';
import '../../../core/cloud/cloud_scope.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../onboarding/presentation/sign_in_screen.dart' show cloudErrorMessage;
import '../data/genealogy_state.dart';

// Ghép người trên cây họ với tài khoản thật: mời đúng người, nhận lại hồ sơ
// của mình, và quản trị gắn tay.

/// Thành viên có tài khoản trong họ (id `cm_<uid>`) đang gắn với [personId].
SpaceMember? clanAccountForPerson(FamilyHubState state, String personId) {
  if (personId.isEmpty) return null;
  for (final m in state.spaceSettings(AppSpace.clan).members) {
    if (m.id.startsWith('cm_') && m.effectivePersonId == personId) return m;
  }
  return null;
}

/// Quản trị hoặc biên tập chi được mời [member] vào app khi người đó còn
/// sống và chưa có tài khoản nào gắn vào.
bool canInvitePersonToClan(FamilyHubState state, ClanMember member) {
  if (!state.isClanCloudBound || !member.isAlive) return false;
  final level = state.authAccount.cloudClanLevel;
  if (level != 'admin' && level != 'manager') return false;
  if (!state.canEditTreePerson(member.id)) return false;
  return clanAccountForPerson(state, member.id) == null;
}

/// Tạo mã mời họ gắn sẵn [member] (dùng một lần, hạn 14 ngày) rồi hiện mã
/// để sao chép hoặc gửi đi. Người vào bằng mã này được nối thẳng vào đúng
/// hồ sơ trên cây, không phải đoán theo tên.
Future<void> invitePersonToClan(BuildContext context, ClanMember member) async {
  final clan = CloudScope.maybeOf(context)?.clan;
  if (clan == null) {
    showHubSnackBar(context, 'Cần đăng nhập và vào họ trên mạng trước.');
    return;
  }
  final cid = FamilyHubScope.of(context).cloudClanId;
  if (cid != null &&
      await stopIfOverLimit(
          context, (l) => l.checkInvite(LimitSpace.clan, cid))) {
    return;
  }
  if (!context.mounted) return;
  String code;
  try {
    code = await clan.createClanInvite(
      maxUses: 1,
      targetPersonId: member.id,
    );
  } catch (e) {
    if (context.mounted) showHubSnackBar(context, cloudErrorMessage(e));
    return;
  }
  if (!context.mounted) return;
  final shareText = 'Mã vào dòng họ trên Gia Ký cho ${member.name}: $code. '
      'Mở Gia Ký, bấm "Bắt đầu", chọn "Tôi có mã mời". '
      'Mã dùng một lần, hạn 14 ngày.';
  await showHubAdaptiveSheet<void>(
    context: context,
    dialogMaxWidth: 420,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
            HubSpacing.lg, HubSpacing.md, HubSpacing.lg, HubSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!ctx.hubUsesDialogOverlay) ...[
              const HubSheetHandle(),
              const SizedBox(height: HubSpacing.md),
            ],
            Text(
              'Mời ${member.name} vào app',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: HubFontSize.title,
                fontWeight: FontWeight.w700,
                color: AppTheme.ink(ctx),
              ),
            ),
            const SizedBox(height: HubSpacing.xs),
            Text(
              'Người này nhập mã khi vào họ là được nối thẳng vào hồ sơ '
              'trên cây. Mã dùng một lần, hạn 14 ngày.',
              style: TextStyle(
                  fontSize: HubFontSize.small, color: AppTheme.muted(ctx)),
            ),
            const SizedBox(height: HubSpacing.md),
            Container(
              padding: const EdgeInsets.symmetric(vertical: HubSpacing.md),
              decoration: BoxDecoration(
                color: AppTheme.subtleBg(ctx),
                borderRadius: HubRadius.smAll,
              ),
              alignment: Alignment.center,
              child: SelectableText(
                code,
                style: TextStyle(
                  fontSize: HubFontSize.heading,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 4,
                  color: AppTheme.ink(ctx),
                ),
              ),
            ),
            const SizedBox(height: HubSpacing.md),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Sao chép', maxLines: 1, softWrap: false),
                    ),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: code));
                      HubHaptics.selection();
                      if (ctx.mounted) {
                        showHubSnackBar(ctx, 'Đã sao chép mã $code');
                      }
                    },
                  ),
                ),
                const SizedBox(width: HubSpacing.xs),
                Expanded(
                  child: FilledButton.icon(
                    icon: const Icon(Icons.share_rounded, size: 18),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Gửi mã', maxLines: 1, softWrap: false),
                    ),
                    onPressed: () => SharePlus.instance.share(ShareParams(
                      text: shareText,
                      subject: 'Mã mời vào dòng họ',
                    )),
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

/// Kết quả khi tự chọn mình là một người trên cây họ.
enum SelfClaimOutcome { notCloud, same, taken, sent, invalid }

/// Đã vào họ trên mạng mà chọn mình là một người khác trên cây: không đổi
/// ngay (máy chủ vẫn gắn người cũ) mà tạo yêu cầu để quản trị duyệt.
SelfClaimOutcome submitSelfClaim(FamilyHubState state, String personId) {
  if (!state.isClanCloudBound) return SelfClaimOutcome.notCloud;
  if (personId == state.myClanPersonId) return SelfClaimOutcome.same;
  final target = state.genealogy.findMember(personId);
  final uid = state.authAccount.cloudUid;
  if (target == null || uid == null || uid.isEmpty) {
    return SelfClaimOutcome.invalid;
  }
  final owner = clanAccountForPerson(state, personId);
  if (owner != null && owner.id != 'cm_$uid') return SelfClaimOutcome.taken;
  state.submitClanClaimRequest(
    targetPersonId: personId,
    targetPersonName: target.name,
    requesterAccountId: uid,
    requesterName: state.userProfile.fullName.trim(),
    requesterPhone: state.userProfile.phone.trim(),
    matchReason:
        'Tự chọn là "${target.name}" trên cây gia phả — chờ quản trị duyệt',
  );
  return SelfClaimOutcome.sent;
}

/// Như [submitSelfClaim], kèm thông báo. Trả về true nếu đã xử lý xong
/// (không cần đổi trên máy nữa).
Future<bool> requestClaimTreePerson(
  BuildContext context,
  FamilyHubState state,
  String personId,
) async {
  final name = state.genealogy.findMember(personId)?.name ?? '';
  switch (submitSelfClaim(state, personId)) {
    case SelfClaimOutcome.notCloud:
    case SelfClaimOutcome.invalid:
      return false;
    case SelfClaimOutcome.same:
      return true;
    case SelfClaimOutcome.taken:
      showHubSnackBar(context, '$name đã có tài khoản khác gắn vào.');
      return true;
    case SelfClaimOutcome.sent:
      showHubSnackBar(
        context,
        'Đã gửi cho quản trị duyệt. Duyệt xong bạn sẽ là $name trên cây.',
        icon: Icons.outgoing_mail,
      );
      return true;
  }
}

/// Người trên cây không nối với ai (không cha mẹ, vợ chồng, con, cạnh nào):
/// thường là hồ sơ tự tạo khi vào họ mà chưa ghép được.
bool isStrayTreePerson(GenealogyState tree, String personId) {
  final m = tree.findMember(personId);
  if (m == null) return false;
  if (m.parentId != null ||
      m.motherId != null ||
      m.spouseId != null ||
      m.childrenIds.isNotEmpty) {
    return false;
  }
  if (tree.edges.any((e) => e.from == personId || e.to == personId)) {
    return false;
  }
  return !tree.members.any((o) =>
      o.id != personId &&
      (o.parentId == personId ||
          o.motherId == personId ||
          o.spouseId == personId ||
          o.childrenIds.contains(personId)));
}

/// Mã người trên cây mà tài khoản [uid] đang gắn ('' nếu chưa biết).
String clanPersonIdOfAccount(FamilyHubState state, String uid) {
  for (final m in state.spaceSettings(AppSpace.clan).members) {
    if (m.id == 'cm_$uid') return m.effectivePersonId;
  }
  return '';
}

/// Sau khi tài khoản chuyển sang [newPersonId]: hồ sơ cũ [oldPersonId] nếu
/// là người lẻ thì xoá khỏi cây, tránh một người hiện hai lần.
void dropStrayOldPerson(
  FamilyHubState state,
  String oldPersonId,
  String newPersonId,
) {
  if (oldPersonId.isEmpty || oldPersonId == newPersonId) return;
  if (!isStrayTreePerson(state.genealogy, oldPersonId)) return;
  if (!state.canEditTreePerson(oldPersonId)) return;
  state.genealogy.removeMember(oldPersonId);
}

/// Quản trị gắn tài khoản [uid] với người [personId] trên cây. Hồ sơ cũ
/// của tài khoản đó nếu là người lẻ (tạo thừa lúc vào họ) thì xoá đi.
Future<bool> linkClanAccountToPerson(
  BuildContext context,
  FamilyHubState state, {
  required String uid,
  required String oldPersonId,
  required String personId,
}) async {
  final clan = CloudScope.maybeOf(context)?.clan;
  if (clan == null) return false;
  final owner = clanAccountForPerson(state, personId);
  if (owner != null && owner.id != 'cm_$uid') {
    showHubSnackBar(context, 'Người này đã có tài khoản khác gắn vào.');
    return false;
  }
  try {
    await clan.setMemberPersonId(uid, personId);
  } catch (e) {
    if (context.mounted) showHubSnackBar(context, cloudErrorMessage(e));
    return false;
  }
  dropStrayOldPerson(state, oldPersonId, personId);
  return true;
}
