# Family Hub — Bản Cài Đặt Android APK (v10)

Bản build phát hành mới nhất từ nhánh `feat/complete-spec-app` (commit `0efbc5f`, `35/35` kiểm thử tự động đạt).

## Tải file APK trực tiếp

- **Điện thoại Android phổ biến (64-bit, khuyên dùng):** [family-hub-arm64-v8a.apk](https://github.com/chuotbeo8x/family-hub/raw/apk-preview/family-hub-arm64-v8a.apk) (~22.3 MB)
- **Điện thoại Android đời cũ (32-bit):** [family-hub-armeabi-v7a.apk](https://github.com/chuotbeo8x/family-hub/raw/apk-preview/family-hub-armeabi-v7a.apk) (~20.3 MB)

## Điểm mới trong bản v10 (Design System, Dark Mode 100% & Độ mượt 60/120fps)

1. **Đồng nhất Design System & Dark Mode 100%:** Chuẩn hóa 5 bậc bo góc (`HubRadius`), hệ màu thích ứng Sáng/Tối toàn diện (`AppTheme`), xử lý triệt để toàn bộ thẻ nền sáng bị lệch màu ở Chế độ Tối (Bếp nhà & Đi chợ, Tài chính, Két sắt, Sơ đồ Gia phả, Sổ tay).
2. **Tối ưu hiệu năng & 60/120fps:** Thêm cơ chế cache theo revision (`stateRevision`) cho `unifiedEventsForDate` & `computeCareSuggestions` (giảm hàng chục lần tính lại trên Lịch tháng xuống O(1)), bọc `RepaintBoundary` quanh các Hero Banner và Canvas Gia phả.
3. **Nâng cấp trải nghiệm & chuyển động mượt mà:**
   - Thanh trạng thái & điều hướng Android đổi màu tự động theo Sáng/Tối/Người cao tuổi.
   - Thanh dock đổi màu nhấn động theo từng Không gian (Cá nhân / Gia đình / Dòng họ).
   - Chạm lại tab đang mở để cuộn mượt về đầu trang; kéo xuống để làm mới GPS & thời tiết ở tab Hôm Nay.
   - Vuốt ngang trên Lịch tuần/tháng để chuyển tuần/tháng mượt mà.
   - Tự động khóa bảo mật khi thoát app ra nền (khi cài tự khóa "Ngay lập tức").
   - Phản hồi xúc giác nhẹ (`HubHaptics`), hiệu ứng nhấn thẻ (`0.985`), hiệu ứng chuyển trang `HubPageRoute`, và thông báo `showHubSnackBar` kèm nút **Hoàn tác** 1 chạm khi tạm hoãn/ẩn người thân.
