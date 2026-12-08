# Bố cục màn hình rộng (Máy tính bảng & Web/Desktop) — Kế hoạch triển khai (Giai đoạn 2)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.
>
> **Trình tự & nhánh làm việc:** Tiếp nối Giai đoạn 1 (khảo sát hiện trạng và 100 ảnh chụp gốc tại `docs/ui-audit/2026-12-06-man-rong/DANH-GIA.md`). Chủ dự án đã chốt cả 3 điểm theo **Phương án A** kèm 5 điều chỉnh bổ sung ở mục **3. Đã chốt với người dùng**. Làm việc tuần tự theo **9 đợt** trên nhánh `claude/bo-cuc-man-rong`; làm xong đợt nào (cài đặt -> review `APPROVED` -> test, analyze và so từng điểm ảnh `390x844`) thì push ngay nhánh `claude/bo-cuc-man-rong` lên `origin` và báo ngắn gọn cho người dùng. Cuối Đợt 6 chỉ push nhánh `claude/bo-cuc-man-rong` lên `origin` để người dùng duyệt, **KHÔNG tự gộp vào `main`**.

**Mục tiêu:** Nâng cấp toàn bộ giao diện Gia Ký (Family Hub) đạt chuẩn thích ứng 4 mức cửa sổ của Material 3 (`Compact`, `Medium`, `Expanded`, `Large`) trên máy tính bảng dọc/ngang, trình duyệt Web và máy tính để bàn (`820x1180`, `1180x820`, `1440x900`), chấm dứt tình trạng dồn cột `624–720px` lệch tâm, kéo giãn `1408px`, đẩy route che danh sách và form/sheet tràn màn hình, đồng thời **giữ nguyên 100% bố cục gọn trên điện thoại (`390x844`)** (chứng minh bằng đối chiếu từng điểm ảnh) và giữ nguyên **Chế độ Người cao tuổi 1 cột**.

**Cách làm:**
- Giai đoạn 1 đã chụp đủ 100 ảnh hiện trạng ở 4 cỡ (`390x844`, `820x1180`, `1180x820`, `1440x900`) và đối chiếu mã nguồn (`DANH-GIA.md`).
- Giai đoạn 2 triển khai thành **9 đợt tuần tự** (xong đợt nào kiểm chứng + push ngay nhánh `claude/bo-cuc-man-rong` + báo người dùng ngay đợt đó):
  - **Đợt 1:** Hạ tầng thích ứng Material 3 & Khung điều hướng (`main.dart`) — xây `hub_adaptive.dart` (`HubWindowClass`, `HubLayoutScope`, `HubAdaptiveScaffold` gọn chỉ nhận slot khung, `HubContentFrame`, `HubListDetail`, `showHubAdaptiveSheet`, `HubClickable`, `HubEscShortcut`), sửa `hubPagePadding` và `HubPage`, tích hợp `HubAdaptiveScaffold` + `_WideNavigationSidebar` vào `_FamilyHubShell`, thêm chế độ đối chiếu từng điểm ảnh `COMPARE_390=true` trong `wide_layout_screenshots_test.dart` (bắt buộc `0` điểm ảnh khác trên cả 25 màn `390x844`).
  - **Đợt 2:** Màn chào & Hôm nay — căn giữa Màn chào / Đăng nhập (`<= 560px`) và nâng cấp màn Hôm nay sang lưới 2 cột ưu tiên rõ ràng.
  - **Đợt 3a:** Sổ tay (`NotebookHubScreen` và 7 màn con) — chuyển sang `HubListDetail` 2 khung từ `>= 840px`.
  - **Đợt 3b:** Thu chi (`FinancesScreen`) và Két (`VaultScreen`) — sửa thanh ghi nhanh Thu chi, 2 khung Thu chi và Két (trên bản cài đặt native, giữ ẩn trên Web).
  - **Đợt 3c:** Hộp thư (`InboxHubScreen`) và Tin nhắn (`ConversationListView`, `ConversationScreen`, `ThreadScreen`) — 2 khung song song và giới hạn chiều ngang chat `<= 820px`.
  - **Đợt 3d:** Gia đình & Hồ sơ (`SpaceHubScreen`, `MemberProfileScreen`), Quỹ họ (`ClanFundScreen`), Khuyến học (`ScholarshipView`) — chuyển sang 2 khung từ `>= 840px`.
  - **Đợt 4:** Lịch và Gia phả — chuyển sang bố cục nội dung chính + khung chi tiết bên phải (`>= 840px`).
  - **Đợt 5:** Cài đặt (danh mục trái + nội dung phải `>= 840px`), Form & Sheet (giữ pushed form / bottom sheet tối đa `560px` ở `medium 600–839px`, chuyển sang `Dialog` nổi gọn ở `>= 840px`, không dùng `AlertDialog`), Chế độ Người cao tuổi (giữ 1 cột), cùng Chuột, Thanh cuộn & Phím tắt (`Esc`/`Enter`) toàn ứng dụng.
  - **Đợt 6:** Ảnh đối chứng 4 cỡ (lưu vào `sau-nang-cap/`, giữ nguyên 100 ảnh gốc Giai đoạn 1), hồi quy `390px`, đối chiếu từng điểm ảnh `390x844`, cập nhật tài liệu dự án, build Web + APK v8 và push nhánh `claude/bo-cuc-man-rong` lên `origin` để người dùng duyệt (**KHÔNG tự gộp `main`**).

**Công nghệ:** Flutter Material 3 (`LayoutBuilder`, `InheritedWidget`, `Shortcuts`/`CallbackShortcuts`, `MouseRegion`, `Scrollbar`, `MaterialScrollBehavior`), `flutter_test` (screenshot + đối chiếu từng điểm ảnh `390x844` + regression tests ở 4 cỡ cửa sổ).

**Tài liệu nền:**
- Báo cáo hiện trạng 25 màn hình: `docs/ui-audit/2026-12-06-man-rong/DANH-GIA.md`
- Hệ thống thiết kế & quy tắc mẫu: `docs/design-system.md`, `docs/PATTERNS.md`, `docs/plans/product_decisions_log.md`
- Giao diện web & Két đã chốt (Lựa chọn A): `docs/superpowers/plans/2026-12-06-anh-web-ket.md`

---

## Quy tắc chung của dự án

- **Điều kiện chạy test & kiểm tra tĩnh:**
  - Mọi commit và cuối mỗi đợt phải chạy `cd /home/antigravity/chuotbeo8x/family-hub/mobile && /opt/flutter/bin/flutter test` in `All tests passed!`.
  - `cd /home/antigravity/chuotbeo8x/family-hub/mobile && /opt/flutter/bin/flutter analyze --no-fatal-infos lib`: không thêm cảnh báo hay lỗi mới nào (chấp nhận baseline sẵn có: các deprecation của `package:flutter/material.dart`, và 2 cảnh báo `unnecessary_import` ở `kinship_lookup_screen.dart:5`, `vault_screen.dart:2`).
  - Không chạy `dart format` lên tệp có sẵn ngoài phạm vi thay đổi.
  - Nếu chạm bản Web hoặc vỏ điều hướng (`mobile/lib/main.dart`, `mobile/lib/core/widgets/hub_adaptive.dart`, `mobile/lib/core/platform/...`, và tại Đợt 6), chạy thêm `cd /home/antigravity/chuotbeo8x/family-hub/mobile && /opt/flutter/bin/flutter build web --release`.
- **Ràng buộc giao diện & nghiệp vụ bắt buộc:**
  - **Giữ nguyên điện thoại (`390x844`) và chứng minh bằng đối chiếu từng điểm ảnh (pixel-by-pixel):** Mọi màn tại `width < 600` (mức `compact`) phải giữ đúng hành vi, bố cục 1 cột, thanh điều hướng đáy, sheet đáy và luồng đẩy trang như hiện tại. Cuối MỖI đợt, ngoài test hành vi widget, phải chạy `COMPARE_390=true` để so từng điểm ảnh của cả 25 màn `390x844` với 25 ảnh gốc Giai đoạn 1 trong `docs/ui-audit/2026-12-06-man-rong/` (**không ghi đè 25 ảnh gốc**). Đợt 1 bắt buộc đạt **`0` điểm ảnh khác** trên cả 25 màn; các đợt sau nếu có chỗ khác thì phải là thay đổi cố ý truyền qua `--dart-define=ALLOW_DIFF_390=...`, có kiểm tra mắt trực tiếp và giải thích rõ trong báo cáo đợt.
  - **Tiếng Việt đơn giản, tuyệt đối không dùng emoji** trên giao diện, nhãn nút và thông báo.
  - **Chế độ Người cao tuổi (`isSeniorMode == true`):** Giữ **1 cột duy nhất** ở mọi cỡ màn hình (chỉ nới lề hợp lý `<= 720px`, tuyệt đối không chia 2–3 khung), chữ trên nút chính giữ một dòng (`hubButtonLabel`, `maxLines: 1`, `softWrap: false`, không xuống dòng ở `textScale: 1.6`).
  - **Thống nhất kiểu chọn & màu sắc:** Dùng `HubChoiceChips`, `HubProvincePicker`, `HubSelectField`, `HubSegmentedBar`; màu chính xanh ngọc (`AppTheme.primaryEmerald` / `AppTheme.primaryEmeraldDark`); menu `"⋮"` mở `showHubActionSheet` (gọn trên màn rộng); nút xoá dùng viền đỏ (`hubDangerOutlinedStyle`); luôn xem chi tiết trước khi sửa.
  - **Giữ nguyên ẩn Két trên Web (Lựa chọn A):** `PlatformCapabilities.canAccessVault` trên trình duyệt Web vẫn hiện thẻ thông báo *"Két giấy tờ chỉ mở trên điện thoại để bảo vệ an toàn"*, chỉ bật bố cục 2 khung Danh sách - Chi tiết cho Két trên máy tính bảng/máy tính chạy bản cài đặt (native).
- **Quy trình TDD, kiểm chứng & đẩy nhánh sau mỗi đợt:**
  - Làm tuần tự theo TDD từng Task: viết test hỏng -> chạy test FAIL -> cài đặt -> chạy test + `flutter analyze --no-fatal-infos lib` PASS -> commit tiếng Việt, không thêm dòng `Claude-Session`.
  - Kết thúc **MỖI đợt** (`1, 2, 3a, 3b, 3c, 3d, 4, 5, 6`), phải hoàn tất đủ chu trình: review code đạt `APPROVED` -> chạy `flutter test` + `flutter analyze --no-fatal-infos lib` + so từng điểm ảnh `390x844` (`COMPARE_390=true`) -> push ngay nhánh `claude/bo-cuc-man-rong` lên `origin` -> báo ngắn gọn kết quả đợt cho người dùng. Tuyệt đối không gộp nhiều đợt mới push; cuối Đợt 6 **KHÔNG tự gộp vào `main`**.

---

## Chỗ dễ sai cần tránh

1. **Lỗi đọc `MediaQuery.sizeOf(context).width` thay vì bề rộng thực tế của vùng chứa (`LayoutBuilder` / `HubLayoutScope`):** `hubPagePadding` (`hub_components.dart:710`) đang lấy tổng bề rộng cửa sổ (1440px) thay vì bề rộng bên trong khung sau khi đã trừ thanh điều hướng dọc (96px hoặc 220–240px). Kết quả đã khiến 4 tab chính bị bóp còn `624px` và lệch sang phải! Mọi phép tính lề và rẽ nhánh cột trong màn hình con BẮT BUỘC phải dựa vào `constraints.maxWidth` của `LayoutBuilder` (hoặc đọc `HubLayoutScope` do `HubAdaptiveScaffold` bọc quanh vùng nội dung), chỉ dùng `MediaQuery.sizeOf(context).width` cho cấp vỏ app (`HubWindowClass`) và hộp thoại/sheet cấp root.
2. **Dùng `Navigator.push` trong nhánh `List-Detail` hoặc đổi sang `Dialog` quá sớm làm hỏng bài test cũ trên khổ `800x600`:** Khổ mặc định của `WidgetTester` trong `flutter test` là **`800x600`** (nằm trong bậc `medium 600–839`)! Nếu đặt ngưỡng `List-Detail` hoặc ngưỡng đổi Form/Sheet sang `Dialog` tại `>= 600px`, hàng loạt bài test cũ trên `mobile/test/*_test.dart` (tìm nút Back của form toàn màn, tìm bottom sheet có handle hoặc `AppBar` của màn pushed) sẽ bị ảnh hưởng!
   - Vì vậy, **cả `List-Detail`/`Supporting Pane` LẪN ngưỡng chuyển Form/Sheet/Bộ chọn sang `Dialog` đều bắt đầu từ `>= 840px`** (`expanded` và `large`).
   - Tại `compact (< 600px)` và `medium (600–839px, gồm khổ 800x600 test mặc định và 820x1180)`: giữ nguyên luồng `Navigator.push` (form toàn màn, ở `medium` chỉ gói khung nội dung + nút `Lưu` tối đa `560px`) và vẫn dùng `showModalBottomSheet` (ở `medium` giới hạn tối đa `560px`). Các test màn rộng mới sẽ đặt `t.view.physicalSize = Size(1180, 820)` / `Size(1440, 900)` để kiểm tra `>= 840px`, còn test `medium` dùng `Size(820, 1180)` / `Size(800, 600)`.
