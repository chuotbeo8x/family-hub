# Family Hub — Android APK Preview (v9)

Bản cài đặt Android release mới nhất từ nhánh `feat/complete-spec-app` (commit `58e73e4`, 33/33 test PASS, 0 lỗi/cảnh báo phân tích).

## Link tải trực tiếp
- **Máy Android hiện đại (64-bit, khuyên dùng):** [family-hub-arm64-v8a.apk](https://github.com/chuotbeo8x/family-hub/raw/apk-preview/family-hub-arm64-v8a.apk) (~22.2 MB)
- **Máy Android đời cũ (32-bit):** [family-hub-armeabi-v7a.apk](https://github.com/chuotbeo8x/family-hub/raw/apk-preview/family-hub-armeabi-v7a.apk) (~20.3 MB)

## Điểm mới nổi bật trong bản v9
1. **Chế độ Riêng tư (Privacy Mode) trên thanh trên cùng:** Thay nút Chế độ Người cao tuổi quá nổi bật trên AppBar bằng nút con mắt thanh lịch để ẩn/hiện nhanh số tiền & SĐT (có thể tắt/bật trong Cài đặt). Chế độ Người cao tuổi nằm gọn trong Cài đặt & Tab Cá nhân (kèm xác nhận khi thoát).
2. **Custom Select toàn bộ ứng dụng (24/24 vị trí):** Thay toàn bộ Dropdown mặc định bằng `HubSelectField` (bottom sheet có tìm kiếm tiếng Việt không dấu, phân nhóm, mô tả) & `HubChoiceChips` chạm 1 lần.
3. **Tách bạch hoàn toàn Mã PIN hệ thống vs Mã PIN Family Hub (Phương án A):** Sinh trắc học thuần (`biometricOnly: true`) không gọi PIN mở khóa màn hình Android; mã PIN riêng của ứng dụng được băm SHA-256 có muối và đồng bộ phiên tự động khóa giữa Két Giấy Tờ & Ghi chú nhạy cảm.
4. **Nhịp Cầu Yêu Thương tự động (CareEngine) + GPS thật cho SOS:** Gỡ bỏ form nhập tay, tự động tính điểm gợi ý theo chu kỳ hỏi thăm, khoảng cách GPS/tỉnh thành, thời tiết thực tế (Open-Meteo), ngày giỗ, sinh nhật, lịch thi, thuốc men & ngày lễ Việt Nam; SOS tự động đính kèm link Google Maps tọa độ GPS vào SMS khẩn cấp.
5. **Mộ Phần & Chỉ Đường cho người đã mất trên Gia Phả:** Lưu nghĩa trang, chỉ dẫn vị trí, tọa độ GPS (1 chạm lấy GPS hoặc dán link Google Maps), ảnh bia mộ; hỗ trợ **Chỉ đường Google Maps** & **Chia sẻ vị trí mộ** ngay từ Gia phả và Lịch giỗ (kèm cột nơi an nghỉ trong PDF Gia Phả).
6. **Lịch Rằm, Mùng 1, 24 Tiết Khí chuẩn thiên văn & Ngày Lễ Việt Nam:** Hiển thị trên Lịch & Banner Hôm Nay kèm nút 1 chạm mở thẳng Văn khấn Nếp Nhà hoặc danh sách Mộ phần dịp Thanh Minh / Ông Táo / Giao Thừa.
7. **Lặp lại công việc Theo Thứ (`T2–CN`) & Theo Giờ (`Mỗi X giờ`):** Bổ sung giờ thực hiện, chọn nhiều thứ trong tuần, chọn chu kỳ theo giờ trong khung giờ hoạt động và tự động làm mới trạng thái hoàn thành theo từng kỳ.
