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
- **Trạng thái:** Đã sửa (lượt 2, nhánh claude/wonderful-sagan-es6zcz). Thẻ chỉ còn tài khoản; mời người chuyển sang Không gian > Gia đình; rời/xoá nhà và dòng họ là dòng chữ xám ở cuối trang Không gian, mở trang riêng. Phần tự vào nhà sau khi đăng nhập ở màn chào để cùng L-006.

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
1. **Thẻ "Tài khoản" chỉ đặt ở tab Cá nhân** (xem L-004), và chỉ còn:
   - tên và email;
   - trạng thái đồng bộ dạng chữ, đồng bộ tự chạy, không có nút;
   - Liên kết Google, nếu có;
   - nút **Đăng xuất**, viền xám bình thường, không đỏ.
   Hộp xác nhận đăng xuất ghi: "Đăng xuất không làm bạn rời nhà. Đăng nhập lại là vào lại nhà như cũ. Dữ liệu trên máy này sẽ được xoá để người khác dùng máy không xem được."
2. **Tab Không gian, mục Gia đình:**
   - **Mời người vào nhà:** chọn loại mã (Thành viên, Máy của ông bà) rồi tạo mã.
   - **Rời nhà và Xoá nhà giấu sâu, không nổi bật** (người dùng chốt 07/12/2026):
     - Không có nút nào trên trang. Ở cuối trang chỉ có một dòng chữ nhỏ màu xám "Rời hoặc xoá nhà", không viền, không màu đỏ, không biểu tượng thùng rác.
     - Bấm dòng đó mới mở một trang riêng "Rời hoặc xoá nhà". Trang này giải thích hậu quả bằng chữ đơn giản, rồi mới có nút:
       - "Rời nhà" (viền thường), còn người khác thì phải trao quyền trước;
       - "Xoá nhà" (viền đỏ, ở dưới cùng). Chỉ hiện khi chỉ còn một mình, hoặc với quản trị khi nhà đã không còn ai khác. Phải gõ đúng tên nhà mới bấm được.
     - Không đặt Rời hoặc Xoá ở thẻ tài khoản, ở thanh bên màn rộng, ở menu "⋮" của màn chính, hay ở bất kỳ chỗ nào người ta hay bấm.
   - Dòng họ ở mục Dòng họ (`clan_cloud_section.dart`) làm giống hệt: dòng chữ "Rời hoặc xoá họ", trang riêng, gõ tên họ.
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
- **Trạng thái:** Đã sửa (lượt 2). Cài đặt của máy lưu riêng, đăng xuất không xoá; máy đã cho phép vị trí thì không hỏi lại. Quyền thông báo vốn đã kiểm tra trước khi hỏi.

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

---

## L-003: Đăng nhập Google mà không lấy ảnh đại diện; hai nút chọn ảnh to và thô

- **Ngày:** 07/12/2026.
- **Bản:** APK v8 (b8adc41), điện thoại. Màn: Cài đặt, tab Cá nhân, sửa hồ sơ, phần "Ảnh đại diện".
- **Mức độ:** Nhẹ, nhưng là chỗ người dùng thấy ngay khi vào hồ sơ.
- **Trạng thái:** Đã sửa (lượt 2). Lấy ảnh Google một lần khi chưa có ảnh; bấm vào ảnh để mở sheet chọn nguồn, dùng chung ở 3 chỗ.

**Người dùng thấy:**
- Đã đăng nhập bằng Google nhưng hồ sơ vẫn hiện chữ cái đầu tên, không có ảnh Google.
- Cạnh ảnh có 2 nút viền to "Chụp ảnh" và "Chọn ảnh". Khi đã có ảnh thì thêm nút "Xoá ảnh", nên dễ xuống dòng, nhìn nặng nề.

