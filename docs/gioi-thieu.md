# Gia Ký — Family Hub & Clan Operating System (Sổ Tay Gia Đình & Phả Hệ Dòng Họ)

Hệ điều hành gia đình và phả hệ dòng họ đa tầng theo mô hình mạng lưới từ dưới lên (Bottom-up Social Graph), xây dựng bằng Flutter theo chuẩn **Google Material Design 3 (M3)** với **"Nhịp Cầu Yêu Thương"** gắn kết các thế hệ. Ứng dụng hỗ trợ **Mobile (Android/iOS)** và **Bản Web (Firebase Hosting)** theo kiến trúc offline-first, đồng bộ qua Firebase (Firestore, Cloud Storage, Cloud Functions, Authentication, Cloud Messaging).

---

## Tài Liệu Dự Án

- **Tài liệu Thiết kế Kỹ thuật (Design Document):** [docs/superpowers/specs/2026-11-26-family-hub-design.md](superpowers/specs/2026-11-26-family-hub-design.md)
- **Hệ Thống Thiết Kế (Design System & Bố Cục Thích Ứng):** [docs/design-system.md](design-system.md)
- **Kế hoạch Triển khai TDD (Implementation Plan):** [docs/superpowers/plans/2026-11-26-family-hub.md](superpowers/plans/2026-11-26-family-hub.md)
- **Kế hoạch Đồng bộ Phần 4 (Ảnh Storage, Web, Két E2EE):** [docs/superpowers/plans/2026-12-06-anh-web-ket.md](superpowers/plans/2026-12-06-anh-web-ket.md)
- **Đánh Giá Hiện Trạng Bố Cục Màn Rộng (25 màn × 4 cỡ):** [docs/ui-audit/2026-12-06-man-rong/DANH-GIA.md](ui-audit/2026-12-06-man-rong/DANH-GIA.md)
- **Kế hoạch Bố Cục Màn Rộng (Máy Tính Bảng & Máy Tính):** [docs/superpowers/plans/2026-12-06-bo-cuc-man-rong.md](superpowers/plans/2026-12-06-bo-cuc-man-rong.md)
- **Tiến Độ Dự Án:** [docs/PROGRESS.md](PROGRESS.md)
- **Bản Mẫu Giao Diện Tương Tác (Interactive UI Prototype):** [prototype/index.html](../prototype/index.html)

---

## Kiến Trúc Cốt Lõi

