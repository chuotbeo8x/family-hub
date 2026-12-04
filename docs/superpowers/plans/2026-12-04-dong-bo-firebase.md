# Đồng bộ Firebase, phần 1: Nền móng và dữ liệu Gia đình — Kế hoạch triển khai

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Mục tiêu:** Cả nhà dùng chung dữ liệu Gia đình trên nhiều điện thoại. Đăng nhập bằng Google hoặc email. Mất mạng vẫn dùng được, có mạng thì tự đồng bộ.

**Cách làm:**
- Giữ nguyên `FamilyHubState` và toàn bộ logic, màn hình đang có.
- Thêm một lớp đồng bộ đứng ngoài. Sau mỗi lần dữ liệu đổi, lớp này so bản JSON mới với bản đã gửi lần trước, rồi chỉ gửi những bản ghi thay đổi lên Firestore.
- Khi trên server có thay đổi, lớp này trộn vào dữ liệu trên máy mà không gửi ngược lại.
- Firestore chỉ được truy cập qua giao diện `RemoteStore`. Nhờ vậy test chạy với bản giả lập trong bộ nhớ, giả được hai điện thoại dùng chung một server.

**Công nghệ:** Flutter, `firebase_core`, `firebase_auth`, `cloud_firestore`, `google_sign_in` (bản ổn định mới nhất qua `flutter pub add`). Luật Firestore được test bằng Firebase Emulator và `@firebase/rules-unit-testing`.

**Spec:** chưa có tài liệu riêng. Các quyết định đã chốt với người dùng ngày 04/12/2026 nằm ở mục "Quyết định" dưới đây.

## Quyết định (thay cho spec)

- **Nền tảng:** chỉ dùng Firebase, gói Blaze (trả theo mức dùng, vẫn có phần miễn phí như Spark).
  - Dữ liệu đặt ở `asia-southeast1` (Singapore).
  - Không dùng Supabase, Cloud SQL hay Cloud Run.
  - Đặt cảnh báo ngân sách 50.000 đ/tháng. Cảnh báo chỉ báo, không tự chặn chi.
- **Đăng nhập:** ưu tiên Google. Có thêm email và mật khẩu. Tài khoản email liên kết Google được về sau, trong Cài đặt.
- **Web:** làm bằng Flutter, dùng chung code. Phần 1 không làm web, nhưng không dùng gì chỉ chạy được trên Android.
- **Phạm vi phần 1:** dữ liệu của không gian Gia đình, đăng nhập, tạo nhà, mời bằng mã, trạng thái đồng bộ.
- **Để các phần sau:**
  - Phần 2: Dòng họ (gia phả, quỹ họ, khuyến học, lời mời họ).
  - Phần 3: Thông báo đẩy và nhắc từ server, dùng Cloud Functions.
  - Phần 4: ảnh lên Cloud Storage, bản web trên Firebase Hosting, đồng bộ Két (mã hoá).
- **Khi hai người cùng sửa một bản ghi:** ai ghi sau thì giữ bản đó, trừ các ô đếm (xem Task 4).

## Global Constraints

- App phải chạy đủ chức năng khi không có cấu hình Firebase và khi mất mạng. Toàn bộ 355 test cũ phải vẫn qua.
- Không bao giờ gửi lên server:
  - Không gian Cá nhân (`spaceOwner` là personal hoặc `PERSONAL`).
  - Két: `vaultDocs`, `vaultAuditLogs`, `emergencyGrant`.
  - `sosLog`, `appSettings`, `actingMemberId`, `isSeniorMode`, `activeSpace`, `backendUrl`, `authAccount`.
- Chế độ dùng thử (`isExploreMode`) và dữ liệu mẫu không bao giờ được đồng bộ.
- Đường dẫn Firestore: `families/{familyId}/{collection}/{docId}`. Mỗi bản ghi là một document, id của document là trường `id` của bản ghi.
- Chữ trên giao diện viết tiếng Việt đơn giản, theo các luật giao diện sẵn có: không emoji, nút xoá viền đỏ, ở chế độ người cao tuổi chữ không xuống dòng.
- Không chạy `dart format` trên file cũ. Chỉ commit khi `flutter test` báo "All tests passed".

## Review Focus

1. **Sửa khi mất mạng rồi tắt app:** mở lại, có mạng thì các thay đổi vẫn được gửi lên. Lý do: bản "đã gửi lần trước" được lưu trên máy. Test ở Task 5.
2. **Hai máy cùng sửa một bản ghi:** không lỗi, không nhân đôi, cả hai máy cuối cùng giống nhau. Test ở Task 5.
3. **Đăng xuất:** dữ liệu Gia đình bị xoá khỏi máy, người đăng nhập sau không thấy. Test ở Task 7.
4. **Nhận từ server thì không gửi ngược lại** (không lặp vòng). Test ở Task 5.
5. **Mục Cá nhân và Két** không bao giờ rời máy, kể cả khi một mục đổi từ Gia đình sang Cá nhân thì bản trên server bị xoá. Test ở Task 3 và Task 4.

