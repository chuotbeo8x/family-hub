# Bàn giao: đồng bộ Firebase (cập nhật 2026-12-06)

Tài liệu này dành cho phiên làm việc tiếp theo, để làm tiếp từ đúng chỗ dừng mà không cần lịch sử trò chuyện.

## 1. Tình trạng

| Phần | Kế hoạch | Tình trạng |
|---|---|---|
| Phần 1: đồng bộ gia đình | `docs/superpowers/plans/2026-12-04-dong-bo-firebase.md` | Xong, đã kiểm tra tổng, đã build bản thử |
| Phần 1.5: vá sau kiểm tra | `docs/superpowers/plans/2026-12-04-dong-bo-1-5.md` | **Xong** (đã merge `main`) |
| Tài khoản & Hồ sơ | `docs/superpowers/plans/2026-12-05-tai-khoan-ho-so.md` | **Xong** (669 test Flutter, đã merge `main`) |
| Phần 2: Dòng họ | `docs/superpowers/plans/2026-12-04-dong-bo-dong-ho.md` | **Xong** (795 test Flutter + 81 test luật Firestore, không thêm cảnh báo mới; commit `04bcfb3`) |
| Phần 3: Thông báo đẩy | `docs/superpowers/plans/2026-12-06-thong-bao-day.md` | **Xong** (842 test Flutter + 79 test luật Firestore + 35 test Cloud Functions, không thêm cảnh báo mới; sẽ merge main) |
| Phần 4: Ảnh, web, Két | `docs/superpowers/plans/2026-12-06-anh-web-ket.md` | **Đã duyệt** (chọn A cho tất cả; làm sau Phần 3 trên nhánh `claude/anh-web-ket`) |

Các commit của phần 1.5 (nhánh `claude/wonderful-sagan-es6zcz`, đã merge vào `main`):

| Bước | Nội dung | Commit |
|---|---|---|
| 1 | Đặt và huỷ nhắc giờ theo dữ liệu từ máy khác; mã nhắc thuốc ngẫu nhiên | 9f7e4d0 |
| 2 | Người vào nhà hiện trong danh sách thành viên (`cm_<uid>`); máy không được gửi thì lấy bản server khi mở lại | e9f9e60, fbad9bf |
| 3a | Quỹ họ và khuyến học không còn gửi vào `families/` (`retiredFromFamily`) | c2106d1 |
| 3 | Hồ sơ người trong gia đình (`persons`, chỉ thêm/sửa) và ngân sách gia đình (`familySubKey`) | 20f5e2f, 046aba4 |
| 4 | Mở app lúc mất mạng vẫn gửi được, nhờ shadow đã lưu | 8402794 |

Số test lúc dừng: 565, tất cả đều qua.

### Ba lựa chọn người dùng đã chốt cho Dòng họ
1. Quản trị và biên tập chi được tạo mã mời. Có mã là vào luôn, không chờ duyệt.
2. Người trong nhà không tự vào họ theo nhau. Mỗi người tự nhập mã.
3. Chỉ gửi lên phía của họ đó. Họ nội gửi bên nội, bản thân và vợ/chồng. Họ ngoại thì ngược lại.

Kế hoạch Dòng họ đã viết theo đúng ba lựa chọn này. Phần sửa kế hoạch (Task 1 thu gọn về bật phạm vi `clan` + `spaceSubKey` và ghi "Đã chốt" mục "Cần bạn quyết định") đã hoàn tất triển khai cùng toàn bộ Phần 2 Dòng họ (commit `04bcfb3`).

