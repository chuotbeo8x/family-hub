# Family Hub — Android APK Preview (v12)

Bản dựng Android Release APK mới nhất (**v12 — Trung tâm Thông báo Hành động, Hộp thư Duyệt & RSVP Mâm cỗ, và Tin nhắn Có Ngữ Cảnh 3 Kênh**) từ nhánh `feat/complete-spec-app` (`b8de359`).

## Tải cài đặt trực tiếp
- **Máy Android hiện đại (64-bit, khuyên dùng):** [family-hub-arm64-v8a.apk](https://github.com/chuotbeo8x/family-hub/raw/apk-preview/family-hub-arm64-v8a.apk) (~22.7 MB)
- **Máy Android cũ hơn (32-bit):** [family-hub-armeabi-v7a.apk](https://github.com/chuotbeo8x/family-hub/raw/apk-preview/family-hub-armeabi-v7a.apk) (~20.7 MB)

## Điểm mới nổi bật ở bản v12
1. **Trung tâm Thông báo Hành động (`InboxHubScreen` — mở từ Chuông + Badge đỏ trên AppBar):**
   - Phân cấp 4 mức ưu tiên (`P0 Khẩn cấp` → `P3 Gắn kết`), tự động tổng hợp nhắc thuốc, giỗ chạp, hóa đơn, việc nhà, duyệt hồ sơ & Break-Glass.
   - Xử lý **1 chạm ngay trên thông báo** (*Đã uống ngay*, *Đánh dấu đã trả*, *Hoàn thành*, *Duyệt hồ sơ*, *Thu hồi mở két khẩn cấp*, *Hoãn 30 phút*).
   - **3 Kênh thông báo Android độc lập** (`family_hub_emergency`, `family_hub_reminders`, `family_hub_messages`), tôn trọng **Giờ yên tĩnh 22:00–06:30** (riêng P0 SOS & Break-Glass luôn xuyên qua), kèm tùy chọn **Bản tin tóm tắt sáng (Daily Digest)**.
2. **Tin nhắn có Ngữ cảnh (3 Kênh — Không loãng tin như Zalo):**
   - **Góc Gia Đình:** Nhắn nhanh + Ghim + Trả lời trích dẫn + Thả cảm xúc (`❤️ 👍 🙏`) + **Smart Action Chip** tự động phát hiện số tiền trong tin nhắn để **Ghi vào Thu Chi** hoặc **Tạo Việc Nhà** chỉ bằng 1 chạm.
   - **Bảng Tin Dòng Họ:** Chỉ Trưởng họ / Ban quản trị đăng thông báo chính thức (chống spam nhóm họ), hỗ trợ xác nhận đã xem & chuyển tiếp nhanh sang Zalo/SMS.
   - **Hộp Thư Ông/Bà 2 chiều:** Trên **Chế Độ Người Cao Tuổi**, Ông/Bà có 4 nút **trả lời nhanh 1 chạm chữ cực lớn** (*Đã đọc cảm ơn con*, *Đã uống thuốc*, *Ông/Bà khỏe*, *Gọi lại cho con*) không cần gõ bàn phím.
3. **Hộp thư Cần duyệt & RSVP Tính Mâm Cỗ:**
   - Gom duyệt nhận hồ sơ (`ProfileClaimRequest`), thu hồi mã mời, kiểm soát Break-Glass 48h, và **Xác nhận tham dự (RSVP) Lễ Giỗ Tổ / Họp mặt** tự động cộng tổng số người lớn/trẻ em và **ước tính số mâm cỗ (6 người/mâm)**.