---

## Cấu trúc file

| File | Việc |
|---|---|
| `mobile/lib/core/sync/remote_store.dart` | Giao diện `RemoteStore` và kiểu `RemoteChange` |
| `mobile/lib/core/sync/memory_remote_store.dart` | Server giả trong bộ nhớ, dùng cho test và nhiều "máy" |
| `mobile/lib/core/sync/firestore_remote_store.dart` | Bản thật dùng `cloud_firestore` |
| `mobile/lib/core/sync/sync_routes.dart` | Bảng: khoá JSON nào đi đâu, khoá nào ở lại máy |
| `mobile/lib/core/sync/sync_diff.dart` | So hai bản JSON, ra danh sách thao tác |
| `mobile/lib/core/sync/sync_engine.dart` | Gửi lên, nhận về, trộn, lưu bản đã gửi, trạng thái |
| `mobile/lib/core/auth/auth_service.dart` | Giao diện `AuthService`, `FakeAuthService` |
| `mobile/lib/core/auth/firebase_auth_service.dart` | Google, email, liên kết, đăng xuất |
| `mobile/lib/core/cloud/cloud_family_service.dart` | Tạo nhà, mã mời, vào nhà, rời nhà |
| `mobile/lib/core/cloud/firebase_bootstrap.dart` | Khởi động Firebase nếu có cấu hình |
| `mobile/lib/features/onboarding/presentation/sign_in_screen.dart` | Màn đăng nhập |
| `mobile/lib/features/settings/presentation/account_sync_section.dart` | Tài khoản, liên kết Google, trạng thái đồng bộ |
| `mobile/lib/core/state/app_state.dart` | Thêm vài hàm nối, không đổi logic cũ |
| `firebase/firestore.rules`, `firebase/firebase.json`, `firebase/tests/*` | Luật và test luật |

---

### Task 1: Gắn Firebase vào app, không có cấu hình thì vẫn chạy

**Files:**
- Modify: `mobile/pubspec.yaml`, `mobile/android/app/build.gradle*`, `mobile/android/build.gradle*`, `mobile/lib/main.dart`
- Create: `mobile/lib/core/cloud/firebase_bootstrap.dart`, `firebase/firebase.json`, `firebase/.firebaserc.example`
- Test: `mobile/test/sync/bootstrap_test.dart`

**Interfaces:**
- Produces:
  - `class FirebaseBootstrap { static bool get isReady; static Future<bool> init(); }`
  - `init()` trả `false` và không ném lỗi khi thiếu `google-services.json` hoặc đang chạy test.

- [ ] **Step 1:** Viết test `bootstrap_test.dart`:
  - `FirebaseBootstrap.init()` trong môi trường test trả `false`.
  - Sau đó `isReady == false`, và `FamilyHubApp` vẫn dựng được màn Hôm nay (tìm thấy chữ `'Việc hôm nay'`).
- [ ] **Step 2:** Chạy `flutter test test/sync/bootstrap_test.dart`. Mong đợi FAIL vì chưa có `FirebaseBootstrap`.
- [ ] **Step 3:** Thêm bốn gói Firebase bằng `flutter pub add`. Plugin Google Services chỉ được áp khi file `android/app/google-services.json` tồn tại (kiểm tra bằng `file(...).exists()` trong gradle).
- [ ] **Step 4:** Viết `FirebaseBootstrap`:
  - Bọc `Firebase.initializeApp()` trong try/catch.
  - Bỏ qua khi `Platform.environment.containsKey('FLUTTER_TEST')`.
  - `main.dart` gọi nó trước `runApp`, không chờ quá 3 giây.
- [ ] **Step 5:** Chạy toàn bộ `flutter test`. Mong đợi "All tests passed". Chạy thêm `flutter build apk --debug` (chưa có `google-services.json`) phải build được.
- [ ] **Step 6:** Commit "Firebase: gắn gói, khởi động khi có cấu hình".

### Task 2: Server giả trong bộ nhớ

**Files:**
- Create: `mobile/lib/core/sync/remote_store.dart`, `mobile/lib/core/sync/memory_remote_store.dart`
- Test: `mobile/test/sync/memory_remote_store_test.dart`