**Nguyên nhân:**
- `AuthUser` (`mobile/lib/core/auth/auth_service.dart`) chỉ có uid, email, displayName, providers. Ảnh Google (`photoURL` của Firebase) bị bỏ qua từ đầu.
- Sửa hồ sơ (`settings_screen.dart`, khoảng dòng 2220–2300) dùng `Wrap` chứa 2–3 `OutlinedButton`. Ở khoảng dòng 3170–3195 có một chỗ nữa làm giống vậy (nút "Chụp", "Chọn ảnh").
- Trong khi đó, hồ sơ thành viên (`member_profile_screen.dart`, `_pickAvatar`) đã làm đúng cách gọn: một nút mở sheet "Chụp ảnh", "Chọn từ thư viện". Hai chỗ trong Cài đặt chưa dùng lại cách này.

**Hướng sửa:**
1. **Lấy ảnh Google:**
   - thêm `photoUrl` vào `AuthUser`, lấy từ `User.photoURL` của Firebase;
   - lần đầu đăng nhập hoặc tạo hồ sơ, nếu chưa có ảnh đại diện thì tải ảnh Google về (cỡ khoảng 400px), nén như ảnh đại diện thường, rồi đưa lên Storage như mọi ảnh đại diện khác. Như vậy người trong nhà đều thấy, và ảnh không phụ thuộc link Google bị đổi;
   - **không ghi đè** ảnh người dùng đã tự chọn;
   - lỗi mạng thì bỏ qua lặng lẽ, giữ chữ cái đầu.
2. **Một kiểu chọn ảnh cho cả app:**
   - bấm vào ảnh đại diện (có huy hiệu máy ảnh nhỏ ở góc) thì mở `showHubActionSheet` với các mục:
     - "Chụp ảnh";
     - "Chọn từ thư viện";
     - "Dùng ảnh tài khoản Google" (chỉ hiện khi có ảnh Google);
     - "Xoá ảnh" (chữ đỏ, chỉ hiện khi đang có ảnh);
   - bỏ hàng nút to.
   - Tách thành một hàm dùng chung, gợi ý tên `pickAvatarSource(...)`, rồi dùng cho cả hồ sơ trong Cài đặt (hai chỗ), hồ sơ thành viên và bước hồ sơ lúc bắt đầu.
3. Giữ quy tắc cũ: người ở chế độ người cao tuổi không đổi được ảnh đại diện (`canEditAvatar`).
4. **Test:**
   - đăng nhập Google có ảnh: hồ sơ tự có ảnh;
   - đã có ảnh tự chọn: đăng nhập lại không bị đổi;
   - sheet có đủ các mục đúng điều kiện.

**Liên quan:** chạm Cài đặt giống L-001, nên làm chung một đợt.

---

## L-004: Khối "Tài khoản & đồng bộ" hiện lặp ở cả tab Ứng dụng và tab Cá nhân

- **Ngày:** 07/12/2026.
- **Bản:** APK v8 (b8adc41), điện thoại. Màn: Cài đặt.
- **Mức độ:** Nhẹ. Rối mắt, và người dùng không biết nên sửa ở chỗ nào.
- **Trạng thái:** Đã sửa (lượt 2). Chỉ còn ở tab Cá nhân.

**Người dùng thấy:** tab Ứng dụng và tab Cá nhân đều có nguyên khối "Tài khoản & đồng bộ" giống hệt nhau, kèm cả mã mời, Xoá nhà, Đăng xuất.

**Nguyên nhân:** `settings_screen.dart` gắn `const AccountSyncSection()` hai lần: trong `_buildAppSettingsTab` (khoảng dòng 234) và trong `_buildPersonalSettingsTab` (khoảng dòng 1020).

**Hướng sửa:**
- Tài khoản là chuyện của **người**, nên chỉ để ở **tab Cá nhân**, ngay dưới thẻ hồ sơ.
- Bỏ khỏi tab Ứng dụng. Tab Ứng dụng chỉ còn cài đặt của **máy**: giao diện, cỡ chữ, mùa lễ, thông báo, vị trí. Cách chia này khớp với L-002 (cài đặt của máy giữ lại khi đăng xuất).
- Phần nhà (mã mời, Rời hoặc Xoá nhà) chuyển sang tab Không gian như L-001.
- Test: mỗi tab chỉ có đúng một chỗ hiện tên và email tài khoản.

