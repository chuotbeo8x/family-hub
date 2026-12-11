# Đưa Gia Ký lên Google Play

Tài liệu gom mọi thứ cần cho lần phát hành đầu tiên trên Google Play: việc nào đã xong trong code, việc nào phải làm trên Play Console, và nội dung soạn sẵn để chép vào.

## Đã xong trong code

- **Bỏ các quyền Google Play hạn chế.** Đã bỏ `SCHEDULE_EXACT_ALARM`, `USE_EXACT_ALARM` và `USE_FULL_SCREEN_INTENT`.
  - Nhắc lịch vẫn chạy như cũ, vì app vốn dùng chế độ nhắc không chính xác tuyệt đối (inexact).
  - SOS của người nhà vẫn hiện thông báo ưu tiên cao nhất, có chuông và rung. Chỉ khác là không còn bật sáng cả màn hình khi máy đang khoá.
- **Khoá ký.** App đọc khoá upload từ `mobile/android/key.properties`. Chưa có file này thì build release (APK hay AAB) dừng với lỗi rõ ràng, không còn tự ký bằng khoá dev. Chỉ cần bản cài thử ký khoá dev thì chạy với biến `GIAKY_DEV_SIGNING=1` (workflow **Build Android APK** đã bật sẵn); khoá dev không nằm trong repo, cách tạo ở `docs/doi-khoa-ky-thu.md`, ví dụ `GIAKY_DEV_SIGNING=1 flutter build apk --release`. Trên Windows PowerShell: `$env:GIAKY_DEV_SIGNING="1"; flutter build apk --release`.
- **Build bản AAB:** đã build thử thành công.
- **Crashlytics:** đã gắn sẵn. Bản release tự gửi lỗi văng app về Firebase Console, mục **Crashlytics**.

Quyền app còn xin sau khi build: internet, thông báo, khởi động lại nhắc lịch khi mở máy, rung, vân tay hoặc khuôn mặt, vị trí (chỉ khi đang dùng app), gọi điện (SOS), camera (quét mã QR).

## Việc 1: tạo khoá upload (làm một lần, giữ kỹ)

Chạy trên máy của bạn, trong thư mục `mobile/android`:

