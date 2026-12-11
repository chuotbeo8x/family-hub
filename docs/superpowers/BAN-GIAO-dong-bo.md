# Bàn giao: đồng bộ Firebase (cập nhật 2026-12-07)

Tài liệu này dành cho phiên làm việc tiếp theo, để làm tiếp từ đúng chỗ dừng mà không cần lịch sử trò chuyện.

## 1. Tình trạng

| Phần | Kế hoạch | Tình trạng |
|---|---|---|
| Phần 1: đồng bộ gia đình | `docs/superpowers/plans/2026-12-04-dong-bo-firebase.md` | Xong, đã kiểm tra tổng, đã build bản thử |
| Phần 1.5: vá sau kiểm tra | `docs/superpowers/plans/2026-12-04-dong-bo-1-5.md` | **Xong** (đã merge `main`) |
| Tài khoản & Hồ sơ | `docs/superpowers/plans/2026-12-05-tai-khoan-ho-so.md` | **Xong** (669 test Flutter, đã merge `main`) |
| Phần 2: Dòng họ | `docs/superpowers/plans/2026-12-04-dong-bo-dong-ho.md` | **Xong** (795 test Flutter + 81 test luật Firestore, không thêm cảnh báo mới; commit `04bcfb3`) |
| Phần 3: Thông báo đẩy | `docs/superpowers/plans/2026-12-06-thong-bao-day.md` | **Xong** (842 test Flutter + 79 test luật Firestore + 35 test Cloud Functions; đã merge `main` tại `ed97ef5`) |
| Phần 4: Ảnh, web, Két | `docs/superpowers/plans/2026-12-06-anh-web-ket.md` | **Xong** (950 test Flutter + 95 test luật Firestore & Storage + 38 test Cloud Functions + build Web thành công; đã merge `main` tại `352b54a`) |
| Vá sau Phần 4: Chặn quản trị cuối rời & xoá nhà/họ | Nhánh `claude/roi-nha-quan-tri` | **Xong** (972 test Flutter + 60 test Cloud Functions + 95 test Firebase rules + build Web thành công; code tại `2c80dd1`, đã merge `main` tại `f731b8b`) |
| Cập nhật 34 tỉnh/thành, bỏ cấp huyện & Hosting/Web thật | Nhánh `claude/tinh-thanh-34` | **Xong** (997 test Flutter + 60 test Cloud Functions + 95 test Firebase rules + build Web thành công; đã merge `main` tại `b8adc41`) |
| Bố cục màn rộng (máy tính bảng & máy tính) | `docs/superpowers/plans/2026-12-06-bo-cuc-man-rong.md` | **Xong trên nhánh `claude/bo-cuc-man-rong`** (chưa tự gộp `main`, chờ người dùng duyệt; 1121 test Flutter, 0 cảnh báo analyze mới, 25/25 ảnh 390px lệch 0/329160 px, kèm 100 ảnh sau nâng cấp, đã sửa L-007 và L-008) |

Các commit của phần 1.5 (nhánh `claude/wonderful-sagan-es6zcz`, đã merge vào `main`):

| Bước | Nội dung | Commit |
|---|---|---|
| 1 | Đặt và huỷ nhắc giờ theo dữ liệu từ máy khác; mã nhắc thuốc ngẫu nhiên | 9f7e4d0 |
| 2 | Người vào nhà hiện trong danh sách thành viên (`cm_<uid>`); máy không được gửi thì lấy bản server khi mở lại | e9f9e60, fbad9bf |
| 3a | Quỹ họ và khuyến học không còn gửi vào `families/` (`retiredFromFamily`) | c2106d1 |
| 3 | Hồ sơ người trong gia đình (`persons`, chỉ thêm/sửa) và ngân sách gia đình (`familySubKey`) | 20f5e2f, 046aba4 |
| 4 | Mở app lúc mất mạng vẫn gửi được, nhờ shadow đã lưu | 8402794 |

Số test lúc dừng: 565, tất cả đều qua.

### Ba lựa chọn người dùng đã chốt cho Dòng họ
1. Quản trị và biên tập chi được tạo mã mời. Có mã là vào luôn, không chờ duyệt.
2. Người trong nhà không tự vào họ theo nhau. Mỗi người tự nhập mã.
3. Chỉ gửi lên phía của họ đó. Họ nội gửi bên nội, bản thân và vợ/chồng. Họ ngoại thì ngược lại.

Kế hoạch Dòng họ đã viết theo đúng ba lựa chọn này. Phần sửa kế hoạch (Task 1 thu gọn về bật phạm vi `clan` + `spaceSubKey` và ghi "Đã chốt" mục "Cần bạn quyết định") đã hoàn tất triển khai cùng toàn bộ Phần 2 Dòng họ (commit `04bcfb3`).