### Kết quả Phần 3 (Tasks 1–10 trên `claude/thong-bao-day`, commit `47ba7f9`)
- Dựng `firebase/functions` (Node 22, TypeScript, vùng `asia-southeast1`) + thư viện lịch âm `lunar.ts` (Hồ Ngọc Đức GMT+7, quy đổi an toàn ngày thiếu/tháng nhuận).
- Khoá `directMessages` lọc theo `participantIds` (`QueryFilter` + luật Firestore) + tự chuyển an toàn DM cũ từ `familyMessages` sang `directMessages` + mở luật `users/{uid}/devices/{deviceId}`, `sosAlerts`, khoá `sentReminders`.
- Chuyển kiểm tra mã mời sang callable `redeemFamilyInvite` / `redeemClanInvite` / `redeemSeniorInvite` + xử lý lỗi offline/chưa deploy không treo spinner và không tạo nhà/họ ngầm.
- Mở lại `"Máy của ông bà"` dùng Custom Token (`signInWithCustomToken`, gắn `senior_<familyId>_<id>`, hỗ trợ `targetPersonId`).
- Đăng ký/xoá FCM token theo máy tại `users/{uid}/devices/{deviceId}` (xoá trước khi đăng xuất, Dùng thử không gửi token) + tách xin quyền thông báo ra khỏi lúc mở app.
- SOS tức thì qua `families/{fid}/sosAlerts/{id}` + `onSosAlertCreated` (bỏ qua Giờ yên tĩnh và công tắc thông báo) + màn `IncomingSosAlertScreen`.
- Triggers sự kiện 9 kênh (`onFamilyMessageCreated`, `onDirectMessageCreated`, `onClanMessageCreated`, `onEventInvitationCreated`, `onTaskWritten`, `onFamilyMemberJoined`, `onClanMemberJoined`) + mặc định ẩn nội dung DM trên màn khoá.
- Nhắc giỗ âm lịch & hạn xe (30/7/1 ngày) lúc `07:30` giờ Việt Nam với `sentReminders` chống trùng + nhắc hạn giấy tờ Két cục bộ dải `1.2B`.
- Deep link mở đúng màn hình cho 9 loại thông báo (`NotificationDeepLinkRouter`) + Cài đặt bật/tắt từng loại với SOS luôn bật.
- **Kiểm thử sau commit `47ba7f9`:** Flutter `842 tests passed` (`All tests passed!`), `flutter analyze lib` có `0` cảnh báo/lỗi mới (chỉ giữ 63 baseline info sẵn có), Firestore rules `3 files, 79 tests passed`, và Cloud Functions `5 files, 35 tests passed`.

## 2. Cách làm tiếp

1. Kiểm tra và cài đặt môi trường theo Mục 3 (`flutter`, Android SDK, Node 22 và Java cho Firebase Emulator).
2. **Phần 3 (Thông báo đẩy) đã hoàn tất** (Tasks 1–10 trên `claude/thong-bao-day`, commit `47ba7f9`): việc còn lại của Phần 3 là gộp fast-forward vào `main`, push cả `claude/thong-bao-day` và `main`, build APK v8 mới và triển khai đồng thời `functions`, `firestore:rules`, `firestore:indexes` lên dự án `gia-ky` theo Mục 6 trước khi thử trên điện thoại.
3. **Bước tiếp theo — Phần 4 (Ảnh, Web và Két):** triển khai theo `docs/superpowers/plans/2026-12-06-anh-web-ket.md` trên nhánh mới `claude/anh-web-ket` tách từ `main` (sau khi Phần 3 đã gộp vào `main`). Làm lần lượt từng task (mỗi task 1 agent mới làm, 1 agent mới kiểm tra; xong toàn nhánh thì kiểm tra tổng bằng model mạnh nhất, vá một lượt, cập nhật tài liệu, merge vào `main`, push, build APK v8 và build web `flutter build web --release`). Lưu sổ tiến độ tại `.superpowers/sdd/2026-12-06-anh-web-ket/progress.md`.

Chọn model:
- Làm từng bước và kiểm tra từng bước: **Sonnet** (theo yêu cầu người dùng).
- Kiểm tra tổng cuối mỗi phần và viết kế hoạch mới: model mạnh nhất.
- Người điều hành không tự sửa code. Chỉ giao việc, đọc báo cáo, quyết chỗ chưa rõ (ghi "Ruling" vào sổ) và ghi tiến độ.

## 3. Cài môi trường (phiên mới)

Flutter và Android SDK của phiên trước nằm trong thư mục tạm, nên đã mất. Cần cài lại:
- **Flutter 3.50.1** (stable, revision ae9b586f34): `git clone -b stable https://github.com/flutter/flutter.git` vào thư mục tạm, checkout đúng tag `3.50.1` nếu cần, rồi `export PATH=<thư mục>/flutter/bin:$PATH`.
- **Android SDK** (chỉ cần để build APK): cài cmdline-tools, rồi `flutter config --android-sdk <đường dẫn>`. Java có sẵn trong container.
- **Chạy test:** `cd mobile && flutter pub get && flutter test`. Phải in "All tests passed".
- **Test luật Firestore** (khi sửa `firebase/firestore.rules`): `cd firebase && npm install && npm test`. Lệnh này cần Java cho emulator.
- **Build & test Cloud Functions** (khi sửa `firebase/functions/`): `cd firebase/functions && npm install && npm run build && npm test`. Lệnh này cần Node 22 và Java cho emulator.

## 4. Quy tắc dự án

- Chỉ commit khi toàn bộ `flutter test` (trong `mobile/`) in "All tests passed".
- Không chạy `dart format` cho file có sẵn.
- `flutter analyze lib`: không thêm cảnh báo mới. Các cảnh báo đã chấp nhận:
  - các deprecation của material.dart;
  - `unnecessary_import` ở `kinship_lookup_screen.dart:5` và `vault_screen.dart:2`.
