import { ensureDefaultApp } from './firebase_app';
import {
  FieldValue,
  getFirestore,
  type Firestore,
} from 'firebase-admin/firestore';
import { getMessaging } from 'firebase-admin/messaging';
import { onDocumentCreated } from 'firebase-functions/v2/firestore';
import {
  sendPushToUids,
  type MessagingLike,
  type SendPushResult,
} from './fcm';
import { DEFAULT_LANG, t, type Lang } from './messages';

/**
 * Báo khẩn tạo quá chừng này mà máy chủ vẫn chưa gửi được (lỗi lặp lại) thì
 * thôi không gửi nữa: thông báo SOS quá muộn dễ làm cả nhà hiểu sai.
 */
export const SOS_MAX_EVENT_AGE_MS = 30 * 60 * 1000;

/** Lỗi tạm thời: ném ra để Cloud Functions chạy lại sự kiện. */
export class SosRetryableError extends Error {}

/**
 * Một lần chạy đã nhận gửi (dấu `sending`) mà quá chừng này chưa xong thì
 * coi như lần đó đã chết giữa chừng; lần chạy lại được nhận gửi thay.
 */
export const SOS_CLAIM_STALE_MS = 2 * 60 * 1000;

function ensureApp(): void {
  ensureDefaultApp();
}

export interface SosAlertDoc {
  id?: unknown;
  familyId?: unknown;
  senderUid?: unknown;
  senderPersonId?: unknown;
  senderName?: unknown;
  atIso?: unknown;
  lat?: unknown;
  lng?: unknown;
  accuracyM?: unknown;
  locationIsOld?: unknown;
  batteryPercent?: unknown;
  homeAddress?: unknown;
  calledName?: unknown;
  calledPhone?: unknown;
  isTest?: unknown;
}

function cleanText(raw: unknown): string {
  return typeof raw === 'string' ? raw.trim() : '';
}

export function buildSosNotificationContent(
  alert: SosAlertDoc,
  lang: Lang = DEFAULT_LANG,
): {
  title: string;
  body: string;
} {
  const senderName =
    cleanText(alert.senderName) || t('commonFamilyMember', {}, lang);
  const title = t('sosPushTitle', { name: senderName }, lang);

  const parts: string[] = [t('sosPushNeedHelp', {}, lang)];
  const battery =
    typeof alert.batteryPercent === 'number' &&
    Number.isFinite(alert.batteryPercent)
      ? Math.round(alert.batteryPercent)
      : null;
  if (battery !== null) {
    parts.push(t('sosPushBattery', { percent: battery }, lang));
  }

  const hasGps =
    typeof alert.lat === 'number' &&
    Number.isFinite(alert.lat) &&
    typeof alert.lng === 'number' &&
    Number.isFinite(alert.lng);
  const home = cleanText(alert.homeAddress);
  if (hasGps) {
    parts.push(t('sosPushWithLocation', {}, lang));
  } else if (home.length > 0) {
    parts.push(t('sosPushAddress', { address: home }, lang));
  }

  const body = t('sosPushBody', { details: parts.join(' · ') }, lang);
  return { title, body };
}

const EMPTY_RESULT: SendPushResult = {
  attemptedTokens: 0,
  successCount: 0,
  failureCount: 0,
  removedTokenCount: 0,
};

/**
 * Gửi thông báo SOS cho cả nhà, đúng một lần cho mỗi báo khẩn.
 *
 * Cloud Functions có thể chạy một sự kiện nhiều lần (bật `retry`, hoặc gửi
 * lặp). Dấu `families/{fid}/sentReminders/sos_{alertId}` nhận trong
 * transaction bảo đảm chỉ một lần chạy gửi thật; gửi xong thì đánh dấu
 * `sent`. Gửi hỏng toàn bộ thì xoá dấu và ném [SosRetryableError] để chạy
 * lại.
 */
export async function handleSosAlertCreated(params: {
  db: Firestore;
  messaging: MessagingLike;
  familyId: string;
  alertId: string;
  alert: SosAlertDoc;
  nowDate?: Date;
  /** Lúc báo khẩn tới máy chủ (thời điểm sự kiện). */
  eventTime?: Date;
}): Promise<SendPushResult> {
  if (params.alert.isTest === true) return EMPTY_RESULT;

  const familyId = params.familyId.trim();
  const alertId = params.alertId.trim();
  if (!familyId || !alertId) return EMPTY_RESULT;

  const now = params.nowDate ?? new Date();
  if (
    params.eventTime &&
    now.getTime() - params.eventTime.getTime() > SOS_MAX_EVENT_AGE_MS
  ) {
    console.warn(`Bỏ báo khẩn ${alertId}: quá hạn gửi lại.`);
    return EMPTY_RESULT;
  }

  const senderUid = cleanText(params.alert.senderUid);
  const membersSnap = await params.db
    .collection(`families/${familyId}/members`)
    .get();
  const recipientUids = membersSnap.docs
    .map((doc) => doc.id)
    .filter((uid) => uid.length > 0 && uid !== senderUid);

  if (recipientUids.length === 0) return EMPTY_RESULT;

  const markerRef = params.db.doc(
    `families/${familyId}/sentReminders/sos_${alertId}`,
  );
  const claimed = await params.db.runTransaction(async (tx) => {
    const marker = await tx.get(markerRef);
    if (marker.exists) {
      const data = marker.data() ?? {};
      if (data.status === 'sent') return false;
      const claimedAtMs =
        typeof data.claimedAtMs === 'number' ? data.claimedAtMs : 0;
      if (now.getTime() - claimedAtMs < SOS_CLAIM_STALE_MS) return false;
    }
    tx.set(markerRef, {
      type: 'sos',
      targetId: alertId,
      status: 'sending',
      claimedAtMs: now.getTime(),
      createdAt: FieldValue.serverTimestamp(),
    });
    return true;
  });
  if (!claimed) return EMPTY_RESULT;

  const { title, body } = buildSosNotificationContent(params.alert);
  let result: SendPushResult;
  try {
    result = await sendPushToUids(params.db, params.messaging, {
      uids: recipientUids,
      title,
      body,
      channelId: 'family_hub_emergency',
      isEmergency: true,
      nowDate: now,
      data: {
        type: 'sos',
        space: 'family',
        targetId: alertId,
        familyId,
        clanId: '',
        alertId,
      },
    });
  } catch (err) {
    await markerRef.delete().catch(() => {});
    throw err;
  }

  const transientFailures = result.failureCount - result.removedTokenCount;
  if (
    result.attemptedTokens > 0 &&
    result.successCount === 0 &&
    transientFailures > 0
  ) {
    await markerRef.delete().catch(() => {});
    throw new SosRetryableError(
      `Chưa gửi được báo khẩn ${alertId} tới máy nào, sẽ thử lại.`,
    );
  }
  await markerRef.update({ status: 'sent' });
  return result;
}

export const onSosAlertCreated = onDocumentCreated(
  {
    document: 'families/{fid}/sosAlerts/{alertId}',
    region: 'asia-southeast1',
    retry: true,
  },
  async (event) => {
    ensureApp();
    const snap = event.data;
    if (!snap) return;
    const familyId = event.params.fid;
    const alertId = event.params.alertId;
    const alert = (snap.data() ?? {}) as SosAlertDoc;
    await handleSosAlertCreated({
      db: getFirestore(),
      messaging: getMessaging(),
      familyId,
      alertId,
      alert,
      eventTime: new Date(event.time),
    });
  },
);
