# Design system — Family Hub

Mọi màn hình dùng **token có tên** và **component dùng chung** dưới đây, không gõ số hay mã màu trực tiếp. Đổi một quy tắc chỉ cần sửa một chỗ.

- Token: `mobile/lib/core/theme/app_theme.dart`
- Component: `mobile/lib/core/widgets/hub_components.dart`, `hub_kit.dart` và `mobile/lib/core/widgets/hub_adaptive.dart` (màn hình chỉ cần import `hub_components.dart`)
- Xem tất cả ở sáng/tối: **Cài đặt → Nâng cao → Bộ sưu tập giao diện** (chỉ bản debug) — `features/dev/presentation/design_gallery_screen.dart`
- Test: `test/ui_foundation_test.dart` (token, tương phản), `test/hub_kit_test.dart` (component), `test/design_gallery_golden_test.dart` (ảnh), `test/ui_audit/` (`hub_adaptive_test.dart`, `phone_regression_390_test.dart`, `wide_layout_screenshots_test.dart` và bộ test màn rộng Đợt 2–5)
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

### Khoảng cách — `HubSpacing`, `HubGap`, `HubBreakpoints`
4 · 8 · 12 · 16 · 24 · 32 (`xxs` · `xs` · `sm` · `md` · `lg` · `xl`), thêm `fabSafe` 88 (đáy danh sách có nút nổi) và `maxContentWidth` 720 (cùng các ngưỡng `HubBreakpoints` cho màn rộng ở Mục 2).

- Lề màn hình, đệm thẻ: `md` (16). Giữa thẻ: `sm` (12). Giữa mục: `lg` (24). Trong thẻ: `xxs`/`xs`/`sm`.
- Thân trang cuộn: `HubPage` hoặc `hubPagePadding(context)` — 16 trên điện thoại, căn giữa tối đa `720` trên máy tính bảng dựa theo bề rộng thực tế của vùng chứa (`LayoutBuilder` / `HubLayoutScope`, không tính nhầm bề rộng đã trừ thanh điều hướng dọc).
- `SizedBox(height: HubSpacing.xs)` trong cột; `HubGap.xs` là ô vuông, chỉ dùng khi chắc chắn không lệch hướng.

### Bo góc — `HubRadius`
8 (`xs`, ô lịch, nhãn nhỏ) · 12 (`sm`, nút, ô nhập) · 16 (`md`, thẻ) · 24 (`lg`, thẻ lớn, bảng trượt, hộp thoại) · `pill` (chip). Dạng `HubRadius.mdAll` cho `BorderRadius`.

### Độ nổi — `HubElevation`
`flat` (không bóng) · `card` (bóng nhẹ) · `raised` (bảng trượt, nút nổi). `HubElevation.cardOf(context)` tự bỏ bóng ở chế độ tối (dùng viền).

### Chuyển động — `HubMotion`
`fast` 150 ms · `normal` 200 ms · `slow` 250 ms · `curve` easeOutCubic. Dùng `HubMotion.of(context, HubMotion.normal)` để tự tắt khi điện thoại bật "Giảm chuyển động".

---

## 2. Bố cục thích ứng 4 mức (Material 3)

### 4 mức cửa sổ — `HubWindowClass` & `HubBreakpoints`

