# Đặc tả: Đăng nhập và dùng chung dữ liệu giữa các máy

- Trạng thái: **chờ duyệt**
- Ngày: 27/11/2026
- Bám theo các quyết định đã chốt: DEC-007 (dùng được khi mất mạng, đồng bộ từng mục), DEC-019 (đăng nhập không ép SMS, ghép máy ông bà bằng QR), DEC-021 (xoá tài khoản), DEC-022 (bảo mật), DEC-010 (hạ tầng Google), DEC-020 (đồng ý tường minh theo NĐ 13/2023).
- Là điều kiện trước cho: gói Cá nhân · Gia đình · Dòng họ (`goi-ca-nhan-gia-dinh-dong-ho.md`).

---

## 0. Hiện trạng

- App lưu **toàn bộ dữ liệu thành một khối trên từng máy**. Mỗi máy là một bản riêng; vợ thêm khoản chi thì máy chồng không thấy.
- Nút "Đăng nhập SĐT / Google" hiện chỉ là mô phỏng, chưa đăng nhập thật.
- Phần máy chủ (`backend/`) đã có bảng cho tài khoản, nhà, họ, mời, tin nhắn, thông báo, có khoá phân quyền (RLS) cho một số bảng; app chưa gửi/nhận dữ liệu với máy chủ (chỉ có nút "Kiểm tra kết nối").

## 1. Mục tiêu

**Cả nhà (và cả họ) dùng chung một sổ trên nhiều điện thoại**: ai thêm, sửa, đánh dấu gì thì người khác thấy sau vài giây khi có mạng; mất mạng vẫn dùng bình thường và tự cập nhật khi có mạng lại; đổi máy không mất dữ liệu.

## 2. Bản này có / Bản này chưa có

**Có (giai đoạn 1 — bản nhỏ nhất):**
- Dùng app **không cần đăng nhập** như hiện nay (chỉ lưu trên máy).
- **Đăng nhập bằng Google hoặc Email** khi muốn sao lưu hoặc dùng chung.
- **Sao lưu lên mạng** toàn bộ dữ liệu Cá nhân và Gia đình; đổi máy, đăng nhập là có lại.
- **Mời người vào nhà** bằng mã mời / QR; người được mời đăng nhập và thấy dữ liệu của nhà.
- **Đồng bộ trong nhà** giữa nhiều máy: Thu chi, Hoá đơn, Vay, Việc nhà, Kế hoạch, Lịch, Thuốc & tiêm chủng, Đi chợ, Thực đơn, Học tập, Phương tiện, Ghi chú (không gồm ghi chú nhạy cảm), Nhịp cầu, Tin nhắn, Thông báo đã đọc.
- **Dùng được khi mất mạng**; tự gửi lên khi có mạng.
- **Thanh trạng thái nhẹ** khi ngoại tuyến hoặc đang chờ gửi.
- **Xoá tài khoản** ngay trong app (bắt buộc khi có tài khoản — DEC-021).
- **Xoá mềm**: mục bị xoá vẫn khôi phục được trong 30 ngày.

**Chưa có (để sau):**
- Dòng họ & gia phả đồng bộ (cần xử lý xung đột kỹ hơn) — giai đoạn 2.
- Ghép máy ông bà bằng QR qua mạng, danh sách thiết bị, đăng xuất từ xa — giai đoạn 2.
- Két giấy tờ và ghi chú nhạy cảm đồng bộ (mã hoá đầu cuối), ảnh — giai đoạn 3. Trước đó, két **chỉ ở trên máy** và vẫn sao lưu bằng file như hiện nay.
- Đăng nhập Apple (khi làm bản iPhone), đăng nhập bằng SMS.
- Bản web.

## 3. Cách dùng từng bước