### Kết quả Phần 3 (Tasks 1–10 trên `claude/thong-bao-day`, commit `47ba7f9`)
- Dựng `firebase/functions` (Node 22, TypeScript, vùng `asia-southeast1`) + thư viện lịch âm `lunar.ts` (Hồ Ngọc Đức GMT+7, quy đổi an toàn ngày thiếu/tháng nhuận).
- Khoá `directMessages` lọc theo `participantIds` (`QueryFilter` + luật Firestore) + tự chuyển an toàn DM cũ từ `familyMessages` sang `directMessages` + mở luật `users/{uid}/devices/{deviceId}`, `sosAlerts`, khoá `sentReminders`.
- Chuyển kiểm tra mã mời sang callable `redeemFamilyInvite` / `redeemClanInvite` / `redeemSeniorInvite` + xử lý lỗi offline/chưa deploy không treo spinner và không tạo nhà/họ ngầm.
- Mở lại `"Máy của ông bà"` dùng Custom Token (`signInWithCustomToken`, gắn `senior_<familyId>_<id>`, hỗ trợ `targetPersonId`).
- Đăng ký/xoá FCM token theo máy tại `users/{uid}/devices/{deviceId}` (xoá trước khi đăng xuất, Dùng thử không gửi token) + tách xin quyền thông báo ra khỏi lúc mở app.
- SOS tức thì qua `families/{fid}/sosAlerts/{id}` + `onSosAlertCreated` (bỏ qua Giờ yên tĩnh và công tắc thông báo) + màn `IncomingSosAlertScreen`.
- Triggers sự kiện 9 kênh (`onFamilyMessageCreated`, `onDirectMessageCreated`, `onClanMessageCreated`, `onEventInvitationCreated`, `onTaskWritten`, `onFamilyMemberJoined`, `onClanMemberJoined`) + mặc định ẩn nội dung DM trên màn khoá.
- Nhắc giỗ âm lịch & hạn xe (30/7/1 ngày) lúc `07:30` giờ Việt Nam với `sentReminders` chống trùng + nhắc hạn giấy tờ Két cục bộ dải `1.2B`.
- Deep link mở đúng màn hình cho 9 loại thông báo (`NotificationDeepLinkRouter`) + Cài đặt bật/tắt từng loại với SOS luôn bật.
- **Kiểm thử sau commit `47ba7f9`:** Flutter `842 tests passed` (`All tests passed!`), `flutter analyze lib` có `0` cảnh báo/lỗi mới (chỉ giữ 63 baseline info sẵn có), Firestore rules `3 files, 79 tests passed`, và Cloud Functions `5 files, 35 tests passed`.

### Kết quả Phần 4 (Tasks 1–9 trên `claude/anh-web-ket`, hoàn tất code tại `8272915`)
- **Chốt thiết kế (Lựa chọn A cho 4 mục + bảo vệ nâng cấp Két):**
  1. Ẩn Két trên bản Web, hiện thẻ báo rõ *"Két giấy tờ chỉ mở trên điện thoại để bảo vệ an toàn"*.
  2. Dùng Mật khẩu Két riêng (>= 8 ký tự, độc lập mật khẩu Google) kèm **Mã dự phòng 24 ký tự / mã QR** để in hoặc chép cất giữ.
  3. Chỉ đồng bộ Két riêng theo tài khoản (`users/{uid}/vault*`), tuyệt đối không lên `families/` hay `clans/`.
  4. Đổi ảnh đại diện Hồ sơ cá nhân tự đồng bộ trong Gia đình (`families/{fid}/media/avatars/...`) và tự sao chép sang bản riêng `portraitPath` trên cây Dòng họ (`clans/{cid}/media/genealogy/...`) khi đã nối tài khoản (giữ monogram khi chưa có ảnh, chặn `senior` tự sửa avatar).
  5. Nâng cấp Két v1 → v2 xác minh đọc giải mã được tệp v2 thành công trước khi xoá tệp v1 để chống mất dữ liệu khi tắt app giữa chừng.
- **Ảnh Cloud Storage (`CloudMediaService`, `MediaCompressService`, `MediaUploadQueue`, `MediaLocalCache`, `HubRemoteImage`, `firebase/storage.rules`, `media_cleanup.ts`):** nén chuẩn JPEG (`1600px` chung, `512px` avatar, `80%`), xếp hàng tải lên khi mất mạng với ref `'storage:...'` ấn định sẵn từ lúc tạo, thay toàn bộ `Image.file` trên các màn ảnh bằng `HubRemoteImage`, tách đường dẫn độc lập khi duyệt khuyến học (`aw_...`) hoặc nộp từ học tập, luật Storage đối chiếu Firestore (cấm xoá `clans/{cid}/media/fund/...`), và Cloud Function `media_cleanup` dọn ảnh mồ côi sau cửa sổ Hoàn tác (bỏ qua `fundEntries`).
- **Đồng bộ Két E2EE (`VaultCryptoV2`, `VaultKeyStorage`, `VaultFileStore`, `CloudVaultSyncService`, `vault_sync_sheets.dart`):** `PBKDF2-HMAC-SHA256` (`210.000` vòng) + `DEK` 256-bit ngẫu nhiên + `AES-256-GCM` bọc cả siêu dữ liệu lẫn tệp trang `.enc`; giữ `DEK` trong `flutter_secure_storage`, khoá cứng `users/{uid}/vault*` trong `firestore.rules` và `storage.rules` chỉ cho chính chủ `uid`, chống ghi đè `keyBundle`, mở Két máy thứ hai qua Mật khẩu Két hoặc Mã dự phòng 24 ký tự, sửa quyền nút `"Mở két khẩn cấp"` và dọn tệp tạm chia sẻ qua `PlatformFileShare`.
- **Bản Web & Firebase Hosting (`IndexedDbKeyValueStore`, `NoopLocalAlarmService`, `PlatformFileShare`, `PlatformCapabilities`, `mobile/web/`, `firebase/firebase.json`):** tách sạch `dart:io`, `HttpClient`, `sqflite`, `path_provider`, `flutter_local_notifications`, `timezone`, `flutter_secure_storage`, `Image.file` và `Platform.is*` qua conditional import; chạy Web qua IndexedDB + Firebase Hosting SPA (`mobile/lib/firebase_options.dart` tự fallback cục bộ khi chưa cấu hình Web), ẩn Két/chuông cục bộ/vân tay trên Web và chuyển SOS sang Thẻ khẩn cấp kèm lời nhắc gọi bằng điện thoại.
- **Kiểm thử sau commit `8272915`:** Flutter `950 tests passed` (`All tests passed!`), `flutter analyze lib` có `0` cảnh báo/lỗi mới (giữ 64 baseline info sẵn có), Firebase rules `4 files, 95 tests passed` (Firestore + Storage trên emulator), Cloud Functions `6 files, 38 tests passed`, và `flutter build web --release` thành công.

