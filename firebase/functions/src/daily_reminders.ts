import { ensureDefaultApp } from './firebase_app';
import {
  FieldValue,
  getFirestore,
  type Firestore,
  type Query,
  type QueryDocumentSnapshot,
} from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { getMessaging } from 'firebase-admin/messaging';
import { onSchedule } from 'firebase-functions/v2/scheduler';
import {
  sendPushToUids,
  type MessagingLike,
  type SendPushResult,
} from './fcm';
import {
  daysUntilLunarAnniversary,
  jdFromDate,
  lunarAnniversaryKeysOn,
  parseVnDate,
  toVnDateComponents,
  type SolarDateParts,
} from './lunar';

const REGION = 'asia-southeast1';
const CHANNEL_REMINDERS = 'family_hub_reminders';
const DEFAULT_ANNIVERSARY_REMIND_DAYS = 3;
const MAX_ANNIVERSARY_REMIND_DAYS = 365;
const VEHICLE_REMIND_DAYS = new Set([30, 7, 1]);
const VEHICLE_DUE_FIELDS = ['inspectionDue', 'roadFeeDue', 'insuranceDue'];
const REMIND_DAYS_FIELD = 'anniversaryRemindDaysBefore';
// Mã lỗi gRPC khi truy vấn cần chỉ mục mà chỉ mục chưa dựng xong.
const FAILED_PRECONDITION = 9;

function ensureApp(): void {
  ensureDefaultApp();
}

function cleanText(raw: unknown): string {
  return typeof raw === 'string' ? raw.trim() : '';
}

function isValidIntInRange(raw: unknown, min: number, max: number): raw is number {
  return (
    typeof raw === 'number' &&
    Number.isFinite(raw) &&
    Number.isInteger(raw) &&
    raw >= min &&
    raw <= max
  );
}

function isAlreadyExistsError(err: unknown): boolean {
  if (!err || typeof err !== 'object') return false;
  const code = (err as { code?: unknown }).code;
  if (code === 6 || code === '6' || code === 'already-exists') {
    return true;
  }
  const msg = (err as { message?: unknown }).message;
  return typeof msg === 'string' && msg.includes('ALREADY_EXISTS');
}

function solarDiffDays(target: SolarDateParts, ref: SolarDateParts): number {
  const targetUtc = Date.UTC(target.year, target.month - 1, target.day);
  const refUtc = Date.UTC(ref.year, ref.month - 1, ref.day);
  return Math.round((targetUtc - refUtc) / 86400000);
}

function addDaysToSolar(ref: SolarDateParts, days: number): SolarDateParts {
  const d = new Date(Date.UTC(ref.year, ref.month - 1, ref.day + days));
  return {
    day: d.getUTCDate(),
    month: d.getUTCMonth() + 1,
    year: d.getUTCFullYear(),
  };
}

function formatSolarDdMmYyyy(s: SolarDateParts): string {
  return `${String(s.day).padStart(2, '0')}/${String(s.month).padStart(2, '0')}/${s.year}`;
}

/** Số ngày nhắc trước giỗ trong spaceSettings/value; sai hoặc thiếu thì mặc định. */
function parseRemindDaysBefore(raw: Record<string, unknown>): number {
  const unwrapped =
    raw.value && typeof raw.value === 'object'
      ? (raw.value as Record<string, unknown>)
      : raw;
  const val = unwrapped[REMIND_DAYS_FIELD];
  if (
    typeof val === 'number' &&
    Number.isFinite(val) &&
    val >= 0 &&
    val <= MAX_ANNIVERSARY_REMIND_DAYS
  ) {
    return Math.trunc(val);
  }
  return DEFAULT_ANNIVERSARY_REMIND_DAYS;
}

function spaceKeyOfSettingsPath(path: string): string | null {
  const parts = path.split('/');
  if (
    parts.length !== 4 ||
    (parts[0] !== 'clans' && parts[0] !== 'families') ||
    parts[2] !== 'spaceSettings' ||
    parts[3] !== 'value'
  ) {
    return null;
  }
  return `${parts[0] === 'clans' ? 'clan' : 'family'}:${parts[1]}`;
}

