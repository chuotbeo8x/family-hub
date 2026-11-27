# Cách giải chuẩn (Patterns)

Một vấn đề — một cách giải. Trước khi viết mới, xem bảng này.

## Giao diện

| Vấn đề | Cách giải chuẩn | File |
|---|---|---|
| Khoảng cách, lề, đệm | `HubSpacing.xxs/xs/sm/md/lg/xl` (4/8/12/16/24/32), `HubGap.xs` thay `SizedBox(height: 10)` | `core/theme/app_theme.dart`, `core/widgets/hub_components.dart` |
| Thân trang cuộn (lề 16, màn rộng căn giữa 720, đệm đáy khi có nút nổi) | `HubPage` hoặc `hubPagePadding(context, hasFab: true)` | `core/widgets/hub_components.dart` |
| Một mục có tiêu đề + "Xem tất cả" | `HubSection` (hoặc `SectionHeader` nếu tự xếp) | `core/widgets/hub_components.dart` |
| Cỡ chữ | `Theme.of(context).textTheme` (12/14/16/20/24); không tự đặt `fontSize` | `core/theme/app_theme.dart` |
| Màu nhấn dùng làm chữ (đọc được ở chế độ tối) | `AppTheme.accentText(context, color)` | `core/theme/app_theme.dart` |
| Chữ trên nền nhạt cùng màu (nhãn, nút tonal) | `AppTheme.onAccentTint(context, color)` | `core/theme/app_theme.dart` |
| Nút nền màu chữ trắng với màu tuỳ ý | `AppTheme.readableOnWhiteText(color)` | `core/theme/app_theme.dart` |
| Danh sách trống | `HubEmptyState` (một câu + nút làm việc đầu tiên) | `core/widgets/hub_components.dart` |
| Thông báo ngắn, Hoàn tác, Thử lại | `showHubSnackBar(context, msg, onUndo: …)` hoặc `actionLabel: 'Thử lại', onAction: …` | `core/widgets/hub_components.dart` |
| Xoá có thể khôi phục | `deleteWithUndo(context, state: state, message: 'Đã xoá …', delete: …)` | `core/widgets/hub_components.dart` |
| Lọc theo Cá nhân/Gia đình/Dòng họ | `HubSpaceFilterBar` (ô "Tất cả" + 3 ô, giữ kiểu này — DEC-025) | `core/widgets/hub_components.dart` |
| Danh sách nhiều mục cùng loại (thông báo…) | Chia mục bằng `SectionHeader`, một `SoftSurfaceCard` mỗi mục, các dòng ngăn bằng `Divider(indent: 64)`; gom ≥2 mục cùng loại thành một dòng mở ra (`groupNotifications`) | `features/inbox/presentation/notification_grouping.dart` |
| Xoá không hoàn tác được | `confirmDeleteDialog` (nút "Xoá vĩnh viễn", "Giữ lại"), nói rõ mất gì | `core/widgets/hub_components.dart` |
| Form thêm/sửa | `openFullScreenForm` — một nút Lưu ghim đáy, chống bấm 2 lần | `core/widgets/hub_components.dart` |
| Chữ cái avatar | `personInitials(name)` / `PersonMonogramAvatar` | `core/widgets/hub_components.dart` |
| Tiền | `formatVnd(x)` → "21.030.000 đ"; `formatVndDigits(x)` → "21.030.000" | `core/utils/money_format.dart` |

## Thuật ngữ

Xem bảng đề xuất ở `docs/ui-audit/2026-11-27-ui-audit.md` mục 5 (sẽ chốt khi làm Đợt 4).
