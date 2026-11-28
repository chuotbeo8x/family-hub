# Tiến độ

## Đang dở
- Chờ chủ dự án thử APK sau 5 đợt sửa giao diện.

## Việc tiếp theo
- Duyệt đặc tả đăng nhập & dùng chung giữa các máy (`docs/features/dang-nhap-dong-bo.md`), xác nhận 5 giả định ở mục 14. Đây là điều kiện trước của gói Cá nhân · Gia đình · Dòng họ (đặc tả đã duyệt).
- Hỏi lại khi rời form còn thay đổi chưa lưu (cần theo dõi thay đổi riêng từng form).
- Chốt bảng thuật ngữ (mục 5 báo cáo rà soát) vào PATTERNS.md; tên nhóm Sổ tay ("Tài Chính", "Công Việc & Kế Hoạch"…) còn viết hoa vì đang là dữ liệu trong state.
- Thêm nhãn đọc màn hình (Semantics) cho thẻ bấm được và đồ thị phả hệ.
- Chuỗi hiển thị vẫn viết thẳng trong code (chưa có đa ngôn ngữ).

## Đã xong
- 28/11/2026 — v16 nấc 2a (DEC-015, DEC-012): chế độ đọc văn khấn (màn sáng, cỡ chữ, tự điền ngày âm/can chi/gia chủ/địa chỉ), chốt đơn đi chợ vào Thu chi, 4 checklist mẫu, việc lặp theo ngày âm. 8 test mới.
- 28/11/2026 — Đổi tên và logo thành Gia Ký · Sổ tay gia đình (DEC-033): icon app, màn khởi động, màn bắt đầu, tên app và các tin nhắn chia sẻ; giữ màu xanh lục.
- 28/11/2026 — v15 nấc 1c (DEC-004, DEC-016 phần 1): tra cứu xưng hô, hành trình tảo mộ, ghép nhánh qua người neo (xem trước 3 màu, hoàn tác 30 ngày). Hết Đợt 1 (v15). 6 test mới.
- 28/11/2026 — v15 nấc 1b (DEC-005/006): Bên Nội/Ngoại + lọc giỗ theo bên, nhắc giỗ 3 mức, số điện thoại theo vòng gần/xa, nhiều cuộc hôn nhân (ly hôn nét đứt), con nuôi nét chấm, tự sửa hồ sơ, đề nghị sửa cây chờ duyệt. 6 test mới.
- 28/11/2026 — v15 nấc 1a (DEC-001/002/003): dòng họ là tuỳ chọn (màn "Dòng họ" với Tham gia bằng mã / Khởi tạo mới), tách vai trò quản trị khỏi chức danh Trưởng họ / Trưởng chi, vào họ bằng mã giữ đúng hồ sơ của mình. 6 test mới.
- 28/11/2026 — Màn Người cao tuổi: thẻ "Mời đi dự" với hai nút lớn CÓ, TÔI ĐI / KHÔNG ĐI ĐƯỢC (một chạm), đã trả lời thì hiện "Đã báo: …" và nút Đổi; sửa nhãn năm/tiết ở thẻ lịch bị tràn khi chữ to.
- 28/11/2026 — Lời mời dự (DEC-032): mời từ sự kiện Lịch hoặc ngày giỗ, trả lời Đi / Chưa chắc / Không đi kèm số người, người mời thấy ai chưa trả lời, nhắc, chốt số, gửi số cho bếp; bộ chọn ngày âm lịch + sự kiện lặp hằng năm theo âm; thuốc/tiêm/thi/khuyến học lưu mã người; Gia phả → Xem hồ sơ. 13 test mới.
- 28/11/2026 — Đúng luồng xem / sửa / nhắn (DEC-031): bấm mục mở màn chi tiết (Sửa, Xoá bên trong) cho thuốc, tiêm, thi, khuyến học, việc, thực đơn; hồ sơ thành viên (Gọi, Nhắn, Sửa; sức khoẻ, việc, học tập của người đó); tin nhắn thành danh sách trò chuyện + nhắn riêng + chuỗi trả lời. 10 test mới.
- 28/11/2026 — Hiệu ứng mùa lễ trên thẻ chào nhanh và mượt hơn (DEC-030): thời gian liên tục thay vòng 14 giây (hết cú nhảy chung), hạt rơi hết thẻ trong 6–10 giây, mờ dần ở mép, lớp hiệu ứng và hoa văn có RepaintBoundary riêng, Paint tạo sẵn. 5 test mới.
- 28/11/2026 — SOS làm lại (DEC-029): màn đỏ đếm ngược 5 giây, tự gọi người nhà số 1, sau đó nhắn vị trí cho cả nhà / gọi tiếp / 115, địa chỉ chữ to đọc cho 115, pin; 3 người nhận có thứ tự, Thử SOS, nhật ký trong Hộp thư; quyền gọi & vị trí xin lúc thiết lập. Kênh native Android `familyhub/sos`. 8 test mới.
- 28/11/2026 — Vị trí & thời tiết (DEC-028): hỏi quyền một lần ở Hôm nay, công tắc "Dùng vị trí" trong Cài đặt, tự cập nhật khi quay lại app (>30 phút), thời tiết theo nơi đang đứng (tỉnh gần nhất), kéo xuống để làm mới; bỏ 2 nút cập nhật ở Nhịp cầu yêu thương. 7 test mới.
- 28/11/2026 — Thẻ chào bỏ nhãn tên theme mùa lễ (DEC-025 điều chỉnh theo yêu cầu chủ dự án); băng trượt Nhịp cầu yêu thương tràn hết chiều ngang, thẻ đang xem thẳng lề, thẻ kế ló hai bên; menu "⋮ / …" (thẻ hỏi thăm, thông báo, tin nhắn) mở bảng trượt `showHubActionSheet` thay menu thả xuống.
- 28/11/2026 — Rà giao diện theo từng màn (xem ảnh chụp từng màn rồi sửa), 6 đợt, khoảng 40 lỗi: màn chào, Hôm nay (không lặp việc, thẻ bằng nhau, "Hôm nay giỗ"), Lịch (tổng hợp tuần không lặp, form gọn), Sổ tay (lưới, thuốc, việc nhà), Thu chi/Vay/Két (icon xoá xám, dư nợ không đỏ), Gia phả (mở ra căn giữa), Hộp thư, Cài đặt, SOS. Báo cáo: `docs/ui-audit/2026-11-28-ra-soat-tung-man.md`.
- 28/11/2026 — Danh sách thành viên (tab Gia đình, Cài đặt → Thành viên) dùng `HubMemberRow`: trạng thái thành dòng chữ "Quản trị · Đã liên kết" thay cho nhãn viên thuốc hay rớt dòng; icon mời / gọi thẳng cột ở mọi dòng.
- 28/11/2026 — Rà nút toàn app: ~15 nút đặc bỏ màu tự đặt (chàm, xanh ngọc, hổ phách, vàng chữ trắng) để theo màu chính; nút Xoá trong 7 bảng chi tiết đổi đỏ đặc → viền đỏ; "Đã trả tháng này" → nút nhạt; ~30 nhãn nút đi đôi giữ một dòng; nhãn thành viên bỏ viền; xe máy có icon riêng; bỏ dòng "Hiện trong Lịch".
- 28/11/2026 — Ô chọn nhẹ hơn, một kiểu cho cả app: chưa chọn viền mảnh nhạt, đang chọn nền nhạt không viền (`chipTheme` cho ~25 chip, sửa ~8 ô tự làm); Tuần/Tháng, Sáng/Tối, Cỡ chữ, Khoản chi/thu dùng `HubSegmentedBar`. Ảnh: `docs/ui-audit/chips-before-after-calendar.png`.
- 27/11/2026 — Rà soát chữ toàn app: bỏ từ kỹ thuật (OTP, GPS, Offline, Break-Glass, Ego, mô-đun, mặc định…), bỏ ~60 câu giải thích thừa, bỏ toàn bộ ví dụ "VD:" trong ô nhập (~40), bỏ giá trị điền sẵn (Hà Nội, tên tổ ấm/dòng họ tự điền, năm học và 500.000đ ở Khuyến học); "Vui lòng nhập…" → "Nhập…"; công cụ máy chủ và "Xem như thành viên" chỉ còn ở bản debug. Quy tắc ở `docs/design-system.md` mục 4.
- 27/11/2026 — Ô "Tất cả" của bộ lọc đổi theo màu mùa lễ (Tết, Valentine, Trung thu…) ở cả sáng và tối; không có mùa lễ thì giữ như cũ.
- 27/11/2026 — Giãn khoảng giữa thanh trên cùng và hàng bộ lọc (mặc định +12); đường viền màu mùa lễ có khoảng riêng, không còn dính vào bộ lọc. Bảng hồ sơ gia phả: nhãn nút một dòng khi chữ lớn, bỏ chữ "(Ego)".
- 27/11/2026 — Sửa chữ đen trên nền chàm ở nút phụ (tonal) chế độ Người cao tuổi (ví dụ "Đặt làm tâm Mạng lưới 360°" trong hồ sơ gia phả): theme tự chọn màu chữ đủ tương phản (`AppTheme.bestTextOn`, `darkenToRead`); test kiểm mọi cặp màu nền/chữ ở 27 theme (sáng/tối/người cao tuổi × 9 mùa lễ), trước đó lỗi 17 cặp.
- 27/11/2026 — Font Google Sans Flex (OFL, đóng gói sẵn, chữ Latin + tiếng Việt, ~450 KB), độ đậm cắt nhẹ hơn chuẩn; chế độ Người cao tuổi không xuống dòng ở tiêu đề/nhãn; bỏ emoji trong giao diện (trả lời nhanh, nút cảm xúc, chuông nhắc thuốc) thay bằng icon; APK tách theo loại chip (~20 MB thay ~65 MB). DEC-027.
- 27/11/2026 — Design system: token đặt tên (`HubColors`, `HubText`, `HubMotion`, `HubElevation`, bo góc lưới 4); component mới (`HubButton`, `HubListRow`, `showHubSheet/Dialog`, `HubTextField`, `HubSkeleton`, `HubOfflineBar`, `showHubUpgradeSheet`); ~1.750 giá trị trên màn hình chuyển sang token; 32 SnackBar gom về một hàm; nhãn trình đọc màn hình cho thẻ Sổ tay, ô gia phả; màn Bộ sưu tập giao diện (debug); test golden. Tài liệu: `docs/design-system.md`.
- 27/11/2026 — Bấm thông báo thuốc / hoá đơn / việc nhà mở thẳng Y tế / Thu chi / Việc (`openNotebookModule`); bỏ chữ lặp thời gian ở dòng phụ; bỏ thanh "Chế độ riêng tư đang bật" (nút con mắt đã báo trạng thái).
- 27/11/2026 — Thiết kế lại tab Thông báo: chia mục (Cần làm ngay · Sắp tới · Gắn kết · Đã xem), danh sách gọn trong một khung, gom thuốc/việc nhà, nút ngắn (Đã uống, Đã trả, Xong, Đi dự), menu ⋮ (nhắc lại sau 30 phút, ẩn + Hoàn tác), bấm mở nơi liên quan; giữ bộ lọc 4 ô.
- 27/11/2026 — Khôi phục bộ lọc 4 ô kiểu cũ theo yêu cầu chủ dự án.
- 27/11/2026 — Đợt 2–5 giao diện: màn Hôm nay theo bản đã duyệt (giữ thẻ chào), thanh bên cho tablet, nội dung căn giữa 720; Người cao tuổi hết tràn, SOS nút xếp dọc; xoá + Hoàn tác (14 loại mục + form); lưới Sổ tay theo cỡ chữ; một màu nút nổi; nhãn ô nhập luôn hiện, bỏ dấu *; ~60 tiêu đề sang chữ thường; bỏ từ kỹ thuật, "!" và ✓ trong chữ; chuẩn hoá ~940 cỡ chữ/khoảng cách; tooltip 20 nút icon; tương phản chữ trên nền nhạt.
- 27/11/2026 — Đợt 1 (nền tảng giao diện): lưới khoảng cách 4 + `HubGap/HubSection/HubPage`; sửa nút chữ chìm (tonal); thang chữ chung; cỡ chữ theo điện thoại × cài đặt app; `accentText` cho chế độ tối (thanh tab các mục Sổ tay); avatar chữ cái; một định dạng tiền dấu chấm (gộp 5 hàm trùng); form một nút Lưu ghim đáy, nút tự đủ tương phản; hộp thoại xoá rõ ràng; lỗi xuất PDF không còn hiện chữ kỹ thuật, có "Thử lại".
- 27/11/2026 — Rà soát giao diện toàn bộ màn hình, báo cáo + ảnh tại `docs/ui-audit/`.
