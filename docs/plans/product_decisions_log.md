# Nhật Ký Quyết Định Sản Phẩm — Family Hub & Clan OS

Tài liệu ghi nhận các quyết định thiết kế sản phẩm đã thống nhất trong quá trình trao đổi để triển khai ở các phiên bản tiếp theo.

---

## DEC-001: Không tạo mặc định Không gian Dòng họ khi khởi tạo hồ sơ (Onboarding)
- **Trạng thái:** Đã chốt
- **Bối cảnh:** Hiện tại khi người dùng tạo hồ sơ mới, app mặc định sinh luôn một Không gian Dòng họ và tự gán người tạo làm "Trưởng họ", dễ gây phân mảnh nhiều cây trùng lặp trong cùng một dòng họ và nhạy cảm về tôn ti văn hóa.
- **Quyết định:**
  - Khi Onboarding mới, hệ thống chỉ khởi tạo **Cá nhân** và **Gia đình (Tổ ấm)** (trong Gia đình vẫn hỗ trợ ghi lịch giỗ ông bà nội/ngoại và quan hệ họ hàng gần).
  - Không gian **Dòng họ** là tùy chọn (Opt-in). Khi chưa tham gia Dòng họ nào, màn hình Dòng họ hiển thị 2 lựa chọn rõ ràng:
    1. **Tham gia Dòng họ đã có** *(bằng Mã mời / Quét QR)*.
    2. **Khởi tạo Dòng họ mới** *(dành cho người tiên phong dựng phả hệ cho họ mình)*.

- **Đã làm (28/11/2026, v15 nấc 1a):** màn bắt đầu chỉ tạo Cá nhân + Gia đình; chưa có dòng họ thì Chọn sổ, tab Gia đình, bộ lọc Dòng họ, Cài đặt hiện 2 lựa chọn (Tham gia bằng mã mời / Khởi tạo mới); Bảng tin họ ẩn khỏi Tin nhắn. Bản xem thử vẫn có dòng họ mẫu.
---

## DEC-002: Tách bạch "Quản trị viên số" khỏi chức danh truyền thống "Trưởng họ"
- **Trạng thái:** Đã chốt
- **Quyết định:**
  - **Vai trò kỹ thuật trên ứng dụng:** *Người khởi tạo / Quản trị viên số / Ban biên tập Gia phả / Biên tập viên Chi* — quản lý dữ liệu, duyệt thành viên, phân quyền.
  - **Chức danh truyền thống trong dòng họ:** *Trưởng họ (Tộc trưởng) / Trưởng chi / Hội đồng gia tộc* — là thuộc tính danh dự gắn đúng cho cá nhân ngoài đời thực (có thể gắn ngay cả khi cụ đó chưa dùng app hoặc chỉ dùng Chế độ Người cao tuổi).
  - Người tự khởi tạo Dòng họ mới được gán vai trò **Quản trị viên số (Người khởi tạo)**, không tự động gắn danh xưng "Trưởng họ".

- **Đã làm (28/11/2026, v15 nấc 1a):** vai trò trên app: Quản trị viên số / Biên tập viên chi / Thành viên họ / Chỉ xem. Chức danh Trưởng họ / Trưởng chi / Hội đồng gia tộc gắn trên người trong gia phả (`ClanMember.traditionalTitle`), chỉ một Trưởng họ; sửa ở form gia phả và form thành viên dòng họ. Người khởi tạo dòng họ không tự thành Trưởng họ.
- **Bổ sung (29/11/2026): cấp quyền + nhiệm vụ.** Giữ 4 cấp, thêm 4 nhiệm vụ trao quyền cụ thể, một người giữ được nhiều nhiệm vụ:
  - *Thủ quỹ*: Quỹ họ (xác nhận, ghi chi, huỷ bút toán, mở/đóng đợt) và Thu chi của họ.
  - *Ban khuyến học*: mở đợt, duyệt/trả lại hồ sơ, ghi Bảng vàng, trao thưởng ("Đã trao" ghi chi vào Quỹ họ thay thủ quỹ).
  - *Thư ký gia phả*: sửa cây mọi chi, duyệt đề nghị sửa cây, ghép nhánh.
  - *Ban lễ nghi*: văn khấn, Nếp nhà.
  - Quản trị viên số làm được mọi việc và là người **duy nhất** đổi cấp quyền, giao nhiệm vụ (cả ở Gia đình). Nhiệm vụ chưa ai giữ thì quản trị làm thay.
  - Biên tập viên chi sửa gia phả, duyệt người xin vào và đề nghị sửa cây **chỉ trong chi mình** (chi lấy từ cây gia phả, chưa có trên cây thì lấy ô ghi chú "Chi 2"; "Chi 2 (Thứ)" và "Chi 2" coi là một).
  - Dữ liệu cũ: chữ "Việc phụ trách" có "quỹ", "khuyến học", "gia phả/thư ký", "lễ nghi/văn khấn" tự thành nhiệm vụ tương ứng.
---

## DEC-003: Tham gia Dòng họ chỉ qua Mã mời / QR (Không làm Tìm kiếm toàn cục)
- **Trạng thái:** Đã chốt
- **Lý do:** Tránh phình to phạm vi dữ liệu toàn cục (Global Directory), giảm rủi ro lộ thông tin gia phả/thành viên và tránh nhầm lẫn giữa các dòng họ trùng tên ở cùng địa phương.
- **Quyết định:**
  - Luồng tham gia Dòng họ duy nhất là qua **Mã mời / Liên kết / Quét QR** do Quản trị viên số hoặc thành viên được ủy quyền cấp.
  - Nếu thành viên mới đã tự tạo Gia đình riêng trước đó, khi quét mã mời vào Dòng họ sẽ sử dụng cơ chế khớp & liên kết `Person` toàn cục (giữ nguyên dữ liệu Gia đình riêng, chỉ nối hồ sơ vào cây Dòng họ).

- **Đã làm (28/11/2026, v15 nấc 1a):** vào họ chỉ bằng mã mời/QR; người đã có hồ sơ riêng (Gia đình riêng) vào họ thì dùng lại đúng hồ sơ đó, không tạo người mới; khớp số điện thoại / tên vẫn như trước.
- **Đã làm (05/12/2026, đồng bộ Dòng họ — phần 2):** đưa luồng lập họ và tham gia họ lên Firestore (`clans/{cid}`, `clanInvites/{code}`); cấp `admin` hoặc `manager` (biên tập chi) tạo được mã mời có hạn và lượt dùng cho `member` hoặc `viewer`; vào họ bằng mã tự khớp `personId` hoặc gửi yêu cầu chờ duyệt gán hồ sơ, giữ nguyên dữ liệu Gia đình, Cá nhân và Két; tách riêng nút "Rời họ" không ảnh hưởng không gian nhà.
---

## DEC-004: Cơ chế Sáp nhập / Ghép nhánh Dòng họ khi nhiều người lỡ tự lập riêng
- **Trạng thái:** Đã ghi nhận hướng thiết kế (chờ chốt chi tiết khi làm)
- **Các kịch bản cần hỗ trợ:**
  1. **Cây phụ nhỏ / gần trống:** Tham gia cây chính qua mã mời → khớp `Person` trùng (SĐT / Tên + Năm sinh) → lưu trữ hoặc xóa cây phụ.
  2. **Ghép Chi / Ghép Nhánh vào Đại Tộc (Anchor-Node Merge):**
     - Quản trị nhánh phụ gửi yêu cầu ghép (qua QR/mã ghép nhánh do Quản trị cây chính cấp).
     - Chọn **Nút Neo chung (Anchor Person)** (ví dụ cụ Tổ Chi 2 trùng nhau ở 2 cây).
     - **Màn hình Xem trước (Dry-Run)** chia 3 nhóm: *Thêm mới (Xanh)*, *Trùng người cần gộp trường (Vàng — thông tin không chọn đẩy vào Ghi chú để không mất dữ liệu)*, *Xung đột quan hệ (Đỏ — bắt buộc chọn)*.
     - **Snapshot & Hoàn tác (Undo trong 30 ngày)** trước khi chốt ghép.
     - **Giữ quyền sau ghép:** Quản trị nhánh phụ tự động trở thành **Biên tập viên / Phó quản trị Chi** tương ứng trong cây Đại tộc.
  3. **Sáp nhập 2 bản Đại tộc song song:** Chọn Cụ Thủy tổ làm Nút Neo → đối chiếu đệ quy từ đời trên xuống dưới, gom *Nếp nhà / Lịch giỗ / Quỹ họ* vào hàng đợi chờ Ban biên tập duyệt gộp.


- **Đã làm (28/11/2026, v15 nấc 1c), bản trên máy:** quản trị nhánh phụ "Gửi nhánh để ghép" (mã chữ qua Zalo/SMS); cây chính dán mã → chọn người neo (gợi ý theo tên không dấu + năm sinh) → xem trước Xanh (thêm mới) / Vàng (gộp, thông tin khác đưa vào tiểu sử "Theo nhánh ghép") / Đỏ (bắt buộc chọn cùng người hay khác người) → ghép; người gửi thành Biên tập viên chi; hoàn tác trong 30 ngày ở Cài đặt dòng họ. Mã ghép trực tiếp qua máy chủ làm ở Đợt 5; sáp nhập 2 đại tộc song song (kịch bản 3) chưa làm.
---

## DEC-005: Mô hình 2 bên Nội – Ngoại & Phân tầng nhắc lịch giỗ theo từng Dòng họ
- **Trạng thái:** Đã chốt
- **Quyết định:**
  - Mỗi Dòng họ trong tài khoản của người dùng có nhãn góc nhìn cá nhân: **Bên Nội / Bên Ngoại / Nhà Thông Gia / Khác** kèm màu phân biệt nhẹ.
  - **Tab Hôm Nay & Tab Lịch:** Hợp nhất lịch giỗ & sự kiện của tất cả các Dòng họ tham gia (có chấm màu + tag ngắn + bộ lọc nhanh *Tất cả | Bên Nội | Bên Ngoại*).
  - **Mức độ nhắc nhở ngày giỗ cấu hình riêng theo từng Dòng họ** (tránh làm phiền với họ lớn 200+ người):
    1. **Nhánh trực hệ + Đại lễ Giỗ Tổ chung** *(mặc định: Ông bà, Bố mẹ, Cô dì chú bác ruột + Giỗ Tổ chung)*.
    2. **Toàn bộ Chi của mình**.
    3. **Toàn bộ Đại tộc** *(dành cho Ban biên tập / Hội đồng gia tộc)*.
  - **Quỹ họ, Gia phả, Bảng tin:** Luôn tách biệt 100% theo từng Dòng họ, không trộn lẫn.