1. **Bộ Chọn Không Gian & 4 Nhóm Điều Hướng Chuẩn M3:** Chuyển nhanh `Cá Nhân / Gia Đình / Dòng Họ` trên thanh trên cùng + 4 tab `Hôm Nay`, `Lịch`, `Sổ Tay`, `Gia Đình / Dòng Họ`.
2. **Cơ Chế Mô-Đun Động & Két Bảo Mật E2EE:** Mô-đun cốt lõi (Nhịp Cầu Yêu Thương, Thu Chi & Hoá Đơn, Két Giấy Tờ mã hoá đầu cuối AES-256-GCM + Mã dự phòng 24 ký tự, Cây Phả Hệ Dual-View & Lịch Giỗ Âm Lịch Hồ Ngọc Đức) + 8 Mô-đun tuỳ chọn bật/tắt tức thì (Xe cộ, Học tập, Vay & Nợ, Tiêm chủng & Tủ thuốc, Ghi chú chung, Thực đơn tuần, Khuyến học, Sách gia phả in ấn). Két giấy tờ **chỉ mở trên điện thoại để bảo vệ an toàn** (ẩn trên bản Web).
3. **Linh Hồn Hệ Thống:** Nhịp Cầu Yêu Thương nhắc hỏi thăm người thân theo ngữ cảnh thời tiết/chu kỳ (dùng danh mục 34 tỉnh/thành mới từ 01/7/2025, bỏ cấp huyện ở gợi ý/mẫu) và đồng bộ trực tiếp sang Hộp Thư Yêu Thương ở Chế Độ Người Cao Tuổi.
4. **Chế Độ Người Cao Tuổi Thanh Lịch:** Cỡ chữ lớn 16–22px, tương phản cao, Lịch Âm–Dương Hồ Ngọc Đức, ngày giỗ chạp, xác nhận uống thuốc 1 chạm đồng bộ chuông báo cục bộ (trên điện thoại), và Nút Báo Động Khẩn Cấp SOS kèm 115.
5. **Ảnh Cloud Storage & Bản Web Đa Nền Tảng:** Ảnh tự nén JPEG chuẩn, lưu cache bền vững trên máy, xếp hàng tải lên khi mất mạng và tự dọn rác qua Cloud Function; bản Web dùng chung mã nguồn Flutter không `dart:io`, lưu cục bộ bằng IndexedDB và triển khai qua Firebase Hosting.
6. **Bố Cục Thích Ứng 4 Mức Chuẩn Material 3 (`HubWindowClass`):** Phân tầng tự động theo bề rộng cửa sổ (`compact < 600`, `medium 600–839`, `expanded 840–1199`, `large >= 1200`) qua `HubAdaptiveScaffold`, `HubLayoutScope`, `HubContentFrame`, `HubListDetail` và `showHubAdaptiveSheet`. Từ `840px` trở lên, vỏ app dùng thanh điều hướng bên mở rộng (`220–240px`), Hôm nay hiển thị lưới 2 cột kèm bộ lọc rõ nghĩa, các màn Sổ tay / Thu chi / Két (trên bản cài đặt) / Gia đình & Hồ sơ / Quỹ họ / Khuyến học / Cài đặt chuyển sang 2 khung Danh sách - Chi tiết, Lịch & Gia phả có khung phụ bên phải, Tin nhắn mở 3 khung từ `1200px`, còn Form/Sheet/Bộ chọn chuyển sang hộp thoại `Dialog` gọn; hỗ trợ tương tác máy tính (`Scrollbar`, hover/con trỏ `HubClickable`, phím `Esc`, `Enter`/`Shift+Enter`), đồng thời giữ nguyên trải nghiệm điện thoại `390px`, giữ Chế độ Người cao tuổi 1 cột (`<= 720px`) và ẩn Két trên bản Web.

---

## Hướng Dẫn Chạy & Build

### 1. Backend tham chiếu cũ (Node.js + TypeScript + PostgreSQL RLS)

```bash
cd backend
npm ci
npm test
npm run dev
```

### 2. Mobile App & Bản Web (Flutter Material Design 3 — Android / iOS / Web)

```bash
cd mobile
flutter pub get
flutter test

# Bản release cần khoá upload ở android/key.properties (docs/phat-hanh-google-play.md).
# Chỉ cần APK cài thử ký khoá dev thì đặt trước: export GIAKY_DEV_SIGNING=1
# (khoá dev ở android/dev-key.properties, xem docs/doi-khoa-ky-thu.md)
# APK nhẹ cho Android, mỗi file cho một loại chip (~20–33 MB thay vì bản gộp)
flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/symbols
# Bản riêng cho điện thoại Android 64-bit phổ thông (arm64-v8a)
flutter build apk --release --split-per-abi --target-platform android-arm64 --obfuscate --split-debug-info=build/symbols
# Đưa lên Google Play: dùng gói .aab, Play tự gửi đúng phần cho từng máy
flutter build appbundle --release --obfuscate --split-debug-info=build/symbols

# Build bản Web cho Firebase Hosting (thư mục đầu ra: mobile/build/web/, đã có sẵn cấu hình Web gia-ky)
flutter build web --release
# Hoặc ghi đè cấu hình Web lúc build khi cần:
# flutter build web --release --dart-define=FIREBASE_WEB_API_KEY=... --dart-define=FIREBASE_WEB_APP_ID=...
```

File APK đầu ra trong `mobile/build/app/outputs/flutter-apk/`:
- `app-arm64-v8a-release.apk` — gần như mọi điện thoại Android từ ~2017 (gửi bản này để cài thử)
- `app-armeabi-v7a-release.apk` — máy Android 32-bit rất cũ
- `app-x86_64-release.apk` — máy ảo trên máy tính

`build/symbols` giữ bảng ký hiệu để đọc báo lỗi của bản đã làm rối mã; không commit, nhưng nên lưu lại cho mỗi bản phát hành.

