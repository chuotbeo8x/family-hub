import { getApps, initializeApp } from 'firebase-admin/app';
import { getFirestore, type Firestore } from 'firebase-admin/firestore';
import { getMessaging } from 'firebase-admin/messaging';
import { onDocumentCreated } from 'firebase-functions/v2/firestore';
import {
  sendPushToUids,
  type MessagingLike,
  type SendPushResult,
} from './fcm';

function ensureApp(): void {
  if (getApps().length === 0) {
    initializeApp();
  }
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

function buildSosNotificationContent(alert: SosAlertDoc): {
  title: string;
  body: string;
} {
  const senderName = cleanText(alert.senderName) || 'Người thân';
  const title = `KHẨN CẤP: ${senderName} vừa bấm SOS`;

  const parts: string[] = ['Cần giúp ngay'];
  const battery =
    typeof alert.batteryPercent === 'number' &&
    Number.isFinite(alert.batteryPercent)
      ? Math.round(alert.batteryPercent)
      : null;
  if (battery !== null) {
    parts.push(`Pin còn ${battery}%`);
  }

  const hasGps =
    typeof alert.lat === 'number' &&
    Number.isFinite(alert.lat) &&
    typeof alert.lng === 'number' &&
    Number.isFinite(alert.lng);
  const home = cleanText(alert.homeAddress);
  if (hasGps) {
    parts.push('Đã gửi kèm vị trí');
  } else if (home.length > 0) {
    parts.push(`Địa chỉ: ${home}`);
  }

  const body = `${parts.join(' · ')}. Mở ứng dụng để xem và gọi lại ngay.`;
  return { title, body };
}

export async function handleSosAlertCreated(params: {
  db: Firestore;
  messaging: MessagingLike;
  familyId: string;
  alertId: string;
  alert: SosAlertDoc;
  nowDate?: Date;
}): Promise<SendPushResult> {
  if (params.alert.isTest === true) {
    return {
      attemptedTokens: 0,
      successCount: 0,
      failureCount: 0,
      removedTokenCount: 0,
    };
  }

  const familyId = params.familyId.trim();
  const alertId = params.alertId.trim();
  if (!familyId || !alertId) {
    return {
      attemptedTokens: 0,
      successCount: 0,
      failureCount: 0,
      removedTokenCount: 0,
    };
  }

  const senderUid = cleanText(params.alert.senderUid);
  const membersSnap = await params.db
    .collection(`families/${familyId}/members`)
    .get();
  const recipientUids = membersSnap.docs
    .map((doc) => doc.id)
    .filter((uid) => uid.length > 0 && uid !== senderUid);

  if (recipientUids.length === 0) {
    return {
      attemptedTokens: 0,
      successCount: 0,
      failureCount: 0,
      removedTokenCount: 0,
    };
  }

  const { title, body } = buildSosNotificationContent(params.alert);
  return sendPushToUids(params.db, params.messaging, {
    uids: recipientUids,
    title,
    body,
    channelId: 'family_hub_emergency',
    isEmergency: true,
    nowDate: params.nowDate,
    data: {
      type: 'sos',
      space: 'family',
      targetId: alertId,
      familyId,
      clanId: '',
      alertId,
    },
  });
}

export const onSosAlertCreated = onDocumentCreated(
  {
    document: 'families/{fid}/sosAlerts/{alertId}',
    region: 'asia-southeast1',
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
    });
  },
);
