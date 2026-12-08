# Đánh giá hiện trạng bố cục màn rộng (25 màn hình x 4 cỡ cửa sổ)

**Ngày khảo sát:** 2026-12-06
**Nhánh mã nguồn:** `claude/bo-cuc-man-rong` (tại commit `c8e4d37`)
**Phạm vi tài liệu:** Kết quả khảo sát thực tế (Giai đoạn 1) từ bộ 100 ảnh chụp chuẩn hoá tại `docs/ui-audit/2026-12-06-man-rong/` và đọc trực tiếp mã nguồn trong `mobile/lib/`. Chưa chỉnh sửa giao diện ở bước này.

---

## 1. Tổng quan & bối cảnh đo đạc

### 1.1. Mục đích và bộ dữ liệu đo
Để chuẩn bị nâng cấp Gia Ký (Family Hub) chạy tốt trên máy tính bảng và màn hình máy tính (Web/Desktop) mà vẫn giữ nguyên sự gọn gàng trên điện thoại, bộ kiểm thử `mobile/test/ui_audit/wide_layout_screenshots_test.dart` đã chụp cùng lúc **25 màn hình đại diện** tại **4 cỡ cửa sổ**:

| Cỡ cửa sổ | Vai trò thiết bị | Tỷ lệ khung | Tỷ lệ với chuẩn Material 3 |
|---|---|---|---|
| `390x844` | Điện thoại cầm tay dọc | Dọc | **Gọn** (`< 600`) |
| `820x1180` | Máy tính bảng dọc | Dọc | **Vừa** (`600 – 839`) |
| `1180x820` | Máy tính bảng ngang / laptop nhỏ | Ngang | **Rộng** (`840 – 1199`) |
| `1440x900` | Màn hình máy tính để bàn / Web | Ngang | **Lớn** (`>= 1200`) |

### 1.2. Đối chiếu chuẩn Material 3 với mã nguồn hiện tại
Chuẩn bố cục thích ứng của Material 3 chia cửa sổ thành 4 bậc:
- **Gọn (`compact`, `< 600px`)**: thanh điều hướng đáy, 1 cột, sheet từ cạnh dưới.
- **Vừa (`medium`, `600 – 839px`)**: chuyển sang thanh điều hướng dọc bên trái, nới độ rộng nội dung hoặc 2 cột gọn.
- **Rộng (`expanded`, `840 – 1199px`)**: thanh dọc gọn, dùng bố cục 2 khung (Danh sách - Chi tiết hoặc Nội dung - Khung phụ) và lưới 2 cột.
- **Lớn (`large`, `>= 1200px`)**: thanh dọc mở rộng có nhãn ngang và điều khiển không gian, lưới 2–3 cột, khung chi tiết bên phải rộng rãi, modal thu gọn thành hộp thoại hoặc khung bên.

Trong khi đó, mã nguồn hiện tại trong `mobile/lib/` mới chỉ xử lý rất sơ sài:
1. Chỉ có **một ngưỡng cứng duy nhất `>= 768`** tại `mobile/lib/main.dart:1311` (`final wide = MediaQuery.sizeOf(context).width >= 768;`) để lật thanh đáy thành thanh dọc `_RefinedBottomDock(vertical: true)`. Không có sự khác biệt nào giữa `820`, `1180` và `1440`.
2. Có thêm 1 ngưỡng phụ `< 480` tại `mobile/lib/main.dart:1850` trong `SessionExpiredBanner` (chỉ để xếp dọc nút khi chữ phóng to).
3. Mức giới hạn chiều ngang duy nhất là `HubSpacing.maxContentWidth = 720` (`mobile/lib/core/theme/app_theme.dart:51`), áp dụng qua hàm `hubPagePadding` (`mobile/lib/core/widgets/hub_components.dart:703-720`).

### 1.3. Ba mẫu bố cục đích theo Material 3
Mỗi màn hình trong ứng dụng sẽ được ánh xạ vào 1 trong 3 mẫu đích của Material 3:
1. **Danh sách và chi tiết (`List-Detail`)**: danh sách mục nằm bên trái (~340–400px), nội dung chi tiết nằm bên phải (`Expanded`), loại bỏ thao tác đẩy màn hoặc sheet đáy che kín danh sách (Sổ tay, Thu chi, Két trên thiết bị di động/tablet, Hộp thư & Tin nhắn, Thành viên & Hồ sơ, Quỹ họ, Khuyến học, Cài đặt).
2. **Nội dung kèm khung phụ (`Supporting Pane`)**: nội dung chính bên trái/giữa và khung thông tin bổ trợ/chi tiết bên phải ~360–420px (Lịch tuần/tháng kèm danh sách ngày; Cây gia phả toàn khung kèm hồ sơ người đang chọn ở khung phải).
3. **Bảng tin dạng lưới (`Feed / Grid`)**: sắp xếp các thẻ thành lưới 2–3 cột theo mức độ ưu tiên thay vì xếp dọc thành một dải hẹp (Hôm nay, tổng quan Không gian Cá nhân / Gia đình / Dòng họ).

Riêng **Màn chào / Đăng nhập** dùng mẫu khung tập trung căn giữa (`<= 560px`), và **Chế độ Người cao tuổi** chủ ý giữ **1 cột duy nhất** để ông bà dễ đọc, không bị rối mắt vì nhiều khung.

---

## 2. Các điểm nghẽn chung toàn ứng dụng

Trước khi đi vào từng màn, ảnh chụp và mã nguồn cho thấy **6 điểm nghẽn hệ thống** lặp lại trên hàng loạt màn hình:

1. **Thanh điều hướng bên trái `_RefinedBottomDock` cứng 96px và tách rời AppBar (`mobile/lib/main.dart:1322-1808`)**:
   - `_RefinedBottomDock` (`main.dart:1745-1770`) cố định `width: 96`, xếp 4 nút dọc (icon `24px` + chữ `12px`), để trống khoảng `550px` phía dưới trên màn `1440x900`.
   - Bộ chọn không gian (`Tổ Ấm Nhỏ (Hùng & Mai)`), nút Riêng tư, nút Hộp thư (badge `26`) và nút Cài đặt vẫn nằm trên `AppBar` kéo dài hết `1440px`, khiến góc trái và góc phải cách nhau tới ~1100px.
   - Không có chế độ thanh dọc mở rộng cho cửa sổ `>= 1200px` để gom bộ chọn không gian, Hộp thư và Cài đặt vào một cột điều hướng thống nhất.

2. **Lỗi kép của `hubPagePadding` và cột hẹp 720px (`mobile/lib/core/widgets/hub_components.dart:703-720`)**:
   - `hubPagePadding` tính lề trái phải dựa trên `MediaQuery.sizeOf(context).width` (chiều rộng cả cửa sổ) thay vì chiều rộng thực tế vùng thân sau khi đã trừ thanh dọc `96px`.
   - Hậu quả ở 4 tab chính (`Hôm nay`, `Lịch`, `Sổ tay`, `Gia đình`): tại `1440x900`, `side = (1440 - 720) / 2 = 360px`, nhưng bên trái đã mất `96px` cho rail, nên vùng nội dung bị ép xuống chỉ còn **`624px`** (hẹp hơn cả mức thiết kế 720px) và bị **lệch tâm sang phải** (`456px` khoảng trống trái vs `360px` khoảng trống phải). Tương tự ở `820x1180`, nội dung cũng bị bóp còn `624px`.
   - Tại các màn đẩy (`Việc nhà`, `Kế hoạch`, `Sức khoẻ`, `Bếp`, `Xe cộ`, `Học tập`, `Nếp nhà`, `Thu chi`, `Két`, `Quỹ họ`, `Khuyến học`), cột nội dung rộng `720px` nằm giữa màn hình `1440px`, bỏ phí đúng **50% chiều ngang** (`360px` mỗi bên), còn nút nổi `FloatingActionButton.extended` nằm trơ trọi ở góc dưới phải cách cột nội dung tới `360px`.

3. **Các màn và thanh điều khiển không dùng `hubPagePadding` bị kéo giãn hết `1440px`**:
   - Hàng loạt màn không bọc giới hạn bề rộng nên bung hết `1408px` (hoặc `1312px` khi có rail): `OnboardingScreen` (`onboarding_screen.dart:448`), `ConversationListView` (`conversation_screens.dart:98`), `ConversationScreen` (`conversation_screens.dart:337`), `MemberProfileScreen` (`member_profile_screen.dart:205`), thanh `HubSegmentedBar` ở đầu `InboxHubScreen` (`inbox_hub_screen.dart:81-111`), thanh `_tierTab` trong `AppBar.bottom` của `SettingsScreen` (`settings_screen.dart:132-151`), thanh `Ghi nhanh khoản chi` ở `bottomNavigationBar` của `FinancesScreen` (`finances_screen.dart:763`), và thanh chuyển chế độ / tìm kiếm của `GenealogyDualView` (`genealogy_dual_view.dart:1941-2108`).
   - Kết quả quan sát rõ trên ảnh `1440x900`: 3 nút `Gọi | Nhắn | Sửa` ở Hồ sơ thành viên rộng tới ~450px/nút; thẻ tin nhắn và thanh nhập tin nhắn kéo dài hơn 1300px; nút gửi hoặc số tin chưa đọc văng tuốt sang mép phải cách tiêu đề hơn 1000px.

4. **Điều hướng đẩy trang che kín ngữ cảnh danh sách (`Navigator.push`)**:
   - Mọi thao tác mở nhóm từ `NotebookHubScreen._openGroupPage` (`notebook_hub_screen.dart:104`), mở đợt quỹ `openFundCampaign` (`clan_fund_screen.dart:26`), mở cuộc trò chuyện `openConversation` (`conversation_screens.dart:30`), mở chuỗi trả lời `openThread` (`conversation_screens.dart:42`), mở hồ sơ `openMemberProfile` (`member_profile_screen.dart:17`), mở chi tiết việc/kế hoạch/xe/thiết bị đều đẩy màn mới che toàn bộ danh sách gốc.

5. **Form và Sheet vẫn chạy theo thói quen điện thoại**:
   - `openFullScreenForm` / `_FullScreenFormScaffold` (`hub_components.dart:1046-1304`) luôn đẩy `Scaffold` toàn màn hình: trên `1440x900` mỗi ô nhập kéo dài ~1376px, nút `Lưu` thành dải băng xanh rộng 1408px ở đáy màn hình.
   - Hơn 30 chỗ gọi `showModalBottomSheet` (gồm `showHubSheet` trong `hub_kit.dart:363`, `showHubActionSheet` trong `hub_kit.dart:705`, `showHubDetailSheet` trong `hub_detail_sheet.dart:41`, `showHubSelectSheet` trong `hub_select.dart:45`, `showUnifiedCalendarItemDetailSheet` trong `calendar_item_detail_sheet.dart:53`, `_showSpacePicker` trong `main.dart:973`, chi tiết người gia phả trong `genealogy_dual_view.dart:519`) luôn bật sheet sát đáy màn hình với tay nắm kéo `HubSheetHandle` ngay cả trên màn hình `1440x900`.

