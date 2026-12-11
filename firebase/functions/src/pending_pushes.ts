/**
 * Gửi những tin nhắc đã hẹn lại vì máy đang trong giờ yên lặng
 * (`users/{uid}/pendingPushes`, ghi bởi `sendPushToUids` với `deferIfQuiet`).
 * Chỉ đọc tin đã tới giờ gửi, mỗi 15 phút.
 */
import {
  getFirestore,
  Timestamp,
  type Firestore,
} from 'firebase-admin/firestore';
import { getMessaging } from 'firebase-admin/messaging';
import { onSchedule } from 'firebase-functions/v2/scheduler';
import { ensureDefaultApp } from './firebase_app';
import {
  buildMulticast,
  deviceMinutesOfDay,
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

export interface PendingPushesResult {
  sent: number;
  rescheduled: number;
  dropped: number;
}

function asString(raw: unknown): string {
  return typeof raw === 'string' ? raw : '';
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
    const data = (doc.data() ?? {}) as Record<string, unknown>;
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

    const deviceSnap = await db.doc(`users/${uid}/devices/${deviceId}`).get();
    const device = (deviceSnap.data() ?? {}) as DeviceDoc;
    const token =
      typeof device.fcmToken === 'string' ? device.fcmToken.trim() : '';
    const categoryKey = asString(data.categoryKey);
    if (
      !deviceSnap.exists ||
      token.length === 0 ||
      (categoryKey.length > 0 && device[categoryKey] === false)
    ) {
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
      });
      result.rescheduled += 1;
      continue;
    }

    await messaging.sendEachForMulticast(
      buildMulticast({
        tokens: [token],
        title: asString(data.title),
        body: asString(data.body),
        data: payload,
        channelId: asString(data.channelId),
        isEmergency: false,
      }),
    );
    await doc.ref.delete();
    result.sent += 1;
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
