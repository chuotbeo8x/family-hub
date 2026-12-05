# Đồng bộ Firebase, phần 3: Thông báo đẩy & Cloud Functions — Kế hoạch triển khai

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.
>
> **Trình tự & nhánh làm việc:** Thực hiện trên nhánh `claude/thong-bao-day` (tách từ `main` mới nhất), làm xong toàn bộ Phần 3 và gộp vào `main` trước khi bắt đầu Phần 4 (`docs/superpowers/plans/2026-12-06-anh-web-ket.md`).

**Mục tiêu:** Gửi thông báo đẩy kịp thời qua Cloud Functions và FCM cho SOS, tin nhắn, lời mời, việc được giao, người mới vào và nhắc giỗ/đăng kiểm hằng ngày, đồng thời khoá quyền đọc tin nhắn riêng, chuyển kiểm tra mã mời sang hàm callable và mở lại mã mời cấp `senior` cho "Máy của ông bà".

**Cách làm:** Dựng thư mục `firebase/functions` (TypeScript, Node 22, Cloud Functions v2 tại vùng `asia-southeast1`) chạy song song với `SyncEngine` sẵn có; tách tin nhắn riêng sang collection `families/{fid}/directMessages/{id}` có lọc truy vấn theo người tham gia, ghi cảnh báo SOS trực tiếp vào `families/{fid}/sosAlerts/{id}` để phát ngay không qua debounce, và chuyển toàn bộ kiểm tra mã mời sang ba hàm callable chạy transaction phía server. Trên ứng dụng Flutter, lưu FCM token theo máy tại `users/{uid}/devices/{deviceId}` (tái sử dụng `deviceId` của `family_hub_sync.db`), tách việc xin quyền thông báo ra khỏi lúc mở app, mở đúng màn hình khi bấm thông báo và giữ nhắc hạn giấy tờ Két hoàn toàn cục bộ trên máy để vừa không lộ dữ liệu riêng tư vừa không trùng với nhắc giờ sẵn có.

**Công nghệ:** Flutter (`firebase_messaging`, `cloud_functions`, `flutter_local_notifications`), TypeScript (Node 22), Firebase Functions v2 (`firebase-functions`, `firebase-admin`), Vitest + Firebase Functions/Firestore Emulator, `@firebase/rules-unit-testing`, `flutter_test`, `FakeAuthService`, `MemoryRemoteStore`, `fake_cloud_firestore`.

**Spec:** Ý chính Phần 3 ở cuối `docs/superpowers/plans/2026-12-04-dong-bo-firebase.md`, yêu cầu chi tiết cho Phần 3 của chủ dự án, và `docs/superpowers/BAN-GIAO-dong-bo.md` mục 3, 4, 6.

---

## Quy tắc chung của dự án

- **Điều kiện chạy test & kiểm tra tĩnh:**
  - Chỉ commit khi toàn bộ `cd mobile && flutter test` in `All tests passed!`.
  - Khi sửa `firebase/` hoặc `firebase/functions/`: cả `cd firebase && npm test` (luật Firestore trên emulator) và `cd firebase/functions && npm test` (unit test lịch âm + functions trên emulator) đều phải qua hết.
  - Không chạy `dart format` cho file có sẵn.
  - `cd mobile && flutter analyze lib`: không thêm bất kỳ cảnh báo hay lỗi mới nào (chấp nhận baseline sẵn có: các deprecation của `package:flutter/material.dart`, và `unnecessary_import` ở `kinship_lookup_screen.dart:5`, `vault_screen.dart:2`).
- **Quy tắc dữ liệu, bảo mật & đồng bộ:**
  - Dữ liệu Cá nhân và Két (`vaultDocs`, `vaultAuditLogs`, `emergencyGrant`) không bao giờ lên `families/` hay `clans/`. Nhắc hạn giấy tờ Két chỉ chạy cục bộ trên máy.
  - Bản Dùng thử (`isExploreMode == true`, lưu ở `family_hub_demo`) không bao giờ ghi lên máy chủ, không đăng ký FCM token và không gửi `sosAlerts`.
  - Không đưa khoá bí mật hay tệp tài khoản dịch vụ (service account JSON) vào repo.
- **Quy tắc giao diện & chữ thông báo:**
  - Tiếng Việt đơn giản, **không emoji** (cả trên UI lẫn tiêu đề/nội dung thông báo đẩy).
  - Chế độ Người cao tuổi: chữ trên nút và nhãn chính giữ một dòng (`hubButtonLabel`, `maxLines: 1`, `softWrap: false`, `overflow: TextOverflow.ellipsis`).
  - Không điền sẵn giá trị giả; dùng một kiểu chọn thống nhất (`HubChoiceChips`, `HubSegmentedBar`); màu chính xanh ngọc (`AppTheme.primaryEmerald`); menu `"⋮"` mở bottom sheet (`showHubActionSheet`); nút xoá và nút nguy hiểm dùng viền đỏ (`hubDangerOutlinedStyle`).
  - Không lộ nội dung Két hay thông tin nhạy cảm (nội dung tin nhắn riêng theo lựa chọn mặc định, tên/số giấy tờ Két) trên màn hình khoá.
- **Quy tắc quy trình & commit:**
  - Làm tuần tự từng task: ghi `BASE`, 1 agent mới làm theo TDD (viết test trước -> thấy hỏng -> sửa code -> chạy toàn bộ test), 1 agent mới kiểm tra `git diff BASE..HEAD` (sửa -> kiểm lại đến khi sạch).
  - Ghi tiến độ, quyết định (`Ruling: ...`) và lỗi nhỏ tại `.superpowers/sdd/2026-12-06-thong-bao-day/progress.md`.
  - Commit viết bằng tiếng Việt, không thêm dòng `Claude-Session` giả.

---

## Chỗ dễ sai

1. **Đặt luật khoá tin nhắn riêng trong `familyMessages` sẽ làm gãy đồng bộ của cả nhà:** Firestore rules không phải bộ lọc; `FirestoreRemoteStore.watch` và `fetchAll` (`firestore_remote_store.dart:156-206`) hiện đọc cả collection không có `where`. Nếu đặt luật `resource.data.channel != 'direct' || myPerson in participantIds` ngay trên `families/{fid}/familyMessages`, toàn bộ truy vấn `SyncEngine` sẽ bị `permission-denied`. Phải tách `channel == direct` sang `families/{fid}/directMessages/{id}` và truyền `QueryFilter('participantIds', arrayContains: myPersonId)` khi `watch`/`fetchAll`.
2. **Gửi SOS bị trễ nếu dựa vào `recordSos()` hay `SyncEngine`:** `SosScreen` (`sos_screen.dart:155-173`) hiện chỉ gọi `recordSos()` trong `dispose()` (khi người dùng đóng màn SOS), và `sosLog` là `localOnly` (`sync_routes.dart:78`). Nếu đợi `dispose()`, người nhà không nhận được báo SOS kịp thời. Phải gọi `SosAlertService.sendSosAlert()` ghi thẳng vào `families/{fid}/sosAlerts/{id}` ngay trong `_callFirst()` khi hết đếm ngược hoặc bấm `"Gọi ngay"` (khi `!widget.isTest`), giữ nguyên `sosLog` cục bộ để không phá `sync_routes_test.dart`.
3. **Gửi trùng thông báo ở 3 điểm khác nhau:**
   - `FamilyHubState.createInvitation` (`app_state.dart:10096-10100`) vừa tạo `EventInvitation` vừa chèn một `FamilyMessage` có `linkedEventId != null`: trigger tin nhắn phải bỏ qua khi `linkedEventId != null` để không bắn hai thông báo cho một lời mời.
   - `LocalAlarmService` và `_reconcileAlarms` (`app_state.dart:3945-4002`) đã đặt sẵn chuông nhắc thuốc (`medicineDoses`), nhắc việc có hẹn (`tasks` có `remindBefore != null`), và nhắc sự kiện có hẹn (`customEvents` có `remindBefore != null`) trên từng máy: hàm lịch hằng ngày trên server tuyệt đối không gửi lại 3 loại này; chỉ nhắc giỗ (`clanPersons`, `customEvents` có `repeatYearlyLunar == true && remindBefore == null`) và hạn xe (`vehicles`).
   - Cloud Scheduler có thể chạy lại khi lỗi mạng tạm thời: phải ghi dấu idempotency `sentReminders/{yyyy-mm-dd}_{key}` để không bắn lặp trong cùng một ngày.
4. **Xin quyền thông báo ngay lúc mở app và lọt chữ nhạy cảm lên màn khoá:** `NativeLocalAlarmService.initialize()` (`local_alarm_service.dart:180-196`) đang gọi `requestNotificationsPermission()` ngay bên trong `loadFromStorage()` (`app_state.dart:3363`). Phải tách hẳn `requestNotificationPermission()` ra khỏi `initialize()` để chỉ hỏi ở thời điểm hợp lý; đồng thời nhắc hạn giấy tờ Két (`vaultDocs.expiryDate`) phải chạy cục bộ với nội dung trung tính (`"Có giấy tờ trong Két sắp hết hạn — mở Gia Ký để xem"`), không nhắc tên hay số giấy tờ.
5. **Máy đã đăng xuất vẫn nhận thông báo, hoặc người lập nhà tự nhận tin "người mới vào":** `CloudServices.signOutAndClear()` phải xoá `users/{uid}/devices/{deviceId}` TRƯỚC khi dừng sync, xoá `clearAllAccountData()` và `auth.signOut()`; trigger FCM phía server phải tự xoá token trả lỗi `messaging/registration-token-not-registered`; trigger `members/{uid}` chỉ gửi thông báo "người mới vào" khi bản ghi có `inviteCode` khác rỗng.

