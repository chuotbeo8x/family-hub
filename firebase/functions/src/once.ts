/**
 * Chống xử lý một sự kiện hai lần.
 *
 * Cloud Functions giao sự kiện theo kiểu "ít nhất một lần": cùng một sự kiện
 * (cùng `event.id`) có thể tới hai lần. Việc nào không được làm hai lần
 * (gửi thông báo đẩy, cộng/trừ bộ đếm) thì giành một dấu trong
 * `processedEvents/{việc}_{mã sự kiện}` trước: dấu đã có là đã làm rồi.
 *
 * Một thay đổi Firestore gửi cùng một `event.id` cho mọi hàm đang nghe nó,
 * nên mỗi việc dùng một tên riêng (`push`, `usage`) để không giành nhầm dấu
 * của nhau. Dấu tự xoá sau 7 ngày (TTL trên trường `expireAt`, khai trong
 * `firebase/firestore.indexes.json`).
 */
import type { DocumentReference, Firestore } from 'firebase-admin/firestore';

export const PROCESSED_EVENTS_COLLECTION = 'processedEvents';
const MARKER_TTL_MS = 7 * 86_400_000;

/** Tên việc cần chống làm lặp. Mỗi việc một tên. */
export type OnceScope = 'push' | 'usage';

/** Mã Firestore khi `create()` gặp tài liệu đã có (gRPC ALREADY_EXISTS). */
const ALREADY_EXISTS = 6;

/** Chỗ lưu dấu của một việc cho một sự kiện. */
export function eventMarkerRef(
  db: Firestore,
  scope: OnceScope,
  eventId: string,
): DocumentReference {
  const safeId = eventId.replace(/\//g, '_');
  return db.doc(`${PROCESSED_EVENTS_COLLECTION}/${scope}_${safeId}`);
}

/** Nội dung dấu: lúc ghi và lúc tự xoá. */
export function eventMarkerData(
  nowMs: number,
  extra: Record<string, unknown> = {},
): Record<string, unknown> {
  return { ...extra, at: nowMs, expireAt: new Date(nowMs + MARKER_TTL_MS) };
}

/**
 * Giành dấu cho việc [scope] của sự kiện [eventId].
 * Trả `true` nếu lần này được làm, `false` nếu sự kiện đã được xử lý rồi.
 */
export async function claimEventOnce(
  db: Firestore,
  scope: OnceScope,
  eventId: string,
  nowMs: number = Date.now(),
): Promise<boolean> {
  try {
    await eventMarkerRef(db, scope, eventId).create(eventMarkerData(nowMs));
    return true;
  } catch (err) {
    if ((err as { code?: unknown } | null)?.code === ALREADY_EXISTS) {
      return false;
    }
    throw err;
  }
}
