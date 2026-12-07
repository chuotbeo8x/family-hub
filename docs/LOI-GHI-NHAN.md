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

---

## L-002: Đăng xuất rồi đăng nhập lại thì app lại hỏi vị trí

- **Ngày:** 07/12/2026.
- **Bản:** APK v8 (b8adc41), điện thoại. Màn: Hôm nay, ngay sau khi đăng nhập lại.
- **Mức độ:** Vừa. Không hỏng gì, nhưng phiền và làm người dùng mất tin tưởng ("sao xin suốt ngày").
- **Trạng thái:** Đã ghi, chưa giao.

**Người dùng thấy:** lần nào thoát ra rồi vào lại tài khoản, màn Hôm nay cũng hiện lại sheet "Thời tiết nơi bạn đang ở" để xin quyền vị trí. Máy đã cho phép từ trước rồi mà vẫn hỏi.

**Nguyên nhân:**
- Đăng xuất gọi `clearAllAccountData()`, hàm này gọi tiếp `_clearToEmptyState()` (`mobile/lib/core/state/app_state.dart`). Trong đó có dòng `_appSettings = const AppSettings()`, nên `locationConsent` quay về `'ask'`.
- Màn Hôm nay (`_maybeAskLocation` trong `today_screen.dart`) thấy `shouldAskLocation` đúng thì hiện lại sheet. Nó không kiểm tra xem hệ điều hành đã cho quyền chưa.
- Gốc rễ: những cài đặt thuộc về **chiếc máy** đang bị xoá chung với dữ liệu của **tài khoản**. Đó là quyền vị trí, giao diện sáng hay tối, cỡ chữ, mùa lễ. Riêng quyền vị trí là do hệ điều hành giữ, app không nên tự quên.

**Hướng sửa:**
1. **Tách cài đặt của máy khỏi cài đặt của tài khoản:**
   - Lưu ở khoá riêng, không bị xoá khi đăng xuất: lựa chọn vị trí, giao diện sáng/tối/tự động, cỡ chữ, mùa lễ.
   - Vẫn xoá khi đăng xuất: các cài đặt gắn với người như hồ sơ, không gian mở khi vào app, chế độ riêng tư.
2. **Trước khi hiện sheet xin vị trí, hỏi hệ điều hành trước** (`Geolocator.checkPermission`):
   - Máy đã cho quyền (đang dùng app hoặc luôn luôn): tự đặt `locationConsent = 'on'`, không hỏi.
   - Máy đã từ chối hẳn (`deniedForever`): đặt `'off'`, không hỏi. Ai muốn bật thì vào Cài đặt.
   - Chỉ hiện sheet khi hệ điều hành chưa hỏi lần nào.
3. **Rà quyền thông báo** (`requestNotificationPermissionAfterCloudJoin`, `push_token_service`) xem có bị hỏi lại sau khi đăng nhập không. Nếu máy đã cho quyền thì chỉ đăng ký lại mã máy, không hỏi.
4. **Test:**
   - đăng xuất rồi đăng nhập lại với quyền vị trí đã cấp: không hiện sheet;
   - giao diện tối và cỡ chữ lớn vẫn giữ sau khi đăng xuất;
   - hồ sơ người dùng vẫn bị xoá.

**Liên quan:** cùng chỗ với L-001 (đăng xuất). Nên làm chung một đợt sửa.
