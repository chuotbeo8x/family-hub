/// Bảng báo "đã chạm giới hạn miễn phí" (DEC-034) và lối tắt kiểm trước khi
/// làm một việc sẽ bị máy chủ chặn.
library;

import 'package:flutter/material.dart';

import '../cloud/cloud_scope.dart';
import '../cloud/usage_limits.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'hub_components.dart';

/// Báo đã chạm giới hạn: đủ gì, rồi một nút đóng. Không ai mất dữ liệu.
Future<void> showUsageLimitSheet(BuildContext context, LimitHit hit) {
  return showHubSheet<void>(
    context: context,
    title: hit.title,
    builder: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(hit.message, style: HubText.body(ctx)),
        HubGap.md,
        HubButton(
          label: 'Đã hiểu',
          expand: true,
          size: HubButtonSize.lg,
          onPressed: () => Navigator.of(ctx).pop(),
        ),
      ],
    ),
  );
}

/// Kiểm giới hạn trước khi làm việc. Chạm giới hạn thì hiện bảng báo và trả
/// true (người gọi dừng lại). Không có máy chủ hoặc chưa biết thì trả false.
Future<bool> stopIfOverLimit(
  BuildContext context,
  Future<LimitHit?> Function(UsageLimitsService limits) check,
) async {
  final limits = CloudScope.maybeOf(context)?.usageLimits;
  if (limits == null) return false;
  final hit = await check(limits);
  if (hit == null) return false;
  if (context.mounted) await showUsageLimitSheet(context, hit);
  return true;
}

/// Quỹ họ, Khuyến học: họ chưa bật gói Dòng họ thì chỉ xem (máy chủ chặn ghi).
LimitHit clanModuleLockedHit(String moduleName) => LimitHit(
      title: '$moduleName có trong gói Dòng họ',
      message: 'Họ chưa bật gói nên chỉ xem được dữ liệu đã có. '
          'Liên hệ người quản lý app để mở.',
    );

/// Họ đã lên máy chủ mà chưa bật gói Dòng họ: hiện bảng báo, trả true để
/// người gọi không mở form thêm/sửa. Chưa biết (mất mạng…) thì không chặn.
Future<bool> stopIfClanModuleLocked(
  BuildContext context,
  String moduleName,
) async {
  final cid = FamilyHubScope.maybeOf(context)?.cloudClanId;
  final limits = CloudScope.maybeOf(context)?.usageLimits;
  if (cid == null || limits == null) return false;
  if (await limits.isClanPaid(cid) != false) return false;
  if (context.mounted) {
    await showUsageLimitSheet(context, clanModuleLockedHit(moduleName));
  }
  return true;
}

/// Dòng "Chỉ xem" đầu màn Quỹ họ / Khuyến học khi họ chưa bật gói.
class ClanModuleLockedBanner extends StatefulWidget {
  const ClanModuleLockedBanner({super.key, required this.moduleName});

  final String moduleName;

  @override
  State<ClanModuleLockedBanner> createState() => _ClanModuleLockedBannerState();
}

class _ClanModuleLockedBannerState extends State<ClanModuleLockedBanner> {
  Future<bool?>? _paid;
  String? _forClan;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final cid = FamilyHubScope.maybeOf(context)?.cloudClanId;
    if (cid == _forClan && _paid != null) return;
    _forClan = cid;
    final limits = CloudScope.maybeOf(context)?.usageLimits;
    _paid = (cid == null || limits == null)
        ? Future.value(null)
        : limits.isClanPaid(cid);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool?>(
        future: _paid,
        builder: (context, snap) {
          if (snap.data != false) return const SizedBox.shrink();
          final role = HubColors.warning(context);
          return Padding(
            padding: const EdgeInsets.only(bottom: HubSpacing.md),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(HubSpacing.sm),
              decoration: BoxDecoration(
                color: role.tint,
                borderRadius: HubRadius.smAll,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.visibility_outlined,
                      size: 20, color: role.onTint),
                  HubGap.xs,
                  Expanded(
                    child: Text(
                      'Chỉ xem: ${widget.moduleName} có trong gói Dòng họ. '
                      'Liên hệ người quản lý app để mở.',
                      style: HubText.bodySmall(context)
                          .copyWith(color: role.onTint),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
}
