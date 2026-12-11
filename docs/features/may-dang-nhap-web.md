# Đặc tả: Quản lý máy đăng nhập web

- Trạng thái: **đã làm** (11/12/2026, PR máy đăng nhập web). Chờ deploy `functions` và `firestore:rules`.
- Chưa làm: dòng phụ "{số} máy" trong Cài đặt (mục nằm trong bảng Tài khoản, mở ra mới thấy danh sách).
- Ngày: 11/12/2026
- Hướng đã chọn: **cách A** (DEC-039). Tài liệu tìm hiểu: Claude Doc "Gia Ký: tìm hiểu 5 hướng nâng cấp còn lại (Đợt 5)".
- Công sức: **Nhỏ đến Vừa**

---

## 1. Mục tiêu

Người dùng đã từng mở Gia Ký bản web trên máy tính (ở cơ quan, quán net, máy người quen) muốn xem từ điện thoại những máy nào đang đăng nhập, và đăng xuất từng máy, để yên tâm không ai đọc được sổ tay gia đình khi mình quên đăng xuất.

## 2. Bản này có / Bản này chưa có

**Có:**
- Màn mới **"Máy đăng nhập web"** trong Cài đặt → Tài khoản.
- Danh sách mọi lần đăng nhập web còn hiệu lực của tài khoản, mỗi dòng có:
  - tên trình duyệt và máy (ví dụ "Chrome trên Windows"), lấy như lúc quét mã QR;
  - cách đăng nhập (quét mã QR, Google, email);
  - ngày đăng nhập và lần dùng gần nhất;
  - nút **Đăng xuất**.
- Nút **"Đăng xuất tất cả máy web"** ở cuối danh sách.
- Bấm Đăng xuất: máy web đó tự thoát ngay nếu đang mở và có mạng; nếu đang tắt hoặc mất mạng thì thoát ngay lần mở hoặc có mạng tiếp theo.
- Máy web bỏ không **30 ngày** (không mở lần nào) thì tự thoát và biến khỏi danh sách.
- Trên bản web, cũng có màn này cho chính tài khoản (đánh dấu "Máy này").

**Chưa có (để sau):**
- Báo trên điện thoại khi có máy web mới đăng nhập (cách C).
- Chặn ngay ở tầng dữ liệu để máy đã bị đăng xuất không đọc được gì kể cả khi cố giữ phiên (cách B).
- Danh sách điện thoại đã đăng nhập (chỉ có máy web trong bản này).
- Vị trí hay địa chỉ mạng của máy.

## 3. Cách dùng từng bước

**Xem và đăng xuất một máy:**
1. Mở Cài đặt → Tài khoản → **Máy đăng nhập web**.
2. Thấy danh sách, ví dụ "Chrome trên Windows · quét mã QR · đăng nhập 05/12 · dùng gần nhất hôm qua 21:10".
3. Bấm **Đăng xuất** ở dòng đó → hỏi lại "Đăng xuất Chrome trên Windows?" → bấm Đăng xuất.
4. Dòng biến khỏi danh sách. Nếu máy đó đang mở Gia Ký, màn hình về trang đăng nhập và hiện "Tài khoản đã đăng xuất máy này từ điện thoại."

**Đăng xuất hết:**
1. Cùng màn → bấm **Đăng xuất tất cả máy web** → hỏi lại → bấm Đăng xuất tất cả.
2. Danh sách trống, các máy web đều thoát. Điện thoại đang dùng không bị thoát.

## 4. Các tình huống khác

- **Chưa đăng nhập web lần nào:** "Chưa có máy web nào đăng nhập tài khoản này."
- **Mất mạng trên điện thoại:** danh sách hiện bản cũ kèm "Đang ngoại tuyến"; nút Đăng xuất bị mờ, có câu "Cần có mạng để đăng xuất máy khác."
- **Máy web đang tắt khi bị đăng xuất:** dòng biến khỏi danh sách ngay; máy đó thoát lúc mở lại. Màn ghi rõ: "Máy đang tắt sẽ thoát khi mở lại."
- **Đăng xuất chính máy web đang dùng (trên bản web):** như bấm Đăng xuất thường.
- **Đăng nhập web trước khi có tính năng này:** những máy đó không có trong danh sách. Nút "Đăng xuất tất cả máy web" vẫn đẩy được cả những máy này ra (dùng cách đăng xuất mọi phiên của tài khoản, rồi điện thoại đang dùng tự đăng nhập lại). Màn có câu nhỏ giải thích điều này.
- **Xoá app trên điện thoại:** không ảnh hưởng máy web.