**Interfaces:**
- Produces:
  ```dart
  sealed class RemoteOp { final String path; final String id; }
  class UpsertOp extends RemoteOp { final Map<String, dynamic> data; }
  class DeleteOp extends RemoteOp {}
  class IncrementOp extends RemoteOp { final String field; final num delta; }
  class RemoteChange { final String path; final String id; final Map<String, dynamic>? data; final bool fromThisDevice; }
  abstract class RemoteStore {
    Future<void> apply(List<RemoteOp> ops, {required String deviceId}); // một lần ghi gộp
    Stream<List<RemoteChange>> watch(String collectionPath);
    Future<Map<String, Map<String, dynamic>>> fetchAll(String collectionPath);
  }
  ```
  - `data == null` nghĩa là bản ghi đã bị xoá.
  - Mỗi bản ghi khi lưu được thêm trường `_by` (deviceId) và `_at` (giờ server). `RemoteChange.fromThisDevice` so `_by` với deviceId của máy đang nghe.

- [ ] **Step 1:** Viết test:
  - `apply` một `UpsertOp` rồi `fetchAll` thấy đúng bản ghi.
  - `IncrementOp(field:'pillsLeft', delta:-2)` trên bản ghi có `pillsLeft: 10` cho ra 8.
  - `DeleteOp` thì xoá.
  - `watch` nhận được thay đổi do máy khác ghi, với `fromThisDevice == false`.
  - Hai `MemoryRemoteStore.client(shared, deviceId)` dùng chung một `MemoryBackend` thấy dữ liệu của nhau.
- [ ] **Step 2:** Chạy test. Mong đợi FAIL.
- [ ] **Step 3:** Viết `MemoryBackend` (map path đến map id đến data, kèm `StreamController.broadcast`) và `MemoryRemoteStore`.
- [ ] **Step 4:** Chạy test. Mong đợi PASS.
- [ ] **Step 5:** Commit.

### Task 3: Bảng định tuyến dữ liệu

**Files:**
- Create: `mobile/lib/core/sync/sync_routes.dart`
- Test: `mobile/test/sync/sync_routes_test.dart`

**Interfaces:**
- Produces:
  ```dart
  enum SyncScope { family, clan, localOnly }
  class SyncRoute { final String jsonKey; final String collection; final SyncScope defaultScope; final RouteShape shape; final String idField; /* mặc định 'id' */ final List<String> counterFields; }
  enum RouteShape { list, mapOfDocs, singleDoc }
  const syncRoutes = <String, SyncRoute>{...};
  SyncScope scopeOfItem(SyncRoute r, Map<String, dynamic> item);
  ```
- **Cách định tuyến:**
  - `scopeOfItem` đọc `spaceOwner` của bản ghi: `family`/`FAMILY` là Gia đình, `clan`/`CLAN` là Dòng họ, `personal`/`PERSONAL` là chỉ trên máy. Bản ghi không có trường này thì theo `defaultScope`.
  - Trong phần 1, mọi thứ thuộc `clan` được coi như `localOnly`. Phần 2 sẽ bật lên.
- **Cách chia khoá:**
  - **Chỉ ở máy:** `activeSpace`, `isSeniorMode`, `backendUrl`, `authAccount`, `appSettings`, `actingMemberId`, `vaultDocs`, `vaultAuditLogs`, `emergencyGrant`, `sosLog`, `splits`, `wheelOptions`, `readNotificationIds`, `archivedNotificationIds`, `snoozedNotificationUntilIso`, `savedNotifications`, `activeSpaceInstanceIds`, `spaceInstances`, `clanEnabled`, `genealogy`, `treeChanges`, `mergeSnapshots`, `userProfile`.
  - **`mapOfDocs`** (mỗi khoá con là một document): `menu` (khoá ngày), `dietTags` (khoá personId), `careLastContactedIso`, `careSnoozedUntilIso`.
  - **`singleDoc`:** `mealSlots`, `fundAccount`, `spaceSettings` (chỉ phần `family`).
  - **Ô đếm:** `medicineStocks` có `idField: 'alarmId'` và `counterFields: ['pillsLeft']` (model `MedicineStock` không có trường `id`).
  - Khoá nào có bản ghi không dùng trường `id` thì phải khai `idField` (test "không sót khoá" kiểm tra mỗi bản ghi mẫu đều có trường đó).
  - **Mọi khoá còn lại trong `toJson()`:** `list`, phạm vi mặc định là Gia đình.

- [ ] **Step 1:** Viết test:
  - **Không sót khoá:** mọi khoá của `FamilyHubState().toJson()` đều có trong `syncRoutes`. Thêm một khoá mới vào state mà quên định tuyến thì test này đỏ.
  - `scopeOfItem` với `{'spaceOwner':'PERSONAL'}` là `localOnly`, với `{'spaceOwner':'family'}` là `family`.
  - `vaultDocs` và `sosLog` là `localOnly`.
