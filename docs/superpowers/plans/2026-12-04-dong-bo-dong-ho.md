# Đồng bộ Firebase, phần 2: Dòng họ — Kế hoạch triển khai

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Mục tiêu:** Người trong cùng một họ dùng chung gia phả, quỹ họ, khuyến học, lời mời và tin của họ trên nhiều điện thoại. Mất mạng vẫn dùng được. Hai người sửa hai cụ khác nhau thì không đè nhau. Tiền quỹ không bao giờ lệch.

**Cách làm:**
- Giữ nguyên kiến trúc phần 1 và phần 1.5: `FamilyHubState` + `SyncEngine` so bản đã gửi (shadow) với bản mới, `RemoteStore`.
- `SyncEngine` được tổng quát để chạy cho một "không gian" (`SyncSpaceConfig`). Chạy tối đa hai bản độc lập cùng lúc: một cho nhà (`families/{fid}`) như cũ, một cho họ (`clans/{cid}`).
- Gia phả không còn là một khối JSON. Trên server mỗi người là một document (`clanPersons`), mỗi quan hệ là một document (`clanEdges`), lịch sử sửa là `treeEdits`. `childrenIds` không gửi lên, máy tự tính lại từ `parentId`.
- Sổ quỹ chỉ thêm, không xoá. Sửa duy nhất được phép là thủ quỹ xác nhận khoản đang chờ. Tổng tiền luôn tính lại từ các khoản.
- Danh tính người dùng lấy từ nguồn chuẩn `FamilyHubState.myPersonId` (đã có từ nhánh Tài khoản & Hồ sơ), tên hiển thị lấy từ `userProfile.fullName` trước (rồi mới tới `displayName`/email) và đồng bộ tự đổi tên qua `clans/{cid}/members/{uid}.name` giống cơ chế nhà.
- Quyền trên server đọc từ `clans/{cid}/members/{uid}`: cấp (`admin`/`manager`/`member`/`viewer`), nhiệm vụ (`duties`) và chi (`branchKey`). Luật Firestore và bộ lọc trên máy dùng cùng một bảng.
- Rời nhà (`leaveFamily`) và rời họ (`leaveClan`) cô lập hoàn toàn lẫn nhau (trên máy lẫn trường `familyId`/`clanId` trong `users/{uid}`). Đăng xuất (`signOutAndClear`) xoá sạch toàn bộ tài khoản trên máy (`clearAllAccountData`).

**Công nghệ:** Flutter, `cloud_firestore`, `flutter_test`, `MemoryRemoteStore`. Luật test bằng Firebase Emulator và `@firebase/rules-unit-testing` (như phần 1).

**Spec:** "Các phần sau / Phần 2" trong `docs/superpowers/plans/2026-12-04-dong-bo-firebase.md`, cùng DEC-002 (cấp quyền và nhiệm vụ), DEC-003 (vào họ chỉ bằng mã), DEC-006 (riêng tư), DEC-007 (gia phả không âm thầm mất dữ liệu), DEC-008 (sổ quỹ không xoá) trong `docs/plans/product_decisions_log.md`.

## Đã chốt

1. **Ai được cấp mã vào họ, và vào bằng mã có cần duyệt thêm không?**
   Đã chốt: Quản trị viên số và Biên tập viên chi tạo mã mời. Có mã hợp lệ là vào luôn với cấp "Thành viên họ" (hoặc "Chỉ xem" nếu mã đặt sẵn như vậy), không chờ duyệt. Quản trị hạ cấp hoặc xoá được sau đó.
2. **Người trong nhà có tự động vào họ khi một người trong nhà vào họ không?**
   Đã chốt: Không. Mỗi người tự nhập mã. Mã của họ dùng được nhiều lần (mặc định 30 lượt, 14 ngày).
3. **Phần nào của cây trên máy được gửi lên họ?**
   Đã chốt: Chỉ gửi lên phía của họ đó. Họ nội gửi bên nội (`PATERNAL`), bản thân (`SELF`) và vợ/chồng (`SPOUSE`), giữ bên ngoại (`MATERNAL`) trên máy. Nếu họ đang dùng là họ ngoại (`spaceSettings.clan.clanSide == 'ngoai'`) thì đảo lại: gửi `MATERNAL`, `SELF`, giữ `PATERNAL` trên máy.

## Global Constraints

- **Điều kiện trước:** Phần 1.5 **và** nhánh Tài khoản, Hồ sơ & Tách dữ liệu mẫu (`a7c71a3`) đã gộp vào `main`. Phần 2 dùng lại toàn bộ nền tảng sẵn có: `upsertOnly`, `familySubKey` (sẽ tổng quát thành `spaceSubKey`), cách nghe `members` + `CloudMemberInfo`, kho `family_hub_sync.db`, nguồn chuẩn `myPersonId`, kho dùng thử tách riêng `family_hub_demo` (`isExploreMode`), `GenealogyState()` mặc định rỗng, `linkMyGenealogyMember` chỉ nối mã, và `clearAllAccountData()`.
- App phải chạy đủ khi không có Firebase, khi mất mạng, khi chưa vào họ nào. Toàn bộ test cũ phải qua.
- Không bao giờ gửi lên `clans/...`:
  - dữ liệu Cá nhân, Két, `sosLog`, `appSettings`, `authAccount`;
  - dữ liệu chỉ của nhà (mọi bản ghi phạm vi `family`);
  - `mergeSnapshots`, `genealogy.egoMemberId`;
  - dữ liệu dùng thử (`isExploreMode`, lưu riêng trong `family_hub_demo` kèm cây mẫu `GenealogyState.sample()`).
- Không bao giờ gửi dữ liệu họ vào `families/...`:
  - 5 khoá `fundAccount`, `fundCampaigns`, `fundEntries`, `scholarshipRounds`, `scholarshipSubmissions` đã chuyển sang `SyncScope.clan` và `retiredFromFamily` từ phần 1.5;
  - `scholarshipAwards` (`ScholarshipAward` đã có sẵn `spaceOwner = AppSpace.clan`, nhưng `sync_routes.dart` vẫn đang để `defaultScope: _f`) được chuyển sang `SyncScope.clan` + thêm vào `retiredFromFamily` ở Task 1 để nhà không còn lắng nghe/tải và không bao giờ sinh `DeleteOp` khi nâng cấp;
  - `treeChanges` (`TreeChangeRequest`, không có `spaceOwner`, hiện là `SyncScope.localOnly` dạng `singleDoc`) được chuyển sang `SyncScope.clan` dạng `list` ở Task 1.
- Đường dẫn: `clans/{clanId}/{collection}/{docId}`. Mã họ có dạng `c_` + 20 ký tự. Shadow lưu ở `sync_shadow_{clanId}` và tên đồng bộ gần nhất ở `sync_member_name_{clanId}` trong `family_hub_sync.db`.
- Cô lập rời không gian và đăng xuất:
  - Rời nhà chỉ dọn dữ liệu nhà và xoá `familyId` trên `users/{uid}` (giữ `clanId`, dữ liệu họ, `cloudUid` nếu đang gắn họ);
  - Rời họ chỉ dọn dữ liệu họ và xoá `clanId` trên `users/{uid}` (giữ `familyId`, dữ liệu nhà, `cloudUid` nếu đang gắn nhà);
  - Đăng xuất (`signOutAndClear`) gọi từ bất kỳ màn nào đều dừng cả hai bộ đồng bộ, xoá shadow/`sync_member_name_*` của cả nhà lẫn họ, gọi `clearAllAccountData()` xoá sạch mọi dữ liệu tài khoản trên máy và đăng xuất Firebase/Google.
- Mỗi lần đọc trong luật (`get`) đều tốn tiền. Mỗi luật ghi chỉ được đọc thêm tối đa 2 document.
- Chữ trên giao diện: tiếng Việt đơn giản, không emoji, nút xoá/rời viền đỏ (`hubDangerOutlinedStyle`), chữ chế độ người cao tuổi không xuống dòng (`maxLines: 1, softWrap: false`), không điền sẵn giá trị giả.
- Không chạy `dart format` trên file cũ. `flutter analyze lib` không thêm cảnh báo mới. Chỉ commit khi `flutter test` báo `All tests passed!` (và `cd firebase && npm test` qua khi sửa luật).
- Commit tiếng Việt theo thông điệp từng task, không thêm dòng `Claude-Session`.

## Review Focus

1. **Hai người sửa hai người khác nhau trên cây:** cả hai thay đổi đều còn. **Hai người cùng thêm con cho một cụ:** cụ có đủ cả hai con, vì `childrenIds` được tính lại chứ không gửi lên. Việc ghép cây từ xa luôn giữ nguyên `egoMemberId` ("Tôi trên cây gia phả") và không ghi đè hồ sơ người được nối. Test ở Task 2 và Task 5.
2. **Tiền quỹ:** hai thủ quỹ cùng ghi, cùng xác nhận, cùng huỷ một khoản thì tổng ở hai máy vẫn bằng nhau và đúng. Không có `DeleteOp` nào trên `fundEntries`. Sổ quỹ không sửa được số tiền, kể cả khi gọi Firestore trực tiếp. Test ở Task 4 và Task 9.
3. **Dữ liệu quỹ và khuyến học không rò sang `families/`:** 5 khoá phần 1.5 và `scholarshipAwards` nằm trong `SyncScope.clan` + `retiredFromFamily` (`clan_routes_migration_test.dart`). Test ở Task 1.
4. **Quyền theo nhiệm vụ và chi:** Biên tập viên chi không ghi được người chi khác. Thành viên thường không tự đổi cấp hay nhiệm vụ của mình, chỉ tự đổi tên của mình qua `members/{uid}.name` và sửa các ô tự sửa trên cây. Phần sửa không có quyền chỉ nằm trên máy, không làm hỏng cả lô gửi. Test ở Task 8 và Task 9.
5. **Cô lập Rời họ, Rời nhà và Đăng xuất:**
   - **Rời họ (`leaveClan`):** dữ liệu họ, người phía của họ trên cây và `clanId` trên `users/{uid}` bị xoá; dữ liệu nhà (`families/{fid}`), `familyId`, `cloudUid`, Cá nhân, Két, hồ sơ, người tôi và người phía không thuộc họ trên cây vẫn còn. Test ở Task 7.
   - **Rời nhà (`leaveFamily`):** dữ liệu nhà và `familyId` trên `users/{uid}` bị xoá; dữ liệu họ (`clans/{cid}`), `clanId`, `cloudUid`, Cá nhân, Két, hồ sơ và cây gia phả vẫn còn. Test ở Task 7.
   - **Đăng xuất (`signOutAndClear`):** toàn bộ dữ liệu tài khoản trên máy (nhà, họ, Cá nhân, Két kèm tệp trên đĩa & PIN, cây gia phả + history, hồ sơ, cả hai khoá lưu trữ và shadow/memberName của cả nhà lẫn họ) bị xoá sạch để đưa về màn chào; dữ liệu trên server vẫn nguyên. Test ở Task 11.

