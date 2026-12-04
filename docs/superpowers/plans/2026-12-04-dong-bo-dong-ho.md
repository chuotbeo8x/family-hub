# Đồng bộ Firebase, phần 2: Dòng họ — Kế hoạch triển khai

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Mục tiêu:** Người trong cùng một họ dùng chung gia phả, quỹ họ, khuyến học, lời mời và tin của họ trên nhiều điện thoại. Mất mạng vẫn dùng được. Hai người sửa hai cụ khác nhau thì không đè nhau. Tiền quỹ không bao giờ lệch.

**Cách làm:**
- Giữ nguyên kiến trúc phần 1: `FamilyHubState` + `SyncEngine` so bản đã gửi (shadow) với bản mới, `RemoteStore`.
- `SyncEngine` được dùng cho một "không gian". Chạy hai bản cùng lúc: một cho nhà (`families/{fid}`) như cũ, một cho họ (`clans/{cid}`).
- Gia phả không còn là một khối JSON. Trên server mỗi người là một document, mỗi quan hệ là một document. `childrenIds` không gửi lên, máy tự tính lại từ `parentId`.
- Sổ quỹ chỉ thêm, không xoá. Sửa duy nhất được phép là thủ quỹ xác nhận khoản đang chờ. Tổng tiền luôn tính lại từ các khoản.
- Quyền trên server đọc từ `clans/{cid}/members/{uid}`: cấp (`admin`/`manager`/`member`/`viewer`), nhiệm vụ (`duties`) và chi (`branchKey`). Luật Firestore và bộ lọc trên máy dùng cùng một bảng.

**Công nghệ:** Flutter, `cloud_firestore`, `flutter_test`, `MemoryRemoteStore`. Luật test bằng Firebase Emulator và `@firebase/rules-unit-testing` (như phần 1).

**Spec:** "Các phần sau / Phần 2" trong `docs/superpowers/plans/2026-12-04-dong-bo-firebase.md`, cùng DEC-002 (cấp quyền và nhiệm vụ), DEC-003 (vào họ chỉ bằng mã), DEC-006 (riêng tư), DEC-007 (gia phả không âm thầm mất dữ liệu), DEC-008 (sổ quỹ không xoá) trong `docs/plans/product_decisions_log.md`.

## Cần bạn quyết định

1. **Ai được cấp mã vào họ, và vào bằng mã có cần duyệt thêm không?**
   Đề xuất: Quản trị viên số và Biên tập viên chi cấp mã (giống `canInviteIn(AppSpace.clan)` hiện nay). Có mã hợp lệ là vào luôn với cấp "Thành viên họ" (hoặc "Chỉ xem" nếu mã đặt sẵn như vậy), không qua bước duyệt. Quản trị hạ cấp hoặc xoá được sau đó.
2. **Người trong nhà có tự động vào họ khi một người trong nhà vào họ không?**
   Đề xuất: Không. Mỗi tài khoản tự nhập mã. Mã của họ dùng được nhiều lần (mặc định 30 lượt, 14 ngày) để gửi một lần vào nhóm Zalo của nhà. Lý do: luật server chỉ cần kiểm từng người, và một người có thể ở nhà này nhưng thuộc họ khác (nội/ngoại).
3. **Phần nào của cây trên máy được gửi lên họ?** Hiện cây trên máy có cả phía nội, phía ngoại và người do onboarding thêm vào.
   Đề xuất: Chỉ gửi người có `side` là `PATERNAL`, `SELF`, `SPOUSE`. Người phía ngoại (`MATERNAL`) chỉ ở trên máy. Nếu họ đang dùng là họ ngoại (`spaceSettings.clan.clanSide == 'ngoai'`) thì đảo lại: gửi `MATERNAL`, `SELF`, giữ `PATERNAL` trên máy.

Kế hoạch dưới đây viết theo các đề xuất này. Nếu bạn chọn khác, chỉ cần sửa Task 2 (câu 3), Task 7 và Task 9 (câu 1, 2).

## Global Constraints

- **Điều kiện trước:** phần 1.5 Task 2 đến Task 5 đã xong và đã merge. Phần 2 dùng `upsertOnly`, `familySubKey`, cách nghe `members` và kho `family_hub_sync.db` của phần 1.5.
- App phải chạy đủ khi không có Firebase, khi mất mạng, khi chưa vào họ nào. Toàn bộ test cũ phải qua.
- Không bao giờ gửi lên `clans/...`:
  - dữ liệu Cá nhân, Két, `sosLog`, `appSettings`, `authAccount`;
  - dữ liệu chỉ của nhà (mọi bản ghi phạm vi `family`);
  - `mergeSnapshots`, `genealogy.egoMemberId`;
  - dữ liệu dùng thử và cây mẫu (`m1`… của `GenealogyState`).
- Không bao giờ gửi dữ liệu họ vào `families/...`. Riêng `fundCampaigns`, `fundEntries`, `scholarshipRounds`, `scholarshipSubmissions` hiện **đang** đi vào nhà vì thiếu `spaceOwner`. Task 1 sửa chỗ này mà không xoá dữ liệu trên máy nào.
- Đường dẫn: `clans/{clanId}/{collection}/{docId}`. Mã họ có dạng `c_` + 20 ký tự. Shadow lưu ở `sync_shadow_{clanId}` trong `family_hub_sync.db`.
- Mỗi lần đọc trong luật (`get`) đều tốn tiền. Mỗi luật ghi chỉ được đọc thêm tối đa 2 document.
- Chữ trên giao diện: tiếng Việt đơn giản, không emoji, nút xoá viền đỏ, chữ chế độ người cao tuổi không xuống dòng.
- Không chạy `dart format` trên file cũ. `flutter analyze lib` không thêm cảnh báo mới. Chỉ commit khi `flutter test` báo "All tests passed".
- Footer commit: `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` và `Claude-Session: https://claude.ai/code/session_01GHXHECvfn3ahMhTavREWzd`.

## Review Focus