- **Đã làm (28/11/2026, v15 nấc 1b):** mỗi dòng họ chọn Bên Nội / Bên Ngoại / Nhà thông gia / Khác; giỗ trên Hôm nay và Lịch có nhãn bên, Lịch có lọc nhanh Tất cả / Bên Nội / Bên Ngoại khi xem Giỗ chạp; nhắc giỗ 3 mức (mặc định nhánh trực hệ + Giỗ Tổ) áp cho Lịch, Hôm nay, thông báo và người mời mặc định của lời mời giỗ. **Còn lại:** gia phả, bảng tin của 2 dòng họ trên cùng máy vẫn dùng chung một cây và một bảng tin; tách hẳn làm cùng đồng bộ máy chủ.
---

## DEC-006: Quyền riêng tư 3 vòng tròn & Các quan hệ thực tế nhạy cảm trên Gia phả
- **Trạng thái:** Đã chốt
- **Quyết định:**
  - **Phân lớp riêng tư (Privacy Rings):**
    - *Thông tin cơ bản trên cây* (Họ tên, Vai vế, Năm sinh/mất, Ảnh đại diện): Hiển thị trong toàn Dòng họ.
    - *Thông tin liên hệ* (SĐT, Email, Địa chỉ, Nơi làm việc): Mặc định chỉ hiện với **Gia đình gần / Nhánh ruột thịt**; chính chủ (hoặc Quản trị nếu là người lớn tuổi chưa dùng app) tự bật chia sẻ cho toàn Dòng họ khi muốn.
    - *Tài chính, Sức khỏe, Két sắt:* Khóa hoàn toàn trong không gian Cá nhân / Gia đình.
    - *Người đã khuất:* Ngày giỗ Âm lịch, tiểu sử, ảnh thờ và **tọa độ GPS mộ phần** mặc định mở cho toàn Dòng họ để phục vụ tảo mộ; ghi chú nhạy cảm/di chúc vẫn giữ trong Két Gia đình.
  - **Hỗ trợ đầy đủ quan hệ ngoài đời thật:**
    - Hỗ trợ nhiều cuộc hôn nhân (tái hôn / vợ cả – vợ lẽ thời xưa) với trạng thái *Đang chung sống / Đã ly hôn / Đã mất vợ-chồng*.
    - Quan hệ đã ly hôn hiển thị **nét đứt mảnh** và có tùy chọn *"Ẩn người cũ ở chế độ xem rút gọn, chỉ hiện trong hồ sơ chi tiết"*.
    - Hỗ trợ gắn nhãn tinh tế cho **Con nuôi** (đường nối nét chấm) và con theo cặp cha/mẹ sinh học hoặc đơn thân.
  - **Quyền tự cập nhật hồ sơ:** Thành viên đã nhận hồ sơ (`Claim`) được tự sửa ảnh, SĐT, tiểu sử của chính mình & con nhỏ; các thay đổi cấu trúc cây (cha/mẹ/vai vế) hoặc xóa người đi qua bước duyệt của Quản trị viên số.

- **Đã làm (28/11/2026, v15 nấc 1b):** số điện thoại chỉ người nhà gần (con cháu chung ông bà, gia đình mình) thấy, trừ khi chính chủ bật "Cho cả họ thấy"; nhiều cuộc hôn nhân với trạng thái (đang chung sống / đã ly hôn / vợ chồng đã mất), ly hôn vẽ viền nét đứt, có tuỳ chọn ẩn trên cây; con nuôi vẽ nét chấm; người đã nhận hồ sơ tự sửa số điện thoại, tiểu sử của mình và con nhỏ; đề nghị sửa cha/mẹ, vai vế, xoá người đi vào Cần duyệt cho quản trị.
---

## DEC-007: Kiến trúc Offline-First ↔ Cloud Sync theo Từng Thực Thể (Entity-Level Sync)
- **Trạng thái:** Đã chốt
- **Quyết định:**
  - **100% hoạt động Offline mượt mà** (xem gia phả, văn khấn, tọa độ mộ phần, tick thuốc, ghi chi tiêu ngay cả khi mất mạng ở quê/nghĩa trang).
  - **Đồng bộ theo từng thực thể (Entity-Level Sync)** thay vì ghi đè 1 file JSON lớn: mỗi bảng dữ liệu dùng UUID + `updated_at` + `version` + `deleted_at` (**Soft Delete**).
  - **Outbox Queue tại máy:** Ghi SQLite tức thì (0ms lag) → xếp hàng đợi `Outbox` → tự đồng bộ 2 chiều qua `last_sync_cursor` khi có mạng.
  - **Xử lý xung đột theo nhóm dữ liệu:**
    - *Thu chi, Việc nhà, Lịch, Tin nhắn, RSVP:* Field-level merge + Last-Write-Wins theo `updated_at`.
    - *Gia phả:* Optimistic Locking (`version`) + **Lịch sử chỉnh sửa (Audit Log / Revision History)** để đối chiếu và khôi phục 1 chạm, không âm thầm mất dữ liệu.
  - **Ảnh & Két sắt:** Nén ảnh phía client (WebP/JPEG ~200–400KB) lưu Object Storage + cache thumbnail offline; tài liệu **Két sắt mã hóa đầu cuối (E2EE) ngay trên thiết bị trước khi upload**.

- **Đã làm (05/12/2026, đồng bộ Dòng họ — phần 2):** nối chung bộ đồng bộ offline-first cho cả không gian Dòng họ (`clans/{cid}`) song song với Gia đình (`families/{fid}`) theo từng thực thể kèm shadow tách riêng (`family_hub_sync.db`), giữ nguyên Két và dữ liệu dùng thử (`family_hub_demo`) trên máy; riêng gia phả được chiếu thành từng người (`clanPersons`), từng cạnh (`clanEdges`) và lịch sử sửa cây (`treeEdits`) chỉ gửi đúng phía đang gắn (Nội hoặc Ngoại), giữ nguyên nhánh còn lại và `egoMemberId` của từng máy, không chép tên hay số điện thoại sang hồ sơ người khác; sinh mã ID ngẫu nhiên tránh trùng và hỗ trợ khôi phục khi đổi máy (kể cả tài khoản chỉ gắn họ). Phần ảnh và Két mã hoá đầu cuối làm ở Phần 4.
- **Đã làm (06/12/2026, Phần 4 — Két giấy tờ mã hoá đầu cuối E2EE & ranh giới trên Web):**
  - Nâng cấp Két từ v1 sang v2 (`VaultCryptoV2`): dùng `PBKDF2-HMAC-SHA256` (`210.000` vòng), khoá dữ liệu `DEK` 256-bit ngẫu nhiên và `AES-256-GCM` (kèm `AAD`, nonce 12 byte, tag 16 byte) bọc toàn bộ siêu dữ liệu (`title`, `docNumber`, `note`, `ownerName`, `expiryDate`, `pagePaths`...) lẫn tệp ảnh trang `.enc`; giữ `DEK` trong `flutter_secure_storage` (Android Keystore / iOS Keychain) và dọn sạch khi đăng xuất; nâng cấp an toàn v1 → v2 bằng cách xác minh đọc giải mã được tệp v2 trước khi xoá tệp v1 để chống mất giấy tờ khi tắt app giữa chừng.
  - Chốt **Lựa chọn A** cho phạm vi đồng bộ & mở khoá Két: chỉ đồng bộ Két riêng theo tài khoản tại `users/{uid}/vaultMeta/keyBundle`, `users/{uid}/vaultDocs/{docId}` và Storage `users/{uid}/vault/{docId}/{pageId}.enc` (khoá cứng trong `firestore.rules` và `storage.rules` chỉ cho chính chủ `uid`, cấm lưu khoá trần hoặc metadata chữ thường, chặn tuyệt đối khỏi `families/` và `clans/`, chống ghi đè `keyBundle` cũ); mở Két trên máy thứ hai bằng **Mật khẩu Két riêng** (>= 8 ký tự, độc lập mật khẩu Google) kèm **Mã dự phòng 24 ký tự / mã QR**; vá lỗi nút `"Mở két khẩn cấp"` khi đang khoá và dọn tệp tạm chia sẻ qua `PlatformFileShare`.
  - Chốt **Lựa chọn A** cho Két trên bản Web: **ẩn Két trên trình duyệt Web** và hiện thẻ thông báo rõ *"Két giấy tờ chỉ mở trên điện thoại để bảo vệ an toàn"*, đồng thời chặn đọc `vaultMeta`/`vaultDocs` và sự kiện hết hạn giấy tờ trên Web để loại trừ nguy cơ lộ khoá trên máy tính dùng chung.
---

## DEC-008: Minh bạch Quỹ Họ & Đóng góp công đức (VietQR + Sổ cái không xóa dấu)
- **Trạng thái:** Đã chốt
- **Quyết định:**
  - Phân tách quỹ theo từng **Đợt / Chiến dịch** (Giỗ Tổ, Khuyến học, Tu sửa Từ đường...).
  - Hỗ trợ sinh mã **VietQR động chuẩn Napas** (miễn phí giao dịch, tự điền sẵn STK Thủ quỹ/Ban quản trị + số tiền + nội dung chuẩn hóa) để con cháu quét chuyển khoản nhanh, Thủ quỹ xác nhận đối soát.
  - Hỗ trợ đóng theo **Hộ gia đình / Đinh / Tùy tâm**, có tùy chọn **ẩn số tiền công khai** (người ngoài chỉ thấy *Tên + Đã đóng góp*, Thủ quỹ & Ban kiểm soát thấy đủ số tiền).
  - **Không xóa trắng giao dịch quỹ:** Mọi khoản chi cho phép đính kèm ảnh hóa đơn; ghi nhầm chỉ được tạo **bút toán điều chỉnh (Void/Hoàn)** lưu vĩnh viễn trong lịch sử; hỗ trợ xuất **Báo cáo Thu–Chi PDF** 1 chạm để in dán tại Từ đường.