| Mức `HubWindowClass` | Bề rộng (px) | Đại diện | Điều hướng vỏ app | Mẫu bố cục nội dung | Form / Sheet / Bộ chọn |
|---|---|---|---|---|---|
| `compact` | `< 600` | `390x844` (điện thoại) | Thanh đáy `_RefinedBottomDock` + `AppBar` | 1 cột dọc giữ nguyên điện thoại | Đẩy toàn màn (`Navigator.push`) / bottom sheet có `HubSheetHandle` |
| `medium` | `600–839` | `820x1180` (tablet dọc), `800x600` | Thanh dọc gọn (`96px`, chữ `13px`) + `AppBar` | 1 cột thoáng (`<= 720px`) căn đúng giữa vùng chứa | Đẩy toàn màn gói khung giữa `<= 560px` / bottom sheet `<= 560px` có `HubSheetHandle` |
| `expanded` | `840–1199` | `1180x820` (tablet ngang / laptop nhỏ) | Thanh dọc mở rộng `_WideNavigationSidebar` (`220px`), ẩn `AppBar` | 2 khung (`List-Detail` / `Supporting Pane`) hoặc lưới 2 cột | `Dialog` bo góc nổi giữa màn (`<= 420–560px`, bỏ `HubSheetHandle`, không dùng `AlertDialog`) |
| `large` | `>= 1200` | `1440x900` (máy tính / Web) | Thanh dọc mở rộng `_WideNavigationSidebar` (`240px`), ẩn `AppBar` | 2 khung rộng, Tin nhắn 3 khung, lưới 2 cột rộng (`<= 1160px`) | `Dialog` bo góc nổi giữa màn (`<= 420–560px`, bỏ `HubSheetHandle`, không dùng `AlertDialog`) |

Các hằng số kích thước dùng chung (`HubBreakpoints` trong `app_theme.dart` và `HubSpacing.maxContentWidth`):
- `HubBreakpoints.medium = 600`, `HubBreakpoints.expanded = 840`, `HubBreakpoints.large = 1200`
- `HubBreakpoints.maxFormWidth = 560`, `HubSpacing.maxContentWidth = 720`, `HubBreakpoints.maxWideContentWidth = 1160`
- `HubBreakpoints.compactRailWidth = 96`, `HubBreakpoints.expandedSidebarWidth = 220`, `HubBreakpoints.largeSidebarWidth = 240`

### Hạ tầng thích ứng — `hub_adaptive.dart` & `hubNow()`

- `HubWindowClass` / `hubWindowClassOf(width)` & `HubWindowContext` (`hubWindowClass`, `isCompactWindow`, `isMediumOrWider`, `hubUsesSplitView` `>= 840`, `hubUsesDialogOverlay` `>= 840`, `isLargeWindow` `>= 1200`).
- `HubLayoutScope`: truyền `availableWidth` thực tế của vùng nội dung (sau khi trừ rail/sidebar hoặc khung trái) qua `InheritedWidget`, tránh lỗi đọc `MediaQuery` toàn cửa sổ gây bóp lệch.
- `HubAdaptiveScaffold`: khung vỏ app thuần slot (`appBar`, `body`, `bottomNavigationBar`, `compactRail`, `expandedSidebar`, `floatingActionButton`, `backgroundColor`, `showAppBarOnExpanded`) tự bọc `HubLayoutScope` cho thân trang.
- `HubContentFrame`: giới hạn và căn giữa nội dung theo `constraints.maxWidth` của vùng chứa (`560` cho chào/đăng nhập/form, `720` cho bài đọc & Người cao tuổi, `1160` cho lưới rộng).
- `HubListDetail`: tự chuyển 1 cột (`< 840px`) sang 2 khung trái/phải (`>= 840px`, cột trái `340px` ở `expanded` / `380px` ở `large`, `VerticalDivider`, hỗ trợ `Esc` đóng mục phụ).
- `showHubAdaptiveSheet`: ngưỡng 3 mức cho sheet, menu `"⋮"`, chi tiết và bộ chọn (`< 600` bottom sheet, `600–839` bottom sheet `<= 560px`, `>= 840` `Dialog` có `Esc` và `CloseButton`).
- `HubClickable`: thay `GestureDetector` tự dựng để có con trỏ bàn tay (`SystemMouseCursors.click`), nền hover nhẹ, hỗ trợ focus bàn phím và `Semantics(button: true)`, giữ trong suốt ở trạng thái tĩnh để không lệch điểm ảnh điện thoại.
- `HubEscShortcut`: bắt phím `Esc` thống nhất cho hộp thoại, bảng phụ và màn hình (tự nhường cho bộ gõ IME tiếng Việt khi đang gõ dấu).
- `hubNow()` / `hubNowOverride` (`mobile/lib/core/utils/hub_clock.dart`): nguồn thời gian dùng chung cho giao diện, giúp test và chụp ảnh đối chứng cố định giờ `07:30`.
- `HubLedgerLayout` (`hub_ledger_layout.dart`, dùng cho Thu chi và Vay nợ từ `840px`): thanh trên cùng (`HubLedgerStat` cho số tóm tắt + nút chính), cột giữa là danh sách, khung phải cố định `360px` (`320px` khi vùng chứa hẹp hơn `1000px`) chỉ hiện khi vùng chứa từ `700px`; khung phải là tổng quan hoặc chi tiết có `HubLedgerPanelHeader` (nút X, phím `Esc`). Không dùng `VerticalDivider`. Ghi nhanh Thu chi: một hàng khi đủ rộng, 2 dòng khi hẹp, 3 dòng khi cột hẹp hơn `560px`.
- `HubWideSpaceFilterBar` (`hub_components.dart`, từ `840px`): biểu tượng + nhãn + chip `Tất cả` + 3 chip không gian, tự xuống dòng; dùng chung cho `Lọc hôm nay:` và `Lọc lịch:`.
- Gia phả màn rộng (`wideCards`): thẻ cây `244px` (chữ to `272px`), thẻ vòng ngoài Mạng lưới 360 `176px` (chữ to `188px`), bán kính vòng nới theo bề rộng thẻ, tooltip tên đầy đủ khi rê chuột. Điện thoại giữ `192/216px` và `116px`.