- [ ] **Step 2:** Chạy test. Mong đợi FAIL.
- [ ] **Step 3:** Viết bảng theo cách chia khoá ở trên.
- [ ] **Step 4:** Chạy test. Mong đợi PASS.
- [ ] **Step 5:** Commit.

### Task 4: So hai bản JSON, ra thao tác gửi lên

**Files:**
- Create: `mobile/lib/core/sync/sync_diff.dart`
- Test: `mobile/test/sync/sync_diff_test.dart`

**Interfaces:**
- Consumes: `syncRoutes`, `scopeOfItem`, các lớp `RemoteOp`.
- Produces: `List<RemoteOp> diffForScope({required Map<String,dynamic> before, required Map<String,dynamic> after, required SyncScope scope, required String basePath})`. Đường dẫn của mỗi thao tác là `'$basePath/${route.collection}'`.
- **Cách so:**
  - So từng bản ghi theo `route.idField`. Chỉ tính bản ghi có `scopeOfItem == scope`.
  - Bản ghi **có trước** (thuộc scope) mà **không còn sau**, hoặc **đã đổi sang scope khác**, thì sinh `DeleteOp`.
  - Với ô đếm: nếu chỉ ô đếm đổi thì sinh `IncrementOp(delta = sau - trước)`. Nếu cả trường khác cũng đổi thì sinh `UpsertOp` cho các trường khác (không kèm ô đếm), cộng thêm `IncrementOp`.

- [ ] **Step 1:** Viết test:
  - **Thêm:** thêm món đi chợ thì ra một `UpsertOp` với path `families/F1/shoppingList`.
  - **Sửa:** đổi tên một việc thì ra một `UpsertOp`. Không đổi gì thì danh sách rỗng.
  - **Xoá:** xoá một khoản chi thì ra một `DeleteOp`.
  - **Đổi sang Cá nhân:** một ghi chú đổi `spaceOwner` từ `FAMILY` sang `PERSONAL` thì ra `DeleteOp`. Không có op nào chứa dữ liệu Cá nhân.
  - **Ô đếm:** `pillsLeft` của thuốc từ 20 xuống 19 thì ra đúng một `IncrementOp(field:'pillsLeft', delta:-1)`, không có `UpsertOp`.
  - **`menu`:** thêm món cho ngày `2026-12-05` thì ra `UpsertOp` id `2026-12-05`.
- [ ] **Step 2:** Chạy test. Mong đợi FAIL.
- [ ] **Step 3:** Viết `diffForScope` theo cách so ở trên.
- [ ] **Step 4:** Chạy test. Mong đợi PASS.
- [ ] **Step 5:** Commit.

### Task 5: Bộ đồng bộ: gửi, nhận, trộn, nhớ bản đã gửi

**Files:**
- Create: `mobile/lib/core/sync/sync_engine.dart`
- Modify: `mobile/lib/core/state/app_state.dart`
  - Thêm `void applyRemoteJson(Map<String,dynamic> partial)`: gọi `_applyJson` rồi `_invalidateComputedCaches()` và `notifyListeners()`. Có lưu xuống máy, nhưng không báo cho bộ đồng bộ.
  - Thêm `Stream<void> get localChanges`: phát sau mỗi `_commit`.
- Test: `mobile/test/sync/two_devices_test.dart`

**Interfaces:**
- Consumes: `RemoteStore`, `diffForScope`, `syncRoutes`.
- Produces:
  ```dart
  enum SyncStatus { off, syncing, synced, offline, error }
  class SyncEngine {
    SyncEngine({required FamilyHubState state, required RemoteStore remote, required KeyValueStore local, required String deviceId});
    Future<void> start({required String familyId}); // tải hết, trộn, rồi nghe thay đổi
    Future<void> stop();
    ValueListenable<SyncStatus> get status;
    DateTime? get lastSyncedAt;
    Future<void> flush(); // gửi ngay, dùng trong test
  }
  ```
- **Cách chạy:**
  - Gom các lần đổi trong 800 ms rồi tính diff.
  - Bản đã gửi lần trước lưu trên máy ở khoá `sync_shadow_{familyId}`, nhờ vậy tắt app rồi mở lại vẫn tính đúng phần chưa gửi.
  - Khi nhận thay đổi từ máy khác, cập nhật cả dữ liệu trên máy lẫn bản đã gửi, nên không sinh thao tác gửi ngược.
- **Thứ tự bản ghi khi trộn:** bản ghi đã có giữ nguyên vị trí. Bản ghi mới từ server chèn lên đầu (app đang dùng `insert(0)` cho mục mới). Bản ghi thuộc scope khác giữ nguyên.

