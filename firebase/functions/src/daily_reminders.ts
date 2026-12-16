import { ensureDefaultApp } from './firebase_app';
import { isAlreadyExistsError } from './firestore_errors';
import {
  FieldValue,
  getFirestore,
  type DocumentReference,
  type Firestore,
  type Query,
  type QueryDocumentSnapshot,
} from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { getMessaging } from 'firebase-admin/messaging';
import { onSchedule } from 'firebase-functions/v2/scheduler';
import {
  sendPushToUids,
  type DevicePush,
  type MessagingLike,
  type PushText,
} from './fcm';
import {
  daysUntilLunarAnniversary,
  jdFromDate,
  nextAnniversaryOccurrences,
  parseAnniversaryCustom,
  parseVnDate,
  solarToLunar,
  toVnDateComponents,
  type SolarDateParts,
} from './lunar';
import {
  isAnniversaryInScopeFor,
  parseAnniversaryScope,
  treePersonFromDoc,
  type TreePerson,
} from './anniversary_scope';
import { t, type Lang, type MessageKey } from './messages';

const REGION = 'asia-southeast1';
const CHANNEL_REMINDERS = 'family_hub_reminders';
const DEFAULT_ANNIVERSARY_REMIND_DAYS = 3;
const MAX_ANNIVERSARY_REMIND_DAYS = 365;
const VEHICLE_REMIND_DAYS = new Set([30, 7, 1]);
/** Các lựa chọn "Nhắc trước ngày giỗ" trong app (Cài đặt → Thông tin họ). */
const COMMON_ANNIVERSARY_REMIND_DAYS = [0, 1, 3, 7];
const VEHICLE_DUE_FIELDS = ['inspectionDue', 'roadFeeDue', 'insuranceDue'];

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

function isMissingIndexError(err: unknown): boolean {
  if (!err || typeof err !== 'object') return false;
  const code = (err as { code?: unknown }).code;
  if (code === 9 || code === '9' || code === 'failed-precondition') {
    return true;
  }
  const msg = (err as { message?: unknown }).message;
  return typeof msg === 'string' && msg.includes('FAILED_PRECONDITION');
}

/**
 * Chạy các truy vấn hẹp; nếu Firestore báo thiếu chỉ mục (chưa deploy
 * firestore:indexes hoặc chỉ mục đang dựng) thì đọc cả nhóm như cách cũ,
 * để không lỡ nhắc trong ngày deploy.
 */
async function narrowOrScan(
  db: Firestore,
  group: string,
  queries: Query[],
): Promise<QueryDocumentSnapshot[]> {
  try {
    const snaps = await Promise.all(queries.map((q) => q.get()));
    const byPath = new Map<string, QueryDocumentSnapshot>();
    for (const snap of snaps) {
      for (const doc of snap.docs) byPath.set(doc.ref.path, doc);
    }
    return [...byPath.values()];
  } catch (err) {
    if (!isMissingIndexError(err)) throw err;
    logger.warn('Nhắc 7h30: thiếu chỉ mục, đọc cả nhóm', { group });
    return (await db.collectionGroup(group).get()).docs;
  }
}

/**
 * Các mốc "còn N ngày" có thể làm nảy nhắc giỗ hôm nay: 0, các lựa chọn
 * trong app, và số lạ mà nhà/họ nào đó còn lưu (thường không có, nên truy
 * vấn này chỉ tốn 1 lượt đọc).
 */
async function loadAnniversaryOffsets(db: Firestore): Promise<number[]> {
  const offsets = new Set<number>([
    ...COMMON_ANNIVERSARY_REMIND_DAYS,
    DEFAULT_ANNIVERSARY_REMIND_DAYS,
  ]);
  const known = [...offsets];
  const docs = await narrowOrScan(db, 'spaceSettings', [
    db
      .collectionGroup('spaceSettings')
      .where('value.anniversaryRemindDaysBefore', 'not-in', known),
    db
      .collectionGroup('spaceSettings')
      .where('anniversaryRemindDaysBefore', 'not-in', known),
  ]);
  for (const doc of docs) {
    const raw = (doc.data() ?? {}) as Record<string, unknown>;
    const nested =
      raw.value && typeof raw.value === 'object'
        ? (raw.value as Record<string, unknown>).anniversaryRemindDaysBefore
        : undefined;
    for (const val of [nested, raw.anniversaryRemindDaysBefore]) {
      if (
        typeof val === 'number' &&
        Number.isFinite(val) &&
        val >= 0 &&
        val <= MAX_ANNIVERSARY_REMIND_DAYS
      ) {
        offsets.add(Math.trunc(val));
      }
    }
  }
  return [...offsets];
}

