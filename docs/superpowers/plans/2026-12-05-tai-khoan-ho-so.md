# Tài khoản, Hồ sơ & Tách dữ liệu mẫu — Kế hoạch triển khai

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.
>
> **Trình tự:** Thực hiện trên nhánh `claude/tai-khoan-ho-so` (tạo từ `main` mới nhất `8d456f6`), làm **trước** phần 2 Dòng họ (`docs/superpowers/plans/2026-12-04-dong-bo-dong-ho.md`).

**Mục tiêu:** Tách hẳn dữ liệu mẫu khỏi dữ liệu thật để máy mới sạch hoàn toàn và không tự đặt nhắc mẫu; gom về một hệ tài khoản Firebase duy nhất; dùng một nguồn chuẩn `myPersonId` cho "tôi" đồng bộ sang hồ sơ, thành viên, cây gia phả và `members/{uid}.name`; hoàn thiện luồng màn chào, hồ sơ dùng chung, rời nhà và đăng xuất xoá sạch dữ liệu trên máy.

**Kiến trúc:**
- `FamilyHubState()` và `GenealogyState()` bắt đầu trống; mọi dữ liệu mẫu chỉ tồn tại qua `FamilyHubState.sample()` và `GenealogyState.sample()`.
- Chế độ "Dùng thử" chạy trên bản mẫu riêng lưu ở khoá `family_hub_demo`, tách hẳn khỏi `family_hub_state_v1`, không đặt nhắc giờ và không phát `localChanges` / không bao giờ gửi lên `families/`.
- Chỉ còn một hệ tài khoản Firebase (`AuthService` / `FirebaseAuthService` + `AccountSyncSection`), đồng bộ `AuthAccount` từ `AuthUser` và kiểm tra phiên lúc mở app.
- Một nguồn chuẩn `FamilyHubState.myPersonId` thay cho 3 cách tính rời rạc; sửa hồ sơ hoặc thẻ thành viên của mình cập nhật đồng bộ `PersonRecord`, `SpaceMember`, cây gia phả và `families/{fid}/members/{uid}.name` (kèm mở luật Firestore cho phép thành viên tự đổi trường `name` của chính mình).
- Một bước `"Hồ sơ của bạn"` dùng chung cho tạo nhà và vào nhà bằng mã; đăng xuất xoá sạch mọi dữ liệu tài khoản trên máy (gồm cả tệp Két đã mã hoá) và luôn gọi `GoogleSignIn.instance.signOut()`.

**Công nghệ:** Flutter, `firebase_auth`, `google_sign_in`, `cloud_firestore`, `sqflite`, `flutter_test`, `MemoryRemoteStore`, Firebase Rules Emulator (`firebase/tests/rules.test.ts`).

**Spec:** Đề xuất đã duyệt của chủ dự án (5 bước Tài khoản & Hồ sơ), `docs/superpowers/BAN-GIAO-dong-bo.md` mục 3 và 4.

---

## Global Constraints

- **Điều kiện chạy test & kiểm tra tĩnh:**
  - Chỉ commit khi toàn bộ `cd mobile && flutter test` in `All tests passed!`.
  - Không chạy `dart format` cho file có sẵn.
  - `cd mobile && flutter analyze lib`: không thêm cảnh báo mới (chấp nhận sẵn: các deprecation của `material.dart`, và `unnecessary_import` ở `kinship_lookup_screen.dart:5`, `vault_screen.dart:2`).
  - Khi sửa `firebase/firestore.rules`, chạy `cd firebase && npm test` (cần Java cho emulator) và nhắc người dùng đưa luật mới lên Firebase (`npx firebase deploy --only firestore:rules,firestore:indexes --project gia-ky`).
- **Quy tắc giao diện:**
  - Tiếng Việt đơn giản, không dùng emoji.
  - Chế độ người cao tuổi: chữ trên nút và nhãn không xuống dòng (dùng `hubButtonLabel`, `maxLines: 1`, `softWrap: false`, `overflow: TextOverflow.ellipsis`).
  - Không điền sẵn giá trị giả (không điền sẵn `"Hà Nội"`, giới tính mặc định, tên/email/ngân sách/PIN mẫu).
  - Một kiểu chọn thống nhất (`HubChoiceChips`, `HubProvincePicker`, `HubSelectField`), màu chính xanh ngọc (`AppTheme.primaryEmerald`).
  - Menu `"⋮"` mở bottom sheet (`showHubActionSheet`).
  - Nút xoá / hành động nguy hiểm (`"Rời nhà"`, `"Đăng xuất"`) dùng viền đỏ (`hubDangerOutlinedStyle`).
- **Quy tắc dữ liệu & đồng bộ:**
  - Dữ liệu Cá nhân, Dòng họ, Két, bản Dùng thử (`family_hub_demo`) không bao giờ lên `families/`.
  - Ảnh đại diện để sang phần 4 (không làm trong nhánh này).
- **Quy tắc bàn giao & commit:**
  - Commit viết bằng tiếng Việt, không tạo dòng `Claude-Session` giả.
  - Ghi tiến độ và các quyết định (`Ruling`) vào `.superpowers/sdd/2026-12-05-tai-khoan-ho-so/progress.md`.
  - Build bản v8 cho người dùng (chỉ `app-arm64-v8a-release.apk`):
    `flutter build apk --release --split-per-abi --target-platform android-arm64 --obfuscate --split-debug-info=build/symbols`

## Review Focus

1. **Sạch tuyệt đối khi mở máy mới & tạo nhà mới (Task 1a, 1b):** `FamilyHubState()` không có bất kỳ bản ghi mẫu hay nhắc giờ nào; sau `completeOnboardingCreateNew` không còn sót `hung.nguyen@familyhub.vn`, `"Trần Thị Mai"`, quê/trưởng họ/chi/lời tựa mẫu, ngân sách `25000000`/`8000000`/`30000000`, `genealogy.history`, PIN két `'1234'`.
2. **Cách ly tuyệt đối bản Dùng thử (Task 1b):** Dùng thử ghi riêng ở `family_hub_demo`, không bao giờ chạm `family_hub_state_v1`, không đặt nhắc giờ nào, không gửi lên `families/`. Thoát Dùng thử xoá `family_hub_demo` và trả về sổ thật (nếu có) hoặc màn chào trống (nếu chưa có). Nâng cấp máy cũ (chạy **1 lần** theo khoá `family_hub_migration_clean_sample_v1`): huỷ **toàn bộ** nhắc giờ đang có trên máy qua `alarmService.cancelAll()` (không dựa danh sách mã `101-103`, `9100-9102`) rồi đặt lại nhắc cho dữ liệu thật; **không bao giờ xoá `family_hub_state_v1` nếu máy đang nối nhà trên máy chủ (`cloudUid` hoặc `cloudFamilyId`)**, kể cả khi `onboardingCompleted == false`; chỉ xoá `family_hub_state_v1` khi không có liên kết cloud và còn cờ `isExploreMode` hoặc `onboardingCompleted == false`. Máy cũ đã có sổ thật được giữ nguyên và dọn **1 lần** các giá trị còn sót TRÙNG ĐÚNG chữ mẫu (`authAccount.email`/`userProfile.email == 'hung.nguyen@familyhub.vn'`, nếu đang đăng nhập Firebase thì lấy lại `signedInEmail`; `emergencyGrant` tên `'Trần Thị Mai'` hoặc `'Trần Thị Mai (Vợ)'` → xoá, tắt; `clanHometown`/`clanHeadName`/`clanBranch`/`genealogyBookPreface` trùng mẫu → xoá; `genealogy.history` → xoá), **không động vào `monthlyBudget` và PIN két (`vaultPin`, `vaultPinInitialized`)**.
3. **Không còn tài khoản giả & không báo sai mất phiên lúc mất mạng (Task 2):** Không còn `showAccountAuthSheet`, OTP `686868`, `signInWithPhoneOtp`, `signInWithGoogle`, `signOutAccount`. Mở app lúc mất mạng (`network-request-failed`) KHÔNG báo nhầm mất phiên; chỉ báo `"Phiên đăng nhập đã hết, đăng nhập lại"` khi `currentUser == null`, `uid` lệch hoặc `reload()` báo phiên hết hạn/thu hồi.
4. **Một `myPersonId` & an toàn khi chọn "Tôi trên cây gia phả" (Task 3):** Chọn người trên cây gia phả CHỈ nối id, đặt ego, bỏ đánh dấu "đã nhận" ở người cũ và đánh dấu người mới — KHÔNG chép tên/SĐT/ngày sinh sang người được chọn. Sửa hồ sơ mới cập nhật đồng bộ `PersonRecord`, `SpaceMember`, cây gia phả và `families/{fid}/members/{uid}.name` (luật Firestore chỉ cho tự sửa `['name', '_by', '_at']`, không nâng quyền hay sửa trường khác).
5. **Không tạo sổ ngầm & đăng xuất sạch tuyệt đối (Task 4a, 4b):** Bấm lùi từ bước hồ sơ (cả nút mũi tên lẫn nút Back Android) hỏi `"Thoát và đăng xuất?"`, không ghi sổ ngầm. Đăng xuất xoá sạch sổ gia đình, hồ sơ, cây, mục Cá nhân, Két (gồm cả file mã hoá trên đĩa), nhắc giờ và cả hai khoá lưu trữ; `FirebaseAuthService.signOut()` luôn khởi tạo và gọi `GoogleSignIn.instance.signOut()` kể cả sau khi mở lại app.

