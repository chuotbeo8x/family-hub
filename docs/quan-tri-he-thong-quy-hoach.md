# Quy hoạch trang quản trị hệ thống

Mục đích: chốt trước khung của trang quản trị, để sau này thêm chức năng nào cũng đã có chỗ sẵn, không phải xếp lại.

## 1. Khung chung

```
┌──────────────┬──────────────────────────────────────────────┐
│ [icon] Gia Ký│  [ Ô tìm: người, nhà, họ, tên, email, mã ]   │
│              ├──────────────────────────────────────────────┤
│ Tổng quan    │  Đường dẫn: Tìm "lan" > Minh > Nhà Lan       │
│ Tìm          │                                              │
│              │  Nội dung trang                              │
│ HỖ TRỢ       │                                              │
│  Yêu cầu     │                                              │
│              │                                              │
│ KINH DOANH   │                                              │
│  Gói         │                                              │
│  Liên kết    │                                              │
│              │                                              │
│ TRUYỀN THÔNG │                                              │
│  Thông báo   │                                              │
│              │                                              │
│ CẤU HÌNH     │                                              │
│  Đăng nhập   │                                              │
│  Tính năng   │                                              │
│  Phiên bản   │                                              │
│              │                                              │
│ HỆ THỐNG     │                                              │
│  Quản trị viên│                                             │
│  Nhật ký     │                                              │
│ ─────────────│                                              │
│ email   [ra] │                                              │
└──────────────┴──────────────────────────────────────────────┘
```

Nguyên tắc:

- **Một ô tìm luôn ở trên.** Người, nhà, họ là một mạng lưới, không tách thành ba danh sách rời.
- **Trang chi tiết là trung tâm.** Mọi thao tác trên một người, một nhà hay một họ đều nằm ở trang của đối tượng đó. Các mục bên trái chỉ là danh sách lọc sẵn, bấm vào vẫn mở trang chi tiết.
- **Mỗi trang có địa chỉ riêng** (ví dụ `/#/nguoi/abc123`, `/#/nha/F1`), để dán link cho nhau và bấm lùi của trình duyệt dùng được.
- **Mục chưa làm thì không hiện.** Không có trang trống ghi "sắp có".

## 2. Các mục và chỗ của từng chức năng

| Nhóm | Mục | Chứa gì | Hiện trạng |
|---|---|---|---|
| | **Tổng quan** | Số liệu; danh sách "cần xử lý": nhà không còn quản trị, yêu cầu chưa xử lý, gói sắp hết hạn | Có số liệu. Danh sách cần xử lý: làm sau |
| | **Tìm** | Người, nhà, họ; lọc theo loại; người đang khoá | Có |
| Hỗ trợ | **Yêu cầu** | Xin xoá tài khoản (từ trang web), phản hồi và báo lỗi gửi từ app, báo cáo vi phạm | Làm sau |
| Kinh doanh | **Gói** | Các nhà, họ đang dùng gói Mở rộng, ngày hết hạn, lịch sử đổi gói. Đổi gói vẫn làm ở trang nhà hoặc họ | Đổi gói đã có ở trang chi tiết. Danh sách: làm sau |
| Kinh doanh | **Thanh toán** | Giao dịch, hoá đơn | Khi có thu phí |
| Kinh doanh | **Liên kết** | Đối tác liên kết (affiliate), mã giới thiệu, lượt bấm, hoa hồng | Khi đủ người dùng |
| Truyền thông | **Thông báo** | Gửi thông báo đẩy cho tất cả hoặc theo nhóm; dải thông báo trong app | Làm sau |
| Cấu hình | **Đăng nhập** | Web chỉ đăng nhập bằng QR, các cách đăng nhập được bật | Công tắc QR đang nằm ở Tổng quan, chuyển sang đây |
| Cấu hình | **Tính năng** | Bật hoặc tắt từng chức năng cho toàn hệ thống hoặc theo gói | Làm sau |
| Cấu hình | **Phiên bản** | Bản app thấp nhất còn dùng được, buộc cập nhật | Làm sau |
| Hệ thống | **Quản trị viên** | Ai là quản trị hệ thống, vai trò từng người (toàn quyền, hỗ trợ, chỉ xem) | Hiện sửa trong Console. Làm sau |
| Hệ thống | **Nhật ký** | Mọi thao tác ở trang quản trị | Có |

## 3. Trang chi tiết: chỗ cắm thêm

Mỗi trang chi tiết chia thành các khung. Chức năng mới thêm thành khung mới, không thêm trang riêng.

**Trang người**

- Đầu trang: tên, email, trạng thái; các nút Khoá, Đăng xuất mọi máy, Xoá. *(có)*
- Thuộc về: nhà, họ, vai trò, bấm sang được. *(có)*
- Tài khoản: cách đăng nhập, ngày tạo, lần hoạt động cuối, mã. *(có)*
- Sau này: thiết bị và phiên bản app; yêu cầu và phản hồi của người này; nhật ký thao tác liên quan; mã giới thiệu nếu có liên kết.

**Trang nhà / trang họ**

- Đầu trang: tên, mã, gói; nút Đổi gói. *(có)*
- Thành viên: tên bấm sang người, email, vai trò, nút ⋮ Trao quyền quản trị. *(có)*
- Dòng họ liên quan / Các nhà trong họ. *(có)*
- Sau này: dung lượng ảnh đã dùng; lịch sử gói và thanh toán; tính năng riêng bật cho nhà hoặc họ này; nhật ký liên quan.

## 4. Quy ước khi thêm chức năng

**Giao diện:** mỗi mục bên trái là một dòng khai báo (nhóm, tên, icon, trang). Thêm mục mới thì thêm một dòng, không sửa khung.

**Máy chủ:**

- Vẫn một hàm `systemAdmin`, tên lệnh đặt theo nhóm: `support.*`, `plans.*`, `notify.*`, `config.*`, `admins.*`.
- Lệnh có ghi luôn ghi vào Nhật ký.

**Quyền:** khi có nhiều quản trị viên, mỗi lệnh khai báo vai trò tối thiểu: toàn quyền, hỗ trợ hoặc chỉ xem.

## 5. Việc làm ngay nếu duyệt khung này

1. Thanh bên chia nhóm theo bảng trên. Chỉ hiện mục đã có: Tổng quan, Tìm, Cấu hình > Đăng nhập, Hệ thống > Nhật ký.
2. Chuyển công tắc QR từ Tổng quan sang Cấu hình > Đăng nhập.
3. Mỗi trang có địa chỉ riêng, nút lùi của trình duyệt dùng được.
4. Trang Tìm có lọc: Tất cả, Người, Nhà, Dòng họ, Đang khoá.
5. Tổng quan thêm khung "Cần xử lý" với thứ đã có dữ liệu: nhà hoặc họ không còn quản trị, tài khoản đang khoá.
6. Mục bên trái khai báo theo danh sách để sau này chỉ thêm dòng.
