import {
  FieldValue,
  Timestamp,
  type DocumentReference,
  type Firestore,
} from 'firebase-admin/firestore';
import type { BatchResponse, MulticastMessage } from 'firebase-admin/messaging';
import { toVnDateComponents } from './lunar';
import { resolveLang, type Lang } from './messages';
import { claimEventOnce } from './once';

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
  /** Ngôn ngữ của app trên máy (ví dụ `vi`, `en`); thiếu thì dùng tiếng Việt. */
  language?: unknown;
  [key: string]: unknown;
}

export interface MessagingLike {
  sendEachForMulticast(message: MulticastMessage): Promise<BatchResponse>;
}

/** Tiêu đề và nội dung của một tin đẩy. */
export interface PushText {
  title: string;
  body: string;
}

export interface SendPushParams {
  uids: string[];
  /**
   * Câu chữ theo ngôn ngữ của từng máy. Có thì dùng cái này, không dùng
   * `title`/`body`/`bodyForDevice`.
   */
  text?: (lang: Lang, device: DeviceDoc) => PushText;
  title?: string;
  body?: string;
  bodyForDevice?: (device: DeviceDoc) => string;
  channelId: string;
  data: Record<string, string>;
  categoryKey?: string;
  isEmergency?: boolean;
  nowDate?: Date;
  /**
   * Máy đang trong giờ yên lặng thì không bỏ tin mà hẹn gửi lúc hết giờ
   * yên lặng (theo giờ của máy), qua `users/{uid}/pendingPushes`.
   */
  deferIfQuiet?: boolean;
  /**
   * Câu chữ và dữ liệu riêng cho từng máy (ví dụ thông báo gộp nhiều việc,
   * mỗi máy chỉ có phần mình bật). Trả `null` thì bỏ máy đó. Có hàm này thì
   * không xét `categoryKey` chung nữa: hàm tự lọc theo bật/tắt của máy.
   */
  perDevice?: (lang: Lang, device: DeviceDoc) => DevicePush | null;
  /**
   * Mã sự kiện đã gây ra tin này (`event.id`). Có mã thì chỉ gửi một lần cho
   * mỗi mã: sự kiện bị giao lặp thì lần sau không gửi nữa.
   */
  dedupeKey?: string;
}

/** Thông báo cho một máy khi dùng `perDevice`. */
export interface DevicePush {
  text: PushText;
  data: Record<string, string>;
  /** Loại thông báo để kiểm lại bật/tắt khi gửi sau giờ yên lặng. */
  categoryKey?: string;
  /** Danh sách loại thông báo (khi gộp nhiều loại vào một tin hẹn). */
  categoryKeys?: string[];
  /**
   * Nhà/họ mà tin nói tới, dạng "family:{id}" hoặc "clan:{id}". Tin hẹn gửi
   * sau giờ yên lặng chỉ gửi khi người nhận vẫn còn ở đó. Bỏ trống thì lấy
   * từ familyId/clanId trong data.
   */
  spaces?: string[];
}

/** Nhà/họ của một tin, từ familyId/clanId trong data. */
export function spacesFromPushData(data: Record<string, string>): string[] {
  const out: string[] = [];
  const fid = (data.familyId ?? '').trim();
  const cid = (data.clanId ?? '').trim();
  if (fid.length > 0) out.push(`family:${fid}`);
  if (cid.length > 0) out.push(`clan:${cid}`);
  return out;
}

export interface SendPushResult {
  attemptedTokens: number;
  successCount: number;
  failureCount: number;
  removedTokenCount: number;
  /** Số máy được hẹn gửi sau giờ yên lặng (chỉ có khi lớn hơn 0). */
  deferredTokens?: number;
}

/** Lệch múi giờ hợp lệ của máy (phút), hoặc `null` khi máy không gửi. */
export function deviceOffsetMinutes(device: DeviceDoc): number | null {
  const raw = device.timezoneOffsetMinutes;
  if (typeof raw !== 'number' || !Number.isFinite(raw)) return null;
  const v = Math.trunc(raw);
  return v >= -14 * 60 && v <= 14 * 60 ? v : null;
}

/**
 * Phút trong ngày theo giờ của máy: dùng lệch múi giờ máy gửi lên, máy
 * không gửi thì dùng giờ Việt Nam như trước.
 */
export function deviceMinutesOfDay(device: DeviceDoc, now: Date): number {
  const offset = deviceOffsetMinutes(device);
  if (offset === null) return toVnDateComponents(now).minutesOfDay;
  const utcMinutes = now.getUTCHours() * 60 + now.getUTCMinutes();
  return (((utcMinutes + offset) % 1440) + 1440) % 1440;
}

/**
 * Lúc hết giờ yên lặng kế tiếp của máy (ngay sau phút cuối), tính từ [now].
 * Gọi khi máy đang trong giờ yên lặng.
 */