---

## Cấu trúc file

| File | Việc |
|---|---|
| `mobile/lib/core/sync/sync_routes.dart` | Bật phạm vi `clan`, đổi `familySubKey` thành `spaceSubKey`, chuyển `scholarshipAwards` sang `clan` + `retiredFromFamily`, chuyển `treeChanges` sang `clan` (`list`), thêm `clanVirtualRoutes`, `fundEntries.upsertOnly`, `SyncRoutes.forScope` |
| `mobile/lib/core/sync/sync_diff.dart` | Dùng `spaceSubKey` theo `scope.name`, cho phép `diffForScope` nhận `routes` tuỳ chọn (để engine họ dùng kèm `clanVirtualRoutes`) |
| `mobile/lib/core/sync/cloud_member_info.dart` | Nhận thêm cấp `'manager'`, `'viewer'`, trường `duties` và `branchKey` |
| `mobile/lib/core/sync/genealogy_projection.dart` (mới) | Tách cây thành người (`clanPersons`), quan hệ (`clanEdges`), lịch sử (`treeEdits`). Ghép lại khi nhận từ server |
| `mobile/lib/core/sync/sync_space.dart` (mới) | `SyncSpaceConfig` cho nhà và họ: đường gốc, phạm vi, cách chiếu dữ liệu, kiểm tra ghi từng bản ghi, xử lý danh sách thành viên và tự đổi tên |
| `mobile/lib/core/sync/sync_engine.dart` | Chạy theo `SyncSpaceConfig`, bộ lọc quyền từng bản ghi (`canWriteItem`), dùng chung cơ chế đồng bộ `members/{uid}.name` và chặn khi `isExploreMode` |
| `mobile/lib/core/sync/clan_permissions.dart` (mới) | `ClanRole`, `clanLevelCanWrite`, `clanCanWriteItem` dùng chung cho bộ lọc trên máy, khớp với luật Firestore |
| `mobile/lib/core/cloud/cloud_clan_service.dart` (mới) | Tạo họ, mã mời họ (`clanInvites`), vào họ (nối `myPersonId` & khớp cây chỉ nối mã), rời họ (giữ nhà), đổi cấp/nhiệm vụ/chi, dọn shadow khi đăng xuất |
| `mobile/lib/core/cloud/cloud_family_service.dart` | Ghi `users/{uid}` kiểu `merge: true` để không đè `clanId`; `leaveFamily` giữ `clanId` khi còn gắn họ |
| `mobile/lib/core/cloud/cloud_scope.dart` | `CloudServices` thêm `clan`, `clanSync` và `signOutAndClear()` phối hợp cả hai không gian; `migrateSyncKeys` nhận cả `cloudClanId` |
| `mobile/lib/core/state/app_state.dart` | Cập nhật `r.spaceSubKey`; áp gia phả từ xa giữ `egoMemberId`; `bindCloudClan`, `unbindCloudIdentity`/`unbindCloudClanIdentity` tách biệt, `clearClanData`, `isClanCloudBound`, `isAnyCloudBound`, quyền & thành viên họ theo server, bảo vệ `fundEntries`, giữ cloud họ trong `importBackupJson` |
| `mobile/lib/features/genealogy/data/genealogy_state.dart` | `TreeEdit.id`, `rebuildChildren()`, `mergeRemote` giữ `egoMemberId` và phía không thuộc họ |
| `mobile/lib/core/state/identity_models.dart` | `AuthAccount` thêm `cloudClanId`, `cloudClanLevel`, `cloudClanDuties`, `cloudClanBranchKey`, và tách `clearFamilyCloud` / `clearClanCloud` trong `copyWith` |
| `mobile/lib/features/settings/presentation/clan_cloud_section.dart` (mới) | Mục "Dòng họ trên máy chủ" trong Cài đặt → Không gian → Dòng họ |
| `mobile/lib/features/settings/presentation/settings_screen.dart` | Gắn `ClanCloudSection` trong tab Không gian (Dòng họ); nối đổi cấp/nhiệm vụ ở `showSpaceMemberEditor`; dùng `isAnyCloudBound` trong `_blockSampleWhileCloud` |
| `mobile/lib/features/settings/presentation/account_sync_section.dart` | `_signOut` gọi `cloud.signOutAndClear()`; `reSignInExpiredSession` nối lại cả `cloud.sync` và `cloud.clanSync` |
| `mobile/lib/features/settings/presentation/clan_roles.dart` | `showClanDutySheet` gọi `CloudClanService.setMemberDuties` khi đã gắn họ |
| `mobile/lib/features/hub/presentation/clan_start.dart`, `mobile/lib/features/onboarding/presentation/account_identity_sheets.dart`, `mobile/lib/features/hub/presentation/space_hub_screen.dart` | Chặn tạo/vào họ lúc đang Dùng thử; nối nút lập họ/nhập mã họ lên server khi đã đăng nhập; cập nhật nút "Tài khoản"/"Đăng nhập" theo `isAnyCloudBound` |
| `mobile/lib/main.dart`, `mobile/lib/features/onboarding/presentation/onboarding_screen.dart` | Nối `clan`/`clanSync` vào app, kiểm tra phiên hết hạn theo `isAnyCloudBound`, `resumeClan` sau `resumeFamily` lúc mở app và sau đăng nhập |
| `firebase/firestore.rules`, `firebase/tests/clan_rules.test.ts` | Luật `clans/`, `clanInvites/`, `users/{uid}` (hỗ trợ cả `familyId` và `clanId`) và test luật |

---

### Task 1: Bảng định tuyến cho Dòng họ

> **Lưu ý từ phần 1.5 và hiện trạng code:** 5 khoá `fundAccount`, `fundCampaigns`, `fundEntries`, `scholarshipRounds`, `scholarshipSubmissions` đã ở `SyncScope.clan` và `retiredFromFamily`. Trong khi đó ở `main` hiện tại:
> - `ScholarshipAward` (`app_state.dart:1655-1758`) **đã có** `spaceOwner` (mặc định `AppSpace.clan`), nhưng `sync_routes.dart:139` vẫn để `defaultScope: _f`; Task 1 chuyển `scholarshipAwards` sang `SyncScope.clan` và thêm vào `retiredFromFamily` (cập nhật `clan_routes_migration_test.dart`) để `families/` không tải/theo dõi cũng như không xoá bản ghi cũ khi nâng cấp.
> - `TreeChangeRequest` (`inbox_models.dart:749-816`) không có `spaceOwner` và hiện đang là `SyncRoute('treeChanges', _l, RouteShape.singleDoc)` (`sync_routes.dart:84`); Task 1 chuyển sang `SyncRoute('treeChanges', _c, RouteShape.list)` (trước là `localOnly` nên không cần thêm vào `retiredFromFamily`).

**Files:**
- Modify: `mobile/lib/core/sync/sync_routes.dart`, `mobile/lib/core/sync/sync_diff.dart`, `mobile/lib/core/sync/sync_engine.dart` (`_projectFamily` và các chỗ đọc `familySubKey`), `mobile/lib/core/state/app_state.dart` (`hasFamilyRecords` ở dòng ~4179 dùng `spaceSubKey`)
- Test: `mobile/test/sync/sync_routes_test.dart` (thêm nhóm), `mobile/test/sync/clan_routes_migration_test.dart` (cập nhật danh sách 6 khoá `retiredFromFamily`)

**Interfaces:**
- Produces:
  - `const clanVirtualRoutes = <String, SyncRoute>{'clanPersons': ..., 'clanEdges': ..., 'treeEdits': ...};` với `treeEdits` có `upsertOnly: true`. Đây là 3 khoá ảo ngoài `toJson()` của `FamilyHubState`, do Task 2 chiếu từ `genealogy`.
  - Đổi `familySubKey` thành `spaceSubKey` trong `SyncRoute`, `sync_diff.dart` (`_diffSingle` lấy `scope.name` thay `'family'`), `sync_engine.dart`, `app_state.dart` (`hasFamilyRecords`), và `sync_routes_test.dart`. Áp cho `spaceSettings` và `categoryBudgets`.
  - `fundEntries` bật thêm `upsertOnly: true`.
  - `scholarshipAwards` đổi sang `defaultScope: SyncScope.clan` và thêm `'scholarshipAwards'` vào `retiredFromFamily`.
  - `treeChanges` đổi sang `SyncRoute('treeChanges', SyncScope.clan, RouteShape.list)`.
  - `SyncRoutes.forScope(SyncScope s) → List<SyncRoute>`:
    - Với `SyncScope.family`: các route trong `syncRoutes` có `defaultScope == SyncScope.family && !retiredFromFamily.contains(r.jsonKey)` (giữ nguyên tập của phần 1.5).
    - Với `SyncScope.clan`: các route trong `syncRoutes` có `defaultScope == SyncScope.clan` **cộng** các route nhiều không gian có thể mang phạm vi `clan` (`tasks`, `plans`, `expenses`, `sharedNotes`, `customEvents`, `heritageArticles`, `spaceInvites`, `claimRequests`, `familyMessages`, `eventRsvps`, `eventInvitations`, `spaceSettings`, `categoryBudgets`). Không gồm route chỉ của nhà (`persons`, `shoppingList`, `menu`, `dishes`, `mealSlots`, `dietTags`, `medicineDoses`, `medicineStocks`, `medTakes`, `medicalVisits`, `vitals`, `vaccines`, `vehicles`, `maintenanceLogs`, `appliances`, `applianceRepairs`, `classSchedules`, `studentProfiles`, `termResults`, `schoolFees`, `examSchedules`, `loans`, `recurringBills`, `loveMessages`, `careLastContactedIso`, `careSnoozedUntilIso`, `seniorContacts`).
  - `diffForScope(..., {Iterable<SyncRoute>? routes})`: mặc định vẫn là `syncRoutes.values` để không đổi test cũ, nhận thêm `routes` để engine họ truyền `SyncSpaceConfig.clan.routes` (gồm cả `clanVirtualRoutes`).
