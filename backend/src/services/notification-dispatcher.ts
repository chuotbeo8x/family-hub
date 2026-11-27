/**
 * Multi-Channel Notification Dispatcher (v12)
 * Dispatches alerts across transports (FCM, Webhooks, Telegram) with priority tiers (P0-P3)
 * and Quiet Hours enforcement (P0 Emergency always bypasses quiet hours).
 */

export type NotificationPriority =
  | 'P0_EMERGENCY'
  | 'P1_ACTION'
  | 'P2_REMINDER'
  | 'P3_SOCIAL';

export interface NotificationPayload {
  recipientId: string;
  title: string;
  body: string;
  category:
    | 'HEALTH_MEDICINE'
    | 'VACCINE'
    | 'CLAN_DEATH_ANNIVERSARY'
    | 'BILL_DUE'
    | 'RELATION_REQUEST'
    | 'EMERGENCY_SOS'
    | 'BREAK_GLASS'
    | 'FAMILY_MESSAGE'
    | 'EVENT_RSVP';
  priority?: NotificationPriority;
  dataPayload: Record<string, string>;
}

export interface QuietHoursConfig {
  enabled: boolean;
  startHhMm: string; // e.g. '22:00'
  endHhMm: string;   // e.g. '06:30'
  bypassForEmergency?: boolean;
}

export interface NotificationChannel {
  send(payload: NotificationPayload): Promise<boolean>;
}

export function isWithinQuietHours(
  now: Date,
  startHhMm: string,
  endHhMm: string
): boolean {
  const parseMinutes = (hhmm: string): number => {
    const [h, m] = hhmm.split(':').map((n) => parseInt(n, 10));
    if (Number.isNaN(h) || Number.isNaN(m)) return 0;
    return h * 60 + m;
  };
  const current = now.getHours() * 60 + now.getMinutes();
  const start = parseMinutes(startHhMm);
  const end = parseMinutes(endHhMm);

  if (start === end) return false;
  // Overnight span (e.g., 22:00 -> 06:30)
  if (start > end) {
    return current >= start || current < end;
  }
  return current >= start && current < end;
}

export class NotificationDispatcher {
  private channels: Map<string, NotificationChannel> = new Map();

  registerChannel(name: string, channel: NotificationChannel): void {
    this.channels.set(name, channel);
  }

  async dispatch(
    payload: NotificationPayload,
    preferredChannels: string[],
    options?: { quietHours?: QuietHoursConfig; now?: Date }
  ): Promise<Record<string, boolean>> {
    const results: { [channel: string]: boolean } = {};
    const priority: NotificationPriority =
      payload.priority ??
      (payload.category === 'EMERGENCY_SOS' || payload.category === 'BREAK_GLASS'
        ? 'P0_EMERGENCY'
        : 'P2_REMINDER');

    const qh = options?.quietHours;
    if (qh && qh.enabled) {
      const now = options?.now ?? new Date();
      const inQuiet = isWithinQuietHours(now, qh.startHhMm, qh.endHhMm);
      const bypass =
        priority === 'P0_EMERGENCY' && (qh.bypassForEmergency ?? true);
      if (inQuiet && !bypass) {
        for (const ch of preferredChannels) {
          results[ch] = false;
        }
        return { ...results, deferred: true };
      }
    }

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
        } catch (_err) {
          // Channel error logged, non-blocking for other channels
          results[channelName] = false;
        }
      })
    );

    return results;
  }
}