3. **Bọc `Scaffold` bên trong `HubListDetail` mà không xử lý `FloatingActionButton` hoặc `AppBar` lồng nhau:** Hiện `TasksModuleView`, `PlansModuleView`, `VehiclesView`, `EducationView`, `HeritageModuleView`, `FinancesScreen`, `ClanFundScreen` mỗi widget tự tạo một `Scaffold` riêng có `floatingActionButton` và/hoặc `appBar`. Khi nhúng vào cột trái hoặc cột phải của `HubListDetail`, phải chỉnh vị trí nút thêm (đặt trong header cột danh sách hoặc gọn bên trong khung trái) để FAB không văng ra tận góc dưới phải của cả cửa sổ `1440x900`.
4. **Hỏng cơ chế kiểm tra thay đổi chưa lưu (`_hasChanges`) khi đổi `openFullScreenForm` sang `Dialog` ở `>= 840px`:** `_FullScreenFormScaffoldState` (`hub_components.dart:1110-1210`) dựa vào `PopScope(canPop: false)` để hỏi `"Bỏ thay đổi?"`. Ở `compact (< 600px)` giữ nguyên 100%; ở `medium (600–839px)` vẫn dùng `Navigator.push` toàn màn (chỉ gói khung giữa `<= 560px`); chỉ từ **`>= 840px`** mới hiển thị dạng `Dialog` nổi giữa màn tối đa `560px` (**KHÔNG dùng `AlertDialog`**). Khi ở dạng `Dialog`, vẫn phải giữ nguyên `PopScope`, `CloseButton` góc trên + bắt phím `Esc` và bấm nền ngoài (`_confirmLeave()`), nếu không người dùng lỡ bấm ra ngoài hoặc bấm `Esc` sẽ mất trắng dữ liệu vừa gõ.
5. **`Enter` trong `MessageComposer` gửi nhầm khi đang gõ bộ gõ tiếng Việt (IME):** Khi dùng phím `Enter` gửi tin nhắn trên desktop/Web (`conversation_screens.dart:1115`), phải kiểm tra `!event.isShiftPressed` VÀ không chặn phím khi đang mở tổ hợp gõ dấu tiếng Việt (`!HardwareKeyboard.instance...` / xử lý `onKeyEvent` chỉ kích hoạt `KeyDownEvent` cho `LogicalKeyboardKey.enter` khi không giữ Shift/Control/Alt và `value.composing.isCollapsed` hoặc text đã kết thúc composing).

---

## 1. Chuẩn kích thước cửa sổ & Ràng buộc bắt buộc

### 1.1. Bảng chuẩn `HubWindowClass` (Material 3)

Thay thế hoàn toàn hai hằng số rời rạc `width >= 768` (`main.dart:1311`) và `maxWidth < 480` (`main.dart:1850`) bằng một enum dùng chung:

```dart
enum HubWindowClass {
  compact,  // < 600px  : Điện thoại (390x844)
  medium,   // 600–839  : Máy tính bảng dọc (820x1180)
  expanded, // 840–1199 : Máy tính bảng ngang / laptop nhỏ (1180x820)
  large,    // >= 1200  : Máy tính để bàn / Web (1440x900)
}
```

| Bậc cửa sổ | Dải rộng (px) | Đại diện | Thanh điều hướng (`HubAdaptiveScaffold` + `_FamilyHubShell`) | Mẫu bố cục chính | Hộp thoại, Sheet & Form |
|---|---|---|---|---|---|
| `compact` | `< 600` | `390x844` | Thanh đáy (`_RefinedBottomDock`) + `AppBar` như cũ | 1 cột giữ nguyên hiện tại | Sheet đáy (có `HubSheetHandle`) + Form toàn màn (`Navigator.push`) |
| `medium` | `600 – 839` | `820x1180` (gồm `800x600` test mặc định) | Thanh dọc gọn (`_RefinedBottomDock(vertical: true)`, `96px`, chữ rõ `13px`) + `AppBar` | 1 cột thoáng (`<= 760px`), chưa ép 2 khung | Form vẫn toàn màn (`Navigator.push`), gói khung giữa `<= 560px`; Sheet/Bộ chọn giữ bottom sheet đáy (`<= 560px`, có `HubSheetHandle`) |
| `expanded` | `840 – 1199` | `1180x820` | Thanh dọc mở rộng (`_WideNavigationSidebar`, `220px`, gom thương hiệu, bộ chọn không gian, 4 mục chính, Hộp thư kèm badge, Cài đặt, nút phụ), ẩn `AppBar` | `List-Detail` / `Supporting Pane` / Lưới 2 cột | Form sang `Dialog` giữa màn (`<= 560px`, không dùng `AlertDialog`); menu `"⋮"` (`<= 420px`) và detail/select/picker (`<= 520–560px`) sang `Dialog` bỏ `HubSheetHandle` |
| `large` | `>= 1200` | `1440x900` | Thanh dọc mở rộng (`_WideNavigationSidebar`, `240px`, gom thương hiệu, bộ chọn không gian, 4 mục chính, Hộp thư kèm badge, Cài đặt, nút phụ), ẩn `AppBar` | `List-Detail` rộng / Lưới 2–3 cột / Khung phải `380–440px` | Form sang `Dialog` giữa màn (`<= 560px`, không dùng `AlertDialog`); menu `"⋮"` (`<= 420px`) và detail/select/picker (`<= 520–560px`) sang `Dialog` bỏ `HubSheetHandle` |

---

## 2. Kiến trúc hạ tầng dùng chung & Phác thảo ASCII

### 2.1. Các thành phần hạ tầng dùng chung mới & nâng cấp

1. **`mobile/lib/core/widgets/hub_adaptive.dart` (tạo mới, export lại qua `hub_components.dart`):**
   - `enum HubWindowClass { compact, medium, expanded, large }` và hàm `hubWindowClassOf(double width)` + extension `HubWindowContext on BuildContext`:
     - `HubWindowClass get hubWindowClass`
     - `bool get isCompactWindow` (`< 600`)
     - `bool get isMediumOrWider` (`>= 600`)
     - `bool get hubUsesSplitView` (`>= 840` — dùng cho `List-Detail` và `Supporting Pane`)
     - `bool get hubUsesDialogOverlay` (`>= 840` — dùng để chuyển Form, Sheet và Bộ chọn sang `Dialog` nổi giữa màn; `< 840` giữ pushed form và bottom sheet)
     - `bool get isLargeWindow` (`>= 1200`)
   - `class HubLayoutScope extends InheritedWidget`: lưu `double availableWidth` thực tế của vùng nội dung bên cạnh rail/sidebar (sau khi trừ `compactRail` hoặc `expandedSidebar`); cung cấp `maybeWidthOf(BuildContext)` và `availableWidthOf(BuildContext)` để `HubContentFrame`, `HubPage`, `hubPagePadding` và các màn hình con tính lề chính xác.
   - `class HubAdaptiveScaffold extends StatelessWidget`: là widget phần khung thuần túy cho vỏ ứng dụng, **CHỈ nhận các slot phần khung** và bọc `HubLayoutScope(availableWidth)` cho phần thân — **KHÔNG ôm** banner dùng thử/hết phiên/xem như, nút `SOS`, nút `Riêng tư`, badge chưa đọc hay logic chọn không gian:
     - **API slot phần khung:**
       - `PreferredSizeWidget? appBar`
       - `required Widget body`
       - `Widget? bottomNavigationBar`
       - `Widget? compactRail`
       - `Widget? expandedSidebar`
       - `Widget? floatingActionButton`
       - `Color? backgroundColor`
       - `bool showAppBarOnExpanded = false`
     - **4 chế độ hiển thị theo `HubWindowClass`:**
       - `compact (< 600)`: dùng `Scaffold` chuẩn với `appBar`, `body` (bọc `LayoutBuilder` -> `HubLayoutScope`), `bottomNavigationBar`, `floatingActionButton`, `backgroundColor` — giữ nguyên cấu trúc hiển thị điện thoại (`0` điểm ảnh khác ở `390x844`).
       - `medium (600–839)`: giữ `appBar` phía trên; phần thân là `Row` gồm `compactRail` (bên trái, nếu có) + `Expanded` bọc `LayoutBuilder` truyền `HubLayoutScope(availableWidth: constraints.maxWidth)` vào `body`; hỗ trợ `floatingActionButton`.
       - `expanded (840–1199)` & `large (>= 1200)`: mặc định ẩn `appBar` (`showAppBarOnExpanded == false`), phần thân là `Row` gồm `expandedSidebar` (bên trái, nếu có) + `Expanded` bọc `LayoutBuilder` truyền `HubLayoutScope(availableWidth: constraints.maxWidth)` vào `body`; hỗ trợ `floatingActionButton`.
   - **`_FamilyHubShell` & `_WideNavigationSidebar` trong `mobile/lib/main.dart`:**
     - `_FamilyHubShell` giữ nguyên `_RefinedBottomDock` (cả thanh đáy ở `compact < 600` và thanh dọc `96px` ở `medium 600–839` chỉnh nhãn chữ rõ `13px` chỉ khi `vertical: true`) cùng toàn bộ nút/banner đang có (`SosHeaderButton`, `_HeaderIconPill`, space pill, dải nhấn mùa lễ, banner dùng thử `"Bạn đang xem thử dữ liệu mẫu"`, banner hết phiên đám mây và banner `"Đang xem như ..."`).
     - Dựng `_WideNavigationSidebar` nội bộ trong `main.dart` cho `expanded (220px)` và `large (240px)`, tái sử dụng chính các nút/hành động đang có (thương hiệu Gia Ký / space pill chọn `Cá nhân / Gia đình / Dòng họ`, 4 mục chính, `Hộp thư` kèm badge chưa đọc, `Cài đặt`, `SosHeaderButton` và nút `Riêng tư`).
   - `class HubContentFrame extends StatelessWidget`: tự tính độ rộng dựa trên `LayoutBuilder` (ưu tiên `constraints.maxWidth` của vùng chứa / `HubLayoutScope`, không phụ thuộc `MediaQuery` tổng cửa sổ!), căn giữa nội dung với `maxWidth` tuỳ mục đích (`560` cho form/auth, `720` cho bài đọc dài và Senior mode, `1080–1200` cho lưới).
   - `class HubListDetail extends StatelessWidget`:
     - Khi vùng chứa `< 840px` (hoặc khi bật `forceSinglePane`): chỉ render `listPane`, thao tác mở mục con gọi callback `onOpenDetailRoute` đẩy trang hoặc mở sheet như cũ.
     - Khi vùng chứa `>= 840px`: render `Row` gồm `SizedBox(width: listWidth)` (`340px` ở `840–1199`, `380–400px` ở `>= 1200`), `VerticalDivider(width: 1)`, và `Expanded(child: detailPane ?? emptyDetail)`. Hỗ trợ nhấn `Esc` để đóng/bỏ chọn mục phụ nếu có nút đóng.
   - `Future<T?> showHubAdaptiveSheet<T>(...)`:
     - `compact (< 600)`: giữ nguyên `showModalBottomSheet` có `HubSheetHandle`.
     - `medium (600–839, gồm 800x600 và 820x1180)`: VẪN dùng `showModalBottomSheet` có `HubSheetHandle` (KHÔNG chuyển sang `Dialog`), chỉ giới hạn chiều rộng tối đa `560px` để sheet cân giữa gọn gàng và giữ nguyên tương thích test cũ.
     - `expanded` & `large (>= 840)`: mới chuyển sang `Dialog` (**KHÔNG dùng `AlertDialog`**) căn giữa bo tròn `HubRadius.lgAll`, giới hạn `maxWidth` (`400–420` cho menu `"⋮"`, `520–560` cho detail/picker/select), bỏ `HubSheetHandle`, có nút `X` đóng ở góc phải trên + hỗ trợ phím `Esc`.
   - `class HubClickable extends StatefulWidget`: bọc `MouseRegion(cursor: SystemMouseCursors.click)` + trạng thái hover mượt (`AnimatedContainer` / lớp phủ màu nhẹ 4–6%) + `Semantics(button: true)` + `InkWell` / `Focus` hỗ trợ bàn phím. Dùng để thay thế hàng loạt `GestureDetector` tự chế.
   - `class HubEscShortcut extends StatelessWidget`: bọc `CallbackShortcuts` xử lý `LogicalKeyboardKey.escape` nhất quán cho mọi hộp thoại/panel/form.

