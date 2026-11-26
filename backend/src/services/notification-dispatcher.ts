/**
 * Multi-Channel Notification Dispatcher
 * Dispatches critical alerts (Medication, Clan Anniversaries, Bill dues, Emergency SOS)
 * across multiple transports (Firebase Cloud Messaging, Webhooks, Telegram).
 */

export interface NotificationPayload {
  recipientId: string;
  title: string;
  body: string;
  category: 'HEALTH_MEDICINE' | 'VACCINE' | 'CLAN_DEATH_ANNIVERSARY' | 'BILL_DUE' | 'RELATION_REQUEST';
  dataPayload: Record<string, string>;
}

export interface NotificationChannel {
  send(payload: NotificationPayload): Promise<boolean>;
}

export class NotificationDispatcher {
  private channels: Map<string, NotificationChannel> = new Map();

  registerChannel(name: string, channel: NotificationChannel): void {
    this.channels.set(name, channel);
  }

  async dispatch(
    payload: NotificationPayload,
    preferredChannels: string[]
  ): Promise<{ [channel: string]: boolean }> {
    const results: { [channel: string]: boolean } = {};

    await Promise.all(
      preferredChannels.map(async (channelName) => {
        const channel = this.channels.get(channelName);
        if (!channel) {
          results[channelName] = false;
          return;
        }

        try {
          const success = await channel.send(payload);
          results[channelName] = success;
        } catch (err) {
          // Channel error logged, non-blocking for other channels
          results[channelName] = false;
        }
      })
    );

    return results;
  }
}