**Liên quan:** L-001, L-002, L-003. Cả bốn lỗi cùng sắp xếp lại Cài đặt, nên làm một đợt, trước hoặc cùng đợt 5 bố cục (Cài đặt 2 cột).

---

## L-005: Màn Hôm nay gọi ngày lễ và tiết khí của hệ thống là "việc"

- **Ngày:** 07/12/2026.
- **Bản:** APK v8 (b8adc41), điện thoại. Màn: Hôm nay, thẻ "Lịch hôm nay" và "7 ngày tới".
- **Mức độ:** Nhẹ. Gây hiểu sai, người dùng tưởng mình còn việc phải làm.
- **Trạng thái:** Đã sửa (lượt 2). Không đếm ngày lễ; gọi đúng tên việc, sự kiện, ngày giỗ; "7 ngày tới". Thông báo đẩy hằng ngày và Hộp thư không dùng cách đếm này nên không phải sửa.

**Người dùng thấy:**
- Hôm nay không có gì, nhưng thẻ báo "Hôm nay trống lịch. Tuần này còn 2 việc."
- Thật ra 2 "việc" đó là ngày lễ hoặc tiết khí do lịch tự thêm vào (ví dụ "Tiết Đại Tuyết"), không phải việc ai phải làm.

**Nguyên nhân** (`mobile/lib/features/today/presentation/today_screen.dart`):
- Câu ở khoảng dòng 1793: `'Hôm nay trống lịch. Tuần này còn ${upcomingSchedule.length} việc.'`.
- `upcomingSchedule = state.upcomingUnifiedItems(days: 7, ...)` lấy **mọi loại** mục lịch. Trong đó có `CalendarSourceType.holiday` (lễ và tiết khí) và `anniversary` (giỗ). Tất cả bị đếm chung và gọi là "việc".
- Tiêu đề "7 ngày tới (22)" cũng đếm cả lễ và tiết khí, nên con số phồng lên.
- Chữ "Tuần này" lại không khớp với "7 ngày tới".

**Hướng sửa:**
1. **Gọi đúng tên theo loại:**
   - "việc" chỉ dùng cho công việc (`task`, bước kế hoạch);
   - "sự kiện" cho sự kiện, lời mời, lịch học, khám;
   - "ngày lễ" cho `holiday`;
   - "ngày giỗ" cho `anniversary`.
2. **Câu khi hôm nay trống:** chỉ đếm những mục người dùng hoặc người nhà tạo ra (mọi loại trừ `holiday`), rồi viết theo loại. Ví dụ:
   - "Hôm nay trống lịch. 7 ngày tới có 3 sự kiện, 1 việc."
   - Chỉ có ngày lễ: "Hôm nay trống lịch. 7 ngày tới có Tiết Đại Tuyết (8/12)." Ghi đúng tên, không gọi là việc.
   - Không có gì: "Hôm nay trống lịch."
3. **Số trên tiêu đề "7 ngày tới (n)"** chỉ đếm mục không phải lễ. Lễ và tiết khí vẫn hiện trong danh sách nhưng nhạt hơn và không làm tăng số.
4. **Đổi "Tuần này" thành "7 ngày tới"** cho khớp tiêu đề.
5. **Rà thêm các chỗ khác** dùng `upcomingUnifiedItems` hoặc `todayUnifiedItems` rồi gọi chung là "việc": đếm "11 việc hôm nay" trên khung chào (`pendingCount`), thông báo nhắc hằng ngày, Hộp thư. Áp dụng cùng quy tắc.
6. **Test:**
   - chỉ có một tiết khí trong 7 ngày: câu không chứa chữ "việc";
   - có 2 sự kiện và 1 tiết khí: tiêu đề là "7 ngày tới (2)".

---

## L-006: Luồng bắt đầu (onboarding) cần thiết kế lại