2. **Nâng cấp `hubPagePadding`, `HubPage` và `AppTheme` (`mobile/lib/core/widgets/hub_components.dart`, `mobile/lib/core/theme/app_theme.dart`):**
   - Trong `hubPagePadding`: giữ tương thích chữ ký cũ để không vỡ bất kỳ màn nào đang gọi, đồng thời bổ sung tham số tuỳ chọn `double? availableWidth` và `double maxWidth = HubSpacing.maxContentWidth`.
   - Trong `HubPage` (`hub_components.dart:723`, widget bọc trang cuộn sẵn có): bọc `LayoutBuilder` để truyền tự động `availableWidth: constraints.maxWidth` vào `hubPagePadding` và thêm tham số tuỳ chọn `double maxWidth = HubSpacing.maxContentWidth`. Nhờ đó mọi màn nằm trong `HubAdaptiveScaffold` dùng `HubPage` hoặc đọc `HubLayoutScope` không bao giờ bị trừ nhầm chiều rộng rail gây lệch tâm `624px`.
   - Trong `_FullScreenFormScaffold` / `openFullScreenForm` (`hub_components.dart:1046-1304`):
     - Khi `width < 600` (`compact`): giữ nguyên 100% đẩy route toàn màn hình (`Navigator.push`).
     - Khi `600 <= width < 840` (`medium`, gồm `800x600` và `820x1180`): VẪN mở toàn màn hình như cũ (`Navigator.push`), nhưng gói phần thân form + chân nút `Lưu` vào khung giữa rộng tối đa `560px` để nút `Lưu` không giãn ngang 820px và không phá vỡ bài test tìm màn pushed/Back.
     - Khi `width >= 840` (`expanded` & `large`): mở `showDialog` chứa `Dialog` bo góc `24px` (**KHÔNG dùng `AlertDialog`**), chiều rộng tối đa `560px`, cao tối đa `min(height * 0.88, 760)`, góc trên giữ `CloseButton` gọi `_confirmLeave()`, hỗ trợ phím `Esc` và bấm nền ngoài gọi `_confirmLeave()` hỏi `"Bỏ thay đổi?"`, chân hộp thoại giữ nút `Lưu` rộng vừa theo khung `560px` chứ không dài `1408px`.
   - Trong `showHubActionSheet` (`hub_kit.dart:700`), `showHubDetailSheet` (`hub_detail_sheet.dart:22`), `showHubSheet` (`hub_kit.dart:356`), `showHubSelectSheet` (`hub_select.dart:32`) và các picker (`_pickDayMonth`, `showHubLunarDatePicker`, `member_picker`): chuyển qua `showHubAdaptiveSheet` để giữ bottom sheet (`<= 560px`) ở `600–839px` và chỉ đổi sang `Dialog` khi `>= 840px`.
   - Trong `MaterialApp` (`main.dart:860`): thiết lập `scrollBehavior: const _HubDesktopScrollBehavior()` kế thừa `MaterialScrollBehavior`, bật kéo chuột + tự động hiện `Scrollbar` thanh mảnh trên nền desktop/Web (`PointerDeviceKind.mouse`, `trackpad`), không ảnh hưởng cảm ứng điện thoại.

### 2.2. Phác thảo ASCII cho từng màn chính

#### (1) Khung điều hướng 4 mức cửa sổ (`HubAdaptiveScaffold` + `_FamilyHubShell` trong `main.dart`)

```text
390x844 (Compact < 600): giữ nguyên 100% (AppBar + _RefinedBottomDock đáy)
+---------------------------------------+
| [v Tổ Ấm Nhỏ (Hùng...)]   (O) (26) (*)|
+---------------------------------------+
| [Banner dùng thử/hết phiên/xem như]   | (nếu có)
|          Nội dung 1 cột               |
|                                  [FAB]| (nếu có)
+---------------------------------------+
| [Hôm nay]  [Lịch]  [Sổ tay] [Gia đình]|
+---------------------------------------+

820x1180 (Medium 600..839): _RefinedBottomDock(vertical: true) 96px (chữ 13px) + AppBar
+---------+-----------------------------+
|  [N]    | [v Tổ Ấm Nhỏ]  (O) (26) (*) |
| Hôm nay |-----------------------------+
|         | [Banner dùng thử / xem như] | (nếu có)
|  [L]    |                             |
|  Lịch   |  Nội dung cân đúng giữa     |
|         |  vùng phải 724px (không bị  |
|  [S]    |  bóp 624px hay lệch tâm!)   |
|  Sổ tay |                             |
|         |                             |
|  [G]    |                             |
| Gia đình|                        [FAB]|
+---------+-----------------------------+

1180x820 (Expanded 840..1199, _WideNavigationSidebar 220px) & 1440x900 (Large >= 1200, 240px):
+----------------------+------------------------------------------+
| Gia Ký               | [Banner dùng thử / hết phiên / xem như]  | (nếu có)
| +------------------+ |------------------------------------------+
| | (H) Tổ Ấm Nhỏ  v | |                                          |
| | Cá nhân|GĐ|D.họ  | |                                          |
| +------------------+ |                                          |
|                      |   Vùng nội dung chính                    |
| > [o] Hôm nay        |   (960px ở 1180 / 1200px ở 1440)         |
|   [=] Lịch           |   tận dụng Lưới 2-3 cột hoặc List-Detail |
|   [=] Sổ tay         |   (KHÔNG còn AppBar rỗng kéo dài 1100px) |
|   [=] Gia đình       |                                          |
|                      |                                          |
| -------------------- |                                          |
|   [B] Hộp thư  (26)  |                                          |
|   [*] Cài đặt        |                                          |
|   [O] Ẩn số tiền     |                                     [FAB]|
+----------------------+------------------------------------------+
```

#### (2) Màn chào & các bước bắt đầu (`OnboardingScreen`, `SignInScreen`)

```text
390x844: giữ nguyên               820 / 1180 / 1440: khung giữa maxWidth 560px
+----------------------+          +----------------------------------------------+
| [Xanh: Gia Ký]       |          |                                              |
| Bạn muốn bắt đầu...? |          |          +------------------------+          |
| [Đăng nhập        >] |          |          | [Xanh: Gia Ký Hero]    |          |
| [Tạo gia đình mới >] |          |          +------------------------+          |
| [Vào bằng mã mời  >] |          |          Bạn muốn bắt đầu theo cách nào?     |
| [Máy của ông bà   >] |          |          [Đăng nhập           >]             |
|     (Dùng thử)       |          |          [Tạo gia đình mới    >]             |
+----------------------+          |          [Vào bằng mã mời     >]             |
                                  |          [Máy của ông bà      >]             |
                                  |                  (Dùng thử)                  |
                                  +----------------------------------------------+
```

#### (3) Hôm nay (`TodayScreen`)

```text
390x844 & 820x1180: 1 cột (lọc + hero + Cần làm ngay + thuốc/giỗ + việc + lịch...)
1180x820 (Expanded - 2 cột):
+-----------------------------------------------------------------------+
| [All] [Cá nhân] [Gia đình] [Dòng họ]                                  |
+-------------------------------------+---------------------------------+
| CỘT CHÍNH (~58%)                    | CỘT PHỤ (~42%)                  |
| +---------------------------------+ | +-------------+ +-------------+ |
| | Hero: Chào buổi sáng, 07/12     | | | Uống thuốc  | | Giỗ Khởi Tổ | |
| | 29/10 ÂL - Giờ Hoàng đạo        | | | 0/3         | | Còn 123 ngày| |
| +---------------------------------+ | +-------------+ +-------------+ |
| Cần làm ngay (4)                    | Nhắc uống thuốc hôm nay (0/3)   |
| [x] Dọn bàn thờ           [Xong]    | [ ] 08:00 Thuốc Sáng  [Đã uống] |
| [ ] Phí Quản Lý           [Đã đóng] | [ ] 20:00 Thuốc Tối   [Đã uống] |
| Việc hôm nay (5)                    | Lời mời cần trả lời (nếu có)    |
| [Tất cả (5)] [Của tôi (4)]          | Bếp nhà & Thực đơn tối nay      |
| [ ] Thay lõi lọc nước RO         >  | Tiện ích nhanh                  |
+-------------------------------------+---------------------------------+

1440x900 (Large >= 1200): có thể dùng lưới 2 cột cân bằng hoặc 3 cột ở dải thẻ phụ
+----------------------------------------------------------------------------------+
| [All] [Cá nhân] [Gia đình] [Dòng họ]                                             |
+----------------------------------------+-----------------------------------------+
| CỘT CHÍNH (Trái - ~55%)                | CỘT PHỤ (Phải - ~45%)                   |
| [ Hero Chào buổi sáng + Thời tiết ]    | [ Uống thuốc 0/3 ] | [ Giỗ Khởi Tổ ]   |
| [ Cần làm ngay (4) ]                   | [ Nhắc uống thuốc hôm nay ]            |
| [ Việc hôm nay (5) ]                   | [ Lịch hôm nay ] + [ 7 ngày tới ]       |
| [ Nhịp cầu yêu thương (2 thẻ/hàng) ]   | [ Bếp nhà ] + [ Tiện ích ]              |
+----------------------------------------+-----------------------------------------+
```

#### (4) Nhóm màn Danh sách & Chi tiết (`Sổ tay`, `Thu chi`, `Két`, `Hộp thư & Tin nhắn`, `Gia đình & Hồ sơ`, `Quỹ họ`, `Khuyến học`)

```text
390x844 & 820x1180: giữ luồng 1 màn + Navigator.push (không vỡ test mặc định 800x600)

1180x820 & 1440x900 (Expanded/Large >= 840px): HubListDetail 2 khung
+------------------------------+-------------------------------------------------+
| KHUNG TRÁI (340–400px)       | KHUNG PHẢI (Expanded)                           |
|                              |                                                 |
| [Ví dụ Sổ tay]               | [Chi tiết nhóm đang chọn: Tài chính / Việc nhà] |
| +--------------------------+ |   hoặc                                          |
| | KPI: 35.5tr | 3 việc     | | [Ví dụ Tin nhắn]                                |
| +--------------------------+ |   Khung chat Cả nhà (rộng <= 820px căn giữa)    |
| [*] Tài chính (đang chọn)    |   - Tin ghim                                    |
| [ ] Công việc & kế hoạch     |   - Danh sách MessageCard + nút Trả lời         |
| [ ] Chăm sóc & đời sống      |   - MessageComposer (Enter gửi, Shift+Enter \n) |
| [ ] Tài sản & giấy tờ        |   hoặc                                          |
| [ ] Nếp nhà & ghi chép       | [Ví dụ Gia đình]                                |
|                              |   Hồ sơ Bà Nguyễn Thị Hoa (nút Gọi/Nhắn/Sửa gọn)|
| (Tương tự cho Danh sách      |   Thông tin, Sức khoẻ, Lịch tiêm, Học tập       |
|  Thu chi / Giấy tờ Két /     |   hoặc                                          |
|  Đợt Quỹ họ / Khuyến học)    | [Ví dụ Sổ tay con / Thu chi / Quỹ họ]           |
|                              |   Chi tiết mục đang chọn + Sửa / Xoá ngay tại chỗ|
+------------------------------+-------------------------------------------------+
```
*(Ghi chú: riêng `VaultScreen` trên bản Web giữ nguyên thẻ khoá thông báo Lựa chọn A không mở danh sách).*

