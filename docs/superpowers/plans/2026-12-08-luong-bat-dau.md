# Luồng bắt đầu mới (L-006): kế hoạch làm

> **Cho agent làm:** làm từng việc theo thứ tự. Mỗi việc: một agent viết code và test, một agent khác review rồi mới sang việc sau. Các bước dùng ô `- [ ]` để đánh dấu.

**Mục tiêu:** thay luồng bắt đầu 4 bước hiện tại bằng luồng ở đặc tả, gồm:
- chọn một lần;
- tạo nhà 2 bước rồi mời người thân thật;
- vào bằng mã có xem trước nhà, không tạo hồ sơ trùng;
- một màn xin quyền.

**Kiến trúc:**
- Máy chủ có thêm một hàm chỉ đọc `previewFamilyInvite`, và hàm redeem được chặn để hai tài khoản không nối vào cùng một hồ sơ.
- Phía app:
  - `onboarding_screen.dart` đổi `_step` số thành enum `OnboardingStep`;
  - bước Mời dùng lại `FamilyInviteSection`;
  - màn xin quyền là một widget riêng, nhận hàm xin quyền qua tham số để test được.

**Công nghệ:** Flutter (Dart), Firebase Cloud Functions (TypeScript, vitest và emulator).

**Đặc tả:** `docs/features/bat-dau-onboarding.md` (đã duyệt 08/12/2026, cả 4 đề xuất).

## Ràng buộc chung

- Tiếng Việt đơn giản, không emoji.
- Chế độ người cao tuổi: chữ không xuống dòng.
- Không điền sẵn giá trị giả. Giới tính không chọn sẵn. Tên nhà chỉ là gợi ý (hintText), không điền sẵn.
- Một kiểu chọn, màu chính xanh ngọc. Nút xoá viền đỏ.
- Màn rộng: mọi màn bắt đầu nằm trong khung tối đa 560px ở giữa (dùng `_buildWideCenteredStep` có sẵn).
- Chỉ báo bước ghi chữ "Bước 1/2", "Bước 2/2", không dùng thanh tiến độ.
- Giữ nguyên luồng "Máy của ông bà", "Dùng thử", cách đăng nhập (Google, email) và câu hỏi thay dữ liệu máy khi vào nhà.
- Không làm deep link.
- Ảnh 390px của mọi màn ngoài luồng bắt đầu phải giống hệt trước (`COMPARE_390`).
- Commit không ghi tên model. Chỉ push nhánh làm việc, không tự gộp vào main.

## Cần soi kỹ khi review

1. **Mã gắn hồ sơ bị dùng hai lần**, hoặc hồ sơ đó đã có tài khoản khác nối vào. Máy chủ không được nối tài khoản thứ hai vào cùng hồ sơ: lúc đó tạo người mới. Mã Thành viên có gắn hồ sơ chỉ dùng được 1 lần.
2. **Xem trước mã không được lộ người trong nhà.** Kết quả chỉ có tên nhà, tên quản trị, tên hồ sơ đã gắn. Mã sai, hết hạn hay hết lượt chỉ trả trạng thái, không kèm tên nhà.
3. **Bấm Quay lại hoặc nút back của Android ở từng bước** phải về đúng bước trước:
   - từ "Bạn muốn làm gì?" thì hỏi đăng xuất như hiện nay;
   - sau khi đã tạo nhà thì không quay lại được bước tạo nhà.
4. **Bấm nút hai lần** ("Tạo nhà", "Vào nhà") không được tạo hai nhà hay gọi redeem hai lần (dùng `_once` hoặc cờ busy có sẵn).
5. **"Để sau" ở màn xin quyền**, rồi mở Hôm nay: không hiện hộp hỏi vị trí. Đăng xuất rồi đăng nhập lại cũng không hỏi lại, vì cờ là cài đặt của máy (L-002).

---

### Việc 1: Máy chủ: xem trước mã và chặn hồ sơ trùng