## Điểm cần chốt nhanh khi duyệt kế hoạch

1. **Màn chào khi không có Firebase:** Hiện bản không có Firebase có 3 thẻ (`"Tạo gia đình mới"`, `"Tôi có mã mời"`, `"Máy của ông bà"`) + `"Xem thử..."`. Theo đề xuất đã duyệt, kế hoạch ẩn luôn **`"Tôi có mã mời"`** (bên cạnh `"Máy của ông bà"`) ở bản không có Firebase, đổi thẻ tạo sổ cục bộ thành **`"Dùng một mình trên máy này"`** (mở bước hồ sơ tạo sổ trên máy này), nên màn chào bản không có Firebase chỉ còn **`"Dùng một mình trên máy này"`** và **`"Dùng thử"`**.
2. **Đồng bộ tự sửa thẻ của thành viên không phải quản trị:** Vì `spaceSettings` chỉ cho quản trị ghi trên Firestore, khi thành viên thường tự sửa thẻ của mình (hoặc sửa hồ sơ), máy đó ghi vào `persons/{myPersonId}` và `families/{fid}/members/{uid}.name` (được luật mới cho phép). Máy quản trị nhận `members` và `persons` sẽ tự cập nhật lại tên/liên hệ trên thẻ thành viên để cả nhà thấy ngay.
3. **Luật Firestore mới:** Sau Task 3 cần đưa `firebase/firestore.rules` mới lên project `gia-ky` để thành viên thường tự cập nhật được `members/{uid}.name` trên máy thật.

---

## Cấu trúc file thay đổi

| File | Vai trò |
|---|---|
| `mobile/lib/core/state/identity_models.dart` | Bỏ giá trị mẫu mặc định ở `AuthAccount`, thêm `AuthAccount.sample()`, cập nhật `isCloudAuthenticated` |
| `mobile/lib/core/state/settings_models.dart` | Bỏ mặc định mẫu ở `AppSettings` (PIN trống), `UserProfileSettings` (trống + thêm `gender`, `province`), `SpaceSettings` (`monthlyBudget = 0`, tách `createDefaults()` và `createSampleDefaults()`) |
| `mobile/lib/core/state/inbox_models.dart` | `FamilyMessage.fromJson` không mặc định `senderPersonId: 'm5'` |
| `mobile/lib/features/genealogy/data/genealogy_state.dart` | `GenealogyState()` trống, `GenealogyState.sample()` cho dữ liệu mẫu; sửa `loadFromJson` luôn xoá `_history` và cho phép nạp danh sách `members` rỗng |
| `mobile/lib/core/notifications/local_alarm_service.dart` | Thêm `cancelAll()` vào `LocalAlarmService`, `MockLocalAlarmService` (`cancelAllCalls`) và `NativeLocalAlarmService` |
| `mobile/lib/core/state/app_state.dart` | `FamilyHubState()` trống, `FamilyHubState.sample()`; `enterExploreMode` / `exitExploreMode` lưu ở `family_hub_demo`; nâng cấp máy cũ 1 lần (`cancelAll()`, dọn chữ mẫu trùng, an toàn cloud) & đặt lại nhắc thật; bỏ `keepPrivateDataFrom`, `resetToDefaultData`, `signInWithPhoneOtp`, `signInWithGoogle`, `signOutAccount`; thêm `myPersonId`, `syncFromFirebaseUser`, `cloudSessionExpired`, `linkMyGenealogyMember`, `clearAllAccountData`; sửa `_rebuildPersonRegistry`, `syncPersonFields`, `updateUserProfile`, `updateSpaceMember`, `applyCloudMembers`, `applyRemoteJson`; bỏ tự điền `'Hà Nội'` |
| `mobile/lib/core/auth/auth_service.dart`, `firebase_auth_service.dart` | Thêm `verifySession()`; sửa `signOut()` luôn khởi tạo & gọi `GoogleSignIn.instance.signOut()` kể cả sau khi mở lại app |
| `mobile/lib/core/cloud/cloud_family_service.dart` | Bỏ `_demoExpenseId = 'exp_1'` và `hasSampleRecords`; dùng `state.myPersonId` và tên hồ sơ cho `members/{uid}.name`; `FamilyMembership` kèm `familyName`; `JoinOutcome` kèm `familyName` và `memberCount`; `signOutAndClear()` gọi `clearAllAccountData()` |
| `mobile/lib/core/sync/sync_engine.dart` | Tự đồng bộ `families/{fid}/members/{uid}.name` (merge) khi tên hồ sơ đổi |
| `mobile/lib/core/widgets/hub_select.dart`, `member_picker.dart` | `HubChoiceChips.value` cho phép `null` (giới tính để trống); bỏ `province = 'Hà Nội'` ở `member_picker.dart:384` |
| `mobile/lib/features/onboarding/presentation/onboarding_screen.dart`, `sign_in_screen.dart`, `account_identity_sheets.dart` | Màn chào có Firebase 4 lựa chọn (ẩn `"Máy của ông bà"`), màn chào không có Firebase ẩn cả `"Máy của ông bà"` lẫn `"Tôi có mã mời"` (chỉ còn `"Dùng một mình trên máy này"` và `"Dùng thử"`), bước "Hồ sơ của bạn" dùng chung (`HubProvincePicker`, giới tính trống, email đăng ký không hỏi lại tên), hỏi `"Thoát và đăng xuất?"` khi bấm lùi; `SignInOutcome`; bỏ `startCleanBookIfSample` và `showAccountAuthSheet` |
| `mobile/lib/features/settings/presentation/settings_screen.dart`, `account_sync_section.dart` | Bỏ `"Đặt lại dữ liệu mẫu"`, thay thẻ tài khoản giả ở Tab 1 bằng `AccountSyncSection`, sửa `"Tôi trên cây gia phả"` gọi `linkMyGenealogyMember`, thêm giới tính & `HubProvincePicker` vào `_showEditProfileDialog`, hiển thị ngân sách `0` là `'Chưa đặt'`, thêm nút `"Rời nhà"` viền đỏ, cảnh báo đăng xuất gợi ý sao lưu Két, gộp lối mở lại màn chào |
| `mobile/lib/features/members/presentation/member_profile_screen.dart`, `mobile/lib/features/hub/presentation/space_hub_screen.dart`, `mobile/lib/features/today/presentation/today_screen.dart` | Cho thành viên không phải quản trị tự sửa thẻ của mình; đổi nút Tài khoản ở `SpaceHubScreen` dẫn sang Cài đặt thật; ẩn thẻ thời tiết khi chưa có tỉnh và chưa có GPS |
| `mobile/lib/main.dart` | Kiểm tra phiên Firebase lúc mở app + nghe `userChanges`, hiện thanh `"Phiên đăng nhập đã hết, đăng nhập lại"`, đổi thanh xem thử sang nút `"Thoát dùng thử"` gọi `exitExploreMode()` |
| `firebase/firestore.rules`, `firebase/tests/rules.test.ts` | Cho phép `isMember(fid) && uid == request.auth.uid` tự sửa `['name', '_by', '_at']` trên `families/{fid}/members/{uid}` + test luật |

---

### Task 1a (Bước 1, phần 1): Tách `FamilyHubState()` trống khỏi `FamilyHubState.sample()` và bỏ mặc định mẫu

**Files:**
- Modify:
  - `mobile/lib/core/state/identity_models.dart` (`AuthAccount` ~125-227)
  - `mobile/lib/core/state/settings_models.dart` (`AppSettings` ~153-296, `UserProfileSettings` ~353-471, `SpaceSettings` ~840-1160)
  - `mobile/lib/core/state/inbox_models.dart` (`FamilyMessage.fromJson` ~360)
  - `mobile/lib/features/genealogy/data/genealogy_state.dart` (`GenealogyState` ~486-655, `loadFromJson` ~1284-1309)
  - `mobile/lib/core/state/app_state.dart` (constructor ~1833-1853, 35 field mẫu, `_emergencyGrant` ~11223, `completeOnboardingCreateNew` ~2801-3077, `clearFamilyData` ~2215, `_applyJson` ~12889)
  - `mobile/lib/features/settings/presentation/settings_screen.dart` (hiển thị & sửa `monthlyBudget == 0` ở ~1559-1562 và ~2422-2439)
