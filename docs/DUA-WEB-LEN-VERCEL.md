# Đưa bản web lên Vercel (không cần gõ lệnh)

Vercel tự lấy code từ GitHub, tự build bằng `scripts/vercel-build.sh` (tải Flutter 3.50.1 rồi build `mobile/`), và đưa lên mạng. Các thiết lập nằm trong `vercel.json` ở gốc repo.

## Làm một lần

1. Vào vercel.com, bấm đăng nhập bằng GitHub.
2. Bấm "Add New" > "Project".
3. Chọn repo `family-hub`. Nếu không thấy repo, bấm "Adjust GitHub App Permissions" và cho Vercel đọc repo này.
4. Màn "Configure Project": không sửa gì, bấm "Deploy". Chờ khoảng 5–8 phút.
5. Copy tên miền Vercel đưa ra (dạng `family-hub-xxxx.vercel.app`).
6. Vào Firebase Console, dự án `gia-ky` > Authentication > Settings > Authorized domains > "Add domain", dán tên miền vừa copy. Thiếu bước này thì đăng nhập Google trên web báo lỗi.

## Sau đó

- **Gộp vào main:** Vercel tự build và thay bản web chính.
- **Nhánh khác:** Vercel tạo link xem thử riêng. Link nằm trong tab "Deployments" của Vercel, và trong mục kiểm tra của commit trên GitHub.
  - Muốn đăng nhập trên link xem thử thì phải thêm tên miền của link đó vào Authorized domains như bước 6.
  - Hoặc chỉ thử đăng nhập trên bản chính.
- **Build lỗi:** mở bản deploy trong Vercel và xem tab "Building". Gửi mình đoạn cuối log.

## Tuỳ chọn

- **Thông báo đẩy trên web:** cần khoá VAPID. Lấy trong Firebase Console > Project settings > Cloud Messaging > Web Push certificates. Dán vào Vercel > Settings > Environment Variables:
  - tên biến: `FIREBASE_WEB_VAPID_KEY`;
  - giá trị: khoá vừa lấy.

  Sau đó bấm "Redeploy". Đây là khoá công khai, không phải mật khẩu.
- **Tên miền riêng:** Vercel > Settings > Domains. Nhớ thêm tên miền này vào Authorized domains của Firebase.

## Không thay đổi

- Hàm máy chủ và luật Firestore vẫn phải deploy bằng `firebase deploy --only functions,firestore:rules`.
- Firebase Hosting (`firebase/deploy-web.sh`) vẫn dùng được song song nếu muốn.
