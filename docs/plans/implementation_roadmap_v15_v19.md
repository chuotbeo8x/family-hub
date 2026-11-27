# Lộ Trình Triển Khai Family Hub & Clan OS (v15 → v19)

Tổng hợp và phân nhóm toàn bộ **24 quyết định đã chốt** trong [product_decisions_log.md](./product_decisions_log.md) thành **5 đợt triển khai theo mức độ liên quan và thứ tự phụ thuộc kỹ thuật**. Mỗi đợt đều xuất được bản APK hoàn chỉnh để kiểm thử thực tế ngay.

```mermaid
flowchart LR
    V15["Đợt 1 • v15\nDòng Họ, Nội–Ngoại\n& Gia Phả Thực Tế"] --> V16["Đợt 2 • v16\n5 Cụm Module\nĐời Sống & Quỹ Họ"]
    V16 --> V17["Đợt 3 • v17\nSenior Mode 2.0\n& 4 Home Widgets"]
    V17 --> V18["Đợt 4 • v18\nBảo Mật Phần Cứng,\n60fps & SQLite Sync"]
    V18 --> V19["Đợt 5 • v19\nGoogle Cloud, Auth,\nPháp Lý & Lên Store"]
```

---

## Đợt 1 (v15) — Nền Móng Dòng Họ, 2 Bên Nội–Ngoại & Gia Phả Thực Tế
> **Lý do gom chung:** Cùng chạm vào lõi dữ liệu `Person`, `SpaceInstance`, và `GenealogyGraph`. Làm chuẩn từ gốc giúp các đợt sau không phải sửa lại cấu trúc thành viên.

| Mã chốt | Hạng mục triển khai |
|---|---|
| `DEC-001` | Bỏ tạo mặc định Dòng họ lúc Onboarding; tab Dòng họ ở trạng thái tùy chọn (*Nhập mã mời/QR* hoặc *Khởi tạo mới*). |
| `DEC-002` | Tách vai trò kỹ thuật (**Quản trị viên số / Biên tập viên Chi**) khỏi chức danh truyền thống (**Trưởng họ / Trưởng chi**). |
| `DEC-003` | Chỉ tham gia Dòng họ qua Mã mời/QR (không làm tìm kiếm toàn cục); tự khớp `Person` khi người đã có Gia đình riêng gia nhập họ. |
| `DEC-005` | Nhãn **Bên Nội / Bên Ngoại** cho từng Dòng họ; gom lịch giỗ trên Today & Lịch kèm bộ lọc nhanh; **3 mức nhắc lịch giỗ** theo từng Dòng họ (mặc định: trực hệ + Giỗ Tổ chung). |
| `DEC-006` | **Privacy Rings 3 vòng tròn** (SĐT mặc định chỉ hiện nhánh gần), hỗ trợ **tái hôn / ly hôn (nét đứt + tùy chọn ẩn ở cây rút gọn) / con nuôi**, và quyền tự sửa hồ sơ cá nhân sau khi Claim. |
| `DEC-004` | Luồng **Ghép nhánh / Sáp nhập Dòng họ qua Nút Neo (Anchor Merge)** kèm màn hình Xem trước 3 màu (Xanh/Vàng/Đỏ), Snapshot hoàn tác 30 ngày và giữ quyền Biên tập Chi. |
| `DEC-016` *(phần 1)* | **Tra cứu xưng hô giữa 2 người bất kỳ** trên Gia phả + **Danh sách / Hành trình Tảo Mộ** tổng hợp toàn bộ GPS mộ phần. |

---

## Đợt 2 (v16) — Nâng Tầm 5 Cụm Module Đời Sống, Quỹ Họ & Văn Khấn
> **Lý do gom chung:** Đều thuộc hệ thống Sổ Tay (`NotebookHubScreen`) dùng hàng ngày, 100% chạy mượt offline, tạo giá trị cảm nhận rõ rệt nhất cho cả gia đình.

| Mã chốt | Hạng mục triển khai |
|---|---|
| `DEC-015` | **Chế độ Đọc Văn Khấn (Prayer Mode):** giữ màn hình luôn sáng (`Keep Screen On`), thanh chỉnh cỡ chữ nhanh, tự động điền `{Ngày Âm}`, `{Năm Can Chi}`, `{Gia chủ}`, `{Địa chỉ}`. |
| `DEC-008` & `DEC-011` | **Tài chính & Quỹ Họ:** Thống kê theo tháng + ngân sách theo danh mục; nút **1 chạm "Đóng kỳ tháng này"** trên Khoản vay nối sang Thu Chi; **Quỹ Họ theo đợt** + **VietQR động chuẩn Napas** + tùy chọn ẩn số tiền + bút toán điều chỉnh không xóa dấu + xuất PDF báo cáo. |
| `DEC-012` | **Công việc & Đi chợ:** **Danh sách đi chợ chung** nối 1 chạm sang Thu Chi + **Mẫu checklist Việt Nam** (Giỗ, Tết, Du lịch, Khám bệnh) + việc lặp theo **ngày Âm** (Rằm/Mùng 1). |
| `DEC-013` | **Chăm sóc & Đời sống:** **Sổ khám bệnh + ảnh đơn thuốc**, **đếm tồn kho thuốc** (nhắc mua trước 3–5 ngày), **chỉ số Ông/Bà** (Huyết áp/Đường huyết/Cân nặng), thẻ **kiêng ăn/dị ứng** trong Thực đơn tuần, và **lịch học thêm** theo thứ. |
| `DEC-014` & `DEC-016` *(phần 2)* | **Nhắc hạn giấy tờ Két sắt** (Hộ chiếu, CCCD, Bằng lái, Bảo hiểm), **nhật ký bảo dưỡng xe theo Km**, **danh bạ thợ ruột & bảo hành gia dụng**, và quy trình nộp ảnh giấy khen **Sổ Vàng Khuyến Học**. |