- **Đã làm (28/11/2026, v16 nấc 2b):** Quỹ họ theo đợt (mục tiêu, hạn chót, đóng theo hộ / đinh / tuỳ tâm). Nút "Đóng góp" tạo mã VietQR động chuẩn Napas (EMVCo, có mã kiểm tra CRC) với số tài khoản thủ quỹ, số tiền và nội dung "Tên + Đợt" không dấu. Người chuyển bấm "Tôi đã chuyển khoản", khoản vào mục chờ để thủ quỹ xác nhận (cả trong Hộp thư > Cần duyệt). Mặc định ẩn số tiền với người ngoài. Sổ cái không xoá: ghi nhầm thì huỷ bằng bút toán điều chỉnh có lý do, khoản gốc vẫn còn và bị gạch. Khoản chi đính kèm ảnh hoá đơn. Xuất báo cáo Thu–Chi PDF để in. Mở từ thẻ "Quỹ họ theo đợt" ở Thu chi của Dòng họ. Dữ liệu chỉ nằm trên máy cho tới khi nối máy chủ.
- **Đã làm (05/12/2026, đồng bộ Dòng họ — phần 2):** nối đồng bộ Firestore cho `fundAccount`, `fundCampaigns` và `fundEntries` dưới `clans/{cid}` (tách hẳn khỏi `families/`); sổ quỹ trên máy chủ chỉ cho phép thêm mới, khoá sửa/xoá khoản đã ghi để giữ nguyên số tiền, thủ quỹ xác nhận khoản chờ duyệt, hỗ trợ Ban khuyến học ghi chi trao thưởng và giữ chế độ ẩn/hiện số tiền công khai đồng bộ giữa app và `firebase/firestore.rules`.
---

## DEC-009: Tính kế thừa tài khoản (Digital Legacy) & Chống khóa chết dữ liệu
- **Trạng thái:** Đã chốt
- **Quyết định:**
  - **Phó quản trị dự phòng (Backup Co-Admin):** Khuyến nghị/nhắc chỉ định tối thiểu 1 Phó quản trị khi Dòng họ có từ 2 thành viên tài khoản trở lên.
  - **Quy trình Kế thừa có thời gian chờ (Succession Protocol):** Khi Quản trị chính không phản hồi/mất quyền truy cập, tối thiểu **2 thành viên đã xác minh** (Phó quản trị / Trưởng chi) cùng xác nhận yêu cầu bàn giao → hệ thống gửi cảnh báo khẩn (Push + Email/SMS) tới chủ cũ trong **7 ngày**; nếu không bị từ chối, quyền Quản trị số tự động chuyển tiếp an toàn.
  - **Két sắt E2EE an toàn không mất chìa:** Sinh **Tờ Mã Khôi Phục giấy (Recovery QR/Code)** lúc khởi tạo Két sắt + kết hợp ủy quyền **Break-Glass 48h** có cảnh báo khẩn P0 xuyên giờ yên tĩnh.
  - **Data Portability (Mang dữ liệu về nhà):** Luôn cho phép xuất **Gia phả chuẩn GEDCOM + PDF khổ lớn + JSON Backup**.
- **Đã làm (06/12/2026, Phần 4 — Khôi phục Két, Ảnh đại diện & Cloud Storage):**
  - *Chống khoá chết Két & xuất dữ liệu:* triển khai **Mã dự phòng 24 ký tự / mã QR** (`wrappedByRecovery` trong `VaultWrappedKeyBundle`) khi bật đồng bộ Két để khôi phục `DEK` nếu quên Mật khẩu Két; khoá kiểm tra quyền quản trị và xác thực PIN hợp lệ cho tính năng `"Mở két khẩn cấp"`; giữ nguyên xuất PDF gia phả, báo cáo quỹ/khuyến học, CSV và JSON Backup đa nền tảng qua `PlatformFileShare`. (Phần Kế thừa tài khoản Co-Admin / Succession 7 ngày chưa làm ở Phần 4).
  - *Ảnh đại diện & Cloud Storage (chốt Lựa chọn A):* nén mọi ảnh bằng `image` thuần Dart (`1600px` chung, `512px` ảnh đại diện, chất lượng JPEG `80%`), lưu cache bền vững trên máy (`MediaLocalCache`), xếp hàng tải lên khi mất mạng (`MediaUploadQueue`) với ref `'storage:...'` và hiển thị thống nhất qua `HubRemoteImage` (gỡ bỏ hoàn toàn `Image.file`); ảnh lưu dưới `families/{fid}/media/...` và `clans/{cid}/media/...` được bảo vệ bằng `firebase/storage.rules` (chặn `senior` sửa/xoá ảnh nhà, **cấm xoá** ảnh hoá đơn `fund/`); đổi ảnh đại diện Hồ sơ cá nhân tự đồng bộ trong Gia đình (`families/{fid}/media/avatars/...`) và tự sao chép sang `portraitPath` trên cây Dòng họ (`clans/{cid}/media/genealogy/...`) khi đã nối tài khoản (giữ `PersonMonogramAvatar` khi chưa có ảnh); Cloud Function `media_cleanup.ts` tự dọn ảnh mồ côi khi tài liệu Firestore thực sự bị xoá hoặc đổi đường dẫn (giữ nguyên khi bấm Hoàn tác 5 giây và tuyệt đối bỏ qua `fundEntries`).

---

## DEC-010: Hạ tầng 100% Hệ sinh thái Google (Giữ nguyên PostgreSQL + Node.js) & Mô hình Chi phí bền vững
- **Trạng thái:** Đã chốt
- **Nguyên tắc:** Gom toàn bộ vận hành về **1 tài khoản Google Cloud / Firebase (1 hóa đơn duy nhất)**, **không đổi sang NoSQL/Firestore** để giữ nguyên sức mạnh của kiến trúc **PostgreSQL + RLS + Node.js/TypeScript** đã xây cho Gia phả, Ghép nhánh và Đối soát Quỹ họ.
- **Kiến trúc triển khai:**
  - **Backend API:** Deploy nguyên `backend/` Node.js lên **Google Cloud Run** *(Free 2M request/tháng, scale về 0 = \$0 khi rảnh)*.
  - **Database (PostgreSQL + RLS):**
    - *Giai đoạn 1 (tiết kiệm tối đa):* PostgreSQL chạy trên **GCP Compute Engine `e2-micro`** (Always Free US ~\$0/tháng tận dụng kiến trúc Offline-First, hoặc Singapore ~\$6–8/tháng) + tự động backup hằng ngày sang GCS.
    - *Giai đoạn 2 (khi tăng trưởng):* Đổi duy nhất biến `DATABASE_URL` sang **Google Cloud SQL for PostgreSQL** (managed hoàn toàn, không sửa code).
  - **Xác thực & Thông báo:** **Firebase Auth** *(Google / Apple / Email = \$0; hạn chế SMS OTP, ưu tiên xác minh chéo QR)* + **Firebase Cloud Messaging (FCM)** *(\$0)* + **Google Cloud Scheduler** *(Free 3 job/tháng cho Daily Digest & nhắc giỗ)*.
  - **Lưu trữ Ảnh & Két sắt:** **Google Cloud Storage (GCS)** kèm nén ảnh phía máy (~40–250KB), cache dài hạn trên thiết bị, và mã hóa đầu cuối (E2EE) cho tài liệu Két sắt trước khi upload.
  - **Giám sát & Kiểm soát chi phí:** Firebase Crashlytics, Analytics, Remote Config, App Check, và **GCP Billing Budget Alert** (`\$5 / \$15 / \$30`).
- **Mô hình doanh thu (Freemium văn minh — 0 quảng cáo rác):**
  - **Miễn phí trọn đời** toàn bộ tính năng Gia đình cốt lõi (Today, Lịch Âm–Dương, Nhắc thuốc, Thu chi, Việc nhà, Chế độ Người cao tuổi, Gia phả cơ bản, Két sắt cơ bản).
  - **Gói Tổ Ấm Plus / Đại Tộc Pro** thanh toán qua **Google Play Billing** (1 người mua theo năm, cả nhà/cả họ dùng chung) cho dung lượng lưu trữ ảnh/Két sắt lớn, Gia phả đại tộc không giới hạn & xuất Phả đồ in khổ lớn A0/A1.
- **Cập nhật & Đã làm (06/12/2026, Phần 1–4 — Hạ tầng Firebase trọn gói, Cloud Storage & Nền tảng Web Firebase Hosting):**
  - *Điều chỉnh hạ tầng thực tế:* giữ nguyên nguyên tắc gom về **1 tài khoản Google / Firebase (`gia-ky`)**, nhưng từ Phần 1–4 đã chuyển sang vận hành trọn gói bằng **Firestore (`asia-southeast1`), Firebase Auth, Cloud Functions v2 (Node 22), FCM, Firebase Cloud Storage (`gia-ky.firebasestorage.app`) và Firebase Hosting** thay cho PostgreSQL/Cloud Run dự kiến ban đầu.
  - *Nền tảng Web & triển khai Firebase Hosting:* tách sạch `dart:io`, `HttpClient`, `sqflite`, `path_provider`, `flutter_local_notifications`, `timezone`, `flutter_secure_storage`, `Image.file` và `Platform.is*` khỏi code dùng chung qua conditional import (`*_io.dart` / `*_web.dart`); dùng `IndexedDbKeyValueStore` (`package:web` + dự phòng RAM nhất quán), `NoopLocalAlarmService`, `PlatformFileShare` (tải PDF/CSV/JSON/ảnh trên trình duyệt), `http` thuần Dart và `signInWithPopup`/`linkWithPopup` cho đăng nhập Google trên Web; dựng `mobile/web/` (`index.html`, `manifest.json`, icons), `mobile/lib/firebase_options.dart` (tự fallback cục bộ an toàn khi chưa điền cấu hình Web) và cấu hình `firebase/firebase.json` cho Firebase Hosting SPA (`rewrites` tới `/index.html`, `no-cache` cho bootstrap).
  - *Ranh giới tính năng trên Web (`PlatformCapabilities`):* ẩn Két giấy tờ với thông báo *"Két giấy tờ chỉ mở trên điện thoại để bảo vệ an toàn"*, ẩn chuông nhắc giờ cục bộ & mở khoá vân tay trong Cài đặt, đổi nút gọi trực tiếp sang SnackBar số điện thoại, và trên SOS chuyển sang mở Thẻ khẩn cấp kèm lời nhắc gọi trực tiếp bằng điện thoại.

---

## DEC-011: Cụm Tài Chính — Thống kê theo tháng, Ngân sách & Liên kết Khoản vay
- **Trạng thái:** Đã chốt *(Ưu tiên sớm)*
- **Quyết định:**
  - Bổ sung bộ chọn **Tháng/Năm** so sánh thu–chi giữa các tháng và **Ngân sách theo danh mục** (thanh tiến độ Xanh → Vàng → Đỏ khi sắp vượt ngưỡng).
  - Thêm nút **1 chạm "Đóng kỳ tháng này"** trên Khoản vay → tự trừ dư nợ còn lại + tự ghi 1 giao dịch vào Thu Chi.
  - Quỹ Họ triển khai theo `DEC-008` (VietQR + sổ cái không xóa dấu + PDF báo cáo).

