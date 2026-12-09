# Buộc cập nhật khi bản app quá cũ (DEC-035)

Khi máy chủ đổi cách lưu dữ liệu hoặc bản cũ có lỗi nặng, có thể buộc mọi người lên bản mới: máy đang chạy bản thấp hơn số tối thiểu sẽ chỉ thấy một màn "Cần cập nhật app" (Android, có nút **Mở Google Play**) hoặc "Đã có bản mới" (web, có nút **Tải lại trang**). Dữ liệu trên máy giữ nguyên.

## Số bản là gì

Số sau dấu `+` ở dòng `version:` trong `mobile/pubspec.yaml`: `1.0.0+5` là **bản 5**. Mỗi lần đưa bản mới lên Google Play phải tăng số này (Play cũng bắt buộc), xem `docs/phat-hanh-google-play.md`, **và sửa cùng số đó ở `mobile/lib/core/app_build.dart`** (`kAppBuildNumber`). Quên thì test `app_build_test.dart` đỏ.

App không đọc số bản bằng thư viện `package_info_plus` vì trên web thư viện đó đọc `version.json` mới nhất trên mạng, nên một tab còn chạy bản cũ sẽ tưởng mình là bản mới.

## Đặt số tối thiểu

Trang quản trị → **Cấu hình → Phiên bản app**: hai ô **App Android** và **Trang web**, 0 là không buộc. Bấm **Lưu**: app đang mở nhận số mới ngay, không cần mở lại.

- Chỉ nâng số Android khi bản đó **đã lên Google Play** (đã duyệt xong), không thì người dùng bấm Mở Google Play mà không có bản để cập nhật.
- Ô web có dòng "Bản web mới nhất: N" (số bản của chính trang quản trị, build cùng lúc với trang web). Đặt cao hơn N thì mọi người dùng web bị chặn, trang hỏi lại trước khi lưu.
- Lỡ đặt sai: hạ số xuống rồi Lưu, máy bị chặn tự mở lại ngay. Trang quản trị không bao giờ bị chặn.

Hoặc sửa tay tài liệu Firestore **`appConfig/version`**: `{ minBuild: { android: 5, web: 5 } }`. Số thiếu, sai kiểu hoặc không dương coi như 0.

## Cách chạy

- Code app: `mobile/lib/core/cloud/app_update_policy.dart` (đọc số, so), `mobile/lib/core/widgets/app_update_gate.dart` (màn chặn, bọc cả app trong `main.dart`). Máy chủ: lệnh `getVersionPolicy` / `setVersionPolicy` của hàm `systemAdmin` (`firebase/functions/src/app_version.ts`), có ghi nhật ký.
- App nghe tài liệu `appConfig/version` (luật đã cho mọi người đọc `appConfig/*`, kể cả chưa đăng nhập), một lần đọc khi mở app và mỗi lần số đổi.
- **Không chặn** khi: chưa có số / số 0; không có Firebase; lần đầu mở app mà mất mạng. Đã đọc được số một lần thì Firestore giữ trong bộ nhớ đệm, nên mất mạng sau đó vẫn chặn.
- Chỉ kiểm Android và web. iOS, máy tính chưa phát hành nên chưa kiểm.

## Lần đầu bật

Cần deploy lại `functions` (lệnh mới) và build lại web quản trị. Không cần đổi luật Firestore. App cũ chưa có tính năng này thì không bị chặn: chỉ từ bản có tính năng này trở đi mới buộc cập nhật được, nên nên có nó trong **bản đầu tiên lên Google Play**.