/** Các cách app có thể ghi một ngày dương: dd/mm/yyyy, d/m/yyyy và lẫn hai kiểu. */
function vnDateSpellings(s: SolarDateParts): string[] {
  const days = new Set([String(s.day), String(s.day).padStart(2, '0')]);
  const months = new Set([String(s.month), String(s.month).padStart(2, '0')]);
  const out: string[] = [];
  for (const d of days) {
    for (const m of months) out.push(`${d}/${m}/${s.year}`);
  }
  return out;
}

async function readAll(queries: Query[]): Promise<QueryDocumentSnapshot[]> {
  const snaps = await Promise.all(queries.map((q) => q.get()));
  const byPath = new Map<string, QueryDocumentSnapshot>();
  for (const snap of snaps) {
    for (const doc of snap.docs) byPath.set(doc.ref.path, doc);
  }
  return [...byPath.values()];
}

/** Gom ngày âm cần tìm theo tháng để mỗi tháng chỉ một truy vấn `in`. */
function lunarQueries(
  db: Firestore,
  collection: string,
  monthField: string,
  dayField: string,
  refSolar: SolarDateParts,
  offsets: Iterable<number>,
): Query[] {
  const daysByMonth = new Map<number, Set<number>>();
  for (const offset of offsets) {
    const key = lunarAnniversaryKeysOn(addDaysToSolar(refSolar, offset));
    const days = daysByMonth.get(key.month) ?? new Set<number>();
    for (const d of key.days) days.add(d);
    daysByMonth.set(key.month, days);
  }
  return [...daysByMonth.entries()].map(([month, days]) =>
    db
      .collectionGroup(collection)
      .where(monthField, '==', month)
      .where(dayField, 'in', [...days]),
  );
}

interface ReminderSources {
  clanPersons: QueryDocumentSnapshot[];
  customEvents: QueryDocumentSnapshot[];
  vehicles: QueryDocumentSnapshot[];
  /** Số ngày nhắc của mọi nhà/họ đặt khác mặc định; nhà/họ khác là mặc định. Null = chưa biết. */
  knownRemindDays: Map<string, number> | null;
}

/**
 * Chỉ đọc bản ghi có ngày cần nhắc hôm nay: giỗ/sự kiện âm lịch rơi vào hôm
 * nay hoặc đúng "số ngày nhắc trước" của một nhà/họ nào đó, và xe có hạn sau
 * 30, 7, 1 ngày. Số ngày nhắc trước lấy từ các spaceSettings đặt khác mặc định.
 */
async function loadTargetedSources(
  db: Firestore,
  refSolar: SolarDateParts,
): Promise<ReminderSources> {
  const settingsDocs = await readAll([
    db
      .collectionGroup('spaceSettings')
      .where(`value.${REMIND_DAYS_FIELD}`, '!=', DEFAULT_ANNIVERSARY_REMIND_DAYS),
    db
      .collectionGroup('spaceSettings')
      .where(REMIND_DAYS_FIELD, '!=', DEFAULT_ANNIVERSARY_REMIND_DAYS),
  ]);
  const knownRemindDays = new Map<string, number>();
  const offsets = new Set([0, DEFAULT_ANNIVERSARY_REMIND_DAYS]);
  for (const doc of settingsDocs) {
    const spaceKey = spaceKeyOfSettingsPath(doc.ref.path);
    if (!spaceKey) continue;
    const days = parseRemindDaysBefore(
      (doc.data() ?? {}) as Record<string, unknown>,
    );
    knownRemindDays.set(spaceKey, days);
    offsets.add(days);
  }

  const dueSpellings = [...VEHICLE_REMIND_DAYS].flatMap((d) =>
    vnDateSpellings(addDaysToSolar(refSolar, d)),
  );
  const [clanPersons, customEvents, vehicles] = await Promise.all([
    readAll(
      lunarQueries(
        db, 'clanPersons', 'deathLunarMonth', 'deathLunarDay', refSolar, offsets,
      ),
    ),
    readAll(
      lunarQueries(db, 'customEvents', 'lunarMonth', 'lunarDay', refSolar, offsets),
    ),
    readAll(
      VEHICLE_DUE_FIELDS.map((field) =>
        db.collectionGroup('vehicles').where(field, 'in', dueSpellings),
      ),
    ),
  ]);
  return { clanPersons, customEvents, vehicles, knownRemindDays };
}