export function quietHoursEndAt(device: DeviceDoc, now: Date): Date {
  const end = parseClockMinutes(device.quietEnd) ?? 0;
  const mins = deviceMinutesOfDay(device, now);
  const wait = ((end - mins + 1440) % 1440) + 1;
  const at = new Date(now.getTime() + wait * 60_000);
  at.setUTCSeconds(0, 0);
  return at;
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

/** Ngôn ngữ của máy, đọc từ trường `language` máy ghi lên. */
export function deviceLang(device: DeviceDoc): Lang {
  return resolveLang(device.language);
}

/** Tiêu đề và nội dung tin đẩy cho một máy, theo ngôn ngữ của máy đó. */
export function pushTextFor(
  params: Pick<SendPushParams, 'text' | 'title' | 'body' | 'bodyForDevice'>,
  device: DeviceDoc,
): PushText {
  if (params.text) return params.text(deviceLang(device), device);
  return {
    title: params.title ?? '',
    body: params.bodyForDevice
      ? params.bodyForDevice(device)
      : (params.body ?? ''),
  };
}

export function isInvalidTokenError(code: unknown): boolean {
  return typeof code === 'string' && UNREGISTERED_ERROR_CODES.has(code);
}

function stringifyData(data: Record<string, string>): Record<string, string> {
  const out: Record<string, string> = {};
  for (const [key, val] of Object.entries(data)) {
    out[key] = String(val ?? '');
  }
  return out;
}

/** Một tin đẩy gửi tới nhiều máy, cùng dạng cho mọi nơi gửi. */
export function buildMulticast(p: {
  tokens: string[];
  title: string;
  body: string;
  data: Record<string, string>;
  channelId: string;
  isEmergency: boolean;
}): MulticastMessage {
  return {
    tokens: p.tokens,
    notification: {
      title: p.title,
      body: p.body,
    },
    data: p.data,
    android: {
      priority: p.isEmergency ? 'high' : 'normal',
      notification: {
        channelId: p.channelId,
      },
    },
    apns: {
      headers: { 'apns-priority': p.isEmergency ? '10' : '5' },
      payload: {
        aps: {
          sound: 'default',
          ...(p.isEmergency ? { 'interruption-level': 'time-sensitive' } : {}),
        },
      },
    },
    // Bản web: bấm thông báo thì mở Gia Ký; tin khẩn cấp đòi bấm mới tắt.
    webpush: {
      headers: { Urgency: p.isEmergency ? 'high' : 'normal' },
      notification: {
        icon: WEB_PUSH_ICON,
        requireInteraction: p.isEmergency,
      },
      fcmOptions: { link: WEB_APP_URL },
    },
  };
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
  const nowDate = params.nowDate ?? new Date();
  if (
    params.dedupeKey &&
    !(await claimEventOnce(db, 'push', params.dedupeKey, nowDate.getTime()))
  ) {
    return {
      attemptedTokens: 0,
      successCount: 0,
      failureCount: 0,
      removedTokenCount: 0,
    };
  }
  let deferredTokens = 0;

  const deviceSnaps = await Promise.all(
    uniqueUids.map((uid) => db.collection(`users/${uid}/devices`).get()),
  );

  // Gom các máy nhận cùng câu chữ để gửi chung một lần.
  const groups = new Map<
    string,
    {
      text: PushText;
      data: Record<string, string>;
      targets: Array<{ ref: DocumentReference; token: string }>;
    }
  >();
  let attemptedTokens = 0;

  for (const snap of deviceSnaps) {
    for (const doc of snap.docs) {
      const device = (doc.data() ?? {}) as DeviceDoc;
      const token =
        typeof device.fcmToken === 'string' ? device.fcmToken.trim() : '';
      if (token.length === 0) continue;

      let push: DevicePush;
      if (params.perDevice) {
        const own = params.perDevice(deviceLang(device), device);
        if (own === null) continue;
        push = own;
      } else {
        if (
          !isEmergency &&
          params.categoryKey &&
          device[params.categoryKey] === false
        ) {
          continue;
        }
        push = {
          text: pushTextFor(params, device),
          data: params.data,
          categoryKey: params.categoryKey,
        };
      }

      if (!isEmergency) {
        if (
          shouldSuppressByQuietHours(
            device,
            deviceMinutesOfDay(device, nowDate),
          )
        ) {
          if (params.deferIfQuiet === true) {
            const uid = doc.ref.parent.parent?.id ?? '';
            if (uid.length > 0) {
              await db.collection(`users/${uid}/pendingPushes`).add({
                deviceId: doc.id,
                dueAt: Timestamp.fromDate(quietHoursEndAt(device, nowDate)),
                title: push.text.title,
                body: push.text.body,
                channelId: params.channelId,
                categoryKey: push.categoryKey ?? '',
                categoryKeys: push.categoryKeys ??
                  (push.categoryKey ? [push.categoryKey] : []),
                data: stringifyData(push.data),
                spaces: push.spaces ?? spacesFromPushData(push.data),
                createdAt: FieldValue.serverTimestamp(),
              });
              deferredTokens += 1;
            }
          }
          continue;
        }
      }

      const payloadData = stringifyData(push.data);
      const groupKey = [
        push.text.title,
        push.text.body,
        JSON.stringify(payloadData),
      ].join('\u0000');
      const existingGroup = groups.get(groupKey);
      if (existingGroup) {
        existingGroup.targets.push({ ref: doc.ref, token });
      } else {
        groups.set(groupKey, {
          text: push.text,
          data: payloadData,
          targets: [{ ref: doc.ref, token }],
        });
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
      ...(deferredTokens > 0 ? { deferredTokens } : {}),
    };
  }

  let successCount = 0;
  let failureCount = 0;
  const staleRefs: DocumentReference[] = [];

  for (const { text, data: payloadData, targets: groupTargets } of groups.values()) {
    for (let i = 0; i < groupTargets.length; i += MAX_MULTICAST_TOKENS) {
      const chunk = groupTargets.slice(i, i + MAX_MULTICAST_TOKENS);
      const batchResp = await messaging.sendEachForMulticast(
        buildMulticast({
          tokens: chunk.map((t) => t.token),
          title: text.title,
          body: text.body,
          data: payloadData,
          channelId: params.channelId,
          isEmergency,
        }),
      );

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
    ...(deferredTokens > 0 ? { deferredTokens } : {}),
  };
}