- **Đã làm (28/11/2026, v16 nấc 2b):** Thu chi theo tháng (chuyển tháng trước/sau, dòng "Chi nhiều/ít hơn tháng trước"), ngân sách theo danh mục với thanh xanh → vàng từ 80% → đỏ khi vượt (nút "Ngân sách"). Nút "Đóng kỳ tháng này" trên khoản vay trừ dư nợ đúng một kỳ và tự ghi khoản chi "Trả nợ"; bấm lại thì trả cả hai về như cũ. Khoản thu chi mới lưu ngày đầy đủ dd/mm/yyyy.
---

## DEC-012: Cụm Công Việc & Kế Hoạch — Đi chợ chung, Checklist mẫu & Việc lặp ngày Âm
- **Trạng thái:** Đã chốt *(Ưu tiên sớm)*
- **Quyết định:**
  - Bổ sung **Danh sách đi chợ / Mua sắm cộng tác** kèm nút **"Chốt đơn & Ghi vào Thu Chi"** 1 chạm.
  - Bổ sung **Mẫu Checklist Việt Nam (Templates)**: *Chuẩn bị cỗ Giỗ*, *Sắm Tết*, *Du lịch có trẻ nhỏ*, *Đưa người nhà đi khám bệnh*.
  - Hỗ trợ **việc lặp theo ngày Âm lịch** (vd: Rằm & Mùng 1 hàng tháng).

- **Đã làm (28/11/2026, v16 nấc 2a):** đi chợ chung ghi tên người mua, nút "Chốt đơn & ghi vào Thu chi" gộp các món đã mua thành một khoản chi; 4 checklist mẫu (cỗ giỗ — tự kết thúc đúng ngày giỗ sắp tới, Sắm Tết, Du lịch có trẻ nhỏ, Đưa người nhà đi khám) tạo thành Kế hoạch một chạm; việc nhà lặp "Theo ngày âm" (Mùng 1, Rằm hoặc ngày khác; ngày 30 rơi vào 29 khi tháng thiếu).
---

## DEC-013: Cụm Chăm Sóc & Đời Sống — Sổ khám bệnh, Tồn kho thuốc, Chỉ số Ông/Bà & Thực đơn
- **Trạng thái:** Đã chốt *(Ưu tiên sớm cho Y tế; mở rộng dần Thực đơn & Học tập)*
- **Quyết định:**
  - **Y tế & Thuốc:** Bổ sung **Sổ khám bệnh + Ảnh đơn thuốc** theo từng thành viên, **Đếm tồn kho vỉ thuốc** (cảnh báo mua bổ sung trước khi hết 3–5 ngày), và **Chỉ số sức khỏe nhanh cho Ông/Bà** (Huyết áp / Đường huyết / Cân nặng — vượt ngưỡng báo con cháu).
  - **Thực đơn tuần:** Gắn thẻ **Kiêng ăn / Dị ứng** của từng người trong nhà + đẩy nguyên liệu sang Danh sách đi chợ.
  - **Học tập:** Bổ sung **Lịch học thêm / Đưa đón con** lặp theo thứ trong tuần.

- **Đã làm (28/11/2026, v16 nấc 2c):** Sổ khám bệnh theo từng người (ngày, nơi khám, chẩn đoán, lời dặn, hẹn tái khám, ảnh đơn thuốc). Đếm thuốc: nhập số viên còn và số viên mỗi ngày, app tự trừ theo ngày và nhắc mua thêm khi còn 5 ngày (thông báo trong Hộp thư). Chỉ số ông bà: huyết áp, đường huyết, cân nặng, có biểu đồ; vượt ngưỡng (huyết áp từ 140/90 hoặc dưới 90/60, đường huyết từ 7,0 hoặc dưới 3,9, cân nặng đổi từ 3 kg) thì báo vào nhóm gia đình và Hộp thư. Thực đơn: thẻ kiêng ăn / dị ứng theo người, cảnh báo món trùng ("Dị ứng tôm" gặp "canh bí xanh tôm"), nút đưa món một ngày sang Danh sách đi chợ. Học tập: lịch học thêm / đưa đón lặp theo thứ, hiện trên Lịch.
---

## DEC-014: Cụm Tài Sản & Giấy Tờ — Nhắc hạn Két sắt, Bảo dưỡng theo Km & Thợ ruột
- **Trạng thái:** Đã chốt *(Nhắc hạn Két sắt ưu tiên sớm; Bảo hành gia dụng mở rộng)*
- **Quyết định:**
  - **Két Sắt Số:** Tự động nhắc **ngày hết hạn giấy tờ quan trọng** (Hộ chiếu, CCCD, Bằng lái, Hợp đồng bảo hiểm/thuê nhà) trước 30/90 ngày và đồng bộ lên Lịch.
  - **Phương tiện & Gia dụng:** Bổ sung **Nhật ký bảo dưỡng theo số Km (ODO)** cho xe, cùng mục nhỏ **Thiết bị gia dụng & Danh bạ thợ ruột gia đình** (bảo hành + gọi thợ 1 chạm).

- **Đã làm (28/11/2026, v16 nấc 2c):** Giấy tờ trong Két có ngày hết hạn (thêm loại Hộ chiếu, Bằng lái, Bảo hiểm, Hợp đồng thuê nhà); nhắc trước 90 và 30 ngày trong Hộp thư, hiện trên Lịch ở mốc 90, 30 ngày và ngày hết hạn; mục "Giấy tờ sắp hết hạn" đầu Két. Xe: nhật ký bảo dưỡng theo km (thay dầu, lọc gió, lốp, má phanh…), tự đặt mốc lần tới, nhắc khi còn 300 km, ODO tự cập nhật. Mục mới "Gia dụng": thiết bị, hạn bảo hành, thợ ruột, gọi thợ một chạm.
---

## DEC-015: Cụm Nếp Nhà & Ghi Chép — Chế độ Đọc Văn Khấn thông minh (Prayer Mode)
- **Trạng thái:** Đã chốt *(Ưu tiên sớm — Điểm bản sắc)*
- **Quyết định:**
  - Bổ sung **Chế độ Đọc Văn Khấn**: giữ màn hình luôn sáng (`Keep Screen On`) + thanh chỉnh nhanh cỡ chữ lớn khi đứng đọc trước ban thờ.
  - **Tự động điền ngữ cảnh sống vào bài khấn mẫu:** `{Ngày Âm lịch hôm nay}`, `{Năm Can Chi}`, `{Họ tên gia chủ}`, `{Địa chỉ nhà}`.

- **Đã làm (28/11/2026, v16 nấc 2a):** bài văn cúng giữ màn hình sáng khi đang đọc, thanh cỡ chữ ở đáy (14–34), tự điền {Ngày Âm lịch hôm nay}, {Năm Can Chi}, {Họ tên gia chủ}, {Địa chỉ nhà} (ô thiếu dữ liệu tô vàng để đọc miệng); form viết bài có nút chèn các ô tự điền.
- **Sửa (28/11/2026):** văn khấn được gán vào dịp, sự kiện không tự đoán bài. Trong bài văn cúng có mục "Dùng cho dịp": chọn loại (ngày giỗ, Rằm & Mùng 1, Tết, Giao thừa, Ông Táo) hoặc gán riêng cho giỗ một người hay một sự kiện. Mỗi dịp chỉ một bài. Dịp chưa gán thì không hiện nút "Đọc văn khấn"; trong chi tiết sự kiện có nút "Gán văn khấn cho dịp này".
---

## DEC-016: Cụm Cội Nguồn & Khuyến Học — Hành trình Tảo Mộ, Tra cứu Xưng Hô & Sổ Vàng
- **Trạng thái:** Đã chốt *(Ưu tiên sớm cho Mộ phần & Tra cứu xưng hô)*
- **Quyết định:**
  - **Danh sách / Hành trình Tảo Mộ:** Gom toàn bộ mộ phần tổ tiên có GPS vào 1 danh sách theo khu nghĩa trang + dẫn đường từng điểm & ghi chú tình trạng tu sửa mộ.
  - **Tra cứu Xưng Hô giữa 2 người bất kỳ** trên Gia phả (chỉ rõ vai vế & đường nối qua cụ tổ chung).
  - **Sổ Vàng Khuyến Học:** Phụ huynh nộp ảnh giấy khen → Ban Khuyến học duyệt → vinh danh trên Bảng Vàng dòng họ dịp Giỗ Tổ.
- **Nguyên tắc chống phình app:** Mọi module phụ vẫn giữ cơ chế **Bật/Tắt độc lập theo từng Không gian** (`OptionalModule`) để giao diện luôn gọn gàng theo đúng nhu cầu từng nhà.


- **Đã làm phần 1 (28/11/2026, v15 nấc 1c):** Tra cứu xưng hô giữa 2 người bất kỳ (hai chiều + đường nối qua tổ chung gần nhất); Hành trình tảo mộ (nhóm theo nghĩa trang, chỉ đường từng mộ, "Đi lần lượt" qua mọi mộ có vị trí, đánh dấu đã viếng, tình trạng mộ và ghi chú tu sửa). Mở từ nút ⋯ trên cây gia phả, nút "Xưng hô với tôi" ở thẻ người, nút "Tảo mộ" dịp Thanh minh ở Hôm nay. Sổ Vàng Khuyến Học (phần 2) làm ở Đợt 2.
- **Đã làm phần 2 (28/11/2026, v16 nấc 2c):** Sổ Vàng Khuyến Học: phụ huynh nộp giấy khen (ảnh, thành tích, năm học) → ban khuyến học duyệt ở Khuyến học hoặc Hộp thư > Cần duyệt, có thể kèm phần thưởng → lên Bảng vàng; trả lại thì ghi lý do cho phụ huynh xem.
---

- **Cập nhật 29/11/2026 (Khuyến học):** đợt khuyến học theo năm học (hạn nộp, ngày trao, quỹ chi, mức thưởng theo loại thành tích); một luồng "Nộp thành tích" cho mọi người, ban khuyến học duyệt (tự điền mức thưởng) hoặc trả lại kèm lý do, người nộp sửa và nộp lại, có thông báo kết quả; chỉ ban khuyến học ghi thẳng, sửa, xoá; "Đã trao" ghi khoản chi vào đợt Quỹ họ, "Huỷ trao" ghi bút toán điều chỉnh; ảnh giấy khen theo sang Bảng vàng; in danh sách vinh danh PDF theo chi; chúc mừng lên bảng tin. Màn Học tập của Gia đình không còn tạo khen thưởng riêng, chỉ dẫn sang Bảng vàng dòng họ.