- [ ] **Step 1:** Viết test hai máy. Máy A và máy B là hai `FamilyHubState` với dữ liệu trống (`completeOnboardingCreateNew`), dùng chung một `MemoryBackend`, `familyId: 'F1'`.
  - **Thêm:** A gọi `addShoppingText('Cà chua 1kg')`, rồi `flush()`. B có `shoppingList` chứa "Cà chua".
  - **Sửa hai mục khác nhau cùng lúc:** A sửa việc 1, B sửa việc 2, cả hai `flush()`. Cả hai máy có cả hai thay đổi.
  - **Sửa cùng một mục:** A rồi B cùng sửa tên một việc. Sau khi cả hai `flush()`, hai máy có cùng một tên, và chỉ có một bản ghi của việc đó.
  - **Xoá:** A xoá một khoản chi thì B không còn khoản đó.
  - **Ô đếm:** thuốc còn 10. A và B mỗi máy đánh dấu uống 1 viên khi đang ở chế độ mất mạng, rồi cùng có mạng lại. Cả hai máy thấy còn 8.
  - **Không lặp vòng:** sau khi B nhận thay đổi của A, số thao tác B gửi lên là 0. Đếm bằng hàm đếm trong `MemoryBackend`.
  - **Mất mạng rồi tắt app:** A ở chế độ mất mạng (`MemoryRemoteStore.offline = true`), thêm một việc, rồi bị huỷ. Tạo lại A với cùng `KeyValueStore` và `start()` khi có mạng. B thấy việc đó.
  - **Dữ liệu cá nhân:** A thêm một ghi chú Cá nhân. Không document nào trên server chứa tiêu đề ghi chú đó.
- [ ] **Step 2:** Chạy test. Mong đợi FAIL.
- [ ] **Step 3:** Viết `SyncEngine` và hai hàm nối trong `app_state.dart`, theo cách chạy và thứ tự trộn ở trên.
- [ ] **Step 4:** Chạy test hai máy và toàn bộ `flutter test`. Mong đợi PASS.
- [ ] **Step 5:** Commit "Đồng bộ: gửi, nhận, trộn dữ liệu Gia đình".

### Task 6: Đăng nhập Google và email, liên kết về sau

**Files:**
- Create: `mobile/lib/core/auth/auth_service.dart`, `mobile/lib/core/auth/firebase_auth_service.dart`
- Modify: `mobile/lib/core/state/identity_models.dart` (thêm `AuthProviderType.email`; `google` đã có)
- Test: `mobile/test/sync/auth_service_test.dart`

**Interfaces:**
- Produces:
  ```dart
  class AuthUser { final String uid; final String? email; final String? displayName; final List<String> providers; final bool emailVerified; }
  class AuthFailure implements Exception { final String messageVi; }
  abstract class AuthService {
    Stream<AuthUser?> get userChanges;
    AuthUser? get currentUser;
    Future<AuthUser> signInWithGoogle();
    Future<AuthUser> signInWithEmail(String email, String password);
    Future<AuthUser> registerWithEmail(String email, String password, {required String displayName});
    Future<void> sendPasswordReset(String email);
    Future<AuthUser> linkGoogle(); // tài khoản email thêm cách vào bằng Google
    Future<void> signOut();
  }
  class FakeAuthService implements AuthService { ... } // dùng cho test
  ```
- **Câu báo lỗi tiếng Việt** (`AuthFailure.messageVi`):
  - Sai mật khẩu: "Mật khẩu chưa đúng."
  - Email đã dùng: "Email này đã có tài khoản. Hãy đăng nhập."
  - Mật khẩu yếu: "Mật khẩu cần ít nhất 6 ký tự."
  - Không có mạng: "Chưa có mạng. Kết nối rồi thử lại."
  - Google đã gắn với tài khoản khác: "Tài khoản Google này đã dùng cho người khác."
  - Người dùng tự huỷ: không báo gì (ném `AuthCancelled`).

- [ ] **Step 1:** Viết test với `FakeAuthService`:
  - Đăng ký email, rồi `linkGoogle()`, thì `providers` có cả `password` và `google.com`.
  - Đăng nhập sai mật khẩu ném `AuthFailure` với `messageVi == 'Mật khẩu chưa đúng.'`.
  - `signOut()` làm `currentUser` thành null.
  - Test thêm hàm ánh xạ mã lỗi Firebase sang câu tiếng Việt: `mapFirebaseAuthCode('wrong-password')`, `'invalid-credential'`, `'email-already-in-use'`, `'weak-password'`, `'network-request-failed'`, `'credential-already-in-use'`.
