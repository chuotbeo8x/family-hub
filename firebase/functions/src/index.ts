import { setGlobalOptions } from 'firebase-functions/v2';

setGlobalOptions({ region: 'asia-southeast1' });

export * from './lunar';
export * from './invites';
export * from './sos';
export * from './events';
export * from './daily_reminders';
export * from './pending_pushes';
export * from './media_cleanup';
export * from './membership';
export * from './clan_members';
export * from './account';
export * from './web_login';
export * from './web_sessions';
export * from './admin';
export * from './limits';
export * from './sync_deletes';
export {
  adminIndexClan,
  adminIndexClanMember,
  adminIndexFamily,
  adminIndexFamilyMember,
  adminIndexUserDevice,
  adminIndexUserPointer,
} from './admin_index';