Bản Web đầu ra nằm ở `mobile/build/web/`. Cấu hình Firebase Hosting tại `firebase/firebase.json` dùng `"public": "web-build"` (không trỏ ra ngoài thư mục `firebase/`) với SPA rewrite tới `/index.html` và `Cache-Control: no-cache` cho `index.html`, `flutter_bootstrap.js`, `flutter_service_worker.js`. Để build và deploy nhanh bản Web bằng một lệnh:
- Linux/macOS: `./firebase/deploy-web.sh`
- Windows (PowerShell): `.\firebase\deploy-web.ps1`

Các script trên tự build `flutter build web --release`, copy `mobile/build/web` sang `firebase/web-build/` (đã ignore trong `.gitignore`) và chạy `npx firebase deploy --only hosting --project gia-ky`.

### 3. Cài Firebase (đăng nhập, đồng bộ Gia đình, Dòng họ, Ảnh Storage, Két E2EE, Thông báo đẩy và Bản Web)

Project Firebase `gia-ky` đã tạo sẵn: Firestore ở `asia-southeast1`, đăng nhập Google và Email/Mật khẩu đã bật, app Android `com.giaky.familyhub` đã thêm. File cấu hình Android nằm ở `mobile/android/app/google-services.json`, còn cấu hình đa nền tảng (kèm Web) nằm ở `mobile/lib/firebase_options.dart`. Thiếu cấu hình thật thì app vẫn chạy cục bộ an toàn (màn chào chỉ có dùng trên máy và dùng thử).

**Quan trọng trước khi triển khai lên dự án `gia-ky`:**
- Firestore và Cloud Storage dùng chế độ production (chặn mọi lượt đọc/ghi cho tới khi deploy rules). Kiểm tra mã mời chạy qua Cloud Functions callable và khoá cập nhật trực tiếp trên `invites`/`clanInvites`.
- Cần bật gói **Blaze**, **Cloud Functions**, **Firebase Cloud Messaging API (V1)** và **IAM Service Account Credentials API (`iamcredentials.googleapis.com`)** kèm vai trò **Service Account Token Creator** cho tài khoản dịch vụ runtime của Cloud Functions (phục vụ Custom Token `"Máy của ông bà"`).
- **Cho Phần 4 (Cloud Storage & Bản Web):**
  1. Bật **Cloud Storage** (production mode) ở vùng **`asia-southeast1`**, kiểm tra bucket `gia-ky.firebasestorage.app`.
  2. Cấu hình Web trong `mobile/lib/firebase_options.dart` đã điền sẵn tham số công khai thật của dự án `gia-ky` (vẫn hỗ trợ ghi đè bằng `--dart-define=FIREBASE_WEB_API_KEY=... --dart-define=FIREBASE_WEB_APP_ID=... --dart-define=FIREBASE_WEB_MEASUREMENT_ID=...` khi chạy `flutter build web --release`).
  3. Kiểm tra **Authentication → Settings → Authorized domains** đã có `gia-ky.web.app`, `gia-ky.firebaseapp.com` và `localhost`.
  4. Build Cloud Functions, **deploy Storage rules, Firestore rules, indexes, Functions rồi build và deploy Hosting qua `./deploy-web.sh` hoặc `.\deploy-web.ps1`**:

```bash
cd firebase/functions
npm ci
npm run build
cd ..
npm ci
npx firebase login
npx firebase deploy --only storage,firestore:rules,firestore:indexes,functions --project gia-ky

# Build bản Web, copy sang firebase/web-build/ và deploy Hosting (chọn 1 trong 2):
./deploy-web.sh          # Linux/macOS (từ thư mục firebase/)
# .\deploy-web.ps1       # Windows PowerShell (từ thư mục firebase/)
```

Cấu trúc chạy kiểm thử toàn dự án (cần Node 22 và Java cho Firebase Emulator, Flutter SDK cho `mobile/`):

```bash
# 1. Luật bảo mật Firestore + Cloud Storage trên Emulator (4 files, 95 tests passed)
cd firebase
npm test

# 2. Cloud Functions TypeScript + Emulator (7 files, 60 tests passed)
cd firebase/functions
npm run build && npm test

# 3. Toàn bộ kiểm thử Flutter, phân tích tĩnh, đối chiếu 390px & build Web / APK v8
cd mobile
flutter test
flutter analyze --no-fatal-infos lib
flutter test --dart-define=COMPARE_390=true test/ui_audit/wide_layout_screenshots_test.dart
flutter build web --release
GIAKY_DEV_SIGNING=1 flutter build apk --release --split-per-abi --target-platform android-arm64 --obfuscate --split-debug-info=build/symbols
```

