# Đặc tả: Tiếng Anh và giờ theo nơi ở

- Trạng thái: **đã làm** (11/12/2026). Chỉ sửa app; máy chủ đã đọc trường `language` sẵn nên không cần deploy.
- Khác đặc tả khi làm:
  - Chọn ngôn ngữ là một thanh ba nút ("Tiếng Việt", "English", "Theo máy") ngay dưới "Cỡ chữ" trong Cài đặt → Hiển thị, giống cách chọn giao diện sáng tối, thay cho một dòng mở ra danh sách.
  - Rà 59 câu tiếng Anh còn dấu tiếng Việt: đều là tên riêng, tên món, lễ tết, từ tử vi hoặc tên cột người dùng gõ vào (ví dụ "Họ và tên", "Mã cha", thẻ "Dị ứng"), nên giữ nguyên. Thêm kiểm tự động: tệp tiếng Anh không được có câu tiếng Việt nào khác ngoài danh sách đó.
  - Dòng giờ Việt Nam hiện trong thẻ chi tiết của ngày giỗ và ngày lễ trên Lịch.
  - Dart không cho biết tên múi giờ của máy, chỉ biết giờ lệch. App chọn múi giờ có cùng giờ lệch vào tháng 1 và tháng 7 (để giờ mùa hè đổi đúng lúc), ưu tiên giờ Việt Nam.
- Ngày: 11/12/2026
- Hướng đã chọn: **cách B, làm bản nhỏ để thử** (DEC-041). Tài liệu tìm hiểu: Claude Doc "Gia Ký: tìm hiểu 5 hướng nâng cấp còn lại (Đợt 5)".
- Công sức: **Vừa**

---

## 1. Mục tiêu

Người nhà ở nước ngoài, hoặc con cháu quen tiếng Anh, muốn dùng Gia Ký bằng tiếng Anh và được nhắc đúng giờ nơi mình đang ở, trong khi ngày giỗ và ngày âm vẫn tính theo Việt Nam như cả họ.

## 2. Bản này có / Bản này chưa có

**Có:**
- Cài đặt → **Ngôn ngữ**, ba lựa chọn: **Tiếng Việt** (mặc định), **English**, **Theo máy** (máy đặt tiếng Anh thì dùng English, còn lại tiếng Việt).
- Đổi ngôn ngữ là app đổi ngay, không cần mở lại. Mỗi máy chọn riêng.
- Thông báo từ máy chủ theo ngôn ngữ đã chọn trên máy đó (hiện đang theo ngôn ngữ của máy).
- Rà và dịch nốt khoảng 59 câu tiếng Anh còn để tiếng Việt (giữ nguyên tên riêng).
- **Nhắc trên máy theo giờ nơi đang ở:** nhắc có giờ (uống thuốc, việc, sự kiện có giờ, nhắc giỗ trên máy) đổ chuông theo giờ của máy, không còn cố định giờ Việt Nam. Ví dụ nhắc 7:30 thì ở Mỹ cũng kêu 7:30 sáng giờ Mỹ.
- **Ngày giỗ, ngày âm, Tết vẫn tính theo giờ Việt Nam** cho mọi người, để cả họ cùng một ngày.
- Máy không ở giờ Việt Nam: thẻ giỗ và ngày âm có thêm một dòng nhỏ nói giờ Việt Nam, ví dụ "Ở Việt Nam là sáng thứ Bảy 14/3; chỗ bạn là tối thứ Sáu 13/3".

**Chưa có (để sau):**
- Thông báo nhắc buổi sáng từ máy chủ gửi theo giờ nơi mỗi người ở (cách C). Bản này máy chủ vẫn gửi lúc 7:30 giờ Việt Nam.
- Ngôn ngữ khác ngoài tiếng Việt và tiếng Anh.
- Dịch dữ liệu người dùng nhập (tên đợt quỹ, ghi chú…), dữ liệu mẫu, cách xưng hô họ hàng, lời chúc gợi ý: giữ tiếng Việt.
- Dịch trang quản trị.
- Ô "Hôm nay" và mục Hôm nay theo ngày nơi đang ở (bản này vẫn theo ngày Việt Nam).

## 3. Cách dùng từng bước

**Đổi ngôn ngữ:**
1. Mở Cài đặt → **Ngôn ngữ** (dòng phụ hiện ngôn ngữ đang dùng).
2. Chọn **English** → app đổi sang tiếng Anh ngay.
3. Lần sau nhận thông báo từ máy chủ cũng bằng tiếng Anh.

**Dùng ở nước ngoài:**
1. Bay sang Mỹ, điện thoại tự đổi giờ.
2. Nhắc uống thuốc 8:00 vẫn kêu 8:00 sáng giờ Mỹ.
3. Mở Lịch: ngày giỗ ông vẫn là ngày Việt Nam, kèm dòng "Ở Việt Nam là sáng thứ Bảy 14/3; chỗ bạn là tối thứ Sáu 13/3".

