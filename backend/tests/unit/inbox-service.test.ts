import {
  NotificationDispatcher,
  NotificationChannel,
  isWithinQuietHours,
} from '../../src/services/notification-dispatcher';
import {
  buildDailyDigest,
  extractMessageActionHints,
  summarizeEventRsvp,
} from '../../src/services/inbox-service';

describe('v12 Inbox, Quiet Hours, RSVP Banquet Summary & Smart Message Hints', () => {
  test('isWithinQuietHours handles overnight span (22:00 - 06:30) accurately', () => {
    expect(isWithinQuietHours(new Date(2026, 10, 26, 23, 15), '22:00', '06:30')).toBe(true);
    expect(isWithinQuietHours(new Date(2026, 10, 26, 5, 45), '22:00', '06:30')).toBe(true);
    expect(isWithinQuietHours(new Date(2026, 10, 26, 7, 30), '22:00', '06:30')).toBe(false);
    expect(isWithinQuietHours(new Date(2026, 10, 26, 21, 59), '22:00', '06:30')).toBe(false);
  });

  test('NotificationDispatcher defers P2 reminders during quiet hours but ALWAYS delivers P0 Emergency SOS', async () => {
    const sent: string[] = [];
    const mockChannel: NotificationChannel = {
      async send(payload) {
        sent.push(payload.title);
        return true;
      },
    };
    const dispatcher = new NotificationDispatcher();
    dispatcher.registerChannel('fcm', mockChannel);

    const lateNight = new Date(2026, 10, 26, 23, 30);
    const quietHours = {
      enabled: true,
      startHhMm: '22:00',
      endHhMm: '06:30',
      bypassForEmergency: true,
    };

    const deferredRes = await dispatcher.dispatch(
      {
        recipientId: 'u1',
        title: 'Nhắc lịch giỗ tuần sau',
        body: 'Còn 3 ngày nữa tới giỗ Cụ Ông',
        category: 'CLAN_DEATH_ANNIVERSARY',
        priority: 'P2_REMINDER',
        dataPayload: {},
      },
      ['fcm'],
      { quietHours, now: lateNight }
    );
    expect(deferredRes.deferred).toBe(true);
    expect(sent).toHaveLength(0);

    const emergencyRes = await dispatcher.dispatch(
      {
        recipientId: 'u1',
        title: 'SOS khẩn cấp từ Bà Hoa',
        body: 'Cần gọi hỗ trợ ngay',
        category: 'EMERGENCY_SOS',
        priority: 'P0_EMERGENCY',
        dataPayload: {},
      },
      ['fcm'],
      { quietHours, now: lateNight }
    );
    expect(emergencyRes.fcm).toBe(true);
    expect(emergencyRes.deferred).toBeUndefined();
    expect(sent).toContain('SOS khẩn cấp từ Bà Hoa');
  });

  test('summarizeEventRsvp computes total adults, children, and estimated 6-seat banquet tables', () => {
    const summary = summarizeEventRsvp('ev_gio_to', [
      { eventId: 'ev_gio_to', personId: 'm5', personName: 'Hùng', status: 'GOING', adultsCount: 2, childrenCount: 2 },
      { eventId: 'ev_gio_to', personId: 'm4', personName: 'Bác Cường', status: 'GOING', adultsCount: 4, childrenCount: 1 },
      { eventId: 'ev_gio_to', personId: 'm9', personName: 'Chú Tuấn', status: 'MAYBE', adultsCount: 2, childrenCount: 0 },
      { eventId: 'ev_gio_to', personId: 'm10', personName: 'Cô Lan', status: 'DECLINED', adultsCount: 0, childrenCount: 0 },
    ]);

    expect(summary.goingResponses).toBe(2);
    expect(summary.maybeResponses).toBe(1);
    expect(summary.declinedResponses).toBe(1);
    expect(summary.totalAdults).toBe(6);
    expect(summary.totalChildren).toBe(3);
    expect(summary.totalPeople).toBe(9);
    expect(summary.estimatedTables).toBe(2); // ceil(9 / 6) = 2 mâm cỗ
  });

  test('extractMessageActionHints detects Vietnamese quick-log expense, task cues, and RSVP cues', () => {
    const hints = extractMessageActionHints('Anh mới mua sữa cho Bắp 420k quỹ gia đình nhé');
    expect(hints.expenseHint).not.toBeNull();
    expect(hints.expenseHint?.amount).toBe(420000);
    expect(hints.expenseHint?.isFamily).toBe(true);
    expect(hints.suggestsTask).toBe(true);

    const clanHints = extractMessageActionHints('Thông báo lịch Giỗ Tổ và chốt mâm cỗ cuối tuần này');
    expect(clanHints.suggestsRsvp).toBe(true);
  });

  test('buildDailyDigest batches deferred items into a concise morning summary', () => {
    const digest = buildDailyDigest(
      [
        { recipientId: 'u1', title: 'Uống thuốc huyết áp 07:30', body: '', category: 'HEALTH_MEDICINE', dataPayload: {} },
        { recipientId: 'u1', title: 'Hạn thanh toán tiền điện', body: '', category: 'BILL_DUE', dataPayload: {} },
      ],
      '27/11/2026'
    );
    expect(digest.count).toBe(2);
    expect(digest.title).toContain('2 nhắc nhở');
    expect(digest.body).toContain('1. Uống thuốc huyết áp 07:30');
    expect(digest.body).toContain('2. Hạn thanh toán tiền điện');
  });

  test('paginateByCursor returns deterministic pages with nextCursor and hasMore', () => {
    const { paginateByCursor } = require('../../src/utils/pagination');
    const all = Array.from({ length: 45 }, (_, i) => ({ id: `item_${i + 1}`, idx: i + 1 }));

    const p1 = paginateByCursor(all, { limit: 20 });
    expect(p1.items).toHaveLength(20);
    expect(p1.items[0].id).toBe('item_1');
    expect(p1.nextCursor).toBe('item_20');
    expect(p1.hasMore).toBe(true);
    expect(p1.totalCount).toBe(45);

    const p2 = paginateByCursor(all, { cursor: p1.nextCursor, limit: 20 });
    expect(p2.items).toHaveLength(20);
    expect(p2.items[0].id).toBe('item_21');
    expect(p2.nextCursor).toBe('item_40');
    expect(p2.hasMore).toBe(true);

    const p3 = paginateByCursor(all, { cursor: p2.nextCursor, limit: 20 });
    expect(p3.items).toHaveLength(5);
    expect(p3.items[0].id).toBe('item_41');
    expect(p3.nextCursor).toBeNull();
    expect(p3.hasMore).toBe(false);
  });
});
