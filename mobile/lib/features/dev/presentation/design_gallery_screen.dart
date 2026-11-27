import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';

/// Every token and shared component on one page, for checking the design
/// system in light/dark mode and with large text. Only reachable in debug
/// builds (Cài đặt → Nâng cao), and used by the golden test.
class DesignGalleryScreen extends StatelessWidget {
  const DesignGalleryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bộ sưu tập giao diện')),
      body: const DesignGalleryBody(),
    );
  }
}

/// Body of [DesignGalleryScreen], separate so tests can pump it alone.
class DesignGalleryBody extends StatelessWidget {
  const DesignGalleryBody({super.key});

  @override
  Widget build(BuildContext context) {
    final roles = <String, HubColorRole>{
      'Chính': HubColors.primary(context),
      'Thành công': HubColors.success(context),
      'Cảnh báo': HubColors.warning(context),
      'Nguy hiểm': HubColors.danger(context),
      'Thông tin': HubColors.info(context),
      'Trung tính': HubColors.neutral(context),
    };

    return HubPage(
      children: [
        // ---- Colours
        HubSection(
          title: 'Màu theo ý nghĩa',
          spaceBefore: false,
          child: Wrap(
            spacing: HubSpacing.xs,
            runSpacing: HubSpacing.xs,
            children: [
              for (final e in roles.entries)
                StatusPill.role(label: e.key, role: e.value, icon: Icons.circle),
            ],
          ),
        ),

        // ---- Type
        HubSection(
          title: 'Chữ',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Số lớn 24', style: HubText.display(context)),
              Text('Tiêu đề màn hình 20', style: HubText.heading(context)),
              Text('Tiêu đề thẻ 16', style: HubText.title(context)),
              Text('Tiêu đề nhỏ 14', style: HubText.subtitle(context)),
              Text('Chữ đọc 16 — nội dung chính', style: HubText.body(context)),
              Text('Chữ phụ 14 — mô tả', style: HubText.bodySmall(context)),
              Text('Chú thích 12 · Gia đình · 08:00',
                  style: HubText.caption(context)),
            ],
          ),
        ),

        // ---- Spacing & radius
        HubSection(
          title: 'Khoảng cách và bo góc',
          child: Wrap(
            spacing: HubSpacing.sm,
            runSpacing: HubSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              for (final (name, v) in [
                ('4', HubSpacing.xxs),
                ('8', HubSpacing.xs),
                ('12', HubSpacing.sm),
                ('16', HubSpacing.md),
                ('24', HubSpacing.lg),
                ('32', HubSpacing.xl),
              ])
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: v,
                      height: v,
                      color: HubColors.primary(context).fg,
                    ),
                    HubGap.xxs,
                    Text(name, style: HubText.caption(context)),
                  ],
                ),
              for (final (name, r) in [
                ('8', HubRadius.xsAll),
                ('12', HubRadius.smAll),
                ('16', HubRadius.mdAll),
                ('24', HubRadius.lgAll),
              ])
                Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: HubColors.neutral(context).tint,
                    borderRadius: r,
                  ),
                  child: Text(name, style: HubText.caption(context)),
                ),
            ],
          ),
        ),

        // ---- Buttons
        HubSection(
          title: 'Nút',
          child: Wrap(
            spacing: HubSpacing.xs,
            runSpacing: HubSpacing.xs,
            children: [
              HubButton(label: 'Lưu', onPressed: () {}),
              HubButton(
                label: 'Thêm',
                icon: Icons.add_rounded,
                kind: HubButtonKind.secondary,
                onPressed: () {},
              ),
              HubButton(
                label: 'Để sau',
                kind: HubButtonKind.text,
                onPressed: () {},
              ),
              HubButton(
                label: 'Xoá vĩnh viễn',
                kind: HubButtonKind.danger,
                onPressed: () {},
              ),
              const HubButton(label: 'Đang lưu', onPressed: null, loading: true),
              const HubButton(label: 'Chưa bấm được', onPressed: null),
            ],
          ),
        ),

        // ---- Cards & list
        HubSection(
          title: 'Thẻ và danh sách',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SoftSurfaceCard(
                child: Text('Thẻ thường', style: HubText.body(context)),
              ),
              HubGap.sm,
              SoftSurfaceCard(
                role: HubColors.danger(context),
                child: Text('Thẻ khẩn cấp',
                    style: HubText.body(context)
                        .copyWith(color: HubColors.danger(context).onTint)),
              ),
              HubGap.sm,
              HubListGroup(
                children: [
                  HubListRow(
                    icon: Icons.medication_rounded,
                    iconColor: AppTheme.loveRose,
                    title: 'Thuốc sáng · 08:00',
                    subtitle: 'Ông Nội · 1 viên Amlodipine',
                    meta: 'Gia đình · Hôm nay',
                    unread: true,
                    trailing: HubButton(
                      label: 'Đã uống',
                      size: HubButtonSize.sm,
                      kind: HubButtonKind.secondary,
                      onPressed: () {},
                    ),
                  ),
                  const HubListRow(
                    icon: Icons.receipt_long_rounded,
                    iconColor: AppTheme.accentSky,
                    title: 'Internet · hạn ngày 28',
                    meta: 'Gia đình',
                  ),
                ],
              ),
              HubGap.sm,
              HubSkeleton.list(count: 2),
            ],
          ),
        ),

        // ---- Feedback
        HubSection(
          title: 'Trạng thái',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const HubOfflineBar(pendingCount: 2),
              HubGap.sm,
              HubEmptyState(
                icon: Icons.inbox_rounded,
                title: 'Chưa có thông báo nào',
                subtitle: 'Lịch giỗ, giờ uống thuốc sẽ hiện ở đây.',
                actionLabel: 'Thêm lịch',
                onAction: () {},
              ),
            ],
          ),
        ),

        // ---- Inputs
        const HubSection(
          title: 'Ô nhập',
          child: Column(
            children: [
              HubTextField(label: 'Tên việc', hint: 'Ví dụ: đi chợ'),
              SizedBox(height: HubSpacing.sm),
              HubTextField(
                label: 'Ghi chú',
                optional: true,
                icon: Icons.notes_rounded,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
