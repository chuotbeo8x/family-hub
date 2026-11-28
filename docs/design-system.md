# Design system — Family Hub

Mọi màn hình dùng **token có tên** và **component dùng chung** dưới đây, không gõ số hay mã màu trực tiếp. Đổi một quy tắc chỉ cần sửa một chỗ.

- Token: `mobile/lib/core/theme/app_theme.dart`
- Component: `mobile/lib/core/widgets/hub_components.dart` và `hub_kit.dart` (màn hình chỉ cần import `hub_components.dart`)
- Xem tất cả ở sáng/tối: **Cài đặt → Nâng cao → Bộ sưu tập giao diện** (chỉ bản debug) — `features/dev/presentation/design_gallery_screen.dart`
- Test: `test/ui_foundation_test.dart` (token, tương phản), `test/hub_kit_test.dart` (component), `test/design_gallery_golden_test.dart` (ảnh)
- Quyết định liên quan: DEC-025 (lưới 4, thang chữ, giữ thẻ chào, nút ẩn số tiền, bộ lọc 4 ô), DEC-027 (font Google Sans Flex, không emoji)

---

## 1. Token

### Màu theo ý nghĩa — `HubColors`
Chọn màu theo **ý nghĩa**, không theo sắc. Mỗi vai trò có 3 màu:

| Thuộc tính | Dùng cho |
|---|---|
| `fg` | Icon, chữ màu trên nền trang |
| `tint` | Nền nhạt (nhãn, thẻ nhấn) |
| `onTint` | Chữ trên `tint` |

| Vai trò | Khi nào |
|---|---|
| `HubColors.primary(context)` | Hành động chính, mục đang chọn |
| `HubColors.success(context)` | Đã xong, đã trả, còn sống |
| `HubColors.warning(context)` | Sắp đến hạn, cần chú ý |
| `HubColors.danger(context)` | Khẩn cấp, xoá, quá hạn |
| `HubColors.info(context)` | Thông tin trung lập có màu |
| `HubColors.neutral(context)` | Nhãn phụ không có ý nghĩa màu |
| `HubColors.accent(context, màu)` | Màu riêng của mô-đun (Thu chi, Y tế…) |

Mọi cặp đạt **4.5:1** ở cả sáng và tối (có test). Màu thô vẫn có trong `AppTheme` (ví dụ `AppTheme.primaryEmeraldDark`) nhưng chỉ dùng trong theme.

Hàm hỗ trợ: `AppTheme.accentText(context, màu)` (màu nhấn dùng làm chữ), `AppTheme.onAccentTint(context, màu)`, `AppTheme.readableOnWhiteText(màu)` (nền nút chữ trắng).

### Chữ — `HubText`, `HubFontSize`
Font: **Google Sans Flex** (OFL 1.1), đóng gói trong `assets/fonts/google_sans_flex/`, độ đậm 400 · 500 · 600 · 700 (đã cắt nhẹ hơn một chút, xem README trong thư mục font; đậm hơn 700 hiện như 700). Tên font: `AppTheme.fontFamily`. `Text` và `TextStyle(...)` thường tự lấy font từ theme; riêng `textStyle:` của nút và `labelStyle:` của thanh tab phải ghi `fontFamily: AppTheme.fontFamily`.

| Kiểu | Cỡ | Dùng cho |
|---|---|---|
| `HubText.display` | 24 | Số lớn, tiêu đề nổi bật |
| `HubText.heading` | 20 | Tiêu đề màn hình, bảng trượt |
| `HubText.title` | 16 đậm | Tiêu đề thẻ, dòng danh sách |
| `HubText.subtitle` | 14 đậm | Tiêu đề nhỏ |
| `HubText.body` | 16 | Chữ đọc chính |
| `HubText.bodySmall` | 14 | Chữ phụ, mô tả |
| `HubText.label` | 14 | Nút, chip |
| `HubText.caption` | 12, màu mờ | Dòng phụ "Gia đình · 08:00" |

Chỉ thêm `.copyWith(color: …)` khi cần đổi màu. Code cũ dùng `fontSize: HubFontSize.small` (12 · 14 · 16 · 18 · 20 · 24). Không có chữ dưới 12. Cỡ chữ = cài đặt điện thoại × "Cỡ chữ" trong app, tối đa 1,6 lần.

### Khoảng cách — `HubSpacing`, `HubGap`
4 · 8 · 12 · 16 · 24 · 32 (`xxs` · `xs` · `sm` · `md` · `lg` · `xl`), thêm `fabSafe` 88 (đáy danh sách có nút nổi) và `maxContentWidth` 720.