**Đăng nhập lần đầu**
1. Mở **Cài đặt → Cá nhân → Tài khoản** (hoặc bấm "Mời người vào nhà" khi chưa đăng nhập).
2. Thấy: "Đăng nhập để sao lưu và dùng chung với cả nhà." · nút **"Tiếp tục với Google"** · **"Dùng email"**.
3. Chọn tài khoản Google → thấy ô đồng ý (chưa tick sẵn): "Tôi đồng ý lưu dữ liệu nhà mình trên máy chủ của Family Hub. Không quảng cáo, không bán dữ liệu." + link Chính sách quyền riêng tư.
4. Bấm **"Đồng ý và tiếp tục"** → "Đang sao lưu… 45%" → **"Đã sao lưu. Dữ liệu của bạn an toàn trên mạng."**

**Mời người vào nhà**
1. Cài đặt → Không gian → Gia đình → **"Mời người vào nhà"** → thấy mã mời (6 ký tự) và QR, hạn 7 ngày.
2. Gửi qua Zalo/SMS (nút **"Gửi mã"**).
3. Người được mời: cài app → **"Tôi có mã mời"** → nhập mã → đăng nhập Google/Email → **"Đã vào nhà Tổ Ấm Nhỏ"**, thấy ngay lịch, thu chi, việc nhà của nhà.

**Dùng hằng ngày**
- Vợ ghi "Đi chợ 250k" → vài giây sau máy chồng thấy khoản chi mới.
- Ở quê mất sóng: vẫn ghi việc, tick thuốc; đầu trang có dòng nhỏ "Đang ngoại tuyến · sẽ cập nhật khi có mạng". Có mạng lại → dòng tự biến mất.

**Đổi máy**
1. Cài app máy mới → **"Đăng nhập"** → chọn đúng tài khoản Google → "Đang tải dữ liệu…" → thấy lại toàn bộ.

**Xoá tài khoản**
1. Cài đặt → Cá nhân → **"Xoá tài khoản"** → nếu là quản trị duy nhất của nhà có người khác: phải chuyển quyền trước → nhắc tải file sao lưu → xác nhận → đăng xuất ngay; xoá hẳn sau 14 ngày nếu không đăng nhập lại (DEC-021).

## 4. Các tình huống khác

| Tình huống | Cách xử lý / thấy gì |
|---|---|
| Mất mạng | Dùng bình thường; dòng nhỏ "Đang ngoại tuyến · sẽ cập nhật khi có mạng". |
| Có thay đổi chưa gửi được lâu (quá 24 giờ) | Thẻ Tài khoản hiện "Còn 12 thay đổi chưa gửi" + nút "Gửi lại". |
| Hai người sửa **hai ô khác nhau** của cùng một mục (người đổi số tiền, người đổi ghi chú) | Giữ cả hai thay đổi. |
| Hai người sửa **cùng một ô** | Ai sửa sau giữ; bản trước lưu trong lịch sử của mục, khôi phục được. |
| Một người xoá, người kia đang sửa | Mục bị xoá (xoá mềm); người sửa thấy "Mục này đã được [tên] xoá" + nút "Khôi phục". |
| Tick thuốc trên hai máy cùng lúc | Chỉ tính một lần. |
| Bấm gửi 2 lần do mạng chập chờn | Không tạo bản trùng (mỗi mục có mã riêng từ lúc tạo). |
| Bị mời ra khỏi nhà khi đang ngoại tuyến | Lần kết nối sau: dữ liệu của nhà biến khỏi máy, thấy "Bạn không còn trong nhà [tên]". Thay đổi chưa gửi của người đó bị bỏ. |
| Đã có dữ liệu trên máy rồi mới đăng nhập vào nhà đã có sẵn | Hỏi: "Gộp dữ liệu trên máy này vào nhà [tên]?" · "Gộp" / "Giữ riêng ở Cá nhân". |
| Đang xem dữ liệu mẫu | Không được tải lên; nút đăng nhập dẫn tới "Tạo gia đình thật" trước. |
| Máy chủ lỗi | Dùng tiếp trên máy, tự thử lại; không hiện mã lỗi. |
| Đăng nhập trùng email ở hai cách (Google và Email) | Gộp thành một tài khoản (DEC-019). |

