# Đặc tả: Gói Cá nhân · Gia đình · Dòng họ

- Trạng thái: **đã duyệt** (27/11/2026, cả 5 giả định ở mục 13 được đồng ý)
- Ngày: 27/11/2026
- Hướng đã chọn: **Cách A** — mô-đun gia đình mở hết ở mọi gói; chỉ giới hạn số lượng; mô-đun dòng họ chỉ mở ở gói Dòng họ (DEC-026).
- Liên quan: DEC-010 (Freemium, không quảng cáo, Google Play Billing), DEC-001 (dòng họ là tuỳ chọn).
- **Cập nhật 07/12/2026 (DEC-034):** chỉnh lại mức giới hạn miễn phí và làm giai đoạn 1 trước như một **cái khoá**, chưa thu tiền. Xem mục 14. Chỗ nào mục 3, 11, 13 khác mục 14 thì theo mục 14.

> Tên 3 gói đặt theo 3 loại không gian của app: **gói Cá nhân** (miễn phí), **gói Gia đình**, **gói Dòng họ**. Khi nói về không gian thì viết "nhà", "họ" để khỏi lẫn với tên gói. Trong code: `personal`, `family`, `clan`.

---

## 1. Mục tiêu

- Mọi người dùng miễn phí mọi tính năng hằng ngày với **gói Cá nhân**; khi nhà đông người, nhiều giấy tờ hoặc muốn sơ đồ họ hàng sâu hơn thì **một người mua gói Gia đình, cả nhà dùng**.
- **Dòng họ** (trưởng họ, ban liên lạc) mua gói **Dòng họ** **một lần cho cả họ** để quản lý gia phả không giới hạn, quỹ họ, khuyến học, duyệt thành viên và in sách gia phả.
- App có nguồn thu mà không quảng cáo, không bán dữ liệu.

## 2. Bản này có / Bản này chưa có

**Có:**
- 3 gói: **Cá nhân** (miễn phí), **Gia đình** (cho một nhà), **Dòng họ** (cho một họ, 3 nấc theo số người dùng).
- Gói gắn với **nhóm** (một nhà hoặc một họ), không gắn với từng người.
- Giới hạn số lượng ở gói Cá nhân và ở họ chưa mua gói Dòng họ; chạm giới hạn thì mời nâng cấp, không chặn cứng.
- Khoá các mô-đun dòng họ khi chưa có gói Dòng họ.
- Màn "Gói của nhà/họ" trong Cài đặt; màn mời nâng cấp khi chạm giới hạn.
- Thanh toán qua Google Play (Android).
- Hết hạn: không mất dữ liệu; phần vượt giới hạn chuyển sang chỉ xem.

**Chưa có (để sau):**
- Thanh toán trên iPhone (App Store) và chuyển khoản/VietQR ngoài app.
- Mã giảm giá, dùng thử miễn phí có thời hạn, quà tặng gói.
- Bán lẻ từng file sách gia phả (giữ ý tưởng, xem mục 9).
- Dịch vụ đặt in sách/phả đồ (sản phẩm riêng).

## 3. Các gói và giới hạn

### Trong nhà (và không gian riêng của mỗi người)

| | **Gói Cá nhân** (miễn phí) | **Gói Gia đình** |
|---|---|---|
| Mọi mô-đun gia đình: Hôm nay, Lịch, Thu chi, Vay & trả góp, Việc nhà, Kế hoạch, Y tế & thuốc, Học tập, Phương tiện, Thực đơn, Ghi chú, Nếp nhà, Két giấy tờ | **Mở hết** | Mở hết |
| Nhắc thuốc, nút SOS, chế độ người cao tuổi | **Luôn mở** | Luôn mở |
| Người dùng trong nhà | **6 người** | Không giới hạn |
| Giấy tờ trong Két | **5 giấy tờ** | Không giới hạn |
| Dung lượng ảnh, tài liệu đính kèm | **500 MB** cho cả nhà | **10 GB** cho cả nhà |
| Sơ đồ họ hàng của nhà | **3 đời** | **5 đời** |
| Ủy quyền mở két khi khẩn cấp | Có | Có |

### Trong họ

