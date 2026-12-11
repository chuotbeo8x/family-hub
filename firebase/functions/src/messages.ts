/**
 * Câu chữ máy chủ gửi tới người dùng (thông báo đẩy, câu báo lỗi).
 *
 * Mọi câu đọc qua `t(khoá, tham số, ngôn ngữ)`, không viết thẳng trong code.
 * Tiếng Việt là bản gốc; mỗi khoá mới phải có đủ mọi ngôn ngữ (test
 * `messages.test.ts` kiểm). Tham số viết dạng `{ten}`.
 */

export type Lang = 'vi' | 'en';

export const DEFAULT_LANG: Lang = 'vi';

const vi = {
  commonFamilyMember: 'Người thân',
  sosPushTitle: 'KHẨN CẤP: {name} vừa bấm SOS',
  sosPushNeedHelp: 'Cần giúp ngay',
  sosPushBattery: 'Pin còn {percent}%',
  sosPushWithLocation: 'Đã gửi kèm vị trí',
  sosPushAddress: 'Địa chỉ: {address}',
  sosPushBody: '{details}. Mở ứng dụng để xem và gọi lại ngay.',
  sosAckSenderTitle: '{name} đang xử lý',
  sosAckSenderBody: '{name} đã nhận báo SOS của bạn.',
  sosAckOthersTitle: '{name} đang xử lý SOS của {sender}',
  sosAckOthersBody: 'Mở để xem vị trí và gọi nếu cần.',
  clanLinkSignInFirst: 'Cần đăng nhập trước khi thực hiện thao tác này.',
  clanLinkBadInput: 'Thông tin chưa hợp lệ. Kiểm tra lại.',
  clanLinkAdminOnly: 'Chỉ quản trị họ mới gắn được tài khoản với người trên cây.',
  clanLinkMemberMissing: 'Tài khoản này không còn ở trong họ.',
  clanLinkPersonMissing: 'Người này chưa có trên cây của họ. Bạn thử lại sau ít phút.',
  clanLinkPersonTaken: 'Người này đã có tài khoản khác gắn vào.',
  reminderLunarDate: '{date} âm lịch',
  reminderLunarDateLeap: '{date} nhuận âm lịch',
  reminderSolarDate: 'Dương lịch {date}',
  reminderAnnivTodayTitle: 'Hôm nay giỗ {who}',
  reminderAnnivSoonTitle: 'Còn {days} ngày tới giỗ {who}',
  reminderAnnivEveTitle: 'Mai giỗ {who}, hôm nay tiên thường',
  reminderAnnivBody: '{lunar} · Dương lịch {solar}',
  reminderEventDefaultTitle: 'Sự kiện âm lịch',
  reminderEventTodayTitle: 'Hôm nay: {title}',
  reminderEventSoonTitle: 'Còn {days} ngày tới: {title}',
  reminderVehicleDefaultName: 'Xe gia đình',
  reminderVehicleInspection: 'Đăng kiểm',
  reminderVehicleRoadFee: 'Phí đường bộ',
  reminderVehicleInsurance: 'Bảo hiểm',
  reminderVehicleTitle: '{label} xe sắp hết hạn: {name}',
  reminderVehicleBody: 'Còn {days} ngày (hạn {due})',
  reminderVehiclePlate: ' · Biển số {plate}',
  reminderShortAnnivToday: 'Giỗ {who} hôm nay',
  reminderShortAnnivEve: 'Tiên thường {who} hôm nay',
  reminderShortAnnivSoon: 'Giỗ {who} còn {days} ngày',
  reminderShortEventToday: '{title} hôm nay',
  reminderShortEventSoon: '{title} còn {days} ngày',
  reminderShortVehicle: 'Xe {name} hết {label} còn {days} ngày',
  reminderShortVehicleNamed: '{name} hết {label} còn {days} ngày',
  reminderShortVehicleNoName: 'Xe hết {label} còn {days} ngày',
  reminderGroupTitle: 'Hôm nay có {count} việc cần nhớ',
  reminderGroupMore: 'và {count} việc khác',
  pushFamilyChatTitle: 'Tin nhắn gia đình từ {name}',
  pushSeniorMailTitle: 'Thư Ông/Bà từ {name}',
  pushFamilyChatEmpty: 'Có tin nhắn mới trong gia đình.',
  pushDmTitle: 'Tin nhắn riêng từ {name}',
  pushDmHidden: 'Tin nhắn mới từ {name}',
  pushClanBoardSenderDefault: 'Ban quản trị họ',
  pushClanBoardEmpty: 'Có thông báo mới trên Bảng tin Dòng họ.',
  pushClanBoardTitle: 'Bảng tin Dòng họ từ {name}',
  pushInviteTitle: '{host} mời dự {event}',
  pushInviteEventDefault: 'Sự kiện',
  pushInviteOpenApp: 'Mở ứng dụng để xem chi tiết và trả lời.',
  pushScholarshipTitleYear: 'Đã mở đợt khuyến học {year}',
  pushScholarshipTitle: 'Đã mở đợt khuyến học',
  pushScholarshipBodyDeadline: 'Nộp thành tích của con cháu trước ngày {deadline}.',
  pushScholarshipBody: 'Mở ứng dụng để nộp thành tích của con cháu.',
  pushTaskDefaultTitle: 'Việc mới',
  pushTaskAssignedBy: '{name} giao việc cho bạn',
  pushTaskAssigned: 'Bạn có việc mới được giao',
  pushTaskDue: '{task} · Hạn {due}',
  pushMemberDefaultName: 'Thành viên mới',
  pushMemberJoinedFamilyTitle: 'Thành viên mới vào gia đình',
  pushMemberJoinedClanTitle: 'Thành viên mới vào dòng họ',
  pushMemberJoinedFamilyBody: '{name} vừa vào nhà.',
  pushMemberJoinedClanBody: '{name} vừa vào dòng họ.',
} as const;

