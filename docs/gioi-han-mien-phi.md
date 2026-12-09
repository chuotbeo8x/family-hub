# Giới hạn miễn phí kiểm ở máy chủ (DEC-034)

Đặc tả: `features/goi-ca-nhan-gia-dinh-dong-ho.md` mục 14. Code: `firebase/functions/src/limits.ts`, `firebase/firestore.rules`, `firebase/storage.rules`.

## Chỉnh con số

Sửa tài liệu Firestore **`appConfig/limits`** trong Firebase Console (chưa có thì tạo). Thiếu số nào thì máy chủ dùng số mặc định. Số **-1** = không giới hạn. Đổi xong có hiệu lực ngay, không cần build lại app.

```
free:    { familyMembers: 8, familyStorageMb: 500, familyGenerations: 4,
           clanMembers: 30, clanPersons: 300, clanStorageMb: 1024 }
plus:    { familyMembers: -1, familyStorageMb: 10240, familyGenerations: 5,
           clanMembers: -1, clanPersons: -1, clanStorageMb: 51200 }
account: { familiesCreated: 2, clansCreated: 1, vaultDocs: 10, vaultStorageMb: 200 }
```

- `free`: nhà/họ mặc định. `plus`: nhà/họ được bật gói ở trang quản trị (`spacePlans/{kind}_{id}`).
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
| Số đời sơ đồ nhà, duyệt thành viên, ghép nhánh | Chưa chặn ở máy chủ: không tốn tiền, để app chặn (phần app). |

## Lần đầu bật (deploy)

1. Kiểm vùng của bucket Storage trùng `asia-southeast1` (trigger Storage phải cùng vùng).
2. Bật gói cho nhà và họ của chủ dự án ở trang quản trị **trước** khi deploy luật, để Quỹ họ, Khuyến học không bị khoá.
3. `npx firebase deploy --only functions,firestore:rules,storage --project gia-ky`.
4. (Nên làm) Bật chính sách TTL cho collection `usageEvents`, trường `expireAt`, để Firestore tự dọn dấu sự kiện Storage đã xử lý.
5. Gọi lệnh quản trị `recountUsage` / `recountAllUsage` (hàm `systemAdmin`) để đếm dữ liệu đã có trước đó. Chưa đếm thì số cũ coi như 0.
