# Bố cục màn hình rộng (Máy tính bảng & Web/Desktop) — Kế hoạch triển khai (Giai đoạn 2)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.
>
> **Trình tự & nhánh làm việc:** Tiếp nối Giai đoạn 1 (khảo sát hiện trạng và ảnh chụp tại `docs/ui-audit/2026-12-06-man-rong/DANH-GIA.md`). Bắt đầu thực hiện sau khi chủ dự án chốt 3 điểm trong mục **Cần người dùng quyết định**. Làm việc trên nhánh `claude/bo-cuc-man-rong` tách từ `main` (hoặc tạo nhánh mới từ `main` sau khi gộp tài liệu Giai đoạn 1).

**Mục tiêu:** Nâng cấp toàn bộ giao diện Gia Ký (Family Hub) đạt chuẩn thích ứng 4 mức cửa sổ của Material 3 (`Compact`, `Medium`, `Expanded`, `Large`) trên máy tính bảng dọc/ngang, trình duyệt Web và máy tính để bàn (`820x1180`, `1180x820`, `1440x900`), chấm dứt tình trạng dồn cột `624–720px` lệch tâm, kéo giãn `1408px`, đẩy route che danh sách và form/sheet tràn màn hình, đồng thời **giữ nguyên 100% bố cục gọn trên điện thoại (`390x844`)** và giữ nguyên **Chế độ Người cao tuổi 1 cột**.

**Cách làm:**
- Giai đoạn 1 đã chụp đủ 100 ảnh hiện trạng ở 4 cỡ (`390x844`, `820x1180`, `1180x820`, `1440x900`) và đối chiếu mã nguồn (`DANH-GIA.md`).
- Giai đoạn 2 triển khai thành **6 đợt tuần tự**:
  - **Đợt 1:** Xây hạ tầng dùng chung (`hub_adaptive.dart`, `HubWindowClass`, `HubAdaptiveScaffold`, `HubListDetail`, `showHubAdaptiveSheet`, sửa `hubPagePadding` và `HubPage`) và tích hợp `HubAdaptiveScaffold` vào `mobile/lib/main.dart`.
  - **Đợt 2:** Căn giữa Màn chào / Đăng nhập (`<= 560px`) và nâng cấp màn Hôm nay sang lưới 2–3 cột ưu tiên rõ ràng.
  - **Đợt 3:** Chuyển toàn bộ nhóm màn Danh sách - Chi tiết (`Sổ tay` + các mô-đun con, `Thu chi`, `Két`, `Hộp thư & Tin nhắn`, `Gia đình & Hồ sơ`, `Quỹ họ`, `Khuyến học`).
  - **Đợt 4:** Chuyển **Lịch** và **Gia phả** sang bố cục nội dung chính + khung chi tiết bên phải.
  - **Đợt 5:** Chuẩn hoá **Cài đặt** (danh mục trái + nội dung phải), **Form & Sheet** nổi gọn, **Chế độ Người cao tuổi** (giữ 1 cột), cùng **Chuột, Thanh cuộn & Phím tắt (`Esc`/`Enter`)** toàn ứng dụng.
  - **Đợt 6:** Kiểm thử tổng thể 4 cỡ màn hình, test hồi quy giữ nguyên điện thoại `390px` và Senior mode `textScale: 1.6`, cập nhật tài liệu dự án, gộp nhánh và dựng bản phát hành APK v8 + Web.

**Công nghệ:** Flutter Material 3 (`LayoutBuilder`, `NavigationRail`, `Shortcuts`/`CallbackShortcuts`, `MouseRegion`, `Scrollbar`, `MaterialScrollBehavior`), `flutter_test` (golden/screenshot + regression tests ở 4 cỡ cửa sổ).

**Tài liệu nền:**
- Báo cáo hiện trạng 25 màn hình: `docs/ui-audit/2026-12-06-man-rong/DANH-GIA.md`
- Hệ thống thiết kế & quy tắc mẫu: `docs/design-system.md`, `docs/PATTERNS.md`, `docs/plans/product_decisions_log.md`
- Giao diện web & Két đã chốt (Lựa chọn A): `docs/superpowers/plans/2026-12-06-anh-web-ket.md`

---

## Quy tắc chung của dự án

- **Điều kiện chạy test & kiểm tra tĩnh:**
  - Mọi commit phải chạy `cd mobile && /opt/flutter/bin/flutter test` in `All tests passed!`.
  - `cd mobile && /opt/flutter/bin/flutter analyze lib`: không thêm cảnh báo hay lỗi mới nào (chấp nhận baseline sẵn có: các deprecation của `package:flutter/material.dart`, và 2 cảnh báo `unnecessary_import` ở `kinship_lookup_screen.dart:5`, `vault_screen.dart:1`).
  - Không chạy `dart format` lên tệp có sẵn ngoài phạm vi thay đổi.
  - Nếu chạm bản Web (`mobile/lib/main.dart`, `mobile/lib/core/platform/...`), chạy thêm `cd mobile && /opt/flutter/bin/flutter build web --release`.
- **Ràng buộc giao diện & nghiệp vụ bắt buộc:**
  - **Giữ nguyên điện thoại (`390x844`):** Mọi màn tại `width < 600` (mức `compact`) phải giữ đúng hành vi, bố cục 1 cột, thanh điều hướng đáy, sheet đáy và luồng đẩy trang như hiện tại.
  - **Tiếng Việt đơn giản, tuyệt đối không dùng emoji** trên giao diện, nhãn nút và thông báo.
  - **Chế độ Người cao tuổi (`isSeniorMode == true`):** Giữ **1 cột duy nhất** ở mọi cỡ màn hình (chỉ nới lề hợp lý `<= 720px`, tuyệt đối không chia 2–3 khung), chữ trên nút chính giữ một dòng (`hubButtonLabel`, `maxLines: 1`, `softWrap: false`, không xuống dòng ở `textScale: 1.6`).
  - **Thống nhất kiểu chọn & màu sắc:** Dùng `HubChoiceChips`, `HubProvincePicker`, `HubSelectField`, `HubSegmentedBar`; màu chính xanh ngọc (`AppTheme.primaryEmerald` / `AppTheme.primaryEmeraldDark`); menu `"⋮"` mở `showHubActionSheet` (gọn trên màn rộng); nút xoá dùng viền đỏ (`hubDangerOutlinedStyle`); luôn xem chi tiết trước khi sửa.
  - **Giữ nguyên ẩn Két trên Web (Lựa chọn A):** `PlatformCapabilities.canAccessVault` trên trình duyệt Web vẫn hiện thẻ thông báo *"Két giấy tờ chỉ mở trên điện thoại để bảo vệ an toàn"*, chỉ bật bố cục 2 khung Danh sách - Chi tiết cho Két trên máy tính bảng/máy tính chạy bản cài đặt (native).
