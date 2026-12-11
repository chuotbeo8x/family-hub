# Cách giải chuẩn (Patterns)

Chi tiết token và component: `docs/design-system.md`.

Một vấn đề — một cách giải. Trước khi viết mới, xem bảng này.

## Giao diện

| Vấn đề | Cách giải chuẩn | File |
|---|---|---|
| Khoảng cách, lề, đệm | `HubSpacing.xxs/xs/sm/md/lg/xl` (4/8/12/16/24/32), `HubGap.xs` thay `SizedBox(height: 10)` | `core/theme/app_theme.dart`, `core/widgets/hub_components.dart` |
| Thân trang cuộn (lề 16, màn rộng căn giữa 720, đệm đáy khi có nút nổi) | `HubPage` hoặc `hubPagePadding(context, hasFab: true)` | `core/widgets/hub_components.dart` |
| Một mục có tiêu đề + "Xem tất cả" | `HubSection` (hoặc `SectionHeader` nếu tự xếp) | `core/widgets/hub_components.dart` |
| Cỡ chữ | `HubText.title(context)`… (hoặc `HubFontSize.small` trong code cũ); không gõ số | `core/theme/app_theme.dart` |
| Màu theo ý nghĩa | `HubColors.success(context).tint / .onTint / .fg` | `core/theme/app_theme.dart` |
| Nút | `HubButton(kind: …, size: …)` | `core/widgets/hub_kit.dart` |
| Danh sách gọn | `HubListGroup` + `HubListRow` | `core/widgets/hub_kit.dart` |
| Bảng trượt / hộp thoại | `showHubSheet`, `showHubDialog` | `core/widgets/hub_kit.dart` |
| Ô nhập | `HubTextField(optional: true)` | `core/widgets/hub_kit.dart` |
| Đang tải / mất mạng / chạm giới hạn gói | `HubSkeleton`, `HubOfflineBar`, `showHubUpgradeSheet` | `core/widgets/hub_kit.dart` |
| Báo trước khi chạm giới hạn miễn phí (DEC-034) | `if (await stopIfOverLimit(context, (l) => l.checkXxx(...))) return;`; Quỹ họ/Khuyến học: `stopIfClanModuleLocked`, `ClanModuleLockedBanner`. Không đọc được thì không chặn | `core/widgets/usage_limit_sheet.dart`, `core/cloud/usage_limits.dart` |
| Buộc cập nhật khi bản app quá cũ (DEC-035) | Số tối thiểu ở `appConfig/version`, sửa ở trang quản trị → Phiên bản app; `AppUpdateGate` bọc cả app. Không đọc được thì không chặn | `core/cloud/app_update_policy.dart`, `core/widgets/app_update_gate.dart`, `docs/buoc-cap-nhat.md` |
| Chuyển động | `HubMotion.of(context, HubMotion.normal)` | `core/theme/app_theme.dart` |
| Màu nhấn dùng làm chữ (đọc được ở chế độ tối) | `AppTheme.accentText(context, color)` | `core/theme/app_theme.dart` |
| Chữ trên nền nhạt cùng màu (nhãn, nút tonal) | `AppTheme.onAccentTint(context, color)` | `core/theme/app_theme.dart` |
| Nút nền màu chữ trắng với màu tuỳ ý | `AppTheme.readableOnWhiteText(color)` | `core/theme/app_theme.dart` |
| Danh sách trống | `HubEmptyState` (một câu + nút làm việc đầu tiên) | `core/widgets/hub_components.dart` |
| Thông báo ngắn, Hoàn tác, Thử lại | `showHubSnackBar(context, msg, onUndo: …)` hoặc `actionLabel: 'Thử lại', onAction: …` | `core/widgets/hub_components.dart` |
| Xoá có thể khôi phục | `deleteWithUndo(context, state: state, message: 'Đã xoá …', delete: …)` | `core/widgets/hub_components.dart` |
| Lọc theo Cá nhân/Gia đình/Dòng họ | `HubSpaceFilterBar` (ô "Tất cả" + 3 ô, giữ kiểu này — DEC-025) | `core/widgets/hub_components.dart` |
| Danh sách nhiều mục cùng loại (thông báo…) | Chia mục bằng `SectionHeader`, một `SoftSurfaceCard` mỗi mục, các dòng ngăn bằng `Divider(indent: 64)`; gom ≥2 mục cùng loại thành một dòng mở ra (`groupNotifications`) | `features/inbox/presentation/notification_grouping.dart` |
| Xoá không hoàn tác được | `confirmDeleteDialog` (nút "Xoá vĩnh viễn", "Giữ lại"), nói rõ mất gì | `core/widgets/hub_components.dart` |
| Form thêm/sửa | `openFullScreenForm` — một nút Lưu ghim đáy, chống bấm 2 lần | `core/widgets/hub_components.dart` |
| Chữ cái avatar | `personInitials(name)` / `PersonMonogramAvatar` | `core/widgets/hub_components.dart` |
| Tiền | `formatVnd(x)` → "21.030.000 đ"; `formatVndDigits(x)` → "21.030.000"; dấu đ đứng riêng (ô nhập `suffixText`) dùng `vndSign`. Không viết `'${formatVndDigits(x)} đ'` bằng tay | `core/utils/money_format.dart` |
| Chữ hiển thị (nút, tiêu đề, câu báo, thông báo trên máy) | Thêm khoá vào `lib/l10n/app_vi.arb` **và** `app_en.arb`, dùng `context.l10n.tenKhoa` trong màn hình, `appL10n.tenKhoa` khi không có `context`. Không viết thẳng câu trong code; CI (`tool/check_l10n.dart`) báo khi dòng mới có câu tiếng Việt. Từ ngữ theo `docs/thuat-ngu.md` | `core/l10n/app_locale.dart`, `lib/l10n/` |
| Chuyển chữ cũ sang tệp ngôn ngữ (Đợt 4, Q1) | Mỗi PR một khu vực. Khoá đặt theo khu vực (`today…`), chữ dùng chung nhiều nơi đặt `common…` (`commonToday`, `commonCall`, `commonUndo`, `commonViewAll`, `commonMoreOptions`). Câu có số đếm dùng dạng số nhiều ICU `{count, plural, other{…}}` ở cả hai tệp (`check_l10n` chỉ coi `{ten}` hoặc `{ten,` là tham số). Câu nhiều khu vực dùng thì đặt `common…` (`commonAnniversaryOf`, `commonDateLine`, `commonPhoneNumberOf`, `commonHomeAddress`, `commonDate`, `commonPrevMonth`). Số chỉ hiện trong ngoặc như "Việc hôm nay (3)" truyền vào dạng chữ. Hàm thuần không có `context` nhận thêm `[AppLocalizations? l10n]`, mặc định `appL10n`, màn hình truyền `context.l10n`. Hàm thuần đã có tham số tên thì thêm `AppLocalizations? l10n` cũng theo tên (`emergencyCardLines(state, l10n: …)`). Bỏ `const` của widget bọc chữ vừa chuyển. Chữ là **dữ liệu** (nhãn lấy từ `app_state` như `contextTag`, `conditionLabel`) để lại tới khi tách `app_state`. Giá trị dùng để so sánh (như mục "Tất cả" trong danh sách chi) không được là chữ hiển thị: đặt hằng nội bộ (`GenealogyState.allBranches`, chuỗi rỗng) và đổi ra chữ lúc vẽ (`commonAll`). Khoá dùng chung đã có thêm: `commonGenealogy`, `commonGeneration`, `commonAlive`, `commonPassedAway`, `commonDeceased` ("đã khuất"), `commonPeopleCount`, `commonUnknown`, `commonNone`, `commonAdd`, `commonMore`, `commonGender`, `commonMale`, `commonFemale`, `commonCopy`, `commonPaste`, `commonZoomIn`, `commonZoomOut` | `features/today/today_summary.dart`, `lib/l10n/` Khi một bảng tên tiếng Việt còn dùng cho dữ liệu hay báo cáo (như `fundModeLabels` cho PDF), màn hình đổi khoá thành chữ qua một hàm `switch` trong tệp màn và có test giữ bản tiếng Việt hai bên khớp nhau. Khoá chung thêm: `commonAmount`, `commonFewer`, `commonTakePhoto`, `commonChoosePhoto`, `commonCannotOpenImage`. Tên trên mô hình (như `SpaceAccessLevel.labelFor`) nhận thêm `[AppLocalizations? l10n]`; nơi khác cần tên cấp quyền thì gọi hàm này, không viết danh sách riêng. Báo sau một lần `await` thì lấy chữ lúc báo (`_snackL((l) => l.…)`), không giữ `context` cũ. Khoá chung thêm: `commonCancel`, `commonContinue`, `commonClan`, `commonRetry`, `commonChange`, `commonRemove`, `commonInviteCode`. Bảng tên cố định (`const Map` khoá → chữ tiếng Việt) chỉ để hiện thì đổi thành danh sách giá trị cộng một hàm đặt tên (`clanSideKeys` + `clanSideLabel(side, l10n)`). Trong form mở bằng `builder: (pageCtx, …)` dùng `pageCtx.l10n`. Khoá chung thêm: `commonPersonal`, `commonFamily`, `commonRelative`, `commonBirthDate`, `commonBloodType`, `commonPaternalSide`, `commonMaternalSide`, `commonInLawFamily`, `commonDaysCount`, `commonHoursCount`, `commonMinutesCount`. Lớp có tên cố định (như các chỗ trên trang quản trị) thì dùng hàm `labelIn(AppLocalizations t)` thay cho getter `label`. Tham số câu mặc định của widget chung (`empty`) để `null` và đổi ra chữ lúc vẽ. Khoá chung thêm: `commonChooseDay`, `appName`. Tên trên enum của mô hình (`RsvpStatus`, `InvitationKind`) theo cách của `AppSpace`: `label => labelIn()` cho dữ liệu, màn hình gọi `labelIn(context.l10n)`. Dạng số nhiều phải bọc cả câu (`{count, plural, other{{count} người, nhiều thế hệ}}`), không để chữ nằm ngoài. Khoá chung thêm: `commonMemberCount`, `commonBornOn`, `commonEditProfile`, `commonClanName`, `commonYearN`, `commonCallPerson`, `commonEventName`, `commonKind`, `commonInvitationLine`, `commonClanHeadLine`. Tên trên mô hình mà không còn nơi nào gọi thì xoá luôn, không chuyển. Khoá chung thêm: `commonAllSpaces`, `commonMarkTaken`, `commonConfirm`, `commonView`, `commonReject`, `commonApprove`, `commonRevoke`, `commonSend`, `commonViewProfile`, `commonAddWithPlus`, `commonVaccinatedOn`, `commonViewPhoto`. Số viên thuốc dùng `pillCountText`. Tên loại thành tích khuyến học dùng `scholarshipCategoryLabel`. Tên ngắn của thứ (T2…CN) dùng `weekdayShortName`; chỗ còn tự viết (Sổ tay, việc nhà trong `app_state`) đổi theo khu vực của nó. Giá trị lưu bằng chữ Việt (học kỳ, xếp loại, việc bảo dưỡng xe) giữ nguyên khi lưu, chỉ đổi lúc hiện qua hàm `…Label` (`vehicleServiceLabel`). Đừng ghép mảnh câu rồi sửa bằng `replaceFirst`; viết mỗi trường hợp thành một câu riêng. Khoá chung thêm: `commonDaysOverdue`, `commonLog`, `commonDone`. Tên đầy đủ của thứ (Thứ 2…Chủ nhật) dùng `weekdayName`. Khoá chung thêm: `commonWeekdayMon`…`commonWeekdaySun`, `commonPrevWeek`, `commonNextWeek`, `commonThisWeek`, `commonWeekRange`, `commonDietTitle`, `commonLogToMoney`, `commonCreate`, `commonWeekdayDate`, `commonDueSoonCount`, `commonCost`, `commonRemoveFromHistory`, `commonLock`, `commonUpdate`, `commonRelationship`. |
| Ghi mà người dùng cần biết chắc đã tới máy chủ (báo khẩn SOS) | `TrackedRemoteStore.applyTracked(ops, timeout: …)`: `confirmed` false nghĩa là lô còn nằm chờ trên máy, chờ `serverAck` rồi mới báo "Đã gửi". `apply` thường coi lô quá hạn chờ là đã gửi nên không dùng cho việc này | `core/sync/remote_store.dart`, `core/cloud/sos_alert_service.dart` |
| Ngày giỗ âm sang dương | Theo năm âm: `VietnameseLunarCalendar.getDeathAnniversarySolar` (ngày 30 tháng thiếu lùi về 29). Theo năm dương (thẻ, PDF): `anniversariesInSolarYear` (0, 1 hoặc 2 lần). Mã một lần giỗ: `anniversaryOccurrenceKey` (theo năm âm). Máy chủ dùng `lunarToSolarSafe`; cả hai kiểm bằng `test-fixtures/lunar_anniversary_cases.json` | `core/utils/lunar_calendar.dart`, `firebase/functions/src/lunar.ts` |

