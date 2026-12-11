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