6. **Tương tác chuột và bàn phím máy tính chưa có trên toàn bộ `mobile/lib/`**:
   - Kiểm tra toàn bộ `mobile/lib/` ghi nhận **0 lượt** dùng `MouseRegion`, `SystemMouseCursors`, `Scrollbar`, `Shortcuts`, `CallbackShortcuts`, `LogicalKeyboardKey` hoặc custom `ScrollBehavior`.
   - Có **26 điểm** dùng `GestureDetector` tự dựng nút bấm (ví dụ: space pill ở `main.dart:1328`, `_tierTab` ở `settings_screen.dart:168`, `HubSegmentedBar` ở `hub_components.dart:397`, `_HubChip` ở `hub_select.dart:708`, pill thời tiết/việc/uống thuốc ở `today_screen.dart:998, 1041, 2225`, thẻ người ở `patrilineal_tree_widget.dart:264`, `ego_network_graph_widget.dart:139`) khiến chuột không hiện bàn tay (`SystemMouseCursors.click`) và không có sắc thái hover khi rê chuột.
   - Phím `Esc` chưa được gắn chuẩn hoá cho hộp thoại/sheet/panel/form tuỳ biến; `MessageComposer` (`conversation_screens.dart:1115`) là ô nhiều dòng không bắt phím `Enter` để gửi tin (trên desktop nhấn `Enter` chỉ xuống dòng).

---

## 3. Đánh giá chi tiết 25 màn hình

### 01. Màn chào (5 lựa chọn)
- **Tệp nguồn:** `mobile/lib/features/onboarding/presentation/onboarding_screen.dart` (`OnboardingScreen`, `_OnboardingChoiceCard`) và `mobile/lib/features/onboarding/presentation/sign_in_screen.dart` (`SignInScreen`)
- **Ảnh đối chiếu:** `01-man-chao-390x844.png`, `01-man-chao-820x1180.png`, `01-man-chao-1180x820.png`, `01-man-chao-1440x900.png`
- **Mức độ ảnh hưởng:** **Nặng** (`390x844` cân đối; từ `820x1180` trở lên kéo giãn toàn chiều ngang, đến `1440x900` thành dải dài 1408px).
- **Mẫu Material 3 phù hợp:** Khung tập trung căn giữa (`<= 560px`), hoặc 2 cột giới thiệu + lựa chọn trên màn lớn.
- **Chi tiết 6 nhóm lỗi:**
  1. **Chỗ trống phí:** Ở `820x1180`, 45% phần dưới màn hình trắng trơn. Ở `1180x820` và `1440x900`, phần ruột mỗi thẻ chọn bên phải mô tả bị bỏ trống hơn 70% bề ngang, trong khi phía dưới nút "Dùng thử" trống khoảng 200px.
  2. **Chữ, thẻ hoặc nút kéo giãn:** `SingleChildScrollView` (`onboarding_screen.dart:445-448`) chỉ đặt `padding: EdgeInsets.fromLTRB(20, 20, 20, 28)` mà không giới hạn bề rộng. Thẻ hero xanh ("Gia Ký - Gìn giữ nếp nhà...") và 4 thẻ lựa chọn giãn hết `780px` (`820`), `1140px` (`1180`) và `1400px` (`1440`). Mũi tên `>` bên phải bị đẩy cách tiêu đề hơn 1000px.
  3. **Thao tác đẩy che danh sách:** Bước chọn đăng nhập hay nhập mã mời chuyển trang hoặc đẩy `openFullScreenForm` (`openJoinWithCode` ở `sign_in_screen.dart:91`) phủ kín màn `1440x900`.
  4. **Sheet hoặc hộp thoại sai cỡ:** "Máy của ông bà" gọi `showRedeemInviteSheet` (`account_identity_sheets.dart:662`) mở bottom sheet đáy màn hình thay vì hộp thoại gọn giữa màn.
  5. **Thiếu hover, con trỏ bàn tay, thanh cuộn:** Thẻ `_OnboardingChoiceCard` dùng `SoftSurfaceCard` (có `InkWell`), nhưng khi rê chuột trên Web chưa có viền sáng/nền đổi rõ và chưa hiện `Scrollbar` desktop.
  6. **Thiếu phím `Esc` và `Enter`:** Các bước nhập hồ sơ ở `_buildStepOne`, `_buildStepTwo` và `SignInScreen` chưa gán phím `Esc` quay lại có xác nhận hoặc `Enter` đi tiếp.

---

### 02. Hôm nay
- **Tệp nguồn:** `mobile/lib/features/today/presentation/today_screen.dart` (`TodayScreen`, `_MedicineRow`) và `mobile/lib/main.dart` (`_FamilyHubShell`, `_RefinedBottomDock`)
- **Ảnh đối chiếu:** `02-hom-nay-390x844.png`, `02-hom-nay-820x1180.png`, `02-hom-nay-1180x820.png`, `02-hom-nay-1440x900.png`
- **Mức độ ảnh hưởng:** **Nặng** (`390x844` mạch lạc; `820` vẫn gọn một cột lệch phải; `1180` và `1440` lãng phí tới nửa màn hình, phải cuộn để xem "Việc hôm nay", "Lịch hôm nay", "Nhịp cầu yêu thương", "Bếp nhà").
- **Mẫu Material 3 phù hợp:** Bảng tin dạng lưới (`Feed / Grid`) 2 cột (`840–1199`) hoặc 2–3 cột (`>= 1200`).
- **Chi tiết 6 nhóm lỗi:**
  1. **Chỗ trống phí:** Ở `1180x820` và `1440x900`, toàn bộ nội dung bị `hubPagePadding` (`today_screen.dart:941`) ép vào một cột rộng `624px` (do trừ nhầm trên tổng 1440 thay vì `1440 - 96`), để trống 456px bên trái (tính từ mép trái cửa sổ) và 360px bên phải. Hàng loạt khối quan trọng ("Việc hôm nay", "Nhắc uống thuốc", "Lịch hôm nay", "Nhịp cầu yêu thương", "Bếp nhà") bị đẩy xuống dưới nếp gấp màn hình.
  2. **Chữ, thẻ hoặc nút kéo giãn:** Trái lại, `AppBar` ở `main.dart:1322` giãn hết `1440px` làm space pill và 3 nút phải dạt ra hai đầu cách nhau ~1100px. Trên `1440x900`, dải `Nhịp cầu yêu thương` dùng `OverflowBox` (`today_screen.dart:1956`) giả lập trượt ngang chỉ cho phép xem 1 thẻ ở giữa thay vì xếp 2–3 thẻ song song.
  3. **Thao tác đẩy che danh sách:** Bấm vào tên người ở `Nhịp cầu yêu thương` hoặc bấm `Xem lịch`, `Thực đơn tuần`, `Tiện ích` đẩy trang toàn màn hình; bấm chi tiết việc/thuốc mở bottom sheet.
  4. **Sheet hoặc hộp thoại sai cỡ:** `_showTodayMedicinesSheet`, `showUnifiedCalendarItemDetailSheet`, `_showCareManagerSheet` đều mở bottom sheet rộng sát đáy ở màn `1180` và `1440`.
  5. **Thiếu hover, con trỏ bàn tay, thanh cuộn:** Pill thời tiết (`today_screen.dart:998`), pill "11 việc hôm nay" (`today_screen.dart:1041`), nút "Đã uống" trong `_MedicineRow` (`today_screen.dart:2225`) và space pill trên AppBar (`main.dart:1328`) đều dùng `GestureDetector` nên không có con trỏ bàn tay hay hiệu ứng hover; không có `Scrollbar` dọc.
  6. **Thiếu phím `Esc` và `Enter`:** Hộp thoại gửi lời chúc `_showSendLoveMessageDialog` và các sheet mở từ Hôm nay thiếu `Esc` đóng nhanh và `Enter` gửi.

---

### 03. Lịch (chế độ Tháng)
- **Tệp nguồn:** `mobile/lib/features/calendar/presentation/calendar_screen.dart` (`CalendarScreen`) và `mobile/lib/features/calendar/presentation/calendar_item_detail_sheet.dart` (`showUnifiedCalendarItemDetailSheet`)
- **Ảnh đối chiếu:** `03-lich-390x844.png`, `03-lich-820x1180.png`, `03-lich-1180x820.png`, `03-lich-1440x900.png`
- **Mức độ ảnh hưởng:** **Nặng** (`390x844` rõ ràng trừ khi tự cuộn xuống; `820`, `1180`, `1440` xếp dọc làm lưới tháng chiếm nửa trên, danh sách quá hạn/trong ngày bị đẩy khuất xuống dưới, nút `+ Thêm sự kiện` trôi xa).
- **Mẫu Material 3 phù hợp:** Nội dung kèm khung phụ (`Supporting Pane`): Lưới Tuần/Tháng + bộ lọc bên trái, danh sách Quá hạn & Ngày đang chọn + chi tiết bên phải.
- **Chi tiết 6 nhóm lỗi:**
  1. **Chỗ trống phí:** Ở `1180x820` và `1440x900`, cả lưới lịch và danh sách sự kiện bị nhét chung vào cột `624px` ở giữa. Ở `1440x900`, phía dưới danh sách "Quá hạn (5)" chỉ kịp hiện 3 mục rồi bị cắt hết, trong khi 720px hai bên bỏ trống hoàn toàn.
  2. **Chữ, thẻ hoặc nút kéo giãn:** Bảng tháng có 7 cột đều nhau trong khung 624px khiến khoảng cách ngang giữa các ngày rất thưa, cao gần 400px, đẩy phần tiêu đề `Tháng 12 / 2026` lên trên vùng nhìn thấy khi chuyển chế độ. Nút `+ Thêm sự kiện` (`FloatingActionButton.extended` ở `calendar_screen.dart:177`) trôi ở góc dưới phải cách cột giữa ~360px.
  3. **Thao tác đẩy che danh sách:** Bấm vào 1 mục lịch gọi `showUnifiedCalendarItemDetailSheet` (`calendar_item_detail_sheet.dart:53`) mở sheet đáy che toàn bộ danh sách ngày và bảng tháng.
  4. **Sheet hoặc hộp thoại sai cỡ:** `showUnifiedCalendarItemDetailSheet` và form `_showAddOrEditEventDialog` (`calendar_screen.dart:1042`, gọi `openFullScreenForm`) phóng hết bề rộng ở `820`, `1180`, `1440`.
  5. **Thiếu hover, con trỏ bàn tay, thanh cuộn:** Thẻ lưới lịch dùng `GestureDetector` (`calendar_screen.dart:297, 613, 715, 813`) cho thao tác vuốt và chạm ngày, thiếu `SystemMouseCursors.click` và hover trên từng ô ngày cũng như thiếu `Scrollbar`.
  6. **Thiếu phím `Esc` và `Enter`:** Chưa dùng mũi tên trái/phải đổi tuần/tháng hoặc `Esc` đóng sheet chi tiết sự kiện.

---