### Kết quả Vá chặn quản trị cuối rời nhà/họ (nhánh `claude/roi-nha-quan-tri`, code tại `2c80dd1`)
- Luật Firestore (`firebase/firestore.rules`): khoá tự xoá `members/{uid}` qua client và khoá admin tự hạ quyền mình ở cả Gia đình lẫn Dòng họ.
- 4 Cloud Functions callable (`firebase/functions/src/membership.ts`, vùng `asia-southeast1`): `leaveFamily`, `deleteFamily`, `leaveClan`, `deleteClan` — chặn quản trị duy nhất rời khi còn người khác (`failed-precondition`, `'Hãy chọn người quản lý thay bạn trước khi rời.'`), hỗ trợ chọn và trao quyền người quản lý thay trước khi rời trong giao dịch nguyên tử, và cho phép quản trị duy nhất còn một mình xoá vĩnh viễn nhà/họ (gồm subcollections, mã mời, ảnh Storage) giữ nguyên không gian kia.
- Flutter (`SpaceMembershipClient`, `SyncEngine.membersListenable`, `space_leave_dialogs.dart`, `account_sync_section.dart`, `clan_cloud_section.dart`): nút viền đỏ `'Rời nhà'`/`'Rời dòng họ'` vs `'Xoá nhà'`/`'Xoá họ'` theo server, mở picker chung `'Chọn người quản lý nhà thay bạn'` / `'Chọn người quản lý họ thay bạn'`, hỏi lại 2 bước và gõ tên xác nhận chuẩn hoá NFC để xoá.
- **Kiểm thử sau commit `2c80dd1`:** Flutter `972 tests passed` (`All tests passed!`), `flutter analyze lib` có `0` cảnh báo/lỗi mới, Cloud Functions `7 files, 60 tests passed`, Firebase rules `4 files, 95 tests passed`, và `flutter build web --release` thành công.

### Kết quả 34 tỉnh/thành, bỏ cấp huyện & deploy Web (nhánh `claude/tinh-thanh-34`)
- **Danh mục 34 tỉnh/thành theo Nghị quyết 202/2025/QH15 & 60-NQ/TW (`VietnamLocationCatalog`):** 34 đơn vị theo 4 vùng (Miền Bắc 15, Miền Trung 8, Tây Nguyên 3, Miền Nam 8) với toạ độ 7 trung tâm chính trị - hành chính mới (`Lào Cai`, `Bắc Ninh`, `Quảng Trị`, `Gia Lai`, `Tây Ninh`, `Đồng Tháp`, `An Giang`) cho khoảng cách CareEngine và thời tiết Open-Meteo; ánh xạ đầy đủ 63 tỉnh cũ + biến thể/không dấu/NFD sang 34 tỉnh mới (`resolveCurrentProvinceName`, `migrateProvinceName`, `findByText`, `matchedFormerProvince` chuẩn hoá dấu câu và ranh giới từ).
- **Bộ chọn hai chế độ (`HubProvincePicker`, `HubSelectSheet`):**
  - Chế độ thường (hồ sơ cá nhân, thành viên, onboarding): chỉ liệt kê 34 tỉnh mới, tự chuẩn hoá giá trị cũ sang tỉnh mới và gợi ý `"Tỉnh mới (gồm Tỉnh cũ)"` khi tìm tỉnh cũ;
  - Chế độ gia phả (`includeLegacyProvinces: true, allowCustomText: true` ở `GenealogyDualView`): giữ nhóm `"Tỉnh cũ (trước 7/2025)"`, cho phép giữ nguyên tên tỉnh lịch sử và nhập tay địa danh tự do (`"Dùng \"...\""`); đồng thời gia cố nút `clearLabel` dài trong `_HubSelectSheet` (`ConstrainedBox` maxWidth 45% + `FittedBox` scaleDown) để giữ 1 dòng, không tràn ở Chế độ Người cao tuổi (`390x844`, `textScale: 1.6`).