/** Cách cũ: quét hết. Chỉ dùng khi chỉ mục chưa dựng xong (vừa deploy). */
async function loadAllSources(db: Firestore): Promise<ReminderSources> {
  const [clanPersons, customEvents, vehicles] = await Promise.all([
    db.collectionGroup('clanPersons').get(),
    db.collectionGroup('customEvents').get(),
    db.collectionGroup('vehicles').get(),
  ]);
  return {
    clanPersons: clanPersons.docs,
    customEvents: customEvents.docs,
    vehicles: vehicles.docs,
    knownRemindDays: null,
  };
}

function isMissingIndexError(err: unknown): boolean {
  if (!err || typeof err !== 'object') return false;
  const code = (err as { code?: unknown }).code;
  return code === FAILED_PRECONDITION || code === 'failed-precondition';
}

async function loadReminderSources(
  db: Firestore,
  refSolar: SolarDateParts,
): Promise<ReminderSources> {
  try {
    return await loadTargetedSources(db, refSolar);
  } catch (err) {
    if (!isMissingIndexError(err)) throw err;
    logger.warn('Nhắc việc: chỉ mục chưa sẵn sàng, tạm quét hết', {
      message: (err as { message?: unknown }).message,
    });
    return loadAllSources(db);
  }
}

interface ReminderCandidate {
  space: 'family' | 'clan';
  spaceId: string;
  markerKey: string;
  title: string;
  body: string;
  categoryKey: 'notifyAnniversary' | 'notifyBillsAndVehicles';
  data: Record<string, string>;
}

export interface DailyRemindersResult {
  sent: number;
  skippedDuplicates: number;
}