#### (5) Lịch (`CalendarScreen`)

```text
390x844 & 820x1180: Lưới ở trên, danh sách ngày ở dưới (820px cân giữa gọn không lệch)

1180x820 & 1440x900 (Expanded/Large >= 840px):
+--------------------------------------------------+-----------------------------+
| LỊCH TUẦN / THÁNG (Trái ~55%)                    | CHI TIẾT NGÀY & QUÁ HẠN     |
| [All] [Cá nhân] [Gia đình] [Dòng họ]             | (Phải ~45%, cuộn độc lập)   |
| +----------------------------------------------+ | Quá hạn (5)                 |
| | <  Tháng 12 / 2026 (29/10 ÂL)              > | | - 27/11 Trả góp đồng hồ     |
| | [Hôm nay]                   [Tuần | Tháng]   | | - 28/11 Tiêm phòng cúm      |
| | T2  T3  T4  T5  T6  T7  CN                   | | --------------------------- |
| | ... [7] ...                                  | | Ngày 07/12/2026 (29/10 ÂL)  |
| +----------------------------------------------+ | - Các sự kiện trong ngày    |
| [Tất cả] [Giỗ chạp] [Lễ] [Sự kiện] [Công việc]   | - Khung xem nhanh mục chọn  |
| [+ Thêm sự kiện] (gọn ở thanh trên hoặc góc cột) |   (mở tại chỗ thay sheet)   |
+--------------------------------------------------+-----------------------------+
```

#### (6) Gia phả (`GenealogyDualView`)

```text
390x844 & 820x1180: Cây toàn màn + chạm người mở sheet đáy (<= 560px ở 820px)

1180x820 & 1440x900 (Expanded/Large >= 840px):
+-------------------------------------------------------+------------------------+
| KHUNG CÂY CHÍNH (Expanded)                            | KHUNG CHI TIẾT NGƯỜI   |
| [Cây phụ hệ | Mạng lưới 360°] (max 420px) [...] [++]  | (360-400px, mở khi     |
| [Tìm tên (max 360px)] [Tất cả v] [Lọc]                |  chọn 1 người trên cây)|
| +---------------------------------------------------+ | [Avatar] Nguyễn Hùng   |
| |                 [Đời 1] Cụ Tổ                     | | Đời 3 - Chi 2 (Thứ)    |
| |              /              \                     | |                        |
| |      [Đời 2] Chi 1     [Đời 2] Chi 2              | | [Gọi] [Xưng hô] [Hồ sơ]|
| |           |                  |                    | | [Thêm con] [Thêm vợ]   |
| |      [Đời 3] ...       [Đời 3] Nguyễn Hùng        | | [Sửa hồ sơ] [Xoá]      |
| |                              |                    | |                        |
| |           [Zoom - / 100% / + / Giữa]  [Thu gọn]   | | Đóng (X / Esc)         |
| +---------------------------------------------------+ +------------------------+
```

#### (7) Cài đặt (`SettingsScreen`)

```text
390x844: giữ TabBar trên cùng
820x1180 (Medium): TabBar căn giữa maxWidth 720px khớp thẳng mép thẻ bên dưới!
1180x820 & 1440x900 (Expanded/Large >= 840px):
+-----------------------+--------------------------------------------------------+
| DANH MỤC (240px)      | NỘI DUNG CÀI ĐẶT (căn trái/giữa maxWidth 720px)        |
|                       |                                                        |
| > [o] Ứng dụng        | Tài khoản & đồng bộ                                    |
|   [ ] Cá nhân         | [Đăng nhập để đồng bộ                               >] |
|   [ ] Không gian      |                                                        |
|     - Cá nhân         | Hiển thị & Trợ năng                                    |
|     - Gia đình        | Giao diện: [ Sáng | Tối | Tự động ]                    |
|     - Dòng họ         | Cỡ chữ:    [ Gọn  | Vừa | Lớn     ]                    |
|                       | [x] Giao diện theo mùa lễ                              |
|                       | [ ] Chế độ Người cao tuổi                              |
+-----------------------+--------------------------------------------------------+
```

#### (8) Form & Sheet (`openFullScreenForm`, `showHubActionSheet`, `showHubDetailSheet`, `showHubSheet`, `showHubSelectSheet`, `showHubAdaptiveSheet`)

```text
[A] Form thêm / sửa (openFullScreenForm)
390x844 (< 600) & 820x1180 / 800x600 (600..839):    1180x820 & 1440x900 (>= 840px):
Đẩy toàn màn hình (Navigator.push);                 Hộp thoại Dialog nổi căn giữa (maxWidth 560px)
riêng 600..839 gói khung giữa <= 560px              (KHÔNG dùng AlertDialog)
+-----------------------+                           +-----------------------------------------------+
| [X] Thêm việc mới     |                           |  (Nền mờ giữ ngữ cảnh danh sách phía sau)     |
+-----------------------+                           |       +-------------------------------+       |
| (600..839: nội dung   |                           |       | Thêm việc mới             [X] | <- Esc|
|  + nút Lưu gói <=560) |                           |       +-------------------------------+   hỏi |
| Tiêu đề               |                           |       | Tiêu đề                       |  "Bỏ  |
| [___________________] |                           |       | [___________________________] | thay  |
| Người phụ trách       |                           |       | Người phụ trách               | đổi?" |
| [ Chọn thành viên v ] |                           |       | [ Chọn thành viên         v ] |       |
| Hạn hoàn thành        |                           |       | Hạn hoàn thành                |       |
| [ 08/12/2026      v ] |                           |       | [ 08/12/2026              v ] |       |
+-----------------------+                           |       +-------------------------------+       |
| [        Lưu        ] |                           |       | [            Lưu            ] |       |
+-----------------------+                           |       +-------------------------------+       |
                                                    +-----------------------------------------------+

[B] Menu "⋮", Detail, Select & Picker (showHubActionSheet / showHubDetailSheet / showHubAdaptiveSheet)
390x844 (< 600) & 820x1180 / 800x600 (600..839):    1180x820 & 1440x900 (>= 840px):
Bottom sheet dính đáy (có HubSheetHandle);          Dialog nổi bo 4 góc (<= 420px menu "⋮",
riêng 600..839 giới hạn maxWidth <= 560px           <= 520-560px detail/select/picker), bỏ Handle
+-----------------------+                           +-----------------------------------------------+
| (Màn hình mờ bên trên)|                           |  (Nền mờ, bấm ngoài hoặc Esc để đóng)         |
|                       |                           |           +-----------------------+           |
+-----------------------+                           |           | Tuỳ chọn          [X] |           |
|        [ === ]        | <- Handle                 |           +-----------------------+           |
| Tuỳ chọn              |                           |           | > Xem chi tiết        | <- hover  |
|   Xem chi tiết        |                           |           |   Chỉnh sửa           |  + chuột  |
|   Chỉnh sửa           |                           |           |   Chia sẻ             |  bàn tay  |
|   Chia sẻ             |                           |           | --------------------- |           |
|   [ Xoá mục này ]     |                           |           | [    Xoá mục này    ] |           |
+-----------------------+                           |           +-----------------------+           |
                                                    +-----------------------------------------------+
```

#### (9) Chế độ Người cao tuổi (`SeniorDashboardScreen`)

```text
390x844, 820x1180, 1180x820, 1440x900 (GIỮ 1 CỘT DUY NHẤT Ở MỌI CỠ):
+--------------------------------------------------------------------------+
| CHẾ ĐỘ NGƯỜI CAO TUỔI / Sổ tay gia đình         [ Về giao diện thường ]  |
+--------------------------------------------------------------------------+
|                  +------------------------------------+                  |
|                  |  [SOS] BÁO ĐỘNG KHẨN CẤP (SOS)     |                  |
|  (Lề thoáng      |  Gọi 115 & gửi vị trí cho con cháu |  (Lề thoáng      |
|   hai bên,       +------------------------------------+   hai bên,       |
|   không chia     |  HÔM NAY · Thứ Hai, 07/12/2026     |   chữ nút luôn   |
|   nhiều khung)   |  Ngày 29 tháng 10 âm lịch          |   1 dòng, không  |
|                  +------------------------------------+   xuống dòng)    |
|                  |  Lời chúc từ Con Trai (Hùng)       |                  |
|                  |  [Đã đọc...] [Đã uống thuốc...]    |                  |
|                  +------------------------------------+                  |
|                  |  Hôm nay có (4 việc)               |                  |
+--------------------------------------------------------------------------+
```

---

## 3. Đã chốt với người dùng

Chủ dự án đã thống nhất chọn **Phương án A** cho cả 3 điểm thiết kế giao diện kèm **5 điều chỉnh bổ sung** dưới đây trước khi triển khai 9 đợt (Đợt 1 đến Đợt 6):

### 3.1. Ba lựa chọn đã chốt (đều chọn Phương án A)

1. **Ngưỡng chia 2 khung (`List-Detail` & `Supporting Pane`) — Phương án A:** Bật 2 khung từ **`>= 840px`** (chuẩn `Expanded` / `Large` của Material 3: `1180x820` và `1440x900`). Máy tính bảng dọc `820x1180` (`medium`) và khổ test mặc định `800x600` giữ 1 cột rộng rãi, không làm ảnh hưởng các bài test hiện có.
2. **Cách hiển thị Form thêm/sửa (`openFullScreenForm`) trên màn rộng — Phương án A:** Từ **`>= 840px`** mở thành **hộp thoại nổi giữa màn hình** (`Dialog` bo góc `24px`, chiều rộng tối đa `560px`, chiều cao tối đa `88%`, không dùng `AlertDialog`), giữ `CloseButton` góc trên, phím `Esc` và bấm nền ngoài hỏi `"Bỏ thay đổi?"`, giữ nút `Lưu` cố định ở chân hộp thoại. Còn ở `compact (< 600px)` và `medium (600–839px)` vẫn mở toàn màn hình (`Navigator.push`), riêng `medium` gói nội dung + chân nút `Lưu` vào khung giữa tối đa `560px`.
3. **Cách mở Cài đặt (`SettingsScreen`) trên màn rộng — Phương án A:** Vẫn mở từ nút bánh răng / Cài đặt dưới dạng màn trang có **AppBar gọn + 2 cột bên trong** khi `>= 840px` (cột danh mục bên trái `240px` chọn `Ứng dụng / Cá nhân / Không gian`, cột nội dung bên phải `<= 720px`), bấm Back hoặc `Esc` quay lại màn chính; ở `medium (600–839px)` căn giữa thanh tab khớp `maxWidth: 720px`.

### 3.2. Năm điều chỉnh bổ sung đã chốt

1. **Ngưỡng chuyển Form, Sheet và Bộ chọn sang `Dialog` là `>= 840px` (KHÔNG phải `600px`):**
   - `compact (< 600px)`: giữ nguyên 100% (form toàn màn, bottom sheet đáy có `HubSheetHandle`).
   - `medium (600–839px, gồm khổ 800x600 của test mặc định và 820x1180)`: `openFullScreenForm` vẫn mở toàn màn (`Navigator.push`), gói nội dung + nút `Lưu` vào khung giữa rộng tối đa `560px`; mọi sheet và bộ chọn (`showHubAdaptiveSheet`, `showHubActionSheet`, `showHubDetailSheet`, `showHubSheet`, `showHubSelectSheet`, `_pickDayMonth`, `showHubLunarDatePicker`, `member_picker`) vẫn dùng bottom sheet có `HubSheetHandle`, chỉ giới hạn chiều rộng tối đa `560px`.
   - `expanded` & `large (>= 840px)`: mới đổi form (`Dialog` tối đa `560px`, giữ `CloseButton` + `Esc` hỏi `"Bỏ thay đổi?"`, không dùng `AlertDialog`), menu `"⋮"` (`<= 420px`) và detail/select/picker (`<= 520–560px`) sang `Dialog` nổi giữa màn, bỏ `HubSheetHandle`.
