# Đặc tả: SOS biết ai đã nhận

- Trạng thái: **đã làm** (11/12/2026): máy chủ PR #106, app PR #107. Chờ deploy functions + firestore:rules và thử theo mục 8.
- Ngày: 11/12/2026
- Hướng đã chọn: **cách B** (DEC-037). Tài liệu tìm hiểu: Claude Doc "Gia Ký: tìm hiểu 5 hướng nâng cấp còn lại (Đợt 5)".
- Công sức: **Vừa**

---

## 1. Mục tiêu

Khi ông bà (hoặc bất kỳ ai) bấm SOS, người gửi và cả nhà biết ngay ai đã nhận và đang lo việc; nếu một lúc chưa ai nhận thì máy người gửi gợi ý gọi người kế tiếp, để không ai bị bỏ lại một mình.

## 2. Bản này có / Bản này chưa có

**Có:**
- Màn báo SOS ở máy người nhận có thêm nút lớn **"Tôi đang xử lý"**.
- Ai bấm nút đó thì:
  - máy người gửi hiện "Lan đang xử lý" (kèm giờ) nếu đang mở màn SOS, và nhận thông báo "Lan đang xử lý" nếu đã đóng màn;
  - những người khác trong nhà nhận một thông báo nhỏ "Lan đang xử lý SOS của bà", để họ biết đã có người lo nhưng vẫn mở xem được.
- Nhiều người cùng bấm thì hiện đủ tên, theo thứ tự bấm.
- Máy người gửi, nếu đang mở màn SOS, tự đếm: **3 phút** sau khi báo đi mà chưa ai bấm "Tôi đang xử lý" thì hiện khung "Chưa ai nhận. Gọi {người kế tiếp}?" với nút gọi người kế tiếp trong danh sách SOS (người sau người đã gọi đầu tiên). Hết người thì gợi ý gọi 115.
- Màn báo SOS ở máy người nhận cũng hiện ai đã nhận, để người đến sau biết.

**Chưa có (để sau):**
- Máy chủ tự gửi nhắc lần hai cho cả nhà khi chưa ai nhận (cách C).
- Chia sẻ vị trí liên tục trong lúc SOS.
- Tự gọi điện mà không cần người gửi bấm.
- Nút "Tôi đang xử lý" ngay trên thông báo (không cần mở app). Bản này phải mở màn báo SOS rồi bấm.

## 3. Cách dùng từng bước

**Người nhận:**
1. Nhận thông báo SOS như hiện nay → bấm vào → mở màn báo SOS.
2. Thấy nút **"Tôi đang xử lý"** ở trên cùng, phía trên Gọi và Mở bản đồ.
3. Bấm → nút đổi thành "Bạn đang xử lý" và dưới đó hiện danh sách "Đã nhận: Lan 15:32".

**Người gửi:**
1. Bấm SOS → báo cả nhà như hiện nay.
2. Màn SOS hiện thêm dòng trạng thái:
   - Chưa ai nhận: "Đang chờ người nhà nhận…".
   - Có người nhận: "Lan đang xử lý" (chữ to, màu yên tâm).
3. Sau 3 phút chưa ai nhận: khung "Chưa ai nhận. Gọi Minh?" với nút **Gọi Minh** to. Bấm thì gọi như các nút gọi hiện có.

**Người khác trong nhà:**
- Nhận thêm một thông báo "Lan đang xử lý SOS của bà". Mở ra vẫn là màn báo SOS, thấy ai đã nhận.

## 4. Các tình huống khác

- **Người gửi đóng màn SOS trước 3 phút:** không có gợi ý gọi tiếp (máy không đếm khi đã đóng). Khi có người nhận, người gửi vẫn nhận thông báo "{tên} đang xử lý".
- **SOS gửi khi mất mạng (đang chờ mạng):** chỉ bắt đầu đếm 3 phút khi báo đã tới máy chủ.
- **Người nhận mất mạng khi bấm:** nút hiện "Đang gửi…", có mạng thì gửi. Không có mạng thì người khác không biết; app không báo "đã nhận" khi chưa gửi được.
- **SOS thử (chế độ thử):** không gửi gì thật, nút "Tôi đang xử lý" chỉ hiện để xem, ghi rõ "Đây là thử".
- **SOS cũ hơn 30 phút:** không cho bấm nhận nữa (giống giới hạn gửi hiện có), chỉ xem.
- **Danh sách SOS trống hoặc người gửi chọn gọi 115 trước:** gợi ý gọi tiếp là 115.
- **Người gửi không có trong danh sách người nhận** (không tự nhận SOS của mình).