- **Di trú 1 lần, bảo vệ gia phả & đồng bộ server (`migrateLegacyProvinces`, `SyncEngine`, `app_state.dart`):** di trú 1 lần khi mở app (`migration_provinces34_v1`, bỏ qua kho Dùng thử `family_hub_demo`) và sau pull đầu tiên ở `SyncEngine` (`migration_provinces34_sync_<scope>_<spaceId>`) để cập nhật hồ sơ cá nhân, `persons`, `spaceSettings.members`, `_hereProvince`, cache thời tiết và đẩy lên server; giữ nguyên 100% dữ liệu lịch sử gia phả (`genealogy.members` / `clanPersons`, `clanHometown`, `birthPlace`, `burialPlace`) qua `_shouldPreserveGenealogyProvince` cùng các luồng `updateUserProfile` (kể cả `isClanCloudBound` ở `linkedGm`), `syncPersonFields`, `_rebuildPersonRegistry` và `applyRemoteJson`.
- **Bỏ cấp huyện & chỉnh dữ liệu mẫu:** bỏ cấp huyện khỏi gợi ý địa chỉ nhà 115, quê quán Nhà thờ tổ (`SettingsScreen`), `SpaceSettings.createSampleDefaults()` (`Xã Đông Sơn, Hà Nội`, `Hải Phòng`), `GenealogyState` (`m4` → `Hải Phòng`, `m1..m3` giữ `Hải Dương` lịch sử), `demo_extras` và đổi `hsg_huyen` thành `"Học sinh giỏi cấp xã / phường"`.
- **Hosting & cấu hình Web thật (`firebase/firebase.json`, `mobile/lib/firebase_options.dart`, `firebase/deploy-web.sh`, `firebase/deploy-web.ps1`):** đổi `hosting.public` thành `"web-build"` (đã thêm `firebase/web-build/` vào `.gitignore`), điền sẵn cấu hình Web công khai thật của `gia-ky` vào `mobile/lib/firebase_options.dart` (`hasRealWebConfig == true`, vẫn hỗ trợ `--dart-define`), và thêm script deploy một lệnh `./firebase/deploy-web.sh` / `.\firebase\deploy-web.ps1`.
- **Kiểm thử sau khi hoàn tất nhánh `claude/tinh-thanh-34`:** Flutter `997 tests passed` (`All tests passed!`), `flutter analyze lib` có `0` cảnh báo/lỗi mới (giữ 65 baseline info sẵn có), Cloud Functions `7 files, 60 tests passed`, Firebase rules `4 files, 95 tests passed`, và `flutter build web --release` thành công.

### Kết quả Bố cục màn rộng — Máy tính bảng & Máy tính (nhánh claude/bo-cuc-man-rong)
- **Giai đoạn 1 — Khảo sát & bộ ảnh gốc (`docs/ui-audit/2026-12-06-man-rong/DANH-GIA.md`):** chụp đủ 100 ảnh gốc (25 màn hình × 4 cỡ cửa sổ `390x844`, `820x1180`, `1180x820`, `1440x900`) qua `wide_layout_screenshots_test.dart`, chỉ rõ 6 điểm nghẽn hệ thống (vỏ điều hướng cứng 96px tách rời `AppBar`, lỗi `hubPagePadding` bóp lệch còn `624px`, thanh/nút kéo giãn `1408px`, đẩy route che danh sách, form/sheet tràn màn và thiếu tương tác chuột/bàn phím).
- **Giai đoạn 2 — Hạ tầng thích ứng 4 mức Material 3 (Đợt 1, tách từ `main` tại `b8adc41`):**
  - Thêm 4 mức `HubWindowClass` (`compact < 600`, `medium 600–839`, `expanded 840–1199`, `large >= 1200`) và bộ hằng số `HubBreakpoints` (`medium = 600`, `expanded = 840`, `large = 1200`, `maxFormWidth = 560`, `maxWideContentWidth = 1160`, `compactRailWidth = 96`, `expandedSidebarWidth = 220`, `largeSidebarWidth = 240`, cùng `HubSpacing.maxContentWidth = 720`).
  - Xây `mobile/lib/core/widgets/hub_adaptive.dart` gồm `HubWindowContext`, `HubAdaptiveScaffold` (chỉ nhận slot khung và bọc `HubLayoutScope` cho phần thân), `HubLayoutScope` (`availableWidth`), `HubContentFrame`, `HubListDetail`, `showHubAdaptiveSheet`, `HubClickable` và `HubEscShortcut`; sửa `hubPagePadding` và `HubPage` đọc đúng bề rộng vùng chứa bên cạnh thanh điều hướng dọc (bỏ lỗi bóp lệch `624px`).
  - Tách đồng hồ test dùng chung `hubNow()` / `hubNowOverride` (`mobile/lib/core/utils/hub_clock.dart`) để cố định giờ `07:30` khi chụp và đối chứng ảnh.
- **Vỏ điều hướng 4 mức, Màn chào & Hôm nay (Đợt 1–2):**
  - `_FamilyHubShell` (`main.dart`): giữ nguyên `_RefinedBottomDock` ở đáy tại `compact (< 600)`, giữ thanh dọc `96px` chữ `13px` + `AppBar` ở `medium (600–839)`, chuyển sang `_WideNavigationSidebar` (`220px` ở `expanded`, `240px` ở `large`, gom bộ chọn không gian, 4 tab chính, Hộp thư kèm badge, Cài đặt, nút `SOS` và Riêng tư) và ẩn `AppBar` rỗng kéo dài.
  - `OnboardingScreen` & `SignInScreen`: căn giữa theo `HubBreakpoints.maxFormWidth` (`<= 560px`).
  - `TodayScreen`: từ `>= 840px` chuyển sang lưới 2 cột (trái: thẻ chào, Cần làm ngay, Việc hôm nay, Nhịp cầu yêu thương dạng lưới 2 thẻ ngang; phải: Uống thuốc/Giỗ, Nhắc uống thuốc, Lời mời, Lịch hôm nay, Bếp nhà, Tiện ích), thêm nhãn `"Lọc hôm nay:"` cho bộ lọc chip để phân biệt rõ với không gian đang mở trên thanh bên trái, và thống nhất nút `'Đã uống'` sang màu chính xanh ngọc ở mọi cỡ màn.