- Vẫn chỉ ở máy: `genealogy` (khoá thật), `mergeSnapshots`, `clanEnabled`, `persons` phần họ (lý do: thông tin người trên cây nằm trong `clanPersons`, còn `PersonRecord` chứa số điện thoại riêng theo DEC-006).

- [ ] **Step 1:** Viết test hỏng:
  - `bản ghi spaceOwner clan thuộc phạm vi clan`: `scopeOfItem(syncRoutes['tasks']!, {'spaceOwner': 'clan'}) == SyncScope.clan`.
  - `forScope(clan) có fundEntries, fundAccount, scholarshipAwards, treeChanges, familyMessages, spaceSettings, categoryBudgets; không có vaultDocs, medTakes, shoppingList, persons`.
  - `clanVirtualRoutes có clanPersons, clanEdges, treeEdits (upsertOnly == true)`.
  - `spaceSubKey`: chiếu `spaceSettings` và `categoryBudgets` qua `diffForScope(..., scope: SyncScope.clan)` chỉ lấy khoá con `'clan'`, không rò `'family'` hay `'personal'`.
  - Cập nhật `clan_routes_migration_test.dart`: kiểm tra 6 khoá (`fundAccount`, `fundCampaigns`, `fundEntries`, `scholarshipRounds`, `scholarshipSubmissions`, `scholarshipAwards`) nằm trong `SyncScope.clan` và `retiredFromFamily`.
  - Test "không sót khoá" cũ trong `sync_routes_test.dart` vẫn qua.
- [ ] **Step 2:** Chạy `cd /home/antigravity/chuotbeo8x/family-hub/mobile && /opt/flutter/bin/flutter test test/sync/sync_routes_test.dart test/sync/clan_routes_migration_test.dart test/sync/sync_diff_test.dart`. Mong đợi FAIL ở các test mới.
- [ ] **Step 3:** Sửa `sync_routes.dart`, `sync_diff.dart`, `sync_engine.dart` và `app_state.dart` (`spaceSubKey`) theo Interfaces.
- [ ] **Step 4:** Chạy lại các test vừa viết và toàn bộ `flutter test`. Mong đợi PASS.
- [ ] **Step 5:** Commit `Đồng bộ họ: bật bảng định tuyến cho Dòng họ`.

### Task 2: Tách gia phả thành từng người

**Files:**
- Create: `mobile/lib/core/sync/genealogy_projection.dart`
- Modify: `mobile/lib/features/genealogy/data/genealogy_state.dart`, `mobile/lib/core/state/app_state.dart`
- Test: `mobile/test/sync/genealogy_projection_test.dart`

**Interfaces:**
- Produces:
  ```dart
  /// Trả {'clanPersons': [...], 'clanEdges': [...], 'treeEdits': [...]}.
  Map<String, dynamic> projectGenealogy(Map<String, dynamic> genealogyJson, {required String clanSide});
  String edgeDocId(Map<String, dynamic> edge); // 'PC_<from>_<to>' hoặc 'SP_<nhỏ>_<lớn>'
  String branchKeyOf(String branch); // giống FamilyHubState._normBranch: "Chi 2 (Thứ)" thành "chi 2"
  bool isClanSide(String side, String clanSide); // theo quyết định câu 3
  ```
  - Mỗi người trên server = `ClanMember.toJson()` bỏ `childrenIds`, thêm `branchKey`.
  - Mỗi quan hệ có thêm trường `id = edgeDocId(...)`.
  - `TreeEdit` có thêm trường `id` (`toJson`/`fromJson`). Bản ghi cũ không có `id` thì tạo id cố định từ `atIso|personId|action` (dùng hàm băm ổn định, không dùng `hashCode` vốn thay đổi theo phiên chạy Dart).
  - `GenealogyState.rebuildChildren()`: tính lại `childrenIds` của mọi người từ `parentId`. Giữ thứ tự cũ, con mới thêm vào cuối.
  - `GenealogyState.mergeRemote({List<Map<String, dynamic>>? persons, List<Map<String, dynamic>>? edges, List<Map<String, dynamic>>? edits, Set<String> removedPersons, Set<String> removedEdges, String clanSide = ''})`:
    - **Giữ nguyên `egoMemberId`** (không bao giờ để server ghi đè "Tôi trên cây gia phả").
    - **Giữ nguyên các thành viên không thuộc phía của họ** (`!isClanSide(m.side, clanSide)` — ví dụ phía `MATERNAL` khi `clanSide` là `''` hoặc `'noi'`).
    - Không áp quy tắc "danh sách rỗng thì bỏ qua" như `loadFromJson`.
    - Không ghi đè hồ sơ cá nhân (`userProfile`) hay hồ sơ người khác trong `_persons`.
    - Gọi `rebuildChildren()` ở cuối.
  - `FamilyHubState.applyRemoteJson` nhận được khoá ảo `clanPersons`, `clanEdges`, `treeEdits`: chuyển vào `genealogy.mergeRemote(...)` trong khối `_suppressGenealogyListener = true` ... `false` (không phát `localChanges`, không gọi `_rebuildPersonRegistry` ghi đè `userProfile`).
- Lưu ý về `GenealogyState` trên `main`: `GenealogyState()` mặc định rỗng (`egoMemberId = ''`, `members = []`); cây mẫu `m1`..`m8` chỉ tồn tại trong `GenealogyState.sample()` (chế độ Dùng thử).
- Quy tắc riêng tư (DEC-006): chiếu giữ nguyên `phone` trong `clanPersons`, vì luật Firestore không ẩn được từng trường; việc ẩn số điện thoại trên máy người khác vẫn do giao diện làm như hiện nay. Ghi rõ điều này trong comment.

- [ ] **Step 1:** Viết test hỏng:
  - `mỗi người một bản ghi, không có childrenIds`: cây có 3 người thì ra `clanPersons.length == 3`, không phần tử nào có khoá `childrenIds`, mỗi phần tử có `branchKey`.
  - `phía ngoại ở lại máy`: người `side: 'MATERNAL'` không có trong `clanPersons` khi `clanSide` là `''` hoặc `'noi'`. Khi `clanSide == 'ngoai'` thì có.
  - `mã quan hệ vợ chồng không phụ thuộc chiều`: `edgeDocId({from: a, to: b, type: 'SPOUSE'}) == edgeDocId({from: b, to: a, type: 'SPOUSE'})`.
  - `branchKeyOf('Chi 2 (Thứ)') == branchKeyOf('Chi 2')`.
  - `ghép từ xa tính lại con`: `mergeRemote` nhận 2 người có `parentId: 'p'` thì `findMember('p').childrenIds` có cả hai.
  - `ghép từ xa giữ người tôi và phía ngoại`: `egoMemberId` không đổi, người `MATERNAL` vẫn còn khi áp dữ liệu họ nội.
  - `xoá từ xa`: `removedPersons: {'x'}` thì không còn `x` và cạnh của `x`.
  - `TreeEdit cũ có id ổn định`: hai lần `fromJson` cùng dữ liệu cho cùng `id` (và ổn định giữa các lần gọi).
- [ ] **Step 2:** Chạy test. Mong đợi FAIL.
- [ ] **Step 3:** Viết `genealogy_projection.dart`, cập nhật `GenealogyState` và `FamilyHubState.applyRemoteJson`.
- [ ] **Step 4:** Chạy test và toàn bộ `flutter test`. Mong đợi PASS.
- [ ] **Step 5:** Commit `Đồng bộ họ: tách gia phả thành từng người`.

### Task 3: Bộ đồng bộ chạy cho nhà hoặc họ

**Files:**
- Create: `mobile/lib/core/sync/sync_space.dart`
- Modify: `mobile/lib/core/sync/sync_engine.dart`
- Test: `mobile/test/sync/clan_engine_test.dart`

**Interfaces:**
- Produces:
  ```dart
  class SyncSpaceConfig {
    final SyncScope scope;            // family | clan
    final String rootCollection;      // 'families' | 'clans'
    final List<SyncRoute> routes;     // SyncRoutes.forScope(scope) (+ clanVirtualRoutes cho họ)
    final Map<String, dynamic> Function(Map<String, dynamic> stateJson) project;
    final bool Function(String collection) canWriteCollection;
    final bool Function() blocksDirectSelfWrite; // senior ở nhà; member/viewer ở họ khi không tự sửa được tên trên persons/clanPersons
    final void Function(List<CloudMemberInfo> members) applyMembers;
    static SyncSpaceConfig family(FamilyHubState state);
    static SyncSpaceConfig clan(FamilyHubState state, {required String Function() clanSide});
  }
  typedef ItemWriteCheck = bool Function(String collection, Map<String, dynamic>? before, Map<String, dynamic>? after);
  SyncEngine({..., SyncSpaceConfig? space /* mặc định family(state) */, ItemWriteCheck? canWriteItem});
  Future<void> startSpace(String spaceId); // start(familyId:) gọi hàm này
  String? get spaceId;
  ```
  - `_projectFamily` trở thành `SyncSpaceConfig.family(state).project`.
  - Bản của họ chiếu các route trong `SyncRoutes.forScope(SyncScope.clan)` cộng `projectGenealogy(..., clanSide: clanSide())`.
  - `_writableOnly` thêm bước kiểm từng bản ghi qua `canWriteItem`:
    - Bản ghi (`list` hoặc `mapOfDocs`) mà `canWriteItem` trả `false` thì lấy lại bản trong shadow. Nếu shadow không có bản đó thì bỏ khỏi `after`.
    - Như vậy chỉ bản ghi đó nằm lại trên máy. Cả lô vẫn gửi được.
  - Tổng quát hoá đồng bộ tên thành viên (`sync_member_name_$spaceId`, `_syncedMemberName`, `serverSelfMember`, `applyRemoteMemberSelfName`, `_hasPendingLocalSelfName`) trong `SyncEngine` để dùng cho cả `families/{fid}/members/{uid}.name` lẫn `clans/{cid}/members/{uid}.name` (hỗ trợ cả thành viên thường và `viewer` ở họ tự đổi tên hồ sơ, kể cả khi đổi lúc mất mạng).
  - `forget(spaceId)` xoá cả `sync_shadow_$spaceId` lẫn `sync_member_name_$spaceId`.
  - Chặn dùng thử: `startSpace` ném `StateError` nếu `_state.isExploreMode`, và `_pushNow` không gửi gì khi `_state.isExploreMode`.
  - Hai engine (nhà và họ) dùng chung `deviceId` và `LocalKeyValueStore` (`family_hub_sync.db`), mỗi engine có shadow, `sync_member_name_*`, trạng thái và watch riêng.