## DEC-017: Nâng cấp Chế Độ Người Cao Tuổi (Senior Mode) — Chăm sóc từ xa & Chống bấm nhầm
- **Trạng thái:** Đã chốt
- **Quyết định:**
  - **Quản trị từ xa bởi con cháu (Remote Caregiver Control):** Con cháu cấu hình lịch thuốc, danh bạ gọi nhanh và gửi lời chúc/ảnh từ máy của mình để tự đồng bộ hiển thị to rõ trên máy Ông/Bà.
  - **Cảnh báo quên thuốc cho con cháu:** Quá giờ uống thuốc **30 phút** chưa xác nhận → tự đẩy thông báo P1 sang máy con cháu để gọi điện nhắc khéo.
  - **Nút "Sáng nay Ông/Bà khỏe ✓" (Daily Check-in 1 chạm):** Báo bình an 1 chạm mỗi sáng cho con cháu ở xa yên tâm.
  - **Tương tác không cần gõ phím:** Bổ sung **Voice Note giữ-để-nói (5–15 giây)** bên cạnh 4 nút trả lời nhanh, và nút **Loa đọc to (TTS tiếng Việt)** trên thẻ ngày, hộp thư & hướng dẫn uống thuốc.
  - **Gọi nhanh bằng Ảnh Mặt Thật (Photo Speed-Dial):** Hiển thị ảnh chân dung lớn của con cháu kèm 2 nút **Gọi điện thường** và **Gọi Zalo Video**.
  - **SOS Khẩn cấp thông minh:** Đếm ngược **3 giây** (có nút Hủy lớn chống bấm nhầm) → quay số người thân ưu tiên + đẩy cảnh báo P0 xuyên giờ yên tĩnh kèm **tọa độ GPS hiện tại**.
  - **Chống thoát nhầm:** Đổi nút *"Về Chế Độ Thường"* sang **nhấn giữ 3 giây** (hoặc xác nhận PIN con cháu).

---

## DEC-018: Hệ thống Widget Màn Hình Chính Điện Thoại (Android trước, mở rộng iOS)
- **Trạng thái:** Đã chốt
- **Quyết định:** Xây dựng 4 mẫu Widget siêu nhẹ pin (dùng `home_widget` + native AppWidgetProvider / WidgetKit, tự cập nhật lúc 00:00 và khi dữ liệu thay đổi):
  1. **Widget Lịch Âm–Dương & Đếm Ngược Mốc Sắp Tới (4×2):** Thứ/Ngày Dương + Ngày Âm + Tiết Khí + Đếm ngược ngày Giỗ/Sự kiện gần nhất; tự đổi tông màu theo Theme Mùa Lễ Hội.
  2. **Widget Nhắc Thuốc & Việc Hôm Nay (4×2):** Tick trực tiếp 2–3 cữ thuốc/việc quan trọng ngay ngoài màn hình chính không cần mở app.
  3. **Widget Gọi Nhanh Người Thân cho máy Ông/Bà (4×2 / 4×4):** 3–4 ảnh chân dung thật to của con cháu + nút SOS đỏ đặt thẳng ngoài màn hình chính.
  4. **Widget Khung Ảnh & Lời Chúc Gia Đình (4×2):** Tự động hiển thị ảnh & lời chúc mới nhất con cháu gửi vào Hộp thư Ông/Bà (kiểu khung ảnh kỹ thuật số mini).


---

## DEC-019: Luồng Liên kết Tài khoản, Đa phương thức & Xác thực 3 bậc (Tối ưu 0 đồng SMS)
- **Trạng thái:** Đã chốt
- **Quyết định:**
  - **Progressive Auth:** Dùng cục bộ (offline) ngay không ép đăng nhập; mời liên kết tài khoản khi cần sao lưu Cloud, mời người thân, tham gia Dòng họ hoặc đồng bộ Két sắt.
  - **Multi-Provider trên 1 `uid` duy nhất (Firebase Auth):** Hỗ trợ **Google Sign-In**, **Sign in with Apple** (bắt buộc cho App Store) và **Email Link / Email–Mật khẩu**; tự động gộp (`linkWithCredential`) khi trùng email để không tạo tài khoản rỗng trùng lặp; không ép SMS OTP lúc đăng ký.
  - **Ghép cặp không mật khẩu cho Ông/Bà (Senior QR Pairing):** Con cháu tạo mã QR có hạn **15 phút** → máy Ông/Bà quét → Cloud Run cấp Custom Auth Token giới hạn gắn thẳng vào hồ sơ Ông/Bà.
  - **Xác thực & Nhận hồ sơ 3 bậc:**
    - *Bậc 0:* Dùng thử cục bộ.
    - *Bậc 1:* Đã xác thực Google / Apple / Email.
    - *Bậc 2:* Đã khớp hồ sơ `Person` qua **Mã mời đích danh 1-1** (tự nhận ngay) hoặc **Mã mời chung + Duyệt 1 chạm** từ Quản trị viên số.
  - **Quản lý thiết bị:** Danh sách thiết bị đang đăng nhập + nút **Đăng xuất từ xa**.

---

## DEC-020: Chính sách Pháp lý & Tuân thủ (Google Play • App Store • Nghị định 13/2023/NĐ-CP)
- **Trạng thái:** Đã chốt
- **Quyết định:** Chuẩn bị đủ 5 hạng mục pháp lý trước khi phát hành Store:
  1. **Điều khoản Sử dụng (ToS) & Chính sách Quyền Riêng Tư (Privacy Policy)** bằng tiếng Việt minh bạch, host miễn phí trên **Firebase Hosting**, gắn link tại màn Đăng nhập, Cài đặt và trang Store.
  2. **Đồng ý tường minh (Explicit Consent theo NĐ 13/2023):** Checkbox không tick sẵn khi bật Cloud Sync (cam kết không bán dữ liệu, không quảng cáo, Két sắt E2EE trên thiết bị).
  3. **Quyền với Hồ sơ trẻ em (<16 tuổi) & Người chưa dùng app (Shadow Profiles):** Xác nhận thẩm quyền gia đình khi tạo + cơ chế **Yêu cầu ẩn / gỡ thông tin cá nhân (Opt-out / Takedown)** trên gia phả.
  4. **Miễn trừ Y tế (Medical Disclaimer):** Hiển thị rõ tại mục Y tế & Thuốc rằng tính năng chỉ hỗ trợ ghi chép & nhắc lịch cá nhân, không thay thế chẩn đoán hay chỉ định bác sĩ.
  5. **Miễn trừ Khẩn cấp (SOS Disclaimer):** Ghi rõ tính năng SOS phụ thuộc kết nối di động/Internet hiện có, không thay thế hạ tầng khẩn cấp quốc gia khi mất sóng.

---

## DEC-021: Luồng Xóa Tài Khoản (Chuẩn Store + Bảo toàn cấu trúc Gia Phả)
- **Trạng thái:** Đã chốt
- **Quyết định:**
  - Cung cấp đủ **2 điểm xóa tài khoản**: ngay trong app (*Cài đặt → Cá nhân → Xóa tài khoản*) **VÀ** 1 trang **Web yêu cầu xóa tài khoản** trên Firebase Hosting (cho người đã gỡ app).
  - **Pre-flight Check an toàn:** Nếu là Quản trị viên duy nhất của Gia đình/Dòng họ có thành viên khác → bắt buộc **Chuyển quyền Quản trị** (hoặc *Giải tán không gian* nếu chỉ có 1 mình) + nhắc tải **JSON Backup** trước khi xóa.
  - **Xóa vĩnh viễn 100% dữ liệu riêng tư cá nhân:** Tài khoản Firebase Auth, Không gian Cá nhân, Két sắt cá nhân, SĐT, Email, địa chỉ, ảnh đại diện cá nhân, GPS, token push.
  - **Bảo toàn cây Gia Phả — cho người dùng chọn 1 trong 2 mức:**
    1. **Giữ vẹn cây gia phả *(khuyên dùng)*:** Hủy liên kết tài khoản, xóa sạch thông tin liên hệ/ảnh riêng tư, giữ nút lưu trữ tối giản (*Họ tên + quan hệ huyết thống*) để không làm đứt mạch cây của con cháu.
    2. **Ẩn danh tuyệt đối *(Right to be Forgotten)*:** Đổi tên thành *"Thành viên đã ẩn thông tin"* và xóa sạch thuộc tính cá nhân, chỉ giữ nút cầu nối rỗng để đồ thị không bị lỗi cấu trúc.
  - **Ân hạn 14 ngày (Grace Period):** Đăng xuất & vô hiệu hóa ngay lập tức khi bấm xóa; tự động xóa sạch vĩnh viễn sau 14 ngày nếu người dùng không đăng nhập lại để hủy yêu cầu.


---

## DEC-022: Bảo mật nhiều lớp (Defense-in-Depth)
- **Trạng thái:** Đã chốt
- **Quyết định:**
  - **Khóa phần cứng thiết bị:** Lưu khóa chủ Két sắt & token nhạy cảm trong `Android Keystore / iOS Keychain` (`flutter_secure_storage`), không lưu khóa trần trong SQLite/SharedPreferences.
  - **Bảo vệ màn hình:** Bật `FLAG_SECURE` (chống chụp/quay màn hình trên Android) & làm mờ màn hình đa nhiệm (App Switcher Privacy Blur) khi mở **Két Sắt Số**, **Ghi chú nhạy cảm**, hoặc bật **Chế độ Riêng tư**.
  - **Chống dò mã & spam:** Nhập sai PIN 5 lần → khóa tạm tăng dần (30s → 2p → 15p); Rate Limit chống đoán mã mời trên Backend; bật **Firebase App Check** (Play Integrity / App Attest) chặn bot/app giả mạo.
  - **Két sắt E2EE & Tách biệt cứng:** Mã hóa AES-256-GCM trên thiết bị trước khi upload lên GCS; khóa cứng ranh giới dữ liệu giữa các gia đình/dòng họ bằng **PostgreSQL RLS** theo `space_id`; ghi **Audit Log** cho mọi thao tác nhạy cảm (*Break-Glass, chuyển Admin, duyệt Claim, xuất Backup, điều chỉnh Quỹ họ*).

---

## DEC-023: Tốc độ & Hiệu năng 60fps trên mọi dòng máy (kể cả máy tầm trung của Ông/Bà)
- **Trạng thái:** Đã chốt
- **Quyết định:**
  - **Cold Start < 1 giây:** Tách bảng SQLite chuẩn theo entity (`DEC-007`) + **Lazy-Load theo Tab** (mở app chỉ tải dữ liệu tab *Hôm Nay* trước trong ~50–100ms, các tab khác tải theo nhu cầu hoặc nạp ngầm sau frame đầu).
  - **Zero Jank với Dart `Isolate`:** Đẩy nén ảnh, mã hóa/giải mã Két sắt, parse JSON backup lớn và tính bố cục gia phả lớn ra `Isolate` nền.
  - **Gia phả lớn (300–2.000+ người):** Áp dụng **Viewport Culling** (chỉ vẽ các nút nằm trong vùng khung hình đang xem) + **Thu gọn / Mở rộng theo Chi** (`Collapsible Branches`) + tìm kiếm không dấu tức thì.
  - **Quản lý ảnh & bộ nhớ máy:** Dùng 3 cỡ ảnh (*thumbnail 120px / medium 800px / full khi zoom*) + tự dọn cache ảnh vượt ngưỡng **150MB** để không đầy máy Ông/Bà; phát hành **Android App Bundle (`.aab`)** lên CH Play để gói tải nhẹ (~12–15MB).