- **Nâng cấp 2 khung / 3 khung / khung phụ từ `>= 840px` (Đợt 3a–4):**
  - **Sổ tay (7 mô-đun con và Gia dụng):** `NotebookHubScreen`, `TasksModuleView`, `PlansModuleView`, `HealthView`, `MealPlanView`/`ShoppingListView`, `VehiclesView`, `EducationView`, `HeritageModuleView` và `AppliancesView` dùng `HubListDetail` 2 khung song song (giữ đẩy trang khi `< 840px`).
  - **Thu chi & Két:** `FinancesScreen` đưa thanh ghi nhanh vào cột trái thay cho `bottomNavigationBar` kéo giãn và chia 2 khung tóm tắt + danh sách & chi tiết; `VaultScreen` chia 2 khung danh sách giấy tờ + khung xem thông tin và ảnh đã giải mã trên bản cài đặt, **giữ nguyên ẩn Két trên bản Web** theo Lựa chọn A.
  - **Hộp thư & Tin nhắn:** `InboxHubScreen` căn `HubSegmentedBar` đúng khung nội dung và chia 2 khung từ `>= 840px`; `ConversationListView` + `ConversationBody`/`ThreadBody` đặt danh sách kênh cạnh khung chat (thẻ tin và `MessageComposer` giới hạn `<= 780px`), và mở **3 khung** (`Danh sách | Cuộc trò chuyện | Chuỗi trả lời` `380px`) từ `>= 1200px` (`large`).
  - **Gia đình, Hồ sơ thành viên, Quỹ họ & Khuyến học:** `SpaceHubScreen` ghép danh sách thành viên + thẻ Gia phả trái với `MemberProfileBody` phải (`MemberProfileScreen` độc lập giới hạn `<= 760px`); `ClanFundScreen` và `ScholarshipView` chuyển sang bố cục 2 khung từ `>= 840px`.
  - **Lịch & Gia phả (khung phụ):** `CalendarScreen` đặt bảng tuần/tháng trái song song với danh sách Quá hạn + Lịch ngày + chi tiết mục chọn (`UnifiedCalendarItemDetailBody`) bên phải; `GenealogyDualView` (`PatrilinealTreeWidget`, `EgoNetworkGraphWidget`) thu gọn thanh chế độ (`<= 360px`) và ô tìm tên (`<= 320px`), thêm nút thu phóng/đặt giữa cho chuột và mở khung chi tiết người `360px` / `380px` bên phải từ `>= 840px`.
- **Cài đặt, Form/Sheet 3 ngưỡng, Tương tác máy tính & Ràng buộc an toàn (Đợt 5):**
  - `SettingsScreen`: từ `>= 840px` bỏ thanh tab kéo giãn ở `AppBar.bottom`, dùng 2 cột với danh mục trái `240px` (`Ứng dụng`, `Cá nhân`, `Không gian`) + nội dung phải `<= 720px`; ở `medium (600–839px)` căn giữa thanh tab khớp `720px`.
  - Chuẩn hoá 3 ngưỡng Form/Sheet/Bộ chọn (`openFullScreenForm`, `showHubAdaptiveSheet`, `showHubSheet`, `showHubActionSheet`, `showHubDetailSheet`, `showHubSelectSheet`, bộ chọn ngày/âm lịch/thành viên): `< 600px` giữ đẩy trang toàn màn và bottom sheet có `HubSheetHandle`; `600–839px` giữ đẩy trang gói khung giữa `<= 560px` và bottom sheet `<= 560px` có `HubSheetHandle`; `>= 840px` chuyển sang `Dialog` bo góc nổi giữa màn (`<= 560px` cho form/`showHubSheet` giữ `CloseButton` + cảnh báo `"Bỏ thay đổi?"`, `<= 420px` cho menu `"⋮"`, `<= 480–520px` cho detail/select/picker, không dùng `AlertDialog`, bỏ `HubSheetHandle`).
  - Tương tác máy tính: `_HubDesktopScrollBehavior` bật `Scrollbar` thanh mảnh và kéo chuột trên desktop/Web; `HubClickable` hỗ trợ con trỏ bàn tay và hover; `HubEscShortcut` đóng panel/dialog/sheet (nhường bộ gõ IME khi đang gõ dấu); `MessageComposer` bắt `Enter` gửi tin và `Shift+Enter` xuống dòng (chặn lặp sự kiện và an toàn IME tiếng Việt).
  - Giữ nguyên **Chế độ Người cao tuổi (`SeniorDashboardScreen`) 1 cột duy nhất `<= 720px`** ở mọi cỡ màn với chữ nút giữ 1 dòng ở `textScale: 1.6`.
- **Kiểm thử & bộ ảnh đối chứng (Đợt 6, tính đến commit `ace113f`):**
  - Flutter: **`1110 tests passed`** (`All tests passed!`, đã gồm `phone_regression_390_test.dart` 4 test và bộ test màn rộng Đợt 1–6); `flutter analyze --no-fatal-infos lib` có **`0` cảnh báo/lỗi mới** (giữ nguyên `65` baseline info sẵn có).
  - Đối chiếu điểm ảnh `COMPARE_390=true`: **25/25 màn `390x844` đạt `0/329160 px` (`0.0000%`)** (riêng nút `'Đã uống'` ở màn 02 đã cập nhật ảnh đối chứng theo yêu cầu giữ đổi màu xanh ngọc ở mọi cỡ).
  - Lưu đủ **100 ảnh đối chứng sau nâng cấp** (25 màn × 4 cỡ) tại `docs/ui-audit/2026-12-06-man-rong/sau-nang-cap/`, giữ nguyên toàn bộ 100 ảnh gốc Giai đoạn 1. Cloud Functions (`7 files, 60 tests passed`) và Firebase rules (`4 files, 95 tests passed`) giữ nguyên từ `b8adc41`.