- **Ngày:** 07/12/2026.
- **Bản:** APK v8 (b8adc41) và web.
- **Mức độ:** Vừa. Đây là ấn tượng đầu tiên của mọi người dùng mới, kể cả người nhà được mời vào.
- **Trạng thái:** Đã sửa 08/12/2026 (nhánh claude/wonderful-sagan-es6zcz) theo đặc tả `docs/features/bat-dau-onboarding.md`; chỗ làm khác đặc tả ghi ở mục 7 của đặc tả. Cần deploy Cloud Functions (`previewFamilyInvite` mới).

**Hiện trạng** (`mobile/lib/features/onboarding/presentation/onboarding_screen.dart`):

Các bước trong code: `_step` 0 là màn chào, 3 là "Chọn cách bắt đầu", 1 là "Hồ sơ của bạn", 2 là "Tổ ấm và người thân".

Vấn đề:
1. **Chọn hai lần.**
   - Màn chào có 3 thẻ "Đăng nhập", "Tạo gia đình mới", "Vào nhà bằng mã mời". Cả 3 đều dẫn đến cùng một bước đăng nhập.
   - Sau đó, nếu tài khoản chưa có nhà, màn "Chọn cách bắt đầu" lại hỏi đúng hai lựa chọn "Tạo gia đình mới" và "Vào nhà bằng mã".
2. **Lựa chọn bị bỏ qua.** Bấm "Tạo gia đình mới" nhưng tài khoản đã có nhà thì app vào thẳng nhà cũ. Hành vi này đúng, nhưng app không nói gì nên người dùng thấy lạ.
3. **Người được mời phải điền hồ sơ trước khi vào nhà.**
   - Bước "Hồ sơ của bạn" hỏi giới tính, ngày sinh, quê quán.
   - Trong khi nhà có thể đã có sẵn hồ sơ của người đó, do người mời thêm từ trước. Dễ sinh ra hai hồ sơ cho cùng một người.
4. **"Thêm nhanh người thân" (+ Thêm Vợ, Chồng, con, bố, mẹ)** chỉ tạo hồ sơ tên, không mời ai cả. Người dùng dễ tưởng đã mời người thân, trong khi muốn mời thật thì phải vào Cài đặt tạo mã.
5. **Không biết mình đang ở bước mấy.** Các bước không có chỉ báo "Bước 1/2"; nút Quay lại chỉ có ở vài bước.
6. **Xin quyền rải rác:**
   - quyền thông báo xin ngay sau khi vào nhà (`requestNotificationPermissionAfterCloudJoin`);
   - quyền vị trí xin ở màn Hôm nay;
   - mỗi lần đăng nhập lại có thể bị hỏi lại (L-002).

**Hướng thiết kế lại** (đề xuất, chờ người dùng góp ý):
1. **Màn chào chỉ hỏi "bạn vào bằng cách nào":**
   - nút chính "Bắt đầu" (Google hoặc email);
   - thẻ "Máy của ông bà" (giữ nguyên luồng không mật khẩu);
   - liên kết nhỏ "Dùng thử".
2. **Đăng nhập xong mà đã có nhà hoặc họ** thì vào thẳng, kèm một dòng "Đã vào lại nhà X" (đã có). Nếu người dùng đã chọn "Tạo gia đình mới" mà tài khoản đã có nhà, nói rõ: "Tài khoản này đã ở nhà X. Muốn tạo thêm nhà thì vào Cài đặt."
3. **Chưa có nhà** thì hỏi **một lần**: "Tạo nhà mới", "Tôi có mã mời", "Dùng một mình trước".
   - Mở app từ link mời thì bỏ qua câu hỏi này.