**File:**
- Sửa: `firebase/functions/src/invites.ts`
- Sửa: `firebase/functions/src/index.ts` (export hàm mới)
- Test: `firebase/functions/tests/invites.test.ts`

**Giao diện:**
- Tạo ra callable `previewFamilyInvite` (region `asia-southeast1`).
  - Vào: `{code: string}`.
  - Ra: `{status: 'ok' | 'notFound' | 'expired' | 'used' | 'senior' | 'alreadyMember', familyName?: string, adminName?: string, targetName?: string}`.
  - Chỉ trạng thái `ok` và `alreadyMember` mới kèm `familyName`.
  - Chỉ trạng thái `ok` mới kèm `adminName` và `targetName`.

- [ ] **Bước 1: Viết test (sẽ lỗi)** trong `describe('previewFamilyInvite')`:
  - `chưa đăng nhập → unauthenticated`;
  - `mã không tồn tại → {status:'notFound'}` và không có khoá `familyName`;
  - `mã hết hạn → {status:'expired'}`, `mã hết lượt → {status:'used'}`, `mã senior → {status:'senior'}`, và cả ba đều không có `familyName`;
  - `mã hợp lệ → {status:'ok', familyName:'Nhà Thử', adminName:<name của members/{createdBy}>}`;
  - `mã có targetName 'Lan' → targetName:'Lan'`;
  - `đã là thành viên nhà đó → {status:'alreadyMember', familyName}`;
  - `không ghi gì`: đọc lại `invites/{code}` thấy `uses` không đổi.
- [ ] **Bước 2: Thêm test redeem (sẽ lỗi):**
  - `mã gắn targetPersonId 'p_lan', members/uidA đã có personId 'p_lan'`: uidB redeem được `joined`, `personId` khác `p_lan`, tức là dùng `fallbackPersonId`;
  - `mã gắn hồ sơ chưa ai nối → personId = 'p_lan'` (giữ hành vi cũ).
- [ ] **Bước 3: Chạy test** bằng `cd firebase/functions && npm test`. Kết quả mong đợi: các test mới FAIL.
- [ ] **Bước 4: Viết `previewFamilyInvite`.**
  - Đọc `invites/{code}`, `families/{fid}`, `families/{fid}/members/{uid}` và `families/{fid}/members/{invite.createdBy}`.
  - Thứ tự kiểm tra giống `redeemFamilyInvite`: đã là thành viên, senior, hết hạn, hết lượt.
  - `adminName` lấy từ `name` của thành viên người tạo mã. Nếu trống thì bỏ khoá này.
  - `targetName` lấy từ `invite.targetName`.
  - Không đọc toàn bộ danh sách thành viên.
  - Dùng chung các helper `normalizeCode`, `isInviteExpired`, `cleanString`.
- [ ] **Bước 5: Sửa redeem.** Tính `resolvedPersonId` xong thì kiểm tra trong `membersSnap` đã có sẵn: nếu có thành viên `id != uid` đang có `personId == targetPersonId`, thì dùng `fallbackPersonId`, không có thì `p_self_${nowMs}`.
- [ ] **Bước 6: Chạy lại `npm test` và `npm run build`.** Mong đợi: tất cả PASS, tsc không lỗi.
- [ ] **Bước 7: Commit** với lời nhắn "Máy chủ: xem trước mã mời, không nối hai tài khoản vào một hồ sơ".

### Việc 2: App: xem trước mã, mã Thành viên gắn hồ sơ

**File:**
- Sửa: `mobile/lib/core/cloud/invite_redeem_client.dart`, gồm interface, bản Firebase quanh dòng 253 và bản giả quanh dòng 390.
- Sửa: `mobile/lib/core/cloud/cloud_family_service.dart`
- Sửa: `mobile/lib/features/settings/presentation/family_invite_section.dart`
- Test: `mobile/test/sync/invite_preview_test.dart` (mới); sửa thêm `test/sync/cloud_family_test.dart` và `test/sync/senior_invite_flow_test.dart` nếu ca cũ đổi.

