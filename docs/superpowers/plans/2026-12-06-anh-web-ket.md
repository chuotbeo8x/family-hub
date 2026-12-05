# Đồng bộ Firebase, phần 4: Ảnh lên Cloud Storage, Bản Web và Đồng bộ Két mã hoá — Kế hoạch triển khai

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.
>
> **Trình tự & nhánh làm việc:** Chỉ bắt đầu thực hiện **SAU KHI Phần 3 (`claude/thong-bao-day`) đã hoàn tất và gộp vào `main`**. Làm trên nhánh mới `claude/anh-web-ket` tách từ `main`.

**Mục tiêu:** Đồng bộ toàn bộ ảnh của gia đình và dòng họ lên Cloud Storage có nén và xếp hàng khi mất mạng, chạy được ứng dụng trên trình duyệt Web qua Firebase Hosting với ranh giới tính năng rõ ràng, và đồng bộ Két giấy tờ riêng tư bằng mã hoá đầu cuối mà khoá không bao giờ rời khỏi thiết bị.

**Cách làm:** Mọi ảnh (ảnh đại diện, gia phả, khuyến học, nếp nhà, thiết bị, y tế, học tập, hoá đơn quỹ họ) được nén chuẩn cạnh dài 1600px/80% (512px cho ảnh đại diện), xếp hàng gửi khi mất mạng và chỉ lưu chuỗi đường dẫn `'storage:...'` trong Firestore, bảo vệ bằng `firebase/storage.rules` đối chiếu trực tiếp quyền Firestore và dọn ảnh mồ côi an toàn sau cửa sổ hoàn tác. Bản Web tách toàn bộ 17 tệp `dart:io` cùng `local_database.dart` (`sqflite`) và `local_alarm_service.dart` (`flutter_local_notifications`) qua kho lưu trữ IndexedDB cùng lớp hiển thị ảnh thống nhất `HubRemoteImage`, ẩn hoặc báo rõ các mục không hỗ trợ trên trình duyệt. Két giấy tờ nâng cấp sang mã hoá đầu cuối v2 (PBKDF2-HMAC-SHA256 + khoá dữ liệu `DEK` 256-bit ngẫu nhiên + AES-256-GCM bọc cả siêu dữ liệu lẫn tệp ảnh + Mã dự phòng 24 ký tự), chỉ đồng bộ dưới `users/{uid}` và tuyệt đối không lên `families/` hay `clans/`.

**Công nghệ:** Flutter (Android + Web, `firebase_storage`, `flutter_secure_storage`, `image`, `http`, `encrypt`, `pointycastle`, `web`), Firebase Storage Rules v2, Firebase Hosting, Firebase Functions v2 (`firebase/functions` từ Phần 3), `@firebase/rules-unit-testing`, Vitest, `flutter_test`.

**Spec:** Ý chính Phần 4 ở cuối `docs/superpowers/plans/2026-12-04-dong-bo-firebase.md`, mục ảnh đại diện hoãn từ `docs/superpowers/plans/2026-12-05-tai-khoan-ho-so.md:38`, DEC-007/DEC-009/DEC-010 trong `docs/plans/product_decisions_log.md`, yêu cầu chi tiết cho Phần 4 của chủ dự án, và `docs/superpowers/BAN-GIAO-dong-bo.md`.

---

## Quy tắc chung của dự án

- **Điều kiện chạy test & kiểm tra tĩnh:**
  - Chỉ commit khi toàn bộ `cd mobile && flutter test` in `All tests passed!`.
  - Khi sửa `firebase/` hoặc `firebase/functions/`: cả `cd firebase && npm test` (luật Firestore **và** luật Storage trên emulator) lẫn `cd firebase/functions && npm test` đều phải qua hết.
  - Khi làm xong phần Web (Task 8 và Task 9): `cd mobile && flutter build web --release` phải build thành công không lỗi.
  - Không chạy `dart format` cho file có sẵn.
  - `cd mobile && flutter analyze lib`: không thêm bất kỳ cảnh báo hay lỗi mới nào (chấp nhận baseline sẵn có: các deprecation của `package:flutter/material.dart`, và `unnecessary_import` ở `kinship_lookup_screen.dart:5`, `vault_screen.dart:2`).
- **Quy tắc dữ liệu & bảo mật Két:**
  - Dữ liệu Cá nhân và Két (`vaultDocs`, `vaultAuditLogs`, `emergencyGrant`) **không bao giờ** lên `families/` hay `clans/`. Khoá Két (`DEK`, `KEK`, mật khẩu Két, Mã dự phòng) **không bao giờ** lên máy chủ dưới bất kỳ dạng nào.
  - Bản Két chỉ gửi lên máy chủ sau khi đã mã hoá toàn bộ cả siêu dữ liệu (`title`, `docNumber`, `note`, `ownerName`, `expiryDate`) lẫn tệp ảnh trang giấy tờ bằng AES-256-GCM.
  - Bản Dùng thử (`isExploreMode == true`, `family_hub_demo`) không bao giờ gửi ảnh hay dữ liệu lên Storage/Firestore.
  - Không đưa khoá bí mật hay tệp tài khoản dịch vụ vào repo.
- **Quy tắc giao diện:**
  - Tiếng Việt đơn giản, **không emoji**.
  - Chế độ Người cao tuổi: chữ trên nút và nhãn chính giữ một dòng (`hubButtonLabel`, `maxLines: 1`, `softWrap: false`, `overflow: TextOverflow.ellipsis`).
  - Không điền sẵn giá trị giả; dùng một kiểu chọn thống nhất (`HubChoiceChips`, `HubSegmentedBar`); màu chính xanh ngọc (`AppTheme.primaryEmerald`); menu `"⋮"` mở bottom sheet (`showHubActionSheet`); nút xoá/nguy hiểm và cảnh báo mất dữ liệu Két dùng viền đỏ (`hubDangerOutlinedStyle`).
- **Quy tắc quy trình & commit:**
  - Làm tuần tự từng task từ Task 1 đến Task 9 (1 agent mới làm theo TDD -> 1 agent mới kiểm tra `git diff BASE..HEAD`).
  - Ghi tiến độ, quyết định (`Ruling: ...`) và lỗi nhỏ tại `.superpowers/sdd/2026-12-06-anh-web-ket/progress.md`.
  - Commit viết bằng tiếng Việt, không thêm dòng `Claude-Session` giả.

---

## Chỗ dễ sai