---

## Đã chốt (chọn Lựa chọn A cho cả 4 mục)

1. **Cách đăng nhập không mật khẩu cho "Máy của ông bà" — Lựa chọn A:** Hàm callable `redeemSeniorInvite` dùng Firebase Admin SDK cấp **Custom Token** (gắn thẳng với tài khoản `senior_<familyId>_<id>`), app đăng nhập qua `signInWithCustomToken`. Không cần bật Anonymous Auth trên Firebase Console, dễ thu hồi và ghép lại đúng hồ sơ ông bà nếu đổi máy.
2. **Hiển thị nội dung tin nhắn riêng trên màn hình khoá — Lựa chọn A:** Mặc định ẩn nội dung chi tiết của tin nhắn riêng trên thông báo đẩy (chỉ hiện `"Tin nhắn mới từ <Tên người gửi>"`, bấm vào mở thẳng cuộc trò chuyện trong app); thêm công tắc trong Cài đặt nếu người dùng tự chọn bật xem trước.
3. **Khung giờ và mốc ngày của hàm nhắc hằng ngày trên máy chủ — Lựa chọn A:** Chạy 1 lần/ngày lúc **07:30 giờ Việt Nam (`Asia/Ho_Chi_Minh`)**; nhắc ngày giỗ trước `anniversaryRemindDaysBefore` (mặc định **3 ngày**) và đúng ngày giỗ (**0 ngày**); nhắc hạn đăng kiểm, bảo hiểm và phí đường bộ xe trước **30 ngày, 7 ngày và 1 ngày**.
4. **Cách áp dụng Giờ yên tĩnh (`quietHoursEnabled`, mặc định `22:00–06:30`) — Lựa chọn A:** Trong khung giờ yên tĩnh của từng máy (đồng bộ qua `users/{uid}/devices/{deviceId}`), Cloud Functions tạm không gửi các thông báo thường; riêng **SOS luôn gửi ngay mức khẩn cấp, không bao giờ bị chặn**.

---

## Tổng hợp đường dẫn, hàm và kiểu dữ liệu dùng chung

### Đường dẫn Firestore dùng trong Phần 3
- `users/{uid}/devices/{deviceId}` — token FCM và tuỳ chọn thông báo của từng máy (dùng chung `deviceId` tạo bởi `loadOrCreateDeviceId` trong `cloud_scope.dart`). Trường chính: `fcmToken` (`String`), `platform` (`'android' | 'ios' | 'web'`), `notifyMessages` (`bool`), `notifyTasks` (`bool`), `notifyInvitations` (`bool`), `notifyMemberJoined` (`bool`), `notifyAnniversary` (`bool`), `notifyBillsAndVehicles` (`bool`), `showDmPreviewOnLockScreen` (`bool`), `quietHoursEnabled` (`bool`), `quietStart` (`String`, `'HH:mm'`), `quietEnd` (`String`, `'HH:mm'`), `timezoneOffsetMinutes` (`int`, `420`), `updatedAtIso` (`String`).
- `families/{fid}/directMessages/{id}` — tin nhắn riêng tách khỏi `familyMessages` (chỉ người có `personId` trong `participantIds` được đọc/nghe).
- `families/{fid}/sosAlerts/{id}` — cảnh báo SOS tức thì (`id`, `familyId`, `senderUid`, `senderPersonId`, `senderName`, `atIso`, `lat`, `lng`, `accuracyM`, `locationIsOld`, `batteryPercent`, `homeAddress`, `calledName`, `calledPhone`, `_by`, `_at`).
- `families/{fid}/sentReminders/{key}` và `clans/{cid}/sentReminders/{key}` — khoá chống gửi trùng nhắc lịch hằng ngày (`client` bị chặn đọc/ghi, chỉ Admin SDK truy cập).

### Tên hàm Cloud Functions (`firebase/functions/src/`, vùng `asia-southeast1`, Node 22)
- Lịch âm (`lunar.ts`): `solarToLunar`, `lunarToSolar`, `lunarToSolarSafe`, `daysUntilLunarAnniversary`, `parseVnDate`.
- Mã mời callable (`invites.ts`): `redeemFamilyInvite`, `redeemClanInvite`, `redeemSeniorInvite`.
- Gửi FCM dùng chung (`fcm.ts`): `sendPushToUids`, `shouldSuppressByQuietHours`.
- Cảnh báo SOS (`sos.ts`): `onSosAlertCreated`.
- Sự kiện Firestore (`events.ts`): `onFamilyMessageCreated`, `onDirectMessageCreated`, `onClanMessageCreated`, `onEventInvitationCreated`, `onTaskWritten`, `onFamilyMemberJoined`, `onClanMemberJoined`.
- Nhắc lịch hằng ngày (`daily_reminders.ts`): `sendDailyReminders`, `runDailyRemindersForDate`.

### Chuẩn payload `data` của mọi thông báo FCM (chỉ chứa `String`)
- `type`: `'sos' | 'message' | 'dm' | 'invitation' | 'task' | 'member' | 'anniversary' | 'vehicle' | 'vault'`
- `space`: `'family' | 'clan' | 'personal'`
- `targetId`: mã bản ghi đích hoặc `conversationKey` (`'dm:...'`, `'familyChat'`, `'seniorMailbox'`, `'clanBroadcast'`, `invitation.id`, `task.id`, `vehicle.id`, `alert.id`, `doc.id`)
- `familyId`: chuỗi `fid` (rỗng nếu không thuộc nhà)
- `clanId`: chuỗi `cid` (rỗng nếu không thuộc họ)
- `alertId`: mã `sosAlerts/{id}` (khi `type == 'sos'`)

### Tên kiểu và giao diện Dart dùng chung giữa các Task
- `QueryFilter` (`mobile/lib/core/sync/remote_store.dart`)
- `InviteRedeemClient`, `CloudFunctionsInviteClient`, `MemoryInviteRedeemClient`, `FamilyInviteRedeemResponse`, `ClanInviteRedeemResponse`, `SeniorInviteRedeemResponse` (`mobile/lib/core/cloud/invite_redeem_client.dart`)
- `PushMessagingAdapter`, `FirebasePushMessagingAdapter`, `MemoryPushMessagingAdapter`, `DeviceNotificationPrefs`, `PushTokenService` (`mobile/lib/core/notifications/push_token_service.dart`)
- `IncomingSosAlert`, `SosAlertService` (`mobile/lib/core/cloud/sos_alert_service.dart`)
- `IncomingSosAlertScreen` (`mobile/lib/features/senior/presentation/incoming_sos_alert_screen.dart`)
- `NotificationDeepLink`, `NotificationDeepLinkRouter` (`mobile/lib/core/notifications/notification_deep_link.dart`)

---

## Danh sách các Task

### Task 1: Dựng `firebase/functions` (TypeScript, Node 22) và thư viện âm lịch `lunar.ts`

**Files:**
- Create:
  - `firebase/functions/package.json`
  - `firebase/functions/tsconfig.json`
  - `firebase/functions/vitest.config.ts`
  - `firebase/functions/src/index.ts`
  - `firebase/functions/src/lunar.ts`
- Modify:
  - `.gitignore` (thêm `firebase/functions/lib/` để không commit bản dịch TypeScript)
  - `firebase/firebase.json` (thêm `"functions": { "source": "functions", "runtime": "nodejs22" }` và `"emulators.functions": { "host": "127.0.0.1", "port": 5001 }`, `"emulators.auth": { "host": "127.0.0.1", "port": 9099 }`)
- Test:
  - `firebase/functions/tests/lunar.test.ts`

**Interfaces:**
- Produces trong `firebase/functions/src/lunar.ts`:
  - `interface LunarDateParts { day: number; month: number; year: number; isLeap: boolean }`
  - `solarToLunar(dd: number, mm: number, yy: number): LunarDateParts`
  - `lunarToSolar(lunarDay: number, lunarMonth: number, lunarYear: number, lunarLeap?: boolean): { day: number; month: number; year: number } | null`
  - `lunarToSolarSafe(lunar: LunarDateParts): { day: number; month: number; year: number }` (tháng thiếu ngày 30 lùi về 29; năm không có tháng nhuận đổi về tháng thường; chuyển trực tiếp thuật toán Hồ Ngọc Đức múi giờ `GMT+7` từ `mobile/lib/core/utils/lunar_calendar.dart`)
  - `daysUntilLunarAnniversary(lunarDay: number, lunarMonth: number, isLeap: boolean, refDateVn: { day: number; month: number; year: number }): number`
  - `parseVnDate(raw: string): { day: number; month: number; year: number } | null` (đọc chuỗi `'dd/mm/yyyy'` hoặc `'d/m/yyyy'` của `VehicleRecord` và `CustomCalendarEvent`)
  - `toVnDateComponents(date: Date): { day: number; month: number; year: number; isoDate: string; minutesOfDay: number }` (tính theo `UTC+7` bất kể múi giờ máy chạy hàm)