| | **Họ chưa mua gói** (miễn phí) | **Gói Dòng họ** |
|---|---|---|
| Cây gia phả | **5 đời** | **Không giới hạn đời**, nhiều chi |
| Người dùng trong họ | **30 người** | Theo nấc: **100 / 300 / không giới hạn** |
| Lịch giỗ, nhắc giỗ cho cả họ, bảng tin họ | Có | Có |
| Quỹ họ (sổ thu chi họ, báo cáo) | Khoá | **Mở** |
| Quỹ khuyến học, sổ vàng | Khoá | **Mở** |
| Duyệt thành viên, phân quyền ban quản trị | Khoá | **Mở** |
| Ghép nhánh gia phả | Khoá | **Mở** |
| Xuất sách gia phả, lịch giỗ PDF | Bản xem trước (có dấu "Bản xem trước") | **Bản đầy đủ**, in khổ lớn A0/A1 |
| Dung lượng ảnh, tư liệu họ | 1 GB | **50 GB** |
| Gói Gia đình cho nhà của người mua | — | **Tặng kèm** |

### Giá (đề xuất, chốt sau khi thử với người dùng thật)

| Gói | Giá |
|---|---|
| Gói Cá nhân | Miễn phí |
| Gói Gia đình | 199.000đ/năm **hoặc** 449.000đ trọn đời |
| Gói Dòng họ — đến 100 người dùng | 499.000đ/năm |
| Gói Dòng họ — đến 300 người dùng | 799.000đ/năm |
| Gói Dòng họ — không giới hạn | 1.200.000đ/năm |

## 4. Cách dùng từng bước

**Xem gói đang dùng**
1. Mở **Cài đặt** → tab **Không gian** → chọn nhà hoặc họ.
2. Thấy thẻ **"Gói của nhà"** (hoặc "Gói của họ"): tên gói, ngày hết hạn, đã dùng bao nhiêu (ví dụ "5/6 người · 3/5 giấy tờ · 120 MB/500 MB").
3. Bấm **"Xem các gói"** → so sánh gói Cá nhân / gói Gia đình (hoặc gói Dòng họ) → bấm **"Mua gói Gia đình"** → màn thanh toán của Google Play → xong thấy **"Nhà bạn đã dùng gói Gia đình"**.

**Chạm giới hạn**
1. Ví dụ nhà đã có 6 người, bấm **"Mời thêm người"**.
2. Hiện bảng: **"Nhà bạn đã đủ 6 người"** · "Dùng gói Gia đình để mời thêm, cả nhà dùng chung." · nút **"Xem gói Gia đình"** · nút **"Để sau"**.
3. Không ai bị mất quyền; 6 người hiện có vẫn dùng bình thường.

Các giới hạn khác (giấy tờ thứ 6, ảnh vượt dung lượng, thêm đời thứ 4 vào sơ đồ, người thứ 31 vào họ) làm giống hệt.

**Mở mô-đun dòng họ chưa có gói**
1. Vào Sổ tay của Dòng họ → bấm **Quỹ họ**.
2. Thấy màn giới thiệu ngắn: "Quỹ họ có trong gói Dòng họ" + 3 dòng lợi ích + nút **"Xem gói Dòng họ"**. Người không phải quản trị thấy thêm câu: "Hãy nhắn trưởng họ để mở gói cho cả họ" và nút **"Nhắn trưởng họ"**.

**Gia hạn và hết hạn**
- 7 ngày trước hạn: thông báo cho người mua: "Gói Gia đình của nhà hết hạn ngày 12/12. Gia hạn để giữ đủ tính năng."
- Hết hạn: nhà về gói Cá nhân, họ về mức chưa mua gói. Dữ liệu vượt giới hạn **vẫn xem được**, không sửa/thêm được; thấy nhãn "Chỉ xem — gói đã hết hạn" và nút "Gia hạn".

## 5. Các tình huống khác