- **Sửa sau duyệt L-007 và L-008:**
  - L-007 (Thu chi & Vay nợ trên máy tính): thêm `HubLedgerLayout` (thanh trên cùng có tháng, số Thu/Chi/Còn lại và nút chính; cột giữa là danh sách; khung phải `360px`, hoặc `320px` khi vùng chứa hẹp hơn `1000px`, chỉ hiện khi vùng chứa từ `700px`). Ghi nhanh một hàng, Tab/Enter, ghi theo đúng sổ đích; khi cột giữa hẹp hơn `560px` (Thu chi trong Sổ tay 1440) ô Ngày và nút Ghi xuống dòng riêng để Danh mục, Ai chi không bị cắt chữ.
  - L-008 (Lịch & Gia phả): thanh `Lọc lịch:` dùng chung `HubWideSpaceFilterBar` kiểu chip như `Lọc hôm nay:`; thẻ cây gia phả màn rộng `244px` (chữ to `272px`), thẻ vòng ngoài Mạng lưới 360 `176px` (chữ to `188px`), hiện tooltip tên đầy đủ khi rê chuột. Điện thoại giữ nguyên `192/216px` và `116px`.
  - Kết quả cuối: **`1121` test Flutter** qua hết, `COMPARE_390=true` 25/25 lệch `0/329160 px`, `flutter analyze --no-fatal-infos lib` giữ `65` info, chụp lại đủ 100 ảnh sau nâng cấp.

## 2. Cách làm tiếp

1. Kiểm tra và cài đặt môi trường theo Mục 3 (`flutter`, Android SDK, Node 22 và Java cho Firebase Emulator).
2. **`claude/tinh-thanh-34` đã merge `main` (`b8adc41`), còn nhánh `claude/bo-cuc-man-rong` đã hoàn tất Giai đoạn 1 & 2 (Đợt 1–6)** (`1121` test Flutter, `0` cảnh báo analyze mới, giữ `65` baseline info, `25/25` ảnh `390x844` lệch `0/329160 px`, kèm 100 ảnh sau nâng cấp tại `docs/ui-audit/2026-12-06-man-rong/sau-nang-cap/` và giữ nguyên 100 ảnh gốc Giai đoạn 1, cùng `60` test Cloud Functions và `95` test Firebase rules giữ từ `b8adc41`). Nhánh `claude/bo-cuc-man-rong` **chưa tự gộp `main`** — việc kế tiếp là **người dùng kiểm tra nhánh và bộ ảnh `sau-nang-cap/` trước khi gộp vào `main`**, sau đó push `main`, build APK v8 mới (`mobile/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`), triển khai đồng bộ lên dự án `gia-ky` theo Mục 6 (`storage, firestore:rules, firestore:indexes, functions` + `./firebase/deploy-web.sh` hoặc `.\firebase\deploy-web.ps1`) trước khi thử thực tế trên 2 điện thoại và 1 trình duyệt (`https://gia-ky.web.app`).
3. Khi phát triển các phần tiếp theo: giữ đúng quy trình mỗi task 1 agent mới làm theo TDD -> 1 agent mới kiểm tra `git diff`; kiểm tra tổng cuối nhánh bằng model mạnh nhất, vá một lượt, cập nhật tài liệu, merge vào `main` và push.

Chọn model:
- Làm từng bước và kiểm tra từng bước: **Sonnet** (theo yêu cầu người dùng).
- Kiểm tra tổng cuối mỗi phần và viết kế hoạch mới: model mạnh nhất.
- Người điều hành không tự sửa code. Chỉ giao việc, đọc báo cáo, quyết chỗ chưa rõ (ghi "Ruling" vào sổ) và ghi tiến độ.

## 3. Cài môi trường (phiên mới)

Flutter và Android SDK của phiên trước nằm trong thư mục tạm, nên đã mất. Cần cài lại:
- **Flutter 3.50.1** (stable, revision ae9b586f34): `git clone -b stable https://github.com/flutter/flutter.git` vào thư mục tạm, checkout đúng tag `3.50.1` nếu cần, rồi `export PATH=<thư mục>/flutter/bin:$PATH`.
- **Android SDK** (chỉ cần để build APK): cài cmdline-tools, rồi `flutter config --android-sdk <đường dẫn>`. Java có sẵn trong container.
- **Chạy test:** `cd mobile && flutter pub get && flutter test`. Phải in "All tests passed".
- **Test luật Firestore** (khi sửa `firebase/firestore.rules`): `cd firebase && npm install && npm test`. Lệnh này cần Java cho emulator.
- **Build & test Cloud Functions** (khi sửa `firebase/functions/`): `cd firebase/functions && npm install && npm run build && npm test`. Lệnh này cần Node 22 và Java cho emulator.

## 4. Quy tắc dự án

- Chỉ commit khi toàn bộ `flutter test` (trong `mobile/`) in "All tests passed".
- Không chạy `dart format` cho file có sẵn.
- `flutter analyze lib`: không thêm cảnh báo mới. Các cảnh báo đã chấp nhận:
  - các deprecation của material.dart;
  - `unnecessary_import` ở `kinship_lookup_screen.dart:5` và `vault_screen.dart:2`.
- Chữ trên giao diện:
  - tiếng Việt đơn giản, không emoji;
  - ở chế độ người cao tuổi, chữ không xuống dòng;
  - nút xoá có viền đỏ;
  - menu "⋮" mở bottom sheet trên màn < 840px và hộp thoại gọn (Dialog) từ 840px trở lên.