- [ ] **Step 1:** Khởi tạo `firebase/functions/package.json` (`firebase-functions`, `firebase-admin`, `typescript`, `vitest`, `firebase-functions-test`, script `build` và `test`), cài gói `npm install` (cài trong thư mục `firebase/functions`, không commit `node_modules/`), và viết `firebase/functions/tests/lunar.test.ts`:
  - `test('đổi dương sang âm và âm sang dương khớp đúng các mốc chuẩn Việt Nam')`: kiểm tra Tết 2026 (`17/02/2026` == 01/01 Bính Ngọ), các năm nhuận (2023 nhuận tháng 2, 2025 nhuận tháng 6), và đối chiếu chéo ít nhất 10 ngày lấy từ kết quả của `mobile/lib/core/utils/lunar_calendar.dart`.
  - `test('ngày 30 tháng thiếu và ngày giỗ tháng nhuận quy đổi an toàn không mất giỗ')`: `lunarToSolarSafe` trả về ngày 29 khi tháng âm năm đích chỉ có 29 ngày và lùi về tháng thường khi năm đích không có tháng nhuận.
  - `test('daysUntilLunarAnniversary tính đúng số ngày còn lại khi qua Tết và đúng ngày giỗ')`: trả về `0` khi trùng ngày âm, `3` khi còn 3 ngày kể cả vắt qua tháng 12 âm lịch sang tháng 1.
  - `test('parseVnDate đọc chuẩn dd/mm/yyyy của xe và bỏ qua chuỗi sai hoặc rỗng')`: đọc `'05/12/2026'`, từ chối `''`, `'31/02/2026'`.
- [ ] **Step 2:** Chạy `cd firebase/functions && npm test`. Mong đợi FAIL do chưa có `lunar.ts`.
- [ ] **Step 3:** Viết `firebase/functions/src/lunar.ts`, `src/index.ts`, `tsconfig.json`, cập nhật `.gitignore` và `firebase/firebase.json`.
- [ ] **Step 4:** Chạy `cd firebase/functions && npm run build && npm test`, chạy `cd firebase && npm test` (đảm bảo emulator cấu hình mới vẫn chạy bình thường) và `cd mobile && flutter test`. Mong đợi PASS hết.
- [ ] **Step 5:** Commit `Thông báo đẩy: dựng firebase/functions và lịch âm TypeScript`.

---

### Task 2: Khoá tin nhắn riêng (`directMessages`), lọc truy vấn `RemoteStore`, và mở luật Firestore cho `devices` & `sosAlerts`

**Files:**
- Modify:
  - `mobile/lib/core/sync/remote_store.dart`
  - `mobile/lib/core/sync/firestore_remote_store.dart`
  - `mobile/lib/core/sync/memory_remote_store.dart`
  - `mobile/lib/core/sync/sync_routes.dart`
  - `mobile/lib/core/sync/sync_space.dart`
  - `mobile/lib/core/sync/sync_engine.dart`
  - `mobile/lib/core/state/app_state.dart`
  - `firebase/firestore.rules`
- Test:
  - `firebase/tests/dm_rules.test.ts` (Create)
  - `mobile/test/sync/direct_message_sync_test.dart` (Create)

**Interfaces:**
- Produces:
  - Trong `mobile/lib/core/sync/remote_store.dart`:
    - `class QueryFilter { const QueryFilter(this.field, {required this.arrayContains}); final String field; final Object arrayContains; }`
    - Mở rộng `RemoteStore.watch(String collectionPath, {QueryFilter? filter})` và `RemoteStore.fetchAll(String collectionPath, {bool serverOnly = false, QueryFilter? filter})`.
  - Trong `mobile/lib/core/sync/sync_routes.dart`:
    - Thêm `this.requiresFilter = false` vào `SyncRoute`; khai báo `const familyVirtualRoutes = <String, SyncRoute>{ 'directMessages': SyncRoute('directMessages', SyncScope.family, RouteShape.list, spaceField: 'channel', requiresFilter: true) };`.
    - Tách chiếu hai đường: `directMessages` nhận mọi `FamilyMessage` có `channel == 'direct'`, còn `familyMessages` trong `SyncScope.family` chỉ chiếu `channel != 'direct'`.
  - Trong `mobile/lib/core/sync/sync_space.dart` & `sync_engine.dart`:
    - Thêm `'directMessages'` vào `seniorWritableCollections` (`sync_space.dart:22`) để ông bà mở đọc (`markConversationRead`) hoặc trả lời tin nhắn riêng không bị `SyncEngine` văng lỗi quyền.
    - Thêm tham số tuỳ chọn `QueryFilter? Function(SyncRoute route)? queryFilterFor` trên `SyncSpaceConfig`; trong `SyncSpaceConfig.family(state)` trả `QueryFilter('participantIds', arrayContains: pid)` cho `route.jsonKey == 'directMessages'` (khi `state.myPersonId` không rỗng) và gắn `familyVirtualRoutes` vào `routes` của nhà.
    - Trong `SyncEngine._workingJson()` (`sync_engine.dart:195`): hỗ trợ khoá từ `familyVirtualRoutes` và ghi đè khoá `'familyMessages'` từ bản chiếu để `_applyBatch` không đọc nhầm tin `direct` từ `toJson()`. **Chỉ** khi `route.requiresFilter` là `true` mà `queryFilterFor` trả `null` (chưa có `myPersonId`), mới bỏ qua không gọi `fetchAll`/`watch`, không trộn kết quả rỗng ở `_pull()`, và không đẩy `_pushNow()` để tránh Firestore từ chối hay xoá nhầm tin riêng trên máy (không bỏ qua các route thường vốn không dùng filter!).
    - Truyền thêm `{SyncScope? scope}` từ `SyncEngine` vào `_state.applyRemoteJson(partial, scope: _space.scope)` (gồm cả ở `_pull()`, `_applyPulledOneByOne` và luồng realtime).
    - **Chuyển tin nhắn riêng cũ (`channel == 'direct'`) từ `families/{fid}/familyMessages` sang `families/{fid}/directMessages` (cơ chế máy người gửi tự chuyển khi mở app):** mỗi khi `SyncScope.family` kéo `families/{fid}/familyMessages` thấy bản ghi cũ có `channel == 'direct'`, lọc bỏ khỏi danh sách `familyMessages` đưa vào `app_state`; đồng thời nếu `senderPersonId == myPersonId` (và `myPersonId` khác rỗng, đủ 2 người trong `participantIds` gồm `senderPersonId`), `SyncEngine` chép đầy đủ bản ghi đó (giữ nguyên `id`) sang `families/{fid}/directMessages/{id}` trước, **chỉ sau khi ghi sang `directMessages/{id}` thành công mới xoá `families/{fid}/familyMessages/{id}`** (an toàn nếu tắt app giữa chừng, mở lại chuyển tiếp không mất tin).
  - Trong `mobile/lib/core/state/app_state.dart`:
    - Cập nhật `_applyJson` và `applyRemoteJson(Map<String, dynamic> partial, {SyncScope? scope})` nhận khoá ảo `'directMessages'` và tham số tuỳ chọn `scope` (mặc định `null` để giữ tương thích test cũ):
      - Khi `partial` có `'directMessages'`: thay thế **chỉ** phần `channel == 'direct'` theo danh sách nhận về (để tin riêng bị xoá từ máy khác cũng mất trên máy này), đồng thời **bảo toàn** `familyChat`, `seniorMailbox` và `clanBroadcast`.
      - Khi `partial` có `'familyMessages'`: nếu `scope == SyncScope.family` chỉ thay `familyChat`/`seniorMailbox` và bảo toàn `direct` + `clanBroadcast`; nếu `scope == SyncScope.clan` chỉ thay `clanBroadcast` và bảo toàn `familyChat`/`seniorMailbox` + `direct`; nếu `scope == null` thay toàn bộ tin không phải `direct` (giữ `direct`), giữ nguyên rollback an toàn.
  - Trong `firebase/firestore.rules`:
    - `function myFamilyPerson(fid)` đọc `get(memberPath(fid, request.auth.uid)).data.get('personId', '')`.
    - `match /families/{fid}/familyMessages/{id}`: trong `match /families/{fid}/{coll}/{docId}` đổi `coll != 'members'` thành `!(coll in ['members', 'directMessages', 'sosAlerts', 'sentReminders'])`, thêm vào điều kiện `allow write:` của block wildcard đó `&& (coll != 'familyMessages' || request.resource == null || request.resource.data.get('channel', '') != 'direct')` (vẫn cho `admin`/`member` `delete` bản cũ khi `request.resource == null`), và bổ sung riêng cho `senior` quyền `allow delete` trên `families/{fid}/familyMessages/{id}` khi `resource.data.get('channel', '') == 'direct' && myFamilyPerson(fid) != '' && resource.data.get('senderPersonId', '') == myFamilyPerson(fid)` để máy ông bà tự dọn tin riêng cũ của mình sau khi chuyển xong.
    - `match /families/{fid}/directMessages/{id}`:
      - `allow read: if isMember(fid) && resource != null && myFamilyPerson(fid) != '' && myFamilyPerson(fid) in resource.data.participantIds;`
      - `allow create: if isMember(fid) && request.resource.data.get('channel', '') == 'direct' && myFamilyPerson(fid) != '' && myFamilyPerson(fid) in request.resource.data.participantIds && request.resource.data.get('senderPersonId', '') == myFamilyPerson(fid);`
      - `allow update: if isMember(fid) && request.resource.data.get('channel', '') == 'direct' && myFamilyPerson(fid) != '' && myFamilyPerson(fid) in resource.data.participantIds && request.resource.data.get('participantIds', []) == resource.data.get('participantIds', []) && request.resource.data.get('senderPersonId', '') == resource.data.get('senderPersonId', '');` (cho phép cả `senior` tham gia cập nhật `readByPersonIds` khi mở cuộc trò chuyện trong `markConversationRead`!)
      - `allow delete: if isMember(fid) && (levelOf(fid) == 'admin' || resource.data.get('senderPersonId', '') == myFamilyPerson(fid));`
    - `match /families/{fid}/sosAlerts/{id}`:
      - `allow read: if isMember(fid);`
      - `allow create: if isMember(fid) && request.resource.data.get('senderUid', '') == request.auth.uid && request.resource.data.get('familyId', '') == fid && request.resource.data.get('isTest', false) == false;`
      - `allow update, delete: if false;`
    - `match /families/{fid}/sentReminders/{id}` và `match /clans/{cid}/sentReminders/{id}`: `allow read, write: if false;`
    - `match /users/{uid}/devices/{deviceId}`: `allow read, write: if signedIn() && uid == request.auth.uid;`

