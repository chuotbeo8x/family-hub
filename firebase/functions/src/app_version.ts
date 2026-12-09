// Buộc cập nhật khi bản app quá cũ (DEC-035).
//
// Số bản (build) tối thiểu cho từng nền tảng nằm ở `appConfig/version`:
//   { minBuild: { android: 5, web: 5 }, updatedAtMs, updatedBy }
// App đọc tài liệu này (luật cho mọi người đọc `appConfig/*`), so với số bản
// đang chạy (số sau dấu + trong mobile/pubspec.yaml) và chặn khi thấp hơn.
// Thiếu số hoặc 0 = không chặn. Chỉ trang quản trị ghi, qua hàm `systemAdmin`.
import { HttpsError } from 'firebase-functions/v2/https';

export const VERSION_DOC = 'appConfig/version';
export const VERSION_PLATFORMS = ['android', 'web'] as const;
export type VersionPlatform = (typeof VERSION_PLATFORMS)[number];
export type MinBuilds = Record<VersionPlatform, number>;

/** Trần cho số bản: Google Play nhận versionCode tới 2.100.000.000. */
export const MAX_BUILD = 2_100_000_000;

/** Đọc số trong tài liệu; thiếu hoặc sai kiểu coi như 0 (không chặn), như app. */
export function readMinBuilds(raw: unknown): MinBuilds {
  const src =
    raw && typeof raw === 'object' ? (raw as Record<string, unknown>).minBuild : undefined;
  const out = {} as MinBuilds;
  for (const p of VERSION_PLATFORMS) {
    const v = src && typeof src === 'object' ? (src as Record<string, unknown>)[p] : undefined;
    out[p] = typeof v === 'number' && Number.isInteger(v) && v > 0 ? v : 0;
  }
  return out;
}

/** Kiểm số trang quản trị gửi lên: đủ mọi nền tảng, số nguyên 0..MAX_BUILD. */
export function parseMinBuilds(raw: unknown): MinBuilds {
  if (!raw || typeof raw !== 'object') {
    throw new HttpsError('invalid-argument', 'Thiếu số bản tối thiểu.');
  }
  const out = {} as MinBuilds;
  for (const p of VERSION_PLATFORMS) {
    const v = (raw as Record<string, unknown>)[p];
    if (typeof v !== 'number' || !Number.isInteger(v) || v < 0 || v > MAX_BUILD) {
      throw new HttpsError('invalid-argument', 'Số bản phải là số nguyên từ 0 trở lên.');
    }
    out[p] = v;
  }
  return out;
}