1. **Đưa Két hiện tại lên máy chủ mà chưa thay khoá cứng `'family_hub_master_vault_key'` và AES-CBC:** `VaultCryptoService` (`vault_crypto_service.dart:15-43`) hiện suy khoá AES-256 từ chuỗi cứng chung cho mọi máy bằng SHA-256 đơn và dùng AES-256-CBC không MAC; đồng thời `VaultDocument` (`app_state.dart:936-955`) xuất `title`, `docNumber` (số CCCD/hộ chiếu), `note`, `ownerName` dạng chữ thường. Phải nâng cấp lên mật mã v2 (PBKDF2-HMAC-SHA256 + `DEK` 256-bit ngẫu nhiên + AES-256-GCM bọc cả JSON lẫn tệp trang) và di chuyển tệp `.enc` v1 sang v2 trước khi cho phép bật đồng bộ Két.
2. **Xoá ảnh trên Storage ngay lúc bấm nút Xoá làm hỏng nút `"Hoàn tác"` hoặc xoá nhầm ảnh dùng chung:** Hiện 5 màn (`HeritageArticle`, `HomeAppliance`, `MedicalVisit`, `TermResult`, `ScholarshipAward`) dùng `deleteWithUndo` (`hub_components.dart:1281-1301`) cho phép hoàn tác trong 5 giây; ngoài ra `ScholarshipSubmission` và `ScholarshipAward` dùng chung `photoPath` khi duyệt (`app_state.dart:12656`), còn `TermResult` (Gia đình) có thể chuyển vào `ScholarshipSubmission` (Dòng họ) (`education_screens.dart:509-512`). Phải sao chép ảnh sang đường dẫn thuộc đích mới khi nộp/duyệt và chỉ dọn đối tượng Storage sau khi tài liệu trên Firestore thực sự bị xoá/đổi đường dẫn (qua Cloud Function `media_cleanup.ts`, bỏ qua `fundEntries`).
3. **Lưu đường dẫn cache tạm của điện thoại vào Firestore khiến máy khác và bản Web không thấy ảnh:** Cả 8 màn chọn ảnh hiện lưu thẳng `XFile.path` (thư mục cache OS trên Android, URL `blob:` tạm thời trên Web) và gọi `Image.file(File(...))`. Phải chép + nén ảnh vào bộ đệm bền vững + `MediaUploadQueue`, chỉ ghi ref `'storage:...'` lên Firestore và thay toàn bộ `Image.file` bằng widget `HubRemoteImage`.
4. **Bản Web sập ngay lúc mở màn đầu tiên vì `dart:io` và `sqflite`:** `main.dart:53,147` mở `SqliteKeyValueStore` (`sqflite`), `main.dart:192` gọi `refreshLocationAndWeather` (`location_weather_service.dart:71,129` dùng `Platform.is*` + `HttpClient`), `TodayScreen` dòng `40` gọi `Platform.isAndroid`, `FirebaseBootstrap.init()` không truyền `DefaultFirebaseOptions`, còn `VaultCryptoService` dòng `105,121` gọi `Platform.isAndroid` không bọc `kIsWeb`. Phải tách toàn bộ 17 tệp `dart:io` (cùng `local_database.dart` và `local_alarm_service.dart`) qua conditional import trước khi dựng `mobile/web/`.
5. **Quên mật khẩu Két hoặc để lộ khoá Két trên máy tính dùng chung:** Vì khoá không bao giờ rời máy lên máy chủ, nếu người lớn tuổi quên mật khẩu Két trên máy mới sẽ mất vĩnh viễn toàn bộ giấy tờ; còn nếu lưu khoá giải mã xuống `localStorage`/`IndexedDB` trên trình duyệt dùng chung thì người khác có thể đọc trộm. Phải sinh sẵn **Mã dự phòng 24 ký tự / mã QR** ngay lúc bật đồng bộ Két để cất giấy, hiện cảnh báo đỏ rõ ràng, vá lỗi nút `"Mở két khẩn cấp"` ở `vault_screen.dart:911-913` và lỗi tệp tạm `giay_to_*.jpg` sau khi chia sẻ.

---

## Cần người dùng quyết định

1. **Chính sách dùng Két giấy tờ trên bản Web:**
   - **(Khuyên dùng) Lựa chọn A:** **Ẩn Két trên bản Web**, hiện thẻ báo rõ *"Két giấy tờ chỉ mở trên điện thoại để bảo vệ an toàn"* — loại trừ hoàn toàn nguy cơ quên đăng xuất trên máy công cộng hoặc tiện ích mở rộng trình duyệt đọc bộ nhớ Web.
   - **Lựa chọn B:** Cho phép mở Két trên bản Web bằng cách nhập Mật khẩu Két giữ tạm trong RAM, tự khoá sau 5 phút hoặc khi đóng tab, tuyệt đối không lưu khoá xuống trình duyệt.

2. **Cách mở Két trên máy thứ hai (an toàn và dễ dùng cho người lớn tuổi):**
   - **(Khuyên dùng) Lựa chọn A:** Dùng **Mật khẩu Két riêng** (tối thiểu 8 ký tự, độc lập với mật khẩu Google, suy khoá bằng PBKDF2-HMAC-SHA256) **kèm Mã dự phòng 24 ký tự / mã QR** để in hoặc chép cất tủ (khôi phục được Két trên máy mới nếu lỡ quên mật khẩu Két; kèm cảnh báo đỏ ngay lúc bật).
   - **Lựa chọn B:** Chỉ dùng Mật khẩu Két riêng, không tạo Mã dự phòng — gọn hơn 1 bước nhưng quên mật khẩu sẽ mất Két vĩnh viễn.

3. **Phạm vi đồng bộ Két trong Phần 4:**
   - **(Khuyên dùng) Lựa chọn A:** **Chỉ đồng bộ Két riêng theo tài khoản (`users/{uid}`)** — không gửi lên `families/` hay `clans/`, chỉ đúng chủ Két giải mã được (giấy tờ gia đình dùng chung tạm giữ chia sẻ khi xuất/in từng tờ).
   - **Lựa chọn B:** Đồng bộ Két riêng ở Phần 4 và bổ sung phần chia sẻ Két gia đình bằng trao đổi khoá công khai giữa các thành viên ở giai đoạn sau.

4. **Đồng bộ Ảnh đại diện giữa Hồ sơ cá nhân và Cây gia phả Dòng họ:**
   - **(Khuyên dùng) Lựa chọn A:** Chọn 1 ảnh đại diện trong Hồ sơ cá nhân (nén tối đa 512x512px) → tự đồng bộ trong Gia đình (`families/{fid}/media/avatars/...`) và tự cập nhật sang ảnh chân dung `portraitPath` của chính mình trên cây Dòng họ nếu đã nối tài khoản; khi chưa có ảnh giữ vòng tròn chữ cái `PersonMonogramAvatar`.
   - **Lựa chọn B:** Ảnh đại diện hồ sơ chỉ đồng bộ trong Gia đình; ảnh chân dung trên cây gia phả chỉnh riêng.

---

## Tổng hợp đường dẫn Storage, cấu trúc Két và giao diện dùng chung

### Quy ước đường dẫn Cloud Storage (giá trị lưu trong Firestore là `'storage:<đường dẫn>'`)
- Gia đình (`families/{fid}/media/...`):
  - `families/{fid}/media/avatars/{personId}/{fileId}.jpg` (cạnh dài tối đa `512px`, chất lượng `80%`)
  - `families/{fid}/media/heritage/{articleId}/{fileId}.jpg`
  - `families/{fid}/media/appliances/{applianceId}/{fileId}.jpg`
  - `families/{fid}/media/medical/{visitId}/{fileId}.jpg`
  - `families/{fid}/media/education/{termResultId}/{fileId}.jpg`
- Dòng họ (`clans/{cid}/media/...`):
  - `clans/{cid}/media/genealogy/{personId}/{fileId}.jpg` (`portraitPath` và `burialPhotoPath`)
  - `clans/{cid}/media/scholarship/{recordId}/{fileId}.jpg` (tách riêng thư mục hoặc `recordId` giữa `ScholarshipSubmission` và `ScholarshipAward`)
  - `clans/{cid}/media/heritage/{articleId}/{fileId}.jpg`
  - `clans/{cid}/media/fund/{entryId}/{fileId}.jpg` (bất biến, **cấm xoá** trong `storage.rules`)
- Két riêng tư mã hoá đầu cuối (`users/{uid}/vault/...`):
  - Storage: `users/{uid}/vault/{docId}/{pageId}.enc` (nhị phân `application/octet-stream`: nonce 12 byte + ciphertext + authTag 16 byte)
  - Firestore: `users/{uid}/vaultMeta/keyBundle` (chứa `saltBase64`, `iterations`, `wrappedDekByPassphrase`, `wrappedDekByRecovery`, `version: 2`, tuyệt đối KHÔNG chứa `DEK` hay mật khẩu) và `users/{uid}/vaultDocs/{docId}` (`version: 2`, `updatedAtIso`, `deleted: bool`, `envelopeIvBase64`, `envelopeCipherBase64`, `envelopeTagBase64`).

### Tên kiểu và giao diện Dart dùng chung giữa các Task
- Ảnh & Storage: `isStorageRef`, `extractStoragePath`, `toStorageRef` (`media_refs.dart`); `CompressedImage`, `MediaCompressService` (`media_compress_service.dart`); `MediaUploadTask`, `MediaUploadQueue` (`media_upload_queue.dart`); `MediaLocalCache` (`media_local_cache.dart`); `StorageBackend`, `FirebaseStorageBackend`, `MemoryStorageBackend` (`storage_backend.dart`); `CloudMediaService` (`cloud_media_service.dart`); `HubRemoteImage` (`mobile/lib/core/widgets/hub_remote_image.dart`).
- Két v2: `VaultWrappedKeyBundle`, `VaultEncryptedBytes`, `VaultCryptoV2` (`mobile/lib/core/security/vault_crypto_v2.dart`); `VaultKeyStorage` (`mobile/lib/core/security/vault_key_storage.dart`); `VaultFileStore` (`mobile/lib/core/security/vault_file_store.dart`); `CloudVaultSyncService` (`mobile/lib/core/cloud/cloud_vault_sync_service.dart`).
- Web & đa nền tảng: `createPlatformKeyValueStore` (`local_database_factory.dart`), `IndexedDbKeyValueStore` (`local_database_web.dart`), `createPlatformAlarmService` (`local_alarm_service_factory.dart`), `NoopLocalAlarmService` (`noop_local_alarm_service.dart`), `PlatformFileShare` (`platform_file_share.dart`), `PlatformCapabilities` (`platform_capabilities.dart`).