- **Quy trình & commit:**
  - Làm tuần tự theo TDD từng Task: viết test hỏng -> chạy test FAIL -> cài đặt -> chạy test + analyze PASS -> commit tiếng Việt, không thêm dòng `Claude-Session`.

---

## Chỗ dễ sai cần tránh

1. **Lỗi đọc `MediaQuery.sizeOf(context).width` thay vì bề rộng thực tế của vùng chứa (`LayoutBuilder`):** `hubPagePadding` (`hub_components.dart:710`) đang lấy tổng bề rộng cửa sổ (1440px) thay vì bề rộng bên trong khung sau khi đã trừ thanh điều hướng dọc (96px hoặc 220–240px). Kết quả đã khiến 4 tab chính bị bóp còn `624px` và lệch sang phải! Mọi phép tính lề và rẽ nhánh cột trong màn hình con BẮT BUỘC phải dựa vào `constraints.maxWidth` của `LayoutBuilder` (hoặc đọc một `HubLayoutScope` cung cấp bề rộng vùng nội dung), chỉ dùng `MediaQuery.sizeOf(context).width` cho cấp vỏ app (`HubWindowClass`) và hộp thoại/sheet cấp root.
2. **Dùng `Navigator.push` trong nhánh `List-Detail` làm mất khung hai cột hoặc làm hỏng bài test cũ trên điện thoại:** Khi test widget mặc định chạy ở khổ `800x600` (khổ mặc định của `WidgetTester` trong `flutter test`!) hoặc `390x844`:
   - Lưu ý cực kỳ quan trọng: Khổ mặc định của `flutter_test` là **`800x600`**! Nếu đặt ngưỡng `List-Detail` tại `>= 600` hoặc quên kiểm tra ngưỡng, hàng loạt bài test cũ trên `mobile/test/*_test.dart` (tìm nút Back, tìm `AppBar` của màn pushed, hoặc `tester.pumpAndSettle`) có thể bị ảnh hưởng!
   - Đặt ngưỡng `List-Detail` từ **`>= 840px`** (`expanded` và `large`) giúp toàn bộ bài test chạy ở khổ mặc định `800x600` lẫn điện thoại `390x844` đi đúng luồng chuẩn `compact/medium`, đồng thời máy tính bảng ngang (`1180`) và máy tính (`1440`) dùng `List-Detail`. Các test cũ nếu cần giữ nguyên hành vi màn pushed vẫn hoạt động ổn định, còn test màn rộng mới sẽ dùng `t.view.physicalSize = Size(1180, 820)` / `Size(1440, 900)`.
3. **Bọc `Scaffold` bên trong `HubListDetail` mà không xử lý `FloatingActionButton` hoặc `AppBar` lồng nhau:** Hiện `TasksModuleView`, `PlansModuleView`, `VehiclesView`, `EducationView`, `HeritageModuleView`, `FinancesScreen`, `ClanFundScreen` mỗi widget tự tạo một `Scaffold` riêng có `floatingActionButton` và/hoặc `appBar`. Khi nhúng vào cột trái hoặc cột phải của `HubListDetail`, phải chỉnh vị trí nút thêm (đặt trong header cột danh sách hoặc gọn bên trong khung trái) để FAB không văng ra tận góc dưới phải của cả cửa sổ `1440x900`.
4. **Hỏng cơ chế kiểm tra thay đổi chưa lưu (`_hasChanges`) khi đổi `openFullScreenForm` sang hộp thoại giữa màn:** `_FullScreenFormScaffoldState` (`hub_components.dart:1110-1210`) dựa vào `PopScope(canPop: false)` để hỏi `"Bỏ thay đổi?"`. Khi hiển thị dạng `Dialog` trên màn rộng (`>= 600`), vẫn phải giữ nguyên `PopScope` + bắt phím `Esc` và bấm nền ngoài (`barrierDismissible: false` khi đang có thay đổi hoặc chuyển qua `_confirmLeave()`), nếu không người dùng lỡ bấm ra ngoài hoặc bấm `Esc` sẽ mất trắng dữ liệu vừa gõ.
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

| Bậc cửa sổ | Dải rộng (px) | Đại diện | Thanh điều hướng (`HubAdaptiveScaffold`) | Mẫu bố cục chính | Hộp thoại & Form |
|---|---|---|---|---|---|
| `compact` | `< 600` | `390x844` | Thanh đáy (`_RefinedBottomDock`) + `AppBar` như cũ | 1 cột giữ nguyên hiện tại | Sheet đáy + Form toàn màn |
| `medium` | `600 – 839` | `820x1180` | Thanh dọc gọn (`96px`, chữ rõ `13px`) + `AppBar` | 1–2 cột thoáng (`<= 760px`), chưa ép 2 khung | Hộp thoại giữa màn (`<= 560px`) |
| `expanded` | `840 – 1199` | `1180x820` | Thanh dọc mở rộng (`220px`, gom thương hiệu, bộ chọn không gian, 4 mục chính, Hộp thư kèm badge, Cài đặt) | `List-Detail` / `Supporting Pane` / Lưới 2 cột | Hộp thoại giữa (`<= 560px`), menu nổi `<= 420px` |
| `large` | `>= 1200` | `1440x900` | Thanh dọc mở rộng (`240px`, gom thương hiệu, bộ chọn không gian, 4 mục chính, Hộp thư kèm badge, Cài đặt) | `List-Detail` rộng / Lưới 2–3 cột / Khung phải `380–440px` | Hộp thoại giữa (`<= 560px`), menu nổi `<= 420px` |

---

## 2. Kiến trúc hạ tầng dùng chung & Phác thảo ASCII

### 2.1. Các thành phần hạ tầng dùng chung mới & nâng cấp