4. **Tạo nhà mới**, 2 bước có chỉ báo và nút Quay lại:
   - **Bước 1/2, "Bạn là ai":**
     - tên và ảnh lấy sẵn từ Google (xem L-003);
     - giới tính;
     - ngày sinh và quê quán để "Thêm sau", không bắt điền.
   - **Bước 2/2, "Nhà của bạn":**
     - tên nhà;
     - ngay sau đó là màn **"Mời người thân"** có mã hoặc link chia sẻ (Thành viên, Máy của ông bà).
     - Phần "Thêm nhanh người thân" đổi tên thành "Thêm người chưa dùng app (con nhỏ, ông bà)" và để tuỳ chọn.
5. **Tôi có mã mời:**
   - nhập mã;
   - màn xem trước "Bạn sắp vào nhà X, do Y quản lý";
   - nếu nhà đã có hồ sơ chưa gắn tài khoản, hỏi "Bạn là ai trong nhà này?", chọn một hồ sơ có sẵn hoặc "Người mới". Như vậy không bị trùng;
   - xong thì vào nhà. Không bắt điền hồ sơ trước.
6. **Một màn xin quyền gom lại** sau khi vào nhà lần đầu: thông báo (nhắc thuốc, giỗ, SOS) và vị trí (thời tiết).
   - Mỗi quyền một dòng giải thích và một nút; có "Để sau".
   - Chỉ hỏi những quyền điện thoại chưa trả lời (khớp L-002).
7. **Màn rộng:** khung 560px ở giữa (đợt 2 bố cục đã làm), giữ nguyên.

**Liên quan:**
- Thay cho prompt "làm rõ luồng bắt đầu" soạn trước đó (chưa gửi Neon).
- Gắn với L-002 (xin quyền) và L-003 (ảnh Google).
- Nên làm sau khi xong đợt 6 bố cục, vì đổi giao diện điện thoại.

---

## L-007: Thu chi trên máy tính: thanh ghi nhanh kiểu điện thoại, danh sách giao dịch bị đẩy xuống

- **Ngày:** 07/12/2026.
- **Bản:** nhánh `claude/bo-cuc-man-rong` (0841367), đợt 3b, cỡ 1440x900. Ảnh: `docs/ui-audit/2026-12-06-man-rong/12-thu-chi-1440x900.png` sau khi chụp lại.
- **Mức độ:** Vừa. Thu chi là màn dùng nhiều nhất trên máy tính, vì ngồi máy tính là để nhập liền một loạt khoản.
- **Trạng thái:** Đã sửa (Neon, đã gộp main b2bc8ef).

**Người dùng thấy:**
1. Thanh "Ghi nhanh khoản chi" vẫn là ô tròn kiểu điện thoại, chỉ nhét vào góc trên cột trái:
   - chỉ có một ô chữ và nút "Ghi";
   - danh mục, ngày, thu hay chi phải bấm biểu tượng điều chỉnh mới mở ra;
   - nhập 10 khoản là phải bấm tới lui mãi.
2. Cột phải đặt **chi tiết giao dịch đang chọn lên trên**, còn **danh sách giao dịch bị đẩy xuống dưới**. Danh sách mới là nội dung chính, nhưng lại phải cuộn mới thấy.
3. Cột phải có hai lề trống lớn, trong khi cột trái chật cứng: thẻ quỹ, nút báo cáo, chi theo danh mục, hoá đơn.

**Hướng sửa** (chỉ cỡ từ 840px, điện thoại giữ nguyên thanh ghi nhanh ở đáy như cũ):
1. **Thanh trên cùng của màn:**
   - chọn tháng (‹ Tháng 12/2026 ›);
   - ba số tóm tắt: Thu, Chi, Còn lại;
   - nút "Báo cáo năm", "Xuất Excel" và nút chính "+ Thêm khoản".
2. **Hàng nhập nhanh ngay trên đầu danh sách giao dịch.** Mọi ô hiện sẵn trên một hàng:
   - chọn Chi hoặc Thu;
   - Số tiền;
   - Nội dung;
   - Danh mục (ô chọn, tự gợi ý theo nội dung như bây giờ);
   - Ngày (mặc định hôm nay);
   - Ai chi;
   - nút "Ghi".

   Cách dùng bàn phím:
   - Tab chuyển ô, Enter là ghi;
   - ghi xong thì xoá ô Số tiền và Nội dung, giữ Danh mục, Ngày, Ai chi, rồi con trỏ quay về ô Số tiền để nhập khoản tiếp;
   - có dòng "Đã ghi. Hoàn tác" như hiện tại.