---

## Danh sách các Task

### Task 1: Nén ảnh chuẩn & Hàng đợi tải ảnh khi mất mạng

**Files:**
- Create:
  - `mobile/lib/core/media/media_refs.dart`
  - `mobile/lib/core/media/media_compress_service.dart`
  - `mobile/lib/core/media/media_upload_queue.dart`
  - `mobile/lib/core/media/media_local_cache.dart`
  - `mobile/lib/core/media/media_local_cache_io.dart`
  - `mobile/lib/core/media/media_local_cache_web.dart`
- Modify:
  - `mobile/pubspec.yaml` (thêm gói `image` thuần Dart để nén đồng nhất cả trên Android & Web)
- Test:
  - `mobile/test/media/media_compress_queue_test.dart` (Create)

**Interfaces:**
- Produces trong `media_refs.dart`: `isStorageRef(String? raw)`, `toStorageRef(String storagePath)`, `extractStoragePath(String ref)`, `isLocalCacheRef(String? raw)` (`'local_media:<mediaId>'`).
- Produces trong `media_compress_service.dart`:
  - `class CompressedImage { final Uint8List bytes; final int width; final int height; }`
  - `class MediaCompressService { Future<CompressedImage> compress(Uint8List rawBytes, {int maxLongEdge = 1600, int quality = 80}); }`
- Produces trong `media_upload_queue.dart`:
  - `class MediaUploadTask` (`mediaId`, `spaceScope`, `spaceId`, `storagePath`, `recordCollection`, `recordId`, `fieldName`, `attemptCount`, `createdAtIso`)
  - `class MediaUploadQueue` (đọc/ghi qua `LocalKeyValueStore` của `syncStore`, không sao lưu sang máy khác): `enqueue(MediaUploadTask)`, `pending()`, `markCompleted(String mediaId)`, `clearForScope(String spaceScope, String spaceId)`, `clearAll()`.

- [ ] **Step 1:** Viết test hỏng trong `mobile/test/media/media_compress_queue_test.dart`:
  - `test('nén ảnh 3000x2000 về cạnh dài tối đa 1600px, giữ đúng tỷ lệ, chất lượng ~80% và kích thước byte giảm mạnh')`
  - `test('ảnh nhỏ hơn 1600px giữ nguyên kích thước; avatar nén về tối đa 512px')`
  - `test('MediaUploadQueue lưu bền vững qua khởi động lại store và xoá sạch theo scope khi rời nhà/rời họ')`
  - `test('MediaLocalCache lưu, đọc và xoá được byte ảnh theo mediaId qua Memory/IO')`
- [ ] **Step 2:** Chạy `cd mobile && flutter test test/media/media_compress_queue_test.dart`. Mong đợi FAIL.
- [ ] **Step 3:** Thêm gói `image` vào `mobile/pubspec.yaml`, viết `media_refs.dart`, `media_compress_service.dart`, `media_upload_queue.dart` và `media_local_cache*.dart`.
- [ ] **Step 4:** Chạy toàn bộ `cd mobile && flutter test && flutter analyze lib`. Mong đợi PASS hết.
- [ ] **Step 5:** Commit `Ảnh Storage: nén ảnh 1600px và hàng đợi tải lên khi mất mạng`.

---

### Task 2: Luật Cloud Storage (`firebase/storage.rules`) & kiểm thử bằng Emulator

**Files:**
- Create:
  - `firebase/storage.rules`
  - `firebase/tests/storage_rules.test.ts`
- Modify:
  - `firebase/firebase.json` (thêm `"storage": { "rules": "storage.rules" }` và `"emulators.storage": { "host": "127.0.0.1", "port": 9199 }`)
  - `firebase/package.json` (cập nhật script `"test"` chạy `firebase emulators:exec --only firestore,storage --project demo-familyhub "vitest run"`)

**Quy định luật trong `firebase/storage.rules` (`rules_version = '2'; service firebase.storage`):**
- Đọc trạng thái thành viên trực tiếp từ Firestore qua `firestore.exists` / `firestore.get`:
  - **`families/{fid}/media/{category}/{recordId}/{file}`**:
    - `allow read: if signedIn() && isFamilyMember(fid);`
    - `allow create, update, delete: if signedIn() && isFamilyMember(fid) && familyLevel(fid) != 'senior' && (request.resource == null || isImageUpload());` (`isImageUpload()`: `request.resource.size <= 5 * 1024 * 1024 && request.resource.contentType.matches('image/.*')`; khớp `firestore.rules:204` chặn `senior` sửa `persons`).
  - **`clans/{cid}/media/{category}/{recordId}/{file}`**:
    - `allow read: if signedIn() && isClanMember(cid);`
    - `allow create, update`: chỉ cho thành viên hợp lệ kèm `isImageUpload()`:
      - `category == 'genealogy'`: `hasClanDuty(cid, 'secretary')` hoặc (`clanLevel(cid) == 'manager'` và `personInMyClanBranch(cid, recordId)`) hoặc (`isNonViewerClan(cid)` và `(recordId == clanPersonId(cid) || isChildOfMyClanPerson(cid, recordId))`).
      - `category == 'scholarship'`: `hasClanDuty(cid, 'scholarship')`, hoặc (`isNonViewerClan(cid)` khi `recordId` là hồ sơ khuyến học chưa duyệt của chính mình: `firestore.exists(/databases/(default)/documents/clans/$(cid)/scholarshipSubmissions/$(recordId))` có `submittedById == clanPersonId(cid) && status != 'approved'`, hoặc khi tạo mới cùng lúc nộp dùng tiền tố `recordId.matches('^sub_' + request.auth.uid + '_.*')`).
      - `category == 'heritage'`: `hasClanDuty(cid, 'rites')`.
      - `category == 'fund'`: `hasClanDuty(cid, 'treasurer')` hoặc `hasClanDuty(cid, 'scholarship')`.
    - `allow delete`:
      - `category == 'genealogy'` và `category == 'heritage'`: điều kiện giống `create`/`update`.
      - `category == 'scholarship'`: `hasClanDuty(cid, 'scholarship')`, hoặc thành viên `isNonViewerClan(cid)` chỉ trên `scholarshipSubmissions/$(recordId)` của chính mình chưa `'approved'` (KHÔNG bao giờ cho thành viên thường xoá ảnh `aw_*` của Bảng Vàng hay hồ sơ của người khác!).
      - **`category == 'fund'`: `allow delete: if false;`** (khớp 100% quy tắc sổ quỹ không xoá).
  - **`users/{uid}/vault/{docId}/{file}`**:
    - `allow read, write: if signedIn() && request.auth.uid == uid && (request.resource == null || (request.resource.size <= 15 * 1024 * 1024 && request.resource.contentType == 'application/octet-stream'));`
  - Mọi đường dẫn khác: từ chối mặc định.

- [ ] **Step 1:** Viết test hỏng trong `firebase/tests/storage_rules.test.ts` (dùng `initializeTestEnvironment` chạy đồng thời Firestore + Storage Emulator):
  - `test('người ngoài nhà bị chặn đọc và ghi families/{fid}/media')`
  - `test('ông bà senior đọc được ảnh nhà, nhưng bị chặn ghi hoặc xoá mọi mục dưới families/{fid}/media')`
  - `test('thành viên họ viewer chỉ đọc; manager đúng chi ghi được genealogy/{personId} chi mình và bị chặn chi khác')`
  - `test('thành viên thường non-viewer tự sửa được ảnh genealogy/{myPersonId}, nhưng bị chặn sửa/xoá ảnh aw_* trên Bảng Vàng và hồ sơ khuyến học của người khác')`
  - `test('thủ quỹ tải được ảnh hoá đơn quỹ lên clans/{cid}/media/fund nhưng KHÔNG xoá được')`
  - `test('tệp không phải ảnh hoặc vượt 5 MB bị Storage rules từ chối')`
  - `test('users/{uid}/vault chỉ chủ tài khoản đọc ghi xoá được tệp mã hoá, người cùng nhà/họ bị chặn')`