2. **Tách Đợt 3 thành 4 đợt nhỏ (`3a`, `3b`, `3c`, `3d`) thành 9 đợt tuần tự & push ngay sau mỗi đợt:**
   - 9 đợt gồm: `Đợt 1`, `Đợt 2`, `Đợt 3a`, `Đợt 3b`, `Đợt 3c`, `Đợt 3d`, `Đợt 4`, `Đợt 5`, `Đợt 6`.
   - Làm xong đợt nào (cài đặt -> review `APPROVED` -> `flutter test` + `flutter analyze --no-fatal-infos lib` + so từng điểm ảnh `390x844`) thì push ngay nhánh `claude/bo-cuc-man-rong` lên `origin` và báo ngắn gọn kết quả đợt cho người dùng, không gộp nhiều đợt mới push.
3. **So từng điểm ảnh (pixel-by-pixel) 25 ảnh `390x844` để chứng minh giữ nguyên điện thoại:**
   - Bổ sung `--dart-define=COMPARE_390=true` và `--dart-define=ALLOW_DIFF_390=...` vào `mobile/test/ui_audit/wide_layout_screenshots_test.dart`, không ghi đè 25 ảnh gốc Giai đoạn 1 trong `docs/ui-audit/2026-12-06-man-rong/`.
   - Đợt 1 bắt buộc **`0` điểm ảnh khác** trên cả 25 màn `390x844`; các đợt sau nếu có chỗ khác phải là chỗ cố ý sửa và ghi rõ trong báo cáo đợt.
4. **`HubAdaptiveScaffold` gọn, chỉ thay phần khung:**
   - `HubAdaptiveScaffold` chỉ nhận các slot phần khung (`appBar`, `body`, `bottomNavigationBar`, `compactRail`, `expandedSidebar`, `floatingActionButton`, `backgroundColor`, `showAppBarOnExpanded`) và bọc `HubLayoutScope(availableWidth)` cho phần thân cạnh rail/sidebar — không ôm banner, SOS, Riêng tư, badge hay logic chọn không gian.
   - `_FamilyHubShell` (`mobile/lib/main.dart`) giữ nguyên `_RefinedBottomDock` (cả đáy ở `compact` và dọc `96px` ở `medium`) và các nút/banner đang có (`SosHeaderButton`, `_HeaderIconPill`, space pill, banner dùng thử/hết phiên/xem như); dựng `_WideNavigationSidebar` nội bộ trong `main.dart` cho `expanded (220px)` / `large (240px)` tái sử dụng chính các nút/hành động đang có.
5. **Đợt 6 không tự gộp `main` & chuẩn lệnh build/kiểm tra:**
   - Cuối Đợt 6 chỉ push nhánh `claude/bo-cuc-man-rong` lên `origin` để người dùng duyệt, không tự gộp vào `main`.
   - Đúng lệnh build APK v8: `cd /home/antigravity/chuotbeo8x/family-hub/mobile && /opt/flutter/bin/flutter build apk --release --split-per-abi --target-platform android-arm64 --obfuscate --split-debug-info=build/symbols`.
   - Lệnh kiểm tra tĩnh: `/opt/flutter/bin/flutter analyze --no-fatal-infos lib`; chụp ảnh đối chứng sau nâng cấp dùng `--dart-define=CAPTURE_DIR=../docs/ui-audit/2026-12-06-man-rong/sau-nang-cap` để giữ nguyên 100 ảnh gốc Giai đoạn 1.

---

## 4. Kế hoạch triển khai Giai đoạn 2 (9 đợt tuần tự)

> **Quy tắc kết thúc MỖI đợt (`1, 2, 3a, 3b, 3c, 3d, 4, 5, 6`):** Làm xong đợt nào (cài đặt các Task theo TDD -> review code đạt `APPROVED` -> chạy `/opt/flutter/bin/flutter test` + `/opt/flutter/bin/flutter analyze --no-fatal-infos lib` + đối chiếu từng điểm ảnh `390x844` qua `--dart-define=COMPARE_390=true`) thì **push ngay nhánh `claude/bo-cuc-man-rong` lên `origin`** (`git push origin claude/bo-cuc-man-rong`) và **báo ngắn gọn kết quả đợt cho người dùng**. Không gộp nhiều đợt rồi mới push; cuối Đợt 6 **KHÔNG tự gộp vào `main`**.

### Đợt 1: Hạ tầng thích ứng Material 3 & Khung điều hướng (`main.dart`)

#### Task 1.1: Tạo hạ tầng `hub_adaptive.dart` (`HubWindowClass`, `HubLayoutScope`, `HubAdaptiveScaffold`, `HubListDetail`, `showHubAdaptiveSheet`) và vá lỗi `hubPagePadding` / `HubPage`
- **Files:**
  - Create: `mobile/lib/core/widgets/hub_adaptive.dart` (`HubWindowClass`, `HubWindowContext`, `HubLayoutScope`, `HubAdaptiveScaffold` gọn chỉ nhận slot khung `appBar`, `body`, `bottomNavigationBar`, `compactRail`, `expandedSidebar`, `floatingActionButton`, `backgroundColor`, `showAppBarOnExpanded`, `HubContentFrame`, `HubListDetail`, `showHubAdaptiveSheet` với ngưỡng `>= 840px` cho `Dialog`, `HubClickable`, `HubEscShortcut`)
  - Modify: `mobile/lib/core/theme/app_theme.dart` (thêm các hằng số `HubBreakpoints`: `medium = 600`, `expanded = 840`, `large = 1200`; `maxFormWidth = 560`, `maxWideContentWidth = 1160`)
  - Modify: `mobile/lib/core/widgets/hub_components.dart` (export `hub_adaptive.dart`, sửa `hubPagePadding` hỗ trợ `availableWidth` thực tế / đọc `HubLayoutScope.maybeWidthOf(context)` và nâng cấp `HubPage` bọc `LayoutBuilder` truyền `availableWidth` vào `hubPagePadding`)
- **Test:**
  - Create: `mobile/test/ui_audit/hub_adaptive_test.dart`
- **Chi tiết TDD:**
  - [ ] **Step 1:** Viết test hỏng kiểm tra `hubWindowClassOf` tại `390` (`compact`), `600`/`800`/`820` (`medium`), `840`/`1180` (`expanded`), `1200`/`1440` (`large`); kiểm tra `HubAdaptiveScaffold` chỉ dùng các slot khung (`appBar`, `body`, `bottomNavigationBar`, `compactRail`, `expandedSidebar`, `floatingActionButton`, `backgroundColor`, `showAppBarOnExpanded`) và bọc `HubLayoutScope(availableWidth)` cho vùng `body` (ở `390x844` dùng `bottomNavigationBar` + `appBar`, ở `820x1180` dùng `compactRail` + `appBar`, ở `1180x820` và `1440x900` dùng `expandedSidebar` và ẩn `appBar` khi `showAppBarOnExpanded == false`); kiểm tra `HubListDetail` ở `390x844` và `800x600` chỉ hiện 1 cột còn `840x820`, `1180x820`, `1440x900` hiện 2 khung trái/phải; kiểm tra `showHubAdaptiveSheet` ở `390x844` và `800x600`/`820x1180` giữ bottom sheet (`<= 560px` ở `medium`) còn `>= 840px` mở `Dialog`; kiểm tra `HubContentFrame` và `HubPage` nằm bên trong `Row` có rail `96px` vẫn đạt đúng `720px` cân giữa chứ không bị co thành `624px`.
  - [ ] **Step 2:** Chạy `cd /home/antigravity/chuotbeo8x/family-hub/mobile && /opt/flutter/bin/flutter test test/ui_audit/hub_adaptive_test.dart` -> mong đợi FAIL.
  - [ ] **Step 3:** Cài đặt `hub_adaptive.dart`, cập nhật `app_theme.dart` và `hub_components.dart` (`hubPagePadding`, `HubPage`).
  - [ ] **Step 4:** Chạy lại test mới và toàn bộ `cd /home/antigravity/chuotbeo8x/family-hub/mobile && /opt/flutter/bin/flutter test && /opt/flutter/bin/flutter analyze --no-fatal-infos lib` -> mong đợi PASS hết.
  - [ ] **Step 5:** Commit `Bố cục màn rộng: thêm hạ tầng HubAdaptiveScaffold, HubLayoutScope, HubListDetail và sửa hubPagePadding`.

#### Task 1.2: Tích hợp `HubAdaptiveScaffold` + `_WideNavigationSidebar` trong `main.dart` và thêm chế độ so từng điểm ảnh `390x844`
- **Files:**
  - Modify: `mobile/lib/main.dart` (thay thế `wide = width >= 768` dòng 1311 và `constraints.maxWidth < 480` dòng 1850 bằng `HubWindowClass`; tích hợp `HubAdaptiveScaffold` trong `_FamilyHubShell`: giữ nguyên `_RefinedBottomDock` cả ở đáy tại `compact < 600` và dọc `96px` với nhãn chữ rõ `13px` tại `medium 600–839`, giữ nguyên `AppBar` + `SosHeaderButton` + `_HeaderIconPill` + space pill + dải mùa lễ + banner dùng thử/hết phiên/xem như; dựng `_WideNavigationSidebar` nội bộ trong `main.dart` cho `expanded 220px` và `large 240px` tái sử dụng chính các nút/hành động đang có; chuyển space pill sang `HubClickable`)
  - Modify: `mobile/test/ui_audit/wide_layout_screenshots_test.dart` (bổ sung `--dart-define=CAPTURE_DIR=...` để lưu ảnh chụp mới vào thư mục riêng không ghi đè ảnh gốc, và bổ sung chế độ `--dart-define=COMPARE_390=true` cùng `--dart-define=ALLOW_DIFF_390=...` để render 25 màn tại `390x844` rồi so từng điểm ảnh với 25 ảnh gốc Giai đoạn 1 trong `docs/ui-audit/2026-12-06-man-rong/`)
- **Test:**
  - Modify: `mobile/test/ui_audit/hub_adaptive_test.dart` (bổ sung test `_FamilyHubShell` ở `390`, `800`, `820`, `1180`, `1440`)
- **Chi tiết TDD:**
  - [ ] **Step 1:** Viết test kiểm tra `_FamilyHubShell` dùng `HubAdaptiveScaffold`: ở `390x844` giữ nguyên `_RefinedBottomDock` ở đáy + `AppBar`; ở `820x1180` dùng `_RefinedBottomDock(vertical: true)` rộng `96px` chữ `13px` + `AppBar`; ở `1180x820` và `1440x900` dùng `_WideNavigationSidebar` (`220px` / `240px`) tái sử dụng space picker, 4 mục chính, nút Hộp thư kèm badge, nút Cài đặt, `SosHeaderButton` và nút Riêng tư mà không còn `AppBar` trống kéo dài 1100px, đồng thời vẫn hiển thị đầy đủ các banner dùng thử/hết phiên/xem như.
  - [ ] **Step 2:** Chạy test mới -> mong đợi FAIL.
  - [ ] **Step 3:** Cập nhật `mobile/lib/main.dart` và `mobile/test/ui_audit/wide_layout_screenshots_test.dart` (`CAPTURE_DIR`, `COMPARE_390`, `ALLOW_DIFF_390`).
  - [ ] **Step 4:** Chạy toàn bộ `flutter test`, `flutter analyze --no-fatal-infos lib`, `flutter build web --release`, và chạy so từng điểm ảnh `390x844`:
    `cd /home/antigravity/chuotbeo8x/family-hub/mobile && /opt/flutter/bin/flutter test --dart-define=COMPARE_390=true test/ui_audit/wide_layout_screenshots_test.dart`
    (bắt buộc **`0` điểm ảnh khác** trên cả 25 màn `390x844`).
  - [ ] **Step 5:** Commit `Bố cục màn rộng: tích hợp HubAdaptiveScaffold trong main.dart và kiểm tra pixel 390px`.

#### Kiểm chứng & bàn giao cuối Đợt 1
- [ ] Review code toàn bộ thay đổi Đợt 1 đạt `APPROVED`.
- [ ] Chạy `cd /home/antigravity/chuotbeo8x/family-hub/mobile && /opt/flutter/bin/flutter test` -> `All tests passed!`.
- [ ] Chạy `cd /home/antigravity/chuotbeo8x/family-hub/mobile && /opt/flutter/bin/flutter analyze --no-fatal-infos lib` -> không thêm cảnh báo mới.
- [ ] Chạy `cd /home/antigravity/chuotbeo8x/family-hub/mobile && /opt/flutter/bin/flutter test --dart-define=COMPARE_390=true test/ui_audit/wide_layout_screenshots_test.dart` -> **`0` điểm ảnh khác trên cả 25 màn `390x844`**.
- [ ] Chạy `cd /home/antigravity/chuotbeo8x/family-hub/mobile && /opt/flutter/bin/flutter build web --release` -> thành công.
- [ ] Push ngay nhánh `claude/bo-cuc-man-rong` lên `origin` và báo ngắn gọn kết quả Đợt 1 cho người dùng.