```bash
keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Tạo file `mobile/android/key.properties`:

```
storeFile=upload-keystore.jks
storePassword=<mật khẩu vừa đặt>
keyAlias=upload
keyPassword=<mật khẩu vừa đặt>
```

Lưu ý:

- Cả hai file trên đã nằm trong `.gitignore`, sẽ không bị đẩy lên git.
- Sao lưu hai file này vào chỗ an toàn, ví dụ ổ riêng hoặc trình quản lý mật khẩu.
- Nếu mất khoá upload, vẫn xin Google cấp lại được, nhưng mất vài ngày.

Lấy SHA-1 của khoá upload:

```bash
keytool -list -v -keystore upload-keystore.jks -alias upload
```

Thêm SHA-1 vào Firebase Console: vào **Project settings**, chọn app Android `com.giaky.familyhub`, bấm **Add fingerprint**. Cần thêm **hai** SHA-1:

1. SHA-1 của khoá upload vừa tạo.
2. SHA-1 của **khoá ký ứng dụng** do Google giữ. Sau lần tải AAB đầu tiên, vào Play Console, mục **Test and release**, **App integrity**, **App signing** để lấy.

Nếu thiếu SHA-1 thứ hai, bản tải từ Play sẽ không đăng nhập Google được.

## Việc 2: build bản để tải lên

Trong thư mục `mobile`:

```bash
flutter build appbundle --release --obfuscate --split-debug-info=build/symbols
```

Bản build nằm ở `mobile/build/app/outputs/bundle/release/app-release.aab`.

Mỗi lần tải bản mới lên Play phải tăng số sau dấu `+` ở dòng `version:` trong `pubspec.yaml`, ví dụ `1.0.0+1` thành `1.0.0+2`.

Sửa cùng số đó ở `mobile/lib/core/app_build.dart` (test kiểm). Số này cũng là "số bản" dùng để buộc cập nhật (`docs/buoc-cap-nhat.md`): bản mới đã lên Play rồi mới nâng số tối thiểu ở trang quản trị.

Để Crashlytics hiện đúng tên hàm khi app văng (vì code đã bị làm rối), tải tệp symbols lên sau mỗi lần build:

```bash
npx firebase crashlytics:symbols:upload --app=1:1008634321046:android:8a62e6b588bf2ba82c8ab7 build/symbols
```

## Việc 3: thử kín (bắt đầu càng sớm càng tốt)

Tài khoản nhà phát triển cá nhân tạo sau tháng 11/2023 phải cho **ít nhất 12 người thử kín liên tục 14 ngày** thì mới được xin phát hành công khai.

1. Vào Play Console, mục **Test and release**, **Testing**, **Closed testing**, rồi tạo track.
2. Thêm danh sách email người thử. Họ phải dùng đúng tài khoản Google đó trên điện thoại.
3. Tải AAB lên, gửi đường link tham gia thử cho mọi người.
4. Người thử phải cài app và giữ trên máy suốt 14 ngày. Nhắc mọi người mở app vài lần, đừng gỡ ra.

Trong 14 ngày đó thì làm mượt app và sửa lỗi theo phản hồi.

## Việc 4: nội dung trên Play Console

### Thông tin app

- **Tên app:** Gia Ký
- **Mô tả ngắn** (tối đa 80 ký tự):
  > Sổ tay gia đình và gia phả dòng họ: nhắc giỗ, thuốc, thu chi, lịch cả nhà.
- **Mô tả đầy đủ:**

  > Gia Ký là cuốn sổ chung của cả nhà và cả họ.
  >
  > Gia đình
  > - Lịch chung, nhắc ngày giỗ theo âm lịch, sinh nhật, hoá đơn
  > - Nhắc uống thuốc, sổ khám bệnh, tiêm chủng cho từng người
  > - Thu chi, ngân sách, vay và trả góp
  > - Việc nhà, đi chợ, thực đơn
  > - Hộp thư và tin nhắn trong nhà
  > - Két giấy tờ quan trọng, mã hoá trên máy
  >
  > Dòng họ
  > - Cây gia phả, xưng hô tự động, ghép nhánh
  > - Quỹ họ có VietQR, khuyến học, lời mời dự giỗ và đám cưới
  >
  > Người cao tuổi
  > - Chế độ chữ to, nút to
  > - Nút SOS gọi người nhà, gửi kèm vị trí
  >
  > Dữ liệu của gia đình chỉ người trong nhà xem được. Gia Ký không bán dữ liệu và không chạy quảng cáo.

- **Danh mục:** Lối sống (Lifestyle). Hoặc Năng suất (Productivity) nếu muốn nhấn vào phần sổ tay.
- **Email liên hệ:** bắt buộc, bạn tự điền. Email này cũng phải được điền vào chỗ "(điền email liên hệ)" trong `mobile/web/chinh-sach.html` và `xoa-tai-khoan.html`.
- **Chính sách quyền riêng tư:** https://gia-ky.web.app/chinh-sach.html
- **Hình ảnh cần có:**
  - Icon 512x512.
  - Ảnh bìa (feature graphic) 1024x500.
  - Từ 2 đến 8 ảnh chụp màn hình điện thoại. Gợi ý chọn: Hôm nay, Lịch có ngày âm, Gia phả, Nhắc thuốc, Chế độ người cao tuổi.

### Quyền truy cập cho người duyệt (App access)

Chọn "Một số chức năng cần đăng nhập". Tạo sẵn một tài khoản email và mật khẩu riêng cho người duyệt, cho tài khoản đó vào một nhà có ít dữ liệu mẫu, rồi ghi:

> Đăng nhập bằng email: <email thử> / mật khẩu: <mật khẩu>. Sau khi đăng nhập, mở tab Hôm nay, Lịch, Gia đình để xem các chức năng chính.

Đừng dùng tài khoản thật của bạn.

### Quảng cáo

Chọn **Không**. App không có quảng cáo.

### Phân loại nội dung

Làm bảng câu hỏi IARC và trả lời "Không" hết: không bạo lực, không cờ bạc, không nội dung người lớn.

App có tin nhắn giữa các thành viên trong nhà, nên ở câu "người dùng có tương tác với nhau" thì chọn **Có**. Thêm ghi chú là chỉ trong nhóm gia đình được mời.

### Đối tượng

Chọn từ **18 tuổi trở lên**. Không chọn nhóm trẻ em, vì chọn thì phải theo chính sách Families, phức tạp hơn nhiều.

### An toàn dữ liệu (Data safety)

Trả lời các câu chung:

- Có thu thập hoặc chia sẻ dữ liệu không: **Có thu thập**, **không chia sẻ** với bên thứ ba. Dữ liệu chỉ lưu trên Firebase để đồng bộ trong nhà.
- Dữ liệu có mã hoá khi truyền đi không: **Có**.
- Người dùng có xin xoá dữ liệu được không: **Có**, trong app (Cài đặt, Tài khoản, Xoá tài khoản) và tại https://gia-ky.web.app/xoa-tai-khoan.html

Từng loại dữ liệu cần khai:

| Loại trên Play | Dùng để làm gì | Bắt buộc? |
|---|---|---|
| Thông tin cá nhân: tên, email | Tài khoản, hiện tên trong nhà | Bắt buộc |
| Thông tin cá nhân: số điện thoại | Danh bạ SOS, người cao tuổi | Tuỳ chọn |
| Vị trí gần đúng và chính xác | Thời tiết; gửi vị trí khi bấm SOS | Tuỳ chọn |
| Thông tin sức khoẻ | Nhắc thuốc, sổ khám, chỉ số, tiêm chủng | Tuỳ chọn |
| Thông tin tài chính: các khoản thu chi | Thu chi, vay, quỹ họ | Tuỳ chọn |
| Tin nhắn trong app | Hộp thư, tin nhắn gia đình | Tuỳ chọn |
| Ảnh | Ảnh đại diện, ảnh gia phả, ảnh khuyến học | Tuỳ chọn |
| Thông tin và hiệu năng app: nhật ký lỗi văng | Crashlytics, để sửa lỗi | Bắt buộc |
| Mã thiết bị (mã nhận thông báo) | Gửi thông báo đẩy | Bắt buộc |

Mục đích chọn chung cho tất cả: **Chức năng của app**. Riêng nhật ký lỗi chọn thêm **Phân tích**.

### Quyền gọi điện và vị trí

Hai quyền này không thuộc nhóm Play bắt khai form riêng (nhóm đó là SMS, nhật ký cuộc gọi, vị trí nền...). Nếu người duyệt hỏi thì trả lời:

- **Gọi điện (`CALL_PHONE`):**
  > Chỉ xin khi người nhà thiết lập SOS cho người cao tuổi. Khi bấm SOS, sau 5 giây đếm ngược app gọi thẳng người nhà. Không cho quyền thì app chỉ mở bàn phím gọi với số điền sẵn.
- **Vị trí:**
  > Chỉ dùng khi app đang mở: hiện thời tiết nơi đang đứng, và gửi vị trí cho người nhà khi bấm SOS. Không theo dõi vị trí ở chế độ nền.

## Danh sách việc còn lại

- [ ] Điền email liên hệ thật vào `chinh-sach.html`, `xoa-tai-khoan.html` và Play Console.
- [ ] Tạo khoá upload, viết `key.properties`, thêm SHA-1 khoá upload vào Firebase.
- [ ] Tạo app trên Play Console, tải AAB lên track thử kín.
- [ ] Thêm SHA-1 khoá ký ứng dụng của Google vào Firebase.
- [ ] Mời đủ 12 người thử và giữ đủ 14 ngày.
- [ ] Tạo tài khoản cho người duyệt.
- [ ] Chuẩn bị icon 512, ảnh bìa 1024x500, ảnh chụp màn hình.
- [ ] Trước khi mở công khai: bật App Check, đặt cảnh báo ngân sách, bật sao lưu Firestore.