1. **`mobile/lib/core/widgets/hub_adaptive.dart` (tạo mới, export lại qua `hub_components.dart`):**
   - `enum HubWindowClass { compact, medium, expanded, large }` và hàm `hubWindowClassOf(double width)` + extension `HubWindowContext on BuildContext`:
     - `HubWindowClass get hubWindowClass`
     - `bool get isCompactWindow` (`< 600`)
     - `bool get isMediumOrWider` (`>= 600`)
     - `bool get hubUsesSplitView` (`>= 840` — dùng cho `List-Detail` và `Supporting Pane`)
     - `bool get isLargeWindow` (`>= 1200`)
   - `class HubAdaptiveScaffold extends StatelessWidget`: khung bố cục điều hướng 4 mức cửa sổ cho vỏ ứng dụng (`_FamilyHubShell` trong `mobile/lib/main.dart`), thay thế cách ghép thủ công `AppBar` + `_withSideRail` + `_RefinedBottomDock(vertical: wide)`:
     - **API chính:** nhận `currentIndex`, `onDestinationSelected`, danh sách 4 mục chính (`destinations`), thông tin thương hiệu/không gian và bộ chọn `Cá nhân / Gia đình / Dòng họ` (`activeSpace`, `spaceTitle`, `onSelectSpace`), `unreadInboxCount` + `onOpenInbox`, `onOpenSettings`, `appBar` (hiển thị ở `compact` và `medium`), `compactBottomBar` (nhận `_RefinedBottomDock` ở `compact`), `topBanners` (nhận dải nhấn mùa lễ, banner dùng thử `"Bạn đang xem thử dữ liệu mẫu"`, banner hết phiên đám mây và banner `"Đang xem như ..."`), `body`, `floatingActionButton` (tuỳ chọn) và các nút phụ (`SOS`, `Riêng tư`).
     - **4 chế độ hiển thị theo `HubWindowClass`:**
       - `compact (< 600)`: đặt thanh điều hướng đáy `_RefinedBottomDock` + `AppBar` phía trên, `topBanners` + `body` ở giữa và `floatingActionButton` giữ nguyên 100% hành vi điện thoại.
       - `medium (600–839)`: đặt thanh dọc gọn rộng `96px` bên trái có nhãn chữ rõ hơn (`13px`) + `AppBar` phía trên; vùng nội dung bên phải bọc `Expanded` chứa `topBanners` + `body` và hỗ trợ `floatingActionButton`.
       - `expanded (840–1199)` & `large (>= 1200)`: đặt thanh dọc mở rộng rộng `220–240px` (`220px` ở `expanded`, `240px` ở `large`) chứa thương hiệu Gia Ký / tên không gian, bộ chọn `Cá nhân / Gia đình / Dòng họ`, 4 mục điều hướng chính dạng hàng ngang, `Hộp thư` kèm badge chưa đọc, `Cài đặt` và nút phụ (`Riêng tư` / `SOS` nếu bật); bỏ `AppBar` trống kéo dài `1100px`, vẫn đặt `topBanners` ở đầu vùng nội dung chính và giữ nguyên `floatingActionButton`.
   - `class HubContentFrame extends StatelessWidget`: tự tính độ rộng dựa trên `LayoutBuilder` (không phụ thuộc `MediaQuery` tổng cửa sổ!), căn giữa nội dung với `maxWidth` tuỳ mục đích (`560` cho form/auth, `720` cho bài đọc dài và Senior mode, `1080–1200` cho lưới).
   - `class HubListDetail extends StatelessWidget`:
     - Khi vùng chứa `< 840px` (hoặc khi bật `forceSinglePane`): chỉ render `listPane`, thao tác mở mục con gọi callback `onOpenDetailRoute` đẩy trang hoặc mở sheet như cũ.
     - Khi vùng chứa `>= 840px`: render `Row` gồm `SizedBox(width: listWidth)` (`340px` ở `840–1199`, `380–400px` ở `>= 1200`), `VerticalDivider(width: 1)`, và `Expanded(child: detailPane ?? emptyDetail)`. Hỗ trợ nhấn `Esc` để đóng/bỏ chọn mục phụ nếu có nút đóng.
   - `Future<T?> showHubAdaptiveSheet<T>(...)`:
     - `compact (< 600)`: giữ nguyên `showModalBottomSheet` có `HubSheetHandle`.
     - `>= 600`: hiển thị `Dialog` căn giữa bo tròn `HubRadius.lgAll`, giới hạn `maxWidth` (`400–420` cho action menu, `500–560` cho detail/picker/select), bỏ `HubSheetHandle`, có nút `X` đóng ở góc phải trên + hỗ trợ phím `Esc`.
   - `class HubClickable extends StatefulWidget`: bọc `MouseRegion(cursor: SystemMouseCursors.click)` + trạng thái hover mượt (`AnimatedContainer` / lớp phủ màu nhẹ 4–6%) + `Semantics(button: true)` + `InkWell` / `Focus` hỗ trợ bàn phím. Dùng để thay thế hàng loạt `GestureDetector` tự chế.
   - `class HubEscShortcut extends StatelessWidget`: bọc `CallbackShortcuts` xử lý `LogicalKeyboardKey.escape` nhất quán cho mọi hộp thoại/panel/form.

2. **Nâng cấp `hubPagePadding`, `HubPage` và `AppTheme` (`mobile/lib/core/widgets/hub_components.dart`, `mobile/lib/core/theme/app_theme.dart`):**
   - Trong `hubPagePadding`: giữ tương thích chữ ký cũ để không vỡ bất kỳ màn nào đang gọi, đồng thời bổ sung tham số tuỳ chọn `double? availableWidth` và `double maxWidth = HubSpacing.maxContentWidth`.
   - Trong `HubPage` (`hub_components.dart:723`, widget bọc trang cuộn sẵn có): bọc `LayoutBuilder` để truyền tự động `availableWidth: constraints.maxWidth` vào `hubPagePadding` và thêm tham số tuỳ chọn `double maxWidth = HubSpacing.maxContentWidth`. Nhờ đó mọi màn nằm trong `HubAdaptiveScaffold` dùng `HubPage` hoặc truyền `availableWidth` không bao giờ bị trừ nhầm chiều rộng rail gây lệch tâm `624px`.
   - Trong `_FullScreenFormScaffold` / `openFullScreenForm` (`hub_components.dart:1046-1304`):
     - Khi `width < 600`: giữ nguyên đẩy route toàn màn hình.
     - Khi `width >= 600`: mở `showDialog` chứa khung bo tròn tối đa `560px` rộng, cao tối đa `min(height * 0.88, 760)`, góc trên có nút đóng `X` gọi `_confirmLeave()`, hỗ trợ phím `Esc` gọi `_confirmLeave()`, chân hộp thoại giữ nút `Lưu` rộng vừa theo khung `560px` chứ không dài `1408px`.
   - Trong `showHubActionSheet` (`hub_kit.dart:700`), `showHubDetailSheet` (`hub_detail_sheet.dart:22`), `showHubSheet` (`hub_kit.dart:356`), `showHubSelectSheet` (`hub_select.dart:32`): chuyển qua `showHubAdaptiveSheet` khi `>= 600px`.
   - Trong `MaterialApp` (`main.dart:860`): thiết lập `scrollBehavior: const _HubDesktopScrollBehavior()` kế thừa `MaterialScrollBehavior`, bật kéo chuột + tự động hiện `Scrollbar` thanh mảnh trên nền desktop/Web (`PointerDeviceKind.mouse`, `trackpad`), không ảnh hưởng cảm ứng điện thoại.