### 04. Sổ tay
- **Tệp nguồn:** `mobile/lib/features/notebook/presentation/notebook_hub_screen.dart` (`NotebookHubScreen`)
- **Ảnh đối chiếu:** `04-so-tay-390x844.png`, `04-so-tay-820x1180.png`, `04-so-tay-1180x820.png`, `04-so-tay-1440x900.png`
- **Mức độ ảnh hưởng:** **Nặng** (`390x844` đẹp gọn 2 cột; `820`, `1180`, `1440` đã chia được 3 cột thẻ nhưng kẹt trong cột `624px` ở giữa, bấm vào là mất danh mục chính).
- **Mẫu Material 3 phù hợp:** Danh sách và chi tiết (`List-Detail`) hoặc bảng thẻ điều hướng bên trái (`340–380px`) kèm nội dung mô-đun đang chọn mở sẵn bên phải.
- **Chi tiết 6 nhóm lỗi:**
  1. **Chỗ trống phí:** Ở `820x1180`, nửa dưới màn hình (~420px) trống. Ở `1180x820` và `1440x900`, banner KPI + 5 thẻ nhóm dồn vào vùng `624px`, bỏ trống `720px` hai bên ở `1440x900`.
  2. **Chữ, thẻ hoặc nút kéo giãn:** Vì `hubPagePadding` bóp còn `624px` mà `SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 280)` (`notebook_hub_screen.dart:644-645`) chia làm 3 cột, mỗi thẻ chỉ rộng ~`198px`, làm chữ trong thẻ như "Công việc & kế hoạch", "Chăm sóc & đời sống" hoặc phụ đề "Văn cúng, gia phong • 2 ghi chú" bị chật hơn mức cần thiết dù màn hình 1440px dư chỗ.
  3. **Thao tác đẩy che danh sách:** `_openGroupPage` (`notebook_hub_screen.dart:104-183`) luôn `Navigator.push` đẩy màn hình mới cho từng nhóm (`Tài chính`, `Công việc & kế hoạch`, `Chăm sóc & đời sống`, `Tài sản & giấy tờ`, `Nếp nhà & ghi chép`), làm mất hoàn toàn lưới Sổ tay bên trái.
  4. **Sheet hoặc hộp thoại sai cỡ:** Thẻ cảnh báo Két trên Web hoặc truy cập cấu hình Sổ tay mở trang mới toàn màn hình.
  5. **Thiếu hover, con trỏ bàn tay, thanh cuộn:** Thẻ nhóm có `SoftSurfaceCard` nhưng thiếu viền nổi bật khi rê chuột hoặc dấu hiệu đang chọn (active state) khi đặt ở chế độ 2 khung.
  6. **Thiếu phím `Esc` và `Enter`:** Không hỗ trợ phím tắt `Esc` thoát nhóm con về tổng quan khi mở ở chế độ đẩy.

---

### 05. Sổ tay — Việc nhà
- **Tệp nguồn:** `mobile/lib/features/notebook/presentation/tasks_plans_views.dart` (`TasksModuleView`, `_TaskCard`)
- **Ảnh đối chiếu:** `05-so-tay-viec-nha-390x844.png`, `05-so-tay-viec-nha-820x1180.png`, `05-so-tay-viec-nha-1180x820.png`, `05-so-tay-viec-nha-1440x900.png`
- **Mức độ ảnh hưởng:** **Nặng** (`390x844` vừa vặn; `820`, `1180`, `1440` chỉ có 1 cột 3 việc giữa màn hình trống trải).
- **Mẫu Material 3 phù hợp:** Danh sách và chi tiết (`List-Detail`): danh sách nhóm việc theo hạn bên trái, chi tiết việc đang chọn & sửa nhanh bên phải.
- **Chi tiết 6 nhóm lỗi:**
  1. **Chỗ trống phí:** Trên `1440x900`, toàn bộ nội dung chỉ có 1 dòng công tắc và 3 thẻ việc ở cột giữa `720px`, để trống hoàn toàn 360px bên trái, 360px bên phải và ~60% chiều cao phía dưới.
  2. **Chữ, thẻ hoặc nút kéo giãn:** Công tắc `Chỉ việc của Nguyễn Hùng (2)` kéo dài hết `720px` (khoảng cách từ chữ đến nút gạt tới 400px). Nút nổi `+ Thêm việc` ở góc dưới phải cách cột danh sách 360px.
  3. **Thao tác đẩy che danh sách:** Bấm vào 1 việc gọi `showTaskDetail` mở sheet che danh sách, bấm Sửa đẩy `openTaskForm` (`openFullScreenForm`).
  4. **Sheet hoặc hộp thoại sai cỡ:** Sheet chi tiết việc và form thêm/sửa việc phủ toàn màn hình `1440x900`.
  5. **Thiếu hover, con trỏ bàn tay, thanh cuộn:** Ô checkbox và hàng việc không có hover nền nhẹ rõ rệt trên desktop; không có `Scrollbar`.
  6. **Thiếu phím `Esc` và `Enter`:** Mở form thêm việc chưa bấm `Esc` đóng hoặc `Enter` lưu nhanh tiêu đề.

---

### 06. Sổ tay — Kế hoạch
- **Tệp nguồn:** `mobile/lib/features/notebook/presentation/tasks_plans_views.dart` (`PlansModuleView`, `_PlanCard`, `_PlanDetailPage`)
- **Ảnh đối chiếu:** `06-so-tay-ke-hoach-390x844.png`, `06-so-tay-ke-hoach-820x1180.png`, `06-so-tay-ke-hoach-1180x820.png`, `06-so-tay-ke-hoach-1440x900.png`
- **Mức độ ảnh hưởng:** **Nặng** (`390x844` gọn; `1180` và `1440` chỉ hiện 1 nút và 1 thẻ giữa biển trắng).
- **Mẫu Material 3 phù hợp:** Danh sách và chi tiết (`List-Detail`): danh sách kế hoạch trái, checklist các bước + ngân sách kế hoạch bên phải (`_PlanDetailPage` chuyển thành khung phải).
- **Chi tiết 6 nhóm lỗi:**
  1. **Chỗ trống phí:** Trên `1440x900`, chỉ có 1 nút "Tạo từ mẫu có sẵn" và 1 thẻ "Kế hoạch du lịch Đà Nẵng - Hội An" chiếm khoảng 20% diện tích màn hình, 80% còn lại trắng trơn.
  2. **Chữ, thẻ hoặc nút kéo giãn:** Nút `Tạo từ mẫu có sẵn` kéo rộng `720px`; thanh tiến độ 33% kéo dài hết thẻ `720px`; nút `+ Tạo kế hoạch` văng ra góc dưới phải màn `1440px`.
  3. **Thao tác đẩy che danh sách:** Bấm vào kế hoạch gọi `_openPlanDetail` đẩy hẳn sang `_PlanDetailPage` che danh sách kế hoạch.
  4. **Sheet hoặc hộp thoại sai cỡ:** Chọn mẫu kế hoạch qua `showHubSelectSheet` (`tasks_plans_views.dart:733`) mở bottom sheet đáy; tạo kế hoạch mở `openFullScreenForm`.
  5. **Thiếu hover, con trỏ bàn tay, thanh cuộn:** Thẻ kế hoạch chưa có trạng thái chọn/hover rõ; thiếu `Scrollbar`.
  6. **Thiếu phím `Esc` và `Enter`:** Chưa có `Esc` đóng sheet mẫu hoặc form tạo kế hoạch.

---

### 07. Sổ tay — Sức khoẻ
- **Tệp nguồn:** `mobile/lib/features/care/presentation/health_screens.dart` (`HealthView`, `PersonHealthScreen`) và `mobile/lib/features/care/presentation/care_screens.dart` (`VitalsAndVisitsSection`)
- **Ảnh đối chiếu:** `07-so-tay-suc-khoe-390x844.png`, `07-so-tay-suc-khoe-820x1180.png`, `07-so-tay-suc-khoe-1180x820.png`, `07-so-tay-suc-khoe-1440x900.png`
- **Mức độ ảnh hưởng:** **Trung bình** (`390x844` mạch lạc; `1180` và `1440` xếp 1 cột dài khiến "Thuốc đang dùng" và tiêm chủng/chỉ số sức khoẻ bị cắt xuống dưới).
- **Mẫu Material 3 phù hợp:** Danh sách và chi tiết (`List-Detail`) hoặc Bảng 2 cột (Thuốc hôm nay + Sắp tới bên trái; Từng người / Hồ sơ sức khoẻ bên phải).
- **Chi tiết 6 nhóm lỗi:**
  1. **Chỗ trống phí:** Tại `1440x900`, hai bên trống đúng 720px (50% màn hình), trong khi nội dung bị cắt mất phần "Thuốc đang dùng (2)" và "Chỉ số sức khoẻ / Khám bệnh" xuống dưới phải cuộn.
  2. **Chữ, thẻ hoặc nút kéo giãn:** Các dòng trong "Sắp tới (2)" và "Từng người" kéo dài `720px`, tên người ở trái và mũi tên `>` ở tuốt bên phải.
  3. **Thao tác đẩy che danh sách:** Bấm vào một thành viên trong "Từng người" đẩy sang `PersonHealthScreen` (`health_screens.dart:520`) hoặc `VitalsScreen` / `MedicalVisitsScreen` che mất trang chính.
  4. **Sheet hoặc hộp thoại sai cỡ:** Bấm `+ Thêm thuốc` hoặc sửa thuốc mở `openFullScreenForm` tràn hết `1440x900`.
  5. **Thiếu hover, con trỏ bàn tay, thanh cuộn:** Không có `Scrollbar` dọc trên màn dài; hàng người/thuốc chưa có hiệu ứng hover rõ.
  6. **Thiếu phím `Esc` và `Enter`:** Form thêm thuốc / ghi chỉ số huyết áp thiếu `Esc` thoát nhanh.

---

### 08. Sổ tay — Bếp & Đi chợ
- **Tệp nguồn:** `mobile/lib/features/kitchen/presentation/kitchen_screens.dart` (`MealPlanView`, `ShoppingListView`, `DishLibraryScreen`)
- **Ảnh đối chiếu:** `08-so-tay-bep-di-cho-390x844.png`, `08-so-tay-bep-di-cho-820x1180.png`, `08-so-tay-bep-di-cho-1180x820.png`, `08-so-tay-bep-di-cho-1440x900.png`
- **Mức độ ảnh hưởng:** **Trung bình** (`390x844` cân đối; `1440x900` xếp dọc dài làm phần "Kiêng ăn & dị ứng" bị cắt nửa dưới).
- **Mẫu Material 3 phù hợp:** Nội dung kèm khung phụ (`Supporting Pane`): Thực đơn 7 ngày trái + Danh sách đi chợ / Kiêng ăn & Kho món bên phải.
- **Chi tiết 6 nhóm lỗi:**
  1. **Chỗ trống phí:** Hai bên trống 50% ở `1440x900`, trong khi danh sách T2..CN + Kiêng ăn & dị ứng không hiển thị hết cùng lúc mà phải cuộn xuống.
  2. **Chữ, thẻ hoặc nút kéo giãn:** Nút chính `Đi chợ cho tuần` kéo dài tới ~660px; tiêu đề tuần và 2 mũi tên `< >` bị tách cách nhau ~680px.
  3. **Thao tác đẩy che danh sách:** Bấm `Đi chợ cho tuần`, bấm 1 ngày trong tuần, hoặc mở `DishLibraryScreen` đẩy màn mới / mở bottom sheet che thực đơn tuần.
  4. **Sheet hoặc hộp thoại sai cỡ:** Sheet đi chợ cho tuần (`kitchen_screens.dart:190`), sheet chọn món ngày (`kitchen_screens.dart:273`) và form thêm món (`kitchen_screens.dart:338, 371`) quá rộng trên desktop.
  5. **Thiếu hover, con trỏ bàn tay, thanh cuộn:** Chưa có `Scrollbar` cho danh sách thực đơn và kho món; thiếu hover nổi bật ở từng dòng ngày.
  6. **Thiếu phím `Esc` và `Enter`:** Nhập món ăn hoặc nguyên liệu đi chợ thiếu `Enter` thêm nhanh và `Esc` đóng sheet.