| Tình huống | Thấy gì |
|---|---|
| Đang mất mạng khi mua | "Chưa kết nối được. Kiểm tra mạng rồi thử lại." Không trừ tiền. |
| Thanh toán bị huỷ giữa chừng | Quay lại màn gói, không báo lỗi. |
| Mua rồi nhưng chưa thấy mở | Nút **"Khôi phục gói đã mua"** trong thẻ gói. |
| Không phải quản trị của nhà/họ | Xem được gói, **không** thấy nút mua; thấy "Chỉ quản trị mới mua được gói. Nhắn [tên quản trị]." |
| Người mua rời nhóm | Gói vẫn thuộc nhóm đến hết hạn; quản trị khác gia hạn được. |
| Đổi máy | Đăng nhập lại → gói tự hiện (gói lưu theo nhóm trên máy chủ). |
| Google hoàn tiền | Nhóm về gói miễn phí từ lúc hoàn tiền; dữ liệu giữ nguyên, phần vượt giới hạn chỉ xem. |
| Đang dùng dữ liệu mẫu ("Xem thử") | Thấy mọi tính năng như gói Gia đình và gói Dòng họ, nút mua bị ẩn, có dòng "Đây là dữ liệu mẫu". |

## 6. Quy tắc

- **Ai được mua:** quản trị của nhóm (nhà: chủ hộ/quản trị; họ: quản trị viên số theo DEC-002).
- **Gói gắn với nhóm**, không gắn với người. Một người có thể ở nhiều nhóm với gói khác nhau.
- **Gói Dòng họ tặng gói Gia đình** cho nhà của người mua (một nhà).
- **Không tính vào giới hạn người dùng:**
  - máy ông/bà ghép ở chế độ người cao tuổi;
  - hồ sơ trong gia phả không đăng nhập (các cụ, trẻ nhỏ).
- **Luôn miễn phí, không bao giờ khoá:** nhắc thuốc, SOS, chế độ người cao tuổi, xem lịch giỗ, xuất/sao lưu dữ liệu của chính mình.
- **Không xoá dữ liệu** khi hạ gói hoặc hết hạn.
- **Đếm số đời** tính từ đời cao nhất đến đời thấp nhất trong cây của nhóm.
- **Dung lượng** tính tổng ảnh + tài liệu đính kèm (két, nếp nhà, tư liệu họ) của nhóm, sau khi nén.

## 7. Thông tin cần lưu

Cho mỗi nhóm (nhà/họ):
- gói hiện tại, nấc (với gói Dòng họ), ngày bắt đầu, ngày hết hạn, tự gia hạn hay không;
- người mua (mã thành viên);
- **mã giao dịch của Google Play** — *nhạy cảm*, chỉ lưu trên máy chủ, không hiện cho người khác;
- số đã dùng: người dùng, giấy tờ két, dung lượng, số đời (tính lại, không cần lưu cứng).

Lịch sử thay đổi gói (mua, gia hạn, hết hạn, hoàn tiền) để hỗ trợ khi người dùng hỏi.

## 8. Chữ chính trên màn hình

| Chỗ | Chữ |
|---|---|
| Thẻ gói | "Gói của nhà: Cá nhân" · "Gói của họ: Dòng họ (đến 100 người)" · "Hết hạn 12/12/2027" |
| Nút | "Xem các gói" · "Mua gói Gia đình" · "Mua gói Dòng họ" · "Gia hạn" · "Khôi phục gói đã mua" · "Để sau" |
| Chạm giới hạn người | "Nhà bạn đã đủ 6 người" / "Dùng gói Gia đình để mời thêm, cả nhà dùng chung." |
| Chạm giới hạn két | "Két đã đủ 5 giấy tờ" / "Dùng gói Gia đình để lưu không giới hạn." |
| Chạm giới hạn dung lượng | "Đã dùng hết 500 MB" / "Dùng gói Gia đình để có 10 GB cho cả nhà." |
| Chạm giới hạn đời | "Sơ đồ đã đủ 3 đời" / "Dùng gói Gia đình để thêm tới 5 đời." |
| Mô-đun dòng họ bị khoá | "Quỹ họ có trong gói Dòng họ" / "Một người mua, cả họ dùng." |
| Không phải quản trị | "Chỉ quản trị mới mua được gói. Nhắn [tên]." |
| Mua xong | "Nhà bạn đã dùng gói Gia đình" · "Họ đã dùng gói Dòng họ" |
| Hết hạn | "Chỉ xem — gói đã hết hạn" |
| Mất mạng | "Chưa kết nối được. Kiểm tra mạng rồi thử lại." |