3. **Cột giữa (chính) là danh sách giao dịch**, cuộn riêng:
   - đầu cột có ô lọc Tất cả, Khoản thu, Khoản chi và ô tìm;
   - mỗi dòng gồm ngày, nội dung, danh mục, người chi, số tiền căn phải (chi màu đỏ, thu màu xanh), có hiệu ứng khi rê chuột.
4. **Khung phải (khoảng 360px):**
   - chưa chọn giao dịch nào: hiện tổng quan tháng (thẻ Quỹ chung, Chi theo danh mục, Hoá đơn định kỳ);
   - bấm một giao dịch: chi tiết hiện ở khung này, có nút Sửa, Xoá (viền đỏ) và nút X để quay lại tổng quan. Esc cũng đóng.
5. **Từ 840 đến 1199px:** hai cột, gồm danh sách (có hàng nhập nhanh) và khung phải. Hàng nhập nhanh xuống thành 2 dòng nếu chật.
6. Vay và trả góp (tab bên cạnh) dùng cùng khung: danh sách khoản vay ở giữa, chi tiết bên phải.
7. **Test:**
   - ở 1440x900, gõ số tiền và nội dung rồi Enter thì thêm một giao dịch và con trỏ về lại ô Số tiền;
   - danh sách giao dịch nằm trong 300px đầu màn hình;
   - ảnh 390px không đổi.

---

## L-008: Góp ý đợt 4 bố cục (Lịch, Gia phả) và bộ chụp ảnh

- **Ngày:** 07/12/2026.
- **Bản:** nhánh `claude/bo-cuc-man-rong` (c4c034a), cỡ 1440x900.
- **Mức độ:** Nhẹ.
- **Trạng thái:** Đã sửa (Neon, đã gộp main b2bc8ef). Lệch ảnh 390px ở form Thu chi do ô chọn ngày dùng giờ thật, đã sửa ở lượt 2.

**Kết quả review đợt 4:**
- 1096 test qua hết, không có lỗi code mới.
- 25 ảnh 390px không lệch điểm ảnh nào.
- Lịch: lưới tháng bên trái, Quá hạn và lịch ngày đang chọn bên phải. Đạt.
- Gia phả: cây chiếm toàn màn, có nút thu nhỏ, đặt giữa, phóng to cho chuột. Đạt.

**Cần sửa:**
1. **Bộ chụp ảnh vẫn hỏng** ở màn `24-sheet-menu-ba-cham` cỡ 1180 và 1440 (đã báo ở review đợt 3, chưa sửa).
   - Lý do: từ 840px, khung chi tiết thông báo bên phải cũng có nút "Nhắc lại sau 30 phút", nên `find.text` ra 2 kết quả.
   - Sửa: tìm bên trong sheet hoặc hộp thoại vừa mở (`find.descendant` với `BottomSheet`/`Dialog`).
2. **Lịch ở màn rộng:** hàng "Cá nhân, Gia đình, Dòng họ" ở đầu cột trái trùng chữ với chỗ chọn không gian ở thanh bên, giống lỗi màn Hôm nay đã sửa ở đợt 2. Thêm nhãn "Lọc lịch:" và dùng cùng kiểu chip "Lọc hôm nay:" cho đồng bộ.
3. **Gia phả ở màn rộng:** thẻ người trên cây vẫn rộng như trên điện thoại, nên tên bị cắt ("Nguyễn Khắc K...", "Cụ Trường Chi • Giỗ 15/...") trong khi màn còn rất nhiều chỗ.
   - Từ 840px, nới thẻ để tên đầy đủ hiện trên một dòng (khoảng 240px).
   - Hoặc hiện tên đầy đủ khi rê chuột (tooltip).
