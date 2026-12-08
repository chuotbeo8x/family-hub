# Bản web tự deploy lên Firebase Hosting

Mỗi lần code vào nhánh `main` (đổi trong `mobile/` hoặc `firebase/firebase.json`),
GitHub tự build bản web và đưa lên https://gia-ky.web.app. Mất khoảng 5–8 phút.
Xem tiến trình ở tab **Actions** của repo, mục "Deploy web (Firebase Hosting)".
Muốn deploy lại mà không đổi code: tab Actions → chọn mục đó → **Run workflow**.

Chỉ bản web tự deploy. Functions và luật Firestore vẫn deploy tay như cũ.

## Cài một lần: cho GitHub quyền deploy

1. Mở https://console.cloud.google.com/iam-admin/serviceaccounts?project=gia-ky
2. Bấm **Create service account**, đặt tên `github-deploy-web`, bấm **Create and continue**.
3. Thêm 2 vai trò rồi bấm **Done**:
   - **Firebase Hosting Admin**
   - **API Keys Viewer**
4. Bấm vào tài khoản vừa tạo → tab **Keys** → **Add key** → **Create new key** → **JSON**.
   Máy tải về một file `.json`. File này là chìa khoá, không gửi cho ai, không bỏ vào repo.
5. Mở repo trên GitHub → **Settings** → **Secrets and variables** → **Actions** →
   **New repository secret**:
   - Name: `FIREBASE_SERVICE_ACCOUNT_GIA_KY`
   - Secret: mở file `.json` bằng Notepad, chép toàn bộ nội dung dán vào.
6. Xoá file `.json` trên máy.
7. Tab **Actions** → "Deploy web (Firebase Hosting)" → **Run workflow** để chạy thử.

Nếu bước 4 báo tổ chức chặn tạo key (`iam.disableServiceAccountKeyCreation`),
vào **IAM → Organization policies**, tắt chính sách đó cho dự án `gia-ky`.

## Tuỳ chọn

- App Check cho web: khi có khoá reCAPTCHA, thêm ở **Settings → Secrets and variables →
  Actions → tab Variables** một biến `APPCHECK_RECAPTCHA_KEY`. Lần deploy sau tự dùng.
- Vẫn deploy tay được bằng `firebase/deploy-web.ps1` khi cần.

## Bỏ Vercel

Vào Vercel → project → **Settings** → cuối trang **Delete Project**
(hoặc **Git** → **Disconnect** nếu muốn giữ lại).