**Giao diện:**
- Tạo ra:
  - `enum InvitePreviewStatus { ok, notFound, expired, used, senior, alreadyMember }`;
  - `class FamilyInvitePreview { final InvitePreviewStatus status; final String? familyName; final String? adminName; final String? targetName; }`;
  - `InviteRedeemClient.previewFamilyInvite({required String code}) → Future<FamilyInvitePreview>`;
  - `CloudFamilyService.previewInvite(String code) → Future<FamilyInvitePreview>`, chuẩn hoá mã giống `joinWithCodeDetails` (trim, viết hoa, chặn '/').
- `FamilyInviteSection` có thêm tham số `{bool embedded = false}`. Khi `embedded` thì bỏ tiêu đề "Mời người vào nhà", để màn onboarding tự đặt tiêu đề.

- [ ] **Bước 1: Viết test (sẽ lỗi):**
  - bản giả `previewFamilyInvite` trả `ok` kèm tên nhà, tên quản trị, tên hồ sơ cho mã đã tạo; trả `notFound` cho mã lạ;
  - `previewInvite('k7q2md ')` gọi client với `'K7Q2MD'`;
  - `previewInvite('A/B')` trả `notFound` mà không gọi client;
  - `createInviteCode(presetLevel:'member', targetPersonId:'p_lan')` ghi `maxUses == 1`; mã không gắn hồ sơ vẫn `maxUses == 10`;
  - widget: chọn "Thành viên" vẫn thấy ô "Gắn với hồ sơ (tuỳ chọn)", danh sách bỏ người đã nối tài khoản. Tạo mã có chọn "Lan" thì gọi `createInviteCode` với `targetPersonId` của Lan và `targetName: 'Lan'`.
- [ ] **Bước 2: Chạy test**, mong đợi FAIL:
  ```bash
  flutter test test/sync/invite_preview_test.dart
  ```
- [ ] **Bước 3: Viết code.**
  - Bản Firebase gọi `_call('previewFamilyInvite', {'code': code})`, rồi đọc `status`. Trạng thái lạ thì coi là `notFound`.
  - Đổi `_seniorCandidateOptions` thành `_targetCandidateOptions`, dùng cho cả hai loại mã:
    - bỏ người đã có tài khoản nối vào: `PersonRecord.lifecycleStatus == PersonLifecycleStatus.claimed` (cách lọc giống `account_identity_sheets.dart:742`);
    - mã senior giữ nguyên điều kiện cũ.
  - Mã Thành viên có gắn hồ sơ thì `maxUses: 1`.
  - Câu chia sẻ của mã Thành viên có gắn hồ sơ thêm " cho <tên>", giống mã senior.
- [ ] **Bước 4: Chạy lại test đó và `flutter test test/sync`.** Mong đợi: PASS.
- [ ] **Bước 5: Commit** với lời nhắn "Mã mời Thành viên gắn được hồ sơ, thêm xem trước mã".

### Việc 3: Màn xin quyền và Hôm nay không hỏi lại vị trí

**File:**
- Tạo: `mobile/lib/features/onboarding/presentation/permission_primer_screen.dart`
- Sửa: `mobile/lib/core/state/app_state.dart` (cài đặt máy)
- Sửa: `mobile/lib/features/today/presentation/today_screen.dart` (`_maybeAskLocation`)
- Test: `mobile/test/permission_primer_test.dart` (mới), `mobile/test/device_prefs_signout_test.dart` (thêm ca)

**Giao diện:**
- Thêm vào `FamilyHubState`:
  - `bool get permissionPrimerSeen`;
  - `Future<void> markPermissionPrimerSeen()`.