Không dùng: "Premium", "Lite", "Plus", "Pro", "mở khoá trải nghiệm", "nâng tầm", dấu "!".

## 9. Điều kiện trước khi làm (quan trọng)

App **hiện lưu dữ liệu riêng trên từng máy**; phần máy chủ (`backend/`) đã có nhưng app chưa đồng bộ với nó, chưa có thanh toán. Để "một người trả, cả nhà dùng" và đếm được số người dùng, cần làm trước:

1. **Tài khoản đăng nhập thật và đồng bộ dữ liệu nhóm giữa các máy** — một tính năng riêng, cần đặc tả riêng. *Công sức: Lớn.*
2. **Thanh toán Google Play** (thư viện mua trong app) + **máy chủ kiểm tra giao dịch** và lưu gói theo nhóm. *Công sức: Vừa.*
3. Tài khoản nhà phát triển Google Play và hồ sơ thanh toán (người dùng tự làm).

## 10. Lộ trình

| Giai đoạn | Nội dung | Công sức |
|---|---|---|
| **0. Nền** | Đăng nhập thật + đồng bộ nhóm qua máy chủ (đặc tả riêng) | Lớn |
| **1. Bản nhỏ nhất** | Gói + giới hạn + màn gói + màn mời nâng cấp chạy trên app; gói bật bằng tay từ máy chủ (chưa thu tiền) để thử với 5–10 nhà/họ thật | Vừa |
| **2. Thu tiền** | Google Play Billing, gia hạn, hết hạn, khôi phục, hoàn tiền | Vừa |
| **3. Về sau** | App Store; VietQR cho gói Dòng họ (quỹ họ trả); bán lẻ file sách gia phả; đặt in sách/phả đồ; mã giảm giá | Vừa → Lớn |

## 11. Tiêu chí hoàn thành (tự thử trên app)

- [ ] Nhà ở gói Cá nhân dùng được mọi mô-đun gia đình (Vay, Y tế, Học tập, Xe, Thực đơn…).
- [ ] Mời người thứ 7 vào nhà đang ở gói Cá nhân → thấy bảng "Nhà bạn đã đủ 6 người", 6 người cũ vẫn dùng bình thường.
- [ ] Thêm giấy tờ thứ 6 vào két ở gói Cá nhân → thấy mời nâng cấp; 5 giấy tờ cũ vẫn mở được.
- [ ] Ghép máy ông/bà vào nhà đã đủ 6 người → vẫn ghép được (không tính vào giới hạn).
- [ ] Mua gói Gia đình → mọi người trong nhà, trên máy khác, đều thấy "Gói của nhà: Gia đình" mà không phải mua lại.
- [ ] Dòng họ chưa có gói: mở Quỹ họ thấy màn giới thiệu; người không phải quản trị thấy nút "Nhắn trưởng họ".
- [ ] Mua gói Dòng họ → Quỹ họ, Khuyến học, duyệt thành viên, ghép nhánh, in sách đầy đủ đều mở; nhà của người mua có gói Gia đình.
- [ ] Họ ở nấc 100 người: người thứ 101 xin vào → quản trị thấy mời lên nấc 300.
- [ ] Để gói hết hạn → dữ liệu vẫn xem được, phần vượt giới hạn có nhãn "Chỉ xem", có nút "Gia hạn".
- [ ] Nhắc thuốc, SOS, chế độ người cao tuổi hoạt động như nhau ở mọi gói và cả khi gói hết hạn.
- [ ] Đổi máy, đăng nhập lại → gói tự hiện; nút "Khôi phục gói đã mua" hoạt động.
- [ ] Ở chế độ dữ liệu mẫu không thấy nút mua.

## 12. Công sức ước tính

- Toàn bộ (gồm giai đoạn 0): **Lớn**.
- Riêng gói + giới hạn + màn hình (giai đoạn 1), khi đã có đồng bộ: **Vừa**.

## 13. Giả định (đã xác nhận 27/11/2026)