- Lề màn hình, đệm thẻ: `md` (16). Giữa thẻ: `sm` (12). Giữa mục: `lg` (24). Trong thẻ: `xxs`/`xs`/`sm`.
- Thân trang cuộn: `HubPage` hoặc `hubPagePadding(context)` — 16 trên điện thoại, căn giữa 720 trên tablet.
- `SizedBox(height: HubSpacing.xs)` trong cột; `HubGap.xs` là ô vuông, chỉ dùng khi chắc chắn không lệch hướng.

### Bo góc — `HubRadius`
8 (`xs`, ô lịch, nhãn nhỏ) · 12 (`sm`, nút, ô nhập) · 16 (`md`, thẻ) · 24 (`lg`, thẻ lớn, bảng trượt, hộp thoại) · `pill` (chip). Dạng `HubRadius.mdAll` cho `BorderRadius`.

### Độ nổi — `HubElevation`
`flat` (không bóng) · `card` (bóng nhẹ) · `raised` (bảng trượt, nút nổi). `HubElevation.cardOf(context)` tự bỏ bóng ở chế độ tối (dùng viền).

### Chuyển động — `HubMotion`
`fast` 150 ms · `normal` 200 ms · `slow` 250 ms · `curve` easeOutCubic. Dùng `HubMotion.of(context, HubMotion.normal)` để tự tắt khi điện thoại bật "Giảm chuyển động".

---

## 2. Component

| Component | Khi nào dùng | Ghi chú |
|---|---|---|
| `HubButton` | Mọi nút | `kind`: `primary` (một cái mỗi màn) · `secondary` · `text` · `danger`; `size`: `sm`/`md`/`lg` (≥ 44pt); hàm trả `Future` → tự hiện vòng xoay, chặn bấm 2 lần |
| `SoftSurfaceCard` / `HubCard` | Thẻ | `role:` để tô nền theo ý nghĩa (khẩn cấp); `semanticLabel:` cho thẻ bấm được |
| `HubListGroup` + `HubListRow` | Danh sách nhiều mục cùng loại | Dòng: icon · tiêu đề (đậm + chấm khi chưa đọc) · 1 dòng phụ · dòng chú thích · nút/⋮; `nested` cho dòng con; `highlight` chỉ cho khẩn cấp |
| `SectionHeader` / `HubSection` | Tiêu đề mục + "Xem tất cả" | Nút phụ ≥ 44pt |
| `StatusPill.role` / `HubPill` | Nhãn trạng thái nhỏ | Tối đa 2 nhãn mỗi thẻ |
| `HubSpaceFilterBar` | Lọc Cá nhân / Gia đình / Dòng họ | **Giữ kiểu ô "Tất cả" + 3 ô** (DEC-025) |
| `HubSegmentedBar` | Chọn 2–4 chế độ trên một hàng | Dùng thay `SegmentedButton` (Tuần/Tháng, Sáng/Tối, Khoản chi/thu) |
| `HubTextField` | Ô nhập | Nhãn luôn hiện; `optional: true` → "(tùy chọn)"; lỗi dưới ô, kiểm khi rời ô |
| `openFullScreenForm` | Form thêm/sửa | Một nút Lưu ghim đáy; xoá có Hoàn tác |
| `showHubSheet` | Bảng trượt | Tay kéo, tiêu đề, nút chính ghim đáy |
| `showHubActionSheet` | Menu "⋮ / …" | Bảng trượt dưới lên với các dòng to (`HubSheetAction`, `danger:` cho Xoá); không dùng menu thả xuống |
| `showHubDialog` | Hỏi một câu | Chỉ khi không hoàn tác được; nút ghi rõ việc |
| `confirmDeleteDialog` | Xoá không khôi phục | "Xoá vĩnh viễn" / "Giữ lại" |
| `deleteWithUndo` | Xoá khôi phục được | "Đã xoá · Hoàn tác" |
| `showHubSnackBar` | Thông báo ngắn | `onUndo` hoặc `actionLabel` + `onAction` ("Thử lại") |
| `HubEmptyState` | Danh sách trống | Một câu + nút làm việc đầu tiên |
| `HubSkeleton`, `HubSkeleton.list` | Đang tải | Không dùng vòng xoay cả màn hình |
| `HubOfflineBar` | Mất mạng | "Đang ngoại tuyến · sẽ cập nhật khi có mạng" |
| `showHubUpgradeSheet` | Chạm giới hạn gói | Không chặn, chỉ mời |
| `HubMemberRow` | Dòng trong danh sách thành viên | Tên · quan hệ · một dòng trạng thái bằng chữ (không viên thuốc); ô hành động bên phải cố định 44pt, truyền `null` để giữ chỗ cho thẳng cột |
| `PersonMonogramAvatar` / `HubAvatar` | Ảnh đại diện chữ cái | `personInitials` bỏ phần trong ngoặc |
| `SoftIconBadge` / `HubIconBadge` | Icon trong ô màu | |