---

### Đợt 2: Màn chào & Hôm nay

#### Task 2.1: Thu gọn khung Màn chào, Đăng nhập & Nhập mã mời (`<= 560px`)
- **Files:**
  - Modify: `mobile/lib/features/onboarding/presentation/onboarding_screen.dart` (`OnboardingScreen` bước 0, 1, 2, 3 bọc `HubContentFrame(maxWidth: 560)`)
  - Modify: `mobile/lib/features/onboarding/presentation/sign_in_screen.dart` (`SignInScreen`, `openJoinWithCode`)
  - Modify: `mobile/lib/features/onboarding/presentation/account_identity_sheets.dart` (chuyển sang `showHubAdaptiveSheet`)
- **Test:**
  - Create: `mobile/test/ui_audit/onboarding_wide_test.dart`
- **Chi tiết TDD:**
  - [ ] **Step 1:** Viết test kiểm tra tại `1440x900` thẻ hero và 4 thẻ chọn của `OnboardingScreen` có chiều rộng `<= 560px` và căn giữa màn hình; tại `390x844` giữ nguyên không tràn.
  - [ ] **Step 2:** Chạy test mới -> FAIL.
  - [ ] **Step 3:** Bọc `HubContentFrame(maxWidth: HubBreakpoints.maxFormWidth)` cho cả 4 bước của `OnboardingScreen` và `SignInScreen`, thay `showModalBottomSheet` trong `account_identity_sheets.dart` sang `showHubAdaptiveSheet`.
  - [ ] **Step 4:** Chạy toàn bộ `flutter test && flutter analyze --no-fatal-infos lib` -> PASS.
  - [ ] **Step 5:** Commit `Bố cục màn rộng: căn giữa Màn chào và Đăng nhập tối đa 560px`.

#### Task 2.2: Chuyển màn Hôm nay (`TodayScreen`) sang lưới 2 cột ưu tiên
- **Files:**
  - Modify: `mobile/lib/features/today/presentation/today_screen.dart` (`TodayScreen`, `_MedicineRow`, thay 3 `GestureDetector` ở dòng `998, 1041, 2225` bằng `HubClickable`, chuyển sheet thuốc/chăm sóc sang `showHubAdaptiveSheet`)
- **Test:**
  - Create: `mobile/test/ui_audit/today_wide_test.dart`
- **Chi tiết TDD:**
  - [ ] **Step 1:** Viết test kiểm tra tại `1180x820` và `1440x900`, `TodayScreen` đặt khối Hero + Cần làm ngay + Việc hôm nay ở cột trái song song với thẻ Uống thuốc / Giỗ / Thuốc / Lịch / Bếp ở cột phải (`dx` cột phải lớn hơn `dx` cột trái), còn tại `390x844` và `820x1180` giữ 1 cột dọc cân đối không bị lệch `624px`.
  - [ ] **Step 2:** Chạy test mới -> FAIL.
  - [ ] **Step 3:** Cài đặt bố cục lưới thích ứng trong `today_screen.dart`: dùng `HubContentFrame(maxWidth: 1160)` bên trong vùng sau rail; khi `availableWidth >= 760` (`expanded` và `large` sau khi trừ rail) chia 2 cột `Row` với tỷ lệ `13:10`, trong phần `Nhịp cầu yêu thương` trên màn rộng hiển thị dạng lưới 2 thẻ ngang thay vì `OverflowBox` 1 thẻ; ở `compact` và `medium` giữ thứ tự 1 cột chuẩn.
  - [ ] **Step 4:** Chạy toàn bộ `flutter test && flutter analyze --no-fatal-infos lib` -> PASS.
  - [ ] **Step 5:** Commit `Bố cục màn rộng: nâng cấp màn Hôm nay dạng lưới 2 cột và bỏ lệch 624px`.

#### Kiểm chứng & bàn giao cuối Đợt 2
- [ ] Review code Đợt 2 đạt `APPROVED`.
- [ ] Chạy `flutter test` và `flutter analyze --no-fatal-infos lib` -> PASS.
- [ ] Chạy `COMPARE_390=true` trên `wide_layout_screenshots_test.dart` (nếu có màn thay đổi cố ý ở `390px` phải truyền `ALLOW_DIFF_390=...` và ghi rõ lý do; mặc định `0` điểm ảnh khác).
- [ ] Push ngay nhánh `claude/bo-cuc-man-rong` lên `origin` và báo ngắn gọn kết quả Đợt 2 cho người dùng.

---

### Đợt 3a: Sổ tay (`NotebookHubScreen` và 7 màn con)

#### Task 3a.1: Sổ tay (`NotebookHubScreen`) và 7 màn con dùng `HubListDetail` (`>= 840px`)
- **Files:**
  - Modify: `mobile/lib/features/notebook/presentation/notebook_hub_screen.dart` (`NotebookHubScreen`: khi `hubUsesSplitView` cho phép chọn nhóm ngay trên lưới trái/thanh trái và hiển thị nội dung mô-đun ở khung phải không cần đẩy route che lưới; sửa `_buildLoansView`, `_buildNotesView`, `_buildMealsView`, `_buildGenealogyBookView`)
  - Modify: `mobile/lib/features/notebook/presentation/tasks_plans_views.dart` (`TasksModuleView`, `PlansModuleView`, `_PlanDetailPage` tách phần thân tái sử dụng cho khung phải)
  - Modify: `mobile/lib/features/care/presentation/health_screens.dart` (`HealthView`, `PersonHealthScreen` tách phần thân)
  - Modify: `mobile/lib/features/kitchen/presentation/kitchen_screens.dart` (`MealPlanView`, `ShoppingListView`, `DishLibraryScreen`)
  - Modify: `mobile/lib/features/vehicles/presentation/vehicle_screens.dart` (`VehiclesView`, `VehicleDetailScreen` tách thân chi tiết xe cho khung phải)
  - Modify: `mobile/lib/features/education/presentation/education_screens.dart` (`EducationView`)
  - Modify: `mobile/lib/features/notebook/presentation/heritage_module_view.dart` (`HeritageModuleView`, `HeritageArticleReaderPage` tách phần thân bài viết đọc ngay ở khung phải, thay `GestureDetector` ảnh sang `HubClickable`)
  - Modify: `mobile/lib/features/appliances/presentation/appliance_screens.dart` (`AppliancesView`, `ApplianceDetailScreen`)
- **Test:**
  - Create: `mobile/test/ui_audit/notebook_wide_test.dart`
- **Chi tiết TDD:**
  - [ ] **Step 1:** Viết test hỏng cho `NotebookHubScreen`, `TasksModuleView`, `PlansModuleView`, `VehiclesView` và `HeritageModuleView` tại `1440x900`: chọn nhóm hoặc bài viết/kế hoạch/xe cập nhật khung chi tiết bên phải ngay trên cùng màn hình (không mất danh sách bên trái), đồng thời ở `390x844` và `800x600` vẫn đẩy trang như cũ.
  - [ ] **Step 2:** Chạy test mới -> FAIL.
  - [ ] **Step 3:** Áp dụng `HubListDetail` và tách thân chi tiết (`DetailBody`) cho toàn bộ nhóm Sổ tay; đặt nút thêm việc/kế hoạch/xe/bài mới gọn ở đầu cột trái khi chạy trong chế độ nhúng 2 khung để không bị trôi FAB góc màn hình.
  - [ ] **Step 4:** Chạy toàn bộ `flutter test && flutter analyze --no-fatal-infos lib` -> PASS.
  - [ ] **Step 5:** Commit `Bố cục màn rộng: chuyển Sổ tay và các mục con sang Danh sách - Chi tiết`.

#### Kiểm chứng & bàn giao cuối Đợt 3a
- [ ] Review code Đợt 3a đạt `APPROVED`.
- [ ] Chạy `flutter test` và `flutter analyze --no-fatal-infos lib` -> PASS.
- [ ] Chạy `COMPARE_390=true` trên `wide_layout_screenshots_test.dart` (ghi rõ nếu có ngoại lệ cố ý ở `ALLOW_DIFF_390`).
- [ ] Push ngay nhánh `claude/bo-cuc-man-rong` lên `origin` và báo ngắn gọn kết quả Đợt 3a cho người dùng.

---

### Đợt 3b: Thu chi (`FinancesScreen`) và Két (`VaultScreen`)

#### Task 3b.1: Thu chi (`FinancesScreen`) và Két giấy tờ (`VaultScreen`)
- **Files:**
  - Modify: `mobile/lib/features/finances/presentation/finances_screen.dart` (`FinancesScreen`: giới hạn và đưa thanh `Ghi nhanh khoản chi` vào trong cột trái thay vì `bottomNavigationBar` giãn 1408px; chia cột trái tóm tắt tháng + danh mục/hoá đơn và cột phải danh sách giao dịch + khung xem chi tiết giao dịch đang chọn; chuyển `GestureDetector` dòng 1537 sang `HubClickable`)
  - Modify: `mobile/lib/features/vault/presentation/vault_screen.dart` (`VaultScreen`: giữ nguyên thẻ chặn Web theo Lựa chọn A; trên bản native khi `hubUsesSplitView`, dùng `HubListDetail` đặt danh sách giấy tờ trái + khung xem thông tin và ảnh đã giải mã bên phải với khung ảnh rộng thay cho bottom sheet 220px)
- **Test:**
  - Create: `mobile/test/ui_audit/finances_vault_wide_test.dart`
- **Chi tiết TDD:**
  - [ ] **Step 1:** Viết test kiểm tra tại `1440x900` thanh `Ghi nhanh khoản chi` của `FinancesScreen` có chiều rộng `<= 520px` (không kéo 1408px), chọn 1 giao dịch hiện chi tiết ngay ở khung phải; kiểm tra `VaultScreen` ở `1440x900` (native) hiện đồng thời danh sách giấy tờ và khung chi tiết giấy tờ đang chọn.
  - [ ] **Step 2:** Chạy test mới -> FAIL.
  - [ ] **Step 3:** Cài đặt nâng cấp cho `finances_screen.dart` và `vault_screen.dart`.
  - [ ] **Step 4:** Chạy toàn bộ `flutter test && flutter analyze --no-fatal-infos lib` -> PASS.
  - [ ] **Step 5:** Commit `Bố cục màn rộng: sửa thanh ghi nhanh Thu chi và 2 khung Két giấy tờ`.

#### Kiểm chứng & bàn giao cuối Đợt 3b
- [ ] Review code Đợt 3b đạt `APPROVED`.
- [ ] Chạy `flutter test` và `flutter analyze --no-fatal-infos lib` -> PASS.
- [ ] Chạy `COMPARE_390=true` trên `wide_layout_screenshots_test.dart` (ghi rõ nếu có ngoại lệ cố ý ở `ALLOW_DIFF_390`).
- [ ] Push ngay nhánh `claude/bo-cuc-man-rong` lên `origin` và báo ngắn gọn kết quả Đợt 3b cho người dùng.

---

### Đợt 3c: Hộp thư (`InboxHubScreen`) và Tin nhắn (`ConversationListView`, `ConversationScreen`, `ThreadScreen`)

#### Task 3c.1: Hộp thư & Tin nhắn (`InboxHubScreen`, `ConversationListView`, `ConversationScreen`, `ThreadScreen`)
- **Files:**
  - Modify: `mobile/lib/features/inbox/presentation/inbox_hub_screen.dart` (`InboxHubScreen`: đặt `HubSegmentedBar` 3 tab trong `HubContentFrame` đồng bộ chiều ngang với nội dung, tránh giãn `1408px`; tách chế độ 2 khung cho tab Thông báo & Cần duyệt từ `>= 840px`)
  - Modify: `mobile/lib/features/inbox/presentation/conversation_screens.dart` (`ConversationListView`, `ConversationScreen`, `ThreadScreen`: trên `>= 840px`, cột trái là danh sách kênh + nhắn riêng rộng `320–360px`, cột phải nhúng trực tiếp `ConversationBody` của kênh đang chọn với chiều rộng thẻ tin + `MessageComposer` giới hạn `<= 820px` căn giữa; chuỗi trả lời `ThreadScreen` mở thành ngăn phụ bên phải hoặc hộp thoại rộng)