## 5. Quy tắc

- **Không bắt đăng nhập** để dùng app (DEC-019).
- **Dữ liệu thuộc về nhóm** (Cá nhân / nhà / họ). Không gian Cá nhân chỉ chủ tài khoản thấy. Máy chủ chặn đọc chéo giữa các nhà bằng khoá phân quyền theo nhóm cho **mọi bảng** (DEC-022).
- **Vai trò trong nhà:** quản trị (mời, gỡ người, mua gói), thành viên (thêm/sửa dữ liệu nhà), chỉ xem.
- **Xung đột** theo DEC-007:
  - Thu chi, việc nhà, lịch, tin nhắn, đi chợ, thuốc: gộp theo từng ô; cùng ô thì bản sửa sau giữ, bản cũ vào lịch sử.
  - Gia phả (giai đoạn 2): kiểm tra phiên bản, báo xung đột, có lịch sử khôi phục.
- **Xoá là xoá mềm**, khôi phục được 30 ngày; sau đó xoá hẳn.
- **Thời gian cập nhật**: khi có mạng, thay đổi tới máy khác trong khoảng **5 giây** (khi app đang mở) và khi mở app lên.
- **Mã mời**: 6 ký tự, hạn 7 ngày, dùng được cho nhiều người (mã chung) hoặc một người (mã đích danh); chặn đoán mã (DEC-022).
- **Không đồng bộ** ở giai đoạn 1: két giấy tờ, ghi chú nhạy cảm, ảnh — giữ trên máy.

## 6. Thông tin cần lưu

Trên máy chủ:
- **Tài khoản:** tên hiển thị, email, ảnh đại diện (từ Google), cách đăng nhập. *Nhạy cảm: email.*
- **Nhóm và thành viên:** nhà/họ, ai thuộc nhóm nào, vai trò, ngày vào.
- **Mã mời:** mã, nhóm, hạn, người tạo, đã dùng bao nhiêu lần.
- **Từng mục dữ liệu** (mỗi khoản chi, việc, lịch, cữ thuốc…): mã riêng, nhóm, nội dung, người sửa cuối, thời điểm sửa, phiên bản, đã xoá chưa.
  *Nhạy cảm: số điện thoại, sức khoẻ & thuốc, tiền nong, thông tin trẻ em, vị trí.*
- **Lịch sử thay đổi** của từng mục (để khôi phục).
- **Đồng ý lưu trữ:** thời điểm đồng ý, phiên bản chính sách.

Trên máy:
- Bản sao dữ liệu các nhóm của mình (để dùng khi mất mạng).
- **Hàng chờ gửi**: các thay đổi chưa lên máy chủ.
- Mốc lần cập nhật gần nhất.
- Khoá đăng nhập lưu trong kho bảo mật của điện thoại (DEC-022).

## 7. Chữ chính trên màn hình

| Chỗ | Chữ |
|---|---|
| Lời mời đăng nhập | "Đăng nhập để sao lưu và dùng chung với cả nhà." |
| Nút | "Tiếp tục với Google" · "Dùng email" · "Đồng ý và tiếp tục" · "Mời người vào nhà" · "Gửi mã" · "Tôi có mã mời" · "Gửi lại" · "Khôi phục" · "Đăng xuất" · "Xoá tài khoản" |
| Ô đồng ý | "Tôi đồng ý lưu dữ liệu nhà mình trên máy chủ của Family Hub. Không quảng cáo, không bán dữ liệu." |
| Đang sao lưu | "Đang sao lưu… 45%" |
| Xong | "Đã sao lưu" · "Đã vào nhà [tên]" |
| Ngoại tuyến | "Đang ngoại tuyến · sẽ cập nhật khi có mạng" |
| Chưa gửi được | "Còn [n] thay đổi chưa gửi" |
| Mục bị người khác xoá | "Mục này đã được [tên] xoá" |
| Bị mời ra | "Bạn không còn trong nhà [tên]" |
| Gộp dữ liệu | "Gộp dữ liệu trên máy này vào nhà [tên]?" |
| Mã sai/hết hạn | "Mã mời không đúng hoặc đã hết hạn. Hỏi lại người mời nhé." |
| Lỗi chung | "Chưa cập nhật được. Kiểm tra mạng rồi thử lại." |