- Test (cập nhật sang `sample()` cho các test phụ thuộc dữ liệu mẫu):
  - **32 file cần `FamilyHubState.sample()`:** `assets_test.dart`, `clan_roles_test.dart`, `clan_sides_privacy_test.dart`, `dot2a_test.dart`, `dot2b_test.dart`, `dot2c_test.dart`, `education_test.dart`, `emergency_card_test.dart`, `feedback_fixes_test.dart`, `finance_deep_test.dart`, `fund_deep_test.dart`, `genealogy_deep_test.dart`, `genealogy_spouses_test.dart`, `health_test.dart`, `heritage_deep_test.dart`, `inbox_deep_test.dart`, `inbox_notifications_test.dart`, `invitations_lunar_test.dart`, `kinship_tomb_merge_test.dart`, `kitchen_deep_test.dart`, `kitchen_test.dart`, `leftovers_test.dart`, `members_messages_test.dart`, `messages_deep_test.dart`, `notes_deep_test.dart`, `scholarship_deep_test.dart`, `scholarship_test.dart`, `senior_deep_test.dart`, `sync/bootstrap_test.dart`, `sync/sync_diff_test.dart`, `sync/sync_routes_test.dart`, `tasks_plans_test.dart`.
  - **5 file gọi `GenealogyState()` trực tiếp:** `genealogy_state_test.dart`, `genealogy_deep_test.dart`, `clan_sides_privacy_test.dart`, `kinship_tomb_merge_test.dart`, `app_spec_test.dart` (các case dùng cây mẫu chuyển sang `GenealogyState.sample()`).
  - **File hỗn hợp (đổi riêng các case mẫu sang `sample()`, giữ nguyên case tài khoản sạch dùng `FamilyHubState()`):** `app_spec_test.dart` (gồm cả `const FamilyHubApp()` ở L302, L364 → `FamilyHubApp(initialState: FamilyHubState.sample())`), `clan_optin_test.dart` (L31-33, L64-73), `demo_extras_test.dart` (5 chỗ test demo extras), `settings_deep_test.dart` (L9-26), `sync/cloud_family_test.dart` (`createDemo()`), `sync/sign_in_flow_test.dart` (những test còn giả định sample trước Task 1b).
  - **Mở rộng test sạch:** `mobile/test/new_account_clean_test.dart`.

**Interfaces:**
- Produces:
  - `GenealogyState()` (trống: `_members = []`, `_edges = []`, `_egoMemberId = ''`, `_history = []`) và `GenealogyState.sample()`.
  - `const AuthAccount(...)` (trống: `phone = ''`, `email = ''`, `displayName = ''`, `claimedPersonId = null`, `onboardingCompleted = false`, `isExploreMode = false`) và `const AuthAccount.sample()`.
  - `const AppSettings(...)` (`vaultPin = ''`, `vaultPinInitialized = false`) và `const AppSettings.sample()` (`vaultPin = '1234'`, `vaultPinInitialized = true`).
  - `const UserProfileSettings(...)` (mọi chuỗi rỗng) và `const UserProfileSettings.sample()`.
  - `SpaceSettings.createDefaults()` (trống, `monthlyBudget: 0`, các trường dòng họ rỗng, `members: const []`, giữ nguyên bảng `enabledModules` mặc định) và `SpaceSettings.createSampleDefaults()`.
  - `FamilyHubState(...)` (trống hoàn toàn, không gọi `_addDemoExtras()`, không đặt nhắc giờ nào) và `FamilyHubState.sample({LocalAlarmService? alarmService, LocalKeyValueStore? storage, VaultCryptoService? cryptoService, GenealogyState? genealogy, bool? withDemoExtras, bool isExploreMode = false})`.

**Lưu ý kỹ thuật (pitfalls):**
- `GenealogyState.loadFromJson` (`genealogy_state.dart:1285-1298`): phải luôn `_history.clear()` dù `json['history']` là `null` (tránh sót lịch sử sửa cây), và đổi `if (rawMembers != null && rawMembers.isNotEmpty)` thành `if (rawMembers != null)` (cho phép nạp cây rỗng).
- `FamilyHubState()` trống không được để `_rebuildPersonRegistry()` tạo bản ghi ma `_persons['']` khi `claimedPersonId == null && linkedGenealogyMemberId == ''`.
- `AppSettings.fromJson`: nếu bản lưu cũ có `vaultPin` khác rỗng mà thiếu khoá `vaultPinInitialized`, suy luận `vaultPinInitialized = pin.isNotEmpty`; ngược lại mặc định `false`.
- `AuthAccount.fromJson`: nếu bản lưu cũ thiếu `onboardingCompleted`, mặc định `true` để không đẩy máy thật cũ ra màn chào.
- `settings_screen.dart:1561, 2422-2439`: khi `cfg.monthlyBudget <= 0`, hiển thị `'Chưa đặt'` thay cho `'0.0 triệu đ'`; ô nhập để trống và cho phép lưu `0` thay vì ép `15` triệu.

- [ ] **Step 1: Viết test hỏng trong `mobile/test/new_account_clean_test.dart`.**
  - `FamilyHubState() mới khởi tạo trống hoàn toàn và không đặt nhắc nào`: dùng `FakeAlarmService` (ghi lại mọi `scheduleMedicineReminder`/`scheduleOneShotReminder`), kiểm tra `expenses`, `tasks`, `medicineDoses`, `vaultDocs`, `genealogy.members`, `genealogy.history`, `allPersons`, `spaceSettings(AppSpace.family).members` đều rỗng, `needsOnboarding == true`, `isExploreMode == false`, `appSettings.vaultPin == ''`, `appSettings.vaultPinInitialized == false`, danh sách nhắc đã đặt rỗng.
  - `sau completeOnboardingCreateNew không còn sót 6 giá trị mẫu`: kiểm tra `authAccount.email == ''`, `userProfile.email == ''`, `emergencyGrant.grantedToName == ''` và `active == false`, `spaceSettings(AppSpace.clan)` có `clanHometown == ''`, `clanHeadName == ''`, `clanBranch == ''`, `genealogyBookPreface == ''`, `monthlyBudget == 0` ở cả 3 không gian (`personal`, `family`, `clan`), `genealogy.history` rỗng (kể cả khi trước đó có sửa cây trên `sample()`), `appSettings.vaultPin == ''` và `needsInitialPinSetup == true`.
- [ ] **Step 2: Chạy `flutter test test/new_account_clean_test.dart`, thấy hỏng.**
- [ ] **Step 3: Cài đặt sạch mặc định model, `GenealogyState`/`GenealogyState.sample()`, `FamilyHubState`/`FamilyHubState.sample()`, và sửa hiển thị ngân sách `0`.**
  - Chuyển toàn bộ 35 khởi tạo mẫu trong `app_state.dart` vào một hàm private `_loadSampleSeed({bool? withDemoExtras})` chỉ gọi từ `FamilyHubState.sample()`.
  - Trong `FamilyHubState.sample(...)`: dùng `GenealogyState.sample()`, `AuthAccount.sample()`, `AppSettings.sample()`, `UserProfileSettings.sample()`, `SpaceSettings.createSampleDefaults()`, `_clanEnabled = true`, `_emergencyGrant` mẫu, rồi `_initDefaultSpaceInstances()`, `_rebuildPersonRegistry()`, `if (withDemoExtras ?? FamilyHubState.withDemoExtras) _addDemoExtras()`. Không tự đặt nhắc khi `isExploreMode == true`.
  - Cập nhật `completeOnboardingCreateNew` reset `_emergencyGrant` về rỗng, giữ PIN rỗng nếu chưa đặt, xoá `genealogy.history`.
- [ ] **Step 4: Chuyển các test cũ cần dữ liệu mẫu sang `FamilyHubState.sample()` / `GenealogyState.sample()`.**
  - Giữ nguyên `test/flutter_test_config.dart` (`FamilyHubState.withDemoExtras = false`) để các test `sample()` tiếp tục dùng bộ mẫu nhỏ như trước, còn `demo_extras_test.dart` dùng `FamilyHubState.sample(withDemoExtras: true)`.
- [ ] **Step 5: Chạy toàn bộ `cd mobile && flutter test` (phải in `All tests passed!`) và `flutter analyze lib` (không cảnh báo mới).**
- [ ] **Step 6: Commit** `"Dữ liệu: tách FamilyHubState() trống khỏi FamilyHubState.sample()"`.

---

### Task 1b (Bước 1, phần 2): Bản Dùng thử riêng ở `family_hub_demo`, bỏ `exp_1`/hàm dọn cũ, nâng cấp máy cũ 1 lần & huỷ toàn bộ nhắc cũ