- [ ] **Step 2:** Chạy `cd firebase && npm test`. Mong đợi FAIL.
- [ ] **Step 3:** Viết `firebase/storage.rules` và cập nhật `firebase/firebase.json`, `firebase/package.json`.
- [ ] **Step 4:** Chạy `cd firebase && npm test` (toàn bộ `rules.test.ts`, `clan_rules.test.ts`, `dm_rules.test.ts` và `storage_rules.test.ts` phải qua hết).
- [ ] **Step 5:** Commit `Ảnh Storage: luật bảo mật theo nhà, họ, cấp quyền và Két`.

---

### Task 3: Dịch vụ `CloudMediaService`, widget `HubRemoteImage` và vá lỗi `clearPhoto`

**Files:**
- Create:
  - `mobile/lib/core/media/storage_backend.dart`
  - `mobile/lib/core/media/firebase_storage_backend.dart`
  - `mobile/lib/core/media/memory_storage_backend.dart`
  - `mobile/lib/core/media/cloud_media_service.dart`
  - `mobile/lib/core/widgets/hub_remote_image.dart`
- Modify:
  - `mobile/pubspec.yaml` (thêm `firebase_storage` tương thích `firebase_core: ^5.2.0`)
  - `mobile/lib/core/cloud/cloud_scope.dart` (`CloudServices` thêm `CloudMediaService? media`)
  - `mobile/lib/core/state/app_state.dart` (thêm `bool clearPhoto = false` cho `ScholarshipAward.copyWith` ở dòng `1701-1726`; sửa `resubmitScholarship` dòng `12625` — gọi `ScholarshipSubmission.copyWith` ở `care_models.dart:1024-1028` đã có sẵn `clearPhoto` — truyền `clearPhoto: photoPath == null`; thêm hàm `replaceMediaRef(...)` cập nhật ref khi một bản ghi cục bộ sau đó mới gắn vào nhà/họ)
  - `mobile/lib/main.dart` (khởi tạo `CloudMediaService` trong `buildCloudServicesWith`, tự gọi `media.flushQueue()` khi gắn mạng / mở sync và lắng nghe khi `sync.status` hoặc `clanSync.status` chuyển sang `SyncStatus.synced` để đẩy bù ngay ảnh vừa gắn vào bản ghi mới đồng bộ)
- Test:
  - `mobile/test/media/cloud_media_service_test.dart` (Create)

**Interfaces:**
- Produces trong `storage_backend.dart`:
  - `abstract class StorageBackend`: `putBytes(String path, Uint8List bytes, {required String contentType})`, `getBytes(String path, {int maxBytes = 15 * 1024 * 1024})`, `delete(String path)`, `copy(String fromPath, String toPath)`.
- Produces trong `cloud_media_service.dart`:
  - `class CloudMediaService`:
    - `Future<String> stageImage({required Uint8List rawBytes, required String spaceScope, String? spaceId, required String category, required String recordId, required String fieldName, int maxLongEdge = 1600})` — nén trước; nếu ĐÃ gắn `spaceId` và không ở `isExploreMode`, ấn định luôn đường dẫn đích `'storage:<targetPath>'`, lưu bản nén vào `MediaLocalCache` theo khoá `targetPath`, xếp hàng `MediaUploadQueue` rồi thử upload ngay, và **luôn trả về `'storage:<targetPath>'`** ngay cả khi mất mạng (nhờ vậy các bản ghi cấm sửa trên Firestore như `FundEntry` không cần cập nhật lại trường ảnh sau khi có mạng!); chỉ trả `'local_media:<id>'` khi chưa gắn cloud (`spaceId == null` hoặc đang `isExploreMode`).
    - `Future<String> copyOrReuploadRef(String currentRef, {required String targetSpaceScope, required String targetSpaceId, required String targetCategory, required String targetRecordId})`
    - `Future<int> flushQueue({void Function(MediaUploadTask task, String storageRef)? onItemUploaded})` (nếu `clans/{cid}/media/genealogy/{recordId}/...` trả về `unauthorized` do `SyncEngine` chưa đẩy xong `clanPersons/{recordId}`, giữ lại mục đó trong `MediaUploadQueue` và thử lại sau lần đẩy đồng bộ tiếp theo)
    - `Future<Uint8List?> resolveBytes(String ref)` (đọc cache local trước — kể cả `storage:...` vừa chụp khi mất mạng chưa upload — nếu chưa có trên máy thì tải từ `StorageBackend`, lưu cache rồi trả bytes)
    - `Future<void> clearLocalCacheForSpace(String spaceScope, String spaceId)`
- Produces trong `mobile/lib/core/widgets/hub_remote_image.dart`:
  - `class HubRemoteImage extends StatelessWidget` (nhận `String? pathOrRef`, `BoxFit fit`, `Widget? fallback`, `double? width/height`; tự tải `Uint8List` qua `CloudMediaService.resolveBytes` hoặc đọc `MediaLocalCache` / fallback an toàn; không dùng `dart:io File`!)

- [ ] **Step 1:** Viết test hỏng trong `mobile/test/media/cloud_media_service_test.dart`:
  - `test('stageImage khi đã gắn cloud và mất mạng lưu cache theo storage:... ref và trả storage:... ref ngay, khi có mạng flushQueue đẩy lên StorageBackend')`
  - `test('stageImage khi chưa gắn cloud (spaceId == null) trả local_media ref; chế độ Dùng thử isExploreMode không bao giờ xếp hàng hay tải lên StorageBackend')`
  - `test('HubRemoteImage hiển thị ảnh từ MemoryStorageBackend hoặc cache offline khi truyền storage:... ref và hiện fallback khi null/lỗi')`
  - `test('ScholarshipAward.copyWith(clearPhoto: true) và resubmitScholarship(photoPath: null) xoá sạch ảnh cũ')`
- [ ] **Step 2:** Chạy `cd mobile && flutter test test/media/cloud_media_service_test.dart`. Mong đợi FAIL.
- [ ] **Step 3:** Thêm `firebase_storage` vào `mobile/pubspec.yaml`, viết `storage_backend.dart`, `firebase_storage_backend.dart`, `memory_storage_backend.dart`, `cloud_media_service.dart`, `hub_remote_image.dart`, nối vào `cloud_scope.dart`, `app_state.dart` và `main.dart`.
- [ ] **Step 4:** Chạy toàn bộ `cd mobile && flutter test && flutter analyze lib`. Mong đợi PASS hết.
- [ ] **Step 5:** Commit `Ảnh Storage: dịch vụ tải ảnh có bộ nhớ đệm và widget HubRemoteImage`.

---

### Task 4: Nối Cloud Storage cho 5 nhóm ảnh, ảnh đại diện & dọn ảnh khi xoá bản ghi

**Files:**
- Create:
  - `firebase/functions/src/media_cleanup.ts`
  - `firebase/functions/tests/media_cleanup.test.ts`
  - `mobile/test/media/media_features_sync_test.dart`
