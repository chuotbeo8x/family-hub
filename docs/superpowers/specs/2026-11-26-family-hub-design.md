# Tài Liệu Thiết Kế: Sổ Tay Gia Đình & Phả Hệ Dòng Họ Phân Tán (Family Hub & Clan Operating System)

- **Ngày cập nhật:** 2026-11-26
- **Trạng thái:** Bản Hoàn Chỉnh Toàn Diện (Final Comprehensive Specification)
- **Tác giả:** Antigravity (AI Architect) & Đối tác Dự án

---

## 1. Mục Đích & Linh Hồn Của Hệ Thống (Intent & The Soul)

Hệ thống không chỉ là một công cụ quản lý chi tiêu hay vẽ gia phả khô khan. **Linh hồn cốt lõi của ứng dụng là "Gắn kết, Nhắc nhở và Lan tỏa yêu thương giữa các thế hệ trong gia đình Việt Nam".**

- Mỗi cá nhân sở hữu Sổ tay riêng (sức khỏe cá nhân, chi tiêu riêng, giấy tờ tùy thân, việc cần làm).
- Mỗi người có thể tạo hoặc tham gia nhiều "Gia đình / Tổ ấm" với phân quyền độc lập.
- Các gia đình và thành viên kết nối với nhau để kiến tạo nên **Cây gia phả Dòng họ**.
- **"Nhịp Cầu Yêu Thương" là Module CORE của toàn hệ thống:** Mặc định luôn bật ở mọi không gian, kích hoạt các nhắc nhở tinh tế dựa trên thời tiết rét đậm/nắng nóng, sau khi đi viện khám về, hoặc chu kỳ 5–7 ngày con chưa gọi điện cho bố mẹ.

---

## 2. Phân Tích Độ Tuổi & Các Mô-Đun Nghiệp Vụ Toàn Diện

Hệ thống bao phủ trọn vẹn nhu cầu của cả 6 thế hệ trong gia đình:

| Nhóm Tuổi | Mối Quan Tâm & Nhu Cầu Cốt Lõi | Mô-Đun Đáp Ứng |
| :--- | :--- | :--- |
| **0 – 5 tuổi (Mầm non)** | Tiêm chủng theo lịch, theo dõi chiều cao/cân nặng WHO, dị ứng thức ăn/thuốc | **Mô-đun Tiêm Chủng & Phát Triển Trẻ** |
| **6 – 17 tuổi (Học sinh)** | Thời khóa biểu, lịch thi học kỳ, học phí, khen thưởng học tập | **Mô-đun Học Tập & Giáo Dục** (Tự động kết nối đề xuất nhận thưởng từ Quỹ Khuyến Học Dòng Họ) |
| **18 – 25 tuổi (Thanh niên)** | Giấy tờ tùy thân (CCCD, bằng lái), lịch giỗ họ/Tết để về quê, sổ chi tiêu riêng | **Sổ Cá Nhân + Lịch Giỗ Họ + Cây Gia Phả** |
| **26 – 55 tuổi (Trụ cột)** | Quỹ sinh hoạt, hóa đơn, xe cộ, nợ mua nhà/xe, đi chợ, phân công việc nhà | **Quỹ Chung, Hóa Đơn, Xe Cộ, Quản Lý Khoản Vay & Nợ Định Kỳ** |
| **56 – 69 tuổi (Nghỉ hưu)** | Lịch khám định kỳ viện, sổ lương hưu, quản lý mâm cỗ giỗ họ, quỹ dòng tộc | **Sức Khỏe Định Kỳ, Phả Hệ & Giỗ Chạp Âm Lịch** |
| **70+ tuổi (Người già)** | Lịch Âm, nhắc uống thuốc, an toàn khẩn cấp, gọi con cháu | **Chế Độ Người Cao Tuổi + Nút Báo Động Khẩn Cấp SOS** |

---

## 3. Kiến Trúc Mô-Đun: Core Luôn Bật vs. Tùy Chọn Linh Hoạt