- [ ] **Step 1:** Viết test hỏng. Dùng hai `FamilyHubState` A và B (tạo mới bằng `completeOnboardingCreateNew`), chung một `MemoryBackend`, `clanId: 'C1'`:
  - `việc của họ sang máy kia`: A thêm việc `spaceOwner: clan` rồi `flush()`. B có việc đó. Document nằm ở `clans/C1/tasks`. Không có document nào ở `families/`.
  - `dữ liệu nhà không vào họ`: A thêm món đi chợ của nhà. Không có document nào dưới `clans/C1` chứa tên món đó.
  - `chạy song song với engine nhà`: A chạy cả engine nhà F1 và engine họ C1. Một việc nhà và một việc họ đi đúng chỗ. Shadow nằm ở hai khoá `sync_shadow_F1` và `sync_shadow_C1`.
  - `bản ghi không có quyền nằm lại trên máy`: `canWriteItem` chặn id `t2`. A thêm `t1` và `t2`, `flush()`. Server có `t1`, không có `t2`, trạng thái `synced` (không phải `error`).
  - `không lặp vòng`: B nhận thay đổi của A thì B gửi 0 thao tác.
  - `chặn lúc dùng thử`: `startSpace` trên state `isExploreMode` ném `StateError`.
  - Toàn bộ test hai máy cũ của nhà (`two_devices_test.dart`, `identity_profile_sync_test.dart`) vẫn qua, không sửa test.
- [ ] **Step 2:** Chạy test. Mong đợi FAIL.
- [ ] **Step 3:** Tách cấu hình ra `SyncSpaceConfig`, cập nhật `SyncEngine` theo Interfaces.
- [ ] **Step 4:** Chạy test và toàn bộ `flutter test`. Mong đợi PASS.
- [ ] **Step 5:** Commit `Đồng bộ: một bộ đồng bộ cho nhà hoặc họ`.

### Task 4: Sổ quỹ họ chỉ thêm, không lệch tiền

**Files:**
- Modify: `mobile/lib/core/state/app_state.dart` (các chỗ tạo id `fe_…` và `fund_…` quanh các dòng `12059`, `12104`, `12133`, `12163`, `12222`, `12232`, cùng `applyRemoteJson`)
- Test: `mobile/test/sync/clan_fund_sync_test.dart`

**Interfaces:**
- Consumes: `upsertOnly` của `fundEntries` (Task 1), engine họ (Task 3).
- Produces:
  - Hàm private `String _newFundId(String prefix)`: tạo id từ microsecond và 6 ký tự ngẫu nhiên, để hai máy không tạo trùng id. Id cũ giữ nguyên.
  - Bảo vệ trên máy trong `applyRemoteJson`: khi nhận `fundEntries` từ xa, nếu `id` đã có trên máy thì chỉ nhận `confirmed` (và chỉ khi đổi từ `false` sang `true`) cùng `confirmedBy`. Mọi trường khác (`amount`, `kind`, `personId`, `personName`, `units`, `note`, `voidOf`...) giữ bản trên máy. Nhận lệnh xoá thì bỏ qua.

- [ ] **Step 1:** Viết test hỏng. A và B đều là thủ quỹ (`canWriteItem` để null), cùng một đợt quỹ:
  - `hai thủ quỹ cùng ghi lúc mất mạng`: mỗi máy ghi 3 khoản thu khi offline, rồi cùng bật mạng và `flush()`. Cả hai máy có 6 khoản. `fundTotals(c).collected` ở hai máy bằng nhau và bằng tổng 6 khoản.
  - `khoản chờ rồi xác nhận`: B ghi "Tôi đã chuyển khoản" (`confirmed: false`). A `confirmFundEntry`. B thấy `confirmed == true`, `confirmedBy` là tên A. Khoản chuyển từ `pending` sang `collected` ở cả hai máy.
  - `hai thủ quỹ cùng huỷ một khoản`: A và B cùng `voidFundEntry(x)` khi offline, rồi bật mạng. Có 2 bút toán huỷ, và tổng ở hai máy bằng nhau, khoản `x` chỉ bị trừ một lần.
  - `không bao giờ xoá`: đếm thao tác trong `backend`: không có `DeleteOp` nào có path kết thúc bằng `/fundEntries`.
  - `số tiền không đổi từ xa`: ghi thẳng vào `backend` một bản `x` với `amount` khác. A vẫn giữ `amount` cũ.
  - `200 khoản liền nhau có id khác nhau`.
- [ ] **Step 2:** Chạy test. Mong đợi FAIL.
- [ ] **Step 3:** Viết theo Interfaces.
- [ ] **Step 4:** Chạy test và toàn bộ `flutter test`. Mong đợi PASS.
- [ ] **Step 5:** Commit `Đồng bộ họ: sổ quỹ chỉ thêm, không lệch tiền`.

### Task 5: Gia phả hai máy

**Files:**
- Modify: `mobile/lib/core/sync/sync_engine.dart` (đường áp khoá ảo `clanPersons`, `clanEdges`, `treeEdits`), `mobile/lib/core/state/app_state.dart` (`_onGenealogyChanged` phát `_localChanges` khi `!_suppressGenealogyListener && !isExploreMode`)
- Test: `mobile/test/sync/clan_genealogy_sync_test.dart`

**Interfaces:**
- Consumes: `projectGenealogy`, `GenealogyState.mergeRemote`, engine họ.
- Khi so bản trước và bản sau, engine họ dùng `clanPersons`, `clanEdges`, `treeEdits` như các route `list` bình thường (`diffForScope(..., routes: config.routes)`). `treeEdits` là `upsertOnly` và giữ tối đa 500 bản mới nhất trên máy như hiện nay; server không cắt bớt.
- Khi áp thay đổi từ xa (`_pull` hoặc `_onRemote`):
  - Giữ nguyên `genealogy.egoMemberId`, `userProfile`, `myPersonId` (chỉ nối id, không ghi đè hồ sơ của người đang chọn trên cây).
  - Không làm `applyRemoteJson` phát ngược `localChanges`.

- [ ] **Step 1:** Viết test hỏng. A và B đều là thư ký gia phả, cùng một cây đã đồng bộ:
  - `sửa hai người khác nhau`: A sửa tiểu sử người X, B sửa năm sinh người Y, cùng `flush()`. Hai máy có cả hai thay đổi.
  - `cùng thêm con cho một cụ`: A thêm con `c1` cho P, B thêm con `c2` cho P khi offline, rồi bật mạng. Hai máy có `P.childrenIds` chứa `c1` và `c2`.
  - `cùng sửa một người`: A và B cùng đổi tên X. Kết quả hai máy giống nhau, và X chỉ có một bản ghi.
  - `xoá người`: A `removeMember(X)`. B không còn X, không còn cạnh nào nối với X, và con của X có `parentId == null` (giống khi xoá trên một máy).
  - `người tôi không đổi`: B đặt `"Tôi trên cây gia phả"` là `mB`; sau khi nhận dữ liệu từ A, `b.genealogy.egoMemberId` và `b.userProfile.linkedGenealogyMemberId` vẫn là `mB`, không bị đổi tên/SĐT/tỉnh.
  - `phía ngoại không lên server`: người `MATERNAL` trên A không có trong `backend` ở `clans/C1/clanPersons`.
  - `lịch sử sửa đi theo`: sửa trên A thì `b.genealogy.historyOf(X)` có bản ghi của A.
  - `dữ liệu dùng thử không lên`: state `isExploreMode` (cây mẫu `m1`…) không phát `localChanges`, và bắt đầu engine họ ném `StateError` không ghi gì lên server.
- [ ] **Step 2:** Chạy test. Mong đợi FAIL.
- [ ] **Step 3:** Nối khoá ảo vào đường nhận và đường gửi của engine. Phát `_localChanges` trong `_onGenealogyChanged` khi `!_suppressGenealogyListener && !isExploreMode`.
- [ ] **Step 4:** Chạy test và toàn bộ `flutter test`. Mong đợi PASS.
- [ ] **Step 5:** Commit `Đồng bộ họ: gia phả mỗi người một bản ghi`.

### Task 6: Khuyến học, đề nghị sửa cây, nhận hồ sơ, tin của họ

**Files:**
- Modify: `mobile/lib/core/state/app_state.dart` (thêm hậu tố ngẫu nhiên cho id của `ss_`, `tcr_`, `inv_`, `sr_`, `aw_`… nếu trùng microsecond giữa hai máy)
- Test: `mobile/test/sync/clan_misc_sync_test.dart`

**Interfaces:**
- Consumes: engine họ. Task này chứng minh các route sau đi đúng đường `clans/{cid}/...`:
  - `scholarshipRounds`, `scholarshipSubmissions`, `scholarshipAwards`
  - `treeChanges`
  - `claimRequests` có `spaceType: clan`, `spaceInvites` có `spaceType: clan`
  - `familyMessages` có `channel: clanBroadcast`
  - `customEvents`, `heritageArticles`, `expenses`, `tasks`, `plans`, `sharedNotes`, `eventInvitations`, `eventRsvps` có phạm vi `clan`
- Mọi id mới tạo trong các luồng trên dùng thêm hậu tố ngẫu nhiên, như `_newFundId` ở Task 4.

- [ ] **Step 1:** Viết test hỏng:
  - `hồ sơ khuyến học`: B (thành viên) gửi hồ sơ, A (ban khuyến học) duyệt. B thấy `status` mới. Document nằm ở `clans/C1/scholarshipSubmissions`.
  - `rút hồ sơ`: B `withdrawScholarship` khi còn `pending`. A không còn hồ sơ đó.
  - `trao thưởng ghi chi vào quỹ`: A trao thưởng. B có cả `scholarshipAwards` (ở `clans/C1/scholarshipAwards`, không ở `families/`) và khoản `out` tương ứng trong `fundEntries`.
  - `đề nghị sửa cây`: B gửi đề nghị, A duyệt. B thấy `approved` (ở `clans/C1/treeChanges`).
  - `tin của họ`: A gửi tin `clanBroadcast`. B nhận được. Tin này nằm ở `clans/C1/familyMessages`, không ở `families/`.
  - `lời mời và nhận hồ sơ của nhà vẫn ở nhà`: `claimRequests` có `spaceType: family` đi vào `families/F1`.