- [ ] **Step 2:** Chạy test. Mong đợi FAIL.
- [ ] **Step 3:** Viết `FakeAuthService`, `mapFirebaseAuthCode` và `FirebaseAuthService`. Bản Firebase dùng `GoogleSignIn` trên mobile và `signInWithPopup` trên web.
- [ ] **Step 4:** Chạy test. Mong đợi PASS.
- [ ] **Step 5:** Commit.

### Task 7: Nhà trên server: tạo, mời, vào, rời

**Files:**
- Create: `mobile/lib/core/cloud/cloud_family_service.dart`
- Modify: `mobile/lib/core/state/app_state.dart`
  - Thêm `void bindCloudIdentity({required String uid, required String personId, required SpaceAccessLevel level})`: `currentActorPersonId` trả về `personId`. Khi đã gắn, `setActingMember` không còn tác dụng.
  - Thêm `void clearFamilyData()`: xoá mọi bản ghi thuộc phạm vi Gia đình, giữ Cá nhân và Két.
- Test: `mobile/test/sync/cloud_family_test.dart`

**Interfaces:**
- Consumes: `RemoteStore`, `AuthUser`, `SyncEngine`.
- Produces:
  ```dart
  class CloudFamilyService {
    CloudFamilyService({required RemoteStore remote, required FamilyHubState state, required SyncEngine sync});
    Future<String> createFamily(AuthUser user); // trả familyId; gửi dữ liệu Gia đình đang có lên
    Future<String> createInviteCode({Duration ttl = const Duration(days: 7), int maxUses = 10}); // mã 6 ký tự, bỏ các chữ dễ nhầm 0 O 1 I
    Future<JoinResult> joinWithCode(AuthUser user, String code);
    Future<void> leaveFamily();
    Future<void> signOutAndClear(); // dừng đồng bộ, xoá dữ liệu Gia đình trên máy
  }
  enum JoinResult { joined, notFound, expired, used, alreadyMember }
  ```
- **Dữ liệu trên server:**
  - `families/{fid}`: `{name, createdBy, createdAt}`.
  - `families/{fid}/members/{uid}`: `{personId, name, level: 'admin'|'member'|'senior', joinedAt}`.
  - `invites/{code}`: `{familyId, createdBy, expiresAt, maxUses, uses}`.
  - Vào nhà bằng mã thì tăng `uses` và tạo `members/{uid}` trong cùng một lần ghi.
- **Chặn gửi dữ liệu mẫu:** `createFamily` từ chối (ném `StateError`) khi `authAccount.isExploreMode` đang bật, hoặc khi dữ liệu vẫn là dữ liệu mẫu (nhận ra bằng khoản chi mẫu id `exp_1`). Màn hình (Task 8) sẽ gợi ý "Bắt đầu sổ mới" trước.

- [ ] **Step 1:** Viết test với `MemoryBackend`:
  - **Tạo nhà:** A tạo nhà, có `members/{uidA}` với level `admin`.
  - **Vào nhà:** A tạo mã, B `joinWithCode` được `joined`. B thấy dữ liệu Gia đình của A.
  - **Mã sai, hết hạn, hết lượt:** mã sai ra `notFound`. Mã quá hạn (đặt giờ giả) ra `expired`. Mã có `maxUses: 1` dùng lần hai ra `used`. Vào lại khi đã là thành viên ra `alreadyMember`.
  - **Đăng xuất:** `signOutAndClear()` làm `shoppingList`, `tasks`, `expenses` (phần Gia đình) trên máy rỗng, còn ghi chú Cá nhân vẫn còn.
  - **Dữ liệu mẫu:** `createFamily` trên state dữ liệu mẫu ném `StateError`.
- [ ] **Step 2:** Chạy test. Mong đợi FAIL.
- [ ] **Step 3:** Viết `CloudFamilyService` và hai hàm nối trong `app_state.dart`.
- [ ] **Step 4:** Chạy test và toàn bộ `flutter test`. Mong đợi PASS.
- [ ] **Step 5:** Commit.

### Task 8: Màn hình: đăng nhập, vào nhà, trạng thái đồng bộ

**Files:**
- Create: `mobile/lib/features/onboarding/presentation/sign_in_screen.dart`, `mobile/lib/features/settings/presentation/account_sync_section.dart`
- Modify: `mobile/lib/features/onboarding/presentation/onboarding_screen.dart`, `mobile/lib/features/settings/presentation/settings_screen.dart`, `mobile/lib/main.dart` (cung cấp `AuthService`, `CloudFamilyService` qua scope)
- Test: `mobile/test/sync/sign_in_flow_test.dart`