```
┌────────────────────────────────────────────────────────────────────────┐
│               MÔ-ĐUN CỐT LÕI (CORE - LUÔN BẬT TOÀN HỆ THỐNG)           │
├────────────────────────────────────────────────────────────────────────┤
│ 💝 NHỊP CẦU YÊU THƯƠNG & GẮN KẾT:                                      │
│    • Nhắc con gọi điện hỏi thăm bố mẹ theo chu kỳ và thời tiết rét đậm │
│    • Phím 1-chạm: Gọi điện ngay / Gửi tin nhắn yêu thương ấm áp        │
│    • Hộp thư yêu thương nhận lời chúc của con cháu                     │
│ 💸 Thu Chi & Hóa Đơn Định Kỳ (Cá nhân & Gia đình)                      │
│ 📁 Két Giấy Tờ An Toàn Mã Hóa AES-256 & Ủy quyền khẩn cấp Break-Glass   │
│ 🌳 Cây Phả Hệ Tương Tác Dual-View & Lịch Giỗ Chạp Âm Lịch (Dòng Họ)    │
└────────────────────────────────────────────────────────────────────────┘

┌────────────────────────────────────────────────────────────────────────┐
│ MÔ-ĐUN MỞ RỘNG (OPTIONAL - TỪNG GIA ĐÌNH BẬT/TẮT LINH HOẠT THEO NHU CẦU)│
├────────────────────────────────────────────────────────────────────────┤
│ 🚗 Phương Tiện Xe Cộ: Hạn đăng kiểm ô tô, bảo hiểm xe, mốc thay dầu    │
│ 🎓 Học Tập & Giáo Dục: Lịch thi học kỳ, kết nối Quỹ Khuyến Học họ      │
│ 💳 Quản Lý Khoản Vay & Nợ: Dư nợ mua nhà/xe, lịch nộp lãi ngân hàng    │
│ 👶 Sổ Tiêm Chủng & Con Nhỏ: Bật khi có bé, tắt khi con đã lớn          │
│ 💊 Tủ Thuốc Gia Đình: Theo dõi tồn kho thuốc trong nhà, hạn sử dụng    │
│ 📝 Ghi Chú Dùng Chung: Mật khẩu Wifi, mã cửa từ, size quần áo cả nhà   │
│ 🍲 Kế Hoạch Thực Đơn Tuần & Phân công việc nhà xoay tua                │
│ 🏆 Quỹ Khuyến Học Dòng Họ & Sổ Vàng Khen Thưởng                        │
│ 📖 Xuất Bản Sách Gia Phả PDF Chuẩn Khổ In Ấn                           │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 4. Kiến Trúc 4 Nhóm Điều Hướng Chuẩn Mực

1. **`Today` (Hôm Nay):**
   - Thẻ nổi bật: **💝 Nhịp Cầu Yêu Thương** (Gợi ý gọi điện hỏi thăm người thân).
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

## 5. Chế Độ Người Cao Tuổi Chuẩn Mực & Nút Báo Động SOS

- Không vỡ layout, dùng cỡ chữ 15–18px sắc nét, tương phản cao, chống mỏi mắt.
- **Nút Báo Động SOS Cực Đại:** Khi người già bị trượt ngã hoặc cảm thấy mệt đột ngột, bấm giữ SOS $\rightarrow$ Lập tức kích hoạt chuông báo động reo lớn trên máy tất cả con cháu kèm số 115.
- Hộp thư nhận tin nhắn yêu thương ân cần từ con cháu.
- Phím 1-chạm: "✓ XÁC NHẬN ĐÃ UỐNG THUỐC" và gọi nhanh cho con cái.

---

## 6. Quyết Định Kỹ Thuật

- **Client:** Flutter (Dart) tối ưu Native Push (FCM), Local Notifications ngoại tuyến và Interactive Graph Tree.
- **Backend:** Node.js (TypeScript) + PostgreSQL (Supabase) với Row-Level Security (RLS) cách ly từng gia đình.
- **Thuật toán:** Đồ thị quan hệ chống chu trình, Âm lịch Việt Nam chuẩn, mã hóa AES-256 cho két giấy tờ.
- **Cổng mở:** Bot Telegram/Zalo chat nhập liệu nhanh; Zalo Mini App.