**Files:**
- Modify:
  - `mobile/lib/core/notifications/local_alarm_service.dart` (thêm `Future<void> cancelAll()` vào `LocalAlarmService`, `MockLocalAlarmService` kèm `cancelAllCalls`, và `NativeLocalAlarmService` gọi `_plugin.cancelAll()`)
  - `mobile/lib/core/state/app_state.dart` (`storageKey`, `demoStorageKey`, `migrationCleanSampleV1Key`, `loadFromStorage` nhận `signedInEmail`, `_persist`, `_commit`, `_clearToEmptyState`, `_rescheduleAllRealAlarms`, `enterExploreMode`/`exitExploreMode` thay cho `completeOnboardingExploreMode`/`leaveExploreMode`, bỏ `keepPrivateDataFrom` và `resetToDefaultData`, chặn đặt nhắc khi `isExploreMode` ở `_scheduleInitialAlarms`, `_rescheduleDose`, `_scheduleTaskReminder`, `_scheduleEventReminder`, và `completeOnboardingCreateNew` dùng `alarmService.cancelAll()` thay danh sách mã cứng)
  - `mobile/lib/core/cloud/cloud_family_service.dart` (bỏ `_demoExpenseId = 'exp_1'`, bỏ `hasSampleRecords`, `hasSampleData` chỉ kiểm `_state.isExploreMode`, bỏ kiểm `exp_1` trong `createFamily`)
  - `mobile/lib/features/onboarding/presentation/sign_in_screen.dart` (bỏ `startCleanBookIfSample`)
  - `mobile/lib/features/onboarding/presentation/onboarding_screen.dart` (bỏ `_beforeClean`, bỏ gọi `startCleanBookIfSample` và `keepPrivateDataFrom`; `_explore` gọi `await state.enterExploreMode()`)
  - `mobile/lib/features/settings/presentation/settings_screen.dart` (bỏ nút `"Đặt lại dữ liệu mẫu"` và `_confirmResetData`)
  - `mobile/lib/features/settings/presentation/account_sync_section.dart` (đổi kiểm `cloud.family.hasSampleData` → `state.isExploreMode`)
  - `mobile/lib/main.dart` (truyền `signedInEmail` từ `FirebaseAuthService().currentUser?.email` vào `loadFromStorage`; bỏ khởi đồng bộ khi `isExploreMode` trong `_resumeSync`; nút trên thanh xem thử gọi `await state.exitExploreMode()`)
- Test:
  - Create: `mobile/test/sample_isolation_test.dart`
  - Modify: `mobile/test/sync/cloud_family_test.dart` (cập nhật test `exp_1` sang `isExploreMode`), `mobile/test/sync/sign_in_flow_test.dart` (cập nhật 2 test dùng thử và bỏ test `"Đặt lại dữ liệu mẫu"`), `mobile/test/sync/two_devices_test.dart` (đổi `completeOnboardingExploreMode` → `enterExploreMode`), `mobile/test/app_spec_test.dart` (đổi chỗ kiểm explore mode).

**Interfaces:**
- Produces:
  - `Future<void> LocalAlarmService.cancelAll()`
  - `FamilyHubState.storageKey = 'family_hub_state_v1'`, `FamilyHubState.demoStorageKey = 'family_hub_demo'`, `FamilyHubState.migrationCleanSampleV1Key = 'family_hub_migration_clean_sample_v1'`.
  - `Future<void> enterExploreMode({bool? withDemoExtras})`: nếu đang ở sổ thật (`onboardingCompleted && !isExploreMode`) thì lưu sổ thật vào `storageKey` trước; nạp bản mẫu mới vào bộ nhớ với `isExploreMode = true, onboardingCompleted = true`, lưu vào `demoStorageKey` (không chạm `storageKey`, không phát `localChanges`, không đặt nhắc giờ nào). Chặn nếu `isCloudBound`.
  - `Future<void> exitExploreMode()`: huỷ hẹn lưu, `await storage.deleteKey(demoStorageKey)`, gọi `_clearToEmptyState()`; nếu `storageKey` có sổ thật hợp lệ thì nạp lại sổ thật và gọi `_rescheduleAllRealAlarms()` khi `onboardingCompleted`; nếu chưa có sổ thật thì giữ trạng thái trống (`onboardingCompleted: false, isExploreMode: false`) và KHÔNG ghi gì xuống `storageKey`.
  - Nâng cấp máy cũ trong `Future<void> loadFromStorage({bool enableFirstRunOnboarding = false, String? signedInEmail})`:
    - Kiểm `migrationCleanSampleV1Key`. Khi chưa chạy (`!migrationDone`):
      - Gọi `await alarmService.cancelAll()` để huỷ **toàn bộ** nhắc giờ cũ trên máy (thuốc, việc, sự kiện, kể cả mã mẫu — không dựa danh sách `101-103`, `9100-9102`).
      - An toàn cloud: kiểm tra `hasCloudLink` (`cloudUid`, `cloudFamilyId`, hoặc `familyId` khác rỗng). **Không bao giờ xoá `storageKey`** nếu `hasCloudLink == true`, kể cả khi `onboardingCompleted == false`. Chỉ xoá `storageKey` khi `!hasCloudLink && (wasExplore || wasNotOnboarded)`.
      - Nếu `demoStorageKey` tồn tại → nạp bản mẫu ở chế độ dùng thử (`isExploreMode: true, onboardingCompleted: true`, không đặt nhắc).
      - Ngược lại nếu `storageKey` còn sổ thật → nạp sổ thật (xoá cờ `isExploreMode` nếu còn) và dọn **1 lần** các giá trị TRÙNG ĐÚNG chữ mẫu:
        - `authAccount.email` / `userProfile.email == 'hung.nguyen@familyhub.vn'` → đổi thành `signedInEmail?.trim() ?? ''`;
        - `emergencyGrant` có tên `'Trần Thị Mai'` hoặc `'Trần Thị Mai (Vợ)'` → xoá, tắt (`active: false`);
        - `clanHometown` (`'Xã Đông Sơn, Huyện Chương Mỹ, Hà Nội'`), `clanHeadName` (`'Bác Cả Nguyễn Khắc Cường'`), `clanBranch` (`'Chi 2'`), `genealogyBookPreface` (lời tựa mẫu) trùng đúng giá trị mẫu → `''` (trên `_spaceSettings` và `_spaceInstances`);
        - `genealogy.history` → xoá.
        - **Không động vào `monthlyBudget` và PIN két (`vaultPin`, `vaultPinInitialized`)**.
        - Lưu bản đã dọn xuống `storageKey`.
      - Đánh dấu `migrationCleanSampleV1Key` (`{'done': true}`).
    - Khi `!isExploreMode`: gọi `_rescheduleAllRealAlarms()` (nếu `!migrationDone`) hoặc `_scheduleInitialAlarms()` để đặt lại nhắc cho dữ liệu thật.
- Removes: `const _demoExpenseId`, `hasSampleRecords`, `startCleanBookIfSample`, `keepPrivateDataFrom`, `resetToDefaultData`, `completeOnboardingExploreMode`, `leaveExploreMode`, nút `"Đặt lại dữ liệu mẫu"`.

- [ ] **Step 1: Viết test hỏng trong `mobile/test/sample_isolation_test.dart`.**
  - `máy mới mở loadFromStorage(enableFirstRunOnboarding: true) thì trống và không đặt nhắc nào`.
  - `enterExploreMode lưu ở family_hub_demo, không ghi vào family_hub_state_v1, không đặt nhắc giờ nào (kể cả khi thêm thuốc/việc/sự kiện trong lúc dùng thử), không phát localChanges`.
  - `exitExploreMode khi chưa có sổ thật: xoá family_hub_demo, sổ thật family_hub_state_v1 vẫn null, quay về needsOnboarding == true và danh sách trống`.
  - `exitExploreMode khi đã có sổ thật: xoá family_hub_demo, nạp lại đúng dữ liệu sổ thật (chi tiêu, việc, Két, hồ sơ) không lẫn một mục mẫu nào, và đặt lại nhắc cho dữ liệu thật`.
  - `nâng cấp máy cũ có isExploreMode hoặc onboardingCompleted == false (không có cloudUid/cloudFamilyId): xoá family_hub_state_v1, gọi cancelAll() 1 lần, máy thành trống`.
  - `nâng cấp máy cũ có cloudUid hoặc cloudFamilyId kể cả khi onboardingCompleted == false: KHÔNG xoá family_hub_state_v1, giữ nguyên nhà/dữ liệu trên máy`.
  - `nâng cấp máy cũ đã có sổ thật: dọn 1 lần giá trị trùng đúng chữ mẫu (email mẫu hoặc lấy lại signedInEmail, emergencyGrant, clanHometown/clanHeadName/clanBranch/genealogyBookPreface mẫu, genealogy.history), giữ nguyên giá trị tự sửa và KHÔNG động vào monthlyBudget hay vaultPin; lần mở app sau không chạy dọn lại và không gọi cancelAll() lần 2`.
  - `nâng cấp máy cũ huỷ toàn bộ nhắc cũ (kể cả mã bất kỳ như 555 và 101/9100) qua cancelAll() đúng 1 lần rồi đặt lại đúng nhắc thật (thuốc, việc, sự kiện); lần mở lại thứ 2 không gọi cancelAll()`.
  - `CloudFamilyService chỉ chặn theo isExploreMode, không chặn khoản chi tự tạo tình cờ có id 'exp_1'`.