### Mẫu bố cục theo từng nhóm màn hình

| Nhóm màn hình | Điện thoại `< 600` & Vừa `600–839` | Rộng `840–1199` & Lớn `>= 1200` | Quy tắc bổ sung |
|---|---|---|---|
| Điều hướng vỏ app | Thanh đáy (`< 600`) / thanh dọc `96px` chữ `13px` (`600–839`) + `AppBar` | `_WideNavigationSidebar` `220px` / `240px` gom bộ chọn không gian, 4 mục chính, Hộp thư kèm badge, Cài đặt, SOS, Riêng tư | Ẩn `AppBar` trống từ `>= 840px`, giữ đủ các banner dùng thử / hết phiên / xem như |
| Màn chào & Đăng nhập | 1 cột giữ nguyên (`< 600`); căn giữa `<= 560px` (`600–839`) | Khung tập trung căn giữa `<= 560px` (`HubContentFrame`) | Các bảng phụ tài khoản dùng `showHubAdaptiveSheet` |
| Hôm nay | 1 cột dọc cân giữa (`<= 720px`) | Lưới 2 cột (trái: Hero, Cần làm ngay, Việc hôm nay, Nhịp cầu yêu thương 2 thẻ ngang; phải: Uống thuốc/Giỗ, Thuốc, Lời mời, Lịch, Bếp, Tiện ích) | Bộ lọc có nhãn `"Lọc hôm nay:"` tách biệt với thanh chọn không gian bên trái; nút `'Đã uống'` màu chính xanh ngọc |
| Danh sách – Chi tiết (2 khung) | 1 cột danh sách, chạm mở route mới hoặc sheet | `HubListDetail` 2 khung song song cho Sổ tay (7 mô-đun con + Gia dụng), Thu chi (thanh ghi nhanh trong cột trái), Két (bản cài đặt), Gia đình & Hồ sơ (`MemberProfileBody`; trang lẻ `<= 760px`), Quỹ họ, Khuyến học | **Két giữ nguyên ẩn trên bản Web** (hiện thẻ thông báo bảo mật Lựa chọn A) |
| Hộp thư & Tin nhắn | 3 tab trong `HubSegmentedBar`, mở từng cuộc trò chuyện | `>= 840`: 2 khung (Thông báo/Cần duyệt và Danh sách kênh \| Cuộc trò chuyện, thẻ tin & `MessageComposer <= 780px`); `>= 1200`: mở **3 khung** (`Danh sách \| Cuộc trò chuyện \| Chuỗi trả lời` `380px`) | `Enter` gửi tin, `Shift+Enter` xuống dòng, chặn lặp và an toàn bộ gõ IME tiếng Việt |
| Khung phụ (`Supporting Pane`) | Bảng Lịch trên danh sách dưới; Cây gia phả toàn khung + sheet dưới | Lịch: tuần/tháng trái + Quá hạn & danh sách ngày + xem nhanh mục phải; Gia phả: cây/mạng lưới (thanh chế độ `<= 360px`, tìm tên `<= 320px`, nút zoom chuột) + khung chi tiết `360px` / `380px` bên phải | Phím `Esc` hoặc nút đóng để ẩn khung chi tiết gia phả |
| Cài đặt (`SettingsScreen`) | Thanh tab ở `AppBar.bottom` (`< 600`); thanh tab căn giữa `<= 720px` (`600–839`) | Bỏ `AppBar.bottom`; 2 cột gồm danh mục trái `240px` (`Ứng dụng`, `Cá nhân`, `Không gian`) + nội dung phải `<= 720px` | Nhấn `Esc` quay lại màn chính khi đẩy từ vỏ app |
| Form / Sheet / Bộ chọn | `< 600`: toàn màn / bottom sheet; `600–839`: đẩy trang `<= 560px` / bottom sheet `<= 560px` có tay kéo | `Dialog` bo góc nổi giữa màn (`<= 560px` cho Form/`showHubSheet` có `CloseButton` + giữ hỏi `"Bỏ thay đổi?"`; `<= 420px` cho menu `"⋮"`; `<= 480–520px` cho chi tiết/chọn/ngày/âm lịch/thành viên) | Tuyệt đối không dùng `AlertDialog`, bỏ `HubSheetHandle` ở `>= 840px` |
| Tương tác máy tính | Hỗ trợ chạm & cuộn bình thường | `_HubDesktopScrollBehavior` bật `Scrollbar` thanh mảnh + kéo chuột trên desktop/Web; con trỏ bàn tay + hover qua `HubClickable`; phím `Esc` và `Enter` | Không làm xê dịch điểm ảnh ở `390x844` |
| Chế độ Người cao tuổi | **1 cột duy nhất `<= 720px`** | **Giữ nguyên 1 cột duy nhất `<= 720px`**, không chia nhiều khung | Chữ nút giữ 1 dòng (`hubButtonLabel`) ở `textScale: 1.6` |

