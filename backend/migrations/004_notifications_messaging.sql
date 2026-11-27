-- Migration 004: Notifications, Actionable Inbox, Contextual Family/Clan Messages & Event RSVP
-- Enforces priority tiers (P0-P3), quiet hours, daily digest, read receipts, and table-count RSVP.

CREATE TABLE IF NOT EXISTS notification_preferences (
  account_id UUID PRIMARY KEY REFERENCES auth_accounts(id) ON DELETE CASCADE,
  notify_medicine BOOLEAN NOT NULL DEFAULT TRUE,
  notify_anniversary BOOLEAN NOT NULL DEFAULT TRUE,
  notify_bills_vehicles BOOLEAN NOT NULL DEFAULT TRUE,
  notify_care_circle BOOLEAN NOT NULL DEFAULT TRUE,
  quiet_hours_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  quiet_start VARCHAR(5) NOT NULL DEFAULT '22:00',
  quiet_end VARCHAR(5) NOT NULL DEFAULT '06:30',
  bypass_quiet_for_emergency BOOLEAN NOT NULL DEFAULT TRUE,
  daily_digest_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  daily_digest_time VARCHAR(5) NOT NULL DEFAULT '07:30',
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS notifications (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  recipient_account_id UUID NOT NULL REFERENCES auth_accounts(id) ON DELETE CASCADE,
  space_type VARCHAR(16) NOT NULL CHECK (space_type IN ('PERSONAL', 'FAMILY', 'CLAN')),
  space_instance_id VARCHAR(64) NOT NULL,
  priority VARCHAR(16) NOT NULL CHECK (priority IN ('P0_EMERGENCY', 'P1_ACTION', 'P2_REMINDER', 'P3_SOCIAL')),
  category VARCHAR(32) NOT NULL,
  title TEXT NOT NULL,
  body TEXT NOT NULL,
  action_type VARCHAR(32),
  action_target_id VARCHAR(128),
  is_read BOOLEAN NOT NULL DEFAULT FALSE,
  is_archived BOOLEAN NOT NULL DEFAULT FALSE,
  snoozed_until TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_notifications_recipient_unread
  ON notifications (recipient_account_id, is_read, created_at DESC);

CREATE TABLE IF NOT EXISTS space_messages (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  channel_type VARCHAR(24) NOT NULL CHECK (channel_type IN ('FAMILY_CHAT', 'CLAN_BROADCAST', 'SENIOR_MAILBOX')),
  space_instance_id VARCHAR(64) NOT NULL,
  sender_person_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  recipient_person_id UUID REFERENCES profiles(id) ON DELETE SET NULL,
  content TEXT NOT NULL,
  is_pinned BOOLEAN NOT NULL DEFAULT FALSE,
  reply_to_message_id UUID REFERENCES space_messages(id) ON DELETE SET NULL,
  linked_event_id VARCHAR(128),
  reactions JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_space_messages_channel
  ON space_messages (space_instance_id, channel_type, created_at DESC);

CREATE TABLE IF NOT EXISTS message_reads (
  message_id UUID NOT NULL REFERENCES space_messages(id) ON DELETE CASCADE,
  person_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  read_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (message_id, person_id)
);

CREATE TABLE IF NOT EXISTS event_rsvps (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  event_id VARCHAR(128) NOT NULL,
  space_instance_id VARCHAR(64) NOT NULL,
  person_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  status VARCHAR(16) NOT NULL CHECK (status IN ('GOING', 'MAYBE', 'DECLINED')),
  adults_count INTEGER NOT NULL DEFAULT 1 CHECK (adults_count >= 0),
  children_count INTEGER NOT NULL DEFAULT 0 CHECK (children_count >= 0),
  note TEXT NOT NULL DEFAULT '',
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (event_id, person_id)
);

CREATE INDEX IF NOT EXISTS idx_event_rsvps_event
  ON event_rsvps (event_id, status);

-- Enable Row-Level Security
ALTER TABLE notification_preferences ENABLE ROW LEVEL SECURITY;
ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE space_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE message_reads ENABLE ROW LEVEL SECURITY;
ALTER TABLE event_rsvps ENABLE ROW LEVEL SECURITY;

CREATE POLICY notif_prefs_self ON notification_preferences
  USING (account_id = current_setting('app.current_account_id', true)::uuid);

CREATE POLICY notifications_self ON notifications
  USING (recipient_account_id = current_setting('app.current_account_id', true)::uuid);