export type MessageKey = keyof typeof vi;

export const MESSAGES: Record<Lang, Record<MessageKey, string>> = {
  vi,
  en: {
    commonFamilyMember: 'Family member',
    sosPushTitle: 'EMERGENCY: {name} pressed SOS',
    sosPushNeedHelp: 'Needs help now',
    sosPushBattery: 'Battery {percent}%',
    sosPushWithLocation: 'Location attached',
    sosPushAddress: 'Address: {address}',
    sosPushBody: '{details}. Open the app to see it and call back now.',
    sosAckSenderTitle: '{name} is handling it',
    sosAckSenderBody: '{name} got your SOS.',
    sosAckOthersTitle: "{name} is handling {sender}'s SOS",
    sosAckOthersBody: 'Open to see the location and call if needed.',
    clanLinkSignInFirst: 'Please sign in first.',
    clanLinkBadInput: 'Some details are not valid. Please check them.',
    clanLinkAdminOnly: 'Only a clan admin can link an account to a person on the tree.',
    clanLinkMemberMissing: 'This account is no longer in the clan.',
    clanLinkPersonMissing: 'This person is not on the clan tree yet. Please try again in a few minutes.',
    clanLinkPersonTaken: 'Another account is already linked to this person.',
    reminderLunarDate: '{date} lunar calendar',
    reminderLunarDateLeap: '{date} leap month, lunar calendar',
    reminderSolarDate: 'Solar date {date}',
    reminderAnnivTodayTitle: "Today is {who}'s death anniversary",
    reminderAnnivSoonTitle: "{days} days until {who}'s death anniversary",
    reminderAnnivEveTitle: "{who}'s death anniversary is tomorrow, today is the eve offering",
    reminderAnnivBody: '{lunar} · Solar date {solar}',
    reminderEventDefaultTitle: 'Lunar event',
    reminderEventTodayTitle: 'Today: {title}',
    reminderEventSoonTitle: '{days} days until: {title}',
    reminderVehicleDefaultName: 'Family vehicle',
    reminderVehicleInspection: 'Inspection',
    reminderVehicleRoadFee: 'Road fee',
    reminderVehicleInsurance: 'Insurance',
    reminderVehicleTitle: 'Vehicle {label} expiring soon: {name}',
    reminderVehicleBody: '{days} days left (due {due})',
    reminderVehiclePlate: ' · Plate {plate}',
    reminderShortAnnivToday: "{who}'s death anniversary today",
    reminderShortAnnivEve: 'Eve offering for {who} today',
    reminderShortAnnivSoon: "{who}'s death anniversary in {days} days",
    reminderShortEventToday: '{title} today',
    reminderShortEventSoon: '{title} in {days} days',
    reminderShortVehicle: 'Vehicle {name} {label} due in {days} days',
    reminderShortVehicleNamed: '{name} {label} due in {days} days',
    reminderShortVehicleNoName: 'Vehicle {label} due in {days} days',
    reminderGroupTitle: 'You have {count} things to remember today',
    reminderGroupMore: 'and {count} more',
    pushFamilyChatTitle: 'Family message from {name}',
    pushSeniorMailTitle: 'Grandparent letter from {name}',
    pushFamilyChatEmpty: 'There is a new message in your family.',
    pushDmTitle: 'Private message from {name}',
    pushDmHidden: 'New message from {name}',
    pushClanBoardSenderDefault: 'Clan admins',
    pushClanBoardEmpty: 'There is a new post on the Clan board.',
    pushClanBoardTitle: 'Clan board post from {name}',
    pushInviteTitle: '{host} invited you to {event}',
    pushInviteEventDefault: 'An event',
    pushInviteOpenApp: 'Open the app to see the details and reply.',
    pushScholarshipTitleYear: 'The {year} education fund round is open',
    pushScholarshipTitle: 'The education fund round is open',
    pushScholarshipBodyDeadline: "Send in the children's achievements before {deadline}.",
    pushScholarshipBody: "Open the app to send in the children's achievements.",
    pushTaskDefaultTitle: 'New task',
    pushTaskAssignedBy: '{name} gave you a task',
    pushTaskAssigned: 'You have a new task',
    pushTaskDue: '{task} · Due {due}',
    pushMemberDefaultName: 'A new member',
    pushMemberJoinedFamilyTitle: 'New member in your family',
    pushMemberJoinedClanTitle: 'New member in your clan',
    pushMemberJoinedFamilyBody: '{name} just joined your family.',
    pushMemberJoinedClanBody: '{name} just joined your clan.',
  },
};

/** Đổi mã ngôn ngữ bất kỳ (ví dụ `en-US`) về ngôn ngữ máy chủ hỗ trợ. */
export function resolveLang(raw: unknown): Lang {
  if (typeof raw !== 'string') return DEFAULT_LANG;
  const code = raw.trim().toLowerCase().split(/[-_]/)[0];
  return code === 'en' ? 'en' : DEFAULT_LANG;
}

/** Câu theo [key] và [lang], thay `{ten}` bằng giá trị trong [params]. */
export function t(
  key: MessageKey,
  params: Record<string, string | number> = {},
  lang: Lang = DEFAULT_LANG,
): string {
  const template = MESSAGES[lang][key] ?? MESSAGES[DEFAULT_LANG][key];
  return template.replace(/\{(\w+)\}/g, (whole, name: string) =>
    name in params ? String(params[name]) : whole,
  );
}