- Dữ liệu cá nhân, dòng họ, Két, dữ liệu dùng thử và demo không bao giờ lên `families/`.
- Commit viết bằng tiếng Việt rõ ràng theo từng bước hoặc từng task; không thêm dòng `Claude-Session` giả.
- Push: `git push -u origin <nhánh làm việc>`.
- Build bản cho người dùng (chỉ bản v8, khoảng 33 MB):
  `flutter build apk --release --split-per-abi --target-platform android-arm64 --obfuscate --split-debug-info=build/symbols`
  Gửi file `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`. Không gửi bản gộp (94 MB).
- Firebase:
  - project `gia-ky`, gói `com.giaky.familyhub`;
  - khoá ký thử: có `mobile/android/dev-key.properties` hoặc GitHub Secrets thì dùng khoá đó, chưa có thì dùng khoá cũ `mobile/android/app/familyhub-dev.jks` (`docs/doi-khoa-ky-thu.md`).

## 5. Sổ theo dõi phần 1.5 (chép vào `progress.md`)

```
# SDD ledger — plan: docs/superpowers/plans/2026-12-04-dong-bo-1-5.md
Task 1: complete (a9c181c..9f7e4d0)
Task 2: complete (9f7e4d0..fbad9bf)
Task 3a: complete (5e65c56..c2106d1)
Task 3: complete (c2106d1..046aba4)
Task 4: complete (046aba4..8402794)
Next: Task 5 (BASE = HEAD hiện tại), then Task 6.

Rulings:
- Phase-1 leak: fundCampaigns/fundEntries/scholarshipRounds/scholarshipSubmissions had no spaceOwner and synced into families/. Fixed by Task 3a (clan scope + retiredFromFamily, no DeleteOp).
- clearFamilyData no longer wipes fund/scholarship (now clan-scoped); Phần 2 clearClanData handles clan wipe.
- Non-writable routes (e.g. spaceSettings on non-admin) take the server copy on pull.
- persons: upsertOnly; deleted/merged persons kept in shadow so they don't come back; only persons in the family member list are sent; the user's own record (with phone) is sent by design.
- Offline start: push allowed before first pull only when a saved shadow exists; routes absent from the saved shadow wait for the first pull. sync_resilience_test "mất mạng lúc mở lại" updated to this behaviour.
- T5 store test: only via MemoryKeyValueStore + migrateSyncKeys (sqflite not testable in flutter test). T5 must pass the new sync store to the engine.

Minor deferred (để kiểm tra tổng của 1.5 phân loại):
- T1: _scheduleTaskReminder/_scheduleEventReminder futures not catchError'd; duplicate alarmId in one remote list.
- T2: members event during in-flight fetch dropped; _membersFetching cleared across stop/start; stale cm_* after watch outage; silent members fetch errors; a hand-deleted cm_* member comes back (hide delete for cm_* in UI).
- T3a: fundAccount still reset by clearFamilyData while fund records stay.
- T3: persons stay on server forever (upsertOnly); _familyPersonIds needs full JSON; undo treats categoryBudgets as one value; kept shadow persons never pruned.
- T4: counter (pillsLeft) can double-count if app is killed inside the 8 s commit window (more likely when offline); a non-offline pull error is hidden behind "offline" after a pre-pull push; no test for a pull reading the server while queued writes are in flight; crash inside _clearLocal between data save and forgetShadow can queue mass DeleteOps (pre-existing).
```

## 6. Việc người dùng cần làm trên Firebase

- **Điều kiện nền tảng (từ Phần 3 — kiểm tra đã bật đủ trên dự án `gia-ky`):**
  1. Bật gói **Blaze** (kèm cảnh báo ngân sách trên Google Cloud Billing), bật **Cloud Functions**, **Firebase Cloud Messaging API (V1)** và **IAM Service Account Credentials API (`iamcredentials.googleapis.com`)** cùng vai trò **Service Account Token Creator** cho tài khoản dịch vụ runtime của Cloud Functions (phục vụ Custom Token `"Máy của ông bà"`).
