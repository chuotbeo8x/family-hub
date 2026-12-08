# Đặc tả: Luồng bắt đầu mới (L-006)

- **Ngày:** 08/12/2026.
- **Trạng thái:** Đã duyệt 08/12/2026 (đồng ý cả 4 đề xuất ở mục 6). Kế hoạch làm: `docs/superpowers/plans/2026-12-08-luong-bat-dau.md`.
- **Liên quan:** L-006 (sổ lỗi), L-002 (xin quyền), L-003 (ảnh Google), DEC-001/003 (dòng họ, vào họ bằng mã).

## 1. Vì sao làm lại

Luồng hiện tại (`onboarding_screen.dart`) có 4 bước: màn chào, "Chọn cách bắt đầu", "Hồ sơ của bạn", "Tổ ấm & người thân". Người dùng mới gặp các vấn đề sau:

1. **Chọn hai lần.** Màn chào có "Đăng nhập", "Tạo gia đình mới", "Vào nhà bằng mã mời", và cả 3 đều dẫn tới đăng nhập. Sau đó màn "Chọn cách bắt đầu" lại hỏi đúng hai lựa chọn tạo nhà hoặc vào bằng mã.
2. **Lựa chọn bị bỏ qua mà không báo.** Bấm "Tạo gia đình mới" nhưng tài khoản đã có nhà thì app vào thẳng nhà cũ, không nói gì.
3. **Người được mời phải điền hồ sơ trước khi vào nhà.** Nhà có thể đã có sẵn hồ sơ của người đó, nên dễ sinh hai hồ sơ cho một người.
4. **"Thêm Vợ, Chồng, con, bố, mẹ" chỉ tạo tên, không mời ai.** Người dùng tưởng đã mời người thân.
5. **Không biết mình đang ở bước mấy.** Nút Quay lại cũng lúc có lúc không.
6. **Xin quyền rải rác.** Thông báo xin ngay sau khi vào nhà, vị trí xin ở màn Hôm nay.

## 2. Mục tiêu

- Chỉ hỏi những gì cần, mỗi câu hỏi một lần.
- Từ lúc mở app tới màn Hôm nay:
  - người tạo nhà: tối đa 4 màn (không tính màn đăng nhập Google);
  - người được mời: tối đa 3 màn.
- Không tạo hồ sơ trùng cho người đã có sẵn trong nhà.
- Mời người thân là mời thật, có mã để gửi.
- Xin quyền một lần, gom vào một màn, có "Để sau".
- Người cao tuổi dùng được: chữ to, mỗi màn một việc chính, chữ không xuống dòng ở chế độ người cao tuổi.

**Không làm trong đợt này:**
- link mời mở thẳng app (deep link);
- đổi luồng "Máy của ông bà";
- đổi cách đăng nhập (Google, email giữ như cũ).

## 3. Luồng mới

```
Màn chào
 ├─ [Bắt đầu] ─────────► Đăng nhập (Google / email)
 │                           │
 │            ┌──────────────┼───────────────────────────┐
 │            ▼              ▼                           ▼
 │      Đã có nhà/họ     Chưa có nhà                (đăng nhập lỗi:
 │      → vào thẳng      → "Bạn muốn làm gì?"        báo lỗi, ở lại)
 │        Hôm nay           ├─ Tạo nhà mới ──► 1/2 Bạn là ai ► 2/2 Nhà của bạn ► Mời người thân ─┐
 │                          ├─ Tôi có mã mời ► Nhập mã ► Xem trước nhà ────────────────────────────┤
 │                          └─ Dùng một mình trước ────────────────────────────────────────────────┤
 │                                                                                                  ▼
 ├─ [Máy của ông bà] (giữ nguyên)                                                Xin quyền (1 màn) ► Hôm nay
 └─ Dùng thử (chữ nhỏ)
```

### 3.1 Màn chào

```
┌──────────────────────────────┐
│          [logo Gia Ký]       │
│   Sổ tay chung của cả nhà    │
│                              │
│  ┌────────────────────────┐  │
│  │       Bắt đầu          │  │  nút chính, xanh ngọc
│  └────────────────────────┘  │
│  ┌────────────────────────┐  │
│  │ Máy của ông bà         │  │  thẻ phụ: "Chữ to, dễ bấm.
│  │ Nhập mã con cháu gửi   │  │   Không cần mật khẩu."
│  └────────────────────────┘  │
│                              │
│      Dùng thử với dữ liệu mẫu│  chữ nhỏ
└──────────────────────────────┘
```