Số liệu kiểm thử mới nhất toàn dự án (tính đến nhánh `claude/bo-cuc-man-rong`, tách từ `main` sau khi `claude/tinh-thanh-34` đã merge tại `b8adc41`; chưa tự gộp `main`, chờ người dùng duyệt):
- Flutter (`cd mobile && flutter test`): **1121 tests passed** (`All tests passed!`, đã gồm `phone_regression_390_test.dart`, các bộ test Đợt 1–6 và bản sửa L-007, L-008)
- Phân tích tĩnh (`cd mobile && flutter analyze --no-fatal-infos lib`): **0 cảnh báo/lỗi mới** (giữ 65 baseline info sẵn có)
- Đối chiếu giao diện điện thoại `390x844` (`COMPARE_390=true`): **25/25 màn đạt `0/329160 px` (`0.0000%`)** (ngoại trừ nút `'Đã uống'` xanh ngọc ở màn 02 đã cập nhật ảnh đối chứng có chủ đích), lưu đủ 100 ảnh đối chứng sau nâng cấp tại `docs/ui-audit/2026-12-06-man-rong/sau-nang-cap/` và giữ nguyên 100 ảnh gốc Giai đoạn 1
- Luật bảo mật Firestore & Storage (`cd firebase && npm test`): **4 files, 95 tests passed** (giữ nguyên từ `b8adc41`)
- Cloud Functions (`cd firebase/functions && npm run build && npm test`): **7 files, 60 tests passed** (giữ nguyên từ `b8adc41`)
- Bản Web (`cd mobile && flutter build web --release`): build thành công ra `mobile/build/web/` (từ `b8adc41`; build lại Web & APK v8 arm64 sau khi duyệt và gộp nhánh `claude/bo-cuc-man-rong` vào `main`)

Cách dữ liệu nằm trên server gồm: `families/{fid}` (dữ liệu nhà, `directMessages`, `sosAlerts`, `sentReminders`, Storage `families/{fid}/media/...`), 23 collection dưới `clans/{cid}` + `clanInvites/{code}` + Storage `clans/{cid}/media/...`, `users/{uid}` (con trỏ `familyId`/`clanId`, `devices/{deviceId}`, Két E2EE `vaultMeta/keyBundle`, `vaultDocs/{docId}` và Storage `users/{uid}/vault/{docId}/{pageId}.enc`). Chi tiết quyền truy cập được ghi và kiểm thử tại `firebase/firestore.rules` và `firebase/storage.rules`.

**Tài khoản, hồ sơ và đồng bộ Gia đình hiện hỗ trợ:**
- Tài khoản mới bắt đầu bằng sổ trống; chế độ "Dùng thử" chạy trên kho mẫu riêng (`family_hub_demo`), không gửi lên máy chủ và thoát ra không ảnh hưởng sổ thật hay Két.
- Một hệ đăng nhập Firebase duy nhất (Google hoặc Email/mật khẩu; trên Web dùng `signInWithPopup`/`linkWithPopup`), tự kiểm tra lại phiên khi mở app và hiện thanh báo đăng nhập lại khi phiên hết hạn.
- Danh tính thống nhất qua `myPersonId`, tự đồng bộ hồ sơ cá nhân, thẻ thành viên, cây gia phả và `families/{fid}/members/{uid}.name` (hỗ trợ cả thành viên thường và ông bà tự sửa tên theo `firebase/firestore.rules`).
- Tách rõ "Rời nhà" (rời khỏi nhà trên máy chủ, giữ lại Cá nhân, Két và phiên Firebase) và "Đăng xuất" (xoá sạch mọi dữ liệu tài khoản, tệp két mã hoá, PIN, DEK và nhắc giờ trên máy kèm đăng xuất Google).
- Tự đặt và huỷ nhắc giờ thuốc, việc nhà, sự kiện khi nhận dữ liệu từ máy khác.
- Người vào nhà hoặc rời nhà bằng tài khoản tự hiện hoặc biến mất trong danh sách thành viên.
- Đồng bộ hồ sơ người trong nhà và ngân sách gia đình (ngân sách cá nhân, quỹ họ và khuyến học vẫn ở lại máy, không lẫn lên dữ liệu nhà).
- Mở app lúc mất mạng vẫn lưu được thay đổi, xếp hàng gửi khi có mạng và giữ nguyên sửa đổi chưa gửi.
- Mã máy và trạng thái đồng bộ lưu ở kho riêng (`family_hub_sync.db`), tách khỏi bản sao lưu Android để đổi máy không bị trùng mã máy.
- Hỗ trợ danh mục **34 tỉnh/thành mới từ 01/7/2025** (Nghị quyết 202/2025/QH15 & 60-NQ/TW, bỏ cấp huyện ở gợi ý/mẫu) với bộ chọn hai chế độ (chuẩn hoá nơi ở hiện tại và giữ nguyên tỉnh lịch sử/tự nhập trên gia phả) kèm di trú 1 lần đồng bộ máy chủ.