- [ ] **Step 2: Chạy `flutter test test/sample_isolation_test.dart`, thấy hỏng.**
- [ ] **Step 3: Cài đặt `cancelAll()`, `enterExploreMode`, `exitExploreMode`, chặn nhắc giờ trong bản mẫu, nâng cấp máy cũ 1 lần trong `loadFromStorage`, bỏ `exp_1`/`startCleanBookIfSample`/`keepPrivateDataFrom`/`resetToDefaultData` và nút `"Đặt lại dữ liệu mẫu"`.**
- [ ] **Step 4: Cập nhật các test liên quan (`cloud_family_test.dart`, `sign_in_flow_test.dart`, `two_devices_test.dart`, `app_spec_test.dart`).**
- [ ] **Step 5: Chạy toàn bộ `cd mobile && flutter test` (`All tests passed!`) và `flutter analyze lib`.**
- [ ] **Step 6: Commit** `"Dùng thử: tách kho family_hub_demo, bỏ nhận biết exp_1 và nâng cấp máy cũ"`.

---

### Task 2 (Bước 2): Một hệ tài khoản duy nhất

**Files:**
- Modify:
  - `mobile/lib/features/onboarding/presentation/account_identity_sheets.dart` (xoá hẳn `showAccountAuthSheet` ~112-401)
  - `mobile/lib/core/state/app_state.dart` (xoá `signInWithPhoneOtp`, `signInWithGoogle`, `signOutAccount` ~3080-3172; thêm `syncFromFirebaseUser(AuthUser? user)`, thêm cờ transient `cloudSessionExpired` + `setCloudSessionExpired(bool)`)
  - `mobile/lib/core/state/identity_models.dart` (`isCloudAuthenticated` tính cả `AuthProviderType.email` và `cloudUid != null`)
  - `mobile/lib/core/auth/auth_service.dart` (thêm `Future<bool> verifySession()` vào `AuthService` và `FakeAuthService` kèm `bool sessionExpired = false`)
  - `mobile/lib/core/auth/firebase_auth_service.dart` (cài đặt `verifySession()` gọi `user.reload()`, trả `true` khi `network-request-failed`, trả `false` khi `currentUser == null` hoặc mã lỗi hết phiên `user-token-expired`/`user-disabled`/`user-not-found`/`invalid-user-token`)
  - `mobile/lib/features/settings/presentation/settings_screen.dart` (Tab 1 Cá nhân ~784-861: bỏ thẻ tài khoản giả + nút `"Bắt đầu lại"`, thay bằng `AccountSyncSection()` khi có `CloudScope`; khi không có `CloudScope` chỉ hiện chữ gọn `"Đang dùng trên máy này"`)
  - `mobile/lib/features/settings/presentation/account_sync_section.dart` (khi `state.cloudSessionExpired || user == null` trong `_connected`: hiện rõ `"Phiên đăng nhập đã hết, đăng nhập lại"` + nút `"Đăng nhập lại"`)
  - `mobile/lib/features/hub/presentation/space_hub_screen.dart` (thẻ Cá nhân ~110-126: bỏ `showAccountAuthSheet`; khi có `CloudScope` nút dẫn sang Cài đặt Tab 0 nơi có `AccountSyncSection`, khi không có `CloudScope` ẩn nút này; hiển thị email từ `state.authAccount.email`)
  - `mobile/lib/main.dart` (`_FamilyHubAppState`: nghe `cloud.auth.userChanges`, gọi `syncFromFirebaseUser`, kiểm tra phiên trong `_resumeSync` + `verifySession()`; `_FamilyHubShell`: thêm thanh thông báo `"Phiên đăng nhập đã hết, đăng nhập lại"` kèm nút `"Đăng nhập lại"`)
- Test:
  - Create: `mobile/test/sync/auth_session_test.dart`
  - Modify: `mobile/test/app_spec_test.dart` (bỏ/cập nhật test cũ gọi `signInWithPhoneOtp`/`signOutAccount` ở ~940-996), `mobile/test/sync/auth_service_test.dart`, `mobile/test/sync/sign_in_flow_test.dart`.

**Interfaces:**
- Produces:
  - `Future<bool> AuthService.verifySession()`
  - `void FamilyHubState.syncFromFirebaseUser(AuthUser? user)`: cập nhật `AuthAccount` (`id`, `cloudUid`, `provider` = `google` nếu có `'google.com'` else `email`, `email`, `displayName` ưu tiên tên hồ sơ nếu đã có, `isVerified`) và đồng bộ `userProfile.email` theo Firebase mà không phát `localChanges`.
  - `bool FamilyHubState.cloudSessionExpired` (không lưu xuống đĩa) và `void setCloudSessionExpired(bool value)`.
- Removes: `showAccountAuthSheet`, `FamilyHubState.signInWithPhoneOtp`, `FamilyHubState.signInWithGoogle`, `FamilyHubState.signOutAccount`.

**Lưu ý kỹ thuật (pitfalls):**
- Khi máy mở app lúc **mất mạng**, `FirebaseAuth.currentUser` vẫn còn trong bộ nhớ đệm cục bộ, `user.reload()` sẽ ném `FirebaseAuthException(code: 'network-request-failed')`. `verifySession()` PHẢI trả `true` trong trường hợp mất mạng để không đá người dùng offline ra khỏi app.
- Khi đang chủ động đăng xuất (`signOutAndClear` gọi `unbindCloudIdentity()` trước `auth.signOut()`), listener `userChanges` nhận `null` sẽ thấy `!_state.isCloudBound` nên KHÔNG bật nhầm `cloudSessionExpired`.
- Nếu người dùng bấm `"Đăng nhập lại"` khi hết phiên nhưng lại đăng nhập bằng tài khoản khác (`user.uid != state.authAccount.cloudUid`): báo rõ `"Hãy đăng nhập đúng tài khoản trước đó hoặc đăng xuất trước."` và không nối nhầm vào nhà cũ.

- [ ] **Step 1: Viết test hỏng trong `mobile/test/sync/auth_session_test.dart`.**
  - `AuthAccount lấy email, tên và provider (google / email) từ AuthUser, không có giá trị mẫu`.
  - `Mở app khi isCloudBound nhưng currentUser == null: hiện "Phiên đăng nhập đã hết, đăng nhập lại", không chạy SyncEngine; đăng nhập lại đúng tài khoản thì hết thông báo và đồng bộ chạy lại`.
  - `Mở app khi verifySession() trả false (token hết hạn): dừng đồng bộ và hiện "Phiên đăng nhập đã hết, đăng nhập lại"`.
  - `Tab Cá nhân trong Cài đặt hiện thẻ tài khoản Firebase thật (AccountSyncSection), không còn OTP 686868 hay đăng nhập giả`.
- [ ] **Step 2: Chạy `flutter test test/sync/auth_session_test.dart`, thấy hỏng.**
- [ ] **Step 3: Cài đặt theo Interfaces và danh sách Files ở trên.**
- [ ] **Step 4: Cập nhật `app_spec_test.dart`, `auth_service_test.dart`, `sign_in_flow_test.dart`.**
- [ ] **Step 5: Chạy toàn bộ `cd mobile && flutter test` (`All tests passed!`) và `flutter analyze lib`.**
- [ ] **Step 6: Commit** `"Tài khoản: bỏ đăng nhập giả, dùng một hệ Firebase và kiểm tra phiên lúc mở app"`.

---

### Task 3 (Bước 3): Một nguồn chuẩn `myPersonId`, đồng bộ hồ sơ + `members/{uid}.name` + luật Firestore, sửa lỗi cây gia phả & tự sửa thẻ