## Máy chủ

| Vấn đề | Cách giải chuẩn | File |
|---|---|---|
| Giới hạn theo gói (số người, dung lượng, số nhà tạo…) | Số ở `appConfig/limits` + `DEFAULT_LIMITS`; đếm vào `spaceUsage` / `userUsage` bằng trigger; luật đọc số đã đếm. Thêm giới hạn mới: thêm số ở cả `DEFAULT_LIMITS` và `defaultLimits()` của luật (test so hai bản). Ghi dồn có thể lọt quá số: trigger của bản ghi mới xếp hạng nó bằng `rankOf` (lúc tạo hoặc lần ghi, rồi theo mã), ngoài N thì tự dọn chính nó (`handleSpaceCreatedOrDeleted`, `trimClanPersonOverflow`, `trimVaultOverflow`) | `firebase/functions/src/limits.ts`, `docs/gioi-han-mien-phi.md` |
| Câu chữ gửi người dùng (thông báo đẩy, câu báo lỗi) | `t('khoa', { thamSo }, lang)`; thêm khoá vào mọi ngôn ngữ trong `MESSAGES` (test so khoá và tham số). Thông báo đẩy truyền `text: (lang, device) => ({ title, body })` cho `sendPushToUids`, không truyền `title`/`body` cố định: máy chủ gọi hàm này cho từng máy với ngôn ngữ máy ghi ở trường `language` (`deviceLang`, thiếu thì tiếng Việt). Chữ người dùng nhập (tên, nội dung tin) đọc ra ngoài hàm, chỉ chữ mặc định gọi `t` bên trong | `firebase/functions/src/messages.ts`, `firebase/functions/src/fcm.ts` |
| Trigger gửi thông báo đúng một lần, có chạy lại khi lỗi tạm thời | Bật `retry: true`; nhận gửi bằng dấu `{nhà}/sentReminders/{khoá}` trong transaction (`sending` → `sent`, dấu `sending` cũ hơn 2 phút được nhận lại); gửi hỏng hết thì xoá dấu và ném lỗi; sự kiện quá cũ thì bỏ | `firebase/functions/src/sos.ts` |
| Ô mở quyền đọc dữ liệu riêng (ví dụ `personId` của thành viên, mở tin nhắn riêng) | Luật cấm sửa ô đó từ app (`affectedKeys().hasAny([...])`); chỉ đổi qua Cloud Function kiểm quyền trong một transaction. App gọi qua `SpaceMembershipClient` (bản Memory làm y hệt máy chủ cho test) | `firebase/functions/src/clan_members.ts`, `firebase/firestore.rules` |
| Nhận bản ghi từ server khi máy này còn phần sửa chưa gửi | Trộn từng ô với `syncMergeEdited` (gốc là bản server, đặt lại ô máy này đã đổi so với shadow, cùng ô thì bản ghi sau thắng); máy khác xoá mục đang sửa dở thì giữ lại, không gửi, báo qua `SyncEngine.conflicts` để hỏi người dùng | `mobile/lib/core/sync/sync_merge.dart`, `mobile/lib/core/widgets/sync_conflict_prompter.dart` |
| Thông báo đẩy không khẩn rơi vào giờ yên lặng | Tính giờ theo `timezoneOffsetMinutes` của máy (`deviceMinutesOfDay`); tin nhắc thì gọi `sendPushToUids` với `deferIfQuiet: true` để hẹn gửi lúc hết giờ yên lặng thay vì bỏ | `firebase/functions/src/fcm.ts`, `firebase/functions/src/pending_pushes.ts` |
| Nhắc giỗ người trên cây họ | Lọc người nhận theo phạm vi họ chọn bằng `isAnniversaryInScopeFor`, làm y hệt `FamilyHubState.isAnniversaryInScope` của app | `firebase/functions/src/anniversary_scope.ts` |
| Trả góp có lãi | Tách mỗi kỳ trả bằng `LoanRecord.splitPayment`: lãi tính trên dư nợ trước, chỉ phần gốc trừ dư nợ; lưu phần gốc của kỳ để huỷ đúng | `mobile/lib/core/state/app_state.dart` (`toggleLoanPaid`) |
| Chia một số tiền cho nhiều người | `splitAmounts` (bước tròn chọn theo tổng và phần nhỏ nhất, phần dư rải mỗi người một bước); không tự chia rồi cộng dồn phần lẻ cho một người | `mobile/lib/core/state/tools_models.dart` |
| Mã PIN hoặc mã bí mật ngắn người dùng gõ để mở khoá | Băm bằng PBKDF2 có muối ngẫu nhiên (`VaultCryptoService.hashPin`), so khớp kiểu không lộ thời gian; khoá nhập sai bằng `PinGuard` (5 lần miễn phí, rồi 30 giây gấp đôi tới 15 phút), lưu bộ đếm ở chỗ chỉ thuộc máy này; màn hình hỏi `appPinLockMessage` trước và sau khi thử | `mobile/lib/core/security/pin_guard.dart`, `mobile/lib/core/widgets/app_pin_lock_message.dart` |
| Thành viên tự ghi khoản đóng góp | Luật chỉ nhận khoản của chính mình (`personId` = hồ sơ của mình), số tiền nguyên dương, chưa xác nhận, không phải bút toán huỷ; `clanCanWriteItem` trong app làm y hệt | `firebase/firestore.rules` (`memberContributionValid`), `mobile/lib/core/sync/clan_permissions.dart` |
| Hàm gọi được khi chưa đăng nhập, nhận mã ngắn người dùng gõ | Giới hạn số lần nhập sai theo địa chỉ mạng: khoá `redeemRateKey(request.rawRequest)` (mã băm, không lưu địa chỉ), kiểm trước bằng `assertSeniorRedeemAllowed`, mỗi lần sai gọi `recordSeniorRedeemFail`; bộ đếm ở `rateLimits/` chỉ máy chủ đụng vào. Mã ngắn thì cho hạn ngắn và một lượt, siết ở cả luật lẫn hàm | `firebase/functions/src/invites.ts`, `firebase/firestore.rules` |
| Ảnh trong Storage gắn với hồ sơ riêng (chỉ người nộp và người phụ trách xem) | Luật đọc tách theo mục: ảnh công khai nhận ra bằng tiền tố mã (`aw_*`), ảnh hồ sơ thì kiểm `submittedById` của hồ sơ trên Firestore hoặc tiền tố `sub_<uid>_` khi hồ sơ chưa có; giữ trong 2 lần đọc Firestore mỗi lần kiểm | `firebase/storage.rules` (`canReadClanScholarship`) |
| Ký bản release Android | Khoá upload qua `android/key.properties`; không có thì build release dừng (`gradle.taskGraph.whenReady`), khoá dev chỉ dùng khi bật `GIAKY_DEV_SIGNING=1` cho bản cài thử | `mobile/android/app/build.gradle.kts`, `.github/workflows/build-apk.yml` |