- Modify:
  - `firebase/functions/src/index.ts` (export triggers dọn ảnh khi xoá/cập nhật document trên các collection có ảnh dưới `families/{fid}/...` và `clans/{cid}/...`, **trừ** `fundEntries`)
  - **Ảnh đại diện:** `mobile/lib/core/state/settings_models.dart` (`UserProfileSettings` thêm `String? avatarPath`, `SpaceMember` thêm `String? avatarPath`), `mobile/lib/core/state/identity_models.dart` (`PersonRecord` thêm `String? avatarPath`), `mobile/lib/core/state/app_state.dart` (`syncPersonFields`, `updateUserProfile`, `applyCloudMembers`, `clearFamilyData`/`clearClanData`/`clearAllAccountData` dọn cache ảnh; nếu quyết định mục 4 chốt Lựa chọn A và máy đang gắn họ, tự động gọi `copyOrReuploadRef` chép bản riêng sang `clans/{cid}/media/genealogy/{myClanPersonId}/...` để cập nhật `portraitPath` mà người họ khác nhà vẫn đọc được; chặn nút đổi ảnh đại diện khi `cloudLevel == 'senior'` khớp `storage.rules` và `firestore.rules:204`), `mobile/lib/core/widgets/hub_components.dart` (`PersonMonogramAvatar` dùng `HubRemoteImage` khi có `avatarPath` và giữ monogram khi rỗng), `mobile/lib/features/settings/presentation/settings_screen.dart` & `mobile/lib/features/members/presentation/member_profile_screen.dart` (nút chọn/đổi/xoá ảnh đại diện).
  - **Toàn bộ màn chọn & hiển thị ảnh còn lại (gỡ sạch `dart:io File`, `File(...).existsSync()` và `Image.file` ở cả 7 màn này; màn thứ 8 là `vault_screen.dart` xử lý ở Task 5):**
    - `mobile/lib/features/genealogy/presentation/genealogy_dual_view.dart` (`portraitPath`, `burialPhotoPath`, kể cả `File(...).existsSync()` dòng `532`, `741`)
    - `mobile/lib/features/notebook/presentation/heritage_module_view.dart` (`imagePath` / `imagePaths` qua getter `photos` của `HeritageArticle` ở `extra_module_models.dart:521-529`, kể cả `File(...).existsSync()` dòng `396`, `856`; chép sang đường dẫn không gian đích khi đổi `spaceOwner` giữa Gia đình/Dòng họ)
    - `mobile/lib/features/appliances/presentation/appliance_screens.dart` (`photos`)
    - `mobile/lib/features/care/presentation/care_screens.dart` (`prescriptionPhoto`)
    - `mobile/lib/features/education/presentation/education_screens.dart` (`TermResult.photoPath`; sao chép sang nhánh `scholarship` với `recordId` có tiền tố `sub_${uid}_...` khi nộp từ `TermResult` ở dòng `509-512`)
    - `mobile/lib/features/scholarship/presentation/scholarship_screens.dart` (`ScholarshipSubmission.photoPath` & `ScholarshipAward.photoPath`; khi nộp mới dùng ID `sub_${uid}_...`; trong `reviewScholarship` ở `app_state.dart:12656` gọi `copyOrReuploadRef` chép ảnh sang thư mục riêng của Award `aw_${sub.id}` để xoá submission không làm hỏng ảnh trên Bảng vàng)
    - `mobile/lib/features/clan_fund/presentation/clan_fund_screen.dart` (`FundEntry.receiptPath`, đẩy vào `clans/{cid}/media/fund/...` với ref `storage:...` ngay từ lúc tạo khoản chi để không bao giờ phải update bản ghi bất biến)

- [ ] **Step 1:** Viết test hỏng:
  - `firebase/functions/tests/media_cleanup.test.ts`:
    - `test('xoá document heritageArticles/appliances/medicalVisits/termResults/scholarshipAwards xoá đúng object Storage tham chiếu')`
    - `test('cập nhật thay thế hoặc gỡ đường dẫn ảnh xoá object Storage cũ, giữ object mới')`
    - `test('không bao giờ xoá ảnh hoá đơn của fundEntries')`
  - `mobile/test/media/media_features_sync_test.dart`:
    - `test('đổi ảnh đại diện trong Hồ sơ nén 512px, tải lên Storage và chép bản riêng sang portraitPath dòng họ (không dùng nhầm ref families/)')`
    - `test('5 nhóm ảnh (khuyến học, gia phả, nếp nhà, thiết bị, y tế/học tập/quỹ họ) lưu storage ref, mất mạng vẫn hiện từ cache và đẩy khi có mạng')`
    - `test('FundEntry.receiptPath mang sẵn storage:... ref hợp lệ ngay lúc tạo chi offline mà không cần update doc sau đó')`
    - `test('xoá bài viết bằng deleteWithUndo rồi bấm Hoàn tác trong 5s vẫn còn nguyên ảnh; không hoàn tác thì DeleteOp kích hoạt dọn')`
    - `test('duyệt ScholarshipSubmission sang ScholarshipAward tạo đường dẫn ảnh độc lập cho Award')`
- [ ] **Step 2:** Chạy `cd firebase/functions && npm test` và `cd mobile && flutter test test/media/media_features_sync_test.dart`. Mong đợi FAIL.
- [ ] **Step 3:** Viết `media_cleanup.ts`, cập nhật các model/state ảnh đại diện và chuyển đổi phần ảnh của toàn bộ 7 màn hình ảnh ở danh sách trên sang `CloudMediaService` + `HubRemoteImage` (không còn `Image.file` hay `File(...).existsSync()` ở các màn ảnh; phần `dart:io File` xuất PDF ở `scholarship_screens.dart:977-979` gỡ tiếp ở Task 7, còn màn thứ 8 `vault_screen.dart` xử lý ở Task 5 và Task 7).
- [ ] **Step 4:** Chạy `cd firebase/functions && npm run build && npm test` và `cd mobile && flutter analyze lib && flutter test`. Mong đợi PASS hết.
- [ ] **Step 5:** Commit `Ảnh Storage: nối 5 nhóm ảnh, ảnh đại diện và tự dọn ảnh khi xoá`.

---

### Task 5: Nâng cấp mật mã Két v2 (PBKDF2 + DEK + AES-256-GCM + Mã dự phòng) và vá 2 lỗi bảo mật cũ

**Files:**
- Create:
  - `mobile/lib/core/security/vault_crypto_v2.dart`
  - `mobile/lib/core/security/vault_key_storage.dart`
  - `mobile/lib/core/security/vault_key_storage_io.dart`
  - `mobile/lib/core/security/vault_key_storage_web.dart`
  - `mobile/lib/core/security/vault_file_store.dart`
  - `mobile/lib/core/security/vault_file_store_io.dart` (tách `File`/`Directory`/`getApplicationDocumentsDirectory` khỏi `vault_crypto_service.dart`)
  - `mobile/lib/core/security/vault_file_store_web.dart`
- Modify:
  - `mobile/pubspec.yaml` (thêm `flutter_secure_storage` cho Android/iOS)
  - `mobile/lib/core/security/vault_crypto_service.dart` (bỏ `import 'dart:io'` và `path_provider` để biên dịch sạch trên Web; uỷ quyền đọc/ghi tệp `.enc` qua `VaultFileStore`; đổi kiểm tra sinh trắc học từ `Platform.is*` sang `!kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS)` từ `package:flutter/foundation.dart`; thêm `encryptBytesAndStore(Uint8List plainBytes, String docId)` và giữ giải mã v1 chỉ để nâng cấp tệp `.enc` cũ sang v2 bằng `DEK` ngẫu nhiên rồi xoá tệp v1)
  - `mobile/lib/core/state/app_state.dart` (`clearAllAccountData()` gọi `vaultKeyStorage.clearDek()` và dọn sạch toàn bộ tệp còn sót trong `VaultFileStore`)
  - `mobile/lib/features/vault/presentation/vault_screen.dart` (đọc ảnh từ `XFile.readAsBytes()` truyền `Uint8List` thay vì `File(path)`; vá 2 lỗi cũ: (1) dòng `911-913` `"Mở két khẩn cấp"` phải kiểm tra quyền admin hoặc xác thực PIN hợp lệ, không được mở thẳng khi Két đang khoá; (2) dòng `553-561` bọc `try/finally` xoá ngay tệp tạm `giay_to_*.jpg` sau khi chia sẻ xong, và sẽ bỏ hẳn `dart:io` / `path_provider` ở Task 7 qua `PlatformFileShare`)
- Test:
  - `mobile/test/vault/vault_crypto_v2_test.dart` (Create)

**Interfaces:**
- Produces trong `vault_crypto_v2.dart`:
  - `class VaultWrappedKeyBundle` (`version: 2`, `saltBase64`, `iterations`, `wrappedByPassphrase`, `wrappedByRecovery`)
  - `class VaultEncryptedBytes` (`nonceBase64`, `cipherBase64`, `tagBase64`)
  - `class VaultCryptoV2`:
    - `Uint8List generateDek()` (32 byte ngẫu nhiên từ `Random.secure()`)
    - `String generateRecoveryCode()` (24 ký tự viết hoa không nhầm `0/O/1/I`, nhóm 4 ký tự bằng dấu gạch)
    - `Uint8List deriveKek(String secret, Uint8List salt, {int iterations = 210000})` (PBKDF2-HMAC-SHA256)
    - `VaultEncryptedBytes wrapDek(Uint8List dek, Uint8List kek)` & `Uint8List unwrapDek(VaultEncryptedBytes wrapped, Uint8List kek)`
    - `VaultEncryptedBytes encryptBytes(Uint8List plainBytes, Uint8List dek, {required String aad})` (AES-256-GCM qua `pointycastle`)
    - `Uint8List decryptBytes(VaultEncryptedBytes encrypted, Uint8List dek, {required String aad})`
    - `VaultEncryptedBytes encryptJson(Map<String, dynamic> json, Uint8List dek, {required String aad})` & `Map<String, dynamic> decryptJson(...)`
