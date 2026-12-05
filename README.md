# Family Hub & Clan Operating System (Sổ Tay Gia Đình & Phả Hệ Dòng Họ)

Hệ điều hành gia đình và phả hệ dòng họ đa tầng theo mô hình mạng lưới từ dưới lên (Bottom-up Social Graph), xây dựng theo chuẩn **Google Material Design 3 (M3)** với **"Nhịp Cầu Yêu Thương"** gắn kết các thế hệ.

---

## 📚 Tài Liệu Dự Án

- **Tài liệu Thiết kế Kỹ thuật (Design Document):** [docs/superpowers/specs/2026-11-26-family-hub-design.md](docs/superpowers/specs/2026-11-26-family-hub-design.md)
- **Kế hoạch Triển khai TDD (Implementation Plan):** [docs/superpowers/plans/2026-11-26-family-hub.md](docs/superpowers/plans/2026-11-26-family-hub.md)
- **Bản Mẫu Giao Diện Tương Tác (Interactive UI Prototype):** [prototype/index.html](prototype/index.html)

---

## 🏛️ Kiến Trúc Cốt Lõi

1. **Bộ Chọn Không Gian & 4 Nhóm Điều Hướng Chuẩn M3:** Chuyển nhanh `Cá Nhân / Gia Đình / Dòng Họ` trên thanh trên cùng + 4 tab `Today`, `Lịch`, `Sổ Tay`, `Cá Nhân / Gia Đình / Dòng Họ`.
2. **Cơ Chế Mô-Đun Động:** Mô-đun Core luôn khóa bật (Nhịp Cầu Yêu Thương, Thu Chi & Hóa Đơn, Két Giấy Tờ AES-256 & Break-Glass, Cây Phả Hệ Dual-View & Lịch Giỗ Âm Lịch Hồ Ngọc Đức) + 8 Mô-đun Optional bật/tắt tức thì (Xe cộ, Học tập, Vay & Nợ, Tiêm chủng & Tủ thuốc, Ghi chú chung, Thực đơn tuần, Quỹ khuyến học, Sách gia phả in ấn).
3. **Linh Hồn Hệ Thống:** Nhịp Cầu Yêu Thương nhắc hỏi thăm người thân theo ngữ cảnh thời tiết/chu kỳ và đồng bộ trực tiếp sang Hộp Thư Yêu Thương ở Chế Độ Người Cao Tuổi.
4. **Chế Độ Người Cao Tuổi Thanh Lịch:** Cỡ chữ lớn 16–22px, tương phản cao, Lịch Âm–Dương Hồ Ngọc Đức, ngày giỗ chạp, xác nhận uống thuốc 1-chạm đồng bộ chuông báo cục bộ, và Nút Báo Động Khẩn Cấp SOS kèm 115.

---

## 🚀 Hướng Dẫn Chạy & Build

### 1. Backend (Node.js + TypeScript + PostgreSQL RLS)

```bash
cd backend
npm ci
npm test
npm run dev
```

### 2. Mobile App (Flutter Material Design 3 — Android APK)

```bash
cd mobile
flutter pub get
flutter test
# APK nhẹ, mỗi file cho một loại chip (~20 MB thay vì ~65 MB bản gộp)
flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/symbols
# Đưa lên Google Play: dùng gói .aab, Play tự gửi đúng phần cho từng máy
flutter build appbundle --release --obfuscate --split-debug-info=build/symbols
```

File APK đầu ra trong `mobile/build/app/outputs/flutter-apk/`:
- `app-arm64-v8a-release.apk` — gần như mọi điện thoại Android từ ~2017 (gửi bản này để cài thử)
- `app-armeabi-v7a-release.apk` — máy Android 32-bit rất cũ
- `app-x86_64-release.apk` — máy ảo trên máy tính

`build/symbols` giữ bảng ký hiệu để đọc báo lỗi của bản đã làm rối mã; không commit, nhưng nên lưu lại cho mỗi bản phát hành.

### 3. Cài Firebase (đăng nhập, đồng bộ Gia đình và Dòng họ)

Project Firebase `gia-ky` đã tạo sẵn: Firestore ở `asia-southeast1`, đăng nhập Google và Email/Mật khẩu đã bật, app Android `com.giaky.familyhub` đã thêm. File cấu hình nằm ở `mobile/android/app/google-services.json`. Thiếu file này thì app vẫn chạy bình thường, chỉ không có đăng nhập và đồng bộ (màn chào chỉ có dùng trên máy và dùng thử).

**Quan trọng:** Firestore được tạo ở chế độ production, nghĩa là chặn mọi lượt đọc ghi cho tới khi đưa luật lên. Trước khi thử nghiệm và sau mỗi lần sửa `firebase/firestore.rules`, cần chạy `npx firebase deploy --only firestore:rules,firestore:indexes --project gia-ky` để đưa bản luật mới nhất (bao gồm cả `families/{fid}` và 23 collection dưới `clans/{cid}`, `clanInvites/{code}`, `users/{uid}`, phân quyền 4 cấp + 4 nhiệm vụ + chi) lên máy chủ:

```bash
cd firebase
npm ci
npx firebase login
npx firebase deploy --only firestore:rules,firestore:indexes --project gia-ky
```

Chạy test luật (trên máy giả lập, cần Java):

```bash
cd firebase
npm test
```

Cách dữ liệu nằm trên server và quyền của từng mức ở Gia đình (quản trị, thành viên, ông bà) lẫn Dòng họ (4 cấp, 4 nhiệm vụ và chi) ghi ở đầu file `firebase/firestore.rules`.

**Tài khoản, hồ sơ và đồng bộ Gia đình hiện hỗ trợ:**
- Tài khoản mới bắt đầu bằng sổ trống; chế độ "Dùng thử" chạy trên kho mẫu riêng (`family_hub_demo`), không gửi lên máy chủ và thoát ra không ảnh hưởng sổ thật hay Két.
- Một hệ đăng nhập Firebase duy nhất (Google hoặc Email/mật khẩu), tự kiểm tra lại phiên khi mở app và hiện thanh báo đăng nhập lại khi phiên hết hạn.
- Danh tính thống nhất qua `myPersonId`, tự đồng bộ hồ sơ cá nhân, thẻ thành viên, cây gia phả và `families/{fid}/members/{uid}.name` (hỗ trợ cả thành viên thường và ông bà tự sửa tên theo `firebase/firestore.rules`).
- Tách rõ "Rời nhà" (rời khỏi nhà trên máy chủ, giữ lại Cá nhân, Két và phiên Firebase) và "Đăng xuất" (xoá sạch mọi dữ liệu tài khoản, tệp két mã hoá, PIN và nhắc giờ trên máy kèm đăng xuất Google).
- Tự đặt và huỷ nhắc giờ thuốc, việc nhà, sự kiện khi nhận dữ liệu từ máy khác.
- Người vào nhà hoặc rời nhà bằng tài khoản tự hiện hoặc biến mất trong danh sách thành viên.
- Đồng bộ hồ sơ người trong nhà và ngân sách gia đình (ngân sách cá nhân, quỹ họ và khuyến học vẫn ở lại máy, không lẫn lên dữ liệu nhà).
- Mở app lúc mất mạng vẫn lưu được thay đổi, xếp hàng gửi khi có mạng và giữ nguyên sửa đổi chưa gửi.
- Mã máy và trạng thái đồng bộ lưu ở kho riêng (`family_hub_sync.db`), tách khỏi bản sao lưu Android để đổi máy không bị trùng mã máy.

**Đồng bộ Dòng họ hiện hỗ trợ:**
- Lập họ trên máy chủ qua `clans/{cid}`, tạo mã mời có hạn và lượt dùng cho cấp `member` hoặc `viewer` (`clanInvites/{code}`), vào họ bằng mã (tự khớp hồ sơ sẵn có hoặc gửi yêu cầu chờ duyệt gán `personId`).
- Tách rõ "Rời họ" (chỉ rời khỏi họ trên máy chủ, giữ nguyên Gia đình, Cá nhân, Két và phiên Firebase) và "Đăng xuất" (xoá sạch cả hai không gian Gia đình và Dòng họ trên máy); dữ liệu Dùng thử (`family_hub_demo`) tách biệt hoàn toàn.
- Đồng bộ gia phả theo từng người (`clanPersons`) và từng cạnh (`clanEdges`): chỉ gửi đúng phía đang gắn (Nội hoặc Ngoại), giữ nguyên nhánh còn lại và `egoMemberId` của từng máy, không chép tên hay số điện thoại sang hồ sơ người khác.
- Quỹ họ theo từng đợt (`fundCampaigns`, `fundEntries`): chỉ thêm và giữ nguyên số tiền đã ghi, thủ quỹ xác nhận khoản chờ, giữ chế độ ẩn/hiện số tiền.
- Khuyến học (`scholarshipRounds`, `scholarshipSubmissions`, `scholarshipAwards`), đề nghị sửa cây (`treeChanges`), bảng tin họ (`clanBroadcast`) và sinh mã ID ngẫu nhiên tránh trùng.
- Phân quyền 4 cấp (`admin`, `manager` theo chi, `member`, `viewer` chỉ đọc) và 4 nhiệm vụ (`treasurer`, `scholarship`, `secretary`, `rites`) thống nhất giữa app và `firebase/firestore.rules`.
- Màn Cài đặt → Dòng họ và tự khôi phục dữ liệu họ khi mở lại app hay đăng nhập trên máy mới (kể cả tài khoản chỉ gắn Dòng họ).