---

### 09. Sổ tay — Xe cộ
- **Tệp nguồn:** `mobile/lib/features/vehicles/presentation/vehicle_screens.dart` (`VehiclesView`, `VehicleDetailScreen`)
- **Ảnh đối chiếu:** `09-so-tay-xe-co-390x844.png`, `09-so-tay-xe-co-820x1180.png`, `09-so-tay-xe-co-1180x820.png`, `09-so-tay-xe-co-1440x900.png`
- **Mức độ ảnh hưởng:** **Nặng** (`390x844` ổn; `820`, `1180`, `1440` nội dung ít bị kẹp giữa, phần dưới và hai bên trống tới 75% màn hình).
- **Mẫu Material 3 phù hợp:** Danh sách và chi tiết (`List-Detail`): Sắp đến hạn + danh sách xe bên trái; chi tiết đăng kiểm, bảo dưỡng, lịch sử sửa xe (`VehicleDetailScreen`) bên phải.
- **Chi tiết 6 nhóm lỗi:**
  1. **Chỗ trống phí:** Ở `1440x900`, 2 mục "Sắp đến hạn" và 2 xe chỉ chiếm chưa tới 25% diện tích giữa màn hình; 75% xung quanh và phía dưới bỏ trống.
  2. **Chữ, thẻ hoặc nút kéo giãn:** Dòng xe rộng `720px` đẩy mũi tên `>` cách chữ tới 450px; nút `+ Thêm xe` nằm tuốt ở góc dưới phải màn hình.
  3. **Thao tác đẩy che danh sách:** Bấm vào xe đẩy sang `VehicleDetailScreen` (`vehicle_screens.dart:148`) che mất danh sách xe và mục sắp đến hạn.
  4. **Sheet hoặc hộp thoại sai cỡ:** Form `showVehicleForm` mở `openFullScreenForm` tràn toàn bộ `1440x900`.
  5. **Thiếu hover, con trỏ bàn tay, thanh cuộn:** Chưa có trạng thái active trên xe đang chọn; không có `Scrollbar`.
  6. **Thiếu phím `Esc` và `Enter`:** Chưa hỗ trợ `Esc` đóng form/chi tiết.

---

### 10. Sổ tay — Học tập
- **Tệp nguồn:** `mobile/lib/features/education/presentation/education_screens.dart` (`EducationView`)
- **Ảnh đối chiếu:** `10-so-tay-hoc-tap-390x844.png`, `10-so-tay-hoc-tap-820x1180.png`, `10-so-tay-hoc-tap-1180x820.png`, `10-so-tay-hoc-tap-1440x900.png`
- **Mức độ ảnh hưởng:** **Trung bình** (`390x844` gọn; `1180` và `1440` dồn 1 cột giữa, lọc từng con còn trống nhiều hơn).
- **Mẫu Material 3 phù hợp:** Bảng 2 cột hoặc Danh sách và chi tiết (`List-Detail`): cột trái lọc theo con + hồ sơ/biểu đồ điểm, cột phải lịch thi + học thêm & học phí.
- **Chi tiết 6 nhóm lỗi:**
  1. **Chỗ trống phí:** Tại `1440x900`, trống 50% hai bên (`360px` mỗi phía) và ~200px phía dưới; khi chọn từng con còn hiện biểu đồ kết quả học kỳ bên dưới phải cuộn.
  2. **Chữ, thẻ hoặc nút kéo giãn:** 3 chip chọn con (`Tất cả | An | Bé Bắp`) giãn đều thành 3 thanh dài `~220px`/chip trong cột `720px`; nút `+ Thêm` văng ra góc dưới phải màn `1440px`.
  3. **Thao tác đẩy che danh sách:** Bấm vào mục "Bảng vàng khuyến học dòng họ" hoặc chi tiết lịch thi/học phí đẩy màn mới hoặc bật sheet đáy.
  4. **Sheet hoặc hộp thoại sai cỡ:** 7 điểm gọi `openFullScreenForm` / sheet trong `education_screens.dart` đều phủ toàn màn hình hoặc bật từ cạnh dưới ở `1440x900`.
  5. **Thiếu hover, con trỏ bàn tay, thanh cuộn:** `_HubChip` ở `HubChoiceChips` dùng `GestureDetector` (`hub_select.dart:708`) không có con trỏ bàn tay hay hover; thiếu `Scrollbar`.
  6. **Thiếu phím `Esc` và `Enter`:** Chưa gán `Esc` đóng menu `+ Thêm` hoặc form nhập điểm/lịch thi.

---

### 11. Sổ tay — Nếp nhà
- **Tệp nguồn:** `mobile/lib/features/notebook/presentation/heritage_module_view.dart` (`HeritageModuleView`, `HeritageArticleReaderPage`)
- **Ảnh đối chiếu:** `11-so-tay-nep-nha-390x844.png`, `11-so-tay-nep-nha-820x1180.png`, `11-so-tay-nep-nha-1180x820.png`, `11-so-tay-nep-nha-1440x900.png`
- **Mức độ ảnh hưởng:** **Nặng** (`390x844` hợp lý; `820`, `1180`, `1440` chỉ có 2 thẻ bài viết giữa màn hình trống 70% diện tích, bấm đọc bài là che mất mục lục).
- **Mẫu Material 3 phù hợp:** Danh sách và chi tiết (`List-Detail`): ô tìm kiếm + bộ lọc chủ đề + danh sách bài viết bên trái, khung đọc văn khấn/bài viết (`HeritageArticleReaderPage`) bên phải.
- **Chi tiết 6 nhóm lỗi:**
  1. **Chỗ trống phí:** Ở `1440x900`, thanh tìm kiếm, dãy chip lọc và 2 bài viết chỉ chiếm phần trên ở giữa màn hình; 50% hai bên và gần 50% phía dưới bỏ trống.
  2. **Chữ, thẻ hoặc nút kéo giãn:** Mỗi thẻ bài viết kéo dài `720px` dù nội dung tóm tắt chỉ có 1 dòng; nút `+ Viết bài mới` nằm ở góc dưới phải cách cột giữa 360px.
  3. **Thao tác đẩy che danh sách:** Bấm vào bài viết hoặc văn khấn dịp lễ gọi `HeritageModuleView.openArticleReader` (`heritage_module_view.dart:28, 693, 719`) đẩy hẳn sang trang đọc bài mới, muốn chuyển sang bài khác lại phải bấm Back.
  4. **Sheet hoặc hộp thoại sai cỡ:** Form viết/sửa bài viết dùng `openFullScreenForm` phủ hết 1440x900; chế độ xem ảnh `_PhotoViewer` không có điều khiển mũi tên bàn phím.
  5. **Thiếu hover, con trỏ bàn tay, thanh cuộn:** Thẻ ảnh `HeritagePhotos` (`heritage_module_view.dart:1104, 1124`) dùng `GestureDetector` thiếu con trỏ bàn tay; chưa có `Scrollbar`.
  6. **Thiếu phím `Esc` và `Enter`:** Mở trình xem ảnh hoặc form viết bài chưa có `Esc` đóng.

---

### 12. Thu chi
- **Tệp nguồn:** `mobile/lib/features/finances/presentation/finances_screen.dart` (`FinancesScreen`)
- **Ảnh đối chiếu:** `12-thu-chi-390x844.png`, `12-thu-chi-820x1180.png`, `12-thu-chi-1180x820.png`, `12-thu-chi-1440x900.png`
- **Mức độ ảnh hưởng:** **Nặng** (`390x844` mượt; ở `820`, `1180`, `1440` xảy ra sự đứt gãy nặng: thân cuộn cột `720px` nhưng thanh `Ghi nhanh khoản chi` lại giãn rộng hết `1440px`!).
- **Mẫu Material 3 phù hợp:** Danh sách và chi tiết (`List-Detail`): cột trái là thanh chọn tháng + thẻ số dư + chi theo danh mục + ô Ghi nhanh cố định trong cột; cột phải là danh sách hoá đơn định kỳ + danh sách giao dịch và thẻ chi tiết giao dịch đang chọn.
- **Chi tiết 6 nhóm lỗi:**
  1. **Chỗ trống phí:** Tại `1180x820` và `1440x900`, toàn bộ nội dung Thu chi bị ép vào cột `720px` giữa màn hình, bỏ trống `720px` hai bên, khiến danh sách "Thu chi tháng 12 (2)" bị đẩy ra ngoài mép dưới màn hình `1440x900` phải cuộn mới thấy!
  2. **Chữ, thẻ hoặc nút kéo giãn:** Nghiêm trọng nhất trên `12-thu-chi-1440x900.png`: thanh `Ghi nhanh khoản chi` đặt ở `bottomNavigationBar` (`finances_screen.dart:700-764`) không có giới hạn độ rộng -> kéo thành thanh dài **1408px** từ mép trái tới mép phải, trong khi nội dung bên trên chỉ rộng `720px` ở giữa!
  3. **Thao tác đẩy che danh sách:** Bấm vào 1 giao dịch gọi `_showExpenseDetailSheet` mở sheet đáy; bấm chỉnh sửa đẩy sang màn hình `openFullScreenForm` (`23-form-them-sua`).
  4. **Sheet hoặc hộp thoại sai cỡ:** Sheet chi tiết giao dịch (`finances_screen.dart:117`), sheet báo cáo năm/ngân sách (`finances_screen.dart` nhiều sheet), và form chi tiết đều không thích ứng cỡ rộng.
  5. **Thiếu hover, con trỏ bàn tay, thanh cuộn:** Dòng chuyển tháng hoặc chip lọc nhanh dùng `GestureDetector` (`finances_screen.dart:1537`) thiếu hover và con trỏ bàn tay; danh sách dài chưa bật `Scrollbar`.
  6. **Thiếu phím `Esc` và `Enter`:** Ở ô `Ghi nhanh khoản chi`, người dùng gõ trên desktop kỳ vọng nhấn `Enter` ghi luôn được (có `onSubmitted`? Cần kiểm tra và bảo đảm chuẩn desktop + `Esc` thoát sheet chi tiết).

---

