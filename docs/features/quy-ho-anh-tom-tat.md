# Đặc tả: Quỹ họ, ảnh tóm tắt để gửi nhóm

- Trạng thái: **đã làm** (11/12/2026). Chỉ sửa app, không cần deploy máy chủ.
- Khác đặc tả khi làm:
  - App chưa lưu ngày đóng sổ, nên ảnh chỉ ghi "Đã đóng sổ" (không có ngày). Muốn có ngày thì phải lưu thêm, để sau.
  - Dòng đầu ảnh ghi đúng tên họ như trong app (ví dụ "Họ Nguyễn"), không thêm chữ "Họ" lần nữa.
  - Câu xác nhận viết là "Thủ quỹ đã xác nhận {số}/{số} khoản thu" cho dễ đọc.
- Ngày: 11/12/2026
- Hướng đã chọn: **cách A, làm bản nhỏ để thử** (DEC-040). Tài liệu tìm hiểu: Claude Doc "Gia Ký: tìm hiểu 5 hướng nâng cấp còn lại (Đợt 5)".
- Công sức: **Nhỏ**

---

## 1. Mục tiêu

Thủ quỹ của họ muốn gửi một ảnh tóm tắt thu chi của từng đợt quỹ vào nhóm Zalo của họ, để các cụ và người không mở app vẫn thấy quỹ rõ ràng, không phải đọc tệp PDF.

## 2. Bản này có / Bản này chưa có

**Có:**
- Trong menu của một đợt quỹ (cạnh "Xuất báo cáo PDF") có thêm **"Chia sẻ ảnh tóm tắt"**.
- Ảnh dọc một trang, chữ to, đọc được trên điện thoại, gồm:
  - tên họ, tên đợt quỹ, ngày lập ảnh;
  - **Tổng thu**, **Tổng chi**, **Còn lại** (ba số to nhất);
  - số người hoặc số hộ đã đóng;
  - tối đa 5 khoản chi lớn nhất (nội dung, số tiền, ngày);
  - dòng cuối "Đã thủ quỹ xác nhận {số}/{số} khoản thu" và "Lập từ Gia Ký".
- Khoản thu thủ quỹ chưa xác nhận và khoản đã huỷ không tính vào ảnh, giống bản PDF.
- Bấm chia sẻ mở bảng chia sẻ của máy (Zalo, Messenger, lưu ảnh…). Trên web thì tải ảnh về.
- Đợt bật "Ẩn số tiền với người ngoài": ảnh không có số tiền của từng người (bản này vốn không liệt kê từng người đóng).

**Chưa có (để sau):**
- Bảng theo từng nhà, từng chi: nhà nào đã góp, còn thiếu (cách C).
- Trang web chỉ xem cho người không cài app (cách B).
- Tự gửi ảnh định kỳ.
- Danh sách tên người đóng trên ảnh.

## 3. Cách dùng từng bước

1. Mở Dòng họ → Quỹ họ → chọn một đợt quỹ.
2. Bấm nút menu của đợt → **Chia sẻ ảnh tóm tắt**.
3. Thấy ảnh xem trước → bấm **Chia sẻ** → chọn Zalo → chọn nhóm của họ → gửi.

## 4. Các tình huống khác

- **Đợt chưa có khoản nào:** ảnh vẫn tạo được, ba số là 0, có câu "Chưa có khoản thu chi nào."
- **Chưa có khoản chi:** phần "Khoản chi lớn nhất" ghi "Chưa có khoản chi."
- **Đợt đã đóng sổ:** ảnh ghi thêm "Đã đóng sổ ngày {ngày}".
- **Mất mạng:** vẫn tạo được ảnh từ dữ liệu trên máy, ghi rõ "Số liệu đến {giờ} {ngày}".
- **Người không có quyền:** không thấy mục "Chia sẻ ảnh tóm tắt".
- **Tên đợt hoặc nội dung chi quá dài:** cắt bớt, thêm "…".

## 5. Quy tắc

- Chỉ người quản lý quỹ (thủ quỹ, quản trị họ, ban kiểm soát, như quyền hiện có với quỹ) tạo được ảnh, vì ảnh có tổng số tiền.
- Ảnh tạo ngay trên máy, không gửi lên máy chủ, không lưu lại trong app.
- Số liệu giống hệt bản PDF của cùng đợt, cùng thời điểm.

## 6. Thông tin cần lưu

Không lưu gì mới. Ảnh có số tiền của quỹ họ: người chia sẻ tự chọn nơi gửi. Không cần chuyển dữ liệu cũ.

## 7. Chữ chính trên màn hình

- Mục menu: "Chia sẻ ảnh tóm tắt"
- Nút ở màn xem trước: "Chia sẻ" · trên web: "Tải ảnh"
- Trên ảnh: "Quỹ {tên đợt}" · "Họ {tên họ}" · "Tổng thu" · "Tổng chi" · "Còn lại" · "{số} người đã đóng" · "Khoản chi lớn nhất" · "Đã thủ quỹ xác nhận {số}/{số} khoản thu" · "Lập ngày {ngày} từ Gia Ký"
- Trống: "Chưa có khoản thu chi nào." · "Chưa có khoản chi."
- Đóng sổ: "Đã đóng sổ ngày {ngày}"
- Ngoại tuyến: "Số liệu đến {giờ} {ngày}"

Mọi chữ để trong tệp ngôn ngữ (tiếng Việt và tiếng Anh).

## 8. Tiêu chí hoàn thành

- [ ] Thủ quỹ mở một đợt có thu và chi, bấm "Chia sẻ ảnh tóm tắt": thấy ảnh với Tổng thu, Tổng chi, Còn lại khớp bản PDF.
- [ ] Bấm Chia sẻ, chọn Zalo, gửi được ảnh vào nhóm; ảnh đọc rõ trên điện thoại.
- [ ] Khoản thu chưa xác nhận và khoản đã huỷ không tính vào ảnh.
- [ ] Có 7 khoản chi: ảnh chỉ hiện 5 khoản lớn nhất.
- [ ] Thành viên thường (không quản lý quỹ) không thấy mục này.
- [ ] Trên web: bấm Tải ảnh thì tải được tệp ảnh.

## 9. Công sức ước tính

**Nhỏ.** Dùng lại số liệu và cách tính của bản PDF đã có, dựng ảnh trên máy và mở bảng chia sẻ. Chỉ sửa app, không cần deploy máy chủ.
