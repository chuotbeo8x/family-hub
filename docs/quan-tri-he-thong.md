# Trang quản trị hệ thống

Trang riêng cho chủ hệ thống, ở địa chỉ https://gia-ky-admin.web.app.
Người dùng app không thấy trang này. Chỉ tài khoản có trong danh sách `sysAdmins` mới vào được.
Người khác đăng nhập vào chỉ thấy câu "không có quyền".

## Làm được gì

Khung trang và chỗ cho các chức năng sau này: xem `docs/quan-tri-he-thong-quy-hoach.md`.

- **Ô tìm ở trên cùng:** tìm người, nhà, dòng họ theo tên, email hoặc mã. Không dấu cũng được.
- **Tổng quan:**
  - số tài khoản, số người hoạt động 7 ngày, số đang khoá, số nhà, số họ;
  - khung "Cần xử lý": nhà hoặc họ chưa có quản trị, tài khoản đang khoá, dữ liệu tìm kiếm bị lệch.
- **Tìm:** lọc Tất cả, Người, Nhà, Dòng họ, Đang khoá, Chưa có quản trị. Mỗi trang 25 dòng, bấm "Tải thêm" để xem tiếp.
- **Trang một người:**
  - nhà và họ đang ở, bấm sang được;
  - khoá hoặc mở khoá, đăng xuất mọi máy;
  - xoá tài khoản. Không xoá được người đang là quản trị duy nhất của một nhà, và không tự xoá mình.
- **Trang một nhà hoặc họ:**
  - thành viên, tải theo trang;
  - trao quyền quản trị qua nút ⋮;
  - đổi gói "Miễn phí" hoặc "Mở rộng", có ngày hết hạn;
  - "Dòng họ liên quan" (ở trang nhà) hoặc "Các nhà trong họ" (ở trang họ).
- **Cấu hình > Đăng nhập:** công tắc "Web chỉ đăng nhập bằng QR".
- **Hệ thống > Dữ liệu tìm kiếm:** dựng lại bảng chỉ mục.
- **Hệ thống > Nhật ký:** mọi thao tác ở trang này đều được ghi lại: ai làm, lúc nào, làm gì.

Trang chỉ xem thông tin chung: tên, email, số người, quyền. Nó không đọc nội dung bên trong như sổ tay, thu chi, tin nhắn hay két.

## Dữ liệu tìm kiếm (chỉ mục)

Trang quản trị không đọc hết tài khoản mỗi lần tìm. Nó dùng hai bảng riêng, chỉ máy chủ đọc được:

- `adminUsers`: mỗi tài khoản một dòng;
- `adminSpaces`: mỗi nhà hoặc họ một dòng.

Hai bảng tự cập nhật khi:

- người đổi nhà hay họ, hoặc mở app;
- thành viên vào, ra hay đổi vai trò;
- nhà hay họ đổi tên;
- khoá, xoá hay đổi gói ở trang quản trị.

**Lần đầu sau khi deploy**, và mỗi khi Tổng quan báo "chưa dựng hoặc bị lệch", vào **Hệ thống > Dữ liệu tìm kiếm** và bấm **Dựng lại từ đầu**. Việc này chạy từng đợt, mất kết nối giữa chừng thì bấm **Chạy tiếp**.

## Cài đặt lần đầu (làm một lần)

### 1. Đưa hàm máy chủ và luật lên

Trong thư mục `firebase`:

```bash
npx firebase deploy --only functions,firestore:rules,firestore:indexes --project gia-ky
```

Lệnh này đưa lên cả đăng nhập web bằng QR và các chỉ mục tìm kiếm. Firestore cần vài phút để tạo xong chỉ mục; trong lúc đó trang Tìm có thể báo lỗi.

### 2. Thêm mình vào danh sách quản trị hệ thống