- Đưa `permissionPrimerSeen` vào `devicePrefsJson()` và `applyDevicePrefsJson()` để nó còn sau khi đăng xuất. Giá trị không phải bool thì coi là false.
- Tạo ra:

  ```dart
  class PermissionPrimerActions {
    final Future<bool> Function() hasNotification;
    final Future<bool> Function() requestNotification;
    final Future<bool> Function() hasLocation;
    final Future<bool> Function() requestLocation;
  }
  ```

  - `PermissionPrimerActions.real(CloudServices? cloud, FamilyHubState state)`:
    - thông báo: `cloud.push.requestPermissionAndRegister(...)` rồi `state.requestNotificationPermissionIfNeeded()`, cùng logic `requestNotificationPermissionAfterCloudJoin`;
    - vị trí: `state.setLocationConsent(true)`, rồi đọc `LocationWeatherService.hasLocationPermission()`.
  - `Future<bool> shouldShowPermissionPrimer(PermissionPrimerActions a, {required bool isMobileNative})`: trả false khi không phải điện thoại, hoặc khi cả hai quyền đã được cho.
  - `class PermissionPrimerScreen extends StatefulWidget { required PermissionPrimerActions actions; required VoidCallback onDone; }`.

- [ ] **Bước 1: Viết test (sẽ lỗi):**
  - `chỉ hiện dòng chưa cho phép`: hasNotification true, hasLocation false, thì thấy "Vị trí" mà không thấy "Thông báo";
  - `bấm Cho phép ở Vị trí → gọi requestLocation 1 lần, dòng đổi thành "Đã bật"`;
  - `từ chối → dòng ghi "Chưa bật", vẫn bấm "Để sau" được`;
  - `"Để sau" → onDone được gọi, state.permissionPrimerSeen == true`;
  - `shouldShowPermissionPrimer` trả false khi không phải điện thoại, hoặc khi cả hai quyền đã có;
  - Today với `locationConsent == 'ask'` và `permissionPrimerSeen == true` thì không có sheet hỏi vị trí;
  - đăng xuất (`clearAllAccountData`) vẫn giữ `permissionPrimerSeen == true`.
- [ ] **Bước 2: Chạy test**, mong đợi FAIL:
  ```bash
  flutter test test/permission_primer_test.dart test/device_prefs_signout_test.dart
  ```
- [ ] **Bước 3: Viết code.**
  - Chữ trên màn lấy đúng mục 3.6 của đặc tả:
    - tiêu đề "Để Gia Ký nhắc đúng lúc";
    - dòng thông báo "Nhắc uống thuốc, ngày giỗ, tin nhắn và SOS.";
    - dòng vị trí "Xem thời tiết nơi bạn đang ở.";
    - nút "Cho phép" và "Để sau".
  - Khi cả hai dòng đã "Đã bật" thì nút dưới đổi thành "Tiếp tục".
  - Mọi cách rời màn đều gọi `markPermissionPrimerSeen()` trước `onDone`.
  - Ở Today, `_maybeAskLocation` return sớm khi `state.permissionPrimerSeen`.
- [ ] **Bước 4: Chạy lại test và `flutter test test/today_deep_test.dart test/location_weather_test.dart`.** Mong đợi: PASS.
- [ ] **Bước 5: Commit** với lời nhắn "Màn xin quyền một lần, Hôm nay không hỏi lại vị trí".

### Việc 4: Khung bước mới, màn chào và "Bạn muốn làm gì?"

**File:**
- Sửa: `mobile/lib/features/onboarding/presentation/onboarding_screen.dart`
- Test: `mobile/test/sync/sign_in_flow_test.dart`, `mobile/test/sync/onboarding_flow_test.dart`, `mobile/test/new_account_clean_test.dart` và các test có chữ "Tạo gia đình mới" hoặc "Vào nhà bằng mã mời". Tìm bằng `grep -rln "Tạo gia đình mới\|Vào nhà bằng mã mời\|Chọn cách bắt đầu" test`.

**Giao diện:**
- `enum OnboardingStep { welcome, choose, aboutYou, houseName, inviteFamily, enterCode, previewInvite, permissions }` đặt riêng trong file và thay `int _step`.
- Bỏ `_OnboardingFlow.create/join` và các hàm `_startCloudCreate`, `_startCloudJoin`.
- `_startCloudSignIn` là đường duy nhất từ nút "Bắt đầu".