**Files:**
- Modify:
  - `mobile/lib/core/state/settings_models.dart` (thêm `PersonGender? gender` và `String province` vào `UserProfileSettings`, kèm `toJson`/`fromJson`/`copyWith(clearGender: ...)`)
  - `mobile/lib/core/state/app_state.dart`:
    - Thêm `String get myPersonId` và gộp cả 3 chỗ tính cũ (`clearFamilyData` ~2212, `createAdditionalSpace` ~2441, `_rebuildPersonRegistry` ~2522, `loadFromStorage` ~1893, `relativeRelationFor` ~2706, `currentActorPersonId` ~6298) về một hàm này.
    - Cập nhật `bindCloudIdentity` (~2050-2065): nhận `personId` (từ `cloudPersonId`), cập nhật đồng thời `claimedPersonId`, `linkedGenealogyMemberId`, `fm_self.personId` (nếu có), và `genealogy.setEgoMember` (nếu tồn tại trên cây); hỗ trợ `String? memberName` để máy thứ 2 có tên ngay trước lần tải đầu.
    - Sửa `_rebuildPersonRegistry` (~2521-2604): dùng `myPersonId`, bỏ bước 3 ghi đè `_persons[selfId]` và bỏ `'Hà Nội'` (~2598); chỉ tạo `_persons[selfId]` nếu chưa có và `selfId.isNotEmpty && _userProfile.fullName.isNotEmpty`.
    - Bỏ `'Hà Nội'` mặc định ở `currentUserProvince` (~5453-5459): trả `''` nếu chưa đặt tỉnh (kiểm cả `personForId(currentActorPersonId)?.province` và `_userProfile.province`).
    - Mở rộng `syncPersonFields` (~2607-2672): thêm `String? nickname`, `bool clearBirthDate = false`, `bool allowEmptyProvince = false`, `bool clearClaimedAccount = false`; đồng bộ cả `gender` và `birthYear` lên `ClanMember` trên cây gia phả.
    - Cập nhật `updateUserProfile` (~3780-3808): dùng `myPersonId`, truyền đủ `fullName`, `nickname`, `gender`, `birthDate`, `phone`, `province` vào `syncPersonFields`; đồng thời nếu `linkedGenealogyMemberId` khác `myPersonId` và tồn tại trên cây thì cập nhật nút cây đó.
    - Cập nhật `updateSpaceMember` (~3865-3889): nếu `updated.effectivePersonId == myPersonId`, cập nhật đồng bộ `_userProfile` (`fullName`, `phone`, `province`, `birthDate`) và `_authAccount` (`displayName`, `phone`).
    - Thêm `void linkMyGenealogyMember(String targetMemberId)`: CHỈ nối id (`linkedGenealogyMemberId` + `genealogy.setEgoMember`, và `claimedPersonId` khi chưa gắn cloud); bỏ đánh dấu `claimed` + `clearClaimedAccount: true` ở người được chọn trước đó; đánh dấu `claimed` ở người mới; TUYỆT ĐỐI KHÔNG chép `fullName`, `phone`, `birthDate`, `province` sang người mới.
    - Cập nhật `applyCloudMembers` (~2099-2139): khi `cm.name.isNotEmpty && next[i].name != cm.name`, cập nhật tên cho thành viên trùng `effectivePersonId`.
    - Cập nhật `applyRemoteJson` (~1957-1980): khi `partial` có `'persons'`, nếu bản ghi `myPersonId` thay đổi từ xa (ví dụ máy thứ 2 mới đăng nhập lần đầu hoặc máy khác sửa hồ sơ của chính mình) thì cập nhật `_userProfile` theo `_persons[myPersonId]`; đồng thời phản chiếu `fullName`/`phone`/`province`/`birthDate` mới từ `persons` vào `SpaceMember` khớp id.
  - `mobile/lib/core/cloud/cloud_family_service.dart` (thay `_myPersonId()` bằng `_state.myPersonId` — tự sinh `p_self_<us>` nếu rỗng; thêm `_memberNameOf(user, overrideName: ...)` ưu tiên tên ở bước hồ sơ `_state.userProfile.fullName` thay cho tên Google/email trong cả `createFamily` và `joinWithCode`; truyền `memberName` vào `bindCloudIdentity`)
  - `mobile/lib/core/sync/sync_engine.dart` (lưu `_serverMyName` khi `_fetchMembers`/`_onMembers`; trong `_pushNow` khi đã có dữ liệu server và `_state.userProfile.fullName.trim()` khác `_serverMyName`, gửi `UpsertOp('families/$fid/members', uid, {'name': localName}, merge: true)`)
  - `mobile/lib/core/widgets/hub_select.dart` (`HubChoiceChips.value` thành `T?`)
  - `mobile/lib/core/widgets/member_picker.dart` (đổi `String province = 'Hà Nội';` → `''` ở L384)
  - `mobile/lib/features/today/presentation/today_screen.dart` (ẩn viên thuốc thời tiết ở ~1010 khi `userWeather == null && state.currentWeatherPlace.isEmpty`)
  - `mobile/lib/features/settings/presentation/settings_screen.dart` (bộ chọn `"Tôi trên cây gia phả"` ~870-894 gọi `state.linkMyGenealogyMember(v)` và ẩn/báo trống khi cây chưa có ai; `_showEditProfileDialog` ~1951-2046 thêm `HubChoiceChips<PersonGender>` để trống nếu chưa chọn và `HubProvincePicker`, khoá sửa email khi đang đăng nhập Firebase; `showSpaceMemberEditor` ~2521 chỉ cho xoá khi `state.canManageMembers(space) && state.canRemoveSpaceMember(...)`; Tab 2 dòng của mình hiện mũi tên kể cả khi không phải quản trị)
  - `mobile/lib/features/members/presentation/member_profile_screen.dart` (`canEdit` cho phép `state.canManageMembers(memberSpace) || isSelf`; ưu tiên đọc `person` khi không rỗng; hiện giới tính nếu có)
  - `firebase/firestore.rules` (thêm luật `allow update` trong `match /families/{fid}/members/{uid}` cho phép `isMember(fid) && uid == request.auth.uid && request.resource.data.diff(resource.data).affectedKeys().hasOnly(['name', '_by', '_at']) && request.resource.data.name is string && request.resource.data.name.size() > 0`)
- Test:
  - Create: `mobile/test/sync/identity_profile_sync_test.dart`
  - Modify: `firebase/tests/rules.test.ts` (thêm 4 case test tự sửa `name`, chặn sửa rỗng, chặn sửa kèm `level`/`personId`), `mobile/test/sync/cloud_family_test.dart` (cập nhật kỳ vọng `members/{uid}.name` ưu tiên tên hồ sơ), `mobile/test/sync/cloud_members_test.dart`, `mobile/test/new_account_clean_test.dart`.

**Interfaces:**
- Produces:
  - `String get FamilyHubState.myPersonId`
  - `void FamilyHubState.linkMyGenealogyMember(String targetMemberId)`
  - `UserProfileSettings({..., PersonGender? gender, String province = ''})`
  - `HubChoiceChips<T>({..., required T? value, ...})`

- [ ] **Step 1: Viết test hỏng trong `mobile/test/sync/identity_profile_sync_test.dart` và `firebase/tests/rules.test.ts`.**
  - `tạo nhà với tên hồ sơ khác tên Google thì members/{uid}.name dùng tên hồ sơ`.
  - `sửa hồ sơ (tên, tên gọi, giới tính, ngày sinh, SĐT, tỉnh) cập nhật cả PersonRecord, SpaceMember, nút trên cây gia phả và members/{uid}.name trên server (cả quản trị lẫn thành viên thường)`.
  - `đăng nhập máy thứ hai cùng tài khoản thì myPersonId, claimedPersonId, linkedGenealogyMemberId đều khớp cloudPersonId và hồ sơ nạp đúng người đó`.
  - `linkMyGenealogyMember nối id sang người khác không chép tên/SĐT/ngày sinh của tôi sang người đó, và người cũ bỏ đánh dấu claimed`.
  - `_rebuildPersonRegistry không ghi đè người "tôi" và không tự điền "Hà Nội"`.
  - `người không phải quản trị mở MemberProfileScreen của mình thấy nút Sửa, sửa tên/SĐT được nhưng không đổi được quyền hay xoá mình`.
  - Test luật Firestore: `member` và `senior` tự sửa `name` qua; sửa `name: ''`, sửa kèm `level`/`personId` hoặc sửa `members` người khác đều bị chặn.
- [ ] **Step 2: Chạy test, thấy hỏng.**
- [ ] **Step 3: Cài đặt mã nguồn và sửa `firebase/firestore.rules`.**
- [ ] **Step 4: Chạy `cd firebase && npm test` (tất cả qua), `cd mobile && flutter test` (`All tests passed!`) và `flutter analyze lib`.**
- [ ] **Step 5: Commit** `"Hồ sơ: một nguồn myPersonId, đồng bộ tên thành viên và sửa chọn cây gia phả"`.

---

### Task 4a (Bước 4, phần 1): Màn chào mới, bước "Hồ sơ của bạn" dùng chung và luồng sau đăng nhập / vào nhà