### 13. Két giấy tờ (đã mở khoá)
- **Tệp nguồn:** `mobile/lib/features/vault/presentation/vault_screen.dart` (`VaultScreen`)
- **Ảnh đối chiếu:** `13-ket-390x844.png`, `13-ket-820x1180.png`, `13-ket-1180x820.png`, `13-ket-1440x900.png`
- **Mức độ ảnh hưởng:** **Trung bình** (`390x844` rõ ràng; cần lưu ý quy tắc Lựa chọn A: bản Web vẫn ẩn Két, còn tablet/desktop native Android/iOS/Desktop rộng >= 840 cần bố cục 2 khung để xem ảnh giấy tờ cạnh danh sách).
- **Mẫu Material 3 phù hợp:** Danh sách và chi tiết (`List-Detail`) trên ứng dụng cài đặt (native); giữ nguyên thẻ khoá chặn truy cập trên trình duyệt Web (Lựa chọn A).
- **Chi tiết 6 nhóm lỗi:**
  1. **Chỗ trống phí:** Ở `820x1180`, nửa dưới trống ~420px; ở `1180x820` và `1440x900`, toàn bộ nội dung co vào cột `720px` ở giữa, bỏ trống 50% hai bên.
  2. **Chữ, thẻ hoặc nút kéo giãn:** Mỗi dòng giấy tờ kéo dài `720px` đẩy mũi tên `>` ra xa chữ; thẻ "Mở két khẩn cấp" thành dải ngang rộng `720px`.
  3. **Thao tác đẩy che danh sách:** Chạm vào 1 giấy tờ (`Hộ chiếu`, `CCCD`, `Sổ Đỏ`) mở `_showDocumentDetailSheet` che mất danh sách và các giấy tờ sắp hết hạn.
  4. **Sheet hoặc hộp thoại sai cỡ:** Sheet chi tiết giấy tờ (`vault_screen.dart` dòng ~570-710) có khung xem ảnh `PageView` cao chỉ `220px` nằm trong bottom sheet đáy rất chật để đọc ảnh CCCD/Sổ Đỏ trên máy tính bảng ngang, còn form thêm giấy tờ phủ kín `1440x900`.
  5. **Thiếu hover, con trỏ bàn tay, thanh cuộn:** Dòng giấy tờ chưa có trạng thái đang chọn/hover; thiếu `Scrollbar` cho danh sách và nhật ký két.
  6. **Thiếu phím `Esc` và `Enter`:** Chưa có `Esc` đóng nhanh sheet chi tiết hoặc nhật ký truy cập két.

---

### 14. Hộp thư thông báo
- **Tệp nguồn:** `mobile/lib/features/inbox/presentation/inbox_hub_screen.dart` (`InboxHubScreen`)
- **Ảnh đối chiếu:** `14-hop-thu-390x844.png`, `14-hop-thu-820x1180.png`, `14-hop-thu-1180x820.png`, `14-hop-thu-1440x900.png`
- **Mức độ ảnh hưởng:** **Nặng** (`390x844` gọn; ở `820`, `1180`, `1440` thanh 3 tab đầu trang giãn hết màn hình trong khi danh sách bên dưới lại thụt vào cột `720px`).
- **Mẫu Material 3 phù hợp:** Danh sách và chi tiết (`List-Detail`): cột trái là danh sách thông báo theo nhóm + bộ lọc, cột phải là khung xem trước nội dung/hành động thông báo hoặc chuyển thẳng qua Tin nhắn/Cần duyệt.
- **Chi tiết 6 nhóm lỗi:**
  1. **Chỗ trống phí:** Tại `1180x820` và `1440x900`, danh sách thông báo ở dưới bị ép vào cột `720px` giữa màn hình, bỏ trống `720px` hai bên ở `1440x900`.
  2. **Chữ, thẻ hoặc nút kéo giãn:** Lỗi lệch tỷ lệ cực rõ trên `14-hop-thu-1180x820.png` và `14-hop-thu-1440x900.png`: `HubSegmentedBar` chứa 3 mục `Thông báo (21) | Tin nhắn (5) | Cần duyệt (2)` đặt trực tiếp trong `Column` (`inbox_hub_screen.dart:81-111`) ngoài `hubPagePadding`, nên giãn rộng tới **1408px** (mỗi tab dài ~468px!), hoàn toàn không thẳng hàng với dải `Cần làm ngay (7)` rộng `720px` bên dưới! Nút `Đọc hết` trên AppBar cũng văng ra mép phải 1440px.
  3. **Thao tác đẩy che danh sách:** Bấm vào thông báo hoặc nút mở mục liên quan đẩy sang trang mới che danh sách Hộp thư.
  4. **Sheet hoặc hộp thoại sai cỡ:** Menu `"⋮"` (`24-sheet-menu-ba-cham`) mở bottom sheet đáy quá rộng so với 2 lựa chọn ngắn.
  5. **Thiếu hover, con trỏ bàn tay, thanh cuộn:** `HubSegmentedBar` dùng `GestureDetector` (`hub_components.dart:397`) thiếu con trỏ bàn tay và hover; danh sách thông báo dài không hiện `Scrollbar`.
  6. **Thiếu phím `Esc` và `Enter`:** Thiếu `Esc` đóng sheet hành động hoặc `Enter` xác nhận đọc/duyệt nhanh.

---

### 15. Tin nhắn danh sách
- **Tệp nguồn:** `mobile/lib/features/inbox/presentation/conversation_screens.dart` (`ConversationListView`, `_ConversationRow`) nằm trong `InboxHubScreen` tab 1
- **Ảnh đối chiếu:** `15-tin-nhan-danh-sach-390x844.png`, `15-tin-nhan-danh-sach-820x1180.png`, `15-tin-nhan-danh-sach-1180x820.png`, `15-tin-nhan-danh-sach-1440x900.png`
- **Mức độ ảnh hưởng:** **Nặng** (`390x844` cân đối; `820`, `1180`, `1440` bị kéo giãn toàn bề ngang màn hình 1408px và chưa hiển thị cuộc trò chuyện bên cạnh).
- **Mẫu Material 3 phù hợp:** Danh sách và chi tiết (`List-Detail`) kinh điển: cột danh sách kênh & nhắn riêng (`320–360px`) bên trái + khung `ConversationScreen` mở sẵn ngay bên phải.
- **Chi tiết 6 nhóm lỗi:**
  1. **Chỗ trống phí:** Trên `820`, `1180`, `1440`, phía dưới 4 kênh chat trống 60–75% chiều cao màn hình; bên trong mỗi dòng chat, khoảng trống giữa câu xem trước ngắn và badge số tin chưa đọc dài tới `700–1000px`.
  2. **Chữ, thẻ hoặc nút kéo giãn:** `ConversationListView` (`conversation_screens.dart:96-99`) chỉ dùng `padding: EdgeInsets.fromLTRB(16, 0, 16, 32)` chứ không dùng `hubPagePadding`. Do đó ở `1440x900`, cả thanh `Thông báo | Tin nhắn | Cần duyệt`, thẻ `Cả nhà / Thư ông bà / Bảng tin dòng họ` lẫn thẻ `Trần Thị Mai` đều bị kéo giãn hết **1408px**! Ngày `26/11` và vòng tròn đỏ `2`, `1` văng ra tận mép phải màn hình.
  3. **Thao tác đẩy che danh sách:** Bấm vào bất kỳ kênh nào (như "Cả nhà") lập tức `Navigator.push` đẩy sang `ConversationScreen` (`conversation_screens.dart:30-34`), che hoàn toàn danh sách kênh dù màn hình 1440px dư sức đặt song song hai khung.
  4. **Sheet hoặc hộp thoại sai cỡ:** Bấm `Tin nhắn mới` gọi `showHubSheet` (`conversation_screens.dart:52`) mở bottom sheet đáy rộng 640px ở sát mép dưới thay vì hộp thoại nhỏ chọn người.
  5. **Thiếu hover, con trỏ bàn tay, thanh cuộn:** Dòng chat không có màu nền sáng khi rê chuột hay trạng thái đang chọn (selected row); không có `Scrollbar`.
  6. **Thiếu phím `Esc` và `Enter`:** Chưa có phím tắt chuyển kênh hay `Esc` đóng picker `Tin nhắn mới`.

---

### 16. Cuộc trò chuyện
- **Tệp nguồn:** `mobile/lib/features/inbox/presentation/conversation_screens.dart` (`ConversationScreen`, `MessageCard`, `MessageComposer`, `ThreadScreen`)
- **Ảnh đối chiếu:** `16-tin-nhan-cuoc-tro-chuyen-390x844.png`, `16-tin-nhan-cuoc-tro-chuyen-820x1180.png`, `16-tin-nhan-cuoc-tro-chuyen-1180x820.png`, `16-tin-nhan-cuoc-tro-chuyen-1440x900.png`
- **Mức độ ảnh hưởng:** **Nặng** (`390x844` rất đẹp; từ `820` lên `1440`, cả màn chat biến thành các tấm bảng dài ngoằng `1408px` từ cạnh trái sang cạnh phải).
- **Mẫu Material 3 phù hợp:** Khung phải trong bố cục Danh sách và chi tiết (`List-Detail`), đồng thời giới hạn chiều rộng tối đa của vùng luồng tin nhắn + composer (`<= 760–820px`) và/hoặc mở chuỗi trả lời `ThreadScreen` thành khung phụ bên phải.
- **Chi tiết 6 nhóm lỗi:**
  1. **Chỗ trống phí:** Ở `1180` và `1440`, nửa trên luồng tin (khi mới có 2 tin gốc) trống, còn bên trong mỗi `MessageCard` khoảng trống trắng bên phải đoạn văn bản kéo dài hơn 800px.
  2. **Chữ, thẻ hoặc nút kéo giãn:** `ConversationScreen` (`conversation_screens.dart:337-338`) không giới hạn độ rộng -> trên `1440x900`, dải tin ghim xanh ở trên, 2 `MessageCard` ở giữa và thanh `MessageComposer` ở đáy đều giãn hết **1408–1440px**! Nút `...` và nhãn `2 đã xem` bị đẩy xa tên người gửi tới hơn 1200px; ô nhập `Nhắn cả nhà` dài hơn 1300px rất khó đọc và dõi mắt.
  3. **Thao tác đẩy che danh sách:** Mở `ConversationScreen` đã che danh sách kênh; bấm `2 trả lời` lại `Navigator.push` đẩy tiếp sang `ThreadScreen` (`conversation_screens.dart:42`) che tiếp luồng chat chính.
  4. **Sheet hoặc hộp thoại sai cỡ:** Tìm kiếm trong tin nhắn `_showSearch` (`conversation_screens.dart:1145`) và menu `"..."` trên tin nhắn (`conversation_screens.dart:831`) dùng bottom sheet dính đáy.
  5. **Thiếu hover, con trỏ bàn tay, thanh cuộn:** Thẻ tin nhắn, nút reaction (`Thương / Thích / Cảm ơn`) và `_PinnedBar` chưa bật `Scrollbar` luồng tin; hover nhẹ trên các chip reaction chưa rõ nét.
  6. **Thiếu phím `Esc` và `Enter`:** `MessageComposer` (`conversation_screens.dart:1115-1126`) dùng `TextField(minLines: 1, maxLines: 4)` không bắt `onSubmitted` hay `CallbackShortcuts` nên trên Web/Desktop nhấn **`Enter`** chỉ xuống dòng thay vì gửi tin (`Shift+Enter` xuống dòng). `Esc` chưa thoát tìm kiếm hoặc chuỗi trả lời.

---

