/**
 * Gửi những tin nhắc đã hẹn lại vì máy đang trong giờ yên lặng
 * (`users/{uid}/pendingPushes`, ghi bởi `sendPushToUids` với `deferIfQuiet`).
 * Chỉ đọc tin đã tới giờ gửi, mỗi 15 phút.
 */
import {
  FieldValue,
  getFirestore,
  Timestamp,
  type DocumentReference,
  type Firestore,
} from 'firebase-admin/firestore';
import { getMessaging } from 'firebase-admin/messaging';
import { onSchedule } from 'firebase-functions/v2/scheduler';
import { ensureDefaultApp } from './firebase_app';
import {
  buildMulticast,
  deviceMinutesOfDay,
  isInvalidTokenError,
  quietHoursEndAt,
  shouldSuppressByQuietHours,
  spacesFromPushData,
  type DeviceDoc,
  type MessagingLike,
} from './fcm';

const REGION = 'asia-southeast1';
const BATCH_LIMIT = 200;
/** Tin hẹn quá lâu (máy tắt lâu, đổi giờ yên lặng liên tục) thì bỏ. */
const MAX_AGE_MS = 2 * 24 * 60 * 60 * 1000;
const RETRY_DELAY_MS = 15 * 60 * 1000;
const MAX_SEND_ATTEMPTS = 5;
/** Một lượt giữ quyền gửi một tin trong bao lâu (đủ cho một lần gửi). */
const CLAIM_MS = 5 * 60 * 1000;

export interface PendingPushesResult {
  sent: number;
  rescheduled: number;
  dropped: number;
}

function asString(raw: unknown): string {
  return typeof raw === 'string' ? raw : '';
}

function asCategoryKeys(rawKeys: unknown, fallbackSingle: string): string[] {
  const keys = Array.isArray(rawKeys)
    ? rawKeys
        .filter((v): v is string => typeof v === 'string')
        .map((v) => v.trim())
        .filter((v) => v.length > 0)
    : [];
  if (keys.length > 0) return keys;
  const single = fallbackSingle.trim();
  return single.length > 0 ? [single] : [];
}

/**
 * Nhà/họ mà tin nói tới. Tin cũ chưa có `spaces` thì lấy từ data.
 */
function pushSpaces(
  raw: unknown,
  data: Record<string, string>,
): string[] {
  if (Array.isArray(raw)) {
    return raw.filter((v): v is string => typeof v === 'string');
  }
  return spacesFromPushData(data);
}

/**
 * Người nhận còn ở mọi nhà/họ mà tin nói tới không. Đã rời (hoặc bị mời ra)
 * một nơi thì không gửi, để không lộ việc của nơi đó.
 */
async function stillMemberOfAll(
  db: Firestore,
  uid: string,
  spaces: string[],
): Promise<boolean> {
  for (const key of spaces) {
    const sep = key.indexOf(':');
    const kind = key.slice(0, sep);
    const id = key.slice(sep + 1);
    if (sep <= 0 || id.length === 0 || id.includes('/')) return false;
    const col = kind === 'family' ? 'families' : kind === 'clan' ? 'clans' : '';
    if (col.length === 0) return false;
    const member = await db.doc(`${col}/${id}/members/${uid}`).get();
    if (!member.exists) return false;
  }
  return true;
}

function asStringMap(raw: unknown): Record<string, string> {
  const out: Record<string, string> = {};
  if (raw && typeof raw === 'object') {
    for (const [k, v] of Object.entries(raw as Record<string, unknown>)) {
      out[k] = String(v ?? '');
    }
  }
  return out;
}

/**
 * Giành quyền gửi một tin hẹn. Hai lượt chạy chồng nhau (lượt trước chạy lâu,
 * hoặc lịch chạy bị giao lặp) cùng đọc thấy một tin; chỉ lượt giành được mới
 * gửi, lượt kia bỏ qua. Lượt giành được mà dừng giữa chừng thì sau
 * [CLAIM_MS] lượt sau được giành lại. Trả nội dung tin, hoặc `null` nếu tin đã
 * mất, chưa tới giờ hoặc đang có lượt khác giữ.
 */
async function claimPendingPush(
  db: Firestore,
  ref: DocumentReference,
  now: Date,
): Promise<Record<string, unknown> | null> {
  const nowMs = now.getTime();
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) return null;
    const data = (snap.data() ?? {}) as Record<string, unknown>;
    const dueMs = data.dueAt instanceof Timestamp ? data.dueAt.toMillis() : 0;
    if (dueMs > nowMs) return null;
    const claimedMs =
      data.claimedUntil instanceof Timestamp ? data.claimedUntil.toMillis() : 0;
    if (claimedMs > nowMs) return null;
    tx.update(ref, { claimedUntil: Timestamp.fromMillis(nowMs + CLAIM_MS) });
    return data;
  });
}