- Bỏ 3 thẻ "Đăng nhập", "Tạo gia đình mới", "Vào nhà bằng mã mời". Gộp thành một nút "Bắt đầu" dẫn tới đăng nhập.
- "Máy của ông bà" và "Dùng thử" giữ nguyên luồng hiện có.

### 3.2 Sau khi đăng nhập

- **Tài khoản đã có nhà:** vào thẳng nhà, tới Hôm nay, hiện dòng "Đã vào lại nhà X" (code đã có).
- **Tài khoản chỉ có dòng họ:** vào dòng họ như hiện nay (code đã có).
- **Tài khoản chưa có nhà nào:** hiện màn "Bạn muốn làm gì?" (mục 3.3).
- **Máy đang có dữ liệu gia đình chưa lên máy chủ** (từng dùng một mình): hỏi như hiện nay trước khi thay bằng dữ liệu trên máy chủ.

### 3.3 "Bạn muốn làm gì?" (chỉ hỏi một lần)

```
Xin chào, Hùng
Tài khoản này chưa ở nhà nào.

┌──────────────────────────────┐
│ Tạo nhà mới                  │
│ Bạn làm quản trị, mời cả nhà │
├──────────────────────────────┤
│ Tôi có mã mời                │
│ Người nhà gửi mã 6 ký tự     │
├──────────────────────────────┤
│ Dùng một mình trước          │
│ Mời người nhà sau cũng được  │
└──────────────────────────────┘
                     Đăng xuất  (chữ nhỏ)
```

"Dùng một mình trước" thay cho lựa chọn "Dùng một mình trên máy này" hiện có. Dữ liệu chỉ nằm trên máy, sau này đưa lên máy chủ được bằng "Chưa vào nhà nào" trong thẻ Tài khoản.

### 3.4 Tạo nhà mới: 2 bước rồi mời

Mỗi màn có chỉ báo "Bước 1/2", "Bước 2/2" và nút Quay lại ở góc trên.

**Bước 1/2: Bạn là ai**

```
← Bước 1/2
Bạn là ai

   [ảnh Google, bấm để đổi]     EditableAvatar (L-003)
Họ và tên   [Nguyễn Hùng      ] lấy sẵn từ tài khoản, sửa được
Giới tính   (Nam) (Nữ)          không chọn sẵn
              [ Tiếp tục ]
Ngày sinh, quê quán: thêm sau trong Hồ sơ.
```

- Chỉ bắt buộc họ tên.
- Bỏ khỏi bước này: ngày sinh, quê quán, số điện thoại, email. Các ô đó vẫn có trong Cài đặt > Hồ sơ.

**Bước 2/2: Nhà của bạn**

```
← Bước 2/2
Nhà của bạn
Tên nhà   [Nhà Hùng & Lan     ]  gợi ý "Nhà " + tên, không điền sẵn tên giả
              [ Tạo nhà ]
```

Bấm "Tạo nhà" thì nhà được tạo trên máy chủ.

**Mời người thân** (sau khi đã tạo nhà; có thể bỏ qua)

```
Mời người thân
Gửi mã cho người nhà để họ vào cùng nhà.

Mời ai?  (Thành viên) (Máy của ông bà)
Gắn với hồ sơ (tuỳ chọn) [Chọn người ▾]
        ┌──────────────┐
        │  K7Q2MD      │ [Sao chép] [Chia sẻ]
        └──────────────┘
Hạn dùng 7 ngày.

Thêm người chưa dùng app (con nhỏ, ông bà)    chữ xanh, mở form tên + quan hệ
                [ Xong, vào nhà ]
```

- Dùng lại `FamilyInviteSection` (đã tách ở lượt 2), không viết lại.
- "Thêm nhanh người thân" đổi thành "Thêm người chưa dùng app" để không ai tưởng đó là mời.
- "Gắn với hồ sơ" cho phép người mời nói trước mã này dành cho ai (ví dụ "Vợ: Lan"), để người vào không tạo hồ sơ trùng (mục 3.5).
  - Hiện chỉ mã "Máy của ông bà" có lựa chọn này. Cần mở cho cả mã Thành viên.
  - Máy chủ đã nhận sẵn `targetPersonId` cho mã mời gia đình (`invites.ts`), nên phía máy chủ chỉ phải sửa ít.

