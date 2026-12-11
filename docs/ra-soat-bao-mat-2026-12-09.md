# Rà soát code và bảo mật — 09/12/2026

Phạm vi: những gì đã gộp vào `main` tới PR #10. Đọc kỹ luật Firestore (`firebase/firestore.rules`),
luật Storage (`firebase/storage.rules`), toàn bộ Cloud Functions (`firebase/functions/src/`),
chỗ app gọi các hàm này, workflow GitHub và tìm khoá/bí mật trong repo.

Kết luận: **không có lỗ để người lạ (không ở trong nhà/họ) đọc hay sửa dữ liệu nhà khác**.
Có một lỗi thật bên trong nhà/họ (người được mời có thể mượn hồ sơ của người khác), đã sửa.
Vài chỗ nên làm thêm, cần người dùng quyết.

## 🔴 Phải sửa

### B-001. Người được mời có thể "mượn" hồ sơ của người khác — ĐÃ SỬA
- **Ở đâu:** `redeemFamilyInvite`, `redeemClanInvite` (`functions/src/invites.ts`).
- **Chuyện gì xảy ra:** khi vào nhà/họ, app gửi kèm mã hồ sơ (`personId`) của mình. Máy chủ tin luôn
  mã này. Một người được mời có thể vào, xem mã hồ sơ của người khác, rời ra, rồi vào lại bằng mã mời
  còn lượt và gửi mã hồ sơ của người kia.
- **Hậu quả:**
  - Nhà: đọc được tin nhắn riêng của người kia, gửi tin nhắn mạo danh, xoá ảnh đại diện của họ.
  - Họ: sửa số điện thoại, tiểu sử, ảnh của người kia và con cháu họ trong gia phả; đọc hồ sơ
    Khuyến học người kia đã nộp. Mã gắn sẵn cho một người (`targetPersonId`) ở họ cũng chưa kiểm
    người khác đã nối chưa.
- **Đã sửa:** máy chủ không nhận mã hồ sơ trùng người đang ở trong nhà/họ; ở họ không nhận cả mã của
  người đã có trong gia phả (muốn nhận phải qua "Yêu cầu nhận hồ sơ" để quản lý duyệt, như app đang
  làm). Trùng thì máy chủ tạo mã mới. Mã gắn sẵn ở họ đã có người nối thì không nối thêm.
- **Ảnh hưởng nhỏ:** người đã rời họ rồi vào lại sẽ nhận mã hồ sơ mới; app tự gửi yêu cầu nhận lại
  hồ sơ cũ (khớp tên/số điện thoại) để quản lý duyệt.

## 🟡 Nên sửa (cần người dùng quyết)

### B-002. Hàm không cần đăng nhập có thể bị gọi dồn
- `redeemSeniorInvite` (ghép máy ông bà) và `startWebLogin` (QR đăng nhập web) cho gọi khi chưa đăng
  nhập. Mã mời chỉ 6 ký tự (khoảng 1 tỉ tổ hợp) và chưa giới hạn số lần thử. Dò trúng mã máy ông bà
  còn hạn thì vào được nhà đó với quyền Ông bà. Xác suất rất thấp, nhưng mỗi lần gọi đều tốn tiền gói
  Blaze.
- App đã bật App Check (Play Integrity, reCAPTCHA trên web) nhưng máy chủ **chưa bắt buộc**.
- **Đề xuất:**
  1. Ngay: bật **cảnh báo ngân sách** trong Google Cloud Billing (ví dụ báo ở 5 US$, 20 US$).
  2. Mã máy ông bà: hạn ngắn (24 giờ) và 1 lượt.
  3. Khi app lên Google Play và web có khoá reCAPTCHA: bắt buộc App Check cho Functions,
     Firestore, Storage. Bật sớm hơn thì APK cài tay sẽ bị chặn.
- **Mục 2 đã sửa (11/12/2026, Đợt 3):** mã máy ông bà một lượt, tối đa 24 giờ (luật và hàm cùng
  kiểm); `redeemSeniorInvite` chặn một địa chỉ mạng sau 10 lần nhập sai trong một giờ. Mục 1 và 3
  vẫn chờ.

### B-003. Một số giới hạn miễn phí lách được bằng cách ghi dồn
- Gia phả họ (300 người) và Két (10 giấy tờ): luật chặn theo số đếm do máy chủ cập nhật sau. Ghi
  nhiều bản ghi cùng lúc (một lô) thì lọt quá số. Nhà/họ đã có bước tự xoá phần lọt, hai chỗ này
  chưa có.
