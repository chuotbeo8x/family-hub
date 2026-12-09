# Bảng thuật ngữ Gia Ký

**Đã duyệt 09/12/2026:** người dùng đồng ý toàn bộ đề xuất, kể cả 4 chỗ cần chốt. Chữ trong app đã sửa theo bảng (PR #7). Phần "Ngoại lệ" cuối file ghi các chỗ cố ý giữ nguyên.

Quét ngày 09/12/2026 trên `mobile/lib` và `firebase/functions/src`: 7.937 chỗ có chữ tiếng Việt, 5.359 câu khác nhau. Số "chỗ" bên dưới là số dòng code có từ đó (một câu lặp ở nhiều nơi tính nhiều lần), đủ để thấy từ nào đang chiếm ưu thế.

Đường dẫn `lib/...` là trong `mobile/lib`, `functions/...` là trong `firebase/functions/src`.

Bảng này nối tiếp bảng thuật ngữ đã chốt ngày 29/11 trong `docs/PATTERNS.md` (Cá nhân · Gia đình · Dòng họ, Gia phả, Quỹ họ, Két giấy tờ, Thành viên, Huỷ/Tuỳ...). Chỗ nào app đang làm trái bảng đó, mình ghi rõ.


---

## Cần bạn chốt trước

Bốn chỗ dưới đây là lựa chọn, không phải sửa lỗi. Các mục còn lại là đề xuất theo bảng đã chốt và quy chuẩn câu chữ, bạn chỉ cần xem qua.

1. **"Gia đình" hay "nhà"** (mục 1). Đề xuất: tên mục, tiêu đề dùng "Gia đình"; trong câu và trên nút dùng "nhà" (vào nhà, rời nhà, cả nhà). Nếu bạn muốn chỉ một từ thì phải đổi khoảng 260 chỗ "nhà".
2. **Tên quyền** (mục 3). Đề xuất gọn lại còn: Quản trị · Đồng quản trị · Phụ trách chi · Thành viên · Chỉ xem.
3. **"Nhà thờ họ" hay "từ đường"** (mục 16). Đề xuất "nhà thờ họ", dễ hiểu hơn với người trẻ.
4. **"Vào" hay "tham gia"** khi nhập mã (mục 7). Đề xuất "vào" (vào nhà, vào họ), đang dùng nhiều nhất và ngắn.

---

## Phần 1. Các nhóm từ đang lệch

### 1. Nhóm dùng chung: nhà / gia đình

| Từ đang dùng | Số chỗ | Ví dụ |
|---|---|---|
| nhà | 263 | `lib/features/settings/presentation/space_leave_dialogs.dart:197` "Rời nhà?"; `lib/admin/admin_app.dart:49` "Nhà" |
| gia đình | 100 | `lib/features/vault/presentation/vault_screen.dart:506` "Gia đình" |
| cả nhà | 24 | |
| sổ tay gia đình | 2 | `lib/main.dart:1309` |
| mã gia đình | 2 | `lib/core/cloud/space_membership_client.dart:284` "Mã gia đình không hợp lệ." |
| hộ, chủ hộ | 35 / 7 | `lib/features/genealogy/data/genealogy_state.dart:656` "Tôi (Chủ hộ)" |

- **Đề xuất:** "Gia đình" là tên nhóm (tiêu đề, tab, tên mục). Trong câu và nút dùng "nhà": "vào nhà", "rời nhà", "cả nhà", "Nhà Lan". Coi là một khái niệm, hai cách viết theo vị trí.
- "Mã gia đình" đổi thành "mã mời" (mục 7).
- "Chủ hộ" trên gia phả đổi thành "Bạn" (chỉ người đang xem). "Hộ" giữ cho nghĩa hộ gia đình khi đóng quỹ ("Số hộ").
- **Tiếng Anh:** Family (tên nhóm), home (trong câu: "Leave family").

### 2. Dòng họ / họ

| Từ đang dùng | Số chỗ | Ví dụ |
|---|---|---|
| dòng họ | 141 | `lib/main.dart:1074` "Dòng họ" |
| họ (trong câu) | nhiều | `lib/features/settings/presentation/clan_cloud_section.dart:157` "Vào họ" |
| họ hàng | 12 | `lib/features/genealogy/presentation/genealogy_dual_view.dart:1692` "Nhánh họ hàng" |
| gia tộc | 2 | `lib/core/state/app_state.dart:2244` "Hội đồng Gia tộc Chi 1 & Chi 2" |

- **Đề xuất:** "Dòng họ" cho tên nhóm và tiêu đề; "họ" trong câu ngắn và từ ghép (vào họ, rời họ, quỹ họ, nhà thờ họ). "Họ hàng" chỉ dùng cho nghĩa bà con nói chung, không dùng làm tên nhóm. "Gia tộc" chỉ giữ trong chức danh "Hội đồng gia tộc".
- **Tiếng Anh:** Clan.

### 3. Quyền trong nhóm

| Từ đang dùng | Số chỗ | Ví dụ |
|---|---|---|
| quản trị | 100 | `lib/features/settings/presentation/space_leave_dialogs.dart:42` "Quản trị" |
| quản trị viên | 30 | `lib/features/vault/presentation/vault_screen.dart:1698` "Chỉ quản trị viên mở được Két giấy tờ." |
| quản trị viên số | 6 | `lib/features/settings/presentation/space_leave_dialogs.dart:35` |
| quản lý / người quản lý | 24 | `lib/features/settings/presentation/space_leave_dialogs.dart:248` "Chọn người quản lý nhà thay bạn" |
| đồng quản trị | 3 | `lib/features/settings/presentation/space_leave_dialogs.dart:43` |
| biên tập viên chi | 4 | `lib/core/cloud/cloud_clan_service.dart:291` |
| người quản lý app | 2 | `functions/limits.ts:161` |

- **Đề xuất tên quyền** (mỗi mã quyền một tên, dùng cho cả nhà và họ):

  | Mã trong code | Tên hiển thị | Tiếng Anh |
  |---|---|---|
  | admin | Quản trị | Admin |
  | manager (nhà) | Đồng quản trị | Co-admin |
  | manager (họ) | Phụ trách chi | Branch editor |
  | member | Thành viên | Member |
  | viewer | Chỉ xem | Viewer |

- Bỏ "quản trị viên", "quản trị viên số", "người quản lý nhà/họ": thay bằng "quản trị" ("Chỉ quản trị mở được Két giấy tờ.").
- "Quản lý" chỉ dùng làm động từ thường ("quản lý thu chi"), không làm tên quyền.
- Trưởng họ, Trưởng chi, Hội đồng gia tộc là **chức danh truyền thống**, không phải quyền trong app (đã ghi ở DEC-002). Giữ nguyên, không trộn với "Quản trị".
- Người vận hành Gia Ký: trong app gọi "đội Gia Ký" thay "người quản lý app"; "Quản trị hệ thống" chỉ dùng trong trang quản trị riêng.

### 4. Người trong nhóm

| Từ đang dùng | Số chỗ | Ví dụ |
|---|---|---|
| thành viên | 94 | `lib/admin/admin_app.dart:1548` "Chưa có thành viên." |
| người thân | 38 | `lib/features/genealogy/presentation/genealogy_dual_view.dart:1803` "Tìm tên người thân..." |
| người nhà | 11 | `lib/features/onboarding/presentation/sign_in_screen.dart:127` "Nhập mã 6 ký tự người nhà gửi cho bạn." |
| người dùng | 2 | `lib/features/senior/presentation/sos_auto_call_tile.dart:80`; `functions/limits.ts:161` |
| tài khoản | 94 | khái niệm khác: tài khoản đăng nhập |

- **Đề xuất:** giữ đúng bảng 29/11: "Thành viên" cho người trong nhà/họ. "Người thân" chỉ trong câu tình cảm hoặc nói về người ngoài app ("Cho người thân mở két khi khẩn cấp"). "Người nhà" đổi thành "người thân" (đều là câu tình cảm). "Người dùng" đổi thành "thành viên" hoặc "bạn".
- "Tài khoản" giữ, là tài khoản đăng nhập (Google...).
- **Tiếng Anh:** Member · relative · account.

### 5. Xoá / bỏ / gỡ, và cách bỏ dấu

| Từ đang dùng | Số chỗ | Ví dụ |
|---|---|---|
| xoá | 142 | |
| xóa | 22 | `lib/features/vault/presentation/vault_screen.dart:833` "Xóa vĩnh viễn" |
| bỏ | 35 | `lib/features/genealogy/presentation/genealogy_dual_view.dart:183` "Bỏ liên kết" |
| gỡ | 2 | |

- **Đề xuất:** "Xoá" khi dữ liệu mất đi. "Bỏ" khi chỉ gỡ một liên kết hay một dấu, dữ liệu còn nguyên (Bỏ liên kết, Bỏ đánh dấu, Bỏ ảnh). "Gỡ" đổi thành "Bỏ".
- **Bỏ dấu theo bảng 29/11** (dấu trên chữ cái thứ hai), hiện còn lệch:
  - Xóa 22 → Xoá; Khóa 12 → Khoá; hóa 24 → hoá (hoá đơn, số hoá); khỏe 16 → khoẻ; Ủy 11 → Uỷ.
  - Huỷ, Tuỳ, thuỷ đã đúng hết.
- **Tiếng Anh:** Delete · Remove.

### 6. Lưu / Xong / Cập nhật / Sửa

| Từ đang dùng | Số chỗ | Ví dụ |
|---|---|---|
| lưu | 89 | |
| xong | 59 | `lib/admin/admin_app.dart:1815` "Đã xong" |
| cập nhật | 11 | `lib/features/vault/presentation/vault_screen.dart:972` nút "Cập nhật" |
| sửa | 151 | |
| chỉnh sửa | 8 | `lib/features/genealogy/presentation/genealogy_dual_view.dart:1369` "Chỉnh sửa hồ sơ phả hệ" |
| đổi | 45 | |

- **Đề xuất:**
  - Nút lưu form: "Lưu". Báo sau đó: "Đã lưu".
  - "Xong": chỉ cho bước cuối không có gì để lưu (đóng hướng dẫn, kết thúc chuỗi bước).
  - "Cập nhật" không dùng làm nút; dùng "Lưu" hoặc động từ cụ thể ("Đổi mật khẩu").
  - "Chỉnh sửa" đổi thành "Sửa". "Đổi" dùng khi thay một lựa chọn (đổi gói, đổi mật khẩu).
- **Tiếng Anh:** Save · Done · Edit · Change.

### 7. Mời và vào nhóm

| Từ đang dùng | Số chỗ | Ví dụ |
|---|---|---|
| mã mời | 55 | `lib/main.dart:1102` "Nhập mã mời" |
| mã gia đình | 2 | `lib/core/cloud/space_membership_client.dart:284` |
| mã 6 ký tự | vài chỗ | `lib/features/onboarding/presentation/onboarding_screen.dart:906` |
| lời mời | 25 | khái niệm khác: mời đi dự sự kiện |
| vào nhà / vào họ | 19 / 6 | `lib/features/settings/presentation/account_sync_section.dart:244` "Vào nhà bằng mã" |
| tham gia | 13 | `lib/features/hub/presentation/clan_start.dart:44` "Bạn chưa tham gia dòng họ nào." |
| gia nhập | 3 | `lib/core/state/app_state.dart:7236` "Đã gia nhập ..." |

- **Đề xuất:** "Mã mời" là tên duy nhất của mã vào nhà/họ. "Lời mời" chỉ dành cho mời dự sự kiện. Động từ: "vào" (vào nhà, vào họ, "Đã vào nhà"); "tham gia", "gia nhập" đổi thành "vào".
- Lưu ý: "Mã 6 số" (bảng 29/11) là mã đăng nhập qua số điện thoại, khác với mã mời. Mã mời đang ghi "mã 6 ký tự"; giữ "mã mời" làm tên, "6 ký tự" chỉ là mô tả.
- **Tiếng Anh:** invite code · invitation · Join.

### 8. Đăng nhập / vào / thoát

- Đang dùng: đăng nhập 64, đăng xuất 20, thoát 9.
- **Đề xuất:** "Đăng nhập", "Đăng xuất". "Thoát" chỉ giữ cho "Thoát dùng thử" (`lib/main.dart:1673`). Không dùng "vào" cho đăng nhập ("vào" để dành cho vào nhà/họ ở mục 7).
- **Tiếng Anh:** Sign in · Sign out · Exit demo.

### 9. Két

| Từ đang dùng | Số chỗ | Ví dụ |
|---|---|---|
| két | 155 | |
| Két giấy tờ / két giấy tờ | 32 | `lib/features/vault/presentation/vault_screen.dart:208` "Mở khóa két giấy tờ" (viết thường, sai bảng) |
| két sắt | 2 | `lib/core/state/inbox_models.dart:55` "An toàn & Két sắt" |

- **Đề xuất:** "Két giấy tờ" (viết hoa chữ K, như tên mục) khi gọi đầy đủ; "Két" khi đã rõ ngữ cảnh. "An toàn & Két sắt" đổi thành "An toàn & Két giấy tờ". "Két sắt" trong dữ liệu mẫu (két thật trong nhà) giữ.
- **Tiếng Anh:** Document vault · Vault.

### 10. Nhắc

- Đang dùng: nhắc 75, nhắc nhở 3 (`lib/features/settings/presentation/settings_screen.dart:620` "Thông báo & Nhắc nhở"), nhắc việc 1.
- **Đề xuất:** "Nhắc" cho cả động từ và tên ("Thông báo & nhắc", "Tạo nhắc"). Bỏ "nhắc nhở".
- **Tiếng Anh:** Reminder.

### 11. Đóng (một từ, ba nghĩa)

- "Đóng" đang dùng 126 chỗ với ba nghĩa: đóng cửa sổ (`lib/features/kitchen/presentation/kitchen_screens.dart:401`), đóng tiền / đóng góp (`lib/features/clan_fund/presentation/clan_fund_screen.dart:304`), đóng sổ quỹ (`:199`).
- **Đề xuất:** giữ cả ba vì tiếng Việt quen dùng vậy. Khi làm bản tiếng Anh phải tách thành ba chữ riêng: Close · Pay / Contribute · Close the book.

### 12. Thêm / Tạo

- Đang dùng: thêm 182, tạo 67, "khởi tạo" 7 (`lib/features/hub/presentation/clan_start.dart:69` "Khởi tạo dòng họ mới").
- **Đề xuất:** "Thêm" khi thêm một mục vào danh sách. "Tạo" khi lập cái mới hẳn (tạo nhà, tạo dòng họ, tạo mã mời). "Khởi tạo" là từ cấm, đổi thành "Tạo".
- **Tiếng Anh:** Add · Create.

### 13. Xưng hô của app

- Đang dùng: bạn 82, tôi 14, mình 32.
- **Đề xuất:** app nói với người dùng luôn xưng "bạn". Nút do người dùng tự nói thì dùng "Tôi" ("Tôi đã chuyển khoản", "Tôi có mã mời"). "Mình" chỉ trong nghĩa "của bạn" thân mật ("họ mình", "một mình"), không dùng để app tự xưng.
- **Tiếng Anh:** you · I.

### 14. Gia phả

- Đang dùng: gia phả 70, cây gia phả 10, phả hệ 1 (`lib/features/genealogy/presentation/genealogy_dual_view.dart:1369` "Chỉnh sửa hồ sơ phả hệ"), sơ đồ 2.
- **Đề xuất:** theo bảng 29/11: "Gia phả" (sổ), "cây gia phả" (sơ đồ). Đổi câu ví dụ thành "Sửa hồ sơ trên gia phả".
- **Tiếng Anh:** Family tree record · family tree.

### 15. Người đã mất

- Đang dùng: đã khuất 5, đã mất 7 (`lib/features/genealogy/presentation/tomb_journey_screen.dart:90`), mất 26 (nhiều chỗ nghĩa khác: mất mạng, mất dữ liệu).
- **Đề xuất:** "Đã khuất" cho trạng thái người trên gia phả (trang trọng hơn). "Đã mất" đổi thành "đã khuất".
- **Tiếng Anh:** Deceased.

### 16. Nhà thờ họ / từ đường

- Đang dùng: từ đường 19 (`lib/features/clan_fund/presentation/clan_fund_screen.dart:133`), nhà thờ họ 8 (`lib/features/hub/presentation/clan_start.dart:234`), có chỗ viết "Nhà thờ Họ".
- **Đề xuất:** "nhà thờ họ" (viết thường giữa câu), dễ hiểu với mọi lứa tuổi. "Đất từ đường" trong giấy tờ có thể giữ vì là tên loại giấy tờ quen dùng.
- **Tiếng Anh:** ancestral hall.

### 17. Quỹ

- Đang dùng: quỹ họ 8, quỹ dòng họ 4 (`lib/features/finances/presentation/finances_screen.dart:256`, `:1326` "QUỸ DÒNG HỌ").
- **Đề xuất:** đúng bảng 29/11: "Quỹ họ" (của dòng họ), "Quỹ chung" (của nhà). Đổi "Quỹ dòng họ" thành "Quỹ họ", bỏ viết hoa toàn bộ.
- **Tiếng Anh:** Clan fund · Family fund.

### 18. Chi / nhánh

- Đang dùng: "chi" (Chi 1, Trưởng chi) và "nhánh" 19 (`lib/features/genealogy/presentation/genealogy_dual_view.dart:203` "Mở hết các nhánh", `:211` "Ghép nhánh vào cây").
- **Đề xuất:** giữ hai từ cho hai nghĩa. "Chi" là đơn vị trong dòng họ (Chi 1, Trưởng chi, Phụ trách chi). "Nhánh" là một phần của cây gia phả trên màn hình (mở nhánh, ghép nhánh). "Nhánh họ hàng" (`:1692`) đổi thành "Bên nội / bên ngoại" cho rõ.
- **Tiếng Anh:** branch (chi) · subtree / part of the tree (nhánh).

### 19. Âm lịch

- Đang dùng: âm lịch 31, ngày âm 13, dương lịch 13, lịch âm 2, ngày dương 1.
- **Đề xuất:** "âm lịch", "dương lịch" trong nhãn và câu. "Ngày âm" giữ cho nút, chip ngắn ("Theo ngày âm"). Bỏ "lịch âm", "ngày dương".
- **Tiếng Anh:** lunar calendar · solar calendar · lunar date.

### 20. Từ cấm còn sót (theo quy chuẩn câu chữ)

| Từ | Số chỗ | Ví dụ | Đề xuất |
|---|---|---|---|
| máy chủ | 43 | `lib/admin/admin_api.dart:55` "Máy chủ báo lỗi. Thử lại sau." | "Có lỗi xảy ra. Bạn thử lại sau ít phút nhé." |
| đồng bộ | 42 | `lib/features/vault/presentation/vault_sync_sheets.dart:78` "Đã đồng bộ Két giấy tờ." | "Đã cập nhật Két giấy tờ trên các máy." |
| phiên | 11 | "hết phiên" | "Bạn cần đăng nhập lại." |
| khởi tạo | 7 | `lib/main.dart:1075` | "tạo" |
| xác thực | 6 | `lib/features/vault/presentation/vault_screen.dart:1768` "Cần xác thực PIN để cài đặt" | "Nhập mã PIN để đổi cài đặt" |
| cấu hình | 4 | `lib/admin/admin_app.dart:149` | trong app: "cài đặt" |
| deploy | 2 | `lib/admin/admin_api.dart:54` | |
| thông minh | 1 | `lib/core/state/app_state.dart:3406` (dữ liệu mẫu "Khóa Cửa Thông Minh") | giữ, là tên đồ vật |

- Trang quản trị hệ thống chỉ người vận hành dùng, nên được giữ từ kỹ thuật (máy chủ, deploy, cấu hình). Đề xuất chỉ sửa các từ này ở app chính và ở câu báo lỗi Functions gửi về app.

---

## Phần 2. Khái niệm không dịch thẳng sang tiếng Anh được

Cách xử lý khi làm bản tiếng Anh (việc "để sau" trong giao việc):

| Khái niệm | Vì sao khó | Cách xử lý |
|---|---|---|
| **Xưng hô** (bác, chú, cậu, cô, dì, thím, mợ, dượng, anh họ, cháu nội, cháu ngoại...) | Tiếng Anh gộp nhiều từ thành một: bác/chú/cậu/dượng đều là uncle; cháu nội/ngoại đều là grandchild. Tiếng Việt phân biệt bên nội/ngoại, lớn/nhỏ hơn bố mẹ. | Logic tính quan hệ đã nằm ở `lib/core/utils/kinship_resolver.dart` (và đoạn `app_state.dart:9586`). Bản tiếng Anh phải để hàm này trả về **mã quan hệ** (ví dụ `father_elder_brother`, `mother_younger_sister`) rồi mỗi ngôn ngữ tự đặt chữ. Tiếng Anh gộp mã: uncle (paternal) / aunt (maternal)... Không dịch bằng cách thay chữ. |
| **Giỗ** | Không có từ tương đương. | death anniversary. Giỗ Tổ: ancestral memorial day. |
| **Âm lịch** | Ngày âm phải đổi ra dương mỗi năm. | lunar calendar; luôn hiện kèm ngày dương lịch tương ứng. |
| **Đời** | Đời thứ mấy tính từ cụ tổ. | generation (Gen. 5). |
| **Chi** | Đơn vị của dòng họ. | branch (Branch 1). |
| **Trưởng họ / Trưởng chi** | Chức danh truyền thống, không phải quyền. | clan head / branch head; giữ là chức danh, tách khỏi "Admin". |
| **Nhà thờ họ** | | ancestral hall. |
| **Tảo mộ** | Lệ đi sửa sang mộ, thường dịp Thanh minh. | grave visit (Thanh Minh). |
| **Khuyến học** | Quỹ khen thưởng con cháu học giỏi. | education fund / study awards. |
| **Quỹ họ** | | clan fund. |
| **Văn khấn** | Bài khấn đọc khi cúng. | prayer text; nội dung bài khấn **không dịch**, giữ nguyên tiếng Việt, chỉ dịch tiêu đề. |
| **Tết, Rằm, tiết khí, Tử vi** | Tên riêng văn hoá. | Giữ tên Việt, thêm giải thích ngắn: Tết (Lunar New Year). |

---

## Ngoại lệ: cố ý giữ nguyên khi sửa (09/12/2026)

- **Chữ là dữ liệu đã lưu**, đổi sẽ làm dữ liệu cũ của người dùng lệch: danh mục thu chi "Hóa đơn", "Tu sửa từ đường"; loại việc "Từ đường"; vai trò "Người khởi tạo" lưu trong hồ sơ thành viên; từ khoá "chủ hộ" dùng để đoán quan hệ. Muốn đổi phải có bước chuyển dữ liệu cũ.
- **Tên riêng:** Thanh Hóa, Khánh Hòa, Hòa Bình, tên sao và mệnh trong Tử vi (Hỏa), "tên húy".
- **Giấy tờ "Đất từ đường"**: tên loại giấy tờ quen dùng.
- **Trang quản trị hệ thống**: giữ từ kỹ thuật (máy chủ, deploy, cấu hình) và nhãn "Nhà".
- **Lỗi nội bộ** người dùng gần như không thấy (lỗi chế độ dùng thử, lỗi mã hoá Két, ghi log): còn chữ "server", "đồng bộ", "xác thực".
- **Dữ liệu mẫu** (demo): giữ nguyên nội dung, chỉ sửa cách bỏ dấu.
- **"Đồng bộ Két"** đổi thành "lưu Két lên tài khoản"; trạng thái "đồng bộ" đổi thành "cập nhật"; "trên máy chủ" đổi thành "trên mạng".