### 17. Gia đình (và Dòng họ / Cá nhân tại tab 4)
- **Tệp nguồn:** `mobile/lib/features/hub/presentation/space_hub_screen.dart` (`SpaceHubScreen`)
- **Ảnh đối chiếu:** `17-gia-dinh-390x844.png`, `17-gia-dinh-820x1180.png`, `17-gia-dinh-1180x820.png`, `17-gia-dinh-1440x900.png`
- **Mức độ ảnh hưởng:** **Nặng** (`390x844` cân đối; `1180` và `1440` nhét cả danh sách thành viên lẫn thẻ Gia phả vào một cột `624px` lệch phải, bấm vào thành viên là che mất danh sách).
- **Mẫu Material 3 phù hợp:** Danh sách và chi tiết (`List-Detail`): cột trái là danh sách thành viên + thẻ Gia phả / không gian; cột phải mở sẵn hồ sơ `MemberProfileScreen` của thành viên đầu tiên / đang chọn.
- **Chi tiết 6 nhóm lỗi:**
  1. **Chỗ trống phí:** Ở `1180x820` và `1440x900`, `SpaceHubScreen` dùng `hubPagePadding` (`space_hub_screen.dart:255`) nên toàn bộ danh sách 5 thành viên và banner nâu "Đại Tộc Nguyễn Văn (Chi 2)" co vào cột `624px` giữa màn hình, bỏ trống ~720px hai bên ở `1440x900`.
  2. **Chữ, thẻ hoặc nút kéo giãn:** Nút `Mở cây gia phả` trong thẻ nâu giãn dài hết bề rộng cột, khoảng trắng bên trong nút khá thừa; ở màn không gian `Cá nhân` (`_buildPersonalHub` dòng 107-135), hai nút `Sửa hồ sơ | Tài khoản` cũng giãn dài theo thẻ.
  3. **Thao tác đẩy che danh sách:** Bấm vào bất kỳ thành viên nào trong `HubMemberRow` gọi `openMemberProfile(context, m.effectivePersonId)` (`space_hub_screen.dart:309-310`) đẩy toàn màn hình sang `MemberProfileScreen`, che mất danh sách gia đình.
  4. **Sheet hoặc hộp thoại sai cỡ:** Bấm nút mời QR (`showCreateInviteSheet`) mở bottom sheet đáy; bấm `Thành viên và cài đặt` đẩy sang `SettingsScreen` tab 2.
  5. **Thiếu hover, con trỏ bàn tay, thanh cuộn:** Thẻ badge `5 thành viên` ở `SectionHeader.trailing` (`space_hub_screen.dart:259`) dùng `GestureDetector` không có con trỏ bàn tay/hover; hàng thành viên thiếu highlight đang chọn và `Scrollbar`.
  6. **Thiếu phím `Esc` và `Enter`:** Chưa hỗ trợ `Esc` đóng sheet mã mời QR.

---

### 18. Hồ sơ thành viên
- **Tệp nguồn:** `mobile/lib/features/members/presentation/member_profile_screen.dart` (`MemberProfileScreen`)
- **Ảnh đối chiếu:** `18-ho-so-thanh-vien-390x844.png`, `18-ho-so-thanh-vien-820x1180.png`, `18-ho-so-thanh-vien-1180x820.png`, `18-ho-so-thanh-vien-1440x900.png`
- **Mức độ ảnh hưởng:** **Nặng** (`390x844` đẹp; `820`, `1180`, `1440` bị kéo giãn hết bề ngang cửa sổ vì hoàn toàn không giới hạn độ rộng).
- **Mẫu Material 3 phù hợp:** Khung phải trong `List-Detail` (khi mở từ Tab 4 `SpaceHubScreen`), hoặc trang đọc có giới hạn rộng `<= 720–840px` / chia 2 cột thông tin + y tế/học tập khi mở độc lập.
- **Chi tiết 6 nhóm lỗi:**
  1. **Chỗ trống phí:** Trong `18-ho-so-thanh-vien-1440x900.png`, bên trong các thẻ `Thông tin` (`Nữ`, `0913.222.444`, `12/03`, `Hải Phòng`) và `Sức khoẻ` (`Thuốc Uống Tối`), chữ chỉ dài ~150px ở mép trái còn hơn 1200px sang phải là nền trắng trống.
  2. **Chữ, thẻ hoặc nút kéo giãn:** `MemberProfileScreen` (`member_profile_screen.dart:203-206`) đặt `padding: EdgeInsets.fromLTRB(16, 8, 16, 32)` không qua `hubPagePadding`. Kết quả tại `1440x900`: thẻ đầu trang rộng **1408px**, 3 nút hành động `Gọi | Nhắn | Sửa` giãn thành 3 ô chữ nhật dài **~450px mỗi nút**!
  3. **Thao tác đẩy che danh sách:** Mở từ `SpaceHubScreen` hay `ConversationScreen` hay `GenealogyDualView` đều đẩy route mới che kín màn hình gốc.
  4. **Sheet hoặc hộp thoại sai cỡ:** Bấm `Chọn ảnh` gọi `showHubActionSheet` mở sheet đáy; bấm `Sửa` gọi sheet hoặc `openFullScreenForm` phủ toàn màn hình.
  5. **Thiếu hover, con trỏ bàn tay, thanh cuộn:** Thiếu `Scrollbar` khi hồ sơ có nhiều thuốc, lịch tiêm, việc và thành tích; nút `Gọi / Nhắn / Sửa` trên web chưa có hiệu ứng hover tinh tế hơn mặc định.
  6. **Thiếu phím `Esc` và `Enter`:** Khi mở ở trang đẩy hoặc panel chi tiết bên phải, nhấn `Esc` chưa quay lại hoặc đóng panel.

---

### 19. Gia phả cây
- **Tệp nguồn:** `mobile/lib/features/genealogy/presentation/genealogy_dual_view.dart` (`GenealogyDualView`), `mobile/lib/features/genealogy/widgets/patrilineal_tree_widget.dart` (`PatrilinealTreeWidget`), `mobile/lib/features/genealogy/widgets/ego_network_graph_widget.dart` (`EgoNetworkGraphWidget`)
- **Ảnh đối chiếu:** `19-gia-pha-cay-390x844.png`, `19-gia-pha-cay-820x1180.png`, `19-gia-pha-cay-1180x820.png`, `19-gia-pha-cay-1440x900.png`
- **Mức độ ảnh hưởng:** **Trung bình** (ưu điểm là `1180` và `1440` đã hiển thị trọn 4 đời không bị cắt như `390x844`, nhưng thanh công cụ bị kéo giãn và chưa tận dụng khoảng trống lớn để gắn khung chi tiết người bên phải).
- **Mẫu Material 3 phù hợp:** Nội dung kèm khung phụ (`Supporting Pane`): Cây phụ hệ / Mạng lưới 360° toàn khung chính, bảng chi tiết người đang chọn mở ở khung bên phải `360–420px`.
- **Chi tiết 6 nhóm lỗi:**
  1. **Chỗ trống phí:** Tại `1440x900`, cây 4 đời nằm giữa khung bản đồ, hai bên trái phải trong khung xám trống hơn 60% diện tích bề ngang trong khi vẫn để thẻ gợi ý `"Chạm vào người để xem"` nằm góc dưới phải mà không mở khung xem trước nào.
  2. **Chữ, thẻ hoặc nút kéo giãn:** Ngược lại trên `390x844` chữ trong nút cây bị cắt (`Nguyễn Khắc K...`, `Mạng lưới ...`) thì trên `1440x900`, `HubSegmentedBar` (`Cây phụ hệ | Mạng lưới 360°`) kéo dài **~1280px**, thanh tìm kiếm `Tìm tên` kéo dài **~1260px** (`genealogy_dual_view.dart:1941-2085`).
  3. **Thao tác đẩy che danh sách:** Bấm vào 1 thành viên trên cây gọi `_showMemberDetails` (`genealogy_dual_view.dart:519`) bật modal che cây; từ đó bấm `Xem hồ sơ` hoặc `Xưng hô với tôi` đẩy tiếp màn mới che hết cây.
  4. **Sheet hoặc hộp thoại sai cỡ:** `_showMemberDetails` dùng `showModalBottomSheet` dính đáy dù bên trong chứa rất nhiều nút (`Gọi`, `Xưng hô với tôi`, `Hôn nhân`, `Xem hồ sơ`, `Đặt làm tâm`, `Thêm con`, `Thêm vợ/chồng`, `Sửa hồ sơ`, `Xóa`). Các form `_showQuickAdd`, `_showMemberEditorDialog`, `_showSelfEditForm` gọi `openFullScreenForm` tràn toàn màn `1440x900`. Menu `...` và lọc Chi dùng bottom sheet đáy.
  5. **Thiếu hover, con trỏ bàn tay, thanh cuộn:** Thẻ người (`patrilineal_tree_widget.dart:264`) và thẻ vợ/chồng `_SpousePill` (`patrilineal_tree_widget.dart:388`) trên `PatrilinealTreeWidget` cùng `EgoNetworkGraphWidget` (`ego_network_graph_widget.dart:139, 226`) đều dùng `GestureDetector` không có con trỏ bàn tay (`SystemMouseCursors.click`) hay viền hover khi rê chuột (còn nút `Thu gọn` dùng `InkWell` tại `patrilineal_tree_widget.dart:145` nên bổ sung hover/tooltip rõ hơn cho desktop); trên desktop nên có thêm nút thu phóng `+/- / Đặt giữa` rõ cho chuột thay vì chỉ phụ thuộc véo 2 ngón (`Icons.pinch_rounded`).
  6. **Thiếu phím `Esc` và `Enter`:** Nhấn `Esc` chưa bỏ chọn người hoặc đóng khung chi tiết/tìm kiếm; ô `Tìm tên` chưa nhấn `Enter` để nhảy tới người khớp đầu tiên.

---

### 20. Dòng họ — Quỹ họ
- **Tệp nguồn:** `mobile/lib/features/clan_fund/presentation/clan_fund_screen.dart` (`ClanFundScreen`, `FundCampaignScreen`)
- **Ảnh đối chiếu:** `20-dong-ho-quy-ho-390x844.png`, `20-dong-ho-quy-ho-820x1180.png`, `20-dong-ho-quy-ho-1180x820.png`, `20-dong-ho-quy-ho-1440x900.png`
- **Mức độ ảnh hưởng:** **Nặng** (`390x844` gọn; `820`, `1180`, `1440` danh sách đợt quỹ nằm trơ trọi ở cột giữa `720px`, bấm xem sổ thu chi phải đẩy sang trang khác).
- **Mẫu Material 3 phù hợp:** Danh sách và chi tiết (`List-Detail`): cột trái là Chờ xác nhận + các đợt quỹ (`Giỗ Tổ 2027`, `Khuyến học 2026`); cột phải hiển thị trực tiếp `FundCampaignScreen` (tiến độ, QR chuyển khoản, sổ thu chi bất biến) của đợt đang chọn.
- **Chi tiết 6 nhóm lỗi:**
  1. **Chỗ trống phí:** Trên `1440x900`, phần Chờ xác nhận và 2 thẻ đợt quỹ chỉ chiếm khoảng 30% vùng giữa, 70% xung quanh và phía dưới bỏ trống.
  2. **Chữ, thẻ hoặc nút kéo giãn:** Thanh tiến độ và thẻ đợt quỹ kéo rộng `720px`; nút `+ Tạo đợt quỹ` đặt góc dưới phải cách cột giữa `360px`; nút tài khoản ngân hàng ở AppBar dạt tuốt góc phải trên.
  3. **Thao tác đẩy che danh sách:** Bấm vào đợt quỹ gọi `openFundCampaign` (`clan_fund_screen.dart:26`) đẩy sang `FundCampaignScreen` che danh sách đợt và mục chờ xác nhận.
  4. **Sheet hoặc hộp thoại sai cỡ:** Sheet chi tiết giao dịch / chuyển khoản VietQR (`clan_fund_screen.dart:710`) và 4 form (`clan_fund_screen.dart:603, 800, 903, 1033`) mở bottom sheet hoặc `openFullScreenForm` quá rộng trên màn lớn.
  5. **Thiếu hover, con trỏ bàn tay, thanh cuộn:** Thẻ đợt quỹ chưa có trạng thái đang chọn; danh sách sổ thu chi dài chưa bật `Scrollbar`.
  6. **Thiếu phím `Esc` và `Enter`:** Chưa hỗ trợ `Esc` đóng sheet VietQR hoặc form ghi thu/chi quỹ họ.