### 3.5 Tôi có mã mời

**Nhập mã**

```
← Quay lại
Nhập mã mời
[ K 7 Q 2 M D ]   6 ô lớn, tự viết hoa, dán được
   [ Tiếp tục ]
```

**Xem trước nhà** (mới)

```
Bạn sắp vào

  Nhà Hùng & Lan
  Quản trị: Nguyễn Hùng
  Mã này dành cho: Lan (Vợ)     chỉ hiện khi người mời đã gắn hồ sơ

  [ Vào nhà ]
  Không phải nhà này? Nhập mã khác
```

- Cần một hàm máy chủ mới chỉ để đọc, ví dụ `previewFamilyInvite(code)`. Hàm trả về tên nhà, tên quản trị và tên hồ sơ đã gắn (nếu có). Nó không cho người chưa vào nhà xem danh sách người trong nhà.
- Bấm "Vào nhà" thì gọi `redeemFamilyInvite` như hiện nay:
  - mã đã gắn hồ sơ: tài khoản nối vào đúng hồ sơ đó, không tạo hồ sơ mới;
  - mã chưa gắn hồ sơ: máy chủ tạo người mới với tên của tài khoản, như bây giờ.
- **Không bắt điền hồ sơ trước khi vào nhà.** Họ tên lấy từ tài khoản; muốn sửa thì vào Hồ sơ sau.
- Mã sai, hết hạn hay hết lượt dùng lại các câu báo lỗi hiện có.

**Vì sao không để người vào tự chọn "Bạn là ai trong nhà này":** muốn vậy thì phải cho một người chưa vào nhà xem danh sách hồ sơ của nhà, tức là lộ tên, quan hệ, có khi cả ngày sinh của cả nhà cho bất kỳ ai cầm mã. Để người mời gắn sẵn hồ sơ an toàn hơn. Hồ sơ trùng sinh ra lỡ rồi thì vẫn gộp được bằng "Duyệt & Gộp" đang có.

### 3.6 Xin quyền: một màn, một lần

Hiện sau lần đầu vào nhà, hoặc sau "Dùng một mình trước". Chỉ hiện những quyền điện thoại chưa trả lời (khớp L-002).

```
Để Gia Ký nhắc đúng lúc

[chuông] Thông báo
         Nhắc uống thuốc, ngày giỗ, tin nhắn và SOS.      [ Cho phép ]
[ghim]   Vị trí
         Xem thời tiết nơi bạn đang ở.                    [ Cho phép ]

                   Để sau
```

- Mỗi nút chỉ gọi hộp xin quyền của hệ điều hành cho đúng quyền đó. Xong thì dòng đó đổi thành "Đã bật".
- "Để sau" thì vào thẳng Hôm nay. Thông báo vẫn được xin lại đúng lúc người dùng đặt nhắc thuốc (đã có). Vị trí không hỏi lại ở Hôm nay nữa; bật trong Cài đặt.
- Bỏ lời xin quyền thông báo tự động sau khi vào nhà (`requestNotificationPermissionAfterCloudJoin`) ở luồng bắt đầu. Các chỗ khác giữ nguyên.
- Trên web: không có quyền nào cần hỏi thì bỏ qua màn này.

### 3.7 Màn rộng và chế độ người cao tuổi

- **Màn rộng:** mọi màn bắt đầu nằm trong khung 560px ở giữa, như đợt 2 bố cục đã làm.
- **Người cao tuổi:** chữ to, nút to, chữ không xuống dòng (giữ quy tắc chung). Chỉ báo bước ghi "Bước 1/2" chứ không dùng thanh tiến độ nhỏ.

## 4. Thay đổi kỹ thuật (để giao)