## 5. Quy tắc

- Mỗi người chỉ thấy và đăng xuất được máy web của chính tài khoản mình. Quản trị nhà không thấy máy của người khác.
- Mỗi lần đăng nhập web tạo một dòng. Đăng xuất thường trên web thì xoá dòng đó.
- Lần dùng gần nhất cập nhật tối đa một lần mỗi giờ cho mỗi máy (để không tốn lượt ghi).
- Bỏ không 30 ngày: tự thoát.
- Tối đa 20 dòng mỗi tài khoản; lần đăng nhập thứ 21 xoá dòng cũ nhất (máy đó thoát).

## 6. Thông tin cần lưu

Với mỗi lần đăng nhập web, trong phần riêng của tài khoản:
- mã phiên (ngẫu nhiên);
- tên trình duyệt và máy (đã có lúc quét QR);
- cách đăng nhập;
- giờ đăng nhập, lần dùng gần nhất.

Không lưu địa chỉ mạng, vị trí. Thông tin hơi nhạy cảm (cho biết dùng máy gì), chỉ chủ tài khoản đọc được. Không cần chuyển dữ liệu cũ.

## 7. Chữ chính trên màn hình

- Tên màn và dòng trong Cài đặt: "Máy đăng nhập web"
- Dòng phụ trong Cài đặt: "{số} máy" / "Chưa có máy nào"
- Mỗi dòng: "{trình duyệt} trên {hệ điều hành}" · "Quét mã QR" / "Google" / "Email" · "Đăng nhập {ngày}" · "Dùng gần nhất {thời gian}"
- Đánh dấu: "Máy này"
- Nút: "Đăng xuất" · "Đăng xuất tất cả máy web"
- Hỏi lại: "Đăng xuất {tên máy}?" · "Đăng xuất tất cả máy web?" kèm "Những máy này phải đăng nhập lại."
- Trống: "Chưa có máy web nào đăng nhập tài khoản này."
- Ngoại tuyến: "Cần có mạng để đăng xuất máy khác."
- Ghi chú: "Máy đang tắt sẽ thoát khi mở lại."
- Trên máy web bị đẩy ra: "Tài khoản đã đăng xuất máy này từ điện thoại."
- Tự thoát sau 30 ngày: "Lâu không dùng nên máy này đã tự đăng xuất."

Mọi chữ để trong tệp ngôn ngữ (tiếng Việt và tiếng Anh).

## 8. Tiêu chí hoàn thành

- [ ] Quét mã QR đăng nhập web: điện thoại thấy dòng mới "… · Quét mã QR" trong Máy đăng nhập web.
- [ ] Bấm Đăng xuất ở dòng đó khi máy web đang mở: máy web về trang đăng nhập trong vài giây, kèm câu báo.
- [ ] Đăng xuất khi máy web đang tắt: mở lại thì máy web ở trang đăng nhập.
- [ ] Đăng xuất tất cả: mọi máy web thoát, điện thoại vẫn dùng bình thường.
- [ ] Bấm Đăng xuất thường trên web: dòng biến khỏi danh sách.
- [ ] Người khác không đọc được danh sách máy của mình (kiểm tự động luật dữ liệu).
- [ ] Máy web không mở 30 ngày: tự thoát (kiểm tự động với ngày giả).

## 9. Công sức ước tính

**Nhỏ đến Vừa.** Máy chủ ghi một dòng khi đăng nhập QR (đã có sẵn bước nhận vé); bản web tự ghi dòng khi đăng nhập cách khác và tự thoát khi dòng của mình bị xoá; app thêm một màn trong Cài đặt; luật dữ liệu thêm phần máy web. Cần deploy functions và firestore:rules sau khi gộp.