- Produces trong `vault_key_storage.dart`:
  - `abstract class VaultKeyStorage`: `Future<void> saveDek(Uint8List dek)`, `Future<Uint8List?> readDek()`, `Future<void> clearDek()`. (Bản IO lưu vào `flutter_secure_storage` Android Keystore; bản Web chỉ giữ trong RAM hoặc theo quyết định mục 1).
- Produces trong `vault_file_store.dart`:
  - `abstract class VaultFileStore`: `writeEncryptedBytes(String fileId, Uint8List bytes)`, `readEncryptedBytes(String fileRef)`, `deleteEncryptedFile(String? fileRef)`, `clearAll()`.

- [ ] **Step 1:** Viết test hỏng trong `mobile/test/vault/vault_crypto_v2_test.dart`:
  - `test('PBKDF2 + AES-256-GCM mã hoá và giải mã đúng JSON + ảnh nhị phân')`
  - `test('sửa 1 byte ciphertext hoặc sai AAD hoặc sai mật khẩu Két ném lỗi xác thực, không giải mã được')`
  - `test('đổi mật khẩu Két chỉ bọc lại DEK (unwrap bằng mã cũ, wrap bằng KEK mới), không phải mã hoá lại từng giấy tờ')`
  - `test('Mã dự phòng 24 ký tự mở được đúng DEK khi người dùng quên mật khẩu Két')`
  - `test('chuyển đổi ngược tệp mã hoá v1 sang v2 dùng DEK mới thành công')`
  - `test('nút Mở két khẩn cấp ở màn Két khi đang khoá không tự mở được cho người không có quyền / chưa xác thực PIN')`
- [ ] **Step 2:** Chạy `cd mobile && flutter test test/vault/vault_crypto_v2_test.dart`. Mong đợi FAIL.
- [ ] **Step 3:** Thêm `flutter_secure_storage`, viết `vault_crypto_v2.dart`, `vault_key_storage*.dart`, `vault_file_store*.dart`, cập nhật `vault_crypto_service.dart`, `app_state.dart` và vá 2 lỗi trong `vault_screen.dart`.
- [ ] **Step 4:** Chạy toàn bộ `cd mobile && flutter test && flutter analyze lib`. Mong đợi PASS hết.
- [ ] **Step 5:** Commit `Két bảo mật: nâng cấp mã hoá AES-256-GCM, PBKDF2, mã dự phòng và vá lỗi cũ`.

---

### Task 6: Đồng bộ Két mã hoá đầu cuối theo tài khoản (`users/{uid}/vault*`) & luồng mở Két máy thứ hai

**Files:**
- Create:
  - `mobile/lib/core/cloud/cloud_vault_sync_service.dart`
  - `mobile/lib/features/vault/presentation/vault_sync_sheets.dart`
- Modify:
  - `firebase/firestore.rules` (thêm `match /users/{uid}/vaultMeta/{id}` và `match /users/{uid}/vaultDocs/{docId}` chỉ cho `signedIn() && uid == request.auth.uid`; đảm bảo `vaultDocs` KHÔNG được ghi dưới `families/` hay `clans/`)
  - `firebase/tests/rules.test.ts` (thêm nhóm test Két: người cùng nhà / cùng họ bị từ chối tuyệt đối khi đọc/ghi `users/{uid}/vault*`; `families/{fid}/vaultDocs` bị kiểm soát đúng)
  - `mobile/lib/core/cloud/cloud_scope.dart` (`CloudServices` thêm `CloudVaultSyncService? vaultSync`, gọi dừng và xoá khoá Két khi `signOutAndClear()`)
  - `mobile/lib/core/state/app_state.dart` (nối `addVaultDocument`, `updateVaultDocument`, `removeVaultDocument` đẩy/xoá qua `CloudVaultSyncService` khi đã bật đồng bộ Két; giữ nguyên `sync_routes.dart:75` `vaultDocs` là `SyncScope.localOnly` để không bao giờ trộn vào `families/` hay `clans/`)
  - `mobile/lib/features/vault/presentation/vault_screen.dart` (bổ sung bảng thiết lập Đồng bộ Két, cảnh báo đỏ *"Quên mật khẩu Két và làm mất Mã dự phòng thì không ai lấy lại được Két"*, nút xem/chép/in Mã dự phòng 24 ký tự / mã QR, luồng mở Két trên máy thứ hai)
  - `mobile/lib/main.dart` (chạy `vaultSync.pullAll()` khi mở app nếu đã mở khoá `DEK`)
- Test:
  - `mobile/test/vault/vault_cloud_sync_test.dart` (Create)

**Interfaces:**
- Produces trong `cloud_vault_sync_service.dart`:
  - `class CloudVaultSyncService`:
    - `Future<String> enableSync({required String uid, required String vaultPassphrase})` -> **kiểm `if (await hasRemoteVault(uid))` trước: nếu máy chủ đã có `users/{uid}/vaultMeta/keyBundle`, từ chối tạo `DEK` mới đè lên Két cũ và hướng dẫn dùng luồng Mở khoá Két**; khi chưa có mới sinh `DEK` + `recoveryCode`, bọc `VaultWrappedKeyBundle`, lưu `DEK` vào `VaultKeyStorage`, đẩy `vaultMeta/keyBundle` và toàn bộ giấy tờ Két hiện có đã mã hoá lên `users/{uid}/vaultDocs` + Storage `users/{uid}/vault/...`, trả về `recoveryCode` 24 ký tự.
    - `Future<bool> hasRemoteVault(String uid)`
    - `Future<bool> unlockOnSecondDevice({required String uid, String? vaultPassphrase, String? recoveryCode})` -> kéo `keyBundle`, giải bọc `DEK`, lưu vào `VaultKeyStorage`, gọi `pullAll()`.
    - `Future<void> changePassphrase({required String uid, required String currentPassphraseOrRecovery, required String newPassphrase})`
    - `Future<void> pushDocument(VaultDocument doc)` & `Future<void> deleteDocument(String docId)` (đặt `deleted: true` ở `users/{uid}/vaultDocs/{docId}` và xoá toàn bộ tệp `.enc` dưới `users/{uid}/vault/{docId}/` trên Storage) & `Future<void> pullAll()` (khi gặp bản ghi `deleted: true` thì xoá luôn bản ghi và tệp `.enc` tương ứng trên máy)
    - `Future<void> clearLocalOnSignOut()`

- [ ] **Step 1:** Viết test hỏng:
  - Trong `firebase/tests/rules.test.ts`: test chỉ đúng `uid` đọc/ghi được `users/{uid}/vaultMeta` và `users/{uid}/vaultDocs`, thành viên khác cùng nhà hoặc quản trị nhà/họ bị chặn `PERMISSION_DENIED`.
  - Trong `mobile/test/vault/vault_cloud_sync_test.dart`:
    - `test('bật đồng bộ Két đẩy bản mã hoá lên users/{uid}/vaultDocs và Storage; dữ liệu thô trên server KHÔNG chứa số giấy tờ/tiêu đề/ghi chú chữ thường và KHÔNG chạm families/ hay clans/')`
    - `test('enableSync TỪ CHỐI ghi đè khi users/{uid}/vaultMeta/keyBundle đã tồn tại trên máy chủ')`
    - `test('máy B cùng tài khoản mở Két bằng Mật khẩu Két lấy về đủ giấy tờ và ảnh trang đã giải mã')`
    - `test('máy C khôi phục Két bằng Mã dự phòng 24 ký tự khi quên mật khẩu Két thành công')`
    - `test('deleteDocument xoá tệp Storage và pullAll với deleted: true dọn sạch bản ghi cùng tệp trên máy khác')`
    - `test('nhập sai mật khẩu Két trên máy B báo lỗi rõ ràng, không mở được Két')`
    - `test('đăng xuất xoá sạch Két và DEK khỏi VaultKeyStorage; isExploreMode bị chặn đồng bộ Két')`
