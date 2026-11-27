# Family Hub — Android APK Preview (v11)

Bản dựng Android Release APK mới nhất (**v11 — Luồng Thành Viên, Khởi Tạo, Đăng Nhập Tiến Dần, Liên Kết Hồ Sơ / QR / Gộp Trùng & Đa Không Gian 1–N**) từ nhánh `feat/complete-spec-app` (`802c1eb`).

## Tải cài đặt trực tiếp
- **Máy Android hiện đại (64-bit, khuyên dùng):** [family-hub-arm64-v8a.apk](https://github.com/chuotbeo8x/family-hub/raw/apk-preview/family-hub-arm64-v8a.apk) (~22.5 MB)
- **Máy Android cũ hơn (32-bit):** [family-hub-armeabi-v7a.apk](https://github.com/chuotbeo8x/family-hub/raw/apk-preview/family-hub-armeabi-v7a.apk) (~20.6 MB)

## Điểm mới nổi bật ở bản v11
1. **Mô hình định danh thống nhất (`Account` – `PersonRecord` – `SpaceMembership`)**: Liên kết một `personId` xuyên suốt Hồ sơ Cá nhân, Gia đình, Dòng họ và Gia phả với 4 trạng thái vòng đời (`Đã xác thực`, `Đã gửi mời`, `Quản lý hộ`, `Đã mất`) và đồng bộ 2 chiều có tôn trọng quyền riêng tư `sharePhoneWithClan`.
2. **Xưng hô tương đối theo góc nhìn (`RelativeKinshipResolver`)**: Tự động tính quan hệ tiếng Việt (`Vợ`/`Chồng`, `Bố chồng`/`Mẹ vợ`, `Bố`/`Mẹ`, `Con`...) dựa trên đồ thị gia phả và người đang xem.
3. **Màn hình Khởi tạo lần đầu (`OnboardingScreen`) 4 hướng**:
   - Tạo mới Gia đình thật sạch 100% dữ liệu mẫu (2 bước: hồ sơ của bạn + tổ ấm & thêm nhanh người thân).
   - Gia nhập bằng Mã mời / QR (`FH-XXXX`, `CL-XXXX`).
   - Ghép máy cho Ông/Bà bằng QR không cần mật khẩu (`SR-XXXX`, hiệu lực 30 phút) vào thẳng Chế Độ Người Cao Tuổi.
   - Xem thử với dữ liệu mẫu (kèm banner chuyển nhanh sang "Tạo gia đình thật").
4. **Đăng nhập tiến dần (Offline-First Progressive Auth)**: Dùng ngoại tuyến hoàn toàn, nâng cấp bất cứ lúc nào bằng SĐT OTP (tự động nhận hồ sơ khớp SĐT) hoặc Google, tách biệt hoàn toàn với Khóa Két sắt (Vân tay + Mã PIN riêng).
5. **Quản trị hồ sơ nâng cao**: Mời đích danh 1–1, mã mời nhóm kèm duyệt yêu cầu nhận hồ sơ (`ProfileClaimRequest`), cảnh báo trùng lặp khi thêm thành viên, công cụ Gộp hồ sơ trùng bảo toàn liên kết gia phả (`mergeDuplicatePersons`), và chuyển quyền Quản trị / Trưởng họ 2 bước an toàn.
6. **Đa không gian 1–N (Nhiều Gia đình & Nhiều Dòng họ)**: Tạo và chuyển đổi linh hoạt giữa nhiều Tổ ấm (nhà riêng, nhà nội, nhà ngoại) và nhiều Dòng họ (họ nội, họ ngoại) ngay trên Bộ chọn Không gian.
