import 'package:flutter/material.dart';

import '../l10n/app_locale.dart';
import '../theme/app_theme.dart';
import 'hub_components.dart';

/// Nguồn ảnh đại diện người dùng chọn trong sheet (L-003).
enum AvatarSourceChoice { camera, gallery, accountPhoto, remove }

/// Sheet chọn ảnh đại diện dùng chung: Chụp ảnh, Chọn từ thư viện,
/// Dùng ảnh tài khoản Google (khi có), Xoá ảnh (chữ đỏ, khi đang có ảnh).
Future<AvatarSourceChoice?> pickAvatarSource(
  BuildContext context, {
  required bool hasAvatar,
  bool canUseAccountPhoto = false,
}) {
  return showHubActionSheet<AvatarSourceChoice>(
    context: context,
    title: context.l10n.settingsProfilePhoto,
    actions: [
      HubSheetAction(
        AvatarSourceChoice.camera,
        context.l10n.vaultTakePhoto,
        Icons.photo_camera_outlined,
      ),
      HubSheetAction(
        AvatarSourceChoice.gallery,
        context.l10n.avatarFromLibrary,
        Icons.photo_library_outlined,
      ),
      if (canUseAccountPhoto)
        HubSheetAction(
          AvatarSourceChoice.accountPhoto,
          context.l10n.avatarUseGoogle,
          Icons.account_circle_outlined,
        ),
      if (hasAvatar)
        HubSheetAction(
          AvatarSourceChoice.remove,
          context.l10n.applianceDeletePhoto,
          Icons.delete_outline_rounded,
          danger: true,
        ),
    ],
  );
}

/// Ảnh đại diện bấm được để đổi ảnh, có huy hiệu máy ảnh nhỏ ở góc.
class EditableAvatar extends StatelessWidget {
  const EditableAvatar({
    super.key,
    required this.name,
    required this.avatarPath,
    required this.onTap,
    this.size = 64,
    this.startColor = AppTheme.primaryEmerald,
    this.endColor = AppTheme.primaryEmeraldDark,
  });

  final String name;
  final String? avatarPath;
  final VoidCallback? onTap;
  final double size;
  final Color startColor;
  final Color endColor;

  @override
  Widget build(BuildContext context) {
    final avatar = PersonMonogramAvatar(
      name: name,
      avatarPath: avatarPath,
      size: size,
      startColor: startColor,
      endColor: endColor,
    );
    if (onTap == null) return avatar;
    final badge = (size * 0.34).clamp(20.0, 30.0);
    return Semantics(
      button: true,
      label: context.l10n.avatarChange,
      child: HubClickable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(size),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            avatar,
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                width: badge,
                height: badge,
                decoration: BoxDecoration(
                  color: AppTheme.primaryEmerald,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Theme.of(context).colorScheme.surface,
                    width: 2,
                  ),
                ),
                child: Icon(
                  Icons.photo_camera_rounded,
                  size: badge * 0.55,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