- **Test:**
  - Create: `mobile/test/ui_audit/inbox_messages_wide_test.dart`
- **Chi tiết TDD:**
  - [ ] **Step 1:** Viết test hỏng kiểm tra ở `1440x900`: thanh `Thông báo | Tin nhắn | Cần duyệt` không vượt quá bề rộng vùng nội dung chuẩn; ở tab Tin nhắn, danh sách kênh (`Cả nhà`, `Thư ông bà`, ...) và nội dung cuộc trò chuyện `Cả nhà` + `MessageComposer` hiển thị cạnh nhau đồng thời, mỗi `MessageCard` và thanh composer rộng `<= 820px`.
  - [ ] **Step 2:** Chạy test mới -> FAIL.
  - [ ] **Step 3:** Cập nhật `inbox_hub_screen.dart` và `conversation_screens.dart`.
  - [ ] **Step 4:** Chạy toàn bộ `flutter test && flutter analyze --no-fatal-infos lib` -> PASS.
  - [ ] **Step 5:** Commit `Bố cục màn rộng: Hộp thư và Tin nhắn 2 khung song song, giới hạn chiều ngang chat`.

#### Kiểm chứng & bàn giao cuối Đợt 3c
- [ ] Review code Đợt 3c đạt `APPROVED`.
- [ ] Chạy `flutter test` và `flutter analyze --no-fatal-infos lib` -> PASS.
- [ ] Chạy `COMPARE_390=true` trên `wide_layout_screenshots_test.dart` (ghi rõ nếu có ngoại lệ cố ý ở `ALLOW_DIFF_390`).
- [ ] Push ngay nhánh `claude/bo-cuc-man-rong` lên `origin` và báo ngắn gọn kết quả Đợt 3c cho người dùng.

---

### Đợt 3d: Gia đình & Hồ sơ (`SpaceHubScreen`, `MemberProfileScreen`), Quỹ họ (`ClanFundScreen`), Khuyến học (`ScholarshipView`)

#### Task 3d.1: Không gian & Hồ sơ thành viên, Quỹ họ, Khuyến học
- **Files:**
  - Modify: `mobile/lib/features/hub/presentation/space_hub_screen.dart` (`SpaceHubScreen`: Tab Gia đình / Dòng họ dùng `HubListDetail` đặt danh sách thành viên + thẻ Gia phả trái, `MemberProfileBody` phải; Tab Cá nhân xếp 2 cột hồ sơ + danh sách cài đặt nhanh; chuyển `GestureDetector` dòng 259 sang `HubClickable`)
  - Modify: `mobile/lib/features/members/presentation/member_profile_screen.dart` (`MemberProfileScreen`: tách `MemberProfileBody` tái sử dụng được trong khung phải của `SpaceHubScreen`; khi mở độc lập ở màn rộng bọc `HubContentFrame(maxWidth: 760)`, 3 nút `Gọi | Nhắn | Sửa` giới hạn gọn thay vì 450px/nút)
  - Modify: `mobile/lib/features/clan_fund/presentation/clan_fund_screen.dart` (`ClanFundScreen`, `FundCampaignScreen`: `HubListDetail` đợt quỹ trái + chi tiết đợt/sổ thu chi phải)
  - Modify: `mobile/lib/features/scholarship/presentation/scholarship_screens.dart` (`ScholarshipView`: cột trái Đợt hiện tại + Nộp thành tích + Chờ duyệt + Đợt trước; cột phải Bảng vàng + khung xem/duyệt chi tiết hồ sơ, 2 nút `Nộp thành tích` / `Ghi thẳng vào Bảng vàng` đặt vừa cột thay vì `720px`)
- **Test:**
  - Create: `mobile/test/ui_audit/space_clan_wide_test.dart`
- **Chi tiết TDD:**
  - [ ] **Step 1:** Viết test kiểm tra ở `1440x900`: `SpaceHubScreen` (Gia đình) hiển thị đồng thời danh sách thành viên và hồ sơ người đầu tiên/đang chọn ở bên phải; `MemberProfileScreen` độc lập không kéo giãn nút `Gọi` quá `240px`; `ClanFundScreen` chọn đợt quỹ hiện sổ thu chi ngay ở bên phải.
  - [ ] **Step 2:** Chạy test mới -> FAIL.
  - [ ] **Step 3:** Cập nhật `space_hub_screen.dart`, `member_profile_screen.dart`, `clan_fund_screen.dart` và `scholarship_screens.dart`.
  - [ ] **Step 4:** Chạy toàn bộ `flutter test && flutter analyze --no-fatal-infos lib` -> PASS.
  - [ ] **Step 5:** Commit `Bố cục màn rộng: Gia đình - Hồ sơ, Quỹ họ và Khuyến học dạng 2 khung`.

#### Kiểm chứng & bàn giao cuối Đợt 3d
- [ ] Review code Đợt 3d đạt `APPROVED`.
- [ ] Chạy `flutter test` và `flutter analyze --no-fatal-infos lib` -> PASS.
- [ ] Chạy `COMPARE_390=true` trên `wide_layout_screenshots_test.dart` (ghi rõ nếu có ngoại lệ cố ý ở `ALLOW_DIFF_390`).
- [ ] Push ngay nhánh `claude/bo-cuc-man-rong` lên `origin` và báo ngắn gọn kết quả Đợt 3d cho người dùng.

---

### Đợt 4: Lịch và Gia phả (`Supporting Pane`)

#### Task 4.1: Lịch (`CalendarScreen` + `calendar_item_detail_sheet.dart`) 2 cột kèm khung phụ
- **Files:**
  - Modify: `mobile/lib/features/calendar/presentation/calendar_screen.dart` (`CalendarScreen`: trên `>= 840px`, cột trái giữ lọc không gian + bảng Tuần/Tháng cân đối + lọc loại lịch + nút `+ Thêm sự kiện` nằm gọn dưới/trên bảng; cột phải cuộn độc lập hiển thị Quá hạn + Lịch ngày đang chọn + thẻ chi tiết mục đang chọn hoặc mở `showHubAdaptiveSheet`)
  - Modify: `mobile/lib/features/calendar/presentation/calendar_item_detail_sheet.dart` (tách `UnifiedCalendarItemDetailBody` nhúng được vào khung phụ phải ở `>= 840px` hoặc mở qua `showHubAdaptiveSheet` ở `< 840px`)
- **Test:**
  - Create: `mobile/test/ui_audit/calendar_wide_test.dart`
- **Chi tiết TDD:**
  - [ ] **Step 1:** Viết test hỏng tại `1180x820` và `1440x900`: khi chọn chế độ `Tháng`, tiêu đề `Tháng ...` vẫn hiển thị nguyên vẹn không bị cuộn mất đầu; bảng tháng ở bên trái và danh sách "Quá hạn" / "Ngày ..." hiển thị song song bên phải.
  - [ ] **Step 2:** Chạy test mới -> FAIL.
  - [ ] **Step 3:** Cài đặt bố cục 2 cột trong `calendar_screen.dart` và `calendar_item_detail_sheet.dart`, thay các `GestureDetector` ô ngày sang `HubClickable`.
  - [ ] **Step 4:** Chạy toàn bộ `flutter test && flutter analyze --no-fatal-infos lib` -> PASS.
  - [ ] **Step 5:** Commit `Bố cục màn rộng: Lịch tuần tháng song song với danh sách ngày bên phải`.

#### Task 4.2: Gia phả (`GenealogyDualView`, `PatrilinealTreeWidget`, `EgoNetworkGraphWidget`) cây + bảng phải
- **Files:**
  - Modify: `mobile/lib/features/genealogy/presentation/genealogy_dual_view.dart` (`GenealogyDualView`: giới hạn chiều rộng thanh `Cây phụ hệ | Mạng lưới 360°` tối đa `420px` và thanh `Tìm tên` tối đa `360px` trên màn rộng; thêm thanh công cụ thu phóng `Thu nhỏ / Đặt giữa / Phóng to` cho chuột; khi `>= 840px` chọn một người sẽ mở khung chi tiết `360–400px` trượt/gắn bên phải cây thay vì sheet che cây, nhấn `Esc` hoặc nút `X` để đóng; khi `< 840px` dùng `showHubAdaptiveSheet`)
  - Modify: `mobile/lib/features/genealogy/widgets/patrilineal_tree_widget.dart` (thay `GestureDetector` dòng `264, 388` bằng `HubClickable` có hover + `SystemMouseCursors.click`, làm nổi bật người đang chọn ở khung phải)
  - Modify: `mobile/lib/features/genealogy/widgets/ego_network_graph_widget.dart` (thay `GestureDetector` dòng `139, 226` bằng `HubClickable`)
- **Test:**
  - Create: `mobile/test/ui_audit/genealogy_wide_test.dart`
- **Chi tiết TDD:**
  - [ ] **Step 1:** Viết test hỏng tại `1440x900`: thanh công cụ tìm kiếm không giãn quá `420px`, bấm vào thành viên trên cây mở khung chi tiết bên phải ngay cạnh cây mà không mở modal bottom sheet che đáy; có nút đặt giữa/thu phóng; rê chuột có con trỏ click.
  - [ ] **Step 2:** Chạy test mới -> FAIL.
  - [ ] **Step 3:** Cài đặt khung chi tiết phải + thu gọn toolbar + nút zoom + `HubClickable` cho `genealogy_dual_view.dart`, `patrilineal_tree_widget.dart`, `ego_network_graph_widget.dart`.
  - [ ] **Step 4:** Chạy toàn bộ `flutter test && flutter analyze --no-fatal-infos lib` -> PASS.
  - [ ] **Step 5:** Commit `Bố cục màn rộng: Gia phả kèm bảng chi tiết bên phải và hỗ trợ chuột`.

#### Kiểm chứng & bàn giao cuối Đợt 4
- [ ] Review code Đợt 4 đạt `APPROVED`.
- [ ] Chạy `flutter test` và `flutter analyze --no-fatal-infos lib` -> PASS.
- [ ] Chạy `COMPARE_390=true` trên `wide_layout_screenshots_test.dart` (ghi rõ nếu có ngoại lệ cố ý ở `ALLOW_DIFF_390`).
- [ ] Push ngay nhánh `claude/bo-cuc-man-rong` lên `origin` và báo ngắn gọn kết quả Đợt 4 cho người dùng.

---

### Đợt 5: Cài đặt, Form & Sheet (`>= 840px`), Chế độ Người cao tuổi và Chuột/Bàn phím toàn app

#### Task 5.1: Cài đặt (`SettingsScreen`) 2 cột danh mục trái + nội dung phải (`>= 840px`)
- **Files:**
  - Modify: `mobile/lib/features/settings/presentation/settings_screen.dart` (`SettingsScreen`: ở `medium 600–839` căn giữa thanh tab khớp `maxWidth: 720`; ở `>= 840` bỏ `AppBar.bottom` kéo giãn `1408px`, chuyển thành cột danh mục trái `240px` liệt kê `Ứng dụng`, `Cá nhân`, `Không gian (Cá nhân / Gia đình / Dòng họ)` + khung nội dung phải `HubContentFrame(maxWidth: 720)`; thay `GestureDetector` `_tierTab` và dòng 1409, 1850 bằng `HubClickable`)
  - Modify: `mobile/lib/features/settings/presentation/account_sync_section.dart`, `mobile/lib/features/settings/presentation/clan_cloud_section.dart`
- **Test:**
  - Create: `mobile/test/ui_audit/settings_wide_test.dart`
- **Chi tiết TDD:**
  - [ ] **Step 1:** Viết test kiểm tra tại `1440x900` không có thanh tab rộng `> 720px`, danh mục trái và nội dung phải nằm song song; nhấn chọn `Không gian` cập nhật khung phải; tại `820x1180` thanh tab khớp `<= 720px`; tại `390x844` giữ nguyên 3 tab ở `AppBar.bottom`.
  - [ ] **Step 2:** Chạy test mới -> FAIL.
  - [ ] **Step 3:** Cài đặt `SettingsScreen` thích ứng và các `HubClickable`.
  - [ ] **Step 4:** Chạy toàn bộ `flutter test && flutter analyze --no-fatal-infos lib` -> PASS.
  - [ ] **Step 5:** Commit `Bố cục màn rộng: Cài đặt 2 cột danh mục trái và bỏ thanh tab kéo giãn`.