| Phần | Việc |
|---|---|
| `onboarding_screen.dart` | Viết lại các bước theo mục 3: chào, chọn một lần, 1/2, 2/2, mời, nhập mã, xem trước, xin quyền. Đổi `_step` số thành enum có tên. |
| `FamilyInviteSection` | Dùng lại trong bước Mời. Mã Thành viên cũng chọn được hồ sơ gắn sẵn. |
| `firebase/functions/src/invites.ts` | Thêm `previewFamilyInvite` chỉ đọc (cần đăng nhập, giới hạn số lần gọi như redeem). Cho mã Thành viên lưu `targetPersonId`. |
| Màn xin quyền | Widget mới `PermissionPrimerScreen`, dùng `alarmService.hasNotificationPermission` và `LocationWeatherService.hasLocationPermission`. |
| Today | Hộp hỏi vị trí chỉ hiện khi chưa đi qua màn xin quyền (người dùng cũ). |
| Test | Viết lại test luồng bắt đầu trong `sign_in_flow_test.dart` và các test onboarding; thêm test xem trước mã, mã gắn hồ sơ không tạo người trùng, màn xin quyền chỉ hiện quyền chưa trả lời. |
| Ảnh chụp | Màn chào và các bước mới ở 4 cỡ; ảnh 390px của màn chào sẽ đổi (có chủ đích). |

## 5. Tiêu chí xong

1. Người mới bấm "Bắt đầu", đăng nhập Google, "Tạo nhà mới", điền tên nhà, "Xong, vào nhà", "Để sau": tới Hôm nay sau đúng 4 màn sau đăng nhập.
2. Người được mời: "Bắt đầu", đăng nhập, "Tôi có mã mời", nhập mã, xem trước, "Vào nhà", "Để sau": tới Hôm nay, không có hồ sơ trùng khi mã đã gắn hồ sơ.
3. Tài khoản đã có nhà đăng nhập lại: vào thẳng Hôm nay, không thấy câu hỏi nào.
4. Không còn màn nào hỏi lại điều người dùng đã chọn.
5. Màn xin quyền chỉ hiện quyền chưa trả lời; "Để sau" không làm hỏng gì.
6. Toàn bộ test qua; ảnh 390px của các màn ngoài luồng bắt đầu không đổi.

## 6. Đã chốt (08/12/2026: đồng ý cả 4 đề xuất)

1. **Mời người thân ngay sau khi tạo nhà:** để một màn riêng như mục 3.4 (đề xuất), hay bỏ hẳn, mời sau trong Cài đặt?
2. **Người được mời tự chọn "Bạn là ai trong nhà này":** đồng ý cách an toàn ở mục 3.5 là người mời gắn sẵn hồ sơ (đề xuất), hay vẫn muốn người vào tự chọn và chấp nhận lộ danh sách người trong nhà cho người cầm mã?
3. **"Dùng một mình trước":** giữ trong màn chọn (đề xuất), hay bỏ để ai cũng phải có nhà?
4. **Thứ tự làm:** làm luồng này trước, hay khoá số lượng nhà và họ (DEC-034) trước? Đề xuất làm luồng này trước, vì khoá số lượng cần hiện thông báo ngay trong các màn này.

## 7. Đã làm (08/12/2026, nhánh claude/wonderful-sagan-es6zcz)

Làm đủ mục 3. Các chỗ làm khác đặc tả:

1. **Ô nhập mã:** một ô to, tự viết hoa, chỉ nhận chữ và số, thay cho 6 ô rời. Dán mã vào một ô dễ hơn, và bàn phím người cao tuổi không phải nhảy ô.
2. **"Bạn là ai" không có ô chọn ảnh:** ảnh Google tự lấy làm ảnh đại diện sau khi tạo nhà (nếu chưa có ảnh). Đổi ảnh sau trong Hồ sơ.
3. **Người cũ đăng nhập lại** vẫn được xin quyền thông báo như trước (không qua màn xin quyền), vì cần đăng ký máy để nhận thông báo đẩy.
4. **Không hiện màn xin quyền** (web, máy tính, hoặc điện thoại đã cho đủ quyền): app vẫn đăng ký nhận thông báo đẩy như cũ. Sau màn xin quyền, nếu thông báo đã được cho thì đăng ký luôn. Bấm "Để sau" khi chưa cho quyền thì chưa nhận thông báo đẩy, tới khi bật trong Cài đặt.
5. **Mã Thành viên gắn hồ sơ** chỉ dùng được một lần. Máy chủ chặn thêm: nếu hồ sơ đó đã có người nhận thì người vào được hồ sơ mới, không chiếm hồ sơ của người khác.
6. **Thoát app giữa chừng** sau khi đã tạo hoặc vào nhà: mở lại thì vào thẳng app, không quay lại màn bắt đầu.

Máy chủ có hàm mới `previewFamilyInvite`, cần `firebase deploy --only functions`.