export async function runDuePendingPushes(
  db: Firestore,
  messaging: MessagingLike,
  now: Date = new Date(),
): Promise<PendingPushesResult> {
  const result: PendingPushesResult = { sent: 0, rescheduled: 0, dropped: 0 };
  const snap = await db
    .collectionGroup('pendingPushes')
    .where('dueAt', '<=', Timestamp.fromDate(now))
    .limit(BATCH_LIMIT)
    .get();

  for (const doc of snap.docs) {
    const data = await claimPendingPush(db, doc.ref, now);
    // Lượt chạy khác đang gửi tin này (hoặc vừa gửi, vừa hẹn lại): bỏ qua.
    if (data === null) continue;
    const uid = doc.ref.parent.parent?.id ?? '';
    const deviceId = asString(data.deviceId);
    const created =
      data.createdAt instanceof Timestamp ? data.createdAt.toDate() : null;
    const tooOld =
      created !== null && now.getTime() - created.getTime() > MAX_AGE_MS;
    if (uid.length === 0 || deviceId.length === 0 || tooOld) {
      await doc.ref.delete();
      result.dropped += 1;
      continue;
    }

    const deviceRef = db.doc(`users/${uid}/devices/${deviceId}`);
    const deviceSnap = await deviceRef.get();
    const device = (deviceSnap.data() ?? {}) as DeviceDoc;
    const token =
      typeof device.fcmToken === 'string' ? device.fcmToken.trim() : '';
    const categoryKeys = asCategoryKeys(
      data.categoryKeys,
      asString(data.categoryKey),
    );
    const allCategoriesDisabled =
      categoryKeys.length > 0 && categoryKeys.every((k) => device[k] === false);
    if (!deviceSnap.exists || token.length === 0 || allCategoriesDisabled) {
      await doc.ref.delete();
      result.dropped += 1;
      continue;
    }

    const payload = asStringMap(data.data);
    if (!(await stillMemberOfAll(db, uid, pushSpaces(data.spaces, payload)))) {
      await doc.ref.delete();
      result.dropped += 1;
      continue;
    }

    // Người dùng vừa đổi giờ yên lặng: hẹn lại tới lúc hết giờ mới.
    if (shouldSuppressByQuietHours(device, deviceMinutesOfDay(device, now))) {
      await doc.ref.update({
        dueAt: Timestamp.fromDate(quietHoursEndAt(device, now)),
        claimedUntil: FieldValue.delete(),
      });
      result.rescheduled += 1;
      continue;
    }

    let ok = false;
    let invalidToken = false;
    try {
      const batchResp = await messaging.sendEachForMulticast(
        buildMulticast({
          tokens: [token],
          title: asString(data.title),
          body: asString(data.body),
          data: payload,
          channelId: asString(data.channelId),
          isEmergency: false,
        }),
      );
      const first = batchResp.responses[0];
      ok = batchResp.successCount > 0 || first?.success === true;
      invalidToken = !ok && isInvalidTokenError(first?.error?.code);
    } catch {
      ok = false;
    }

    if (ok) {
      await doc.ref.delete();
      result.sent += 1;
      continue;
    }

    if (invalidToken) {
      await deviceRef.update({ fcmToken: FieldValue.delete() }).catch(() => {});
      await doc.ref.delete();
      result.dropped += 1;
      continue;
    }

    const prevAttempts =
      typeof data.attempts === 'number' && Number.isFinite(data.attempts)
        ? Math.trunc(data.attempts)
        : 0;
    const nextAttempts = prevAttempts + 1;
    if (nextAttempts >= MAX_SEND_ATTEMPTS) {
      await doc.ref.delete();
      result.dropped += 1;
      continue;
    }

    await doc.ref.update({
      attempts: nextAttempts,
      dueAt: Timestamp.fromDate(new Date(now.getTime() + RETRY_DELAY_MS)),
      claimedUntil: FieldValue.delete(),
    });
    result.rescheduled += 1;
  }
  return result;
}

export const sendDuePendingPushes = onSchedule(
  {
    schedule: 'every 15 minutes',
    timeZone: 'Asia/Ho_Chi_Minh',
    region: REGION,
  },
  async () => {
    ensureDefaultApp();
    await runDuePendingPushes(getFirestore(), getMessaging(), new Date());
  },
);
