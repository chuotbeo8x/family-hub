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

## Đợt 3 — Sổ tay

| Màn | Lỗi nhìn thấy | Đã sửa |
|---|---|---|
| Lưới Sổ tay | Khoảng trống lớn giữa icon và tên (chữ bị đẩy xuống đáy thẻ) | Chữ ngay dưới icon, thẻ thấp hơn, tên tối đa 2 dòng |
| Tab trong mục (Y tế · Thực đơn · Học tập) | 3 tab dồn trái, bên phải trống | ≤ 3 tab chia đều cả chiều ngang |
| Tủ thuốc | Tên kèm giờ rớt dòng; mô tả 3 dòng; dòng chuông rớt dòng | Tên một dòng (giờ nằm ở dòng nhắc), mô tả và dòng nhắc mỗi thứ một dòng |
| Việc nhà | 3 nhãn (người, lặp, hạn) rớt 2 hàng | Một dòng chữ "Người · Lặp · Hạn" |
| Kế hoạch | Khoảng ngày hiện ô vuông (mũi tên → không có trong font) | Dùng "–" |
| Form kế hoạch | Nút "Đến 28/12/2026" rớt dòng | Nhãn ngày giữ một dòng |
| Form ghi chú | "Dùng chung Gia đình / Riêng tư Cá nhân" dài | "Gia đình / Cá nhân" |
| Học tập | Còn dòng "Ngày thi sẽ hiện trong Lịch." | Bỏ |
| Thực đơn, Nếp nhà, Ghi chú | Ổn | — |

## Đợt 4 — Thu chi, Vay, Két, Xe, Khuyến học, In gia phả

| Màn | Lỗi nhìn thấy | Đã sửa |
|---|---|---|
| Hoá đơn, Khuyến học, Kế hoạch | Thùng rác đỏ ở từng dòng, nặng mắt | Icon xoá màu xám; đỏ chỉ ở bước xác nhận |
| Vay & trả góp | Số dư nợ đỏ to như báo lỗi | Màu chữ thường |
| Form thu chi | "Ghi Thu / Chi Mới" | "Thêm thu / chi" |
| Két | "Mở Khóa Két Giấy Tờ"; "Ủy quyền khẩn cấp cho người thân" rớt dòng | "Mở két"; "Mở két khẩn cấp" |
| In gia phả, Xe (sáng, tối) | Ổn | — |

## Đợt 5 — Gia đình, Gia phả, Hộp thư

| Màn | Lỗi nhìn thấy | Đã sửa |
|---|---|---|
| Hồ sơ cá nhân | Chính mình mang nhãn "Quản lý hộ"; 3 nhãn rớt 2 hàng; "Sửa Hồ sơ" | Một dòng "Sinh … · Nhóm máu …"; bỏ nhãn quản lý hộ; "Sửa hồ sơ" |
| Danh sách thành viên | (đã sửa trước: `HubMemberRow`) | — |
| Hộp thư – thông báo giỗ | "Hôm nay tới Giỗ…" sai câu | "Hôm nay giỗ…" / "Còn N ngày tới giỗ…" |
| Hộp thư – hoá đơn | "hàng tháng" lặp ở dòng phụ và dòng chú thích | Dòng phụ "Dự kiến …k đ", chú thích "Gia đình · Hạn ngày 28" |
| Hộp thư – tin nhắn | Dòng giải thích dưới thanh kênh | Bỏ |
| Gia phả – cây | Mở ra lệch phải, không thấy nhánh thứ hai | Mở ra căn giữa theo bề rộng cây |
| Gia phả – 360° | "TÂM (EGO)"; nhãn "MẠNG LƯỚI 360° • TÂM: …" bị cắt; người ở giữa lệch phải | "TRUNG TÂM"; bỏ nhãn thừa; mở ra căn giữa |
| Cần duyệt, hồ sơ người (chữ lớn), tối | Ổn | — |

## Đợt 6 — Cài đặt, Người cao tuổi

| Màn | Lỗi nhìn thấy | Đã sửa |
|---|---|---|
| Cài đặt – Cá nhân | Nút "Đăng nhập SĐT / Google" rớt 2 dòng; tài khoản mình mang nhãn "Quản lý hộ"; câu giải thích "Chọn vị trí của bạn để Sơ đồ Họ hàng…" | "Đăng nhập" một dòng; bỏ nhãn; ô chọn "Tôi trên cây gia phả" không kèm giải thích; mục đổi tên "Gia phả" |
| Người cao tuổi – SOS | Nút "Nhắn tin cho Trần Thị Mai (Vợ)" rớt 2 dòng | "Nhắn Trần Thị Mai", một dòng |
| Cài đặt – Ứng dụng, Không gian; Người cao tuổi màn chính | Ổn | — |

## Kiểm tra cuối
- Chụp lại 233 ảnh (sáng, tối, trang dài, chữ lớn, tablet, mùa lễ): không màn nào tràn chữ (quét tự động vạch báo tràn).
- Bộ chụp chưa mở được form thêm ở Y tế và Két (hai màn này không có nút nổi) — lỗi của kịch bản chụp, không phải của app.
- 96 test qua.