- [ ] **Bước 1: Sửa và viết test (sẽ lỗi):**
  - màn chào có "Bắt đầu", "Máy của ông bà", "Dùng thử với dữ liệu mẫu", và không còn "Tạo gia đình mới" hay "Vào nhà bằng mã mời";
  - đăng nhập (auth giả) với tài khoản đã có nhà thì vào thẳng app, thấy "Đã vào lại nhà <tên>", không thấy "Bạn muốn làm gì?";
  - tài khoản chỉ có dòng họ thì giữ hành vi hiện nay;
  - tài khoản chưa có nhà thì thấy "Xin chào, <tên>", "Tài khoản này chưa ở nhà nào." và 3 thẻ "Tạo nhà mới", "Tôi có mã mời", "Dùng một mình trước", cùng chữ nhỏ "Đăng xuất";
  - "Đăng xuất" thì về màn chào, `cloud.auth.currentUser == null`;
  - nút back Android ở `choose` thì hỏi đăng xuất như `_handleBackToWelcome` hiện nay.
- [ ] **Bước 2: Chạy các test đó.** Mong đợi: FAIL.
- [ ] **Bước 3: Viết code.**
  - Đổi enum.
  - Màn chào dựng lại theo mục 3.1.
  - `_signInFlow` không còn tham số `targetFlow`:
    - có nhà hoặc họ thì giữ nhánh cũ;
    - không có thì `_step = OnboardingStep.choose`.
  - `PopScope` xử lý back theo bảng sau:

    | Bước | Back về |
    |---|---|
    | welcome | thoát app (canPop) |
    | choose | hỏi đăng xuất |
    | aboutYou | choose |
    | houseName | aboutYou |
    | inviteFamily | không quay lại được, chỉ có "Xong, vào nhà" |
    | enterCode | choose |
    | previewInvite | enterCode |
    | permissions | không quay lại được |

  - Ở việc này, các bước tạo nhà, nhập mã và "Dùng một mình trước" tạm gọi luồng cũ để test cũ vẫn chạy. Việc 5 và 6 thay chúng.
- [ ] **Bước 4: Chạy `flutter test test/sync test/new_account_clean_test.dart test/intro_splash_test.dart`.** Mong đợi: PASS.
- [ ] **Bước 5: Commit** với lời nhắn "Bắt đầu: màn chào một nút, hỏi một lần sau đăng nhập".

### Việc 5: Tạo nhà mới (1/2, 2/2, Mời người thân) và Dùng một mình trước

**File:**
- Sửa: `mobile/lib/features/onboarding/presentation/onboarding_screen.dart`
- Test: `mobile/test/sync/onboarding_create_flow_test.dart` (mới)

**Giao diện:**
- Dùng từ việc 2: `FamilyInviteSection(embedded: true)`.
- Dùng từ việc 3:
  - `shouldShowPermissionPrimer`;
  - `PermissionPrimerScreen(actions: PermissionPrimerActions.real(cloud, state), onDone: ...)`.
- Dùng sẵn có:
  - `EditableAvatar` và `pickAvatarSource` (`lib/core/widgets/avatar_source_sheet.dart`);
  - `state.completeOnboardingCreateNew(...)`;
  - `CloudFamilyService.createFamily(user, displayName:)`.
- Bỏ khỏi luồng: các ô biệt danh, ngày sinh, quê quán, số điện thoại trong bước hồ sơ, danh sách `_QuickRelativeDraft`, `_buildRelativeRow`, và lời gọi `requestNotificationPermissionAfterCloudJoin` trong onboarding.