- [ ] **Step 2:** Chạy `cd firebase && npm test` và `cd mobile && flutter test test/vault/vault_cloud_sync_test.dart`. Mong đợi FAIL.
- [ ] **Step 3:** Cập nhật `firebase/firestore.rules`, viết `cloud_vault_sync_service.dart`, `vault_sync_sheets.dart`, nối vào `cloud_scope.dart`, `app_state.dart`, `vault_screen.dart` và `main.dart`.
- [ ] **Step 4:** Chạy `cd firebase && npm test` và `cd mobile && flutter analyze lib && flutter test`. Mong đợi PASS hết.
- [ ] **Step 5:** Commit `Két bảo mật: đồng bộ mã hoá đầu cuối theo tài khoản và mở Két máy thứ hai`.

---

### Task 7: Tách toàn bộ phụ thuộc `dart:io`, `sqflite`, `path_provider` để chạy sạch trên Web

**Files:**
- Create:
  - `mobile/lib/core/storage/local_database_factory.dart`
  - `mobile/lib/core/storage/local_database_io.dart`
  - `mobile/lib/core/storage/local_database_web.dart` (`IndexedDbKeyValueStore` dùng `package:web` lưu bền vững cả `family_hub_v1` và `family_hub_sync` vượt giới hạn 5 MB của `localStorage`)
  - `mobile/lib/core/notifications/local_alarm_service_factory.dart`
  - `mobile/lib/core/notifications/local_alarm_service_io.dart` (chuyển `NativeLocalAlarmService` + `flutter_local_notifications` + `timezone` ra khỏi `local_alarm_service.dart` để bản Web không đóng gói plugin native và gói timezone)
  - `mobile/lib/core/notifications/noop_local_alarm_service.dart`
  - `mobile/lib/core/services/platform_file_share.dart`
  - `mobile/lib/core/services/platform_file_share_io.dart`
  - `mobile/lib/core/services/platform_file_share_web.dart` (xuất PDF/CSV/JSON qua `XFile.fromData` hoặc tải xuống trình duyệt)
- Modify:
  - `mobile/pubspec.yaml` (thêm gói `http` thuần Dart thay thế `dart:io HttpClient`)
  - `mobile/lib/core/storage/local_database.dart` (tách `SqliteKeyValueStore` ra `_io.dart`, giữ nguyên class `LocalKeyValueStore` & `MemoryKeyValueStore`)
  - `mobile/lib/core/notifications/local_alarm_service.dart` (chỉ giữ contract `LocalAlarmService`, `ScheduledAlarm`, `MockLocalAlarmService` thuần Dart; chuyển `NativeLocalAlarmService` sang `local_alarm_service_io.dart`)
  - `mobile/lib/core/services/location_weather_service.dart` (đổi `Platform.is*` ở dòng `71`, `129` sang `!kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS)` từ `package:flutter/foundation.dart`; thay `dart:io HttpClient` bằng `package:http` và gỡ hẳn `import 'dart:io'`)
  - `mobile/lib/core/api/api_client.dart` (thay `dart:io HttpClient` bằng `package:http` và gỡ hẳn `import 'dart:io'`)
  - `mobile/lib/core/services/sos_service.dart` (đổi `Platform.is*` ở dòng `21`, `26`, `65` sang `!kIsWeb && defaultTargetPlatform == ...` từ `package:flutter/foundation.dart` và gỡ hẳn `import 'dart:io'`)
  - `mobile/lib/core/services/native_actions_service.dart` (đổi `Platform.is*` ở dòng `19`, `64` sang `!kIsWeb && defaultTargetPlatform == ...`; dùng `PlatformFileShare` cho các hàm xuất PDF & JSON backup ở dòng `319`, `493`, `624`, `644` và gỡ hẳn `import 'dart:io'`)
  - `mobile/lib/features/today/presentation/today_screen.dart` (đổi `Platform.isAndroid || Platform.isIOS` ở dòng `40` sang `!kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS)` và gỡ hẳn `import 'dart:io'`)
  - `mobile/lib/features/finances/presentation/finances_screen.dart` (dùng `PlatformFileShare` ở dòng `545` và gỡ `import 'dart:io'`)
  - `mobile/lib/features/genealogy/presentation/genealogy_table_screens.dart` (dùng `PlatformFileShare` ở dòng `19` và gỡ `import 'dart:io'`)
  - `mobile/lib/features/scholarship/presentation/scholarship_screens.dart` (dùng `PlatformFileShare` ở dòng `977` và gỡ `import 'dart:io'`)
  - `mobile/lib/features/vault/presentation/vault_screen.dart` (dòng `553-561`: chuyển chia sẻ ảnh Két sang `PlatformFileShare` và gỡ `import 'dart:io'` / `path_provider`)
  - `mobile/lib/core/widgets/qr_scan_screen.dart` (bọc `toggleTorch` và lỗi quyền camera trình duyệt an toàn)
  - `mobile/lib/core/sync/firestore_remote_store.dart` (chú ý khi `kIsWeb`: bắt an toàn trường hợp nhiều tab cùng bật IndexedDB persistence `failed-precondition`)
  - `mobile/lib/main.dart` (dùng `createPlatformKeyValueStore(...)` và `createPlatformAlarmService()` trả `NoopLocalAlarmService()` khi `kIsWeb`)
- Test:
  - `mobile/test/web/web_compatibility_test.dart` (Create)

**Interfaces:**
- Produces trong `local_database_factory.dart`: `LocalKeyValueStore createPlatformKeyValueStore({String dbName = 'family_hub_v1.db'})`
- Produces trong `local_alarm_service_factory.dart`: `LocalAlarmService createPlatformAlarmService()`
- Produces trong `platform_file_share.dart`: `Future<void> shareGeneratedFile({required Uint8List bytes, required String fileName, required String mimeType, String? subject, String? text})`

- [ ] **Step 1:** Viết test hỏng trong `mobile/test/web/web_compatibility_test.dart`:
  - `test('quét tĩnh toàn bộ mobile/lib: không còn Image.file, dart:io hay Platform.is* ngoài các file *_io.dart')`
  - `test('NoopLocalAlarmService thực hiện đủ mọi hàm LocalAlarmService không lỗi')`
  - `test('SosService và LocationWeatherService trả kết quả an toàn khi chạy ở chế độ giả lập không có kênh native')`
- [ ] **Step 2:** Chạy `cd mobile && flutter test test/web/web_compatibility_test.dart`. Mong đợi FAIL.
- [ ] **Step 3:** Tạo các lớp tách nền tảng Web/IO và sửa sạch các file khỏi phụ thuộc `dart:io`/`sqflite`/`path_provider`/`flutter_local_notifications` trực tiếp.
- [ ] **Step 4:** Chạy toàn bộ `cd mobile && flutter test && flutter analyze lib`. Mong đợi PASS hết.
- [ ] **Step 5:** Commit `Bản Web: tách lớp lưu trữ IndexedDB, tải tệp và gỡ phụ thuộc dart:io`.

---

### Task 8: Dựng `mobile/web/`, `firebase_options.dart`, ranh giới tính năng trên Web & cấu hình Firebase Hosting

**Files:**
- Create:
  - `mobile/web/index.html`
  - `mobile/web/manifest.json`
  - `mobile/web/icons/Icon-192.png`, `mobile/web/icons/Icon-512.png`
  - `mobile/lib/firebase_options.dart` (chứa cấu hình Web của dự án `gia-ky`, Android đọc từ `google-services.json` hoặc cấu hình đồng bộ; hướng dẫn rõ trong mục Firebase bên dưới)
  - `mobile/lib/core/utils/platform_capabilities.dart` (`class PlatformCapabilities`: `supportsLocalAlarms`, `supportsDirectSosCall`, `supportsBiometrics`, `supportsVaultOnPlatform`, `webModeNoticeFor(...)`)