- [ ] **Step 1:** Viết test hỏng:
  - `firebase/tests/dm_rules.test.ts`:
    - `test('thành viên thứ 3 trong nhà không get và không list được directMessages của 2 người khác')`
    - `test('người gửi và người nhận đọc được directMessages bằng where array-contains đúng personId')`
    - `test('ông bà senior tham gia cuộc trò chuyện đọc và cập nhật được readByPersonIds trên directMessages')`
    - `test('chuyển tin riêng cũ ở familyMessages sang directMessages rồi xoá bản cũ thành công cho cả member và senior, sau đó người thứ 3 không đọc được')`
    - `test('không được ghi channel direct vào familyMessages và không giả mạo senderPersonId')`
    - `test('ông bà senior tạo được sosAlerts của chính mình và không ai sửa xoá được sosAlerts')`
    - `test('người khác trong nhà không đọc ghi được users/{uid}/devices/{deviceId}')`
  - `mobile/test/sync/direct_message_sync_test.dart`:
    - `test('máy A gửi tin riêng cho máy B qua SyncEngine: B nhận đủ, máy C cùng nhà không nhận')`
    - `test('tin riêng cũ trong families/{fid}/familyMessages được máy người gửi tự chuyển sang directMessages và xoá sạch bản cũ, người thứ 3 không đọc được')`
    - `test('nếu bước xoá familyMessages gặp lỗi giữa chừng sau khi đã ghi directMessages, lần mở sau tự dọn sạch bản cũ mà không mất tin')`
    - `test('SyncEngine nhà và SyncEngine họ kéo familyMessages/directMessages không ghi đè mất kênh của nhau kể cả clanBroadcast')`
    - `test('FirestoreRemoteStore lọc QueryFilter arrayContains trên FakeFirebaseFirestore và bỏ qua route requiresFilter nếu myPersonId rỗng')`
    - `test('ông bà senior mở đọc directMessages gọi markConversationRead đồng bộ bình thường không bị lỗi quyền')`
- [ ] **Step 2:** Chạy `cd firebase && npm test` và `cd mobile && flutter test test/sync/direct_message_sync_test.dart`. Mong đợi FAIL.
- [ ] **Step 3:** Cập nhật `remote_store.dart`, `firestore_remote_store.dart`, `memory_remote_store.dart`, `sync_routes.dart`, `sync_space.dart`, `sync_engine.dart`, `app_state.dart` và `firebase/firestore.rules`. Chú ý cập nhật cả chỗ dọn dữ liệu/xoá thành viên không làm văng `permission-denied` khi `myPersonId` trống.
- [ ] **Step 4:** Chạy `cd firebase && npm test` và `cd mobile && flutter test` (xác nhận toàn bộ `sync_routes_test.dart` và `sync_diff_test.dart` vẫn xanh). Mong đợi PASS hết.
- [ ] **Step 5:** Commit `Thông báo đẩy: khoá tin nhắn riêng, chuyển tin riêng cũ và mở luật devices, sosAlerts`.

---

### Task 3: Chuyển kiểm tra mã mời nhà và họ sang Cloud Functions callable & đơn giản hoá `firestore.rules`

**Files:**
- Create:
  - `firebase/functions/src/invites.ts`
  - `firebase/functions/tests/invites.test.ts`
  - `mobile/lib/core/cloud/invite_redeem_client.dart`
- Modify:
  - `firebase/functions/src/index.ts`
  - `firebase/firestore.rules` (đơn giản hoá `invites/{code}`, `clanInvites/{code}`, bỏ nhánh `validJoin`/`validClanJoin` self-create trên `members/{uid}`, thêm `presetLevel` / `targetPersonId` vào rule tạo `invites/{code}` cho admin nhà; giữ `families/{fid}/members/{uid}` và `clans/{cid}/members/{uid}` self-create CHỈ cho luồng tạo nhà/họ mới với `level == 'admin'`!)
  - `firebase/tests/rules.test.ts`
  - `firebase/tests/clan_rules.test.ts` (gồm cả 2 test `joinClanBatch` ở nhóm `Con trỏ users/{uid}` dòng `1733` và `1798`)
  - `mobile/pubspec.yaml` (thêm `cloud_functions` phiên bản tương thích `firebase_core: ^5.2.0`)
  - `mobile/lib/core/cloud/cloud_family_service.dart` (bỏ `_remote.getDoc` kiểm trùng ở `createInviteCode` dòng `230-235`)
  - `mobile/lib/core/cloud/cloud_clan_service.dart` (bỏ `_remote.getDoc` kiểm trùng ở `createClanInvite` dòng `263-268`)
  - `mobile/lib/core/cloud/cloud_scope.dart`
  - `mobile/lib/main.dart`
  - Cập nhật `mobile/test/sync/cloud_family_test.dart`, `cloud_clan_test.dart`, `clan_flow_test.dart`, `onboarding_flow_test.dart`, `identity_profile_sync_test.dart` (truyền `MemoryInviteRedeemClient` với cùng `MemoryRemoteStore`; **giữ `InviteRedeemClient?` là tham số tuỳ chọn có fallback dùng `RemoteStore` khi null** để các file test khác như `sign_in_flow_test.dart`, `cloud_members_test.dart`, `clan_resume_test.dart`, `clan_permissions_test.dart`, `auth_session_test.dart`, `offline_start_test.dart`, `sample_isolation_test.dart`, `account_profile_e2e_test.dart`, `account_profile_screenshots_test.dart` không bị gãy chữ ký).

**Interfaces:**
- Produces trong `firebase/functions/src/invites.ts` (đều `onCall({ region: 'asia-southeast1' }, ...)` và kiểm `users/{uid}` ngay trong transaction để **từ chối `failed-precondition` nếu user đang thuộc nhà/họ khác còn thành viên bên đó**):
  - `redeemFamilyInvite({ code, personId, displayName }) -> { status: 'joined' | 'notFound' | 'expired' | 'used' | 'alreadyMember', familyId?, familyName?, memberCount?, personId?, level?, memberName? }`
  - `redeemClanInvite({ code, personId, displayName }) -> { status: 'joined' | 'notFound' | 'expired' | 'used' | 'alreadyMember', clanId?, clanName?, personId?, level?, duties?, branchKey?, memberName?, targetPersonId? }`
  - `redeemSeniorInvite({ code }) -> { status: 'joined' | 'notFound' | 'expired' | 'used' | 'notSeniorInvite', customToken?, seniorUid?, familyId?, familyName?, personId?, memberName? }` (cấp Custom Token theo Lựa chọn A đã chốt).
- Produces trong `mobile/lib/core/cloud/invite_redeem_client.dart`:
  - `abstract class InviteRedeemClient` với 3 hàm:
    - `Future<FamilyInviteRedeemResponse> redeemFamilyInvite({required AuthUser user, required String code, required String fallbackPersonId, required String displayName})`
    - `Future<ClanInviteRedeemResponse> redeemClanInvite({required AuthUser user, required String code, required String fallbackPersonId, required String displayName})`
    - `Future<SeniorInviteRedeemResponse> redeemSeniorInvite({required String code})`
  - `CloudFunctionsInviteClient implements InviteRedeemClient` (gọi `FirebaseFunctions.instanceFor(region: 'asia-southeast1')`; bắt `FirebaseFunctionsException` và lỗi mạng/timeout để ánh xạ rõ ràng các mã `unimplemented`/`not-found` khi chưa deploy callable, `unavailable`/`deadline-exceeded` khi mất mạng, và lỗi server khác thành `InviteCallFailureException` với thông báo tiếng Việt dễ hiểu — không nuốt lỗi, không để treo spinner, không bao giờ chuyển sang tạo nhà/họ ngầm).
  - `MemoryInviteRedeemClient implements InviteRedeemClient` (chạy cùng logic transaction trên `RemoteStore` để unit/widget test Flutter không phụ thuộc mạng hay Cloud Functions thật).
- Produces trong `mobile/lib/core/cloud/cloud_family_service.dart`:
  - `createInviteCode({Duration ttl = const Duration(days: 7), int maxUses = 10, String presetLevel = 'member', String? targetPersonId, String? targetName})` (sinh mã ngẫu nhiên 6 ký tự và ghi thẳng `UpsertOp` không gọi `_remote.getDoc` trước; `allow create` tự chặn ghi đè khi `allow update: if false`, thử lại tối đa vài lần nếu `apply` gặp từ chối do trùng hi hữu).