**Đồng bộ Dòng họ hiện hỗ trợ:**
- Lập họ trên máy chủ qua `clans/{cid}`, tạo mã mời có hạn và lượt dùng cho cấp `member` hoặc `viewer` (`clanInvites/{code}`), vào họ bằng mã (tự khớp hồ sơ sẵn có hoặc gửi yêu cầu chờ duyệt gán `personId`).
- Tách rõ "Rời họ" (chỉ rời khỏi họ trên máy chủ, giữ nguyên Gia đình, Cá nhân, Két và phiên Firebase) và "Đăng xuất" (xoá sạch cả hai không gian Gia đình và Dòng họ trên máy); dữ liệu Dùng thử (`family_hub_demo`) tách biệt hoàn toàn.
- Đồng bộ gia phả theo từng người (`clanPersons`) và từng cạnh (`clanEdges`): chỉ gửi đúng phía đang gắn (Nội hoặc Ngoại), giữ nguyên nhánh còn lại và `egoMemberId` của từng máy, không chép tên hay số điện thoại sang hồ sơ người khác.
- Quỹ họ theo từng đợt (`fundCampaigns`, `fundEntries`): chỉ thêm và giữ nguyên số tiền đã ghi, thủ quỹ xác nhận khoản chờ, giữ chế độ ẩn/hiện số tiền.
- Khuyến học (`scholarshipRounds`, `scholarshipSubmissions`, `scholarshipAwards`), đề nghị sửa cây (`treeChanges`), bảng tin họ (`clanBroadcast`) và sinh mã ID ngẫu nhiên tránh trùng.
- Phân quyền 4 cấp (`admin`, `manager` theo chi, `member`, `viewer` chỉ đọc) và 4 nhiệm vụ (`treasurer`, `scholarship`, `secretary`, `rites`) thống nhất giữa app, `firebase/firestore.rules` và `firebase/storage.rules`.
- Màn Cài đặt → Dòng họ và tự khôi phục dữ liệu họ khi mở lại app hay đăng nhập trên máy mới (kể cả tài khoản chỉ gắn Dòng họ).

