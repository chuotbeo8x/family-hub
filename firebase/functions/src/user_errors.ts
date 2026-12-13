// Câu báo lỗi gửi về app theo ngôn ngữ người dùng đang dùng (gói A, DEC-042).
//
// Một cách làm chung cho mọi hàm gọi từ app:
// - Chỗ báo lỗi ném `userError(mã, khoá, tham số)`; câu lấy từ messages.ts.
// - Hàm gọi bọc bằng `inUserLang(...)`: app gửi kèm `lang` trong dữ liệu
//   gọi, lỗi được viết lại theo ngôn ngữ đó trước khi gửi về.
// App cũ không gửi `lang` thì nhận tiếng Việt như trước.
import {
  HttpsError,
  type CallableRequest,
  type FunctionsErrorCode,
} from 'firebase-functions/v2/https';
import { resolveLang, t, type Lang, type MessageKey } from './messages';

type MessageParams = Record<string, string | number>;

/** Lỗi gửi về app, mang theo khoá câu để viết lại theo ngôn ngữ người dùng. */
export class UserError extends HttpsError {
  constructor(
    code: FunctionsErrorCode,
    readonly messageKey: MessageKey,
    readonly messageParams: MessageParams = {},
    details?: unknown,
  ) {
    super(code, t(messageKey, messageParams), details);
  }

  /** Cùng lỗi, câu theo [lang]. */
  inLang(lang: Lang): HttpsError {
    return new HttpsError(
      this.code,
      t(this.messageKey, this.messageParams, lang),
      this.details,
    );
  }
}

/** Tạo lỗi gửi về app từ khoá câu trong messages.ts. */
export function userError(
  code: FunctionsErrorCode,
  key: MessageKey,
  params: MessageParams = {},
  details?: unknown,
): UserError {
  return new UserError(code, key, params, details);
}

/** Ngôn ngữ app gửi kèm trong dữ liệu gọi (`lang`); không có thì tiếng Việt. */
export function langOfCall(data: unknown): Lang {
  if (data === null || typeof data !== 'object') return resolveLang(undefined);
  return resolveLang((data as { lang?: unknown }).lang);
}

/**
 * Bọc hàm gọi từ app: lỗi [UserError] được viết lại theo ngôn ngữ app gửi
 * kèm. Lỗi khác giữ nguyên.
 */
export function inUserLang<T, R>(
  handler: (request: CallableRequest<T>) => Promise<R>,
): (request: CallableRequest<T>) => Promise<R> {
  return async (request) => {
    try {
      return await handler(request);
    } catch (err) {
      if (err instanceof UserError) throw err.inLang(langOfCall(request.data));
      throw err;
    }
  };
}