---

## DEC-024: Độ Tin Cậy, Sao Lưu & Quy Trình Phát Hành An Toàn (Reliability & Ops)
- **Trạng thái:** Đã chốt
- **Quyết định:**
  - **Schema Migration an toàn:** Mọi nâng cấp SQLite local & PostgreSQL đều có migration theo phiên bản và test tự động tương thích dữ liệu cũ.
  - **Auto-Backup PostgreSQL 3 tầng sang GCS:** Sao lưu tự động hàng ngày, lưu giữ theo chu kỳ **7 bản ngày • 4 bản tuần • 12 bản tháng** và định kỳ test khôi phục.
  - **Giám sát chủ động (\$0):** Tích hợp **Firebase Crashlytics** + **Firebase Performance**.
  - **CI/CD & Phát hành cuốn chiếu:** Bật **GitHub Actions CI** chạy toàn bộ test Backend + Flutter trước khi merge `main`; phát hành Google Play cuốn chiếu (*Internal → 10% → 50% → 100%*) kết hợp **Firebase Remote Config** làm Feature Flag / Kill-Switch từ xa.

---

## DEC-025: Chuẩn giao diện — lưới khoảng cách 4, thang chữ chung, giữ nguyên thẻ chào
- **Trạng thái:** Đã chốt (27/11/2026, sau rà soát `docs/ui-audit/2026-11-27-ui-audit.md`)
- **Quyết định:**
  - Khoảng cách chỉ dùng `HubSpacing` trên lưới 4: 4 · 8 · 12 · 16 · 24 · 32 (+ 88 cho đáy danh sách có nút nổi). Lề màn hình và đệm thẻ 16, giữa thẻ 12, giữa mục 24. Màn rộng giới hạn nội dung 720.
  - Thang chữ trong `textTheme`: 12 · 14 · 16 (chữ đọc, tối thiểu) · 20 · 24. Màn Người cao tuổi giữ thang lớn riêng.
  - Cỡ chữ = cỡ chữ của điện thoại × cài đặt "Cỡ chữ" trong app, tối đa 1.6 lần.
  - Một định dạng tiền: dấu chấm, "21.030.000 đ".
  - Form toàn màn hình có **một** nút Lưu, ghim ở đáy.
  - Giữ màu chính emerald và hệ token hiện có của app (không đổi sang chuẩn indigo của React Native).
  - **Thẻ chào màn Hôm nay giữ nguyên nội dung và kiểu dáng** (chủ dự án yêu cầu); quy tắc khoảng cách chỉ áp cho phần xung quanh.
  - **Nút ẩn số tiền giữ trên thanh trên cùng** để bật/tắt một chạm.
  - **Bộ lọc Cá nhân / Gia đình / Dòng họ giữ kiểu cũ** (ô "Tất cả" + 3 ô) ở Hôm nay, Lịch, Hộp thư — chủ dự án thấy đẹp hơn bản thu gọn "Tất cả ▾".
- **Phương án đã loại:** thu bộ lọc 4 ô thành một nút "Tất cả ▾"; bỏ nút ẩn số tiền khỏi thanh trên (phải vào Cài đặt mới tắt được — quá chậm); chuyển "Giờ hoàng đạo" sang màn Lịch.

---

## DEC-026: Gói Cá nhân · Gia đình · Dòng họ — mở hết mô-đun gia đình, giới hạn theo số lượng
- **Trạng thái:** Đã chốt (27/11/2026); đặc tả đã duyệt tại `docs/features/goi-ca-nhan-gia-dinh-dong-ho.md` (cả 5 giả định: họ chưa mua gói dùng cây 5 đời/30 người; sơ đồ nhà 3/5 đời; dung lượng 500 MB/10 GB/1 GB/50 GB; gói Dòng họ tặng gói Gia đình cho 1 nhà; chỉ quản trị được mua).
- **Quyết định:**
  - 3 gói đặt tên theo 3 loại không gian: **gói Cá nhân** (miễn phí), **gói Gia đình** (một nhà, một người mua cả nhà dùng), **gói Dòng họ** (một họ, giá theo nấc 100 / 300 / không giới hạn người dùng). Không dùng tên Lite / Plus / Ex.
  - **Mô-đun gia đình mở hết ở mọi gói**; gói Cá nhân chỉ giới hạn số lượng (6 người trong nhà, 5 giấy tờ két, dung lượng ảnh, sơ đồ 3 đời).
  - **Mô-đun dòng họ** (quỹ họ, khuyến học, duyệt thành viên, ghép nhánh, in sách gia phả đầy đủ) chỉ mở ở gói Dòng họ.
  - Gói gắn với **nhóm**, không tính tiền theo từng người. Máy ông bà ở chế độ người cao tuổi không tính vào giới hạn.
  - **Nhắc thuốc, SOS, chế độ người cao tuổi luôn miễn phí.** Hết hạn không xoá dữ liệu, phần vượt giới hạn chỉ xem.
- **Lý do:** người Việt ít trả tiền cho app gia đình (đã có nhiều bản miễn phí); nguồn thu thực tế nằm ở dòng họ — một người trả cho cả trăm người dùng, và mỗi họ kéo thêm con cháu vào app.
- **Phương án đã loại:** bán lẻ từng mô-đun (nhiều lần phải quyết định, mỗi lần thu ít, các mô-đun đều có bản miễn phí ở app khác); khoá mô-đun gia đình theo gói (cách B); tính tiền theo đầu người; quảng cáo (DEC-010).
- **Điều kiện:** cần đăng nhập thật + đồng bộ nhóm qua máy chủ trước khi bán (app hiện lưu riêng từng máy).

## DEC-027: Font Google Sans Flex đóng gói sẵn; không dùng emoji trong giao diện
- **Trạng thái:** Đã chốt (27/11/2026).
- **Quyết định:**
  - Cả app dùng **Google Sans Flex** (bản Google Sans mở của Google, phát hành 11/2025, giấy phép SIL OFL 1.1, dùng thương mại được). 4 file độ đậm tĩnh cắt từ file biến thiên, chỉ giữ chữ Latin + tiếng Việt (~450 KB), ở `mobile/assets/fonts/google_sans_flex/` kèm `OFL.txt` (hiện trong màn Giấy phép). Tên font ở một chỗ: `AppTheme.fontFamily`.
  - **Độ đậm đã chỉnh nhẹ hơn**: Google Sans trông đậm hơn Roboto ở cùng số, chủ dự án thấy tiêu đề hơi đậm. File "Medium/SemiBold/Bold" (500/600/700 trong code) được cắt ở trục đậm 480/530/580. Chỉnh ở file font nên áp dụng đồng loạt, kể cả chỗ ghi `FontWeight.w700` trực tiếp.
  - **Không dùng emoji** trong chữ hiển thị (tin nhắn trả lời nhanh, nút cảm xúc, nhắc thuốc…); dùng icon Material. Emoji hiện khác nhau giữa các máy và không theo màu chủ đề. Khoá cảm xúc lưu trong dữ liệu (`reactions`) vẫn giữ nguyên để không phải đổi dữ liệu cũ, chỉ đổi cách hiện.
  - **Chế độ Người cao tuổi không xuống dòng** ở tiêu đề và nhãn: nhãn ngắn tự thu nhỏ vừa một dòng (`_oneLine`), nội dung dài (tên thuốc, việc dòng họ) cắt "…"; giờ uống thuốc chuyển xuống dòng phụ, quan hệ người thân thành dòng riêng. Chỉ nội dung tin nhắn được nhiều dòng.
- **Lý do:** chủ dự án thích Google Sans; chữ tròn, thân thiện, dễ đọc. Trước đó app không đặt font → Android hiện Roboto, iPhone hiện SF Pro.
- **Phương án đã loại:** Google Sans gốc / Product Sans (độc quyền); tải font qua mạng bằng gói `google_fonts` (mất mạng thì hiện font khác, thêm phụ thuộc).
- **Lưu ý:** thẻ chào màn Hôm nay chỉ đổi font theo cả app, không đổi bố cục (DEC-025). Ký hiệu ₫ không có trong font (app dùng chữ "đ"). `textStyle:` của nút và `labelStyle:` của thanh tab phải ghi `fontFamily: AppTheme.fontFamily` vì không tự thừa hưởng font của theme (có test).
- **Kèm theo — dung lượng APK:** bản gộp 3 loại chip ~65 MB; build tách theo chip (`--split-per-abi`) mỗi file ~20 MB; lên Google Play dùng `.aab`. Lệnh trong `docs/gioi-thieu.md`.

## DEC-028: Vị trí & thời tiết — hỏi một lần, tự cập nhật, theo nơi đang đứng
- **Trạng thái:** Đã chốt (28/11/2026).
- **Quyết định:**
  - Hỏi quyền vị trí **một lần**, lần đầu vào Hôm nay (chỉ trên điện thoại): bảng giải thích ngắn "Thời tiết nơi bạn đang ở" → Cho phép / Để sau, rồi mới tới hộp xin quyền của hệ điều hành. Chọn "Để sau" thì không hỏi lại; bật lại ở Cài đặt → Bảo mật và riêng tư → **Dùng vị trí**. Lựa chọn lưu trong `AppSettings.locationConsent` (`ask` / `on` / `off`).
  - Chưa đồng ý thì app **không đọc** vị trí.
  - Tự cập nhật khi mở app và khi quay lại app nếu lần trước quá 30 phút; không theo dõi vị trí khi chạy nền.
  - Thời tiết ở thẻ chào lấy theo **toạ độ thật**, ghi tên tỉnh gần nhất; sang tỉnh khác thì đổi theo. Không có quyền thì dùng tỉnh trong hồ sơ. Không bao giờ lấy nhầm thời tiết tỉnh của người khác.
  - Vị trí hiện tại **không ghi đè** tỉnh trong hồ sơ (nơi sống/quê, người thân dựa vào).
  - Cập nhật tay: kéo xuống ở Hôm nay. Bỏ nút ↻ ở "Nhịp cầu yêu thương" và nút định vị trong bảng hỏi thăm (sai ngữ cảnh).
  - SOS vẫn tự lấy vị trí mới nhất mỗi lần bấm.