- **Việc cần làm cho Phần 4, phần rời/xoá nhà/họ và bản Web (trước khi dùng APK v8 mới và bản Web):**
  1. **Lưu ý bắt buộc về phần rời/xoá nhà và họ (đã merge `main` tại `f731b8b`):**
     - Bản APK v8 và Web mới phụ thuộc **4 hàm callable mới** (`leaveFamily`, `deleteFamily`, `leaveClan`, `deleteClan`) và **`firestore.rules` mới** (khoá tự xoá `members/{uid}` qua client và khoá admin tự hạ quyền).
     - **Bắt buộc deploy đồng bộ `functions` + `firestore:rules` trước khi cài dùng APK v8 mới** (nếu đã deploy Phần 4 trước đó thì chạy `npx firebase deploy --only functions,firestore:rules --project gia-ky`; nếu chưa deploy Phần 4 thì chạy `npx firebase deploy --only storage,firestore:rules,firestore:indexes,functions --project gia-ky` rồi chạy `./firebase/deploy-web.sh` hoặc `.\firebase\deploy-web.ps1` cho Hosting ở bước 5 bên dưới).
  2. **Bật Cloud Storage:**
     - Mở Firebase Console → dự án `gia-ky` → menu trái chọn **Build → Storage** → bấm **Get started**.
     - Chọn **Start in production mode** → Next → chọn đúng vùng **`asia-southeast1`** (cùng vùng với Firestore) → **Done**.
     - Kiểm tra tên bucket là `gia-ky.firebasestorage.app` (khớp `mobile/android/app/google-services.json` và `mobile/lib/firebase_options.dart`).
  3. **Kiểm tra cấu hình ứng dụng Web trong `mobile/lib/firebase_options.dart`:**
     - File `mobile/lib/firebase_options.dart` đã điền sẵn cấu hình Web công khai thật của dự án `gia-ky` (vẫn hỗ trợ ghi đè khi build bằng `--dart-define=FIREBASE_WEB_API_KEY=... --dart-define=FIREBASE_WEB_APP_ID=... --dart-define=FIREBASE_WEB_MEASUREMENT_ID=...`).
     - Nếu cần đối chiếu trên Firebase Console (`gia-ky`) → **Project settings → General → Your apps** để kiểm tra ứng dụng Web đã liên kết với Firebase Hosting.
  4. **Kiểm tra tên miền được phép đăng nhập Google trên Web:**
     - Mở Firebase Console (`gia-ky`) → **Build → Authentication → Settings → Authorized domains**.
     - Kiểm tra đã có sẵn `gia-ky.web.app`, `gia-ky.firebaseapp.com` và `localhost` (nếu dùng tên miền riêng thì bấm **Add domain** để thêm).
  5. **Build bản Web, build Cloud Functions và deploy đồng bộ lên `gia-ky`:**
     - `firebase/firebase.json` dùng `"public": "web-build"` để không trỏ ra ngoài thư mục `firebase/` (thư mục `firebase/web-build/` đã được ignore trong `.gitignore`).
     - **Deploy nhanh riêng bản Web bằng một lệnh:**
       - Linux/macOS: `./firebase/deploy-web.sh`
       - Windows (PowerShell): `.\firebase\deploy-web.ps1`
       - Script tự chạy `flutter build web --release`, copy `mobile/build/web` sang `firebase/web-build/` rồi chạy `npx firebase deploy --only hosting --project gia-ky`.
     - **Nếu deploy đồng bộ Cloud Functions / rules / indexes / Storage:**
       - `cd firebase/functions && npm ci && npm run build`
       - `cd .. && npm ci && npx firebase login`
       - Nếu chưa deploy Phần 4 (deploy đầy đủ lần đầu): chạy `npx firebase deploy --only storage,firestore:rules,firestore:indexes,functions --project gia-ky`, sau đó chạy `./firebase/deploy-web.sh` (hoặc `.\firebase\deploy-web.ps1`) để build và deploy Hosting qua `firebase/web-build/`.
       - Nếu đã deploy Phần 4 rồi (chỉ cập nhật phần rời/xoá nhà và họ ở `f731b8b`): `npx firebase deploy --only functions,firestore:rules --project gia-ky` (và chạy thêm `./firebase/deploy-web.sh` hoặc `.\firebase\deploy-web.ps1` nếu cập nhật bản Web).
  6. **Thử thực tế trên 2 điện thoại (APK v8 mới) và 1 trình duyệt máy tính (`https://gia-ky.web.app`):**
     - **Ảnh & đồng bộ:** Máy A đổi ảnh đại diện, thêm ảnh chân dung trên gia phả, ảnh bài Nếp nhà (nhiều ảnh) và ảnh thiết bị → Máy B thấy đủ. A bật chế độ máy bay, nộp ảnh Khuyến học rồi tắt máy bay → B duyệt xong, ảnh vẫn hiện trên Bảng vàng. A xoá bài viết bấm **Hoàn tác** trong 5 giây → ảnh còn nguyên; xoá hẳn → ảnh tự dọn trên Storage (hoá đơn Quỹ họ giữ bất biến).
     - **Bản Web:** Mở `https://gia-ky.web.app`, đăng nhập Google → vào được Gia đình và Dòng họ, xem ảnh, xuất CSV/PDF; kiểm tra chuông nhắc cục bộ/vân tay bị ẩn, SOS mở Thẻ khẩn cấp, và Két giấy tờ ẩn với thông báo *"Két giấy tờ chỉ mở trên điện thoại để bảo vệ an toàn"*.
     - **Két mã hoá đầu cuối:** Trên Máy A mở Két (APK v8), bật **Đồng bộ Két**, đặt Mật khẩu Két riêng (>= 8 ký tự) và lưu **Mã dự phòng 24 ký tự / QR**. Kiểm tra Firebase Console (`users/{uid}/vaultDocs/...`) chỉ có chuỗi mã hoá. Trên Máy B đăng nhập cùng tài khoản Google, mở Két bằng Mật khẩu Két để lấy đủ giấy tờ và ảnh; thử mở lại bằng Mã dự phòng 24 ký tự để xác nhận khôi phục.
     - **Rời nhà/họ, trao quyền quản lý & xoá nhà/họ khi còn 1 mình:** Máy A là quản trị duy nhất khi nhà/họ còn Máy B → bấm `Rời nhà` / `Rời dòng họ` phải mở picker chọn người quản lý thay, chọn Máy B để trao quyền admin rồi rời (Máy B thành quản trị, Máy A rời sạch không gian đó nhưng giữ nguyên không gian kia, Cá nhân và Két). Khi không gian chỉ còn 1 mình quản trị duy nhất → nút chuyển thành `Xoá nhà` / `Xoá họ` viền đỏ, xác nhận 2 bước và gõ đúng tên nhà/họ để xoá sạch dữ liệu máy chủ (subcollections, mã mời, ảnh Storage) mà giữ nguyên không gian còn lại.