**Interfaces:**
- Consumes: `AuthService`, `CloudFamilyService`, `SyncEngine.status`, `SyncEngine.lastSyncedAt`.

- **Màn chào (onboarding)** có ba lựa chọn:
  - "Tạo sổ gia đình mới": đăng nhập, điền thông tin như hiện nay, rồi `createFamily`.
  - "Vào nhà bằng mã mời": đăng nhập, nhập mã, rồi `joinWithCode`.
  - "Dùng thử, không cần tài khoản": giữ như cũ, không đồng bộ.
- **Màn đăng nhập:**
  - Nút "Tiếp tục với Google" là nút chính, màu emerald.
  - Bên dưới là "Dùng email": ô email, ô mật khẩu, "Đăng nhập" / "Tạo tài khoản", "Quên mật khẩu".
  - Lỗi hiện bằng `AuthFailure.messageVi`.
- **Cài đặt, mục "Tài khoản & đồng bộ":**
  - Email hoặc tên Google đang dùng.
  - "Liên kết Google": chỉ hiện khi `providers` chưa có `google.com`.
  - Trạng thái đồng bộ:
    - synced: "Đã đồng bộ lúc HH:mm"
    - offline: "Chưa có mạng, sẽ gửi khi có mạng"
    - syncing: "Đang đồng bộ"
    - error: "Đồng bộ lỗi, thử lại" (có nút thử lại)
  - "Tạo mã mời" (chỉ admin): hiện mã 6 ký tự và hạn dùng, có nút chia sẻ.
  - "Đăng xuất": nút viền đỏ. Hỏi lại bằng `showHubDialog` với câu "Dữ liệu gia đình trên máy này sẽ được xoá. Dữ liệu vẫn còn trên server, đăng nhập lại để lấy về."
- **Màn "Vào nhà bằng mã mời":** báo theo `JoinResult`:
  - notFound: "Không có mã này. Kiểm tra lại."
  - expired: "Mã đã hết hạn. Xin người mời mã mới."
  - used: "Mã đã dùng hết lượt."
  - alreadyMember: "Bạn đã ở trong nhà này."

- [ ] **Step 1:** Viết widget test với `FakeAuthService` và `MemoryBackend`:
  - **Đăng nhập:** từ màn chào bấm "Tạo sổ gia đình mới", rồi "Tiếp tục với Google", điền tên, rồi lưu. Vào được Hôm nay, và trên server có `families/*`.
  - **Mã sai:** "Vào nhà bằng mã mời" nhập mã sai thì thấy "Không có mã này. Kiểm tra lại."
  - **Liên kết Google:** tài khoản email thấy "Liên kết Google". Bấm xong thì nút biến mất.
  - **Đăng xuất:** "Đăng xuất" hỏi lại, xác nhận xong thì về màn chào.
- [ ] **Step 2:** Chạy test. Mong đợi FAIL.
- [ ] **Step 3:** Viết hai màn mới và sửa ba file theo mô tả ở trên. Theo luật giao diện sẵn có (`HubButton`, `openFullScreenForm`, `showHubSnackBar`).
- [ ] **Step 4:** Chạy test và toàn bộ `flutter test`. Mong đợi PASS.
- [ ] **Step 5:** Commit.

### Task 9: Luật Firestore và test luật

**Files:**
- Create: `firebase/firestore.rules`, `firebase/firestore.indexes.json`, `firebase/package.json`, `firebase/tests/rules.test.ts`

**Luật:**
- **`families/{fid}` và mọi thứ bên dưới:**
  - Đọc và ghi khi `exists(/databases/$(db)/documents/families/$(fid)/members/$(request.auth.uid))`.
  - Riêng `members/*` và document `spaceSettings`: chỉ thành viên có `level == 'admin'` mới ghi. Ngoại lệ: một người được tự tạo `members/{uid}` của chính mình khi có lời mời hợp lệ (`getAfter` thấy `invites/{code}.uses` tăng đúng 1, chưa hết hạn, `familyId` khớp).
  - Người có level `senior` chỉ được ghi vào `medTakes`, `familyMessages`, `eventRsvps`.
- **`invites/{code}`:**
  - Ai đã đăng nhập cũng được `get` (không được `list`).
  - Chỉ admin của nhà đó được tạo.
  - Chỉ được tăng `uses` lên 1.
- **Mọi đường dẫn khác:** chặn.

- [ ] **Step 1:** Viết test luật với `@firebase/rules-unit-testing`:
  - **Người ngoài:** không đọc được `families/F1/tasks`.
  - **Thành viên:** đọc và ghi được `tasks`, nhưng không ghi được `members/*`.
  - **Admin:** ghi được `members/*`.
  - **Vào nhà:** người có mã hợp lệ tự thêm mình được. Mã hết hạn thì không.
  - **Ông bà (`senior`):** ghi được `medTakes`, không ghi được `expenses`.
  - **Mã mời:** `list` trên `invites` bị chặn.