- [ ] **Step 1:** Viết test hỏng:
  - `firebase/functions/tests/invites.test.ts` (chạy với Firestore Emulator):
    - `test('redeemFamilyInvite vào nhà hợp lệ tăng uses lên 1, ghi members/{uid} và users/{uid}.familyId')`
    - `test('redeemFamilyInvite trả về notFound, expired, used, alreadyMember và từ chối nếu user đang ở nhà khác')`
    - `test('redeemClanInvite áp đúng presetLevel member hoặc viewer, giữ branchKey rỗng và targetPersonId, từ chối nếu đang ở họ khác')`
    - `test('hai người dùng đồng thời mã còn 1 lượt cuối: chỉ 1 người vào được, người thứ 2 nhận used')`
    - `test('redeemSeniorInvite chỉ chấp nhận mã presetLevel == senior, cấp level senior và không tăng uses khi nhập nhầm mã thường')`
  - Cập nhật `firebase/tests/rules.test.ts` & `firebase/tests/clan_rules.test.ts` (bao gồm các ca ở `Con trỏ users/{uid}` dòng `1733`, `1798`): test xác nhận client KHÔNG thể `get`/`update` `invites/{code}` hay `clanInvites/{code}`, KHÔNG thể tự tạo `members/{uid}` bằng mã mời nếu đi vòng qua callable, nhưng admin VẪN tạo trực tiếp được `invites/{code}` / `clanInvites/{code}` qua `create` mà không cần quyền `get`.
  - Test Dart kiểm tra `CloudFamilyService.joinWithCodeDetails` & `CloudClanService.joinClanWithCode` gọi qua `InviteRedeemClient`, và `createInviteCode` / `createClanInvite` thành công ngay cả khi `RemoteStore.getDoc` trên `invites`/`clanInvites` ném `RemotePermissionException`.
  - Test Dart (unit + widget test luồng nhập mã mời vào nhà/họ) cho lỗi hàm callable: khi callable trả lỗi nội bộ, báo chưa deploy (`unimplemented`/`not-found`), hoặc mất mạng/timeout (`unavailable`/`deadline-exceeded`), màn hình nhập mã hết trạng thái loading ngay (không treo), hiện thông báo lỗi tiếng Việt dễ hiểu, và `cloudFamilyId`/`cloudClanId`/`onboardingCompleted` giữ nguyên không tạo nhà/họ ngầm.
- [ ] **Step 2:** Chạy `cd firebase/functions && npm test` và `cd firebase && npm test`. Mong đợi FAIL.
- [ ] **Step 3:** Cài `cloud_functions` trong `mobile/pubspec.yaml`, viết `firebase/functions/src/invites.ts`, đơn giản hoá `firebase/firestore.rules`, viết `invite_redeem_client.dart`, cập nhật `CloudFamilyService` (`createInviteCode` bỏ `_remote.getDoc` dòng `233`), `CloudClanService` (`createClanInvite` bỏ `_remote.getDoc` dòng `266`, giữ nguyên logic `_findMatchedPersonId` + `submitClanClaimRequest` sau khi `redeemClanInvite` trả `joined`), `cloud_scope.dart`, `main.dart`, các màn nhập mã mời (`onboarding_screen.dart`, `account_identity_sheets.dart`, `settings_screen.dart` bắt lỗi callable dừng loading không tạo nhà/họ ngầm) và các constructor trong test.
- [ ] **Step 4:** Chạy `cd firebase/functions && npm run build && npm test`, `cd firebase && npm test`, `cd mobile && flutter analyze lib && flutter test`. Mong đợi PASS hết.
- [ ] **Step 5:** Commit `Thông báo đẩy: chuyển kiểm tra mã mời sang hàm callable và gọn luật Firestore`.

---

### Task 4: Mở lại mã mời cấp `senior` và luồng `"Máy của ông bà"`

**Files:**
- Modify:
  - `mobile/lib/core/auth/auth_service.dart` (thêm `Future<AuthUser> signInWithCustomToken(String token)` theo Lựa chọn A đã chốt; triển khai cả trong `FakeAuthService`)
  - `mobile/lib/core/auth/firebase_auth_service.dart`
  - `mobile/lib/core/cloud/cloud_family_service.dart` (thêm `joinAsSeniorWithCode(AuthService auth, String code) -> Future<JoinOutcome>`, bật `isSeniorMode`, `launchInSeniorMode`, gắn `personId` được chọn hoặc mới, `cloudLevel: 'senior'`)
  - `mobile/lib/core/state/app_state.dart` (chắc chắn `enterSeniorFromCloudInvite` hoặc `bindCloudIdentity` đặt đúng `cloudLevel = 'senior'`, `_isSeniorMode = true`, `launchInSeniorMode = true`, nối `myPersonId` nếu admin đã gán `targetPersonId`, và hoàn tất onboarding không tạo sổ ngầm)
  - `mobile/lib/features/settings/presentation/account_sync_section.dart` (thêm lựa chọn tạo mã mời `"Thành viên"` hoặc `"Máy của ông bà"` kèm chọn hồ sơ ông/bà nếu có trong nhà)
  - `mobile/lib/features/settings/presentation/settings_screen.dart` (cập nhật nút `"Ghép máy Ông/Bà"` dòng `1232`: chỉ hiển thị khi `_editingSpace == AppSpace.family`, ẩn khi đang ở `AppSpace.clan`; khi `state.isCloudBound`, tạo mã mời cloud cấp `senior` thay vì chỉ tạo mã nội bộ `SR-XXXX`)
  - `mobile/lib/features/onboarding/presentation/onboarding_screen.dart` (mở lại thẻ `"Máy của ông bà"` trong `_cloudChoices` khi có Firebase; bản không Firebase vẫn ẩn cả `"Tôi có mã mời"` và `"Máy của ông bà"`; chạm `"Máy của ông bà"` mở ô nhập mã/quét QR và gọi `cloud.family.joinAsSeniorWithCode`)
  - `mobile/lib/features/onboarding/presentation/account_identity_sheets.dart` (nối nhánh `"Máy của ông bà"` sang `joinAsSeniorWithCode` khi ở chế độ cloud)
- Test:
  - `mobile/test/sync/senior_invite_flow_test.dart` (Create)
  - `mobile/test/sync/onboarding_flow_test.dart` (`:114`), `mobile/test/sync/sign_in_flow_test.dart` (`:143`), `mobile/test/account_profile_screenshots_test.dart` (`:216-237`) (Modify — cập nhật các assertion ở chế độ Firebase từ ẩn `"Máy của ông bà"` / 4 lựa chọn sang hiện đúng thẻ `"Máy của ông bà"` / 5 lựa chọn; giữ nguyên assert ẩn ở chế độ không có Firebase)

**Interfaces:**
- Produces:
  - `AuthService.signInWithCustomToken(String token)`
  - `CloudFamilyService.joinAsSeniorWithCode(AuthService auth, String code) -> Future<JoinOutcome>`

- [ ] **Step 1:** Viết test hỏng trong `mobile/test/sync/senior_invite_flow_test.dart` và cập nhật `onboarding_flow_test.dart`:
  - `test('màn chào bản có Firebase hiện 5 lựa chọn gồm Máy của ông bà; bản không Firebase vẫn chỉ có 2 lựa chọn')`
  - `test('admin tạo mã mời Máy của ông bà có gắn targetPersonId -> máy ông bà nhập mã vào thẳng chế độ Người cao tuổi')`
  - `test('máy ông bà đồng bộ được thuốc và tin nhắn về nhưng không ghi được chi tiêu lên families')`
  - `test('nhập nhầm mã member thường ở màn Máy của ông bà báo lỗi rõ ràng, không tạo tài khoản rỗng')`
  - `test('chế độ Người cao tuổi giữ mọi nút mới 1 dòng tại textScale 1.6 màn 390x844')`
- [ ] **Step 2:** Chạy `cd mobile && flutter test test/sync/senior_invite_flow_test.dart test/sync/onboarding_flow_test.dart`. Mong đợi FAIL.
- [ ] **Step 3:** Sửa `auth_service.dart`, `firebase_auth_service.dart`, `cloud_family_service.dart`, `app_state.dart`, `account_sync_section.dart`, `settings_screen.dart`, `onboarding_screen.dart`, `account_identity_sheets.dart`. Giữ văn phong tiếng Việt đơn giản, không emoji.
- [ ] **Step 4:** Chạy toàn bộ `cd mobile && flutter test && flutter analyze lib`. Mong đợi PASS hết và 0 cảnh báo mới.
- [ ] **Step 5:** Commit `Thông báo đẩy: thêm mã mời cấp senior và mở lại Máy của ông bà`.

---

### Task 5: Đăng ký FCM theo máy (`users/{uid}/devices/{deviceId}`), xin quyền đúng lúc và xoá token khi đăng xuất

**Files:**
- Create:
  - `mobile/lib/core/notifications/push_token_service.dart`
