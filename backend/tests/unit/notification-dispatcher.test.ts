import {
  NotificationDispatcher,
  NotificationPayload,
  NotificationChannel,
} from '../../src/services/notification-dispatcher';

describe('Notification Dispatcher', () => {
  it('dispatches notifications across both FCM and Telegram channels', async () => {
    const dispatcher = new NotificationDispatcher();
    const mockFcm: NotificationChannel = { send: jest.fn().mockResolvedValue(true) };
    const mockTelegram: NotificationChannel = { send: jest.fn().mockResolvedValue(true) };

    dispatcher.registerChannel('fcm', mockFcm);
    dispatcher.registerChannel('telegram', mockTelegram);

    const payload: NotificationPayload = {
      recipientId: 'user-1',
      title: 'Nhắc Lịch Giỗ Họ',
      body: 'Ngày mai là ngày giỗ Cụ Tổ Chi 2',
      category: 'CLAN_DEATH_ANNIVERSARY',
      dataPayload: { clanId: 'clan-1' },
    };

    const results = await dispatcher.dispatch(payload, ['fcm', 'telegram']);
    expect(results.fcm).toBe(true);
    expect(results.telegram).toBe(true);
    expect(mockFcm.send).toHaveBeenCalledWith(payload);
    expect(mockTelegram.send).toHaveBeenCalledWith(payload);
  });

  it('handles unregistered or failing channels gracefully without throwing', async () => {
    const dispatcher = new NotificationDispatcher();
    const failingChannel: NotificationChannel = {
      send: jest.fn().mockRejectedValue(new Error('Network timeout')),
    };

    dispatcher.registerChannel('failing', failingChannel);

    const payload: NotificationPayload = {
      recipientId: 'user-2',
      title: 'Nhắc Uống Thuốc',
      body: 'Đến giờ uống thuốc huyết áp 8h sáng',
      category: 'HEALTH_MEDICINE',
      dataPayload: { reminderId: 'rem-10' },
    };

    const results = await dispatcher.dispatch(payload, ['failing', 'non_existent_channel']);
    expect(results.failing).toBe(false);
    expect(results.non_existent_channel).toBe(false);
  });
});
