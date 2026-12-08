# Giao việc: chuẩn hoá ngôn ngữ

**Người làm:** Neon
**Nhánh gốc:** `claude/wonderful-sagan-es6zcz`. Tạo nhánh mới từ đây, ví dụ `claude/chuan-hoa-ngon-ngu`.

## Hiện trạng

- Chữ trong app đang viết cứng:
  - khoảng 5.400 câu tiếng Việt khác nhau, nằm trong 132 file `mobile/lib`;
  - chưa có `.arb`, chưa có `flutter_localizations`.
- Nhiều chữ nhất ở các file: `core/state/app_state.dart`, `core/state/demo_extras.dart`, `features/settings/presentation/settings_screen.dart`, `features/notebook/...`, `features/finances/...`, `features/genealogy/...`.
- Máy chủ (`firebase/functions/src/*.ts`) cũng viết cứng tiếng Việt: thông báo đẩy, câu báo lỗi, nhắc giỗ.
- Chưa khai báo tiếng Việt với Flutter, nên chữ do hệ thống vẽ đang hiện tiếng Anh:
  - menu Copy/Paste khi giữ vào ô chữ;
  - nút OK/CANCEL của bộ chọn ngày giờ mặc định;
  - một số tooltip.

## Việc 1: khai báo tiếng Việt cho Flutter (làm trước, nhỏ)

- Thêm `flutter_localizations` (sdk) vào `pubspec.yaml`.
- Trong `MaterialApp` của `lib/main.dart` và của `lib/admin/admin_app.dart`:
  - `locale: Locale('vi')`;
  - `supportedLocales: [Locale('vi')]`;
  - `localizationsDelegates` gồm `GlobalMaterialLocalizations`, `GlobalWidgetsLocalizations`, `GlobalCupertinoLocalizations`.
- Kiểm tra:
  - menu chọn chữ và bộ chọn ngày giờ hiện tiếng Việt;
  - không có chỗ nào bị đổi định dạng ngày hay số ngoài ý muốn (app có hàm định dạng riêng, phải giữ nguyên);
  - toàn bộ test vẫn qua. Test nào đang tìm chữ tiếng Anh của hệ thống thì sửa cho đúng.

## Việc 2: bảng thuật ngữ chuẩn (tài liệu, chưa sửa code)

Mục tiêu: mỗi khái niệm chỉ dùng một từ trong toàn app. Sau này dịch sang tiếng khác thì dịch theo bảng này.

1. Quét toàn bộ chữ trong `mobile/lib` và `firebase/functions/src`. Tìm các chỗ cùng một ý mà đang dùng nhiều từ khác nhau. Ví dụ cần soi:
   - Nhà / Gia đình / Sổ gia đình
   - Dòng họ / Họ / Họ tộc
   - Quản trị / Trưởng / Chủ nhà
   - Thành viên / Người / Người nhà
   - Xoá / Bỏ / Gỡ
   - Lưu / Xong / Cập nhật
   - Mời / Mã mời / Mã tham gia
   - Đăng nhập / Vào
   - Két / Két sắt / Kho giấy tờ
   - Nhắc / Nhắc nhở / Lời nhắc
2. Với mỗi nhóm, ghi:
   - các từ đang dùng, mỗi từ dùng ở bao nhiêu chỗ, kèm vài ví dụ `file:dòng`;
   - từ đề xuất chọn và lý do;
   - nghĩa tiếng Anh dự kiến.
3. Có một phần riêng cho các khái niệm không dịch thẳng được, ghi cách xử lý khi có bản tiếng Anh:
   - **Xưng hô:** bác, chú, cậu, cô, dì, thím, mợ, anh họ, cháu nội, cháu ngoại... Tiếng Anh gộp nhiều từ thành một, nên phải xử lý bằng logic chứ không thay chữ.
   - Giỗ, âm lịch, đời, chi, trưởng họ, nhà thờ họ, tảo mộ, khuyến học, quỹ họ, văn khấn.
4. Lưu thành `docs/thuat-ngu.md`. Đưa người dùng duyệt trước, chưa sửa chữ trong code.

## Việc 3 (sau khi người dùng duyệt bảng): sửa chữ theo bảng

- Đổi các từ lệch sang từ đã chốt. Mỗi khu vực một commit.
- Không đổi ý nghĩa, không viết lại câu nếu không cần.
- Sửa test tìm theo chữ cho khớp.

## Để sau, chưa làm

- Chuyển chữ sang `.arb` để làm bản tiếng Anh. Chỉ làm khi người dùng yêu cầu.

## Quy tắc giữ nguyên

- Tiếng Việt đơn giản, không emoji.
- Chế độ người cao tuổi chữ không xuống dòng.
- Không thay đổi giao diện ngoài chữ.

## Kiểm tra trước khi báo xong

- `flutter analyze lib test`: không có `error` hay `warning`.
- `flutter test`: chạy toàn bộ, phải qua hết.
- Nếu có sửa `firebase/functions`, chạy test functions:

  ```bash
  cd firebase && npx --prefix functions firebase emulators:exec --only firestore,auth --project demo-familyhub "cd functions && npx vitest run --no-file-parallelism"
  ```
- Push nhánh sau mỗi việc và báo. Không tự gộp vào main.