## 5. Quy tắc

- Chỉ thành viên của nhà mới bấm nhận được, và chỉ nhận thay chính mình (không bấm thay người khác).
- Mỗi người nhận một lần cho mỗi SOS; bấm lại không gửi thêm thông báo.
- Người gửi không bấm nhận SOS của chính mình.
- Thông báo "đang xử lý" không bị chặn bởi giờ yên lặng (cùng mức khẩn với SOS), nhưng chỉ gửi một lần mỗi người nhận.
- Thời gian chờ gợi ý gọi tiếp: 3 phút, cố định trong bản này.

## 6. Thông tin cần lưu

Mỗi lần ai đó bấm nhận một SOS:
- người bấm (tài khoản, tên hiển thị);
- giờ bấm.

Lưu dưới chính báo SOS đó, chỉ người trong nhà đọc được. Không có thông tin nhạy cảm mới (vị trí vẫn nằm ở báo SOS như hiện nay). Không cần chuyển dữ liệu cũ.

## 7. Chữ chính trên màn hình

- Nút người nhận: "Tôi đang xử lý"; sau khi bấm: "Bạn đang xử lý"
- Danh sách: "Đã nhận: {tên} {giờ}"
- Trạng thái ở máy người gửi: "Đang chờ người nhà nhận…" / "{tên} đang xử lý" / "{tên} và {số} người khác đang xử lý"
- Khung gợi ý: "Chưa ai nhận. Gọi {tên}?" · nút "Gọi {tên}" · "Gọi 115"
- Thông báo cho người gửi: tiêu đề "{tên} đang xử lý", nội dung "{tên} đã nhận báo SOS của bạn."
- Thông báo cho người khác: tiêu đề "{tên} đang xử lý SOS của {người gửi}", nội dung "Mở để xem vị trí và gọi nếu cần."
- Quá 30 phút: "SOS này đã cũ, chỉ xem được."
- Chế độ thử: "Đây là thử, không ai nhận được."

Mọi chữ để trong tệp ngôn ngữ (tiếng Việt và tiếng Anh).

## 8. Tiêu chí hoàn thành

- [ ] Máy A bấm SOS, máy B mở thông báo thấy nút "Tôi đang xử lý".
- [ ] Máy B bấm nút: máy A hiện "B đang xử lý" trong vài giây; máy C nhận thông báo "B đang xử lý SOS của A".
- [ ] Máy C bấm nhận tiếp: máy A hiện "B và 1 người khác đang xử lý"; không ai nhận thêm thông báo thứ hai từ máy B.
- [ ] Máy A bấm SOS, không ai bấm nhận: sau 3 phút máy A hiện "Chưa ai nhận. Gọi {người thứ hai trong danh sách}?"; bấm thì mở cuộc gọi.
- [ ] Danh sách SOS chỉ có một người: sau 3 phút gợi ý "Gọi 115".
- [ ] Người ngoài nhà không đọc hay ghi được phần "đã nhận" (kiểm tự động luật dữ liệu).
- [ ] Một người không ghi được "đã nhận" thay người khác (kiểm tự động luật dữ liệu).
- [ ] SOS thử không tạo "đã nhận" thật và không gửi thông báo.

## 9. Công sức ước tính

**Vừa.** Máy chủ thêm một hàm gửi thông báo khi có người nhận (dùng lại cách gửi SOS và chống gửi trùng đã có); luật dữ liệu thêm phần "đã nhận"; app thêm nút, dòng trạng thái, bộ đếm 3 phút ở màn SOS. Cần deploy functions và firestore:rules sau khi gộp.