/**
 * Ngày âm (tháng → các ngày) của hôm nay + từng mốc. Ngày 29 kèm ngày 30
 * vì giỗ ngày 30 rơi vào ngày 29 khi tháng thiếu. Mỗi mốc kèm thêm ngày
 * hôm sau, vì nhà cúng trước một ngày (tiên thường) có ngày cúng sớm hơn
 * ngày mất một ngày (DEC-036).
 */
function lunarTargets(
  refSolar: SolarDateParts,
  offsets: number[],
): Map<number, Set<number>> {
  const byMonth = new Map<number, Set<number>>();
  for (const n of new Set(offsets.flatMap((o) => [o, o + 1]))) {
    const s = addDaysToSolar(refSolar, n);
    const l = solarToLunar(s.day, s.month, s.year);
    const days = byMonth.get(l.month) ?? new Set<number>();
    days.add(l.day);
    if (l.day === 29) days.add(30);
    byMonth.set(l.month, days);
  }
  return byMonth;
}

/** Hạn xe hôm nay + 30/7/1 ngày, viết cả kiểu 05/03/2027 lẫn 5/3/2027. */
function vehicleDueStrings(refSolar: SolarDateParts): string[] {
  const out = new Set<string>();
  for (const n of VEHICLE_REMIND_DAYS) {
    const s = addDaysToSolar(refSolar, n);
    for (const d of [String(s.day), String(s.day).padStart(2, '0')]) {
      for (const m of [String(s.month), String(s.month).padStart(2, '0')]) {
        out.add(`${d}/${m}/${s.year}`);
      }
    }
  }
  return [...out];
}

function chunk<T>(items: T[], size: number): T[][] {
  const out: T[][] = [];
  for (let i = 0; i < items.length; i += size) {
    out.push(items.slice(i, i + size));
  }
  return out;
}

interface ReminderCandidate {
  space: 'family' | 'clan';
  spaceId: string;
  markerKey: string;
  /** Câu chữ theo ngôn ngữ của từng máy nhận (khi máy chỉ có việc này). */
  text: (lang: Lang) => PushText;
  /** Câu ngắn để ghép vào thông báo gộp nhiều việc. */
  shortText: (lang: Lang) => string;
  /**
   * Thứ tự trong thông báo gộp: 0 giỗ hôm nay, 1 tiên thường hôm nay,
   * 2 giỗ sắp tới, 3 hạn xe; cùng nhóm thì việc gần hơn đứng trước.
   */
  rank: number;
  days: number;
  categoryKey: 'notifyAnniversary' | 'notifyBillsAndVehicles';
  data: Record<string, string>;
  /** Giỗ của người trên cây họ: chỉ nhắc tài khoản có người này trong phạm vi. */
  clanPersonId?: string;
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

  // Chỉ đọc mục có thể đến hạn hôm nay, không quét cả nhóm mỗi ngày.
  const targets = lunarTargets(refSolar, await loadAnniversaryOffsets(db));
  const lunarQueries = (group: string, monthField: string, dayField: string) =>
    [...targets.entries()].flatMap(([month, days]) =>
      chunk([...days], 30).map((part) =>
        db
          .collectionGroup(group)
          .where(monthField, '==', month)
          .where(dayField, 'in', part),
      ),
    );
  const dueStrings = vehicleDueStrings(refSolar);
  const [clanPersonDocs, customEventDocs, vehicleDocs] = await Promise.all([
    narrowOrScan(
      db,
      'clanPersons',
      lunarQueries('clanPersons', 'deathLunarMonth', 'deathLunarDay'),
    ),
    narrowOrScan(
      db,
      'customEvents',
      lunarQueries('customEvents', 'lunarMonth', 'lunarDay'),
    ),
    narrowOrScan(
      db,
      'vehicles',
      VEHICLE_DUE_FIELDS.flatMap((field) =>
        chunk(dueStrings, 30).map((part) =>
          db.collectionGroup('vehicles').where(field, 'in', part),
        ),
      ),
    ),
  ]);