- [ ] **Bước 1: Viết test (sẽ lỗi):**
  - Luồng đủ:
    1. "Tạo nhà mới";
    2. thấy "Bước 1/2" và "Bạn là ai"; ô họ tên có sẵn tên tài khoản; Nam và Nữ đều chưa chọn;
    3. "Tiếp tục";
    4. thấy "Bước 2/2" và "Nhà của bạn"; ô tên nhà rỗng, gợi ý "Nhà <tên>";
    5. nhập tên nhà, bấm "Tạo nhà";
    6. thấy "Mời người thân" và nút tạo mã;
    7. "Xong, vào nhà";
    8. thấy màn xin quyền (dùng actions giả) rồi "Để sau";
    9. vào app với `state.isCloudBound == true`, có đúng 1 hồ sơ của mình và tên nhà đúng.
  - Đếm màn: kiểm tra lần lượt các tiêu đề đã gặp, đúng 4 màn từ "Bạn muốn làm gì?" tới "Mời người thân" (theo tiêu chí 1).
  - Họ tên trống thì "Tiếp tục" báo lỗi ngay dưới ô, không sang bước 2.
  - Bấm "Tạo nhà" hai lần nhanh thì `createFamily` chỉ chạy 1 lần.
  - "Thêm người chưa dùng app" mở form tên và quan hệ. Lưu xong, người đó có trong danh sách "Gắn với hồ sơ".
  - Ở bước Mời, back Android không quay về bước 2/2.
  - "Dùng một mình trước":
    - tài khoản có tên: đi thẳng tới màn xin quyền rồi vào app, `isCloudBound == false`, hồ sơ mang tên tài khoản;
    - tài khoản không có tên: hiện "Bạn là ai" không có chỉ báo bước, rồi mới tới màn xin quyền.
  - Máy không phải điện thoại thì `shouldShowPermissionPrimer` trả false và vào thẳng app.
- [ ] **Bước 2: Chạy test**, mong đợi FAIL:
  ```bash
  flutter test test/sync/onboarding_create_flow_test.dart
  ```
- [ ] **Bước 3: Viết code.**
  - Dựng các bước theo mục 3.4 của đặc tả.
  - "Tạo nhà" gọi lại đúng chuỗi `_finishCreateNew` đang làm: tạo hồ sơ trên máy, rồi tạo nhà trên máy chủ. Bọc trong `_once`.
  - Ảnh Google: avatar lấy theo L-003. Ảnh người dùng chọn thì staging như ở Cài đặt.
- [ ] **Bước 4: Chạy lại test đó và `flutter test test/sync`.** Mong đợi: PASS.
- [ ] **Bước 5: Commit** với lời nhắn "Bắt đầu: tạo nhà 2 bước, mời người thân, dùng một mình".

### Việc 6: Tôi có mã mời (nhập mã, xem trước, vào nhà)

**File:**
- Sửa: `mobile/lib/features/onboarding/presentation/onboarding_screen.dart`
- Test: `mobile/test/sync/onboarding_join_flow_test.dart` (mới)

**Giao diện:**
- Dùng từ việc 2: `CloudFamilyService.previewInvite(code)` và `FamilyInvitePreview`.
- Dùng sẵn có:
  - `joinWithCodeDetails(user, code, displayName:)`;
  - câu báo lỗi mã hiện có trong `openJoinWithCode` (`sign_in_screen.dart:82`). Tách ra thành hàm `String joinErrorMessage(JoinResult r)` nếu chưa có.
  - hộp hỏi thay dữ liệu máy (`replacesLocalData`).

- [ ] **Bước 1: Viết test (sẽ lỗi):**
  - Mã đúng:
    1. nhập "k7q2md" thì ô tự viết hoa thành "K7Q2MD";
    2. "Tiếp tục";
    3. thấy "Bạn sắp vào", tên nhà, "Quản trị: <tên>";
    4. "Vào nhà", rồi "Để sau";
    5. vào app, đúng nhà.
  - Mã đã gắn hồ sơ "Lan":
    - thấy dòng "Mã này dành cho: Lan";
    - sau khi vào, `state.myPersonId` là id của Lan;
    - số người trong nhà không tăng, tức là không có hồ sơ trùng.
  - Mã sai, hết hạn hay hết lượt: báo đúng câu lỗi hiện có, ở lại màn nhập mã.
  - Mã senior: báo "Mã này dùng để ghép máy Ông/Bà, hãy chọn mục Máy của ông bà."
  - "Không phải nhà này? Nhập mã khác" thì về màn nhập mã, ô mã đã xoá trắng.
  - Không có ô hồ sơ nào giữa đăng nhập và "Vào nhà".
  - Máy đang có dữ liệu gia đình chưa lên máy chủ: hỏi thay dữ liệu như hiện nay. Bấm "Huỷ" thì ở lại màn xem trước.
  - Bấm "Vào nhà" hai lần nhanh thì redeem chỉ chạy 1 lần.
