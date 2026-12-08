import {
  FieldValue,
  type DocumentReference,
  type Firestore,
} from 'firebase-admin/firestore';
import type { BatchResponse, MulticastMessage } from 'firebase-admin/messaging';
import { toVnDateComponents } from './lunar';

/** Địa chỉ bản web; bấm thông báo trên trình duyệt thì mở trang này. */
export const WEB_APP_URL = 'https://gia-ky.web.app/';
const WEB_PUSH_ICON = '/icons/Icon-192.png';

export interface DeviceDoc {
  fcmToken?: unknown;
  platform?: unknown;
  quietHoursEnabled?: unknown;
  quietStart?: unknown;
  quietEnd?: unknown;
  timezoneOffsetMinutes?: unknown;
  showDmPreviewOnLockScreen?: unknown;
  notifyMessages?: unknown;
  notifyTasks?: unknown;
  notifyInvitations?: unknown;
  notifyMemberJoined?: unknown;
  notifyAnniversary?: unknown;
  notifyBillsAndVehicles?: unknown;
  [key: string]: unknown;
}

export interface MessagingLike {
  sendEachForMulticast(message: MulticastMessage): Promise<BatchResponse>;
}

export interface SendPushParams {
  uids: string[];
  title: string;
  body: string;
  bodyForDevice?: (device: DeviceDoc) => string;
  channelId: string;
  data: Record<string, string>;
  categoryKey?: string;
  isEmergency?: boolean;
  nowDate?: Date;
}

export interface SendPushResult {
  attemptedTokens: number;
  successCount: number;
  failureCount: number;
  removedTokenCount: number;
}

const CLOCK_RE = /^(\d{1,2}):(\d{2})$/;
const MAX_MULTICAST_TOKENS = 500;
const UNREGISTERED_ERROR_CODES = new Set([
  'messaging/registration-token-not-registered',
  'registration-token-not-registered',
  'messaging/invalid-registration-token',
  'invalid-registration-token',
]);

export function parseClockMinutes(raw: unknown): number | null {
  if (typeof raw !== 'string') return null;
  const match = CLOCK_RE.exec(raw.trim());
  if (!match) return null;
  const hh = Number.parseInt(match[1], 10);
  const mm = Number.parseInt(match[2], 10);
  if (!Number.isInteger(hh) || !Number.isInteger(mm)) return null;
  if (hh < 0 || hh > 23 || mm < 0 || mm > 59) return null;
  return hh * 60 + mm;
}

export function shouldSuppressByQuietHours(
  device: DeviceDoc,
  nowVnMinutes: number,
): boolean {
  if (device.quietHoursEnabled !== true) return false;
  if (!Number.isFinite(nowVnMinutes)) return false;

  const start = parseClockMinutes(device.quietStart);
  const end = parseClockMinutes(device.quietEnd);
  if (start === null || end === null) return false;
  if (start === end) return false;

  const mins = ((Math.floor(nowVnMinutes) % 1440) + 1440) % 1440;
  if (start < end) {
    return mins >= start && mins <= end;
  }
  // Khoảng vắt qua nửa đêm, ví dụ 22:00–06:30.
  return mins >= start || mins <= end;
}

function isInvalidTokenError(code: unknown): boolean {
  return typeof code === 'string' && UNREGISTERED_ERROR_CODES.has(code);
}

function stringifyData(data: Record<string, string>): Record<string, string> {
  const out: Record<string, string> = {};
  for (const [key, val] of Object.entries(data)) {
    out[key] = String(val ?? '');
  }
  return out;
}

export async function sendPushToUids(
  db: Firestore,
  messaging: MessagingLike,
  params: SendPushParams,
): Promise<SendPushResult> {
  const uniqueUids = Array.from(
    new Set(
      params.uids
        .map((u) => u.trim())
        .filter((u) => u.length > 0),
    ),
  );
  if (uniqueUids.length === 0) {
    return {
      attemptedTokens: 0,
      successCount: 0,
      failureCount: 0,
      removedTokenCount: 0,
    };
  }

  const isEmergency = params.isEmergency === true;
  const nowVnMinutes = toVnDateComponents(
    params.nowDate ?? new Date(),
  ).minutesOfDay;

  const deviceSnaps = await Promise.all(
    uniqueUids.map((uid) => db.collection(`users/${uid}/devices`).get()),
  );

  const groups = new Map<
    string,
    Array<{ ref: DocumentReference; token: string }>
  >();
  let attemptedTokens = 0;

  for (const snap of deviceSnaps) {
    for (const doc of snap.docs) {
      const device = (doc.data() ?? {}) as DeviceDoc;
      const token =
        typeof device.fcmToken === 'string' ? device.fcmToken.trim() : '';
      if (token.length === 0) continue;

      if (!isEmergency) {
        if (params.categoryKey && device[params.categoryKey] === false) {
          continue;
        }
        if (shouldSuppressByQuietHours(device, nowVnMinutes)) {
          continue;
        }
      }

      const body = params.bodyForDevice
        ? params.bodyForDevice(device)
        : params.body;
      const existingGroup = groups.get(body);
      if (existingGroup) {
        existingGroup.push({ ref: doc.ref, token });
      } else {
        groups.set(body, [{ ref: doc.ref, token }]);
      }
      attemptedTokens += 1;
    }
  }

  if (attemptedTokens === 0) {
    return {
      attemptedTokens: 0,
      successCount: 0,
      failureCount: 0,
      removedTokenCount: 0,
    };
  }

  const payloadData = stringifyData(params.data);
  let successCount = 0;
  let failureCount = 0;
  const staleRefs: DocumentReference[] = [];

  for (const [body, groupTargets] of groups.entries()) {
    for (let i = 0; i < groupTargets.length; i += MAX_MULTICAST_TOKENS) {
      const chunk = groupTargets.slice(i, i + MAX_MULTICAST_TOKENS);
      const batchResp = await messaging.sendEachForMulticast({
        tokens: chunk.map((t) => t.token),
        notification: {
          title: params.title,
          body,
        },
        data: payloadData,
        android: {
          priority: isEmergency ? 'high' : 'normal',
          notification: {
            channelId: params.channelId,
          },
        },
        // Bản web: bấm thông báo thì mở Gia Ký; tin khẩn cấp đòi bấm mới tắt.
        webpush: {
          headers: { Urgency: isEmergency ? 'high' : 'normal' },
          notification: {
            icon: WEB_PUSH_ICON,
            requireInteraction: isEmergency,
          },
          fcmOptions: { link: WEB_APP_URL },
        },
      });

      successCount += batchResp.successCount;
      failureCount += batchResp.failureCount;

      batchResp.responses.forEach((resp, idx) => {
        if (!resp.success && isInvalidTokenError(resp.error?.code)) {
          const target = chunk[idx];
          if (target) {
            staleRefs.push(target.ref);
          }
        }
      });
    }
  }

  let removedTokenCount = 0;
  if (staleRefs.length > 0) {
    await Promise.all(
      staleRefs.map(async (ref) => {
        try {
          await ref.update({ fcmToken: FieldValue.delete() });
          removedTokenCount += 1;
        } catch {
          // Bỏ qua nếu tài liệu thiết bị không còn tồn tại.
        }
      }),
    );
  }

  return {
    attemptedTokens,
    successCount,
    failureCount,
    removedTokenCount,
  };
}
