# Việc chủ dự án tự làm trên Google Cloud (Đợt 3)

Ba việc dưới đây đổi cài đặt tài khoản Google Cloud của dự án `gia-ky`, nên chủ dự án tự làm. Không việc nào cần sửa code. Làm trên máy tính dễ hơn điện thoại.

## Việc 1: bật cảnh báo chi tiêu (B-002)

Cảnh báo chỉ gửi email khi chi tiêu chạm mức đặt ra. Nó **không tự dừng** dịch vụ, nên vẫn phải xem email khi có cảnh báo.

1. Mở https://console.cloud.google.com/billing và chọn tài khoản thanh toán đang gắn với dự án `gia-ky`.
2. Ở menu trái, chọn **Budgets & alerts** (Ngân sách và cảnh báo), rồi bấm **Create budget**.
3. **Name:** `Gia Ký 20 USD`. **Projects:** chỉ chọn `gia-ky`. Các ô khác để nguyên, bấm **Next**.
4. **Budget type:** Specified amount. **Target amount:** `20` US$. Nếu tài khoản thanh toán tính bằng đồng thì điền số tiền tương đương (khoảng 500.000 đ). Bấm **Next**.
5. **Actions / Alert threshold rules:** xoá các mức có sẵn rồi thêm hai mức:
   - `25` % theo **Actual** (thực chi), tức khoảng 5 US$;
   - `100` % theo **Actual**, tức 20 US$.
   Có thể thêm mức `100` % theo **Forecasted** (dự báo) để được báo sớm khi tháng này có vẻ sẽ vượt.
6. Đánh dấu **Email alerts to billing admins and users**, bấm **Finish**.

Mỗi tháng Google tính lại từ đầu. Email cảnh báo có thể tới trễ vài giờ so với lúc chi thật.

## Việc 2: giới hạn khoá Firebase chỉ dùng cho app và trang web của mình (B-008)

Khoá Firebase (chuỗi bắt đầu bằng `AIza…`) nằm sẵn trong app nên ai cũng đọc được. Giới hạn khoá làm người khác khó dùng nó để gọi dịch vụ của dự án. Dữ liệu vẫn do luật Firestore và Storage bảo vệ như cũ.

1. Mở https://console.cloud.google.com/apis/credentials, chọn dự án `gia-ky`.
2. Mục **API Keys** có vài khoá tên dạng **… (auto created by Firebase)**. Sửa từng khoá theo loại:

**Khoá Android** (tên có chữ Android):

1. Bấm vào tên khoá. Ở **Application restrictions**, chọn **Android apps**.
2. Bấm **Add**, điền **Package name** `com.giaky.familyhub` và **SHA-1** của khoá ký bản cài thử. Khoá cũ trong repo:
   `1A:E4:0C:76:82:78:4A:29:8F:1E:24:72:85:17:BD:60:64:FF:1C:83`
   (đã đổi sang khoá riêng thì lấy SHA-1 như `docs/doi-khoa-ky-thu.md`, Bước 3).
3. Khi đã lên Google Play, thêm hai dòng nữa cùng package name: SHA-1 của khoá upload và SHA-1 của khoá ký ứng dụng do Google giữ (lấy như `docs/phat-hanh-google-play.md`, Việc 1). Thiếu thì bản tải từ Play không dùng được Firebase.
4. Bấm **Save**.

**Khoá trình duyệt** (tên có chữ Browser):

1. Ở **Application restrictions**, chọn **Websites**.
2. Thêm từng dòng:
   - `https://gia-ky.web.app/*`
   - `https://gia-ky.firebaseapp.com/*` (trang đăng nhập Google của Firebase dùng tên miền này)
   - tên miền Vercel hoặc tên miền riêng nếu đang dùng, dạng `https://ten-mien/*` (xem `docs/DUA-WEB-LEN-VERCEL.md`)
   - `http://localhost:*/*` nếu còn chạy thử bản web trên máy mình
3. Bấm **Save**.

Phần **API restrictions** để nguyên như Firebase đã đặt sẵn. Chặn sai danh sách API dễ làm hỏng đăng nhập hoặc thông báo đẩy.

Sau khi lưu, chờ khoảng 5 phút rồi thử: đăng nhập trên app Android, đăng nhập trên `https://gia-ky.web.app`, nhận một thông báo đẩy. Nếu có chỗ hỏng thì mở lại khoá đó, chọn **None** ở **Application restrictions** để trả như cũ, rồi kiểm lại tên miền hoặc SHA-1.

Nếu còn khoá cho app iOS hoặc cho app cũ `vn.giaky.family_notebook` mà không dùng nữa, có thể để nguyên; đừng xoá khoá khi chưa chắc không app nào dùng.

## Việc 3 (nên làm): cho Firestore tự dọn bộ đếm nhập sai mã ông bà (B-002)

Hàm nhận mã mời ông bà ghi số lần nhập sai vào collection `rateLimits`, mỗi dòng có ô `expireAt`. Bật TTL để Firestore tự xoá dòng cũ (không bật thì dòng cũ chỉ nằm đó, không ảnh hưởng gì ngoài chiếm chút dung lượng):

1. Mở Firebase Console, dự án `gia-ky`, **Firestore Database**, thẻ **Time-to-live (TTL)**.
2. Bấm **Create policy**, **Collection group:** `rateLimits`, **Timestamp field:** `expireAt`, bấm **Create**.

Việc này làm sau khi đã deploy `functions` của PR B-002.

## Để sau: bắt buộc App Check

Bắt buộc App Check ở máy chủ chỉ bật sau khi app đã lên Google Play, vì bản cài thử ngoài Play không qua được kiểm tra. Khi tới lúc sẽ viết hướng dẫn riêng.