1. **Hai người sửa hai người khác nhau trên cây:** cả hai thay đổi đều còn. **Hai người cùng thêm con cho một cụ:** cụ có đủ cả hai con, vì `childrenIds` được tính lại chứ không gửi lên. Test ở Task 5.
2. **Tiền quỹ:** hai thủ quỹ cùng ghi, cùng xác nhận, cùng huỷ một khoản thì tổng ở hai máy vẫn bằng nhau và đúng. Không có `DeleteOp` nào trên `fundEntries`. Sổ quỹ không sửa được số tiền, kể cả khi gọi Firestore trực tiếp. Test ở Task 4 và Task 9.
3. **Dữ liệu quỹ và khuyến học đã lỡ vào `families/`:** sau khi nâng cấp, máy cũ và máy mới đều không mất khoản nào. Bản mới không gửi `DeleteOp` vào nhà cho các khoản này. Test ở Task 1.
4. **Quyền theo nhiệm vụ và chi:** Biên tập viên chi không ghi được người chi khác. Thành viên thường không tự đổi cấp hay nhiệm vụ của mình. Phần sửa không có quyền chỉ nằm trên máy, không làm hỏng cả lô gửi. Test ở Task 8 và Task 9.
5. **Rời họ hoặc đăng xuất:** dữ liệu họ bị xoá khỏi máy. Dữ liệu nhà, Cá nhân và người phía ngoại trên cây vẫn còn. Test ở Task 7.

---

## Cấu trúc file

| File | Việc |
|---|---|
| `mobile/lib/core/sync/sync_routes.dart` | Bật phạm vi `clan`, thêm route ảo của gia phả, đổi phạm vi mặc định của quỹ và khuyến học |
| `mobile/lib/core/sync/genealogy_projection.dart` (mới) | Tách cây thành người, quan hệ, lịch sử. Ghép lại khi nhận từ server |
| `mobile/lib/core/sync/sync_space.dart` (mới) | `SyncSpaceConfig` cho nhà và họ: đường gốc, phạm vi, cách chiếu dữ liệu, cách áp dữ liệu nhận về |
| `mobile/lib/core/sync/sync_engine.dart` | Chạy theo `SyncSpaceConfig`, thêm bộ lọc quyền theo từng bản ghi |
| `mobile/lib/core/sync/clan_permissions.dart` (mới) | `clanCanWriteItem` dùng chung cho bộ lọc trên máy, khớp với luật |
| `mobile/lib/core/cloud/cloud_clan_service.dart` (mới) | Tạo họ, mã mời họ, vào họ, rời họ, đổi cấp và nhiệm vụ |
| `mobile/lib/core/state/app_state.dart` | Hàm nối: áp gia phả từ xa, gắn danh tính họ, xoá dữ liệu họ, quyền theo server |
| `mobile/lib/features/genealogy/data/genealogy_state.dart` | `TreeEdit.id`, `rebuildChildren()`, nạp từng phần |
| `mobile/lib/core/state/identity_models.dart` | `AuthAccount.cloudClanId`, `cloudClanLevel`, `cloudClanDuties`, `cloudClanBranchKey` |
| `mobile/lib/features/settings/presentation/clan_cloud_section.dart` (mới) | Mục "Dòng họ trên máy chủ" trong Cài đặt |
| `firebase/firestore.rules`, `firebase/tests/clan_rules.test.ts` | Luật họ và test luật |

---

### Task 1: Bảng định tuyến cho Dòng họ

**Files:**
- Modify: `mobile/lib/core/sync/sync_routes.dart`, `mobile/lib/core/sync/sync_engine.dart` (`_projectFamily`, chỗ tính `DeleteOp` cho nhà)
- Test: `mobile/test/sync/sync_routes_test.dart` (thêm nhóm), `mobile/test/sync/clan_routes_migration_test.dart`

**Interfaces:**
- Produces:
  - `const clanVirtualRoutes = <String, SyncRoute>{'clanPersons': ..., 'clanEdges': ..., 'treeEdits': ...};`. Đây là các khoá không có trong `toJson()`. Task 2 sinh ra chúng từ `genealogy`.
  - Đổi `familySubKey` (của 1.5) thành `spaceSubKey`. Khi bật, khoá con được chọn bằng tên phạm vi đang đồng bộ: `'family'` hoặc `'clan'`. Áp cho `spaceSettings` và `categoryBudgets`.
  - Đổi `defaultScope` sang `SyncScope.clan` cho `fundCampaigns`, `fundEntries`, `scholarshipRounds`, `scholarshipSubmissions`. `fundEntries` dùng thêm `upsertOnly: true`.
  - Thêm `treeChanges` (list, mặc định clan).
  - `const retiredFromFamily = {'fundCampaigns', 'fundEntries', 'scholarshipRounds', 'scholarshipSubmissions'};`. Với các khoá này, engine của nhà bỏ chúng khỏi shadow mà không sinh `DeleteOp`. Nhận xoá từ `families/` cho chúng thì bỏ qua.
  - `SyncRoutes.forScope(SyncScope s) → List<SyncRoute>`: các route có thể có bản ghi thuộc `s`.
- Vẫn chỉ ở máy: `genealogy` (khoá thật), `mergeSnapshots`, `clanEnabled`, `persons` phần họ. Lý do không gửi `persons` phần họ: thông tin người trên cây đã nằm trong `clanPersons`, còn `PersonRecord` chứa số điện thoại riêng (DEC-006).

- [ ] **Step 1:** Viết test hỏng:
  - `bản ghi spaceOwner clan thuộc phạm vi clan`: `scopeOfItem(syncRoutes['tasks']!, {'spaceOwner':'clan'}) == SyncScope.clan`.
  - `quỹ và khuyến học mặc định thuộc họ`: `scopeOfItem(syncRoutes['fundEntries']!, {}) == SyncScope.clan`. Tương tự cho 3 khoá còn lại.
  - `forScope(clan) có fundEntries, scholarshipAwards, familyMessages, clanPersons; không có vaultDocs, medTakes`.
  - `spaceSubKey`: chiếu `spaceSettings` cho clan chỉ có khoá `'clan'`.
  - `nâng cấp không xoá quỹ trên máy cũ` (`clan_routes_migration_test.dart`): shadow nhà có sẵn `fundEntries` gồm 2 khoản. Engine nhà bản mới `flush()`. Kết quả: `backend` không nhận `DeleteOp` nào ở `families/F1/fundEntries`. Máy B (đang nghe nhà) vẫn còn 2 khoản. Shadow nhà không còn khoá `fundEntries`.
  - Test "không sót khoá" cũ vẫn qua.