---

## 3. Component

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
| `openFullScreenForm` | Form thêm/sửa | `< 600px`: đẩy toàn màn (`Navigator.push`); `600–839px`: đẩy toàn màn gói khung giữa `<= 560px`; `>= 840px`: `Dialog` nổi `<= 560px` (không dùng `AlertDialog`), giữ `CloseButton` + `Esc` hỏi `"Bỏ thay đổi?"`; một nút Lưu ghim đáy; xoá có Hoàn tác |
| `showHubSheet` | Bảng trượt / hộp thoại | `< 600px`: bottom sheet có `HubSheetHandle`; `600–839px`: bottom sheet `<= 560px` có `HubSheetHandle`; `>= 840px`: `Dialog` bo góc `<= 560px` bỏ tay kéo, có `CloseButton` + `Esc`, nút chính ghim đáy |
| `showHubActionSheet` | Menu "⋮ / …" | Các dòng to (`HubSheetAction`, `danger:` cho Xoá); không dùng menu thả xuống. `< 600px`: bottom sheet; `600–839px`: bottom sheet `<= 560px`; `>= 840px`: `Dialog` gọn `<= 420px` bỏ tay kéo, hỗ trợ `Esc` |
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

## 4. Nên / không nên

| Nên | Không nên |
|---|---|
| `HubText.title(context)` | `TextStyle(fontSize: 16, fontWeight: FontWeight.w700)` |
| `HubColors.success(context).tint` | `Color(0xFFD1FAE5)` (sai ở chế độ tối) |
| `SizedBox(height: HubSpacing.sm)` | `SizedBox(height: 10)` |
| `HubButton(kind: HubButtonKind.danger, label: 'Xoá vĩnh viễn')` | Nút đỏ tự style, chữ "OK" |
| `deleteWithUndo(...)` | Hỏi "Bạn có chắc không?" cho thứ khôi phục được |
| Một `primary` mỗi màn | Hai nút cùng nổi bật cạnh nhau |
| Nhắc thuốc, SOS luôn mở | Khoá tính năng an toàn sau gói trả phí |
| Icon Material (`Icons.favorite_rounded`) | Ký tự emoji trong chữ (ví dụ "Trái tim Đã đọc" bằng emoji) |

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

