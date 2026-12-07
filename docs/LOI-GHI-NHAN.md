# Ghi nhận lỗi

Danh sách lỗi người dùng gặp khi dùng thử. Mỗi lỗi ghi những mục sau:
- bản đang dùng, màn hình;
- người dùng thấy gì, nguyên nhân trong code, mức độ;
- hướng sửa, và đã giao cho ai.

Mức độ:
- **Nặng:** mất dữ liệu hoặc không dùng được.
- **Vừa:** dễ hiểu sai, dễ bấm nhầm.
- **Nhẹ:** chưa đẹp, chưa gọn.

---

## L-001: Thẻ "Tài khoản & đồng bộ" trộn lẫn tài khoản và nhà

- **Ngày:** 07/12/2026.
- **Bản:** APK v8 (b8adc41), điện thoại. Màn: Cài đặt, tab Ứng dụng, thẻ "Tài khoản & đồng bộ".
- **Mức độ:** Vừa.
- **Trạng thái:** Đã ghi, chưa giao.

**Người dùng thấy:**
- Bấm "Đăng xuất" thì cảm giác như rời nhà: máy bị xoá sạch, không còn thấy nhà nữa.
- Đăng nhập lại thì phải bấm nút "Đồng bộ sổ gia đình" mới vào lại nhà. Chữ "đồng bộ" không cho biết là "vào nhà".
- Nút "Xoá nhà" màu đỏ, to, nằm ngay giữa thẻ tài khoản, cạnh "Đăng xuất", nên gợi người ta bấm thử.

**Nguyên nhân** (`mobile/lib/features/settings/presentation/account_sync_section.dart`):
1. Cùng một thẻ ở tab **Ứng dụng** đang chứa ba loại việc khác nhau:
   - việc của **tài khoản**: tên, email, trạng thái đồng bộ, Đăng xuất;
   - việc của **nhà**: loại mã mời, Tạo mã mời, Rời nhà hoặc Xoá nhà (`_connected`, khoảng dòng 790–905);
   - việc **đưa dữ liệu trên máy lên máy chủ** ("Đồng bộ sổ này", "Đồng bộ sổ gia đình", dòng 544 và 703).

   Việc của nhà phải nằm ở tab **Không gian, mục Gia đình**.
2. "Xoá nhà" và "Rời nhà" dùng chung một nút; nút đổi chữ theo `isSoloAdminMemberList` (dòng 884). Khi chỉ còn một mình, nút "Rời nhà" biến thành "Xoá nhà" và nằm ngay chỗ người ta quen bấm.
3. `signOutWarning` (dòng 21) chỉ nói máy sẽ bị xoá. Nó không nói rõ **đăng xuất không phải rời nhà** và đăng nhập lại sẽ vào lại nhà như cũ.
4. Các nút đều mang chữ "Đồng bộ": "Đồng bộ sổ này" (đưa sổ trên máy lên), "Đồng bộ sổ gia đình" (vào lại nhà), "Đăng nhập để đồng bộ". Một chữ cho ba việc khác nhau.

**Hướng sửa:**
1. **Tab Ứng dụng, thẻ "Tài khoản"** chỉ còn:
   - tên và email;
   - trạng thái đồng bộ dạng chữ, đồng bộ tự chạy, không có nút;
   - Liên kết Google, nếu có;
   - nút **Đăng xuất**, viền xám bình thường, không đỏ.
   Hộp xác nhận đăng xuất ghi: "Đăng xuất không làm bạn rời nhà. Đăng nhập lại là vào lại nhà như cũ. Dữ liệu trên máy này sẽ được xoá để người khác dùng máy không xem được."
2. **Tab Không gian, mục Gia đình:**
   - **Mời người vào nhà:** chọn loại mã (Thành viên, Máy của ông bà) rồi tạo mã.
   - **Ở cuối trang, nhóm riêng "Rời hoặc xoá nhà"**, kiểu chữ, không phải nút to. Bấm vào mới mở sheet giải thích:
     - còn người khác thì là Rời nhà, kèm trao quyền;
     - chỉ còn một mình thì là Xoá nhà, phải gõ tên nhà.
   - Dòng họ ở mục Dòng họ (`clan_cloud_section.dart`) làm giống hệt.
3. **Sau khi đăng nhập**, nếu tài khoản đã thuộc một nhà trên máy chủ thì **tự vào nhà**, không cần bấm. Nếu vẫn cần nút thì gọi là "Vào nhà của bạn", không gọi là "Đồng bộ".
4. **Đổi chữ cho đúng việc:**
   - "Đồng bộ sổ này" thành "Đưa sổ trên máy lên tài khoản";
   - "Đăng nhập để đồng bộ" thành "Đăng nhập".
5. Màu đỏ viền chỉ dùng cho Xoá. Rời nhà và Đăng xuất dùng viền thường.

**Liên quan:** đợt 5 bố cục sẽ làm Cài đặt dạng 2 cột. Nên làm L-001 cùng lúc, hoặc ngay trước đợt 5, để không phải sửa Cài đặt hai lần.