- [ ] **Step 2:** Chạy test. Mong đợi FAIL ở những chỗ còn thiếu.
- [ ] **Step 3:** Sửa những chỗ test chỉ ra.
- [ ] **Step 4:** Chạy test và toàn bộ `flutter test`. Mong đợi PASS.
- [ ] **Step 5:** Commit `Đồng bộ họ: khuyến học, đề nghị sửa cây, tin của họ`.

### Task 7: Họ trên server: tạo, mã mời, vào, rời

**Files:**
- Create: `mobile/lib/core/cloud/cloud_clan_service.dart`
- Modify:
  - `mobile/lib/core/state/identity_models.dart`: `AuthAccount` thêm `cloudClanId`, `cloudClanLevel`, `cloudClanDuties`, `cloudClanBranchKey`, cùng `clearFamilyCloud` và `clearClanCloud` trong `copyWith` (giữ `clearCloud` xoá cả hai).
  - `mobile/lib/core/state/app_state.dart`: thêm `bindCloudClan`, `unbindCloudClanIdentity`, `clearClanData`, `isClanCloudBound`, `cloudClanId`, `isAnyCloudBound`; cập nhật `unbindCloudIdentity` chỉ xoá phần cloud của nhà (giữ `cloudUid` và `cloudClan*` nếu `isClanCloudBound`); cập nhật `importBackupJson` giữ cả `cloudClan*`.
  - `mobile/lib/core/cloud/cloud_family_service.dart`: dùng `merge: true` khi ghi `users/{uid}` trong `createFamily`/`joinWithCodeDetails`; trong `leaveFamily`, nếu `users/{uid}` còn `clanId` (hoặc `state.isClanCloudBound`) thì cập nhật `{'familyId': null}` với `merge: true` thay vì `DeleteOp(_users, uid)`.
- Test: `mobile/test/sync/cloud_clan_test.dart`

**Interfaces:**
- Produces:
  ```dart
  class ActiveClanInvite {
    const ActiveClanInvite({required this.code, required this.expiresAt, required this.presetLevel});
    final String code;
    final DateTime expiresAt;
    final String presetLevel;
  }

  class CloudClanService {
    CloudClanService({
      required RemoteStore remote,
      required FamilyHubState state,
      required SyncEngine clanSync,
      DateTime Function()? now,
      Random? random,
    });
    ValueListenable<ActiveClanInvite?> get activeInviteListenable;
    ActiveClanInvite? get activeInvite;
    Future<String> createClan(AuthUser user);   // gửi cây phía họ và dữ liệu họ đang có lên
    Future<String> createClanInvite({Duration ttl = const Duration(days: 14), int maxUses = 30, String presetLevel = 'member', String? targetPersonId});
    Future<JoinResult> joinClanWithCode(AuthUser user, String code);
    Future<bool> resumeClan(AuthUser user);     // đọc users/{uid}.clanId
    Future<void> leaveClan();
    Future<void> signOutAndClearClan();         // flush/stop clanSync, forget cid (shadow + memberName), clear activeInvite
  }

  void FamilyHubState.bindCloudClan({
    required String uid,
    required String clanId,
    required SpaceAccessLevel level,
    List<String> duties = const [],
    String branchKey = '',
  });
  void FamilyHubState.unbindCloudClanIdentity();
  void FamilyHubState.clearClanData(); // xoá bản ghi phạm vi clan, fundAccount, categoryBudgets['clan'], người phía họ trên cây (giữ myPersonId, người trong danh sách nhà, phía ngoại), spaceSettings.clan về mặc định, _clanEnabled = false, huỷ nhắc giờ của việc/sự kiện họ đã xoá
  ```
- **Danh tính chuẩn & tên thành viên:**
  - `createClan` và `joinClanWithCode` dùng `_resolveMyPersonId()` lấy từ `FamilyHubState.myPersonId` (chỉ sinh `p_self_${nowMicros}` khi `myPersonId` rỗng), không đọc thẳng `claimedPersonId`.
  - Tên trên `clans/{cid}/members/{uid}.name` ưu tiên `state.userProfile.fullName.trim()`, rồi mới tới `user.displayName`, rồi phần đầu email (giống `CloudFamilyService._memberNameOf`).
- **Dữ liệu trên server:**
  - `clans/{cid}`: `{name, createdBy, createdAt}`.
  - `clans/{cid}/members/{uid}`: `{personId, name, level: admin|manager|member|viewer, duties: [], branchKey, joinedAt, inviteCode?}`.
  - `clanInvites/{code}`: `{clanId, createdBy, expiresAtMs, maxUses, uses, presetLevel, targetPersonId?}`. Tách khỏi `invites/` để không đổi luật vào nhà đang chạy.
  - `users/{uid}`: ghi `{clanId: cid}` với `merge: true` (và bên nhà ghi `{familyId: fid}` với `merge: true`), không đè lẫn nhau. Khi `leaveClan` (hoặc `leaveFamily`), nếu bên kia vẫn còn gắn trên `users/{uid}` (hoặc trong `state`), ghi `{'clanId': null}` (hoặc `{'familyId': null}`) với `merge: true`; chỉ `DeleteOp(_users, uid)` khi cả hai bên đều trống.
- **Vào họ (DEC-003) & an toàn nối hồ sơ:**
  - Tăng `uses` và tạo `clans/{cid}/members/{uid}` trong cùng một lô ghi (`personId = targetPersonId ?? _resolveMyPersonId()`).
  - Bật `clanSync` để tải dữ liệu họ về. Sau khi tải, tìm người khớp trên cây của họ theo thứ tự: `targetPersonId` → số điện thoại chuẩn hoá → tên không dấu + năm sinh (theo DEC-003).
  - Nếu tìm thấy `matchedId`: gọi `state.linkMyGenealogyMember(matchedId)` (**chỉ nối `linkedGenealogyMemberId` và `egoMemberId`**, tuyệt đối không chép tên/SĐT/ngày sinh/tỉnh của mình sang người trên cây, và nếu đã `isCloudBound` ở nhà thì giữ nguyên `cloudPersonId` / `myPersonId`). Không tạo người trùng mới.
  - Dữ liệu nhà không bị đụng tới.
- **Chặn dữ liệu mẫu / dùng thử:** `createClan` và `joinClanWithCode` ném `StateError` khi `state.isExploreMode`, khi `state.isClanCloudBound`, hoặc đang có thao tác cloud chạy (`_busy`). (Không cần kiểm tra `m1` vì tài khoản thật trên `main` không có cây mẫu `m1`).

- [ ] **Step 1:** Viết test với `MemoryBackend`:
  - `tạo họ`: dùng `state.myPersonId` và `userProfile.fullName` cho `clans/{cid}/members/{uidA}` với `level == 'admin'`, và `users/{uidA}` có cả `familyId` (nếu đã có nhà) lẫn `clanId`.
  - `vào họ bằng mã`: B `joinClanWithCode` được `joined`. B có cây của A, có cấp `member`. Dữ liệu nhà của B không đổi.
  - `mã sai / hết hạn / hết lượt / đã là thành viên`: lần lượt ra `notFound`, `expired`, `used`, `alreadyMember`.
  - `mã đặt sẵn Chỉ xem`: `presetLevel: 'viewer'` thì B có cấp `viewer`.
  - `nối đúng hồ sơ chỉ nối id`: B có SĐT trùng với người `pX` (có tên khác trên cây của A). Sau khi vào, cây của B không có hai người trùng, `egoMemberId == pX`, và tên/SĐT/tỉnh của `pX` trên cây vẫn giữ nguyên, không bị ghi đè; nếu B đã gắn nhà thì `myPersonId` (của nhà) vẫn giữ nguyên.
  - `rời họ giữ nhà`: A/B gắn cả nhà F1 và họ C1; B `leaveClan()` thì không còn `clans/C1/members/{uidB}`, `users/{uidB}.clanId` bị xoá nhưng `familyId == F1` vẫn còn, `isCloudBound == true`, `isClanCloudBound == false`, `authAccount.cloudUid` vẫn còn, `familySync` vẫn chạy bình thường. Trên máy B: `tasks` của họ, `fundEntries`, người phía của họ trên cây đều mất; việc nhà, ghi chú Cá nhân, Két, người phía ngoại và người tôi vẫn còn.
  - `rời nhà giữ họ`: B gắn cả nhà F1 và họ C1; B `leaveFamily()` thì không còn `families/F1/members/{uidB}`, `users/{uidB}.familyId` bị xoá nhưng `clanId == C1` vẫn còn, `isCloudBound == false`, `isClanCloudBound == true`, `authAccount.cloudUid` vẫn còn, `tasks` của họ, cây gia phả họ và `clanSync` vẫn hoạt động bình thường.
  - `dữ liệu dùng thử`: `createClan` trên state `isExploreMode` ném `StateError`.
- [ ] **Step 2:** Chạy test. Mong đợi FAIL.
- [ ] **Step 3:** Viết `CloudClanService` và sửa `identity_models.dart`, `app_state.dart`, `cloud_family_service.dart`.
- [ ] **Step 4:** Chạy test và toàn bộ `flutter test`. Mong đợi PASS.
- [ ] **Step 5:** Commit `Đồng bộ họ: tạo họ, mã mời, vào họ, rời họ`.

### Task 8: Quyền và nhiệm vụ theo server

**Files:**
- Create: `mobile/lib/core/sync/clan_permissions.dart`
- Modify:
  - `mobile/lib/core/sync/cloud_member_info.dart`: cập nhật `fromDoc` nhận đủ `'admin' | 'manager' | 'member' | 'viewer' | 'senior'`, thêm `duties` (`List<String>`) và `branchKey` (`String`).
  - `mobile/lib/core/sync/sync_engine.dart`: engine họ nghe `clans/{cid}/members`, truyền `applyCloudClanMembers`, xử lý đồng bộ tên tự đổi qua `clans/{cid}/members/{uid}.name` (`sync_member_name_$cid`).
  - `mobile/lib/core/state/app_state.dart`: `currentAccessLevel(AppSpace.clan)`, `hasClanDuty`, `myClanBranch`, `setClanDuty`, đổi cấp thành viên họ, `applyCloudClanMembers` (hỗ trợ 4 cấp họ `admin|manager|member|viewer`, đồng bộ tên `viewer`/`member` sang `_persons`/`genealogy` khi `admin`/`secretary` nhận được mà không lặp vô hạn).
  - `mobile/lib/core/cloud/cloud_clan_service.dart`: `setMemberLevel`, `setMemberDuties`, `setMemberBranch`.