- [ ] **Step 2:** Chạy `flutter test test/sync/sync_routes_test.dart test/sync/clan_routes_migration_test.dart`. Mong đợi FAIL.
- [ ] **Step 3:** Sửa bảng và `_projectFamily` theo Interfaces.
- [ ] **Step 4:** Chạy test vừa viết và toàn bộ `flutter test`. Mong đợi PASS.
- [ ] **Step 5:** Commit "Đồng bộ họ: bảng định tuyến, quỹ và khuyến học thuộc họ".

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
  - `TreeEdit` có thêm trường `id`. Bản ghi cũ không có `id` thì tạo id cố định bằng cách băm `atIso|personId|action`.
  - `GenealogyState.rebuildChildren()`: tính lại `childrenIds` của mọi người từ `parentId`. Giữ thứ tự cũ, con mới thêm vào cuối.
  - `GenealogyState.mergeRemote({List<Map>? persons, List<Map>? edges, List<Map>? edits, Set<String> removedPersons, Set<String> removedEdges})`:
    - Giữ `egoMemberId`.
    - Giữ người không thuộc phía của họ.
    - Không áp quy tắc "danh sách rỗng thì bỏ qua" như `loadFromJson`.
    - Gọi `rebuildChildren()` ở cuối.
  - `FamilyHubState.applyRemoteJson` nhận được khoá ảo `clanPersons`, `clanEdges`, `treeEdits`. Hàm chuyển chúng vào `genealogy.mergeRemote` và bật `_suppressGenealogyListener` trong lúc áp.
- Quy tắc riêng tư (DEC-006): chiếu giữ nguyên `phone`, vì luật không ẩn được từng trường. Việc ẩn số điện thoại trên máy người khác vẫn do giao diện làm như hiện nay. Ghi rõ điều này trong comment và trong PROGRESS.

- [ ] **Step 1:** Viết test hỏng:
  - `mỗi người một bản ghi, không có childrenIds`: cây có 3 người thì ra `clanPersons.length == 3`, không phần tử nào có khoá `childrenIds`, mỗi phần tử có `branchKey`.
  - `phía ngoại ở lại máy`: người `side: 'MATERNAL'` không có trong `clanPersons` khi `clanSide` là `''` hoặc `'noi'`. Khi `clanSide == 'ngoai'` thì có.
  - `mã quan hệ vợ chồng không phụ thuộc chiều`: `edgeDocId({from:a,to:b,type:SPOUSE}) == edgeDocId({from:b,to:a,type:SPOUSE})`.
  - `branchKeyOf('Chi 2 (Thứ)') == branchKeyOf('Chi 2')`.
  - `ghép từ xa tính lại con`: `mergeRemote` nhận 2 người có `parentId: 'p'` thì `findMember('p').childrenIds` có cả hai.
  - `ghép từ xa giữ người tôi và phía ngoại`: `egoMemberId` không đổi, người `MATERNAL` vẫn còn.
  - `xoá từ xa`: `removedPersons: {'x'}` thì không còn `x` và cạnh của `x`.
  - `TreeEdit cũ có id ổn định`: hai lần `fromJson` cùng dữ liệu cho cùng `id`.