- Modify:
  - `mobile/pubspec.yaml` (thêm `firebase_messaging` tương thích `firebase_core: ^5.2.0`)
  - `mobile/android/app/src/main/AndroidManifest.xml` (thêm `<uses-permission android:name="android.permission.USE_FULL_SCREEN_INTENT"/>` và `<meta-data android:name="com.google.firebase.messaging.default_notification_channel_id" android:value="family_hub_reminders"/>`)
  - `mobile/lib/core/notifications/local_alarm_service.dart` (tách `Future<bool> requestNotificationPermission()` ra khỏi `initialize()`; trong `initialize()` tạo sẵn cả 3 kênh `'family_hub_emergency'`, `'family_hub_reminders'`, `'family_hub_messages'` bằng `createNotificationChannel`; thêm tham số `String? payload` vào `showInstantNotification` và callback `void Function(String? payload)? onNotificationTap` vào `initialize`)
  - `mobile/lib/core/cloud/cloud_scope.dart` (thêm `final PushTokenService? push;` vào `CloudServices`; trong `signOutAndClear()`, lấy `uid = family.currentUidOrNull` hoặc `auth.currentUser?.uid`, gọi `await push?.unregisterCurrentDevice(uid)` **TRƯỚC** `clan?.signOutAndClearClan()` và `family.signOutAndClear()`)
  - `mobile/lib/core/state/app_state.dart` (thêm lời nhắc xin quyền đúng lúc khi người dùng đặt nhắc thuốc/nhắc giờ lần đầu nếu chưa có quyền, tuyệt đối KHÔNG xin trong `loadFromStorage()`)
  - `mobile/lib/features/onboarding/presentation/onboarding_screen.dart` (hỏi xin quyền thông báo bằng một bước giải thích nhẹ hoặc ngay sau khi vào nhà/họ thành công)
  - `mobile/lib/features/settings/presentation/settings_screen.dart` (hỏi xin quyền nếu người dùng bật công tắc thông báo mà máy chưa cấp quyền)
  - `mobile/lib/main.dart` (khởi tạo `PushTokenService` với đúng `deviceId` từ `buildCloudServicesWith`, tự đồng bộ token khi đã cấp quyền & đã gắn cloud & không ở `isExploreMode`, lắng nghe `onTokenRefresh`)
- Test:
  - `mobile/test/sync/push_token_service_test.dart` (Create)

**Interfaces:**
- Produces trong `mobile/lib/core/notifications/push_token_service.dart`:
  - `class DeviceNotificationPrefs` (`fromAppSettings(AppSettings s)`, `toMap()`)
  - `abstract class PushMessagingAdapter` (`getToken()`, `requestPermission()`, `hasPermission()`, `Stream<String> get onTokenRefresh`, `Stream<Map<String, dynamic>> get onForegroundMessage`, `Stream<Map<String, dynamic>> get onMessageOpenedApp`, `Future<Map<String, dynamic>?> getInitialMessage()`)
  - `class PushTokenService`:
    - `Future<bool> requestPermissionAndRegister({required String uid, required AppSettings settings})`
    - `Future<void> syncIfPermitted({required String? uid, required AppSettings settings})`
    - `Future<void> unregisterCurrentDevice(String? uid)`
    - `Future<void> dispose()`

- [ ] **Step 1:** Viết test hỏng trong `mobile/test/sync/push_token_service_test.dart`:
  - `test('mở app mới hoặc loadFromStorage KHÔNG tự gọi requestPermission')`
  - `test('sau khi vào nhà và đồng ý quyền, lưu đúng users/{uid}/devices/{deviceId} với cùng deviceId của SyncEngine')`
  - `test('bản Dùng thử isExploreMode không bao giờ đăng ký hay ghi token lên Firestore')`
  - `test('onTokenRefresh tự cập nhật fcmToken mới lên users/{uid}/devices/{deviceId}')`
  - `test('signOutAndClear xoá doc users/{uid}/devices/{deviceId} TRƯỚC khi đăng xuất Auth và xoá dữ liệu máy')`
- [ ] **Step 2:** Chạy `cd mobile && flutter test test/sync/push_token_service_test.dart`. Mong đợi FAIL.
- [ ] **Step 3:** Thêm `firebase_messaging` vào `mobile/pubspec.yaml`, cập nhật `AndroidManifest.xml`, sửa `local_alarm_service.dart`, viết `push_token_service.dart`, nối vào `cloud_scope.dart`, `main.dart`, `onboarding_screen.dart`, `settings_screen.dart` và `app_state.dart`.
- [ ] **Step 4:** Chạy toàn bộ `cd mobile && flutter test && flutter analyze lib`. Mong đợi PASS hết và 0 cảnh báo mới.
- [ ] **Step 5:** Commit `Thông báo đẩy: đăng ký FCM theo máy, xin quyền đúng lúc và xoá khi đăng xuất`.

---

### Task 6: Cảnh báo SOS tức thì qua Firestore, Cloud Function `onSosAlertCreated` và màn nhận SOS

**Files:**
- Create:
  - `mobile/lib/core/cloud/sos_alert_service.dart`
  - `mobile/lib/features/senior/presentation/incoming_sos_alert_screen.dart`
  - `firebase/functions/src/fcm.ts`
  - `firebase/functions/src/sos.ts`
  - `firebase/functions/tests/sos.test.ts`
  - `mobile/test/sync/sos_push_test.dart`
- Modify:
  - `mobile/lib/features/senior/presentation/sos_screen.dart` (`_callFirst()` dòng 98-113: khi `!widget.isTest`, gọi unawaited gửi cảnh báo qua `cloud?.sosAlerts?.sendSosAlert(...)` ngay lập tức để không làm chậm cuộc gọi điện)
  - `mobile/lib/core/cloud/cloud_scope.dart` (`CloudServices` thêm `SosAlertService? sosAlerts`)
  - `mobile/lib/main.dart`
  - `firebase/functions/src/index.ts`

**Interfaces:**
- Produces trong `firebase/functions/src/fcm.ts`:
  - `shouldSuppressByQuietHours(device: DeviceDoc, nowVnMinutes: number): boolean` (bỏ qua nếu `device.quietHoursEnabled == true` và `nowVnMinutes` nằm trong `[quietStart, quietEnd]`; xử lý đúng khoảng vắt qua nửa đêm như `22:00–06:30`)
  - `sendPushToUids(db, messaging, params: { uids, title, body, channelId, data, categoryKey?, isEmergency? })` — dọn sạch token khi FCM trả `messaging/registration-token-not-registered` hoặc `messaging/invalid-registration-token`
- Produces trong `firebase/functions/src/sos.ts`:
  - `onSosAlertCreated` (`onDocumentCreated({ document: 'families/{fid}/sosAlerts/{alertId}', region: 'asia-southeast1' })`)
- Produces trong `mobile/lib/core/cloud/sos_alert_service.dart`:
  - `class IncomingSosAlert` (`id`, `familyId`, `senderUid`, `senderPersonId`, `senderName`, `atIso`, `lat`, `lng`, `accuracyM`, `locationIsOld`, `batteryPercent`, `homeAddress`, `calledName`, `calledPhone`, `fromJson`, `toJson`)
  - `class SosAlertService` (`sendSosAlert(...)`, `fetchAlert(String familyId, String alertId)`)
- Produces trong `mobile/lib/features/senior/presentation/incoming_sos_alert_screen.dart`:
  - `class IncomingSosAlertScreen extends StatelessWidget` (nền đỏ cảnh báo rõ ràng, hiện tên người bấm, giờ, pin, vị trí GPS kèm nút mở Google Maps và nút gọi điện 1 chạm, 0 emoji, nút 1 dòng ở chế độ Người cao tuổi)

- [ ] **Step 1:** Viết test hỏng:
  - `firebase/functions/tests/sos.test.ts`:
    - `test('onSosAlertCreated gửi thông báo kênh family_hub_emergency tới mọi thành viên trong nhà trừ senderUid')`
    - `test('bỏ qua giờ yên tĩnh và mọi công tắc tắt thông báo khi gửi SOS')`
    - `test('tự động xoá fcmToken khi FCM báo registration-token-not-registered')`
    - `test('tiêu đề và nội dung SOS tiếng Việt đơn giản, không chứa emoji')`
  - `mobile/test/sync/sos_push_test.dart`:
    - `test('SosScreen._callFirst gửi ngay bản ghi vào families/{fid}/sosAlerts trước khi đóng màn hình')`
    - `test('thử SOS (isTest: true) và Dùng thử (isExploreMode: true) KHÔNG ghi sosAlerts lên server')`
    - `test('IncomingSosAlertScreen hiển thị đủ thông tin người bấm, pin, vị trí và nút gọi lại; đạt textScale 1.6')`
- [ ] **Step 2:** Chạy `cd firebase/functions && npm test` và `cd mobile && flutter test test/sync/sos_push_test.dart`. Mong đợi FAIL.
- [ ] **Step 3:** Viết `fcm.ts`, `sos.ts`, `sos_alert_service.dart`, `incoming_sos_alert_screen.dart`, cập nhật `sos_screen.dart`, `cloud_scope.dart`, `main.dart`, `index.ts`.
- [ ] **Step 4:** Chạy `cd firebase/functions && npm run build && npm test` và `cd mobile && flutter test && flutter analyze lib`. Mong đợi PASS hết.
- [ ] **Step 5:** Commit `Thông báo đẩy: cảnh báo SOS tức thì và màn nhận SOS`.

---

### Task 7: Cloud Functions gửi thông báo sự kiện (tin nhắn, lời mời, việc được giao, người mới vào)

**Files:**
- Create:
  - `firebase/functions/src/events.ts`
  - `firebase/functions/tests/events.test.ts`
- Modify:
  - `firebase/functions/src/index.ts`