- [ ] **Bước 2: Chạy test**, mong đợi FAIL:
  ```bash
  flutter test test/sync/onboarding_join_flow_test.dart
  ```
- [ ] **Bước 3: Viết code.**
  - Ô mã là **một ô lớn**, chữ cách đều, giới hạn `inviteCodeLength` ký tự, tự viết hoa, dán được. Không làm 6 ô rời, vì dán và xoá trên 6 ô rời hay lỗi với bộ gõ tiếng Việt. Ghi lệch này vào mục 7 của đặc tả.
  - Màn xem trước theo mục 3.5. Dòng "Mã này dành cho" chỉ hiện khi `targetName` không rỗng.
  - `displayName` khi redeem lấy tên tài khoản.
- [ ] **Bước 4: Chạy lại test đó và `flutter test test/sync`.** Mong đợi: PASS.
- [ ] **Bước 5: Commit** với lời nhắn "Bắt đầu: vào nhà bằng mã có xem trước, không tạo hồ sơ trùng".

### Việc 7: Dọn, kiểm tra tổng, ảnh, tài liệu, APK

**File:**
- Sửa: `mobile/test/ui_audit/wide_layout_screenshots_test.dart`. Màn chào giữ số thứ tự cũ; thêm "Bạn muốn làm gì?", "Bước 1/2", "Mời người thân", "Bạn sắp vào" và màn xin quyền.
- Sửa: `docs/features/bat-dau-onboarding.md` (thêm mục 7 "Đã làm", ghi lệch ô mã), `docs/LOI-GHI-NHAN.md` (L-006 đã sửa).
- Xoá: code onboarding cũ không còn ai gọi. Kiểm tra bằng `flutter analyze lib`, không còn cảnh báo unused.

- [ ] **Bước 1:** `cd mobile && flutter analyze lib`. Mong đợi: No issues found.
- [ ] **Bước 2:** `flutter test`. Mong đợi: tất cả PASS (trước việc 1 là 1131).
- [ ] **Bước 3:** chụp ảnh 4 cỡ và so 390px:
  ```bash
  flutter test test/ui_audit/wide_layout_screenshots_test.dart --dart-define=CAPTURE_SCREENSHOTS=true --dart-define=COMPARE_390=true
  ```
  Mong đợi: chỉ màn chào khác ảnh cũ. Cập nhật ảnh cũ của màn chào bằng `ALLOW_DIFF_390`, rồi lưu bộ ảnh mới vào `docs/ui-audit/2026-12-06-man-rong/sau-nang-cap/`.
- [ ] **Bước 4:** xem ảnh 390px ở chế độ người cao tuổi của 6 màn mới. Không chữ nào xuống dòng.
- [ ] **Bước 5:** `cd firebase/functions && npm test`. Mong đợi: PASS.
- [ ] **Bước 6:** build APK v8:
  ```bash
  flutter build apk --release --split-per-abi --target-platform android-arm64 --obfuscate --split-debug-info=build/symbols
  ```
  Chỉ gửi file arm64-v8a.
- [ ] **Bước 7:** commit "Bắt đầu: ảnh, tài liệu, dọn code cũ", push nhánh và báo người dùng. Nhắc người dùng chạy `firebase deploy --only functions`: có hàm mới `previewFamilyInvite`, và không deploy thì màn xem trước báo lỗi.