- Test: `mobile/test/sync/clan_permissions_test.dart`

**Interfaces:**
- Produces:
  ```dart
  class ClanRole { final String level; final Set<String> duties; final String branchKey; final String personId; }
  bool clanLevelCanWrite(ClanRole me, String collection); // lọc nhanh theo collection
  bool clanCanWriteItem(ClanRole me, String collection, Map<String, dynamic>? before, Map<String, dynamic>? after);
  void FamilyHubState.applyCloudClanMembers(List<CloudMemberInfo> members);
  Future<void> CloudClanService.setMemberDuties(String uid, List<String> duties); // chỉ admin
  Future<void> CloudClanService.setMemberLevel(String uid, String level, {String branchKey = ''});
  Future<void> CloudClanService.setMemberBranch(String uid, String branchKey);
  ```
- **Bảng quyền** (dùng chung cho `clanCanWriteItem` và luật ở Task 9; `admin` ghi được mọi thứ trừ quy tắc bất biến của `fundEntries`):

| Collection | Ai ghi |
|---|---|
| `clanPersons` | thư ký; biên tập chi khi `branchKey` cả trước lẫn sau đều là chi mình; chính chủ (`personId == me.personId`, hoặc cha/mẹ của người đó) chỉ sửa `phone`, `biography`, `portraitPath`, `shareContactWithClan` |
| `clanEdges` | thư ký; biên tập chi khi người `from` thuộc chi mình |
| `treeEdits` | mọi cấp trừ viewer; chỉ tạo mới |
| `treeChanges`, `claimRequests` | tạo: mọi cấp trừ viewer, và người yêu cầu phải là chính mình; đổi trạng thái: thư ký hoặc biên tập chi của chi đó |
| `fundCampaigns`, `expenses`, `categoryBudgets` | thủ quỹ |
| `fundEntries` | thủ quỹ tạo mọi loại; ban khuyến học tạo khoản `out`; mọi cấp trừ viewer tạo khoản `in` với `confirmed: false`; sửa: thủ quỹ, chỉ `confirmed` (false → true) và `confirmedBy`; không ai sửa `amount` hay xoá |
| `scholarshipRounds`, `scholarshipAwards` | ban khuyến học |
| `scholarshipSubmissions` | tạo: mọi cấp trừ viewer, `submittedById` là mình; xoá: người gửi khi còn `pending`; sửa: ban khuyến học |
| `heritageArticles`, `customEvents` | ban lễ nghi |
| `tasks`, `plans`, `sharedNotes`, `eventInvitations`, `familyMessages`, `spaceInvites` | admin, manager |
| `eventRsvps` | mọi cấp trừ viewer, chỉ bản của mình |
| `spaceSettings` | admin |

- **Quyền trên máy khi đã gắn họ:**
  - `currentAccessLevel(AppSpace.clan)` lấy từ `cloudClanLevel` (hỗ trợ đủ 4 cấp `admin` / `manager` / `member` / `viewer`, tách riêng với `accessLevelOfCloud` 2 cấp của nhà).
  - `hasClanDuty` lấy từ `cloudClanDuties`.
  - `myClanBranch` lấy từ `cloudClanBranchKey`.
  - Khi chưa gắn họ, mọi thứ chạy như hiện nay.
- Người dùng app có trong `spaceSettings.clan.members` với id `cm_<uid>`. Cấp, chi và nhiệm vụ của họ chỉ đổi qua `clans/{cid}/members/{uid}`. Người không dùng app (ông bà, cụ đã khuất) vẫn được quản trị sửa trong `spaceSettings.clan`.
- Tự đổi tên trên máy (`updateUserProfile` / sửa tên mình trong `MemberProfileScreen`): đẩy `clans/{cid}/members/{uid}.name` lên server (kể cả với `member` và `viewer`, cả khi đổi lúc mất mạng rồi mở lại app); máy `admin`/`secretary` nhận về cập nhật `spaceSettings.clan.members` và tên tương ứng mà không lặp vô hạn.

- [ ] **Step 1:** Viết test hỏng:
  - `biên tập chi chỉ sửa người chi mình`: `clanCanWriteItem(manager chi 2, 'clanPersons', X chi 2, X' chi 2) == true`. Với người chi 3 thì `false`. Chuyển một người từ chi 3 sang chi 2 thì `false`.
  - `chính chủ chỉ sửa ô nhỏ`: đổi `phone` thì `true`, đổi `parentId` thì `false`.
  - `thành viên chỉ tạo khoản chờ`: khoản `in` chưa xác nhận thì `true`. Khoản `in` đã xác nhận, hoặc khoản `out`, thì `false`. Sửa `amount` thì `false` với mọi người, kể cả `admin`.
  - `nhiệm vụ từ server`: quản trị A `setMemberDuties(uidB, ['treasurer'])`. Trên B: `hasClanDuty(ClanDuty.treasurer) == true` và `canManageFund == true`.
  - `hạ cấp thì sửa không có quyền nằm lại trên máy`: B bị đổi từ `manager` sang `member`, rồi sửa một người trên cây. Server không nhận. Trạng thái không phải `error`.
  - `thành viên mới hiện trong danh sách họ`: B vào họ thì A có `cm_<uidB>` trong `spaceSettings(AppSpace.clan).members` với nhãn `"Thành viên họ"`.
  - `thành viên và viewer tự đổi tên`: B (`viewer`) đổi tên `userProfile.fullName` (cả online lẫn offline lúc mở lại) → `clans/{cid}/members/{uidB}.name` cập nhật và máy khác thấy tên mới.
- [ ] **Step 2:** Chạy test. Mong đợi FAIL.
- [ ] **Step 3:** Viết theo Interfaces. Engine họ dùng `canWriteItem: (c, b, a) => clanCanWriteItem(state.clanRole, c, b, a)`.
- [ ] **Step 4:** Chạy test và toàn bộ `flutter test`. Mong đợi PASS.
- [ ] **Step 5:** Commit `Đồng bộ họ: quyền theo cấp, nhiệm vụ và chi`.

### Task 9: Luật Firestore cho họ và test luật

**Files:**
- Modify: `firebase/firestore.rules`
- Create: `firebase/tests/clan_rules.test.ts` (dùng lại helper của `rules.test.ts`; tách helper ra `firebase/tests/helpers.ts` nếu cần)
- Check: `firebase/tests/rules.test.ts` (vẫn qua nguyên vẹn)

**Luật:**
- Hàm dùng chung: `clanMemberPath(cid, uid)`, `isClanMember(cid)`, `clanLevel(cid)`, `hasDuty(cid, d)` (admin hoặc `d in duties`), `myBranch(cid)`, `myPerson(cid)`.
- **`clans/{cid}`:**
  - Đọc: thành viên (`isClanMember(cid)`).
  - Tạo: cùng lô với `clans/{cid}/members/{mình}` có `level == 'admin'`.
  - Sửa: admin.
  - Xoá: không ai (`false`).
- **`clans/{cid}/members/{uid}`:**
  - `get`: `isClanMember(cid) || (signedIn() && uid == request.auth.uid)`. `list`: `isClanMember(cid)`.
  - `create, update` bởi `admin`: cấp hợp lệ `admin|manager|member|viewer`, `duties` chỉ gồm `treasurer|scholarship|secretary|rites`.
  - **Tự đổi tên của mình** (khớp rule của nhà ở `families/{fid}/members/{uid}`): `isClanMember(cid) && uid == request.auth.uid && request.resource.data.diff(resource.data).affectedKeys().hasOnly(['name', '_by', '_at']) && request.resource.data.name is string && request.resource.data.name.trim().size() > 0`.
  - Tạo lúc lập họ: cùng lô tạo `clans/{cid}` với `level == 'admin'`.
  - Vào bằng mã (`clanInvites`): `level == presetLevel`, `presetLevel` phải là `member` hoặc `viewer`. Nếu mã có `targetPersonId` thì `personId` phải khớp. Các khoá chỉ được nằm trong danh sách cho phép.
  - Tự xoá mình được (rời họ).
- **`clans/{cid}/{coll}/{docId}`:** theo bảng quyền ở Task 8. Cụ thể với `fundEntries`:
  - Không có `delete`.
  - Sửa chỉ khi `diff().affectedKeys().hasOnly(['confirmed','confirmedBy','_by','_at']) && request.resource.data.confirmed == true`.
  - Tạo khoản `in` chưa xác nhận chỉ khi đợt quỹ chưa đóng (`get` đợt quỹ).
- **`clanInvites/{code}`:**
  - `get`: người đã đăng nhập. `list`: không ai (`false`).
  - Tạo: `admin` hoặc `manager` của họ đó, `uses == 0`.
  - Sửa: chỉ tăng `uses` lên 1, cùng lô với `clans/{cid}/members/{mình}`.
  - Xoá: người tạo hoặc `admin`.
- **`users/{uid}`:**
  - `read, delete`: `signedIn() && uid == request.auth.uid`.
  - `create, update`: `signedIn() && uid == request.auth.uid && request.resource.data.keys().hasOnly(['familyId', 'clanId', '_by', '_at'])`:
    - nếu `'familyId' in request.resource.data && request.resource.data.familyId != null`: `request.resource.data.familyId is string && existsAfter(memberPath(request.resource.data.familyId, uid))`;
    - nếu `'clanId' in request.resource.data && request.resource.data.clanId != null`: `request.resource.data.clanId is string && existsAfter(clanMemberPath(request.resource.data.clanId, uid))`;
    - phải còn ít nhất một trường `familyId` hoặc `clanId` là `string` khác rỗng (muốn xoá cả hai thì dùng `delete`).
- Mọi luật cũ của `families/` và `invites/` giữ nguyên.