**Interfaces:**
- Produces trong `firebase/functions/src/events.ts` (đều ở `region: 'asia-southeast1'`):
  - `onFamilyMessageCreated` (`onDocumentCreated('families/{fid}/familyMessages/{msgId}')`): bỏ qua nếu `linkedEventId` có giá trị; loại bỏ người gửi qua `senderPersonId -> uid`; gán `targetId = msg.channel` (`'familyChat'` hoặc `'seniorMailbox'`); kiểm tra `notifyMessages` và `quietHours`.
  - `onDirectMessageCreated` (`onDocumentCreated('families/{fid}/directMessages/{msgId}')`): CHỈ tìm `uid` tương ứng với các `personId` trong `participantIds` khác `senderPersonId`; nếu `device.showDmPreviewOnLockScreen == true` thì gửi đoạn xem trước ngắn (không quá 80 ký tự), ngược lại CHỈ gửi `"Tin nhắn mới từ <senderName>"`.
  - `onClanMessageCreated` (`onDocumentCreated('clans/{cid}/familyMessages/{msgId}')`): chỉ gửi cho kênh `'clanBroadcast'` khi `linkedEventId == null`, trừ người gửi.
  - `onEventInvitationCreated` (`onDocumentCreated('families/{fid}/eventInvitations/{invId}')` và `onDocumentCreated('clans/{cid}/eventInvitations/{invId}')`): gửi tới các `uid` tương ứng `inviteeIds` (trừ `hostPersonId`), tôn trọng `notifyInvitations` và `quietHours`.
  - `onTaskWritten` (`onDocumentWritten('families/{fid}/tasks/{taskId}')` và `onDocumentWritten('clans/{cid}/tasks/{taskId}')`): so sánh `after.assigneeIds` trừ `before?.assigneeIds ?? []`; bỏ qua nếu `after == null` hoặc `after.completed == true` hoặc danh sách người mới được giao rỗng; khi tạo mới loại `createdById`; gửi với `type: 'task'`, tôn trọng `notifyTasks` và `quietHours`.
  - `onFamilyMemberJoined` (`onDocumentCreated('families/{fid}/members/{uid}')`) và `onClanMemberJoined` (`onDocumentCreated('clans/{cid}/members/{uid}')`): chỉ gửi khi `inviteCode` là chuỗi khác rỗng (không bắn khi người sáng lập tạo nhà/họ); gửi cho các thành viên khác trừ `uid` mới vào, tôn trọng `notifyMemberJoined` và `quietHours`.

- [ ] **Step 1:** Viết test hỏng trong `firebase/functions/tests/events.test.ts`:
  - `test('onFamilyMessageCreated bỏ qua tin tạo tự động kèm linkedEventId, đặt đúng targetId (familyChat/seniorMailbox) và không gửi lại cho chính người gửi')`
  - `test('onDirectMessageCreated CHỈ gửi cho người nhận trong participantIds, người thứ 3 tuyệt đối không nhận, và mặc định ẩn nội dung trên màn khoá')`
  - `test('onClanMessageCreated chỉ gửi cho thành viên trong họ và bỏ qua khi tắt notifyMessages')`
  - `test('onEventInvitationCreated chỉ gửi cho người được mời trong inviteeIds trừ người mời')`
  - `test('onTaskWritten chỉ gửi cho người mới được thêm vào assigneeIds khi cập nhật và không gửi khi việc đã xong')`
  - `test('onFamilyMemberJoined và onClanMemberJoined KHÔNG gửi khi người lập tạo mới không có inviteCode, chỉ gửi khi vào bằng mã')`
  - `test('mọi thông báo thường bị tạm hoãn trong giờ yên tĩnh và toàn bộ chuỗi không chứa emoji')`
- [ ] **Step 2:** Chạy `cd firebase/functions && npm test`. Mong đợi FAIL.
- [ ] **Step 3:** Viết `firebase/functions/src/events.ts` và export trong `src/index.ts`.
- [ ] **Step 4:** Chạy `cd firebase/functions && npm run build && npm test`. Mong đợi PASS hết.
- [ ] **Step 5:** Commit `Thông báo đẩy: hàm Cloud Functions cho tin nhắn, lời mời, việc và thành viên mới`.

---

### Task 8: Hàm lịch hằng ngày giờ Việt Nam (`sendDailyReminders`) & nhắc hạn giấy tờ Két cục bộ không trùng lặp

**Files:**
- Create:
  - `firebase/functions/src/daily_reminders.ts`
  - `firebase/functions/tests/daily_reminders.test.ts`
  - `mobile/test/sync/vault_local_alarm_test.dart`
- Modify:
  - `firebase/functions/src/index.ts`
  - `mobile/lib/core/state/app_state.dart` (thêm `_vaultAlarmId(String docId, int daysBefore)` dùng dải **`1,200,000,000 + ((docId.hashCode ^ daysBefore) & 0x0FFFFFFF)`** tách hẳn khỏi `_taskAlarmId` `700M..968M` và `_eventAlarmId` `800M..1,068M`; viết `_scheduleVaultDocReminders(VaultDocument doc)` / `_cancelVaultDocReminders(String docId)`, nối vào `addVaultDocument`, `updateVaultDocument`, `removeVaultDocument`, `_reconcileAlarms` cho khoá `'vaultDocs'`, và huỷ sạch chuông Két trong `clearAllAccountData()`; chỉ đặt khi `!_isExploreMode && _appSettings.notifyBillsAndVehicles`; nhắc lúc `08:00` tại các mốc `docExpiryRemindDays = [90, 30, 0]`; nội dung trung tính không lộ tên hay số giấy tờ)

**Interfaces:**
- Produces trong `firebase/functions/src/daily_reminders.ts`:
  - `runDailyRemindersForDate(db, messaging, now?: Date) -> Promise<{ sent: number; skippedDuplicates: number }>` (đọc `doc.data()?.value?.anniversaryRemindDaysBefore` từ `clans/{cid}/spaceSettings/value` do `SyncEngine` bọc `singleDoc` dưới khoá `'value'`)
  - `sendDailyReminders = onSchedule({ schedule: '30 7 * * *', timeZone: 'Asia/Ho_Chi_Minh', region: 'asia-southeast1' }, ...)` (hoặc theo lựa chọn giờ chốt ở Mục 3)

- [ ] **Step 1:** Viết test hỏng:
  - `firebase/functions/tests/daily_reminders.test.ts`:
    - `test('nhắc ngày giỗ trong clans/{cid}/clanPersons theo đúng value.anniversaryRemindDaysBefore ở spaceSettings/value và đúng ngày giỗ')`
    - `test('nhắc customEvents lặp âm lịch khi remindBefore == null và BỎ QUA khi remindBefore != null để không trùng máy')`
    - `test('nhắc hạn đăng kiểm, bảo hiểm, phí đường bộ của vehicles đúng mốc 30, 7 và 1 ngày (theo định dạng dd/mm/yyyy)')`
    - `test('không bao giờ đọc medicineDoses, tasks hoặc vaultDocs trong bộ nhắc hằng ngày')`
    - `test('chạy lại runDailyRemindersForDate lần thứ hai trong cùng ngày không gửi trùng nhờ sentReminders')`
    - `test('bỏ qua thiết bị đã tắt notifyAnniversary hoặc notifyBillsAndVehicles')`
  - `mobile/test/sync/vault_local_alarm_test.dart`:
    - `test('thêm giấy tờ Két có hạn đặt đúng chuông cục bộ ở dải 1.2B tách khỏi task/event, tại mốc 90, 30 và 0 ngày với nội dung trung tính không lộ tên/số')`
    - `test('xoá hoặc hết hạn/tắt notifyBillsAndVehicles huỷ chuông Két cũ mà giữ nguyên chuông task/event')`
    - `test('bản Dùng thử isExploreMode không đặt chuông Két và đăng xuất huỷ sạch')`
- [ ] **Step 2:** Chạy `cd firebase/functions && npm test` và `cd mobile && flutter test test/sync/vault_local_alarm_test.dart`. Mong đợi FAIL.
- [ ] **Step 3:** Viết `firebase/functions/src/daily_reminders.ts`, export trong `src/index.ts`, và bổ sung nhắc hạn Két cục bộ trong `mobile/lib/core/state/app_state.dart`.
- [ ] **Step 4:** Chạy `cd firebase/functions && npm run build && npm test`, `cd mobile && flutter analyze lib && flutter test`. Mong đợi PASS hết.
- [ ] **Step 5:** Commit `Thông báo đẩy: nhắc giỗ, hạn xe hằng ngày và nhắc hạn Két cục bộ không trùng`.

---

### Task 9: Mở đúng màn hình khi bấm thông báo & Cài đặt bật/tắt từng loại thông báo (SOS luôn bật)

**Files:**
- Create:
  - `mobile/lib/core/notifications/notification_deep_link.dart`
  - `mobile/test/sync/notification_deep_link_test.dart`
- Modify:
  - `mobile/lib/core/state/settings_models.dart` (`AppSettings` thêm `notifyMessages`, `notifyTasks`, `notifyInvitations`, `notifyMemberJoined` mặc định `true`, và `showDmPreviewOnLockScreen` mặc định `false`, tương thích ngược `fromJson`)
  - `mobile/lib/core/state/app_state.dart` (cung cấp callback hoặc gọi `PushTokenService.syncIfPermitted` khi `updateAppSettings` thay đổi công tắc thông báo/giờ yên tĩnh)
  - `mobile/lib/features/settings/presentation/settings_screen.dart` (bổ sung công tắc từng loại trong `"Thông báo & Nhắc nhở"` kèm hàng `"Cảnh báo khẩn cấp (SOS)"` khoá cứng `"Luôn bật, không thể tắt"`, kiểm tra quyền OS khi bật, giữ nhãn 1 dòng ở chế độ Người cao tuổi, 0 emoji)
  - `mobile/lib/features/inbox/presentation/inbox_hub_screen.dart` (`_openNotification` dòng `464`: xử lý `case NotificationCategory.security:` mở hộp thoại hoặc chi tiết SOS gần nhất)
  - `mobile/lib/main.dart` (thêm `final GlobalKey<NavigatorState> _navKey` vào `MaterialApp`, nối `FirebaseMessaging.onMessage` hiện thông báo qua `LocalAlarmService` kèm `payload`, nối `onMessageOpenedApp`, xử lý `getInitialMessage()` bên trong `WidgetsBinding.instance.addPostFrameCallback` khi khung hình đầu tiên đã dựng xong, và nối callback `onNotificationTap` của `LocalAlarmService` sang `NotificationDeepLinkRouter.open`)