**Files:**
- Modify:
  - `mobile/lib/core/cloud/cloud_family_service.dart`:
    - `FamilyMembership` thêm `final String familyName;` (`findFamily` đọc `families/{fid}` lấy `name`, fallback `'Gia đình'`).
    - Thêm `class JoinOutcome { final JoinResult result; final String familyName; final int memberCount; }` và `Future<JoinOutcome> joinWithCodeDetails(AuthUser user, String code, {String? displayName})` (giữ `joinWithCode` bọc gọi `joinWithCodeDetails` để không gãy caller/test cũ), đọc tên nhà và số lượng `families/{fid}/members` sau khi vào nhà thành công.
  - `mobile/lib/features/onboarding/presentation/sign_in_screen.dart`:
    - Thêm `class SignInOutcome { final AuthUser user; final bool registeredWithName; }`.
    - `SignInScreen` trả `SignInOutcome` (`registeredWithName: true` khi vừa tạo tài khoản bằng email đã nhập tên; `false` khi đăng nhập Google hoặc email có sẵn). Thêm hàm `signInForCloudOutcome(context, auth, {bool initialRegister = false})` (giữ `signInForCloud` bọc lại cho caller chỉ cần `AuthUser`).
    - `openJoinWithCode` nhận `String? displayName`, trả `JoinOutcome?` hoặc truyền `JoinOutcome` vào callback `onJoined(JoinOutcome)` để báo `"Đã vào nhà <tên nhà> (<N> thành viên)"`.
  - `mobile/lib/features/onboarding/presentation/onboarding_screen.dart`:
    - Màn chào khi có Firebase (`cloud != null`): đúng **4 lựa chọn** với màu chính xanh ngọc (`AppTheme.primaryEmerald`), chữ đơn giản, không emoji, **ẩn `"Máy của ông bà"`**:
      1. `"Đăng nhập"`
      2. `"Tạo gia đình mới"`
      3. `"Vào nhà bằng mã mời"`
      4. `"Dùng thử"`
    - Màn chào khi không có Firebase (`cloud == null`): ẩn luôn **`"Tôi có mã mời"`** (bên cạnh `"Máy của ông bà"`), đổi lựa chọn tạo sổ cục bộ thành **`"Dùng một mình trên máy này"`**; màn chào bản này chỉ còn 2 lựa chọn: **`"Dùng một mình trên máy này"`** và **`"Dùng thử"`**.
    - Sau khi đăng nhập (từ `"Đăng nhập"`, `"Tạo gia đình mới"`, hoặc `"Vào nhà bằng mã mời"`):
      - Tài khoản đã có nhà (`findFamily(user) != null`) → vào nhà luôn (`enterFamily`), đóng màn chào, hiện SnackBar **`"Đã vào lại nhà ${found.familyName}"`**.
      - Chưa có nhà:
        - Nếu đi từ `"Đăng nhập"` → hiện màn chọn 2 nút rõ ràng: **`"Tạo gia đình mới"`** hoặc **`"Vào nhà bằng mã"`** (bấm lùi hỏi `"Thoát và đăng xuất?"`).
        - Sau khi biết tạo hay vào bằng mã → đi vào cùng một bước **`"Hồ sơ của bạn"`** (`_step = 1`).
    - Bước `"Hồ sơ của bạn"` dùng chung cho cả tạo nhà và vào nhà bằng mã:
      - Điền sẵn tên từ Google (`user.displayName` nếu không rỗng; không bịa từ email).
      - Nếu `registeredWithName == true` (tạo tài khoản bằng email đã nhập tên): KHÔNG hiện ô nhập lại `"Họ và tên"` (chỉ hiện tên đã nhập ở phần tiêu đề phụ và các ô tuỳ chọn: tên gọi, giới tính, ngày sinh, SĐT, tỉnh).
      - Giới tính bắt đầu **trống** (`PersonGender? _gender = null`), dùng `HubChoiceChips<PersonGender>`.
      - Tỉnh dùng `HubProvincePicker` (một kiểu chọn thống nhất, để trống).
      - Bấm `"Tiếp tục"`:
        - Luồng tạo nhà → sang bước 2 `"Tổ ấm & người thân"` → `"Hoàn tất"` mới gọi `completeOnboardingCreateNew` và `createFamily`.
        - Luồng vào nhà bằng mã → mở nhập mã (`openJoinWithCode`), truyền tên + hồ sơ dự thảo; CHỈ áp hồ sơ và gọi `completeOnboardingCloud()` khi mã hợp lệ và đã vào nhà; hiện SnackBar **`"Đã vào nhà ${outcome.familyName} (${outcome.memberCount} thành viên)"`**.
      - Bấm lùi từ bước hồ sơ (cả mũi tên trên AppBar lẫn nút Back hệ thống qua `PopScope`): nếu đã đăng nhập Firebase thì hỏi **`"Thoát và đăng xuất?"`**; đồng ý thì gọi `cloud.auth.signOut()`, xoá trắng dữ liệu form, quay về bước 0 mà **không tạo sổ ngầm**.
- Test:
  - Modify: `mobile/test/sync/sign_in_flow_test.dart`, `mobile/test/app_spec_test.dart`.
  - Create: `mobile/test/sync/onboarding_flow_test.dart`.

**Interfaces:**
- Produces:
  - `FamilyMembership(this.familyId, this.member, {this.familyName = 'Gia đình'})`
  - `JoinOutcome(this.result, {this.familyName = 'Gia đình', this.memberCount = 0})`
  - `SignInOutcome(this.user, {this.registeredWithName = false})`

- [ ] **Step 1: Viết test hỏng trong `mobile/test/sync/onboarding_flow_test.dart`.**
  - `màn chào có Firebase hiện đúng 4 lựa chọn ("Đăng nhập", "Tạo gia đình mới", "Vào nhà bằng mã mời", "Dùng thử") và ẩn "Máy của ông bà"`.
  - `màn chào không có Firebase chỉ còn "Dùng một mình trên máy này" và "Dùng thử", ẩn cả "Máy của ông bà" lẫn "Tôi có mã mời"`.
  - `bấm "Đăng nhập" với tài khoản đã có nhà: vào luôn và báo "Đã vào lại nhà <tên nhà>"`.
  - `bấm "Đăng nhập" với tài khoản chưa có nhà: hỏi "Tạo gia đình mới" hay "Vào nhà bằng mã"`.
  - `tạo tài khoản bằng email đã nhập tên: sang bước "Hồ sơ của bạn" không hỏi lại ô "Họ và tên"`.
  - `đăng nhập Google: điền sẵn tên Google, giới tính để trống (chưa chọn Nam hay Nữ)`.
  - `vào nhà bằng mã đi qua bước "Hồ sơ của bạn", dùng tên hồ sơ cho members/{uid}.name và báo "Đã vào nhà <tên nhà>" kèm số thành viên`.
  - `bấm lùi từ bước hồ sơ hỏi "Thoát và đăng xuất?"; đồng ý thì đăng xuất Firebase, về màn chào, storage vẫn trống (không tạo sổ ngầm)`.
- [ ] **Step 2: Chạy `flutter test test/sync/onboarding_flow_test.dart`, thấy hỏng.**
- [ ] **Step 3: Cài đặt các thay đổi trong `cloud_family_service.dart`, `sign_in_screen.dart`, `onboarding_screen.dart`.**
- [ ] **Step 4: Cập nhật test cũ trong `sign_in_flow_test.dart` và `app_spec_test.dart` theo chữ và luồng mới.**
- [ ] **Step 5: Chạy toàn bộ `cd mobile && flutter test` (`All tests passed!`) và `flutter analyze lib`.**
- [ ] **Step 6: Commit** `"Màn chào: luồng 4 lựa chọn, hồ sơ dùng chung và không tạo sổ ngầm"`.

---

### Task 4b (Bước 4, phần 2): Đăng xuất xoá sạch + luôn thoát Google, nút "Rời nhà" viền đỏ, gộp 3 lối mở lại màn chào