**Thông báo đẩy, Cloud Functions & bảo mật tin nhắn riêng hiện hỗ trợ:**
- Dựng `firebase/functions` (TypeScript, Node 22, vùng `asia-southeast1`) và thư viện lịch âm `lunar.ts` (Hồ Ngọc Đức GMT+7, quy đổi an toàn ngày thiếu/tháng nhuận và đọc hạn xe `dd/mm/yyyy`).
- Khoá tin nhắn riêng sang `families/{fid}/directMessages/{id}` lọc truy vấn theo `participantIds` (`QueryFilter` ở app + luật Firestore ở server) và tự động chuyển an toàn tin nhắn riêng cũ từ `families/{fid}/familyMessages`.
- Kiểm tra và nhận mã mời nhà, họ, ông bà qua 3 hàm callable chạy transaction (`redeemFamilyInvite`, `redeemClanInvite`, `redeemSeniorInvite`), đơn giản hoá luật `invites`/`clanInvites`/`members/{uid}`, xử lý lỗi mất mạng hoặc hàm chưa deploy không treo spinner và không tạo nhà/họ ngầm.
- Mở lại luồng `"Máy của ông bà"` dùng Custom Token (`signInWithCustomToken`, tài khoản `senior_<familyId>_<id>`), vào thẳng chế độ Người cao tuổi và hỗ trợ gán `targetPersonId`.
- Đăng ký và xoá FCM token theo máy tại `users/{uid}/devices/{deviceId}` (dùng chung `deviceId` của `family_hub_sync.db`), tách xin quyền thông báo ra khỏi lúc mở app, tự xoá token khi đăng xuất hoặc token hết hạn, và không gửi token ở chế độ Dùng thử (`isExploreMode`).
- Cảnh báo SOS tức thì ghi thẳng `families/{fid}/sosAlerts/{id}` kèm trigger `onSosAlertCreated` (bỏ qua Giờ yên tĩnh và mọi công tắc tắt thông báo) và màn nhận `IncomingSosAlertScreen` (tên, giờ, pin, vị trí GPS, mở bản đồ và gọi 1 chạm). Người nhận bấm "Tôi đang xử lý" ghi `sosAlerts/{id}/acks/{uid}`; trigger `onSosAckCreated` báo cho người gửi và cả nhà ai đã nhận.
- Thông báo đẩy sự kiện cho 9 kênh (`onFamilyMessageCreated`, `onDirectMessageCreated`, `onClanMessageCreated`, `onEventInvitationCreated`, `onTaskWritten`, `onFamilyMemberJoined`, `onClanMemberJoined`), bỏ qua tin tự động kèm `linkedEventId`, mặc định ẩn nội dung tin nhắn riêng trên màn khoá và tôn trọng Giờ yên tĩnh (`22:00–06:30`).
- Nhắc lịch hằng ngày `sendDailyReminders` lúc `07:30` giờ Việt Nam (`Asia/Ho_Chi_Minh`) cho ngày giỗ âm lịch và hạn đăng kiểm/bảo hiểm/phí đường bộ xe (30/7/1 ngày) chống trùng qua `sentReminders`, kết hợp nhắc hạn giấy tờ Két cục bộ trên máy ở dải `1.2B` (nội dung trung tính, không trùng nhắc thuốc/việc/sự kiện).
- Mở đúng màn hình khi bấm thông báo cho đủ 9 loại payload (`NotificationDeepLinkRouter`) và Cài đặt bật/tắt từng loại thông báo (riêng SOS khoá cứng luôn bật).

**Ảnh Cloud Storage, Két mã hoá đầu cuối E2EE và Bản Web hiện hỗ trợ:**
- **Ảnh Cloud Storage (`CloudMediaService`, `HubRemoteImage`, `firebase/storage.rules`, `media_cleanup.ts`):** nén mọi ảnh bằng `image` thuần Dart (cạnh dài tối đa `1600px`, ảnh đại diện `512px`, JPEG `80%`, tự xoay EXIF); lưu cache bền vững trên máy (`MediaLocalCache`) và xếp hàng tải lên khi mất mạng (`MediaUploadQueue`); ấn định sẵn ref `'storage:...'` từ lúc tạo để bản ghi bất biến như hoá đơn `FundEntry` không cần cập nhật lại; đổi ảnh đại diện Hồ sơ cá nhân tự đồng bộ trong Gia đình và tự sao chép sang `portraitPath` Dòng họ khi đã nối tài khoản (giữ vòng tròn chữ cái `PersonMonogramAvatar` khi chưa có ảnh, chặn `senior` sửa avatar); sao chép ảnh sang đường dẫn độc lập khi nộp `TermResult` sang khuyến học, duyệt `ScholarshipSubmission` sang `ScholarshipAward` hoặc chuyển không gian Nếp nhà; Cloud Function `media_cleanup` tự dọn ảnh mồ côi khi tài liệu Firestore thực sự bị xoá hoặc thay ảnh (giữ nguyên khi Hoàn tác 5 giây, tuyệt đối không xoá ảnh `fund/` / `fundEntries`).
- **Két giấy tờ mã hoá đầu cuối E2EE (`VaultCryptoV2`, `VaultKeyStorage`, `CloudVaultSyncService`):** nâng cấp Két sang chuẩn `PBKDF2-HMAC-SHA256` (`210.000` vòng) + `DEK` 256-bit ngẫu nhiên + `AES-256-GCM` bọc cả siêu dữ liệu lẫn tệp trang `.enc`; giữ `DEK` trong `flutter_secure_storage` (Android Keystore / iOS Keychain), tuyệt đối không gửi khoá hay mật khẩu lên máy chủ; di chuyển an toàn dữ liệu Két v1 sang v2 (xác minh đọc giải mã được bản v2 trước khi xoá v1); đồng bộ riêng theo tài khoản tại `users/{uid}/vaultMeta/keyBundle`, `users/{uid}/vaultDocs/{docId}` và Storage `users/{uid}/vault/{docId}/{pageId}.enc` (chặn tuyệt đối khỏi `families/` và `clans/`); mở Két trên máy thứ hai bằng Mật khẩu Két riêng (>= 8 ký tự) hoặc **Mã dự phòng 24 ký tự / mã QR**; sửa quyền nút `"Mở két khẩn cấp"` và dọn tệp tạm chia sẻ qua `PlatformFileShare`.
- **Bản Web & ranh giới bảo mật (`IndexedDbKeyValueStore`, `NoopLocalAlarmService`, `PlatformFileShare`, `PlatformCapabilities`):** tách sạch `dart:io`, `HttpClient`, `sqflite`, `path_provider`, `flutter_local_notifications`, `timezone`, `flutter_secure_storage`, `Image.file` và `Platform.is*` khỏi code dùng chung; lưu bền vững trên trình duyệt bằng IndexedDB (`package:web` + dự phòng RAM nhất quán), tải PDF/CSV/JSON trực tiếp qua `PlatformFileShare`, cấu hình Firebase Hosting SPA trong `firebase/firebase.json`; **ẩn Két giấy tờ trên bản Web** (*"Két giấy tờ chỉ mở trên điện thoại để bảo vệ an toàn"*), ẩn chuông nhắc giờ cục bộ & sinh trắc học, đổi nút gọi trực tiếp sang SnackBar số điện thoại và nút SOS sang mở Thẻ khẩn cấp kèm lời nhắc gọi bằng điện thoại.

