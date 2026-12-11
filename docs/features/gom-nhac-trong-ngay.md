# Đặc tả: Gom nhắc trong ngày

- Trạng thái: **đã làm** (11/12/2026, PR gom nhắc trong ngày). Chờ deploy `functions`.
- Ngày: 11/12/2026
- Hướng đã chọn: **cách B** (DEC-038). Tài liệu tìm hiểu: Claude Doc "Gia Ký: tìm hiểu 5 hướng nâng cấp còn lại (Đợt 5)".
- Công sức: **Nhỏ**

---

## 1. Mục tiêu

Mỗi người trong nhà, trong họ muốn sáng nào cũng chỉ nhận **một** thông báo gom hết việc cần nhớ trong ngày (giỗ sắp tới, hạn xe), thay vì nhiều thông báo rời, để đỡ phiền và không tắt luôn thông báo của app.

## 2. Bản này có / Bản này chưa có

**Có:**
- Lần nhắc buổi sáng (7:30 giờ Việt Nam) gộp theo từng người: mọi việc của người đó trong ngày, từ mọi nhà và họ người đó ở, thành **một thông báo**.
- Chỉ có một việc thì gửi như hiện nay (giữ câu cũ, rõ hơn).
- Thông báo gộp: tiêu đề nói số việc, nội dung liệt kê ngắn từng việc, việc gấp nhất đứng đầu. Bấm vào mở màn Hôm nay.
- Thứ tự trong thông báo gộp: giỗ hôm nay → tiên thường hôm nay → giỗ sắp tới (gần trước) → hạn xe (gần trước).
- Mỗi việc vẫn theo bật/tắt riêng của máy: tắt "Nhắc giỗ" thì việc giỗ không có trong thông báo gộp của máy đó.
- Giờ yên lặng vẫn giữ: nếu 7:30 đang trong giờ yên lặng của máy thì thông báo gộp đợi hết giờ yên lặng như hiện nay.

**Chưa có (để sau):**
- Chọn giờ nhận (6:00, 7:30, 20:00 tối hôm trước) (cách C).
- Gộp cả thông báo tin nhắn, lời mời, việc được giao. Những thông báo này vẫn gửi ngay khi có.
- Thư điện tử tóm tắt tuần.
- SOS luôn gửi ngay, không bao giờ gộp.

## 3. Cách dùng từng bước

Người dùng không phải làm gì.

1. 7:30 sáng, điện thoại nhận một thông báo, ví dụ:
   - Tiêu đề: "Hôm nay có 3 việc cần nhớ"
   - Nội dung: "Giỗ ông Nguyễn Văn A hôm nay · Giỗ bà B còn 3 ngày · Xe 29A-123.45 hết đăng kiểm còn 7 ngày"
2. Bấm vào → mở màn Hôm nay, thấy đủ từng việc như hiện nay.
3. Ngày chỉ có một việc: thông báo như cũ, ví dụ "Giỗ ông Nguyễn Văn A còn 3 ngày".

## 4. Các tình huống khác

- **Ngày không có việc nào:** không có thông báo.
- **Nội dung dài quá:** hiện 3 việc đầu, cuối thêm "và {số} việc khác".
- **Máy chạy app bản cũ:** vẫn nhận thông báo gộp (thông báo do máy chủ gửi), bấm vào mở app như bình thường.
- **Máy chủ lỗi giữa chừng:** lần chạy sau không gửi trùng việc đã gửi (giữ cách chống gửi trùng hiện có, theo từng việc).
- **Một máy tắt "Nhắc giỗ", máy khác bật** (cùng một người): mỗi máy nhận đúng phần mình bật.
- **Sau khi gộp chỉ còn một việc cho máy đó** (vì máy tắt loại kia): máy nhận câu một việc.

## 5. Quy tắc

- Mỗi người nhận tối đa một thông báo nhắc buổi sáng mỗi ngày (mỗi máy).
- Ai nhận việc nào vẫn theo quy tắc hiện có: giỗ người trên gia phả của họ chỉ nhắc người có người đó trong phạm vi; hạn xe chỉ nhắc người trong nhà có xe đó.
- Ngôn ngữ thông báo theo ngôn ngữ của từng máy như hiện nay.
- Không đổi lịch chạy: 7:30 sáng giờ Việt Nam mỗi ngày.

## 6. Thông tin cần lưu

Không thêm thông tin mới. Dấu "đã gửi" của từng việc giữ như hiện nay để không gửi trùng. Không cần chuyển dữ liệu cũ.

## 7. Chữ chính trên màn hình

- Tiêu đề gộp: "Hôm nay có {số} việc cần nhớ"
- Nội dung: từng việc nối bằng " · ", mỗi việc dùng câu ngắn:
  - "Giỗ {người} hôm nay"
  - "Tiên thường {người} hôm nay"
  - "Giỗ {người} còn {số} ngày"
  - "Xe {biển số} hết {loại hạn} còn {số} ngày"
- Phần đuôi khi dài: "và {số} việc khác"
- Thông báo một việc: giữ câu hiện có.

Mọi chữ để trong phần chữ của máy chủ (tiếng Việt và tiếng Anh).

## 8. Tiêu chí hoàn thành

- [ ] Ngày có 3 việc cho một người: máy người đó nhận đúng một thông báo "Hôm nay có 3 việc cần nhớ", giỗ hôm nay đứng đầu.
- [ ] Ngày chỉ có một việc: nhận thông báo một việc như cũ.
- [ ] Người ở cả nhà và họ: việc của cả hai nằm trong cùng một thông báo.
- [ ] Máy tắt "Nhắc giỗ": thông báo gộp của máy đó không có việc giỗ.
- [ ] Hơn 3 việc: hiện 3 việc và "và {số} việc khác".
- [ ] Chạy lại lần nhắc buổi sáng trong cùng ngày: không ai nhận thêm thông báo (kiểm tự động).
- [ ] SOS, tin nhắn, lời mời vẫn đến ngay, không chờ 7:30.

## 9. Công sức ước tính

**Nhỏ.** Chỉ sửa phần nhắc hằng ngày trên máy chủ: thay vì gửi từng việc, gom theo người rồi gửi. Dùng lại cách gửi, giờ yên lặng và chống trùng đã có. Cần deploy functions sau khi gộp.
