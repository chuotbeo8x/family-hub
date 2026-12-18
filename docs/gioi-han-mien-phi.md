# Giới hạn miễn phí kiểm ở máy chủ (DEC-034)

Đặc tả: `features/goi-ca-nhan-gia-dinh-dong-ho.md` mục 14. Code: `firebase/functions/src/limits.ts`, `firebase/firestore.rules`, `firebase/storage.rules`.

## Chỉnh con số

Cách dễ nhất: trang quản trị → **Cấu hình → Giới hạn miễn phí**, sửa số rồi bấm **Lưu** (lệnh `setLimits` của hàm `systemAdmin`, có ghi nhật ký). Cùng trang có nút **Đếm lại tất cả** (lệnh `recountAllUsage`).

Hoặc sửa tay tài liệu Firestore **`appConfig/limits`** trong Firebase Console (chưa có thì tạo). Thiếu số nào thì máy chủ dùng số mặc định. Số **-1** = không giới hạn. Đổi xong có hiệu lực ngay, không cần build lại app.

```
free:    { familyMembers: 8, familyStorageMb: 500, familyGenerations: 4,
           clanMembers: 30, clanPersons: 300, clanStorageMb: 1024 }
plus:    { familyMembers: -1, familyStorageMb: 10240, familyGenerations: 5,
           clanMembers: -1, clanPersons: -1, clanStorageMb: 51200 }
account: { familiesCreated: 2, clansCreated: 1, vaultDocs: 10, vaultStorageMb: 200 }
```

- `free`: nhà/họ mặc định. `plus`: bật theo **tài khoản** ở trang quản trị (`userPlans/{uid}` → lệnh `setUserPlan`), máy chủ tự động lan truyền xuống `spacePlans/{kind}_{id}` của mọi nhà/họ mà tài khoản đó làm quản trị (kể cả nhà/họ tạo mới hoặc mới được trao quyền quản trị). Vẫn hỗ trợ ghi đè riêng từng nhà/họ (`setSpacePlan`, `source: 'manual'`).
- `account`: theo từng tài khoản. Quản trị hệ thống (`sysAdmins/{uid}`) không bị giới hạn ở nhóm này. Két không giới hạn số giấy tờ khi nhà đang ở có gói Gia đình.

## Chặn ở đâu

| Giới hạn | Chặn ở |
|---|---|
| Người dùng trong nhà (không tính máy ông bà) / trong họ | Cloud Function nhận mã mời (`redeemFamilyInvite`, `redeemClanInvite`). Quản trị không còn tự thêm thành viên thẳng từ app được. |
| Số nhà / họ một tài khoản tạo | Luật Firestore đọc `userUsage/{uid}`; trigger đếm lại và xoá cái lọt quá số khi tạo dồn cùng lúc. |
| Người trong gia phả họ | Luật Firestore đọc `spaceUsage/clans_{cid}.persons`. |
| Giấy tờ Két | Luật Firestore đọc `userUsage/{uid}.vaultDocs`. |
| Dung lượng ảnh nhà, Két | Luật Storage đọc trần đã tính sẵn trong `spaceUsage` / `userUsage`, trigger xoá tệp lọt quá trần. |
| Dung lượng ảnh họ | Chỉ trigger (luật Storage của họ đã dùng hết 2 lần đọc Firestore cho phép): tệp làm vượt trần bị xoá ngay sau khi tải. |
| Quỹ họ, Khuyến học | Luật Firestore: họ chưa có gói chỉ đọc và xoá, không thêm/sửa. |
| Số đời sơ đồ nhà, duyệt thành viên, ghép nhánh | Chưa chặn ở máy chủ: không tốn tiền. App cũng chưa chặn số đời: app chỉ có một cây (gia phả của Dòng họ, giữ trên máy khi chưa lên máy chủ), chưa có sơ đồ riêng của nhà. |

## App báo trước (phần app)

Máy chủ chặn thật; app đọc số để **báo trước** bằng một bảng "đã đủ … · Liên hệ người quản lý app để mở thêm", thay vì để việc ghi bị từ chối ngầm. Không đọc được (mất mạng, máy chủ cũ) thì app **không chặn**, để máy chủ quyết.

- Code: `mobile/lib/core/cloud/usage_limits.dart` (đọc số, kiểm), `mobile/lib/core/widgets/usage_limit_sheet.dart` (`stopIfOverLimit`, `stopIfClanModuleLocked`, `ClanModuleLockedBanner`).
- App đọc: `appConfig/limits`, `spaceUsage/*`, `userUsage/{mình}`, `spacePlans/{nhà/họ mình}`, `sysAdmins/{mình}` (luật cho người trong nhà/họ đọc gói của nơi mình ở và mỗi người đọc tài liệu quản trị của chính mình).

| Chỗ báo | Khi nào |
|---|---|
| Tạo nhà (màn chào, Cài đặt → Đưa sổ lên máy chủ), lập họ | Tài khoản đã tạo đủ số nhà / họ (quản trị hệ thống không bị) |
| Tạo mã mời nhà (không tính mã cho máy ông bà), mã mời họ, mời một người trên cây vào họ | Nhà/họ đã đủ người dùng |
| Thêm người vào gia phả (nút +, thêm con/vợ/chồng/cha) | Họ đã lên máy chủ và gia phả đã đủ số người |
| Thêm giấy tờ Két | Két đang lưu lên máy chủ, đủ số giấy tờ (nhà có gói thì không giới hạn) hoặc hết dung lượng |
| Chọn ảnh cho nhà/họ | Đã dùng hết dung lượng ảnh |
| Quỹ họ, Khuyến học | Họ chưa bật gói: dòng "Chỉ xem" đầu màn, các form thêm/sửa/nộp hiện bảng báo |

## Lần đầu bật (deploy)

1. Kho ảnh `gia-ky.firebasestorage.app` ở `us-east1`, nên 2 hàm theo dõi Storage (`limitsStorageFinalized`, `limitsStorageDeleted`) đặt ở `us-east1`; các hàm khác ở `asia-southeast1`.
2. Bật gói cho nhà và họ của chủ dự án ở trang quản trị **trước** khi deploy luật, để Quỹ họ, Khuyến học không bị khoá.
3. `npx firebase deploy --only functions,firestore:rules,storage --project gia-ky`.
4. Deploy `firestore:indexes`: tệp chỉ mục đã khai báo TTL cho collection `processedEvents`, trường `expireAt`, để Firestore tự dọn dấu sự kiện đã xử lý (đếm dung lượng, gửi thông báo) sau 7 ngày. Collection `usageEvents` cũ không còn dùng, xoá tay được.
5. Gọi lệnh quản trị `recountUsage` / `recountAllUsage` (hàm `systemAdmin`) để đếm dữ liệu đã có trước đó. Chưa đếm thì số cũ coi như 0. Trang quản trị: nút **Đếm lại tất cả** ở trang Giới hạn miễn phí.

**Bản có phần app (PR phần app):** cần deploy lại `functions` (lệnh `getLimits`, `setLimits`) và `firestore:rules` (app đọc gói của nhà/họ mình, tài khoản quản trị của mình), rồi build lại web quản trị và app. Chưa deploy luật mới thì app vẫn chạy, chỉ không báo trước các giới hạn cần biết gói (mời người, gia phả, Quỹ họ, Khuyến học) và giới hạn theo tài khoản.