**Files:**
- Modify:
  - `mobile/lib/core/auth/firebase_auth_service.dart` (`signOut()` ~145-153: bỏ điều kiện `&& _googleInitialized`; trên `!kIsWeb` luôn gọi `initialize(serverClientId: kGoogleServerClientId)` nếu chưa, rồi `await GoogleSignIn.instance.signOut()` trong `try/catch`, sau đó `await auth.signOut()`)
  - `mobile/lib/core/state/app_state.dart`:
    - Thêm `Future<void> clearAllAccountData()`: huỷ toàn bộ nhắc giờ đang có (thuốc, việc, sự kiện + các mã mẫu), xoá mọi file ảnh/tệp mã hoá của `_vaultDocs` qua `cryptoService.deleteStoredFile`, khoá Két (`lockSecurityNow()`), reset toàn bộ state trong bộ nhớ về trạng thái trống hoàn toàn (nhà, hồ sơ, cây gia phả + lịch sử, Cá nhân, Dòng họ, Két, PIN két, `authAccount` với `onboardingCompleted: false, isExploreMode: false`), huỷ hẹn lưu, xoá cả `storageKey` (`family_hub_state_v1`) và `demoStorageKey` (`family_hub_demo`), không phát `localChanges`, gọi `notifyListeners()`.
  - `mobile/lib/core/cloud/cloud_family_service.dart`:
    - `signOutAndClear()`: `_flush()` → `_sync.stop()` → `forgetShadow(fid)` → `await _state.clearAllAccountData()`.
    - Giữ `leaveFamily()`: `_flush()` → xoá `members/{uid}` và `users/{uid}` trên server → `_sync.stop()` → `forgetShadow(fid)` → `clearFamilyData()` → `unbindCloudIdentity()` → `flushPersistence()` (giữ lại Cá nhân, Két và phiên Firebase để người dùng có thể tạo/vào nhà khác).
  - `mobile/lib/features/settings/presentation/account_sync_section.dart`:
    - Cập nhật `signOutWarning`: ghi rõ sẽ xoá sạch dữ liệu của tài khoản trên máy (nhà, hồ sơ, cây, mục Cá nhân, Két) và **gợi ý sao lưu Két giấy tờ trước khi đăng xuất**.
    - Thêm nút **`"Rời nhà"`** viền đỏ (`hubDangerOutlinedStyle`, `hubButtonLabel('Rời nhà')`) trong `_connected`, có hộp thoại hỏi lại (`showHubDialog(..., danger: true)` — ghi thêm lưu ý nếu là quản trị duy nhất), gọi `cloud.family.leaveFamily()`, hiện `"Đã rời nhà."`.
    - Trong `_notConnected`: nếu `user != null` (ví dụ vừa rời nhà hoặc đăng nhập chưa vào nhà), hiện thêm nút `"Đăng xuất"` viền đỏ để người dùng đổi tài khoản được.
    - Gộp lối mở lại màn chào khi đang dùng thử: trong `_connect`, nếu `state.isExploreMode` thì mở cùng hộp thoại `"Thoát dùng thử?"` và gọi `await state.exitExploreMode()` (cùng một hàm duy nhất với thanh trên cùng ở `main.dart`).
  - `mobile/lib/main.dart`:
    - Thanh xem thử (~840-854): đổi chữ nút thành `"Thoát dùng thử"` và gọi `await state.exitExploreMode()` (không còn gọi `restartOnboarding()` rời rạc).
- Test:
  - Modify: `mobile/test/sync/cloud_family_test.dart` (phân biệt rõ `signOutAndClear` xoá sạch mọi thứ kể cả Cá nhân/Két/hồ sơ/cây vs `leaveFamily` chỉ rời nhà và xoá dữ liệu Gia đình), `mobile/test/sync/sign_in_flow_test.dart` (test cảnh báo sao lưu Két, nút `"Rời nhà"` viền đỏ, đăng xuất xong đăng nhập tài khoản B không còn dữ liệu A).

**Interfaces:**
- Produces: `Future<void> FamilyHubState.clearAllAccountData()`.
- Pitfall: kiểm tra `mobile/test/sync/offline_start_test.dart:192-217` (test đăng xuất khi mất mạng): `signOutAndClear` vẫn gọi `_flush()` TRƯỚC khi `clearAllAccountData()`, nên thao tác chưa gửi vẫn nằm trong hàng đợi trước khi máy được dọn!

- [ ] **Step 1: Viết test hỏng cho `clearAllAccountData`, `signOutAndClear`, nút `"Rời nhà"`, và đăng xuất → đăng nhập tài khoản khác.**
- [ ] **Step 2: Chạy test, thấy hỏng.**
- [ ] **Step 3: Cài đặt sửa `FirebaseAuthService.signOut()`, `clearAllAccountData()`, cập nhật `CloudFamilyService.signOutAndClear()`, nút `"Rời nhà"`, cảnh báo sao lưu Két, và gộp lối thoát dùng thử / mở lại màn chào.**
- [ ] **Step 4: Cập nhật `cloud_family_test.dart`, `sign_in_flow_test.dart`, kiểm tra lại `offline_start_test.dart`.**
- [ ] **Step 5: Chạy toàn bộ `cd mobile && flutter test` (`All tests passed!`) và `flutter analyze lib`.**
- [ ] **Step 6: Commit** `"Tài khoản: đăng xuất xoá sạch, luôn thoát Google, thêm nút Rời nhà"`.

---

### Task 5 (Bước 5): 6 test kịch bản chuẩn, chụp ảnh màn mới, tài liệu, kiểm tra tổng & build v8

**Files:**
- Create:
  - `mobile/test/account_profile_e2e_test.dart` (đủ 6 kịch bản yêu cầu, viết rõ ràng thành 1 bộ nghiệm thu)
  - `mobile/test/account_profile_screenshots_test.dart` (hoặc script chụp màn không làm chậm/hỏng CI, xuất ảnh vào `docs/ui-audit/2026-12-05-tai-khoan-ho-so/`)
- Modify:
  - `docs/PROGRESS.md`
  - `README.md`

- [ ] **Step 1: Viết và xác minh đủ 6 test nghiệm thu trong `mobile/test/account_profile_e2e_test.dart`:**
  1. Máy mới mở lên (`FamilyHubState()` + `loadFromStorage(enableFirstRunOnboarding: true)`) không có dữ liệu mẫu và không đặt nhắc nào.
  2. `"Dùng thử"` (`enterExploreMode`), thêm sửa trong bản mẫu, rồi thoát (`exitExploreMode`) thì sổ thật vẫn trống và `family_hub_demo` đã bị xoá.
  3. Tạo nhà (`createFamily`), sửa tên trong hồ sơ (`updateUserProfile`) thì `families/{fid}/members/{uid}.name` trên server đổi theo (và kiểm tra cả trường hợp thành viên không phải quản trị).
  4. Đăng nhập ở máy thứ hai cùng tài khoản thì `myPersonId`, `claimedPersonId`, `linkedGenealogyMemberId` và hồ sơ trỏ đúng người trên máy chủ.
  5. Chọn `"Tôi trên cây"` (`linkMyGenealogyMember`) không đổi tên, SĐT hay ngày sinh của người khác, đồng thời bỏ đánh dấu `"đã nhận"` của người cũ.
  6. Đăng xuất tài khoản A (đã có sổ nhà, hồ sơ, cây, mục Cá nhân, Két) rồi đăng nhập tài khoản B thì trên máy không còn bất kỳ dữ liệu nào của A.
- [ ] **Step 2: Chụp ảnh từng màn mới và tự kiểm tra trực quan (lưu vào `docs/ui-audit/2026-12-05-tai-khoan-ho-so/`):**
  - Màn chào có Firebase (4 lựa chọn, không còn "Máy của ông bà").
  - Màn chào không có Firebase (chỉ còn `"Dùng một mình trên máy này"` và `"Dùng thử"`).
  - Màn chọn sau đăng nhập (`"Tạo gia đình mới"` / `"Vào nhà bằng mã"`).
  - Bước `"Hồ sơ của bạn"` (giới tính trống, `HubProvincePicker`, chế độ thường và cỡ chữ người cao tuổi).
  - Cài đặt → Tab Cá nhân (thẻ tài khoản Firebase thật + sửa hồ sơ có giới tính và tỉnh).
  - Thẻ `AccountSyncSection` đã kết nối (có nút `"Rời nhà"` viền đỏ và `"Đăng xuất"` viền đỏ) và trạng thái `"Phiên đăng nhập đã hết, đăng nhập lại"`.
  - Màn `MemberProfileScreen` của thành viên không phải quản trị thấy nút `"Sửa"` cho chính mình.
  - Kiểm tra lại ảnh chụp: không lỗi tràn, không xuống dòng ở chế độ người cao tuổi, không emoji, tiếng Việt đơn giản, màu xanh ngọc, nút nguy hiểm viền đỏ.
- [ ] **Step 3: Cập nhật `docs/PROGRESS.md` và `README.md`** (ghi rõ đã tách dữ liệu mẫu khỏi dữ liệu thật, bản dùng thử riêng, một hệ tài khoản Firebase, một nguồn chuẩn hồ sơ/cây, luồng màn chào/rời nhà/đăng xuất sạch, và nhắc bước đưa luật Firestore mới lên).
- [ ] **Step 4: Giao một agent mới kiểm tra tổng toàn bộ nhánh `claude/tai-khoan-ho-so` (`git diff main..HEAD`), sửa các vấn đề tìm thấy trong một lượt, chạy lại đủ `cd mobile && flutter test`, `flutter analyze lib` và `cd firebase && npm test`.**
- [ ] **Step 5: Merge `claude/tai-khoan-ho-so` vào `main`, push cả nhánh lẫn `main`.**
- [ ] **Step 6: Build bản v8 cho người dùng:**
  ```bash
  cd mobile && flutter build apk --release --split-per-abi --target-platform android-arm64 --obfuscate --split-debug-info=build/symbols
  ```
  Kiểm tra file đầu ra `mobile/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` tồn tại và báo cáo ngắn gọn cho người dùng bằng tiếng Việt đơn giản (đã làm gì, cách thử trên máy, nhắc đưa `firebase/firestore.rules` lên, còn gì chưa làm).
