/**
 * Family Hub v12 Inbox & Contextual Messaging Service
 * - Event RSVP aggregator (adults, children, estimated banquet tables at 6 guests/table)
 * - Smart message action-hint extraction (expense quick-log & task cues)
 * - Morning Daily Digest formatter
 */

import { parseTelegramQuickLog, ParsedQuickExpense } from '../adapters/telegram-bot-adapter';
import { NotificationPayload } from './notification-dispatcher';

export type RsvpStatus = 'GOING' | 'MAYBE' | 'DECLINED';

export interface EventRsvpRecord {
  eventId: string;
  personId: string;
  personName: string;
  status: RsvpStatus;
  adultsCount: number;
  childrenCount: number;
  note?: string;
}

export interface EventRsvpSummary {
  eventId: string;
  goingResponses: number;
  maybeResponses: number;
  declinedResponses: number;
  totalAdults: number;
  totalChildren: number;
  totalPeople: number;
  estimatedTables: number;
}

export function summarizeEventRsvp(
  eventId: string,
  records: EventRsvpRecord[],
  seatsPerTable = 6
): EventRsvpSummary {
  const scoped = records.filter((r) => r.eventId === eventId);
  let goingResponses = 0;
  let maybeResponses = 0;
  let declinedResponses = 0;
  let totalAdults = 0;
  let totalChildren = 0;

  for (const r of scoped) {
    if (r.status === 'GOING') {
      goingResponses++;
      totalAdults += Math.max(0, r.adultsCount);
      totalChildren += Math.max(0, r.childrenCount);
    } else if (r.status === 'MAYBE') {
      maybeResponses++;
    } else {
      declinedResponses++;
    }
  }

  const totalPeople = totalAdults + totalChildren;
  const perTable = Math.max(1, seatsPerTable);
  const estimatedTables = totalPeople > 0 ? Math.ceil(totalPeople / perTable) : 0;

  return {
    eventId,
    goingResponses,
    maybeResponses,
    declinedResponses,
    totalAdults,
    totalChildren,
    totalPeople,
    estimatedTables,
  };
}

export interface MessageActionHints {
  expenseHint: ParsedQuickExpense | null;
  suggestsTask: boolean;
  suggestsRsvp: boolean;
}

export function extractMessageActionHints(messageText: string): MessageActionHints {
  const trimmed = (messageText || '').trim();
  if (!trimmed) {
    return { expenseHint: null, suggestsTask: false, suggestsRsvp: false };
  }
  const lower = trimmed.toLowerCase();
  const expenseHint = parseTelegramQuickLog(trimmed);
  const taskCues = ['nho ', 'nhớ ', 'mua ', 'don ', 'dọn ', 'sua ', 'sửa ', 'don con', 'đón con', 'thay '];
  const rsvpCues = ['gio to', 'giỗ tổ', 'hop mat', 'họp mặt', 'mam co', 'mâm cỗ', 'tham du', 'tham dự'];

  return {
    expenseHint,
    suggestsTask: taskCues.some((kw) => lower.includes(kw)),
    suggestsRsvp: rsvpCues.some((kw) => lower.includes(kw)),
  };
}

export interface DailyDigestSummary {
  title: string;
  body: string;
  count: number;
}

export function buildDailyDigest(
  deferredItems: NotificationPayload[],
  dateLabel = 'Hôm nay'
): DailyDigestSummary {
  if (deferredItems.length === 0) {
    return {
      title: `Bản tin sáng Family Hub (${dateLabel})`,
      body: 'Hôm nay gia đình chưa có nhắc nhở quan trọng nào. Chúc cả nhà một ngày bình an!',
      count: 0,
    };
  }
  const lines = deferredItems.slice(0, 5).map((item, i) => `${i + 1}. ${item.title}`);
  const extra =
    deferredItems.length > 5
      ? `\n...và ${deferredItems.length - 5} thông báo khác trong Hộp thư.`
      : '';

  return {
    title: `Bản tin sáng (${deferredItems.length} nhắc nhở) — ${dateLabel}`,
    body: `${lines.join('\n')}${extra}`,
    count: deferredItems.length,
  };
}