  const settingsCache = new Map<string, Record<string, unknown>>();
  const getSpaceSettings = async (
    space: 'family' | 'clan',
    spaceId: string,
  ): Promise<Record<string, unknown>> => {
    const cacheKey = `${space}:${spaceId}`;
    const cached = settingsCache.get(cacheKey);
    if (cached !== undefined) return cached;
    const root = space === 'clan' ? 'clans' : 'families';
    const snap = await db.doc(`${root}/${spaceId}/spaceSettings/value`).get();
    const raw = (snap.exists ? snap.data() ?? {} : {}) as Record<
      string,
      unknown
    >;
    const unwrapped =
      raw.value && typeof raw.value === 'object'
        ? (raw.value as Record<string, unknown>)
        : raw;
    settingsCache.set(cacheKey, unwrapped);
    return unwrapped;
  };

  const remindDaysCache = new Map<string, number>();
  const getRemindDaysBefore = async (
    space: 'family' | 'clan',
    spaceId: string,
  ): Promise<number> => {
    const cacheKey = `${space}:${spaceId}`;
    const cached = remindDaysCache.get(cacheKey);
    if (cached !== undefined) return cached;

    const unwrapped = await getSpaceSettings(space, spaceId);
    let days = DEFAULT_ANNIVERSARY_REMIND_DAYS;
    {
      const val = unwrapped.anniversaryRemindDaysBefore;
      if (
        typeof val === 'number' &&
        Number.isFinite(val) &&
        val >= 0 &&
        val <= MAX_ANNIVERSARY_REMIND_DAYS
      ) {
        days = Math.trunc(val);
      }
    }
    remindDaysCache.set(cacheKey, days);
    return days;
  };

