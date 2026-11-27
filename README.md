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