Không dùng: "đồng bộ hoá", "máy chủ" ở chỗ người dùng thấy (trừ ô đồng ý, nơi pháp lý cần nói rõ), "xác thực", "token", mã lỗi.

## 8. Tiêu chí hoàn thành (tự thử trên 2 điện thoại)

- [ ] Chưa đăng nhập vẫn dùng được mọi tính năng như hiện nay.
- [ ] Đăng nhập Google trên máy A → thấy "Đã sao lưu".
- [ ] Gỡ app máy A, cài lại, đăng nhập → thấy lại đủ thu chi, việc, lịch, thuốc.
- [ ] Máy A mời, máy B nhập mã → máy B thấy dữ liệu nhà.
- [ ] Máy A thêm khoản chi → máy B thấy trong khoảng 5 giây (app đang mở).
- [ ] Tắt mạng máy B, thêm việc nhà, bật mạng → máy A thấy việc đó.
- [ ] Hai máy cùng tắt mạng, cùng sửa ghi chú của một khoản chi, bật mạng → giữ bản sửa sau, bản kia xem được trong lịch sử.
- [ ] Máy A xoá một việc → máy B thấy biến mất; khôi phục được trong 30 ngày.
- [ ] Tick thuốc trên cả hai máy cùng lúc → chỉ ghi một lần.
- [ ] Không gian Cá nhân của máy A không hiện trên máy B.
- [ ] Gỡ máy B khỏi nhà → máy B không còn thấy dữ liệu nhà.
- [ ] Két giấy tờ không rời khỏi máy (giai đoạn 1).
- [ ] Xoá tài khoản trong app chạy đúng luồng DEC-021.
- [ ] Ở chế độ dữ liệu mẫu, không có gì bị tải lên.

## 9. Công sức ước tính — **Lớn**

| Phần | Công sức |
|---|---|
| Tách cách lưu trên máy từ "một khối" thành **từng mục có mã, thời điểm sửa, phiên bản, đã xoá** + hàng chờ gửi (DEC-007). Đụng phần lớn `app_state.dart` | Lớn |
| Máy chủ: đăng nhập (Firebase Auth), nhóm, mời, nhận/gửi thay đổi theo mốc thời gian, khoá phân quyền cho mọi bảng, lịch sử | Lớn |
| Màn hình: đăng nhập, đồng ý, mời, trạng thái, xoá tài khoản, gộp dữ liệu | Vừa |
| Hạ tầng: Cloud Run, PostgreSQL, sao lưu tự động, cảnh báo chi phí | Nhỏ |
| Kiểm thử 2 máy, mất mạng, xung đột | Vừa |

## 10. Chi phí vận hành (ước tính, theo DEC-010)

- Đăng nhập Google/Email: miễn phí.
- Máy chủ Cloud Run: miễn phí tới ~2 triệu lượt gọi/tháng.
- Cơ sở dữ liệu: ~0–8 USD/tháng giai đoạn đầu; tăng khi đông người dùng.
- Ảnh và két chưa đồng bộ ở giai đoạn 1 → chưa tốn lưu trữ ảnh.

## 11. Rủi ro và cách giảm