- Modify:
  - `mobile/lib/core/cloud/firebase_bootstrap.dart` (dùng conditional import để bỏ `dart:io` trực tiếp, truyền `options: DefaultFirebaseOptions.currentPlatform` khi `kIsWeb`)
  - `mobile/lib/features/settings/presentation/settings_screen.dart` (trên Web ẩn các công tắc chuông báo thức cục bộ và sinh trắc học, hiện dòng giải thích ngắn gọn `"Nhắc giờ trên máy và mở khoá vân tay chỉ dùng trên điện thoại."`)
  - `mobile/lib/features/senior/presentation/emergency_card.dart` & `senior_dashboard_screen.dart` & `sos_screen.dart` (trên Web nút SOS không tự gọi điện thoại, thay bằng mở Thẻ khẩn cấp kèm lời nhắc `"Gọi 115 hoặc số người thân trực tiếp bằng điện thoại."`)
  - `mobile/lib/features/vault/presentation/vault_screen.dart` & `mobile/lib/features/notebook/presentation/notebook_hub_screen.dart` (áp dụng chính xác quyết định Mục 1: nếu Lựa chọn A thì ẩn Két trên Web và hiện thẻ thông báo rõ *"Két giấy tờ chỉ mở trên điện thoại để bảo vệ an toàn"*; nếu Lựa chọn B thì mở bằng mật khẩu RAM-only và khoá sau 5 phút)
  - `firebase/firebase.json` (thêm `"hosting": { "public": "../mobile/build/web", "ignore": ["firebase.json", "**/.*", "**/node_modules/**"], "rewrites": [{ "source": "**", "destination": "/index.html" }] }`)
- Test:
  - `mobile/test/web/web_ui_guards_test.dart` (Create)

- [ ] **Step 1:** Viết test hỏng trong `mobile/test/web/web_ui_guards_test.dart`:
  - `test('PlatformCapabilities.web() tắt supportsLocalAlarms, supportsDirectSosCall, supportsBiometrics và đặt supportsVaultOnPlatform đúng theo thiết kế')`
  - `test('màn Cài đặt trên nền Web ẩn công tắc báo thức & vân tay, hiện dòng thông báo tiếng Việt không emoji')`
  - `test('nút SOS trên nền Web mở màn hướng dẫn Thẻ khẩn cấp thay vì quay số tự động')`
  - `test('màn Két trên nền Web ẩn hoặc khoá RAM đúng theo lựa chọn đã chốt')`
- [ ] **Step 2:** Chạy `cd mobile && flutter test test/web/web_ui_guards_test.dart`. Mong đợi FAIL.
- [ ] **Step 3:** Dựng `mobile/web/` (`flutter create --platforms=web .` và chuẩn hoá tiêu đề/icon Gia Ký), tạo `firebase_options.dart`, `platform_capabilities.dart`, cập nhật `firebase_bootstrap.dart`, giao diện giới hạn trên Web và `firebase/firebase.json`.
- [ ] **Step 4:** Chạy `cd mobile && flutter test && flutter analyze lib && flutter build web --release`. Xác nhận tất cả test qua và tạo ra `mobile/build/web/index.html` không lỗi.
- [ ] **Step 5:** Commit `Bản Web: dựng Flutter Web, ẩn mục không hỗ trợ và cấu hình Firebase Hosting`.

---

### Task 9: Kiểm tra tổng nhánh, vá một lượt, cập nhật tài liệu, merge `main` & build APK v8 + Web

**Files:**
- Modify: `docs/PROGRESS.md`, `README.md`, `docs/superpowers/BAN-GIAO-dong-bo.md`, `docs/plans/product_decisions_log.md` (bổ sung mục Đã làm dưới `DEC-007`, `DEC-009`, `DEC-010`)

- [ ] **Step 1:** Giao 1 agent kiểm tra độc lập bằng model mạnh nhất (`pro`) rà soát toàn bộ `git diff main..HEAD` (chú trọng: Storage rules khớp Firestore rules, ảnh `fund/` cấm xoá, `deleteWithUndo` không mất ảnh khi hoàn tác, Két chỉ gửi bản mã hoá AES-256-GCM và khoá không bao giờ rời máy, không trộn Két vào `families/`/`clans/`, Web không còn mã `dart:io` gây sập và báo rõ phần ẩn, 0 emoji).
- [ ] **Step 2:** Vá một lượt mọi lỗi cần sửa và giao agent kiểm tra xác nhận sạch.
- [ ] **Step 3:** Chạy đủ 5 lệnh xác minh cuối cùng:
  - `cd mobile && flutter test` (`All tests passed!`)
  - `cd mobile && flutter analyze lib` (0 cảnh báo mới)
  - `cd mobile && flutter build web --release` (thành công)
  - `cd firebase && npm test` (Firestore + Storage rules đều qua)
  - `cd firebase/functions && npm run build && npm test` (Functions test đều qua)
- [ ] **Step 4:** Cập nhật `docs/PROGRESS.md`, `README.md`, `docs/superpowers/BAN-GIAO-dong-bo.md` và `docs/plans/product_decisions_log.md` với số liệu thật. Commit `Tài liệu: cập nhật tiến độ sau khi hoàn thành Phần 4 Ảnh, Web và Két`.
- [ ] **Step 5:** Merge fast-forward vào `main`, push cả `claude/anh-web-ket` và `main`, rồi build bản APK v8:
  `cd mobile && flutter build apk --release --split-per-abi --target-platform android-arm64 --obfuscate --split-debug-info=build/symbols`
  Kiểm tra tệp đầu ra `mobile/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` và `mobile/build/web/`.

---

## Việc người dùng làm trên Firebase (sau khi xong Phần 4)

1. **Bật Cloud Storage:**
   - Mở Firebase Console → dự án `gia-ky` → menu trái chọn **Build → Storage** → bấm **Get started**.
   - Chọn **Start in production mode** → Next → chọn đúng vùng **`asia-southeast1`** (cùng vùng với Firestore) → **Done**.
   - Kiểm tra tên bucket là `gia-ky.firebasestorage.app` (khớp `mobile/android/app/google-services.json`).

2. **Đăng ký ứng dụng Web và bật Firebase Hosting:**
   - Mở Firebase Console (`gia-ky`) → bấm biểu tượng bánh răng **Project settings → General → Your apps** → bấm **Add app → Web (`</>`)**.
   - Đặt tên ứng dụng (ví dụ `Gia Ky Web`), tích chọn **Also set up Firebase Hosting for this app**, bấm **Register app**.
   - Chép đoạn `firebaseConfig` (`apiKey`, `appId`, `messagingSenderId`, `projectId`, `authDomain`, `storageBucket`) dán đúng vào `mobile/lib/firebase_options.dart` (hoặc chạy `flutterfire configure --project=gia-ky`).

3. **Kiểm tra tên miền được phép đăng nhập Google trên Web:**
   - Mở Firebase Console (`gia-ky`) → **Build → Authentication → Settings → Authorized domains**.
   - Kiểm tra đã có sẵn `gia-ky.web.app`, `gia-ky.firebaseapp.com` và `localhost` (nếu dùng tên miền riêng thì bấm **Add domain** để thêm).

4. **Build bản Web và đưa Storage rules, Firestore rules, Functions, Hosting lên máy chủ:**
   ```bash
   cd mobile && flutter build web --release
   cd ../firebase/functions && npm ci && npm run build
   cd .. && npx firebase login
   npx firebase deploy --only storage,firestore:rules,functions,hosting --project gia-ky
   ```

5. **Thử thực tế trên 2 điện thoại và 1 trình duyệt máy tính:**
   - **Ảnh & đồng bộ:** Máy A đổi ảnh đại diện, thêm ảnh chân dung trên gia phả, ảnh bài Nếp nhà (nhiều ảnh) và ảnh thiết bị → Máy B thấy đủ. A bật chế độ máy bay, nộp ảnh Khuyến học rồi tắt máy bay → B duyệt xong, ảnh vẫn hiện trên Bảng vàng. A xoá bài viết bấm **Hoàn tác** trong 5 giây → ảnh còn nguyên; xoá hẳn → ảnh tự dọn trên Storage.
   - **Bản Web:** Mở địa chỉ `https://gia-ky.web.app`, đăng nhập Google → vào được Gia đình và Dòng họ, xem được ảnh và xuất được CSV/PDF gia phả; kiểm tra mục chuông nhắc, gọi SOS trực tiếp và Két giấy tờ hiện đúng thông báo giới hạn trên Web.
   - **Két mã hoá đầu cuối:** Trên Máy A mở Két (cài APK v8), bật **Đồng bộ Két**, đặt Mật khẩu Két riêng và ghi lại **Mã dự phòng 24 ký tự**. Kiểm tra trong Firebase Console (`users/{uid}/vaultDocs/...`) thấy dữ liệu là chuỗi mã hoá không đọc được tiêu đề hay số CCCD. Trên Máy B đăng nhập cùng tài khoản Google, mở Két nhập Mật khẩu Két → lấy về đủ giấy tờ và ảnh; thử đăng xuất rồi mở lại bằng Mã dự phòng 24 ký tự để xác nhận khôi phục được.