- [ ] **Step 1:** Viết test luật:
  - **Người ngoài:** không đọc được `clans/C1/clanPersons`. Thành viên nhà F1 mà không ở họ C1 cũng không đọc được.
  - **Thành viên họ:** đọc được cây. Không ghi được `clanPersons` của người khác. Sửa được `phone` của chính mình, không sửa được `parentId` của chính mình. Tự sửa `name` của chính mình trên `clans/C1/members/{uid}` (từ chối tên rỗng/khoảng trắng hoặc đổi kèm `level`/`duties`).
  - **Biên tập chi:** ghi được người có `branchKey == 'chi 2'`. Không ghi được người `chi 3`. Không chuyển được người từ `chi 3` sang `chi 2`.
  - **Thư ký:** ghi được người mọi chi.
  - **Quỹ:**
    - Thành viên tạo được khoản `in` chưa xác nhận. Không tạo được khoản đã xác nhận, khoản `out`, hay khoản vào đợt đã đóng.
    - Thủ quỹ xác nhận được. Không đổi được `amount`. Không đặt lại được `confirmed: false`.
    - Không ai xoá được, kể cả admin.
  - **Khuyến học:** thành viên tạo được hồ sơ của mình, không duyệt được. Ban khuyến học duyệt được.
  - **Nhiệm vụ:** thành viên không tự thêm `treasurer` vào `duties` của mình. Admin thêm được.
  - **Vào họ:** mã hợp lệ thì tự thêm mình được với cấp `member`. Không tự đặt `admin` hay `manager`. Mã `viewer` mà đặt `member` thì bị chặn. Mã hết hạn thì bị chặn.
  - **`users/{uid}`:** thêm `clanId` mà vẫn giữ `familyId` được; xoá `familyId: null` mà giữ `clanId` được; xoá `clanId: null` mà giữ `familyId` được; đặt cả hai `null` bằng `update` bị chặn; `clanId` của họ mình không thuộc bị chặn.
  - Test luật cũ (`rules.test.ts`) vẫn qua.
- [ ] **Step 2:** Chạy `cd /home/antigravity/chuotbeo8x/family-hub/firebase && npm test`. Mong đợi FAIL. Nếu máy không có Java để chạy emulator thì ghi rõ trong PROGRESS và báo người dùng. Không bỏ qua bước này mà không báo.
- [ ] **Step 3:** Viết luật.
- [ ] **Step 4:** Chạy test. Mong đợi PASS. So lại từng dòng của bảng quyền Task 8 với luật. Test `clan_permissions_test.dart` và test luật phải có cùng các trường hợp.
- [ ] **Step 5:** Commit `Đồng bộ họ: luật Firestore theo cấp, nhiệm vụ và chi`.

### Task 10: Màn hình: tạo họ, vào họ, mã mời, rời họ

**Files:**
- Create: `mobile/lib/features/settings/presentation/clan_cloud_section.dart`
- Modify:
  - `mobile/lib/features/settings/presentation/settings_screen.dart`: gắn `ClanCloudSection` vào **Tab 2 (`Không gian`)** khi `_editingSpace == AppSpace.clan` (ngay đầu danh sách Dòng họ khi `CloudScope.maybeOf(context) != null`), nối `showSpaceMemberEditor` đổi cấp/nhiệm vụ/chi qua `CloudClanService` khi đã gắn họ, dùng `isAnyCloudBound` trong `_blockSampleWhileCloud`.
  - `mobile/lib/features/settings/presentation/account_sync_section.dart`: `_signOut` gọi `cloud.signOutAndClear()`; `reSignInExpiredSession` khởi động lại cả `cloud.sync` (nếu có `cloudFamilyId`) và `cloud.clanSync` (nếu có `cloudClanId`).
  - `mobile/lib/features/settings/presentation/clan_roles.dart`: `showClanDutySheet` gọi `CloudClanService.setMemberDuties` khi `state.isClanCloudBound` với thành viên `cm_*`.
  - `mobile/lib/features/hub/presentation/clan_start.dart` (`ClanStartPanel` & `showCreateClanForm`) và `mobile/lib/features/onboarding/presentation/account_identity_sheets.dart` (`showRedeemInviteSheet`):
    - Khi `state.isExploreMode`, chạm nút tạo/vào họ trên máy chủ hỏi thoát dùng thử trước qua `exitExploreFromUi(context, state)`.
    - Khi có `CloudScope` và đã đăng nhập Firebase (không ở Dùng thử): `showCreateClanForm` tạo họ trên máy rồi gọi `cloud.clan.createClan(user)` (nếu chưa gắn họ); nhập mã họ 6 ký tự trên máy chủ gọi `cloud.clan.joinClanWithCode(user, code)` (giữ nguyên mã cục bộ `CL-XXXX` qua `redeemInviteCode` khi không có cloud / mã nội bộ).
  - `mobile/lib/features/hub/presentation/space_hub_screen.dart`: nút "Tài khoản" / "Đăng nhập" ở Sổ Cá Nhân kiểm tra `state.isAnyCloudBound`.
  - Giữ nguyên `OnboardingScreen` với 4 lựa chọn (có Firebase) / 2 lựa chọn (không có Firebase), không nhồi luồng lập họ vào màn chào (DEC-001).
  - Giữ nguyên `AccountSyncSection` ở Tab 0 (`Ứng dụng`) và Tab 1 (`Cá nhân`) của `SettingsScreen`.
- Test: `mobile/test/sync/clan_flow_test.dart`

**Interfaces:**
- Consumes: `CloudClanService`, `SyncEngine.status` của engine họ, `CloudServices.signOutAndClear()`.
- **Mục "Dòng họ trên máy chủ" (`ClanCloudSection`) trong Cài đặt → Không gian → Dòng họ:**
  - Chế độ Dùng thử (`state.isExploreMode`): hiện nút thoát dùng thử (`exitExploreFromUi`), không cho lập/vào họ trên máy chủ.
  - Chưa đăng nhập Firebase (`user == null` hoặc `cloudSessionExpired`): nút `"Đăng nhập để đồng bộ dòng họ"` (gọi `signInForCloud`) hoặc `"Đăng nhập lại"` (`reSignInExpiredSession`).
  - Đã đăng nhập, chưa gắn họ trên máy chủ (`!state.isClanCloudBound`):
    - Nếu đã có họ trên máy (`state.hasClan`): nút `"Lập dòng họ trên máy chủ"` (`cloud.clan.createClan(user)`).
    - Nút `"Vào họ bằng mã mời"` (mở `openFullScreenForm` nhập mã, gọi `cloud.clan.joinClanWithCode(user, code)`).
  - Đã gắn họ trên máy chủ (`state.isClanCloudBound`):
    - Hiện tên họ, cấp (`Quản trị viên số` / `Biên tập viên chi` / `Thành viên họ` / `Chỉ xem`), nhiệm vụ (`Thủ quỹ`, `Ban khuyến học`, `Thư ký gia phả`, `Ban lễ nghi`), trạng thái đồng bộ (`syncStatusText` + nút `"Thử lại"` khi lỗi/tắt và phiên chưa hết hạn).
    - `"Tạo mã mời họ"`: chỉ `admin` hoặc `manager` thấy. Chọn sẵn cấp `"Thành viên họ"` hoặc `"Chỉ xem"`, hiện mã, hạn dùng, nút chia sẻ (`SharePlus`).
    - `"Rời dòng họ"`: nút viền đỏ (`hubDangerOutlinedStyle`). Hỏi lại bằng `showHubDialog(..., danger: true)` với câu `"Dữ liệu dòng họ trên máy này sẽ được xoá. Gia đình và mục Cá nhân giữ nguyên."`
- **Câu báo theo `JoinResult`** (cùng kiểu với nhà):
  - `notFound`: `"Không có mã này. Kiểm tra lại."`
  - `expired`: `"Mã đã hết hạn. Xin người mời mã mới."`
  - `used`: `"Mã đã dùng hết lượt."`
  - `alreadyMember`: `"Bạn đã ở trong họ này."`
- Sửa bị luật chặn (trạng thái `error` có lỗi quyền): báo `"Bạn chưa có quyền sửa mục này. Thay đổi chỉ nằm trên máy."`
- **Quy chuẩn giao diện:** dùng `HubButton`, `HubChoiceChips`, `openFullScreenForm`, `showHubSnackBar`, `showHubDialog`, `showHubActionSheet`; không emoji, không chữ xuống dòng ở chế độ người cao tuổi, không điền sẵn giá trị giả.

- [ ] **Step 1:** Viết widget test với `FakeAuthService` và `MemoryBackend`:
  - `lập họ`: vào Cài đặt → Tab Không gian → chọn Dòng họ, tạo họ hoặc bấm `"Lập dòng họ trên máy chủ"`. Server có `clans/*`, mục hiện `"Quản trị viên số"`.
  - `mã sai`: nhập mã sai thì thấy `"Không có mã này. Kiểm tra lại."`
  - `thành viên không thấy nút tạo mã`.
  - `rời họ giữ nhà`: bấm `"Rời dòng họ"`, máy hỏi lại, xác nhận. Tab Dòng họ trở về trạng thái chưa có họ, việc nhà và `cloudFamilyId` vẫn còn.
  - `đang Dùng thử bị chặn lập họ`: ở `isExploreMode`, bấm lập/vào họ trên máy chủ nhắc thoát dùng thử trước.
  - `chế độ người cao tuổi`: các nút không xuống dòng.
- [ ] **Step 2:** Chạy test. Mong đợi FAIL.
- [ ] **Step 3:** Viết `ClanCloudSection` và cập nhật các màn liên quan theo Interfaces.
- [ ] **Step 4:** Chạy test và toàn bộ `flutter test`. Mong đợi PASS.
- [ ] **Step 5:** Commit `Đồng bộ họ: màn tạo họ, vào họ, mã mời, rời họ`.

### Task 11: Nối vào app, Firestore thật, tài liệu, thử trên máy

**Files:**
- Modify:
  - `mobile/lib/core/cloud/cloud_scope.dart`: `CloudServices` thêm `clan` (`CloudClanService`), `clanSync` (`SyncEngine`), và `Future<void> signOutAndClear()` (phối hợp xoá phiên đồng bộ cả nhà lẫn họ rồi gọi `state.clearAllAccountData()`); `migrateSyncKeys` nhận cả `cloudFamilyId` lẫn `cloudClanId` (nếu có).
  - `mobile/lib/main.dart`: khởi tạo `clanSync` + `clan` trong `_buildCloudServices`; `migrateSyncKeys` truyền cả `state.cloudFamilyId` và `state.cloudClanId`; `_FamilyHubShellState` dùng `state.isAnyCloudBound` cho `userChanges` và `_verifyCloudSession`; `_resumeSync()` gọi khôi phục nhà (`cloudFamilyId`) và họ (`cloudClanId`).
  - `mobile/lib/features/onboarding/presentation/onboarding_screen.dart`: khi đăng nhập ở `_signInFlow`, sau `enterFamily` (hoặc khi chưa có nhà nhưng đã có họ trên `users/{uid}`) gọi `cloud.clan.resumeClan(outcome.user)` (và nếu chỉ có họ chưa có nhà thì vẫn cho vào lại đúng trạng thái).
  - `docs/PROGRESS.md`, `README.md`, `docs/plans/product_decisions_log.md` (ghi "Đã làm" dưới DEC-003, DEC-007, DEC-008).