Tên mới có tiền tố `Hub`; tên cũ (`SoftSurfaceCard`, `StatusPill`…) vẫn dùng được.

---

## 3. Nên / không nên

| Nên | Không nên |
|---|---|
| `HubText.title(context)` | `TextStyle(fontSize: 16, fontWeight: FontWeight.w700)` |
| `HubColors.success(context).tint` | `Color(0xFFD1FAE5)` (sai ở chế độ tối) |
| `SizedBox(height: HubSpacing.sm)` | `SizedBox(height: 10)` |
| `HubButton(kind: HubButtonKind.danger, label: 'Xoá vĩnh viễn')` | Nút đỏ tự style, chữ "OK" |
| `deleteWithUndo(...)` | Hỏi "Bạn có chắc không?" cho thứ khôi phục được |
| Một `primary` mỗi màn | Hai nút cùng nổi bật cạnh nhau |
| Nhắc thuốc, SOS luôn mở | Khoá tính năng an toàn sau gói trả phí |
| Icon Material (`Icons.favorite_rounded`) | Emoji trong chữ ("❤️ Đã đọc") |

---

### Nút
- Nút đặc dùng **màu chính của theme** (tự đổi theo mùa lễ); không tự đặt `backgroundColor` (trừ SOS và màn Người cao tuổi).
- Hành động phụ trên thẻ (Đã trả tháng này, Đặt lịch): `FilledButton.tonal`.
- Xoá trong bảng chi tiết: viền đỏ `hubDangerOutlinedStyle(context)`. Đỏ đặc chỉ ở hộp thoại xác nhận cuối.
- Hai nút chung một hàng: nhãn `hubButtonLabel('…')` để không xuống dòng.

### Ô chọn (chip, bộ lọc, lựa chọn trong bảng)
- Chưa chọn: viền mảnh 1 nét màu nhạt, nền thẻ.
- Đang chọn: nền nhạt theo màu chính/màu mùa lễ, chữ đậm cùng màu, **không viền**. Chip của Flutter tự theo `chipTheme`; ô tự làm dùng `AppTheme.tintSurface` + `AppTheme.accentText`, viền `Colors.transparent`.
- Nền đặc chỉ cho lựa chọn chính của màn: ô lưới "Tất cả", bộ lọc 4 ô không gian, ngày đang chọn trên lịch.

## 4. Câu chữ

- Không dùng từ kỹ thuật: OTP, GPS, Offline, Break-Glass, Ego, mô-đun, máy chủ, mặc định… → "mã", "vị trí", "mất mạng", "mở Két khẩn cấp".
- Không giải thích điều nhãn đã nói rõ. Dòng phụ chỉ dùng khi thêm thông tin thật (giờ, số lượng, trạng thái).
- Ô nhập không có ví dụ ("VD: …") và không điền sẵn giá trị. Chỉ ô tìm kiếm có chữ gợi ý ngắn ("Tìm tên").
- Báo lỗi ngắn, nói việc cần làm: "Nhập họ và tên." (không "Vui lòng…", không "hợp lệ").
- Danh sách trống: "Chưa có X." Không thêm "trong không gian này", không hướng dẫn bấm nút (nút đã hiện sẵn).
- Công cụ cho lập trình (địa chỉ máy chủ, "Xem như thành viên", Bộ sưu tập giao diện) chỉ hiện ở bản debug.

## 5. Hiện trạng (27/11/2026)

Sau đợt C, số giá trị gõ trực tiếp còn lại (ngoài thẻ chào Hôm nay, cố ý giữ nguyên):
- `Color(0x…)`: ~70 — chủ yếu dải màu trang trí sơ đồ gia phả, màn Người cao tuổi (luôn sáng, có chủ ý), màu avatar.
- `fontSize` số: ~16 (phần lớn trong thẻ chào).
- 3 SnackBar tự dựng có nội dung phức tạp.

Đo lại: xem lệnh trong `docs/ui-audit/` hoặc mục Rà soát của kế hoạch design system.

## 6. Cập nhật ảnh golden
Sau khi đổi giao diện có chủ ý: `flutter test test/design_gallery_golden_test.dart --update-goldens`, xem ảnh trong `test/goldens/`, rồi commit. Ảnh tạo trên Linux, chữ dùng font của môi trường test (hiện thành ô) — so bố cục, màu, khoảng cách.