---

### 21. Dòng họ — Khuyến học
- **Tệp nguồn:** `mobile/lib/features/scholarship/presentation/scholarship_screens.dart` (`ScholarshipView`)
- **Ảnh đối chiếu:** `21-dong-ho-khuyen-hoc-390x844.png`, `21-dong-ho-khuyen-hoc-820x1180.png`, `21-dong-ho-khuyen-hoc-1180x820.png`, `21-dong-ho-khuyen-hoc-1440x900.png`
- **Mức độ ảnh hưởng:** **Trung bình** (`390x844` cân đối; `1180` và `1440` bị kẹt vào cột `720px` với 2 nút hành động rất dài và chi tiết hồ sơ phải bật sheet che).
- **Mẫu Material 3 phù hợp:** Danh sách và chi tiết (`List-Detail`) hoặc Nội dung kèm khung phụ: cột trái là thẻ Đợt hiện tại + nút Nộp thành tích + danh sách Chờ duyệt & Các đợt trước; cột phải là Bảng vàng vinh danh & khung duyệt chi tiết hồ sơ/ảnh giấy khen.
- **Chi tiết 6 nhóm lỗi:**
  1. **Chỗ trống phí:** Tại `1440x900`, trống 50% hai bên cột `720px`; trong thẻ Đợt khuyến học, 4 chỉ số (`Đã duyệt`, `Chờ duyệt`, `Đã trao`, `Chờ trao`) tách làm 2 cột cách nhau khá thưa.
  2. **Chữ, thẻ hoặc nút kéo giãn:** Hai nút `Nộp thành tích` và `Ghi thẳng vào Bảng vàng` (`scholarship_screens.dart:160-174`) đặt `minimumSize: Size(double.infinity, 50)` nên giãn dài thành 2 thanh ngang `720px`.
  3. **Thao tác đẩy che danh sách:** Bấm vào hồ sơ chờ duyệt (`Nguyễn Minh An`) hoặc Bảng vàng hoặc Đợt trước mở bottom sheet / trang mới che danh sách.
  4. **Sheet hoặc hộp thoại sai cỡ:** 4 chỗ gọi `openFullScreenForm` (`scholarship_screens.dart:564, 701, 787, 907`) phóng hết 1440x900; dialog xem ảnh giấy khen `_showPhoto` (`scholarship_screens.dart:31`) chưa khống chế chiều cao/rộng hợp lý.
  5. **Thiếu hover, con trỏ bàn tay, thanh cuộn:** Ảnh đính kèm dùng `GestureDetector` (`scholarship_screens.dart:56, 736`) không có con trỏ bàn tay; thiếu `Scrollbar`.
  6. **Thiếu phím `Esc` và `Enter`:** Xem ảnh giấy khen hoặc form nộp thành tích thiếu `Esc` đóng nhanh.

---

### 22. Cài đặt
- **Tệp nguồn:** `mobile/lib/features/settings/presentation/settings_screen.dart` (`SettingsScreen`, `_tierTab`), `mobile/lib/features/settings/presentation/account_sync_section.dart` (`AccountSyncSection`), `mobile/lib/features/settings/presentation/clan_cloud_section.dart` (`ClanCloudSection`)
- **Ảnh đối chiếu:** `22-cai-dat-390x844.png`, `22-cai-dat-820x1180.png`, `22-cai-dat-1180x820.png`, `22-cai-dat-1440x900.png`
- **Mức độ ảnh hưởng:** **Nặng** (`390x844` gọn; ở `820`, `1180`, `1440` thanh tab `Ứng dụng | Cá nhân | Không gian` kéo giãn hết chiều ngang tách rời khỏi phần nội dung `720px` rất mất cân đối).
- **Mẫu Material 3 phù hợp:** Danh sách và chi tiết (`List-Detail`) hoặc Cài đặt 2 cột: cột danh mục bên trái `240–260px` (`Ứng dụng`, `Cá nhân`, `Không gian: Cá nhân / Gia đình / Dòng họ`) + khung nội dung bên phải `<= 720px`.
- **Chi tiết 6 nhóm lỗi:**
  1. **Chỗ trống phí:** Tại `1180x820` và `1440x900`, toàn bộ các thẻ cài đặt bị nén vào cột `720px` ở giữa, bỏ trống 720px hai bên, làm phần `Thông báo & Nhắc nhở`, `Sao lưu & Dữ liệu` bị đẩy tuốt xuống dưới phải cuộn rất dài.
  2. **Chữ, thẻ hoặc nút kéo giãn:** Rất rõ trên `22-cai-dat-1440x900.png`: thanh 3 tab `_tierTab` đặt ở `AppBar.bottom` (`settings_screen.dart:132-151`) kéo dài **1408px**, mỗi tab (`Ứng dụng`, `Cá nhân`, `Không gian`) rộng tới **468px** và trơ trọi chữ/icon ở giữa dải trắng, hoàn toàn lệch khỏi cột thẻ `720px` bên dưới! Công tắc gạt ở cuối các hàng cũng nằm cách chữ tới hơn 350px.
  3. **Thao tác đẩy che danh sách:** Từ Cài đặt mở thành viên, mở SOS/Thẻ khẩn cấp, quản trị ban/chi hoặc đăng nhập phải đẩy chồng thêm màn hình nữa.
  4. **Sheet hoặc hộp thoại sai cỡ:** 7 điểm gọi `openFullScreenForm` trong `settings_screen.dart` (dòng 1946, 2088, 2192, 2421, 2682, 2792, 2955) và `clan_cloud_section.dart:134` cùng các `showHubSelectSheet` (chọn chủ đề lễ hội, không gian mở đầu, tự khoá két) đều dùng sheet đáy hoặc trang toàn màn hình 1440x900.
  5. **Thiếu hover, con trỏ bàn tay, thanh cuộn:** `_tierTab` (`settings_screen.dart:168`) và 2 chỗ nữa (`settings_screen.dart:1409, 1850`) dùng `GestureDetector` không có `SystemMouseCursors.click` và không có phản hồi hover; thiếu `Scrollbar` cho trang cài đặt rất dài.
  6. **Thiếu phím `Esc` và `Enter`:** Nhấn `Esc` trên các form chỉnh sửa hồ sơ/tạo mã mời chưa đóng gọn, thiếu `Enter` xác nhận các hộp thoại một trường.

---

### 23. Form thêm/sửa thu chi (đại diện `openFullScreenForm`)
- **Tệp nguồn:** `mobile/lib/core/widgets/hub_components.dart` (`openFullScreenForm`, `_FullScreenFormScaffold`, `HubFormSection`), gọi từ `finances_screen.dart:311` (và hơn 30 form khác toàn app)
- **Ảnh đối chiếu:** `23-form-them-sua-390x844.png`, `23-form-them-sua-820x1180.png`, `23-form-them-sua-1180x820.png`, `23-form-them-sua-1440x900.png`
- **Mức độ ảnh hưởng:** **Nặng** (`390x844` chuẩn mực; `820`, `1180`, `1440` bị phình to phủ kín toàn bộ màn hình với các ô nhập dài 1376px).
- **Mẫu Material 3 phù hợp:** Hộp thoại nổi giữa màn (`Dialog` tối đa `560px` rộng, cao tối đa `88%`) trên cửa sổ `>= 600px`, giữ toàn màn hình trên điện thoại `< 600px`.
- **Chi tiết 6 nhóm lỗi:**
  1. **Chỗ trống phí:** Trên `1440x900`, toàn bộ nền phía sau biến mất nhường chỗ cho 2 thẻ form trắng rộng ngoác chỉ để nhập vài dòng ngắn (`Số tiền`, `Nội dung`, `Ngày`, `Ghi chú`), hơn 80% diện tích các ô nhập là khoảng trống thừa.
  2. **Chữ, thẻ hoặc nút kéo giãn:** `_FullScreenFormScaffold` (`hub_components.dart:1210-1302`) không hề dùng `hubPagePadding` hay `ConstrainedBox`! Vì vậy trên `1440x900`, thanh `Khoản chi | Khoản thu` rộng `1376px`, ô `Số tiền`, `Nội dung`, `Danh mục`, `Ai chi` dài `1376px`, dòng bật `Lưu vào Quỹ Chung Gia Đình` tách nút gạt cách chữ tới `1050px`, và nút `Lưu` xanh ngọc ở đáy kéo dài thành dải **1408px**!
  3. **Thao tác đẩy che danh sách:** Vì đẩy trang `fullscreenDialog: true`, người dùng không thể liếc nhìn số liệu danh sách Thu chi hay lịch phía dưới để đối chiếu khi đang nhập.
  4. **Sheet hoặc hộp thoại sai cỡ:** Chính bản thân `_FullScreenFormScaffold` là hộp thoại sai cỡ trên màn rộng; bên trong khi chọn `Danh mục` hoặc `Ai chi` lại mở tiếp bottom sheet đáy rộng cả màn hình.
  5. **Thiếu hover, con trỏ bàn tay, thanh cuộn:** Thẻ chọn trong form dùng `InkWell` nhưng không hiện `Scrollbar` khi form dài ở `1180x820`.
  6. **Thiếu phím `Esc` và `Enter`:** Chưa gán phím `Esc` gọi `_confirmLeave()` (hỏi `"Bỏ thay đổi?"` nếu `_hasChanges`) và chưa có `Ctrl+Enter` / `Enter` lưu nhanh khi nhập xong ô ngắn cuối cùng.

---

### 24. Sheet menu ba chấm (đại diện `showHubActionSheet` & bottom sheets)
- **Tệp nguồn:** `mobile/lib/core/widgets/hub_kit.dart` (`showHubActionSheet`), ảnh chụp tại `InboxHubScreen` (`inbox_hub_screen.dart`), liên quan cả `showHubDetailSheet` (`hub_detail_sheet.dart`) và `_HubSelectSheet` (`hub_select.dart`)
- **Ảnh đối chiếu:** `24-sheet-menu-ba-cham-390x844.png`, `24-sheet-menu-ba-cham-820x1180.png`, `24-sheet-menu-ba-cham-1180x820.png`, `24-sheet-menu-ba-cham-1440x900.png`
- **Mức độ ảnh hưởng:** **Trung bình** (`390x844` tự nhiên; ở `820`, `1180`, `1440` Material 3 tự giới hạn bề rộng `640px`, nhưng vẫn dính sát mép đáy màn hình theo kiểu vuốt điện thoại thay vì hộp thoại/menu nổi gọn).
- **Mẫu Material 3 phù hợp:** Hộp thoại/Menu nổi giữa màn hoặc neo gần vị trí bấm (`Dialog` bo 4 góc tối đa `400–420px`) trên cửa sổ `>= 600px`, bỏ tay nắm kéo `HubSheetHandle`.
- **Chi tiết 6 nhóm lỗi:**
  1. **Chỗ trống phí:** Tại `1440x900`, thanh menu chỉ có 2 dòng ngắn ("Nhắc lại sau 30 phút", "Ẩn thông báo") nhưng hộp rộng 640px làm khoảng trắng phía phải mỗi dòng rộng ~380px, đồng thời làm tối mờ toàn bộ màn hình `1440x900`.
  2. **Chữ, thẻ hoặc nút kéo giãn:** Bề rộng `640px` hơi quá bè cho danh sách lựa chọn đơn giản (nhất là trên `820`, `1180`, `1440`), vẫn giữ thanh kéo ngang `HubSheetHandle` vốn chỉ dùng cho thao tác vuốt ngón tay cái ở đáy màn hình điện thoại.
  3. **Thao tác đẩy che danh sách:** Không đẩy route, nhưng lớp phủ tối tràn toàn bộ màn hình và đặt menu ở sát đáy nên người dùng chuột phải di chuyển con trỏ từ giữa/trên màn hình xuống tận mép dưới `y = 850px`.
  4. **Sheet hoặc hộp thoại sai cỡ:** Dùng `showModalBottomSheet` dính đáy trên máy tính thay vì hộp thoại nổi căn giữa tối đa `400–420px`. Tình trạng tương tự xảy ra ở `showHubDetailSheet`, `showHubSheet` và `_HubSelectSheet`.
  5. **Thiếu hover, con trỏ bàn tay, thanh cuộn:** `ListTile` có hiệu ứng mực mặc định nhưng không có bàn phím mũi tên lên/xuống di chuyển giữa các mục menu.
  6. **Thiếu phím `Esc` và `Enter`:** `showModalBottomSheet` hỗ trợ `Esc` cơ bản qua Flutter modal barrier nhưng cần thống nhất cùng widget hộp thoại mới trên desktop (`Esc` đóng, `Enter` chọn mục đang focus).

