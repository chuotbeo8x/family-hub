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
} as const;

export type MessageKey = keyof typeof vi;

export const MESSAGES: Record<Lang, Record<MessageKey, string>> = {
  vi,
  en: {
    commonFamilyMember: 'Family member',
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