#### Task 5.2: Chuẩn hoá toàn bộ Form, Detail Sheet, Action Sheet và Bộ chọn theo 3 ngưỡng (`< 600`, `600–839`, `>= 840`)
- **Files:**
  - Modify: `mobile/lib/core/widgets/hub_components.dart` (`openFullScreenForm`, `_FullScreenFormScaffold`)
  - Modify: `mobile/lib/core/widgets/hub_kit.dart` (`showHubSheet`, `showHubActionSheet`)
  - Modify: `mobile/lib/core/widgets/hub_detail_sheet.dart` (`showHubDetailSheet`)
  - Modify: `mobile/lib/core/widgets/hub_select.dart` (`showHubSelectSheet`, `_HubSelectSheet`, `_HubChip`)
  - Modify: `mobile/lib/core/widgets/hub_date_time_picker.dart` (`_pickDayMonth`)
  - Modify: `mobile/lib/core/widgets/hub_lunar_date_picker.dart` (`showHubLunarDatePicker`)
  - Modify: `mobile/lib/core/widgets/member_picker.dart`
- **Test:**
  - Create: `mobile/test/ui_audit/forms_sheets_wide_test.dart`
- **Chi tiết TDD:**
  - [ ] **Step 1:** Viết test kiểm tra đủ 3 ngưỡng:
    - Ở `390x844 (< 600)`: `openFullScreenForm` mở toàn màn (`Navigator.push`); `showHubActionSheet` / `showHubDetailSheet` / `showHubSelectSheet` giữ bottom sheet đáy có `HubSheetHandle`.
    - Ở `800x600` và `820x1180` (`medium 600–839`): `openFullScreenForm` VẪN mở toàn màn (`Navigator.push`), phần thân + nút `Lưu` gói vào khung giữa rộng `<= 560px`; `showHubActionSheet`, `showHubDetailSheet`, `showHubSheet`, `showHubSelectSheet` và các picker VẪN là bottom sheet đáy có `HubSheetHandle` (KHÔNG phải `Dialog`), chỉ giới hạn `maxWidth <= 560px`.
    - Ở `1180x820` và `1440x900` (`>= 840`): `openFullScreenForm` mở `Dialog` nổi giữa màn rộng `<= 560px` (KHÔNG dùng `AlertDialog`), giữ `CloseButton` + `Esc` khi chưa sửa đóng ngay và khi đã gõ chữ hỏi `"Bỏ thay đổi?"`; `showHubActionSheet` mở `Dialog` gọn `<= 420px` bỏ `HubSheetHandle`; `showHubDetailSheet`, `showHubSheet`, `showHubSelectSheet` và các picker mở `Dialog` gọn `<= 520–560px` bỏ `HubSheetHandle`.
  - [ ] **Step 2:** Chạy test mới -> FAIL.
  - [ ] **Step 3:** Cập nhật các hàm mở form/sheet/picker theo đúng 3 ngưỡng: `< 600` giữ nguyên, `600–839` giữ pushed form / bottom sheet tối đa `560px`, chỉ `>= 840px` mới đổi sang `Dialog` thích ứng (không dùng `AlertDialog`).
  - [ ] **Step 4:** Chạy toàn bộ `flutter test && flutter analyze --no-fatal-infos lib` -> PASS.
  - [ ] **Step 5:** Commit `Bố cục màn rộng: chuẩn hoá Form, Sheet và Bộ chọn theo ngưỡng 840px`.

#### Task 5.3: Chế độ Người cao tuổi giữ 1 cột + Chuột, Thanh cuộn & Phím tắt (`Esc` / `Enter`) toàn app
- **Files:**
  - Modify: `mobile/lib/main.dart` (thêm `_HubDesktopScrollBehavior` bật `Scrollbar` toàn app trên Web/Desktop, căn giữa gọn AppBar của Chế độ Người cao tuổi không để nút `"Về giao diện thường"` trôi quá xa tiêu đề)
  - Modify: `mobile/lib/features/senior/presentation/senior_dashboard_screen.dart` (đảm bảo luôn giữ 1 cột `<= 720px`, thay `showModalBottomSheet` dòng `73` sang `showHubAdaptiveSheet`, kiểm tra chữ 1 dòng `hubButtonLabel` tại `textScale: 1.6`)
  - Modify: `mobile/lib/features/senior/presentation/emergency_card.dart` (thay `GestureDetector` dòng `209` bằng `HubClickable`), `mobile/lib/features/senior/presentation/sos_screen.dart` (căn giữa nội dung SOS `<= 600px` trên màn rộng)
  - Modify: `mobile/lib/features/inbox/presentation/conversation_screens.dart` (bắt phím `Enter` gửi tin nhắn trong `MessageComposer`, giữ `Shift+Enter` xuống dòng và an toàn với bộ gõ IME tiếng Việt)
  - Modify: `mobile/lib/features/tools/presentation/tools_screens.dart`, `mobile/lib/features/hub/presentation/clan_pdf_export_page.dart`, `mobile/lib/features/scholarship/presentation/scholarship_screens.dart` (quét nốt các `GestureDetector` còn lại chuyển sang `HubClickable` và kiểm tra `Esc` đóng dialog xem ảnh)
- **Test:**
  - Create: `mobile/test/ui_audit/desktop_interaction_senior_test.dart`
- **Chi tiết TDD:**
  - [ ] **Step 1:** Viết test kiểm tra: (a) nhấn `Enter` trong `MessageComposer` gửi tin nhắn, nhấn `Shift+Enter` thêm dòng mới; (b) `SeniorDashboardScreen` tại `1440x900` với `textScale: 1.6` chỉ có 1 cột thẻ, không tràn/wrap nhãn nút; (c) mọi `HubClickable` dùng `SystemMouseCursors.click`.
  - [ ] **Step 2:** Chạy test mới -> FAIL.
  - [ ] **Step 3:** Cài đặt `_HubDesktopScrollBehavior`, `MessageComposer` shortcut phím `Enter`/`Shift+Enter`, gia cố `SeniorDashboardScreen`/`SosScreen`/`EmergencyCard` và nốt `HubClickable` toàn app.
  - [ ] **Step 4:** Chạy toàn bộ `flutter test && flutter analyze --no-fatal-infos lib` -> PASS.
  - [ ] **Step 5:** Commit `Tương tác máy tính: thanh cuộn, hover/con trỏ, phím Esc/Enter và giữ Senior 1 cột`.

#### Kiểm chứng & bàn giao cuối Đợt 5
- [ ] Review code Đợt 5 đạt `APPROVED`.
- [ ] Chạy `flutter test` và `flutter analyze --no-fatal-infos lib` -> PASS.
- [ ] Chạy `COMPARE_390=true` trên `wide_layout_screenshots_test.dart` (ghi rõ nếu có ngoại lệ cố ý ở `ALLOW_DIFF_390`).
- [ ] Push ngay nhánh `claude/bo-cuc-man-rong` lên `origin` và báo ngắn gọn kết quả Đợt 5 cho người dùng.

---

### Đợt 6: Ảnh đối chứng 4 cỡ, hồi quy `390px`, tài liệu, build Web + APK v8 và push nhánh (KHÔNG tự gộp `main`)

#### Task 6.1: Chụp 100 ảnh đối chứng sau nâng cấp vào `sau-nang-cap/`, test hồi quy `390px` & đối chiếu từng điểm ảnh `390x844`
- **Files:**
  - Modify: `mobile/test/ui_audit/wide_layout_screenshots_test.dart` (cập nhật tương tác chụp/kiểm tra điều kiện sau nâng cấp cho các màn đã đổi sang 2 khung tại `1180`/`1440` nếu cần, giữ chụp đủ 25 màn x 4 cỡ và giữ nguyên chế độ `COMPARE_390=true` so với 25 ảnh gốc Giai đoạn 1)
  - Create: `mobile/test/ui_audit/phone_regression_390_test.dart` (xác minh ở `390x844`: điều hướng đáy 4 tab, mở nhóm Sổ tay đẩy trang mới, mở form toàn màn, mở bottom sheet có tay nắm kéo, Senior mode `textScale: 1.6` không overflow)
- **Chi tiết:**
  - [ ] **Step 1:** Viết `phone_regression_390_test.dart` kiểm tra toàn bộ hành vi điện thoại `390x844` và Senior mode `textScale: 1.6` tại cả `390x844` và `1440x900`.
  - [ ] **Step 2:** Chạy bộ chụp 100 ảnh đối chứng sau nâng cấp vào thư mục riêng (tuyệt đối giữ nguyên 100 ảnh gốc Giai đoạn 1):
    `cd /home/antigravity/chuotbeo8x/family-hub/mobile && /opt/flutter/bin/flutter test --dart-define=CAPTURE_SCREENSHOTS=true --dart-define=CAPTURE_DIR=../docs/ui-audit/2026-12-06-man-rong/sau-nang-cap test/ui_audit/wide_layout_screenshots_test.dart`
  - [ ] **Step 3:** Chạy đối chiếu từng điểm ảnh `390x844`:
    `cd /home/antigravity/chuotbeo8x/family-hub/mobile && /opt/flutter/bin/flutter test --dart-define=COMPARE_390=true test/ui_audit/wide_layout_screenshots_test.dart`
    (kèm `--dart-define=ALLOW_DIFF_390=...` nếu có màn cố ý sửa đã giải thích rõ; xác nhận mắt trực tiếp trên bộ ảnh `sau-nang-cap/` ở cả `390x844`, `820x1180`, `1180x820`, `1440x900`).
  - [ ] **Step 4:** Commit `Kiểm thử: thêm test hồi quy điện thoại 390px và ảnh đối chứng 4 cỡ sau nâng cấp`.

#### Task 6.2: Cập nhật tài liệu dự án, kiểm tra toàn phần, build Web + APK v8 và push nhánh `claude/bo-cuc-man-rong`
- **Files:**
  - Modify: `docs/superpowers/BAN-GIAO-dong-bo.md` (hoặc bổ sung mục hoàn tất bố cục màn rộng)
  - Modify: `docs/PROGRESS.md`
  - Modify: `README.md`
  - Modify: `docs/design-system.md` (cập nhật 4 mức `HubWindowClass` và bảng mẫu bố cục thích ứng)
- **Chi tiết:**
  - [ ] **Step 1:** Cập nhật đầy đủ 4 tài liệu trên bằng tiếng Việt đơn giản, không emoji.
  - [ ] **Step 2:** Chạy tuần tự toàn bộ lệnh xác minh (không chạy song song):
    1. `cd /home/antigravity/chuotbeo8x/family-hub/mobile && /opt/flutter/bin/flutter analyze --no-fatal-infos lib`
    2. `cd /home/antigravity/chuotbeo8x/family-hub/mobile && /opt/flutter/bin/flutter test`
    3. `cd /home/antigravity/chuotbeo8x/family-hub/mobile && /opt/flutter/bin/flutter test --dart-define=COMPARE_390=true test/ui_audit/wide_layout_screenshots_test.dart`
    4. `cd /home/antigravity/chuotbeo8x/family-hub/mobile && /opt/flutter/bin/flutter build web --release`
    5. `cd /home/antigravity/chuotbeo8x/family-hub/mobile && /opt/flutter/bin/flutter build apk --release --split-per-abi --target-platform android-arm64 --obfuscate --split-debug-info=build/symbols`
  - [ ] **Step 3:** Commit tài liệu hoàn tất Giai đoạn 2 (**KHÔNG tự gộp vào `main`**).

#### Kiểm chứng & bàn giao cuối Đợt 6
- [ ] Review code & tài liệu Đợt 6 đạt `APPROVED`.
- [ ] Đủ 5 lệnh xác minh ở Task 6.2 Step 2 chạy tuần tự thành công (analyze `--no-fatal-infos`, test, `COMPARE_390=true`, build Web, build APK v8 arm64).
- [ ] Push nhánh `claude/bo-cuc-man-rong` lên `origin` (`git push origin claude/bo-cuc-man-rong`) và báo cáo tổng kết toàn bộ Giai đoạn 2 để người dùng duyệt trước khi gộp vào `main`.