---

### 25. Chế độ người cao tuổi
- **Tệp nguồn:** `mobile/lib/features/senior/presentation/senior_dashboard_screen.dart` (`SeniorDashboardScreen`), `mobile/lib/features/senior/presentation/emergency_card.dart` (`EmergencyCard`), `mobile/lib/features/senior/presentation/sos_screen.dart` (`SosScreen`), và vỏ ở `mobile/lib/main.dart:1177-1299`
- **Ảnh đối chiếu:** `25-nguoi-cao-tuoi-390x844.png`, `25-nguoi-cao-tuoi-820x1180.png`, `25-nguoi-cao-tuoi-1180x820.png`, `25-nguoi-cao-tuoi-1440x900.png`
- **Mức độ ảnh hưởng:** **Nhẹ** (đây là màn thích nghi TỐT NHẤT hiện tại vì dùng `hubPagePadding` 720px giữ đúng 1 cột tập trung, chữ không xuống dòng, nút SOS lớn dễ thấy; chỉ cần giữ nguyên nguyên tắc 1 cột, tinh chỉnh nhẹ khoảng trống & tương tác chuột/bàn phím).
- **Mẫu Material 3 phù hợp:** Cố ý giữ **1 cột tập trung duy nhất (`<= 720px`)** ở mọi cỡ cửa sổ, tuyệt đối không chia nhiều khung gây rối cho ông bà.
- **Chi tiết 6 nhóm lỗi:**
  1. **Chỗ trống phí:** Tại `1440x900`, hai bên để trống 360px mỗi phía, phần này là **chấp nhận được / có chủ đích** cho Chế độ người cao tuổi để mắt không phải đảo ngang rộng. Chỉ cần giữ lề thoải mái, không kéo giãn thẻ SOS.
  2. **Chữ, thẻ hoặc nút kéo giãn:** Nhờ `hubPagePadding` (`senior_dashboard_screen.dart:299`) và `_oneLine` / `hubButtonLabel`, ở cả `820`, `1180` và `1440`, các nút trả lời nhanh (`Đã đọc, cảm ơn con nhiều`, `Đã uống thuốc đầy đủ rồi`...) xếp thành 2 cột gọn trong thẻ và giữ nguyên 1 dòng không xuống dòng. AppBar phía trên (`main.dart:1180`) giãn hết 1440px làm tiêu đề "Sổ tay gia đình" và nút đen "Về giao diện thường" cách xa nhau ~1100px.
  3. **Thao tác đẩy che danh sách:** Bấm SOS mở `SosScreen` toàn màn (phù hợp tính chất khẩn cấp), bấm mở Sổ vàng hoặc Thẻ khẩn cấp đẩy màn / dialog.
  4. **Sheet hoặc hộp thoại sai cỡ:** Dialog xác nhận "Về giao diện thường?" (`main.dart:1218`) là `AlertDialog` gọn, nhưng một số sheet/form phụ bên trong (`senior_dashboard_screen.dart:73, 143`) vẫn mở bottom sheet đáy hoặc `openFullScreenForm` tràn màn.
  5. **Thiếu hover, con trỏ bàn tay, thanh cuộn:** Thẻ `EmergencyCard` (`emergency_card.dart:209`) dùng `GestureDetector` không đổi con trỏ; danh sách cuộn trên màn lớn chưa bật `Scrollbar`.
  6. **Thiếu phím `Esc` và `Enter`:** Dialog Sổ vàng (`senior_dashboard_screen.dart:251`) và sheet nhắc thuốc/thư cần hỗ trợ `Esc` đóng dễ dàng.

---

## 4. Bảng tổng hợp mức độ nặng nhẹ & thứ tự ưu tiên

| STT | Màn hình | Ảnh hiện trạng | Mức độ | Mẫu bố cục đích (M3) | Ưu tiên xử lý |
|---|---|---|---|---|---|
| 01 | Màn chào | `01-man-chao-*.png` | **Nặng** | Khung giữa `<= 560px` | Đợt 2 |
| 02 | Hôm nay | `02-hom-nay-*.png` | **Nặng** | Lưới 2–3 cột (`Feed`) | Đợt 2 |
| 03 | Lịch | `03-lich-*.png` | **Nặng** | 2 khung (`Supporting Pane`) | Đợt 4 |
| 04 | Sổ tay | `04-so-tay-*.png` | **Nặng** | 2 khung (`List-Detail`) | Đợt 3 |
| 05 | Sổ tay — Việc nhà | `05-so-tay-viec-nha-*.png` | **Nặng** | 2 khung (`List-Detail`) | Đợt 3 |
| 06 | Sổ tay — Kế hoạch | `06-so-tay-ke-hoach-*.png` | **Nặng** | 2 khung (`List-Detail`) | Đợt 3 |
| 07 | Sổ tay — Sức khoẻ | `07-so-tay-suc-khoe-*.png` | **Trung bình** | 2 khung / Lưới 2 cột | Đợt 3 |
| 08 | Sổ tay — Bếp & Đi chợ | `08-so-tay-bep-di-cho-*.png` | **Trung bình** | 2 khung (`Supporting Pane`) | Đợt 3 |
| 09 | Sổ tay — Xe cộ | `09-so-tay-xe-co-*.png` | **Nặng** | 2 khung (`List-Detail`) | Đợt 3 |
| 10 | Sổ tay — Học tập | `10-so-tay-hoc-tap-*.png` | **Trung bình** | Lưới 2 cột / `List-Detail` | Đợt 3 |
| 11 | Sổ tay — Nếp nhà | `11-so-tay-nep-nha-*.png` | **Nặng** | 2 khung (`List-Detail`) | Đợt 3 |
| 12 | Thu chi | `12-thu-chi-*.png` | **Nặng** | 2 khung (`List-Detail`) | Đợt 3 |
| 13 | Két giấy tờ | `13-ket-*.png` | **Trung bình** | `List-Detail` (native) / Chặn Web | Đợt 3 |
| 14 | Hộp thư thông báo | `14-hop-thu-*.png` | **Nặng** | 2 khung (`List-Detail`) | Đợt 3 |
| 15 | Tin nhắn danh sách | `15-tin-nhan-danh-sach-*.png` | **Nặng** | Cột trái của `List-Detail` | Đợt 3 |
| 16 | Cuộc trò chuyện | `16-tin-nhan-cuoc-tro-chuyen-*.png` | **Nặng** | Cột phải của `List-Detail` | Đợt 3 |
| 17 | Gia đình (Tab 4) | `17-gia-dinh-*.png` | **Nặng** | 2 khung (`List-Detail`) | Đợt 3 |
| 18 | Hồ sơ thành viên | `18-ho-so-thanh-vien-*.png` | **Nặng** | Cột phải của `List-Detail` | Đợt 3 |
| 19 | Gia phả cây | `19-gia-pha-cay-*.png` | **Trung bình** | Cây toàn khung + bảng phải | Đợt 4 |
| 20 | Dòng họ — Quỹ họ | `20-dong-ho-quy-ho-*.png` | **Nặng** | 2 khung (`List-Detail`) | Đợt 3 |
| 21 | Dòng họ — Khuyến học | `21-dong-ho-khuyen-hoc-*.png` | **Trung bình** | 2 khung (`List-Detail`) | Đợt 3 |
| 22 | Cài đặt | `22-cai-dat-*.png` | **Nặng** | Danh mục trái + nội dung phải | Đợt 5 |
| 23 | Form thêm/sửa | `23-form-them-sua-*.png` | **Nặng** | Hộp thoại giữa `<= 560px` | Đợt 5 |
| 24 | Sheet menu ba chấm | `24-sheet-menu-ba-cham-*.png` | **Trung bình** | Hộp thoại/menu nổi `<= 420px` | Đợt 5 |
| 25 | Chế độ người cao tuổi | `25-nguoi-cao-tuoi-*.png` | **Nhẹ** | Giữ nguyên 1 cột `<= 720px` | Đợt 5 |

**Thứ tự ưu tiên triển khai Giai đoạn 2:**
1. **Ưu tiên 1 (Đợt 1):** Xây hạ tầng thích ứng chuẩn 4 mức Material 3 (`HubWindowClass`), vá lỗi tính trừ rail của `hubPagePadding`, và nâng cấp vỏ điều hướng `main.dart` (cả 3 cỡ: đáy / rail vừa / rail mở rộng chứa chọn không gian, Hộp thư, Cài đặt).
2. **Ưu tiên 2 (Đợt 2):** Xử lý hai màn cửa ngõ đầu tiên là **Màn chào** (`<= 560px`) và **Hôm nay** (lưới 2–3 cột).
3. **Ưu tiên 3 (Đợt 3):** Đồng loạt chuyển nhóm màn **Danh sách - Chi tiết** (`Sổ tay` + các mô-đun con, `Thu chi`, `Két`, `Hộp thư & Tin nhắn`, `Gia đình & Hồ sơ`, `Quỹ họ`, `Khuyến học`) để chấm dứt kéo giãn `1408px` và cảnh đẩy màn che danh sách.
4. **Ưu tiên 4 (Đợt 4):** Chuyển **Lịch** và **Gia phả** sang mẫu Nội dung kèm khung phụ bên phải.
5. **Ưu tiên 5 (Đợt 5):** Chuẩn hoá toàn bộ **Cài đặt**, **Form/Sheet/ActionSheet**, **Chế độ người cao tuổi** (giữ 1 cột), cùng hệ thống **Chuột, Thanh cuộn, Phím `Esc` & `Enter`** toàn ứng dụng.
6. **Ưu tiên 6 (Đợt 6):** Chụp lại bộ 100 ảnh đối chứng 4 cỡ, bổ sung test hồi quy giữ nguyên điện thoại `390px` và Senior mode `textScale: 1.6`, gộp nhánh và build bản phát hành.