1. **Họ chưa mua gói Dòng họ** vẫn dùng miễn phí ở mức cơ bản (cây 5 đời, 30 người), thay vì phải mua mới tạo được dòng họ.
2. **Sơ đồ họ hàng trong nhà** giới hạn 3 đời (gói Cá nhân) / 5 đời (gói Gia đình); cây **trong Dòng họ** giới hạn 5 đời khi chưa mua gói.
3. Mức dung lượng: gói Cá nhân 500 MB, gói Gia đình 10 GB, họ chưa mua gói 1 GB, gói Dòng họ 50 GB.
4. Gói Dòng họ tặng gói Gia đình cho **đúng một nhà** (nhà của người mua).
5. Chỉ **quản trị** được mua gói.

## 14. Cập nhật 07/12/2026: khoá trước, chưa thu tiền (DEC-034)

**Bối cảnh.**
- App dùng cho gia đình chủ dự án là chính, chưa có kế hoạch thu tiền.
- Bản web gia-ky.web.app thì ai có link cũng đăng nhập và tạo nhà được, trong khi project Firebase đang ở gói Blaze, tính tiền theo mức dùng.
- Vì vậy cần khoá trước để người lạ không tạo dữ liệu tốn tiền. Cách làm là triển khai **giai đoạn 1** ở mục 10 nhưng **không thu tiền**.

**Cách làm.**
- Mọi nhà và họ mặc định ở mức miễn phí theo bảng dưới.
- Nhà và họ của chủ dự án (cùng người quen nếu muốn) được **bật tay** lên gói Gia đình hoặc Dòng họ từ máy chủ.
- Muốn thu tiền về sau thì chỉ cần làm tiếp giai đoạn 2 (Google Play Billing); phần giới hạn đã có sẵn.
- Mọi con số để trong **một tài liệu cấu hình trên Firestore**, đổi không cần build lại app. Có kiểm tra ở máy chủ (luật Firestore, Cloud Function), không chỉ ẩn nút trong app.
- Chạm giới hạn: vẫn theo mục 4. Với người không có gói thì câu mời nâng cấp đổi thành "Liên hệ người quản lý app để mở thêm", vì chưa bán gói.

**Mức giới hạn miễn phí mới** (thay cho các con số tương ứng ở mục 3):

| Giới hạn (miễn phí) | Cũ | Mới | Lý do |
|---|---|---|---|
| Người dùng trong nhà | 6 | **8** | Nhà ba thế hệ ở chung là chạm 6 ngay. Máy ông bà ở chế độ người cao tuổi vẫn không tính. |
| Giấy tờ trong Két | 5 | **10** | Một người đã có căn cước, bằng lái, bảo hiểm, đăng ký xe. Mỗi giấy tờ chỉ vài trăm KB. |
| Ảnh, tài liệu của nhà | 500 MB | **500 MB** (giữ) | Ảnh là chỗ tốn tiền duy nhất. Sau khi nén vẫn được khoảng 600–800 ảnh. |
| Sơ đồ họ hàng của nhà | 3 đời | **4 đời** | Ông bà, bố mẹ, con, cháu là nhà bình thường. |
| Cây gia phả của họ | 5 đời | **Không giới hạn đời, tối đa 300 người** | Gia phả Việt thường 8–15 đời; khoá 5 đời thì gần như vô dụng. Tốn tiền là số người, không phải số đời. |
| Người dùng trong họ | 30 | **30** (giữ) | Đủ cho ban liên lạc và các chi trưởng. |
| Ảnh, tư liệu của họ | 1 GB | **1 GB** (giữ) | |
| Quỹ họ, Khuyến học, duyệt thành viên, ghép nhánh | Khoá | **Khoá** (giữ) | Phần giá trị nhất cho dòng họ. |
| Nhà một tài khoản được tạo | chưa có | **2** | Chặn tạo hàng loạt. |
| Họ một tài khoản được tạo | chưa có | **1** | Chặn tạo hàng loạt. |

**Ngoài app (chủ dự án tự làm):** đặt cảnh báo ngân sách trên Google Cloud ở các mức **2, 5 và 10 USD mỗi tháng**.

**Nguyên tắc chỉnh số.**
- Đặt khoảng 3–5 lần nhu cầu thật: người dùng bình thường không chạm tới, còn ai phá thì bị chặn sớm.
- Dùng vài tháng, thấy chỗ nào chật thì nới trong tài liệu cấu hình.
