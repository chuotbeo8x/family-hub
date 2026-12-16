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

  let result: SendPushResult;
  try {
    result = await sendPushToUids(params.db, params.messaging, {
      uids: recipientUids,
      text: (lang) => buildSosNotificationContent(params.alert, lang),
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
        senderName: cleanText(params.alert.senderName),
        atIso: cleanText(params.alert.atIso),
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

export interface SosAckDoc {
  uid?: unknown;
  name?: unknown;
}

function addResults(a: SendPushResult, b: SendPushResult): SendPushResult {
  return {
    attemptedTokens: a.attemptedTokens + b.attemptedTokens,
    successCount: a.successCount + b.successCount,
    failureCount: a.failureCount + b.failureCount,
    removedTokenCount: a.removedTokenCount + b.removedTokenCount,
  };
}

/**
 * Có người bấm "Tôi đang xử lý" trên một báo SOS: báo cho người gửi biết ai
 * đã nhận, và báo nhỏ cho những người còn lại để họ biết đã có người lo.
 *
 * Mỗi người nhận chỉ gửi một lần (dấu `sentReminders/sosack_{alertId}_{uid}`).
 * SOS thử, hoặc SOS đã quá [SOS_MAX_EVENT_AGE_MS], thì không gửi gì. Cùng mức
 * khẩn với SOS nên không bị giờ yên lặng chặn.
 */
export async function handleSosAckCreated(params: {
  db: Firestore;
  messaging: MessagingLike;
  familyId: string;
  alertId: string;
  ackUid: string;
  ack: SosAckDoc;
  nowDate?: Date;
}): Promise<SendPushResult> {
  const familyId = params.familyId.trim();
  const alertId = params.alertId.trim();
  const ackUid = params.ackUid.trim();
  if (!familyId || !alertId || !ackUid) return EMPTY_RESULT;

  const alertSnap = await params.db
    .doc(`families/${familyId}/sosAlerts/${alertId}`)
    .get();
  if (!alertSnap.exists) return EMPTY_RESULT;
  const alert = (alertSnap.data() ?? {}) as SosAlertDoc;
  if (alert.isTest === true) return EMPTY_RESULT;

  const senderUid = cleanText(alert.senderUid);
  if (!senderUid || senderUid === ackUid) return EMPTY_RESULT;

  const now = params.nowDate ?? new Date();
  const alertCreatedMs = alertSnap.createTime?.toMillis();
  if (
    alertCreatedMs !== undefined &&
    now.getTime() - alertCreatedMs > SOS_MAX_EVENT_AGE_MS
  ) {
    console.warn(`Bỏ báo "đang xử lý" cho SOS ${alertId}: SOS đã cũ.`);
    return EMPTY_RESULT;
  }

  const membersSnap = await params.db
    .collection(`families/${familyId}/members`)
    .get();
  const memberIds = membersSnap.docs.map((doc) => doc.id);
  if (!memberIds.includes(ackUid)) return EMPTY_RESULT;

  // Tên lấy từ hồ sơ thành viên trước (máy khác không ghi đè được), thiếu
  // thì mới dùng tên ghi kèm.
  const ackMember = membersSnap.docs.find((doc) => doc.id === ackUid);
  const ackName = (lang: Lang) =>
    cleanText(ackMember?.data().name) ||
    cleanText(params.ack.name) ||
    t('commonFamilyMember', {}, lang);
  const senderName = (lang: Lang) =>
    cleanText(alert.senderName) || t('commonFamilyMember', {}, lang);

  const markerRef = params.db.doc(
    `families/${familyId}/sentReminders/sosack_${alertId}_${ackUid}`,
  );
  const claim = await params.db.runTransaction<{
    claimed: boolean;
    senderDone: boolean;
  }>(async (tx) => {
    const marker = await tx.get(markerRef);
    let senderDone = false;
    if (marker.exists) {
      const mData = marker.data() ?? {};
      if (mData.status === 'sent') {
        return { claimed: false, senderDone: true };
      }
      const claimedAtMs =
        typeof mData.claimedAtMs === 'number' ? mData.claimedAtMs : 0;
      if (now.getTime() - claimedAtMs < SOS_CLAIM_STALE_MS) {
        return { claimed: false, senderDone: mData.senderDone === true };
      }
      senderDone = mData.senderDone === true;
    }
    tx.set(markerRef, {
      type: 'sosAck',
      targetId: alertId,
      ackUid,
      status: 'sending',
      claimedAtMs: now.getTime(),
      senderDone,
      createdAt: FieldValue.serverTimestamp(),
    });
    return { claimed: true, senderDone };
  });
  if (!claim.claimed) return EMPTY_RESULT;

  const data = {
    type: 'sos',
    space: 'family',
    targetId: alertId,
    familyId,
    clanId: '',
    alertId,
    ackUid,
    senderName: cleanText(alert.senderName),
    atIso: cleanText(alert.atIso),
  };
  const othersUids = memberIds.filter(
    (uid) => uid.length > 0 && uid !== senderUid && uid !== ackUid,
  );

  let toSender: SendPushResult = EMPTY_RESULT;
  let senderDone = claim.senderDone;
  try {
    if (!senderDone) {
      toSender = await sendPushToUids(params.db, params.messaging, {
        uids: memberIds.includes(senderUid) ? [senderUid] : [],
        text: (lang) => ({
          title: t('sosAckSenderTitle', { name: ackName(lang) }, lang),
          body: t('sosAckSenderBody', { name: ackName(lang) }, lang),
        }),
        channelId: 'family_hub_emergency',
        isEmergency: true,
        nowDate: now,
        data,
      });
      if (toSender.successCount > 0) {
        senderDone = true;
        await markerRef.update({ senderDone: true }).catch(() => {});
      }
    }
    const toOthers = await sendPushToUids(params.db, params.messaging, {
      uids: othersUids,
      text: (lang) => ({
        title: t(
          'sosAckOthersTitle',
          { name: ackName(lang), sender: senderName(lang) },
          lang,
        ),
        body: t('sosAckOthersBody', {}, lang),
      }),
      channelId: 'family_hub_emergency',
      isEmergency: true,
      nowDate: now,
      data,
    });
    const result = addResults(toSender, toOthers);
    const transientFailures = result.failureCount - result.removedTokenCount;
    const toOthersTransient =
      toOthers.failureCount - toOthers.removedTokenCount;
    const allFailedTransiently =
      result.attemptedTokens > 0 &&
      result.successCount === 0 &&
      transientFailures > 0;
    const othersFailedTransiently =
      toOthers.attemptedTokens > 0 &&
      toOthers.successCount === 0 &&
      toOthersTransient > 0;
    if (allFailedTransiently || othersFailedTransiently) {
      if (senderDone) {
        await markerRef.update({ claimedAtMs: 0, senderDone: true }).catch(() => {});
      } else {
        await markerRef.delete().catch(() => {});
      }
      throw new SosRetryableError(
        `Chưa gửi được báo "đang xử lý" của SOS ${alertId}, sẽ thử lại.`,
      );
    }
    await markerRef.update({ status: 'sent' });
    return result;
  } catch (err) {
    if (err instanceof SosRetryableError) throw err;
    if (senderDone) {
      await markerRef.update({ claimedAtMs: 0, senderDone: true }).catch(() => {});
    } else {
      await markerRef.delete().catch(() => {});
    }
    throw err;
  }
}

export const onSosAckCreated = onDocumentCreated(
  {
    document: 'families/{fid}/sosAlerts/{alertId}/acks/{uid}',
    region: 'asia-southeast1',
    retry: true,
  },
  async (event) => {
    ensureApp();
    const snap = event.data;
    if (!snap) return;
    await handleSosAckCreated({
      db: getFirestore(),
      messaging: getMessaging(),
      familyId: event.params.fid,
      alertId: event.params.alertId,
      ackUid: event.params.uid,
      ack: (snap.data() ?? {}) as SosAckDoc,
    });
  },
);
