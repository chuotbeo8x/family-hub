# Family Hub — Android APK Preview (v13)

Bản dựng Android Release APK mới nhất (**v13 — Nâng cấp sâu UX Today, Lịch, Sổ Tay, Đồng bộ Chọn Ngày/Giờ 100% & Tối ưu Dữ liệu Lớn**) từ nhánh `feat/complete-spec-app` (`ed0cff7`).

## Tải cài đặt trực tiếp
- **Máy Android hiện đại (64-bit, khuyên dùng):** [family-hub-arm64-v8a.apk](https://github.com/chuotbeo8x/family-hub/raw/apk-preview/family-hub-arm64-v8a.apk) (~22.8 MB)
- **Máy Android cũ hơn (32-bit):** [family-hub-armeabi-v7a.apk](https://github.com/chuotbeo8x/family-hub/raw/apk-preview/family-hub-armeabi-v7a.apk) (~20.8 MB)

## Điểm mới nổi bật ở bản v13
1. **Today — Hero Card sống động & Điều hướng trực quan:**
   - **Dynamic Living Hero Card:** Tự đổi nền Gradient & lời khuyên theo **Lễ/Giỗ/Rằm > Thời tiết khắc nghiệt > Khung giờ Sáng/Trưa/Chiều/Tối**, hiện Weather/Location Pill & số việc còn lại bấm được ngay.
   - **Nhịp Cầu Yêu Thương dạng Carousel vuốt ngang (`PageView` + `1/N` + chấm chuyển trang):** Xử lý gọn đến 5 gợi ý hỏi thăm/sự kiện liền kề mà không kéo dài màn hình.
   - **Sự kiện mở chi tiết tại chỗ (`showUnifiedCalendarItemDetailSheet`):** Bấm bất kỳ sự kiện nào trên Today sẽ mở Sheet chi tiết (Văn khấn, Tọa độ mộ phần, RSVP mâm cỗ, Sửa/Xóa) thay vì đá đột ngột sang tab Lịch.
   - **Đi thẳng đúng sự kiện từ Quick Glance:** Bấm *Uống thuốc hôm nay* mở danh sách cữ thuốc để tick/bật tắt chuông ngay; bấm *Giỗ sắp tới* mở thẳng chi tiết ngày Giỗ.
   - **Việc cần làm hôm nay:** Chip lọc có số lượng rõ ràng (`Tất cả (N)` | `Của tôi (M)`), tách riêng ô checkbox (đánh dấu xong) với bấm vào dòng (mở chi tiết giao việc).
   - **Sắp tới trong 7 ngày -> Xem tất cả:** Chuyển sang Tab Lịch (chế độ Tuần) và **tự động cuộn mượt xuống thẳng mục `Tổng hợp trong tuần`**.
2. **Lịch — Banner Ngày Giỗ Sắp Tới thông minh:**
   - Bấm vào banner *NGÀY GIỖ SẮP TỚI* mở ngay **Sheet Chi Tiết Ngày Giỗ** (Văn khấn, Dẫn đường GPS mộ phần, RSVP mâm cỗ) kèm nút *"Xem ngày này trên Lịch tuần"* tự chuyển ngày & cuộn mượt lên đầu trang.
3. **Sổ Tay — Tài Chính & Tủ Thuốc nâng cấp rõ ràng:**
   - **Tài Chính:** Phân định rõ **Thanh Ghi chi nhanh 1 dòng ⚡** (cho khoản chi hằng ngày, kèm nút mở Form đầy đủ & SnackBar *Sửa chi tiết* 1 chạm) với nút nổi **`+ Thu / Chi chi tiết`** (ghi Khoản Thu, chọn Danh mục/Quỹ). Bổ sung thanh tìm kiếm & đổi ô *Ngày đóng hóa đơn* sang `HubSelectField` (ngày 1–31).
   - **Y tế & Thuốc:** Nâng cấp bộ đặt lịch uống thuốc với **Bộ chọn giờ 24h (`HubTimePickerField`)**, **Thời điểm uống** (*Trước ăn / Sau ăn / Trước ngủ / Bất kỳ*), **Lặp lại theo thứ (`T2–CN`)** và **Công tắc bật/tắt chuông nhắc độc lập** ngay trên cả form lẫn thẻ thuốc.
4. **100% Đồng bộ Bộ Chọn Ngày & Giờ + Kiến trúc Tải Dữ Liệu Lớn:**
   - Thay toàn bộ các ô nhập chữ `dd/mm/yyyy`, `dd/mm`, `HH:mm` trên toàn app (Tài chính, Y tế, Học tập, Xe cộ, Cá nhân, Thành viên, Gia phả, Onboarding) bằng **`HubDatePickerField`** & **`HubTimePickerField`**.
   - **Hiệu năng mượt khi dữ liệu lớn:** Debounce lưu SQLite 300ms (`_schedulePersist`), phân trang cửa sổ 20 mục (`Xem thêm`) cho Lịch sử Giao dịch, Thông báo & Tin nhắn, cùng hàm phân trang cursor (`paginateByCursor`) + endpoint `POST /api/inbox/paginate` trên Backend.