**Interfaces:**
- Produces trong `mobile/lib/core/notifications/notification_deep_link.dart`:
  - `class NotificationDeepLink` (`type`, `space`, `targetId`, `familyId`, `clanId`, `alertId`, `extras`, `factory NotificationDeepLink.fromPayloadMap(Map<String, dynamic> map)`, `String encodePayload()`, `static NotificationDeepLink? decodePayload(String? raw)`)
  - `class NotificationDeepLinkRouter`:
    - `static Future<void> open(BuildContext context, FamilyHubState state, CloudServices? cloud, NotificationDeepLink link)` — điều hướng chính xác:
      - `sos` -> tải `IncomingSosAlert` qua `fetchAlert` (nếu mất mạng hoặc lỗi tải thì dựng `IncomingSosAlert` fallback từ trường trong payload) và mở `IncomingSosAlertScreen`
      - `dm` / `message` -> `openConversation(context, link.targetId)` (hoặc `InboxHubScreen(initialTab: 1)`)
      - `invitation` -> `openInvitation(context, link.targetId)`
      - `task` -> `state.openNotebookModule('tasks', space: link.appSpace)`
      - `anniversary` -> `state.openCalendarWithIntent(focusDate: DateTime.now(), spaceFilter: link.appSpace)`
      - `vehicle` -> `openVehicle(context, link.targetId)` (hoặc `openNotebookModule('vehicles')`)
      - `vault` -> `state.openNotebookModule('vault', space: AppSpace.personal)`
      - `member` -> mở `SettingsScreen(initialTab: 2, initialSpace: link.appSpace)`

- [ ] **Step 1:** Viết test hỏng trong `mobile/test/sync/notification_deep_link_test.dart`:
  - `test('NotificationDeepLink.fromPayloadMap và encode/decode đọc đúng đủ 9 loại payload')`
  - `test('bấm thông báo sos (kể cả fallback mất mạng), dm, invitation, task, anniversary, vehicle, vault, member mở đúng màn và đúng không gian')`
  - `test('màn Cài đặt có đủ công tắc từng loại thông báo và dòng SOS không tắt được')`
  - `test('bật/tắt công tắc thông báo tự đồng bộ lại DeviceNotificationPrefs lên users/{uid}/devices/{deviceId}')`
  - `test('chế độ Người cao tuổi textScale 1.6 ở màn Cài đặt thông báo không tràn/xuống dòng')`
- [ ] **Step 2:** Chạy `cd mobile && flutter test test/sync/notification_deep_link_test.dart`. Mong đợi FAIL.
- [ ] **Step 3:** Cập nhật `settings_models.dart`, `app_state.dart`, `settings_screen.dart`, `inbox_hub_screen.dart`, viết `notification_deep_link.dart` và nối vào `main.dart`.
- [ ] **Step 4:** Chạy toàn bộ `cd mobile && flutter test && flutter analyze lib`. Mong đợi PASS hết và 0 cảnh báo mới.
- [ ] **Step 5:** Commit `Thông báo đẩy: mở đúng màn hình khi bấm và cài đặt từng loại thông báo`.

---

### Task 10: Kiểm tra tổng nhánh, vá một lượt, cập nhật tài liệu, merge `main` và build APK v8

**Files:**
- Modify: `docs/PROGRESS.md`, `README.md`, `docs/superpowers/BAN-GIAO-dong-bo.md`

- [ ] **Step 1:** Giao 1 agent kiểm tra độc lập bằng model mạnh nhất (`pro`) rà soát toàn bộ `git diff main..HEAD` (chú trọng: tin nhắn riêng không rò, SOS luôn gửi ngay và không tắt được, không gửi trùng với `LocalAlarmService`, mã mời `senior` an toàn, không đăng ký FCM khi Dùng thử, xoá token khi đăng xuất, 0 emoji).
- [ ] **Step 2:** Vá một lượt mọi lỗi cần sửa và giao agent kiểm tra xác nhận sạch.
- [ ] **Step 3:** Chạy đủ bộ xác minh cuối cùng:
  - `cd mobile && flutter test` (`All tests passed!`)
  - `cd mobile && flutter analyze lib` (0 cảnh báo mới)
  - `cd firebase && npm test` (toàn bộ rules test qua)
  - `cd firebase/functions && npm run build && npm test` (toàn bộ functions test qua)
- [ ] **Step 4:** Cập nhật `docs/PROGRESS.md`, `README.md` và `docs/superpowers/BAN-GIAO-dong-bo.md` với số liệu kiểm thử thật. Commit `Tài liệu: cập nhật tiến độ sau khi hoàn thành Phần 3 Thông báo đẩy`.
- [ ] **Step 5:** Merge fast-forward vào `main`, push cả `claude/thong-bao-day` và `main`, rồi build bản APK v8:
  `cd mobile && flutter build apk --release --split-per-abi --target-platform android-arm64 --obfuscate --split-debug-info=build/symbols`
  Kiểm tra tệp đầu ra `mobile/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`.

---

## Việc người dùng làm trên Firebase (sau khi xong Phần 3)

1. **Kiểm tra gói Blaze & đặt cảnh báo ngân sách:**
   - Mở Firebase Console → chọn dự án `gia-ky`.
   - Ở góc dưới thanh menu trái, bấm **Upgrade / Modify plan** → chọn gói **Blaze** (Pay as you go; Cloud Functions cần gói Blaze mới deploy được).
   - Mở liên kết sang **Google Cloud Console → Billing → Budgets & alerts** → tạo cảnh báo chi tiêu (ví dụ mốc `5 USD / 15 USD`) để tránh phát sinh bất ngờ.

2. **Bật Cloud Functions, Cloud Messaging và Custom Token:**
   - Trong Firebase Console (`gia-ky`), ở menu trái chọn **Build → Functions** → bấm **Get started** (nếu chưa bật API Cloud Functions / Cloud Build / Artifact Registry).
   - Ở menu trái chọn **Engage → Messaging** → kiểm tra **Firebase Cloud Messaging API (V1)** đã ở trạng thái bật.
   - Cho luồng **Custom Token (`"Máy của ông bà"`)**: mở Google Cloud Console → **APIs & Services → Enable APIs** bật **IAM Service Account Credentials API (`iamcredentials.googleapis.com`)**, rồi vào **IAM & Admin → IAM** kiểm tra tài khoản dịch vụ runtime của Cloud Functions / Compute Engine của `gia-ky` (`...-compute@developer.gserviceaccount.com` và `...@appspot.gserviceaccount.com`) có vai trò **Service Account Token Creator**.

3. **Đưa Cloud Functions, luật Firestore mới và chỉ mục lên máy chủ (BẮT BUỘC làm CÙNG LÚC với cài APK v8 mới):**
   - **QUAN TRỌNG:** Do việc nhận mã mời chuyển sang hàm callable và luật cũ trên `invites`/`clanInvites` bị khoá, **phải deploy `functions` và `firestore:rules` mới CÙNG LÚC với cài APK v8 mới; APK cũ sẽ không vào nhà/họ bằng mã mời được nữa.**
   ```bash
   cd firebase/functions && npm ci && npm run build
   cd .. && npx firebase login
   npx firebase deploy --only functions,firestore:rules,firestore:indexes --project gia-ky
   ```

4. **Thử thực tế trên điện thoại sau khi deploy:**
   - **Máy A & B cùng một nhà**, **Máy C** ở nhà đó (cài APK v8 mới):
     1. Bật chế độ ngủ màn hình trên Máy B, bấm **SOS** trên Máy A (không dùng chế độ Thử) → Máy B chuông báo ngay kèm tên và nút bản đồ/gọi lại.
     2. A nhắn riêng cho B → B nhận thông báo không lộ nội dung trên màn khoá; kiểm tra trên Máy C hoàn toàn không nhận thông báo và không thấy tin nhắn riêng đó.
     3. A tạo lời mời dự giỗ và giao một việc mới cho B → B nhận đúng thông báo và bấm vào mở thẳng màn Lời mời / Việc; xác nhận B không nhận thêm thông báo lặp từ máy.
     4. A vào **Cài đặt → Gia đình → Tạo mã mời → Máy của ông bà** → Máy C (chưa đăng nhập) chọn **Máy của ông bà**, nhập mã → vào thẳng chế độ Người cao tuổi và đồng bộ được thuốc/hộp thư.
     5. B tắt công tắc thông báo tin nhắn trong Cài đặt → A nhắn tin B không kêu nữa, nhưng A bấm SOS thì B vẫn kêu.
     6. B bấm **Đăng xuất** → A nhắn tin hay thử mời, máy B cũ không còn nhận thông báo đẩy.
