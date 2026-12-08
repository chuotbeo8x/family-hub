# Trang quản trị hệ thống

Trang riêng cho chủ hệ thống, ở địa chỉ https://gia-ky-admin.web.app.
Người dùng app không thấy trang này. Chỉ tài khoản có trong danh sách `sysAdmins` mới vào được.
Người khác đăng nhập vào chỉ thấy câu "không có quyền".

## Làm được gì

- **Tổng quan:** số tài khoản, số người hoạt động 7 ngày, số tài khoản đang khoá, số nhà, số dòng họ.
  Có công tắc "Web chỉ đăng nhập bằng QR".
- **Tài khoản:**
  - tìm theo tên hoặc email, xem đang ở nhà hay họ nào;
  - khoá hoặc mở khoá;
  - đăng xuất mọi máy;
  - xoá tài khoản. Không xoá được người đang là quản trị duy nhất của một nhà, và không tự xoá mình.
- **Nhà và dòng họ:**
  - danh sách, số thành viên, ai là quản trị;
  - trao quyền quản trị cho một thành viên;
  - đổi gói "Miễn phí" hoặc "Mở rộng", có ngày hết hạn.
- **Nhật ký:** mọi thao tác ở trang này đều được ghi lại: ai làm, lúc nào, làm gì.

Trang chỉ xem thông tin chung: tên, email, số người, quyền. Nó không đọc nội dung bên trong như sổ tay, thu chi, tin nhắn hay két.

## Cài đặt lần đầu (làm một lần)

### 1. Đưa hàm máy chủ và luật lên

Trong thư mục `firebase`:

```bash
npx firebase deploy --only functions,firestore:rules --project gia-ky
```

Lệnh này cũng đưa lên đăng nhập web bằng QR. Cần làm trước khi gộp vào main.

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

Gói lưu ở `spacePlans/{families|clans}_{id}`, gồm `plan` (`free` hoặc `plus`) và `until`.
Hiện app chưa giới hạn gì theo gói. Đây là chỗ để sau này gắn giới hạn hoặc tính năng trả phí.

## Ghi chú kỹ thuật

- Giao diện: Flutter web, chạy từ `mobile/lib/main_admin.dart`, code nằm trong `mobile/lib/admin/`.
- Máy chủ: một hàm `systemAdmin` trong `firebase/functions/src/admin.ts`. Mỗi lần gọi, hàm kiểm tra người gọi có trong `sysAdmins` hay không.
- Firestore chặn mọi đọc và ghi trực tiếp vào `sysAdmins`, `spacePlans` và `adminAudit`. Chỉ hàm máy chủ chạm vào được.
- Site quản trị gửi kèm header `X-Robots-Tag: noindex` để không bị Google đưa vào kết quả tìm kiếm.
