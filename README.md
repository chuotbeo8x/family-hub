# Family Hub & Clan Operating System (Sổ Tay Gia Đình & Phả Hệ Dòng Họ)

Hệ điều hành gia đình và phả hệ dòng họ đa tầng theo mô hình mạng lưới từ dưới lên (Bottom-up Social Graph), tích hợp cơ chế Push Notification native và "Nhịp Cầu Yêu Thương" gắn kết các thế hệ.

---

## 📚 Tài Liệu Dự Án

- **Tài liệu Thiết kế Kỹ thuật (Design Document):** [docs/superpowers/specs/2026-11-26-family-hub-design.md](docs/superpowers/specs/2026-11-26-family-hub-design.md)
- **Kế hoạch Triển khai TDD (Implementation Plan):** [docs/superpowers/plans/2026-11-26-family-hub.md](docs/superpowers/plans/2026-11-26-family-hub.md)
- **Bản Mẫu Giao Diện Tương Tác (Interactive UI Prototype):** [prototype/index.html](prototype/index.html)

---

## 🏛️ Kiến Trúc Cốt Lõi

1. **4 Nhóm Điều Hướng Chuẩn:** `Today`, `Lịch`, `Sổ Tay`, `Cá Nhân / Gia Đình / Dòng Họ`.
2. **Cơ Chế Mô-Đun Động:** Mô-đun Core mặc định theo tính chất không gian + Mô-đun Optional bật/tắt linh hoạt theo nhu cầu từng gia đình (Xe cộ, Con nhỏ, Ghi chú chung, Quỹ khuyến học).
3. **Linh Hồn Hệ Thống:** Nhịp Cầu Yêu Thương nhắc nhở quan tâm bố mẹ theo ngữ cảnh thời tiết, sau khám bệnh, chu kỳ 5–7 ngày.
4. **Chế Độ Người Cao Tuổi Thanh Lịch:** Lịch Âm to rõ, ngày giỗ chạp, nút xác nhận uống thuốc 1-chạm, và Nút Báo Động Khẩn Cấp SOS.
