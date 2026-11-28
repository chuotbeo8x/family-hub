# Rà soát giao diện theo từng màn — 28/11/2026

Cách làm: chụp từng màn bằng font thật (sáng, tối, trang dài, chữ lớn), nhìn ảnh, ghi lỗi, sửa ngay, chụp lại so sánh.

## Đợt 1 — Màn bắt đầu, chọn sổ, Hôm nay

| Màn | Lỗi nhìn thấy | Đã sửa |
|---|---|---|
| Chào mừng | Nhãn "Khuyên dùng" chen cạnh tiêu đề làm tiêu đề rớt 2 dòng; mũi tên dính góc trên; tiêu đề viết hoa lẫn lộn | Nhãn lên trên tiêu đề; mũi tên căn giữa; "Tạo gia đình mới" · "Tôi có mã mời" · "Máy của ông bà" (tin nhắn mời đổi theo) |
| Hôm nay – thẻ hỏi thăm | "Còn 0 ngày tới Giỗ…"; lặp "(cách ~49 km)" đã có ở dòng trên; tên bị cắt vì ghép ghi chú trong ngoặc | "Hôm nay giỗ …"; bỏ khoảng cách lặp; chỉ hiện tên |
| Hôm nay – 2 thẻ tóm tắt | Cao thấp lệch; "Uống thuốc hôm nay" rớt dòng | Bằng chiều cao; "Uống thuốc" |
| Hôm nay – Lịch hôm nay | Lặp lại 4 việc nhà đã có ở "Việc hôm nay" | Lịch hôm nay bỏ việc nhà (số đếm trên thẻ chào giữ nguyên) |
| Hôm nay – Việc hôm nay | Nhãn "Gia đình" lúc cùng hàng lúc rớt hàng, dòng không đều | Một dòng chữ "Gia đình · người làm · lặp lại" |
| Chuyển không gian | 2 nút đáy khác kiểu, chữ "Tạo thêm không gian" bị thu nhỏ | Cùng kiểu viền, "Tạo mới" · "Nhập mã mời" |
| Màn tạo hồ sơ, nhập mã, ghép máy, tối | Ổn | — |

## Đợt 2 — Lịch

| Màn | Lỗi nhìn thấy | Đã sửa |
|---|---|---|
| Bảng giỗ sắp tới (Lịch, Hôm nay) | "Còn 0 ngày" | Hàm chung `daysLeftLabel`: Hôm nay / Ngày mai / Còn N ngày |
| Chi tiết giỗ | Nút "Đọc Văn khấn Ngày Giỗ Gia Tiên (Bản chuẩn Đại Tộc…)" 2 dòng | "Đọc văn khấn" |
| Tổng hợp trong tuần | Việc lặp hằng ngày hiện 7 lần (26 mục) | Mỗi việc lặp hiện một lần (14 mục) |
| Form thêm lịch | Tiêu đề "Thêm Sự Kiện Mới"; 3 ô chọn không gian rớt hàng | "Thêm lịch" / "Sửa lịch"; `HubChoiceChips` ≤ 3 lựa chọn xếp đều một hàng (áp dụng cho mọi form) |
| Form thêm việc | "Giờ thực hiện (tùy chọn)" rớt dòng | "Giờ (tùy chọn)" |
| Mọi form | Nút Lưu mỗi form một màu (xanh ngọc, hổ phách…) | Nút Lưu luôn màu chính của theme |
| Lịch tuần, tháng, tối, mùa Tết | Ổn | — |
