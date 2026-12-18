# Kế hoạch kiểm thử nâng cao (sau Wave 13)

Đến mốc **`08c10cc` (PR #152)**, toàn bộ 13 wave kiểm tra và gia cố cốt lõi đã được gộp vào `main`:
- **Waves 1–12B (Hướng 2):** rà soát và vá toàn bộ phân hệ app Flutter lẫn Firebase (`firestore.rules`, `storage.rules`, Cloud Functions).
- **Wave 13 (Hướng 1):** đưa vào CI 7 kiểm tra bất biến tự động (`mobile/tool/check_invariants.dart`, chạy trong `.github/workflows/ci.yml`), bộ ma trận quyền × không gian và fuzzer trạng thái / sao lưu trên 1 máy đơn lẻ (`mobile/test/wave13_permission_matrix_and_fuzz_test.dart`).

Tài liệu này ghi lại **6 hạng mục kiểm thử nâng cao còn lại** nhằm bịt nốt các lớp lỗi đồng bộ nhiều máy, giao diện đa màn hình, chỉ mục Firestore, dữ liệu đời cũ, hiệu năng quy mô lớn và trình duyệt Web thật.

---

## Tổng quan lộ trình & độ ưu tiên

| Gói | Hạng mục | Trọng tâm phát hiện lỗi | Thư mục / Tệp đích dự kiến |
|---|---|---|---|
| **Gói A (Thực chiến nhất)** | 1. Fuzzer đồng bộ nhiều máy (`Sync Chaos`) | Hồi sinh bản ghi đã xoá, kẹt sync, lệch hội tụ giữa các máy | `mobile/test/sync/` |
| **Gói A (Thực chiến nhất)** | 2. Quét giao diện đa kích cỡ × ngôn ngữ (`UI Monkey Sweep`) | Tràn viền (`RenderFlex overflow`), cắt chữ tiếng Anh, màn trống | `mobile/test/ui_audit/` |
| **Gói A (Thực chiến nhất)** | 3. Chỉ mục Firestore (Invariant #8) & Idempotency Functions | Lỗi `FAILED_PRECONDITION` ở production, gửi trùng push / đếm sai quota | `mobile/tool/check_invariants.dart`, `firebase/functions/tests/` |
| **Gói B (Hoàn thiện dài hạn)** | 4. Dữ liệu đời cũ (`Schema Migration Fixtures`) | Crash hoặc mất dữ liệu / mở nhầm Két khi nạp dữ liệu phiên bản cũ | `test-fixtures/`, `mobile/test/` |
| **Gói B (Hoàn thiện dài hạn)** | 5. Stress test quy mô lớn & hiệu năng | Vòng lặp `O(n²)` khi gia phả 500 người / 1.000 khoản thu chi | `mobile/test/` |
| **Gói C (Phát hành & Bảo mật)** | 6. Web build thật (Browser E2E) & Mutation Check bảo mật | Lỗi IndexedDB/reload, rò `dart:io`, test bảo mật "giả xanh" | `mobile/web/`, `firebase/tests/` |

---

## Chi tiết 6 hạng mục

### 1. Fuzzer đồng bộ nhiều máy (Multi-device Sync Chaos / Convergence Fuzzer)
- **Đã làm (18/12/2026):** `mobile/test/sync/three_devices_chaos_test.dart`, 12 kịch bản × 70 bước chạy cùng `flutter test` (đã chạy thử 450 kịch bản, đến 150 bước): ba máy cùng nhà thêm, sửa, xoá việc và khoản chi, uống thuốc, thêm giấy tờ Két riêng, mất mạng, đứt mạng giữa lúc gửi, tắt rồi mở lại app, gửi theo thứ tự ngẫu nhiên, rồi kiểm 4 bất biến trên. Bất biến 2 theo luật hiện có: sửa đến máy chủ sau thì thắng, nên mục đã xoá chỉ không được quay lại khi không ai sửa nó sau lần xoá hoặc lúc chưa biết lần xoá. Chưa có: đổi vai trò, rời nhà/họ giữa chừng, máy ông bà hoặc người xem họ. Máy giả lập `MemoryRemoteStore` khi mất mạng vẫn nhận thay đổi từ máy khác, khác Firestore thật.
- **Lỗi tìm ra và đã sửa (`SyncEngine`):** (1) dòng sổ xoá tới đúng lúc máy rớt mạng thì bị bỏ, dòng xoá sau dời mốc qua mặt nó, máy giữ mãi mục đã bị xoá ở máy khác; nay dòng đó chờ và được thử lại ở lần gửi sau, còn dòng chờ thì không dời mốc. (2) Khi mốc sổ xoá đi sau mốc route, mở lại app thì phần tải thay đổi xoá luôn bản đã được tạo lại sau lần xoá; nay gặp trường hợp không chắc thì tải hết route đó. Test: `mobile/test/sync/delete_log_recovery_test.dart` và các kịch bản từng bắt lỗi trong bộ thử ba máy.
- **Đã sửa sau (18/12):** máy A xoá một mục khi mất mạng, máy B sửa mục đó nhưng gửi lên sau A, thì mục quay lại. Trước đây A không được báo; nay A hỏi "Mục bạn đã xoá có lại", chọn xoá lần nữa hoặc giữ. Câu hỏi giữ hay bỏ (ở cả hai chiều) được lưu trên máy nên tắt mở lại app vẫn hỏi, chưa trả lời thì không gửi gì đi. Test: `mobile/test/sync/returned_after_delete_test.dart`, `returned_after_delete_prompt_test.dart`, `delete_log_recovery_test.dart`.
Wave 13 hiện mới fuzz trên một instance `FamilyHubState` đơn lẻ. Với kiến trúc đồng bộ offline-first qua `SyncEngine`, lớp lỗi khó thấy nhất xảy ra khi nhiều thiết bị thao tác đồng thời:
- **Kịch bản mô phỏng:**
  - Khởi tạo **2–3 máy** (`admin`, `member`, `senior` hoặc `clan viewer`) dùng chung một `MemoryBackend`.
  - Cho các máy **tạm mất mạng / sửa offline song song**: thêm, sửa, xoá bản ghi cùng ID hoặc khác ID, đổi vai trò thành viên, hoặc rời nhà / rời họ giữa chừng.
  - Gọi `flush()` và pull theo **nhiều thứ tự đảo lộn ngẫu nhiên** (có thể kèm lỗi mạng tạm thời giữa chừng).
- **Bất biến bắt buộc:**
  1. Khi mạng thông và cả 3 máy `flush()` + pull đủ vòng, trạng thái đồng bộ chia sẻ phải **hội tụ khớp nhau**.
  2. Bản ghi đã bị xoá qua `syncDeletes` **tuyệt đối không hồi sinh** trên máy khác.
  3. Không phát sinh vòng lặp đẩy-kéo vô tận (`remote.batches` dừng tăng khi không có sửa đổi mới).
  4. Dữ liệu `Personal` và `localOnly` (`vaultDocs`, `vaultAuditLogs`, `emergencyGrant`, `sosLog`) **không bao giờ rò** từ máy này sang máy khác.

### 2. Quét toàn màn hình × kích cỡ × ngôn ngữ × chế độ Người cao tuổi (UI Monkey Sweep)
Dù logic state đã vững, lỗi thực tế trên thiết bị hay nằm ở bố cục giao diện:
- **Ma trận kiểm tra:**
  - **3 kích cỡ màn hình:** hẹp `360×640`, phổ thông `390×844`, Web/Desktop `1280×800`.
  - **2 ngôn ngữ:** Tiếng Việt (`vi`) và Tiếng Anh (`en` — chuỗi thường dài hơn tiếng Việt).
  - **2 cỡ chữ:** bình thường (`1.0`) và chế độ Người cao tuổi (`textScale 1.6`).
  - **2 trạng thái dữ liệu:** trạng thái rỗng (`0` mục sau onboarding sạch) và trạng thái có dữ liệu mẫu đầy đủ.
- **Điều kiện đạt:**
  - Mở lần lượt mọi tab chính, màn hình con và sheet/dialog phổ biến.
  - **Không phát sinh** `FlutterError`, không lỗi `RenderFlex overflow`, không cắt cụt chữ nút bấm, và không có màn hình trắng do null/index out-of-range khi danh sách trống.
- **Đã làm (18/12/2026):** `mobile/test/ui_audit/ui_sweep_test.dart`, đủ 24 tổ hợp của ma trận trên. Mỗi tổ hợp mở 4 tab của cả ba không gian (cuộn xuống, bấm nút thêm nếu có), rồi 16 màn con (Thu chi, Két, Hộp thư, Tin nhắn, Cài đặt, Quỹ họ, Việc, Kế hoạch, Di sản, Chăm sóc, Bếp, Xe, Học tập, Khuyến học, Gia phả, Hồ sơ thành viên). Chạy riêng, không nằm trong `flutter test` thường (mất khoảng 3 phút):
  `flutter test test/ui_audit/ui_sweep_test.dart --dart-define=UI_SWEEP=true` (thêm `--dart-define=UI_SWEEP_VERBOSE=true` để in đủ chi tiết lỗi).
- **Lỗi tìm ra và đã sửa:** (1) thẻ nhóm ở tab Sổ tay tràn chân 9–41 điểm ảnh ở màn 360 và 390 khi chữ ×1.6 (nhất là tiếng Anh): lưới đặt chiều cao cố định. Nay dùng lưới chung `HubEqualHeightGrid` (`core/widgets/hub_adaptive.dart`), thẻ cùng hàng cao bằng thẻ cao nhất; lưới danh bạ ở màn Người cao tuổi cũng đổi sang. (2) Ở màn rộng từ 1280 trên điện thoại/máy tính bảng, hai danh sách cạnh nhau (danh sách và chi tiết) cùng dùng controller cuộn chính của màn, thanh cuộn kéo được báo lỗi khi cuộn và có thể lỗi khi kéo thanh (Bếp, Hộp thư, Chăm sóc, Két, Học tập, Di sản, Khuyến học). Nay những danh sách đó chỉ hiện thanh cuộn để nhìn (`_HubDesktopScrollBehavior` trong `app/app_root.dart`).
- **Chưa phủ:** bật hẳn chế độ Người cao tuổi (màn riêng), sheet và hộp thoại mở từ từng dòng, màn của tài khoản xem họ.

### 3. Đối chiếu truy vấn Firestore ↔ `firebase/firestore.indexes.json` (Invariant #8) & Idempotency cho Cloud Functions
- **Đã làm (18/12/2026):** truy vấn của Cloud Functions được ghi lại khi chạy test và so với tệp chỉ mục (`npm run test:indexes`, chạy cùng `npm test`); truy vấn đồng bộ của app kiểm ở bất biến 8; test gọi lặp ở `firebase/functions/tests/idempotency.test.ts`. Truy vấn trong `src/` mà chưa test nào chạy tới thì bước so chỉ mục chưa thấy.
- **Invariant #8 (bổ sung vào `mobile/tool/check_invariants.dart`):**
  - Quét các truy vấn Firestore có kết hợp `.where(...)` trên nhiều trường hoặc `.where(...)` + `.orderBy(...)` trong cả `mobile/lib/` lẫn `firebase/functions/src/`.
  - Đối chiếu tự động với `firebase/firestore.indexes.json` để chặn lỗi kinh điển: emulator chạy xanh nhưng production báo `FAILED_PRECONDITION: The query requires an index`.
- **Kiểm thử chạy lặp (Idempotency) trong `firebase/functions/tests/`:**
  - Cloud Functions kích hoạt theo mô hình *at-least-once* (một event hoặc yêu cầu mạng có thể được giao lặp lại).
  - Bổ sung test gọi lặp **2 lần liên tiếp cùng sự kiện / cùng tham số** cho các trigger thông báo đẩy, hàm dùng mã mời (`uses`, `maxUses`), và hàm cập nhật bộ đếm `userUsage` — đảm bảo không gửi trùng push, không trừ quá giới hạn hoặc làm âm bộ đếm.

### 4. Kiểm thử tương thích dữ liệu đời cũ (Schema Migration Fixtures)
Thư mục `test-fixtures/` hiện mới có `lunar_anniversary_cases.json`; cần lưu thêm các bản chụp JSON đại diện cho dữ liệu thực tế qua các phiên bản app cũ:
- Dữ liệu dùng cờ cũ (`paidThisMonth` chưa có `paidMonth`).
- Bản sao lưu `exportBackupJson` từ các wave trước Wave 11 / Wave 12 (thiếu các trường mới như `vaultMeta` hoặc cấu trúc nhánh/mẹ cũ).
- Dữ liệu tài khoản đang dở onboarding hoặc chỉ mới gia nhập Dòng họ mà chưa gắn Gia đình cloud.
- **Khẳng định:** nạp qua `importBackupJson` và khởi tạo storage không crash, giữ nguyên dữ liệu cũ hợp lệ, không tự mở khoá AppLock / Két, và không ghi đè mất cloud identity.

### 5. Stress test quy mô lớn & hiệu năng (Scale & Performance)
- **Đã làm (18/12/2026):** `mobile/test/scale/scale_test.dart` (dữ liệu dựng ở `scale_fixture.dart`), chạy cùng `flutter test`, khoảng 15 giây. Đo trên máy cloud với 500 / 1.000 / 2.000 người rồi sửa 4 chỗ chậm:
  - Xếp việc (`groupTasks`, tài liệu cũ gọi là `tasksGrouped()`): ngày tới của mỗi việc bị tính lại trong mỗi lần so sánh; 500 việc mất ~200 ms, nay ~30 ms.
  - Xưng hô (`relativeRelationFor`, `kinshipCall`): mỗi dòng danh sách dựng lại bảng cha con, vợ chồng của cả cây; 2.000 người mất ~2,3 giây cho cả danh sách, nay vài mili giây. Bảng giữ trong `kinshipGraph()`, cây đổi (số `revision` của gia phả tăng) thì dựng lại.
  - Tìm người theo mã (`findMember`) quét cả danh sách; nay có bảng tra, mỗi lần trúng đều kiểm lại nên bảng cũ không trả sai người. Gộp từ máy khác (`mergeRemote`) cũng tra một lượt.
  - Cây gia phả và thứ tự in: mỗi ô quét cả danh sách tìm con, vợ chồng, con nuôi, số người dưới nhánh; nay dựng bảng tra một lần mỗi lần vẽ (`marriagesLookup`, `adoptedLookup`, `childrenByParentId`).
  - Bộ test so từng kết quả của cách mới với cách cũ (thứ tự việc ở nhiều mốc giờ, thứ tự in gia phả, đời vợ, con nuôi, số người dưới nhánh, xưng hô trước và sau khi đổi cây), đặt mức trần thời gian rộng, và so dữ liệu gấp 4 không được chậm gần gấp 16 (bỏ bảng xưng hô thì test này đỏ). Dữ liệu hỏng (cha con thành vòng, tự làm cha mình, cha không tồn tại, tự lấy mình) không làm treo phép tính nào, cây vẫn vẽ.
  - Chưa phủ: vẽ cây 500 người mở hết mất khoảng 2 giây trong máy test (tăng theo số người, không theo bình phương; app mở sẵn gập nhánh khi cây lớn); thời gian thật trên Android tầm trung và Web IndexedDB không đo được ở máy cloud.

Tạo bộ test đo thời gian chạy ở quy mô gia đình / dòng họ lớn dùng nhiều năm:
- **Quy mô thử:** 500 thành viên gia phả (8–10 đời, có hôn nhân nhiều lần và nhánh phụ), 1.000 khoản thu chi, 500 công việc, 300 thông báo.
- **Chỉ số cần đo & ngưỡng chặn `O(n²)`:**
  - Thời gian `toJson()` / `fromJson()`, `computeInboxNotifications()`, `tasksGrouped()`, dựng bố cục cây gia phả (`PatrilinealTree` / `EgoNetworkGraph`), và tra cứu xưng hô (`RelativeKinshipResolver`).
  - Bảo đảm không xảy ra đệ quy vòng lặp vô hạn hoặc suy giảm bậc bình phương/mũ làm giật trên máy Android tầm trung và Web IndexedDB.

### 6. Chạy thử Web build thật (Browser E2E) & Mutation Check bảo mật
- **Đã làm (18/12/2026), bản web:** `flutter build web --release` dựng được (thử dựng Wasm cũng qua). `dart:io` chỉ được import trong các tệp `*_io.dart`, mà các tệp này đều nạp có điều kiện, nên bản web không gọi nhầm. Máy cloud không có trình duyệt (tải Chromium, Firefox bị chặn), nên chưa mở được bản build trong trình duyệt thật. Phần đó làm tay:
  1. Dựng `flutter build web --release`, mở `build/web` qua một máy chủ tĩnh (ví dụ `npx serve build/web`).
  2. Thêm vài việc, khoản chi, thành viên; bấm F5: dữ liệu còn nguyên (lưu trong IndexedDB).
  3. Mở Két: trên web chỉ thấy thẻ báo Két chỉ mở trên điện thoại, không thấy giấy tờ nào.
  4. Kéo co cửa sổ qua khoảng 360, 768, 1280 điểm ảnh: không tràn chữ, không màn trắng.
- **Đã làm (18/12/2026), nới luật:** `npm run test:mutation` (trong `firebase/`, mất khoảng 45 phút; chạy hai emulator song song thì chia hai nửa bằng `MUTANT_FROM`, `MUTANT_TO`, thử một chỗ bằng `MUTANT_ONLY=...`). Lệnh tự nới lần lượt 214 chỗ trong `firestore.rules` và `storage.rules`: mỗi điều kiện `allow ...: if ...` thành `true`, và thân từng hàm kiểm quyền (như `seniorWritable`, `serverStampedOrDelete`, `isClanMember`) thành `return true`, rồi chạy cả bộ test luật; chỗ nào test vẫn xanh là "sót".
  - Lần đầu sót hơn 20 chỗ: luật đọc của gần như mọi mục trong họ (người ngoài đọc được mà không test nào bắt), luật xoá các mục quỹ và khuyến học, luật cấm ghi gói và số đã dùng, kiểm đợt góp quỹ còn mở (test đợt đã đóng đỏ vì thiếu trường khác, không phải vì đợt đóng), danh sách nhà `familyIds`, và con trỏ rỗng của tài khoản mới. Đã thêm `tests/read_access_rules.test.ts` (ai được đọc gì, chỉ máy chủ ghi gì), `tests/delete_access_rules.test.ts` (ai được xoá gì trong họ) và sửa, thêm test ở `tests/clan_rules.test.ts`. Không có luật nào sai, chỉ thiếu test. Lần chạy cuối: 214 chỗ, 211 bị test bắt, 3 không tính, 0 sót.
  - Còn 3 chỗ không tính, ghi lý do trong `tests/mutation/run.mjs`: hàm `signedIn` của Firestore và của Storage (mọi chỗ dùng đều đọc thêm mã người dùng, chưa đăng nhập là bị chặn sẵn) và luật `update` ảnh họ (emulator Storage xét lần ghi đè theo luật `create`, không bao giờ xét `update`, nên chỉ thử được trên máy chủ thật).
- **Đã làm (18/12/2026), nới quyền trong app:** `dart run tool/mutate_governance.dart` (trong `mobile/`, khoảng 30 phút) lần lượt cho từng hàm quyền trong `governance.dart` trả `true` rồi chạy các test có nhắc tới hàm đó; xong thì trả tệp về như cũ. Cả 23 hàm đều bị test bắt.
- **Chưa phủ:** nới từng vế nhỏ bên trong một điều kiện (mới nới cả điều kiện và cả hàm); kiểm quyền trong mã Cloud Functions; chạy trong trình duyệt thật ở trên.

- **Web Build thật:**
  - Chạy `flutter build web` và mở bản build thật trong trình duyệt (headless Chrome/Playwright hoặc kiểm thủ công có kịch bản).
  - Kiểm chứng những điểm VM test không bao phủ: `IndexedDbKeyValueStore` lưu & đọc lại qua F5/reload, không gọi nhầm `dart:io`, chặn Két an toàn trên Web, và bố cục responsive khi kéo co cửa sổ trình duyệt.
- **Mutation Check cho luật bảo mật:**
  - Định kỳ kiểm chứng chất lượng bộ test bằng cách thử nới lỏng từng điều kiện quan trọng trong `firebase/firestore.rules` (ví dụ: bỏ kiểm `seniorWritable`, mở đọc `vaultDocs`, bỏ `serverStampedOrDelete`) và `governance.dart`, chạy `npm test` + `flutter test` để chắc chắn **100% đột biến bảo mật đều làm test nổ đỏ ngay** (tránh "test giả xanh").

---

## Lệnh kiểm chứng chuẩn khi triển khai các gói trên

```bash
# 1. Kiểm tra tĩnh từ mobile/
dart run tool/check_l10n.dart --base origin/main
dart run tool/check_invariants.dart
flutter analyze --no-fatal-infos

# 2. Chạy test Flutter theo nhóm tương ứng hoặc toàn bộ
flutter test test/sync/
flutter test test/ui_audit/
flutter test

# 3. Chạy kiểm thử Rules & Cloud Functions từ firebase/
npm test
```