- **Lý do:** trước đây quyền chỉ được hỏi khi bấm nút ở mục hỏi thăm (nhiều người không bao giờ bấm), thời tiết luôn theo tỉnh trong hồ sơ nên đi xa vẫn hiện thời tiết nhà, và chỉ cập nhật lúc mở app.

## DEC-029: SOS — một chạm là có người biết
- **Trạng thái:** Đã chốt (28/11/2026). Chủ dự án chọn: **gọi người nhà trước**, **đếm ngược 5 giây**.
- **Quyết định:**
  - Bấm SOS → màn đỏ toàn màn, **đếm ngược 5 giây**, nút **HUỶ – TÔI BẤM NHẦM** rất to (nút Back cũng là huỷ), nút "Gọi ngay".
  - Hết giờ: **tự gọi thẳng** người số 1 (mặc định) hoặc 115 nếu gia đình chọn — không qua bàn phím gọi (quyền CALL_PHONE, xin lúc thiết lập). Chưa có quyền thì mở bàn phím với số sẵn.
  - Sau cuộc gọi: **Nhắn vị trí cho cả nhà** (một tin, tất cả người nhận), gọi người tiếp theo, gọi 115, và ô **"Đọc cho tổng đài 115"** in địa chỉ nhà chữ to, trạng thái vị trí, mức pin.
  - Người nhận SOS: **tối đa 3 người có thứ tự** (Cài đặt → Cá nhân → SOS). Có ô **địa chỉ nhà**, chọn **gọi người số 1 hay 115**, nút **Thử SOS** (chạy đủ nhưng không gọi, tin nhắn ghi "[THỬ]") và gợi ý bật SOS của chính điện thoại.
  - Tin nhắn: **tên người bấm, giờ, link vị trí kèm sai số, địa chỉ nhà, % pin**, "Gọi lại ngay"; không có vị trí thì nói rõ.
  - **Quyền gọi và vị trí xin lúc lưu thiết lập SOS** (có con cháu bên cạnh); màn SOS không bao giờ hiện hộp xin quyền. Vị trí được lấy sẵn khi mở màn Người cao tuổi.
  - **Nhật ký**: mỗi lần SOS (kể cả huỷ, thử) ghi vào Hộp thư của máy: giờ + đã làm gì.
- **Giới hạn:** chưa báo thẳng vào máy con cháu (cần đăng nhập/đồng bộ — đặc tả `dang-nhap-dong-bo.md`); không tự gửi SMS (Google Play hạn chế quyền SEND_SMS) nên tin nhắn cần bấm Gửi một lần.

## DEC-030: Hiệu ứng mùa lễ trên thẻ chào — nhanh hơn, mượt hơn
- **Trạng thái:** Đã chốt (28/11/2026).
- **Quyết định:**
  - Hiệu ứng chạy theo **thời gian liên tục** (Ticker), không còn vòng 14 giây quay về đầu, nên không có cú nhảy chung của mọi hạt.
  - Mỗi hạt rơi hết thẻ trong **6–10 giây**, lắc ngang 8–12 px (chu kỳ 3–4 giây), xoay một vòng mỗi 6–8 giây. Pháo hoa nổ so le mỗi 2,4 giây, đèn lồng đung đưa chu kỳ 4 giây.
  - Hạt **mờ dần ở 10% mép trên và dưới**, không bật ra hay tắt phụt.
  - Lớp hiệu ứng và lớp hoa văn tĩnh có **RepaintBoundary riêng**: mỗi khung chỉ vẽ lại các hạt; Paint tạo sẵn một lần.
  - Giữ nguyên: bố cục, chữ, màu của thẻ; tự dừng khi màn khác đè lên hoặc bật "Giảm chuyển động".

## DEC-031: Xem trước khi sửa, hồ sơ thành viên, tin nhắn theo chuỗi
- **Trạng thái:** Đã chốt (28/11/2026). Chủ dự án: "Chức năng đã có thì làm cho đúng luồng, mọi thứ giả định, nối máy chủ là chạy. Tin nhắn trả lời xếp theo thread."
- **Quyết định:**
  - **Bấm mục → xem chi tiết trước**, Sửa / Xoá nằm trong màn chi tiết (`showHubDetailSheet`). Áp cho thuốc, tiêm chủng, lịch thi, khuyến học, việc nhà, thực đơn ngày (ở cả Sổ tay và Hôm nay). Khuyến học sửa được (trước chỉ thêm/xoá).
  - **Hồ sơ thành viên** (`MemberProfileScreen`): mở từ tab Gia đình, Cài đặt → Thành viên, tên người trong màn chi tiết, thẻ Nhịp cầu yêu thương, ảnh đại diện trong tin nhắn. Có Gọi, Nhắn, Sửa (chỉ quản trị); thông tin, sức khoẻ, việc đang làm, học tập của người đó. Ai trong nhà cũng xem được.
  - **Tin nhắn:** tab Tin nhắn là danh sách trò chuyện: Cả nhà, Thư ông bà, Bảng tin dòng họ, và **nhắn riêng** từng người ("Tin nhắn mới"). Mỗi tin có **chuỗi trả lời** riêng (dòng "2 trả lời · 1 mới" mở màn chuỗi); trả lời một câu trả lời vẫn vào cùng chuỗi. Bảng tin họ: chỉ ban quản trị đăng tin mới, ai cũng trả lời trong chuỗi.
  - Dữ liệu vẫn lưu trên máy; mỗi tin đã có mã cuộc trò chuyện, `threadRootId`, `participantIds` để đồng bộ nguyên dạng khi nối máy chủ (bảng `space_messages`).

## DEC-032: Lời mời dự (ăn cỗ, giỗ, cơm nhà) và ngày âm lịch
- **Trạng thái:** Đã chốt (28/11/2026).
- **Lời mời:**
  - Tạo từ một sự kiện trong Lịch (sự kiện tự tạo hoặc ngày giỗ từ gia phả): nút **"Mời mọi người"**. Chọn người mời (mặc định cả sổ), hạn trả lời, 6/8/10 người một mâm, lời nhắn. Sổ Dòng họ chỉ ban quản trị mời; sổ Gia đình ai cũng mời được.
  - Gửi đi: một tin có thẻ lời mời trong Cả nhà / Bảng tin dòng họ (hỏi đáp trong chuỗi trả lời của tin đó) + thông báo cho người được mời.
  - Người được mời: màn lời mời có 3 nút lớn **Đi / Chưa chắc / Không đi**; chọn Đi thì nhập số người lớn, trẻ em; một người trả lời cho cả nhà mình. Sửa được tới hạn trả lời hoặc tới khi chốt.
  - Người mời: tổng người, lớn/nhỏ, số mâm; nhóm Đi / Chưa chắc / Không đi / **Chưa trả lời** (nút Nhắc = tin nhắn riêng, nút Gọi); **Chốt số**; gửi bảng số cho bếp / nhà hàng; sửa, huỷ lời mời.
  - Hiện ở: Hôm nay ("Lời mời cần trả lời"), Lịch, tin nhắn, thông báo, Hộp thư → Cần duyệt. Bỏ 2 sự kiện viết cứng; thông báo giỗ trỏ đúng lời mời của ngày giỗ đó.
- **Ngày âm lịch:** bộ chọn ngày có hai tab Dương lịch / Âm lịch, luôn hiện ngày tương ứng. Sự kiện chọn theo âm lịch có thể **lặp hằng năm theo âm lịch**; bật "Ngày giỗ" (cả ở Gia đình) thì mặc định âm lịch và lặp hằng năm. Ngày 30 rơi vào tháng thiếu thì lấy ngày 29. Form người đã mất trong Gia phả chọn ngày giỗ bằng bộ chọn này, bỏ giá trị điền sẵn.
- **Mã người:** thuốc, tiêm chủng, lịch thi, khuyến học lưu `memberIds` theo người được chọn; hồ sơ tìm theo mã, dữ liệu cũ mới dò theo tên. Thẻ người còn sống trong Gia phả có nút "Xem hồ sơ".

## DEC-033: Tên và logo "Gia Ký · Sổ tay gia đình"
- **Trạng thái:** Đã chốt (28/11/2026). Logo chủ dự án đưa lên `main`: `docs/logo-giaky-v2.svg` (biểu tượng sổ + ngòi bút), `docs/logo-giaky-wordmark-tagline.svg` (chữ "Gia Ký · Sổ tay gia đình").
- **Quyết định:**
  - Tên app trên máy và trong app: **Gia Ký** (thay "Family Hub" ở tên app, tin nhắn mời, chia sẻ, sao lưu, giới thiệu).
  - Icon app: biểu tượng sổ trên nền trắng (icon thích ứng Android + icon thường). Màn khởi động: nền trắng, biểu tượng ở giữa. Màn bắt đầu: logo màu trắng, nhỏ, đặt trong thẻ xanh lục phía trên câu "Gìn giữ nếp nhà…" (chủ dự án chọn kiểu B, nền xanh như cũ).
  - **Giữ màu chính xanh lục** của app (DEC-025); màu hồng đỏ – cam của logo chỉ dùng cho logo.
- **Cập nhật 29/11/2026:** tagline đổi thành **"Giữ nếp nhà · Nối dòng họ"** để nói tới cả gia đình lẫn dòng họ. Vẫn nằm trong khối chữ như cũ, chạy ngang trước đuôi chữ "ý"; chữ dựng từ font Google Sans Flex Bold (nghiêng nhẹ, viền cùng màu cho đậm). Icon và màn khởi động đổi sang nền gradient, biểu tượng trắng; màn mở app là logo dọc phóng to rồi thu về giữa.
- **Ghi chú kỹ thuật:** ảnh logo xuất từ SVG ra PNG (`assets/brand/`, `android/.../mipmap-*`, `drawable-*/splash_logo.png`); mã nội bộ (tên gói, kênh thông báo `family_hub_*`, tên lớp) giữ nguyên để không mất dữ liệu và cài đè được bản cũ.

## DEC-034: Khoá trước theo gói, chưa thu tiền
- **Trạng thái:** Đã chốt (07/12/2026).
- **Bối cảnh:**
  - App dùng cho gia đình chủ dự án là chính, chưa tính thu tiền.
  - Bản web công khai, project Firebase ở gói Blaze, nên người lạ tạo nhà hoặc tải ảnh nặng thì chủ dự án trả tiền.
