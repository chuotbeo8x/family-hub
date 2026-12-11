# Đổi khoá ký bản cài thử

Khoá ký bản cài thử hiện tại (`mobile/android/app/familyhub-dev.jks`) nằm trong repo cùng mật khẩu, nên ai có repo cũng ký được một bản app giả cùng tên gói. Tạm thời vẫn giữ khoá này để dựng APK như trước; làm theo các bước dưới khi muốn đổi thật, trước khi gửi app rộng rãi.

App đã sẵn cách đọc khoá riêng, không cần sửa code:

- Trên máy bạn, có `mobile/android/dev-key.properties` (không đưa lên git) thì app ký bằng khoá ghi trong đó.
- Trên GitHub, có hai secret `GIAKY_TEST_KEYSTORE_BASE64` và `GIAKY_TEST_STORE_PASSWORD` thì workflow **Build Android APK** ký bằng khoá đó.
- Chưa có thì cả hai nơi vẫn dùng khoá cũ trong repo.

Mọi lệnh chạy trong thư mục `mobile/android`. `keytool` đi kèm Java; trên Windows có sẵn trong Android Studio, ví dụ `"C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe"`.

## Bước 1: tạo khoá mới

```bash
keytool -genkeypair -v -keystore giaky-test.jks -storetype PKCS12 -keyalg RSA -keysize 2048 -validity 10000 -alias giaky-test
```

Lệnh hỏi mật khẩu và vài thông tin tên, nơi ở; điền gì cũng được. Ghi lại mật khẩu.

## Bước 2: cho app trên máy biết khoá

Tạo file `mobile/android/dev-key.properties`:

```
storeFile=giaky-test.jks
storePassword=<mật khẩu vừa đặt>
keyAlias=giaky-test
```

Cả `giaky-test.jks` và `dev-key.properties` đã nằm trong `.gitignore`. Sao lưu hai file này vào chỗ an toàn, ví dụ trình quản lý mật khẩu. Mất khoá thì phải làm lại từ đầu và mọi máy phải cài lại app.

## Bước 3: lấy mã SHA-1 và SHA-256

```bash
keytool -list -v -keystore giaky-test.jks -alias giaky-test
```

Chép hai dòng `SHA1:` và `SHA256:`.

## Bước 4: thêm mã mới vào Firebase

1. Mở Firebase Console, dự án `gia-ky`, **Project settings**, chọn app Android `com.giaky.familyhub`.
2. Bấm **Add fingerprint**, dán SHA-1. Làm lại một lần cho SHA-256.
3. Giữ nguyên mã cũ ở bước này, để app đang cài vẫn đăng nhập được trong lúc đổi.
4. Tải lại `google-services.json` và thay file `mobile/android/app/google-services.json`.

Nếu đã giới hạn khoá Android trên Google Cloud (`docs/viec-tren-google-cloud.md`, Việc 2), thêm SHA-1 mới vào khoá đó, cùng tên gói `com.giaky.familyhub`.

## Bước 5: thêm khoá vào GitHub

Mở repo trên GitHub, **Settings**, **Secrets and variables**, **Actions**, bấm **New repository secret**, thêm hai secret:

1. `GIAKY_TEST_KEYSTORE_BASE64`: nội dung file khoá đổi sang chữ. Lấy bằng lệnh:
   - Windows PowerShell: `[Convert]::ToBase64String([IO.File]::ReadAllBytes("giaky-test.jks")) | Set-Clipboard`, rồi dán.
   - macOS: `base64 -i giaky-test.jks | pbcopy`, rồi dán.
   - Linux: `base64 -w0 giaky-test.jks`, rồi chép kết quả.
2. `GIAKY_TEST_STORE_PASSWORD`: mật khẩu ở Bước 1.

## Bước 6: dựng và cài bản mới

1. Vào **Actions**, chọn **Build Android APK**, bấm **Run workflow**.
2. Trên mỗi máy đang cài app: gỡ app cũ trước, rồi mới cài APK mới. Khoá khác nên Android không cho cài đè. Dữ liệu trên máy chủ vẫn còn; phần chỉ lưu trên máy (dữ liệu dùng thử, Két chưa bật đồng bộ) sẽ mất.
3. Mở app, đăng nhập Google, thử vào nhà.

## Bước 7: bỏ mã cũ

Khi bản mới đăng nhập được, xoá mã cũ ở Firebase (và ở khoá Android trên Google Cloud nếu có):

- SHA-1 cũ: `1A:E4:0C:76:82:78:4A:29:8F:1E:24:72:85:17:BD:60:64:FF:1C:83`
- SHA-256 cũ, nếu có: dòng SHA-256 còn lại không phải mã vừa thêm.

Sau bước này, xoá `mobile/android/app/familyhub-dev.jks` và nhánh khoá cũ trong `build.gradle.kts` (phần `else` trong `create("dev")`). Khoá cũ còn trong lịch sử git nhưng không đăng nhập Google hay gọi Firebase được nữa, nên không cần viết lại lịch sử repo.

## Ghi chú

- Khoá này chỉ cho bản cài thử. Bản lên Google Play dùng khoá upload riêng (`docs/phat-hanh-google-play.md`, Việc 1).
- Muốn đặt tên khoá khác `giaky-test`, thêm dòng `keyAlias=` trong `dev-key.properties`, và secret `GIAKY_TEST_KEY_ALIAS` trên GitHub.