- [ ] **Step 2:** Chạy `cd firebase && npm test` (emulator Firestore). Mong đợi FAIL với luật rỗng. Nếu máy không có Java để chạy emulator thì ghi rõ trong PROGRESS và báo người dùng. Không bỏ qua bước này mà không báo.
- [ ] **Step 3:** Viết `firestore.rules` theo luật ở trên.
- [ ] **Step 4:** Chạy test. Mong đợi PASS.
- [ ] **Step 5:** Commit.

### Task 10: Nối Firestore thật, thử hai máy, ghi tài liệu

**Files:**
- Create: `mobile/lib/core/sync/firestore_remote_store.dart`
- Modify: `mobile/lib/main.dart` (khi `FirebaseBootstrap.isReady` thì dùng Firestore, không thì tắt đồng bộ), `docs/PROGRESS.md`, `README.md` (cách tạo project Firebase)
- Test: `mobile/test/sync/firestore_remote_store_test.dart` (dùng gói `fake_cloud_firestore`)

**Interfaces:**
- Produces: `class FirestoreRemoteStore implements RemoteStore`.
  - `apply` gộp mọi thao tác vào một `WriteBatch`.
  - `IncrementOp` dùng `FieldValue.increment`.
  - `_at` dùng `FieldValue.serverTimestamp()`.
  - `watch` dùng `snapshots(includeMetadataChanges: false)`.
  - Bật lưu tạm offline của Firestore, giới hạn bộ nhớ đệm 100 MB.

- [ ] **Step 1:** Viết test dùng `fake_cloud_firestore`, chạy cùng nhóm kịch bản với test `MemoryRemoteStore` ở Task 2 (tách thành một hàm test dùng chung cho cả hai bản).
- [ ] **Step 2:** Chạy test. Mong đợi FAIL.
- [ ] **Step 3:** Viết `FirestoreRemoteStore`.
- [ ] **Step 4:** Chạy toàn bộ `flutter test`. Mong đợi PASS.
- [x] **Step 5:** Người dùng đã làm xong (project `gia-ky`, file đã đặt ở `mobile/android/app/google-services.json`, khoá ký cố định `mobile/android/app/familyhub-dev.jks`):
  - Tạo project Firebase, chuyển sang gói Blaze, đặt cảnh báo ngân sách.
  - Tạo Firestore ở `asia-southeast1`.
  - Bật đăng nhập Google và Email/Password.
  - Thêm app Android `com.giaky.familyhub` (kèm SHA-1 của khoá ký).
  - Gửi `google-services.json`.
- [ ] **Step 6:** Khi người dùng cho phép, build APK. Người dùng thử trên hai điện thoại theo danh sách:
  - Thêm món đi chợ: máy kia thấy trong vài giây.
  - Bật chế độ máy bay, thêm việc, tắt chế độ máy bay: máy kia thấy.
  - Đăng xuất: dữ liệu gia đình biến mất. Đăng nhập lại: lấy về đủ.
  - Mã mời trên máy thứ ba.
- [ ] **Step 7:** Thêm một mục vào PROGRESS. Commit.

---

## Các phần sau (mỗi phần một kế hoạch riêng)

- **Phần 2, Dòng họ:**
  - Bật `SyncScope.clan`: `clans/{clanId}/...`.
  - Gia phả: mỗi người một document. Hai người sửa hai người khác nhau không đè nhau.
  - Quỹ họ: mỗi khoản thu chi một document chỉ thêm, không sửa, nên không lệch tiền.
  - Khuyến học, lời mời họ.
  - Luật theo ban và nhiệm vụ (thủ quỹ, thư ký, trưởng chi).
- **Phần 3, Thông báo đẩy:**
  - Cloud Functions bắt sự kiện Firestore và gửi qua FCM: SOS, tin nhắn, lời mời, việc được giao.
  - Hàm chạy theo lịch nhắc giỗ, hạn đăng kiểm.
  - Nhân tiện chuyển kiểm tra mã mời (Task 7) sang một hàm `callable`, để luật đơn giản hơn.
- **Phần 4, Ảnh, Web và Két:**
  - Ảnh (khuyến học, gia phả, nếp nhà, thiết bị) lên Cloud Storage. Ảnh được nén trước khi gửi.
  - Build Flutter web, Firebase Hosting.
  - Đồng bộ Két: chỉ gửi bản đã mã hoá, khoá không rời máy.