---

## Đợt 3 (v17) — Chế Độ Người Cao Tuổi 2.0 & 4 Widget Màn Hình Chính
> **Lý do gom chung:** Cùng tập trung vào trải nghiệm 1-chạm siêu đơn giản và tích hợp sâu native Android (TTS, Voice, GPS SOS, Home Screen AppWidgets).

| Mã chốt | Hạng mục triển khai |
|---|---|
| `DEC-017` | **Senior Mode 2.0:** Quản trị từ xa từ máy con cháu; **cảnh báo quên thuốc 30 phút** sang con cháu; nút **"Sáng nay Ông/Bà khỏe ✓"**; **Voice Note giữ-để-nói** + **Loa đọc to (TTS tiếng Việt)**; **Gọi nhanh Ảnh Mặt Thật + Zalo Video**; **SOS đếm ngược 3s kèm GPS**; nhấn giữ 3s chống thoát nhầm. |
| `DEC-018` | **4 Widget màn hình chính Android** (`home_widget` + native AppWidget, tự đổi màu theo Theme Mùa Lễ Hội): (1) Lịch Âm–Dương & đếm ngược ngày Giỗ, (2) Nhắc thuốc & việc tick trực tiếp, (3) Ảnh con cháu gọi nhanh + SOS cho máy Ông/Bà, (4) Khung ảnh & lời chúc gia đình. |

---

## Đợt 4 (v18) — Bảo Mật Phần Cứng, Tốc Độ 60fps & Nền SQLite Sync-Ready
> **Lý do gom chung:** Tối ưu lõi kỹ thuật trước khi nối Cloud — tách bảng SQLite, bảo vệ phần cứng Két sắt và tăng tốc gia phả lớn.

| Mã chốt | Hạng mục triển khai |
|---|---|
| `DEC-022` | Lưu khóa chủ trong **Android Keystore / iOS Keychain** (`flutter_secure_storage`); bật **`FLAG_SECURE` + Privacy Blur** cho Két sắt/Ghi chú nhạy cảm/Riêng tư; khóa tạm chống dò PIN; **Audit Log** hành động nhạy cảm; hoàn thiện **E2EE AES-256-GCM** cho tệp Két sắt. |
| `DEC-009` *(phần Client)* | Tạo **Tờ Mã Khôi Phục Két sắt (Recovery QR/Code)** + hoàn thiện **Xuất Gia phả GEDCOM / PDF khổ lớn / JSON Backup**. |
| `DEC-023` | Tách bảng **SQLite chuẩn theo entity** + **Lazy-Load theo Tab** (Cold Start < 1s); đẩy nén ảnh/mã hóa/parse backup sang **Dart `Isolate`**; **Viewport Culling & Thu gọn theo Chi** cho gia phả 300–2.000+ người; ảnh 3 cỡ + tự dọn cache >150MB. |
| `DEC-007` *(phần Client)* | Triển khai **Outbox Queue**, UUID, `version`, `updated_at`, **Soft Delete** và xử lý xung đột cục bộ sẵn sàng đồng bộ 2 chiều. |

---

## Đợt 5 (v19) — Lên Cloud 100% Google, Pháp Lý & Phát Hành Store
> **Lý do gom chung:** Đưa toàn bộ app lên hạ tầng Google duy nhất, hoàn thiện pháp lý Google Play / App Store / NĐ 13/2023 và quy trình vận hành an toàn.

| Mã chốt | Hạng mục triển khai |
|---|---|
| `DEC-010` | Deploy `backend/` Node.js lên **Google Cloud Run** + **PostgreSQL (`e2-micro` Always Free → `Cloud SQL`)** + **Google Cloud Storage** + **Cloud Scheduler** + **GCP Billing Budget Alert** (`$5/$15/$30`); tích hợp **Google Play Billing** (gói *Tổ Ấm Plus / Đại Tộc Pro*). |
| `DEC-007` *(phần Server)* | Kích hoạt **Entity-Level Sync 2 chiều** qua `last_sync_cursor` + PostgreSQL RLS + **Revision History** cho Gia phả. |
| `DEC-019` | Tích hợp **Firebase Auth** (Google / Apple / Email Link + gộp tài khoản trùng email), **Senior QR Pairing 15 phút** (Custom Token), **Quản lý thiết bị & Đăng xuất từ xa**, **FCM Push**, và **Firebase App Check**. |
| `DEC-009` *(phần Server)* | Triển khai **Backup Co-Admin** & **Quy trình Kế thừa tài khoản 7 ngày (Succession Protocol)**. |
| `DEC-020` & `DEC-021` | Xuất bản **ToS, Privacy Policy (NĐ 13/2023)** & **Trang Web Xóa Tài Khoản** trên Firebase Hosting; thêm Explicit Consent, Medical/SOS Disclaimers, và **Xóa Tài Khoản trong app** (Pre-flight chuyển Admin + 2 mức bảo toàn Gia phả + ân hạn 14 ngày). |
| `DEC-024` | Bật **GitHub Actions CI**, **Firebase Crashlytics & Performance**, **Remote Config Feature Flags**, Auto-Backup PostgreSQL 3 tầng (7d/4w/12m) sang GCS, build `.aab` & **Staged Rollout** lên CH Play / App Store. |

---

> **Ghi chú cho tuần sau khi bắt đầu chiến:** Chỉ cần nói *"Chiến Đợt 1 (v15)"* — hoặc thậm chí tách nhỏ hơn (ví dụ *"Làm trước DEC-001, 002, 003, 005"*) là triển khai gọn gàng, kiểm thử xanh và ra APK từng nấc ngay!