## Thuật ngữ (đã chốt 29/11/2026)

| Khái niệm | Dùng | Không dùng |
|---|---|---|
| Nhóm dùng chung dữ liệu | **Cá nhân** · **Gia đình** · **Dòng họ** | "không gian", "tổ ấm", "sổ" trong chữ người dùng thấy |
| Cây dòng họ | **Gia phả** (sổ), **cây gia phả** (sơ đồ) | Cây Phụ Hệ, Phả hệ |
| Tiền | **Thu chi** (mục), **Quỹ chung** (số dư chung của nhà), **Quỹ họ** | Thu & Chi, Tài Chính viết hoa |
| Giấy tờ | **Két giấy tờ** | Két Giấy Tờ |
| Người trong nhóm | **Thành viên**; "người thân" chỉ trong câu tình cảm | |
| Phần trong Sổ tay | **Mục** | mô-đun, chức năng |
| Màn theo tab | **Lịch**, **Hôm nay** | "Tab Lịch" |
| Bỏ dấu | **Huỷ**, **Tuỳ chọn**, **thuỷ**, **Xoá**, **Khoá**, **khoẻ**, **uỷ**… (dấu trên chữ cái thứ hai) | Hủy, tùy chọn, Xóa, Khóa |
| Trả lời lời mời | **Đi dự**, **Chưa chắc**, **Không đi** | RSVP |
| Mã đăng nhập | **Mã 6 số** | OTP, mã xác thực |
| Xe, thiết bị | **Phương tiện**, **Gia dụng**; chi phí xe vào danh mục **Xe cộ** | |
| Quyền (09/12) | **Quản trị**, **Đồng quản trị** (nhà), **Phụ trách chi** (họ), **Thành viên**, **Chỉ xem** | quản trị viên, quản trị viên số, biên tập viên chi, người quản lý |
| Vào nhóm (09/12) | **Mã mời**; động từ **vào** (vào nhà, vào họ) | tham gia, gia nhập, mã gia đình |
| Nút sửa, lưu (09/12) | **Sửa**, **Lưu**, **Xong** (bước cuối không có gì để lưu) | Chỉnh sửa, Cập nhật (làm nút) |
| Nơi thờ, người mất (09/12) | **nhà thờ họ**, **đã khuất** | từ đường (trừ dữ liệu cũ), đã mất |
| Mạng (09/12) | **trên mạng**, **cập nhật**, **lưu Két lên tài khoản**, **Bạn cần đăng nhập lại** | máy chủ, đồng bộ, phiên, xác thực |

Bảng đầy đủ (số chỗ, lý do, tiếng Anh, khái niệm không dịch thẳng, ngoại lệ): `docs/thuat-ngu.md`.

**Viết hoa:** tiêu đề, tên mục, tên nhóm, nút chỉ viết hoa chữ đầu ("Tài sản & giấy tờ", "Ghi chú nhanh"). Giữ viết hoa cho tên riêng: tên người, địa danh, ngày lễ (Tết Trung Thu, Rằm Tháng Giêng), tiết khí, sao trong Tử vi, "Sổ vàng".