- Test: `mobile/test/sync/firestore_remote_store_test.dart`: chạy thêm kịch bản quỹ và gia phả với `fake_cloud_firestore`. `mobile/test/sync/clan_resume_test.dart`.

- [ ] **Step 1:** Viết test hỏng:
  - `mở lại app thì vào lại họ`: tạo họ, huỷ dịch vụ, tạo lại với cùng kho và cùng `AuthUser`. `resumeClan` trả `true`, và `clanSync` chạy với đúng `clanId` (cả khi có nhà lẫn khi chỉ có họ).
  - `đăng xuất xoá sạch toàn bộ tài khoản trên máy`: sau `cloud.signOutAndClear()`, cả dữ liệu nhà, họ, Cá nhân, Két (cả tệp trên đĩa và PIN), cây gia phả + history, hồ sơ, `storageKey`, `demoStorageKey`, shadow và `sync_member_name_*` của cả `fid` lẫn `cid` đều bị xoá sạch, `needsOnboarding == true` (trên server giữ nguyên cả nhà và họ).
  - `rời một bên giữ nguyên bên kia qua CloudServices`: gắn cả nhà và họ, rời họ vẫn mở lại được nhà; rời nhà vẫn mở lại được họ.
  - `mở app lúc mất mạng có shadow họ cũ`: như 1.5 Task 4, nhưng cho họ.
  - Kịch bản ở Task 4 và Task 5 chạy được với `FirestoreRemoteStore` trên `fake_cloud_firestore`.
- [ ] **Step 2:** Chạy test. Mong đợi FAIL.
- [ ] **Step 3:** Nối dịch vụ. Triển khai luật: `firebase deploy --only firestore:rules`, chỉ khi người dùng cho phép.
- [ ] **Step 4:** Chạy toàn bộ `flutter test` và `cd firebase && npm test`. Mong đợi PASS.
- [ ] **Step 5:** Khi người dùng cho phép, build APK. Người dùng thử trên hai điện thoại:
  - Máy A lập họ, tạo mã. Máy B vào họ bằng mã và thấy cây.
  - A sửa cụ X, B sửa cụ Y cùng lúc. Cả hai máy thấy đủ.
  - B tự đổi tên trong Hồ sơ cá nhân. A thấy tên mới của B.
  - B bấm "Tôi đã chuyển khoản". A (thủ quỹ) xác nhận. Tổng ở hai máy bằng nhau.
  - Bật chế độ máy bay trên B, thêm hồ sơ khuyến học, tắt chế độ máy bay. A thấy hồ sơ.
  - B rời họ. Cây họ trên B mất, gia đình và Két của B vẫn còn.
  - A đăng xuất. Máy A trống hoàn toàn về màn chào; dữ liệu trên server vẫn nguyên.
- [ ] **Step 6:** Cập nhật `PROGRESS.md`, `README.md`, `product_decisions_log.md`. Commit `Đồng bộ họ: nối vào app, tài liệu`.

---

## Không làm trong phần 2

- Ghép nhánh giữa hai họ qua máy chủ (DEC-004, mã ghép trực tiếp). `mergeSnapshots` vẫn chỉ ở máy: hoàn tác trên máy ghép sinh ra thao tác người bình thường.
- Một tài khoản ở nhiều họ. Chỉ đồng bộ họ đang gắn (`cloudClanId`). Các họ khác trong `spaceInstances` vẫn chỉ ở máy.
- Ảnh (`portraitPath`, `burialPhotoPath`, `receiptPath`, `photoPath`): gửi đường dẫn như phần 1. Máy khác hiện ảnh thay thế. Ảnh thật làm ở phần 4.
- Ẩn số điện thoại bằng luật: giữ ở giao diện như hiện nay (Task 2).
- Kế thừa quyền quản trị (DEC-009) và thông báo đẩy: phần 3.

### Critical Files for Implementation
- `/home/antigravity/chuotbeo8x/family-hub/mobile/lib/core/sync/sync_engine.dart`
- `/home/antigravity/chuotbeo8x/family-hub/mobile/lib/core/sync/sync_routes.dart`
- `/home/antigravity/chuotbeo8x/family-hub/mobile/lib/core/cloud/cloud_family_service.dart`
- `/home/antigravity/chuotbeo8x/family-hub/mobile/lib/core/cloud/cloud_scope.dart`
- `/home/antigravity/chuotbeo8x/family-hub/mobile/lib/features/genealogy/data/genealogy_state.dart`
- `/home/antigravity/chuotbeo8x/family-hub/mobile/lib/core/state/app_state.dart` (quyền & `myPersonId` ~3889–4276, `clearAllAccountData` ~4789–4809, hồ sơ & quyền cây ~5806–6375, khuyến học ~11605–11894 & ~12542–12602, quỹ họ ~11961–12300, `toJson`/`_applyJson` ~13656–13999)
- `/home/antigravity/chuotbeo8x/family-hub/mobile/lib/features/settings/presentation/settings_screen.dart`
- `/home/antigravity/chuotbeo8x/family-hub/firebase/firestore.rules`

## Những điều tôi phát hiện khi tìm hiểu code (cần biết trước khi làm)

- **Nền tảng đã có sẵn trên `main` (`a7c71a3`):** cả Phần 1.5 (`upsertOnly`, `familySubKey`, `retiredFromFamily`, `members` watch + `CloudMemberInfo`, kho `family_hub_sync.db`) và nhánh Tài khoản & Hồ sơ (`myPersonId`, tách `family_hub_demo`, `GenealogyState()` khởi tạo rỗng, `linkMyGenealogyMember` chỉ nối mã, `clearAllAccountData()` xoá sạch khi đăng xuất, `AccountSyncSection` ở Tab 0 & 1 của Cài đặt, màn chào 4 lựa chọn, tự sửa tên qua `members/{uid}.name`) đều đã gộp xong.
- **Tình trạng hiện tại của các khoá quỹ, khuyến học và sửa cây:**
  - `fundCampaigns`, `fundEntries`, `scholarshipRounds`, `scholarshipSubmissions` không có `spaceOwner` (`clan_fund_models.dart`, `care_models.dart`) và đã được chuyển sang `SyncScope.clan` + `retiredFromFamily` ở phần 1.5.
  - `ScholarshipAward` (`app_state.dart:1655-1758`) **đã có** `spaceOwner` (mặc định `AppSpace.clan`, `toJson` ghi `'spaceOwner': spaceOwner.name`), nhưng `sync_routes.dart:139` vẫn để `defaultScope: _f`. Task 1 chuyển `scholarshipAwards` sang `SyncScope.clan` + `retiredFromFamily` (cập nhật `clan_routes_migration_test.dart`) để `families/` không tải/theo dõi và không sinh `DeleteOp`.
  - `TreeChangeRequest` (`inbox_models.dart:749-816`) không có `spaceOwner` và hiện là `SyncRoute('treeChanges', _l, RouteShape.singleDoc)` (`sync_routes.dart:84`). Task 1 chuyển sang `SyncRoute('treeChanges', _c, RouteShape.list)`.
  - `r.familySubKey` đang được dùng ở `sync_routes.dart`, `sync_diff.dart`, `sync_engine.dart`, `sync_routes_test.dart` và `app_state.dart:4179`; khi đổi sang `spaceSubKey` cần đổi đồng loạt các chỗ này.
- **Gia phả** là `GenealogyState` (`mobile/lib/features/genealogy/data/genealogy_state.dart`), không nằm trong `lib/core/state`. Các điểm cần lưu ý:
  - `childrenIds` được lưu trùng với `parentId`, nên dễ bị đè khi hai máy cùng sửa.
  - `GenealogyState()` mặc định rỗng (`egoMemberId = ''`); cây mẫu `m1`… và `egoMemberId = 'm5'` chỉ dùng trong `GenealogyState.sample()` (chế độ Dùng thử).
  - `loadFromJson` bỏ qua danh sách người rỗng.
  - Lịch sử `TreeEdit` chưa có `id`.
  - `_onGenealogyChanged` hiện chỉ lưu xuống máy chứ chưa phát `_localChanges` để đồng bộ.
  - Cây trộn cả phía nội, phía ngoại (`side`) và người thân gia đình thêm lúc khởi tạo.
- **Nhiệm vụ thật** là `ClanDuty { treasurer, scholarship, secretary, rites }`. "Trưởng chi" là chức danh danh dự (`traditionalTitle`), không phải quyền. Quyền theo chi là cấp `manager` ("Biên tập viên chi"), với chi so qua `_normBranch`. Vì luật Firestore không chuẩn hoá được chuỗi, kế hoạch lưu sẵn `branchKey`.
- **`CloudMemberInfo` và `accessLevelOfCloud`:** `CloudMemberInfo.fromDoc` hiện chỉ giữ `'admin'`/`'senior'` (còn lại quy về `'member'`), và `accessLevelOfCloud` chỉ map 2 cấp cho nhà (`admin`/`member`). Khi mở rộng sang họ (4 cấp `admin`/`manager`/`member`/`viewer`), phải tách riêng phần map cấp của họ và bổ sung `duties`, `branchKey` vào `CloudMemberInfo`.
- **Cô lập `users/{uid}` và `AuthAccount`:** `CloudFamilyService` hiện ghi đè `users/{uid}` không có `merge: true` và `leaveFamily` gửi `DeleteOp(_users, uid)`; `unbindCloudIdentity` gọi `copyWith(clearCloud: true)` xoá luôn `cloudUid`; `main.dart` chỉ kiểm tra `isCloudBound` (tức `cloudFamilyId != null`). Tất cả các điểm này được sửa ở Task 7 & Task 11 để nhà và họ hoàn toàn độc lập khi rời một bên, trong khi `signOutAndClear` xoá sạch cả hai.
- **Quyền trên máy:** `canEditTreePerson`, `canManageFund`, `canReviewScholarship`, `canEditHeritage(clan)` và `canPostToChannel(clanBroadcast)` đều nằm trong `app_state.dart`. Bảng quyền ở Task 8 đã khớp với các hàm này.
- **Vào họ hiện nay** chỉ chạy trên máy (`redeemInviteCode`, `SpaceInvite.spaceType == clan`) và có logic khớp hồ sơ theo DEC-003 (giống `linkMyGenealogyMember` chỉ nối mã). Kế hoạch giữ logic khớp đó, và thêm `clanInvites/{code}` trên server.
