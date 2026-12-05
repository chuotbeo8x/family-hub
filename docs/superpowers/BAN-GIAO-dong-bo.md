# Bàn giao: đồng bộ Firebase (tạm dừng 2026-12-04)

Tài liệu này dành cho phiên làm việc tiếp theo, để làm tiếp từ đúng chỗ dừng mà không cần lịch sử trò chuyện.

## 1. Tình trạng

| Phần | Kế hoạch | Tình trạng |
|---|---|---|
| Phần 1: đồng bộ gia đình | `docs/superpowers/plans/2026-12-04-dong-bo-firebase.md` | Xong, đã kiểm tra tổng, đã build bản thử |
| Phần 1.5: vá sau kiểm tra | `docs/superpowers/plans/2026-12-04-dong-bo-1-5.md` | **Xong** (đã merge `main`) |
| Tài khoản & Hồ sơ | `docs/superpowers/plans/2026-12-05-tai-khoan-ho-so.md` | **Xong** (669 test Flutter, đã merge `main`) |
| Phần 2: Dòng họ | `docs/superpowers/plans/2026-12-04-dong-bo-dong-ho.md` | **Xong** (795 test Flutter + 81 test luật Firestore, không thêm cảnh báo mới; commit `04bcfb3`) |
| Phần 3: Thông báo đẩy | `docs/superpowers/plans/2026-12-06-thong-bao-day.md` | **Đang triển khai** (đã duyệt, chọn A cho tất cả; nhánh `claude/thong-bao-day`) |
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

## 2. Cách làm tiếp

1. Kiểm tra và cài đặt môi trường theo Mục 3 (`flutter`, Android SDK, Node 22 và Java cho Firebase Emulator).
2. **Trước khi thử Phần 2 trên điện thoại:** đưa bản `firebase/firestore.rules` mới nhất lên dự án `gia-ky` theo Mục 6.
3. **Phần 3 (Thông báo đẩy):** đã duyệt `docs/superpowers/plans/2026-12-06-thong-bao-day.md` và chốt Lựa chọn A cho cả 4 mục; triển khai lần lượt từng task trên nhánh `claude/thong-bao-day` (mỗi task 1 agent mới làm, 1 agent mới kiểm tra; xong toàn nhánh thì kiểm tra tổng bằng model mạnh nhất, vá một lượt, cập nhật tài liệu, merge vào `main`, push và build APK v8). Lưu sổ tiến độ tại `.superpowers/sdd/2026-12-06-thong-bao-day/progress.md`.
4. **Phần 4 (Ảnh, Web và Két):** chỉ bắt đầu **sau khi Phần 3 đã gộp vào `main`**. Tạo nhánh mới `claude/anh-web-ket` từ `main`, làm lần lượt từng task theo `docs/superpowers/plans/2026-12-06-anh-web-ket.md`, kiểm tra tổng bằng model mạnh nhất, vá một lượt, cập nhật tài liệu, merge vào `main`, push, build APK v8 và build web (`flutter build web --release`). Lưu sổ tiến độ tại `.superpowers/sdd/2026-12-06-anh-web-ket/progress.md`.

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

- **Cần làm ngay (trước khi thử trên điện thoại):** đưa bản luật `firebase/firestore.rules` mới nhất (đã gồm Phần 1, Tài khoản/Hồ sơ và Phần 2 Dòng họ) lên dự án `gia-ky`.
  - Cách 1: `cd firebase && npx firebase login && npx firebase deploy --only firestore:rules,firestore:indexes --project gia-ky`.
  - Cách 2: dán nội dung `firebase/firestore.rules` vào Console → Firestore → Rules → Publish.
- **Khi đưa Phần 3 lên máy chủ (BẮT BUỘC làm CÙNG LÚC với cài APK v8 mới):** bật gói Blaze, Cloud Functions, Cloud Messaging và `iamcredentials.googleapis.com` (cho Custom Token `"Máy của ông bà"`), rồi deploy đồng thời `functions`, `firestore:rules` và `firestore:indexes` với lúc cài APK v8 mới (APK cũ sẽ không vào nhà/họ bằng mã mời được nữa).
- **Trước phần 4:** bật Storage và đăng ký app web.
