# Tài Liệu Thiết Kế: Sổ Tay Gia Đình & Phả Hệ Dòng Họ Phân Tán (Family Hub & Clan Operating System)

- **Ngày cập nhật:** 2026-11-26
- **Trạng thái:** Bản Hoàn Chỉnh Chuẩn Hóa Kiến Trúc & Design System
- **Tác giả:** Antigravity (AI Architect) & Đối tác Dự án

---

## 1. Mục Đích & Linh Hồn Của Hệ Thống (Intent & The Soul)

Hệ thống kết hợp giữa việc **vận hành thường nhật của từng cá nhân, từng hộ gia đình** và **quản trị, kết nối cây phả hệ của cả dòng họ lớn** theo mô hình mạng lưới từ dưới lên (Bottom-up Social Graph).

- **"Nhịp Cầu Yêu Thương" là Module CORE của toàn hệ thống:** Mặc định luôn bật ở mọi không gian, kích hoạt các nhắc nhở tinh tế dựa trên thời tiết rét đậm/nắng nóng, sau khi đi viện khám về, hoặc chu kỳ 5–7 ngày con chưa gọi điện cho bố mẹ.
- **Tiêu chuẩn UI/UX:** Tuyệt đối không thiết kế chắp vá tự phát. Toàn bộ giao diện được xây dựng trên nền tảng **Google Material Design 3 (Material You / M3)** chuẩn công nghiệp.

---

## 2. Tiêu Chuẩn Nền Tảng Thiết Kế (UI/UX Design System Foundation)

Ứng dụng được xây dựng trên hệ thống thiết kế **Google Material Design 3 (M3)** chính thức của Google dành cho Flutter:

1. **Hệ Thống Phân Cấp Typography Chuẩn M3:**
   - `Display / Headline`: Sử dụng cho tiêu đề lớn, ngày Âm lịch trang trọng.
   - `Title (Large/Medium/Small)`: Dành cho tiêu đề thẻ, tên thành viên.
   - `Body (Large: 16px, Medium: 14px)`: Đảm bảo độ sắc nét, dễ đọc cho mọi lứa tuổi mà không vỡ khung layout.
   - `Label`: Nhãn trạng thái, tag vai trò.
2. **Hệ Thống Bảng Màu Tự Nhiên (Dynamic Color Tokens):**
   - Màu chủ đạo (Primary): Xanh Lục Bảo (Emerald Green `#059669`) — biểu trưng cho sự sinh sôi, gắn kết gia đình.
   - Màu phụ (Secondary / Tertiary): Nâu Trầm & Hổ Phách (Warm Amber `#D97706`) — mang phong vị cội nguồn, giỗ chạp truyền thống.
   - Bề mặt (Surface / Background): Tông màu kem ấm nhạt (`#FAF8F5`), dịu mắt, chống lóa cho người cao tuổi.
3. **Tiêu Chuẩn Công Thái Học & Khả Năng Tiếp Cận (Accessibility & Touch Targets):**
   - Mọi nút bấm, thẻ tương tác có kích thước vùng chạm tối thiểu **48x48 dp** theo chuẩn WCAG 2.1 AA.
   - Bán kính bo góc (Corner Radius) đồng bộ: Thẻ `16dp`, nút bấm `12dp`, chip `8dp`.
   - Hiệu ứng chuyển động (Motion & Spring Physics): Mượt mà, có gia tốc tự nhiên khi vuốt chạm.

---

## 3. Kiến Trúc Hạ Tầng Google Cloud Toàn Diện (Google-Native Cloud Architecture)

Hệ thống vận hành trọn gói trong hệ sinh thái của Google, tối ưu chi phí từ \$300 miễn phí ban đầu cho đến gói vĩnh viễn:

```
┌────────────────────────────────────────────────────────────────────────┐
│                      HỆ THỐNG CLOUD GOOGLE TOÀN PHẦN                   │
├────────────────────────────────────────────────────────────────────────┤
│ • Giao Diện Mobile: Flutter (Dart) chuẩn Google Material Design 3 (M3) │
│ • Push Notification Engine: Firebase Cloud Messaging (FCM) Miễn phí   │
│ • Cơ Sở Dữ Liệu: PostgreSQL chính quy trên Google Cloud (Cloud SQL     │
│   hoặc cài trên Compute Engine VM để tối ưu chi phí 0đ)                │
│ • Lưu Trữ Ảnh Scan & Hồ Sơ Giấy Tờ: Google Cloud Storage (AES-256)     │
│ • Môi Trường Build APK & CI/CD: Tự động hóa qua Cloud Runner           │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 4. Kiến Trúc 4 Nhóm Điều Hướng Chuẩn Mực

1. **`Today` (Hành Động Hôm Nay):**
   - Thẻ CORE: **💝 Nhịp Cầu Yêu Thương** (Gợi ý gọi điện hỏi thăm người thân).
   - Nhắc việc gấp: Uống thuốc (1-chạm), Giỗ họ sắp tới, Hạn tiền điện, Hạn đăng kiểm xe.
   - Bữa tối hôm nay & Danh sách đi chợ đồng bộ thời gian thực giữa vợ và chồng.
2. **`Lịch` (Calendar):**
   - Lịch Âm – Dương chuẩn thiên văn Hồ Ngọc Đức, ngày hoàng đạo, ngày rằm mùng một.
   - Lịch giỗ chạp dòng họ, lịch tiêm phòng, hạn đăng kiểm xe, vòng quay quan tâm gia đình.
3. **`Sổ Tay` (Vận Hành Toàn Diện):**
   - Chứa toàn bộ các mô-đun được bật (Thu chi, Vay nợ, Y tế, Học tập trẻ, Xe cộ, Ghi chú, Giấy tờ).
   - Có nút `⚙️ Quản lý mô-đun` cho phép gia đình bật/tắt tức thì.
4. **`Cá Nhân / Gia Đình / Dòng Họ` (Hub Hồ Sơ & Phả Hệ):**
   - Biến đổi linh hoạt theo Bộ chọn không gian ở thanh trên cùng.

---

## 5. Phân Định Mô-Đun: Core Luôn Bật vs. Tùy Chọn Linh Hoạt

- **Mô-Đun Cốt Lõi (Core - Luôn Bật):**
  - 💝 Nhịp Cầu Yêu Thương & Vòng Tròn Gắn Kết (Linh hồn hệ thống).
  - 💸 Thu Chi & Hóa Đơn Định Kỳ.
  - 📁 Két Giấy Tờ An Toàn Mã Hóa AES-256 & Ủy quyền khẩn cấp Break-Glass.
  - 🌳 Cây Phả Hệ Tương Tác Dual-View & Lịch Giỗ Chạp Âm Lịch.
- **Mô-Đun Mở Rộng (Optional - Bật/Tắt Theo Từng Gia Đình):**
  - 🚗 Phương Tiện Xe Cộ (Hạn đăng kiểm, bảo hiểm, thay dầu).
  - 🎓 Học Tập & Giáo Dục (Lịch thi, kết nối Quỹ Khuyến Học dòng họ).
  - 💳 Quản Lý Khoản Vay & Nợ Định Kỳ.
  - 👶 Sổ Tiêm Chủng & Con Nhỏ (0-5 tuổi).
  - 💊 Tủ Thuốc Gia Đình.
  - 📝 Ghi Chú Dùng Chung.
  - 🍲 Kế Hoạch Thực Đơn Tuần.
  - 🏆 Quỹ Khuyến Học & Sổ Vàng Khen Thưởng Dòng Họ.
  - 📖 Xuất Bản Sách Gia Phả PDF In Ấn.

---

## 6. Chế Độ Người Cao Tuổi Chuẩn Mực & Nút Báo Động SOS

- Xây dựng trên chuẩn typography lớn của Material Design 3, cỡ chữ 16–18px sắc nét, tương phản cao, chống mỏi mắt.
- **Nút Báo Động SOS Cực Đại:** Khi người già ở nhà trượt ngã hoặc cảm thấy mệt đột ngột, bấm giữ SOS $\rightarrow$ Kích hoạt chuông báo động reo lớn trên máy tất cả con cháu kèm số gọi 115.
- Hộp thư nhận tin nhắn yêu thương ân cần từ con cháu.
- Phím 1-chạm: "✓ XÁC NHẬN ĐÃ UỐNG THUỐC" và gọi nhanh cho con cái.