- **Quyết định:**
  - Làm giai đoạn 1 của đặc tả gói (`docs/features/goi-ca-nhan-gia-dinh-dong-ho.md`) như một cái khoá: mọi nhà và họ mặc định ở mức miễn phí. Nhà và họ của chủ dự án được bật tay lên gói Gia đình hoặc Dòng họ. Chưa làm thanh toán.
  - Chỉnh mức miễn phí:
    - người dùng trong nhà 8;
    - Két 10 giấy tờ;
    - ảnh của nhà 500 MB;
    - sơ đồ họ hàng của nhà 4 đời;
    - gia phả của họ không giới hạn đời, tối đa 300 người;
    - người dùng trong họ 30;
    - ảnh của họ 1 GB;
    - Quỹ họ, Khuyến học, duyệt thành viên và ghép nhánh vẫn khoá.
  - Thêm giới hạn mỗi tài khoản: tạo tối đa 2 nhà và 1 họ.
  - Mọi con số để trong một tài liệu cấu hình trên Firestore, có kiểm tra ở máy chủ.
  - Chủ dự án tự đặt cảnh báo ngân sách Google Cloud ở 2, 5 và 10 USD mỗi tháng.
- **Thứ tự:** làm sau phần bố cục màn rộng. Chi tiết ở mục 14 của đặc tả gói.
- **Ghi chú kỹ thuật (09/12/2026, phần máy chủ):**
  - Thêm 2 số cấu hình mới không có trong đặc tả: dung lượng Két mỗi tài khoản **200 MB** (Két giờ theo tài khoản, không theo nhà) và gói Gia đình/Dòng họ bật tay dùng mức "không giới hạn" người.
  - Quản trị nhà/họ không còn tự thêm thành viên thẳng từ app; chỉ vào qua mã mời để Cloud Function đếm được.
  - Chưa chặn ở máy chủ: số đời sơ đồ nhà, duyệt thành viên, ghép nhánh (không tốn tiền, để app chặn).
  - Cách bật và chỉnh số: `docs/gioi-han-mien-phi.md`.

## DEC-035: Buộc cập nhật khi bản app quá cũ
- **Trạng thái:** Đề xuất (09/12/2026), chờ duyệt cùng PR.
- **Bối cảnh:** sắp lên Google Play. Khi máy chủ đổi cách lưu dữ liệu hoặc bản cũ có lỗi nặng, cần chặn bản cũ để không ghi hỏng dữ liệu. Tính năng phải có từ bản đầu tiên lên Play, vì bản không có nó thì không chặn được.
- **Quyết định:**
  - Số bản tối thiểu riêng cho Android và web ở Firestore `appConfig/version`, sửa ở trang quản trị (Cấu hình → Phiên bản app), có hiệu lực ngay.
  - Bản thấp hơn: chỉ hiện màn chặn. Android có nút mở trang app trên Google Play; web có nút tải lại trang.
  - Không đọc được thì không chặn (giống giới hạn miễn phí).
- **Phương án đã loại:**
  - Google Play In-App Updates: chỉ có trên Android bản tải từ Play, không có cho web, không có số tối thiểu do mình đặt; có thể thêm sau để cập nhật ngay trong app.
  - Firebase Remote Config: thêm một dịch vụ và thư viện nữa trong khi `appConfig` đã có sẵn, đã có luật và trang quản trị.
  - Nhắc cập nhật nhưng vẫn cho dùng: chưa làm, chưa cần.
- **Cách dùng:** `docs/buoc-cap-nhat.md`.

## DEC-036: Lịch giỗ theo nếp từng nhà, làm bản nhỏ
- **Trạng thái:** Đã chốt (11/12/2026), đặc tả đã duyệt.
- **Bối cảnh:** Gia Ký đang cho người mất tháng nhuận giỗ vào tháng nhuận những năm có nhuận đúng tháng ấy, trong khi phần lớn nguồn tìm hiểu nói giỗ hằng năm ở tháng chính. Nhiều vùng cúng trước một ngày (tiên thường) hoặc cả hai ngày. Chưa app nào cho mỗi nhà chọn nếp của mình. Tài liệu tìm hiểu: Claude Doc "Gia Ký: tìm hiểu lịch giỗ theo nếp từng nhà".
- **Quyết định:** người dùng chọn **làm bản nhỏ**:
  - Mặc định người mất tháng nhuận giỗ ở tháng chính.
  - Mỗi nhà, mỗi họ chọn: tháng chính hay tháng nhuận khi năm đó có; cúng đúng ngày, trước một ngày hay cả hai.
  - Ngày 30 tháng thiếu giữ cách lùi về 29, ghi rõ trên thẻ giỗ.
  - Người dùng nhắc (11/12/2026): giỗ làm đúng ngày hoặc trước, không ai làm sau ngày giỗ. Mọi cách tính và lựa chọn phải theo quy tắc này.
- **Phương án đã loại:**
  - Chỉ sửa tháng nhuận, không thêm cài đặt: không giúp các nhà cúng tiên thường.
  - Ngày 30 tháng thiếu thành mùng 1 tháng sau: giỗ không làm sau ngày mất.
- **Đặc tả:** `docs/features/lich-gio-theo-nep-nha.md`.

## DEC-037: SOS biết ai đã nhận
- **Trạng thái:** Đã chốt (11/12/2026), đặc tả đã duyệt.
- **Bối cảnh:** SOS báo cho cả nhà nhưng không ai biết ai đã lo; người gửi không biết có ai nhận chưa. Life360 và FallCall Lite không nói tới việc người nhà thấy ai đã nhận; có phàn nàn báo không tới đều. Tài liệu tìm hiểu: Claude Doc "Gia Ký: tìm hiểu 5 hướng nâng cấp còn lại (Đợt 5)".
- **Quyết định:** người dùng chọn làm theo đề xuất, **cách B**: nút "Tôi đang xử lý", cả nhà và người gửi thấy ai đã nhận; 3 phút chưa ai nhận thì máy người gửi gợi ý gọi người kế tiếp.
- **Phương án đã loại (để sau):** máy chủ tự nhắc lần hai (cách C); chia sẻ vị trí liên tục.
- **Đặc tả:** `docs/features/sos-biet-ai-da-nhan.md`.

## DEC-038: Gom nhắc buổi sáng thành một thông báo
- **Trạng thái:** Đã chốt (11/12/2026), đặc tả đã duyệt.
- **Bối cảnh:** nhắc 7:30 đang gửi một thông báo cho mỗi giỗ, mỗi hạn xe, tách theo nhà và họ. NNGroup khuyên gộp khi nhiều thông báo cùng lúc; Cozi gửi một bản tóm tắt mỗi sáng.
- **Quyết định:** người dùng chọn **cách B**: mỗi người một thông báo buổi sáng, gộp mọi nhà và họ; một việc thì giữ câu cũ.
- **Phương án đã loại (để sau):** chọn giờ nhận (cách C); thư tóm tắt tuần.
- **Đặc tả:** `docs/features/gom-nhac-trong-ngay.md`.

## DEC-039: Danh sách máy đăng nhập web
- **Trạng thái:** Đã chốt (11/12/2026), đặc tả đã duyệt.
- **Bối cảnh:** đăng nhập web bằng mã QR đã có, nhưng không xem được máy nào đang đăng nhập và chỉ đăng xuất được mọi phiên cùng lúc. Zalo và WhatsApp đều có danh sách thiết bị để đăng xuất từng máy.
- **Quyết định:** người dùng chọn **cách A**: danh sách máy web, đăng xuất từng máy (máy tự thoát khi dòng của nó bị xoá), bỏ không 30 ngày tự thoát.
- **Phương án đã loại (để sau):** chặn ở luật dữ liệu theo từng phiên (cách B, tăng lượt đọc); báo khi có máy mới (cách C).
- **Đặc tả:** `docs/features/may-dang-nhap-web.md`.

## DEC-040: Quỹ họ, ảnh tóm tắt để gửi nhóm
- **Trạng thái:** Đã chốt (11/12/2026), đặc tả đã duyệt.
- **Bối cảnh:** quỹ họ đã có mã VietQR điền sẵn, thủ quỹ xác nhận, bản PDF. Người lớn trong họ thường chỉ đọc nhóm Zalo. MoMo Quỹ Nhóm cho mọi người xem số dư nhưng giữ tiền trong ví; Gia Ký chỉ ghi sổ.
- **Quyết định:** người dùng chọn **làm bản nhỏ để thử, cách A**: ảnh tóm tắt một trang (tổng thu, chi, còn lại, số người đóng, 5 khoản chi lớn) để chia sẻ.
- **Phương án đã loại (để sau):** bảng theo từng nhà (cách C); trang web chỉ xem (cách B, rủi ro lộ liên kết).
- **Đặc tả:** `docs/features/quy-ho-anh-tom-tat.md`.

## DEC-041: Bật tiếng Anh, nhắc theo giờ nơi ở
- **Trạng thái:** Đã chốt (11/12/2026), đặc tả đã duyệt.
- **Bối cảnh:** tệp tiếng Anh đã dịch gần đủ nhưng app chỉ bật tiếng Việt; báo thức trên máy cố định giờ Việt Nam. Ngày âm phải tính theo giờ Việt Nam (lệch giờ làm lệch ngày đầu tháng).
- **Quyết định:** người dùng chọn **làm bản nhỏ để thử, cách B**: chọn ngôn ngữ trong Cài đặt (mặc định Tiếng Việt), nhắc trên máy theo giờ nơi ở, ngày giỗ và ngày âm vẫn theo Việt Nam kèm dòng giải thích giờ Việt Nam.
- **Phương án đã loại (để sau):** máy chủ gửi nhắc theo giờ từng người (cách C); mục Hôm nay theo ngày nơi ở.
- **Đặc tả:** `docs/features/tieng-anh-mui-gio.md`.

## DEC-042: Câu báo lỗi máy chủ theo ngôn ngữ app
- **Trạng thái:** Đã chốt (13/12/2026), gói A sau đợt kiểm tra toàn bộ.
- **Bối cảnh:** máy chủ trả câu báo lỗi tiếng Việt viết thẳng; app hiện nguyên câu đó, nên người dùng tiếng Anh vẫn thấy tiếng Việt.
- **Quyết định:** app gửi kèm `lang` khi gọi hàm; máy chủ lấy câu từ `messages.ts` theo `lang` (một hàm bọc chung `inUserLang`). Không gửi `lang` thì tiếng Việt, nên app cũ không đổi gì.
- **Phương án đã loại:** máy chủ chỉ gửi mã lỗi để app tự dịch (phải thêm hàng chục khoá vào app và đổi mọi chỗ bắt lỗi; câu vẫn phải giữ ở máy chủ cho app cũ); đọc ngôn ngữ từ hồ sơ máy (chậm thêm một lượt đọc, và máy web không có).