  const memberUidsCache = new Map<string, string[]>();
  const memberPersonCache = new Map<string, Map<string, string>>();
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
    const persons = new Map<string, string>();
    for (const m of snap.docs) {
      const uid = m.id.trim();
      if (uid.length > 0 && !seen.has(uid)) {
        seen.add(uid);
        uids.push(uid);
        const pid = cleanText((m.data() ?? {}).personId);
        if (pid.length > 0) persons.set(uid, pid);
      }
    }
    memberUidsCache.set(cacheKey, uids);
    memberPersonCache.set(cacheKey, persons);
    return uids;
  };

  // Cây họ chỉ đọc khi cần lọc theo phạm vi (phạm vi 1–2 và có tài khoản
  // đã gắn với người trên cây), mỗi họ một lần.
  const treeCache = new Map<string, Map<string, TreePerson>>();
  const getClanTree = async (cid: string): Promise<Map<string, TreePerson>> => {
    const cached = treeCache.get(cid);
    if (cached !== undefined) return cached;
    const snap = await db.collection(`clans/${cid}/clanPersons`).get();
    const tree = new Map<string, TreePerson>();
    for (const d of snap.docs) {
      tree.set(
        d.id,
        treePersonFromDoc(d.id, (d.data() ?? {}) as Record<string, unknown>),
      );
    }
    treeCache.set(cid, tree);
    return tree;
  };

  const uidsInAnniversaryScope = async (
    cid: string,
    personId: string,
    uids: string[],
  ): Promise<string[]> => {
    const scope = parseAnniversaryScope(
      (await getSpaceSettings('clan', cid)).anniversaryScope,
    );
    if (scope >= 3) return uids;
    const persons = memberPersonCache.get(`clan:${cid}`) ?? new Map();
    if (!uids.some((u) => persons.has(u))) return uids;
    const tree = await getClanTree(cid);
    return uids.filter((u) =>
      isAnniversaryInScopeFor(scope, personId, persons.get(u) ?? null, tree),
    );
  };

  const candidates: ReminderCandidate[] = [];

  for (const doc of clanPersonDocs) {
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

    // Nhắc trước N ngày tính từ ngày cúng đầu tiên; mỗi ngày cúng có một
    // thông báo trong ngày (DEC-036).
    const remindBefore = await getRemindDaysBefore('clan', cid);
    const occurrences = nextAnniversaryOccurrences(
      lunarDay,
      lunarMonth,
      isLeap,
      refSolar,
      parseAnniversaryCustom(await getSpaceSettings('clan', cid)),
    );
    const daysTo = (s: SolarDateParts) =>
      jdFromDate(s.day, s.month, s.year) - refJd;
    const dueToday = occurrences.find((o) => daysTo(o.solar) === 0);
    const first = occurrences[0];
    const occ = dueToday ?? first;
    const daysUntil = daysTo(occ.solar);
    if (dueToday === undefined && daysUntil !== remindBefore) {
      continue;
    }
    const isEve = daysUntil === 0 && occ.kind === 'tienThuong';

    const occSolar = occ.solar;
    const solarStr = formatSolarDdMmYyyy(occSolar);
    const name = cleanText(data.name) || cleanText(data.fullName);
    const relation = cleanText(data.relation);
    const lunarDate = `${String(lunarDay).padStart(2, '0')}/${String(lunarMonth).padStart(2, '0')}`;

    const whoFor = (lang: Lang): string => {
      const personName = name || t('commonFamilyMember', {}, lang);
      return relation ? `${relation} ${personName}` : personName;
    };
    const text = (lang: Lang): PushText => {
      const who = whoFor(lang);
      // Dựng từ ngày, tháng âm theo ngôn ngữ máy nhận, không dùng chữ đã lưu
      // (chữ lưu là tiếng Việt, vd "05/03 nhuận Âm").
      const lunarLabel = t(
        isLeap ? 'reminderLunarDateLeap' : 'reminderLunarDate',
        { date: lunarDate },
        lang,
      );
      return {
        title: isEve
          ? t('reminderAnnivEveTitle', { who }, lang)
          : daysUntil === 0
            ? t('reminderAnnivTodayTitle', { who }, lang)
            : t('reminderAnnivSoonTitle', { days: daysUntil, who }, lang),
        body: t(
          'reminderAnnivBody',
          { lunar: lunarLabel, solar: solarStr },
          lang,
        ),
      };
    };

    candidates.push({
      space: 'clan',
      spaceId: cid,
      markerKey: `${refVn.isoDate}_anniv_person_${personId}_${isEve ? 't' : 'd'}${daysUntil}`,
      text,
      shortText: (lang) =>
        isEve
          ? t('reminderShortAnnivEve', { who: whoFor(lang) }, lang)
          : daysUntil === 0
            ? t('reminderShortAnnivToday', { who: whoFor(lang) }, lang)
            : t('reminderShortAnnivSoon', { who: whoFor(lang), days: daysUntil }, lang),
      rank: isEve ? 1 : daysUntil === 0 ? 0 : 2,
      days: daysUntil,
      categoryKey: 'notifyAnniversary',
      clanPersonId: personId,
      data: {
        type: 'anniversary',
        space: 'clan',
        targetId: personId,
        familyId: '',
        clanId: cid,
        alertId: '',
        focusDate: solarStr,
      },
    });
  }

  for (const doc of customEventDocs) {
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
    const savedTitle = cleanText(data.title);
    const place = cleanText(data.place);

    const titleFor = (lang: Lang): string =>
      savedTitle || t('reminderEventDefaultTitle', {}, lang);
    const text = (lang: Lang): PushText => {
      const eventTitle = titleFor(lang);
      // Theo ngôn ngữ máy nhận, không dùng chữ âm lịch đã lưu (tiếng Việt).
      const lunarLabel = t(
        lunarLeap ? 'reminderLunarDateLeap' : 'reminderLunarDate',
        { date: `${lunarDay}/${lunarMonth}` },
        lang,
      );
      return {
        title:
          daysUntil === 0
            ? t('reminderEventTodayTitle', { title: eventTitle }, lang)
            : t('reminderEventSoonTitle', { days: daysUntil, title: eventTitle }, lang),
        body: [lunarLabel, t('reminderSolarDate', { date: solarStr }, lang), place]
          .filter((s) => s.length > 0)
          .join(' · '),
      };
    };

    candidates.push({
      space,
      spaceId,
      markerKey: `${refVn.isoDate}_anniv_event_${eventId}_d${daysUntil}`,
      text,
      shortText: (lang) =>
        daysUntil === 0
          ? t('reminderShortEventToday', { title: titleFor(lang) }, lang)
          : t('reminderShortEventSoon', { title: titleFor(lang), days: daysUntil }, lang),
      rank: daysUntil === 0 ? 0 : 2,
      days: daysUntil,
      categoryKey: 'notifyAnniversary',
      data: {
        type: 'anniversary',
        space,
        targetId: eventId,
        familyId: space === 'family' ? spaceId : '',
        clanId: space === 'clan' ? spaceId : '',
        alertId: '',
        focusDate: solarStr,
      },
    });
  }

  for (const doc of vehicleDocs) {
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
    const savedName = cleanText(data.name);
    const plate = cleanText(data.plate);

    const fields: Array<{ kindKey: string; labelKey: MessageKey; raw: unknown }> = [];
    if (isCar) {
      fields.push(
        {
          kindKey: 'inspection',
          labelKey: 'reminderVehicleInspection',
          raw: data.inspectionDue,
        },
        {
          kindKey: 'roadFee',
          labelKey: 'reminderVehicleRoadFee',
          raw: data.roadFeeDue,
        },
      );
    }
    fields.push({
      kindKey: 'insurance',
      labelKey: 'reminderVehicleInsurance',
      raw: data.insuranceDue,
    });

    for (const f of fields) {
      const due = parseVnDate(cleanText(f.raw));
      if (!due) continue;
      const daysLeft = solarDiffDays(due, refSolar);
      if (!VEHICLE_REMIND_DAYS.has(daysLeft)) continue;

      const dueStr = formatSolarDdMmYyyy(due);
      const text = (lang: Lang): PushText => ({
        title: t(
          'reminderVehicleTitle',
          {
            label: t(f.labelKey, {}, lang),
            name: savedName || t('reminderVehicleDefaultName', {}, lang),
          },
          lang,
        ),
        body:
          t('reminderVehicleBody', { days: daysLeft, due: dueStr }, lang) +
          (plate ? t('reminderVehiclePlate', { plate }, lang) : ''),
      });

      candidates.push({
        space: 'family',
        spaceId: fid,
        markerKey: `${refVn.isoDate}_vehicle_${vehicleId}_${f.kindKey}_d${daysLeft}`,
        text,
        shortText: (lang) => {
          const label = t(f.labelKey, {}, lang).toLocaleLowerCase(lang);
          if (plate) {
            return t('reminderShortVehicle', { name: plate, label, days: daysLeft }, lang);
          }
          if (savedName) {
            return t('reminderShortVehicleNamed', { name: savedName, label, days: daysLeft }, lang);
          }
          return t('reminderShortVehicleNoName', { label, days: daysLeft }, lang);
        },
        rank: 3,
        days: daysLeft,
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

  let skippedDuplicates = 0;

  // Bước 1: giữ dấu "đã gửi" cho từng việc trước khi gửi, để lần chạy lại
  // trong ngày không gửi trùng (DEC-038 giữ cách chống trùng theo từng việc).
  const claimed: Array<{ c: ReminderCandidate; markerRef: DocumentReference }> = [];
  const itemsByUid = new Map<string, number[]>();
  for (const c of candidates) {
    let uids = await getMemberUids(c.space, c.spaceId);
    if (c.clanPersonId !== undefined) {
      uids = await uidsInAnniversaryScope(c.spaceId, c.clanPersonId, uids);
    }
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
      await releaseMarkers(claimed.map((x) => x.markerRef));
      throw err;
    }
    const index = claimed.length;
    claimed.push({ c, markerRef });
    for (const uid of new Set(uids)) {
      const list = itemsByUid.get(uid) ?? [];
      list.push(index);
      itemsByUid.set(uid, list);
    }
  }

  // Bước 2: mỗi người một thông báo gom mọi việc của người đó trong ngày.
  const reached = new Set<number>();
  try {
    for (const [uid, indexes] of itemsByUid) {
      const ordered = sortReminderIndexes(indexes, claimed.map((x) => x.c));
      const included = new Set<number>();
      const pushRes = await sendPushToUids(db, messaging, {
        uids: [uid],
        channelId: CHANNEL_REMINDERS,
        isEmergency: false,
        nowDate: now,
        data: {},
        deferIfQuiet: true,
        perDevice: (lang, device) => {
          const mine = ordered.filter(
            (i) => device[claimed[i].c.categoryKey] !== false,
          );
          if (mine.length === 0) return null;
          for (const i of mine) included.add(i);
          return buildReminderPush(
            mine.map((i) => claimed[i].c),
            lang,
          );
        },
      });
      if (pushRes.successCount > 0 || (pushRes.deferredTokens ?? 0) > 0) {
        for (const i of included) reached.add(i);
      }
    }
  } catch (err) {
    await releaseMarkers(
      claimed.filter((_, i) => !reached.has(i)).map((x) => x.markerRef),
    );
    throw err;
  }

  // Việc không tới hay hẹn gửi được cho máy nào (tắt loại này, chưa có máy,
  // hoặc FCM lỗi tạm thời) thì bỏ dấu để lần chạy sau còn gửi lại.
  await releaseMarkers(
    claimed.filter((_, i) => !reached.has(i)).map((x) => x.markerRef),
  );

  return { sent: reached.size, skippedDuplicates };
}

async function releaseMarkers(refs: DocumentReference[]): Promise<void> {
  await Promise.all(refs.map((ref) => ref.delete().catch(() => {})));
}

/** Sắp việc theo thứ tự trong thông báo gộp (giữ thứ tự cũ khi bằng nhau). */
function sortReminderIndexes(
  indexes: number[],
  items: ReminderCandidate[],
): number[] {
  return [...indexes].sort(
    (a, b) =>
      items[a].rank - items[b].rank ||
      items[a].days - items[b].days ||
      a - b,
  );
}

/** Số việc tối đa ghi trong nội dung thông báo gộp, còn lại ghi "và … việc khác". */
const GROUP_BODY_MAX_ITEMS = 3;

/**
 * Thông báo cho một máy: một việc thì giữ câu cũ, nhiều việc thì gom thành
 * "Hôm nay có {số} việc cần nhớ", bấm vào mở màn Hôm nay.
 */
function buildReminderPush(
  items: ReminderCandidate[],
  lang: Lang,
): DevicePush {
  if (items.length === 1) {
    const only = items[0];
    return { text: only.text(lang), data: only.data, categoryKey: only.categoryKey };
  }
  const shown = items.slice(0, GROUP_BODY_MAX_ITEMS).map((c) => c.shortText(lang));
  const rest = items.length - shown.length;
  const body =
    shown.join(' · ') +
    (rest > 0 ? ` ${t('reminderGroupMore', { count: rest }, lang)}` : '');
  const categories = new Set(items.map((c) => c.categoryKey));
  return {
    text: { title: t('reminderGroupTitle', { count: items.length }, lang), body },
    data: {
      type: 'today',
      space: items[0].data.space,
      targetId: '',
      familyId: '',
      clanId: '',
      alertId: '',
    },
    categoryKey: categories.size === 1 ? items[0].categoryKey : '',
    categoryKeys: [...categories],
    spaces: [...new Set(items.map((c) => `${c.space}:${c.spaceId}`))],
  };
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