- Chỉ người trong họ có quyền thư ký (gia phả) hoặc chính chủ (Két) làm được, tốn thêm rất ít.
- **Đề xuất:** thêm trigger dọn phần vượt giống nhà/họ khi có người dùng thật; giờ có thể để sau.
- **Đã sửa (11/12/2026, Đợt 3):** trigger `limitsClanPersonWritten` và `limitsVaultDocWritten` dọn
  bản ghi lọt quá số, giống nhà/họ.

## 🔵 Nhẹ / ghi nhận

- **B-004 — ĐÃ SỬA:** quản trị nhà/họ đổi được trường `createdBy` của nhà/họ, làm lệch số
  "mỗi tài khoản đã tạo bao nhiêu nhà/họ". Luật giờ giữ nguyên trường này.
- **B-005 — ĐÃ SỬA:** tên và mã hồ sơ gửi lên khi vào nhà/họ không giới hạn độ dài. Giờ tên cắt
  ở 80 ký tự, mã hồ sơ sai dạng thì máy chủ tạo mã mới.
- **B-006 — ĐÃ SỬA (11/12/2026):** ảnh Khuyến học trong Storage: mọi người trong họ đọc được nếu biết
  đường dẫn, trong khi hồ sơ (Firestore) chỉ người nộp và ban khuyến học đọc. Giờ luật Storage chỉ cho
  người nộp và ban khuyến học xem ảnh hồ sơ; ảnh Bảng Vàng (`aw_*`) vẫn cả họ xem.
- **B-007:** khoá ký APK bản dev (`mobile/android/app/familyhub-dev.jks`, mật khẩu trong
- **B-006:** ảnh Khuyến học trong Storage: mọi người trong họ đọc được nếu biết đường dẫn, trong khi
  hồ sơ (Firestore) chỉ người nộp và ban khuyến học đọc. Đường dẫn khó đoán nên rủi ro thấp. Có thể
  siết luật Storage sau.
- **B-007 — PHẦN CODE ĐÃ SỬA (11/12/2026):** bản release không còn tự dùng khoá dev khi thiếu
  `key.properties`: build dừng với lỗi rõ ràng, trừ khi bật `GIAKY_DEV_SIGNING=1` cho bản cài thử
  (workflow Build Android APK bật sẵn). Phần còn lại là việc của chủ dự án: tạo khoá upload.
  Mô tả cũ: khoá ký APK bản dev (`mobile/android/app/familyhub-dev.jks`, mật khẩu trong
  `build.gradle.kts`) nằm trong repo, và bản release tự dùng khoá này khi thiếu `key.properties`.
  Repo đang riêng tư nên chấp nhận được. Bản lên Google Play phải ký bằng khoá upload riêng
  (`docs/phat-hanh-google-play.md`). Không công khai repo khi còn khoá này.
- **B-008:** khoá Firebase (`AIza...`) trong `google-services.json`, `firebase_options.dart`,
  `firebase-messaging-sw.js` là khoá công khai theo thiết kế của Firebase, không phải lộ bí mật.
  Nên giới hạn khoá trong Google Cloud Console (chỉ app `com.giaky.familyhub` và tên miền web).
  Các bước: `docs/viec-tren-google-cloud.md`, Việc 2 (chủ dự án tự làm).
- **B-009:** dữ liệu chung trong nhà (việc, ghi chú, thu chi...) không có trần số bản ghi. Chấp nhận
  ở quy mô hiện tại; cảnh báo ngân sách (B-002) sẽ báo nếu có bất thường.

## Đã kiểm, thấy ổn
- Người ngoài không đọc/ghi được nhà, họ, tin nhắn, ảnh của nhà/họ khác (luật Firestore và Storage).
- Két: chỉ chính chủ đọc/ghi, dữ liệu mã hoá, luật kiểm đúng khuôn.
- Mã mời: app không đọc được, chỉ quản trị tạo được; nhận mã chạy trong giao dịch, kiểm hạn, lượt,
  giới hạn số người.
- Trang quản trị (`systemAdmin`): mọi lệnh kiểm `sysAdmins/{uid}` trước.
- Đăng nhập web bằng QR: bí mật chỉ lưu bản băm, so an toàn, dùng một lần, hết hạn 2 phút.
- Dọn ảnh khi xoá bản ghi chỉ xoá trong đúng nhà/họ và đúng bản ghi; không động tới ảnh Quỹ họ.
- Thông báo đẩy chỉ gửi cho người trong cùng nhà/họ.
- Không có khoá bí mật thật (service account) trong repo; workflow lấy từ GitHub Secrets, CI cho PR
  không dùng secret.

## Việc người dùng cần làm
- Deploy lại `functions` và `firestore:rules` để bản sửa B-001, B-004, B-005 có hiệu lực
  (cùng lần deploy PR #5, #8, #10).
- Quyết B-002 (bật cảnh báo ngân sách nên làm ngay, không cần code).