### 2.2. Phác thảo ASCII cho từng màn chính

#### (1) Khung điều hướng 4 mức cửa sổ (`HubAdaptiveScaffold` trong `main.dart`)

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

820x1180 (Medium 600..839): thanh dọc gọn 96px (chữ rõ 13px) + AppBar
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

1180x820 (Expanded 840..1199, rail 220px) & 1440x900 (Large >= 1200, rail 240px):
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
390x844 & 820x1180: Cây toàn màn + chạm người mở sheet đáy/dialog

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

#### (8) Form & Sheet (`openFullScreenForm`, `showHubActionSheet`, `showHubAdaptiveSheet`)

```text
[A] Form thêm / sửa (openFullScreenForm)
390x844 (Compact < 600):                >= 600 (820 / 1180 / 1440):
Đẩy toàn màn hình như cũ                Hộp thoại nổi căn giữa (maxWidth 560px)
+-----------------------+               +-----------------------------------------------+
| [X] Thêm việc mới     |               |  (Nền mờ giữ ngữ cảnh danh sách phía sau)     |
+-----------------------+               |       +-------------------------------+       |
| Tiêu đề               |               |       | Thêm việc mới             [X] | <- Esc|
| [___________________] |               |       +-------------------------------+   hỏi |
| Người phụ trách       |               |       | Tiêu đề                       |  "Bỏ  |
| [ Chọn thành viên v ] |               |       | [___________________________] | thay  |
| Hạn hoàn thành        |               |       | Người phụ trách               | đổi?" |
| [ 08/12/2026      v ] |               |       | [ Chọn thành viên         v ] |       |
|                       |               |       | Hạn hoàn thành                |       |
|                       |               |       | [ 08/12/2026              v ] |       |
+-----------------------+               |       +-------------------------------+       |
| [        Lưu        ] |               |       | [            Lưu            ] |       |
+-----------------------+               |       +-------------------------------+       |
                                        +-----------------------------------------------+

[B] Menu "⋮" & Sheet (showHubActionSheet / showHubAdaptiveSheet)
390x844 (Compact < 600):                >= 600 (820 / 1180 / 1440):
Bottom sheet dính đáy (HubSheetHandle)  Sheet nổi bo 4 góc (400-420px), bỏ HubSheetHandle
+-----------------------+               +-----------------------------------------------+
| (Màn hình mờ bên trên)|               |  (Nền mờ, bấm ngoài hoặc Esc để đóng)         |
|                       |               |           +-----------------------+           |
+-----------------------+               |           | Tuỳ chọn          [X] |           |
|        [ === ]        | <- Handle     |           +-----------------------+           |
| Tuỳ chọn              |               |           | > Xem chi tiết        | <- hover  |
|   Xem chi tiết        |               |           |   Chỉnh sửa           |  + chuột  |
|   Chỉnh sửa           |               |           |   Chia sẻ             |  bàn tay  |
|   Chia sẻ             |               |           | --------------------- |           |
|   [ Xoá mục này ]     |               |           | [    Xoá mục này    ] |           |
+-----------------------+               |           +-----------------------+           |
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

## 3. Cần người dùng quyết định (trước khi chạy Giai đoạn 2)

Có **3 điểm thiết kế giao diện** cần chủ dự án xác nhận trước khi triển khai code ở Đợt 1–5 (đều có **Phương án A khuyến nghị**):

1. **Ngưỡng kích hoạt bố cục 2 khung (`List-Detail` & `Supporting Pane`):**
   - **Phương án A (Khuyến nghị):** Bật 2 khung từ **`>= 840px`** (chuẩn `Expanded` của Material 3: áp dụng cho cả máy tính bảng ngang `1180x820` và máy tính `1440x900`), còn máy tính bảng dọc `820x1180` giữ 1 cột rộng rãi + hộp thoại nổi. Không làm ảnh hưởng bài test mặc định `800x600`.
   - **Phương án B:** Chỉ bật 2 khung từ **`>= 1024px`** (chỉ máy tính bảng ngang lớn & desktop), màn `840–1023px` vẫn 1 cột.
2. **Cách hiển thị Form thêm/sửa (`openFullScreenForm` / `_FullScreenFormScaffold`) trên màn rộng (`>= 600px`):**
   - **Phương án A (Khuyến nghị):** Mở thành **hộp thoại nổi giữa màn hình** (`Dialog` bo góc `24px`, chiều rộng tối đa `560px`, chiều cao tối đa `88%`), vẫn giữ nút `Lưu` cố định ở chân hộp thoại, nút `X` góc trên và `Esc` hỏi `"Bỏ thay đổi?"`. Người dùng vẫn nhìn thấy ngữ cảnh danh sách phía sau qua lớp mờ.
   - **Phương án B:** Mở thành **khung trượt từ cạnh phải (`Side Sheet` rộng `480–520px`, cao hết màn hình)** để thao tác dọc giống thanh bên của các ứng dụng văn phòng.
3. **Cách mở Cài đặt (`SettingsScreen`) trên màn rộng (`>= 840px`):**
   - **Phương án A (Khuyến nghị):** Vẫn mở từ nút bánh răng / Cài đặt dưới dạng màn trang có **AppBar gọn + 2 cột bên trong** (cột trái `240px` chọn `Ứng dụng / Cá nhân / Không gian`, cột phải `<= 720px` hiển thị nội dung cài đặt), bấm Back hoặc `Esc` quay lại màn chính.
   - **Phương án B:** Mở Cài đặt như một **hộp thoại lớn căn giữa (`960 x 680px`)** phủ lên màn hình đang xem thay vì đẩy route.

---

## 4. Kế hoạch triển khai Giai đoạn 2 (6 đợt tuần tự)

### Đợt 1: Hạ tầng thích ứng Material 3 & Khung điều hướng (`main.dart`)

#### Task 1.1: Tạo hạ tầng `hub_adaptive.dart` (`HubWindowClass`, `HubAdaptiveScaffold`, `HubListDetail`) và vá lỗi `hubPagePadding` / `HubPage`
- **Files:**
  - Create: `mobile/lib/core/widgets/hub_adaptive.dart` (`HubWindowClass`, `HubWindowContext`, `HubAdaptiveScaffold`, `HubContentFrame`, `HubListDetail`, `showHubAdaptiveSheet`, `HubClickable`, `HubEscShortcut`)
  - Modify: `mobile/lib/core/theme/app_theme.dart` (thêm các hằng số `HubBreakpoints`: `medium = 600`, `expanded = 840`, `large = 1200`; `maxFormWidth = 560`, `maxWideContentWidth = 1160`)
  - Modify: `mobile/lib/core/widgets/hub_components.dart` (export `hub_adaptive.dart`, sửa `hubPagePadding` hỗ trợ `availableWidth` thực tế và nâng cấp `HubPage` bọc `LayoutBuilder` truyền `availableWidth` vào `hubPagePadding`)
- **Test:**
  - Create: `mobile/test/ui_audit/hub_adaptive_test.dart`
- **Chi tiết TDD:**
  - [ ] **Step 1:** Viết test hỏng kiểm tra `hubWindowClassOf` tại `390` (`compact`), `600`/`820` (`medium`), `840`/`1180` (`expanded`), `1200`/`1440` (`large`); kiểm tra `HubAdaptiveScaffold` ở `390x844` dùng thanh đáy + `AppBar`, ở `820x1180` dùng thanh dọc gọn `96px` chữ `13px`, ở `1180x820` và `1440x900` dùng thanh dọc mở rộng `220–240px` chứa thương hiệu/không gian, bộ chọn `Cá nhân / Gia đình / Dòng họ`, 4 mục chính, Hộp thư kèm badge, Cài đặt cùng `topBanners` và `floatingActionButton`; kiểm tra `HubListDetail` ở `390x844` và `800x600` chỉ hiện 1 cột còn `840x820`, `1180x820`, `1440x900` hiện 2 khung trái/phải; kiểm tra `HubContentFrame` và `HubPage` nằm bên trong `Row` có rail `96px` vẫn đạt đúng `720px` cân giữa chứ không bị co thành `624px`.
  - [ ] **Step 2:** Chạy `cd mobile && /opt/flutter/bin/flutter test test/ui_audit/hub_adaptive_test.dart` -> mong đợi FAIL.
  - [ ] **Step 3:** Cài đặt `hub_adaptive.dart` (`HubWindowClass`, `HubWindowContext`, `HubAdaptiveScaffold`, `HubContentFrame`, `HubListDetail`, `showHubAdaptiveSheet`, `HubClickable`, `HubEscShortcut`), cập nhật `app_theme.dart` và `hub_components.dart` (`hubPagePadding`, `HubPage`).
  - [ ] **Step 4:** Chạy lại test mới và toàn bộ `flutter test && flutter analyze lib` -> mong đợi PASS hết.
  - [ ] **Step 5:** Commit `Bố cục màn rộng: thêm hạ tầng HubAdaptiveScaffold, HubListDetail và sửa hubPagePadding`.

#### Task 1.2: Tích hợp `HubAdaptiveScaffold` cho vỏ điều hướng 4 mức trong `main.dart` (`_FamilyHubShell`)
- **Files:**
  - Modify: `mobile/lib/main.dart` (thay thế `wide = width >= 768` dòng 1311 và `constraints.maxWidth < 480` dòng 1850; gọi thẳng `HubAdaptiveScaffold` trong `_FamilyHubShell` thay cho `Scaffold` + `_withSideRail`: `compact < 600` giữ nguyên `_RefinedBottomDock` ở đáy + `AppBar`, `medium 600–839` dùng thanh dọc gọn `96px` có chữ rõ `13px`, `expanded 840–1199` & `large >= 1200` dùng thanh dọc mở rộng `220–240px` chứa thương hiệu/không gian, bộ chọn `Cá nhân / Gia đình / Dòng họ`, 4 tab chính, Hộp thư có badge chưa đọc, Cài đặt và nút Riêng tư/SOS; truyền đầy đủ banner dùng thử/hết phiên/xem như vào `topBanners` và chuyển space pill sang `HubClickable`)
- **Test:**
  - Modify: `mobile/test/ui_audit/hub_adaptive_test.dart` (bổ sung test `_FamilyHubShell` ở `390`, `820`, `1180`, `1440`)
- **Chi tiết TDD:**
  - [ ] **Step 1:** Viết test kiểm tra `_FamilyHubShell` gọi `HubAdaptiveScaffold`: ở `390x844` dùng thanh đáy `_RefinedBottomDock` không có rail; ở `820x1180` dùng thanh dọc gọn `96px` chữ `13px`; ở `1180x820` và `1440x900` dùng thanh dọc mở rộng `220–240px` chứa bộ chọn `Cá nhân / Gia đình / Dòng họ`, 4 mục chính, nút Hộp thư kèm badge và nút Cài đặt mà không đẩy các nút ra cách nhau 1100px trên AppBar, đồng thời vẫn hiển thị đầy đủ các banner dùng thử/hết phiên/xem như.
  - [ ] **Step 2:** Chạy test mới -> mong đợi FAIL.
  - [ ] **Step 3:** Cập nhật `mobile/lib/main.dart`.
  - [ ] **Step 4:** Chạy toàn bộ `flutter test && flutter analyze lib` -> PASS.
  - [ ] **Step 5:** Commit `Bố cục màn rộng: tích hợp HubAdaptiveScaffold 4 mức trong main.dart`.

---

### Đợt 2: Màn chào & Hôm nay

#### Task 2.1: Thu gọn khung Màn chào, Đăng nhập & Nhập mã mời (`<= 560px`)
- **Files:**
  - Modify: `mobile/lib/features/onboarding/presentation/onboarding_screen.dart` (`OnboardingScreen` bước 0, 1, 2, 3 bọc `HubContentFrame(maxWidth: 560)`)
  - Modify: `mobile/lib/features/onboarding/presentation/sign_in_screen.dart` (`SignInScreen`, `openJoinWithCode`)
  - Modify: `mobile/lib/features/onboarding/presentation/account_identity_sheets.dart`
- **Test:**
  - Create: `mobile/test/ui_audit/onboarding_wide_test.dart`
- **Chi tiết TDD:**
  - [ ] **Step 1:** Viết test kiểm tra tại `1440x900` thẻ hero và 4 thẻ chọn của `OnboardingScreen` có chiều rộng `<= 560px` và căn giữa màn hình; tại `390x844` giữ nguyên không tràn.
  - [ ] **Step 2:** Chạy test mới -> FAIL.
  - [ ] **Step 3:** Bọc `HubContentFrame(maxWidth: HubBreakpoints.maxFormWidth)` cho cả 4 bước của `OnboardingScreen` và `SignInScreen`, thay `showModalBottomSheet` trong `account_identity_sheets.dart` sang `showHubAdaptiveSheet`.
  - [ ] **Step 4:** Chạy toàn bộ `flutter test && flutter analyze lib` -> PASS.
  - [ ] **Step 5:** Commit `Bố cục màn rộng: căn giữa Màn chào và Đăng nhập tối đa 560px`.

#### Task 2.2: Chuyển màn Hôm nay (`TodayScreen`) sang lưới 2–3 cột ưu tiên
- **Files:**
  - Modify: `mobile/lib/features/today/presentation/today_screen.dart` (`TodayScreen`, `_MedicineRow`, thay 3 `GestureDetector` ở dòng `998, 1041, 2225` bằng `HubClickable`, chuyển sheet thuốc/chăm sóc sang `showHubAdaptiveSheet`)
- **Test:**
  - Create: `mobile/test/ui_audit/today_wide_test.dart`
- **Chi tiết TDD:**
  - [ ] **Step 1:** Viết test kiểm tra tại `1180x820` và `1440x900`, `TodayScreen` đặt khối Hero + Cần làm ngay + Việc hôm nay ở cột trái song song với thẻ Uống thuốc / Giỗ / Thuốc / Lịch / Bếp ở cột phải (`dx` cột phải lớn hơn `dx` cột trái), còn tại `390x844` và `820x1180` giữ 1 cột dọc cân đối không bị lệch `624px`.
  - [ ] **Step 2:** Chạy test mới -> FAIL.
  - [ ] **Step 3:** Cài đặt bố cục lưới thích ứng trong `today_screen.dart`: dùng `HubContentFrame(maxWidth: 1160)` bên trong vùng sau rail; khi `availableWidth >= 760` (`expanded` và `large` sau khi trừ rail) chia 2 cột `Row` với tỷ lệ `13:10`, trong phần `Nhịp cầu yêu thương` trên màn rộng hiển thị dạng lưới 2 thẻ ngang thay vì `OverflowBox` 1 thẻ; ở `compact` và `medium` giữ thứ tự 1 cột chuẩn.
  - [ ] **Step 4:** Chạy toàn bộ `flutter test && flutter analyze lib` -> PASS.
  - [ ] **Step 5:** Commit `Bố cục màn rộng: nâng cấp màn Hôm nay dạng lưới 2 cột và bỏ lệch 624px`.

---

### Đợt 3: Toàn bộ nhóm màn Danh sách - Chi tiết (`List-Detail`)

#### Task 3.1: Sổ tay (`NotebookHubScreen`) và 7 màn con dùng `HubListDetail`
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
  - [ ] **Step 1:** Viết test hỏng cho `NotebookHubScreen`, `TasksModuleView`, `PlansModuleView`, `VehiclesView` và `HeritageModuleView` tại `1440x900`: chọn nhóm hoặc bài viết/kế hoạch/xe cập nhật khung chi tiết bên phải ngay trên cùng màn hình (không mất danh sách bên trái), đồng thời ở `390x844` vẫn đẩy trang như cũ.
  - [ ] **Step 2:** Chạy test mới -> FAIL.
  - [ ] **Step 3:** Áp dụng `HubListDetail` và tách thân chi tiết (`DetailBody`) cho toàn bộ nhóm Sổ tay; đặt nút thêm việc/kế hoạch/xe/bài mới gọn ở đầu cột trái khi chạy trong chế độ nhúng 2 khung để không bị trôi FAB góc màn hình.
  - [ ] **Step 4:** Chạy toàn bộ `flutter test && flutter analyze lib` -> PASS.
  - [ ] **Step 5:** Commit `Bố cục màn rộng: chuyển Sổ tay và các mục con sang Danh sách - Chi tiết`.

#### Task 3.2: Thu chi (`FinancesScreen`) và Két giấy tờ (`VaultScreen`)
- **Files:**
  - Modify: `mobile/lib/features/finances/presentation/finances_screen.dart` (`FinancesScreen`: giới hạn và đưa thanh `Ghi nhanh khoản chi` vào trong cột trái thay vì `bottomNavigationBar` giãn 1408px; chia cột trái tóm tắt tháng + danh mục/hoá đơn và cột phải danh sách giao dịch + khung xem chi tiết giao dịch đang chọn; chuyển `GestureDetector` dòng 1537 sang `HubClickable`)
  - Modify: `mobile/lib/features/vault/presentation/vault_screen.dart` (`VaultScreen`: giữ nguyên thẻ chặn Web theo Lựa chọn A; trên bản native khi `hubUsesSplitView`, dùng `HubListDetail` đặt danh sách giấy tờ trái + khung xem thông tin và ảnh đã giải mã bên phải với khung ảnh rộng thay cho bottom sheet 220px)
- **Test:**
  - Create: `mobile/test/ui_audit/finances_vault_wide_test.dart`
- **Chi tiết TDD:**
  - [ ] **Step 1:** Viết test kiểm tra tại `1440x900` thanh `Ghi nhanh khoản chi` của `FinancesScreen` có chiều rộng `<= 520px` (không kéo 1408px), chọn 1 giao dịch hiện chi tiết ngay ở khung phải; kiểm tra `VaultScreen` ở `1440x900` (native) hiện đồng thời danh sách giấy tờ và khung chi tiết giấy tờ đang chọn.
  - [ ] **Step 2:** Chạy test mới -> FAIL.
  - [ ] **Step 3:** Cài đặt nâng cấp cho `finances_screen.dart` và `vault_screen.dart`.
  - [ ] **Step 4:** Chạy toàn bộ `flutter test && flutter analyze lib` -> PASS.
  - [ ] **Step 5:** Commit `Bố cục màn rộng: sửa thanh ghi nhanh Thu chi và 2 khung Két giấy tờ`.

#### Task 3.3: Hộp thư & Tin nhắn (`InboxHubScreen`, `ConversationListView`, `ConversationScreen`, `ThreadScreen`)
- **Files:**
  - Modify: `mobile/lib/features/inbox/presentation/inbox_hub_screen.dart` (`InboxHubScreen`: đặt `HubSegmentedBar` 3 tab trong `HubContentFrame` đồng bộ chiều ngang với nội dung, tránh giãn `1408px`; tách chế độ 2 khung cho tab Thông báo & Cần duyệt)
  - Modify: `mobile/lib/features/inbox/presentation/conversation_screens.dart` (`ConversationListView`, `ConversationScreen`, `ThreadScreen`: trên `>= 840px`, cột trái là danh sách kênh + nhắn riêng rộng `320–360px`, cột phải nhúng trực tiếp `ConversationBody` của kênh đang chọn với chiều rộng thẻ tin + `MessageComposer` giới hạn `<= 820px` căn giữa; chuỗi trả lời `ThreadScreen` mở thành ngăn phụ bên phải hoặc hộp thoại rộng)
- **Test:**
  - Create: `mobile/test/ui_audit/inbox_messages_wide_test.dart`
- **Chi tiết TDD:**
  - [ ] **Step 1:** Viết test hỏng kiểm tra ở `1440x900`: thanh `Thông báo | Tin nhắn | Cần duyệt` không vượt quá bề rộng vùng nội dung chuẩn; ở tab Tin nhắn, danh sách kênh (`Cả nhà`, `Thư ông bà`, ...) và nội dung cuộc trò chuyện `Cả nhà` + `MessageComposer` hiển thị cạnh nhau đồng thời, mỗi `MessageCard` và thanh composer rộng `<= 820px`.
  - [ ] **Step 2:** Chạy test mới -> FAIL.
  - [ ] **Step 3:** Cập nhật `inbox_hub_screen.dart` và `conversation_screens.dart`.
  - [ ] **Step 4:** Chạy toàn bộ `flutter test && flutter analyze lib` -> PASS.
  - [ ] **Step 5:** Commit `Bố cục màn rộng: Hộp thư và Tin nhắn 2 khung song song, giới hạn chiều ngang chat`.

#### Task 3.4: Không gian & Hồ sơ thành viên, Quỹ họ, Khuyến học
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
  - [ ] **Step 4:** Chạy toàn bộ `flutter test && flutter analyze lib` -> PASS.
  - [ ] **Step 5:** Commit `Bố cục màn rộng: Gia đình - Hồ sơ, Quỹ họ và Khuyến học dạng 2 khung`.

---

### Đợt 4: Lịch và Gia phả (`Supporting Pane`)

#### Task 4.1: Lịch (`CalendarScreen` + `calendar_item_detail_sheet.dart`) 2 cột kèm khung phụ
- **Files:**
  - Modify: `mobile/lib/features/calendar/presentation/calendar_screen.dart` (`CalendarScreen`: trên `>= 840px`, cột trái giữ lọc không gian + bảng Tuần/Tháng cân đối + lọc loại lịch + nút `+ Thêm sự kiện` nằm gọn dưới/trên bảng; cột phải cuộn độc lập hiển thị Quá hạn + Lịch ngày đang chọn + thẻ chi tiết mục đang chọn hoặc mở `showHubAdaptiveSheet`)
  - Modify: `mobile/lib/features/calendar/presentation/calendar_item_detail_sheet.dart` (tách `UnifiedCalendarItemDetailBody` nhúng được vào khung phụ phải hoặc hộp thoại gọn `showHubAdaptiveSheet`)
- **Test:**
  - Create: `mobile/test/ui_audit/calendar_wide_test.dart`
- **Chi tiết TDD:**
  - [ ] **Step 1:** Viết test hỏng tại `1180x820` và `1440x900`: khi chọn chế độ `Tháng`, tiêu đề `Tháng ...` vẫn hiển thị nguyên vẹn không bị cuộn mất đầu; bảng tháng ở bên trái và danh sách "Quá hạn" / "Ngày ..." hiển thị song song bên phải.
  - [ ] **Step 2:** Chạy test mới -> FAIL.
  - [ ] **Step 3:** Cài đặt bố cục 2 cột trong `calendar_screen.dart` và `calendar_item_detail_sheet.dart`, thay các `GestureDetector` ô ngày sang `HubClickable`.
  - [ ] **Step 4:** Chạy toàn bộ `flutter test && flutter analyze lib` -> PASS.
  - [ ] **Step 5:** Commit `Bố cục màn rộng: Lịch tuần tháng song song với danh sách ngày bên phải`.

#### Task 4.2: Gia phả (`GenealogyDualView`, `PatrilinealTreeWidget`, `EgoNetworkGraphWidget`) cây + bảng phải
- **Files:**
  - Modify: `mobile/lib/features/genealogy/presentation/genealogy_dual_view.dart` (`GenealogyDualView`: giới hạn chiều rộng thanh `Cây phụ hệ | Mạng lưới 360°` tối đa `420px` và thanh `Tìm tên` tối đa `360px` trên màn rộng; thêm thanh công cụ thu phóng `Thu nhỏ / Đặt giữa / Phóng to` cho chuột; khi `>= 840px` chọn một người sẽ mở khung chi tiết `360–400px` trượt/gắn bên phải cây thay vì sheet che cây, nhấn `Esc` hoặc nút `X` để đóng)
  - Modify: `mobile/lib/features/genealogy/widgets/patrilineal_tree_widget.dart` (thay `GestureDetector` dòng `264, 388` bằng `HubClickable` có hover + `SystemMouseCursors.click`, làm nổi bật người đang chọn ở khung phải)
  - Modify: `mobile/lib/features/genealogy/widgets/ego_network_graph_widget.dart` (thay `GestureDetector` dòng `139, 226` bằng `HubClickable`)
- **Test:**
  - Create: `mobile/test/ui_audit/genealogy_wide_test.dart`
- **Chi tiết TDD:**
  - [ ] **Step 1:** Viết test hỏng tại `1440x900`: thanh công cụ tìm kiếm không giãn quá `420px`, bấm vào thành viên trên cây mở khung chi tiết bên phải ngay cạnh cây mà không mở modal bottom sheet che đáy; có nút đặt giữa/thu phóng; rê chuột có con trỏ click.
  - [ ] **Step 2:** Chạy test mới -> FAIL.
  - [ ] **Step 3:** Cài đặt khung chi tiết phải + thu gọn toolbar + nút zoom + `HubClickable` cho `genealogy_dual_view.dart`, `patrilineal_tree_widget.dart`, `ego_network_graph_widget.dart`.
  - [ ] **Step 4:** Chạy toàn bộ `flutter test && flutter analyze lib` -> PASS.
  - [ ] **Step 5:** Commit `Bố cục màn rộng: Gia phả kèm bảng chi tiết bên phải và hỗ trợ chuột`.

---

### Đợt 5: Cài đặt, Form & Sheet, Chế độ Người cao tuổi và Chuột/Bàn phím toàn app

#### Task 5.1: Cài đặt (`SettingsScreen`) 2 cột danh mục trái + nội dung phải
- **Files:**
  - Modify: `mobile/lib/features/settings/presentation/settings_screen.dart` (`SettingsScreen`: ở `medium 600–839` căn giữa thanh tab khớp `maxWidth: 720`; ở `>= 840` bỏ `AppBar.bottom` kéo giãn `1408px`, chuyển thành cột danh mục trái `240px` liệt kê `Ứng dụng`, `Cá nhân`, `Không gian (Cá nhân / Gia đình / Dòng họ)` + khung nội dung phải `HubContentFrame(maxWidth: 720)`; thay `GestureDetector` `_tierTab` và dòng 1409, 1850 bằng `HubClickable`)
  - Modify: `mobile/lib/features/settings/presentation/account_sync_section.dart`, `mobile/lib/features/settings/presentation/clan_cloud_section.dart`
- **Test:**
  - Create: `mobile/test/ui_audit/settings_wide_test.dart`
- **Chi tiết TDD:**
  - [ ] **Step 1:** Viết test kiểm tra tại `1440x900` không có thanh tab rộng `> 720px`, danh mục trái và nội dung phải nằm song song; nhấn chọn `Không gian` cập nhật khung phải; tại `390x844` giữ nguyên 3 tab ở `AppBar.bottom`.
  - [ ] **Step 2:** Chạy test mới -> FAIL.
  - [ ] **Step 3:** Cài đặt `SettingsScreen` thích ứng và các `HubClickable`.
  - [ ] **Step 4:** Chạy toàn bộ `flutter test && flutter analyze lib` -> PASS.
  - [ ] **Step 5:** Commit `Bố cục màn rộng: Cài đặt 2 cột danh mục trái và bỏ thanh tab kéo giãn`.

#### Task 5.2: Chuẩn hoá toàn bộ Form, Detail Sheet, Action Sheet và Bộ chọn trên màn rộng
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
  - [ ] **Step 1:** Viết test kiểm tra tại `1440x900`: `openFullScreenForm` mở hộp thoại rộng `<= 560px` không phủ hết 1440px, phím `Esc` khi chưa sửa đóng ngay và khi đã gõ chữ bật cảnh báo `"Bỏ thay đổi?"`; `showHubActionSheet` mở hộp thoại nổi gọn `<= 420px` không dính sát đáy và không có `HubSheetHandle`; `showHubDetailSheet` và `showHubSelectSheet` mở hộp thoại gọn `<= 520px`.
  - [ ] **Step 2:** Chạy test mới -> FAIL.
  - [ ] **Step 3:** Cập nhật các hàm mở form/sheet/picker sang `Dialog` thích ứng khi `>= 600px`.
  - [ ] **Step 4:** Chạy toàn bộ `flutter test && flutter analyze lib` -> PASS.
  - [ ] **Step 5:** Commit `Bố cục màn rộng: thu gọn Form, ActionSheet và bộ chọn thành hộp thoại nổi`.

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
  - [ ] **Step 4:** Chạy toàn bộ `flutter test && flutter analyze lib` -> PASS.
  - [ ] **Step 5:** Commit `Tương tác máy tính: thanh cuộn, hover/con trỏ, phím Esc/Enter và giữ Senior 1 cột`.

---

### Đợt 6: Chụp ảnh đối chứng 4 cỡ, Test hồi quy `390px`, Tài liệu & Bản phát hành

#### Task 6.1: Mở rộng test chụp 100 ảnh sau nâng cấp & test hồi quy giữ nguyên điện thoại `390px`
- **Files:**
  - Modify: `mobile/test/ui_audit/wide_layout_screenshots_test.dart` (cập nhật tên/kiểm tra điều kiện sau nâng cấp cho các màn đã đổi sang 2 khung tại `1180`/`1440` nếu cần, giữ chụp đủ 25 màn x 4 cỡ)
  - Create: `mobile/test/ui_audit/phone_regression_390_test.dart` (xác minh ở `390x844`: điều hướng đáy 4 tab, mở nhóm Sổ tay đẩy trang mới, mở form toàn màn, mở bottom sheet có tay nắm kéo, Senior mode `textScale: 1.6` không overflow)
- **Chi tiết:**
  - [ ] **Step 1:** Viết `phone_regression_390_test.dart` kiểm tra toàn bộ hành vi điện thoại `390x844` và Senior mode `textScale: 1.6` tại cả `390x844` và `1440x900`.
  - [ ] **Step 2:** Chạy lại bộ chụp ảnh đối chứng:
    `cd mobile && /opt/flutter/bin/flutter test --dart-define=CAPTURE_SCREENSHOTS=true test/ui_audit/wide_layout_screenshots_test.dart`
    (có thể lưu bộ ảnh sau tại `docs/ui-audit/2026-12-06-man-rong/sau-nang-cap/` hoặc cập nhật kèm ảnh đối chứng tuỳ quy ước repo).
  - [ ] **Step 3:** Xem trực tiếp bằng mắt các ảnh sau nâng cấp tại `820x1180`, `1180x820`, `1440x900` và `390x844` để chắc chắn không còn lỗi kéo giãn hay cắt chữ.
  - [ ] **Step 4:** Commit `Kiểm thử: thêm test hồi quy điện thoại 390px và ảnh đối chứng 4 cỡ`.

#### Task 6.2: Cập nhật tài liệu dự án, kiểm tra toàn phần, gộp `main` và build APK v8 + Web
- **Files:**
  - Modify: `docs/superpowers/BAN-GIAO-dong-bo.md` (hoặc bổ sung mục hoàn tất bố cục màn rộng)
  - Modify: `docs/PROGRESS.md`
  - Modify: `README.md`
  - Modify: `docs/design-system.md` (cập nhật 4 mức `HubWindowClass` và bảng mẫu bố cục thích ứng)
- **Chi tiết:**
  - [ ] **Step 1:** Cập nhật đầy đủ 4 tài liệu trên bằng tiếng Việt đơn giản, không emoji.
  - [ ] **Step 2:** Chạy tuần tự toàn bộ lệnh xác minh (không chạy song song):
    1. `cd /home/antigravity/chuotbeo8x/family-hub/mobile && /opt/flutter/bin/flutter analyze lib`
    2. `cd /home/antigravity/chuotbeo8x/family-hub/mobile && /opt/flutter/bin/flutter test`
    3. `cd /home/antigravity/chuotbeo8x/family-hub/mobile && /opt/flutter/bin/flutter build web --release`
    4. `cd /home/antigravity/chuotbeo8x/family-hub/mobile && /opt/flutter/bin/flutter build apk --release` (hoặc cấu hình tăng build number v8 theo quy trình phát hành repo)
  - [ ] **Step 3:** Commit tài liệu hoàn tất Giai đoạn 2 và gộp về nhánh `main`.