- [ ] **Step 2:** Chạy test. Mong đợi FAIL.
- [ ] **Step 3:** Viết theo Interfaces.
- [ ] **Step 4:** Chạy test và toàn bộ `flutter test`. Mong đợi PASS.
- [ ] **Step 5:** Commit "Đồng bộ họ: tách gia phả thành từng người".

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
    static SyncSpaceConfig family();
    static SyncSpaceConfig clan({required String Function() clanSide});
  }
  typedef ItemWriteCheck = bool Function(String collection, Map<String, dynamic>? before, Map<String, dynamic>? after);
  SyncEngine({..., SyncSpaceConfig? space /* mặc định family() */, ItemWriteCheck? canWriteItem});
  Future<void> startSpace(String spaceId); // start(familyId:) gọi hàm này
  String? get spaceId;
  ```
  - `_projectFamily` trở thành `SyncSpaceConfig.family().project`.
  - Bản của họ chiếu các route có bản ghi thuộc `clan`, cộng `projectGenealogy(...)`.
  - `_writableOnly` thêm bước kiểm từng bản ghi:
    - Bản ghi (list hoặc mapOfDocs) mà `canWriteItem` trả `false` thì lấy lại bản trong shadow. Nếu shadow không có bản đó thì bỏ khỏi `after`.
    - Như vậy chỉ bản ghi đó nằm lại trên máy. Cả lô vẫn gửi được.
  - Hai engine dùng chung `deviceId` và `LocalKeyValueStore`. Mỗi engine có shadow, trạng thái và watch riêng.

- [ ] **Step 1:** Viết test hỏng. Dùng hai `FamilyHubState` A và B, chung một `MemoryBackend`, `clanId: 'C1'`:
  - `việc của họ sang máy kia`: A thêm việc `spaceOwner: clan` rồi `flush()`. B có việc đó. Document nằm ở `clans/C1/tasks`. Không có document nào ở `families/`.
  - `dữ liệu nhà không vào họ`: A thêm món đi chợ của nhà. Không có document nào dưới `clans/C1` chứa tên món đó.
  - `chạy song song với engine nhà`: A chạy cả engine nhà F1 và engine họ C1. Một việc nhà và một việc họ đi đúng chỗ. Shadow nằm ở hai khoá `sync_shadow_F1` và `sync_shadow_C1`.
  - `bản ghi không có quyền nằm lại trên máy`: `canWriteItem` chặn id `t2`. A thêm `t1` và `t2`, `flush()`. Server có `t1`, không có `t2`, trạng thái `synced` (không phải `error`).
  - `không lặp vòng`: B nhận thay đổi của A thì B gửi 0 thao tác.
  - Toàn bộ test hai máy cũ của nhà vẫn qua, không sửa test.
- [ ] **Step 2:** Chạy test. Mong đợi FAIL.
- [ ] **Step 3:** Tách cấu hình ra `SyncSpaceConfig`, thay `_projectFamily`, `_routes`, `_base`, `_family` bằng các trường của cấu hình. Thêm `canWriteItem` vào `_writableOnly`.
- [ ] **Step 4:** Chạy test và toàn bộ `flutter test`. Mong đợi PASS.
- [ ] **Step 5:** Commit "Đồng bộ: một bộ đồng bộ cho nhà hoặc họ".

### Task 4: Sổ quỹ họ chỉ thêm, không lệch tiền

**Files:**
- Modify: `mobile/lib/core/state/app_state.dart` (các chỗ tạo id `fe_…` và `fund_…`, khoảng 10813–11000)
- Test: `mobile/test/sync/clan_fund_sync_test.dart`

**Interfaces:**
- Consumes: `upsertOnly` của `fundEntries` (Task 1), engine họ (Task 3).
- Produces:
  - Hàm private `String _newFundId(String prefix)`: tạo id từ microsecond và 6 ký tự ngẫu nhiên, để hai máy không tạo trùng id. Id cũ giữ nguyên.
  - Bảo vệ trên máy: khi nhận `fundEntries` từ xa, nếu id đã có trên máy thì chỉ nhận `confirmed` và `confirmedBy`, và chỉ khi `confirmed` đổi từ false sang true. Mọi trường khác giữ bản trên máy. Nhận lệnh xoá thì bỏ qua.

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
- [ ] **Step 5:** Commit "Đồng bộ họ: sổ quỹ chỉ thêm, không lệch tiền".

### Task 5: Gia phả hai máy

**Files:**
- Modify: `mobile/lib/core/sync/sync_engine.dart` (đường áp khoá ảo), `mobile/lib/core/state/app_state.dart` (`localChanges` phát cả khi `genealogy` đổi)
- Test: `mobile/test/sync/clan_genealogy_sync_test.dart`

**Interfaces:**
- Consumes: `projectGenealogy`, `GenealogyState.mergeRemote`, engine họ.
- Khi so bản trước và bản sau, engine họ dùng `clanPersons`, `clanEdges`, `treeEdits` như các route list bình thường. `treeEdits` là `upsertOnly` và giữ tối đa 500 bản mới nhất trên máy như hiện nay. Server không cắt bớt.

- [ ] **Step 1:** Viết test hỏng. A và B đều là thư ký gia phả, cùng một cây đã đồng bộ:
  - `sửa hai người khác nhau`: A sửa tiểu sử người X, B sửa năm sinh người Y, cùng `flush()`. Hai máy có cả hai thay đổi.
  - `cùng thêm con cho một cụ`: A thêm con `c1` cho P, B thêm con `c2` cho P khi offline, rồi bật mạng. Hai máy có `P.childrenIds` chứa `c1` và `c2`.
  - `cùng sửa một người`: A và B cùng đổi tên X. Kết quả hai máy giống nhau, và X chỉ có một bản ghi.
  - `xoá người`: A `removeMember(X)`. B không còn X, không còn cạnh nào nối với X, và con của X có `parentId == null` (giống khi xoá trên một máy).
  - `người tôi không đổi`: sau khi nhận từ A, `b.genealogy.egoMemberId` vẫn như cũ.
  - `phía ngoại không lên server`: người `MATERNAL` trên A không có trong `backend` ở `clans/C1/clanPersons`.
  - `lịch sử sửa đi theo`: sửa trên A thì `b.genealogy.historyOf(X)` có bản ghi của A.
  - `cây mẫu không lên`: state dùng thử (`isExploreMode`) bắt đầu engine họ thì không có thao tác ghi nào.
- [ ] **Step 2:** Chạy test. Mong đợi FAIL.
- [ ] **Step 3:** Nối khoá ảo vào đường nhận và đường gửi của engine. Phát `localChanges` khi `genealogy` báo đổi, trừ lúc đang áp dữ liệu từ xa.
- [ ] **Step 4:** Chạy test và toàn bộ `flutter test`. Mong đợi PASS.
- [ ] **Step 5:** Commit "Đồng bộ họ: gia phả mỗi người một bản ghi".

### Task 6: Khuyến học, đề nghị sửa cây, nhận hồ sơ, tin của họ

**Files:**
- Modify: `mobile/lib/core/state/app_state.dart` (chỉ khi test chỉ ra chỗ thiếu id hoặc thiếu `submittedById`)
- Test: `mobile/test/sync/clan_misc_sync_test.dart`

**Interfaces:**
- Consumes: engine họ. Task này chủ yếu chứng minh bằng test rằng các route sau đi đúng đường:
  - `scholarshipRounds`, `scholarshipSubmissions`, `scholarshipAwards`
  - `treeChanges`
  - `claimRequests` có `spaceType: clan`, `spaceInvites` có `spaceType: clan`
  - `familyMessages` có `channel: clanBroadcast`
  - `customEvents`, `heritageArticles`, `expenses`, `tasks` có `spaceOwner: clan`
- Mọi id mới tạo trong các luồng trên dùng thêm hậu tố ngẫu nhiên, như `_newFundId` ở Task 4.

- [ ] **Step 1:** Viết test hỏng:
  - `hồ sơ khuyến học`: B (thành viên) gửi hồ sơ, A (ban khuyến học) duyệt. B thấy `status` mới. Document nằm ở `clans/C1/scholarshipSubmissions`.
  - `rút hồ sơ`: B `withdrawScholarship` khi còn `pending`. A không còn hồ sơ đó.
  - `trao thưởng ghi chi vào quỹ`: A trao thưởng. B có cả `scholarshipAwards` và khoản `out` tương ứng trong `fundEntries`.
  - `đề nghị sửa cây`: B gửi đề nghị, A duyệt. B thấy `approved`.
  - `tin của họ`: A gửi tin `clanBroadcast`. B nhận được. Tin này nằm ở `clans/C1/familyMessages`, không ở `families/`.
  - `lời mời và nhận hồ sơ của nhà vẫn ở nhà`: `claimRequests` có `spaceType: family` đi vào `families/F1`.
- [ ] **Step 2:** Chạy test. Mong đợi FAIL ở những chỗ còn thiếu.
- [ ] **Step 3:** Sửa những chỗ test chỉ ra.
- [ ] **Step 4:** Chạy test và toàn bộ `flutter test`. Mong đợi PASS.
- [ ] **Step 5:** Commit "Đồng bộ họ: khuyến học, đề nghị sửa cây, tin của họ".

### Task 7: Họ trên server: tạo, mã mời, vào, rời

**Files:**
- Create: `mobile/lib/core/cloud/cloud_clan_service.dart`
- Modify:
  - `mobile/lib/core/state/identity_models.dart`: `AuthAccount` thêm `cloudClanId`, `cloudClanLevel`, `cloudClanDuties`, `cloudClanBranchKey`.
  - `mobile/lib/core/state/app_state.dart`: thêm `bindCloudClan`, `clearClanData`, `isClanCloudBound`.
- Test: `mobile/test/sync/cloud_clan_test.dart`

**Interfaces:**
- Produces:
  ```dart
  class CloudClanService {
    CloudClanService({required RemoteStore remote, required FamilyHubState state, required SyncEngine clanSync, DateTime Function()? now});
    Future<String> createClan(AuthUser user);   // gửi cây và dữ liệu họ đang có lên
    Future<String> createClanInvite({Duration ttl = const Duration(days: 14), int maxUses = 30, String presetLevel = 'member', String? targetPersonId});
    Future<JoinResult> joinClanWithCode(AuthUser user, String code);
    Future<bool> resumeClan(AuthUser user);     // đọc users/{uid}.clanId
    Future<void> leaveClan();
    Future<void> signOutAndClearClan();
  }
  void FamilyHubState.bindCloudClan({required String uid, required String clanId, required String personId, required SpaceAccessLevel level, List<String> duties = const [], String branchKey = ''});
  void FamilyHubState.clearClanData(); // xoá bản ghi phạm vi clan, người họ trên cây (giữ người tôi, người trong danh sách nhà, phía ngoại), spaceSettings.clan về mặc định, _clanEnabled = false
  ```
- **Dữ liệu trên server:**
  - `clans/{cid}`: `{name, createdBy, createdAt}`.
  - `clans/{cid}/members/{uid}`: `{personId, name, level: admin|manager|member|viewer, duties: [], branchKey, joinedAt, inviteCode?}`.
  - `clanInvites/{code}`: `{clanId, createdBy, expiresAtMs, maxUses, uses, presetLevel, targetPersonId?}`. Tách khỏi `invites/` để không đổi luật vào nhà đang chạy.
  - `users/{uid}`: thêm `clanId`. Ghi kiểu gộp (`merge`), không đè `familyId`.
- **Vào họ (DEC-003):**
  - Tăng `uses` và tạo `members/{uid}` trong cùng một lần ghi.
  - Tải dữ liệu họ về. Rồi dùng logic khớp người đang có trong `redeemInviteCode` để nối hồ sơ của mình vào cây: theo `targetPersonId`, rồi số điện thoại, rồi tên và năm sinh. Hồ sơ đã có trên máy được giữ lại, không tạo người mới.
  - Dữ liệu nhà không bị đụng tới.
- **Chặn dữ liệu mẫu:** `createClan` ném `StateError` khi `isExploreMode`, khi cây còn người mẫu `m1`, hoặc khi đã gắn một họ khác.

- [ ] **Step 1:** Viết test với `MemoryBackend`:
  - `tạo họ`: có `clans/{cid}/members/{uidA}` với `level == 'admin'`, và `users/{uidA}` có cả `familyId` (nếu đã có nhà) lẫn `clanId`.
  - `vào họ bằng mã`: B `joinClanWithCode` được `joined`. B có cây của A, có cấp `member`. Dữ liệu nhà của B không đổi.
  - `mã sai / hết hạn / hết lượt / đã là thành viên`: lần lượt ra `notFound`, `expired`, `used`, `alreadyMember`.
  - `mã đặt sẵn Chỉ xem`: `presetLevel: 'viewer'` thì B có cấp `viewer`.
  - `nối đúng hồ sơ`: B đã có người tôi cùng số điện thoại với người trên cây của A. Sau khi vào, cây của B không có hai người trùng, và `egoMemberId` trỏ vào người trên cây.
  - `rời họ`: `leaveClan()` thì không còn `members/{uidB}`, và `clanId` trong `users/{uidB}` bị bỏ. Trên máy B: `tasks` của họ, `fundEntries`, người họ trên cây đều mất. Việc nhà, ghi chú Cá nhân, người phía ngoại và người tôi vẫn còn.
  - `dữ liệu mẫu`: `createClan` trên state mẫu ném `StateError`.
- [ ] **Step 2:** Chạy test. Mong đợi FAIL.
- [ ] **Step 3:** Viết `CloudClanService` và các hàm nối.
- [ ] **Step 4:** Chạy test và toàn bộ `flutter test`. Mong đợi PASS.
- [ ] **Step 5:** Commit "Đồng bộ họ: tạo họ, mã mời, vào họ, rời họ".

### Task 8: Quyền và nhiệm vụ theo server

**Files:**
- Create: `mobile/lib/core/sync/clan_permissions.dart`
- Modify:
  - `mobile/lib/core/sync/sync_engine.dart`: engine họ nghe `clans/{cid}/members`.
  - `mobile/lib/core/state/app_state.dart`: `currentAccessLevel(AppSpace.clan)`, `hasClanDuty`, `myClanBranch`, `setClanDuty`, đổi cấp thành viên họ, `applyCloudClanMembers`.
  - `mobile/lib/core/cloud/cloud_clan_service.dart`: `setMemberLevel`, `setMemberDuties`, `setMemberBranch`.
- Test: `mobile/test/sync/clan_permissions_test.dart`

**Interfaces:**
- Produces:
  ```dart
  class ClanRole { final String level; final Set<String> duties; final String branchKey; final String personId; }
  bool clanCanWriteItem(ClanRole me, String collection, Map<String, dynamic>? before, Map<String, dynamic>? after);
  void FamilyHubState.applyCloudClanMembers(List<CloudMemberInfo> members); // CloudMemberInfo của 1.5 thêm duties, branchKey
  Future<void> CloudClanService.setMemberDuties(String uid, List<String> duties); // chỉ admin
  Future<void> CloudClanService.setMemberLevel(String uid, String level, {String branchKey = ''});
  ```
- **Bảng quyền** (dùng chung cho `clanCanWriteItem` và luật ở Task 9; admin ghi được mọi thứ):

| Collection | Ai ghi |
|---|---|
| `clanPersons` | thư ký; biên tập chi khi `branchKey` cả trước lẫn sau đều là chi mình; chính chủ (hoặc cha mẹ của người đó) chỉ sửa `phone`, `biography`, `portraitPath`, `shareContactWithClan` |
| `clanEdges` | thư ký; biên tập chi khi người `from` thuộc chi mình |
| `treeEdits` | mọi cấp trừ viewer; chỉ tạo mới |
| `treeChanges`, `claimRequests` | tạo: mọi cấp trừ viewer, và người yêu cầu phải là chính mình; đổi trạng thái: thư ký hoặc biên tập chi của chi đó |
| `fundCampaigns`, `expenses`, `categoryBudgets` | thủ quỹ |
| `fundEntries` | thủ quỹ tạo mọi loại; ban khuyến học tạo khoản `out`; mọi cấp trừ viewer tạo khoản `in` với `confirmed: false`; sửa: thủ quỹ, chỉ `confirmed` (thành true) và `confirmedBy`; không ai xoá |
| `scholarshipRounds`, `scholarshipAwards` | ban khuyến học |
| `scholarshipSubmissions` | tạo: mọi cấp trừ viewer, `submittedById` là mình; xoá: người gửi khi còn `pending`; sửa: ban khuyến học |
| `heritageArticles`, `customEvents` | ban lễ nghi |
| `tasks`, `plans`, `sharedNotes`, `eventInvitations`, `familyMessages`, `spaceInvites` | admin, manager |
| `eventRsvps` | mọi cấp trừ viewer, chỉ bản của mình |
| `spaceSettings` | admin |

- **Quyền trên máy khi đã gắn họ:**
  - `currentAccessLevel(AppSpace.clan)` lấy từ `cloudClanLevel`.
  - `hasClanDuty` lấy từ `cloudClanDuties`.
  - `myClanBranch` lấy từ `cloudClanBranchKey`.
  - Khi chưa gắn họ, mọi thứ chạy như hiện nay.
- Người dùng app có trong `spaceSettings.clan.members` với id `cm_<uid>`. Cấp và nhiệm vụ của họ chỉ đổi qua `members/{uid}`. Người không dùng app (ông bà, cụ đã khuất) vẫn được quản trị sửa trong `spaceSettings.clan`.

- [ ] **Step 1:** Viết test hỏng:
  - `biên tập chi chỉ sửa người chi mình`: `clanCanWriteItem(manager chi 2, 'clanPersons', X chi 2, X' chi 2) == true`. Với người chi 3 thì `false`. Chuyển một người từ chi 3 sang chi 2 thì `false`.
  - `chính chủ chỉ sửa ô nhỏ`: đổi `phone` thì true, đổi `parentId` thì false.
  - `thành viên chỉ tạo khoản chờ`: khoản `in` chưa xác nhận thì true. Khoản `in` đã xác nhận, hoặc khoản `out`, thì false. Sửa `amount` thì false với mọi người, kể cả admin.
  - `nhiệm vụ từ server`: quản trị A `setMemberDuties(uidB, ['treasurer'])`. Trên B: `hasClanDuty(ClanDuty.treasurer) == true` và `canManageFund == true`.
  - `hạ cấp thì sửa không có quyền nằm lại trên máy`: B bị đổi từ `manager` sang `member`, rồi sửa một người trên cây. Server không nhận. Trạng thái không phải `error`.
  - `thành viên mới hiện trong danh sách họ`: B vào họ thì A có `cm_<uidB>` trong `spaceSettings(AppSpace.clan).members` với nhãn "Thành viên họ".
- [ ] **Step 2:** Chạy test. Mong đợi FAIL.
- [ ] **Step 3:** Viết theo Interfaces. Engine họ dùng `canWriteItem: (c, b, a) => clanCanWriteItem(state.clanRole, c, b, a)`.
- [ ] **Step 4:** Chạy test và toàn bộ `flutter test`. Mong đợi PASS.
- [ ] **Step 5:** Commit "Đồng bộ họ: quyền theo cấp, nhiệm vụ và chi".

### Task 9: Luật Firestore cho họ và test luật

**Files:**
- Modify: `firebase/firestore.rules`
- Create: `firebase/tests/clan_rules.test.ts` (dùng lại helper của `rules.test.ts`; tách helper ra `firebase/tests/helpers.ts` nếu cần)

**Luật:**
- Hàm dùng chung: `clanMember(cid)`, `clanLevel(cid)`, `hasDuty(cid, d)` (admin hoặc `d in duties`), `myBranch(cid)`, `myPerson(cid)`.
- **`clans/{cid}`:**
  - Đọc: thành viên.
  - Tạo: cùng lô với `members/{mình}` có `level == 'admin'`.
  - Sửa: admin.
  - Xoá: không ai.
- **`clans/{cid}/members/{uid}`:**
  - Như nhà, với cấp hợp lệ `admin|manager|member|viewer`.
  - `duties` chỉ gồm các giá trị `treasurer|scholarship|secretary|rites`.
  - Vào bằng mã: `level == presetLevel`, và `presetLevel` phải là `member` hoặc `viewer`. Nếu mã có `targetPersonId` thì `personId` phải khớp. Các khoá chỉ được nằm trong danh sách cho phép.
  - Tự xoá mình được (rời họ).
- **`clans/{cid}/{coll}/{docId}`:** theo bảng quyền ở Task 8. Cụ thể với `fundEntries`:
  - Không có `delete`.
  - Sửa chỉ khi `diff().affectedKeys().hasOnly(['confirmed','confirmedBy','_by','_at']) && request.resource.data.confirmed == true`.
  - Tạo khoản `in` chưa xác nhận chỉ khi đợt quỹ chưa đóng (`get` đợt quỹ).
- **`clanInvites/{code}`:**
  - `get`: người đã đăng nhập. `list`: không ai.
  - Tạo: admin hoặc manager của họ đó, `uses == 0`.
  - Sửa: chỉ tăng `uses` lên 1, cùng lô với `members/{mình}`.
  - Xoá: người tạo hoặc admin.
- **`users/{uid}`:** cho có `familyId`, có `clanId`, hoặc cả hai. Mỗi trường có mặt thì phải là thành viên của nơi đó sau lô ghi.
- Mọi luật cũ của `families/` và `invites/` giữ nguyên.

- [ ] **Step 1:** Viết test luật:
  - **Người ngoài:** không đọc được `clans/C1/clanPersons`. Thành viên nhà F1 mà không ở họ C1 cũng không đọc được.
  - **Thành viên họ:** đọc được cây. Không ghi được `clanPersons` của người khác. Sửa được `phone` của chính mình, không sửa được `parentId` của chính mình.
  - **Biên tập chi:** ghi được người có `branchKey == 'chi 2'`. Không ghi được người `chi 3`. Không chuyển được người từ `chi 3` sang `chi 2`.
  - **Thư ký:** ghi được người mọi chi.
  - **Quỹ:**
    - Thành viên tạo được khoản `in` chưa xác nhận. Không tạo được khoản đã xác nhận, khoản `out`, hay khoản vào đợt đã đóng.
    - Thủ quỹ xác nhận được. Không đổi được `amount`. Không đặt lại được `confirmed: false`.
    - Không ai xoá được, kể cả admin.
  - **Khuyến học:** thành viên tạo được hồ sơ của mình, không duyệt được. Ban khuyến học duyệt được.
  - **Nhiệm vụ:** thành viên không tự thêm `treasurer` vào `duties` của mình. Admin thêm được.
  - **Vào họ:** mã hợp lệ thì tự thêm mình được với cấp `member`. Không tự đặt `admin` hay `manager`. Mã `viewer` mà đặt `member` thì bị chặn. Mã hết hạn thì bị chặn.
  - **`users/{uid}`:** thêm `clanId` mà vẫn giữ `familyId` được. `clanId` của họ mình không thuộc thì bị chặn.
  - Test luật cũ vẫn qua.
- [ ] **Step 2:** Chạy `cd firebase && npm test`. Mong đợi FAIL. Nếu máy không có Java để chạy emulator thì ghi rõ trong PROGRESS và báo người dùng. Không bỏ qua bước này mà không báo.
- [ ] **Step 3:** Viết luật.
- [ ] **Step 4:** Chạy test. Mong đợi PASS. So lại từng dòng của bảng quyền Task 8 với luật. Test `clan_permissions_test.dart` và test luật phải có cùng các trường hợp.
- [ ] **Step 5:** Commit "Đồng bộ họ: luật Firestore theo cấp, nhiệm vụ và chi".

### Task 10: Màn hình: tạo họ, vào họ, mã mời, rời họ

**Files:**
- Create: `mobile/lib/features/settings/presentation/clan_cloud_section.dart`
- Modify:
  - `mobile/lib/features/settings/presentation/settings_screen.dart`
  - Màn vào họ bằng mã đang có (tìm theo `redeemInviteCode`): khi đã đăng nhập thì gọi `joinClanWithCode`.
  - Màn thành viên họ (chỗ gọi `setClanDuty` và đổi cấp): khi đã gắn họ thì gọi `CloudClanService`.
- Test: `mobile/test/sync/clan_flow_test.dart`

**Interfaces:**
- Consumes: `CloudClanService`, `SyncEngine.status` của engine họ.
- **Mục "Dòng họ trên máy chủ" trong Cài đặt:**
  - Chưa có họ: hai nút "Lập dòng họ trên máy chủ" và "Vào họ bằng mã mời".
  - Đã có họ: hiện tên họ, cấp và nhiệm vụ của mình, trạng thái đồng bộ (cùng câu chữ như phần 1).
  - "Tạo mã mời họ": chỉ admin hoặc manager thấy. Hiện mã, hạn dùng, nút chia sẻ, và lựa chọn "Thành viên họ" hoặc "Chỉ xem".
  - "Rời dòng họ": nút viền đỏ. Hỏi lại bằng `showHubDialog` với câu "Dữ liệu dòng họ trên máy này sẽ được xoá. Gia đình và mục Cá nhân giữ nguyên."
- **Câu báo theo `JoinResult`** (cùng kiểu với nhà):
  - notFound: "Không có mã này. Kiểm tra lại."
  - expired: "Mã đã hết hạn. Xin người mời mã mới."
  - used: "Mã đã dùng hết lượt."
  - alreadyMember: "Bạn đã ở trong họ này."
- Sửa bị luật chặn (trạng thái `error` có lỗi quyền): báo "Bạn chưa có quyền sửa mục này. Thay đổi chỉ nằm trên máy."

- [ ] **Step 1:** Viết widget test với `FakeAuthService` và `MemoryBackend`:
  - `lập họ`: vào Cài đặt, bấm "Lập dòng họ trên máy chủ". Server có `clans/*`, và mục hiện "Quản trị viên số".
  - `mã sai`: nhập mã sai thì thấy "Không có mã này. Kiểm tra lại."
  - `thành viên không thấy nút tạo mã`.
  - `rời họ`: bấm "Rời dòng họ", máy hỏi lại, xác nhận. Tab Dòng họ trở về trạng thái chưa có họ, và việc nhà vẫn còn.
  - `chế độ người cao tuổi`: các nút không xuống dòng.
- [ ] **Step 2:** Chạy test. Mong đợi FAIL.
- [ ] **Step 3:** Viết theo luật giao diện sẵn có (`HubButton`, `openFullScreenForm`, `showHubSnackBar`, `showHubDialog`).
- [ ] **Step 4:** Chạy test và toàn bộ `flutter test`. Mong đợi PASS.
- [ ] **Step 5:** Commit "Đồng bộ họ: màn tạo họ, vào họ, mã mời, rời họ".

### Task 11: Nối vào app, Firestore thật, tài liệu, thử trên máy

**Files:**
- Modify:
  - `mobile/lib/main.dart`, `mobile/lib/core/cloud/cloud_scope.dart`: `CloudServices` thêm `clan` và `clanSync`. Lúc mở app, `resumeClan` chạy sau `resumeFamily`.
  - `migrateSyncKeys` thêm khoá `sync_shadow_{cloudClanId}`.
  - `docs/PROGRESS.md`, `README.md`, `docs/plans/product_decisions_log.md` (ghi "Đã làm" dưới DEC-003, DEC-007, DEC-008).
- Test: `mobile/test/sync/firestore_remote_store_test.dart`: chạy thêm kịch bản quỹ và gia phả với `fake_cloud_firestore`. `mobile/test/sync/clan_resume_test.dart`.

- [ ] **Step 1:** Viết test hỏng:
  - `mở lại app thì vào lại họ`: tạo họ, huỷ dịch vụ, tạo lại với cùng kho và cùng `AuthUser`. `resumeClan` trả `true`, và engine họ chạy với đúng `clanId`.
  - `đăng xuất xoá cả nhà và họ`: sau `signOutAndClear`, dữ liệu nhà và họ đều mất, Cá nhân còn.
  - `mở app lúc mất mạng có shadow họ cũ`: như 1.5 Task 4, nhưng cho họ.
  - Kịch bản ở Task 4 và Task 5 chạy được với `FirestoreRemoteStore` trên `fake_cloud_firestore`.
- [ ] **Step 2:** Chạy test. Mong đợi FAIL.
- [ ] **Step 3:** Nối dịch vụ. Triển khai luật: `firebase deploy --only firestore:rules`, chỉ khi người dùng cho phép.
- [ ] **Step 4:** Chạy toàn bộ `flutter test`. Mong đợi PASS.
- [ ] **Step 5:** Khi người dùng cho phép, build APK. Người dùng thử trên hai điện thoại:
  - Máy A lập họ, tạo mã. Máy B vào họ bằng mã và thấy cây.
  - A sửa cụ X, B sửa cụ Y cùng lúc. Cả hai máy thấy đủ.
  - B bấm "Tôi đã chuyển khoản". A (thủ quỹ) xác nhận. Tổng ở hai máy bằng nhau.
  - Bật chế độ máy bay trên B, thêm hồ sơ khuyến học, tắt chế độ máy bay. A thấy hồ sơ.
  - B rời họ. Cây họ trên B mất, gia đình của B vẫn còn.
- [ ] **Step 6:** Cập nhật PROGRESS và README. Commit "Đồng bộ họ: nối vào app, tài liệu".

---

## Không làm trong phần 2

- Ghép nhánh giữa hai họ qua máy chủ (DEC-004, mã ghép trực tiếp). `mergeSnapshots` vẫn chỉ ở máy: hoàn tác trên máy ghép sinh ra thao tác người bình thường.
- Một tài khoản ở nhiều họ. Chỉ đồng bộ họ đang gắn (`cloudClanId`). Các họ khác trong `spaceInstances` vẫn chỉ ở máy.
- Ảnh (`portraitPath`, `burialPhotoPath`, `receiptPath`, `photoPath`): gửi đường dẫn như phần 1. Máy khác hiện ảnh thay thế. Ảnh thật làm ở phần 4.
- Ẩn số điện thoại bằng luật: giữ ở giao diện như hiện nay (Task 2).
- Kế thừa quyền quản trị (DEC-009) và thông báo đẩy: phần 3.

### Critical Files for Implementation
- /home/user/family-hub/mobile/lib/core/sync/sync_engine.dart
- /home/user/family-hub/mobile/lib/core/sync/sync_routes.dart
- /home/user/family-hub/mobile/lib/features/genealogy/data/genealogy_state.dart
- /home/user/family-hub/mobile/lib/core/state/app_state.dart (quyền ~3900–4030, quỹ ~10730–11000, `toJson`/`_applyJson` ~12690–13030)
- /home/user/family-hub/firebase/firestore.rules

## Những điều tôi phát hiện khi tìm hiểu code (cần biết trước khi làm)

- **Lỗi đang có ở phần 1:** `fundCampaigns`, `fundEntries`, `scholarshipRounds` và `scholarshipSubmissions` không có `spaceOwner` (`/home/user/family-hub/mobile/lib/core/state/clan_fund_models.dart`, `care_models.dart` ~906–1000). Vì vậy quỹ họ và khuyến học hiện đang được gửi lên `families/{fid}`. Task 1 sửa chỗ này. Nếu chỉ đổi route đơn giản, bộ so sẽ sinh `DeleteOp` và xoá quỹ trên các máy chưa cập nhật. Vì thế Task 1 dùng `retiredFromFamily`.
- **Phần 1.5 mới xong Task 1** (commit 9f7e4d0). `upsertOnly`, `familySubKey` và cách nghe `members` chưa có, nên phần 2 phải chờ.
- **Gia phả** là `GenealogyState` (`/home/user/family-hub/mobile/lib/features/genealogy/data/genealogy_state.dart`), không nằm trong `lib/core/state`. Có mấy điểm cần lưu ý:
  - `childrenIds` được lưu trùng với `parentId`, nên dễ bị đè khi hai máy cùng sửa.
  - Cây khởi tạo sẵn người mẫu `m1`… và `egoMemberId` mặc định `'m5'`.
  - `loadFromJson` bỏ qua danh sách người rỗng.
  - Lịch sử `TreeEdit` chưa có id.
  - Cây trộn cả phía nội, phía ngoại (`side`) và người onboarding thêm vào.
- **Nhiệm vụ thật** là `ClanDuty { treasurer, scholarship, secretary, rites }`. "Trưởng chi" là chức danh danh dự (`traditionalTitle`), không phải quyền. Quyền theo chi là cấp `manager` ("Biên tập viên chi"), với chi so qua `_normBranch`. Vì luật Firestore không chuẩn hoá được chuỗi, kế hoạch lưu sẵn `branchKey`.
- **Quyền trên máy:** `canEditTreePerson`, `canManageFund`, `canReviewScholarship`, `canEditHeritage(clan)` và `canPostToChannel(clanBroadcast)` đều nằm trong `app_state.dart`. Bảng quyền ở Task 8 đã khớp với các hàm này.
- **Vào họ hiện nay** chỉ chạy trên máy (`redeemInviteCode`, `SpaceInvite.spaceType == clan`) và có logic khớp hồ sơ theo DEC-003. Kế hoạch giữ logic khớp đó, và thêm `clanInvites/{code}` trên server.
