# Family Hub — Android APK Preview (v8)

- **Branch nguồn:** `feat/complete-spec-app` (`f01c94c`)
- **Kiểm thử:** `flutter analyze` (0 lỗi, 0 cảnh báo) · `flutter test` (**27/27 PASS**)

## Tải cài đặt trực tiếp
- **Máy Android đời mới (64-bit, khuyên dùng):** [`family-hub-arm64-v8a.apk`](https://github.com/chuotbeo8x/family-hub/raw/apk-preview/family-hub-arm64-v8a.apk) (~21.8 MB)
- **Máy Android đời cũ (32-bit):** [`family-hub-armeabi-v7a.apk`](https://github.com/chuotbeo8x/family-hub/raw/apk-preview/family-hub-armeabi-v7a.apk) (~19.8 MB)

## Điểm mới nổi bật bản v8
1. **Chọn thành viên chuẩn hóa (`HubMemberPicker`)** thay toàn bộ ô tự gõ tên ở Việc nhà (chọn nhiều người + lọc `"Việc của tôi"`), Kế hoạch & đầu việc, Y tế/Tiêm chủng, Học tập/Khuyến học, Xe cộ, Nếp Nhà (gồm cả tiền nhân Gia phả) và SOS/Ủy quyền Két (tự điền SĐT & quan hệ), kèm nút **`+ Thêm thành viên mới`** ngay trong danh sách.
2. **Chọn mối quan hệ chuẩn hóa (`HubRelationPicker`)** với bộ gợi ý riêng cho Gia đình & Dòng họ + mục `"Khác"` linh hoạt, tách riêng ghi chú/tên thân mật.
3. **Phân cấp quản trị thành viên (`SpaceAccessLevel`)**: Gia đình 3 cấp (`Quản trị` · `Thành viên` · `Cần chăm sóc / Chỉ xem`), Dòng họ 4 cấp (`Trưởng họ` · `Ban quản trị` · `Thành viên họ` · `Chỉ xem`), bảo vệ Quản trị viên cuối cùng, phân quyền UI thực tế + chế độ **"Trải nghiệm dưới góc nhìn thành viên"** trong Cài đặt Cá nhân.
4. **Chip lọc "Tất cả" chỉ dùng icon** gọn gàng trên tab Hôm Nay và Lịch.
5. **Khóa Ghi Chú Nhạy Cảm** (mật khẩu WiFi, mã khóa cửa...): che nội dung ngoài danh sách (`••••••••`), yêu cầu vân tay/mã PIN khi mở và hỗ trợ sao chép nhanh 1 chạm.
