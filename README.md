# Family Hub — Android APK Preview (v14)

Bản dựng Android Release APK mới nhất (**v14 — Bố cục Hero Card Today 5 tầng Phương án A + Giao diện Lễ Hội Sinh Động tự động theo Âm/Dương lịch**) từ nhánh `feat/complete-spec-app` (`53776fb`).

## Tải cài đặt trực tiếp
- **Máy Android hiện đại (64-bit, khuyên dùng):** [family-hub-arm64-v8a.apk](https://github.com/chuotbeo8x/family-hub/raw/apk-preview/family-hub-arm64-v8a.apk) (~22.8 MB)
- **Máy Android cũ hơn (32-bit):** [family-hub-armeabi-v7a.apk](https://github.com/chuotbeo8x/family-hub/raw/apk-preview/family-hub-armeabi-v7a.apk) (~20.9 MB)

## Điểm mới nổi bật ở bản v14
1. **Hero Card Today — Bố cục Phương án A thoáng & 0 cắt chữ:**
   - **Hàng 1:** Pill Thời tiết & Địa điểm (`☀️ 24°C • Hà Nội`) đối xứng với pill vàng `N việc hôm nay`.
   - **Hàng 2:** Lời chào cá nhân đứng riêng 1 hàng (`Chào buổi sáng, Bố Hùng`) kèm huy hiệu mùa lễ (khi đang dịp lễ).
   - **Hàng 3:** Ngày Dương lịch full-width (`Thứ Năm, 27/11/2026`).
   - **Hàng 4:** Cụm Âm lịch nằm ngay sát dưới Dương lịch, full-width và **không bao giờ cắt chữ (`...`)**, hiện đủ Ngày/Tháng ÂL (kể cả tháng nhuận) • Năm Can Chi • Tiết Khí.
   - **Hàng 5:** Giờ Hoàng đạo đứng riêng 1 hàng phía dưới đường phân cách mảnh.
2. **Hệ thống Giao diện Lễ Hội Sinh Động toàn App (Tự động 100% offline theo Âm & Dương lịch):**
   - Hỗ trợ **9 chủ đề mùa lễ**: *Tết Nguyên Đán* (hoa mai/đào rơi), *Năm Mới Dương Lịch* (pháo hoa mảnh), *Giáng Sinh Noel* (bông tuyết rơi), *Valentine 14/2* (trái tim bay), *Ngày Phụ Nữ 8/3 & 20/10* (cánh hoa), *Tết Trung Thu* (trăng rằm & đèn lồng), *Lễ Vu Lan* (hoa sen), *Giỗ Tổ Hùng Vương / Thanh Minh* (trống đồng di sản), và *Sinh Nhật Cá Nhân* (confetti).
   - Tự xử lý ưu tiên khi trùng ngày (*Tết Nguyên Đán > Vu Lan / Trung Thu / Giỗ Tổ > Noel / Năm Mới > 14/2 / 8/3 / 20/10 > Sinh nhật*).
   - Đổi tinh tế đồng bộ cả **Light & Dark Mode** (sắc nền canvas pha nhẹ 3–4%, điểm nhấn AppBar / Bottom Dock / Nút / Viền, Hero Gradient + hoạt ảnh vector 60fps nhẹ CPU, riêng Chế độ Người cao tuổi giữ tương phản cao không hiệu ứng rơi).
   - **Xem thử nhanh trong Cài đặt:** Mở **Cài đặt → Ứng dụng → Chủ đề lễ hội / Xem thử nhanh** để trải nghiệm ngay cả 9 mùa lễ bất kỳ lúc nào!