## 4. Các tình huống khác

- **Câu chưa có bản tiếng Anh:** hiện câu tiếng Việt (không hiện ô trống).
- **Dữ liệu nhập bằng tiếng Việt** (tên người, tên đợt quỹ): giữ nguyên khi chuyển sang English.
- **Đổi múi giờ khi đang có nhắc đã đặt:** app đặt lại các nhắc theo giờ mới khi mở app.
- **Máy ở giờ Việt Nam:** không hiện dòng giờ Việt Nam (như hiện nay).
- **Bản web:** chọn ngôn ngữ giống điện thoại; nhắc trên web không có báo thức nên không đổi.
- **Ngày "Hôm nay" trên lịch:** vẫn là ngày ở Việt Nam như hiện nay. Nhắc "8:00 ngày 13/3" kêu lúc 8:00 ngày 13/3 giờ nơi đang ở.
- **Máy đặt tiếng Anh, app để mặc định Tiếng Việt:** từ bản này thông báo từ máy chủ sẽ bằng tiếng Việt (theo app), không theo máy nữa. Muốn tiếng Anh thì chọn English hoặc Theo máy.

## 5. Quy tắc

- Ngày âm, ngày giỗ, nếp giỗ của họ luôn tính theo giờ Việt Nam (UTC+7), ở mọi máy và máy chủ. Lý do: giờ lệch làm ngày đầu tháng âm khác nhau; năm 1985 Tết Việt Nam và Trung Quốc lệch nhau một tháng.
- Giỗ vẫn làm đúng ngày hoặc trước, không bao giờ sau (quy tắc của DEC-036): dòng giờ Việt Nam chỉ giải thích, không dời ngày.
- Ngôn ngữ chọn theo từng máy, không theo tài khoản.
- Mặc định là tiếng Việt cho mọi máy, kể cả máy đặt tiếng Anh, để không đổi gì với người đang dùng.

## 6. Thông tin cần lưu

- Trên máy: ngôn ngữ đã chọn.
- Trong thông tin máy gửi lên máy chủ (đã có, dùng cho thông báo): ngôn ngữ đã chọn thay cho ngôn ngữ của máy.

Không có thông tin nhạy cảm. Không cần chuyển dữ liệu cũ.

## 7. Chữ chính trên màn hình

- Dòng trong Cài đặt: "Ngôn ngữ" · dòng phụ: "Tiếng Việt" / "English" / "Theo máy"
- Lựa chọn: "Tiếng Việt" · "English" · "Theo máy" (tên ngôn ngữ luôn viết bằng chính ngôn ngữ đó)
- Dòng giờ Việt Nam: "Ở Việt Nam là {buổi} {thứ} {ngày}; chỗ bạn là {buổi} {thứ} {ngày}"
- Bản tiếng Anh dùng bảng thuật ngữ (`docs/thuat-ngu.md`): Family, Clan, Admin…

Mọi chữ để trong tệp ngôn ngữ (tiếng Việt và tiếng Anh).

## 8. Tiêu chí hoàn thành

- [ ] Chọn English: mọi màn chính (Hôm nay, Lịch, Gia phả, Quỹ họ, Cài đặt) hiện tiếng Anh, không còn câu tiếng Việt ngoài tên riêng và dữ liệu đã nhập.
- [ ] Chọn lại Tiếng Việt: app về tiếng Việt ngay.
- [ ] Máy chọn English nhận thông báo từ máy chủ bằng tiếng Anh.
- [ ] Đổi múi giờ máy sang New York, đặt nhắc 8:00: nhắc kêu 8:00 giờ New York.
- [ ] Cùng máy đó: ngày giỗ trên Lịch trùng với máy ở Việt Nam, có dòng "Ở Việt Nam là…".
- [ ] Máy ở giờ Việt Nam: không có dòng giờ Việt Nam.
- [ ] Kiểm tự động: tệp tiếng Anh không còn câu có dấu tiếng Việt ngoài danh sách tên riêng được phép.
- [ ] Kiểm tự động quét 1950–2100 vẫn qua: ngày giỗ không đổi khi máy ở múi giờ khác.

## 9. Công sức ước tính

**Vừa.** Phần dịch đã có; bản này bật tiếng Anh, thêm chọn ngôn ngữ, rà câu sót, đổi báo thức trên máy sang giờ nơi ở và thêm dòng giờ Việt Nam. Máy chủ chỉ đọc ngôn ngữ đã chọn (thông tin máy đã có), có thể cần deploy functions nếu đổi tên trường.