**Bố cục màn rộng (Máy tính bảng & Máy tính) hiện hỗ trợ (nhánh `claude/bo-cuc-man-rong`, chưa tự gộp `main` — chờ người dùng duyệt):**
- **Hạ tầng thích ứng 4 mức (`hub_adaptive.dart`, `HubBreakpoints`, `hubNow()`):** phân loại `compact (< 600)`, `medium (600–839)`, `expanded (840–1199)` và `large (>= 1200)` qua `HubAdaptiveScaffold`, `HubLayoutScope`, `HubContentFrame`, `HubListDetail`, `showHubAdaptiveSheet`, `HubClickable` và `HubEscShortcut`; sửa `hubPagePadding` và `HubPage` đọc đúng bề rộng thực tế sau thanh điều hướng dọc.
- **Bố cục theo nhóm màn hình:** giữ nguyên trải nghiệm điện thoại `390px` (25/25 màn `0/329160 px` với nút `'Đã uống'` xanh ngọc cập nhật có chủ đích); `medium` giữ thanh dọc `96px` chữ `13px`, đẩy trang và bottom sheet giới hạn `<= 560px`; từ `>= 840px` dùng `_WideNavigationSidebar` (`220px`/`240px`), Màn chào/Đăng nhập `<= 560px`, Hôm nay lưới 2 cột + nhãn `"Lọc hôm nay:"`, 2 khung cho Sổ tay (7 mô-đun + Gia dụng), Thu chi, Két (trên bản cài đặt; vẫn ẩn trên Web), Gia đình & Hồ sơ (`<= 760px` khi mở lẻ), Quỹ họ, Khuyến học, Cài đặt (danh mục trái `240px`), khung phụ cho Lịch & Gia phả, Tin nhắn **3 khung từ `>= 1200px`**, Form/Sheet/Bộ chọn sang `Dialog` (`<= 420–560px`), và giữ nguyên **Chế độ Người cao tuổi 1 cột (`<= 720px`)** với chữ nút 1 dòng.
- **Tương tác máy tính:** `_HubDesktopScrollBehavior` bật `Scrollbar` và kéo chuột trên desktop/Web; hover & con trỏ bàn tay thống nhất qua `HubClickable`; `Esc` đóng bảng phụ/hộp thoại (nhường bộ gõ IME); `Enter` gửi tin và `Shift+Enter` xuống dòng trong `MessageComposer`.