## 5. Câu chữ

- Không dùng từ kỹ thuật: OTP, GPS, Offline, Break-Glass, Ego, mô-đun, máy chủ, mặc định… → "mã", "vị trí", "mất mạng", "mở Két khẩn cấp".
- Không giải thích điều nhãn đã nói rõ. Dòng phụ chỉ dùng khi thêm thông tin thật (giờ, số lượng, trạng thái).
- Ô nhập không có ví dụ ("VD: …") và không điền sẵn giá trị. Chỉ ô tìm kiếm có chữ gợi ý ngắn ("Tìm tên").
- Báo lỗi ngắn, nói việc cần làm: "Nhập họ và tên." (không "Vui lòng…", không "hợp lệ").
- Danh sách trống: "Chưa có X." Không thêm "trong không gian này", không hướng dẫn bấm nút (nút đã hiện sẵn).
- Công cụ cho lập trình (địa chỉ máy chủ, "Xem như thành viên", Bộ sưu tập giao diện) chỉ hiện ở bản debug.

## 6. Hiện trạng

- **27/11/2026 (sau đợt C):** số giá trị gõ trực tiếp còn lại (ngoài thẻ chào Hôm nay, cố ý giữ nguyên):
  - `Color(0x…)`: ~70 — chủ yếu dải màu trang trí sơ đồ gia phả, màn Người cao tuổi (luôn sáng, có chủ ý), màu avatar.
  - `fontSize` số: ~16 (phần lớn trong thẻ chào).
  - 3 SnackBar tự dựng có nội dung phức tạp.
  - Đo lại: xem lệnh trong `docs/ui-audit/` hoặc mục Rà soát của kế hoạch design system.
- **07/12/2026 (bố cục màn rộng — nhánh `claude/bo-cuc-man-rong`, chưa tự gộp `main`):** hoàn tất chuẩn thích ứng 4 mức Material 3 (`1110 tests passed`, `0` cảnh báo analyze mới, giữ 65 baseline info), đối chứng điểm ảnh `390x844` (`COMPARE_390=true`) đạt `25/25 = 0/329160 px` (ngoại trừ nút `'Đã uống'` xanh ngọc màn 02 cập nhật có chủ đích), lưu đủ 100 ảnh sau nâng cấp tại `docs/ui-audit/2026-12-06-man-rong/sau-nang-cap/` và giữ nguyên 100 ảnh gốc Giai đoạn 1. Sau khi sửa L-007 (Thu chi, Vay nợ) và L-008 (Lọc lịch, thẻ gia phả): `1121 tests passed`, đối chứng `390x844` vẫn `25/25 = 0/329160 px`, analyze giữ 65 info, đã chụp lại 100 ảnh.

## 7. Cập nhật ảnh golden
Sau khi đổi giao diện có chủ ý: `flutter test test/design_gallery_golden_test.dart --update-goldens`, xem ảnh trong `test/goldens/`, rồi commit. Ảnh tạo trên Linux, chữ dùng font của môi trường test (hiện thành ô) — so bố cục, màu, khoảng cách. Đối chứng màn rộng dùng `flutter test --dart-define=CAPTURE_SCREENSHOTS=true --dart-define=CAPTURE_DIR=../docs/ui-audit/2026-12-06-man-rong/sau-nang-cap test/ui_audit/wide_layout_screenshots_test.dart` và `flutter test --dart-define=COMPARE_390=true test/ui_audit/wide_layout_screenshots_test.dart`.