- Chữ trên giao diện:
  - tiếng Việt đơn giản, không emoji;
  - ở chế độ người cao tuổi, chữ không xuống dòng;
  - nút xoá có viền đỏ;
  - menu "⋮" mở bottom sheet.
- Dữ liệu cá nhân, dòng họ, Két, dữ liệu dùng thử và demo không bao giờ lên `families/`.
- Commit viết bằng tiếng Việt rõ ràng theo từng bước hoặc từng task; không thêm dòng `Claude-Session` giả.
- Push: `git push -u origin <nhánh làm việc>`.
- Build bản cho người dùng (chỉ bản v8, khoảng 33 MB):
  `flutter build apk --release --split-per-abi --target-platform android-arm64 --obfuscate --split-debug-info=build/symbols`
  Gửi file `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`. Không gửi bản gộp (94 MB).
- Firebase:
  - project `gia-ky`, gói `com.giaky.familyhub`;
  - khoá ký thử `mobile/android/app/familyhub-dev.jks`, mật khẩu `familyhub-dev`, alias `familyhub`.

## 5. Sổ theo dõi phần 1.5 (chép vào `progress.md`)

```
# SDD ledger — plan: docs/superpowers/plans/2026-12-04-dong-bo-1-5.md
Task 1: complete (a9c181c..9f7e4d0)
Task 2: complete (9f7e4d0..fbad9bf)
Task 3a: complete (5e65c56..c2106d1)
Task 3: complete (c2106d1..046aba4)
Task 4: complete (046aba4..8402794)
Next: Task 5 (BASE = HEAD hiện tại), then Task 6.

Rulings:
- Phase-1 leak: fundCampaigns/fundEntries/scholarshipRounds/scholarshipSubmissions had no spaceOwner and synced into families/. Fixed by Task 3a (clan scope + retiredFromFamily, no DeleteOp).
- clearFamilyData no longer wipes fund/scholarship (now clan-scoped); Phần 2 clearClanData handles clan wipe.
- Non-writable routes (e.g. spaceSettings on non-admin) take the server copy on pull.
- persons: upsertOnly; deleted/merged persons kept in shadow so they don't come back; only persons in the family member list are sent; the user's own record (with phone) is sent by design.
- Offline start: push allowed before first pull only when a saved shadow exists; routes absent from the saved shadow wait for the first pull. sync_resilience_test "mất mạng lúc mở lại" updated to this behaviour.
- T5 store test: only via MemoryKeyValueStore + migrateSyncKeys (sqflite not testable in flutter test). T5 must pass the new sync store to the engine.

Minor deferred (để kiểm tra tổng của 1.5 phân loại):
- T1: _scheduleTaskReminder/_scheduleEventReminder futures not catchError'd; duplicate alarmId in one remote list.
- T2: members event during in-flight fetch dropped; _membersFetching cleared across stop/start; stale cm_* after watch outage; silent members fetch errors; a hand-deleted cm_* member comes back (hide delete for cm_* in UI).
- T3a: fundAccount still reset by clearFamilyData while fund records stay.
- T3: persons stay on server forever (upsertOnly); _familyPersonIds needs full JSON; undo treats categoryBudgets as one value; kept shadow persons never pruned.
- T4: counter (pillsLeft) can double-count if app is killed inside the 8 s commit window (more likely when offline); a non-offline pull error is hidden behind "offline" after a pre-pull push; no test for a pull reading the server while queued writes are in flight; crash inside _clearLocal between data save and forgetShadow can queue mass DeleteOps (pre-existing).
```

## 6. Việc người dùng cần làm trên Firebase

- **Cần làm ngay (BẮT BUỘC trước khi thử Phần 3 trên điện thoại với APK v8 mới):**
  1. Kiểm tra dự án `gia-ky` đã bật gói **Blaze** (kèm cảnh báo ngân sách trên Google Cloud Billing), bật **Cloud Functions**, **Firebase Cloud Messaging API (V1)** và **IAM Service Account Credentials API (`iamcredentials.googleapis.com`)** cùng vai trò **Service Account Token Creator** cho tài khoản dịch vụ runtime của Cloud Functions (phục vụ Custom Token `"Máy của ông bà"`).
  2. **PHẢI deploy đồng thời `functions`, `firestore:rules` và `firestore:indexes` CÙNG LÚC với cài APK v8 mới** (do kiểm tra mã mời đã chuyển sang hàm callable và luật cũ trên `invites`/`clanInvites` bị khoá; **APK cũ sẽ không vào nhà/họ bằng mã mời được nữa**):
     - `cd firebase/functions && npm ci && npm run build`
     - `cd .. && npx firebase login && npx firebase deploy --only functions,firestore:rules,firestore:indexes --project gia-ky`
- **Trước phần 4:** bật Storage và đăng ký app web.