export async function runDailyRemindersForDate(
  db: Firestore,
  messaging: MessagingLike,
  now: Date = new Date(),
): Promise<DailyRemindersResult> {
  const refVn = toVnDateComponents(now);
  const refSolar: SolarDateParts = {
    day: refVn.day,
    month: refVn.month,
    year: refVn.year,
  };
  const refJd = jdFromDate(refSolar.day, refSolar.month, refSolar.year);

  const sources = await loadReminderSources(db, refSolar);

  const remindDaysCache = new Map<string, number>();
  const getRemindDaysBefore = async (
    space: 'family' | 'clan',
    spaceId: string,
  ): Promise<number> => {
    const cacheKey = `${space}:${spaceId}`;
    const cached = remindDaysCache.get(cacheKey);
    if (cached !== undefined) return cached;

    if (sources.knownRemindDays) {
      // Nhà/họ không nằm trong danh sách đặt khác mặc định thì dùng mặc định.
      return sources.knownRemindDays.get(cacheKey) ?? DEFAULT_ANNIVERSARY_REMIND_DAYS;
    }
    const root = space === 'clan' ? 'clans' : 'families';
    const snap = await db.doc(`${root}/${spaceId}/spaceSettings/value`).get();
    const days = snap.exists
      ? parseRemindDaysBefore((snap.data() ?? {}) as Record<string, unknown>)
      : DEFAULT_ANNIVERSARY_REMIND_DAYS;
    remindDaysCache.set(cacheKey, days);
    return days;
  };

  const memberUidsCache = new Map<string, string[]>();
  const getMemberUids = async (
    space: 'family' | 'clan',
    spaceId: string,
  ): Promise<string[]> => {
    const cacheKey = `${space}:${spaceId}`;
    const cached = memberUidsCache.get(cacheKey);
    if (cached !== undefined) return cached;

    const root = space === 'clan' ? 'clans' : 'families';
    const snap = await db.collection(`${root}/${spaceId}/members`).get();
    const uids: string[] = [];
    const seen = new Set<string>();
    for (const m of snap.docs) {
      const uid = m.id.trim();
      if (uid.length > 0 && !seen.has(uid)) {
        seen.add(uid);
        uids.push(uid);
      }
    }
    memberUidsCache.set(cacheKey, uids);
    return uids;
  };

  const candidates: ReminderCandidate[] = [];

  for (const doc of sources.clanPersons) {
    const parts = doc.ref.path.split('/');
    if (
      parts.length !== 4 ||
      parts[0] !== 'clans' ||
      parts[2] !== 'clanPersons'
    ) {
      continue;
    }
    const cid = parts[1];
    const personId = parts[3];
    const data = (doc.data() ?? {}) as Record<string, unknown>;

    if (data.isAlive !== false) continue;

    const lunarDay = data.deathLunarDay;
    const lunarMonth = data.deathLunarMonth;
    if (
      !isValidIntInRange(lunarDay, 1, 30) ||
      !isValidIntInRange(lunarMonth, 1, 12)
    ) {
      continue;
    }
    const isLeap = data.deathLunarLeap === true;

    const remindBefore = await getRemindDaysBefore('clan', cid);
    const daysUntil = daysUntilLunarAnniversary(
      lunarDay,
      lunarMonth,
      isLeap,
      refSolar,
    );
    if (daysUntil !== remindBefore && daysUntil !== 0) {
      continue;
    }

    const occSolar = addDaysToSolar(refSolar, daysUntil);
    const solarStr = formatSolarDdMmYyyy(occSolar);
    const personName =
      cleanText(data.name) || cleanText(data.fullName) || 'Người thân';
    const relation = cleanText(data.relation);
    const who = relation ? `${relation} ${personName}` : personName;
    const lunarLabel =
      cleanText(data.deathAnniversaryLunar) ||
      `${String(lunarDay).padStart(2, '0')}/${String(lunarMonth).padStart(2, '0')}${isLeap ? ' nhuận' : ''} âm lịch`;

    const title =
      daysUntil === 0
        ? `Hôm nay giỗ ${who}`
        : `Còn ${daysUntil} ngày tới giỗ ${who}`;
    const body = `${lunarLabel} · Dương lịch ${solarStr}`;

    candidates.push({
      space: 'clan',
      spaceId: cid,
      markerKey: `${refVn.isoDate}_anniv_person_${personId}_d${daysUntil}`,
      title,
      body,
      categoryKey: 'notifyAnniversary',
      data: {
        type: 'anniversary',
        space: 'clan',
        targetId: personId,
        familyId: '',
        clanId: cid,
        alertId: '',
      },
    });
  }

  for (const doc of sources.customEvents) {
    const parts = doc.ref.path.split('/');
    if (
      parts.length !== 4 ||
      (parts[0] !== 'clans' && parts[0] !== 'families') ||
      parts[2] !== 'customEvents'
    ) {
      continue;
    }
    const space: 'clan' | 'family' =
      parts[0] === 'clans' ? 'clan' : 'family';
    const spaceId = parts[1];
    const eventId = parts[3];
    const data = (doc.data() ?? {}) as Record<string, unknown>;

    const spaceOwner = cleanText(data.spaceOwner).toLowerCase();
    if (spaceOwner === 'personal') continue;

    if (data.repeatYearlyLunar !== true) continue;
    // Máy đã đặt chuông cục bộ khi remindBefore != null (kể cả 0).
    if (data.remindBefore !== null && data.remindBefore !== undefined) {
      continue;
    }

    const lunarDay = data.lunarDay;
    const lunarMonth = data.lunarMonth;
    if (
      !isValidIntInRange(lunarDay, 1, 30) ||
      !isValidIntInRange(lunarMonth, 1, 12)
    ) {
      continue;
    }
    const lunarLeap = data.lunarLeap === true;

    const remindBefore = await getRemindDaysBefore(space, spaceId);
    const daysUntil = daysUntilLunarAnniversary(
      lunarDay,
      lunarMonth,
      lunarLeap,
      refSolar,
    );
    if (daysUntil !== remindBefore && daysUntil !== 0) {
      continue;
    }

    if (
      isValidIntInRange(data.day, 1, 31) &&
      isValidIntInRange(data.month, 1, 12) &&
      isValidIntInRange(data.year, 1000, 9999)
    ) {
      const startJd = jdFromDate(data.day, data.month, data.year);
      if (refJd + daysUntil < startJd) {
        continue;
      }
    }

    const occSolar = addDaysToSolar(refSolar, daysUntil);
    const solarStr = formatSolarDdMmYyyy(occSolar);
    const eventTitle = cleanText(data.title) || 'Sự kiện âm lịch';
    const lunarLabel =
      cleanText(data.lunarLabel) ||
      `${lunarDay}/${lunarMonth}${lunarLeap ? ' nhuận' : ''} âm lịch`;
    const place = cleanText(data.place);

    const title =
      daysUntil === 0
        ? `Hôm nay: ${eventTitle}`
        : `Còn ${daysUntil} ngày tới: ${eventTitle}`;
    const body = [lunarLabel, `Dương lịch ${solarStr}`, place]
      .filter((s) => s.length > 0)
      .join(' · ');

    candidates.push({
      space,
      spaceId,
      markerKey: `${refVn.isoDate}_anniv_event_${eventId}_d${daysUntil}`,
      title,
      body,
      categoryKey: 'notifyAnniversary',
      data: {
        type: 'anniversary',
        space,
        targetId: eventId,
        familyId: space === 'family' ? spaceId : '',
        clanId: space === 'clan' ? spaceId : '',
        alertId: '',
      },
    });
  }

  for (const doc of sources.vehicles) {
    const parts = doc.ref.path.split('/');
    if (
      parts.length !== 4 ||
      parts[0] !== 'families' ||
      parts[2] !== 'vehicles'
    ) {
      continue;
    }
    const fid = parts[1];
    const vehicleId = parts[3];
    const data = (doc.data() ?? {}) as Record<string, unknown>;

    const spaceOwner = cleanText(data.spaceOwner).toLowerCase();
    if (spaceOwner === 'personal') continue;

    const kind = cleanText(data.kind).toLowerCase() || 'car';
    const isCar = kind === 'car' || kind === 'ecar';
    const vehicleName = cleanText(data.name) || 'Xe gia đình';
    const plate = cleanText(data.plate);

    const fields: Array<{ kindKey: string; label: string; raw: unknown }> = [];
    if (isCar) {
      fields.push(
        { kindKey: 'inspection', label: 'Đăng kiểm', raw: data.inspectionDue },
        { kindKey: 'roadFee', label: 'Phí đường bộ', raw: data.roadFeeDue },
      );
    }
    fields.push({
      kindKey: 'insurance',
      label: 'Bảo hiểm',
      raw: data.insuranceDue,
    });

    for (const f of fields) {
      const due = parseVnDate(cleanText(f.raw));
      if (!due) continue;
      const daysLeft = solarDiffDays(due, refSolar);
      if (!VEHICLE_REMIND_DAYS.has(daysLeft)) continue;

      const dueStr = formatSolarDdMmYyyy(due);
      const title = `${f.label} xe sắp hết hạn: ${vehicleName}`;
      const body = `Còn ${daysLeft} ngày (hạn ${dueStr})${plate ? ` · Biển số ${plate}` : ''}`;

      candidates.push({
        space: 'family',
        spaceId: fid,
        markerKey: `${refVn.isoDate}_vehicle_${vehicleId}_${f.kindKey}_d${daysLeft}`,
        title,
        body,
        categoryKey: 'notifyBillsAndVehicles',
        data: {
          type: 'vehicle',
          space: 'family',
          targetId: vehicleId,
          familyId: fid,
          clanId: '',
          alertId: '',
        },
      });
    }
  }

  let sent = 0;
  let skippedDuplicates = 0;

  for (const c of candidates) {
    const uids = await getMemberUids(c.space, c.spaceId);
    if (uids.length === 0) continue;

    const root = c.space === 'family' ? 'families' : 'clans';
    const markerRef = db.doc(`${root}/${c.spaceId}/sentReminders/${c.markerKey}`);
    try {
      await markerRef.create({
        type: c.data.type,
        targetId: c.data.targetId,
        dateVn: refVn.isoDate,
        createdAt: FieldValue.serverTimestamp(),
      });
    } catch (err) {
      if (isAlreadyExistsError(err)) {
        skippedDuplicates += 1;
        continue;
      }
      throw err;
    }

    let pushRes: SendPushResult;
    try {
      pushRes = await sendPushToUids(db, messaging, {
        uids,
        title: c.title,
        body: c.body,
        channelId: CHANNEL_REMINDERS,
        categoryKey: c.categoryKey,
        isEmergency: false,
        nowDate: now,
        data: c.data,
      });
    } catch (err) {
      await markerRef.delete().catch(() => {});
      throw err;
    }

    if (pushRes.attemptedTokens === 0) {
      await markerRef.delete().catch(() => {});
      continue;
    }
    if (pushRes.successCount > 0) {
      sent += 1;
    }
  }

  return { sent, skippedDuplicates };
}

export const sendDailyReminders = onSchedule(
  {
    schedule: '30 7 * * *',
    timeZone: 'Asia/Ho_Chi_Minh',
    region: REGION,
  },
  async () => {
    ensureApp();
    await runDailyRemindersForDate(getFirestore(), getMessaging(), new Date());
  },
);