1. Mở Firebase Console, vào **Authentication**, rồi **Users**. Tìm email Google của mình và chép cột **User UID**.
2. Vào **Firestore Database**, bấm **Start collection**:
   - Collection ID: `sysAdmins`
   - Document ID: dán UID vừa chép.
   - Thêm một trường bất kỳ, ví dụ `note` = `chủ hệ thống`.
3. Bấm **Save**.

Muốn thêm người khác thì làm tương tự. Muốn bỏ quyền thì xoá document đó.
Không ai sửa được danh sách này từ app hay từ trang quản trị, chỉ sửa được trong Console.

### 3. Site Hosting `gia-ky-admin`

Lần đầu gộp vào main, GitHub Actions sẽ tự thử tạo site này.
Nếu ở tab Actions có cảnh báo "Chưa có site gia-ky-admin" thì tạo tay bằng một trong hai cách:

- Firebase Console: vào **Hosting**, bấm **Add another site**, đặt tên `gia-ky-admin`.
- Hoặc chạy lệnh trong thư mục `firebase`:

  ```bash
  npx firebase hosting:sites:create gia-ky-admin --project gia-ky
  ```

Sau đó bấm chạy lại workflow "Deploy web" ở tab Actions.

Nếu tên `gia-ky-admin` đã bị người khác lấy, chọn tên khác. Rồi sửa tên đó ở 3 chỗ: `firebase/firebase.json`, `.github/workflows/deploy-web.yml` và `firebase/deploy-admin.*`.

### 4. Cho phép đăng nhập Google ở tên miền mới

Vào Firebase Console, mở **Authentication**, **Settings**, rồi **Authorized domains**. Nếu chưa có `gia-ky-admin.web.app` thì bấm **Add domain** để thêm.
Thiếu bước này thì bấm "Đăng nhập bằng Google" sẽ báo lỗi tên miền.

## Deploy

- **Tự động:** mỗi lần code vào main, workflow "Deploy web" build và đưa cả hai lên, là app web (gia-ky.web.app) và trang quản trị (gia-ky-admin.web.app).
- **Bằng tay:** trong thư mục `firebase`, chạy `.\deploy-admin.ps1` trên Windows hoặc `./deploy-admin.sh` trên Mac hoặc Linux.

## Gói

- **Gói chính theo tài khoản**: lưu ở `userPlans/{uid}` (`plan`: `free` hoặc `plus`, `until`), chỉnh bằng nút **Đổi gói tài khoản** trong trang chi tiết Người dùng (`setUserPlan`).
- **Tự động ăn theo**: mọi Nhà và Dòng họ mà tài khoản đó làm quản trị (`level == 'admin'`, kể cả tạo mới sau này) tự động được máy chủ cập nhật gói hiệu lực vào `spacePlans/{families|clans}_{id}` (`source: 'account'`). Nếu một Nhà/Họ có nhiều quản trị thì chỉ cần ít nhất 1 quản trị còn gói `plus` là Nhà/Họ đó được hưởng `plus`.
- Vẫn giữ nút ghi đè gói riêng từng Nhà/Họ (`setSpacePlan`, `source: 'manual'`) cho trường hợp ngoại lệ.

## Ghi chú kỹ thuật

- Giao diện: Flutter web, chạy từ `mobile/lib/main_admin.dart`, code nằm trong `mobile/lib/admin/`.
- Máy chủ: một hàm `systemAdmin` trong `firebase/functions/src/admin.ts`. Mỗi lần gọi, hàm kiểm tra người gọi có trong `sysAdmins` hay không.
- Chỉ mục và các trigger tự cập nhật: `firebase/functions/src/admin_index.ts`. Chỉ mục truy vấn khai báo trong `firebase/firestore.indexes.json`.
- Firestore chặn mọi đọc và ghi trực tiếp vào `sysAdmins`, `spacePlans`, `adminAudit`, `adminUsers` và `adminSpaces`. Chỉ hàm máy chủ chạm vào được.
- Site quản trị gửi kèm header `X-Robots-Tag: noindex` để không bị Google đưa vào kết quả tìm kiếm.