| Rủi ro | Cách giảm |
|---|---|
| Mất dữ liệu âm thầm khi đồng bộ (lỗi hay gặp ở app dùng ngoại tuyến) | Mỗi mục có mã riêng từ lúc tạo (không trùng), lịch sử thay đổi + khôi phục, xoá mềm 30 ngày, test tự động cho các ca xung đột ở mục 4 |
| Lộ dữ liệu giữa các nhà | Khoá phân quyền theo nhóm trên mọi bảng; test bằng tài khoản không có quyền |
| Pháp lý dữ liệu cá nhân, sức khoẻ, trẻ em | Ô đồng ý không tick sẵn, chính sách quyền riêng tư, xoá tài khoản; két và ghi chú nhạy cảm chưa đưa lên mạng |
| Đổi cách lưu trên máy làm hỏng dữ liệu người đang dùng | Chuyển đổi tự động một lần khi cập nhật app, giữ bản cũ để quay lại, test với dữ liệu thật đã sao lưu |
| Chi phí tăng bất ngờ | Cảnh báo chi phí 5/15/30 USD (DEC-010) |

## 12. Lộ trình

| Giai đoạn | Nội dung | Công sức |
|---|---|---|
| **1. Bản nhỏ nhất** | Đăng nhập Google/Email, sao lưu, mời vào nhà, đồng bộ dữ liệu nhà (mục 2), ngoại tuyến, xoá tài khoản | Lớn |
| **2** | Dòng họ & gia phả đồng bộ (phiên bản + lịch sử), ghép máy ông bà bằng QR, danh sách thiết bị, đăng xuất từ xa; **gói Cá nhân · Gia đình · Dòng họ** bắt đầu từ đây | Lớn |
| **3** | Két giấy tờ & ghi chú nhạy cảm mã hoá đầu cuối, ảnh (3 cỡ), đăng nhập Apple khi làm bản iPhone | Vừa → Lớn |

## 13. Tham khảo thị trường

- App gia đình nước ngoài bị phàn nàn nhiều nhất ở chỗ **không đồng bộ giữa các máy**: lịch Cozi không hiện trên iPad mới, danh sách đi chợ chung của FamilyWall ngừng cập nhật 1–2 tháng ([App Store – Cozi](https://apps.apple.com/app/407108860), [Trustpilot – Cozi](https://ca.trustpilot.com/review/cozi.com), [đánh giá FamilyWall](https://grand-screen.com/apps/familywall-family-organizer/reviews/)). → Phải có thanh trạng thái và nút "Gửi lại" rõ ràng, không im lặng.
- Lỗi hay gặp ở app dùng ngoại tuyến: gửi thành công mà vẫn mất thay đổi, gửi 2 lần tạo bản trùng, "ai sửa sau thắng" làm mất dữ liệu; cách giảm là giữ lịch sử để khôi phục và "xoá thắng nhưng khôi phục được" ([DEV – mất dữ liệu không báo lỗi](https://dev.to/subraatakumar/your-offline-first-app-can-lose-correct-data-without-showing-any-error-1bm4), [AppMaster](https://appmaster.io/blog/offline-first-background-sync-conflict-retries-ux), [Atlassian](https://www.atlassian.com/engineering/?p=44619)). → Đã đưa vào mục 4, 5, 11.
- Các nguồn trên là đánh giá lẻ và bài viết kỹ thuật, không phải số liệu thống kê.

## 14. Giả định cần bạn xác nhận

1. Giai đoạn 1 **chưa** đồng bộ két giấy tờ, ghi chú nhạy cảm và ảnh (chỉ giữ trên máy).
2. Dòng họ & gia phả đồng bộ ở **giai đoạn 2**.
3. Đăng nhập dùng **Google + Email** (chưa SMS, Apple để khi có bản iPhone).
4. Mã mời hạn **7 ngày**; xoá mềm khôi phục trong **30 ngày**.
5. Thay đổi tới máy khác trong khoảng **5 giây** khi app đang mở là đủ (không cần tức thì như chat).
